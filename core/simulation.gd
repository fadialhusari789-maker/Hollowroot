class_name Simulation
extends RefCounted
## The authoritative game logic. NO nodes, NO rendering, NO input devices.
##
## * Clients (local or remote) send input via submit_input() and discrete actions
##   via submit_command(); everything is validated here.
## * All world changes happen inside this class and are announced as signals, so a
##   network layer can mirror them (server: forward signals; client: apply them).
## * Fixed timestep: call tick(dt) with a constant dt (1/60).
##
## Single-player = a Simulation in-process with one local player. Co-op host = the
## same Simulation + a transport. Nothing here knows the difference.

signal tile_changed(x: int, y: int, old_id: int, new_id: int)
signal drop_spawned(drop: Dictionary)
signal drop_removed(drop_id: int)
signal player_added(pid: int)
signal player_removed(pid: int)
signal item_picked_up(pid: int, item_id: String, n: int)
signal inventory_changed(pid: int)
# Combat / creatures (step 2). Views and a future network layer mirror these.
signal damage_dealt(info: Dictionary)  # {target, id, amount, pos, element, src_pid, killed}
signal creature_spawned(id: int)
signal creature_removed(id: int, reason: String)
signal creature_died(id: int, kind: String, pos: Vector2)
signal creature_attacked(id: int, attack: String)
signal projectile_spawned(id: int)
signal projectile_removed(id: int, reason: String, pos: Vector2)
signal capture_started(creature_id: int, pid: int, chance: float)
signal capture_shake(creature_id: int, n: int)
signal capture_resolved(creature_id: int, pid: int, success: bool, uid: int)
signal capture_rejected(pid: int, reason: String, pos: Vector2)
signal party_changed(pid: int)
signal player_died(pid: int)
signal player_respawned(pid: int)
signal healed(pid: int, target: String, amount: int, pos: Vector2)
signal melee_swing(pid: int)
signal notice(pid: int, text: String, kind: String)
# Monster abilities and personality (step 3).
signal ability_event(ev: Dictionary)  # {t: "breath"|"dig_step"|"mount"|"launch"|"bounce"|..., cid, pid, ...}
signal creature_quirk(id: int, quirk: String, text: String)
# World and progression (step 4a).
signal object_event(ev: Dictionary)  # {t: "placed"|"broken"|"door"|"chest_open"|"chest_close"|"spawn_set", ...}
signal chest_changed(pid: int)
signal tree_fell(ev: Dictionary)  # a felled tree starts tilting over (presentation only)
signal tree_landed(ev: Dictionary, pos: Vector2)  # it hit the ground and dropped its wood
signal equipment_changed(pid: int)
signal progression_changed(pid: int)
signal xp_gained(pid: int, amount: int, reason: String)
signal crafted(pid: int, recipe_id: String, n: int)

const T := Registry.TILE_SIZE
const DT := 1.0 / 60.0

var world: WorldData
var combat: CombatSystem
var objects: WorldObjects
var campaign: Campaign  # step 4b: boss, Blight, quests, guide, story (core/campaign.gd)
var hazards: Hazards  # step 7: tile hazards, traps, rune puzzle (core/hazards.gd)
var creatures: Dictionary  # id -> CreatureState (owned by `combat`)
var projectiles: Dictionary  # id -> Dictionary
var players: Dictionary = {}  # pid -> PlayerState
var falling_trees: Dictionary = {}  # id -> {id,x,y,dir,age,dur,tiles,loot}; wood drops when it lands
var _next_fall_id := 1
var drops: Dictionary = {}  # id -> {id,item,n,pos,vel,age}
var max_players := 4
var time_frozen := false  # test mode
var time_of_day := 0.3  # 0..1, 0 = midnight, 0.5 = noon
var day_length := 600.0
var tick_count := 0
var rng := RandomNumberGenerator.new()
var _next_drop_id := 1
var _pcfg: Dictionary
var _gen_budget_cursor := 0


func _init(p_seed: int = -1, p_width: int = -1, p_height: int = -1) -> void:
	Registry.ensure_loaded()
	var g: Dictionary = Registry.game
	var w: Dictionary = g["world"]
	var s := p_seed if p_seed >= 0 else int(w["seed"])
	var ww := p_width if p_width > 0 else int(w["width"])
	var hh := p_height if p_height > 0 else int(w["height"])
	world = WorldData.new(s, ww, hh)
	world.tile_changed.connect(func(x, y, o, n): tile_changed.emit(x, y, o, n))
	max_players = int(g["max_players"])
	day_length = float(g["day_length_seconds"])
	time_of_day = float(g["start_time_of_day"])
	_pcfg = Registry.player
	rng.seed = s
	combat = CombatSystem.new(self)
	creatures = combat.creatures
	projectiles = combat.projectiles
	objects = WorldObjects.new(self)
	Content.ensure_loaded()
	damage_dealt.connect(func(info): Progression.on_damage(self, info))
	capture_resolved.connect(func(cid, pid, ok, uid): Progression.on_capture(self, cid, pid, ok, uid))
	campaign = Campaign.new(self)
	hazards = Hazards.new(self)


# ------------------------------------------------------------------ players

func add_player(pid: int, display_name: String = "") -> PlayerState:
	if players.has(pid):
		return players[pid]
	if players.size() >= max_players:
		return null
	var p := PlayerState.new()
	p.id = pid
	p.display_name = display_name if display_name != "" else "Player %d" % pid
	var sz: Array = _pcfg["size"]
	p.size = Vector2(sz[0], sz[1])
	var g: Dictionary = Registry.game
	p.inventory = Inventory.new(int(g["inventory_size"]), int(g["hotbar_size"]), int(g.get("bag_size", 0)))
	for st in g["start_inventory"]:
		p.inventory.add(st["id"], int(st["n"]))
	# Spawn on the surface at the world centre, spread a little per player.
	var sp := world.generator.spawn_point()
	var sx := sp.x + (players.size() * 3) - 4
	var sy := world.generator.surface_height(sx)
	p.pos = Vector2(sx * T + (T - p.size.x) * 0.5, sy * T - p.size.y - 1.0)
	p.spawn_pos = p.pos
	players[pid] = p
	combat.init_player(p)
	player_added.emit(pid)
	combat.ensure_start_creatures(p)
	return p


func remove_player(pid: int) -> void:
	var gone: PlayerState = players.get(pid)
	if gone != null and gone.summoned_id != 0:
		combat.recall(gone)
	if players.erase(pid):
		player_removed.emit(pid)


## Latest input state from a client. Sanitised: a client can never exceed the rules.
func submit_input(pid: int, inp: Dictionary) -> void:
	var p: PlayerState = players.get(pid)
	if p == null:
		return
	var aim: Vector2 = inp.get("aim", p.input["aim"])
	if not (is_finite(aim.x) and is_finite(aim.y)):
		aim = p.input["aim"]
	p.input = {
		"move": clampf(float(inp.get("move", 0.0)), -1.0, 1.0),
		"jump": bool(inp.get("jump", false)),
		"primary": bool(inp.get("primary", false)),
		"secondary": bool(inp.get("secondary", false)),
		"aim": aim,
		"down": bool(inp.get("down", false)),
		"sprint": bool(inp.get("sprint", false)),
	}


## Discrete, validated actions. Returns true if applied.
func submit_command(pid: int, cmd: Dictionary) -> bool:
	var p: PlayerState = players.get(pid)
	if p == null:
		return false
	match cmd.get("t", ""):
		"select_slot":
			var s := int(cmd.get("slot", 0))
			if s >= 0 and s < p.inventory.hotbar_size:
				p.selected_slot = s
				_cancel_mining(p)
				var sel := p.inventory.get_stack(s)
				if not sel.is_empty() and sel["id"] == "monster_token":
					combat.select_monster(p, int(sel.get("mon", 0)))
				return true
		"shapeshift":
			return combat.forms.toggle(pid, int(cmd.get("uid", 0)))
		"summon_toggle":
			if p.form_cid != 0:
				return combat.forms.revert(pid, "player")
			return combat.toggle_summon(p, int(cmd.get("uid", p.active_uid)))
		"cycle_monster":
			return p.form_cid == 0 and combat.cycle_monster(p)
		"ability":
			return combat.abilities.use(pid, String(cmd.get("slot", "primary")))
		"mount_toggle":
			return combat.abilities.toggle_mount(pid)
		"debug_spawn", "debug_give", "debug_give_all", "debug_heal":
			return combat.debug_command(p, cmd)
		"admin":
			return Admin.handle(self, p, cmd)
		"move_slot":
			var moved := p.inventory.move(int(cmd.get("from", -1)), int(cmd.get("to", -1)))
			inventory_changed.emit(pid)
			return moved
		"sort_inventory":
			p.inventory.sort_all()
			inventory_changed.emit(pid)
			return true
		"quick_stack":
			return objects.quick_stack(pid) > 0
		"craft":
			return Crafting.craft(self, pid, String(cmd.get("recipe", "")), int(cmd.get("times", 1)))
		"equip":
			return Equipment.equip(self, pid, int(cmd.get("slot", -1)), String(cmd.get("to", "")))
		"unequip":
			return Equipment.unequip(self, pid, String(cmd.get("slot", "")), int(cmd.get("to", -1)))
		"skill_buy":
			return Progression.buy(self, pid, String(cmd.get("id", "")))
		"skill_respec":
			return Progression.respec(self, pid)
		"interact":
			return objects.interact(pid, Vector2i(int(cmd.get("x", -1)), int(cmd.get("y", -1))))
		"chest_close", "chest_swap", "chest_quick", "chest_loot_all", "chest_deposit_all":
			return objects.chest_command(pid, cmd)
		"drop_slot":
			var i := int(cmd.get("slot", -1))
			var st := p.inventory.get_stack(i)
			if not st.is_empty() and st["id"] != "monster_token":
				var n := int(cmd.get("n", st["n"]))
				n = clampi(n, 1, int(st["n"]))
				p.inventory.remove_from_slot(i, n)
				_spawn_drop(st["id"], n, p.center() + Vector2(p.facing * 10, -10), Vector2(p.facing * 160, -140), 1.0)
				inventory_changed.emit(pid)
				return true
	# Story commands (interact, talk, quest_track, map markers, story debug keys).
	return campaign.command(p, cmd)


# ---------------------------------------------------------------- modifiers

## A player stat = data value (player.json) x product of modifier `mul` + sum of
## modifier `add`, for modifiers whose `stat` matches. Accessories, buffs and gear
## will just add entries (data: {"id": "x", "stat": "max_speed", "mul": 1.1}).
func player_stat(p: PlayerState, stat: String) -> float:
	var base := float(_pcfg.get(stat, 0.0))
	var mul := 1.0
	var add := 0.0
	for m in p.modifiers:
		if m.get("stat", "") == stat:
			mul *= float(m.get("mul", 1.0))
			add += float(m.get("add", 0.0))
	return base * mul + add


func add_modifier(pid: int, mod: Dictionary) -> bool:
	var p: PlayerState = players.get(pid)
	if p == null or not mod.has("stat"):
		return false
	remove_modifier(pid, String(mod.get("id", "")))
	p.modifiers.append(mod.duplicate())
	return true


func remove_modifier(pid: int, id: String) -> void:
	var p: PlayerState = players.get(pid)
	if p != null and id != "":
		p.modifiers = p.modifiers.filter(func(m): return m.get("id", "") != id)


## Product of `mul` and sum of `add` over a player's modifiers for `stat` (no base value).
func stat_mods(p: PlayerState, stat: String) -> Vector2:
	var mul := 1.0
	var add := 0.0
	for m in p.modifiers:
		if m.get("stat", "") == stat:
			mul *= float(m.get("mul", 1.0))
			add += float(m.get("add", 0.0))
	return Vector2(mul, add)


## Pushes modifier-driven stats into the fields the rest of the game reads (max HP/MP,
## Wild Energy). Called whenever equipment or skills change.
func refresh_derived_stats(p: PlayerState) -> void:
	p.hp_max = maxi(1, roundi(player_stat(p, "hp")))
	p.hp = mini(p.hp, p.hp_max)
	p.mp_max = maxi(1, roundi(player_stat(p, "mp")))
	p.mp = minf(p.mp, float(p.mp_max))
	var em := stat_mods(p, "energy_max")
	p.energy_max = float(Registry.combat["shapeshift"]["energy_max"]) * em.x + em.y
	p.energy = minf(p.energy, p.energy_max)


# --------------------------------------------------------------------- tick

func tick(dt: float = DT) -> void:
	tick_count += 1
	if not time_frozen:
		time_of_day = fposmod(time_of_day + dt / day_length, 1.0)
	for pid in players:
		var p: PlayerState = players[pid]
		if p.admin:
			if p.admin_god:
				p.hp = p.hp_max
			if p.admin_mana:
				p.mp = float(p.mp_max)
		combat.update_player(p, dt)
		objects.validate_open(p)
		if p.dead:
			continue
		_update_movement(p, dt)
		_update_tools(p, dt)
	combat.tick(dt)
	campaign.tick(dt)
	hazards.tick(dt)
	combat.abilities.attach_riders()
	_update_falling_trees(dt)
	_update_drops(dt)
	_stream_chunks()


## 0..1 sunlight factor.
func daylight() -> float:
	var s := -cos(time_of_day * TAU)  # -1 midnight .. +1 noon
	return smoothstep(-0.3, 0.35, s)


## Keeps chunks around players generated, one per tick, so walking never stalls.
func _stream_chunks() -> void:
	var rad: Array = Registry.game.get("chunk_view_radius", [2, 1])
	for pid in players:
		var p: PlayerState = players[pid]
		var cx: int = int(p.center().x / T) >> WorldData.CHUNK_SHIFT
		var cy: int = int(p.center().y / T) >> WorldData.CHUNK_SHIFT
		for dy in range(-int(rad[1]), int(rad[1]) + 1):
			for dx in range(-int(rad[0]), int(rad[0]) + 1):
				var x := cx + dx
				var y := cy + dy
				if x < 0 or y < 0 or x >= world.chunks_wide() or y >= world.chunks_high():
					continue
				if not world.has_chunk(x, y):
					world.get_chunk(x, y)
					return  # one per tick


# ----------------------------------------------------------------- movement

func _update_movement(p: PlayerState, dt: float) -> void:
	if p.admin and p.admin_fly:
		_admin_fly(p, dt)
		return
	var c := _pcfg
	var inp: Dictionary = p.input
	var mv: float = inp["move"]
	var want_jump: bool = inp["jump"]
	var knocked := p.knock_time > 0.0
	if knocked:
		mv = 0.0
		want_jump = false
	# Shapeshifted: the monster body moves (driven by this player's input), see Shapeshift.
	if p.form_cid != 0:
		p.jump_was_held = want_jump
		return
	# Riding: the mount moves, Abilities.attach_riders() puts the player on it.
	if p.mount_cid != 0:
		p.jump_was_held = want_jump
		return
	# Root Crawler "Wall Cling": attached to a wall / ceiling the player steers directly.
	var climbing := false
	if combat.abilities.climb_active(p) and not knocked:
		var cl: Dictionary = combat.abilities.climb_step(p, mv, want_jump, bool(inp.get("down", false)))
		climbing = cl["active"]
		if climbing:
			p.vel = cl["vel"]
			p.jumping = false
			p.jump_hold = 0.0
			p.coyote = 0.0
			p.jump_buffer = 0.0
			p.jump_was_held = want_jump
	elif p.cling != "":
		p.cling = ""
	if not climbing:
		_free_movement(p, dt, mv, want_jump, knocked)
	_collide_player(p, dt)


func _free_movement(p: PlayerState, dt: float, mv: float, want_jump: bool, knocked: bool) -> void:
	var c := _pcfg
	var inp: Dictionary = p.input
	if p.on_ground:
		p.coyote = float(c["coyote_time"])
	else:
		p.coyote = maxf(0.0, p.coyote - dt)
	if want_jump and not p.jump_was_held:
		p.jump_buffer = float(c["jump_buffer"])
	else:
		p.jump_buffer = maxf(0.0, p.jump_buffer - dt)
	p.jump_was_held = want_jump
	if p.jump_buffer > 0.0 and p.coyote > 0.0:
		p.vel.y = -player_stat(p, "jump_speed")
		p.coyote = 0.0
		p.jump_buffer = 0.0
		p.jumping = true
		p.jump_hold = player_stat(p, "jump_hold_time")
		p.on_ground = false
	# Terraria-style variable jump: while the button stays held the upward speed is
	# kept for a short time, releasing early ends the rise (short hop).
	var holding := false
	if p.jumping and want_jump and p.jump_hold > 0.0 and p.vel.y < 0.0:
		p.vel.y = -player_stat(p, "jump_speed")
		p.jump_hold -= dt
		holding = true
	else:
		p.jump_hold = 0.0
	if p.vel.y >= 0.0:
		p.jumping = false

	var max_speed := player_stat(p, "max_speed") * (p.admin_speed if p.admin else 1.0) * p.env_slow
	# Sprint: hold the key while moving. Faster top speed, reached with a gentler ramp.
	p.sprinting = bool(inp.get("sprint", false)) and mv != 0.0 and not knocked
	var ramp := false
	if p.sprinting:
		max_speed *= float(c.get("sprint_speed_mult", 1.6))
		ramp = absf(p.vel.x) > player_stat(p, "max_speed") - 1.0 and signf(p.vel.x) == signf(mv)
	if mv != 0.0:
		var reversing := signf(p.vel.x) == -signf(mv) and absf(p.vel.x) > 1.0
		var a := player_stat(p, "ground_accel" if p.on_ground else "air_accel")
		if ramp:
			a = minf(a, float(c.get("sprint_accel", 520)))
		if reversing and p.on_ground:
			a = float(c["ground_friction"])
		p.vel.x = move_toward(p.vel.x, mv * max_speed, a * dt)
		p.facing = 1 if mv > 0.0 else -1
	else:
		var f := float(c["ground_friction"] if p.on_ground else c["air_friction"])
		if knocked:
			f *= 0.25
		p.vel.x = move_toward(p.vel.x, 0.0, f * dt)

	var g := player_stat(p, "gravity")
	if p.vel.y > 0.0:
		g *= player_stat(p, "fall_gravity_mult")
	if p.in_liquid:
		# water: buoyant, slow sinking, jump swims upward
		g *= 0.35
		p.vel.y = clampf(p.vel.y, -150.0, 90.0)
		if want_jump:
			p.vel.y = maxf(p.vel.y - 520.0 * dt, -130.0)
	if not holding:
		p.vel.y = minf(p.vel.y + g * dt, float(c["terminal_velocity"]))


## Test mode flight: no gravity, move in all directions (jump = up, down key = down).
func _admin_fly(p: PlayerState, dt: float) -> void:
	var inp: Dictionary = p.input
	var spd := 260.0 * p.admin_speed * (1.8 if bool(inp.get("sprint", false)) else 1.0)
	var dir := Vector2(float(inp["move"]), (1.0 if bool(inp.get("down", false)) else 0.0) - (1.0 if bool(inp["jump"]) else 0.0))
	if dir.x != 0.0:
		p.facing = 1 if dir.x > 0.0 else -1
	p.vel = p.vel.move_toward(dir * spd, spd * 8.0 * dt)
	p.on_ground = false
	p.jumping = false
	if p.admin_noclip:
		p.pos += p.vel * dt
		p.pos.x = clampf(p.pos.x, 0.0, float(world.width * T) - p.size.x)
		p.pos.y = clampf(p.pos.y, -200.0, float(world.height * T) - 40.0)
	else:
		_collide_player(p, dt)
		p.on_ground = false


func _collide_player(p: PlayerState, dt: float) -> void:
	var c := _pcfg
	var rx := TilePhysics.move_x(world, p.pos, p.size, p.vel.x * dt, float(c["step_height"]) if p.on_ground else 0.0, p.on_ground)
	p.pos = rx["pos"]
	if rx["blocked"]:
		if p.vel.x != 0.0:
			objects.auto_open(p, 1 if p.vel.x > 0.0 else -1)
		p.vel.x = 0.0
	if rx["lift"] > 0.0:
		# Cosmetic only (camera): the body already stands on the higher block.
		p.step_offset = minf(p.step_offset + rx["lift"], 16.0)
	var ry := TilePhysics.move_y(world, p.pos, p.size, p.vel.y * dt)
	p.pos = ry["pos"]
	if ry["blocked"]:
		p.vel.y = 0.0
	# Ground probe.
	p.on_ground = p.vel.y >= 0.0 and TilePhysics.hits_solid(world, p.pos + Vector2(0, 1.0), p.size)
	p.step_offset = move_toward(p.step_offset, 0.0, 140.0 * dt)
	# World bounds / void safety.
	var max_x := float(world.width * T) - p.size.x
	if p.pos.x < 0.0 or p.pos.x > max_x:
		p.pos.x = clampf(p.pos.x, 0.0, max_x)
	if p.pos.y > float(world.height * T) + 200.0:
		p.pos = p.spawn_pos
		p.vel = Vector2.ZERO


# -------------------------------------------------------------------- tools

func _cancel_mining(p: PlayerState) -> void:
	p.mine_target = Vector2i(-1, -1)
	p.mine_progress = 0.0
	p.mine_active = false


func _update_tools(p: PlayerState, dt: float) -> void:
	if p.form_cid != 0:
		combat.forms.tools(p)
		p.primary_prev = bool(p.input["primary"])
		return
	p.place_cooldown = maxf(0.0, p.place_cooldown - dt)
	p.swing_time = maxf(0.0, p.swing_time - dt)
	p.mine_active = false
	var inp: Dictionary = p.input
	var aim: Vector2 = inp["aim"]
	var tile := Vector2i(floori(aim.x / T), floori(aim.y / T))
	var stack := p.held_stack()
	var item: Dictionary = Registry.item_def(stack["id"]) if not stack.is_empty() else {}
	var mined_this_tick := false
	if (inp["primary"] or inp["secondary"]) and absf(aim.x - p.center().x) > 4.0:
		p.facing = 1 if aim.x > p.center().x else -1

	var edge: bool = inp["primary"] and not p.primary_prev
	p.primary_prev = inp["primary"]
	p.hint_cd = maxf(0.0, p.hint_cd - dt)
	# Right-click on a chest, door or bed uses it (placing a block still works anywhere else).
	var sec_edge: bool = inp["secondary"] and not p.secondary_prev
	p.secondary_prev = inp["secondary"]
	if sec_edge and objects.can_interact(tile) and objects.interact(p.id, tile):
		p.swing_time = 0.12
		return
	if p.swing_time <= 0.0:
		p.swing_kind = ""
	if inp["primary"] and item.has("tool"):
		mined_this_tick = _try_mine(p, tile, item["tool"], dt)
	elif inp["primary"] and item.has("weapon"):
		combat.try_melee(p, item["weapon"], aim)
	elif inp["primary"] and item.has("spell"):
		combat.try_cast(p, item["spell"], aim)
	elif inp["primary"] and item.has("capture"):
		combat.try_throw_charm(p, item, aim)
	elif edge and item.has("heal"):
		combat.try_heal(p, item)
	elif edge and item.has("monster"):
		combat.toggle_summon(p, int(stack.get("mon", 0)))
	elif edge and item.has("use"):
		campaign.use_item(p, item, aim)
	elif (inp["primary"] or inp["secondary"]) and (item.has("places") or item.has("places_object")):
		if p.place_cooldown <= 0.0:
			if try_place(p.id, tile):
				p.place_cooldown = float(_pcfg["place_cooldown"])
				p.swing_time = 0.18
	if not mined_this_tick and p.mine_progress > 0.0:
		p.mine_progress = maxf(0.0, p.mine_progress - float(_pcfg["mine_decay_per_second"]) * dt)
		if p.mine_progress == 0.0:
			p.mine_target = Vector2i(-1, -1)


func in_reach(p: PlayerState, tile: Vector2i, reach_tiles: float) -> bool:
	var tc := Vector2((tile.x + 0.5) * T, (tile.y + 0.5) * T)
	return p.center().distance_to(tc) <= reach_tiles * T


func _reach_for(p: PlayerState) -> float:
	var stack := p.held_stack()
	if not stack.is_empty():
		var it := Registry.item_def(stack["id"])
		if it.has("tool"):
			return float(it["tool"].get("reach", 5.0))
	return float(_pcfg.get("reach", 6.0))


## Whether a tool of `tool_type` can break tiles of Registry.tool_kind `kind`.
static func tool_fits(tool_type: String, kind: int) -> bool:
	return kind == 2 and (tool_type == "pickaxe" or tool_type == "axe") or (kind == 0 and tool_type == "pickaxe") or (kind == 1 and tool_type == "axe")


func _try_mine(p: PlayerState, tile: Vector2i, tool: Dictionary, dt: float) -> bool:
	var id := world.get_tile(tile.x, tile.y)
	var hard := Registry.hardness[id]
	if id == 0 or hard < 0.0 or not in_reach(p, tile, float(tool.get("reach", 5.0))):
		# Step 4d: unbreakable tiles can say why (e.g. Blight Hearts need an Ember).
		var why := String(Registry.tile_def(id).get("mine_hint", "")) if hard < 0.0 else ""
		if why != "" and p.hint_cd <= 0.0 and in_reach(p, tile, float(tool.get("reach", 5.0))):
			p.hint_cd = 3.0
			notice.emit(p.id, why, "info")
		if p.mine_target != tile:
			_cancel_mining(p)
		return false
	if not tool_fits(String(tool.get("type", "")), Registry.tool_kind[id]):
		if p.hint_cd <= 0.0:
			p.hint_cd = 2.5
			notice.emit(p.id, "Use an axe on wood and a pickaxe on rock", "info")
		_cancel_mining(p)
		return false
	if p.mine_target != tile:
		p.mine_target = tile
		p.mine_progress = 0.0
	p.mine_active = true
	p.swing_time = 0.12
	var power := maxf(float(tool.get("power", 1.0)), 0.01) * player_stat(p, "mine_speed")
	if hard <= 0.0:
		p.mine_progress = 1.0
	else:
		p.mine_progress += dt * power / hard
	if p.mine_progress >= 1.0:
		var tname := Registry.tile_name(id)
		_break_tile(tile.x, tile.y, true)
		var mx := int(Content.progression.get("mine_xp", {}).get(tname, 0))
		if mx > 0:
			Progression.add_xp(self, p.id, mx, "mine")
		_cancel_mining(p)
		p.swing_time = 0.12
	return true


## Breaks a tile (with drops) exactly like mining does; used by monster abilities.
func break_tile(x: int, y: int, drop: bool = true) -> void:
	_break_tile(x, y, drop)


func _break_tile(x: int, y: int, drop: bool) -> void:
	var id := world.get_tile(x, y)
	if id == 0:
		return
	if Registry.obj_kind[id] != "":
		objects.break_at(x, y, drop)
		return
	var def := Registry.tile_def(id)
	if not world.set_tile(x, y, 0):
		return
	if drop and def.has("drops") and rng.randf() <= float(def.get("drop_chance", 1.0)):
		var n := int(def.get("drop_count", 1))
		var pos := Vector2((x + 0.5) * T, (y + 0.5) * T)
		var vel := Vector2(rng.randf_range(-50, 50), rng.randf_range(-150, -80))
		_spawn_drop(def["drops"], n, pos, vel, 0.35)
	# Chopping a trunk fells everything above it.
	if def.get("tree", "") == "trunk":
		objects.fell_above(x, y, drop)
	# A trunk standing on a mined-out tile falls too.
	var above := world.get_tile(x, y - 1)
	if String(Registry.tiles[above].get("tree", "")) == "trunk":
		_break_tile(x, y - 1, true)
	objects.check_support_near(x, y)
	# Anything that needed this tile for support falls off.
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
		var nx: int = x + d.x
		var ny: int = y + d.y
		var nid := world.get_tile(nx, ny)
		if Registry.needs_support[nid] == 1 and not _has_support(nx, ny):
			_break_tile(nx, ny, true)


func _has_support(x: int, y: int) -> bool:
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
		if Registry.solid[world.get_tile(x + d.x, y + d.y)] == 1:
			return true
	return false


## Validates and performs a block placement for the held item. Public so tests and
## a future network layer can call it directly.
func try_place(pid: int, tile: Vector2i) -> bool:
	var p: PlayerState = players.get(pid)
	if p == null:
		return false
	var stack := p.held_stack()
	if stack.is_empty():
		return false
	var item := Registry.item_def(stack["id"])
	if item.has("places_object"):
		return objects.place(pid, tile)
	if not item.has("places"):
		return false
	if not world.in_bounds(tile.x, tile.y) or not in_reach(p, tile, _reach_for(p)):
		return false
	if world.get_tile(tile.x, tile.y) != 0:
		return false
	var tid := Registry.tile_id(item["places"])
	if tid == 0:
		return false
	# Must touch something (or, for supported tiles, a solid).
	if Registry.needs_support[tid] == 1:
		if not _has_support(tile.x, tile.y):
			return false
	else:
		var touching := false
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
			if world.get_tile(tile.x + d.x, tile.y + d.y) != 0:
				touching = true
				break
		if not touching:
			return false
	# Solid blocks may not be placed inside a player.
	if Registry.solid[tid] == 1:
		var r := Rect2(tile.x * T, tile.y * T, T, T)
		for pid2 in players:
			if r.intersects(players[pid2].rect()):
				return false
	if world.set_tile(tile.x, tile.y, tid):
		# A Torch Pouch (stat "torch_free") makes the item named by its "free_stat" cost nothing.
		var free_stat := String(item.get("free_stat", ""))
		if free_stat == "" or player_stat(p, free_stat) <= 0.0:
			p.inventory.remove_from_slot(p.selected_slot, 1)
		inventory_changed.emit(pid)
		return true
	return false


# -------------------------------------------------------------------- drops

func next_fall_id() -> int:
	_next_fall_id += 1
	return _next_fall_id - 1


## Tilts felled trees over; when one finishes falling its wood drops along the log.
func _update_falling_trees(dt: float) -> void:
	if falling_trees.is_empty():
		return
	var done: Array = []
	for id in falling_trees:
		var ev: Dictionary = falling_trees[id]
		ev["age"] += dt
		if ev["age"] >= ev["dur"]:
			done.append(id)
	for id in done:
		var ev: Dictionary = falling_trees[id]
		falling_trees.erase(id)
		var pivot := Vector2((int(ev["x"]) + 0.5) * T, float(ev["y"]) * T)
		var ang := float(ev["dir"]) * PI * 0.5
		for l in ev["loot"]:
			var rel := Vector2(float(l["dx"]) * T, (float(l["dy"]) + 0.5) * T)
			var pos := pivot + rel.rotated(ang)
			pos.y = minf(pos.y, pivot.y - 6.0)
			var vel := Vector2(rng.randf_range(-30, 30) + float(ev["dir"]) * 25.0, rng.randf_range(-120, -60))
			_spawn_drop(l["item"], int(l["n"]), pos, vel, 0.1)
		tree_landed.emit(ev, pivot + Vector2(0, -float(ev["tiles"].size()) * 0.0))


func _spawn_drop(item_id: String, n: int, pos: Vector2, vel: Vector2, delay: float) -> void:
	var d := {"id": _next_drop_id, "item": item_id, "n": n, "pos": pos, "vel": vel, "age": -delay}
	_next_drop_id += 1
	drops[d["id"]] = d
	drop_spawned.emit(d)


func _update_drops(dt: float) -> void:
	var c := _pcfg
	var remove: Array = []
	var half := Vector2(4, 4)
	var box := Vector2(8, 8)
	for id in drops:
		var d: Dictionary = drops[id]
		d["age"] += dt
		var pos: Vector2 = d["pos"]
		var vel: Vector2 = d["vel"]
		# Magnet towards the nearest player that can hold it.
		var target = null
		if d["age"] >= float(c["pickup_delay"]) - 0.35:
			var best := float(c["magnet_radius"])
			for pid in players:
				var p: PlayerState = players[pid]
				var dist := p.center().distance_to(pos)
				if dist < best and p.inventory.can_add(d["item"], 1) > 0:
					best = dist
					target = p
		if target != null and d["age"] >= 0.0:
			var dir: Vector2 = (target.center() - pos).normalized()
			vel = vel.move_toward(dir * 320.0, 1400.0 * dt)
		else:
			vel.y = minf(vel.y + float(c["drop_gravity"]) * dt, 500.0)
		var tl := pos - half
		var rx := TilePhysics.move_x(world, tl, box, vel.x * dt, 0.0, false)
		tl = rx["pos"]
		if rx["blocked"]:
			vel.x = 0.0
		var ry := TilePhysics.move_y(world, tl, box, vel.y * dt)
		tl = ry["pos"]
		if ry["blocked"]:
			vel.y = 0.0
			vel.x = move_toward(vel.x, 0.0, 600.0 * dt)
		d["pos"] = tl + half
		d["vel"] = vel
		# Pick up.
		if d["age"] >= 0.0:
			for pid in players:
				var p: PlayerState = players[pid]
				if p.center().distance_to(d["pos"]) <= float(c["pickup_radius"]):
					var fit := p.inventory.can_add(d["item"], d["n"])
					if fit > 0:
						p.inventory.add(d["item"], fit)
						d["n"] -= fit
						item_picked_up.emit(pid, d["item"], fit)
						inventory_changed.emit(pid)
					if d["n"] <= 0:
						break
		if d["n"] <= 0 or d["age"] > float(c["drop_despawn"]):
			remove.append(id)
	for id in remove:
		drops.erase(id)
		drop_removed.emit(id)


## Extra light emitters that are not tiles (Glow Moth ...): Array of Vector3i(x, y, level).
func dynamic_lights() -> Array:
	var out: Array = combat.abilities.light_sources()
	for pid in players:
		var p: PlayerState = players[pid]
		var lvl := roundi(player_stat(p, "light"))
		if lvl > 0 and not p.dead:
			out.append(Vector3i(floori(p.center().x / T), floori(p.center().y / T), lvl))
	return out

class_name Admin
extends RefCounted
## Test mode ("admin"): teleport, fly, god mode, infinite mana, give any item, set the time,
## unlock skills, add XP, clear the Blight. Off by default and never saved. Every action is a
## command ({"t": "admin", "op": ...}) so it works the same offline and online; the simulation
## refuses all of them unless the player has switched test mode on (op "mode").
## UI: game/admin_panel.gd. Extra teleport places are added in places().

const T := Registry.TILE_SIZE
const ITEM_GROUPS := ["weapons", "tools", "armor", "accessories", "capture", "potions", "blocks", "materials", "everything"]


static func handle(sim: Simulation, p: PlayerState, cmd: Dictionary) -> bool:
	var op := String(cmd.get("op", ""))
	if op == "mode":
		p.admin = bool(cmd.get("on", not p.admin))
		if not p.admin:
			reset(p)
		sim.notice.emit(p.id, "TEST MODE %s" % ("ON (F2 opens the test panel)" if p.admin else "OFF"), "warn")
		return true
	if not p.admin:
		sim.notice.emit(p.id, "Turn on Test mode in the pause menu first", "warn")
		return false
	match op:
		"flag":
			var on := bool(cmd.get("on", true))
			match String(cmd.get("name", "")):
				"god":
					p.admin_god = on
				"mana":
					p.admin_mana = on
				"fly":
					p.admin_fly = on
					p.vel = Vector2.ZERO
				"noclip":
					p.admin_noclip = on
					if on:
						p.admin_fly = true
				_:
					return false
			return true
		"speed":
			p.admin_speed = clampf(float(cmd.get("v", 1.0)), 0.5, 8.0)
			return true
		"heal":
			if p.dead:
				sim.combat.respawn_player(p)
			return sim.combat.debug_command(p, {"t": "debug_heal"})
		"tp_tile":
			return teleport_tile(sim, p, int(cmd.get("x", 0)), int(cmd.get("y", 0)))
		"tp_place":
			for pl in places(sim):
				if pl["name"] == String(cmd.get("name", "")):
					return teleport_tile(sim, p, int(pl["x"]), int(pl["y"]))
			return false
		"time":
			sim.time_of_day = fposmod(float(cmd.get("v", 0.5)), 1.0)
			return true
		"freeze":
			sim.time_frozen = bool(cmd.get("on", true))
			return true
		"give":
			sim.campaign.give(p, String(cmd.get("item", "")), clampi(int(cmd.get("n", 1)), 1, 9999))
			return true
		"give_group":
			return give_group(sim, p, String(cmd.get("group", "")))
		"xp":
			Progression.add_xp(sim, p.id, clampi(int(cmd.get("n", 100)), 1, 1000000), "test")
			return true
		"points":
			p.skill_points += clampi(int(cmd.get("n", 5)), 1, 999)
			sim.progression_changed.emit(p.id)
			return true
		"skills_all":
			for id in Content.skills:
				p.skills[id] = int(Content.skills[id]["max_rank"])
			Equipment.recompute(sim, p)
			sim.progression_changed.emit(p.id)
			sim.notice.emit(p.id, "Every skill unlocked (test mode)", "good")
			return true
		"clear_blight":
			var tiles := 0
			var bl = sim.campaign.blight
			for h in bl.hearts.duplicate():
				tiles += int(bl.cleanse(bl.heart_px(h), bl.heart_radius(h) + 6.0, p.id)["tiles"])
			tiles += int(bl.cleanse(p.center(), 40.0, p.id)["tiles"])
			sim.notice.emit(p.id, "Blight cleared (%d tiles)" % tiles, "good")
			return true
	return false


static func reset(p: PlayerState) -> void:
	p.admin_god = false
	p.admin_mana = false
	p.admin_fly = false
	p.admin_noclip = false
	p.admin_speed = 1.0


## Named teleport targets: [{name, x, y}] in tile coordinates (the spot is the floor level).
## Add a landmark or biome here and it shows up in the test panel.
static func places(sim: Simulation) -> Array:
	var out: Array = []
	var gen = sim.world.generator
	var sp: Vector2i = gen.spawn_point()
	out.append({"name": "Spawn", "x": sp.x, "y": sp.y})
	var st = sim.campaign.structures
	if st != null:
		out.append({"name": "Warden Elm (guide)", "x": int(st.guide_pos.x / T), "y": int(st.guide_pos.y / T)})
		out.append({"name": "Grove Guardian arena", "x": st.arena_x0 + 3, "y": st.arena_floor - 1})
		out.append({"name": "Sunken Archive ruin", "x": st.ruin_cx + 3, "y": st.ruin_floor - 1})
	var mc: Dictionary = gen.w2["mushroom"]
	var zi := 1
	for z in gen._zones:
		var zx := int(z["cx"])
		var sh: int = gen.surface_height(zx)
		out.append({"name": "Glow Mushroom Caverns %d" % zi, "x": zx, "y": sh + (int(mc["min_depth"]) + int(mc["max_depth"])) / 2})
		zi += 1
	# Step 7: every landmark, the three new biomes and the Overseer hall
	if st != null and st.landmarks != null:
		out.append_array(st.landmarks.places())
	for b in gen.biome_places():
		out.append(b)
	out.append({"name": "Deep caves (middle of the map)", "x": sim.world.width / 2, "y": gen.surface_height(sim.world.width / 2) + 120})
	out.append({"name": "World west edge", "x": 12, "y": gen.surface_height(12) - 1})
	out.append({"name": "World east edge", "x": sim.world.width - 12, "y": gen.surface_height(sim.world.width - 12) - 1})
	return out


## Puts the player on the nearest standing spot to tile (x, y). Generates the chunks first.
static func teleport_tile(sim: Simulation, p: PlayerState, x: int, y: int) -> bool:
	x = clampi(x, 2, sim.world.width - 3)
	y = clampi(y, 2, sim.world.height - 6)
	if p.form_cid != 0:
		sim.combat.forms.revert(p.id, "player")
	if p.mount_cid != 0:
		sim.combat.abilities.dismount(p.id, "teleport")
	var cx := x >> WorldData.CHUNK_SHIFT
	var cy := y >> WorldData.CHUNK_SHIFT
	for dy in range(-1, 2):
		for dx in range(-2, 3):
			var gx := cx + dx
			var gy := cy + dy
			if gx >= 0 and gy >= 0 and gx < sim.world.chunks_wide() and gy < sim.world.chunks_high():
				sim.world.get_chunk(gx, gy)
	var best := Vector2.ZERO
	var found := false
	for r in range(0, 40):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var pos := Vector2((x + dx) * T + (T - p.size.x) * 0.5, (y + dy + 1) * T - p.size.y - 1.0)
				if not TilePhysics.hits_solid(sim.world, pos, p.size) and TilePhysics.hits_solid(sim.world, pos + Vector2(0, 2.0), p.size):
					best = pos
					found = true
					break
			if found:
				break
		if found:
			break
	if not found:
		best = Vector2(x * T, y * T)  # nothing to stand on: drop in (fly or noclip out)
	p.pos = best
	p.vel = Vector2.ZERO
	if p.summoned_id != 0:
		var c: CreatureState = sim.creatures.get(p.summoned_id)
		if c != null:
			c.pos = p.pos + Vector2(-30, p.size.y - c.size.y)
			c.vel = Vector2.ZERO
	sim.notice.emit(p.id, "Teleported to %d, %d" % [x, y], "info")
	return true


## Item ids in a group (sorted by name) for the panel's "give all" buttons and lists.
static func item_ids(group: String) -> Array:
	var out: Array = []
	for id in Registry.items:
		var d: Dictionary = Registry.items[id]
		if d.has("monster") or id == "monster_token":
			continue
		var ok := false
		match group:
			"weapons":
				ok = d.has("weapon") or d.has("spell")
			"tools":
				ok = d.has("tool")
			"armor":
				ok = d.has("armor")
			"accessories":
				ok = d.has("accessory")
			"capture":
				ok = d.has("capture")
			"potions":
				ok = d.has("heal") or d.has("use")
			"blocks":
				ok = d.has("places") or d.has("places_object")
			"materials":
				ok = d.has("material")
			"everything":
				ok = true
		if ok:
			out.append(id)
	out.sort_custom(func(a, b): return String(Registry.items[a].get("name", a)) < String(Registry.items[b].get("name", b)))
	return out


static func give_group(sim: Simulation, p: PlayerState, group: String) -> bool:
	var ids := item_ids(group)
	for id in ids:
		var d: Dictionary = Registry.items[id]
		var n := 1 if (d.has("weapon") or d.has("spell") or d.has("tool") or d.has("armor") or d.has("accessory")) else mini(int(d.get("max_stack", 99)), 99 if group != "capture" else 20)
		sim.campaign.give(p, id, n)
	sim.notice.emit(p.id, "Gave %d kinds of item (%s)" % [ids.size(), group], "good")
	return ids.size() > 0

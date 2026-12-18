class_name Shapeshift
extends RefCounted
## Shapeshifting (step 3b): a player turns INTO a captured monster and plays as it.
##
## Design: the player's body is "possessed-bound" to a real owned CreatureState
## (`possessed = true`, `owner_pid` = the player). That one creature then gives the form
## everything for free: its physics, HP (the party record's HP is the form HP), element
## resists, abilities on F/G (same data as the summoned ally), light, ore sense, shield,
## bounce pad, art. What changes is the BRAIN: the player's input drives it.
##
##  * Wild Energy (`PlayerState.energy`): drains while transformed, refills when not.
##    Running out, pressing T again, or the form's HP hitting 0 (KO) reverts you.
##  * Damage while transformed goes to the form's HP; the human's HP is untouched.
##  * Server-authoritative: commands {"t": "shapeshift"} validated here, events on
##    Simulation.ability_event ("transform", "revert", "form_attack").
##  * Co-op safe: only the owner's own summon is recalled; other players' monsters,
##    shields, mounts and tunnels keep working; others can ride a transformed Moss Elk.
## Data: each creature's `form` block (speed, jump_speed, accel, attack) and
## data/combat.json "shapeshift" (energy numbers).

const T := Registry.TILE_SIZE

var sys: CombatSystem
var sim: Simulation


func _init(p_sys: CombatSystem) -> void:
	sys = p_sys
	sim = p_sys.sim


func cfg() -> Dictionary:
	return Registry.combat["shapeshift"]


func init_player(p: PlayerState) -> void:
	p.energy_max = float(cfg()["energy_max"])
	p.energy = p.energy_max
	p.base_size = p.size


func toggle(pid: int, uid: int = 0) -> bool:
	var p: PlayerState = sim.players.get(pid)
	if p == null:
		return false
	if p.form_cid != 0:
		return revert(pid, "player")
	return transform(pid, uid)


func transform(pid: int, uid: int = 0) -> bool:
	var p: PlayerState = sim.players.get(pid)
	if p == null or p.dead or p.form_cid != 0:
		return false
	if uid == 0:
		uid = p.active_uid
	var rec := sys.party_record(p, uid)
	if rec.is_empty():
		sim.notice.emit(pid, "Capture a monster first, then press T to become it", "warn")
		return false
	var def := Registry.creature_def_v(rec["kind"], rec.get("variant", ""))
	if not def.has("form"):
		sim.notice.emit(pid, "%s cannot be shapeshifted into" % def["name"], "warn")
		return false
	if int(rec["hp"]) <= 0:
		sim.notice.emit(pid, "%s has fainted. Heal it with a Sap Salve" % def["name"], "warn")
		return false
	if p.energy < float(cfg()["min_to_transform"]):
		sim.notice.emit(pid, "Not enough Wild Energy (%d/%d)" % [floori(p.energy), int(cfg()["min_to_transform"])], "warn")
		return false
	sys.abilities.dismount(pid, "shapeshift")
	sys.abilities.clear_climb(p)
	if p.summoned_id != 0:
		sys.recall(p)
	var sz := Vector2(def["size"][0], def["size"][1])
	var feet := p.pos.y + p.size.y
	var pos := sys._free_spot_near(Vector2(p.center().x - sz.x * 0.5, feet - sz.y - 1.0), sz)
	var c := sys.spawn_creature(rec["kind"], pos, pid, int(rec["hp"]), String(rec.get("variant", "")))
	c.hp_max = int(rec["hp_max"])
	c.party_uid = uid
	c.possessed = true
	c.facing = p.facing
	c.mode = "idle"
	p.base_size = p.size
	p.summoned_id = c.id
	p.form_cid = c.id
	p.active_uid = uid
	p.mine_target = Vector2i(-1, -1)
	p.mine_progress = 0.0
	p.swing_time = 0.0
	p.energy_delay = float(cfg()["regen_delay"])
	_attach(p, c)
	sys.say(c, "summon")
	sim.ability_event.emit({"t": "transform", "pid": pid, "cid": c.id, "kind": c.kind, "pos": c.center()})
	sim.party_changed.emit(pid)
	sim.notice.emit(pid, "You are now %s. T to change back. F/G use its abilities, click to attack" % def["name"], "good")
	return true


## Back to human. `do_recall` is false when the creature is already being removed.
func revert(pid: int, reason: String, do_recall: bool = true) -> bool:
	var p: PlayerState = sim.players.get(pid)
	if p == null or p.form_cid == 0:
		return false
	var c: CreatureState = sys.creatures.get(p.form_cid)
	p.form_cid = 0
	p.size = p.base_size
	var cx := p.center().x if c == null else c.center().x
	var feet := p.pos.y + c.size.y if c == null else c.pos.y + c.size.y
	var np := Vector2(cx - p.size.x * 0.5, feet - p.size.y - 1.0)
	if TilePhysics.hits_solid(sim.world, np, p.size):
		np = sys._free_spot_near(np, p.size)
	p.pos = np
	p.vel = Vector2.ZERO if c == null else Vector2(c.vel.x * 0.5, minf(c.vel.y, 0.0))
	p.on_ground = false
	p.iframes = maxf(p.iframes, float(cfg()["revert_iframes"]))
	p.energy_delay = float(cfg()["regen_delay"])
	var kind := ""
	if c != null:
		kind = c.kind
		c.possessed = false
		c.abil.erase("accel")
		if do_recall:
			sys.recall(p)
	sim.ability_event.emit({"t": "revert", "pid": pid, "kind": kind, "reason": reason, "pos": p.center()})
	var msg := {"energy": "Out of Wild Energy: you changed back", "ko": "Your monster was knocked out: you changed back", "player": "", "dead": "", "gone": "You changed back"}
	if String(msg.get(reason, "")) != "":
		sim.notice.emit(pid, msg[reason], "warn")
	return true


## Energy drain / refill. Called from CombatSystem.update_player.
func update_player(p: PlayerState, dt: float) -> void:
	var cc := cfg()
	if p.form_cid != 0:
		var c: CreatureState = sys.creatures.get(p.form_cid)
		var mult := float(c.def().get("form", {}).get("drain_mult", 1.0)) if c != null else 1.0
		p.energy = maxf(0.0, p.energy - float(cc["drain_per_s"]) * mult * dt)
		p.energy_delay = float(cc["regen_delay"])
		if p.energy <= 0.0:
			revert(p.id, "energy")
	else:
		p.energy_delay = maxf(0.0, p.energy_delay - dt)
		if p.energy_delay <= 0.0 and p.energy < p.energy_max:
			p.energy = minf(p.energy_max, p.energy + float(cc["regen_per_s"]) * sim.player_stat(p, "energy_regen") * dt)


## Puts the human's body where the form is (collision box = the monster's box).
func _attach(p: PlayerState, c: CreatureState) -> void:
	p.size = c.size
	p.pos = c.pos
	p.vel = c.vel
	p.on_ground = c.on_ground
	p.facing = c.facing
	p.step_offset = 0.0


func attach_all() -> void:
	for pid in sim.players:
		var p: PlayerState = sim.players[pid]
		if p.form_cid == 0:
			continue
		var c: CreatureState = sys.creatures.get(p.form_cid)
		if c == null or not c.possessed:
			revert(pid, "gone", false)
			continue
		_attach(p, c)


## Player input -> creature movement. Called from CreatureAI instead of the brain.
func drive(c: CreatureState, _dt: float) -> void:
	var p: PlayerState = sim.players.get(c.owner_pid)
	if p == null or p.dead:
		revert(c.owner_pid, "dead")
		return
	var def := c.def()
	var f: Dictionary = def["form"]
	var inp: Dictionary = p.input
	var mv := float(inp.get("move", 0.0))
	var up := bool(inp.get("jump", false))
	var down := bool(inp.get("down", false))
	var speed := float(f.get("speed", 150))
	c.abil["accel"] = float(f.get("accel", 1200))
	if def["move"]["type"] == "fly":
		c.desired = Vector2(mv * speed, (float(down) - float(up)) * speed * 0.8)
	else:
		c.desired.x = mv * speed
		if up and c.on_ground:
			c.vel.y = -float(f.get("jump_speed", 300))
			c.on_ground = false
		var ai: Dictionary = def.get("ai", {})
		if ai.get("climb_walls", false):
			var cs := float(ai.get("climb_speed", 55)) * 2.2
			c.abil["wall_vy"] = (cs if down else 0.0) - (cs if up else 0.0)
	if mv != 0.0:
		c.facing = 1 if mv > 0.0 else -1


## The human's tool use while shapeshifted: primary = the form's attack.
func tools(p: PlayerState) -> void:
	var c: CreatureState = sys.creatures.get(p.form_cid)
	if c == null or not bool(p.input.get("primary", false)) or p.attack_cd > 0.0 or c.abil.has("job"):
		return
	var atk: Dictionary = c.def()["form"].get("attack", {})
	if atk.is_empty():
		return
	var aim: Vector2 = p.input.get("aim", Vector2.ZERO)
	var d := aim - c.center()
	if absf(d.x) > 4.0:
		c.facing = 1 if d.x > 0.0 else -1
	var dir := d.normalized() if d.length() > 4.0 else Vector2(c.facing, 0)
	p.attack_cd = float(atk.get("cooldown", 0.5))
	c.act = "bite" if atk["type"] == "melee" else "breath"
	c.act_t = 0.25
	match String(atk["type"]):
		"melee":
			var reach := float(atk.get("reach", 22))
			var box := Rect2(c.pos.x + (c.size.x if c.facing > 0 else -reach), c.pos.y - 4.0, reach, c.size.y + 8.0)
			for id in sys.creatures.keys():
				var o: CreatureState = sys.creatures.get(id)
				if o == null or o.owner_pid != 0 or o.mode == "capturing" or not box.intersects(o.rect()):
					continue
				var kb := float(atk.get("knockback", 100))
				sys.hurt_creature(o, float(atk.get("damage", 6)), String(atk.get("element", "")), p.id, Vector2(c.facing * kb, -kb * 0.35))
		"breath":
			var n := int(atk.get("projectiles", 3))
			var spread := float(atk.get("spread", 0.3))
			for i in n:
				sys.spawn_flame(c, dir.rotated((float(i) / maxf(n - 1, 1) - 0.5) * spread * 2.0), atk)
	sim.ability_event.emit({"t": "form_attack", "pid": p.id, "cid": c.id, "atk": atk["type"], "pos": c.center()})


## Damage taken by a shapeshifted player goes to the form's HP.
func hurt(p: PlayerState, dmg: int, from: Vector2, kb: float, src_cid: int) -> bool:
	var c: CreatureState = sys.creatures.get(p.form_cid)
	if c == null:
		return false
	var def := c.def()
	var real := maxi(1, dmg - int(def.get("defense", 0)))
	p.iframes = float(Registry.player.get("iframes", 0.9))
	var side := signf(c.center().x - from.x)
	if side == 0.0:
		side = -float(c.facing)
	c.vel = Vector2(side * kb * (1.0 - float(def.get("kb_resist", 0.0))), -150.0 * (1.0 - float(def.get("kb_resist", 0.0))))
	c.stun = 0.18
	c.on_ground = false
	c.hp = maxi(0, c.hp - real)
	c.flash = 0.15
	var rec := sys.party_record(p, c.party_uid)
	if not rec.is_empty():
		rec["hp"] = c.hp
	sim.damage_dealt.emit({"target": "player", "id": p.id, "amount": real, "pos": c.center(), "element": "", "src_pid": 0, "src_cid": src_cid, "killed": c.hp <= 0, "form": true})
	if c.hp <= 0:
		sys._kill_creature(c, 0)
	else:
		sys.say(c, "hurt")
		sim.party_changed.emit(p.id)
	return true

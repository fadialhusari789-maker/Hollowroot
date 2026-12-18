class_name CreatureAI
extends RefCounted
## Brains + body physics for creatures. Behaviour is chosen by data
## (creatures.json: move.type walk/hop/fly, attack.type contact/breath, ai.sight...),
## so a new monster is a new JSON entry, not new code. Wild creatures wander, notice
## players (hostile) or retaliate (passive), owned ones follow and defend their owner.

const T := Registry.TILE_SIZE

var sys: CombatSystem


func _init(p_sys: CombatSystem) -> void:
	sys = p_sys


func update(c: CreatureState, dt: float) -> void:
	var sim := sys.sim
	var tx := floori(c.center().x / T)
	var ty := floori(c.center().y / T)
	# Do not simulate (or generate chunks) where nothing is loaded.
	if not sim.world.has_chunk(tx >> WorldData.CHUNK_SHIFT, ty >> WorldData.CHUNK_SHIFT):
		return
	var def := c.def()
	c.phase += dt
	c.flash = maxf(0.0, c.flash - dt)
	c.iframes = maxf(0.0, c.iframes - dt)
	c.atk_cd = maxf(0.0, c.atk_cd - dt)
	c.stun = maxf(0.0, c.stun - dt)
	c.aggro_t = maxf(0.0, c.aggro_t - dt)
	if c.aggro_t <= 0.0:
		c.aggro_pid = 0
	sys.burn_tick(c, dt)
	if not sys.creatures.has(c.id):
		return
	c.desired = Vector2.ZERO
	var job: int = sys.abilities.tick_creature(c, dt)
	if c.mode == "capturing":
		sys.update_capture(c, dt)
		if not sys.creatures.has(c.id):
			return
	elif job > 0:
		pass  # an ability (dig, charge) is driving this creature
	elif c.possessed:
		if c.stun <= 0.0:
			sys.forms.drive(c, dt)
	elif c.rider_pid != 0:
		sys.abilities.drive_mount(c, dt)
		if not sys.creatures.has(c.id):
			return
	elif def.get("ai", {}).get("style", "") == "boss":
		sim.campaign.boss.drive(c, dt)  # step 4b: the boss brain ignores hit-stun
	elif c.stun <= 0.0:
		if c.owner_pid != 0:
			_ally_brain(c, def, dt)
		else:
			_wild_brain(c, def, dt)
		if not sys.creatures.has(c.id):
			return
		_quirks(c, def, dt)
	if job == 2:
		return
	_physics(c, def, dt)


# ------------------------------------------------------------------ targets

func _target_info(kind: String, id: int) -> Dictionary:
	if kind == "player":
		var p: PlayerState = sys.sim.players.get(id)
		if p != null and not p.dead:
			return {"kind": "player", "id": id, "pos": p.center(), "rect": p.rect()}
	elif kind == "creature":
		var c: CreatureState = sys.creatures.get(id)
		if c != null and c.mode != "capturing":
			return {"kind": "creature", "id": id, "pos": c.center(), "rect": c.rect()}
	return {}


func _find_wild_target(c: CreatureState, def: Dictionary) -> Dictionary:
	var sight := float(def.get("ai", {}).get("sight", 10)) * T
	var best := {}
	var best_d := INF
	var hostile: bool = def.get("hostile", false)
	if not hostile and c.aggro_pid == 0:
		return {}
	if not hostile:
		sight *= 1.6
	for pid in sys.sim.players:
		if not hostile and pid != c.aggro_pid:
			continue
		var t := _target_info("player", pid)
		if t.is_empty():
			continue
		var d: float = c.center().distance_to(t["pos"])
		if d <= sight and d < best_d:
			best = t
			best_d = d
	for id in sys.creatures:
		var o: CreatureState = sys.creatures[id]
		if o.owner_pid == 0 or o.mode == "capturing" or o.possessed:
			continue
		if not hostile and o.owner_pid != c.aggro_pid:
			continue
		var d2: float = c.center().distance_to(o.center())
		if d2 <= sight and d2 < best_d:
			best = _target_info("creature", id)
			best_d = d2
	return best


func _find_ally_target(c: CreatureState, owner: PlayerState, def: Dictionary, acfg: Dictionary) -> Dictionary:
	var sight := float(acfg["sight"]) * T
	var leash := float(acfg["leash"]) * T
	var best := {}
	var best_d := INF
	for id in sys.creatures:
		var o: CreatureState = sys.creatures[id]
		if o.owner_pid != 0 or o.mode == "capturing":
			continue
		var odef := o.def()
		if not odef.get("hostile", false) and o.aggro_pid == 0:
			continue
		# Hold back on weakened monsters that can still be captured, unless they are
		# attacking us or our owner.
		var threat := (o.target_kind == "creature" and o.target_id == c.id) or (o.target_kind == "player" and o.target_id == owner.id)
		if not threat and Combat.capture_allowed(o.hp, o.hp_max, odef.get("capture", {})):
			continue
		var d := c.center().distance_to(o.center())
		if d <= sight and o.center().distance_to(owner.center()) <= leash and d < best_d:
			best = _target_info("creature", id)
			best_d = d
	return best


# ------------------------------------------------------------------- brains

func _wild_brain(c: CreatureState, def: Dictionary, dt: float) -> void:
	var ai: Dictionary = def.get("ai", {})
	if ai.get("escape", "") == "burrow" and c.aggro_pid != 0 and _burrow_escape(c, def):
		return
	var tgt := _find_wild_target(c, def)
	if tgt.is_empty():
		c.target_kind = ""
		if c.mode in ["chase", "windup", "recover", "dash"]:
			c.mode = "idle"
			c.mode_t = 0.5
			c.abil.erase("accel")
		if ai.get("style", "") == "skittish" and _flee(c, def):
			return
		_wander(c, def, dt)
		return
	c.target_kind = tgt["kind"]
	c.target_id = tgt["id"]
	_engage(c, def, dt, tgt)


## Skittish monsters (elk, moth, bat, mole) run from nearby players until hit.
func _flee(c: CreatureState, def: Dictionary) -> bool:
	var fd := float(def.get("ai", {}).get("flee_dist", 5)) * T
	var best_d := INF
	var from := Vector2.ZERO
	for pid in sys.sim.players:
		var p: PlayerState = sys.sim.players[pid]
		if p.dead:
			continue
		var d := c.center().distance_to(p.center())
		if d < fd and d < best_d:
			best_d = d
			from = p.center()
	if best_d == INF:
		if c.mode == "flee":
			c.mode = "idle"
			c.mode_t = 0.6
		return false
	c.mode = "flee"
	var away := c.center() - from
	var m: Dictionary = def["move"]
	var sp := float(m.get("chase_speed", m.get("speed", 60)))
	var dx := 1.0 if away.x >= 0.0 else -1.0
	if m["type"] == "fly":
		c.desired = Vector2(dx * sp, clampf(away.y, -1.0, 1.0) * sp * 0.4 + sin(c.phase * 6.0) * 30.0)
	else:
		c.desired.x = dx * sp
		if c.blocked_x and c.on_ground:
			c.want_jump = true
		c.blocked_x = false
	c.facing = int(dx)
	return true


## Wild Burrow Mole: when hit it digs diagonally down and away (same code as the ability).
func _burrow_escape(c: CreatureState, def: Dictionary) -> bool:
	if not c.on_ground or float(c.cd.get("escape", 0.0)) > 0.0:
		return false
	var ab: Dictionary = def.get("abilities", {}).get("primary", {})
	if ab.get("type", "") != "dig":
		return false
	var away := 1
	var tp: PlayerState = sys.sim.players.get(c.aggro_pid)
	if tp != null:
		away = 1 if c.center().x >= tp.center().x else -1
	var cfg := ab.duplicate()
	cfg["length"] = int(def["ai"].get("escape_length", 6))
	cfg["tunnel_h"] = 2
	var origin := Vector2i(floori(c.center().x / T), floori((c.pos.y + c.size.y - 1.0) / T))
	sys.abilities.start_dig(c, origin, Vector2i(away, 1), cfg, 0)
	c.cd["escape"] = 8.0
	c.aggro_pid = 0
	sys.say(c, "ability")
	return true


func _quirks(c: CreatureState, def: Dictionary, dt: float) -> void:
	if c.quirk_t > 0.0:
		c.quirk_t -= dt
		if c.quirk_t <= 0.0:
			c.quirk = ""
			c.quirk_freeze = false
		elif c.quirk_freeze and c.mode in ["idle", "wander"]:
			c.desired = Vector2.ZERO
		return
	var qs: Array = def.get("quirks", [])
	if qs.is_empty() or not (c.mode in ["idle", "wander"]) or c.target_kind != "":
		return
	c.quirk_next -= dt
	if c.quirk_next > 0.0:
		return
	var q: Dictionary = qs[sys.sim.rng.randi() % qs.size()]
	var ev: Array = q.get("every", [6.0, 12.0])
	c.quirk_next = sys.sim.rng.randf_range(ev[0], ev[1])
	c.quirk = q["id"]
	c.quirk_dur = float(q.get("dur", 1.0))
	c.quirk_t = c.quirk_dur
	c.quirk_freeze = bool(q.get("freeze", true))
	sys.sim.creature_quirk.emit(c.id, c.quirk, String(q.get("bubble", "")))


func _ally_brain(c: CreatureState, def: Dictionary, dt: float) -> void:
	var owner: PlayerState = sys.sim.players.get(c.owner_pid)
	if owner == null or owner.dead:
		sys.remove_creature(c.id, "recalled")
		return
	var acfg: Dictionary = Registry.combat["ally"].duplicate()
	acfg.merge(def.get("ally", {}), true)
	var dist := c.center().distance_to(owner.center())
	if dist > float(acfg["teleport_dist"]) * T or (c.stuck_t > 2.5 and dist > 6.0 * T):
		c.pos = sys._free_spot_near(Vector2(owner.center().x - c.size.x * 0.5, owner.pos.y + owner.size.y - c.size.y - 1.0), c.size)
		c.vel = Vector2.ZERO
		c.stuck_t = 0.0
		return
	var tgt := _find_ally_target(c, owner, def, acfg)
	if not tgt.is_empty():
		c.target_kind = tgt["kind"]
		c.target_id = tgt["id"]
		_engage(c, def, dt, tgt)
		return
	c.target_kind = ""
	if c.mode in ["chase", "windup", "recover"]:
		c.mode = "idle"
	var dx := owner.center().x - c.center().x
	var far := float(acfg["follow_far"]) * T
	var near := float(acfg["follow_near"]) * T
	var m: Dictionary = def["move"]
	var flying: bool = m["type"] == "fly"
	if absf(dx) > far or (flying and dist > near * 1.5):
		var boost := clampf(absf(dx) / (far * 2.0), 1.0, float(acfg["speed_boost"]))
		_move_toward(c, def, owner.center() + (Vector2(-owner.facing * 18.0, -26.0) if flying else Vector2.ZERO), true, boost)
	else:
		c.mode = "idle"
		if flying:
			c.desired = Vector2(0, sin(c.phase * 2.0) * 14.0)
		c.facing = 1 if dx >= 0.0 else -1
	if c.desired.x != 0.0 and absf(c.vel.x) < 5.0 and not flying:
		c.stuck_t += dt
	else:
		c.stuck_t = 0.0


func _wander(c: CreatureState, def: Dictionary, dt: float) -> void:
	var ai: Dictionary = def.get("ai", {})
	c.mode_t -= dt
	if c.mode_t <= 0.0:
		if c.mode == "wander":
			c.mode = "idle"
			var it: Array = ai.get("idle_time", [1.0, 3.0])
			c.mode_t = sys.sim.rng.randf_range(it[0], it[1])
		else:
			c.mode = "wander"
			var wt: Array = ai.get("wander_time", [1.5, 3.5])
			c.mode_t = sys.sim.rng.randf_range(wt[0], wt[1])
			c.wander_dir = 1 if sys.sim.rng.randf() < 0.5 else -1
	var m: Dictionary = def["move"]
	if c.blocked_x:
		if not ai.get("climb_walls", false):
			c.wander_dir = -c.wander_dir
		c.blocked_x = false
	if c.mode == "wander":
		c.facing = c.wander_dir
		if m["type"] == "fly":
			c.desired = Vector2(c.wander_dir * float(m["speed"]) * 0.7, sin(c.phase * 2.3) * 22.0)
		else:
			c.desired.x = c.wander_dir * float(m["speed"])
	elif m["type"] == "fly":
		c.desired = Vector2(0, sin(c.phase * 2.0) * 16.0)


func _move_toward(c: CreatureState, def: Dictionary, tpos: Vector2, chase: bool, boost: float = 1.0) -> void:
	var m: Dictionary = def["move"]
	var speed := float(m["chase_speed"] if chase else m["speed"]) * boost * float(c.abil.get("speed_mult", 1.0))
	var d := tpos - c.center()
	var dir := 0.0 if absf(d.x) < 5.0 else signf(d.x)
	if m["type"] == "fly":
		c.desired = d.normalized() * speed if d.length() > 6.0 else Vector2.ZERO
		c.desired.y += sin(c.phase * 5.0) * 18.0
	else:
		c.desired.x = dir * speed
		if c.blocked_x and c.on_ground:
			c.want_jump = true
		if d.y < -28.0 and absf(d.x) < 3.0 * T and c.on_ground:
			c.want_jump = true
	if dir != 0.0:
		c.facing = int(dir)
	c.blocked_x = false


func _engage(c: CreatureState, def: Dictionary, dt: float, tgt: Dictionary) -> void:
	var atk: Dictionary = def.get("attack", {})
	var tpos: Vector2 = tgt["pos"]
	var d := tpos - c.center()
	var m: Dictionary = def["move"]
	match atk.get("type", "contact"):
		"contact":
			if c.mode == "recover":
				c.mode_t -= dt
				if m["type"] == "fly":
					c.desired = c.retreat * float(m["chase_speed"])
				if c.mode_t <= 0.0:
					c.mode = "chase"
			else:
				c.mode = "chase"
				_move_toward(c, def, tpos, true)
				if c.atk_cd <= 0.0 and c.rect().grow(2.0).intersects(tgt["rect"]):
					_hit_target(c, atk, tgt)
					c.atk_cd = float(atk.get("cooldown", 1.0))
					if m["type"] == "fly":
						c.mode = "recover"
						c.mode_t = 0.5
						c.retreat = (-d).normalized() + Vector2(0, -0.6)
		"charge":
			_charge_attack(c, def, atk, dt, tgt)
		"breath":
			var rng := float(atk.get("range", 5.0)) * T
			if c.mode == "windup":
				c.facing = 1 if d.x >= 0.0 else -1
				c.mode_t -= dt
				if c.mode_t <= 0.0:
					_breathe(c, atk, tpos)
					c.mode = "recover"
					c.mode_t = 0.35
					c.atk_cd = float(atk.get("cooldown", 2.0))
			elif c.mode == "recover":
				c.mode_t -= dt
				if c.mode_t <= 0.0:
					c.mode = "chase"
			else:
				c.mode = "chase"
				if absf(d.x) <= rng and absf(d.y) <= rng * 0.7 and c.atk_cd <= 0.0:
					c.mode = "windup"
					c.mode_t = float(atk.get("windup", 0.4))
				elif absf(d.x) > rng * 0.7 or absf(d.y) > rng * 0.7:
					_move_toward(c, def, tpos, true)
				else:
					c.facing = 1 if d.x >= 0.0 else -1


## Shell Boar style: paw the ground (windup), dash in a straight line, get dizzy.
func _charge_attack(c: CreatureState, def: Dictionary, atk: Dictionary, dt: float, tgt: Dictionary) -> void:
	var d: Vector2 = tgt["pos"] - c.center()
	match c.mode:
		"windup":
			c.facing = 1 if d.x >= 0.0 else -1
			c.mode_t -= dt
			if c.mode_t <= 0.0:
				c.mode = "dash"
				c.mode_t = float(atk.get("duration", 0.9))
				c.abil.erase("hit")
				sys.sim.creature_attacked.emit(c.id, "charge")
		"dash":
			c.mode_t -= dt
			c.desired.x = float(c.facing) * float(atk.get("speed", 250))
			c.abil["accel"] = 3000.0
			var done := c.mode_t <= 0.0 or c.blocked_x
			if not c.abil.has("hit") and c.rect().grow(3.0).intersects(tgt["rect"]):
				c.abil["hit"] = true
				_hit_target(c, atk, tgt)
				done = true
			if done:
				c.mode = "recover"
				c.abil.erase("accel")
				c.atk_cd = float(atk.get("cooldown", 3.5))
				c.stun = float(atk.get("recover", 1.2))  # dizzy
				c.quirk = "dizzy"
				c.quirk_t = c.stun
				c.quirk_dur = c.stun
				c.blocked_x = false
		"recover":
			c.mode = "chase"
		_:
			c.mode = "chase"
			if absf(d.x) <= float(atk.get("range", 9)) * T and absf(d.y) < 3.0 * T and c.atk_cd <= 0.0:
				c.mode = "windup"
				c.mode_t = float(atk.get("windup", 0.8))
				c.facing = 1 if d.x >= 0.0 else -1
			else:
				_move_toward(c, def, tgt["pos"], true)


func _hit_target(c: CreatureState, atk: Dictionary, tgt: Dictionary) -> void:
	var dmg := int(atk.get("damage", 5))
	var kb := float(atk.get("knockback", 120))
	if tgt["kind"] == "player":
		sys.hurt_player(sys.sim.players[tgt["id"]], dmg, c.center(), kb, c.id)
	else:
		var o: CreatureState = sys.creatures.get(tgt["id"])
		if o != null:
			var side := 1.0 if o.center().x >= c.center().x else -1.0
			sys.hurt_creature(o, float(dmg), String(atk.get("element", "")), c.owner_pid, Vector2(side * kb, -kb * 0.35))


func _breathe(c: CreatureState, atk: Dictionary, tpos: Vector2) -> void:
	var n := int(atk.get("projectiles", 3))
	var base := (tpos - c.center()).normalized()
	var spread := float(atk.get("spread", 0.3))
	for i in n:
		var a := (float(i) / maxf(n - 1, 1) - 0.5) * spread * 2.0
		sys.spawn_flame(c, base.rotated(a), atk)
	sys.sim.creature_attacked.emit(c.id, "breath")


# ------------------------------------------------------------------ physics

func _physics(c: CreatureState, def: Dictionary, dt: float) -> void:
	var sim := sys.sim
	var m: Dictionary = def["move"]
	var world := sim.world
	var capturing := c.mode == "capturing"
	var step := float(m.get("step", 0.0))
	if m["type"] == "phase":
		# Step 4d: bosses that float straight through tiles (Terraria style). No
		# collision and no gravity; the brain (BossSystem.drive) owns all movement.
		if capturing:
			c.vel = Vector2.ZERO
		elif c.stun > 0.0 and c.mode == "staggered":
			c.vel = c.vel.move_toward(Vector2.ZERO, 600.0 * dt)
		else:
			c.vel = c.vel.move_toward(c.desired, float(c.abil.get("accel", m.get("accel", 400))) * dt)
		c.pos += c.vel * dt
		c.on_ground = false
		c.blocked_x = false
	elif m["type"] == "fly":
		if capturing:
			c.vel = Vector2.ZERO
		elif c.stun > 0.0:
			c.vel = c.vel.move_toward(Vector2.ZERO, 300.0 * dt)
		else:
			c.vel = c.vel.move_toward(c.desired, float(m.get("accel", 400)) * dt)
		var rx := TilePhysics.move_x(world, c.pos, c.size, c.vel.x * dt, 0.0, false)
		c.pos = rx["pos"]
		if rx["blocked"]:
			c.vel.x = 0.0
			c.blocked_x = true
		var ry := TilePhysics.move_y(world, c.pos, c.size, c.vel.y * dt)
		c.pos = ry["pos"]
		if ry["blocked"]:
			c.vel.y = 0.0
	else:
		if capturing:
			c.vel.x = 0.0
		elif c.stun > 0.0:
			c.vel.x = move_toward(c.vel.x, 0.0, 380.0 * dt)
		elif m["type"] == "hop" and not c.possessed:
			c.hop_t -= dt
			if c.on_ground:
				c.vel.x = move_toward(c.vel.x, 0.0, 900.0 * dt)
				if c.hop_t <= 0.0 and c.desired.x != 0.0:
					var iv: Array = m.get("hop_interval", [1.0, 2.0])
					c.hop_t = sim.rng.randf_range(iv[0], iv[1])
					c.vel = Vector2(signf(c.desired.x) * float(m["hop_speed"]), -float(m["hop_height"]))
					c.on_ground = false
		else:
			c.vel.x = move_toward(c.vel.x, c.desired.x, float(c.abil.get("accel", m.get("accel", 500))) * dt)
			if c.want_jump and c.on_ground:
				c.vel.y = -float(m.get("jump_speed", 250))
				c.on_ground = false
		c.want_jump = false
		var wall_climb := false
		var aid: Dictionary = def.get("ai", {})
		if aid.get("climb_walls", false) and c.desired.x != 0.0 and c.stun <= 0.0 and not capturing \
				and TilePhysics.hits_solid(world, c.pos + Vector2(signf(c.desired.x), 0), c.size):
			wall_climb = true
			c.vel.y = float(c.abil.get("wall_vy", -float(aid.get("climb_speed", 55))))
		if not wall_climb:
			c.vel.y = minf(c.vel.y + float(m.get("gravity", 1100)) * dt, 560.0)
		var rx2 := TilePhysics.move_x(world, c.pos, c.size, c.vel.x * dt, step if c.on_ground else 0.0, c.on_ground)
		c.pos = rx2["pos"]
		if rx2["blocked"]:
			c.blocked_x = true
			c.vel.x = 0.0
		var ry2 := TilePhysics.move_y(world, c.pos, c.size, c.vel.y * dt)
		c.pos = ry2["pos"]
		if ry2["blocked"]:
			c.vel.y = 0.0
		c.on_ground = c.vel.y >= 0.0 and TilePhysics.hits_solid(world, c.pos + Vector2(0, 1.0), c.size)
	var max_x := float(world.width * T) - c.size.x
	c.pos.x = clampf(c.pos.x, 0.0, max_x)
	if c.pos.y > float(world.height * T) + 100.0:
		sys.remove_creature(c.id, "void")

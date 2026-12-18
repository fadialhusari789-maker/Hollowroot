class_name Abilities
extends RefCounted
## Monster abilities (step 3). NO nodes, NO rendering. Pure, data-driven, co-op ready:
##
##  * An ability is a block in a creature's data: `abilities.primary` (key F),
##    `abilities.secondary` (key G) and `abilities.passive` (always on while the monster
##    is out). `type` picks the code below; every number is data, and a rare variant
##    can patch any of them.
##  * A player triggers an ability with a COMMAND ({"t": "ability", "slot": "primary"}),
##    validated here: the monster must belong to that player id (owner_pid).
##  * Every effect is plain state on the CreatureState / PlayerState plus one event
##    dictionary on `Simulation.ability_event` ({t: "breath" | "dig_step" | "mount" ...}),
##    so a network host can forward exactly what a local view consumes.
##  * Effects reach other players by RULE, not by special case: a shield covers every
##    player near the boar, a toad launches everyone standing next to it, any player can
##    bounce on any ally toad or ride a "shared" mount. That is how one player's monster
##    combos with another's (see test "ability_combos").

const T := Registry.TILE_SIZE

var sys: CombatSystem
var sim: Simulation


func _init(p_sys: CombatSystem) -> void:
	sys = p_sys
	sim = p_sys.sim


func ability_of(c: CreatureState, slot: String) -> Dictionary:
	return c.def().get("abilities", {}).get(slot, {})


func _event(ev: Dictionary) -> void:
	sim.ability_event.emit(ev)


func _deny(p: PlayerState, msg: String) -> void:
	if p.use_cd <= 0.0:
		p.use_cd = 0.6
		sim.notice.emit(p.id, msg, "warn")


# ------------------------------------------------------------------ commands

## Entry point for the ability keys. Returns true if the ability fired.
func use(pid: int, slot: String) -> bool:
	var p: PlayerState = sim.players.get(pid)
	if p == null or p.dead:
		return false
	var c: CreatureState = sys.creatures.get(p.summoned_id)
	if c == null or c.owner_pid != pid:
		_deny(p, "Summon a monster first (Q)")
		return false
	var ab := ability_of(c, slot)
	var nm: String = c.def()["name"]
	if ab.is_empty() or not ab.has("type") or slot == "passive":
		if slot == "primary":
			_deny(p, "%s has no active ability" % nm)
		return false
	if c.mode == "capturing" or c.stun > 0.0 or c.hp <= 0 or c.abil.has("job"):
		return false
	if c.possessed and String(ab["type"]) in ["mount", "climb"]:
		if slot == "primary":
			_deny(p, "You ARE the %s: %s" % [nm, "you run fast and jump high" if ab["type"] == "mount" else "push into a wall and hold up to climb"])
		return false
	var left := float(c.cd.get(slot, 0.0))
	if left > 0.0:
		_deny(p, "%s: %s ready in %.1fs" % [nm, ab.get("name", slot), left])
		return false
	var ok := false
	match String(ab["type"]):
		"breath":
			ok = _breath(p, c, ab)
		"dig":
			ok = _dig(p, c, ab)
		"flare":
			ok = _flare(p, c, ab)
		"mount":
			ok = toggle_mount(pid)
			if ok:
				return true
		"climb":
			ok = _toggle_climb(p, c)
			if ok:
				return true
		"shield":
			ok = _shield(p, c, ab)
		"charge":
			ok = _charge(p, c, ab)
		"launch":
			ok = _launch(p, c, ab)
		"ore_ping":
			ok = _ping(p, c, ab)
		"buff":
			ok = _buff(p, c, ab)
		"stun":
			ok = _stun(c, ab)
	if ok:
		var cd := float(ab.get("cooldown", 1.0))
		if cd > 0.0:
			c.cd[slot] = cd
		sys.say(c, "ability")
	return ok


func _aim_dir(p: PlayerState, from: Vector2) -> Vector2:
	var aim: Vector2 = p.input.get("aim", Vector2.ZERO)
	var d: Vector2 = aim - from
	if d.length() < 4.0:
		return Vector2(p.facing, 0)
	return d.normalized()


# ---------------------------------------------------------------- per tick

## Timers, passives and running jobs of one creature. Called from CreatureAI.update.
## Returns 0 = no job, 1 = a job drives it (skip the brain, normal physics),
## 2 = a job moves it by itself (skip brain and physics).
func tick_creature(c: CreatureState, dt: float) -> int:
	for k in c.cd.keys():
		c.cd[k] = maxf(0.0, float(c.cd[k]) - dt)
	c.act_t = maxf(0.0, c.act_t - dt)
	if c.act_t <= 0.0 and c.act != "" and not c.abil.has("job"):
		c.act = ""
	for k in ["shield_t", "flare_t", "ping_t"]:
		if c.abil.has(k):
			c.abil[k] = float(c.abil[k]) - dt
			if c.abil[k] <= 0.0:
				c.abil.erase(k)
				if k == "shield_t":
					_event({"t": "shield_down", "cid": c.id, "pid": c.owner_pid})
	if c.owner_pid != 0:
		var pas: Dictionary = ability_of(c, "passive")
		match String(pas.get("type", "")):
			"bounce":
				_bounce_pads(c, pas)
			"ore_sense":
				_ore_sense(c, pas, dt)
	if c.abil.has("job"):
		return _run_job(c, dt)
	return 0


func has_job(c: CreatureState) -> bool:
	return c.abil.has("job")


func _run_job(c: CreatureState, dt: float) -> int:
	var job: Dictionary = c.abil["job"]
	match job["type"]:
		"dig":
			job["t"] += dt
			while job["t"] >= job["step"] and c.abil.has("job"):
				job["t"] -= job["step"]
				if not _dig_step(c, job):
					_end_job(c, "done")
			if c.abil.has("job"):
				c.vel = Vector2.ZERO
				return 2  # the job moves the creature itself: no physics
			return 0
		"charge":
			c.desired.x = float(job["dir"]) * float(job["speed"])
			c.abil["accel"] = 4000.0
			c.facing = int(job["dir"])
			job["left"] -= absf(c.vel.x) * dt
			_charge_hits(c, job)
			if job["left"] <= 0.0 or (c.blocked_x and job["age"] > 0.1):
				var bonk: bool = c.blocked_x and job["left"] > 0.0
				_end_job(c, "bonk" if bonk else "done")
				return 0
			job["age"] += dt
			return 1  # normal physics moves it
	return 0


func _end_job(c: CreatureState, reason: String) -> void:
	if not c.abil.has("job"):
		return
	var job: Dictionary = c.abil["job"]
	c.abil.erase("job")
	c.abil.erase("accel")
	c.mode = "idle"
	c.mode_t = 0.4
	c.act = ""
	c.desired = Vector2.ZERO
	_event({"t": job["type"] + "_end", "cid": c.id, "pid": c.owner_pid, "reason": reason, "pos": c.center()})


func cancel(c: CreatureState) -> void:
	_end_job(c, "cancel")


# --------------------------------------------------------------------- fire

func _breath(p: PlayerState, c: CreatureState, ab: Dictionary) -> bool:
	var dir := _aim_dir(p, c.center())
	if absf(dir.x) > 0.15:
		c.facing = 1 if dir.x > 0.0 else -1
	var n := int(ab.get("projectiles", 4))
	var spread := float(ab.get("spread", 0.4))
	for i in n:
		var a := (float(i) / maxf(n - 1, 1) - 0.5) * spread * 2.0
		sys.spawn_flame(c, dir.rotated(a), ab)
	c.act = "breath"
	c.act_t = 0.4
	sim.creature_attacked.emit(c.id, "breath")
	_event({"t": "breath", "cid": c.id, "pid": c.owner_pid, "dir": dir, "pos": c.center()})
	return true


# --------------------------------------------------------------------- dig

func _dig(p: PlayerState, c: CreatureState, ab: Dictionary) -> bool:
	if c.center().distance_to(p.center()) > float(ab.get("range", 14)) * T:
		_deny(p, "%s is too far away" % c.def()["name"])
		return false
	var d: Vector2 = p.input.get("aim", Vector2.ZERO) - p.center()
	var dir := snap_dir(d, p.facing)
	var origin := Vector2i(floori(p.center().x / T), floori((p.pos.y + p.size.y - 1.0) / T))
	start_dig(c, origin, dir, ab, p.id)
	return true


## Eight-way snap used by the digger: mostly sideways, mostly up/down, or diagonal.
static func snap_dir(d: Vector2, fallback_facing: int) -> Vector2i:
	if d.length() < 6.0:
		return Vector2i(fallback_facing, 0)
	var ax := absf(d.x)
	var ay := absf(d.y)
	var sx := 1 if d.x >= 0.0 else -1
	var sy := 1 if d.y >= 0.0 else -1
	if ay < ax * 0.4:
		return Vector2i(sx, 0)
	if ax < ay * 0.4:
		return Vector2i(0, sy)
	return Vector2i(sx, sy)


func start_dig(c: CreatureState, origin: Vector2i, dir: Vector2i, ab: Dictionary, pid: int) -> void:
	c.abil["job"] = {"type": "dig", "origin": origin, "dir": dir, "k": 0, "t": 0.0, "step": float(ab.get("step_time", 0.11)),
		"len": int(ab.get("length", 8)), "h": int(ab.get("tunnel_h", 3)), "maxh": float(ab.get("max_hardness", 1.5)), "pid": pid}
	c.mode = "ability"
	c.act = "dig"
	c.act_t = 99.0
	c.vel = Vector2.ZERO
	c.target_kind = ""
	_event({"t": "dig_start", "cid": c.id, "pid": pid, "dir": dir, "pos": c.center()})


func brush(t: Vector2i, dir: Vector2i, h: int) -> Array:
	var out: Array = []
	if dir.y == 0:
		for r in h:
			out.append(Vector2i(t.x, t.y - r))
	elif dir.x == 0:
		for dx in range(-1, 2):
			out.append(Vector2i(t.x + dx, t.y))
	else:
		for r in h:
			for dx in [0, -dir.x]:
				out.append(Vector2i(t.x + dx, t.y - r))
	return out


## One step of the tunnel. Returns false when the job is finished.
func _dig_step(c: CreatureState, job: Dictionary) -> bool:
	job["k"] += 1
	var dir: Vector2i = job["dir"]
	var t: Vector2i = job["origin"] + dir * int(job["k"])
	var world := sim.world
	var cells: Array = brush(t, dir, int(job["h"]))
	for cell in cells:
		if not world.in_bounds(cell.x, cell.y):
			return false
		var id := world.get_tile(cell.x, cell.y)
		if id == 0:
			continue
		var hard := Registry.hardness[id]
		if hard < 0.0 or hard > float(job["maxh"]):
			if int(job["pid"]) != 0:
				sim.notice.emit(int(job["pid"]), "Too hard to dig through (%s)" % Registry.tile_def(id).get("name", "?"), "warn")
			return false
	var broke: Array = []
	for cell in cells:
		if world.get_tile(cell.x, cell.y) != 0:
			sim.break_tile(cell.x, cell.y, true)
			broke.append(cell)
	var sz := c.size
	c.pos = Vector2(t.x * T + (T - sz.x) * 0.5, (t.y + 1) * T - sz.y - 1.0)
	c.vel = Vector2.ZERO
	c.facing = dir.x if dir.x != 0 else c.facing
	_event({"t": "dig_step", "cid": c.id, "pid": job["pid"], "tiles": broke, "pos": c.center()})
	return int(job["k"]) < int(job["len"])


# -------------------------------------------------------------------- light

func _flare(_p: PlayerState, c: CreatureState, ab: Dictionary) -> bool:
	c.abil["flare_t"] = float(ab.get("time", 6.0))
	c.act = "flare"
	c.act_t = 0.6
	_event({"t": "flare", "cid": c.id, "pid": c.owner_pid, "pos": c.center()})
	return true


## Step 7 "buff": timed stat modifier on the owner and nearby players (ttl is ticked by Hazards).
func _buff(p: PlayerState, c: CreatureState, ab: Dictionary) -> bool:
	var rad := float(ab.get("radius", 8)) * T
	for q in sim.players.values():
		if q.dead or q.center().distance_to(c.center()) > rad:
			continue
		sim.add_modifier(q.id, {"id": "buff_" + c.def()["id"], "stat": String(ab["stat"]), "mul": float(ab.get("mul", 1.2)), "ttl": float(ab.get("duration", 6.0))})
	c.act = "puff"
	c.act_t = 0.5
	_event({"t": "buff", "cid": c.id, "pid": p.id, "pos": c.center(), "radius": rad})
	return true


## Step 7 "stun": wild creatures in front of the user (cone) cannot act for `time` seconds.
func _stun(c: CreatureState, ab: Dictionary) -> bool:
	var rad := float(ab.get("radius", 6)) * T
	var hit := 0
	for id in sys.creatures:
		var o: CreatureState = sys.creatures[id]
		if o.owner_pid != 0 or o.hp <= 0:
			continue
		var d := o.center() - c.center()
		if d.length() > rad or signf(d.x) != float(c.facing) and absf(d.x) > 8.0:
			continue
		o.stun = maxf(o.stun, float(ab.get("time", 2.0)))
		hit += 1
	c.act = "puff"
	c.act_t = 0.5
	_event({"t": "stun", "cid": c.id, "pid": c.owner_pid, "pos": c.center(), "radius": rad, "hits": hit})
	return true


## Dynamic light sources for Lighting: Array of Vector3i(tile_x, tile_y, level 0..15).
func light_sources() -> Array:
	var out: Array = []
	for id in sys.creatures:
		var c: CreatureState = sys.creatures[id]
		if c.mode == "capturing":
			continue
		var d := c.def()
		var pas: Dictionary = d.get("abilities", {}).get("passive", {})
		var lvl := 0
		if pas.get("type", "") == "light":
			lvl = int(pas.get("level", 12)) if c.owner_pid != 0 else int(pas.get("wild_level", 6))
		var mount: Dictionary = d.get("abilities", {}).get("primary", {})
		if mount.has("glow") and c.owner_pid != 0:
			lvl = maxi(lvl, int(mount["glow"]))
		if c.abil.has("flare_t"):
			lvl = maxi(lvl, int(ability_of(c, "primary").get("level", 15)))
		if lvl > 0:
			out.append(Vector3i(floori(c.center().x / T), floori(c.center().y / T), lvl))
	return out


# -------------------------------------------------------------------- mounts

func mountable(c: CreatureState) -> bool:
	return c.owner_pid != 0 and ability_of(c, "primary").get("type", "") == "mount" and c.hp > 0


## Mount `cid` as player `pid`. Any player may ride a monster whose ability says
## `shared`; otherwise only its owner.
func mount(pid: int, cid: int) -> bool:
	var p: PlayerState = sim.players.get(pid)
	var c: CreatureState = sys.creatures.get(cid)
	if p == null or c == null or p.dead or p.mount_cid != 0 or p.form_cid != 0 or not mountable(c) or c.owner_pid == pid and c.possessed:
		return false
	var ab := ability_of(c, "primary")
	if c.rider_pid != 0:
		_deny(p, "Someone is already riding it")
		return false
	if c.owner_pid != pid and not bool(ab.get("shared", false)):
		_deny(p, "Only its owner can ride it")
		return false
	if c.center().distance_to(p.center()) > float(ab.get("range", 4)) * T:
		_deny(p, "Stand closer to the %s to ride it" % c.def()["name"])
		return false
	if c.mode == "capturing" or c.abil.has("job"):
		return false
	p.mount_cid = cid
	c.rider_pid = pid
	c.mode = "ridden"
	c.target_kind = ""
	p.vel = Vector2.ZERO
	p.climb_on = false
	p.cling = ""
	_event({"t": "mount", "cid": cid, "pid": pid, "owner": c.owner_pid, "pos": c.center()})
	return true


func dismount(pid: int, reason: String = "") -> void:
	var p: PlayerState = sim.players.get(pid)
	if p == null or p.mount_cid == 0:
		return
	var c: CreatureState = sys.creatures.get(p.mount_cid)
	p.mount_cid = 0
	if c != null:
		c.rider_pid = 0
		if c.mode == "ridden":
			c.mode = "idle"
			c.mode_t = 0.5
		c.abil.erase("accel")
	if TilePhysics.hits_solid(sim.world, p.pos, p.size):
		p.pos = sys._free_spot_near(p.pos, p.size)
	p.vel = Vector2(c.vel.x * 0.5 if c != null else 0.0, -140.0 if reason != "bonk" else 60.0)
	p.on_ground = false
	_event({"t": "dismount", "cid": c.id if c != null else 0, "pid": pid, "reason": reason, "pos": p.center()})


## "Interact" key / F on a mount: get off, or hop on the nearest ride (your own first).
func toggle_mount(pid: int) -> bool:
	var p: PlayerState = sim.players.get(pid)
	if p == null or p.dead or p.form_cid != 0:
		return false
	if p.mount_cid != 0:
		dismount(pid, "player")
		return true
	var best: CreatureState = null
	var best_d := INF
	for id in sys.creatures:
		var c: CreatureState = sys.creatures[id]
		if not mountable(c) or c.rider_pid != 0:
			continue
		var ab := ability_of(c, "primary")
		if c.owner_pid != pid and not bool(ab.get("shared", false)):
			continue
		var d := c.center().distance_to(p.center())
		if c.owner_pid == pid:
			d -= 40.0  # prefer your own
		if d < best_d and d <= float(ab.get("range", 4)) * T:
			best = c
			best_d = d
	if best == null:
		_deny(p, "Nothing to ride nearby")
		return false
	return mount(pid, best.id)


## Called from CreatureAI instead of the brain while somebody rides this creature.
func drive_mount(c: CreatureState, _dt: float) -> void:
	var p: PlayerState = sim.players.get(c.rider_pid)
	if p == null or p.dead:
		if p != null:
			dismount(p.id, "dead")
		else:
			c.rider_pid = 0
			c.mode = "idle"
		return
	var ab := ability_of(c, "primary")
	var inp: Dictionary = p.input
	var mv := float(inp.get("move", 0.0))
	c.desired.x = mv * float(ab.get("speed", 280))
	c.abil["accel"] = float(ab.get("accel", 1500))
	if mv != 0.0:
		c.facing = 1 if mv > 0.0 else -1
	if bool(inp.get("jump", false)) and c.on_ground:
		c.vel.y = -float(ab.get("jump_speed", 420))
		c.on_ground = false
		c.act = "jump"
		c.act_t = 0.3


## After creatures moved: put each rider on its mount.
func attach_riders() -> void:
	sys.forms.attach_all()
	for pid in sim.players:
		var p: PlayerState = sim.players[pid]
		if p.mount_cid == 0:
			continue
		var c: CreatureState = sys.creatures.get(p.mount_cid)
		if c == null or c.rider_pid != pid:
			p.mount_cid = 0
			continue
		var saddle := float(ability_of(c, "primary").get("saddle", 8))
		p.pos = Vector2(c.center().x - p.size.x * 0.5, c.pos.y + saddle - p.size.y)
		p.vel = c.vel
		p.on_ground = c.on_ground
		p.facing = c.facing
		p.step_offset = 0.0
		if TilePhysics.hits_solid(sim.world, p.pos, p.size):
			sim.notice.emit(pid, "Bonk! Too low to ride in here", "warn")
			dismount(pid, "bonk")


# --------------------------------------------------------------------- climb

func _toggle_climb(p: PlayerState, c: CreatureState) -> bool:
	p.climb_on = not p.climb_on
	if not p.climb_on:
		p.cling = ""
	_event({"t": "climb", "cid": c.id, "pid": p.id, "on": p.climb_on})
	sim.notice.emit(p.id, "Wall Cling on: push into a wall to climb, press up under a ceiling to hang" if p.climb_on else "Wall Cling off", "info")
	return true


func climb_active(p: PlayerState) -> bool:
	if not p.climb_on or p.mount_cid != 0:
		return false
	var c: CreatureState = sys.creatures.get(p.summoned_id)
	return c != null and c.owner_pid == p.id and ability_of(c, "primary").get("type", "") == "climb" and c.mode != "capturing"


## Movement while the Root Crawler helps: {active, vel}. `up` = jump key, `down` = down key.
func climb_step(p: PlayerState, mv: float, up: bool, down: bool) -> Dictionary:
	var c: CreatureState = sys.creatures.get(p.summoned_id)
	var speed := float(ability_of(c, "primary").get("speed", 110))
	var w := sim.world
	var left_wall := TilePhysics.hits_solid(w, p.pos + Vector2(-1, 0), p.size)
	var right_wall := TilePhysics.hits_solid(w, p.pos + Vector2(1, 0), p.size)
	var ceil_ := TilePhysics.hits_solid(w, p.pos + Vector2(0, -1), p.size)
	var wall := 0
	if left_wall:
		wall = -1
	if right_wall:
		wall = 1
	if mv < 0.0 and left_wall:
		wall = -1
	elif mv > 0.0 and right_wall:
		wall = 1
	var now := ""
	if ceil_ and ((p.cling == "ceil" and not down) or (up and p.cling != "wall")):
		now = "ceil"
	elif wall != 0 and (p.cling == "wall" or (mv != 0.0 and int(signf(mv)) == wall)):
		if not (mv != 0.0 and int(signf(mv)) == -wall) and not (p.on_ground and down):
			now = "wall"
	var v := Vector2.ZERO
	if now == "ceil":
		v = Vector2(mv * speed, -20.0)
	elif now == "wall":
		v = Vector2(float(wall) * 30.0, (speed if down else 0.0) - (speed if up else 0.0))
		p.facing = wall
	if now != p.cling:
		p.cling = now
		_event({"t": "cling", "pid": p.id, "cid": c.id, "kind": now})
	return {"active": now != "", "vel": v}


func clear_climb(p: PlayerState) -> void:
	if p.cling != "" or p.climb_on:
		p.cling = ""
		if p.climb_on:
			p.climb_on = false
			_event({"t": "climb", "cid": 0, "pid": p.id, "on": false})


# -------------------------------------------------------------------- shield

func _shield(p: PlayerState, c: CreatureState, ab: Dictionary) -> bool:
	c.abil["shield_t"] = float(ab.get("duration", 4.0))
	c.act = "shield"
	c.act_t = float(ab.get("duration", 4.0))
	_event({"t": "shield_up", "cid": c.id, "pid": p.id, "pos": c.center(), "radius": float(ab.get("radius", 4.5))})
	return true


## Fraction (0..1) of damage blocked for `p` by any raised shield nearby (any owner).
func shield_block(p: PlayerState) -> float:
	var best := 0.0
	for id in sys.creatures:
		var c: CreatureState = sys.creatures[id]
		if c.owner_pid == 0 or not c.abil.has("shield_t"):
			continue
		var ab := ability_of(c, "primary")
		if ab.get("type", "") != "shield":
			continue
		if c.center().distance_to(p.center()) <= float(ab.get("radius", 4.5)) * T:
			best = maxf(best, float(ab.get("block", 0.85)))
	return best


func _charge(p: PlayerState, c: CreatureState, ab: Dictionary) -> bool:
	if not c.on_ground:
		_deny(p, "Boar must be on the ground to charge")
		return false
	var dir := _aim_dir(p, c.center())
	var d := 1 if dir.x >= 0.0 else -1
	c.abil["job"] = {"type": "charge", "dir": d, "left": float(ab.get("distance", 8)) * T, "speed": float(ab.get("speed", 330)),
		"damage": float(ab.get("damage", 14)), "kb": float(ab.get("knockback", 240)), "pid": p.id, "hit": [], "age": 0.0}
	c.mode = "ability"
	c.act = "charge"
	c.act_t = 99.0
	c.target_kind = ""
	_event({"t": "charge", "cid": c.id, "pid": p.id, "dir": d, "pos": c.center()})
	return true


func _charge_hits(c: CreatureState, job: Dictionary) -> void:
	for id in sys.creatures.keys():
		var o: CreatureState = sys.creatures.get(id)
		if o == null or o.owner_pid != 0 or o.mode == "capturing" or job["hit"].has(id):
			continue
		if c.rect().grow(3.0).intersects(o.rect()):
			job["hit"].append(id)
			var side := float(job["dir"])
			sys.hurt_creature(o, float(job["damage"]), "", int(job["pid"]), Vector2(side * float(job["kb"]), -float(job["kb"]) * 0.5))
			_event({"t": "charge_hit", "cid": c.id, "pid": job["pid"], "target": id, "pos": o.center()})


# -------------------------------------------------------------------- spores

func _launch(p: PlayerState, c: CreatureState, ab: Dictionary) -> bool:
	var radius := float(ab.get("radius", 3.5)) * T
	if c.center().distance_to(p.center()) > radius:
		_deny(p, "Stand next to your Spore Toad (within %d tiles)" % roundi(float(ab.get("radius", 3.5))))
		return false
	var hit: Array = []
	for pid in sim.players:
		var q: PlayerState = sim.players[pid]
		if q.dead or c.center().distance_to(q.center()) > radius:
			continue
		if q.mount_cid != 0:
			dismount(pid, "launch")
		q.vel.y = -float(ab.get("speed", 560))
		q.on_ground = false
		q.jumping = false
		q.coyote = 0.0
		q.cling = ""
		hit.append(pid)
	c.act = "puff"
	c.act_t = 0.6
	c.vel.y = -60.0
	_event({"t": "launch", "cid": c.id, "pid": p.id, "pids": hit, "pos": c.center()})
	return true


func _bounce_pads(c: CreatureState, pas: Dictionary) -> void:
	if c.mode == "capturing":
		return
	var top := c.pos.y
	for pid in sim.players:
		var p: PlayerState = sim.players[pid]
		if p.dead or p.mount_cid != 0 or p.form_cid == c.id or p.vel.y < 60.0:
			continue
		var feet := p.pos.y + p.size.y
		if feet < top - 3.0 or feet > top + 12.0:
			continue
		if p.pos.x + p.size.x < c.pos.x or p.pos.x > c.pos.x + c.size.x:
			continue
		var spd := float(pas.get("speed_jump", 520)) if bool(p.input.get("jump", false)) else float(pas.get("speed", 430))
		p.vel.y = -spd
		p.pos.y = top - p.size.y - 1.0
		p.on_ground = false
		p.jumping = false
		p.coyote = 0.0
		c.act = "squish"
		c.act_t = 0.3
		_event({"t": "bounce", "cid": c.id, "pid": pid, "owner": c.owner_pid, "pos": c.center()})


# ------------------------------------------------------------------ ore sense

func _ping(p: PlayerState, c: CreatureState, ab: Dictionary) -> bool:
	c.abil["ping_t"] = float(ab.get("duration", 5.0))
	c.abil["scan_t"] = 0.0
	c.act = "ping"
	c.act_t = 0.6
	_event({"t": "ore_ping", "cid": c.id, "pid": p.id, "pos": c.center()})
	return true


func _ore_sense(c: CreatureState, pas: Dictionary, dt: float) -> void:
	c.abil["scan_t"] = float(c.abil.get("scan_t", 0.0)) - dt
	if c.abil["scan_t"] > 0.0:
		return
	c.abil["scan_t"] = float(pas.get("interval", 0.7))
	var radius := float(pas.get("radius", 20))
	if c.abil.has("ping_t"):
		radius *= float(ability_of(c, "primary").get("radius_mult", 1.7))
	c.abil["ores"] = scan_ores(c.center(), radius)


## Ore tiles within `radius_tiles` of a point, in chunks that are already loaded
## (it never generates terrain). Seen through walls: that is the ability.
func scan_ores(pos: Vector2, radius_tiles: float) -> Array:
	var w := sim.world
	var out: Array = []
	var cx := floori(pos.x / T)
	var cy := floori(pos.y / T)
	var r := ceili(radius_tiles)
	var r2 := radius_tiles * radius_tiles
	for ty in range(maxi(cy - r, 0), mini(cy + r, w.height - 1) + 1):
		for tx in range(maxi(cx - r, 0), mini(cx + r, w.width - 1) + 1):
			var dx := tx - cx
			var dy := ty - cy
			if dx * dx + dy * dy > r2:
				continue
			if not w.has_chunk(tx >> WorldData.CHUNK_SHIFT, ty >> WorldData.CHUNK_SHIFT):
				continue
			if Registry.ore[w.get_tile(tx, ty)] == 1:
				out.append(Vector2i(tx, ty))
	return out


## Ore tiles currently highlighted for a player by any of their Crystal Bats.
func sensed_ores(pid: int) -> Array:
	var out: Array = []
	for id in sys.creatures:
		var c: CreatureState = sys.creatures[id]
		# Step 6b: ore only lights up while the Crystal Ping is active (no permanent glow).
		if c.owner_pid == pid and c.abil.has("ores") and c.abil.has("ping_t") and c.mode != "capturing":
			out.append_array(c.abil["ores"])
	return out

class_name MiniBoss
extends RefCounted
## Step 7 mini-bosses (Archive Warden, Tide Guardian, Gravedigger, Lantern Keeper, Brass Overseer).
## An ordinary wild CreatureState whose definition has a `miniboss` block (data/creatures_step7.json):
## phases at health fractions, weighted attacks of a few TYPES (ring, fan, aimed, summon, pull),
## wind-up telegraphs and cooldowns, all numbers in data. The creature walks and bites through the
## normal CreatureAI; this class only adds the special attacks. Everything is a plain dictionary on
## `CreatureState.abil["mb"]` and events on the campaign story signal, so a co-op host forwards the
## same things. Deterministic (uses the simulation RNG).

const T := Registry.TILE_SIZE

var camp: Campaign
var sim: Simulation


func _init(p_camp: Campaign) -> void:
	camp = p_camp
	sim = p_camp.sim


func tick(dt: float) -> void:
	for id in sim.creatures.keys():
		var c: CreatureState = sim.creatures.get(id)
		if c == null or c.owner_pid != 0:
			continue
		var mbd: Dictionary = c.def().get("miniboss", {})
		if mbd.is_empty():
			continue
		_drive(c, mbd, dt)


func _state(c: CreatureState) -> Dictionary:
	if not c.abil.has("mb"):
		c.abil["mb"] = {"engaged": false, "phase": 0, "cd": {}, "cur": "", "t": 0.0, "queue": [], "used": {}, "idle": 0.0, "gap": 1.0, "pull": 0.0, "pull_dir": 0.0}
	return c.abil["mb"]


func _nearest(c: CreatureState, rng_tiles: float) -> PlayerState:
	var best: PlayerState = null
	var bd := rng_tiles * T
	for p in sim.players.values():
		if p.dead:
			continue
		var d: float = p.center().distance_to(c.center())
		if d < bd:
			bd = d
			best = p
	return best


func _drive(c: CreatureState, mbd: Dictionary, dt: float) -> void:
	var mb := _state(c)
	var tgt := _nearest(c, float(mbd.get("arena_range", 22)))
	if tgt == null:
		mb["idle"] = float(mb["idle"]) + dt
		if bool(mb["engaged"]) and float(mb["idle"]) > 8.0:
			# nobody is fighting it any more: it resets to full health
			mb["engaged"] = false
			mb["cur"] = ""
			mb["queue"] = []
			c.hp = c.hp_max
			mb["phase"] = 0
			c.abil["speed_mult"] = 1.0
		return
	mb["idle"] = 0.0
	if not bool(mb["engaged"]):
		mb["engaged"] = true
		mb["gap"] = 1.5
		camp.emit_event({"t": "miniboss_awake", "sfx": "boss_roar", "pid": 0, "name": String(c.def().get("name", "")), "pos": c.center()})
	for k in mb["cd"].keys():
		mb["cd"][k] = maxf(0.0, float(mb["cd"][k]) - dt)
	mb["gap"] = maxf(0.0, float(mb["gap"]) - dt)
	_update_phase(c, mbd, mb)
	_update_pull(c, mb, dt)
	# queued shots of an "aimed" attack
	if not mb["queue"].is_empty():
		mb["queue"][0]["t"] = float(mb["queue"][0]["t"]) - dt
		if float(mb["queue"][0]["t"]) <= 0.0:
			var shot: Dictionary = mb["queue"].pop_front()
			_fire(c, shot["atk"], tgt.center() - c.center(), 0.0)
		return
	if String(mb["cur"]) != "":
		c.vel.x *= 0.5
		mb["t"] = float(mb["t"]) - dt
		if float(mb["t"]) <= 0.0:
			var name := String(mb["cur"])
			mb["cur"] = ""
			c.act = ""
			_execute(c, mbd["attacks"][name], name, mb, tgt)
		return
	if float(mb["gap"]) > 0.0:
		return
	var pick := _pick(mbd, mb)
	if pick == "":
		return
	var atk: Dictionary = mbd["attacks"][pick]
	mb["cur"] = pick
	mb["t"] = float(atk.get("windup", 0.6))
	mb["cd"][pick] = float(atk.get("cooldown", 4.0))
	mb["gap"] = 1.0
	c.act = "windup"
	c.act_t = float(atk.get("windup", 0.6))
	camp.emit_event({"t": "mb_telegraph", "pid": 0, "kind": String(atk["type"]), "pos": c.center(), "radius": float(atk.get("radius", 5)) * T, "time": float(atk.get("windup", 0.6)), "cid": c.id})


func _update_phase(c: CreatureState, mbd: Dictionary, mb: Dictionary) -> void:
	var frac := float(c.hp) / float(maxi(1, c.hp_max))
	var ph: Array = mbd["phases"]
	var idx := 0
	for i in ph.size():
		if frac <= float(ph[i]["from"]) + 0.0001:
			idx = i
	if idx != int(mb["phase"]):
		mb["phase"] = idx
		c.abil["speed_mult"] = float(ph[idx].get("speed_mult", 1.0))
		camp.emit_event({"t": "miniboss_phase", "sfx": "boss_phase", "pid": 0, "name": String(c.def().get("name", "")), "phase": idx + 1, "pos": c.center()})
		for pid in sim.players:
			sim.notice.emit(pid, "%s grows fiercer!" % String(c.def().get("name", "")), "warn")


func _pick(mbd: Dictionary, mb: Dictionary) -> String:
	var w: Dictionary = mbd["phases"][int(mb["phase"])]["attacks"]
	var opts: Array = []
	var total := 0.0
	for k in w:
		var atk: Dictionary = mbd["attacks"][k]
		if float(w[k]) <= 0.0 or float(mb["cd"].get(k, 0.0)) > 0.0:
			continue
		if bool(atk.get("once", false)) and mb["used"].has(k):
			continue
		opts.append([k, float(w[k])])
		total += float(w[k])
	if opts.is_empty():
		return ""
	var r := sim.rng.randf() * total
	for o in opts:
		r -= o[1]
		if r <= 0.0:
			return o[0]
	return opts[0][0]


func _execute(c: CreatureState, atk: Dictionary, name: String, mb: Dictionary, tgt: PlayerState) -> void:
	var scale := 1.0 + 0.0
	match String(atk["type"]):
		"ring":
			var rad := float(atk["radius"]) * T
			for p in sim.players.values():
				if p.dead:
					continue
				var d: Vector2 = p.center() - c.center()
				if d.length() <= rad and absf(d.y) < rad * 0.75:
					sim.combat.hurt_player(p, int(atk["damage"]), c.center(), float(atk.get("knockback", 260)), c.id)
			camp.emit_event({"t": "mb_ring", "pid": 0, "pos": c.center(), "radius": rad, "sfx": "hammer_smash"})
		"fan":
			var n := int(atk["count"])
			for i in n:
				var f := 0.0 if n == 1 else (float(i) / float(n - 1) - 0.5) * 2.0 * float(atk["spread"])
				_fire(c, atk, tgt.center() - c.center(), f)
		"aimed":
			for i in int(atk["count"]):
				mb["queue"].append({"t": float(atk["gap"]) * (1.0 if i > 0 else 0.0), "atk": atk})
		"summon":
			var alive := 0
			for id in sim.creatures:
				var q: CreatureState = sim.creatures[id]
				if q.owner_pid == 0 and q.abil.get("mb_summoner", 0) == c.id:
					alive += 1
			if alive < 6:
				for i in int(atk["count"]):
					var off := (float(i) - float(int(atk["count"]) - 1) * 0.5) * 36.0
					var q2 := sim.combat.spawn_creature(String(atk["kind"]), c.pos + Vector2(off, 0), 0, -1, "")
					if q2 != null:
						q2.abil["mb_summoner"] = c.id
			if bool(atk.get("once", false)):
				mb["used"][name] = true
			camp.emit_event({"t": "mb_summon", "pid": 0, "pos": c.center(), "sfx": "boss_summon"})
		"pull":
			mb["pull"] = float(atk.get("duration", 2.0))
			mb["pull_atk"] = atk
			camp.emit_event({"t": "mb_pull", "sfx": "spirit_gate_hum", "pid": 0, "pos": c.center(), "radius": float(atk["radius"]) * T})


func _fire(c: CreatureState, atk: Dictionary, dir_to: Vector2, spread: float) -> void:
	var dir := dir_to.normalized() if dir_to.length() > 1.0 else Vector2(c.facing, 0)
	dir = dir.rotated(spread)
	sim.combat._spawn_projectile({
		"kind": "bolt", "team": "wild", "owner_pid": 0, "owner_cid": c.id,
		"pos": c.center(), "vel": dir * float(atk["speed"]),
		"damage": float(atk["damage"]), "element": String(atk.get("element", "")),
		"ttl": float(atk.get("ttl", 1.2)), "radius": float(atk.get("radius", 6)),
		"gravity": 0.0, "kb": 140.0, "pierce": false,
	})


func _update_pull(c: CreatureState, mb: Dictionary, dt: float) -> void:
	if float(mb["pull"]) <= 0.0:
		return
	mb["pull"] = float(mb["pull"]) - dt
	var atk: Dictionary = mb.get("pull_atk", {})
	var rad := float(atk.get("radius", 12)) * T
	var st := float(atk.get("strength", 300))
	for p in sim.players.values():
		if p.dead or p.admin_fly:
			continue
		var d: float = c.center().x - p.center().x
		if absf(d) < rad and absf(c.center().y - p.center().y) < rad * 0.6:
			p.vel.x = move_toward(p.vel.x, signf(d) * st * 0.6, st * dt)

class_name BossSystem
extends RefCounted
## The Grove Guardian fight (step 4b). Authoritative, NO nodes. The boss is an
## ordinary wild CreatureState (so swords, spells, fire, monster abilities and
## shapeshifted players all hit it with no special cases); this class is its brain
## and owns the fight state: phases, telegraphed attacks, hazards, minions, scaling
## by player count, reset, victory and loot.
##
## Views draw `hazards` (plain dictionaries) and the boss creature; everything else
## is announced through Campaign.story_event, so a network host can forward it.

const T := Registry.TILE_SIZE

var camp  # Campaign (untyped: avoids a class cycle)
var sim: Simulation
var cfg: Dictionary  # data/boss.json
var st: Structures

var state := "dormant"  # dormant, intro, fight, roar, defeated
var cid := 0  # boss creature id while awake
var phase := 0  # index into guardian.phases
var participants: Array = []  # pids that joined the fight
var player_scale := 1  # number of players the hp is scaled for
var base_hp_max := 0
var attack: Dictionary = {}  # current attack {id, def, stage, t, ...}
var hazards: Array = []  # [{type, ...}] read by the view
var minions: Array = []  # creature ids
var next_attack_t := 0.0
var state_t := 0.0
var exposed_t := 0.0
var exposed_bonus := 0.0
var flare_cd := 0.0
var summon_cd := 0.0
var reset_t := 0.0
var saplings: Array = []  # [{cid, t}]
var history: Array = []  # attack ids used (tests / debug)
var _bonus_guard := false
var _next_hazard := 1


func _init(p_camp, p_cfg: Dictionary) -> void:
	camp = p_camp
	sim = camp.sim
	cfg = p_cfg
	st = camp.structures
	sim.damage_dealt.connect(_on_damage)
	sim.creature_died.connect(_on_creature_died)
	sim.creature_removed.connect(_on_creature_removed)
	sim.ability_event.connect(_on_ability)


func g() -> Dictionary:
	return cfg["guardian"]


func boss() -> CreatureState:
	return sim.creatures.get(cid)


func defeated() -> bool:
	return state == "defeated"


func phase_def() -> Dictionary:
	return g()["phases"][phase]


func _scale_value(key: String, n: int) -> float:
	var arr: Array = g()["scaling"][key]
	return float(arr[clampi(n - 1, 0, arr.size() - 1)])


func _cd_mult() -> float:
	return _scale_value("cooldown_mult", player_scale) * float(phase_def().get("cooldown_mult", 1.0))


## Players standing in (or near) the arena who are alive.
func players_in_arena(margin: float = 0.0) -> Array:
	var out: Array = []
	for pid in sim.players:
		var p: PlayerState = sim.players[pid]
		if not p.dead and st.in_arena(p.center(), margin):
			out.append(pid)
	return out


# ------------------------------------------------------------------- flow

func tick(dt: float) -> void:
	if not st.active:
		return
	flare_cd = maxf(0.0, flare_cd - dt)
	_tick_saplings(dt)
	match state:
		"dormant":
			var trig := float(cfg["arena"]["trigger_half_width"]) * T
			for pid in players_in_arena():
				var p: PlayerState = sim.players[pid]
				if absf(p.center().x - st.arena_center_px().x) <= trig:
					start_fight()
					break
		"intro", "fight", "roar":
			_tick_fight(dt)
		_:
			pass
	_tick_hazards(dt)


## Wakes the Guardian (player walked in, touched the seal, or a debug key).
func start_fight() -> bool:
	if state != "dormant" or not st.active:
		return false
	var def := Registry.creature_def(String(g()["creature"]))
	var sz := Vector2(def["size"][0], def["size"][1])
	var c0 := st.arena_center_px()
	var c := sim.combat.spawn_creature(String(g()["creature"]), Vector2(c0.x - sz.x * 0.5, c0.y - sz.y - 1.0), 0, -1, "")
	cid = c.id
	participants = players_in_arena(4.0)
	player_scale = maxi(1, participants.size())
	base_hp_max = int(def["hp"])
	c.hp_max = roundi(base_hp_max * _scale_value("hp_mult", player_scale))
	c.hp = c.hp_max
	c.mode = "intro"
	c.facing = -1
	phase = 0
	attack = {}
	hazards = []
	minions = []
	exposed_t = 0.0
	summon_cd = 6.0
	state = "intro"
	state_t = float(g()["intro_time"])
	reset_t = 0.0
	camp.emit_event({"t": "banner", "pid": 0, "text": camp.line("awaken"), "kind": "boss"})
	camp.emit_event({"t": "boss_awake", "cid": cid, "players": player_scale})
	return true


func _tick_fight(dt: float) -> void:
	var c := boss()
	if c == null:
		reset_fight()
		return
	state_t = maxf(0.0, state_t - dt)
	exposed_t = maxf(0.0, exposed_t - dt)
	summon_cd = maxf(0.0, summon_cd - dt)
	# Late joiners make the Guardian sturdier (keeps the current health fraction).
	for pid in players_in_arena(2.0):
		if not participants.has(pid):
			participants.append(pid)
	var n := maxi(1, participants.filter(func(q): return sim.players.has(q)).size())
	if n > player_scale:
		var frac := float(c.hp) / float(maxi(c.hp_max, 1))
		player_scale = n
		c.hp_max = roundi(base_hp_max * _scale_value("hp_mult", player_scale))
		c.hp = maxi(1, roundi(c.hp_max * frac))
		camp.emit_event({"t": "boss_scaled", "cid": cid, "players": n})
	# Everyone gone or down for a while: the Guardian goes back to sleep.
	var lea := float(cfg["arena"]["leash_tiles"])
	if players_in_arena(lea).is_empty():
		reset_t += dt
		if reset_t >= float(cfg["arena"]["reset_after"]):
			reset_fight()
			return
	else:
		reset_t = 0.0
	_contact_damage(c)
	if state == "intro":
		c.mode = "intro"
		if state_t <= 0.0:
			state = "fight"
			c.mode = "idle"
			next_attack_t = 0.8
		return
	if state == "roar":
		c.mode = "roar"
		if state_t <= 0.0:
			state = "fight"
			c.mode = "idle"
			next_attack_t = 0.6
		return
	# Phase changes at health thresholds.
	var frac2 := float(c.hp) / float(maxi(c.hp_max, 1))
	var phases: Array = g()["phases"]
	if phase + 1 < phases.size() and frac2 <= float(phases[phase + 1]["from"]):
		phase += 1
		_cancel_attack()
		state = "roar"
		state_t = float(g()["phase_roar_time"])
		c.mode = "roar"
		_roar_push(c)
		camp.emit_event({"t": "banner", "pid": 0, "text": camp.line("phase_%d" % (phase + 1)), "kind": "boss"})
		camp.emit_event({"t": "boss_phase", "cid": cid, "phase": phase + 1})
		return
	c.abil["phase"] = phase
	if attack.is_empty():
		next_attack_t -= dt
		if next_attack_t <= 0.0 and c.stun <= 0.0:
			_begin_attack(_pick_attack())
	else:
		_tick_attack(dt)


func reset_fight() -> void:
	var c := boss()
	if c != null:
		sim.combat.remove_creature(c.id, "boss_reset")
	for m in minions:
		if sim.creatures.has(m):
			sim.combat.remove_creature(m, "boss_reset")
	minions = []
	attack = {}
	hazards = []
	cid = 0
	participants = []
	state = "dormant"
	camp.emit_event({"t": "banner", "pid": 0, "text": camp.line("reset"), "kind": "info"})
	camp.emit_event({"t": "boss_reset"})


func _roar_push(c: CreatureState) -> void:
	var push := float(g()["roar_push"])
	for pid in players_in_arena(2.0):
		var p: PlayerState = sim.players[pid]
		var side := signf(p.center().x - c.center().x)
		if side == 0.0:
			side = 1.0
		if absf(p.center().x - c.center().x) < 7.0 * T:
			p.vel = Vector2(side * push, -180.0)
			p.knock_time = 0.25
			p.on_ground = false


func _contact_damage(c: CreatureState) -> void:
	var ct: Dictionary = g()["contact"]
	var r := c.rect().grow(-4.0)
	for pid in sim.players:
		var p: PlayerState = sim.players[pid]
		if not p.dead and r.intersects(p.rect()):
			sim.combat.hurt_player(p, int(ct["damage"]), c.center(), float(ct["knockback"]), c.id)


## Movement brain, called by CreatureAI for creatures whose ai.style is "boss".
func drive(c: CreatureState, _dt: float) -> void:
	c.desired = Vector2.ZERO
	if c.id != cid or state != "fight" or not attack.is_empty() and attack.get("stage", "") != "recover":
		return
	var tgt := _nearest_participant(c.center())
	if tgt == null:
		return
	var dx: float = tgt.center().x - c.center().x
	if absf(dx) > 2.0:
		c.facing = 1 if dx > 0.0 else -1
	var keep := float(g()["keep_distance"]) * T
	var sp := float(g()["walk_speed"]) * float(phase_def().get("speed_mult", 1.0))
	if absf(dx) > keep:
		c.desired.x = signf(dx) * sp
	# Stay inside the arena.
	var minx := float(st.arena_x0 + 3) * T
	var maxx := float(st.arena_x1 - 2) * T - c.size.x
	if (c.pos.x <= minx and c.desired.x < 0.0) or (c.pos.x >= maxx and c.desired.x > 0.0):
		c.desired.x = 0.0


func _nearest_participant(from: Vector2) -> PlayerState:
	var best: PlayerState = null
	var bd := INF
	for pid in sim.players:
		var p: PlayerState = sim.players[pid]
		if p.dead or not st.in_arena(p.center(), 6.0):
			continue
		var d := p.center().distance_to(from)
		if d < bd:
			bd = d
			best = p
	return best


# ---------------------------------------------------------------- attacks

func _pick_attack() -> String:
	var weights: Dictionary = phase_def()["attacks"]
	var total := 0.0
	var opts: Array = []
	var last := String(history[-1]) if history.size() > 0 else ""
	for id in weights:
		var w := float(weights[id])
		if id == last:
			w *= 0.35  # rarely the same attack twice in a row
		if id == "summon" and (summon_cd > 0.0 or _alive_minions() >= _max_minions()):
			continue
		opts.append([id, w])
		total += w
	var r := sim.rng.randf() * total
	for o in opts:
		r -= o[1]
		if r <= 0.0:
			return o[0]
	return opts[0][0]


func _alive_minions() -> int:
	minions = minions.filter(func(m): return sim.creatures.has(m))
	return minions.size()


func _max_minions() -> int:
	return int(cfg["attacks"]["summon"]["max_alive"]) + player_scale - 1


func _begin_attack(id: String) -> void:
	var c := boss()
	var a: Dictionary = cfg["attacks"][id]
	var windup := float(a.get("windup", 1.0)) * (0.85 if phase >= 2 else 1.0)
	attack = {"id": id, "def": a, "stage": "windup", "t": windup, "windup": windup}
	history.append(id)
	c.mode = "windup"
	c.act = id
	c.act_t = windup
	var floor_y := float(st.arena_floor * T)
	match String(a["type"]):
		"slam":
			var area := float(a["area"]) * T
			_add_hazard({"type": "warn_rect", "rect": Rect2(c.center().x - area, floor_y - 3 * T, area * 2.0, 3 * T), "t": windup, "max": windup})
		"spikes":
			var spots: Array = []
			for pid in participants:
				var p: PlayerState = sim.players.get(pid)
				if p != null and not p.dead and st.in_arena(p.center(), 4.0):
					for i in int(a.get("per_player", 1)):
						spots.append(p.center().x + (i * 3 * T if i > 0 else 0.0))
			if phase >= 2:
				for i in int(a.get("phase3_extra", 0)):
					spots.append(c.center().x + sim.rng.randf_range(-12, 12) * T)
			var spikes: Array = []
			for x in spots:
				var gy := _ground_below(Vector2(x, _player_feet_near(x)))
				var w := float(a["width"]) * T
				var hz := _add_hazard({"type": "spike", "x": x, "ground": gy, "w": w, "h": float(a["height_px"]), "t": windup, "max": windup, "stage": "warn", "hit": []})
				spikes.append(hz["id"])
			attack["spikes"] = spikes
		"sweep":
			var lanes: Dictionary = a["lanes"]
			var lane := "low" if sim.rng.randf() < 0.5 else "high"
			var lr: Array = lanes[lane]
			attack["lane"] = lane
			var band := Rect2(float(st.arena_x0) * T, floor_y - float(lr[1]), float(st.arena_x1 - st.arena_x0 + 1) * T, float(lr[1]) - float(lr[0]))
			attack["band"] = band
			_add_hazard({"type": "warn_band", "rect": band, "t": windup, "max": windup, "lane": lane})
		"spores":
			var n := int(a["count"]) + int(a.get("per_player", 0)) * (player_scale - 1)
			var targets := participants.filter(func(q): return sim.players.has(q) and not sim.players[q].dead)
			var spots2: Array = []
			for i in n:
				var base := c.center()
				if not targets.is_empty():
					base = sim.players[targets[i % targets.size()]].center()
				spots2.append(base + Vector2(sim.rng.randf_range(-3, 3) * T, sim.rng.randf_range(-1.5, 0.5) * T))
			attack["spots"] = spots2
			for sp in spots2:
				_add_hazard({"type": "warn_circle", "pos": sp, "r": float(a["radius"]) * T, "t": windup, "max": windup})
		"eruption":
			attack["wave"] = 0
			_eruption_wave(a, windup)
		_:
			pass
	camp.emit_event({"t": "boss_attack", "cid": cid, "attack": id, "windup": windup})


func _player_feet_near(x: float) -> float:
	var best := float(st.arena_floor * T) - 4.0
	var bd := INF
	for pid in sim.players:
		var p: PlayerState = sim.players[pid]
		var d := absf(p.center().x - x)
		if not p.dead and d < bd:
			bd = d
			best = p.pos.y + p.size.y - 2.0
	return best


## Pixel y of the top of the first solid tile at or below `pos`.
func _ground_below(pos: Vector2) -> float:
	var tx := floori(pos.x / T)
	var ty := floori(pos.y / T)
	for i in 14:
		if sim.world.is_solid(tx, ty + i):
			return float((ty + i) * T)
	return float(st.arena_floor * T)


func _eruption_wave(a: Dictionary, windup: float) -> void:
	var lw := int(a["lane_width"])
	var every := int(a["safe_every"])
	var off := sim.rng.randi_range(0, every - 1)
	var w := int(attack.get("wave", 0))
	var lane_i := 0
	var ids: Array = []
	var x := st.arena_x0 + 1
	while x + lw <= st.arena_x1:
		if (lane_i + off + w) % every != 0:
			var hz := _add_hazard({"type": "spike", "x": (x + lw * 0.5) * T, "ground": float(st.arena_floor * T), "w": float(lw * T) - 6.0, "h": 52.0, "t": windup, "max": windup, "stage": "warn", "hit": []})
			ids.append(hz["id"])
		x += lw
		lane_i += 1
	attack["spikes"] = ids


func _tick_attack(dt: float) -> void:
	var c := boss()
	var a: Dictionary = attack["def"]
	attack["t"] = float(attack["t"]) - dt
	if attack["stage"] == "windup":
		c.desired = Vector2.ZERO
		if float(attack["t"]) <= 0.0:
			attack["stage"] = "active"
			c.mode = "attack"
			c.act_t = 0.5
			_execute(c, a)
			if attack.is_empty():
				return
	elif attack["stage"] == "active":
		if float(attack["t"]) <= 0.0:
			if String(a["type"]) == "eruption" and int(attack["wave"]) + 1 < int(a["waves"]):
				attack["wave"] = int(attack["wave"]) + 1
				var wu := float(a["gap"])
				attack["stage"] = "windup"
				attack["t"] = wu
				_eruption_wave(a, wu)
				c.mode = "windup"
				return
			if a.has("exposed"):
				_expose(float(a["exposed"]), float(a["exposed_bonus"]))
			attack["stage"] = "recover"
			var rec: Array = g()["recover"]
			attack["t"] = sim.rng.randf_range(float(rec[0]), float(rec[1])) * _cd_mult() + (float(a["exposed"]) if a.has("exposed") else 0.0)
			c.mode = "recover" if exposed_t <= 0.0 else "exposed"
	elif attack["stage"] == "recover":
		if exposed_t <= 0.0 and c.mode == "exposed":
			c.mode = "idle"
		if float(attack["t"]) <= 0.0:
			attack = {}
			c.mode = "idle"
			c.act = ""
			next_attack_t = 0.15


func _expose(time: float, bonus: float) -> void:
	exposed_t = time
	exposed_bonus = bonus
	var c := boss()
	if c != null:
		c.mode = "exposed"
	if time >= 2.0:
		camp.emit_event({"t": "banner", "pid": 0, "text": camp.line("exposed"), "kind": "good"})


func _execute(c: CreatureState, a: Dictionary) -> void:
	var floor_y := float(st.arena_floor * T)
	match String(a["type"]):
		"slam":
			attack["t"] = 0.35
			var area := float(a["area"]) * T
			_hit_rect(Rect2(c.center().x - area, floor_y - 3 * T, area * 2.0, 3 * T), int(a["damage"]), c.center(), float(a["knockback"]), 0.0)
			var wv: Dictionary = a["wave"]
			for d in [-1, 1]:
				_add_hazard({"type": "wave", "x": c.center().x + d * area * 0.6, "dir": d, "y": floor_y, "h": float(wv["height_px"]), "speed": float(wv["speed"]), "t": float(wv["time"]), "max": float(wv["time"]), "damage": int(wv["damage"]), "kb": float(wv["knockback"]), "hit": []})
			camp.emit_event({"t": "boss_slam", "cid": cid, "pos": Vector2(c.center().x, floor_y)})
		"spikes", "eruption":
			attack["t"] = float(a["active"])
			for hz in hazards:
				if attack.get("spikes", []).has(hz["id"]):
					hz["stage"] = "active"
					hz["t"] = float(a["active"])
					hz["max"] = float(a["active"])
					hz["damage"] = int(a["damage"])
					hz["up"] = float(a["knock_up"])
		"volley":
			attack["t"] = 0.3
			var n := int(a["count"]) + int(a.get("per_player", 0)) * (player_scale - 1)
			var targets := participants.filter(func(q): return sim.players.has(q) and not sim.players[q].dead)
			for i in n:
				var tp := c.center() + Vector2(c.facing * 120.0, 0)
				if not targets.is_empty():
					tp = sim.players[targets[i % targets.size()]].center()
				tp.x += sim.rng.randf_range(-1.0, 1.0) * float(a["spread_px"])
				var origin := c.center() + Vector2(0, -c.size.y * 0.4)
				var gv := float(a["gravity"])
				var delta := tp - origin
				var tt := clampf(delta.length() / float(a["speed"]), 0.45, 1.6)
				var vel := delta / tt - Vector2(0, gv) * 0.5 * tt
				sim.combat._spawn_projectile({"kind": "seed", "team": "wild", "owner_pid": 0, "owner_cid": c.id,
					"pos": origin, "vel": vel, "damage": float(a["damage"]), "element": "", "ttl": 3.0, "radius": float(a["radius"]),
					"gravity": gv, "kb": 140.0, "pierce": false})
		"sweep":
			attack["t"] = 99.0
			var band: Rect2 = attack["band"]
			_add_hazard({"type": "vine", "band": band, "x0": c.center().x, "l": c.center().x, "r": c.center().x, "speed": float(a["speed"]), "t": 4.0, "max": 4.0, "damage": int(a["damage"]), "kb": float(a["knockback"]), "hit": [], "lane": attack["lane"], "owner_attack": history.size()})
		"spores":
			attack["t"] = 0.3
			for sp in attack.get("spots", []):
				_add_hazard({"type": "spore", "pos": sp, "r": float(a["radius"]) * T, "t": float(a["linger"]), "max": float(a["linger"]), "tick": 0.0, "tick_every": float(a["tick"]), "damage": int(a["damage"])})
		"summon":
			attack["t"] = 0.4
			summon_cd = float(a["cooldown"])
			var n2 := int(a["count"]) + int(g()["scaling"]["extra_minions_per_player"]) * (player_scale - 1) + (int(a.get("phase3_extra", 0)) if phase >= 2 else 0)
			n2 = mini(n2, _max_minions() - _alive_minions())
			var kinds: Array = a["kinds"]
			for i in n2:
				var kind: String = kinds[sim.rng.randi_range(0, kinds.size() - 1)]
				var def := Registry.creature_def_v(kind, "hollowed")
				var sz := Vector2(def["size"][0], def["size"][1])
				var side := -1.0 if i % 2 == 0 else 1.0
				var x := clampf(c.center().x + side * (5.0 + i) * T, float(st.arena_x0 + 2) * T, float(st.arena_x1 - 2) * T)
				var pos := Vector2(x - sz.x * 0.5, floor_y - sz.y - 1.0 - (40.0 if def["move"]["type"] == "fly" else 0.0))
				var m := sim.combat.spawn_creature(kind, pos, 0, -1, "hollowed")
				m.aggro_t = 30.0
				minions.append(m.id)
			camp.emit_event({"t": "boss_summon", "cid": cid, "n": n2})
		_:
			attack["t"] = 0.2


func _cancel_attack() -> void:
	if attack.is_empty():
		return
	var ids: Array = attack.get("spikes", [])
	hazards = hazards.filter(func(h): return not (String(h["type"]).begins_with("warn") or ids.has(h["id"])))
	attack = {}
	var c := boss()
	if c != null:
		c.act = ""


# ---------------------------------------------------------------- hazards

func _add_hazard(h: Dictionary) -> Dictionary:
	h["id"] = _next_hazard
	_next_hazard += 1
	hazards.append(h)
	return h


func _tick_hazards(dt: float) -> void:
	if hazards.is_empty():
		return
	var keep: Array = []
	for h in hazards:
		h["t"] = float(h["t"]) - dt
		match String(h["type"]):
			"wave":
				h["x"] = float(h["x"]) + float(h["dir"]) * float(h["speed"]) * dt
				if float(h["x"]) < float(st.arena_x0) * T or float(h["x"]) > float(st.arena_x1 + 1) * T:
					h["t"] = 0.0
				else:
					_hit_rect(Rect2(float(h["x"]) - 10.0, float(h["y"]) - float(h["h"]), 20.0, float(h["h"])), int(h["damage"]), Vector2(float(h["x"]) - float(h["dir"]) * 30.0, float(h["y"])), float(h["kb"]), 0.0, h["hit"])
			"spike":
				if h["stage"] == "active":
					var w := float(h["w"])
					_hit_rect(Rect2(float(h["x"]) - w * 0.5, float(h["ground"]) - float(h["h"]), w, float(h["h"])), int(h.get("damage", 15)), Vector2(float(h["x"]), float(h["ground"]) + 20.0), 60.0, float(h.get("up", 380)), h["hit"])
				elif float(h["t"]) <= 0.0:
					h["t"] = 0.05  # waiting for the attack to set it active
			"vine":
				var sp := float(h["speed"]) * dt
				h["l"] = maxf(float(st.arena_x0) * T, float(h["l"]) - sp)
				h["r"] = minf(float(st.arena_x1 + 1) * T, float(h["r"]) + sp)
				var band: Rect2 = h["band"]
				var r := Rect2(float(h["l"]), band.position.y, float(h["r"]) - float(h["l"]), band.size.y)
				_hit_rect(r, int(h["damage"]), Vector2(float(h["x0"]), band.get_center().y), float(h["kb"]), 0.0, h["hit"])
				if float(h["l"]) <= float(st.arena_x0) * T and float(h["r"]) >= float(st.arena_x1 + 1) * T:
					h["t"] = minf(float(h["t"]), 0.25)
					if attack.get("id", "") == "vine_sweep" and attack.get("stage", "") == "active":
						attack["t"] = 0.0
			"spore":
				h["tick"] = float(h["tick"]) - dt
				if h["tick"] <= 0.0:
					h["tick"] = float(h["tick_every"])
					for pid in sim.players:
						var p: PlayerState = sim.players[pid]
						if not p.dead and p.center().distance_to(h["pos"]) <= float(h["r"]):
							sim.combat.hurt_player(p, int(h["damage"]), h["pos"], 40.0, cid)
				if bool(cfg["counterplay"].get("fire_clears_spores", true)) and _fire_in(h["pos"], float(h["r"])):
					h["t"] = 0.0
					camp.emit_event({"t": "spores_burned", "pos": h["pos"]})
					camp.emit_event({"t": "banner_small", "pid": 0, "text": camp.line("spores_burned")})
			_:
				pass
		if float(h["t"]) > 0.0:
			keep.append(h)
	hazards = keep


func _fire_in(pos: Vector2, r: float) -> bool:
	for id in sim.projectiles:
		var pr: Dictionary = sim.projectiles[id]
		if pr["team"] == "players" and pr["element"] == "fire" and Vector2(pr["pos"]).distance_to(pos) <= r:
			return true
	return false


## Damages every player (and owned monster) touching `r`, once per entry in `hit`.
func _hit_rect(r: Rect2, dmg: int, from: Vector2, kb: float, knock_up: float, hit: Array = []) -> void:
	for pid in sim.players:
		var p: PlayerState = sim.players[pid]
		if p.dead or hit.has(-pid) or not r.intersects(p.rect()):
			continue
		hit.append(-pid)
		if sim.combat.hurt_player(p, dmg, from, kb, cid) and knock_up > 0.0:
			if p.form_cid == 0:
				p.vel.y = -knock_up
			else:
				var fc: CreatureState = sim.creatures.get(p.form_cid)
				if fc != null:
					fc.vel.y = -knock_up
	for id in sim.creatures.keys():
		var o: CreatureState = sim.creatures.get(id)
		if o == null or o.owner_pid == 0 or o.possessed or hit.has(id) or not r.intersects(o.rect()):
			continue
		hit.append(id)
		var side := signf(o.center().x - from.x)
		sim.combat.hurt_creature(o, float(dmg), "", 0, Vector2(side * kb, -maxf(knock_up, kb * 0.3)))


# ----------------------------------------------------------------- events

func _on_damage(info: Dictionary) -> void:
	if _bonus_guard or info["target"] != "creature" or int(info["id"]) != cid or exposed_t <= 0.0:
		return
	var amount := int(info["amount"])
	var c := boss()
	if c == null or amount <= 0 or c.hp <= 0:
		return
	var bonus := roundi(amount * exposed_bonus)
	if bonus <= 0:
		return
	_bonus_guard = true
	sim.combat._apply_creature_damage(c, bonus, "exposed", int(info.get("src_pid", 0)), 1.0)
	_bonus_guard = false


func _on_ability(ev: Dictionary) -> void:
	if ev.get("t", "") != "flare":
		return
	var pos: Vector2 = ev.get("pos", Vector2.ZERO)
	var cp: Dictionary = cfg["counterplay"]
	if bool(cp.get("flare_clears_spores", true)):
		for h in hazards:
			if h["type"] == "spore" and Vector2(h["pos"]).distance_to(pos) <= float(cp["flare_interrupt_range"]) * T:
				h["t"] = 0.0
	var c := boss()
	if c == null or state != "fight" or attack.is_empty() or attack["stage"] != "windup" or flare_cd > 0.0:
		return
	if c.center().distance_to(pos) > float(cp["flare_interrupt_range"]) * T:
		return
	flare_cd = float(cp["flare_interrupt_cooldown"])
	_cancel_attack()
	c.stun = 1.4
	c.mode = "staggered"
	next_attack_t = 1.6
	_expose(1.6, 0.25)
	camp.emit_event({"t": "banner", "pid": 0, "text": camp.line("interrupt"), "kind": "good"})
	camp.emit_event({"t": "boss_interrupted", "cid": cid, "pid": int(ev.get("pid", 0))})


func _on_creature_died(id: int, _kind: String, pos: Vector2) -> void:
	if id != cid or state == "defeated":
		return
	_victory(pos)


func _on_creature_removed(id: int, reason: String) -> void:
	if id == cid and reason != "died" and reason != "boss_reset" and state != "defeated":
		cid = 0  # despawned (everyone walked away): next tick resets the fight


func _victory(pos: Vector2) -> void:
	state = "defeated"
	attack = {}
	hazards = []
	for m in minions:
		var mc: CreatureState = sim.creatures.get(m)
		if mc != null:
			sim.combat.remove_creature(m, "boss_reset")
	minions = []
	cid = 0
	var winners: Array = []
	for pid in participants + players_in_arena(10.0):
		if sim.players.has(pid) and not winners.has(pid):
			winners.append(pid)
	if winners.is_empty():
		winners = sim.players.keys()
	for pid in winners:
		var p: PlayerState = sim.players[pid]
		for l in cfg["loot"]:
			camp.give(p, String(l["item"]), int(l["n"]))
	_spawn_saplings(pos, winners)
	camp.on_boss_defeated(String(g()["creature"]), winners, pos)


func _spawn_saplings(pos: Vector2, winners: Array) -> void:
	var sc: Dictionary = cfg["sapling"]
	if not bool(sc.get("enabled", true)):
		return
	var n := winners.size() if bool(sc.get("per_participant", true)) else 1
	var def := Registry.creature_def(String(sc["creature"]))
	var sz := Vector2(def["size"][0], def["size"][1])
	for i in n:
		var x := pos.x + (i - (n - 1) * 0.5) * 2.5 * T
		var p := Vector2(x - sz.x * 0.5, float(st.arena_floor * T) - sz.y - 1.0)
		var s := sim.combat.spawn_creature(String(sc["creature"]), p, 0, -1, "")
		s.hp = maxi(1, roundi(s.hp_max * 0.35))
		saplings.append({"cid": s.id, "t": float(sc["linger"])})


func _tick_saplings(dt: float) -> void:
	if saplings.is_empty():
		return
	var keep: Array = []
	for s in saplings:
		s["t"] = float(s["t"]) - dt
		var c: CreatureState = sim.creatures.get(s["cid"])
		if c == null:
			continue
		if s["t"] <= 0.0 and c.mode != "capturing":
			sim.combat.remove_creature(c.id, "despawned")
			continue
		keep.append(s)
	saplings = keep


# ------------------------------------------------------------------ debug

## Debug: wake the Guardian, or jump to its next phase.
func debug_next_phase() -> bool:
	if state == "defeated":
		state = "dormant"
		return start_fight()
	if state == "dormant":
		return start_fight()
	var c := boss()
	if c == null:
		return false
	var phases: Array = g()["phases"]
	if phase + 1 < phases.size():
		c.hp = mini(c.hp, roundi(c.hp_max * float(phases[phase + 1]["from"])) - 1)
		state = "fight"
		state_t = 0.0
		return true
	c.hp = maxi(1, roundi(c.hp_max * 0.04))
	return true


func to_dict() -> Dictionary:
	return {"defeated": state == "defeated"}


func from_dict(d: Dictionary) -> void:
	if bool(d.get("defeated", false)):
		state = "defeated"

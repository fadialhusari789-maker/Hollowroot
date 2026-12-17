class_name Hazards
extends RefCounted
## Step 7 tile hazards. A tile may carry a `hazard` dictionary in data/tiles*.json; this class applies
## it to players standing in or on the tile (core only, no nodes, deterministic):
##   slow {mul}                 cobwebs, mud: speed multiplier while inside
##   liquid {mul, drain, drain_after}  water: swim; drains HP after drain_after seconds in "bad" water
##   hurt {damage}              floor spikes
##   timed_hurt {period, active, damage}   spike traps that pulse
##   steam {period, burst, damage, height} vents that burst upwards
##   plate                      pressure plate: fires every dart trap of its landmark once
##   crumble {delay}            floor that falls away shortly after being stood on
##   conveyor {push}            moves whoever stands on it
##   spring {speed}             launches upward
##   rune {rune}                vault puzzle: step on the runes in the carved order to open the vault
##   timed_slow {period, active, mul}  spore vents
##   dart {dir, damage, speed}  fires a bolt along its row when a player is in view
## Timed player modifiers (buffs, with a `ttl`) are also counted down here.

const T := Registry.TILE_SIZE
const DART_RANGE := 14.0

var sim: Simulation
var t := 0.0
var _crumbling: Dictionary = {}  # key -> time left
var _cooldown: Dictionary = {}  # per (pid/tile) cooldown
var _dart_cd: Dictionary = {}  # tile key -> time left
var _plate_down: Dictionary = {}  # pid -> bool (edge detection)
var _puzzle: Dictionary = {}  # landmark idx -> {step, solved, last}


func _init(p_sim: Simulation) -> void:
	sim = p_sim


func tick(dt: float) -> void:
	t += dt
	for k in _dart_cd.keys():
		_dart_cd[k] = float(_dart_cd[k]) - dt
		if float(_dart_cd[k]) <= 0.0:
			_dart_cd.erase(k)
	for k in _cooldown.keys():
		_cooldown[k] = float(_cooldown[k]) - dt
		if float(_cooldown[k]) <= 0.0:
			_cooldown.erase(k)
	_tick_crumble(dt)
	for pid in sim.players:
		var p: PlayerState = sim.players[pid]
		_expire_modifiers(p, dt)
		if p.dead:
			p.env_slow = 1.0
			p.in_liquid = false
			continue
		_apply(p, dt)
		_tick_darts(p)


func _expire_modifiers(p: PlayerState, dt: float) -> void:
	var any := false
	for m in p.modifiers:
		if m.has("ttl"):
			m["ttl"] = float(m["ttl"]) - dt
			if float(m["ttl"]) <= 0.0:
				any = true
	if any:
		p.modifiers = p.modifiers.filter(func(m): return not (m.has("ttl") and float(m["ttl"]) <= 0.0))


func _haz(x: int, y: int) -> Dictionary:
	var id := sim.world.get_tile(x, y)
	if id <= 0 or id >= Registry.has_hazard.size() or Registry.has_hazard[id] == 0:
		return {}
	return Registry.hazard[id]


func _apply(p: PlayerState, dt: float) -> void:
	var slow := 1.0
	var liquid := false
	var drain := false
	var r := p.rect()
	var x0 := floori(r.position.x / T)
	var x1 := floori((r.end.x - 0.01) / T)
	var y0 := floori(r.position.y / T)
	var y1 := floori((r.end.y - 0.01) / T)
	var seen_rune := ""
	var plate := false
	for y in range(y0, y1 + 2):  # one row below: floor hazards
		for x in range(x0, x1 + 1):
			var h := _haz(x, y)
			if h.is_empty():
				continue
			var inside := y <= y1
			match String(h["kind"]):
				"slow":
					if inside:
						slow = minf(slow, float(h.get("mul", 0.6)))
				"liquid":
					if inside:
						liquid = true
						slow = minf(slow, float(h.get("mul", 0.6)))
						if h.has("drain"):
							drain = true
				"timed_slow":
					if inside and fposmod(t + float(x), float(h["period"])) < float(h["active"]):
						slow = minf(slow, float(h.get("mul", 0.6)))
				"hurt":
					if inside:
						_hurt(p, int(h["damage"]), x, y, "spikes")
				"timed_hurt":
					if inside and fposmod(t + float(x) * 0.37, float(h["period"])) < float(h["active"]):
						_hurt(p, int(h["damage"]), x, y, "spikes")
				"steam":
					pass
				"plate":
					if inside:
						plate = true
				"crumble":
					if not inside and p.on_ground:
						_crumbling[_key(x, y)] = _crumbling.get(_key(x, y), float(h.get("delay", 0.7)))
				"conveyor":
					if not inside and p.on_ground:
						p.pos.x += float(h["push"]) * dt
				"spring":
					if not inside and p.on_ground and p.vel.y >= 0.0:
						p.vel.y = -float(h.get("speed", 480))
						p.on_ground = false
						sim.object_event.emit({"t": "sfx", "sfx": "spring_boing", "pos": p.center()})
				"rune":
					if not inside and p.on_ground:
						seen_rune = String(h["rune"])
	# steam vents burst upward from the vent tile into the rows above it
	_steam(p, x0, x1, y0, y1)
	p.env_slow = slow
	p.in_liquid = liquid
	if drain:
		p.liquid_t += dt
		if p.liquid_t > 3.0 and not _cooldown.has("drain%d" % p.id):
			_cooldown["drain%d" % p.id] = 1.0
			sim.combat.hurt_player(p, 2, p.center(), 0.0)
	else:
		p.liquid_t = 0.0
	# edge-triggered: plates and runes
	var was: bool = bool(_plate_down.get(p.id, false))
	if plate and not was:
		fire_plate(p)
	_plate_down[p.id] = plate
	if seen_rune != "":
		_rune(p, seen_rune)


func _steam(p: PlayerState, x0: int, x1: int, y0: int, y1: int) -> void:
	for x in range(x0, x1 + 1):
		for dy in range(1, 7):
			var h := _haz(x, y1 + dy)
			if h.is_empty() or String(h["kind"]) != "steam":
				continue
			var ph := fposmod(t + float(x) * 0.5, float(h["period"]))
			if ph < float(h["burst"]) and dy <= int(h["height"]) + 1:
				_hurt(p, int(h["damage"]), x, y1 + dy, "steam")
			break


func _hurt(p: PlayerState, dmg: int, x: int, y: int, what: String) -> void:
	var key := "h%d_%s" % [p.id, what]
	if _cooldown.has(key):
		return
	_cooldown[key] = 0.8
	if sim.combat.hurt_player(p, dmg, Vector2((x + 0.5) * T, (y + 1.0) * T), 140.0):
		sim.object_event.emit({"t": "sfx", "sfx": ("steam_hiss" if what == "steam" else "trap_spikes_out"), "pos": p.center()})


func _key(x: int, y: int) -> int:
	return (y << 20) ^ x


func _tick_crumble(dt: float) -> void:
	for k in _crumbling.keys():
		_crumbling[k] = float(_crumbling[k]) - dt
		if float(_crumbling[k]) <= 0.0:
			_crumbling.erase(k)
			var x: int = (k & 0xFFFFF)
			var y: int = k >> 20
			if _haz(x, y).get("kind", "") == "crumble":
				sim.world.set_tile(x, y, 0)
				sim.object_event.emit({"t": "sfx", "sfx": "trap_crumble", "pos": Vector2((x + 0.5) * T, (y + 0.5) * T)})


## Fires every dart trap in the landmark that contains `p`.
func fire_plate(p: PlayerState) -> void:
	var lm: Dictionary = sim.campaign.structures.landmarks.landmark_of(p.center())
	if lm.is_empty():
		return
	var r: Rect2i = lm["rect"]
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var h := _haz(x, y)
			if not h.is_empty() and String(h["kind"]) == "dart":
				_fire_dart(x, y, h)
	sim.object_event.emit({"t": "sfx", "sfx": "trap_plate_click", "pos": p.center()})


func _fire_dart(x: int, y: int, h: Dictionary) -> void:
	var d := float(h.get("dir", 1))
	sim.combat._spawn_projectile({
		"kind": "bolt", "team": "wild", "owner_pid": 0, "owner_cid": 0,
		"pos": Vector2((x + 0.5 + d * 0.8) * T, (y + 0.5) * T), "vel": Vector2(d * float(h.get("speed", 260)), 0.0),
		"damage": float(h.get("damage", 12)), "element": "", "ttl": 1.6, "radius": 3.0,
		"gravity": 0.0, "kb": 120.0, "pierce": false, "dart": true,
	})
	sim.object_event.emit({"t": "sfx", "sfx": "trap_dart_fire", "pos": Vector2((x + 0.5) * T, (y + 0.5) * T)})


## Dart traps near a player shoot when the player is in front of them on roughly their row.
func _tick_darts(p: PlayerState) -> void:
	var px := floori(p.center().x / T)
	var py := floori(p.center().y / T)
	var rad := int(DART_RANGE)
	for y in range(py - 2, py + 3):
		for x in range(px - rad, px + rad + 1):
			var h := _haz(x, y)
			if h.is_empty() or String(h["kind"]) != "dart":
				continue
			var d := int(h.get("dir", 1))
			if signi(px - x) != d:
				continue
			var k := _key(x, y)
			if _dart_cd.has(k):
				continue
			_dart_cd[k] = 2.6 + float((x * 7 + y * 3) % 5) * 0.2
			_fire_dart(x, y, h)


# ----------------------------------------------------------------- rune puzzle

func _rune(p: PlayerState, rune: String) -> void:
	var lm: Dictionary = sim.campaign.structures.landmarks.landmark_of(p.center())
	if lm.is_empty() or not lm.has("puzzle") or lm["puzzle"] == null:
		return
	var st: Dictionary = _puzzle.get(lm["idx"], {"step": 0, "solved": false, "last": ""})
	if bool(st["solved"]) or String(st["last"]) == rune:
		return
	st["last"] = rune
	var order: Array = lm["puzzle"]["order"]
	if rune == String(order[int(st["step"])]):
		st["step"] = int(st["step"]) + 1
		sim.object_event.emit({"t": "sfx", "sfx": "rune_activate", "pos": p.center()})
		if int(st["step"]) >= order.size():
			st["solved"] = true
			var o: Vector2i = lm["door_o"]
			sim.objects.toggle_door(o, "open")
			sim.object_event.emit({"t": "sfx", "sfx": "rune_puzzle_solved", "pos": p.center()})
			for pid in sim.players:
				sim.notice.emit(pid, "The vault door grinds open", "good")
	else:
		st["step"] = 0
		sim.object_event.emit({"t": "sfx", "sfx": "ui_error", "pos": p.center()})
		sim.notice.emit(p.id, "The runes fade. Wrong order.", "warn")
	_puzzle[lm["idx"]] = st


func puzzle_solved(idx: int) -> bool:
	return bool(_puzzle.get(idx, {}).get("solved", false))


func to_dict() -> Dictionary:
	var out := {}
	for k in _puzzle:
		if bool(_puzzle[k]["solved"]):
			out[str(k)] = true
	return {"solved": out}


func from_dict(d: Dictionary) -> void:
	_puzzle.clear()
	for k in d.get("solved", {}):
		_puzzle[int(k)] = {"step": 0, "solved": true, "last": ""}

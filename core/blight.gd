class_name Blight
extends RefCounted
## The Blight (step 4b): the Hollow King's grey roots as world state. NO nodes.
## * stage 0: only the rim of the Grove arena is grey (a structure, from the seed).
## * Beating a boss raises the stage: Blight Hearts appear (positions from
##   data/blight.json anchors) and slowly convert nearby grass/dirt/stone into grey
##   root tiles. Every change is an ordinary world edit, so saves and co-op sync work.
## * Heartwood Embers cleanse tiles back and destroy hearts.
## * Wild creatures spawning near a living heart become "Hollowed" (a data variant
##   registered on the creature definitions), and standing on Blight slows players.

const T := Registry.TILE_SIZE

var camp
var sim: Simulation
var cfg: Dictionary
var stage := 0
var hearts: Array = []  # [{id, x, y, alive, t, converted}]
var cleansed_tiles := 0
var _spread_t := 0.0
var _effect_t := 0.0
var _blighted: Dictionary = {}  # pid -> true while slowed
var _noticed: Dictionary = {}  # pid -> tick of the last "roots drag" notice
var _convert: Dictionary = {}  # tile id -> blight tile id
var _cleanse_to: Dictionary = {}  # blight tile id -> clean tile id


func _init(p_camp, p_cfg: Dictionary) -> void:
	camp = p_camp
	sim = camp.sim
	cfg = p_cfg
	for k in cfg["convert"]:
		_convert[Registry.tile_id(k)] = Registry.tile_id(String(cfg["convert"][k]))
	for i in Registry.tiles.size():
		var t: Dictionary = Registry.tiles[i]
		if t.get("blight", false):
			_cleanse_to[i] = Registry.tile_id(String(t.get("cleanse_to", "dirt")))
	sim.creature_spawned.connect(_on_spawned)


## Adds the "hollowed" variant to the creature kinds listed in blight.json (data patch,
## same mechanism as rare variants). Idempotent; called whenever data is (re)loaded.
static func register_variants(bcfg: Dictionary) -> void:
	var h: Dictionary = bcfg["hollowed"]
	for kind in h["kinds"]:
		var def: Dictionary = Registry.creatures.get(kind, {})
		if def.is_empty():
			continue
		var vars: Array = def.get("variants", [])
		var found := false
		for v in vars:
			if v["id"] == "hollowed":
				found = true
		if found:
			continue
		var patch: Dictionary = Registry.deep_merge(h.get("common", {}), h["patches"].get(kind, {}))
		vars.append({"id": "hollowed", "name": String(h.get("name_prefix", "Hollowed ")) + String(def.get("name", kind)), "chance": 0.0, "patch": patch, "blight": true})
		def["variants"] = vars
	Registry._variant_cache.clear()
	# A patch can only ADD to a dictionary (deep merge), so keys that must be replaced
	# outright (capture: {} = cannot be captured) are set on the merged definition.
	for kind in h["kinds"]:
		if Registry.creatures.has(kind):
			var merged := Registry.creature_def_v(kind, "hollowed")
			for k in h.get("replace", {}):
				merged[k] = h["replace"][k].duplicate(true) if h["replace"][k] is Dictionary else h["replace"][k]


func is_blight_tile(id: int) -> bool:
	return _cleanse_to.has(id)


func living_hearts() -> Array:
	return hearts.filter(func(h): return h["alive"])


func heart_px(h: Dictionary) -> Vector2:
	return Vector2((int(h["x"]) + 0.5) * T, (int(h["y"]) + 0.5) * T)


# ----------------------------------------------------------------- stages

## Raises the Blight to `n` (placing that stage's hearts). Returns true if it changed.
func set_stage(n: int) -> bool:
	if n <= stage:
		return false
	var stages: Array = cfg["stages"]
	for s in stages:
		if int(s["stage"]) > stage and int(s["stage"]) <= n:
			for hd in s["hearts"]:
				_place_heart(hd)
	stage = n
	camp.emit_event({"t": "blight_stage", "stage": stage, "hearts": hearts.size()})
	if String(cfg.get("stage_notice", "")) != "":
		camp.emit_event({"t": "banner", "pid": 0, "text": String(cfg["stage_notice"]), "kind": "info"})
	return true


func _anchor(name: String) -> Vector2i:
	var st: Structures = camp.structures
	var gen := sim.world.generator
	match name:
		"arena":
			return Vector2i(st.arena_cx, st.arena_floor)
		"ruin":
			return Vector2i(st.ruin_cx, st.ruin_floor)
		_:
			var sp := gen.spawn_point()
			return Vector2i(sp.x, sp.y)


func _place_heart(hd: Dictionary) -> void:
	for h in hearts:
		if h["id"] == hd["id"]:
			return
	var a := _anchor(String(hd.get("anchor", "spawn")))
	var x := clampi(a.x + int(hd.get("dx", 0)), 3, sim.world.width - 4)
	var y: int
	if String(hd.get("anchor", "")) == "ruin":
		y = a.y + int(hd.get("depth", 0))
	else:
		y = sim.world.generator.surface_height(x) + int(hd.get("depth", 0))
	y = clampi(y, 4, sim.world.height - 6)
	var h := {"id": hd["id"], "x": x, "y": y, "alive": true, "t": 0.0, "converted": 0}
	hearts.append(h)
	var root := Registry.tile_id("blight_root")
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			sim.world.set_tile(x + dx, y + dy, root)
	sim.world.set_tile(x, y, Registry.tile_id("blight_heart"))


# ----------------------------------------------------------------- spread

func tick(dt: float) -> void:
	_effect_t += dt
	if _effect_t >= float(cfg["effect"]["check_interval"]):
		_effect_t = 0.0
		_update_effects()
	if hearts.is_empty():
		return
	var sp: Dictionary = cfg["spread"]
	for h in hearts:
		h["t"] = float(h["t"]) + dt
	_spread_t += dt
	if _spread_t < float(sp["interval"]):
		return
	_spread_t = 0.0
	for h in living_hearts():
		spread_heart(h)


func heart_radius(h: Dictionary) -> float:
	var sp: Dictionary = cfg["spread"]
	return minf(float(sp["max_radius"]), float(sp["start_radius"]) + float(h["t"]) * float(sp["grow_per_second"]))


## One spread step for a heart: converts up to tiles_per_step tiles inside its radius.
func spread_heart(h: Dictionary) -> int:
	var r := heart_radius(h)
	var n := 0
	var tries := int(cfg["spread"]["tiles_per_step"]) * 4
	for i in tries:
		if n >= int(cfg["spread"]["tiles_per_step"]):
			break
		var a := sim.rng.randf() * TAU
		var d := sqrt(sim.rng.randf()) * r
		var x := int(h["x"]) + roundi(cos(a) * d)
		var y := int(h["y"]) + roundi(sin(a) * d)
		var id := sim.world.get_tile(x, y)
		if _convert.has(id):
			# Grow from existing Blight only, so it creeps instead of popping up anywhere.
			if _touches_blight(x, y):
				sim.world.set_tile(x, y, _convert[id])
				n += 1
	h["converted"] = int(h["converted"]) + n
	return n


func _touches_blight(x: int, y: int) -> bool:
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
		if _cleanse_to.has(sim.world.get_tile(x + d.x, y + d.y)):
			return true
	return false


## Burns the Blight out around `pos` (px). Returns {tiles, hearts}.
func cleanse(pos: Vector2, radius_tiles: float, pid: int) -> Dictionary:
	var cx := floori(pos.x / T)
	var cy := floori(pos.y / T)
	var r := ceili(radius_tiles)
	var tiles := 0
	var killed := 0
	var heart_tile := Registry.tile_id("blight_heart")
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if dx * dx + dy * dy > radius_tiles * radius_tiles + 0.5:
				continue
			var x := cx + dx
			var y := cy + dy
			var id := sim.world.get_tile(x, y)
			if not _cleanse_to.has(id):
				continue
			if id == heart_tile:
				for h in hearts:
					if int(h["x"]) == x and int(h["y"]) == y and h["alive"]:
						h["alive"] = false
						killed += 1
			sim.world.set_tile(x, y, _cleanse_to[id])
			tiles += 1
	cleansed_tiles += tiles
	if tiles > 0:
		camp.emit_event({"t": "cleanse", "pid": pid, "pos": pos, "radius": radius_tiles, "tiles": tiles, "hearts": killed})
	return {"tiles": tiles, "hearts": killed}


## Is `pos` within `extra` tiles of a living heart's current reach?
func near_heart(pos: Vector2, extra: float) -> bool:
	for h in living_hearts():
		if heart_px(h).distance_to(pos) <= (heart_radius(h) + extra) * T:
			return true
	return false


func _on_spawned(id: int) -> void:
	var c: CreatureState = sim.creatures.get(id)
	if c == null or c.owner_pid != 0 or c.variant != "" or hearts.is_empty():
		return
	var hc: Dictionary = cfg["hollowed"]
	if not hc["kinds"].has(c.kind) or not near_heart(c.center(), float(hc["near_heart"])):
		return
	if sim.rng.randf() > float(hc["chance"]):
		return
	c.variant = "hollowed"
	var def := c.def()
	c.hp_max = int(def["hp"])
	c.hp = c.hp_max


# ---------------------------------------------------------------- effects

func standing_on_blight(p: PlayerState) -> bool:
	var rng := int(cfg["effect"]["range"])
	var fx := floori(p.center().x / T)
	var fy := floori((p.pos.y + p.size.y + 1.0) / T)
	for dy in range(-1, rng):
		for dx in range(-rng, rng + 1):
			if _cleanse_to.has(sim.world.get_tile(fx + dx, fy + dy)):
				return true
	return false


func _update_effects() -> void:
	var ec: Dictionary = cfg["effect"]
	for pid in sim.players:
		var p: PlayerState = sim.players[pid]
		# Step 4d: only a WOKEN Blight (stage 1+, after the Guardian) slows you. The grey
		# rim of the Grove arena before that is a warning sign, not a hidden debuff.
		var on := stage >= 1 and not p.dead and standing_on_blight(p)
		if on and not _blighted.has(pid):
			_blighted[pid] = true
			for m in ec["modifiers"]:
				sim.add_modifier(pid, m)
			if String(ec.get("notice", "")) != "" and sim.tick_count - int(_noticed.get(pid, -100000)) > 60 * 30:
				_noticed[pid] = sim.tick_count
				sim.notice.emit(pid, String(ec["notice"]), "warn")
		elif not on and _blighted.has(pid):
			_blighted.erase(pid)
			for m in ec["modifiers"]:
				sim.remove_modifier(pid, String(m["id"]))


func is_blighted(pid: int) -> bool:
	return _blighted.has(pid)


func to_dict() -> Dictionary:
	return {"stage": stage, "hearts": hearts.duplicate(true), "cleansed": cleansed_tiles}


func from_dict(d: Dictionary) -> void:
	stage = int(d.get("stage", 0))
	cleansed_tiles = int(d.get("cleansed", 0))
	hearts = []
	for h in d.get("hearts", []):
		hearts.append({"id": String(h["id"]), "x": int(h["x"]), "y": int(h["y"]), "alive": bool(h["alive"]), "t": float(h.get("t", 0.0)), "converted": int(h.get("converted", 0))})

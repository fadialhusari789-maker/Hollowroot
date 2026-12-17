class_name WorldGen
extends RefCounted
## Procedural generation. Pure function of (seed, size, x, y): any chunk can be
## generated independently, in any order, on any machine (important for co-op:
## clients only need the seed + the list of player edits).
## Knows nothing about rendering.

const CS := 32  # chunk size in tiles (must match WorldData.CHUNK_SIZE)

var seed_value: int
var width: int
var height: int
var cfg: Dictionary

var _surface := PackedInt32Array()
var _n_surf := FastNoiseLite.new()
var _n_surf_detail := FastNoiseLite.new()
var _n_dirt := FastNoiseLite.new()
var _n_pocket := FastNoiseLite.new()
var _n_cave_a := FastNoiseLite.new()
var _n_cave_b := FastNoiseLite.new()
var _n_cavern := FastNoiseLite.new()
var _ore_noise: Array[FastNoiseLite] = []
var _ore_tile := PackedInt32Array()
var _ore_min_depth := PackedInt32Array()
var _ore_threshold := PackedFloat32Array()

var _air: int
var _dirt: int
var _grass: int
var _stone: int
var _bedrock: int
# Step 4a: trees, Glow Mushroom Caverns, loot chests (data/worldgen_step4a.json).
var w2: Dictionary
var _n_biome := FastNoiseLite.new()
var _n_cavern_m := FastNoiseLite.new()
var _log: int
var _leaves: int
var _mush_stone: int
var _mush_grass: int
var _glow_mushroom: int
var _mush_stalk: int
var _mush_cap: int
var _zones: Array = []  # [{cx: float (tiles), hw: float}]
var _chest_cache := {}
var _mush_chests: Array = []
var _mush_chests_ready := false
const NONE := Vector2i(-1, -1)


func _init(p_seed: int, p_width: int, p_height: int) -> void:
	Registry.ensure_loaded()
	seed_value = p_seed
	width = p_width
	height = p_height
	cfg = Registry.worldgen
	_air = Registry.tile_id("air")
	_dirt = Registry.tile_id("dirt")
	_grass = Registry.tile_id("grass")
	_stone = Registry.tile_id("stone")
	_bedrock = Registry.tile_id("bedrock")
	Content.ensure_loaded()
	w2 = Content.worldgen
	_log = Registry.tile_id("log")
	_leaves = Registry.tile_id("leaves")
	_mush_stone = Registry.tile_id("mush_stone")
	_mush_grass = Registry.tile_id("mush_grass")
	_glow_mushroom = Registry.tile_id("glow_mushroom")
	_mush_stalk = Registry.tile_id("mush_stalk")
	_mush_cap = Registry.tile_id("mush_cap")
	for z in w2["mushroom"]["zones"]:
		# Zones scale down in small (test) worlds so they never swallow everything.
		_zones.append({"cx": float(z["center"]) * float(width), "hw": minf(float(z["half_width"]), float(width) * 0.085)})
	_surface.resize(width)
	_surface.fill(-1)
	var s: Dictionary = cfg["surface"]
	_setup(_n_surf, 1, s["frequency"])
	_n_surf.fractal_type = FastNoiseLite.FRACTAL_FBM
	_n_surf.fractal_octaves = 3
	_setup(_n_surf_detail, 2, s["detail_frequency"])
	_setup(_n_dirt, 3, cfg["dirt"]["frequency"])
	_setup(_n_pocket, 4, cfg["dirt"]["pocket_frequency"])
	_setup(_n_cave_a, 5, cfg["caves"]["frequency"])
	_setup(_n_cave_b, 6, cfg["caves"]["frequency"])
	_setup(_n_cavern, 7, cfg["caves"]["cavern_frequency"])
	_setup(_n_biome, 8, 0.045)
	_setup(_n_cavern_m, 9, float(w2["mushroom"]["cavern_frequency"]))
	var i := 10
	for ore in cfg["ores"]:
		var n := FastNoiseLite.new()
		_setup(n, i, ore["frequency"])
		_ore_noise.append(n)
		_ore_tile.append(Registry.tile_id(ore["tile"]))
		_ore_min_depth.append(int(ore["min_depth"]))
		_ore_threshold.append(float(ore["threshold"]))
		i += 1


func _setup(n: FastNoiseLite, salt: int, freq: float) -> void:
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.seed = seed_value * 31 + salt * 7919
	n.frequency = freq
	n.fractal_type = FastNoiseLite.FRACTAL_NONE


## Y of the first solid tile in column x (the grass line).
func surface_height(x: int) -> int:
	x = clampi(x, 0, width - 1)
	var cached := _surface[x]
	if cached >= 0:
		return cached
	var s: Dictionary = cfg["surface"]
	var base := float(height) * float(s["base"])
	var h := base + _n_surf.get_noise_1d(x) * float(s["amplitude"]) \
		+ _n_surf_detail.get_noise_1d(x + 5000.0) * float(s["detail_amplitude"])
	# Flatten a spawn plateau in the middle of the world.
	var d := absf(float(x - width / 2))
	var r := float(s["spawn_flat_radius"])
	if d < r * 2.0:
		var k := smoothstep(r, r * 2.0, d)
		h = lerpf(base, h, k)
	var out := clampi(int(round(h)), 8, height - 20)
	_surface[x] = out
	return out


func spawn_point() -> Vector2i:
	var x := width / 2
	return Vector2i(x, surface_height(x))


func tile_at(x: int, y: int) -> int:
	if x < 0 or x >= width or y >= height:
		return _bedrock
	if y < 0:
		return _air
	return _tile_at(x, y, surface_height(x))


func _tile_at(x: int, y: int, sh: int) -> int:
	if y < sh:
		return _air
	var bl: int = cfg["bedrock_layers"]
	if y >= height - bl:
		return _bedrock
	if y == height - bl - 1 and ((x * 2654435761) >> 7) & 1 == 1:
		return _bedrock  # ragged top edge
	var depth := y - sh
	if depth == 0 and not _in_shaft(x, y, depth):
		return _grass
	var mush := _zone_at(x, y, sh)
	if _is_cave_air(x, y, sh, depth, mush):
		return _air
	var dirt: Dictionary = cfg["dirt"]
	var dirt_depth := int(dirt["min_depth"]) + int(round((_n_dirt.get_noise_1d(x) * 0.5 + 0.5) * float(dirt["extra_depth"])))
	if depth <= dirt_depth:
		return _dirt
	if depth < int(dirt["pocket_max_depth"]) and _n_pocket.get_noise_2d(x, y) > float(dirt["pocket_threshold"]):
		return _dirt
	for i in _ore_tile.size():
		if depth >= _ore_min_depth[i] and _ore_noise[i].get_noise_2d(x, y) > _ore_threshold[i]:
			return _ore_tile[i]
	if mush:
		# Spore stone, with glowing moss on every floor.
		return _mush_grass if _is_cave_air(x, y - 1, sh, depth - 1, mush) else _mush_stone
	return _stone


## True where the ground at (x, y) is hollow: ordinary caves and caverns, plus the big open
## Glow Mushroom Cavern and the shaft that leads down to it from the surface.
func _is_cave_air(x: int, y: int, sh: int, depth: int, mush: bool) -> bool:
	if y < sh:
		return true
	var mc: Dictionary = w2["mushroom"]
	if _in_shaft(x, y, depth):
		return true
	var caves: Dictionary = cfg["caves"]
	if depth >= int(caves["min_depth"]):
		var ys := float(y) * float(caves["y_stretch"])
		var t := lerpf(float(caves["thin"]), float(caves["wide"]), clampf(float(depth) / float(caves["wide_depth"]), 0.0, 1.0))
		if absf(_n_cave_a.get_noise_2d(x, ys)) < t and absf(_n_cave_b.get_noise_2d(x, ys)) < t * 1.9:
			return true
		if depth >= int(caves["cavern_min_depth"]) and _n_cavern.get_noise_2d(x, ys) > float(caves["cavern_threshold"]):
			return true
		if mush and _n_cavern_m.get_noise_2d(x, ys) > float(mc["cavern_threshold"]):
			return true
	return false


## The winding entrance shaft from the surface down into each cavern zone.
func _in_shaft(x: int, y: int, depth: int) -> bool:
	var mc: Dictionary = w2["mushroom"]
	if depth < int(mc["shaft_min_depth"]) or depth > int(mc["max_depth"]):
		return false
	for z in _zones:
		if absf(float(x) - (float(z["cx"]) + 9.0 * sin(float(y) * 0.11))) <= float(mc["shaft_halfwidth"]):
			return true
	return false


## Whether (x, y) is inside a Glow Mushroom Cavern zone (rough, noisy rectangle underground).
func _zone_at(x: int, y: int, sh: int) -> bool:
	var mc: Dictionary = w2["mushroom"]
	var depth := y - sh
	var edge := _n_biome.get_noise_2d(x, y) * float(mc["edge_noise"])
	if depth < float(mc["min_depth"]) + edge * 0.5 or depth > float(mc["max_depth"]) + edge * 0.5:
		return false
	for z in _zones:
		if absf(float(x) - float(z["cx"])) < float(z["hw"]) + edge:
			return true
	return false


func generate_chunk(cx: int, cy: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(CS * CS)
	var x0 := cx * CS
	var y0 := cy * CS
	for lx in CS:
		var x := x0 + lx
		if x < 0 or x >= width:
			for ly in CS:
				out[ly * CS + lx] = _bedrock
			continue
		var sh := surface_height(x)
		for ly in CS:
			var y := y0 + ly
			if y < sh:
				continue  # array already zero == air
			if y >= height:
				out[ly * CS + lx] = _bedrock
				continue
			out[ly * CS + lx] = _tile_at(x, y, sh)
	_stamp_trees(out, cx, cy)
	_stamp_mushrooms(out, cx, cy)
	_stamp_chests(out, cx, cy)
	return out


## Biome hook for monster spawning and quests: "mushroom" inside a Glow Mushroom Cavern
## zone, "" for ordinary terrain.
func biome_at(x: int, y: int) -> String:
	if x < 0 or x >= width:
		return ""
	return "mushroom" if _zone_at(x, y, surface_height(x)) else ""


# ---------------------------------------------------------------------- features

func _hash2(a: int, b: int) -> int:
	return absi((a * 73856093) ^ (b * 19349663) ^ (seed_value * 83492791)) & 0x3fffffff


## x of the tree in tree-cell k (cells are `cell` columns wide), or -1 for none.
func tree_x(k: int) -> int:
	var tc: Dictionary = w2["trees"]
	var cell := int(tc["cell"])
	var h := _hash2(k, 31)
	if h % 100 >= int(tc["density"]):
		return -1
	var x := k * cell + 1 + ((h >> 8) % (cell - 2))
	if x < 4 or x >= width - 4 or absi(x - width / 2) < int(tc["avoid_spawn_radius"]):
		return -1
	var sc := _starter_chest()
	if sc != NONE and x >= sc.x - 3 and x <= sc.x + 4:
		return -1
	if absi(surface_height(x - 1) - surface_height(x + 1)) > 2:
		return -1
	return x


func tree_height(x: int) -> int:
	var tc: Dictionary = w2["trees"]
	return int(tc["min_height"]) + ((_hash2(x, 57) >> 4) % (int(tc["max_height"]) - int(tc["min_height"]) + 1))


func _put(out: PackedInt32Array, cx: int, cy: int, x: int, y: int, id: int, only_air: bool = true) -> void:
	var lx := x - cx * CS
	var ly := y - cy * CS
	if lx < 0 or lx >= CS or ly < 0 or ly >= CS:
		return
	if only_air and out[ly * CS + lx] != 0:
		return
	out[ly * CS + lx] = id


func _stamp_trees(out: PackedInt32Array, cx: int, cy: int) -> void:
	var tc: Dictionary = w2["trees"]
	var cell := int(tc["cell"])
	var x0 := cx * CS
	for k in range(maxi(0, (x0 - 5) / cell), mini((x0 + CS + 5) / cell, width / cell) + 1):
		var tx := tree_x(k)
		if tx < 0 or tx < x0 - 4 or tx > x0 + CS + 3:
			continue
		var sh := surface_height(tx)
		var h := tree_height(tx)
		var top := sh - h
		if top - int(tc.get("canopy_ry", 2)) - 1 >= (cy + 1) * CS or sh < cy * CS - 4:
			continue
		for yy in range(top, sh):
			_put(out, cx, cy, tx, yy, _log)
		# A fuller, rounded canopy: an ellipse with a few ragged edge leaves (deterministic).
		var rx := int(tc.get("canopy_rx", 3))
		var ry := int(tc.get("canopy_ry", 2))
		for dy in range(-ry - 1, ry + 1):
			for dx in range(-rx, rx + 1):
				var e := pow(float(dx) / (rx + 0.5), 2.0) + pow(float(dy + 1) / (ry + 0.5), 2.0)
				if e > 1.0:
					continue
				if e > 0.62 and _hash2(tx * 31 + dx, top * 17 + dy) % 100 < 28:
					continue
				_put(out, cx, cy, tx + dx, top + dy, _leaves)


## Is a floor spot for a mushroom: air at (x, y) with glowing moss below.
func _is_mush_floor(x: int, y: int) -> bool:
	if x < 2 or x >= width - 2 or y < 2 or y >= height - 4:
		return false
	var sh := surface_height(x)
	return _tile_at(x, y, sh) == 0 and _tile_at(x, y + 1, sh) == _mush_grass


func _stamp_mushrooms(out: PackedInt32Array, cx: int, cy: int) -> void:
	var mc: Dictionary = w2["mushroom"]
	var x0 := cx * CS
	var y0 := cy * CS
	var near := false
	for z in _zones:
		if float(x0 + CS) > float(z["cx"]) - float(z["hw"]) - 20.0 and float(x0) < float(z["cx"]) + float(z["hw"]) + 20.0:
			near = true
	if not near:
		return
	var sh_mid := surface_height(clampi(x0 + CS / 2, 0, width - 1))
	if y0 + CS + 12 < sh_mid + int(mc["min_depth"]) - 40 or y0 - 12 > sh_mid + int(mc["max_depth"]) + 40:
		return
	var small := int(mc["floor_mushroom_chance"])
	for y in range(y0, y0 + CS):
		for x in range(x0, x0 + CS):
			if out[(y - y0) * CS + (x - x0)] == 0 and _hash2(x, y) % small == 0 and _is_mush_floor(x, y):
				out[(y - y0) * CS + (x - x0)] = _glow_mushroom
	var gc := int(mc["giant_chance"])
	for y in range(y0 - 12, y0 + CS + 10):
		for x in range(x0 - 7, x0 + CS + 7):
			var h := _hash2(x + 9001, y)
			if h % gc != 0 or not _is_mush_floor(x, y):
				continue
			var th := int(mc["giant_min_h"]) + ((h >> 6) % (int(mc["giant_max_h"]) - int(mc["giant_min_h"]) + 1))
			var rx := 3 + ((h >> 12) % 3)
			var clear := true
			for i in range(1, th + 1):
				if _tile_at(x, y - i, surface_height(x)) != 0:
					clear = false
					break
			if not clear:
				continue
			for i in range(1, th):
				_put(out, cx, cy, x, y - i, _mush_stalk)
			for dy in range(-2, 1):
				var half := rx - (0 if dy == 0 else (1 if dy == -1 else 2))
				for dx in range(-half, half + 1):
					_put(out, cx, cy, x + dx, y - th + dy, _mush_cap)


## A 2x2 chest rests on solid ground: air in both columns for two rows, solid beneath.
func _chest_fits(x: int, y: int) -> bool:
	if x < 3 or x >= width - 4 or y < 4 or y >= height - 6:
		return false
	for dx in 2:
		var sh := surface_height(x + dx)
		if _tile_at(x + dx, y, sh) != 0 or _tile_at(x + dx, y - 1, sh) != 0:
			return false
		if not Registry.solid[_tile_at(x + dx, y + 1, sh)]:
			return false
	return true


func _starter_chest() -> Vector2i:
	if not _chest_cache.has("starter"):
		var x := width / 2 + int(w2["loot"]["starter"]["dx"])
		var sh := surface_height(x)
		_chest_cache["starter"] = Vector2i(x, sh - 2) if surface_height(x + 1) == sh else NONE
	return _chest_cache["starter"]


## Top-left tile of the cave loot chest of loot cell k, or NONE.
func _cave_chest(k: int) -> Vector2i:
	var key := "c%d" % k
	if _chest_cache.has(key):
		return _chest_cache[key]
	var lc: Dictionary = w2["loot"]
	var cell := int(lc["cell"])
	var spot := NONE
	var h := _hash2(k, 77)
	for attempt in 3:
		var x := int(lc["start_x"]) + k * cell + 8 + (_hash2(k, 78 + attempt) % (cell - 20))
		if x >= width - 6:
			continue
		var sh := surface_height(x)
		var span := int(lc["max_depth"]) - int(lc["min_depth"])
		var y := sh + int(lc["min_depth"]) + ((h >> (3 + attempt)) % span)
		for row in int(lc["scan_rows"]):
			if _chest_fits(x, y + row):
				spot = Vector2i(x, y + row - 1)
				break
		if spot != NONE:
			break
	_chest_cache[key] = spot
	return spot


func _mushroom_chests() -> Array:
	if _mush_chests_ready:
		return _mush_chests
	_mush_chests_ready = true
	var mc: Dictionary = w2["mushroom"]
	var cell := int(mc["chest_cell"])
	for zi in _zones.size():
		var z: Dictionary = _zones[zi]
		var n := int(float(z["hw"]) * 2.0 / float(cell))
		for j in n:
			var x := int(float(z["cx"]) - float(z["hw"])) + j * cell + 6 + (_hash2(zi * 100 + j, 91) % (cell - 12))
			if x < 6 or x >= width - 6:
				continue
			var sh := surface_height(x)
			var found := false
			for yy in range(sh + int(mc["min_depth"]) + 4, sh + int(mc["max_depth"]) - 4):
				if _zone_at(x, yy, sh) and _chest_fits(x, yy):
					_mush_chests.append(Vector2i(x, yy - 1))
					found = true
					break
			if not found:
				continue
	return _mush_chests


## All world-generated chest origins that may touch chunk (cx, cy).
func _chests_near_chunk(cx: int, cy: int) -> Array:
	var out: Array = []
	var x0 := cx * CS
	var lc: Dictionary = w2["loot"]
	var cell := int(lc["cell"])
	var sc := _starter_chest()
	if sc != NONE:
		out.append(sc)
	var k0 := maxi(0, (x0 - int(lc["start_x"]) - cell) / cell)
	var k1 := (x0 + CS - int(lc["start_x"])) / cell
	for k in range(k0, k1 + 1):
		if int(lc["start_x"]) + k * cell > width:
			break
		var c := _cave_chest(k)
		if c != NONE:
			out.append(c)
	var near := false
	for z in _zones:
		if float(x0 + CS) > float(z["cx"]) - float(z["hw"]) - 4.0 and float(x0) < float(z["cx"]) + float(z["hw"]) + 4.0:
			near = true
	if near:
		out.append_array(_mushroom_chests())
	return out


func _stamp_chests(out: PackedInt32Array, cx: int, cy: int) -> void:
	var x0 := cx * CS
	var y0 := cy * CS
	for o in _chests_near_chunk(cx, cy):
		if o.x + 1 < x0 or o.x > x0 + CS or o.y + 1 < y0 or o.y > y0 + CS:
			continue
		for dy in 2:
			for dx in 2:
				_put(out, cx, cy, o.x + dx, o.y + dy, Registry.object_tile("chest", "idle", dx, dy), false)


## Loot table of the world-generated chest whose top-left tile is (ox, oy), "" if the chest
## was placed by a player (or does not exist).
func loot_table_at(ox: int, oy: int) -> String:
	var o := Vector2i(ox, oy)
	if o == _starter_chest():
		return String(w2["loot"]["starter"]["table"])
	var lc: Dictionary = w2["loot"]
	var cell := int(lc["cell"])
	var k := (ox - int(lc["start_x"])) / cell
	if ox >= int(lc["start_x"]) and o == _cave_chest(k):
		var depth := oy - surface_height(ox)
		if biome_at(ox, oy) == "mushroom":
			return "mushroom"
		for e in lc["tables_by_depth"]:
			if depth <= int(e["max_depth"]):
				return String(e["table"])
	if _mushroom_chests().has(o):
		return "mushroom"
	return ""

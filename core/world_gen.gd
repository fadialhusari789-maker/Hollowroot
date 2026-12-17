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
# Step 7: Haunted Graveyard Marsh, Spiritfall Forest, Clockwork Ruins (data/biomes.json).
var bcfg: Dictionary
var _bands: Array = []  # [{id, cx, hw}] surface biome bands in tiles
var _biome_col := PackedByteArray()  # per column: 255 unknown, 0 none, 1 marsh, 2 autumn
var _pool_col := PackedByteArray()  # per column: depth of the bog pool (0 = none), 255 unknown
var _n_pool := FastNoiseLite.new()
var _n_wisp := FastNoiseLite.new()
var _n_amber := FastNoiseLite.new()
var _n_cwmat := FastNoiseLite.new()
var _n_cw_ore: Array[FastNoiseLite] = []
var cw_active := false
var cw_x0 := 0  # clockwork region (tile rect), first column
var cw_x1 := 0
var cw_y0 := 0  # absolute y of the first row of the region
var cw_rows := 2
var cw_cell_w := 40
var cw_cell_h := 26
var cw_center_i := 0
var cw_shaft_x := 0
## Rectangles (tiles) where landmark stamps will overwrite the terrain: no trees or loot chests there.
var blocked_rects: Array[Rect2i] = []
var _tile_ids := {}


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
	_init_biomes()
	var i := 10
	for ore in cfg["ores"]:
		var n := FastNoiseLite.new()
		_setup(n, i, ore["frequency"])
		_ore_noise.append(n)
		_ore_tile.append(Registry.tile_id(ore["tile"]))
		_ore_min_depth.append(int(ore["min_depth"]))
		_ore_threshold.append(float(ore["threshold"]))
		i += 1


func _init_biomes() -> void:
	bcfg = Registry._read_json("biomes.json")
	for n in ["marsh_grass", "marsh_mud", "peat", "grave_soil", "bog_water", "autumn_grass", "leaf_dirt", "wisp_crystal_ore", "spirit_amber_ore",
			"riveted_wall", "rust_plate", "brass_plate", "cogstone_ore", "aether_ore", "conveyor_left", "conveyor_right", "steam_vent",
			"spring_pad", "gear_block", "dead_log", "dead_branch", "hanging_willow", "autumn_log", "birch_log", "leaves_spirit",
			"marsh_reeds", "leaves_orange", "leaves_red", "leaves_gold", "gravestone", "iron_fence", "fallen_leaves", "autumn_grass_tall", "stone_lantern", "brass_lamp", "pipe"]:
		_tile_ids[n] = Registry.tile_id(n)
	var wf := float(width)
	for b in bcfg["surface_bands"]:
		_bands.append({"id": String(b["id"]), "cx": float(b["center"]) * wf, "hw": maxf(float(b["half"]) * wf, 6.0)})
	_biome_col.resize(width)
	_biome_col.fill(255)
	_pool_col.resize(width)
	_pool_col.fill(255)
	var m: Dictionary = bcfg["marsh"]
	_setup(_n_pool, 40, float(m["pool_noise_freq"]))
	_setup(_n_wisp, 41, float(m["ore"]["frequency"]))
	_setup(_n_amber, 42, float(bcfg["autumn"]["ore"]["frequency"]))
	_setup(_n_cwmat, 43, 0.06)
	var c: Dictionary = bcfg["clockwork"]
	for i in c["ores"].size():
		var n := FastNoiseLite.new()
		_setup(n, 44 + i, float(c["ores"][i]["frequency"]))
		_n_cw_ore.append(n)
	cw_cell_w = int(c["cell_w"])
	cw_cell_h = int(c["cell_h"])
	cw_active = width >= 480
	var cells := 4
	var cxm := int(float(c["center"]) * wf)
	cw_x0 = cxm - cells * cw_cell_w / 2
	cw_x1 = cw_x0 + cells * cw_cell_w
	cw_center_i = cells / 2
	cw_rows = 2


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
	if _band_id(x) == 1:
		var m: Dictionary = bcfg["marsh"]
		var target := float(height) * float(m["surface_y"]) + _n_surf_detail.get_noise_1d(x + 900.0) * float(m["noise"])
		h = lerpf(h, target, float(m["flatten"]))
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
	if cw_active:
		var cwt := _cw_tile(x, y, sh)
		if cwt >= 0:
			return cwt
	var sb := _band_id(x)
	if sb == 1:
		var pd := _pool_depth(x)
		if pd > 0 and depth < pd:
			return _tile_ids["bog_water"]
	if depth == 0 and not _in_shaft(x, y, depth):
		return _top_tile(sb)
	var mush := _zone_at(x, y, sh)
	if _is_cave_air(x, y, sh, depth, mush):
		return _air
	var dirt: Dictionary = cfg["dirt"]
	var dirt_depth := int(dirt["min_depth"]) + int(round((_n_dirt.get_noise_1d(x) * 0.5 + 0.5) * float(dirt["extra_depth"])))
	if depth <= dirt_depth:
		return _soil_tile(sb, depth)
	if depth < int(dirt["pocket_max_depth"]) and _n_pocket.get_noise_2d(x, y) > float(dirt["pocket_threshold"]):
		return _dirt
	for i in _ore_tile.size():
		if depth >= _ore_min_depth[i] and _ore_noise[i].get_noise_2d(x, y) > _ore_threshold[i]:
			return _ore_tile[i]
	if sb == 1:
		var mo: Dictionary = bcfg["marsh"]["ore"]
		if depth >= int(mo["min_depth"]) and _n_wisp.get_noise_2d(x, y) > float(mo["threshold"]):
			return _tile_ids["wisp_crystal_ore"]
	elif sb == 2:
		var ao: Dictionary = bcfg["autumn"]["ore"]
		if depth >= int(ao["min_depth"]) and _n_amber.get_noise_2d(x, y) > float(ao["threshold"]):
			return _tile_ids["spirit_amber_ore"]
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
	_stamp_surface_biome(out, cx, cy)
	_stamp_clockwork(out, cx, cy)
	return out


## Biome hook for monster spawning and quests: "mushroom" inside a Glow Mushroom Cavern
## zone, "" for ordinary terrain.
func biome_at(x: int, y: int) -> String:
	if x < 0 or x >= width:
		return ""
	var sh := surface_height(x)
	if _zone_at(x, y, sh):
		return "mushroom"
	if cw_active and in_cw_region(x, y):
		return "clockwork"
	if y <= sh + 14 and y >= sh - 60:
		return surface_biome(x)
	return ""


# ---------------------------------------------------------------------- features

func _hash2(a: int, b: int) -> int:
	return absi((a * 73856093) ^ (b * 19349663) ^ (seed_value * 83492791)) & 0x3fffffff


## x of the tree in tree-cell k (cells are `cell` columns wide), or -1 for none.
func tree_x(k: int) -> int:
	var tc: Dictionary = w2["trees"]
	var cell := int(tc["cell"])
	var h := _hash2(k, 31)
	var x := k * cell + 1 + ((h >> 8) % (cell - 2))
	var dens := int(tc["density"])
	if x >= 0 and x < width:
		var tb := _band_id(x)
		if tb == 1:
			dens = int(bcfg["marsh"]["tree"]["density"])
		elif tb == 2:
			dens = int(bcfg["autumn"]["tree"]["density"])
	if h % 100 >= dens:
		return -1
	if x < 4 or x >= width - 4 or absi(x - width / 2) < int(tc["avoid_spawn_radius"]):
		return -1
	if _blocked_x(x, 6):
		return -1
	if _pool_depth(x) > 0:
		return -1
	var sc := _starter_chest()
	if sc != NONE and x >= sc.x - 3 and x <= sc.x + 4:
		return -1
	if absi(surface_height(x - 1) - surface_height(x + 1)) > 2:
		return -1
	return x


func tree_height(x: int) -> int:
	var tc: Dictionary = w2["trees"]
	var tb := _band_id(x)
	if tb != 0:
		var bt: Dictionary = bcfg["marsh" if tb == 1 else "autumn"]["tree"]
		return int(bt["min_height"]) + ((_hash2(x, 57) >> 4) % (int(bt["max_height"]) - int(bt["min_height"]) + 1))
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
		var tb := _band_id(tx)
		if tb != 0:
			_stamp_biome_tree(out, cx, cy, tx, sh, h, tb)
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
	for r in blocked_rects:
		if r.grow(2).has_point(Vector2i(x, y)):
			return false
	if cw_active and in_cw_region(x, y):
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


# ------------------------------------------------------------------ step 7: biomes

## 0 = ordinary forest, 1 = Haunted Graveyard Marsh, 2 = Spiritfall Forest (surface bands, data/biomes.json).
func _band_id(x: int) -> int:
	x = clampi(x, 0, width - 1)
	var v := _biome_col[x]
	if v != 255:
		return v
	var edge := _n_biome.get_noise_2d(float(x), 77.0) * float(bcfg["edge_noise"])
	var out := 0
	for b in _bands:
		if absf(float(x) - float(b["cx"]) + edge) < float(b["hw"]):
			out = 1 if String(b["id"]) == "marsh" else 2
			break
	_biome_col[x] = out
	return out


func surface_biome(x: int) -> String:
	return ["", "marsh", "autumn"][_band_id(x)]


## Depth (tiles) of the bog water pool in column x, 0 = dry.
func _pool_depth(x: int) -> int:
	if x < 0 or x >= width or _band_id(x) != 1:
		return 0
	var v := _pool_col[x]
	if v != 255:
		return v
	var m: Dictionary = bcfg["marsh"]
	var n := _n_pool.get_noise_2d(float(x), 5.0)
	var out := 0
	if n > float(m["pool_threshold"]):
		out = clampi(2 + int((n - float(m["pool_threshold"])) * 9.0), 2, int(m["pool_max_depth"]))
		# keep a dry rim: the neighbours must be pool or the pool ends in a thin shore
		if _band_id(x - 1) != 1 or _band_id(x + 1) != 1:
			out = 0
	_pool_col[x] = out
	return out


func _top_tile(sb: int) -> int:
	if sb == 1:
		return _tile_ids["marsh_grass"]
	if sb == 2:
		return _tile_ids["autumn_grass"]
	return _grass


func _soil_tile(sb: int, depth: int) -> int:
	if sb == 1:
		var m: Dictionary = bcfg["marsh"]
		if depth <= int(m["mud_depth"]):
			return _tile_ids["marsh_mud"]
		if depth <= int(m["mud_depth"]) + int(m["peat_depth"]):
			return _tile_ids["peat"]
	elif sb == 2:
		if depth <= int(bcfg["autumn"]["leaf_dirt_depth"]):
			return _tile_ids["leaf_dirt"]
	return _dirt


func _blocked_x(x: int, margin: int) -> bool:
	for r in blocked_rects:
		if x >= r.position.x - margin and x < r.end.x + margin:
			return true
	return false


func _cw_y0() -> int:
	if cw_y0 == 0:
		cw_y0 = surface_height((cw_x0 + cw_x1) / 2) + int(bcfg["clockwork"]["min_depth"])
		if cw_y0 + cw_rows * cw_cell_h > height - 14:
			cw_active = false
	return cw_y0


func in_cw_region(x: int, y: int) -> bool:
	if not cw_active:
		return false
	var y0 := _cw_y0()
	return cw_active and x >= cw_x0 and x < cw_x1 and y >= y0 and y < y0 + cw_rows * cw_cell_h


func cw_floor_y(j: int) -> int:
	return _cw_y0() + j * cw_cell_h + cw_cell_h - 5


## Interior (air) rectangle of the hall in cell (i, j). The hall at the centre of the top row is the
## Brass Overseer's hall (stamped by Landmarks, 28 x 11 inside).
func cw_hall(i: int, j: int) -> Rect2i:
	var cx0 := cw_x0 + i * cw_cell_w
	var fy := cw_floor_y(j)
	if j == 0 and i == cw_center_i:
		return Rect2i(cx0 + 6, fy - 11, 28, 11)
	var c: Dictionary = bcfg["clockwork"]
	var hh := _hash2(i * 13 + j, 501)
	var wr: Array = c["hall_w"]
	var hr: Array = c["hall_h"]
	var w := int(wr[0]) + hh % (int(wr[1]) - int(wr[0]) + 1)
	var h := int(hr[0]) + (hh >> 8) % (int(hr[1]) - int(hr[0]) + 1)
	var ox := 3 + (hh >> 16) % maxi(1, cw_cell_w - w - 6)
	return Rect2i(cx0 + ox, fy - h, w, h)


## Top-left tile of the 30 x 14 stamp of the Overseer's hall.
func cw_overseer_origin() -> Vector2i:
	return Vector2i(cw_x0 + cw_center_i * cw_cell_w + 5, cw_floor_y(0) - 12)


func cw_link_x(i: int) -> int:
	if i == cw_center_i or i < 0 or i >= 4:
		return -1
	if i != 0 and (_hash2(i, 733) & 1) == 1:
		return -1
	var a := cw_hall(i, 0)
	var b := cw_hall(i, 1)
	var lo := maxi(a.position.x, b.position.x) + 3
	var hi := mini(a.end.x, b.end.x) - 3
	if hi - lo < 4:
		return -1
	return (lo + hi) / 2


## Column of the winding entrance shaft from the surface into the first hall.
func cw_entry_x() -> int:
	var a := cw_hall(0, 0)
	return a.position.x + a.size.x / 2


func _cw_ledge(x: int, y: int, cx: int, y_base: int, hw: int) -> bool:
	var k := (y_base - y) / 4
	if (y_base - y) % 4 != 0 or k < 1:
		return false
	return (x >= cx - hw and x <= cx) if (k % 2 == 0) else (x >= cx and x <= cx + hw)


## Tile of the Clockwork Ruins at (x, y), or -1 outside the region (ordinary terrain applies).
func _cw_tile(x: int, y: int, sh: int) -> int:
	var c: Dictionary = bcfg["clockwork"]
	var y0 := _cw_y0()
	if not cw_active:
		return -1
	var shw := int(c["shaft"]["half_width"])
	# the entrance shaft from the surface
	var ex := cw_entry_x()
	if y < y0 and y >= sh and absi(x - ex) <= shw:
		if _cw_ledge(x, y, ex, cw_floor_y(0) - 8, shw):
			return _tile_ids["brass_plate"]
		return _air
	if x < cw_x0 or x >= cw_x1 or y < y0 or y >= y0 + cw_rows * cw_cell_h:
		return -1
	var i := (x - cw_x0) / cw_cell_w
	var j := (y - y0) / cw_cell_h
	var fy := cw_floor_y(j)
	var h := cw_hall(i, j)
	var inside_hall := x >= h.position.x and x < h.end.x
	if inside_hall and y >= h.position.y and y < h.end.y:
		return _air
	if inside_hall and y == fy:
		return _cw_floor(x, i, j)
	# tunnels between neighbouring halls of the same row
	for k in [i - 1, i]:
		if k < 0 or k + 1 >= 4:
			continue
		var a := cw_hall(k, j)
		var b := cw_hall(k + 1, j)
		if x >= a.end.x and x < b.position.x:
			if y >= fy - int(c["tunnel_h"]) and y < fy:
				return _air
			if y == fy:
				return _tile_ids["brass_plate"]
	# vertical links between the two rows (climbable: ledges every 4 rows)
	for k in [i - 1, i, i + 1]:
		var lx := cw_link_x(k)
		if lx < 0 or absi(x - lx) > shw:
			continue
		var f0 := cw_floor_y(0)
		var f1 := cw_floor_y(1)
		if y >= f0 and y < f1:
			if _cw_ledge(x, y, lx, f1, shw):
				return _tile_ids["brass_plate"]
			return _air
	# solid ruins: riveted walls, rust, brass, and ore
	var depth := y - sh
	for oi in _n_cw_ore.size():
		var oc: Dictionary = c["ores"][oi]
		if depth >= int(oc["min_depth"]) and _n_cw_ore[oi].get_noise_2d(x, y) > float(oc["threshold"]):
			return _tile_ids[String(oc["tile"])]
	var n := _n_cwmat.get_noise_2d(float(x), float(y))
	if n > 0.3:
		return _tile_ids["rust_plate"]
	if n < -0.42:
		return _tile_ids["brass_plate"]
	return _tile_ids["riveted_wall"]


func _cw_floor(x: int, i: int, j: int) -> int:
	var c: Dictionary = bcfg["clockwork"]
	var hv := _hash2(x, 900 + j * 7 + i)
	if hv % int(c["floor_vent_chance"]) == 0 and x % 3 != 0:
		return _tile_ids["steam_vent"]
	if hv % int(c["floor_conveyor_chance"]) == 1:
		return _tile_ids["conveyor_right" if ((x / 6) & 1) == 0 else "conveyor_left"]
	return _tile_ids["brass_plate"]


# ------------------------------------------------------------------ step 7: decoration stamps

func _stamp_biome_tree(out: PackedInt32Array, cx: int, cy: int, tx: int, sh: int, h: int, tb: int) -> void:
	if tb == 1:
		var top := sh - h
		for yy in range(top, sh):
			_put(out, cx, cy, tx, yy, _tile_ids["dead_log"])
		var hh := _hash2(tx, 211)
		for k in 3:
			var side := -1 if ((hh >> k) & 1) == 0 else 1
			var by := top + 1 + k * 2
			var len := 2 + ((hh >> (4 + k)) % 2)
			for d in range(1, len + 1):
				_put(out, cx, cy, tx + side * d, by - (1 if d == len else 0), _tile_ids["dead_branch"])
			if hh % 100 < int(bcfg["marsh"]["willow_chance"]) * 6 and k == 1:
				for d in range(1, 4):
					_put(out, cx, cy, tx + side * len, by + d, _tile_ids["hanging_willow"])
		_put(out, cx, cy, tx, top - 1, _tile_ids["dead_branch"])
		return
	var ac: Dictionary = bcfg["autumn"]
	var top2 := sh - h
	var birch := _hash2(tx, 5) % 4 == 0
	var trunk: int = _tile_ids["birch_log" if birch else "autumn_log"]
	for yy in range(top2, sh):
		_put(out, cx, cy, tx, yy, trunk)
	var leaf_names: Array = ac["leaf_tiles"]
	var leaf: int = _tile_ids[String(leaf_names[_hash2(tx, 9) % leaf_names.size()])]
	if _hash2(tx, 13) % int(ac["spirit_leaf_every"]) == 0:
		leaf = _tile_ids["leaves_spirit"]
	var rx := int(ac["tree"].get("canopy_rx", 4))
	var ry := int(ac["tree"].get("canopy_ry", 3))
	for dy in range(-ry - 1, ry + 1):
		for dx in range(-rx, rx + 1):
			var e := pow(float(dx) / (rx + 0.5), 2.0) + pow(float(dy + 1) / (ry + 0.5), 2.0)
			if e > 1.0:
				continue
			if e > 0.62 and _hash2(tx * 31 + dx, top2 * 17 + dy) % 100 < 28:
				continue
			_put(out, cx, cy, tx + dx, top2 + dy, leaf)


func _stamp_surface_biome(out: PackedInt32Array, cx: int, cy: int) -> void:
	var x0 := cx * CS
	var y0 := cy * CS
	var any := false
	for x in range(maxi(0, x0 - 8), mini(width, x0 + CS + 8), 4):
		if _band_id(x) != 0:
			any = true
			break
	if not any:
		return
	var shc := surface_height(clampi(x0 + CS / 2, 0, width - 1))
	if y0 > shc + 8 or y0 + CS < shc - 24:
		return
	var m: Dictionary = bcfg["marsh"]
	var a: Dictionary = bcfg["autumn"]
	var gy: Dictionary = m["graveyard"]
	var cell := int(gy["cell"])
	for x in range(x0, mini(width, x0 + CS)):
		var tb := _band_id(x)
		if tb == 0:
			continue
		var sh := surface_height(x)
		if sh - 1 < y0 - 1 or sh > y0 + CS + 1:
			pass
		var hx := _hash2(x, 303)
		if tb == 1:
			if _pool_depth(x) > 0:
				continue
			# graveyard patch containing x
			var k := x / cell
			var hk := _hash2(k, 55)
			var px := k * cell + 4 + hk % maxi(1, cell - int(gy["width"]) - 8)
			if hk % 100 < int(gy["chance"]) and x >= px and x < px + int(gy["width"]):
				_put(out, cx, cy, x, sh, _tile_ids["grave_soil"], false)
				_put(out, cx, cy, x, sh + 1, _tile_ids["grave_soil"], false)
				var rel := x - px
				if rel == 0 or rel == int(gy["width"]) - 1 or rel % int(gy["fence_every"]) == 0:
					_put(out, cx, cy, x, sh - 1, _tile_ids["iron_fence"])
				elif rel % 3 == 1 and hx % 5 != 0:
					_put(out, cx, cy, x, sh - 1, _tile_ids["gravestone"])
			elif hx % 100 < int(m["reeds_chance"]) and _pool_depth(x - 1) + _pool_depth(x + 1) >= 0:
				_put(out, cx, cy, x, sh - 1, _tile_ids["marsh_reeds"])
		else:
			if hx % int(a["litter_chance"]) == 0:
				_put(out, cx, cy, x, sh - 1, _tile_ids["fallen_leaves"])
			elif hx % int(a["tall_grass_chance"]) == 1:
				_put(out, cx, cy, x, sh - 1, _tile_ids["autumn_grass_tall"])
			elif hx % int(a["lantern_every"]) == 2 and surface_height(x - 1) == sh and surface_height(x + 1) == sh:
				_put(out, cx, cy, x, sh - 1, _tile_ids["stone_lantern"])
	# spirit gates (6 x 5 objects) on flat ground, one candidate per `gate_every` columns
	var ge := int(a["gate_every"])
	for k in range((x0 - 8) / ge, (x0 + CS + 8) / ge + 1):
		if k < 0:
			continue
		var gx := k * ge + 20 + _hash2(k, 71) % (ge - 40)
		if gx < 4 or gx + 6 >= width or _band_id(gx) != 2 or _band_id(gx + 5) != 2 or _blocked_x(gx, 8):
			continue
		var gsh := surface_height(gx)
		var flat := true
		for d in 6:
			if surface_height(gx + d) != gsh:
				flat = false
		if not flat or _tree_near(gx, 6):
			continue
		for dy in 5:
			for dx in 6:
				_put(out, cx, cy, gx + dx, gsh - 5 + dy, Registry.object_tile("spirit_gate", "idle", dx, dy), false)


func _tree_near(x: int, r: int) -> bool:
	var cell := int(w2["trees"]["cell"])
	for k in range(maxi(0, (x - r) / cell), (x + r) / cell + 2):
		var tx := tree_x(k)
		if tx >= 0 and tx >= x - r and tx <= x + r + 6:
			return true
	return false


func _stamp_clockwork(out: PackedInt32Array, cx: int, cy: int) -> void:
	if not cw_active:
		return
	var x0 := cx * CS
	var y0 := cy * CS
	var ry0 := _cw_y0()
	if not cw_active or x0 + CS < cw_x0 or x0 > cw_x1 or y0 + CS < ry0 or y0 > ry0 + cw_rows * cw_cell_h:
		return
	var c: Dictionary = bcfg["clockwork"]
	for j in cw_rows:
		for i in 4:
			var h := cw_hall(i, j)
			if h.end.x < x0 - 6 or h.position.x > x0 + CS + 6 or h.end.y < y0 - 6 or h.position.y > y0 + CS + 6:
				continue
			if j == 0 and i == cw_center_i:
				continue  # the Overseer's hall is a landmark stamp
			var fy := cw_floor_y(j)
			var lamp := int(c["lamp_every"])
			for x in range(maxi(h.position.x, x0), mini(h.end.x, x0 + CS)):
				var rel := x - h.position.x
				if rel % lamp == lamp / 2:
					_put(out, cx, cy, x, h.position.y, _tile_ids["brass_lamp"])
				elif rel % 2 == 0 and rel % lamp != 0:
					_put(out, cx, cy, x, h.position.y, _tile_ids["pipe"])
				if rel % 11 == 5 and _hash2(x, 17) % 3 == 0:
					for gy in 2:
						_put(out, cx, cy, x, h.position.y + 1 + gy, _tile_ids["gear_block"])
			var hh := _hash2(i * 5 + j, 811)
			var ox := h.position.x + 3 + hh % maxi(1, h.size.x - 10)
			var kind := "broken_automaton" if hh % 2 == 0 else "giant_gear"
			var sz: Array = Registry.object_def(kind)["size"]
			for dy in int(sz[1]):
				for dx in int(sz[0]):
					_put(out, cx, cy, ox + dx, fy - int(sz[1]) + dy, Registry.object_tile(kind, "idle", dx, dy), false)


## Teleport targets for the three step 7 biomes (tile coordinates; the teleport finds a standing spot).
func biome_places() -> Array:
	var out: Array = []
	var seen := {}
	for b in _bands:
		var id := String(b["id"])
		var n := int(seen.get(id, 0)) + 1
		seen[id] = n
		var x := int(b["cx"])
		var nm := "Haunted Graveyard Marsh" if id == "marsh" else "Spiritfall Forest"
		if n > 1:
			nm += " %d" % n
		out.append({"name": nm, "x": x, "y": surface_height(x) - 2})
	_cw_y0()
	if cw_active:
		var ex := cw_entry_x()
		out.append({"name": "Clockwork Ruins (entry hall)", "x": ex, "y": cw_floor_y(0) - 2})
	return out

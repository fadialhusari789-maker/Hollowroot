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
	if depth == 0:
		return _grass
	var caves: Dictionary = cfg["caves"]
	if depth >= int(caves["min_depth"]):
		var ys := float(y) * float(caves["y_stretch"])
		var t := lerpf(float(caves["thin"]), float(caves["wide"]), clampf(float(depth) / float(caves["wide_depth"]), 0.0, 1.0))
		if absf(_n_cave_a.get_noise_2d(x, ys)) < t and absf(_n_cave_b.get_noise_2d(x, ys)) < t * 1.9:
			return _air
		if depth >= int(caves["cavern_min_depth"]) and _n_cavern.get_noise_2d(x, ys) > float(caves["cavern_threshold"]):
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
	return _stone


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
	return out


## Biome hook for monster spawning (and later visuals). "" = ordinary terrain.
## Step 4 adds the Glow Mushroom Cavern here; monsters already list "mushroom" as a habitat.
func biome_at(_x: int, _y: int) -> String:
	return ""

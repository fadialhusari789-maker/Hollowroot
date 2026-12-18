class_name WorldData
extends RefCounted
## Chunked tile storage. Chunks are generated lazily from the WorldGen and only
## player edits are tracked, so the world scales to huge sizes and saves/netsync
## only need the edit list.
##
## A tile cell is an int: low 16 bits = tile id, upper bits reserved (wall,
## variant, liquid level...) so later features need no data migration.

signal tile_changed(x: int, y: int, old_id: int, new_id: int)

const CHUNK_SIZE := 32
const CHUNK_SHIFT := 5
const CHUNK_MASK := 31
const TILE_MASK := 0xFFFF

var width: int
var height: int
var seed_value: int
var generator: WorldGen
var chunks: Dictionary = {}  # chunk key (int) -> PackedInt32Array
var edits: Dictionary = {}  # packed (x,y) -> tile id (STRING-able via Registry)
var _sky_top: Dictionary = {}  # x -> y of first sky-blocking tile (lazily filled)
## Fixed structures (boss arena, ruins) stamped over the generated terrain. They are a
## pure function of the seed (core/structures.gd), so they are NOT edits: never saved,
## identical on every machine. edit key -> tile id, plus per-chunk index for speed.
var structure_tiles: Dictionary = {}
var _structure_by_chunk: Dictionary = {}  # chunk key -> Array of [index, tile id]
var wall_tiles: Dictionary = {}  # step 7: edit key -> back-wall tile id (static, part of the structures)
var _walls_by_chunk: Dictionary = {}  # chunk key -> Array of [local x, local y, wall id]
var surface_override: Dictionary = {}  # x -> first solid y where a structure changed the ground


func _init(p_seed: int, p_width: int, p_height: int) -> void:
	Registry.ensure_loaded()
	seed_value = p_seed
	width = p_width
	height = p_height
	generator = WorldGen.new(p_seed, p_width, p_height)


static func chunk_key(cx: int, cy: int) -> int:
	return (cy << 20) | (cx & 0xFFFFF)


static func edit_key(x: int, y: int) -> int:
	return (y << 24) | (x & 0xFFFFFF)


func chunks_wide() -> int:
	return (width + CHUNK_SIZE - 1) >> CHUNK_SHIFT


func chunks_high() -> int:
	return (height + CHUNK_SIZE - 1) >> CHUNK_SHIFT


func has_chunk(cx: int, cy: int) -> bool:
	return chunks.has(chunk_key(cx, cy))


func get_chunk(cx: int, cy: int) -> PackedInt32Array:
	var k := chunk_key(cx, cy)
	var c = chunks.get(k)
	if c == null:
		c = generator.generate_chunk(cx, cy)
		chunks[k] = c
		for e in _structure_by_chunk.get(k, []):
			c[e[0]] = e[1]
		_apply_edits_to_chunk(cx, cy, c)
	return c


func _apply_edits_to_chunk(cx: int, cy: int, c: PackedInt32Array) -> void:
	if edits.is_empty():
		return
	for ly in CHUNK_SIZE:
		for lx in CHUNK_SIZE:
			var k := edit_key(cx * CHUNK_SIZE + lx, cy * CHUNK_SIZE + ly)
			if edits.has(k):
				c[ly * CHUNK_SIZE + lx] = edits[k]


func in_bounds(x: int, y: int) -> bool:
	return x >= 0 and x < width and y >= 0 and y < height


## Tile id at (x, y). Outside the world: bedrock to the sides/below, air above.
func get_tile(x: int, y: int) -> int:
	if x < 0 or x >= width or y >= height:
		return generator._bedrock
	if y < 0:
		return 0
	var c: PackedInt32Array = get_chunk(x >> CHUNK_SHIFT, y >> CHUNK_SHIFT)
	return c[((y & CHUNK_MASK) << CHUNK_SHIFT) | (x & CHUNK_MASK)] & TILE_MASK


func is_solid(x: int, y: int) -> bool:
	return Registry.solid[get_tile(x, y)] == 1


## Authoritative edit. Only the simulation should call this (it validates).
func set_tile(x: int, y: int, id: int) -> bool:
	if not in_bounds(x, y):
		return false
	var c: PackedInt32Array = get_chunk(x >> CHUNK_SHIFT, y >> CHUNK_SHIFT)
	var idx := ((y & CHUNK_MASK) << CHUNK_SHIFT) | (x & CHUNK_MASK)
	var old := c[idx] & TILE_MASK
	if old == id:
		return false
	c[idx] = (c[idx] & ~TILE_MASK) | id
	edits[edit_key(x, y)] = id
	_update_sky_top(x, y, old, id)
	tile_changed.emit(x, y, old, id)
	return true


## Registers structure tiles (edit key -> tile id). Call before chunks are generated;
## chunks that already exist are patched too (edits still win).
func add_structure_tiles(cells: Dictionary, surface: Dictionary = {}) -> void:
	for k in cells:
		structure_tiles[k] = cells[k]
		var x: int = k & 0xFFFFFF
		var y: int = k >> 24
		var ck := chunk_key(x >> CHUNK_SHIFT, y >> CHUNK_SHIFT)
		var idx := ((y & CHUNK_MASK) << CHUNK_SHIFT) | (x & CHUNK_MASK)
		if not _structure_by_chunk.has(ck):
			_structure_by_chunk[ck] = []
		_structure_by_chunk[ck].append([idx, cells[k]])
		if chunks.has(ck) and not edits.has(k):
			chunks[ck][idx] = cells[k]
	for x in surface:
		surface_override[x] = surface[x]
		_sky_top.erase(x)


## Back walls (never solid): drawn behind the tiles; pure function of the seed like the structures.
func add_walls(cells: Dictionary) -> void:
	for k in cells:
		wall_tiles[k] = cells[k]
		var x: int = k & 0xFFFFFF
		var y: int = k >> 24
		var ck := chunk_key(x >> CHUNK_SHIFT, y >> CHUNK_SHIFT)
		if not _walls_by_chunk.has(ck):
			_walls_by_chunk[ck] = []
		_walls_by_chunk[ck].append([x & CHUNK_MASK, y & CHUNK_MASK, cells[k]])


func walls_in_chunk(cx: int, cy: int) -> Array:
	return _walls_by_chunk.get(chunk_key(cx, cy), [])


func wall_at(x: int, y: int) -> int:
	return int(wall_tiles.get(edit_key(x, y), 0))


## The tile a cell has without any player edit (terrain + structures).
func base_tile(x: int, y: int) -> int:
	var k := edit_key(x, y)
	if structure_tiles.has(k):
		return structure_tiles[k]
	return generator.tile_at(x, y)


## First y (from the top) in column x whose tile blocks sunlight; world height if none.
func sky_top(x: int) -> int:
	if x < 0 or x >= width:
		return 0
	var v = _sky_top.get(x)
	if v == null:
		v = surface_override.get(x, generator.surface_height(x))
		_sky_top[x] = v
	return v


func _update_sky_top(x: int, y: int, old: int, new_id: int) -> void:
	var top := sky_top(x)
	var new_solid := Registry.solid[new_id] == 1
	var old_solid := Registry.solid[old] == 1
	if new_solid and y < top:
		_sky_top[x] = y
	elif old_solid and not new_solid and y == top:
		var yy := y + 1
		while yy < height and Registry.solid[get_tile(x, yy)] == 0:
			yy += 1
		_sky_top[x] = yy


# --- persistence (edits only; the rest regenerates from the seed) ---

func edits_to_array() -> Array:
	var out := []
	for k in edits:
		var x: int = k & 0xFFFFFF
		var y: int = k >> 24
		out.append([x, y, Registry.tile_name(edits[k])])
	return out


func apply_edits_array(arr: Array) -> void:
	for e in arr:
		var x: int = e[0]
		var y: int = e[1]
		var id := Registry.tile_id(String(e[2]))
		edits[edit_key(x, y)] = id
		if chunks.has(chunk_key(x >> CHUNK_SHIFT, y >> CHUNK_SHIFT)):
			var c: PackedInt32Array = chunks[chunk_key(x >> CHUNK_SHIFT, y >> CHUNK_SHIFT)]
			c[((y & CHUNK_MASK) << CHUNK_SHIFT) | (x & CHUNK_MASK)] = id
	_sky_top.clear()
	var cols := {}
	for e in arr:
		cols[int(e[0])] = true
	for x in cols:
		var yy := 0
		while yy < height and Registry.solid[get_tile(x, yy)] == 0:
			yy += 1
		_sky_top[x] = yy

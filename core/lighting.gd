class_name Lighting
extends RefCounted
## Tile light propagation. Pure logic, no rendering.
## Light is a float 0..1. Sky light enters every air tile above a column's sky_top,
## tiles with a `light` value (0..15 in tiles.json) emit, and light decays
## multiplicatively per tile (exponential falloff = smooth, round gradients).
## Propagation uses 8 neighbours with distance-correct diagonals so light spreads in
## circles instead of diamonds. Tunables live in data/game.json "lighting".


## Fast copy of the tile ids in a rect (row-wise from chunk storage).
static func gather(world: WorldData, x0: int, y0: int, w: int, h: int) -> PackedInt32Array:
	var tiles := PackedInt32Array()
	tiles.resize(w * h)
	var cs := WorldData.CHUNK_SIZE
	for ly in h:
		var y := y0 + ly
		var row := ly * w
		if y < 0:
			continue  # air above the world
		if y >= world.height or x0 < 0 or x0 + w > world.width:
			for lx in w:
				tiles[row + lx] = world.get_tile(x0 + lx, y)
			continue
		var cy := y >> WorldData.CHUNK_SHIFT
		var ry := (y & WorldData.CHUNK_MASK) * cs
		var lx := 0
		while lx < w:
			var x := x0 + lx
			var cx := x >> WorldData.CHUNK_SHIFT
			var chunk := world.get_chunk(cx, cy)
			var cx_end := mini(w, lx + cs - (x & WorldData.CHUNK_MASK))
			var ci := ry + (x & WorldData.CHUNK_MASK)
			for k in range(lx, cx_end):
				tiles[row + k] = chunk[ci] & WorldData.TILE_MASK
				ci += 1
			lx = cx_end
	return tiles


## `extra`: dynamic emitters that are not tiles, Array of Vector3i(tile_x, tile_y, level 0..15)
## (Glow Moth, ...).
static func compute(world: WorldData, x0: int, y0: int, w: int, h: int, sky_level: float, out_wall: PackedByteArray = PackedByteArray(), with_sky: bool = true, extra: Array = []) -> PackedFloat32Array:
	return propagate(world, gather(world, x0, y0, w, h), x0, y0, w, h, sky_level, out_wall, with_sky, extra)


## Returns [light, emitter_only_light, wall_mask] sharing one tile gather.
static func compute_all(world: WorldData, x0: int, y0: int, w: int, h: int, sky_level: float, extra: Array = []) -> Array:
	var tiles := gather(world, x0, y0, w, h)
	var wall := PackedByteArray()
	var light := propagate(world, tiles, x0, y0, w, h, sky_level, wall, true, extra)
	var emit := propagate(world, tiles, x0, y0, w, h, 0.0, PackedByteArray(), false, extra)
	return [light, emit, wall]


static func propagate(world: WorldData, tiles: PackedInt32Array, x0: int, y0: int, w: int, h: int, sky_level: float, out_wall: PackedByteArray, with_sky: bool, extra: Array = []) -> PackedFloat32Array:
	var cfg: Dictionary = Registry.game["lighting"]
	var air_d := float(cfg["air_decay"])
	var solid_d := float(cfg["solid_decay"])
	var min_l := float(cfg["min_light"])
	var air_diag := pow(air_d, 1.4142)
	var solid_diag := pow(solid_d, 1.4142)
	var n := w * h
	var level := PackedFloat32Array()
	level.resize(n)
	var dec := PackedFloat32Array()
	dec.resize(n)
	var decd := PackedFloat32Array()
	decd.resize(n)
	var is_sky := PackedByteArray()
	is_sky.resize(n)
	out_wall.resize(n)
	var queue := PackedInt32Array()
	queue.resize(n)
	var qtail := 0
	var solid := Registry.solid
	var emit := Registry.light_emit
	var tops := PackedInt32Array()
	tops.resize(w)
	for lx in w:
		tops[lx] = world.sky_top(x0 + lx)
	for ly in h:
		var y := y0 + ly
		var row := ly * w
		for lx in w:
			var t := tiles[row + lx]
			var i := row + lx
			if solid[t] == 1:
				dec[i] = solid_d
				decd[i] = solid_diag
			else:
				dec[i] = air_d
				decd[i] = air_diag
			var l := float(emit[t]) / 15.0
			var top := tops[lx]
			if y < top:
				if with_sky and sky_level > l:
					l = sky_level
					is_sky[i] = 1
			elif solid[t] == 0:
				out_wall[i] = 1
			if l > min_l:
				level[i] = l
				if is_sky[i] == 0:
					queue[qtail] = i
					qtail += 1
	for e in extra:
		var ex: int = e.x - x0
		var ey: int = e.y - y0
		if ex < 0 or ey < 0 or ex >= w or ey >= h:
			continue
		var ei := ey * w + ex
		var el := float(e.z) / 15.0
		if el > level[ei] and el > min_l:
			level[ei] = el
			if is_sky[ei] == 0:
				queue[qtail] = ei
				qtail += 1
	# Open sky only needs to seed the cells touching something that is not open sky.
	if with_sky:
		for ly in h:
			var row := ly * w
			for lx in w:
				var i := row + lx
				if is_sky[i] == 0:
					continue
				var edge := lx == 0 or lx == w - 1 or ly == 0 or ly == h - 1
				if not edge:
					edge = is_sky[i - 1] == 0 or is_sky[i + 1] == 0 or is_sky[i - w] == 0 or is_sky[i + w] == 0 \
						or is_sky[i - w - 1] == 0 or is_sky[i - w + 1] == 0 or is_sky[i + w - 1] == 0 or is_sky[i + w + 1] == 0
				if edge:
					queue[qtail] = i
					qtail += 1
	var qhead := 0
	var eps := 0.004
	while qhead < qtail:
		var i := queue[qhead]
		qhead += 1
		var l := level[i]
		if l <= min_l:
			continue
		var lx := i % w
		var ly := i / w
		var left := lx > 0
		var right := lx < w - 1
		var up := ly > 0
		var down := ly < h - 1
		if qtail + 8 >= queue.size():
			queue.resize(queue.size() * 2)
		if left:
			var j := i - 1
			var nl := l * dec[j]
			if nl > level[j] + eps:
				level[j] = nl
				queue[qtail] = j
				qtail += 1
			if up:
				j = i - w - 1
				nl = l * decd[j]
				if nl > level[j] + eps:
					level[j] = nl
					queue[qtail] = j
					qtail += 1
			if down:
				j = i + w - 1
				nl = l * decd[j]
				if nl > level[j] + eps:
					level[j] = nl
					queue[qtail] = j
					qtail += 1
		if right:
			var j := i + 1
			var nl := l * dec[j]
			if nl > level[j] + eps:
				level[j] = nl
				queue[qtail] = j
				qtail += 1
			if up:
				j = i - w + 1
				nl = l * decd[j]
				if nl > level[j] + eps:
					level[j] = nl
					queue[qtail] = j
					qtail += 1
			if down:
				j = i + w + 1
				nl = l * decd[j]
				if nl > level[j] + eps:
					level[j] = nl
					queue[qtail] = j
					qtail += 1
		if up:
			var j := i - w
			var nl := l * dec[j]
			if nl > level[j] + eps:
				level[j] = nl
				queue[qtail] = j
				qtail += 1
		if down:
			var j := i + w
			var nl := l * dec[j]
			if nl > level[j] + eps:
				level[j] = nl
				queue[qtail] = j
				qtail += 1
	return level

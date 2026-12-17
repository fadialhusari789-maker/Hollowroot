class_name Lighting
extends RefCounted
## Tile light propagation. Pure logic, no rendering.
## Light is a float 0..1. Sky light enters every air tile above a column's sky_top,
## tiles with a `light` value (0..15 in tiles.json) emit, and light decays
## multiplicatively per tile (exponential falloff = smooth, round gradients).
## Propagation uses 8 neighbours with distance-correct diagonals so light spreads in
## circles instead of diamonds. Tunables live in data/game.json "lighting".


## Returns light (w*h floats) for the tile rect. `with_sky=false` computes emitters
## only (used for the warm torch glow). `out_wall` (optional) receives 1 for
## underground non-solid cells (cave air that should show a back wall).
static func compute(world: WorldData, x0: int, y0: int, w: int, h: int, sky_level: float, out_wall: PackedByteArray = PackedByteArray(), with_sky: bool = true) -> PackedFloat32Array:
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
	for ly in h:
		var y := y0 + ly
		var row := ly * w
		for lx in w:
			var x := x0 + lx
			var t := world.get_tile(x, y)
			var i := row + lx
			if solid[t] == 1:
				dec[i] = solid_d
				decd[i] = solid_diag
			else:
				dec[i] = air_d
				decd[i] = air_diag
			var l := float(emit[t]) / 15.0
			var top := world.sky_top(x)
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

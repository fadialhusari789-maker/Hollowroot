class_name Lighting
extends RefCounted
## Tile light propagation. Pure logic, no rendering. Light levels are 0..15.
## Sky light enters every air tile above a column's sky_top, tiles with a
## `light` value emit, and light falls off by 1 per air tile and 3 per solid tile.

const MAX_LEVEL := 15
const AIR_FALLOFF := 1
const SOLID_FALLOFF := 2


## Returns a PackedByteArray (w*h) of light levels for the tile rect.
## `out_wall` (optional) receives 1 for underground non-solid cells (cave air that
## should show a back wall instead of the sky).
static func compute(world: WorldData, x0: int, y0: int, w: int, h: int, sky_level: int, out_wall: PackedByteArray = PackedByteArray()) -> PackedByteArray:
	var n := w * h
	var level := PackedByteArray()
	level.resize(n)
	var cost := PackedByteArray()
	cost.resize(n)
	var queue := PackedInt32Array()
	queue.resize(n * 3)
	var qtail := 0
	out_wall.resize(n)
	var solid := Registry.solid
	var emit := Registry.light_emit
	for ly in h:
		var y := y0 + ly
		var row := ly * w
		for lx in w:
			var x := x0 + lx
			var t := world.get_tile(x, y)
			var i := row + lx
			cost[i] = SOLID_FALLOFF if solid[t] == 1 else AIR_FALLOFF
			var l := emit[t]
			var top := world.sky_top(x)
			if y < top:
				if sky_level > l:
					l = sky_level
			elif solid[t] == 0:
				out_wall[i] = 1
			if l > 0:
				level[i] = l
				queue[qtail] = i
				qtail += 1
	var qhead := 0
	# Plain BFS with re-queueing (levels only ever increase, cap is tiny).
	while qhead < qtail:
		var i := queue[qhead]
		qhead += 1
		if qtail + 4 >= queue.size():
			queue.resize(queue.size() * 2)
		var l := level[i]
		var lx := i % w
		var ly := i / w
		if lx > 0:
			var j := i - 1
			var nl := l - cost[j]
			if nl > level[j]:
				level[j] = nl
				queue[qtail] = j
				qtail += 1
		if lx < w - 1:
			var j := i + 1
			var nl := l - cost[j]
			if nl > level[j]:
				level[j] = nl
				queue[qtail] = j
				qtail += 1
		if ly > 0:
			var j := i - w
			var nl := l - cost[j]
			if nl > level[j]:
				level[j] = nl
				queue[qtail] = j
				qtail += 1
		if ly < h - 1:
			var j := i + w
			var nl := l - cost[j]
			if nl > level[j]:
				level[j] = nl
				queue[qtail] = j
				qtail += 1
	return level

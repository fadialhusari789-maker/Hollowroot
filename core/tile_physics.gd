class_name TilePhysics
extends RefCounted
## AABB-vs-tile collision. Stateless; works for players and drops.

const T := Registry.TILE_SIZE
const EPS := 0.001


static func hits_solid(world: WorldData, pos: Vector2, size: Vector2) -> bool:
	var x0 := floori(pos.x / T)
	var x1 := floori((pos.x + size.x - EPS) / T)
	var y0 := floori(pos.y / T)
	var y1 := floori((pos.y + size.y - EPS) / T)
	for ty in range(y0, y1 + 1):
		for tx in range(x0, x1 + 1):
			if Registry.solid[world.get_tile(tx, ty)] == 1:
				return true
	return false


## Moves a box horizontally. Returns true if blocked. `step` > 0 allows hopping
## up ledges up to that many pixels (Terraria-style auto step) when grounded.
static func move_x(world: WorldData, pos: Vector2, size: Vector2, dx: float, step: float, grounded: bool) -> Dictionary:
	var res := {"pos": pos, "blocked": false, "lift": 0.0}
	var np := pos + Vector2(dx, 0)
	if not hits_solid(world, np, size):
		res["pos"] = np
		return res
	if grounded and step > 0.0:
		# Row of the obstacle's top relative to our feet.
		var bottom := pos.y + size.y
		var row_top := floorf((bottom - EPS) / T) * T
		var lift := bottom - row_top
		if lift > 0.0 and lift <= step + 0.01:
			var lp := Vector2(np.x, pos.y - lift - EPS)
			if not hits_solid(world, lp, size):
				res["pos"] = lp
				res["lift"] = lift
				return res
	res["blocked"] = true
	if dx > 0:
		var col := floori((np.x + size.x - EPS) / T)
		np.x = col * T - size.x - EPS
	else:
		var col := floori(np.x / T)
		np.x = (col + 1) * T + EPS
	if hits_solid(world, Vector2(np.x, pos.y), size):
		np.x = pos.x
	res["pos"] = Vector2(np.x, pos.y)
	return res


## Moves vertically. Returns {pos, blocked}.
static func move_y(world: WorldData, pos: Vector2, size: Vector2, dy: float) -> Dictionary:
	var res := {"pos": pos, "blocked": false}
	var np := pos + Vector2(0, dy)
	if not hits_solid(world, np, size):
		res["pos"] = np
		return res
	res["blocked"] = true
	if dy > 0:
		var row := floori((np.y + size.y - EPS) / T)
		np.y = row * T - size.y - EPS
	else:
		var row := floori(np.y / T)
		np.y = (row + 1) * T + EPS
	if hits_solid(world, Vector2(pos.x, np.y), size):
		np.y = pos.y
	res["pos"] = Vector2(pos.x, np.y)
	return res

class_name WorldView
extends Node2D
## Presentation of the tile world. Builds one TileMapLayer per visible chunk and
## keeps it in sync via the simulation's tile_changed signal. Holds no game state.

const T := Registry.TILE_SIZE
const CS := WorldData.CHUNK_SIZE

var sim: Simulation
var layers: Dictionary = {}  # chunk key -> TileMapLayer
var wall_layers: Dictionary = {}  # chunk key -> TileMapLayer of back walls (step 7), drawn darker behind tiles
var builds_per_frame := 3


func setup(p_sim: Simulation) -> void:
	sim = p_sim
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	sim.tile_changed.connect(_on_tile_changed)


static func variant_for(x: int, y: int) -> int:
	return ((x * 73856093) ^ (y * 19349663)) & (TileAtlas.VARIANTS - 1)


## Call every frame with the visible world rectangle (pixels).
func update_visible(view: Rect2, build_all_now: bool = false) -> void:
	var cx0 := maxi(0, floori(view.position.x / (CS * T)) - 1)
	var cx1 := mini(sim.world.chunks_wide() - 1, floori(view.end.x / (CS * T)) + 1)
	var cy0 := maxi(0, floori(view.position.y / (CS * T)) - 1)
	var cy1 := mini(sim.world.chunks_high() - 1, floori(view.end.y / (CS * T)) + 1)
	var budget := 100000 if build_all_now else builds_per_frame
	# Build nearest-first (centre of view outwards is good enough: row-major is fine at this budget).
	for cy in range(cy0, cy1 + 1):
		for cx in range(cx0, cx1 + 1):
			var k := WorldData.chunk_key(cx, cy)
			if not layers.has(k):
				_build_chunk(cx, cy)
				budget -= 1
				if budget <= 0:
					break
		if budget <= 0:
			break
	# Free far-away chunk nodes (data stays in the world).
	var drop: Array = []
	for k in layers:
		var cx := int(k) & 0xFFFFF
		var cy := int(k) >> 20
		if cx < cx0 - 3 or cx > cx1 + 3 or cy < cy0 - 3 or cy > cy1 + 3:
			drop.append(k)
	for k in drop:
		layers[k].queue_free()
		layers.erase(k)
		if wall_layers.has(k):
			wall_layers[k].queue_free()
			wall_layers.erase(k)


func _build_chunk(cx: int, cy: int) -> void:
	var data := sim.world.get_chunk(cx, cy)
	var layer := TileMapLayer.new()
	layer.tile_set = TileAtlas.tileset()
	layer.rendering_quadrant_size = CS
	layer.position = Vector2(cx * CS * T, cy * CS * T)
	layer.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for ly in CS:
		for lx in CS:
			var id := data[ly * CS + lx] & WorldData.TILE_MASK
			if id != 0:
				layer.set_cell(Vector2i(lx, ly), 0, Vector2i(id, variant_for(cx * CS + lx, cy * CS + ly)))
	# Step 7: back walls of the landmarks, drawn first and darker so rooms read as rooms.
	var walls: Array = sim.world.walls_in_chunk(cx, cy)
	if not walls.is_empty():
		var wl := TileMapLayer.new()
		wl.tile_set = TileAtlas.tileset()
		wl.rendering_quadrant_size = CS
		wl.position = layer.position
		wl.modulate = Color(0.5, 0.5, 0.55)
		wl.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		for w in walls:
			var wx: int = w[0]  # chunk-local
			var wy: int = w[1]
			wl.set_cell(Vector2i(wx, wy), 0, Vector2i(int(w[2]), variant_for(cx * CS + wx, cy * CS + wy)))
		add_child(wl)
		wall_layers[WorldData.chunk_key(cx, cy)] = wl
	add_child(layer)
	layers[WorldData.chunk_key(cx, cy)] = layer


func _on_tile_changed(x: int, y: int, _old: int, new_id: int) -> void:
	var k := WorldData.chunk_key(x >> WorldData.CHUNK_SHIFT, y >> WorldData.CHUNK_SHIFT)
	var layer: TileMapLayer = layers.get(k)
	if layer == null:
		return
	var local := Vector2i(x & WorldData.CHUNK_MASK, y & WorldData.CHUNK_MASK)
	if new_id == 0:
		layer.erase_cell(local)
	else:
		layer.set_cell(local, 0, Vector2i(new_id, variant_for(x, y)))

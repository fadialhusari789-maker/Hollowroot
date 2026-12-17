class_name TileAtlas
extends RefCounted
## Builds the placeholder tile art at runtime from the colours in tiles.json, so
## adding a tile = adding a JSON entry. Real art later: replace build() with a
## loader for a PNG atlas using the same (tile id, variant) layout.

const T := Registry.TILE_SIZE
const VARIANTS := 4

static var _texture: ImageTexture
static var _tileset: TileSet


static func texture() -> ImageTexture:
	if _texture == null:
		_build()
	return _texture


static func tileset() -> TileSet:
	if _tileset == null:
		_build()
	return _tileset


## Source rect inside the atlas for tile id / variant (used by the HUD icons too).
static func region(id: int, variant: int = 0) -> Rect2:
	return Rect2(id * T, variant * T, T, T)


static func _build() -> void:
	Registry.ensure_loaded()
	var n := Registry.tiles.size()
	var img := Image.create(n * T, VARIANTS * T, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for id in range(1, n):
		for v in VARIANTS:
			var tile := _make_tile(Registry.tiles[id], id, v)
			img.blit_rect(tile, Rect2i(0, 0, T, T), Vector2i(id * T, v * T))
	_texture = ImageTexture.create_from_image(img)
	_tileset = TileSet.new()
	_tileset.tile_size = Vector2i(T, T)
	var src := TileSetAtlasSource.new()
	src.texture = _texture
	src.texture_region_size = Vector2i(T, T)
	for id in range(1, n):
		for v in VARIANTS:
			src.create_tile(Vector2i(id, v))
	_tileset.add_source(src, 0)


static func _shade(c: Color, f: float) -> Color:
	return Color(clampf(c.r * f, 0, 1), clampf(c.g * f, 0, 1), clampf(c.b * f, 0, 1), c.a)


static func _make_tile(def: Dictionary, id: int, variant: int) -> Image:
	var img := Image.create(T, T, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = id * 7919 + variant * 104729
	var style: String = def.get("style", "block")
	if style == "torch":
		return _make_torch(img)
	var base := Color(String(def.get("color", "#ff00ff")))
	var speck := Color(String(def.get("speck", "#000000")))
	for y in T:
		for x in T:
			var f := 1.0 + rng.randf_range(-0.05, 0.05)
			img.set_pixel(x, y, _shade(base, f))
	# Speckles for texture.
	for i in 9:
		var sx := rng.randi_range(0, T - 2)
		var sy := rng.randi_range(0, T - 2)
		var w := rng.randi_range(1, 2)
		for dy in w:
			for dx in rng.randi_range(1, 3):
				if sx + dx < T and sy + dy < T:
					img.set_pixel(sx + dx, sy + dy, speck)
	if style == "ore":
		var ore := Color(String(def.get("ore_color", "#ffffff")))
		for i in 5:
			var cx := rng.randi_range(2, T - 4)
			var cy := rng.randi_range(2, T - 4)
			for dy in rng.randi_range(1, 3):
				for dx in rng.randi_range(2, 3):
					img.set_pixel(cx + dx - 1, cy + dy, ore)
			img.set_pixel(cx, cy, _shade(ore, 1.3))
	elif style == "grass":
		var g := Color(String(def.get("top_color", "#4fb43c")))
		for x in T:
			var depth := 3 + (1 if rng.randf() < 0.5 else 0) + (1 if rng.randf() < 0.2 else 0)
			for y in depth:
				img.set_pixel(x, y, _shade(g, 1.1 - y * 0.08 + rng.randf_range(-0.04, 0.04)))
	# Square-block grid readability: light top/left edge, dark bottom/right edge.
	for i in T:
		img.set_pixel(i, 0, _blend(img.get_pixel(i, 0), Color.WHITE, 0.10))
		img.set_pixel(0, i, _blend(img.get_pixel(0, i), Color.WHITE, 0.08))
		img.set_pixel(i, T - 1, _blend(img.get_pixel(i, T - 1), Color.BLACK, 0.28))
		img.set_pixel(T - 1, i, _blend(img.get_pixel(T - 1, i), Color.BLACK, 0.22))
	return img


static func _blend(a: Color, b: Color, k: float) -> Color:
	return Color(lerpf(a.r, b.r, k), lerpf(a.g, b.g, k), lerpf(a.b, b.b, k), a.a)


static func _make_torch(img: Image) -> Image:
	for y in range(6, 16):
		img.set_pixel(7, y, Color("#6b4423"))
		img.set_pixel(8, y, Color("#8a5a2e"))
	for y in range(2, 7):
		var half := 1 if y < 4 else 2
		for x in range(8 - half, 8 + half):
			img.set_pixel(x, y, Color("#ffcf3a") if y > 3 else Color("#fff1a0"))
	img.set_pixel(7, 1, Color("#ff8a2a"))
	img.set_pixel(8, 2, Color("#ff8a2a"))
	img.set_pixel(6, 4, Color("#ff8a2a"))
	img.set_pixel(9, 4, Color("#ff8a2a"))
	return img

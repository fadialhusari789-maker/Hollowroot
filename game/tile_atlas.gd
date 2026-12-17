class_name TileAtlas
extends RefCounted
## Builds the placeholder tile art at runtime from the colours in tiles.json, so
## adding a tile = adding a JSON entry. Real art later: replace build() with a
## loader for a PNG atlas using the same (tile id, variant) layout.

const T := Registry.TILE_SIZE
const VARIANTS := 4

static var _texture: ImageTexture
static var _tileset: TileSet
static var _obj_images := {}  # "kind|state" -> full object image
static var _obj_icons := {}  # kind -> ImageTexture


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
	# Step 6: real pixel art (art/tiles/<id>.png = 4 variants side by side) wins over the code drawing.
	var art := Sprites.tile_art(String(def.get("id", "")))
	if art != null and art.get_width() >= T * (variant + 1):
		art.convert(Image.FORMAT_RGBA8)
		img.blit_rect(art, Rect2i(variant * T, 0, T, T), Vector2i.ZERO)
		return img
	if style == "torch":
		return _make_torch(img)
	if style == "object":
		var full := object_image(String(def["obj"]), String(def["obj_state"]))
		img.blit_rect(full, Rect2i(int(def["ox"]) * T, int(def["oy"]) * T, T, T), Vector2i.ZERO)
		return img
	if style in ["mushroom", "stalk", "cap", "leaves", "log"]:
		return _make_nature(def, img, rng, style)
	var base := Color(String(def.get("color", "#ff00ff")))
	var speck := Color(String(def.get("speck", "#000000")))
	for y in T:
		for x in T:
			var f := 1.0 + rng.randf_range(-0.05, 0.05)
			img.set_pixel(x, y, _shade(base, f))
	# Speckles for texture.
	for i in (0 if style == "blight" or style == "heart" else 9):
		var sx := rng.randi_range(0, T - 2)
		var sy := rng.randi_range(0, T - 2)
		var w := rng.randi_range(1, 2)
		for dy in w:
			for dx in rng.randi_range(1, 3):
				if sx + dx < T and sy + dy < T:
					img.set_pixel(sx + dx, sy + dy, speck)
	if style == "blight" or style == "heart" or def.has("vein"):
		# Step 4d: the Blight has thin grey-violet veins, NOT ore-like specks, so it
		# no longer reads as "the Blight spawns ore".
		var vein := Color(String(def.get("vein", "#8c7aa0")))
		for i in 3:
			var vx := float(rng.randi_range(0, T - 1))
			var vy := float(rng.randi_range(0, T - 1))
			var ang := rng.randf() * TAU
			for st in 9:
				ang += rng.randf_range(-0.7, 0.7)
				vx += cos(ang)
				vy += sin(ang)
				var px := int(vx)
				var py := int(vy)
				if px >= 0 and px < T and py >= 0 and py < T:
					img.set_pixel(px, py, vein)
	if style == "heart":
		# A Blight Heart: a dark knot with a glowing ring and core (StoryView adds a
		# pulsing aura on top), clearly a living thing and not ore.
		var ring := Color(String(def.get("ring_color", "#b06cff")))
		var core := Color(String(def.get("ore_color", "#ff6a3a")))
		for y in T:
			for x in T:
				var d := Vector2(x - 7.5, y - 7.5).length()
				if d < 2.6:
					img.set_pixel(x, y, core.lerp(Color.WHITE, 0.25 if d < 1.2 else 0.0))
				elif d < 4.0:
					img.set_pixel(x, y, _shade(base, 0.55))
				elif d < 5.4:
					img.set_pixel(x, y, ring)
	if style == "ore":
		var ore := Color(String(def.get("ore_color", "#ffffff")))
		for i in 5:
			var cx := rng.randi_range(2, T - 4)
			var cy := rng.randi_range(2, T - 4)
			for dy in rng.randi_range(1, 3):
				for dx in rng.randi_range(2, 3):
					img.set_pixel(cx + dx - 1, cy + dy, ore)
			img.set_pixel(cx, cy, _shade(ore, 1.3))
	elif style == "plank":
		var dark := _shade(base, 0.8)
		for y in [3, 7, 11, 15]:
			for x in T:
				img.set_pixel(x, y, dark)
		for y in T:
			img.set_pixel(7 if (y / 4) % 2 == 0 else 12, y, dark)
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


static func _make_nature(def: Dictionary, img: Image, rng: RandomNumberGenerator, style: String) -> Image:
	var base := Color(String(def.get("color", "#ff00ff")))
	var dark := Color(String(def.get("speck", "#000000")))
	match style:
		"log":
			# Trunk 10 px wide, bark lines, a little root flare is implied by the variants.
			for y in T:
				for x in range(3, 13):
					var f := 1.0 + (0.1 if x < 6 else (-0.12 if x > 10 else 0.0)) + rng.randf_range(-0.04, 0.04)
					img.set_pixel(x, y, _shade(base, f))
				for x in [5, 8, 10]:
					if rng.randf() < 0.6:
						img.set_pixel(x, y, dark)
			for i in 3:
				var by := rng.randi_range(1, 13)
				img.set_pixel(7, by, dark)
				img.set_pixel(8, by + 1, dark)
		"leaves":
			for y in T:
				for x in T:
					if rng.randf() < 0.86:
						var f := 1.0 + rng.randf_range(-0.18, 0.12)
						img.set_pixel(x, y, _shade(base, f if rng.randf() < 0.7 else f * 0.7))
		"mushroom":
			var cap := Color(String(def.get("color", "#6ff2d8")))
			for y in range(9, 16):
				for x in [7, 8]:
					img.set_pixel(x, y, Color("#d8cfee"))
			for y in range(4, 9):
				var half := 2 + (y - 4) if y < 7 else 5
				for x in range(8 - half, 8 + half):
					img.set_pixel(x, y, _shade(cap, 1.0 - (y - 4) * 0.05))
			for p in [Vector2i(6, 6), Vector2i(10, 5), Vector2i(8, 7)]:
				img.set_pixel(p.x, p.y, Color("#c870f0"))
		"stalk":
			for y in T:
				for x in range(5, 11):
					img.set_pixel(x, y, _shade(base, 1.0 + (0.1 if x < 7 else (-0.1 if x > 8 else 0.0))))
				if rng.randf() < 0.5:
					img.set_pixel(8, y, dark)
		"cap":
			var spot := Color(String(def.get("speck", "#c870f0")))
			for y in T:
				for x in T:
					img.set_pixel(x, y, _shade(base, 1.0 + rng.randf_range(-0.08, 0.08)))
			for i in 4:
				var sx := rng.randi_range(1, 13)
				var sy := rng.randi_range(1, 13)
				img.set_pixel(sx, sy, spot)
				img.set_pixel(sx + 1, sy, spot)
	return img


## Placeholder art for a whole multi-tile object state; every cell is a slice of it.
static func object_image(kind: String, state: String) -> Image:
	var key := kind + "|" + state
	if _obj_images.has(key):
		return _obj_images[key]
	var def := Registry.object_def(kind)
	var sz: Array = def["size"]
	var w := int(sz[0]) * T
	var h := int(sz[1]) * T
	var real := Sprites.object_art(kind, state)
	if real != null and real.get_width() == w and real.get_height() == h:
		real.convert(Image.FORMAT_RGBA8)
		_obj_images[key] = real
		return real
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var wood := Color("#a8763a")
	var wood_d := Color("#7a5230")
	var wood_l := Color("#c8964e")
	var iron := Color("#4a4f5a")
	match String(def.get("art", kind)):
		"workbench":
			img.fill_rect(Rect2i(1, 4, w - 2, 5), wood_l)
			img.fill_rect(Rect2i(1, 4, w - 2, 1), Color("#e0b070"))
			img.fill_rect(Rect2i(2, 9, 3, 7), wood_d)
			img.fill_rect(Rect2i(w - 5, 9, 3, 7), wood_d)
			img.fill_rect(Rect2i(8, 1, 6, 3), iron)
		"furnace":
			img.fill_rect(Rect2i(2, 4, w - 4, h - 4), Color("#80848c"))
			img.fill_rect(Rect2i(2, 4, w - 4, 3), Color("#a0a4ac"))
			img.fill_rect(Rect2i(w / 2 - 7, h - 15, 14, 11), Color("#2a1a14"))
			img.fill_rect(Rect2i(w / 2 - 5, h - 12, 10, 8), Color("#ff8a2a"))
			img.fill_rect(Rect2i(w / 2 - 3, h - 10, 6, 6), Color("#ffe27a"))
			img.fill_rect(Rect2i(w - 12, 0, 6, 6), Color("#5a5e66"))
		"anvil":
			img.fill_rect(Rect2i(3, 3, w - 6, 5), iron)
			img.fill_rect(Rect2i(3, 3, w - 6, 1), Color("#8a90a0"))
			img.fill_rect(Rect2i(w / 2 - 4, 8, 8, 4), iron)
			img.fill_rect(Rect2i(w / 2 - 8, 12, 16, 4), Color("#3a3e48"))
		"chest":
			img.fill_rect(Rect2i(2, 8, w - 4, h - 9), wood)
			img.fill_rect(Rect2i(2, 8, w - 4, 8), wood_l)
			img.fill_rect(Rect2i(2, 15, w - 4, 2), wood_d)
			img.fill_rect(Rect2i(2, 8, 2, h - 9), iron)
			img.fill_rect(Rect2i(w - 4, 8, 2, h - 9), iron)
			img.fill_rect(Rect2i(w / 2 - 2, 14, 4, 5), Color("#f2d338"))
		"table":
			img.fill_rect(Rect2i(1, 4, w - 2, 5), wood_l)
			img.fill_rect(Rect2i(1, 4, w - 2, 1), Color("#e0b070"))
			img.fill_rect(Rect2i(3, 9, 3, h - 9), wood_d)
			img.fill_rect(Rect2i(w - 6, 9, 3, h - 9), wood_d)
		"chair":
			img.fill_rect(Rect2i(4, 1, 3, h - 2), wood_d)
			img.fill_rect(Rect2i(4, h - 10, 9, 3), wood_l)
			img.fill_rect(Rect2i(11, h - 8, 2, 8), wood_d)
		"bed":
			img.fill_rect(Rect2i(0, h - 9, w, 5), wood_d)
			img.fill_rect(Rect2i(0, h - 16, 4, 12), wood)
			img.fill_rect(Rect2i(w - 4, h - 13, 4, 9), wood)
			img.fill_rect(Rect2i(4, h - 14, w - 8, 6), Color("#c04a4a"))
			img.fill_rect(Rect2i(4, h - 14, 12, 5), Color("#f0e8e0"))
			img.fill_rect(Rect2i(1, h - 4, 3, 4), wood_d)
			img.fill_rect(Rect2i(w - 4, h - 4, 3, 4), wood_d)
		"door":
			if state == "closed":
				img.fill_rect(Rect2i(3, 0, 10, h), wood)
				img.fill_rect(Rect2i(3, 0, 10, 2), wood_d)
				img.fill_rect(Rect2i(5, 3, 6, h / 2 - 4), wood_l)
				img.fill_rect(Rect2i(5, h / 2 + 1, 6, h / 2 - 4), wood_l)
				img.fill_rect(Rect2i(10, h / 2 - 1, 2, 3), Color("#f2d338"))
			else:
				img.fill_rect(Rect2i(0, 0, 3, h), wood_d)
				img.fill_rect(Rect2i(0, 0, 3, 2), wood)
		_:
			# Generic furniture (step 4c): a panel in the object's own "color" with a light top edge.
			var gc := Color(String(def.get("color", "#a8763a")))
			img.fill_rect(Rect2i(1, 1, w - 2, h - 2), gc)
			img.fill_rect(Rect2i(1, 1, w - 2, 2), gc.lightened(0.3))
			img.fill_rect(Rect2i(1, h - 3, w - 2, 2), gc.darkened(0.3))
			img.fill_rect(Rect2i(1, 1, 2, h - 2), gc.darkened(0.15))
			if def.has("glow"):
				var gl := Color(String(def["glow"]))
				img.fill_rect(Rect2i(w / 2 - 2, h / 3, 4, 4), gl)
				img.fill_rect(Rect2i(w / 2 - 1, h / 3 - 1, 2, 6), gl.lightened(0.4))
	if def.has("tint"):
		# Recolour a base art (a stone table is the wood table with a grey tint, and so on).
		var tc := Color(String(def["tint"]))
		for yy in h:
			for xx in w:
				var px := img.get_pixel(xx, yy)
				if px.a > 0.0:
					img.set_pixel(xx, yy, Color(px.r * tc.r, px.g * tc.g, px.b * tc.b, px.a))
	_obj_images[key] = img
	return img


## Texture of a whole object for inventory icons and drops.
static func object_icon(kind: String) -> ImageTexture:
	if not _obj_icons.has(kind):
		var state: String = Registry.object_def(kind)["states"].keys()[0]
		_obj_icons[kind] = ImageTexture.create_from_image(object_image(kind, state))
	return _obj_icons[kind]

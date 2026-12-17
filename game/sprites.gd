class_name Sprites
extends RefCounted
## Step 6: loads the imported pixel-art PNGs (res://art, produced by tools/import_art.py).
## Every lookup returns null when a file is missing so callers keep their old
## code-drawn placeholder. Textures are cached; frame info comes from data/sprites.json.

static var _tex := {}
static var _flash := {}
static var _info: Dictionary = {}
static var _info_loaded := false


static func tex(path: String) -> Texture2D:
	if _tex.has(path):
		return _tex[path]
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path) as Texture2D
	_tex[path] = t
	return t


static func tile_art(tile_name: String) -> Image:
	var t := tex("res://art/tiles/%s.png" % tile_name)
	return t.get_image() if t != null else null


static func object_art(kind: String, state: String) -> Image:
	var t := tex("res://art/objects/%s__%s.png" % [kind, state])
	return t.get_image() if t != null else null


static func item_icon(id: String) -> Texture2D:
	return tex("res://art/items/%s.png" % id)


static func info(group: String, name: String) -> Dictionary:
	if not _info_loaded:
		_info_loaded = true
		var f := FileAccess.open("res://data/sprites.json", FileAccess.READ)
		if f != null:
			var d = JSON.parse_string(f.get_as_text())
			if d is Dictionary:
				_info = d
	return _info.get(group, {}).get(name, {})


## White silhouette of a texture, drawn on top with alpha = hit flash.
static func flash_tex(t: Texture2D) -> Texture2D:
	if not _flash.has(t):
		var img := t.get_image()
		for y in img.get_height():
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				if c.a > 0.0:
					img.set_pixel(x, y, Color(1, 1, 1, c.a))
		_flash[t] = ImageTexture.create_from_image(img)
	return _flash[t]


## Draws one frame (col,row) of a sheet with its bottom-centre at `foot` (local coordinates).
static func draw_frame(ci: CanvasItem, t: Texture2D, fw: int, fh: int, col: int, row: int, foot: Vector2, flash: float = 0.0, modulate: Color = Color.WHITE) -> void:
	var src := Rect2(col * fw, row * fh, fw, fh)
	var dst := Rect2(foot.x - fw * 0.5, foot.y - fh, fw, fh)
	ci.draw_texture_rect_region(t, dst, src, modulate)
	if flash > 0.0:
		ci.draw_texture_rect_region(flash_tex(t), dst, src, Color(1, 1, 1, clampf(flash * 4.0, 0.0, 0.85)))

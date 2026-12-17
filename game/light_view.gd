class_name LightView
extends Sprite2D
## Draws the darkness overlay from Lighting.compute(). The light grid is rebuilt only
## when needed (view left the computed region, a tile changed inside it, or the
## sky brightness step changed), never every frame.

const T := Registry.TILE_SIZE
const MARGIN := 14  # tiles of slack around the view

var sim: Simulation
var region := Rect2i()
var _dirty := true
var _last_sky := -1
var _cooldown := 0.0
var last_compute_ms := 0.0
var enabled := true
var _lut := PackedFloat32Array()
var _image: Image
var _tex: ImageTexture


func setup(p_sim: Simulation) -> void:
	sim = p_sim
	centered = false
	scale = Vector2(T, T)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	z_index = 50
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	sim.tile_changed.connect(_on_tile_changed)
	for l in 16:
		var f := float(l) / 15.0
		_lut.append(clampf(1.0 - pow(f, 0.85), 0.0, 0.985))


func sky_level() -> int:
	var night: float = Registry.game["night_light"]
	return int(round(lerpf(night, 1.0, sim.daylight()) * 15.0))


func _on_tile_changed(x: int, y: int, _o: int, _n: int) -> void:
	if region.has_point(Vector2i(x, y)) or _near_region(x, y):
		_dirty = true


func _near_region(x: int, y: int) -> bool:
	return region.grow(MARGIN).has_point(Vector2i(x, y))


## view: visible world rect in pixels.
func update_view(view: Rect2, delta: float) -> void:
	visible = enabled
	if not enabled:
		return
	_cooldown -= delta
	var need := Rect2i(floori(view.position.x / T) - 2, floori(view.position.y / T) - 2,
		ceili(view.size.x / T) + 4, ceili(view.size.y / T) + 4)
	var sky := sky_level()
	if sky != _last_sky:
		_dirty = true
	if not region.encloses(need):
		_dirty = true
	if not _dirty or _cooldown > 0.0:
		return
	_recompute(need, sky)


func force_update(view: Rect2) -> void:
	var need := Rect2i(floori(view.position.x / T) - 2, floori(view.position.y / T) - 2,
		ceili(view.size.x / T) + 4, ceili(view.size.y / T) + 4)
	_recompute(need, sky_level())


func _recompute(need: Rect2i, sky: int) -> void:
	var t0 := Time.get_ticks_usec()
	var r := need.grow(MARGIN)
	var levels := Lighting.compute(sim.world, r.position.x, r.position.y, r.size.x, r.size.y, sky)
	var n := r.size.x * r.size.y
	var bytes := PackedByteArray()
	bytes.resize(n * 4)
	var col := Color(0.015, 0.02, 0.05)
	var cr := int(col.r * 255.0)
	var cg := int(col.g * 255.0)
	var cb := int(col.b * 255.0)
	for i in n:
		var o := i * 4
		bytes[o] = cr
		bytes[o + 1] = cg
		bytes[o + 2] = cb
		bytes[o + 3] = int(_lut[levels[i]] * 255.0)
	if _image == null or _image.get_width() != r.size.x or _image.get_height() != r.size.y:
		_image = Image.create_from_data(r.size.x, r.size.y, false, Image.FORMAT_RGBA8, bytes)
		_tex = ImageTexture.create_from_image(_image)
		texture = _tex
	else:
		_image.set_data(r.size.x, r.size.y, false, Image.FORMAT_RGBA8, bytes)
		_tex.update(_image)
	region = r
	position = Vector2(r.position.x * T, r.position.y * T)
	_last_sky = sky
	_dirty = false
	_cooldown = 0.04
	last_compute_ms = float(Time.get_ticks_usec() - t0) / 1000.0

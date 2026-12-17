class_name LightView
extends Sprite2D
## Draws the darkness overlay from Lighting.compute(). The light grid is rebuilt only
## when needed (view left the computed region, a tile changed inside it, or the
## sky brightness step changed), never every frame.

const T := Registry.TILE_SIZE
const MARGIN := 12  # tiles of slack around the view

var sim: Simulation
var region := Rect2i()
var _dirty := true
var _last_sky := -1.0
var _cooldown := 0.0
var last_compute_ms := 0.0
var enabled := true
var _lut := PackedFloat32Array()
var _image: Image
var _tex: ImageTexture
var backdrop := Sprite2D.new()
var glow := Sprite2D.new()
var _gimage: Image
var _gtex: ImageTexture
const GLOW_COLOR := Color(1.0, 0.62, 0.28)
var _bimage: Image
var _btex: ImageTexture


func setup(p_sim: Simulation) -> void:
	sim = p_sim
	centered = false
	scale = Vector2(T, T)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	z_index = 50
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	sim.tile_changed.connect(_on_tile_changed)
	backdrop.centered = false
	backdrop.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	backdrop.z_index = -60  # relative to this node's z (50) -> behind the tiles
	backdrop.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(backdrop)
	glow.centered = false
	glow.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	glow.z_index = 1
	glow.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.material = mat
	add_child(glow)
	var gamma: float = Registry.game["lighting"]["gamma"]
	for l in 257:
		var f := float(l) / 256.0
		_lut.append(clampf(1.0 - pow(f, gamma), 0.0, 0.985))


func sky_level() -> float:
	var night: float = Registry.game["night_light"]
	return snappedf(lerpf(night, 1.0, sim.daylight()), 0.02)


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


func _recompute(need: Rect2i, sky: float) -> void:
	var t0 := Time.get_ticks_usec()
	var r := need.grow(MARGIN)
	var wall := PackedByteArray()
	var levels := Lighting.compute(sim.world, r.position.x, r.position.y, r.size.x, r.size.y, sky, wall)
	var emit_levels := Lighting.compute(sim.world, r.position.x, r.position.y, r.size.x, r.size.y, 0.0, PackedByteArray(), false)
	var n := r.size.x * r.size.y
	var gbytes := PackedByteArray()
	gbytes.resize(n * 4)
	var bytes := PackedByteArray()
	bytes.resize(n * 4)
	var col := Color(0.015, 0.02, 0.05)
	var cr := int(col.r * 255.0)
	var cg := int(col.g * 255.0)
	var cb := int(col.b * 255.0)
	var wbytes := PackedByteArray()
	wbytes.resize(n * 4)
	var surf_cache := {}
	for i in n:
		if wall[i] == 1:
			var gx := r.position.x + (i % r.size.x)
			var gy := r.position.y + (i / r.size.x)
			var st: int = surf_cache.get(gx, -1)
			if st < 0:
				st = sim.world.generator.surface_height(gx)
				surf_cache[gx] = st
			var jitter := ((gx * 73856093) ^ (gy * 19349663)) & 7
			var base := Vector3(0.20, 0.15, 0.11) if gy < st + 16 else Vector3(0.17, 0.18, 0.21)
			var k := 1.0 + float(jitter - 3) * 0.018
			var wo := i * 4
			wbytes[wo] = int(clampf(base.x * k, 0, 1) * 255.0)
			wbytes[wo + 1] = int(clampf(base.y * k, 0, 1) * 255.0)
			wbytes[wo + 2] = int(clampf(base.z * k, 0, 1) * 255.0)
			wbytes[wo + 3] = 255
		var o := i * 4
		var el := emit_levels[i]
		if el > 0.02:
			var gk := pow(el, 1.6) * 0.6
			gbytes[o] = int(GLOW_COLOR.r * gk * 255.0)
			gbytes[o + 1] = int(GLOW_COLOR.g * gk * 255.0)
			gbytes[o + 2] = int(GLOW_COLOR.b * gk * 255.0)
			gbytes[o + 3] = 255
		bytes[o] = cr
		bytes[o + 1] = cg
		bytes[o + 2] = cb
		bytes[o + 3] = int(_lut[int(clampf(levels[i], 0.0, 1.0) * 256.0)] * 255.0)
	if _image == null or _image.get_width() != r.size.x or _image.get_height() != r.size.y:
		_image = Image.create_from_data(r.size.x, r.size.y, false, Image.FORMAT_RGBA8, bytes)
		_tex = ImageTexture.create_from_image(_image)
		texture = _tex
	else:
		_image.set_data(r.size.x, r.size.y, false, Image.FORMAT_RGBA8, bytes)
		_tex.update(_image)
	if _bimage == null or _bimage.get_width() != r.size.x or _bimage.get_height() != r.size.y:
		_bimage = Image.create_from_data(r.size.x, r.size.y, false, Image.FORMAT_RGBA8, wbytes)
		_btex = ImageTexture.create_from_image(_bimage)
		backdrop.texture = _btex
	else:
		_bimage.set_data(r.size.x, r.size.y, false, Image.FORMAT_RGBA8, wbytes)
		_btex.update(_bimage)
	if _gimage == null or _gimage.get_width() != r.size.x or _gimage.get_height() != r.size.y:
		_gimage = Image.create_from_data(r.size.x, r.size.y, false, Image.FORMAT_RGBA8, gbytes)
		_gtex = ImageTexture.create_from_image(_gimage)
		glow.texture = _gtex
	else:
		_gimage.set_data(r.size.x, r.size.y, false, Image.FORMAT_RGBA8, gbytes)
		_gtex.update(_gimage)
	region = r
	position = Vector2(r.position.x * T, r.position.y * T)
	_last_sky = sky
	_dirty = false
	_cooldown = 0.04
	last_compute_ms = float(Time.get_ticks_usec() - t0) / 1000.0

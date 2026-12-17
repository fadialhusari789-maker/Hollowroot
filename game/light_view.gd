class_name LightView
extends Sprite2D
## Draws the darkness overlay, the warm torch glow and the cave back wall.
## Lighting.compute_all() produces float light grids on the CPU only when needed
## (view left the computed region, a tile changed inside it, or the sky brightness
## step changed); a small GPU shader turns each grid into smooth gradients, so there
## is no per-cell CPU image building.

const T := Registry.TILE_SIZE
const MARGIN := 10  # tiles of slack around the view

const DARK_SHADER := """
shader_type canvas_item;
uniform float gamma = 1.3;
void fragment() {
	float l = clamp(texture(TEXTURE, UV).r, 0.0, 1.0);
	float a = clamp(1.0 - pow(l, gamma), 0.0, 0.985);
	COLOR = vec4(0.015, 0.02, 0.05, a);
}
"""
const GLOW_SHADER := """
shader_type canvas_item;
render_mode blend_add;
void fragment() {
	float l = clamp(texture(TEXTURE, UV).r, 0.0, 1.0);
	float g = pow(l, 1.6) * 0.6;
	COLOR = vec4(vec3(1.0, 0.62, 0.28) * g, 1.0);
}
"""
const WALL_SHADER := """
shader_type canvas_item;
uniform vec2 grid_size = vec2(64.0, 64.0);
uniform float origin_y = 0.0;
uniform float dirt_limit_y = 100.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	float m = texture(TEXTURE, UV).r;
	if (m < 0.001) { discard; }
	vec2 cell = floor(UV * grid_size);
	float j = 0.85 + hash(cell) * 0.3;
	float gy = origin_y + cell.y;
	vec3 dirt = vec3(0.20, 0.15, 0.11);
	vec3 stone = vec3(0.17, 0.18, 0.21);
	vec3 c = mix(dirt, stone, smoothstep(dirt_limit_y - 6.0, dirt_limit_y + 6.0, gy));
	COLOR = vec4(c * j, 1.0);
}
"""

var sim: Simulation
var region := Rect2i()
var _dirty := true
var _last_sky := -1.0
var _last_dyn := 0  # signature of the monster light sources (tile + level)
var _cooldown := 0.0
var last_compute_ms := 0.0
var enabled := true
var backdrop := Sprite2D.new()
var glow := Sprite2D.new()


func setup(p_sim: Simulation) -> void:
	sim = p_sim
	centered = false
	scale = Vector2(T, T)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	z_index = 50
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	sim.tile_changed.connect(_on_tile_changed)
	var dm := ShaderMaterial.new()
	dm.shader = Shader.new()
	dm.shader.code = DARK_SHADER
	dm.set_shader_parameter("gamma", float(Registry.game["lighting"]["gamma"]))
	material = dm
	for spr in [backdrop, glow]:
		spr.centered = false
		spr.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(spr)
	backdrop.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	backdrop.z_index = -60  # relative to this node (z 50): behind the tiles
	var wm := ShaderMaterial.new()
	wm.shader = Shader.new()
	wm.shader.code = WALL_SHADER
	backdrop.material = wm
	glow.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	glow.z_index = 1
	var gm := ShaderMaterial.new()
	gm.shader = Shader.new()
	gm.shader.code = GLOW_SHADER
	glow.material = gm


func sky_level() -> float:
	var night: float = Registry.game["night_light"]
	return snappedf(lerpf(night, 1.0, sim.daylight()), 0.02)


func _on_tile_changed(x: int, y: int, _o: int, _n: int) -> void:
	if region.grow(MARGIN).has_point(Vector2i(x, y)):
		_dirty = true


## view: visible world rect in pixels.
func update_view(view: Rect2, delta: float) -> void:
	visible = enabled
	if not enabled:
		return
	_cooldown -= delta
	var need := _need(view)
	var sky := sky_level()
	var dyn := _dyn_signature()
	if sky != _last_sky or not region.encloses(need) or dyn != _last_dyn:
		_dirty = true
	if not _dirty or _cooldown > 0.0:
		return
	_recompute(need, sky)


func _dyn_signature() -> int:
	var h := 17
	var area := region.grow(MARGIN)
	for e in sim.dynamic_lights():
		if not area.has_point(Vector2i(e.x, e.y)):
			continue
		h = (h * 31 + e.x * 7919 + e.y * 104729 + e.z) & 0x7fffffff
	return h


func force_update(view: Rect2) -> void:
	_recompute(_need(view), sky_level())


func _need(view: Rect2) -> Rect2i:
	return Rect2i(floori(view.position.x / T) - 2, floori(view.position.y / T) - 2,
		ceili(view.size.x / T) + 4, ceili(view.size.y / T) + 4)


func _float_texture(data: PackedFloat32Array, w: int, h: int, tex: ImageTexture) -> ImageTexture:
	var img := Image.create_from_data(w, h, false, Image.FORMAT_RF, data.to_byte_array())
	img.convert(Image.FORMAT_RH)  # half float: filterable on every GLES3 / WebGL2 device
	if tex == null or tex.get_width() != w or tex.get_height() != h:
		return ImageTexture.create_from_image(img)
	tex.update(img)
	return tex


func _recompute(need: Rect2i, sky: float) -> void:
	var t0 := Time.get_ticks_usec()
	var r := need.grow(MARGIN)
	var res := Lighting.compute_all(sim.world, r.position.x, r.position.y, r.size.x, r.size.y, sky, sim.dynamic_lights())
	texture = _float_texture(res[0], r.size.x, r.size.y, texture as ImageTexture)
	glow.texture = _float_texture(res[1], r.size.x, r.size.y, glow.texture as ImageTexture)
	var wimg := Image.create_from_data(r.size.x, r.size.y, false, Image.FORMAT_R8, res[2])
	var wtex := backdrop.texture as ImageTexture
	if wtex == null or wtex.get_width() != r.size.x or wtex.get_height() != r.size.y:
		backdrop.texture = ImageTexture.create_from_image(wimg)
	else:
		wtex.update(wimg)
	var wm := backdrop.material as ShaderMaterial
	wm.set_shader_parameter("grid_size", Vector2(r.size.x, r.size.y))
	wm.set_shader_parameter("origin_y", float(r.position.y))
	wm.set_shader_parameter("dirt_limit_y", float(sim.world.height) * float(Registry.worldgen["surface"]["base"]) + 30.0)
	region = r
	position = Vector2(r.position.x * T, r.position.y * T)
	_last_sky = sky
	_last_dyn = _dyn_signature()
	_dirty = false
	_cooldown = 0.04
	last_compute_ms = float(Time.get_ticks_usec() - t0) / 1000.0

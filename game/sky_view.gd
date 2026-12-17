class_name SkyView
extends CanvasLayer
## Sky gradient, sun, moon and stars behind the world. Purely cosmetic.

var sim: Simulation
var _canvas: Control

const DAY_TOP := Color("#3f8fe0")
const DAY_BOTTOM := Color("#a8dcff")
const NIGHT_TOP := Color("#03040d")
const NIGHT_BOTTOM := Color("#0d1330")
const DUSK := Color("#ff8a50")


func setup(p_sim: Simulation) -> void:
	sim = p_sim
	layer = -10
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_sky)
	add_child(_canvas)


func _process(_delta: float) -> void:
	_canvas.queue_redraw()


func _draw_sky() -> void:
	var size := _canvas.size
	var d := sim.daylight()
	var t := sim.time_of_day
	var top := NIGHT_TOP.lerp(DAY_TOP, d)
	var bot := NIGHT_BOTTOM.lerp(DAY_BOTTOM, d)
	# Warm horizon at dawn/dusk.
	var dusk := clampf(1.0 - absf(d - 0.5) * 2.0, 0.0, 1.0)
	bot = bot.lerp(DUSK, dusk * 0.55)
	var pts := PackedVector2Array([Vector2(0, 0), Vector2(size.x, 0), Vector2(size.x, size.y), Vector2(0, size.y)])
	var cols := PackedColorArray([top, top, bot, bot])
	_canvas.draw_polygon(pts, cols)
	# Stars.
	if d < 0.6:
		var a := (0.6 - d) / 0.6
		var rng := RandomNumberGenerator.new()
		rng.seed = 42
		for i in 70:
			var p := Vector2(rng.randf() * size.x, rng.randf() * size.y * 0.7)
			var tw := 0.6 + 0.4 * sin(Time.get_ticks_msec() * 0.002 + i)
			_canvas.draw_rect(Rect2(p, Vector2(2, 2)), Color(1, 1, 1, a * tw))
	# Sun (rises at t=0.25, sets at 0.75) and moon (opposite).
	var sun_ang := (t - 0.25) * TAU
	var c := Vector2(size.x * 0.5, size.y * 0.95)
	var r := size.x * 0.42
	var sun := c + Vector2(cos(sun_ang), -sin(sun_ang)) * Vector2(r, size.y * 0.8)
	var moon := c - Vector2(cos(sun_ang), -sin(sun_ang)) * Vector2(r, size.y * 0.8)
	var sun_tex := Sprites.tex("res://art/sky/sun.png")
	var moon_tex := Sprites.tex("res://art/sky/moon.png")
	var cloud_tex := Sprites.tex("res://art/sky/clouds.png")
	if cloud_tex != null and d > 0.1:
		var cw := float(cloud_tex.get_width()) * 2.0
		var drift := fposmod(Time.get_ticks_msec() * 0.004, cw * 1.5)
		for row in 2:
			var x := -fposmod(drift * (1.0 + row * 0.4) + row * cw * 0.7, cw * 1.5)
			while x < size.x:
				_canvas.draw_texture_rect(cloud_tex, Rect2(x, size.y * (0.10 + row * 0.12), cw, cloud_tex.get_height() * 2.0), false, Color(1, 1, 1, clampf(d, 0.0, 1.0) * (0.9 - row * 0.25)))
				x += cw * 1.5
	if sin(sun_ang) > -0.15:
		if sun_tex != null:
			_canvas.draw_circle(sun, 46, Color(1, 0.95, 0.6, 0.22))
			_canvas.draw_texture_rect(sun_tex, Rect2(sun - sun_tex.get_size() * 0.5, sun_tex.get_size()), false)
		else:
			_canvas.draw_circle(sun, 30, Color(1, 0.95, 0.6, 0.35))
			_canvas.draw_circle(sun, 22, Color(1, 0.97, 0.7))
	if sin(sun_ang) < 0.15:
		if moon_tex != null:
			_canvas.draw_texture_rect(moon_tex, Rect2(moon - moon_tex.get_size() * 0.5, moon_tex.get_size()), false)
		else:
			_canvas.draw_circle(moon, 20, Color(0.85, 0.9, 1.0))
			_canvas.draw_circle(moon + Vector2(6, -3), 18, bot.lerp(top, 0.3))

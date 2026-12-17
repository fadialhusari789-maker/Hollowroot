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
	if sin(sun_ang) > -0.15:
		_canvas.draw_circle(sun, 30, Color(1, 0.95, 0.6, 0.35))
		_canvas.draw_circle(sun, 22, Color(1, 0.97, 0.7))
	if sin(sun_ang) < 0.15:
		_canvas.draw_circle(moon, 20, Color(0.85, 0.9, 1.0))
		_canvas.draw_circle(moon + Vector2(6, -3), 18, bot.lerp(top, 0.3))

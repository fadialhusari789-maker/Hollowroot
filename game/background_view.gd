class_name BackgroundView
extends CanvasLayer
## Step 6: parallax backgrounds (surface hills and forest, caves, glow-mushroom caverns,
## the Guardian's ruined arena) between the sky and the world. The set follows where
## the local player is; sets cross-fade. Layers are 1920 x 720, bottom-anchored, tile
## horizontally, and are darkened at night. Data: data/backgrounds.json.

var sim: Simulation
var camera: Camera2D
var local_pid := 1
var _canvas: Control
var _cfg: Dictionary = {}
var _alpha := {}  # set name -> 0..1
var current := "surface"


func setup(p_sim: Simulation, p_camera: Camera2D, pid: int) -> void:
	sim = p_sim
	camera = p_camera
	local_pid = pid
	layer = -9
	var f := FileAccess.open("res://data/backgrounds.json", FileAccess.READ)
	if f != null:
		_cfg = JSON.parse_string(f.get_as_text())
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_bg)
	add_child(_canvas)


func pick_set(p: PlayerState) -> String:
	if p == null:
		return "surface"
	var camp = sim.campaign
	if camp != null and camp.structures != null and camp.structures.in_arena(p.center(), 4.0):
		return "arena"
	var zone: String = sim.combat.zone_of(p)
	if zone == "surface":
		return "surface"
	if zone in ["marsh", "autumn", "clockwork"] and _cfg.get("sets", {}).has(zone):
		return zone
	return "mushroom" if zone == "mushroom" else "cave"


func _process(delta: float) -> void:
	if _cfg.is_empty():
		return
	current = pick_set(sim.players.get(local_pid))
	var step := delta / maxf(float(_cfg.get("fade_seconds", 1.0)), 0.05)
	for name in _cfg["sets"]:
		var a := float(_alpha.get(name, 0.0))
		_alpha[name] = clampf(a + (step if name == current else -step), 0.0, 1.0)
	_canvas.queue_redraw()


func _draw_bg() -> void:
	if _cfg.is_empty() or camera == null:
		return
	var vs := _canvas.size
	var cam := camera.get_screen_center_position()
	var z := camera.zoom.x
	var day := sim.daylight()
	var sh := float(sim.world.generator.surface_height(clampi(int(cam.x / 16.0), 0, sim.world.width - 1))) * 16.0
	for name in _cfg["sets"]:
		var a := float(_alpha.get(name, 0.0))
		if a <= 0.01:
			continue
		var set: Dictionary = _cfg["sets"][name]
		var night := Color(String(set.get("night_tint", "#ffffff")))
		var tint := night.lerp(Color.WHITE, clampf(day * 1.2, 0.0, 1.0))
		tint.a = a
		for l in set["layers"]:
			var t := Sprites.tex("res://art/bg/%s.png" % l["file"])
			if t == null and l.has("fallback"):
				t = Sprites.tex("res://art/bg/%s.png" % l["fallback"])
			if t == null:
				continue
			var lt := tint
			lt.a *= float(l.get("alpha", 1.0))
			var w := float(t.get_width())
			var h := float(t.get_height())
			# One art pixel = `z` screen pixels would shrink the layer; backgrounds keep their own
			# fixed scale (viewport height / 720, rounded to whole pixels) and only scroll.
			var k := maxf(1.0, roundf(vs.y / h))
			var sp := float(l["speed"])
			var x0 := -fposmod(cam.x * sp * z, w * k)
			# Hills sink as you go below the horizon and rise a little when you climb.
			var dy := 0.0
			if name in ["surface", "arena", "marsh", "autumn"]:
				dy = clampf((sh - cam.y) * float(l.get("dip", 0.0)) * z, -420.0, 260.0)
			var y0 := vs.y - h * k + dy - float(l.get("lift", 0.0)) * k  # "lift": raise a layer whose ground line is near its bottom edge
			var cx := x0
			while cx < vs.x:
				_canvas.draw_texture_rect(t, Rect2(cx, y0, w * k, h * k), false, lt)
				cx += w * k

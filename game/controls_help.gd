class_name ControlsHelp
extends CanvasLayer
## Controls help screen (F1 or the pause menu button). Rows come from data/controls_help.json and
## the live input map, so rebinding shows up here. Click, Esc or F1 closes it.

var open := false
var _canvas: Control
var _cfg: Dictionary = {}


func setup() -> void:
	layer = 70
	var f := FileAccess.open("res://data/controls_help.json", FileAccess.READ)
	if f != null:
		_cfg = JSON.parse_string(f.get_as_text())
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw)
	add_child(_canvas)
	visible = false


func toggle() -> void:
	open = not open
	visible = open
	_canvas.queue_redraw()


func close() -> void:
	open = false
	visible = false


## Key names for an input action, e.g. "A / Left".
static func keys_for(action: String) -> String:
	if not InputMap.has_action(action):
		return "?"
	var out: Array = []
	for e in InputMap.action_get_events(action):
		var t := e.as_text().replace(" (Physical)", "").replace(" Mouse Button", " mouse").replace("Left mouse", "Left click").replace("Right mouse", "Right click")
		if not out.has(t):
			out.append(t)
	return " / ".join(out)


func handle_event(event: InputEvent) -> bool:
	if not open:
		return false
	if event is InputEventMouseButton and event.pressed:
		close()
		return true
	if event is InputEventKey and event.pressed and not event.echo:
		if event.is_action_pressed("controls_help") or event.is_action_pressed("pause"):
			close()
		return true
	return event is InputEventMouse


func _draw() -> void:
	if not open or _cfg.is_empty():
		return
	var vs := _canvas.size
	var s := clampf(vs.y / 720.0, 0.8, 2.2)
	_canvas.draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.62))
	var panel := Rect2(vs * 0.5 - Vector2(560, 330) * s, Vector2(1120, 660) * s)
	panel = panel.intersection(Rect2(Vector2.ZERO, vs)).grow(-4.0)
	if not UiSkin.panel(_canvas, panel):
		_canvas.draw_rect(panel, Color(0.12, 0.08, 0.06, 0.97))
		_canvas.draw_rect(panel, Color(0.85, 0.55, 0.2), false, 2.0)
	var font := ThemeDB.fallback_font
	_canvas.draw_string(font, panel.position + Vector2(0, 40 * s), "CONTROLS", HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, int(26 * s), Color(1, 0.9, 0.55))
	_canvas.draw_string(font, panel.position + Vector2(0, panel.size.y - 14 * s), "Click anywhere, Esc or F1 to close.   Keys shown are your current keys.", HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, int(13 * s), Color(1, 1, 1, 0.7))
	var col_w := (panel.size.x - 60 * s) / 2.0
	var cols := [panel.position.x + 24 * s, panel.position.x + 36 * s + col_w]
	var ys := [panel.position.y + 72 * s, panel.position.y + 72 * s]
	var order := [0, 1, 0, 1, 0]  # which column each section goes in
	var i := 0
	for sec in _cfg["sections"]:
		var c: int = order[mini(i, order.size() - 1)]
		i += 1
		var x: float = cols[c]
		var y: float = ys[c]
		_canvas.draw_string(font, Vector2(x, y), String(sec["title"]), HORIZONTAL_ALIGNMENT_LEFT, col_w, int(16 * s), Color(0.95, 0.75, 0.4))
		y += 8 * s
		for row in sec["rows"]:
			var ktxt := String(row["keys"]) if row.has("keys") else " , ".join(Array(row["actions"]).map(func(a): return keys_for(String(a))))
			var kw := minf(col_w * 0.42, maxf(70.0 * s, font.get_string_size(ktxt, HORIZONTAL_ALIGNMENT_LEFT, -1, int(13 * s)).x + 14 * s))
			var kr := Rect2(x, y + 4 * s, kw, 22 * s)
			_canvas.draw_rect(kr, Color(0.25, 0.17, 0.1, 0.95))
			_canvas.draw_rect(kr, Color(0.8, 0.6, 0.3, 0.9), false, 1.5)
			_canvas.draw_string(font, kr.position + Vector2(0, 16 * s), ktxt, HORIZONTAL_ALIGNMENT_CENTER, kw, int(13 * s), Color(1, 0.95, 0.8))
			_canvas.draw_string(font, Vector2(x + kw + 10 * s, y + 20 * s), String(row["text"]), HORIZONTAL_ALIGNMENT_LEFT, col_w - kw - 10 * s, int(13 * s), Color(1, 1, 1, 0.92))
			y += 28 * s
		ys[c] = y + 14 * s

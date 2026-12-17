class_name TouchControls
extends CanvasLayer
## On-screen controls. Becomes active the first time a touch event is seen (so the
## same build works on phones, tablets and desktop). It only produces the same
## abstract signals as the keyboard: move axis, jump, aim point + "use" finger.
## Fully stubbed-simple for step 1: arrows, jump, inventory button, tap hotbar,
## touch-and-hold anywhere else to mine / place at that spot.

var hud: Hud
var active := false
var force_active := false
var move := 0.0
var jump := false
var aim_finger := -1
var aim_screen := Vector2.ZERO
var last_aim_screen := Vector2.ZERO
var ui_scale := 1.0
var _fingers: Dictionary = {}  # index -> "left" / "right" / "jump" / "aim" / "ui"
var _c: Control


func setup(p_hud: Hud, force: bool) -> void:
	hud = p_hud
	layer = 25
	force_active = force
	active = force
	_c = Control.new()
	_c.set_anchors_preset(Control.PRESET_FULL_RECT)
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c.draw.connect(_draw_buttons)
	add_child(_c)
	last_aim_screen = Vector2(640, 300)


func _vp() -> Vector2:
	return get_viewport().get_visible_rect().size


func button_rect(name: String) -> Rect2:
	var vs := _vp()
	var s := 96.0 * ui_scale
	match name:
		"left":
			return Rect2(28 * ui_scale, vs.y - s - 28 * ui_scale, s, s)
		"right":
			return Rect2(28 * ui_scale + s + 18 * ui_scale, vs.y - s - 28 * ui_scale, s, s)
		"jump":
			return Rect2(vs.x - s * 1.25 - 28 * ui_scale, vs.y - s * 1.25 - 28 * ui_scale, s * 1.25, s * 1.25)
		"inv":
			return Rect2(vs.x - 72 * ui_scale - 12, 12, 72 * ui_scale, 56 * ui_scale)
	return Rect2()


func _classify(pos: Vector2) -> String:
	for n in ["left", "right", "jump", "inv"]:
		if button_rect(n).grow(14).has_point(pos):
			return n
	if hud != null and hud.is_over_ui(pos):
		return "ui"
	return "aim"


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		if not active:
			active = true
			ui_scale = 1.2
			hud.ui_scale = 1.2
			hud.touch_mode = true
	if not active:
		return
	if event is InputEventScreenTouch:
		var e := event as InputEventScreenTouch
		if e.pressed:
			var role := _classify(e.position)
			_fingers[e.index] = role
			match role:
				"inv":
					hud.toggle_inventory()
				"ui":
					hud.ui_press(e.position, MOUSE_BUTTON_LEFT)
				"aim":
					aim_finger = e.index
					aim_screen = e.position
					last_aim_screen = e.position
			get_viewport().set_input_as_handled()
		else:
			var role: String = _fingers.get(e.index, "")
			_fingers.erase(e.index)
			if role == "aim" and aim_finger == e.index:
				aim_finger = -1
			elif role == "ui":
				hud.ui_release(e.position, MOUSE_BUTTON_LEFT)
			get_viewport().set_input_as_handled()
		_refresh()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		var role: String = _fingers.get(d.index, "")
		if role == "aim":
			aim_screen = d.position
			last_aim_screen = d.position
		elif role == "ui":
			hud.pointer_moved(d.position)
		elif role == "left" or role == "right" or role == "jump":
			# Sliding a finger between arrows switches direction.
			var r2 := _classify(d.position)
			if r2 in ["left", "right", "jump"]:
				_fingers[d.index] = r2
		get_viewport().set_input_as_handled()
		_refresh()


func _refresh() -> void:
	var l := false
	var r := false
	var j := false
	for k in _fingers:
		match _fingers[k]:
			"left": l = true
			"right": r = true
			"jump": j = true
	move = (1.0 if r else 0.0) - (1.0 if l else 0.0)
	jump = j


func _process(_delta: float) -> void:
	visible = active
	if active:
		_c.queue_redraw()


func _draw_buttons() -> void:
	if not active:
		return
	var font := ThemeDB.fallback_font
	for n in ["left", "right", "jump", "inv"]:
		var r := button_rect(n)
		var down := false
		for k in _fingers:
			if _fingers[k] == n:
				down = true
		_c.draw_rect(r, Color(1, 1, 1, 0.28 if down else 0.14))
		_c.draw_rect(r, Color(1, 1, 1, 0.5), false, 2.0)
		var label: String = {"left": "<", "right": ">", "jump": "JUMP", "inv": "BAG"}[n]
		_c.draw_string(font, r.position + Vector2(0, r.size.y * 0.62), label, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, int(26 * ui_scale), Color(1, 1, 1, 0.8))

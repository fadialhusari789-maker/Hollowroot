class_name InputCollector
extends RefCounted
## Turns raw devices (keyboard, mouse, touch, later gamepad) into the device-
## independent input dictionary that Simulation.submit_input() understands.
## This is the ONLY place that touches Input / devices for gameplay.

var touch: TouchControls
var hud: Hud
## Buttons whose press began over UI must not act on the world until released.
var _ui_press := {}
var mouse_screen := Vector2(-1, -1)


func on_event(event: InputEvent, viewport: Viewport) -> bool:
	## Returns true if the event was a click on UI (consumed).
	if event is InputEventMouse:
		mouse_screen = (event as InputEventMouse).position
		if hud != null and _ui_press.has(MOUSE_BUTTON_LEFT):
			hud.pointer_moved(mouse_screen)
	if event is InputEventMouseButton and hud != null:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			if hud.is_over_ui(mb.position):
				_ui_press[mb.button_index] = true
				if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
					hud.ui_press(mb.position, mb.button_index)
				return true
		elif _ui_press.has(mb.button_index):
			_ui_press.erase(mb.button_index)
			if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
				hud.ui_release(mb.position, mb.button_index)
			return true
	return false


func poll(viewport: Viewport) -> Dictionary:
	var move := Input.get_axis("move_left", "move_right")
	var jump := Input.is_action_pressed("jump")
	var down := Input.is_action_pressed("move_down")
	var primary := Input.is_action_pressed("primary") and not _ui_press.has(MOUSE_BUTTON_LEFT)
	var secondary := Input.is_action_pressed("secondary") and not _ui_press.has(MOUSE_BUTTON_RIGHT)
	if mouse_screen.x < 0.0:
		mouse_screen = viewport.get_mouse_position()
	var aim := viewport.get_canvas_transform().affine_inverse() * mouse_screen
	if touch != null and touch.active:
		move = clampf(move + touch.move, -1.0, 1.0)
		jump = jump or touch.jump
		if touch.aim_finger >= 0:
			primary = true
			aim = viewport.get_canvas_transform().affine_inverse() * touch.aim_screen
		elif not (Input.is_action_pressed("primary") or Input.is_action_pressed("secondary")):
			aim = viewport.get_canvas_transform().affine_inverse() * touch.last_aim_screen
	return {"move": move, "jump": jump, "primary": primary, "secondary": secondary, "aim": aim, "down": down, "sprint": Input.is_action_pressed("sprint")}

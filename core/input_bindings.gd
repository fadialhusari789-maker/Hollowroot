class_name InputBindings
extends RefCounted
## Data-driven, rebindable input. Defaults come from data/input_defaults.json,
## player overrides from user://bindings.json. Game code only ever asks for
## ACTIONS ("jump", "primary"), never raw keys, so rebinding and touch/gamepad
## are just extra event sources for the same actions.
##
## Event string format: "key:A", "key:Space", "mouse:1", "pad:0" (joypad button).

const USER_PATH := "user://bindings.json"


static func apply() -> void:
	var defaults := _read("res://data/input_defaults.json")
	var user := _read(USER_PATH)
	for action in defaults:
		set_action(action, user.get(action, defaults[action]))


static func set_action(action: String, specs: Array) -> void:
	if InputMap.has_action(action):
		InputMap.action_erase_events(action)
	else:
		InputMap.add_action(action, 0.5)
	for spec in specs:
		var ev := event_from_spec(String(spec))
		if ev != null:
			InputMap.action_add_event(action, ev)


static func event_from_spec(spec: String) -> InputEvent:
	var parts := spec.split(":", true, 1)
	if parts.size() != 2:
		return null
	match parts[0]:
		"key":
			var code := OS.find_keycode_from_string(parts[1])
			if code == KEY_NONE:
				return null
			var e := InputEventKey.new()
			e.physical_keycode = code
			return e
		"mouse":
			var m := InputEventMouseButton.new()
			m.button_index = int(parts[1])
			return m
		"pad":
			var j := InputEventJoypadButton.new()
			j.button_index = int(parts[1])
			return j
	return null


## Persist a player's rebinding. specs e.g. ["key:J"].
static func rebind(action: String, specs: Array) -> void:
	set_action(action, specs)
	var user := _read(USER_PATH)
	user[action] = specs
	var f := FileAccess.open(USER_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(user, "  "))


static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	var parsed = JSON.parse_string(f.get_as_text())
	return parsed if parsed is Dictionary else {}

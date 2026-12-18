class_name Settings
extends RefCounted
## User settings saved to user://settings.json (zoom, volumes). Presentation only.

const PATH := "user://settings.json"
const ZOOM_STEPS := [0.5, 1.0, 1.5, 2.0, 3.0]
const DEFAULTS := {"zoom_ver": 2, "zoom": 1.5, "master_volume": 1.0, "music_volume": 1.0, "sfx_volume": 1.0, "fullscreen": false}


static func load_all() -> Dictionary:
	var d: Dictionary = DEFAULTS.duplicate()
	if FileAccess.file_exists(PATH):
		var f := FileAccess.open(PATH, FileAccess.READ)
		var parsed = JSON.parse_string(f.get_as_text())
		if parsed is Dictionary:
			d.merge(parsed, true)
			# Step 6b: the default view moved from 1.0x to 1.5x; reset an old saved zoom once.
			if int(parsed.get("zoom_ver", 1)) < 2:
				d["zoom"] = DEFAULTS["zoom"]
				d["zoom_ver"] = 2
	return d


static func save_all(d: Dictionary) -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(d, "  "))


static func next_volume(v: float) -> float:
	for x in [1.0, 0.7, 0.4, 0.0]:
		if v > x + 0.05:
			return x
	return 1.0


static func next_zoom(cur: float, dir: int) -> float:
	var best := 0
	for i in ZOOM_STEPS.size():
		if absf(float(ZOOM_STEPS[i]) - cur) < absf(float(ZOOM_STEPS[best]) - cur):
			best = i
	return float(ZOOM_STEPS[clampi(best + dir, 0, ZOOM_STEPS.size() - 1)])

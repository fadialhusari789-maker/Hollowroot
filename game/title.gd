extends Control
## Title and loading screen: sunset parallax forest, the Hollowroot logo, a loading bar
## with tips while content is prepared, then the main menu (Continue / New World /
## Settings / Quit). Text lives in data/title.json, colours match the in-game UI skin.

enum Phase { LOADING, MENU, SETTINGS }

var phase := Phase.LOADING
var cfg: Dictionary = {}
var settings: Dictionary = {}
var audio: AudioManager
var _t := 0.0
var _load_steps: Array = []
var _load_i := 0
var _progress := 0.0
var _tip_i := 0
var _tip_t := 0.0
var _has_save := false
var _confirm_new := false
var _buttons: Array = []  # [{id, label, rect}]
var _sel := 0
var _leaves: Array = []
var _fade := 0.0
var _starting := ""


func _ready() -> void:
	var f := FileAccess.open("res://data/title.json", FileAccess.READ)
	if f != null:
		cfg = JSON.parse_string(f.get_as_text())
	settings = Settings.load_all()
	_has_save = FileAccess.file_exists(SaveGame.PATH)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	DisplayServer.window_set_title("Hollowroot")
	audio = AudioManager.new()
	add_child(audio)
	audio.title_mode()
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for i in 26:
		_leaves.append({"x": rng.randf(), "y": rng.randf(), "v": rng.randf_range(0.02, 0.06), "p": rng.randf() * TAU, "s": rng.randi_range(2, 4)})
	_tip_i = int(Time.get_ticks_msec()) % maxi(1, cfg.get("tips", [""]).size())
	_load_steps = [
		func() -> void: Registry.ensure_loaded(),
		func() -> void: TileAtlas.texture(),
		func() -> void: _warm("res://art/creatures"),
		func() -> void: _warm("res://art/items"),
		func() -> void: _warm("res://art/bg"),
		func() -> void: _warm("res://art/ui"),
		func() -> void: _warm("res://art/objects"),
		func() -> void: _warm("res://art/boss"),
		func() -> void: _warm("res://art/player"),
		func() -> void: ResourceLoader.load_threaded_request("res://game/main.tscn"),
	]


func _warm(dir: String) -> void:
	for fn in DirAccess.get_files_at(dir):
		if fn.ends_with(".png") or fn.ends_with(".png.import"):
			Sprites.tex("%s/%s" % [dir, fn.trim_suffix(".import")])


func _process(delta: float) -> void:
	_t += delta
	_tip_t += delta
	if _tip_t > 3.2:
		_tip_t = 0.0
		_tip_i = (_tip_i + 1) % maxi(1, cfg.get("tips", [""]).size())
	if phase == Phase.LOADING:
		if _load_i < _load_steps.size():
			_load_steps[_load_i].call()
			_load_i += 1
		var target := float(_load_i) / float(_load_steps.size())
		_progress = lerpf(_progress, target, 1.0 - exp(-delta * 6.0))
		if _load_i >= _load_steps.size() and _t >= float(cfg.get("min_loading_seconds", 2.0)) and _progress > 0.985:
			phase = Phase.MENU
			_layout_menu()
	if _starting != "":
		_fade = minf(1.0, _fade + delta * 2.5)
		if _fade >= 1.0:
			Launch.new_world = _starting == "new"
			get_tree().change_scene_to_file("res://game/main.tscn")
			_starting = ""
	queue_redraw()


func _s() -> float:
	return clampf(size.y / 720.0, 0.6, 2.0)


func _layout_menu() -> void:
	var s := _s()
	_buttons = []
	var labels: Array = []
	if _has_save:
		labels.append(["continue", "Continue"])
	labels.append(["new", "New World" if not _confirm_new else "Erase save and start new?"])
	labels.append(["settings", "Settings"])
	labels.append(["quit", "Quit"])
	var w := 300.0 * s
	var h := 46.0 * s
	var y := size.y * 0.52
	for i in labels.size():
		_buttons.append({"id": labels[i][0], "label": labels[i][1], "rect": Rect2((size.x - w) * 0.5, y + i * (h + 10.0 * s), w, h)})


func _settings_rows() -> Array:
	var s := _s()
	var rows: Array = []
	var w := 420.0 * s
	var h := 42.0 * s
	var y := size.y * 0.56
	var ids := [["zoom", "View size"], ["master", "Master volume"], ["music", "Music volume"], ["sfx", "Sound volume"], ["fullscreen", "Fullscreen"], ["back", "Back"]]
	for i in ids.size():
		rows.append({"id": ids[i][0], "label": ids[i][1], "rect": Rect2((size.x - w) * 0.5, y + i * (h + 8.0 * s), w, h)})
	return rows


func _setting_text(id: String, base: String) -> String:
	match id:
		"zoom":
			var z := float(settings["zoom"])
			return "%s: %sx  (%d x %d blocks)" % [base, ("%.1f" % z).trim_suffix(".0"), int(1280.0 / (16.0 * z)), int(720.0 / (16.0 * z))]
		"master":
			return "%s: %d%%" % [base, int(float(settings["master_volume"]) * 100.0)]
		"music":
			return "%s: %d%%" % [base, int(float(settings["music_volume"]) * 100.0)]
		"sfx":
			return "%s: %d%%" % [base, int(float(settings["sfx_volume"]) * 100.0)]
		"fullscreen":
			return "%s: %s" % [base, "On" if bool(settings["fullscreen"]) else "Off"]
	return base


func _gui_input(event: InputEvent) -> void:
	if phase == Phase.LOADING or _starting != "":
		return
	var rows: Array = _buttons if phase == Phase.MENU else _settings_rows()
	if event is InputEventMouseMotion:
		for i in rows.size():
			if (rows[i]["rect"] as Rect2).has_point(event.position):
				_sel = i
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for i in rows.size():
			if (rows[i]["rect"] as Rect2).has_point(event.position):
				_sel = i
				_activate(rows[i]["id"])
				return
	elif event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_UP, KEY_W:
				_sel = (_sel - 1 + rows.size()) % rows.size()
			KEY_DOWN, KEY_S:
				_sel = (_sel + 1) % rows.size()
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				_activate(rows[_sel]["id"])
			KEY_ESCAPE:
				if phase == Phase.SETTINGS:
					_activate("back")


func _activate(id: String) -> void:
	audio.play("ui_click")
	match id:
		"continue":
			_starting = "continue"
		"new":
			if _has_save and not _confirm_new:
				_confirm_new = true
				_layout_menu()
			else:
				_starting = "new"
		"settings":
			phase = Phase.SETTINGS
			_sel = 0
		"quit":
			get_tree().quit()
		"back":
			phase = Phase.MENU
			_sel = 0
			Settings.save_all(settings)
			_layout_menu()
		"zoom":
			var steps: Array = Settings.ZOOM_STEPS
			var i := 0
			for k in steps.size():
				if absf(float(steps[k]) - float(settings["zoom"])) < 0.01:
					i = k
			settings["zoom"] = steps[(i + 1) % steps.size()]
			Settings.save_all(settings)
		"master":
			settings["master_volume"] = Settings.next_volume(float(settings["master_volume"]))
			audio.master = float(settings["master_volume"])
			audio.apply_volumes()
			Settings.save_all(settings)
		"music":
			settings["music_volume"] = Settings.next_volume(float(settings["music_volume"]))
			audio.music_vol = float(settings["music_volume"])
			audio.apply_volumes()
			Settings.save_all(settings)
		"sfx":
			settings["sfx_volume"] = Settings.next_volume(float(settings["sfx_volume"]))
			audio.sfx_vol = float(settings["sfx_volume"])
			audio.apply_volumes()
			Settings.save_all(settings)
		"fullscreen":
			settings["fullscreen"] = not bool(settings["fullscreen"])
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if settings["fullscreen"] else DisplayServer.WINDOW_MODE_WINDOWED)
			Settings.save_all(settings)


# ------------------------------------------------------------------ drawing

func _draw() -> void:
	var vs := size
	var s := _s()
	# Sunset sky.
	var top := Color("#2a2358")
	var mid := Color("#c4587a")
	var bot := Color("#ffb066")
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(vs.x, 0), Vector2(vs.x, vs.y * 0.55), Vector2(0, vs.y * 0.55)]), PackedColorArray([top, top, mid, mid]))
	draw_polygon(PackedVector2Array([Vector2(0, vs.y * 0.55), Vector2(vs.x, vs.y * 0.55), Vector2(vs.x, vs.y), Vector2(0, vs.y)]), PackedColorArray([mid, mid, bot, bot]))
	var sun := Sprites.tex("res://art/sky/sun.png")
	if sun != null:
		var sp := Vector2(vs.x * 0.72, vs.y * 0.52)
		draw_circle(sp, 90.0 * s, Color(1, 0.8, 0.5, 0.18))
		draw_circle(sp, 60.0 * s, Color(1, 0.85, 0.55, 0.25))
		draw_texture_rect(sun, Rect2(sp - sun.get_size() * s, sun.get_size() * 2.0 * s), false)
	var clouds := Sprites.tex("res://art/sky/clouds.png")
	if clouds != null:
		var cw := clouds.get_width() * 2.0 * s
		var x := -fposmod(_t * 6.0, cw * 1.3)
		while x < vs.x:
			draw_texture_rect(clouds, Rect2(x, vs.y * 0.08, cw, clouds.get_height() * 2.0 * s), false, Color(1, 0.9, 0.9, 0.9))
			x += cw * 1.3
	# Parallax forest: layers drift slowly from left to right, bottom anchored.
	var layers := [["surface_far", 3.0], ["surface_mid", 8.0], ["surface_trees_back", 16.0], ["surface_trees_front", 30.0]]
	for l in layers:
		var t := Sprites.tex("res://art/bg/%s.png" % l[0])
		if t == null:
			continue
		var k := maxf(1.0, roundf(vs.y / float(t.get_height())))
		var w := float(t.get_width()) * k
		var cx := -fposmod(_t * float(l[1]), w)
		while cx < vs.x:
			draw_texture_rect(t, Rect2(cx, vs.y - t.get_height() * k, w, t.get_height() * k), false, Color(1, 0.88, 0.9))
			cx += w
	# Drifting leaves and fireflies.
	for lf in _leaves:
		var px := fposmod(float(lf["x"]) + _t * float(lf["v"]), 1.0) * vs.x
		var py := fposmod(float(lf["y"]) + _t * float(lf["v"]) * 0.6, 1.0) * vs.y
		var sway := sin(_t * 1.5 + float(lf["p"])) * 14.0
		draw_rect(Rect2(px + sway, py, float(lf["s"]) * s, float(lf["s"]) * s), Color(1, 0.85, 0.45, 0.55 + 0.35 * sin(_t * 3.0 + float(lf["p"]))))
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.18))
	# Logo (floats gently).
	var logo := Sprites.tex("res://art/ui/logo.png")
	if logo != null:
		var ls := minf(2.0 * s, (vs.x - 40.0) / float(logo.get_width()))
		var lsz := logo.get_size() * ls
		var bob := sin(_t * 1.3) * 5.0 * s
		draw_texture_rect(logo, Rect2(Vector2((vs.x - lsz.x) * 0.5, vs.y * 0.05 + bob), lsz), false)
	else:
		draw_string(ThemeDB.fallback_font, Vector2(0, vs.y * 0.2), "HOLLOWROOT", HORIZONTAL_ALIGNMENT_CENTER, vs.x, int(72.0 * s), Color("#f0a030"))
	if phase == Phase.LOADING:
		_draw_loading(vs, s)
	elif phase == Phase.MENU:
		_draw_rows(_buttons, s, false)
	else:
		_draw_rows(_settings_rows(), s, true)
	draw_string(ThemeDB.fallback_font, Vector2(0, vs.y - 12.0 * s), String(cfg.get("credit", "")), HORIZONTAL_ALIGNMENT_CENTER, vs.x, int(11.0 * s), Color(1, 1, 1, 0.55))
	if _fade > 0.0:
		draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, _fade))


func _draw_loading(vs: Vector2, s: float) -> void:
	var bw := 420.0 * s
	var bar := Rect2((vs.x - bw) * 0.5, vs.y * 0.62, bw, 22.0 * s)
	if not UiSkin.panel(self, bar.grow(14.0 * s), true):
		draw_rect(bar.grow(4), Color(0, 0, 0, 0.6))
	draw_rect(bar, Color("#1b120c"))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(_progress, 0.0, 1.0), bar.size.y)), Color("#7dbb3a"))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(_progress, 0.0, 1.0), bar.size.y * 0.4)), Color(1, 1, 1, 0.22))
	UiSkin.bar_frame(self, bar)
	var dots := ".".repeat(int(_t * 3.0) % 4)
	draw_string_outline(ThemeDB.fallback_font, Vector2(bar.position.x, bar.position.y - 14.0 * s), "Growing roots%s" % dots, HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, int(16.0 * s), 4, Color(0, 0, 0, 0.8))
	draw_string(ThemeDB.fallback_font, Vector2(bar.position.x, bar.position.y - 14.0 * s), "Growing roots%s" % dots, HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, int(16.0 * s), Color(1, 0.93, 0.7))
	var tips: Array = cfg.get("tips", [])
	if not tips.is_empty():
		var tip := "Tip: " + String(tips[_tip_i])
		var tr := Rect2((vs.x - 640.0 * s) * 0.5, bar.end.y + 34.0 * s, 640.0 * s, 20.0 * s)
		draw_string_outline(ThemeDB.fallback_font, tr.position + Vector2(0, 14.0 * s), tip, HORIZONTAL_ALIGNMENT_CENTER, tr.size.x, int(14.0 * s), 4, Color(0, 0, 0, 0.8))
		draw_string(ThemeDB.fallback_font, tr.position + Vector2(0, 14.0 * s), tip, HORIZONTAL_ALIGNMENT_CENTER, tr.size.x, int(14.0 * s), Color(1, 1, 1, 0.92))


func _draw_rows(rows: Array, s: float, settings_page: bool) -> void:
	if settings_page:
		var all := Rect2(rows[0]["rect"].position, Vector2(rows[0]["rect"].size.x, rows[rows.size() - 1]["rect"].end.y - rows[0]["rect"].position.y))
		UiSkin.panel(self, all.grow(26.0 * s))
	for i in rows.size():
		var r: Rect2 = rows[i]["rect"]
		var hot := i == _sel
		if not UiSkin.button(self, r, hot):
			draw_rect(r, Color(0.35, 0.2, 0.1) if hot else Color(0.2, 0.12, 0.08))
			draw_rect(r, Color(1, 0.85, 0.4), false, 2.0)
		if hot:
			draw_rect(r.grow(3.0 * s), Color(1, 0.85, 0.4, 0.9), false, 2.0)
		var label := String(rows[i]["label"])
		if settings_page:
			label = _setting_text(String(rows[i]["id"]), label)
		var y := r.position.y + r.size.y * 0.64 - (2.0 * s if hot else 0.0)
		draw_string_outline(ThemeDB.fallback_font, Vector2(r.position.x, y), label, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, int(20.0 * s), 5, Color(0.1, 0.05, 0.02, 0.9))
		draw_string(ThemeDB.fallback_font, Vector2(r.position.x, y), label, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, int(20.0 * s), Color(1, 0.95, 0.7) if hot else Color(0.95, 0.88, 0.75))

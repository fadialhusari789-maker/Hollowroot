class_name StoryHud
extends CanvasLayer
## Screen-space UI for step 4b: boss health bar, banners, dialogue and cutscene
## boxes, note reader, quest log (J), full map (M) and map markers on the minimap.
## Reads Simulation/Campaign state and story events; sends `command` dictionaries
## (quest_track, map_marker_add/remove). Never changes the simulation directly.

signal command(cmd: Dictionary)

const T := Registry.TILE_SIZE

var sim: Simulation
var pid := 1
var hud: Hud
var ui_scale := 1.0
var _c: Control
var _t := 0.0

var banners: Array = []  # [{text, kind, t, life}]
var queue: Array = []  # dialogue boxes waiting: [{lines, cutscene, i}]
var note: Dictionary = {}  # {title, text} while reading
var log_open := false
var map_open := false
var map_zoom := 2.0
var _log_rows: Array = []  # [[Rect2, quest id]]
var _map_rect := Rect2()
var _map_origin := Vector2.ZERO  # world tile at the map panel's top-left
var _map_img: Image
var _map_tex: ImageTexture
var _map_col := 0
var _typed := 0.0  # characters revealed in the current box


func setup(p_sim: Simulation, p_pid: int, p_hud: Hud) -> void:
	sim = p_sim
	pid = p_pid
	hud = p_hud
	layer = 21
	_c = Control.new()
	_c.set_anchors_preset(Control.PRESET_FULL_RECT)
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c.draw.connect(_draw_ui)
	add_child(_c)
	sim.campaign.story_event.connect(_on_event)


func _on_event(ev: Dictionary) -> void:
	var to := int(ev.get("pid", 0))
	if to != 0 and to != pid:
		return
	match String(ev["t"]):
		"banner":
			banners.append({"text": ev["text"], "kind": ev.get("kind", "info"), "t": 0.0, "life": 4.5 if ev.get("kind", "") == "victory" else 3.0})
		"banner_small":
			banners.append({"text": ev["text"], "kind": "small", "t": 0.0, "life": 1.8})
		"dialogue":
			queue.append({"lines": ev["lines"], "cutscene": false, "i": 0})
		"cutscene":
			queue.append({"lines": ev["lines"], "cutscene": true, "i": 0})
		"note":
			note = {"title": ev["title"], "text": ev["text"]}
		"place_found":
			banners.append({"text": "Discovered: " + String(sim.campaign.story()["places"].get(ev["kind"], {}).get("label", ev["kind"])), "kind": "quest", "t": 0.0, "life": 3.0})


## True while a box or panel wants the keyboard/mouse (gameplay input is held).
func blocking() -> bool:
	return not queue.is_empty() or not note.is_empty() or log_open or map_open


func in_cutscene() -> bool:
	return not queue.is_empty() and queue[0]["cutscene"]


## Next line / close. Returns true if something was showing.
func advance() -> bool:
	if not note.is_empty():
		note = {}
		return true
	if queue.is_empty():
		return false
	var box: Dictionary = queue[0]
	var line: Dictionary = box["lines"][box["i"]]
	if _typed < String(line["text"]).length():
		_typed = 9999.0  # first press finishes the typing
		return true
	box["i"] = int(box["i"]) + 1
	_typed = 0.0
	if int(box["i"]) >= box["lines"].size():
		queue.pop_front()
	return true


func close_all() -> bool:
	var was := blocking()
	if not queue.is_empty() and queue[0]["cutscene"]:
		queue.pop_front()  # Esc skips a cutscene
	elif not queue.is_empty():
		queue.pop_front()
	note = {}
	log_open = false
	map_open = false
	return was


func toggle_log() -> void:
	log_open = not log_open
	map_open = false


func toggle_map() -> void:
	map_open = not map_open
	log_open = false
	if map_open:
		_map_col = 0


## Mouse/keys while a panel is open. Returns true if consumed.
func handle_event(event: InputEvent) -> bool:
	if not blocking():
		return false
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).keycode
		if k == KEY_ESCAPE:
			close_all()
			return true
		if k in [KEY_E, KEY_SPACE, KEY_ENTER, KEY_KP_ENTER] and (not queue.is_empty() or not note.is_empty()):
			advance()
			return true
		if map_open and (k == KEY_EQUAL or k == KEY_KP_ADD):
			map_zoom = minf(map_zoom * 2.0, 8.0)
			return true
		if map_open and (k == KEY_MINUS or k == KEY_KP_SUBTRACT):
			map_zoom = maxf(map_zoom * 0.5, 0.5)
			return true
		return false
	if event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if not queue.is_empty() or not note.is_empty():
			if mb.button_index == MOUSE_BUTTON_LEFT:
				advance()
			return true
		if log_open and mb.button_index == MOUSE_BUTTON_LEFT:
			for row in _log_rows:
				if row[0].has_point(mb.position):
					command.emit({"t": "quest_track", "id": row[1]})
			return true
		if map_open:
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				map_zoom = minf(map_zoom * 2.0, 8.0)
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				map_zoom = maxf(map_zoom * 0.5, 0.5)
			elif _map_rect.has_point(mb.position):
				var wpos := (_map_origin + (mb.position - _map_rect.position) / map_zoom) * T
				var hit := _marker_at(mb.position)
				if mb.button_index == MOUSE_BUTTON_RIGHT and not hit.is_empty() and int(hit["owner"]) == pid:
					command.emit({"t": "map_marker_remove", "id": int(hit["id"])})
				elif mb.button_index == MOUSE_BUTTON_LEFT and hit.is_empty():
					command.emit({"t": "map_marker_add", "pos": wpos})
			return true
		return true
	return false


func _process(delta: float) -> void:
	_t += delta
	ui_scale = hud.ui_scale
	for b in banners:
		b["t"] += delta
	banners = banners.filter(func(b): return b["t"] < b["life"])
	if not queue.is_empty():
		_typed += delta * 55.0
	if map_open:
		_update_map_image()
	_c.queue_redraw()


# ------------------------------------------------------------------ drawing

func _draw_ui() -> void:
	if sim == null or not sim.players.has(pid):
		return
	_draw_minimap_markers()
	_draw_boss_bar()
	_draw_banners()
	if log_open:
		_draw_log()
	if map_open:
		_draw_map()
	if not queue.is_empty():
		_draw_box(queue[0])
	if not note.is_empty():
		_draw_note()


func _txt(pos: Vector2, text: String, align: int, width: float, size: int, col: Color, outline := true) -> void:
	var font := ThemeDB.fallback_font
	if outline:
		_c.draw_string_outline(font, pos, text, align, width, size, 4, Color(0, 0, 0, col.a))
	_c.draw_string(font, pos, text, align, width, size, col)


## Word-wrapped text; returns the height used.
func _wrap(pos: Vector2, text: String, width: float, size: int, col: Color) -> float:
	var font := ThemeDB.fallback_font
	var words := text.split(" ")
	var line := ""
	var y := pos.y
	var lh := size * 1.35
	for w in words:
		var test := w if line == "" else line + " " + w
		if font.get_string_size(test, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width and line != "":
			_c.draw_string(font, Vector2(pos.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
			y += lh
			line = w
		else:
			line = test
	if line != "":
		_c.draw_string(font, Vector2(pos.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
		y += lh
	return y - pos.y


func _draw_boss_bar() -> void:
	var b := sim.campaign.boss
	var c := b.boss()
	if c == null or b.state == "dormant" or b.state == "defeated":
		return
	var vs := _c.size
	var w := minf(560.0 * ui_scale, vs.x * 0.5)
	var r := Rect2((vs.x - w) * 0.5, 34.0 * ui_scale, w, 16.0 * ui_scale)
	var ph: Dictionary = b.phase_def()
	var title := "%s  -  %s" % [c.def()["name"], ph["name"]]
	if b.player_scale > 1:
		title += "   (x%d wardens)" % b.player_scale
	_txt(Vector2(r.position.x, r.position.y - 6.0 * ui_scale), title, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, int(15.0 * ui_scale), Color(1, 0.8, 0.4))
	if not UiSkin.nine(_c, "skin_bar", 4, r.grow(5.0), 1.0):
		_c.draw_rect(r.grow(3), Color(0.05, 0.04, 0.03, 0.92))
	var frac := float(c.hp) / float(maxi(c.hp_max, 1))
	var col := Color("#c0412a") if b.phase < 2 else Color("#ff8a2a")
	_c.draw_rect(r, col.darkened(0.65))
	_c.draw_rect(Rect2(r.position, Vector2(r.size.x * frac, r.size.y)), col)
	_c.draw_rect(Rect2(r.position, Vector2(r.size.x * frac, r.size.y * 0.4)), Color(1, 1, 1, 0.18))
	for p2 in b.g()["phases"]:
		var f := float(p2["from"])
		if f < 1.0:
			var x := r.position.x + r.size.x * f
			_c.draw_line(Vector2(x, r.position.y - 3), Vector2(x, r.end.y + 3), Color(1, 0.9, 0.6), 2.0)
	_txt(Vector2(r.position.x, r.end.y - 3.0 * ui_scale), "%d / %d" % [c.hp, c.hp_max], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, int(11.0 * ui_scale), Color.WHITE)
	if b.exposed_t > 0.0:
		var k := 0.5 + 0.5 * sin(_t * 12.0)
		_txt(Vector2(r.position.x, r.end.y + 16.0 * ui_scale), "HEART EXPOSED  +%d%% damage" % roundi(b.exposed_bonus * 100.0), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, int(13.0 * ui_scale), Color(1, 0.9, 0.3, 0.6 + 0.4 * k))


func _draw_banners() -> void:
	var vs := _c.size
	var y := vs.y * 0.44
	for b in banners:
		var a := clampf(minf(b["t"] / 0.25, (b["life"] - b["t"]) / 0.5), 0.0, 1.0)
		var size := 30
		var col := Color(1, 0.85, 0.45, a)
		match String(b["kind"]):
			"victory":
				size = 44
				col = Color(1, 0.9, 0.35, a)
			"small":
				size = 16
				col = Color(0.8, 1, 0.6, a)
			"quest":
				size = 20
				col = Color(0.75, 1, 0.65, a)
			"good":
				size = 22
				col = Color(1, 0.95, 0.5, a)
			"info":
				size = 22
				col = Color(0.9, 0.9, 1, a)
		_txt(Vector2(0, y), String(b["text"]), HORIZONTAL_ALIGNMENT_CENTER, vs.x, int(size * ui_scale), col)
		y += size * 1.5 * ui_scale


func _draw_box(box: Dictionary) -> void:
	var vs := _c.size
	var line: Dictionary = box["lines"][box["i"]]
	if box["cutscene"]:
		_c.draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.45))
		_c.draw_rect(Rect2(0, 0, vs.x, vs.y * 0.12), Color(0, 0, 0, 0.95))
		_c.draw_rect(Rect2(0, vs.y * 0.88, vs.x, vs.y * 0.12), Color(0, 0, 0, 0.95))
	var w := minf(720.0 * ui_scale, vs.x - 40.0)
	var h := 128.0 * ui_scale
	var r := Rect2((vs.x - w) * 0.5, vs.y * (0.74 if box["cutscene"] else 0.70) - h * 0.5, w, h)
	var name_col := Color(String(line.get("color", "#ffffff")))
	if UiSkin.panel(_c, r.grow(8.0 * ui_scale)):
		pass  # rusty wood-and-iron dialogue box with roots over the corners
	else:
		_c.draw_rect(r, Color(0.06, 0.07, 0.06, 0.94))
		_c.draw_rect(r, name_col.darkened(0.2), false, 2.0)
	var y := r.position.y + 24.0 * ui_scale
	if String(line.get("name", "")) != "":
		_txt(Vector2(r.position.x + 16 * ui_scale, y), String(line["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, int(16.0 * ui_scale), name_col)
		y += 22.0 * ui_scale
	var full := String(line["text"])
	var shown := full.substr(0, mini(full.length(), int(_typed)))
	_wrap(Vector2(r.position.x + 16 * ui_scale, y), shown, r.size.x - 32 * ui_scale, int(15.0 * ui_scale), Color(0.95, 0.94, 0.88) if String(line.get("name", "")) != "" else name_col)
	var more := "E / Space: next" if int(box["i"]) + 1 < box["lines"].size() else "E / Space: close"
	if box["cutscene"]:
		more += "     Esc: skip"
	_txt(Vector2(r.position.x, r.end.y - 8.0 * ui_scale), more + "  ", HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 8.0, int(11.0 * ui_scale), Color(1, 1, 1, 0.55 + 0.25 * sin(_t * 4.0)), false)


func _draw_note() -> void:
	var vs := _c.size
	var w := minf(460.0 * ui_scale, vs.x - 40.0)
	var r := Rect2((vs.x - w) * 0.5, vs.y * 0.22, w, 250.0 * ui_scale)
	_c.draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.35))
	if UiSkin.panel(_c, r.grow(10.0 * ui_scale)):
		_c.draw_rect(r.grow(-6), Color("#f2e8c4"))
		_c.draw_rect(r.grow(-6), Color("#8a6a3a"), false, 2.0)
	else:
		_c.draw_rect(r, Color("#e8dcb0"))
		_c.draw_rect(r.grow(-6), Color("#f2e8c4"))
		_c.draw_rect(r, Color("#8a6a3a"), false, 3.0)
	_c.draw_string(ThemeDB.fallback_font, r.position + Vector2(20, 34) * ui_scale, String(note["title"]), HORIZONTAL_ALIGNMENT_LEFT, -1, int(18.0 * ui_scale), Color("#4a3018"))
	_wrap(r.position + Vector2(20, 66) * ui_scale, String(note["text"]), r.size.x - 40.0 * ui_scale, int(15.0 * ui_scale), Color("#3a2810"))
	_c.draw_string(ThemeDB.fallback_font, Vector2(r.position.x, r.end.y - 10.0), "E / click: close  ", HORIZONTAL_ALIGNMENT_RIGHT, r.size.x, int(11.0 * ui_scale), Color("#7a5a30"))


func _draw_log() -> void:
	var vs := _c.size
	var w := minf(620.0 * ui_scale, vs.x - 40.0)
	var r := Rect2((vs.x - w) * 0.5, vs.y * 0.12, w, vs.y * 0.72)
	if not UiSkin.panel(_c, r.grow(8.0 * ui_scale)):
		_c.draw_rect(r, Color(0.06, 0.07, 0.09, 0.95))
		_c.draw_rect(r, Color(0.7, 0.55, 0.25, 0.9), false, 2.0)
	_txt(r.position + Vector2(18, 30) * ui_scale, "Quest Log", HORIZONTAL_ALIGNMENT_LEFT, -1, int(20.0 * ui_scale), Color(1, 0.85, 0.4))
	_txt(Vector2(r.position.x, r.position.y + 30 * ui_scale), "Click a quest to pin it.  J / Esc: close  ", HORIZONTAL_ALIGNMENT_RIGHT, r.size.x, int(11.0 * ui_scale), Color(1, 1, 1, 0.6), false)
	_log_rows = []
	var y := r.position.y + 50.0 * ui_scale
	var pinned := String(sim.campaign.quests.tracked.get(pid, ""))
	for e in sim.campaign.quests.list_for(pid):
		var row := Rect2(r.position.x + 10 * ui_scale, y, r.size.x - 20 * ui_scale, 50.0 * ui_scale)
		if row.end.y > r.end.y:
			break
		_log_rows.append([row, e["id"]])
		var hover := row.has_point(get_viewport().get_mouse_position())
		_c.draw_rect(row, Color(1, 1, 1, 0.07 if hover else 0.03))
		var box := Rect2(row.position + Vector2(8, 10) * ui_scale, Vector2(16, 16) * ui_scale)
		_c.draw_rect(box, Color(0.8, 0.8, 0.8), false, 2.0)
		if e["done"]:
			_c.draw_line(box.position + Vector2(3, 8) * ui_scale, box.position + Vector2(7, 13) * ui_scale, Color(0.5, 1, 0.5), 3.0)
			_c.draw_line(box.position + Vector2(7, 13) * ui_scale, box.position + Vector2(14, 2) * ui_scale, Color(0.5, 1, 0.5), 3.0)
		var tcol := Color(0.6, 0.6, 0.6) if e["done"] else Color(1, 0.85, 0.35)
		var title: String = e["title"]
		if e["id"] == pinned:
			title += "   [pinned]"
		_txt(row.position + Vector2(34, 22) * ui_scale, title, HORIZONTAL_ALIGNMENT_LEFT, -1, int(15.0 * ui_scale), tcol, false)
		var detail: String = e["text"]
		if int(e["count"]) > 1 and not e["done"]:
			detail += "  (%d/%d)" % [e["n"], e["count"]]
		_txt(row.position + Vector2(34, 40) * ui_scale, detail, HORIZONTAL_ALIGNMENT_LEFT, row.size.x - 40 * ui_scale, int(12.0 * ui_scale), Color(0.85, 0.85, 0.85) if not e["done"] else Color(0.5, 0.5, 0.5), false)
		y += 56.0 * ui_scale


# ---------------------------------------------------------------------- map

func _update_map_image() -> void:
	var w := sim.world
	if _map_img == null:
		_map_img = Image.create(w.width, w.height, false, Image.FORMAT_RGBA8)
		_map_img.fill(Color(0, 0, 0, 1))
		_map_tex = ImageTexture.create_from_image(_map_img)
	var sky := Color("#2d4a78")
	var cave := Color("#14121c")
	var cols := 20
	for i in cols:
		var x := (_map_col + i) % w.width
		var top := w.sky_top(x)
		for cy in w.chunks_high():
			if not w.has_chunk(x >> WorldData.CHUNK_SHIFT, cy):
				continue
			for ly in WorldData.CHUNK_SIZE:
				var y := cy * WorldData.CHUNK_SIZE + ly
				if y >= w.height:
					break
				var id := w.get_tile(x, y)
				var col := hud._tile_color(id) if id != 0 else (sky if y < top else cave)
				_map_img.set_pixel(x, y, col)
	_map_col = (_map_col + cols) % w.width
	_map_tex.update(_map_img)


func _w2s(wpos: Vector2) -> Vector2:
	return _map_rect.position + (wpos / T - _map_origin) * map_zoom


func _draw_map() -> void:
	var vs := _c.size
	_map_rect = Rect2(vs.x * 0.06, vs.y * 0.08, vs.x * 0.88, vs.y * 0.8)
	var r := _map_rect
	if not UiSkin.panel(_c, r.grow(18.0)):
		_c.draw_rect(r.grow(4), Color(0.04, 0.04, 0.06, 0.96))
	var p: PlayerState = sim.players[pid]
	var view_tiles := r.size / map_zoom
	_map_origin = p.center() / T - view_tiles * 0.5
	_map_origin.x = clampf(_map_origin.x, 0.0, maxf(0.0, sim.world.width - view_tiles.x))
	_map_origin.y = clampf(_map_origin.y, -10.0, maxf(0.0, sim.world.height - view_tiles.y))
	if _map_tex != null:
		var src := Rect2(_map_origin, view_tiles)
		_c.draw_texture_rect_region(_map_tex, r, src)
	for id in sim.players:
		var o: PlayerState = sim.players[id]
		var sp := _w2s(o.center())
		if r.has_point(sp):
			_c.draw_circle(sp, 5.0, Color.WHITE if id == pid else Hud.PLAYER_COLORS[(int(id) - 1) % Hud.PLAYER_COLORS.size()])
			_c.draw_circle(sp, 5.0, Color(0, 0, 0), false, 1.5)
	for m in sim.campaign.markers_for(pid):
		_draw_pin(_w2s(m["pos"]), m, r, true)
	_c.draw_rect(r, Color(0.7, 0.7, 0.75, 0.7), false, 2.0)
	_txt(Vector2(r.position.x, r.position.y - 8), "World Map   (left click: place marker, right click: remove yours, wheel / + -: zoom, M / Esc: close)   Only places you have been near are drawn.", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, int(12.0 * ui_scale), Color(1, 1, 1, 0.85))


func _marker_at(screen: Vector2) -> Dictionary:
	for m in sim.campaign.markers_for(pid):
		if m["kind"] == "player" and _w2s(m["pos"]).distance_to(screen) <= 10.0:
			return m
	return {}


## A marker pin; off-panel ones stick to the edge so they still point the way.
func _draw_pin(sp: Vector2, m: Dictionary, r: Rect2, label: bool) -> void:
	var inside := r.has_point(sp)
	var q := Vector2(clampf(sp.x, r.position.x + 6, r.end.x - 6), clampf(sp.y, r.position.y + 6, r.end.y - 6))
	var col := Color(String(m["color"]))
	if m["kind"] == "player":
		_c.draw_colored_polygon(PackedVector2Array([q + Vector2(0, 2), q + Vector2(-5, -7), q + Vector2(5, -7)]), col)
		_c.draw_circle(q + Vector2(0, -9), 4.5, col)
		_c.draw_circle(q + Vector2(0, -9), 2.0, Color(0.1, 0.1, 0.1))
	else:
		var k := 0.8 + 0.2 * sin(_t * 4.0)
		_c.draw_colored_polygon(PackedVector2Array([q + Vector2(0, -7) * k, q + Vector2(7, 0) * k, q + Vector2(0, 7) * k, q + Vector2(-7, 0) * k]), col)
		_c.draw_polyline(PackedVector2Array([q + Vector2(0, -7) * k, q + Vector2(7, 0) * k, q + Vector2(0, 7) * k, q + Vector2(-7, 0) * k, q + Vector2(0, -7) * k]), Color(0, 0, 0, 0.8), 1.5)
	if label and inside:
		_txt(q + Vector2(-60, -14), String(m["label"]), HORIZONTAL_ALIGNMENT_CENTER, 120, int(11.0 * ui_scale), col.lightened(0.3))


func _draw_minimap_markers() -> void:
	if hud == null or hud._map_tex == null:
		return
	var p: PlayerState = sim.players[pid]
	var r := hud.minimap_rect()
	var pf := p.center() / float(T)
	var src := Vector2(pf.x - Hud.MAP_VIEW_W * 0.5 - float(hud._shown_origin.x), pf.y - Hud.MAP_VIEW_H * 0.5 - float(hud._shown_origin.y))
	src.x = clampf(src.x, 0.0, float(Hud.MAP_W - Hud.MAP_VIEW_W))
	src.y = clampf(src.y, 0.0, float(Hud.MAP_H - Hud.MAP_VIEW_H))
	var sc := r.size.x / float(Hud.MAP_VIEW_W)
	for m in sim.campaign.markers_for(pid):
		var tp: Vector2 = m["pos"] / float(T) - Vector2(hud._shown_origin) - src
		_draw_pin(r.position + tp * sc, m, r, false)

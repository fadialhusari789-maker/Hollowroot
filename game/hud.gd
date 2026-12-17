class_name Hud
extends CanvasLayer
## Hotbar, inventory panel, debug overlay. Reads simulation state, emits `command`
## dictionaries (never mutates the simulation directly).

signal command(cmd: Dictionary)

var sim: Simulation
var pid := 1
var ui_scale := 1.0
var inventory_open := false
var debug := false
var debug_lines: PackedStringArray = []
var picked := -1
var drag_from := -1
var dragging := false
var drag_pos := Vector2.ZERO
var _press_pos := Vector2.ZERO
var hint_time := 14.0
var touch_mode := false
var paused := false
var _c: Control

const SLOT := 44.0
const GAP := 4.0
const ORIGIN := Vector2(12, 12)
const COLS := 10


func setup(p_sim: Simulation, p_pid: int) -> void:
	sim = p_sim
	pid = p_pid
	layer = 20
	_c = Control.new()
	_c.set_anchors_preset(Control.PRESET_FULL_RECT)
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c.draw.connect(_draw_hud)
	add_child(_c)


func _process(delta: float) -> void:
	hint_time = maxf(0.0, hint_time - delta)
	_c.queue_redraw()


func slot_rect(i: int) -> Rect2:
	var s := SLOT * ui_scale
	var g := GAP * ui_scale
	var col := i % COLS
	var row := i / COLS
	var extra := 14.0 * ui_scale if row > 0 else 0.0
	return Rect2(ORIGIN * ui_scale + Vector2(col * (s + g), row * (s + g) + extra), Vector2(s, s))


func visible_slots() -> int:
	var p: PlayerState = sim.players.get(pid)
	if p == null:
		return 0
	return p.inventory.size() if inventory_open else p.inventory.hotbar_size


func slot_at(pos: Vector2) -> int:
	for i in visible_slots():
		if slot_rect(i).has_point(pos):
			return i
	return -1


func panel_rect() -> Rect2:
	var last := slot_rect(visible_slots() - 1)
	var first := slot_rect(0)
	return Rect2(first.position - Vector2(8, 8) * ui_scale, Vector2(COLS * (SLOT + GAP) + 12, 0) * ui_scale).expand(last.end + Vector2(8, 8) * ui_scale)


func is_over_ui(pos: Vector2) -> bool:
	return panel_rect().has_point(pos)


func toggle_inventory() -> void:
	inventory_open = not inventory_open
	picked = -1


## Pointer press on UI. Left press on an item starts a (potential) drag; the action
## happens on release: moved far = drag and drop, else a click (select / click-click move).
func ui_press(pos: Vector2, button: int) -> void:
	if button == MOUSE_BUTTON_RIGHT:
		handle_click(pos, button)
		return
	_press_pos = pos
	drag_pos = pos
	dragging = false
	drag_from = -1
	var i := slot_at(pos)
	var p: PlayerState = sim.players.get(pid)
	if i >= 0 and p != null and not p.inventory.get_stack(i).is_empty():
		drag_from = i


func pointer_moved(pos: Vector2) -> void:
	drag_pos = pos
	if drag_from >= 0 and not dragging and pos.distance_to(_press_pos) > 8.0 * ui_scale:
		dragging = true
		picked = -1


func ui_release(pos: Vector2, button: int) -> void:
	if button == MOUSE_BUTTON_RIGHT:
		return
	if dragging and drag_from >= 0:
		var j := slot_at(pos)
		if j >= 0 and j != drag_from:
			command.emit({"t": "move_slot", "from": drag_from, "to": j})
		drag_from = -1
		dragging = false
		return
	drag_from = -1
	dragging = false
	handle_click(pos, button)


func handle_click(pos: Vector2, button: int) -> void:
	var i := slot_at(pos)
	if i < 0:
		return
	var p: PlayerState = sim.players.get(pid)
	if button == MOUSE_BUTTON_RIGHT:
		if inventory_open:
			command.emit({"t": "drop_slot", "slot": i, "n": 1})
		return
	if inventory_open:
		if picked < 0:
			if not p.inventory.get_stack(i).is_empty():
				picked = i
		else:
			command.emit({"t": "move_slot", "from": picked, "to": i})
			picked = -1
	if i < p.inventory.hotbar_size and (not inventory_open or picked < 0):
		command.emit({"t": "select_slot", "slot": i})


func _draw_hud() -> void:
	var p: PlayerState = sim.players.get(pid)
	if p == null:
		return
	var font := ThemeDB.fallback_font
	var fs := int(14.0 * ui_scale)
	if inventory_open:
		_c.draw_rect(panel_rect(), Color(0.05, 0.06, 0.09, 0.78))
		_txt( slot_rect(10).position + Vector2(0, -4 * ui_scale), "Inventory  (click a slot, then another to move/merge; right-click drops 1)", HORIZONTAL_ALIGNMENT_LEFT, -1, int(11.0 * ui_scale), Color(1, 1, 1, 0.7))
	for i in visible_slots():
		var r := slot_rect(i)
		var selected := i == p.selected_slot
		var bg := Color(0.08, 0.09, 0.13, 0.82)
		_c.draw_rect(r, bg)
		_c.draw_rect(r, Color(1, 0.85, 0.3) if selected else (Color(0.4, 1, 0.6) if i == picked else Color(1, 1, 1, 0.25)), false, 3.0 if (selected or i == picked) else 1.0)
		var st := p.inventory.get_stack(i)
		if i < p.inventory.hotbar_size:
			_txt( r.position + Vector2(4, 12) * ui_scale, str((i + 1) % 10), HORIZONTAL_ALIGNMENT_LEFT, -1, int(10.0 * ui_scale), Color(1, 1, 1, 0.6))
		if not st.is_empty():
			if dragging and i == drag_from:
				_c.draw_rect(r, Color(0, 0, 0, 0.5))
			else:
				_draw_item(r.grow(-7.0 * ui_scale), st["id"])
			if int(st["n"]) > 1:
				_txt( r.position + Vector2(0, r.size.y - 4 * ui_scale), str(st["n"]), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 4 * ui_scale, fs, Color.WHITE, true)
	var held := p.held_stack()
	if not held.is_empty():
		var name: String = Registry.item_def(held["id"]).get("name", held["id"])
		_txt( slot_rect(0).position + Vector2(0, (SLOT + 22) * ui_scale if not inventory_open else (SLOT * 4 + 62) * ui_scale), name, HORIZONTAL_ALIGNMENT_LEFT, -1, int(13.0 * ui_scale), Color(1, 1, 1, 0.85), true)
	if hint_time > 0.0:
		var a := minf(1.0, hint_time / 3.0)
		var txt := "A/D move   Space jump   Hold LMB mine / place (uses selected item)   1-0 or wheel: select   Tab: inventory (drag items)   +/-: zoom   F4: night"
		if touch_mode:
			txt = "On-screen arrows to move, jump button, touch & hold the world to mine / place, tap hotbar to select"
		var vs := _c.size
		_txt( Vector2(0, vs.y - 18), txt, HORIZONTAL_ALIGNMENT_CENTER, vs.x, int(14.0 * ui_scale), Color(1, 1, 1, a), true)
	if dragging and drag_from >= 0:
		var ds := p.inventory.get_stack(drag_from)
		if not ds.is_empty():
			var sz := (SLOT - 10.0) * ui_scale
			_draw_item(Rect2(drag_pos - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), ds["id"])
	if paused:
		var vs2 := _c.size
		_c.draw_rect(Rect2(Vector2.ZERO, vs2), Color(0, 0, 0, 0.5))
		_txt( Vector2(0, vs2.y * 0.5), "PAUSED  -  press Esc to resume", HORIZONTAL_ALIGNMENT_CENTER, vs2.x, 28, Color.WHITE)
	if debug:
		var y := _c.size.y - 12.0 - debug_lines.size() * 16.0
		for line in debug_lines:
			_txt( Vector2(12, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.7, 1, 0.7), true)
			y += 16.0


func _draw_item(r: Rect2, id: String) -> void:
	var def := Registry.item_def(id)
	if def.has("places"):
		var tid := Registry.tile_id(def["places"])
		_c.draw_texture_rect_region(TileAtlas.texture(), r, TileAtlas.region(tid, 0))
	elif def.has("tool"):
		var col := Color(String(def.get("color", "#fff")))
		var a := r.position + Vector2(r.size.x * 0.15, r.size.y * 0.88)
		var b := r.position + Vector2(r.size.x * 0.78, r.size.y * 0.22)
		_c.draw_line(a, b, Color("#7a5230"), 3.0 * ui_scale)
		var perp := Vector2(0.7, 0.7) * r.size.x * 0.3
		_c.draw_line(b - perp, b + perp, col, 5.0 * ui_scale)
	else:
		_c.draw_rect(r.grow(-4), Color(String(def.get("color", "#ffffff"))))


func _txt(pos: Vector2, text: String, align: int, width: float, size: int, col: Color, outline: bool = false) -> void:
	var font := ThemeDB.fallback_font
	if outline:
		_c.draw_string_outline(font, pos, text, align, width, size, 4, Color(0, 0, 0, col.a))
	_c.draw_string(font, pos, text, align, width, size, col)

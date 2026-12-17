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
var hint_time := 22.0
var hint_always := false  # setting: keep the controls hint on screen
var touch_mode := false
var paused := false
var confirm_new := false
var audio: AudioManager  # set by main (optional)
const PAUSE_BUTTONS := ["resume", "zoom", "controls", "hints", "master", "music", "sound", "admin", "title", "new_world"]
var pause_labels := {}  # button id -> label text (set by main: zoom, volumes)
var _c: Control
var screens: Screens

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
	sim.notice.connect(_on_notice)
	screens = Screens.new()
	screens.setup(self, sim, pid)
	_update_minimap(true)


func _process(delta: float) -> void:
	hint_time = maxf(0.0, hint_time - delta)
	hurt_flash = maxf(0.0, hurt_flash - delta)
	screens.update(delta)
	for n in notices:
		n["t"] += delta
	notices = notices.filter(func(n): return n["t"] < 3.2)
	if _map_col >= 0:
		_update_minimap()
	else:
		_map_timer -= delta
		if _map_timer <= 0.0:
			_map_timer = 0.3
			_update_minimap()
	_c.queue_redraw()


func _vs() -> Vector2:
	return get_viewport().get_visible_rect().size


## Hotbar is bottom-centre; with the inventory open the extra rows stack above it.
func slot_rect(i: int) -> Rect2:
	var s := SLOT * ui_scale
	var g := GAP * ui_scale
	var col := i % COLS
	var row := i / COLS
	var vs := _vs()
	var total_w := COLS * (s + g) - g
	var x0 := (vs.x - total_w) * 0.5
	var y0 := vs.y - 34.0 * ui_scale - s
	var y := y0 if row == 0 else y0 - row * (s + g) - 14.0 * ui_scale
	return Rect2(Vector2(x0 + col * (s + g), y), Vector2(s, s))


func visible_slots() -> int:
	var p: PlayerState = sim.players.get(pid)
	if p == null:
		return 0
	return p.inventory.main_size if inventory_open else p.inventory.hotbar_size


func slot_at(pos: Vector2) -> int:
	for i in visible_slots():
		if slot_rect(i).has_point(pos):
			return i
	return -1


func panel_rect() -> Rect2:
	var r := slot_rect(0)
	for i in visible_slots():
		r = r.merge(slot_rect(i))
	return r.grow(8.0 * ui_scale)


func is_over_ui(pos: Vector2) -> bool:
	return panel_rect().has_point(pos) or screens.is_over(pos)


func toggle_inventory() -> void:
	inventory_open = not inventory_open
	picked = -1
	screens.picked = {}
	var p: PlayerState = sim.players.get(pid)
	if not inventory_open and p != null and p.open_chest != Vector2i(-1, -1):
		command.emit({"t": "chest_close"})


## Pointer press on UI. Left press on an item starts a (potential) drag; the action
## happens on release: moved far = drag and drop, else a click (select / click-click move).
func ui_press(pos: Vector2, button: int) -> void:
	if screens.press(pos, button):
		return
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
	screens.moved(pos)
	drag_pos = pos
	if drag_from >= 0 and not dragging and pos.distance_to(_press_pos) > 8.0 * ui_scale:
		dragging = true
		picked = -1


func ui_release(pos: Vector2, button: int) -> void:
	if screens.release(pos, button):
		return
	if button == MOUSE_BUTTON_RIGHT:
		return
	if dragging and drag_from >= 0:
		var tref := screens.ref_at(pos)
		if not tref.is_empty():
			screens.drop({"w": "inv", "i": drag_from}, tref)
			drag_from = -1
			dragging = false
			return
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
			var rs := p.inventory.get_stack(i)
			if not rs.is_empty() and i < p.inventory.main_size and Content.slot_for_item(rs["id"], p.equip) != "":
				command.emit({"t": "equip", "slot": i})
			else:
				command.emit({"t": "drop_slot", "slot": i, "n": 1})
		return
	if inventory_open and not screens.picked.is_empty():
		screens.drop(screens.picked, {"w": "inv", "i": i})
		screens.picked = {}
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


const PLAYER_COLORS := [Color("#3a7bd5"), Color("#d5503a"), Color("#3ad56b"), Color("#b23ad5")]
const MAP_VIEW_W := 128  # tiles shown in the minimap window
const MAP_VIEW_H := 72
const MAP_W := 176  # image is larger than the window so it can scroll smoothly between refreshes
const MAP_H := 104

var notices: Array = []  # {text, kind, t}
var hurt_flash := 0.0
var _map_img: Image
var _map_tex: ImageTexture
var _map_timer := 0.0
var _map_col_cache: Dictionary = {}


func _on_notice(npid: int, text: String, kind: String) -> void:
	if npid != pid:
		return
	notices.append({"text": text, "kind": kind, "t": 0.0})
	if notices.size() > 4:
		notices.pop_front()


func flash_hurt() -> void:
	hurt_flash = 0.45


func _draw_hud() -> void:
	var p: PlayerState = sim.players.get(pid)
	if p == null:
		return
	var vs := _c.size
	var fs := int(14.0 * ui_scale)
	_draw_player_bars()
	_draw_minimap_and_tracker()
	if inventory_open:
		if not UiSkin.panel(_c, panel_rect().grow(10.0 * ui_scale)):
			_c.draw_rect(panel_rect(), Color(0.05, 0.06, 0.09, 0.78))
		var top := slot_rect(visible_slots() - 1)
		for i in visible_slots():
			top = top.merge(slot_rect(i))
		_txt(Vector2(top.position.x + 8, top.position.y - 2), "Inventory  (drag items, or click a slot then another; right-click drops 1)", HORIZONTAL_ALIGNMENT_LEFT, -1, int(11.0 * ui_scale), Color(1, 1, 1, 0.7))
	for i in visible_slots():
		var r := slot_rect(i)
		var selected := i == p.selected_slot
		var st := p.inventory.get_stack(i)
		var is_mon: bool = not st.is_empty() and st["id"] == "monster_token"
		var bg := Color(0.08, 0.09, 0.13, 0.82)
		if is_mon and int(st.get("mon", 0)) == p.active_uid:
			bg = Color(0.12, 0.2, 0.13, 0.85)
		var sk := "selected" if selected else ("picked" if i == picked else ("pet" if is_mon and int(st.get("mon", 0)) == p.active_uid else ""))
		if not UiSkin.slot(_c, r, sk):
			_c.draw_rect(r, bg)
			_c.draw_rect(r, Color(1, 0.85, 0.3) if selected else (Color(0.4, 1, 0.6) if i == picked else Color(1, 1, 1, 0.25)), false, 3.0 if (selected or i == picked) else 1.0)
		if i < p.inventory.hotbar_size:
			_txt(r.position + Vector2(4, 12) * ui_scale, str((i + 1) % 10), HORIZONTAL_ALIGNMENT_LEFT, -1, int(10.0 * ui_scale), Color(1, 1, 1, 0.6))
		if not st.is_empty():
			if dragging and i == drag_from:
				_c.draw_rect(r, Color(0, 0, 0, 0.5))
			else:
				_draw_stack(r.grow(-7.0 * ui_scale), st)
			if int(st["n"]) > 1:
				_txt(r.position + Vector2(0, r.size.y - 4 * ui_scale), str(st["n"]), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 4 * ui_scale, fs, Color.WHITE, true)
			if is_mon:
				_draw_monster_hp(r, party_rec(int(st.get("mon", 0))))
	# Name of the selected item / active monster under the hotbar.
	var held := p.held_stack()
	var hb := slot_rect(0)
	var hb_last := slot_rect(p.inventory.hotbar_size - 1)
	var label_y := hb.end.y + 17.0 * ui_scale
	var cx := (hb.position.x + hb_last.end.x) * 0.5
	var label := ""
	if not held.is_empty():
		if held["id"] == "monster_token":
			var rec := party_rec(int(held.get("mon", 0)))
			if not rec.is_empty():
				var mdef := Registry.creature_def_v(rec["kind"], rec.get("variant", ""))
				var out := " (out, Q to recall)" if _is_summoned(p, int(rec["uid"])) else " (click or Q to summon, T to become it)"
				if p.form_cid != 0 and _is_summoned(p, int(rec["uid"])):
					out = " (you are it, T to change back)"
				label = "%s%s: %d/%d%s" % ["* " if rec.get("variant", "") != "" else "", mdef["name"], rec["hp"], rec["hp_max"], out]
		else:
			label = Registry.item_def(held["id"]).get("name", held["id"])
	elif not p.party.is_empty():
		var arec := party_rec(p.active_uid)
		if not arec.is_empty():
			label = "%s: %d/%d" % [Registry.creature_def_v(arec["kind"], arec.get("variant", ""))["name"], arec["hp"], arec["hp_max"]]
	var ab_line := _ability_line(p)
	if ab_line != "":
		_txt(Vector2(cx - 400, hb.position.y - 8.0 * ui_scale), ab_line, HORIZONTAL_ALIGNMENT_CENTER, 800, int(12.0 * ui_scale), Color(0.85, 1, 0.85, 0.95), true)
	if label != "":
		_txt(Vector2(cx - 200, label_y), label, HORIZONTAL_ALIGNMENT_CENTER, 400, int(13.0 * ui_scale), Color(1, 1, 1, 0.9), true)
	# Notices (capture chance, warnings...).
	var ny := vs.y * 0.3
	for n in notices:
		var col := Color(1, 1, 1)
		match n["kind"]:
			"good":
				col = Color(0.6, 1, 0.65)
			"bad":
				col = Color(1, 0.5, 0.45)
			"warn":
				col = Color(1, 0.88, 0.5)
		col.a = clampf(1.0 - (float(n["t"]) - 2.4) / 0.8, 0.0, 1.0)
		_txt(Vector2(0, ny), n["text"], HORIZONTAL_ALIGNMENT_CENTER, vs.x, int(17.0 * ui_scale), col, true)
		ny += 24.0 * ui_scale
	if hint_time > 0.0 or hint_always:
		var a := 1.0 if hint_always else minf(1.0, hint_time / 3.0)
		var txt := "A/D move  Shift sprint  Space jump  1-0/wheel select  LMB use item (mine, swing, cast, throw charm)  RMB place  Q summon/recall  T become the monster  F / G monster ability  E ride  R next monster  Tab inventory  F1 all controls"
		if touch_mode:
			txt = "On-screen arrows to move, jump button, touch & hold the world to use the selected item, tap hotbar to select"
		var names: Array = []
		for i in p.inventory.hotbar_size:
			var hs := p.inventory.get_stack(i)
			if not hs.is_empty() and hs["id"] != "monster_token":
				names.append("%d %s" % [(i + 1) % 10, Registry.item_def(hs["id"]).get("name", hs["id"])])
		var top_y := (hb.position.y if not inventory_open else slot_rect(p.inventory.main_size - 1).position.y) - 28.0 * ui_scale
		_txt(Vector2(0, top_y), txt, HORIZONTAL_ALIGNMENT_CENTER, vs.x, int(12.0 * ui_scale), Color(1, 1, 1, a), true)
		_txt(Vector2(0, top_y - 20.0 * ui_scale), "Hotbar:  " + "   ".join(names), HORIZONTAL_ALIGNMENT_CENTER, vs.x, int(13.0 * ui_scale), Color(1, 0.9, 0.5, a), true)
	screens.draw()
	if dragging and drag_from >= 0:
		var ds := p.inventory.get_stack(drag_from)
		if not ds.is_empty():
			var sz := (SLOT - 10.0) * ui_scale
			_draw_stack(Rect2(drag_pos - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), ds)
	if hurt_flash > 0.0:
		_c.draw_rect(Rect2(Vector2.ZERO, vs), Color(0.9, 0.05, 0.05, hurt_flash * 0.5))
	if p.dead:
		_c.draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.55))
		_txt(Vector2(0, vs.y * 0.42), "You were defeated", HORIZONTAL_ALIGNMENT_CENTER, vs.x, 32, Color(1, 0.45, 0.4), true)
		_txt(Vector2(0, vs.y * 0.42 + 36), "Respawning in %d..." % ceili(maxf(p.respawn_timer, 0.0)), HORIZONTAL_ALIGNMENT_CENTER, vs.x, 20, Color.WHITE, true)
	if paused:
		_c.draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.5))
		var mouse := _c.get_local_mouse_position()
		UiSkin.panel(_c, Rect2(pause_button_rect("resume").position - Vector2(30, 90), Vector2(420, PAUSE_BUTTONS.size() * 42.0 + 120.0)))
		_txt(Vector2(0, pause_button_rect("resume").position.y - 40.0), "PAUSED", HORIZONTAL_ALIGNMENT_CENTER, vs.x, 28, Color(1, 0.9, 0.55), true)
		for b in PAUSE_BUTTONS:
			var br := pause_button_rect(b)
			var btn_text := String(pause_labels.get(b, b))
			var hot: bool = br.has_point(mouse) or (b == "new_world" and confirm_new)
			if not UiSkin.button(_c, br, hot):
				_c.draw_rect(br, Color(0.35, 0.12, 0.12, 0.95) if (b == "new_world" and confirm_new) else Color(0.15, 0.2, 0.3, 0.95))
				_c.draw_rect(br, Color(1, 1, 1, 0.6), false, 2.0)
			if b == "new_world":
				btn_text = "New World (erases this save)" if not confirm_new else "Click again to erase and start over"
			elif b == "resume":
				btn_text = "Resume (Esc)"
			_txt(br.position + Vector2(0, br.size.y * 0.65), btn_text, HORIZONTAL_ALIGNMENT_CENTER, br.size.x, 16, Color(1, 0.95, 0.85), true)
	if debug:
		var y := vs.y - 12.0 - debug_lines.size() * 16.0
		for line in debug_lines:
			_txt(Vector2(12, y - 60), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.7, 1, 0.7), true)
			y += 16.0


func pause_button_rect(which: String) -> Rect2:
	var vs := _vs()
	var w := 360.0
	var y := vs.y * 0.5 - PAUSE_BUTTONS.size() * 21.0 + PAUSE_BUTTONS.find(which) * 42.0 + 24.0
	return Rect2((vs.x - w) * 0.5, y, w, 36.0)


func pause_button_at(pos: Vector2) -> String:
	for b in PAUSE_BUTTONS:
		if pause_button_rect(b).has_point(pos):
			return b
	return ""


## "F Fire Breath ready   G Charge 3.2s" for the monster that is out (or that you are).
func _ability_line(p: PlayerState) -> String:
	var c: CreatureState = sim.creatures.get(p.summoned_id)
	if c == null or c.owner_pid != p.id:
		return ""
	var parts: Array = []
	var keys := {"primary": "F", "secondary": "G"}
	for slot in ["primary", "secondary"]:
		var ab: Dictionary = c.def().get("abilities", {}).get(slot, {})
		if ab.is_empty():
			continue
		var cd := float(c.cd.get(slot, 0.0))
		var nm := String(ab.get("name", slot))
		var state := "ready" if cd <= 0.05 else "%.1fs" % cd
		if ab.get("type", "") == "mount":
			nm = "Ride" if p.mount_cid == 0 else "Dismount"
			state = "(E)"
			if c.possessed:
				nm = "You are the mount"
				state = ""
		if ab.get("type", "") == "climb":
			state = "ON" if p.climb_on else "off"
			if c.possessed:
				nm = "Climb walls: push into a wall, hold up"
				state = ""
		parts.append("%s %s %s" % [keys[slot], nm, state])
	var pas: Dictionary = c.def().get("abilities", {}).get("passive", {})
	if not pas.is_empty():
		parts.append("(passive: %s)" % pas.get("name", ""))
	return "   ".join(parts)


func party_rec(uid: int) -> Dictionary:
	var p: PlayerState = sim.players.get(pid)
	if p == null:
		return {}
	return sim.combat.party_record(p, uid)


func _is_summoned(p: PlayerState, uid: int) -> bool:
	var c: CreatureState = sim.creatures.get(p.summoned_id)
	return c != null and c.party_uid == uid


func _draw_monster_hp(r: Rect2, rec: Dictionary) -> void:
	if rec.is_empty():
		return
	var bar := Rect2(r.position + Vector2(4, r.size.y - 9) * ui_scale, Vector2(r.size.x - 8 * ui_scale, 5 * ui_scale))
	_c.draw_rect(bar.grow(1), Color(0, 0, 0, 0.85))
	var frac := Combat.hp_frac(rec["hp"], rec["hp_max"])
	_c.draw_rect(Rect2(bar.position, Vector2(bar.size.x * frac, bar.size.y)), Color(0.9, 0.2, 0.2))
	if int(rec["hp"]) <= 0:
		_c.draw_rect(r, Color(0, 0, 0, 0.55))
		_txt(r.position + Vector2(0, r.size.y * 0.5), "KO", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, int(14.0 * ui_scale), Color(1, 0.5, 0.5), true)


func _draw_player_bars() -> void:
	var idx := 0
	for id in sim.players:
		var p: PlayerState = sim.players[id]
		var w := 130.0 * ui_scale
		var x := (12.0 + idx * 146.0) * ui_scale
		var y := 10.0 * ui_scale
		var col: Color = PLAYER_COLORS[(int(id) - 1) % PLAYER_COLORS.size()]
		var tag := Rect2(x, y, 40.0 * ui_scale, 40.0 * ui_scale)
		if UiSkin.slot(_c, tag.grow(3.0 * ui_scale), ""):
			_c.draw_rect(tag, col, false, 2.0)
		else:
			_c.draw_rect(tag, Color(0.1, 0.1, 0.14, 0.9))
			_c.draw_rect(tag, col, false, 2.0)
		_c.draw_rect(Rect2(tag.position + Vector2(4, 4) * ui_scale, Vector2(32, 32) * ui_scale), col.darkened(0.35))
		var face := Sprites.tex("res://art/ui/g_portrait_player.png")  # step 6d: Gemini explorer head
		if face != null:
			_c.draw_texture_rect(face, Rect2(tag.position + Vector2(4, 4) * ui_scale, Vector2(32, 32) * ui_scale), false)
		else:
			_c.draw_circle(tag.get_center() + Vector2(0, -3) * ui_scale, 8.0 * ui_scale, Color("#f1c27d"))
			_c.draw_rect(Rect2(tag.position + Vector2(8, 26) * ui_scale, Vector2(24, 8) * ui_scale), col)
		_c.draw_rect(Rect2(tag.position + Vector2(-2, -2) * ui_scale, Vector2(18, 14) * ui_scale), col)
		_txt(tag.position + Vector2(1, 10) * ui_scale, "P%d" % id, HORIZONTAL_ALIGNMENT_LEFT, -1, int(10.0 * ui_scale), Color.WHITE, true)
		_txt(tag.position + Vector2(46, 12) * ui_scale, p.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, int(12.0 * ui_scale), Color(1, 1, 1, 0.9), true)
		var form: CreatureState = sim.creatures.get(p.form_cid) if p.form_cid != 0 else null
		if form != null:
			_bar(Rect2(x, y + 44.0 * ui_scale, w, 17.0 * ui_scale), float(form.hp) / float(form.hp_max), Color(0.3, 0.75, 0.3), "%s HP: %d/%d" % [form.def()["name"], form.hp, form.hp_max])
		else:
			_bar(Rect2(x, y + 44.0 * ui_scale, w, 17.0 * ui_scale), float(p.hp) / float(p.hp_max), Color(0.82, 0.14, 0.14), "HP: %d/%d" % [p.hp, p.hp_max])
		_bar(Rect2(x, y + 63.0 * ui_scale, w, 17.0 * ui_scale), p.mp / float(p.mp_max), Color(0.15, 0.45, 0.95), "MP: %d/%d" % [floori(p.mp), p.mp_max])
		_bar_icon("res://art/ui/g_icon_hp.png", Rect2(x, y + 44.0 * ui_scale, w, 17.0 * ui_scale))
		_bar_icon("res://art/ui/g_icon_mp.png", Rect2(x, y + 63.0 * ui_scale, w, 17.0 * ui_scale))
		var ecol := Color(0.95, 0.75, 0.2) if p.form_cid != 0 else Color(0.35, 0.8, 0.45)
		_bar(Rect2(x, y + 82.0 * ui_scale, w, 15.0 * ui_scale), p.energy / maxf(p.energy_max, 1.0), ecol, "Wild Energy: %d  [T]" % floori(p.energy))
		if p.dead:
			_c.draw_rect(Rect2(x, y, w, 98.0 * ui_scale), Color(0, 0, 0, 0.55))
		idx += 1


## Step 6d: small Gemini heart / star at the left end of a bar (skipped when the file is missing).
func _bar_icon(path: String, r: Rect2) -> void:
	var t := Sprites.tex(path)
	if t != null:
		_c.draw_texture_rect(t, Rect2(r.position + Vector2(2, (r.size.y - 14.0 * ui_scale) * 0.5), Vector2(14, 14) * ui_scale), false)


func _bar(r: Rect2, frac: float, col: Color, text: String) -> void:
	if not UiSkin.bar_frame(_c, r.grow(1.0)):
		_c.draw_rect(r.grow(2), Color(0.05, 0.05, 0.08, 0.9))
	_c.draw_rect(r, col.darkened(0.6))
	_c.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(frac, 0.0, 1.0), r.size.y)), col)
	_c.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(frac, 0.0, 1.0), r.size.y * 0.4)), Color(1, 1, 1, 0.18))
	_txt(r.position + Vector2(0, r.size.y - 3.0 * ui_scale), text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, int(11.0 * ui_scale), Color.WHITE, true)


func minimap_rect() -> Rect2:
	var vs := _c.size if _c != null else _vs()
	var w := 192.0 * ui_scale
	var h := 108.0 * ui_scale
	var right := vs.x - 12.0 * ui_scale
	if touch_mode:
		right -= 84.0 * ui_scale
	return Rect2(right - w, 12.0 * ui_scale, w, h)


func _tile_color(id: int) -> Color:
	if _map_col_cache.has(id):
		return _map_col_cache[id]
	var d := Registry.tile_def(id)
	var col := Color("#ff00ff")
	if d.has("ore_color"):
		col = Color(String(d["ore_color"]))
	elif d.get("style", "") == "grass":
		col = Color(String(d.get("top_color", "#4fb43c")))
	elif d.get("style", "") == "torch":
		col = Color("#ffb23a")
	elif d.has("color"):
		col = Color(String(d["color"]))
	_map_col_cache[id] = col
	return col


var _map_col := -1  # -1 = idle; otherwise the next column of the pass in progress
var _pass_origin := Vector2i.ZERO
var _shown_origin := Vector2i.ZERO
const MAP_COLS_PER_FRAME := 12


## Redraws the minimap image a few columns per frame (a full pass in one frame costs
## ~10 ms in GDScript and would cause a visible hitch).
func _update_minimap(full := false) -> void:
	var p: PlayerState = sim.players.get(pid)
	if p == null:
		return
	if _map_img == null:
		_map_img = Image.create(MAP_W, MAP_H, false, Image.FORMAT_RGBA8)
		_map_tex = ImageTexture.create_from_image(_map_img)
	if _map_col < 0:
		_map_col = 0
		_pass_origin = Vector2i(int(p.center().x / Registry.TILE_SIZE) - MAP_W / 2, int(p.center().y / Registry.TILE_SIZE) - MAP_H / 2)
	var w := sim.world
	var sky := Color("#2d4a78")
	var cave := Color("#14121c")
	var last := MAP_W if full else mini(MAP_W, _map_col + MAP_COLS_PER_FRAME)
	for ix in range(_map_col, last):
		var wx := _pass_origin.x + ix
		var top := w.sky_top(wx) if wx >= 0 and wx < w.width else -1
		for iy in MAP_H:
			var wy := _pass_origin.y + iy
			var col := Color(0, 0, 0, 1)
			if wx >= 0 and wx < w.width and wy >= 0 and wy < w.height and w.has_chunk(wx >> WorldData.CHUNK_SHIFT, wy >> WorldData.CHUNK_SHIFT):
				var id := w.get_tile(wx, wy)
				if id != 0:
					col = _tile_color(id)
				else:
					col = sky if wy < top else cave
			elif wy < 0:
				col = sky
			_map_img.set_pixel(ix, iy, col)
	_map_col = last
	if _map_col >= MAP_W:
		_map_col = -1
		_shown_origin = _pass_origin
		_map_tex.update(_map_img)


func _draw_minimap_and_tracker() -> void:
	var p: PlayerState = sim.players.get(pid)
	if p == null:
		return
	var r := minimap_rect()
	if not UiSkin.nine(_c, "skin_panel_small", 12, r.grow(10.0), 1.0):
		_c.draw_rect(r.grow(3), Color(0.05, 0.05, 0.08, 0.92))
	# The image is refreshed in the background a few columns per frame; the window is
	# scrolled by the player's exact (fractional) position every frame, so it moves
	# smoothly no matter how often the pixels are refreshed.
	var pf := p.center() / float(Registry.TILE_SIZE)
	var src := Vector2(pf.x - MAP_VIEW_W * 0.5 - float(_shown_origin.x), pf.y - MAP_VIEW_H * 0.5 - float(_shown_origin.y))
	src.x = clampf(src.x, 0.0, float(MAP_W - MAP_VIEW_W))
	src.y = clampf(src.y, 0.0, float(MAP_H - MAP_VIEW_H))
	if _map_tex != null:
		_c.draw_texture_rect_region(_map_tex, r, Rect2(src, Vector2(MAP_VIEW_W, MAP_VIEW_H)))
	var sc := r.size.x / float(MAP_VIEW_W)
	var dot := func(wpos: Vector2, col: Color, size: float) -> void:
		var tx := wpos.x / Registry.TILE_SIZE - float(_shown_origin.x) - src.x
		var ty := wpos.y / Registry.TILE_SIZE - float(_shown_origin.y) - src.y
		if tx >= 0 and ty >= 0 and tx < MAP_VIEW_W and ty < MAP_VIEW_H:
			_c.draw_rect(Rect2(r.position + Vector2(tx, ty) * sc - Vector2(size, size) * 0.5, Vector2(size, size)), col)
	for id in sim.creatures:
		var c: CreatureState = sim.creatures[id]
		var col := Color(0.4, 1, 0.5) if c.owner_pid != 0 else (Color(1, 0.3, 0.3) if Registry.creature_def(c.kind).get("hostile", false) else Color(1, 0.85, 0.3))
		dot.call(c.center(), col, 3.0 * ui_scale)
	for id in sim.players:
		var o: PlayerState = sim.players[id]
		var pcol: Color = PLAYER_COLORS[(int(id) - 1) % PLAYER_COLORS.size()]
		dot.call(o.center(), Color.WHITE if id == pid else pcol, 4.0 * ui_scale)
	if not UiSkin.nine(_c, "skin_bar", 4, r.grow(1.0), 1.0):
		_c.draw_rect(r, Color(0.7, 0.7, 0.75, 0.6), false, 1.0)
	# Quest tracker (placeholder text from data; the real quest system comes with the boss step).
	var tr := Rect2(r.position.x, r.end.y + 12.0 * ui_scale, r.size.x, 46.0 * ui_scale)
	# Quest tracker: open quests from the quest log (step 4b, data/quests.json).
	var lines: Array = sim.campaign.quests.tracker_lines(pid)
	tr.size.y = (lines.size() * 38.0 + 8.0) * ui_scale
	if not UiSkin.panel(_c, tr.grow(6.0), true):
		_c.draw_rect(tr, Color(0.08, 0.08, 0.12, 0.85))
		_c.draw_rect(tr, Color(0.7, 0.55, 0.25, 0.8), false, 1.5)
	var y := tr.position.y + 6.0 * ui_scale
	for l in lines:
		_c.draw_colored_polygon(PackedVector2Array([Vector2(tr.position.x + 12 * ui_scale, y + 4 * ui_scale), Vector2(tr.position.x + 20 * ui_scale, y + 12 * ui_scale), Vector2(tr.position.x + 12 * ui_scale, y + 20 * ui_scale), Vector2(tr.position.x + 4 * ui_scale, y + 12 * ui_scale)]), Color(1, 0.8, 0.2))
		_txt(Vector2(tr.position.x + 28 * ui_scale, y + 14 * ui_scale), l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, int(13.0 * ui_scale), Color(1, 0.85, 0.35), false)
		_txt(Vector2(tr.position.x + 28 * ui_scale, y + 30 * ui_scale), l[1], HORIZONTAL_ALIGNMENT_LEFT, tr.size.x - 32 * ui_scale, int(10.0 * ui_scale), Color(0.95, 0.95, 0.95), false)
		y += 38.0 * ui_scale


func _draw_stack(r: Rect2, st: Dictionary) -> void:
	if st["id"] == "monster_token":
		var rec := party_rec(int(st.get("mon", 0)))
		if rec.is_empty():
			_c.draw_circle(r.get_center(), r.size.x * 0.3, Color("#ff8a2a"))
			return
		var def := Registry.creature_def_v(rec["kind"], rec.get("variant", ""))
		var sz: Array = def["size"]
		var k := minf(r.size.x / float(sz[0]), (r.size.y - 4.0 * ui_scale) / float(sz[1])) * 0.95
		var out := _is_summoned(sim.players[pid], int(rec["uid"]))
		CreatureArt.draw(_c, def["art"], {"t": Time.get_ticks_msec() * 0.001, "vel": Vector2.ZERO, "on_ground": true, "mode": "idle", "flash": 0.0, "facing": 1, "scale": k, "sprite_id": rec["kind"], "variant": rec.get("variant", ""), "size": sz, "fly": String(def.get("move", {}).get("type", "")) == "fly"}, r.get_center() + Vector2(0, -2) * ui_scale)
		if out:
			_c.draw_circle(r.position + Vector2(r.size.x - 4, 4), 3.0 * ui_scale, Color(0.4, 1, 0.5))
		return
	_draw_item(r, st["id"])


func _draw_item(r: Rect2, id: String) -> void:
	if ItemInfo.draw_icon(_c, r, id, ui_scale):
		return
	var def := Registry.item_def(id)
	var col := Color(String(def.get("color", "#ffffff")))
	if def.has("places"):
		var tid := Registry.tile_id(def["places"])
		_c.draw_texture_rect_region(TileAtlas.texture(), r, TileAtlas.region(tid, 0))
	elif def.has("weapon"):
		var a := r.position + Vector2(r.size.x * 0.18, r.size.y * 0.86)
		var b := r.position + Vector2(r.size.x * 0.84, r.size.y * 0.14)
		_c.draw_line(a, b, col.lightened(0.25), 4.0 * ui_scale)
		_c.draw_line(a, b, Color(1, 1, 1, 0.4), 1.0 * ui_scale)
		var perp := Vector2(0.7, 0.7) * r.size.x * 0.2
		var g := a.lerp(b, 0.2)
		_c.draw_line(g - perp, g + perp, Color("#b98a4a"), 3.0 * ui_scale)
		_c.draw_line(a - (b - a) * 0.12, a, Color("#7a5230"), 4.0 * ui_scale)
	elif def.has("spell"):
		var a2 := r.position + Vector2(r.size.x * 0.2, r.size.y * 0.9)
		var b2 := r.position + Vector2(r.size.x * 0.62, r.size.y * 0.38)
		_c.draw_line(a2, b2, Color("#7a5230"), 3.0 * ui_scale)
		_c.draw_circle(b2 + Vector2(r.size.x * 0.1, -r.size.y * 0.1), r.size.x * 0.2, Color(1, 0.55, 0.15))
		_c.draw_circle(b2 + Vector2(r.size.x * 0.1, -r.size.y * 0.1), r.size.x * 0.1, Color(1, 0.95, 0.6))
	elif def.has("capture"):
		_c.draw_circle(r.get_center(), r.size.x * 0.34, Color("#3fae55"))
		_c.draw_circle(r.get_center(), r.size.x * 0.34, Color("#1e6a30"), false, 2.0)
		_c.draw_colored_polygon(PackedVector2Array([r.get_center() + Vector2(0, -r.size.x * 0.3), r.get_center() + Vector2(r.size.x * 0.3, -r.size.x * 0.46), r.get_center() + Vector2(r.size.x * 0.16, -r.size.x * 0.2)]), Color("#7ce08a"))
	elif def.has("heal"):
		var c := r.get_center()
		_c.draw_circle(c + Vector2(0, r.size.y * 0.08), r.size.x * 0.3, col)
		_c.draw_rect(Rect2(c + Vector2(-r.size.x * 0.12, -r.size.y * 0.36), Vector2(r.size.x * 0.24, r.size.y * 0.16)), Color("#7a5230"))
		_c.draw_rect(Rect2(c + Vector2(-1, -r.size.y * 0.1), Vector2(2, r.size.y * 0.3)), Color(1, 1, 1, 0.7))
		_c.draw_rect(Rect2(c + Vector2(-r.size.x * 0.15, r.size.y * 0.02), Vector2(r.size.x * 0.3, 2)), Color(1, 1, 1, 0.7))
	elif def.has("tool"):
		var a3 := r.position + Vector2(r.size.x * 0.15, r.size.y * 0.88)
		var b3 := r.position + Vector2(r.size.x * 0.78, r.size.y * 0.22)
		_c.draw_line(a3, b3, Color("#7a5230"), 3.0 * ui_scale)
		var perp3 := Vector2(0.7, 0.7) * r.size.x * 0.3
		_c.draw_line(b3 - perp3, b3 + perp3, col, 5.0 * ui_scale)
	else:
		_c.draw_rect(r.grow(-4), col)


func _txt(pos: Vector2, text: String, align: int, width: float, size: int, col: Color, outline: bool = false) -> void:
	var font := ThemeDB.fallback_font
	if outline:
		_c.draw_string_outline(font, pos, text, align, width, size, 4, Color(0, 0, 0, col.a))
	_c.draw_string(font, pos, text, align, width, size, col)


## UI sound hook (screens and the skill tree call this; no-op until audio exists).
func audio_event(key: String) -> void:
	if audio != null:
		audio.play(key)

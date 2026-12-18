class_name AdminPanel
extends CanvasLayer
## Test mode panel (F2 while Test mode is on). Plain Godot controls; every button sends an
## {"t": "admin", ...} command (see core/admin.gd), so it works the same online.
## Switch Test mode on in the pause menu. It is never on by default and never saved.

var main: Node
var sim: Simulation
var root: PanelContainer
var tabs: TabContainer
var _items_list: ItemList
var _items_ids: Array = []
var _search: LineEdit
var _count: SpinBox
var _mon_list: ItemList
var _mon_ids: Array = []
var _place_list: ItemList
var _tx: SpinBox
var _ty: SpinBox
var _checks := {}
var _status: Label


func setup(p_main: Node, p_sim: Simulation) -> void:
	main = p_main
	sim = p_sim
	layer = 80
	root = PanelContainer.new()
	root.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	root.anchor_left = 1.0
	root.offset_left = -450.0
	root.offset_right = -12.0
	root.offset_top = 12.0
	root.offset_bottom = -12.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.07, 0.05, 0.94)
	sb.border_color = Color(0.85, 0.55, 0.2)
	sb.set_border_width_all(2)
	sb.set_content_margin_all(10)
	root.add_theme_stylebox_override("panel", sb)
	root.clip_contents = true
	add_child(root)
	var v := VBoxContainer.new()
	root.add_child(v)
	var title := Label.new()
	title.text = "TEST MODE   F2 hides this panel; the pause menu turns Test mode off"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size = Vector2(420, 0)
	title.add_theme_color_override("font_color", Color(1, 0.8, 0.4))
	v.add_child(title)
	tabs = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(tabs)
	_build_player()
	_build_world()
	_build_items()
	_build_monsters()
	_status = Label.new()
	_status.add_theme_color_override("font_color", Color(0.7, 1, 0.7))
	v.add_child(_status)
	visible = false


func _cmd(op: String, extra: Dictionary = {}) -> void:
	var c := {"t": "admin", "op": op}
	c.merge(extra)
	main._send_command(c)


func _btn(parent: Node, text: String, f: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(f)
	parent.add_child(b)
	return b


func _check(parent: Node, text: String, key: String, f: Callable) -> void:
	var c := CheckButton.new()
	c.text = text
	c.focus_mode = Control.FOCUS_NONE
	c.toggled.connect(f)
	parent.add_child(c)
	_checks[key] = c


func _grid(parent: Node, cols: int = 2) -> GridContainer:
	var g := GridContainer.new()
	g.columns = cols
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 4)
	parent.add_child(g)
	return g


func _section(parent: Node, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", Color(0.9, 0.75, 0.5))
	parent.add_child(l)


func _page(name: String) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.name = name
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	tabs.add_child(sc)
	return v


func _build_player() -> void:
	var v := _page("Player")
	_section(v, "Toggles")
	var g := _grid(v)
	_check(g, "God mode (no damage)", "god", func(on): _cmd("flag", {"name": "god", "on": on}))
	_check(g, "Infinite mana", "mana", func(on): _cmd("flag", {"name": "mana", "on": on}))
	_check(g, "Fly (Space up, S down)", "fly", func(on): _cmd("flag", {"name": "fly", "on": on}))
	_check(g, "Walk through walls", "noclip", func(on): _cmd("flag", {"name": "noclip", "on": on}))
	_section(v, "Speed")
	var h := HBoxContainer.new()
	v.add_child(h)
	for s in [1, 2, 4, 8]:
		_btn(h, "x%d" % s, func(): _cmd("speed", {"v": s}))
	_section(v, "Health")
	var g2 := _grid(v)
	_btn(g2, "Full heal / revive", func(): _cmd("heal"))
	_section(v, "Progress")
	var g3 := _grid(v)
	_btn(g3, "+100 XP", func(): _cmd("xp", {"n": 100}))
	_btn(g3, "+1000 XP", func(): _cmd("xp", {"n": 1000}))
	_btn(g3, "+5 skill points", func(): _cmd("points", {"n": 5}))
	_btn(g3, "Unlock ALL skills", func(): _cmd("skills_all"))


func _build_world() -> void:
	var v := _page("World")
	_section(v, "Time of day")
	var g := _grid(v, 4)
	for t in [["Dawn", 0.25], ["Noon", 0.5], ["Dusk", 0.75], ["Midnight", 0.0]]:
		_btn(g, t[0], func(): _cmd("time", {"v": t[1]}))
	_check(v, "Freeze time", "freeze", func(on): _cmd("freeze", {"on": on}))
	_section(v, "Teleport to a place")
	_place_list = ItemList.new()
	_place_list.custom_minimum_size = Vector2(0, 170)
	_place_list.item_activated.connect(func(i): _cmd("tp_place", {"name": _place_list.get_item_text(i)}))
	v.add_child(_place_list)
	_btn(v, "Go to selected place", func():
		var sel := _place_list.get_selected_items()
		if sel.size() > 0:
			_cmd("tp_place", {"name": _place_list.get_item_text(sel[0])}))
	_section(v, "Teleport to coordinates (tile x, y)")
	var h := HBoxContainer.new()
	v.add_child(h)
	_tx = SpinBox.new()
	_tx.max_value = 99999
	_ty = SpinBox.new()
	_ty.max_value = 99999
	h.add_child(_tx)
	h.add_child(_ty)
	_btn(h, "Go", func(): _cmd("tp_tile", {"x": int(_tx.value), "y": int(_ty.value)}))
	_btn(h, "Use my spot", func():
		var p: PlayerState = sim.players[1]
		_tx.value = int(p.center().x / 16.0)
		_ty.value = int(p.center().y / 16.0))
	_section(v, "Boss and Blight")
	var g2 := _grid(v)
	_btn(g2, "Next boss phase (F11)", func(): main._send_command({"t": "debug_boss_phase"}))
	_btn(g2, "Advance Blight (F12)", func(): main._send_command({"t": "debug_blight"}))
	_btn(g2, "CLEAR all Blight", func(): _cmd("clear_blight"))
	_btn(g2, "Teleport to Sunken Archive", func(): main._send_command({"t": "debug_ruin_tp"}))


func _build_items() -> void:
	var v := _page("Items")
	_search = LineEdit.new()
	_search.placeholder_text = "Search items by name..."
	_search.text_changed.connect(func(_t): _refill_items())
	v.add_child(_search)
	_items_list = ItemList.new()
	_items_list.custom_minimum_size = Vector2(0, 230)
	_items_list.item_activated.connect(func(i): _give_index(i))
	v.add_child(_items_list)
	var h := HBoxContainer.new()
	v.add_child(h)
	_count = SpinBox.new()
	_count.min_value = 1
	_count.max_value = 999
	_count.value = 1
	h.add_child(_count)
	_btn(h, "Give selected", func():
		var sel := _items_list.get_selected_items()
		if sel.size() > 0:
			_give_index(sel[0]))
	_section(v, "Give everything of a kind")
	var g := _grid(v)
	for grp in [["All weapons", "weapons"], ["All tools", "tools"], ["All armour", "armor"], ["All accessories", "accessories"], ["All charms", "capture"], ["All potions/food", "potions"], ["All blocks/furniture", "blocks"], ["All materials", "materials"], ["EVERYTHING", "everything"]]:
		_btn(g, grp[0], func(): _cmd("give_group", {"group": grp[1]}))
	_refill_items()


func _give_index(i: int) -> void:
	_cmd("give", {"item": _items_ids[i], "n": int(_count.value)})


func _refill_items() -> void:
	_items_list.clear()
	_items_ids.clear()
	var q := _search.text.strip_edges().to_lower()
	for id in Admin.item_ids("everything"):
		var nm := String(Registry.items[id].get("name", id))
		if q != "" and not (q in nm.to_lower() or q in String(id)):
			continue
		_items_list.add_item("%s   [%s]" % [nm, id])
		_items_ids.append(id)


func _build_monsters() -> void:
	var v := _page("Monsters")
	_mon_list = ItemList.new()
	_mon_list.custom_minimum_size = Vector2(0, 260)
	v.add_child(_mon_list)
	for k in Registry.creatures:
		_mon_ids.append(k)
		var d: Dictionary = Registry.creatures[k]
		_mon_list.add_item("%s%s" % [d.get("name", k), "  (boss)" if d.get("boss_only", false) else ""])
	var g := _grid(v)
	_btn(g, "Spawn in front of me", func(): _with_mon(func(k): main._send_command({"t": "debug_spawn", "kind": k})))
	_btn(g, "Spawn rare variant", func(): _with_mon(func(k):
		var vs: Array = Registry.creatures[k].get("variants", [])
		main._send_command({"t": "debug_spawn", "kind": k, "variant": String(vs[0]["id"]) if vs.size() > 0 else ""})))
	_btn(g, "Add to my party", func(): _with_mon(func(k): main._send_command({"t": "debug_give", "kind": k})))
	_btn(g, "Add ALL monsters to party", func(): main._send_command({"t": "debug_give_all"}))


## Called by main once the audio manager exists.
func build_sounds() -> void:
	var v := _page("Sounds")
	var audio: AudioManager = main.audio
	var info := Label.new()
	info.text = "Click a sound to hear it. Music and ambience play for 25 s, then the game picks again."
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size = Vector2(400, 0)
	v.add_child(info)
	_btn(v, "Stop test music / ambience", func(): audio.test_stop())
	var ev: Dictionary = audio.all_events()
	for kind in ["music", "ambient", "sfx"]:
		_section(v, "%s (%d)" % [kind.to_upper(), ev[kind].size()])
		var keys: Array = ev[kind].duplicate()
		keys.sort()
		var g := _grid(v, 2)
		for k in keys:
			var b := _btn(g, String(k), func(): audio.test_play(kind, String(k)))
			b.custom_minimum_size = Vector2(190, 0)
			b.clip_text = true


func _with_mon(f: Callable) -> void:
	var sel := _mon_list.get_selected_items()
	if sel.size() > 0:
		f.call(_mon_ids[sel[0]])
	else:
		_status.text = "Pick a monster in the list first"


## Called by main each frame: refreshes the place list and the toggles to match the player.
func refresh() -> void:
	var p: PlayerState = sim.players.get(1)
	if p == null:
		return
	if _place_list.item_count == 0:
		for pl in Admin.places(sim):
			_place_list.add_item(pl["name"])
	for pair in [["god", p.admin_god], ["mana", p.admin_mana], ["fly", p.admin_fly], ["noclip", p.admin_noclip], ["freeze", sim.time_frozen]]:
		var cb: CheckButton = _checks[pair[0]]
		if cb.button_pressed != pair[1]:
			cb.set_pressed_no_signal(pair[1])
	_status.text = "Position: tile %d, %d   speed x%s   %s" % [int(p.center().x / 16.0), int(p.center().y / 16.0), str(p.admin_speed), "(time frozen)" if sim.time_frozen else ""]


func is_open() -> bool:
	return visible


## True when this event should go to the panel's controls, not the game (clicks over the
## panel; any key while a text box has focus).
func captures(event: InputEvent) -> bool:
	if not visible:
		return false
	if event is InputEventMouse:
		return root.get_global_rect().has_point(event.position)
	if event is InputEventKey:
		var f := root.get_viewport().gui_get_focus_owner()
		return f is LineEdit or f is SpinBox
	return false

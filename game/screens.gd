class_name Screens
extends RefCounted
## Step 4a panels drawn on the HUD canvas next to the inventory grid: crafting menu,
## chest, equipment + material bag, and the skill tree. Everything is laid out by
## layout() into a list of rectangles with an action each, and the same list is used for
## drawing and for hit-testing, so clicks always match what is on screen.
## The panels only read simulation state and emit command dictionaries through the HUD.

const NONE := Vector2i(-1, -1)

var hud: Hud
var sim: Simulation
var pid := 1
var tab := "craft"  # left panel: "craft" or "chest"
var cat := "all"
var scroll := 0
var skills_open := false
var elems: Array = []  # {r: Rect2, k: String, a: Variant}
var drag: Dictionary = {}  # {w, i/s} slot being dragged (started on one of these panels)
var picked: Dictionary = {}  # click-click pick
var dragging := false
var drag_pos := Vector2.ZERO
var _press_pos := Vector2.ZERO
var _press_elem: Dictionary = {}
var _stations: Dictionary = {}
var _status_cache: Dictionary = {}
var _cache_t := 0.0
var _craft_rows: Array = []
var _soon: Array = []
var left_rect := Rect2()
var right_rect := Rect2()
var tip := ""  # hovered recipe id (for the detail box)

const CAT_LABELS := {"all": "All", "tools": "Tools", "weapons": "Arms", "armor": "Armor", "accessories": "Acc.", "monster": "Pets", "potions": "Potions", "furniture": "Furn.", "blocks": "Blocks", "materials": "Mats"}


func setup(p_hud: Hud, p_sim: Simulation, p_pid: int) -> void:
	hud = p_hud
	sim = p_sim
	pid = p_pid


func player() -> PlayerState:
	return sim.players.get(pid)


func _s() -> float:
	return hud.ui_scale


## Called every frame before drawing: syncs chest/tab state and refreshes the recipe list.
func update(delta: float) -> void:
	var p := player()
	if p == null:
		return
	if p.open_chest != NONE:
		if tab != "chest" or not hud.inventory_open:
			tab = "chest"
			hud.inventory_open = true
	elif tab == "chest":
		tab = "craft"
	_cache_t -= delta
	if _cache_t <= 0.0 and hud.inventory_open and tab == "craft":
		_cache_t = 0.2
		_refresh_recipes(p)
	layout()


func _refresh_recipes(p: PlayerState) -> void:
	_stations = Crafting.stations_near(sim, p)
	var chests := Crafting.chests_near(sim, p)
	var rows: Array = []
	for r in Content.recipes:
		var item_cat: String = r.get("cat", "misc")
		if cat != "all" and item_cat != cat:
			continue
		var st := Crafting.status(sim, p, r, _stations, chests)
		rows.append({"r": r, "st": st})
	rows.sort_custom(func(a, b):
		var ca: int = 0 if a["st"]["craftable"] else (1 if a["st"]["progress"] >= 0.5 else 2)
		var cb: int = 0 if b["st"]["craftable"] else (1 if b["st"]["progress"] >= 0.5 else 2)
		if ca != cb:
			return ca < cb
		return String(a["r"]["id"]) < String(b["r"]["id"]))
	_craft_rows = rows
	_soon = Crafting.soon(sim, p, 3)
	scroll = clampi(scroll, 0, maxi(0, rows.size() - 1))


func is_over(pos: Vector2) -> bool:
	if skills_open:
		return true
	for e in elems:
		if e["r"].has_point(pos):
			return true
	return (left_rect.has_point(pos) or right_rect.has_point(pos)) and hud.inventory_open


# ---------------------------------------------------------------------- layout

func _add(r: Rect2, k: String, a = null) -> void:
	elems.append({"r": r, "k": k, "a": a})


func layout() -> void:
	elems.clear()
	left_rect = Rect2()
	right_rect = Rect2()
	var s := _s()
	var vs := hud._vs()
	var p := player()
	if p == null:
		return
	if skills_open:
		_layout_skills(vs, s)
		return
	if not hud.inventory_open:
		return
	var grid := hud.panel_rect()
	# Buttons above the main grid.
	var bw := 112.0 * s
	var by := grid.position.y - 26.0 * s
	var bx := grid.position.x
	for b in [["sort", "Sort (X)"], ["quick", "Quick stack (Z)"], ["skills", "Skills (K)"]]:
		var w := bw if b[0] != "quick" else 140.0 * s
		_add(Rect2(bx, by, w, 22.0 * s), "btn", b[0])
		bx += w + 6.0 * s
	var lx0 := 12.0 * s
	var lx1 := grid.position.x - 12.0 * s
	var ly0 := 118.0 * s
	var ly1 := vs.y - 20.0 * s
	if lx1 - lx0 >= 210.0 * s:
		left_rect = Rect2(lx0, ly0, lx1 - lx0, ly1 - ly0)
		_layout_left(left_rect, s)
	var rx0 := grid.end.x + 12.0 * s
	var rx1 := vs.x - 12.0 * s
	var ry0 := hud.minimap_rect().end.y + 152.0 * s
	if rx1 - rx0 >= 200.0 * s:
		right_rect = Rect2(rx0, ry0, rx1 - rx0, ly1 - ry0)
		_layout_right(right_rect, s, p)


func _layout_left(r: Rect2, s: float) -> void:
	var p := player()
	var tab_w := 96.0 * s
	_add(Rect2(r.position + Vector2(8, 6) * s, Vector2(tab_w, 24 * s)), "tab", "craft")
	if p.open_chest != NONE:
		_add(Rect2(r.position + Vector2(8 + 100, 6) * s, Vector2(tab_w, 24 * s)), "tab", "chest")
		_add(Rect2(r.end - Vector2(80, 30) * s, Vector2(72, 24) * s), "btn", "close_chest")
	if tab == "chest" and p.open_chest != NONE:
		var inv := sim.objects.open_chest_inv(p)
		if inv == null:
			return
		var cols := clampi(int((r.size.x - 16.0 * s) / (40.0 * s)), 4, 8)
		var ss := minf(38.0 * s, (r.size.x - 16.0 * s) / cols - 3.0 * s)
		var y := r.position.y + 40.0 * s
		for i in inv.slots.size():
			var col := i % cols
			var row := i / cols
			_add(Rect2(r.position.x + 8.0 * s + col * (ss + 3.0 * s), y + row * (ss + 3.0 * s), ss, ss), "slot", {"w": "chest", "i": i})
		var rows := int(ceil(float(inv.slots.size()) / cols))
		var by := y + rows * (ss + 3.0 * s) + 8.0 * s
		var bx := r.position.x + 8.0 * s
		for b in [["loot_all", "Loot all"], ["deposit_all", "Deposit all"], ["quick", "Quick stack"]]:
			_add(Rect2(bx, by, 96.0 * s, 24.0 * s), "btn", b[0])
			bx += 102.0 * s
		return
	# Crafting tab: category chips, recipe rows.
	var cx := r.position.x + 8.0 * s
	var cy := r.position.y + 36.0 * s
	var chip_w := (r.size.x - 16.0 * s) / float(Content.categories.size())
	for c in Content.categories:
		_add(Rect2(cx, cy, chip_w - 2.0 * s, 20.0 * s), "cat", c)
		cx += chip_w
	var row_h := 38.0 * s
	var list_y := cy + 26.0 * s
	var hint_h := 66.0 * s
	var list_h := r.end.y - hint_h - list_y - 4.0 * s
	var n := maxi(1, int(list_h / row_h))
	for i in range(scroll, mini(scroll + n, _craft_rows.size())):
		_add(Rect2(r.position.x + 8.0 * s, list_y + (i - scroll) * row_h, r.size.x - 16.0 * s - 14.0 * s, row_h - 3.0 * s), "recipe", i)
	_add(Rect2(r.end.x - 20.0 * s, list_y, 14.0 * s, 20.0 * s), "scroll", -1)
	_add(Rect2(r.end.x - 20.0 * s, list_y + list_h - 20.0 * s, 14.0 * s, 20.0 * s), "scroll", 1)


func _layout_right(r: Rect2, s: float, _p: PlayerState) -> void:
	var avail_h := r.size.y - 78.0 * s
	var cols := clampi(int((r.size.x - 16.0 * s) / (38.0 * s)), 4, 8)
	var bag_n: int = sim.players[pid].inventory.bag_size()
	var bag_rows := int(ceil(float(bag_n) / cols)) if bag_n > 0 else 0
	var ss := minf(38.0 * s, avail_h / float(5 + bag_rows) - 3.0 * s)
	ss = maxf(ss, 24.0 * s)
	var x := r.position.x + 8.0 * s
	var y := r.position.y + 22.0 * s
	var ai := 0
	for slot in Content.equip_slots:
		var col := 0 if slot["kind"] == "armor" else 1
		var row := 0
		if slot["kind"] == "armor":
			row = ["head", "body", "legs"].find(slot["id"])
		else:
			row = ai
			ai += 1
		_add(Rect2(x + col * (ss + 6.0 * s), y + row * (ss + 3.0 * s), ss, ss), "slot", {"w": "eq", "s": slot["id"]})
	var by := y + 5 * (ss + 3.0 * s) + 18.0 * s
	var inv: Inventory = sim.players[pid].inventory
	for i in bag_n:
		var col2: int = i % cols
		var row2: int = i / cols
		_add(Rect2(x + col2 * (ss + 3.0 * s), by + row2 * (ss + 3.0 * s), ss, ss), "slot", {"w": "inv", "i": inv.main_size + i})
	right_rect.size.y = by + bag_rows * (ss + 3.0 * s) + 8.0 * s - r.position.y


func _layout_skills(vs: Vector2, s: float) -> void:
	var m := 48.0 * s
	var r := Rect2(m, 40.0 * s, vs.x - 2.0 * m, vs.y - 80.0 * s)
	left_rect = r
	_add(Rect2(r.end.x - 90.0 * s, r.position.y + 8.0 * s, 80.0 * s, 26.0 * s), "btn", "skills")
	_add(Rect2(r.end.x - 330.0 * s, r.position.y + 8.0 * s, 230.0 * s, 26.0 * s), "btn", "respec")
	var g := _skill_grid(r, s)
	for id in Content.skill_order:
		var n: Dictionary = Content.skills[id]
		_add(_skill_rect(g, n), "skill", id)


## Geometry of the whole skill tree on one screen: every branch is a column block of
## 3 x 7 compact node boxes, so all ~100 nodes are visible at once.
func _skill_grid(r: Rect2, s: float) -> Dictionary:
	var bcount := maxi(Content.skill_branches.size(), 1)
	var colw := (r.size.x - 24.0 * s) / float(bcount)
	var top := r.position.y + 112.0 * s
	var avail := r.end.y - 62.0 * s - top
	var pitch_y := avail / 7.0
	return {"colw": colw, "top": top, "pitch_y": pitch_y, "node_h": pitch_y * 0.78, "pitch_x": (colw - 10.0 * s) / 3.0, "node_w": (colw - 10.0 * s) / 3.0 - 6.0 * s, "x0": r.position.x + 12.0 * s}


func _skill_rect(g: Dictionary, n: Dictionary) -> Rect2:
	var bi := 0
	for i in Content.skill_branches.size():
		if Content.skill_branches[i]["id"] == n["branch"]:
			bi = i
	return Rect2(g["x0"] + bi * g["colw"] + int(n["col"]) * g["pitch_x"], g["top"] + int(n["row"]) * g["pitch_y"], g["node_w"], g["node_h"])


func elem_at(pos: Vector2) -> Dictionary:
	for i in range(elems.size() - 1, -1, -1):
		if elems[i]["r"].has_point(pos):
			return elems[i]
	return {}


## Slot reference {w:"inv"|"chest"|"eq", ...} under `pos` on one of these panels (or {}).
func ref_at(pos: Vector2) -> Dictionary:
	var e := elem_at(pos)
	if not e.is_empty() and e["k"] == "slot":
		return e["a"]
	return {}


func stack_of(ref: Dictionary) -> Dictionary:
	var p := player()
	match String(ref.get("w", "")):
		"inv":
			return p.inventory.get_stack(int(ref["i"]))
		"chest":
			var ci := sim.objects.open_chest_inv(p)
			return ci.get_stack(int(ref["i"])) if ci != null else {}
		"eq":
			return p.equip.get(String(ref["s"]), {})
	return {}


# ------------------------------------------------------------------------ input

func _cmd(c: Dictionary) -> void:
	hud.command.emit(c)


## Performs "move whatever is in `a` onto `b`" for any pair of slot kinds.
func drop(a: Dictionary, b: Dictionary) -> void:
	if a.is_empty() or b.is_empty() or a == b:
		return
	var wa := String(a["w"])
	var wb := String(b["w"])
	if wa == "inv" and wb == "inv":
		_cmd({"t": "move_slot", "from": int(a["i"]), "to": int(b["i"])})
	elif (wa == "inv" or wa == "chest") and (wb == "inv" or wb == "chest"):
		_cmd({"t": "chest_swap", "a": a, "b": b})
	elif wa == "inv" and wb == "eq":
		_cmd({"t": "equip", "slot": int(a["i"]), "to": String(b["s"])})
	elif wa == "eq" and wb == "inv":
		_cmd({"t": "unequip", "slot": String(a["s"]), "to": int(b["i"])})


func press(pos: Vector2, button: int) -> bool:
	if not is_over(pos):
		return false
	var e := elem_at(pos)
	_press_pos = pos
	drag_pos = pos
	dragging = false
	drag = {}
	_press_elem = e
	if e.is_empty():
		return true
	if button == MOUSE_BUTTON_LEFT and e["k"] == "slot" and not stack_of(e["a"]).is_empty():
		drag = e["a"]
	return true


func moved(pos: Vector2) -> void:
	drag_pos = pos
	if not drag.is_empty() and not dragging and pos.distance_to(_press_pos) > 8.0 * _s():
		dragging = true
		picked = {}
		hud.picked = -1


func release(pos: Vector2, button: int) -> bool:
	var was_drag := dragging and not drag.is_empty()
	var from := drag
	var pe := _press_elem
	drag = {}
	dragging = false
	_press_elem = {}
	if was_drag:
		var target := ref_at(pos)
		if target.is_empty():
			var j := hud.slot_at(pos)
			if j >= 0:
				target = {"w": "inv", "i": j}
		drop(from, target)
		return true
	if pe.is_empty() or not is_over(pos):
		return is_over(pos)
	var e := elem_at(pos)
	if e.is_empty() or e["k"] != pe["k"] or e["a"] != pe["a"]:
		return true
	_click(e, button)
	return true


func _click(e: Dictionary, button: int) -> void:
	var shift := Input.is_key_pressed(KEY_SHIFT)
	match String(e["k"]):
		"tab":
			tab = e["a"]
		"cat":
			cat = e["a"]
			scroll = 0
			_cache_t = 0.0
		"scroll":
			scroll = clampi(scroll + int(e["a"]) * 3, 0, maxi(0, _craft_rows.size() - 1))
		"recipe":
			var row: Dictionary = _craft_rows[int(e["a"])]
			if button == MOUSE_BUTTON_LEFT or button == MOUSE_BUTTON_RIGHT:
				_cmd({"t": "craft", "recipe": row["r"]["id"], "times": 10 if shift else 1})
				_cache_t = 0.0
		"btn":
			match String(e["a"]):
				"sort":
					_cmd({"t": "sort_inventory"})
				"quick":
					_cmd({"t": "quick_stack"})
				"skills":
					skills_open = not skills_open
				"respec":
					_cmd({"t": "skill_respec"})
				"loot_all":
					_cmd({"t": "chest_loot_all"})
				"deposit_all":
					_cmd({"t": "chest_deposit_all"})
				"close_chest":
					_cmd({"t": "chest_close"})
		"skill":
			_cmd({"t": "skill_buy", "id": e["a"]})
		"slot":
			var ref: Dictionary = e["a"]
			var st := stack_of(ref)
			if button == MOUSE_BUTTON_RIGHT:
				if ref["w"] == "eq":
					_cmd({"t": "unequip", "slot": ref["s"]})
				elif not st.is_empty() and Content.slot_for_item(st["id"], player().equip) != "" and ref["w"] == "inv":
					_cmd({"t": "equip", "slot": int(ref["i"])})
				return
			if shift and not st.is_empty() and ref["w"] == "chest":
				_cmd({"t": "chest_quick", "from": ref})
				return
			if shift and not st.is_empty() and ref["w"] == "eq":
				_cmd({"t": "unequip", "slot": ref["s"]})
				return
			# click-click move
			var from_hud := hud.picked
			if from_hud >= 0:
				drop({"w": "inv", "i": from_hud}, ref)
				hud.picked = -1
			elif not picked.is_empty():
				drop(picked, ref)
				picked = {}
			elif not st.is_empty():
				picked = ref


## Mouse wheel over a panel scrolls the recipe list. Returns true if consumed.
func wheel(pos: Vector2, dir: int) -> bool:
	if not is_over(pos):
		return false
	if hud.inventory_open and tab == "craft" and left_rect.has_point(pos):
		scroll = clampi(scroll + dir * 2, 0, maxi(0, _craft_rows.size() - 1))
	return true


func close_all() -> bool:
	if skills_open:
		skills_open = false
		return true
	return false


# ---------------------------------------------------------------------- drawing

func _panel(r: Rect2) -> void:
	hud._c.draw_rect(r, Color(0.05, 0.06, 0.09, 0.84))
	hud._c.draw_rect(r, Color(1, 1, 1, 0.18), false, 1.0)


func _button(r: Rect2, label: String, hot: bool = false, dim: bool = false) -> void:
	var s := _s()
	hud._c.draw_rect(r, Color(0.2, 0.28, 0.4, 0.95) if hot else Color(0.13, 0.16, 0.22, 0.95))
	hud._c.draw_rect(r, Color(1, 1, 1, 0.45 if not dim else 0.2), false, 1.0)
	hud._txt(r.position + Vector2(0, r.size.y * 0.72), label, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, int(12.0 * s), Color(1, 1, 1, 0.95 if not dim else 0.5))


func _slot_box(r: Rect2, ref: Dictionary) -> void:
	var s := _s()
	var st := stack_of(ref)
	hud._c.draw_rect(r, Color(0.08, 0.09, 0.13, 0.9))
	var sel := (not picked.is_empty() and picked == ref)
	hud._c.draw_rect(r, Color(0.4, 1, 0.6) if sel else Color(1, 1, 1, 0.28), false, 2.0 if sel else 1.0)
	if st.is_empty():
		if ref["w"] == "eq":
			var sl := Content.equip_slot(String(ref["s"]))
			hud._txt(r.position + Vector2(0, r.size.y * 0.58), String(sl.get("name", "")).substr(0, 4), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, int(9.0 * s), Color(1, 1, 1, 0.35))
		return
	if dragging and drag == ref:
		hud._c.draw_rect(r, Color(0, 0, 0, 0.5))
	else:
		hud._draw_stack(r.grow(-5.0 * s), st)
	if int(st["n"]) > 1:
		hud._txt(r.position + Vector2(0, r.size.y - 3 * s), str(st["n"]), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 3 * s, int(11.0 * s), Color.WHITE, true)


func draw() -> void:
	var p := player()
	if p == null:
		return
	var s := _s()
	var c := hud._c
	var mouse := c.get_local_mouse_position()
	if skills_open:
		_draw_skills(p, mouse)
		_draw_drag_and_tip(p, mouse)
		return
	if not hud.inventory_open:
		return
	if left_rect.size.x > 0.0:
		_panel(left_rect)
		_draw_left(p, mouse)
	if right_rect.size.x > 0.0:
		_panel(right_rect)
		hud._txt(right_rect.position + Vector2(10, 16) * s, "Equipment", HORIZONTAL_ALIGNMENT_LEFT, -1, int(12.0 * s), Color(1, 1, 1, 0.7))
	for e in elems:
		match String(e["k"]):
			"slot":
				if e["a"]["w"] != "chest" or (tab == "chest" and left_rect.size.x > 0.0):
					_slot_box(e["r"], e["a"])
			"btn":
				var a := String(e["a"])
				var label: String = {"sort": "Sort (X)", "quick": "Quick stack (Z)", "skills": "Skills (K)", "loot_all": "Loot all", "deposit_all": "Deposit all", "close_chest": "Close", "respec": "Respec", "skills_close": "Close"}.get(a, a)
				if a == "skills" and p.skill_points > 0:
					label = "Skills (K) *%d" % p.skill_points
				_button(e["r"], label, e["r"].has_point(mouse) or (a == "skills" and p.skill_points > 0))
	_draw_right_text(p)
	_draw_drag_and_tip(p, mouse)


func _draw_right_text(p: PlayerState) -> void:
	if right_rect.size.x <= 0.0:
		return
	var s := _s()
	var first_acc: Rect2
	var last_acc := Rect2()
	for e in elems:
		if e["k"] == "slot" and e["a"]["w"] == "eq" and String(e["a"]["s"]).begins_with("acc"):
			if first_acc.size == Vector2.ZERO:
				first_acc = e["r"]
			last_acc = e["r"]
	if first_acc.size == Vector2.ZERO:
		return
	var tx := first_acc.end.x + 12.0 * s
	var ty := right_rect.position.y + 38.0 * s
	var lines := [
		"Defense: %d" % roundi(sim.player_stat(p, "defense")),
		"Max health: %d   Mana: %d" % [p.hp_max, p.mp_max],
		"Level %d   XP %d/%d" % [p.level, p.xp, Progression.xp_for_next(p.level)],
		"Skill points: %d  (K)" % p.skill_points,
	]
	for l in lines:
		hud._txt(Vector2(tx, ty), l, HORIZONTAL_ALIGNMENT_LEFT, right_rect.end.x - tx - 6.0 * s, int(11.0 * s), Color(1, 1, 1, 0.85))
		ty += 15.0 * s
	# Set bonus line
	var counts := Equipment.set_counts(p)
	for sid in counts:
		var sd: Dictionary = Content.equip_sets.get(sid, {})
		var on := Equipment.set_bonus_active(p, sid)
		hud._txt(Vector2(tx, ty), "%s %d/%d%s" % [sd.get("name", sid), counts[sid], int(sd.get("pieces", 3)), ("  " + String(sd.get("text", ""))) if on else ""], HORIZONTAL_ALIGNMENT_LEFT, right_rect.end.x - tx - 6.0 * s, int(10.0 * s), Color(0.6, 1, 0.65) if on else Color(1, 1, 1, 0.5))
		ty += 14.0 * s
	# Bag label
	for e in elems:
		if e["k"] == "slot" and e["a"]["w"] == "inv":
			hud._txt(e["r"].position + Vector2(0, -6.0 * s), "Material bag (ores, bars, wood, drops)", HORIZONTAL_ALIGNMENT_LEFT, -1, int(11.0 * s), Color(1, 1, 1, 0.7))
			break


func _draw_left(p: PlayerState, mouse: Vector2) -> void:
	var s := _s()
	var r := left_rect
	for e in elems:
		var rr: Rect2 = e["r"]
		match String(e["k"]):
			"tab":
				var on: bool = e["a"] == tab
				hud._c.draw_rect(rr, Color(0.22, 0.3, 0.45, 0.95) if on else Color(0.1, 0.12, 0.17, 0.95))
				hud._c.draw_rect(rr, Color(1, 1, 1, 0.5 if on else 0.2), false, 1.0)
				hud._txt(rr.position + Vector2(0, rr.size.y * 0.72), "Crafting" if e["a"] == "craft" else "Chest", HORIZONTAL_ALIGNMENT_CENTER, rr.size.x, int(13.0 * s), Color.WHITE)
			"cat":
				var on2: bool = e["a"] == cat
				hud._c.draw_rect(rr, Color(0.28, 0.36, 0.2, 0.95) if on2 else Color(0.1, 0.12, 0.17, 0.95))
				hud._c.draw_rect(rr, Color(1, 1, 1, 0.4 if on2 else 0.15), false, 1.0)
				hud._txt(rr.position + Vector2(0, rr.size.y * 0.72), CAT_LABELS.get(e["a"], e["a"]), HORIZONTAL_ALIGNMENT_CENTER, rr.size.x, int(9.0 * s), Color.WHITE)
			"scroll":
				_button(rr, "^" if int(e["a"]) < 0 else "v", false)
			"recipe":
				_draw_recipe_row(rr, _craft_rows[int(e["a"])], mouse)
	if tab == "craft":
		var station_line := "Nearby: " + (", ".join(_stations.keys().filter(func(k): return k != "").map(func(k): return Content.station_names.get(k, k))) if _stations.size() > 1 else "no crafting station")
		hud._txt(r.position + Vector2(r.size.x - 8 * s, 22 * s), station_line, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 120 * s, int(10.0 * s), Color(0.8, 0.95, 0.8, 0.9))
		# hints at the bottom
		var hy := r.end.y - 62.0 * s
		hud._c.draw_rect(Rect2(r.position.x + 6 * s, hy - 4 * s, r.size.x - 12 * s, 60 * s), Color(0.1, 0.1, 0.05, 0.6))
		hud._txt(Vector2(r.position.x + 12 * s, hy + 10 * s), "Almost craftable:", HORIZONTAL_ALIGNMENT_LEFT, -1, int(10.0 * s), Color(1, 0.85, 0.4))
		var i := 0
		for h in _soon:
			var st: Dictionary = h["status"]
			var need := ""
			if not st["station_ok"]:
				need = "needs a %s" % Content.station_names.get(h["recipe"].get("station", ""), "station")
			elif not st["missing"].is_empty():
				var m: Dictionary = st["missing"][0]
				need = "%d more %s" % [int(m["n"]), ItemInfo.title(m["id"])]
			hud._txt(Vector2(r.position.x + 12 * s, hy + (24 + i * 13) * s), "%s: %s" % [ItemInfo.title(h["recipe"]["out"]), need], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 24 * s, int(10.0 * s), Color(1, 1, 1, 0.85))
			i += 1
		if _soon.is_empty():
			hud._txt(Vector2(r.position.x + 12 * s, hy + 26 * s), "Collect more materials to see what you can make soon", HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 24 * s, int(10.0 * s), Color(1, 1, 1, 0.55))
	else:
		hud._txt(r.position + Vector2(210, 22) * s, "Chest  (right-click a chest to open)", HORIZONTAL_ALIGNMENT_LEFT, -1, int(10.0 * s), Color(1, 1, 1, 0.55))


func _draw_recipe_row(rr: Rect2, row: Dictionary, mouse: Vector2) -> void:
	var s := _s()
	var rec: Dictionary = row["r"]
	var st: Dictionary = row["st"]
	var ok: bool = st["craftable"]
	var hot := rr.has_point(mouse)
	hud._c.draw_rect(rr, Color(0.16, 0.26, 0.16, 0.95) if ok else Color(0.1, 0.11, 0.15, 0.95))
	if hot:
		hud._c.draw_rect(rr, Color(1, 1, 1, 0.12))
	hud._c.draw_rect(rr, Color(0.5, 1, 0.55, 0.6) if ok else Color(1, 1, 1, 0.15), false, 1.0)
	var ic := Rect2(rr.position + Vector2(3, 3) * s, Vector2(rr.size.y - 6 * s, rr.size.y - 6 * s))
	hud._draw_item(ic, rec["out"])
	var n := int(rec.get("n", 1))
	var title := ItemInfo.title(rec["out"]) + (" x%d" % n if n > 1 else "")
	var tcol := Color.WHITE if ok else Color(1, 1, 1, 0.6)
	hud._txt(rr.position + Vector2(rr.size.y + 4 * s, 14 * s), title, HORIZONTAL_ALIGNMENT_LEFT, -1, int(12.0 * s), tcol)
	var station: String = rec.get("station", "")
	if station != "":
		var sc := Color(0.6, 1, 0.6, 0.9) if st["station_ok"] else Color(1, 0.55, 0.45, 0.95)
		hud._txt(rr.position + Vector2(0, 13 * s), Content.station_names.get(station, station), HORIZONTAL_ALIGNMENT_RIGHT, rr.size.x - 6 * s, int(10.0 * s), sc)
	# ingredient chips, coloured by whether you have them
	var x := rr.position.x + rr.size.y + 4 * s
	var y := rr.position.y + rr.size.y - 6 * s
	var p := player()
	var chests := Crafting.chests_near(sim, p)
	for ing in rec["ingredients"]:
		var have := Crafting.count(sim, p, ing["id"], chests)
		var txt := "%s %d/%d" % [ItemInfo.title(ing["id"]), mini(have, int(ing["n"])), int(ing["n"])]
		var col := Color(0.65, 1, 0.7) if have >= int(ing["n"]) else Color(1, 0.55, 0.5)
		hud._txt(Vector2(x, y), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, int(9.0 * s), col)
		x += (txt.length() * 5.2 + 8) * s


func _draw_drag_and_tip(p: PlayerState, mouse: Vector2) -> void:
	var s := _s()
	if dragging and not drag.is_empty():
		var ds := stack_of(drag)
		if not ds.is_empty():
			var sz := 34.0 * s
			hud._draw_stack(Rect2(drag_pos - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), ds)
	# tooltip for the stack under the mouse (inventory grid or these panels)
	var ref := ref_at(mouse)
	var st := {}
	if not ref.is_empty():
		st = stack_of(ref)
	elif hud.inventory_open or skills_open:
		var i := hud.slot_at(mouse)
		if i >= 0:
			st = p.inventory.get_stack(i)
	if not st.is_empty() and st["id"] != "monster_token" and not dragging:
		var lines := ItemInfo.lines(st["id"])
		var w := 230.0 * s
		var h := (22.0 + lines.size() * 14.0) * s
		var pos := mouse + Vector2(16, 12) * s
		var vs := hud._vs()
		pos.x = minf(pos.x, vs.x - w - 6)
		pos.y = minf(pos.y, vs.y - h - 6)
		hud._c.draw_rect(Rect2(pos, Vector2(w, h)), Color(0.04, 0.05, 0.08, 0.95))
		hud._c.draw_rect(Rect2(pos, Vector2(w, h)), Color(1, 0.85, 0.3, 0.6), false, 1.0)
		hud._txt(pos + Vector2(8, 15) * s, ItemInfo.title(st["id"]), HORIZONTAL_ALIGNMENT_LEFT, -1, int(13.0 * s), Color(1, 0.9, 0.5))
		for k in lines.size():
			hud._txt(pos + Vector2(8, (30 + k * 14)) * s, lines[k], HORIZONTAL_ALIGNMENT_LEFT, w - 12 * s, int(10.0 * s), Color(1, 1, 1, 0.88))


# ------------------------------------------------------------------ skill tree

func _draw_skills(p: PlayerState, mouse: Vector2) -> void:
	var s := _s()
	var c := hud._c
	var r := left_rect
	c.draw_rect(Rect2(Vector2.ZERO, hud._vs()), Color(0, 0, 0, 0.45))
	_panel(r)
	hud._txt(r.position + Vector2(16, 28) * s, "Skills", HORIZONTAL_ALIGNMENT_LEFT, -1, int(22.0 * s), Color(1, 0.9, 0.5))
	hud._txt(r.position + Vector2(16, 50) * s, "Level %d    XP %d / %d    Skill points: %d" % [p.level, p.xp, Progression.xp_for_next(p.level), p.skill_points], HORIZONTAL_ALIGNMENT_LEFT, -1, int(13.0 * s), Color.WHITE)
	hud._txt(r.position + Vector2(16, 68) * s, "Earn XP from kills, captures, mining ore and crafting something for the first time. Click a skill to spend a point.", HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 360 * s, int(10.0 * s), Color(1, 1, 1, 0.6))
	var g := _skill_grid(r, s)
	for bi in Content.skill_branches.size():
		var b: Dictionary = Content.skill_branches[bi]
		var bcol := Color(String(b["color"]))
		var bx: float = g["x0"] + bi * g["colw"]
		hud._txt(Vector2(bx + 2 * s, g["top"] - 10 * s), b["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, int(15.0 * s), bcol)
		# The demo limit: a dashed line under the last row the demo lets you reach.
		var dm := int(b.get("demo_max_row", 999))
		var ly: float = g["top"] + (dm + 1) * g["pitch_y"] - (g["pitch_y"] - g["node_h"]) * 0.5
		if dm < 6:
			var x := bx + 2 * s
			while x < bx + g["colw"] - 8 * s:
				c.draw_line(Vector2(x, ly), Vector2(x + 7 * s, ly), Color(1, 0.55, 0.35, 0.8), 2.0)
				x += 12 * s
			var lbl := "DEMO ENDS HERE" if dm >= 0 else "FULL GAME ONLY"
			var lw := 8.0 * s * 0.62 * lbl.length() + 8.0 * s
			var lx := bx + (4.0 if dm >= 0 else 74.0) * s
			c.draw_rect(Rect2(lx, ly - 6 * s, lw, 12 * s), Color(0.05, 0.04, 0.06, 0.95))
			hud._txt(Vector2(lx + 4 * s, ly + 3.5 * s), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, int(8.0 * s), Color(1, 0.65, 0.45, 0.95))
	var rects := {}
	for e in elems:
		if e["k"] == "skill":
			rects[e["a"]] = e["r"]
	for id in Content.skill_order:
		var n: Dictionary = Content.skills[id]
		for req in n["requires"]:
			if rects.has(id) and rects.has(req["id"]):
				var a: Rect2 = rects[req["id"]]
				var bb: Rect2 = rects[id]
				var on := Progression.rank(p, req["id"]) >= int(req["rank"])
				var col := Color(0.9, 0.8, 0.3, 0.8) if on else Color(1, 1, 1, 0.16 if n.get("in_demo", true) else 0.08)
				c.draw_line(Vector2(a.get_center().x, a.end.y), Vector2(bb.get_center().x, bb.position.y), col, 2.0)
	var hover_node := ""
	for e in elems:
		var rr: Rect2 = e["r"]
		match String(e["k"]):
			"btn":
				var a2 := String(e["a"])
				var cost_txt := ", ".join(Content.respec_cost.map(func(q): return "%d %s" % [int(q["n"]), ItemInfo.title(q["id"])]))
				var label := "Close (K)" if a2 == "skills" else "Respec: refund all (%s)" % cost_txt
				_button(rr, label, rr.has_point(mouse))
			"skill":
				var id2: String = e["a"]
				var n2: Dictionary = Content.skills[id2]
				var rank := Progression.rank(p, id2)
				var why := Progression.why_not(p, id2)
				var bcol2 := Color("#888888")
				for b in Content.skill_branches:
					if b["id"] == n2["branch"]:
						bcol2 = Color(String(b["color"]))
				var bg := Color(0.1, 0.12, 0.17, 0.95)
				if why == "maxed":
					bg = Color(0.14, 0.3, 0.16, 0.95)
				elif why == "":
					bg = Color(0.26, 0.22, 0.1, 0.95)
				elif why == "locked":
					bg = Color(0.08, 0.08, 0.1, 0.95)
				elif why == "demo":
					bg = Color(0.1, 0.07, 0.12, 0.9)
				var dim := why == "locked" or why == "demo"
				c.draw_rect(rr, bg)
				c.draw_rect(rr, bcol2 if not dim else Color(1, 1, 1, 0.12), false, 2.0 if why == "" else 1.0)
				# name on up to two lines, then rank pips
				var words: PackedStringArray = String(n2["name"]).split(" ")
				var l1 := words[0]
				var l2 := ""
				if words.size() > 1:
					l2 = " ".join(words.slice(1))
				elif l1.length() > 10:
					l2 = l1.substr(9)
					l1 = l1.substr(0, 9)
				var fs := int(maxf(rr.size.y * 0.165, 8.0))
				var tcol := Color.WHITE if not dim else Color(1, 1, 1, 0.38)
				hud._txt(rr.position + Vector2(4 * s, rr.size.y * 0.30), l1, HORIZONTAL_ALIGNMENT_LEFT, rr.size.x - 6 * s, fs, tcol)
				if l2 != "":
					hud._txt(rr.position + Vector2(4 * s, rr.size.y * 0.54), l2, HORIZONTAL_ALIGNMENT_LEFT, rr.size.x - 6 * s, fs, tcol)
				var mr := int(n2["max_rank"])
				var pw := minf(11.0 * s, (rr.size.x - 8 * s) / float(mr) - 2.0 * s)
				for k in mr:
					c.draw_rect(Rect2(rr.position + Vector2(4 * s + k * (pw + 2.0 * s), rr.size.y - 9 * s), Vector2(pw, 5 * s)), bcol2 if k < rank else Color(1, 1, 1, 0.15))
				if why == "demo":
					hud._txt(rr.position + Vector2(rr.size.x - 12 * s, 11 * s), "x", HORIZONTAL_ALIGNMENT_LEFT, -1, int(9.0 * s), Color(1, 0.55, 0.4, 0.8))
				if rr.has_point(mouse):
					hover_node = id2
	if hover_node != "":
		var n3: Dictionary = Content.skills[hover_node]
		var why3 := Progression.why_not(p, hover_node)
		var msg := String(n3["text"])
		var extra: String = {"maxed": "Maxed out", "demo": "Not in the demo: unlocks in the full game", "locked": "Locked: needs " + ", ".join((n3["requires"] as Array).map(func(q): return "%s rank %d" % [Content.skills[q["id"]]["name"], int(q["rank"])])), "points": "Not enough skill points", "": "Click to spend %d point" % int(n3.get("cost", 1))}.get(why3, "")
		var tr := Rect2(r.position.x + 16 * s, r.end.y - 52 * s, r.size.x - 32 * s, 40 * s)
		c.draw_rect(tr, Color(0.04, 0.05, 0.08, 0.95))
		c.draw_rect(tr, Color(1, 0.85, 0.3, 0.6), false, 1.0)
		hud._txt(tr.position + Vector2(10, 16) * s, "%s: %s" % [n3["name"], msg], HORIZONTAL_ALIGNMENT_LEFT, tr.size.x - 20 * s, int(13.0 * s), Color.WHITE)
		hud._txt(tr.position + Vector2(10, 32) * s, extra, HORIZONTAL_ALIGNMENT_LEFT, tr.size.x - 20 * s, int(11.0 * s), Color(1, 0.85, 0.4))

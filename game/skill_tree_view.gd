class_name SkillTreeView
extends Control
## Step 6 skill tree: a living root network. Six branches fan out from the glowing
## Heartroot at the centre; every skill is a seed-pod node joined to its parents by
## bark roots that fill with sap (the branch colour) as you unlock them. All 102 nodes
## are visible; mouse wheel zooms, dragging pans, hover shows a tooltip and lights the
## roots back to the hub, affordable skills glow and pulse, unlocking bursts into sparks,
## and the demo limit is a thorn barrier with the nodes beyond it greyed out.
## Layout and look are driven by data/skills.json (branch, row, col, requires).

const ALONG0 := 240.0
const ALONG_STEP := 132.0
const PERP_STEP := 78.0
const PERP_FAN := 0.10
const SQUASH := 0.72
const NODE_R := 26.0
const DEFAULT_SCALE := 1.15  # tree units -> pixels when the tree opens (zoomed in: only part is visible)
const BRANCH_ANGLES := [-55.0, 0.0, 55.0, 125.0, 180.0, 235.0]
const ICONS := ["sword", "paw", "gem", "shield", "pin", "key"]
const BARK_D := Color("#2a180c")
const BARK_M := Color("#4a2e17")
const BARK_L := Color("#7a5230")

var screens  # Screens
var view := Rect2()  # global rect of the tree area
var zoom := 1.0
var pan := Vector2.ZERO
var hover_id := ""
var _t := 0.0
var _pos := {}  # node id -> Vector2 (tree units)
var _bbox := Rect2()
var _built := false
var _prev_rank := {}
var _fx := {}  # node id -> age seconds
var _last_mouse := Vector2.ZERO
var _left_was := false
var _drag_ok := false
var _panning := false
var _press_at := Vector2.ZERO
var _inited := false
var _goal_on := false
var _goal_zoom := 1.0
var _goal_pan := Vector2.ZERO


func setup(p_screens) -> void:
	screens = p_screens
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	draw.connect(_paint)


func _build() -> void:
	_built = true
	_pos.clear()
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	for id in Content.skill_order:
		var n: Dictionary = Content.skills[id]
		var bi := _branch_index(String(n["branch"]))
		var ang := deg_to_rad(float(BRANCH_ANGLES[bi % BRANCH_ANGLES.size()]))
		var dir := Vector2.from_angle(ang)
		var perp := Vector2(-dir.y, dir.x)
		var row := int(n["row"])
		var col := int(n["col"])
		var h := float(hash(id) % 1000) / 1000.0
		var along := ALONG0 + row * ALONG_STEP + (16.0 if col == 1 else 0.0) + (h - 0.5) * 8.0
		var off := float(col - 1) * (PERP_STEP + PERP_FAN * along) + (h - 0.5) * 8.0
		var v := dir * along + perp * off
		v.y *= SQUASH
		_pos[id] = v
		lo = Vector2(minf(lo.x, v.x), minf(lo.y, v.y))
		hi = Vector2(maxf(hi.x, v.x), maxf(hi.y, v.y))
	for bi in Content.skill_branches.size():
		var tip := _branch_label_pos(bi)
		lo = Vector2(minf(lo.x, tip.x - 60.0), minf(lo.y, tip.y - 30.0))
		hi = Vector2(maxf(hi.x, tip.x + 60.0), maxf(hi.y, tip.y + 30.0))
	lo -= Vector2(36, 30)
	hi += Vector2(36, 30)
	_bbox = Rect2(lo, hi - lo)


func _branch_index(bid: String) -> int:
	for i in Content.skill_branches.size():
		if Content.skill_branches[i]["id"] == bid:
			return i
	return 0


func _branch_dir(bi: int) -> Vector2:
	return Vector2.from_angle(deg_to_rad(float(BRANCH_ANGLES[bi % BRANCH_ANGLES.size()])))


func _branch_label_pos(bi: int) -> Vector2:
	var v := _branch_dir(bi) * (ALONG0 + 6.0 * ALONG_STEP + 78.0)
	v.y *= SQUASH
	return v


## Point on a branch's centre line, `along` units from the hub (squashed like the nodes).
func _along(bi: int, along: float, perp_off: float = 0.0) -> Vector2:
	var dir := _branch_dir(bi)
	var perp := Vector2(-dir.y, dir.x)
	var v := dir * along + perp * perp_off
	v.y *= SQUASH
	return v


func base_scale() -> float:
	if not _built:
		_build()
	return minf(view.size.x / _bbox.size.x, view.size.y / _bbox.size.y)


func scale_px() -> float:
	return base_scale() * zoom


func to_screen(v: Vector2) -> Vector2:
	var sc := scale_px()
	return view.get_center() - _bbox.get_center() * sc + pan + v * sc


func node_radius() -> float:
	return maxf(NODE_R * scale_px(), 11.0)


func node_rect(id: String) -> Rect2:
	if not _built:
		_build()
	var c := to_screen(_pos[id])
	var r := node_radius()
	return Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0)


func node_at(mouse: Vector2) -> String:
	if not _built:
		_build()
	var best := ""
	var best_d := 1e9
	var r := node_radius()
	for id in Content.skill_order:
		var d := to_screen(_pos[id]).distance_to(mouse)
		if d <= r * 1.1 and d < best_d:
			best = id
			best_d = d
	return best


func clamp_pan() -> void:
	var sc := scale_px()
	var ext := (_bbox.size * sc - view.size) * 0.5
	ext = Vector2(maxf(ext.x, 0.0) + 40.0, maxf(ext.y, 0.0) + 40.0)
	pan = Vector2(clampf(pan.x, -ext.x, ext.x), clampf(pan.y, -ext.y, ext.y))


## Zoom factor (relative to "fit everything") that gives DEFAULT_SCALE pixels per tree unit.
func default_zoom() -> float:
	return clampf(DEFAULT_SCALE * minf(view.size.y / 720.0, 2.0) / base_scale(), 1.0, 8.0)


func max_zoom() -> float:
	return maxf(default_zoom() * 2.2, 3.0)


## Opens centred on the Heartroot, zoomed in. Called once when the screen first opens and by "Hub".
func reset_view() -> void:
	_goto_point(Vector2.ZERO, default_zoom(), false)


## Zooms out to show the whole tree.
func overview() -> void:
	_goto_point(_bbox.get_center() if _built else Vector2.ZERO, 1.0, true)


func goto_branch(bi: int) -> void:
	_goto_point(_along(bi, ALONG0 + 2.2 * ALONG_STEP), default_zoom(), true)


func _goto_point(tree_pos: Vector2, z: float, animate: bool) -> void:
	if not _built:
		_build()
	_goal_zoom = clampf(z, 1.0, max_zoom())
	var sc := base_scale() * _goal_zoom
	_goal_pan = (_bbox.get_center() - tree_pos) * sc
	var ext := (_bbox.size * sc - view.size) * 0.5
	ext = Vector2(maxf(ext.x, 0.0) + 40.0, maxf(ext.y, 0.0) + 40.0)
	_goal_pan = Vector2(clampf(_goal_pan.x, -ext.x, ext.x), clampf(_goal_pan.y, -ext.y, ext.y))
	if animate:
		_goal_on = true
	else:
		_goal_on = false
		zoom = _goal_zoom
		pan = _goal_pan


## Small overview map in the corner of the tree area.
func mini_rect() -> Rect2:
	var w := clampf(view.size.x * 0.17, 150.0, 260.0)
	var h := w * 0.72
	return Rect2(view.position + Vector2(14.0, view.size.y - h - 14.0), Vector2(w, h))


func mini_click(pos: Vector2) -> void:
	var mr := mini_rect()
	var k := minf(mr.size.x / _bbox.size.x, mr.size.y / _bbox.size.y)
	var tree_pos := _bbox.get_center() + (pos - mr.get_center()) / k
	_goto_point(tree_pos, maxf(zoom, default_zoom() * 0.8), true)


## Mouse wheel: zoom about the pointer.
func zoom_at(pos: Vector2, dir: int) -> void:
	_goal_on = false
	var before := (pos - (view.get_center() - _bbox.get_center() * scale_px() + pan)) / scale_px()
	zoom = clampf(zoom * pow(1.15, -float(dir)), 1.0, max_zoom())
	pan = pos - view.get_center() + _bbox.get_center() * scale_px() - before * scale_px()
	clamp_pan()


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	if _goal_on:
		var k := 1.0 - pow(0.0005, delta)
		zoom = lerpf(zoom, _goal_zoom, k)
		pan = pan.lerp(_goal_pan, k)
		if absf(zoom - _goal_zoom) < 0.003 and pan.distance_to(_goal_pan) < 1.0:
			zoom = _goal_zoom
			pan = _goal_pan
			_goal_on = false
	for id in _fx.keys():
		_fx[id] += delta
		if _fx[id] > 1.1:
			_fx.erase(id)
	# Drag to pan (right/middle button anywhere, left button on empty ground).
	var mouse := get_global_mouse_position()
	var left := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var other := Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE)
	if left and not _left_was:
		_press_at = mouse
		_drag_ok = view.has_point(mouse) and node_at(mouse) == ""
		_panning = false
	if left and _drag_ok and not _panning and mouse.distance_to(_press_at) > 5.0:
		_panning = true
	if not left:
		_panning = false
	if (left and _panning) or (other and view.has_point(mouse)):
		_goal_on = false
		pan += mouse - _last_mouse
		clamp_pan()
	_left_was = left
	_last_mouse = mouse
	queue_redraw()


# ------------------------------------------------------------------ painting

func _paint() -> void:
	if screens == null or not visible:
		return
	if not _built:
		_build()
	var p: PlayerState = screens.player()
	if p == null:
		return
	# Local coordinates: this control sits at `view`.
	draw_set_transform(-view.position, 0.0, Vector2.ONE)
	var mouse := get_global_mouse_position()
	hover_id = node_at(mouse) if view.has_point(mouse) else ""
	_detect_unlocks(p)
	_paint_ground()
	_paint_edges(p)
	_paint_barriers()
	_paint_hub()
	_paint_labels()
	for id in Content.skill_order:
		_paint_node(p, id)
	_paint_vignette()
	_paint_mini(p)
	_paint_goto_buttons()
	if hover_id != "":
		_paint_tooltip(p, hover_id, mouse)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _detect_unlocks(p: PlayerState) -> void:
	for id in Content.skill_order:
		var rk := Progression.rank(p, id)
		if _prev_rank.has(id) and rk > int(_prev_rank[id]):
			_fx[id] = 0.0
			screens.hud.audio_event("skill_unlock")
		_prev_rank[id] = rk


func _paint_ground() -> void:
	var t := Sprites.tex("res://art/tiles/dirt.png")
	draw_rect(view, Color("#160e09"))
	if t != null:
		var k := 3.0
		var ox := fposmod(pan.x * 0.3, 64.0 * k)
		var oy := fposmod(pan.y * 0.3, 16.0 * k)
		var y := view.position.y - oy - 16.0 * k
		var row := 0
		while y < view.end.y:
			var x := view.position.x - ox - 64.0 * k
			while x < view.end.x:
				draw_texture_rect_region(t, Rect2(x, y, 64.0 * k, 16.0 * k), Rect2(0, 0, 64, 16), Color(0.34, 0.26, 0.22, 1.0))
				x += 64.0 * k
			y += 16.0 * k
			row += 1


func _paint_vignette() -> void:
	var e := 46.0
	var cdark := Color(0.03, 0.02, 0.01, 0.85)
	var cl := Color(0.03, 0.02, 0.01, 0.0)
	draw_polygon(PackedVector2Array([view.position, Vector2(view.end.x, view.position.y), Vector2(view.end.x, view.position.y + e), Vector2(view.position.x, view.position.y + e)]), PackedColorArray([cdark, cdark, cl, cl]))
	draw_polygon(PackedVector2Array([Vector2(view.position.x, view.end.y - e), Vector2(view.end.x, view.end.y - e), view.end, Vector2(view.position.x, view.end.y)]), PackedColorArray([cl, cl, cdark, cdark]))
	draw_polygon(PackedVector2Array([view.position, Vector2(view.position.x + e, view.position.y), Vector2(view.position.x + e, view.end.y), Vector2(view.position.x, view.end.y)]), PackedColorArray([cdark, cl, cl, cdark]))
	draw_polygon(PackedVector2Array([Vector2(view.end.x - e, view.position.y), Vector2(view.end.x, view.position.y), view.end, Vector2(view.end.x - e, view.end.y)]), PackedColorArray([cl, cdark, cdark, cl]))


func _bez(a: Vector2, b: Vector2, wob: float, n: int) -> PackedVector2Array:
	var mid := (a + b) * 0.5
	var d := b - a
	var perp := Vector2(-d.y, d.x).normalized()
	var ctl := mid + perp * wob
	var pts := PackedVector2Array()
	for i in n + 1:
		var u := float(i) / float(n)
		pts.append(a.lerp(ctl, u).lerp(ctl.lerp(b, u), u))
	return pts


func _paint_edges(p: PlayerState) -> void:
	var sc := scale_px()
	var hub := to_screen(Vector2.ZERO)
	var on_path := _ancestors(hover_id) if hover_id != "" else {}
	for id in Content.skill_order:
		var n: Dictionary = Content.skills[id]
		var bcol := _branch_color(String(n["branch"]))
		var demo_blocked := not bool(n.get("in_demo", true))
		var reqs: Array = n["requires"]
		var sources: Array = []
		if reqs.is_empty():
			sources.append({"pos": hub, "ok": true, "id": ""})
		for req in reqs:
			sources.append({"pos": to_screen(_pos[req["id"]]), "ok": Progression.rank(p, req["id"]) >= int(req["rank"]), "id": String(req["id"])})
		var b := to_screen(_pos[id])
		var owned := Progression.rank(p, id) > 0
		for s in sources:
			var a: Vector2 = s["pos"]
			var wob := (float(hash(id + String(s["id"])) % 100) / 100.0 - 0.5) * 34.0 * sc
			var pts := _bez(a, b, wob, 14)
			var lit: bool = on_path.has(id) and (String(s["id"]) == "" or on_path.has(String(s["id"])))
			var w := (13.0 if not lit else 16.0) * sc
			var wmin := maxf(w, 4.5)
			var base := BARK_M if not demo_blocked else Color("#2a2030")
			draw_polyline(pts, BARK_D, wmin + 3.0, true)
			draw_polyline(pts, base, wmin, true)
			draw_polyline(pts, base.lightened(0.18), maxf(wmin * 0.4, 1.0), true)
			# knots along the root
			for i in range(2, pts.size() - 2, 4):
				draw_circle(pts[i] + Vector2(0, -wmin * 0.25), maxf(wmin * 0.28, 1.0), base.darkened(0.25))
			if bool(s["ok"]) and not demo_blocked:
				var sap := Color(bcol.r, bcol.g, bcol.b, 0.95 if (owned or lit) else 0.5)
				draw_polyline(pts, sap, maxf(wmin * 0.28, 1.5), true)
				if owned or lit:
					var k := 3
					for j in k:
						var u := fposmod(_t * 0.45 + float(j) / float(k) + float(hash(id) % 10) * 0.1, 1.0)
						var idx := u * float(pts.size() - 1)
						var i0 := int(idx)
						var pp := pts[i0].lerp(pts[mini(i0 + 1, pts.size() - 1)], idx - float(i0))
						draw_circle(pp, maxf(wmin * 0.42, 2.0), Color(1, 1, 0.85, 0.9))
						draw_circle(pp, maxf(wmin * 0.8, 3.5), Color(bcol.r, bcol.g, bcol.b, 0.28))


func _ancestors(id: String) -> Dictionary:
	var out := {}
	var stack := [id]
	while not stack.is_empty():
		var cur: String = stack.pop_back()
		if out.has(cur):
			continue
		out[cur] = true
		for req in Content.skills[cur]["requires"]:
			stack.append(String(req["id"]))
	return out


func _branch_color(bid: String) -> Color:
	for b in Content.skill_branches:
		if b["id"] == bid:
			return Color(String(b["color"]))
	return Color("#aaaaaa")


func _paint_hub() -> void:
	var c := to_screen(Vector2.ZERO)
	var sc := scale_px()
	var r := 54.0 * sc
	var pulse := 0.5 + 0.5 * sin(_t * 2.0)
	# Root tendrils reaching out from the trunk.
	for i in 14:
		var a := TAU * float(i) / 14.0 + 0.2
		var d := Vector2.from_angle(a) * Vector2(1.0, SQUASH)
		var pts := PackedVector2Array()
		for k in 7:
			var u := float(k) / 6.0
			pts.append(c + d * r * (0.7 + u * 0.95) + Vector2(sin(a * 3.0 + u * 4.0 + _t * 0.5) * 5.0 * sc, cos(a * 2.0 + u * 3.0) * 3.0 * sc))
		draw_polyline(pts, BARK_D, maxf(7.0 * sc, 3.0), true)
		draw_polyline(pts, BARK_M, maxf(4.5 * sc, 2.0), true)
	draw_circle(c, r * 1.25, Color(1.0, 0.7, 0.2, 0.08 + 0.06 * pulse))
	draw_circle(c, r * 1.0, BARK_D)
	draw_circle(c, r * 0.92, BARK_M)
	# bark rings and grain
	for i in 3:
		draw_arc(c, r * (0.62 + i * 0.12), 0.3 * i, TAU - 0.5 * i, 28, BARK_L if i % 2 == 0 else BARK_D, maxf(2.0 * sc, 1.0), true)
	draw_circle(c, r * 0.46, Color("#ffb040", 0.35 + 0.35 * pulse))
	draw_circle(c, r * 0.32, Color("#ffd27a"))
	draw_circle(c, r * 0.16, Color("#fff4cc"))
	var star := Sprites.tex("res://art/ui/star.png")
	if star != null:
		var sz := maxf(round(r * 0.55 / 16.0), 1.0) * 16.0
		draw_texture_rect(star, Rect2(c - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), false)


func _paint_labels() -> void:
	var font := ThemeDB.fallback_font
	var sc := scale_px()
	for bi in Content.skill_branches.size():
		var b: Dictionary = Content.skill_branches[bi]
		var col := Color(String(b["color"]))
		var pos := to_screen(_branch_label_pos(bi))
		var fs := int(clampf(20.0 * sc, 13.0, 34.0))
		var text := String(b["name"])
		draw_string_outline(font, pos + Vector2(-100, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 200, fs, 6, Color(0.05, 0.03, 0.01, 0.95))
		draw_string(font, pos + Vector2(-100, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 200, fs, col.lightened(0.25))


## The demo limit: a thicket of thorns across each branch, with the label on it.
func _paint_barriers() -> void:
	var sc := scale_px()
	var font := ThemeDB.fallback_font
	for bi in Content.skill_branches.size():
		var b: Dictionary = Content.skill_branches[bi]
		var dm := int(b.get("demo_max_row", 999))
		if dm >= 6:
			continue
		var along := ALONG0 + (float(dm) + 0.5) * ALONG_STEP + 6.0
		var pts := PackedVector2Array()
		var n := 18
		for i in n + 1:
			var u := float(i) / float(n)
			var half := PERP_STEP + PERP_FAN * along + 40.0
			var off := lerpf(-half, half, u)
			var jag := 9.0 * (1.0 if i % 2 == 0 else -1.0)
			pts.append(to_screen(_along(bi, along + jag, off)))
		var thorn := Color("#5a2a48")
		draw_polyline(pts, Color("#1a0c18"), maxf(9.0 * sc, 4.0), true)
		draw_polyline(pts, thorn, maxf(6.0 * sc, 2.5), true)
		for i in range(0, pts.size()):
			var dir := _branch_dir(bi)
			var tip := pts[i] + Vector2(dir.x, dir.y * SQUASH).normalized() * (10.0 if i % 2 == 0 else -10.0) * sc * 1.2
			draw_line(pts[i], tip, Color("#c04a6a"), maxf(2.0 * sc, 1.0))
		var lbl := "DEMO ENDS HERE" if dm >= 0 else "FULL GAME ONLY"
		var lpos := to_screen(_along(bi, along - 4.0, 0.0))
		var fs := int(clampf(10.0 * sc, 8.0, 15.0))
		var plate := Rect2(lpos + Vector2(-58, -fs * 0.9), Vector2(116, fs * 1.4))
		draw_rect(plate, Color(0.1, 0.02, 0.08, 0.85))
		draw_rect(plate, Color("#c04a6a"), false, 1.0)
		draw_string(font, lpos + Vector2(-70, 4), lbl, HORIZONTAL_ALIGNMENT_CENTER, 140, fs, Color("#ff9ab8"))


func _paint_node(p: PlayerState, id: String) -> void:
	var n: Dictionary = Content.skills[id]
	var c := to_screen(_pos[id])
	var r := node_radius()
	if c.x < view.position.x - r * 2.0 or c.x > view.end.x + r * 2.0 or c.y < view.position.y - r * 2.0 or c.y > view.end.y + r * 2.0:
		return
	var why := Progression.why_not(p, id)
	var rank := Progression.rank(p, id)
	var bi := _branch_index(String(n["branch"]))
	var bcol := _branch_color(String(n["branch"]))
	var hov := id == hover_id
	if hov:
		r *= 1.12
	var fill := Color("#1f1610")
	var ring := BARK_L
	match why:
		"maxed":
			fill = bcol.darkened(0.45)
			ring = Color("#ffd86a")
		"":
			fill = Color("#3a2a14")
			ring = Color("#ffcf5a")
		"locked":
			fill = Color("#181210")
			ring = BARK_M
		"demo":
			fill = Color("#15101c")
			ring = Color("#3a2a48")
		"points":
			fill = Color("#2a2014")
			ring = bcol.darkened(0.25)
	if rank > 0 and why != "maxed":
		fill = bcol.darkened(0.6)
		ring = bcol
	var pulse := 0.5 + 0.5 * sin(_t * 3.2 + float(hash(id) % 7))
	# Glow when affordable; soft aura on owned nodes.
	if why == "":
		draw_circle(c, r * (1.9 + 0.25 * pulse), Color(1.0, 0.8, 0.25, 0.10 + 0.08 * pulse))
		draw_circle(c, r * 1.45, Color(1.0, 0.85, 0.3, 0.18 + 0.12 * pulse))
		for k in 4:
			var a := _t * 1.4 + float(k) * TAU / 4.0
			draw_circle(c + Vector2(cos(a), sin(a) * 0.8) * r * 1.5, maxf(r * 0.07, 1.5), Color(1, 0.95, 0.6, 0.85))
	elif rank > 0:
		draw_circle(c, r * 1.5, Color(bcol.r, bcol.g, bcol.b, 0.10 + 0.05 * pulse))
	draw_circle(c + Vector2(0, r * 0.12), r * 1.06, Color(0, 0, 0, 0.55))
	draw_circle(c, r * 1.04, BARK_D)
	draw_circle(c, r * 0.94, ring.darkened(0.25))
	draw_circle(c, r * 0.82, fill)
	# bark/stone speckle so no node is a flat disc
	var h := hash(id)
	for i in 14:
		var ang := float((h >> (i % 20)) & 255) / 255.0 * TAU + float(i)
		var rad := float((h >> ((i * 3) % 17)) & 127) / 127.0 * r * 0.7
		var sp := c + Vector2(cos(ang), sin(ang)) * rad
		draw_rect(Rect2(sp, Vector2(maxf(r * 0.07, 1.0), maxf(r * 0.07, 1.0))), fill.lightened(0.22) if i % 2 == 0 else fill.darkened(0.35))
	draw_arc(c, r * 0.94, 0.0, TAU, 24, ring, maxf(r * 0.09, 1.5), true)
	if why == "locked" or why == "demo":
		var lock := Sprites.tex("res://art/ui/lock.png")
		if lock != null:
			var sz := maxf(round(r * 0.9 / 16.0), 1.0) * 16.0
			draw_texture_rect(lock, Rect2(c - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), false, Color(1, 1, 1, 0.45 if why == "demo" else 0.7))
	else:
		var ic := Sprites.tex("res://art/ui/%s.png" % ICONS[bi % ICONS.size()])
		if ic != null:
			var sz2 := maxf(round(r * 0.95 / 16.0), 1.0) * 16.0
			draw_texture_rect(ic, Rect2(c - Vector2(sz2, sz2) * 0.5, Vector2(sz2, sz2)), false)
	# rank pips under the node
	var mr := int(n["max_rank"])
	var pr := maxf(r * 0.10, 2.0)
	for k in mr:
		var px := c + Vector2((float(k) - float(mr - 1) * 0.5) * pr * 3.0, r * 1.22)
		draw_circle(px, pr * 1.2, Color(0, 0, 0, 0.7))
		draw_circle(px, pr, bcol if k < rank else Color(0.35, 0.3, 0.25, 0.8))
	if hov:
		draw_arc(c, r * 1.05, 0.0, TAU, 28, Color.WHITE, 2.0, true)
	# Unlock burst.
	if _fx.has(id):
		var age: float = _fx[id]
		var k2 := clampf(age / 1.0, 0.0, 1.0)
		draw_arc(c, r * (1.0 + k2 * 2.4), 0.0, TAU, 32, Color(1, 0.9, 0.4, 1.0 - k2), maxf(4.0 * (1.0 - k2), 1.0), true)
		draw_arc(c, r * (0.8 + k2 * 1.6), 0.0, TAU, 32, Color(bcol.r, bcol.g, bcol.b, 1.0 - k2), 3.0, true)
		for i in 10:
			var a2 := float(i) / 10.0 * TAU + float(hash(id) % 6)
			draw_circle(c + Vector2.from_angle(a2) * r * (0.8 + k2 * 2.8), maxf(r * 0.12 * (1.0 - k2), 1.0), Color(1, 0.95, 0.6, 1.0 - k2))


func _paint_tooltip(p: PlayerState, id: String, mouse: Vector2) -> void:
	var n: Dictionary = Content.skills[id]
	var why := Progression.why_not(p, id)
	var s: float = screens._s()
	var font := ThemeDB.fallback_font
	var lines: Array = []
	lines.append([String(n["name"]) + "   (rank %d/%d)" % [Progression.rank(p, id), int(n["max_rank"])], Color(1, 0.9, 0.5), 15])
	lines.append([String(n["text"]), Color.WHITE, 12])
	var extra := ""
	var ecol := Color(1, 0.85, 0.4)
	match why:
		"maxed":
			extra = "Maxed out"
			ecol = Color(0.6, 1, 0.65)
		"demo":
			extra = "Not in the demo: unlocks in the full game"
			ecol = Color(1, 0.6, 0.75)
		"locked":
			extra = "Locked: needs " + ", ".join((n["requires"] as Array).map(func(q): return "%s rank %d" % [Content.skills[q["id"]]["name"], int(q["rank"])]))
			ecol = Color(1, 0.65, 0.5)
		"points":
			extra = "Not enough skill points (costs %d)" % int(n.get("cost", 1))
		"":
			extra = "Click to spend %d skill point" % int(n.get("cost", 1))
	lines.append([extra, ecol, 12])
	var w := 0.0
	for l in lines:
		w = maxf(w, font.get_string_size(String(l[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, int(float(l[2]) * s)).x)
	w += 24.0
	var h := 14.0 + lines.size() * 20.0 * s
	var pos := mouse + Vector2(18, 14)
	pos.x = minf(pos.x, view.end.x - w - 8.0)
	pos.y = minf(pos.y, view.end.y - h - 8.0)
	var r := Rect2(pos, Vector2(w, h))
	if not UiSkin.panel(self, r.grow(8.0), true):
		draw_rect(r, Color(0.04, 0.05, 0.08, 0.95))
	var y := pos.y + 18.0 * s
	for l in lines:
		draw_string(font, Vector2(pos.x + 12.0, y), String(l[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, int(float(l[2]) * s), l[1])
		y += 20.0 * s


## Corner overview: every node as a dot (bright = owned), the visible area as a frame.
func _paint_mini(p: PlayerState) -> void:
	var mr := mini_rect()
	draw_rect(mr, Color(0.05, 0.03, 0.02, 0.88))
	draw_rect(mr, Color(0.8, 0.6, 0.3, 0.9), false, 2.0)
	var k := minf(mr.size.x / _bbox.size.x, mr.size.y / _bbox.size.y) * 0.94
	var c := mr.get_center()
	var f := func(v: Vector2) -> Vector2: return c + (v - _bbox.get_center()) * k
	for id in Content.skill_order:
		var col := _branch_color(String(Content.skills[id]["branch"]))
		var owned := Progression.rank(p, id) > 0
		draw_circle(f.call(_pos[id]), 2.2 if owned else 1.5, col if owned else col.darkened(0.55))
	draw_circle(f.call(Vector2.ZERO), 3.0, Color(1, 0.9, 0.5))
	# The part of the tree you are looking at.
	var sc := scale_px()
	var tl: Vector2 = _bbox.get_center() + (view.position - to_screen(_bbox.get_center())) / sc
	var br: Vector2 = _bbox.get_center() + (view.end - to_screen(_bbox.get_center())) / sc
	var fr := Rect2(f.call(tl), (br - tl) * k).intersection(mr)
	draw_rect(fr, Color(1, 1, 1, 0.9), false, 1.5)


## Rect of the "go to branch" button row (top centre of the tree area).
func goto_rects(s: float) -> Array:
	var n := Content.skill_branches.size() + 2
	var bw := 104.0 * s
	var gap := 6.0 * s
	var total := n * bw + (n - 1) * gap
	var x0 := view.get_center().x - total * 0.5
	var out: Array = []
	for i in n:
		out.append(Rect2(x0 + i * (bw + gap), view.position.y + 10.0 * s, bw, 26.0 * s))
	return out


func _paint_goto_buttons() -> void:
	var sc := clampf(view.size.y / 560.0, 0.8, 2.0)
	var rects := goto_rects(sc)
	var nb := Content.skill_branches.size()
	var mouse := get_global_mouse_position()
	var font := ThemeDB.fallback_font
	for i in rects.size():
		var r: Rect2 = rects[i]
		var hot := r.has_point(mouse)
		var col := Color(1, 0.95, 0.85)
		var label := "Heartroot"
		if i < nb:
			label = String(Content.skill_branches[i]["name"])
			col = Color(String(Content.skill_branches[i]["color"])).lightened(0.35)
		elif i > nb:
			label = "Overview"
		if UiSkin.button(self, Rect2(r.position - view.position, r.size), hot):
			draw_set_transform(-view.position, 0.0, Vector2.ONE)  # UiSkin resets the transform
		else:
			draw_rect(r, Color(0.2, 0.14, 0.08, 0.95))
			draw_rect(r, Color(0.8, 0.6, 0.3), false, 1.5)
		draw_string_outline(font, r.position + Vector2(0, r.size.y * 0.68), label, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, int(13.0 * sc), 3, Color(0, 0, 0, 0.9))
		draw_string(font, r.position + Vector2(0, r.size.y * 0.68), label, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, int(13.0 * sc), col)

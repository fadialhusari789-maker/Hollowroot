class_name StoryView
extends Node2D
## World-space drawings for step 4b (placeholder art). Two instances, like CombatView:
## "world" (under the light layer): the guide NPC and his campfire, the sleeping
## Guardian mound. "fx" (above the light layer, so warnings are always readable):
## boss telegraphs and hazards, the Guardian's seeds, cleanse bursts and the
## "E: ..." interaction prompt. Reads Simulation/Campaign state and events only.

var sim: Simulation
var pid := 1
var layer := "world"
var _t := 0.0
var fx: Array = []  # [{kind, pos, t, life, ...}]


func setup(p_sim: Simulation, p_pid: int, p_layer: String) -> void:
	sim = p_sim
	pid = p_pid
	layer = p_layer
	z_index = 4 if layer == "fx" else 1
	if layer == "fx":
		sim.campaign.story_event.connect(_on_event)


func _process(delta: float) -> void:
	_t += delta
	for e in fx:
		e["t"] += delta
	fx = fx.filter(func(e): return e["t"] < e["life"])
	queue_redraw()


func _on_event(ev: Dictionary) -> void:
	match String(ev["t"]):
		"cleanse":
			fx.append({"kind": "cleanse", "pos": ev["pos"], "r": float(ev["radius"]) * 16.0, "t": 0.0, "life": 0.9})
		"boss_slam":
			fx.append({"kind": "slam", "pos": ev["pos"], "t": 0.0, "life": 0.6})
		"boss_burrow", "boss_emerge":
			fx.append({"kind": "dirt", "pos": ev["pos"], "t": 0.0, "life": 0.8, "big": ev["t"] == "boss_emerge"})
		"spores_burned":
			fx.append({"kind": "burn", "pos": ev["pos"], "t": 0.0, "life": 0.7})
		"boss_defeated":
			var c: Vector2 = sim.campaign.structures.arena_center_px()
			fx.append({"kind": "victory", "pos": c + Vector2(0, -50), "t": 0.0, "life": 2.5})
		"boss_interrupted":
			var b := sim.campaign.boss.boss()
			if b != null:
				fx.append({"kind": "stars", "pos": b.pos + Vector2(b.size.x * 0.5, -6), "t": 0.0, "life": 1.4})


func _draw() -> void:
	if sim == null:
		return
	if layer == "world":
		_draw_guide()
		_draw_hearts()
		if sim.campaign.boss.state == "dormant" and sim.campaign.structures.active:
			_draw_mound()
		return
	for h in sim.campaign.boss.hazards:
		_draw_hazard(h)
	_draw_boss_eyes()
	for id in sim.projectiles:
		var pr: Dictionary = sim.projectiles[id]
		if pr["kind"] == "seed":
			_draw_seed(pr)
	for e in fx:
		_draw_fx(e)
	_draw_prompt()


# ------------------------------------------------------------------ world

func _draw_guide() -> void:
	var g: Vector2 = sim.campaign.structures.guide_pos
	# Campfire.
	var f := g + Vector2(22, 0)
	draw_rect(Rect2(f.x - 9, f.y - 3, 18, 3), Color("#5a3a20"))
	for i in 3:
		var fl := sin(_t * (9.0 + i * 3.0) + i) * 2.0
		draw_colored_polygon(PackedVector2Array([f + Vector2(-6 + i * 4, -2), f + Vector2(-3 + i * 4 + fl, -13 - i * 2 + absf(fl)), f + Vector2(i * 4, -2)]), Color(1, 0.55 + i * 0.12, 0.15, 0.9))
	draw_circle(f + Vector2(0, -6), 14.0 + sin(_t * 7.0), Color(1, 0.6, 0.2, 0.12))
	# Warden Elm: the Gemini Ranger (4 idle frames, art/npc/warden_elm.png); code-drawn if the file is missing.
	var bob := sin(_t * 1.6) * 0.8
	var elm := Sprites.tex("res://art/npc/warden_elm.png")
	var tag_up := 48.0
	if elm != null:
		var fw := 36.0
		var fr := int(_t * 2.5) % 4
		var sc := 0.85
		draw_texture_rect_region(elm, Rect2(g.x - fw * sc * 0.5, g.y - 56.0 * sc + 1.0, fw * sc, 56.0 * sc), Rect2(fr * fw, 0, fw, 56.0))
		tag_up = 56.0 * sc + 4.0
	else:
		var robe := Color("#4c6a3a")
		draw_colored_polygon(PackedVector2Array([g + Vector2(-9, 0), g + Vector2(-7, -28 + bob), g + Vector2(7, -28 + bob), g + Vector2(9, 0)]), robe)
		draw_circle(g + Vector2(0, -32 + bob), 7.0, Color("#3b5530"))
		draw_circle(g + Vector2(1.5, -31 + bob), 4.5, Color("#d9b48a"))
		draw_colored_polygon(PackedVector2Array([g + Vector2(-2, -29 + bob), g + Vector2(5, -29 + bob), g + Vector2(2, -21 + bob)]), Color("#e8e4dc"))
		draw_rect(Rect2(g.x + 2, g.y - 33 + bob, 1.5, 1.5), Color(0.1, 0.1, 0.1))
		draw_line(g + Vector2(-12, 0), g + Vector2(-12, -40), Color("#7a5230"), 2.5)
		draw_circle(g + Vector2(-12, -42), 3.5, Color("#7ccf5a"))
	# Name tag + "!" while there is something new to say.
	var p: PlayerState = sim.players.get(pid)
	_txt(g + Vector2(0, -tag_up), String(sim.campaign.story()["guide_npc"]["name"]), 10, Color(0.75, 1, 0.65))
	if p != null and not sim.campaign.player_flag(pid, "met_guide"):
		var k := 0.5 + 0.5 * sin(_t * 5.0)
		_txt(g + Vector2(0, -tag_up - 12.0 - k * 3.0), "!", 18, Color(1, 0.9, 0.3))


func _draw_mound() -> void:
	# Drawn in local space and scaled up to match the (step 4d) giant Guardian.
	var sc := float(Registry.creature_def("grove_guardian").get("art", {}).get("draw_scale", 1.0))
	draw_set_transform(sim.campaign.structures.arena_center_px(), 0.0, Vector2(sc, sc))
	var c := Vector2.ZERO
	var moss := Color("#4f8a3a")
	var bark := Color("#5b4630")
	var breathe := sin(_t * 0.9) * 2.0
	var pts := PackedVector2Array()
	for i in 21:
		var a := PI + PI * float(i) / 20.0
		pts.append(c + Vector2(cos(a) * 54.0, sin(a) * (34.0 + breathe)))
	draw_colored_polygon(pts, bark)
	var pts2 := PackedVector2Array()
	for i in 21:
		var a2 := PI + PI * float(i) / 20.0
		pts2.append(c + Vector2(cos(a2) * 50.0, sin(a2) * (30.0 + breathe) - 4.0))
	draw_polyline(pts2, moss, 6.0)
	for b in [[Vector2(-18, -30), Vector2(-30, -54)], [Vector2(6, -34), Vector2(10, -60)], [Vector2(22, -26), Vector2(38, -46)]]:
		draw_line(c + b[0], c + b[1], bark.darkened(0.3), 4.0)
		draw_circle(c + b[1], 8.0, moss)
	var k := 0.5 + 0.5 * sin(_t * 1.3)
	draw_circle(c + Vector2(6, -18), 3.0 + k, Color(1, 0.7, 0.25, 0.5 + 0.4 * k))
	draw_circle(c + Vector2(16, -18), 3.0 + k, Color(1, 0.7, 0.25, 0.5 + 0.4 * k))
	_txt(c + Vector2(0, -74), "Zzz", 12, Color(1, 1, 1, 0.5 + 0.3 * k))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# --------------------------------------------------------------------- fx

func _warn_col(h: Dictionary) -> Color:
	var mx := maxf(float(h.get("max", 1.0)), 0.01)
	var k := 1.0 - clampf(float(h["t"]) / mx, 0.0, 1.0)  # 0 -> 1 as the hit approaches
	var blink := 0.5 + 0.5 * sin(_t * (10.0 + k * 20.0))
	return Color(1.0, 0.55 - 0.3 * k, 0.15, 0.18 + 0.32 * k * blink)


func _draw_hazard(h: Dictionary) -> void:
	match String(h["type"]):
		"warn_rect":
			var r: Rect2 = h["rect"]
			draw_rect(r, _warn_col(h))
			draw_rect(r, Color(1, 0.6, 0.2, 0.8), false, 2.0)
			if h.get("column", false):
				# Burrow: it is about to burst up here.
				for i in 3:
					var ay := r.end.y - 20.0 - i * 34.0 - fposmod(_t * 60.0, 34.0)
					var ax := r.get_center().x
					draw_colored_polygon(PackedVector2Array([Vector2(ax - 12, ay + 10), Vector2(ax, ay - 4), Vector2(ax + 12, ay + 10)]), Color(1, 0.8, 0.3, 0.8))
				_txt(Vector2(r.get_center().x, r.position.y - 6), "MOVE!", 14, Color(1, 0.85, 0.4))
		"warn_line":
			# Charge: the lane it will ram through (walls do not stop it).
			var d: Vector2 = h["dir"]
			var n := Vector2(-d.y, d.x) * float(h["w"]) * 0.5
			var a0: Vector2 = h["from"]
			var a1: Vector2 = a0 + d * float(h["len"])
			var wc := _warn_col(h)
			draw_colored_polygon(PackedVector2Array([a0 + n, a1 + n, a1 - n, a0 - n]), Color(wc.r, wc.g, wc.b, wc.a * 0.8))
			draw_line(a0 + n, a1 + n, Color(1, 0.6, 0.2, 0.9), 2.0)
			draw_line(a0 - n, a1 - n, Color(1, 0.6, 0.2, 0.9), 2.0)
			for i in 4:
				var f := fposmod(_t * 1.6 + i * 0.25, 1.0)
				var cp := a0 + d * float(h["len"]) * f
				draw_polyline(PackedVector2Array([cp - d * 14.0 + n * 0.5, cp, cp - d * 14.0 - n * 0.5]), Color(1, 0.85, 0.4, 0.9), 3.0)
		"rumble":
			# Burrow: cracks and dust that follow you on the surface.
			var x0 := float(h["x"])
			var gy0 := float(h["ground"])
			var w0 := float(h["w"])
			var shake := sin(_t * 40.0) * (3.0 if h.get("lock", false) else 1.5)
			for i in 6:
				var cx0 := x0 - w0 * 0.5 + (i + 0.5) * w0 / 6.0 + shake
				draw_line(Vector2(cx0, gy0), Vector2(cx0 + 6 - (i % 2) * 12, gy0 - 5), Color(0.25, 0.17, 0.1), 2.0)
				var hop := absf(sin(_t * 9.0 + i * 1.7)) * 10.0
				draw_circle(Vector2(cx0, gy0 - 3 - hop), 2.5, Color(0.5, 0.38, 0.25, 0.85))
			draw_line(Vector2(x0 - w0 * 0.5, gy0 - 1), Vector2(x0 + w0 * 0.5, gy0 - 1), Color(1, 0.6, 0.2, 0.55), 2.0)
		"warn_band":
			var r2: Rect2 = h["rect"]
			draw_rect(r2, _warn_col(h))
			draw_line(r2.position, Vector2(r2.end.x, r2.position.y), Color(1, 0.6, 0.2, 0.9), 2.0)
			draw_line(Vector2(r2.position.x, r2.end.y), r2.end, Color(1, 0.6, 0.2, 0.9), 2.0)
			var hint := "JUMP!" if String(h.get("lane", "")) == "low" else "STAY LOW!"
			_txt(Vector2(r2.get_center().x, r2.position.y - 6), hint, 14, Color(1, 0.85, 0.4))
		"warn_circle":
			draw_circle(h["pos"], float(h["r"]), _warn_col(h))
			draw_arc(h["pos"], float(h["r"]), 0, TAU, 28, Color(0.7, 1, 0.4, 0.8), 2.0)
		"spike":
			var x := float(h["x"])
			var gy := float(h["ground"])
			var w := float(h["w"])
			if h["stage"] == "warn":
				var wc := _warn_col(h)
				draw_rect(Rect2(x - w * 0.5, gy - float(h["h"]), w, float(h["h"])), Color(wc.r, wc.g, wc.b, wc.a * 0.6))
				draw_rect(Rect2(x - w * 0.5, gy - 4, w, 4), wc.lightened(0.2))
				for i in 3:
					var cx := x - w * 0.3 + i * w * 0.3
					draw_line(Vector2(cx, gy), Vector2(cx + 3, gy - 3 - sin(_t * 20.0 + i) * 2.0), Color(1, 0.7, 0.3, 0.9), 2.0)
			else:
				var k := 1.0 - clampf(float(h["t"]) / maxf(float(h["max"]), 0.01), 0.0, 1.0)
				var hh := float(h["h"]) * (minf(1.0, k * 4.0) if k < 0.7 else (1.0 - (k - 0.7) / 0.3))
				var n := maxi(2, int(w / 12.0))
				for i in n:
					var sx := x - w * 0.5 + (i + 0.5) * w / n
					draw_colored_polygon(PackedVector2Array([Vector2(sx - 6, gy), Vector2(sx, gy - hh * (0.8 + 0.2 * ((i * 7) % 3) / 2.0)), Vector2(sx + 6, gy)]), Color("#6b4a2e"))
					draw_line(Vector2(sx, gy), Vector2(sx, gy - hh * 0.7), Color(1, 0.65, 0.25, 0.8), 1.5)
		"wave":
			var x2 := float(h["x"])
			var y := float(h["y"])
			var hh2 := float(h["h"])
			draw_colored_polygon(PackedVector2Array([Vector2(x2 - 14, y), Vector2(x2 - 4, y - hh2), Vector2(x2 + 4, y - hh2 * 0.8), Vector2(x2 + 14, y)]), Color("#7a5a3a"))
			draw_line(Vector2(x2 - 4, y - hh2), Vector2(x2 + 4, y - hh2 * 0.8), Color(1, 0.7, 0.3), 2.0)
			for i in 3:
				draw_circle(Vector2(x2 - float(h["dir"]) * (10 + i * 8), y - 4 - i * 3), 2.5, Color(0.5, 0.38, 0.25, 0.7))
		"vine":
			var band: Rect2 = h["band"]
			var cy := band.get_center().y
			var l := float(h["l"])
			var r3 := float(h["r"])
			var pts := PackedVector2Array()
			var x3 := l
			while x3 <= r3:
				pts.append(Vector2(x3, cy + sin(x3 * 0.06 + _t * 8.0) * band.size.y * 0.3))
				x3 += 8.0
			if pts.size() >= 2:
				draw_polyline(pts, Color("#2f5a22"), 9.0)
				draw_polyline(pts, Color("#4f8a3a"), 5.0)
				for i in range(0, pts.size(), 4):
					draw_circle(pts[i] + Vector2(0, -5), 3.0, Color("#7ccf5a"))
		"spore":
			var k2 := clampf(float(h["t"]) / maxf(float(h["max"]), 0.01), 0.0, 1.0)
			var rr := float(h["r"])
			for i in 7:
				var a := _t * 0.8 + i * TAU / 7.0
				var pp: Vector2 = h["pos"] + Vector2(cos(a), sin(a * 1.3)) * rr * 0.55
				draw_circle(pp, rr * 0.45, Color(0.6, 0.85, 0.3, 0.16 * minf(1.0, k2 * 3.0)))
			draw_circle(h["pos"], rr, Color(0.55, 0.8, 0.25, 0.12 * minf(1.0, k2 * 3.0)))
			draw_arc(h["pos"], rr, 0, TAU, 28, Color(0.7, 1, 0.4, 0.35), 1.5)


func _draw_seed(pr: Dictionary) -> void:
	var pos: Vector2 = pr["pos"]
	draw_set_transform(pos, float(pr["age"]) * 8.0, Vector2.ONE)
	draw_colored_polygon(PackedVector2Array([Vector2(0, -7), Vector2(5, 0), Vector2(0, 7), Vector2(-5, 0)]), Color("#8a6a3a"))
	draw_circle(Vector2.ZERO, 2.5, Color(1, 0.7, 0.3))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_fx(e: Dictionary) -> void:
	var k := float(e["t"]) / float(e["life"])
	var pos: Vector2 = e["pos"]
	match String(e["kind"]):
		"cleanse":
			var r := float(e["r"]) * (0.3 + 0.7 * k)
			draw_circle(pos, r, Color(1, 0.75, 0.35, 0.25 * (1.0 - k)))
			draw_arc(pos, r, 0, TAU, 36, Color(1, 0.9, 0.5, 0.9 * (1.0 - k)), 3.0)
			for i in 10:
				var a := i * TAU / 10.0
				draw_circle(pos + Vector2(cos(a), sin(a)) * r * 0.8, 3.0 * (1.0 - k), Color(1, 0.95, 0.6))
		"slam":
			draw_arc(pos, 30.0 + 120.0 * k, PI, TAU, 24, Color(1, 0.75, 0.35, 0.8 * (1.0 - k)), 4.0)
		"dirt":
			var nb := 14 if e.get("big", false) else 8
			for i in nb:
				var a4 := PI + PI * (float(i) + 0.5) / float(nb)
				var sp4 := (160.0 if e.get("big", false) else 90.0) * k
				var dp := pos + Vector2(cos(a4) * sp4, sin(a4) * sp4 + 160.0 * k * k)
				draw_circle(dp, 4.0 * (1.0 - k) + 1.0, Color(0.45, 0.32, 0.2, 1.0 - k))
		"burn":
			for i in 8:
				var a2 := i * TAU / 8.0
				draw_circle(pos + Vector2(cos(a2), sin(a2)) * 30.0 * k, 5.0 * (1.0 - k), Color(1, 0.55, 0.15, 0.9))
		"victory":
			for i in 16:
				var a3 := i * TAU / 16.0 + k * 2.0
				draw_line(pos, pos + Vector2(cos(a3), sin(a3)) * (40.0 + 260.0 * k), Color(1, 0.85, 0.4, 0.5 * (1.0 - k)), 3.0)
		"stars":
			for i in 3:
				var a4 := _t * 6.0 + i * TAU / 3.0
				_txt(pos + Vector2(cos(a4) * 20.0, sin(a4) * 6.0), "*", 16, Color(1, 1, 0.5, 1.0 - k))


func _draw_prompt() -> void:
	var p: PlayerState = sim.players.get(pid)
	if p == null or p.dead:
		return
	var what := sim.campaign.interactable(p)
	var txt := ""
	match what:
		"guide":
			txt = "E: Talk"
		"lore_stone":
			txt = "E: Touch the Root Stone"
		"boss_seal":
			txt = "E: Wake the Guardian"
	if txt != "":
		_txt(p.pos + Vector2(p.size.x * 0.5, -14), txt, 12, Color(1, 0.95, 0.6))


func _txt(pos: Vector2, text: String, size: int, col: Color) -> void:
	var font := ThemeDB.fallback_font
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string_outline(font, pos - Vector2(w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 3, Color(0, 0, 0, col.a))
	draw_string(font, pos - Vector2(w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


## Step 4d: the Guardian phases through walls and can be deep in the dark, so its
## eyes are drawn above the light layer and always show where it is.
func _draw_boss_eyes() -> void:
	var b = sim.campaign.boss
	var c: CreatureState = b.boss()
	if c == null or c.abil.has("hidden"):
		return
	var sc := float(c.def().get("art", {}).get("draw_scale", 1.0))
	var f := float(c.facing)
	var k := 0.6 + 0.4 * sin(_t * 4.0)
	var inside := sim.world.is_solid(floori(c.center().x / 16.0), floori(c.center().y / 16.0))
	for ex in [4.5, 12.5]:
		var ep := c.center() + Vector2(ex * f * sc, -48.0 * sc)
		draw_circle(ep, 7.0 * k, Color(1, 0.75, 0.3, 0.25))
		draw_rect(Rect2(ep.x - 2.5 * sc, ep.y - 1.5 * sc, 5.0 * sc, 3.0 * sc), Color(1, 0.85, 0.45, 0.9 if inside else 0.55))
	if inside:
		# Inside the ground: a faint outline so you can track it through the wall.
		draw_rect(b.core_rect(c), Color(1, 0.7, 0.3, 0.25 + 0.15 * k), false, 2.0)


## Step 4d: a living Blight Heart beats (dark violet aura + ring) so it reads as a
## creature-like thing to burn, not as ore to mine.
func _draw_hearts() -> void:
	for h in sim.campaign.blight.living_hearts():
		var c: Vector2 = sim.campaign.blight.heart_px(h)
		var beat := pow(maxf(0.0, sin(_t * 3.2 + float(h["x"]))), 6.0)
		draw_circle(c, 22.0 + 6.0 * beat, Color(0.45, 0.25, 0.6, 0.16 + 0.12 * beat))
		draw_arc(c, 12.0 + 4.0 * beat, 0, TAU, 24, Color(0.75, 0.45, 1.0, 0.5 + 0.4 * beat), 2.0)

class_name BossArt
extends RefCounted
## Placeholder drawings for the Grove Guardian and its Sapling (step 4b; real pixel
## art in step 6). Same contract as CreatureArt: drawn around the box centre, facing
## right, already transformed. `s` carries mode (windup, attack, exposed, roar,
## intro, staggered), act (attack id) and abil.phase (0..2).


static func _c(colors: Dictionary, key: String, flash: float) -> Color:
	return Color(String(colors.get(key, "#ff00ff"))).lerp(Color.WHITE, clampf(flash * 4.0, 0.0, 0.85))


static func _poly(ci: CanvasItem, pts: Array, col: Color) -> void:
	ci.draw_colored_polygon(PackedVector2Array(pts), col)


static func guardian(ci: CanvasItem, col: Dictionary, s: Dictionary) -> void:
	var fl: float = s.get("flash", 0.0)
	var t: float = s.get("t", 0.0)
	var mode: String = s.get("mode", "")
	var act: String = s.get("act", "")
	var ph: int = int(s.get("abil", {}).get("phase", 0))
	var bark := _c(col, "bark", fl)
	var dark := _c(col, "dark", fl)
	var moss := _c(col, "moss", fl)
	var glow := Color(String(col.get("glow", "#ffb040")))
	var eye := Color(String(col.get("eye", "#ffd27a")))
	var breathe := sin(t * 2.0) * 1.5
	var kneel := 14.0 if mode == "exposed" or mode == "staggered" else 0.0
	var rise := 0.0
	if mode == "intro":
		rise = clampf(1.0 - fposmod(t, 10.0) * 0.6, 0.0, 1.0) * 40.0
	var y0 := kneel + rise
	# Step 4d: it floats, so the legs are a skirt of trailing roots that sway and
	# stream behind it when it moves fast (it passes through the ground and walls).
	var vel: Vector2 = s.get("vel", Vector2.ZERO)
	var drag := Vector2(clampf(-vel.x * 0.04, -16.0, 16.0), clampf(-vel.y * 0.03, -10.0, 8.0))
	for i in 7:
		var rx := -30.0 + i * 10.0
		var sway := sin(t * 2.4 + i * 1.3) * 4.0
		var a0 := Vector2(rx, 30 + y0)
		var a1 := Vector2(rx + sway * 0.5 + drag.x * 0.5, 42 + y0 + drag.y * 0.5)
		var a2 := Vector2(rx + sway + drag.x, 54 + (i % 3) * 3 + drag.y)
		ci.draw_polyline(PackedVector2Array([a0, a1, a2]), dark, 5.0 - (i % 2))
		ci.draw_circle(a2, 1.6, Color(glow.r, glow.g, glow.b, 0.5) if ph >= 1 else dark)
	# Trunk body.
	var top := -34.0 + y0 + breathe
	_poly(ci, [Vector2(-34, 34 + y0), Vector2(-38, -4 + y0), Vector2(-28, top), Vector2(26, top), Vector2(36, -4 + y0), Vector2(32, 34 + y0)], bark)
	for i in 5:
		var x := -26.0 + i * 12.0
		ci.draw_line(Vector2(x, top + 6), Vector2(x + sin(i * 1.7) * 4.0, 30 + y0), dark, 2.0)
	# Amber cracks (phase 2+: some, phase 3: blazing) and the heart.
	var heart_on := ph >= 1 or mode == "exposed" or mode == "staggered"
	var pulse := 0.55 + 0.45 * sin(t * (6.0 if ph >= 2 else 3.0))
	if ph >= 1:
		var cracks := [[Vector2(-20, -10), Vector2(-12, 2), Vector2(-16, 14)], [Vector2(14, -18), Vector2(8, -4), Vector2(16, 10), Vector2(10, 24)]]
		if ph >= 2:
			cracks += [[Vector2(-30, 4), Vector2(-22, 18), Vector2(-28, 28)], [Vector2(22, -6), Vector2(30, 6)], [Vector2(-6, -26), Vector2(0, -14)]]
		for cr in cracks:
			var pts := PackedVector2Array()
			for v in cr:
				pts.append(v + Vector2(0, y0))
			ci.draw_polyline(pts, Color(glow.r, glow.g, glow.b, 0.5 + 0.5 * pulse), 3.0 if ph >= 2 else 2.0)
	if heart_on:
		var hr := 9.0 if mode == "exposed" else 6.0
		ci.draw_circle(Vector2(0, 2 + y0), hr + 5.0 * pulse, Color(glow.r, glow.g, glow.b, 0.25))
		ci.draw_circle(Vector2(0, 2 + y0), hr, glow)
		ci.draw_circle(Vector2(-2, 0 + y0), hr * 0.4, Color(1, 0.95, 0.75))
	# Moss mantle over the shoulders.
	_poly(ci, [Vector2(-40, -10 + y0), Vector2(-30, top - 6), Vector2(-8, top - 10), Vector2(14, top - 9), Vector2(34, top - 4), Vector2(40, -8 + y0), Vector2(26, -2 + y0), Vector2(8, top + 8), Vector2(-16, top + 10), Vector2(-30, -2 + y0)], moss)
	for i in 6:
		var mx := -34.0 + i * 13.0
		ci.draw_line(Vector2(mx, -6 + y0), Vector2(mx + 2, 4 + y0 + sin(t * 2.0 + i) * 2.0), moss.darkened(0.2), 2.0)
	# Arms: pose depends on the attack being wound up.
	var wind := mode == "windup"
	var arm_r_end := Vector2(46, 26 + y0)
	var arm_l_end := Vector2(-46, 26 + y0)
	if wind and act == "root_slam":
		arm_r_end = Vector2(30, -62 + y0)
		arm_l_end = Vector2(-28, -60 + y0)
	elif mode == "attack" and act == "root_slam":
		arm_r_end = Vector2(44, 50)
		arm_l_end = Vector2(-44, 50)
	elif wind and (act == "summon" or act == "root_eruption"):
		arm_r_end = Vector2(58, -30 + y0)
		arm_l_end = Vector2(-58, -30 + y0)
	elif wind and act == "vine_sweep":
		arm_r_end = Vector2(64, 4 + y0)
		arm_l_end = Vector2(-20, 30 + y0)
	elif wind and act == "seed_volley":
		arm_r_end = Vector2(40, -40 + y0)
	elif mode == "roar":
		arm_r_end = Vector2(60, -44 + y0)
		arm_l_end = Vector2(-60, -44 + y0)
	elif mode == "exposed" or mode == "staggered":
		arm_r_end = Vector2(40, 48)
		arm_l_end = Vector2(-40, 48)
	elif act == "charge":
		arm_r_end = Vector2(62, -6 + y0)  # rams head-first, arms forward
		arm_l_end = Vector2(56, 10 + y0)
	elif wind and act == "burrow":
		arm_r_end = Vector2(30, 56)
		arm_l_end = Vector2(-30, 56)
	for side in [[Vector2(30, -18 + y0), arm_r_end], [Vector2(-30, -18 + y0), arm_l_end]]:
		var a: Vector2 = side[0]
		var b: Vector2 = side[1]
		var mid := (a + b) * 0.5 + Vector2(0, -6)
		ci.draw_polyline(PackedVector2Array([a, mid, b]), dark, 13.0)
		ci.draw_polyline(PackedVector2Array([a, mid, b]), bark, 9.0)
		for k in 3:
			var ang := -0.7 + k * 0.7
			ci.draw_line(b, b + Vector2(cos(ang + (b - mid).angle()), sin(ang + (b - mid).angle())) * 10.0, dark, 3.0)
		if wind:
			ci.draw_circle(b, 6.0 + 3.0 * pulse, Color(glow.r, glow.g, glow.b, 0.55))
	# Head with a branch crown.
	var hy := top - 16.0
	_poly(ci, [Vector2(-14, top + 2), Vector2(-16, hy), Vector2(-6, hy - 8), Vector2(10, hy - 8), Vector2(18, hy), Vector2(16, top + 2)], bark.darkened(0.08))
	var eye_col := eye if mode != "staggered" else Color(0.6, 0.6, 0.6)
	if wind or mode == "roar" or ph >= 2:
		ci.draw_circle(Vector2(8, hy + 4), 6.0, Color(eye_col.r, eye_col.g, eye_col.b, 0.35))
	ci.draw_rect(Rect2(2, hy + 2, 5, 3), eye_col)
	ci.draw_rect(Rect2(10, hy + 2, 5, 3), eye_col)
	if mode == "roar" or (wind and act == "summon"):
		ci.draw_rect(Rect2(2, hy + 9, 12, 5), Color(0.08, 0.05, 0.02))
	for b2 in [[Vector2(-10, hy - 6), Vector2(-24, hy - 26)], [Vector2(-2, hy - 8), Vector2(-4, hy - 32)], [Vector2(8, hy - 8), Vector2(18, hy - 30)], [Vector2(14, hy - 4), Vector2(30, hy - 18)]]:
		ci.draw_line(b2[0], b2[1], dark, 4.0)
		ci.draw_circle(b2[1], 7.0, moss.lightened(0.05))
		ci.draw_circle(b2[1] + Vector2(4, 2), 5.0, moss)
	if mode == "intro":
		for i in 8:
			var px := -40.0 + i * 11.0
			ci.draw_circle(Vector2(px, 50 - fposmod(t * 40.0 + i * 13.0, 30.0)), 2.5, Color(0.45, 0.33, 0.2))


static func sapling(ci: CanvasItem, col: Dictionary, s: Dictionary) -> void:
	var fl: float = s.get("flash", 0.0)
	var t: float = s.get("t", 0.0)
	var bark := _c(col, "bark", fl)
	var moss := _c(col, "moss", fl)
	var glow := Color(String(col.get("glow", "#ffc060")))
	var eye := Color(String(col.get("eye", "#fff0b0")))
	var w := sin(t * 10.0) * 2.0 if absf(float(s.get("vel", Vector2.ZERO).x)) > 5.0 else 0.0
	ci.draw_line(Vector2(-5, 8), Vector2(-7 + w, 15), bark.darkened(0.3), 3.0)
	ci.draw_line(Vector2(5, 8), Vector2(7 - w, 15), bark.darkened(0.3), 3.0)
	_poly(ci, [Vector2(-8, 9), Vector2(-9, -4), Vector2(-5, -10), Vector2(6, -10), Vector2(9, -4), Vector2(8, 9)], bark)
	ci.draw_circle(Vector2(0, 2), 2.5 + 0.8 * sin(t * 4.0), glow)
	ci.draw_rect(Rect2(1, -7, 2, 2), eye)
	ci.draw_rect(Rect2(5, -7, 2, 2), eye)
	ci.draw_line(Vector2(-3, -10), Vector2(-7, -15), bark, 2.0)
	ci.draw_line(Vector2(3, -10), Vector2(6, -16), bark, 2.0)
	ci.draw_circle(Vector2(-7, -16), 4.5, moss)
	ci.draw_circle(Vector2(6, -17), 5.0, moss.lightened(0.08))
	ci.draw_circle(Vector2(0, -14), 4.0, moss)
	if s.get("shield", false):
		var pulse := 0.55 + 0.25 * sin(t * 8.0)
		ci.draw_arc(Vector2(0, 0), 26.0, 0.0, TAU, 32, Color(1.0, 0.8, 0.4, pulse), 2.5)
		ci.draw_circle(Vector2(0, 0), 26.0, Color(0.9, 0.7, 0.3, 0.12))

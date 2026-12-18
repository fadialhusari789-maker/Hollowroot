class_name CreatureArt
extends RefCounted
## Placeholder creature drawings made from primitives (real pixel art arrives in
## step 6). Pure functions: draw(canvas_item, def.art, ...) at the creature's box
## centre. The look (kind + colours) is DATA in creatures.json.


static func _c(colors: Dictionary, key: String, flash: float) -> Color:
	var col := Color(String(colors.get(key, "#ff00ff")))
	return col.lerp(Color.WHITE, clampf(flash * 4.0, 0.0, 0.85))


## `s` = state of the animation: {t, vel, on_ground, mode, flash, facing, scale,
## pose, pose_p (0..1 progress of the idle quirk / reaction pose), act, shield, ridden}
static func draw(ci: CanvasItem, art: Dictionary, s: Dictionary, pos: Vector2 = Vector2.ZERO) -> void:
	var colors: Dictionary = art.get("colors", {})
	var sprite := _sprite_for(s)
	var sc := float(s.get("scale", 1.0)) * (float(art.get("sprite_scale", 1.0)) if sprite.has("tex") else float(art.get("draw_scale", 1.0)))  # draw_scale: big bosses reuse small drawings
	if sc <= 0.01:
		return
	var f := float(s.get("facing", 1))
	var off := Vector2.ZERO
	var rot := 0.0
	var sx := 1.0
	var sy := 1.0
	var pp := float(s.get("pose_p", 0.0))
	var arc := sin(pp * PI)
	match String(s.get("pose", "")):
		"shake":
			off.x = sin(float(s["t"]) * 55.0) * 1.6 * arc
		"spin":
			rot = pp * TAU * 2.0
		"hop":
			off.y = -absf(sin(pp * PI * 3.0)) * 8.0
		"flip":
			rot = PI * minf(1.0, arc * 2.2)
			off.y = -3.0 * arc
		"squash":
			var q := sin(pp * PI * 4.0) * arc
			sx = 1.0 + 0.2 * q
			sy = 1.0 - 0.2 * q
		"tilt":
			rot = 0.35 * arc
		"sink":
			off.y = 7.0 * arc
			sy = 1.0 - 0.45 * arc
		"loop":
			off = Vector2(cos(pp * TAU) * 10.0 - 10.0, sin(pp * TAU) * 10.0)
		"nap":
			rot = 0.12 * arc
			off.y = 2.0 * arc
		"react":
			off.y = -4.0 * arc
			sx = 1.0 + 0.15 * arc
			sy = 1.0 - 0.15 * arc
		"dizzy":
			rot = sin(float(s["t"]) * 12.0) * 0.18
	ci.draw_set_transform(pos + off, rot * f, Vector2(f * sc * sx, sc * sy))
	if sprite.has("tex"):
		_draw_sprite(ci, sprite, s)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	match art.get("kind", "blob"):
		"fox":
			_fox(ci, colors, s)
		"blob":
			_blob(ci, colors, s)
		"bat":
			_bat(ci, colors, s)
		"biped":
			_biped(ci, colors, s)
		"crawler":
			_crawler(ci, colors, s)
		"mole":
			_mole(ci, colors, s)
		"moth":
			_moth(ci, colors, s)
		"elk":
			_elk(ci, colors, s)
		"root_crawler":
			_root_crawler(ci, colors, s)
		"boar":
			_boar(ci, colors, s)
		"toad":
			_toad(ci, colors, s)
		"crystal_bat":
			_crystal_bat(ci, colors, s)
		"guardian":
			BossArt.guardian(ci, colors, s)
		"sapling":
			BossArt.sapling(ci, colors, s)
		_:
			ci.draw_rect(Rect2(-8, -8, 16, 16), Color.MAGENTA)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func _ellipse(ci: CanvasItem, c: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 18:
		var a := TAU * float(i) / 18.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	ci.draw_colored_polygon(pts, col)


static func _mole(ci: CanvasItem, col: Dictionary, s: Dictionary) -> void:
	var fl: float = s["flash"]
	var body := _c(col, "body", fl)
	var dark := _c(col, "dark", fl)
	var w := _walk(s)
	var digging: bool = s.get("act", "") == "dig"
	var t: float = s["t"]
	var lean := sin(t * 30.0) * 1.5 if digging else 0.0
	for i in 2:
		ci.draw_rect(Rect2(-6 + i * 9 + w * 2 * (1 if i == 0 else -1), 3, 4, 4), dark)
	_ellipse(ci, Vector2(-1, 0 + lean), 10.0, 6.0, body)
	_ellipse(ci, Vector2(-1, 2 + lean), 7.0, 3.5, _c(col, "belly", fl))
	ci.draw_rect(Rect2(6, -3 + lean, 6, 6), body)
	ci.draw_rect(Rect2(11, -1 + lean, 4, 3), _c(col, "nose", fl))
	ci.draw_rect(Rect2(8, -2 + lean, 1.5, 1.5), Color("#111111"))
	# Big digging claws.
	var cl := sin(t * 28.0) * 2.0 if digging else 0.0
	for i in 2:
		ci.draw_rect(Rect2(8 + i * 3 + cl, 3 + i, 5, 2), _c(col, "claw", fl))
	if digging:
		for i in 4:
			var ph := fposmod(t * 6.0 + i * 0.25, 1.0)
			ci.draw_rect(Rect2(10 + ph * 10, -2 + i * 2 - ph * 10, 2, 2), dark)


static func _moth(ci: CanvasItem, col: Dictionary, s: Dictionary) -> void:
	var fl: float = s["flash"]
	var t: float = s["t"]
	var flap := sin(t * 18.0)
	var glow := _c(col, "glow", fl)
	var pulse := 0.5 + 0.5 * sin(t * 3.0)
	var flare: bool = s.get("act", "") == "flare"
	for i in 3:
		var r := 16.0 + i * 8.0 + (10.0 if flare else 0.0)
		ci.draw_circle(Vector2.ZERO, r, Color(glow.r, glow.g, glow.b, (0.10 - i * 0.025) * (0.7 + 0.3 * pulse) * (2.0 if flare else 1.0)))
	var wing := _c(col, "wing", fl)
	for side in [-1.0, 1.0]:
		ci.draw_colored_polygon(PackedVector2Array([Vector2(side * 1, -1), Vector2(side * 9, -9 + flap * 2.5), Vector2(side * 13, -3 + flap * 4), Vector2(side * 9, 3 + flap * 2), Vector2(side * 2, 2)]), Color(wing.r, wing.g, wing.b, 0.85))
		ci.draw_polyline(PackedVector2Array([Vector2(side * 1, -1), Vector2(side * 9, -9 + flap * 2.5), Vector2(side * 13, -3 + flap * 4), Vector2(side * 9, 3 + flap * 2)]), _c(col, "wing_edge", fl), 1.0)
	_ellipse(ci, Vector2(0, 1), 2.6, 5.0, _c(col, "body", fl))
	ci.draw_line(Vector2(-1, -4), Vector2(-4, -9), _c(col, "dark", fl), 1.0)
	ci.draw_line(Vector2(1, -4), Vector2(4, -9), _c(col, "dark", fl), 1.0)
	ci.draw_circle(Vector2(-4, -9), 1.2, glow)
	ci.draw_circle(Vector2(4, -9), 1.2, glow)
	ci.draw_rect(Rect2(-1.5, -3, 1, 1), Color("#111111"))
	ci.draw_rect(Rect2(0.5, -3, 1, 1), Color("#111111"))


static func _elk(ci: CanvasItem, col: Dictionary, s: Dictionary) -> void:
	var fl: float = s["flash"]
	var body := _c(col, "body", fl)
	var dark := _c(col, "dark", fl)
	var w := _walk(s)
	var t: float = s["t"]
	var moving: bool = absf(float(s["vel"].x)) > 8.0
	var bob := absf(sin(t * 14.0)) * 1.2 if moving else 0.0
	# legs (back pair darker)
	for i in 4:
		var lx := -15.0 + i * 8.5
		var sw := w * 4.0 * (1.0 if i % 2 == 0 else -1.0)
		ci.draw_rect(Rect2(lx + sw, 3, 3.2, 14), dark if i % 2 == 0 else body.darkened(0.15))
	ci.draw_rect(Rect2(-19, -8 - bob, 36, 14), body)
	ci.draw_rect(Rect2(-17, 0 - bob, 32, 6), _c(col, "belly", fl))
	# moss on the back
	for i in 5:
		ci.draw_rect(Rect2(-16 + i * 7, -11 - bob - (i % 2) * 2, 7, 4 + (i % 2) * 2), _c(col, "moss", fl))
		ci.draw_rect(Rect2(-14 + i * 7, -9 - bob, 4, 2), _c(col, "moss_dark", fl))
	if s.get("ridden", false):
		ci.draw_rect(Rect2(-6, -11 - bob, 14, 4), Color("#8a3a2a"))
	# neck + head (lowers when grazing: the tilt pose handles the body, head dips too)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(12, -8 - bob), Vector2(19, -18 - bob), Vector2(23, -15 - bob), Vector2(17, -2 - bob)]), body)
	ci.draw_rect(Rect2(19, -21 - bob, 10, 7), body)
	ci.draw_rect(Rect2(27, -19 - bob, 3, 4), _c(col, "belly", fl))
	ci.draw_rect(Rect2(24, -20 - bob, 2, 2), Color("#111111"))
	# antlers with moss
	var an := _c(col, "antler", fl)
	ci.draw_line(Vector2(21, -21 - bob), Vector2(19, -29 - bob), an, 2.0)
	ci.draw_line(Vector2(19, -26 - bob), Vector2(15, -29 - bob), an, 1.5)
	ci.draw_line(Vector2(19, -29 - bob), Vector2(22, -33 - bob), an, 1.5)
	ci.draw_line(Vector2(25, -21 - bob), Vector2(27, -29 - bob), an, 2.0)
	ci.draw_line(Vector2(27, -26 - bob), Vector2(31, -29 - bob), an, 1.5)
	ci.draw_rect(Rect2(17, -30 - bob, 4, 2), _c(col, "moss", fl))
	ci.draw_rect(Rect2(-22, -6 - bob, 4, 5), body)


static func _root_crawler(ci: CanvasItem, col: Dictionary, s: Dictionary) -> void:
	var fl: float = s["flash"]
	var body := _c(col, "body", fl)
	var dark := _c(col, "dark", fl)
	var w := _walk(s)
	var root := _c(col, "root", fl)
	for i in 5:
		var lx := -12.0 + i * 6.0
		var sw := w * 3.0 * (1.0 if i % 2 == 0 else -1.0)
		ci.draw_line(Vector2(lx, 2), Vector2(lx + 2 + sw, 8), root, 1.8)
		ci.draw_line(Vector2(lx + 2 + sw, 8), Vector2(lx + 4 + sw, 8.5), root, 1.2)
	_ellipse(ci, Vector2(-2, -1), 14.0, 7.0, body)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-14, -1), Vector2(-9, -9), Vector2(3, -10), Vector2(10, -2)]), _c(col, "shell", fl))
	for i in 3:
		ci.draw_line(Vector2(-10 + i * 6, -8 + i), Vector2(-8 + i * 6, -1), dark, 1.2)
	# little sprout on top
	ci.draw_line(Vector2(-2, -10), Vector2(-3, -15), root, 1.5)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-3, -15), Vector2(-8, -17), Vector2(-4, -13)]), root)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-3, -15), Vector2(2, -18), Vector2(0, -13)]), root)
	ci.draw_rect(Rect2(10, -4, 6, 7), dark)
	ci.draw_line(Vector2(13, -4), Vector2(14, -8), dark, 1.0)
	ci.draw_circle(Vector2(14, -8), 1.6, _c(col, "eye", fl))
	ci.draw_rect(Rect2(14, -1, 3, 2), body.darkened(0.3))


static func _boar(ci: CanvasItem, col: Dictionary, s: Dictionary) -> void:
	var fl: float = s["flash"]
	var body := _c(col, "body", fl)
	var dark := _c(col, "dark", fl)
	var w := _walk(s)
	var t: float = s["t"]
	var charging: bool = s.get("act", "") == "charge" or s.get("mode", "") == "dash"
	var lean := 2.0 if charging else 0.0
	for i in 4:
		var lx := -13.0 + i * 8.0
		var sw := (w * 3.0 + (sin(t * 30.0) * 3.0 if charging else 0.0)) * (1.0 if i % 2 == 0 else -1.0)
		ci.draw_rect(Rect2(lx + sw, 5, 4, 8), dark if i % 2 == 0 else body.darkened(0.2))
	ci.draw_rect(Rect2(-17, -7 + lean, 30, 15), body)
	# Shell on the back.
	var shell := _c(col, "shell", fl)
	var sd := _c(col, "shell_dark", fl)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-18, -4 + lean), Vector2(-14, -14), Vector2(-2, -17), Vector2(9, -13), Vector2(12, -5 + lean)]), shell)
	for i in 3:
		ci.draw_line(Vector2(-12 + i * 7, -14 + abs(i - 1) * 2), Vector2(-12 + i * 7 + 1, -5 + lean), sd, 1.5)
	ci.draw_polyline(PackedVector2Array([Vector2(-18, -4 + lean), Vector2(-14, -14), Vector2(-2, -17), Vector2(9, -13), Vector2(12, -5 + lean)]), sd, 1.5)
	# Head.
	ci.draw_rect(Rect2(11, -4 + lean, 10, 11), body)
	ci.draw_rect(Rect2(19, 0 + lean, 6, 6), _c(col, "snout", fl))
	ci.draw_rect(Rect2(21, 1 + lean, 1.5, 2), dark)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(19, 6 + lean), Vector2(25, 4 + lean), Vector2(23, 10 + lean)]), _c(col, "tusk", fl))
	ci.draw_rect(Rect2(15, -2 + lean, 2, 2), Color("#111111"))
	ci.draw_colored_polygon(PackedVector2Array([Vector2(12, -4 + lean), Vector2(14, -9 + lean), Vector2(17, -4 + lean)]), body)
	if s.get("shield", false):
		var pulse := 0.55 + 0.25 * sin(t * 8.0)
		ci.draw_arc(Vector2(2, -2), 30.0, 0.0, TAU, 36, Color(0.5, 0.95, 1.0, pulse), 2.5)
		ci.draw_circle(Vector2(2, -2), 30.0, Color(0.4, 0.85, 1.0, 0.12))


static func _toad(ci: CanvasItem, col: Dictionary, s: Dictionary) -> void:
	var fl: float = s["flash"]
	var body := _c(col, "body", fl)
	var dark := _c(col, "dark", fl)
	var vy: float = s["vel"].y
	var stretch := clampf(-vy / 500.0, -0.2, 0.3)
	var t: float = s["t"]
	var squish: bool = s.get("act", "") == "squish" or s.get("act", "") == "puff"
	var sq := 0.7 if s.get("act", "") == "squish" else 1.0
	# back legs
	ci.draw_rect(Rect2(-12, 4, 7, 4), dark)
	ci.draw_rect(Rect2(6, 6, 6, 3), dark)
	_ellipse(ci, Vector2(0, 0), 12.0 * (1.0 - stretch * 0.5), 8.0 * (1.0 + stretch) * sq, body)
	_ellipse(ci, Vector2(1, 3), 8.0, 4.5 * sq, _c(col, "belly", fl))
	for sp in [Vector2(-5, -3), Vector2(1, -5), Vector2(-1, 0)]:
		ci.draw_circle(sp, 1.7, _c(col, "spot", fl))
	# eyes
	ci.draw_circle(Vector2(6, -8 * sq), 3.2, body)
	ci.draw_circle(Vector2(-1, -8 * sq), 3.2, body)
	ci.draw_circle(Vector2(6.5, -8 * sq), 1.8, _c(col, "eye", fl))
	ci.draw_circle(Vector2(-0.5, -8 * sq), 1.8, _c(col, "eye", fl))
	ci.draw_rect(Rect2(6.5, -9 * sq, 1, 2), Color("#111111"))
	ci.draw_rect(Rect2(-0.5, -9 * sq, 1, 2), Color("#111111"))
	ci.draw_line(Vector2(1, 1), Vector2(11, 0), dark, 1.2)
	ci.draw_rect(Rect2(8, 6, 6, 3), dark)
	if squish:
		for i in 6:
			var a := TAU * float(i) / 6.0 + t * 3.0
			ci.draw_circle(Vector2(cos(a) * 14.0, sin(a) * 9.0 - 2.0), 2.0, Color(_c(col, "spore", 0.0), 0.8))


static func _crystal_bat(ci: CanvasItem, col: Dictionary, s: Dictionary) -> void:
	var fl: float = s["flash"]
	var t: float = s["t"]
	var flap := sin(t * 20.0) * 6.0
	var wing := _c(col, "wing", fl)
	var cr := _c(col, "crystal", fl)
	var sense: bool = s.get("act", "") == "ping"
	if sense:
		ci.draw_arc(Vector2.ZERO, 14.0 + fposmod(t * 40.0, 24.0), 0.0, TAU, 28, Color(cr.r, cr.g, cr.b, 0.5), 1.5)
	for side in [-1.0, 1.0]:
		ci.draw_colored_polygon(PackedVector2Array([Vector2(side * 2, -1), Vector2(side * 12, -5 + flap), Vector2(side * 10, 0 + flap * 0.4), Vector2(side * 6, 4 + flap * 0.2), Vector2(side * 3, 3)]), wing)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(side * 8, -3 + flap * 0.9), Vector2(side * 11, -8 + flap), Vector2(side * 13, -5 + flap), Vector2(side * 11, -1 + flap * 0.9)]), cr)
	ci.draw_circle(Vector2.ZERO, 5.0, _c(col, "body", fl))
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-4, -3), Vector2(-3, -9), Vector2(-1, -4)]), cr)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(1, -4), Vector2(3, -9), Vector2(4, -3)]), cr)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-1, 4), Vector2(0, 8), Vector2(1, 4)]), cr)
	ci.draw_rect(Rect2(-3, -1, 2, 2), _c(col, "eye", fl))
	ci.draw_rect(Rect2(1, -1, 2, 2), _c(col, "eye", fl))
	var glint := 0.5 + 0.5 * sin(t * 5.0)
	ci.draw_circle(Vector2(-2, -7), 1.2, Color(1, 1, 1, glint))


static func _walk(s: Dictionary) -> float:
	var moving: bool = absf(float(s["vel"].x)) > 8.0 and s.get("on_ground", true)
	return sin(float(s["t"]) * 14.0) if moving else 0.0


static func _fox(ci: CanvasItem, col: Dictionary, s: Dictionary) -> void:
	var fl: float = s["flash"]
	var body := _c(col, "body", fl)
	var belly := _c(col, "belly", fl)
	var dark := _c(col, "dark", fl)
	var w := _walk(s)
	var t: float = s["t"]
	var windup: bool = s["mode"] == "windup" or s.get("act", "") == "breath" or s.get("act", "") == "bite"
	# Tail
	var wag := sin(t * 6.0) * 2.0
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-8, -3), Vector2(-17, -9 + wag), Vector2(-21, -4 + wag), Vector2(-14, 2), Vector2(-8, 3)]), body)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-17, -9 + wag), Vector2(-21, -4 + wag), Vector2(-19, -2 + wag), Vector2(-15, -7 + wag)]), _c(col, "tail_tip", fl))
	# Legs
	for i in 4:
		var lx := -9.0 + i * 5.0
		var off := w * 2.5 * (1.0 if i % 2 == 0 else -1.0)
		ci.draw_rect(Rect2(lx + off, 3, 3, 6), dark)
	# Body + belly
	ci.draw_rect(Rect2(-10, -5, 19, 10), body)
	ci.draw_rect(Rect2(-7, 1, 14, 4), belly)
	# Head
	ci.draw_rect(Rect2(6, -9, 9, 9), body)
	ci.draw_rect(Rect2(13, -4, 5, 4), belly)
	ci.draw_rect(Rect2(16, -4, 2, 2), dark)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(7, -9), Vector2(8, -14), Vector2(11, -9)]), body)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(11, -9), Vector2(13, -14), Vector2(14, -9)]), body)
	ci.draw_rect(Rect2(11, -7, 2, 2), Color("#1a1a1a"))
	if windup:
		var r := 3.0 + (sin(t * 30.0) + 1.0) * 1.5
		ci.draw_circle(Vector2(19, -2), r + 2.0, Color(1, 0.55, 0.1, 0.45))
		ci.draw_circle(Vector2(19, -2), r, Color(1, 0.85, 0.3, 0.9))


static func _blob(ci: CanvasItem, col: Dictionary, s: Dictionary) -> void:
	var fl: float = s["flash"]
	var vy: float = s["vel"].y
	var sy := 1.0 + clampf(-vy / 400.0, -0.25, 0.3)
	var sx := 1.0 / sy
	var body := _c(col, "body", fl)
	var pts := PackedVector2Array()
	for i in 17:
		var a := PI + PI * float(i) / 16.0
		pts.append(Vector2(cos(a) * 12.0 * sx, 8.0 + sin(a) * 15.0 * sy))
	ci.draw_colored_polygon(pts, body)
	ci.draw_polyline(pts, _c(col, "dark", fl), 1.5)
	ci.draw_rect(Rect2(-6 * sx, -3.0 * sy, 4, 3), _c(col, "shine", fl))
	ci.draw_rect(Rect2(-5, 0, 3, 4), Color("#17301c"))
	ci.draw_rect(Rect2(3, 0, 3, 4), Color("#17301c"))
	ci.draw_rect(Rect2(-4, 0, 1, 2), Color.WHITE)
	ci.draw_rect(Rect2(4, 0, 1, 2), Color.WHITE)


static func _bat(ci: CanvasItem, col: Dictionary, s: Dictionary) -> void:
	var fl: float = s["flash"]
	var flap := sin(float(s["t"]) * 22.0) * 7.0
	var wing := _c(col, "wing", fl)
	for side in [-1.0, 1.0]:
		ci.draw_colored_polygon(PackedVector2Array([Vector2(side * 2, -1), Vector2(side * 14, -5 + flap), Vector2(side * 11, 1 + flap * 0.4), Vector2(side * 7, 4 + flap * 0.2), Vector2(side * 3, 3)]), wing)
	ci.draw_circle(Vector2(0, 0), 5.0, _c(col, "body", fl))
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-4, -3), Vector2(-3, -8), Vector2(-1, -4)]), _c(col, "body", fl))
	ci.draw_colored_polygon(PackedVector2Array([Vector2(1, -4), Vector2(3, -8), Vector2(4, -3)]), _c(col, "body", fl))
	ci.draw_rect(Rect2(-3, -1, 2, 2), _c(col, "eye", fl))
	ci.draw_rect(Rect2(1, -1, 2, 2), _c(col, "eye", fl))


static func _biped(ci: CanvasItem, col: Dictionary, s: Dictionary) -> void:
	var fl: float = s["flash"]
	var body := _c(col, "body", fl)
	var dark := _c(col, "dark", fl)
	var w := _walk(s)
	var hh := 20.0
	ci.draw_rect(Rect2(-5 + w * 3, hh - 14, 4, 14), dark)
	ci.draw_rect(Rect2(1 - w * 3, hh - 14, 4, 14), dark)
	ci.draw_rect(Rect2(-6, -hh + 12, 12, 14), body)
	ci.draw_rect(Rect2(-5, -hh, 10, 12), body.lightened(0.08))
	ci.draw_rect(Rect2(-3, -hh + 4, 2, 2), _c(col, "eye", fl))
	ci.draw_rect(Rect2(1, -hh + 4, 2, 2), _c(col, "eye", fl))
	# Arms stretched forward, zombie style.
	ci.draw_rect(Rect2(4, -hh + 13, 12, 4), dark)
	ci.draw_rect(Rect2(2, -hh + 17, 12, 4), dark)


static func _crawler(ci: CanvasItem, col: Dictionary, s: Dictionary) -> void:
	var fl: float = s["flash"]
	var body := _c(col, "body", fl)
	var dark := _c(col, "dark", fl)
	var w := _walk(s)
	for i in 3:
		var lx := -9.0 + i * 8.0
		ci.draw_line(Vector2(lx, 2), Vector2(lx + 3 + w * 3 * (1 if i % 2 == 0 else -1), 8), dark, 2.0)
	ci.draw_rect(Rect2(-12, -5, 20, 10), body)
	ci.draw_rect(Rect2(-8, -7, 12, 3), body.lightened(0.15))
	ci.draw_rect(Rect2(8, -4, 6, 8), dark)
	ci.draw_rect(Rect2(11, -2, 2, 2), _c(col, "eye", fl))
	for i in 3:
		ci.draw_rect(Rect2(-9 + i * 6, -5, 2, 10), dark)


# ---- Step 6: sprite sheets (fall back to the code drawings above when a sheet is missing) ----

## s.sprite_id = creature kind, s.variant = rare/hollowed variant id, s.size = hitbox size, s.fly = bool.
static func _sprite_for(s: Dictionary) -> Dictionary:
	var kind := String(s.get("sprite_id", ""))
	if kind == "":
		return {}
	var name := kind
	var variant := String(s.get("variant", ""))
	if variant != "":
		name = kind + "__" + variant
	var path := "res://art/creatures/%s.png" % name
	if kind == "grove_guardian" or kind == "guardian":
		var ph := clampi(int(s.get("abil", {}).get("phase", 0)), 0, 2)
		name = "guardian_p%d" % (ph + 1)
		path = "res://art/boss/%s.png" % name
	var is_boss := path.contains("/boss/")
	# Step 6d: Gemini sheets win when present (data/sprites.json "prefer_gemini"); the older art is the fallback.
	if Sprites.prefer_gemini():
		var gname := name
		var gpath := "res://art/gemini/%s/%s.png" % ["boss" if is_boss else "creatures", gname]
		var ginfo := Sprites.info("gemini_boss" if is_boss else "gemini_creatures", gname)
		if ginfo.is_empty() and variant != "" and not is_boss:
			gname = kind  # no recolour sheet: base Gemini sheet (the code adds sparkles)
			gpath = "res://art/gemini/creatures/%s.png" % gname
			ginfo = Sprites.info("gemini_creatures", gname)
		var gt := Sprites.tex(gpath)
		if gt != null and not ginfo.is_empty():
			return {"tex": gt, "info": ginfo, "boss": is_boss}
	var info := Sprites.info("boss" if is_boss else "creatures", name)
	if info.is_empty() and variant != "":
		# Missing rare variant sheet: use the base sheet (the code adds sparkles).
		name = kind
		path = "res://art/creatures/%s.png" % name
		info = Sprites.info("creatures", name)
	var t := Sprites.tex(path)
	if t == null or info.is_empty():
		return {}
	return {"tex": t, "info": info, "boss": is_boss}


static func _draw_sprite(ci: CanvasItem, sp: Dictionary, s: Dictionary) -> void:
	var info: Dictionary = sp["info"]
	var fw := int(info["w"])
	var fh := int(info["h"])
	var used: Array = info["rows"]
	var t := float(s.get("t", 0.0))
	var cr: Vector2i = _boss_frame(s, t) if sp["boss"] else _creature_frame(s, used, t)
	var size: Array = s.get("size", [20, 20])
	# Boss frames anchor the hitbox bottom-centre at (144, 272); monsters stand on the hitbox bottom.
	var foot := Vector2(0, float(size[1]) * 0.5)
	if sp["boss"]:
		foot = Vector2(0, float(size[1]) * 0.5 + (fh - 272))
	Sprites.draw_frame(ci, sp["tex"], fw, fh, cr.x, cr.y, foot, float(s.get("flash", 0.0)))


static func _creature_frame(s: Dictionary, used: Array, t: float) -> Vector2i:
	var act := String(s.get("act", ""))
	var mode := String(s.get("mode", ""))
	if act != "" and int(used[3]) > 0:
		return Vector2i(int(t * 10.0) % int(used[3]), 3)
	if (mode == "windup" or mode == "recover") and int(used[2]) > 0:
		var half := maxi(1, int(used[2]) / 2)
		return Vector2i(int(t * 8.0) % half + (half if mode == "recover" and int(used[2]) > 2 else 0), 2)
	var vel: Vector2 = s.get("vel", Vector2.ZERO)
	var moving := absf(vel.x) > 8.0 or bool(s.get("fly", false)) or (not bool(s.get("on_ground", true)) and vel.length() > 20.0)
	if moving and int(used[1]) > 0:
		return Vector2i(int(t * 12.0) % int(used[1]), 1)
	return Vector2i(int(t * 5.0) % maxi(1, int(used[0])), 0)


## Grove Guardian pose picker (sheet layout in docs/ART_ASSET_INVENTORY.md section 6.4).
static func _boss_frame(s: Dictionary, t: float) -> Vector2i:
	var mode := String(s.get("mode", ""))
	var act := String(s.get("act", ""))
	var wind := mode == "windup"
	if mode == "intro":
		return Vector2i(2 + int(t * 3.0) % 2, 3)
	if mode == "staggered":
		return Vector2i(0, 3)
	if mode == "exposed":
		return Vector2i(3, 2)
	if mode == "roar":
		return Vector2i(1, 2)
	if act == "charge":
		return Vector2i(2, 2)
	if wind and act == "burrow":
		return Vector2i(1, 3)
	if act == "root_slam" or act == "slam":
		if wind:
			return Vector2i(0, 1)
		if mode == "attack":
			return Vector2i(1, 1)
	if wind and act == "vine_sweep":
		return Vector2i(2, 1)
	if wind and (act == "summon" or act == "root_eruption"):
		return Vector2i(3, 1)
	if wind and act == "seed_volley":
		return Vector2i(0, 2)
	return Vector2i(int(t * 4.0) % 4, 0)

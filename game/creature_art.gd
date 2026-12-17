class_name CreatureArt
extends RefCounted
## Placeholder creature drawings made from primitives (real pixel art arrives in
## step 6). Pure functions: draw(canvas_item, def.art, ...) at the creature's box
## centre. The look (kind + colours) is DATA in creatures.json.


static func _c(colors: Dictionary, key: String, flash: float) -> Color:
	var col := Color(String(colors.get(key, "#ff00ff")))
	return col.lerp(Color.WHITE, clampf(flash * 4.0, 0.0, 0.85))


## `s` = state of the animation: {t, vel, on_ground, mode, flash, facing, scale}
static func draw(ci: CanvasItem, art: Dictionary, s: Dictionary, pos: Vector2 = Vector2.ZERO) -> void:
	var colors: Dictionary = art.get("colors", {})
	var sc := float(s.get("scale", 1.0))
	if sc <= 0.01:
		return
	var f := float(s.get("facing", 1))
	ci.draw_set_transform(pos, 0.0, Vector2(f * sc, sc))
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
		_:
			ci.draw_rect(Rect2(-8, -8, 16, 16), Color.MAGENTA)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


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
	var windup: bool = s["mode"] == "windup"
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

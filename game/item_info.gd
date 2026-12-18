class_name ItemInfo
extends RefCounted
## Tooltip text and placeholder icons for items. Pure presentation helpers.


static func title(id: String) -> String:
	return String(Registry.item_def(id).get("name", id))


## Lines describing an item (stats, what it does).
static func lines(id: String) -> PackedStringArray:
	var d := Registry.item_def(id)
	var out := PackedStringArray()
	if d.has("weapon"):
		var w: Dictionary = d["weapon"]
		out.append("Melee: %d damage, reach %d" % [int(w["damage"]), int(w.get("reach", 40))])
		out.append("Swing time %.2fs" % float(w.get("cooldown", 0.4)))
	if d.has("spell"):
		var sp: Dictionary = d["spell"]
		out.append("Magic: %d damage, %d mana" % [int(sp["damage"]), int(sp.get("mana", 5))])
		if sp.get("element", "") != "":
			out.append("Element: %s" % sp["element"])
	if d.has("tool"):
		out.append("%s power %.2f" % [String(d["tool"]["type"]).capitalize(), float(d["tool"].get("power", 1.0))])
	if d.has("armor"):
		out.append("%s armor: +%d defense" % [String(d["armor"]["slot"]).capitalize(), int(d["armor"]["defense"])])
		var sid: String = d["armor"].get("set", "")
		if sid != "" and Content.equip_sets.has(sid):
			out.append("Full set: %s" % Content.equip_sets[sid].get("text", ""))
	if d.has("accessory"):
		out.append(String(d["accessory"].get("text", "")))
	if d.has("capture"):
		out.append("Throw at a weakened monster to capture it (strength %.1fx)" % float(d["capture"].get("power", 1.0)))
	if d.has("heal"):
		out.append("Heals %d (%s)" % [int(d["heal"]["amount"]), "you" if d["heal"].get("target", "") == "self" else "your monster"])
	if d.has("places") or d.has("places_object"):
		out.append("Placeable")
	if d.get("material", false):
		out.append("Crafting material")
	if d.has("armor") or d.has("accessory"):
		out.append("Right-click to equip")
	return out


## Draws a small icon for item categories the HUD had no picture for. Returns true if it
## drew something (so the caller skips its own drawing).
static func draw_icon(c: CanvasItem, r: Rect2, id: String, ui_scale: float = 1.0) -> bool:
	var d := Registry.item_def(id)
	var col := Color(String(d.get("color", "#ffffff")))
	var cx := r.get_center()
	var k := r.size.x
	var real := Sprites.item_icon(id)  # step 6: pixel-art icon (32 x 32) wins over every placeholder
	if real != null:
		var side := minf(r.size.x, r.size.y)
		c.draw_texture_rect(real, Rect2(cx - Vector2(side, side) * 0.5, Vector2(side, side)), false)
		return true
	if d.has("places_object"):
		var tex := TileAtlas.object_icon(String(d["places_object"]))
		var sz := tex.get_size()
		var sc := minf(r.size.x / sz.x, r.size.y / sz.y)
		var dst := Rect2(cx - sz * sc * 0.5, sz * sc)
		c.draw_texture_rect(tex, dst, false)
		return true
	if d.has("armor"):
		match String(d["armor"]["slot"]):
			"head":
				c.draw_circle(cx + Vector2(0, k * 0.04), k * 0.3, col)
				c.draw_rect(Rect2(cx + Vector2(-k * 0.3, k * 0.04), Vector2(k * 0.6, k * 0.14)), col.darkened(0.25))
				c.draw_rect(Rect2(cx + Vector2(-k * 0.06, -k * 0.3), Vector2(k * 0.12, k * 0.2)), col.lightened(0.3))
			"body":
				c.draw_rect(Rect2(cx + Vector2(-k * 0.26, -k * 0.3), Vector2(k * 0.52, k * 0.6)), col)
				c.draw_rect(Rect2(cx + Vector2(-k * 0.4, -k * 0.3), Vector2(k * 0.2, k * 0.26)), col.darkened(0.2))
				c.draw_rect(Rect2(cx + Vector2(k * 0.2, -k * 0.3), Vector2(k * 0.2, k * 0.26)), col.darkened(0.2))
				c.draw_rect(Rect2(cx + Vector2(-k * 0.05, -k * 0.3), Vector2(k * 0.1, k * 0.6)), col.lightened(0.25))
			_:
				c.draw_rect(Rect2(cx + Vector2(-k * 0.26, -k * 0.3), Vector2(k * 0.52, k * 0.16)), col.darkened(0.2))
				c.draw_rect(Rect2(cx + Vector2(-k * 0.26, -k * 0.14), Vector2(k * 0.22, k * 0.44)), col)
				c.draw_rect(Rect2(cx + Vector2(k * 0.04, -k * 0.14), Vector2(k * 0.22, k * 0.44)), col)
		return true
	var icon := String(d.get("icon", ""))
	if icon == "":
		return false
	match icon:
		"bar":
			c.draw_colored_polygon(PackedVector2Array([cx + Vector2(-k * 0.34, k * 0.16), cx + Vector2(-k * 0.2, -k * 0.14), cx + Vector2(k * 0.38, -k * 0.14), cx + Vector2(k * 0.24, k * 0.16)]), col)
			c.draw_rect(Rect2(cx + Vector2(-k * 0.34, k * 0.16), Vector2(k * 0.58, k * 0.1)), col.darkened(0.35))
			c.draw_line(cx + Vector2(-k * 0.16, -k * 0.08), cx + Vector2(k * 0.3, -k * 0.08), col.lightened(0.5), 2.0)
		"log":
			c.draw_rect(Rect2(cx + Vector2(-k * 0.34, -k * 0.14), Vector2(k * 0.68, k * 0.28)), col.darkened(0.15))
			c.draw_circle(cx + Vector2(k * 0.34, 0), k * 0.14, col.lightened(0.2))
			c.draw_circle(cx + Vector2(k * 0.34, 0), k * 0.06, col.darkened(0.4))
		"mushroom":
			c.draw_rect(Rect2(cx + Vector2(-k * 0.07, 0), Vector2(k * 0.14, k * 0.3)), Color("#d8cfee"))
			c.draw_circle(cx + Vector2(0, -k * 0.02), k * 0.3, col)
			c.draw_rect(Rect2(cx + Vector2(-k * 0.32, -k * 0.02), Vector2(k * 0.64, k * 0.3)), Color(0, 0, 0, 0))
			c.draw_circle(cx + Vector2(-k * 0.1, -k * 0.1), k * 0.05, Color("#c870f0"))
			c.draw_circle(cx + Vector2(k * 0.12, -k * 0.04), k * 0.04, Color("#c870f0"))
		"ring":
			c.draw_arc(cx, k * 0.24, 0, TAU, 20, col, k * 0.1)
			c.draw_circle(cx + Vector2(0, -k * 0.26), k * 0.09, col.lightened(0.4))
		"boots":
			c.draw_rect(Rect2(cx + Vector2(-k * 0.22, -k * 0.3), Vector2(k * 0.2, k * 0.44)), col)
			c.draw_rect(Rect2(cx + Vector2(-k * 0.22, k * 0.1), Vector2(k * 0.5, k * 0.18)), col.darkened(0.3))
			c.draw_line(cx + Vector2(-k * 0.4, -k * 0.1), cx + Vector2(-k * 0.3, -k * 0.1), Color(1, 1, 1, 0.8), 2.0)
		"heart":
			c.draw_circle(cx + Vector2(-k * 0.12, -k * 0.08), k * 0.16, col)
			c.draw_circle(cx + Vector2(k * 0.12, -k * 0.08), k * 0.16, col)
			c.draw_colored_polygon(PackedVector2Array([cx + Vector2(-k * 0.27, -k * 0.02), cx + Vector2(k * 0.27, -k * 0.02), cx + Vector2(0, k * 0.3)]), col)
		"pouch":
			c.draw_circle(cx + Vector2(0, k * 0.08), k * 0.28, col.darkened(0.2))
			c.draw_rect(Rect2(cx + Vector2(-k * 0.14, -k * 0.24), Vector2(k * 0.28, k * 0.1)), col.lightened(0.2))
			c.draw_rect(Rect2(cx + Vector2(-k * 0.04, -k * 0.1), Vector2(k * 0.08, k * 0.18)), Color("#ffcf3a"))
		"gloves":
			c.draw_rect(Rect2(cx + Vector2(-k * 0.22, -k * 0.1), Vector2(k * 0.44, k * 0.36)), col)
			for i in 4:
				c.draw_rect(Rect2(cx + Vector2(-k * 0.22 + i * k * 0.115, -k * 0.3), Vector2(k * 0.09, k * 0.22)), col.lightened(0.15))
		_:
			c.draw_circle(cx, k * 0.28, col)
			c.draw_circle(cx, k * 0.28, col.darkened(0.45), false, 2.0)
			c.draw_circle(cx, k * 0.1, col.lightened(0.5))
	return true

extends SceneTree
## Step 6d tests: Gemini player sheet, arm, gear icons per tier, UI pieces.
##   godot --headless --path . --script tests/run_tests_6d.gd

var passed := 0
var failed := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		printerr("  FAIL: ", msg)


func _opaque(img: Image, r: Rect2i) -> int:
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if img.get_pixel(x, y).a > 0.5:
				n += 1
	return n


func _init() -> void:
	Registry.ensure_loaded()
	Content.ensure_loaded()
	var body := Sprites.tex("res://art/player/body.png")
	check(body != null and body.get_width() == 192 and body.get_height() == 240, "body sheet is 6 x 5 frames of 32 x 48")
	if body != null:
		var img := body.get_image()
		var counts := [2, 6, 1, 1, 1]
		for row in 5:
			for col in 6:
				var n := _opaque(img, Rect2i(col * 32, row * 48, 32, 48))
				if col < int(counts[row]):
					check(n > 300 and n < 1300, "body frame %d,%d has a character (%d px)" % [col, row, n])
				else:
					check(n == 0, "unused body frame %d,%d is empty" % [col, row])
		# the feet sit on the bottom rows of every used frame (hitbox bottom = feet)
		for row in 5:
			for col in int(counts[row]):
				check(_opaque(img, Rect2i(col * 32, row * 48 + 44, 32, 4)) > 0, "frame %d,%d touches the ground line" % [col, row])
	var arm := Sprites.tex("res://art/player/arm.png")
	check(arm != null and arm.get_width() == 16 and arm.get_height() == 8, "arm is 16 x 8")
	check(arm != null and _opaque(arm.get_image(), Rect2i(0, 0, 16, 8)) > 25, "arm has pixels")
	var f := FileAccess.open("res://data/items_step6d.json", FileAccess.READ)
	var d = JSON.parse_string(f.get_as_text())
	var fam := {}
	for it in d["items"]:
		var id := String(it["id"])
		check(Registry.items.has(id), "6d item exists: " + id)
		check(String(Registry.item_def(id).get("sprite", "")) == String(it["sprite"]), "6d sprite on " + id)
		var tex := Sprites.item_icon(id)
		check(tex != null and tex.get_width() == 32 and tex.get_height() == 32, "6d icon 32x32: " + id)
		for suffix in ["pickaxe", "axe", "sword", "helmet", "chestplate", "greaves"]:
			if id.ends_with("_" + suffix):
				if not fam.has(suffix):
					fam[suffix] = {}
				fam[suffix][String(it["sprite"])] = true
	check(fam["pickaxe"].size() == 5, "5 distinct pickaxe icons")
	check(fam["axe"].size() == 5, "5 distinct axe icons")
	check(fam["helmet"].size() == 6 and fam["chestplate"].size() == 6 and fam["greaves"].size() == 6, "6 distinct icons per armour piece")
	for p in ["g_portrait_player", "g_icon_hp", "g_icon_mp", "skin_g_slot", "skin_g_slot_selected"]:
		check(Sprites.tex("res://art/ui/%s.png" % p) != null, "ui piece " + p)
	check(Sprites.tex("res://art/gemini/status/debuff_burn.png") != null, "status icon cut")
	print("\n6d: passed %d, failed %d" % [passed, failed])
	quit(1 if failed > 0 else 0)

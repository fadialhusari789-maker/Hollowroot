extends SceneTree
## Step 6c tests: Gemini sprites are mapped, loadable, 32 x 32 and non-empty.
##   godot --headless --path . --script tests/run_tests_6c.gd

var passed := 0
var failed := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		printerr("  FAIL: ", msg)


func _init() -> void:
	Registry.ensure_loaded()
	Content.ensure_loaded()
	var f := FileAccess.open("res://data/items_step6c.json", FileAccess.READ)
	var d = JSON.parse_string(f.get_as_text())
	var seen := {}
	# Step 6d re-maps many of these ids to newer Gemini icons (data/items_step6d.json); those win.
	var over := {}
	var f6d := FileAccess.open("res://data/items_step6d.json", FileAccess.READ)
	if f6d != null:
		for it6 in JSON.parse_string(f6d.get_as_text())["items"]:
			over[String(it6["id"])] = true
	for it in d["items"]:
		var id := String(it["id"])
		check(Registry.items.has(id), "mapped item exists: " + id)
		if not over.has(id):
			check(String(Registry.item_def(id).get("sprite", "")) == String(it["sprite"]), "sprite key patched on " + id)
		var tex := Sprites.item_icon(id)
		check(tex != null, "icon loads for " + id)
		if tex != null:
			check(tex.get_width() == 32 and tex.get_height() == 32, "icon is 32x32: " + id)
			var img := tex.get_image()
			var opaque := 0
			for y in 32:
				for x in 32:
					if img.get_pixel(x, y).a > 0.5:
						opaque += 1
			check(opaque > 80 and opaque < 1000, "icon has a sensible silhouette: " + id)
			# a magenta fringe would show as pink pixels that are neither red nor purple items
			var bad := 0
			for y in 32:
				for x in 32:
					var c := img.get_pixel(x, y)
					if c.a > 0.5 and c.r > 0.9 and c.b > 0.9 and c.g < 0.15:
						bad += 1
			check(bad == 0, "no magenta left in " + id)
		if not over.has(id):
			seen[String(it["sprite"])] = int(seen.get(String(it["sprite"]), 0)) + 1
	for k in seen:
		check(int(seen[k]) == 1, "each Gemini icon used once: " + String(k))
	var elm := Sprites.tex("res://art/npc/warden_elm.png")
	check(elm != null and elm.get_width() == 144 and elm.get_height() == 56, "Warden Elm sheet is 4 frames of 36x56")
	print("\n6c: passed %d, failed %d" % [passed, failed])
	quit(1 if failed > 0 else 0)

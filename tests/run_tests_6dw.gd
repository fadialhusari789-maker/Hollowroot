extends SceneTree
## Step 6d tests: every tile has 64x16 art with 4 non-empty variants; background layers resolve.
##   godot --headless --path . --script tests/run_tests_6dw.gd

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
	for id in range(1, Registry.tiles.size()):
		var name := String(Registry.tiles[id].get("id", ""))
		var img := Sprites.tile_art(name)
		if String(Registry.tiles[id].get("style", "")) == "object":
			continue  # furniture is drawn from art/objects
		if bool(Registry.tiles[id].get("placeholder", false)):
			continue  # step 7 tiles drawn in code until the Gemini art lands (docs/STEP7_LANDMARKS.md lists them)
		check(img != null, "tile art exists: " + name)
		if img == null:
			continue
		check(img.get_width() == 64 and img.get_height() == 16, "tile art is 64x16: " + name)
		for v in 4:
			var solid := 0
			for y in 16:
				for x in 16:
					if img.get_pixel(v * 16 + x, y).a > 0.5:
						solid += 1
			check(solid > 20, "variant %d of %s is not empty" % [v, name])
	var f := FileAccess.open("res://data/backgrounds.json", FileAccess.READ)
	var cfg: Dictionary = JSON.parse_string(f.get_as_text())
	for sname in cfg["sets"]:
		for l in cfg["sets"][sname]["layers"]:
			var ok := Sprites.tex("res://art/bg/%s.png" % l["file"]) != null
			if not ok and l.has("fallback"):
				ok = Sprites.tex("res://art/bg/%s.png" % l["fallback"]) != null
			check(ok, "background layer resolves: %s/%s" % [sname, l["file"]])
	print("6d: passed %d, failed %d" % [passed, failed])
	quit(1 if failed > 0 else 0)

extends SceneTree
## Step 8 tests: the Gemini round 2/3 art slots (tiles, creatures, objects, items, fx, backgrounds).
##   godot --headless --path . --script tests/run_tests_8.gd
## The list of imported files is data/gemini_round2_report.json (written by tools/import_gemini_round2.py).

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
	var f := FileAccess.open("res://data/gemini_round2_report.json", FileAccess.READ)
	check(f != null, "import report exists")
	var rep: Dictionary = JSON.parse_string(f.get_as_text())
	var w: Dictionary = rep["written"]
	# tiles: 64x16 strips, 4 non-empty variants, and the game loads them
	var tiles: Array = w.get("tiles", [])
	check(tiles.size() >= 80, "at least 80 tile strips imported (%d)" % tiles.size())
	for fn in tiles:
		var id := String(fn).get_basename()
		var img := Sprites.tile_art(id)
		check(img != null, "tile art loads: " + id)
		if img == null:
			continue
		check(img.get_width() == 64 and img.get_height() == 16, "tile strip is 64x16: " + id)
		for v in 4:
			check(_opaque(img, Rect2i(v * 16, 0, 16, 16)) > 8, "variant %d of %s has pixels" % [v, id])
		check(Registry.tile_id(id) > 0, "tile id exists in the game: " + id)
	# creatures: sheet size matches data/sprites.json, every used frame has a drawing
	for fn in w.get("creatures", []):
		var id := String(fn).get_basename()
		check(Registry.creatures.has(id), "creature exists: " + id)
		var info := Sprites.info("creatures", id)
		check(not info.is_empty(), "sprite info for " + id)
		var t := Sprites.tex("res://art/creatures/%s.png" % id)
		check(t != null, "creature sheet loads: " + id)
		if t == null or info.is_empty():
			continue
		var im := t.get_image()
		var fw := int(info["w"])
		var fh := int(info["h"])
		check(im.get_width() == fw * int(info["cols"]) and im.get_height() == fh * 4, "sheet size matches info: " + id)
		var rows: Array = info["rows"]
		for r in 4:
			for c in int(rows[r]):
				check(_opaque(im, Rect2i(c * fw, r * fh, fw, fh)) > 20, "%s frame %d,%d is drawn" % [id, c, r])
		var sp := CreatureArt._sprite_for({"sprite_id": id, "variant": ""})
		check(sp.has("tex"), "creature art is used by the game: " + id)
	# objects are exactly tiles x 16
	for fn in w.get("objects", []):
		var base := String(fn).get_basename()
		var parts := base.split("__")
		var def := Registry.object_def(parts[0])
		check(not def.is_empty(), "object exists: " + parts[0])
		var im := Sprites.object_art(parts[0], parts[1])
		check(im != null, "object art loads: " + base)
		if im != null and not def.is_empty():
			check(im.get_width() == int(def["size"][0]) * 16 and im.get_height() == int(def["size"][1]) * 16, "object art size = tiles x 16: " + base)
	# items 32x32
	var n_items := 0
	for fn in w.get("items", []):
		var id := String(fn).get_basename()
		if not Registry.items.has(id):
			continue
		n_items += 1
		var tx := Sprites.item_icon(id)
		check(tx != null and tx.get_width() == 32 and tx.get_height() == 32, "item icon 32x32: " + id)
	check(n_items >= 55, "at least 55 item icons wired (%d)" % n_items)
	# every Step 7 creature that has art really uses it, the others keep their code drawing
	for id in ["marsh_wisp", "grave_hound", "bone_heron", "peat_lurker", "spirit_fox", "chestnut_beetle", "leaf_whirl", "scarecrow_stalker",
			"cog_beetle", "kettle_drone", "rust_automaton", "gear_mite", "gravedigger", "lantern_keeper", "brass_overseer"]:
		check(CreatureArt._sprite_for({"sprite_id": id, "variant": ""}).has("tex"), "uses Gemini art: " + id)
	for id in ["dust_spider", "dungeon_skeleton", "archive_warden", "tide_guardian"]:
		check(CreatureArt._sprite_for({"sprite_id": id, "variant": ""}).is_empty(), "keeps code art (no Gemini sheet yet): " + id)
	# fx strips: 4 frames
	for fn in w.get("fx", []):
		var t := Sprites.tex("res://art/fx/%s" % fn)
		check(t != null and t.get_width() % 4 == 0, "fx strip has 4 frames: " + fn)
	check(Sprites.fx_tex("dart") != null, "dart fx found")
	# backgrounds
	for fn in w.get("bg", []):
		var t := Sprites.tex("res://art/bg/%s" % fn)
		check(t != null and t.get_height() == 720 and t.get_width() >= 2000, "background layer 720 high: " + fn)
	var bf := FileAccess.open("res://data/backgrounds.json", FileAccess.READ)
	var cfg: Dictionary = JSON.parse_string(bf.get_as_text())
	check(String(cfg["sets"]["marsh"]["layers"][1]["file"]) == "g_marsh_mid", "marsh set uses its own mid layer")
	check(String(cfg["sets"]["autumn"]["layers"][1]["file"]) == "g_autumn_mid", "autumn set uses its own mid layer")
	check(String(cfg["sets"]["clockwork"]["layers"][0]["file"]) == "g_clockwork", "clockwork set uses its own layer")
	# the test panel places (admin menu) still list landmarks and biomes
	var sim := Simulation.new(5, 1024, 320)
	sim.add_player(1)
	var places := Admin.places(sim)
	check(places.size() >= 10, "test panel lists teleport places (%d)" % places.size())
	print("\n8: passed %d, failed %d" % [passed, failed])
	quit(1 if failed > 0 else 0)

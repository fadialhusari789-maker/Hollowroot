extends SceneTree
## Step 6d tests: Gemini creature / boss / object / fx art is wired, sized right and falls back cleanly.
##   godot --headless --path . --script tests/run_tests_6dc.gd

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
	check(Sprites.prefer_gemini(), "prefer_gemini is on")
	# --- monster sheets
	var f := FileAccess.open("res://data/sprites.json", FileAccess.READ)
	var sj: Dictionary = JSON.parse_string(f.get_as_text())
	var gc: Dictionary = sj["gemini_creatures"]
	check(gc.size() >= 17, "17 Gemini monster sheets")
	for name in gc:
		var info: Dictionary = gc[name]
		var t := Sprites.tex("res://art/gemini/creatures/%s.png" % name)
		check(t != null, "creature sheet loads: " + name)
		if t == null:
			continue
		check(t.get_width() == int(info["w"]) * 6 and t.get_height() == int(info["h"]) * 4, "sheet size matches data: " + name)
		var img := t.get_image()
		var rows: Array = info["rows"]
		for r in 4:
			for c in int(rows[r]):
				check(_opaque(img, Rect2i(c * int(info["w"]), r * int(info["h"]), int(info["w"]), int(info["h"]))) > 20, "frame %d,%d not empty: %s" % [c, r, name])
		check(int(rows[0]) > 0 and int(rows[1]) > 0, "idle + move rows exist: " + name)
		# every Gemini sheet belongs to a real creature (or a variant of one)
		var kind := String(name).split("__")[0]
		check(Registry.creatures.has(kind) or kind == "grove_sapling", "creature exists: " + kind)  # sapling is a boss add (boss.json)
	# rare variants keep working: every variant of a mapped base has its own sheet
	for kind in ["slime", "cave_bat", "ember_fox", "moss_elk", "root_crawler", "crystal_bat", "hollow_husk", "moss_crawler"]:
		var s := CreatureArt._sprite_for({"sprite_id": kind})
		check(s.has("tex"), "base Gemini sprite chosen: " + kind)
		check(String(s.get("tex").resource_path).contains("/gemini/"), "base sprite is the Gemini one: " + kind)
	for pair in [["slime", "hollowed"], ["ember_fox", "sun"], ["moss_elk", "moonlit"], ["root_crawler", "crimson"], ["crystal_bat", "prism"], ["cave_bat", "hollowed"]]:
		var s := CreatureArt._sprite_for({"sprite_id": pair[0], "variant": pair[1]})
		check(s.has("tex") and String(s["tex"].resource_path).contains("%s__%s" % pair), "variant sheet chosen: %s %s" % pair)
	# unmapped monsters keep the older art
	var old := CreatureArt._sprite_for({"sprite_id": "shell_boar"})
	check(old.has("tex") and not String(old["tex"].resource_path).contains("/gemini/"), "shell boar keeps the ChatGPT art")
	# --- Grove Guardian
	for ph in 3:
		var s := CreatureArt._sprite_for({"sprite_id": "grove_guardian", "abil": {"phase": ph}})
		check(s.has("tex") and bool(s["boss"]) and String(s["tex"].resource_path).contains("/gemini/boss/"), "Guardian phase %d uses the Treant sheet" % (ph + 1))
		if s.has("tex"):
			check(s["tex"].get_width() == 1152 and s["tex"].get_height() == 1152, "Guardian sheet is 4x4 of 288")
			var img: Image = s["tex"].get_image()
			var poses := {}
			for mode in ["", "intro", "staggered", "exposed", "roar"]:
				poses[CreatureArt._boss_frame({"mode": mode, "t": 0.0}, 0.0)] = true
			for act in ["charge", "root_slam", "vine_sweep", "summon", "seed_volley", "burrow"]:
				for mode in ["windup", "attack"]:
					poses[CreatureArt._boss_frame({"mode": mode, "act": act}, 0.0)] = true
			for cell in poses:
				check(_opaque(img, Rect2i(cell.x * 288, cell.y * 288, 288, 288)) > 4000, "Guardian pose cell %s has art (phase %d)" % [cell, ph + 1])
	# --- objects: exact footprint, real art used
	var n_obj := 0
	for oid in Registry.objects:
		var def: Dictionary = Registry.objects[oid]
		for state in def["states"]:
			var path := "res://art/gemini/objects/%s__%s.png" % [oid, state]
			if not ResourceLoader.exists(path):
				continue
			n_obj += 1
			var t := Sprites.tex(path)
			var sz: Array = def["size"]
			check(t != null and t.get_width() == int(sz[0]) * 16 and t.get_height() == int(sz[1]) * 16, "object art matches footprint: %s %s" % [oid, state])
			var real := Sprites.object_art(oid, state)
			check(real != null, "object art served: " + oid)
	check(n_obj >= 55, "55+ object states have Gemini art (got %d)" % n_obj)
	# --- new decorations are placeable and craftable
	var f2 := FileAccess.open("res://data/objects_step6d.json", FileAccess.READ)
	var d6: Dictionary = JSON.parse_string(f2.get_as_text())
	for o in d6["objects"]:
		var id := String(o["id"])
		check(Registry.items.has(id) and String(Registry.item_def(id).get("places_object", "")) == id, "item places object: " + id)
		check(Content.recipe_by_id.has(id), "recipe exists: " + id)
		check(ResourceLoader.exists("res://art/gemini/objects/%s__idle.png" % id), "art exists: " + id)
	# --- projectiles
	for n in ["spore_bolt", "frost_bolt", "spark_bolt", "fire_bolt", "flame_puff"]:
		var t := Sprites.fx_tex(n)
		check(t != null and t.get_height() == 16 and t.get_width() % 4 == 0, "fx strip loads: " + n)
	check(String(Sprites.fx_tex("spore_bolt").resource_path).contains("/gemini/fx_game/"), "spore bolt is the Gemini one")
	check(Sprites.fx_tex("capture_charm") != null, "fx without a Gemini version falls back")
	# --- asset index
	var f3 := FileAccess.open("res://data/gemini_assets.json", FileAccess.READ)
	var ga: Dictionary = JSON.parse_string(f3.get_as_text())["assets"]
	check(ga.size() > 40, "asset index has entries")
	for k in ga:
		var a: Dictionary = ga[k]
		var g := String(a["group"])
		var nm := String(k).split("/")[1]
		check(ResourceLoader.exists("res://art/gemini/%s/%s_0.png" % [g, nm]) or ResourceLoader.exists("res://art/gemini/%s/%s.png" % [g, nm]), "indexed file exists: " + k)
	print("6d: passed %d, failed %d" % [passed, failed])
	quit(1 if failed > 0 else 0)

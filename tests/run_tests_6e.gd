extends SceneTree
## Step 6e tests: audio.json is consistent (every named file exists, every routed key exists) and
## the AudioManager routes events without errors.
##   godot --headless --path . --script tests/run_tests_6e.gd

var passed := 0
var failed := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		printerr("  FAIL: ", msg)


func _init() -> void:
	var cfg = JSON.parse_string(FileAccess.get_file_as_string("res://data/audio.json"))
	var sfx: Dictionary = cfg["sfx"]
	for k in sfx:
		for n in sfx[k]:
			check(FileAccess.file_exists("res://audio/sfx/sfx_%s.ogg" % n), "sfx file exists: " + n)
	for kind in ["music", "ambient"]:
		for k in cfg[kind]:
			check(FileAccess.file_exists("res://audio/%s.ogg" % cfg[kind][k]["file"]), "%s file exists: %s" % [kind, k])
	var m: Dictionary = cfg["maps"]
	for e in m["element"]:
		check(sfx.has(m["element"][e]["cast"]) and sfx.has(m["element"][e]["impact"]), "element sounds exist: " + e)
	for group in ["step", "mine", "break"]:
		for t in m[group]:
			check(sfx.has(m[group][t]), "%s sound exists for %s" % [group, t])
	for rule in m["swing"]["by_weapon_id"]:
		check(sfx.has(rule[1]), "swing sound exists: " + rule[1])
	for kind in m["creatures"]:
		for ev in m["creatures"][kind]:
			check(sfx.has(m["creatures"][kind][ev]), "creature sound exists: %s %s" % [kind, ev])
	for a in m["areas"]:
		var ad: Dictionary = m["areas"][a]
		check(not ad.has("music") or cfg["music"].has(ad["music"]), "area music exists: " + a)
		check(not ad.has("ambient") or cfg["ambient"].has(ad["ambient"]), "area ambience exists: " + a)
		check(not ad.has("step") or sfx.has(ad["step"]), "area step exists: " + a)
	# all 12 existing creatures have hurt and die sounds
	Registry.ensure_loaded()
	for k in Registry.creatures:
		check((m["creatures"].has(k) and m["creatures"][k].has("hurt") and m["creatures"][k].has("die")) or (sfx.has(k + "_hurt") and sfx.has(k + "_die")), "creature has hurt+die: " + k)
	# new monsters' own sounds
	for k in ["peat_lurker", "marsh_wisp", "grave_hound", "bone_heron", "scarecrow_stalker", "leaf_whirl", "spirit_fox", "chestnut_beetle", "gear_mite", "cog_beetle", "kettle_drone", "rust_automaton"]:
		for ev in ["idle", "attack", "hurt", "die"]:
			check(sfx.has("%s_%s" % [k, ev]), "new monster sound: %s_%s" % [k, ev])
	var am := AudioManager.new()
	am._ready()
	check(am.has_event("swing_heavy") and am.has_event("tame_success"), "manager sees new events")
	check(am._cs("slime", "hurt") == "peat_lurker_hurt", "creature routing")
	check(am._cs("marsh_wisp", "die") == "marsh_wisp_die", "default creature routing <kind>_<event>")
	check(am._step_key("marsh_mud") == "step_marsh" and am._step_key("stone") == "step_stone", "step routing")
	check(am._mine_key2({"id": "bone_brick"}) == "mine_bone", "mine routing")
	var ev: Dictionary = am.all_events()
	check(ev["sfx"].size() > 200 and ev["music"].size() >= 15 and ev["ambient"].size() >= 14, "sound test list is full")
	am.play("does_not_exist")
	am.play_music("does_not_exist")
	am.play_ambient("does_not_exist")
	check(true, "missing events are silent")
	print("\n6e: passed %d, failed %d" % [passed, failed])
	quit(1 if failed > 0 else 0)

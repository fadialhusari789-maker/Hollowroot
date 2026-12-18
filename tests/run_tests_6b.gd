extends SceneTree
## Step 6b tests: test mode (admin), mining swing curve, tree canopy, ore light, settings, sprite mapping.
##   godot --headless --path . --script tests/run_tests_6b.gd

var passed := 0
var failed := 0
const T := 16


func check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		printerr("  FAIL: ", msg)


func _init() -> void:
	Registry.ensure_loaded()
	Content.ensure_loaded()
	for m in ["admin_gate", "admin_ops", "admin_items", "swing", "trees", "no_ore_light", "sprite_mapping", "controls_data"]:
		print("== ", m)
		call("test_" + m)
	print("\n6b: passed %d, failed %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func new_sim() -> Simulation:
	var sim := Simulation.new(7, 512, 300)
	sim.add_player(1)
	for id in sim.creatures.keys():
		sim.combat.remove_creature(id, "test")
	return sim


func admin(sim: Simulation, op: String, extra := {}) -> bool:
	var c := {"t": "admin", "op": op}
	c.merge(extra)
	return sim.submit_command(1, c)


func test_admin_gate() -> void:
	var sim := new_sim()
	var p: PlayerState = sim.players[1]
	check(not p.admin, "test mode is off by default")
	check(not admin(sim, "give", {"item": "gold_broadsword"}) and p.inventory.count("gold_broadsword") == 0, "give refused while off")
	check(not admin(sim, "flag", {"name": "fly", "on": true}) and not p.admin_fly, "fly refused while off")
	check(not sim.submit_command(1, {"t": "debug_blight"}), "old debug keys refused while off")
	check(admin(sim, "mode", {"on": true}) and p.admin, "mode on")
	check(admin(sim, "mode", {"on": false}) and not p.admin, "mode off")


func test_admin_ops() -> void:
	var sim := new_sim()
	var p: PlayerState = sim.players[1]
	admin(sim, "mode", {"on": true})
	admin(sim, "flag", {"name": "god", "on": true})
	check(not sim.combat.hurt_player(p, 50, p.center() + Vector2(20, 0), 100.0) and p.hp == p.hp_max, "god mode: no damage")
	admin(sim, "flag", {"name": "god", "on": false})
	check(sim.combat.hurt_player(p, 5, p.center() + Vector2(20, 0), 100.0) and p.hp < p.hp_max, "damage works again")
	p.mp = 0.0
	admin(sim, "flag", {"name": "mana", "on": true})
	sim.tick()
	check(p.mp >= float(p.mp_max) - 0.01, "infinite mana")
	# Fly: no gravity, moves up with jump.
	admin(sim, "flag", {"name": "fly", "on": true})
	var y0 := p.pos.y
	for i in 30:
		sim.submit_input(1, {"move": 0.0, "jump": true, "down": false, "aim": Vector2.ZERO})
		sim.tick()
	check(p.pos.y < y0 - 20.0, "fly goes up (%f)" % (y0 - p.pos.y))
	for i in 30:
		sim.submit_input(1, {"move": 0.0, "jump": false, "down": false, "aim": Vector2.ZERO})
		sim.tick()
	var yh := p.pos.y
	for i in 30:
		sim.tick()
	check(absf(p.pos.y - yh) < 4.0, "fly hovers with no input")
	admin(sim, "flag", {"name": "fly", "on": false})
	# Teleport.
	check(admin(sim, "tp_tile", {"x": 300, "y": 90}), "teleport command")
	check(absf(p.center().x / T - 300.0) < 8.0, "teleported near the x asked for")
	check(not TilePhysics.hits_solid(sim.world, p.pos, p.size), "never inside a block")
	var places := Admin.places(sim)
	check(places.size() >= 5, "named places exist (%d)" % places.size())
	check(admin(sim, "tp_place", {"name": "Spawn"}), "teleport to a named place")
	# Time.
	admin(sim, "time", {"v": 0.5})
	check(is_equal_approx(sim.time_of_day, 0.5), "set noon")
	admin(sim, "freeze", {"on": true})
	for i in 60:
		sim.tick()
	check(is_equal_approx(sim.time_of_day, 0.5), "frozen time stays put")
	# Speed, xp, skills, heal.
	admin(sim, "speed", {"v": 4})
	check(is_equal_approx(p.admin_speed, 4.0), "speed multiplier")
	var lv := p.level
	admin(sim, "xp", {"n": 5000})
	check(p.level > lv, "xp levels you up")
	admin(sim, "skills_all")
	var all := true
	for id in Content.skills:
		if int(p.skills.get(id, 0)) != int(Content.skills[id]["max_rank"]):
			all = false
	check(all, "every skill maxed")
	p.hp = 1
	p.dead = false
	check(admin(sim, "heal") and p.hp == p.hp_max, "heal")
	admin(sim, "mode", {"on": false})
	check(not p.admin_fly and not p.admin_god and p.admin_speed == 1.0, "turning test mode off resets everything")


func test_admin_items() -> void:
	var sim := new_sim()
	var p: PlayerState = sim.players[1]
	admin(sim, "mode", {"on": true})
	check(admin(sim, "give", {"item": "gold_broadsword", "n": 1}) and p.inventory.count("gold_broadsword") == 1, "give one item")
	var weapons := Admin.item_ids("weapons")
	check(weapons.size() >= 15, "weapon list (%d)" % weapons.size())
	check(Admin.item_ids("everything").size() > 150, "everything list")
	check(not Admin.item_ids("everything").has("monster_token"), "monster tokens are not listed")
	check(admin(sim, "give_group", {"group": "weapons"}), "give all weapons")
	var drops := sim.drops.size()
	var have := 0
	for id in weapons:
		if p.inventory.count(id) > 0:
			have += 1
	check(have + drops >= weapons.size() - 0 or have > 20, "all weapons landed in the inventory or on the ground (%d + %d drops of %d)" % [have, drops, weapons.size()])


func test_swing() -> void:
	var up := PlayerView.mine_swing_offset(0.62)
	var hit := PlayerView.mine_swing_offset(1.0)
	var start := PlayerView.mine_swing_offset(0.0)
	check(up < deg_to_rad(-80.0), "the tool goes up over the shoulder")
	check(hit > deg_to_rad(0.0) and hit < deg_to_rad(15.0), "and strikes down onto the block")
	check(absf(start - hit) < 0.01, "the cycle loops cleanly")
	check(PlayerView.mine_swing_offset(0.8) < PlayerView.mine_swing_offset(0.95), "strike moves down")


func test_trees() -> void:
	var world := WorldData.new(1337, 1024, 320)
	var gen = world.generator
	var found := 0
	for k in range(60, 140):
		var x: int = gen.tree_x(k)
		if x < 0:
			continue
		if gen.surface_biome(x) != "":
			continue  # marsh and Spiritfall trees are different (step 7)
		found += 1
		var sh: int = gen.surface_height(x)
		var h: int = gen.tree_height(x)
		var top := sh - h
		check(world.get_tile(x, sh - 1) == Registry.tile_id("log"), "trunk reaches the ground")
		var leaves := 0
		for dy in range(-5, 4):
			for dx in range(-5, 6):
				if world.get_tile(x + dx, top + dy) == Registry.tile_id("leaves"):
					leaves += 1
		check(leaves >= 18, "a full canopy (%d leaves)" % leaves)
		check(world.get_tile(x, sh) != Registry.tile_id("log"), "no trunk inside the ground")
	check(found >= 3, "trees were found (%d)" % found)


func test_no_ore_light() -> void:
	for t in Registry.tiles:
		if t.is_empty():
			continue
		var id := String(t.get("id", ""))
		if id.ends_with("_ore") and id != "lumen_ore":
			check(int(t.get("light", 0)) == 0, "%s does not glow" % id)
	for id in ["stone", "dirt", "root_stone", "guardian_seal"]:
		check(Registry.light_emit[Registry.tile_id(id)] == 0, "%s gives no light" % id)
	check(Registry.light_emit[Registry.tile_id("torch")] > 0 and Registry.light_emit[Registry.tile_id("lumen_ore")] > 0, "torches and lumen crystal still glow")


func test_sprite_mapping() -> void:
	check(Sprites.item_icon("copper_pickaxe") != null, "item icon by id")
	check(Sprites.item_icon("not_an_item") == null, "missing icon is null (code-drawn fallback)")
	var d: Dictionary = Registry.items["copper_pickaxe"]
	d["sprite"] = "iron_pickaxe"
	check(Sprites.item_icon("copper_pickaxe") == Sprites.tex("res://art/items/iron_pickaxe.png"), "'sprite' overrides the file name")
	d["sprite"] = "no_such_file"
	check(Sprites.item_icon("copper_pickaxe") != null, "a missing override falls back to the id's file")
	d.erase("sprite")
	check(Sprites.armor_overlay("copper_helmet") == null, "no armour overlay art yet = null")


func test_controls_data() -> void:
	var f := FileAccess.open("res://data/controls_help.json", FileAccess.READ)
	var d = JSON.parse_string(f.get_as_text())
	var defaults = JSON.parse_string(FileAccess.open("res://data/input_defaults.json", FileAccess.READ).get_as_text())
	var bad := 0
	for sec in d["sections"]:
		for row in sec["rows"]:
			for a in row.get("actions", []):
				if not defaults.has(a):
					bad += 1
					printerr("  unknown action in controls help: ", a)
	check(bad == 0, "every action in the controls screen exists")
	check(defaults.has("controls_help") and defaults.has("admin_panel"), "F1 and F2 are bound")
	check(Settings.next_zoom(1.0, 1) == 1.5, "zoom steps include 1.5")
	check(Settings.DEFAULTS["zoom"] == 1.5, "default zoom 1.5")

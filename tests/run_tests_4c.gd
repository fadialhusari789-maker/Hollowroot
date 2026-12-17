extends SceneTree
## Step 4c tests: falling trees, the 100-node skill tree and its demo limit, the big item batch.
##   godot --headless --path . --script tests/run_tests_4c.gd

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
	for m in ["tree_fall", "skill_tree", "items", "recipes", "worldgen", "furniture"]:
		print("== ", m)
		call("test_" + m)
	print("\n4c: passed %d, failed %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func flat_sim() -> Simulation:
	var sim := Simulation.new(7, 256, 200)
	sim.add_player(1)
	for x in range(100, 161):
		for y in range(70, 112):
			sim.world.set_tile(x, y, 0 if y < 100 else Registry.tile_id("stone"))
	var p: PlayerState = sim.players[1]
	p.pos = Vector2(130 * T + 1, 100 * T - p.size.y - 1)
	for id in sim.creatures.keys():
		sim.combat.remove_creature(id, "test")
	return sim


func test_tree_fall() -> void:
	var sim := flat_sim()
	var log_id := Registry.tile_id("log")
	for i in 8:
		sim.world.set_tile(120, 99 - i, log_id)
	var leaves := Registry.tile_id("leaves")
	for dx in range(-2, 3):
		sim.world.set_tile(120 + dx, 91, leaves)
	var falls: Array = []
	sim.tree_fell.connect(func(ev): falls.append(ev))
	var landed: Array = []
	sim.tree_landed.connect(func(ev, pos): landed.append(pos))
	sim.break_tile(120, 99, true)
	check(falls.size() == 1 and sim.falling_trees.size() == 1, "chopping starts one falling tree")
	var ev: Dictionary = falls[0]
	check(ev["tiles"].size() >= 7 + 5, "trunk and canopy are part of the falling piece (%d)" % ev["tiles"].size())
	check(sim.world.get_tile(120, 98) == 0 and sim.world.get_tile(120, 91) == 0, "the felled tiles left the world at once")
	check(ev["dur"] > 0.9 and ev["dur"] < 2.5, "fall takes a visible time (%.2f s)" % ev["dur"])
	var wood0 := 0
	for d in sim.drops.values():
		if d["item"] == "wood":
			wood0 += int(d["n"])
	check(wood0 <= 1, "only the stump's wood drops straight away")
	sim.tick()
	check(landed.is_empty(), "not landed after one tick")
	for i in int(float(ev["dur"]) * 60.0) + 3:
		sim.tick()
	check(landed.size() == 1 and sim.falling_trees.is_empty(), "the tree lands and the record ends")
	var wood1 := 0
	for d in sim.drops.values():
		if d["item"] == "wood":
			wood1 += int(d["n"])
	check(wood1 >= 7, "the wood drops when it lands (%d)" % wood1)
	check(TreeFallView.fall_angle(0.0) == 0.0 and absf(TreeFallView.fall_angle(1.0) - PI * 0.5) < 0.001, "angle runs 0 to 90 degrees")
	var mono := true
	var prev := 0.0
	for i in range(0, 80):
		var a := TreeFallView.fall_angle(float(i) / 100.0)
		mono = mono and a >= prev - 0.0001
		prev = a
	check(mono, "the tree tilts further as it falls")


func test_skill_tree() -> void:
	check(Content.skills.size() >= 100, "at least 100 skill nodes (%d)" % Content.skills.size())
	check(Content.skill_branches.size() == 6, "six branches")
	var per := {}
	var demo_nodes := 0
	for id in Content.skills:
		var n: Dictionary = Content.skills[id]
		per[n["branch"]] = int(per.get(n["branch"], 0)) + 1
		check(int(n["col"]) >= 0 and int(n["col"]) <= 2 and int(n["row"]) >= 0 and int(n["row"]) <= 6, "%s sits on the 3 x 7 grid" % id)
		for req in n["requires"]:
			check(Content.skills.has(req["id"]) and int(Content.skills[req["id"]]["row"]) < int(n["row"]), "%s: requirement is an earlier row" % id)
		if bool(n["in_demo"]):
			demo_nodes += 1
			check(not n["modifiers"].is_empty(), "demo node %s does something" % id)
			for m in n["modifiers"]:
				check(Registry.player.has(m["stat"]) or m["stat"] in ["energy_max", "ground_accel"], "node %s: stat %s exists" % [id, m["stat"]])
	for b in per:
		check(per[b] >= 17, "branch %s has %d nodes" % [b, per[b]])
	check(demo_nodes >= 40 and demo_nodes < Content.skills.size() / 2, "the demo opens a part of the tree (%d nodes)" % demo_nodes)
	var sim := flat_sim()
	var p: PlayerState = sim.players[1]
	p.skill_points = 50
	for id in ["m_crit", "a_haul", "m_legend", "e_frost"]:
		check(Progression.why_not(p, id) == "demo", "%s is shown but not open in the demo" % id)
		check(not sim.submit_command(1, {"t": "skill_buy", "id": id}), "%s cannot be bought" % id)
	check(p.skill_points == 50, "no points spent on locked nodes")
	check(sim.submit_command(1, {"t": "skill_buy", "id": "x_pick"}), "an Explorer node works")
	check(absf(sim.player_stat(p, "mine_speed") - 1.08) < 0.001, "Prospector adds mining speed")
	check(sim.submit_command(1, {"t": "skill_buy", "id": "s_hp"}) and p.hp_max == 110, "Vitality adds health")


func test_items() -> void:
	var n := 0
	for id in Registry.items:
		n += 1
	check(n >= 180, "at least 180 items (%d)" % n)
	for id in ["silver_bar", "silver_sword", "iron_broadsword", "gold_dagger", "mushroom_staff", "silver_helmet", "wood_chestplate", "slime_greaves", "bat_helmet", "life_crystal", "super_potion", "elder_salve", "gold_charm", "sunstone_block", "campfire", "iron_chest"]:
		check(Registry.items.has(id), "item %s exists" % id)
	for id in Registry.items:
		var d: Dictionary = Registry.items[id]
		if d.has("weapon"):
			check(float(d["weapon"]["damage"]) > 0 and float(d["weapon"]["cooldown"]) > 0, "weapon %s has damage and cooldown" % id)
		if d.has("armor"):
			check(Content.equip_sets.has(String(d["armor"].get("set", "none"))) or not d["armor"].has("set"), "armor %s has its set" % id)
	# progression: each tier's sword beats the one before
	var order := ["wood_sword", "copper_sword", "iron_sword", "silver_sword", "gold_sword"]
	for i in range(1, order.size()):
		check(float(Registry.items[order[i]]["weapon"]["damage"]) > float(Registry.items[order[i - 1]]["weapon"]["damage"]), "%s hits harder than %s" % [order[i], order[i - 1]])
	for s in ["wood", "copper", "iron", "silver", "gold"]:
		var total := 0
		for part in ["helmet", "chestplate", "greaves"]:
			total += int(Registry.items["%s_%s" % [s, part]]["armor"]["defense"])
		check(total > 0, "%s armor has defense" % s)
	check(Content.equip_sets.has("silver") and Content.equip_sets.has("mushroom"), "new armor sets exist")


func test_recipes() -> void:
	var seen := {}
	for r in Content.recipes:
		check(not seen.has(r["id"]), "recipe id %s is unique" % r["id"])
		seen[r["id"]] = 1
		check(Registry.items.has(r["out"]), "recipe %s makes a real item" % r["id"])
		for ing in r["ingredients"]:
			check(Registry.items.has(ing["id"]), "recipe %s ingredient %s exists" % [r["id"], ing["id"]])
		check(String(r["station"]) == "" or Content.station_names.has(String(r["station"])), "recipe %s station %s has a name" % [r["id"], r["station"]])
		check(Content.categories.has(String(r["cat"])), "recipe %s category %s is listed" % [r["id"], r["cat"]])
	check(Content.recipes.size() >= 150, "at least 150 recipes (%d)" % Content.recipes.size())
	var stations := {}
	for o in Registry.objects.values():
		if o.has("station"):
			stations[o["station"]] = 1
	for s in ["alchemy_table", "cooking_pot", "sawmill"]:
		check(stations.has(s), "station %s can be placed" % s)


func test_worldgen() -> void:
	var sim := Simulation.new(11, 480, 300)
	var silver := Registry.tile_id("silver_ore")
	var found := 0
	var copper := 0
	for cy in range(0, 300 / WorldData.CHUNK_SIZE + 1):
		for cx in range(0, 480 / WorldData.CHUNK_SIZE + 1):
			var data := sim.world.get_chunk(cx, cy)
			for v in data:
				var id: int = v & WorldData.TILE_MASK
				if id == silver:
					found += 1
				elif id == Registry.tile_id("copper_ore"):
					copper += 1
	check(found > 20, "silver ore appears underground (%d tiles, %d copper)" % [found, copper])
	check(Registry.items["silver_ore"].get("material", false) and Registry.tile_def(silver).get("drops", "") == "silver_ore", "silver ore drops silver ore")


func test_furniture() -> void:
	var sim := flat_sim()
	var p: PlayerState = sim.players[1]
	for id in ["iron_chest", "campfire", "stone_table", "bookcase", "alchemy_table", "gold_door"]:
		var def := Registry.object_def(id)
		check(not def.is_empty(), "object %s defined" % id)
		var img := TileAtlas.object_image(id, def["states"].keys()[0])
		check(img.get_width() == int(def["size"][0]) * T and img.get_height() == int(def["size"][1]) * T, "%s art has the right size" % id)
	var tx := 125
	p.inventory.slots[0] = {"id": "campfire", "n": 1}
	p.selected_slot = 0
	check(sim.objects.placement_problem("campfire", Vector2i(tx, 99)) == "", "a campfire can stand on the ground")
	check(sim.objects.placement_problem("campfire", Vector2i(tx, 90)) == "support", "but not float in the air")
	check(Registry.light_emit[Registry.object_tile("campfire", "idle", 0, 0)] > 0, "the campfire gives light")

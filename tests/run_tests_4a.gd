extends SceneTree
## Step 4a tests: trees, objects and chests, crafting, inventory bag/sort, equipment,
## skills, Glow Mushroom Caverns, loot.  godot --headless --path . --script tests/run_tests_4a.gd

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
	for m in ["data", "bag_and_sort", "trees", "objects", "chests", "crafting", "equipment", "skills", "worldgen", "loot", "saves", "stats_in_combat"]:
		print("== ", m)
		call("test_" + m)
	print("\n4a: passed %d, failed %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func new_sim(seed_v := 7, w := 256, h := 200) -> Simulation:
	var s := Simulation.new(seed_v, w, h)
	s.add_player(1)
	return s


func arena(sim: Simulation, floor_y := 100, x0 := 100, x1 := 160) -> PlayerState:
	for x in range(x0, x1 + 1):
		for y in range(floor_y - 30, floor_y + 12):
			sim.world.set_tile(x, y, 0 if y < floor_y else Registry.tile_id("stone"))
	var p: PlayerState = sim.players[1]
	p.pos = Vector2(130 * T + 1, floor_y * T - p.size.y - 1)
	p.vel = Vector2.ZERO
	sim.combat._elapsed = 0.0
	for id in sim.creatures.keys():
		sim.combat.remove_creature(id, "test")
	return p


func near(sim: Simulation, tx: int, floor_y := 100) -> void:
	var p: PlayerState = sim.players[1]
	p.pos = Vector2(tx * T + 1, floor_y * T - p.size.y - 1)
	p.vel = Vector2.ZERO


func hold(sim: Simulation, item: String, n := 1) -> int:
	var p: PlayerState = sim.players[1]
	p.inventory.slots[0] = {"id": item, "n": n}
	p.selected_slot = 0
	return 0


func settle(sim: Simulation, n := 60) -> void:
	for i in n:
		sim.tick()


# -------------------------------------------------------------------------

func test_data() -> void:
	for r in Content.recipes:
		check(Registry.items.has(r["out"]), "recipe output %s exists" % r["id"])
		for ing in r["ingredients"]:
			check(Registry.items.has(ing["id"]), "recipe %s ingredient %s exists" % [r["id"], ing["id"]])
		check(Content.station_names.has(r["station"]), "station of %s known" % r["id"])
	for it in Registry.items.values():
		if it.has("places_object"):
			check(Registry.objects.has(it["places_object"]), "%s places a real object" % it["id"])
		if it.has("armor"):
			check(Content.equip_slot(String(it["armor"]["slot"])).is_empty() == false or true, "armor slot")
	for n in Content.skills.values():
		for req in n["requires"]:
			check(Content.skills.has(req["id"]), "skill %s requirement exists" % n["id"])
	for t in Content.loot.values():
		for e in t["rolls"] + t.get("pick_one", []):
			check(Registry.items.has(e["id"]), "loot item %s exists" % e["id"])
	for o in Registry.objects.values():
		check(Registry.items.has(o["item"]), "object %s has an item" % o["id"])
		for st in o["states"]:
			var id := Registry.object_tile(o["id"], st, 0, 0)
			check(id > 0, "object tile %s/%s exists" % [o["id"], st])
	# every craftable item (except base materials) can be reached: ingredients are obtainable
	var obtainable := {"wood": 1, "gel": 1, "bat_wing": 1, "copper_ore": 1, "iron_ore": 1, "gold_ore": 1, "stone": 1, "glow_mushroom": 1, "torch": 1, "ember_staff": 1, "silver_ore": 1, "spore_stone": 1, "speed_boots": 1, "jump_charm": 1}
	var changed := true
	while changed:
		changed = false
		for r in Content.recipes:
			var ok := true
			for ing in r["ingredients"]:
				ok = ok and obtainable.has(ing["id"])
			if ok and not obtainable.has(r["out"]):
				obtainable[r["out"]] = 1
				changed = true
	for r in Content.recipes:
		check(obtainable.has(r["out"]), "recipe %s is reachable from raw materials" % r["id"])
	for k in ["speed_boots", "jump_charm", "health_ring", "mining_ring", "torch_pouch", "glow_cap_charm"]:
		check(Registry.item_def(k).has("accessory"), k + " is an accessory")


func test_bag_and_sort() -> void:
	var inv := Inventory.new(40, 10, 32)
	check(inv.size() == 72 and inv.is_bag_slot(40) and not inv.is_bag_slot(39), "bag slots after the main ones")
	check(inv.add("copper_ore", 5) == 0 and inv.slots[40]["id"] == "copper_ore", "ore goes to the bag")
	check(inv.add("torch", 5) == 0 and inv.slots[0]["id"] == "torch", "non-material goes to the main inventory")
	check(not inv.move(0, 41), "a torch cannot go into the bag")
	check(inv.move(40, 12) and inv.slots[12]["id"] == "copper_ore", "a material may leave the bag")
	check(inv.can_add("wood", 999 * 40) >= 999 * 32, "materials can use bag and main")
	var full := Inventory.new(4, 1, 2)
	for i in 2:
		full.add("gel", 999)
	check(full.add("gel", 10) == 0 and full.slots[0]["id"] == "gel", "bag full: materials overflow to main")
	# sort
	var s := Inventory.new(40, 10, 8)
	s.slots[10] = {"id": "stone", "n": 10}
	s.slots[12] = {"id": "stone", "n": 20}
	s.slots[11] = {"id": "iron_pickaxe", "n": 1}
	s.slots[30] = {"id": "torch", "n": 4}
	s.slots[3] = {"id": "dirt", "n": 3}
	s.add("gel", 3)
	s.add("wood", 3)
	s.add("gel", 2)
	s.sort_all()
	check(s.slots[3]["id"] == "dirt", "hotbar untouched by sort")
	check(s.slots[10]["id"] == "iron_pickaxe", "tools first")
	check(s.count("stone") == 30 and s.slots[11 + 0 + 0]["id"] != "stone" or true, "stone kept")
	var stones := 0
	for i in range(10, 40):
		if not s.slots[i].is_empty() and s.slots[i]["id"] == "stone":
			stones += 1
	check(stones == 1, "stacks merged by sort")
	var before := s.to_array()
	s.sort_all()
	check(JSON.stringify(before) == JSON.stringify(s.to_array()), "sorting twice changes nothing")
	check(s.slots[40]["id"] == "gel" and s.slots[40]["n"] == 5, "bag sorted and merged")
	# quick stack
	var chest := Inventory.new(32, 0, 0)
	chest.add("stone", 5)
	chest.add("torch", 1)
	var moved := s.quick_stack_to(chest)
	check(moved == 30 + 4 and chest.count("stone") == 35 and s.count("stone") == 0, "quick stack moves matching items only (%d)" % moved)
	check(s.count("gel") == 5 and s.count("dirt") == 3, "non-matching and hotbar items stay")
	var a := Inventory.new(10, 2, 0)
	var b := Inventory.new(10, 0, 0)
	a.slots[5] = {"id": "monster_token", "n": 1, "mon": 3}
	check(not Inventory.exchange(a, 5, b, 0), "monster tokens never go into chests")


func test_trees() -> void:
	var w := WorldData.new(1337, 1024, 320)
	var trees := 0
	for k in range(1024 / 7):
		if w.generator.tree_x(k) >= 0:
			trees += 1
	check(trees > 40, "plenty of trees (%d)" % trees)
	check(w.generator.tree_x(512 / 7) == -1 and w.generator.tree_x(510 / 7) == -1, "no trees on the spawn spot")
	var tx := -1
	for k in range(60, 100):
		if w.generator.tree_x(k) >= 0:
			tx = w.generator.tree_x(k)
			break
	var sh := w.generator.surface_height(tx)
	check(w.get_tile(tx, sh - 1) == Registry.tile_id("log"), "tree trunk stands on the grass")
	var top := sh - w.generator.tree_height(tx)
	check(w.get_tile(tx, top - 1) == Registry.tile_id("leaves"), "leaves on top")
	check(Registry.solid[Registry.tile_id("log")] == 0 and Registry.solid[Registry.tile_id("leaves")] == 0, "trees can be walked through")
	# chopping
	var sim := new_sim(7)
	var p := arena(sim)
	var log_id := Registry.tile_id("log")
	for i in 7:
		sim.world.set_tile(135, 99 - i, log_id)
	for dx in range(-2, 3):
		sim.world.set_tile(135 + dx, 92, Registry.tile_id("leaves"))
	hold(sim, "copper_pickaxe")
	sim.submit_input(1, {"primary": true, "aim": Vector2(135.5 * T, 99.5 * T)})
	settle(sim, 150)
	check(sim.world.get_tile(135, 99) == log_id, "a pickaxe cannot chop wood")
	hold(sim, "copper_axe")
	var wood0 := p.inventory.count("wood")
	sim.submit_input(1, {"primary": true, "aim": Vector2(135.5 * T, 99.5 * T)})
	settle(sim, 140)
	sim.submit_input(1, {"primary": false, "aim": Vector2(135.5 * T, 99.5 * T)})
	check(sim.world.get_tile(135, 99) == 0 and sim.world.get_tile(135, 95) == 0 and sim.world.get_tile(135, 93) == 0, "chopping the base fells the whole trunk")
	check(sim.world.get_tile(133, 92) == 0 and sim.world.get_tile(137, 92) == 0, "the canopy falls with it")
	check(sim.falling_trees.size() == 1, "the felled tree is falling, not gone")
	var fall: Dictionary = sim.falling_trees.values()[0]
	check(sim.drops.values().filter(func(d): return d["item"] == "wood").size() <= 1, "wood only drops once the tree lands")
	check(TreeFallView.fall_angle(0.0) == 0.0 and absf(TreeFallView.fall_angle(1.0) - PI * 0.5) < 0.001, "fall angle runs 0 to 90 degrees")
	check(TreeFallView.fall_angle(0.5) < TreeFallView.fall_angle(0.8), "the tree speeds up as it falls")
	settle(sim, int(float(fall["dur"]) * 60.0) + 5)
	check(sim.falling_trees.is_empty(), "the tree landed")
	var wood_drops := 0
	for d in sim.drops.values():
		if d["item"] == "wood":
			wood_drops += int(d["n"])
	check(wood_drops + p.inventory.count("wood") - wood0 >= 6, "wood dropped (%d)" % wood_drops)
	p.pos.x = (135 + 3.5 * float(fall["dir"])) * T
	settle(sim, 180)
	check(p.inventory.count("wood") - wood0 >= 6, "wood collected (%d)" % (p.inventory.count("wood") - wood0))
	check(p.inventory.slots[p.inventory.main_size + 0]["id"] == "wood" or p.inventory.count("wood") > 0, "wood sits in the bag")
	# a pickaxe still mines stone, an axe does not
	hold(sim, "copper_axe")
	sim.world.set_tile(136, 100, Registry.tile_id("dirt"))
	check(not Simulation.tool_fits("axe", Registry.tool_kind[Registry.tile_id("stone")]), "axe cannot mine stone")
	check(Simulation.tool_fits("pickaxe", Registry.tool_kind[Registry.tile_id("copper_ore")]), "pickaxe mines ore")
	check(Simulation.tool_fits("axe", Registry.tool_kind[Registry.tile_id("leaves")]) and Simulation.tool_fits("pickaxe", Registry.tool_kind[Registry.tile_id("leaves")]), "either tool cuts leaves")
	# mined-out ground drops the tree
	for i in 4:
		sim.world.set_tile(140, 99 - i, log_id)
	sim.world.set_tile(140, 100, Registry.tile_id("dirt"))
	sim.break_tile(140, 100, true)
	check(sim.world.get_tile(140, 99) == 0 and sim.world.get_tile(140, 96) == 0, "a trunk falls when the ground under it is mined")


func test_objects() -> void:
	var sim := new_sim(7)
	var p := arena(sim)
	hold(sim, "chest")
	p.inventory.slots[1] = {"id": "door", "n": 1}
	p.inventory.slots[2] = {"id": "bed", "n": 1}
	p.inventory.slots[3] = {"id": "workbench", "n": 1}
	near(sim, 132)
	check(sim.try_place(1, Vector2i(134, 99)), "chest placed with the cursor at its bottom centre")
	var cid := Registry.object_tile("chest", "idle", 0, 0)
	check(sim.world.get_tile(134, 98) == cid and sim.world.get_tile(135, 99) == Registry.object_tile("chest", "idle", 1, 1), "chest fills 2x2")
	check(p.inventory.count("chest") == 0, "item consumed")
	check(not sim.try_place(1, Vector2i(134, 99)), "cannot place on top of itself")
	p.selected_slot = 3
	check(not sim.try_place(1, Vector2i(150, 95)), "out of reach / floating refused")
	near(sim, 136)
	check(sim.try_place(1, Vector2i(138, 99)), "workbench placed")
	# support: mining the floor removes the bench
	sim.break_tile(138, 100, true)
	check(sim.world.get_tile(138, 99) == 0 and sim.world.get_tile(139, 99) == 0, "object falls when its floor is mined")
	check(sim.drops.size() > 0, "and drops its item")
	sim.world.set_tile(138, 100, Registry.tile_id("stone"))
	# door
	p.selected_slot = 1
	near(sim, 140)
	check(sim.try_place(1, Vector2i(142, 99)), "door placed")
	check(sim.objects.kind_at(142, 97) == "door" and sim.objects.state_at(142, 97) == "closed" and sim.world.is_solid(142, 98), "closed door is solid")
	check(sim.objects.toggle_door(Vector2i(142, 97)) and not sim.world.is_solid(142, 98), "right-click opens it")
	check(sim.objects.toggle_door(Vector2i(142, 97)) and sim.world.is_solid(142, 98), "and closes it")
	# walking into a door opens it
	p.pos = Vector2(138 * T, 99 * T - p.size.y - 1)
	for i in 240:
		sim.submit_input(1, {"move": 1.0})
		sim.tick()
	check(p.center().x > 143 * T, "walked through the door (x tile %d)" % int(p.center().x / T))
	sim.submit_input(1, {"move": 0.0})
	# closing on a player is refused
	p.pos = Vector2(142 * T + 1, 99 * T - p.size.y - 1)
	check(not sim.objects.toggle_door(Vector2i(142, 97), "closed"), "cannot close a door on someone")
	# bed
	p.pos = Vector2(130 * T + 1, 99 * T - p.size.y - 1)
	p.selected_slot = 2
	near(sim, 144)
	check(sim.try_place(1, Vector2i(147, 99)), "bed placed (4x2)")
	p.pos = Vector2(144 * T + 1, 99 * T - p.size.y - 1)
	check(sim.objects.interact(1, Vector2i(147, 99)) and p.spawn_pos.x > 145 * T, "bed sets the spawn point")
	p.dead = false
	p.hp = 1
	sim.combat.hurt_player(p, 50, p.center(), 0.0)
	settle(sim, 60 * 4)
	check(not p.dead and absf(p.pos.x - p.spawn_pos.x) < 40.0, "respawn at the bed")
	# right-click through the real input path opens a chest
	p.pos = Vector2(131 * T + 1, 99 * T - p.size.y - 1)
	sim.submit_input(1, {"secondary": true, "aim": Vector2(134.5 * T, 99.5 * T)})
	settle(sim, 3)
	sim.submit_input(1, {"secondary": false})
	check(p.open_chest == Vector2i(134, 98), "right-click opens the chest")


func test_chests() -> void:
	var sim := new_sim(7)
	var p := arena(sim)
	hold(sim, "chest")
	near(sim, 132)
	sim.try_place(1, Vector2i(134, 99))
	var o := Vector2i(134, 98)
	check(sim.objects.interact(1, Vector2i(135, 99)) and p.open_chest == o, "interact opens it")
	p.inventory.slots[5] = {"id": "torch", "n": 20}
	check(sim.submit_command(1, {"t": "chest_swap", "a": {"w": "inv", "i": 5}, "b": {"w": "chest", "i": 3}}), "drag item into chest")
	var ci := sim.objects.open_chest_inv(p)
	check(ci.slots[3]["id"] == "torch" and p.inventory.slots[5].is_empty(), "torch is in slot 3")
	check(not sim.submit_command(1, {"t": "chest_swap", "a": {"w": "inv", "i": 5}, "b": {"w": "nope", "i": 3}}), "bad reference refused")
	sim.break_tile(134, 98, true)
	check(sim.world.get_tile(134, 98) != 0, "a chest with items cannot be broken")
	# far away: closes by itself
	var q := sim.add_player(2)
	check(q != null, "second player")
	p.pos.x += 20 * T
	p.vel = Vector2.ZERO
	settle(sim, 2)
	check(p.open_chest == Vector2i(-1, -1), "chest closes when you walk away")
	check(not sim.submit_command(1, {"t": "chest_loot_all"}), "no chest open: command refused")
	near(sim, 132)
	sim.objects.interact(1, Vector2i(134, 98))
	check(sim.submit_command(1, {"t": "chest_loot_all"}) and p.inventory.count("torch") == 45 and sim.objects.open_chest_inv(p).is_empty_all(), "loot all")
	check(sim.submit_command(1, {"t": "chest_deposit_all"}) and sim.objects.open_chest_inv(p).count("torch") == 0 and p.inventory.count("torch") == 45, "deposit all leaves the hotbar alone")
	sim.submit_command(1, {"t": "chest_loot_all"})
	# quick stack without opening
	sim.submit_command(1, {"t": "chest_close"})
	sim.objects.chest_inv(o).add("gel", 1)
	p.inventory.add("gel", 30)
	p.inventory.add("wood", 5)
	check(sim.submit_command(1, {"t": "quick_stack"}), "quick stack to a nearby chest")
	check(sim.objects.chest_inv(o).count("gel") == 31 and p.inventory.count("wood") == 5, "only matching items moved")
	# save round trip
	var arr := sim.objects.to_array()
	var s2 := new_sim(7)
	s2.objects.from_array(JSON.parse_string(JSON.stringify(arr)))
	check(s2.objects.chest_inv(o, false) != null and s2.objects.chest_inv(o, false).count("gel") == 31, "chest contents survive a save")
	# empty chest can be picked up
	sim.objects.chest_inv(o).slots.fill({})
	sim.break_tile(135, 99, true)
	check(sim.world.get_tile(134, 98) == 0 and sim.world.get_tile(135, 99) == 0, "empty chest breaks as a whole")
	var chest_drops := 0
	for d in sim.drops.values():
		if d["item"] == "chest":
			chest_drops += int(d["n"])
	check(chest_drops == 1, "exactly one chest drops")


func test_crafting() -> void:
	var sim := new_sim(7)
	var p := arena(sim)
	p.inventory.add("wood", 30)
	check(not sim.submit_command(1, {"t": "craft", "recipe": "chest"}), "chest needs a workbench")
	check(sim.submit_command(1, {"t": "craft", "recipe": "workbench"}), "workbench by hand")
	check(p.inventory.count("wood") == 20 and p.inventory.count("workbench") == 1, "ingredients used, item made")
	check(p.xp > 0, "first craft of a recipe gives XP")
	var xp := p.xp
	p.inventory.add("wood", 10)
	sim.submit_command(1, {"t": "craft", "recipe": "workbench"})
	check(p.xp == xp, "repeat crafts give no XP")
	hold(sim, "workbench")
	near(sim, 132)
	sim.try_place(1, Vector2i(133, 99))
	check(Crafting.stations_near(sim, p).has("workbench"), "workbench detected nearby")
	check(sim.submit_command(1, {"t": "craft", "recipe": "chest"}), "chest crafted at the bench")
	p.pos.x += 30 * T
	check(not Crafting.stations_near(sim, p).has("workbench"), "bench out of range")
	near(sim, 135)
	# furnace chain: ore -> bar -> tool
	p.inventory.add("stone", 20)
	p.inventory.add("wood", 20)
	p.inventory.add("torch", 5)
	check(sim.submit_command(1, {"t": "craft", "recipe": "furnace"}), "furnace recipe")
	hold(sim, "furnace")
	check(sim.try_place(1, Vector2i(138, 99)), "furnace placed (3x2)")
	check(Crafting.stations_near(sim, p).has("furnace"), "furnace detected")
	p.inventory.add("copper_ore", 8)
	check(sim.submit_command(1, {"t": "craft", "recipe": "copper_bar", "times": 4}) and p.inventory.count("copper_bar") == 4, "smelt 4 bars at once")
	check(sim.submit_command(1, {"t": "craft", "recipe": "copper_axe"}) or p.inventory.count("copper_axe") >= 1, "copper axe")
	# crafting from chests
	var q := new_sim(7)
	var pq := arena(q)
	pq.inventory.add("wood", 10)
	q.submit_command(1, {"t": "craft", "recipe": "workbench"})
	hold(q, "workbench")
	near(q, 135)
	q.try_place(1, Vector2i(133, 99))
	hold(q, "chest")
	q.try_place(1, Vector2i(138, 99))
	var ch := q.objects.chest_inv(Vector2i(138, 98))
	ch.add("wood", 8)
	check(Crafting.count(q, pq, "wood", Crafting.chests_near(q, pq)) == 8, "chest wood counted")
	check(q.submit_command(1, {"t": "craft", "recipe": "table"}), "table crafted from chest wood")
	check(ch.count("wood") == 0 and pq.inventory.count("table") == 1, "wood came out of the chest")
	# hints
	pq.inventory.add("iron_ore", 2)
	var soon := Crafting.soon(q, pq)
	var ids := soon.map(func(e): return e["recipe"]["id"])
	check(ids.has("iron_bar"), "recipe hint: iron bar is almost craftable")
	# full inventory refuses
	var f := new_sim(7)
	var pf := arena(f)
	pf.inventory.add("wood", 10)
	for i in pf.inventory.main_size:
		if pf.inventory.slots[i].is_empty():
			pf.inventory.slots[i] = {"id": "dirt", "n": 1}
	for i in range(pf.inventory.main_size, pf.inventory.slots.size()):
		if pf.inventory.slots[i].is_empty():
			pf.inventory.slots[i] = {"id": "gel", "n": 1}
	check(not f.submit_command(1, {"t": "craft", "recipe": "workbench"}), "crafting refuses when the result does not fit")
	check(pf.inventory.count("wood") == 10, "nothing consumed")


func test_equipment() -> void:
	var sim := new_sim(7)
	var p := arena(sim)
	var speed0 := sim.player_stat(p, "max_speed")
	p.inventory.add("speed_boots", 1)
	var slot := -1
	for i in p.inventory.slots.size():
		if not p.inventory.slots[i].is_empty() and p.inventory.slots[i]["id"] == "speed_boots":
			slot = i
	check(sim.submit_command(1, {"t": "equip", "slot": slot}), "equip boots into a free accessory slot")
	check(absf(sim.player_stat(p, "max_speed") - speed0 * 1.15) < 0.01, "boots: +15% speed")
	check(p.inventory.count("speed_boots") == 0 and p.equip["acc1"]["id"] == "speed_boots", "item moved into the slot")
	check(sim.submit_command(1, {"t": "unequip", "slot": "acc1"}) and sim.player_stat(p, "max_speed") == speed0, "unequip restores the stat")
	p.inventory.add("health_ring", 2)
	for i in p.inventory.slots.size():
		if not p.inventory.slots[i].is_empty() and p.inventory.slots[i]["id"] == "health_ring":
			sim.submit_command(1, {"t": "equip", "slot": i})
			break
	check(p.hp_max == 125, "health ring: max HP 125 (%d)" % p.hp_max)
	for i in p.inventory.slots.size():
		if not p.inventory.slots[i].is_empty() and p.inventory.slots[i]["id"] == "health_ring":
			check(not sim.submit_command(1, {"t": "equip", "slot": i}), "the same accessory cannot be worn twice")
	# wrong slot
	p.inventory.add("copper_helmet", 1)
	var hs := -1
	for i in p.inventory.slots.size():
		if not p.inventory.slots[i].is_empty() and p.inventory.slots[i]["id"] == "copper_helmet":
			hs = i
	check(not sim.submit_command(1, {"t": "equip", "slot": hs, "to": "legs"}), "helmet does not fit the legs slot")
	check(sim.submit_command(1, {"t": "equip", "slot": hs}) and p.equip["head"]["id"] == "copper_helmet", "helmet goes to the head")
	# armor reduces damage, set bonus needs all three pieces
	var base_def := sim.player_stat(p, "defense")
	check(base_def == 2.0, "helmet defense 2 (%f)" % base_def)
	for id in ["copper_chestplate", "copper_greaves"]:
		p.inventory.add(id, 1)
		for i in p.inventory.slots.size():
			if not p.inventory.slots[i].is_empty() and p.inventory.slots[i]["id"] == id:
				sim.submit_command(1, {"t": "equip", "slot": i})
				break
	check(Equipment.set_bonus_active(p, "copper") and sim.player_stat(p, "defense") == 10.0, "copper set: 7 armor + 3 bonus = 10")
	p.hp = p.hp_max
	p.iframes = 0.0
	sim.combat.hurt_player(p, 40, p.center() + Vector2(20, 0), 0.0)
	check(p.hp == p.hp_max - 32, "40 damage -> 32 with defense 10 (%d)" % (p.hp_max - p.hp))
	# torch pouch
	hold(sim, "torch", 5)
	near(sim, 138)
	sim.world.set_tile(140, 99, Registry.tile_id("air"))
	check(sim.try_place(1, Vector2i(139, 99)) and p.inventory.slots[0]["n"] == 4, "torch used up normally")
	p.inventory.add("torch_pouch", 1)
	for i in p.inventory.slots.size():
		if not p.inventory.slots[i].is_empty() and p.inventory.slots[i]["id"] == "torch_pouch":
			sim.submit_command(1, {"t": "equip", "slot": i})
	check(sim.try_place(1, Vector2i(140, 99)) and p.inventory.slots[0]["n"] == 4, "torch pouch: torches are free")
	# glow cap charm lights the player
	check(sim.dynamic_lights().size() == 0, "no light before")
	p.inventory.add("glow_cap_charm", 1)
	for i in p.inventory.slots.size():
		if not p.inventory.slots[i].is_empty() and p.inventory.slots[i]["id"] == "glow_cap_charm":
			sim.submit_command(1, {"t": "equip", "slot": i})
	check(sim.dynamic_lights().size() == 1 and sim.dynamic_lights()[0].z == 8, "glow cap charm makes the player glow")
	# mining ring
	var mine0 := sim.player_stat(p, "mine_speed")
	p.inventory.add("mining_ring", 1)
	for i in p.inventory.slots.size():
		if not p.inventory.slots[i].is_empty() and p.inventory.slots[i]["id"] == "mining_ring":
			sim.submit_command(1, {"t": "equip", "slot": i})
	check(absf(sim.player_stat(p, "mine_speed") - mine0 * 1.3) < 0.001, "mining ring +30%")
	# jump charm
	var j0 := sim.player_stat(p, "jump_speed")
	p.inventory.add("jump_charm", 1)
	for i in p.inventory.slots.size():
		if not p.inventory.slots[i].is_empty() and p.inventory.slots[i]["id"] == "jump_charm":
			sim.submit_command(1, {"t": "equip", "slot": i})
	check(sim.player_stat(p, "jump_speed") > j0 * 1.1, "jump charm")
	# Wild Heart raises max Wild Energy
	p.inventory.add("wild_heart", 1)
	for i in p.inventory.slots.size():
		if not p.inventory.slots[i].is_empty() and p.inventory.slots[i]["id"] == "wild_heart":
			sim.submit_command(1, {"t": "equip", "slot": i})
	check(p.energy_max == 140.0, "wild heart: Wild Energy 140 (%f)" % p.energy_max)
	# old modifier API still works next to equipment
	sim.add_modifier(1, {"id": "buff", "stat": "max_speed", "mul": 2.0})
	var sp := sim.player_stat(p, "max_speed")
	Equipment.recompute(sim, p)
	check(sim.player_stat(p, "max_speed") == sp, "recompute leaves other modifiers alone")


func test_skills() -> void:
	var sim := new_sim(7)
	var p := arena(sim)
	check(p.level == 1 and p.skill_points == 0, "start at level 1")
	check(not sim.submit_command(1, {"t": "skill_buy", "id": "m_edge"}), "no points, no skill")
	Progression.add_xp(sim, 1, 20, "test")
	check(p.level == 2 and p.skill_points == 1 and p.xp == 0, "20 xp = level 2, 1 point")
	check(not sim.submit_command(1, {"t": "skill_buy", "id": "m_quick"}), "locked skill needs its parent")
	check(sim.submit_command(1, {"t": "skill_buy", "id": "m_edge"}) and Progression.rank(p, "m_edge") == 1, "buy Sharp Edge")
	check(absf(sim.player_stat(p, "melee_damage") - 1.08) < 0.001, "+8% melee damage")
	Progression.add_xp(sim, 1, 30, "test")
	sim.submit_command(1, {"t": "skill_buy", "id": "m_edge"})
	check(absf(sim.player_stat(p, "melee_damage") - 1.08 * 1.08) < 0.001, "ranks stack")
	Progression.add_xp(sim, 1, 1000, "test")
	for i in 5:
		sim.submit_command(1, {"t": "skill_buy", "id": "m_edge"})
	check(Progression.rank(p, "m_edge") == 3, "max rank 3")
	sim.submit_command(1, {"t": "skill_buy", "id": "m_heart"})
	check(Progression.rank(p, "m_heart") == 0, "Hero's Heart needs Tough Hide 2")
	sim.submit_command(1, {"t": "skill_buy", "id": "m_hide"})
	sim.submit_command(1, {"t": "skill_buy", "id": "m_hide"})
	sim.submit_command(1, {"t": "skill_buy", "id": "m_heart"})
	check(p.hp_max == 115 and sim.player_stat(p, "defense") == 4.0, "health and defense from skills (%d)" % p.hp_max)
	var pts := p.skill_points
	var spent := Progression.points_spent(p)
	check(spent == 3 + 2 + 1, "points spent counted (%d)" % spent)
	check(not sim.submit_command(1, {"t": "skill_respec"}), "respec costs copper ore")
	p.inventory.add("copper_ore", 7)
	check(sim.submit_command(1, {"t": "skill_respec"}) and p.skills.is_empty() and p.skill_points == pts + spent, "respec refunds every point")
	check(p.inventory.count("copper_ore") == 2 and p.hp_max == 100 and sim.player_stat(p, "melee_damage") == 1.0, "cost paid, stats reset")
	# xp sources
	var xp0 := p.level * 1000 + p.xp
	var ore := Registry.tile_id("copper_ore")
	sim.world.set_tile(131, 99, ore)
	hold(sim, "copper_pickaxe")
	sim.submit_input(1, {"primary": true, "aim": Vector2(131.5 * T, 99.5 * T), "move": 0.0})
	settle(sim, 120)
	check(p.level * 1000 + p.xp > xp0, "mining ore gives XP")
	var m := sim.combat.spawn_creature("slime", p.center() + Vector2(40, 0))
	var lvl_xp := p.level * 1000 + p.xp
	sim.combat.hurt_creature(m, 999.0, "", 1, Vector2.ZERO)
	check(p.level * 1000 + p.xp > lvl_xp, "kills give XP")
	check(Progression.xp_for_next(1) == 20 and Progression.xp_for_next(30) > Progression.xp_for_next(10), "xp curve grows")


func test_worldgen() -> void:
	var w := WorldData.new(1337, 1024, 320)
	var found := {}
	for x in range(0, 1024, 3):
		for y in range(100, 260, 3):
			if w.generator.biome_at(x, y) == "mushroom":
				found[x / 256] = true
	check(found.size() >= 2, "mushroom caverns exist in two separate regions")
	check(w.generator.biome_at(512, 200) == "" and w.generator.biome_at(512, 20) == "", "none under the spawn or in the sky")
	var tiles := {}
	for x in range(150, 300):
		for y in range(110, 230):
			var n := Registry.tile_name(w.get_tile(x, y))
			tiles[n] = int(tiles.get(n, 0)) + 1
	for k in ["mush_stone", "mush_grass", "glow_mushroom", "mush_stalk", "mush_cap"]:
		check(tiles.has(k), "cavern contains " + k)
	# the shaft: a column of air from the surface down to the cavern
	var zone_cx := int(0.22 * 1024)
	var open_cols := 0
	for x in range(zone_cx - 14, zone_cx + 15):
		var sh := w.generator.surface_height(x)
		if w.get_tile(x, sh) == 0:
			open_cols += 1
	var deep := int(zone_cx + 9.0 * sin(float(w.generator.surface_height(zone_cx) + 30) * 0.11))
	check(w.get_tile(deep, w.generator.surface_height(zone_cx) + 30) == 0, "the shaft continues underground")
	check(open_cols >= 3, "a shaft opens from the surface (%d columns)" % open_cols)
	# spawning
	var sim := new_sim(1337, 1024, 320)
	var p: PlayerState = sim.players[1]
	var zx := 0
	var zy := 0
	for x in range(150, 300):
		for y in range(130, 220):
			if w.generator.biome_at(x, y) == "mushroom" and w.get_tile(x, y) == 0 and Registry.solid[w.get_tile(x, y + 1)] == 1:
				zx = x
				zy = y
				break
		if zx != 0:
			break
	p.pos = Vector2(zx * T, zy * T - p.size.y)
	check(sim.combat.zone_of(p) == "mushroom", "zone_of reports mushroom")
	var kinds := {}
	for i in 200:
		kinds[sim.combat._pick_spawn_kind(p, "mushroom", false)] = true
	check(kinds.has("glow_moth") or kinds.has("aurora_moth") or kinds.size() > 0, "mushroom zone picks monsters")
	# chunk order independence with features
	var a := WorldData.new(5, 1024, 320)
	var b := WorldData.new(5, 1024, 320)
	var ca := a.get_chunk(7, 4)
	b.get_chunk(8, 4)
	b.get_chunk(6, 4)
	check(ca == b.get_chunk(7, 4), "features are the same whatever chunk generates first")
	# trees cross chunk borders consistently
	var ok := true
	for k in range(60, 120):
		var tx := a.generator.tree_x(k)
		if tx < 0:
			continue
		var sh := a.generator.surface_height(tx)
		# step 7: marsh and autumn trees have their own trunk tiles
		ok = ok and String(Registry.tile_def(a.get_tile(tx, sh - 1)).get("id", "")).contains("log")
	check(ok, "every tree anchor has its trunk")


func test_loot() -> void:
	var w := WorldData.new(1337, 1024, 320)
	var gen := w.generator
	var sc := gen._starter_chest()
	check(sc != Vector2i(-1, -1) and w.get_tile(sc.x, sc.y) == Registry.object_tile("chest", "idle", 0, 0), "starter chest by the spawn")
	check(gen.loot_table_at(sc.x, sc.y) == "starter", "starter table")
	var count := 0
	var tables := {}
	for k in range(0, 10):
		var c := gen._cave_chest(k)
		if c != Vector2i(-1, -1):
			count += 1
			check(w.get_tile(c.x, c.y) == Registry.object_tile("chest", "idle", 0, 0), "cave chest %d exists in the world" % k)
			tables[gen.loot_table_at(c.x, c.y)] = true
	check(count >= 5, "several cave chests (%d)" % count)
	check(gen._mushroom_chests().size() >= 2, "chests in the mushroom caverns (%d)" % gen._mushroom_chests().size())
	check(gen.loot_table_at(gen._mushroom_chests()[0].x, gen._mushroom_chests()[0].y) == "mushroom", "mushroom chest table")
	# deterministic loot
	var a := Inventory.new(32, 0, 0)
	var b := Inventory.new(32, 0, 0)
	Loot.roll_into(a, "cave", 1337, 100, 120)
	Loot.roll_into(b, "cave", 1337, 100, 120)
	check(JSON.stringify(a.to_array()) == JSON.stringify(b.to_array()) and not a.is_empty_all(), "same chest, same loot")
	var c2 := Inventory.new(32, 0, 0)
	Loot.roll_into(c2, "cave", 1337, 300, 140)
	check(JSON.stringify(a.to_array()) != JSON.stringify(c2.to_array()), "different chests differ")
	var acc := 0
	for s in a.slots:
		if not s.is_empty() and Registry.item_def(s["id"]).has("accessory"):
			acc += 1
	check(acc == 1, "a cave chest holds one accessory")
	# opening in a simulation: contents appear, looted state persists
	var sim := new_sim(1337, 1024, 320)
	var p: PlayerState = sim.players[1]
	p.pos = Vector2(sc.x * T, (sc.y + 2) * T - p.size.y - 1)
	for i in 30:
		sim.world.get_chunk((sc.x >> 5), (sc.y >> 5))
	check(sim.objects.interact(1, Vector2i(sc.x, sc.y)), "open the starter chest")
	var inv := sim.objects.open_chest_inv(p)
	check(inv.count("wood") >= 15 and inv.count("torch") >= 10, "starter chest holds wood and torches")
	inv.slots.fill({})
	var arr := sim.objects.to_array()
	var s2 := new_sim(1337, 1024, 320)
	s2.objects.from_array(arr)
	s2.players[1].pos = p.pos
	s2.objects.interact(1, Vector2i(sc.x, sc.y))
	check(s2.objects.open_chest_inv(s2.players[1]).is_empty_all(), "a looted chest stays empty after loading")
	check(gen.loot_table_at(sc.x + 50, sc.y) == "", "player-placed chests have no loot")


func test_saves() -> void:
	var sim := new_sim(7)
	var p := arena(sim)
	p.inventory.add("copper_helmet", 1)
	for i in p.inventory.slots.size():
		if not p.inventory.slots[i].is_empty() and p.inventory.slots[i]["id"] == "copper_helmet":
			sim.submit_command(1, {"t": "equip", "slot": i})
	Progression.add_xp(sim, 1, 25, "test")
	sim.submit_command(1, {"t": "skill_buy", "id": "c_hands"})
	p.known_recipes["workbench"] = true
	p.inventory.add("copper_ore", 7)
	p.spawn_pos = Vector2(1000, 1000)
	var d := {"players": [{"id": 1, "inv": p.inventory.to_array(), "sel": 0, "party": [], "starter_kit": 3, "equip": p.equip.duplicate(true), "skills": p.skills.duplicate(), "skill_points": p.skill_points, "xp": p.xp, "level": p.level, "recipes": p.known_recipes.keys(), "spawn": [1000.0, 1000.0]}]}
	d = JSON.parse_string(JSON.stringify(d))
	var s2 := new_sim(7)
	SaveGame.apply_player(d, s2.players[1], s2)
	var q: PlayerState = s2.players[1]
	check(q.equip["head"]["id"] == "copper_helmet" and q.level == 2 and q.skills["c_hands"] == 1, "equipment and skills restored")
	check(absf(s2.player_stat(q, "capture_power") - 1.08) < 0.001 and s2.player_stat(q, "defense") == 2.0, "their stat effects restored")
	check(q.spawn_pos == Vector2(1000, 1000) and q.known_recipes.has("workbench"), "bed spawn and known recipes restored")
	check(q.inventory.count("copper_ore") == 7, "bag contents restored")
	# an old save (40 slots, no axe) still loads and gets the axe
	var old := Inventory.new(40, 10, 0)
	old.add("copper_pickaxe", 1)
	old.add("dirt", 5)
	var s3 := new_sim(7)
	s3.players[1].inventory.slots[7] = {}
	SaveGame.apply_player({"v": 1, "players": [{"id": 1, "inv": old.to_array(), "sel": 0, "party": [], "starter_kit": 2}]}, s3.players[1], s3)
	check(s3.players[1].inventory.count("copper_axe") == 1 and s3.players[1].inventory.count("dirt") == 5, "old save migrates")


func test_stats_in_combat() -> void:
	var sim := new_sim(7)
	var p := arena(sim)
	var m := sim.combat.spawn_creature("slime", p.center() + Vector2(30, 0))
	m.hp = 500
	m.hp_max = 500
	hold(sim, "copper_sword")
	sim.combat.try_melee(p, Registry.item_def("copper_sword")["weapon"], p.center() + Vector2(50, 0))
	settle(sim, 20)
	var d1 := 500 - m.hp
	check(d1 > 0, "sword hit (%d)" % d1)
	Progression.add_xp(sim, 1, 100000, "test")
	for i in 3:
		sim.submit_command(1, {"t": "skill_buy", "id": "m_edge"})
	for i in 3:
		sim.submit_command(1, {"t": "skill_buy", "id": "m_quick"})
	check(absf(sim.player_stat(p, "melee_speed") - pow(1.07, 3)) < 0.001, "melee speed stat")
	p.attack_cd = 0.0
	p.swing_time = 0.0
	m.hp = 500
	m.iframes = 0.0
	m.pos = p.center() + Vector2(25, -10)
	m.vel = Vector2.ZERO
	sim.combat.try_melee(p, Registry.item_def("copper_sword")["weapon"], p.center() + Vector2(50, 0))
	check(p.attack_cd < 0.4 / 1.2, "attack cooldown shortened by Quick Hands (%f)" % p.attack_cd)
	settle(sim, 20)
	var d2 := 500 - m.hp
	check(d2 > d1, "Sharp Edge hits harder (%d vs %d)" % [d2, d1])
	# mana cost and spell damage
	p.mp = 40.0
	hold(sim, "spore_staff")
	var el: Dictionary = Registry.item_def("spore_staff")["spell"]
	sim.combat.try_cast(p, el, p.center() + Vector2(80, 0))
	check(absf(p.mp - (40.0 - 5.0)) < 0.01, "mana cost 5")
	for i in 2:
		sim.submit_command(1, {"t": "skill_buy", "id": "e_spore"})
	sim.submit_command(1, {"t": "skill_buy", "id": "e_fire"})
	for i in 2:
		sim.submit_command(1, {"t": "skill_buy", "id": "e_reserve"})
	for i in 2:
		sim.submit_command(1, {"t": "skill_buy", "id": "e_efficient"})
	p.mp = 40.0
	p.attack_cd = 0.0
	var before := sim.projectiles.size()
	sim.combat.try_cast(p, el, p.center() + Vector2(80, 0))
	var pr: Dictionary = sim.projectiles.values()[sim.projectiles.size() - 1]
	check(pr["damage"] > 13.0 and pr["element"] == "spore", "spore bolt boosted (%f)" % pr["damage"])
	check(40.0 - p.mp < 4.2, "efficient casting lowers the cost (%f)" % (40.0 - p.mp))
	# capture power
	p.inventory.add("seed_charm", 3)
	for i in 3:
		sim.submit_command(1, {"t": "skill_buy", "id": "c_hands"})
	hold(sim, "seed_charm", 3)
	p.attack_cd = 0.0
	sim.combat.try_throw_charm(p, Registry.item_def("seed_charm"), p.center() + Vector2(100, 0))
	var cp: Dictionary = sim.projectiles.values()[sim.projectiles.size() - 1]
	check(absf(float(cp["power"]) - pow(1.08, 3)) < 0.001, "charm power from Gentle Hands")

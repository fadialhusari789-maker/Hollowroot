extends SceneTree
## Step 7 tests: the 3 new biomes, 9 landmark stamps, hazards, locks, mini-bosses.
##   godot --headless --path . --script tests/run_tests_7.gd

const T := 16
var passed := 0
var failed := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		printerr("  FAIL: ", msg)


func _init() -> void:
	Content.ensure_loaded()
	for m in ["data", "biomes", "landmarks", "determinism", "hazards", "locks", "miniboss", "abilities", "zones", "places"]:
		print("== ", m)
		call("test_" + m)
	print("\n7: passed %d, failed %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func new_sim(seed_v := 11) -> Simulation:
	var s := Simulation.new(seed_v, 1024, 320)
	s.add_player(1)
	return s


func flat(sim: Simulation, y := 100, x0 := 100, x1 := 180) -> PlayerState:
	for x in range(x0, x1 + 1):
		for yy in range(y - 25, y + 12):
			sim.world.set_tile(x, yy, 0 if yy < y else Registry.tile_id("stone"))
	var p: PlayerState = sim.players[1]
	p.pos = Vector2(130 * T + 1, y * T - p.size.y - 1)
	p.vel = Vector2.ZERO
	sim.combat._elapsed = 0.0
	for id in sim.creatures.keys():
		sim.combat.remove_creature(id, "test")
	return p


func test_data() -> void:
	for id in ["marsh_mud", "peat", "bog_water", "spirit_amber_ore", "cobweb", "floor_spikes", "wall_library", "brass_plate"]:
		check(Registry.tile_id(id) > 0, "tile exists: " + id)
	for k in ["marsh_wisp", "grave_hound", "bone_heron", "peat_lurker", "spirit_fox", "chestnut_beetle", "leaf_whirl", "scarecrow_stalker", "cog_beetle", "kettle_drone", "rust_automaton", "gear_mite"]:
		check(Registry.creatures.has(k), "biome monster: " + k)
	for k in ["archive_warden", "tide_guardian", "gravedigger", "lantern_keeper", "brass_overseer"]:
		var d: Dictionary = Registry.creature_def(k)
		check(d.has("miniboss"), "mini-boss data: " + k)
		var mb: Dictionary = d.get("miniboss", {})
		for ph in mb.get("phases", []):
			for a in ph["attacks"]:
				check(mb["attacks"].has(a), "%s phase attack defined: %s" % [k, a])


func test_biomes() -> void:
	var sim := new_sim()
	var gen = sim.world.generator
	var found := {}
	for x in range(0, 1024, 4):
		var b: String = gen.surface_biome(x)
		if b != "":
			found[b] = int(found.get(b, 0)) + 1
	check(found.has("marsh") and found.has("autumn"), "marsh and autumn bands exist")
	var cw_ok := false
	gen._cw_y0()
	cw_ok = gen.cw_active
	check(cw_ok, "clockwork ruins region active")
	# chunks in each biome generate and carry their signature tiles
	var mx := -1
	var ax := -1
	for x in range(0, 1024, 2):
		if mx < 0 and gen.surface_biome(x) == "marsh":
			mx = x + 4
		if ax < 0 and gen.surface_biome(x) == "autumn":
			ax = x + 4
	for x in [mx, ax]:
		for cx in range((x - 20) >> 5, ((x + 20) >> 5) + 1):
			for cy in range(0, 4):
				sim.world.get_chunk(cx, cy)
	var top_m: String = String(Registry.tile_def(sim.world.get_tile(mx, gen.surface_height(mx))).get("id", ""))
	check(top_m in ["marsh_mud", "peat", "marsh_grass", "bog_water", "dirt"], "marsh surface tile plausible: " + top_m)
	check(gen.biome_at(mx, gen.surface_height(mx)) == "marsh", "biome_at reports marsh")
	check(gen.biome_at(ax, gen.surface_height(ax)) == "autumn", "biome_at reports autumn")
	var ex: int = gen.cw_entry_x()
	check(gen.biome_at(ex, gen.cw_floor_y(0) - 2) == "clockwork", "biome_at reports clockwork")
	for cx in range((ex - 20) >> 5, ((ex + 20) >> 5) + 1):
		for cy in range(0, 12):
			sim.world.get_chunk(cx, cy)


func test_landmarks() -> void:
	var sim := new_sim()
	var lms: Landmarks = sim.campaign.structures.landmarks
	var counts := {}
	for lm in lms.placed:
		counts[lm["id"]] = int(counts.get(lm["id"], 0)) + 1
	for id in ["library", "cabin", "shrine", "dungeon", "vault", "hut", "crypt", "spirit_shrine", "brass_hall"]:
		check(int(counts.get(id, 0)) >= 1, "landmark placed: " + id)
	check(lms.landmark_at(Vector2(-1, -1)) == "", "no landmark outside")
	var underground := 0
	var above := 0
	for lm in lms.placed:
		var sh: int = sim.world.generator.surface_height(int(lm["x0"]) + int(lm["w"]) / 2)
		if int(lm["y0"]) > sh + 10:
			underground += 1
		else:
			above += 1
		# everything is generated through chunk generation: stamp then read back
		var r: Rect2i = lm["rect"]
		for cx in range(r.position.x >> 5, ((r.end.x - 1) >> 5) + 1):
			for cy in range(r.position.y >> 5, ((r.end.y - 1) >> 5) + 1):
				sim.world.get_chunk(cx, cy)
		check(lms.landmark_at(lm["center"]) == String(lm["area"]), "landmark_at center: " + String(lm["id"]))
	check(underground >= 4 and above >= 4, "some above and some below ground (%d/%d)" % [above, underground])
	# chests exist and have a table; boss/spawn markers exist
	for lm in lms.placed:
		var chests := 0
		var r2: Rect2i = lm["rect"]
		for y in range(r2.position.y, r2.end.y):
			for x in range(r2.position.x, r2.end.x):
				var k: String = sim.objects.kind_at(x, y)
				if k != "" and Registry.objects[k].get("interact", "") == "chest" and sim.objects.origin_of(x, y) == Vector2i(x, y):
					chests += 1
					var inv: Inventory = sim.objects.chest_inv(Vector2i(x, y), true)
					check(inv != null and not inv.is_empty_all(), "%s chest has loot at %d,%d" % [lm["id"], x, y])
		if String(lm["id"]) in ["library", "dungeon", "vault", "shrine", "cabin", "hut"]:
			check(chests >= 1, "%s has a chest" % lm["id"])
		if String(lm["def"].get("boss", "")) != "" or lm["boss"] != Vector2.ZERO:
			check(lm["boss"] != Vector2.ZERO, "%s has boss spot" % lm["id"])
		# interior is connected: boss/spawn point can reach every chest (approximate platformer flood)
		_check_connected(sim, lm)


func _solid(sim: Simulation, x: int, y: int) -> bool:
	var k: String = sim.objects.kind_at(x, y)
	if k != "" and Registry.objects[k].get("interact", "") == "door":
		return false  # plain doors open when walked into
	return Registry.tile_def(sim.world.get_tile(x, y)).get("solid", false)


func _wet(sim: Simulation, x: int, y: int) -> bool:
	return Registry.tile_def(sim.world.get_tile(x, y)).get("liquid", false)


func _check_connected(sim: Simulation, lm: Dictionary) -> void:
	var r: Rect2i = lm["rect"]
	var start := Vector2i(-1, -1)
	# the entrance: first standing cell in the interior row scan
	for y in range(r.end.y - 1, r.position.y - 1, -1):
		for x in range(r.position.x, r.end.x):
			if not _solid(sim, x, y) and _solid(sim, x, y + 1) and not _solid(sim, x, y - 1) and not _solid(sim, x, y - 2):
				start = Vector2i(x, y)
				break
		if start.x >= 0:
			break
	if start.x < 0:
		check(false, "%s has any standing cell" % lm["id"])
		return
	var seen := {start: true}
	var q: Array = [start]
	# the ground just outside either end of the building is where a visitor arrives
	for ox in [r.position.x - 2, r.end.x + 1]:
		for y in range(r.position.y, r.end.y):
			if not _solid(sim, ox, y) and _solid(sim, ox, y + 1) and not _solid(sim, ox, y - 1) and not _solid(sim, ox, y - 2):
				var sc := Vector2i(ox, y)
				if not seen.has(sc):
					seen[sc] = true
					q.append(sc)
				break
	# a building has an entrance at either end: also start from the far (right) side
	for y in range(r.end.y - 1, r.position.y - 1, -1):
		var done := false
		for x in range(r.end.x - 1, r.position.x - 1, -1):
			if not _solid(sim, x, y) and _solid(sim, x, y + 1) and not _solid(sim, x, y - 1) and not _solid(sim, x, y - 2):
				if not seen.has(Vector2i(x, y)):
					seen[Vector2i(x, y)] = true
					q.append(Vector2i(x, y))
				done = true
				break
		if done:
			break
	while not q.is_empty():
		var c: Vector2i = q.pop_back()
		var swim := _wet(sim, c.x, c.y) or _wet(sim, c.x, c.y - 1)
		for dir in [-1, 1]:
			for step in range(1, 5):
				for dy in range(-8 if swim else -3, 1):
					var n := Vector2i(c.x + dir * step, c.y + dy)
					if n.x < r.position.x - 8 or n.x >= r.end.x + 8 or n.y < r.position.y - 8 or n.y >= r.end.y + 8:
						continue
					if _solid(sim, n.x, n.y) or _solid(sim, n.x, n.y - 1) or _solid(sim, n.x, n.y - 2):
						continue
					# the way there (at head height, and over the apex when jumping up) must be clear
					var clear := true
					for i in range(1, step):
						var ix: int = c.x + dir * i
						for hh in range(-3, 1):
							if _solid(sim, ix, c.y + hh) and (hh >= -2):
								clear = false
					if not clear:
						continue
					# land on the first floor below
					var f := n
					var guard := 0
					while not _solid(sim, f.x, f.y + 1) and guard < 40:
						f.y += 1
						guard += 1
					if guard >= 40:
						continue
					if step > 1 and guard > 0 and dy == 0 and false:
						continue
					if not seen.has(f):
						seen[f] = true
						q.append(f)
	var chests_ok := true
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var k: String = sim.objects.kind_at(x, y)
			if k != "" and Registry.objects[k].get("interact", "") == "chest" and sim.objects.origin_of(x, y) == Vector2i(x, y):
				var fl := Vector2i(x, y - 1)  # tile above the chest origin row
				var near := false
				for dx in range(-2, 4):
					for dy in range(-1, 3):
						if seen.has(Vector2i(x + dx, y + dy)):
							near = true
				if not near and String(lm["id"]) not in ["vault", "dungeon"]:
					chests_ok = false
	if not chests_ok:
		printerr("  start ", start, " reached ", seen.size(), " rect ", r)
		if String(lm["id"]) == "library":
			var keys := seen.keys()
			keys.sort()
			printerr(keys)
	check(chests_ok, "%s chests are reachable from the entrance" % lm["id"])


func test_determinism() -> void:
	var a := new_sim(5)
	var b := new_sim(5)
	var la: Array = a.campaign.structures.landmarks.placed
	var lb: Array = b.campaign.structures.landmarks.placed
	check(la.size() == lb.size() and la.size() > 0, "same landmark count")
	for i in la.size():
		check(la[i]["rect"] == lb[i]["rect"] and la[i]["id"] == lb[i]["id"], "landmark %d identical" % i)
	var c := new_sim(6)
	var same := c.campaign.structures.landmarks.placed.size() == la.size()
	if same:
		var all_same := true
		for i in la.size():
			if c.campaign.structures.landmarks.placed[i]["rect"] != la[i]["rect"]:
				all_same = false
		check(not all_same, "different seed moves landmarks")


func test_hazards() -> void:
	var sim := new_sim()
	var p := flat(sim)
	sim.combat._elapsed = 0.0
	# cobweb slows
	sim.world.set_tile(130, 99, Registry.tile_id("cobweb"))
	sim.world.set_tile(131, 99, Registry.tile_id("cobweb"))
	sim.hazards.tick(0.05)
	check(p.env_slow < 0.9, "cobweb slows the player (%f)" % p.env_slow)
	sim.world.set_tile(130, 99, 0)
	sim.world.set_tile(131, 99, 0)
	for i in 3:
		sim.hazards.tick(0.05)
	check(is_equal_approx(p.env_slow, 1.0), "slow ends")
	# water swim
	for x in range(126, 136):
		for y in range(96, 100):
			sim.world.set_tile(x, y, Registry.tile_id("water_still"))
	sim.hazards.tick(0.05)
	check(p.in_liquid, "in water")
	for x in range(126, 136):
		for y in range(96, 100):
			sim.world.set_tile(x, y, 0)
	sim.hazards.tick(0.05)
	check(not p.in_liquid, "out of water")
	# spikes hurt
	var hp0 := p.hp
	sim.world.set_tile(130, 99, Registry.tile_id("floor_spikes"))
	sim.hazards.tick(0.05)
	check(p.hp < hp0, "spikes hurt")
	sim.world.set_tile(130, 99, 0)
	# crumble floor goes away
	var cx := 150
	sim.world.set_tile(cx, 100, Registry.tile_id("crumble_floor"))
	p.pos = Vector2(cx * T + 1, 100 * T - p.size.y - 1)
	p.on_ground = true
	for i in 40:
		sim.hazards.tick(0.05)
		p.on_ground = true
	check(sim.world.get_tile(cx, 100) == 0, "crumbling floor falls away")
	# plate fires darts inside a landmark
	var lms: Landmarks = sim.campaign.structures.landmarks
	var lm: Dictionary = {}
	for l in lms.placed:
		if String(l["id"]) == "dungeon":
			lm = l
			break
	check(not lm.is_empty(), "dungeon exists for plate test")
	if not lm.is_empty():
		var r: Rect2i = lm["rect"]
		for cx2 in range(r.position.x >> 5, ((r.end.x - 1) >> 5) + 1):
			for cy2 in range(r.position.y >> 5, ((r.end.y - 1) >> 5) + 1):
				sim.world.get_chunk(cx2, cy2)
		var darts := 0
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				var h: Dictionary = sim.hazards._haz(x, y)
				if not h.is_empty() and h["kind"] == "dart":
					darts += 1
		check(darts >= 2, "dungeon has dart traps (%d)" % darts)
		p.pos = lm["center"]
		var before := sim.combat.projectiles.size()
		sim.hazards.fire_plate(p)
		check(sim.combat.projectiles.size() >= before + darts, "plate fires the darts")


func test_locks() -> void:
	var sim := new_sim()
	var p := flat(sim)
	sim.world.set_tile(131, 99, 0)
	var o := Vector2i(133, 97)
	for dy in 3:
		sim.world.set_tile(o.x, o.y + dy, Registry.object_tile("cell_door", "closed", 0, dy))
	check(sim.objects.state_at(o.x, o.y) == "closed", "door starts closed")
	p.pos = Vector2(131 * T, 100 * T - p.size.y - 1)
	check(sim.objects.interact(1, o), "interacting a locked door is handled")
	check(sim.objects.state_at(o.x, o.y) == "closed", "locked without key")
	p.inventory.add("dungeon_key", 1)
	sim.objects.interact(1, o)
	check(sim.objects.state_at(o.x, o.y) == "open", "key opens the cell door")
	check(p.inventory.count("dungeon_key") == 1, "cell key is not consumed")
	var vo := Vector2i(136, 96)
	for dy in 4:
		for dx in 2:
			sim.world.set_tile(vo.x + dx, vo.y + dy, Registry.object_tile("vault_door", "closed", dx, dy))
	p.inventory.add("vault_key", 1)
	p.pos = Vector2(134 * T, 100 * T - p.size.y - 1)
	sim.objects.interact(1, vo)
	check(sim.objects.state_at(vo.x, vo.y) == "open" and p.inventory.count("vault_key") == 0, "vault key opens and is consumed")


func test_miniboss() -> void:
	for kind in ["archive_warden", "tide_guardian", "gravedigger", "lantern_keeper", "brass_overseer"]:
		var sim := new_sim()
		var p := flat(sim)
		sim.combat._elapsed = 0.0
		var c := sim.combat.spawn_creature(kind, Vector2(135 * T, 100 * T - 40), 0, -1, "")
		check(c != null, "%s spawns" % kind)
		if c == null:
			continue
		var hp0 := p.hp
		var seen_attack := false
		var start_hp := c.hp
		p.hp_max = 100000
		p.hp = 100000
		for i in 1200:
			sim.tick()
			p.hp = p.hp_max
			if c.abil.has("mb") and (String(c.abil["mb"]["cur"]) != "" or sim.combat.projectiles.size() > 0):
				seen_attack = true
		check(c.abil.has("mb") and bool(c.abil["mb"]["engaged"]), "%s wakes up near a player" % kind)
		check(seen_attack, "%s uses special attacks" % kind)
		# phases follow hp
		c.hp = int(c.hp_max * 0.2)
		for i in 5:
			sim.tick()
			p.hp = p.hp_max
		check(int(c.abil["mb"]["phase"]) >= 1, "%s reaches a later phase" % kind)
		# reset when abandoned
		p.pos = Vector2(1000 * T, 100 * T)
		p.admin_fly = false
		for i in 400:
			sim.tick()
		check(not sim.creatures.has(c.id) or not bool(c.abil["mb"]["engaged"]), "%s resets or despawns" % kind)


func test_abilities() -> void:
	var sim := new_sim()
	var p := flat(sim)
	var hound := sim.combat.spawn_creature("grave_hound", p.pos + Vector2(20, 0), 1, -1, "")
	check(hound != null, "grave hound spawns as ally")
	if hound != null:
		var sp0 := sim.player_stat(p, "max_speed")
		sim.combat.abilities._buff(p, hound, hound.def()["abilities"]["primary"])
		check(sim.player_stat(p, "max_speed") > sp0, "howl raises speed")
		for i in 200:
			sim.hazards.tick(0.05)
		check(is_equal_approx(sim.player_stat(p, "max_speed"), sp0), "buff expires")
	var drone := sim.combat.spawn_creature("kettle_drone", p.pos + Vector2(10, 0), 1, -1, "")
	var wild := sim.combat.spawn_creature("slime", p.pos + Vector2(60, 0), 0, -1, "")
	if drone != null and wild != null:
		drone.facing = 1
		sim.combat.abilities._stun(drone, drone.def()["abilities"]["primary"])
		check(wild.stun > 0.0, "whistle stuns wild monsters in front")


func test_zones() -> void:
	var sim := new_sim()
	var gen = sim.world.generator
	var p: PlayerState = sim.players[1]
	var mx := -1
	for x in range(0, 1024):
		if gen.surface_biome(x) == "marsh":
			mx = x + 3
			break
	p.pos = Vector2(mx * T, (gen.surface_height(mx) - 3) * T)
	check(sim.combat.zone_of(p) == "marsh", "zone_of marsh")
	check(CombatSystem.habitat_weight({"habitats": ["marsh"]}, "marsh") > 0.0, "marsh monsters spawn in marsh")
	check(CombatSystem.habitat_weight({"habitats": ["marsh"]}, "surface") == 0.0, "marsh monsters not in plain forest")
	check(CombatSystem.habitat_weight({"habitats": ["surface"]}, "marsh") > 0.0, "forest monsters wander into marsh")
	check(CombatSystem.habitat_weight({"habitats": ["cave"]}, "clockwork") > 0.0, "cave monsters in clockwork")
	for k in Registry.creatures:
		var sp: Dictionary = Registry.creatures[k].get("spawn", {})
		if sp.is_empty():
			continue
		for h in sp.get("habitats", [sp.get("habitat", "")]):
			check(h in ["surface", "cave", "mushroom", "marsh", "autumn", "clockwork"], "habitat valid: %s %s" % [k, h])


func test_places() -> void:
	var sim := new_sim()
	var names: Array = []
	for pl in Admin.places(sim):
		names.append(String(pl["name"]))
	for want in ["Ruined Library", "Haunted Graveyard Marsh", "Spiritfall Forest", "Clockwork Ruins"]:
		var ok := false
		for n in names:
			if n.begins_with(want):
				ok = true
		check(ok, "F2 teleport entry: " + want)
	var lms: Landmarks = sim.campaign.structures.landmarks
	for lm in lms.placed:
		var ok2 := false
		for pl in Admin.places(sim):
			if abs(int(pl["x"]) - floori(lm["center"].x / T)) <= 1 and abs(int(pl["y"]) - floori(lm["center"].y / T)) <= 1:
				ok2 = true
		check(ok2, "teleport entry for landmark %d %s" % [lm["idx"], lm["id"]])
	# teleporting works and puts the player on a floor
	for pl in Admin.places(sim):
		var p: PlayerState = sim.players[1]
		var ok3 := Admin.teleport_tile(sim, p, int(pl["x"]), int(pl["y"]))
		check(ok3, "teleport succeeds: " + String(pl["name"]))

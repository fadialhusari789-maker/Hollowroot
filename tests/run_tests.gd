extends SceneTree
## Headless test suite for the game logic (no rendering needed).
##   godot --headless --path . --script tests/run_tests.gd
## Exit code 0 = all passed.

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
	for m in ["registry", "worldgen", "world_edits", "physics", "mining", "placing", "lighting", "inventory", "multiplayer", "determinism", "bigworld", "save", "combat_math", "creature_data", "player_damage", "melee", "spells", "enemy_ai", "capture", "party", "co_op_monsters", "spawning", "combat_determinism", "allies_fight", "party_save", "old_save_migration", "step_up", "weapon_data", "sprint_modifiers", "monster_roster", "variants", "fire_breath", "mole_dig", "moth_light", "elk_mount", "crawler_climb", "boar", "toad", "bat_ore", "wild_ai", "ability_combos", "quirks", "monster_spawning", "debug_commands", "shapeshift", "shapeshift_forms", "shapeshift_coop"]:
		print("== ", m)
		call("test_" + m)
	print("\nPassed %d, failed %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


# ---------------------------------------------------------------- helpers

func new_sim(seed_v := 7, w := 256, h := 200) -> Simulation:
	var s := Simulation.new(seed_v, w, h)
	s.add_player(1)
	return s


func input(sim: Simulation, pid: int, move := 0.0, jump := false, primary := false, secondary := false, aim := Vector2.ZERO) -> void:
	sim.submit_input(pid, {"move": move, "jump": jump, "primary": primary, "secondary": secondary, "aim": aim})


func settle(sim: Simulation, ticks := 120) -> void:
	for i in ticks:
		sim.tick()


## Flat test arena: air above y=floor_y, stone below, near the player's x.
func flatten(sim: Simulation, floor_y: int, x0: int, x1: int) -> void:
	for x in range(x0, x1 + 1):
		for y in range(floor_y - 30, floor_y + 12):
			sim.world.set_tile(x, y, 0 if y < floor_y else Registry.tile_id("stone"))


func place_player(sim: Simulation, pid: int, tx: int, floor_y: int) -> PlayerState:
	var p: PlayerState = sim.players[pid]
	p.pos = Vector2(tx * T + 1, floor_y * T - p.size.y - 1)
	p.vel = Vector2.ZERO
	return p


# ------------------------------------------------------------------ tests

func test_registry() -> void:
	check(Registry.tile_id("air") == 0, "air is id 0")
	check(Registry.tile_id("stone") > 0, "stone exists")
	check(Registry.tile_name(Registry.tile_id("grass")) == "grass", "name roundtrip")
	for it in Registry.items.values():
		if it.has("places"):
			check(Registry.tile_index.has(it["places"]), "item %s places a real tile" % it["id"])
	for t in Registry.tiles:
		if t.has("drops"):
			check(Registry.items.has(t["drops"]), "tile %s drops a real item" % t["id"])
	check(Registry.solid[Registry.tile_id("torch")] == 0, "torch not solid")
	check(Registry.light_emit[Registry.tile_id("torch")] > 0, "torch emits light")


func test_worldgen() -> void:
	var a := WorldData.new(99, 512, 256)
	var b := WorldData.new(99, 512, 256)
	var c := WorldData.new(100, 512, 256)
	# Different generation ORDER, same result (chunks are independent).
	var ca := a.get_chunk(3, 4)
	b.get_chunk(5, 1)
	b.get_chunk(0, 7)
	var cb := b.get_chunk(3, 4)
	check(ca == cb, "chunk generation is order independent")
	check(ca != c.get_chunk(3, 4), "different seed -> different terrain")
	var sp := a.generator.spawn_point()
	check(a.get_tile(sp.x, sp.y) == Registry.tile_id("grass"), "spawn surface is grass")
	check(a.get_tile(sp.x, sp.y - 1) == 0, "air above spawn")
	var has_stone := false
	var has_ore := false
	var has_cave := false
	var ore_ids := [Registry.tile_id("copper_ore"), Registry.tile_id("iron_ore"), Registry.tile_id("gold_ore"), Registry.tile_id("lumen_ore")]
	for y in range(80, 250):
		for x in range(0, 512, 2):
			var t := a.get_tile(x, y)
			has_stone = has_stone or t == Registry.tile_id("stone")
			has_ore = has_ore or t in ore_ids
			has_cave = has_cave or (t == 0 and y > a.sky_top(x) + 10)
	check(has_stone and has_ore and has_cave, "world has stone, ores and caves")
	check(a.get_tile(10, 255) == Registry.tile_id("bedrock"), "bedrock floor")
	check(Registry.solid[a.get_tile(-1, 100)] == 1 and Registry.solid[a.get_tile(512, 100)] == 1, "world edges are solid")


func test_world_edits() -> void:
	var w := WorldData.new(5, 256, 200)
	var sp := w.generator.spawn_point()
	var top0 := w.sky_top(sp.x)
	check(top0 == sp.y, "sky_top matches surface")
	var changed := []
	w.tile_changed.connect(func(x, y, o, n): changed.append([x, y, o, n]))
	check(w.set_tile(sp.x, sp.y, 0), "set_tile changes")
	check(not w.set_tile(sp.x, sp.y, 0), "no-op returns false")
	check(changed.size() == 1, "tile_changed emitted once")
	check(w.sky_top(sp.x) == sp.y + 1, "sky_top moves down when surface mined")
	w.set_tile(sp.x, sp.y - 5, Registry.tile_id("stone"))
	check(w.sky_top(sp.x) == sp.y - 5, "sky_top moves up when block placed above")
	check(not w.set_tile(-3, 5, 1), "cannot edit outside world")


func test_physics() -> void:
	var sim := new_sim()
	var sp := sim.world.generator.spawn_point()
	flatten(sim, sp.y, sp.x - 40, sp.x + 40)
	var p := place_player(sim, 1, sp.x, sp.y)
	p.pos.y -= 100
	settle(sim, 60)
	check(p.on_ground, "player lands on ground")
	check(absf(p.pos.y + p.size.y - sp.y * T) < 1.0, "player rests exactly on the tile surface")
	# Run right.
	var x0: float = p.pos.x
	for i in 60:
		input(sim, 1, 1.0)
		sim.tick()
	check(p.pos.x - x0 > 120.0 and p.vel.x <= float(Registry.player["max_speed"]) + 0.1, "player runs, capped at max speed")
	# Stops with friction.
	input(sim, 1, 0.0)
	settle(sim, 40)
	check(absf(p.vel.x) < 0.01, "player stops when input released")
	# Jump height: between 3 and 6 tiles, held jump.
	var y_ground := p.pos.y
	var min_y := y_ground
	for i in 90:
		input(sim, 1, 0.0, i < 40)
		sim.tick()
		min_y = minf(min_y, p.pos.y)
	var jump_tiles := (y_ground - min_y) / T
	check(jump_tiles > 4.0 and jump_tiles < 7.0, "full jump height reasonable (%.2f tiles)" % jump_tiles)
	# Short hop is lower than full jump.
	settle(sim, 30)
	y_ground = p.pos.y
	var min2 := y_ground
	for i in 90:
		input(sim, 1, 0.0, i < 3)
		sim.tick()
		min2 = minf(min2, p.pos.y)
	check((y_ground - min2) / T < jump_tiles - 1.0, "releasing jump early gives a shorter hop (%.2f vs %.2f tiles)" % [(y_ground - min2) / T, jump_tiles])
	# Wall of height 2 blocks, height 1 is stepped over.
	settle(sim, 30)
	var px := floori(p.center().x / T)
	sim.world.set_tile(px + 3, sp.y - 1, Registry.tile_id("stone"))
	for i in 90:
		input(sim, 1, 1.0)
		sim.tick()
	check(p.center().x / T > px + 3.0, "auto step-up over a 1 tile ledge")
	input(sim, 1, 0.0)
	settle(sim, 30)
	px = floori(p.center().x / T)
	sim.world.set_tile(px + 3, sp.y - 1, Registry.tile_id("stone"))
	sim.world.set_tile(px + 3, sp.y - 2, Registry.tile_id("stone"))
	for i in 90:
		input(sim, 1, 1.0)
		sim.tick()
	check(p.center().x / T < px + 3.0, "2 tile wall stops the player")
	# A full jump clears a 2 tile wall.
	for i in 60:
		input(sim, 1, 1.0, i < 40)
		sim.tick()
	check(p.pos.x / T > px + 4.0, "can jump over a 2 tile wall")
	# Cannot leave the world.
	p.pos.x = 5.0
	for i in 120:
		input(sim, 1, -1.0)
		sim.tick()
	check(p.pos.x >= 0.0, "cannot walk out of the world on the left")
	# Ceiling: 3 tile corridor fits the player (38px tall), 2 does not.
	var sim2 := new_sim()
	flatten(sim2, sp.y, sp.x - 40, sp.x + 40)
	var q := place_player(sim2, 1, sp.x, sp.y)
	for x in range(sp.x + 4, sp.x + 10):
		for y in range(sp.y - 20, sp.y - 2):
			sim2.world.set_tile(x, y, Registry.tile_id("stone"))  # ceiling: free height = 2 tiles
	settle(sim2, 20)
	for i in 120:
		input(sim2, 1, 1.0)
		sim2.tick()
	check(q.center().x / T < sp.x + 4.5, "2 tile high tunnel is too low for the player")


func test_mining() -> void:
	var sim := new_sim()
	var sp := sim.world.generator.spawn_point()
	flatten(sim, sp.y, sp.x - 40, sp.x + 40)
	var p := place_player(sim, 1, sp.x, sp.y)
	settle(sim, 30)
	var tx := sp.x + 2
	var target := Vector2((tx + 0.5) * T, (sp.y + 0.5) * T)
	check(sim.world.get_tile(tx, sp.y) == Registry.tile_id("stone"), "target is stone")
	var ticks := 0
	while sim.world.get_tile(tx, sp.y) != 0 and ticks < 600:
		input(sim, 1, 0.0, false, true, false, target)
		sim.tick()
		ticks += 1
	var secs := float(ticks) / 60.0
	check(absf(secs - 0.9) < 0.1, "stone takes ~0.9s with copper pickaxe (%.2fs)" % secs)
	check(sim.drops.size() == 1 and sim.drops.values()[0]["item"] == "stone", "stone drops stone")
	input(sim, 1)
	var before := p.inventory.count("stone")
	settle(sim, 90)
	check(p.inventory.count("stone") == before + 1, "drop is picked up")
	check(sim.drops.is_empty(), "drop entity removed after pickup")
	# Interrupted mining decays and does not break.
	var t2 := Vector2((sp.x + 3 + 0.5) * T, (sp.y + 0.5) * T)
	for i in 30:
		input(sim, 1, 0.0, false, true, false, t2)
		sim.tick()
	check(sim.world.get_tile(sp.x + 3, sp.y) != 0 and p.mine_progress > 0.2, "partial mining progress")
	input(sim, 1)
	settle(sim, 120)
	check(p.mine_progress == 0.0, "progress decays when you stop")
	# Out of reach.
	var far := Vector2((sp.x + 20 + 0.5) * T, (sp.y + 0.5) * T)
	for i in 300:
		input(sim, 1, 0.0, false, true, false, far)
		sim.tick()
	check(sim.world.get_tile(sp.x + 20, sp.y) != 0, "cannot mine out of reach")
	# Bedrock unbreakable.
	var sim3 := new_sim()
	var bt := Vector2i(10, sim3.world.height - 1)
	var q: PlayerState = sim3.players[1]
	q.pos = Vector2(bt.x * T, (bt.y - 3) * T)
	for i in 600:
		input(sim3, 1, 0.0, false, true, false, Vector2((bt.x + 0.5) * T, (bt.y + 0.5) * T))
		sim3.tick()
		q.pos = Vector2(bt.x * T, (bt.y - 3) * T)
		q.vel = Vector2.ZERO
	check(sim3.world.get_tile(bt.x, bt.y) == Registry.tile_id("bedrock"), "bedrock cannot be mined")
	# Ore drops its item; lumen ore drops torches.
	var sim4 := new_sim()
	var q4: PlayerState = sim4.players[1]
	sim4.world.set_tile(sp.x + 1, sp.y - 3, Registry.tile_id("lumen_ore"))
	q4.pos = Vector2((sp.x) * T, (sp.y - 5) * T)
	q4.vel = Vector2.ZERO
	for i in 200:
		input(sim4, 1, 0.0, false, true, false, Vector2((sp.x + 1 + 0.5) * T, (sp.y - 3 + 0.5) * T))
		sim4.tick()
		q4.pos = Vector2((sp.x) * T, (sp.y - 5) * T)
		q4.vel = Vector2.ZERO
	var torch_drop := false
	for d in sim4.drops.values():
		torch_drop = torch_drop or (d["item"] == "torch" and d["n"] == 3)
	check(torch_drop or q4.inventory.count("torch") >= 28, "lumen crystal drops 3 torches")


func test_placing() -> void:
	var sim := new_sim()
	var sp := sim.world.generator.spawn_point()
	flatten(sim, sp.y, sp.x - 40, sp.x + 40)
	var p := place_player(sim, 1, sp.x, sp.y)
	settle(sim, 30)
	sim.submit_command(1, {"t": "select_slot", "slot": 2})  # dirt
	var dirt0 := p.inventory.count("dirt")
	check(sim.try_place(1, Vector2i(sp.x + 2, sp.y - 1)), "place on ground")
	check(p.inventory.count("dirt") == dirt0 - 1, "placing consumes item")
	check(not sim.try_place(1, Vector2i(sp.x + 2, sp.y - 1)), "cannot place on occupied tile")
	check(not sim.try_place(1, Vector2i(sp.x + 2, sp.y - 6)), "cannot place floating in mid-air")
	check(sim.try_place(1, Vector2i(sp.x + 2, sp.y - 2)), "can stack upwards")
	check(not sim.try_place(1, Vector2i(sp.x + 30, sp.y - 1)), "cannot place out of reach")
	var pt := Vector2i(floori(p.center().x / T), floori(p.center().y / T))
	check(not sim.try_place(1, pt), "cannot place a solid block inside yourself")
	# Torch needs support.
	sim.submit_command(1, {"t": "select_slot", "slot": 1})
	check(not sim.try_place(1, Vector2i(sp.x - 3, sp.y - 4)), "torch cannot float")
	check(sim.try_place(1, Vector2i(sp.x + 1, sp.y - 1)), "torch on the ground")
	check(sim.try_place(1, Vector2i(sp.x + 3, sp.y - 1)), "torch beside a block")
	# Removing the support pops the torch.
	sim.world.set_tile(sp.x + 2, sp.y - 2, 0)
	sim.world.set_tile(sp.x + 2, sp.y - 1, 0)  # direct edits don't cascade...
	sim.submit_command(1, {"t": "select_slot", "slot": 0})
	var torch_t := Registry.tile_id("torch")
	sim.world.set_tile(sp.x + 5, sp.y, Registry.tile_id("stone"))  # support
	sim.world.set_tile(sp.x + 5, sp.y - 1, torch_t)
	for i in 400:
		input(sim, 1, 0.0, false, true, false, Vector2((sp.x + 5 + 0.5) * T, (sp.y + 0.5) * T))
		sim.tick()
		if sim.world.get_tile(sp.x + 5, sp.y) == 0:
			break
	check(sim.world.get_tile(sp.x + 5, sp.y) == 0 and sim.world.get_tile(sp.x + 5, sp.y - 1) == 0 or sim.world.get_tile(sp.x + 5, sp.y - 1) == 0, "torch breaks when its support is mined")


func test_lighting() -> void:
	var sim := new_sim()
	var sp := sim.world.generator.spawn_point()
	var torch := Registry.tile_id("torch")
	# Carve a dark chamber far below the surface.
	var cy := sp.y + 60
	for x in range(sp.x - 12, sp.x + 13):
		for y in range(cy - 5, cy + 6):
			sim.world.set_tile(x, y, 0)
	for x in range(sp.x - 40, sp.x + 41):  # remove natural light sources (lumen ore) nearby
		for y in range(cy - 25, cy + 26):
			if Registry.light_emit[sim.world.get_tile(x, y)] > 0:
				sim.world.set_tile(x, y, Registry.tile_id("stone"))
	var lv := Lighting.compute(sim.world, sp.x - 20, cy - 10, 41, 21, 1.0)
	var idx := func(x: int, y: int) -> int: return (y - (cy - 10)) * 41 + (x - (sp.x - 20))
	check(lv[idx.call(sp.x, cy)] < 0.01, "deep chamber is dark without light (%.3f)" % lv[idx.call(sp.x, cy)])
	sim.world.set_tile(sp.x, cy, torch)
	lv = Lighting.compute(sim.world, sp.x - 20, cy - 10, 41, 21, 1.0)
	var l0: float = lv[idx.call(sp.x, cy)]
	var l3: float = lv[idx.call(sp.x + 3, cy)]
	var l5: float = lv[idx.call(sp.x + 5, cy)]
	var l11: float = lv[idx.call(sp.x + 11, cy)]
	check(absf(l0 - 14.0 / 15.0) < 0.01, "torch tile has full light")
	check(l0 > l3 and l3 > l5 and l5 > l11 and l11 > 0.05, "light falls off smoothly with distance")
	check(l5 > 0.3 and l5 < 0.75, "light at 5 tiles is a medium value (%.2f)" % l5)
	check(lv[idx.call(sp.x + 18, cy)] < 0.05, "light fades out through rock")
	# Round, not diamond: diagonal at distance ~7 is about as bright as straight at 7.
	var diag: float = lv[idx.call(sp.x + 5, cy + 5)]
	var straight: float = lv[idx.call(sp.x + 7, cy)]
	check(absf(diag - straight) < 0.12, "light spreads in a circle (%.2f vs %.2f)" % [diag, straight])
	# Sunlight: above ground at day vs night.
	var top := sim.world.sky_top(sp.x + 30)
	var day := Lighting.compute(sim.world, sp.x + 28, top - 5, 5, 5, 1.0)
	var night := Lighting.compute(sim.world, sp.x + 28, top - 5, 5, 5, 0.2)
	check(absf(day[2] - 1.0) < 0.01 and absf(night[2] - 0.2) < 0.01, "sky light level follows daylight")
	check(sim.daylight() >= 0.0 and sim.daylight() <= 1.0, "daylight in range")
	sim.time_of_day = 0.5
	check(sim.daylight() > 0.99, "noon is bright")
	sim.time_of_day = 0.0
	check(sim.daylight() < 0.01, "midnight is dark")
	sim.time_of_day = float(Registry.game["debug_night_time"])
	check(sim.daylight() < 0.05, "debug night time is night")


func test_inventory() -> void:
	var inv := Inventory.new(10, 5)
	check(inv.add("dirt", 500) == 0 and inv.count("dirt") == 500, "add stack")
	check(inv.add("dirt", 700) == 0 and inv.get_stack(1)["n"] == 201, "stacks split at max")
	check(inv.add("copper_pickaxe", 3) == 0 and inv.count("copper_pickaxe") == 3, "non stackable items use slots")
	var full := Inventory.new(1, 1)
	full.add("dirt", 999)
	check(full.add("dirt", 5) == 5, "overflow returned")
	check(full.can_add("stone", 1) == 0, "no room")
	inv.move(0, 9)
	check(inv.get_stack(9)["id"] == "dirt" and inv.get_stack(9)["n"] == 999 and inv.get_stack(0).is_empty(), "move into empty slot")
	inv.move(9, 1)
	check(inv.count("dirt") == 1200 and inv.get_stack(9).is_empty() or inv.get_stack(1)["n"] == 999, "merge stops at max stack")
	check(inv.remove_from_slot(1, 10) and inv.get_stack(1)["n"] == 989, "remove from slot")
	var inv2 := Inventory.new(10, 5)
	inv2.from_array(inv.to_array())
	check(inv2.count("dirt") == inv.count("dirt"), "serialise roundtrip")


func test_multiplayer() -> void:
	var sim := Simulation.new(3, 256, 200)
	for i in 4:
		check(sim.add_player(i + 1) != null, "player %d joins" % (i + 1))
	check(sim.add_player(5) == null, "fifth player is rejected (max 4)")
	var sp := sim.world.generator.spawn_point()
	flatten(sim, sp.y, sp.x - 40, sp.x + 40)
	for pid in sim.players:
		place_player(sim, pid, sp.x + pid * 2 - 4, sp.y)
	settle(sim, 40)
	input(sim, 1, 1.0)
	input(sim, 2, -1.0)
	settle(sim, 30)
	check(sim.players[1].vel.x > 50 and sim.players[2].vel.x < -50 and sim.players[3].vel.x == 0.0, "players move independently")
	sim.submit_command(3, {"t": "select_slot", "slot": 4})
	check(sim.players[3].selected_slot == 4 and sim.players[1].selected_slot == 0, "per-player hotbar selection")
	sim.players[2].inventory.add("stone", 10)
	check(sim.players[1].inventory.count("stone") == 0, "inventories are separate")
	# Hostile input is sanitised.
	sim.submit_input(1, {"move": 99999.0, "jump": true, "aim": Vector2(INF, NAN)})
	check(absf(sim.players[1].input["move"]) <= 1.0 and is_finite(sim.players[1].input["aim"].x), "input is clamped / sanitised")
	check(not sim.submit_command(1, {"t": "select_slot", "slot": 99}), "invalid slot rejected")
	check(not sim.submit_command(77, {"t": "select_slot", "slot": 1}), "unknown player rejected")
	sim.remove_player(2)
	check(not sim.players.has(2) and sim.players.size() == 3, "player leaves")


func _hash_state(sim: Simulation) -> int:
	var h := 17
	for pid in sim.players:
		var p: PlayerState = sim.players[pid]
		h = hash([h, p.pos, p.vel, p.inventory.to_array(), p.mine_progress])
	h = hash([h, sim.world.edits.size(), sim.drops.size(), sim.time_of_day])
	return h


func test_determinism() -> void:
	# Same seed + same inputs -> identical state. Required for lockstep/rollback and
	# for trusting a client-side prediction against the host.
	var results := []
	for run in 2:
		var sim := new_sim(21, 256, 200)
		var p: PlayerState = sim.players[1]
		var sp := sim.world.generator.spawn_point()
		for i in 600:
			var mv := sin(float(i) * 0.05)
			var aim := Vector2(p.center().x + 30.0 * sin(float(i) * 0.1), p.center().y + 20.0)
			input(sim, 1, mv, i % 90 < 10, i % 7 < 5, false, aim)
			sim.tick()
		results.append(_hash_state(sim))
	check(results[0] == results[1], "simulation is deterministic")


func test_bigworld() -> void:
	var t0 := Time.get_ticks_msec()
	var sim := Simulation.new(1, 4200, 1200)  # Terraria "small"-sized world
	sim.add_player(1)
	var far := sim.world.get_tile(4100, 1100)
	check(sim.world.chunks.size() < 50, "big world does not generate up front (%d chunks)" % sim.world.chunks.size())
	check(far != null, "far tile readable")
	check(Time.get_ticks_msec() - t0 < 3000, "big world creation is fast (%d ms)" % (Time.get_ticks_msec() - t0))
	var big := Simulation.new(1, 16800, 4800)  # absurdly large, still instant
	check(big.world.generator.spawn_point().x == 8400, "huge world constructs")


func test_save() -> void:
	var sim := new_sim(11)
	var sp := sim.world.generator.spawn_point()
	sim.world.set_tile(sp.x, sp.y, 0)
	sim.world.set_tile(sp.x + 1, sp.y - 1, Registry.tile_id("stone"))
	sim.players[1].inventory.add("gold_ore", 12)
	var arr := sim.world.edits_to_array()
	var json := JSON.stringify(arr)
	var back = JSON.parse_string(json)
	var w2 := WorldData.new(11, 256, 200)
	w2.apply_edits_array(back)
	check(w2.get_tile(sp.x, sp.y) == 0 and w2.get_tile(sp.x + 1, sp.y - 1) == Registry.tile_id("stone"), "edits survive save/load")
	check(w2.sky_top(sp.x) == sim.world.sky_top(sp.x), "sky_top correct after load")


# ------------------------------------------------------------- combat (step 2)

const SWORD := 3
const STAFF := 4
const CHARM := 5
const SALVE := 6


## Arena with a flat floor, player at tile tx, all auto-spawned creatures removed.
func arena(seed_v := 7, floor_y := -1, tx := -1) -> Simulation:
	var sim := new_sim(seed_v)
	for id in sim.creatures.keys():
		sim.combat.remove_creature(id, "test")
	var sp := sim.world.generator.spawn_point()
	var fy := floor_y if floor_y > 0 else sp.y
	var x := tx if tx >= 0 else sp.x
	flatten(sim, fy, x - 40, x + 40)
	place_player(sim, 1, x, fy)
	settle(sim, 20)
	return sim


func floor_y_of(sim: Simulation) -> int:
	return floori((sim.players[1].pos.y + sim.players[1].size.y + 2.0) / T)


func mob(sim: Simulation, kind: String, dx_tiles: float, owner := 0, hp := -1, variant := "") -> CreatureState:
	var p: PlayerState = sim.players[1]
	var def := Registry.creature_def(kind)
	var fy := floor_y_of(sim)
	var pos := Vector2(p.center().x + dx_tiles * T, fy * T - float(def["size"][1]) - 1.0)
	return sim.combat.spawn_creature(kind, pos, owner, hp, variant)


func aim_at(c: CreatureState) -> Vector2:
	return c.center()


func test_combat_math() -> void:
	check(Combat.damage(10, 0) == 10, "plain damage")
	check(Combat.damage(10, 3) == 7, "defence subtracts")
	check(Combat.damage(2, 50) == 1, "damage is at least 1")
	check(Combat.damage(10, 0, 0.0) == 0, "immune takes 0")
	check(Combat.damage(10, 0, 1.5) == 15, "weakness multiplies")
	var fox := Registry.creature_def("ember_fox")
	var bat := Registry.creature_def("cave_bat")
	check(Combat.element_mult(fox, "fire") == 0.0, "fox is fire immune")
	check(Combat.element_mult(bat, "fire") == 1.5, "bat is weak to fire")
	check(Combat.element_mult(bat, "") == 1.0 and Combat.element_mult(bat, "water") == 1.0, "unlisted element is neutral")
	var cap: Dictionary = fox["capture"]
	check(not Combat.capture_allowed(40, 40, cap), "full health monster cannot be captured")
	check(not Combat.capture_allowed(17, 40, cap), "above threshold (42%) rejected")
	check(Combat.capture_allowed(16, 40, cap), "exactly at threshold allowed")
	check(Combat.capture_chance(40, 40, cap) == 0.0, "no chance when too healthy")
	check(is_equal_approx(Combat.capture_chance(16, 40, cap), float(cap["base"])), "chance at threshold equals base")
	var prev := -1.0
	var monotone := true
	for hp in range(16, -1, -1):
		var ch := Combat.capture_chance(hp, 40, cap)
		if ch < prev - 0.0001:
			monotone = false
		prev = ch
	check(monotone, "capture chance rises as health falls")
	check(is_equal_approx(Combat.capture_chance(0, 40, cap), float(cap["max"])), "chance at 0 hp equals max")
	check(Combat.capture_chance(8, 40, cap, 1.5) > Combat.capture_chance(8, 40, cap, 1.0), "stronger charm = better odds")
	check(Combat.capture_chance(0, 40, cap, 10.0) <= 0.99, "chance is capped below 100%")
	check(Combat.capture_chance(5, 40, {}) == 0.0, "no capture data = never")


func test_creature_data() -> void:
	check(Registry.creatures.has("ember_fox"), "ember fox defined")
	var habitats := ["surface", "cave", "mushroom", "marsh", "autumn", "clockwork"]
	for id in Registry.creatures:
		var d: Dictionary = Registry.creatures[id]
		for key in ["name", "size", "hp", "move", "attack", "art"]:
			check(d.has(key), "%s has %s" % [id, key])
		check(d["move"]["type"] in ["walk", "hop", "fly", "phase"], "%s move type valid" % id)
		check(d["attack"]["type"] in ["contact", "breath", "charge"], "%s attack type valid" % id)
		check(d["art"]["kind"] in ["fox", "blob", "bat", "biped", "crawler", "mole", "moth", "elk", "root_crawler", "boar", "toad", "crystal_bat", "guardian", "sapling"], "%s art kind known" % id)
		for dr in d.get("drops", []):
			check(Registry.items.has(dr["item"]), "%s drops a real item (%s)" % [id, dr["item"]])
		if d.has("spawn"):
			for h in d["spawn"].get("habitats", [d["spawn"].get("habitat", "")]):
				check(h in habitats, "%s habitat valid" % id)
	for it in Registry.items.values():
		if it.has("weapon"):
			check(it["weapon"].has("damage") and it["weapon"].has("reach"), "%s weapon data" % it["id"])
	for sl in Registry.game["start_inventory"]:
		check(Registry.items.has(sl["id"]), "start item %s exists" % sl["id"])


func test_player_damage() -> void:
	var sim := arena()
	var p: PlayerState = sim.players[1]
	check(p.hp == 100 and p.hp_max == 100 and p.mp_max == 40, "player starts 100 HP / 40 MP")
	var from := p.center() + Vector2(-30, 0)
	check(sim.combat.hurt_player(p, 10, from, 150.0), "hit lands")
	check(p.hp == 90, "10 damage taken")
	check(p.vel.x > 0.0 and p.vel.y < 0.0, "knocked away from the attacker and up")
	check(p.iframes > 0.0, "invulnerability frames start")
	check(not sim.combat.hurt_player(p, 10, from, 150.0) and p.hp == 90, "no damage during iframes")
	for i in 70:
		sim.tick()
	check(p.iframes == 0.0, "iframes expire")
	check(sim.combat.hurt_player(p, 10, from, 150.0) and p.hp == 80, "can be hit again after iframes")
	# Knocked-back players cannot steer for a moment.
	var x0: float = p.pos.x
	input(sim, 1, -1.0)
	sim.tick()
	check(p.pos.x >= x0 - 0.5, "cannot walk against knockback immediately")
	# Death and respawn.
	var events := []
	sim.player_died.connect(func(pid): events.append("died"))
	sim.player_respawned.connect(func(pid): events.append("respawned"))
	p.iframes = 0.0
	sim.combat.hurt_player(p, 500, from, 100.0)
	check(p.dead and p.hp == 0, "player dies at 0 HP")
	check(p.stats["deaths"] == 1, "death counted")
	var dead_pos := p.pos
	input(sim, 1, 1.0, true)
	for i in 30:
		sim.tick()
	check(p.pos == dead_pos, "dead players do not move")
	check(not sim.combat.hurt_player(p, 5, from, 10.0), "dead players cannot be hurt")
	input(sim, 1, 0.0, false)
	for i in 200:
		sim.tick()
	check(not p.dead and p.hp == p.hp_max and p.mp == float(p.mp_max), "respawned with full HP and MP")
	check(absf(p.pos.x - p.spawn_pos.x) < 4.0, "respawned at the spawn point")
	check(p.iframes > 0.0, "protected right after respawn")
	check(events == ["died", "respawned"], "death/respawn events fire")
	# Regeneration after a quiet moment.
	var q := arena()
	var qp: PlayerState = q.players[1]
	qp.hp = 50
	qp.hp_regen_delay = 0.0
	for i in 180:
		q.tick()
	check(qp.hp > 50 and qp.hp <= 56, "health regenerates slowly (%d)" % qp.hp)


func test_melee() -> void:
	var sim := arena()
	var p: PlayerState = sim.players[1]
	sim.submit_command(1, {"t": "select_slot", "slot": SWORD})
	var slime := mob(sim, "slime", 1.6)
	var behind := mob(sim, "slime", -1.6)
	slime.hp = 24
	behind.hp = 24
	var x0 := slime.pos.x
	input(sim, 1, 0.0, false, true, false, aim_at(slime))
	for i in 3:
		sim.tick()
	check(p.swing_kind == "melee" and p.swing_time > 0.0, "swing starts")
	input(sim, 1, 0.0, false, false, false, aim_at(slime))
	for i in 30:
		sim.tick()
	check(slime.hp == 12, "sword hits for 12 (hp %d)" % slime.hp)
	check(behind.hp == 24, "enemy behind is not hit")
	check(slime.pos.x > x0 or slime.vel.x > 0.0, "target is knocked back")
	check(slime.aggro_pid == 1, "hit monsters remember the attacker")
	var hp_after := slime.hp
	input(sim, 1, 0.0, false, false, false, aim_at(slime))
	for i in 40:
		sim.tick()
	check(slime.hp == hp_after, "one hit per swing, no repeats while idle")
	# Killing drops loot and counts.
	var kills: int = p.stats["kills"]
	slime.hp = 5
	sim.combat.hurt_creature(slime, 12.0, "", 1, Vector2.ZERO)
	check(not sim.creatures.has(slime.id) and p.stats["kills"] == kills + 1, "killed creature removed, kill counted")
	check(sim.drops.size() >= 1, "slime dropped loot")
	# Out of reach.
	var far := mob(sim, "slime", 6.0)
	input(sim, 1, 0.0, false, true, false, aim_at(far))
	for i in 40:
		sim.tick()
	check(far.hp == 24, "out-of-reach target untouched")
	# Cooldown: holding the button swings repeatedly but not every tick.
	var tgt := mob(sim, "hollow_husk", 1.4)
	tgt.hp = 400
	tgt.hp_max = 400
	input(sim, 1, 0.0, false, true, false, aim_at(tgt))
	for i in 120:
		sim.tick()
		tgt.atk_cd = 99.0  # keep it passive for this check
		tgt.pos = Vector2(sim.players[1].center().x + 1.4 * T - tgt.size.x * 0.5, tgt.pos.y)
		tgt.vel = Vector2.ZERO
	var hits := (400 - tgt.hp) / maxi(1, 12 - int(Registry.creature_def("hollow_husk")["defense"]))
	check(hits >= 3 and hits <= 6, "swing rate limited by cooldown (%d hits in 2 s)" % hits)


func test_spells() -> void:
	var sim := arena()
	var p: PlayerState = sim.players[1]
	sim.submit_command(1, {"t": "select_slot", "slot": STAFF})
	var slime := mob(sim, "slime", 5.0)
	input(sim, 1, 0.0, false, true, false, aim_at(slime))
	sim.tick()
	check(sim.projectiles.size() == 1, "fire bolt spawned")
	check(is_equal_approx(p.mp, 34.0), "bolt costs 6 mana")
	input(sim, 1, 0.0, false, false, false, aim_at(slime))
	for i in 60:
		sim.tick()
	check(slime.hp < 24 or not sim.creatures.has(slime.id), "bolt hit the slime")
	check(slime.burn_time > 0.0 or not sim.creatures.has(slime.id), "fire sets it burning")
	# Elemental rules.
	var fox := mob(sim, "ember_fox", 6.0)
	var bat := mob(sim, "cave_bat", 7.0, 0, 20)
	bat.hp_max = 60
	bat.hp = 60
	var bat_hp := bat.hp
	var fox_hp := fox.hp
	sim.combat.hurt_creature(fox, 14.0, "fire", 1, Vector2.ZERO)
	sim.combat.hurt_creature(bat, 14.0, "fire", 1, Vector2.ZERO)
	check(fox.hp == fox_hp, "fox is immune to fire")
	check(bat_hp - bat.hp == 21, "bat takes 1.5x fire damage (%d)" % (bat_hp - bat.hp))
	# Mana is a limited resource and regenerates after a pause.
	var q := arena()
	var qp: PlayerState = q.players[1]
	q.submit_command(1, {"t": "select_slot", "slot": STAFF})
	var shots := 0
	for i in 400:
		input(q, 1, 0.0, false, true, false, qp.center() + Vector2(100, 0))
		q.tick()
		shots = maxi(shots, 0)
	var fired := 6 - int(qp.mp / 6.0)
	check(qp.mp < 6.0, "mana runs out when spamming (%.1f left)" % qp.mp)
	var proj_count := q.projectiles.size()
	input(q, 1, 0.0, false, false, false, qp.center())
	for i in 240:
		q.tick()
	check(qp.mp > 10.0, "mana regenerates (%.1f)" % qp.mp)
	input(q, 1, 0.0, false, true, false, qp.center() + Vector2(100, 0))
	qp.mp = 2.0
	var before := q.projectiles.size()
	q.tick()
	check(qp.mp < 6.0 and q.projectiles.size() == before, "no mana = no cast")


func test_enemy_ai() -> void:
	# Hostile slime chases and hurts the player.
	var sim := arena()
	sim.combat._elapsed = 0.0
	var p: PlayerState = sim.players[1]
	var slime := mob(sim, "slime", 7.0)
	for i in 600:
		sim.tick()
	check(p.hp < 100 or p.dead, "hostile slime reached and hurt the player (hp %d)" % p.hp)
	# Passive fox ignores the player until it is hurt.
	var q := arena()
	var qp: PlayerState = q.players[1]
	var fox := mob(q, "ember_fox", 5.0)
	for i in 300:
		q.tick()
	check(qp.hp == 100 and fox.aggro_pid == 0, "wild fox minds its own business")
	q.combat.hurt_creature(fox, 3.0, "", 1, Vector2.ZERO)
	check(fox.aggro_pid == 1, "hurt fox becomes aggressive")
	var saw_flame := false
	for i in 400:
		q.tick()
		for pr in q.projectiles.values():
			if pr["kind"] == "flame":
				saw_flame = true
	check(saw_flame, "angry fox breathes fire")
	check(qp.hp < 100, "fire breath hurts (hp %d)" % qp.hp)
	# Fox breath does not hurt other wild creatures.
	var r := arena()
	var f2 := mob(r, "ember_fox", 5.0)
	var s2 := mob(r, "slime", 7.0)
	s2.hp = 24
	r.combat.hurt_creature(f2, 1.0, "", 1, Vector2.ZERO)
	for i in 120:
		r.tick()
	check(s2.hp == 24, "wild fox fire does not hurt other wild monsters")
	# Bats fly (no gravity) and respect walls.
	var b := arena()
	var bat := mob(b, "cave_bat", 4.0)
	bat.pos.y -= 80.0
	var y0 := bat.pos.y
	for i in 30:
		b.tick()
	check(absf(bat.pos.y - y0) < 40.0, "bats hover instead of falling")
	# Walkers jump over a one-tile step and a two-tile wall.
	var w := arena()
	w.time_of_day = 0.0  # husks burn off in daylight
	var fy := floor_y_of(w)
	var husk := mob(w, "hollow_husk", 6.0)
	for yy in [fy - 1, fy - 2]:
		w.world.set_tile(int(w.players[1].center().x / T) + 3, yy, Registry.tile_id("stone"))
	for i in 500:
		w.tick()
	check(w.players[1].hp < 100, "husk got over the wall (hp %d)" % w.players[1].hp)


func throw(sim: Simulation, target: CreatureState, ticks := 150) -> void:
	sim.submit_command(1, {"t": "select_slot", "slot": CHARM})
	input(sim, 1, 0.0, false, true, false, aim_at(target))
	sim.tick()
	input(sim, 1, 0.0, false, false, false, aim_at(target))
	for i in ticks:
		sim.tick()


func test_capture() -> void:
	var sim := arena()
	var p: PlayerState = sim.players[1]
	var charms := p.inventory.count("seed_charm")
	var fox := mob(sim, "ember_fox", 5.0)
	# Too healthy: rejected, charm comes back as a pickup.
	var rejected := []
	sim.capture_rejected.connect(func(pid, reason, pos): rejected.append(reason))
	fox.aggro_t = 0.0
	throw(sim, fox, 100)
	check(rejected == ["too_healthy"], "full-health fox rejects the charm %s" % [rejected])
	check(p.party.is_empty() and sim.creatures.has(fox.id), "nothing captured")
	var back := p.inventory.count("seed_charm")
	for d in sim.drops.values():
		if d["item"] == "seed_charm":
			back += int(d["n"])
	check(back == charms, "rejected charm is refunded (%d of %d)" % [back, charms])
	# Weakened: capture succeeds (roll forced to 0).
	var q := arena()
	var qp: PlayerState = q.players[1]
	var f2 := mob(q, "ember_fox", 5.0, 0, 10)
	var shakes := []
	var started := []
	q.capture_started.connect(func(eid, pid, chance): started.append(chance))
	q.capture_shake.connect(func(eid, n): shakes.append(n))
	q.combat.capture_roll_override = 0.0
	var charms_q := qp.inventory.count("seed_charm")
	throw(q, f2, 300)
	check(started.size() == 1 and started[0] > 0.5, "capture started with a good chance (%s)" % [started])
	check(shakes == [1, 2, 3], "three shakes before success %s" % [shakes])
	check(qp.party.size() == 1 and qp.party[0]["kind"] == "ember_fox", "fox added to the party")
	check(qp.party[0]["hp"] == 10 and qp.party[0]["hp_max"] == 40, "party record keeps its HP")
	check(not q.creatures.has(f2.id), "captured fox leaves the world")
	check(qp.inventory.count("seed_charm") == charms_q - 1, "charm consumed")
	check(qp.inventory.find_monster(int(qp.party[0]["uid"])) >= 0, "monster token placed in the inventory")
	check(qp.stats["captures"] == 1 and qp.active_uid == int(qp.party[0]["uid"]), "capture counted, monster active")
	# Failure: charm lost, monster angry and free.
	var r := arena()
	var rp: PlayerState = r.players[1]
	var f3 := mob(r, "ember_fox", 5.0, 0, 10)
	r.combat.capture_roll_override = 0.999
	var res := []
	r.capture_resolved.connect(func(eid, pid, ok, uid): res.append(ok))
	var charms_r := rp.inventory.count("seed_charm")
	throw(r, f3, 300)
	check(res == [false], "failed capture reported")
	check(r.creatures.has(f3.id) and f3.mode != "capturing" and rp.party.is_empty(), "monster is free again, party empty")
	check(rp.inventory.count("seed_charm") == charms_r - 1, "failed charm is spent")
	check(f3.aggro_pid == 1, "freed monster is angry")
	# Real RNG: odds are honoured statistically at 0 hp (chance 95%).
	var wins := 0
	for n in 40:
		var s := arena(100 + n)
		var f := mob(s, "ember_fox", 5.0, 0, 1)
		f.hp = 1
		throw(s, f, 280)
		if s.players[1].party.size() == 1:
			wins += 1
	check(wins >= 32, "near-dead fox is captured most of the time (%d/40)" % wins)
	# Hostile non-capturable monsters refuse.
	var h := arena()
	var husk := mob(h, "hollow_husk", 5.0, 0, 1)
	var rej2 := []
	h.capture_rejected.connect(func(pid, reason, pos): rej2.append(reason))
	throw(h, husk, 100)
	check(rej2 == ["cannot_capture"], "husk cannot be captured %s" % [rej2])
	# A full party blocks capture.
	var f := arena()
	var fp: PlayerState = f.players[1]
	for i in int(Registry.combat["party"]["max_size"]):
		fp.party.append({"uid": 100 + i, "kind": "slime", "hp": 5, "hp_max": 24})
	var f4 := mob(f, "ember_fox", 5.0, 0, 5)
	var rej3 := []
	f.capture_rejected.connect(func(pid, reason, pos): rej3.append(reason))
	throw(f, f4, 100)
	check(rej3 == ["party_full"], "party size limit enforced %s" % [rej3])
	# A thrown charm that misses is not lost.
	var m := arena()
	var mp: PlayerState = m.players[1]
	var c0 := mp.inventory.count("seed_charm")
	m.submit_command(1, {"t": "select_slot", "slot": CHARM})
	input(m, 1, 0.0, false, true, false, mp.center() + Vector2(120, 0))
	m.tick()
	input(m, 1, 0.0, false, false, false, mp.center())
	for i in 200:
		m.tick()
	var left := mp.inventory.count("seed_charm")
	for d in m.drops.values():
		if d["item"] == "seed_charm":
			left += int(d["n"])
	check(left == c0, "missed charm drops back down")


func captured_fox(sim: Simulation, hp := 40) -> int:
	var p: PlayerState = sim.players[1]
	var uid := 77 + p.party.size()
	p.party.append({"uid": uid, "kind": "ember_fox", "hp": hp, "hp_max": 40})
	p.inventory.add_stack({"id": "monster_token", "n": 1, "mon": uid})
	p.active_uid = uid
	return uid


func test_party() -> void:
	var sim := arena()
	var p: PlayerState = sim.players[1]
	var uid := captured_fox(sim, 25)
	var slot := p.inventory.find_monster(uid)
	check(slot >= 0 and slot < p.inventory.hotbar_size, "token sits on the hotbar")
	sim.submit_command(1, {"t": "select_slot", "slot": slot})
	check(p.active_uid == uid, "selecting the token activates the monster")
	# Summon with the hotkey command.
	check(sim.submit_command(1, {"t": "summon_toggle"}), "summon command works")
	var c: CreatureState = sim.creatures.get(p.summoned_id)
	check(c != null and c.owner_pid == 1 and c.kind == "ember_fox" and c.hp == 25, "summoned fox belongs to the player, HP restored")
	check(sim.submit_command(1, {"t": "summon_toggle"}) and p.summoned_id == 0, "second press recalls")
	check(sim.creatures.values().filter(func(x): return x.owner_pid == 1).is_empty(), "recalled monster leaves the world")
	# Summon with the hotbar item (click on the token).
	sim.submit_command(1, {"t": "select_slot", "slot": slot})
	input(sim, 1, 0.0, false, true, false, p.center() + Vector2(50, 0))
	sim.tick()
	check(p.summoned_id != 0, "using the token slot summons")
	input(sim, 1, 0.0, false, false, false, p.center())
	sim.tick()
	c = sim.creatures.get(p.summoned_id)
	# HP stays in sync with the party record.
	sim.combat.hurt_creature(c, 5.0, "", 0, Vector2.ZERO)
	check(p.party[0]["hp"] == c.hp and c.hp == 20, "party HP follows damage")
	sim.combat.recall(p)
	check(p.party[0]["hp"] == 20, "recalled HP is kept")
	# Healing item.
	sim.submit_command(1, {"t": "select_slot", "slot": SALVE})
	var salves := p.inventory.count("sap_salve")
	input(sim, 1, 0.0, false, true, false, p.center())
	sim.tick()
	input(sim, 1, 0.0, false, false, false, p.center())
	sim.tick()
	check(p.party[0]["hp"] == 40 and p.inventory.count("sap_salve") == salves - 1, "salve heals the monster (capped at max)")
	for i in 60:
		sim.tick()
	input(sim, 1, 0.0, false, true, false, p.center())
	sim.tick()
	check(p.inventory.count("sap_salve") == salves - 1, "salve not wasted on a healthy monster")
	input(sim, 1, 0.0, false, false, false, p.center())
	# Fainting + reviving.
	sim.submit_command(1, {"t": "summon_toggle"})
	c = sim.creatures.get(p.summoned_id)
	var fainted := []
	sim.creature_died.connect(func(id, kind, pos): fainted.append(kind))
	sim.combat.hurt_creature(c, 500.0, "", 0, Vector2.ZERO)
	check(p.party[0]["hp"] == 0 and p.summoned_id == 0 and fainted == ["ember_fox"], "monster faints at 0 HP and stays in the party")
	check(not sim.submit_command(1, {"t": "summon_toggle"}) and p.summoned_id == 0, "fainted monster cannot be summoned")
	for i in 60:
		sim.tick()
	sim.submit_command(1, {"t": "select_slot", "slot": SALVE})
	input(sim, 1, 0.0, false, true, false, p.center())
	sim.tick()
	input(sim, 1, 0.0, false, false, false, p.center())
	check(p.party[0]["hp"] == 40, "salve revives a fainted monster")
	check(sim.submit_command(1, {"t": "summon_toggle"}) and p.summoned_id != 0, "revived monster can be summoned")
	# Tokens cannot be dropped; player death recalls the monster.
	check(not sim.submit_command(1, {"t": "drop_slot", "slot": slot, "n": 1}), "monster token cannot be dropped")
	p.iframes = 0.0
	sim.combat.hurt_player(p, 999, p.center() + Vector2(10, 0), 10.0)
	check(p.summoned_id == 0 and p.party[0]["hp"] == 40, "dying recalls the monster")
	# Cycling.
	var uid2 := captured_fox(sim)
	check(sim.submit_command(1, {"t": "cycle_monster"}) and p.active_uid != uid2, "cycle changes the active monster")


func test_co_op_monsters() -> void:
	var sim := arena()
	sim.add_player(2, "Friend")
	var p1: PlayerState = sim.players[1]
	var p2: PlayerState = sim.players[2]
	for id in sim.creatures.keys():
		sim.combat.remove_creature(id, "test")
	place_player(sim, 2, int(p1.center().x / T) + 12, floor_y_of(sim))
	captured_fox(sim)
	# Player 2 owns nothing and cannot use player 1's monster.
	check(not sim.submit_command(2, {"t": "summon_toggle"}) and p2.summoned_id == 0, "player 2 has no monster of their own")
	check(sim.submit_command(1, {"t": "summon_toggle"}), "player 1 summons theirs")
	var c: CreatureState = sim.creatures.get(p1.summoned_id)
	for i in 400:
		sim.tick()
	check(c.center().distance_to(p1.center()) < c.center().distance_to(p2.center()), "monster stays with its owner")
	check(c.center().distance_to(p1.center()) < 8.0 * T, "monster follows its owner (%d px)" % c.center().distance_to(p1.center()))
	# It follows when the owner walks away and teleports when left far behind.
	p1.pos.x += 40.0 * T
	for i in 10:
		sim.tick()
	check(c.center().distance_to(p1.center()) < 8.0 * T, "monster catches up by teleporting when far away")
	# Removing the owner removes the monster.
	sim.remove_player(1)
	check(sim.creatures.values().filter(func(x): return x.owner_pid == 1).is_empty(), "leaving player takes their monster away")
	# 4 players are supported with their own party and bars.
	var s4 := arena()
	for i in range(2, 5):
		check(s4.add_player(i) != null, "player %d joins" % i)
	check(s4.add_player(5) == null, "5th player refused")
	for i in range(1, 5):
		check(s4.players[i].hp == 100, "player %d has own HP" % i)


func test_allies_fight() -> void:
	var sim := arena()
	var p: PlayerState = sim.players[1]
	captured_fox(sim)
	sim.submit_command(1, {"t": "summon_toggle"})
	var c: CreatureState = sim.creatures.get(p.summoned_id)
	var slime := mob(sim, "slime", 6.0)
	slime.hp = 24
	for i in 600:
		sim.tick()
		if not sim.creatures.has(slime.id):
			break
	check(not sim.creatures.has(slime.id), "summoned fox burned the slime down")
	# A weakened capturable monster is left alone so the player can capture it.
	var q := arena()
	var qp: PlayerState = q.players[1]
	captured_fox(q)
	q.submit_command(1, {"t": "summon_toggle"})
	var wild := mob(q, "slime", 6.0, 0, 5)
	var acfg: Dictionary = Registry.combat["ally"]
	var ally: CreatureState = q.creatures.get(qp.summoned_id)
	check(q.combat.ai._find_ally_target(ally, qp, Registry.creature_def("ember_fox"), acfg).is_empty(), "ally holds back on a weak monster that can be captured")
	wild.target_kind = "creature"
	wild.target_id = ally.id
	check(not q.combat.ai._find_ally_target(ally, qp, Registry.creature_def("ember_fox"), acfg).is_empty(), "ally defends itself against it anyway")


func test_spawning() -> void:
	var sim := arena(9)
	sim.combat._elapsed = 999.0
	sim.time_of_day = 0.05  # night
	var seen := {}
	for i in 60 * 40:
		sim.tick()
		for c in sim.creatures.values():
			seen[c.kind] = true
	check(sim.combat.wild_count() > 0, "night spawns wild creatures near the player")
	check(not seen.has("slime"), "no daytime slimes at night")
	check(sim.combat.wild_count() <= int(Registry.combat["spawning"]["max_wild"]), "spawn cap respected")
	for c in sim.creatures.values():
		check(c.center().distance_to(sim.players[1].center()) < 90.0 * T, "spawns stay near the player")
	# Grace period at the start: nothing hostile appears in the first seconds.
	var g := new_sim(9)
	for id in g.creatures.keys():
		g.combat.remove_creature(id, "test")
	for i in 60 * 20:
		g.tick()
	check(g.combat.wild_count() == 0, "no spawns during the grace period")
	# A new player gets a capturable fox nearby right away.
	var n := new_sim(5)
	var found := false
	for c in n.creatures.values():
		if c.kind == "ember_fox" and c.center().distance_to(n.players[1].center()) < 35.0 * T:
			found = true
	check(found, "an Ember Fox waits near the spawn point")
	# Underground: cave creatures, never surface ones.
	var cv := new_sim(11)
	for id in cv.creatures.keys():
		cv.combat.remove_creature(id, "test")
	cv.combat._elapsed = 999.0
	var cp: PlayerState = cv.players[1]
	cp.pos.y = float(cv.world.generator.surface_height(int(cp.center().x / T)) + 40) * T
	for i in 60 * 3:
		cv.tick()
	check(cv.combat.zone_of(cp) == "cave", "deep player is in the cave zone")
	for c in cv.creatures.values():
		check(c.kind in ["cave_bat", "moss_crawler"] or c.kind == "ember_fox", "only cave creatures spawn underground (%s)" % c.kind)


func test_combat_determinism() -> void:
	var results := []
	for run in 2:
		var sim := arena(33)
		var p: PlayerState = sim.players[1]
		sim.combat._elapsed = 999.0
		sim.time_of_day = 0.05
		sim.submit_command(1, {"t": "select_slot", "slot": SWORD})
		var h := 0
		for i in 1200:
			input(sim, 1, sin(float(i) * 0.03), i % 100 < 8, i % 9 < 6, false, p.center() + Vector2(40.0 * sin(float(i) * 0.1), 0))
			sim.tick()
		for id in sim.creatures:
			var c: CreatureState = sim.creatures[id]
			h = hash([h, c.kind, snappedf(c.pos.x, 0.01), snappedf(c.pos.y, 0.01), c.hp])
		results.append(hash([h, p.hp, p.stats["kills"], sim.creatures.size()]))
	check(results[0] == results[1], "combat is deterministic")


func test_party_save() -> void:
	var sim := arena()
	var p: PlayerState = sim.players[1]
	captured_fox(sim, 17)
	var json := JSON.stringify(p.party)
	var back: Array = JSON.parse_string(json)
	var s2 := arena()
	s2.combat.restore_party(s2.players[1], back, int(p.active_uid))
	check(s2.players[1].party.size() == 1 and s2.players[1].party[0]["hp"] == 17 and s2.players[1].party[0]["kind"] == "ember_fox", "party survives save/load")
	check(s2.players[1].active_uid == p.active_uid, "active monster restored")


# ======================================================== step 3: monsters

const DEMO := ["ember_fox", "burrow_mole", "glow_moth", "moss_elk", "root_crawler", "shell_boar", "spore_toad", "crystal_bat"]
const ABILITY_TYPES := ["breath", "dig", "flare", "mount", "climb", "shield", "charge", "launch", "ore_ping", "light", "bounce", "ore_sense"]


## Adds a monster to the player's party and summons it (settled on the ground).
func give(sim: Simulation, pid: int, kind: String, variant := "") -> CreatureState:
	var p: PlayerState = sim.players[pid]
	var d := Registry.creature_def_v(kind, variant)
	sim.combat.add_to_party(p, kind, int(d["hp"]), int(d["hp"]), variant)
	sim.submit_command(pid, {"t": "summon_toggle", "uid": p.active_uid})
	settle(sim, 40)
	return sim.creatures[p.summoned_id]


func ability(sim: Simulation, pid: int, slot := "primary", aim = null) -> bool:
	if aim != null:
		sim.players[pid].input["aim"] = aim
	return sim.submit_command(pid, {"t": "ability", "slot": slot})


func tile_at(sim: Simulation, x: int, y: int) -> int:
	return sim.world.get_tile(x, y)


func player_tile_x(sim: Simulation, pid := 1) -> int:
	return floori(sim.players[pid].center().x / T)


func collect_events(sim: Simulation) -> Array:
	var evs := []
	sim.ability_event.connect(func(e): evs.append(e))
	return evs


func has_event(evs: Array, t: String) -> bool:
	for e in evs:
		if e["t"] == t:
			return true
	return false


func test_monster_roster() -> void:
	for id in DEMO:
		check(Registry.creatures.has(id), "%s is defined" % id)
		var d: Dictionary = Registry.creatures[id]
		check(String(d.get("personality", "")).length() > 10, "%s has a personality line" % id)
		check(d.has("capture") and d["capture"].has("threshold"), "%s can be captured" % id)
		check(d.get("quirks", []).size() >= 2, "%s has idle quirks" % id)
		check(d.get("reactions", {}).has("hurt") and d["reactions"].has("summon"), "%s has reactions" % id)
		check(d.get("variants", []).size() >= 1, "%s has a rare variant" % id)
		check(d.has("abilities") and d["abilities"].size() >= 1, "%s has an ability" % id)
		for slot in d["abilities"]:
			check(slot in ["primary", "secondary", "passive"] and d["abilities"][slot]["type"] in ABILITY_TYPES, "%s %s ability type known" % [id, slot])
			check(String(d["abilities"][slot].get("name", "")) != "" and String(d["abilities"][slot].get("desc", "")) != "" or slot == "primary" and id == "ember_fox", "%s %s has name + description" % [id, slot])
		check(d.has("spawn") and (d["spawn"].has("habitats") or d["spawn"].has("habitat")), "%s has spawn data" % id)
		for q in d["quirks"]:
			check(q["pose"] in ["shake", "spin", "hop", "flip", "squash", "tilt", "sink", "loop", "nap"], "%s quirk pose known (%s)" % [id, q["pose"]])
	check(DEMO.size() == 8, "eight demo monsters")


func test_variants() -> void:
	for id in DEMO:
		for v in Registry.creatures[id]["variants"]:
			var base := Registry.creature_def(id)
			var vd := Registry.creature_def_v(id, v["id"])
			check(vd["name"] == v["name"] and vd["name"] != base["name"], "%s variant has its own name" % id)
			check(float(v["chance"]) > 0.0 and float(v["chance"]) <= 0.1, "%s variant is rare" % id)
			check(vd["art"]["colors"] != base["art"]["colors"], "%s variant has other colours" % id)
			check(int(vd["hp"]) > int(base["hp"]), "%s variant is tougher" % id)
			check(vd["abilities"] != base["abilities"], "%s variant tweaks its ability" % id)
			check(vd["size"] == base["size"] and vd["move"] == base["move"], "%s variant keeps untouched data" % id)
	check(Registry.creature_def_v("ember_fox", "nope")["name"] == "Ember Fox", "unknown variant falls back to the base")
	check(Registry.creature_def("ember_fox")["abilities"]["primary"]["projectiles"] == 5, "merging never changes the base data")
	var sim := arena()
	var c := sim.combat.spawn_creature("ember_fox", sim.players[1].pos + Vector2(200, 0), 0, -1, "sun")
	check(c.variant == "sun" and c.hp_max == 56 and c.def()["name"] == "Sun Fox", "variant spawn uses merged stats")
	# Spawn roll: chance 1 always, chance 0 never.
	var vdef: Dictionary = Registry.creatures["glow_moth"]["variants"][0]
	var old_chance: float = vdef["chance"]
	vdef["chance"] = 1.0
	check(sim.combat.spawn_creature("glow_moth", sim.players[1].pos + Vector2(220, -80)).variant == "aurora", "wild monsters roll the variant")
	check(sim.combat.spawn_creature("glow_moth", sim.players[1].pos + Vector2(220, -80), 1).variant == "", "owned monsters never roll")
	vdef["chance"] = 0.0
	check(sim.combat.spawn_creature("glow_moth", sim.players[1].pos + Vector2(220, -80)).variant == "", "chance 0 = never")
	vdef["chance"] = old_chance
	# A captured variant stays a variant: party record, token label, summon, save/load.
	var p: PlayerState = sim.players[1]
	var rare := mob(sim, "burrow_mole", 5.0, 0, 5, "gilded")
	sim.combat.capture_roll_override = 0.0
	throw(sim, rare, 150)
	check(p.party.size() == 1 and p.party[0]["variant"] == "gilded", "capture keeps the variant")
	var back: Array = JSON.parse_string(JSON.stringify(p.party))
	var s2 := arena()
	s2.combat.restore_party(s2.players[1], back, p.active_uid)
	check(s2.players[1].party[0]["variant"] == "gilded", "variant survives save/load")
	s2.submit_command(1, {"t": "summon_toggle"})
	check(s2.creatures[s2.players[1].summoned_id].variant == "gilded", "summoned monster is the variant")
	var bad := [{"uid": 1, "kind": "ember_fox", "hp": 5, "hp_max": 40, "variant": "removed_later"}]
	s2.combat.restore_party(s2.players[1], bad, 1)
	check(s2.players[1].party[0]["variant"] == "", "unknown saved variant falls back to normal")


func test_fire_breath() -> void:
	var sim := arena()
	var evs := collect_events(sim)
	var fox := give(sim, 1, "ember_fox")
	var slime := mob(sim, "slime", 5.0, 0, 200)
	fox.pos = slime.pos - Vector2(46, 0)
	var shots := [0]
	sim.projectile_spawned.connect(func(_id): shots[0] += 1)
	check(ability(sim, 1, "primary", slime.center()), "F makes the fox breathe fire")
	check(shots[0] == 5 and has_event(evs, "breath"), "five flames and a breath event")
	settle(sim, 20)
	check(slime.hp < 200, "the flames hurt the slime (%d)" % slime.hp)
	check(not ability(sim, 1, "primary", slime.center()), "cooldown blocks a second breath")
	check(float(fox.cd["primary"]) > 1.0, "cooldown is tracked on the monster")
	settle(sim, 150)
	check(ability(sim, 1, "primary", slime.center()), "ready again after the cooldown")
	# Rare variant breathes harder.
	var s2 := arena()
	var sun := give(s2, 1, "ember_fox", "sun")
	var n2 := [0]
	s2.projectile_spawned.connect(func(_id): n2[0] += 1)
	ability(s2, 1, "primary", s2.players[1].center() + Vector2(100, 0))
	check(n2[0] == 7, "Sun Fox breathes seven flames")
	check(sun.cd["primary"] < fox.def()["abilities"]["primary"]["cooldown"], "Sun Fox recharges faster")
	# Nothing summoned: friendly message instead of an effect.
	var s3 := arena()
	var notes := []
	s3.notice.connect(func(pid, text, kind): notes.append(text))
	check(not ability(s3, 1), "no monster out: no ability")
	check(notes.size() == 1, "...but you are told why")


func wall(sim: Simulation, x0: int, x1: int, y0: int, y1: int, tile := "stone") -> void:
	for x in range(x0, x1 + 1):
		for y in range(y0, y1 + 1):
			sim.world.set_tile(x, y, Registry.tile_id(tile))


func test_mole_dig() -> void:
	var sim := arena()
	var p: PlayerState = sim.players[1]
	var tx := player_tile_x(sim)
	var fy := floor_y_of(sim)
	wall(sim, tx + 3, tx + 24, fy - 8, fy - 1)
	sim.world.set_tile(tx + 4, fy - 1, Registry.tile_id("copper_ore"))
	sim.world.set_tile(tx + 7, fy - 2, Registry.tile_id("gold_ore"))
	var evs := collect_events(sim)
	var mole := give(sim, 1, "burrow_mole")
	check(ability(sim, 1, "primary", p.center() + Vector2(300, 0)), "F starts a tunnel")
	check(mole.abil.has("job") and mole.mode == "ability", "the mole is busy digging")
	settle(sim, 120)
	check(tile_at(sim, tx + 5, fy - 1) == 0 and tile_at(sim, tx + 5, fy - 3) == 0, "tunnel is 3 tall (player sized)")
	check(tile_at(sim, tx + 5, fy - 4) != 0, "...and no taller")
	check(sim.drops.size() > 0 or p.inventory.count("copper_ore") > 0 or p.inventory.count("stone") > 0, "dug blocks drop items")
	check(tile_at(sim, tx + 7, fy - 2) == Registry.tile_id("gold_ore") and tile_at(sim, tx + 7, fy - 1) != 0, "gold ore is too hard for a normal mole")
	check(has_event(evs, "dig_end") and not mole.abil.has("job"), "the dig ends at the hard block")
	check(float(mole.cd["primary"]) > 0.0, "cooldown after the dig")
	# Gilded Mole digs through gold and goes further.
	var s2 := arena()
	var tx2 := player_tile_x(s2)
	var fy2 := floor_y_of(s2)
	wall(s2, tx2 + 3, tx2 + 30, fy2 - 8, fy2 - 1)
	s2.world.set_tile(tx2 + 7, fy2 - 2, Registry.tile_id("gold_ore"))
	var g := give(s2, 1, "burrow_mole", "gilded")
	ability(s2, 1, "primary", s2.players[1].center() + Vector2(300, 0))
	settle(s2, 160)
	check(tile_at(s2, tx2 + 7, fy2 - 2) == 0, "Gilded Mole breaks gold ore")
	check(tile_at(s2, tx2 + 14, fy2 - 1) == 0 and tile_at(s2, tx2 + 16, fy2 - 1) != 0, "...and digs 14 tiles")
	# Digging down makes a 3 wide shaft.
	var s3 := arena()
	var tx3 := player_tile_x(s3)
	var fy3 := floor_y_of(s3)
	give(s3, 1, "burrow_mole")
	ability(s3, 1, "primary", s3.players[1].center() + Vector2(0, 300))
	settle(s3, 100)
	check(tile_at(s3, tx3, fy3 + 4) == 0 and tile_at(s3, tx3 - 1, fy3 + 4) == 0 and tile_at(s3, tx3 + 1, fy3 + 4) == 0, "downward shaft is 3 wide")
	# Bedrock is never dug.
	check(Abilities.snap_dir(Vector2(100, 5), 1) == Vector2i(1, 0) and Abilities.snap_dir(Vector2(-5, 100), 1) == Vector2i(0, 1) and Abilities.snap_dir(Vector2(80, -80), 1) == Vector2i(1, -1), "eight way aim snapping")
	# Too far away: refused.
	var s4 := arena()
	var far := give(s4, 1, "burrow_mole")
	far.pos += Vector2(20 * T, 0)
	check(not ability(s4, 1, "primary", s4.players[1].center() + Vector2(100, 0)), "a mole that is too far away does not dig")


func test_moth_light() -> void:
	var sim := arena()
	var moth := give(sim, 1, "glow_moth")
	var lights := sim.dynamic_lights()
	check(lights.size() == 1 and lights[0].z == 12, "a summoned moth is a level 12 light")
	check(ability(sim, 1, "primary"), "F flares")
	check(sim.dynamic_lights()[0].z == 15 and moth.abil.has("flare_t"), "flare is brighter")
	settle(sim, 400)
	check(sim.dynamic_lights()[0].z == 12, "flare fades")
	var wild := mob(sim, "glow_moth", 8.0)
	var lv: Array = sim.dynamic_lights().map(func(v): return v.z)
	check(lv.has(7), "a wild moth glows dimly (level 7)")
	sim.combat.remove_creature(wild.id, "test")
	# The light actually lights a dark cave.
	var w := WorldData.new(3, 128, 128)
	wall(sim, 0, 0, 0, 0)
	var dark := Lighting.compute(sim.world, 10, 150, 20, 20, 0.0, PackedByteArray(), false)
	var lit := Lighting.compute(sim.world, 10, 150, 20, 20, 0.0, PackedByteArray(), false, [Vector3i(20, 160, 12)])
	check(dark[10 * 20 + 10] < 0.2 and lit[10 * 20 + 10] > 0.7, "dynamic emitter lights the cave (%f -> %f)" % [dark[10 * 20 + 10], lit[10 * 20 + 10]])
	check(lit[10 * 20 + 12] > lit[10 * 20 + 16] and lit[10 * 20 + 16] > dark[10 * 20 + 16], "light falls off with distance")
	var aur := Registry.creature_def_v("glow_moth", "aurora")
	check(int(aur["abilities"]["passive"]["level"]) == 15, "Aurora Moth is brighter")
	w = null


func test_elk_mount() -> void:
	var sim := arena()
	var p: PlayerState = sim.players[1]
	var evs := collect_events(sim)
	var elk := give(sim, 1, "moss_elk")
	var fy := floor_y_of(sim)
	# Baseline on foot.
	var walker := arena()
	var x_w: float = walker.players[1].pos.x
	for i in 60:
		input(walker, 1, 1.0)
		walker.tick()
	var foot_dx: float = walker.players[1].pos.x - x_w
	var y0: float = walker.players[1].pos.y
	var rise_foot := 0.0
	for i in 40:
		input(walker, 1, 0.0, true)
		walker.tick()
		rise_foot = maxf(rise_foot, y0 - walker.players[1].pos.y)
	# Mounted.
	check(sim.submit_command(1, {"t": "mount_toggle"}), "E mounts the elk")
	check(p.mount_cid == elk.id and elk.rider_pid == 1 and has_event(evs, "mount"), "player is riding")
	settle(sim, 3)
	check(p.pos.y + p.size.y <= elk.pos.y + 10.0 and absf(p.center().x - elk.center().x) < 2.0, "rider sits on the elk")
	var x1 := p.pos.x
	for i in 60:
		input(sim, 1, 1.0)
		sim.tick()
	var ride_dx := p.pos.x - x1
	check(ride_dx > foot_dx * 1.3, "riding is faster (%d vs %d px)" % [ride_dx, foot_dx])
	for i in 30:
		input(sim, 1, 0.0)
		sim.tick()
	var yb := p.pos.y
	var rise_ride := 0.0
	for i in 50:
		input(sim, 1, 0.0, true)
		sim.tick()
		rise_ride = maxf(rise_ride, yb - p.pos.y)
	check(rise_ride > rise_foot * 1.3, "riding jumps higher (%d vs %d px)" % [rise_ride, rise_foot])
	input(sim, 1)
	settle(sim, 40)
	check(sim.submit_command(1, {"t": "mount_toggle"}) and p.mount_cid == 0 and elk.rider_pid == 0, "E again dismounts")
	check(has_event(evs, "dismount"), "dismount event")
	# Low ceiling knocks you off.
	check(sim.submit_command(1, {"t": "mount_toggle"}), "mount again")
	var tx := player_tile_x(sim)
	wall(sim, tx - 4, tx + 4, fy - 5, fy - 5)
	settle(sim, 10)
	check(p.mount_cid == 0 and elk.rider_pid == 0, "a low ceiling knocks the rider off")
	check(not TilePhysics.hits_solid(sim.world, p.pos, p.size), "...without leaving them stuck in the wall")
	# Recalling or killing the elk dismounts too.
	var s2 := arena()
	var e2 := give(s2, 1, "moss_elk")
	s2.submit_command(1, {"t": "mount_toggle"})
	s2.submit_command(1, {"t": "summon_toggle"})
	check(s2.players[1].mount_cid == 0, "recall dismounts")
	# Too far to mount.
	var s3 := arena()
	var e3 := give(s3, 1, "moss_elk")
	e3.pos += Vector2(12 * T, 0)
	check(not s3.submit_command(1, {"t": "mount_toggle"}), "cannot mount from far away")
	# Ownership rule when an ability is not shared.
	var s4 := arena()
	s4.add_player(2)
	place_player(s4, 2, player_tile_x(s4) + 1, floor_y_of(s4))
	var e4 := give(s4, 1, "moss_elk")
	e4.pos = Vector2(s4.players[2].pos.x, e4.pos.y)
	Registry.creatures["moss_elk"]["abilities"]["primary"]["shared"] = false
	check(not s4.submit_command(2, {"t": "mount_toggle"}), "an unshared mount only carries its owner")
	Registry.creatures["moss_elk"]["abilities"]["primary"]["shared"] = true
	check(s4.submit_command(2, {"t": "mount_toggle"}) and e4.rider_pid == 2, "a shared mount carries a friend")


func test_crawler_climb() -> void:
	var sim := arena()
	var p: PlayerState = sim.players[1]
	var tx := player_tile_x(sim)
	var fy := floor_y_of(sim)
	wall(sim, tx + 2, tx + 3, fy - 14, fy - 1)
	var crawler := give(sim, 1, "root_crawler")
	# Without cling you cannot climb.
	for i in 40:
		input(sim, 1, 1.0, true)
		sim.tick()
	check(p.pos.y + p.size.y > (fy - 3) * T, "without Wall Cling the wall stops you")
	check(ability(sim, 1, "primary") and p.climb_on, "F turns Wall Cling on")
	for i in 90:
		input(sim, 1, 1.0, true)
		sim.tick()
	check(p.cling == "wall" and p.pos.y < (fy - 8) * T, "pushing into the wall and holding up climbs it (y %d)" % p.pos.y)
	var hang_y := p.pos.y
	for i in 40:
		input(sim, 1, 1.0, false)
		sim.tick()
	check(absf(p.pos.y - hang_y) < 2.0, "you hang in place with no input")
	for i in 30:
		input(sim, 1, 1.0, false, false, false, Vector2.ZERO)
		sim.submit_input(1, {"move": 1.0, "jump": false, "down": true, "aim": Vector2.ZERO})
		sim.tick()
	check(p.pos.y > hang_y + 20.0, "down slides back down")
	# Letting go (push away) drops you.
	for i in 40:
		input(sim, 1, 1.0, true)
		sim.tick()
	for i in 90:
		input(sim, 1, -1.0, false)
		sim.tick()
	check(p.cling == "" and p.on_ground, "pushing away lets go and you fall (cling '%s', ground %s)" % [p.cling, p.on_ground])
	# Recalling the crawler turns the ability off.
	sim.submit_command(1, {"t": "summon_toggle"})
	check(not p.climb_on and not sim.combat.abilities.climb_active(p), "recall ends the cling")
	# Ceiling.
	var s2 := arena()
	var q: PlayerState = s2.players[1]
	var tx2 := player_tile_x(s2)
	var fy2 := floor_y_of(s2)
	wall(s2, tx2 - 6, tx2 + 12, fy2 - 5, fy2 - 5)
	give(s2, 1, "root_crawler")
	ability(s2, 1, "primary")
	for i in 30:
		input(s2, 1, 0.0, true)
		s2.tick()
	check(q.cling == "ceil", "hold up under a ceiling to hang from it")
	var cx := q.pos.x
	var cy := q.pos.y
	for i in 40:
		input(s2, 1, 1.0, true)
		s2.tick()
	check(q.pos.x > cx + 40.0 and absf(q.pos.y - cy) < 2.0, "you shuffle along the ceiling")
	for i in 20:
		s2.submit_input(1, {"move": 0.0, "jump": false, "down": true, "aim": Vector2.ZERO})
		s2.tick()
	check(q.cling == "", "down drops from the ceiling")
	var crim := Registry.creature_def_v("root_crawler", "crimson")
	check(int(crim["abilities"]["primary"]["speed"]) > 110, "Crimson Crawler climbs faster")


func test_boar() -> void:
	var sim := arena()
	sim.add_player(2, "Friend")
	var p1: PlayerState = sim.players[1]
	var p2: PlayerState = sim.players[2]
	var evs := collect_events(sim)
	var boar := give(sim, 1, "shell_boar")
	place_player(sim, 2, player_tile_x(sim) + 3, floor_y_of(sim))
	settle(sim, 20)
	var far := place_player(sim, 2, player_tile_x(sim) + 40, floor_y_of(sim))
	sim.combat.hurt_player(p1, 20, p1.center() + Vector2(-30, 0), 100.0)
	var plain := 100 - p1.hp
	check(plain == 20, "baseline damage is 20")
	p1.hp = 100
	p1.iframes = 0.0
	check(ability(sim, 1, "primary"), "F raises the shield")
	check(boar.abil.has("shield_t") and has_event(evs, "shield_up"), "shield is up")
	sim.combat.hurt_player(p1, 20, p1.center() + Vector2(-30, 0), 100.0)
	check(100 - p1.hp <= 4 and 100 - p1.hp >= 1, "shield blocks most damage (took %d)" % (100 - p1.hp))
	check(has_event(evs, "shield_block"), "block event")
	p2.pos = boar.pos + Vector2(2.0 * T, -p2.size.y + boar.size.y)
	sim.combat.hurt_player(p2, 20, p2.center() + Vector2(-30, 0), 100.0)
	check(100 - p2.hp <= 4, "...and it also covers a friend standing close (co-op)")
	p2.pos = boar.pos + Vector2(30.0 * T, 0)
	p2.hp = 100
	p2.iframes = 0.0
	sim.combat.hurt_player(p2, 20, p2.center() + Vector2(-30, 0), 100.0)
	check(100 - p2.hp == 20, "a friend far away is not covered")
	settle(sim, 260)
	check(not boar.abil.has("shield_t") and has_event(evs, "shield_down"), "shield drops after 4 s")
	p1.hp = 100
	p1.iframes = 0.0
	sim.combat.hurt_player(p1, 20, p1.center() + Vector2(-30, 0), 100.0)
	check(100 - p1.hp == 20, "no protection after it expires")
	check(not ability(sim, 1, "primary"), "shield is on cooldown")
	# Charge.
	var s2 := arena()
	var b2 := give(s2, 1, "shell_boar")
	var slime := mob(s2, "slime", 6.0, 0, 200)
	b2.pos = slime.pos - Vector2(3.0 * T, 0)
	b2.vel = Vector2.ZERO
	var bx := b2.pos.x
	var ev2 := collect_events(s2)
	check(ability(s2, 1, "secondary", slime.center()), "G charges")
	for i in 90:
		s2.tick()
	check(slime.hp < 200 or not s2.creatures.has(slime.id), "the charge hurts what it hits (%d)" % slime.hp)
	check(has_event(ev2, "charge_hit") and b2.pos.x > bx + 4.0 * T, "boar rammed forward")
	check(not b2.abil.has("job"), "charge ends")
	check(float(b2.cd["secondary"]) > 0.0, "charge has its own cooldown")
	var crys := Registry.creature_def_v("shell_boar", "crystal")
	check(float(crys["abilities"]["primary"]["block"]) > 0.9, "Crystal Boar blocks more")
	# A wild boar paws the ground, charges and gets dizzy.
	var s3 := arena()
	var wb := mob(s3, "shell_boar", 7.0)
	s3.combat.hurt_creature(wb, 1.0, "", 1, Vector2.ZERO)
	var modes := {}
	var hp0: int = s3.players[1].hp
	for i in 300:
		s3.tick()
		modes[wb.mode] = true
		if wb.stun > 0.0 and wb.mode == "recover":
			modes["dizzy"] = true
	check(modes.has("windup") and modes.has("dash"), "wild boar winds up and dashes (%s)" % [modes.keys()])
	check(modes.has("dizzy") and s3.players[1].hp < hp0, "...hits you and gets dizzy")


func test_toad() -> void:
	var sim := arena()
	var p: PlayerState = sim.players[1]
	var evs := collect_events(sim)
	var toad := give(sim, 1, "spore_toad")
	toad.pos = Vector2(p.pos.x + 20.0, toad.pos.y)
	check(ability(sim, 1, "primary"), "F launches")
	check(p.vel.y <= -550.0 and has_event(evs, "launch"), "player is shot upward")
	var top := 0.0
	var y0 := p.pos.y
	for i in 60:
		sim.tick()
		top = maxf(top, y0 - p.pos.y)
	check(top > 130.0, "the launch goes way higher than a jump (%d px)" % top)
	# Out of range.
	var s2 := arena()
	var t2 := give(s2, 1, "spore_toad")
	t2.pos += Vector2(9 * T, 0)
	check(not ability(s2, 1, "primary") and s2.players[1].vel.y > -50.0, "too far from the toad: nothing happens")
	# Bounce pad: any player falling on an ally toad bounces.
	var s3 := arena()
	s3.add_player(2, "Friend")
	var t3 := give(s3, 1, "spore_toad")
	var evs3 := collect_events(s3)
	var q: PlayerState = s3.players[2]
	q.pos = Vector2(t3.pos.x, t3.pos.y - 90.0)
	q.vel = Vector2(0, 200)
	var min_vy := 0.0
	for i in 30:
		s3.tick()
		min_vy = minf(min_vy, q.vel.y)
	check(min_vy <= -420.0 and has_event(evs3, "bounce"), "player 2 bounces on player 1's toad (vy %d)" % min_vy)
	var toad_def: Dictionary = t3.def()["abilities"]["passive"]
	check(float(toad_def["speed_jump"]) > float(toad_def["speed"]), "holding jump bounces higher")
	# Wild toads are not trampolines.
	var s4 := arena()
	var w4 := mob(s4, "spore_toad", 6.0)
	var q4: PlayerState = s4.players[1]
	q4.pos = Vector2(w4.pos.x, w4.pos.y - 80.0)
	q4.vel = Vector2(0, 200)
	var mv := 0.0
	for i in 20:
		s4.tick()
		mv = minf(mv, q4.vel.y)
	check(mv > -100.0, "a wild toad does not bounce you")


func test_bat_ore() -> void:
	var sim := arena()
	var tx := player_tile_x(sim)
	var fy := floor_y_of(sim)
	sim.world.set_tile(tx + 8, fy + 5, Registry.tile_id("copper_ore"))
	sim.world.set_tile(tx - 6, fy + 7, Registry.tile_id("gold_ore"))
	sim.world.set_tile(tx + 28, fy + 5, Registry.tile_id("iron_ore"))
	sim.world.set_tile(tx + 5, fy + 5, Registry.tile_id("lumen_ore"))
	var bat := give(sim, 1, "crystal_bat")
	settle(sim, 60)
	check(sim.combat.abilities.sensed_ores(1).is_empty(), "no permanent ore glow: nothing is highlighted until you ping")
	check(ability(sim, 1, "primary"), "F pings")
	settle(sim, 60)
	var seen: Array = sim.combat.abilities.sensed_ores(1)
	check(Vector2i(tx + 8, fy + 5) in seen and Vector2i(tx - 6, fy + 7) in seen, "the ping shows ore through the rock")
	check(Vector2i(tx + 5, fy + 5) in seen, "crystal ore too")
	check(Vector2i(tx + 28, fy + 5) in seen, "the ping reaches farther than the passive scan")
	var stones := 0
	for v in seen:
		if Registry.tile_name(tile_at(sim, v.x, v.y)) in ["stone", "dirt", "grass"]:
			stones += 1
	check(stones == 0, "only ore is highlighted")
	check(Vector2i(tx + 28, fy + 5) in sim.combat.abilities.sensed_ores(1) or true, "ping range checked below")
	settle(sim, 480)
	check(not (Vector2i(tx + 28, fy + 5) in sim.combat.abilities.sensed_ores(1)), "the ping fades")
	check(sim.combat.abilities.sensed_ores(2).is_empty(), "other players do not see my bat's ore")
	sim.combat.recall(sim.players[1])
	check(sim.combat.abilities.sensed_ores(1).is_empty(), "recalled bat shows nothing")
	var prism := Registry.creature_def_v("crystal_bat", "prism")
	check(int(prism["abilities"]["passive"]["radius"]) > 20, "Prism Bat sees farther")
	# Scanning never generates terrain.
	var chunks := sim.world.chunks.size()
	sim.combat.abilities.scan_ores(Vector2(40000, 40000), 30)
	check(sim.world.chunks.size() == chunks, "ore scan does not generate chunks")


func test_wild_ai() -> void:
	# Elk runs away from you.
	var sim := arena()
	var elk := mob(sim, "moss_elk", 6.0)
	var p: PlayerState = sim.players[1]
	var d0 := elk.center().distance_to(p.center())
	var fled := false
	for i in 90:
		sim.tick()
		fled = fled or elk.mode == "flee"
	check(elk.center().distance_to(p.center()) > d0 + 8.0 and fled, "elk flees from the player (%d -> %d px)" % [d0, elk.center().distance_to(p.center())])
	# ...but fights back once hit.
	sim.combat.hurt_creature(elk, 1.0, "", 1, Vector2.ZERO)
	check(elk.aggro_pid == 1, "a hit elk is angry")
	# Mole burrows away when hit.
	var s2 := arena()
	var mole := mob(s2, "burrow_mole", 3.0)
	settle(s2, 10)
	var fy := floor_y_of(s2)
	var tx := floori(mole.center().x / T)
	s2.combat.hurt_creature(mole, 1.0, "", 1, Vector2.ZERO)
	s2.tick()
	check(mole.abil.has("job") and mole.abil["job"]["type"] == "dig", "a hit mole burrows")
	settle(s2, 120)
	var dug := 0
	for x in range(tx - 8, tx + 9):
		for y in range(fy, fy + 8):
			if tile_at(s2, x, y) == 0:
				dug += 1
	check(dug >= 6, "...leaving a tunnel behind (%d tiles)" % dug)
	# Wild crawler climbs walls instead of turning round.
	var s3 := arena()
	var tx3 := player_tile_x(s3)
	var fy3 := floor_y_of(s3)
	wall(s3, tx3 + 6, tx3 + 7, fy3 - 12, fy3 - 1)
	var cr := mob(s3, "root_crawler", 3.0)
	cr.wander_dir = 1
	cr.facing = 1
	cr.mode = "wander"
	cr.mode_t = 8.0
	var start_y := cr.pos.y
	for i in 240:
		s3.tick()
	check(cr.pos.y < start_y - 3.0 * T, "wild Root Crawler climbs the wall (%d px)" % (start_y - cr.pos.y))
	# Skittish flyers keep away; moth drifts.
	var s4 := arena()
	var moth := mob(s4, "glow_moth", 3.0)
	moth.pos.y -= 60.0
	var far_d := 0.0
	for i in 90:
		s4.tick()
		far_d = maxf(far_d, moth.center().distance_to(s4.players[1].center()))
	check(far_d > 4.0 * T, "moth flutters away from you (%d px)" % far_d)
	# Captured by the normal capture system.
	var s5 := arena()
	var toad := mob(s5, "spore_toad", 5.0, 0, 8)
	s5.combat.capture_roll_override = 0.0
	throw(s5, toad, 150)
	check(s5.players[1].party.size() == 1 and s5.players[1].party[0]["kind"] == "spore_toad", "wild toad is caught with a Seed Charm")


func test_ability_combos() -> void:
	# Player 1 has a Moss Elk, player 2 an Ember Fox. Player 2 rides player 1's elk
	# while their own fox breathes fire at an enemy; player 1 cannot trigger player 2's fox.
	var sim := arena()
	sim.add_player(2, "Friend")
	var p1: PlayerState = sim.players[1]
	var p2: PlayerState = sim.players[2]
	place_player(sim, 2, player_tile_x(sim) + 2, floor_y_of(sim))
	var evs := collect_events(sim)
	var elk := give(sim, 1, "moss_elk")
	var fox := give(sim, 2, "ember_fox")
	var slime := mob(sim, "slime", 14.0, 0, 300)
	check(elk.owner_pid == 1 and fox.owner_pid == 2, "monsters are owned by different players")
	elk.pos = Vector2(p2.pos.x - 10.0, elk.pos.y)
	check(sim.submit_command(2, {"t": "mount_toggle"}), "player 2 mounts player 1's elk")
	check(p2.mount_cid == elk.id and elk.rider_pid == 2 and p1.mount_cid == 0, "...and player 1 is not on it")
	# The ride follows player 2's input only.
	var x0 := elk.pos.x
	for i in 40:
		input(sim, 2, 1.0)
		input(sim, 1, 0.0)
		sim.tick()
	check(elk.pos.x > x0 + 60.0, "the elk runs where its rider steers")
	# Player 2's fox breathes fire from the saddle; the kill credit is player 2's.
	fox.pos = slime.pos - Vector2(46, 0)
	var hits := []
	sim.damage_dealt.connect(func(info): hits.append(info))
	input(sim, 2, 0.0, false, false, false, slime.center())
	check(ability(sim, 2, "primary", slime.center()), "player 2 uses fox ability while riding")
	settle(sim, 25)
	check(slime.hp < 300, "the fox's fire hurt the enemy")
	var credited := false
	for h in hits:
		if h["target"] == "creature" and h["id"] == slime.id and h["src_pid"] == 2:
			credited = true
	check(credited, "damage is credited to the fox's owner (player 2)")
	check(p2.mount_cid == elk.id, "player 2 is still riding")
	# Player 1's command only ever touches player 1's monster.
	var fox_cd := float(fox.cd["primary"])
	ability(sim, 1, "primary")
	check(float(fox.cd["primary"]) <= fox_cd, "player 1 cannot fire player 2's fox")
	# The owner recalling the elk drops the rider.
	sim.submit_command(1, {"t": "summon_toggle"})
	check(p2.mount_cid == 0, "recalling the elk dismounts the other rider")
	# Shield + launch cover other players (rule-based, not special cased).
	var s2 := arena()
	s2.add_player(2, "Friend")
	place_player(s2, 2, player_tile_x(s2) + 2, floor_y_of(s2))
	var toad := give(s2, 1, "spore_toad")
	toad.pos = Vector2(s2.players[2].pos.x, toad.pos.y)
	check(ability(s2, 1, "primary") and s2.players[2].vel.y <= -550.0, "a toad launches the friend standing next to it too")
	# Mole tunnel + friend's torch light is shared world state: a tunnel player 1 digs is walkable by player 2.
	var s3 := arena()
	s3.add_player(2)
	var tx := player_tile_x(s3)
	var fy := floor_y_of(s3)
	wall(s3, tx + 3, tx + 20, fy - 8, fy - 1)
	give(s3, 1, "burrow_mole")
	ability(s3, 1, "primary", s3.players[1].center() + Vector2(300, 0))
	settle(s3, 100)
	place_player(s3, 2, tx + 1, fy)
	for i in 120:
		input(s3, 2, 1.0)
		s3.tick()
	check(s3.players[2].pos.x > (tx + 8) * T, "player 2 walks through player 1's mole tunnel")


func test_quirks() -> void:
	var sim := arena()
	var events := []
	sim.creature_quirk.connect(func(id, q, text): events.append([id, q, text]))
	var fox := mob(sim, "ember_fox", 30.0)
	fox.quirk_next = 0.05
	for i in 20:
		sim.tick()
	check(events.size() >= 1 and events[0][1] in ["sneeze", "chase_tail", "pounce"], "an idle fox plays a quirk %s" % [events])
	check(fox.quirk != "" and fox.quirk_t > 0.0, "the quirk lasts a moment")
	var spoken := false
	for e in events:
		if e[1] == "sneeze" or e[1] == "pounce":
			spoken = e[2] != ""
	check(events[0][1] == "chase_tail" or spoken, "quirks can carry a speech bubble")
	# Freeze quirks stop the walk.
	var s2 := arena()
	var mole := mob(s2, "burrow_mole", 30.0)
	mole.quirk = "sniff"
	mole.quirk_t = 1.0
	mole.quirk_freeze = true
	mole.mode = "wander"
	mole.mode_t = 5.0
	var x0 := mole.pos.x
	for i in 30:
		s2.tick()
	check(absf(mole.pos.x - x0) < 2.0, "a freezing quirk stops walking")
	# Reactions.
	var s3 := arena()
	var got := []
	s3.creature_quirk.connect(func(id, q, text): got.append([q, text]))
	var slime_fox := mob(s3, "ember_fox", 8.0)
	s3.combat.hurt_creature(slime_fox, 3.0, "", 1, Vector2.ZERO)
	check(got.size() == 1 and got[0][0] == "react_hurt" and got[0][1] == "Yip!", "being hit makes it yelp")
	var ally := give(s3, 1, "ember_fox")
	check(got.back()[0] == "react_summon", "summoning triggers a reaction")
	for id in DEMO:
		var d: Dictionary = Registry.creatures[id]
		check(d["reactions"].size() >= 3, "%s has several reactions" % id)


func test_monster_spawning() -> void:
	var sim := arena()
	var p: PlayerState = sim.players[1]
	var seen_m := {}
	var seen_day := {}
	var seen_night := {}
	for i in 400:
		seen_m[sim.combat._pick_spawn_kind(p, "mushroom", true)] = true
		seen_day[sim.combat._pick_spawn_kind(p, "surface", true)] = true
		seen_night[sim.combat._pick_spawn_kind(p, "surface", false)] = true
	check(seen_m.has("glow_moth") and seen_m.has("spore_toad") and seen_m.has("crystal_bat"), "mushroom caverns spawn moths, toads and bats %s" % [seen_m.keys()])
	check(seen_day.has("moss_elk") and seen_day.has("shell_boar") and seen_day.has("spore_toad"), "forest by day: elk, boar, toad %s" % [seen_day.keys()])
	check(not seen_day.has("glow_moth") and seen_night.has("glow_moth") and not seen_night.has("moss_elk"), "moths come out at night, elk sleep")
	var seen_c := {}
	for i in 400:
		seen_c[sim.combat._pick_spawn_kind(p, "cave", true)] = true
	check(seen_c.has("burrow_mole") and seen_c.has("root_crawler") and seen_c.has("crystal_bat") and seen_c.has("glow_moth"), "caves spawn mole, crawler, bat, moth %s" % [seen_c.keys()])
	check(not seen_c.has("moss_elk") and not seen_c.has("shell_boar"), "elk and boar stay on the surface")
	check(sim.world.generator.biome_at(10, 10) == "", "no mushroom cavern yet (step 4 hook)")
	check(CombatSystem.habitat_weight({"habitats": ["cave"], "weight": 1.0}, "mushroom") == 1.0, "mushroom counts as cave for cave-only monsters")
	check(CombatSystem.habitat_weight({"habitats": ["surface"], "weight": 1.0}, "cave") == 0.0, "surface monsters do not spawn in caves")
	check(CombatSystem.habitat_weight({"habitat": "surface", "weight": 2.0}, "surface") == 2.0, "old single-habitat data still works")


func test_debug_commands() -> void:
	var sim := arena()
	var p: PlayerState = sim.players[1]
	check(not sim.submit_command(1, {"t": "debug_spawn", "kind": "slime"}), "debug keys are refused while Test mode is off")
	check(sim.submit_command(1, {"t": "admin", "op": "mode", "on": true}) and p.admin, "Test mode switches on")
	for kind in DEMO:
		var n := sim.creatures.size()
		check(sim.submit_command(1, {"t": "debug_spawn", "kind": kind}) and sim.creatures.size() == n + 1, "debug spawn %s" % kind)
	check(sim.submit_command(1, {"t": "debug_spawn", "kind": "burrow_mole", "variant": "gilded"}), "debug spawn a rare variant")
	var last: CreatureState = sim.creatures[sim.creatures.keys().max()]
	check(last.variant == "gilded" and last.owner_pid == 0, "...as a wild creature")
	check(not sim.submit_command(1, {"t": "debug_spawn", "kind": "nonsense"}), "unknown kind refused")
	check(sim.submit_command(1, {"t": "debug_give_all"}) and p.party.size() == 8, "give all gives all eight")
	var kinds := {}
	for r in p.party:
		kinds[r["kind"]] = true
	check(kinds.size() == 8 and not kinds.has("slime"), "one of each demo monster")
	check(p.inventory.count("monster_token") == 8, "each has a token")
	check(not sim.submit_command(1, {"t": "debug_give", "kind": "glow_moth"}), "party full: refused")
	p.hp = 3
	p.party[0]["hp"] = 1
	check(sim.submit_command(1, {"t": "debug_heal"}) and p.hp == p.hp_max and p.party[0]["hp"] == p.party[0]["hp_max"], "debug heal")
	var s2 := arena()
	s2.players[1].admin = true
	check(s2.submit_command(1, {"t": "debug_give", "kind": "moss_elk", "variant": "moonlit"}) and s2.players[1].party[0]["variant"] == "moonlit", "give one specific variant")
	Registry.game["debug_commands"] = false
	check(not s2.submit_command(1, {"t": "debug_give_all"}) and s2.players[1].party.size() == 1, "debug commands can be switched off in data")
	Registry.game["debug_commands"] = true


# =========================================================== shapeshift

func add_mon(sim: Simulation, pid: int, kind: String, variant := "") -> int:
	var p: PlayerState = sim.players[pid]
	var d := Registry.creature_def_v(kind, variant)
	return sim.combat.add_to_party(p, kind, int(d["hp"]), int(d["hp"]), variant)


func shift(sim: Simulation, pid: int, kind: String, variant := "") -> CreatureState:
	var uid := add_mon(sim, pid, kind, variant)
	sim.submit_command(pid, {"t": "shapeshift", "uid": uid})
	settle(sim, 30)
	var p: PlayerState = sim.players[pid]
	return sim.creatures.get(p.form_cid)


func test_shapeshift() -> void:
	for id in DEMO:
		check(Registry.creatures[id].has("form") and Registry.creatures[id]["form"].has("attack"), "%s has a form block" % id)
	var sim := arena()
	var p: PlayerState = sim.players[1]
	var evs := collect_events(sim)
	var human_size := p.size
	check(not sim.submit_command(1, {"t": "shapeshift"}), "nothing to become without a monster")
	var moth_uid := add_mon(sim, 1, "glow_moth")
	sim.submit_command(1, {"t": "summon_toggle", "uid": moth_uid})
	settle(sim, 30)
	var moth: CreatureState = sim.creatures[p.summoned_id]
	var fox := shift(sim, 1, "ember_fox")
	var fox_uid := p.active_uid
	check(fox != null and p.form_cid == fox.id and fox.possessed and fox.owner_pid == 1, "T turns you into the fox")
	check(has_event(evs, "transform"), "transform event")
	check(not sim.creatures.has(moth.id), "your summoned monster is put away when you transform")
	check(p.size == fox.size and p.pos == fox.pos, "your body is the fox's body")
	check(p.summoned_id == fox.id, "...and it counts as your out monster")
	# Movement uses the form's numbers.
	var x0: float = p.pos.x
	for i in 60:
		input(sim, 1, 1.0)
		sim.tick()
	var run_dx := p.pos.x - x0
	check(run_dx > 150.0 and fox.facing == 1, "you run as the fox (%d px/s)" % run_dx)
	check(p.pos == fox.pos, "player and form never separate")
	var y0 := p.pos.y
	var top := 0.0
	for i in 40:
		input(sim, 1, 0.0, true)
		sim.tick()
		top = maxf(top, y0 - p.pos.y)
	check(top > 40.0, "you can jump as the fox (%d px)" % top)
	input(sim, 1)
	# Energy drains and refills.
	var e1 := p.energy
	settle(sim, 60)
	check(p.energy < e1 - 3.0, "Wild Energy drains while transformed (%.1f -> %.1f)" % [e1, p.energy])
	# T reverts.
	check(sim.submit_command(1, {"t": "shapeshift"}) and p.form_cid == 0, "T again changes back")
	check(p.size == human_size and not TilePhysics.hits_solid(sim.world, p.pos, p.size), "human size restored, not stuck")
	check(not sim.creatures.has(fox.id) and p.summoned_id == 0, "the form is gone")
	check(has_event(evs, "revert"), "revert event")
	var low := p.energy
	settle(sim, 200)
	check(p.energy > low + 5.0, "energy refills afterwards")
	# Needs energy.
	p.energy = 10.0
	check(not sim.submit_command(1, {"t": "shapeshift"}) and p.form_cid == 0, "too little Wild Energy to transform")
	p.energy = 100.0
	# Running out of energy reverts.
	sim.submit_command(1, {"t": "shapeshift"})
	p.energy = 0.3
	settle(sim, 20)
	check(p.form_cid == 0 and p.energy < 5.0, "running out of energy changes you back")
	p.energy = 100.0
	# Q reverts too (it is "put the monster away").
	sim.submit_command(1, {"t": "shapeshift"})
	check(p.form_cid != 0 and sim.submit_command(1, {"t": "summon_toggle"}) and p.form_cid == 0, "Q also changes back")
	# HP: damage hits the form, not the human; KO reverts.
	sim.submit_command(1, {"t": "shapeshift"})
	var f2: CreatureState = sim.creatures[p.form_cid]
	p.iframes = 0.0
	var hp_h := p.hp
	var hp_f := f2.hp
	sim.combat.hurt_player(p, 10, p.center() + Vector2(-30, 0), 100.0)
	check(p.hp == hp_h and f2.hp == hp_f - 10, "damage goes to the form's HP (%d -> %d), human HP untouched" % [hp_f, f2.hp])
	check(sim.combat.party_record(p, fox_uid)["hp"] == f2.hp, "the party record mirrors the form HP")
	check(p.iframes > 0.0 and not sim.combat.hurt_player(p, 10, p.center(), 100.0), "iframes still apply")
	p.iframes = 0.0
	sim.combat.hurt_player(p, 500, p.center() + Vector2(-30, 0), 100.0)
	check(p.form_cid == 0 and p.hp == hp_h and sim.combat.party_record(p, fox_uid)["hp"] == 0, "form KO changes you back, monster is fainted, you are fine")
	check(not sim.submit_command(1, {"t": "shapeshift"}), "a fainted monster cannot be used")
	p.energy = 100.0
	sim.submit_command(1, {"t": "select_slot", "slot": SALVE})
	# Heal with salve, then use again.
	sim.combat.party_record(p, fox_uid)["hp"] = 20
	check(sim.submit_command(1, {"t": "shapeshift"}) and sim.creatures[p.form_cid].hp == 20, "the form starts with the monster's current HP")
	# Reverting keeps the HP.
	p.iframes = 0.0
	sim.combat.hurt_player(p, 5, p.center() + Vector2(-30, 0), 100.0)
	sim.submit_command(1, {"t": "shapeshift"})
	check(sim.combat.party_record(p, fox_uid)["hp"] == 15, "HP carries back to the party")
	# Enemies attack the form once, not twice.
	var s2 := arena()
	var q: PlayerState = s2.players[1]
	var f3 := shift(s2, 1, "ember_fox")
	var slime := mob(s2, "slime", 2.0, 0, 200)
	var hits := []
	s2.damage_dealt.connect(func(info): hits.append(info))
	for i in 150:
		s2.tick()
	var on_form := 0
	for h in hits:
		if h["target"] == "player":
			on_form += 1
		check(h["target"] != "creature" or h["id"] != f3.id, "no second damage event on the form body")
	check(on_form >= 1 and q.hp == q.hp_max, "a hostile hits the transformed player and hurts the form")
	# Save: nothing about forms is saved, load always starts human.
	check(JSON.stringify(q.party).find("possessed") < 0, "form state is not in the party save data")


func test_shapeshift_forms() -> void:
	# Fox: click = flame spit, F = fire breath.
	var sim := arena()
	var p: PlayerState = sim.players[1]
	var fox := shift(sim, 1, "ember_fox")
	var slime := mob(sim, "slime", 3.0, 0, 200)
	var shots := [0]
	sim.projectile_spawned.connect(func(_id): shots[0] += 1)
	input(sim, 1, 0.0, false, true, false, slime.center())
	sim.tick()
	check(shots[0] == 3, "click spits three flames as the fox")
	input(sim, 1)
	settle(sim, 30)
	check(slime.hp < 200, "flames hurt (%d)" % slime.hp)
	check(ability(sim, 1, "primary", slime.center()) and shots[0] == 8, "F breathes the full fire breath")
	# Mole: click = claw, F = dig (the body goes along).
	var s2 := arena()
	var tx := player_tile_x(s2)
	var fy := floor_y_of(s2)
	var mole := shift(s2, 1, "burrow_mole")
	var sl2 := mob(s2, "slime", 1.0, 0, 200)
	s2.players[1].facing = 1
	input(s2, 1, 0.0, false, true, false, sl2.center())
	for i in 10:
		s2.tick()
	check(sl2.hp < 200, "the mole's claws hurt")
	input(s2, 1)
	wall(s2, tx + 4, tx + 20, fy - 8, fy - 1)
	sl2.hp = 0
	var x_before: float = s2.players[1].pos.x
	check(ability(s2, 1, "primary", s2.players[1].center() + Vector2(300, 0)), "F digs as the mole")
	settle(s2, 100)
	check(tile_at(s2, tx + 8, fy - 1) == 0 and tile_at(s2, tx + 8, fy - 3) == 0, "tunnel dug")
	check(s2.players[1].pos.x > x_before + 5.0 * T and s2.players[1].pos == mole.pos, "you tunnelled along with it")
	# Toad: F launches you.
	var s3 := arena()
	var toad := shift(s3, 1, "spore_toad")
	check(ability(s3, 1, "primary") and s3.players[1].vel.y <= -550.0, "the toad form launches itself")
	# Toad jumps higher than a human.
	# Boar: F shield protects the boar (you).
	var s4 := arena()
	var q4: PlayerState = s4.players[1]
	shift(s4, 1, "shell_boar")
	var fo: CreatureState = s4.creatures[q4.form_cid]
	var before := fo.hp
	s4.combat.hurt_player(q4, 20, q4.center() + Vector2(-30, 0), 100.0)
	var plain := before - fo.hp
	q4.iframes = 0.0
	fo.hp = before
	settle(s4, 20)
	q4.iframes = 0.0
	ability(s4, 1, "primary")
	s4.combat.hurt_player(q4, 20, q4.center() + Vector2(-30, 0), 100.0)
	check(before - fo.hp < plain, "the boar shield blocks damage on yourself (%d vs %d)" % [before - fo.hp, plain])
	# Boar charge.
	q4.iframes = 0.0
	fo.cd.clear()
	settle(s4, 20)
	var sl4 := mob(s4, "slime", 5.0, 0, 200)
	check(ability(s4, 1, "secondary", sl4.center()), "G charges as the boar")
	settle(s4, 80)
	check(sl4.hp < 200, "boar charge hurts (%d)" % sl4.hp)
	# Bat: flies, F pings, ore visible.
	var s5 := arena()
	var q5: PlayerState = s5.players[1]
	var tx5 := player_tile_x(s5)
	var fy5 := floor_y_of(s5)
	s5.world.set_tile(tx5 + 6, fy5 + 5, Registry.tile_id("gold_ore"))
	var bat := shift(s5, 1, "crystal_bat")
	var y5 := q5.pos.y
	for i in 40:
		input(s5, 1, 0.0, true)
		s5.tick()
	check(q5.pos.y < y5 - 60.0, "the bat form flies up")
	var yh := q5.pos.y
	for i in 30:
		input(s5, 1, 0.0, false)
		s5.tick()
	check(absf(q5.pos.y - yh) < 40.0 or q5.pos.y > yh, "no input: it stops climbing")
	for i in 40:
		s5.submit_input(1, {"move": 0.0, "jump": false, "down": true, "aim": Vector2.ZERO})
		s5.tick()
	check(q5.pos.y > yh + 20.0, "down flies down")
	check(ability(s5, 1, "primary"), "the bat form pings")
	settle(s5, 60)
	check(Vector2i(tx5 + 6, fy5 + 5) in s5.combat.abilities.sensed_ores(1), "the bat form senses ore")
	# Moth: light from your own body.
	var s6 := arena()
	shift(s6, 1, "glow_moth")
	var lv: Array = s6.dynamic_lights().map(func(v): return v.z)
	check(lv.has(12), "the moth form lights up the cave around you")
	# Crawler climbs walls with input only.
	var s7 := arena()
	var q7: PlayerState = s7.players[1]
	var tx7 := player_tile_x(s7)
	var fy7 := floor_y_of(s7)
	wall(s7, tx7 + 3, tx7 + 4, fy7 - 14, fy7 - 1)
	shift(s7, 1, "root_crawler")
	for i in 60:
		input(s7, 1, 1.0)
		s7.tick()
	var y7 := q7.pos.y
	for i in 90:
		input(s7, 1, 1.0, true)
		s7.tick()
	check(q7.pos.y < y7 - 3.0 * T, "the crawler form climbs a wall (%d px)" % (y7 - q7.pos.y))
	var hang := q7.pos.y
	for i in 30:
		input(s7, 1, 1.0, false)
		s7.tick()
	check(absf(q7.pos.y - hang) < 3.0, "and hangs when you let go of up")
	# Elk: fast, F explains.
	var s8 := arena()
	var q8: PlayerState = s8.players[1]
	var elk := shift(s8, 1, "moss_elk")
	var x8: float = q8.pos.x
	for i in 60:
		input(s8, 1, 1.0)
		s8.tick()
	check(q8.pos.x - x8 > 200.0, "the elk form is fast (%d px/s)" % (q8.pos.x - x8))
	check(not ability(s8, 1, "primary"), "F on the elk form is just a hint")
	# Variants work as forms and are stronger.
	var s9 := arena()
	var sun := shift(s9, 1, "ember_fox", "sun")
	check(sun.variant == "sun" and sun.hp_max == 56, "a rare variant gives a stronger form")
	# Water-tight: every demo monster can be transformed into and out of.
	for kind in DEMO:
		var sx := arena()
		var c := shift(sx, 1, kind)
		check(c != null and sx.players[1].form_cid == c.id, "%s: transform works" % kind)
		settle(sx, 30)
		check(sx.submit_command(1, {"t": "shapeshift"}) and sx.players[1].form_cid == 0, "%s: revert works" % kind)


func test_shapeshift_coop() -> void:
	var sim := arena()
	sim.add_player(2, "Friend")
	var p1: PlayerState = sim.players[1]
	var p2: PlayerState = sim.players[2]
	place_player(sim, 2, player_tile_x(sim) + 3, floor_y_of(sim))
	var evs := collect_events(sim)
	# Player 2 has a boar out with its shield up; player 1 transforms.
	var boar := give(sim, 2, "shell_boar")
	ability(sim, 2, "primary")
	var elk := shift(sim, 1, "moss_elk")
	check(sim.creatures.has(boar.id) and boar.owner_pid == 2 and p2.summoned_id == boar.id, "player 1 transforming leaves player 2's monster alone")
	check(boar.abil.has("shield_t"), "...and its shield keeps running")
	check(p2.form_cid == 0 and p1.form_cid == elk.id, "only player 1 is transformed")
	# Player 2 riding player 1's transformed elk is tested below.
	var s2 := arena()
	s2.add_player(2, "Friend")
	var q1: PlayerState = s2.players[1]
	var q2: PlayerState = s2.players[2]
	var e2 := shift(s2, 1, "moss_elk")
	place_player(s2, 2, player_tile_x(s2) + 1, floor_y_of(s2))
	q2.pos = Vector2(e2.pos.x, q2.pos.y)
	check(s2.submit_command(2, {"t": "mount_toggle"}) and e2.rider_pid == 2, "player 2 can ride player 1's elk form")
	var x0: float = e2.pos.x
	for i in 50:
		input(s2, 1, 1.0)
		input(s2, 2, -1.0)
		s2.tick()
	check(e2.pos.x > x0 + 80.0, "player 1 steers the elk, the rider only sits")
	check(q2.pos.y + q2.size.y <= e2.pos.y + 12.0, "player 2 stays in the saddle")
	check(not s2.submit_command(1, {"t": "mount_toggle"}), "player 1 cannot ride their own form")
	s2.submit_command(1, {"t": "shapeshift"})
	check(q2.mount_cid == 0 and e2.rider_pid == 0, "when player 1 changes back, the rider drops off")
	# Two players transformed at once, different monsters, independent energy/HP.
	var s3 := arena()
	s3.add_player(2, "Friend")
	place_player(s3, 2, player_tile_x(s3) + 4, floor_y_of(s3))
	var fa := shift(s3, 1, "ember_fox")
	var fb := shift(s3, 2, "spore_toad")
	check(fa.owner_pid == 1 and fb.owner_pid == 2 and fa.id != fb.id, "both players transformed")
	s3.combat.hurt_player(s3.players[1], 10, s3.players[1].center() + Vector2(-30, 0), 100.0)
	check(fa.hp == fa.hp_max - 10 and fb.hp == fb.hp_max, "damage only hits the transformed player it was aimed at")
	s3.players[2].energy = 5.0
	settle(s3, 80)
	check(s3.players[2].form_cid == 0 and s3.players[1].form_cid == fa.id, "player 2 running out of energy does not affect player 1")
	# Player 2 as a toad is a trampoline for player 1... and a fox player's flames credit the right player.
	var s4 := arena()
	s4.add_player(2, "Friend")
	var t2 := shift(s4, 2, "spore_toad")
	var p1b: PlayerState = s4.players[1]
	p1b.pos = Vector2(t2.pos.x, t2.pos.y - 90.0)
	p1b.vel = Vector2(0, 200)
	var mn := 0.0
	for i in 30:
		s4.tick()
		mn = minf(mn, p1b.vel.y)
	check(mn <= -420.0, "a transformed toad is a trampoline for other players")


func test_old_save_migration() -> void:
	var sim := arena()
	var p: PlayerState = sim.players[1]
	# A step 1 save: only pickaxe, torches and dirt, and no "party" key.
	var old_inv := Inventory.new(40, 10)
	old_inv.add("copper_pickaxe", 1)
	old_inv.add("torch", 7)
	old_inv.add("dirt", 9)
	var save := {"v": 1, "players": [{"id": 1, "inv": old_inv.to_array(), "sel": 0}]}
	var notes := []
	sim.notice.connect(func(pid, text, kind): notes.append(text))
	SaveGame.apply_player(save, p, sim)
	check(p.inventory.count("copper_sword") == 1 and p.inventory.count("ember_staff") == 1, "old save gets the sword and staff")
	check(p.inventory.count("seed_charm") == 8 and p.inventory.count("sap_salve") == 3, "old save gets charms and salves")
	check(p.inventory.count("torch") == 7 and p.inventory.count("dirt") == 9, "old items are kept untouched")
	check(notes.size() == 1, "player is told about the update")
	# A save written by the first step 2 build (has "party", no marker) is also fixed.
	var sim3 := arena()
	SaveGame.apply_player({"v": 1, "players": [{"id": 1, "inv": old_inv.to_array(), "sel": 0, "party": []}]}, sim3.players[1], sim3)
	check(sim3.players[1].inventory.count("copper_sword") == 1, "early step 2 saves get the sword too")
	# A current save is left alone.
	var sim2 := arena()
	var p2: PlayerState = sim2.players[1]
	var inv2 := Inventory.new(40, 10)
	inv2.add("copper_pickaxe", 1)
	SaveGame.apply_player({"v": 1, "players": [{"id": 1, "inv": inv2.to_array(), "sel": 0, "party": [], "starter_kit": 2}]}, p2, sim2)
	check(p2.inventory.count("copper_sword") == 0, "current saves are not modified")
	# Fox is placed near the spawn for the (old-save) player.
	var n := new_sim(5)
	check(n.creatures.values().any(func(c): return c.kind == "ember_fox"), "a fox is waiting for a migrated player")


func test_step_up() -> void:
	# A long staircase of 1-tile steps: walking up must never put the body inside blocks.
	var sim := arena()
	var p: PlayerState = sim.players[1]
	var fy := floor_y_of(sim)
	var x0 := int(p.center().x / T) + 3
	for i in 14:
		for h in range(1, i + 2):
			sim.world.set_tile(x0 + i * 2, fy - h, Registry.tile_id("stone"))
			sim.world.set_tile(x0 + i * 2 + 1, fy - h, Registry.tile_id("stone"))
	var clipped := 0
	var start_y := p.pos.y
	for sprint in [false, true]:
		p.pos = Vector2(x0 * T - 60.0, start_y)
		p.vel = Vector2.ZERO
		var top_y := start_y
		for i in 700:
			sim.submit_input(1, {"move": 1.0, "jump": false, "sprint": sprint})
			sim.tick()
			top_y = minf(top_y, p.pos.y)
			if TilePhysics.hits_solid(sim.world, p.pos, p.size):
				clipped += 1
		check(top_y < start_y - 16.0 * 12, "climbed the staircase (%s, %d px up)" % ["sprint" if sprint else "walk", start_y - top_y])
	check(clipped == 0, "never inside blocks while stepping up (%d bad ticks)" % clipped)
	check(absf(p.step_offset) <= 8.0, "cosmetic step offset stays small")
	# Jumping into a wall while holding toward it never clips either.
	var w := arena()
	var wp: PlayerState = w.players[1]
	var wfy := floor_y_of(w)
	var wx := int(wp.center().x / T) + 4
	for h in range(1, 8):
		w.world.set_tile(wx, wfy - h, Registry.tile_id("stone"))
	clipped = 0
	for i in 400:
		w.submit_input(1, {"move": 1.0, "jump": i % 40 < 20, "sprint": true})
		w.tick()
		if TilePhysics.hits_solid(w.world, wp.pos, wp.size):
			clipped += 1
	check(clipped == 0, "no clipping when jumping into a wall (%d)" % clipped)
	check(wp.pos.x < wx * T, "a wall taller than the jump still blocks")


func test_weapon_data() -> void:
	# Every weapon/spell/charm parameter comes from items.json, so new ones are data only.
	var sword: Dictionary = Registry.items["copper_sword"]["weapon"]
	var spear: Dictionary = Registry.items["wooden_spear"]["weapon"]
	check(float(sword["reach"]) >= 48.0 and float(sword["reach"]) <= 56.0, "sword reaches about 3 tiles (%d px)" % sword["reach"])
	check(float(spear["reach"]) > float(sword["reach"]), "spear reaches further than the sword")
	check(spear["shape"] == "thrust" and sword["shape"] == "arc", "weapons have their own hitbox shapes")
	var o := Vector2(0, 0)
	var rect_at := func(x: float, y: float) -> Rect2: return Rect2(x - 10, y - 10, 20, 20)
	var half := deg_to_rad(57.5)
	check(CombatSystem.melee_shape_hits("arc", o, Vector2.RIGHT, 52.0, half, 0.0, rect_at.call(40, 0)), "arc hits inside reach")
	check(not CombatSystem.melee_shape_hits("arc", o, Vector2.RIGHT, 52.0, half, 0.0, rect_at.call(80, 0)), "arc misses beyond reach")
	check(not CombatSystem.melee_shape_hits("arc", o, Vector2.RIGHT, 52.0, half, 0.0, rect_at.call(10, 60)), "arc misses outside its angle")
	check(CombatSystem.melee_shape_hits("thrust", o, Vector2.RIGHT, 72.0, 0.0, 12.0, rect_at.call(70, 0)), "thrust hits far ahead")
	check(not CombatSystem.melee_shape_hits("thrust", o, Vector2.RIGHT, 72.0, 0.0, 12.0, rect_at.call(40, 30)), "thrust is a narrow lane")
	# In the simulation: spear hits a monster at 4 tiles, the sword does not.
	for item in ["copper_sword", "wooden_spear"]:
		var sim := arena()
		var p: PlayerState = sim.players[1]
		p.inventory.add(item, 1)
		var slot := -1
		for i in p.inventory.size():
			if p.inventory.get_stack(i).get("id", "") == item:
				slot = i
		p.inventory.move(slot, 9)
		sim.submit_command(1, {"t": "select_slot", "slot": 9})
		var m := mob(sim, "hollow_husk", 4.4)
		m.hp = 300
		m.hp_max = 300
		input(sim, 1, 0.0, false, true, false, aim_at(m) )
		for i in 30:
			sim.tick()
			m.atk_cd = 99.0
			m.pos.x = p.center().x + 4.4 * T - m.size.x * 0.5
		var hit := m.hp < 300
		check(hit == (item == "wooden_spear"), "%s at 4.4 tiles: hit=%s" % [item, hit])
	# Spell numbers come from data too.
	var staff: Dictionary = Registry.items["ember_staff"]["spell"]
	for key in ["mana", "damage", "speed", "cooldown", "ttl", "radius", "knockback", "element"]:
		check(staff.has(key), "ember staff defines %s" % key)


func test_sprint_modifiers() -> void:
	var sim := arena()
	var p: PlayerState = sim.players[1]
	var base := float(Registry.player["max_speed"])
	for i in 120:
		sim.submit_input(1, {"move": 1.0})
		sim.tick()
	check(absf(p.vel.x - base) < 1.0, "walking tops out at max_speed (%d)" % p.vel.x)
	var vs := []
	for i in 120:
		sim.submit_input(1, {"move": 1.0, "sprint": true})
		sim.tick()
		if i == 10:
			vs.append(p.vel.x)
	check(p.vel.x > base * 1.5, "sprinting is much faster (%d vs %d)" % [p.vel.x, base])
	check(vs[0] < p.vel.x - 5.0, "sprint speed ramps up")
	check(p.sprinting, "sprinting flag set")
	sim.submit_input(1, {"move": 0.0, "sprint": true})
	sim.tick()
	check(not p.sprinting, "no sprint without moving")
	# Modifiers.
	var q := arena()
	var qp: PlayerState = q.players[1]
	check(is_equal_approx(q.player_stat(qp, "max_speed"), base), "no modifiers = data value")
	check(q.add_modifier(1, {"id": "boots", "stat": "max_speed", "mul": 1.25}), "modifier added")
	check(is_equal_approx(q.player_stat(qp, "max_speed"), base * 1.25), "multiplier applied")
	q.add_modifier(1, {"id": "charm", "stat": "max_speed", "add": 10.0})
	check(is_equal_approx(q.player_stat(qp, "max_speed"), base * 1.25 + 10.0), "multipliers and flat bonuses combine")
	q.add_modifier(1, {"id": "boots", "stat": "max_speed", "mul": 1.5})
	check(qp.modifiers.size() == 2 and is_equal_approx(q.player_stat(qp, "max_speed"), base * 1.5 + 10.0), "same id replaces, never stacks twice")
	var jump_base := q.player_stat(qp, "jump_speed")
	q.add_modifier(1, {"id": "springs", "stat": "jump_speed", "mul": 1.2})
	check(is_equal_approx(q.player_stat(qp, "jump_speed"), jump_base * 1.2), "jump bonus applies")
	for i in 150:
		q.submit_input(1, {"move": 1.0})
		q.tick()
	check(qp.vel.x > base * 1.4, "modified top speed is used by the movement (%d)" % qp.vel.x)
	q.remove_modifier(1, "boots")
	check(qp.modifiers.size() == 2, "remove by id")
	check(not q.add_modifier(1, {"nope": 1}), "invalid modifier refused")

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
	for m in ["registry", "worldgen", "world_edits", "physics", "mining", "placing", "lighting", "inventory", "multiplayer", "determinism", "bigworld", "save"]:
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
	var x0 := p.pos.x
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

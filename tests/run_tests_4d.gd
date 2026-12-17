extends SceneTree
## Step 4d tests: the giant phasing Grove Guardian (hover, burrow, charge, slam from
## above, leash) and the explained Blight (no ore look, sleeping rim, hints).
##   godot --headless --path . --script tests/run_tests_4d.gd

var passed := 0
var failed := 0
const T := 16
const W := 640
const H := 260


func check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		printerr("  FAIL: ", msg)


func _init() -> void:
	Registry.ensure_loaded()
	for m in ["size", "phase_move", "no_hiding", "slam_from_above", "burrow", "burrow_dodge", "charge", "charge_dodge", "leash", "attack_mix",
			"blight_not_ore", "blight_sleeping_rim", "blight_explained", "heart_mine_hint"]:
		print("== ", m)
		call("test_" + m)
	print("\nPassed %d, failed %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


# ---------------------------------------------------------------- helpers

func new_sim(players := 1, seed_v := 11) -> Simulation:
	var s := Simulation.new(seed_v, W, H)
	for i in players:
		s.add_player(i + 1)
	return s


func clear_wild(sim: Simulation) -> void:
	for id in sim.creatures.keys():
		var c: CreatureState = sim.creatures[id]
		if c.owner_pid == 0 and c.id != sim.campaign.boss.cid:
			sim.combat.remove_creature(id, "test")


func to_arena(sim: Simulation, pid: int, dx: float) -> PlayerState:
	var st := sim.campaign.structures
	var p: PlayerState = sim.players[pid]
	sim.campaign._teleport(p, Vector2((st.arena_cx + dx) * T, st.arena_floor * T))
	p.vel = Vector2.ZERO
	return p


func run_until(sim: Simulation, cond: Callable, max_ticks := 900) -> bool:
	for i in max_ticks:
		if cond.call():
			return true
		sim.tick()
	return cond.call()


## A fight that has finished its intro, with the boss idle and no other monsters.
func ready_fight(players := 1) -> Simulation:
	var sim := new_sim(players)
	clear_wild(sim)
	for pid in sim.players:
		to_arena(sim, pid, -12 + (pid - 1) * 2)
	sim.tick()
	var b := sim.campaign.boss
	run_until(sim, func(): return b.state == "fight", 400)
	b.attack = {}
	b.next_attack_t = 999.0
	clear_wild(sim)
	return sim


func god(sim: Simulation) -> void:
	for pid in sim.players:
		sim.players[pid].hp_max = 100000
		sim.players[pid].hp = 100000


func boss_overlaps_solid(sim: Simulation, c: CreatureState) -> bool:
	var r := c.rect()
	for ty in range(floori(r.position.y / T), floori(r.end.y / T) + 1):
		for tx in range(floori(r.position.x / T), floori(r.end.x / T) + 1):
			if sim.world.is_solid(tx, ty):
				return true
	return false


func fill(sim: Simulation, x0: int, x1: int, y0: int, y1: int, tile: String) -> void:
	var id := Registry.tile_id(tile)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			sim.world.set_tile(x, y, id)


# ------------------------------------------------------------------ boss

func test_size() -> void:
	new_sim()  # loads the campaign data (boss creatures live in data/boss.json)
	var d := Registry.creature_def("grove_guardian")
	var p := Registry.creature_def("ember_fox")
	check(int(d["size"][0]) >= 150 and int(d["size"][1]) >= 190, "Guardian is huge (%s)" % [d["size"]])
	check(float(d["size"][1]) >= 4.5 * 42.0, "about five players tall")
	check(d["move"]["type"] == "phase", "moves through tiles (phase)")
	check(float(d["art"].get("draw_scale", 1.0)) > 1.5, "drawing scaled up to match")
	check(not p.is_empty(), "other creatures untouched")


func test_phase_move() -> void:
	# A stone wall between the Guardian and the player does not stop it.
	var sim := ready_fight()
	var b := sim.campaign.boss
	var c := b.boss()
	var st := sim.campaign.structures
	to_arena(sim, 1, 30)
	var wall_x := int(c.center().x / T) + 7
	fill(sim, wall_x, wall_x + 2, st.arena_floor - 24, st.arena_floor - 1, "stone")
	god(sim)
	var x0 := c.center().x
	var was_inside := false
	for i in 60 * 8:
		sim.tick()
		sim.players[1].vel = Vector2.ZERO
		if boss_overlaps_solid(sim, c) and c.center().x > float(wall_x - 3) * T:
			was_inside = true
	check(c.center().x > float(wall_x + 3) * T, "went straight through the wall (%.0f -> %.0f, wall %d)" % [x0, c.center().x, wall_x * T])
	check(was_inside, "overlapped the stone while passing")
	check(sim.world.get_tile(wall_x + 1, st.arena_floor - 10) == Registry.tile_id("stone"), "the wall is still there")


func test_no_hiding() -> void:
	# The player digs into the hill next to the arena: the Guardian follows inside.
	var sim := ready_fight()
	var b := sim.campaign.boss
	var c := b.boss()
	var st := sim.campaign.structures
	var p: PlayerState = sim.players[1]
	var hx := st.arena_x1 + 6
	var hy := st.arena_floor + 6
	fill(sim, hx - 8, hx + 8, hy - 8, hy + 6, "dirt")
	fill(sim, hx - 1, hx + 1, hy - 3, hy - 1, "air")
	p.pos = Vector2(hx * T - p.size.x * 0.5 + 8, hy * T - p.size.y)
	p.vel = Vector2.ZERO
	god(sim)
	var ok := run_until(sim, func(): return c.center().distance_to(p.center()) < 11.5 * T, 60 * 10)
	check(ok, "Guardian reaches a player hiding in a dirt pocket (dist %.1f tiles)" % (c.center().distance_to(p.center()) / T))
	check(boss_overlaps_solid(sim, c), "it is inside the dirt to get there")


func test_slam_from_above() -> void:
	var sim := ready_fight()
	var b := sim.campaign.boss
	var c := b.boss()
	var p: PlayerState = sim.players[1]
	p.hp = p.hp_max
	b._begin_attack("root_slam")
	var a: Dictionary = b.attack["def"]
	var hp0 := p.hp
	var above := false
	var ticks := int(float(b.attack["windup"]) * 60.0) - 2
	for i in ticks:
		p.iframes = 0.0
		p.vel = Vector2.ZERO
		sim.tick()
		if c.pos.y + c.size.y < p.pos.y - 2.0 * T and absf(c.center().x - p.center().x) < 3.0 * T:
			above = true
	check(above, "rises above the player during the telegraph")
	check(p.hp == hp0, "no damage while it rises (no contact)")
	var warns := b.hazards.filter(func(h): return h["type"] == "warn_rect")
	check(warns.size() == 1 and Rect2(warns[0]["rect"]).has_point(Vector2(p.center().x, p.pos.y + p.size.y - 4.0)), "landing zone marked under the player")
	check(run_until(sim, func(): return b.attack.is_empty() or b.attack["stage"] == "recover", 300), "slam finishes")
	check(p.hp < hp0, "standing still under it = hit (%d -> %d)" % [hp0, p.hp])
	check(absf(c.pos.y + c.size.y - float(sim.campaign.structures.arena_floor * T)) < 20.0, "landed on the ground")
	# Walking out from under it during the lock = safe from the body slam.
	var s2 := ready_fight()
	var b2 := s2.campaign.boss
	var p2: PlayerState = s2.players[1]
	b2._begin_attack("root_slam")
	var lock_at := int(float(b2.attack["windup"]) * float(a["track"]) * 60.0) + 2
	for i in lock_at:
		s2.tick()
	var wr: Array = b2.hazards.filter(func(h): return h["type"] == "warn_rect")
	var r: Rect2 = wr[0]["rect"]
	var st2 := s2.campaign.structures
	to_arena(s2, 1, (r.end.x / T - st2.arena_cx) + 4.0)
	var hp1 := p2.hp
	check(run_until(s2, func(): return b2.attack.is_empty() or b2.attack["stage"] == "recover", 300), "slam 2 finishes")
	check(hp1 - p2.hp < int(a["damage"]), "leaving the zone avoids the body slam (%d -> %d)" % [hp1, p2.hp])


func test_burrow() -> void:
	var sim := ready_fight()
	var b := sim.campaign.boss
	var c := b.boss()
	var p: PlayerState = sim.players[1]
	var st := sim.campaign.structures
	p.hp = p.hp_max
	var hp0 := p.hp
	b._begin_attack("burrow")
	check(b.attack["stage"] == "windup", "burrow winds up (dives)")
	check(run_until(sim, func(): return c.abil.has("hidden"), 120), "goes underground")
	check(c.pos.y > float(st.arena_floor + 3) * T, "deep under the floor")
	check(sim.combat.hurt_creature(c, 50, "", 1, Vector2.ZERO) == 0, "cannot be hit while buried")
	var rum := b.hazards.filter(func(h): return h["type"] == "rumble")
	check(rum.size() == 1, "a rumble shows on the surface")
	# The rumble follows the player.
	to_arena(sim, 1, 2)
	for i in 62:
		p.vel = Vector2.ZERO
		p.iframes = 0.0
		sim.tick()
	rum = b.hazards.filter(func(h): return h["type"] == "rumble")
	check(rum.size() == 1 and absf(float(rum[0]["x"]) - p.center().x) < 4.0 * T, "rumble tracks the player")
	check(run_until(sim, func(): return b.attack.get("sub", "") == "lock", 200), "stops and locks")
	var col := b.hazards.filter(func(h): return h["type"] == "warn_rect" and h.get("column", false))
	check(col.size() == 1, "warning column before it bursts up")
	check(p.hp == hp0, "no damage before it emerges")
	var hit := false
	for i in 200:
		p.iframes = 0.0
		p.vel.x = 0.0
		sim.tick()
		if p.hp < hp0:
			hit = true
		if b.attack.is_empty() or b.attack["stage"] == "recover":
			break
	check(hit, "standing on the column gets hit by the eruption")
	check(not c.abil.has("hidden"), "visible again")
	check(c.pos.y + c.size.y <= float(st.arena_floor * T) + 2.0, "above ground after emerging")
	check(b.exposed_t > 0.0 or c.mode == "exposed", "briefly exposed after emerging")


func test_burrow_dodge() -> void:
	var sim := ready_fight()
	var b := sim.campaign.boss
	var c := b.boss()
	var p: PlayerState = sim.players[1]
	b._begin_attack("burrow")
	run_until(sim, func(): return b.attack.get("sub", "") == "lock", 300)
	var col: Dictionary = b.hazards.filter(func(h): return h.get("column", false))[0]
	var r: Rect2 = col["rect"]
	# Run out of the column during the lock.
	to_arena(sim, 1, (r.end.x / T - sim.campaign.structures.arena_cx) + 3.0)
	var hp0 := p.hp
	for i in 200:
		p.iframes = 0.0
		p.vel.x = 0.0
		sim.tick()
		if b.attack.is_empty() or b.attack["stage"] == "recover":
			break
	check(p.hp == hp0, "stepping out of the column dodges it (%d -> %d)" % [hp0, p.hp])
	check(not c.abil.has("hidden"), "emerged")


func test_charge() -> void:
	var sim := ready_fight()
	var b := sim.campaign.boss
	var c := b.boss()
	var p: PlayerState = sim.players[1]
	var st := sim.campaign.structures
	# Player on the far side; a stone pillar in between.
	to_arena(sim, 1, 18)
	var mid := int((c.center().x + p.center().x) * 0.5 / T)
	fill(sim, mid, mid + 1, st.arena_floor - 20, st.arena_floor - 1, "stone")
	p.hp = p.hp_max
	var hp0 := p.hp
	b._begin_attack("charge")
	var lanes := b.hazards.filter(func(h): return h["type"] == "warn_line")
	check(lanes.size() == 1, "charge shows its lane")
	var wu := int(float(b.attack["windup"]) * 60.0) - 2
	for i in wu:
		p.iframes = 0.0
		p.vel = Vector2.ZERO
		sim.tick()
	check(p.hp == hp0, "no damage during the aim")
	var passed_wall := false
	var hit := false
	for i in 200:
		p.iframes = 0.0
		p.vel = Vector2.ZERO
		sim.tick()
		if c.center().x > float(mid + 4) * T:
			passed_wall = true
		if p.hp < hp0:
			hit = true
		if b.attack.is_empty() or b.attack["stage"] == "recover":
			break
	check(passed_wall, "rams straight through the stone pillar")
	check(hit, "hits a player who stays in the lane")
	check(sim.world.get_tile(mid, st.arena_floor - 5) == Registry.tile_id("stone"), "pillar not destroyed")


func test_charge_dodge() -> void:
	var sim := ready_fight()
	var b := sim.campaign.boss
	var c := b.boss()
	var p: PlayerState = sim.players[1]
	to_arena(sim, 1, 16)
	b._begin_attack("charge")
	var wu := int(float(b.attack["windup"]) * 60.0) - 1
	for i in wu:
		sim.tick()
	var lane: Dictionary = b.hazards.filter(func(h): return h["type"] == "warn_line")[0]
	# Jump well above the lane and hang there (as if on a high platform).
	var from: Vector2 = lane["from"]
	var hold_y := from.y - float(lane["w"]) * 0.5 - c.size.y * 0.5 - p.size.y - 3.0 * T
	var hp0 := p.hp
	for i in 200:
		p.pos.y = hold_y
		p.vel = Vector2.ZERO
		p.iframes = 0.0
		sim.tick()
		if b.attack.is_empty() or b.attack["stage"] == "recover":
			break
	check(p.hp == hp0, "out of the lane = no hit (%d -> %d)" % [hp0, p.hp])


func test_leash() -> void:
	var sim := ready_fight()
	var b := sim.campaign.boss
	var c := b.boss()
	var st := sim.campaign.structures
	var p: PlayerState = sim.players[1]
	god(sim)
	# Player just past the arena edge (still in the fight): the boss may follow a
	# bit into the hills but never leaves its box.
	p.pos = Vector2((st.arena_x1 + 14) * T, (st.arena_floor - 6) * T)
	var box := b.leash_box()
	var inside := true
	for i in 60 * 6:
		p.vel = Vector2.ZERO
		sim.tick()
		if not box.grow(2.0).encloses(c.rect()):
			inside = false
	check(inside, "stays inside its leash box")


func test_attack_mix() -> void:
	var data: Dictionary = Campaign.data["boss"]
	var phases: Array = data["guardian"]["phases"]
	check(phases[0]["attacks"].has("burrow"), "phase 1 already burrows")
	check(phases[1]["attacks"].has("charge") and phases[2]["attacks"].has("charge"), "phases 2-3 ram")
	check(not phases[0]["attacks"].has("charge"), "phase 1 stays gentle (no ram)")
	# Phase 3 chains three rams.
	var sim := ready_fight()
	var b := sim.campaign.boss
	var c := b.boss()
	god(sim)
	b.phase = 2
	b._begin_attack("charge")
	var dashes := 0
	var last := ""
	for i in 60 * 12:
		sim.tick()
		for pid in sim.players:
			sim.players[pid].hp = 100000
		if b.attack.is_empty():
			break
		var stg := String(b.attack["stage"])
		if stg == "active" and last != "active":
			dashes += 1
		last = stg
	check(dashes == 3, "phase 3: three rams in a row (%d)" % dashes)
	check(c != null, "boss alive")


# ----------------------------------------------------------------- blight

func test_blight_not_ore() -> void:
	for t in ["blight_root", "blight_grass", "blight_heart"]:
		var id := Registry.tile_id(t)
		check(Registry.ore[id] == 0, "%s is not ore (ore sense, look)" % t)
		check(String(Registry.tile_def(id).get("style", "")) != "ore", "%s not drawn as ore" % t)
	check(String(Registry.tile_def(Registry.tile_id("blight_root"))["drops"]) == "dirt", "grey roots drop plain dirt")


func test_blight_sleeping_rim() -> void:
	var sim := new_sim()
	var p: PlayerState = sim.players[1]
	var st := sim.campaign.structures
	var base := sim.player_stat(p, "max_speed")
	sim.campaign._teleport(p, Vector2((st.arena_x0 + 1) * T, st.arena_floor * T))
	for i in 30:
		sim.tick()
	check(sim.campaign.blight.standing_on_blight(p), "standing on the grey rim")
	check(not sim.campaign.blight.is_blighted(1) and is_equal_approx(sim.player_stat(p, "max_speed"), base), "rim does not slow you before the boss")


func test_blight_explained() -> void:
	var sim := new_sim()
	var texts: Array = []
	sim.campaign.story_event.connect(func(ev): if ev["t"] == "banner": texts.append(String(ev["text"])))
	sim.campaign.blight.set_stage(1)
	check(texts.any(func(t): return t.contains("Blight Heart")), "waking the Blight shows a banner")
	var vic: Array = sim.campaign.story()["cutscenes"]["boss_victory"]
	var all := ""
	for l in vic:
		all += String(l["text"]) + " "
	check(all.contains("Blight Heart") and all.contains("slow") and all.contains("Hollowed") and all.contains("Ember"), "victory scene explains what the Blight does")
	var q := {}
	for qq in Campaign.data["quests"]["quests"]:
		if qq["id"] == "push_blight":
			q = qq
	check(String(q["text"]).contains("slow") and String(q["text"]).contains("Hollowed"), "quest text explains it")
	var first: Array = sim.campaign.story()["guide"]["first"]
	check(first.any(func(l): return String(l["text"]).contains("Blight")), "guide mentions the Blight on first talk")
	var hint := ""
	for h in sim.campaign.story()["guide"]["hints"]:
		if h["unless"] == "defeat_guardian":
			hint = " ".join(h["lines"])
	check(not hint.contains("can't climb") and hint.contains("tunnel"), "boss advice matches the new boss")


func test_heart_mine_hint() -> void:
	var sim := new_sim()
	var p: PlayerState = sim.players[1]
	sim.campaign.blight.set_stage(1)
	var h: Dictionary = sim.campaign.blight.hearts[0]
	var msgs: Array = []
	sim.notice.connect(func(pid, text, _k): msgs.append(text))
	p.hint_cd = 0.0
	var tile := Vector2i(int(h["x"]), int(h["y"]))
	p.pos = Vector2(tile.x * T - 40, tile.y * T - p.size.y)
	sim._try_mine(p, tile, {"type": "pickaxe", "power": 1.0, "reach": 6.0}, 0.1)
	check(msgs.any(func(m): return String(m).contains("Heartwood Ember")), "trying to mine a heart says how to destroy it")
	check(sim.world.get_tile(tile.x, tile.y) == Registry.tile_id("blight_heart"), "heart unbroken")

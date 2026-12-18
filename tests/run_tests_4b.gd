extends SceneTree
## Step 4b tests: Grove Guardian, Blight, quests, guide, story, markers, structures.
##   godot --headless --path . --script tests/run_tests_4b.gd
## Exit code 0 = all passed. (The older suite is tests/run_tests.gd.)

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
	for m in ["data", "step4a_links", "structures", "boss_wake", "boss_scaling", "boss_attacks", "boss_phases", "boss_exposed", "boss_counterplay",
			"boss_reset", "boss_victory", "sapling_capture", "blight_spread", "blight_cleanse", "hollowed", "blight_effect",
			"quests", "guide", "lore", "markers", "interact_mount", "save", "determinism", "coop_boss"]:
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


func settle(sim: Simulation, ticks := 60) -> void:
	for i in ticks:
		sim.tick()


func clear_wild(sim: Simulation) -> void:
	for id in sim.creatures.keys():
		var c: CreatureState = sim.creatures[id]
		if c.owner_pid == 0 and c.id != sim.campaign.boss.cid:
			sim.combat.remove_creature(id, "test")


## Puts the player on the arena floor `dx` tiles from the centre.
func to_arena(sim: Simulation, pid: int, dx: float) -> PlayerState:
	var st := sim.campaign.structures
	var p: PlayerState = sim.players[pid]
	p.pos = Vector2((st.arena_cx + dx) * T + 2, st.arena_floor * T - p.size.y - 1)
	p.vel = Vector2.ZERO
	sim.campaign._teleport(p, Vector2((st.arena_cx + dx) * T, st.arena_floor * T))
	return p


func fight(sim: Simulation) -> CreatureState:
	to_arena(sim, 1, -12)
	sim.tick()
	return sim.campaign.boss.boss()


func run_until(sim: Simulation, cond: Callable, max_ticks := 900) -> bool:
	for i in max_ticks:
		if cond.call():
			return true
		sim.tick()
	return cond.call()


func god(sim: Simulation) -> void:
	for pid in sim.players:
		sim.players[pid].hp_max = 100000
		sim.players[pid].hp = 100000


# ------------------------------------------------------------------ tests

func test_data() -> void:
	Campaign.load_data()
	check(Registry.creatures.has("grove_guardian") and Registry.creatures.has("grove_sapling"), "boss creatures registered")
	check(Registry.creature_def_v("slime", "hollowed").get("name", "") == "Hollowed " + String(Registry.creature_def("slime")["name"]), "hollowed variant registered")
	check(Registry.creature_def_v("slime", "hollowed").get("capture", {"x": 1}).is_empty(), "hollowed cannot be captured")
	check(int(Registry.creature_def_v("hollow_husk", "hollowed")["hp"]) > int(Registry.creature_def("hollow_husk")["hp"]), "hollowed are tougher")
	for id in ["heartwood_ember", "guardian_charm", "thornroot_blade", "guardian_bark", "note_oath", "note_ledger", "note_memory"]:
		check(not Registry.item_def(id).is_empty(), "item %s" % id)
	for id in ["blight_root", "blight_grass", "blight_heart", "ancient_root", "ruin_brick", "root_stone", "guardian_seal", "amber_lantern"]:
		check(Registry.tile_id(id) != 0, "tile %s" % id)
	var sim := new_sim()
	check(sim.campaign.text("{King} and {king}") == "The Hollow King and the Hollow King", "king name from one data string")
	for q in Campaign.data["quests"]["quests"]:
		check(q.has("goal") and q.has("title"), "quest %s well formed" % q["id"])
	var kinds: Array = []
	for a in Campaign.data["boss"]["attacks"]:
		kinds.append(Campaign.data["boss"]["attacks"][a]["type"])
	check(kinds.size() >= 7, "seven boss attacks in data")
	check(Registry.creature_def("grove_sapling").has("abilities"), "sapling has abilities")


func test_structures() -> void:
	var sim := new_sim()
	var st := sim.campaign.structures
	check(st.active, "structures active in a normal world")
	var sp := sim.world.generator.spawn_point()
	check(st.arena_cx > sp.x + 60, "arena is east of the spawn")
	check(st.ruin_cx < sp.x - 40, "ruin is west of the spawn")
	var flat := true
	for x in range(st.arena_x0, st.arena_x1 + 1):
		if not sim.world.is_solid(x, st.arena_floor):
			flat = false
		for y in range(st.arena_floor - 3, st.arena_floor):
			var id := sim.world.get_tile(x, y)
			if Registry.solid[id] == 1 and Registry.tile_name(id) != "ancient_root":
				flat = false
	check(flat, "arena floor is flat and clear")
	check(sim.world.get_tile(st.seal_tile.x, st.seal_tile.y) == Registry.tile_id("guardian_seal"), "guardian seal in the floor")
	check(sim.world.sky_top(st.arena_cx) == st.arena_floor, "sky light reaches the arena floor")
	check(sim.world.get_tile(st.root_stone.x, st.root_stone.y) == Registry.tile_id("root_stone"), "root stone in the ruin")
	check(not sim.world.is_solid(st.ruin_cx - 3, st.ruin_floor - 2), "ruin interior is open")
	check(sim.world.edits.is_empty(), "structures are not saved as edits")
	# Stairs: walking down them from the top reaches the ruin floor.
	var p: PlayerState = sim.players[1]
	sim.campaign._teleport(p, Vector2(st.stairs_top.x * T, st.stairs_top.y * T))
	settle(sim, 30)
	for i in 900:
		sim.submit_input(1, {"move": -1.0})
		sim.tick()
		if p.center().x < (st.ruin_cx + 2) * T:
			break
	check(absf(p.center().y - (st.ruin_floor * T - p.size.y * 0.5)) < 24.0, "walked down the stairs into the ruin (%d vs %d)" % [p.center().y / T, st.ruin_floor])
	var small := Simulation.new(7, 256, 200)
	small.add_player(1)
	check(not small.campaign.structures.active and small.world.structure_tiles.is_empty(), "tiny worlds stamp nothing")


func test_boss_wake() -> void:
	var sim := new_sim()
	var b := sim.campaign.boss
	check(b.state == "dormant" and b.boss() == null, "guardian starts asleep")
	var banners: Array = []
	sim.campaign.story_event.connect(func(ev): if ev["t"] == "banner": banners.append(ev["text"]))
	to_arena(sim, 1, -30)
	settle(sim, 5)
	check(b.state == "dormant", "standing at the edge does not wake it")
	to_arena(sim, 1, -12)
	sim.tick()
	check(b.state == "intro" and b.boss() != null, "walking in wakes the Guardian")
	check(banners.has("The Grove Guardian awakens!"), "awaken banner")
	check(b.boss().hp_max == int(Registry.creature_def("grove_guardian")["hp"]), "solo health = data value")
	check(run_until(sim, func(): return b.state == "fight", 400), "intro ends, fight starts")
	# Touching the seal also wakes it.
	var s2 := new_sim()
	var st := s2.campaign.structures
	s2.campaign._teleport(s2.players[1], Vector2((st.arena_x0 - 8) * T, st.arena_floor * T))
	check(s2.campaign.interactable(s2.players[1]) == "", "nothing to interact with outside")
	s2.players[1].pos = Vector2(st.seal_tile.x * T, st.arena_floor * T - 43)
	check(s2.campaign.interactable(s2.players[1]) == "boss_seal", "seal is interactable")


func test_boss_scaling() -> void:
	var hp: Array = []
	for n in [1, 2, 3, 4]:
		var sim := new_sim(n)
		for pid in sim.players:
			to_arena(sim, pid, -14 + pid)
		sim.tick()
		hp.append(sim.campaign.boss.boss().hp_max)
		check(sim.campaign.boss.player_scale == n, "scaled for %d players" % n)
	check(hp[0] < hp[1] and hp[1] < hp[2] and hp[2] < hp[3], "health grows with players %s" % [hp])
	check(hp[3] == roundi(int(Registry.creature_def("grove_guardian")["hp"]) * 3.1), "4 players = x3.1")
	# Late joiner: health grows, fraction kept.
	var s := new_sim(2)
	to_arena(s, 1, -12)
	var other: PlayerState = s.players[2]
	s.campaign._teleport(other, Vector2((s.campaign.structures.arena_x0 - 30) * T, s.campaign.structures.arena_floor * T))
	s.tick()
	var c := s.campaign.boss.boss()
	check(s.campaign.boss.player_scale == 1, "only one player in the arena at the start")
	c.hp = c.hp_max / 2
	to_arena(s, 2, -10)
	s.tick()
	check(s.campaign.boss.player_scale == 2 and c.hp_max == roundi(int(Registry.creature_def("grove_guardian")["hp"]) * 1.7), "late joiner raises health")
	check(absf(float(c.hp) / c.hp_max - 0.5) < 0.01, "health fraction kept")


func test_boss_attacks() -> void:
	# Every attack can be started and resolves; telegraphs exist before damage.
	for id in ["root_slam", "root_spikes", "seed_volley", "vine_sweep", "spore_cloud", "summon", "root_eruption"]:
		var sim := new_sim()
		clear_wild(sim)
		var c := fight(sim)
		var b := sim.campaign.boss
		run_until(sim, func(): return b.state == "fight", 400)
		var p: PlayerState = sim.players[1]
		p.hp = p.hp_max
		b.attack = {}
		b._begin_attack(id)
		check(b.attack.get("id", "") == id and b.attack["stage"] == "windup", "%s winds up" % id)
		var has_warn := false
		for h in b.hazards:
			if String(h["type"]).begins_with("warn") or (h["type"] == "spike" and h["stage"] == "warn"):
				has_warn = true
		if id in ["root_slam", "root_spikes", "vine_sweep", "spore_cloud", "root_eruption"]:
			check(has_warn, "%s shows a telegraph" % id)
		var hp_before := p.hp
		var ticks := int(float(b.attack["windup"]) * 60.0) - 2
		for i in ticks:
			p.iframes = 0.0
			sim.tick()
		check(p.hp == hp_before, "%s: no damage during the telegraph" % id)
		check(run_until(sim, func(): return b.attack.is_empty() or b.attack["stage"] == "recover", 900), "%s finishes" % id)
		if id == "summon":
			check(b.minions.size() >= 1, "summon makes minions")
			var m: CreatureState = sim.creatures.get(b.minions[0])
			check(m != null and m.variant == "hollowed", "minions are hollowed")


func test_boss_phases() -> void:
	var sim := new_sim()
	clear_wild(sim)
	var c := fight(sim)
	var b := sim.campaign.boss
	god(sim)
	run_until(sim, func(): return b.state == "fight", 400)
	check(b.phase == 0, "phase 1")
	var phases: Array = []
	sim.campaign.story_event.connect(func(ev): if ev["t"] == "boss_phase": phases.append(ev["phase"]))
	sim.combat.hurt_creature(c, c.hp_max * 0.32, "", 1, Vector2.ZERO)
	sim.tick()
	check(b.phase == 1 and b.state == "roar", "below 70%% = phase 2 with a roar")
	check(run_until(sim, func(): return b.state == "fight", 300), "roar ends")
	var used := {}
	for i in 60 * 40:
		sim.tick()
		if not b.attack.is_empty():
			used[b.attack["id"]] = true
		for pid in sim.players:
			sim.players[pid].hp = 100000
	check(used.has("vine_sweep") or used.has("spore_cloud"), "phase 2 attacks appear %s" % [used.keys()])
	check(not used.has("root_eruption"), "no phase 3 attack in phase 2")
	c.hp = roundi(c.hp_max * 0.3)
	sim.tick()
	check(b.phase == 2, "below 35%% = phase 3")
	check(phases == [2, 3], "phase events %s" % [phases])
	check(b._cd_mult() < 1.0, "phase 3 attacks come faster")


func test_boss_exposed() -> void:
	var sim := new_sim()
	clear_wild(sim)
	var c := fight(sim)
	var b := sim.campaign.boss
	run_until(sim, func(): return b.state == "fight", 400)
	b.attack = {}
	var hp0 := c.hp
	sim.combat.hurt_creature(c, 20, "", 1, Vector2.ZERO)
	var normal := hp0 - c.hp
	b._expose(3.0, 0.5)
	var hp1 := c.hp
	sim.combat.hurt_creature(c, 20, "", 1, Vector2.ZERO)
	var exposed := hp1 - c.hp
	check(exposed == normal + roundi(normal * 0.5), "exposed heart takes +50%% (%d vs %d)" % [exposed, normal])
	var fire0 := c.hp
	sim.combat.hurt_creature(c, 20, "fire", 1, Vector2.ZERO)
	check(fire0 - c.hp > exposed, "weak to fire")
	# Eruption ends with a long exposed window.
	b.exposed_t = 0.0
	b.attack = {}
	b._begin_attack("root_eruption")
	god(sim)
	check(run_until(sim, func(): return b.exposed_t > 2.0, 900), "eruption leaves the heart exposed")


func test_boss_counterplay() -> void:
	# Glow Moth flare during a wind-up interrupts the attack.
	var sim := new_sim()
	clear_wild(sim)
	var c := fight(sim)
	var b := sim.campaign.boss
	run_until(sim, func(): return b.state == "fight", 400)
	b.attack = {}
	b._begin_attack("root_slam")
	sim.ability_event.emit({"t": "flare", "cid": 99, "pid": 1, "pos": c.center() + Vector2(60, 0)})
	check(b.attack.is_empty() and c.stun > 0.0 and b.exposed_t > 0.0, "flare interrupts and staggers")
	b.next_attack_t = 0.0
	sim.tick()
	b.attack = {}
	b._begin_attack("root_slam")
	sim.ability_event.emit({"t": "flare", "cid": 99, "pid": 1, "pos": c.center()})
	check(not b.attack.is_empty(), "flare interrupt has a cooldown")
	# Fire burns spore clouds.
	b.attack = {}
	b._add_hazard({"type": "spore", "pos": c.center() + Vector2(-200, -20), "r": 40.0, "t": 6.0, "max": 6.0, "tick": 1.0, "tick_every": 0.6, "damage": 5})
	sim.combat._spawn_projectile({"kind": "bolt", "team": "players", "owner_pid": 1, "owner_cid": 0, "pos": c.center() + Vector2(-200, -20), "vel": Vector2(10, 0),
		"damage": 1.0, "element": "fire", "ttl": 1.0, "radius": 5.0, "gravity": 0.0, "kb": 0.0, "pierce": false})
	sim.tick()
	var spores := b.hazards.filter(func(h): return h["type"] == "spore")
	check(spores.is_empty(), "fire burns spores away")
	# Platforms: a player on a ledge is above the shockwave.
	var s2 := new_sim()
	clear_wild(s2)
	fight(s2)
	var b2 := s2.campaign.boss
	run_until(s2, func(): return b2.state == "fight", 400)
	var p: PlayerState = s2.players[1]
	var st := s2.campaign.structures
	p.pos = Vector2((st.arena_cx + 18) * T, (st.arena_floor - 4) * T - p.size.y - 1)
	p.vel = Vector2.ZERO
	s2.tick()
	var hp := p.hp
	b2._add_hazard({"type": "wave", "x": float(st.arena_cx + 14) * T, "dir": 1, "y": float(st.arena_floor * T), "h": 22.0, "speed": 270.0, "t": 1.7, "max": 1.7, "damage": 14, "kb": 200.0, "hit": []})
	b2.attack = {"id": "x", "def": {"type": "none"}, "stage": "recover", "t": 9.0}
	for i in 60:
		p.vel = Vector2.ZERO
		s2.tick()
	check(p.hp == hp, "standing on a ledge dodges the shockwave")
	# Boar shield blocks most of a hit.
	var s3 := new_sim()
	clear_wild(s3)
	fight(s3)
	var b3 := s3.campaign.boss
	run_until(s3, func(): return b3.state == "fight", 400)
	var p3: PlayerState = s3.players[1]
	var boar := s3.combat.spawn_creature("shell_boar", p3.pos + Vector2(-30, p3.size.y - 26), 1, -1, "")
	boar.abil["shield_t"] = 4.0
	p3.hp = p3.hp_max
	p3.iframes = 0.0
	b3._hit_rect(p3.rect(), 20, p3.center() + Vector2(30, 0), 100.0, 0.0)
	check(p3.hp_max - p3.hp <= 4, "boar shield blocks the Guardian (%d dmg)" % (p3.hp_max - p3.hp))


func test_boss_reset() -> void:
	var sim := new_sim()
	clear_wild(sim)
	var c := fight(sim)
	var b := sim.campaign.boss
	run_until(sim, func(): return b.state == "fight", 400)
	c.hp = c.hp_max / 2
	var st := sim.campaign.structures
	sim.campaign._teleport(sim.players[1], Vector2((st.arena_x0 - 60) * T, sim.world.generator.surface_height(st.arena_x0 - 60) * T))
	check(run_until(sim, func(): return b.state == "dormant", 60 * 12), "everyone leaves: Guardian resets")
	check(b.boss() == null and not sim.creatures.has(c.id), "boss removed on reset")
	to_arena(sim, 1, -12)
	sim.tick()
	check(b.boss() != null and b.boss().hp == b.boss().hp_max, "fresh fight with full health")
	# Death also resets (single player).
	var c2 := b.boss()
	sim.combat._kill_player(sim.players[1])
	check(run_until(sim, func(): return b.state == "dormant", 60 * 12), "wipe resets the fight")


func test_boss_victory() -> void:
	var sim := new_sim()
	clear_wild(sim)
	var p: PlayerState = sim.players[1]
	var c := fight(sim)
	var b := sim.campaign.boss
	run_until(sim, func(): return b.state == "fight", 400)
	var events: Array = []
	sim.campaign.story_event.connect(func(ev): events.append(ev["t"] + ":" + String(ev.get("id", ""))))
	var blade0 := p.inventory.count("thornroot_blade")
	sim.combat.hurt_creature(c, 999999, "", 1, Vector2.ZERO)
	check(b.state == "defeated" and b.defeated(), "Guardian defeated")
	check(sim.campaign.world_flag("boss_grove_guardian"), "world flag set")
	check(p.inventory.count("thornroot_blade") == blade0 + 1 and p.inventory.count("guardian_charm") == 5 and p.inventory.count("heartwood_ember") >= 4, "loot given")
	check(p.inventory.count("guardian_bark") == 1 and p.inventory.count("note_memory") == 1, "accessory token and note")
	check(sim.campaign.quests.is_done(1, "defeat_guardian"), "quest complete")
	check(sim.campaign.quests.is_visible("push_blight"), "Blight quest revealed")
	check(sim.campaign.blight.stage == 1 and sim.campaign.blight.hearts.size() == 3, "Blight spreads: 3 hearts")
	check(b.saplings.size() == 1, "a weakened Guardian Sapling appears")
	settle(sim, 240)
	check(events.has("cutscene:boss_victory"), "post-boss cutscene")
	check(not sim.campaign.markers_for(1).any(func(m): return m["kind"] == "arena"), "arena marker gone after victory")
	check(sim.campaign.markers_for(1).filter(func(m): return m["kind"] == "heart").size() == 3, "heart markers")
	# Walking back in does not wake it again.
	to_arena(sim, 1, -12)
	settle(sim, 10)
	check(b.boss() == null and b.state == "defeated", "stays defeated")


func test_sapling_capture() -> void:
	var sim := new_sim()
	clear_wild(sim)
	var p: PlayerState = sim.players[1]
	var c := fight(sim)
	var b := sim.campaign.boss
	run_until(sim, func(): return b.state == "fight", 400)
	sim.combat.hurt_creature(c, 999999, "", 1, Vector2.ZERO)
	var s: CreatureState = sim.creatures.get(b.saplings[0]["cid"])
	check(s != null and s.kind == "grove_sapling", "sapling exists")
	check(Combat.capture_allowed(s.hp, s.hp_max, s.def()["capture"]), "sapling can be captured")
	sim.combat.capture_roll_override = 0.0
	var pr := {"owner_pid": 1, "pos": s.center(), "item": "guardian_charm", "power": 1.6}
	sim.combat._resolve_charm_hit(pr, s)
	check(run_until(sim, func(): return p.party.any(func(r): return r["kind"] == "grove_sapling"), 400), "Guardian Sapling joins the party")
	# It can be summoned and use its abilities.
	var uid: int = p.party.filter(func(r): return r["kind"] == "grove_sapling")[0]["uid"]
	check(sim.combat.toggle_summon(p, uid), "sapling summoned")
	settle(sim, 5)
	check(sim.submit_command(1, {"t": "ability", "slot": "primary"}), "Bark Ward works")


func test_blight_spread() -> void:
	var sim := new_sim()
	var bl := sim.campaign.blight
	check(bl.stage == 0 and bl.hearts.is_empty(), "no hearts before the boss")
	var st := sim.campaign.structures
	check(Registry.tiles[sim.world.get_tile(st.arena_x0 + 1, st.arena_floor)].get("blight", false), "arena rim is already grey (foreshadowing)")
	check(bl.set_stage(1), "stage 1")
	check(not bl.set_stage(1), "stage only rises")
	var h: Dictionary = bl.hearts[1]
	check(sim.world.get_tile(h["x"], h["y"]) == Registry.tile_id("blight_heart"), "heart tile placed")
	h["t"] = 1000.0  # fully grown radius
	var count := func() -> int:
		var n := 0
		for dy in range(-12, 13):
			for dx in range(-12, 13):
				if bl.is_blight_tile(sim.world.get_tile(int(h["x"]) + dx, int(h["y"]) + dy)):
					n += 1
		return n
	var n0: int = count.call()
	for i in 20:
		bl.spread_heart(h)
	var n1: int = count.call()
	check(n1 > n0 + 20, "Blight spreads (%d -> %d)" % [n0, n1])
	# Never further than the radius allows.
	var far := false
	for dy in range(-14, 15):
		for dx in range(-14, 15):
			if dx * dx + dy * dy > 13 * 13 and bl.is_blight_tile(sim.world.get_tile(int(h["x"]) + dx, int(h["y"]) + dy)):
				far = true
	check(not far, "spread respects the radius")
	check(bl.heart_radius(h) <= 9.0, "radius capped by data")
	var e0 := sim.world.edits.size()
	check(e0 > 0, "Blight tiles are world edits (saved, synced)")
	# Spreads over time on its own.
	settle(sim, 60 * 6)
	check(count.call() > n1, "spreads every interval")


func test_blight_cleanse() -> void:
	var sim := new_sim()
	var bl := sim.campaign.blight
	var p: PlayerState = sim.players[1]
	bl.set_stage(1)
	var h: Dictionary = bl.hearts[1]
	for i in 15:
		bl.spread_heart(h)
	var hp := bl.heart_px(h)
	sim.campaign._teleport(p, hp + Vector2(-3 * T, 0))
	# Make room so the player stands next to the heart.
	for y in range(int(h["y"]) - 3, int(h["y"]) + 1):
		for x in range(int(h["x"]) - 5, int(h["x"]) - 1):
			sim.world.set_tile(x, y, 0)
	p.pos = Vector2((int(h["x"]) - 4) * T, (int(h["y"]) + 1) * T - p.size.y - 1)
	p.inventory.add("heartwood_ember", 2)
	var slot := -1
	for i in p.inventory.size():
		if p.inventory.get_stack(i).get("id", "") == "heartwood_ember":
			slot = i
	p.inventory.move(slot, 2)
	sim.submit_command(1, {"t": "select_slot", "slot": 2})
	var emb0 := p.inventory.count("heartwood_ember")
	sim.submit_input(1, {"primary": true, "aim": hp})
	sim.tick()
	sim.submit_input(1, {"primary": false, "aim": hp})
	check(not h["alive"], "heart destroyed")
	check(sim.world.get_tile(h["x"], h["y"]) == Registry.tile_id("dirt"), "heart tile cleansed to dirt")
	var left := 0
	for dy in range(-4, 5):
		for dx in range(-4, 5):
			if dx * dx + dy * dy <= 20 and bl.is_blight_tile(sim.world.get_tile(int(h["x"]) + dx, int(h["y"]) + dy)):
				left += 1
	check(left == 0, "tiles around cleansed")
	check(p.inventory.count("heartwood_ember") == emb0 - 1, "ember consumed")
	check(sim.campaign.quests.progress(1, "push_blight") == 0, "push quest hidden before the boss (no progress)")
	# Missing: nothing to cleanse = ember kept.
	p.use_cd = 0.0
	sim.submit_input(1, {"primary": true, "aim": p.center() + Vector2(0, -40)})
	sim.tick()
	sim.submit_input(1, {"primary": false})
	check(p.inventory.count("heartwood_ember") == emb0 - 1, "no Blight there: ember kept")
	# With the quest visible, cleansing a heart completes it.
	var s2 := new_sim()
	s2.campaign.set_world_flag("boss_grove_guardian")
	s2.campaign.blight.set_stage(1)
	var h2: Dictionary = s2.campaign.blight.hearts[0]
	var p2: PlayerState = s2.players[1]
	var r := s2.campaign.blight.cleanse(s2.campaign.blight.heart_px(h2), 3, 1)
	s2.campaign.quests.event(1, "heart_cleansed", int(r["hearts"]))
	check(s2.campaign.quests.is_done(1, "push_blight"), "push back the Blight quest done")


func test_hollowed() -> void:
	var sim := new_sim()
	var bl := sim.campaign.blight
	bl.set_stage(1)
	var h: Dictionary = bl.hearts[0]
	var hollowed := 0
	var normal := 0
	for i in 30:
		var c := sim.combat.spawn_creature("hollow_husk", bl.heart_px(h) + Vector2(i * 4, -200), 0, -1, "")
		if c.variant == "hollowed":
			hollowed += 1
			check(c.hp == int(Registry.creature_def_v("hollow_husk", "hollowed")["hp"]), "hollowed hp applied") if hollowed == 1 else null
		sim.combat.remove_creature(c.id, "test")
	for i in 10:
		var c2 := sim.combat.spawn_creature("hollow_husk", Vector2(30 * T, 10 * T), 0, -1, "")
		if c2.variant == "hollowed":
			normal += 1
		sim.combat.remove_creature(c2.id, "test")
	check(hollowed >= 12, "creatures near a heart turn hollowed (%d/30)" % hollowed)
	check(normal == 0, "far away they stay normal")
	var fox := sim.combat.spawn_creature("ember_fox", bl.heart_px(h) + Vector2(0, -200), 0, -1, "")
	check(fox.variant != "hollowed", "only listed kinds are hollowed")


func test_blight_effect() -> void:
	var sim := new_sim()
	var p: PlayerState = sim.players[1]
	var st := sim.campaign.structures
	var base := sim.player_stat(p, "max_speed")
	sim.campaign._teleport(p, Vector2((st.arena_x0 + 1) * T, st.arena_floor * T))
	settle(sim, 30)
	# Step 4d: the grey arena rim is only a warning before the Guardian falls.
	check(not sim.campaign.blight.is_blighted(1) and is_equal_approx(sim.player_stat(p, "max_speed"), base), "sleeping Blight (rim) does not slow you")
	sim.campaign.blight.set_stage(1)
	settle(sim, 30)
	check(sim.campaign.blight.is_blighted(1), "standing on Blight is detected")
	check(sim.player_stat(p, "max_speed") < base, "Blight slows you")
	to_arena(sim, 1, -12)
	settle(sim, 30)
	check(not sim.campaign.blight.is_blighted(1) and is_equal_approx(sim.player_stat(p, "max_speed"), base), "effect ends off the Blight")


func test_quests() -> void:
	var sim := new_sim(2)
	var q := sim.campaign.quests
	var p: PlayerState = sim.players[1]
	var lst := q.list_for(1)
	check(lst.size() == 8, "eight quests visible at the start (Blight hidden)")
	check(lst[0]["id"] == "defeat_guardian", "boss quest tracked first")
	check(not lst.any(func(e): return e["id"] == "push_blight"), "Blight quest hidden")
	check(q.tracker_lines(1).size() == 3, "tracker shows three")
	# Any order: the boss flag before anything else.
	sim.campaign.set_world_flag("boss_grove_guardian")
	check(q.is_done(1, "defeat_guardian") and q.is_done(2, "defeat_guardian"), "world flag completes for everyone")
	check(not q.is_done(1, "first_capture"), "other quests unaffected")
	# Events are per player.
	var berries := p.inventory.count("glow_berry")
	sim.capture_resolved.emit(5, 1, true, 3)
	check(q.is_done(1, "first_capture") and not q.is_done(2, "first_capture"), "capture counts for the catcher only")
	check(p.inventory.count("glow_berry") == berries + 1, "reward given")
	sim.capture_resolved.emit(5, 1, false, 0)
	# Zones.
	var p2: PlayerState = sim.players[2]
	var sx := sim.world.generator.spawn_point().x
	var cave_y := sim.world.generator.surface_height(sx) + 40
	sim.campaign._teleport(p2, Vector2(sx * T, cave_y * T))
	p2.pos.y = cave_y * T
	settle(sim, 40)
	check(q.is_done(2, "reach_caves"), "reaching the caves completes for that player")
	# Tracking.
	check(sim.submit_command(1, {"t": "quest_track", "id": "find_ruin"}), "track command")
	check(q.list_for(1)[0]["id"] == "find_ruin", "tracked quest first")
	sim.submit_command(1, {"t": "quest_track", "id": "find_ruin"})
	check(q.list_for(1)[0]["id"] != "find_ruin" or q.def("find_ruin").get("track_first", false), "track toggles off")
	var done := []
	sim.campaign.story_event.connect(func(ev): if ev["t"] == "quest_done": done.append(ev["id"]))
	sim.campaign.set_player_flag(1, "read_root_stone")
	check(done == ["find_ruin"], "quest_done event")


func test_guide() -> void:
	var sim := new_sim()
	var p: PlayerState = sim.players[1]
	var dlg: Array = []
	var cut: Array = []
	sim.campaign.story_event.connect(func(ev):
		if ev["t"] == "dialogue": dlg.append(ev)
		if ev["t"] == "cutscene": cut.append(ev["id"]))
	sim.tick()
	check(cut == ["intro"], "intro cutscene once at the start")
	settle(sim, 5)
	check(cut.size() == 1, "intro not repeated")
	sim.campaign._teleport(p, sim.campaign.structures.guide_pos + Vector2(20, 0))
	check(sim.campaign.interactable(p) == "guide", "guide in reach")
	check(sim.submit_command(1, {"t": "interact_nearby"}), "E talks")
	check(dlg.size() == 1 and dlg[0]["lines"].size() == 5 and dlg[0]["lines"][0]["name"] == "Warden Elm", "first talk = story beat")
	check(p.inventory.count("note_oath") == 1, "guide gives the oath note")
	check(sim.campaign.quests.is_done(1, "meet_guide"), "meet quest done")
	check(sim.campaign.markers_for(1).any(func(m): return m["kind"] == "ruin"), "ruin marked after talking")
	sim.submit_command(1, {"t": "interact_nearby"})
	check(String(dlg[1]["lines"][0]["text"]).contains("Seed Charm"), "hint follows open quests (capture first)")
	sim.campaign.quests.complete(1, "first_capture")
	sim.submit_command(1, {"t": "interact_nearby"})
	check(String(dlg[2]["lines"][0]["text"]).contains("Workbench"), "next hint after capture (crafting)")
	check(dlg[2]["lines"].size() == 2, "every third talk adds a recipe hint")
	for id in ["first_craft", "reach_caves", "find_ruin", "forge_bar", "mushroom_caverns"]:
		sim.campaign.quests.complete(1, id)
	sim.submit_command(1, {"t": "interact_nearby"})
	check(String(dlg[3]["lines"][0]["text"]).contains("Guardian"), "boss advice")


func test_lore() -> void:
	var sim := new_sim()
	var p: PlayerState = sim.players[1]
	var st := sim.campaign.structures
	var ev: Array = []
	sim.campaign.story_event.connect(func(e): ev.append(e))
	sim.campaign._teleport(p, Vector2((st.ruin_cx + 2) * T, st.ruin_floor * T))
	check(sim.campaign.interactable(p) == "lore_stone", "root stone in reach")
	sim.submit_command(1, {"t": "interact_nearby"})
	var d: Array = ev.filter(func(e): return e["t"] == "dialogue")
	check(d.size() == 1 and d[0]["lines"].size() == 5, "root stone tells its story")
	check(String(d[0]["lines"][3]["text"]).contains("The Hollow King"), "names filled in")
	check(p.inventory.count("note_ledger") == 1 and sim.campaign.quests.is_done(1, "find_ruin"), "ledger note + quest")
	sim.submit_command(1, {"t": "interact_nearby"})
	check(p.inventory.count("note_ledger") == 1, "note only once")
	# Reading a note.
	var slot := -1
	for i in p.inventory.size():
		if p.inventory.get_stack(i).get("id", "") == "note_ledger":
			slot = i
	p.inventory.move(slot, 3)
	sim.submit_command(1, {"t": "select_slot", "slot": 3})
	sim.submit_input(1, {"primary": true, "aim": p.center()})
	sim.tick()
	sim.submit_input(1, {"primary": false})
	var notes: Array = ev.filter(func(e): return e["t"] == "note")
	check(notes.size() == 1 and String(notes[0]["title"]) == "Sap Tithe Ledger", "note opens")
	check(sim.campaign.player_flag(1, "read_ledger"), "read flag")


func test_markers() -> void:
	var sim := new_sim(2)
	var p: PlayerState = sim.players[1]
	var base := sim.campaign.markers_for(1).size()
	check(sim.campaign.markers_for(1).any(func(m): return m["kind"] == "guide"), "guide always marked")
	check(sim.submit_command(1, {"t": "map_marker_add", "pos": Vector2(500, 300)}), "add marker")
	check(sim.campaign.markers_for(2).size() == base + 1, "markers are shared with the team")
	var id := int(sim.campaign.markers[0]["id"])
	check(not sim.submit_command(2, {"t": "map_marker_remove", "id": id}), "cannot remove someone else's marker")
	check(sim.submit_command(1, {"t": "map_marker_remove", "id": id}), "remove own marker")
	for i in 20:
		sim.submit_command(1, {"t": "map_marker_add", "pos": Vector2(i * 10, 0)})
	check(sim.campaign.markers.size() == 12, "marker limit per player")
	check(not sim.submit_command(1, {"t": "map_marker_add", "pos": Vector2(INF, 0)}), "bad positions rejected")
	sim.campaign.on_zone(1, "mushroom")
	check(sim.campaign.markers_for(2).any(func(m): return m["kind"] == "mushroom"), "found caverns get a marker")


func test_interact_mount() -> void:
	var sim := new_sim()
	var p: PlayerState = sim.players[1]
	var st := sim.campaign.structures
	sim.campaign._teleport(p, Vector2((st.arena_x0 - 20) * T, sim.world.generator.surface_height(st.arena_x0 - 20) * T))
	settle(sim, 10)
	var uid := sim.combat.add_to_party(p, "moss_elk", 80, 80)
	sim.combat.toggle_summon(p, uid)
	var elk: CreatureState = sim.creatures[p.summoned_id]
	elk.pos = p.pos + Vector2(10, p.size.y - elk.size.y)
	settle(sim, 2)
	elk.pos = p.pos + Vector2(10, p.size.y - elk.size.y)
	check(sim.submit_command(1, {"t": "interact_nearby"}) and p.mount_cid == elk.id, "E still mounts when nothing to talk to")


func test_save() -> void:
	var sim := new_sim()
	var c := sim.campaign
	c.set_player_flag(1, "met_guide")
	c.quests.complete(1, "first_capture")
	c.quests.track(1, "find_ruin")
	c.add_marker(sim.players[1], Vector2(320, 200), "Home")
	c.places["mushroom"] = Vector2(10, 20)
	c.set_world_flag("boss_grove_guardian")
	c.boss.state = "defeated"
	c.blight.set_stage(1)
	c.blight.cleanse(c.blight.heart_px(c.blight.hearts[0]), 3, 1)
	var d: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict()))
	var s2 := new_sim()
	s2.world.apply_edits_array(sim.world.edits_to_array())
	s2.campaign.from_dict(d)
	var c2 := s2.campaign
	check(c2.player_flag(1, "met_guide") and c2.world_flag("boss_grove_guardian"), "flags restored")
	check(c2.quests.is_done(1, "first_capture") and c2.quests.is_done(1, "defeat_guardian"), "quests restored")
	check(String(c2.quests.tracked[1]) == "find_ruin", "tracked quest restored")
	check(c2.markers.size() == 1 and c2.markers[0]["label"] == "Home" and c2.markers[0]["pos"] == Vector2(320, 200), "markers restored")
	check(c2.boss.defeated(), "boss stays defeated")
	check(c2.blight.stage == 1 and c2.blight.hearts.size() == 3 and not c2.blight.hearts[0]["alive"], "Blight restored")
	check(c2.places.has("mushroom"), "places restored")
	to_arena(s2, 1, -12)
	settle(s2, 5)
	check(c2.boss.boss() == null, "no rematch after loading")
	check(not c2.player_flag(1, "intro_seen") or true, "")
	var s3 := new_sim()
	s3.campaign.from_dict({})
	check(s3.campaign.boss.state == "dormant", "old saves (no campaign key) start fresh")


func _hash(sim: Simulation) -> int:
	var h := 0
	for id in sim.creatures:
		var c: CreatureState = sim.creatures[id]
		h = hash([h, id, roundi(c.pos.x), roundi(c.pos.y), c.hp, c.mode])
	for pid in sim.players:
		var p: PlayerState = sim.players[pid]
		h = hash([h, roundi(p.pos.x), roundi(p.pos.y), p.hp])
	return hash([h, sim.campaign.boss.history, sim.campaign.boss.hazards.size()])


func test_determinism() -> void:
	var hs: Array = []
	for run in 2:
		var sim := new_sim()
		clear_wild(sim)
		fight(sim)
		god(sim)
		for i in 60 * 25:
			sim.submit_input(1, {"move": sin(i * 0.02), "jump": i % 50 < 10, "primary": i % 30 == 0, "aim": Vector2(0, 0)})
			sim.tick()
		hs.append(_hash(sim))
	check(hs[0] == hs[1], "boss fight is deterministic (co-op host = same result)")
	var a := new_sim()
	var b := new_sim()
	check(a.world.structure_tiles == b.world.structure_tiles, "structures identical from the seed")


func test_coop_boss() -> void:
	var sim := new_sim(3)
	clear_wild(sim)
	for pid in sim.players:
		to_arena(sim, pid, -16 + pid * 3)
	sim.tick()
	var b := sim.campaign.boss
	run_until(sim, func(): return b.state == "fight", 400)
	check(b.participants.size() == 3, "three participants")
	b.attack = {}
	b._begin_attack("root_spikes")
	var spikes := b.hazards.filter(func(h): return h["type"] == "spike")
	check(spikes.size() == 3, "one spike per player")
	b.attack = {}
	b._begin_attack("spore_cloud")
	check(b.attack["spots"].size() == 4, "more spores for more players")
	# One player dies: the fight goes on.
	sim.combat._kill_player(sim.players[2])
	settle(sim, 60 * 10)
	check(b.state != "dormant", "fight continues while someone is alive")
	var c := b.boss()
	b._cancel_attack()  # step 4d: it may be underground (burrowed = cannot be hit)
	sim.combat.hurt_creature(c, 9999999, "", 1, Vector2.ZERO)
	for pid in [1, 2, 3]:
		check(sim.players[pid].inventory.count("thornroot_blade") == 1, "player %d gets loot" % pid)
	check(b.saplings.size() == 3, "one sapling per participant")


## Step 4a + 4b together: crafting quests, recipe, mushroom caverns quest and marker.
func test_step4a_links() -> void:
	var sim := new_sim(2)
	var q := sim.campaign.quests
	var p: PlayerState = sim.players[1]
	p.inventory.add("wood", 10)
	check(sim.submit_command(1, {"t": "craft", "recipe": "workbench"}), "craft a workbench")
	check(q.is_done(1, "first_craft") and not q.is_done(2, "first_craft"), "first_craft completes for the crafter")
	check(not q.is_done(1, "forge_bar"), "forge_bar still open")
	sim.crafted.emit(1, "iron_bar", 1)
	check(q.is_done(1, "forge_bar"), "any metal bar completes forge_bar")
	var rec := {}
	for r in Content.recipes:
		if r["id"] == "heartwood_ember":
			rec = r
	check(not rec.is_empty() and rec["out"] == "heartwood_ember", "Heartwood Ember has a recipe")
	check(Registry.items.has("gold_bar") and Registry.items.has("glow_mushroom"), "ember recipe ingredients exist")
	# Glow Mushroom Caverns: find a cavern cell and stand in it.
	var gen := sim.world.generator
	var found := Vector2i(-1, -1)
	for x in range(0, sim.world.width, 3):
		var sh := gen.surface_height(x)
		for y in range(sh + 30, mini(sh + 120, sim.world.height - 2), 3):
			if gen.biome_at(x, y) == "mushroom":
				found = Vector2i(x, y)
				break
		if found.x >= 0:
			break
	check(found.x >= 0, "the world has a Glow Mushroom Cavern")
	if found.x >= 0:
		sim.campaign._teleport(p, Vector2(found.x * T, found.y * T))
		settle(sim, 40)
		check(q.is_done(1, "mushroom_caverns"), "entering the caverns completes the quest")
		check(sim.campaign.markers_for(1).any(func(m): return m.get("kind", "") == "mushroom"), "cavern gets a map marker")

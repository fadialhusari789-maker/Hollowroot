extends Node
## Dev tool: screenshots of step 4b (intro, guide, quest log, map, ruin, every boss
## attack telegraph, phases, victory, Blight).
## xvfb-run -a godot --path . --rendering-driver opengl3 res://tools/story_shots.tscn -- --out=/tmp/sshots --no-save --new

var main: Node
var out := "/tmp/sshots"
var frame := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://game/main.tscn").instantiate()
	add_child(main)


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("shot ", name)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _process(_d: float) -> void:
	frame += 1
	if frame == 5:
		_run()


func _ticks(sim: Simulation, n: int) -> void:
	for i in n:
		sim.tick()


func _look(at: Vector2) -> void:
	main.camera.position = at
	main._cam_pos = at
	await _frames(4)


func _run() -> void:
	var sim: Simulation = main.sim
	var p: PlayerState = sim.players[1]
	var c: Campaign = sim.campaign
	var sh: StoryHud = main.story_hud
	main.paused = true
	main.hud.hint_time = 0.0
	sim.time_of_day = 0.35
	_ticks(sim, 3)
	await _look(p.center())
	sh._typed = 999.0
	await _shot("s01_intro_cutscene")
	sh.close_all()
	# Guide.
	c._teleport(p, c.structures.guide_pos + Vector2(30, 0))
	_ticks(sim, 30)
	await _look(p.center() + Vector2(-10, -20))
	await _shot("s02_guide_prompt")
	sim.submit_command(1, {"t": "interact_nearby"})
	sh._typed = 999.0
	await _frames(2)
	await _shot("s03_guide_talk")
	sh.close_all()
	sh.toggle_log()
	await _frames(2)
	await _shot("s04_quest_log")
	sh.close_all()
	sh.toggle_map()
	for i in 80:
		sh._update_map_image()
	await _frames(2)
	await _shot("s05_world_map")
	sh.close_all()
	# Ruin.
	sim.submit_command(1, {"t": "debug_ruin_tp"})
	_ticks(sim, 30)
	await _look(p.center() + Vector2(-60, -20))
	await _frames(6)
	await _shot("s06_ruin_root_stone")
	# Arena asleep.
	sim.submit_command(1, {"t": "debug_boss_tp"})
	p.pos.x -= 6 * 16
	_ticks(sim, 30)
	for id in sim.creatures.keys():
		if sim.creatures[id].owner_pid == 0:
			sim.combat.remove_creature(id, "shot")
	main.zoom = 1.6
	main.camera.zoom = Vector2(1.6, 1.6)
	await _look(c.structures.arena_center_px() + Vector2(-60, -80))
	await _frames(6)
	await _shot("s07_arena_asleep")
	# Fight.
	c.boss.start_fight()
	_ticks(sim, 30)
	await _look(c.structures.arena_center_px() + Vector2(-60, -80))
	await _shot("s08_awaken")
	_ticks(sim, 140)
	p.hp_max = 99999
	p.hp = 99999
	var b := c.boss
	var to_shoot := ["root_slam", "root_spikes", "vine_sweep", "spore_cloud", "summon", "seed_volley"]
	for id in to_shoot:
		b.attack = {}
		b.hazards = []
		b._begin_attack(id)
		_ticks(sim, int(float(b.attack["windup"]) * 60.0 * 0.6))
		await _look(c.structures.arena_center_px() + Vector2(-60, -80))
		await _shot("s09_%s_telegraph" % id)
		_ticks(sim, int(float(b.attack["windup"]) * 60.0 * 0.45) + 6)
		p.hp = 99999
		await _look(c.structures.arena_center_px() + Vector2(-60, -80))
		await _shot("s10_%s_hit" % id)
	# Phase 3 + eruption + exposed.
	var bc := b.boss()
	bc.hp = roundi(bc.hp_max * 0.3)
	b.phase = 1
	b.attack = {}
	_ticks(sim, 2)
	_ticks(sim, 100)
	b.attack = {}
	b.hazards = []
	b._begin_attack("root_eruption")
	_ticks(sim, 50)
	await _look(c.structures.arena_center_px() + Vector2(-60, -80))
	await _shot("s11_phase3_eruption")
	for i in 600:
		sim.tick()
		p.hp = 99999
		if b.exposed_t > 1.0:
			break
	await _look(c.structures.arena_center_px() + Vector2(-60, -80))
	await _shot("s12_exposed")
	sim.combat.hurt_creature(bc, 999999, "", 1, Vector2.ZERO)
	_ticks(sim, 20)
	await _look(c.structures.arena_center_px() + Vector2(-60, -80))
	await _shot("s13_victory")
	_ticks(sim, 240)
	sh._typed = 999.0
	await _frames(2)
	await _shot("s14_king_cutscene")
	sh.close_all()
	# Blight after the boss.
	sim.submit_command(1, {"t": "debug_blight"})
	var h: Dictionary = c.blight.hearts[0]
	for i in 30:
		c.blight.spread_heart(h)
	c._teleport(p, c.blight.heart_px(h) + Vector2(-5 * 16, -5 * 16))
	_ticks(sim, 30)
	main.zoom = 2.2
	main.camera.zoom = Vector2(2.2, 2.2)
	await _look(c.blight.heart_px(h))
	await _frames(6)
	await _shot("s15_blight_heart")
	get_tree().quit()

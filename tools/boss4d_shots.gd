extends Node
## Dev tool: screenshots of step 4d (giant phasing Guardian: hover, slam from above,
## burrow rumble + column, ram lane, inside a wall; the new Blight look).
## xvfb-run -a godot --path . --rendering-driver opengl3 res://tools/boss4d_shots.tscn -- --out=/tmp/b4d --no-save --new

var main: Node
var out := "/tmp/b4d"
var frame := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://game/main.tscn").instantiate()
	add_child(main)


func _shot(name: String) -> void:
	var sim: Simulation = main.sim
	var bc = sim.campaign.boss.boss()
	print(name, " cam ", main.camera.position, " player ", sim.players[1].center(), " dead ", sim.players[1].dead, " boss ", bc.center() if bc != null else Vector2.ZERO, " hidden ", bc.abil.has("hidden") if bc != null else false, " atk ", sim.campaign.boss.attack.get("id", ""))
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
	var p: PlayerState = sim.players[1]
	for i in n:
		sim.tick()
		p.hp = 99999


func _look(at: Vector2) -> void:
	for pid in main.player_views:
		main.player_views[pid].sync_to_state(0.0)  # main is paused: views don't follow by themselves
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
	sh.close_all()
	sim.submit_command(1, {"t": "debug_boss_tp"})
	p.hp_max = 99999
	_ticks(sim, 30)
	for id in sim.creatures.keys():
		if sim.creatures[id].owner_pid == 0:
			sim.combat.remove_creature(id, "shot")
	main.zoom = 1.3
	main.camera.zoom = Vector2(1.3, 1.3)
	var ac := c.structures.arena_center_px()
	await _look(ac + Vector2(0, -120))
	await _frames(6)
	await _shot("d01_arena_asleep")
	var b := c.boss
	b.start_fight()
	_ticks(sim, 160)
	b.attack = {}
	b.hazards = []
	b.next_attack_t = 3.0
	c._teleport(p, ac + Vector2(-14 * 16, 0))
	_ticks(sim, 120)
	await _look(ac + Vector2(-80, -120))
	await _shot("d02_hover_size")
	# Slam from above.
	b.attack = {}
	b.hazards = []
	b._begin_attack("root_slam")
	_ticks(sim, int(float(b.attack["windup"]) * 60.0 * 0.8))
	await _look(p.center() + Vector2(0, -120))
	await _shot("d03_slam_rising")
	for i in 120:
		sim.tick()
		p.hp = 99999
		if b.attack.get("stage", "") == "recover":
			break
	await _look(p.center() + Vector2(0, -100))
	await _shot("d04_slam_landed")
	# Burrow.
	b.attack = {}
	b.hazards = []
	b.exposed_t = 0.0
	b._begin_attack("burrow")
	for i in 200:
		sim.tick()
		p.hp = 99999
		if b.attack.get("sub", "") == "track" and float(b.attack["sub_t"]) < 0.6:
			break
	await _look(p.center() + Vector2(0, -60))
	await _shot("d05_burrow_rumble")
	for i in 200:
		sim.tick()
		p.hp = 99999
		if b.attack.get("sub", "") == "lock":
			break
	_ticks(sim, 20)
	await _look(p.center() + Vector2(0, -80))
	await _shot("d06_burrow_column")
	for i in 200:
		sim.tick()
		p.hp = 99999
		if b.attack.get("sub", "") == "rise":
			break
	_ticks(sim, 8)
	await _look(p.center() + Vector2(0, -100))
	await _shot("d07_burrow_emerge")
	_ticks(sim, 140)
	# Ram through a wall.
	b.attack = {}
	b.hazards = []
	b.exposed_t = 0.0
	var bc := b.boss()
	c._teleport(p, ac + Vector2(26 * 16, 0))
	var mid := int(ac.x / 16) + 6
	for y in range(c.structures.arena_floor - 22, c.structures.arena_floor):
		for x in range(mid, mid + 3):
			sim.world.set_tile(x, y, Registry.tile_id("stone"))
	bc.pos = ac + Vector2(-12 * 16, -bc.size.y - 10)
	bc.vel = Vector2.ZERO
	b._begin_attack("charge")
	_ticks(sim, int(float(b.attack["windup"]) * 60.0 * 0.7))
	await _look(ac + Vector2(100, -120))
	await _shot("d08_charge_lane")
	for i in 60:
		sim.tick()
		p.hp = 99999
		if b.attack.get("stage", "") == "active" and bc.center().x > float(mid) * 16.0 + 10.0:
			break
	await _look(ac + Vector2(100, -120))
	await _shot("d09_charge_through_wall")
	_ticks(sim, 120)
	# Blight after the boss.
	b.reset_fight()
	b.state = "defeated"
	sim.time_of_day = 0.5
	sim.submit_command(1, {"t": "debug_blight"})
	var h: Dictionary = c.blight.hearts[0]
	for i in 30:
		c.blight.spread_heart(h)
	# Dig a little room so the heart is lit and in view.
	var hx := int(h["x"])
	var hy := int(h["y"])
	for y in range(hy - 4, hy - 1):
		for x in range(hx - 8, hx + 3):
			sim.world.set_tile(x, y, 0)
	sim.world.set_tile(hx - 7, hy - 3, Registry.tile_id("torch"))
	c._teleport(p, Vector2((hx - 4) * 16, (hy - 1) * 16))
	_ticks(sim, 30)
	main.zoom = 2.2
	main.camera.zoom = Vector2(2.2, 2.2)
	await _look(c.blight.heart_px(h))
	await _frames(6)
	await _shot("d10_blight_heart")
	get_tree().quit()

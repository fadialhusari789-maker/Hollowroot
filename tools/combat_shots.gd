extends Node
## Dev tool: plays a scripted combat + capture scenario in the real scene and saves
## screenshots. xvfb-run -a godot --path . --rendering-driver opengl3 res://tools/combat_shots.tscn -- --out=/tmp/cshots

var main: Node
var out := "/tmp/cshots"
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


func _physics(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _process(_d: float) -> void:
	frame += 1
	if frame == 5:
		_run()


func _inp(sim: Simulation, move := 0.0, primary := false, aim := Vector2.ZERO) -> void:
	sim.submit_input(1, {"move": move, "jump": false, "primary": primary, "secondary": false, "aim": aim})


func _run() -> void:
	var sim: Simulation = main.sim
	var p: PlayerState = sim.players[1]
	main.paused = true  # we drive the simulation ourselves
	main.hud.hint_time = 0.0
	for id in sim.creatures.keys():
		sim.combat.remove_creature(id, "shot")
	for i in 30:
		sim.tick()
	var fox := sim.combat.spawn_creature("ember_fox", p.pos + Vector2(110, 0))
	var slime := sim.combat.spawn_creature("slime", p.pos + Vector2(-90, 0))
	for i in 20:
		sim.tick()
	await _shot("c01_wild")
	# melee the slime
	sim.submit_command(1, {"t": "select_slot", "slot": 3})
	_inp(sim, 0.0, true, slime.center())
	for i in 14:
		sim.tick()
	await _physics(1)
	await _shot("c02_swing")
	_inp(sim)
	for i in 40:
		sim.tick()
	# fire bolt at the fox until capturable
	sim.submit_command(1, {"t": "select_slot", "slot": 4})
	_inp(sim, 0.0, true, fox.center())
	for i in 4:
		sim.tick()
	await _physics(1)
	await _shot("c03_bolt")
	_inp(sim)
	fox.hp = 9
	for i in 20:
		sim.tick()
	await _shot("c04_capturable")
	sim.submit_command(1, {"t": "select_slot", "slot": 5})
	sim.combat.capture_roll_override = 0.0
	_inp(sim, 0.0, true, fox.center())
	sim.tick()
	_inp(sim)
	for i in 30:
		sim.tick()
	await _shot("c05_charm_flight")
	for i in 40:
		sim.tick()
	await _shot("c06_orb")
	for i in 200:
		sim.tick()
	await _shot("c07_captured")
	sim.submit_command(1, {"t": "summon_toggle"})
	for i in 60:
		sim.tick()
	await _shot("c08_summoned")
	# fight with the ally: a husk at night
	var husk := sim.combat.spawn_creature("hollow_husk", p.pos + Vector2(150, 0))
	sim.time_of_day = 0.0
	for i in 90:
		sim.tick()
	await _shot("c09_ally_fight")
	main.hud.inventory_open = true
	await _physics(5)
	await _shot("c10_inventory")
	main.hud.inventory_open = false
	sim.combat.hurt_player(p, 40, p.center() + Vector2(20, 0), 150.0)
	await _physics(2)
	await _shot("c11_hurt")
	p.iframes = 0.0
	sim.combat.hurt_player(p, 200, p.center() + Vector2(20, 0), 150.0)
	await _physics(3)
	await _shot("c12_dead")
	get_tree().quit()

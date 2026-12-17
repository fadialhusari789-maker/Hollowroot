extends Node
## Dev tool: runs the real game scene, plays a scripted scenario and saves PNG
## screenshots. godot --path . res://tools/shot_runner.tscn -- --out=/tmp/shots
## (needs a display: use xvfb-run)

var main: Node
var out := "/tmp/shots"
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
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [out, name])
	print("shot ", name)


func _press(action: String, pressed: bool) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = pressed
	Input.parse_input_event(e)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _physics(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _process(_d: float) -> void:
	frame += 1
	if frame == 5:
		_run()


func _run() -> void:
	var sim: Simulation = main.sim
	var p: PlayerState = sim.players[1]
	await _physics(90)
	await _shot("01_spawn")
	# run right and jump
	Input.action_press("move_right")
	await _physics(60)
	Input.action_press("jump")
	await _physics(20)
	Input.action_release("jump")
	await _physics(60)
	Input.action_release("move_right")
	await _shot("02_run")
	# dig down by aiming at tile below feet
	var c := p.center()
	var tx := floori(c.x / 16.0)
	var ty := floori((p.pos.y + p.size.y + 1.0) / 16.0)
	main.collector.poll(get_viewport())
	for i in 6:
		for k in 200:
			if not sim.world.is_solid(tx, ty):
				break
			sim.submit_input(1, {"move": 0.0, "jump": false, "primary": true, "secondary": false, "aim": Vector2((tx + 0.5) * 16, (ty + 0.5) * 16)})
			sim.tick()
		sim.submit_input(1, {"move": 0.0, "jump": false, "primary": false, "secondary": false, "aim": Vector2.ZERO})
		for k in 40:
			sim.tick()
		ty += 1
	await _physics(30)
	await _shot("03_dug")
	# go underground quickly: teleport and place torches
	p.pos = Vector2(p.pos.x, (sim.world.generator.surface_height(tx) + 40) * 16.0)
	p.vel = Vector2.ZERO
	await _physics(120)
	await _shot("04_cave_dark")
	var inv: Inventory = p.inventory
	sim.submit_command(1, {"t": "select_slot", "slot": 1})
	var pt := Vector2i(floori(p.center().x / 16.0), floori(p.center().y / 16.0))
	# find a placeable spot: a solid neighbour
	for dx in range(-4, 5):
		var t := Vector2i(pt.x + dx, pt.y)
		if sim.world.get_tile(t.x, t.y) == 0 and (sim.world.is_solid(t.x, t.y + 1) or sim.world.is_solid(t.x - 1, t.y)):
			sim.submit_input(1, {"move": 0.0, "jump": false, "primary": true, "secondary": false, "aim": Vector2((t.x + 0.5) * 16, (t.y + 0.5) * 16)})
			sim.tick()
			break
	sim.submit_input(1, {"move": 0.0, "jump": false, "primary": false, "secondary": false, "aim": Vector2.ZERO})
	await _physics(30)
	await _shot("05_torch")
	main.hud.inventory_open = true
	main.hud.debug = true
	await _physics(10)
	await _shot("06_inventory_debug")
	main.sim.time_of_day = 0.0
	p.pos = Vector2(p.pos.x, (sim.world.generator.surface_height(tx) - 4) * 16.0)
	await _physics(30)
	await _shot("07_night")
	get_tree().quit()

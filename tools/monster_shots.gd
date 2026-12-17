extends Node
## Dev tool: screenshots of all 8 monsters (normal + rare), abilities and shapeshift.
## xvfb-run -a godot --path . --rendering-driver opengl3 res://tools/monster_shots.tscn -- --out=/tmp/mshots

var main: Node
var out := "/tmp/mshots"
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


func _run() -> void:
	var sim: Simulation = main.sim
	var p: PlayerState = sim.players[1]
	main.paused = true
	main.hud.hint_time = 0.0
	main.zoom = 2.6
	main.camera.zoom = Vector2(2.6, 2.6)
	for id in sim.creatures.keys():
		sim.combat.remove_creature(id, "shot")
	for i in 30:
		sim.tick()
	var kinds: Array = []
	for k in Registry.creatures:
		if Registry.creatures[k].has("abilities"):
			kinds.append(k)
	var x := 0.0
	var made: Array = []
	for k in kinds:
		var c := sim.combat.spawn_creature(k, p.pos + Vector2(40 + x, -20), 0, -1, "")
		c.quirk_next = 999.0
		made.append(c)
		x += 60.0
	x = 0.0
	for k in kinds:
		var v: String = Registry.creatures[k]["variants"][0]["id"]
		var c2 := sim.combat.spawn_creature(k, p.pos + Vector2(40 + x, -90), 0, -1, v)
		c2.quirk_next = 999.0
		x += 60.0
	for i in 40:
		sim.tick()
	main.camera.position = p.center() + Vector2(260, -30)
	main._cam_pos = main.camera.position
	await _frames(3)
	await _shot("m01_all_monsters")
	# Quirk poses.
	for c in made:
		var q: Dictionary = Registry.creatures[c.kind]["quirks"][0]
		c.quirk = q["id"]
		c.quirk_dur = 1.0
		c.quirk_t = 0.5
		c.quirk_freeze = true
	await _frames(2)
	await _shot("m02_quirk_poses")
	# Shapeshift as the elk, with everything else nearby.
	for id in sim.creatures.keys():
		sim.combat.remove_creature(id, "shot")
	var d := Registry.creature_def("moss_elk")
	sim.combat.add_to_party(p, "moss_elk", d["hp"], d["hp"])
	sim.submit_command(1, {"t": "shapeshift"})
	var slime := sim.combat.spawn_creature("slime", p.pos + Vector2(120, 0), 0, -1, "")
	for i in 40:
		sim.submit_input(1, {"move": 1.0, "jump": false, "primary": false, "secondary": false, "aim": p.center(), "down": false})
		sim.tick()
	main.camera.position = p.center()
	main._cam_pos = main.camera.position
	main.zoom = 1.4
	main.camera.zoom = Vector2(1.4, 1.4)
	await _frames(3)
	await _shot("m03_shapeshift_elk")
	get_tree().quit()

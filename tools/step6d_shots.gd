extends Node
## Dev tool (step 6d): world look screenshots (surface, cave, glow caverns).
## xvfb-run -a godot --path . --rendering-driver opengl3 res://tools/step6c_shots.tscn -- --out=/tmp/g6d --no-save --new
var main: Node
var out := "/tmp/g6d"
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


func _look(at: Vector2, z: float) -> void:
	for pv in main.player_views.values():
		pv.sync_to_state(0.0)
	main.zoom = z
	main.camera.zoom = Vector2(z, z)
	main.camera.position = at
	main._cam_pos = at
	await _frames(4)


func _run() -> void:
	var sim: Simulation = main.sim
	var p: PlayerState = sim.players[1]
	main.hud.hint_time = 0.0
	main.story_hud.close_all()
	p.inventory.add("torch", 20)
	p.inventory.add("copper_ore", 1)
	await _look(p.center(), 1.5)
	await _shot("d_surface")
	var c := p.center()
	p.pos = c + Vector2(0, 16 * 60)
	await _look(p.center(), 1.5)
	await _shot("d_underground")
	get_tree().quit()

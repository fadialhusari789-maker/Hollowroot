extends Node
## Dev tool (step 6b): admin panel, controls help, pause menu and skill tree shots.
## xvfb-run -a godot --path . --rendering-driver opengl3 res://tools/step6b_shots.tscn -- --out=/tmp/g6b --no-save --new
var main: Node
var out := "/tmp/g6b"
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


func _look(at: Vector2, z: float = 1.0) -> void:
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
	await _look(p.center(), 1.5)
	main._send_command({"t": "admin", "op": "mode", "on": true})
	main.admin_panel.visible = true
	for i in 4:
		main.admin_panel.tabs.current_tab = i
		main.admin_panel.refresh()
		await _frames(4)
		await _shot("u_admin_%d" % i)
	main.admin_panel.visible = false
	main.controls_help.toggle()
	await _frames(3)
	await _shot("u_controls")
	main.controls_help.close()
	main.paused = true
	main.hud.paused = true
	main._update_pause_labels()
	await _frames(3)
	await _shot("u_pause")
	main.paused = false
	main.hud.paused = false
	p.skill_points = 6
	main.hud.screens.skills_open = true
	await _frames(10)
	var sv: SkillTreeView = main.hud.screens.skill_view
	print("VIEW ", sv.view, " ", sv.goto_rects(1.0)[0], " ", sv.position, " ", main.hud._vs())
	await _shot("u_skills")
	get_tree().quit()

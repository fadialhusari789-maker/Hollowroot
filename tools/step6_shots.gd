extends Node
## Dev tool (step 6): title screen, loading screen, then in-game art checks.
## xvfb-run -a godot --path . --rendering-driver opengl3 res://tools/step6_shots.tscn -- --out=/tmp/s6
var out := "/tmp/s6"
var frame := 0
var title: Control


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	title = load("res://game/title.tscn").instantiate()
	add_child(title)


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("shot ", name)


func _process(_d: float) -> void:
	frame += 1
	if frame == 8:
		_run()


func _run() -> void:
	await _shot("t01_loading")
	while title.phase == 0:
		await get_tree().process_frame
	await get_tree().create_timer(0.4).timeout
	await _shot("t02_menu")
	title.phase = 2
	await get_tree().create_timer(0.2).timeout
	await _shot("t03_settings")
	get_tree().quit()

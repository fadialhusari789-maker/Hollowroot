extends Node
## Dev tool (step 7): screenshots of every landmark and biome, via F2-style teleports.
## xvfb-run -a godot --path . --rendering-driver opengl3 res://tools/step7_shots.tscn -- --out=/tmp/g7 --no-save --new
var main: Node
var out := "/tmp/g7"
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
	await _frames(8)


func _run() -> void:
	var sim: Simulation = main.sim
	var p: PlayerState = sim.players[1]
	main.hud.hint_time = 0.0
	main.story_hud.close_all()
	p.admin = true
	p.admin_god = true
	var done := {}
	for pl in Admin.places(sim):
		var nm := String(pl["name"])
		var key := nm.replace(" ", "_").replace("'", "").replace("(", "").replace(")", "").to_lower()
		var base := key.rstrip("0123456789_")
		if done.has(base):
			continue
		if not (nm.begins_with("Ruined") or nm.begins_with("Warden") or nm.begins_with("Sunken") or nm.begins_with("Dungeon") or nm.begins_with("Treasure") or nm.begins_with("Mushroom Hut") or nm.begins_with("Haunted") or nm.begins_with("Spiritfall") or nm.begins_with("Clockwork") or nm.begins_with("Brass") or nm.begins_with("Spirit Gate") or nm.begins_with("Crypt") or nm.begins_with("Graveyard")):
			continue
		done[base] = true
		Admin.teleport_tile(sim, p, int(pl["x"]), int(pl["y"]))
		for i in 30:
			sim.tick()
		await _look(p.center() + Vector2(0, -20), 2.0)
		await _frames(100)  # let the background cross-fade finish
		await _shot(key)
	get_tree().quit()

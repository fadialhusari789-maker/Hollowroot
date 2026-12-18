extends Node
## Dev tool (step 6c): Gemini icons in the inventory / hotbar / hand, and Warden Elm.
## xvfb-run -a godot --path . --rendering-driver opengl3 res://tools/step6c_shots.tscn -- --out=/tmp/g6c --no-save --new
var main: Node
var out := "/tmp/g6c"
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
	for id in ["copper_pickaxe", "silver_pickaxe", "iron_pickaxe", "gold_pickaxe", "mushroom_pickaxe", "wood_sword", "copper_sword", "iron_sword", "gold_sword", "silver_sword",
			"wood_helmet", "iron_helmet", "bat_helmet", "wood_chestplate", "iron_chestplate", "gold_chestplate", "silver_chestplate", "wood_greaves", "iron_greaves", "wind_boots",
			"silver_greaves", "minor_potion", "health_potion", "greater_potion", "super_potion", "glow_tonic", "glow_lantern", "lantern_charm", "torch"]:
		p.inventory.add(id, 1)
	p.selected_slot = 0
	await _look(p.center(), 2.0)
	await _shot("c_hotbar_pickaxe")
	main.hud.inventory_open = true
	await _frames(4)
	await _shot("c_inventory")
	main.hud.inventory_open = false
	var g: Vector2 = sim.campaign.structures.guide_pos
	for pv in main.player_views.values():
		pv.sync_to_state(0.0)
	await _look(g + Vector2(0, -20), 3.0)
	await _shot("c_elm")
	get_tree().quit()

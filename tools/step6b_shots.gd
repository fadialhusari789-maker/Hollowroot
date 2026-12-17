extends Node
## Dev tool (step 6b): trees, ore and mining swing shots.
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
	main.paused = true
	main.hud.hint_time = 0.0
	sim.time_of_day = 0.5
	main.story_hud.close_all()
	var gen = sim.world.generator
	var tx := -1
	for k in range(int((sim.world.width / 2 + 40) / int(gen.w2["trees"]["cell"])), 4000):
		var x: int = gen.tree_x(k)
		if x >= 0 and absi(x - sim.world.width / 2) > 30:
			tx = x
			break
	var sh: int = gen.surface_height(tx)
	p.pos = Vector2((tx - 5) * 16.0, (sh - 3) * 16.0)
	for i in 30:
		sim.tick()
	p.inventory.add("copper_pickaxe", 1)
	p.inventory.add("copper_axe", 1)
	await _look(p.center() + Vector2(40, -30), 1.0)
	await _shot("t01_tree_1x")
	await _look(p.center() + Vector2(40, -30), 2.0)
	await _shot("t02_tree_2x")
	print("PLAYER ", p.pos, " tx ", tx, " sh ", sh, " cam ", main.camera.position, main.camera.zoom, " pv ", main.player_views.keys(), main.player_views[1].position)
	# Swing sheets: each tool, facing right then left, 6 frames apart.
	var tools := ["copper_pickaxe", "copper_axe", "copper_sword", "copper_spear", "ember_staff", "copper_wand"]
	for tool in tools:
		p.inventory.add(tool, 1)
	var row := 0
	for tool in tools:
		var slot := 0
		for i in p.inventory.size():
			var s2 := p.inventory.get_stack(i)
			if not s2.is_empty() and s2["id"] == tool:
				slot = i
		p.selected_slot = slot
		for dirn in [1, -1]:
			var aim := p.center() + Vector2(dirn * 36, 22)
			p.input["aim"] = aim
			p.input["primary"] = true
			var imgs: Array = []
			for f in 10:
				for k in 2:
					sim.tick()
				await _look(p.center(), 3.0)
				await RenderingServer.frame_post_draw
				var im := get_viewport().get_texture().get_image()
				imgs.append(im.get_region(Rect2i(640 - 90, 360 - 100, 180, 150)))
			p.input["primary"] = false
			var sheet := Image.create(180 * 5, 150 * 2, false, Image.FORMAT_RGBA8)
			for i in imgs.size():
				sheet.blit_rect(imgs[i], Rect2i(0, 0, 180, 150), Vector2i((i % 5) * 180, (i / 5) * 150))
			sheet.save_png("%s/sw_%s_%s.png" % [out, tool, "R" if dirn == 1 else "L"])
			for i in 10:
				sim.tick()
	# ores underground
	p.pos = Vector2(p.pos.x, (sh + 45) * 16.0)
	for i in 60:
		sim.tick()
	await _look(p.center(), 2.0)
	await _frames(60)
	await _shot("o01_underground_2x")
	get_tree().quit()

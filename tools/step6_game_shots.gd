extends Node
## Dev tool (step 6): in-game screens with the real art.
## xvfb-run -a godot --path . --rendering-driver opengl3 res://tools/step6_game_shots.tscn -- --out=/tmp/g6 --no-save --new
var main: Node
var out := "/tmp/g6"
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
	for id in sim.creatures.keys():
		sim.combat.remove_creature(id, "shot")
	for i in 30:
		sim.tick()
	var kinds: Array = []
	for k in Registry.creatures:
		if Registry.creatures[k].has("abilities"):
			kinds.append(k)
	var x := 0.0
	for k in kinds:
		var c := sim.combat.spawn_creature(k, p.pos + Vector2(60 + x, -20), 0, -1, "")
		c.quirk_next = 999.0
		x += 56.0
	x = 0.0
	for k in kinds:
		if not Registry.creatures[k].has("variants"):
			continue
		var v: String = Registry.creatures[k]["variants"][0]["id"]
		var c2 := sim.combat.spawn_creature(k, p.pos + Vector2(60 + x, -90), 0, -1, v)
		c2.quirk_next = 999.0
		x += 56.0
	for k in ["slime", "hollow_husk", "cave_bat", "moss_crawler"]:
		var c3 := sim.combat.spawn_creature(k, p.pos + Vector2(60 + x, -20), 0, -1, "hollowed")
		x += 40.0
	for i in 40:
		sim.tick()
	main.sim.players[1].inventory.add("copper_pickaxe", 1)
	await _look(p.center() + Vector2(220, -40), 1.0)
	await _frames(8)
	await _shot("g01_day_monsters_1x")
	await _look(p.center() + Vector2(100, -30), 2.0)
	await _shot("g02_day_monsters_2x")
	await _look(p.center() + Vector2(0, -10), 1.0)
	await _shot("g03_player_1x")
	# Inventory + crafting
	main.hud.inventory_open = true
	for i in 4:
		sim.tick()
	await _frames(6)
	await _shot("g04_inventory_craft")
	main.hud.inventory_open = false
	# Skill tree
	p.skill_points = 6
	p.skills["m_edge"] = 2
	p.skills["c_bond"] = 1 if Content.skills.has("c_bond") else 0
	main.hud.screens.skills_open = true
	await _frames(10)
	await _shot("g05_skills")
	var sv: SkillTreeView = main.hud.screens.skill_view
	sv.zoom_at(sv.view.get_center(), -3)
	await _frames(6)
	await _shot("g06_skills_zoomed")
	main.hud.screens.skills_open = false
	await _frames(2)
	# Underground: cave background
	p.pos = Vector2(p.pos.x, (sim.world.generator.surface_height(int(p.pos.x / 16.0)) + 40) * 16.0)
	for i in 60:
		sim.tick()
	await _look(p.center(), 1.0)
	await _frames(100)
	await _shot("g07_cave")
	get_tree().quit()

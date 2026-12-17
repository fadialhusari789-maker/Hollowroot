extends Node
## Dev tool: screenshots for step 4c (a tree falling, the new crafting list, the skill tree).
##   xvfb-run -a godot --path . --rendering-driver opengl3 res://tools/step4c_shots.tscn -- --no-save --out=/tmp/shots4c

var main: Node
var out := "/tmp/shots4c"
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


func _run() -> void:
	var sim: Simulation = main.sim
	var p: PlayerState = sim.players[1]
	await _physics(60)
	if main.story != null if "story" in main else false:
		pass
	var x := int(p.pos.x / 16.0) + 8
	var gy := 0
	for y in range(0, 200):
		if Registry.solid[sim.world.get_tile(x, y)] == 1:
			gy = y
			break
	for i in 9:
		sim.world.set_tile(x, gy - 1 - i, Registry.tile_id("log"))
	for dx in range(-3, 4):
		for dy in range(0, 4):
			if abs(dx) + dy < 6:
				sim.world.set_tile(x + dx, gy - 10 - dy, Registry.tile_id("leaves"))
	await _physics(10)
	await _shot("10_tree_standing")
	sim.break_tile(x, gy - 3, true)
	for k in 5:
		await _physics(16)
		await _shot("11_tree_fall_%d" % k)
	await _physics(120)
	await _shot("12_tree_landed")
	# crafting list with the new items
	for id in ["wood", "gel", "copper_ore", "iron_ore", "glow_mushroom", "bat_wing", "silver_bar", "gold_bar", "iron_bar", "copper_bar"]:
		p.inventory.add(id, 40)
	p.inventory.add("anvil", 1)
	p.inventory.add("workbench", 1)
	Progression.add_xp(sim, 1, 100, "test")
	main.hud.inventory_open = true
	await _physics(30)
	await _shot("13_crafting")
	main.hud.inventory_open = false
	main.hud.screens.skills_open = true
	await _physics(10)
	await _shot("14_skills")
	get_tree().quit()

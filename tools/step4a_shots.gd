extends Node
## Dev tool: screenshots of the step 4a features (trees, crafting menu, chest, equipment,
## skill tree, Glow Mushroom Cavern).
##   xvfb-run -a godot --path . --rendering-driver opengl3 res://tools/step4a_shots.tscn -- --no-save --out=/tmp/shots4a

var main: Node
var out := "/tmp/shots4a"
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


func _find(p: PlayerState, id: String) -> int:
	for i in p.inventory.slots.size():
		if not p.inventory.slots[i].is_empty() and p.inventory.slots[i]["id"] == id:
			return i
	return -1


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
	var hud: Hud = main.hud
	sim.combat._elapsed = 0.0
	await _physics(60)
	# 1. surface: trees and the starter chest
	var sc: Vector2i = sim.world.generator._starter_chest()
	p.pos = Vector2((sc.x - 6) * 16, (sc.y) * 16)
	await _physics(90)
	await _shot("01_surface")
	# 2. inventory, crafting menu, bag, equipment
	for id in ["wood", "gel", "copper_ore", "iron_ore", "glow_mushroom", "bat_wing"]:
		p.inventory.add(id, 30)
	for id in ["copper_bar", "iron_bar"]:
		p.inventory.add(id, 12)
	for id in ["speed_boots", "health_ring", "copper_helmet", "iron_chestplate", "mining_ring", "glow_cap_charm"]:
		p.inventory.add(id, 1)
	sim.submit_command(1, {"t": "equip", "slot": _find(p, "speed_boots")})
	sim.submit_command(1, {"t": "equip", "slot": _find(p, "copper_helmet")})
	p.inventory.add("workbench", 1)
	p.inventory.add("furnace", 1)
	p.inventory.add("chest", 1)
	Progression.add_xp(sim, 1, 60, "test")
	hud.inventory_open = true
	await _physics(30)
	await _shot("02_inventory_crafting")
	# 3. place a workbench + furnace and look again
	for k in ["workbench", "furnace"]:
		var slot: int = _find(p, k)
		p.inventory.move(slot, 9)
		p.selected_slot = 9
		sim.try_place(1, Vector2i(int(p.center().x / 16) + (2 if k == "workbench" else 5), sim.world.generator.surface_height(sc.x - 6) - 1))
	await _physics(30)
	await _shot("03_with_stations")
	# 4. starter chest
	hud.inventory_open = false
	p.pos = Vector2((sc.x - 1) * 16, (sc.y) * 16)
	await _physics(20)
	sim.objects.interact(1, Vector2i(sc.x, sc.y))
	await _physics(30)
	await _shot("04_chest")
	sim.submit_command(1, {"t": "chest_close"})
	hud.inventory_open = false
	# 5. skills
	main.hud.screens.skills_open = true
	await _physics(10)
	await _shot("05_skills")
	sim.submit_command(1, {"t": "skill_buy", "id": "m_edge"})
	sim.submit_command(1, {"t": "skill_buy", "id": "m_edge"})
	await _physics(5)
	await _shot("05b_skills_bought")
	main.hud.screens.skills_open = false
	# 6. Glow Mushroom Cavern
	var found := Vector2i.ZERO
	var gen: WorldGen = sim.world.generator
	for x in range(150, 300):
		for y in range(130, 220):
			if gen.biome_at(x, y) == "mushroom" and sim.world.get_tile(x, y) == 0 and sim.world.get_tile(x, y + 1) == Registry.tile_id("mush_grass") and sim.world.get_tile(x + 3, y) == 0:
				found = Vector2i(x, y)
				break
		if found != Vector2i.ZERO:
			break
	p.pos = Vector2(found.x * 16, found.y * 16 - 42)
	p.vel = Vector2.ZERO
	sim.time_of_day = 0.5
	await _physics(120)
	main.world_view.update_visible(main._view_rect(), true)
	await _physics(10)
	await _shot("06_mushroom_cavern")
	print("done")
	get_tree().quit()

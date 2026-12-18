extends Node
## Dev tool: drives the REAL input path (InputMap actions, mouse events, touch events)
## in a running game and prints pass/fail. Needs a display (xvfb-run).

var main: Node
var frame := 0
var results: Array = []
var out := "/tmp/shots"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://game/main.tscn").instantiate()
	add_child(main)


func ok(c: bool, msg: String) -> void:
	results.append(c)
	print(("PASS " if c else "FAIL ") + msg)


func _physics(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _key(code: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = pressed
	Input.parse_input_event(e)


func _mouse_move(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	Input.parse_input_event(e)


func _mouse_btn(p: Vector2, idx: int, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position = p
	e.global_position = p
	e.button_index = idx
	e.pressed = pressed
	e.button_mask = (1 << (idx - 1)) if pressed else 0
	Input.parse_input_event(e)


func _touch(idx: int, p: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.position = p
	e.pressed = pressed
	Input.parse_input_event(e)


func _process(_d: float) -> void:
	frame += 1
	if frame == 5:
		_run()


func _world_to_screen(w: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform() * w


func _run() -> void:
	var sim: Simulation = main.sim
	var p: PlayerState = sim.players[1]
	await _physics(60)
	# 1. keyboard movement through real key events
	var x0 := p.pos.x
	_key(KEY_D, true)
	await _physics(40)
	_key(KEY_D, false)
	ok(p.pos.x > x0 + 40, "keyboard D moves right (dx=%.0f)" % (p.pos.x - x0))
	_key(KEY_SPACE, true)
	await _physics(8)
	ok(not p.on_ground and p.vel.y < 0, "Space jumps")
	_key(KEY_SPACE, false)
	await _physics(80)
	# 2. mouse mining: aim at the tile under feet-right and hold LMB
	var tx := floori(p.center().x / 16.0) + 1
	var ty := floori((p.pos.y + p.size.y + 1.0) / 16.0)
	var scr := _world_to_screen(Vector2((tx + 0.5) * 16, (ty + 0.5) * 16))
	_mouse_move(scr)
	await _physics(8)
	var before := sim.world.get_tile(tx, ty)
	_mouse_btn(scr, MOUSE_BUTTON_LEFT, true)
	await _physics(15)
	ok(p.mine_progress > 0.1 and p.mine_target == Vector2i(tx, ty), "LMB hold starts mining the aimed tile (progress %.2f)" % p.mine_progress)
	await _shot("10_mining_crack")
	await _physics(60)
	_mouse_btn(scr, MOUSE_BUTTON_LEFT, false)
	ok(sim.world.get_tile(tx, ty) == 0 and before != 0, "mined tile removed after holding")
	await _physics(90)
	ok(p.inventory.count("dirt") > 50 or p.inventory.count("stone") > 0, "drop collected into inventory")
	# 3. place a block with RMB using dirt (slot 3 via key 3)
	_key(KEY_3, true)
	_key(KEY_3, false)
	await _physics(8)
	ok(p.selected_slot == 2, "key 3 selects hotbar slot 3")
	var d0 := p.inventory.count("dirt")
	_mouse_btn(scr, MOUSE_BUTTON_RIGHT, true)
	await _physics(10)
	_mouse_btn(scr, MOUSE_BUTTON_RIGHT, false)
	ok(sim.world.get_tile(tx, ty) != 0 and p.inventory.count("dirt") < d0, "RMB places the selected block")
	# 4. clicking on the hotbar must not mine/place in the world
	var slot_pos: Vector2 = main.hud.slot_rect(0).get_center()
	var tiles_before := sim.world.edits.size()
	_mouse_move(slot_pos)
	_mouse_btn(slot_pos, MOUSE_BUTTON_LEFT, true)
	await _physics(10)
	_mouse_btn(slot_pos, MOUSE_BUTTON_LEFT, false)
	await _physics(8)
	ok(p.selected_slot == 0 and sim.world.edits.size() == tiles_before, "clicking hotbar selects slot, does not touch the world")
	# 5. wheel scroll
	_mouse_btn(Vector2(600, 300), MOUSE_BUTTON_WHEEL_DOWN, true)
	_mouse_btn(Vector2(600, 300), MOUSE_BUTTON_WHEEL_DOWN, false)
	await _physics(8)
	ok(p.selected_slot == 1, "mouse wheel cycles hotbar")
	# 6. inventory toggle + move items
	_key(KEY_TAB, true)
	_key(KEY_TAB, false)
	await _physics(8)
	ok(main.hud.inventory_open, "Tab opens inventory")
	var r0: Rect2 = main.hud.slot_rect(2)
	var r1: Rect2 = main.hud.slot_rect(15)
	var had := p.inventory.get_stack(2).duplicate()
	_mouse_btn(r0.get_center(), MOUSE_BUTTON_LEFT, true)
	_mouse_btn(r0.get_center(), MOUSE_BUTTON_LEFT, false)
	_mouse_btn(r1.get_center(), MOUSE_BUTTON_LEFT, true)
	_mouse_btn(r1.get_center(), MOUSE_BUTTON_LEFT, false)
	await _physics(8)
	ok(p.inventory.get_stack(15) == had and p.inventory.get_stack(2).is_empty(), "inventory click-click moves a stack")
	await _shot("11_inventory")
	# drag and drop: torches (slot 1) -> slot 22
	var d_from: Rect2 = main.hud.slot_rect(1)
	var d_to: Rect2 = main.hud.slot_rect(22)
	var torch_stack := p.inventory.get_stack(1).duplicate()
	_mouse_move(d_from.get_center())
	_mouse_btn(d_from.get_center(), MOUSE_BUTTON_LEFT, true)
	_mouse_move(d_from.get_center() + Vector2(30, 30))
	_mouse_move(d_to.get_center())
	await _physics(2)
	ok(main.hud.dragging, "dragging flag set while moving a held item")
	await _shot("13_dragging")
	_mouse_btn(d_to.get_center(), MOUSE_BUTTON_LEFT, false)
	await _physics(8)
	ok(p.inventory.get_stack(22) == torch_stack and p.inventory.get_stack(1).is_empty(), "drag and drop moves a stack to another slot")
	# drag back into the hotbar
	_mouse_move(d_to.get_center())
	_mouse_btn(d_to.get_center(), MOUSE_BUTTON_LEFT, true)
	await _physics(2)
	_mouse_move(d_to.get_center() + Vector2(40, 0))
	_mouse_move(d_from.get_center())
	_mouse_btn(d_from.get_center(), MOUSE_BUTTON_LEFT, false)
	await _physics(8)
	ok(p.inventory.get_stack(1) == torch_stack, "drag from inventory back into the hotbar")
	_key(KEY_TAB, true)
	_key(KEY_TAB, false)
	# 6b. combat through the real input path: sword swing, Q summons a monster
	for id in sim.creatures.keys():
		sim.combat.remove_creature(id, "check")
	var slime := sim.combat.spawn_creature("slime", Vector2(p.center().x + 30.0, p.pos.y + p.size.y - 17.0))
	_key(KEY_4, true)
	_key(KEY_4, false)
	await _physics(3)
	var spos := _world_to_screen(slime.center())
	_mouse_move(spos)
	_mouse_btn(spos, MOUSE_BUTTON_LEFT, true)
	await _physics(25)
	_mouse_btn(spos, MOUSE_BUTTON_LEFT, false)
	await _physics(3)
	ok(slime.hp < 24 or not sim.creatures.has(slime.id), "LMB with the sword hurts a monster (hp %d)" % slime.hp)
	p.party.append({"uid": 5, "kind": "ember_fox", "hp": 40, "hp_max": 40})
	p.active_uid = 5
	_key(KEY_Q, true)
	_key(KEY_Q, false)
	await _physics(3)
	ok(p.summoned_id != 0, "Q key summons the active monster")
	_key(KEY_Q, true)
	_key(KEY_Q, false)
	await _physics(3)
	ok(p.summoned_id == 0, "Q key recalls it")
	_key(KEY_T, true)
	_key(KEY_T, false)
	await _physics(3)
	ok(p.form_cid != 0, "T key shapeshifts into the active monster")
	_key(KEY_F, true)
	_key(KEY_F, false)
	await _physics(3)
	var fox_form: CreatureState = sim.creatures.get(p.form_cid)
	ok(fox_form != null and float(fox_form.cd.get("primary", 0.0)) > 0.0, "F key uses the form's ability (Fire Breath)")
	_key(KEY_T, true)
	_key(KEY_T, false)
	await _physics(3)
	ok(p.form_cid == 0, "T key changes back")
	_key(KEY_F8, true)
	_key(KEY_F8, false)
	await _physics(3)
	ok(p.party.size() >= 8, "F8 debug key adds all monsters (%d)" % p.party.size())
	for id in sim.creatures.keys():
		sim.combat.remove_creature(id, "check")
	_key(KEY_1, true)
	_key(KEY_1, false)
	await _physics(2)
	# 6c. pause menu buttons (real mouse): New World needs two clicks
	_key(KEY_ESCAPE, true)
	_key(KEY_ESCAPE, false)
	await _physics(3)
	ok(main.paused, "Esc pauses")
	var nb: Vector2 = main.hud.pause_button_rect("new_world").get_center()
	_mouse_move(nb)
	_mouse_btn(nb, MOUSE_BUTTON_LEFT, true)
	_mouse_btn(nb, MOUSE_BUTTON_LEFT, false)
	await _physics(2)
	ok(main.hud.confirm_new and main.paused, "first New World click only asks to confirm")
	await _shot("14_pause_menu")
	var rb: Vector2 = main.hud.pause_button_rect("resume").get_center()
	_mouse_btn(rb, MOUSE_BUTTON_LEFT, true)
	_mouse_btn(rb, MOUSE_BUTTON_LEFT, false)
	await _physics(2)
	ok(not main.paused and not main.hud.confirm_new, "Resume button unpauses and clears the confirmation")
	# 7. touch: first touch activates touch controls; hold right arrow
	var vs := get_viewport().get_visible_rect().size
	main.touch.active = false
	var rr: Rect2 = main.touch.button_rect("right")
	var xs := p.pos.x
	_touch(0, rr.get_center(), true)
	await _physics(30)
	ok(main.touch.active and p.pos.x > xs + 20, "touch right arrow moves the player")
	# release the arrow, let the player settle, then a finger holds on the world
	_touch(0, rr.get_center(), false)
	await _physics(60)
	var tx2 := floori(p.center().x / 16.0) + 2
	var ty2 := floori((p.pos.y + p.size.y + 1.0) / 16.0)
	var tpos := _world_to_screen(Vector2((tx2 + 0.5) * 16, (ty2 + 0.5) * 16))
	_key(KEY_1, true)
	_key(KEY_1, false)
	await _physics(2)
	_touch(1, tpos, true)
	await _physics(10)
	ok(p.mine_target == Vector2i(tx2, ty2) or sim.world.get_tile(tx2, ty2) == 0, "touch & hold on the world mines there (target %s)" % str(p.mine_target))
	await _shot("12_touch")
	_touch(1, tpos, false)
	await _physics(5)
	var allok := not results.has(false)
	print("RESULT: ", "ALL PASSED" if allok else "FAILURES")
	get_tree().quit(0 if allok else 1)

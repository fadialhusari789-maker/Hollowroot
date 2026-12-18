extends Node
## Composition root for the single-player / host experience: builds the simulation,
## the presentation nodes and the local input path. Contains NO game rules.
##
## Online co-op later: for a client this scene would skip creating Simulation and
## instead feed views from network snapshots; for the host it adds a transport that
## forwards remote players' input to sim.submit_input(). See ARCHITECTURE.md.

const T := Registry.TILE_SIZE
const LOCAL_PID := 1
const AUTOSAVE_SECONDS := 45.0

var sim: Simulation
var camera: Camera2D
var world_root: Node2D
var world_view: WorldView
var light_view: LightView
var sky_view: SkyView
var bg_view: BackgroundView
var audio: AudioManager
var overlay: WorldOverlay
var creature_view: CombatView
var fx_view: CombatView
var tree_view: TreeFallView
var story_world: StoryView  # step 4b: guide NPC, sleeping Guardian
var story_fx: StoryView  # step 4b: boss telegraphs, hazards, prompts
var story_hud: StoryHud  # step 4b: boss bar, dialogue, quest log, map
var shake := 0.0
var hud: Hud
var touch: TouchControls
var collector := InputCollector.new()
var player_views: Dictionary = {}
var zoom := 0.8
var _cam_pos := Vector2.ZERO
var paused := false
var admin_panel: AdminPanel
var controls_help: ControlsHelp
var opts: Dictionary = {}
var last_input: Dictionary = {}
var _autosave := 0.0
var _use_saves := true


func _ready() -> void:
	Registry.ensure_loaded()
	InputBindings.apply()
	_parse_args()
	DisplayServer.window_set_title("Hollowroot")

	var save := {}
	if _use_saves and not opts.has("new"):
		save = SaveGame.read()
	var sd := int(save.get("seed", opts.get("seed", -1)))
	var w := int(save.get("width", opts.get("width", -1)))
	var h := int(save.get("height", opts.get("height", -1)))
	sim = Simulation.new(sd, w, h)
	if not save.is_empty():
		sim.world.apply_edits_array(save.get("edits", []))
		sim.objects.from_array(save.get("chests", []))
		sim.time_of_day = float(save.get("time", sim.time_of_day))
	if opts.has("time"):
		sim.time_of_day = float(opts["time"])

	sky_view = SkyView.new()
	add_child(sky_view)
	sky_view.setup(sim)

	bg_view = BackgroundView.new()
	add_child(bg_view)
	world_root = Node2D.new()
	add_child(world_root)
	world_view = WorldView.new()
	world_root.add_child(world_view)
	world_view.setup(sim)
	var players_node := Node2D.new()
	players_node.name = "Players"
	world_root.add_child(players_node)
	creature_view = CombatView.new()
	world_root.add_child(creature_view)
	creature_view.setup(sim, LOCAL_PID, "creatures")
	tree_view = TreeFallView.new()
	world_root.add_child(tree_view)
	tree_view.setup(sim)
	story_world = StoryView.new()
	world_root.add_child(story_world)
	story_world.setup(sim, LOCAL_PID, "world")
	overlay = WorldOverlay.new()
	world_root.add_child(overlay)
	overlay.setup(sim, LOCAL_PID)
	light_view = LightView.new()
	world_root.add_child(light_view)
	light_view.setup(sim)
	fx_view = CombatView.new()
	world_root.add_child(fx_view)
	fx_view.setup(sim, LOCAL_PID, "fx")
	story_fx = StoryView.new()
	world_root.add_child(story_fx)
	story_fx.setup(sim, LOCAL_PID, "fx")
	sim.damage_dealt.connect(_on_damage)
	camera = Camera2D.new()
	camera.limit_left = 0
	camera.limit_right = sim.world.width * T
	camera.limit_bottom = sim.world.height * T + 4 * T
	camera.limit_top = -40 * T
	world_root.add_child(camera)

	hud = Hud.new()
	add_child(hud)
	hud.setup(sim, LOCAL_PID)
	hud.command.connect(_send_command)
	story_hud = StoryHud.new()
	add_child(story_hud)
	story_hud.setup(sim, LOCAL_PID, hud)
	story_hud.command.connect(_send_command)
	controls_help = ControlsHelp.new()
	add_child(controls_help)
	controls_help.setup()
	admin_panel = AdminPanel.new()
	add_child(admin_panel)
	admin_panel.setup(self, sim)
	hud.hint_always = bool(Settings.load_all().get("hints", false))
	touch = TouchControls.new()
	add_child(touch)
	audio = AudioManager.new()
	add_child(audio)
	audio.setup(sim, hud, LOCAL_PID)
	hud.audio = audio
	admin_panel.build_sounds()
	touch.setup(hud, opts.has("touch"))
	if opts.has("touch"):
		touch.ui_scale = 1.2
		hud.ui_scale = 1.2
		hud.touch_mode = true
	collector.touch = touch
	collector.hud = hud

	sim.player_added.connect(func(pid): _spawn_view(pid, players_node))
	sim.player_removed.connect(_remove_view)
	var local := sim.add_player(LOCAL_PID, "You")
	if not save.is_empty():
		SaveGame.apply_player(save, local, sim)
		sim.campaign.from_dict(save.get("campaign", {}))
	for pid in sim.players:
		if not player_views.has(pid):
			_spawn_view(pid, players_node)
	zoom = float(opts.get("zoom", Settings.load_all().get("zoom", Registry.game.get("default_zoom", 1.0))))
	camera.zoom = Vector2(zoom, zoom)
	camera.position = local.center()
	_cam_pos = camera.position
	camera.reset_physics_interpolation()
	camera.make_current()
	bg_view.setup(sim, camera, LOCAL_PID)
	# Warm up: generate + build everything around the spawn before the first frame.
	var view := _view_rect()
	for i in 12:
		sim.tick()
	world_view.update_visible(view, true)
	light_view.force_update(view)


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if not a.begins_with("--"):
			continue
		var kv := a.substr(2).split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else true
	if opts.has("no-save"):
		_use_saves = false
	if Launch.new_world:
		opts["new"] = true
		Launch.new_world = false


func _spawn_view(pid: int, parent: Node2D) -> void:
	var pv := PlayerView.new()
	parent.add_child(pv)
	pv.setup(sim.players[pid], pid == LOCAL_PID)
	player_views[pid] = pv


func _remove_view(pid: int) -> void:
	if player_views.has(pid):
		player_views[pid].queue_free()
		player_views.erase(pid)


## The seam where networking will plug in: a client would RPC this to the host.
func _send_command(cmd: Dictionary) -> void:
	sim.submit_command(LOCAL_PID, cmd)


func _view_rect() -> Rect2:
	var vs := get_viewport().get_visible_rect().size / camera.zoom
	var c := camera.get_screen_center_position()
	return Rect2(c - vs * 0.5, vs)


func _physics_process(delta: float) -> void:
	if paused:
		return
	last_input = collector.poll(get_viewport())
	if story_hud.blocking():
		# A dialogue, cutscene, note, quest log or map is open: hold gameplay input.
		last_input = {"move": 0.0, "jump": false, "primary": false, "secondary": false, "aim": last_input["aim"], "down": false, "sprint": false}
	sim.submit_input(LOCAL_PID, last_input)
	sim.tick(delta)
	for pid in player_views:
		player_views[pid].sync_to_state(delta)
	var p: PlayerState = sim.players.get(LOCAL_PID)
	if p != null:
		# Gentle follow: the target includes the (smoothly decaying) step-up offset, and
		# the camera eases towards it, so auto step-ups do not jerk the view.
		var target := p.center() + Vector2(0, -6 + p.step_offset)
		var k_x := 1.0 - exp(-delta * 18.0)
		var k_y := 1.0 - exp(-delta * 9.0)
		_cam_pos = Vector2(lerpf(_cam_pos.x, target.x, k_x), lerpf(_cam_pos.y, target.y, k_y))
		camera.position = _cam_pos
	shake = maxf(0.0, shake - delta * 14.0)
	camera.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake if shake > 0.05 else Vector2.ZERO


func _process(delta: float) -> void:
	if admin_panel.visible:
		if sim.players[LOCAL_PID].admin:
			admin_panel.refresh()
		else:
			admin_panel.visible = false
	if paused:
		_update_pause_labels()
	var view := _view_rect()
	world_view.update_visible(view)
	light_view.update_view(view, delta)
	if last_input.has("aim"):
		overlay.aim = last_input["aim"]
	if hud.debug:
		var p: PlayerState = sim.players.get(LOCAL_PID)
		hud.debug_lines = PackedStringArray([
			"FPS %d   physics tick %d" % [Engine.get_frames_per_second(), sim.tick_count],
			"pos tile (%d, %d)  vel (%d, %d)  ground %s" % [p.center().x / T, p.center().y / T, p.vel.x, p.vel.y, p.on_ground],
			"chunks loaded %d  chunk nodes %d  drops %d  edits %d" % [sim.world.chunks.size(), world_view.layers.size(), sim.drops.size(), sim.world.edits.size()],
			"light recompute %.1f ms  sky light %.2f  time %.2f (F4 night, F5 day)" % [light_view.last_compute_ms, light_view.sky_level(), sim.time_of_day],
			"seed %d  world %dx%d" % [sim.world.seed_value, sim.world.width, sim.world.height],
		])
	_autosave += delta
	if _use_saves and _autosave >= AUTOSAVE_SECONDS:
		_autosave = 0.0
		SaveGame.write(sim)


func _input(event: InputEvent) -> void:
	if controls_help.handle_event(event):
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("controls_help"):
		controls_help.toggle()
		return
	if admin_panel.captures(event):
		return  # the test panel's own controls take it
	if event.is_action_pressed("admin_panel") and not (paused and hud.confirm_new):
		var lp: PlayerState = sim.players[LOCAL_PID]
		if lp.admin:
			admin_panel.visible = not admin_panel.visible
		else:
			hud._on_notice(LOCAL_PID, "Turn on Test mode in the pause menu first", "warn")
		return
	if paused and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if hud.pause_button_at(event.position) not in ["", "master", "sound"]:
			audio.play("ui_click")
		match hud.pause_button_at(event.position):
			"resume":
				paused = false
				hud.paused = false
				hud.confirm_new = false
			"new_world":
				if hud.confirm_new:
					_start_new_world()
				else:
					hud.confirm_new = true
			"controls":
				controls_help.toggle()
			"hints":
				hud.hint_always = not hud.hint_always
				_save_settings()
				_update_pause_labels()
			"admin":
				var lp2: PlayerState = sim.players[LOCAL_PID]
				_send_command({"t": "admin", "op": "mode", "on": not lp2.admin})
				admin_panel.visible = not lp2.admin
				_update_pause_labels()
			"zoom":
				var nz := Settings.next_zoom(zoom, 1)
				_set_zoom(float(Settings.ZOOM_STEPS[0]) if nz == zoom else nz)
				hud.confirm_new = false
			"master":
				audio.master = Settings.next_volume(audio.master)
				audio.apply_volumes()
				_save_settings()
				audio.play("ui_click")
			"music":
				audio.music_vol = Settings.next_volume(audio.music_vol)
				audio.apply_volumes()
				_save_settings()
			"sound":
				audio.sfx_vol = Settings.next_volume(audio.sfx_vol)
				audio.apply_volumes()
				_save_settings()
				audio.play("ui_click")
			"title":
				if _use_saves:
					SaveGame.write(sim)
				get_tree().change_scene_to_file("res://game/title.tscn")
			_:
				hud.confirm_new = false
		return
	if story_hud.handle_event(event):
		get_viewport().set_input_as_handled()
		return
	if story_hud.blocking() and (event.is_action_pressed("quest_log") or event.is_action_pressed("world_map")):
		story_hud.close_all()
		return
	if story_hud.blocking() and not event.is_action_pressed("pause"):
		return
	if event is InputEventMouseButton and event.pressed and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		if hud.screens.wheel(event.position, -1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1):
			get_viewport().set_input_as_handled()
			return
	if collector.on_event(event, get_viewport()):
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("pause"):
		if hud.screens.close_all():
			return
		if hud.inventory_open:
			hud.toggle_inventory()
		else:
			paused = not paused
			hud.paused = paused
			hud.confirm_new = false
		return
	if paused:
		return
	if event.is_action_pressed("inventory"):
		hud.toggle_inventory()
	elif event.is_action_pressed("debug"):
		hud.debug = not hud.debug
	elif event.is_action_pressed("sort_inventory"):
		_send_command({"t": "sort_inventory"})
	elif event.is_action_pressed("quick_stack"):
		_send_command({"t": "quick_stack"})
	elif event.is_action_pressed("skills"):
		hud.screens.skills_open = not hud.screens.skills_open
	elif event.is_action_pressed("debug_night") and sim.players[LOCAL_PID].admin:
		sim.time_of_day = float(Registry.game["debug_night_time"])
	elif event.is_action_pressed("debug_day") and sim.players[LOCAL_PID].admin:
		sim.time_of_day = float(Registry.game["debug_day_time"])
	elif event.is_action_pressed("zoom_in"):
		_set_zoom(Settings.next_zoom(zoom, 1))
	elif event.is_action_pressed("zoom_out"):
		_set_zoom(Settings.next_zoom(zoom, -1))
	elif event.is_action_pressed("summon_toggle"):
		_send_command({"t": "summon_toggle"})
	elif event.is_action_pressed("monster_next"):
		_send_command({"t": "cycle_monster"})
	elif event.is_action_pressed("shapeshift"):
		_send_command({"t": "shapeshift"})
	elif event.is_action_pressed("ability_primary"):
		_send_command({"t": "ability", "slot": "primary"})
	elif event.is_action_pressed("ability_secondary"):
		_send_command({"t": "ability", "slot": "secondary"})
	elif event.is_action_pressed("mount"):
		# E: talk / read / wake the Guardian when something is in reach, else ride.
		_send_command({"t": "interact_nearby"})
	elif event.is_action_pressed("quest_log"):
		story_hud.toggle_log()
	elif event.is_action_pressed("world_map"):
		story_hud.toggle_map()
	elif event.is_action_pressed("map_marker"):
		_send_command({"t": "map_marker_add", "pos": sim.players[LOCAL_PID].center()})
	elif event.is_action_pressed("debug_boss_tp"):
		_send_command({"t": "debug_ruin_tp" if Input.is_key_pressed(KEY_SHIFT) else "debug_boss_tp"})
	elif event.is_action_pressed("debug_boss_phase"):
		_send_command({"t": "debug_boss_phase"})
	elif event.is_action_pressed("debug_blight"):
		_send_command({"t": "debug_blight"})
	elif event.is_action_pressed("debug_spawn"):
		_debug_next_spawn(Input.is_key_pressed(KEY_SHIFT))
	elif event.is_action_pressed("debug_give"):
		_debug_next_give(Input.is_key_pressed(KEY_SHIFT))
	elif event.is_action_pressed("debug_give_all"):
		_send_command({"t": "debug_give_all"})
	elif event.is_action_pressed("debug_heal"):
		_send_command({"t": "debug_heal"})
	elif event.is_action_pressed("hotbar_next"):
		_cycle_slot(1)
	elif event.is_action_pressed("hotbar_prev"):
		_cycle_slot(-1)
	else:
		for i in 10:
			if event.is_action_pressed("slot_%d" % (i + 1)):
				_send_command({"t": "select_slot", "slot": i})


## Debug keys (data/game.json "debug_commands"): F6 spawns the next monster in front of
## you (Shift = its rare variant), F7 puts the next monster straight into your party.
var _dbg_spawn_i := 0
var _dbg_give_i := 0


func _demo_kinds() -> Array:
	var out: Array = []
	for k in Registry.creatures:
		if Registry.creatures[k].has("abilities"):
			out.append(k)
	return out


func _debug_next_spawn(rare: bool) -> void:
	var kinds := _demo_kinds()
	var k: String = kinds[_dbg_spawn_i % kinds.size()]
	_dbg_spawn_i += 1
	var v := ""
	if rare and not Registry.creatures[k].get("variants", []).is_empty():
		v = Registry.creatures[k]["variants"][0]["id"]
	_send_command({"t": "debug_spawn", "kind": k, "variant": v})


func _debug_next_give(rare: bool) -> void:
	var kinds := _demo_kinds()
	var k: String = kinds[_dbg_give_i % kinds.size()]
	_dbg_give_i += 1
	var v := ""
	if rare and not Registry.creatures[k].get("variants", []).is_empty():
		v = Registry.creatures[k]["variants"][0]["id"]
	_send_command({"t": "debug_give", "kind": k, "variant": v})


func _start_new_world() -> void:
	_use_saves = false  # do not re-save the old world on the way out
	SaveGame.delete()
	opts.erase("new")
	get_tree().reload_current_scene()


func _on_damage(info: Dictionary) -> void:
	var feel: Dictionary = Registry.combat["feel"]
	if info["target"] == "player" and int(info["id"]) == LOCAL_PID:
		shake = maxf(shake, float(feel["shake_on_hurt"]))
		hud.flash_hurt()
	elif int(info.get("src_pid", 0)) == LOCAL_PID and int(info["amount"]) > 0:
		shake = maxf(shake, float(feel["shake_on_hit"]))


func _cycle_slot(dir: int) -> void:
	var p: PlayerState = sim.players[LOCAL_PID]
	var n := p.inventory.hotbar_size
	_send_command({"t": "select_slot", "slot": (p.selected_slot + dir + n) % n})


func _save_settings() -> void:
	var s := Settings.load_all()
	s["zoom"] = zoom
	s["master_volume"] = audio.master
	s["music_volume"] = audio.music_vol
	s["sfx_volume"] = audio.sfx_vol
	s["hints"] = hud.hint_always
	Settings.save_all(s)


func _set_zoom(z: float) -> void:
	zoom = clampf(z, 0.5, 4.0)
	camera.zoom = Vector2(zoom, zoom)
	_save_settings()
	_update_pause_labels()


func _update_pause_labels() -> void:
	var vs := get_viewport().get_visible_rect().size
	hud.pause_labels = {
		"zoom": "View zoom: %sx  (%d x %d blocks)  [click]" % [("%.1f" % zoom).trim_suffix(".0"), int(vs.x / (16.0 * zoom)), int(vs.y / (16.0 * zoom))],
		"master": "Master volume: %d%%" % int(audio.master * 100.0),
		"music": "Music volume: %d%%" % int(audio.music_vol * 100.0),
		"sound": "Sound volume: %d%%" % int(audio.sfx_vol * 100.0),
		"title": "Save and go to the title screen",
		"controls": "Controls (F1)",
		"hints": "On-screen controls hint: %s  [click]" % ("ON" if hud.hint_always else "OFF"),
		"admin": "Test mode: %s  [click]  (F2 panel)" % ("ON" if sim.players[LOCAL_PID].admin else "OFF"),
	}


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _use_saves and sim != null:
		SaveGame.write(sim)

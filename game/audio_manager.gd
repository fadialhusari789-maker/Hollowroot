class_name AudioManager
extends Node
## Step 6 audio: music by place and boss phase (cross-faded), ambience beds, the quiet
## Blight layer, and sound effects hooked to the simulation's signals. All file names
## live in data/audio.json; everything here is presentation only (no game state).
## Missing files are skipped silently.

const FADE := 1.6
const POOL := 20

var sim: Simulation
var hud: Node
var local_pid := 1
var cfg: Dictionary = {}
var master := 1.0
var music_vol := 1.0
var sfx_vol := 1.0

var _music_a: AudioStreamPlayer
var _music_b: AudioStreamPlayer
var _music_front: AudioStreamPlayer
var _amb_a: AudioStreamPlayer
var _amb_b: AudioStreamPlayer
var _amb_front: AudioStreamPlayer
var _blight: AudioStreamPlayer
var _pool: Array = []
var _pool_i := 0
var _streams := {}
var _music_name := ""
var _amb_name := ""
var _oneshot_until := ""  # a one-shot (boss intro, victory) that must finish first
var _last_play := {}
var _walk_acc := 0.0
var _mine_t := 0.0
var _prev_ground := true
var _prev_vy := 0.0
var _prev_level := 1
var _prev_slot := 0
var _prev_inv := false
var _check_t := 0.0
var _victory_t := 0.0
var _title_mode := false
var log_events := false
var played: Array = []  # recent event keys (tests, debugging)


func _ready() -> void:
	var f := FileAccess.open("res://data/audio.json", FileAccess.READ)
	if f != null:
		cfg = JSON.parse_string(f.get_as_text())
	_load_settings()
	_ensure_buses()
	_music_a = _mk("Music")
	_music_b = _mk("Music")
	_music_front = _music_a
	_amb_a = _mk("Ambient")
	_amb_b = _mk("Ambient")
	_amb_front = _amb_a
	_blight = _mk("Ambient")
	for i in POOL:
		_pool.append(_mk("SFX"))


func _mk(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p


static func _ensure_buses() -> void:
	for b in ["Music", "SFX", "Ambient"]:
		if AudioServer.get_bus_index(b) == -1:
			AudioServer.add_bus()
			var i := AudioServer.get_bus_count() - 1
			AudioServer.set_bus_name(i, b)
			AudioServer.set_bus_send(i, "Master")


# ------------------------------------------------------------------ settings

func _load_settings() -> void:
	var s := Settings.load_all()
	master = float(s.get("master_volume", 1.0))
	music_vol = float(s.get("music_volume", 1.0))
	sfx_vol = float(s.get("sfx_volume", 1.0))
	apply_volumes()


func apply_volumes() -> void:
	_ensure_buses()
	AudioServer.set_bus_volume_db(0, linear_to_db(clampf(master, 0.0001, 1.0)))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), linear_to_db(clampf(music_vol, 0.0001, 1.0)))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("SFX"), linear_to_db(clampf(sfx_vol, 0.0001, 1.0)))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Ambient"), linear_to_db(clampf(sfx_vol, 0.0001, 1.0)))


# ------------------------------------------------------------------ setup

func setup(p_sim: Simulation, p_hud: Node, pid: int) -> void:
	sim = p_sim
	hud = p_hud
	local_pid = pid
	sim.damage_dealt.connect(_on_damage)
	sim.creature_died.connect(func(_id: int, kind: String, pos: Vector2) -> void:
		play("slime_die" if kind == "slime" else "creature_die", pos))
	sim.item_picked_up.connect(func(p: int, _i: String, _n: int) -> void:
		if p == local_pid:
			play("pickup_item"))
	sim.melee_swing.connect(_on_swing)
	sim.projectile_spawned.connect(_on_projectile)
	sim.projectile_removed.connect(func(_id: int, reason: String, pos: Vector2) -> void:
		if reason == "hit":
			play("projectile_hit", pos))
	sim.capture_started.connect(func(_c: int, p: int, _ch: float) -> void:
		play("capture_orb_close"))
	sim.capture_shake.connect(func(_c: int, n: int) -> void:
		play("capture_shake", Vector2.INF, n))
	sim.capture_resolved.connect(func(_c: int, _p: int, ok: bool, _u: int) -> void:
		play("capture_success" if ok else "capture_fail"))
	sim.player_died.connect(func(p: int) -> void:
		if p == local_pid:
			play("die_player"))
	sim.player_respawned.connect(func(p: int) -> void:
		if p == local_pid:
			play("respawn"))
	sim.healed.connect(func(_p: int, _t: String, _a: int, pos: Vector2) -> void:
		play("heal", pos))
	sim.crafted.connect(func(p: int, _r: String, _n: int) -> void:
		if p == local_pid:
			play("craft_success"))
	sim.tile_changed.connect(_on_tile)
	sim.object_event.connect(_on_object)
	sim.tree_fell.connect(func(ev: Dictionary) -> void:
		play("tree_creak" if randf() < 0.5 else "tree_fall"))
	sim.tree_landed.connect(func(_ev: Dictionary, pos: Vector2) -> void:
		play("tree_thud", pos))
	sim.equipment_changed.connect(func(p: int) -> void:
		if p == local_pid:
			play("equip"))
	sim.notice.connect(_on_notice)
	sim.ability_event.connect(_on_ability)
	sim.creature_attacked.connect(_on_creature_attack)
	sim.party_changed.connect(func(_p: int) -> void:
		pass)
	sim.campaign.story_event.connect(_on_story)


# ------------------------------------------------------------------ playing

func _stream(path: String, loop: bool) -> AudioStream:
	var key := "%s|%s" % [path, loop]
	if _streams.has(key):
		return _streams[key]
	var s: AudioStream = null
	if ResourceLoader.exists(path):
		var res := load(path)
		if res is AudioStreamOggVorbis:
			s = (res as AudioStreamOggVorbis).duplicate()
			(s as AudioStreamOggVorbis).loop = loop  # loops the whole stream from sample zero
		else:
			s = res
	_streams[key] = s
	return s


## Plays a sound event by key. `pos` (world pixels) fades it with distance from the listener.
func play(key: String, pos: Vector2 = Vector2.INF, variant: int = -1, gain_db: float = 0.0) -> void:
	var files: Array = cfg.get("sfx", {}).get(key, [])
	if files.is_empty():
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_play.get(key, -1000)) < 45:
		return
	_last_play[key] = now
	played.append(key)
	if played.size() > 40:
		played.pop_front()
	var name: String = files[(variant - 1) % files.size()] if variant > 0 else files[randi() % files.size()]
	var s := _stream("res://audio/sfx/sfx_%s.ogg" % name, false)
	if s == null:
		return
	var db := float(cfg.get("volumes_db", {}).get("sfx", -4.0)) + gain_db
	if pos != Vector2.INF and sim != null and sim.players.has(local_pid):
		var d := pos.distance_to(sim.players[local_pid].center())
		if d > 900.0:
			return
		db -= clampf(d / 900.0, 0.0, 1.0) * 22.0
	var p: AudioStreamPlayer = _pool[_pool_i]
	_pool_i = (_pool_i + 1) % POOL
	p.stream = s
	p.volume_db = db
	p.pitch_scale = randf_range(0.96, 1.04)
	p.play()


func play_music(name: String, fade: float = FADE) -> void:
	if name == _music_name:
		return
	_music_name = name
	var m: Dictionary = cfg.get("music", {}).get(name, {})
	var s: AudioStream = null
	if not m.is_empty():
		s = _stream("res://audio/%s.ogg" % m["file"], bool(m.get("loop", false)))
	var back := _music_b if _music_front == _music_a else _music_a
	var old := _music_front
	_music_front = back
	var vol := float(cfg.get("volumes_db", {}).get("music", -8.0))
	if s != null:
		back.stream = s
		back.volume_db = -60.0
		back.play()
		create_tween().tween_property(back, "volume_db", vol, fade)
	if old.playing:
		var tw := create_tween()
		tw.tween_property(old, "volume_db", -60.0, fade)
		tw.tween_callback(old.stop)


func play_ambient(name: String) -> void:
	if name == _amb_name:
		return
	_amb_name = name
	var m: Dictionary = cfg.get("ambient", {}).get(name, {})
	var s: AudioStream = null
	if not m.is_empty():
		s = _stream("res://audio/%s.ogg" % m["file"], true)
	var back := _amb_b if _amb_front == _amb_a else _amb_a
	var old := _amb_front
	_amb_front = back
	var vol := float(cfg.get("volumes_db", {}).get("ambient", -16.0))
	if s != null:
		back.stream = s
		back.volume_db = -60.0
		back.play()
		create_tween().tween_property(back, "volume_db", vol, 2.0)
	if old.playing:
		var tw := create_tween()
		tw.tween_property(old, "volume_db", -60.0, 2.0)
		tw.tween_callback(old.stop)


## Title screen: just the title theme.
func title_mode() -> void:
	_title_mode = true
	play_music("title", 1.0)


# ------------------------------------------------------------------ per frame

func _process(delta: float) -> void:
	if sim == null or _title_mode:
		return
	var p: PlayerState = sim.players.get(local_pid)
	if p == null:
		return
	_player_sounds(p, delta)
	_check_t -= delta
	if _check_t <= 0.0:
		_check_t = 0.4
		_choose_music(p)


func _tile_below(p: PlayerState) -> String:
	var tx := floori(p.center().x / 16.0)
	var ty := floori((p.pos.y + p.size.y + 1.0) / 16.0)
	return String(Registry.tile_def(sim.world.get_tile(tx, ty)).get("id", "dirt"))


static func _surface_kind(tile_id: String) -> String:
	if tile_id in ["grass", "blight_grass", "leaves", "glow_moss", "mush_grass"]:
		return "step_grass"
	if tile_id in ["dirt", "blight_root", "ancient_root", "log", "plank", "dark_plank", "pale_plank", "glow_plank"]:
		return "step_dirt"
	return "step_stone"


func _player_sounds(p: PlayerState, delta: float) -> void:
	if p.dead:
		return
	# Footsteps by distance walked, jump and landing.
	if p.on_ground and absf(p.vel.x) > 20.0:
		_walk_acc += absf(p.vel.x) * delta
		if _walk_acc > (34.0 if p.sprinting else 28.0):
			_walk_acc = 0.0
			play(_surface_kind(_tile_below(p)), p.center(), -1, -6.0)
	if _prev_ground and not p.on_ground and p.vel.y < -50.0:
		play("jump", p.center(), -1, -4.0)
	if not _prev_ground and p.on_ground and _prev_vy > 220.0:
		play("land", p.center(), -1, -2.0)
	_prev_ground = p.on_ground
	_prev_vy = p.vel.y
	# Mining: a hit sound every quarter second while the pick works on a tile.
	if p.mine_active and p.mine_target.x >= 0:
		_mine_t -= delta
		if _mine_t <= 0.0:
			_mine_t = 0.26
			var d := Registry.tile_def(sim.world.get_tile(p.mine_target.x, p.mine_target.y))
			play(_mine_key(d), Vector2((p.mine_target.x + 0.5) * 16.0, (p.mine_target.y + 0.5) * 16.0))
	else:
		_mine_t = 0.0
	if p.level > _prev_level:
		play("level_up")
	_prev_level = p.level
	if p.selected_slot != _prev_slot:
		play("slot_select")
		_prev_slot = p.selected_slot
	if hud != null and "inventory_open" in hud:
		var inv: bool = hud.inventory_open
		if inv != _prev_inv:
			play("inventory_open" if inv else "inventory_close")
			_prev_inv = inv


static func _mine_key(d: Dictionary) -> String:
	var style := String(d.get("style", "block"))
	var id := String(d.get("id", ""))
	if style == "ore" or id.ends_with("_ore"):
		return "mine_ore"
	if style in ["log", "leaves", "plank", "mushroom", "stalk"] or id.contains("plank"):
		return "mine_wood"
	if id in ["dirt", "grass", "blight_root", "blight_grass", "ancient_root"]:
		return "mine_dirt"
	return "mine_stone"


func _choose_music(p: PlayerState) -> void:
	var camp: Campaign = sim.campaign
	var boss: BossSystem = camp.boss
	var day: float = sim.daylight()
	var zone: String = sim.combat.zone_of(p)
	var want := ""
	if _victory_t > 0.0:
		_victory_t -= 0.4
		want = "victory"
	elif boss.state == "intro":
		want = "boss_intro"
	elif boss.state in ["fight", "roar"]:
		want = "boss_2" if boss.phase >= 2 else "boss_1"
	elif camp.structures != null and camp.structures.in_arena(p.center(), 4.0) and boss.state == "dormant" and false:
		want = "boss_intro"
	elif zone == "mushroom":
		want = "mushroom"
	elif zone == "cave":
		want = "caves"
	elif camp.structures != null and p.center().distance_to(camp.structures.guide_pos) < 150.0 and day > 0.4:
		want = "guide"
	else:
		want = "forest_day" if day > 0.4 else "forest_night"
	play_music(want)
	# Ambience bed.
	var amb := "forest_day" if day > 0.4 else "forest_night"
	if camp.structures != null and camp.structures.in_arena(p.center(), 4.0):
		amb = "arena"
	elif zone == "mushroom":
		amb = "mushroom"
	elif zone == "cave":
		amb = "cave"
	play_ambient(amb)
	# The Blight whispers quietly under whatever else is playing.
	var blighted: bool = camp.blight != null and camp.blight.is_blighted(local_pid)
	if blighted and not _blight.playing:
		var m: Dictionary = cfg.get("music", {}).get("blight", {})
		var s := _stream("res://audio/%s.ogg" % m.get("file", ""), true) if not m.is_empty() else null
		if s != null:
			_blight.stream = s
			_blight.volume_db = float(cfg.get("volumes_db", {}).get("blight_layer", -14.0))
			_blight.play()
	elif not blighted and _blight.playing:
		_blight.stop()


# ------------------------------------------------------------------ event hooks

func _on_damage(info: Dictionary) -> void:
	var pos: Vector2 = info.get("pos", Vector2.INF)
	if String(info.get("target", "")) == "player":
		if int(info.get("id", 0)) == local_pid:
			play("hurt_player")
		return
	if bool(info.get("crit", false)):
		play("hit_crit", pos)
	else:
		play("hit_flesh", pos)
	var c: CreatureState = sim.creatures.get(int(info.get("id", 0)))
	if c != null and c.kind == "ember_fox" and randf() < 0.4:
		play("fox_hurt", pos)
	if c != null and c.kind == "grove_sapling":
		play("hit_wood", pos)


func _on_swing(pid: int) -> void:
	var p: PlayerState = sim.players.get(pid)
	if p == null:
		return
	if String(p.swing_weapon.get("shape", "arc")) == "thrust":
		play("spear_thrust", p.center())
	else:
		play("sword_swing", p.center())


func _on_projectile(id: int) -> void:
	var pr: Dictionary = sim.projectiles.get(id, {})
	if pr.is_empty():
		return
	match String(pr.get("kind", "")):
		"bolt":
			play("staff_spore" if String(pr.get("element", "")) in ["nature", "spore", "poison"] else "staff_ember", pr["pos"])
		"charm":
			play("capture_throw", pr["pos"])
		"flame":
			play("fire_breath", pr["pos"])


func _on_tile(x: int, y: int, old_id: int, new_id: int) -> void:
	var pos := Vector2((x + 0.5) * 16.0, (y + 0.5) * 16.0)
	if old_id == 0 and new_id != 0:
		play("place_torch" if String(Registry.tile_def(new_id).get("style", "")) == "torch" else "place_block", pos)
	elif old_id != 0 and new_id == 0:
		var d := Registry.tile_def(old_id)
		var style := String(d.get("style", ""))
		if style in ["log", "leaves", "torch"]:
			return
		play("break_stone" if style in ["ore", "block"] and String(d.get("id", "")) not in ["dirt", "grass"] else "break_block", pos)


func _on_object(ev: Dictionary) -> void:
	match String(ev.get("t", "")):
		"placed":
			play("place_block")
		"door":
			play("door_open" if String(ev.get("state", "")) == "open" else "door_close")
		"chest_open":
			play("chest_open")
		"chest_close":
			play("chest_close")
		"spawn_set":
			play("sleep_bed")


func _on_notice(pid: int, text: String, kind: String) -> void:
	if pid != local_pid:
		return
	if text.begins_with("Quest complete"):
		play("quest_done")
	elif kind == "warn":
		play("ui_error")
	elif kind == "good":
		play("notice")


func _on_ability(ev: Dictionary) -> void:
	var pos: Vector2 = ev.get("pos", Vector2.INF)
	match String(ev.get("t", "")):
		"breath":
			play("fire_breath", pos)
		"dig_start":
			play("mole_dig", pos)
		"mount":
			play("mount", pos)
		"flare":
			play("moth_flare", pos)
		"transform":
			play("shapeshift", pos)
		"revert":
			play("shapeshift_end", pos)
		"charge":
			play("boar_charge", pos)
		"shield_up":
			play("boar_shield", pos)
		"launch":
			play("toad_launch", pos)
		"bounce":
			play("toad_bounce", pos)
		"ore_ping":
			play("crystal_ping", pos)
		"climb", "cling":
			play("crawler_climb", pos)
		"shield_block", "charge_hit":
			play("hit_crit", pos)
		"form_attack":
			play("hit_flesh", pos)


func _on_creature_attack(id: int, _attack: String) -> void:
	var c: CreatureState = sim.creatures.get(id)
	if c == null:
		return
	var key := String({"slime": "slime_hop", "hollow_husk": "husk_idle", "cave_bat": "bat_screech", "moss_crawler": "crawler_skitter",
		"burrow_mole": "mole_squeak", "glow_moth": "moth_flutter", "moss_elk": "elk_snort", "root_crawler": "crawler_skitter",
		"shell_boar": "boar_snort", "spore_toad": "toad_croak", "crystal_bat": "crystal_chime", "ember_fox": "fox_idle", "grove_sapling": "hit_wood"}.get(c.kind, ""))
	if key != "":
		play(key, c.center())


func _on_story(ev: Dictionary) -> void:
	match String(ev.get("t", "")):
		"boss_awake":
			play("boss_intro_roar")
		"boss_slam", "boss_emerge":
			play("boss_slam", ev.get("pos", Vector2.INF))
		"boss_attack":
			var k := String({"root_spikes": "boss_spikes", "vine_sweep": "boss_vine", "spore_cloud": "boss_spore", "seed_volley": "boss_seed",
				"summon": "boss_summon", "root_eruption": "boss_eruption", "root_slam": "boss_roar", "burrow": "boss_burrow", "charge": "boss_charge", "slam": "boss_roar"}.get(String(ev.get("attack", "")), "boss_roar"))
			play(k)
		"boss_burrow":
			play("boss_burrow")
		"boss_charge":
			play("boss_charge")
		"boss_summon":
			play("boss_summon")
		"boss_phase":
			play("boss_phase")
		"boss_interrupted":
			play("boss_stagger")
		"boss_defeated":
			play("boss_defeat")
			_victory_t = 12.0
		"cutscene", "dialogue":
			pass
		"banner":
			if String(ev.get("kind", "")) == "victory":
				play("quest_done")
		"note", "item_given":
			play("notice")
		"place_found":
			play("notice")

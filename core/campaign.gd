class_name Campaign
extends RefCounted
## Story layer of the demo (step 4b), owned by the Simulation. NO nodes.
## Holds the boss fight, the Blight, the quest log, the guide NPC, lore, notes,
## cutscene triggers and map markers. Everything a player does here is a command
## (Simulation.submit_command -> command()) and everything that happens is a
## `story_event` dictionary with a `pid` (0 = everyone), so a co-op host forwards the
## same events a local view shows. Content: data/boss.json, blight.json,
## quests.json, story.json.

signal story_event(ev: Dictionary)

const T := Registry.TILE_SIZE

static var data: Dictionary = {}  # boss, blight, quests, story

var sim: Simulation
var structures: Structures
var boss: BossSystem
var blight: Blight
var miniboss: MiniBoss  # step 7: landmark mini-bosses
var quests: Quests
var world_flags: Dictionary = {}
var player_flags: Dictionary = {}  # pid -> {flag: true}
var markers: Array = []  # player markers [{id, owner, pos, label}]
var places: Dictionary = {}  # discovered places: kind -> pos (mushroom ...)
var talk_count: Dictionary = {}  # pid -> times talked to the guide
var _pending: Array = []  # delayed events [{t, ev}]
var _next_marker := 1


## Loads the step 4b data files and registers the boss creatures and Hollowed variants
## into the Registry (idempotent; Registry.reload() clears them, so this re-adds them).
static func load_data() -> void:
	Registry.ensure_loaded()
	if data.is_empty() or not Registry.creatures.has("grove_guardian"):
		data = {
			"boss": Registry._read_json("boss.json"),
			"blight": Registry._read_json("blight.json"),
			"quests": Registry._read_json("quests.json"),
			"story": Registry._read_json("story.json"),
		}
		data["story"]["notes"].merge(Registry._read_json("notes_step7.json").get("notes", {}))
		for c in data["boss"].get("creatures", []):
			if not Registry.creatures.has(c["id"]):
				Registry.creatures[c["id"]] = c
		Blight.register_variants(data["blight"])


func _init(p_sim: Simulation) -> void:
	sim = p_sim
	load_data()
	structures = Structures.new(sim.world, data["boss"], data["story"])
	structures.landmarks.attach(sim)
	miniboss = MiniBoss.new(self)
	boss = BossSystem.new(self, data["boss"])
	blight = Blight.new(self, data["blight"])
	quests = Quests.new(self, data["quests"])
	sim.player_added.connect(_on_player_added)
	# Step 4a crafting feeds quests: "craft" plus "craft_<recipe id>".
	sim.crafted.connect(func(pid: int, recipe_id: String, _n: int) -> void:
		quests.event(pid, "craft")
		quests.event(pid, "craft_" + recipe_id))


func story() -> Dictionary:
	return data["story"]


func emit_event(ev: Dictionary) -> void:
	story_event.emit(ev)


## Story text with the names filled in ({King}, {king}, {tree}, ...): renaming the
## Hollow King is one edit in data/story.json.
func text(s: String) -> String:
	var names: Dictionary = story()["names"]
	for k in names:
		s = s.replace("{" + k + "}", String(names[k]))
	return s


func line(key: String) -> String:
	return text(String(story()["boss_lines"].get(key, key)))


## Resolves speaker ids for the view: [{name, color, text}].
func resolve(lines: Array) -> Array:
	var out: Array = []
	var sp: Dictionary = story()["speakers"]
	for l in lines:
		var s: Dictionary = sp.get(String(l.get("s", "narrator")), sp["narrator"])
		out.append({"name": text(String(s["name"])), "color": String(s["color"]), "text": text(String(l["text"]))})
	return out


func world_flag(f: String) -> bool:
	return bool(world_flags.get(f, false))


func player_flag(pid: int, f: String) -> bool:
	return bool(player_flags.get(pid, {}).get(f, false))


func set_player_flag(pid: int, f: String) -> void:
	if not player_flags.has(pid):
		player_flags[pid] = {}
	if player_flags[pid].get(f, false):
		return
	player_flags[pid][f] = true
	quests.check_flags(pid)


func set_world_flag(f: String) -> void:
	world_flags[f] = true
	for pid in sim.players:
		quests.check_flags(pid)


## Gives items straight to a player (drops what does not fit at their feet).
func give(p: PlayerState, item: String, n: int) -> void:
	if Registry.item_def(item).is_empty() or n <= 0:
		return
	var left := p.inventory.add(item, n)
	if left > 0:
		sim._spawn_drop(item, left, p.center(), Vector2(0, -120), 0.5)
	sim.inventory_changed.emit(p.id)
	emit_event({"t": "item_given", "pid": p.id, "item": item, "n": n})


# ------------------------------------------------------------------- tick

func tick(dt: float) -> void:
	structures.landmarks.tick(dt)
	miniboss.tick(dt)
	boss.tick(dt)
	blight.tick(dt)
	quests.tick(dt)
	for pid in sim.players:
		if not player_flag(pid, "intro_seen"):
			set_player_flag(pid, "intro_seen")
			cutscene(pid, "intro")
	if not _pending.is_empty():
		var keep: Array = []
		for e in _pending:
			e["t"] = float(e["t"]) - dt
			if e["t"] <= 0.0:
				emit_event(e["ev"])
			else:
				keep.append(e)
		_pending = keep


func cutscene(pid: int, id: String) -> void:
	emit_event({"t": "cutscene", "pid": pid, "id": id, "lines": resolve(story()["cutscenes"][id])})


func _on_player_added(pid: int) -> void:
	quests._ps(pid)


func on_zone(pid: int, zone: String) -> void:
	if zone == "mushroom" and not places.has("mushroom"):
		places["mushroom"] = sim.players[pid].center()
		emit_event({"t": "place_found", "pid": pid, "kind": "mushroom"})


func on_boss_defeated(kind: String, winners: Array, _pos: Vector2) -> void:
	set_world_flag("boss_" + kind)
	emit_event({"t": "banner", "pid": 0, "text": line("victory"), "kind": "victory"})
	emit_event({"t": "boss_defeated", "kind": kind, "winners": winners})
	for pid in winners:
		sim.notice.emit(pid, "Loot: Guardian Seed Charms, Thornroot Blade, Guardian's Bark, Heartwood Embers", "good")
	blight.set_stage(maxi(blight.stage, 1))
	for pid in sim.players:
		quests.check_flags(pid)
		_pending.append({"t": 3.5, "ev": {"t": "cutscene", "pid": pid, "id": "boss_victory", "lines": resolve(story()["cutscenes"]["boss_victory"])}})


# --------------------------------------------------------------- commands

## Commands the Simulation does not know itself. Returns true if applied.
## ("interact_nearby" = the E key; step 4a's "interact" with tile coordinates is the
## right-click on chests/doors and is a different command.)
func command(p: PlayerState, cmd: Dictionary) -> bool:
	match String(cmd.get("t", "")):
		"interact_nearby":
			return interact(p)
		"talk":
			return talk(p)
		"quest_track":
			return quests.track(p.id, String(cmd.get("id", "")))
		"map_marker_add":
			return add_marker(p, cmd.get("pos", p.center()), String(cmd.get("label", "")))
		"map_marker_remove":
			return remove_marker(p, int(cmd.get("id", 0)))
		"debug_boss_tp", "debug_ruin_tp", "debug_boss_phase", "debug_blight":
			return _debug(p, cmd)
	return false


## What is within reach of the player's hands: "guide", "lore_stone", "boss_seal" or "".
func interactable(p: PlayerState) -> String:
	var rng := float(story()["interact_range"]) * T
	if p.center().distance_to(structures.guide_pos + Vector2(0, -20)) <= float(story()["guide_npc"]["talk_range"]) * T:
		return "guide"
	var rs := Vector2((structures.root_stone.x + 0.5) * T, structures.root_stone.y * T)
	if p.center().distance_to(rs) <= rng:
		return "lore_stone"
	var seal := Vector2((structures.seal_tile.x + 0.5) * T, structures.seal_tile.y * T)
	if boss.state == "dormant" and p.center().distance_to(seal) <= rng + T:
		return "boss_seal"
	return ""


## E: talk / read / wake, otherwise the old mount toggle.
func interact(p: PlayerState) -> bool:
	if p.dead:
		return false
	match interactable(p):
		"guide":
			return talk(p)
		"lore_stone":
			return read_root_stone(p)
		"boss_seal":
			return boss.start_fight()
	return sim.combat.abilities.toggle_mount(p.id)


func talk(p: PlayerState) -> bool:
	var g: Dictionary = story()["guide"]
	var n := int(talk_count.get(p.id, 0))
	talk_count[p.id] = n + 1
	if not player_flag(p.id, "met_guide"):
		emit_event({"t": "dialogue", "pid": p.id, "lines": resolve(g["first"]), "who": "guide"})
		give(p, "note_oath", 1)
		set_player_flag(p.id, "met_guide")
		return true
	var lines: Array = []
	for h in g["hints"]:
		var qid := String(h["unless"])
		if not quests.is_visible(qid) or quests.is_done(p.id, qid):
			continue
		var hl: Array = h["lines"]
		lines.append({"s": "guide", "text": hl[n % hl.size()]})
		break
	if lines.is_empty():
		lines.append({"s": "guide", "text": g["done"][n % g["done"].size()]})
	if n % 3 == 2:
		var rec: Array = g["recipes"]
		lines.append({"s": "guide", "text": rec[(n / 3) % rec.size()]})
	emit_event({"t": "dialogue", "pid": p.id, "lines": resolve(lines), "who": "guide"})
	return true


func read_root_stone(p: PlayerState) -> bool:
	emit_event({"t": "dialogue", "pid": p.id, "lines": resolve(story()["root_stone"]), "who": "stone"})
	if not player_flag(p.id, "read_root_stone"):
		give(p, "note_ledger", 1)
		set_player_flag(p.id, "read_root_stone")
	return true


## Left click with an item that has a `use` block (notes, Heartwood Ember).
func use_item(p: PlayerState, item: Dictionary, aim: Vector2) -> bool:
	var u: Dictionary = item.get("use", {})
	if p.use_cd > 0.0:
		return false
	match String(u.get("type", "")):
		"read":
			p.use_cd = 0.4
			var note: Dictionary = story()["notes"].get(String(u["note"]), {})
			if note.is_empty():
				return false
			emit_event({"t": "note", "pid": p.id, "title": text(String(note["title"])), "text": text(String(note["text"]))})
			set_player_flag(p.id, "read_" + String(u["note"]))
			return true
		"cleanse":
			p.use_cd = float(u.get("cooldown", 0.6))
			if p.center().distance_to(aim) > float(u.get("reach", 9)) * T:
				sim.notice.emit(p.id, "Too far away", "warn")
				return false
			var res := blight.cleanse(aim, float(u.get("radius", 5)), p.id)
			if int(res["tiles"]) == 0:
				sim.notice.emit(p.id, "There is no Blight there", "warn")
				return false
			p.inventory.remove_from_slot(p.selected_slot, 1)
			sim.inventory_changed.emit(p.id)
			quests.event(p.id, "cleanse", int(res["tiles"]))
			if int(res["hearts"]) > 0:
				quests.event(p.id, "heart_cleansed", int(res["hearts"]))
				sim.notice.emit(p.id, "Blight Heart destroyed! (%d left)" % blight.living_hearts().size(), "good")
			else:
				sim.notice.emit(p.id, "Cleansed %d tiles of Blight" % int(res["tiles"]), "good")
			return true
	return false


# ---------------------------------------------------------------- markers

## Every marker this player should see: places (auto) + everyone's own markers.
func markers_for(pid: int) -> Array:
	var out: Array = []
	var pl: Dictionary = story()["places"]
	var mk := func(kind: String, pos: Vector2, label: String = "", id: int = 0, owner: int = 0) -> void:
		var d: Dictionary = pl.get(kind, pl["player"])
		out.append({"kind": kind, "pos": pos, "label": label if label != "" else String(d["label"]), "color": String(d["color"]), "id": id, "owner": owner})
	mk.call("guide", structures.guide_pos + Vector2(0, -16))
	if player_flag(pid, "met_guide") or world_flag("boss_grove_guardian"):
		if not boss.defeated():
			mk.call("arena", structures.arena_center_px() + Vector2(0, -32))
		if not player_flag(pid, "read_root_stone"):
			mk.call("ruin", structures.ruin_center_px())
	if places.has("mushroom"):
		mk.call("mushroom", places["mushroom"])
	for h in blight.living_hearts():
		mk.call("heart", blight.heart_px(h))
	for m in markers:
		mk.call("player", m["pos"], String(m["label"]), int(m["id"]), int(m["owner"]))
	return out


func add_marker(p: PlayerState, pos, label: String) -> bool:
	if not (pos is Vector2) or not is_finite(pos.x) or not is_finite(pos.y):
		return false
	var mine := markers.filter(func(m): return int(m["owner"]) == p.id)
	if mine.size() >= int(story().get("max_player_markers", 12)):
		markers.erase(mine[0])
	pos = Vector2(clampf(pos.x, 0.0, sim.world.width * T), clampf(pos.y, -200.0, sim.world.height * T))
	var m := {"id": _next_marker, "owner": p.id, "pos": pos, "label": label if label != "" else "%s %d" % [p.display_name, _next_marker]}
	_next_marker += 1
	markers.append(m)
	emit_event({"t": "markers_changed"})
	return true


func remove_marker(p: PlayerState, id: int) -> bool:
	for m in markers:
		if int(m["id"]) == id and int(m["owner"]) == p.id:
			markers.erase(m)
			emit_event({"t": "markers_changed"})
			return true
	return false


# ------------------------------------------------------------------ debug

func _debug(p: PlayerState, cmd: Dictionary) -> bool:
	if not bool(Registry.game.get("debug_commands", false)) or not p.admin:
		return false
	match String(cmd["t"]):
		"debug_boss_tp":
			_teleport(p, Vector2((structures.arena_x0 + 3) * T, structures.arena_floor * T))
			sim.notice.emit(p.id, "Teleported to the Grove arena (F11 wakes the Guardian)", "info")
			return true
		"debug_ruin_tp":
			_teleport(p, Vector2((structures.ruin_cx + 3) * T, structures.ruin_floor * T))
			sim.notice.emit(p.id, "Teleported to the Sunken Archive", "info")
			return true
		"debug_boss_phase":
			return boss.debug_next_phase()
		"debug_blight":
			blight.set_stage(blight.stage + 1)
			for h in blight.living_hearts():
				h["t"] = maxf(float(h["t"]), 60.0)
				for i in 6:
					blight.spread_heart(h)
			give(p, "heartwood_ember", 3)
			sim.notice.emit(p.id, "Blight stage %d (+3 Heartwood Embers)" % blight.stage, "info")
			return true
	return false


func _teleport(p: PlayerState, feet: Vector2) -> void:
	if p.form_cid != 0:
		sim.combat.forms.revert(p.id, "player")
	if p.mount_cid != 0:
		sim.combat.abilities.dismount(p.id, "teleport")
	p.pos = Vector2(feet.x + (T - p.size.x) * 0.5, feet.y - p.size.y - 1.0)
	p.vel = Vector2.ZERO
	for i in 8:  # never inside a block (lantern posts, ledges...)
		if not TilePhysics.hits_solid(sim.world, p.pos, p.size):
			break
		p.pos.x += T * (1 if i % 2 == 0 else -1) * (i + 1)
	if p.summoned_id != 0:
		var c: CreatureState = sim.creatures.get(p.summoned_id)
		if c != null:
			c.pos = p.pos + Vector2(-30, p.size.y - c.size.y)
			c.vel = Vector2.ZERO
	# Generate the chunks around the destination right away.
	var cx := int(p.center().x / T) >> WorldData.CHUNK_SHIFT
	var cy := int(p.center().y / T) >> WorldData.CHUNK_SHIFT
	for dy in range(-1, 2):
		for dx in range(-2, 3):
			var x := cx + dx
			var y := cy + dy
			if x >= 0 and y >= 0 and x < sim.world.chunks_wide() and y < sim.world.chunks_high():
				sim.world.get_chunk(x, y)


# ------------------------------------------------------------------- save

func to_dict() -> Dictionary:
	var pf := {}
	for pid in player_flags:
		pf[str(pid)] = player_flags[pid].duplicate()
	var mk: Array = []
	for m in markers:
		mk.append({"id": m["id"], "owner": m["owner"], "x": m["pos"].x, "y": m["pos"].y, "label": m["label"]})
	var pl := {}
	for k in places:
		pl[k] = [places[k].x, places[k].y]
	return {"world_flags": world_flags.duplicate(), "player_flags": pf, "markers": mk, "places": pl,
		"boss": boss.to_dict(), "blight": blight.to_dict(), "quests": quests.to_dict()}


func from_dict(d: Dictionary) -> void:
	if d.is_empty():
		return
	world_flags = d.get("world_flags", {}).duplicate()
	for k in d.get("player_flags", {}):
		player_flags[int(k)] = d["player_flags"][k].duplicate()
	markers = []
	for m in d.get("markers", []):
		markers.append({"id": int(m["id"]), "owner": int(m["owner"]), "pos": Vector2(float(m["x"]), float(m["y"])), "label": String(m["label"])})
		_next_marker = maxi(_next_marker, int(m["id"]) + 1)
	for k in d.get("places", {}):
		places[k] = Vector2(float(d["places"][k][0]), float(d["places"][k][1]))
	boss.from_dict(d.get("boss", {}))
	blight.from_dict(d.get("blight", {}))
	quests.from_dict(d.get("quests", {}))
	for pid in sim.players:
		quests.check_flags(pid)

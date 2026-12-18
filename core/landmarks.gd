class_name Landmarks
extends RefCounted
## Step 7: the six landmarks (Ruined Library, Warden's Cabin, Sunken Shrine, Dungeon, Treasure Vault,
## Mushroom Hut) plus the biome minis (Marsh Crypt, Spirit Gate Shrine, Brass Overseer's Hall).
## Stamps live in data/landmarks.json (ASCII grids, see tools/step7/landmarks.py). Like Structures
## this is a pure function of the world seed and size: every machine computes the same places, the
## tiles are NOT edits (never saved), chest loot is rolled deterministically on first open.
## Runtime parts (monster populations, mini-boss gates, discovery notices) live in tick().

const T := Registry.TILE_SIZE

static var _defs_cache: Array = []

var world: WorldData
var st: Structures
var sim: Simulation = null
var placed: Array = []  # [{idx, id, name, def, x0, y0, w, h, rect(Rect2i), gates(Array[Vector2i]), boss(Vector2), spawns(Array[Vector2]), ...}]
var chest_tables: Dictionary = {}  # edit key of a chest's top-left cell -> loot table id
var active := false

var _cells: Dictionary = {}
var _walls: Dictionary = {}
var _surface: Dictionary = {}
var _runtime: Dictionary = {}  # idx -> {next_spawn, spawned: {marker -> cid}, boss_cid, discovered: {pid: true}, gates_closed}
var _t := 0.0
var _scan_t := 0.0


static func defs() -> Array:
	if _defs_cache.is_empty():
		_defs_cache = Registry._read_json("landmarks.json").get("landmarks", [])
	return _defs_cache


static func def_of(id: String) -> Dictionary:
	for d in defs():
		if String(d["id"]) == id:
			return d
	return {}


func _init(p_world: WorldData, p_st: Structures) -> void:
	world = p_world
	st = p_st
	active = world.width >= Structures.MIN_WIDTH
	if not active:
		return
	for d in defs():
		match String(d["kind"]):
			"surface":
				if d["place"].has("biomes") and d["place"].has("per_biome"):
					_place_in_biome(d)
				else:
					_place_spread(d)
			"underground":
				_place_spread(d)
			"cavern":
				_place_caverns(d)
			"hall":
				_place_hall(d)
	var gen := world.generator
	for lm in placed:
		gen.blocked_rects.append(lm["rect"].grow(1))
	world.add_structure_tiles(_cells, _surface)
	world.add_walls(_walls)
	_cells = {}
	_walls = {}


func _h(a: int, b: int) -> int:
	return absi((a * 73856093) ^ (b * 19349663) ^ (world.seed_value * 83492791)) & 0x3fffffff


func _key(x: int, y: int) -> int:
	return WorldData.edit_key(x, y)


# ------------------------------------------------------------------ placement

func _free(x0: int, y0: int, w: int, h: int, margin: int, surface_only: bool) -> bool:
	var r := Rect2i(x0, y0, w, h).grow(margin)
	for lm in placed:
		if (lm["rect"] as Rect2i).intersects(r):
			return false
	var gen := world.generator
	# boss arena, ruin and its stairs, spawn
	if x0 + w > st.arena_x0 - 14 and x0 < st.arena_x1 + 14:
		return false
	if x0 + w > st.ruin_x0 - 8 and x0 < st.ruin_x1 + 48:
		return false
	var spx := gen.spawn_point().x
	if x0 + w > spx - 12 and x0 < spx + 12 and surface_only:
		return false
	for z in gen._zones:
		var cx := float(z["cx"])
		if float(x0 + w) > cx - 14.0 and float(x0) < cx + 14.0:
			return false  # the entrance shafts into the Glow Mushroom Caverns
	if gen.cw_active and x0 + w > gen.cw_x0 - 10 and x0 < gen.cw_x1 + 10 and (surface_only or y0 + h > gen._cw_y0() - 40):
		return false
	if y0 + h > world.height - 10 or x0 < 6 or x0 + w >= world.width - 6:
		return false
	return true


func _place_spread(d: Dictionary) -> void:
	var p: Dictionary = d["place"]
	var n := maxi(1, roundi(float(p["count"]) * float(world.width) / 1024.0))
	var w := int(d["w"])
	var h := int(d["h"])
	var gen := world.generator
	var start := int(p.get("start", 100))
	var span := float(world.width - start - 70 - w)
	var surface := String(d["kind"]) == "surface"
	for k in n:
		var base := start + int(span * (float(k) + 0.5) / float(n))
		var jit := int(p.get("jitter", 40))
		for attempt in 28:
			var off := ((attempt + 1) / 2) * 6 * (1 if attempt % 2 == 0 else -1)
			var x0 := base + off + (_h(k, attempt + String(d["id"]).hash()) % maxi(1, jit * 2 + 1)) - jit if attempt == 0 else base + off
			x0 = clampi(x0, 8, world.width - w - 8)
			if surface:
				var sx0 := x0
				if absi((x0 + w / 2) - gen.spawn_point().x) < int(p.get("min_spawn", 0)):
					continue
				var ok_biome := true
				var bl: Array = p.get("biomes", [])
				if not bl.is_empty() and not bl.has(gen.surface_biome(x0 + w / 2)):
					ok_biome = false
				if not ok_biome:
					continue
				var lo := 9999
				var hi := -9999
				var sum := 0
				for x in range(sx0, sx0 + w):
					var sh := gen.surface_height(x)
					lo = mini(lo, sh)
					hi = maxi(hi, sh)
					sum += sh
				if hi - lo > 9:
					continue
				var gy := int(round(float(sum) / float(w)))
				var y0 := gy - int(d["ground_row"])
				if y0 < 4 or not _free(x0, y0, w, h, 6, true):
					continue
				_stamp(d, k, x0, y0, gy)
				break
			else:
				var cxm := x0 + w / 2
				var sh2 := gen.surface_height(cxm)
				var dr: Array = p["depth"]
				var depth := int(dr[0]) + _h(k, 313 + attempt) % (int(dr[1]) - int(dr[0]) + 1)
				var y0b := sh2 + depth
				if absi(cxm - gen.spawn_point().x) < int(p.get("min_spawn", 0)):
					continue
				if not _free(x0, y0b, w, h, 8, false):
					continue
				_stamp(d, k, x0, y0b, -1)
				break


func _place_in_biome(d: Dictionary) -> void:
	var p: Dictionary = d["place"]
	var gen := world.generator
	var w := int(d["w"])
	var h := int(d["h"])
	var want: String = String(p["biomes"][0])
	var n := int(p.get("per_biome", 1))
	if want == "clockwork":
		return
	var cols: Array = []
	for x in range(10, world.width - w - 10):
		if gen.surface_biome(x) == want and gen.surface_biome(x + w) == want:
			cols.append(x)
	if cols.is_empty():
		return
	for k in n:
		for attempt in 30:
			var x0: int = cols[(_h(k * 7 + attempt, String(d["id"]).hash()) % cols.size())]
			var lo := 9999
			var hi := -9999
			var sum := 0
			for x in range(x0, x0 + w):
				lo = mini(lo, gen.surface_height(x))
				hi = maxi(hi, gen.surface_height(x))
				sum += gen.surface_height(x)
				if gen._pool_depth(x) > 0:
					hi = 9999
			if hi - lo > 6:
				continue
			var gy := int(round(float(sum) / float(w)))
			var y0 := gy - int(d["ground_row"])
			if not _free(x0, y0, w, h, 8, true):
				continue
			_stamp(d, k, x0, y0, gy)
			break


func _place_caverns(d: Dictionary) -> void:
	var gen := world.generator
	var mc: Dictionary = gen.w2["mushroom"]
	var w := int(d["w"])
	var h := int(d["h"])
	var zi := 0
	for z in gen._zones:
		var best := Vector2i(-1, -1)
		var best_score := -1
		for attempt in 160:
			var x0 := int(float(z["cx"]) + (float(_h(zi * 50 + attempt, 91) % 1000) / 1000.0 - 0.5) * float(z["hw"]) * 1.4) - w / 2
			var sh := gen.surface_height(x0 + w / 2)
			var yy := sh + int(mc["min_depth"]) + 10 + _h(zi * 50 + attempt, 92) % (int(mc["max_depth"]) - int(mc["min_depth"]) - 24)
			# score: air above the floor row, solid at the floor row
			var air := 0
			var solid := 0
			for dx in range(0, w, 2):
				for dy in range(0, int(d["ground_row"]), 2):
					if gen.tile_at(x0 + dx, yy - int(d["ground_row"]) + dy) == 0:
						air += 1
				if Registry.solid[gen.tile_at(x0 + dx, yy + 1)] == 1:
					solid += 1
			var score := air * 2 + solid * 3
			if score > best_score and _free(x0, yy - int(d["ground_row"]), w, h, 4, false):
				best_score = score
				best = Vector2i(x0, yy - int(d["ground_row"]))
		if best.x >= 0:
			_stamp(d, zi, best.x, best.y, -1)
		zi += 1


func _place_hall(d: Dictionary) -> void:
	var gen := world.generator
	if not gen.cw_active:
		return
	var o := gen.cw_overseer_origin()
	_stamp(d, 0, o.x, o.y, -1)


# ------------------------------------------------------------------ stamping

func _stamp(d: Dictionary, k: int, x0: int, y0: int, ground_y: int) -> void:
	var w := int(d["w"])
	var h := int(d["h"])
	var gen := world.generator
	var legend: Dictionary = d["legend"]
	var rows: Array = d["rows"]
	var idx := placed.size()
	var lm := {"idx": idx, "id": String(d["id"]), "name": String(d["name"]), "area": String(d.get("area", d["id"])), "def": d, "x0": x0, "y0": y0, "w": w, "h": h,
		"rect": Rect2i(x0, y0, w, h), "gates": [], "boss": Vector2.ZERO, "spawns": [], "ground_y": ground_y}
	# terrain under and around a surface stamp
	if ground_y >= 0:
		var cy_air_top := y0
		for dx in w:
			var x := x0 + dx
			var sh := gen.surface_height(x)
			for y in range(mini(sh, y0), ground_y):
				_cells[_key(x, y)] = 0
			# fill dirt down to the old ground under the building
			for y in range(ground_y, sh + 2):
				_cells[_key(x, y)] = Registry.tile_id("dirt")
			_cells[_key(x, ground_y)] = Registry.tile_id("dirt")
			_surface[x] = gy_top(d, x - x0, y0)
	if String(d.get("kind", "")) == "cavern":
		# a flat shelf of cavern floor on both sides so the doors can be reached from the cave
		var gy := y0 + int(d["ground_row"])
		var shelf := Registry.tile_id("stone")
		for side in [-1, 1]:
			for i in range(1, 5):
				var sx: int = x0 - i if side < 0 else x0 + w - 1 + i
				for yy in range(gy - 7, gy):
					_cells[_key(sx, yy)] = 0
				_cells[_key(sx, gy)] = shelf
				_cells[_key(sx, gy + 1)] = shelf
	var objs: Array = []
	for ry in h:
		var row: String = rows[ry]
		for rx in w:
			var ch := row[rx]
			if ch == " ":
				continue
			var spec: Dictionary = legend[ch]
			var x := x0 + rx
			var y := y0 + ry
			if spec.has("obj"):
				objs.append([x, y, spec])
				if spec.has("wall"):
					_walls[_key(x, y)] = Registry.tile_id(String(spec["wall"]))
				continue
			_cells[_key(x, y)] = Registry.tile_id(String(spec.get("tile", "air")))
			if spec.has("wall"):
				_walls[_key(x, y)] = Registry.tile_id(String(spec["wall"]))
			if spec.has("boss"):
				lm["boss"] = Vector2((x + 0.5) * T, (y + 1) * T)
			if spec.has("spawn"):
				lm["spawns"].append({"kind": String(spec["spawn"]), "pos": Vector2((x + 0.5) * T, (y + 1) * T)})
			if spec.has("sfx"):
				lm["center"] = Vector2((x + 0.5) * T, (y + 0.5) * T)
	for o in objs:
		var spec: Dictionary = o[2]
		var kind := String(spec["obj"])
		var od: Dictionary = Registry.object_def(kind)
		var sz: Array = od["size"]
		for dy in int(sz[1]):
			for dx in int(sz[0]):
				_cells[_key(o[0] + dx, o[1] + dy)] = Registry.object_tile(kind, String(spec.get("state", "idle")), dx, dy)
		if String(od.get("interact", "")) == "chest" and spec.has("table"):
			chest_tables[_key(o[0], o[1])] = String(spec["table"])
	for g in d.get("gates", []):
		lm["gates"].append(Vector2i(x0 + int(g[0]), y0 + int(g[1])))
	lm["puzzle"] = d.get("puzzle")
	if d.get("puzzle") != null:
		lm["door_o"] = Vector2i(x0 + int(d["puzzle"]["door"][0]), y0 + int(d["puzzle"]["door"][1]))
	if not lm.has("center"):
		lm["center"] = Vector2((x0 + w * 0.5) * T, (y0 + h * 0.5) * T)
	# entrance shaft (dungeon) and tunnel (vault)
	if d.has("shaft"):
		var sx := x0 + int(d["shaft"]["x"])
		for dx in int(d["shaft"]["width"]):
			var col := sx + dx
			for y in range(gen.surface_height(col) - 1, y0 + 5):
				_cells[_key(col, y)] = 0
	if d.has("tunnel"):
		for dx in range(1, int(d["tunnel"]["len"]) + 1):
			for dy in range(10, 13):
				_cells[_key(x0 - dx, y0 + dy)] = 0
	placed.append(lm)


## First solid row of column rx of a surface stamp (roof or ground), for sky light.
func gy_top(d: Dictionary, rx: int, y0: int) -> int:
	var rows: Array = d["rows"]
	var legend: Dictionary = d["legend"]
	for ry in int(d["h"]):
		var ch: String = rows[ry][rx]
		if ch == " ":
			continue
		var spec: Dictionary = legend[ch]
		var tid := Registry.tile_id(String(spec.get("tile", "air")))
		if spec.has("obj") or Registry.solid[tid] == 1:
			if spec.has("obj"):
				continue
			return y0 + ry
	return y0 + int(d["h"])


# ------------------------------------------------------------------ queries

func lm_at_tile(x: int, y: int) -> Dictionary:
	for lm in placed:
		if (lm["rect"] as Rect2i).has_point(Vector2i(x, y)):
			return lm
	return {}


## Landmark id (the audio/area id) at a pixel position, "" outside.
func landmark_at(pos: Vector2) -> String:
	var lm := lm_at_tile(floori(pos.x / T), floori(pos.y / T))
	return String(lm.get("area", "")) if not lm.is_empty() else ""


func landmark_of(pos: Vector2) -> Dictionary:
	var tx := floori(pos.x / T)
	var ty := floori(pos.y / T)
	for lm in placed:
		if lm["rect"].has_point(Vector2i(tx, ty)):
			return lm
	return {}


func chest_table(ox: int, oy: int) -> String:
	return String(chest_tables.get(_key(ox, oy), ""))


## Teleport targets for the test panel: [{name, x, y}] (tile coordinates, standing spot).
func places() -> Array:
	var out: Array = []
	var total := {}
	for lm in placed:
		total[lm["id"]] = int(total.get(lm["id"], 0)) + 1
	var counts := {}
	for lm in placed:
		var id := String(lm["id"])
		counts[id] = int(counts.get(id, 0)) + 1
		var c: Vector2 = lm["center"]
		var nm := String(lm["name"])
		if int(total[id]) > 1:
			nm = "%s %d" % [nm, counts[id]]
		out.append({"name": nm, "x": floori(c.x / T), "y": floori(c.y / T), "id": id})
	return out


func nearest(id: String, from_px: Vector2) -> Dictionary:
	var best := {}
	var bd := 1e18
	for lm in placed:
		if String(lm["id"]) == id:
			var d: float = (lm["center"] as Vector2).distance_to(from_px)
			if d < bd:
				bd = d
				best = lm
	return best


# ------------------------------------------------------------------ runtime

func attach(p_sim: Simulation) -> void:
	sim = p_sim
	sim.creature_died.connect(_on_creature_died)


func _rt(idx: int) -> Dictionary:
	if not _runtime.has(idx):
		_runtime[idx] = {"next_spawn": 0.0, "spawned": {}, "boss_cid": 0, "discovered": {}, "gates_closed": false, "defeated": false}
	return _runtime[idx]


func tick(dt: float) -> void:
	if not active or sim == null:
		return
	_t += dt
	_scan_t += dt
	if _scan_t < 0.5:
		return
	_scan_t = 0.0
	for pid in sim.players:
		var p: PlayerState = sim.players[pid]
		if p.dead:
			continue
		var tx := floori(p.center().x / T)
		var ty := floori(p.center().y / T)
		for lm in placed:
			var r: Rect2i = lm["rect"]
			var near := r.grow(int(lm["def"].get("spawn_radius", 38))).has_point(Vector2i(tx, ty))
			if not near:
				continue
			var rt := _rt(int(lm["idx"]))
			if r.has_point(Vector2i(tx, ty)) and not rt["discovered"].has(pid):
				rt["discovered"][pid] = true
				sim.notice.emit(pid, "Discovered: %s" % String(lm["name"]), "good")
				sim.object_event.emit({"t": "sfx", "sfx": "landmark_discovered", "pos": p.center()})
			_populate(lm, rt, p)
	_update_gates()


func _alive(cid: int) -> bool:
	return cid != 0 and sim.creatures.has(cid)


func _populate(lm: Dictionary, rt: Dictionary, p: PlayerState) -> void:
	var def: Dictionary = lm["def"]
	var boss_kind := String(def.get("boss", ""))
	if boss_kind != "" and not rt["defeated"] and not _alive(int(rt["boss_cid"])) and lm["boss"] != Vector2.ZERO \
			and (lm["rect"] as Rect2i).grow(10).has_point(Vector2i(floori(p.center().x / T), floori(p.center().y / T))):
		if sim.campaign.world_flag("mb_%d_%s" % [lm["idx"], lm["id"]]):
			rt["defeated"] = true
		else:
			var c := sim.combat.spawn_creature(boss_kind, lm["boss"] + Vector2(0, -2), 0, -1, "")
			if c != null:
				c.pos.y = lm["boss"].y - c.size.y - 1.0
				c.pos.x = lm["boss"].x - c.size.x * 0.5
				c.abil["mb_home"] = lm["idx"]
				rt["boss_cid"] = c.id
				var extra := 0
				for q in sim.players.values():
					if (lm["rect"] as Rect2i).grow(14).has_point(Vector2i(floori(q.center().x / T), floori(q.center().y / T))):
						extra += 1
				var mult := 1.0 + float(maxi(0, extra - 1)) * float(c.def().get("miniboss", {}).get("hp_per_extra_player", 0.5))
				c.hp = roundi(float(c.hp) * mult)
				c.hp_max = c.hp
	if _t >= float(rt["next_spawn"]) and not lm["spawns"].is_empty():
		var any := false
		for i in lm["spawns"].size():
			var sp: Dictionary = lm["spawns"][i]
			if _alive(int(rt["spawned"].get(i, 0))):
				continue
			var c2 := sim.combat.spawn_creature(String(sp["kind"]), sp["pos"], 0, -1, "?")
			if c2 != null:
				c2.pos = Vector2(sp["pos"].x - c2.size.x * 0.5, sp["pos"].y - c2.size.y - 1.0)
				rt["spawned"][i] = c2.id
				any = true
		rt["next_spawn"] = _t + float(def.get("spawn_cd", 120)) if not any else _t + float(def.get("spawn_cd", 120))


func _on_creature_died(id: int, _kind: String, pos: Vector2) -> void:
	for lm in placed:
		var rt := _rt(int(lm["idx"]))
		if int(rt["boss_cid"]) == id:
			rt["boss_cid"] = 0
			rt["defeated"] = true
			sim.campaign.set_world_flag("mb_%d_%s" % [lm["idx"], lm["id"]])
			set_gates(lm, false)
			var table := String(Registry.creature_def(_kind).get("miniboss", {}).get("loot", ""))
			if table != "":
				for pid in sim.players:
					var q: PlayerState = sim.players[pid]
					if q.center().distance_to(pos) < 40.0 * T:
						_give_loot(q, table, int(lm["idx"]))
			sim.campaign.emit_event({"t": "miniboss_defeated", "pid": 0, "name": String(Registry.creature_def(_kind).get("name", "")), "pos": pos, "sfx": "secret_found"})
			sim.notice.emit(0, "%s defeated!" % String(Registry.creature_def(_kind).get("name", "")), "good")
			for pid in sim.players:
				sim.notice.emit(pid, "%s defeated!" % String(Registry.creature_def(_kind).get("name", "")), "good")
				Progression.add_xp(sim, pid, 120, "miniboss")


func _give_loot(p: PlayerState, table: String, idx: int) -> void:
	var inv := Inventory.new(24, 0, 0)
	Loot.roll_into(inv, table, world.seed_value + p.id * 17, idx, 1)
	for i in inv.slots.size():
		var s: Dictionary = inv.slots[i]
		if not s.is_empty():
			sim.campaign.give(p, String(s["id"]), int(s["n"]))


## Gates close while a mini-boss fight is on and open when it is over or nobody is near.
func _update_gates() -> void:
	for lm in placed:
		if lm["gates"].is_empty():
			continue
		var rt := _rt(int(lm["idx"]))
		var cid := int(rt["boss_cid"])
		var fighting := false
		if _alive(cid):
			var c: CreatureState = sim.creatures[cid]
			var arena: Rect2i = lm["rect"]
			for p in sim.players.values():
				if not p.dead and arena.has_point(Vector2i(floori(p.center().x / T), floori(p.center().y / T))):
					fighting = true
			fighting = fighting and c.abil.has("mb") and bool(c.abil["mb"].get("engaged", false))
		if fighting != bool(rt["gates_closed"]):
			set_gates(lm, fighting)


func set_gates(lm: Dictionary, closed: bool) -> void:
	var rt := _rt(int(lm["idx"]))
	rt["gates_closed"] = closed
	var gate := Registry.tile_id("boss_gate")
	for g in lm["gates"]:
		var cur := world.get_tile(g.x, g.y)
		if closed and cur == 0:
			world.set_tile(g.x, g.y, gate)
		elif not closed and cur == gate:
			world.set_tile(g.x, g.y, 0)
	sim.object_event.emit({"t": "sfx", "sfx": "bookshelf_slide" if String(lm["id"]) == "library" else "vault_door_close" if closed else "vault_door_open", "pos": lm["center"]})


func boss_of(lm: Dictionary) -> int:
	return int(_rt(int(lm["idx"]))["boss_cid"])


## Is a mini-boss fight running near this position? Used for the mini-boss music.
func fight_near(pos: Vector2) -> bool:
	for lm in placed:
		var cid := int(_rt(int(lm["idx"]))["boss_cid"])
		if cid != 0 and sim != null and sim.creatures.has(cid):
			var c: CreatureState = sim.creatures[cid]
			if c.abil.has("mb") and bool(c.abil["mb"].get("engaged", false)) and c.center().distance_to(pos) < 45.0 * T:
				return true
	return false

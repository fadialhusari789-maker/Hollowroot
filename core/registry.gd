class_name Registry
extends RefCounted
## Static content registry. ALL game content (tiles, items, world-gen, player tuning)
## lives in JSON files under res://data/ and is loaded here, never hard-coded.
##
## Tile ids are numeric at runtime (index in tiles.json, air is always 0) but saves
## and network messages must use the STRING ids so data files can grow safely.

const TILE_SIZE := 16
const DATA_DIR := "res://data/"

static var _loaded := false
static var tiles: Array[Dictionary] = []
static var tile_index: Dictionary = {}
static var items: Dictionary = {}
static var worldgen: Dictionary = {}
static var player: Dictionary = {}
static var game: Dictionary = {}
static var combat: Dictionary = {}
static var creatures: Dictionary = {}  # id -> creature definition (data/creatures.json)
## Extra data files, loaded after the base file (step 4a content lives in its own files so
## parallel work never edits the same JSON). Items with "patch": true are merged into an
## existing item definition instead of replacing it.
const TILE_FILES := ["tiles.json", "tiles_step4a.json", "tiles_step4c.json", "tiles_step7.json"]
const ITEM_FILES := ["items.json", "items_step4a.json", "items_step4c.json", "items_step6b.json", "items_step6c.json", "items_step6d.json", "items_step6dc.json", "items_step7.json"]
const OBJECT_FILES := ["objects.json", "objects_step4c.json", "objects_step7.json", "objects_step6d.json"]
const CREATURE_FILES := ["creatures.json", "creatures_step7.json"]
static var objects: Dictionary = {}  # id -> multi-tile object definition (data/objects.json)

# Flat lookup tables indexed by numeric tile id (hot paths: physics, lighting).
static var solid := PackedByteArray()
static var light_emit := PackedByteArray()
static var hardness := PackedFloat32Array()
static var needs_support := PackedByteArray()
static var ore := PackedByteArray()  # 1 = tile style "ore" (Crystal Bat highlights these)
## Which tool breaks a tile: 0 pickaxe, 1 axe, 2 either (furniture, leaves, wood blocks).
static var tool_kind := PackedByteArray()
## Multi-tile objects (chest, door...) are expanded into one tile id per cell. These arrays
## say which cell of which object a tile is ("" / -1 for ordinary tiles).
static var obj_kind := PackedStringArray()
static var obj_state := PackedStringArray()
static var obj_ox := PackedInt32Array()
static var obj_oy := PackedInt32Array()
## Step 7: back-wall tiles (never solid, drawn behind), hazard behaviour per tile (slow, hurt, plate...).
static var is_wall := PackedByteArray()
static var hazard: Array = []  # tile id -> Dictionary ({} = none)
static var has_hazard := PackedByteArray()
static var _obj_tile := {}  # "kind|state|ox|oy" -> tile id


static func ensure_loaded() -> void:
	if _loaded:
		return
	reload()


static func reload() -> void:
	tiles.clear()
	tile_index.clear()
	items.clear()
	creatures.clear()
	objects.clear()
	_obj_tile.clear()
	_variant_cache.clear()
	for tf in TILE_FILES:
		for t in _read_json(tf).get("tiles", []):
			tile_index[t["id"]] = tiles.size()
			tiles.append(t)
	assert(tiles.size() > 0 and tiles[0]["id"] == "air", "tiles.json must start with 'air'")
	_expand_objects()
	for itf in ITEM_FILES:
		for it in _read_json(itf).get("items", []):
			if it.get("patch", false) and items.has(it["id"]):
				items[it["id"]] = deep_merge(items[it["id"]], it)
			else:
				items[it["id"]] = it
	worldgen = _read_json("worldgen.json")
	player = _read_json("player.json")
	game = _read_json("game.json")
	combat = _read_json("combat.json")
	for cf in CREATURE_FILES:
		for c in _read_json(cf).get("creatures", []):
			creatures[c["id"]] = c
	solid.resize(tiles.size())
	light_emit.resize(tiles.size())
	hardness.resize(tiles.size())
	needs_support.resize(tiles.size())
	ore.resize(tiles.size())
	tool_kind.resize(tiles.size())
	obj_kind.resize(tiles.size())
	obj_state.resize(tiles.size())
	obj_ox.resize(tiles.size())
	obj_oy.resize(tiles.size())
	is_wall.resize(tiles.size())
	has_hazard.resize(tiles.size())
	hazard.clear()
	hazard.resize(tiles.size())
	for i in tiles.size():
		var t: Dictionary = tiles[i]
		solid[i] = 1 if t.get("solid", false) else 0
		light_emit[i] = int(t.get("light", 0))
		hardness[i] = float(t.get("hardness", -1))
		needs_support[i] = 1 if t.get("needs_support", false) else 0
		ore[i] = 1 if t.get("style", "") == "ore" else 0
		tool_kind[i] = {"pickaxe": 0, "axe": 1, "any": 2}.get(String(t.get("tool", "pickaxe")), 0)
		obj_kind[i] = String(t.get("obj", ""))
		obj_state[i] = String(t.get("obj_state", ""))
		obj_ox[i] = int(t.get("ox", -1))
		obj_oy[i] = int(t.get("oy", -1))
		is_wall[i] = 1 if t.get("wall", false) else 0
		has_hazard[i] = 1 if t.has("hazard") else 0
		hazard[i] = t.get("hazard", {})
		if t.has("obj"):
			_obj_tile["%s|%s|%d|%d" % [t["obj"], t["obj_state"], t["ox"], t["oy"]]] = i
	_loaded = true


## One tile per cell of every multi-tile object state (data/objects.json). Cell (ox, oy) is
## counted from the object's top-left. World saves and network messages use the generated
## string ids, so nothing special is needed to store an object.
static func _expand_objects() -> void:
	var defs: Array = []
	for of in OBJECT_FILES:
		defs.append_array(_read_json(of).get("objects", []))
	for o in defs:
		objects[o["id"]] = o
		var sz: Array = o["size"]
		for state in o["states"]:
			var st: Dictionary = o["states"][state]
			for oy in int(sz[1]):
				for ox in int(sz[0]):
					var t := {
						"id": "%s.%s@%d,%d" % [o["id"], state, ox, oy],
						"name": o["name"], "solid": st.get("solid", false),
						"hardness": o.get("hardness", 0.4), "light": st.get("light", 0),
						"style": "object", "obj": o["id"], "obj_state": state, "ox": ox, "oy": oy,
						"tool": "any", "drops": o["item"],
					}
					tile_index[t["id"]] = tiles.size()
					tiles.append(t)


static func object_tile(kind: String, state: String, ox: int, oy: int) -> int:
	ensure_loaded()
	return _obj_tile.get("%s|%s|%d|%d" % [kind, state, ox, oy], 0)


static func object_def(kind: String) -> Dictionary:
	ensure_loaded()
	return objects.get(kind, {})


static func tile_id(name: String) -> int:
	ensure_loaded()
	return tile_index.get(name, 0)


static func tile_name(id: int) -> String:
	ensure_loaded()
	return tiles[id]["id"] if id >= 0 and id < tiles.size() else "air"


static func tile_def(id: int) -> Dictionary:
	ensure_loaded()
	return tiles[id]


static func item_def(id: String) -> Dictionary:
	ensure_loaded()
	return items.get(id, {})


static func creature_def(id: String) -> Dictionary:
	ensure_loaded()
	return creatures.get(id, {})


static var _variant_cache := {}


## Definition of a creature in one of its rare variants ("" = the normal form).
## A variant is a `patch` deep-merged over the base definition (data only).
static func creature_def_v(id: String, variant: String) -> Dictionary:
	ensure_loaded()
	if variant == "":
		return creatures.get(id, {})
	var key := id + ":" + variant
	if _variant_cache.has(key):
		return _variant_cache[key]
	var base: Dictionary = creatures.get(id, {})
	var v := variant_def(id, variant)
	if base.is_empty() or v.is_empty():
		return base
	var merged := deep_merge(base, v.get("patch", {}))
	merged["name"] = v.get("name", base.get("name", id))
	merged["variant_id"] = variant
	_variant_cache[key] = merged
	return merged


static func variant_def(id: String, variant: String) -> Dictionary:
	for v in creatures.get(id, {}).get("variants", []):
		if v["id"] == variant:
			return v
	return {}


static func deep_merge(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := a.duplicate(true)
	for k in b:
		if out.get(k) is Dictionary and b[k] is Dictionary:
			out[k] = deep_merge(out[k], b[k])
		else:
			out[k] = b[k].duplicate(true) if (b[k] is Dictionary or b[k] is Array) else b[k]
	return out


static func _read_json(file: String) -> Dictionary:
	var f := FileAccess.open(DATA_DIR + file, FileAccess.READ)
	assert(f != null, "Missing data file " + file)
	var parsed = JSON.parse_string(f.get_as_text())
	assert(parsed is Dictionary, "Bad JSON in " + file)
	return parsed

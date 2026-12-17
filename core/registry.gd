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

# Flat lookup tables indexed by numeric tile id (hot paths: physics, lighting).
static var solid := PackedByteArray()
static var light_emit := PackedByteArray()
static var hardness := PackedFloat32Array()
static var needs_support := PackedByteArray()
static var ore := PackedByteArray()  # 1 = tile style "ore" (Crystal Bat highlights these)


static func ensure_loaded() -> void:
	if _loaded:
		return
	reload()


static func reload() -> void:
	tiles.clear()
	tile_index.clear()
	items.clear()
	creatures.clear()
	_variant_cache.clear()
	var tdata: Dictionary = _read_json("tiles.json")
	for t in tdata.get("tiles", []):
		tile_index[t["id"]] = tiles.size()
		tiles.append(t)
	assert(tiles.size() > 0 and tiles[0]["id"] == "air", "tiles.json must start with 'air'")
	var idata: Dictionary = _read_json("items.json")
	for it in idata.get("items", []):
		items[it["id"]] = it
	worldgen = _read_json("worldgen.json")
	player = _read_json("player.json")
	game = _read_json("game.json")
	combat = _read_json("combat.json")
	for c in _read_json("creatures.json").get("creatures", []):
		creatures[c["id"]] = c
	solid.resize(tiles.size())
	light_emit.resize(tiles.size())
	hardness.resize(tiles.size())
	needs_support.resize(tiles.size())
	ore.resize(tiles.size())
	for i in tiles.size():
		var t: Dictionary = tiles[i]
		solid[i] = 1 if t.get("solid", false) else 0
		light_emit[i] = int(t.get("light", 0))
		hardness[i] = float(t.get("hardness", -1))
		needs_support[i] = 1 if t.get("needs_support", false) else 0
		ore[i] = 1 if t.get("style", "") == "ore" else 0
	_loaded = true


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

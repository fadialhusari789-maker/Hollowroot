class_name Content
extends RefCounted
## Step 4a content tables that are not tiles or items: crafting recipes, equipment slots and
## set bonuses, the skill tree, XP curve, loot tables and the extra world-gen settings
## (trees, Glow Mushroom Caverns, loot chests). All of it is data under res://data/.

static var _loaded := false
static var recipes: Array = []
static var recipe_by_id: Dictionary = {}
static var station_names: Dictionary = {}
static var categories: Array = []
static var equip_slots: Array = []
static var equip_sets: Dictionary = {}
static var defense_scale := 40.0
const RECIPE_FILES := ["recipes_step4c.json", "recipes_step6d.json"]
static var skills: Dictionary = {}  # node id -> node
static var skill_order: Array = []
static var skill_branches: Array = []
static var respec_cost: Array = []
static var progression: Dictionary = {}
static var loot: Dictionary = {}
static var worldgen: Dictionary = {}


static func ensure_loaded() -> void:
	if _loaded:
		return
	reload()


static func reload() -> void:
	Registry.ensure_loaded()
	var rd := Registry._read_json("recipes.json")
	recipes = rd.get("recipes", [])
	station_names = rd.get("station_names", {})
	categories = rd.get("categories", [])
	for rf in RECIPE_FILES:
		var extra := Registry._read_json(rf)
		recipes.append_array(extra.get("recipes", []))
		station_names.merge(extra.get("station_names", {}))
	recipe_by_id.clear()
	for r in recipes:
		recipe_by_id[r["id"]] = r
	var ed := Registry._read_json("equipment.json")
	equip_slots = ed.get("slots", [])
	equip_sets = ed.get("sets", {})
	equip_sets.merge(Registry._read_json("equipment_step4c.json").get("sets", {}))
	defense_scale = float(ed.get("defense_scale", 40))
	var sd := Registry._read_json("skills.json")
	skill_branches = sd.get("branches", [])
	respec_cost = sd.get("respec_cost", [])
	skills.clear()
	skill_order.clear()
	var demo_rows := {}
	for b in skill_branches:
		demo_rows[b["id"]] = int(b.get("demo_max_row", 999))
	for n in sd.get("nodes", []):
		# Nodes below a branch's demo_max_row are shown but cannot be bought in the demo.
		n["in_demo"] = int(n["row"]) <= int(demo_rows.get(n["branch"], 999))
		skills[n["id"]] = n
		skill_order.append(n["id"])
	progression = Registry._read_json("progression.json")
	loot = Registry._read_json("loot.json").get("tables", {})
	loot.merge(Registry._read_json("loot_step7.json").get("tables", {}))  # step 7 landmark tables
	worldgen = Registry._read_json("worldgen_step4a.json")
	_loaded = true


static func equip_slot(id: String) -> Dictionary:
	ensure_loaded()
	for s in equip_slots:
		if s["id"] == id:
			return s
	return {}


## Which equipment slot an item goes into by default ("" = not equippable).
static func slot_for_item(item_id: String, p_equip: Dictionary = {}) -> String:
	ensure_loaded()
	var d := Registry.item_def(item_id)
	if d.has("armor"):
		return String(d["armor"]["slot"])
	if d.has("accessory"):
		var first_free := ""
		for s in equip_slots:
			if s["kind"] != "accessory":
				continue
			if not p_equip.has(s["id"]) or p_equip[s["id"]].is_empty():
				return s["id"]
			if first_free == "":
				first_free = s["id"]
		return first_free
	return ""

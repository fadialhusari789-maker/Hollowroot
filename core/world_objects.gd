class_name WorldObjects
extends RefCounted
## Multi-tile objects (chests, doors, beds, stations), trees and chest storage.
##
## An object is stored as ordinary tiles, one id per cell ("chest.idle@1,0"), so saves,
## chunk generation and network edits need nothing special. This class knows how to place
## a whole object, break it, flip a door, and keeps the contents of chests. Chests are
## Inventory instances keyed by the tile of their top-left cell.

const T := Registry.TILE_SIZE
const NONE := Vector2i(-1, -1)

var sim: Simulation
var chests: Dictionary = {}  # edit_key(origin) -> Inventory


func _init(p_sim: Simulation) -> void:
	sim = p_sim


static func key_of(o: Vector2i) -> int:
	return WorldData.edit_key(o.x, o.y)


static func key_to_tile(k: int) -> Vector2i:
	return Vector2i(k & 0xFFFFFF, k >> 24)


## Top-left tile of the object that tile (x, y) belongs to, or NONE.
func origin_of(x: int, y: int) -> Vector2i:
	var id := sim.world.get_tile(x, y)
	if Registry.obj_kind[id] == "":
		return NONE
	return Vector2i(x - Registry.obj_ox[id], y - Registry.obj_oy[id])


func kind_at(x: int, y: int) -> String:
	return Registry.obj_kind[sim.world.get_tile(x, y)]


func state_at(x: int, y: int) -> String:
	return Registry.obj_state[sim.world.get_tile(x, y)]


## Top-left tile an object of `kind` gets when the cursor is on `tile`: the cursor is the
## bottom-centre cell.
static func footprint_origin(kind: String, tile: Vector2i) -> Vector2i:
	var sz: Array = Registry.objects[kind]["size"]
	return Vector2i(tile.x - (int(sz[0]) - 1) / 2, tile.y - (int(sz[1]) - 1))


## Why an object cannot be placed with its top-left at `o` ("" = fine).
func placement_problem(kind: String, o: Vector2i) -> String:
	var def: Dictionary = Registry.objects.get(kind, {})
	if def.is_empty():
		return "unknown"
	var w := int(def["size"][0])
	var h := int(def["size"][1])
	for dy in h:
		for dx in w:
			if not sim.world.in_bounds(o.x + dx, o.y + dy):
				return "bounds"
			if sim.world.get_tile(o.x + dx, o.y + dy) != 0:
				return "blocked"
	if def.get("support", "floor") == "floor":
		for dx in w:
			if not sim.world.is_solid(o.x + dx, o.y + h):
				return "support"
	return ""


func place(pid: int, tile: Vector2i) -> bool:
	var p: PlayerState = sim.players.get(pid)
	if p == null:
		return false
	var stack := p.held_stack()
	if stack.is_empty():
		return false
	var kind: String = Registry.item_def(stack["id"]).get("places_object", "")
	if kind == "" or not Registry.objects.has(kind):
		return false
	var o := footprint_origin(kind, tile)
	var def: Dictionary = Registry.objects[kind]
	var w := int(def["size"][0])
	var h := int(def["size"][1])
	if not sim.in_reach(p, tile, sim._reach_for(p)) or placement_problem(kind, o) != "":
		return false
	var state: String = def["states"].keys()[0]
	if bool(def["states"][state].get("solid", false)):
		var r := Rect2(o.x * T, o.y * T, w * T, h * T)
		for q in sim.players.values():
			if r.intersects(q.rect()):
				# Someone stands there: put a door down open instead of refusing.
				if def["states"].size() > 1:
					state = def["states"].keys()[1]
				else:
					return false
				break
	_set_cells(kind, state, o)
	p.inventory.remove_from_slot(p.selected_slot, 1)
	sim.inventory_changed.emit(pid)
	sim.object_event.emit({"t": "placed", "kind": kind, "origin": o, "pid": pid})
	return true


func _set_cells(kind: String, state: String, o: Vector2i) -> void:
	var sz: Array = Registry.objects[kind]["size"]
	for dy in int(sz[1]):
		for dx in int(sz[0]):
			sim.world.set_tile(o.x + dx, o.y + dy, Registry.object_tile(kind, state, dx, dy))


## Removes the whole object that (x, y) belongs to. Chests must be empty. Drops the item once.
func break_at(x: int, y: int, drop: bool = true) -> bool:
	var o := origin_of(x, y)
	if o == NONE:
		return false
	var kind := kind_at(x, y)
	var def: Dictionary = Registry.objects[kind]
	if def.get("interact", "") == "chest":
		var inv := chest_inv(o, true)
		if inv != null and not inv.is_empty_all():
			for pid in sim.players:
				sim.notice.emit(pid, "Empty the chest first", "warn") if sim.players[pid].center().distance_to(Vector2((x + 0.5) * T, (y + 0.5) * T)) < 12 * T else null
			return false
		chests.erase(key_of(o))
		for q in sim.players.values():
			if q.open_chest == o:
				q.open_chest = NONE
	var sz: Array = def["size"]
	for dy in int(sz[1]):
		for dx in int(sz[0]):
			sim.world.set_tile(o.x + dx, o.y + dy, 0)
	if drop:
		var pos := Vector2((o.x + sz[0] * 0.5) * T, (o.y + sz[1] * 0.5) * T)
		sim._spawn_drop(def["item"], 1, pos, Vector2(sim.rng.randf_range(-40, 40), -110), 0.35)
	sim.object_event.emit({"t": "broken", "kind": kind, "origin": o})
	return true


## After a tile broke at (x, y): objects standing on it lose their support.
func check_support_near(x: int, y: int) -> void:
	var seen := {}
	for dx in range(-3, 4):
		var id := sim.world.get_tile(x + dx, y - 1)
		var k := Registry.obj_kind[id]
		if k == "" or Registry.objects[k].get("support", "floor") != "floor":
			continue
		var o := Vector2i(x + dx - Registry.obj_ox[id], y - 1 - Registry.obj_oy[id])
		if seen.has(o):
			continue
		seen[o] = true
		var w := int(Registry.objects[k]["size"][0])
		var h := int(Registry.objects[k]["size"][1])
		var ok := true
		for i in w:
			if not sim.world.is_solid(o.x + i, o.y + h):
				ok = false
		if not ok:
			# A chest with items is left floating rather than losing them.
			break_at(o.x, o.y, true)


# ------------------------------------------------------------------ interaction

func can_interact(tile: Vector2i) -> bool:
	var k := kind_at(tile.x, tile.y)
	return k != "" and Registry.objects[k].get("interact", "") != ""


func interact(pid: int, tile: Vector2i) -> bool:
	var p: PlayerState = sim.players.get(pid)
	if p == null or p.dead or not can_interact(tile):
		return false
	var o := origin_of(tile.x, tile.y)
	var kind := kind_at(tile.x, tile.y)
	var rng_tiles := float(Registry.game.get("interact_range_tiles", 5))
	if p.center().distance_to(Vector2((tile.x + 0.5) * T, (tile.y + 0.5) * T)) > rng_tiles * T:
		return false
	match String(Registry.objects[kind]["interact"]):
		"chest":
			chest_inv(o, true)
			p.open_chest = o
			sim.object_event.emit({"t": "chest_open", "pid": pid, "origin": o})
			return true
		"door":
			return toggle_door(o)
		"lock":
			return _try_unlock(p, o, kind)
		"lever":
			return _pull_lever(pid, o, kind)
		"bed":
			var sz: Array = Registry.objects[kind]["size"]
			p.spawn_pos = Vector2((o.x + sz[0] * 0.5) * T - p.size.x * 0.5, (o.y + sz[1]) * T - p.size.y - 1.0)
			sim.notice.emit(pid, "Spawn point set", "good")
			sim.object_event.emit({"t": "spawn_set", "pid": pid, "origin": o})
			return true
	return false


## Step 7 locked doors: need the key item named in the object data; a closed locked door does not open by walking.
func _try_unlock(p: PlayerState, o: Vector2i, kind: String) -> bool:
	var def: Dictionary = Registry.objects[kind]
	if state_at(o.x, o.y) == "open":
		return toggle_door(o, "closed")
	var key := String(def.get("key", ""))
	var slot := -1
	for i in p.inventory.size():
		if String(p.inventory.get_stack(i).get("id", "")) == key:
			slot = i
			break
	if key == "" or slot < 0:
		sim.notice.emit(p.id, String(def.get("locked_msg", "It is locked.")), "warn")
		sim.object_event.emit({"t": "sfx", "sfx": "gate_creak", "pos": p.center()})
		return true
	if bool(def.get("consume_key", false)):
		p.inventory.remove_from_slot(slot, 1)
	if toggle_door(o, "open"):
		sim.object_event.emit({"t": "sfx", "sfx": String(def.get("sfx_open", "door_open")), "pos": p.center()})
		sim.notice.emit(p.id, "Unlocked", "good")
	return true


## Levers just flip state and tell the story/hazard layer ("lever" event); landmark logic reacts.
func _pull_lever(pid: int, o: Vector2i, kind: String) -> bool:
	var cur := state_at(o.x, o.y)
	_set_cells(kind, "on" if cur != "on" else "off", o)
	sim.object_event.emit({"t": "lever", "pid": pid, "origin": o, "state": "on" if cur != "on" else "off"})
	sim.object_event.emit({"t": "sfx", "sfx": "lever_pull", "pos": Vector2((o.x + 0.5) * T, (o.y + 0.5) * T)})
	return true


func toggle_door(o: Vector2i, force: String = "") -> bool:
	var kind := kind_at(o.x, o.y)
	if kind == "":
		return false
	var def: Dictionary = Registry.objects[kind]
	var cur := state_at(o.x, o.y)
	var states: Array = def["states"].keys()
	var next: String = force if force != "" else states[(states.find(cur) + 1) % states.size()]
	if next == cur:
		return false
	if bool(def["states"][next].get("solid", false)):
		var sz: Array = def["size"]
		var r := Rect2(o.x * T, o.y * T, sz[0] * T, sz[1] * T)
		for q in sim.players.values():
			if r.intersects(q.rect()):
				return false
		for c in sim.creatures.values():
			if r.intersects(c.rect()):
				return false
	_set_cells(kind, next, o)
	sim.object_event.emit({"t": "door", "state": next, "origin": o})
	return true


## Walking into a closed door opens it (Terraria style).
func auto_open(p: PlayerState, dir: int) -> void:
	var x := floori((p.pos.x + p.size.x + 1.0 if dir > 0 else p.pos.x - 1.0) / T)
	var y0 := floori(p.pos.y / T)
	var y1 := floori((p.pos.y + p.size.y - 1.0) / T)
	for y in range(y0, y1 + 1):
		var kd := kind_at(x, y)
		if kd != "" and Registry.objects[kd].get("interact", "") == "door" and state_at(x, y) == "closed":
			toggle_door(origin_of(x, y), "open")
			return


# ---------------------------------------------------------------------- chests

func chest_inv(o: Vector2i, create: bool = true) -> Inventory:
	var k := key_of(o)
	if chests.has(k):
		return chests[k]
	if not create:
		return null
	var inv := Inventory.new(int(Registry.game.get("chest_size", 32)), 0, 0)
	var table := sim.world.generator.loot_table_at(o.x, o.y)
	if table == "":
		table = sim.campaign.structures.landmarks.chest_table(o.x, o.y)
	if table != "":
		Loot.roll_into(inv, table, sim.world.seed_value, o.x, o.y)
	chests[k] = inv
	return inv


func open_chest_inv(p: PlayerState) -> Inventory:
	if p.open_chest == NONE:
		return null
	return chests.get(key_of(p.open_chest))


## Closes chests that are out of reach or gone. Called every tick.
func validate_open(p: PlayerState) -> void:
	if p.open_chest == NONE:
		return
	var o := p.open_chest
	var gk := kind_at(o.x, o.y)
	var gone: bool = gk == "" or Registry.objects[gk].get("interact", "") != "chest" or origin_of(o.x, o.y) != o
	var far := p.center().distance_to(Vector2((o.x + 1.0) * T, (o.y + 1.0) * T)) > float(Registry.game.get("chest_range_tiles", 7)) * T
	if gone or far or p.dead:
		p.open_chest = NONE
		sim.object_event.emit({"t": "chest_close", "pid": p.id})


func _ref_inv(p: PlayerState, ref: Dictionary) -> Inventory:
	match String(ref.get("w", "")):
		"inv":
			return p.inventory
		"chest":
			return open_chest_inv(p)
	return null


## Chest commands (all validated; the player must have a chest open and be near it).
func chest_command(pid: int, cmd: Dictionary) -> bool:
	var p: PlayerState = sim.players.get(pid)
	if p == null:
		return false
	var t: String = cmd["t"]
	if t == "chest_close":
		if p.open_chest == NONE:
			return false
		p.open_chest = NONE
		sim.object_event.emit({"t": "chest_close", "pid": pid})
		return true
	var ci := open_chest_inv(p)
	if ci == null:
		return false
	match t:
		"chest_swap":
			var a: Dictionary = cmd.get("a", {})
			var b: Dictionary = cmd.get("b", {})
			var ia := _ref_inv(p, a)
			var ib := _ref_inv(p, b)
			if ia == null or ib == null:
				return false
			if not Inventory.exchange(ia, int(a.get("i", -1)), ib, int(b.get("i", -1))):
				return false
		"chest_quick":
			var ref: Dictionary = cmd.get("from", {})
			var moved := 0
			if ref.get("w", "") == "inv":
				moved = p.inventory.move_to(int(ref.get("i", -1)), ci) if int(ref.get("i", -1)) in range(p.inventory.slots.size()) else 0
			elif ref.get("w", "") == "chest":
				moved = ci.move_to(int(ref.get("i", -1)), p.inventory) if int(ref.get("i", -1)) in range(ci.slots.size()) else 0
			if moved <= 0:
				return false
		"chest_loot_all":
			for i in ci.slots.size():
				ci.move_to(i, p.inventory)
		"chest_deposit_all":
			for i in p.inventory.slots.size():
				if i >= p.inventory.hotbar_size:
					p.inventory.move_to(i, ci)
		_:
			return false
	sim.inventory_changed.emit(pid)
	sim.chest_changed.emit(pid)
	return true


## Quick stack: everything that already exists in a nearby chest goes into it.
func quick_stack(pid: int) -> int:
	var p: PlayerState = sim.players.get(pid)
	if p == null:
		return 0
	var moved := 0
	var keys: Array = Crafting.chests_near(sim, p)
	var open := key_of(p.open_chest) if p.open_chest != NONE else -1
	if open >= 0 and keys.has(open):
		keys.erase(open)
		keys.push_front(open)
	for k in keys:
		moved += p.inventory.quick_stack_to(chests[k])
	if moved > 0:
		sim.inventory_changed.emit(pid)
		sim.chest_changed.emit(pid)
		sim.notice.emit(pid, "Moved %d items to nearby chests" % moved, "info")
	else:
		sim.notice.emit(pid, "Nothing to stack into nearby chests", "info")
	return moved


# ------------------------------------------------------------------- persistence

func to_array() -> Array:
	var out := []
	for k in chests:
		var o := key_to_tile(k)
		out.append({"x": o.x, "y": o.y, "items": chests[k].to_array()})
	return out


func from_array(arr: Array) -> void:
	chests.clear()
	for e in arr:
		var inv := Inventory.new(int(Registry.game.get("chest_size", 32)), 0, 0)
		inv.from_array(e.get("items", []))
		chests[key_of(Vector2i(int(e["x"]), int(e["y"])))] = inv


# ----------------------------------------------------------------------- trees

## The tree part above a broken trunk tile falls: trunk tiles above in the same column,
## then the canopy tiles attached to them. Nothing is felled sideways into other trees.
func fell_above(x: int, y: int, drop: bool) -> void:
	var trunks: Array = []
	var yy := y - 1
	while sim.world.in_bounds(x, yy) and _tree_kind(sim.world.get_tile(x, yy)) == "trunk":
		trunks.append(yy)
		yy -= 1
	var canopy: Dictionary = {}
	var queue: Array = []
	for ty in trunks:
		queue.append(Vector2i(x, ty))
	queue.append(Vector2i(x, y))  # the broken tile itself, in case the canopy hangs next to it
	var seen := {}
	while not queue.is_empty() and canopy.size() < 400:
		var c: Vector2i = queue.pop_back()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(0, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
			var n: Vector2i = c + d
			if seen.has(n) or n.y > y:
				continue
			seen[n] = true
			if _tree_kind(sim.world.get_tile(n.x, n.y)) == "canopy":
				canopy[n] = true
				queue.append(n)
	# The felled piece is removed from the world at once (the world stays authoritative) and
	# becomes a falling-tree record that tilts over around the cut, then drops its wood
	# where it lands. See Simulation.falling_trees and game/tree_fall_view.gd.
	var parts: Array = []
	for i in range(trunks.size() - 1, -1, -1):
		parts.append(Vector2i(x, trunks[i]))
	for c in canopy:
		parts.append(c)
	if parts.is_empty():
		return
	var cfg: Dictionary = Registry.game.get("tree_fall", {})
	var tiles: Array = []
	var loot: Array = []
	for c in parts:
		var tid: int = sim.world.get_tile(c.x, c.y)
		var def := Registry.tile_def(tid)
		tiles.append({"dx": c.x - x, "dy": c.y - y, "id": tid})
		if drop and def.has("drops") and sim.rng.randf() <= float(def.get("drop_chance", 1.0)):
			loot.append({"item": def["drops"], "n": int(def.get("drop_count", 1)), "dx": c.x - x, "dy": c.y - y})
		sim.world.set_tile(c.x, c.y, 0)
	var dir := 1 if sim.rng.randf() < 0.5 else -1
	var height := float(trunks.size())
	var ev := {
		"id": sim.next_fall_id(), "x": x, "y": y, "dir": dir, "age": 0.0,
		"dur": float(cfg.get("base_seconds", 0.9)) + height * float(cfg.get("per_tile_seconds", 0.05)),
		"tiles": tiles, "loot": loot,
	}
	sim.falling_trees[ev["id"]] = ev
	sim.tree_fell.emit(ev)


static func _tree_kind(id: int) -> String:
	return String(Registry.tiles[id].get("tree", ""))

class_name Inventory
extends RefCounted
## Fixed-size slot inventory. Slots 0..hotbar_size-1 are the hotbar.
## A slot is {} (empty) or {"id": String, "n": int}. Plain dictionaries so it
## serialises to JSON / RPC without any conversion.

var slots: Array = []
var hotbar_size: int
## Slots 0..main_size-1 are the ordinary inventory (hotbar first). Slots main_size.. are the
## material bag: it only holds items flagged "material": true in the item data, and
## materials are routed there first when picked up or crafted.
var main_size: int


func _init(size: int = 40, p_hotbar: int = 10, bag: int = 0) -> void:
	hotbar_size = p_hotbar
	main_size = size
	for i in size + bag:
		slots.append({})


func is_bag_slot(i: int) -> bool:
	return i >= main_size


func bag_size() -> int:
	return slots.size() - main_size


static func is_material(id: String) -> bool:
	return bool(Registry.item_def(id).get("material", false))


## Slot indices an item may live in, in the order they are filled.
func _ranges_for(id: String) -> Array:
	if bag_size() > 0 and is_material(id):
		return [Vector2i(main_size, slots.size()), Vector2i(0, main_size)]
	return [Vector2i(0, main_size)]


func size() -> int:
	return slots.size()


func get_stack(i: int) -> Dictionary:
	return slots[i] if i >= 0 and i < slots.size() else {}


func max_stack(id: String) -> int:
	return int(Registry.item_def(id).get("max_stack", 999))


## Adds n of item id. Returns the number that did NOT fit.
func add(id: String, n: int) -> int:
	var cap := max_stack(id)
	var ranges := _ranges_for(id)
	for r in ranges:
		for i in range(r.x, r.y):
			if n <= 0:
				return 0
			var s: Dictionary = slots[i]
			if not s.is_empty() and s["id"] == id and s["n"] < cap:
				var take := mini(n, cap - int(s["n"]))
				s["n"] += take
				n -= take
	for r in ranges:
		for i in range(r.x, r.y):
			if n <= 0:
				return 0
			if slots[i].is_empty():
				var take := mini(n, cap)
				slots[i] = {"id": id, "n": take}
				n -= take
	return maxi(n, 0)


## Puts a whole stack dictionary (e.g. a monster token with extra fields) into the
## first empty slot, hotbar first. Returns the slot, or -1 if full.
func add_stack(stack: Dictionary) -> int:
	for i in main_size:
		if slots[i].is_empty():
			slots[i] = stack.duplicate(true)
			return i
	return -1


## Slot holding the monster token for party member `uid`, or -1.
func find_monster(uid: int) -> int:
	for i in slots.size():
		if not slots[i].is_empty() and slots[i].get("mon", 0) == uid and slots[i]["id"] == "monster_token":
			return i
	return -1


func can_add(id: String, n: int) -> int:
	## How many of n would fit.
	var cap := max_stack(id)
	var room := 0
	for r in _ranges_for(id):
		for i in range(r.x, r.y):
			var s: Dictionary = slots[i]
			if s.is_empty():
				room += cap
			elif s["id"] == id:
				room += cap - int(s["n"])
			if room >= n:
				return n
	return mini(room, n)


func remove_from_slot(i: int, n: int = 1) -> bool:
	var s: Dictionary = slots[i]
	if s.is_empty() or s["n"] < n:
		return false
	s["n"] -= n
	if s["n"] <= 0:
		slots[i] = {}
	return true


func count(id: String) -> int:
	var c := 0
	for s in slots:
		if not s.is_empty() and s["id"] == id:
			c += int(s["n"])
	return c


## Swap two slots, or merge when they hold the same item.
func move(from: int, to: int) -> bool:
	if from == to or from < 0 or to < 0 or from >= slots.size() or to >= slots.size():
		return false
	var a: Dictionary = slots[from]
	var b: Dictionary = slots[to]
	# The material bag only accepts materials (in either direction of a swap).
	if is_bag_slot(to) and not a.is_empty() and not is_material(a["id"]):
		return false
	if is_bag_slot(from) and not b.is_empty() and not is_material(b["id"]):
		return false
	if not a.is_empty() and not b.is_empty() and a["id"] == b["id"]:
		var cap := max_stack(a["id"])
		var take := mini(int(a["n"]), cap - int(b["n"]))
		b["n"] += take
		a["n"] -= take
		if a["n"] <= 0:
			slots[from] = {}
		return true
	slots[from] = b
	slots[to] = a
	return true


func to_array() -> Array:
	return slots.duplicate(true)


func from_array(arr: Array) -> void:
	for i in mini(arr.size(), slots.size()):
		slots[i] = arr[i].duplicate() if arr[i] is Dictionary else {}


# ------------------------------------------------------------------ sorting

static func _category_rank(st: Dictionary) -> int:
	var d := Registry.item_def(st["id"])
	if st["id"] == "monster_token":
		return 99
	if d.has("tool"):
		return 0
	if d.has("weapon"):
		return 1
	if d.has("spell"):
		return 2
	if d.has("armor"):
		return 3
	if d.has("accessory"):
		return 4
	if d.has("capture"):
		return 5
	if d.has("heal"):
		return 6
	if d.has("places"):
		return 7
	if d.has("places_object"):
		return 8
	return 9


## Merges split stacks and orders slots lo..hi-1 by category then name (stable, so two
## sorts in a row change nothing).
func sort_range(lo: int, hi: int) -> void:
	var totals := {}
	var order: Array = []
	var complex: Array = []
	for i in range(lo, hi):
		var s: Dictionary = slots[i]
		if s.is_empty():
			continue
		if s.size() > 2 or s["id"] == "monster_token":
			complex.append(s)
			continue
		if not totals.has(s["id"]):
			totals[s["id"]] = 0
			order.append(s["id"])
		totals[s["id"]] += int(s["n"])
	var out: Array = []
	for id in order:
		var left: int = totals[id]
		var cap := max_stack(id)
		while left > 0:
			var take := mini(left, cap)
			out.append({"id": id, "n": take})
			left -= take
	out.append_array(complex)
	out.sort_custom(func(a, b):
		var ra := _category_rank(a)
		var rb := _category_rank(b)
		if ra != rb:
			return ra < rb
		var na := String(Registry.item_def(a["id"]).get("name", a["id"]))
		var nb := String(Registry.item_def(b["id"]).get("name", b["id"]))
		if na != nb:
			return na < nb
		return int(a["n"]) > int(b["n"]))
	for i in range(lo, hi):
		slots[i] = out[i - lo] if i - lo < out.size() else {}


## Sorts the ordinary inventory (the hotbar is left alone) and the material bag.
func sort_all() -> void:
	sort_range(hotbar_size, main_size)
	if bag_size() > 0:
		sort_range(main_size, slots.size())


## Moves what fits of slot i into `other`. Returns how many were moved.
func move_to(i: int, other: Inventory) -> int:
	var s: Dictionary = slots[i]
	if s.is_empty() or s["id"] == "monster_token" or s.size() > 2:
		return 0
	var fit := other.can_add(s["id"], int(s["n"]))
	if fit <= 0:
		return 0
	other.add(s["id"], fit)
	remove_from_slot(i, fit)
	return fit


## Quick stack: for every non-hotbar slot whose item already exists in `other`, move it there.
func quick_stack_to(other: Inventory) -> int:
	var moved := 0
	for i in slots.size():
		if i < hotbar_size:
			continue
		var s: Dictionary = slots[i]
		if s.is_empty() or other.count(s["id"]) == 0:
			continue
		moved += move_to(i, other)
	return moved


func is_empty_all() -> bool:
	for s in slots:
		if not s.is_empty():
			return false
	return true


## Move/merge/swap between two inventories (drag and drop between inventory and chest).
## Refuses to put monster tokens in a chest and non-materials in the bag.
static func exchange(a: Inventory, ia: int, b: Inventory, ib: int) -> bool:
	if a == b:
		return a.move(ia, ib)
	if ia < 0 or ib < 0 or ia >= a.slots.size() or ib >= b.slots.size():
		return false
	var sa: Dictionary = a.slots[ia]
	var sb: Dictionary = b.slots[ib]
	for s in [sa, sb]:
		if not s.is_empty() and (s["id"] == "monster_token" or s.size() > 2):
			return false
	if b.is_bag_slot(ib) and not sa.is_empty() and not is_material(sa["id"]):
		return false
	if a.is_bag_slot(ia) and not sb.is_empty() and not is_material(sb["id"]):
		return false
	if not sa.is_empty() and not sb.is_empty() and sa["id"] == sb["id"]:
		var take := mini(int(sa["n"]), b.max_stack(sa["id"]) - int(sb["n"]))
		sb["n"] += take
		sa["n"] -= take
		if sa["n"] <= 0:
			a.slots[ia] = {}
		return take > 0
	a.slots[ia] = sb
	b.slots[ib] = sa
	return true

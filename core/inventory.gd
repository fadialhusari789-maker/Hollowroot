class_name Inventory
extends RefCounted
## Fixed-size slot inventory. Slots 0..hotbar_size-1 are the hotbar.
## A slot is {} (empty) or {"id": String, "n": int}. Plain dictionaries so it
## serialises to JSON / RPC without any conversion.

var slots: Array = []
var hotbar_size: int


func _init(size: int = 40, p_hotbar: int = 10) -> void:
	hotbar_size = p_hotbar
	for i in size:
		slots.append({})


func size() -> int:
	return slots.size()


func get_stack(i: int) -> Dictionary:
	return slots[i] if i >= 0 and i < slots.size() else {}


func max_stack(id: String) -> int:
	return int(Registry.item_def(id).get("max_stack", 999))


## Adds n of item id. Returns the number that did NOT fit.
func add(id: String, n: int) -> int:
	var cap := max_stack(id)
	for i in slots.size():
		if n <= 0:
			return 0
		var s: Dictionary = slots[i]
		if not s.is_empty() and s["id"] == id and s["n"] < cap:
			var take := mini(n, cap - int(s["n"]))
			s["n"] += take
			n -= take
	for i in slots.size():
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
	for i in slots.size():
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
	for s in slots:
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
func move(from: int, to: int) -> void:
	if from == to or from < 0 or to < 0 or from >= slots.size() or to >= slots.size():
		return
	var a: Dictionary = slots[from]
	var b: Dictionary = slots[to]
	if not a.is_empty() and not b.is_empty() and a["id"] == b["id"]:
		var cap := max_stack(a["id"])
		var take := mini(int(a["n"]), cap - int(b["n"]))
		b["n"] += take
		a["n"] -= take
		if a["n"] <= 0:
			slots[from] = {}
		return
	slots[from] = b
	slots[to] = a


func to_array() -> Array:
	return slots.duplicate(true)


func from_array(arr: Array) -> void:
	for i in mini(arr.size(), slots.size()):
		slots[i] = arr[i].duplicate() if arr[i] is Dictionary else {}

class_name Equipment
extends RefCounted
## Armor and accessory slots, set bonuses and the stat modifiers they (and skills) produce.
## Everything ends up in PlayerState.modifiers, which Simulation.player_stat() reads, so a
## new accessory is a data entry: {"accessory": {"modifiers": [{"stat": ..., "mul"/"add": ...}]}}.

const OWNED_PREFIXES := ["eq:", "sk:"]


static func slot_kind(slot_id: String) -> String:
	return String(Content.equip_slot(slot_id).get("kind", ""))


## Whether item `item_id` can go into equipment slot `slot_id`.
static func fits(item_id: String, slot_id: String) -> bool:
	var slot := Content.equip_slot(slot_id)
	if slot.is_empty():
		return false
	var d := Registry.item_def(item_id)
	if slot["kind"] == "armor":
		return d.has("armor") and String(d["armor"]["slot"]) == String(slot.get("armor_slot", ""))
	return d.has("accessory")


## Moves the item in inventory slot `inv_slot` into an equipment slot (`to` = "" picks the
## default). A different item already there goes back to the inventory slot it came from.
static func equip(sim: Simulation, pid: int, inv_slot: int, to: String = "") -> bool:
	var p: PlayerState = sim.players.get(pid)
	if p == null or p.dead or p.form_cid != 0:
		return false
	Content.ensure_loaded()
	if inv_slot < 0 or inv_slot >= p.inventory.main_size:
		return false
	var st := p.inventory.get_stack(inv_slot)
	if st.is_empty():
		return false
	var slot := to if to != "" else Content.slot_for_item(st["id"], p.equip)
	if slot == "" or not fits(st["id"], slot):
		return false
	var d := Registry.item_def(st["id"])
	if d.has("accessory"):
		# Like Terraria: the same accessory cannot be worn twice.
		for k in p.equip:
			if k != slot and not p.equip[k].is_empty() and p.equip[k]["id"] == st["id"]:
				sim.notice.emit(pid, "You are already wearing that", "warn")
				return false
	var old: Dictionary = p.equip.get(slot, {})
	if int(st["n"]) > 1:
		# Equipment is one item; the rest of the stack stays where it is.
		if not old.is_empty() and p.inventory.can_add(old["id"], int(old["n"])) < int(old["n"]):
			sim.notice.emit(pid, "Inventory full", "warn")
			return false
		p.inventory.slots[inv_slot] = {"id": st["id"], "n": int(st["n"]) - 1}
		if not old.is_empty():
			p.inventory.add(old["id"], int(old["n"]))
	else:
		p.inventory.slots[inv_slot] = old.duplicate() if not old.is_empty() else {}
	p.equip[slot] = {"id": st["id"], "n": 1}
	recompute(sim, p)
	sim.inventory_changed.emit(pid)
	sim.equipment_changed.emit(pid)
	return true


static func unequip(sim: Simulation, pid: int, slot: String, to_inv: int = -1) -> bool:
	var p: PlayerState = sim.players.get(pid)
	if p == null or p.dead or not p.equip.has(slot) or p.equip[slot].is_empty():
		return false
	var st: Dictionary = p.equip[slot]
	if to_inv >= 0 and to_inv < p.inventory.main_size and p.inventory.get_stack(to_inv).is_empty():
		p.inventory.slots[to_inv] = st.duplicate()
	elif p.inventory.add(st["id"], int(st["n"])) > 0:
		sim.notice.emit(pid, "Inventory full", "warn")
		return false
	p.equip.erase(slot)
	recompute(sim, p)
	sim.inventory_changed.emit(pid)
	sim.equipment_changed.emit(pid)
	return true


static func _add(p: PlayerState, id: String, m: Dictionary) -> void:
	var e := {"id": id, "stat": m["stat"]}
	if m.has("mul"):
		e["mul"] = float(m["mul"])
	if m.has("add"):
		e["add"] = float(m["add"])
	p.modifiers.append(e)


## Set pieces worn: {"copper": 2, ...}
static func set_counts(p: PlayerState) -> Dictionary:
	var out := {}
	for k in p.equip:
		var st: Dictionary = p.equip[k]
		if st.is_empty():
			continue
		var d := Registry.item_def(st["id"])
		if d.has("armor") and d["armor"].has("set"):
			out[d["armor"]["set"]] = int(out.get(d["armor"]["set"], 0)) + 1
	return out


## Rebuilds every equipment- and skill-derived modifier from scratch, then refreshes the
## stats that live in PlayerState fields (max HP, max MP, Wild Energy).
static func recompute(sim: Simulation, p: PlayerState) -> void:
	Content.ensure_loaded()
	p.modifiers = p.modifiers.filter(func(m):
		var id := String(m.get("id", ""))
		for pre in OWNED_PREFIXES:
			if id.begins_with(pre):
				return false
		return true)
	for slot in p.equip:
		var st: Dictionary = p.equip[slot]
		if st.is_empty():
			continue
		var d := Registry.item_def(st["id"])
		if d.has("armor"):
			_add(p, "eq:%s:def" % slot, {"stat": "defense", "add": d["armor"].get("defense", 0)})
		if d.has("accessory"):
			var i := 0
			for m in d["accessory"].get("modifiers", []):
				_add(p, "eq:%s:%d" % [slot, i], m)
				i += 1
	var counts := set_counts(p)
	for sid in counts:
		var sd: Dictionary = Content.equip_sets.get(sid, {})
		if not sd.is_empty() and int(counts[sid]) >= int(sd.get("pieces", 3)):
			var j := 0
			for m in sd.get("modifiers", []):
				_add(p, "eq:set:%s:%d" % [sid, j], m)
				j += 1
	for nid in p.skills:
		var node: Dictionary = Content.skills.get(nid, {})
		var rank := int(p.skills[nid])
		if node.is_empty() or rank <= 0:
			continue
		var k := 0
		for m in node.get("modifiers", []):
			var e := {"id": "sk:%s:%d" % [nid, k], "stat": m["stat"]}
			if m.has("mul"):
				e["mul"] = pow(float(m["mul"]), rank)
			if m.has("add"):
				e["add"] = float(m["add"]) * rank
			p.modifiers.append(e)
			k += 1
	sim.refresh_derived_stats(p)


static func set_bonus_active(p: PlayerState, set_id: String) -> bool:
	var sd: Dictionary = Content.equip_sets.get(set_id, {})
	return not sd.is_empty() and int(set_counts(p).get(set_id, 0)) >= int(sd.get("pieces", 3))

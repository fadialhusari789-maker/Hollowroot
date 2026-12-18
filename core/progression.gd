class_name Progression
extends RefCounted
## XP, skill points and the skill tree (data/skills.json, data/progression.json).
## XP comes from kills, captures, mining ore and discovering recipes; every level grants
## one skill point. Nodes grant stat modifiers through Equipment.recompute().


static func xp_for_next(level: int) -> int:
	Content.ensure_loaded()
	var curve: Array = Content.progression["xp_per_point"]
	var i := level - 1
	if i < curve.size():
		return int(curve[i])
	return int(float(curve[curve.size() - 1]) * pow(float(Content.progression.get("xp_growth", 1.1)), i - curve.size() + 1))


static func add_xp(sim: Simulation, pid: int, amount: int, reason: String = "") -> void:
	var p: PlayerState = sim.players.get(pid)
	if p == null or amount <= 0:
		return
	Content.ensure_loaded()
	p.xp += amount
	var leveled := 0
	while p.level < int(Content.progression.get("max_level", 40)) and p.xp >= xp_for_next(p.level):
		p.xp -= xp_for_next(p.level)
		p.level += 1
		p.skill_points += 1
		leveled += 1
	sim.xp_gained.emit(pid, amount, reason)
	if leveled > 0:
		sim.notice.emit(pid, "Level %d! You have %d skill point%s (K)" % [p.level, p.skill_points, "" if p.skill_points == 1 else "s"], "good")
		sim.progression_changed.emit(pid)


static func rank(p: PlayerState, node_id: String) -> int:
	return int(p.skills.get(node_id, 0))


## "" if the next rank of `node_id` can be bought, otherwise why not
## ("demo" = this part of the tree is not open in the demo).
static func why_not(p: PlayerState, node_id: String) -> String:
	Content.ensure_loaded()
	var n: Dictionary = Content.skills.get(node_id, {})
	if n.is_empty():
		return "unknown"
	if rank(p, node_id) >= int(n["max_rank"]):
		return "maxed"
	if not bool(n.get("in_demo", true)):
		return "demo"
	for req in n.get("requires", []):
		if rank(p, req["id"]) < int(req["rank"]):
			return "locked"
	if p.skill_points < int(n.get("cost", 1)):
		return "points"
	return ""


static func buy(sim: Simulation, pid: int, node_id: String) -> bool:
	var p: PlayerState = sim.players.get(pid)
	if p == null:
		return false
	if why_not(p, node_id) != "":
		return false
	p.skill_points -= int(Content.skills[node_id].get("cost", 1))
	p.skills[node_id] = rank(p, node_id) + 1
	Equipment.recompute(sim, p)
	sim.progression_changed.emit(pid)
	return true


static func points_spent(p: PlayerState) -> int:
	var n := 0
	for id in p.skills:
		n += int(p.skills[id]) * int(Content.skills.get(id, {}).get("cost", 1))
	return n


## Refunds every point for a small price (data: skills.json respec_cost, in ordinary items).
static func respec(sim: Simulation, pid: int) -> bool:
	var p: PlayerState = sim.players.get(pid)
	if p == null or p.skills.is_empty():
		return false
	Content.ensure_loaded()
	for c in Content.respec_cost:
		if p.inventory.count(c["id"]) < int(c["n"]):
			sim.notice.emit(pid, "Respec costs %d %s" % [int(c["n"]), Registry.item_def(c["id"]).get("name", c["id"])], "warn")
			return false
	for c in Content.respec_cost:
		var left := int(c["n"])
		for i in range(p.inventory.slots.size() - 1, -1, -1):
			var s := p.inventory.get_stack(i)
			if left <= 0:
				break
			if not s.is_empty() and s["id"] == c["id"]:
				var take := mini(left, int(s["n"]))
				p.inventory.remove_from_slot(i, take)
				left -= take
	p.skill_points += points_spent(p)
	p.skills = {}
	Equipment.recompute(sim, p)
	sim.inventory_changed.emit(pid)
	sim.progression_changed.emit(pid)
	sim.notice.emit(pid, "Skills reset: %d points refunded" % p.skill_points, "info")
	return true


# -------- XP sources (connected to simulation signals) --------

static func on_damage(sim: Simulation, info: Dictionary) -> void:
	if info.get("target", "") != "creature" or not bool(info.get("killed", false)) or bool(info.get("ally", false)):
		return
	var pid := int(info.get("src_pid", 0))
	if pid == 0 or not sim.players.has(pid):
		return
	var c: CreatureState = sim.creatures.get(int(info["id"]))
	if c == null or c.owner_pid != 0:
		return
	var cfg: Dictionary = Content.progression
	add_xp(sim, pid, maxi(int(cfg.get("kill_xp_min", 3)), roundi(float(c.hp_max) * float(cfg.get("kill_xp_per_hp", 0.25)))), "kill")


static func on_capture(sim: Simulation, _cid: int, pid: int, success: bool, _uid: int) -> void:
	if success:
		add_xp(sim, pid, int(Content.progression.get("capture_xp", 20)), "capture")

class_name Quests
extends RefCounted
## Data-driven quest log (data/quests.json), per player, NO forced order. NO nodes.
## Goals: "event" (count a named event: capture, heart_cleansed ...), "zone" (be in a
## zone reported by CombatSystem.zone_of), "flag" (a per-player story flag) and
## "world" (a world flag such as boss_grove_guardian, which counts for everyone).
## Co-op: progress is per player id; world flags complete for every player.

var camp
var sim: Simulation
var cfg: Dictionary
var defs: Array = []
var state: Dictionary = {}  # pid -> {quest id -> {n, done}}
var tracked: Dictionary = {}  # pid -> quest id pinned to the top of the tracker ("" = auto)
var _zone_t := 0.0


func _init(p_camp, p_cfg: Dictionary) -> void:
	camp = p_camp
	sim = camp.sim
	cfg = p_cfg
	defs = cfg["quests"]
	sim.capture_resolved.connect(func(_cid, pid, ok, _uid): if ok: event(pid, "capture"))


func def(id: String) -> Dictionary:
	for q in defs:
		if q["id"] == id:
			return q
	return {}


func _ps(pid: int) -> Dictionary:
	if not state.has(pid):
		state[pid] = {}
	return state[pid]


func is_done(pid: int, id: String) -> bool:
	return bool(_ps(pid).get(id, {}).get("done", false))


func progress(pid: int, id: String) -> int:
	return int(_ps(pid).get(id, {}).get("n", 0))


func is_visible(id: String) -> bool:
	var q := def(id)
	var h := String(q.get("hidden_until", ""))
	return h == "" or camp.world_flag(h)


## Visible quests for a player: [{id, title, text, done, n, count}], open ones first.
func list_for(pid: int) -> Array:
	var open: Array = []
	var done: Array = []
	for q in defs:
		if not is_visible(q["id"]):
			continue
		var goal: Dictionary = q["goal"]
		var e := {"id": q["id"], "title": q["title"], "text": camp.text(String(q["text"])), "done": is_done(pid, q["id"]),
			"n": progress(pid, q["id"]), "count": int(goal.get("count", 1)), "marker": String(q.get("marker", ""))}
		if e["done"]:
			done.append(e)
		else:
			open.append(e)
	var pin := String(tracked.get(pid, ""))
	open.sort_custom(func(a, b):
		var ka := 0 if a["id"] == pin else (1 if def(a["id"]).get("track_first", false) else 2)
		var kb := 0 if b["id"] == pin else (1 if def(b["id"]).get("track_first", false) else 2)
		return ka < kb)
	return open + done


## Short lines for the HUD tracker: [[title, detail], ...].
func tracker_lines(pid: int) -> Array:
	var out: Array = []
	for e in list_for(pid):
		if e["done"] or out.size() >= int(cfg.get("tracker_size", 3)):
			continue
		var detail: String = camp.text(String(def(e["id"]).get("short", e["text"])))
		if int(e["count"]) > 1:
			detail += " (%d/%d)" % [e["n"], e["count"]]
		out.append([e["title"], detail])
	if out.is_empty():
		out.append(["All tasks done", "The roots go deeper... (more in the full game)"])
	return out


func track(pid: int, id: String) -> bool:
	if def(id).is_empty():
		return false
	tracked[pid] = "" if String(tracked.get(pid, "")) == id else id
	return true


# ----------------------------------------------------------------- progress

## Counts an event for a player ("capture", "heart_cleansed", "craft_<recipe>" ...).
## A goal names one `event` or a list of `events`.
func event(pid: int, name: String, n: int = 1) -> void:
	if not sim.players.has(pid):
		return
	for q in defs:
		var goal: Dictionary = q["goal"]
		if goal.get("type", "") != "event" or not (goal.get("event", "") == name or goal.get("events", []).has(name)) or is_done(pid, q["id"]) or not is_visible(q["id"]):
			continue
		var rec: Dictionary = _ps(pid).get(q["id"], {"n": 0, "done": false})
		rec["n"] = int(rec["n"]) + n
		_ps(pid)[q["id"]] = rec
		if int(rec["n"]) >= int(goal.get("count", 1)):
			complete(pid, q["id"])
		else:
			camp.emit_event({"t": "quest_progress", "pid": pid, "id": q["id"], "n": rec["n"]})


## Re-checks flag/world goals (cheap; called after flags change).
func check_flags(pid: int) -> void:
	for q in defs:
		if is_done(pid, q["id"]) or not is_visible(q["id"]):
			continue
		var goal: Dictionary = q["goal"]
		match String(goal.get("type", "")):
			"flag":
				if camp.player_flag(pid, String(goal["flag"])):
					complete(pid, q["id"])
			"world":
				if camp.world_flag(String(goal["flag"])):
					complete(pid, q["id"])


func complete(pid: int, id: String) -> bool:
	var p: PlayerState = sim.players.get(pid)
	if p == null or is_done(pid, id):
		return false
	var q := def(id)
	var rec: Dictionary = _ps(pid).get(id, {"n": 0})
	rec["done"] = true
	rec["n"] = int(q["goal"].get("count", 1))
	_ps(pid)[id] = rec
	for r in q.get("rewards", []):
		camp.give(p, String(r["item"]), int(r["n"]))
	if String(tracked.get(pid, "")) == id:
		tracked[pid] = ""
	camp.emit_event({"t": "quest_done", "pid": pid, "id": id, "title": q["title"]})
	sim.notice.emit(pid, "Quest complete: %s" % q["title"], "good")
	return true


func tick(dt: float) -> void:
	_zone_t += dt
	if _zone_t < 0.5:
		return
	_zone_t = 0.0
	for pid in sim.players:
		var p: PlayerState = sim.players[pid]
		if p.dead:
			continue
		var zone := sim.combat.zone_of(p)
		for q in defs:
			var goal: Dictionary = q["goal"]
			if goal.get("type", "") == "zone" and goal["zones"].has(zone) and not is_done(pid, q["id"]) and is_visible(q["id"]):
				complete(pid, q["id"])
		camp.on_zone(pid, zone)


func to_dict() -> Dictionary:
	var out := {}
	for pid in state:
		out[str(pid)] = {"q": state[pid].duplicate(true), "track": String(tracked.get(pid, ""))}
	return out


func from_dict(d: Dictionary) -> void:
	for k in d:
		var pid := int(k)
		state[pid] = {}
		for qid in d[k].get("q", {}):
			var r: Dictionary = d[k]["q"][qid]
			state[pid][qid] = {"n": int(r.get("n", 0)), "done": bool(r.get("done", false))}
		tracked[pid] = String(d[k].get("track", ""))

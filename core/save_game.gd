class_name SaveGame
extends RefCounted
## Tiny JSON save: world seed/size + the list of player edits + players. The terrain
## itself regenerates from the seed, so saves stay small even for huge worlds.
## Tile names are saved as STRINGS so data files can be reordered safely.

const PATH := "user://save_slot1.json"
const VERSION := 1


static func exists() -> bool:
	return FileAccess.file_exists(PATH)


static func read() -> Dictionary:
	if not exists():
		return {}
	var f := FileAccess.open(PATH, FileAccess.READ)
	var d = JSON.parse_string(f.get_as_text())
	if d is Dictionary and int(d.get("v", 0)) == VERSION:
		return d
	return {}


static func write(sim: Simulation) -> bool:
	var players := []
	for pid in sim.players:
		var p: PlayerState = sim.players[pid]
		players.append({"id": pid, "pos": [p.pos.x, p.pos.y], "inv": p.inventory.to_array(), "sel": p.selected_slot, "party": p.party.duplicate(true), "active": p.active_uid, "stats": p.stats})
	var d := {
		"v": VERSION,
		"seed": sim.world.seed_value,
		"width": sim.world.width,
		"height": sim.world.height,
		"time": sim.time_of_day,
		"edits": sim.world.edits_to_array(),
		"players": players,
	}
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(d))
	return true


static func apply_player(save: Dictionary, p: PlayerState, sim: Simulation = null) -> void:
	for sp in save.get("players", []):
		if int(sp["id"]) == p.id:
			# Position is deliberately NOT restored: you always restart at the spawn point.
			p.inventory.from_array(sp["inv"])
			p.selected_slot = int(sp.get("sel", 0))
			if sim != null:
				sim.combat.restore_party(p, sp.get("party", []), int(sp.get("active", 0)))
			for k in sp.get("stats", {}):
				p.stats[k] = int(sp["stats"][k])

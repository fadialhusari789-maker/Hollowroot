class_name SaveGame
extends RefCounted
## Tiny JSON save: world seed/size + the list of player edits + players. The terrain
## itself regenerates from the seed, so saves stay small even for huge worlds.
## Tile names are saved as STRINGS so data files can be reordered safely.

const PATH := "user://save_slot1.json"
const VERSION := 1


static func delete() -> void:
	if exists():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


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
		players.append({"id": pid, "pos": [p.pos.x, p.pos.y], "inv": p.inventory.to_array(), "sel": p.selected_slot, "party": p.party.duplicate(true), "starter_kit": 3, "active": p.active_uid, "stats": p.stats,
			"equip": p.equip.duplicate(true), "skills": p.skills.duplicate(), "skill_points": p.skill_points, "xp": p.xp, "level": p.level, "recipes": p.known_recipes.keys(), "spawn": [p.spawn_pos.x, p.spawn_pos.y]})
	var d := {
		"v": VERSION,
		"seed": sim.world.seed_value,
		"width": sim.world.width,
		"height": sim.world.height,
		"time": sim.time_of_day,
		"edits": sim.world.edits_to_array(),
		"chests": sim.objects.to_array(),
		"players": players,
		"campaign": sim.campaign.to_dict(),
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
			# Saves made before step 2 (or by the first step 2 build) have no "starter_kit": 2
			# marker: hand over the new starting items once (the wild Ember Fox is placed
			# near the spawn when the player joins).
			if sim != null and int(sp.get("starter_kit", 0)) < 2:
				var granted := false
				for st in Registry.game["start_inventory"]:
					if p.inventory.count(st["id"]) == 0 and not (Registry.items[st["id"]].has("tool") or Registry.items[st["id"]].has("places")):
						p.inventory.add(st["id"], int(st["n"]))
						granted = true
				if granted:
					sim.notice.emit(p.id, "Old save updated: sword, staff and Seed Charms added", "info")
			if sim != null:
				sim.combat.restore_party(p, sp.get("party", []), int(sp.get("active", 0)))
			for k in sp.get("stats", {}):
				p.stats[k] = int(sp["stats"][k])
			# Step 4a: equipment, skills, XP, bed spawn. The axe is handed over once to older saves.
			p.equip = sp.get("equip", {}).duplicate(true)
			p.skills = {}
			for k in sp.get("skills", {}):
				p.skills[k] = int(sp["skills"][k])
			p.skill_points = int(sp.get("skill_points", 0))
			p.xp = int(sp.get("xp", 0))
			p.level = maxi(1, int(sp.get("level", 1)))
			for r in sp.get("recipes", []):
				p.known_recipes[String(r)] = true
			if sim != null:
				if int(sp.get("starter_kit", 0)) < 3 and p.inventory.count("copper_axe") == 0:
					p.inventory.add("copper_axe", 1)
				Equipment.recompute(sim, p)
				if sp.has("spawn"):
					p.spawn_pos = Vector2(float(sp["spawn"][0]), float(sp["spawn"][1]))
					p.pos = p.spawn_pos

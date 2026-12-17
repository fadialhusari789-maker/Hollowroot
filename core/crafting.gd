class_name Crafting
extends RefCounted
## Recipes (data/recipes.json), crafting stations and "craft from nearby chests".
## Pure logic over a Simulation; the crafting menu in the UI only reads `status()` and
## sends {"t": "craft", "recipe": id} commands.

const T := Registry.TILE_SIZE


static func recipe(id: String) -> Dictionary:
	Content.ensure_loaded()
	return Content.recipe_by_id.get(id, {})


## Station ids (workbench, furnace, anvil) with a placed object within craft range.
static func stations_near(sim: Simulation, p: PlayerState) -> Dictionary:
	var out := {"": true}
	var r := int(Registry.game.get("craft_range_tiles", 7))
	var cx := floori(p.center().x / T)
	var cy := floori(p.center().y / T)
	for y in range(cy - int(r * 0.7), cy + int(r * 0.7) + 1):
		for x in range(cx - r, cx + r + 1):
			var id := sim.world.get_tile(x, y)
			var k := Registry.obj_kind[id]
			if k != "":
				var st: String = Registry.objects[k].get("station", "")
				if st != "":
					out[st] = true
	return out


## Origins (tile keys) of chests within range whose contents may be used for crafting.
static func chests_near(sim: Simulation, p: PlayerState) -> Array:
	var out: Array = []
	var r := float(Registry.game.get("chest_range_tiles", 7)) * T
	for key in sim.objects.chests:
		var o: Vector2i = WorldObjects.key_to_tile(key)
		var c := Vector2((o.x + 1.0) * T, (o.y + 1.0) * T)
		if p.center().distance_to(c) <= r:
			out.append(key)
	return out


static func count(sim: Simulation, p: PlayerState, id: String, chests: Array = []) -> int:
	var n := p.inventory.count(id)
	for key in chests:
		n += sim.objects.chests[key].count(id)
	return n


## {craftable, station_ok, missing: [{id, n}], progress: 0..1}
static func status(sim: Simulation, p: PlayerState, r: Dictionary, stations: Dictionary, chests: Array) -> Dictionary:
	var missing: Array = []
	var have_total := 0.0
	var need_total := 0.0
	for ing in r["ingredients"]:
		var have := count(sim, p, ing["id"], chests)
		var need := int(ing["n"])
		have_total += minf(have, need)
		need_total += need
		if have < need:
			missing.append({"id": ing["id"], "n": need - have})
	var st_ok: bool = stations.has(String(r.get("station", "")))
	return {
		"craftable": missing.is_empty() and st_ok,
		"station_ok": st_ok,
		"missing": missing,
		"progress": have_total / maxf(need_total, 1.0),
	}


## Recipes you are close to: most ingredients in hand, or only the station is missing.
static func soon(sim: Simulation, p: PlayerState, limit: int = 8) -> Array:
	Content.ensure_loaded()
	var stations := stations_near(sim, p)
	var chests := chests_near(sim, p)
	var out: Array = []
	for r in Content.recipes:
		var s := status(sim, p, r, stations, chests)
		if s["craftable"] or s["progress"] < 0.5:
			continue
		if s["progress"] <= 0.0:
			continue
		out.append({"recipe": r, "status": s})
	out.sort_custom(func(a, b): return a["status"]["progress"] > b["status"]["progress"])
	return out.slice(0, limit)


## Removes `n` of `id`: material bag first, then the rest of the inventory, then the
## given chests. Returns true if everything was found (caller checked beforehand).
static func _consume(sim: Simulation, p: PlayerState, id: String, n: int, chests: Array) -> void:
	var inv := p.inventory
	var order: Array = []
	for i in range(inv.main_size, inv.slots.size()):
		order.append(i)
	for i in range(inv.main_size - 1, -1, -1):
		order.append(i)
	for i in order:
		if n <= 0:
			break
		var s := inv.get_stack(i)
		if s.is_empty() or s["id"] != id:
			continue
		var take := mini(n, int(s["n"]))
		inv.remove_from_slot(i, take)
		n -= take
	for key in chests:
		if n <= 0:
			break
		var ci: Inventory = sim.objects.chests[key]
		for i in ci.slots.size():
			if n <= 0:
				break
			var s2 := ci.get_stack(i)
			if s2.is_empty() or s2["id"] != id:
				continue
			var take2 := mini(n, int(s2["n"]))
			ci.remove_from_slot(i, take2)
			n -= take2


## Crafts `times` batches. Returns true if at least one batch was made.
static func craft(sim: Simulation, pid: int, recipe_id: String, times: int = 1) -> bool:
	var p: PlayerState = sim.players.get(pid)
	var r := recipe(recipe_id)
	if p == null or r.is_empty() or p.dead:
		return false
	var stations := stations_near(sim, p)
	var made := 0
	for t in clampi(times, 1, 99):
		var chests := chests_near(sim, p)
		var s := status(sim, p, r, stations, chests)
		if not s["station_ok"]:
			if made == 0:
				var nm: String = Content.station_names.get(r.get("station", ""), "a station")
				sim.notice.emit(pid, "You need a %s nearby" % nm, "warn")
			break
		if not s["craftable"]:
			break
		var out_id: String = r["out"]
		var out_n := int(r.get("n", 1))
		if p.inventory.can_add(out_id, out_n) < out_n:
			sim.notice.emit(pid, "Inventory full", "warn")
			break
		for ing in r["ingredients"]:
			_consume(sim, p, ing["id"], int(ing["n"]), chests)
		p.inventory.add(out_id, out_n)
		made += 1
		if not p.known_recipes.has(r["id"]):
			p.known_recipes[r["id"]] = true
			Progression.add_xp(sim, pid, int(Content.progression.get("recipe_xp", 4)), "recipe")
			sim.notice.emit(pid, "New recipe: %s" % Registry.item_def(out_id).get("name", out_id), "good")
	if made > 0:
		sim.inventory_changed.emit(pid)
		sim.crafted.emit(pid, recipe_id, made)
	return made > 0

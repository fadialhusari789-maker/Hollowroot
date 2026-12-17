class_name Loot
extends RefCounted
## Deterministic chest loot: the same chest in the same world always holds the same things,
## so every co-op player (and a reloaded save) agrees without sending the contents anywhere.


## Rolls table `table_id` (data/loot.json) into an Inventory of `size` slots.
static func roll_into(inv: Inventory, table_id: String, world_seed: int, x: int, y: int) -> void:
	Content.ensure_loaded()
	var table: Dictionary = Content.loot.get(table_id, {})
	if table.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([world_seed, x, y, table_id])
	var pick: Array = table.get("pick_one", [])
	if not pick.is_empty():
		var total := 0.0
		for e in pick:
			total += float(e.get("w", 1.0))
		var r := rng.randf() * total
		for e in pick:
			r -= float(e.get("w", 1.0))
			if r <= 0.0:
				inv.add(e["id"], int(e.get("n", 1)))
				break
	for e in table.get("rolls", []):
		if rng.randf() > float(e.get("chance", 1.0)):
			continue
		inv.add(e["id"], rng.randi_range(int(e.get("min", 1)), int(e.get("max", 1))))

class_name TreeFallView
extends Node2D
## Draws felled trees tilting over around the cut, then a puff of leaves and dust where they land.
## Reads Simulation.falling_trees; changes nothing. The wood itself drops from the simulation.

const T := Registry.TILE_SIZE

var sim: Simulation
var puffs: Array = []  # {pos, vel, t, life, col}
var _tex: ImageTexture


func setup(p_sim: Simulation) -> void:
	sim = p_sim
	z_index = 3
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_tex = TileAtlas.texture()
	sim.tree_landed.connect(_on_landed)


## Fall angle (radians, unsigned) at progress 0..1: a slow creak, then accelerating, with a
## small bounce when it hits the ground.
static func fall_angle(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	var q := 0.18
	if k < q:
		return (k / q) * (k / q) * 0.06  # creak: barely tilts
	var u := (k - q) / (1.0 - q)
	var a := 0.06 + (PI * 0.5 - 0.06) * (u * u * (1.6 - 0.6 * u))
	if u > 0.93:
		a = PI * 0.5 - sin((u - 0.93) / 0.07 * PI) * 0.05
	return minf(a, PI * 0.5)


func _process(delta: float) -> void:
	for p in puffs:
		p["t"] += delta
		p["pos"] += p["vel"] * delta
		p["vel"].y += 180.0 * delta
	puffs = puffs.filter(func(p): return p["t"] < p["life"])
	queue_redraw()


func _on_landed(ev: Dictionary, pos: Vector2) -> void:
	var dir := float(ev["dir"])
	var n := mini(int(ev["tiles"].size()), 18)
	for i in n:
		var t: Dictionary = ev["tiles"][i * int(ev["tiles"].size()) / maxi(n, 1)]
		var rel := Vector2(float(t["dx"]) * T, (float(t["dy"]) + 0.5) * T)
		var at := pos + rel.rotated(dir * PI * 0.5)
		var leafy: bool = String(Registry.tiles[int(t["id"])].get("tree", "")) == "canopy"
		puffs.append({
			"pos": at, "vel": Vector2(randf_range(-40, 40), randf_range(-70, -10)),
			"t": 0.0, "life": randf_range(0.4, 0.8),
			"col": Color(String(Registry.tiles[int(t["id"])].get("color", "#6b4a2b"))) if leafy else Color(0.55, 0.45, 0.35),
		})


func _draw() -> void:
	for id in sim.falling_trees:
		var ev: Dictionary = sim.falling_trees[id]
		var k := float(ev["age"]) / maxf(float(ev["dur"]), 0.01)
		var ang := fall_angle(k) * float(ev["dir"])
		var pivot := Vector2((int(ev["x"]) + 0.5) * T, float(ev["y"]) * T)
		var alpha := 1.0 - clampf((k - 0.85) / 0.15, 0.0, 1.0)
		# Whole tree turns as one piece around the cut; a little sway makes the creak readable.
		draw_set_transform(pivot, ang, Vector2.ONE)
		for t in ev["tiles"]:
			var tid := int(t["id"])
			var src := TileAtlas.region(tid, WorldView.variant_for(int(ev["x"]) + int(t["dx"]), int(ev["y"]) + int(t["dy"])))
			var dst := Rect2(Vector2(float(t["dx"]) * T - T * 0.5, float(t["dy"]) * T), Vector2(T, T))
			draw_texture_rect_region(_tex, dst, src, Color(1, 1, 1, alpha))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for p in puffs:
		var a := 1.0 - float(p["t"]) / float(p["life"])
		var c: Color = p["col"]
		c.a = a
		draw_rect(Rect2(p["pos"] - Vector2(1.5, 1.5), Vector2(3, 3)), c)

class_name WorldOverlay
extends Node2D
## Drops (as small item sprites), the block cursor and the mining crack overlay.

const T := Registry.TILE_SIZE

var sim: Simulation
var local_pid := 1
var aim := Vector2.ZERO  # world px, set by main from the input layer
var show_cursor := true


func setup(p_sim: Simulation, pid: int) -> void:
	sim = p_sim
	local_pid = pid
	z_index = 8
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var tex := TileAtlas.texture()
	var bob_t := Time.get_ticks_msec() * 0.004
	for id in sim.drops:
		var d: Dictionary = sim.drops[id]
		if d["age"] < 0.0:
			pass
		var def := Registry.item_def(d["item"])
		var pos: Vector2 = d["pos"] + Vector2(0, sin(bob_t + float(id)) * 1.2)
		var placed: String = def.get("places", "")
		var icon := Sprites.item_icon(String(d["item"]))
		if icon != null:
			draw_texture_rect(icon, Rect2(pos - Vector2(8, 8), Vector2(16, 16)), false)
		elif def.has("places_object"):
			var otex := TileAtlas.object_icon(String(def["places_object"]))
			var osz := otex.get_size()
			var osc := 12.0 / maxf(osz.x, osz.y)
			draw_texture_rect(otex, Rect2(pos - osz * osc * 0.5, osz * osc), false)
		elif placed != "":
			var tid := Registry.tile_id(placed)
			draw_texture_rect_region(tex, Rect2(pos - Vector2(5, 5), Vector2(10, 10)), TileAtlas.region(tid, 0))
		else:
			var col := Color(String(def.get("color", "#ffffff")))
			draw_rect(Rect2(pos - Vector2(4, 4), Vector2(8, 8)), col)
			draw_rect(Rect2(pos - Vector2(4, 4), Vector2(8, 8)), Color.BLACK, false, 1.0)
	var p: PlayerState = sim.players.get(local_pid)
	if p == null:
		return
	var t := Vector2i(floori(aim.x / T), floori(aim.y / T))
	if show_cursor:
		var stack := p.held_stack()
		var reach := float(Registry.player.get("reach", 6.0))
		if not stack.is_empty():
			var it := Registry.item_def(stack["id"])
			if it.has("tool"):
				reach = float(it["tool"].get("reach", 6.0))
		var ok := sim.in_reach(p, t, reach)
		var c := Color(1, 1, 1, 0.9) if ok else Color(1, 0.3, 0.3, 0.45)
		var okind: String = Registry.item_def(stack["id"]).get("places_object", "") if not stack.is_empty() else ""
		if okind != "":
			# Furniture preview: the whole footprint, green when it fits.
			var o := WorldObjects.footprint_origin(okind, t)
			var osz2: Array = Registry.objects[okind]["size"]
			var fits := ok and sim.objects.placement_problem(okind, o) == ""
			var fr := Rect2(o.x * T, o.y * T, int(osz2[0]) * T, int(osz2[1]) * T)
			draw_rect(fr, Color(0.3, 1, 0.4, 0.22) if fits else Color(1, 0.3, 0.3, 0.2))
			draw_rect(fr, Color(0.3, 1, 0.4, 0.9) if fits else Color(1, 0.3, 0.3, 0.6), false, 1.0)
		else:
			draw_rect(Rect2(t.x * T, t.y * T, T, T), c, false, 1.0)
	# Crack overlay for the tile being mined.
	if p.mine_target.x >= 0 and p.mine_progress > 0.0:
		var o := Vector2(p.mine_target.x * T, p.mine_target.y * T)
		draw_rect(Rect2(o, Vector2(T, T)), Color(0, 0, 0, 0.10 + 0.35 * p.mine_progress))
		var rng := RandomNumberGenerator.new()
		rng.seed = p.mine_target.x * 928371 + p.mine_target.y * 7121
		var n := 1 + int(p.mine_progress * 7.0)
		for i in n:
			var a := Vector2(rng.randf_range(2, T - 2), rng.randf_range(2, T - 2))
			var b := a + Vector2(rng.randf_range(-6, 6), rng.randf_range(-6, 6))
			draw_line(o + a, o + b, Color(0, 0, 0, 0.85), 1.0)

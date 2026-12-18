extends Node2D
## Dev tool (step 6d): gallery of the Gemini monsters, Grove Guardian poses and objects.
## xvfb-run -a godot --path . --rendering-driver opengl3 res://tools/step6dc_shots.tscn -- --out=/tmp/g6d
var out := "/tmp/g6d"
var frame := 0
var kinds := ["slime", "cave_bat", "ember_fox", "moss_elk", "root_crawler", "crystal_bat", "hollow_husk", "moss_crawler", "grove_sapling"]
var _tx := {}
var variants := ["", "hollowed", "sun", "moonlit", "crimson", "prism"]


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	get_window().size = Vector2i(1280, 800)


func _process(_d: float) -> void:
	frame += 1
	queue_redraw()
	if frame == 12:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out + "/gallery.png")
		get_tree().quit()


func _draw() -> void:
	draw_rect(Rect2(0, 0, 1280, 800), Color("#4a6a52"))
	var y := 60.0
	for kind in kinds:
		var x := 40.0
		for v in variants:
			if v != "" and not Sprites.info("gemini_creatures", kind + "__" + v).size():
				continue
			var def := Registry.creature_def(kind)
			var sz := [26, 18] if def.is_empty() else [def.get("size", [26, 18])[0], def.get("size", [26, 18])[1]]
			CreatureArt.draw(self, {}, {"t": 0.3 * frame, "vel": Vector2(30, 0), "on_ground": true, "mode": "idle", "flash": 0.0, "facing": 1, "scale": 2.0, "sprite_id": kind, "variant": v, "size": sz}, Vector2(x + 40, y))
			x += 110
		y += 62
	# boss poses
	for i in 8:
		var cell: Vector2i = [Vector2i(0, 0), Vector2i(0, 1), Vector2i(2, 1), Vector2i(3, 2), Vector2i(0, 3), Vector2i(2, 2), Vector2i(1, 2), Vector2i(1, 3)][i]
		var sp := CreatureArt._sprite_for({"sprite_id": "grove_guardian", "abil": {"phase": i % 3}})
		var info: Dictionary = sp["info"]
		draw_texture_rect_region(sp["tex"], Rect2(700 + (i % 4) * 140, 20 + (i / 4) * 150, 140, 140), Rect2(cell.x * 288, cell.y * 288, 288, 288))
	# objects
	var ox := 700.0
	var oy := 340.0
	for oid in ["chest", "furnace", "bed", "door", "bookcase", "campfire", "tent", "minecart", "crystal_altar", "well", "iron_door", "piano", "lantern_post", "scarecrow"]:
		var img := TileAtlas.object_image(oid, "idle") if oid != "door" and oid != "iron_door" else TileAtlas.object_image(oid, "closed")
		if ox + img.get_width() * 2 > 1270:
			ox = 700.0
			oy += 130.0
		if not _tx.has(oid):
			_tx[oid] = ImageTexture.create_from_image(img)
		draw_texture_rect(_tx[oid], Rect2(ox, oy, img.get_width() * 2, img.get_height() * 2), false)
		ox += img.get_width() * 2 + 12

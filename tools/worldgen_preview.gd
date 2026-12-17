extends SceneTree
## godot --headless --path . --script tools/worldgen_preview.gd -- out.png [seed] [x0] [y0] [w] [h]
## Renders a region of the generated world to a PNG (1 px per tile) for tuning.

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "/tmp/world.png"
	var sd := int(args[1]) if args.size() > 1 else 1337
	Registry.ensure_loaded()
	var wd := WorldData.new(sd, 1024, 320)
	var x0 := int(args[2]) if args.size() > 2 else 0
	var y0 := int(args[3]) if args.size() > 3 else 0
	var w := int(args[4]) if args.size() > 4 else 1024
	var h := int(args[5]) if args.size() > 5 else 320
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var t0 := Time.get_ticks_msec()
	for y in h:
		for x in w:
			var id := wd.get_tile(x0 + x, y0 + y)
			var def := Registry.tile_def(id)
			var col := Color(0.45, 0.7, 0.95)
			if id != 0:
				col = Color(String(def.get("ore_color", def.get("top_color", def.get("color", "#ff00ff")))) if id > 3 else String(def["color"]))
			if id == 0 and y0 + y > wd.sky_top(x0 + x):
				col = Color(0.08, 0.08, 0.1)
			img.set_pixel(x, y, col)
	print("generated %dx%d in %d ms, %d chunks" % [w, h, Time.get_ticks_msec() - t0, wd.chunks.size()])
	img.save_png(out)
	quit()

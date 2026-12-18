class_name Structures
extends RefCounted
## Hand-shaped places stamped over the generated terrain (step 4b): the Grove
## Guardian's arena (east of the spawn) and the Sunken Archive ruin (west, deep).
## A pure function of the world seed and size, like WorldGen: every machine computes
## the same tiles, nothing is saved, and the numbers live in data/boss.json and
## data/story.json. WorldData applies the tiles when a chunk is generated.

var world: WorldData
var arena_cx := 0  # tile x of the arena centre
var arena_floor := 0  # tile y of the arena floor (first solid row)
var arena_x0 := 0
var arena_x1 := 0
var seal_tile := Vector2i.ZERO
var ruin_cx := 0
var ruin_floor := 0  # tile y of the ruin floor
var ruin_x0 := 0
var ruin_x1 := 0
var root_stone := Vector2i.ZERO
var stairs_top := Vector2i.ZERO
var guide_pos := Vector2.ZERO  # px, feet of the guide NPC
## Tiny worlds (unit tests, previews) are too narrow for the arena and the ruin: the
## places are still computed but nothing is stamped and the boss never wakes.
var active := true
const MIN_WIDTH := 480

var landmarks: Landmarks  # step 7: library, cabin, shrine, dungeon, vault, hut + biome minis
var _cells: Dictionary = {}
var _surface: Dictionary = {}


func _init(p_world: WorldData, boss_cfg: Dictionary, story_cfg: Dictionary) -> void:
	world = p_world
	var gen := world.generator
	var sp := gen.spawn_point()
	var ac: Dictionary = boss_cfg["arena"]
	var hw := int(ac["half_width"])
	arena_cx = clampi(sp.x + int(ac["offset_from_spawn"]), hw + 4, world.width - hw - 5)
	_build_arena(ac)
	var rc: Dictionary = story_cfg["ruin"]
	var rhw := int(rc["half_width"])
	ruin_cx = clampi(sp.x + int(rc["offset_from_spawn"]), rhw + 4, world.width - rhw - 40)
	_build_ruin(rc)
	var gx := clampi(sp.x + int(story_cfg["guide_npc"]["offset_from_spawn"]), 2, world.width - 3)
	guide_pos = Vector2(gx * Registry.TILE_SIZE + 8, gen.surface_height(gx) * Registry.TILE_SIZE - 1)
	active = world.width >= MIN_WIDTH
	if active:
		world.add_structure_tiles(_cells, _surface)
	_cells = {}
	landmarks = Landmarks.new(world, self)


func _put(x: int, y: int, name: String) -> void:
	if world.in_bounds(x, y):
		_cells[WorldData.edit_key(x, y)] = Registry.tile_id(name)


func _build_arena(ac: Dictionary) -> void:
	var gen := world.generator
	var hw := int(ac["half_width"])
	var blend := int(ac["blend"])
	arena_floor = gen.surface_height(arena_cx)
	arena_x0 = arena_cx - hw
	arena_x1 = arena_cx + hw
	var clear_h := int(ac["clear_height"])
	var rim := int(ac.get("blight_rim", 0))
	for x in range(arena_x0 - blend, arena_x1 + blend + 1):
		var sh := gen.surface_height(x)
		var k := 1.0
		if x < arena_x0:
			k = 1.0 - float(arena_x0 - x) / float(blend + 1)
		elif x > arena_x1:
			k = 1.0 - float(x - arena_x1) / float(blend + 1)
		var fy := int(round(lerpf(float(sh), float(arena_floor), k)))
		for y in range(mini(fy, sh) - clear_h, fy):
			_put(x, y, "air")
		var inner := x >= arena_x0 and x <= arena_x1
		var edge_dist := mini(absi(x - arena_x0), absi(x - arena_x1))
		var blighted := inner and edge_dist < rim and ((x * 7 + 3) % 5) != 0
		_put(x, fy, "blight_grass" if blighted else "grass")
		for y in range(fy + 1, maxi(sh, fy) + 3):
			if y > fy and (y < sh or y <= fy + 2):
				_put(x, y, "blight_root" if blighted and y <= fy + 1 else "dirt")
		_surface[x] = fy
	# Guardian seal in the floor, lanterns on posts, root ledges for building-free platforms.
	seal_tile = Vector2i(arena_cx, arena_floor)
	_put(arena_cx - 1, arena_floor, "guardian_seal")
	_put(arena_cx, arena_floor, "guardian_seal")
	_put(arena_cx + 1, arena_floor, "guardian_seal")
	for lx in ac.get("lanterns", []):
		var x := arena_cx + int(lx)
		_put(x, arena_floor - 1, "ancient_root")
		_put(x, arena_floor - 2, "ancient_root")
		_put(x, arena_floor - 3, "amber_lantern")
	for l in ac.get("ledges", []):
		for x in range(arena_cx + int(l[0]), arena_cx + int(l[1]) + 1):
			_put(x, arena_floor + int(l[2]), "ancient_root")
	# Two big root arches at the edges (decoration you walk under).
	for side in [-1, 1]:
		var bx: int = arena_cx + int(side) * (hw - 2)
		for y in range(arena_floor - 9, arena_floor):
			if y < arena_floor - 4:
				_put(bx, y, "ancient_root")
		for i in 5:
			_put(bx - side * i, arena_floor - 9 - (1 if i == 2 else 0), "ancient_root")


func _build_ruin(rc: Dictionary) -> void:
	var gen := world.generator
	var hw := int(rc["half_width"])
	var h := int(rc["height"])
	ruin_floor = gen.surface_height(ruin_cx) + int(rc["depth"])
	ruin_floor = mini(ruin_floor, world.height - 10)
	ruin_x0 = ruin_cx - hw
	ruin_x1 = ruin_cx + hw
	var top := ruin_floor - h - 1
	for x in range(ruin_x0 - 1, ruin_x1 + 2):
		for y in range(top - 1, ruin_floor + 2):
			var wall := x <= ruin_x0 or x >= ruin_x1 or y <= top or y >= ruin_floor
			_put(x, y, "ruin_brick" if wall else "air")
	# Broken pillars and a lantern inside.
	for px in [ruin_cx - 6, ruin_cx + 6]:
		for y in range(top + 1, top + 3):
			_put(px, y, "ruin_brick")
		_put(px, ruin_floor - 1, "ruin_brick")
	_put(ruin_cx - 4, ruin_floor - 1, "amber_lantern")
	_put(ruin_cx + 4, ruin_floor - 1, "amber_lantern")
	root_stone = Vector2i(ruin_cx, ruin_floor - 1)
	_put(ruin_cx, ruin_floor - 1, "root_stone")
	_put(ruin_cx, ruin_floor - 2, "root_stone")
	# Door in the east wall and a 3-tall staircase up to the surface (one tile per step).
	for y in range(ruin_floor - 3, ruin_floor):
		_put(ruin_x1, y, "air")
	var x := ruin_x1 + 1
	var y2 := ruin_floor
	while x < world.width - 2 and y2 > 2:
		var sh := gen.surface_height(x)
		_put(x, y2, "ruin_brick")
		for yy in range(y2 - 5, y2):
			_put(x, yy, "air")
		if y2 <= sh:
			stairs_top = Vector2i(x, y2)
			break
		x += 1
		y2 -= 1
	if stairs_top == Vector2i.ZERO:
		stairs_top = Vector2i(x, y2)


func arena_center_px() -> Vector2:
	return Vector2((arena_cx + 0.5) * Registry.TILE_SIZE, arena_floor * Registry.TILE_SIZE)


func in_arena(pos: Vector2, margin_tiles: float = 0.0) -> bool:
	var T := Registry.TILE_SIZE
	var mv := maxf(margin_tiles, 0.0)  # a negative margin only narrows the arena sideways
	return pos.x >= (arena_x0 - margin_tiles) * T and pos.x <= (arena_x1 + 1 + margin_tiles) * T \
		and pos.y >= (arena_floor - 30 - mv) * T and pos.y <= (arena_floor + 4 + mv) * T


func ruin_center_px() -> Vector2:
	return Vector2((ruin_cx + 0.5) * Registry.TILE_SIZE, (ruin_floor - 2) * Registry.TILE_SIZE)


## Landmark / area id at a pixel position ("library", "dungeon", ...), "" if none. The audio manager
## switches ambience and mini-boss music with it.
func landmark_at(pos: Vector2) -> String:
	return landmarks.landmark_at(pos) if landmarks != null else ""

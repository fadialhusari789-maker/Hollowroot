class_name PlayerView
extends Node2D
## Placeholder character, drawn with primitives. Reads a PlayerState; holds no game
## state of its own. Position is set from _physics_process so Godot's physics
## interpolation keeps it smooth on high-refresh displays.

var state: PlayerState
var is_local := false
var _walk := 0.0
var _shirt: Color
## Mining swing clock (view only): one cycle is a slow wind-up over the shoulder and a fast
## strike down at the block. A spark flashes at the block each time the strike lands.
const MINE_PERIOD := 0.42
var _mine_phase := 0.0
var _spark_t := 0.0
const SHIRTS := [Color("#3a7bd5"), Color("#d5503a"), Color("#3ad56b"), Color("#d5b23a")]


func setup(p_state: PlayerState, local: bool) -> void:
	state = p_state
	is_local = local
	_shirt = SHIRTS[(p_state.id - 1) % SHIRTS.size()]
	z_index = 5
	sync_to_state(0.0)
	reset_physics_interpolation()


## Call from _physics_process after each simulation tick.
func sync_to_state(delta: float) -> void:
	# step_offset is camera-only smoothing: drawing the body lower would sink it into blocks.
	position = state.pos + state.size * 0.5
	if state.on_ground and absf(state.vel.x) > 8.0:
		_walk += absf(state.vel.x) * delta * 0.09
	elif state.on_ground:
		_walk = lerpf(_walk, roundf(_walk / PI) * PI, 0.3)


func _process(delta: float) -> void:
	if state != null and state.mine_active and state.swing_kind == "":
		_mine_phase += delta / MINE_PERIOD
		if _mine_phase >= 1.0:
			_mine_phase -= 1.0
			_spark_t = 0.14  # the strike just landed
	else:
		_mine_phase = 0.0
	_spark_t = maxf(0.0, _spark_t - delta)
	queue_redraw()


## Arm angle offset (radians, before mirroring) for the mining swing at phase 0..1:
## up and back over the shoulder, then a fast chop down onto the block.
static func mine_swing_offset(s: float) -> float:
	var up := deg_to_rad(-88.0)
	var hit := deg_to_rad(6.0)
	if s < 0.62:
		var u := s / 0.62
		return lerpf(hit, up, 1.0 - (1.0 - u) * (1.0 - u))
	var v := (s - 0.62) / 0.38
	return lerpf(up, hit, v * v)


func _draw() -> void:
	if state == null or state.dead or state.form_cid != 0:
		return  # shapeshifted: the monster body is drawn by CombatView
	# Blink while invulnerable after a hit.
	if state.iframes > 0.0 and int(Time.get_ticks_msec() / 70) % 2 == 0:
		modulate.a = 0.35
	else:
		modulate.a = 1.0
	var f := float(state.facing)
	var skin := Color("#f1c27d")
	var hair := Color("#4a2e17")
	var pants := Color("#33384a")
	var shoe := Color("#241a14")
	var sheet := Sprites.tex("res://art/player/body.png")  # step 6: 32 x 48 frames, 6 columns x 5 rows
	var sprite := sheet != null
	# Art is drawn in a 14x38 design space and scaled to the (data-driven) hitbox size.
	var sc := Vector2(state.size.x / 14.0, state.size.y / 38.0)
	var hh := 19.0
	if sprite:
		sc = Vector2.ONE
		var col := 0
		var row := 0
		var tt := Time.get_ticks_msec() * 0.001
		if state.dead:
			row = 4
		elif not state.on_ground:
			row = 2 if state.vel.y < 0.0 else 3
		elif absf(state.vel.x) > 8.0:
			row = 1
			col = int(fposmod(_walk / PI, 1.0) * 6.0) % 6
		else:
			col = int(tt * 2.0) % 2
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(f, 1.0))
		draw_texture_rect_region(sheet, Rect2(-16, -24, 32, 48), Rect2(col * 32, row * 48, 32, 48), Color.WHITE)
		# Worn armour overlays (art/armor/<worn_sprite>.png, same frames as the body) when art exists.
		# One sheet per armour set is fine: the same texture is only drawn once.
		var drawn: Array = []
		for slot_id in ["legs", "body", "head"]:
			var worn: Dictionary = state.equip.get(slot_id, {})
			if not worn.is_empty():
				var ov := Sprites.armor_overlay(String(worn["id"]))
				if ov != null and not drawn.has(ov):
					drawn.append(ov)
					draw_texture_rect_region(ov, Rect2(-16, -24, 32, 48), Rect2(col * 32, row * 48, 32, 48), Color.WHITE)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		draw_set_transform(Vector2.ZERO, 0.0, sc)
		# Legs (origin = box centre; feet at +hh).
		var air := not state.on_ground
		var swing := 0.0 if air else sin(_walk) * 5.0
		var l1 := Vector2(-4.5 + (swing if not air else 2.0) * f, 0)
		var l2 := Vector2(0.5 + (-swing if not air else -2.0) * f, 0)
		draw_rect(Rect2(Vector2(l1.x, hh - 13), Vector2(4, 13)), pants)
		draw_rect(Rect2(Vector2(l2.x, hh - 13), Vector2(4, 13)), pants.darkened(0.15))
		draw_rect(Rect2(Vector2(l1.x - 0.5, hh - 3), Vector2(5, 3)), shoe)
		draw_rect(Rect2(Vector2(l2.x - 0.5, hh - 3), Vector2(5, 3)), shoe)
		# Torso.
		draw_rect(Rect2(Vector2(-5.5, -hh + 12), Vector2(11, 13)), _shirt)
		draw_rect(Rect2(Vector2(-5.5, -hh + 22), Vector2(11, 3)), _shirt.darkened(0.25))
		# Head.
		draw_rect(Rect2(Vector2(-5, -hh), Vector2(10, 12)), skin)
		draw_rect(Rect2(Vector2(-5.5, -hh - 1), Vector2(11, 5)), hair)
		draw_rect(Rect2(Vector2(-5.5 if f < 0 else 3.5, -hh + 2), Vector2(2, 8)), hair)
		var eye_x := 1.5 if f > 0 else -3.5
		draw_rect(Rect2(Vector2(eye_x, -hh + 5), Vector2(2, 2)), Color.WHITE)
		draw_rect(Rect2(Vector2(eye_x + (1 if f > 0 else 0), -hh + 5), Vector2(1, 2)), Color("#1a1a1a"))
	# Arm + held item. While using an item the arm points at the cursor and swings.
	var stack := state.held_stack()
	var item: Dictionary = Registry.item_def(stack["id"]) if not stack.is_empty() else {}
	var shoulder := Vector2(0, -5) if sprite else Vector2(0, -hh + 14)
	var using := state.swing_time > 0.0
	var arm_dir := Vector2(0.18 * f, 1.0).normalized()
	var melee := using and state.swing_kind == "melee" and item.has("weapon")
	if melee:
		var w: Dictionary = item["weapon"]
		var prog := 1.0 - state.swing_time / maxf(state.swing_total, 0.001)
		var half := deg_to_rad(float(w.get("arc_deg", 100)) * 0.5)
		if w.get("shape", "arc") == "thrust":
			arm_dir = state.swing_dir
		else:
			arm_dir = Vector2.from_angle(state.swing_dir.angle() + f * lerpf(-half, half, prog))
	elif using and state.swing_kind in ["cast", "throw"]:
		arm_dir = state.swing_dir
	elif using and state.swing_kind == "":
		var to_aim: Vector2 = (state.input["aim"] as Vector2) - (position + shoulder * sc)
		if to_aim.length() < 1.0:
			to_aim = Vector2(f, 0)
		var base_ang := to_aim.angle()
		var off := mine_swing_offset(_mine_phase) if state.mine_active else 0.0
		arm_dir = Vector2.from_angle(base_ang + off * f)
	var hand := shoulder + arm_dir * 10.0
	if sprite:
		_draw_sprite_arm(shoulder, hand, arm_dir, item, stack, using)
		_draw_mine_spark()
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if not is_local:
			var font0 := ThemeDB.fallback_font
			draw_string(font0, Vector2(-24, -state.size.y * 0.5 - 8), state.display_name, HORIZONTAL_ALIGNMENT_CENTER, 48, 10, Color(1, 1, 1, 0.9))
		return
	draw_line(shoulder, hand, skin, 4.0)
	draw_circle(hand, 2.2, skin)
	if not item.is_empty():
		var col := Color(String(item.get("color", "#ffffff")))
		if item.has("weapon"):
			var dir := arm_dir if using else Vector2(f * 0.55, -0.85).normalized()
			var perp := Vector2(-dir.y, dir.x)
			var base := hand + dir * 2.0
			var wd: Dictionary = item["weapon"]
			var blade := float(wd.get("reach", 36)) * 0.6
			if wd.get("shape", "arc") == "thrust" and using:
				blade *= 0.55 + 0.45 * sin((1.0 - state.swing_time / maxf(state.swing_total, 0.001)) * PI)
			var tip := hand + dir * blade
			draw_line(hand - dir * 4.0, base, Color("#7a5230"), 2.5)
			draw_line(base - perp * 4.0, base + perp * 4.0, Color("#b98a4a"), 2.0)
			draw_line(base, tip, col.lightened(0.25), 3.0)
			draw_line(base, tip, Color(1, 1, 1, 0.5), 1.0)
		elif item.has("spell"):
			var dir2 := arm_dir if using else Vector2(f * 0.5, -0.85).normalized()
			var tip2 := hand + dir2 * 16.0
			draw_line(hand - dir2 * 6.0, tip2, Color("#7a5230"), 2.5)
			draw_circle(tip2, 3.5 + (1.5 if using else 0.0), Color(1, 0.55, 0.15, 0.9))
			draw_circle(tip2, 1.8, Color(1, 0.95, 0.6))
		elif item.has("monster"):
			pass
		elif item.has("tool"):
			var dir := arm_dir if using else Vector2(f * 0.6, -0.8).normalized()
			var tip := hand + dir * 11.0
			draw_line(hand - dir * 3.0, tip, Color("#7a5230"), 2.5)
			var perp := Vector2(-dir.y, dir.x)
			draw_line(tip - perp * 5.5, tip + perp * 5.5, col, 3.0)
			draw_line(tip - perp * 5.5, tip - perp * 5.5 + dir * 3.0, col, 2.5)
			draw_line(tip + perp * 5.5, tip + perp * 5.5 + dir * 3.0, col, 2.5)
		else:
			draw_rect(Rect2(hand + Vector2(-3, -9), Vector2(7, 7)), col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if not is_local:
		var font := ThemeDB.fallback_font
		draw_string(font, Vector2(-24, -state.size.y * 0.5 - 8), state.display_name, HORIZONTAL_ALIGNMENT_CENTER, 48, 10, Color(1, 1, 1, 0.9))


## Step 6: arm sprite (16 x 8, shoulder pivot at (3, 4)) plus the held item's icon at the hand.
## The body frames already hold a resting arm, so the separate arm only shows while an item is held.
func _draw_sprite_arm(shoulder: Vector2, hand: Vector2, arm_dir: Vector2, item: Dictionary, stack: Dictionary, using: bool) -> void:
	if item.is_empty() or item.has("monster"):
		return
	var f := float(state.facing)
	var arm := Sprites.tex("res://art/player/arm.png")
	var dir := arm_dir if using else Vector2(f * 0.8, 0.6).normalized()
	var hnd := shoulder + dir * 10.0
	if arm != null:
		draw_set_transform(shoulder, dir.angle(), Vector2.ONE)
		draw_texture_rect(arm, Rect2(-3, -4, 16, 8), false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var icon := Sprites.item_icon(String(stack["id"]))
	if icon == null or item.has("places") or item.has("places_object"):
		return
	# Weapons, tools and staffs are drawn handle bottom-left to tip top-right (45 degrees).
	var idir := dir if using else Vector2(f * 0.55, -0.85).normalized()
	var pose := Sprites.held_pose(String(stack["id"]))
	var centre := hnd + idir * 7.0 + Vector2(float(pose.get("grip", [0, 0])[0]) * f, float(pose.get("grip", [0, 0])[1]))
	var rot := idir.angle() + PI * 0.25 + deg_to_rad(float(pose.get("angle", 0.0))) * f
	var sx := 1.0
	if idir.x < 0.0:
		rot = idir.angle() + PI * 0.75
		sx = -1.0
	var isz := 32.0 * float(pose.get("scale", 1.0))
	draw_set_transform(centre, rot, Vector2(sx, 1.0))
	draw_texture_rect(icon, Rect2(-isz * 0.5, -isz * 0.5, isz, isz), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## A small burst where the tool lands on the block (a few pixels, fades in 0.14 s).
func _draw_mine_spark() -> void:
	if _spark_t <= 0.0 or state.mine_target.x < 0:
		return
	var tc := Vector2((state.mine_target.x + 0.5) * 16.0, (state.mine_target.y + 0.5) * 16.0) - position
	var k := _spark_t / 0.14
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for i in 5:
		var a := float(i) * 1.2566 + 0.4
		var r := (1.0 - k) * 9.0 + 2.0
		draw_rect(Rect2(tc + Vector2.from_angle(a) * r - Vector2(1, 1), Vector2(2, 2)), Color(1.0, 0.92, 0.6, k))

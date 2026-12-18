class_name CombatView
extends Node2D
## Presentation of creatures, projectiles, melee arcs and combat effects (damage
## numbers, sparks, capture animation). Reads the simulation, never changes it.
## Two instances: layer "creatures" (z 4, lit by the darkness overlay) and layer
## "fx" (z 60, always visible).

const T := Registry.TILE_SIZE

var sim: Simulation
var local_pid := 1
var layer := "creatures"
var fx: Array = []
var _time := 0.0


func setup(p_sim: Simulation, pid: int, p_layer: String) -> void:
	sim = p_sim
	local_pid = pid
	layer = p_layer
	z_index = 4 if layer == "creatures" else 60
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if layer == "fx":
		sim.damage_dealt.connect(_on_damage)
		sim.creature_died.connect(_on_died)
		sim.projectile_removed.connect(_on_projectile_removed)
		sim.capture_resolved.connect(_on_capture_resolved)
		sim.capture_shake.connect(_on_capture_shake)
		sim.healed.connect(_on_healed)
		sim.creature_attacked.connect(_on_attacked)
		sim.creature_removed.connect(_on_removed)
		sim.ability_event.connect(_on_ability)
		sim.creature_quirk.connect(_on_quirk)


func _process(delta: float) -> void:
	_time += delta
	for e in fx:
		e["t"] += delta
		e["pos"] += e["vel"] * delta
		e["vel"].y += float(e.get("grav", 0.0)) * delta
	fx = fx.filter(func(e): return e["t"] < e["life"])
	queue_redraw()


# ------------------------------------------------------------------ effects

func _add(kind: String, pos: Vector2, vel: Vector2, life: float, col: Color, extra: Dictionary = {}) -> void:
	var e := {"kind": kind, "pos": pos, "vel": vel, "t": 0.0, "life": life, "col": col}
	e.merge(extra, true)
	fx.append(e)


func _sparks(pos: Vector2, n: int, col: Color, speed := 110.0) -> void:
	for i in n:
		var a := randf() * TAU
		_add("spark", pos, Vector2.from_angle(a) * randf_range(speed * 0.4, speed), randf_range(0.25, 0.5), col, {"grav": 380.0, "size": randf_range(1.5, 3.0)})


func _puff(pos: Vector2, n: int, col: Color) -> void:
	for i in n:
		_add("puff", pos + Vector2(randf_range(-6, 6), randf_range(-6, 6)), Vector2(randf_range(-30, 30), randf_range(-45, -10)), randf_range(0.4, 0.7), col, {"size": randf_range(3.0, 6.0)})


func _on_damage(info: Dictionary) -> void:
	var pos: Vector2 = info["pos"] + Vector2(randf_range(-4, 4), -10)
	var amount := int(info["amount"])
	if amount <= 0:
		_add("text", pos, Vector2(0, -30), 0.7, Color(0.8, 0.8, 0.85), {"text": "Immune", "size": 11})
		return
	var col := Color(1, 1, 1)
	var sz := 12 + mini(amount / 2, 8)
	if info["target"] == "player":
		col = Color(1, 0.3, 0.3)
		sz = 16
	elif info.get("ally", false):
		col = Color(1, 0.55, 0.35)
	elif info["element"] == "fire":
		col = Color(1, 0.65, 0.2)
	if float(info.get("mult", 1.0)) > 1.01:
		col = Color(1, 0.9, 0.3)
		sz += 3
	_add("text", pos, Vector2(randf_range(-8, 8), -55), 0.8, col, {"text": str(amount), "size": sz, "grav": 60.0})
	_sparks(info["pos"], 5, Color(1, 0.9, 0.6) if info["target"] != "player" else Color(1, 0.3, 0.3))


func _on_died(_id: int, _kind: String, pos: Vector2) -> void:
	_puff(pos, 8, Color(0.85, 0.85, 0.9, 0.8))
	_sparks(pos, 8, Color(1, 0.85, 0.4), 160.0)


func _on_quirk(id: int, quirk: String, text: String) -> void:
	var c: CreatureState = sim.creatures.get(id)
	if c == null:
		return
	if text != "":
		var col := Color(1, 1, 0.85) if not quirk.begins_with("react_") else Color(1, 0.9, 0.6)
		_add("text", c.pos + Vector2(c.size.x * 0.5, -14.0), Vector2(0, -12), 1.3 if not quirk.begins_with("react_") else 0.8, col, {"text": text, "size": 12})
	for q in c.def().get("quirks", []):
		if q["id"] == quirk:
			match String(q.get("fx", "")):
				"embers":
					_sparks(c.center() + Vector2(c.facing * 10, -4), 8, Color(1, 0.6, 0.2), 90.0)
				"dirt":
					for i in 6:
						_add("spark", c.center() + Vector2(c.facing * 8, 4), Vector2(randf_range(-40, 40), randf_range(-90, -30)), 0.5, Color("#6b5445"), {"grav": 380.0, "size": 2.5})
				"steam":
					_puff(c.center() + Vector2(c.facing * 16, -6), 4, Color(1, 1, 1, 0.7))
				"sparkle":
					for i in 6:
						_add("star", c.center() + Vector2(randf_range(-12, 12), randf_range(-10, 8)), Vector2(0, -15), 0.9, Color(0.7, 1, 1), {"size": 2.0})


func _on_ability(ev: Dictionary) -> void:
	var pos: Vector2 = ev.get("pos", Vector2.ZERO)
	match String(ev["t"]):
		"breath", "form_attack":
			if ev["t"] == "breath":
				_puff(pos + Vector2(ev.get("dir", Vector2.RIGHT).x * 14.0, -2), 5, Color(1, 0.6, 0.2, 0.7))
		"dig_step":
			for cell in ev.get("tiles", []):
				var tp := Vector2((cell.x + 0.5) * T, (cell.y + 0.5) * T)
				for i in 2:
					_add("spark", tp, Vector2(randf_range(-50, 50), randf_range(-70, -10)), 0.45, Color("#8a6a4a"), {"grav": 380.0, "size": 2.5})
		"flare":
			_add("ring", pos, Vector2.ZERO, 0.8, Color(0.8, 1, 1), {"size": 80.0})
			_add("text", pos + Vector2(0, -22), Vector2(0, -20), 0.9, Color(0.8, 1, 1), {"text": "Flare!", "size": 14})
		"mount":
			_puff(pos, 5, Color(1, 1, 1, 0.6))
			_add("text", pos + Vector2(0, -34), Vector2(0, -20), 0.9, Color(0.8, 1, 0.8), {"text": "Giddy-up!", "size": 14})
		"dismount":
			_puff(pos, 3, Color(1, 1, 1, 0.5))
		"shield_up":
			_add("ring", pos, Vector2.ZERO, 0.5, Color(0.5, 0.95, 1), {"size": float(ev.get("radius", 4.5)) * T * 0.9})
		"shield_block":
			_sparks(pos, 6, Color(0.5, 0.95, 1), 120.0)
			_add("text", pos + Vector2(0, -26), Vector2(0, -35), 0.7, Color(0.5, 0.95, 1), {"text": "Blocked!", "size": 13})
		"charge":
			_puff(pos, 4, Color(0.8, 0.7, 0.55, 0.7))
		"charge_hit":
			_sparks(pos, 10, Color(1, 0.9, 0.5), 170.0)
			_add("text", pos + Vector2(0, -22), Vector2(0, -35), 0.7, Color(1, 0.9, 0.5), {"text": "BONK!", "size": 16})
		"launch":
			for i in 14:
				_add("puff", pos + Vector2(randf_range(-14, 14), randf_range(0, 8)), Vector2(randf_range(-40, 40), randf_range(-120, -30)), 0.8, Color(0.9, 0.6, 0.95, 0.8), {"size": randf_range(3, 6)})
			_add("text", pos + Vector2(0, -24), Vector2(0, -30), 0.8, Color(0.95, 0.7, 1), {"text": "FWOOMP!", "size": 16})
		"bounce":
			_add("ring", pos + Vector2(0, -8), Vector2.ZERO, 0.4, Color(0.95, 0.7, 1), {"size": 26.0})
			_add("text", pos + Vector2(0, -22), Vector2(0, -30), 0.6, Color(0.95, 0.7, 1), {"text": "Boing!", "size": 14})
		"ore_ping":
			_add("ring", pos, Vector2.ZERO, 1.2, Color(0.5, 1, 1), {"size": 260.0})
		"transform":
			_puff(pos, 14, Color(0.8, 1, 0.8, 0.8))
			_add("ring", pos, Vector2.ZERO, 0.6, Color(0.7, 1, 0.7), {"size": 50.0})
			for i in 10:
				_add("star", pos, Vector2.from_angle(TAU * float(i) / 10.0) * randf_range(40, 100), 0.8, Color(0.8, 1, 0.5), {"size": 3.0})
		"revert":
			_puff(pos, 10, Color(1, 1, 1, 0.7))
			_add("ring", pos, Vector2.ZERO, 0.5, Color(1, 1, 1), {"size": 36.0})


func _on_removed(id: int, reason: String) -> void:
	if reason == "recalled":
		pass


func _on_projectile_removed(_id: int, reason: String, pos: Vector2) -> void:
	if reason == "expired":
		return
	_sparks(pos, 5, Color(1, 0.6, 0.2), 90.0)


func _on_attacked(id: int, _kind: String) -> void:
	var c: CreatureState = sim.creatures.get(id)
	if c != null:
		_puff(c.center() + Vector2(c.facing * 12, 0), 3, Color(1, 0.6, 0.2, 0.7))


func _on_capture_shake(id: int, _n: int) -> void:
	var c: CreatureState = sim.creatures.get(id)
	if c != null:
		_add("ring", c.center(), Vector2.ZERO, 0.35, Color(0.5, 1, 0.55), {"size": 14.0})


func _on_capture_resolved(id: int, _pid: int, ok: bool, _uid: int) -> void:
	var c: CreatureState = sim.creatures.get(id)
	if c == null:
		return
	var pos := c.center()
	if ok:
		for i in 12:
			_add("star", pos, Vector2.from_angle(TAU * float(i) / 12.0) * randf_range(50, 110) + Vector2(0, -30), 0.9, Color(1, 0.95, 0.4), {"size": randf_range(2.5, 4.5), "grav": 120.0})
		_add("ring", pos, Vector2.ZERO, 0.6, Color(0.6, 1, 0.6), {"size": 34.0})
		_add("text", pos + Vector2(0, -24), Vector2(0, -26), 1.4, Color(0.7, 1, 0.7), {"text": "Captured!", "size": 18})
	else:
		_puff(pos, 10, Color(0.7, 1, 0.7, 0.8))
		_add("text", pos + Vector2(0, -24), Vector2(0, -26), 1.0, Color(1, 0.5, 0.4), {"text": "Broke free!", "size": 15})


func _on_healed(_pid: int, _target: String, amount: int, pos: Vector2) -> void:
	_add("text", pos + Vector2(0, -22), Vector2(0, -40), 0.9, Color(0.5, 1, 0.5), {"text": "+%d" % amount, "size": 15})
	for i in 6:
		_add("star", pos + Vector2(randf_range(-8, 8), randf_range(-4, 8)), Vector2(randf_range(-12, 12), randf_range(-60, -25)), 0.8, Color(0.5, 1, 0.5), {"size": 2.5})


# ------------------------------------------------------------------- drawing

func _draw() -> void:
	if sim == null:
		return
	if layer == "creatures":
		for id in sim.creatures:
			_draw_creature(sim.creatures[id])
			_draw_telegraph(sim.creatures[id])
	else:
		for id in sim.projectiles:
			_draw_projectile(sim.projectiles[id])
		for pid in sim.players:
			_draw_swing(sim.players[pid])
		_draw_sensed_ores()
		for e in fx:
			_draw_fx(e)


func _txt(pos: Vector2, text: String, size: int, col: Color) -> void:
	var font := ThemeDB.fallback_font
	draw_string_outline(font, pos - Vector2(80, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 160, size, 4, Color(0, 0, 0, col.a))
	draw_string(font, pos - Vector2(80, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 160, size, col)


## Ore the local player's Crystal Bat senses: pulsing gold diamonds, through the rock.
func _draw_sensed_ores() -> void:
	var ores: Array = sim.combat.abilities.sensed_ores(local_pid)
	if ores.is_empty():
		return
	var pulse := 0.6 + 0.4 * sin(_time * 5.0)
	for v in ores:
		var c := Vector2((v.x + 0.5) * T, (v.y + 0.5) * T)
		var id := sim.world.get_tile(v.x, v.y)
		var col := Color(String(Registry.tile_def(id).get("ore_color", "#ffffff")))
		col = col.lightened(0.3)
		col.a = 0.55 + 0.35 * pulse
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -7), c + Vector2(7, 0), c + Vector2(0, 7), c + Vector2(-7, 0)]), col)
		draw_polyline(PackedVector2Array([c + Vector2(0, -7), c + Vector2(7, 0), c + Vector2(0, 7), c + Vector2(-7, 0), c + Vector2(0, -7)]), Color(1, 1, 1, 0.8), 1.2)


func _pose_of(c: CreatureState) -> Dictionary:
	if c.quirk == "":
		return {"pose": "", "pose_p": 0.0}
	var prog := 1.0 - c.quirk_t / maxf(c.quirk_dur, 0.01)
	if c.quirk.begins_with("react_"):
		return {"pose": "react", "pose_p": prog}
	if c.quirk == "dizzy":
		return {"pose": "dizzy", "pose_p": prog}
	for q in c.def().get("quirks", []):
		if q["id"] == c.quirk:
			return {"pose": q["pose"], "pose_p": prog}
	return {"pose": "", "pose_p": 0.0}


func _draw_creature(c: CreatureState) -> void:
	if c.abil.has("hidden"):
		return  # a burrowed boss: StoryView draws the rumble on the surface instead
	var def := c.def()
	var center := c.center()
	var captured_scale := 1.0
	if c.mode == "capturing":
		captured_scale = clampf(1.0 - float(c.cap["t"]) / 0.35, 0.0, 1.0)
	# Soft blink while the ally has iframes.
	var st := {"t": c.phase, "vel": c.vel, "on_ground": c.on_ground, "mode": c.mode, "flash": c.flash, "facing": c.facing, "scale": captured_scale,
		"act": c.act, "shield": c.abil.has("shield_t"), "ridden": c.rider_pid != 0, "abil": c.abil,
		"sprite_id": c.kind, "variant": c.variant, "size": [c.size.x, c.size.y], "fly": String(def.get("move", {}).get("type", "")) == "fly"}
	st.merge(_pose_of(c), true)
	CreatureArt.draw(self, def["art"], st, center)
	if c.variant != "":
		for i in 3:
			var a := _time * 2.0 + float(i) * 2.1
			var sp := center + Vector2(cos(a) * c.size.x * 0.6, sin(a * 1.3) * c.size.y * 0.6)
			var k := 0.5 + 0.5 * sin(_time * 6.0 + float(i) * 1.7)
			draw_colored_polygon(PackedVector2Array([sp + Vector2(0, -3.5 * k), sp + Vector2(1, -1), sp + Vector2(3.5 * k, 0), sp + Vector2(1, 1), sp + Vector2(0, 3.5 * k), sp + Vector2(-1, 1), sp + Vector2(-3.5 * k, 0), sp + Vector2(-1, -1)]), Color(1, 0.95, 0.5, 0.9))
	if c.possessed:
		var py := c.pos.y - 12.0
		draw_colored_polygon(PackedVector2Array([Vector2(center.x - 5, py - 7), Vector2(center.x + 5, py - 7), Vector2(center.x, py)]), Color(1, 0.9, 0.3))
		_txt(Vector2(center.x, py - 11), sim.players[c.owner_pid].display_name if sim.players.has(c.owner_pid) else "You", 11, Color(1, 0.95, 0.5))
		return
	if c.burn_time > 0.0:
		for i in 2:
			var ph := _time * 9.0 + float(i) * 2.0
			draw_circle(center + Vector2(sin(ph) * c.size.x * 0.3, -c.size.y * 0.3 - fposmod(ph, 3.0) * 3.0), 2.5, Color(1, 0.6, 0.15, 0.8))
	if c.mode == "capturing":
		_draw_orb(c)
		return
	var top := c.pos.y - 6.0
	var cap: Dictionary = def.get("capture", {})
	var capturable := c.owner_pid == 0 and Combat.capture_allowed(c.hp, c.hp_max, cap)
	if c.hp < c.hp_max or c.owner_pid != 0:
		var w := maxf(c.size.x, 22.0)
		var r := Rect2(center.x - w * 0.5, top - 2.0, w, 4.0)
		draw_rect(r.grow(1.0), Color(0, 0, 0, 0.75))
		var frac := Combat.hp_frac(c.hp, c.hp_max)
		var bar_col := Color(0.35, 0.9, 0.4) if c.owner_pid != 0 else (Color(0.5, 1.0, 0.5) if capturable else Color(0.9, 0.25, 0.25))
		draw_rect(Rect2(r.position, Vector2(r.size.x * frac, r.size.y)), bar_col)
		if not cap.is_empty() and c.owner_pid == 0:
			var tx := r.position.x + r.size.x * float(cap.get("threshold", 0.4))
			draw_line(Vector2(tx, r.position.y - 1), Vector2(tx, r.end.y + 1), Color(1, 0.95, 0.3), 1.0)
	if capturable:
		var pulse := 0.6 + 0.4 * sin(_time * 7.0)
		draw_circle(Vector2(center.x, top - 11.0), 4.5, Color(0.2, 0.7, 0.3, 0.9 * pulse))
		draw_circle(Vector2(center.x, top - 11.0), 4.5, Color(0.7, 1, 0.7), false, 1.0)
		draw_circle(Vector2(center.x - 1.5, top - 12.5), 1.2, Color(1, 1, 1, 0.8))
	elif c.owner_pid != 0:
		draw_colored_polygon(PackedVector2Array([Vector2(center.x - 3, top - 11), Vector2(center.x + 3, top - 11), Vector2(center.x, top - 6)]), Color(0.4, 1, 0.5, 0.9))


func _draw_orb(c: CreatureState) -> void:
	var cp: Dictionary = c.cap
	var t: float = cp["t"]
	var st: float = cp["shake_time"]
	var drop := clampf(t / 0.35, 0.0, 1.0)
	var pos := c.center().lerp(Vector2(c.center().x, c.pos.y + c.size.y - 9.0), drop)
	var u := fmod(t, st) / st
	var shaking: bool = int(cp["shake_i"]) < int(cp["shakes"]) and t > 0.2
	var rot := sin(u * TAU * 1.5) * 0.45 * (1.0 - u) if shaking else 0.0
	draw_set_transform(pos, rot, Vector2.ONE)
	var orb := Sprites.tex("res://art/fx/capture_orb.png")
	if orb != null:
		draw_texture_rect_region(orb, Rect2(-12, -12, 24, 24), Rect2((0 if not shaking else (1 if sin(u * TAU * 3.0) > 0.0 else 2)) * 24, 0, 24, 24))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	draw_circle(Vector2.ZERO, 11.0 + 2.0 * sin(_time * 10.0), Color(0.4, 1, 0.5, 0.25))
	draw_circle(Vector2.ZERO, 9.0, Color("#3fae55"))
	draw_circle(Vector2.ZERO, 9.0, Color("#1e6a30"), false, 1.5)
	draw_circle(Vector2(-3, -3), 2.5, Color(1, 1, 1, 0.65))
	draw_colored_polygon(PackedVector2Array([Vector2(0, -8), Vector2(8, -14), Vector2(5, -6)]), Color("#7ce08a"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Step 7 mini-boss wind-up: a pulsing red ring/arrow shows what is about to happen and where.
func _draw_telegraph(c: CreatureState) -> void:
	if c.owner_pid != 0 or not c.abil.has("mb"):
		return
	var mb: Dictionary = c.abil["mb"]
	var cur := String(mb.get("cur", ""))
	if cur == "":
		return
	var atk: Dictionary = c.def().get("miniboss", {}).get("attacks", {}).get(cur, {})
	var pulse := 0.35 + 0.25 * sin(float(Time.get_ticks_msec()) / 70.0)
	var col := Color(1.0, 0.25, 0.2, pulse)
	var ctr := c.center()
	match String(atk.get("type", "")):
		"ring":
			draw_arc(ctr, float(atk.get("radius", 5)) * 16.0, 0.0, TAU, 48, col, 2.0)
		"pull":
			draw_arc(ctr, float(atk.get("radius", 10)) * 16.0, 0.0, TAU, 48, Color(0.6, 0.4, 1.0, pulse), 2.0)
		"fan", "aimed":
			for pid in sim.players:
				var pl: PlayerState = sim.players[pid]
				if not pl.dead:
					draw_line(ctr, ctr + (pl.center() - ctr).normalized() * 90.0, col, 2.0)
					break
		"summon":
			draw_circle(ctr + Vector2(0, -22), 5.0, Color(0.7, 1.0, 0.7, pulse))


func _draw_projectile(pr: Dictionary) -> void:
	var pos: Vector2 = pr["pos"]
	var vel: Vector2 = pr["vel"]
	var fxn: String = String({"bolt": "ember_bolt", "flame": "flame_puff", "charm": "capture_charm"}.get(pr["kind"], ""))
	if pr["kind"] == "bolt" and String(pr.get("element", "")) in ["nature", "spore", "poison"]:
		fxn = "spore_bolt"
	elif pr["kind"] == "bolt" and String(pr.get("element", "")) in ["ice", "frost", "water"]:
		fxn = "frost_bolt"
	elif pr["kind"] == "bolt" and String(pr.get("element", "")) in ["lightning", "electric", "shock", "spark"]:
		fxn = "spark_bolt"
	if bool(pr.get("dart", false)):
		fxn = "dart"  # step 8: trap dart (art/fx/dart.png, 4 frames facing right)
	var fxt: Texture2D = Sprites.fx_tex(fxn) if fxn != "" else null
	if fxt != null:
		var fi := int(float(pr["age"]) * 14.0) % 4
		if pr["kind"] == "flame":
			fi = clampi(int(clampf(float(pr["age"]) / 0.35, 0.0, 0.99) * 4.0), 0, 3)
		var ang := vel.angle() if pr["kind"] == "bolt" and vel.length() > 0.1 else (float(pr["age"]) * 14.0 if pr["kind"] == "charm" else 0.0)
		draw_set_transform(pos, ang, Vector2.ONE)
		var fw := float(fxt.get_width()) / 4.0  # 16 for old sheets, 32 for the wider Gemini ember bolt
		draw_texture_rect_region(fxt, Rect2(-fw * 0.5 + (fw - 16.0) * 0.4, -8, fw, 16), Rect2(fi * fw, 0, fw, 16))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	match pr["kind"]:
		"bolt":
			for i in 5:
				var tp := pos - vel.normalized() * float(i) * 4.0
				draw_circle(tp, 5.0 - i * 0.8, Color(1, 0.55 + i * 0.05, 0.15, 0.85 - i * 0.15))
			draw_circle(pos, 3.0, Color(1, 0.95, 0.6))
		"flame":
			var k := clampf(float(pr["age"]) / 0.35, 0.0, 1.0)
			draw_circle(pos, 7.0 * (1.0 - k * 0.5), Color(1, 0.45, 0.1, 0.55))
			draw_circle(pos, 4.0 * (1.0 - k * 0.5), Color(1, 0.85, 0.3, 0.9))
		"charm":
			var a := float(pr["age"]) * 14.0
			draw_set_transform(pos, a, Vector2.ONE)
			draw_circle(Vector2.ZERO, 5.5, Color("#3fae55"))
			draw_circle(Vector2.ZERO, 5.5, Color("#1e6a30"), false, 1.2)
			draw_colored_polygon(PackedVector2Array([Vector2(0, -5), Vector2(5, -9), Vector2(3, -3)]), Color("#7ce08a"))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			draw_circle(pos, 9.0, Color(0.4, 1, 0.5, 0.18))


func _draw_swing(p: PlayerState) -> void:
	if p.dead or p.swing_kind != "melee" or p.swing_time <= 0.0:
		return
	var w: Dictionary = p.swing_weapon
	var prog := 1.0 - p.swing_time / maxf(p.swing_total, 0.001)
	var half := deg_to_rad(float(w.get("arc_deg", 100)) * 0.5)
	var base := p.swing_dir.angle()
	var f := float(p.facing)
	var origin := sim.combat.shoulder(p)
	var r := float(w.get("reach", 36)) * 0.92
	if w.get("shape", "arc") == "thrust":
		var a := 1.0 - absf(prog - 0.5) * 1.6
		draw_line(origin + p.swing_dir * 14.0, origin + p.swing_dir * r * clampf(prog * 1.6, 0.3, 1.0), Color(1, 0.97, 0.85, clampf(a, 0.0, 0.8)), 4.0)
		return
	var segs := 10
	for i in segs:
		var p0 := maxf(0.0, prog - 0.45 + 0.45 * float(i) / segs)
		var p1 := maxf(0.0, prog - 0.45 + 0.45 * float(i + 1) / segs)
		var a0 := base + f * lerpf(-half, half, p0)
		var a1 := base + f * lerpf(-half, half, p1)
		var alpha := float(i + 1) / segs * (1.0 - prog * 0.6)
		draw_line(origin + Vector2.from_angle(a0) * r, origin + Vector2.from_angle(a1) * r, Color(1, 0.97, 0.85, alpha * 0.9), 2.0 + 5.0 * float(i) / segs)


func _draw_fx(e: Dictionary) -> void:
	var k: float = e["t"] / e["life"]
	var col: Color = e["col"]
	var pos: Vector2 = e["pos"]
	match e["kind"]:
		"text":
			col.a = 1.0 - maxf(0.0, (k - 0.6) / 0.4)
			_txt(pos, e["text"], int(e["size"]), col)
		"spark":
			col.a = 1.0 - k
			draw_rect(Rect2(pos - Vector2.ONE * e["size"] * 0.5, Vector2.ONE * e["size"]), col)
		"puff":
			col.a = 0.6 * (1.0 - k)
			draw_circle(pos, float(e["size"]) * (1.0 + k * 1.5), col)
		"ring":
			col.a = 0.9 * (1.0 - k)
			draw_arc(pos, float(e["size"]) * (0.3 + k), 0.0, TAU, 24, col, 2.0)
		"star":
			col.a = 1.0 - k
			var s: float = e["size"]
			var star := Sprites.tex("res://art/fx/star.png")
			if star != null:
				var sz := maxf(8.0, s * 3.2)
				draw_texture_rect_region(star, Rect2(pos - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), Rect2(minf(floorf(k * 4.0), 3.0) * 8.0, 0, 8, 8), Color(1, 1, 1, col.a))
				return
			draw_colored_polygon(PackedVector2Array([pos + Vector2(0, -s * 1.6), pos + Vector2(s * 0.5, -s * 0.5), pos + Vector2(s * 1.6, 0), pos + Vector2(s * 0.5, s * 0.5), pos + Vector2(0, s * 1.6), pos + Vector2(-s * 0.5, s * 0.5), pos + Vector2(-s * 1.6, 0), pos + Vector2(-s * 0.5, -s * 0.5)]), col)

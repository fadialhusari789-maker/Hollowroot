class_name CombatSystem
extends RefCounted
## Authoritative combat: damage, projectiles, creatures, capture, party. Owned by
## the Simulation (it emits the Simulation's signals); NO nodes, NO rendering.
## Every outcome is a signal or plain-dictionary state so a network layer can mirror it.

const T := Registry.TILE_SIZE

var sim: Simulation
var creatures: Dictionary = {}  # id -> CreatureState
var projectiles: Dictionary = {}  # id -> Dictionary
var ai: CreatureAI
var abilities: Abilities
var forms: Shapeshift
## Tests: force the capture roll (0 = always succeeds, 0.99 = (almost) always fails).
var capture_roll_override := -1.0
var _next_creature_id := 1
var _next_proj_id := 1
var _next_uid := 1
var _elapsed := 0.0
var _spawn_t := 0.0
var _ensure_t := {}
var _sunrise_t := 0.0
var _pc: Dictionary
var _cc: Dictionary


func _init(p_sim: Simulation) -> void:
	sim = p_sim
	_pc = Registry.player
	_cc = Registry.combat
	ai = CreatureAI.new(self)
	abilities = Abilities.new(self)
	forms = Shapeshift.new(self)


# ------------------------------------------------------------ player setup

func init_player(p: PlayerState) -> void:
	p.hp_max = int(_pc.get("hp", 100))
	p.hp = p.hp_max
	p.mp_max = int(_pc.get("mp", 40))
	p.mp = float(p.mp_max)
	forms.init_player(p)


## Puts the starting wild monsters near a (new) player so the first capture is quick.
func ensure_start_creatures(p: PlayerState) -> void:
	var sc: Dictionary = _cc["spawning"]
	for kind in Registry.creatures:
		var def: Dictionary = Registry.creatures[kind]
		var sp: Dictionary = def.get("spawn", {})
		var n := int(sp.get("start_near", 0))
		if n <= 0 or (sp.get("ensure_until_owned", false) and _party_has(p, kind)):
			continue
		var made := 0
		for attempt in 12:
			if made >= n:
				break
			var side := 1 if attempt % 2 == 0 else -1
			var tx := int(p.center().x / T) + side * sim.rng.randi_range(int(sc["start_min_dist"]), int(sc["start_max_dist"]))
			var pos = _surface_spot(def, tx)
			if pos != null:
				spawn_creature(kind, pos)
				made += 1


func update_player(p: PlayerState, dt: float) -> void:
	p.iframes = maxf(0.0, p.iframes - dt)
	p.knock_time = maxf(0.0, p.knock_time - dt)
	p.attack_cd = maxf(0.0, p.attack_cd - dt)
	p.use_cd = maxf(0.0, p.use_cd - dt)
	if p.dead:
		p.respawn_timer -= dt
		if p.respawn_timer <= 0.0:
			respawn_player(p)
		return
	forms.update_player(p, dt)
	if p.dead:
		return
	p.hp_regen_delay = maxf(0.0, p.hp_regen_delay - dt)
	p.mp_regen_delay = maxf(0.0, p.mp_regen_delay - dt)
	if p.hp_regen_delay <= 0.0 and p.hp < p.hp_max:
		p.hp_acc += sim.player_stat(p, "hp_regen") * dt
		if p.hp_acc >= 1.0:
			var n := int(p.hp_acc)
			p.hp_acc -= n
			p.hp = mini(p.hp_max, p.hp + n)
	if p.mp_regen_delay <= 0.0 and p.mp < p.mp_max:
		p.mp = minf(float(p.mp_max), p.mp + sim.player_stat(p, "mp_regen") * dt)
	if p.swing_time > 0.0 and p.swing_kind == "melee":
		_melee_scan(p)


# ----------------------------------------------------------- player actions

func shoulder(p: PlayerState) -> Vector2:
	return p.center() + Vector2(0, -8)


func _aim_dir(p: PlayerState, aim: Vector2) -> Vector2:
	var d := aim - shoulder(p)
	if d.length() < 2.0:
		return Vector2(p.facing, 0)
	return d.normalized()


func try_melee(p: PlayerState, w: Dictionary, aim: Vector2) -> bool:
	if p.attack_cd > 0.0 or p.swing_time > 0.0:
		return false
	var speed := maxf(sim.player_stat(p, "melee_speed"), 0.1)
	p.attack_cd = float(w.get("cooldown", 0.4)) / speed
	p.swing_total = float(w.get("duration", 0.25)) / speed
	p.swing_time = p.swing_total
	p.swing_kind = "melee"
	p.swing_weapon = w
	p.swing_dir = _aim_dir(p, aim)
	p.swing_hits = []
	if absf(p.swing_dir.x) > 0.2:
		p.facing = 1 if p.swing_dir.x > 0 else -1
	sim.melee_swing.emit(p.id)
	return true


func _melee_scan(p: PlayerState) -> void:
	var w: Dictionary = p.swing_weapon
	var progress := 1.0 - p.swing_time / maxf(p.swing_total, 0.001)
	if progress < float(w.get("hit_start", 0.3)):
		return
	var origin := shoulder(p)
	var reach := float(w.get("reach", 36))
	var shape: String = w.get("shape", "arc")
	var half_arc := deg_to_rad(float(w.get("arc_deg", 100)) * 0.5)
	for id in creatures.keys():
		var c: CreatureState = creatures.get(id)
		if c == null or c.owner_pid != 0 or c.mode == "capturing" or p.swing_hits.has(id):
			continue
		if not melee_shape_hits(shape, origin, p.swing_dir, reach, half_arc, float(w.get("width", 12)), c.rect()):
			continue
		p.swing_hits.append(id)
		var kb := float(w.get("knockback", 150))
		var side := 1.0 if c.center().x >= p.center().x else -1.0
		var el := String(w.get("element", ""))
		var dmg := float(w["damage"]) * sim.player_stat(p, "melee_damage")
		if el != "" and Registry.player.has(el + "_damage"):
			dmg *= sim.player_stat(p, el + "_damage")
		hurt_creature(c, dmg, el, p.id, Vector2(side * kb, -kb * 0.35))


## Weapon hitbox shapes (data: weapon.shape). "arc" = a fan in front of the player
## (reach, arc_deg); "thrust" = a narrow lane straight ahead (reach, width).
static func melee_shape_hits(shape: String, origin: Vector2, dir: Vector2, reach: float, half_arc: float, width: float, rect: Rect2) -> bool:
	if shape == "thrust":
		var d := rect.get_center() - origin
		var along := d.dot(dir)
		var perp_dir := Vector2(-dir.y, dir.x)
		var perp := absf(d.dot(perp_dir))
		var ext_along := rect.size.x * 0.5 * absf(dir.x) + rect.size.y * 0.5 * absf(dir.y)
		var ext_perp := rect.size.x * 0.5 * absf(perp_dir.x) + rect.size.y * 0.5 * absf(perp_dir.y)
		return along >= -ext_along and along <= reach + ext_along and perp <= width * 0.5 + ext_perp
	var cp := _closest_point(rect, origin)
	var v := cp - origin
	if v.length() > reach:
		return false
	return v.length() <= 4.0 or absf(dir.angle_to(v)) <= half_arc


static func _closest_point(r: Rect2, pt: Vector2) -> Vector2:
	return Vector2(clampf(pt.x, r.position.x, r.end.x), clampf(pt.y, r.position.y, r.end.y))


func try_cast(p: PlayerState, s: Dictionary, aim: Vector2) -> bool:
	if p.attack_cd > 0.0:
		return false
	var cost := float(s.get("mana", 5)) * sim.player_stat(p, "mana_cost")
	if p.mp < cost:
		if p.use_cd <= 0.0:
			p.use_cd = 0.8
			sim.notice.emit(p.id, "Not enough mana", "warn")
		return false
	p.mp -= cost
	p.mp_regen_delay = float(_pc.get("mp_regen_delay", 0.9))
	p.attack_cd = float(s.get("cooldown", 0.4))
	var dir := _aim_dir(p, aim)
	p.swing_total = 0.22
	p.swing_time = 0.22
	p.swing_kind = "cast"
	p.swing_dir = dir
	if absf(dir.x) > 0.2:
		p.facing = 1 if dir.x > 0 else -1
	_spawn_projectile({
		"kind": "bolt", "team": "players", "owner_pid": p.id, "owner_cid": 0,
		"pos": shoulder(p) + dir * 16.0, "vel": dir * float(s.get("speed", 320)),
		"damage": float(s["damage"]) * sim.player_stat(p, "magic_damage") * _element_stat(p, String(s.get("element", ""))),
		"element": String(s.get("element", "")),
		"ttl": float(s.get("ttl", 1.0)), "radius": float(s.get("radius", 5)),
		"gravity": 0.0, "kb": float(s.get("knockback", 80)), "pierce": false,
	})
	return true


## Per-element damage stat (fire_damage, spore_damage...) from skills; 1.0 for no element.
func _element_stat(p: PlayerState, element: String) -> float:
	if element == "" or not _pc.has(element + "_damage"):
		return 1.0
	return sim.player_stat(p, element + "_damage")


func try_throw_charm(p: PlayerState, item: Dictionary, aim: Vector2) -> bool:
	if p.attack_cd > 0.0:
		return false
	var cp: Dictionary = item["capture"]
	if not p.inventory.remove_from_slot(p.selected_slot, 1):
		return false
	sim.inventory_changed.emit(p.id)
	p.attack_cd = float(cp.get("cooldown", 0.5))
	var origin := shoulder(p) + Vector2(p.facing * 6, 0)
	# Ballistic arc that lands on the cursor (clamped to throw range).
	var g := 420.0
	var target := aim
	var maxr := float(cp.get("range", 14)) * T
	var delta := target - origin
	if delta.length() > maxr:
		target = origin + delta.normalized() * maxr
		delta = target - origin
	var tt := clampf(delta.length() / float(cp.get("speed", 330)), 0.18, 1.2)
	var vel := delta / tt - Vector2(0, g) * 0.5 * tt
	p.swing_total = 0.2
	p.swing_time = 0.2
	p.swing_kind = "throw"
	p.swing_dir = delta.normalized() if delta.length() > 1.0 else Vector2(p.facing, 0)
	if absf(p.swing_dir.x) > 0.2:
		p.facing = 1 if p.swing_dir.x > 0 else -1
	_spawn_projectile({
		"kind": "charm", "team": "players", "owner_pid": p.id, "owner_cid": 0, "item": item["id"],
		"pos": origin, "vel": vel, "damage": 0.0, "element": "", "ttl": 2.5, "radius": 6.0,
		"gravity": g, "kb": 0.0, "pierce": false, "power": float(cp.get("power", 1.0)) * sim.player_stat(p, "capture_power"),
	})
	return true


func try_heal(p: PlayerState, item: Dictionary) -> bool:
	if p.use_cd > 0.0:
		return false
	var h: Dictionary = item["heal"]
	var amount := int(h.get("amount", 20))
	p.use_cd = float(h.get("cooldown", 0.6))
	if h.get("target", "self") == "self":
		if p.hp >= p.hp_max:
			sim.notice.emit(p.id, "You are already at full health", "warn")
			return false
		var got := mini(amount, p.hp_max - p.hp)
		p.hp += got
		p.hp_acc = 0.0
		p.inventory.remove_from_slot(p.selected_slot, 1)
		sim.inventory_changed.emit(p.id)
		sim.healed.emit(p.id, "player", got, p.center())
		return true
	var rec := party_record(p, p.active_uid)
	if rec.is_empty():
		sim.notice.emit(p.id, "No monster selected to heal", "warn")
		return false
	var nm: String = Registry.creature_def_v(rec["kind"], rec.get("variant", "")).get("name", rec["kind"])
	if int(rec["hp"]) >= int(rec["hp_max"]):
		sim.notice.emit(p.id, "%s is already healthy" % nm, "warn")
		return false
	var revived := int(rec["hp"]) <= 0
	var got2 := mini(amount, int(rec["hp_max"]) - int(rec["hp"]))
	rec["hp"] = int(rec["hp"]) + got2
	var c: CreatureState = creatures.get(p.summoned_id)
	var where := p.center()
	if c != null and c.party_uid == int(rec["uid"]):
		c.hp = int(rec["hp"])
		where = c.center()
	p.inventory.remove_from_slot(p.selected_slot, 1)
	sim.inventory_changed.emit(p.id)
	sim.healed.emit(p.id, "monster", got2, where)
	sim.party_changed.emit(p.id)
	sim.notice.emit(p.id, "%s %s (+%d)" % [nm, "is back on its feet" if revived else "healed", got2], "good")
	return true


# ------------------------------------------------------------------- party

func party_record(p: PlayerState, uid: int) -> Dictionary:
	for r in p.party:
		if int(r["uid"]) == uid:
			return r
	return {}


func _party_has(p: PlayerState, kind: String) -> bool:
	for r in p.party:
		if r["kind"] == kind:
			return true
	return false


## Adds a monster to the player's party (+ its hotbar/inventory token). Returns the uid.
func add_to_party(p: PlayerState, kind: String, hp: int, hp_max: int, variant: String = "") -> int:
	var uid := _next_uid
	_next_uid += 1
	p.party.append({"uid": uid, "kind": kind, "hp": hp, "hp_max": hp_max, "variant": variant})
	p.active_uid = uid
	p.inventory.add_stack({"id": "monster_token", "n": 1, "mon": uid})
	sim.inventory_changed.emit(p.id)
	sim.party_changed.emit(p.id)
	return uid


func restore_party(p: PlayerState, arr: Array, active: int) -> void:
	p.party = []
	for r in arr:
		if Registry.creatures.has(r.get("kind", "")):
			var v := String(r.get("variant", ""))
			if v != "" and Registry.variant_def(r["kind"], v).is_empty():
				v = ""
			p.party.append({"uid": int(r["uid"]), "kind": r["kind"], "hp": int(r["hp"]), "hp_max": int(r["hp_max"]), "variant": v})
			_next_uid = maxi(_next_uid, int(r["uid"]) + 1)
	p.active_uid = active if not party_record(p, active).is_empty() else (int(p.party[0]["uid"]) if p.party.size() > 0 else 0)
	sim.party_changed.emit(p.id)


func select_monster(p: PlayerState, uid: int) -> void:
	if not party_record(p, uid).is_empty() and p.active_uid != uid:
		p.active_uid = uid
		sim.party_changed.emit(p.id)


func cycle_monster(p: PlayerState) -> bool:
	if p.party.size() < 2:
		return false
	var idx := 0
	for i in p.party.size():
		if int(p.party[i]["uid"]) == p.active_uid:
			idx = i
	p.active_uid = int(p.party[(idx + 1) % p.party.size()]["uid"])
	sim.party_changed.emit(p.id)
	return true


## Summon the monster `uid` next to its owner, or recall it if it is already out.
func toggle_summon(p: PlayerState, uid: int) -> bool:
	if p.dead:
		return false
	if uid == 0:
		uid = int(p.party[0]["uid"]) if p.party.size() > 0 else 0
	var rec := party_record(p, uid)
	if rec.is_empty():
		sim.notice.emit(p.id, "You have no monster yet. Weaken one, then throw a Seed Charm", "warn")
		return false
	p.active_uid = uid
	var out: CreatureState = creatures.get(p.summoned_id)
	if out != null and out.party_uid == uid:
		recall(p)
		return true
	var nm: String = Registry.creature_def_v(rec["kind"], rec.get("variant", "")).get("name", rec["kind"])
	if int(rec["hp"]) <= 0:
		sim.notice.emit(p.id, "%s has fainted. Heal it with a Sap Salve" % nm, "warn")
		return false
	if out != null:
		recall(p)
	var def := Registry.creature_def_v(rec["kind"], rec.get("variant", ""))
	var sz: Array = def["size"]
	var pos := _free_spot_near(Vector2(p.center().x - p.facing * 26.0 - sz[0] * 0.5, p.pos.y + p.size.y - sz[1] - 1.0), Vector2(sz[0], sz[1]))
	var c := spawn_creature(rec["kind"], pos, p.id, int(rec["hp"]), String(rec.get("variant", "")))
	c.hp_max = int(rec["hp_max"])
	c.party_uid = uid
	p.summoned_id = c.id
	say(c, "summon")
	sim.party_changed.emit(p.id)
	return true


func recall(p: PlayerState) -> void:
	var c: CreatureState = creatures.get(p.summoned_id)
	if c != null:
		var rec := party_record(p, c.party_uid)
		if not rec.is_empty():
			rec["hp"] = c.hp
		remove_creature(c.id, "recalled")
	p.summoned_id = 0
	sim.party_changed.emit(p.id)


func _free_spot_near(pos: Vector2, size: Vector2) -> Vector2:
	for off in [Vector2.ZERO, Vector2(0, -20), Vector2(20, -20), Vector2(-20, -20), Vector2(0, -40), Vector2(30, 0), Vector2(-30, 0)]:
		if not TilePhysics.hits_solid(sim.world, pos + off, size):
			return pos + off
	return pos + Vector2(0, -44)


# ------------------------------------------------------------ player damage

func hurt_player(p: PlayerState, dmg: int, from: Vector2, kb: float, src_cid: int = 0) -> bool:
	if p.dead or p.iframes > 0.0 or dmg <= 0 or (p.admin and p.admin_god):
		return false
	# Armor: damage is scaled by scale / (scale + defense), never below 1.
	var dfn := sim.player_stat(p, "defense")
	if dfn > 0.0:
		dmg = maxi(1, roundi(float(dmg) * Content.defense_scale / (Content.defense_scale + dfn)))
	var blocked: float = abilities.shield_block(p)
	if blocked > 0.0:
		dmg = maxi(1, ceili(float(dmg) * (1.0 - blocked)))
		kb *= (1.0 - blocked) * 0.4
		sim.ability_event.emit({"t": "shield_block", "pid": p.id, "pos": p.center(), "amount": dmg})
	if p.form_cid != 0:
		return forms.hurt(p, dmg, from, kb, src_cid)
	p.hp = maxi(0, p.hp - dmg)
	p.hp_acc = 0.0
	p.iframes = float(_pc.get("iframes", 0.9))
	p.hp_regen_delay = float(_pc.get("hp_regen_delay", 6.0))
	var side := signf(p.center().x - from.x)
	if side == 0.0:
		side = -float(p.facing)
	p.vel = Vector2(side * kb, -float(_pc.get("hurt_knock_up", 150)))
	p.knock_time = float(_pc.get("knock_time", 0.22))
	p.on_ground = false
	p.jumping = false
	p.jump_hold = 0.0
	sim.damage_dealt.emit({"target": "player", "id": p.id, "amount": dmg, "pos": p.center(), "element": "", "src_pid": 0, "src_cid": src_cid, "killed": p.hp <= 0})
	if p.hp <= 0:
		_kill_player(p)
	return true


func _kill_player(p: PlayerState) -> void:
	p.dead = true
	p.respawn_timer = float(_pc.get("respawn_time", 3.0))
	p.stats["deaths"] += 1
	p.vel = Vector2.ZERO
	p.mine_progress = 0.0
	p.mine_target = Vector2i(-1, -1)
	p.swing_time = 0.0
	forms.revert(p.id, "dead")
	abilities.dismount(p.id, "dead")
	abilities.clear_climb(p)
	if p.summoned_id != 0:
		recall(p)
	sim.player_died.emit(p.id)
	sim.notice.emit(p.id, "You were defeated", "bad")


func respawn_player(p: PlayerState) -> void:
	p.dead = false
	p.pos = p.spawn_pos
	p.vel = Vector2.ZERO
	p.hp = p.hp_max
	p.mp = float(p.mp_max)
	p.iframes = float(_pc.get("respawn_iframes", 2.0))
	p.knock_time = 0.0
	sim.player_respawned.emit(p.id)


# --------------------------------------------------------------- creatures

## `variant`: "?" = wild creatures roll for a rare variant, owned ones are normal;
## "" = normal form; otherwise that variant id.
func spawn_creature(kind: String, pos: Vector2, owner: int = 0, hp: int = -1, variant: String = "?") -> CreatureState:
	assert(not Registry.creature_def(kind).is_empty(), "unknown creature " + kind)
	if variant == "?":
		variant = roll_variant(kind) if owner == 0 else ""
	var def := Registry.creature_def_v(kind, variant)
	var c := CreatureState.new()
	c.variant = variant
	c.id = _next_creature_id
	_next_creature_id += 1
	c.kind = kind
	c.pos = pos
	c.size = Vector2(def["size"][0], def["size"][1])
	c.hp_max = int(def["hp"])
	c.hp = c.hp_max if hp < 0 else hp
	c.owner_pid = owner
	c.facing = 1 if sim.rng.randf() < 0.5 else -1
	c.wander_dir = c.facing
	c.phase = sim.rng.randf() * TAU
	c.hop_t = sim.rng.randf_range(0.3, 1.2)
	c.mode_t = sim.rng.randf_range(0.5, 2.0)
	c.spawned_at = sim.tick_count
	c.quirk_next = sim.rng.randf_range(2.0, 7.0)
	creatures[c.id] = c
	sim.creature_spawned.emit(c.id)
	return c


func roll_variant(kind: String) -> String:
	for v in Registry.creature_def(kind).get("variants", []):
		if sim.rng.randf() < float(v.get("chance", 0.05)):
			return String(v["id"])
	return ""


## Short spoken reaction / pose ("hurt", "summon", "ability", "capture_fail").
func say(c: CreatureState, key: String) -> void:
	var text := String(c.def().get("reactions", {}).get(key, ""))
	if text == "" or (c.quirk.begins_with("react_") and c.quirk_t > 0.3):
		return
	c.quirk = "react_" + key
	c.quirk_dur = 0.7
	c.quirk_t = 0.7
	c.quirk_freeze = false
	sim.creature_quirk.emit(c.id, c.quirk, text)


func remove_creature(id: int, reason: String) -> void:
	var c: CreatureState = creatures.get(id)
	if c == null:
		return
	if c.rider_pid != 0:
		abilities.dismount(c.rider_pid, "gone")
	if c.possessed:
		forms.revert(c.owner_pid, "ko" if reason == "died" else "gone", false)
	creatures.erase(id)
	if c.owner_pid != 0:
		var p: PlayerState = sim.players.get(c.owner_pid)
		if p != null and p.summoned_id == id:
			p.summoned_id = 0
			abilities.clear_climb(p)
	sim.creature_removed.emit(id, reason)


func hurt_creature(c: CreatureState, base: float, element: String, src_pid: int, kb: Vector2) -> int:
	if c.mode == "capturing" or c.hp <= 0 or c.abil.has("hidden"):
		return 0  # hidden = a boss deep underground (step 4d burrow)
	if c.owner_pid != 0 and c.iframes > 0.0:
		return 0
	var def := c.def()
	var mult := Combat.element_mult(def, element)
	var dmg := Combat.damage(base, float(def.get("defense", 0)), mult)
	if dmg <= 0:
		sim.damage_dealt.emit({"target": "creature", "id": c.id, "amount": 0, "pos": c.center(), "element": element, "src_pid": src_pid, "killed": false, "mult": mult})
		return 0
	c.vel = kb * (1.0 - float(def.get("kb_resist", 0.0)))
	if kb.length() > 1.0:
		c.stun = 0.2
	if c.owner_pid != 0:
		c.iframes = 0.5
	if c.owner_pid == 0 and src_pid != 0:
		c.aggro_pid = src_pid
		c.aggro_t = 10.0
	var burn: Dictionary = _cc["elements"].get(element, {}).get("burn", {})
	if not burn.is_empty() and mult > 0.0:
		c.burn_time = float(burn["time"])
		c.burn_dps = float(burn["dps"])
		c.burn_src = src_pid
	_apply_creature_damage(c, dmg, element, src_pid, mult)
	if c.hp > 0:
		say(c, "hurt")
	return dmg


func _apply_creature_damage(c: CreatureState, dmg: int, element: String, src_pid: int, mult: float) -> void:
	c.hp = maxi(0, c.hp - dmg)
	c.flash = 0.15
	if c.owner_pid != 0:
		var o: PlayerState = sim.players.get(c.owner_pid)
		if o != null:
			var rec := party_record(o, c.party_uid)
			if not rec.is_empty():
				rec["hp"] = c.hp
	sim.damage_dealt.emit({"target": "creature", "id": c.id, "amount": dmg, "pos": c.center(), "element": element, "src_pid": src_pid, "killed": c.hp <= 0, "mult": mult, "ally": c.owner_pid != 0})
	if c.hp <= 0:
		_kill_creature(c, src_pid)


func burn_tick(c: CreatureState, dt: float) -> void:
	if c.burn_time <= 0.0:
		return
	c.burn_time -= dt
	c.burn_acc += c.burn_dps * dt
	if c.burn_acc >= 1.0:
		var n := int(c.burn_acc)
		c.burn_acc -= n
		_apply_creature_damage(c, n, "fire", c.burn_src, 1.0)


func _kill_creature(c: CreatureState, src_pid: int) -> void:
	var def := c.def()
	sim.creature_died.emit(c.id, c.kind, c.center())
	if c.owner_pid == 0:
		for d in def.get("drops", []):
			if sim.rng.randf() <= float(d.get("chance", 1.0)):
				var n := sim.rng.randi_range(int(d.get("min", 1)), int(d.get("max", 1)))
				sim._spawn_drop(d["item"], n, c.center(), Vector2(sim.rng.randf_range(-60, 60), -120), 0.3)
		var sp: PlayerState = sim.players.get(src_pid)
		if sp != null:
			sp.stats["kills"] += 1
	else:
		var o: PlayerState = sim.players.get(c.owner_pid)
		if o != null:
			var rec := party_record(o, c.party_uid)
			if not rec.is_empty():
				rec["hp"] = 0
			sim.notice.emit(o.id, "%s fainted! Heal it with a Sap Salve" % def["name"], "bad")
	var owner := c.owner_pid
	remove_creature(c.id, "died")
	if owner != 0:
		sim.party_changed.emit(owner)


# ------------------------------------------------------------------ capture

func _resolve_charm_hit(pr: Dictionary, c: CreatureState) -> void:
	var p: PlayerState = sim.players.get(pr["owner_pid"])
	var def := c.def()
	var cap: Dictionary = def.get("capture", {})
	var reason := ""
	if p == null or p.dead:
		reason = "gone"
	elif cap.is_empty():
		reason = "cannot_capture"
	elif not Combat.capture_allowed(c.hp, c.hp_max, cap):
		reason = "too_healthy"
	elif p.party.size() >= int(_cc["party"]["max_size"]):
		reason = "party_full"
	if reason != "":
		_refund_charm(pr["pos"], String(pr.get("item", "seed_charm")))
		sim.capture_rejected.emit(pr["owner_pid"], reason, c.center())
		var msgs := {
			"cannot_capture": "%s cannot be captured" % def["name"],
			"too_healthy": "%s is too healthy. Weaken it below %d%% first" % [def["name"], int(float(cap.get("threshold", 0.4)) * 100.0)],
			"party_full": "Your party is full",
		}
		if msgs.has(reason):
			sim.notice.emit(pr["owner_pid"], msgs[reason], "warn")
		return
	var chance := Combat.capture_chance(c.hp, c.hp_max, cap, float(pr.get("power", 1.0)))
	var roll := capture_roll_override if capture_roll_override >= 0.0 else sim.rng.randf()
	var success := roll < chance
	var shakes := 3 if success else sim.rng.randi_range(1, 3)
	c.mode = "capturing"
	c.vel = Vector2.ZERO
	c.target_kind = ""
	c.cap = {"pid": p.id, "success": success, "shakes": shakes, "shake_i": 0, "t": 0.0, "shake_time": float(cap.get("shake_time", 0.7)), "chance": chance}
	sim.capture_started.emit(c.id, p.id, chance)
	sim.notice.emit(p.id, "Seed Charm! Capture chance %d%%" % roundi(chance * 100.0), "info")


func _refund_charm(pos: Vector2, item: String) -> void:
	sim._spawn_drop(item, 1, pos, Vector2(sim.rng.randf_range(-40, 40), -130), 0.5)


func update_capture(c: CreatureState, dt: float) -> void:
	var cp: Dictionary = c.cap
	cp["t"] += dt
	var st: float = cp["shake_time"]
	while cp["shake_i"] < cp["shakes"] and cp["t"] >= st * (cp["shake_i"] + 1):
		cp["shake_i"] += 1
		sim.capture_shake.emit(c.id, cp["shake_i"])
	if cp["shake_i"] >= cp["shakes"] and cp["t"] >= st * cp["shakes"] + 0.25:
		_finish_capture(c)


func _finish_capture(c: CreatureState) -> void:
	var cp: Dictionary = c.cap
	var p: PlayerState = sim.players.get(cp["pid"])
	var def := c.def()
	if cp["success"] and p != null:
		var uid := add_to_party(p, c.kind, c.hp, c.hp_max, c.variant)
		p.stats["captures"] += 1
		sim.capture_resolved.emit(c.id, p.id, true, uid)
		sim.notice.emit(p.id, "Captured %s!%s" % [def["name"], " (rare variant!)" if c.variant != "" else ""], "good")
		remove_creature(c.id, "captured")
	else:
		c.mode = "idle"
		c.cap = {}
		c.stun = 0.4
		c.vel = Vector2(float(-c.facing) * 80.0, -110.0)
		if p != null:
			c.aggro_pid = p.id
			c.aggro_t = 8.0
			sim.notice.emit(p.id, "%s broke free!" % def["name"], "bad")
		say(c, "capture_fail")
		sim.capture_resolved.emit(c.id, int(cp.get("pid", 0)), false, 0)


# -------------------------------------------------------------- projectiles

func _spawn_projectile(d: Dictionary) -> void:
	d["id"] = _next_proj_id
	_next_proj_id += 1
	d["hits"] = []
	d["age"] = 0.0
	projectiles[d["id"]] = d
	sim.projectile_spawned.emit(d["id"])


func spawn_flame(c: CreatureState, dir: Vector2, atk: Dictionary) -> void:
	_spawn_projectile({
		"kind": "flame", "team": c.team(), "owner_pid": c.owner_pid, "owner_cid": c.id,
		"pos": c.center() + Vector2(c.facing * c.size.x * 0.45, -2), "vel": dir * float(atk.get("speed", 220)),
		"damage": float(atk["damage"]), "element": String(atk.get("element", "")),
		"ttl": float(atk.get("ttl", 0.35)), "radius": float(atk.get("radius", 6)),
		"gravity": 0.0, "kb": float(atk.get("knockback", 80)), "pierce": true,
	})


func _end_projectile(pr: Dictionary, reason: String) -> void:
	if pr["kind"] == "charm" and reason != "hit":
		_refund_charm(pr["pos"], String(pr.get("item", "seed_charm")))
	projectiles.erase(pr["id"])
	sim.projectile_removed.emit(pr["id"], reason, pr["pos"])


func _update_projectiles(dt: float) -> void:
	for id in projectiles.keys():
		var pr: Dictionary = projectiles.get(id)
		if pr == null:
			continue
		pr["ttl"] -= dt
		pr["age"] += dt
		var steps := maxi(1, ceili(pr["vel"].length() * dt / 6.0))
		var sdt := dt / steps
		var ended := false
		for s in steps:
			pr["vel"].y += pr["gravity"] * sdt
			pr["pos"] += pr["vel"] * sdt
			var pos: Vector2 = pr["pos"]
			if sim.world.is_solid(floori(pos.x / T), floori(pos.y / T)):
				_end_projectile(pr, "wall")
				ended = true
				break
			if _projectile_hit_check(pr):
				ended = true
				break
		if ended:
			continue
		if pr["ttl"] <= 0.0:
			_end_projectile(pr, "expired")


func _projectile_hit_check(pr: Dictionary) -> bool:
	var pos: Vector2 = pr["pos"]
	var rad: float = pr["radius"]
	var kb_dir := Vector2(signf(pr["vel"].x) if pr["vel"].x != 0.0 else 1.0, 0.0)
	if pr["team"] == "players":
		for id in creatures.keys():
			var c: CreatureState = creatures.get(id)
			if c == null or c.owner_pid != 0 or c.mode == "capturing" or pr["hits"].has(id):
				continue
			if not c.rect().grow(rad).has_point(pos):
				continue
			if pr["kind"] == "charm":
				_resolve_charm_hit(pr, c)
				_end_projectile(pr, "hit")
				return true
			pr["hits"].append(id)
			hurt_creature(c, pr["damage"], pr["element"], pr["owner_pid"], Vector2(kb_dir.x * pr["kb"], -pr["kb"] * 0.3))
			if not pr["pierce"]:
				_end_projectile(pr, "hit")
				return true
	else:
		for pid in sim.players:
			var p: PlayerState = sim.players[pid]
			if p.dead or pr["hits"].has(-pid) or not p.rect().grow(rad).has_point(pos):
				continue
			pr["hits"].append(-pid)
			hurt_player(p, int(pr["damage"]), pos - kb_dir * 8.0, pr["kb"], pr["owner_cid"])
			if not pr["pierce"]:
				_end_projectile(pr, "hit")
				return true
		for id in creatures.keys():
			var c: CreatureState = creatures.get(id)
			if c == null or c.owner_pid == 0 or c.possessed or pr["hits"].has(id) or not c.rect().grow(rad).has_point(pos):
				continue
			pr["hits"].append(id)
			hurt_creature(c, pr["damage"], pr["element"], 0, Vector2(kb_dir.x * pr["kb"], -pr["kb"] * 0.3))
			if not pr["pierce"] and projectiles.has(pr["id"]):
				_end_projectile(pr, "hit")
				return true
	return false


# -------------------------------------------------------------------- tick

func tick(dt: float) -> void:
	_elapsed += dt
	for id in creatures.keys():
		var c: CreatureState = creatures.get(id)
		if c != null:
			ai.update(c, dt)
	_update_projectiles(dt)
	_update_spawns(dt)


# ---------------------------------------------------------------- spawning

func wild_count() -> int:
	var n := 0
	for id in creatures:
		if creatures[id].owner_pid == 0:
			n += 1
	return n


func _count_near(p: PlayerState, kind: String, radius_tiles: float) -> int:
	var n := 0
	for id in creatures:
		var c: CreatureState = creatures[id]
		if c.owner_pid == 0 and (kind == "" or c.kind == kind) and c.center().distance_to(p.center()) <= radius_tiles * T:
			n += 1
	return n


func _surface_spot(def: Dictionary, tx: int):
	if tx < 2 or tx >= sim.world.width - 2:
		return null
	var sy := sim.world.generator.surface_height(tx)
	var sz := Vector2(def["size"][0], def["size"][1])
	var pos := Vector2(tx * T + (T - sz.x) * 0.5, sy * T - sz.y - 1.0)
	if TilePhysics.hits_solid(sim.world, pos, sz):
		return null
	return pos


func _cave_spot(def: Dictionary, p: PlayerState):
	var sz := Vector2(def["size"][0], def["size"][1])
	var sc: Dictionary = _cc["spawning"]
	for i in 24:
		var tx := int(p.center().x / T) + sim.rng.randi_range(-int(sc["max_dist"]), int(sc["max_dist"]))
		var ty := int(p.center().y / T) + sim.rng.randi_range(-12, 22)
		if not sim.world.in_bounds(tx, ty) or ty < sim.world.sky_top(tx) + 3:
			continue
		if absf(tx * T - p.center().x) < float(sc["min_dist"]) * 0.5 * T and absf(ty * T - p.center().y) < 8 * T:
			continue
		var pos := Vector2(tx * T + (T - sz.x) * 0.5, (ty + 1) * T - sz.y - 1.0)
		if not TilePhysics.hits_solid(sim.world, pos, sz) and sim.world.is_solid(tx, ty + 1) and pos.distance_to(p.pos) > float(sc["min_dist"]) * 0.5 * T:
			return pos
	return null


## "surface", "cave" or "mushroom" (Glow Mushroom Cavern: the world generator reports it
## through `biome_at`; step 4 adds the real cavern, until then nothing returns it).
func zone_of(p: PlayerState) -> String:
	var tx := clampi(int(p.center().x / T), 0, sim.world.width - 1)
	var depth := int(p.center().y / T) - sim.world.generator.surface_height(tx)
	if depth <= int(_cc["spawning"]["underground_depth"]):
		var sb: String = sim.world.generator.surface_biome(tx)
		return sb if sb == "marsh" or sb == "autumn" else "surface"
	var b: String = sim.world.generator.biome_at(tx, int(p.center().y / T))
	if b == "mushroom" or b == "clockwork":
		return b
	return "cave"


## Zones that behave like the open surface (day/night, spawn on the ground).
static func is_surface_zone(zone: String) -> bool:
	return zone == "surface" or zone == "marsh" or zone == "autumn"


static func habitat_weight(sp: Dictionary, zone: String) -> float:
	var habs: Array = sp.get("habitats", [sp.get("habitat", "")])
	var key := zone
	if not habs.has(zone):
		if (zone == "mushroom" or zone == "clockwork") and habs.has("cave"):
			key = "cave"
		elif (zone == "marsh" or zone == "autumn") and habs.has("surface"):
			key = "surface"  # ordinary forest monsters still wander in, but less often
			return float(sp.get("weight", 1.0)) * float(sp.get("weights", {}).get(key, 1.0)) * 0.4
		else:
			return 0.0
	return float(sp.get("weight", 1.0)) * float(sp.get("weights", {}).get(key, 1.0))


func _update_spawns(dt: float) -> void:
	var sc: Dictionary = _cc["spawning"]
	# Wild creatures far from every player disappear; night things burn off at dawn.
	_sunrise_t += dt
	if _sunrise_t >= 1.0:
		_sunrise_t = 0.0
		for id in creatures.keys():
			var c: CreatureState = creatures.get(id)
			if c == null or c.owner_pid != 0 or c.mode == "capturing":
				continue
			var far := true
			for pid in sim.players:
				if c.center().distance_to(sim.players[pid].center()) < float(sc["despawn_dist"]) * T:
					far = false
			var sp: Dictionary = Registry.creature_def(c.kind).get("spawn", {})
			var burns: bool = not sp.get("day", true) and sim.daylight() > 0.8 and sim.rng.randf() < 0.3
			if far or burns:
				remove_creature(id, "despawned")
	if _elapsed < float(sc["grace_seconds"]):
		return
	_spawn_t += dt
	var day := sim.daylight() > 0.5
	for pid in sim.players:
		var p: PlayerState = sim.players[pid]
		if p.dead:
			continue
		# Make sure a player with no monster of a "starter" kind can always find one.
		_ensure_t[pid] = float(_ensure_t.get(pid, 0.0)) + dt
		if _ensure_t[pid] >= float(sc["ensure_interval"]):
			_ensure_t[pid] = 0.0
			_ensure_starters(p)
	if _spawn_t < float(sc["interval"]):
		return
	_spawn_t = 0.0
	if wild_count() >= int(sc["max_wild"]):
		return
	for pid in sim.players:
		var p: PlayerState = sim.players[pid]
		if p.dead or _count_near(p, "", float(sc["near_radius"])) >= int(sc["max_hostile_near"]):
			continue
		var zone := zone_of(p)
		var kind := _pick_spawn_kind(p, zone, day)
		if kind == "":
			continue
		var def := Registry.creature_def(kind)
		var pos = null
		if is_surface_zone(zone):
			var side := 1 if sim.rng.randf() < 0.5 else -1
			var tx := int(p.center().x / T) + side * sim.rng.randi_range(int(sc["min_dist"]), int(sc["max_dist"]))
			pos = _surface_spot(def, tx)
		else:
			pos = _cave_spot(def, p)
		if pos != null:
			spawn_creature(kind, pos)


func _pick_spawn_kind(p: PlayerState, zone: String, day: bool) -> String:
	var opts: Array = []
	var total := 0.0
	for kind in Registry.creatures:
		var sp: Dictionary = Registry.creatures[kind].get("spawn", {})
		if sp.is_empty():
			continue
		var w := habitat_weight(sp, zone)
		if w <= 0.0:
			continue
		if is_surface_zone(zone) and not sp.get("day" if day else "night", true):
			continue
		if _count_near(p, kind, float(_cc["spawning"]["near_radius"])) >= int(sp.get("max_near", 2)):
			continue
		opts.append([kind, w])
		total += w
	if opts.is_empty():
		return ""
	var r := sim.rng.randf() * total
	for o in opts:
		r -= o[1]
		if r <= 0.0:
			return o[0]
	return opts[0][0]


func _ensure_starters(p: PlayerState) -> void:
	if not is_surface_zone(zone_of(p)):
		return
	var sc: Dictionary = _cc["spawning"]
	for kind in Registry.creatures:
		var def: Dictionary = Registry.creatures[kind]
		var sp: Dictionary = def.get("spawn", {})
		if not sp.get("ensure_until_owned", false) or _party_has(p, kind) or _count_near(p, kind, float(sc["despawn_dist"]) * 0.8) > 0:
			continue
		var side := 1 if sim.rng.randf() < 0.5 else -1
		var tx := int(p.center().x / T) + side * sim.rng.randi_range(int(sc["min_dist"]), int(sc["max_dist"]))
		var pos = _surface_spot(def, tx)
		if pos != null:
			spawn_creature(kind, pos)


# ------------------------------------------------------------ debug / testing

## Testing helpers (data/game.json "debug_commands"): spawn any monster, give any
## monster instantly, heal everything. They are ordinary commands, so a host could
## also allow them for a co-op test session.
func debug_command(p: PlayerState, cmd: Dictionary) -> bool:
	if not bool(Registry.game.get("debug_commands", false)) or not p.admin:
		if not p.admin:
			sim.notice.emit(p.id, "Debug keys need Test mode (pause menu)", "warn")
		return false
	var kind := String(cmd.get("kind", ""))
	var variant := String(cmd.get("variant", ""))
	match cmd["t"]:
		"debug_spawn":
			if not Registry.creatures.has(kind):
				return false
			var def := Registry.creature_def_v(kind, variant)
			var sz := Vector2(def["size"][0], def["size"][1])
			var pos := _free_spot_near(Vector2(p.center().x + p.facing * 110.0 - sz.x * 0.5, p.pos.y + p.size.y - sz.y - 1.0), sz)
			if def["move"]["type"] == "fly":
				pos.y -= 50.0
			var c := spawn_creature(kind, pos, 0, -1, variant)
			sim.notice.emit(p.id, "Spawned %s" % def["name"], "info")
			return c != null
		"debug_give":
			if not Registry.creatures.has(kind) or p.party.size() >= int(_cc["party"]["max_size"]):
				sim.notice.emit(p.id, "Party is full", "warn")
				return false
			var d2 := Registry.creature_def_v(kind, variant)
			add_to_party(p, kind, int(d2["hp"]), int(d2["hp"]), variant)
			sim.notice.emit(p.id, "Added %s to your party" % d2["name"], "good")
			return true
		"debug_give_all":
			var n := 0
			for k in Registry.creatures:
				if not Registry.creatures[k].has("abilities") or Registry.creatures[k].get("boss_only", false) or _party_has(p, k) or p.party.size() >= int(_cc["party"]["max_size"]):
					continue
				var d3: Dictionary = Registry.creatures[k]
				add_to_party(p, k, int(d3["hp"]), int(d3["hp"]))
				n += 1
			sim.notice.emit(p.id, "Added %d monsters to your party (Q summon, R next)" % n, "good")
			return n > 0
		"debug_heal":
			p.hp = p.hp_max
			p.mp = float(p.mp_max)
			p.energy = p.energy_max
			for r in p.party:
				r["hp"] = r["hp_max"]
			var out: CreatureState = creatures.get(p.summoned_id)
			if out != null:
				out.hp = out.hp_max
			sim.party_changed.emit(p.id)
			sim.notice.emit(p.id, "Fully healed", "good")
			return true
	return false

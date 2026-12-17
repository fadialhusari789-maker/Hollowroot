class_name CreatureState
extends RefCounted
## Authoritative state of one creature (wild enemy, wild monster or a player's
## summoned monster). Same data for all: `owner_pid` 0 = wild, otherwise it belongs
## to that player (co-op: it follows, fights for and is healed by its owner only).

var id := 0
var kind := ""  # key into data/creatures.json
var pos := Vector2.ZERO  # top-left of the box (px)
var vel := Vector2.ZERO
var size := Vector2(20, 20)
var hp := 1
var hp_max := 1
var facing := 1
var on_ground := false
var owner_pid := 0
var party_uid := 0  # link to the owner's party record when summoned
var variant := ""  # "" = normal form, otherwise a rare variant id (data/creatures.json)

# AI
var mode := "idle"  # idle, wander, chase, windup, recover, capturing
var mode_t := 0.0
var wander_dir := 1
var target_kind := ""  # "", "player", "creature"
var target_id := 0
var aggro_pid := 0  # passive monsters: who hurt them
var aggro_t := 0.0
var atk_cd := 0.0
var hop_t := 1.0
var phase := 0.0  # animation / hover phase
var stuck_t := 0.0
var desired := Vector2.ZERO  # steering request set by the brain, consumed by physics
var want_jump := false
var blocked_x := false
var retreat := Vector2.ZERO

# Status / feedback
var stun := 0.0
var flash := 0.0
var iframes := 0.0
var burn_time := 0.0
var burn_dps := 0.0
var burn_acc := 0.0
var burn_src := 0
var spawned_at := 0

# Abilities (step 3). All timers/jobs live here so the state is plain data.
var cd: Dictionary = {}  # slot -> seconds left
var abil: Dictionary = {}  # shield_t, flare_t, ping_t, job {...}, ores [...]
var possessed := false  # a player is shapeshifted into this creature (its input drives it)
var rider_pid := 0  # player currently riding this creature (mounts only)
var act := ""  # short ability pose for the view (breath, dig, puff, charge...)
var act_t := 0.0
var quirk := ""  # idle quirk / reaction currently playing (view poses it)
var quirk_t := 0.0
var quirk_dur := 1.0
var quirk_next := -1.0
var quirk_freeze := false
var dizzy := 0.0

# Capture in progress: {pid, success, shakes, shake_i, t, shake_time, chance}
var cap: Dictionary = {}


func def() -> Dictionary:
	return Registry.creature_def_v(kind, variant)


func center() -> Vector2:
	return pos + size * 0.5


func rect() -> Rect2:
	return Rect2(pos, size)


func team() -> String:
	return "players" if owner_pid != 0 else "wild"


func to_snapshot() -> Dictionary:
	return {"id": id, "kind": kind, "pos": pos, "hp": hp, "hp_max": hp_max, "owner": owner_pid, "facing": facing, "mode": mode, "variant": variant, "rider": rider_pid}

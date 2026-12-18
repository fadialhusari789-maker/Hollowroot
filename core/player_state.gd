class_name PlayerState
extends RefCounted
## Authoritative state of ONE player. The simulation owns N of these (co-op ready:
## nothing in the codebase assumes a single player).

var id: int
var display_name: String = "Player"
var pos := Vector2.ZERO  # top-left of the collision box, in pixels
var vel := Vector2.ZERO
var size := Vector2(20, 42)
var on_ground := false
var facing := 1
var step_offset := 0.0  # cosmetic smoothing after auto step-up (px, view only)

# Input (latest state submitted by the owning client).
var input := {"move": 0.0, "jump": false, "primary": false, "secondary": false, "aim": Vector2.ZERO, "down": false, "sprint": false}
var sprinting := false
## Stat modifiers (future accessories, buffs): [{id, stat, mul, add}]. See Simulation.player_stat().
var modifiers: Array = []

# Movement bookkeeping.
var coyote := 0.0
var jump_buffer := 0.0
var jump_was_held := false
var jumping := false
var jump_hold := 0.0

# Tools.
var inventory: Inventory
var selected_slot := 0
var mine_target := Vector2i(-1, -1)
var mine_progress := 0.0  # 0..1
var mine_active := false  # actively hitting this tick (view: swing animation)
var place_cooldown := 0.0
var swing_time := 0.0
var spawn_pos := Vector2.ZERO

# Combat (step 2).
var hp := 100
var hp_max := 100
var mp := 40.0
var mp_max := 40
var iframes := 0.0  # invulnerability after being hit / respawn
var knock_time := 0.0  # while > 0 the player cannot steer (knocked back)
var dead := false
var respawn_timer := 0.0
var hp_regen_delay := 0.0
var mp_regen_delay := 0.0
var primary_prev := false
var attack_cd := 0.0
var use_cd := 0.0
var swing_total := 0.0
var swing_kind := ""  # "melee", "cast", "throw" while swing_time > 0 (view)
var swing_dir := Vector2.RIGHT
var swing_weapon: Dictionary = {}
var hp_acc := 0.0
var swing_hits: Array = []  # creature ids already hit by the current swing
var party: Array = []  # [{uid, kind, hp, hp_max}] owned monsters
var active_uid := 0  # monster the HUD/heal/summon hotkey refers to
var summoned_id := 0  # creature entity id of the summoned monster, 0 = none
# Monster abilities (step 3).
var form_cid := 0  # creature id of the monster this player is shapeshifted into, 0 = human
var base_size := Vector2(20, 42)
var energy := 100.0  # Wild Energy (drains while shapeshifted)
var energy_max := 100.0
var energy_delay := 0.0
var mount_cid := 0  # creature id of the mount being ridden, 0 = none
var climb_on := false  # Root Crawler "Wall Cling" toggled on
var cling := ""  # "", "wall" or "ceil" while actually attached
var stats := {"kills": 0, "captures": 0, "deaths": 0}
# World and progression (step 4a).
var equip: Dictionary = {}  # equipment slot id -> {"id": item, "n": 1}
var skills: Dictionary = {}  # skill node id -> rank
var skill_points := 0
var xp := 0
# Test mode (core/admin.gd). Never saved, off by default.
var admin := false
var admin_god := false
var admin_mana := false
var admin_fly := false
var env_slow := 1.0  # step 7: speed multiplier from webs/mud/bog (set each tick by Hazards)
var in_liquid := false
var liquid_t := 0.0
var admin_noclip := false
var admin_speed := 1.0
var level := 1
var open_chest := Vector2i(-1, -1)  # top-left tile of the chest this player has open
var known_recipes: Dictionary = {}  # recipe id -> true (first craft gives XP)
var secondary_prev := false
var hint_cd := 0.0


func center() -> Vector2:
	return pos + size * 0.5


func rect() -> Rect2:
	return Rect2(pos, size)


func held_stack() -> Dictionary:
	return inventory.get_stack(selected_slot)

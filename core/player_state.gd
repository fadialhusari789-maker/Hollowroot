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
var input := {"move": 0.0, "jump": false, "primary": false, "secondary": false, "aim": Vector2.ZERO}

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


func center() -> Vector2:
	return pos + size * 0.5


func rect() -> Rect2:
	return Rect2(pos, size)


func held_stack() -> Dictionary:
	return inventory.get_stack(selected_slot)

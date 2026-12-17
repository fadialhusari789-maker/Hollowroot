class_name Combat
extends RefCounted
## Pure combat maths (no state, no nodes). Everything that decides a number lives
## here so it can be unit-tested and tuned from data.


## Damage multiplier of `element` against a creature definition. `resist` in the
## data maps element -> multiplier (0 = immune, 1.5 = weak). Missing = 1.
static func element_mult(def: Dictionary, element: String) -> float:
	if element == "" or element == "none":
		return 1.0
	return float(def.get("resist", {}).get(element, 1.0))


## Final damage: base scaled by the element multiplier, minus defence, at least 1
## (unless the target is immune, which gives 0).
static func damage(base: float, defense: float, mult: float = 1.0) -> int:
	if mult <= 0.0:
		return 0
	return maxi(1, roundi(base * mult) - int(defense))


## Health fraction 0..1.
static func hp_frac(hp: float, hp_max: float) -> float:
	return clampf(hp / maxf(hp_max, 1.0), 0.0, 1.0)


## A monster can only be captured at or below `threshold` of its health.
static func capture_allowed(hp: float, hp_max: float, cap: Dictionary) -> bool:
	if cap.is_empty():
		return false
	return hp_frac(hp, hp_max) <= float(cap.get("threshold", 0.4)) + 0.0001


## Success chance 0..1. At the threshold it equals `base`, rising linearly to `max`
## at 0 health; `power` is the charm's strength. 0 if capture is not allowed.
static func capture_chance(hp: float, hp_max: float, cap: Dictionary, power: float = 1.0) -> float:
	if not capture_allowed(hp, hp_max, cap):
		return 0.0
	var thr := maxf(float(cap.get("threshold", 0.4)), 0.01)
	var k := clampf(1.0 - hp_frac(hp, hp_max) / thr, 0.0, 1.0)
	var base := float(cap.get("base", 0.3))
	var mx := float(cap.get("max", 0.95))
	return clampf(lerpf(base, mx, k) * power, 0.0, 0.99)

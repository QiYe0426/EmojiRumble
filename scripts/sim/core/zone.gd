extends RefCounted
## Unified persistent arena zone / deployable entity.
## Covers poison clouds, shadow storms, and future hero/augment ground effects.

enum Kind {
	POISON_CLOUD = 0,
	SHADOW_VORTEX = 1,
}

var kind: int = Kind.POISON_CLOUD
var owner: int = 0
var p: Vector3 = Vector3.ZERO
var radius: float = 3.65
var airborne: bool = false
var left: float = 3.2
var pulse: float = 0.0
var elapsed: float = -1.0
var hit_mask: int = 0
var bolt: bool = false
var record = null


static func make_poison(owner_id: int, pos: Vector3, is_airborne: bool, charged_bolt: bool, sweep_record, zone_radius: float) -> RefCounted:
	var z := new()
	z.kind = Kind.POISON_CLOUD
	z.owner = owner_id
	z.p = pos
	z.radius = zone_radius
	z.airborne = is_airborne
	z.left = 3.2
	z.pulse = 0.0
	z.elapsed = -1.0
	z.hit_mask = 0
	z.bolt = charged_bolt
	z.record = sweep_record
	return z

extends RefCounted
## Strongly-typed parameter bundle for FighterView.apply_pose().
## Replaces the 25-argument positional signature of animate_pose().

var delta: float = 0.0
var render_dt: float = -1.0
var facing: Vector3 = Vector3.FORWARD
var speed: float = 0.0
var airborne: bool = false
var vertical_speed := 0.
var bleeding := 0.
var punch: float = 0.0
var hand: int = 1
var dash: float = 0.0
var hurt: float = 0.0
var power: float = 0.0
var reach: float = 2.35
var showcase: bool = false
var diving: bool = false
var recoil: float = 0.0
var windup: float = 0.0
var impact_dir: Vector3 = Vector3.ZERO
var cast_progress: float = -1.0
var contact_point: Vector3 = Vector3.ZERO
var preparing: bool = false
var cast_pending: bool = false
var dive_windup: float = 0.0
var dive_recovery: float = 0.0
var hitstop: bool = false
var frozen: bool = false
var cast_pitch: float = 0.0


static func idle(dt: float, look_dir: Vector3, is_airborne: bool = false, hurt_amount: float = 0.0) -> RefCounted:
	var p := new()
	p.delta = dt
	p.facing = look_dir
	p.airborne = is_airborne
	p.hurt = hurt_amount
	return p

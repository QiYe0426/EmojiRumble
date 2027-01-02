extends Node3D
## One live hammer per fighter. The reference grip tracks are sampled against
## the authoritative strike clock, never the other way round. Impact frames
## stay in the arena while the glove, hammer and avatar continue moving.

const Game = preload("res://scripts/sim/match.gd")
const Face = preload("res://scripts/fighter/fighter_view.gd")
const Cover = preload("res://scripts/sim/cover.gd")
const MODEL = preload("res://assets/items/hammer_swing.scn")
const REST := Vector3(1.16, 1.05, .57)
const DROP := Vector3(1.72, .82, .48)
const GRIP_AT_HIT := Vector3(1.582714, .735, .94)
const SHAFT := 1.08
const CONTACT := .85
const EQUIP := .46
const SEGMENTS := 10

var _rig: Node3D
var _motion: AnimationPlayer
var _impact: AnimationPlayer
var _grip: Node3D
var _shine: Node3D
var _trail: MultiMesh
var _burst: Node3D
var _swing: Animation
var _from := Vector3.INF
var _age := 0.
var _remaining := 0.
var _impact_age := INF
var _pending := 0.
var _ground := false
var _swing_frame := Basis.IDENTITY
var _extend := Vector3.ZERO
var _mirror := 1.


func _build() -> void:
	_rig = MODEL.instantiate()
	add_child(_rig)
	_motion = _rig.get_node("Motion")
	_impact = _rig.get_node("Impact")
	_grip = _rig.get_node("Grip")
	_shine = _rig.get_node("Shine")
	_burst = _rig.get_node("Burst")
	_burst.top_level = true
	_burst.hide()
	var ribbon: MultiMeshInstance3D = _rig.get_node("Trail")
	ribbon.top_level = true
	_trail = ribbon.multimesh
	_trail.instance_count = 2 * SEGMENTS
	_trail.visible_instance_count = 0
	_swing = _motion.get_animation("Use")


func reset() -> void:
	hide()
	_from = Vector3.INF
	_age = 0.
	_remaining = 0.
	_pending = 0.
	_impact_age = INF
	if _rig:
		_trail.visible_instance_count = 0
		_burst.hide()
		_shine.hide()


func take(at: Vector3) -> void:
	_from = at
	_age = 0.


func strike() -> void:
	# The reliable swing cue may precede its contact snapshot on a guest.
	_pending = .16


static func occupied_hand(f: Game.Fighter) -> int:
	var using := f.strike_kind == 2 and f.fist > 0. and not f.strike_kick
	if using and f.fist >= .39 * Game.RETURN_TIME:
		return f.hand
	return -f.hand if using or f.hammer > 0. else 0


func _pose(clip: StringName, t: float) -> void:
	if _motion.current_animation != clip:
		_motion.play(clip)
	_motion.seek(t, true)


func _equip(a: Face, f: Game.Fighter, frame: Basis, side: Vector3, size: float) -> void:
	var hand := -f.hand
	var grasp: Vector3 = a.fist_position(hand)
	var t := clampf(_age / EQUIP, 0., 1.)
	if t < 1.:
		_pose(&"Pickup", t)
	else:
		_pose(&"Hold", fposmod(_age - EQUIP, 1.2))
	_shine.visible = t < 1.
	# Mirror the grip around the live fighter. Side steps, jumps, windup
	# and recoil keep their own wrist offsets instead of playing a dummy body.
	var relative := _grip.position - REST
	var local := side * relative.x + Vector3.UP * relative.y + frame.z * relative.z
	var target := grasp + size * (local + side * .09 + Vector3.UP * .09)
	if t < 1. and _from.is_finite():
		var start := _from + (side * (_grip.position.x - DROP.x) + Vector3.UP * (_grip.position.y - DROP.y) + frame.z * (_grip.position.z - DROP.z))
		target = start.lerp(target, smoothstep(.07, .58, t))
	var weight := smoothstep(0., .24, t)
	if f.charging or f.cast > 0. or f.diving or f.hitstop > 0. or Game.hard_controlled(f):
		weight = 0.
	if weight > 0.:
		a.set_item_hand(hand, target, weight)
	var rot := Basis(side, Vector3.UP, side.cross(Vector3.UP))
	if f.charging:
		rot = Basis(frame.x, -.72 * f.power) * rot
	_rig.global_basis = rot.scaled(Vector3.ONE * size)
	_rig.global_position = target.lerp(a.fist_position(hand), smoothstep(.18, .34, t)) - _rig.global_basis * _grip.position


func _reach(f: Game.Fighter, origin: Vector3, frame: Basis, size: float) -> Vector3:
	var path := f.strike_offset
	if path.is_zero_approx():
		path = f.attack_axis() * f.strike_reach
	var distance := path.length()
	var axis := path.normalized()
	var base := origin + Vector3.UP
	var inset := .87 if f.strike_bomb else (.68 if f.strike_lock >= 0 or distance < f.strike_reach - .01 else 0.)
	var reach := maxf(.35, distance - inset)
	var target := base + axis * minf(reach, Cover.clearance(base, axis, reach, .23 * size))
	# At point-blank range the hammer descends beside the cheek instead
	# of retracting its shaft through the fighter's own head.
	var near := 1. - smoothstep(1.25, 2.85, Game.flat(target - base).length() / size)
	target += frame.x * (near * size * f.hand * 1.12)
	var floor_y := Cover.floor_at(target, target.y + .35)
	_ground = not f.strike_bomb and Cover.on_island(target) and target.y - floor_y < 1.27 * size
	if _ground:
		target.y = floor_y + GRIP_AT_HIT.y * size
	return target


func _swing_time(f: Game.Fighter, between: float) -> float:
	if f.punch_pending:
		var left := f.fist - between - Game.RETURN_TIME
		return CONTACT * clampf(1. - left / maxf(.001, f.strike_delay), 0., 1.)
	var recovery := clampf(1. - (f.fist - between) / Game.RETURN_TIME, 0., 1.)
	return lerpf(CONTACT, 2.4, recovery)


func _smash(a: Face, f: Game.Fighter, frame: Basis, size: float, t: float) -> void:
	_pose(&"Use", t)
	_shine.hide()
	var hand := f.hand
	var side := frame.x * hand
	var target := _reach(f, a.global_position, frame, size)
	# The reference travels toward +X. Stretch only the path to the
	# selected opponent, never the actual mesh, barrel or glove.
	var forward := frame.z
	_swing_frame = Basis(forward, Vector3.UP, forward.cross(Vector3.UP)).scaled(Vector3.ONE * size)
	_mirror = -hand
	var endpoint := GRIP_AT_HIT
	endpoint.z *= _mirror
	var palm := a.global_position + _swing_frame * endpoint
	_extend = target - forward * SHAFT * size - palm
	var lift := smoothstep(.15, .54, t)
	var swap := smoothstep(1.36, 2.29, t)
	var reach := smoothstep(.59, CONTACT, t)
	var p := _grip.position
	p.z *= _mirror
	var swing := a.global_position + _swing_frame * p + _extend * reach
	# The opposite side is approached over the crown, preserving the game's
	# alternating hands even on an immediate second strike.
	var grip: Vector3 = a.fist_position(hand) + size * (side * (p.x - REST.x) + Vector3.UP * (p.y - REST.y))
	grip = grip.lerp(swing, lift)
	grip = grip.lerp(a.fist_position(-hand), swap) + Vector3.UP * (1.62 * size * sin(PI * swap))
	var yaw := hand * (1. - lift - swap) * PI * .5
	_rig.global_basis = Basis(Vector3.UP, yaw) * _swing_frame
	_rig.global_position = grip - _rig.global_basis * _grip.position
	# The bare-fist strike enlarges the lead hand and draws its own
	# elastic extensions. Here the small palm must fit the spiral grip.
	for ribbon in a.model.ribbons:
		ribbon.hide()
	var glove := a.fists[int(hand > 0)]
	var squeeze := smoothstep(.71, CONTACT, t) * (1. - smoothstep(.95, 1.26, t))
	glove.scale = Vector3(.24, .25 - .027 * squeeze, .24 + .018 * squeeze)
	a.set_item_hand(hand, grip, 1. - smoothstep(.03, .40, swap))
	if _pending > 0. and not f.punch_pending:
		_pending = 0.
		_start_burst(target, size)
	if t >= .62 and t < 1.:
		_sweep_trail(a.global_position, t, size)


func _sweep_trail(origin: Vector3, t: float, size: float) -> void:
	# Two curved strips follow the animated barrel, resampled rather than
	# accumulated from rendered frames so a slow Web client still gets an arc.
	var front := minf(t, CONTACT)
	var tail := maxf(.60, t - .15)
	var strength := smoothstep(.62, .78, t) * (1. - smoothstep(CONTACT, 1., t))
	var used := 0
	for strip in 2:
		var edge := Vector3(-.375, 1.28 if strip == 0 else 1.51, .078)
		var last := Vector3.ZERO
		for i in SEGMENTS + 1:
			var u := float(i) / SEGMENTS
			var at := lerpf(tail, front, u)
			var tip := _swing.position_track_interpolate(0, at) + _swing.rotation_track_interpolate(1, at) * edge
			tip.z *= _mirror
			var end := origin + _swing_frame * tip + _extend * smoothstep(.59, CONTACT, at)
			var d := end - last
			var radius := (.105 if strip == 0 else .042) * pow(u, .72) * size * strength
			if i > 0 and d.length_squared() > .000001 and radius > .001:
				var rotation := Basis(Quaternion(Vector3.UP, d.normalized()))
				var stretch := Basis.from_scale(Vector3(radius, d.length(), radius * .74))
				_trail.set_instance_transform(used, Transform3D(rotation * stretch, (last + end) * .5))
				used += 1
			last = end
	_trail.visible_instance_count = used


func _start_burst(target: Vector3, size: float) -> void:
	_impact_age = 0.
	var up := Vector3.UP
	if _ground:
		target.y += .03 - GRIP_AT_HIT.y * size
		if absf(target.y - Game.level(target)) < .08:
			var x := Vector3.RIGHT * .08
			var z := Vector3.BACK * .08
			up = Vector3(Game.level(target - x) - Game.level(target + x), .16,
					Game.level(target - z) - Game.level(target + z)).normalized()
	_burst.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, up)), target)
	_burst.show()
	for n in _burst.get_children():
		n.visible = _ground or not (n.name.begins_with("ShockRing") or n.name.begins_with("DustCloud"))
	_impact.play("Impact")
	_impact.seek(.016, true)


func sample(a: Face, f: Game.Fighter, forward: Vector3, dt: float, between: float) -> void:
	if not _rig:
		_build()
	var rearmed := f.hammer > _remaining + .12
	# Discard stale effects after death, a hidden interval or re-equipping.
	if rearmed or _remaining - f.hammer > dt + .20:
		_impact_age = INF
		_burst.hide()
		if rearmed:
			# Joining an existing match or emerging from concealment
			# restores the current grip without replaying a stale pickup.
			_age = 0. if _from.is_finite() or f.hammer >= Game.HAMMER_TIME - .12 else EQUIP
	_remaining = f.hammer
	if _impact_age < .84:
		_impact_age += dt
		if _impact_age >= .84:
			_burst.hide()
		else:
			_impact.seek(maxf(.016, _impact_age), true)
	_trail.visible_instance_count = 0
	if forward.is_zero_approx():
		forward = f.facing
	var frame := Basis(Vector3.UP.cross(forward), Vector3.UP, forward)
	var size := f.stats.body_scale
	if f.strike_kind == 2 and f.fist > 0. and not f.strike_kick and f.strike_delay > 0.:
		_age = maxf(_age, EQUIP)
		_smash(a, f, frame, size, _swing_time(f, between))
	else:
		_equip(a, f, frame, frame.x * -f.hand, size)
	_pending = maxf(0., _pending - dt)
	_age += dt
	if _age >= EQUIP:
		_from = Vector3.INF

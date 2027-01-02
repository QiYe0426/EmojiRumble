extends "res://scripts/fighter/fighter_model.gd"
## Convert combat phases to the times of the authored poses. Root movement
## stays in the simulation. Keep the live reach, pitch and grips calculated by
## the game where the demonstration clip has no knowledge of the target.

const Pose = preload("res://scripts/fighter/pose_input.gd")
const Strike = preload("res://scripts/fighter/strike_pose.gd")
const Game = preload("res://scripts/sim/match.gd")
const Id = Game.HeroRegistry.Id
const SKILL_HIT := [.956, .893, .816, .977, .907, 1.477]
const COMBO_START := [0., .505, 1.]
const COMBO_HIT := [.30, .75, 1.30]
const COMBO_END := [.505, 1., 1.80]
const FIRST_HAND := [1, -1, 1, 1, -1, 1]
var _solved: Array[Transform3D] = []
var _transition: Array[Transform3D] = []
var _blend_age := 1.
var _skin: int
var _clock := 0.
var _step := 0.
var _show_time := 0.
var _land := 1.
var _jumping := false
var _ribbon_hand := [0, 1]
var _ribbon_offset := [Vector3.ZERO, Vector3.ZERO]

enum Wall { FREE, BRACE, GRIP }
var _wall := Wall.FREE
var _wall_from: Array[Transform3D] = []
var _wall_age := 0.
var _wall_yaw := 0.
var _pushing_off := false


func _init(skin: int, paints: Array[ShaderMaterial]) -> void:
	super(skin, paints)
	_skin = skin
	_solved.resize(parts.size())
	_clock = skin * .34
	_step = skin * .13


func showcase(dt: float) -> void:
	var previous := clip
	for i in parts.size():
		_solved[i] = parts[i].transform
	_show_time = fposmod(_show_time + dt, 8.8) if dt > 0. else 0.
	if _show_time < 4.:
		seek(&"Trick", _show_time)
	elif _show_time < 5.2:
		seek(&"Idle", _show_time - 4.)
	elif _show_time < 7.6:
		seek(&"Signature", _show_time - 5.2)
	else:
		seek(&"Idle", _show_time - 6.4)
	_blend(previous, dt, .12)


func _blend(previous: StringName, dt: float, length: float) -> void:
	# Only idle, locomotion and gallery changes crossfade. An actual
	# strike must reach its contact frame even on a late network snapshot.
	if previous != clip:
		_transition.assign(_solved)
		_blend_age = .0 if dt > 0. and not previous.is_empty() else length
	_blend_age += dt
	if _blend_age < length:
		var u := smoothstep(0., length, _blend_age)
		for i in parts.size():
			parts[i].transform = _transition[i].interpolate_with(parts[i].transform, u)


func _mix(i: int, weight: float) -> void:
	if weight >= 1.:
		parts[i].transform = _solved[i]
	elif weight > 0.:
		parts[i].transform = parts[i].transform.interpolate_with(_solved[i], weight)


func reset_wall() -> void:
	_wall = Wall.FREE
	_wall_from.clear()


# Save the actual displayed pose, even if a kick interrupts the catch.
# The gameplay root and the direction used for hit tests never interpolate.
func begin_wall(f: Game.Fighter, yaw: float, offset: Vector3, dt: float, snap: bool) -> void:
	var next := Wall.GRIP if f.ledge != 0 else (Wall.BRACE if f.wall_touch > 0. else Wall.FREE)
	if next == Wall.FREE and _wall == Wall.FREE and _wall_from.is_empty():
		return
	if snap or dt <= 0. or Game.hard_controlled(f) or f.hitstop > 0. or f.cast > 0. or f.fist > 0. \
			or f.punch_pending or f.charge_armed or f.dash > 0. or f.diving or f.carrying >= 0:
		_wall_from.clear()
	elif next != _wall:
		# The shoreline can seat the pivot farther out than the last falling
		# frame. Absorb the horizontal correction in the pose, not the camera.
		var shift := Vector3.ZERO
		if next == Wall.GRIP and offset.length_squared() < 1.:
			shift = Game.flat(offset).rotated(Vector3.UP, -yaw) / f.stats.body_scale
		_wall_from.resize(parts.size())
		for i in parts.size():
			_wall_from[i] = parts[i].transform
			_wall_from[i].origin += shift
		_wall_age = 0.
		_wall_yaw = yaw
		_pushing_off = f.kick_push > 0.
	_wall = next
	_wall_age += dt


func blend_wall(yaw: float, lip: Vector3) -> void:
	if _wall_from.is_empty():
		return
	var catching := _wall == Wall.GRIP
	var duration := .18 if catching else (.085 if _wall == Wall.BRACE else .14)
	if _wall_age >= duration:
		_wall_from.clear()
		return
	# The gloves reach first. The face dips under the load and the trailing
	# feet swing in last. On release the planted shoe drives the push-off.
	var t := _wall_age / duration
	var turn := angle_difference(yaw, _wall_yaw)
	for i in parts.size():
		var hand := i == 1 or i == 2
		var foot := i >= 3
		var u := smoothstep(0., 1., t)
		if catching:
			if hand:
				u = smoothstep(0., .55 if i == 1 else .61, t)
			elif foot:
				u = smoothstep(.09, 1., t)
			else:
				u = smoothstep(0., .78, t)
		elif foot and _pushing_off:
			u = smoothstep(0., .46, t)
		var part := parts[i]
		var twist := Transform3D(Basis(Vector3.UP, turn * (1. - u)), Vector3.ZERO)
		part.transform = twist * _wall_from[i].interpolate_with(part.transform, u)
		if catching:
			if hand:
				part.position.y += .16 * sin(PI * u)
				# Go up the face before curling over the top. Fade the limit
				# out so corners and sloped shoreline anchors stay exact.
				var reach := smoothstep(lip.y - .16, lip.y + .12, part.position.y)
				var clear := minf(part.position.z, lip.z - .16)
				var curl := smoothstep(0., .30, t) * (1. - maxf(reach, u*u*u))
				part.position.z = lerpf(part.position.z, clear, curl)
			elif foot:
				part.position.z += .17 * sin(PI * u)
			else:
				part.position.y -= .11 * sin(PI * smoothstep(.17, 1., t))
		elif hand and _wall == Wall.FREE:
			part.position.x += (-.12 if i == 1 else .12) * sin(PI * u)


func _offset(delta: Vector3) -> void:
	for node in parts:
		node.position -= delta


func _stride_pose(p: Pose, travel: Vector3) -> void:
	if p.airborne:
		var u := clampf(.5 - p.vertical_speed / 29.6, 0., 1.)
		seek(&"Jump", lerpf(.242, .856, u))
		_offset(Vector3.UP * (.77 * 4. * u * (1. - u)))
	elif _land < .15:
		seek(&"Jump", .856 + _land * 2.45)
	elif p.speed > .28 or p.dash > 0.:
		seek(&"Run", _step)
		# The face follows the aim. Rotate the length of each step, without
		# turning the whole body around when strafing or backing away.
		for i in 2:
			var boot := shoes[i]
			var z := boot.position.z - .10
			boot.position += (travel - Vector3.BACK) * z
			boot.position.z -= .28 * p.dash
			fists[i].position.z -= .42 * p.dash
		head.rotate_x(.35 * p.dash)
	elif p.bleeding > 0.:
		seek(&"Bleed", 1.8 * (1. - p.bleeding / Game.BLEED_TIME))
	else:
		seek(&"Idle", _clock)


func _attack(p: Pose, s, stroke: Strike, returning: bool) -> void:
	var stage := clampi(stroke.combo - 1, 0, 2)
	var source: int = FIRST_HAND[_skin] * (-1 if stage == 1 else 1)
	var label := &"Combo"
	var start: float = COMBO_START[stage]
	var hit: float = COMBO_HIT[stage]
	var end: float = COMBO_END[stage]
	var held: bool = s.charging and s.strike <= 0. and not p.preparing
	var hand: int = s.draw_hand if held else p.hand
	if stroke.dashing and not held:
		label = &"DashStrike"
		start = 0.
		hit = .4
		end = 1.2
		source = -FIRST_HAND[_skin]
	elif held or stroke.heavy:
		label = &"Heavy"
		start = 0.
		hit = 1.
		end = 1.6
		source = 1 if _skin == Id.DEVIL else FIRST_HAND[_skin]
	elif stroke.quick or stroke.combo == 0 or stroke.airborne:
		label = &"Quick" if stroke.quick else &"Punch"
		start = 0.
		hit = .15 if stroke.quick else .4
		end = .3 if stroke.quick else 1.
		source = FIRST_HAND[_skin]
	elif stage == 2 and _skin == Id.DEVIL:
		source = 1
	var extension: float = s.strike
	var loaded := lerpf(start, hit, .61)
	var t := lerpf(start, loaded, s.pull)
	if held:
		t = .58 * p.power + .043 * sin(_clock * TAU * 5.) * p.power
	elif returning:
		t = lerpf(hit, end, 1. - extension)
	elif extension > 0.:
		t = lerpf(loaded, hit, extension)
	seek(label, t)
	if source != hand:
		mirror()
		effects.scale.x = -1.
	# Fit both trails to the hands before extending the attacking wrist.
	# The second hand of a double push can be winding up a new punch.
	effects.show()
	for i in 2:
		var ribbon := ribbons[i]
		var slot := i if source == hand else 1 - i
		if _skin == Id.CHARM:
			slot = 1 if hand > 0 else 0
		if ribbon.scale.length_squared() < .0001 or (s.charging and slot == int(s.draw_hand > 0)):
			continue
		_ribbon_hand[i] = slot
		_ribbon_offset[i] = ribbon.position - effects.basis * fists[slot].position
		if _skin == Id.CHARM:
			_ribbon_offset[i] = Vector3.BACK * (.10 - .21 * i)
		ribbon.scale *= .78 if _skin != Id.ICE else .59
		ribbon.show()
	if label == &"DashStrike":
		var rush := smoothstep(.207,.42,t) * (1. - smoothstep(.562,1.145,t))
		var retreat := smoothstep(0.,.192,t) * (1. - smoothstep(.229,.406,t))
		_offset(Vector3.BACK * (.71 * rush - .27 * retreat))
	# Preserve the authored shoulder arc until the elastic reach takes over.
	# At the hit frame this hand must agree with the swept contact test.
	var lead := 2 if hand > 0 else 1
	_mix(lead, .16 + .84 * smoothstep(.02,.89,extension))
	_mix(0, .16 + .22 * s.kick)
	if p.airborne:
		_mix(3, .42)
		_mix(4, .42)
	if s.charging:
		_mix(2 if s.draw_hand > 0 else 1, 1.)
	elif s.pull > 0. and label == &"Heavy":
		_mix(lead, s.pull)
	fit_trails()


func fit_trails() -> void:
	# Contact correction can move the leading wrist again after the other
	# actors have been sampled. Always fit from the unmodified clip offset.
	for i in 2:
		var ribbon := ribbons[i]
		if not ribbon.visible:
			continue
		var slot: int = _ribbon_hand[i]
		var tip := effects.basis * fists[slot].position
		if _skin == Id.LAUGH:
			var shoulder := effects.basis * Vector3((slot * 2 - 1) * .80, head.position.y - .29, .15)
			var ray := (tip - shoulder).limit_length(1.65)
			ribbon.position = tip - ray
			if ray.length() > .01:
				var width := ribbon.scale.x
				ribbon.basis = Basis(Quaternion(Vector3.BACK, ray.normalized())) * Basis.from_scale(
					Vector3(width, width, ray.length() * minf(1., width * 4.)))
		else:
			ribbon.position = tip + _ribbon_offset[i] * .85


func _cast(p: Pose, charging: bool) -> void:
	var hero := Game.hero(_skin)
	var contact: float = hero.cast_delay / hero.cast_length
	var u := p.cast_progress
	var hit: float = SKILL_HIT[_skin]
	var t := lerpf(0., hit, u / contact) if u < contact else lerpf(hit, 2.4, (u - contact) / (1. - contact))
	seek(&"Skill", t)
	if p.hand < 0 and _skin in [Id.DEVIL, Id.RAGE]:
		mirror()
		effects.scale.x = -1.
	var lead := 2 if p.hand > 0 else 1
	var original := parts[lead].position
	# Match the aimed cone. The ice focus then places both hands on the
	# world-space rim, and the rocket trail follows the accelerating glove.
	if _skin not in [Id.LAUGH, Id.TOXIC]:
		var tilt := -p.cast_pitch * smoothstep(0., .58 * contact, u) * (1. - smoothstep(contact, 1., u))
		var turn := Basis(Vector3.RIGHT, tilt)
		for glove in fists:
			glove.position = Vector3.UP + turn * (glove.position - Vector3.UP)
			glove.basis = turn * glove.basis
		head.basis = Basis(Vector3.RIGHT, .53 * tilt) * head.basis
	if charging:
		_mix(3 - lead, 1.)
		_mix(lead, .72)
	elif _skin == Id.RAGE:
		_mix(lead, smoothstep(.51, 1., u / contact))
	if _skin == Id.DEVIL:
		_mix(0, .35)
	elif _skin == Id.RAGE:
		effects.position = parts[lead].position - original


func sample(p: Pose, s, stroke: Strike, returning: bool, wall_stun: float,
		hurt_peak: float, constrained: bool) -> void:
	_clock = fposmod(_clock + s.dt, 2.4)
	_step = fposmod(_step + s.dt * clampf(.57 + p.speed * .145, .7, 2.15), .8)
	_land = 0. if _jumping and not p.airborne else _land + s.dt
	_jumping = p.airborne
	for i in parts.size():
		_solved[i] = parts[i].transform
	if constrained or p.diving or (stroke.kicking and (s.strike > 0. or p.windup > 0.)):
		# The game owns the grips, rift deformation, kick and dive. Reset
		# any face or prop left over from an interrupted performance.
		seek(&"Idle", _clock)
		for i in parts.size():
			_mix(i, 1.)
		return
	if p.frozen:
		seek(&"Freeze", .50)
	elif p.dive_recovery > 0.:
		seek(&"Shockwave", 1.054 + .546 * (1. - p.dive_recovery / Game.DIVE_RECOVERY))
		for i in parts.size():
			_mix(i, .87 if i in [1, 2] else .55)
		return
	elif p.cast_progress >= 0.:
		_cast(p, s.charging)
	elif s.strike > 0. or s.pull > 0. or p.preparing:
		_attack(p, s, stroke, returning)
	elif wall_stun > 0.:
		seek(&"Stun", .21 + 1.45 * (1. - clampf(wall_stun / Game.WALL_STUN_BONUS, 0., 1.)))
	elif p.hurt > 0.:
		var u := clampf(1. - p.hurt / maxf(hurt_peak, .001), 0., 1.)
		seek(&"Hit", lerpf(.13, 1.5, u))
		var air := clampf((time - .17) / .49, 0., 1.)
		_offset(Vector3(.372, .369, -.12) * (4. * air * (1. - air)))
		for i in parts.size():
			_mix(i, .74 if i == 0 else .45)
		return
	else:
		var previous := clip
		_stride_pose(p, s.travel)
		if not p.airborne and _land < .72 and clip in [&"Jump",&"Idle",&"Run"]:
			face.ink.landed(_land,clip == &"Jump")
		if previous in [&"Idle", &"Run", &"Jump", &"Bleed"] and p.dash <= 0. and p.bleeding <= 0.:
			_blend(previous, s.dt, .083)
		else:
			_blend_age = 1.
		if clip == &"Run" and p.bleeding > 0. and p.dash <= 0.:
			# Keep running feet while the head recoils with each bleed tick.
			for i in parts.size():
				_solved[i] = parts[i].transform
			seek(&"Bleed", 1.8 * (1. - p.bleeding / Game.BLEED_TIME))
			for i in parts.size():
				_mix(i, 1. if i >= 3 else .64)
	if not p.airborne and root.is_inside_tree():
		_plant_shoes(s.slope)


func _plant_shoes(slope: Vector3) -> void:
	var base := root.global_position
	if Vector2(base.x, base.z).length_squared() < 5.5 * 5.5 or base.y > Game.level(base) + .015:
		return # Flat court or a platform above the terrain.
	const DX := Vector3.RIGHT * .15
	const DZ := Vector3.BACK * .15
	for foot in shoes:
		# Sample under each foot independently. A forward step can already
		# be on a bank while the fighter's pivot is still on flat grass.
		var flat := (foot.basis.transposed() * Vector3.UP).length()
		foot.rotation.x -= .72 * atan(slope.z)
		foot.rotation.z += .72 * atan(slope.x)
		var t := foot.global_transform
		var p := t.origin
		var normal := Vector3(Game.level(p-DX) - Game.level(p+DX), .3, Game.level(p-DZ) - Game.level(p+DZ))
		# Support point of the tilted ellipsoid. Subtract the flat-ground
		# radius so the swing foot keeps its authored lift.
		var support := t.basis * (t.basis.transposed() * normal).normalized()
		var rise := Game.level(p - support) - base.y + support.y - flat
		foot.position.y += clampf(rise, -.68, .82)

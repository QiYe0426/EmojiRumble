extends RefCounted
## Visual dynamics on the actual 3D trajectory. No client-side resimulation
## of damage, rebounds or contacts. Sample the same path as the aim guide.
const Ball = preload("res://scripts/sim/bomb_motion.gd")
const STEP := 1. / 240.
const FREQUENCY := 29.
const DAMPING := .36
var spin := Basis.IDENTITY
var shape := Basis.IDENTITY
var _strain := Vector2.ZERO
var _rate := Vector2.ZERO
var _phase := 0.
var _speed := Vector3.ZERO
var _axis := Vector3.RIGHT
var _touchdown := -10.
var _previous := -1.
var _ground := false
var _hits := 0
var _launch := -1.
var _owner := -1
var _initial := Vector3.INF
var _velocity := Vector3.INF


func _reset(b: Ball, age: float, eye: Basis) -> void:
	var kick := b.mode >= Ball.BAT
	var impact := (b.velocity - _speed).length()
	_launch = b.thrown_at
	_owner = b.owner
	_initial = b.start
	_velocity = b.velocity
	# A slot may be reused or revealed after cover. Don't replay an old
	# launch impulse if the flight is already well under way.
	_previous = maxf(_launch, age - .2)
	var lead := _previous - b.age
	_speed = b.speed(lead)
	_axis = Vector3(_velocity.x, 0., _velocity.z).normalized()
	if _axis.is_zero_approx():
		_axis = Vector3.RIGHT
	_ground = b.grounded(lead)
	_hits = b.bounces(lead)
	_touchdown = -10.
	_strain = Vector2.ZERO
	_rate = Vector2.ZERO
	_phase = 0.
	spin = eye * Basis(Vector3.BACK, -.24)
	if _previous == _launch:
		_rate = Vector2(4.8, -3.2) * (_velocity.length() / 12.)
		if kick:
			# Compression acts along the new strike direction, including a
			# grounded kick that changes ownership without relighting the fuse.
			_rate = Vector2(-1., .28) * clampf(impact * 1.4, 16., 24.)


func sample(b: Ball, age: float, eye: Basis) -> void:
	if b.thrown_at != _launch or b.owner != _owner or b.start != _initial or b.velocity != _velocity or age < _previous or age - _previous > .2:
		_reset(b, age, eye)
	var elapsed := age - _previous
	if elapsed <= .000001:
		if _previous == _launch:
			shape = Basis.IDENTITY
		return
	var count := maxi(1, ceili(elapsed / STEP - .00001))
	var dt := elapsed / count
	var old := b.position(_previous - b.age)
	for i in count:
		var t := _previous + (i + 1) * dt
		var lead := t - b.age
		var p := b.position(lead)
		var speed := b.speed(lead)
		var hits := b.bounces(lead)
		var grounded := b.grounded(lead)
		var travel := p - old
		var along := Vector3(travel.x, 0., travel.z)
		if hits > _hits or (grounded and not _ground):
			_touchdown = t
			# The forward difference already points up on the collision
			# sample. Use the incoming segment to recover the impact speed.
			var incoming := b.speed(lead - Ball.DT)
			_rate += Vector2(.32, -1.) * clampf(-incoming.y * 1.87, 2., 24.)
		elif speed.x * _speed.x + speed.z * _speed.z < 0. and speed.distance_to(_speed) > 2.:
			_rate += Vector2(-1., .28) * minf(20., speed.distance_to(_speed) * 1.4)
		if along.length_squared() > 1.e-12:
			_axis = along.normalized()
			var angle := travel.length() / Ball.RADIUS
			if not _ground:
				angle = along.length() * (.62 / Ball.RADIUS if b.mode >= Ball.BAT else .61)
			spin = Basis(Vector3.UP.cross(_axis), angle) * spin
			if _ground:
				_phase += angle
		_ground = grounded
		_hits = hits
		_speed = speed
		old = p
		_step(dt)
	_previous = age
	spin = spin.orthonormalized()
	# Independent log strains along travel and vertical, with the third
	# direction compensating for both. The determinant stays exactly one.
	var scale_xyz := Vector3(exp(_strain.x - .34 * _strain.y), exp(_strain.y - .34 * _strain.x),
		exp(-.66 * (_strain.x + _strain.y)))
	var frame := Basis(_axis, Vector3.UP, _axis.cross(Vector3.UP))
	shape = frame * Basis.from_scale(scale_xyz) * frame.transposed()


func _step(dt: float) -> void:
	var target := Vector2.ZERO
	if _ground:
		var roll := minf(1., _speed.length() / 7.5)
		target = Vector2(.018 + .025 * roll, -.035 - .043 * roll + .062 * roll * sin(2. * _phase))
	elif _speed.length_squared() > .01:
		var v := _speed.normalized()
		target = Vector2(.62 - v.y * v.y, v.y * v.y - .38) * minf(.15, _speed.length() * .011)
	_rate += ((target - _strain) * FREQUENCY * FREQUENCY - _rate * (2. * FREQUENCY * DAMPING)) * dt
	_strain = (_strain + _rate * dt).clamp(Vector2(-.42, -.42), Vector2(.28, .28))


func contact_offset(age: float, height: float, radius: float) -> float:
	# Briefly plant the compressed shell, then let the spring carry it up.
	var foot := shape.y.y * radius
	var gap := maxf(0., height - Ball.RADIUS)
	if _ground:
		return foot - height
	var lift := maxf(foot, height + (foot - Ball.RADIUS) * (1. - smoothstep(0., .44, gap)))
	return lerpf(foot, lift, smoothstep(.028, .104, age - _touchdown)) - height

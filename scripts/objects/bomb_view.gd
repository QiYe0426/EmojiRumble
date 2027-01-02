extends Node3D
## BombView's origin always tracks the authoritative centre. The deformation,
## spinning shell and handoff are visual offsets only. All warning cues use
## the original fuse age, never time since this view was created or reused.
const Game = preload("res://scripts/sim/match.gd")
const Cover = preload("res://scripts/sim/cover.gd")
const Pickup = preload("res://scripts/objects/pickup_view.gd")
const Spring = preload("res://scripts/objects/bomb_spring.gd")
const Burst = preload("res://scripts/objects/bomb_burst.gd")
const MODEL = preload("res://assets/items/bomb_live.scn")
const PAINT = preload("res://scripts/objects/bomb_paint.gdshader")

var _shell: MeshInstance3D
var _fuse: MeshInstance3D
var _char: MeshInstance3D
var _flame: MeshInstance3D
var _embers: MultiMesh
var _shadow: MeshInstance3D
var _digits: Array[MeshInstance3D] = []
var _digit: MeshInstance3D
var _heat := ShaderMaterial.new()
var _spring := Spring.new()
var _spin := Basis.IDENTITY


func _init() -> void:
	visible = false
	var art := MODEL.instantiate()
	add_child(art)
	_shell = art.get_node("Shell")
	_fuse = _shell.get_node("Socket")
	_char = _fuse.get_node("Char")
	_flame = art.get_node("Flame")
	_embers = art.get_node("Embers").multimesh
	_embers.instance_count = 7
	_shadow = art.get_node("Shadow")
	for i in 5:
		_digits.append(art.get_node("Digit" + str(i + 1)))
	_heat.shader = PAINT
	_shell.material_override = _heat
	_fuse.get_node("Cord").material_override = _heat
	_char.scale = Vector3.ONE * .033


# Integrate .68 -> 2.78 Hz with a growing duty cycle. The casing stays
# solid red for the last .34 seconds, rather than going dark on impact.
static func pulse(age: float) -> float:
	var t := clampf(age / Game.BOMB_FUSE, 0., 1.)
	var d := t * 5.
	var threshold := lerpf(.67, -.48, t)
	var beat := cos(TAU * d * (.68 + d * (.09 + .016 * d)))
	return maxf(smoothstep(threshold - .13, threshold + .13, beat), smoothstep(4.60, 4.66, d))


static func radius(age: float) -> float:
	return Pickup.BOMB_SIZE * (.985 + .027 * pulse(age))


static func grip_point(actor, age: float, origin: Vector3 = Vector3.INF) -> Vector3:
	var head: MeshInstance3D = actor.head
	var forward: Vector3 = actor.rig.global_basis.z.normalized()
	var right: Vector3 = actor.rig.global_basis.x.normalized()
	var extent := head.global_basis.transposed().y.length()
	var flinch := smoothstep(Game.BOMB_FUSE - .56, Game.BOMB_FUSE, age)
	var catch := .09 * sin(29. * age) * exp(-age * 5.)
	var lift := extent + radius(age) + .21 + catch + .05 * sin(age * 5.3) - .12 * flinch
	var center := head.global_position + Vector3.UP * lift + forward * .29 + right * (.025 * flinch * sin(47. * age))
	var cap := Cover.ceiling(actor.global_position, actor.global_position.y + 1.7)
	if actor.lifting or center.y + radius(age) > cap:
		center = head.global_position - forward * lift + Vector3.UP * .12
	if origin != Vector3.INF and age < .18:
		var t := smoothstep(0., .18, age)
		center = origin.lerp(center, t) + (.48 * right + .30 * forward) * sin(PI * t)
	return center


func _toward(cam: Camera3D) -> Basis:
	var v := cam.global_position - global_position
	if v.length_squared() < .0001 or absf(v.normalized().y) > .999:
		return cam.global_basis
	return Basis.looking_at(v, Vector3.UP, true)


func show_held(actor, age: float, cam: Camera3D, origin: Vector3 = Vector3.INF) -> void:
	visible = true
	_shadow.visible = false
	global_position = grip_point(actor, age, origin)
	var eye := _toward(cam)
	var flinch := smoothstep(Game.BOMB_FUSE - .58, Game.BOMB_FUSE, age)
	var load := .18 * exp(-8. * age) * cos(age * 31.) + .12 * exp(-pow((age - .18) / .05, 2.))
	var sy := 1. - load + .026 * sin(age * 5.3) + .104 * flinch * sin(age * 19.)
	var sx := 1. / sqrt(sy)
	_spin = eye * Basis(Vector3.BACK, .10 * cos(age * 5.3) + .12 * load)
	_shell.position = Vector3.ZERO
	_shell.basis = Basis.from_scale(Vector3(sx, sy, sx)) * _spin * radius(age)
	_burn(cam, eye, age, -INF)


func show_projectile(b: Game.Bomb, cam: Camera3D, lead: float = 0., release_origin: Vector3 = Vector3.INF) -> void:
	visible = true
	var age := clampf(b.age + lead, b.thrown_at, Game.BOMB_FUSE)
	var center := b.position(lead)
	global_position = center
	var floor_y := Cover.floor_at(center, center.y - Game.BOMB_RADIUS + .06, Game.BOMB_RADIUS)
	var height := maxf(0., center.y - floor_y)
	var eye := _toward(cam)
	_spring.sample(b, age, eye)
	_spin = _spring.spin
	_shell.basis = _spring.shape * _spin * radius(age)
	_shell.position = Vector3.UP * _spring.contact_offset(age, height, radius(age))
	var elapsed := age - b.thrown_at
	if release_origin != Vector3.INF and elapsed < .085 and b.mode < Game.Bomb.BAT:
		_shell.position += (release_origin - b.point(0.)) * (1. - smoothstep(0., .085, elapsed))
	_burn(cam, eye, age, floor_y - center.y)
	# Keep a soft contact shadow on the floor, not on a plane in midair.
	var normal := Vector3.UP
	if floor_y < Game.level(center) + .08:
		var dx := Vector3.RIGHT * .08
		var dz := Vector3.BACK * .08
		normal = Vector3(Game.level(center - dx) - Game.level(center + dx), .16,
			Game.level(center - dz) - Game.level(center + dz)).normalized()
	_shadow.visible = true
	_shadow.position = Vector3.UP * (floor_y + .035 - center.y)
	_shadow.basis = Basis(Quaternion(Vector3.UP, normal)) * lerpf(.711, .21, smoothstep(.45, 3.4, height))


func _burn(cam: Camera3D, eye: Basis, age: float, floor_y: float) -> void:
	var u := clampf(1. - age / Game.BOMB_FUSE, 0., 1.)
	_heat.set_shader_parameter("heat", pulse(age))
	_heat.set_shader_parameter("cord_left", u)
	# Match the plait's parameterization in bomb_paint.gdshader. The socket
	# retracts under load when the cap rolls against the floor.
	_char.position = Vector3(.208 * u * u * (2.2 - 1.2 * u), .565 + .351 * u - .185 * u * u * u, .022 * sin(PI * u))
	var tip := _shell.basis * _fuse.basis * _char.position
	var axis := _shell.basis * _fuse.basis.y
	var press := clampf((floor_y + .096 - _shell.position.y - tip.y) / maxf(.26, -axis.y), 0., .44)
	_fuse.position = -_fuse.basis.y * press
	var spark := _shell.transform * (_fuse.transform * _char.position)
	var amp := minf(1. + .18 * sin(age * 55.) + .16 * sin(age * 37.), maxf(0., (spark.y - floor_y) * 4.7))
	_flame.transform = Transform3D(eye * Basis(Vector3.BACK, age * 8.) * maxf(.0001, amp), spark)
	for i in 7:
		var t := fposmod(age * (2.9 + .26 * (i % 3)) + i * .381, 1.)
		var az := TAU * i / 7. + .51 * sin(age * 4. + i)
		var dir := eye * Vector3(cos(az), sin(az), .27 * sin(i * 4.))
		var p := spark + dir * (.055 + .222 * t) - Vector3.UP * .055 * t * t
		var size := Vector3(.052, .016, .016) * maxf(.0001, sin(PI * t))
		p.y = maxf(p.y, floor_y + size.x + .006)
		_embers.set_instance_transform(i, Transform3D(eye * Basis(Vector3.BACK, az) * Basis.from_scale(size), p))
	# A depth-tested counter independent of the rotating shell. Keep it
	# legible at range, but never reveal a bomb through walls.
	var left := clampi(ceili(Game.BOMB_FUSE - age - .00001), 1, 5)
	if _digit != _digits[left - 1]:
		if _digit:
			_digit.hide()
		_digit = _digits[left - 1]
		_digit.show()
	var frac := fposmod(age + .00001, 1.)
	var jump := smoothstep(-.03, .046, frac) * (1. - smoothstep(.046, .26, frac))
	var distance := cam.global_position.distance_to(global_position)
	var scale_by := clampf(distance * .078, 1.17, 2.12) * (1. + .182 * jump + .17 * smoothstep(2.92, 4.98, age))
	_digit.position = _shell.position + eye.y * (.84 + .212 * scale_by + .077 * jump) + eye.z * .20
	_digit.basis = eye * scale_by


static func explode(parent: Node3D, at: Vector3, cam: Camera3D) -> void:
	# The pool belongs to this match's impact node, not to global state.
	var pool := parent.get_node_or_null("BombBursts")
	if not pool:
		pool = Node3D.new()
		pool.name = "BombBursts"
		parent.add_child(pool)
	var blast: Burst
	for child: Burst in pool.get_children():
		if not child.visible:
			blast = child
			break
	if not blast:
		blast = Burst.new()
		pool.add_child(blast)
	blast.play(at, cam, Cover.floor_at(at, at.y + .01, Game.BOMB_RADIUS))


# A single explosion may hit all six fighters. Let its open-centred
# silhouette replace overlapping opaque punch flashes on the impact frame.
static func covers_hit(parent: Node3D, at: Vector3, radius: float) -> bool:
	var pool := parent.get_node_or_null("BombBursts")
	if pool:
		for blast: Burst in pool.get_children():
			if blast.visible and blast.age < .08 and blast.global_position.distance_squared_to(at) <= radius * radius:
				return true
	return false


static func tick_bursts(parent: Node3D, dt: float) -> void:
	var pool := parent.get_node_or_null("BombBursts")
	if pool and dt > 0.:
		for blast: Burst in pool.get_children():
			if blast.visible:
				blast.advance(dt)


static func clear_bursts(parent: Node3D) -> void:
	var pool := parent.get_node_or_null("BombBursts")
	if pool:
		for blast: Burst in pool.get_children():
			blast.hide()

extends Node3D
## Short, open-centred blast. The match presentation clock advances the
## pressure waves and debris together, including when solo play pauses.
const ART = preload("res://assets/items/bomb_burst.scn")
const LIFE := 1.03
var age := 0.
var camera: Camera3D
var _rings: Array[MeshInstance3D] = []
var _crown: MeshInstance3D
var _lines: MultiMesh
var _stars: Array[MultiMesh] = []
var _clearance := 0.


func _init() -> void:
	var art := ART.instantiate()
	add_child(art)
	_rings.assign([art.get_node("Pressure0"), art.get_node("Pressure1")])
	_crown = art.get_node("HollowBurst")
	_lines = art.get_node("Lines").multimesh
	_lines.instance_count = 13
	_stars.assign([art.get_node("Amber").multimesh, art.get_node("Scarlet").multimesh])
	_stars[0].instance_count = 7
	_stars[1].instance_count = 6


func play(at: Vector3, cam: Camera3D, floor_y: float) -> void:
	global_position = at
	camera = cam
	_clearance = maxf(0., at.y - floor_y)
	age = 0.
	visible = true
	advance(0.)


func advance(dt: float) -> void:
	age += dt
	if age >= LIFE or not is_instance_valid(camera):
		visible = false
		return
	var eye := camera.global_basis
	var pulse := minf(age / .39, 1.)
	var spread := .45 + .876 * pulse * (2. - pulse)
	var rise := maxf(.59 * smoothstep(0., .255, age), .91 * spread - _clearance + .014)
	_crown.visible = pulse < 1.
	_crown.transform = Transform3D(eye * Basis(Vector3.BACK, .21 + age * .77)
		* Basis.from_scale(Vector3(1., .832, 1.) * spread), Vector3.UP * rise)
	for i in 2:
		var t := clampf((age - .069 * i) / .45, 0., 1.)
		var radius := (.32 + 1.47 * t * (2. - t)) * (1. - .18 * i)
		var ring := _rings[i]
		ring.visible = t > 0. and t < 1.
		ring.position.y = maxf(.09 - _clearance, -.36) + t * .132 + .04 * i
		ring.scale = Vector3(radius, maxf(.001, 1. - smoothstep(.56, 1., t)), radius)
	# Three instanced draws for the radial slashes and alternating star colours.
	for i in 13:
		var az := TAU * i / 13. - .217
		var dir := eye * Vector3(cos(az), sin(az) * .78 + .29, .32 * sin(i * 5.))
		var elapsed := age - .017 * (i % 3)
		var u := clampf(elapsed / .431, 0., 1.)
		var line := dir * (.69 + 1.25 * u * (2. - u)) + Vector3.UP * .46
		var size := Vector3(.301, .052, .047) * maxf(.0001, sin(PI * pow(u, .76)))
		line.y = maxf(line.y, .023 + size.x - _clearance)
		_lines.set_instance_transform(i, Transform3D(eye * Basis(Vector3.BACK, az) * Basis.from_scale(size), line))
		var v := clampf(elapsed / (.68 + .15 * (i % 3)), 0., 1.)
		var spark := dir * (.4 + 1.48 * v * (2. - v)) + Vector3.UP * (.46 + 1.83 * v - 2.67 * v * v)
		var r := maxf(.0001, (.089 + .031 * (i % 3)) * sin(PI * pow(v, .608)))
		spark.y = maxf(spark.y, r + .04 - _clearance)
		_stars[i % 2].set_instance_transform(i >> 1, Transform3D(eye * Basis(Vector3.BACK, az + v * 5.19) * r, spark))

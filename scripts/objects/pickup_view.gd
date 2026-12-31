extends Node3D
## Floating collectibles. The static meshes also work as props and projectiles.

const BOMB_CENTER := Vector3(-.06,-.09,0.)
const BOMB_SIZE := .438
const FUSE_TIP := Vector3(.39,.43,.02)-BOMB_CENTER
const COLORS := [Color("#ff8437"), Color("#ffda23"), Color("#ff4265"), Color("#58d6ff")]
static var _fuse: ArrayMesh
static var _icons: Dictionary = {}
static var _rings: Dictionary = {}
static var _spark: ArrayMesh

var _model: Node3D
var _stars: Array[MeshInstance3D] = []
var _phase := 0.0
var kind_id := -1
var _billboard := Basis.IDENTITY


static func tint(kind: int) -> Color:
	return COLORS[kind]


## All models are roughly one unit across, centered on the origin, facing +Z.
static func make_icon(kind: int) -> Node3D:
	if not _icons.has(kind):
		var parts := Parts.new()
		match kind:
			0: _bomb(parts)
			1: _bolt(parts)
			2: _heart(parts)
			3: _hammer(parts)
		_icons[kind] = parts.finish()
	var model := MeshInstance3D.new()
	model.mesh = _icons[kind]
	return model


func setup(kind: int, floor_normal: Vector3 = Vector3.UP) -> void:
	kind_id = kind
	for child in get_children():
		child.queue_free()
	_stars.clear()
	_phase = fposmod(float(get_instance_id() % 71) * 1.73, TAU)
	_model = make_icon(kind)
	add_child(_model)

	if not _rings.has(kind):
		_rings[kind] = _make_ring(tint(kind))
	var ring := MeshInstance3D.new()
	ring.mesh = _rings[kind]
	ring.quaternion = Quaternion(Vector3.UP, floor_normal.normalized())
	ring.position = floor_normal * 0.062
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	if not _spark:
		var parts := Parts.new()
		parts.star(Vector3.ZERO, 1.0, 4, Color("#fff8bc"))
		_spark = parts.finish(true)
	for i in 3:
		var spark := MeshInstance3D.new()
		spark.mesh = _spark
		spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spark.rotation.x = -0.6
		add_child(spark)
		_stars.append(spark)
	_process(0.0)


func face_camera(cam: Camera3D) -> void:
	if _model:
		var toward := cam.global_position - _model.global_position
		if absf(toward.normalized().y) < 0.9999:
			_billboard = Basis.looking_at(toward,Vector3.UP,true)

func _process(delta: float) -> void:
	if not _model:
		return
	_phase += delta * 2.7
	_model.position.y = 0.98 + 0.09 * sin(_phase)
	_model.basis = _billboard * Basis.from_euler(Vector3(0.04 * sin(_phase), 0.27 * sin(_phase * 0.81), 0.065 * cos(_phase)))
	for i in _stars.size():
		var a := _phase * 1.65 + 2.1 * i
		var size := 0.001 + 0.096 * pow(0.5 + 0.5 * sin(a), 2.0)
		_stars[i].basis = _billboard.scaled_local(Vector3(size * 0.72,size,size))
		_stars[i].position = Vector3(cos(a * 0.21 + i) * 0.66, 0.76 - 0.29 * cos(a), sin(a * 0.21 + i) * 0.56)


static func _make_ring(color: Color) -> ArrayMesh:
	var parts := Parts.new()
	var white := Color(color.lerp(Color.WHITE, 0.72), 0.96)
	for i in 48:
		var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 48.0)
		var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 1) / 48.0)
		parts.tri(Vector3.ZERO, a * 0.44, b * 0.44, Color(color, 0.26), Vector3.UP)
		parts.quad(a * 0.44, b * 0.44, b * 0.51, a * 0.51, white, Vector3.UP)
		parts.quad(a * 0.51, b * 0.51, b * 0.57, a * 0.57, Color(color, 0.86), Vector3.UP)
		if i % 12 < 8:
			parts.quad(a * 0.61, b * 0.61, b * 0.63, a * 0.63, white, Vector3.UP)
	return parts.finish(true)


static func _bomb(parts: Parts) -> void:
	var center := BOMB_CENTER
	parts.ellipsoid(center, Vector3.ONE * BOMB_SIZE, Color("#263052"), 0.0, 28)
	parts.ellipsoid(Vector3(-0.28, 0.139, 0.296), Vector3(0.116, 0.054, 0.026), Color("#b6cdea"), 0.76)
	parts.ellipsoid(Vector3(-0.378, 0.018, 0.289), Vector3(0.034, 0.032, 0.022), Color("#e4fbff"))
	_bomb_fuse(parts,center)


static func make_fuse() -> MeshInstance3D:
	# The live fuse pivots about the ball centre, independent of rolling.
	if not _fuse:
		var parts := Parts.new()
		_bomb_fuse(parts, Vector3.ZERO)
		_fuse = parts.finish()
	var model := MeshInstance3D.new()
	model.mesh = _fuse
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return model


static func _bomb_fuse(parts: Parts, center: Vector3) -> void:
	var direction := Vector3(0.48, 0.88, 0.0)
	parts.rod(center + direction * 0.385, center + direction * 0.495, 0.14, Color("#586585"))
	parts.rod(center + direction * 0.476, center + direction * 0.516, 0.138, Color("#ffb42e"))
	var p := center + direction * 0.50
	var q := center + Vector3(0.24, 0.533, 0.0)-BOMB_CENTER
	var end := center + FUSE_TIP
	var a := p
	for step in range(1, 5):
		var t := 0.25 * step
		var b := p.lerp(q, t).lerp(q.lerp(end, t), t)
		parts.rod(a, b, 0.034, Color("#ffe4aa"))
		parts.ellipsoid(b, Vector3.ONE * 0.034, Color("#ffe4aa"))
		a = b
	parts.star(end, 0.187, 7, Color("#ff6114"), 0.48)
	parts.star(end + Vector3.BACK * 0.015, 0.122, 7, Color("#ffed25"), 0.48)
	parts.ellipsoid(end + Vector3.BACK * 0.023, Vector3.ONE * 0.047, Color("#fff8bd"))


static func _bolt(parts: Parts) -> void:
	# Paired outlines give the lightning a thick amber edge and a cut bevel.
	var outer := PackedVector2Array([
		Vector2(-0.445, -0.083), Vector2(0.018, 0.56), Vector2(0.387, 0.56),
		Vector2(0.111, 0.095), Vector2(0.438, 0.095), Vector2(-0.31, -0.58), Vector2(-0.10, -0.083)
	])
	var inner := PackedVector2Array([
		Vector2(-0.345, -0.032), Vector2(0.047, 0.508), Vector2(0.295, 0.508),
		Vector2(0.020, 0.043), Vector2(0.311, 0.043), Vector2(-0.168, -0.384), Vector2(-0.021, -0.032)
	])
	parts.face(inner, 0.112, Color("#ffdf12"))
	parts.face(outer, -0.10, Color("#ffb018"))
	for i in outer.size():
		var j := (i + 1) % outer.size()
		var a := Vector3(outer[i].x, outer[i].y, 0.06)
		var b := Vector3(outer[j].x, outer[j].y, 0.06)
		var c := Vector3(inner[j].x, inner[j].y, 0.112)
		var d := Vector3(inner[i].x, inner[i].y, 0.112)
		var normal := Vector3.BACK.cross(b - a).normalized()
		var shade := Color("#fff592") if normal.y > -0.1 else Color("#ff9b03")
		parts.quad(a, b, c, d, shade, Vector3.BACK)
		parts.quad(a, b, b + Vector3.FORWARD * 0.16, a + Vector3.FORWARD * 0.16, Color("#d47403"), normal)
	parts.tri(Vector3(0.054, 0.485, 0.114), Vector3(0.136, 0.485, 0.114), Vector3(-0.23, 0.074, 0.114), Color("#fff7ae"), Vector3.BACK)


static func _heart_point(t: float, a: float) -> Vector3:
	var s := sin(t)
	var x := (0.505 * s * s + 0.043) * s
	var y := 0.033 * (13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t) + 2.5)
	var blend := sin(a) * sin(a) * 0.86
	x = lerpf(x, 0.533 * s, blend)
	y = lerpf(y, 0.33 * cos(t), blend)
	return Vector3(x * cos(a), y * cos(a), 0.285 * sin(a))


static func _heart(parts: Parts) -> void:
	# A closed, inflated heart profile with a continuous glossy front.
	const SEGMENTS := 44
	const RINGS := 16
	var grid := PackedVector3Array()
	for j in RINGS + 1:
		for i in SEGMENTS:
			grid.append(_heart_point(TAU * i / SEGMENTS, PI * (float(j) / RINGS - 0.5)))
	for j in RINGS + 1:
		for i in SEGMENTS:
			var k := i + SEGMENTS * j
			var p := grid[k]
			var n := Vector3.BACK if j == RINGS else Vector3.FORWARD
			if j > 0 and j < RINGS:
				var across := grid[j * SEGMENTS + (i + 1) % SEGMENTS] - grid[j * SEGMENTS + (i + SEGMENTS - 1) % SEGMENTS]
				n = (grid[k + SEGMENTS] - grid[k - SEGMENTS]).cross(across).normalized()
			var color := Color("#dd0935").lerp(Color("#ff3a57"), clampf(p.y + 0.65, 0.0, 1.0))
			parts.vertex(p, n, color)
			if j < RINGS:
				var l := j * SEGMENTS + (i + 1) % SEGMENTS
				if j > 0:
					parts.indices.append_array([k, l, k + SEGMENTS])
				if j < RINGS - 1:
					parts.indices.append_array([l, l + SEGMENTS, k + SEGMENTS])
	parts.ellipsoid(Vector3(-0.305, 0.305, 0.206), Vector3(0.103, 0.046, 0.019), Color("#fff2ec"), 0.60)
	parts.ellipsoid(Vector3(-0.403, 0.195, 0.156), Vector3(0.031, 0.038, 0.022), Color("#ffb7c5"))


static func _hammer(parts: Parts) -> void:
	parts.rod(Vector3(0.0, -0.60, 0.0), Vector3(0.0, 0.23, 0.0), 0.089, Color("#bd592a"))
	parts.rod(Vector3(0.0, -0.59, 0.0), Vector3(0.0, -0.236, 0.0), 0.105, Color("#80361f"))
	for y: float in [-0.60, -0.26, 0.085]:
		parts.rod(Vector3(0.0, y, 0.0), Vector3(0.0, y + 0.061, 0.0), 0.112, Color("#ffb22d"))
	var silver := Color("#d6edff")
	var steel := Color("#6b85a6")
	var dark := Color("#35405f")
	var cap := Color("#f3faff")
	# A chamfered steel head with brass rivets and silver striking faces.
	var widths := [-0.434, -0.392, -0.268, -0.226, 0.226, 0.268, 0.392, 0.434]
	var sizes := [0.141, 0.18, 0.18, 0.15, 0.15, 0.18, 0.18, 0.141]
	var colors := [cap, silver, steel, dark, steel, silver, cap]
	var last := PackedVector3Array()
	for i in widths.size():
		var loop := PackedVector3Array()
		for j in 8:
			var angle := TAU * (j + 0.5) / 8.0
			loop.append(Vector3(widths[i], 0.29 + cos(angle) * sizes[i], sin(angle) * sizes[i]))
		for j in 8:
			var k := (j + 1) % 8
			if i == 0 or i == widths.size() - 1:
				parts.tri(Vector3(widths[i], 0.29, 0.0), loop[j], loop[k], silver, Vector3.RIGHT * widths[i])
			if i > 0:
				var outward := (loop[j] + loop[k]) / 2.0 - Vector3(widths[i], 0.29, 0.0)
				parts.quad(last[j], last[k], loop[k], loop[j], colors[i - 1], outward)
		last = loop
	parts.rod(Vector3(0.0, 0.29, -0.158), Vector3(0.0, 0.29, 0.158), 0.093, Color("#ffb32c"))
	var tilt := Basis(Vector3.BACK, -0.645) * Basis(Vector3.UP, -0.32) * Basis(Vector3.RIGHT, -0.16)
	for i in parts.positions.size():
		parts.positions[i] = tilt * parts.positions[i]
		parts.normals[i] = tilt * parts.normals[i]


## Bake all pieces of each icon into one indexed surface at first use.
class Parts:
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	func vertex(p: Vector3, normal: Vector3, color: Color) -> void:
		positions.append(p)
		normals.append(normal)
		colors.append(color)

	func tri(a: Vector3, b: Vector3, c: Vector3, color: Color, outward: Vector3) -> void:
		var n := (c - a).cross(b - a).normalized()
		var start := positions.size()
		if n.dot(outward) < 0.0:
			n = -n
			indices.append_array([start, start + 2, start + 1])
		else:
			indices.append_array([start, start + 1, start + 2])
		vertex(a, n, color)
		vertex(b, n, color)
		vertex(c, n, color)

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, outward: Vector3) -> void:
		tri(a, b, c, color, outward)
		tri(a, c, d, color, outward)

	func face(path: PackedVector2Array, z: float, color: Color) -> void:
		var order := Geometry2D.triangulate_polygon(path)
		for i in range(0, order.size(), 3):
			var a := path[order[i]]
			var b := path[order[i + 1]]
			var c := path[order[i + 2]]
			tri(Vector3(a.x, a.y, z), Vector3(b.x, b.y, z), Vector3(c.x, c.y, z), color, Vector3.BACK * z)

	func star(center: Vector3, radius: float, count: int, color: Color, inset := 0.29) -> void:
		var a := center + Vector3.UP * radius
		for i in range(1, count * 2 + 1):
			var r := radius if i % 2 == 0 else radius * inset
			var b := center + Vector3.UP.rotated(Vector3.BACK, PI * i / count) * r
			tri(center, a, b, color, Vector3.BACK)
			a = b

	func ellipsoid(center: Vector3, radii: Vector3, color: Color, roll := 0.0, segments := 12) -> void:
		var ball := SphereMesh.new()
		ball.radial_segments = segments
		ball.rings = roundi(segments * 0.55)
		append_primitive(ball, center, Basis(Vector3.BACK, roll) * Basis.from_scale(radii * 2.0), color)

	func rod(a: Vector3, b: Vector3, radius: float, color: Color) -> void:
		var cylinder := CylinderMesh.new()
		cylinder.radial_segments = 14
		cylinder.rings = 0
		cylinder.top_radius = radius
		cylinder.bottom_radius = radius
		cylinder.height = a.distance_to(b)
		append_primitive(cylinder, a.lerp(b, 0.5), Basis(Quaternion(Vector3.UP, (b - a).normalized())), color)

	func append_primitive(mesh: PrimitiveMesh, pos: Vector3, basis: Basis, color: Color) -> void:
		var arrays := mesh.get_mesh_arrays()
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var normal_basis := basis.inverse().transposed()
		var start := positions.size()
		for i in points.size():
			vertex(pos + basis * points[i], (normal_basis * ns[i]).normalized(), color)
		for i: int in arrays[Mesh.ARRAY_INDEX]:
			indices.append(start + i)

	func finish(glow := false) -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = positions
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.roughness = 0.31
		if glow:
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mesh.surface_set_material(0, mat)
		return mesh

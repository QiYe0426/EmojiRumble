extends Node3D
## Collidable scenery visuals. Bounds come from scripts/sim/fort_geo.gd.
const Geo = preload("res://scripts/sim/fort_geo.gd")
const BRIDGE := Geo.BRIDGE
const CRATES := Geo.CRATES
const PETALS := Geo.PETALS
const BLOCKS := Geo.BLOCKS

const CREAM := Color("fff5d9")
const LEMON := Color("ffd25c")
const DECK := Basis(Vector3.RIGHT,Vector3.FORWARD,Vector3.UP)

var parts: Array[Node3D] = []
var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()
var _face := Transform3D.IDENTITY
var _paint := ShaderMaterial.new()
var _faded := ShaderMaterial.new()
var _outlines: Array[MeshInstance3D] = []
var _fade := PackedFloat32Array()
var _hold := PackedFloat32Array()


func _ready() -> void:
	_paint.shader = preload("res://scripts/world/landmark_paint.gdshader")
	# One outline for the whole opaque shell keeps overlapping seams
	# from showing through each other in the GL compatibility renderer.
	_faded.shader = Shader.new()
	_faded.shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;
uniform float fade = 0.0;
void fragment() {
	vec2 tile = UV*vec2(3.,2.);
	vec2 p = fract(tile);
	vec2 edge = min(p,vec2(1.)-p)/max(fwidth(tile),vec2(.00001));
	float wire = 1.-smoothstep(.7,1.5,min(edge.x,edge.y));
	ALBEDO = mix(vec3(.09,.33,.46),vec3(.84,.98,1.),wire);
	ALPHA = mix(.058,.42,wire)*fade;
}
"""
	# A soft contact shadow under the flat-bottomed pieces survives low
	# directional-shadow resolution. It follows the same visibility as its box.
	var cushion := ShaderMaterial.new()
	cushion.shader = Shader.new()
	cushion.shader.code = """
shader_type spatial;
render_mode unshaded, depth_draw_never;
varying vec2 local;
varying vec2 half_size;
void vertex() { local = VERTEX.xz; half_size = abs(local); }
void fragment() {
	vec2 edge = abs(local)-half_size+vec2(.97);
	float r = length(max(edge,vec2(0.)))+min(max(edge.x,edge.y),0.)-.31;
	ALBEDO = vec3(.095,.177,.333);
	ALPHA = .32*(1.-smoothstep(-.13,.61,r));
}
"""
	var cache := {}
	_fade.resize(BLOCKS.size())
	_hold.resize(BLOCKS.size())
	for i in BLOCKS.size():
		var bounds: AABB = BLOCKS[i]
		var part := MeshInstance3D.new()
		part.position = bounds.get_center()
		part.name = "Obstacle_%02d" % i
		add_child(part)
		parts.append(part)
		# Reuse identical shells. Occlusion fades are independent per obstacle.
		var variant := 0 if i in CRATES else i
		if i == 1 or i == 2:
			variant = 1
		elif i == 10:
			variant = 9
		var key := [variant,bounds.size]
		if not cache.has(key):
			_build(variant, bounds.size)
			cache[key] = _bake()
		part.mesh = cache[key]
		part.material_override = _paint.duplicate()
		var border := ShaderMaterial.new()
		border.shader = preload("res://scripts/world/landmark_ink.gdshader")
		border.set_shader_parameter("ink", _edge_color(i))
		part.material_overlay = border
		if is_zero_approx(bounds.position.y):
			var shade := MeshInstance3D.new()
			var plane := PlaneMesh.new()
			plane.size = Vector2(bounds.size.x,bounds.size.z)+Vector2.ONE*1.32
			shade.mesh = plane
			shade.material_override = cushion
			shade.position.y = -.5*bounds.size.y+.009
			shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			part.add_child(shade)
		var outline := BoxMesh.new()
		outline.size = bounds.size - Vector3(.014,.03,.014)
		var wire := MeshInstance3D.new()
		wire.mesh = outline
		wire.position = part.position
		wire.material_override = _faded.duplicate()
		wire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wire.visible=false
		add_child(wire)
		_outlines.append(wire)


func _edge_color(i: int) -> Color:
	if i in CRATES:
		return Color("a44754") if i in [1,2] else Color("a35736")
	if i == BRIDGE:
		return Color("a04940")
	if i in PETALS:
		return Color("654993")
	return Color("1b6179")


func set_obscured(index:int, obscured:bool, dt:float, snap:bool) -> void:
	# Hold briefly after the sightline clears so grazing a corner cannot
	# flash a large opaque crate in and out on consecutive frames.
	_hold[index]=.085 if obscured else (0. if snap else maxf(0.,_hold[index]-dt))
	var goal:=1. if _hold[index]>0. else 0.
	var amount:=goal if snap else move_toward(_fade[index],goal,dt*(10. if goal>0. else 6.))
	if amount==_fade[index]:
		return
	_fade[index]=amount
	var eased:=smoothstep(0.,1.,amount)
	var part := parts[index] as MeshInstance3D
	var wire:=_outlines[index]
	part.visible=amount<1.
	wire.visible=amount>0.
	(part.material_override as ShaderMaterial).set_shader_parameter("fade",eased)
	(part.material_overlay as ShaderMaterial).set_shader_parameter("fade",eased)
	(wire.material_override as ShaderMaterial).set_shader_parameter("fade",eased)


func _build(i: int, size: Vector3) -> void:
	if i in CRATES:
		_vault(size, i == 1)
	elif i == 3:
		_club(size)
	elif i == 4 or i == 5:
		_rail(size)
	elif i == BRIDGE:
		_span(size)
	elif i in PETALS:
		_blossom(size)
	else:
		_pier(size)


# _face maps XY to the face, Z to its outward normal. Keep embossing
# inside the collision plane and round only the shoulders of each volume.
func _wall(size: Vector3, side: int) -> void:
	var basis := Basis(Vector3.UP, side * PI * .5)
	var depth := size.z if side % 2 == 0 else size.x
	_face = Transform3D(basis, basis.z * depth * .5)


func _course(size: Vector3, start: float, end: float, inset: float, corner: float,
		bevel: float, low: Color, high: Color) -> void:
	_face = Transform3D(DECK, Vector3.DOWN * size.y * .5)
	_pad(Vector2.ZERO, Vector2(size.x, size.z) - Vector2.ONE * 2. * inset,
		start, end, corner, bevel, low, high)


func _vault(size: Vector3, stacked: bool) -> void:
	var low := Color("e15556" if stacked else "ec833b")
	var high := Color("ff966b" if stacked else "ffbe62")
	var seam := Color("c84150" if stacked else "c75927")
	_course(size, 0., .32, 0., .31, .14, seam, low)
	_course(size, .22, 2.32, .022, .31, .18, low, high)
	_course(size, 2.12, 2.48, 0., .33, .115, Color("ffcb8c"), CREAM)
	_course(size, 2.38, 2.593, .102, .30, .105, low, high)
	# The same cue reads sideways or from a player's jump overhead.
	for side in 5:
		if side == 4:
			_face = Transform3D(DECK, Vector3.UP * size.y * .5)
		else:
			_wall(size, side)
		var depth := -.012 if side < 4 else .0
		var y := -.07 if side < 4 else 0.
		for k in (2 if stacked else 1):
			var anchor := Vector2(0., y + (.35 - .70 * k if stacked else 0.))
			var rise := .924 if stacked else 1.12
			if side < 4:
				_chevron(anchor - Vector2(0., .065), rise, depth - .006, low.lerp(seam, .46))
			_chevron(anchor, rise, depth, CREAM)


func _chevron(anchor: Vector2, scale_factor: float, depth: float, ink: Color) -> void:
	_stamp([Vector2(-.77, .035), Vector2(0., .56), Vector2(.77, .035),
			Vector2(.51, -.33), Vector2(0., .03), Vector2(-.51, -.33)],
			anchor, scale_factor, depth, ink, .19)


func _crown(anchor: Vector2, r: float, depth: float, ink: Color) -> void:
	_stamp([Vector2(-.84, -.59), Vector2(-1.09, .65), Vector2(-.41, .13), Vector2(0., .92),
			Vector2(.41, .13), Vector2(1.09, .65), Vector2(.84, -.59)],
			anchor, r, depth, ink, .267)


func _club(size: Vector3) -> void:
	# A flat roof, wraparound belt and recessed portholes.
	_course(size, 0., .52, 0., .56, .18, Color("16668b"), Color("3499a7"))
	_course(size, .30, 3.86, .115, .51, .23, Color("137f9c"), Color("29c5b6"))
	_course(size, .91, 1.14, .065, .54, .069, Color("65d5ca"), Color("8de3d2"))
	_course(size, 3.31, 3.64, .044, .53, .13, Color("f69343"), LEMON)
	_course(size, 3.55, 4.224, 0., .61, .24, Color("ffc996"), CREAM)
	_face = Transform3D(DECK, Vector3.UP * size.y * .5)
	_pad(Vector2.ZERO, Vector2(size.x, size.z) - Vector2(.91, .91), -.087, -.015,
			.64, .039, Color("178398"), Color("33c7c0"))
	_crown(Vector2(-.27, -.12), 1.43, -.008, Color("1793a0"))
	_crown(Vector2(-.27, .0), 1.43, .0, LEMON)
	for side in 4:
		_wall(size, side)
		var pitch := 1.99 if side % 2 == 0 else 2.4
		for x in [-pitch, pitch]:
			var p := Vector2(x, .13)
			_pad(p, Vector2(1.37, 1.37), -.15, -.041, .68, .054, Color("d8d997"), CREAM)
			_puff(p, .549, -.05, -.009, Color("267fa4"), Color("215288"))
			_stamp([Vector2(-.41, .09), Vector2(-.025, .5), Vector2(.2, .28), Vector2(-.21, -.13)],
				p, .88, .0, Color("71cedf"), .165)
			_stamp([Vector2(.033, .35), Vector2(.184, .508), Vector2(.294, .398), Vector2(.143, .241)],
				p+Vector2(.125, -.125), .84, .0, Color("adf1fc"), .089)
		_crown(Vector2(.0, .07), .82, -.103, Color("167f96"))
		_crown(Vector2(.0, .15), .82, -.092, LEMON)


func _rail(size: Vector3) -> void:
	_course(size, .0, .26, .0, .24, .095, Color("197e92"), Color("39c3bb"))
	_course(size, .22, 1.64, .058, .22, .16, Color("1e989e"), Color("68dac5"))
	_course(size, 1.51, 1.85, .0, .27, .15, Color("ffd8a2"), CREAM)
	for side in [1, 3]:
		_wall(size, side)
		for j in 3:
			var x := (j-1) * .55
			_stamp([Vector2(.0, -.38), Vector2(.4, .38), Vector2(.0, .38), Vector2(-.4, -.38)],
					Vector2(x, -.018), .85, -.05, Color("abf0d8"), .14)


func _span(size: Vector3) -> void:
	_course(size, .0, .38, .04, .20, .115, Color("b45244"), Color("f17648"))
	_face = Transform3D(DECK, Vector3.DOWN * size.y * .5)
	# The ramp terminates 4 cm below the deck. Carry a continuous strip
	# under the rolled ends so grass cannot show between their radii.
	_pad(Vector2.ZERO,Vector2(size.x-.033,size.z),.18,size.y-.024,.094,.039,
			Color("d85a49"),Color("f89450"))
	var step := size.z / 13.
	for i in 13:
		var color := Color("efb876" if i % 2 == 0 else "f4c589")
		_pad(Vector2(0., step * (i-6)), Vector2(2.746, step-.008),
			.24, size.y, .14, .106, Color("e47c45"), color)
	for s in [-1., 1.]:
		_pad(Vector2(s*1.48, 0.), Vector2(.31, size.z),
			.056, size.y-.008, .112, .08, Color("da5246"), Color("ff7863"))
		for j in 3:
			_pad(Vector2(s*1.48, (j-1)*4.85), Vector2(.34, .56),
					.041, size.y, .10, .087, Color("ffd59e"), CREAM)


func _pier(size: Vector3) -> void:
	_course(size, .0, .74, .0, .28, .19, Color("167095"), Color("269ca9"))
	_course(size, .45, 3.19, .111, .26, .19, Color("32acab"), Color("70ddcb"))
	_course(size, 2.44, 2.75, .075, .28, .13, Color("f2954d"), LEMON)
	_course(size, 2.67, size.y, .0, .31, .18, Color("ffdaa2"), CREAM)
	for side in [0, 2]:
		_wall(size, side)
		for j in 3:
			_pad(Vector2((j-1)*.62, -.08), Vector2(.31, .92), -.18, -.047, .15, .058,
					Color("238a9a"), Color("3ea3a7"))


func _blossom(size: Vector3) -> void:
	_course(size, .0, .49, .0, .31, .18, Color("684cb4"), Color("935ecb"))
	_course(size, .31, 2.94, .136, .29, .21, Color("7455be"), Color("ac89eb"))
	_course(size, 2.73, 3.14, .0, .31, .155, Color("ffbed1"), Color("fff4e6"))
	_course(size, 3.05, size.y, .084, .31, .123, Color("945cd2"), Color("ce9dfb"))
	for side in [0, 2]:
		_wall(size, side)
		var center := Vector2(0., -.065)
		for j in 5:
			var dir := Vector2.UP.rotated((j+.5)*TAU/5.)
			_puff(center + dir*.553, .461, -.154, -.045, Color("f88bb8"), Color("fff3f6"))
		_puff(center, .392, -.105, .0, Color("ffa532"), Color("ffeb76"))

func _puff(center: Vector2, radius: float, low: float, high: float, base: Color, top: Color) -> void:
	var start := _vertices.size()
	const STEPS := 32
	_point(center, high, Vector3.BACK, top)
	const RINGS := 6
	for j in RINGS:
		var a := (j+1) * PI * .5 / RINGS
		var depth := lerpf(low, high, cos(a))
		var ink := base.lerp(top, .88 if j < 4 else .21)
		for k in STEPS:
			var dir := Vector2.from_angle(k * TAU/STEPS)
			var n := Vector3(dir.x*sin(a)*.61, dir.y*sin(a)*.61, cos(a)).normalized()
			_point(center + dir*radius*sin(a), depth, n, ink)
			var p := start + 1 + j*STEPS + k
			var q := start + 1 + j*STEPS + (k+1)%STEPS
			if j == 0:
				_tri(start, q, p)
			else:
				_tri(p-STEPS, q, p)
				_tri(p-STEPS, q-STEPS, q)


# Each cross-section consists of four circular shoulders and four straight
# edges. The two inner sections use a single solid wall colour.
# All facets share indexed normals, even along the rounded vertical seams.
func _pad(center: Vector2, size: Vector2, low: float, high: float, corner: float,
		bevel: float, base: Color, top: Color) -> void:
	# Preserve round portholes, but give walkable structures squarer ends.
	var steps := 7 if corner * 2. > minf(size.x, size.y)*.92 else 4
	if steps == 4:
		corner *= .69
	var count := (steps + 1) * 4
	var rect := size * .5 - Vector2.ONE * corner
	var radius := minf(bevel * .58, minf(corner*.96, (high-low)*.49))
	var start := _vertices.size()
	var points := PackedVector2Array()
	var dirs := PackedVector2Array()
	for q in 4:
		var pos := center + rect * Vector2(1. if q == 0 or q == 3 else -1., 1. if q < 2 else -1.)
		for j in steps + 1:
			var axis := Vector2.from_angle((q + float(j)/steps)*PI*.5)
			points.append(pos + axis * corner)
			dirs.append(axis)
	for row in 6:
		var angle := (row - 2 if row < 3 else row - 3) * PI * .25
		var z := (low + radius if row < 3 else high - radius) + sin(angle)*radius
		var tint := base.lerp(top, .48)
		if row <= 1:
			tint = base.darkened(.095)
		elif row >= 4:
			tint = top
		for j in count:
			var dir := dirs[j]
			var p := points[j] + dir*((cos(angle)-1.)*radius)
			var n := Vector3(dir.x*cos(angle), dir.y*cos(angle), sin(angle))
			_point(p, z, n, tint)
			if row == 0:
				continue
			var a := start + (row-1)*count+j
			var b := start + (row-1)*count+(j+1)%count
			_tri(a, a+count, b)
			_tri(a+count, b+count, b)
	var cap := _vertices.size()
	_point(center, low, Vector3.FORWARD, base)
	_point(center, high, Vector3.BACK, top)
	for j in count:
		var a := start + j
		var b := start + (j+1)%count
		_tri(cap, a, b)
		_tri(cap+1, b+5*count, a+5*count)


# Flat graphics use short quadratic fillets so the print stays friendly at
# portrait distance. They cost no extra draw calls and need no texture atlas.
func _stamp(shape: Array, center: Vector2, r: float, depth: float, ink: Color, fillet: float) -> void:
	var poly := PackedVector2Array()
	for i in shape.size():
		var a: Vector2 = shape[i-1]
		var b: Vector2 = shape[i]
		var c: Vector2 = shape[(i+1)%shape.size()]
		var p := b.move_toward(a, minf(b.distance_to(a)*.49, fillet))
		var q := b.move_toward(c, minf(b.distance_to(c)*.49, fillet))
		for j in 6:
			var t := j*.2
			poly.append(center + p.lerp(b, t).lerp(b.lerp(q, t), t)*r)
	var start := _vertices.size()
	for p in poly:
		_point(p, depth, Vector3.BACK, ink)
	var order := Geometry2D.triangulate_polygon(poly)
	for j in range(0, order.size(), 3):
		_tri(start+order[j], start+order[j+2], start+order[j+1])


func _point(p: Vector2, z: float, n: Vector3, tint: Color) -> void:
	_vertices.append(_face * Vector3(p.x, p.y, z))
	_normals.append(_face.basis*n)
	_colors.append(tint)


func _tri(a: int, b: int, c: int) -> void:
	_indices.append(a)
	_indices.append(b)
	_indices.append(c)


func _bake() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_vertices.clear()
	_normals.clear()
	_colors.clear()
	_indices.clear()
	return mesh

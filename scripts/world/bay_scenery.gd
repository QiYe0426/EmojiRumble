extends RefCounted
## Seaside landmarks. All geometry is outside the playable ring.
## UV stores motion group and phase. UV2 stores the Ferris wheel pivot offset.
## Every sector uses the same shader, without any per-frame script callbacks.
const Geo = preload("res://scripts/sim/island_geo.gd")
const SEA := Geo.SEA_LEVEL
const CREAM := Color("fff5d9")
const HONEY := Color("ffb355")
const PEACH := Color("f17846")
const BERRY := Color("fe626d")
const JADE := Color("26b9b7")
const BLUE := Color("137f9c")
const GRAPE := Color("ac89eb")
const APPLE := Color("78dcac")
const UP := Vector3.UP
const WHEEL := Vector3(24., SEA+9.25, -36.)
const WHEEL_TANGENT := Vector3(.83205, 0., .55470)

var _rings: Dictionary[int, PackedVector3Array] = {}
var _parent: Node3D
var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()
var _motion := PackedVector2Array()
var _orbit := PackedVector2Array()
var _material: ShaderMaterial
var _grass := Vector2i.ZERO
var _mode := Vector2.ZERO
var _pivot := Vector2.ZERO


func build(parent: Node3D) -> void:
	_parent = parent
	# Split into sectors so only the visible part of the bay is submitted.
	_island(-21., -40., 4.75, 0)
	_lighthouse(Vector3(-22.2, SEA+1.03, -40.), BERRY, 1.)
	_palm(Vector3(-17.95, SEA+.96, -39.2), 1.43, Vector3.RIGHT)
	_boat(2., -38., 1.38, BERRY, 0.)
	_balloon(Vector3(-15.3, 9.4, -49.), GRAPE, 1.13, 1.)
	_flush("StrawberryPoint")
	_island(24., -36., 4.10, 1)
	_wheel()
	_boat(35., -20., 1.14, JADE, 2.)
	_flush("SkyWheel")
	_island(43., 3., 4.90, 2)
	_grove(Vector3(43., SEA+1.05, 3.), -1.)
	_balloon(Vector3(51., 8.9, 15.), PEACH, 1.33, 3.)
	_balloon(Vector3(55., 12.6, 24.), GRAPE, .84, 4.)
	_flush("CoconutCove")
	_island(22., 37., 4.20, 3)
	_sundae(Vector3(22., SEA+1.10, 37.))
	_boat(38., 23., 1.34, GRAPE, 4.)
	_flush("Sundae")
	_island(-15., 42., 5.10, 4)
	_lighthouse(Vector3(-13.45, SEA+1.04, 42.), JADE, .88)
	_palm(Vector3(-18.1, SEA+.98, 41.), 1.65, Vector3.LEFT)
	_balloon(Vector3(3., 9.4, 51.), BERRY, 1.03, 5.)
	_boat(-30., 28., 1.46, PEACH, 1.)
	_flush("MintLight")
	_island(-44., 8., 5.50, 5)
	_grove(Vector3(-44., SEA+1.07, 8.), 1.)
	_balloon(Vector3(-46., 10., -12.), HONEY, 1.1, 2.)
	_boat(-36., -15., 1.1, BERRY, 3.)
	_flush("PalmPoint")
	_headlands()
	_flush("Headlands")


func _add(point: Vector3, normal: Vector3, color: Color) -> void:
	_points.append(point)
	_normals.append(normal)
	_colors.append(color)
	_motion.append(_mode)
	if _mode.x == 3.:
		var d := point - WHEEL
		_orbit.append(Vector2(d.dot(WHEEL_TANGENT), d.y))
	else:
		_orbit.append(_pivot)


func _strip(n: int, wrap := true) -> void:
	var start := _points.size() - n*2
	for i in range(n if wrap else n-1):
		var a := start + i
		var b := start + (i+1)%n
		_indices.append(a)
		_indices.append(b)
		_indices.append(a+n)
		_indices.append(a+n)
		_indices.append(b)
		_indices.append(b+n)


func _axis(u: Vector3) -> Basis:
	var x := (Vector3.BACK if absf(u.x) > .76 else Vector3.RIGHT).cross(u).normalized()
	return Basis(x, u, x.cross(u))


func _ring(count: int) -> PackedVector3Array:
	if not _rings.has(count):
		var spokes := PackedVector3Array()
		for i in count:
			var a := TAU*i/count
			spokes.append(Vector3(cos(a),0.,sin(a)))
		_rings[count] = spokes
	return _rings[count]


# Revolve a silhouette in the local x/y plane. The normal comes from the
# profile derivative so the same code can draw both soft domes and tapered rims.
func _form(pos: Vector3, shape: Array, color: Color, n: int, axes := Basis.IDENTITY) -> void:
	var normal_matrix := axes.inverse().transposed()
	var spokes := _ring(n)
	for j in shape.size():
		var last: Vector2 = shape[maxi(0, j-1)]
		var next: Vector2 = shape[mini(shape.size()-1, j+1)]
		var p: Vector2 = shape[j]
		for i in n:
			var side := spokes[i]
			var norm := side*(next.y-last.y) - UP*(next.x-last.x)
			_add(pos+axes*(side*p.x+UP*p.y), (normal_matrix*norm).normalized(), color)
		if j > 0:
			_strip(n)


func _drop(pos: Vector3, radii: Vector3, color: Color, sides := 10, rows := 5, axes := Basis.IDENTITY) -> void:
	var shape := []
	for j in rows+1:
		var t := PI*(float(j)/rows-.5)
		shape.append(Vector2(cos(t), sin(t)))
	_form(pos, shape, color, sides, axes*Basis.from_scale(radii))


func _tube(a: Vector3, b: Vector3, r: float, color: Color, sides := 8, taper := 1.) -> void:
	_form(a, [Vector2(r,0.), Vector2(r*taper,a.distance_to(b))], color, sides, _axis(a.direction_to(b)))


func _island(x: float, z: float, r: float, phase: int) -> void:
	var c := Vector3(x,SEA,z)
	var start := _points.size()
	var footprint := Basis.from_scale(Vector3(r*1.28,1.,r))
	_form(c, [Vector2(1.01,-.25),Vector2(1.,.12),Vector2(.94,.56),Vector2(.76,.90), Vector2(0.,1.18)],Color("ffce83"),32,footprint)
	_grass.x = _points.size()
	_form(c, [Vector2(.77,.76), Vector2(.78,.91),Vector2(.71,1.14),Vector2(.62,1.23),Vector2(.54,1.27),Vector2(.45,1.30),Vector2(.35,1.31),Vector2(.26,1.32),Vector2(.17,1.33), Vector2(.08,1.33), Vector2(0.,1.33)], APPLE,32,footprint)
	_grass.y = _points.size()
	# Baked occlusion in the grass and the lip where it meets the beach.
	for i in range(start, _points.size()):
		var delta := (_points[i]-c)*Vector3(.78,0.,1.)
		var d := delta.length()/r
		var shade := .09*(1.-smoothstep(.26,.67,d))+.16*smoothstep(.70,.77,d)*(1.-smoothstep(.77,.87,d))
		shade += .24*(1.-smoothstep(.0,.63,_points[i].y-SEA))
		_colors[i] = _colors[i].lerp(BLUE, shade)
	for i in 4:
		var a := i*TAU/4.+phase*1.73
		var pos := c + footprint*Vector3(.57*cos(a),1.14,.57*sin(a))
		var size := .72 + .18*sin(i*2.2+phase)
		_contact(pos,size,.19)
		var tint: Color = [JADE, Color("55c781"), JADE, Color("96df79")][(i+phase)%4]
		_drop(pos, Vector3(1.,1.18,1.)*size, tint)
		_drop(pos + Vector3(-.79,0.,.45)*size, Vector3.ONE*size*.68, APPLE,8,4)
	for i in 3:
		var a := phase*1.34+.24*i
		var p := c+footprint*Vector3(cos(a),.15,sin(a))*(1.03+sin(i*.7)*.12)
		_drop(p, Vector3(.9,.72,.76)*(.89-.15*i), Color("9c9fcb"), 8,4)


func _contact(base: Vector3, radius: float, amount: float) -> void:
	var center := Vector2(base.x+.18*radius, base.z-.08*radius)
	for i in range(_grass.x, _grass.y):
		var d := Vector2(_points[i].x, _points[i].z).distance_squared_to(center)
		if d < radius*radius*3.4:
			_colors[i] = _colors[i].lerp(BLUE, amount*(1.-smoothstep(.4,3.4,d/(radius*radius))))


func _grove(base: Vector3, flip: float) -> void:
	_palm(base+Vector3(.75*flip,0.,-1.4), 2.92, Vector3(.16,0.,-.89).normalized())
	_palm(base+Vector3(-.82*flip,0.,1.43), 2.02, Vector3(-.11,0.,.86).normalized())


func _palm(base: Vector3, size: float, lean: Vector3) -> void:
	_contact(base,.43*size,.31)
	var tip := base
	for j in 5:
		var t := (j+1)/5.
		var next := base + size*(lean*.76*t*t+UP*2.35*t)
		_tube(tip, next, size*(.24-.11*t), Color("c57141") if j%2 else Color("eba459"),10,.91)
		tip = next
	# Rounded banana leaves curl down from a raised, broader middle.
	for i in 8:
		var a := i*TAU/8.+.33*signf(base.x)
		var dir := Vector3(cos(a),0.,sin(a))
		var right := dir.cross(UP)
		var height := 3.60 if i%2 else 2.37
		var reach := 1.45 if i%2 else 1.90
		var tint: Color = [JADE, APPLE, Color("30c995"), Color("b1df60")][i%4]
		for j in 8:
			var t := float(j)/7.
			var p := tip+size*(dir*reach*t+UP*t*(height-3.26*t))
			var curve := (dir*reach+UP*(height-6.52*t)).normalized()
			var top := right.cross(curve)
			var r := .48*size*sqrt(maxf(.001,sin(PI*t)))
			for k in 8:
				var b := TAU*k/8.
				var normal := (right*cos(b)*.51+top*sin(b)).normalized()
				_add(p+r*(right*cos(b)+top*.51*sin(b)),normal,tint)
			if j>0:
				_strip(8)
	for j in 3:
		var a := TAU*j/3.
		_drop(tip+Vector3(.25*cos(a),-.32,.25*sin(a))*size, Vector3.ONE*.25*size, HONEY if j==0 else PEACH, 8,4)


func _lighthouse(base: Vector3, stripe: Color, size: float) -> void:
	_contact(base,1.85*size,.39)
	# Candy-striped body, deep sill, warm glass dome and a round cap.
	for j in 5:
		var p := base + UP*1.61*j*size
		var r := 1.73-.155*j
		_tube(p, p+UP*1.61*size, r*size, CREAM if j%2==0 else stripe, 28, (r-.155)/r)
	_drop(base+UP*.38*size,Vector3(1.99,.58,1.99)*size, BLUE,20,6)
	for j in 2:
		var look := Vector3(-base.x,0.,-base.z).normalized()
		var w := base + (UP*(2.42+3.22*j)+look*(1.49-.31*j))*size
		_drop(w,Vector3(.43,.17,.43)*size, CREAM,14,4,_axis(look))
		_drop(w+look*.10*size,Vector3(.31,.16,.31)*size, BLUE,14,4,_axis(look))
	var top := base+UP*8.05*size
	_drop(top,Vector3(1.83,.46,1.83)*size,BLUE,24,6)
	_drop(top+UP*.21*size,Vector3(1.77,.21,1.77)*size,CREAM,24,4)
	_drop(top+UP*1.19*size, Vector3(1.05,1.48,1.05)*size,Color("ffdf64"),20,8)
	for j in 6:
		var a := TAU*j/6.
		var p := top+Vector3(cos(a),.25,sin(a))*size
		_tube(p,p+UP*1.88*size,.092*size,BLUE)
	_drop(top+UP*2.13*size, Vector3(1.63,.31,1.63)*size,BLUE,24,6)
	_form(top+UP*2.29*size, [Vector2(0.,-.06),Vector2(1.45,-.06),Vector2(1.52,.11),Vector2(1.42,.57),Vector2(1.12,.97),Vector2(.67,1.26),Vector2(0.,1.39)], stripe,26,Basis.from_scale(Vector3.ONE*size))
	_drop(top+UP*3.77*size, Vector3.ONE*.34*size,HONEY,12,6)


func _sundae(base: Vector3) -> void:
	_contact(base,1.12,.46)
	var cone := _axis(Vector3(.15,1.,0.).normalized())
	var stem := cone.y
	_tube(base, base+stem*5.31, .79,HONEY,24,2.53)
	for level in [1.37, 2.99, 4.58]:
		var r: float = .80+level*.236
		_form(base+stem*level, [Vector2(r-.08,-.16),Vector2(r+.09,-.11),Vector2(r+.15,0.),Vector2(r+.13,.09),Vector2(r+.04,.17)],Color("ffdd89"),24,cone)
	_drop(base+stem*5.33,Vector3(2.46,.63,2.46),Color("ffcf7a"),24,6,cone)
	_drop(base+stem*6.77,Vector3(2.67,2.50,2.67),Color("ff93a9"),24,12,cone)
	for i in 9:
		var a := TAU*i/9.
		_drop(base+cone*Vector3(2.06*cos(a),5.99,2.06*sin(a)),Vector3(.89,.76,.89),Color("ff93a9"),12,7)
	_drop(base+stem*9.05,Vector3(1.92,1.86,1.92), CREAM,22,10,cone)
	for i in 8:
		var a := TAU*i/8.
		_drop(base+cone*Vector3(1.32*cos(a),8.86,1.32*sin(a)),Vector3(.82,.88,.82),CREAM,12,6)
	var cherry := base+stem*10.90
	_drop(cherry, Vector3.ONE*.77,BERRY,16,8)
	_tube(cherry, cherry+Vector3(-.7,1.75,0.),.10, BLUE)
	_drop(cherry+Vector3(-.90,1.39,0.),Vector3(.38,.8,.29),APPLE,12,6,_axis(Vector3(-1.,.34,0.).normalized()))
	for i in 12:
		var a := i*2.4
		var dir := Vector3(cos(a), .7 if i%2 else .14, sin(a)).normalized()
		var axis := _axis(dir).x
		_drop(base+stem*9.05+dir*1.92,Vector3(.104,.29,.104), [JADE, HONEY, GRAPE, BERRY][i%4],8,4,_axis(axis.rotated(dir, i*.87)))


func _wheel() -> void:
	var f := WHEEL_TANGENT.cross(UP)
	for i: float in [-1., 1.]:
		for side: float in [-1.,1.]:
			var foot := WHEEL + WHEEL_TANGENT*3.01*side - UP*8.12 + f*.98*i
			_contact(foot,.80,.30)
			_tube(foot, WHEEL+f*i*.89,.36,BLUE,10,.61)
			_drop(foot,Vector3(.63,.47,.63),HONEY)
	_tube(WHEEL-f*1.15,WHEEL+f*1.15,.61,BLUE)
	const R := 5.69
	_mode = Vector2(3.,0.)
	for j in 49:
		var a := j*TAU/48.
		var spoke := WHEEL_TANGENT*cos(a)+UP*sin(a)
		for k in 8:
			var b := k*TAU/8.
			var n := spoke*cos(b)+f*sin(b)
			_add(WHEEL + spoke*R+n*.215, n, HONEY)
		if j>0:
			_strip(8)
	for j in 8:
		var d := j*TAU/8.
		var outward := WHEEL_TANGENT*cos(d)+UP*sin(d)
		_tube(WHEEL,WHEEL+outward*R,.135,CREAM)
		_tube(WHEEL+outward*R,WHEEL+outward*R+f*2.08,.13, BLUE)
	for i: float in [-1.,1.]:
		var rot := _axis(f)
		_drop(WHEEL+f*i*1.09,Vector3(1.12,.31,1.12), BERRY, 20, 6,rot)
		_drop(WHEEL+f*i*1.37,Vector3(.76,.27,.76), CREAM, 20, 6,rot)
		_drop(WHEEL+f*i*1.57,Vector3(.45,.19,.45), HONEY, 16, 6,rot)
	# Translate each cabin around the rim without rotating its local up axis.
	_mode = Vector2(4.,0.)
	for j in 8:
		var a := j*TAU/8.
		_pivot = Vector2(cos(a),sin(a))*R
		var cabin := WHEEL + WHEEL_TANGENT*_pivot.x + UP*_pivot.y + f*2.17
		var hue: Color = [BERRY, HONEY, JADE, GRAPE][j%4]
		_drop(cabin-UP*.62,Vector3(.82,.72,.82), Color("7adbe8"),16,8)
		_drop(cabin,Vector3(.93,.40,.93),hue,16,8)
		_drop(cabin-UP*1.22,Vector3(.92,.52,.92),hue,16,8)
		_drop(cabin-UP*.92,Vector3(.90,.15,.90), CREAM,16,4)
	_mode = Vector2.ZERO
	_pivot = Vector2.ZERO


func _boat(x: float, z: float, size: float, tint: Color, phase: float) -> void:
	_mode = Vector2(1.,phase)
	var hull := Vector3(x, SEA, z)
	var u := Vector3(-z,0.,x).normalized().rotated(UP,.35*sin(phase))
	var towards := u.cross(UP)
	var axes := Basis(u,UP,towards)
	_drop(hull, Vector3(2.13,.65,.81)*size, tint, 16,6,axes)
	_drop(hull+.4*size*UP, Vector3(1.83,.31,.77)*size, CREAM,16,6,axes)
	_tube(hull,hull+UP*size*4.28,.07*size,BLUE)
	_drop(hull+UP*4.28*size, Vector3.ONE*.16*size,HONEY,8,4)
	for i: float in [-1.,1.]:
		var stretch := 1.81 if i<0. else 1.34
		var h := 3.32 if i<0. else 2.87
		for j in 4:
			var c := tint if (j%2==0 and i<0.) else CREAM
			# Fold a billowed sail into four broad horizontal bands.
			for y in 2:
				var t := (j+y)*.25
				for k in 7:
					var r := k/6. if i<0. else 1.-k/6.
					var arc := sin(PI*r)
					var p := axes*Vector3(i*(.12+r*stretch*(1.-t)), .87+h*t-.13*arc*(1.-t), arc*.39*(1.-t))
					var n := (towards-u*cos(PI*r)*.79*i).normalized()
					_add(hull+p*size,n,c)
				if y==1:
					_strip(7,false)
	_mode = Vector2.ZERO
	# Quiet strokes at water level keep the bobbing hull grounded.
	for j in 3:
		var width := 2.18 + .18*j
		var depth := .89 + .13*j
		var start := .46*phase+TAU*j/3.
		for k in 14:
			var t := k/13.
			var a := start+t*1.80
			var p := Vector3(width*cos(a),.018, depth*sin(a))
			var edge := Vector3(depth*cos(a),0.,width*sin(a)).normalized()*.067*sin(PI*t)
			_add(hull+axes*(p+edge)*size,UP,Color("e6fff9"))
			_add(hull+axes*(p-edge)*size,UP,Color("e6fff9"))
			if k>0:
				_strip(2,false)


func _balloon(pos: Vector3, stripe: Color, size: float, phase: float) -> void:
	_mode = Vector2(2.,phase)
	# Four broad coloured gores, each trimmed with a thinner cream strip.
	for i in 8:
		for j in 12:
			var theta := .35+(PI-.35)*j/11.
			var r := sin(theta)*(2.53-.68*cos(theta))
			var y := -3.17*cos(theta)
			for k in 5:
				var a := (i+k*.25)*TAU/8.
				var side := Vector3(cos(a),0.,sin(a))
				var n := (side*sin(theta)-UP*cos(theta-.18)).normalized()
				var w := 1.-.045*pow(absf(k*.5-1.),2.)
				_add(pos+(side*r*w+UP*y)*size,n, stripe if i%2 else CREAM)
			if j>0:
				_strip(5,false)
	_drop(pos-UP*2.91*size, Vector3(.78,.32,.78)*size, stripe,16,6)
	for j in 4:
		var a := TAU*j/4.
		var side := Vector3(cos(a),0.,sin(a))
		_tube(pos+(side*.57-UP*3.)*size, pos+(side*.43-UP*4.06)*size,.046*size,BLUE)
	_drop(pos-UP*4.27*size, Vector3(.64,.52,.64)*size,PEACH,12,6)
	_drop(pos-UP*3.98*size, Vector3(.70,.22,.70)*size,HONEY,12,4)
	_mode = Vector2.ZERO


func _headlands() -> void:
	_mode = Vector2(5.,0.)
	for i in 17:
		var a := TAU*(i+.3*sin(i*17.73))/17.
		var dir := Vector3(sin(a),0.,cos(a))
		var c := dir*(81.+10.*sin(i*15.32))+UP*(SEA-.82)
		var r := 8.+3.*sin(i*7.43)
		var h := .64+.18*cos(i*1.391)
		_drop(c, Vector3(1.12,h,1.)*r, Color("74becf"),14,8)
		_drop(c+dir.cross(UP)*r*.94,Vector3(.72,h*.61,.72)*r,Color("89c9da"),12,6)
	_mode = Vector2.ZERO


func _flush(label: String) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	arrays[Mesh.ARRAY_TEX_UV] = _motion
	arrays[Mesh.ARRAY_TEX_UV2] = _orbit
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var geo := MeshInstance3D.new()
	geo.name = label
	geo.mesh = mesh
	geo.material_override = _glaze()
	geo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	geo.extra_cull_margin = 2.
	_parent.add_child(geo)
	_points.clear()
	_normals.clear()
	_colors.clear()
	_indices.clear()
	_motion.clear()
	_orbit.clear()


func _glaze() -> ShaderMaterial:
	if _material:
		return _material
	_material = ShaderMaterial.new()
	_material.shader = Shader.new()
	_material.shader.code = """
shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;

varying vec3 world_normal;
varying vec3 location;
varying float ridge;
uniform vec3 wheel_tangent;

void vertex() {
	float group = UV.x;
	ridge = step(4.5,group);
	vec3 up = vec3(0.,1.,0.);
	if (group > 2.5 && group < 4.5) {
		float t = TIME*0.13962634;
		float s = sin(t);
		float c = cos(t);
		vec2 delta = mat2(vec2(c,s),vec2(-s,c))*UV2-UV2;
		VERTEX += wheel_tangent*delta.x + up*delta.y;
		if (group < 3.5) {
			vec2 n = vec2(dot(NORMAL,wheel_tangent),NORMAL.y);
			vec2 dn = mat2(vec2(c,s),vec2(-s,c))*n-n;
			NORMAL += wheel_tangent*dn.x + up*dn.y;
		}
	} else if (group > 1.5 && group < 2.5) {
		VERTEX.y += .61*sin(TIME*.52 + UV.y*2.);
		VERTEX.x += .88*cos(TIME*.27 + UV.y*3.);
	} else if (group > .5 && group < 1.5) {
		VERTEX.y += .12*sin(TIME*1.75 + UV.y*2.);
	}
	world_normal = MODEL_NORMAL_MATRIX*NORMAL;
	location = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
}

void fragment() {
	vec3 n = normalize(world_normal);
	vec3 view = normalize(CAMERA_POSITION_WORLD-location);
	vec3 key = normalize(vec3(-.57,.85,.53));
	float glow = smoothstep(.07,.24,dot(n,key));
	vec3 pigment = COLOR.rgb;
	vec3 rgb = pigment * mix(vec3(.726,.755,.862),vec3(1.,.993,.971),glow);
	// A coloured rim on the broad silhouettes only, fading into the sky.
	float edge = 1.-smoothstep(.08,.23,abs(dot(n,view)));
	rgb = mix(rgb,rgb*vec3(.62,.68,.76),edge);
	float haze = .18+.29*smoothstep(15.,75.,distance(CAMERA_POSITION_WORLD,location))+.23*ridge;
	rgb = mix(rgb,vec3(.704,.877,.962),haze);
	ALBEDO = OUTPUT_IS_SRGB ? rgb : pow(rgb,vec3(2.2));
}
"""
	_material.set_shader_parameter("wheel_tangent",WHEEL_TANGENT)
	return _material

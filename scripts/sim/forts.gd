extends Node3D
## Collidable scenery. World-space bounds are shared by simulation and view.
const BRIDGE := 8
const CRATES := [0, 1, 2, 6, 7, 11, 12, 13]
const PETALS := [14, 15]
const BLOCKS := [
	# Open south lane, one freestanding box and one stepped double stack.
	AABB(Vector3(-5.8, 0, 7.2), Vector3(2.6, 2.6, 2.6)),
	AABB(Vector3(5.7, 0, 9.2), Vector3(2.6, 2.6, 2.6)),
	AABB(Vector3(5.7, 2.6, 9.2), Vector3(2.6, 2.6, 2.6)),
	# The front stair faces the court, with a 2.4 m gap in the parapet.
	# A second stair, an outer ridge and a spring give three flanking routes.
	AABB(Vector3(-16.9, 0, -6.5), Vector3(6.6, 4.25, 8.4)),
	AABB(Vector3(-11.25, 4.25, -6.5), Vector3(.95, 1.85, 3.1)),
	AABB(Vector3(-11.25, 4.25, -1.), Vector3(.95, 1.85, 2.9)),
	AABB(Vector3(-10.3, 0, -3.5), Vector3(2.6, 2.6, 2.6)),
	AABB(Vector3(-16., 0, 1.9), Vector3(2.6, 2.6, 2.6)),
	# Full-width piers close the tight wedges below the raised approaches.
	AABB(Vector3(12.35, 2.76, -6.25), Vector3(3.3, .59, 12.5)),
	AABB(Vector3(12.35, -.65, -5.45), Vector3(3.3, 3.41, 2.19)),
	AABB(Vector3(12.35, -.65, 3.26), Vector3(3.3, 3.41, 2.19)),
	# Two offsets on the north approach, and the lower southern step.
	AABB(Vector3(-8.7, 0, -11.35), Vector3(2.6, 2.6, 2.6)),
	AABB(Vector3(3.1, 0, 9.2), Vector3(2.6, 2.6, 2.6)),
	AABB(Vector3(4.2, 0, -10.), Vector3(2.6, 2.6, 2.6)),
	# Two staggered wings embedded in the north slope. The higher left
	# wall protects the crest, while the lower right is a jumping perch.
	AABB(Vector3(-4.45, 2.25, -15.70), Vector3(3.15, 3.33, 1.24)),
	AABB(Vector3(1.30, 1.70, -14.90), Vector3(3.15, 3.40, 1.24)),
]

var parts: Array[Node3D] = []
var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _face := Transform3D.IDENTITY
var _paint := ShaderMaterial.new()
var _faded := ShaderMaterial.new()
var _outlines: Array[MeshInstance3D] = []
var _fade := PackedFloat32Array()
var _hold := PackedFloat32Array()

func _ready() -> void:
	_paint.shader = Shader.new()
	_paint.shader.code = """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform float fade = 0.0;
void fragment() {
	// Keep the solid depth pass during the transition, including on WebGL.
	if (fade > .0 && fract(52.982 * fract(dot(floor(FRAGCOORD.xy),vec2(.06711,.00584)))) < fade) { discard; }
	vec3 tint = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb,vec3(2.2));
	ALBEDO = .68*tint;
	EMISSION = .52*tint;
	ROUGHNESS = 1.;
}
"""
	# A single thin outline avoids stacked transparent planks, frame joints,
	# badges and bolts. Works with the GL compatibility renderer.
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
	_fade.resize(BLOCKS.size())
	_hold.resize(BLOCKS.size())
	for i in BLOCKS.size():
		var bounds: AABB = BLOCKS[i]
		var part := MeshInstance3D.new()
		part.position = bounds.get_center()
		part.name = "Obstacle_%02d" % i
		add_child(part)
		parts.append(part)
		_build(i, bounds.size)
		part.mesh = _bake()
		part.material_override = _paint.duplicate()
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
	(wire.material_override as ShaderMaterial).set_shader_parameter("fade",eased)


func _build(i: int, size: Vector3) -> void:
	var crate := i in CRATES
	var stacked := i == 1 or i == 2
	# Local XY is one wall. Its Z origin is the *outer* collision plane.
	# All relief, trim and bolts recess into the block, never into a lane.
	for side in 4:
		var b := Basis(Vector3.UP, side*PI*.5)
		var width := size.x if side%2 == 0 else size.z
		var depth := size.z if side%2 == 0 else size.x
		_face = Transform3D(b,b.z*depth*.5)
		if crate:
			_crate_wall(width, size.y, stacked, true)
		elif i == BRIDGE:
			_bridge_edge(width)
		elif i == 4 or i == 5:
			_parapet(width, size.y)
		elif i in PETALS:
			_petal_wall(width, size.y)
		else:
			_stone_wall(width, size.y, i == 3)

	_face = Transform3D(Basis(Vector3.RIGHT, PI*.5), Vector3.DOWN*size.y*.5)
	_rect(Vector2.ZERO, Vector2(size.x,size.z), -.003, Color("714939"))
	if i == BRIDGE:
		for j in 14:
			var y := (j-6.5)*size.z/14.
			_rect(Vector2(.0,y),Vector2(size.x,size.z/14.-.033),.0,Color("aa633e"))
	_face = Transform3D(Basis(Vector3.RIGHT,-PI*.5),Vector3.UP*size.y*.5)
	if crate:
		_crate_wall(size.x, size.z, stacked, false)
	elif i == 3:
		_deck(size.x,size.z)
	elif i == BRIDGE:
		_bridge(size.x,size.z)
	elif i in PETALS:
		_petal_lid(size.x,size.z)
	else:
		_plate(Vector2.ZERO,Vector2(size.x,size.z),-.065,.0,.067,Color("fff2b2"))


func _crate_wall(width: float, height: float, stacked: bool, upright: bool) -> void:
	var w := width*.5
	var h := height*.5
	var frame := .24
	var paint := Color("e85741" if stacked else "168e98")
	_rect(Vector2.ZERO,Vector2(width,height),-.15,Color("70371f"))
	var gap := (width-.32)/5.
	for i in 5:
		var center := Vector2((i-2)*gap,0)
		_plate(center,Vector2(gap-.011,height-.29),-.146,-.104,.024,Color(["cd7635","eb9039","dc8032"][i%3]))
	# Two scarfs meeting behind the painted centre badge.
	var beam := Vector2(width-.41,height-.41)
	for s in [-1.,1.]:
		var angle := atan2(beam.y,beam.x*s)
		_plate(Vector2.ZERO,Vector2(beam.length(),.204),-.099,-.066,.026,Color("ffc16a"),angle)
	for s in [-1.,1.]:
		_plate(Vector2(s*(w-frame*.5),0),Vector2(frame,height),-.124,-.025,.038,Color("ec9339"))
		_plate(Vector2(0,s*(h-frame*.5)),Vector2(width,frame),-.124,-.024,.038,Color("ffb64d"))
		for t in [-1.,1.]:
			var joint := Vector2(s*(w-.183), t*(h-.183))
			_plate(joint,Vector2(.366,.366),-.023,-.012,.035,Color("536588"))
			_rivet(joint,.068,-.013)
	if upright:
		_regular(Vector2.ZERO,.604,4,-.061,Color("834126"))
		_regular(Vector2.ZERO,.571,4,-.056,Color("fff4c6"))
		_regular(Vector2.ZERO,.507,4,-.051,paint)
		if stacked:
			_chevron(Vector2(0,.112),.265,.143,.093,-.045,Color("fff8d6"))
			_chevron(Vector2(0,-.096),.265,.143,.093,-.045,Color("fff8d6"))
		else:
			_chevron(Vector2.ZERO,.316,.188,.132,-.045,Color("fffbdf"))
	else:
		_regular(Vector2.ZERO,.54,8,-.059,Color("fff3c6"))
		_regular(Vector2.ZERO,.47,8,-.053,paint)
		_star(Vector2.ZERO,.32,-.046,Color("fff7d9"))


func _stone_wall(width: float, height: float, fort: bool) -> void:
	var h := height*.5
	_rect(Vector2.ZERO,Vector2(width,height),-.117,Color("9b654b"))
	var rows := 5 if fort else 4
	var step := (height-.51)/rows
	var columns := maxi(1, roundi(width/1.39))
	var length := width/columns
	for i in rows:
		var left := -width*.5
		for j in columns+1:
			var right := minf(width*.5, -width*.5 + (j+(.53 if i%2 else 1.))*length)
			if right-left < .12:
				break
			var center := Vector2((right+left)*.5,-h+.18+step*(i+.5))
			var tint := Color(["df985b","e8a870","dc9a5b","edb372"][(i*2+j)%4])
			_plate(center,Vector2(right-left-.012,step-.014),-.115,-.058,.044,tint)
			left = right
	_plate(Vector2(0,-h+.13),Vector2(width,.26),-.125,0,.048,Color("945440"))
	_plate(Vector2(0,h-.258),Vector2(width,.34),-.12,0,.05,Color("1b929e" if fort else "b7543e"))
	_plate(Vector2(0,h-.062),Vector2(width,.124),-.12,0,.031,Color("fff0b5"))
	if fort:
		for side in [-1.,1.]:
			_plate(Vector2(side*(width*.5-.16),-.065),Vector2(.32,height-.633),-.103,-.026,.042,Color("ffd899"))
			_rivet(Vector2(side*(width*.5-.16),h-.67),.077,-.018)
		# Pennant-shaped relief on the broad limestone walls.
		var x := -.27*width
		for layer in 2:
			var r := .60-layer*.086
			var z := -.045 + layer*.008
			var tint := Color("fff2bd" if layer == 0 else "05889c")
			_rect(Vector2(x,h-1.13),Vector2(2*r,1.46),z,tint)
			_tri(Vector3(x-r,h-1.86,z),Vector3(x+r,h-1.86,z),Vector3(x,h-1.86-.61*r,z),tint)
		_star(Vector2(x,h-1.17),.38,-.026,Color("ffe355"))


func _parapet(width: float, height: float) -> void:
	var h := height*.5
	_rect(Vector2.ZERO,Vector2(width,height),-.09,Color("245570"))
	_plate(Vector2.ZERO,Vector2(width,height-.25),-.085,-.053,.09,Color("198597"))
	_plate(Vector2(0,h-.134),Vector2(width,.268),-.12,.0,.053,Color("ffecab"))
	_plate(Vector2(0,-h+.15),Vector2(width,.30),-.12,.0,.057,Color("395876"))
	if width > 1:
		for i in 3:
			_plate(Vector2((i-1)*.315,.015),Vector2(.164,.545),-.04,-.01,.018,Color("5ee2cb"),-.47)
	for side in [-1.,1.]:
		_rivet(Vector2(side*(width*.5-.185),h-.446),.081,-.037)


# Five folded petals in an enamel medallion. Each light and shadow pair
# shares its radial edge, giving the flower a faceted relief at a distance.
func _blossom(center: Vector2, r: float, depth: float) -> void:
	_regular(center,r,20,depth,Color("ffde83"))
	_regular(center,r*.90,20,depth+.005,Color("6439a6"))
	var mid := Vector3(center.x,center.y,depth+.012)
	for i in 5:
		var a := TAU*i/5.
		var tip := Vector3(sin(a),cos(a),0.)*r
		var side := Vector3(tip.y,-tip.x,0.)
		var crown := mid+tip*.83
		var crease := mid+tip*.59+Vector3.BACK*.012
		for s: float in [-1.,1.]:
			var elbow := mid+tip*.51+side*s*.31
			var outer := mid+tip*.77+side*s*.22
			var tint := Color("fff4fa" if s < 0. else "ffa7d8")
			_tri(mid,elbow,crease,tint)
			_tri(elbow,outer,crease,tint)
			_tri(outer,crown,crease,tint)
	_regular(center,r*.28,10,depth+.026,Color("eb792a"))
	_regular(center+Vector2(0,r*.035),r*.205,10,depth+.031,Color("fff381"))


func _petal_wall(width: float, height: float) -> void:
	var h := height*.5
	_rect(Vector2(0,-.04),Vector2(width,height-.08),-.115,Color("452975"))
	var columns := 3 if width > 2. else 1
	var w := width/columns
	for i in columns:
		var x := w*(i-(columns-1)*.5)
		_plate(Vector2(x,-.67),Vector2(w-.015,height-1.51),-.11,-.072,.04,Color("7251b8"))
		_plate(Vector2(x,h-.90),Vector2(w-.015,1.19),-.11,-.072,.044,Color("9961e3" if i%2 == 0 else "b481f7"))
	_plate(Vector2(0,h-.173),Vector2(width,.206),-.118,0.,.021,Color("f7eafa"))
	_plate(Vector2(0,h-.316),Vector2(width,.103),-.10,-.032,.019,Color("ffad43"))
	_plate(Vector2(0,h-1.44),Vector2(width,.125),-.10,-.045,.027,Color("472a8c"))
	if width > 2.:
		for s: float in [-1.,1.]:
			for i in 2:
				var c := Vector2(s*(.86+i*.38),h-.83)
				_plate(c,Vector2(.255,.255),-.072,-.047,.023,Color("ffd379"),PI*.25)
				_regular(c,.097,4,-.042,Color("fff9ce"))
			_plate(Vector2(s*(width*.5-.095),-.18),Vector2(.19,height-.35),-.10,-.038,.034,Color("51308f"))
	_blossom(Vector2(0,h-.84),.57 if width > 2. else .44,-.043)


func _petal_lid(width: float, depth: float) -> void:
	_plate(Vector2.ZERO,Vector2(width,depth),-.096,-.057,.022,Color("fff1d8"))
	_plate(Vector2.ZERO,Vector2(width-.20,depth-.20),-.057,-.038,.049,Color("8752d8"))
	_blossom(Vector2.ZERO,.477,-.031)
	for s: float in [-1.,1.]:
		for i in 2:
			var c := Vector2(s*(.8+i*.32),0)
			_regular(c,.139,4,-.033,Color("ffe68f"))


func _deck(width: float, depth: float) -> void:
	_rect(Vector2.ZERO,Vector2(width,depth),-.071,Color("278d99"))
	for i in 7:
		var spacing := depth/7.
		_plate(Vector2(0,spacing*(i-3)),Vector2(width,spacing-.014),-.07,-.015,.026,Color("52bec4" if i%2 else "4fb7bd"))
	for s in [-1.,1.]:
		_rect(Vector2((width*.5-.12)*s,0),Vector2(.24,depth),0,Color("fff1ab"))
		_rect(Vector2(0,(depth*.5-.12)*s),Vector2(width-.48,.24),0,Color("fff1ab"))
	var center := Vector2(-.34,0.)
	_regular(center,1.52,24,-.012,Color("fff4c8"))
	_regular(center,1.39,24,-.009,Color("1a8f9b"))
	_star(center,.93,-.004,Color("ffe985"))


func _bridge_edge(width: float) -> void:
	_rect(Vector2.ZERO,Vector2(width,.59),-.083,Color("76443d"))
	_plate(Vector2(0,-.076),Vector2(width,.427),-.082,-.023,.061,Color("d45635"))
	_plate(Vector2(0,.202),Vector2(width,.186),-.08,0,.04,Color("ffbc5b"))
	var pieces := maxi(1,roundi(width/1.52))
	for i in pieces:
		var x := width*((i+.5)/pieces-.5)
		_plate(Vector2(x,-.084),Vector2(.254,.414),-.045,-.011,.028,Color("3b5878"))
		_rivet(Vector2(x,-.084),.071,-.008)


func _bridge(width: float, depth: float) -> void:
	_rect(Vector2.ZERO,Vector2(width,depth),-.072,Color("8e4533"))
	for i in 18:
		var y := (i-8.5)*depth/18.
		_plate(Vector2(0,y),Vector2(width-.22,depth/18.-.019),-.066,-.012,.034,Color(["e89a52","f8b661","eaa057"][i%3]))
		for side in [-1.,1.]:
			_rect(Vector2((width*.5-.14)*side,y),Vector2(.28,depth/18.),-.005,Color("ffeea8" if i%2 else "ed5b36"))
			_rivet(Vector2((width*.5-.37)*side,y),.041,-.008)
	for s in [-1.,1.]:
		for i in 2:
			_chevron(Vector2(.0,s*(2.61+i*.53)),.5,.21*s,.138*s,-.006,Color("fff2b8"))


func _rivet(center: Vector2, radius: float, z: float) -> void:
	_regular(center,radius,8,z,Color("384359"))
	_regular(center+Vector2(0,.012),radius*.78,8,z+.006,Color("c8e0e1"))


func _chevron(center: Vector2, radius: float, rise: float, thickness: float, z: float, color: Color) -> void:
	var tip := Vector3(center.x,center.y+.65*rise+.5*thickness,z)
	for side in [-1.,1.]:
		var corner := tip + Vector3(side*radius,-rise,0)
		var offset := Vector3.DOWN*thickness
		_quad(tip,corner,corner+offset,tip+offset,color)


func _regular(center: Vector2, r: float, count: int, z: float, color: Color) -> void:
	var p := Vector3(center.x,center.y,z)
	for i in count:
		var a := TAU*i/count
		var b := TAU*(i+1)/count
		_tri(p,p+Vector3(cos(a),sin(a),0)*r,p+Vector3(cos(b),sin(b),0)*r,color)


func _star(center: Vector2, r: float, z: float, color: Color) -> void:
	var p := Vector3(center.x,center.y,z)
	for i in 5:
		var a := PI*.5 + TAU*i/5.
		var b := a + TAU/10.
		var c := a + TAU/5.
		var mid := p + Vector3(cos(b),sin(b),0)*r*.49
		_tri(p,p+Vector3(cos(a),sin(a),0)*r,mid,color)
		_tri(p,mid,p+Vector3(cos(c),sin(c),0)*r,color)


func _rect(center: Vector2, size: Vector2, z: float, color: Color) -> void:
	var c := Vector3(center.x,center.y,z)
	var x := Vector3.RIGHT*size.x*.5
	var y := Vector3.UP*size.y*.5
	_quad(c-x-y,c+x-y,c+x+y,c-x+y,color)


func _plate(center: Vector2, size: Vector2, low: float, top: float, bevel: float, color: Color, angle: float=0.) -> void:
	var c := Vector3(center.x,center.y,top)
	var u := Vector3(cos(angle),sin(angle),0)
	var v := Vector3(-sin(angle),cos(angle),0)
	var x := u*size.x*.5
	var y := v*size.y*.5
	var a := x - u*bevel
	var b := y - v*bevel
	var p := Vector3(center.x,center.y,low)
	_quad(c-a-b,c+a-b,c+a+b,c-a+b,color)
	_quad(p-x-y,p+x-y,c+a-b,c-a-b,color.darkened(.17))
	_quad(p+x-y,p+x+y,c+a+b,c+a-b,color.darkened(.08))
	_quad(p+x+y,p-x+y,c-a+b,c+a+b,color.lightened(.08))
	_quad(p-x+y,p-x-y,c-a-b,c-a+b,color)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	_tri(a,b,c,tint)
	_tri(a,c,d,tint)


func _tri(a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
	var n := (b-a).cross(c-a).normalized()
	var reverse := n.z < 0.
	if reverse:
		n = -n
	_vertices.append(_face*a)
	_vertices.append(_face*(b if reverse else c))
	_vertices.append(_face*(c if reverse else b))
	for i in 3:
		_normals.append(_face.basis*n)
		_colors.append(tint)


func _bake() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	_vertices.clear()
	_normals.clear()
	_colors.clear()
	return mesh

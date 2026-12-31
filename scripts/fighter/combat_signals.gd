extends MeshInstance3D
## A single, rig-local draw call for anticipation lines and recovery stars.
## The only clock is the supplied pose. A game pause freezes the entire effect.

const SkillPose = preload("res://scripts/fighter/skill_pose.gd")
var _batch := ImmediateMesh.new()
var _right := Vector3.RIGHT
var _up := Vector3.UP
var _eye := Vector3.BACK
var _armed := false
var _shock := .0
var _clock := .0
var _left := Vector3.ZERO
var _right_fist := Vector3.ZERO


func _init() -> void:
	mesh = _batch
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.vertex_color_use_as_albedo = true
	ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	ink.render_priority = 5
	material_override = ink
	visible = false


func _point(p: Vector3, col: Color) -> void:
	_batch.surface_set_color(col)
	_batch.surface_add_vertex(p)


func _stroke(a: Vector3, b: Vector3, width: float, color: Color, tail: float = 1.) -> void:
	var axis := _eye.cross(b-a).normalized()*width
	var end := Color(color,color.a*tail)
	_point(a-axis,color)
	_point(a+axis,color)
	_point(b-axis*tail,end)
	_point(b-axis*tail,end)
	_point(a+axis,color)
	_point(b+axis*tail,end)


func _star(at: Vector3, size: float, spin: float, alpha: float) -> void:
	# Two nested, faceted stars. The angled glint stays on the sunward edge
	# while the points turn towards the camera independently of the head.
	var dark := Color(Color("964910"),alpha)
	var core := Color(Color("fff89c"),alpha)
	var sun := Color(Color("ffe716"),alpha)
	var shade := Color(Color("ffa611"),alpha)
	var a := _up*cos(spin)+_right*sin(spin)
	for i in 10:
		var angle := spin + (i+1)*TAU/10.
		var b := (_up*cos(angle)+_right*sin(angle))*(.49 if i%2 == 0 else 1.)
		var col := sun if (a+b).dot(_up-_right) > .0 else shade
		_point(at+a*size,dark)
		_point(at+b*size,dark)
		_point(at+b*size*.77,dark)
		_point(at+b*size*.77,dark)
		_point(at+a*size*.77,dark)
		_point(at+a*size,dark)
		_point(at,core)
		_point(at+a*size*.80,col)
		_point(at+b*size*.80,col)
		a = b


func _stars(head: Vector3, u: float, wall_left: float = 0.) -> void:
	var grow := .6+.4*smoothstep(.0,.11,u)
	var fade := 1.-smoothstep(.78,1.,u)
	var phase := u*.88
	if wall_left>0.:
		phase = -wall_left*1.56
		fade = smoothstep(.0,.12,wall_left)
		grow = 1.16
	var center := head + Vector3.UP*(1.04+.08*sin(PI*u))
	var radius := .74+.13*sin(PI*u)
	for i in 3:
		var angle := TAU*(float(i)/3.+phase)
		var tip := center + Vector3(cos(angle),.15*sin(angle*2.0),sin(angle))*radius
		var p := tip
		for j in 9:
			var q := angle-.136*(j+1)
			var next := center + Vector3(cos(q),.15*sin(q*2.0),sin(q))*radius
			_stroke(p,next,.035*(1.-j/10.),Color(Color("ffe365"),(.89-.076*j)*fade),.89)
			p = next
		var r := (.226+.034*sin(3.*angle))*grow*sqrt(fade)
		_star(tip+_eye*.04,r,angle*1.12,fade)
		_stroke(tip+_up*r*.15-_right*r*.30,tip+_up*r*.38-_right*r*.12,.016,Color(Color.WHITE,fade),.61)


func _wind(center: Vector3, amount: float, tint: Color, twist: float) -> void:
	# From loose arcs into a compact coil. Draw in the plane normal to
	# each vortex, letting the fighter pass in front of its far side.
	var lit := tint.lerp(Color.WHITE,.66)
	var radius := .45 + .54*(1.-amount)
	for i in 4:
		var a := TAU*i/4.+twist
		var start := center+(_right*cos(a)+_up*sin(a))*radius*.76
		for j in 6:
			var k := float(j+1)/6.
			var phase := a-.91*k
			var v := _right*cos(phase)+_up*sin(phase)
			var end := center+v*radius*(.76+.38*k)-_eye*(k*.24)
			var ink := lit.lerp(tint,k)
			_stroke(start,end,.031*(1.1-k),Color(ink,amount*(1.-.52*k)),.81)
			start = end


func _ice_trace(lead: Vector3, arm: int, cast: float) -> void:
	# Reconstruct the arc from cast time rather than from frame history.
	# Even when a snapshot skips poses the ribbon still meets the glove.
	var fade := smoothstep(.21,.34,cast)*(1.-smoothstep(.85,1.,cast))
	if fade<=0.:
		return
	var last := lead
	for j in 20:
		var u := (j+1)/20.
		var at := SkillPose.frost_wrist(cast-.48*u)
		at.x *= arm
		var width := (.055-.047*u)*fade
		_stroke(last,at,width,Color(Color("24cdff"),.79*fade*(1.-u)),.95)
		_stroke(last,at,width*.51,Color(Color("e8ffff"),fade*(1.-u)),.95)
		last=at


func electricity(armed:bool, shock:float, dt:float, left:Vector3, right:Vector3) -> void:
	_armed=armed
	_shock=shock
	_clock=fmod(_clock+dt,16.) if armed or shock>0. else .0
	_left=left
	_right_fist=right


func _arc_bolt(start:Vector3, end:Vector3, width:float, seed:float, alpha:float) -> void:
	# A dark edge holds the white filament against sunlit sand and ice.
	var axis := _eye.cross(end-start).normalized()
	var a := start
	for i in 5:
		var u := (i+1)*.2
		var amplitude := (2.15+.75*sin(seed+float(i)*1.79))*width
		var b := start.lerp(end,u)
		if i<4:
			b+=axis*amplitude*(1. if i%2==0 else -1.)
		var overlap := (b-a).normalized()*width*.35
		_stroke(a-overlap,b+overlap,width*1.31,Color(Color("9a5200"),.87*alpha))
		_stroke(a-overlap,b+overlap,width,Color(Color("ffe32e"),alpha))
		_stroke(a-overlap,b+overlap,width*.48,Color(Color("ffffef"),alpha))
		a=b


func _electric(head:Vector3) -> void:
	var seed := floorf(_clock*21.)
	if _armed:
		for h:float in [-1.,1.]:
			var hand := _left if h<0. else _right_fist
			for i in 2:
				var a := h*(_clock*6.+i*PI)
				var radial := _right*cos(a)+_up*sin(a)
				var tangent := _up*cos(a)-_right*sin(a)
				var center := hand+radial*.34+_eye*.14
				_arc_bolt(center-tangent*.23,center+tangent*.23,.026,seed+i,.96)
	if _shock<=0.:
		return
	var fade := smoothstep(.0,.08,_shock)
	for i in 7:
		var a := TAU*i/7.+_clock*2.4+.13*sin(seed+i)
		var radial := _right*cos(a)+_up*sin(a)
		var tangent := _up*cos(a)-_right*sin(a)
		var length := 1.14+.28*sin(3.7*i+seed*1.2)
		var start := head+radial*.57+_eye*.31
		var tip := head+radial*length+tangent*.21+_eye*.18
		_arc_bolt(start,tip,.06,seed+i*1.7,fade)
		if i%2==0:
			var fork := start.lerp(tip,.43)
			_arc_bolt(fork,fork+radial*.21-tangent*.39,.034,seed-i,fade*.87)
			_stroke(tip-radial*.14,tip+radial*.14,.045,Color(Color.WHITE,fade),.05)
			_stroke(tip-tangent*.14,tip+tangent*.14,.042,Color(Color.WHITE,fade),.05)


func sample(head: Vector3, lead: Vector3, tint: Color, arm: int, recovery: float, dive: float,
		cast: float, pull: float, wall_left:float=0., ice_trace:=false) -> void:
	visible = wall_left>0. or recovery>=0. or dive>0. or cast>0. or pull>.02 or _armed or _shock>0.
	if not visible:
		return
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam:
		var axes := global_basis.orthonormalized().transposed()*cam.global_basis
		_right = axes.x
		_up = axes.y
		_eye = axes.z
	_batch.clear_surfaces()
	_batch.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	if wall_left>0.:
		_stars(head,.5,wall_left)
	elif recovery >= 0.:
		_stars(head,recovery)
	elif dive>0.:
		var flash := smoothstep(.0,.4,dive)
		for i in 7:
			var a := TAU*i/7.+.42*dive
			var root_pos := head+Vector3(cos(a),-.36,sin(a))*(.91+.14*sin(a*4.))
			var height := .31+.74*dive+.19*sin(a*3.)
			_stroke(root_pos,root_pos+Vector3.UP*height,.046,Color(Color("ffda3a"),flash),.0)
	elif cast>0.:
		var intensity := smoothstep(.0,.31,cast)*(1.-smoothstep(.79,1.,cast))
		_wind(head,intensity*(.74+.26*sin(PI*cast)),tint,arm*cast*4.7)
		if ice_trace:
			_ice_trace(lead,arm,cast)
	elif pull>.02:
		_wind(lead,pull,tint,arm*pull*2.8)
	if _armed or _shock>0.:
		_electric(head)
	_batch.surface_end()

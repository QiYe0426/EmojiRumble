extends RefCounted
## World-space range contours. Each line faces the camera; the geometry
## itself uses the same arena coordinates and radii as the hit tests.
const Rules = preload("res://match.gd")
const Cover = preload("res://cover.gd")
var _mesh: ImmediateMesh
var _eye := Vector3.BACK
var _ink: Color
var _open := false
var _source := Vector3.ZERO
var _blocks: Array[AABB] = []


func begin(mesh: ImmediateMesh, camera: Camera3D, color: Color) -> void:
	_mesh = mesh
	_eye = camera.global_basis.z if camera else Vector3.BACK
	_ink = color
	_open = false


func finish() -> void:
	if _open:
		_mesh.surface_end()
		_open = false


func _line(a: Vector3, b: Vector3, width: float, alpha: float, bright := .0) -> void:
	for box in _blocks:
		if box.intersects_segment(_source,(a+b)*.5) != null:
			return
	var cross := _eye.cross(b-a)
	if cross.length_squared()<.000001:
		return
	var side := cross.normalized()*width
	if not _open:
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		_open = true
	_mesh.surface_set_color(Color(_ink.lerp(Color.WHITE,bright),alpha))
	_mesh.surface_add_vertex(a-side)
	_mesh.surface_add_vertex(a+side)
	_mesh.surface_add_vertex(b+side)
	_mesh.surface_add_vertex(b+side)
	_mesh.surface_add_vertex(b-side)
	_mesh.surface_add_vertex(a-side)


func _arc(center: Vector3, x: Vector3, y: Vector3, r: float, strength: float, start := .0, span := TAU, dashed := false) -> void:
	var steps := clampi(ceili(span*r/.48),10,64)
	var prev := center+(x*cos(start)+y*sin(start))*r
	for i in steps:
		var angle := start+span*float(i+1)/steps
		var next := center+(x*cos(angle)+y*sin(angle))*r
		if not dashed or i%3!=2:
			_line(prev,next,.009+.019*strength,strength,.26*strength)
		prev=next


func _clip(origin:Vector3,reach:float) -> void:
	_source = origin
	_blocks.clear()
	for box: AABB in Cover.Forts.BLOCKS:
		if Cover.within(box,origin,reach) and box.end.y>=origin.y-reach and box.position.y<=origin.y+reach:
			_blocks.append(box)


func contact(eye: Vector3, center: Vector3, radius: float, windup: bool) -> void:
	_clip(center,radius)
	var delta := center-eye
	var axis := delta.normalized()
	var side := axis.cross(Vector3.UP).normalized()
	if side.is_zero_approx():
		side = Vector3.RIGHT
	# A single dashed track points at the selected fighter. Only the
	# small sphere at the end hurts nearby opponents.
	var d := .74
	while d < delta.length()-.78:
		_line(eye+axis*d,eye+axis*minf(d+.18,delta.length()-.78),.022,.75,.31)
		d+=.32
	var energy := .83 if windup else .51
	_arc(center,Vector3.RIGHT,Vector3.BACK,radius,energy,.0,TAU,true)
	_arc(center,side,Vector3.UP,radius,energy*.67,.0,TAU,true)
	# Four short ticks remain readable when looking along the strike axis.
	for i in 4:
		_arc(center,side,Vector3.UP,radius,.96,PI*(.5*i+.175),PI*.15)


func straight(eye:Vector3, dir:Vector3, reach:float, radius:float, windup:bool) -> void:
	var length := Cover.clearance(eye,dir,reach,.03)
	if length<.05:
		return
	var side := dir.cross(Vector3.UP).normalized()
	var target := eye+dir*length
	contact(eye,target,radius,windup)
	_clip(eye,length+radius)
	# Parallel rails and forward chevrons replace the auto-aim fan.
	for sign_x in [-1.,1.]:
		var offset:Vector3 = side*sign_x*radius
		_line(eye+offset,target+offset,.017,.60,.27)
		var d := minf(1.45,length*.78)
		while d<length-.20:
			var point := eye+dir*d+offset
			_line(point-dir*.24-side*sign_x*.13,point,.035,.88,.45)
			d+=1.30

func cast(f: Rules.Fighter, dir: Vector3, progress: float) -> void:
	var base := f.p+Vector3.UP
	var length := Rules.special_length(base,dir,f.skin)
	if length < .04:
		return
	var side := dir.cross(Vector3.UP).normalized()
	var up := Vector3.UP
	var pulse := .14+.85*progress
	var bright := .63+.27*progress
	var dome := f.skin==4 and f.grounded
	if dome:
		base=f.p+up*.06
	var rim := Rules.cone_radius(f.skin,length) if f.skin==1 or f.skin==3 else .0
	_clip(base,sqrt(length*length+rim*rim))
	if f.skin==0 or f.skin==4:
		_arc(base,side,dir,length,bright)
		var arc := PI if dome else TAU
		_arc(base,side,up,length,.51,.0,arc,true)
		_arc(base,dir,up,length,.51,.0,arc,true)
		var phase := (1.-progress)*PI*.43
		_arc(base+up*length*sin(phase),side,dir,length*cos(phase),.48)
		return
	if f.skin==1:
		# Both cones start at the caster. The solid inner rim hurts and
		# the violet outer shell only draws victims toward the axis.
		var tint := _ink
		var tip := base+dir*length
		for band in 2:
			var r := rim if band==0 else Rules.cone_radius(1,length,true)
			_ink = tint.lerp(Color("bd5bff"),.52) if band==0 else tint
			_source = tip
			_arc(_source,side,up,r,bright)
			_source = base.lerp(tip,pulse)
			_arc(_source,side,up,r*pulse,.57,.0,TAU,true)
			for j in 4:
				var radial := side*cos(j*PI*.5)+up*sin(j*PI*.5)
				_source=base.lerp(tip,.5)
				_line(base,tip+radial*r,.022,.73 if j%2==0 else .42)
		_ink=tint
		return
	var angle := deg_to_rad(Rules.SKILL_ANGLES[f.skin])
	var axial := length if f.skin==3 else length*cos(angle)
	var radius := rim if f.skin==3 else axial*tan(angle)
	var end := base+dir*axial
	_arc(end,side,up,radius,bright)
	_arc(base.lerp(end,pulse),side,up,radius*pulse,.54,.0,TAU,true)
	# Thin seams form a cone. Fire and charm terminate on a round cap,
	# while the freeze cone has a flat end perpendicular to the ray.
	for i in 6:
		var phi := TAU*i/6.
		var edge := end+(side*cos(phi)+up*sin(phi))*radius
		_line(base.lerp(edge,.09),edge,.021,.61 if i%3==0 else .29)
	if f.skin==3:
		_line(base+dir*.83,end,.017,.71,.62)
	else:
		_arc(base,dir,up,length,.59,-angle,angle*2.)
		_arc(base,dir,side,length,.59,-angle,angle*2.)

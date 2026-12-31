extends RefCounted
## World-space range contours. Each line faces the camera; the geometry
## itself uses the same arena coordinates and radii as the hit tests.
const Rules = preload("res://scripts/sim/match.gd")
const Cover = preload("res://scripts/sim/cover.gd")
var _mesh: ImmediateMesh
var _eye := Vector3.BACK
var _viewer := Vector3.ZERO
var _ink: Color
var _open := false
var _source := Vector3.ZERO
var _blocks: Array[AABB] = []

# Share the same clipped rays with the release flash. The centre may
# stop at a wall while the top and sides continue past it.
class IceLanes:
	const SIDES := 24
	static var _cache:Array[IceLanes] = []
	var origin:Vector3
	var axis:Vector3
	var centre:float
	var rays := PackedVector3Array()
	var depths := PackedFloat32Array()
	var inner := PackedFloat32Array()
	var cut:Dictionary[Vector3,float] = {}
	var faces:=PackedVector3Array()
	var rim:=PackedVector3Array()
	var splits_left:=144

	# Terrain and structures are fixed. Stationary aim, the release flash
	# and subsequent replay frames can reuse exactly the same clipped rays.
	static func sample(base:Vector3,dir:Vector3) -> IceLanes:
		for shot in _cache:
			if shot.origin==base and shot.axis==dir:
				return shot
		var lanes:=IceLanes.new(base,dir)
		if _cache.size()>=Rules.COUNT*2:
			_cache.pop_front()
		_cache.append(lanes)
		return lanes

	func _init(base:Vector3, dir:Vector3) -> void:
		origin=base
		axis=dir
		centre=Rules.special_length(base,dir,3)
		var side:=dir.cross(Vector3.UP).normalized()
		var up:=side.cross(dir).normalized()
		for i in SIDES:
			var phi:=TAU*i/SIDES
			var radial:=side*cos(phi)+up*sin(phi)
			rays.append(radial)
			depths.append(Rules.ice_lane_length(base,dir,radial))
			if i%3==0:
				inner.append(Rules.ice_lane_length(base,dir,radial*.5))

	func point(i:int, depth:float, fraction:=1.) -> Vector3:
		return origin+axis*depth+rays[i]*(fraction*Rules.cone_radius(3,depth))

	func tip(ray:Vector3) -> Vector3:
		var d:=cut[ray]
		return origin+axis*d+ray*Rules.cone_radius(3,d)

	# Refine only the edges spanning a depth jump. Neighbouring triangles
	# share their midpoint probes. Bound the work for moving aim.
	func _mid(a:Vector3,b:Vector3) -> Vector3:
		if absf(cut[a]-cut[b])<2. or a.distance_squared_to(b)<.012:
			return Vector3.INF
		var ray:=(a+b)*.5
		# Only the actual rim follows an arc. Projecting a diagonal back
		# onto the rim can reproduce the opposite vertex indefinitely.
		if a.length_squared()>.9999 and b.length_squared()>.9999 and a.dot(b)>.96:
			ray=ray.normalized()
		if not cut.has(ray):
			if cut.size()>=73:
				return Vector3.INF
			cut[ray]=Rules.ice_lane_length(origin,axis,ray)
		return ray

	func _triangle(a:Vector3,b:Vector3,c:Vector3,depth:=0) -> void:
		# A cached midpoint doesn't cost a ray, but still costs two
		# triangles. Bound subdivision independently of the ray budget.
		if depth<8 and splits_left>0:
			for edge in 3:
				var mid:=_mid(a,b)
				if mid!=Vector3.INF and not mid.is_equal_approx(c):
					splits_left-=1
					_triangle(a,mid,c,depth+1)
					_triangle(mid,b,c,depth+1)
					return
				var swap:=a
				a=b
				b=c
				c=swap
		if maxf(cut[a],maxf(cut[b],cut[c]))>0.:
			faces.append(a)
			faces.append(b)
			faces.append(c)

	func _rim_edge(a:Vector3,b:Vector3) -> void:
		var mid:=_mid(a,b)
		if mid==Vector3.INF:
			rim.append(a)
		else:
			_rim_edge(a,mid)
			_rim_edge(mid,b)

	func build_surface() -> void:
		if not rim.is_empty():
			return
		cut[Vector3.ZERO]=centre
		for i in SIDES:
			cut[rays[i]]=depths[i]
		for k in inner.size():
			cut[rays[k*3]*.5]=inner[k]
		for i in SIDES:
			_rim_edge(rays[i],rays[(i+1)%SIDES])
		for k in inner.size():
			var i:=k*3
			var j:=(i+3)%SIDES
			var a:=rays[i]*.5
			var b:=rays[j]*.5
			_triangle(Vector3.ZERO,a,b)
			_triangle(a,rays[i],rays[i+1])
			_triangle(a,rays[i+1],rays[i+2])
			_triangle(a,rays[i+2],b)
			_triangle(b,rays[i+2],rays[j])

func begin(mesh: ImmediateMesh, camera: Camera3D, color: Color) -> void:
	_mesh = mesh
	_eye = camera.global_basis.z if camera else Vector3.BACK
	_viewer = camera.global_position if camera else Vector3.ZERO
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

# The ice preview uses filled faces in the existing warning surface.
func _ice_quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3,tint:Color,other:Color) -> void:
	if not _open:
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		_open=true
	_mesh.surface_set_color(tint)
	_mesh.surface_add_vertex(a)
	if a==b:
		_mesh.surface_set_color(other)
		_mesh.surface_add_vertex(c)
		_mesh.surface_add_vertex(d)
		return
	_mesh.surface_add_vertex(b)
	_mesh.surface_set_color(other)
	_mesh.surface_add_vertex(c)
	_mesh.surface_add_vertex(c)
	_mesh.surface_add_vertex(d)
	_mesh.surface_set_color(tint)
	_mesh.surface_add_vertex(b)


func _ice_beam(base:Vector3, dir:Vector3, progress:float) -> void:
	var lanes:=IceLanes.sample(base,dir)
	lanes.build_surface()
	var cap:=Color(_ink,.11+.05*progress)
	var shade:=Color(_ink,.175+.072*progress)
	var glow:=Color(_ink.lerp(Color.WHITE,.72),.49)
	# Join the sampled endpoints directly. The preview has one continuous
	# front, one back and one side, without internal walls that stack alpha.
	for i in range(0,lanes.faces.size(),3):
		var a:=lanes.faces[i]
		var b:=lanes.faces[i+1]
		var c:=lanes.faces[i+2]
		var start:=base+a*Rules.ICE_BASE
		_ice_quad(start,start,base+b*Rules.ICE_BASE,base+c*Rules.ICE_BASE,cap,cap)
		var tip:=lanes.tip(a)
		_ice_quad(tip,tip,lanes.tip(b),lanes.tip(c),cap,cap)
	# The silhouette is brightest where the camera lies in a tangent plane.
	var view:=_viewer-base
	var axial:=view.dot(dir)
	var offset:=view-dir*axial
	var radius:=Rules.ICE_BASE+axial*(Rules.ICE_TIP-Rules.ICE_BASE)/Rules.ICE_BEAM_RANGE
	var band:=maxf(.22,offset.length()*.43)
	for i in lanes.rim.size():
		var a:=lanes.rim[i-1]
		var b:=lanes.rim[i]
		if lanes.cut[a]<=0. and lanes.cut[b]<=0.:
			continue
		var x:=1.-smoothstep(0.,band,absf(a.dot(offset)-radius))
		var y:=1.-smoothstep(0.,band,absf(b.dot(offset)-radius))
		_ice_quad(base+a*Rules.ICE_BASE,lanes.tip(a),base+b*Rules.ICE_BASE,lanes.tip(b),shade.lerp(glow,x),shade.lerp(glow,y))

func cast(f: Rules.Fighter, dir: Vector3, progress: float) -> void:
	var base := f.p+Vector3.UP
	var side := dir.cross(Vector3.UP).normalized()
	var up := side.cross(dir).normalized()
	if f.skin==3 and f.cast_pending and Rules.ice_duration(f.ice_charge)<=0.:
		var radius:=Rules.ICE_FAN_RANGE
		_clip(base,radius)
		_arc(base,side,dir,radius,.78,0.,PI)
		_arc(base,side,dir,radius*(.15+.85*f.ice_charge/Rules.ICE_CHARGE_MIN),.52,0.,PI,true)
		_line(base-side*radius,base+side*radius,.02,.7)
		_line(base+dir*.83,base+dir*radius,.018,.75)
		return
	if f.skin==3:
		_ice_beam(base,dir,progress)
		return
	var length := Rules.special_length(base,dir,f.skin)
	if length < .04:
		return
	var pulse := .14+.85*progress
	var bright := .63+.27*progress
	var dome := f.skin==4 and f.grounded
	if dome:
		base=f.p+up*.06
	var rim := Rules.cone_radius(f.skin,length) if f.skin==1 else .0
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
	var axial := length*cos(angle)
	var radius := axial*tan(angle)
	var end := base+dir*axial
	_arc(end,side,up,radius,bright)
	_arc(base.lerp(end,pulse),side,up,radius*pulse,.54,.0,TAU,true)
	# Fire and charm terminate on a round cap.
	for i in 6:
		var phi := TAU*i/6.
		var edge := end+(side*cos(phi)+up*sin(phi))*radius
		_line(base.lerp(edge,.09),edge,.021,.61 if i%3==0 else .29)
	_arc(base,dir,up,length,.59,-angle,angle*2.)
	_arc(base,dir,side,length,.59,-angle,angle*2.)

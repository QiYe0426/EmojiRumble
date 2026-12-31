extends MeshInstance3D
## A single ribbon mesh per active elimination, also recoverable from a snapshot.
const COLORS := [Color("ffb532"),Color("ac65ff"),Color("ff4b46"),Color("51eaff"),Color("90e440"),Color("ff67bc")]
const DURATION := 1.10
const WIDTH := [.39,.29,.17,.055]
const OPACITY := [.23,.82,.76,.95]
var _mesh:=ImmediateMesh.new()

func _ready() -> void:
	mesh=_mesh
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo=true
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.render_priority=4
	material_override=mat
	visible=false

static func path(origin:Vector3,dir:Vector3,q:float) -> Vector3:
	var distance:=q*(11.+10.*q)
	return origin+dir*distance+Vector3.UP*q*(14.+3.*q)

func _point(at:Vector3,color:Color) -> void:
	_mesh.surface_set_color(color)
	_mesh.surface_add_vertex(at)

func _triangle(a:Vector3,b:Vector3,c:Vector3,col:Color,edge:Color) -> void:
	_point(a,col)
	_point(b,edge)
	_point(c,col)

func _strip(a:Vector3,b:Vector3,x:Vector3,y:Vector3,first:Color,last:Color) -> void:
	_point(a-x,first)
	_point(b-y,last)
	_point(b+y,last)
	_point(b+y,last)
	_point(a+x,first)
	_point(a-x,first)

func _burst(at:Vector3,right:Vector3,up:Vector3,t:float,color:Color) -> void:
	if t<=0 or t>=1:
		return
	var growth:=1.0-(1.0-t)*(1.0-t)
	for i in 16:
		var angle:=TAU*i/16+0.14*sin(24.3*i)+t*0.14
		var radial:=right*cos(angle)+up*sin(angle)
		var tangent:=up*cos(angle)-right*sin(angle)
		var pos:=at+radial*(0.58+growth*(1.23+0.49*sin(4.1*i)))
		var wide:=tangent*(0.046+0.068*(1.0-t))
		var tip:=radial*(0.33+0.12*cos(2.71*i))*(1.0-t*t)
		var col:=Color(color if i%3 else Color("ffcf4e"),1.0-t*t)
		_triangle(pos-wide,pos-tip*1.62,pos+wide,col,Color(col,0))
		_triangle(pos-wide,pos+tip,pos+wide,col,Color(Color.WHITE,1.0-t))

func draw_flight(actor:Node3D,cam:Camera3D,at:Vector3,dir:Vector3,skin:int,age:float,highlight:=false) -> void:
	visible=age>.035 and age<DURATION
	actor.visible=age<.82
	if age>=DURATION:
		return
	var q:=clampf((age-.035)/.79,.0,1.)
	var center:=at+Vector3.UP
	var tip:=path(center,dir,q)
	var axis:=dir.cross(Vector3.UP).normalized()
	if axis.is_zero_approx():
		axis=Vector3.RIGHT
	var spin:=Basis(axis,TAU*1.33*q)*Basis(Vector3.UP,q*PI)
	var weight:=.026+.974*pow(1.-q,1.25 if highlight else 3.30)
	var stretch:=Vector3(1.0-0.21*sin(PI*q),1.0+0.37*sin(PI*q),1)*weight
	actor.basis=spin*Basis.from_scale(stretch)
	actor.position=tip-actor.basis.y
	if not visible:
		return
	_mesh.clear_surfaces()
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var normal:=cam.global_basis.z
	var along:=(dir*(11.+20.*q)+Vector3.UP*(14.+6.*q)).normalized()
	var right:=normal.cross(along).normalized()
	if right.is_zero_approx():
		right=cam.global_basis.x
	var up:=right.cross(normal).normalized()
	var color:Color=COLORS[skin]
	var fade:=1.0-smoothstep(.69,.98,age)
	var distance:=minf(.30,q)
	var growth:=smoothstep(0.0,0.12,q)
	var hot:=color.lerp(Color("fff4b5"),0.58)
	# Ribbons grow behind the head. Side braids lag the core and detach as
	# they cool. All layers and shock cones share the same surface.
	for band in 6:
		var braid:=band>=4
		var half:float=0.074 if braid else WIDTH[band]
		var tint:Color=color
		match band:
			0: tint=color.darkened(0.37)
			2: tint=hot
			3: tint=Color.WHITE
			5: tint=color.lightened(0.47)
		var alpha:float=0.92 if braid else OPACITY[band]
		var prev:=tip
		var old:=Vector3.ZERO
		var last:=Color(tint,0)
		for step in 16:
			var p:=float(step)/15
			var u:=q-distance*(1-p)
			var point:=path(center,dir,u)-normal*(0.52-band*0.042)
			var wave:=sin(28.0*u-age*7.0)
			var pressure:=growth*sqrt(p)*(.95+.08*wave)*(1.-.76*q)
			var opacity:=fade*p*alpha
			if braid:
				var sign_side:=1.0 if band==4 else -1.0
				point+=right*sign_side*growth*(.21+.40*sin(PI*p)+wave*.06)*(1.-.67*q)
				pressure*=sin(PI*p)*1.38
				opacity=fade*sin(PI*p)*alpha
			else:
				point+=right*wave*(1.0-p)*0.057
			var offset:=right*half*pressure
			var col:=Color(tint,opacity)
			if step>0:
				_strip(prev,point,old,offset,last,col)
			prev=point
			old=offset
			last=col
	_burst(center,right,up,(age-.035)/.31,color)
	# Expanding rings of escaping air remain visible as the body leaves the frame.
	for j in 7:
		var life:=(age-.04-j*.1)/.34
		if life<=0 or life>=1:
			continue
		var anchor:=path(center,dir,j*0.125)
		var outer:=0.54+1.03*life*(1.6-0.6*life)
		var width:=0.21*(1-life)
		for k in 22:
			if (k+j)%7==1:
				continue
			var angle:=TAU*k/22+life+j*1.6
			var a:=right*cos(angle)+up*sin(angle)*0.42
			var b:=right*cos(angle+0.285)+up*sin(angle+0.285)*0.42
			var col:=Color(Color.WHITE,0.87*(1-life))
			var end:=Color(color,0.41*(1-life))
			var size:=width*(0.67+0.27*sin(k*1.78))
			_strip(anchor+a*outer,anchor+b*outer,a*size,b*size*0.53,col,end)
			if (k+j)%5==0:
				var at_edge:=anchor+a*(outer+0.22)
				_triangle(at_edge-a*size,at_edge-up*0.73,at_edge+a*size,col,Color(color,0))
	var shine:=sin(PI*smoothstep(.71,DURATION,age))
	_burst(tip,right,up,(age-.81)/.27,hot)
	if shine>0:
		for k in 8:
			var a:=right*cos(PI*k/4)+up*sin(PI*k/4)
			var b:=a.cross(normal)*0.24*shine
			_triangle(tip-b,tip+a*shine*(2.15 if k%2==0 else 0.9),tip+b,Color.WHITE,Color(color,0.2))
	_mesh.surface_end()

extends RefCounted
## The two print shadows share the animated feature's vertices and uniforms.
## UV2.y selects Lagoon (1) or Afterglow (2). The original art stays at 0.
## All motion is a function of clip/contact time, including the free flight.

# Signed changes to width and height at the first impact. xy is the
# distant print, zw the nearer one. Positive values stretch the drawing.
const IMPACT_SHAPES := [
	Vector4(.26,-.36,-.23,.39), # Laugh: stretch the grin into a broad crescent.
	Vector4(.19,-.24,-.25,.40), # Devil: keep room for the tall wink.
	Vector4(.34,-.39,-.27,.47), # Rage: crush the brows toward the jaw.
	Vector4(.16,-.30,-.28,.29), # Ice: a firmer, shorter compression.
	Vector4(.25,-.33,-.19,.48), # Dizzy: stretch out the wave.
	Vector4(.19,-.23,-.21,.34), # Heart: keep the cleft in both hearts.
]

var _paint: ShaderMaterial
var _head: Node3D
var _skin: int
var _dark := Vector3.ZERO
var _edge := Vector3.ZERO
var _lift := 0.
var _hit := 0.


func _init(head:Node3D, skin:int, paint:ShaderMaterial) -> void:
	_head = head
	_skin = skin
	_paint = paint


# Build only once per cached drawing. No second set of animation tracks,
# per-frame mesh updates or extra draws on the combat rig.
static func laminate(data:Array, impact := false) -> void:
	var points:PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var pivots:PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
	var codes:PackedVector2Array = data[Mesh.ARRAY_TEX_UV2]
	var colors:PackedColorArray = data[Mesh.ARRAY_COLOR]
	var normals:PackedVector3Array = data[Mesh.ARRAY_NORMAL]
	var indices:PackedInt32Array = data[Mesh.ARRAY_INDEX]
	var first := points.size()
	var remap := PackedInt32Array()
	remap.resize(first)
	remap.fill(-1)
	for i in first:
		var channel := int(codes[i].x)
		# Keep blush, sparkles and the anger mark crisp. A tooth, tongue
		# or catchlight lives inside the silhouette and needs no extra mask.
		if channel == 4 or (channel < 5 and points[i].length() > 1.0076):
			continue
		var p := points[i]
		var r := clampf(.5+.71*p.x,0.,1.)
		var black := Color("1c4566").lerp(Color("4a204f"),r).lerp(Color("291029"),.51+.31*p.y)
		var rim := Color("097ec4").lerp(Color("7d31ae"),smoothstep(0.,.67,r)).lerp(
				Color("e32d58"),smoothstep(.48,.97,r))
		# When the layers separate, carry a wash of the same spectrum
		# into the outer edges of the dark impression.
		if impact:
			black = black.lerp(rim,0.55*smoothstep(.14,.57,absf(p.x)))
		var heart := channel >= 7
		# Hearts are already real props. The stencil only contributes the
		# two displaced colours during flight, never a third visible layer.
		if heart:
			colors[i] = black
			codes[i] = Vector2(channel,1.)
		remap[i] = points.size()
		for layer in range(2 if heart else 1,3):
			points.append(p)
			normals.append(normals[i])
			pivots.append(pivots[i])
			codes.append(Vector2(channel,layer))
			colors.append(black if layer == 1 else rim)
	if points.size() == first:
		return
	for i in range(0,indices.size(),3):
		var a := remap[indices[i]]
		var b := remap[indices[i+1]]
		var c := remap[indices[i+2]]
		if a<0 or b<0 or c<0:
			continue
		indices.append(a)
		indices.append(b)
		indices.append(c)
		if codes[indices[i]].x < 7.:
			indices.append(a+1)
			indices.append(b+1)
			indices.append(c+1)
	# The imported normal-map tangents no longer match the expanded arrays.
	# Screen prints are unshaded and only use the normal for combat fades.
	data[Mesh.ARRAY_TANGENT] = null
	data[Mesh.ARRAY_VERTEX] = points
	data[Mesh.ARRAY_NORMAL] = normals
	data[Mesh.ARRAY_COLOR] = colors
	data[Mesh.ARRAY_TEX_UV] = pivots
	data[Mesh.ARRAY_TEX_UV2] = codes
	data[Mesh.ARRAY_INDEX] = indices


static func _spring(t:float,hz:float,loss:float,length:float) -> float:
	if t<=0. or t>=length:
		return 0.
	return sin(TAU*hz*t)*exp(-loss*t)*(1.-smoothstep(.81*length,length,t))


static func _peak(t:float,c:float,w:float) -> float:
	return 1.-smoothstep(0.,w,absf(t-c))


func _apply(shape := Vector4.ONE) -> void:
	_paint.set_shader_parameter("ink_shape",shape)
	_paint.set_shader_parameter("ink_dark",Vector4(_dark.x,_dark.y,_dark.z,_lift))
	_paint.set_shader_parameter("ink_edge",Vector4(_edge.x,_edge.y,_edge.z,0.))


func _set_pair(dark:Vector3,edge:Vector3) -> void:
	# Thin underprint at rest, wider split at the limits of the spring.
	_dark = Vector3(-.008,-.021,0.) + dark*.62
	_edge = Vector3(-.014,-.039,0.) + edge
	_lift = 0.
	_apply()


func sample(clip:StringName,t:float,contact:float,width:float,side:float) -> void:
	_set_pair(_motion(clip,t,contact,width,side),_motion(clip,t-.019,contact,width,side))


func _motion(clip:StringName,t:float,contact:float,width:float,side:float) -> Vector3:
	var phase := .31*_skin
	if contact >= 0.:
		var age := t-contact
		var weight := clampf(width/.174,.46,1.24)
		var strike := _spring(age+.26*width, .74/width, .83/width, width*4.)
		var load := _peak(age,-width,.96*width)
		var up := _spring(age+.10*width,.83/width,.96/width,3.8*width)
		if clip == &"Shockwave":
			return Vector3(.037*strike,.111*load-.184*strike,.04*up)
		if clip == &"Skill":
			side = -1. if _skin in [1,3,5] else 1.
			weight *= 1.+.09*sin(phase*3.)
		return Vector3(side*(.067*load-.171*strike),.103*up-.032*load,.057*side*strike)*weight
	match clip:
		&"Idle":
			var u := t*TAU/2.4+phase
			return Vector3(.015*sin(u),.018*sin(2.*u-1.)+.007*sin(4.*u),0.)
		&"Run", &"Climb":
			var u := t*TAU/(.8 if clip==&"Run" else 1.6)+phase
			return Vector3(-.054*cos(u-.42),.068*sin(2.*u-.74),.036*sin(u))
		&"Jump":
			return Vector3(.0,-.091*_peak(t,.245,.21)+.095*_peak(t,.69,.188),.0)+_landing(t-.866)
		&"Bleed":
			var kick := 0.
			for beat in [.154,.691,1.252]:
				kick += _spring(t-beat+.052,3.58,5.42,.515)
			return Vector3(-.065,-.116,.039)*kick
		&"Stun":
			var u := t*TAU*.5+phase
			return Vector3(-.105*cos(u*2.),.075*sin(u*4.),.069*sin(u*2.))*smoothstep(
					0.,.24,t)*(1.-smoothstep(1.62,2.,t))
		&"Hit":
			return _rattle(t)
		&"Freeze":
			return Vector3(.019,-.138,.018)*_spring(t-1.98,4.06,5.25,.417)
		&"Trick", &"Signature":
			var duration := 4. if clip==&"Trick" else 2.4
			var u := TAU*t/duration+phase
			var accent := .0
			if clip==&"Trick" and _skin==0:
				for beat in [.537,.758,1.007,1.322,1.538,1.861,2.469,2.802,3.099,3.39]:
					accent += .099*_spring(t-beat,4.12,7.25,.316)
			return Vector3(.044*sin(u*2.),.052*sin(u*3.)+accent,.036*cos(u*3.))*smoothstep(
					0.,.2,t)*(1.-smoothstep(duration-.21,duration,t))
	return Vector3.ZERO


static func _landing(age:float) -> Vector3:
	return Vector3(.035*_spring(age-.007,3.24,2.71,.862),
			-.221*_spring(age,3.24,1.97,.892),.019*_spring(age,3.24,3.,.75))


func landed(age:float,still_in_jump:bool) -> void:
	# Live Jump cuts to locomotion after 150 ms. Keep the oscillation
	# on the landing clock across that cut, even if the actor stops moving.
	var elapsed := age*1.28
	if still_in_jump:
		_set_pair(_landing(elapsed),_landing(elapsed-.019))
	else:
		_dark += .62*_landing(elapsed)
		_edge += _landing(elapsed-.019)
		_apply()


func frozen(t:float) -> void:
	var wave := TAU*t*(5.25+.37*_skin)
	var chill := Vector3(.027*sin(wave),.023*cos(wave),.016*sin(wave-.34))
	var shock := Vector3(.026,-.123,.041)*_spring(t,4.38,6.4,.54)
	_set_pair(chill+shock,chill*.84+shock)


static func _rattle(t:float) -> Vector3:
	return Vector3(.18*_spring(t-.566,3.04,3.24,.873),
			-.201*_spring(t-.652,3.78,3.53,.818),.104*_spring(t-.605,3.4,4.14,.77))


func impact(u:float) -> void:
	_hit = .13+u*1.37
	var pull := Vector3(-.08,-.072,.047)*_peak(u,.056,.115)
	_dark = Vector3(-.008,-.021,0.) + .62*(pull+_rattle(_hit))
	_edge = Vector3(-.014,-.039,0.) + pull+_rattle(_hit-.019)
	_lift = smoothstep(0.,.101,u)*(1.-smoothstep(.216,.397,u))
	# The outer echo spreads first. The inner one stands tall a beat
	# later, then the two swap proportions on the return stroke.
	var spread := _peak(u,.103,.103)-.76*_peak(u,.216,.099)+.42*_peak(u,.320,.077)
	var squeeze := _peak(u,.133,.131)-.82*_peak(u,.250,.087)+.34*_peak(u,.342,.055)
	var shape: Vector4 = IMPACT_SHAPES[_skin]*Vector4(spread,spread,squeeze,squeeze)
	_apply(Vector4.ONE+shape)
	align(1.)


func align(hit_x:float) -> void:
	if _lift <= 0.:
		return
	# Launch away from the incoming motion, independent of the compressed
	# head. The near print uses this same axis and destination.
	var side := 1. if hit_x < -.12 else -1.
	var pos := Vector3(1.496*side,.061+.152*sin((_hit-.143)*9.),-.203)
	var spin := -side*(.145-.67*(_hit-.309))
	var scale := Vector3(.754,.804,.158)
	var flight := Transform3D(Basis(Vector3.BACK,spin).scaled(scale),pos)
	flight = Transform3D(_head.basis.inverse(),Vector3.ZERO)*flight
	_paint.set_shader_parameter("ink_flight",flight)
	_paint.set_shader_parameter("ink_edge",Vector4(_edge.x,_edge.y,_edge.z,side))

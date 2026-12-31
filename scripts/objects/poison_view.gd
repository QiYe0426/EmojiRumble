extends Node3D
## The cloud is stationary after release. Ground casts have an oily footprint
## and upper dome. In the air the emitter fills both halves of the sphere.
const Rules = preload("res://scripts/sim/match.gd")
const Cover = preload("res://scripts/sim/cover.gd")
const Land = preload("res://scripts/sim/island_geo.gd")
const RAYS := 88
const RINGS := 15
const BUBBLES := 40

const CANOPY := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform float clock;
uniform float beat;
uniform float fade;
uniform bool airborne;
uniform vec3 low_corner[16];
uniform vec3 high_corner[16];
uniform int box_count;
varying vec3 local_point;
varying vec3 world_offset;

void vertex() {
	local_point = VERTEX;
	world_offset = mat3(MODEL_MATRIX)*VERTEX;
}

void fragment() {
	vec3 p = normalize(local_point);
	if (!airborne && p.y < .0) { discard; }
	// Intersect the same cover slabs as the authoritative damage ray.
	vec3 eye = vec3(0.,airborne ? 0. : .08,0.);
	vec3 d = world_offset - eye;
	vec3 inv = (step(vec3(0.),d)*2.-1.) / max(abs(d),vec3(.00001));
	for (int i=0; i<box_count; i++) {
		vec3 a = (low_corner[i]-eye)*inv;
		vec3 b = (high_corner[i]-eye)*inv;
		vec3 lo = min(a,b);
		vec3 hi = max(a,b);
		if (max(max(lo.x,lo.y),max(lo.z,0.)) <= min(min(hi.x,hi.y),min(hi.z,1.))) { discard; }
	}
	float v = abs(dot(normalize(NORMAL),VIEW));
	float rim = pow(1.-v,3.);
	float y = abs(p.y);
	float a = atan(p.z,p.x+.000001);
	float ripple = .02*sin(a*7.+clock*2.)+.01*cos(a*11.-clock*3.);
	float wave = 1.-smoothstep(.009,.043,abs(y-(beat*1.13-.09+ripple)));
	float cells = sin(p.x*17.+p.z*6.2+clock*.72)*cos(p.y*11.1+p.x*4.7-clock*1.9);
	float base = 1.-smoothstep(.008,.027,y);
	float belt = step(.33,fract(3.81972*a-.27*clock))*(1.-smoothstep(.004,.011,abs(y-.07)));
	vec3 acid = vec3(.78,1.,.25);
	vec3 mist = mix(vec3(.43,.04,.68),vec3(.72,.24,.9),.48+.46*cells);
	vec3 ink = mix(mist,vec3(.91,.69,1.),rim*.93+wave*.24);
	ink = mix(ink,acid,max(max(base,belt),wave*.78));
	float opacity = .067+.026*cells+.46*rim+.17*wave+.40*base+.35*belt;
	ALBEDO = OUTPUT_IS_SRGB ? ink : pow(ink,vec3(2.2));
	ALPHA = fade*opacity*(FRONT_FACING ? 1. : .59);
}
"""

const POOL := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform float clock;
uniform float beat;
uniform float fade;
void fragment() {
	vec2 p = UV;
	float r = length(p);
	float a = atan(p.y,p.x+.00001);
	float aa = clamp(fwidth(r)*.42,.001,.013);
	float fumes = .5 + .22*sin(13.*p.x+1.77*clock+sin(8.*p.y))
		+ .17*sin(17.*p.y-2.2*clock+cos(12.*p.x)) + .11*cos(19.*r+clock*3.);
	float wave = 1.-smoothstep(.012,.052,abs(r-beat));
	float pulse = (1.-beat)*(1.-beat);
	vec3 plum = vec3(.19,.035,.35);
	vec3 acid = vec3(.74,1.,.08);
	vec3 toxin = mix(plum,vec3(.61,.105,.83),fumes);
	toxin = mix(toxin,vec3(.80,.41,.96),wave*.76);
	float alpha = .44+.20*fumes+.16*wave+.08*pulse;
	// A dark keyline and luminous rim stay distinct on bright grass. UV2.x
	// is radial progress to the clipped limit, including walls and slopes.
	float edge = (1.-UV2.x)*UV2.y;
	float key = 1.-smoothstep(.063-aa,.067+aa,edge);
	float border = 1.-smoothstep(.012-aa,.014+aa,abs(edge-.026));
	float teeth = step(.39,fract(a*3.81972+clock*.29))*
		(1.-smoothstep(.006-aa,.007+aa,abs(edge-.057)));
	toxin = mix(toxin,vec3(.16,.025,.29),key);
	toxin = mix(toxin,acid,max(border,teeth*.86));
	alpha = max(alpha,key*.93);
	// Four small skull stencils on the film keep the danger legible at rest.
	vec2 q = abs(p);
	if (q.x > q.y) { q = q.yx; }
	q = (q-vec2(0.,.75))*vec2(9.,-9.);
	float skull = min(length(q-vec2(0.,.12))-.74,max(q.x-.44,abs(q.y+.52)-.28));
	float holes = min(length(q-vec2(.306,.04))-.189,length(q-vec2(0.,-.29))-.098);
	holes = min(holes,max(abs(q.x-.16)-.048,abs(q.y+.73)-.17));
	float cut = 1.-smoothstep(-.05,.05,max(skull,-holes));
	toxin = mix(toxin,plum,1.-smoothstep(.042,.12,skull));
	toxin = mix(toxin,acid,cut);
	alpha = max(alpha,.90*(1.-smoothstep(.042,.12,skull)));
	toxin = mix(toxin,acid,pulse*.21);
	ALBEDO = OUTPUT_IS_SRGB ? toxin : pow(toxin,vec3(2.2));
	ALPHA = alpha*fade;
}
"""

const VAPOUR := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform float clock;
uniform float beat;
uniform float fade;
varying float age;
varying float phase;
varying float mist;
void vertex() {
	phase = INSTANCE_CUSTOM.x;
	mist = INSTANCE_CUSTOM.w;
	age = fract(phase*1.592+clock*(.76+.39*fract(phase*3.77)));
	vec3 spot = MODEL_MATRIX[3].xyz;
	float rise = age*age*.55+age*.45;
	spot.y += .06 + rise*INSTANCE_CUSTOM.z;
	spot.xz += vec2(sin(age*6.+phase),cos(age*4.+phase))*.078;
	vec4 eye = VIEW_MATRIX*vec4(spot,1.);
	float radius = INSTANCE_CUSTOM.y*(.72+.28*sin(3.14*age)+.25*(1.-fade));
	eye.xy += VERTEX.xy*vec2(1.,1.-mist*.42)*radius;
	POSITION = PROJECTION_MATRIX*eye;
}
void fragment() {
	vec2 p = UV*2.-1.;
	float life = smoothstep(.0,.16,age)*(1.-smoothstep(.72,1.,age));
	float r = length(p);
	vec3 tone;
	float opacity;
	if (mist > .5) {
		float curl = .085*sin(p.x*8.+phase+age*5.)+.11*sin(p.y*6.+phase);
		tone = mix(vec3(.41,.07,.68),vec3(.81,.49,.98),age);
		opacity = (1.-smoothstep(.15,.90,r+curl))*.42;
	} else {
		float aa = clamp(fwidth(r)*.52,.02,.14);
		float rim = 1.-smoothstep(.064-aa,.085+aa,abs(r-.78));
		float gloss = 1.-smoothstep(.076-aa,.09+aa,abs(r-.54));
		gloss *= smoothstep(.46,.66,-p.x-p.y);
		tone = mix(vec3(.38,.035,.57),vec3(.71,.99,.10),max(rim,smoothstep(-.25,.85,p.y)*.41));
		tone = mix(tone,vec3(1.),gloss);
		opacity = max(max(gloss,rim),.45*(1.-smoothstep(.81,.96,r)));
	}
	ALBEDO = OUTPUT_IS_SRGB ? tone : pow(tone,vec3(2.2));
	ALPHA = opacity*life*fade*(.88+.12*(1.-beat));
}
"""

static var _pool_shader: Shader
static var _mist_shader: Shader
static var _canopy_shader: Shader
static var _sphere: SphereMesh
var _dome := MeshInstance3D.new()
var _shell := ShaderMaterial.new()
var _air := false
var _pool := MeshInstance3D.new()
var _spray := MultiMeshInstance3D.new()
var _field := ShaderMaterial.new()
var _gas := ShaderMaterial.new()
var _where := Vector3.INF
var _time := 0.0
var _left := 0.0


func _ready() -> void:
	if not _pool_shader:
		_pool_shader = Shader.new()
		_pool_shader.code = POOL
		_mist_shader = Shader.new()
		_mist_shader.code = VAPOUR
		_canopy_shader = Shader.new()
		_canopy_shader.code = CANOPY
		_sphere = SphereMesh.new()
		_sphere.radius = 1.
		_sphere.height = 2.
		_sphere.radial_segments = 44
		_sphere.rings = 22
	_shell.shader = _canopy_shader
	_shell.render_priority = 1
	_dome.mesh = _sphere
	_dome.material_override = _shell
	_dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_dome)
	_field.shader = _pool_shader
	_pool.material_override = _field
	_pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_pool)
	_gas.shader = _mist_shader
	var quad := QuadMesh.new()
	quad.size = Vector2(2.,2.)
	quad.material = _gas
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = quad
	batch.instance_count = BUBBLES
	batch.visible_instance_count = 0
	_spray.multimesh = batch
	_spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_spray)
	clear_all()


func clear_all() -> void:
	visible = false
	_pool.mesh = null
	_spray.multimesh.visible_instance_count = 0
	_where = Vector3.INF
	_time = 0.
	_left = 0.


func update_clouds(game: Rules, dt: float, id: int = -1) -> void:
	# A field belongs to one player slot. Array indices can move when
	# another player's cloud times out, even in the middle of a pulse.
	var cloud: Rules.Cloud
	for candidate in game.clouds:
		if candidate.left > 0. and (id < 0 or candidate.owner == id):
			cloud = candidate
			break
	if not cloud:
		if visible:
			clear_all()
		return
	if not visible or _air!=cloud.airborne or _where.distance_squared_to(cloud.p)>.0025 or cloud.left>_left+.10:
		_where = cloud.p
		_air = cloud.airborne
		_time = 0.
		_build()
		visible = true
	_time += maxf(0.,dt)
	_left = cloud.left
	var beat := clampf(1.-cloud.pulse/.40,0.,1.)
	var fade := smoothstep(.0,.24,_left)
	for mat: ShaderMaterial in [_gas,_field,_shell]:
		mat.set_shader_parameter("clock",_time)
		mat.set_shader_parameter("beat",beat)
		mat.set_shader_parameter("fade",fade)


func _float_bubbles(batch: MultiMesh, radius: float) -> void:
	var used := 0
	for i in BUBBLES:
		var phase := fposmod(i*2.39996,TAU)
		var r := radius*sqrt((i+.5)/BUBBLES)*.91
		var h := sqrt(radius*radius-r*r)
		var base := _where+Vector3(cos(phase)*r,-h*(.79+.05*cos(phase)),sin(phase)*r)
		var mist := i%3==0
		var size := (.57 if mist else .128)*(1.+.25*sin(phase))
		var rise := minf(h*1.57,Cover.ceiling(base,base.y)-base.y-size)
		if rise<.24 or Cover.blocked(_where,base):
			continue
		batch.set_instance_transform(used,Transform3D(Basis.IDENTITY,base))
		batch.set_instance_custom_data(used,Color(phase,size,rise,float(mist)))
		used+=1
	batch.visible_instance_count=used


func _build() -> void:
	var vertices := PackedVector3Array()
	var uv := PackedVector2Array()
	var limits := PackedVector2Array()
	var indices := PackedInt32Array()
	var radius: float = Rules.POISON_RADIUS
	var eye := _where+Vector3.UP*.08
	var offsets := PackedInt32Array()
	var boxes: Array[AABB] = []
	var lower := PackedVector3Array()
	var upper := PackedVector3Array()
	for box: AABB in Cover.Forts.BLOCKS:
		if Cover.within(box,_where,radius) and box.end.y>=_where.y-radius and box.position.y<=_where.y+radius:
			boxes.append(box)
			lower.append(box.position-_where)
			upper.append(box.end-_where)
	_dome.position = _where
	_dome.scale = Vector3.ONE*radius
	_shell.set_shader_parameter("airborne",_air)
	_shell.set_shader_parameter("box_count",mini(16,boxes.size()))
	lower.resize(16)
	upper.resize(16)
	_shell.set_shader_parameter("low_corner",lower)
	_shell.set_shader_parameter("high_corner",upper)
	var batch := _spray.multimesh
	batch.custom_aabb = AABB(_where-Vector3.ONE*(radius+1.),Vector3.ONE*(2.*radius+2.))
	if _air:
		_pool.mesh = null
		_float_bubbles(batch,radius)
		return
	var used := 0
	for i in RAYS:
		var ray := Vector3.BACK.rotated(Vector3.UP,TAU*i/RAYS)
		var first := vertices.size()
		offsets.append(first)
		var previous := _where
		for j in RINGS+1:
			var p := _where+ray*(radius*j/RINGS)
			if Rules.flat(p).length_squared()>Land.RADIUS*Land.RADIUS:
				break
			p.y = Land.height_at(p.x,p.z)
			for box in boxes:
				if box.end.y > p.y and box.end.y <= _where.y+radius and Cover.within(box,p):
					p.y = box.end.y
			if p.y<_where.y-1. or p.distance_squared_to(_where)>radius*radius or absf(p.y-previous.y)>.53:
				break
			var blocked := false
			for box in boxes:
				if box.intersects_segment(eye,p+Vector3.UP) != null:
					blocked = true
					break
			if blocked:
				break
			vertices.append(p+Vector3.UP*.049)
			uv.append(Vector2(p.x-_where.x,p.z-_where.z)/radius)
			previous = p
		var last := vertices.size()-first-1
		for j in last+1:
			limits.append(Vector2(float(j)/maxi(last,1),float(last)/RINGS))
		if last < 3 or used >= BUBBLES or i*BUBBLES < used*RAYS:
			continue
		var phase := fposmod(i*2.4,TAU)
		var mist := used%3==0
		var size := (.55 if mist else .11)*(.97+.36*cos(phase))
		var index := first+roundi((last-2)*(.62+.36*sin(phase*2.18)))
		var point := vertices[index]
		var top := sqrt(maxf(.0,radius*radius-Rules.flat(point-_where).length_squared()))+_where.y
		var room := minf(Cover.ceiling(point,point.y),top)-point.y
		var rise := minf(room-size,.61 if mist else 2.46+.63*sin(phase))
		if rise < .13 or Cover.occupied(point,size-.45):
			continue
		batch.set_instance_transform(used,Transform3D(Basis.IDENTITY,point))
		batch.set_instance_custom_data(used,Color(phase,size,rise,float(mist)))
		used += 1
	batch.visible_instance_count = used
	# Adjacent rays stop independently. Never stretch a triangle from the
	# edge of a box onto a lower floor, or across the box's silhouette.
	offsets.append(vertices.size())
	for i in RAYS:
		var first := offsets[i]
		var next := (i+1)%RAYS
		var other := offsets[next]
		for j in mini(offsets[i+1]-first,offsets[next+1]-other)-1:
			var a := first+j
			var b := other+j
			if absf(vertices[a+1].y-vertices[b+1].y)>.55:
				break
			indices.append_array(PackedInt32Array([a,a+1,b+1,a,b+1,b]))
	if indices.is_empty():
		_pool.mesh = null
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = limits
	arrays[Mesh.ARRAY_INDEX] = indices
	var patch := ArrayMesh.new()
	patch.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	_pool.mesh = patch

extends MultiMeshInstance3D
## The opponent sees only this volume. Its parent follows the delayed path.
## One shared set of points, with no per-frame particle uploads.

static var _field: MultiMesh
static var _shader: Shader
var _ink: ShaderMaterial
const TRAIL_STEPS:=12
const TRAIL_LIFE:=TRAIL_STEPS/30.
var wake:=PackedVector4Array()

const DUST := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

uniform float age;
uniform vec3 center;
uniform vec4 wake[13];
varying vec4 pigment;
varying float mist;

void vertex() {
	// The instance origin is a sample *inside* the volume. Only the soft
	// spot centred on that sample faces the viewer.
	vec3 p = MODELVIEW_MATRIX[3].xyz;
	float seed = INSTANCE_CUSTOM.x;
	float tone = INSTANCE_CUSTOM.y;
	float size = INSTANCE_CUSTOM.z;
	float layer = INSTANCE_CUSTOM.w;
	mist = 1. - step(.12, layer);
	float ear = step(.38, layer) * (1.-step(.63, layer));
	float stray = step(.63, layer) * (1.-step(.88, layer));
	float tail = 1.;
	if (ear > .5) {
		// Rotate the two wispy tips partway towards the observer, so they
		// don't merge into a single spike when the ghost moves sideways.
		vec3 head = (VIEW_MATRIX * vec4(center,1.)).xyz;
		vec3 q = transpose(mat3(MODELVIEW_MATRIX)) * (p-head);
		float s = .37 * MODELVIEW_MATRIX[0].z;
		float c = sqrt(1.-s*s);
		p = head + vec3(c*q.x-s*q.z,q.y,s*q.x+c*q.z);
	}
	if (layer > .88) {
		// Each grain stays at the delayed position where it was shed.
		float life = fract(seed + age * 2.5);
		float frame = life * 12.;
		int i = min(11,int(frame));
		vec4 past = mix(wake[i], wake[i+1], fract(frame));
		past.y += life * (.16 + tone * .39);
		p += mat3(VIEW_MATRIX) * past.xyz;
		tail = smoothstep(.02,.33,past.w) * (1.-smoothstep(.26,1.,life));
		mist = step(.89,size);
	}
	float phase = seed * 6.283185 + age * (1.05 + tone * 1.3);
	float shimmer = .5 + .5 * sin(phase * 1.7 + size * 31.);
	float flow = mix(.045, .016, ear) + .049 * stray;
	vec3 drift = vec3(sin(phase), sin(phase * .83 + 17. * size), cos(phase + tone * 6.));
	float cycle = fract(seed + age * (.29 + size * .27));
	drift.y += stray * (cycle - .5) * 4.;
	p += mat3(MODELVIEW_MATRIX) * (drift * flow);

	// Ease subpixel points out with distance instead of turning the
	// whole cloud into an opaque disc at the far end of the arena.
	float pixel = max(.001, -2. * p.z / (VIEWPORT_SIZE.y * PROJECTION_MATRIX[1][1]));
	float radius = mix(.017, .042, size * size) * (.87 + .22 * shimmer);
	radius *= 1. - .11 * ear;
	radius = mix(radius, .14 + size * .17, mist);
	float width = max(radius, pixel * .92);
	p.xy += VERTEX.xy * width;
	POSITION = PROJECTION_MATRIX * vec4(p, 1.);

	vec3 violet = mix(vec3(.26,.038,.67), vec3(.70,.19,1.), smoothstep(.03,.77,tone));
	vec3 tint = mix(violet, vec3(.96,.77,1.), smoothstep(.73,.99,tone));
	tint = mix(tint, vec3(.43,.07,.88), mist);
	float opacity = mix(.44 + .39 * shimmer, .105, mist);
	opacity *= mix(1., sin(3.14159 * cycle), stray);
	opacity *= pow(radius / width, 1.6) * smoothstep(.35,1.55,-p.z);
	pigment = vec4(tint, opacity * tail);
}

void fragment() {
	vec2 local = UV * 2. - 1.;
	float r = dot(local,local);
	float dust = 1. - smoothstep(.07, .82, r);
	float haze = pow(max(0.,1.-r), 3.);
	ALBEDO = pigment.rgb;
	ALPHA = pigment.a * mix(dust, haze, mist);
}
"""

func _init() -> void:
	name="DevilEcho"
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not _field:
		_field=_make_field()
		_shader=Shader.new()
		_shader.code=DUST
	multimesh=_field
	_ink=ShaderMaterial.new()
	_ink.shader=_shader
	material_override=_ink
	wake.resize(TRAIL_STEPS+1)


func sample(clock:float,yaw:float) -> void:
	rotation.y=yaw
	position.y=1.055+.035*sin(clock*3.5)
	_ink.set_shader_parameter("age",clock)
	_ink.set_shader_parameter("center",global_position)
	_ink.set_shader_parameter("wake",wake)


static func _ball(rng:RandomNumberGenerator) -> Vector3:
	var y:=rng.randf_range(-1.,1.)
	var phi:=rng.randf()*TAU
	var r:=sqrt(1.-y*y)
	return Vector3(r*cos(phi),y,r*sin(phi))*pow(rng.randf(),1./3.)


static func _ear(rng:RandomNumberGenerator,side:float) -> Vector3:
	# Cross sections taper to two upturned tips. A few grains reach
	# beyond the ordinary horns so the ears read through the airy edges.
	var t:=pow(rng.randf(),1.33)
	var phi:=rng.randf()*TAU
	var r:=(.239*pow(1.-t,.86)+.006)*sqrt(rng.randf())
	var x:=.39+.39*t*(1.52-.52*t)
	var y:=.37+.58*t
	return Vector3(side*(x+.86*r*cos(phi)),y-.5*r*cos(phi),r*sin(phi))


static func _make_field() -> MultiMesh:
	var rng:=RandomNumberGenerator.new()
	rng.seed=73493
	var cloud:=MultiMesh.new()
	var dot:=QuadMesh.new()
	dot.size=Vector2(2.,2.)
	cloud.mesh=dot
	cloud.transform_format=MultiMesh.TRANSFORM_3D
	cloud.use_custom_data=true
	# Soft interior, round body, paired ears, loose floating grains and wake.
	const COUNTS := [112, 1050, 396, 152, 640]
	cloud.instance_count=COUNTS.reduce(func(n:int,count:int):return n+count)
	cloud.custom_aabb=AABB(Vector3(-7,-7,-7),Vector3(14,14,14))
	var index:=0
	for layer in COUNTS.size():
		for i in COUNTS[layer]:
			var p:Vector3
			match layer:
				0: p=_ball(rng)*.52
				1: p=_ball(rng)*.66
				2: p=_ear(rng,1. if i%2==0 else -1.)
				3: p=_ball(rng)*Vector3(.91,.85,.91)-Vector3.UP*.10
				4: p=_ball(rng)*.46
			cloud.set_instance_transform(index,Transform3D(Basis.IDENTITY,p))
			cloud.set_instance_custom_data(index,Color(rng.randf(),rng.randf(),rng.randf(),layer/4.))
			index+=1
	return cloud

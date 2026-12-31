extends Node3D
## One beveled shell and one instanced burst. The controller owns motion.
const CHIPS := 22
const SHATTER := 0.56
const ICE := """
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_back;
uniform sampler2D frost : filter_linear_mipmap,repeat_disable;
uniform vec3 state;
uniform vec2 fracture;
uniform float foreground_fade = 0.;
varying vec3 xyz;
varying vec3 face;
void vertex() {
	xyz = VERTEX;
	face = NORMAL;
}
void fragment() {
	vec3 n = abs(face);
	float bevel = 1.0 - smoothstep(0.88,0.98,max(n.x,max(n.y,n.z)));
	vec2 plane = n.x>n.z ? xyz.zy : xyz.xy;
	if (n.y>0.8) { plane = xyz.xz; }
	vec2 uv = plane*vec2(0.57,-0.565)+0.5;
	vec3 marks = texture(frost,uv).rgb;
	float crack = marks.g*smoothstep(0.01,0.60,state.y+0.10-uv.y*0.55);
	float etching = max(marks.r,crack);
	float edge = smoothstep(0.57,0.91,max(abs(plane.x),abs(plane.y)));
	float rim = 1.0 - abs(dot(normalize(NORMAL),VIEW));
	float band = plane.x + plane.y*0.59 + 0.24*VIEW.x + 0.27*sin(state.x*2.7);
	float gleam = (1.0-smoothstep(0.065,0.104,abs(band+0.63)))*0.43
		+ (1.0-smoothstep(0.008,0.031,abs(band+0.45)))*0.57;
	float rimlight = bevel*(0.16+0.36*max(face.y,0.0)+0.12*rim);
	vec3 dye = mix(vec3(0.025,0.38,0.98), vec3(0.22,0.82,1.0),0.5+0.44*xyz.y);
	// A dark lip under bright splinters keeps the first hit readable
	// against sky as well as terrain, independently of the thaw lines.
	float split = marks.b * fracture.x;
	float lip = texture(frost,uv+vec2(.009,-.008)).b * fracture.x;
	dye = mix(dye,vec3(.005,.07,.32),lip);
	float line = 1.0-smoothstep(0.004,0.027,abs(max(abs(plane.x),abs(plane.y))-0.84));
	float light = max(max(etching,split),max(gleam,max(line,rimlight)))+fracture.y*.43;
	ALBEDO = mix(dye, vec3(0.92,1.0,1.0),clamp(light+0.16*state.z,0.0,1.0));
	ALPHA = clamp(0.245 + edge*0.24 + light*0.68 + bevel*0.15 + 0.11*rim + state.z*0.15 + lip*.44,0.0,0.97);
	ALPHA *= 1.0-foreground_fade;
}
"""

static var _mesh: ArrayMesh
static var _shader: Shader
static var _texture: Texture2D
static var _chip: ArrayMesh
var _box := MeshInstance3D.new()
var _paint := ShaderMaterial.new()
var _shards := MultiMeshInstance3D.new()
var _age := 0.0
var age: float:
	get:
		return _age
var _burst := SHATTER
var _remaining := 0.0
var _spin := 0.0
var _scatter := 1.0
var _crack_age := -1.


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (c-a).cross(b-a).normalized()
	var flip := n.dot(a+b+c) < 0.0
	st.set_normal(-n if flip else n)
	st.add_vertex(a)
	st.add_vertex(c if flip else b)
	st.add_vertex(b if flip else c)


static func _geometry() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var prev := PackedVector3Array()
	for layer in 4:
		var cap := layer == 0 or layer == 3
		var a := 0.855 if cap else 1.035
		var b := 0.774 if cap else 0.851
		var y := (1.0 if cap else 0.82)*(-1.0 if layer<2 else 1.0)
		var ring := PackedVector3Array([Vector3(a,y,b),Vector3(b,y,a),Vector3(-b,y,a),Vector3(-a,y,b),
			Vector3(-a,y,-b),Vector3(-b,y,-a),Vector3(b,y,-a),Vector3(a,y,-b)])
		for i in 8:
			var j := (i+1)%8
			if cap:
				_tri(st,ring[i],ring[j],Vector3.UP*y)
			if layer:
				_tri(st,prev[i],prev[j],ring[i])
				_tri(st,ring[i],prev[j],ring[j])
		prev = ring
	_mesh = st.commit()
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 5:
		var u := Vector3.RIGHT.rotated(Vector3.UP,i*TAU/5.0)
		var v := Vector3.RIGHT.rotated(Vector3.UP,(i+1)*TAU/5.0)
		_tri(st,u,v,Vector3(0.3,1.98,0))
		_tri(st,u,v,Vector3(-0.24,-0.87,0))
	_chip = st.commit()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#80e3ff")
	mat.roughness = 0.16
	mat.emission_enabled = true
	mat.emission = Color("#23718d")
	_chip.surface_set_material(0,mat)


static func _frost() -> Texture2D:
	# Red carries etchings, green thaw lines and blue the impact fracture.
	var svg := """<svg width="256" height="256" xmlns="http://www.w3.org/2000/svg">
	<rect width="256" height="256" fill="black"/>
	<g fill="none" stroke-linecap="round" stroke-linejoin="round">
	<path stroke="blue" stroke-width="6" d="M128 0L113 48L132 67L102 111L116 127L80 158L88 180L24 232
	M255 77L183 97L177 114L116 127L148 160L148 188L193 216L174 255"/>
	<path stroke="blue" stroke-width="3" d="M0 97L32 115L76 101L102 111 M183 97L177 61L215 28
	M148 160L186 164L198 154L255 194 M80 158L59 146L24 155 M132 67L160 54L155 29 M116 127L106 146L115 176L105 208"/>
	<path stroke="red" stroke-width="5" d="M49 151V232 M14 171L84 212 M14 212L84 171
	M35 161L49 173L63 161 M35 222L49 210L63 222 M15 188L31 181L28 165 M15 196L31 202L28 217
	M83 188L67 181L70 165 M83 196L67 202L70 217"/>
	<path stroke="red" stroke-width="4" d="M209 24V71 M189 36L229 59 M189 59L229 36 M165 24V40 M157 32H173"/>
	<path stroke="lime" stroke-width="4" d="M83 0 L108 46 L92 70 L151 92 L167 125 L221 135 L256 117
	M108 46 L156 47 L169 82 M92 70 L53 86 L0 55 M151 92 L117 142 L133 159 L121 198 L174 232 L164 256
	M24 256 L117 226 L121 198 M133 159 L184 176 L196 221 L256 225"/>
	<path stroke="lime" stroke-width="2" d="M53 86L73 130L56 146 M221 135L206 160L211 191 M117 142L74 147L61 121 M169 82L185 73L192 98 M196 221L224 256"/>
	</g></svg>"""
	var img := Image.new()
	img.load_svg_from_string(svg)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _ready() -> void:
	if _mesh == null:
		_geometry()
		_texture = _frost()
		_shader = Shader.new()
		_shader.code = ICE
	_paint.shader = _shader
	_paint.set_shader_parameter("frost",_texture)
	_box.mesh = _mesh
	_box.material_override = _paint
	_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_box)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = _chip
	batch.instance_count = CHIPS
	batch.custom_aabb = AABB(Vector3(-5,-4,-5),Vector3(10,11,10))
	_shards.multimesh = batch
	_shards.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shards)
	clear_all()


func set_foreground_fade(amount:float) -> void:
	_paint.set_shader_parameter("foreground_fade",amount)

func clear_all() -> void:
	_box.visible = false
	_shards.visible = false
	_burst = SHATTER
	_remaining = 0.0
	_age = 0.0
	_spin = 0.0
	_crack_age = -1.
	visible = false


func update_ice(p: Vector3, remaining: float, carried: bool, flying: bool, dt: float, cracked:=false) -> void:
	if remaining > 0.0:
		if _remaining <= 0.0:
			_age = 0.0
			_spin = 0.0
			_burst = SHATTER
			_shards.visible = false
		visible = true
		global_position = p
		_box.visible = true
		_remaining = remaining
		_age += dt
		if flying:
			_spin += dt*5.1
		var thaw := 1.0-smoothstep(0.02,0.91,remaining)
		_crack_age = maxf(0.,_crack_age+dt) if cracked else -1.
		var impulse := 1.-smoothstep(.0,.18,_crack_age) if cracked else 0.
		_paint.set_shader_parameter("fracture",Vector2(float(cracked),impulse))
		var grow := smoothstep(0.0,0.145,_age)
		var bump := 0.054*sin(PI*clampf((_age-0.09)/0.16,0.0,1.0))
		var h := 0.11+0.89*grow+bump
		var w := 0.71+0.29*grow+bump*0.52
		_box.scale = Vector3(w,h,w)
		_box.position = Vector3((thaw*.027+impulse*.064)*sin(93.0*_age),h,0.0)
		_box.rotation = Vector3(0.0,_spin,0.042*sin(_age*8.0) if carried else 0.0)
		_paint.set_shader_parameter("state",Vector3(_age,thaw,1.0-grow+0.30*thaw))
		_scatter = 1.25 if flying else 1.0
		return
	if _remaining > 0.0:
		_remaining = 0.0
		_crack_age = -1.
		_box.visible = false
		_shards.visible = true
		_burst = 0.0
	if _burst >= SHATTER:
		return
	_burst += dt
	if _burst >= SHATTER:
		clear_all()
		return
	var t := _burst/SHATTER
	for i in CHIPS:
		var a := i*2.39996 + _spin
		var ray := Vector3(cos(a),0,sin(a))
		var dist := 0.78+_burst*(2.6+0.52*(i%6))*_scatter
		var point := ray*dist
		point.y = 0.36+0.35*(i%5) + (2.65+0.65*(i%7))*_burst-12.6*_burst*_burst
		var size := (0.085+0.038*(i%4))*(1.0-smoothstep(0.28,1.0,t))
		var basis_chip := Basis(Vector3.UP.cross(ray),a+t*(5.0+i%6))
		_shards.multimesh.set_instance_transform(i,Transform3D(basis_chip.scaled(Vector3.ONE*size),point))

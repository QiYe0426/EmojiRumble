extends ColorRect
## Short peripheral streaks converge on a world-space hit. Render below the
## life bars and controls. Don't allocate a viewport or sample the scene.
const LINES := """
shader_type canvas_item;
render_mode unshaded;
uniform vec2 focus;
uniform vec3 pigment : source_color;
uniform float amount;
uniform float progress;
float roll(float n) {
	return fract(sin(mod(n,251.)*58.617+19.01)*2013.31);
}
void fragment() {
	// Distance from the safe centre to the edge, even on ultrawide screens.
	vec2 d = UV-focus;
	vec2 border = mix(focus,1.-focus,step(vec2(.0),d));
	vec2 f = abs(d)/border;
	float r = max(f.x,f.y);
	float a = atan(d.y,d.x+.0001);
	float theta = (a/TAU+.5)*138.;
	float slice = floor(theta);
	float n = roll(slice);
	float speed = roll(slice+56.);
	float phi = fract(theta)-.5;
	float tip = .51+.44*n+.19*progress;
	float body = smoothstep(tip,1.14,r);
	float w = (.021+.162*speed*speed)*body;
	float ray = (1.-smoothstep(w,w+.035,abs(phi)))*smoothstep(.0,.27,body);
	float hair = (1.-smoothstep(.011,.048,abs(phi+.26)))*body*step(.7,n);
	float fade = smoothstep(.31,.98,r);
	float sheath = fade*fade;
	vec3 deep = mix(vec3(.044,.022,.144),pigment,.26);
	vec3 streak = mix(pigment,vec3(1.),step(.41,n)*.85);
	vec3 ink = mix(deep,streak,clamp(ray+hair,.0,1.));
	float alpha = sheath*.39 + (ray*.59+hair*.46)*fade;
	COLOR = vec4(ink,min(.85,alpha)*amount);
}
"""
var _spot := Vector3.ZERO
var _age := 0.0
var _duration := 0.0
var _strength := 0.0
var _mat := ShaderMaterial.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mat.shader = Shader.new()
	_mat.shader.code = LINES
	material = _mat
	clear_all()

func clear_all() -> void:
	_duration = 0.0
	_strength = 0.0
	_age = 0.0
	visible = false

func punch(point: Vector3, tint: Color, strength: float, seconds: float) -> void:
	# Multiple opponents struck on one tick share a single focal point.
	if _duration>0.0 and _age<.075 and strength<=_strength:
		return
	_strength = strength
	_duration = seconds
	_age = 0.0
	_spot = point
	_mat.set_shader_parameter("pigment",Vector3(tint.r,tint.g,tint.b))

func advance(dt: float, camera: Camera3D) -> void:
	if _duration<=0.0:
		return
	if _age>=_duration:
		clear_all()
		return
	visible = not camera.is_position_behind(_spot)
	if visible:
		var uv := camera.unproject_position(_spot)/camera.get_viewport().get_visible_rect().size
		var t := _age/_duration
		var alpha := _strength*(1.0-smoothstep(0.18,1.0,t))
		_mat.set_shader_parameter("focus",uv.clamp(Vector2(.22,.19),Vector2(.78,.81)))
		_mat.set_shader_parameter("amount",alpha)
		_mat.set_shader_parameter("progress",t)
	_age += dt

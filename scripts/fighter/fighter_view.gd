extends Node3D
## All positions are relative to the fighter's feet. Only the combat simulation
## moves the root. The rig's local +Z is the fighter's exact attack direction.

const Terrain = preload("res://scripts/sim/island_geo.gd")
const Rules = preload("res://scripts/sim/match.gd")
const StrikePose = preload("res://scripts/fighter/strike_pose.gd")
const SkillPose = preload("res://scripts/fighter/skill_pose.gd")
const SkillReaction = preload("res://scripts/fighter/skill_reaction.gd")
const CombatSignals = preload("res://scripts/fighter/combat_signals.gd")
const DevilEcho = preload("res://scripts/fighter/devil_echo.gd")
var _signals: CombatSignals
var stroke := StrikePose.new()
var _dive_age := 0.0
var wall_stun := 0.0
var bolt := 0.0
var paralysis := 0.0
var _shock_glow := 0.0
var _armor := 0.0
var _invulnerable := 0.0
var _skill_highlight := false
var _held_pose := false
var _ice_frame := false
var _reacted := false
var _thaw:SkillReaction.Thaw
var _foot_planted := false
const COLORS := [
	Color("#ffcb23"), Color("#aa5bf4"), Color("#ff5540"),
	Color("#48c7fa"), Color("#95db39"), Color("#ff77aa"),
]
const TOP := ["#ffee58", "#da9bff", "#ed2b27", "#b5f8ff", "#cefa54", "#ffbace"]
const BOTTOM := ["#ff9317", "#7b32da", "#ff9c35", "#2777f8", "#3fbb52", "#ff418e"]

# Project the drawing straight onto the curved front of the sphere. The same
# texture doubles as a colour ramp for limbs, sampled on its unpainted edge.
const PAINT := """
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
uniform sampler2D paint : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D decal : source_color, filter_linear_mipmap, repeat_disable;
uniform int part;
uniform float flash;
uniform float armor;
uniform float shock;
uniform float invulnerable;
uniform bool skill_highlight = false;
uniform float foreground_fade = 0.;
#ifdef VEIL
uniform float aim_fade = 0.;
uniform bool cloaked = false;
#endif
uniform float squint;
uniform vec4 suction;
uniform float reach_extra;
varying vec3 local_n;
void vertex() {
	local_n = NORMAL;
	if (part == 0 && suction.w > 0.0) {
		// A continuous tidal stretch. The far pole lags, the whole back
		// narrows, and the leading pole accelerates to a single point.
		vec3 axis = suction.xyz;
		float x = dot(VERTEX,axis);
		vec3 radial = VERTEX - x*axis;
		float u = clamp(0.5*(x+1.0),0.0,1.0);
		float v = 1.0-u;
		float k = suction.w;
		float pinch = k*(2.0-k);
		float tip = 1.13 + reach_extra;
		float along = x + k*(0.11*x + tip*u*u*u*u - 0.105*v*v);
		float width = 1.0 - pinch*(0.026 + 0.17*v*v + 0.95*u*u);
		// Analytic derivatives preserve the highlight all the way to the tip.
		float slope = 1.0 + k*(0.11 + 2.0*tip*u*u*u + 0.105*v);
		float taper = pinch*(0.17*v - 0.95*u);
		VERTEX = axis*along + radial*width;
		NORMAL = normalize(axis*(x*width - dot(radial,radial)*taper) + radial*slope);
	}
}
void fragment() {
	vec3 n = normalize(local_n);
	vec2 p = vec2(0.5 + 0.5 * n.x, 0.5 - 0.5 * n.y);
	// Keep both eyes seated on the round side of a stretched cheek.
	p.x += 0.086*suction.w*suction.x*(1.0-n.x*n.x);
	if (part == 0 && n.z > 0.0 && squint > 0.0) {
		// Pinch the eyes and cheeks as the entire head buckles under a hit.
		float eye = p.y - 0.415;
		p.y += eye * (1.0-smoothstep(0.03,0.24,abs(eye))) * squint * 0.81;
		p.x -= (p.x-0.5) * 0.13*squint * smoothstep(0.44,0.69,p.y);
	}
	if (part != 0) { p.x = 0.003; }
	vec3 dye = texture(paint,p).rgb;
	if (part == 0 && n.z < 0.0) { dye = texture(decal, vec2(1.0-p.x,p.y)).rgb; }
	if (part == 2) {
		dye *= vec3(0.49, 0.28, 0.69);
	}
	// Broad, soft studio highlight with a tiny bright core.
	vec3 nv = normalize(NORMAL);
	float facing = clamp(dot(nv,VIEW),0.0,1.0);
	float rim = pow(1.0 - facing,3.0);
	float h = dot(nv,normalize(VIEW+vec3(-0.78,1.18,-0.11)));
	float gloss = 0.125 * smoothstep(0.91, 1.0, h)
				+ 0.42 * smoothstep(0.983, 0.996, h);
	dye *= 0.62 + 0.38 * smoothstep(0.18,0.41,facing);
	ALBEDO = dye * 0.75;
	EMISSION = dye * 0.50 + vec3(gloss + flash) + vec3(0.04,0.05,0.08)*rim;
	// Tint the curved edge, leaving facial ink and action cues legible.
	if (skill_highlight) {
		float pulse = .91 + .09*sin(TIME*4.8);
		float edge = 1.-smoothstep(.12,.81,facing);
		float light = pulse*edge*edge;
		float paint_mask = smoothstep(.24,.62,max(dye.r,max(dye.g,dye.b)));
		vec3 blue = mix(vec3(.02,.46,1.),vec3(.54,.95,1.),1.-smoothstep(.04,.48,facing));
		ALBEDO *= 1.-light;
		EMISSION = mix(EMISSION,blue,light);
		EMISSION += pulse*vec3(.005,.12,.38)*(.20*paint_mask+.84*edge);
	}
	if (armor > 0.) {
		// A two-tone enamel rim follows all five spheres and the horns.
		// The moving glint uses cast time so it also freezes on contact.
		float edge = 1.-smoothstep(.355,.475,facing);
		float sweep = 1.-smoothstep(.015,.21,abs(nv.y+.38*nv.x+1.28-2.56*armor));
		float heat = smoothstep(.06,.27,facing)+.40*sweep;
		vec3 gold = mix(vec3(1.,.38,.015),vec3(1.,.91,.20),min(1.,heat));
		ALBEDO *= 1.-.94*edge;
		EMISSION = mix(EMISSION,gold,edge);
		EMISSION += vec3(1.,.77,.23)*(.24*sweep+.22*rim+.09*armor);
	}
	if (shock > 0.) {
		float sparks = .12 + .88*(1.-smoothstep(.14,.42,facing));
		EMISSION += vec3(1.,.91,.19)*sparks*shock;
		ALBEDO *= 1.-.20*shock;
	}
	if (foreground_fade > 0.) {
		float mask = fract(52.982*fract(dot(floor(FRAGCOORD.xy),vec2(.06711056,.00583715))));
		if (mask < foreground_fade) { discard; }
	}
	if (invulnerable > 0.) {
		// Stable screen-door transparency keeps overlapping gloves, face
		// and horns depth-tested without needing a second transparent pass.
		float edge = 1.-smoothstep(.28,.46,facing);
		float rank = fract(52.982*fract(dot(floor(FRAGCOORD.xy),vec2(.06711056,.00583715))));
		float veil = .45*invulnerable*(1.-edge);
		// Leave the dark eyes and mouth readable through the flash.
		if (part == 0 && n.z > 0.) {
			veil *= .27+.73*smoothstep(.34,.65,max(dye.r,max(dye.g,dye.b)));
		}
		if (rank < veil) { discard; }
		vec3 cyan = mix(vec3(.18,.86,1.),vec3(.97,1.,1.),smoothstep(.04,.29,facing));
		// A hit during skill startup still veils the body. Keep its gold rim.
		float outline = armor > 0. ? 0. : edge*smoothstep(0.,.34,invulnerable);
		ALBEDO *= 1.-outline;
		EMISSION = mix(EMISSION+vec3(.115,.21,.255)*invulnerable,cyan,outline);
	}
#ifdef VEIL
	ALPHA = 1.;
	if (cloaked) {
		// Fine screen-space stippling thins the body without a solid rim.
		// Lowering the camera and moving closer both clear more of the view.
		float grain = fract(52.982*fract(dot(floor(FRAGCOORD.xy),vec2(.06711056,.00583715))));
		float distance_fade = smoothstep(1.8,5.7,length(VERTEX));
		float elevation = smoothstep(-.42,.25,INV_VIEW_MATRIX[2].y);
		float density = (.41+.59*elevation) * (.43+.57*distance_fade);
		float stipple = 1.-smoothstep(.31,.57,grain);
		float fringe = 1.-smoothstep(.0,.65,facing);
		ALBEDO = mix(ALBEDO,vec3(.38,.08,.93),.48);
		EMISSION = mix(EMISSION,vec3(.66,.30,1.),.35)+fringe*vec3(.43,.30,.58);
		ALPHA = density*(.055+.22*stipple+.14*fringe);
	}
	ALPHA *= 1.-aim_fade;
#endif
	ROUGHNESS = 0.52;
	SPECULAR = 0.10;
}
"""

# The back of a slightly enlarged sphere is depth-tested behind the
# opaque fighter. Only the soft falloff outside its silhouette remains.
const SKILL_AURA := """
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, shadows_disabled;
void vertex() {
	VERTEX *= 1.36;
}
void fragment() {
	float facing = clamp(abs(dot(normalize(NORMAL),VIEW)),0.,1.);
	float band = smoothstep(.05,.74,facing);
	float pulse = .87+.13*sin(TIME*4.8);
	ALBEDO = mix(vec3(.02,.24,1.),vec3(.09,.68,1.),band*band);
	ALPHA = pulse*band*band*.92*(1.-smoothstep(.74,.84,facing));
}
"""

# One depth-tested billboard carries the hot ring, counter-rotating brush
# tips and sparks. A projected mask preserves the silhouette of the face.
const CHARGE_INK := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform vec2 charge;
uniform float aim_fade = 0.;
uniform vec4 skull;
varying vec3 mask;
void vertex() {
	vec4 center = VIEW_MATRIX * MODEL_MATRIX[3];
	float size = length(MODEL_MATRIX[0].xyz);
	vec4 head = MODELVIEW_MATRIX * vec4(skull.xyz,1.);
	float perspective = center.z/min(-.01,head.z);
	mask = vec3((head.xy*perspective-center.xy)/size,skull.w*perspective);
	center.xy += VERTEX.xy * size;
	POSITION = PROJECTION_MATRIX * center;
}
float band(float d, float aa) {
	return 1.-smoothstep(-aa,aa,d);
}
void fragment() {
	vec2 p = 2.0 * UV - 1.0;
	p.y = -p.y;
	float r = length(p);
	float a = atan(p.y,p.x+.00001) / TAU;
	float u = charge.x;
	float full = smoothstep(.82,1.0,u);
	float spin = charge.y;
	float aa = clamp(fwidth(r)*.61,.003,.042);
	float pulse = .5+.5*sin(TAU*spin*2.6);
	// Wide, pointed enamel arcs with a hot inner edge.
	float v = fract(2.*(a-spin));
	float width = smoothstep(0.,.065,v)*(1.-smoothstep(.075,.42+.48*u,v));
	float rim = .546+.081*v+.021*pulse*full;
	float d = r-rim;
	float broad = (.048+.068*u)*width;
	float outline = band(abs(d)-broad-.019,aa)*smoothstep(.0,.1,width);
	float flame = band(abs(d)-broad,aa)*outline;
	float molten = band(abs(d+.24*broad)-.58*broad,aa)*flame;
	float core = band(abs(d+.34*broad)-.24*broad,aa)*flame;
	// Three thinner, reverse-moving tails fan out as the fist fills.
	float tail = fract(3.*(a+spin*.61));
	float spread = smoothstep(.0,.052,tail)*(1.-smoothstep(.09,.64,tail));
	float fork = r-.69-tail*(.20+.04*pulse);
	float blade = band(abs(fork)-.049*spread,aa)*spread;
	float filament = band(abs(fork-.081)-.014*spread,aa)*spread;
	float edge = max(blade,filament)*smoothstep(.27,.88,u);
	// A continuous cycle of small flecks converges on the ring.
	float cell = (a+.33*spin)*11.;
	float tick = fract(floor(cell)*.618+abs(spin)*1.72);
	float dx = abs(fract(cell)-.5);
	float dy = abs(r-.94+.30*tick);
	float spark = band(.34*dx+.77*dy-(.033+.032*tick),aa);
	spark *= full*sin(PI*tick);
	vec2 point = abs(p-.574*vec2(cos(TAU*spin),sin(TAU*spin)));
	float glint = band(sqrt(point.x)+sqrt(point.y)-.45,aa)*full;
	float aura = (1.-smoothstep(.0,.19,abs(d)))*(.28+.22*u+.12*pulse);
	vec3 dye = mix(vec3(1.,.33,.032),vec3(.37,.095,.012),outline);
	dye = mix(dye,vec3(1.,.38,.016),flame);
	dye = mix(dye,vec3(1.,.80,.06),max(molten,edge));
	dye = mix(dye,vec3(1.,1.,.87),max(max(core,glint),max(spark,filament*full)));
	float energy = max(max(outline,aura),max(edge,max(glint,spark)));
	float clear = smoothstep(.66,1.09,length(p-mask.xy)/max(mask.z,.01));
	ALBEDO = OUTPUT_IS_SRGB ? dye : pow(dye,vec3(2.2));
	ALPHA = energy * smoothstep(.0,.21,u)*smoothstep(.41,.49,r)*clear*(1.-aim_fade);
}
"""

static var _shader: Shader
static var _veil_shader: Shader
static var _skill_aura: ShaderMaterial
const ECHO_DELAY := .45

# Keep only movement. A delayed silhouette must not announce live attacks,
# hit states, held items or the direction the opponent is now facing.
class EchoPose:
	var at:float
	var point:Vector3
	var yaw:float

	func _init(elapsed:float,f:Rules.Fighter) -> void:
		at=elapsed
		point=f.p
		yaw=atan2(f.facing.x,f.facing.z)

var _veiled := false
var _aim_fade := 0.
var _echo_path:Array[EchoPose]=[]
var _echo_clock:=0.
var _echo:DevilEcho
static var _charge_shader: Shader
static var _charge_quad: QuadMesh
static var _ball: SphereMesh
static var _pull_mesh: SphereMesh
static var _limb: SphereMesh
static var _horn: ArrayMesh
static var _portraits: Dictionary = {}

var _rig: Node3D
var _head: MeshInstance3D
var _fists: Array[MeshInstance3D] = []
var _halo: MeshInstance3D
var _halo_paint: ShaderMaterial
var _charge_time := 0.0
var _shoes: Array[MeshInstance3D] = []
var _paints: Array[ShaderMaterial] = []
var _phase := 0.0
var _stride := 0.0
var _look := Vector3.FORWARD
var _last_p := Vector3.ZERO
var _travel := Vector3.BACK
var _run := 0.0
var _lift := 0.0
var _squash := 0.0
var _was_airborne := false
var _flash := -1.0
var _last_skin := -1
var _last_strike := 0.0
var _last_hand := 0
var _returning := false
var _stored_power := 0.0
var _stored_hand := 0
var _last_hurt := 0.0
var _hurt_peak := 0.0
var _hurt_age := 0.0
var _kick_age := 0.0
var _last_kick := 0.0
var _jolt_age := 0.0
var _last_jolt := 0.0
var _horns: Array[MeshInstance3D] = []
var _tug := Vector3.ZERO
var _force := 0.0
var _pull_phase:=-1.0
var _sink_distance:=0.0
var _tug_release:=1.0
var _release_dir:=Vector3.ZERO
var _lifting := false
var _deformed := false


static func tint(skin: int) -> Color:
	return COLORS[posmod(skin, COLORS.size())]


static func _expression(skin: int) -> String:
	match skin:
		0: # Grinning squint
			return """
			<g fill="#ff8b36"><ellipse cx="45" cy="142" rx="24" ry="14"/><ellipse cx="211" cy="142" rx="24" ry="14"/></g>
			<path d="M54 73 Q78 86 98 109 Q70 109 47 121 M202 73 Q178 86 158 109 Q186 109 209 121"
			 fill="none" stroke="#391c24" stroke-width="17" stroke-linecap="round" stroke-linejoin="round"/>
			<path d="M49 146 Q128 157 207 146 C210 181 178 227 128 227 C78 227 46 181 49 146" fill="#441828"/>
			<path d="M60 153 Q128 162 196 153 L191 166 Q128 178 65 166Z" fill="#fffdf3"/>
			<path d="M84 207 Q107 181 128 195 Q155 183 172 207 Q128 237 84 207" fill="#ff4663"/>
			"""
		1: # Fanged imp
			return """
			<g fill="#2b103f">
			<ellipse cx="76" cy="113" rx="22" ry="25"/><ellipse cx="180" cy="113" rx="22" ry="25"/>
			<path d="M30 61 Q57 86 114 97 L111 115 Q46 107 30 61 M226 61 Q199 86 142 97 L145 115 Q210 107 226 61"/>
			<path d="M41 149 Q128 187 215 145 Q203 202 136 217 Q69 224 41 149"/>
			</g>
			<path fill="#fff5ff" d="M58 162 L87 170 L76 189Z M198 159 L169 169 L182 186Z"/>
			<path fill="#ff66a5" d="M102 207 Q118 191 132 199 Q153 187 161 201 Q139 216 102 207"/>
			<g fill="white"><circle cx="69" cy="111" r="6"/><circle cx="173" cy="111" r="6"/></g>
			"""
		2: # Red hot
			return """
			<g fill="#361823">
			<ellipse cx="75" cy="119" rx="20" ry="25"/><ellipse cx="181" cy="119" rx="20" ry="25"/>
			<path d="M30 69 L110 99 L109 117 Q48 110 30 69 M226 69 L146 99 L147 117 Q208 110 226 69"/>
			</g>
			<path d="M76 199 Q128 148 180 199" fill="none" stroke="#381624" stroke-width="18" stroke-linecap="round"/>
			<path d="M147 42 Q160 42 160 29 M175 29 Q175 42 188 42 M188 56 Q175 56 175 69 M160 69 Q160 56 147 56"
			 fill="none" stroke="#ffedb3" stroke-width="8" stroke-linecap="round"/>
			"""
		3: # Frozen, chattering teeth
			return """
			<path d="M20 128 Q128 217 236 128 Q223 198 128 225 Q33 198 20 128" fill="#3677e6" opacity=".45"/>
			<path d="M42 87 Q68 87 90 59 M214 87 Q188 87 166 59"
			 fill="none" stroke="#183262" stroke-width="12" stroke-linecap="round"/>
			<g fill="#182553"><ellipse cx="78" cy="118" rx="19" ry="23"/><ellipse cx="178" cy="118" rx="19" ry="23"/></g>
			<g fill="#fff"><circle cx="71" cy="111" r="6"/><circle cx="171" cy="111" r="6"/></g>
			<path d="M65 197 Q48 183 63 163 Q80 151 128 151 Q176 151 193 163 Q208 183 191 197 Q128 210 65 197Z"
			 stroke="#192252" stroke-width="9" fill="#fff"/>
			<path d="M59 178 Q128 171 197 178 M90 159 V198 M128 154 V201 M166 159 V198"
			 fill="none" stroke="#6686cb" stroke-width="5"/>
			<path d="M64 202 L80 203 L77 222Z M87 205 L104 208 L97 239Z M156 207 L176 204 L162 235Z M54 40 L70 39 L71 56 L80 34 L95 30 L99 47 L107 27 L135 23 L152 33 L170 22 Q107 -4 54 40Z" fill="#d5ffff"/>
			"""
		4: # Queasy
			return """
			<path d="M33 90 Q65 89 92 68 M223 90 Q191 89 164 68" stroke="#306236" stroke-width="11" stroke-linecap="round" fill="none"/>
			<path d="M44 100 Q74 129 105 100 Q105 136 74 136 Q44 136 44 100 M151 100 Q182 129 212 100 Q212 136 182 136 Q151 136 151 100" fill="#223623"/>
			<g fill="#52ba56"><ellipse cx="54" cy="162" rx="27" ry="20"/><ellipse cx="202" cy="162" rx="27" ry="20"/></g>
			<path d="M51 141 Q78 150 72 175 M205 141 Q178 150 184 175" stroke="#478d37" stroke-width="7" stroke-linecap="round" fill="none"/>
			<path d="M83 179 C102 151 108 200 128 173 C145 150 150 197 173 174"
			 stroke="#233a22" stroke-width="16" stroke-linecap="round" fill="none"/>
			<path fill="#31beff" stroke="#048bc9" stroke-width="4" d="M179 26 Q148 60 175 71 Q205 76 179 26Z"/>
			<ellipse cx="175" cy="56" rx="4" ry="7" fill="#d3fbff"/>
			"""
		_: # Heart eyes
			return """
			<path d="M75 81 C39 37 0 99 74 140 C151 98 110 40 75 81Z M181 81 C145 40 105 98 182 140 C256 99 217 37 181 81Z"
			 fill="#eb1247" stroke="#9f103d" stroke-width="8" stroke-linejoin="round"/>
			<path d="M43 91 Q46 80 56 80 M149 91 Q152 80 162 80" stroke="#ffbac8" stroke-width="8" stroke-linecap="round" fill="none"/>
			<path d="M60 154 Q128 172 196 154 Q190 215 128 222 Q66 215 60 154" fill="#4d1533"/>
			<path d="M88 202 Q128 172 168 202 Q128 232 88 202" fill="#ff4565"/>
			<g fill="#f34177"><ellipse cx="44" cy="148" rx="19" ry="10"/><ellipse cx="212" cy="148" rx="19" ry="10"/></g>
			"""


static func _sticker(skin: int) -> String:
	# Small, individually die-cut symbols on the upper back. The face only
	# exists in the front hemisphere, including at extreme camera angles.
	var art: String
	match skin:
		0: # Shooting star
			art = """<path d="M117 106 Q94 109 73 133 L111 119" fill="#ff8439" stroke-width="4"/>
			<path d="M132 61 L145 84 L171 88 L152 108 L155 135 L130 122 L105 132 L110 105 L92 84 L119 82Z" fill="#ff8734"/>
			<path d="M132 81 L138 94 L151 96 L141 105 L143 118 L130 111 L118 116 L121 103 L112 93 L125 93Z" stroke="none" fill="#fff39b"/>"""
		1: # Little devil's trident
			art = """<path d="M95 128 L116 106 L95 86 L94 68 L117 82 L110 86 L126 97 L138 81 L132 75 L158 63 L151 90 L145 88 L136 105 L149 114 L153 105 L168 128 L141 129 L125 116 L104 138Z" fill="#5c288a"/>"""
		2: # Flame
			art = """<path d="M128 139 C104 139 82 116 105 86 L109 101 Q133 75 126 55 Q147 65 150 98 L160 86 Q181 130 128 139Z" fill="#ff9e19"/>
			<path d="M122 132 Q109 121 134 96 Q154 129 131 132Z" fill="#ffed69" stroke="none"/>"""
		3: # Ice crystal
			art = """<path d="M130 57 V141 M93 78 L167 120 M93 120 L167 78 M115 68 L130 81 L145 68 M115 130 L130 117 L145 130 M95 95 L111 88 L108 70 M95 103 L111 110 L108 128 M165 95 L149 88 L152 70 M165 103 L149 110 L152 128" fill="none" stroke-width="9" stroke-linecap="round"/>
			<path d="M130 85 L143 92 V106 L130 113 L117 106 V92Z" fill="#198fff"/>"""
		4: # Sprout
			art = """<path d="M126 133 L123 110 Q84 108 86 71 Q125 71 128 95 Q135 63 175 66 Q181 108 135 110 L137 133Z" fill="#18ae75"/>
			<path d="M125 105 L104 87 M134 101 L159 82" fill="none" stroke-width="4" stroke-linecap="round"/>"""
		_:
			art = """<path d="M129 80 C107 52 66 88 131 137 C199 85 154 52 129 80Z" fill="#ee1758"/>
			<path d="M105 94 Q106 85 114 85" fill="none" stroke-width="5" stroke-linecap="round"/>"""
	return """<g stroke="#fffaf6" stroke-width="7" stroke-linejoin="round">%s</g>
		<path d="M180 48 L184 59 L195 63 L184 67 L180 78 L176 67 L165 63 L176 59Z" fill="white"/>""" % art


static func _portrait(skin: int, rear: bool = false) -> Texture2D:
	var key := skin + (COLORS.size() if rear else 0)
	if _portraits.has(key):
		return _portraits[key]
	var svg := """<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="0 0 256 256">
		<defs><linearGradient id="skin" x1="0" y1="0" x2="0" y2="1">
		<stop offset="0" stop-color="%s"/><stop offset="0.5" stop-color="#%s"/><stop offset="1" stop-color="%s"/>
		</linearGradient></defs><rect width="256" height="256" fill="url(#skin)"/>%s</svg>"""
	# Rasterise once for each unique skin, never during animation.
	var drawing := _sticker(skin) if rear else _expression(skin)
	svg = svg % [TOP[skin], tint(skin).to_html(false), BOTTOM[skin], drawing]
	var img := Image.new()
	var result := img.load_svg_from_string(svg)
	if result != OK:
		push_error("Cannot draw emoji portrait %d" % skin)
		img = Image.create(16, 16, false, Image.FORMAT_RGBA8)
		img.fill(tint(skin))
	img.generate_mipmaps()
	var texture := ImageTexture.create_from_image(img)
	_portraits[key] = texture
	return texture


static func _make_horn() -> ArrayMesh:
	# Five tapering rings, curved outwards and then lifted at the tip.
	var centers := [Vector3(0.54,0.56,0), Vector3(0.69,0.68,0), Vector3(0.83,0.81,0), Vector3(0.92,0.96,0), Vector3(0.98,1.13,0)]
	var radii := [0.29, 0.275, 0.21, 0.119, 0.006]
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	const STEPS := 16
	for i in centers.size():
		for j in STEPS:
			var a := TAU * float(j) / STEPS
			var v := Vector3(0.89 * cos(a), -0.46 * cos(a), sin(a))
			builder.add_vertex(centers[i] + v * radii[i])
			if i > 0:
				var lower := (i-1)*STEPS + j
				var next := (i-1)*STEPS + (j+1)%STEPS
				for k in [lower, next, lower+STEPS, lower+STEPS, next, next+STEPS]:
					builder.add_index(k)
	builder.generate_normals()
	return builder.commit()


func _make_material(texture: Texture2D, part: int) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("paint", texture)
	mat.set_shader_parameter("part", part)
	_paints.append(mat)
	return mat


func _attach(parent: Node3D, mesh: Mesh, mat: ShaderMaterial) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = mesh
	item.material_override = mat
	parent.add_child(item)
	return item


func setup(skin: int) -> void:
	skin = posmod(skin, COLORS.size())
	if skin == _last_skin:
		return
	set_skill_highlight(false)
	reset_reaction()
	_last_skin = skin
	if _shader == null:
		_shader = Shader.new()
		_shader.code = PAINT
		_charge_shader = Shader.new()
		_charge_shader.code = CHARGE_INK
		_charge_quad = QuadMesh.new()
		_charge_quad.size = Vector2(2.0,2.0)
		_ball = SphereMesh.new()
		_ball.radius = 1.0
		_ball.height = 2.0
		_ball.radial_segments = 40
		_ball.rings = 22
		# Keep the tip smooth at arbitrary angles to the sphere's tessellation.
		_pull_mesh = SphereMesh.new()
		_pull_mesh.radius = 1.0
		_pull_mesh.height = 2.0
		_pull_mesh.radial_segments = 72
		_pull_mesh.rings = 40
		_limb = SphereMesh.new()
		_limb.radius = 1.0
		_limb.height = 2.0
		_limb.radial_segments = 20
		_limb.rings = 10
	var tex := _portrait(skin)
	if _head == null:
		_rig = Node3D.new()
		add_child(_rig)
		_signals = CombatSignals.new()
		_rig.add_child(_signals)
		_head = _attach(_rig, _ball, _make_material(tex, 0))
		_head.extra_cull_margin = 2.5
		var body := _make_material(tex, 1)
		for i in 2:
			_fists.append(_attach(_rig, _limb, body))
			_shoes.append(_attach(_rig, _limb, body))
		_halo_paint = ShaderMaterial.new()
		_halo_paint.shader = _charge_shader
		_halo = _attach(_rig,_charge_quad,_halo_paint)
		_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_halo.visible = false
	else:
		for mat in _paints:
			mat.set_shader_parameter("paint", tex)
	_paints[0].set_shader_parameter("decal", _portrait(skin, true))
	if skin == 1 and _horns.is_empty():
		if _horn == null:
			_horn = _make_horn()
		var violet := _make_material(tex, 2)
		_horns.append(_attach(_head, _horn, violet))
		_horns.append(_attach(_head, _horn, violet))
		_horns[1].scale.x = -1.0
	for horn in _horns:
		horn.visible = skin == 1
	_phase = 1.53 * skin
	_stride = 1.19 * skin
	animate_pose(0.0, Vector3.FORWARD, 0.0, false, 0.0, 1, 0.0, 0.0, 0.0)


func fist_position(hand: int) -> Vector3:
	return _fists[1 if hand > 0 else 0].global_position


func foot_position(hand: int) -> Vector3:
	return _shoes[1 if hand>0 else 0].global_position


func stop_foot_at_ball(hand:int, center:Vector3, radius:float, at_contact:bool=true) -> void:
	if radius<=0. or (_foot_planted and at_contact):
		return
	var shoe := _shoes[1 if hand>0 else 0]
	var delta := shoe.global_position-center
	var ball := Basis.from_scale(Vector3.ONE*radius*radius)
	var shape := shoe.global_basis*shoe.global_basis.transposed()
	if not at_contact and _clears(delta,ball,shape):
		return
	var away := delta.normalized()
	if away.is_zero_approx():
		away=_rig.global_basis.x.normalized()*hand
	shoe.global_position=center+away*_touch_distance(ball,shape,away)
	# Hold the planted kick for the impact freeze. The projectile keeps
	# moving during that interval and must not drag the foot along with it.
	if at_contact:
		_foot_planted=true


# Both meshes are unit spheres transformed by the sampled rig, including
# squash, rotation and the attack's axial stretch. Resolve after all heads
# have been sampled so the result is independent of fighter order.
func stop_glove(hand: int, obstacle: MeshInstance3D, at_contact: bool) -> void:
	if not is_instance_valid(obstacle) or obstacle==_head:
		_stop_glove(hand,_head.global_transform,false)
	else:
		_stop_glove(hand,obstacle.global_transform,at_contact)


func stop_glove_at_ball(hand: int, center: Vector3, radius: float, at_contact: bool) -> void:
	if radius>0.:
		_stop_glove(hand,Transform3D(Basis.from_scale(Vector3.ONE*radius),center),at_contact)


# Perram-Wertheim contact distance along a unit ray. A and B are the
# ellipsoid shape matrices (basis times its transpose). A single common
# tangent plane separates the two surfaces at the returned distance.
static func _touch_distance(a: Basis, b: Basis, ray: Vector3) -> float:
	var lo := 0.
	var hi := 1.
	var value := 0.
	for i in 12:
		var t := (lo+hi)*.5
		var s := 1.-t
		var mix_shape := Basis(a.x*s+b.x*t,a.y*s+b.y*t,a.z*s+b.z*t)
		var n := mix_shape.inverse()*ray
		value=s*t*ray.dot(n)
		if s*s*n.dot(a*n)>t*t*n.dot(b*n):
			lo=t
		else:
			hi=t
	return 1./sqrt(maxf(.000001,value))


static func _clears(delta:Vector3, a:Basis, b:Basis) -> bool:
	var distance := delta.length()
	if distance<.00001:
		return false
	var ray := delta/distance
	# Most samples are separated even along the line of centres.
	if distance>=sqrt(ray.dot(a*ray))+sqrt(ray.dot(b*ray)):
		return true
	return distance+.00001>=_touch_distance(a,b,ray)


func _stop_glove(hand: int, target: Transform3D, at_contact: bool) -> void:
	var glove := _fists[1 if hand>0 else 0]
	var own := _head.global_transform
	var pose := glove.global_transform
	if absf(target.basis.determinant())<1.e-9 or absf(pose.basis.determinant())<1.e-9:
		return
	var a := target.basis*target.basis.transposed()
	var b := pose.basis*pose.basis.transposed()
	var skull := own.basis*own.basis.transposed()
	var tip := pose.origin
	var side := _rig.global_basis.x.normalized()*hand
	var offset := own.origin-target.origin
	var near := offset.normalized() if offset.length_squared()>.00001 else side
	# During approach/recovery only move an intersecting glove. In
	# particular, never drag the returning arm along with a launched target.
	if not at_contact and _clears(tip-target.origin,a,b):
		if _clears(tip-own.origin,skull,b):
			return
		var out := (tip-own.origin).normalized()
		if out.is_zero_approx():
			out=side
		tip=own.origin+out*_touch_distance(skull,b,out)
		if _clears(tip-target.origin,a,b):
			glove.global_position=tip
			return
	var ray := (tip-target.origin).normalized()
	if ray.is_zero_approx() or (offset.length_squared()>.00001 and ray.dot(near)<.0):
		ray=near
	tip=target.origin+ray*_touch_distance(a,b,ray)
	if not _clears(tip-own.origin,skull,b):
		# In a clinch there may be no room between the faces. Roll the
		# glove around the opponent's cheek on its own side until it fits.
		# Follow the swing's own vertical arc on entry and recovery. At
		# full extension it collapses onto the axis, so ease toward the
		# striking side instead of flipping around the centre line.
		var rest := side.slide(near)
		if rest.length_squared()<.001:
			rest=Vector3.UP.slide(near)
		var tangent := (pose.origin-target.origin).slide(near)
		tangent+=rest.normalized()*(.27*(1.-smoothstep(.0,.57,tangent.length())))
		tangent=tangent.normalized() if tangent.length_squared()>.00001 else rest.normalized()
		var lo := .0
		var hi := PI
		for i in 12:
			var angle := (lo+hi)*.5
			ray=near*cos(angle)+tangent*sin(angle)
			var candidate := target.origin+ray*_touch_distance(a,b,ray)
			if _clears(candidate-own.origin,skull,b):
				tip=candidate
				hi=angle
			else:
				lo=angle
		# A tiny projectile can be completely inside the attacker's face.
		# In that case only self separation is geometrically possible.
		if hi==PI:
			tip=own.origin-near*_touch_distance(skull,b,-near)
	glove.global_position=tip


func set_skill_highlight(active:bool) -> void:
	active=active and _head!=null and not _veiled and _echo_path.is_empty()
	if active==_skill_highlight:
		return
	_skill_highlight=active
	if active and not _skill_aura:
		_skill_aura=ShaderMaterial.new()
		_skill_aura.shader=Shader.new()
		_skill_aura.shader.code=SKILL_AURA
	for paint in _paints:
		paint.set_shader_parameter("skill_highlight",active)
	# Head and limbs are spheres. Pointed horns use only the surface light.
	_paints[0].next_pass=_skill_aura if active and not _deformed else null
	_paints[1].next_pass=_skill_aura if active else null


func _update_transparency() -> void:
	# Retain the normal depth-tested shader for the common opaque case.
	var active:=_veiled or _aim_fade>0.
	if active and not _veil_shader:
		_veil_shader=Shader.new()
		_veil_shader.code="#define VEIL\n"+PAINT
	var shader:=_veil_shader if active else _shader
	for paint in _paints:
		if paint.shader!=shader:
			paint.shader=shader
		if active:
			paint.set_shader_parameter("cloaked",_veiled)
			paint.set_shader_parameter("aim_fade",_aim_fade)

func set_stealth(active:bool) -> void:
	if active:
		set_skill_highlight(false)
	if not _echo_path.is_empty():
		# The first visible guest pose must snap directly to the live fighter.
		visible=false
		_echo.hide()
		_rig.show()
		_echo_path.clear()
		_echo_clock=0.
	if active!=_veiled:
		_veiled=active
		_update_transparency()

func show_echo(f:Rules.Fighter,subframe:float=0.) -> void:
	# The countdown is the common time base for local ticks and network
	# snapshots. Keep one sample per confirmed tick, even at high render rates.
	var elapsed:=maxf(0.,Rules.STEALTH_TIME-f.stealth)
	if not _echo_path.is_empty() and elapsed<_echo_path[-1].at:
		_echo_path.clear()
	if _echo_path.is_empty():
		set_skill_highlight(false)
		if _veiled:
			set_stealth(false)
		if not _echo:
			_echo=DevilEcho.new()
			add_child(_echo)
		_rig.hide()
		_halo.hide()
		_signals.hide()
		_echo.show()
		_echo_clock=elapsed
		rotation=Vector3.ZERO
		scale=Vector3.ONE
		reset_reaction()
		set_invulnerability(0.,0.,0.)
		set_pull(Vector3.ZERO,0.,false)
		paralysis=0.
		wall_stun=0.
		bolt=0.
	if _echo_path.is_empty() or elapsed>_echo_path[-1].at:
		_echo_path.append(EchoPose.new(elapsed,f))

	# Hold the entry point until the delay is filled. Between snapshots
	# interpolate the recorded path, never extrapolate from live velocity.
	var clock:=maxf(_echo_clock,elapsed+subframe)
	_echo_clock=clock
	var target:=clock-ECHO_DELAY
	while _echo_path.size()>1 and _echo_path[1].at<=target-DevilEcho.TRAIL_LIFE:
		_echo_path.pop_front()
	# Sample backwards from the ghost, never from the live body. A stopped
	# ghost sheds the remainder of its trail in place, even on a corner.
	var cursor:=_echo_path.size()-1
	var yaw:=0.
	for i in _echo.wake.size():
		var at:=target-i/30.
		while cursor>0 and _echo_path[cursor].at>at:
			cursor-=1
		var past:=_echo_path[cursor]
		var next:=_echo_path[mini(cursor+1,_echo_path.size()-1)]
		var u:=clampf((at-past.at)/maxf(.00001,next.at-past.at),0.,1.)
		var p:=past.point.lerp(next.point,u)
		if i==0:
			position=p
			yaw=lerp_angle(past.yaw,next.yaw,u)
		var delta:=p-position
		_echo.wake[i]=Vector4(delta.x,delta.y,delta.z,delta.length())
	_echo.sample(clock,yaw)
	visible=true

func set_aim_fade(amount:float) -> void:
	var fade:=.88*clampf(amount,0.,1.)
	if is_equal_approx(fade,_aim_fade):
		return
	var switching:=(_aim_fade>0.)!=(fade>0.)
	_aim_fade=fade
	if switching:
		_update_transparency()
	else:
		for paint in _paints:
			paint.set_shader_parameter("aim_fade",fade)
	_halo_paint.set_shader_parameter("aim_fade",fade)
	_signals.material_override.albedo_color=Color(1.,1.,1.,1.-fade)

func set_foreground_fade(amount:float) -> void:
	for mat in _paints:
		mat.set_shader_parameter("foreground_fade",amount)

func set_invulnerability(hitstop: float, shield: float, dash: float) -> void:
	# Gameplay timers also run on network clients. Flash independently of
	# pose sampling, which intentionally stops during the contact hold.
	var amount := 0.
	if hitstop > 0.:
		amount = .99*smoothstep(0.,Rules.LIGHT_STOP,hitstop)
	elif dash > .025:
		amount = .46+.5*sin(PI*clampf((dash-.025)/.12,0.,1.))
	elif shield > 0.:
		amount = (.48+.39*cos(TAU*shield*4.35))*smoothstep(0.,.075,shield)
	if amount == _invulnerable:
		return
	_invulnerable = amount
	for mat in _paints:
		mat.set_shader_parameter("invulnerable",amount)


func set_pull(toward:Vector3,weight:float,lifting:bool,progress:float=-1.0,remaining:float=0.0) -> void:
	if progress>=0:
		_tug_release=1.0
	elif _pull_phase>0.70 and not _tug.is_zero_approx():
		_tug_release=0.0
		_release_dir=_tug
	_pull_phase=progress
	_sink_distance=remaining
	_tug = toward.normalized()
	_force = clampf(weight,0.0,1.0) if not _tug.is_zero_approx() else 0.0
	_lifting = lifting


func _ground_slope() -> Vector3:
	# Estimate the tangent plane in the rig's local axes. This only poses the
	# shoes and resting hands, never the fighter root or the attack direction.
	const STEP := 0.32
	var side := position + _rig.basis.x * STEP
	var front := position + _rig.basis.z * STEP
	var y := Terrain.height_at(position.x,position.z)
	return Vector3(Terrain.height_at(side.x,side.z) - y, 0.0,
		Terrain.height_at(front.x,front.z) - y) / STEP


func reset_reaction() -> void:
	_ice_frame=false
	_thaw=null
	_held_pose=false
	_reacted=false
	_flash=-1.


func adopt_frozen_pose(other:Node3D) -> void:
	# Keep the contact frame when handing off from the close-up rig.
	# A block may already have moved, so leave this actor's root intact.
	if not other._ice_frame or other._last_skin!=_last_skin:
		return
	reset_reaction()
	set_pull(Vector3.ZERO,0.,false)
	animate_pose(0.,other._rig.basis.z,0.,false,0.,1,0.,0.,0.)
	_rig.transform=other._rig.transform
	_head.transform=other._head.transform
	for i in 2:
		_fists[i].transform=other._fists[i].transform
		_shoes[i].transform=other._shoes[i].transform
	if other._halo.visible:
		_charge_time=other._charge_time
		_stored_power=other._stored_power
		_stored_hand=other._stored_hand
		_halo.visible=true
		_halo.transform=other._halo.transform
		for param in ["charge","skull"]:
			_halo_paint.set_shader_parameter(param,other._halo_paint.get_shader_parameter(param))
	_paints[0].set_shader_parameter("squint",other._paints[0].get_shader_parameter("squint"))
	for mat in _paints:
		mat.set_shader_parameter("flash",other._flash)
	_flash=other._flash
	_ice_frame=true
	_reacted=true


func react_to_skill(skin:int,direction:Vector3,strength:float,elapsed:float,armored:=false,
		velocity:=Vector3.ZERO) -> void:
	# Apply at most once to a freshly sampled pose, including through hitstop.
	if _reacted or armored or strength<=0. or skin<0 or skin>=Rules.COUNT:
		return
	_reacted=true
	_thaw=null
	SkillReaction.apply(self,skin,direction,clampf(strength,0.,1.),maxf(0.,elapsed),velocity)
	if _halo.visible: _align_charge(_stored_hand,true)


func _align_charge(hand:int,fit:bool) -> void:
	var glove:=_fists[1 if hand>0 else 0]
	_halo.position=glove.position
	if fit: _halo.scale=Vector3.ONE*(glove.scale.x*2.26)
	var to_head:=(_head.position-_halo.position)/_halo.scale.x
	_halo_paint.set_shader_parameter("skull",Vector4(to_head.x,to_head.y,to_head.z,.69/_halo.scale.x))


func animate_pose(delta: float, facing: Vector3, speed: float, airborne: bool, punch: float,
		hand: int, dash: float, hurt: float, power: float, reach: float = 2.35, showcase: bool = false,
		diving: bool = false, recoil: float = 0.0, render_dt: float = -1.0,
		windup: float = 0.0, impact_dir: Vector3 = Vector3.ZERO, cast_progress: float = -1.0,
		contact_point:Vector3=Vector3.ZERO, preparing:bool=false, cast_pending:bool=false,
		dive_windup:float=0., dive_recovery:float=0., hitstop:bool=false, frozen:bool=false,
		cast_pitch:=0.) -> void:
	# Freeze only the local rig. The root can still slide, be carried or fly
	# with its block. A thaw or a new freeze supersedes any older hitstop.
	if frozen and _ice_frame:
		# Holding attack continues to build power in the block. Only the
		# charge indicator changes, never the frozen glove or its pose.
		if power!=_stored_power:
			_stored_power=power
			_stored_hand=-hand
			_halo.visible=power>0.
			if _halo.visible:
				_halo_paint.set_shader_parameter("charge",Vector2(power,_charge_time*.92*_stored_hand))
				_align_charge(_stored_hand,true)
		return
	# Presentation only. A new action or impact always takes priority and
	# motion and charge continue on the same frame the ice breaks.
	if _ice_frame and not frozen:
		_thaw=SkillReaction.Thaw.new(self)
	elif _thaw:
		_thaw.elapsed+=render_dt if render_dt>=0. else delta
	if _thaw and (_thaw.elapsed>=SkillReaction.Thaw.DURATION or frozen or hitstop or
			hurt>_last_hurt+.04 or showcase or _lifting or _pull_phase>=0. or punch>0. or
			preparing or windup>0. or diving or cast_progress>=0. or dash>0.):
		_thaw=null
		_flash=-1.
	if frozen!=_ice_frame:
		_ice_frame=frozen
		_held_pose=false
	# Sample the contact pose once, then hold every transform and shader clock.
	if hitstop and _held_pose:
		return
	if _reacted:
		# Resample the normal expression after the skill's facial pose.
		_flash=-1.
		_reacted=false
	_held_pose = hitstop
	_foot_planted = false
	if hitstop:
		delta = 0.
		render_dt = 0.
	var armor := 0.
	if cast_pending and not showcase:
		var hit: float = Rules.CAST_DELAY[_last_skin] / Rules.CAST_LENGTH[_last_skin]
		armor = clampf(cast_progress / maxf(hit,.001),.001,1.)
	var shock := .0
	if paralysis>0. and not showcase:
		shock=(.78+.22*sin(_phase*26.))*smoothstep(.0,.08,paralysis)
	if shock!=_shock_glow:
		for mat in _paints:
			mat.set_shader_parameter("shock",shock)
		_shock_glow=shock
	if armor != _armor:
		for mat in _paints:
			mat.set_shader_parameter("armor",armor)
		_armor = armor
	# The controller supplies actual extension. The outbound and return arcs
	# have different heights, but meet at the very same resting/contact points.
	var strike := clampf(punch,0.0,1.0) if cast_progress < 0 else 0.0
	if hand != _last_hand or strike <= 0.0 or strike > _last_strike:
		_returning = false
	elif strike < _last_strike:
		_returning = true
	_last_hand = hand
	_last_strike = strike
	var charging := power > 0.0 and not showcase and not diving
	if charging:
		_stored_power = power
		_stored_hand = -hand
	elif not preparing or hand != _stored_hand:
		_stored_power = 0.0
	var draw_hand := -hand if charging else hand
	# The first windup sample can legitimately be zero. Carry the previous
	# grip through release and progressively transfer it into the extension.
	var pull := power if charging else lerpf(windup,1.0-strike,_stored_power)
	var sweep := sin(PI*strike)
	var twist := draw_hand*0.38*pull - hand*0.27*sweep



	# Normalize light and heavy reactions separately. The first quarter
	# compresses on the incoming axis. The middle stretches into flight.
	var real_dt:=render_dt if render_dt>=0.0 else delta
	_tug_release=minf(1.0,_tug_release+real_dt/0.18)
	if showcase or _lifting or hurt>_last_hurt+0.04:
		_tug_release=1.0
	if hurt > _last_hurt + 0.04 or _last_hurt <= 0.0:
		_hurt_peak = hurt
		_hurt_age=0.0
	elif hurt <= 0.0:
		_hurt_peak = 0.0
	_hurt_age+=real_dt
	if hitstop:
		_hurt_age=maxf(_hurt_age,.034)
	_last_hurt = hurt
	var hit_t := clampf(1.0-hurt/maxf(_hurt_peak,0.001),0.0,1.0)
	# Inner-lane hits already have a pronounced squash and spring.
	var suction := 0.0 if showcase else _force*(1.0-0.18*smoothstep(0.0,0.2,hurt))
	var peak := _hurt_peak*(1.0-0.85*suction)*smoothstep(0.0,0.033,_hurt_age)
	var crush := peak*(1.0-smoothstep(0.065,0.235,hit_t))
	var launch := peak*smoothstep(0.11,0.245,hit_t)*(1.0-smoothstep(0.255,0.41,hit_t))
	# A damped spring alternates between flattened and elongated shapes.
	# Each hit starts its own cycle, independent of frame rate or hit stop.
	var cycle := maxf(0.0,hit_t-0.325)*TAU*3.71
	var ease := peak*(1.0-smoothstep(0.34,1.0,hit_t))
	var rebound := sin(cycle)*ease
	var ripple := sin(maxf(0.0,cycle-0.77))*ease
	var flail := peak*(1.0-smoothstep(0.27,0.85,hit_t))
	# The impact spring runs on real time while the combat clock is stopped.
	# Only local mesh transforms respond, leaving the physical root and aim intact.
	if recoil>_last_kick+0.05:
		_kick_age=0
	_kick_age+=real_dt
	if hitstop:
		_kick_age=maxf(_kick_age,.031)
	_last_kick=recoil
	var kick := 0.0 if showcase else clampf(recoil,0.0,1.0)*smoothstep(0.0,0.030,_kick_age)
	var jolt := 0.0 if showcase else maxf(kick,hurt)
	if jolt > _last_jolt + 0.05:
		_jolt_age = 0.0
	else:
		_jolt_age += render_dt if render_dt>=0.0 else delta
	_last_jolt = jolt
	var phase := TAU * _jolt_age
	var wobble := maxf(kick,0.45*hurt) * (0.52 + 0.48*jolt)
	var spring := cos(phase*10.0)
	var recoil_z := kick*(0.26+0.09*spring)
	var squeeze := kick*(0.102+0.052*spring)
	var ready_dive := clampf(1.-dive_windup/Rules.DIVE_WINDUP,0.,1.)
	if diving:
		_dive_age = smoothstep(.62,1.,ready_dive)
	elif dive_recovery>0.:
		_dive_age = 0.
	else:
		_dive_age = move_toward(_dive_age,0.,delta*12.)
	var dive := smoothstep(0.0,1.0,_dive_age)
	_phase += delta * 4.3
	_stride += delta * (6.7 + 1.25 * speed)
	_run = lerpf(_run, clampf(speed * 0.15, 0.0, 1.0), 1.0 - exp(-18.0 * delta))
	if showcase:
		_rig.rotation.y = 0.0
		_look = _look.lerp(facing, 1.0 - exp(-12.0 * delta))
	else:
		# Never interpolate the facing direction. Side steps, backpedalling and
		# running animate the feet independently of the direction of the fist.
		var forward := Vector3(facing.x,0.0,facing.z).normalized()
		if forward.is_zero_approx():
			forward = _rig.basis.z
		_rig.rotation.y = atan2(forward.x,forward.z)
		var motion := position - _last_p
		motion.y = 0.0
		if speed > 0.1 and motion.length_squared() > 0.000001 and motion.length_squared() < 2.0:
			var local_dir := _rig.basis.transposed() * motion.normalized()
			_travel = _travel.lerp(local_dir, 1.0 - exp(-24.0*delta))
		elif speed <= 0.1:
			_travel = Vector3.BACK
	_last_p = position
	if _was_airborne and not airborne:
		_squash = 1.0
	_was_airborne = airborne
	_lift = move_toward(_lift, 1.0 if airborne else 0.0, delta*9.5)
	_squash = move_toward(_squash, 0.0, delta*6.2)
	var hit_axis := _rig.basis.transposed() * Vector3(impact_dir.x,0.0,impact_dir.z).normalized()
	if hit_axis.is_zero_approx():
		hit_axis = Vector3.FORWARD
	var broadside := hit_axis.x*hit_axis.x
	var squint := maxf(crush,0.49*ripple)
	var flash := 0.195 * squint
	if absf(_flash - flash) > 0.002 or (_flash > 0.0 and flash == 0.0):
		_flash = flash
		_paints[0].set_shader_parameter("squint",squint)
		for mat in _paints:
			mat.set_shader_parameter("flash", flash)

	var walk := _run * (1.0 - _lift) * (1.0 - dash) * (1.0 - 0.48 * maxf(dive,strike))
	var swing := sin(_stride) * walk
	var bob := 0.04 * sin(_phase) * (1.0 - walk) + 0.095 * absf(swing)
	var press := 0.18 * _squash + 0.13 * pull
	var aim := facing if showcase else Vector3.BACK
	var travel := _look if showcase else _travel
	var lean := travel * (_run * 0.105 + 0.16 * dash) + aim * (
		(0.115 if showcase else 0.32) * strike - 0.22 * pull)
	var shake := power * sin(_phase * 19.0) * 0.018
	_head.position = Vector3(shake + 0.033 * swing, 1.056 + bob - press + 0.12*dive, 0.0) + lean
	var roll := sin(_phase * 0.7) * 0.04 + 0.075 * swing - 0.12 * travel.x * _run
	if not showcase:
		_head.position += Vector3(draw_hand*0.14*pull - hand*0.105*strike,
			(0.19*broadside-0.095)*crush + 0.145*launch,0)
		_head.position += hit_axis * (0.23*crush + 0.42*launch - 0.17*rebound)
		_head.position.y -= 0.098*ripple
		roll += hand*0.16*strike - draw_hand*0.18*pull
		roll -= (0.55*hit_axis.x+0.22*hand*absf(hit_axis.z))*(crush + 0.83*launch - 0.38*rebound)
	if jolt > 0.0:
		_head.position += Vector3(hand*0.058*sin(phase*11.0+0.76),0.039*sin(phase*13.0-0.32),
			0.033*sin(phase*10.0)) * wobble - Vector3.BACK*recoil_z
		roll += hand * wobble * (0.076*sin(phase*10.0-1.2) - 0.12)
	var head_angles: Vector3
	if showcase:
		var pitch := -0.60
		var yaw := 0.0
		var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
		if camera != null and camera.projection == Camera3D.PROJECTION_PERSPECTIVE:
			var sight := camera.global_position - _head.global_position
			pitch = -atan2(sight.y, Vector2(sight.x,sight.z).length())
			yaw = atan2(sight.x,sight.z) * 0.84
		head_angles = Vector3(pitch - 0.075 * _look.z + 0.06 * swing - 0.08 * _lift,
			yaw + 0.27 * _look.x + hand * (0.145 * punch - 0.105 * power), roll)
	else:
		var pitch := 0.53*dive + hit_axis.z * (0.43*crush + 0.29*launch - 0.16*rebound)
		head_angles = Vector3(pitch,twist*0.68,roll*(1.0-0.74*dive))
	var stretch := 1.0 - press * 0.83 + 0.047 * _lift + bob * 0.36 + 0.075*dive - 0.49*squeeze
	stretch = maxf(0.55,stretch + 0.19*dive)
	var width := 0.69 / sqrt(stretch)
	var size := Vector3(width*(1.0+0.68*squeeze), 0.69 * stretch,
		width/(1.0+0.68*squeeze))
	var base := Basis.from_euler(head_angles) * Basis.from_scale(size)
	if hurt > 0.0:
		# Orient the deformation in the hit frame, not the camera's frame.
		# Wider cheek and narrower vertical axes keep frontal hits readable.
		var axes := Basis(Vector3.UP.cross(hit_axis),Vector3.UP,hit_axis)
		var deform := Vector3(1.0+(0.48-0.14*broadside)*crush-0.24*launch+0.24*rebound,
			1.0+(0.50*broadside-0.32)*crush+(0.23-0.37*broadside)*launch-0.205*rebound,
			1.0-0.51*crush+0.49*launch-0.26*rebound)
		base = axes * Basis.from_scale(deform) * axes.transposed() * base
	# The head arcs above the feet, then curls down to the fixed rift.
	# The hands and feet trail this turn. On arrival they overtake the head.
	var tug:=Vector3.ZERO
	var progress:=maxf(_pull_phase,0.0)
	var arc_lift:=sin(PI*progress)*smoothstep(0.0,0.31,progress)
	var curl:=sin(progress*PI*1.53)*arc_lift
	var pinch:=smoothstep(0.42,0.87,progress)*(1.0-smoothstep(0.87,1.0,progress))
	var recoil_arc:=sin(_tug_release*TAU)*pow(1.0-_tug_release,2.0)
	if _pull_phase>=0 and not _tug.is_zero_approx():
		tug=_rig.global_basis.transposed()*_tug
		var rotation_axis:=tug.cross(Vector3.UP).normalized()
		base=Basis(rotation_axis,-0.54*curl)*base
		_head.position+=Vector3.UP*(0.41*arc_lift)-tug*(0.27*arc_lift-0.16*pinch)
		base=Basis.from_scale(Vector3.ONE*(1.0-0.28*pinch))*base
	elif _tug_release<1:
		tug=_rig.global_basis.transposed()*_release_dir
		_head.position+=(tug*0.31+Vector3.UP*0.12)*recoil_arc
		base=Basis.from_scale(Vector3(1.0+0.15*recoil_arc,1.0-0.29*recoil_arc,1.0+0.15*recoil_arc))*base
	if suction > 0.0:
		if not _deformed:
			_head.mesh = _pull_mesh
			if _skill_highlight:
				_paints[0].next_pass=null
		tug = _rig.global_basis.transposed() * _tug
		# Stretch the leading vertices toward a stationary world point while
		# the far side is still far behind. Let the cheek catch up at the end.
		var to_sink:=tug*_sink_distance+Vector3.UP*1.05-_head.position
		var local_sink:=base.inverse()*to_sink
		var axis:=(base.inverse()*tug).normalized().slerp(local_sink.normalized(),smoothstep(0.16,0.96,_sink_distance))
		var extra:=clampf(local_sink.length()-2.24,-0.80,2.25)
		_paints[0].set_shader_parameter("reach_extra",extra)
		_paints[0].set_shader_parameter("suction",Vector4(axis.x,axis.y,axis.z,suction))
		_deformed = true
	elif _deformed:
		_head.mesh = _ball
		if _skill_highlight:
			_paints[0].next_pass=_skill_aura
		_paints[0].set_shader_parameter("suction",Vector4.ZERO)
		_deformed = false
	if _lifting and not showcase:
		_head.position.y -= 0.065
	_head.basis = base

	var slope := Vector3.ZERO if airborne or showcase else _ground_slope()
	var sole_pitch := -0.72 * atan(slope.z)
	var sole_roll := 0.72 * atan(slope.x)
	# Combat flips hand on release, so the next fist is currently -hand.
	var aura:=power if charging else _stored_power*(1.0-smoothstep(0.0,0.42,strike))
	_halo.visible = aura>0.0
	if _halo.visible:
		_charge_time += render_dt if render_dt >= 0.0 else delta
	else:
		_charge_time = 0.0
	for i in 2:
		var sign_x := float(2 * i - 1)
		var step := swing * sign_x
		var lead := 1.0 if hand == 2 * i - 1 else 0.0
		var other := 1.0 - lead
		var drawn := 1.0 if draw_hand == 2*i - 1 else 0.0
		var sock := _shoes[i]
		var toe_lift := maxf(0.0, cos(_stride) * sign_x) * 0.244 * walk
		sock.position = Vector3(sign_x * (0.288 + 0.09 * _lift), 0.189 + toe_lift + 0.095 * _lift, 0.135 if showcase else 0.01)
		sock.position += Vector3(travel.x*0.125,0.0,travel.z*0.39) * step
		sock.position.z += sign_x * _lift * 0.195 - 0.32 * dash
		if not showcase:
			sock.position.x += sign_x * (0.056 * strike + 0.09*pull)
			sock.position.z += sign_x * (0.20*hand*strike - 0.18*draw_hand*pull)
			sock.position += Vector3(sign_x*(0.22*crush+0.11*flail-0.095*ripple),0.32*launch+0.12*flail,
				sign_x*0.24*launch) - hit_axis * (0.14*crush+0.37*launch)
			if dive>0:
				sock.position = sock.position.lerp(Vector3(sign_x * 0.62, 1.17, -0.61),dive)
		sock.position.y += clampf(slope.dot(sock.position), -0.24, 0.32)
		sock.position += Vector3.UP*(0.32+sign_x*0.095)*arc_lift
		sock.position += tug*(-0.55*arc_lift-0.17*curl+0.44*recoil_arc)
		var toe_turn := _look.x * 0.65 if showcase else travel.x * _run * 0.21
		sock.rotation = Vector3(sole_pitch - 0.31 * step * travel.z + 0.19 * _lift,
			toe_turn + sign_x * 0.12, sole_roll + sign_x * 0.09 * _lift)
		sock.rotation += Vector3(0.91*dive+0.29*launch,twist*0.52,sign_x*0.70*flail)
		sock.scale = Vector3(0.222, 0.187, 0.31)

		var fist := _fists[i]
		fist.rotation = Vector3.ZERO
		var center := Vector3(sign_x * (0.794 + 0.068 * _lift), 0.662 + bob + 0.075 * sin(_phase + sign_x) + 0.42 * _lift, 0.12)
		center.z -= 0.31 * step * travel.z + 0.52 * dash
		center.x -= 0.060 * step * travel.x
		center.y -= 0.25 * _squash + 0.18 * step
		center.y += clampf(slope.dot(center) - 0.32, 0.0, 0.38)
		if not showcase:
			# Opposite hand comes forward as the striking shoulder draws back.
			center += Vector3(sign_x*drawn*0.19,0.17+0.06*drawn,0.29-0.92*drawn)*pull
			center = center.lerp(Vector3(sign_x*0.88,0.85,-0.28),strike*other)
			if dive>0:
				var fold := sin(PI*dive)
				center = center.lerp(Vector3(sign_x*0.37,0.33,0.24),dive)
				center += Vector3(sign_x*0.34,0.65,-0.18)*fold
			center += Vector3(sign_x*(0.45*crush+0.29*launch-0.13*rebound),
				0.38*crush + (0.58+sign_x*0.23)*launch - 0.17*rebound,0.40*sign_x*flail)
			center -= hit_axis*(0.16*crush + 0.59*launch-0.17*ripple)
		var drive := 0. if stroke.kicking and not showcase else strike * lead
		var target := aim * (1.40 if showcase else maxf(0.0, reach - 0.82))
		if showcase:
			target += Vector3(facing.z,0.0,-facing.x) * sign_x * 0.115
		target.y = 0.96
		if not contact_point.is_zero_approx() and not showcase:
			target=_rig.basis.transposed()*contact_point
		fist.position = center.lerp(target, drive)
		var arc := sin(drive * PI)
		if showcase:
			var cross_body := maxf(0.0, -facing.x * sign_x)
			fist.position += Vector3(0.0, 0.18 - 0.27 * cross_body, 0.78 * cross_body) * arc
		var boost := 0.094 if showcase else 0.130 + 0.110 * smoothstep(2.48,4.48,reach)
		var radius := 0.232 + boost * drive + 0.13 * dive
		if charging and drawn > 0.0:
			var ready := smoothstep(0.97,1.0,power)
			var beat := TAU * _charge_time
			var pulse := sin(beat*2.25)
			radius += 0.156*power + ready*(0.049 + 0.012*pulse)
			fist.position += Vector3(0.022*sin(beat*14.0),0.018*sin(beat*16.0),
				0.015*cos(beat*12.0)) * (power*power + 0.32*ready)
		elif not showcase:
			radius += (1.0-drive)*drawn*(0.048*pull+0.156*_stored_power*pull)
		fist.scale = Vector3.ONE * radius
		if not showcase:
			var punch_back := kick * (0.52 + 0.48 * lead)
			var energy := maxf(0.57*hurt,punch_back)
			if energy > 0.0:
				# Faster hand vibration, offset between left and right. The
				# striking fist stays close to contact while the other snaps back.
				var spin := phase * (14.0+sign_x) + sign_x*1.17
				fist.position += Vector3(0.058*sin(spin),0.045*cos(spin*0.84),
					0.039*sin(spin*0.78)) * energy
				fist.position.z -= kick * (0.04*drive+0.24*other)
				fist.position.x += sign_x * 0.13*other*kick
			var squash := 0.24*drive*kick*(0.63+0.37*spring) + 0.13*crush
			var depth := 1.0 + 0.39*arc - squash
			var girth := radius / sqrt(depth)
			fist.scale = Vector3(girth,girth,radius*depth)
			if _lifting:
				# Grip the underside of the block at its two front corners.
				fist.position = Vector3(sign_x*0.73,1.712+0.018*step,0.32)
				fist.scale = Vector3(0.303,0.224,0.289)
			elif _pull_phase>=0 or _tug_release<1:
				var side:=tug.cross(Vector3.UP)
				fist.position+=Vector3(-sign_x*0.17,0.40+sign_x*0.14,0.0)*arc_lift
				fist.position+=tug*(-0.43*arc_lift+0.40*recoil_arc)+side*(sign_x*0.36*curl)
				fist.scale*=1.0-0.21*pinch
			if _halo.visible and drawn > 0.0:
				_halo.position = fist.position
				_halo.scale = Vector3.ONE * (radius*2.26)
				_halo_paint.set_shader_parameter("charge", Vector2(aura, _charge_time*0.92*sign_x))
	_signals.visible = false
	if showcase or _lifting:
		return
	if diving and dive_windup > 0.:
		_gather_dive(ready_dive)
	elif dive_recovery > 0.:
		_land_dive(clampf(1.-dive_recovery/Rules.DIVE_RECOVERY,0.,1.),slope)
	elif cast_progress >= 0.0:
		# Keep the loaded arm in the same pose it held on the previous
		# frame. Only the free arm casts, including through hit stop.
		if charging:
			stroke.apply(self,_last_skin,draw_hand,pull,0.0,false,0.0)
		SkillPose.apply(self,_last_skin,cast_progress,hand,charging,cast_pitch)
	elif stroke.kicking and (strike>0. or windup>0.):
		stroke.kick_ball(self,hand,windup,strike,_returning,_rig.basis.transposed()*contact_point)
	elif pull>0.0 or strike>0.0:
		# A held jab can start charging the opposite glove during hitstop.
		# Finish the outgoing arm on its own path while the next one winds up.
		if strike>0.0 and charging:
			stroke.apply(self,_last_skin,hand,0.0,strike,_returning,kick)
			stroke.apply(self,_last_skin,draw_hand,pull*smoothstep(0.0,0.5,1.0-strike),0.0,false,0.0)
		else:
			stroke.apply(self,_last_skin,draw_hand,pull,strike,_returning,kick)
		# Only the upper body tracks elevation. Keep the planted foot and
		# the physical origin still even for a downward punch from the air.
		if strike>0. and not contact_point.is_zero_approx():
			var ray := _rig.basis.transposed()*contact_point-Vector3.UP
			var tilt := -atan2(ray.y,Vector2(ray.x,ray.z).length())*strike
			var yaw := atan2(ray.x,maxf(.06,ray.z))*strike
			_head.basis = Basis.from_euler(Vector3(.53*tilt,.49*yaw,.16*tilt*hand))*_head.basis
			var lead := _fists[1 if hand>0 else 0]
			lead.basis = Basis.from_euler(Vector3(tilt,yaw,.0))*lead.basis
			_fists[0 if hand>0 else 1].position.y += .22*tilt
	var recovery := clampf(1.-dive_recovery/Rules.DIVE_RECOVERY,0.,1.) if dive_recovery>0. else -1.
	if shock>0.:
		_head.position += Vector3(.049*sin(_phase*27.),.036*cos(_phase*31.),.0)*shock
		_head.rotate_z(.092*shock*sin(_phase*21.))
	if _thaw: SkillReaction.thaw(self,_thaw,squint,flash)
	if _halo.visible: _align_charge(draw_hand,_thaw!=null)
	_signals.electricity(bolt>0.,paralysis,real_dt,_fists[0].position,_fists[1].position)
	var signal_hand := hand if cast_pending else draw_hand
	_signals.sample(_head.position,_fists[1 if signal_hand>0 else 0].position,tint(_last_skin),
		signal_hand,recovery,ready_dive if diving and dive_windup>0. else 0.,armor,pull if preparing else .0,
		wall_stun,charging and _last_skin==3)


func grip_ledge(top:Vector3,inward:Vector3,velocity:Vector3) -> void:
	# Anchor the hands to the world-space lip as the physical body rises.
	# The landing on a sloping shore can be higher or lower than its rim.
	var lip:=top-inward*Rules.Cover.LEDGE_STEP
	var shore:=Rules.flat(lip).length()>Terrain.RADIUS-.035
	var support:=AABB()
	if shore:
		lip.y=Terrain.height_at(lip.x,lip.z)
	else:
		for box:AABB in Rules.Cover.Forts.BLOCKS:
			if absf(box.end.y-top.y)<.03 and Rules.Cover.within(box,top):
				support=box
				break
	var height:=lip.y-position.y
	var depth:=(lip-position).dot(inward)
	var across:=1.-smoothstep(-Rules.Cover.LEDGE_STEP,Rules.Cover.LEDGE_OFFSET,depth)
	var wall:=smoothstep(1.53,2.08,height)
	var lift:=smoothstep(.0,5.,velocity.y)
	var tuck:=1.-smoothstep(-.22,1.28,height)
	var swing:=sin(_phase*1.32)
	var stride:=sin(height*5.4)*lift
	var weight:=1.-smoothstep(.13,1.,across)
	# Keep the cheek outside the wall. Tip forward over the planted hands
	# once the chin clears the edge and draw a knee up to the landing.
	var lean:=smoothstep(.12,.94,tuck)
	var head:=Vector3(.045*stride,.96+.024*swing-.10*tuck,-.235+.49*lean)
	_head.position=_head.position.lerp(head,weight)
	_head.rotation=Vector3(-.28+.93*lean,.05*stride,.048*swing+.07*stride)*weight
	_head.scale=_head.scale.lerp(Vector3(.69,.70-.09*tuck,.67),weight)
	for i in 2:
		var side:=float(2*i-1)
		var hand:=_fists[i]
		# At a corner each palm lands on a different face. The two
		# contact heights can also differ on a sloping island rim.
		var grip:=lip+_rig.basis.x*(side*.61)
		if shore:
			grip.y=Terrain.height_at(grip.x,grip.z)
		elif support.has_volume():
			grip=(grip+inward*.11).clamp(support.position,support.end)
		var rim:=_rig.basis.transposed()*(grip-position)+Vector3.UP*.155
		var brace:=Vector3(rim.x,1.57+side*(.12+.15*stride),rim.z-.24)
		hand.position=hand.position.lerp(rim.lerp(brace,wall),weight)
		hand.scale=hand.scale.lerp(Vector3(.255,.18+.07*wall,.247-.04*wall),weight)
		var foot:=_shoes[i]
		var step:=side*(.12+.11*stride)
		var knee:=tuck*(.36+side*.17)
		var sole:=Vector3(side*(.31+.15*tuck),.24+step+knee,-.14+.09*swing+side*.17+.48*knee)
		foot.position=foot.position.lerp(sole,weight)
		foot.rotation=foot.rotation.lerp(Vector3(.45-.89*knee,.18*side,.11*side),weight)


func _gather_dive(u: float) -> void:
	# Tuck the feet, lift both gloves over the crown, then swing them down
	# together into the fully extended falling pose before gravity resumes.
	var gather := smoothstep(.0,.51,u)*(1.-smoothstep(.68,1.,u))
	var spread := sin(PI*smoothstep(.0,.55,u))
	var arc := sin(PI*smoothstep(.62,1.,u))
	_head.position += Vector3(0.,-.23,-.22)*gather
	_head.basis = Basis(Vector3.RIGHT,-.56*gather+.28*arc)*_head.basis*Basis.from_scale(
		Vector3(1.+.18*gather,1.-.30*gather,1.+.18*gather))
	for i in 2:
		var s := float(i*2-1)
		var fist := _fists[i]
		fist.position = fist.position.lerp(Vector3(s*.48,2.22,-.29),gather)
		fist.position += Vector3(s*.78,.11,-.13)*spread+Vector3(s*.37,-.16,.96)*arc
		fist.scale *= 1.+.68*gather
		var shoe := _shoes[i]
		shoe.position = shoe.position.lerp(Vector3(s*.42,.72,.73),gather)
		shoe.rotation.x -= .93*gather


func _land_dive(u: float, slope: Vector3) -> void:
	# A brief wide plant locks the hands to the surface. The body rebounds
	# once while the wrists separate, then unwinds into a neutral stance.
	var weight := 1.-smoothstep(.33,.98,u)
	var press := 1.-smoothstep(.08,.44,u)
	var rebound := sin(PI*smoothstep(.19,.72,u))
	var spread := smoothstep(.04,.42,u)
	var wobble := .31*sin(TAU*u*1.95)*weight
	_head.position += Vector3(wobble*.36,-.13*weight-.09*press+.12*rebound,.21*weight)
	_head.basis = Basis.from_euler(Vector3(.34*weight-.12*rebound,.58*wobble,wobble))*_head.basis*Basis.from_scale(
		Vector3(1.+.16*press-.05*rebound,1.-.20*press+.13*rebound,1.+.13*press))
	for i in 2:
		var s := float(i*2-1)
		var fist := _fists[i]
		var plant := Vector3(s*(.45+.39*spread),.285+.075*press,.54-.18*spread)
		plant.y += clampf(slope.dot(plant),-.22,.45)
		fist.position = fist.position.lerp(plant,weight)
		fist.scale *= 1.+.46*weight
		var shoe := _shoes[i]
		shoe.position += Vector3(s*.20,0.,-.37)*weight
		shoe.rotation.y += s*.27*weight

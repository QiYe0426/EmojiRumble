shader_type spatial;
render_mode unshaded, cull_back;

// Soften the painted studio highlights without flattening the sculpted features.
// Body, mitts/boots, sculpted details and flat face prints share combat cues.
uniform int part;
uniform vec4 midtone;
uniform float flash;
uniform float armor;
uniform float shock;
uniform float invulnerable;
uniform bool skill_highlight = false;
uniform float foreground_fade = 0.;
uniform float aim_fade = 0.;
uniform bool cloaked = false;
uniform float squint;
uniform vec4 suction;
uniform float reach_extra;
uniform mat4 world_to_head;

void vertex() {
	if (suction.w > 0.) {
		// Move eyes, rear emblem and accessories in the same space as the
		// sphere so the rift can't pull the surface out from under them.
		mat4 to_head = world_to_head * MODEL_MATRIX;
		vec3 p = (to_head * vec4(VERTEX, 1.)).xyz;
		vec3 axis = suction.xyz;
		float x = dot(p,axis);
		vec3 radial = p - x*axis;
		float u = clamp(0.5*(x+1.0),0.0,1.0);
		float v = 1.0-u;
		float k = suction.w;
		float pinch = k*(2.0-k);
		float tip = 1.13 + reach_extra;
		float along = x + k*(0.11*x + tip*u*u*u*u - 0.105*v*v);
		float width = 1.0 - pinch*(0.026 + 0.17*v*v + 0.95*u*u);
		VERTEX = (inverse(to_head) * vec4(axis*along + radial*width,1.)).xyz;
		if (part == 0) {
			float slope = 1.0 + k*(0.11 + 4.0*tip*u*u*u + 0.105*v);
			float taper = pinch*(0.17*v - 0.95*u);
			NORMAL = normalize(axis*(x*width - dot(radial,radial)*taper) + radial*slope);
		}
	}
}

vec3 shade(vec3 n, vec3 c) {
	// A broad shadow band and a small satin highlight. Soften the edges
	// over a pixel even on a distant player's moving hands.
	float light = dot(n, normalize(vec3(-.44,.82,.64)));
	float aa = max(.055, fwidth(light));
	float lit = smoothstep(-.08-aa, -.08+aa, light);
	float cap = smoothstep(.84-aa, .84+aa, light);
	if (part == 0) {
		c = mix(midtone.rgb, c, .32);
	}
	float warm = smoothstep(.12, .54, c.r-c.b);
	vec3 shadow = mix(vec3(.77,.76,.90), vec3(.964,.735,.684), warm);
	vec3 col = c * mix(shadow, vec3(1.), .80*lit + .20*smoothstep(-.9,.9,light));
	float shine = part == 2 ? .065 : .118;
	return mix(col, vec3(1.,.964,.89), shine*cap*max(c.r,max(c.g,c.b)));
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	float facing = clamp(dot(n,v),0.,1.);
	float rim = pow(1.-facing,2.2);
	vec3 col = part == 3 ? COLOR.rgb : shade(n,COLOR.rgb);
	col += flash * (part == 3 ? .17 : .68);
	if (part == 0) {
		col *= 1.-vec3(.0,.12,.15)*squint;
	}
	if (skill_highlight) {
		float pulse = .91 + .09*sin(TIME*4.8);
		float edge = 1.-smoothstep(.12,.81,facing);
		vec3 blue = mix(vec3(.02,.46,1.),vec3(.54,.95,1.),1.-smoothstep(.04,.48,facing));
		col = mix(col,blue,pulse*edge*edge) + pulse*vec3(.005,.12,.38)*(.18+.84*edge);
	}
	if (armor > 0.) {
		float edge = 1.-smoothstep(.355,.475,facing);
		float sweep = 1.-smoothstep(.015,.21,abs(n.y+.38*n.x+1.28-2.56*armor));
		float heat = smoothstep(.06,.27,facing)+.40*sweep;
		vec3 gold = mix(vec3(1.,.38,.015),vec3(1.,.91,.20),min(1.,heat));
		col = mix(col,gold,edge) + vec3(1.,.77,.23)*(.14*sweep+.16*rim+.05*armor);
	}
	if (shock > 0.) {
		float sparks = .12 + .88*(1.-smoothstep(.14,.42,facing));
		col = col*(1.-.20*shock) + vec3(1.,.91,.19)*sparks*shock;
	}
	// One depth-tested screen-door mask across all layers. This also keeps
	// the eyes from showing through the back when aiming over the shoulder.
	float coverage = (1.-foreground_fade)*(1.-aim_fade);
	if (invulnerable > 0.) {
		float edge = 1.-smoothstep(.28,.46,facing);
		coverage *= 1.-.22*invulnerable*(1.-edge);
		vec3 cyan = mix(vec3(.18,.80,.98),vec3(.82,.96,1.),smoothstep(.04,.29,facing));
		float outline = armor > 0. ? 0. : edge*smoothstep(0.,.34,invulnerable);
		col = mix(col+vec3(.07,.14,.18)*invulnerable,cyan,outline);
	}
	if (cloaked) {
		float distance_fade = smoothstep(1.8,5.7,length(VERTEX));
		float elevation = smoothstep(-.42,.25,INV_VIEW_MATRIX[2].y);
		float density = (.41+.59*elevation) * (.43+.57*distance_fade);
		float fringe = 1.-smoothstep(.0,.65,facing);
		col = mix(col,vec3(.56,.17,1.),.56)+fringe*vec3(.43,.30,.58);
		coverage *= density*(.21+.18*fringe);
	}
	if (coverage < 1. && fract(52.982*fract(dot(floor(FRAGCOORD.xy),vec2(.06711056,.00583715)))) >= coverage) {
		discard;
	}
	ALBEDO = OUTPUT_IS_SRGB ? col : pow(max(col,vec3(0.)),vec3(2.2));
}

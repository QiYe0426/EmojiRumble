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

// xy is scale around the print's pivot, zw is its offset on the face.
// UV2.x is zero on the body, ice, heart props and the unanimated skin marks.
uniform vec4 eye_l = vec4(1.,1.,0.,0.);
uniform vec4 eye_r = vec4(1.,1.,0.,0.);
uniform vec4 lip = vec4(1.,1.,0.,0.);
uniform vec4 accent = vec4(1.,1.,0.,0.);
uniform vec4 cant = vec4(0.);
uniform float bow;
// xy rotates each brow about its own center. zw lifts it without the eyelid.
uniform vec4 brows = vec4(0.);
// Independent curvature on the two eyelids and two mouth corners.
uniform vec4 curl = vec4(0.);
// xyz = lateral, vertical and angular spring displacement. w = peel / side.
uniform vec4 ink_dark = vec4(0.);
uniform vec4 ink_edge = vec4(0.);
uniform mat4 ink_flight;
// xy = far width and height, zw = near width and height.
uniform vec4 ink_shape = vec4(1.);
uniform float ink_fraction : hint_range(0.,1.) = .5;

void vertex() {
	if (part == 3 && UV2.x > .5) {
		bool mouth = UV2.x > 2.5 && UV2.x < 3.5;
		vec4 move = UV2.x < 1.5 ? eye_l : (UV2.x < 2.5 ? eye_r : (mouth ? lip : accent));
		float angle = UV2.x < 1.5 ? cant.x : (UV2.x < 2.5 ? cant.y : (mouth ? cant.z : cant.w));
		if (UV2.x > 6.5) {
			move = UV2.x < 7.5 ? eye_l : eye_r;
			angle = UV2.x < 7.5 ? cant.x : cant.y;
		} else if (UV2.x > 4.5) {
			bool left_brow = UV2.x < 5.5;
			move = vec4(1.,1.,0.,left_brow ? brows.z : brows.w);
			angle = left_brow ? brows.x : brows.y;
		}
		vec2 xy = (VERTEX.xy-UV)*move.xy;
		if (mouth) {
			xy.y += (bow + (xy.x < 0. ? curl.z : curl.w))*xy.x*xy.x;
		} else if (UV2.x < 2.5) {
			xy.y += (UV2.x < 1.5 ? curl.x : curl.y)*xy.x*xy.x;
		}
		float a = cos(angle);
		float b = sin(angle);
		xy = mat2(vec2(a,b),vec2(-b,a))*xy + UV + move.zw;
		// Keep every paint layer at its authored radius even when the jaw stretches.
		float radius = length(VERTEX);
		xy *= min(1., .964/max(.001,length(xy)));
		VERTEX = vec3(xy,sqrt(max(.001,radius*radius-dot(xy,xy))));
		if (UV2.y > .5) {
			bool prism = UV2.y > 1.5;
			vec3 offset = prism ? ink_edge.xyz : ink_dark.xyz;
			float gain = mouth ? 1.07 : (UV2.x > 4.5 ? .72 : .93);
			vec3 axis = vec3(-offset.y,offset.x,offset.z)*gain;
			vec3 p = VERTEX;
			// Small changes around each feature as its shadow springs back.
			vec2 rest = prism ? vec2(-.014,-.039) : vec2(-.008,-.021);
			vec2 travel = abs(offset.xy-rest);
			float stretch = clamp(.82*travel.x-.68*travel.y,-.12,.12);
			vec3 stamp = p;
			stamp.xy += (p.xy-UV-move.zw)*vec2(stretch,-.8*stretch);
			vec3 tangent = cross(axis,stamp);
			VERTEX = normalize(stamp+tangent+.5*cross(axis,tangent))*(prism ? 1.0021 : 1.0039);
			if (UV2.x > 6.5) { VERTEX *= .74; }
			if (ink_dark.w > 0.) {
				// Keep the original long throw. The shorter echo travels a
				// fraction of the way from the front print to the far silhouette.
				float lift = ink_dark.w;
				vec3 rim = vec3(.122*ink_edge.w,-.073,-.38);
				vec3 pivot = vec3(0.,-.04,.86);
				vec3 shape = p-pivot;
				shape.xy *= prism ? ink_shape.zw : ink_shape.xy;
				vec3 airborne = (ink_flight*vec4(pivot+shape+rim,1.)).xyz;
				if (!prism) {
					VERTEX = mix(VERTEX,airborne,lift);
				} else {
					vec3 center = (ink_flight*vec4(rim+pivot,1.)).xyz;
					vec3 near_center = mix(pivot,center,ink_fraction);
					vec3 target = near_center+(airborne-center)*.70;
					vec3 q = mix(VERTEX,target,lift);
					// Lift the short echo to the cheek along the viewing ray.
					// Limit this correction to front views to avoid drawing on the back.
					vec3 front = normalize(ink_flight[2].xyz);
					vec3 eye = normalize(inverse(mat3(MODELVIEW_MATRIX))[2]);
					front = normalize(mix(front,eye,smoothstep(.26,.77,dot(eye,front))));
					float z = dot(q,front);
					vec3 on_plane = q-z*front;
					float r2 = dot(on_plane,on_plane);
					float depth2 = 1.0021*1.0021-r2;
					float surface = sqrt(max(0.,depth2));
					// Continue along the tangent near the rim so the outline
					// doesn't fold over as the print leaves the curved cheek.
					if (depth2 < .49) {
						surface = mix(surface,(.49+depth2)/1.4,lift);
					}
					if (UV2.x > 6.5) {
						// The real heart props cover these stencils before release.
						surface = (surface+.026)*smoothstep(.075,.39,lift);
					}
					VERTEX = q+front*max(0.,surface-z);
					vec3 pigment = mix(COLOR.rgb,vec3(.145,.084,.235),.24);
					COLOR.rgb = mix(COLOR.rgb,mix(pigment,midtone.rgb,.21),lift);
				}
			}
		}
	}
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

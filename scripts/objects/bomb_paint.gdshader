// Shared per live bomb. UV.x marks the lacquer only, keeping the skull ivory
// through every red beat. UV.y on the braid encodes 1 + distance along it.
shader_type spatial;
render_mode unshaded, cull_back;

uniform float heat : hint_range(0., 1.) = 0.;
uniform float cord_left : hint_range(0., 1.) = 1.;

vec3 braid(float u) {
	return vec3(.208*u*u*(2.2-1.2*u), .565+.351*u-.185*u*u*u, .022*sin(PI*u));
}

varying float local_height;
void vertex() {
	local_height = VERTEX.y;
	if (UV.y >= 1.) {
		float u = UV.y - 1.;
		// Cut away the spent length, leaving the twists at the base intact.
		if (u > cord_left) {
			VERTEX = braid(cord_left);
		}
	}
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float fall = smoothstep(-.7,.92,dot(n,normalize(vec3(-.54,.83,.64))));
	float rim = pow(1. - clamp(dot(n,normalize(VIEW)),0.,1.),2.2);
	vec3 hot = mix(vec3(.7686,.008,.153),vec3(1.,.51,.26),smoothstep(-.96,.95,local_height));
	vec3 c = mix(COLOR.rgb,hot,heat*UV.x);
	float lum = max(max(c.r,c.g),c.b);
	vec3 col = c*mix(vec3(.725,.693,.807),vec3(1.035,1.013,1.022),fall);
	col += vec3(1.,.84,.76)*(.032*fall+.023)*lum;
	vec3 h = normalize(normalize(VIEW)+vec3(-.82,1.08,.12));
	float nv = max(dot(n,h),0.);
	float hi = pow(nv,24.)*.14+smoothstep(.992,.998,nv)*.25;
	float back = smoothstep(.03,.84,dot(n,normalize(vec3(.77,.37,-.52))));
	col += hi*vec3(1.,.96,.88)*(.2+.8*lum);
	col += back*vec3(.19,.22,.28)*(.22+.78*lum);
	col += rim*vec3(.17,.12,.15)*lum;
	col += vec3(.23,.015,0.)*heat*UV.x;
	col = clamp(col,0.,1.);
	ALBEDO = OUTPUT_IS_SRGB ? col : pow(col,vec3(2.2));
}

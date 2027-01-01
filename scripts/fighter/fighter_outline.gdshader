shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;

uniform float coverage = 1.;

void vertex() {
	// Only the five contact ellipsoids use this pass. Scale the back shell
	// in screen space so that distant opponents still read as silhouettes.
	float distance_scale = (PROJECTION_MATRIX * MODELVIEW_MATRIX[3]).w;
	float diameter = abs(PROJECTION_MATRIX[1].y) * length(MODELVIEW_MATRIX[0].xyz);
	VERTEX *= 1. + clamp(.018 + .0022 * distance_scale / max(.001, diameter), .022, .068);
}

void fragment() {
	// Match the surface's screen-door pattern. The outline must never fill
	// holes left for first-person aiming, invulnerability or wall fading.
	if (coverage < 1. && fract(52.982*fract(dot(floor(FRAGCOORD.xy),vec2(.06711056,.00583715)))) >= coverage) {
		discard;
	}
	vec3 ink = vec3(.215, .166, .270);
	ALBEDO = OUTPUT_IS_SRGB ? ink : pow(ink, vec3(2.2));
}

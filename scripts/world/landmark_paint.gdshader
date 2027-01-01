shader_type spatial;
render_mode ambient_light_disabled, specular_disabled;
uniform float fade = 0.;

void fragment() {
	if (fade > 0. && fract(52.982 * fract(dot(floor(FRAGCOORD.xy),vec2(.06711,.00584)))) < fade) {
		discard;
	}
	ALBEDO = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb, vec3(2.2));
}

void light() {
	// Stable face colours independent of the orbiting camera. The lid,
	// lit wall and wall in shade read separately even on the north bank.
	float up = (mat3(INV_VIEW_MATRIX) * NORMAL).y;
	float lit = smoothstep(-.14,.10,dot(NORMAL,LIGHT));
	vec3 wall = mix(vec3(.831,.775,.905),vec3(.971,.948,.926),lit);
	vec3 face = mix(wall,vec3(1.,.995,.98),smoothstep(.53,.74,up));
	vec3 shadow = mix(vec3(.739,.803,.915),vec3(1.),ATTENUATION);
	DIFFUSE_LIGHT += face * shadow;
}

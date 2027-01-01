shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;

uniform vec4 ink;
uniform float fade = 0.;

void vertex() {
	// Unit-scale arena geometry. Clamp thickness at close range and let
	// distant details merge, well before the character strokes disappear.
	float depth = -(MODELVIEW_MATRIX * vec4(VERTEX,1.)).z;
	float width = clamp(.006 + .0037 * depth / abs(PROJECTION_MATRIX[1].y), .009, .056);
	VERTEX += NORMAL * width;
}

void fragment() {
	// The playing surface, ink and visibility proxy share one fade clock.
	if (fade > 0. && fract(52.982 * fract(dot(floor(FRAGCOORD.xy),vec2(.06711,.00584)))) < fade) {
		discard;
	}
	ALBEDO = OUTPUT_IS_SRGB ? ink.rgb : pow(ink.rgb, vec3(2.2));
}

shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never;

void vertex() {
	MODELVIEW_MATRIX = mat4(vec4(1.,0.,0.,0.),vec4(0.,1.,0.,0.),vec4(0.,0.,1.,0.),MODELVIEW_MATRIX[3]);
	VERTEX.y += .108*sin(TIME*4.65) - .021*cos(TIME*9.3);
}

void fragment() {
	vec2 p = vec2(abs(UV.x-.5),UV.y-.5);
	vec2 v = vec2(.274,.174);
	float d = 1.;
	for (int i=0;i<2;i++) {
		vec2 u = p+vec2(0.,.22-.273*float(i));
		d = min(d, length(u-v*clamp(dot(u,v)/dot(v,v),0.,1.)));
	}
	float aa = min(.055,max(.005,fwidth(d)*.51));
	vec3 col = mix(vec3(.039,.558,.691),vec3(1.,1.,.922),1.-smoothstep(.064-aa,.064+aa,d));
	ALPHA = .978*(1.-smoothstep(.107-aa,.107+aa,d));
	ALBEDO = OUTPUT_IS_SRGB ? col : pow(col,vec3(2.2));
}

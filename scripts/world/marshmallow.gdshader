shader_type spatial;
render_mode unshaded, fog_disabled;
uniform bool cloud = false;

void fragment() {
	vec3 n=normalize((INV_VIEW_MATRIX*vec4(NORMAL,0.)).xyz);
	vec3 col=COLOR.rgb;
	float diffuse=smoothstep(.03,.18,dot(n,normalize(vec3(-.6,1.,.45))));
	if (cloud) {
		col=mix(vec3(.788,.886,.949),vec3(.93,.961,.977),smoothstep(-.48,-.36,n.y-.135*n.x));
	} else {
		col*=mix(vec3(.785,.782,.897),vec3(.997,.991,.961),diffuse);
		col=mix(col,vec3(.56,.74,.76),.13);
	}
	ALBEDO=OUTPUT_IS_SRGB?col:pow(col,vec3(2.2));
}

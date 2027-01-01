shader_type spatial;
render_mode unshaded;
varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	float r = length(local.xz);
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL,0.)).xyz);
	vec3 col = COLOR.rgb;
	float a = atan(local.z, local.x+.00001);
	float strip = smoothstep(.25,.30,cos(6.*a));
	col = mix(col, vec3(1.,.959,.809), .975*strip*smoothstep(.938,.962,r));
	vec3 key = normalize(vec3(-.67,1.,.59));
	float diffuse = smoothstep(.28,.39,dot(n,key));
	col *= mix(vec3(.83,.73,.83),vec3(1.,1.,.972),diffuse);
	float aa = max(fwidth(r), .006);
	float border = min(abs(r-.945),abs(r-1.242));
	col = mix(col,vec3(.11,.35,.45),1.-smoothstep(.021-aa,.021+aa,border));
	float ripple = .5+.5*sin(6.*TIME-12.*r);
	float trim = 1.-smoothstep(.032,.047,abs(r-.816));
	col = mix(col, vec3(.96,1.,.85),trim*(.56+.23*ripple));
	float x = abs(local.x);
	float y = local.z - .59*x + .139;
	vec2 uv = vec2(x,min(abs(y+.196),abs(y-.196)));
	float tip = length(vec2(max(0.,x-.46),uv.y));
	col = mix(col,vec3(1.,1.,.89),1.-smoothstep(.085,.114,tip));
	ALBEDO = OUTPUT_IS_SRGB ? col : pow(col,vec3(2.2));
}

shader_type spatial;
render_mode unshaded, fog_disabled;

varying vec2 location;
uniform float radius;
uniform vec4 horizon;

void vertex() {
	location = VERTEX.xz;
}
float seed(vec2 p) {
	vec3 v = fract(p.xyx*vec3(.1031,.103,.0973));
	v += dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}
float shore(vec2 p, vec2 centre, float r) {
	return length((p-centre)*vec2(.78,1.))-r;
}
void fragment() {
	vec2 p=location;
	float t=TIME;
	float dist=length(p);
	float d = dist-radius-.135;
	d=min(d,shore(p,vec2(-21.,-40.),4.75));
	d=min(d,shore(p,vec2(24.,-36.),4.1));
	d=min(d,shore(p,vec2(43.,3.),4.9));
	d=min(d,shore(p,vec2(22.,37.),4.2));
	d=min(d,shore(p,vec2(-15.,42.),5.1));
	d=min(d,shore(p,vec2(-44.,8.),5.5));

	float u = sin(p.y*.98 + sin(p.x*.62-.34*t)+.56*t);
	float v = cos(p.x*1.63+p.y*.67+.96*t);
	float w = sin(p.y*3.41-p.x*2.23-.65*t);
	float edge = d+.127*u+.063*v+.044*w;
	float shelf = d+.55*u+.29*v;
	vec3 col = mix(vec3(.321,.846,.823),vec3(.225,.730,.838),smoothstep(4.1,4.58,shelf));
	col = mix(col,vec3(.203,.63,.837),smoothstep(10.6,11.5,shelf));
	col = mix(col,vec3(.204,.552,.784),smoothstep(15.,38.,d));
	col = mix(col,vec3(.631,.936,.889),.43*(1.-smoothstep(1.91,2.15,edge+.17*u)));
	col = mix(col,vec3(.90,.981,.972),.86*(1.-smoothstep(.52,.63,edge)));
	col = mix(col,vec3(.188,.704,.772),.93*(1.-smoothstep(.08,.38,d)));
	float foam=abs(edge-1.24-.19*sin(t*1.51+p.y*.66+p.x*.62));
	col=mix(col,vec3(.944,1.,.996),.96*(1.-smoothstep(.039,.116,foam))*smoothstep(-.74,.52,v+.6*u));
	float ring=abs(edge-2.8+.13*sin(p.x*.77+t));
	col=mix(col,vec3(.89,1.,.994),.75*(1.-smoothstep(.02,.08,ring))*smoothstep(.6,1.24,v+u));

	// Keep the reflections slow and low contrast behind a moving fighter.
	vec2 grid=(p+.17*vec2(u,v))*vec2(.265,.63);
	vec2 cell=floor(grid);
	float h=seed(cell);
	vec2 delta=fract(grid)-.5+(vec2(h,seed(cell+11.))-.5)*.41;
	float glint=.5+.5*sin(t*1.32+h*43.);
	float ripple=length(vec2(max(0.,abs(delta.x)-.146*glint),delta.y*.55));
	float spark=1.-smoothstep(.014,.042,ripple);
	col=mix(col,vec3(.88,.98,.98),.52*spark*glint*smoothstep(.58,.89,h)*smoothstep(.6,1.29,d));
	col=mix(col,horizon.rgb,smoothstep(49.,115.,dist));
	ALBEDO=OUTPUT_IS_SRGB ? col : pow(col,vec3(2.2));
}

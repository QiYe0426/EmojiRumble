shader_type spatial;
render_mode ambient_light_disabled, specular_disabled;

uniform float radius;
uniform vec3 player_foot = vec3(0.,100.,0.);
uniform vec2 spring_a;
uniform vec2 spring_b;
uniform vec2 spring_c;

varying vec3 p;

const vec3 CREAM = vec3(1.,.971,.851);
const vec3 MINT = vec3(.345,.783,.756);
const vec3 SEAFOAM = vec3(.273,.691,.687);
const vec3 COURT_EDGE = vec3(.132,.477,.534);
const vec3 ROAD_EDGE = vec3(.673,.462,.298);
const vec3 GRASS_EDGE = vec3(.253,.612,.471);
const vec3 SKY = vec3(.19,.696,.778);
const vec3 PEACH = vec3(1.,.796,.571);
const vec3 APRICOT = vec3(1.,.688,.33);
const vec3 MELON = vec3(.998,.475,.443);
const vec3 LILAC = vec3(.666,.544,.92);

void vertex() {
	p = VERTEX;
}

float ink(float edge, float aa) {
	return 1.-smoothstep(-aa,aa,edge);
}
float line(float d, float w, float aa) {
	return ink(abs(d)-w,aa);
}
float stroke(vec2 p0, vec2 a, vec2 b) {
	vec2 v = b-a;
	return length(p0-a-v*clamp(dot(p0-a,v)/dot(v,v),0.,1.));
}

// The same three soft points that identify the home fighter from behind.
float crown(vec2 xy) {
	vec2 v = vec2(abs(xy.x),-xy.y);
	vec2 foot = vec2(.746,-.48);
	vec2 peak = vec2(.924,.39);
	vec2 notch = vec2(.367,-.030);
	vec2 tip = vec2(.0,.675);
	float edge = min(min(stroke(v,foot,peak),stroke(v,peak,notch)),stroke(v,notch,tip));
	edge = min(edge, length(vec2(max(.0,v.x-foot.x),v.y-foot.y)));
	float cap = max(.675-1.921*v.x,.754*v.x-.307);
	bool inside = v.y>=foot.y && v.x<=foot.x+.205*(v.y+.48) && v.y<=cap;
	return (inside ? -edge : edge)-.108;
}
float blossom(vec2 v) {
	v.x = abs(v.x);
	float petals = min(length(v-vec2(0.,-.35)),length(v-vec2(.333,-.108)));
	return min(petals,length(v-vec2(.206,.283)))-.279;
}
vec3 crest(vec3 ground, vec2 xy, float size, vec3 dye, float aa) {
	float r = length(xy);
	vec3 col = mix(ground, dye, ink(r-size,aa)*.87);
	col = mix(col, CREAM, line(r-size+.15,.05,aa)*.86);
	col = mix(col, CREAM, ink(blossom(xy*1.3/size),aa*1.3/size)*.72);
	return mix(col, dye, ink(r-.155*size,aa));
}

void fragment() {
	// Where the bridge ramps rise through a pier, push only their depth
	// behind the player. Keep the ground colour so the sea never shows
	// through a hole under the fighter. The GL renderer uses reversed Z.
	DEPTH = FRAGCOORD.z;
	float rise = p.y-player_foot.y;
	if (rise>.08) {
		vec3 sight = player_foot + vec3(0.,.84,0.) - CAMERA_POSITION_WORLD;
		vec3 v = p - CAMERA_POSITION_WORLD;
		float t = dot(v,sight)/max(dot(sight,sight),.01);
		if (t>0. && t<.99) {
			float r = length(v-t*sight)/max(t,.08);
			float fade = (1.-smoothstep(1.12,1.48,r))*smoothstep(.08,.40,rise);
			vec4 view = VIEW_MATRIX*vec4(player_foot,1.);
			vec4 clip = PROJECTION_MATRIX*vec4(view.xy,view.z-.92,1.);
			float behind = .5+.5*clip.z/max(.01,clip.w);
			DEPTH = mix(FRAGCOORD.z,min(FRAGCOORD.z,behind),fade);
		}
	}

	vec2 xy = p.xz;
	float d = length(xy);
	float a = atan(xy.y,xy.x+.00001);
	float aa = max(.0035,length(fwidth(xy))*.47);
	float inland = radius-d;
	// Broad elevation bands. Keep the entire flat playing area clear of
	// repeating patterns that could shimmer beneath moving silhouettes.
	float grade = smoothstep(.20,.30,p.y);
	vec3 turf = mix(vec3(.419,.788,.584),vec3(.55,.818,.53),grade);
	turf = mix(turf,vec3(.691,.847,.525),smoothstep(2.56,2.66,p.y));
	turf = mix(turf,GRASS_EDGE,smoothstep(.05,.48,-p.y)*.67);
	turf = mix(turf,GRASS_EDGE,.55*ink(inland-1.48,aa));
	float axis = min(abs(xy.x),abs(xy.y));
	float side = abs(xy.y)-abs(xy.x);
	vec3 dye = mix(mix(SKY,MELON,step(0.,xy.x)),mix(LILAC,APRICOT,step(0.,xy.y)),step(0.,side));
	// Apricot running loop. The east bridge carries the upper lane.
	vec2 q = max(abs(xy+vec2(2.9,0.))-vec2(6.9,6.85),vec2(0.));
	float track = abs(length(q)-10.);
	track += 3.*(1.-smoothstep(4.8,6.1,abs(xy.y)))*step(.0,xy.x);
	float lane = abs(xy.x-.81*sin((d-6.4)*.38));
	float cut = abs(xy.y+2.2*smoothstep(6.7,9.2,-xy.x));
	float shortcut = stroke(xy,vec2(-6.6,.0),vec2(-11.,12.7));
	float path = min(min(lane,cut),shortcut+.24);
	float limit = mix(16.86,19.10,smoothstep(13.0,15.1,xy.x));
	float run = length(vec2(path,max(0.,d-limit)))-1.01;
	float worn = min(track-1.35, run);
	float bend = max(.0,.63-abs(track-1.35-run));
	worn -= bend*bend*.3968;
	vec3 road = mix(PEACH,vec3(1.,.86,.65),.18+grade*.43);
	turf = mix(turf,ROAD_EDGE,ink(worn-.053,aa));
	turf = mix(turf,road,ink(worn,aa));
	turf = mix(turf,CREAM,.72*line(worn+.063,.056,aa));
	// Two landing pads high on the slopes. These are printed landmarks.
	turf = crest(turf,xy-vec2(0.,-16.85),2.33,LILAC,aa);
	turf = crest(turf,xy-vec2(-11.,12.7),2.05,SKY,aa);
	// Three launch radii correspond to the 1.65 m gameplay trigger.
	float spring = min(min(distance(xy,spring_a),distance(xy,spring_b)),distance(xy,spring_c));
	turf = mix(turf,COURT_EDGE,ink(spring-1.34,aa));
	turf = mix(turf,CREAM,.95*line(spring-1.612,.044,aa));
	// Soft raised binding, coloured insets and a single continuous safety line.
	turf = mix(turf,COURT_EDGE,ink(inland-.94,aa));
	turf = mix(turf,CREAM,.92*line(inland-.76,.065,aa));
	turf = mix(turf,SEAFOAM,ink(inland-.61,aa));
	turf = mix(turf,CREAM,.83*line(inland-.322,.104,aa)*ink(.16-cos(64.*a),.095));
	turf = mix(turf,COURT_EDGE,ink(inland-.079,aa));
	// A quiet two-tone centre disk surrounded by a single dark teal rim.
	vec3 floor_color = mix(MINT,SEAFOAM,.24+.65*smoothstep(5.59-aa,5.59+aa,d));
	turf = mix(turf,COURT_EDGE,ink(d-6.59,aa));
	turf = mix(turf, floor_color, ink(d-6.51,aa));
	turf = mix(turf,CREAM,.84*line(d-6.37,.048,aa));
	float gap = abs(abs(xy.y)-abs(xy.x));
	float arc = length(vec2(d-6.07,max(.0,.56-gap)*.707));
	arc = max(arc, length(vec2(d-6.07,max(.0,1.45-axis))));
	turf = mix(turf,COURT_EDGE,.79*ink(arc-.216,aa));
	turf = mix(turf,dye,.97*ink(arc-.175,aa));
	turf = mix(turf,CREAM,.87*line(d-5.71,.042,aa));
	turf = mix(turf,CREAM,.83*ink(length(vec2(d-6.07,.707*gap))-.133,aa));
	float st = max(.0,axis-.68);
	turf = mix(turf, CREAM,.95*ink(length(vec2(d-6.07,st))-.099,aa));
	float center = crown(xy/1.43);
	turf = mix(turf, SEAFOAM,.52*ink(d-2.19,aa));
	turf = mix(turf, CREAM,.59*line(d-2.19,.050,aa));
	turf = mix(turf,CREAM,.59*ink(center,aa/1.43));
	turf = mix(turf,CREAM,.59*ink(length(vec2(abs(xy.x)-1.68,xy.y))-.102,aa));
	// The playable floor occupies most of the follow camera. Keep its
	// saturation below the fighters without changing route colours.
	turf = mix(turf,vec3(.57,.67,.68),.083);
	ALBEDO = OUTPUT_IS_SRGB ? turf : pow(turf,vec3(2.2));
}

void light() {
	float facing = dot(NORMAL,LIGHT);
	vec3 shade = mix(vec3(.772,.859,.936),vec3(.985,.987,.973),smoothstep(.16,.31,facing));
	vec3 shadow = mix(vec3(.40,.52,.752),vec3(1.),ATTENUATION);
	DIFFUSE_LIGHT += shade*shadow;
}

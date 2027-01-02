extends Node3D
## Sandstorm visibility and cosmetic wind. Only the shared sight calculation
## affects which objects can be seen, even when the camera crosses the edge.
const Game = preload("res://scripts/sim/match.gd")

# For both the 3D atmosphere and the radar. Integrate each density band
# analytically along the sight line so a glancing ray cannot skip the rim.
const SAND_GLSL := """
uniform vec4 fields[6];
uniform int count;
uniform float radius;
uniform float edge_width;
uniform float extinction;
uniform float dense_range;
uniform float sight;

float sand_opacity(float dust) {
	return 1. - exp(-extinction*dust) * (1.-smoothstep(dense_range,sight,dust));
}

float sand_depth(vec3 from_pos, vec3 to_pos) {
	vec3 sightline = to_pos - from_pos;
	float dist = length(sightline);
	float span = length(sightline.xz);
	vec2 dir = sightline.xz / max(.00001, span);
	vec4 bands = vec4(radius) - edge_width * vec4(.1,.3,.5,.7);
	float core = radius - edge_width * .9;
	float total = 0.;
	for (int i = 0; i < 6; i++) {
		if (i >= count) break;
		vec2 offset = fields[i].xy - from_pos.xz;
		if (span < .0001) {
			total += smoothstep(0., edge_width, radius-length(offset-sightline.xz*.5));
			continue;
		}
		float center = dot(offset, dir);
		float side = dot(offset, vec2(-dir.y,dir.x));
		if (abs(side) >= radius || center + radius <= 0. || center - radius >= span) continue;
		float sq = side * side;
		vec4 half_len = sqrt(max(bands * bands - sq, vec4(0.)));
		vec4 chord = clamp(center + half_len, 0., span) - clamp(center - half_len, 0., span);
		float inner = sqrt(max(0., core * core - sq));
		float central = clamp(center + inner, 0., span) - clamp(center - inner, 0., span);
		total += (dot(chord, vec4(.104,.248,.296,.248)) + .104 * central) / span;
	}
	return dist * min(1., total);
}
"""

# Reconstruct the opaque scene once. Optical depth starts at the player,
# including when the chase camera lies on the other side of the dust.
const HAZE := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, depth_test_disabled, fog_disabled;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D billows : repeat_enable, filter_linear_mipmap;
uniform float landing_sight;
uniform float island;
uniform vec3 origin;
uniform vec3 body;
uniform float body_scale;
uniform float elapsed;
uniform bool immune;
uniform bool airborne;
""" + SAND_GLSL + """

void vertex() {
	POSITION = vec4(VERTEX.xy, 1., 1.);
}

// Several scales of wind-driven dust, locked to world directions rather
// than screen UVs. No opaque-scene depth in the cloud colour: a concealed
// character or crate must not emboss its silhouette on the mist.
vec3 cloud_color(vec3 ray, vec3 eye, float time, out float eddies) {
	float yaw = atan(ray.x, ray.z + .000001) / TAU;
	vec2 uv = vec2(yaw * 2., ray.y * .97) + eye.xz * .012;
	uv.y += eye.y * .023 + .052*sin(yaw*TAU*3.+time*.47);
	float roll = texture(billows, uv * vec2(1.,.74) + vec2(-.064,.015)*time).r;
	float eddy = texture(billows, uv * vec2(2.,1.64) + vec2(.073,-.03)*time + .19*roll).r;
	vec2 flow = uv * vec2(3.,4.8) + vec2(-.29,-.055)*time;
	flow.y += .31*eddy+.13*roll;
	float wisp = texture(billows, flow).r;
	float grain = texture(billows, flow*vec2(4.,7.) - vec2(.72,.26)*time).r;
	vec2 grit_uv = uv*vec2(92.,154.) + vec2(-4.6,-1.3)*time;
	float grit = texture(billows,grit_uv + vec2(wisp,eddy)*.55).r;
	float floor_glow = texture(billows,ray.xz*.9+vec2(.055,.03)*time+eye.xz*.025).r;
	float mass = .56*roll + .28*eddy + .16*wisp;
	float vertical = smoothstep(.6,.98,abs(ray.y));
	mass = mix(mass, floor_glow, vertical);
	eddies = (mass-.5)*2.4 + (wisp-.5)*.44;
	float light = smoothstep(-.48,.27,ray.y);
	float density = smoothstep(.20,.85,mass+.18*light-.07);
	vec3 ash = mix(vec3(.08,.05,.144), vec3(.32,.20,.455), density);
	vec3 crest = vec3(.84,.575,.82);
	float ridge = smoothstep(.48,.86,wisp) * smoothstep(.36,.72,eddy);
	float texture_light = (grain-.5)*.12 + (grit-.5)*.24*(1.-vertical);
	return mix(ash, crest, .19*light*light+.18*ridge*(1.-vertical)) + texture_light;
}

// Integrate only the part of this ray that crosses the rolling dust bank.
// Its width and height vary in the world as the sand blows past. Distant
// views see a translucent fringe instead of a projection of the combat radius.
float drifting_sand(vec3 start, vec3 dir, float reach, vec2 center, float eddies) {
	vec2 rel = start.xz - center;
	float span = max(.001,length(dir.xz));
	vec2 forward = dir.xz/span;
	float along = -dot(rel,forward);
	float side = dot(rel,vec2(-forward.y,forward.x));
	float spread = radius+6.;
	float chord = sqrt(max(0.,spread*spread-side*side));
	float entry = max(0.,(along-chord)/span);
	float exit_at = min(reach,(along+chord)/span);
	if (exit_at <= entry) return 0.;
	float step_len = (exit_at-entry)/10.;
	float column = 0.;
	for (int j=0; j<10; j++) {
		vec3 q = start + dir*(entry+(float(j)+.5)*step_len);
		vec2 local = q.xz-center;
		vec2 flow = local*.021 + q.y*vec2(.014,.032) + vec2(.047,-.019)*elapsed;
		float gust = (textureLod(billows,flow,0.).r-.5)*2.+eddies*.52;
		float inset = radius-length(local);
		float density = smoothstep(-4.8,6.5,inset+gust*3.7);
		float height = 4.6+.31*inset+gust*4.6;
		float air = 1.-smoothstep(height-3.5,height+5.,q.y);
		column += density*air*max(.14,.91+gust*.75);
	}
	return column*step_len;
}

void fragment() {
	float depth = textureLod(depth_texture, SCREEN_UV, 0.).r;
	vec3 ndc = vec3(SCREEN_UV, depth)*2.-1.;
	#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
		ndc.z = depth;
	#endif
	vec4 world = INV_VIEW_MATRIX * (INV_PROJECTION_MATRIX * vec4(ndc,1.));
	vec3 p = world.xyz / max(world.w,.00001);
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 ray = normalize(p-eye);
	vec3 delta = p - body;
	float run = length(delta.xz);
	vec3 normal = cross(dFdx(p),dFdy(p));
	float ground_face = smoothstep(.5,.82,abs(normal.y)/max(.0000001,length(normal)));
	vec3 start = origin;
	start.y += clamp(p.y-origin.y, 0., 1.84);
	float dust = sand_depth(start, p);
	float eddies;
	vec3 color = cloud_color(ray,eye,elapsed,eddies);
	vec3 head = origin + vec3(0.,1.2,0.);
	float reach = max(.001,distance(p,head));
	vec3 view_dir = (p-head)/reach;
	float rim = 0.;
	float ground = 0.;
	float ambient = 0.;
	float column = 0.;
	float penetration = -100.;
	for (int i=0; i<6; i++) {
		if (i>=count) break;
		vec4 field = fields[i];
		ambient = max(ambient,field.w);
		float inside = radius - length(field.xy-origin.xz);
		penetration = max(penetration,inside);
		if (inside < sight)
			column += drifting_sand(head,view_dir,reach,field.xy,eddies)*field.w;
		if (p.y < -1.5 || p.y > 6.2 || length(p.xz)>island) continue;
		float d = length(p.xz-field.xy);
		float breeze = sin(d*5.7 + elapsed*4.4 + p.z*.9);
		float lip = 1.-smoothstep(.0,.43,abs(radius-d));
		float ripple = (1.-smoothstep(.76,1.,field.z))*(1.-smoothstep(.0,.5,abs(d-radius*field.z)));
		rim = max(rim,field.w*ground_face*(lip*(.14+.055*breeze)+ripple*.36));
		ground = max(ground,field.w*smoothstep(-1.7,2.3,radius-d)*(.062+.03*breeze));
	}
	// The visible model may be interpolated a frame ahead of the simulation.
	float torso = smoothstep(.015,.15,delta.y)*(1.-smoothstep(1.9,2.35,delta.y/body_scale));
	float protect = 1.-(1.-smoothstep(.90,1.25,run/body_scale))*torso;
	float exterior = 1.-smoothstep(-1.,sight,penetration);
	// Let the diffuse outer wisps take longer to saturate, while keeping
	// distant scenery from shining through the denser parts of the bank.
	float bank = 1.-exp(-extinction*column)*(1.-smoothstep(dense_range,2.*sight,column));
	float fog = mix(sand_opacity(dust)*ambient, bank, exterior);
	// Preserve the landing patch without punching a clear hole in the air.
	if (airborne && delta.y < -.04) {
		float landing = smoothstep(landing_sight,landing_sight+1.65,run);
		fog = mix(min(fog,.18+.035*run),fog,landing);
	}
	float breeze = smoothstep(-1.5,2.,penetration)*(.082+.052*eddies)*ambient;
	fog = mix(fog,1.,breeze)*mix(.16,1.,protect);
	if (immune) fog *= .13;
	float tint = ground*(1.-fog)*protect;
	float line = min(1.,rim)*(1.-fog)*protect;
	vec3 paint = color*fog + vec3(.21,.09,.34)*tint + vec3(.86,.64,1.)*line;
	float alpha = fog + tint + line;
	ALBEDO = paint / max(alpha,.00001);
	ALPHA = min(1.,alpha);
}
"""

# All seats share one mesh of streaks, chips, wisps and fine airborne dust.
# These wisps and grains are cosmetic and never decide who is visible.
const WIND := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
uniform sampler2D billows : repeat_enable, filter_linear_mipmap;
uniform vec3 player;
uniform float radius;
uniform float elapsed;
uniform float power;
uniform bool immune;
varying vec2 patch_uv;
varying float strength;
varying float kind;
varying float seed;

void vertex() {
	kind = VERTEX.z;
	seed = UV2.y;
	patch_uv = VERTEX.xy;
	float cycle = fract(UV2.x + elapsed*(.096+.092*seed));
	float radius_now = UV.y*radius + sin(elapsed*.91+UV.x*TAU)*.46;
	float angle = UV.x*TAU - elapsed*(.28+.20*seed+.31*(1.-UV.y));
	vec2 dir = vec2(cos(angle),sin(angle));
	float y = -1.4 + 11.*cycle + sin(3.*angle+seed*16.)*.52;
	vec3 center = MODEL_MATRIX[3].xyz + vec3(dir.x*radius_now,y,dir.y*radius_now);
	vec3 velocity = vec3(dir.y, .17+.12*sin(angle*4.+seed), -dir.x);
	float veil = 1.;
	if (kind > 3.5) {
		// More samples within arm's reach. Wrap a world-space lattice around
		// the chase camera and fade before recycling at its edges.
		vec3 focus = mix(player,CAMERA_POSITION_WORLD,.44);
		velocity = vec3(-1.,.13+seed*.26,.32-.64*seed);
		vec3 travel = velocity*elapsed*(1.2+2.3*seed);
		vec3 cell = fract(vec3(UV,UV2.x)+(travel-focus)/9.)-.5;
		center = focus + cell*9.;
		float inset = radius-length(center.xz-MODEL_MATRIX[3].xz);
		veil = (1.-smoothstep(.31,.5,length(cell)))*smoothstep(-2.8,1.4,inset);
		veil *= 1.-smoothstep(6.,10.,center.y);
	}
	vec2 slope = (VIEW_MATRIX*vec4(velocity,0.)).xy;
	vec2 axis = slope / max(length(slope), .01);
	vec2 size = vec2(.058+.15*seed,.007+.008*seed);
	float eye_dist = distance(CAMERA_POSITION_WORLD,center);
	if (kind > 2.5) {
		// Keep airborne grit visible at a distance without large flakes near the lens.
		float scale = clamp(.011+.012*seed,eye_dist*.0017,eye_dist*.003);
		size = vec2(1.35,.85)*scale;
		if (kind > 3.5) size *= 1.28;
	} else if (kind > 1.5) {
		size = vec2(1.6+2.8*seed,.26+.78*seed);
	} else if (kind > .5) {
		size = vec2(.019+.034*seed,.013+.016*seed);
		axis = vec2(cos(elapsed*4.+seed*17.),sin(elapsed*4.+seed*17.));
	}
	vec2 plane = patch_uv * size;
	vec3 drift = (INV_VIEW_MATRIX*vec4(axis*plane.x + vec2(-axis.y,axis.x)*plane.y,0.,0.)).xyz;
	VERTEX = center - MODEL_MATRIX[3].xyz + drift;
	vec3 to_eye = CAMERA_POSITION_WORLD-player;
	vec3 to_grain = center-player;
	float t = clamp(dot(to_grain,to_eye)/max(.001,dot(to_eye,to_eye)),0.,1.);
	float boom = length(to_grain-to_eye*t);
	float foreground = smoothstep(1.1,1.85,boom);
	float cutoff = 22.;
	if (kind > 2.5) {
		foreground = smoothstep(.14,.84,eye_dist)*mix(.52,1.,foreground);
		cutoff = 46.;
	} else if (kind > 1.5) {
		foreground = smoothstep(2.3,4.1,boom);
		cutoff = 38.;
	}
	strength = foreground * smoothstep(.0,.18,cycle) * (1.-smoothstep(.66,1.,cycle));
	strength *= veil * power * (1.-smoothstep(cutoff*.57,cutoff,length(to_grain)));
	if (immune) strength *= .56;
}
void fragment() {
	vec2 uv = patch_uv;
	float edge = 1.-dot(uv,uv);
	float light = smoothstep(.23,.86,fract(seed*21.9));
	vec3 color = mix(vec3(.075,.029,.135),vec3(.91,.74,1.),light);
	float fade = .58*smoothstep(.0,.65,edge);
	if (kind > 2.5) {
		fade = (.54+.34*seed)*smoothstep(.0,.78,edge);
	} else if (kind > 1.5) {
		vec2 coord = uv*vec2(.28,.145) + vec2(seed*37.+elapsed*.18,seed*19.);
		float curl = texture(billows,coord).r;
		fade = .26*smoothstep(.24,.78,curl)*smoothstep(0.,.94,edge);
		color = mix(vec3(.14,.048,.24),vec3(.72,.52,.85),light);
	} else if (kind > .5) {
		fade = .74*(1.-smoothstep(.64,1.,abs(uv.x)+abs(uv.y)));
	}
	ALBEDO = color;
	ALPHA = fade * strength;
}
"""

var _wind: Array[MeshInstance3D] = []
var _screen := MeshInstance3D.new()
var _haze := ShaderMaterial.new()
var _fields := PackedVector4Array()
var _elapsed := 0.0


func _ready() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 971
	noise.frequency = .018
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_octaves = 5
	var clouds := NoiseTexture2D.new()
	clouds.width = 256
	clouds.height = 256
	clouds.seamless = true
	clouds.noise = noise

	var shader := Shader.new()
	shader.code = WIND
	var mesh := _wind_mesh()
	_fields.resize(Game.COUNT)
	for i in Game.COUNT:
		var paint := ShaderMaterial.new()
		paint.shader = shader
		paint.render_priority = 127
		paint.set_shader_parameter("billows", clouds)
		paint.set_shader_parameter("radius", Game.VORTEX_RADIUS)
		var grains := MeshInstance3D.new()
		grains.mesh = mesh
		grains.material_override = paint
		grains.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(grains)
		_wind.append(grains)

	_haze.shader = Shader.new()
	_haze.shader.code = HAZE
	_haze.render_priority = 126
	_haze.set_shader_parameter("billows", clouds)
	_haze.set_shader_parameter("radius", Game.VORTEX_RADIUS)
	_haze.set_shader_parameter("edge_width", Game.VORTEX_EDGE)
	_haze.set_shader_parameter("island", Game.Terrain.RADIUS)
	_haze.set_shader_parameter("dense_range", Game.VORTEX_DENSE)
	_haze.set_shader_parameter("extinction", Game.VORTEX_EXTINCTION)
	_haze.set_shader_parameter("sight", Game.VORTEX_SIGHT)
	_haze.set_shader_parameter("landing_sight", Game.VORTEX_LANDING_SIGHT)
	var quad := QuadMesh.new()
	quad.size = Vector2(2.,2.)
	_screen.mesh = quad
	_screen.material_override = _haze
	_screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_screen.extra_cull_margin = 100.
	add_child(_screen)
	reset()


func _wind_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1296
	# Group by shader kind so each batch of neighbouring quads runs the same branch.
	const WISPS := 240
	const CHIPS := WISPS + 620
	const STREAKS := CHIPS + 1060
	const GRAINS := STREAKS + 4480
	const FOREGROUND := GRAINS + 1024
	for i in FOREGROUND:
		var kind := 0.
		if i < WISPS:
			kind = 2.
		elif i < CHIPS:
			kind = 1.
		elif i >= GRAINS:
			kind = 4.
		elif i >= STREAKS:
			kind = 3.
		var orbit := Vector2(rng.randf(), rng.randf())
		if kind != 4.:
			orbit.y = sqrt(orbit.y)
			if kind >= 2.:
				orbit.y *= 1. + .21 * pow(rng.randf(), 2.)
		surface.set_uv(orbit)
		surface.set_uv2(Vector2(rng.randf(), rng.randf()))
		for corner in [Vector2(-1,-1), Vector2(1,-1), Vector2(1,1), Vector2(-1,1)]:
			surface.add_vertex(Vector3(corner.x, corner.y, kind))
		for k in [0,1,2,2,3,0]:
			surface.add_index(i*4+k)
	var mesh := surface.commit()
	var extent := Game.VORTEX_RADIUS + 9.
	mesh.custom_aabb = AABB(Vector3(-extent,-4.,-extent), Vector3(2.*extent,18.,2.*extent))
	return mesh


func reset() -> void:
	_elapsed = 0.
	hide()


func sample(game: Game, me: int, camera: Camera3D, dt: float, body := Vector3.INF) -> void:
	if me < 0 or me >= game.players.size():
		reset()
		return
	var local := game.players[me]
	var immune := local.skin == Game.HeroRegistry.Id.DEVIL
	var count := 0
	if not body.is_finite():
		body = local.p
	_elapsed += maxf(0.,dt)
	for owner in game.players:
		var wind := _wind[owner.id]
		wind.visible = owner.active and owner.vortex_left > 0.
		if not wind.visible:
			continue
		var age := Game.VORTEX_DURATION - owner.vortex_left
		var power := (.12 + .88*smoothstep(0.,.28,age))*smoothstep(0.,.45,owner.vortex_left)
		var center := owner.vortex_center
		_fields[count] = Vector4(center.x, center.z, minf(1., age*2.), power)
		count += 1
		wind.position = center
		var paint := wind.material_override as ShaderMaterial
		paint.set_shader_parameter("elapsed", _elapsed + float(owner.id)*.79)
		paint.set_shader_parameter("player", body + Vector3.UP)
		paint.set_shader_parameter("power", power)
		paint.set_shader_parameter("immune", immune)
	if count == 0:
		reset()
		return
	show()
	_screen.global_position = camera.global_position - camera.global_basis.z
	_haze.set_shader_parameter("fields", _fields)
	_haze.set_shader_parameter("count", count)
	_haze.set_shader_parameter("origin", local.p)
	_haze.set_shader_parameter("body", body)
	_haze.set_shader_parameter("body_scale", local.stats.body_scale)
	_haze.set_shader_parameter("elapsed", _elapsed)
	_haze.set_shader_parameter("airborne", not local.grounded)
	_haze.set_shader_parameter("immune", immune)

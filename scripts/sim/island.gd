extends Node3D
## Sunbreak Cay. The visible lawn and ground simulation use the same elevation.
## Everything is generated once. The ocean animation runs entirely in the shader.

const RADIUS := 23.76
const SEA_LEVEL := -7.0
const PADS := [Vector2(-16.35, -9.7), Vector2(19.1, 0), Vector2(3., 15.)]
const SIDES := 320
const RINGS := 80
const Forts = preload("res://scripts/sim/forts.gd")

var _random := RandomNumberGenerator.new()
var _batches: Dictionary = {}
var _lawn_paint := ShaderMaterial.new()
var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()


# Ease in and out over the first and last fifth of each bank. A steady
# middle grade limits peak slope without moving the flat landings.
static func _ramp(start: float, end: float, v: float) -> float:
	var t := clampf((v-start)/(end-start), 0., 1.)
	if t < .2:
		return 3.125*t*t
	if t > .8:
		return 1. - 3.125*(1.-t)*(1.-t)
	return 1.25*t - .125


static func height_at(x: float, z: float) -> float:
	if x*x + z*z <= 6.6*6.6:
		return 0.
	var y := 0.
	# Both ends of the bridge have a flat, full-width landing. The last
	# 4 cm fit the walk-up tolerance and keep the grass below the planks.
	if x > 7.6 and absf(z) < 15.:
		var along := absf(z)
		var bend := smoothstep(7., 13., along) * (-.64 if z < 0. else .74)
		# Extend the level shoulder past the bridge by one body radius.
		# Keep the tunnel low all the way to the piers, then rise inside
		# the piers so the approach meets both ends without a narrow gap.
		var deck: AABB = Forts.BLOCKS[Forts.BRIDGE]
		var bank := 1. - _ramp(deck.size.x*.5+.58, 5.64, absf(x-deck.get_center().x-bend))
		var high := (deck.end.y-.04)*_ramp(2.24, deck.end.z-.57, along)
		high *= 1. - smoothstep(9.65 if z < 0. else 8.5, 15., along)
		var cut := .62*(1. - smoothstep(1.55, 3.38, along))
		y = bank * (high - cut)
	# A long summit overlooking the north lane, with an approach on each
	# side. The southwest lookout is lower and blends into the south dune.
	if z < -9.7:
		var ridge := Vector2(maxf(absf(x) - 1., 0.), z + 16.85)
		y = maxf(y, 3.65*(1. - _ramp(2.5, 7.15, ridge.length())))
	elif z > 6.85:
		var hill := Vector2((x + 11.)*1.04, (z - 12.7)*.97)
		y = maxf(y, 2.2*(1. - _ramp(2.28, 5.55, hill.length())))
		if z > 15.:
			var dune := Vector2(.54*(x + 1.5), z - 19.7)
			y += 1.66*(1. - smoothstep(1.56, 4.7, dune.length()))
	# This low flank gives enough lift for a running jump onto the back of
	# the fortress. The entire fort and all crate footprints stay at zero.
	if x < -17.2:
		y += 1.95*_ramp(17.46,20.88,-x) * (1. - smoothstep(1.8,7.35,absf(z+1.8)))
	if z < -7. and x > -14.:
		var gully := Vector2(.66*(x+10.3), z+14.6)
		y -= .56*(1. - smoothstep(.89, 2.45, gully.length()))
	# The three springboard aprons do not overlap any solid footprint.
	var p := Vector2(x, z)
	var pad: Vector2 = PADS[0] if x < 0. else (PADS[1] if x > 9. else PADS[2])
	var r2 := p.distance_squared_to(pad)
	if r2 < 2.8*2.8:
		return lerpf(.1, y, smoothstep(1.38, 2.8, sqrt(r2)))
	return y


func _ready() -> void:
	_random.seed = 2569
	_sunlight()
	_ocean()
	_lawn()
	_cliffs()
	_meadow()
	_bunting()
	_springboards()
	_outlying_islands()
	_bay()
	_flush_scenery()


func _sunlight() -> void:
	var world := WorldEnvironment.new()
	var sky := Environment.new()
	sky.background_mode = Environment.BG_SKY
	var gradient := ProceduralSkyMaterial.new()
	gradient.sky_top_color = Color("2285e0")
	gradient.sky_horizon_color = Color("bceefc")
	gradient.sky_curve = .33
	gradient.ground_horizon_color = gradient.sky_horizon_color
	gradient.ground_bottom_color = gradient.sky_horizon_color
	gradient.sun_angle_max = .01
	sky.sky = Sky.new()
	sky.sky.sky_material = gradient
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color("a3bce9")
	sky.ambient_light_energy = .46
	sky.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	world.environment = sky
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("fff1d7")
	sun.light_energy = .55
	sun.shadow_enabled = true
	sun.shadow_opacity = 0.74
	sun.shadow_blur = 1.5
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 43.0
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 1.4
	add_child(sun)
	sun.position = Vector3(-8.5, 11.0, 6.0)
	sun.look_at(Vector3.ZERO)


func _ocean() -> void:
	var sea := MeshInstance3D.new()
	sea.name = "Lagoon"
	var plane := PlaneMesh.new()
	plane.size = Vector2(480, 480)
	sea.mesh = plane
	sea.position.y = SEA_LEVEL
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """
shader_type spatial;
render_mode unshaded, fog_disabled;
varying vec2 location;
uniform float radius;

void vertex() {
	location = VERTEX.xz;
}

float random(vec2 p) {
	vec3 a = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	a += dot(a, a.yzx + 33.33);
	return fract((a.x + a.y) * a.z);
}

void fragment() {
	vec2 p = location;
	float t = TIME * 1.8;
	float far = smoothstep(55.,135.,length(p));
	float d = length(p) - radius - .14;
	d = min(d, length((p - vec2(-21.,-40.))*vec2(.78,1.0)) - 4.75);
	d = min(d, length((p - vec2(24.,-36.))*vec2(.78,1.0)) - 4.1);
	d = min(d, length((p - vec2(43.,3.))*vec2(.78,1.0)) - 4.9);
	d = min(d, length((p - vec2(22.,37.))*vec2(.78,1.0)) - 4.2);
	d = min(d, length((p - vec2(-15.,42.))*vec2(.78,1.0)) - 5.1);
	d = min(d, length((p - vec2(-44.,8.))*vec2(.78,1.0)) - 5.5);
	float ripples = sin(p.x*2.4 - p.y*1.7 + .7*t) + sin(p.x*1.57 + 2.6*p.y - t);
	float shore = d + ripples*.085 + .07*sin(6.0*p.y+5.5*p.x - t);
	vec3 base = mix(vec3(.08,.65,.91), vec3(.22,.87,.90), 1. - smoothstep(1.,9.,shore));
	base += .025*sin(p.x*.55+p.y*.4+0.9*sin(.9*p.y+.2*t));
	base = mix(base, vec3(.37,.93,.88), .66*(1. - smoothstep(1.44,1.54,shore)));
	float wave = abs(shore - .93 - .14*sin(1.4*t+p.x*.79));
	float surf = 1. - smoothstep(.37,.48,shore);
	surf += (1. - smoothstep(.035,.090,wave)) * smoothstep(-.6, .9, ripples);
	base = mix(base, vec3(.88,1.,.99), clamp(surf,0.,1.));
	base = mix(base, vec3(.10,.66,.77), .60 * (1. - smoothstep(-.1,.2,d)));

	vec2 grid = (p + .11*vec2(sin(t*.7+p.y),sin(t*.48+p.x*.5))) * vec2(.47,1.13);
	vec2 cell = floor(grid);
	float seed = random(cell);
	vec2 uv = fract(grid)-.5+(vec2(seed, random(cell+11.))-.5)*.37;
	float glint = .5+.5*sin(2.*t+seed*23.);
	float sparkle = 1. - smoothstep(.17, .22, length(uv*vec2(1.,5.6)) + .14*(1.-glint));
	float ray = abs(uv.y)*.45 + pow(abs(uv.x),.68);
	sparkle += (1.-smoothstep(.102,.13,ray))*smoothstep(.85,1.,glint);
	base = mix(base,vec3(.99,1.,1.),sparkle*glint*smoothstep(.36,.85,seed));
	base = mix(base, vec3(.737255,.933333,.988235), far);
	ALBEDO = OUTPUT_IS_SRGB ? base : pow(base, vec3(2.2));
}
"""
	mat.set_shader_parameter("radius", RADIUS)
	sea.material_override = mat
	add_child(sea)


func _lawn() -> void:
	var points := PackedVector3Array()
	var norms := PackedVector3Array()
	var indices := PackedInt32Array()
	points.append(Vector3(0.0, height_at(0, 0), 0.0))
	norms.append(Vector3.UP)
	for r in range(RINGS):
		# The level court needs far fewer radial rows than the outer ramps.
		var radius := 6.6 + (RADIUS - 6.6) * r / (RINGS - 1)
		for i in range(SIDES):
			var theta := i * TAU / SIDES
			var x := radius * cos(theta)
			var z := radius * sin(theta)
			points.append(Vector3(x, height_at(x, z), z))
			norms.append(Vector3(height_at(x - 0.05, z) - height_at(x + 0.05, z),
				0.1, height_at(x, z - 0.05) - height_at(x, z + 0.05)).normalized())
			var a := 1 + r * SIDES + i
			var b := 1 + r * SIDES + ((i + 1) % SIDES)
			indices.append(0 if r == 0 else a - SIDES)
			indices.append(a)
			indices.append(b)
			if r > 0:
				indices.append(a - SIDES)
				indices.append(b)
				indices.append(b - SIDES)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var garden := MeshInstance3D.new()
	garden.name = "PlayingField"
	garden.mesh = mesh
	# Shallow slopes receive the sun and gameplay shadows directly. The
	# ocean is unlit, so neither terrain nor coastal trim needs a shadow pass.
	garden.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := _lawn_paint
	mat.shader = Shader.new()
	mat.shader.code = """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
varying vec3 p;
uniform float radius;
uniform vec3 player_foot = vec3(0.,100.,0.);
void vertex() {
	p = VERTEX;
}
float band(float v, float width) {
	float aa = max(fwidth(v)*.48,.001);
	return 1.-smoothstep(width-aa,width+aa,abs(v));
}
vec3 podium(vec3 grass, vec2 pt, vec3 dye, float size) {
	float r = length(pt) / size;
	if (r > 1.16) { return grass; }
	float a = atan(pt.y,pt.x+.000001);
	float gate = smoothstep(.14,.19,cos(16.*a));
	float outer = band(r-1.04,.056)*gate;
	float edge = band(r-.91,.025);
	float mask = 1.-smoothstep(.90,.94,r);
	vec3 col = mix(grass,dye,.90*mask);
	col = mix(col,dye,.9*outer);
	float badge = band(r - (.44 + .112*cos(5.*a)), .07);
	return mix(col, vec3(1.,.985,.78), .94*edge + .56*badge);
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
	float d = length(p.xz);
	float a = atan(p.z,p.x+.000001);
	float mottled = sin(1.8*p.x + sin(2.5*p.z)) + sin(2.3*p.z-p.x*.76);
	float contour = p.y + .022*mottled;
	vec3 turf = mix(vec3(.32,.70,.27), vec3(.565,.77,.205), smoothstep(.05,3.7,contour));
	turf = mix(turf, vec3(.14,.65,.39), .8*smoothstep(.05,.6,-contour));
	turf += vec3(.024,.012,-.015) * (smoothstep(.74,.79,contour) + smoothstep(1.75,1.81,contour));
	turf += vec3(.028,.021,.007)*smoothstep(-.1,.1,sin((p.x+.55*p.z+.07*mottled)*1.6));
	// Four team colours point back to the corresponding landmark.
	float vertical = smoothstep(-.85,.85,abs(p.z)-abs(p.x));
	vec3 flag = mix(mix(vec3(.035,.69,.67),vec3(.96,.35,.205),step(0.,p.x)),
		            mix(vec3(.575,.385,.92),vec3(.997,.683,.14),step(0.,p.z)),vertical);
	turf = mix(turf,flag,.145*smoothstep(6.3,13.,d));
	// A rounded rectangular circuit is offset west to sweep behind the
	// fort and back across the east span. Below it, the cut runs east-west.
	vec2 q = max(abs(p.xz+vec2(2.9,0.))-vec2(6.9,6.85),vec2(0.));
	float track = abs(length(q)-10.);
	track += 3.*(1.-smoothstep(4.8,6.1,abs(p.z)))*step(0.,p.x);
	float lane = abs(p.x-.81*sin((d-6.4)*.38));
	float crossway = abs(p.z+2.2*smoothstep(6.7,9.2,-p.x));
	// A short cut past the west steps joins the lookout to the lower lane.
	vec2 branch = p.xz-vec2(-6.6,.0);
	float shortcut = length(branch-vec2(-4.4,12.7)*clamp(dot(branch,vec2(-4.4,12.7))/180.65,0.,1.));
	float path = min(min(lane,crossway),shortcut+.29);
	float court_gate = smoothstep(6.1,6.48,d)*(1.-smoothstep(16.5,19.55,d));
	float worn = min(track-.32,path+.036*mottled+2.*(1.-court_gate));
	vec3 sand = mix(vec3(.74,.528,.265),vec3(.924,.759,.441),smoothstep(-.65,1.2,p.y));
	sand += .026 * smoothstep(-.4,.3,mottled);
	turf = mix(turf,sand,1.-smoothstep(.89,1.03,worn));
	turf = mix(turf,vec3(.99,.854,.55),.86*band(worn-.849,.054));
	float shoulder = band(track-1.53,.125)*smoothstep(.89,1.16,worn);
	turf = mix(turf,mix(flag,vec3(1.,.975,.74),smoothstep(.12,.17,cos(84.*a))),shoulder);
	turf = podium(turf,p.xz-vec2(0.,-16.85),vec3(.595,.401,.928),2.38);
	turf = podium(turf,p.xz-vec2(-11.,12.7),vec3(.055,.716,.674),2.06);
	float inland = radius-d;
	turf = mix(turf, vec3(.18,.64,.26), .66*(1.-smoothstep(.65,2.45,inland+.10*mottled)));
	turf = mix(turf,vec3(.28,.63,.19), 1.-smoothstep(.85,.9,inland));
	turf = mix(turf,vec3(.81,.92,.29), 1.-smoothstep(.05,.44,inland));
	// A segmented, colour-coded court keeps the brawl clear of clutter.
	float circle = band(d-1.67,.059);
	float ticks = band(d-2.02,.135) * smoothstep(.68,.86,cos(a*12.));
	float center = band(abs(p.x)+abs(p.z),.88);
	center *= 1. - smoothstep(.46,.53,abs(p.x*p.z)*4.);
	float rim = band(inland-.86,.068) + band(inland-.54,.061) * smoothstep(-.51,-.39,cos(96.*a));
	float gates = smoothstep(1.28,1.38,min(abs(p.x),abs(p.z)));
	float court = band(d-6.08,.063) + band(d-5.82,.084)*smoothstep(.14,.32,cos(48.*a));
	turf = mix(turf,flag,.89*band(d-6.36,.16)*gates);
	turf = mix(turf, vec3(1.,.994,.68), clamp(.54*(circle+ticks+center)+.91*rim+.62*court,0.,1.));
	ALBEDO = OUTPUT_IS_SRGB ? turf : pow(turf, vec3(2.2));
	EMISSION = ALBEDO * .09;
	ALBEDO *= .91;
	ROUGHNESS = 1.;
}
"""
	mat.set_shader_parameter("radius", RADIUS)
	garden.material_override = mat
	add_child(garden)


func reveal_player(foot:=Vector3(0,100,0)) -> void:
	_lawn_paint.set_shader_parameter("player_foot",foot)

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	_triangle(a, b, c, tint)
	_triangle(a, c, d, tint)


func _triangle(a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
	var n := (c - a).cross(b - a).normalized()
	_vertices.append(a)
	_vertices.append(b)
	_vertices.append(c)
	for i in 3:
		_normals.append(n)
		_colors.append(tint)


func _rim(angle: float) -> PackedVector3Array:
	var dir := Vector3(cos(angle), 0, sin(angle))
	var edge := dir * RADIUS
	var altitude := height_at(edge.x, edge.z)
	var ripple := 0.1 * cos(angle * 32.0) + 0.07 * sin(angle * 19.0)
	var overhang := 0.075 * cos(angle * 17.0) + 0.055 * sin(angle * 13.0)
	return PackedVector3Array([
		edge + Vector3.UP * altitude,
		dir * (RADIUS + .12) + Vector3.UP * (altitude - 0.103),
		dir * (RADIUS + .13) + Vector3.UP * (altitude - 0.355 + ripple),
		edge + Vector3.UP * (altitude - 0.49 + ripple),
		dir * (RADIUS - .06 + overhang) + Vector3.UP * (altitude - 0.595 + ripple),
		dir * (RADIUS - .07 + overhang) + Vector3.UP * (-1.09 + altitude * .54 + overhang),
		dir * (RADIUS - .18 + overhang) + Vector3.UP * (-1.22 + altitude * .44 + overhang),
		dir * (RADIUS - .02 + overhang) + Vector3.UP * (-1.325 + altitude * .31 + overhang),
		dir * (RADIUS + .04 + overhang) + Vector3.UP * (-1.82 + ripple * .4),
		dir * (RADIUS - .10 + overhang) + Vector3.UP * (-2.48 + .19*cos(angle*11.)),
		dir * (RADIUS - .38 + overhang) + Vector3.UP * (-2.66 + .19*cos(angle*11.)),
		dir * (RADIUS - .40 + ripple) + Vector3.UP * (-3.80 + .23*sin(angle*8.)),
		dir * (RADIUS - .12 + ripple) + Vector3.UP * (-4.04 + .23*sin(angle*8.)),
		dir * (RADIUS - .30 + ripple) + Vector3.UP * (-5.50 + ripple*1.4),
		dir * (RADIUS - .02 + ripple) + Vector3.UP * (SEA_LEVEL + .69 + ripple),
		dir * (RADIUS + .24 + overhang) + Vector3.UP * (SEA_LEVEL - .2),
	])


func _cliffs() -> void:
	var palette := ["d9f158", "72bb32", "459336", "bd6b36", "ffca70", "ec9851", "ffdc83", "e89c54",
		"ffd384", "ae5a41", "cd774a", "f6b96a", "d7894e", "de9e6a", "ffd996"]
	var before := _rim(0.0)
	for i in range(1, SIDES+1):
		var after := _rim(TAU * i / SIDES)
		var shade := _random.randf_range(0, .065)
		for j in palette.size():
			var tint := Color(palette[j]).darkened(shade if j >= 4 else .0)
			_quad(before[j], before[j+1], after[j+1], after[j], tint)
		before = after


func _basis(up: Vector3) -> Basis:
	var x := up.cross(Vector3.FORWARD if absf(up.z) < .94 else Vector3.RIGHT).normalized()
	return Basis(x, up, x.cross(up))


func _prop(kind: String, pos: Vector3, size: Vector3, tint: String, rotation: Basis = Basis.IDENTITY) -> void:
	if not _batches.has(kind):
		_batches[kind] = []
	var batch: Array = _batches[kind]
	batch.append(Transform3D(rotation * Basis.from_scale(size), pos))
	batch.append(Color(tint))


func _sphere(pos: Vector3, radius: float, tint: String) -> void:
	_prop("petal" if radius < .20 else "sphere", pos, Vector3.ONE * radius, tint)


func _rod(start: Vector3, end: Vector3, radius: float, tint: String) -> void:
	var delta := end - start
	_prop("twig" if radius < .16 else "rod", (start + end)*.5, Vector3(radius, delta.length(), radius), tint, _basis(delta.normalized()))


func _flower(pos: Vector3, scale_factor: float, tint: String) -> void:
	for i in 5:
		var turn := Basis(Vector3.UP, i * TAU / 5)
		_prop("petal", pos + turn.z*.097*scale_factor, Vector3(.067,.045,.105)*scale_factor, tint, turn)
	_sphere(pos+Vector3.UP*.042*scale_factor, .073*scale_factor, "ffc33b")


func _clear_for_grass(x: float, z: float, radius: float) -> bool:
	var q := Vector2(maxf(0., absf(x+2.9)-6.9), maxf(0., absf(z)-6.85))
	if absf(q.length()-10.) < 1.82 or radius < 6.8:
		return false
	if absf(x-.81*sin((radius-6.4)*.38)) < 1.24 or absf(z+2.2*smoothstep(6.7,9.2,-x)) < 1.24:
		return false
	var pos := Vector2(x,z)
	if pos.distance_squared_to(Geometry2D.get_closest_point_to_segment(pos,Vector2(-6.6,0.),Vector2(-11.,12.7))) < 1.24:
		return false
	if pos.distance_squared_to(Vector2(-11.,12.7)) < 6.25:
		return false
	for pad: Vector2 in PADS:
		if pos.distance_squared_to(pad) < 2.25:
			return false
	for box: AABB in Forts.BLOCKS:
		if x > box.position.x-.35 and x < box.end.x+.35 and z > box.position.z-.27 and z < box.end.z+.27:
			return false
	return true


func _meadow() -> void:
	for i in 754:
		var a := _random.randf_range(.0, TAU)
		var radius := _random.randf_range(RADIUS-3.8,RADIUS-1.20) if i < 175 else sqrt(_random.randf_range(46., 497.))
		var x := cos(a) * radius
		var z := sin(a) * radius
		if not _clear_for_grass(x,z,radius):
			continue
		var pos := Vector3(x, height_at(x,z)-.012, z)
		if pos.y > 2.68:
			continue
		if absf(height_at(x+.16,z)-pos.y) + absf(height_at(x,z+.16)-pos.y) > .102:
			continue
		var tint := ["51b93f","9edc31","b3e73b","6fbc27"][i%4] as String
		var h := _random.randf_range(.084,.186) * (1.5 if i < 162 else 1.0)
		for j in range(-1, 2):
			var origin := pos + Vector3.RIGHT * j * h * .28
			var tip := origin + Vector3(.46*j, 1.0-absf(j)*.25, -.19) * h
			_triangle(origin+Vector3.LEFT*h*.17, tip, origin+Vector3.RIGHT*h*.17, Color(tint))
		if i < 54 or i % 16 == 0:
			pos.y += .063
			_flower(pos, _random.randf_range(.72, 1.25), ["fffbe9","ffffdd","ffa18c","ffdb55"][i%4])
		elif i % 9 == 0:
			_prop("rock",pos,Vector3(.18,.112,.142),["dbba8b","eece99","f0dfa9"][i%5%3])
			_prop("rock",Vector3(x+.26,height_at(x+.26,z+.088),z+.088),Vector3(.085,.094,.117),"faf0cf")
	# Low cushions of leaves hug the very outside lip.
	for i in 48:
		var a := i * TAU / 48.0 + .026
		var r := RADIUS - .04
		var pos := Vector3(cos(a)*r, 0, sin(a)*r)
		pos.y = height_at(pos.x, pos.z) - .12
		for k in range(-1,2):
			var axis := Basis(Vector3.UP, -a) * Basis(Vector3.RIGHT, k * .72)
			_prop("petal",pos + axis.y*.19, Vector3(.21,.42,.19),["62b839","a0d92a","4db747"][k+1],axis)


func _bunting() -> void:
	var colors := ["ff5b56","ffcd30","28d2d9","fd749f","8371fa"]
	var posts: Array[Vector3] = []
	# Place the strings beyond the full orbit of the follow camera.
	for i in 25:
		var a := TAU * i / 24.0 + .14
		var pos := Vector3(cos(a), 0, sin(a)) * (RADIUS + 9.6)
		pos.y = SEA_LEVEL
		var top := pos + Vector3.UP * (2.63 - SEA_LEVEL + .58 * sin(a * 4.0 + 1.56))
		if i == 24:
			posts.append(posts[0])
			break
		_prop("sphere",pos,Vector3(.57,.48,.57),"ed6345")
		_rod(pos + Vector3.UP*.29,pos + Vector3.UP*.4,.44,"fff5d6")
		_rod(pos,top,.075,"fcf3d7")
		_rod(top - Vector3.UP*.34,top,.086,"ef9145")
		_sphere(top, .164, "ffcc40")
		posts.append(top-Vector3.UP*.16)
	for k in range(posts.size() - 1):
		if k % 4 == 2:
			continue
		var start := posts[k]
		var end := posts[k+1]
		var previous := start
		for i in range(1, 10):
			var t := float(i) / 9.0
			var knot := start.lerp(end,t) - Vector3.UP*.54*sin(t*PI)
			_rod(previous,knot,.019,"fff4d3")
			var left := previous.lerp(knot,.13)
			var right := previous.lerp(knot,.87)
			var point := previous.lerp(knot,.5) + Vector3(.052,-.76,.082)
			_triangle(left, right, point, Color(colors[(k*9+i)%5]))
			previous = knot


func _springboards() -> void:
	var rise := ShaderMaterial.new()
	rise.shader = Shader.new()
	rise.shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
void vertex() {
	MODELVIEW_MATRIX = mat4(vec4(1.,0.,0.,0.),vec4(0.,1.,0.,0.),vec4(0.,0.,1.,0.), MODELVIEW_MATRIX[3]);
	VERTEX.y += .095*sin(TIME*5.);
}
void fragment() {
	vec2 p = UV - .5;
	float y = p.y - abs(p.x)*.60 + .10;
	float stroke = min(abs(y+.16),abs(y-.13));
	ALPHA = .94*(1.-smoothstep(.10,.12,stroke))*(1.-smoothstep(.39,.41,abs(p.x)));
	ALBEDO = mix(vec3(.00,.66,.77),vec3(1.,1.,.86),1.-smoothstep(.054,.064,stroke));
}
"""
	var face := QuadMesh.new()
	face.size = Vector2(1.14,1.19)
	for pad: Vector2 in PADS:
		var pos := Vector3(pad.x,height_at(pad.x,pad.y),pad.y)
		_rod(pos-Vector3.UP*.07,pos+Vector3.UP*.076,1.115,"1765a2")
		_rod(pos+Vector3.UP*.071,pos+Vector3.UP*.11,1.09,"ffac15")
		_rod(pos+Vector3.UP*.105,pos+Vector3.UP*.122,.95,"ffeb52")
		_rod(pos+Vector3.UP*.118,pos+Vector3.UP*.13,.85,"fbfedd")
		_rod(pos+Vector3.UP*.126,pos+Vector3.UP*.14,.78,"00a7c9")
		_rod(pos+Vector3.UP*.135,pos+Vector3.UP*.15,.59,"46e7dd")
		for i in 12:
			var b := Basis(Vector3.UP, i * TAU / 12.)
			_prop("petal",pos+b.z*.976+Vector3.UP*.12,Vector3(.083,.026,.05),"fffee9",b)
		var cue := MeshInstance3D.new()
		cue.mesh = face
		cue.material_override = rise
		cue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cue.position = pos + Vector3.UP * .85
		add_child(cue)


func _palm(base: Vector3, size: float, lean: float) -> void:
	var tip := base
	for j in range(6):
		var t := float(j + 1) / 6.0
		var next := base + size * Vector3(lean * t*t, 2.36*t, .11*t)
		_rod(tip,next, (.198-.084*t)*size, "a8562e" if j%2 == 0 else "d58645")
		tip = next
	for j in range(9):
		var a := TAU * j / 9.0
		var dir := Vector3(cos(a),0,sin(a))
		var across := dir.cross(Vector3.UP)
		var left := tip
		var right := tip
		var mid := tip
		var tint := Color(["2cbd78","83d73e","54cf52","43b958"][j%4])
		for i in range(1,6):
			var t := i * .2
			var high := 1.06 if j%2 == 1 else .63
			var length := 1.51 if j%2 == 1 else 1.89
			var point := tip + (dir*t*length + Vector3.UP*(t*high*3.1-3.22*t*t))*size
			var half_width := .42*sin(PI*t)*size
			var l := point - across*half_width - Vector3.UP*.43*half_width
			var r := point + across*half_width - Vector3.UP*.43*half_width
			_quad(left,mid,point,l,tint)
			_quad(mid,right,r,point,tint.darkened(.088))
			left = l
			right = r
			mid = point
	for j in range(3):
		_sphere(tip + Vector3(-.19 + j*.14,-.35+j*.08,.1+j*.05)*size,.175*size,"a25930")


func _islet(x: float, z: float, size: float, mirrored: bool) -> void:
	var origin := Vector3(x,SEA_LEVEL,z)
	var sign_x := -1. if mirrored else 1.
	_prop("sphere",origin,Vector3(size*1.28, .97, size),"ffdb8d")
	_prop("sphere",origin+Vector3.UP*.38, Vector3(size*.98, .84, size*.68),"93dd51")
	_palm(origin+Vector3(.25*size*sign_x,1.06,-.11), size*.54, .60*sign_x)
	_palm(origin+Vector3(-.39*size*sign_x,1.05,.22), size*.37, -.71*sign_x)
	for j in 12:
		var a := TAU*j/12.
		var s := _random.randf_range(.29,.58)
		var pos := origin+Vector3(cos(a)*.84*size,.79,sin(a)*size*.50)
		_prop("sphere",pos, Vector3(s,s*.84,s), ["589744","26ad6c","76c945"][j%3])
	for j in 4:
		var pos := origin+Vector3(size*1.19*sign_x-j*.41,.0,size*.48+j*.29)
		var s := _random.randf_range(.31,.72)
		_prop("rock", pos, Vector3(s, s*.78,s), ["aa8f84","bda093","c0a699"][j%3])


func _outlying_islands() -> void:
	_islet(-21.,-40.,4.75,false)
	_islet(24.,-36.,4.10,true)
	_islet(43.,3.,4.9,false)
	_islet(22.,37.,4.2,true)
	_islet(-15.,42.,5.1,true)
	_islet(-44.,8.,5.5,false)
	_beacon(Vector3(-23.6,SEA_LEVEL+.83,-40.),"ee494f")
	_beacon(Vector3(24.7,SEA_LEVEL+.64,36.4),"1ab2c0")
	for i in range(32):
		var a := TAU * i / 32.
		var pos := Vector3(cos(a),0,sin(a))*_random.randf_range(69.,98.)
		pos.y = SEA_LEVEL-.5
		var size := _random.randf_range(4.,13.5)
		var high := _random.randf_range(.36, .84)
		_prop("ridge", pos, Vector3(size,size*high,size*.75), "68cfda")
		_prop("ridge", pos + Vector3(3.6,-.3,-1.8), Vector3(size*.56,size*.45,size*.68), "90dce4")
		if i % 2 == 0:
			# Soft bun-shaped cloud banks ring the complete horizon.
			var anchor := Vector3(cos(a+.21),0,sin(a+.21))*105.
			anchor.y = _random.randf_range(9.,19.)
			var side := anchor.cross(Vector3.UP).normalized()
			var s := _random.randf_range(.72,1.45)
			_prop("cloud",anchor,Vector3(10.,1.42,8.4)*s,"ffffff")
			_prop("cloud",anchor+side*6.*s,Vector3(6.5,2.3,5.)*s,"ffffff")
			_prop("cloud",anchor-side*6.*s,Vector3(5.,3.,5.4)*s,"ffffff")
			_prop("cloud",anchor+Vector3.UP*2.27*s,Vector3(6.,5.1,5.6)*s,"ffffff")
	_balloon(Vector3(4.5, 12., -46.),"ff5c4e",1.15)
	_balloon(Vector3(14., 15., -53.),"16c6e1",.85)
	_balloon(Vector3(-47., 10., -14.),"ffb218",1.06)
	_balloon(Vector3(51., 12., 16.),"ec529a",1.18)
	_balloon(Vector3(-2., 11., 44.),"ff9031",.88)


func _beacon(pos: Vector3, stripe: String) -> void:
	for i in 5:
		var base := pos + Vector3.UP*1.5*i
		_rod(base,base+Vector3.UP*1.5,1.58-i*.16,"fff7ce" if i%2==0 else stripe)
	_rod(pos+Vector3.UP*7.49,pos+Vector3.UP*7.85,1.51,"40547d")
	_rod(pos+Vector3.UP*7.85,pos+Vector3.UP*9.4,.84,"ffe57a")
	for i in 6:
		var side := Vector3(sin(i*TAU/6.),0,cos(i*TAU/6.))*.86
		_rod(pos+Vector3.UP*7.84+side,pos+Vector3.UP*9.48+side,.078,"445474")
	_prop("sphere",pos+Vector3.UP*9.4,Vector3(1.28,.79,1.28),stripe)
	_sphere(pos+Vector3.UP*10.22,.26,"ffbe46")


func _balloon(pos: Vector3, stripe: String, size: float) -> void:
	for i in 16:
		var a := TAU*i/16.
		var side := Vector3(cos(a),0,sin(a))
		var next := Vector3(cos(a+TAU/16.),0,sin(a+TAU/16.))
		var l := pos - Vector3.UP*2.64*size + side*.51*size
		var r := pos - Vector3.UP*2.64*size + next*.51*size
		for j in range(1, 10):
			var t := (j+1)*PI/10.
			var width := sin(t)*(2.4-.55*cos(t))*size
			var origin := pos - Vector3.UP*2.78*size*cos(t)
			var left := origin + side*width
			var right := origin + next*width
			_quad(l,left,right,r,Color(stripe if i%2==0 else "fff1bc"))
			l = left
			r = right
		if i%4==0:
			_rod(pos+(side*.58-Vector3.UP*2.54)*size,pos+(side*.42-Vector3.UP*3.68)*size,.041*size,"814737")
	_rod(pos-Vector3.UP*3.97*size,pos-Vector3.UP*3.31*size,.56*size,"cc743f")
	_rod(pos-Vector3.UP*3.41*size,pos-Vector3.UP*3.23*size,.64*size,"ffb551")


func _boat(pos: Vector3, scale_factor: float) -> void:
	_prop("sphere",pos, Vector3(1.62,.42,.68)*scale_factor,"cf4839")
	_prop("rod",pos+Vector3.UP*.25*scale_factor, Vector3(1.42,.23,.61)*scale_factor,"fff3cf")
	_rod(pos, pos + Vector3.UP*3.31*scale_factor, .053*scale_factor, "9f603b")
	for i in 4:
		var a := i*.25
		var b := a+.25
		var left := pos + Vector3(-.11,.63,0)*scale_factor
		var base := pos + Vector3(-1.52,.63,0)*scale_factor
		var peak := pos + Vector3(-.11,3.12,0)*scale_factor
		var stripe := Color("ff6146" if i%2 == 0 else "fff9e1")
		_quad(base.lerp(peak,a),base.lerp(peak,b),left.lerp(peak,b),left.lerp(peak,a),stripe)
	_triangle(pos + Vector3(.08,.63,0)*scale_factor, pos + Vector3(.08,2.79,0)*scale_factor,
		pos + Vector3(1.19,.63,0)*scale_factor, Color("fff6d9"))
	_triangle(pos + Vector3(0,3.17,0)*scale_factor, pos + Vector3(0,3.56,0)*scale_factor,
		pos + Vector3(-.78,3.43,0)*scale_factor, Color("ffbe36"))


func _bay() -> void:
	_boat(Vector3(2.,SEA_LEVEL,-38.),1.42)
	_boat(Vector3(36.,SEA_LEVEL,-20.),1.16)
	_boat(Vector3(-36.,SEA_LEVEL,-15.),1.1)
	_boat(Vector3(-30.,SEA_LEVEL,29.),1.48)
	_boat(Vector3(2.,SEA_LEVEL,41.),1.22)
	for i in 17:
		var a := i * TAU / 17.0 + .27
		var pos := Vector3(cos(a),0,sin(a)) * (RADIUS + 2.8)
		pos.y = SEA_LEVEL
		_prop("sphere", pos, Vector3(.32,.28,.32),"fd5a40")
		_rod(pos, pos + Vector3.UP*.42, .18, "ff5e44")
		_rod(pos+Vector3.UP*.24, pos+Vector3.UP*.36,.183,"fffee9")
		_sphere(pos+Vector3.UP*.44,.178,"ff6644")


func _flush_scenery() -> void:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = .85
	material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var detail := MeshInstance3D.new()
	detail.name = "Scenery"
	detail.mesh = mesh
	detail.material_override = material
	detail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(detail)
	_vertices.clear()
	_normals.clear()
	_colors.clear()
	var haze := Shader.new()
	haze.code = """
shader_type spatial;
render_mode unshaded, fog_disabled;
uniform bool cloud;
void fragment() {
	vec3 n = (INV_VIEW_MATRIX * vec4(NORMAL,0.)).xyz;
	float k = smoothstep(-.75,.52,n.y - .23*n.x);
	vec3 tint = cloud ? mix(vec3(.80,.91,.99),vec3(1.,1.,.996),k)
	                  : mix(vec3(.38,.78,.867),vec3(.675,.89,.917),k);
	ALBEDO = OUTPUT_IS_SRGB ? tint : pow(tint,vec3(2.2));
}
"""
	for kind in _batches:
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.use_colors = true
		if kind == "rod" or kind == "twig":
			var cylinder := CylinderMesh.new()
			cylinder.top_radius = 1.
			cylinder.bottom_radius = 1.
			cylinder.height = 1.
			cylinder.radial_segments = 6 if kind == "twig" else 24
			cylinder.rings = 0
			instances.mesh = cylinder
		else:
			var ball := SphereMesh.new()
			ball.radius = 1.
			ball.height = 2.
			var tiny: bool = kind == "rock" or kind == "petal"
			ball.radial_segments = 7 if tiny else 12
			ball.rings = 3 if tiny else 6
			instances.mesh = ball
		var batch: Array = _batches[kind]
		instances.instance_count = batch.size() >> 1
		for i in instances.instance_count:
			instances.set_instance_transform(i,batch[i*2])
			instances.set_instance_color(i,batch[i*2+1])
		var props := MultiMeshInstance3D.new()
		props.name = "Details_" + str(kind)
		props.multimesh = instances
		props.material_override = material
		props.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if kind == "cloud" or kind == "ridge":
			var far_mat := ShaderMaterial.new()
			far_mat.shader = haze
			far_mat.set_shader_parameter("cloud",kind == "cloud")
			props.material_override = far_mat
		add_child(props)
	_batches.clear()

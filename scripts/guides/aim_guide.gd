extends MeshInstance3D
## The fan shows acquisition reach. The much smaller contact sphere at the
## end of the dotted track is the area ultimately tested for damage.
const Rules = preload("res://scripts/sim/match.gd")
const Land = preload("res://scripts/sim/island_geo.gd")
const HEIGHT_SIZE := 193
const VolumeGuide = preload("res://scripts/guides/volume_guide.gd")
var _wire := VolumeGuide.new()
var locked_id := -1
var surface := ImmediateMesh.new()
var targets: Array[int] = []
var bomb_target: Rules.Bomb
var _contact := Vector3.ZERO
var arc_points := PackedVector3Array()
var kind := 0
var origin := Vector3.ZERO
var direction := Vector3.FORWARD
var display_reach := 0.0
var _fan := MeshInstance3D.new()
var _ground := PlaneMesh.new()
var _air := ArrayMesh.new()
var _paint := ShaderMaterial.new()
var _offsets := PackedVector2Array()

# Warp a fixed grid into the current arc. Test the path from head to head at
# each vertex using the same boxes and ridge samples as Rules.in_sector.
const SECTOR_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never;
uniform sampler2D heights : filter_linear, repeat_disable;
uniform float island_radius;
uniform vec3 low_corner[16];
uniform vec3 high_corner[16];
uniform int box_count;
uniform vec3 base_pos;
uniform vec2 heading;
uniform float elevation;
uniform float reach;
uniform float half_angle;
uniform float height_limit;
uniform bool airborne;
uniform bool powered;
uniform float charge;
uniform vec2 offsets[5];
uniform int enemy_count;
varying vec2 xy;
varying float access_mask;
varying float bearing;
varying float altitude;
varying float part;

float ground(vec2 p) {
	float size = float(textureSize(heights, 0).x);
	vec2 coord = vec2(.5) + p * ((size-1.) / (2. * size * island_radius));
	return textureLod(heights, coord, 0.).r;
}

void vertex() {
	bearing = (UV.x * 2. - 1.) * half_angle;
	float cap = airborne ? sqrt(max(.0,reach*reach-pow(abs(VERTEX.x)*height_limit,2.))) : reach;
	float radius = mix(.56, max(.56,cap), UV.y);
	xy = vec2(sin(bearing), cos(bearing)) * radius;
	altitude = airborne ? VERTEX.x : 0.;
	part = airborne ? VERTEX.y : 0.;
	float s = sin(elevation), c = cos(elevation);
	float forward = airborne ? xy.y*c-altitude*height_limit*s : xy.y;
	vec2 pt = base_pos.xz + heading * forward + vec2(-heading.y, heading.x) * xy.x;
	float y = base_pos.y + altitude*height_limit*c + xy.y*s;
	if (!airborne) {
		y = ground(pt);
		for (int i=0; i<box_count; ++i) {
			vec3 hi = high_corner[i];
			if (hi.y <= base_pos.y + height_limit && all(greaterThanEqual(pt, low_corner[i].xz))
					&& all(lessThanEqual(pt, hi.xz))) {
				y = max(y, hi.y);
			}
		}
	}
	vec3 dst = vec3(pt.x, y, pt.y);
	vec3 delta = dst - base_pos;
	float height = delta.y*c-forward*s;
	float along = forward*c+delta.y*s;
	bool valid = airborne || (abs(height) <= height_limit && along*sin(half_angle)>=abs(xy.x)*cos(half_angle)-.001 && dot(pt,pt) <= island_radius*island_radius && dot(delta,delta) <= reach*reach+.005);
	vec3 eye = base_pos + vec3(0., 1., 0.);
	vec3 inv = (step(vec3(0.),delta)*2.-1.) / max(abs(delta), vec3(.00001));
	for (int i=0; i<box_count; ++i) {
		vec3 a = (low_corner[i] - eye) * inv;
		vec3 b = (high_corner[i] - eye) * inv;
		vec3 lo = min(a,b);
		vec3 hi = max(a,b);
		if (max(max(lo.x,lo.y),max(lo.z,0.)) <= min(min(hi.x,hi.y),min(hi.z,1.))) {
			valid = false;
			break;
		}
	}
	for (int i=0; i<3; ++i) {
		vec3 p = base_pos + delta * (.27 + .23 * float(i));
		if (ground(p.xz) > p.y + .91) { valid = false; }
	}
	access_mask = valid ? 1. : 0.;
	VERTEX = dst + vec3(0., airborne ? 1. : .056, 0.);
}

float stroke(float d, float width, float aa) {
	return 1. - smoothstep(width - aa, width + aa, abs(d));
}

void fragment() {
	float r = length(xy);
	float end = reach - r;
	float edge = xy.y * sin(half_angle) - abs(xy.x) * cos(half_angle);
	float aa = clamp(fwidth(r)*.57, .004, .019);
	float aa_side = clamp(fwidth(edge)*.57, .004, .019);
	float fade = smoothstep(.62, 1.02, r) * smoothstep(.91, .998, access_mask);
	if (fade < .001) { discard; }

	// The thin dark backing keeps the edge readable on both sand and grass.
	bool contact = enemy_count > 0;
	vec3 coral = vec3(1.,.195,.176);
	vec3 ink = powered ? vec3(1.,.83,.13) : vec3(1.,.99,.85);
	if (contact) { ink = vec3(1.,.28,.22); }
	if (airborne && !powered && !contact) { ink = vec3(.45,.97,1.); }
	vec3 tone = ink;
	float alpha = mix(.025, .084, r/reach) + (contact ? .009 : 0.);
	float border = max(stroke(end,.122,aa),stroke(edge,.082,aa_side));
	float line = max(stroke(end-.05,.039,aa),stroke(edge-.035,.026,aa_side));
	tone = mix(tone, vec3(.09,.16,.17), border);
	tone = mix(tone, ink, line);
	alpha = max(alpha, max(.42*border, .95*line));

	// Graduations every 10 cm. The half-metre and metre marks are longer.
	float minor = stroke(mod(r+.05,.10)-.05,.012,aa) * stroke(edge,.114,aa_side);
	float half_m = stroke(mod(r+.25,.50)-.25,.018,aa) * stroke(edge,.177,aa_side);
	float metre = stroke(mod(r+.5,1.)-.5,.024,aa) * stroke(edge,.252,aa_side);
	float ticks = max(metre,max(half_m,minor*.72)) * smoothstep(.11,.24,end);
	tone = mix(tone, ink, ticks);
	alpha = max(alpha, ticks*.95);
	if (charge > .0) {
		float windup = stroke(end-.17,.036,aa) * step(abs(bearing), half_angle*charge);
		tone = mix(tone,vec3(1.,.48,.08),windup);
		alpha = max(alpha,windup);
	}

	// A notched arrow sits entirely within the measured reach.
	float head = max(abs(xy.x)*1.52 - (end-.075), end-.36-abs(xy.x)*.47);
	float arrow = 1. - smoothstep(-aa,aa,head);
	float trim = 1. - smoothstep(.034-aa,.034+aa,head);
	tone = mix(tone,vec3(.08,.14,.16),trim);
	tone = mix(tone,ink,arrow);
	alpha = max(alpha,max(.65*trim,arrow));
	for (int i=0; i<enemy_count; ++i) {
		vec2 q = offsets[i];
		float distance_to_target = length(q);
		vec2 axis = q / max(.001, distance_to_target);
		float along = dot(xy,axis);
		float across = dot(xy,vec2(-axis.y,axis.x));
		float marker = stroke(length(xy-q)-.70,.055,aa);
		float hot = marker*.79;
		tone = mix(tone,coral,hot);
		alpha = max(alpha,hot);
	}
	if (airborne) {
		if (part > 1.5) {
			// Vertical ribs mark the two far corners. Thin bright seams
			// read from below the fist as well as from a raised camera.
			float h = abs(altitude);
			float along = part > 2.5 ? end : edge;
			float dh = clamp(fwidth(h)*.6,.004,.08);
			float rim = stroke(1.-h,.025,dh);
			float rib = stroke(along,.023,aa_side);
			float band = stroke(h,.026,dh);
			float ticks_y = stroke(mod(h+.125,.25)-.125,.015,dh) * stroke(along,.10,aa_side);
			float accent = max(max(rib,ticks_y),max(band,rim));
			tone = mix(ink,vec3(1.,.98,.90),accent*.22);
			alpha = max(.016+.014*pow(h,4.),accent*(contact ? .45 : .34));
		} else if (part > .5) {
			float rim = max(stroke(edge,.019,aa_side),stroke(end,.024,aa));
			tone = ink;
			alpha = .007 + rim*.29;
		} else {
			alpha *= .86;
		}
	}
	ALBEDO = OUTPUT_IS_SRGB ? tone : pow(tone,vec3(2.2));
	ALPHA = alpha * fade;
}
"""

func _ready() -> void:
	mesh = surface
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = 3
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_setup_sector()

func _setup_sector() -> void:
	_ground.subdivide_width = 71
	_ground.subdivide_depth = 39
	_build_air()
	_fan.mesh = _ground
	_fan.custom_aabb = AABB(Vector3(-22,-6,-22), Vector3(44,24,44))
	_fan.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fan.visible = false
	_paint.shader = Shader.new()
	_paint.shader.code = SECTOR_SHADER
	_paint.render_priority = 2
	_fan.material_override = _paint
	add_child(_fan)
	_offsets.resize(Rules.COUNT - 1)
	# A small height map is built only once. Mouse and player motion update
	# uniform parameters, without rebuilding any triangles or sampling rays on CPU.
	var samples := PackedFloat32Array()
	samples.resize(HEIGHT_SIZE * HEIGHT_SIZE)
	var span := 2.0 * Land.RADIUS / (HEIGHT_SIZE - 1)
	for z in HEIGHT_SIZE:
		for x in HEIGHT_SIZE:
			samples[z * HEIGHT_SIZE + x] = Land.height_at(x * span - Land.RADIUS, z * span - Land.RADIUS)
	var field := Image.create_from_data(HEIGHT_SIZE, HEIGHT_SIZE, false, Image.FORMAT_RF, samples.to_byte_array())
	_paint.set_shader_parameter("heights", ImageTexture.create_from_image(field))
	_paint.set_shader_parameter("island_radius", Land.RADIUS)
	var lower := PackedVector3Array()
	var upper := PackedVector3Array()
	for box: AABB in Rules.Cover.Forts.BLOCKS:
		lower.append(box.position)
		upper.append(box.end)
	_paint.set_shader_parameter("box_count", lower.size())
	lower.resize(16)
	upper.resize(16)
	_paint.set_shader_parameter("low_corner", lower)
	_paint.set_shader_parameter("high_corner", upper)

func _build_air() -> void:
	# Parameterize the shell once. UV stores bearing and radius, position.x
	# stores elevation from -1 to 1, and position.y selects the surface.
	var points := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	for face in 6:
		var cols := 48 if face < 4 else 20
		var rows := 18 if face < 3 else 8
		var start := points.size()
		for j in rows+1:
			var v := float(j)/rows
			for i in cols+1:
				var u := float(i)/cols
				if face < 3:
					var layer := 0.0 if face == 0 else (1.0 if face == 1 else -1.0)
					points.append(Vector3(layer,absf(layer),0))
					uv.append(Vector2(u,v))
				else:
					points.append(Vector3(2.*v-1.,2. if face==3 else 3.,0))
					uv.append(Vector2(u,1) if face==3 else Vector2(face-4,u))
				if i > 0 and j > 0:
					var d := start+j*(cols+1)+i
					var a := d-cols-2
					indices.append_array(PackedInt32Array([a,a+1,d,a,d,d-1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	_air.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)

func _v(p: Vector3, col: Color) -> void:
	var distance := Rules.flat(p).length()
	p.y = Rules.Cover.floor_at(p,origin.y+0.48) + 0.057
	if distance > Land.RADIUS:
		col.a = 0.0
	surface.surface_set_color(col)
	surface.surface_add_vertex(p)

func _arc(o: Vector3, forward: Vector3, radius: float, angle: float, width: float, col: Color, steps: int) -> void:
	surface.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in steps+1:
		var ray := forward.rotated(Vector3.UP,lerpf(-angle,angle,float(i)/steps))
		_v(o + ray * radius,col)
		_v(o + ray * (radius-width), col)
	surface.surface_end()

func clear_prediction() -> void:
	locked_id=-1
	targets.clear()
	bomb_target=null
	display_reach=0.

# The HUD and the optional F3 overlay share the same visible contacts.
# No geometry or combat state is changed by this query.
func predict_punch(game: Rules, user: Rules.Fighter, facing: Vector3) -> void:
	clear_prediction()
	if not user.active or user.dead>0. or user.ledge!=0 or user.carrying>=0 or user.diving or user.dive_windup>0. or user.cast>.065 or Rules.hard_controlled(user):
		return
	origin = user.p
	direction = facing if Rules.can_turn(user) else Rules.attack_axis(user)
	if direction.is_zero_approx(): return
	var locked:=user.fist>.103
	kind=user.strike_kind if locked else Rules.attack_type(user)
	display_reach=user.strike_reach if locked else Rules.reach_for_fighter(user,kind)
	if is_equal_approx(display_reach,user.stats.throw_range): return
	var start:=origin+Vector3.UP
	var direct:=not Rules.follows_target(user)
	var focus:Rules.Fighter
	var line:Vector3
	if direct:
		line=Rules.straight_offset(user,kind,direction,game.players)
	else:
		focus=Rules.strike_target(user,kind,direction,game.players,user.strike_lock if user.punch_pending else -1)
		line=direction*((focus.p-origin).dot(direction) if focus else display_reach)
	_contact=start+line
	if not game.bombs.is_empty():
		var lead:=Rules.punch_delay(user)
		if user.punch_pending:
			# The HUD samples after the fuse advances. Contact runs before
			# the final bomb tick. Round away half-float snapshot error.
			var ticks:=roundi((user.fist-Rules.RETURN_TIME)/Rules.Bomb.DT)
			lead=maxi(0,ticks-1)*Rules.Bomb.DT
		var bomb:=game.first_bomb(user,line,lead)
		if bomb:
			if Rules.clear_line_between(start,bomb.position()):
				bomb_target=bomb
				_contact=bomb.position(lead)
			return
	if not direct and not focus: return
	var radius:=Rules.contact_radius(kind)
	for other in game.players:
		if other==user or Rules.invulnerable(other) or other.stealth>0. or direction.dot(other.p-origin)<=0.:
			continue
		var chest:=other.p+Vector3.UP
		if _contact.distance_squared_to(chest)>radius*radius or not game.visible_to(user,other.p):
			continue
		if not Rules.clear_line_between(start,chest) or not Rules.clear_line_between(_contact,chest):
			continue
		if other==focus:
			locked_id=other.id
			targets.push_front(locked_id)
		else:
			targets.append(other.id)

func update_guide(game: Rules, user: Rules.Fighter, facing: Vector3, distance: float, show_attacks:=true) -> void:
	surface.clear_surfaces()
	arc_points.clear()
	predict_punch(game,user,facing)
	_fan.visible=false
	if display_reach<=0.:
		return
	if show_attacks:
		_attack_guide(game,user)
	else:
		display_reach=0.
	if user.held == Rules.BOMB:
		var b := Rules.bomb_for(user,Rules.flat(facing).normalized(),distance)
		for i in range(1,19):
			arc_points.append(b.point(i / 18.0))
		origin = b.end
		_arc(b.end,Vector3.FORWARD,0.47,PI,0.11,Color("ff6e38"),20)
		_arc(b.end,Vector3.FORWARD,Rules.BLAST_RADIUS * user.stats.bomb_radius_mult,PI,0.067,Color(1.0,0.84,0.25,0.92),72)

func _attack_guide(game: Rules, user: Rules.Fighter) -> void:
	var grabbing:=is_equal_approx(display_reach,user.stats.throw_range)
	var half_angle:=deg_to_rad(user.strike_angle if user.fist>.103 else Rules.angle_for_fighter(user,kind))
	if grabbing:
		half_angle=minf(half_angle,acos(Rules.THROW_DOT))
	var heading := Rules.flat(direction).normalized()
	var right := heading.cross(Vector3.UP)
	var direct := not grabbing and not Rules.follows_target(user)
	_fan.visible=not direct
	var start:=origin+Vector3.UP
	var radius:=Rules.contact_radius(kind)
	if bomb_target:
		_wire.begin(surface,get_viewport().get_camera_3d(),Color("ffc427"))
		_wire.contact(start,_contact,.44,user.punch_pending)
		_wire.finish()
	elif direct:
		_wire.begin(surface,get_viewport().get_camera_3d(),Color("ffc427") if targets.is_empty() else Color("ff6533"))
		_wire.straight(start,direction,start.distance_to(_contact),radius,user.punch_pending)
		_wire.finish()
	elif locked_id>=0:
		var offset:=game.players[locked_id].p-origin
		_offsets[0]=Vector2(right.dot(offset),heading.dot(offset) if user.grounded else direction.dot(offset))
		_wire.begin(surface,get_viewport().get_camera_3d(),Color("ff583a") if kind==0 else Color("ffc427"))
		_wire.contact(start,_contact,radius,user.punch_pending)
		_wire.finish()
	var shape: Mesh = _ground if user.grounded else _air
	if _fan.mesh != shape:
		_fan.mesh = shape
	_paint.set_shader_parameter("airborne", not user.grounded)
	_paint.set_shader_parameter("base_pos", origin)
	_paint.set_shader_parameter("heading", Vector2(heading.x,heading.z))
	_paint.set_shader_parameter("elevation",Rules.elevation(direction))
	_paint.set_shader_parameter("reach", display_reach)
	_paint.set_shader_parameter("half_angle", half_angle)
	_paint.set_shader_parameter("height_limit", Rules.vertical_limit(user,kind))
	_paint.set_shader_parameter("powered", kind != 0)
	_paint.set_shader_parameter("charge", user.power if user.charging else 0.0)
	_paint.set_shader_parameter("enemy_count", 1 if locked_id>=0 else 0)
	if locked_id>=0:
		_paint.set_shader_parameter("offsets", _offsets)


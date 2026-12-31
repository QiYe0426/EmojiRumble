extends Node3D
## A single batch of procedural cutouts for all live attacks, plus a terrain-
## following strip for broad area attacks. No per-particle nodes or timers.
const Rules = preload("res://scripts/sim/match.gd")
const Faces = preload("res://scripts/fighter/fighter_view.gd")
const Terrain = preload("res://scripts/sim/island_geo.gd")
const Skills = preload("res://scripts/vfx/skill_fx.gd")
const CAP := 1024
const LIFE := [
	0.215, 0.14, 0.31, 0.27, 0.49, 0.46, 1.05, 0.60, 0.25, 0.46, 0.42,
	0.0, 0.17, 0.21, 0.31, 0.27, 0.40, 0.30, 0.20
]
const ELEMENT_LIFE := [.26,.34,.39,.29,.36] # ICE_GRAB through ICE_FORM.
const POP := [Color("#ff5b22"), Color("#ffdf27"), Color("#ff5683"), Color("#55e4ff")]
const PAPER := [Color("#ffe545"), Color("#fb5088"), Color("#25f4fb"), Color("#ffffff"), Color("#ae5cff")]
const WHITE := Color("#fffdf5")
const GOLD := Color("#ffba21")
const FROST := Color("#8bf9ff")
enum {ARC, FLASH, TWINKLE, LINE, STRIP}
const MIST := 13
const RIFT := 14
const CURRENT := 15
const VORTEX := 16
enum {HITSTAR = 17, WEDGE, VOLT, SCYTHE, ECHO, FLARE, HEX, BLOOM}
enum {BURST = 25, HALATION, PRESSURE, SPLINTER, SCAR, CINDER, ICE_PRISM}

# Custom data x selects the shape, yz set stroke width and arc angle.
const INK := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform sampler2D icons : source_color, filter_linear_mipmap, repeat_disable;
uniform float core_width;
uniform float rift_reach;
varying vec4 shape;
void vertex() { shape = INSTANCE_CUSTOM; }
void fragment() {
	vec2 p = vec2(2.0 * UV.x - 1.0,1.0 - 2.0 * UV.y);
	vec3 ink = COLOR.rgb;
	float opacity = COLOR.a;
	float d = 1.0;
	float r = length(p);
	if (shape.x < 0.5) {
		float a = atan(p.x,p.y) / PI;
		float s = a / max(shape.z,0.001);
		float stroke = shape.y * (shape.z > 0.999 ? 1.0 : 1.0 - s*s);
		float offset = r - (0.99 - shape.y);
		d = min(stroke - abs(offset), (shape.z > 0.999 ? 1.0 : 1.0-abs(s)));
		ink = mix(ink,vec3(1.0),smoothstep(-0.03,0.05,offset)*0.85);
	} else if (shape.x < 1.5) {
		float angle = atan(p.x,p.y);
		float ray = abs(fract(angle * 1.27324) - 0.5) * 2.0;
		float edge = 0.25 + ray*ray * (0.61 + 0.12*cos(angle*3.0));
		d = edge - r;
		ink = mix(ink,vec3(1.0,0.996,0.91),smoothstep(0.03,0.12,d));
	} else if (shape.x < 2.5) {
		d = 1.0 - sqrt(abs(p.x)) - sqrt(abs(p.y));
		ink = mix(ink,vec3(1.0),smoothstep(0.15,0.4,d));
	} else if (shape.x < 3.5) {
		d = min(1.0 - abs(p.x),min(0.61*(1.0+p.x),2.7*(1.0-p.x))-abs(p.y));
		ink = mix(ink,vec3(1.0),smoothstep(0.35,0.9,d));
	} else if (shape.x > 30.5) {
		// Cool, travelling reflections on an ice column. The longitudinal
		// period is in metres, even when a short wall clips the shot.
		float y = abs(p.y);
		float u = UV.x*shape.z - shape.y*3.6;
		float fold = abs(fract(u + .56*y + .08*p.y) - .5);
		float light = 1.-smoothstep(.015,.08,fold);
		float inner = 1.-smoothstep(.16,.42,y);
		float rim = 1.-smoothstep(.025,.085,abs(y-.77));
		ink = mix(vec3(.045,.34,.97),ink,.28+.50*inner+.22*rim+.30*step(.33,fold));
		ink = mix(ink,vec3(.82,.98,1.),.66*light+.26*rim);
		opacity *= (1.-smoothstep(.80,1.,y))*(.54+.43*inner+.21*light);
	} else if (shape.x > 29.5) {
		// A hot chip has two lit facets, a shaded underside and a fine rim.
		float width = min((1.-p.x)*.88,(1.+p.x)*1.68);
		float v = p.y-p.x*.19;
		d = min(width,.78)-abs(v);
		ink *= mix(.43,1.,step(-.12,v));
		ink = mix(ink,vec3(1.,.98,.73),smoothstep(.10,.26,v));
	} else if (shape.x > 28.5) {
		// Branching ground cuts. Reduce the outer branches first.
		float x = UV.x;
		float v = p.y+.17*sin(10.*x+shape.y);
		v -= .32*clamp((x-.38)/.047,0.,1.)-.28*clamp((x-.59)/.073,0.,1.);
		float fork = abs(v+1.66*(x-.40))+.23*(1.-smoothstep(.38,.46,x));
		float width = (1.-x)*(.26+.09*sin(35.*x+shape.y));
		d = width-min(abs(v),fork*1.7);
		d = min(d,(1.-x)*1.6);
		ink = mix(vec3(.17,.057,.18),ink,smoothstep(.013,.08,d));
		ink = mix(ink,vec3(1.,.97,.50),smoothstep(.55,.85,d/max(.002,width)));
	} else if (shape.x > 27.5) {
		// Long, split slivers, white along one edge, tinted in the middle.
		float u = UV.x;
		float w = max(.0,min(1.48*u,3.42*(1.-u)));
		float v = p.y+.15*(1.-p.x*p.x);
		d = w-abs(v);
		d = min(d,abs(v+.29*w)-max(.0,(.62-u)*.26));
		ink = mix(ink*.54,ink,smoothstep(-.85,-.43,v/max(.003,w)));
		ink = mix(ink,vec3(1.,.994,.85),smoothstep(-.13,.24,v/max(.003,w)));
	} else if (shape.x > 26.5) {
		float a = atan(p.y,p.x+.00001)+shape.y;
		float cut = .48+.26*sin(3.*a)+.20*cos(7.*a)+.14*sin(14.*a);
		float q = r-.865+.016*sin(a*6.)+.012*cos(a*17.);
		float width = shape.z*clamp(cut*1.49-.25,.0,1.21);
		d = max(width-abs(q),.21*width-abs(q+.116));
		float rim = .15+.76*smoothstep(-.01,.87,q/max(.002,width));
		ink = mix(ink,vec3(1.),rim);
		opacity *= smoothstep(.125,.33,cut);
	} else if (shape.x > 25.5) {
		// Local bloom, independent of the renderer's HDR settings.
		float falloff = max(0.,1.-r);
		float streak = max(0.,1.-abs(p.y)*21.)*falloff;
		opacity *= min(1.,falloff*falloff*1.42+1.22*streak*streak);
		ink = mix(ink,vec3(1.,1.,.89),.90*max(streak,smoothstep(.54,.99,falloff)));
	} else if (shape.x > 24.5) {
		// Offset, uneven spear tips and three nested colour bands.
		float a = atan(p.y,p.x+.00001)+shape.y;
		float q = a*11.+.76*sin(a*4.)+.39*cos(a*3.);
		float spike = 1.-abs(fract(q/TAU)-.5)*2.;
		float len = .47+.16*cos(5.*a)+.088*sin(7.*a);
		float rim = .265+spike*spike*len+.05*cos(a*3.);
		float h = r/max(.01,rim);
		d = min((1.-h)*rim,r-shape.z*(.76+.24*spike));
		ink = mix(vec3(.22,.03,.115),ink,smoothstep(.015,.069,1.-h));
		ink = mix(ink,vec3(1.,.71,.038),smoothstep(.18,.24,1.-h));
		ink = mix(ink,vec3(1.,1.,.89),smoothstep(.32,.40,1.-h));
	} else if (shape.x > 23.5) {
		// An open heart contour, with a second travelling glint at the cusp.
		vec2 h = vec2(p.x,p.y+.115-.57*sqrt(abs(p.x)));
		float gap = length(h)-.68;
		d = shape.y-abs(gap);
		ink = mix(ink,vec3(1.,.95,.98),smoothstep(-.012,.021,gap));
	} else if (shape.x > 22.5) {
		vec2 q = abs(p);
		float hex = max(q.x,dot(q,vec2(.5,.866025)));
		float gap = abs(hex-.797);
		d = shape.y-gap;
		ink = mix(ink,vec3(.92,1.,1.),smoothstep(.0,shape.y,d));
	} else if (shape.x > 21.5) {
		// A hot exhaust jet with a scalloped fringe and a white core.
		float u = UV.x;
		float v = p.y-.058*sin(11.*u-shape.y);
		float width = (1.-abs(u-.79)*1.24)*smoothstep(.0,.19,1.-u);
		width *= .84+.11*sin(u*27.-shape.y)+.047*sin(u*48.+shape.y);
		d = width-abs(v);
		ink = mix(ink,vec3(1.,.79,.095),smoothstep(.02,.24,d));
		ink = mix(ink,vec3(1.,1.,.88),smoothstep(.26,.42,d));
	} else if (shape.x > 20.5) {
		float a = atan(p.y,p.x+.00001);
		float scallop = .041*sin(9.*a+shape.y);
		float gap = r-.865-scallop;
		d = max(.034-abs(gap),.012-abs(gap+.118));
		ink = mix(ink,vec3(1.,1.,.85),smoothstep(-.012,.021,gap));
	} else if (shape.x > 19.5) {
		// Trimmed at both ends, like a curved blade of reflected light.
		float taper = max(0.,1.-p.x*p.x);
		float gap = p.y-(taper*1.31-.69);
		float width = taper*shape.y*(1.+p.x*.60);
		d = min(width-abs(gap),taper);
		ink = mix(ink,vec3(1.),smoothstep(-.24,.32,gap/max(.01,width)));
	} else if (shape.x > 18.5) {
		// Two hard folds tapering to a very fine point.
		float x = UV.x;
		float bolt = mix(-.18,.52,min(1.,x/.39));
		bolt = mix(bolt,-.39,clamp((x-.39)/.097,.0,1.));
		bolt = mix(bolt,.29,clamp((x-.487)/.513,.0,1.));
		float edge = abs(p.y-bolt);
		float width = .12+.19*(1.-x);
		width *= smoothstep(.0,.13,x)*smoothstep(.0,.27,1.-x);
		d = width-edge;
		ink = mix(ink,vec3(1.,.99,.78),smoothstep(.19,.65,d/max(.01,width)));
	} else if (shape.x > 17.5) {
		float wedge = min(3.2*(1.+p.x),.55*(1.-p.x));
		d = wedge-abs(p.y-.12*p.x);
		ink = mix(ink,vec3(1.,.99,.72),smoothstep(.13,.42,d));
	} else if (shape.x > 16.5) {
		// Deep carmine keyline, hot centre and four needle tips.
		float core = max(abs(p.x),abs(p.y));
		float gap = min(abs(p.x),abs(p.y));
		float blade = .255*(1.-core)*(1.-core)+.049*(1.-core);
		d = min(.99-core,blade-gap);
		float edge = .015+.029*(1.-core);
		ink = mix(ink,vec3(1.,.995,.92),smoothstep(edge*.56,edge*1.18,d));
	} else if (shape.x > 15.5) {
		// The two broken crescents tighten towards the centre. Moving the
		// phase forward carries both highlights inward along the spiral.
		float t = shape.y;
		float angle = atan(p.y,p.x+.00001);
		float spin = shape.z+3.6*t+2.35*t*t;
		float twist = 2.*angle+spin+8.2*r;
		float curl = .5+.5*cos(twist);
		float arm = smoothstep(.80,.997,curl);
		float aa_r = clamp(fwidth(r)*.51,.009,.11);
		float rim = 1.-smoothstep(.024-aa_r,.039+aa_r,abs(r-.252));
		float centre = 1.-smoothstep(.21-aa_r,.26+aa_r,r);
		float skirt = (1.-smoothstep(.31,.98,r))*smoothstep(.15,.30,r);
		float light = arm*(.54+.46*cos(angle-spin*.39));
		vec3 glow = mix(ink,vec3(.96,.81,1.),max(light,rim*.92));
		ink = mix(glow,vec3(.069,.009,.133),centre);
		opacity *= max(max(.90*centre,.95*rim),skirt*(.19+.73*arm));
	} else if (shape.x > 14.5) {
		// Two filaments on one quad. Their separation, curvature and line
		// weight fall to zero at the exact point of suction (u = 1).
		float u = UV.x;
		float progress = shape.y;
		float coil = shape.z + u*3.55 - progress*2.15;
		float falloff = 1.-u;
		float curve = falloff*(.49+.74*u)*sin(coil);
		float curl = falloff*.39*cos(coil+.47);
		float lead = 1.-smoothstep(.0,.36,abs(u-progress));
		float pressure = (.041+.033*lead)*(.22+.78*falloff)*smoothstep(.0,.08,falloff);
		float gap = abs(p.y-curve);
		float gap2 = abs(p.y-curve-curl);
		float aa_line = clamp(fwidth(p.y)*.52,.009,.15);
		float main_line = 1.-smoothstep(pressure-aa_line,pressure+aa_line,gap);
		float fine = 1.-smoothstep(.45*pressure-aa_line,.45*pressure+aa_line,gap2);
		float halo = 1.-smoothstep(.0,.16*falloff+.044,gap);
		float head = 1.-smoothstep(progress+.16,progress+.48,u);
		float tail = smoothstep(progress-.74,progress-.13,u);
		float taper = smoothstep(.0,.14,u)*smoothstep(.0,.045,falloff);
		ink = mix(ink,vec3(.97,.79,1.),main_line*(.37+.61*lead));
		opacity *= taper*head*tail*max(main_line+.15*halo,.55*fine);
	} else if (shape.x > 13.5) {
		// Distance along the real trajectory is shared by adjacent quads,
		// so the crack stays anchored when the frame rate changes.
		float u = mix(shape.y,shape.z,UV.x);
		// Match both tapered rims continuously across the trail segments.
		p.y /= clamp(u/rift_reach,.0001,1.);
		float v = abs(p.y);
		opacity *= 1.-smoothstep(.993,1.,v);
		float noise = .017*sin(8.*u)+.011*sin(17.*u)+.007*sin(26.*u);
		float seam = abs(p.y+noise);
		float inner = 1.-smoothstep(core_width-.009,core_width+.009,v);
		float border = 1.-smoothstep(.009,.024,abs(v-core_width));
		float outer = smoothstep(.975,.992,v);
		float ember = 1.-smoothstep(.006,.021,seam);
		float split = 1.-smoothstep(.013,.077,seam);
		float feather = pow(max(.0,cos(5.1*u-2.6*v)),6.)*.14;
		ink = mix(vec3(.21,.035,.42),vec3(.53,.09,.94),inner);
		ink = mix(ink,vec3(.84,.46,1.),border);
		ink = mix(ink,vec3(.26,.015,.53),split);
		ink = mix(ink,vec3(1.,.89,1.),ember);
		opacity *= mix(shape.w,1.,UV.x)*max(max(.16+feather+.13*inner,.71*outer),max(.88*border,.96*split));
	} else if (shape.x > 12.5) {
		float curl = sin(p.x*9.+shape.y)*.085 + cos(p.y*11.+shape.y)*.074;
		opacity *= 1.-smoothstep(.04,.935,r+curl);
	} else if (shape.x > 4.5) {
		float cell = floor(shape.x + 0.5) - 5.0;
		vec2 origin = vec2(mod(cell,4.0),floor(cell/4.0));
		vec4 sprite = texture(icons,(origin+UV)*vec2(0.25,0.5));
		ink *= sprite.rgb;
		opacity *= sprite.a;
	}
	float aa = max(0.004, min(0.18, fwidth(d)*0.62));
	ALBEDO = ink;
	ALPHA = smoothstep(-aa,aa,d) * opacity;
}
"""

class Cue:
	var victim: int
	var kind: int
	var path: Array[Vector3] = []
	var stamps: Array[float] = []
	var anchor: Vector3
	var target: Vector3
	var pull_progress := -1.
	var pull_sample := 0.
	var who: int
	var skin: int
	var p: Vector3
	var dir: Vector3
	var extent := 0.0
	var value: int
	var strength := 0
	var ice_level := 1.
	var full_age := -1.
	var secondary := false
	var tint: Color
	var phase: float
	var age := 0.0
	var life: float

var local_id := -1
# Slots track ownership, even when several players choose the same face.
# Each cue snapshots its skin so a later lobby change can't recolour it.
var skins: Array[int] = [0, 1, 2, 3, 4, 5]
var _weight := 1.0
var _camera_position := Vector3.ZERO
var _demons: Dictionary[int, Cue] = {}
var _cues: Array[Cue] = []
var _batch := MultiMesh.new()
var _floor := ImmediateMesh.new()
var _used := 0
var _right := Vector3.RIGHT
var _up := Vector3.UP
var _eye := Vector3.BACK

var right: Vector3:
	get:
		return _right
var up: Vector3:
	get:
		return _up
var eye: Vector3:
	get:
		return _eye
var camera_position: Vector3:
	get:
		return _camera_position
var weight: float:
	get:
		return _weight
var floor_mesh: ImmediateMesh:
	get:
		return _floor


func has_active_cues() -> bool:
	return not _cues.is_empty()


func stamp(shape: int, p: Vector3, x: Vector3, y: Vector3, color: Color,
		alpha: float, width := 0.0, arc := 1.0, tail := 1.0) -> void:
	_stamp(shape, p, x, y, color, alpha, width, arc, tail)


func draw_ring(at: Vector3, radius: float, color: Color, width: float, alpha: float) -> void:
	_ring(at, radius, color, width, alpha)


func draw_radius(at: Vector3, radius: float, color: Color, fade: float,
		forward: Vector3 = Vector3.FORWARD, half_angle: float = PI) -> void:
	_radius(at, radius, color, fade, forward, half_angle)


func _ready() -> void:
	var sheet := QuadMesh.new()
	sheet.size = Vector2(2,2)
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = INK
	mat.set_shader_parameter("icons", Skills.atlas())
	mat.set_shader_parameter("core_width", Rules.DEVIL_CORE/Rules.DEVIL_WIDTH)
	mat.set_shader_parameter("rift_reach", Rules.SKILL_RANGES[1])
	sheet.material = mat
	_batch.transform_format = MultiMesh.TRANSFORM_3D
	_batch.use_colors = true
	_batch.use_custom_data = true
	_batch.mesh = sheet
	_batch.instance_count = CAP
	_batch.visible_instance_count = 0
	_batch.custom_aabb = AABB(Vector3(-25,-8,-25),Vector3(50,24,50))
	var particles := MultiMeshInstance3D.new()
	particles.multimesh = _batch
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(particles)
	var ribbon := MeshInstance3D.new()
	ribbon.mesh = _floor
	ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ribbon_mat := StandardMaterial3D.new()
	ribbon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ribbon_mat.vertex_color_use_as_albedo = true
	ribbon_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ribbon_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ribbon.material_override = ribbon_mat
	add_child(ribbon)
	set_process(false)
	if OS.has_feature("web"):
		_warm_ink()


func _warm_ink() -> void:
	# WebGL compiles the impact program on its first draw. Submit a tiny
	# transparent quad after initial scene setup, before the first hit.
	await RenderingServer.frame_post_draw
	if not _cues.is_empty(): return
	_batch.set_instance_transform(0,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*.01),Vector3.UP))
	_batch.set_instance_color(0,Color.TRANSPARENT)
	_batch.set_instance_custom_data(0,Color(FLASH,0.,0.,0.))
	_batch.visible_instance_count = 1
	await RenderingServer.frame_post_draw
	if _cues.is_empty():
		_batch.visible_instance_count = 0


func clear_all() -> void:
	_cues.clear()
	_demons.clear()
	_batch.visible_instance_count = 0
	_floor.clear_surfaces()
	set_process(false)


func finish_sweep(caster:int) -> void:
	# The director has already drawn the impact and its aftermath. Keep
	# unrelated effects but don't start that same blast again on return.
	for i in range(_cues.size()-1,-1,-1):
		var cue:=_cues[i]
		if cue.who==caster and cue.kind in [Rules.SPECIAL,Rules.WINDUP,Rules.HIT,Rules.PIERCE,Rules.ICE_FORM,Rules.TOXIN]:
			_cues.remove_at(i)
	_demons.erase(caster)
	_batch.visible_instance_count=0
	_floor.clear_surfaces()

func demon_step(id: int, p: Vector3, heading: Vector3) -> void:
	var demon: Cue = _demons.get(id)
	if not demon:
		return
	var at := p + Vector3.UP
	var path := demon.path
	if path.size()==1 and heading.length_squared()>.01:
		demon.dir = heading.normalized()
	var diff: Vector3 = at - path.back()
	if diff.dot(demon.dir) <= .0001 or diff.length_squared() > 49.0:
		return
	# Follow the rendered tip even between physics ticks. Merge only the
	# newest short segment so a high refresh rate never inflates the batch.
	if path.size()>1 and path[-1].distance_squared_to(path[-2])<.075:
		path[-1] = at
		demon.stamps[-1] = demon.age
	else:
		path.append(at)
		demon.stamps.append(demon.age)


func demon_target(id: int, p: Vector3, sink: Vector3 = Vector3.INF, progress: float = -1.) -> void:
	# The last grab owns the victim even when another rift is still fading.
	for i in range(_cues.size()-1,-1,-1):
		var c := _cues[i]
		if c.kind == Rules.PIERCE and c.victim == id:
			c.target = p + Vector3.UP
			if sink.is_finite():
				c.anchor = sink + Vector3.UP
			if progress >= 0.:
				c.pull_progress = clampf(progress,0.,1.)
				c.pull_sample = c.age
				# Contact hitstop can delay the body's first movement.
				if c.pull_progress < 1.:
					var remaining := (1.-c.pull_progress)*Rules.DEVIL_RUN+.045
					c.life = minf(Rules.DEVIL_RUN+.22,maxf(c.life,c.age+remaining))
			return


func follow_cast(f:Rules.Fighter,at:Vector3) -> void:
	for cue in _cues:
		if cue.kind==Rules.WINDUP and cue.who==f.id and cue.skin==f.skin:
			if not f.cast_pending:
				# Input cancellation has no release effect. On guests the cue
				# can precede the first charging snapshot by a few frames.
				if cue.age>.1 or (cue.skin==3 and cue.ice_level>0.):
					cue.life=0.
				continue
			cue.p=at+Vector3.UP
			cue.dir=Rules.skill_axis(f)
			if f.skin==3:
				# The simulation stops its clock at full charge. Keep the
				# visual hold alive and run the one-shot pulse independently.
				cue.age=0.
				cue.ice_level=clampf(f.ice_charge/Rules.ICE_CHARGE_FULL,0.,1.)
				if cue.full_age<0. and f.ice_charge>=Rules.ICE_CHARGE_FULL-.00001:
					cue.full_age=0.

func burst(kind: int, at: Vector3, who: int, value: int, facing: Vector3, victim: int = -1, strength: int = 0) -> void:
	var ice_level:=1.
	if kind in [Rules.SPECIAL,Rules.FROST_FAN,Rules.SKILL_RESULT]:
		for prev in _cues:
			if prev.who==who and prev.kind==Rules.WINDUP:
				if prev.skin==3 and prev.life>0.:
					ice_level=prev.ice_level
				prev.life = 0.
	if kind == Rules.SWING or kind == Rules.SKILL_RESULT:
		return
	if local_id >= 0 and who != local_id and kind in [Rules.STEP, Rules.RUSH, Rules.TAKE, Rules.REVIVE, Rules.LUNGE]:
		return
	var skin := skins[who] if who >= 0 and who < skins.size() else -1
	if kind == Rules.WINDUP or kind == Rules.SPECIAL:
		if skin < 0 or skin >= Skills.DURATION.size():
			return
	elif kind == Rules.PIERCE or kind == Rules.HIT:
		# Network order may reverse the paired blade and damage notices.
		for prev in _cues:
			if prev.who != who or prev.age > .08:
				continue
			if (prev.victim != victim or victim < 0) and prev.p.distance_squared_to(at) > .09:
				continue
			if kind == Rules.PIERCE and value > 0 and prev.kind == Rules.HIT:
				prev.life = 0.
			elif kind == Rules.HIT and prev.kind == Rules.PIERCE and prev.value > 0:
				return
	elif kind>=Rules.ICE_GRAB and kind<=Rules.ICE_FORM:
		if local_id>=0 and kind==Rules.TOXIN and local_id!=who and local_id!=victim:
			return
	elif kind < 0 or kind >= LIFE.size():
		return
	var c := Cue.new()
	c.kind = kind
	c.victim = victim
	c.who = who
	c.skin = skin
	c.p = at
	c.dir = facing.normalized() if kind in [Rules.SPECIAL,Rules.WINDUP,Rules.FROST_FAN] else Rules.flat(facing).normalized()
	if c.dir.is_zero_approx():
		c.dir = Vector3.FORWARD
	c.value = value
	c.tint = Faces.tint(skin)
	c.phase = who * 2.4 + at.x * 0.95 + at.z * 0.74
	if kind == Rules.SPECIAL:
		c.life = Skills.DURATION[skin]
		if skin==3: c.ice_level=ice_level
		if skin == 1:
			_demons[who] = c
			c.path.append(at)
			c.stamps.append(0.)
		c.extent = Rules.special_length(at,c.dir,skin)
	elif kind == Rules.WINDUP:
		c.life = Rules.ICE_CHARGE_FULL if skin==3 else Rules.CAST_DELAY[skin]
		if skin==3: c.ice_level=0.
	elif kind == Rules.FROST_FAN:
		c.life = .47
	elif kind == Rules.PIERCE:
		c.life = Rules.DEVIL_RUN+.09
		c.target = at
		c.anchor = at
		var demon: Cue = _demons.get(who)
		if demon:
			c.anchor = demon.p+demon.dir*(at-demon.p).dot(demon.dir)
	elif kind == Rules.HIT:
		c.strength = clampi(strength,1,3) if strength>0 else (2 if value>=24 else 1)
		c.life = [.0,.264,.376,.44][c.strength]
		# Multiple bodies struck together share one full-strength discharge.
		for prev in _cues:
			if prev.who==who and prev.kind==Rules.HIT and prev.age<.056 and prev.life>0 and not prev.secondary:
				var current_priority := c.strength+(4 if local_id>=0 and victim==local_id else 0)
				var previous_priority := prev.strength+(4 if local_id>=0 and prev.victim==local_id else 0)
				c.secondary = current_priority<=previous_priority
				prev.secondary = not c.secondary
				break
		var foot := at+c.dir*.53
		foot.y = Rules.Cover.floor_at(foot,at.y-.25)
		c.anchor = foot+Vector3.UP*.09
	elif kind>=Rules.ICE_GRAB:
		c.life = ELEMENT_LIFE[kind-Rules.ICE_GRAB]
	else:
		c.life = LIFE[kind]
	if _cues.size() == 48:
		var oldest: Cue = _cues.pop_front()
		if oldest == _demons.get(oldest.who):
			_demons.erase(oldest.who)
	_cues.append(c)
	set_process(true)


func _process(delta: float) -> void:
	if _cues.is_empty():
		return
	_used = 0
	if _floor.get_surface_count() > 0:
		_floor.clear_surfaces()
	var camera := get_viewport().get_camera_3d()
	if camera:
		var axes := camera.global_basis
		_camera_position = camera.global_position
		_right = axes.x
		_up = axes.y
		_eye = axes.z
	for i in range(_cues.size()-1,-1,-1):
		var c := _cues[i]
		if c.age >= c.life:
			if c == _demons.get(c.who):
				_demons.erase(c.who)
			_cues.remove_at(i)
			continue
		_weight = 1.
		if camera:
			var at := c.path[-1] if not c.path.is_empty() else c.p
			var dist := camera.global_position.distance_to(at)
			_weight = smoothstep(1.8,3.8,dist)
			if c.skin==3 and c.kind in [Rules.WINDUP, Rules.SPECIAL]:
				# The shoulder camera sits closer than the standard impact
				# fade. The beam itself also fades when the camera is inside.
				_weight=smoothstep(.55,2.35,dist)
				if c.kind==Rules.WINDUP and c.who==local_id:
					_weight*=.85
			if local_id >= 0 and c.who != local_id and c.victim != local_id:
				# The far end can pass right by the defender even when the
				# caster is on the other shore. Cull against the actual beam.
				if c.kind==Rules.SPECIAL and c.skin==3:
					var along:=clampf((camera.global_position-at).dot(c.dir),0.,Rules.ICE_BEAM_RANGE)
					dist=camera.global_position.distance_to(at+c.dir*along)
				var danger := c.kind in [Rules.BOOM,Rules.SPECIAL,Rules.WINDUP,Rules.SLAM]
				_weight *= .78*(1.-smoothstep(10.,17.,dist)) if danger else .46*(1.-smoothstep(8.,12.,dist))
		if _weight > .04:
			_draw_cue(c, c.age / c.life)
		if c.full_age>=0.: c.full_age+=delta
		c.age += delta
	_batch.visible_instance_count = _used
	if _cues.is_empty():
		set_process(false)


func _stamp(shape: int, p: Vector3, x: Vector3, y: Vector3, color: Color,
		alpha: float, width := 0.0, arc := 1.0, tail := 1.0) -> void:
	alpha *= _weight
	if _used >= CAP or alpha < 0.01:
		return
	var normal := x.cross(y)
	if normal.length_squared() < 0.00000001:
		return
	_batch.set_instance_transform(_used, Transform3D(Basis(x, y, normal.normalized()), p))
	_batch.set_instance_color(_used, Color(color, alpha))
	_batch.set_instance_custom_data(_used, Color(shape, width, arc, tail))
	_used += 1


func _ring(at: Vector3, radius: float, color: Color, width: float, alpha: float) -> void:
	_stamp(ARC, at, Vector3.RIGHT * radius, Vector3.BACK * radius, color, alpha, width)


func _radius(at: Vector3, radius: float, color: Color, fade: float,
		forward: Vector3 = Vector3.FORWARD, half_angle: float = PI) -> void:
	fade *= _weight
	if fade < .09:
		return
	_floor.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var segments := ceili(48.0*half_angle/PI)
	for i in segments + 1:
		var angle := (2.0 * i / segments - 1.0) * half_angle
		var ray := forward.rotated(Vector3.UP,angle)
		var p := at + ray * radius
		p.y = maxf(at.y - 0.8, Terrain.height_at(p.x,p.z)) + 0.095
		_floor.surface_set_color(Color(WHITE,fade))
		_floor.surface_add_vertex(p)
		_floor.surface_set_color(Color(color,fade*0.75))
		_floor.surface_add_vertex(p - ray * (0.07 + 0.18 * fade) + Vector3.UP*0.06)
	_floor.surface_end()


func _contact(p: Vector3, t: float, span: float, hue: Color, phase: float, heavy: bool) -> void:
	# Start at the contact frame rather than growing in from zero. Stay in
	# front of the impacted sphere; the brief core gives way to flying sparks.
	var k := 1.0 - t
	var speed := 1.0 - k*k*k*k
	var core := span * (1.0 + 0.27*speed)
	var turn := sin(phase)*0.47
	var x := _right*cos(turn) + _up*sin(turn)
	var y := _eye.cross(x)
	if _weight > .55 and span > .5:
		# A short pressure jet separates into mist behind the spark tips.
		for i in 4 if heavy else 2:
			var angle := phase + PI*i + .78*(i/2.)
			var dir := _right*cos(angle)+_up*sin(angle)
			var place := p + dir*span*(.32+speed*.65) + _up*(.20*t)
			var size := span*(.17+speed*.32)
			_stamp(MIST,place,dir*size,_eye.cross(dir)*size*.53,WHITE,.53*k*k,phase+t*.85+i)
	_stamp(FLASH,p,x*core,y*core,hue,1.0-smoothstep(0.07,0.43,t))
	if heavy:
		var radius := span*(0.52+0.67*speed)
		_stamp(ARC,p,_right*radius,_up*radius,WHITE,k*k,0.037*k)
	var count := 4 if _weight < .5 else (8 if heavy else 6)
	for i in count:
		var a := TAU*i/count + phase
		var ray := _right*cos(a) + _up*sin(a)
		var d := span*(0.57 + speed*(0.55+0.37*sin(i*2.91+phase)))
		var at := p + ray*d - _up*(t*t*0.54)
		var size := span*(0.07+0.33*k*k)
		if i%4==0:
			_stamp(TWINKLE,at,_right*size,_up*size*1.21,WHITE,k)
		else:
			_stamp(LINE,at,ray*size,_eye.cross(ray)*size*0.29,hue if i%2 else WHITE,k)


func _ground_burst(at: Vector3, t: float, span: float, hue: Color, phase: float, cracks: bool) -> void:
	# Keep the pressure wave on the actual support surface. Don't project
	# aerial hits onto an unrelated part of the floor below the fighters.
	var q := 1.-pow(1.-t,4.)
	var fade := 1.-smoothstep(.32,1.,t)
	var radius := span*(.21+.89*q)
	var x := Vector3.RIGHT*radius
	var z := Vector3.BACK*radius
	if cracks:
		var rays := 9
		for i in rays:
			var a := phase+TAU*i/rays+.16*sin(i*8.17)
			var ray := Vector3(cos(a),0,sin(a))
			var dist := radius*(.31+.13*cos(phase+i*1.73))
			var center := at+ray*(.17+dist)
			center.y = Rules.Cover.floor_at(center,at.y+.28)+.075
			if absf(center.y-at.y)>.30:
				continue
			_stamp(SCAR,center,ray*dist,ray.cross(Vector3.UP)*.29*span,hue,fade,i*1.83)
	_stamp(PRESSURE,at,x,z,hue,fade,phase+q*.83,.101-.059*q)
	_ring(at+Vector3.UP*.025,radius*.70,WHITE,.031*(1.-t),fade*.72)


func _scatter(p: Vector3, axis: Vector3, span: float, hue: Color, t: float, phase: float, heavy: bool, compact: bool) -> void:
	var across := _eye.cross(axis)
	var count := 6 if compact else (21 if heavy else 12)
	for i in count:
		# Independent firing times make a short fountain of shrapnel.
		var variation := .5+.5*sin(phase+2.71*i)
		var delay := .16*variation if i%2==0 else .015
		var u := clampf((t-delay)/(1.-delay),0.,1.)
		var alpha := smoothstep(.0,.065,u)*(1.-smoothstep(.49,.99,u))
		if alpha<.01:
			continue
		var spin := TAU*i/count+.19*sin(i*2.1+phase)+phase*.31
		var ray := axis*cos(spin)+across*sin(spin)
		var travel := (1.-pow(1.-u,3.))*(1.14+.89*variation)
		var pos := p+ray*span*(.20+travel)+axis*span*travel*.25-_up*(u*u*.71)
		var size := span*(.25+.46*variation)*(1.-u)*(1.-u*.75)
		var tint := hue if i%3==1 else (GOLD if i%2 else Color("#ff6021"))
		if i%4==0 and not compact:
			var a := phase+i*1.82+u*6.
			var twist := _right*cos(a)+_up*sin(a)
			_stamp(CINDER,pos,twist*size*.48,_eye.cross(twist)*size*.32,tint,alpha)
		else:
			_stamp(SPLINTER,pos,ray*size,_eye.cross(ray)*size*(.17+.12*variation),tint,alpha)
		if compact:
			continue
		if i%3==0:
			var flare := .21*sin(PI*u)*span*(.58+variation)
			_stamp(TWINKLE,pos+ray*.13,_right*flare,_up*flare*1.49,WHITE,alpha)
		if i%2 and heavy:
			var side := _eye.cross(ray)
			var off := pos+side*(.09+.19*u)+ray*(.17+.45*u)
			_stamp(LINE,off,ray*size*.77,side*size*.063,WHITE,alpha*.86)


func _strike(c: Cue, t: float) -> void:
	var heavy := c.strength>=2
	var fatal := c.strength==3
	var compact := c.secondary or _weight<.55
	var sight := _camera_position-c.p
	var distance := sight.length()
	var span := (1.31 if fatal else (1.08 if heavy else .825))*(.62 if compact else 1.)
	span *= lerpf(.76,1.,smoothstep(3.,6.3,distance))
	var tint := c.tint.lerp(WHITE,.16)
	var red := Color("#fc3035") if not fatal else Color("#ff1745")
	var edge := Color("#331133") if fatal else Color("#bf172e")
	# A lens-facing contact sheet on the visible cheek keeps the flash in
	# front of the punch without drawing over a nearer fighter or wall.
	var p := c.p+sight.normalized()*minf(.87,distance*.175)
	var axis := c.dir-_eye*c.dir.dot(_eye)
	if axis.length_squared()<.03:
		axis = _up
	else:
		axis = axis.normalized()
	var across := _eye.cross(axis)
	var go := 1.-pow(1.-t,4.)
	var impulse := 1.-smoothstep(.13,.40,t)
	var fade := 1.-smoothstep(.29,.84,t)
	var peak := .78+.22*sin(PI*minf(1.,t*2.2))
	var center := p+axis*span*.18*go
	if not compact:
		if absf(c.anchor.y-c.p.y+.9)<.42:
			_ground_burst(c.anchor,t,span*1.79,red if heavy else GOLD,c.phase,heavy)
		var size := span*(.83+.84*go)
		_stamp(HALATION,p,_right*size*1.42,_up*size,tint,impulse*.76)
		# Broken rings sweep past the opening bloom, then peel apart.
		var ring := span*(.39+1.14*go)
		_stamp(PRESSURE,center,across*ring,axis*ring*.94,tint,fade*.9,c.phase+1.51*go,.098-.048*t)
		if heavy:
			var outer := ring*1.26
			_stamp(PRESSURE,center,across*outer,axis*outer*.72,WHITE,fade*.77,-c.phase-go,.046)
			for i in 4:
				var a := c.phase + i*PI*.5
				var dir := _right*cos(a)+_up*sin(a)
				var width := span*(.21+.22*go)
				var point := center+dir*ring*.78
				_stamp(MIST,point,dir*width,_eye.cross(dir)*width*.57,WHITE,fade*.58,c.phase+i+t)
		if t>.038:
			var turn := -.58+go*1.14
			var sweep := axis*cos(turn)+across*sin(turn)
			var length := span*(.73+.61*go)
			var tail := _eye.cross(sweep)
			var sweep_at := center+sweep*span*(.23+.33*go)
			_stamp(SCYTHE,sweep_at,tail*length,sweep*length*.51,tint if heavy else GOLD,fade,.34*(1.-t)+.03)
			_stamp(SCYTHE,sweep_at+sweep*.12,tail*length*.97,sweep*length*.52,WHITE,fade,.081*(1.-t))
			if heavy:
				_stamp(SCYTHE,center+sweep*.16,-tail*length*.86,-sweep*length*.35,GOLD,fade,.225*(1.-t))
		if heavy and t<.59:
			var flash := 1.-smoothstep(.28,.59,t)
			for i in (4 if fatal else 2):
				var angle := (i%2)*PI+.25*sin(c.phase*2.)+(1.48 if i>1 else 0.)
				var ray := across*cos(angle)+axis*sin(angle)
				var normal := _eye.cross(ray)
				var length := span*(.51+.48*go)*(.74 if i>1 else 1.)
				var origin := center+ray*(length+.15)
				_stamp(VOLT,origin,ray*length,normal*length*.45,edge,flash)
				_stamp(VOLT,origin+normal*.035,ray*length*.96,normal*length*.37,red,flash*.89)
	_scatter(center,axis,span,tint,t,c.phase,heavy,compact)
	# Stagger a sharp white contact and a hollow, expanding second burst.
	if t<.48:
		var outer := span*(.82+.46*go)
		var blast := 1.-smoothstep(.18,.44,t)
		_stamp(BURST,p,across*outer*1.23,axis*outer,red,blast,c.phase,.51*smoothstep(.10,.50,t))
	if impulse>.01:
		var roll := .27*sin(c.phase*1.7)
		var x := _right*cos(roll)+_up*sin(roll)
		var y := _eye.cross(x)
		var size := span*peak
		_stamp(HALATION,p,x*size*2.18,y*size*.46,GOLD,impulse*.93)
		_stamp(HITSTAR,p,x*size*1.54,y*size*1.02,edge,impulse)
		_stamp(TWINKLE,p,x*size*1.03,y*size*.55,WHITE,impulse)


func _element(c: Cue, t: float) -> void:
	var fade := 1.-smoothstep(.29,1.,t)
	var go := 1.-pow(1.-t,3.)
	var p := c.p
	if c.kind==Rules.TOXIN:
		# Each damage tick ripples around the affected body at its own height.
		var green := Color("#beff45")
		var ring := .57+.42*go
		_stamp(PRESSURE,p-Vector3.UP*(.63-t*.66),Vector3.RIGHT*ring,Vector3.BACK*ring,green,fade,c.phase+2.*t,.083)
		for i in 6:
			var a := i*2.4+c.phase+go
			var rise := t*(.82+.21*(i%3))
			var point := p+Vector3(cos(a)*.87,rise-.61+.15*(i%3),sin(a)*.87)
			var size := (.08+.06*(i%3))*(1.-t*.61)
			_stamp(Skills.BUBBLE,point,_right*size,_up*size,WHITE,fade)
			if i%2==0:
				_stamp(MIST,point,_right*size*1.6,_up*size*1.97,green,.41*fade,a)
		return
	if c.kind==Rules.ICE_THROW or c.kind==Rules.ICE_GRAB:
		var launch := c.kind==Rules.ICE_THROW
		var axis := c.dir if launch else Vector3.UP
		var side := axis.cross(_eye).normalized()
		if side.length_squared()<.001:
			side = _right
		var across := side.cross(axis)
		for i in 2:
			var r := .73+go*(.68-.27*i)
			_stamp(HEX,p+axis*(go*.61+i*.25),side*r,across*r,FROST,fade,.055-.016*i)
		for i in 8:
			var a := i*TAU/8+c.phase
			var off := (side*cos(a)+across*sin(a))*(.87+.33*go)
			var point := p+axis*go*(1.05+.43*(i%3))+off
			_stamp(SPLINTER,point,axis*(.23+.52*fade),_eye.cross(axis)*.061,FROST,fade)
		return
	var split := c.kind==Rules.ICE_BREAK
	var span := .79+go*(1.09 if split else .58)
	var arc := c.phase+t*.52
	var dir := _right*cos(arc)+_up*sin(arc)
	_stamp(HEX,p,dir*span,_eye.cross(dir)*span,FROST,.84*fade,.043)
	if not split:
		var r := 1.46*go
		_stamp(HEX,p-Vector3.UP*.83,Vector3.RIGHT*r,Vector3.BACK*r,FROST,fade,.065)
	else:
		_stamp(HALATION,p,_right*1.91,_up*1.2,FROST,fade)
	for i in 12 if split else 8:
		var a := i*2.39996+c.phase
		var ray := _right*cos(a)+_up*sin(a)
		var size := .11+.13*(.5+.5*sin(2.8*i))
		var pos := p+ray*(span+.26*sin(i*1.21))-_up*(.49*t*t)
		var side := _eye.cross(ray)
		if i%3==0:
			_stamp(Skills.FLAKE,pos,ray*size,side*size,WHITE,fade)
		else:
			_stamp(SPLINTER,pos,ray*size*1.65,side*size*.40,FROST,fade)
			_stamp(TWINKLE,pos+side*.09,_right*size*.61,_up*size,WHITE,fade)


func _draw_cue(c: Cue, t: float) -> void:
	var k := 1.0 - t
	var go := 1.0 - k*k
	var p := c.p
	var side := Vector3(c.dir.z,0,-c.dir.x)
	match c.kind:
		Rules.ICE_GRAB, Rules.ICE_THROW, Rules.ICE_BREAK, Rules.TOXIN, Rules.ICE_FORM:
			_element(c,t)
		Rules.SPECIAL:
			if c.skin == 1:
				Skills.trail(self,c)
			else:
				Skills.draw(self,c.skin,p,c.dir,c.extent,t,c.ice_level)
		Rules.WINDUP:
			Skills.windup(self,c.skin,p,c.dir,c.ice_level if c.skin==3 else t,c.full_age)
		Rules.FROST_FAN:
			Skills.frost_fan(self,p,c.dir,t)
		Rules.PIERCE:
			Skills.pull(self,c,t)
			if c.value > 0 and c.age < .165:
				Skills.slice(self,p+_eye*.66,c.age/.165,c.phase)
		Rules.HIT:
			_strike(c,t)
		Rules.CLASH:
			var heavy := c.value >= 24
			var hue := Color("#ff4d16") if heavy else GOLD
			var span := (.86 if heavy else .62) * (.66 if _weight < .5 else 1.)
			if c.value == 7:
				hue = Color("#bfff52")
				span = 0.47
			_contact(p+_eye*0.72,t,span,hue,c.phase,heavy)
		Rules.BOOM:
			_radius(p - Vector3.UP*0.60, lerpf(0.70,Rules.BLAST_RADIUS,minf(1.0,go*1.6)), Color("#ff6121"), k)
			_ground_burst(p-Vector3.UP*.49,t,Rules.BLAST_RADIUS*.88,Color("#fa6020"),c.phase,true)
			var blast := (1.10+1.32*go)
			_stamp(HALATION,p,_right*blast*1.53,_up*blast,GOLD,k)
			_stamp(BURST,p,_right*blast,_up*blast,Color("#ff5823"),k,c.phase,go*.73)
			_scatter(p,_up,1.31,GOLD,t,c.phase,true,_weight<.48)
			for i in 8:
				var a := TAU*i/8.+c.phase
				var jet := (_right*cos(a)+_up*sin(a))
				var point := p+jet*blast*.71+_up*go*.27
				_stamp(FLARE,point,jet*(.92-.56*t),_eye.cross(jet)*.41,Color("#fb3a05"),k,k*12.+i)
			_contact(p+_eye*0.45,t,1.18,Color("#ff6121"),c.phase,true)
		Rules.THROW:
			# Lift through a pair of crescents along the enemy's flight.
			for handed: int in [-1,1]:
				var arc_pos := p + c.dir*(0.30+go*1.15) + Vector3.UP*go*0.64
				var lateral := (side*handed*0.86+c.dir*0.48).normalized()
				var turn := 0.18+go*1.04
				var up := Vector3.UP*cos(turn)-lateral*sin(turn)
				var outward := lateral*cos(turn)+Vector3.UP*sin(turn)
				_stamp(ARC,arc_pos,up*1.36,outward*1.44,GOLD,k,0.077,0.36)
			for i in 6:
				var pos := p + side*(i-2.5)*0.38 + c.dir*go*1.6
				pos.y += go*(1.55+0.24*(i%3))
				_stamp(LINE,pos,Vector3.UP*0.53,_right*0.073,WHITE,k)
		Rules.SLAM:
			var radius := lerpf(0.7,Rules.SLAM_RADIUS,minf(1.0,go*1.72))
			var amber := Color("#ff8620")
			_radius(p,radius,amber,k)
			_ground_burst(p+Vector3.UP*.11,t,Rules.SLAM_RADIUS*.90,amber,c.phase,true)
			_stamp(HALATION,p+_up*.18,_right*2.87,_up*.76,GOLD,k)
			_ring(p+Vector3.UP*0.17,radius*0.88,GOLD,0.081*k,k)
			for i in 14:
				var ray := Vector3.BACK.rotated(Vector3.UP,i*TAU/14.0)
				var pos := p + ray*radius*(0.61+0.22*sin(i*2.2))
				pos.y += 0.21 + (1.02+0.27*(i%3))*sin(PI*t)
				var slash := (ray + Vector3.UP*(1.6-2.8*t)).normalized()
				_stamp(SPLINTER,pos,slash*(0.12+0.66*k),_eye.cross(slash)*0.18,WHITE if i%2 else amber,k)
				if i%2==0:
					_stamp(CINDER,pos+_up*.32,ray*.17,_up*.17,Color("#b26439"),k)
		Rules.REFLECT:
			_contact(p+_eye*0.28,t,1.10,Color("#50f9e8"),c.phase,true)
			for i in 3:
				var at := p+c.dir*(go*1.72+i*0.31)
				var radius := 0.65-i*0.11
				_stamp(ARC,at,side*radius,Vector3.UP*radius,FROST,k,0.083)
		Rules.LUNGE:
			for i in 3:
				var offset := side*(0.78+0.19*(i%3))*(1.0 if i%2 else -1.0)
				offset += Vector3.UP*(0.68-0.52*(i%3))
				var start := p + offset*1.30 + c.dir*(-0.64+go*1.14)
				var end := p + offset*0.63 + c.dir*(2.28+go*0.65)
				var ray := (end-start)*0.5
				_stamp(LINE,start+ray,ray,_eye.cross(ray).normalized()*0.052,WHITE if i%3==1 else c.tint,k)
		Rules.STEP:
			var air := c.value == 0
			_ring(p + Vector3.UP*0.09, 0.33 + go*0.91, FROST if air else WHITE, 0.08, k)
			if air:
				_ring(p-Vector3.UP*t*0.52, 0.30+go*0.60, WHITE, 0.085, k)
		Rules.PAD:
			_ring(p + Vector3.UP*0.23, 1.0 + go*0.94, GOLD, 0.079, k)
			_ring(p + Vector3.UP*(0.25 + t*2.9), 0.66 + go*0.57, FROST, 0.071, k)
			for i in 7:
				var a := i*TAU/7.0
				var pos := p + Vector3(cos(a), 0.57 + t*(3.2 + 0.36*i), sin(a))
				_stamp(LINE,pos,Vector3.UP*(0.28 + 0.52*k),_right*0.071,WHITE if i%2 else FROST,k)
		Rules.RUSH:
			p.y += 0.76
			var length := 0.12 + sin(t*PI) * 1.32
			var across := _eye.cross(c.dir).normalized()
			for i in 3:
				var pos := p + c.dir * (2.64*t + 0.17*i)
				pos += side * (i-2) * 0.31 + Vector3.UP*sin(2.51*i)*0.40
				_stamp(LINE, pos, c.dir * length, across*0.056, WHITE if i%2 else c.tint, k)
			
		Rules.TAKE, Rules.REVIVE:
			var hue: Color = c.tint if c.kind == Rules.REVIVE else POP[clampi(c.value,0,3)]
			if c.kind == Rules.REVIVE:
				p.y += 0.11 + 1.52*go
			_ring(p, 0.48+0.86*go, hue, 0.09, k)
			for i in 6:
				var a := c.phase + TAU*i/6 + t*1.05
				var pos := p + Vector3(cos(a), go*(1.2+i%2), sin(a))*(0.75+0.31*go)
				var size := (0.23 + sin(PI*t)*0.17) * k
				_stamp(TWINKLE, pos, _right*size, _up*size*1.4, hue if i%2 else WHITE, k)
		Rules.USE_ITEM:
			var hue: Color = POP[clampi(c.value,0,3)]
			for i in 7:
				var a := i*TAU/7.0 + c.phase
				var ray := Vector3(cos(a),0.0,sin(a))
				var pos := p + ray*(0.82 + go*0.65) + Vector3.UP * (t*1.9 + 0.36*sin(2.4*i))
				if c.value == Rules.HEART:
					_stamp(STRIP,pos,_right*0.13,_up*0.046,hue,k)
					_stamp(STRIP,pos,_right*0.046,_up*0.13,hue,k)
				else:
					_stamp(TWINKLE,pos,_right*0.18,_up*0.42,hue,k)
		Rules.KNOCKOUT:
			_ring(p, 0.60+2.56*go, c.tint, 0.08, k*k)
			for i in 12:
				var a := c.phase + i*2.4
				var point := p + Vector3(cos(a),0,sin(a)) * (0.13+go*(1.39+0.39*(i%4)))
				point.y += t*(7.1+0.75*(i%5)) - 9.8*t*t
				var turn := a + t*(7.0+i%6)
				var x := _right*cos(turn) + _up*sin(turn)
				_stamp(STRIP, point, x * 0.108, _eye.cross(x) * (0.028+0.028*absf(cos(turn))), PAPER[i%PAPER.size()], minf(1.0,k*2.6))

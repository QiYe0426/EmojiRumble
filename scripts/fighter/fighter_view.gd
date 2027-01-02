extends Node3D
## All positions are relative to the fighter's feet. Only the combat simulation
## moves the root. The rig's local +Z is the fighter's exact attack direction.

const Terrain = preload("res://scripts/sim/island_geo.gd")
const Rules = preload("res://scripts/sim/match.gd")
const Visuals = preload("res://scripts/fighter/hero_visual_registry.gd")
const FighterMotion = preload("res://scripts/fighter/fighter_motion.gd")
const PoseInput = preload("res://scripts/fighter/pose_input.gd")
const StrikePose = preload("res://scripts/fighter/strike_pose.gd")
const SkillPose = preload("res://scripts/fighter/skill_pose.gd")
const SkillReaction = preload("res://scripts/fighter/skill_reaction.gd")
const CombatSignals = preload("res://scripts/fighter/combat_signals.gd")
const DevilEcho = preload("res://scripts/fighter/devil_echo.gd")
var _signals: CombatSignals
var stroke := StrikePose.new()
var _dive_age := 0.0
var wall_stun := 0.0
var bolt := 0.0
var uses_charge_view := false
var paralysis := 0.0
var _shock_glow := 0.0
var _armor := 0.0
var _invulnerable := 0.0
var _skill_highlight := false
var _held_pose := false
var _ice_frame := false
var _reacted := false
var _thaw:SkillReaction.Thaw
var _foot_planted := false
var _wall_cue: MeshInstance3D

# Per-frame scratchpad shared across pose sub-methods (allocated once per actor).
class PoseState:
	var dt: float = 0.0
	var render_dt: float = -1.0
	var real_dt: float = 0.0
	var armor: float = 0.0
	var shock: float = 0.0
	var strike: float = 0.0
	var charging: bool = false
	var draw_hand: int = 1
	var pull: float = 0.0
	var twist: float = 0.0
	var suction: float = 0.0
	var crush: float = 0.0
	var launch: float = 0.0
	var rebound: float = 0.0
	var ripple: float = 0.0
	var flail: float = 0.0
	var kick: float = 0.0
	var jolt: float = 0.0
	var phase: float = 0.0
	var wobble: float = 0.0
	var spring: float = 0.0
	var recoil_z: float = 0.0
	var squeeze: float = 0.0
	var ready_dive: float = 0.0
	var dive: float = 0.0
	var hit_axis: Vector3 = Vector3.FORWARD
	var broadside: float = 0.0
	var squint: float = 0.0
	var flash: float = 0.0
	var walk: float = 0.0
	var swing: float = 0.0
	var bob: float = 0.0
	var press: float = 0.0
	var travel: Vector3 = Vector3.BACK
	var tug: Vector3 = Vector3.ZERO
	var arc_lift: float = 0.0
	var curl: float = 0.0
	var pinch: float = 0.0
	var recoil_arc: float = 0.0
	var slope: Vector3 = Vector3.ZERO

var _frame := PoseState.new()

# The back of a slightly enlarged sphere is depth-tested behind the
# opaque fighter. Only the soft falloff outside its silhouette remains.
const SKILL_AURA := """
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, shadows_disabled;
void vertex() {
	VERTEX *= 1.36;
}
void fragment() {
	float facing = clamp(abs(dot(normalize(NORMAL),VIEW)),0.,1.);
	float band = smoothstep(.05,.74,facing);
	float pulse = .87+.13*sin(TIME*4.8);
	ALBEDO = mix(vec3(.02,.24,1.),vec3(.09,.68,1.),band*band);
	ALPHA = pulse*band*band*.92*(1.-smoothstep(.74,.84,facing));
}
"""

# One depth-tested billboard carries the hot ring, counter-rotating brush
# tips and sparks. A projected mask preserves the silhouette of the face.
const CHARGE_INK := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform vec2 charge;
uniform float aim_fade = 0.;
uniform vec4 skull;
varying vec3 mask;
void vertex() {
	vec4 center = VIEW_MATRIX * MODEL_MATRIX[3];
	float size = length(MODEL_MATRIX[0].xyz);
	vec4 head = MODELVIEW_MATRIX * vec4(skull.xyz,1.);
	float perspective = center.z/min(-.01,head.z);
	mask = vec3((head.xy*perspective-center.xy)/size,skull.w*perspective);
	center.xy += VERTEX.xy * size;
	POSITION = PROJECTION_MATRIX * center;
}
float band(float d, float aa) {
	return 1.-smoothstep(-aa,aa,d);
}
void fragment() {
	vec2 p = 2.0 * UV - 1.0;
	p.y = -p.y;
	float r = length(p);
	float a = atan(p.y,p.x+.00001) / TAU;
	float u = charge.x;
	float full = smoothstep(.82,1.0,u);
	float spin = charge.y;
	float aa = clamp(fwidth(r)*.61,.003,.042);
	float pulse = .5+.5*sin(TAU*spin*2.6);
	// Wide, pointed enamel arcs with a hot inner edge.
	float v = fract(2.*(a-spin));
	float width = smoothstep(0.,.065,v)*(1.-smoothstep(.075,.42+.48*u,v));
	float rim = .546+.081*v+.021*pulse*full;
	float d = r-rim;
	float broad = (.048+.068*u)*width;
	float outline = band(abs(d)-broad-.019,aa)*smoothstep(.0,.1,width);
	float flame = band(abs(d)-broad,aa)*outline;
	float molten = band(abs(d+.24*broad)-.58*broad,aa)*flame;
	float core = band(abs(d+.34*broad)-.24*broad,aa)*flame;
	// Three thinner, reverse-moving tails fan out as the fist fills.
	float tail = fract(3.*(a+spin*.61));
	float spread = smoothstep(.0,.052,tail)*(1.-smoothstep(.09,.64,tail));
	float fork = r-.69-tail*(.20+.04*pulse);
	float blade = band(abs(fork)-.049*spread,aa)*spread;
	float filament = band(abs(fork-.081)-.014*spread,aa)*spread;
	float edge = max(blade,filament)*smoothstep(.27,.88,u);
	// A continuous cycle of small flecks converges on the ring.
	float cell = (a+.33*spin)*11.;
	float tick = fract(floor(cell)*.618+abs(spin)*1.72);
	float dx = abs(fract(cell)-.5);
	float dy = abs(r-.94+.30*tick);
	float spark = band(.34*dx+.77*dy-(.033+.032*tick),aa);
	spark *= full*sin(PI*tick);
	vec2 point = abs(p-.574*vec2(cos(TAU*spin),sin(TAU*spin)));
	float glint = band(sqrt(point.x)+sqrt(point.y)-.45,aa)*full;
	float aura = (1.-smoothstep(.0,.19,abs(d)))*(.28+.22*u+.12*pulse);
	vec3 dye = mix(vec3(1.,.33,.032),vec3(.37,.095,.012),outline);
	dye = mix(dye,vec3(1.,.38,.016),flame);
	dye = mix(dye,vec3(1.,.80,.06),max(molten,edge));
	dye = mix(dye,vec3(1.,1.,.87),max(max(core,glint),max(spark,filament*full)));
	float energy = max(max(outline,aura),max(edge,max(glint,spark)));
	float clear = smoothstep(.66,1.09,length(p-mask.xy)/max(mask.z,.01));
	ALBEDO = OUTPUT_IS_SRGB ? dye : pow(dye,vec3(2.2));
	ALPHA = energy * smoothstep(.0,.21,u)*smoothstep(.41,.49,r)*clear*(1.-aim_fade);
}
"""

static var _skill_aura: ShaderMaterial
const ECHO_DELAY := .45

# Keep only movement. A delayed silhouette must not announce live attacks,
# hit states, held items or the direction the opponent is now facing.
class EchoPose:
	var at:float
	var point:Vector3
	var yaw:float

	func _init(elapsed:float,f:Rules.Fighter) -> void:
		at=elapsed
		point=f.p
		yaw=atan2(f.facing.x,f.facing.z)

var _veiled := false
var _aim_fade := 0.
var _foreground_fade := 0.
var _echo_path:Array[EchoPose]=[]
var _echo_clock:=0.
var _echo:DevilEcho
static var _charge_shader: Shader
static var _charge_quad: QuadMesh
var model: FighterMotion
var _rig: Node3D
var _head: MeshInstance3D
var _fists: Array[MeshInstance3D] = []
var _halo: MeshInstance3D
var _halo_paint: ShaderMaterial
var _charge_time := 0.0
var _shoes: Array[MeshInstance3D] = []
var _paints: Array[ShaderMaterial] = []
var _phase := 0.0
var _stride := 0.0
var _last_p := Vector3.ZERO
var _travel := Vector3.BACK
var _run := 0.0
var _lift := 0.0
var _squash := 0.0
var _was_airborne := false
var _flash := -1.0
var _last_skin := -1
var _last_strike := 0.0
var _last_hand := 0
var _returning := false
var _stored_power := 0.0
var _stored_hand := 0
var _last_hurt := 0.0
var _hurt_peak := 0.0
var _hurt_age := 0.0
var _frost_age := 0.0
var _kick_age := 0.0
var _last_kick := 0.0
var _jolt_age := 0.0
var _last_jolt := 0.0
var _tug := Vector3.ZERO
var _force := 0.0
var _pull_phase:=-1.0
var _sink_distance:=0.0
var _tug_release:=1.0
var _release_dir:=Vector3.ZERO
var _lifting := false
var _deformed := false

# Explicit public rig & presentation accessors for pose/reaction/replay collaborators.
var rig: Node3D:
	get:
		return _rig
var head: MeshInstance3D:
	get:
		return _head
var fists: Array[MeshInstance3D]:
	get:
		return _fists
var shoes: Array[MeshInstance3D]:
	get:
		return _shoes
var paints: Array[ShaderMaterial]:
	get:
		return _paints
var halo: MeshInstance3D:
	get:
		return _halo
var halo_paint: ShaderMaterial:
	get:
		return _halo_paint
var lifting: bool:
	get:
		return _lifting
var last_skin: int:
	get:
		return _last_skin
var last_strike: float:
	get:
		return _last_strike
var is_ice_frame: bool:
	get:
		return _ice_frame
var stored_hand: int:
	get:
		return _stored_hand
var stored_power: float:
	get:
		return _stored_power
var charge_time: float:
	get:
		return _charge_time
var flash_level: float:
	get:
		return _flash
	set(value):
		_flash = value


func set_rig_visible(show_rig: bool) -> void:
	_rig.visible = show_rig


func head_world_position() -> Vector3:
	return _head.global_position


static func tint(skin: int) -> Color:
	return Visuals.tint(skin)


func setup(skin: int) -> void:
	set_foreground_fade(0.)
	skin = posmod(skin, Visuals.count())
	if skin == _last_skin:
		return
	set_skill_highlight(false)
	reset_reaction()
	_last_skin = skin
	if _charge_shader == null:
		_charge_shader = Shader.new()
		_charge_shader.code = CHARGE_INK
		_charge_quad = QuadMesh.new()
		_charge_quad.size = Vector2(2.0,2.0)
	if _rig == null:
		_rig = Node3D.new()
		add_child(_rig)
		_signals = CombatSignals.new()
		_rig.add_child(_signals)
		_paints = FighterMotion.Style.make_paints()
		_halo_paint = ShaderMaterial.new()
		_halo_paint.shader = _charge_shader
		_halo = MeshInstance3D.new()
		_halo.mesh = _charge_quad
		_halo.material_override = _halo_paint
		_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_halo.visible = false
		_rig.add_child(_halo)
	else:
		model.root.free()
	model = FighterMotion.new(skin, _paints)
	_update_outline()
	_rig.add_child(model.root)
	_head = model.head
	_fists = model.fists
	_shoes = model.shoes
	_phase = 1.53 * skin
	_stride = 1.19 * skin
	apply_pose(PoseInput.idle(0.0, Vector3.FORWARD))


func fist_position(hand: int) -> Vector3:
	return _fists[1 if hand > 0 else 0].global_position


# Applied after the normal animation sample. The next pose restores both
# hands even if the item is consumed, dropped or interrupted by an attack.
func set_item_hand(hand: int, world_position: Vector3, weight := 1.) -> void:
	var glove := _fists[1 if hand > 0 else 0]
	glove.global_position = glove.global_position.lerp(world_position, clampf(weight, 0., 1.))


func foot_position(hand: int) -> Vector3:
	return _shoes[1 if hand>0 else 0].global_position


func stop_foot_at_ball(hand:int, center:Vector3, radius:float, at_contact:bool=true) -> void:
	if radius<=0. or (_foot_planted and at_contact):
		return
	var shoe := _shoes[1 if hand>0 else 0]
	var delta := shoe.global_position-center
	var ball := Basis.from_scale(Vector3.ONE*radius*radius)
	var shape := shoe.global_basis*shoe.global_basis.transposed()
	if not at_contact and _clears(delta,ball,shape):
		return
	var away := delta.normalized()
	if away.is_zero_approx():
		away=_rig.global_basis.x.normalized()*hand
	shoe.global_position=center+away*_touch_distance(ball,shape,away)
	# Hold the planted kick for the impact freeze. The projectile keeps
	# moving during that interval and must not drag the foot along with it.
	if at_contact:
		_foot_planted=true


# Both meshes are unit spheres transformed by the sampled rig, including
# squash, rotation and the attack's axial stretch. Resolve after all heads
# have been sampled so the result is independent of fighter order.
func stop_glove(hand: int, obstacle: MeshInstance3D, at_contact: bool) -> void:
	if not is_instance_valid(obstacle) or obstacle==_head:
		_stop_glove(hand,_head.global_transform,false)
	else:
		_stop_glove(hand,obstacle.global_transform,at_contact)


func stop_glove_at_ball(hand: int, center: Vector3, radius: float, at_contact: bool) -> void:
	if radius>0.:
		_stop_glove(hand,Transform3D(Basis.from_scale(Vector3.ONE*radius),center),at_contact)


# Perram-Wertheim contact distance along a unit ray. A and B are the
# ellipsoid shape matrices (basis times its transpose). A single common
# tangent plane separates the two surfaces at the returned distance.
static func _touch_distance(a: Basis, b: Basis, ray: Vector3) -> float:
	var lo := 0.
	var hi := 1.
	var value := 0.
	for i in 12:
		var t := (lo+hi)*.5
		var s := 1.-t
		var mix_shape := Basis(a.x*s+b.x*t,a.y*s+b.y*t,a.z*s+b.z*t)
		var n := mix_shape.inverse()*ray
		value=s*t*ray.dot(n)
		if s*s*n.dot(a*n)>t*t*n.dot(b*n):
			lo=t
		else:
			hi=t
	return 1./sqrt(maxf(.000001,value))


static func _clears(delta:Vector3, a:Basis, b:Basis) -> bool:
	var distance := delta.length()
	if distance<.00001:
		return false
	var ray := delta/distance
	# Most samples are separated even along the line of centres.
	if distance>=sqrt(ray.dot(a*ray))+sqrt(ray.dot(b*ray)):
		return true
	return distance+.00001>=_touch_distance(a,b,ray)


func _stop_glove(hand: int, target: Transform3D, at_contact: bool) -> void:
	var glove := _fists[1 if hand>0 else 0]
	var own := _head.global_transform
	var pose := glove.global_transform
	if absf(target.basis.determinant())<1.e-9 or absf(pose.basis.determinant())<1.e-9:
		return
	var a := target.basis*target.basis.transposed()
	var b := pose.basis*pose.basis.transposed()
	var skull := own.basis*own.basis.transposed()
	var tip := pose.origin
	var side := _rig.global_basis.x.normalized()*hand
	var offset := own.origin-target.origin
	var near := offset.normalized() if offset.length_squared()>.00001 else side
	# During approach/recovery only move an intersecting glove. In
	# particular, never drag the returning arm along with a launched target.
	if not at_contact and _clears(tip-target.origin,a,b):
		if _clears(tip-own.origin,skull,b):
			return
		var out := (tip-own.origin).normalized()
		if out.is_zero_approx():
			out=side
		tip=own.origin+out*_touch_distance(skull,b,out)
		if _clears(tip-target.origin,a,b):
			glove.global_position=tip
			return
	var ray := (tip-target.origin).normalized()
	if ray.is_zero_approx() or (offset.length_squared()>.00001 and ray.dot(near)<.0):
		ray=near
	tip=target.origin+ray*_touch_distance(a,b,ray)
	if not _clears(tip-own.origin,skull,b):
		# In a clinch there may be no room between the faces. Roll the
		# glove around the opponent's cheek on its own side until it fits.
		# Follow the swing's own vertical arc on entry and recovery. At
		# full extension it collapses onto the axis, so ease toward the
		# striking side instead of flipping around the centre line.
		var rest := side.slide(near)
		if rest.length_squared()<.001:
			rest=Vector3.UP.slide(near)
		var tangent := (pose.origin-target.origin).slide(near)
		tangent+=rest.normalized()*(.27*(1.-smoothstep(.0,.57,tangent.length())))
		tangent=tangent.normalized() if tangent.length_squared()>.00001 else rest.normalized()
		var lo := .0
		var hi := PI
		for i in 12:
			var angle := (lo+hi)*.5
			ray=near*cos(angle)+tangent*sin(angle)
			var candidate := target.origin+ray*_touch_distance(a,b,ray)
			if _clears(candidate-own.origin,skull,b):
				tip=candidate
				hi=angle
			else:
				lo=angle
		# A tiny projectile can be completely inside the attacker's face.
		# In that case only self separation is geometrically possible.
		if hi==PI:
			tip=own.origin-near*_touch_distance(skull,b,-near)
	glove.global_position=tip


func set_skill_highlight(active:bool) -> void:
	active=active and _head!=null and not _veiled and _echo_path.is_empty()
	if active==_skill_highlight:
		return
	_skill_highlight=active
	if active and not _skill_aura:
		_skill_aura=ShaderMaterial.new()
		_skill_aura.shader=Shader.new()
		_skill_aura.shader.code=SKILL_AURA
	for paint in _paints:
		paint.set_shader_parameter("skill_highlight",active)
	# Head and limbs are spheres. Pointed horns use only the surface light.
	_paints[0].next_pass=_skill_aura if active and not _deformed else null
	_paints[1].next_pass=_skill_aura if active else null


func set_stealth(active:bool) -> void:
	if active:
		set_skill_highlight(false)
	if not _echo_path.is_empty():
		# The first visible guest pose must snap directly to the live fighter.
		visible=false
		_echo.hide()
		_rig.show()
		_echo_path.clear()
		_echo_clock=0.
	if active!=_veiled:
		_veiled=active
		_update_outline()
		for paint in _paints:
			paint.set_shader_parameter("cloaked", active)

func show_echo(f:Rules.Fighter,subframe:float=0.) -> void:
	# The countdown is the common time base for local ticks and network
	# snapshots. Keep one sample per confirmed tick, even at high render rates.
	var elapsed:=maxf(0.,Rules.STEALTH_TIME-f.stealth)
	if not _echo_path.is_empty() and elapsed<_echo_path[-1].at:
		_echo_path.clear()
	if _echo_path.is_empty():
		set_skill_highlight(false)
		if _veiled:
			set_stealth(false)
		if not _echo:
			_echo=DevilEcho.new()
			add_child(_echo)
		_rig.hide()
		_halo.hide()
		_signals.hide()
		_echo.show()
		_echo_clock=elapsed
		rotation=Vector3.ZERO
		scale=Vector3.ONE
		reset_reaction()
		set_invulnerability(0.,0.,0.)
		set_pull(Vector3.ZERO,0.,false)
		paralysis=0.
		wall_stun=0.
		bolt=0.
	if _echo_path.is_empty() or elapsed>_echo_path[-1].at:
		_echo_path.append(EchoPose.new(elapsed,f))

	# Hold the entry point until the delay is filled. Between snapshots
	# interpolate the recorded path, never extrapolate from live velocity.
	var clock:=maxf(_echo_clock,elapsed+subframe)
	_echo_clock=clock
	var target:=clock-ECHO_DELAY
	while _echo_path.size()>1 and _echo_path[1].at<=target-DevilEcho.TRAIL_LIFE:
		_echo_path.pop_front()
	# Sample backwards from the ghost, never from the live body. A stopped
	# ghost sheds the remainder of its trail in place, even on a corner.
	var cursor:=_echo_path.size()-1
	var yaw:=0.
	for i in _echo.wake.size():
		var at:=target-i/30.
		while cursor>0 and _echo_path[cursor].at>at:
			cursor-=1
		var past:=_echo_path[cursor]
		var next:=_echo_path[mini(cursor+1,_echo_path.size()-1)]
		var u:=clampf((at-past.at)/maxf(.00001,next.at-past.at),0.,1.)
		var p:=past.point.lerp(next.point,u)
		if i==0:
			position=p
			yaw=lerp_angle(past.yaw,next.yaw,u)
		var delta:=p-position
		_echo.wake[i]=Vector4(delta.x,delta.y,delta.z,delta.length())
	_echo.sample(clock,yaw)
	visible=true

func _update_outline() -> void:
	if model:
		var coverage := (1. - _aim_fade) * (1. - _foreground_fade) * (1. - .22 * _invulnerable)
		model.ink.set_shader_parameter("coverage", 0. if _veiled else coverage)

func set_aim_fade(amount:float) -> void:
	var fade:=.88*clampf(amount,0.,1.)
	if is_equal_approx(fade,_aim_fade):
		return
	_aim_fade=fade
	_update_outline()
	for paint in _paints:
		paint.set_shader_parameter("aim_fade",fade)
	_halo_paint.set_shader_parameter("aim_fade",fade)
	_signals.material_override.albedo_color=Color(1.,1.,1.,1.-fade)

func set_foreground_fade(amount:float) -> void:
	if is_equal_approx(_foreground_fade, amount):
		return
	_foreground_fade = amount
	_update_outline()
	for mat in _paints:
		mat.set_shader_parameter("foreground_fade",amount)

func set_invulnerability(hitstop: float, shield: float, dash: float) -> void:
	# Gameplay timers also run on network clients. Flash independently of
	# pose sampling, which intentionally stops during the contact hold.
	var amount := 0.
	if hitstop > 0.:
		amount = .99*smoothstep(0.,Rules.LIGHT_STOP,hitstop)
	elif dash > .025:
		amount = .46+.5*sin(PI*clampf((dash-.025)/.12,0.,1.))
	elif shield > 0.:
		amount = (.48+.39*cos(TAU*shield*4.35))*smoothstep(0.,.075,shield)
	if amount == _invulnerable:
		return
	_invulnerable = amount
	_update_outline()
	for mat in _paints:
		mat.set_shader_parameter("invulnerable",amount)


func set_pull(toward:Vector3,weight:float,lifting:bool,progress:float=-1.0,remaining:float=0.0) -> void:
	if progress>=0:
		_tug_release=1.0
	elif _pull_phase>0.70 and not _tug.is_zero_approx():
		_tug_release=0.0
		_release_dir=_tug
	_pull_phase=progress
	_sink_distance=remaining
	_tug = toward.normalized()
	_force = clampf(weight,0.0,1.0) if not _tug.is_zero_approx() else 0.0
	_lifting = lifting


func _ground_slope() -> Vector3:
	# Estimate the tangent plane in the rig's local axes. This only poses the
	# shoes and resting hands, never the fighter root or the attack direction.
	const STEP := 0.32
	var side := position + _rig.basis.x * STEP
	var front := position + _rig.basis.z * STEP
	var y := Terrain.height_at(position.x,position.z)
	if position.y > y + .015:
		# A bridge, box or ice surface has its own level top.
		return Vector3.ZERO
	return Vector3(Terrain.height_at(side.x,side.z) - y, 0.0,
		Terrain.height_at(front.x,front.z) - y) / STEP


func reset_reaction() -> void:
	reset_wall_pose()
	_frost_age = 0.
	_ice_frame=false
	_thaw=null
	_held_pose=false
	_reacted=false
	_flash=-1.


func adopt_frozen_pose(other:Node3D) -> void:
	# Keep the contact frame when handing off from the close-up rig.
	# A block may already have moved, so leave this actor's root intact.
	if not other.is_ice_frame or other.last_skin != _last_skin:
		return
	reset_reaction()
	set_pull(Vector3.ZERO, 0., false)
	apply_pose(PoseInput.idle(0., other.rig.basis.z))
	model.seek(other.model.clip, other.model.time)
	_frost_age = other._frost_age
	model.face.frozen(_frost_age)
	_rig.transform = other.rig.transform
	_head.transform = other.head.transform
	for i in 2:
		_fists[i].transform = other.fists[i].transform
		_shoes[i].transform = other.shoes[i].transform
	if other.halo.visible:
		_charge_time = other.charge_time
		_stored_power = other.stored_power
		_stored_hand = other.stored_hand
		_halo.visible = true
		_halo.transform = other.halo.transform
		for param in ["charge", "skull"]:
			_halo_paint.set_shader_parameter(param, other.halo_paint.get_shader_parameter(param))
	_paints[0].set_shader_parameter("squint", other.paints[0].get_shader_parameter("squint"))
	for mat in _paints:
		mat.set_shader_parameter("flash", other.flash_level)
	_flash = other.flash_level
	_ice_frame = true
	_reacted = true


func react_to_skill(skin:int,direction:Vector3,strength:float,elapsed:float,armored:=false,
		velocity:=Vector3.ZERO) -> void:
	# Apply at most once to a freshly sampled pose, including through hitstop.
	if _reacted or armored or strength <= 0. or skin < 0 or skin >= Rules.hero_count():
		return
	_reacted = true
	_thaw = null
	SkillReaction.apply(self, skin, direction, clampf(strength, 0., 1.), maxf(0., elapsed), velocity)
	_update_pull_space()
	if _halo.visible:
		_align_charge(_stored_hand, true)


func apply_pose(pose: PoseInput) -> void:
	if not _update_freeze_and_thaw(pose):
		return
	_update_status_shaders(pose)
	_update_springs_and_locomotion(pose)
	# Custom contact constraints need a live solution. For movement and
	# performances the scene itself supplies all five transforms.
	_frame.slope = Vector3.ZERO if pose.airborne or pose.showcase else _ground_slope()
	if _frame.pull > 0. or _frame.strike > 0. or pose.preparing or pose.cast_progress >= 0. or \
			pose.hurt > 0. or pose.diving or pose.dive_recovery > 0. or _lifting or \
			_deformed or _force > 0. or _pull_phase >= 0. or _tug_release < 1. or stroke.grabbing:
		_pose_head(pose)
		_pose_limbs(pose)
	else:
		_halo.hide()
		_charge_time = 0.
	_apply_action_overlays(pose)
	# An attack, a wall stun or a custom grip can own the limbs at impact.
	# Use the same hurt fraction as the Hit clip, without re-seeking the rig.
	if pose.frozen:
		model.face.frozen(_frost_age)
	elif pose.hurt > 0. and not pose.showcase and model.clip != &"Hit":
		var fraction := clampf(1. - pose.hurt / maxf(_hurt_peak, .001), 0., 1.)
		if fraction < .84:
			model.face.impact(fraction)
	if pose.hurt > 0. and not pose.showcase and not pose.frozen:
		model.face.ink.align(_frame.hit_axis.x)
	_update_pull_space()


func _update_pull_space() -> void:
	if _deformed:
		var inverse := _head.global_transform.affine_inverse()
		for i in [0, 2, 3]:
			_paints[i].set_shader_parameter("world_to_head", inverse)


func _align_charge(hand:int,fit:bool) -> void:
	var glove:=_fists[1 if hand>0 else 0]
	_halo.position=glove.position
	if fit: _halo.scale=Vector3.ONE*(glove.scale.x*2.26)
	var to_head:=(_head.position-_halo.position)/_halo.scale.x
	_halo_paint.set_shader_parameter("skull",Vector4(to_head.x,to_head.y,to_head.z,.69/_halo.scale.x))


func _update_freeze_and_thaw(pose: PoseInput) -> bool:
	# Freeze only the local rig. The root can still slide, be carried or fly
	# with its block. A thaw or a new freeze supersedes any older hitstop.
	if pose.frozen and _ice_frame:
		# Only the ink, attached hearts and charge indicator keep moving.
		# Simulation delta is zero in a block. Respect replay speed and pause.
		var dt := pose.render_dt if pose.render_dt >= 0. else pose.delta
		if dt > 0. and not pose.hitstop:
			_frost_age += dt
			model.face.frozen(_frost_age)
		if pose.power != _stored_power:
			_stored_power = pose.power
			_stored_hand = -pose.hand
			_halo.visible = pose.power > 0.
			if _halo.visible:
				_halo_paint.set_shader_parameter("charge", Vector2(pose.power, _charge_time * .92 * _stored_hand))
				_align_charge(_stored_hand, true)
		return false
	# Presentation only. A new action or impact always takes priority and
	# motion and charge continue on the same frame the ice breaks.
	if _ice_frame and not pose.frozen:
		_thaw = SkillReaction.Thaw.new(self)
	elif _thaw:
		_thaw.elapsed += pose.render_dt if pose.render_dt >= 0. else pose.delta
	if _thaw and (_thaw.elapsed >= SkillReaction.Thaw.DURATION or pose.frozen or pose.hitstop or
			pose.hurt > _last_hurt + .04 or pose.showcase or _lifting or _pull_phase >= 0. or pose.punch > 0. or
			pose.preparing or pose.windup > 0. or pose.diving or pose.cast_progress >= 0. or pose.dash > 0.):
		_thaw = null
		_flash = -1.
	if pose.frozen != _ice_frame:
		_frost_age = 0.
		_ice_frame = pose.frozen
		_held_pose = false
	# Sample the contact pose once, then hold every transform and shader clock.
	if pose.hitstop and _held_pose:
		return false
	if _reacted:
		# Resample the normal expression after the skill's facial pose.
		_flash = -1.
		_reacted = false
	_held_pose = pose.hitstop
	_foot_planted = false
	_frame.dt = 0. if pose.hitstop else pose.delta
	_frame.render_dt = 0. if pose.hitstop else pose.render_dt
	_frame.real_dt = _frame.render_dt if _frame.render_dt >= 0. else _frame.dt
	return true


func _update_status_shaders(pose: PoseInput) -> void:
	var armor := 0.
	if pose.cast_pending and not pose.showcase:
		var hero_def = Rules.hero(_last_skin)
		var hit: float = hero_def.cast_delay / maxf(hero_def.cast_length, 0.001)
		armor = clampf(pose.cast_progress / maxf(hit, .001), .001, 1.)
	var shock := .0
	if paralysis > 0. and not pose.showcase:
		shock = (.78 + .22 * sin(_phase * 26.)) * smoothstep(.0, .08, paralysis)
	if shock != _shock_glow:
		for mat in _paints:
			mat.set_shader_parameter("shock", shock)
		_shock_glow = shock
	if armor != _armor:
		for mat in _paints:
			mat.set_shader_parameter("armor", armor)
		_armor = armor
	_frame.armor = armor
	_frame.shock = shock


func _update_springs_and_locomotion(pose: PoseInput) -> void:
	var s := _frame
	var delta := s.dt
	var real_dt := s.real_dt
	# The controller supplies actual extension. The outbound and return arcs
	# have different heights, but meet at the very same resting/contact points.
	var strike := clampf(pose.punch, 0.0, 1.0) if pose.cast_progress < 0 else 0.0
	if pose.hand != _last_hand or strike <= 0.0 or strike > _last_strike:
		_returning = false
	elif strike < _last_strike:
		_returning = true
	_last_hand = pose.hand
	_last_strike = strike
	var charging := pose.power > 0.0 and not pose.showcase and not pose.diving
	if charging:
		_stored_power = pose.power
		_stored_hand = -pose.hand
	elif not pose.preparing or pose.hand != _stored_hand:
		_stored_power = 0.0
	var draw_hand := -pose.hand if charging else pose.hand
	# The first windup sample can legitimately be zero. Carry the previous
	# grip through release and progressively transfer it into the extension.
	var pull := pose.power if charging else lerpf(pose.windup, 1.0 - strike, _stored_power)
	var sweep := sin(PI * strike)
	s.strike = strike
	s.charging = charging
	s.draw_hand = draw_hand
	s.pull = pull
	s.twist = draw_hand * 0.38 * pull - pose.hand * 0.27 * sweep

	# Normalize light and heavy reactions separately. The first quarter
	# compresses on the incoming axis. The middle stretches into flight.
	_tug_release = minf(1.0, _tug_release + real_dt / 0.18)
	if pose.showcase or _lifting or pose.hurt > _last_hurt + 0.04:
		_tug_release = 1.0
	if pose.hurt > _last_hurt + 0.04 or _last_hurt <= 0.0:
		_hurt_peak = pose.hurt
		_hurt_age = 0.0
	elif pose.hurt <= 0.0:
		_hurt_peak = 0.0
	_hurt_age += real_dt
	if pose.hitstop:
		_hurt_age = maxf(_hurt_age, .034)
	_last_hurt = pose.hurt
	var hit_t := clampf(1.0 - pose.hurt / maxf(_hurt_peak, 0.001), 0.0, 1.0)
	# Inner-lane hits already have a pronounced squash and spring.
	s.suction = 0.0 if pose.showcase else _force * (1.0 - 0.18 * smoothstep(0.0, 0.2, pose.hurt))
	var peak := _hurt_peak * (1.0 - 0.85 * s.suction) * smoothstep(0.0, 0.033, _hurt_age)
	s.crush = peak * (1.0 - smoothstep(0.065, 0.235, hit_t))
	s.launch = peak * smoothstep(0.11, 0.245, hit_t) * (1.0 - smoothstep(0.255, 0.41, hit_t))
	# A damped spring alternates between flattened and elongated shapes.
	# Each hit starts its own cycle, independent of frame rate or hit stop.
	var cycle := maxf(0.0, hit_t - 0.325) * TAU * 3.71
	var ease := peak * (1.0 - smoothstep(0.34, 1.0, hit_t))
	s.rebound = sin(cycle) * ease
	s.ripple = sin(maxf(0.0, cycle - 0.77)) * ease
	s.flail = peak * (1.0 - smoothstep(0.27, 0.85, hit_t))
	# The impact spring runs on real time while the combat clock is stopped.
	# Only local mesh transforms respond, leaving the physical root and aim intact.
	if pose.recoil > _last_kick + 0.05:
		_kick_age = 0
	_kick_age += real_dt
	if pose.hitstop:
		_kick_age = maxf(_kick_age, .031)
	_last_kick = pose.recoil
	s.kick = 0.0 if pose.showcase else clampf(pose.recoil, 0.0, 1.0) * smoothstep(0.0, 0.030, _kick_age)
	s.jolt = 0.0 if pose.showcase else maxf(s.kick, pose.hurt)
	if s.jolt > _last_jolt + 0.05:
		_jolt_age = 0.0
	else:
		_jolt_age += real_dt
	_last_jolt = s.jolt
	s.phase = TAU * _jolt_age
	s.wobble = maxf(s.kick, 0.45 * pose.hurt) * (0.52 + 0.48 * s.jolt)
	s.spring = cos(s.phase * 10.0)
	s.recoil_z = s.kick * (0.26 + 0.09 * s.spring)
	s.squeeze = s.kick * (0.102 + 0.052 * s.spring)
	s.ready_dive = clampf(1. - pose.dive_windup / Rules.DIVE_WINDUP, 0., 1.)
	if pose.diving:
		_dive_age = smoothstep(.62, 1., s.ready_dive)
	elif pose.dive_recovery > 0.:
		_dive_age = 0.
	else:
		_dive_age = move_toward(_dive_age, 0., delta * 12.)
	s.dive = smoothstep(0.0, 1.0, _dive_age)
	_phase += delta * 4.3
	_stride += delta * (6.7 + 1.25 * pose.speed)
	_run = lerpf(_run, clampf(pose.speed * 0.15, 0.0, 1.0), 1.0 - exp(-18.0 * delta))
	if not pose.showcase:
		# Never interpolate the facing direction. Side steps, backpedalling and
		# running animate the feet independently of the direction of the fist.
		var forward := Vector3(pose.facing.x, 0.0, pose.facing.z).normalized()
		if forward.is_zero_approx():
			forward = _rig.basis.z
		_rig.rotation.y = atan2(forward.x, forward.z)
		var motion := position - _last_p
		motion.y = 0.0
		if pose.speed > 0.1 and motion.length_squared() > 0.000001 and motion.length_squared() < 2.0:
			var local_dir := _rig.basis.transposed() * motion.normalized()
			_travel = _travel.lerp(local_dir, 1.0 - exp(-24.0 * delta))
		elif pose.speed <= 0.1:
			_travel = Vector3.BACK
	_last_p = position
	if _was_airborne and not pose.airborne:
		_squash = 1.0
	_was_airborne = pose.airborne
	_lift = move_toward(_lift, 1.0 if pose.airborne else 0.0, delta * 9.5)
	_squash = move_toward(_squash, 0.0, delta * 6.2)
	s.hit_axis = _rig.basis.transposed() * Vector3(pose.impact_dir.x, 0.0, pose.impact_dir.z).normalized()
	if s.hit_axis.is_zero_approx():
		s.hit_axis = Vector3.FORWARD
	s.broadside = s.hit_axis.x * s.hit_axis.x
	s.squint = maxf(s.crush, 0.49 * s.ripple)
	s.flash = 0.195 * s.squint
	if absf(_flash - s.flash) > 0.002 or (_flash > 0.0 and s.flash == 0.0):
		_flash = s.flash
		_paints[0].set_shader_parameter("squint", s.squint)
		for mat in _paints:
			mat.set_shader_parameter("flash", s.flash)
	s.walk = _run * (1.0 - _lift) * (1.0 - pose.dash) * (1.0 - 0.48 * maxf(s.dive, strike))
	s.swing = sin(_stride) * s.walk
	s.bob = 0.04 * sin(_phase) * (1.0 - s.walk) + 0.095 * absf(s.swing)
	s.press = 0.18 * _squash + 0.13 * pull
	s.travel = _travel


func _pose_head(pose: PoseInput) -> void:
	var s := _frame
	var lean := s.travel * (_run * 0.105 + 0.16 * pose.dash) + Vector3.BACK * (
		0.32 * s.strike - 0.22 * s.pull)
	var shake := pose.power * sin(_phase * 19.0) * 0.018
	_head.position = Vector3(shake + 0.033 * s.swing, 1.056 + s.bob - s.press + 0.12 * s.dive, 0.0) + lean
	var roll := sin(_phase * 0.7) * 0.04 + 0.075 * s.swing - 0.12 * s.travel.x * _run
	_head.position += Vector3(s.draw_hand * 0.14 * s.pull - pose.hand * 0.105 * s.strike,
		(0.19 * s.broadside - 0.095) * s.crush + 0.145 * s.launch, 0)
	_head.position += s.hit_axis * (0.23 * s.crush + 0.42 * s.launch - 0.17 * s.rebound)
	_head.position.y -= 0.098 * s.ripple
	roll += pose.hand * 0.16 * s.strike - s.draw_hand * 0.18 * s.pull
	roll -= (0.55 * s.hit_axis.x + 0.22 * pose.hand * absf(s.hit_axis.z)) * (s.crush + 0.83 * s.launch - 0.38 * s.rebound)
	if s.jolt > 0.0:
		_head.position += Vector3(pose.hand * 0.058 * sin(s.phase * 11.0 + 0.76), 0.039 * sin(s.phase * 13.0 - 0.32),
			0.033 * sin(s.phase * 10.0)) * s.wobble - Vector3.BACK * s.recoil_z
		roll += pose.hand * s.wobble * (0.076 * sin(s.phase * 10.0 - 1.2) - 0.12)
	var pitch := 0.53 * s.dive + s.hit_axis.z * (0.43 * s.crush + 0.29 * s.launch - 0.16 * s.rebound)
	var head_angles := Vector3(pitch, s.twist * 0.68, roll * (1.0 - 0.74 * s.dive))
	var stretch := 1.0 - s.press * 0.83 + 0.047 * _lift + s.bob * 0.36 + 0.075 * s.dive - 0.49 * s.squeeze
	stretch = maxf(0.55, stretch + 0.19 * s.dive)
	var width := 0.69 / sqrt(stretch)
	var size := Vector3(width * (1.0 + 0.68 * s.squeeze), 0.69 * stretch, width / (1.0 + 0.68 * s.squeeze))
	var base := Basis.from_euler(head_angles) * Basis.from_scale(size)
	if pose.hurt > 0.0:
		# Orient the deformation in the hit frame, not the camera's frame.
		# Wider cheek and narrower vertical axes keep frontal hits readable.
		var axes := Basis(Vector3.UP.cross(s.hit_axis), Vector3.UP, s.hit_axis)
		var deform := Vector3(1.0 + (0.48 - 0.14 * s.broadside) * s.crush - 0.24 * s.launch + 0.24 * s.rebound,
			1.0 + (0.50 * s.broadside - 0.32) * s.crush + (0.23 - 0.37 * s.broadside) * s.launch - 0.205 * s.rebound,
			1.0 - 0.51 * s.crush + 0.49 * s.launch - 0.26 * s.rebound)
		base = axes * Basis.from_scale(deform) * axes.transposed() * base
	# The head arcs above the feet, then curls down to the fixed rift.
	# The hands and feet trail this turn. On arrival they overtake the head.
	var tug := Vector3.ZERO
	var progress := maxf(_pull_phase, 0.0)
	s.arc_lift = sin(PI * progress) * smoothstep(0.0, 0.31, progress)
	s.curl = sin(progress * PI * 1.53) * s.arc_lift
	s.pinch = smoothstep(0.42, 0.87, progress) * (1.0 - smoothstep(0.87, 1.0, progress))
	s.recoil_arc = sin(_tug_release * TAU) * pow(1.0 - _tug_release, 2.0)
	if _pull_phase >= 0 and not _tug.is_zero_approx():
		tug = _rig.global_basis.transposed() * _tug
		var rotation_axis := tug.cross(Vector3.UP).normalized()
		base = Basis(rotation_axis, -0.54 * s.curl) * base
		_head.position += Vector3.UP * (0.41 * s.arc_lift) - tug * (0.27 * s.arc_lift - 0.16 * s.pinch)
		base = Basis.from_scale(Vector3.ONE * (1.0 - 0.28 * s.pinch)) * base
	elif _tug_release < 1:
		tug = _rig.global_basis.transposed() * _release_dir
		_head.position += (tug * 0.31 + Vector3.UP * 0.12) * s.recoil_arc
		base = Basis.from_scale(Vector3(1.0 + 0.15 * s.recoil_arc, 1.0 - 0.29 * s.recoil_arc, 1.0 + 0.15 * s.recoil_arc)) * base
	if s.suction > 0.0:
		if not _deformed:
			_head.material_overlay = null
			_paints[0].next_pass = null
		tug = _rig.global_basis.transposed() * _tug
		# Stretch the leading vertices toward a stationary world point while
		# the far side is still far behind. Let the cheek catch up at the end.
		var to_sink := tug * _sink_distance + Vector3.UP * 1.05 - _head.position
		var local_sink := base.inverse() * to_sink
		var axis := (base.inverse() * tug).normalized().slerp(local_sink.normalized(), smoothstep(0.16, 0.96, _sink_distance))
		var extra := clampf(local_sink.length() - 2.24, -0.80, 2.25)
		for i in [0, 2, 3]:
			_paints[i].set_shader_parameter("reach_extra", extra)
			_paints[i].set_shader_parameter("suction", Vector4(axis.x, axis.y, axis.z, s.suction))
		_deformed = true
	elif _deformed:
		_head.material_overlay = model.ink
		if _skill_highlight:
			_paints[0].next_pass = _skill_aura
		for i in [0, 2, 3]:
			_paints[i].set_shader_parameter("suction", Vector4.ZERO)
		_deformed = false
	s.tug = tug
	if _lifting:
		_head.position.y -= 0.065
	_head.basis = base


func _pose_limbs(pose: PoseInput) -> void:
	var s := _frame
	var sole_pitch := -0.72 * atan(s.slope.z)
	var sole_roll := 0.72 * atan(s.slope.x)
	# Combat flips hand on release, so the next fist is currently -hand.
	var aura := pose.power if s.charging else _stored_power * (1.0 - smoothstep(0.0, 0.42, s.strike))
	_halo.visible = aura > 0.0
	if _halo.visible:
		_charge_time += s.real_dt
	else:
		_charge_time = 0.0
	for i in 2:
		var sign_x := float(2 * i - 1)
		var step := s.swing * sign_x
		var lead := 1.0 if pose.hand == 2 * i - 1 else 0.0
		var other := 1.0 - lead
		var drawn := 1.0 if s.draw_hand == 2 * i - 1 else 0.0
		var sock := _shoes[i]
		var toe_lift := maxf(0.0, cos(_stride) * sign_x) * 0.244 * s.walk
		sock.position = Vector3(sign_x * (0.288 + 0.09 * _lift), 0.189 + toe_lift + 0.095 * _lift, 0.01)
		sock.position += Vector3(s.travel.x * 0.125, 0.0, s.travel.z * 0.39) * step
		sock.position.z += sign_x * _lift * 0.195 - 0.32 * pose.dash
		sock.position.x += sign_x * (0.056 * s.strike + 0.09 * s.pull)
		sock.position.z += sign_x * (0.20 * pose.hand * s.strike - 0.18 * s.draw_hand * s.pull)
		sock.position += Vector3(sign_x * (0.22 * s.crush + 0.11 * s.flail - 0.095 * s.ripple), 0.32 * s.launch + 0.12 * s.flail,
			sign_x * 0.24 * s.launch) - s.hit_axis * (0.14 * s.crush + 0.37 * s.launch)
		if s.dive > 0:
			sock.position = sock.position.lerp(Vector3(sign_x * 0.62, 1.17, -0.61), s.dive)
		sock.position.y += clampf(s.slope.dot(sock.position), -0.24, 0.32)
		sock.position += Vector3.UP * (0.32 + sign_x * 0.095) * s.arc_lift
		sock.position += s.tug * (-0.55 * s.arc_lift - 0.17 * s.curl + 0.44 * s.recoil_arc)
		var toe_turn := s.travel.x * _run * 0.21
		sock.rotation = Vector3(sole_pitch - 0.31 * step * s.travel.z + 0.19 * _lift,
			toe_turn + sign_x * 0.12, sole_roll + sign_x * 0.09 * _lift)
		sock.rotation += Vector3(0.91 * s.dive + 0.29 * s.launch, s.twist * 0.52, sign_x * 0.70 * s.flail)
		sock.scale = Vector3(0.222, 0.187, 0.31)

		var fist := _fists[i]
		fist.rotation = Vector3.ZERO
		var center := Vector3(sign_x * (0.794 + 0.068 * _lift), 0.662 + s.bob + 0.075 * sin(_phase + sign_x) + 0.42 * _lift, 0.12)
		center.z -= 0.31 * step * s.travel.z + 0.52 * pose.dash
		center.x -= 0.060 * step * s.travel.x
		center.y -= 0.25 * _squash + 0.18 * step
		center.y += clampf(s.slope.dot(center) - 0.32, 0.0, 0.38)
		# Opposite hand comes forward as the striking shoulder draws back.
		center += Vector3(sign_x * drawn * 0.19, 0.17 + 0.06 * drawn, 0.29 - 0.92 * drawn) * s.pull
		center = center.lerp(Vector3(sign_x * 0.88, 0.85, -0.28), s.strike * other)
		if s.dive > 0:
			var fold := sin(PI * s.dive)
			center = center.lerp(Vector3(sign_x * 0.37, 0.33, 0.24), s.dive)
			center += Vector3(sign_x * 0.34, 0.65, -0.18) * fold
		center += Vector3(sign_x * (0.45 * s.crush + 0.29 * s.launch - 0.13 * s.rebound),
			0.38 * s.crush + (0.58 + sign_x * 0.23) * s.launch - 0.17 * s.rebound, 0.40 * sign_x * s.flail)
		center -= s.hit_axis * (0.16 * s.crush + 0.59 * s.launch - 0.17 * s.ripple)
		var drive := 0. if stroke.kicking else s.strike * lead
		var target := Vector3.BACK * maxf(0.0, pose.reach - 0.82)
		target.y = 0.96
		if not pose.contact_point.is_zero_approx():
			target = _rig.basis.transposed() * pose.contact_point
		fist.position = center.lerp(target, drive)
		var arc := sin(drive * PI)
		var boost := 0.130 + 0.110 * smoothstep(2.48, 4.48, pose.reach)
		var radius := 0.232 + boost * drive + 0.13 * s.dive
		if s.charging and drawn > 0.0:
			var ready := smoothstep(0.97, 1.0, pose.power)
			var beat := TAU * _charge_time
			var pulse := sin(beat * 2.25)
			radius += 0.156 * pose.power + ready * (0.049 + 0.012 * pulse)
			fist.position += Vector3(0.022 * sin(beat * 14.0), 0.018 * sin(beat * 16.0),
				0.015 * cos(beat * 12.0)) * (pose.power * pose.power + 0.32 * ready)
		else:
			radius += (1.0 - drive) * drawn * (0.048 * s.pull + 0.156 * _stored_power * s.pull)
		fist.scale = Vector3.ONE * radius
		var punch_back := s.kick * (0.52 + 0.48 * lead)
		var energy := maxf(0.57 * pose.hurt, punch_back)
		if energy > 0.0:
			# Faster hand vibration, offset between left and right. The
			# striking fist stays close to contact while the other snaps back.
			var spin := s.phase * (14.0 + sign_x) + sign_x * 1.17
			fist.position += Vector3(0.058 * sin(spin), 0.045 * cos(spin * 0.84),
				0.039 * sin(spin * 0.78)) * energy
			fist.position.z -= s.kick * (0.04 * drive + 0.24 * other)
			fist.position.x += sign_x * 0.13 * other * s.kick
		var squash := 0.24 * drive * s.kick * (0.63 + 0.37 * s.spring) + 0.13 * s.crush
		var depth := 1.0 + 0.39 * arc - squash
		var girth := radius / sqrt(depth)
		fist.scale = Vector3(girth, girth, radius * depth)
		if _lifting:
			# Grip the underside of the block at its two front corners.
			fist.position = Vector3(sign_x * 0.73, 1.712 + 0.018 * step, 0.32)
			fist.scale = Vector3(0.303, 0.224, 0.289)
		elif _pull_phase >= 0 or _tug_release < 1:
			var side := s.tug.cross(Vector3.UP)
			fist.position += Vector3(-sign_x * 0.17, 0.40 + sign_x * 0.14, 0.0) * s.arc_lift
			fist.position += s.tug * (-0.43 * s.arc_lift + 0.40 * s.recoil_arc) + side * (sign_x * 0.36 * s.curl)
			fist.scale *= 1.0 - 0.21 * s.pinch
		if _halo.visible and drawn > 0.0:
			_halo.position = fist.position
			_halo.scale = Vector3.ONE * (radius * 2.26)
			_halo_paint.set_shader_parameter("charge", Vector2(aura, _charge_time * 0.92 * sign_x))


func _apply_action_overlays(pose: PoseInput) -> void:
	var s := _frame
	_signals.visible = false
	if pose.showcase:
		model.showcase(pose.delta)
		_rig.rotation.y = atan2(pose.facing.x, pose.facing.z)
		return
	if _lifting:
		model.sample(pose, s, stroke, _returning, wall_stun, _hurt_peak, true)
		return
	if pose.diving and pose.dive_windup > 0.:
		_gather_dive(s.ready_dive)
	elif pose.dive_recovery > 0.:
		_land_dive(clampf(1. - pose.dive_recovery / Rules.DIVE_RECOVERY, 0., 1.), s.slope)
	elif pose.cast_progress >= 0.0:
		# Keep the loaded arm in the same pose it held on the previous
		# frame. Only the free arm casts, including through hit stop.
		if s.charging:
			stroke.apply(self, _last_skin, s.draw_hand, s.pull, 0.0, false, 0.0)
		if s.charging or _last_skin in [Rules.HeroRegistry.Id.DEVIL, Rules.HeroRegistry.Id.RAGE]:
			SkillPose.apply(self, _last_skin, pose.cast_progress, pose.hand, s.charging, pose.cast_pitch)
	elif stroke.kicking and (s.strike > 0. or pose.windup > 0.):
		stroke.kick_ball(self, pose.hand, pose.windup, s.strike, _returning, _rig.basis.transposed() * pose.contact_point)
	elif s.pull > 0.0 or s.strike > 0.0:
		# A held jab can start charging the opposite glove during hitstop.
		# Finish the outgoing arm on its own path while the next one winds up.
		if s.strike > 0.0 and s.charging:
			stroke.apply(self, _last_skin, pose.hand, 0.0, s.strike, _returning, s.kick)
			stroke.apply(self, _last_skin, s.draw_hand, s.pull * smoothstep(0.0, 0.5, 1.0 - s.strike), 0.0, false, 0.0)
		else:
			stroke.apply(self, _last_skin, s.draw_hand, s.pull, s.strike, _returning, s.kick)
		# Only the upper body tracks elevation. Keep the planted foot and
		# the physical origin still even for a downward punch from the air.
		if s.strike > 0. and not pose.contact_point.is_zero_approx():
			var ray := _rig.basis.transposed() * pose.contact_point - Vector3.UP
			var tilt := -atan2(ray.y, Vector2(ray.x, ray.z).length()) * s.strike
			var yaw := atan2(ray.x, maxf(.06, ray.z)) * s.strike
			_head.basis = Basis.from_euler(Vector3(.53 * tilt, .49 * yaw, .16 * tilt * pose.hand)) * _head.basis
			var lead := _fists[1 if pose.hand > 0 else 0]
			lead.basis = Basis.from_euler(Vector3(tilt, yaw, .0)) * lead.basis
			_fists[0 if pose.hand > 0 else 1].position.y += .22 * tilt
	var recovery := clampf(1. - pose.dive_recovery / Rules.DIVE_RECOVERY, 0., 1.) if pose.dive_recovery > 0. else -1.
	model.sample(pose, s, stroke, _returning, wall_stun, _hurt_peak,
		_deformed or _pull_phase >= 0. or _tug_release < 1. or stroke.grabbing)
	if s.shock > 0.:
		_head.position += Vector3(.049 * sin(_phase * 27.), .036 * cos(_phase * 31.), .0) * s.shock
		_head.rotate_z(.092 * s.shock * sin(_phase * 21.))
	if _thaw:
		SkillReaction.thaw(self, _thaw, s.squint, s.flash)
	if _halo.visible:
		_align_charge(s.draw_hand, true)
	_signals.electricity(bolt > 0. and not uses_charge_view, paralysis, s.real_dt, _fists[0].position, _fists[1].position)
	var signal_hand := pose.hand if pose.cast_pending else s.draw_hand
	_signals.sample(_head.position, _fists[1 if signal_hand > 0 else 0].position, tint(_last_skin),
		signal_hand, recovery, s.ready_dive if pose.diving and pose.dive_windup > 0. else 0., s.armor, s.pull if pose.preparing else .0,
		wall_stun, s.charging and _last_skin == 3)


func _make_wall_cue() -> MeshInstance3D:
	# A double chevron by the feet stays legible against both sand and stone.
	var marker := MeshInstance3D.new()
	marker.name = "WallCue"
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat)
	for y: float in [-.08, .08]:
		for s: float in [-1., 1.]:
			for border in [true, false]:
				var h := .062 if border else .036
				var x := (.21 if border else .18) * s
				var z := .0 if border else .006
				var tip := Vector3(0., y + .061, z)
				var end := Vector3(x, y - .051, z)
				mesh.surface_set_color(Color("112447") if border else Color("47ffe2"))
				for point in [tip + Vector3.UP*h, end + Vector3.UP*h, end - Vector3.UP*h,
						tip + Vector3.UP*h, end - Vector3.UP*h, tip - Vector3.UP*h]:
					mesh.surface_add_vertex(point)
	mesh.surface_end()
	marker.mesh = mesh
	marker.material_override = mat
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(marker)
	return marker


func reset_wall_pose() -> void:
	if model:
		model.reset_wall()
	if _wall_cue:
		_wall_cue.hide()


func wall_pose(f: Rules.Fighter, local: bool) -> void:
	var inward := f.wall_inward
	var touch := f.wall_touch
	var push := f.kick_push
	var show_cue := local and touch > 0.0
	if show_cue and not _wall_cue:
		_wall_cue = _make_wall_cue()
	if _wall_cue:
		_wall_cue.visible = show_cue
		if show_cue:
			var right := Rules.flat(get_viewport().get_camera_3d().global_basis.x).normalized()
			var offset := right if right.dot(inward) <= 0. else -right
			_wall_cue.position = Vector3.UP * .82 + offset * 1.09 - inward * .16
	var lip := Vector3.ZERO
	if f.ledge > 0:
		grip_ledge(f.ledge_top, f.facing, f.v, f.stats.body_scale)
		lip = f.ledge_top - f.facing * Rules.Cover.LEDGE_STEP
		lip = _rig.basis.transposed() * (lip - position) / f.stats.body_scale
	else:
		if not f.grounded and model.clip == &"Jump" and f.ledge_lock <= 0. and f.dash <= 0.:
			_approach_wall(f.stats.body_scale)
		if (touch > 0. or push > 0.) and not inward.is_zero_approx():
			_brace_foot(inward, touch, push)
	model.blend_wall(_rig.rotation.y, lip)


func _approach_wall(size: float) -> void:
	# The forward swing of Jump reaches past the collision capsule. Raise
	# the palms along solid faces before the catch, without reserving a grab.
	for box: AABB in Rules.Cover.Forts.BLOCKS:
		if not Rules.Cover.within(box, position, 1.3 * size):
			continue
		var rise := (box.end.y - position.y) / size
		var overlap := smoothstep(.0, .76, rise) * smoothstep(.0, .58, 1.75 - (box.position.y - position.y) / size)
		if overlap <= 0.:
			continue
		var offset := Rules.flat(position.clamp(box.position, box.end) - position) / size
		var normal := _rig.basis.transposed() * offset.normalized()
		var near := (1. - smoothstep(.54, 1.3, offset.length())) * smoothstep(.1, .8, normal.z) * overlap
		if near <= 0.:
			continue
		_head.position -= normal * (.21 * near)
		_head.rotate_x(-.14 * near)
		for i in 2:
			var hand := _fists[i]
			var side := -1. if i == 0 else 1.
			var target := normal * (offset.length() - .215) + Vector3.UP.cross(normal) * side * .57
			target.y = clampf(rise - .23, .75, 1.29) + side * .06
			hand.position = hand.position.lerp(target, near)


func _brace_foot(inward: Vector3, touch: float, push: float) -> void:
	var normal := _rig.basis.transposed() * inward
	var weight := smoothstep(0., .065, maxf(touch, push))
	var reach := .34 + .23 * (1. - push / Rules.KICK_PUSH_TIME) if push > 0. else .34
	var side := Vector3.UP.cross(normal)
	var spread := 1. if _shoes[1].position.dot(side) > _shoes[0].position.dot(side) else -1.
	for i in 2:
		var shoe := _shoes[i]
		var lateral := spread if i == 1 else -spread
		var target := normal * reach + side * lateral * .29 + Vector3.UP * (.48 if i == 0 else .29)
		shoe.position = shoe.position.lerp(target, weight)
		shoe.rotation = shoe.rotation.lerp(Vector3(-.91, atan2(normal.x, normal.z), .16 * lateral), weight)
	_head.position -= normal * (.12 * weight)


func grip_ledge(top:Vector3,inward:Vector3,velocity:Vector3,body_scale:=1.) -> void:
	# Anchor the hands to the world-space lip as the physical body rises.
	# The landing on a sloping shore can be higher or lower than its rim.
	var lip:=top-inward*Rules.Cover.LEDGE_STEP
	var shore:=Rules.flat(lip).length()>Terrain.RADIUS-.035
	var support:=AABB()
	if shore:
		lip.y=Terrain.height_at(lip.x,lip.z)
	else:
		for box:AABB in Rules.Cover.Forts.BLOCKS:
			if absf(box.end.y-top.y)<.03 and Rules.Cover.within(box,top):
				support=box
				break
	var height:=(lip.y-position.y)/body_scale
	var depth:=(lip-position).dot(inward)
	var across:=clampf((Rules.Cover.LEDGE_OFFSET-depth)/(Rules.Cover.LEDGE_OFFSET+Rules.Cover.LEDGE_STEP),0.,1.)
	var wall:=smoothstep(1.53,2.08,height)
	var lift:=smoothstep(.0,5.,velocity.y)
	var tuck:=1.-smoothstep(-.22,1.28,height)
	# Sample by progress relative to the lip. A high bridge and a low crate
	# should not pick unrelated frames of the climbing cycle.
	model.seek(&"Climb", .24 + .48*tuck + .65*across)
	var swing:=sin(_phase*1.32)
	var stride:=sin(height*5.4)*lift
	var settle:=smoothstep(.0,1.,across)
	# Keep the cheek outside the wall. Tip forward over the planted hands
	# once the chin clears the edge and draw a knee up to the landing.
	var lean:=smoothstep(.12,.94,tuck)
	var head:=Vector3(.045*stride,.96+.024*swing-.10*tuck,-.235+.49*lean)
	_head.position=head.lerp(Vector3(0.,.99,.04),settle)
	_head.rotation=_head.rotation.lerp(Vector3(-.28+.93*lean-.54*settle,.05*stride,.048*swing+.07*stride),.82)
	_head.scale=Vector3(.69,.70-.09*tuck+.055*settle,.67)
	for i in 2:
		var side:=float(2*i-1)
		var hand:=_fists[i]
		# At a corner each palm lands on a different face. The two
		# contact heights can also differ on a sloping island rim.
		var grip:=lip+_rig.basis.x*(side*.61)
		if shore:
			grip.y=Terrain.height_at(grip.x,grip.z)
		elif support.has_volume():
			grip=(grip+inward*.11).clamp(support.position,support.end)
		var rim:=_rig.basis.transposed()*(grip-position)/body_scale+Vector3.UP*.155
		var brace:=Vector3(rim.x,1.57+side*(.12+.15*stride),rim.z-.24)
		# Press down on the rim until the torso clears it, then sweep out
		# to balance the landing. Stagger the leading and trailing foot.
		var release:=smoothstep(.06+.04*side,.94+.06*side,across)
		var reach:=Vector3(side*.85,.79,.31)
		hand.position=rim.lerp(brace,wall).lerp(reach,release)
		hand.position.x+=.125*side*sin(PI*release)
		hand.scale=Vector3(.255,.18+.07*wall,.247-.04*wall).lerp(Vector3.ONE*.25,release)
		var foot:=_shoes[i]
		var step:=side*(.12+.11*stride)
		var knee:=tuck*(.36+side*.17)
		var sole:=Vector3(side*(.31+.15*tuck),.24+step+knee,-.14+.09*swing+side*.17+.48*knee)
		var plant:=smoothstep(.02 if i==1 else .21,.81 if i==1 else 1.,across)
		foot.position=foot.position.lerp(sole,.58+.42*tuck).lerp(Vector3(side*.4,.17,.14+.09*side),plant)
		foot.rotation=Vector3(.45-.89*knee,.18*side,.11*side).lerp(Vector3(.0,.12*side,.0),plant)
		# One shoe bears against a solid face. Leave both feet free under
		# the bridge deck where the wall stops short of the toes.
		if i==1 and support.has_volume():
			var contact:=smoothstep(.47,.94,height)*smoothstep(.0,.24,position.y+.32*body_scale-support.position.y)
			foot.position.z=lerpf(foot.position.z,depth/body_scale-.205,contact)
			foot.rotation.x=lerpf(foot.rotation.x,-.89,contact)


func _gather_dive(u: float) -> void:
	# Tuck the feet, lift both gloves over the crown, then swing them down
	# together into the fully extended falling pose before gravity resumes.
	var gather := smoothstep(.0,.51,u)*(1.-smoothstep(.68,1.,u))
	var spread := sin(PI*smoothstep(.0,.55,u))
	var arc := sin(PI*smoothstep(.62,1.,u))
	_head.position += Vector3(0.,-.23,-.22)*gather
	_head.basis = Basis(Vector3.RIGHT,-.56*gather+.28*arc)*_head.basis*Basis.from_scale(
		Vector3(1.+.18*gather,1.-.30*gather,1.+.18*gather))
	for i in 2:
		var s := float(i*2-1)
		var fist := _fists[i]
		fist.position = fist.position.lerp(Vector3(s*.48,2.22,-.29),gather)
		fist.position += Vector3(s*.78,.11,-.13)*spread+Vector3(s*.37,-.16,.96)*arc
		fist.scale *= 1.+.68*gather
		var shoe := _shoes[i]
		shoe.position = shoe.position.lerp(Vector3(s*.42,.72,.73),gather)
		shoe.rotation.x -= .93*gather


func _land_dive(u: float, slope: Vector3) -> void:
	# A brief wide plant locks the hands to the surface. The body rebounds
	# once while the wrists separate, then unwinds into a neutral stance.
	var weight := 1.-smoothstep(.33,.98,u)
	var press := 1.-smoothstep(.08,.44,u)
	var rebound := sin(PI*smoothstep(.19,.72,u))
	var spread := smoothstep(.04,.42,u)
	var wobble := .31*sin(TAU*u*1.95)*weight
	_head.position += Vector3(wobble*.36,-.13*weight-.09*press+.12*rebound,.21*weight)
	_head.basis = Basis.from_euler(Vector3(.34*weight-.12*rebound,.58*wobble,wobble))*_head.basis*Basis.from_scale(
		Vector3(1.+.16*press-.05*rebound,1.-.20*press+.13*rebound,1.+.13*press))
	for i in 2:
		var s := float(i*2-1)
		var fist := _fists[i]
		var plant := Vector3(s*(.45+.39*spread),.285+.075*press,.54-.18*spread)
		plant.y += clampf(slope.dot(plant),-.22,.45)
		fist.position = fist.position.lerp(plant,weight)
		fist.scale *= 1.+.46*weight
		var shoe := _shoes[i]
		shoe.position += Vector3(s*.20,0.,-.37)*weight
		shoe.rotation.y += s*.27*weight

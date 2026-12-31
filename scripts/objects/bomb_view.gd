extends Node3D
## One reusable live bomb per carrier or projectile. The node origin is
## always the centre of the ball, including during squash and roll.
const Game = preload("res://scripts/sim/match.gd")
const Pickup = preload("res://scripts/objects/pickup_view.gd")
const Cover = preload("res://scripts/sim/cover.gd")
static var _shell_mesh: SphereMesh
static var _paint: Shader
static var _ember_mesh: ArrayMesh
static var _shadow_mesh: ArrayMesh
var _shell := MeshInstance3D.new()
var _shadow := MeshInstance3D.new()
var _heat := ShaderMaterial.new()
var _fuse: MeshInstance3D
var _embers: Array[MeshInstance3D] = []
var _spin := Basis.IDENTITY
var _previous := -1.
var _launch := -1.
var _owner := -1
var _contacts := 0
var _impact := -1.


func _init() -> void:
	visible=false
	if not _shell_mesh:
		_shell_mesh=SphereMesh.new()
		_shell_mesh.radius=1.
		_shell_mesh.height=2.
		_shell_mesh.radial_segments=28
		_shell_mesh.rings=16
		_paint=Shader.new()
		_paint.code="""
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
uniform float heat = 0.;
varying vec3 axis;
void vertex() {
	axis = NORMAL;
}
void fragment() {
	// A brass belt, rivets and enamel warning badge make rolling legible.
	vec3 n = normalize(axis);
	float y = abs(n.y);
	float edge = 1.-smoothstep(.020,.034,abs(y-.15));
	float stud = 1.-smoothstep(.041,.074,length(vec2(y,min(abs(n.x),abs(n.z)))));
	float badge = 1.-smoothstep(.42,.46,length(n.xy));
	float dash = max(abs(n.x)-(.054+.032*n.y),abs(n.y-.09)-.166);
	float sign_mark = min(dash,length(n.xy-vec2(0.,-.204))-.068);
	float mark = 1.-smoothstep(.0,.020,sign_mark);
	vec3 iron = mix(vec3(.045,.075,.16),vec3(.15,.20,.31),.5+.5*n.y);
	iron *= .59+.41*smoothstep(.11,.14,y);
	vec3 base = mix(iron,vec3(1.,.035,.018),heat);
	base = mix(base,vec3(1.,.62,.08),max(edge,stud));
	base = mix(base,vec3(1.,.54,.055),badge);
	base = mix(base,mix(vec3(.26,.025,.035),vec3(.98,.025,.008),heat),
		1.-smoothstep(.33,.36,length(n.xy)));
	base = mix(base,vec3(1.,.98,.83),mark);
	if (!OUTPUT_IS_SRGB) { base=pow(base,vec3(2.2)); }
	ALBEDO = base*.88;
	EMISSION = base*(.26+.48*heat+.28*mark);
	ROUGHNESS = .26;
}
"""
		var parts:=Pickup.Parts.new()
		parts.star(Vector3.ZERO,1.,4,Color("#fff68e"))
		_ember_mesh=parts.finish(true)
		parts=Pickup.Parts.new()
		for i in 24:
			var edge:=Vector3.RIGHT.rotated(Vector3.UP,TAU*i/24.)
			var next:=Vector3.RIGHT.rotated(Vector3.UP,TAU*(i+1)/24.)
			parts.tri(Vector3.ZERO,edge,next,Color(.05,.08,.15,.32),Vector3.UP)
		_shadow_mesh=parts.finish(true)
	_shell.mesh=_shell_mesh
	_heat.shader=_paint
	_shell.material_override=_heat
	add_child(_shell)
	_shadow.mesh=_shadow_mesh
	_shadow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shadow)
	_fuse=Pickup.make_fuse()
	add_child(_fuse)
	for i in 3:
		var spark:=MeshInstance3D.new()
		spark.mesh=_ember_mesh
		spark.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_embers.append(spark)
		add_child(spark)


# Integrate a rising beat frequency so the flash stays in phase on pickup,
# release, reflection and late joins. The last pulse peaks at detonation.
static func pulse(age:float) -> float:
	var t:=clampf(age/Game.BOMB_FUSE,0.,1.)
	var beats:=4.6*t+3.4*t*t*t
	var flash:=.5+.5*cos(TAU*beats)
	return flash*flash


static func radius(age:float) -> float:
	return Pickup.BOMB_SIZE*(.968+.074*pulse(age))


func _toward(cam:Camera3D) -> Basis:
	var v:=cam.global_position-global_position
	return Basis.looking_at(v,Vector3.UP,true) if v.length_squared()>.0001 and absf(v.normalized().y)<.999 else cam.global_basis


func show_held(actor, age:float, cam:Camera3D) -> void:
	visible=true
	_shadow.visible=false
	_previous=-1.
	var head:MeshInstance3D=actor._head
	var extent:=head.global_basis.transposed().y.length()
	var bob:=.036*sin(age*9.)+.042
	var lift:=extent+radius(age)+bob
	var offset:=Vector3.UP*lift
	# At low ceilings or while lifting a frozen rival, use the back instead.
	var cap:=Cover.ceiling(actor.global_position,actor.global_position.y+1.7)
	if actor._lifting or head.global_position.y+lift+radius(age)>cap:
		offset=-actor._rig.global_basis.z.normalized()*lift+Vector3.UP*.12
	global_position=head.global_position+offset
	_spin=_toward(cam)*Basis(Vector3.BACK,.14*sin(age*5.))
	_draw_fuse(cam,age,.12*cos(age*6.),0.)


func show_projectile(b:Game.Bomb, cam:Camera3D, lead:float=0.) -> void:
	visible=true
	var age:=minf(Game.BOMB_FUSE,b.age+lead)
	var center:=b.position(lead)
	var travel:=center-global_position
	var dt:=age-_previous
	global_position=center
	var hits:=b.bounces(lead)
	var rolling:=b.grounded(lead)
	var speed:=b.speed(lead)
	# The view pool is compacted on explosion. Reset rotation/history if
	# this slot has been reused for a different flight.
	if _owner!=b.owner or _launch!=b.thrown_at or dt<-.001 or dt>.18 or travel.length_squared()>9.:
		_spin=_toward(cam)
		_impact=-1.
	elif dt>0.:
		var axis:=Vector3.UP.cross(travel)
		if axis.length_squared()>.000001:
			var angle:=travel.length()/Pickup.BOMB_SIZE
			if not rolling:
				angle=minf(angle,dt*(9. if b.mode>=Game.Bomb.BAT else 6.))
			_spin=(Basis(axis.normalized(),angle)*_spin).orthonormalized()
		if hits>_contacts:
			_impact=age
	_owner=b.owner
	_launch=b.thrown_at
	_previous=age
	_contacts=hits
	var squash:=1.-smoothstep(.0,.13,age-_impact)
	var drag:=clampf(speed.dot(cam.global_basis.x)*.028,-.42,.42)
	_draw_fuse(cam,age,drag+.26*squash,squash)
	# A separate contact shadow keeps the height of each hop readable.
	var floor_y:=Cover.floor_at(center,center.y-Game.BOMB_RADIUS+.06,Game.BOMB_RADIUS)
	var height:=maxf(0.,center.y-floor_y-Game.BOMB_RADIUS)
	var normal:=Vector3.UP
	if floor_y<Game.level(center)+.08:
		var dx:=Vector3.RIGHT*.08
		var dz:=Vector3.BACK*.08
		normal=Vector3(Game.level(center-dx)-Game.level(center+dx),.16,
			Game.level(center-dz)-Game.level(center+dz)).normalized()
	_shadow.visible=true
	_shadow.position=Vector3.UP*(floor_y+.04-center.y)
	_shadow.basis=Basis(Quaternion(Vector3.UP,normal))*lerpf(.42,.18,smoothstep(0.,3.,height))


func _draw_fuse(cam:Camera3D, age:float, sway:float, squash:float) -> void:
	var flash:=pulse(age)
	var hurry:=smoothstep(0.,Game.BOMB_FUSE,age)
	_heat.set_shader_parameter("heat",lerpf(.045+.17*hurry,1.,flash))
	var size:=radius(age)
	var stretch:=1.-.18*squash
	var width:=size/sqrt(stretch)
	_shell.basis=Basis.from_scale(Vector3(width,size*stretch,width))*_spin
	# Keep the lit tip above the silhouette even as the shell rolls.
	var eye:=_toward(cam)
	_fuse.basis=eye*Basis(Vector3.BACK,sway+.075*sin(age*29.))* (size/Pickup.BOMB_SIZE)
	_fuse.position=Vector3.DOWN*(size*.17*squash)
	var source:=_fuse.transform*Pickup.FUSE_TIP
	for i in _embers.size():
		var t:=fposmod(age*(3.+.20*i)+i*.333,1.)
		var drift:=Vector3((i-1)*.21,.19+.11*(i%2),.03)
		var scale_by:=.001+(.054+.044*flash+.025*hurry)*sin(t*PI)
		var ember:=_embers[i]
		ember.position=source+eye*(drift*t+Vector3.UP*(.11*sin(t*PI)))
		ember.basis=eye*Basis(Vector3.BACK,TAU*t+i)*scale_by

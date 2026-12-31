extends MeshInstance3D
## A faceted six-sided ice lens in the world, centred on the actual cast.
## Its two hands and near rim share the same basis even on vertical shots.
const Rules=preload("res://scripts/sim/match.gd")
const Fx=preload("res://scripts/vfx/skill_fx.gd")
const SHADER:="""
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform float power = 0.0;
uniform float pulse = 0.0;
uniform float opacity = 1.0;
varying vec2 local;
void vertex(){
	local=VERTEX.xy;
}
void fragment(){
	vec2 p=local;
	vec2 cell=abs(p);
	float d=max(cell.x,dot(cell,vec2(.5,.8660254)))/.8660254;
	float r=length(p);
	float edge=1.-smoothstep(.008,.033,1.-d);
	float cut=1.-smoothstep(.004,.015,abs(d-.81));
	float bevel=smoothstep(.78,.82,d);
	float slash=1.-smoothstep(.015,.16,abs(dot(p,vec2(.85,.52))-pulse));
	float flare=pow(max(0.,1.-r),4.);
	float a=atan(p.y,p.x)+1.570796;
	float phi=mod(a+.523599,1.047198)-.523599;
	vec2 q=vec2(cos(phi),abs(sin(phi)))*r;
	float stem=1.-smoothstep(.008,.022,q.y);
	float fork=1.-smoothstep(.009,.021,abs(q.y-(q.x-.31)*.78));
	float frost=max(stem,(1.-smoothstep(.095,.115,q.y))*fork)* (1.-smoothstep(.47,.54,r));
	float rib=(1.-smoothstep(.0,.009,q.y))*(1.-smoothstep(.8,.83,d));
	vec3 blue=mix(vec3(.02,.29,.97),vec3(.20,.87,1.),COLOR.r);
	vec3 col=mix(blue,vec3(.78,.99,1.),bevel*COLOR.g+.38*slash);
	float bright=clamp(edge+cut*.86+rib*.41+frost+flare+slash*.27,0.,1.);
	ALBEDO=mix(col,vec3(.95,1.,1.),bright);
	ALPHA=opacity*clamp(.37+.14*power+.24*bevel+.55*bright+.14*slash+.22*flare,0.,.98);
}
"""
static var _shape:ArrayMesh
static var _shader:Shader
var _paint:=ShaderMaterial.new()
var _held:=false
var _charge:=0.

func _init() -> void:
	if not _shape:
		_shader=Shader.new()
		_shader.code=SHADER
		var surface:=SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 6:
			var a:=Vector3.UP.rotated(Vector3.BACK,i*TAU/6.)
			var b:=Vector3.UP.rotated(Vector3.BACK,(i+1)*TAU/6.)
			var inset_a:=a*.81+Vector3.BACK*.115
			var inset_b:=b*.81+Vector3.BACK*.115
			surface.set_color(Color(.16+.15*i,.0,0.))
			for v:Vector3 in [Vector3.BACK*.16,inset_a,inset_b]:
				surface.add_vertex(v)
			surface.set_color(Color(.94 if i%2 else .46,.95,0.))
			for v:Vector3 in [a,b,inset_a]:
				surface.add_vertex(v)
			surface.set_color(Color(.18,.54,0.))
			for v:Vector3 in [b,inset_b,inset_a]:
				surface.add_vertex(v)
		_shape=surface.commit()
	mesh=_shape
	_paint.shader=_shader
	_paint.render_priority=4
	material_override=_paint
	cast_shadow=SHADOW_CASTING_SETTING_OFF
	hide()

func reset() -> void:
	hide()
	_held=false

func sample(f:Rules.Fighter,actor:Node3D,clock:float) -> void:
	var firing:=not f.cast_pending
	var elapsed:=f.cast_length-Rules.ICE_CHARGE_MIN-f.cast
	if f.skin!=3 or f.dead>0. or f.frozen>0. or (firing and (not _held or f.cast<=0. or elapsed<-.001 or elapsed>.18)):
		reset()
		return
	if not firing:
		_charge=f.ice_charge
		_held=_charge>=Rules.ICE_CHARGE_MIN
	var gather:=smoothstep(.13,.39,_charge)
	if gather<=0.:
		hide()
		return
	var power:=clampf(_charge/Rules.ICE_CHARGE_FULL,0.,1.)
	var axis:=Rules.skill_axis(f)
	var right:=f.facing.cross(Vector3.UP).normalized()
	var up:=right.cross(axis)
	var origin:=f.p+Vector3.UP
	var forward:=Rules.Cover.clearance(origin,axis,Fx.MUZZLE,.04)
	var hub:=origin+axis*forward
	var heat:=smoothstep(.08,.99,power)
	var radius:=(.65+.24*heat+.022*sin(clock*6.7))*gather
	var push:=sin(PI*clampf(elapsed/.16,0.,1.)) if firing else 0.
	var weight:=gather*(1.-smoothstep(.025,.18,elapsed) if firing else 1.)
	# The near glove braces the lower corner. The far glove rises over
	# the brow. Keep a loaded punch in its existing pose.
	for i in 2:
		if f.charging and i!=(1 if f.hand>0 else 0): continue
		var hand:MeshInstance3D=actor._fists[i]
		var upper:=i==1
		var vertical:=.66+radius*.61-.13*smoothstep(.05,.55,-axis.y) if upper else -minf(.44,.20+radius*.36)
		var lateral:=-.32 if upper else .60
		var at:=hub+right*lateral+up*(vertical+.028*sin(clock*4.+PI*i))
		at+=axis*((-.39 if upper else -.07)+.33*push)
		hand.global_position=hand.global_position.lerp(at,weight)
		hand.scale=hand.scale.lerp(Vector3(.235,.256,.238)*(1.+.12*power),weight)
	visible=not firing and forward>.2
	if not visible: return
	# Slight bevel towards the right shoulder keeps the facets readable
	# when looking across the caster. The centre stays on the firing axis.
	var normal:=(-axis+right*.22+up*.08).normalized()
	var tangent:=up.cross(normal).normalized()
	global_transform=Transform3D(Basis(tangent,normal.cross(tangent),normal).scaled(Vector3.ONE*radius),hub)
	_paint.set_shader_parameter("power",power)
	_paint.set_shader_parameter("pulse",sin(clock*2.55)*1.26)
	_paint.set_shader_parameter("opacity",gather)

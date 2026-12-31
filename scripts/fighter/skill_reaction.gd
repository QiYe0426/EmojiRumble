extends RefCounted
## Reactions operate in rig space (+Z forward). The contact force is in
## world space. Nothing here alters gameplay velocity, facing or position.

# A thaw starts from the frozen local transforms, including any pose
# transferred from a close-up. Sample the destination afresh on every frame.
class Thaw:
	const DURATION:=.22
	var elapsed:=0.
	var rig:Transform3D
	var yaw:float
	var target:float
	var head:Transform3D
	var hands:Array[Transform3D]
	var shoes:Array[Transform3D]
	var squint:float
	var flash:float

	func _init(actor) -> void:
		rig=actor._rig.transform
		yaw=actor._rig.rotation.y
		target=yaw
		head=actor._head.transform
		hands=[actor._fists[0].transform,actor._fists[1].transform]
		shoes=[actor._shoes[0].transform,actor._shoes[1].transform]
		squint=actor._paints[0].get_shader_parameter("squint")
		flash=actor._paints[0].get_shader_parameter("flash")

static func _recover(part:Node3D,start:Transform3D,amount:float) -> void:
	if amount<1.:
		part.transform=start if amount<=0. else start.interpolate_with(part.transform,amount)

# Sweep around the cheek towards the live hand instead of blending a
# straight chord through the head, especially when the loaded fist is back.
static func _limb(part:MeshInstance3D,start:Transform3D,held_head:Vector3,head:Vector3,
		live_head:Vector3,guide:Vector3,u:float) -> void:
	var from:=start.origin-held_head
	var to:=part.position-live_head
	_recover(part,start,u)
	if u<=0. or u>=1.: return
	var a:=from.normalized().slerp(guide,u)
	var b:=guide.slerp(to.normalized(),u)
	part.position=head+a.slerp(b,u)*lerpf(from.length(),to.length(),u)

static func thaw(actor,held:Thaw,squint:float,flash:float) -> void:
	var t:=held.elapsed/Thaw.DURATION
	var relax:=smoothstep(.0,1.,t)
	# Unwrap the live direction so a turn across +/-PI cannot flip the rig.
	held.target+=angle_difference(held.target,actor._rig.rotation.y)
	if t<=0.:
		actor._rig.transform=held.rig
	else:
		actor._rig.rotation.y=lerpf(held.yaw,held.target,relax)
	var live:Vector3=actor._head.position
	_recover(actor._head,held.head,relax)
	# The bent knee plants first. The head settles briefly under the
	# fighter's weight, then the hands open as the face relaxes.
	actor._head.position.y+=.077*pow(sin(PI*t),2.)
	for i in 2:
		var sign_x:=float(i*2-1)
		var shoe:MeshInstance3D=actor._shoes[i]
		var floor_y:=shoe.position.y
		_limb(shoe,held.shoes[i],held.head.origin,actor._head.position,live,
			Vector3(.6*sign_x,-.8,0.),smoothstep(.0,.82,t))
		_limb(actor._fists[i],held.hands[i],held.head.origin,actor._head.position,live,
			Vector3.RIGHT*sign_x,smoothstep(.04,1.,t))
		if t>0.:
			shoe.position.y=maxf(shoe.position.y,minf(floor_y,(shoe.basis.transposed()*Vector3.UP).length()))
			_clear_face(actor._head,actor._fists[i],i)
	actor._paints[0].set_shader_parameter("squint",lerpf(held.squint,squint,relax))
	actor._flash=lerpf(held.flash,flash,relax)
	for mat in actor._paints:
		mat.set_shader_parameter("flash",actor._flash)

static func _place(part:MeshInstance3D,p:Vector3,basis:Basis,w:float) -> void:
	var pose:=Transform3D(basis,p)
	part.transform=pose if w>=1. else part.transform.interpolate_with(pose,w)

static func apply(actor,skin:int,direction:Vector3,w:float,t:float,velocity:Vector3) -> void:
	var rig:Node3D=actor._rig
	var axes:=rig.global_basis if rig.is_inside_tree() else rig.basis
	var force:=axes.orthonormalized().transposed()*direction.normalized()
	var ray:=Vector3(force.x,0.,force.z).normalized()
	if ray.is_zero_approx():
		ray=Vector3.BACK if skin==5 else Vector3.FORWARD
	var cross:=Vector3.UP.cross(ray)
	# Keep the left and right hands on their own side during the blend.
	var side:Vector3=cross if cross.x>=0. else -cross
	# Victims of the same wave can be launched at very different speeds.
	# A steep launch lifts the heels. A fast level hit flattens the torso.
	var speed:=Vector2(velocity.x,velocity.z).length()
	var drive:=smoothstep(8.,51.,speed)
	var lift:=smoothstep(.0,18.,velocity.y)
	var loaded:MeshInstance3D
	var radius:=0.
	if skin!=3 and actor._halo.visible and actor._stored_power>0.:
		loaded=actor._fists[1 if actor._stored_hand>0 else 0]
		radius=loaded.scale.x
	match skin:
		0: _wave(actor,ray,side,w,t,drive,lift)
		1: _rift(actor,ray,w,t)
		2: _rocket(actor,ray,side,w,t,drive,lift)
		3: _frost(actor,ray,side,w)
		4: _poison(actor,w,t)
		5: _heart(actor,ray,side,force.y,w,t,smoothstep(.0,15.,velocity.length()))
	if loaded and loaded.scale.x<radius:
		loaded.scale*=radius/loaded.scale.x
	for i in 2:
		_clear_face(actor._head,actor._fists[i],i)
		_clear_face(actor._head,actor._shoes[i],i)

# Intermediate poses can send a glove through the cheek as the upper body
# turns. Separate the two ellipsoids on the plane normal to their centres.
# Where a shoe cannot move further down, let it slide along the ground.
static func _clear_face(head:MeshInstance3D,part:MeshInstance3D,i:int) -> void:
	var offset:=part.position-head.position
	var normal:=offset.normalized()
	var side:=Vector3(offset.x,0.,offset.z).normalized()
	if side.is_zero_approx(): side=Vector3.RIGHT*float(i*2-1)
	if normal.y<-.84 or normal.is_zero_approx():
		normal=(side*.56-Vector3.UP*.83).normalized()
	var radius:=(head.basis.transposed()*normal).length()+(part.basis.transposed()*normal).length()
	var gap:=radius-normal.dot(offset)
	if gap<=0.: return
	var move:=normal*gap
	var lowest:=minf(part.position.y,(part.basis.transposed()*Vector3.UP).length())
	if part.position.y+move.y<lowest:
		move.y=lowest-part.position.y
		move+=side*((gap-move.dot(normal))/normal.dot(side))
	part.position+=move

# The wave tips the entire upper body away from the epicentre. Both feet
# lag the head, with the same tilt held throughout the unsteerable flight.
static func _wave(a,ray:Vector3,side:Vector3,w:float,t:float,drive:float,lift:float) -> void:
	var tilt:=Basis(Vector3.UP.cross(ray),.64+.36*drive+.13*sin(19.*t)*exp(-5.*t))
	var head:=Vector3.UP*(.19+.15*lift)+tilt.y*.94
	var lead:=signf(ray.x) if absf(ray.x)>.1 else (-1. if a._last_skin%2 else 1.)
	_place(a._head,head,tilt*Basis.from_scale(Vector3(.71,.68,.68)),w)
	for i in 2:
		var s:=float(2*i-1)
		var drag:=.18+.23*drive+.08*sin(t*11.+s)
		var arm:=side*(s*.93)+Vector3.UP*(.94+.24*s*lead+.21*lift)-ray*drag
		_place(a._fists[i],arm,Basis.from_scale(Vector3.ONE*.235),w)
		var foot:=side*(s*.33)+Vector3.UP*(.35+s*lead*.11+.19*lift)-ray*(.16+s*lead*.18+.23*drive)
		_place(a._shoes[i],foot,tilt*Basis.from_scale(Vector3(.22,.18,.31)),w)

# Fold into the rotating seam. Preserve the existing tapered cheek and
# the measured curved motion supplied by set_pull.
static func _rift(a,ray:Vector3,w:float,t:float) -> void:
	var spin:=Basis(ray,w*(.47+.4*sin(t*23.)))
	var head:MeshInstance3D=a._head
	head.basis=spin*head.basis
	for i in 2:
		var glove:MeshInstance3D=a._fists[i]
		var foot:MeshInstance3D=a._shoes[i]
		glove.position=head.position+spin*(glove.position-head.position)-ray*(.24*w)
		foot.position-=ray*(.16*w)
		foot.position.y+=w*(.12+.19*i)

# The rocket throws one shoulder up first, then rolls the target around
# the launch axis. The opposite heel and glove lead the rotation.
static func _rocket(a,ray:Vector3,side:Vector3,w:float,t:float,drive:float,lift:float) -> void:
	var turn:=.43+.48*drive+1.89*smoothstep(.0,.39-.13*drive,t)
	var roll:=Basis(ray,turn)
	var pitch:=Basis(Vector3.UP.cross(ray),.32+.57*smoothstep(.0,.18,t))
	var recoil:=.19*sin(PI*smoothstep(0.,.21,t))
	var head:=Vector3.UP*(1.03+.11*lift)+ray*(.29+recoil)
	_place(a._head,head,roll*pitch*Basis.from_scale(Vector3(.65,.76,.67)),w)
	for i in 2:
		var s:=float(i*2-1)
		var arm:=head+roll*(side*(s*.85)+Vector3.UP*(s*.35))-ray*.48
		_place(a._fists[i],arm,Basis.from_scale(Vector3.ONE*.236),w)
		var foot:=head+roll*(side*(s*.36)-Vector3.UP*.68)-ray*(.69+.16*s)
		foot.y=maxf(.25,foot.y)
		_place(a._shoes[i],foot,roll*pitch*Basis.from_scale(Vector3(.225,.185,.315)),w)

# An arrested flinch with one knee tucked and one glove near the face.
# Keep the silhouette inside the block even when carried at an angle.
static func _frost(a,ray:Vector3,side:Vector3,w:float) -> void:
	var tilt:=Basis(Vector3.UP.cross(ray),.39)*Basis(Vector3.FORWARD,.18)
	var head:=Vector3.UP*1.02+ray*.18
	_place(a._head,head,tilt*Basis.from_scale(Vector3(.678,.648,.64)),w)
	for i in 2:
		var s:=float(i*2-1)
		var arm:=side*(s*.56)+Vector3.UP*(1.07+s*.36)-ray*.52
		_place(a._fists[i],arm,Basis.from_scale(Vector3.ONE*.205),w)
		var foot:=side*(s*.31)+Vector3.UP*(.35-s*.12)-ray*(.21-s*.16)
		_place(a._shoes[i],foot,tilt*Basis.from_scale(Vector3(.21,.17,.27)),w)
	a._paints[0].set_shader_parameter("squint",.85*w)

# Short coughing spasms bend the face towards a raised glove. Poison does
# not move the feet or replace a kick, a held charge or a cast.
static func _poison(a,w:float,t:float) -> void:
	var cough:=pow(.5+.5*cos(t*35.),2.)
	var bend:=Basis(Vector3.RIGHT,.43+.23*cough)*Basis(Vector3.FORWARD,.14*sin(t*16.))
	var head:=Vector3(.07*sin(t*16.),.92-.08*cough,.18)
	_place(a._head,head,bend*Basis.from_scale(Vector3(.71,.62,.71)),w)
	_place(a._fists[0],head+Vector3(-.28,-.36,.79),Basis.from_scale(Vector3.ONE*.223),w)
	_place(a._fists[1],Vector3(.89,.48+.13*cough,-.23),Basis.from_scale(Vector3.ONE*.215),w)
	a._paints[0].set_shader_parameter("squint",w*(.38+.51*cough))

# The heart leads with the hands. Lean from the feet towards the source,
# with the toes trailing and a vertical reach for high or low casters.
static func _heart(a,ray:Vector3,side:Vector3,vertical:float,w:float,t:float,pull:float) -> void:
	var tilt:=Basis(Vector3.UP.cross(ray),.54+.21*pull+.06*sin(t*14.))
	var head:=Vector3.UP*(.18+.11*vertical)+tilt.y*.95
	_place(a._head,head,tilt*Basis.from_scale(Vector3(.68,.72,.67)),w)
	for i in 2:
		var s:=float(i*2-1)
		var arm:=head+side*(s*.68)+ray*(.76+s*.055+.12*pull)+Vector3.UP*(.39*vertical+s*.09-.13)
		_place(a._fists[i],arm,Basis.from_scale(Vector3.ONE*.229),w)
		var foot:=side*(s*.28)+Vector3.UP*(.28+s*.04)-ray*(.28+s*.16+.14*pull)
		_place(a._shoes[i],foot,tilt*Basis.from_scale(Vector3(.21,.177,.32)),w)

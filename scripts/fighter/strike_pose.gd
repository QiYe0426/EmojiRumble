extends RefCounted
## Sample the attack from the same extension that drives the contact test.
## All offsets here are in the fighter's facing frame, with +Z forward.
const Rules = preload("res://scripts/sim/match.gd")
# Midpoints on the outbound arc. The second blow crosses the first.
const OPEN := [
	Vector3(0.36,-0.42,0.10), Vector3(0.86,0.24,0.14),
	Vector3(0.43,0.98,0.03), Vector3(0.07,0.035,0.08),
	Vector3(1.11,0.05,0.26), Vector3(0.63,0.64,0.05)]
const CROSS := [
	Vector3(0.84,0.18,0.14), Vector3(0.46,-0.37,0.09),
	Vector3(0.82,0.18,0.09),Vector3(0.21,0.41,0.12),
	Vector3(0.85,0.73,0.13), Vector3(0.57,-0.34,0.16)]
var bend := Vector3.ZERO
var kicking := false
var _hand := 0
var _combo := 0
var _kind := 0
var _air := false
var _dash := false
var _grab := false
var quick := false
var combo: int:
	get: return _combo if _hand != 0 else 0
var heavy: bool:
	get: return _hand != 0 and _kind != 0
var airborne: bool:
	get: return _hand != 0 and _air
var dashing: bool:
	get: return _hand != 0 and _dash
var grabbing: bool:
	get: return _hand != 0 and _grab

func sample(f: Rules.Fighter) -> void:
	# A moving intercept may change from fist to foot during anticipation.
	kicking=f.fist>0. and f.strike_kick
	if f.fist <= 0:
		_hand = 0
		quick = false
		return
	if _hand == f.hand:
		return
	# Cache the intended swing. A miss doesn't advance the combat counter,
	# and a landing midway through a swing must not change its trajectory.
	_hand = f.hand
	_kind = f.strike_kind
	_dash = f.lunge > 0
	_air = not f.grounded
	_grab = f.strike_delay <= 0
	quick = f.strike_delay < 8.5 / 60. or f.strike_angle <= 0.
	_combo = (1+f.combo%3 if f.combo_left>0 else 1) if f.punch_pending else f.combo
	bend = CROSS[f.skin] if _combo == 2 else OPEN[f.skin]
	if _combo == 3:
		bend = bend*0.48 + Vector3(0.63,-0.32,0.05)
	if _air:
		bend.y = 0.65 + absf(bend.y)*0.55
	if _kind == 1:
		bend.x *= 1.15
		bend.y += 0.32 if bend.y >= 0 else -0.10
	if _dash:
		bend *= Vector3(0.55,0.41,1.0)
	if _kind == 2:
		bend = Vector3(0.57,1.34,0.27)
	bend.x *= _hand


func kick_ball(actor, hand:int, pull:float, u:float, returning:bool, center:Vector3) -> void:
	var lead:=1 if hand>0 else 0
	var toe:MeshInstance3D=actor.shoes[lead]
	var plant:MeshInstance3D=actor.shoes[1-lead]
	var head:MeshInstance3D=actor.head
	var side:=Vector3.RIGHT*hand
	var wave:=sin(PI*u)
	var follow:=wave if returning else 0.
	var wind:=pull*(1.-u)
	# Pull the kicking heel back, lean over the support foot and swing the
	# opposite hand through. The boot sweeps low, then follows through high.
	head.position+=side*(.18*wind-.17*u)+Vector3(0.,.18*wind+.24*u+.08*follow,-.52*u)
	head.basis=Basis.from_euler(Vector3(.43*wind-.56*u,hand*(.48*wind-.48*u),
		hand*(.36*u-.26*wind)))*head.basis
	plant.position-=side*.13*u
	plant.position.z+=.20*wind
	plant.rotation.y-=hand*.52*u
	var anchor:=side*lerpf(.27,.75,1.-smoothstep(.4,1.6,center.length()))+Vector3.UP*.34
	var ray:=(center-anchor).normalized()
	if ray.is_zero_approx():
		ray=Vector3.BACK
	var aim:=center-ray*.82
	aim.y=maxf(aim.y,.27)
	toe.position=toe.position.lerp(aim,u)
	toe.position+=side*(.27*wind+.31*wave)+Vector3(0.,.47*wind+.13*wave+.42*follow,-.94*wind+.17*follow)
	toe.scale=toe.scale.lerp(Vector3(.295,.253,.37),u)
	toe.rotation+=Vector3(.83*wind-.35*u-.49*follow,atan2(ray.x,ray.z)*u,hand*.32*wave)
	var arm:MeshInstance3D=actor.fists[lead]
	var counter:MeshInstance3D=actor.fists[1-lead]
	arm.position+=side*.25*u+Vector3(0.,.29*wind+.41*u,.53*wind-.67*u)
	counter.position-=side*.24*wind
	counter.position+=Vector3(0.,.26*wind+.49*u,-.48*wind+.64*u)


func apply(actor, skin: int, hand: int, pull: float, u: float, returning: bool, kick: float) -> void:
	var head: MeshInstance3D = actor.head
	var lead := 1 if hand>0 else 0
	var glove: MeshInstance3D = actor.fists[lead]
	var free: MeshInstance3D = actor.fists[1-lead]
	var front: MeshInstance3D = actor.shoes[lead]
	var rear: MeshInstance3D = actor.shoes[1-lead]
	var wave := sin(PI*u)
	var follow := wave if returning else 0.0
	var whip := wave-follow
	var heavy := _hand != 0 and _kind != 0
	var finish := _hand != 0 and _combo == 3
	var amplitude := 1.0 + (0.34*smoothstep(0.0,0.38,u) if heavy or finish else 0.0)
	var throw_pose := _hand != 0 and _grab
	var lift := _hand != 0 and _air
	var thrust := _hand != 0 and _dash
	# Poses overlap at extension. Negative follow-through carries the arm
	# across the cheek before it returns to guard, even on a missed blow.
	var elbow := Vector3(0.0,0.0,0.0)
	var wind := pull*(1.0-u)
	var bow := 0.32*wind
	var rise := 0.0
	var pitch := 0.0
	var turn := 0.0
	var tilt := 0.0
	var stride := 0.0
	var lift_heel := 0.0
	var squash := 0.0
	var across := 0.0
	var back := Vector3.ZERO
	var return_arc := Vector3(0.19*hand,-0.17,0.04)
	match skin:
		0: # Spring off both toes into a rising scoop.
			elbow = Vector3(-0.09,-0.32,0.08)
			rise = 0.255*u + 0.14*follow
			squash = 0.16*u-0.15*wind-0.07*follow
			pitch = 0.32*wind - 0.27*u
			tilt = 0.16*whip-0.22*follow
			lift_heel = 0.32*u
			stride = 0.17*u
			back = Vector3(0.09,0.32,-0.16)*u
			return_arc = Vector3(0.12*hand,0.49,0.03)
		1: # Crouching cross with a fast hip pivot and trailing claw.
			elbow = Vector3(0.25,0.13,-0.05)
			turn = 0.37*wind - 0.46*u - 0.24*follow
			tilt = -0.34*wind+0.38*u
			pitch = 0.25*whip
			across = 0.23*wind-0.18*u
			rise = -0.13*u+0.11*follow
			squash = -0.16*u+0.06*follow
			back = Vector3(0.27,0.18,-0.59)*u
			stride = 0.34*u
			lift_heel = 0.15*u
			return_arc = Vector3(-0.37*hand,-0.14,0.11)
		2: # Wind the glove above the eyes and plant the lead foot.
			elbow = Vector3(0.05,0.68,0.18)
			pitch = -0.42*wind+0.49*u-0.26*follow
			turn = 0.23*wind-0.21*u
			rise = 0.18*wind+0.10*whip-0.11*u
			squash = 0.11*wind - 0.16*u
			stride = 0.33*u
			front.position.y += 0.36*wind + 0.20*whip
			back = Vector3(0.04,-0.25,-0.37)*u
			return_arc = Vector3(0.43*hand,-0.31,0.12)
		3: # Narrow fencing line, rear arm straight out for balance.
			elbow = Vector3(-0.14,0.24,-0.22)
			tilt = -0.24*wind+0.18*u
			pitch = -0.14*wind+0.30*u
			turn = 0.16*wind-0.32*u
			across = -0.19*u
			squash = 0.12*wind-0.07*u
			stride = 0.51*u
			back = Vector3(0.28,0.31,-0.66)*u
			return_arc = Vector3(0.49*hand,0.27,0.0)
		4: # Loose, wide backhand. Hands lead the turn, feet catch up.
			elbow = Vector3(0.26,-0.16,-0.10)
			turn = 0.56*wind-0.67*u-0.19*follow
			tilt = 0.41*wind-0.51*u+0.29*follow
			across = 0.25*wind-0.28*u
			rise = 0.15*whip+0.13*follow
			stride = 0.09*u
			lift_heel = 0.37*u
			back = Vector3(0.36,0.16,-0.07)*u
			return_arc = Vector3(-0.50*hand,0.47,0.14)
		5: # A skipping palm strike with the rear leg kicked up.
			elbow = Vector3(-0.16,0.47,0.25)
			tilt = -0.32*wind+0.47*u
			pitch = 0.25*whip-0.16*u
			turn = -0.22*u
			rise = 0.23*whip+0.21*u+0.08*follow
			lift_heel = 0.60*u
			stride = 0.16*u
			back = Vector3(-0.42,0.37,0.79)*u
			return_arc = Vector3(0.40*hand,0.32,0.10)
	if throw_pose:
		# Grasp the two sides of the opponent, then open upward.
		free.position = free.position.lerp(glove.position-Vector3.RIGHT*hand*0.88,u)
		glove.position.x += hand*0.39*u
		glove.position.y += 0.73*follow
		free.position.y += 0.73*follow
		pitch -= 0.59*follow
		turn = 0.0
	elif finish:
		rise += 0.20*u
		pitch -= 0.41*u
		lift_heel += 0.25*u
		turn -= 0.29*follow
	if thrust:
		pitch += 0.34*u
		squash -= 0.12*u
		head.position.z += 0.18*u
		lift_heel += 0.19*u
	if lift:
		# Scissor the legs and tip the body over the airborne contact plane.
		tilt += 0.59*whip-0.18*follow
		pitch += 0.40*u
		front.position += Vector3(-0.10*hand,0.30,0.48)*u
		rear.position += Vector3(0.12*hand,0.26,-0.33)*u
	if heavy:
		squash -= 0.11*whip
		pitch += 0.16*whip
		glove.scale *= 1.0+0.11*u
	if _kind == 2 and _hand != 0:
		# Only the swinging hand lifts the hammer. The opposite glove can
		# already be winding up as the previous blow enters recovery.
		var weight := smoothstep(0.0,0.27,u)
		elbow = elbow.lerp(Vector3(0.08,0.71,0.24),weight)
		pitch = lerpf(pitch,-0.37*wind + 0.46*u,weight)
	# Lean away from the target and open the guard before snapping forward.
	# Wind vanishes at contact, including on a charged or elevated punch.
	turn += .23*wind
	tilt -= .11*wind
	head.position += Vector3(hand*across,rise-0.105*wind,0.11*u-bow+0.08*whip)*amplitude
	var stretch := clampf(1.0+squash*amplitude,0.68,1.30)
	var width := 1.0/sqrt(stretch)
	var pose := Basis.from_euler(Vector3(pitch,turn*hand,tilt*hand))
	head.basis = pose * Basis.from_scale(Vector3(width,stretch,width)) * head.basis
	front.position += Vector3(hand*.10*wind,.0,stride-.16*wind)
	front.rotation.x -= 0.33*whip-0.14*follow
	rear.position += Vector3(-hand*0.10*u,lift_heel,-0.63*stride-0.14*wind)
	rear.rotation += Vector3(1.29*lift_heel,hand*0.58*u,-hand*0.24*whip)
	free.position += Vector3(-hand*back.x,back.y,back.z) + Vector3(-hand*.08,.15,.30)*wind
	glove.position += Vector3(hand*(elbow.x+.28),elbow.y+.23,elbow.z-.40)*wind + bend*whip + return_arc*follow
	glove.scale *= 1.+.12*wind
	if not _air:
		glove.position.y = maxf(glove.position.y,0.24)
	# Rotate the stretched glove toward the tangent of its actual swing.
	var path := Vector3(-hand*0.8,0.24,2.4)+(return_arc if returning else bend)*(PI*cos(PI*u))
	glove.rotation = Vector3(-atan2(path.y,Vector2(path.x,path.z).length()),atan2(path.x,path.z),0)*wave
	if kick > 0:
		rear.position.z -= kick*0.15
		free.position.y += kick*0.15

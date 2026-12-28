extends SceneTree
## Godot --headless --path EmojiRumble --script res://tests/strike_matrix.gd
## Sample rig-local trajectories independently of rendering and root motion.
const Rules = preload("res://match.gd")
const View = preload("res://fighter_view.gd")
const RATE := 480.0
const MODES := ["jab","heavy","rush","hammer","charged rush"]
enum { JAB, HEAVY, RUSH, HAMMER, CHARGED_RUSH }

var game := Rules.new()
var errors := 0
var cases := 0
var samples := 0
var label := ""
var max_step := 0.0
var max_error := 0.0
var paths: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, reason: String) -> void:
	if ok:
		return
	errors += 1
	if errors <= 18:
		printerr("FAIL ",label," ",reason)


func _run() -> void:
	quit(2)
	for skin in Rules.COUNT:
		var actor := View.new()
		root.add_child(actor)
		actor.setup(skin)
		actor.position = Vector3(0.65,0.0,-0.62)
		for air in [false,true]:
			for hand: int in [-1,1]:
				_held_jab(actor,skin,hand,air,false)
				_held_jab(actor,skin,hand,air,true)
				for mode in MODES.size():
					for combo in range(1,4):
						for near in [false,true]:
							_swing(actor,skin,hand,air,mode,combo,near)
		actor.free()
	_check_paths()
	print("Strike matrix: %d cases, %d poses, %d failures, largest step %.4f m at %.0f Hz, contact error %.6f m" %
		[cases,samples,errors,max_step,RATE,max_error])
	quit(1 if errors else 0)


func _pose(actor: View, f: Rules.Fighter, point: Vector3, dt := 0.0) -> void:
	var p := Rules.punch_pose(f)
	var dash := maxf(f.lunge/0.22,f.dash/0.145)
	actor.stroke.sample(f)
	actor.animate_pose(dt,f.facing,0,not f.grounded,p.x,f.hand,dash,0,f.power,
		f.strike_reach,false,0,false,0,dt,p.y,Vector3.ZERO,-1.0,point,f.punch_pending)
	samples += 1


func _swing(actor: View, skin: int, hand: int, air: bool, mode: int, combo: int, near: bool) -> void:
	var charged := mode==HEAVY or mode==CHARGED_RUSH
	var rushing := mode==RUSH or mode==CHARGED_RUSH
	label = "%d %s hand=%d combo=%d air=%s near=%s" % [skin,MODES[mode],hand,combo,air,near]
	cases += 1
	var f := Rules.Fighter.new()
	f.id = skin
	f.hand = -hand
	f.grounded = not air
	f.combo = combo-1
	f.combo_left = 0.75 if combo>1 else 0.0
	f.aim = Vector3.BACK.rotated(Vector3.UP,0.71*skin+hand*0.51)
	f.facing = f.aim
	f.hammer = 1.0 if mode==HAMMER else 0.0
	# Settle the lift and landing spring, then hold the locomotion clock
	# fixed to make the exact resting transform reproducible after recovery.
	_pose(actor,f,Vector3.ZERO,0.20)
	_pose(actor,f,Vector3.ZERO)
	var nodes: Array[MeshInstance3D] = [actor._head,actor._fists[0],actor._fists[1],actor._shoes[0],actor._shoes[1]]
	var rest: Array[Transform3D] = []
	for node in nodes:
		rest.append(node.transform)
	f.dash = 0.145 if rushing else 0.0
	f.power = 1.0 if charged else 0.0
	_pose(actor,f,Vector3.ZERO)
	var prior: Array[Vector3] = []
	for node in nodes:
		prior.append(node.position)
	# Use combat's actual frame counts, reach and alternating glove choice.
	game._strike(f)
	var direction := f.facing.rotated(Vector3.UP,(-0.21*hand if near else 0.0))
	var point := direction*(1.35 if near else f.strike_reach-0.82)+Vector3.UP*(1.13 if near else 0.96)
	var start := roundi(f.strike_delay*RATE)
	var last := ceili(Rules.RETURN_TIME*RATE)
	var front := actor._fists[1 if hand>0 else 0]
	var rear := actor._fists[0 if hand>0 else 1]
	var biggest := 0.0
	var worst := 0
	var min_sep := INF
	var rear_side := INF
	var previous_bend := Vector3.ZERO
	var mid := Vector3.ZERO
	for step in range(-start,last+1):
		f.fist = maxf(0.0,Rules.RETURN_TIME-float(step)/RATE)
		f.punch_pending = step<0
		f.lunge = maxf(0.0,0.22-float(step+start)/RATE) if rushing else 0.0
		if step==0:
			f.combo = combo
		_pose(actor,f,point if near else Vector3.ZERO)
		if step==-start:
			previous_bend = actor.stroke.bend
			check(f.hand==hand and actor.stroke.bend.x*hand>0,"windup uses correct side")
		if step==roundi(-0.39*start):
			mid = front.position
		if step==0:
			var error := actor.fist_position(hand).distance_to(actor.global_position+point)
			max_error = maxf(error,max_error)
			check(error<0.002 and front.position.z>rear.position.z+0.35,"selected glove contacts target")
			check(previous_bend.is_equal_approx(actor.stroke.bend),"combo increment changed swing in progress")
		min_sep = minf(min_sep,front.position.distance_to(rear.position))
		rear_side = minf(rear_side,-hand*rear.position.x)
		for j in nodes.size():
			var n := nodes[j]
			var dist := n.position.distance_to(prior[j])
			if dist>biggest:
				biggest = dist
				worst = step
			prior[j] = n.position
			if not n.transform.is_finite() or n.basis.determinant()<=0.00001:
				check(false,"invalid transform at step %d"%step)
				return
	max_step = maxf(max_step,biggest)
	check(biggest<0.30,"step %.3f m at %d relative to contact"%[biggest,worst])
	check(min_sep>0.43,"hands overlap at %.3f m"%min_sep)
	check(rear_side>0.1,"support hand switched sides")
	for j in nodes.size():
		check(nodes[j].transform.is_equal_approx(rest[j]),"limb %d failed to recover"%j)
	if not near and hand==1:
		paths[Vector4i(skin,mode,combo,int(air))] = mid


func _check_paths() -> void:
	# Compare actual glove midpoints, not the lookup tables in strike_pose.
	for skin in Rules.COUNT:
		label = "skin %d"%skin
		var jab: Vector3 = paths[Vector4i(skin,JAB,1,0)]
		for other in skin:
			check(jab.distance_to(paths[Vector4i(other,JAB,1,0)])>0.16,"jab matches skin %d"%other)
		for key: Vector4i in [Vector4i(skin,JAB,2,0), Vector4i(skin,JAB,3,0),
				Vector4i(skin,JAB,1,1),Vector4i(skin,HEAVY,1,0),
				Vector4i(skin,HAMMER,1,0),Vector4i(skin,RUSH,1,0)]:
			check(jab.distance_to(paths[key])>0.10,"indistinguishable from jab: "+str(key))


func _held_jab(actor: View, skin: int, hand: int, air: bool, hammer: bool) -> void:
	# The first fist is retracting while the opposite one starts charging.
	# Inspect both sides of the exact point where extension reaches zero.
	label = "%d held jab hand=%d air=%s hammer=%s"%[skin,hand,air,hammer]
	cases += 1
	var f := Rules.Fighter.new()
	f.id = skin
	f.aim = Vector3.BACK
	f.grounded = not air
	f.hand = -hand
	f.hammer = 2.0 if hammer else 0.0
	_pose(actor,f,Vector3.ZERO,0.20)
	game._strike(f)
	_pose(actor,f,Vector3.ZERO)
	f.fist = Rules.RETURN_TIME
	f.punch_pending = false
	_pose(actor,f,Vector3.ZERO)
	# Derive the end of retraction from the live curve.
	var lo := 0.0
	var hi := Rules.RETURN_TIME
	for i in 20:
		var mid := 0.5*(lo+hi)
		f.fist = Rules.RETURN_TIME-mid
		if Rules.punch_pose(f).x>0:
			lo = mid
		else:
			hi = mid
	var glove := actor._fists[1 if hand<0 else 0]
	var previous := Vector3.ZERO
	for elapsed: float in [lo-0.00001,hi+0.00001]:
		f.fist = maxf(0.0,Rules.RETURN_TIME-elapsed)
		f.power = clampf((f.strike_delay+elapsed-0.135)/(Rules.CHARGE_TIME-0.135),0,1)
		_pose(actor,f,Vector3.ZERO)
		check(actor._halo.visible and actor._halo.position.is_equal_approx(glove.position),"charge belongs to opposite hand")
		if elapsed>=hi:
			var jump := previous.distance_to(glove.position)
			check(jump<0.005,"charging fist jumps %.4f m as the jab finishes"%jump)
		previous = glove.position
	# No residual hammer pose when the previous strike timer expires.
	for remaining: float in [0.00001,0.0]:
		f.fist = remaining
		_pose(actor,f,Vector3.ZERO)
		check(previous.distance_to(glove.position)<0.005,"charge moved when clearing the strike")
		previous = glove.position

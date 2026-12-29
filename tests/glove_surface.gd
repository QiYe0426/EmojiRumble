extends SceneTree
## Verify the actual glove mesh against transformed heads and a round bomb.
## Run with an output folder after -- to save a sample for each distance.
const Actor = preload("res://fighter_view.gd")
const Game = preload("res://match.gd")
const Island = preload("res://island.gd")
const DT := 1./60.
const TOL := .0003
var attacker := Actor.new()
var victim := Actor.new()
var camera := Camera3D.new()
var checks := 0
var failures := 0
var worst := .0
var output := ""


func _initialize() -> void:
	_run.call_deferred()


func check(ok:bool, label:String) -> void:
	checks+=1
	if not ok:
		failures+=1
		if failures<=12:
			printerr("FAIL ",label)


# Independent check: map the fist to a unit ball. Find the nearest point
# on the other ellipsoid by constrained least squares in that frame.
static func _gap(glove:Transform3D, other:Transform3D) -> float:
	var relative := glove.affine_inverse()*other
	var t := relative.basis
	var p := relative.origin
	if (t.inverse()*p).length_squared()<=1.:
		return -1.
	var gram := t.transposed()*t
	var rhs := t.transposed()*-p
	var low := .0
	var high := rhs.length()
	var x := Vector3.ZERO
	for i in 23:
		var a := gram
		var lambda := .5*(low+high)
		a.x.x+=lambda
		a.y.y+=lambda
		a.z.z+=lambda
		x=a.inverse()*rhs
		if x.length_squared()>1.:
			low=lambda
		else:
			high=lambda
	return (p+t*x).length()-1.


func _check_mesh(hand:int, target:Transform3D, contact:bool, label:String) -> void:
	var glove := attacker._fists[1 if hand>0 else 0].global_transform
	var gap := _gap(glove,target)
	check(gap>=-TOL and (not contact or gap<=TOL),label+" target gap "+str(gap))
	check(_gap(glove,attacker._head.global_transform)>=-TOL,label+" through own face")
	if contact:
		worst=maxf(worst,absf(gap))


func _image(label:String, focus:Vector3, axis:Vector3) -> void:
	camera.position=focus+axis*4.58+Vector3.UP*1.31
	camera.look_at(focus)
	camera.fov=41.
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output.path_join(label+".png"))==OK,label)


func _duel(skin:int, hand:int, index:int, frame:Vector3) -> void:
	var label := "skin %d arm %d offset %s"%[skin,hand,frame]
	var yaw := .81*skin
	var forward := Vector3.BACK.rotated(Vector3.UP,yaw)
	var side := Vector3.RIGHT.rotated(Vector3.UP,yaw)
	var delta := frame.rotated(Vector3.UP,yaw)
	attacker.position=Vector3.UP*maxf(0.,-delta.y)
	victim.position=attacker.position+delta
	attacker.scale=Vector3.ONE
	victim.scale=Vector3.ONE*(.82 if index==5 else 1.)
	var hit := Vector3.UP+delta.normalized()*(delta.length()-.58)
	var f := Game.Fighter.new()
	f.fist=Game.RETURN_TIME
	f.hand=hand
	f.skin=skin
	f.grounded=frame.y>=0.
	f.strike_kind=index%3
	f.strike_delay=.15
	attacker.stroke.sample(f)
	var glove := attacker._fists[1 if hand>0 else 0]
	# Sample the tightest gap densely to detect snapping between opposite
	# sides of a face on approach and recovery. Exclude the impact squash.
	var steps := 60 if index==0 else 5
	var dt := .15/steps
	var previous := Vector3.INF
	for i in range(steps*2+1):
		var step := 1.-absf(1.-float(i)/steps)
		var contact := i==steps
		var hurt := .96 if contact else .0
		var recoil := .65 if contact else .0
		victim.animate_pose(dt,-forward,0,frame.y>0.,0,-hand,0,hurt,0,3.2,false,0,false,0,dt,0,
			delta.normalized(),-1.,Vector3.ZERO,false,false,.0,.0,contact)
		attacker.animate_pose(dt,forward,0,frame.y<0.,step,hand,0,0,0,3.65,false,0,false,recoil,dt,0,
			Vector3.ZERO,-1.,hit,false,false,.0,.0,contact)
		var target := victim._head.global_transform
		var original := glove.global_transform
		var clear := _gap(original,target)>TOL and _gap(original,attacker._head.global_transform)>TOL
		attacker.stop_glove(hand,victim._head,contact)
		_check_mesh(hand,target,contact,label)
		if index==0 and i>0 and i!=steps and i!=steps+1:
			check(previous.distance_to(glove.global_position)<.30,label+" snapped at step "+str(i))
		previous=glove.global_position
		if not contact and clear:
			check(glove.global_transform.is_equal_approx(original),label+" altered clear swing")
		if contact:
			var frozen := glove.global_position
			attacker.stop_glove(hand,victim._head,true)
			attacker.stop_glove(hand,victim._head,false)
			check(glove.global_position.distance_to(frozen)<.001,label+" drifts in hitstop")
			if skin==2 and hand==1 and not output.is_empty():
				await _image("contact"+str(index),attacker.position+delta*.5+Vector3.UP,side)
		check(target==victim._head.global_transform,label+" moved victim")


func _bomb() -> void:
	var center := Vector3(0.,1.16,2.2)
	var radius := .39
	var target := Transform3D(Basis.from_scale(Vector3.ONE*radius),center)
	attacker.position=Vector3.ZERO
	victim.visible=false
	for hand in [-1,1]:
		var glove := attacker._fists[1 if hand>0 else 0]
		attacker.animate_pose(DT,Vector3.BACK,0,false,1.,hand,0,0,0,3.7,false,0,false,0,DT,0,
			Vector3.ZERO,-1.,center)
		glove.global_position=center
		attacker.stop_glove_at_ball(hand,center,radius,true)
		_check_mesh(hand,target,true,"bomb centre")
		glove.global_position=center-Vector3.BACK*.2
		attacker.stop_glove_at_ball(hand,center,radius,false)
		_check_mesh(hand,target,false,"bomb approach")
		glove.global_position=attacker._head.global_position
		attacker.stop_glove(hand,null,false)
		check(_gap(glove.global_transform,attacker._head.global_transform)>=-TOL,"swing without a target")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name()!="headless" and not args.is_empty():
		output=args[0]
		DirAccess.make_dir_recursive_absolute(output)
		root.add_child(Island.new())
	for node:Node in [camera,attacker,victim]:
		root.add_child(node)
	camera.current=true
	var frames := [Vector3(0,0,1.34),Vector3(0,0,2.6),Vector3(0,1.85,1.92),
		Vector3(.0,-1.65,2.31),Vector3(1.13,.45,1.98),Vector3(-1.2,-.38,2.35)]
	for skin in Game.COUNT:
		attacker.setup(skin)
		victim.setup((skin+1)%Game.COUNT)
		for hand:int in [-1,1]:
			for index in frames.size():
				await _duel(skin,hand,index,frames[index])
	_bomb()
	print("Glove surfaces: ",checks," checks, ",failures," failures, largest gap in glove radii ",worst)
	quit(1 if failures else 0)

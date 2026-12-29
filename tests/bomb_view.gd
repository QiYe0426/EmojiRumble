extends SceneTree
## Godot --headless --audio-driver Dummy --script res://tests/bomb_view.gd
const Actor = preload("res://fighter_view.gd")
const BombView = preload("res://bomb_view.gd")
const Game = preload("res://match.gd")
const Gap = preload("res://tests/glove_surface.gd")
const DT := 1./60.
var actor := Actor.new()
var cam := Camera3D.new()
var view := BombView.new()
var checks := 0
var errors := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok:bool, label:String) -> void:
	checks+=1
	if not ok:
		errors+=1
		if errors<=10:
			printerr("FAIL ",label)

func _run() -> void:
	root.add_child(cam)
	root.add_child(actor)
	root.add_child(view)
	cam.position=Vector3(1.,2.,6.)
	actor.setup(0)
	_held()
	_motion()
	for hand in [-1,1]:
		for distance in [.5,.94,1.65,3.]:
			_kick(hand,distance)
		_air(hand)
	print("Bomb view: ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)

func _held() -> void:
	check(not view.visible,"pooled bomb starts hidden")
	check(Game.BOMB_FUSE==5.,"five-second fuse")
	var early:=0
	var late:=0
	var previous:=1.
	for tick in 301:
		var time:=tick*DT
		view.show_held(actor,time,cam)
		var heat:float=view._heat.get_shader_parameter("heat")
		if previous<.65 and heat>=.65:
			if tick<=120:
				early+=1
			if tick>180:
				late+=1
		previous=heat
		var r:=view._shell.scale.x
		check(r>.41 and r<.46 and is_equal_approx(r,BombView.radius(time)),"subtle live pulse")
		check(view.position.y-r>=actor._head.global_position.y+.68,"rides above the head")
	check(late>early and early>0,"flash accelerates")
	check(not view._shadow.visible,"held ball has no ground shadow")
	check(previous>.99,"bright red on detonation")
	actor.set_pull(Vector3.ZERO,0.,true)
	view.show_held(actor,1.,cam)
	check((view.position-actor._head.global_position).dot(actor._rig.basis.z)<-.98,"back mount while carrying ice")
	actor.set_pull(Vector3.ZERO,0.,false)

func _motion() -> void:
	var f:=Game.Fighter.new()
	f.bomb_age=1.13
	view.show_held(actor,f.bomb_age,cam)
	var old_heat:float=view._heat.get_shader_parameter("heat")
	var b:=Game.bomb_for(f,Vector3.RIGHT,9.)
	view.show_projectile(b,cam)
	check(old_heat==view._heat.get_shader_parameter("heat"),"release keeps live fuse")
	var squash:=0
	var narrowest:=1.
	for tick in 125:
		b.age=b.thrown_at+tick*DT
		view.show_projectile(b,cam,.5*DT)
		narrowest=minf(narrowest,view._shadow.scale.x)
		check(view.position.is_equal_approx(b.position(.5*DT)),"predicted flight centre")
		if view._shell.basis.y.y<0.:
			check(view._fuse.position.y>-.1,"stem stays on top when rotating")
		if b.bounces(.5*DT)>squash:
			squash+=1
			check(view._shell.basis.transposed().y.length()<BombView.radius(b.age)*.89,"elastic landing")
	check(squash==2,"two landing poses")
	check(view._shadow.visible and narrowest<.23 and view._shadow.scale.x>.4,"contact shadow follows height")
	b=Game.bomb_for(f,Vector3.FORWARD,4.)
	b.age+=.35
	view.show_projectile(b,cam)
	var previous:=view._spin
	var last:=view.position
	b.age+=DT
	view.show_projectile(b,cam)
	check(b.grounded() and not previous.is_equal_approx(view._spin),"low throw rolls")
	var turn:=Quaternion(previous).angle_to(Quaternion(view._spin))
	check(absf(turn*BombView.Pickup.BOMB_SIZE-view.position.distance_to(last))<.0001,"roll tracks distance")
	b.age+=1.4
	view.show_projectile(b,cam)
	previous=view._spin
	b.age+=DT
	view.show_projectile(b,cam)
	check(previous.is_equal_approx(view._spin),"stopped bomb stops spinning")

func _kick(hand:int, distance:float) -> void:
	var f:=Game.Fighter.new()
	f.strike_bomb=true
	f.strike_kick=true
	f.fist=Game.RETURN_TIME
	f.hand=hand
	actor.stroke.sample(f)
	var dir:=Vector3.FORWARD.rotated(Vector3.UP,hand*.71)
	var center:=dir*distance+Vector3.UP*Game.BOMB_RADIUS
	var r:=BombView.radius(3.3)
	var ball:=Transform3D(Basis.from_scale(Vector3.ONE*r),center)
	var shoe:=actor._shoes[1 if hand>0 else 0]
	actor.animate_pose(DT,dir,0.,false,0.,hand,0.,0.,0.)
	var old:=actor.foot_position(hand)
	actor.animate_pose(DT,dir,0.,false,0.,hand,0.,0.,0.,3.,false,0.,false,0.,DT,1.,
		Vector3.ZERO,-1.,center,true)
	check((shoe.global_position-old).dot(dir)<-.32,"draws heel back")
	check(Gap._gap(shoe.global_transform,actor._head.global_transform)>=-.0003,"withdrawn foot clears own head")
	actor.animate_pose(0.,dir,0.,false,1.,hand,0.,0.,0.,3.,false,0.,false,0.,DT,0.,
		Vector3.ZERO,-1.,center,false,false,0.,0.,true)
	actor.stop_foot_at_ball(hand,center,r)
	check(absf(Gap._gap(shoe.global_transform,ball))<.0003,"toe touches surface")
	check(Gap._gap(shoe.global_transform,actor._head.global_transform)>=-.0003,"kick clears own head")
	check(shoe.global_position.y>=shoe.global_basis.transposed().y.length()-.005,"toe above ground")
	check((actor.fist_position(hand)-actor.position).dot(dir)<.4,"arms counterbalance")
	var planted:=shoe.global_position
	actor.stop_foot_at_ball(hand,center+dir*.17,r)
	check(shoe.global_position.is_equal_approx(planted),"frozen kick never follows the ball")
	actor.animate_pose(DT,dir,0.,false,.24,hand,0.,0.,0.,3.,false,0.,false,0.,DT,0.,Vector3.ZERO,-1.,center)
	var returning:=shoe.global_position
	actor.stop_foot_at_ball(hand,center+dir*3.,r,false)
	check(returning.is_equal_approx(shoe.global_position),"no dragging on recovery")
	actor.stop_foot_at_ball(hand,center,r,false)
	check(Gap._gap(shoe.global_transform,ball)>=-.0003,"no intersection on recovery")

func _air(hand:int) -> void:
	var f:=Game.Fighter.new()
	f.fist=Game.RETURN_TIME
	f.strike_bomb=true
	f.grounded=false
	f.hand=hand
	actor.stroke.sample(f)
	var center:=Vector3(0.,1.24,-2.7)
	actor.animate_pose(DT,Vector3.FORWARD,0.,true,1.,hand,0.,0.,0.,3.,false,0.,false,
		0.,DT,0.,Vector3.ZERO,-1.,center+Vector3.BACK*.9)
	actor.stop_glove_at_ball(hand,center,.45,true)
	check(actor.fist_position(hand).z< -1.6 and actor.foot_position(hand).z> -1.1,"air hit uses glove")

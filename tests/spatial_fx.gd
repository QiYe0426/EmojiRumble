extends SceneTree
## Reproducible 3D range and pose samples, with optional PNG output after --.

const Rules = preload("res://match.gd")
const Fighter = preload("res://fighter_view.gd")
const Guide = preload("res://aim_guide.gd")
const Telegraph = preload("res://telegraph.gd")
const Poison = preload("res://poison_view.gd")
const Flight = preload("res://exit_trail.gd")
const Momentum = preload("res://momentum.gd")
const Island = preload("res://island.gd")
const STEP := 1./60.

var game := Rules.new()
var actor := Fighter.new()
var target := Fighter.new()
var aim := Guide.new()
var danger := Telegraph.new()
var poison := Poison.new()
var exit := Flight.new()
var smoke := Momentum.new()
var camera := Camera3D.new()
var errors := 0
var checks := 0
var output := ""


func _initialize() -> void:
	_run.call_deferred()


func check(value: bool, message: String) -> void:
	checks+=1
	if not value:
		printerr("FAIL ",message)
		errors+=1


func snapshot(label: String) -> void:
	if output.is_empty():
		return
	await RenderingServer.frame_post_draw
	var picture := root.get_texture().get_image()
	check(picture.save_png(output.path_join(label+".png"))==OK,label)


func cast_sample(f: Rules.Fighter, skin: int, progress: float) -> void:
	actor.setup(skin)
	game.set_skin(0,skin)
	f.cast_pending=true
	f.cast_length=Rules.CAST_LENGTH[skin]
	f.cast=f.cast_length-Rules.CAST_DELAY[skin]*progress
	var t := 1.-f.cast/f.cast_length
	actor.animate_pose(STEP,f.facing,0,false,0,1,0,0,0,2.35,false,false,0,STEP,
		0,Vector3.ZERO,t,Vector3.ZERO,false,true)
	danger.update(game,0)
	check(actor._signals.visible and actor._signals.mesh.get_surface_count()==1,"cast anticipation %d"%skin)
	check(danger.mesh.get_surface_count()>0,"visible three-dimensional warning %d"%skin)
	check(actor._head.transform.is_finite() and actor._head.basis.determinant()>.03,"face %d"%skin)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and DisplayServer.get_name()!="headless":
		output=args[0]
		DirAccess.make_dir_recursive_absolute(output)
		root.add_child(Island.new())
	for node: Node in [camera,actor,target,aim,danger,poison,exit,smoke]:
		root.add_child(node)
	camera.current=true
	camera.position=Vector3(7.9,5.5,8.5)
	camera.look_at(Vector3(0,1.,-1.3))
	camera.fov=47.
	game.player_count=2
	game.reset(0)
	var f := game.players[0]
	var other := game.players[1]
	f.p=Vector3(0,0,2.9)
	f.facing=Vector3.FORWARD
	f.grounded=true
	actor.position=f.p
	target.setup(1)
	other.p=Vector3(0,0,-3.7)
	target.position=other.p
	target.animate_pose(STEP,Vector3.BACK,0,false,0,1,0,0,0)
	for skin in Rules.COUNT:
		cast_sample(f,skin,.68)
		await snapshot("cast%d"%skin)
	danger.visible=false
	f.cast_pending=false
	f.cast=0.
	f.p=Vector3.ZERO
	actor.position=f.p
	f.grounded=true
	game.set_skin(0,0)
	actor.setup(0)
	camera.position=Vector3(5.,3.2,4.9)
	camera.look_at(Vector3(0,1.52,-.95))
	for elevation: float in [1.9,-1.9]:
		f.p=Vector3.UP*(.0 if elevation>0. else 1.9)
		actor.position=f.p
		f.grounded=elevation>0.
		other.p=f.p+Vector3(.0,elevation,-2.51)
		target.position=other.p
		aim.update_guide(game,f,(other.p-f.p).normalized(),4.)
		check(aim.locked_id==1 and aim.targets==[1],"elevated target")
		check(aim.mesh.get_surface_count()==1,"contact outline")
		var direction := other.p-f.p
		var cheek := Vector3.UP+direction.normalized()*(direction.length()-.58)
		f.hand=1
		f.fist=Rules.RETURN_TIME
		f.strike_delay=.15
		actor.stroke.sample(f)
		actor.animate_pose(STEP,f.facing,0,not f.grounded,1.,1,.0,.0,.0,3.6,false,false,.0,STEP,
			.0,Vector3.ZERO,-1.,cheek)
		check(actor.fist_position(1).distance_to(f.p+cheek)<.005,"slanted contact at %.1f"%elevation)
		check(actor.position==f.p,"strike must not lift the root")
		f.fist=0.
		actor.stroke.sample(f)
		await snapshot("uppercut" if elevation>0. else "downpunch")
	aim.visible=false
	actor.position=Vector3.ZERO
	target.visible=false
	camera.position=Vector3(2.1,2.4,-4.4)
	camera.look_at(Vector3(0,1.35,0))
	actor.animate_pose(STEP,Vector3.FORWARD,0,false,0,1,0,0,0,2.35,false,false,.0,STEP,
		.0,Vector3.ZERO,-1.,Vector3.ZERO,false,false,.0,Rules.DIVE_RECOVERY*.60)
	check(actor._signals.visible and actor._signals.mesh.get_surface_count()==1,"star ring during recovery")
	await snapshot("stars")
	actor.animate_pose(STEP,Vector3.FORWARD,0,false,0,1,0,0,0)
	check(not actor._signals.visible,"stars clear at recovery end")
	actor.setup(4)
	var cloud := Rules.Cloud.new()
	game.clouds.append(cloud)
	for aerial in [false,true]:
		cloud.p=Vector3.UP*(4.3 if aerial else .0)
		cloud.airborne=aerial
		cloud.pulse=.18
		camera.position=Vector3(5.5,4.5,9.)+cloud.p
		camera.look_at(cloud.p+Vector3.UP*(.0 if aerial else 1.45))
		actor.position=cloud.p-Vector3.UP*(1. if aerial else .0)
		poison.update_clouds(game,.22)
		check(poison.visible and poison._dome.position==cloud.p,"cloud center")
		check(poison._dome.scale==Vector3.ONE*Rules.POISON_RADIUS,"cloud radius")
		check((poison._pool.mesh==null)==aerial,"aerial casts leave no ground spill")
		check(poison._spray.multimesh.visible_instance_count>0,"active vapor")
		await snapshot("orb" if aerial else "dome")
	poison.clear_all()
	actor.setup(2)
	var origin := Vector3(-3.05,0,1.)
	camera.position=Vector3(1,5.,12.5)
	camera.look_at(Vector3(0.,4.5,0.))
	smoke.launch(0,origin+Vector3.UP,2,false)
	for i in 14:
		smoke.trace(0,origin+Vector3.UP+Vector3.RIGHT*i*.45,STEP)
		smoke.advance(STEP,camera)
		# Submit the previous instance buffer before the next pose.
		# A loop that simulates the entire flight in a single render frame
		# can otherwise capture the empty pre-launch GPU buffer.
		if not output.is_empty():
			await process_frame
	check(smoke.flight_scale(0)<.8,"airborne recoil shrinks visibly")
	actor.position=origin+Vector3.RIGHT*13*.45
	actor.scale=Vector3.ONE*smoke.flight_scale(0)
	await snapshot("recoil")
	for i in 32:
		smoke.trace(0,origin+Vector3.UP+Vector3.RIGHT*13*.45,STEP)
	check(is_equal_approx(smoke.flight_scale(0),1.),"recoil scale recovered")
	smoke.clear_all()
	smoke.launch(0,origin+Vector3.UP,2,true)
	for i in 23:
		exit.draw_flight(actor,camera,origin,Vector3.RIGHT,2,STEP*i)
		smoke.trace(0,actor.position+actor.basis.y,STEP)
		smoke.advance(STEP,camera)
		if not output.is_empty():
			await process_frame
		if i==13:
			await snapshot("launch")
	check(smoke.multimesh.visible_instance_count>32,"dense, long launch trail")
	check(actor.scale.x<.30,"rapid KO shrink")
	await snapshot("smoke")
	exit.draw_flight(actor,camera,origin,Vector3.RIGHT,2,1.2)
	check(not exit.visible and not actor.visible,"exit cleanup")
	print("Spatial presentation: ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)

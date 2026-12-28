extends SceneTree
## A controlled demonstration on the normal battle map. The same R input,
## ability simulation, UI, camera and hit events run in an actual round.
const Rules=preload("res://match.gd")
var world
var n:=0
var errors:=0
var output:=""
var contacts:=0
var prev_z:=0.0
var slices:=0

func _initialize() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		output=OS.get_cmdline_user_args()[0].trim_suffix("/")+"/"
		DirAccess.make_dir_recursive_absolute(output)
	world=load("res://main.tscn").instantiate()
	root.add_child.call_deferred(world)

func check(ok:bool,msg:String) -> void:
	if not ok:
		printerr("FAIL ",msg)
		errors+=1

func capture(label:String) -> void:
	if output=="" or DisplayServer.get_name()=="headless":
		return
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output+label+".png")==OK,"save "+label)

func start(skin:int,miss:=false) -> void:
	world.me=skin
	world.activate("play")
	world.game.clock=98
	world.game.countdown=0
	world.arm=9.4 if skin==1 else 7.55
	world.pitch=0.34 if skin==1 else 0.55
	world.yaw=0.0
	var points:=[Vector2(0.87,0.84),Vector2(0,3.3),Vector2(-0.92,-1.37),Vector2(-2.39,0.05),Vector2(4.2,-0.5),Vector2(3.6,-2.8)]
	for f in world.game.players:
		f.human=true
		var xz:Vector2=points[f.id]
		if skin==0:
			var a:float=TAU*(f.id-1)/5+0.1
			xz=Vector2(sin(a),-cos(a))*3.0 if f.id>0 else Vector2.ZERO
		elif miss and f.id in [0,2,3]:
			xz.x=3.2 if f.id==0 else -3.2
			if f.id==3:
				xz.y=0.65
		f.p=Vector3(xz.x,0,xz.y)
		f.p.y=Rules.level(f.p)
		f.aim=Vector3.FORWARD if f.id==skin else Rules.flat(world.game.players[skin].p-f.p).normalized()
		if f.aim.is_zero_approx() or (skin==1 and f.id!=skin):
			f.aim=Vector3.BACK
		f.facing=f.aim
		f.v=Vector3.ZERO
		f.grounded=true
		world.avatars[f.id].position=f.p
	for d in world.game.drops:
		d.delay=99
	world._reset_orbit=true
	prev_z=world.game.players[skin].p.z

func special() -> void:
	for down in [true,false]:
		var ev:=InputEventKey.new()
		ev.keycode=KEY_R
		ev.physical_keycode=KEY_R
		ev.pressed=down
		root.push_input(ev,true)

func _process(_dt:float) -> bool:
	if not world.is_node_ready():
		return false
	n+=1
	if n==1:
		world.audio.muted=DisplayServer.get_name()=="headless"
		start(1)
	if n>20 and n<72:
		var f:Rules.Fighter=world.game.players[1]
		var dx:=prev_z-f.p.z
		# Once the spell ends, normal body separation can move the caster.
		if f.cast>0 and dx>0.001:
			slices+=1
		check(dx<=0.74 and dx>=-0.02,"bounded forward travel")
		prev_z=f.p.z
		if f.cast_hits>contacts:
			contacts=f.cast_hits
			capture("slice"+str(contacts))
	match n:
		20,133,265:
			special()
		24:
			check(world.game.players[1].travel==0 and world.game.players[0].hp==100,"devil anticipation")
			check(world.telegraph.mesh.get_surface_count()>0,"visible lane before thrust")
			capture("lane")
		37:
			capture("move")
		41:
			check(is_equal_approx(world.game.players[1].travel,Rules.SKILL_RANGES[1]),"full dash distance before recovery")
			check(world.game.players[3].pull_left>0 and world.game.players[3].p.x>-2.39,"outer target pulled toward lane")
			capture("pull")
		72:
			check(slices==12 and contacts==3,"twelve motion frames with three contacts")
			check(world.game.players[0].hp==77 and world.game.players[2].hp==77 and world.report_hits==3,"contact damage and confirmation")
			check(world.game.players[3].hp==100 and absf(world.game.players[3].p.x)<0.3,"outer contact pulled in without damage")
			capture("result")
		108:
			start(0)
		145:
			check(world.game.players[1].hp==100 and world.telegraph.mesh.get_surface_count()>0,"shockwave tell")
			capture("shock_prep")
		156:
			check(world.finale>0 and world.report_hits==5,"full sweep starts cut-in")
			for g in world.game.players:
				if g.id!=0:
					check(g.hp==78 and g.flash>0,"sweep hit all targets")
			capture("sweep")
		168:
			capture("sweep2")
		203:
			check(world.finale==0 and world.guide.visible,"clean return from sweep")
			capture("after")
		243:
			start(1,true)
		311:
			check(world.skill_report.contains("未命中") and world.finale==0,"visible miss, no false finisher")
			capture("miss")
		358:
			if output!="":
				print("Ability presentation: ",errors," failures. Dash movement samples ",slices,", victims ",contacts)
				quit(1 if errors else 0)
				return false
			start(0)
			for f in world.game.players:
				if f.id!=0:
					f.hp=10
		364:
			special()
		390:
			check(world.finale>0 and world.game.winner==0 and world.page=="game","show the winning sweep before the score screen")
		462:
			check(world.page=="over","winning sweep ends at score screen")
			print("Ability presentation: ",errors," failures. Dash movement samples ",slices,", victims ",contacts)
			quit(1 if errors else 0)
	return false


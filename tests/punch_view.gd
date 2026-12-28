extends SceneTree
## Inspect a single exchange in the regular arena with repeatable spacing.
## A path after -- optionally writes game viewport frames there.
const Rules = preload("res://match.gd")
var world
var frame:=0
var errors:=0
var output:=""
var captures:=0

func _initialize() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		output=OS.get_cmdline_user_args()[0].trim_suffix("/")+"/"
		DirAccess.make_dir_recursive_absolute(output)
	world=load("res://main.tscn").instantiate()
	root.add_child.call_deferred(world)

func check(ok:bool,message:String) -> void:
	if not ok:
		printerr("FAIL: ",message)
		errors+=1

func capture(label:String) -> void:
	if output=="" or DisplayServer.get_name()=="headless":
		return
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output+label+".png")==OK,"write "+label)
	captures+=1

func _place(f:Rules.Fighter,x:float,z:float) -> void:
	f.p=Vector3(x,0,z)
	f.p.y=Rules.level(f.p)
	f.v=Vector3.ZERO
	f.grounded=true
	f.facing=Vector3.BACK
	f.aim=f.facing

func _mouse(pressed:bool,button:=MOUSE_BUTTON_LEFT) -> void:
	var input:=InputEventMouseButton.new()
	input.button_index=button
	input.pressed=pressed
	root.push_input(input,true)

func _process(_dt:float) -> bool:
	if not world.is_node_ready():
		return false
	frame+=1
	if frame==1:
		if not world.get_script():
			quit(1)
			return false
		world.audio.muted=DisplayServer.get_name()=="headless"
		world.activate("skin2")
		world.activate("play")
		world.game.countdown=0
		world.game.clock=105
		world.arm=5.55
		world.pitch=0.37
		for g in world.game.players:
			g.human=true
			if g.id not in [0,1,2]:
				g.dead=100
		_place(world.game.players[2],0,2.5)
		_place(world.game.players[0],0,-0.50)
		_place(world.game.players[1],-3.6,-0.65)
		for d in world.game.drops:
			d.delay=100
	var a:Rules.Fighter=world.game.players[2]
	match frame:
		18:
			check(world.guide.targets.has(0) and not world.guide.targets.has(1),"light punch preview and lateral exclusion")
			capture("sector")
		22:
			_mouse(true)
		25:
			check(a.punch_pending and world.game.players[0].hp==100 and Rules.punch_pose(a).y>0.3,"drawback before contact")
			capture("windup")
		30:
			check(world.game.players[0].hp==100 and Rules.punch_pose(a).x>0.20 and Rules.punch_pose(a).x<0.99,"visible partial extension before damage")
			capture("reach")
		33:
			check(a.hitstop>0 and world.game.players[0].hp==79,"first contact and real hit stop")
			check(world.ink.mesh.get_surface_count()==1 and world._recoil[2]>0.35,"ink and recoil on contact")
			var glove:Vector3=world.avatars[2].fist_position(a.hand)
			var separation:=glove.distance_to(world.game.players[0].p+Vector3.UP)
			check(separation>0.61 and separation<0.94,"glove stops on the near side of the target")
			check((glove-a.p).dot(a.facing)>2.1,"extension reaches forward before recoil")
			capture("ink")
		36:
			capture("ink2")
		39:
			capture("ink3")
		48:
			check(world.ink.mesh.get_surface_count()==0,"ink expires after recovery")
			check(not Rules.in_sector(a,world.game.players[0],0,a.facing),"initial pushback puts the rival outside jab range")
		52:
			capture("range")
		84:
			check(a.charging and a.power==1 and a.fist==0 and world.game.players[0].hp==79,"charge stays stored on left mouse hold")
			check(world.guide.targets.has(0) and absf(world.guide.display_reach-4.16)<0.001,"charged guide")
			capture("hold")
		113:
			check(a.power==1 and a.fist==0,"no time limit while pressed")
			_mouse(true,MOUSE_BUTTON_RIGHT)
		116:
			check(a.dash>0 and a.charging and a.power==1 and a.fist==0,"right click keeps the left button charge")
			capture("charged_dash")
			_mouse(false,MOUSE_BUTTON_RIGHT)
			_mouse(false)
		123:
			check(world.game.players[0].hp==79 and a.punch_pending,"charged rush has startup")
		130:
			check(a.strike_reach>4.1 and a.lunge>0 and world.game.players[0].hp==28,"release during dash hits at full power")
			capture("heavy")
		135:
			capture("heavy2")
		157:
			check(world.ink.mesh.get_surface_count()==0,"second sweep fades")
			_mouse(true)
		200:
			check(a.charging,"ready to cancel stored attack")
			world.activate("pause")
		202:
			world.activate("back")
			_mouse(false)
		207:
			check(not a.charging and a.power==0 and a.fist==0,"opening the menu cancels without discharging")
			world.activate("home")
		211:
			print("Punch presentation: ",errors," failures, ",captures," captures")
			quit(1 if errors else 0)
	return false


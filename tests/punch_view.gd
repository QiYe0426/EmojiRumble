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

func _toggle_debug() -> void:
	for down in [true,false]:
		var key:=InputEventKey.new()
		key.keycode=KEY_F3
		key.physical_keycode=KEY_F3
		key.pressed=down
		root.push_input(key,true)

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
		_place(world.game.players[0],0,-1.55)
		_place(world.game.players[1],-3.6,-0.65)
		for d in world.game.drops:
			d.delay=100
	var a:Rules.Fighter=world.game.players[2]
	match frame:
		10:
			check(not world.guide.visible,"attack ranges hidden by default")
			_toggle_debug()
		12:
			check(world.guide.visible and world.guide.targets.has(0),"F3 shows attack ranges")
			_toggle_debug()
		14:
			check(not world.guide.visible,"second F3 hides attack ranges")
			a.held=Rules.BOMB
			a.bomb_age=0.
		16:
			check(world.guide.visible and world.guide.arc_points.size()==18 and not world.guide._fan.visible and world.guide.targets.is_empty() and world.guide.display_reach==0.,"bomb arc remains without attack geometry or labels")
			a.held=-1
			a.bomb_age=0.
			_toggle_debug()
		18:
			check(world.guide.targets.has(0) and not world.guide.targets.has(1),"light punch preview and lateral exclusion")
			capture("sector")
		22:
			_mouse(true)
		25:
			check(a.punch_pending and world.game.players[0].hp==0 and Rules.punch_pose(a).y>0.3,"drawback before contact")
			capture("windup")
		30:
			check(world.game.players[0].hp==0 and Rules.punch_pose(a).x>0.20 and Rules.punch_pose(a).x<0.99,"visible partial extension before damage")
			capture("reach")
		33:
			check(a.p.z<2.05 and a.p.z>=2.5-Rules.ASSIST_DISTANCE[0]-.001,"visible auto-step without teleporting")
			check(a.hitstop>0 and world.game.players[0].hp==21,"first contact and real hit stop")
			check(world.ink.mesh.get_surface_count()==1 and world._recoil[2]>0.35,"ink and recoil on contact")
			var glove:Vector3=world.avatars[2].fist_position(a.hand)
			var fist:Transform3D=world.avatars[2]._fists[1 if a.hand>0 else 0].global_transform
			var gap:=preload("res://tests/glove_surface.gd")._gap(fist,world.avatars[0]._head.global_transform)
			check(absf(gap)<.001,"glove stops on the near side of the target, gap "+str(gap))
			check((glove-a.p).dot(a.facing)>1.7,"extension reaches forward before recoil")
			capture("ink")
		36:
			capture("ink2")
		39:
			capture("ink3")
		48:
			check(world.ink.mesh.get_surface_count()==0,"ink expires after recovery")
			check(Rules.in_sector(a,world.game.players[0],0,a.facing),"extended lock still reaches a rival after the first jab")
		52:
			capture("range")
		84:
			check(a.charging and a.power==1 and a.fist==0 and world.game.players[0].hp==21,"charge stays stored on left mouse hold")
			check(world.guide.targets.has(0) and world.guide.locked_id==-1 and not world.guide._fan.visible and is_equal_approx(world.guide.display_reach,Rules.reach_for(a.skin,1)),"straight charged guide without target lock")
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
			check(world.game.players[0].hp==21 and a.punch_pending,"charged rush has startup")
		130:
			check(a.strike_reach>4.1 and a.lunge>0 and world.game.players[0].hp==72,"release during dash hits at full power")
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


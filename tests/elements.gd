extends SceneTree
## Reproducible in-engine closeups, exercising normal keyboard control and HUD.
const Rules=preload("res://match.gd")
const ICE_PRESS:=10
const ICE_RELEASE:=32
var world
var n:=0
var errors:=0
var output:=""
var ticks:=0
var first_y:=0.0
var extra_hold:=roundi(Rules.ICE_CHARGE_FULL*60.)+1-(ICE_RELEASE-ICE_PRESS)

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

func key(code:Key,down:=true) -> void:
	var ev:=InputEventKey.new()
	ev.keycode=code
	ev.physical_keycode=code
	ev.pressed=down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func tap(code:Key) -> void:
	key(code)
	key(code,false)

func start(skin:int,points:Dictionary) -> void:
	world.me=skin
	world.nickname="海岛高手"
	world.activate("play")
	world.game.clock=92
	world.game.countdown=0
	world.arm=7.6
	world.pitch=0.33
	world.yaw=0.0
	for f in world.game.players:
		f.human=f.id==skin
		f.next_think=10.
		if not points.has(f.id):
			f.dead=90.0
			continue
		var xz:Vector2=points[f.id]
		f.p=Vector3(xz.x,0,xz.y)
		f.p.y=Rules.level(f.p)
		f.aim=Vector3.FORWARD if f.id==skin else Vector3.BACK
		f.facing=f.aim
		f.v=Vector3.ZERO
		f.grounded=true
		world.avatars[f.id].position=f.p
	for d in world.game.drops:
		d.delay=99
	world._reset_orbit=true

func event(kind:int,_at:Vector3,_who:int,value:int,victim:int) -> void:
	if kind==Rules.TOXIN and victim==0:
		check(value==7,"toxin value")
		ticks+=1

func _process(_dt:float) -> bool:
	if not world.is_node_ready():
		return false
	# Extend the first windup to full charge without moving the later cues
	# relative to the release, movement and throw.
	if n==27 and extra_hold>0:
		extra_hold-=1
		return false
	n+=1
	if n==1:
		world.audio.muted=DisplayServer.get_name()=="headless"
		world.debug_mode=true
		world.game.effect.connect(event)
		start(3,{3:Vector2(-0.65,3.8),2:Vector2(-0.65,1.6),5:Vector2(1.25,-4.0)})
	var game:Rules=world.game
	var p:=game.players
	if n>=68 and n<=81:
		world.yaw+=0.022
	match n:
		ICE_PRESS:
			world._face_closest()
			key(KEY_R)
		28:
			check(p[3].cast_pending and p[3].ice_charge>=Rules.ICE_CHARGE_MIN and p[2].frozen==0,"long cone windup before ice")
			capture("ice_cone")
		ICE_RELEASE:
			check(p[3].ice_charge>=Rules.ICE_CHARGE_FULL-.0001,"full charge before release")
			key(KEY_R,false)
		34:
			check(p[2].frozen>2.75 and world.ices[2].visible and p[5].hp==0,"ice forms on the target only")
			capture("frozen")
			world.yaw=0.
			world.pitch=.33
		40:
			key(KEY_W)
		# Walk the extra two ticks needed to regain the full-charge recoil.
		57:
			key(KEY_W,false)
			check(p[2].p.z<0.8 and p[2].frozen>0,"player moves the block by contact")
			capture("push")
		58,93:
			tap(KEY_G)
		76:
			check(p[2].carried_by==3 and p[3].carrying==2 and p[2].p.y>p[3].p.y+1.85,"G raises frozen player")
			capture("held")
		102:
			check(p[2].ice_flight>0 and p[2].carried_by<0 and p[2].p.z < p[3].p.z-1.7,"release follows aim")
			capture("toss")
		113:
			capture("shards")
		131:
			check(p[5].hp==24 and p[2].frozen==0 and p[2].ice_thrower<0,"ice shatters on impact")
		145:
			start(4,{4:Vector2(0,1.3),0:Vector2(-1.44,-0.95),2:Vector2(1.53,0.02)})
			world.pitch=0.62
			world.arm=8.4
		155:
			tap(KEY_R)
		171:
			check(p[0].hp==7 and p[0].poisoned>0 and world.poison.visible,"visible poison and first pulse")
			check(world.ui._pulse[0]>0,"percentage pulse")
			game.control(2,Vector3.ZERO,Rules.JUMP,Vector3.BACK)
			capture("cloud")
		193:
			check(p[2].hp==7 and p[0].hp==14 and p[4].hp==0,"air and owner safe from second pulse")
			capture("tox")
		234:
			check(ticks==3 and p[0].hp==21,"three distinct ticks")
		245:
			start(2,{2:Vector2(0,1.5),3:Vector2(-0.94,-0.9),1:Vector2(1.18,-1.24)})
			world.pitch=0.36
			world.arm=7.8
		255:
			first_y=p[2].p.y
			tap(KEY_SPACE)
			game.control(3,Vector3.ZERO,Rules.JUMP,Vector3.BACK)
		278:
			check(world.guide.targets==[3] and not p[2].grounded,"air sector marks matching altitude only")
			check(world.guide._fan.mesh==world.guide._air,"3D airborne guide")
			capture("sky")
			tap(KEY_J)
		289:
			check(p[2].p.y-first_y>3.75,"higher jump")
			check(p[1].hp==0 and p[3].hp==21,"midair jab connects only at same altitude")
			capture("sky_hit")
		299:
			tap(KEY_CTRL)
		306:
			check(p[2].dive_windup>0 and p[1].hp==0,"slam warns before dealing damage")
			for glove in world.avatars[2]._fists:
				check(glove.position.y>1.90,"both gloves lifted above head before slam")
			capture("dive_windup")
		330:
			check(p[1].hp>0 and p[2].dive_recovery>0,"downward slam reaches ground and enters recovery")
			capture("dive")
		337:
			start(2,{2:Vector2(20.35,-4.5),1:Vector2(22.87,-3.49)})
			world.yaw=1.95
			world.arm=7.35
			world.pitch=0.16
			game.players[1].hp=350
		359:
			tap(KEY_J)
		372:
			check(p[1].dead==0 and world.avatars[1].visible and p[1].hp==371,"over 100 percent without immediate knockout")
			capture("knockout")
		388:
			check(world.avatars[1].visible and world.avatars[1].scale.x<0.95,"flight shrinks the actual character")
			capture("launch")
		416:
			check(p[1].dead>0 and world.exits[1].visible and p[2].score==1,"ring-out and visible ribbon")
			capture("comet")
		505:
			check(p[1].hp==0 and p[1].dead==0 and not world.exits[1].visible,"respawn ends comet")
			print("Ice, poison, altitude, percentage display and launch: ",errors," failures")
			quit(1 if errors else 0)
	return false

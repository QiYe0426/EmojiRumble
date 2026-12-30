extends SceneTree
## Recorded at 60 Hz. Staging sets up the duels. Actions run through game controls.
const Game = preload("res://match.gd")
const PERIOD := 116
const SHOTS := ["轻拳追踪","蓄力直拳","踢回炸弹","闪电麻痹","震波斩杀"]
const CAPTIONS := ["先迈步，出拳命中才出伤","向前迈步，侧移可躲","落地用脚踢，引信继续","拾取即充能，麻痹 0.5 秒","命中前达到 %d%%"%Game.LAUGH_FINISH]
var world
var frame := -1
var stamp := -1
var shot := 0
var t := 0
var errors := 0
var output := ""
var first := Vector3.ZERO
var center := Vector3.ZERO
var gap := 0.

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name()!="headless" and not args.is_empty():
		output=args[0]
		DirAccess.make_dir_recursive_absolute(output)
	world=load("res://main.tscn").instantiate()
	root.add_child.call_deferred(world)
	world.pose_sampled.connect(_observe)

func _check(ok:bool,label:String) -> void:
	if not ok:
		errors+=1
		printerr("FAIL ",shot," ",t," ",label)

func _photo(label:String) -> void:
	if output.is_empty():
		return
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(output.path_join(label+".png"))==OK,"capture")

func _stage() -> void:
	world.nickname="海岛高手"
	world.player_count=2
	world.me=0
	world.activate("select")
	world.activate("start")
	world.game.clock=95
	world.game.countdown=0
	world.yaw=PI*.5
	gap=[5.86,4.16,7.35,3.2,3.35][shot]
	first=Vector3(-gap*.5,0.,-.4)
	center=first+Vector3(gap*.5,1.12,0.)
	for f:Game.Fighter in world.game.players:
		if not f.active:
			continue
		f.human=true
		f.v=Vector3.ZERO
		f.p=first+Vector3.RIGHT*(gap if f.id==1 else 0.)
		f.facing=Vector3.RIGHT if f.id==0 else Vector3.LEFT
		f.aim=f.facing
		if f.id==1 and shot==0:
			f.p.z-=1.5
		world.avatars[f.id].position=f.p
	for d in world.game.drops:
		d.delay=99.
	var a:Game.Fighter=world.game.players[0]
	var b:Game.Fighter=world.game.players[1]
	match shot:
		1: b.shield=.43
		2:
			# Enter the exchange with 92 ticks left on the original fuse.
			b.held=Game.BOMB
			b.bomb_age=Game.BOMB_FUSE-92./60.
		3:
			var drop=world.game.drops[0]
			drop.p=a.p
			drop.kind=Game.BOLT
			drop.delay=0.
			drop.life=10.
		4: b.hp=Game.LAUGH_FINISH
	world._reset_orbit=true

func _press(code:Key, pressed:bool) -> void:
	var event := InputEventKey.new()
	event.keycode=code
	event.physical_keycode=code
	event.pressed=pressed
	root.push_input(event,true)

func _process(_dt:float) -> bool:
	if not world.is_node_ready() or stamp==Engine.get_physics_frames():
		return false
	stamp=Engine.get_physics_frames()
	frame+=1
	shot=floori(float(frame)/PERIOD)
	t=frame%PERIOD
	if frame==0:
		world.audio.muted=true
		world.ui.draw.connect(_caption)
	if t==0:
		_stage()
	var press_at:int=[19,4,57,32,24][shot]
	var key:Key=KEY_R if shot==4 else KEY_J
	if shot==0 and t>=press_at and t<=press_at+10:
		world._face_closest()
	if t==press_at:
		_press(key,true)
	elif t==(57 if shot==1 else press_at+2):
		_press(key,false)
	if shot<=1:
		if t==(8 if shot==0 else 55):
			world.game.control(1,Vector3.BACK,0,Vector3.LEFT)
		if t==(29 if shot==0 else 74):
			world.game.control(1,Vector3.ZERO,0,Vector3.LEFT)
	if shot==2 and t==7:
		world.game.control(1,Vector3.ZERO,Game.USE,Vector3.LEFT,5.)
	return false

func _caption() -> void:
	var ui=world.ui
	ui._box(Vector2(275,749),Vector2(498,70),ui.INK,23)
	ui._box(Vector2(121,749),Vector2(169,48),ui.LEMON,15)
	ui._text(SHOTS[shot],Vector2(121,748),25,ui.INK)
	ui._text(CAPTIONS[shot],Vector2(360,748),22,ui.PAPER)

func _observe(_dt:float) -> void:
	if frame<0:
		return
	var a:Game.Fighter=world.game.players[0]
	var b:Game.Fighter=world.game.players[1]
	var camera:Camera3D=world.camera
	var d:float=[7.75,6.6,8.35,5.9,5.7][shot]
	var aim := center+Vector3.RIGHT*(.7*smoothstep(27.,52.,t) if shot==0 else .0)
	if shot==3:
		aim.x+=.98*smoothstep(42.,59.,t)
	if shot==4:
		var boom:=smoothstep(40.,69.,t)
		aim+=Vector3(2.38,2.18,0.)*boom
		d+=4.5*boom
	camera.position=aim+Vector3(1.52,2.65 if shot!=1 else 4.65,d)
	camera.look_at(aim)
	match shot:
		0:
			if t==24:
				_check(a.strike_lock==1 and a.punch_pending,"light locks")
				_photo("track")
			if t==31:
				_check(a.p.x-first.x>.9 and b.hp==15 and a.strike_offset.z>.55,"diagonal impact")
				_photo("follow")
		1:
			if t==53:
				_check(a.charging and not Game.follows_target(a),"held aim")
				_photo("hold")
			if t==74:
				_check(a.strike_lock==-1 and a.p.x-first.x>.75 and b.hp==0,"sidestep beats heavy")
				_photo("sidestep")
		2:
			if t==67:
				var toe:Transform3D=world.avatars[a.id]._shoes[1 if a.hand>0 else 0].global_transform
				var ball:Transform3D=world.projectiles[0]._shell.global_transform
				var miss:=preload("res://tests/glove_surface.gd")._gap(toe,ball)
				_check(a.strike_bomb and a.strike_kick and b.hp==0 and absf(miss)<.001,"foot touches bomb, gap "+str(miss))
				_check(world.ink._current.has(a.id) and world.ink._current[a.id].tip.distance_to(toe.origin)<.001,"ink stops at the toe")
				_photo("contact")
			if t==14:
				_check(world.game.bombs.size()==1 and not world.game.bombs[0].grounded(),"low arc")
				_photo("air")
			if t==64:
				_check(world.game.bombs.size()==1 and world.game.bombs[0].owner==1 and world.game.bombs[0].grounded(),"live fuse")
				_photo("land")
			if t==77:
				_check(world.game.bombs.size()==1 and world.game.bombs[0].owner==0
					and world.game.bombs[0].mode==Game.Bomb.KICK and world.game.bombs[0].age>4.7,"kick back")
				_photo("bat")
			if t==97:
				_check(b.hp==Game.BLAST_DAMAGE and a.hp==0,"returned blast")
				_photo("blast")
		3:
			if t==29:
				_check(a.bolt>0.,"charged item")
				_photo("armed")
			if t==64:
				_check(b.paralysis>0. and b.stun<=0. and a.bolt<=0.,"paralyzed")
				_photo("zap")
		4:
			if t==18:
				_photo("threshold")
			if t==56:
				_check(a.score==1 and b.dead>0 and world.finale>0. and world.sweep_cut.actors[1].visible,"execution enters the duel replay")
				_photo("finish")
	if frame==PERIOD*SHOTS.size()-1:
		print("Footwork, bomb, lightning and finisher replay: ",errors," failures")
		quit(1 if errors else 0)

extends SceneTree
## Five 144-frame exchanges at 60 Hz. Use --fixed-fps 60 --audio-driver Dummy
## and optionally --write-movie <file.avi>. A directory after -- receives PNGs.
const Game = preload("res://match.gd")
const Gap = preload("res://tests/glove_surface.gd")
const LENGTH := 144
const LABELS := ["拾取点燃","地面踢回","高抛弹跳","空中打回","手中引爆"]
const CAPTIONS := ["触碰拾取，五秒后爆炸","左键踢飞，倒计时继续","落地弹两次，越弹越低","左键出拳，截住空中的球","来不及扔，自己也会受伤"]
const DT := 1./60.
var world
var output := ""
var frame := -1
var stamp := -1
var shot := 0
var beat := 0
var errors := 0
var checks := 0
var first_hop := 0.
var previous_roll := Basis.IDENTITY

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if not args.is_empty() and DisplayServer.get_name()!="headless":
		output=args[0]
		DirAccess.make_dir_recursive_absolute(output)
	world=load("res://main.tscn").instantiate()
	root.add_child.call_deferred(world)
	world.pose_sampled.connect(_observe)

func _check(ok:bool, label:String) -> void:
	checks+=1
	if not ok:
		errors+=1
		printerr("FAIL ",LABELS[shot]," frame ",beat," ",label)

func _save(label:String) -> void:
	if output.is_empty():
		return
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(output.path_join(label+".png"))==OK,"capture "+label)

func _stage() -> void:
	world.nickname="海岛高手"
	world.player_count=2
	world.me=0
	world.activate("select")
	world.activate("start")
	world.game.clock=90.
	world.game.countdown=0.
	world.yaw=PI*.5
	world.pitch=(12.6-(8.4 if shot==2 else 5.))/17.
	if shot==3:
		# Raise the reticle to meet the high throw on its way down.
		world.pitch=0.
	world._reset_orbit=true
	for drop in world.game.drops:
		drop.delay=99.
	for f:Game.Fighter in world.game.players:
		if not f.active:
			continue
		f.human=true
		f.shield=0.
		f.v=Vector3.ZERO
		var x:float=[-3.,-3.6,-4.2,-4.,0.][shot] if f.id==0 else [4.,3.6,5.3,4.,6.][shot]
		f.p=Vector3(x,0.,-.45)
		f.previous_p=f.p
		f.facing=Vector3.RIGHT if f.id==0 else Vector3.LEFT
		f.aim=f.facing
		world.avatars[f.id].position=f.p
	var a:Game.Fighter=world.game.players[0]
	var b:Game.Fighter=world.game.players[1]
	match shot:
		0:
			var item:Game.Drop=world.game.drops[0]
			item.delay=0.
			item.life=12.
			item.kind=Game.BOMB
			item.p=a.p+Vector3.RIGHT*2.23
		1,3:
			# Enter with two seconds left. Throws and returns must preserve it.
			b.held=Game.BOMB
			b.bomb_age=Game.BOMB_FUSE-120.*DT
		2:
			a.held=Game.BOMB
		4:
			a.held=Game.BOMB
			a.bomb_age=Game.BOMB_FUSE-96.*DT

func _key(code:Key, start:int, duration:=2) -> void:
	if beat!=start and beat!=start+duration:
		return
	var event:=InputEventKey.new()
	event.keycode=code
	event.physical_keycode=code
	event.pressed=beat==start
	root.push_input(event,true)

func _process(_dt:float) -> bool:
	if not world.is_node_ready() or stamp==Engine.get_physics_frames():
		return false
	stamp=Engine.get_physics_frames()
	frame+=1
	shot=frame/LENGTH
	beat=frame%LENGTH
	if frame==0:
		world.audio.muted=true
		world.ui.draw.connect(_caption)
	if beat==0:
		_stage()
	match shot:
		0:
			_key(KEY_W,15,4)
			_key(KEY_E,92)
		1,3:
			if beat==17:
				world.game.control(1,Vector3.ZERO,Game.USE,Vector3.LEFT,5. if shot==1 else 7.)
			_key(KEY_J,57)
		2:
			_key(KEY_E,16)
	return false

func _caption() -> void:
	var ui=world.ui
	var low:=shot==0 and beat>=84
	ui._box(Vector2(286,749),Vector2(520,70),ui.INK,23)
	ui._box(Vector2(121,749),Vector2(169,48),ui.LEMON,15)
	ui._text("低抛滚动" if low else LABELS[shot],Vector2(121,748),25,ui.INK)
	ui._text("E 短抛，贴地减速滚动" if low else CAPTIONS[shot],Vector2(371,748),22,ui.PAPER)

func _camera() -> void:
	var cam:Camera3D=world.camera
	var focus:=Vector3(0.,1.12,-.45)
	var arm:=Vector3(1.25,2.23,7.75)
	match shot:
		0:
			var release:=smoothstep(77.,126.,beat)
			focus+=Vector3(-2.4+2.*release,.32-.46*release,0.)
			arm=Vector3(2.12,1.67,5.1+1.8*release)
		1,3:
			var contact:=smoothstep(32.,62.,beat)*(1.-smoothstep(71.,105.,beat))
			focus+=Vector3(-1.96*contact+.75*smoothstep(74.,115.,beat),-.33*contact,0.)
			if shot==3:
				focus.y+=.82*(1.-smoothstep(58.,78.,beat))
			arm.z-=3.4*contact
			arm.y-=.85*contact
		2:
			var land:=smoothstep(52.,108.,beat)
			focus+=Vector3(3.55*land,.72-1.*land,0.)
			arm=Vector3(.72,1.98,8.12-4.1*land)
		4:
			var blast:=smoothstep(91.,123.,beat)
			focus+=Vector3(-2.35*blast,.23+1.15*blast,0.)
			arm=Vector3(2.8,1.28,4.55+3.6*blast)
	cam.position=focus+arm
	cam.look_at(focus)
	# Align the fuse and sparks with the replay camera after the normal
	# player view has sampled the same tick.
	for f:Game.Fighter in world.game.players:
		if world.held_bombs[f.id].visible:
			world.held_bombs[f.id].show_held(world.avatars[f.id],f.bomb_age,cam)
	for i in world.game.bombs.size():
		world.projectiles[i].show_projectile(world.game.bombs[i],cam)

func _observe(_dt:float) -> void:
	if frame<0:
		return
	_camera()
	var a:Game.Fighter=world.game.players[0]
	var b:Game.Fighter=world.game.players[1]
	var live:Game.Bomb=world.game.bombs.front() if not world.game.bombs.is_empty() else null
	var view=world.projectiles[0]
	if live:
		_check(view.visible and view.position.distance_to(live.position())<.001,"ball on trajectory")
	match shot:
		0:
			if beat==12:
				_check(world.goodies[0].visible and a.held!=Game.BOMB,"available for pickup")
				_save("pickup")
			if beat==23:
				_check(a.held==Game.BOMB and a.bomb_age<.1 and not world.goodies[0].visible,"pickup starts fuse")
			if beat==80:
				var held=world.held_bombs[0]
				_check(held.visible and held.position.y>2. and held._heat.get_shader_parameter("heat")>.9,"lit above head")
				_save("flash")
			if beat==101:
				_check(live and live.mode==Game.Bomb.LOW and live.thrown_at>1. and not live.grounded(),"short throw")
				_save("low")
			if beat==112:
				previous_roll=view._spin
			if beat==132:
				_check(live and live.grounded() and live.speed().x>0. and not view._spin.is_equal_approx(previous_roll),"rolling")
				_save("roll")
		1,3:
			var kick:=shot==1
			if beat==63:
				_check(live and live.owner==1 and a.punch_pending and a.strike_bomb and a.strike_kick==kick,"predict contact type")
			if beat==67:
				var actor=world.avatars[0]
				var tip:MeshInstance3D=(actor._shoes if kick else actor._fists)[1 if a.hand>0 else 0]
				var gap:=Gap._gap(tip.global_transform,view._shell.global_transform)
				_check(live and live.owner==0 and live.mode==(Game.Bomb.KICK if kick else Game.Bomb.BAT),"return")
				_check(a.strike_kick==kick and absf(gap)<.001,"surface gap "+str(gap))
				_check(world.ink._current.has(0) and world.ink._current[0].tip.distance_to(tip.global_position)<.001,"trail tip")
				_save("kick" if kick else "punch")
			if beat==78:
				_check(live and not live.grounded() and live.speed().y>0. and live.speed().x>0. and live.age>4.2,"lofted back with same fuse")
				_save("kicked" if kick else "punched")
			if beat==119:
				_check(live and b.hp==0,"no early blast")
			if beat==125:
				_check(not live and b.hp==Game.BLAST_DAMAGE and a.hp==0 and b.attacker==0,"thrower takes returned blast")
				_save("kick_blast" if kick else "punch_blast")
		2:
			if beat==42:
				_check(live and live.mode==Game.Bomb.HIGH and live.position().y>3.3,"high trajectory")
				_save("high")
			if beat==86:
				first_hop=live.position().y if live else 0.
				_check(live and live.bounces()==1 and first_hop>.9,"first bounce")
				_save("bounce1")
			if beat==105:
				_check(live and live.bounces()==2 and live.position().y<first_hop and live.position().y>.52,"smaller second bounce")
				_save("bounce2")
			if beat==126:
				_check(live and live.bounces()==2 and live.grounded() and live.speed().is_zero_approx(),"settled")
				_save("rest")
		4:
			if beat==91:
				_check(a.held==Game.BOMB and a.bomb_age>4.9 and a.hp==0,"in hand on final pulse")
				_save("last")
			if beat==96:
				_check(a.held<0 and a.hp==Game.BLAST_DAMAGE and a.stun>0 and a.v.y>0 and not world.held_bombs[0].visible,"self damage")
			if beat==101:
				_save("self")
			if beat==117:
				_check(a.hp==Game.BLAST_DAMAGE and a.damage==0 and a.attacker==-1 and b.hp==0,"single blast without self-credit")
				_save("hurt")
	if frame==LENGTH*LABELS.size()-1:
		print("Bomb showcase: ",checks," checks, ",errors," failures")
		quit(1 if errors else 0)

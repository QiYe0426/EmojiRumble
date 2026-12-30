extends SceneTree
## Six real J -> R -> J-up sequences. Use --fixed-fps 60 and optionally
## --write-movie <path.avi>. A directory after -- receives key poses.
const Game = preload("res://match.gd")
const ORDER := [3,2,1,5,0,4]
const CUT_FRAMES := ceili(preload("res://sweep_cut.gd").LENGTH*60.)
const LENGTH := 144+CUT_FRAMES
const CAST := 49
const ICE_HOLD := roundi(Game.ICE_CHARGE_MIN*60.)+1
const RELEASE := 100+CUT_FRAMES
var world
var frame := -1
var shot := 0
var beat := 0
var skin := 0
var origin := Vector3.ZERO
var out := ""
var errors := 0
var wall := false
var last := -1

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" and not OS.get_cmdline_user_args().is_empty():
		out=OS.get_cmdline_user_args()[0]
		DirAccess.make_dir_recursive_absolute(out)
	world=load("res://main.tscn").instantiate()
	root.add_child.call_deferred(world)
	world.pose_sampled.connect(_observe)

func _check(ok:bool,reason:String) -> void:
	if not ok:
		errors+=1
		printerr("FAIL ",skin," at ",beat," ",reason)

func _save(label:String) -> void:
	if out.is_empty():
		return
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(out.path_join(label+".png"))==OK,"capture")

func _key(code:Key, pressed:bool) -> void:
	var e := InputEventKey.new()
	e.keycode=code
	e.physical_keycode=code
	e.pressed=pressed
	root.push_input(e,true)

func _stage() -> void:
	skin=ORDER[shot]
	world.nickname="海岛高手"
	world.player_count=2
	world.me=skin
	world.activate("select")
	world._solo_roster(skin)
	world.activate("start")
	_check(world.game.players[0].skin==skin,"selected hero starts the duel")
	world.game.countdown=0
	world.game.clock=90
	world.yaw=PI
	origin=Vector3(-4.5,0,4.3) if skin==2 else Vector3(0,0,-2.15)
	var gap:float=[3.1,3.86,1.9,4.4,2.74,4.84][skin]
	for f:Game.Fighter in world.game.players:
		if not f.active:
			continue
		f.next_think=10.
		f.hand=-1
		f.v=Vector3.ZERO
		f.p=origin+Vector3.BACK*(gap if f.id==1 else 0.)
		f.p.y=Game.level(f.p)
		f.facing=Vector3.FORWARD if f.id==1 else Vector3.BACK
		f.aim=f.facing
		# The first jab meets the opponent's brief spawn shield. It ends
		# before the cast so we can inspect the clean single-hand hit.
		f.shield=.42 if f.id==1 else .0
		world.avatars[f.id].position=f.p
	for d in world.game.drops:
		d.delay=99.
	world._reset_orbit=true

func _process(_dt:float) -> bool:
	if not world.is_node_ready() or last==Engine.get_physics_frames():
		return false
	last=Engine.get_physics_frames()
	frame+=1
	beat=frame%LENGTH
	shot=floori(float(frame)/LENGTH)
	if frame==0:
		world.audio.muted=true
		world.ui.draw.connect(_caption)
	if beat==0:
		_stage()
	elif beat==7:
		_key(KEY_J,true)
	elif skin==1 and beat==CAST-8:
		_key(KEY_R,true)
		_key(KEY_R,false)
	elif beat==CAST:
		world._face_closest()
		_key(KEY_R,true)
	elif beat==CAST+(ICE_HOLD if skin==3 else 2):
		_key(KEY_R,false)
	elif beat==RELEASE:
		_key(KEY_J,false)
	return false

func _caption() -> void:
	if frame<0 or world.sweep_cut.age>=0.:
		return
	var ui=world.ui
	var key:="按住 J" if beat<CAST else ("J + R" if beat<RELEASE else "松开 J")
	var text:String="蓄力" if beat<CAST else (Game.SKILL_NAMES[skin] if beat<RELEASE else "重拳")
	ui._box(Vector2(202,748),Vector2(350,69),ui.INK,23)
	ui._text(world.NAMES[skin],Vector2(89,748),23,ui.PAPER)
	ui._box(Vector2(191,748),Vector2(93,41),ui.LEMON,12)
	ui._text(key,Vector2(191,748),20,ui.INK)
	ui._text(text,Vector2(304,748),22,ui.PAPER)

func _observe(_dt:float) -> void:
	if frame<0:
		return
	var a:Game.Fighter=world.game.players[0]
	var b:Game.Fighter=world.game.players[1]
	var actor=world.avatars[0]
	var camera:Camera3D=world.camera
	var widen:=smoothstep(58.,88.,beat)
	var lead:=smoothstep(72.,105.,beat)
	var center:Vector3=actor.position.lerp(b.p, .12+.20*lead)+Vector3.UP*1.14
	var distance:=4.5+1.33*widen
	if skin==1:
		center=origin.lerp(actor.position,.35)+Vector3.UP*1.0+Vector3.BACK*(.9+1.2*widen)
		distance=6.2
	if world.sweep_cut.age<0.:
		camera.position=center+Vector3(-distance,1.65+.75*widen,2.38-1.62*widen)
		camera.look_at(center)
	if beat==CAST+1+roundi(Game.CAST_DELAY[skin]*33.):
		_check(a.cast_pending and actor._halo.visible and a.power==1.,"charged hand and skill windup coexist")
		_save("wind%d"%skin)
	if beat==CAST+2+roundi(Game.CAST_DELAY[skin]*60.)+(0 if skin==3 else 2):
		_check(a.cast>0. and not a.cast_pending and a.charging,"release keeps charge")
		_save("cast%d"%skin)
	if skin==2 and b.wall_stun>0. and not wall:
		wall=true
		_check(world.avatars[1]._signals.visible,"wall stars")
	if beat==92:
		_check(world.sweep_cut.caster==0 and a.power==1. and a.charging,"full charge survives the sweep cut-in")
	if skin==2 and beat==86+CUT_FRAMES:
		_save("wall")
	if beat==RELEASE-1:
		_check(b.hp>0 and a.cast<=0. and a.power==1. and a.charging,"connected and ready for stored heavy")
	if beat==RELEASE+3:
		_check(a.punch_pending and a.strike_kind==1 and a.lunge_strength==1. and not a.charging,"one full-power follow-up")
	if frame==LENGTH*ORDER.size()-1:
		_check(wall,"angry rocket into wall")
		print("Six charged skill combos and wall stun: ",errors," failures")
		quit(1 if errors else 0)

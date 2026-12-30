extends SceneTree
## One real two-seat round on match point, using the ordinary view throughout.
const Game=preload("res://match.gd")
var world
var frame:=0
var folder:=""
var failures:=0

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" and not OS.get_cmdline_user_args().is_empty():
		folder=OS.get_cmdline_user_args()[0]
	world=load("res://main.tscn").instantiate()
	root.add_child.call_deferred(world)
	world.pose_sampled.connect(_observe)

func check(ok:bool,label:String) -> void:
	if not ok:
		printerr("FAIL ",frame," ",label)
		failures+=1

func _process(_dt:float) -> bool:
	if not world.is_node_ready(): return false
	frame+=1
	if frame==1:
		world.audio.muted=true
		world.nickname="海岛高手"
		world.player_count=2
		world.me=0
		world.activate("play")
		world.game.clock=14.
		world.game.countdown=0.
		var f:Game.Fighter=world.game.players[0]
		var g:Game.Fighter=world.game.players[1]
		f.score=4
		f.damage=268
		g.hp=200
		g.score=3
		g.damage=226
		g.next_think=99.
		f.p=Vector3(-1.4,0.,0.)
		g.p=Vector3(1.65,0.,-.2)
		g.facing=Vector3.LEFT
		g.aim=g.facing
		world.yaw=PI*.5
		world.pitch=.10
		world._reset_orbit=true
	if frame==26: world._keys|=Game.SKILL|Game.SKILL_UP
	return false

func _take(label:String) -> void:
	if folder=="": return
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(folder.path_join(label+".png"))==OK,"capture")

func _observe(_dt:float) -> void:
	match frame:
		39: _take("windup")
		67:
			check(world.finale>0. and world.finale_owner==0 and world.game.winner==0,"one opponent, full sweep")
			check(world.game.sweep_left>0. and world.game.winning_victim==1,"simultaneous final result")
			_take("sweep")
		123:
			check(world.sweep_cut.focus_id==1 and world.sweep_cut.actors[1].visible,"close-up before victory")
			_take("contact")
		288:
			check(world.victory.winner==0 and world.victory.rival==1 and world.avatars[1].visible,"winning angle")
			_take("highlight")
		351: _take("portrait")
		444:
			check(world.page=="over","scoreboard")
			_take("result")
		461:
			print("Duel finish: ",failures," failures")
			quit(1 if failures else 0)

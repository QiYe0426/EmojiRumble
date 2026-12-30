extends SceneTree
## Deterministic views of the production combat HUD. Supply a directory
## after -- for full 1280 × 720 viewport PNGs with a graphical renderer.
const Game=preload("res://match.gd")
const SIZE:=Vector2i(1280,720)
const PERCENT:=[0,35,76,90,151,266]
const SCORES:=[2,0,1,4,3,2]
const SKINS:=[0,1,2,3,4,5]
var world
var game:Game
var folder:=""
var checks:=0
var errors:=0
var draws:=0


func _initialize() -> void:
	_run.call_deferred()


func check(ok:bool,label:String) -> void:
	checks+=1
	if not ok:
		errors+=1
		printerr("FAIL ",label)


func _stage(skins:Array,me:=0,opening:=false) -> Game.Fighter:
	world.me=me
	world.player_count=skins.size()
	world._start()
	game.countdown=0.
	game.clock=Game.DURATION-1.2 if opening else 73.
	world.ui.clear_transient()
	world.arm=6.5
	world.yaw=0.
	world.pitch=.235
	world._reset_orbit=true
	for d in game.drops:
		d.delay=30.
	var lane:=0
	for f in game.players:
		if not f.active: continue
		game.set_skin(f.id,skins[f.id])
		f.hp=0 if opening else PERCENT[f.id]
		f.score=0 if opening else SCORES[f.id]
		f.p=Vector3(0.,0.,4.)
		f.facing=Vector3.FORWARD
		if f.id!=me:
			# Keep every rival about seven metres away and clear of the
			# local fighter, with room between neighbouring nameplates.
			var angle:=.39*(lane-(skins.size()-2)*.5)
			var toward:=Vector3(sin(angle),0.,-cos(angle))
			f.p+=toward*7.2
			f.facing=-toward
			lane+=1
		f.p.y=Game.level(f.p)
		f.aim=f.facing
		f.previous_p=f.p
		world.avatars[f.id].position=f.p
	world._apply_fighters()
	return game.players[me]


func _capture(label:String) -> void:
	world._update_world(0.)
	world._update_camera(0.)
	check(world.page=="game" and world.popup=="" and world.ui.is_visible_in_tree(),label+" combat UI")
	for f in game.players:
		check(world.avatars[f.id].visible==(f.active and f.dead<=0.),label+" actor %d"%f.id)
	var before:=draws
	world.ui.queue_redraw()
	# The canvas draw notification is available even on the dummy driver.
	await process_frame
	await process_frame
	check(draws>before,label+" HUD drew")
	if not folder.is_empty():
		await RenderingServer.frame_post_draw
		var image:=root.get_texture().get_image()
		check(image.get_size()==SIZE,label+" full viewport")
		check(image.save_png(folder.path_join(label+".png"))==OK,label+" PNG")


func _run() -> void:
	if DisplayServer.get_name()!="headless":
		root.size=SIZE
		var args:=OS.get_cmdline_user_args()
		if not args.is_empty() and not args[0].begins_with("--"):
			folder=args[0]
			check(DirAccess.make_dir_recursive_absolute(folder)==OK,"screenshot folder")
	world=load("res://main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.set_physics_process(false)
	world.audio.muted=true
	check(world._automated and AudioServer.is_bus_mute(0),"silent test")
	world.nickname="海岛高手"
	world.ui.draw.connect(func(): draws+=1)
	game=world.game

	_stage(SKINS)
	await _capture("six")
	game.players[3].dead=1.3
	await _capture("respawn")
	for f in game.players: f.human=true
	for i in 42: game.tick(1./60.)
	check(is_equal_approx(game.players[3].dead,.6),"clock continues during a KO")
	await _capture("countdown")
	for i in 37: game.tick(1./60.)
	check(game.players[3].dead==0. and game.players[3].hp==0,"respawn restores zero percent")
	await _capture("returned")

	for n in [3,4,5]:
		_stage(SKINS.slice(0,n),n-1)
		await _capture("players%d"%n)

	var local:=_stage([1,2,1,3,1,2],4)
	world.nickname="小恶魔"
	local.dead=1.3
	check(world.player_name(0)!=world.player_name(4) and world.player_name(4).ends_with("#5"),"same-name local seat")
	await _capture("duplicates")

	world.nickname="海岛高手"
	local=_stage([1,5],1)
	local.hp=151
	game.players[0].hp=266
	check(not game.players[2].active,"duel")
	await _capture("duel")

	_stage(SKINS,0,true)
	await _capture("opening")

	local=_stage([3,1,2,0,4,5])
	local.hp=90
	local.cooldown=Game.DASH_WAIT*.4
	local.throw_cd=Game.THROW_CD*.7
	local.held=Game.BOMB
	local.bomb_age=Game.BOMB_FUSE-1.2
	local.cast_length=Game.CAST_LENGTH[3]
	local.cast=local.cast_length-Game.ICE_CHARGE_MIN+.01
	local.cast_pending=true
	local.ice_held=true
	local.ice_charge=Game.ICE_CHARGE_FULL*.75
	local.attack_pitch=0.
	world.pitch=.16
	await _capture("ice_bomb")
	check(world.held_bombs[0].visible and Game.ice_duration(local.ice_charge)>0.,"armed ice caster")

	print("Combat HUD: ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)

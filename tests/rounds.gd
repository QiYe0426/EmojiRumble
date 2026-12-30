extends SceneTree
## Exercise both round actions during the winner shot and on the final table.
const Game = preload("res://match.gd")
const DT := 1.0/60.0
var world
var failures := 0
var output := ""

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL ", label)
		failures += 1

func _act(action: String) -> void:
	if DisplayServer.get_name()=="headless":
		world.activate(action)
		return
	await RenderingServer.frame_post_draw
	check(world.ui.hits.has(action), "visible " + action)
	if not world.ui.hits.has(action):
		return
	var pos: Vector2 = world.ui.hits[action].get_center()
	for pressed in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = pos
		event.global_position = pos
		root.push_input(event,true)

func _end(standings: bool) -> void:
	world.game.countdown = 0.0
	world.game.clock = .001
	world.game.players[0].damage = 400
	world.game.players[0].score = 4
	for tick in (210 if standings else 90):
		world._physics_process(DT)
		world._process(DT)
	check(world.victory.winner==0 and world.page==("over" if standings else "game"),"winner presentation")
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		check(world.ui.hits.has("reselect") and world.ui.hits.has("play"), "both next-round options")
		if not output.is_empty():
			var file := "scoreboard.png" if standings else "replay.png"
			check(root.get_texture().get_image().save_png(output.path_join(file))==OK,"capture "+file)

func _fresh(skin: int) -> void:
	var me: Game.Fighter = world.game.players[0]
	check(world.page=="game" and world.me==0 and me.skin==skin and me.human,"selected hero starts in seat one")
	check(world.game.player_count==2 and not world.game.players[2].active,"keeps duel capacity")
	check(world.game.winner<0 and world.victory.winner<0 and me.score==0 and me.damage==0,"clean round")
	check(world._keys==0 and world.controls.held.is_empty() and world.popup=="","no replay input leaks")

func _run() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		output = OS.get_cmdline_user_args()[0]
	world = load("res://main.tscn").instantiate()
	root.add_child(world)
	world.audio.muted = true
	world.set_process(false)
	world.set_physics_process(false)
	world.nickname = "海岛高手"
	world.activate("solo")
	world.activate("count:2")
	world.activate("select")
	world.activate("skin5")
	world.activate("start")
	_fresh(5)
	var chosen := 5
	for standings in [false,true]:
		await _end(standings)
		await _act("reselect")
		check(world.page=="select" and world.game.players[0].skin==chosen,"reselect opens on current hero")
		check(world.game.player_count==2 and not world.game.active,"selection holds game and capacity")
		chosen -= 1
		world.activate("skin%d"%chosen)
		world.activate("start")
		_fresh(chosen)
		await _end(standings)
		await _act("play")
		_fresh(chosen)
	world.queue_free()
	await process_frame
	print("Round actions: ",failures," failures")
	quit(1 if failures else 0)

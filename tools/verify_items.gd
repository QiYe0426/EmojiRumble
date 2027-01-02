extends SceneTree
## Run with --headless --path . --script res://tools/verify_items.gd
## In a rendered run, an optional directory after -- receives the screenshots.
const Game = preload("res://scripts/sim/match.gd")
const Room = preload("res://scripts/net/room.gd")
const View = preload("res://scripts/objects/bomb_view.gd")
const DT := 1. / 60.
var world
var game: Game
var f: Game.Fighter
var out := ""
var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		printerr("FAIL ", label)
		failures += 1


func frame(seconds: float) -> void:
	world.impact._process(seconds)
	world.world_sync.update(world, seconds)
	world.world_sync.update_camera_props(world, f, false, Vector3.ZERO, 0., f.p, seconds)


func step(count: int) -> void:
	for tick in count:
		game.tick(DT)
		frame(DT)


func capture(label: String) -> void:
	if out.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(out.path_join(label + ".png")) == OK, "capture " + label)


func collect(kind: int) -> void:
	var d = game.drops[0]
	d.delay = 0.
	d.kind = kind
	d.p = f.p + Vector3(.93, 0., .58)
	game._collect_on_contact(d)
	check(d.delay > 0., "accepted drop %s" % kind)
	frame(0.)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and DisplayServer.get_name() != "headless":
		out = args[0]
		DirAccess.make_dir_recursive_absolute(out)
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.set_physics_process(false)
	world.impact.set_process(false)
	world.audio.muted = true
	world.me = 0
	world.player_count = 2
	world.nickname = "Test"
	world.activate("back")
	world.activate("play")
	game = world.game
	f = game.players[0]
	var other := game.players[1]
	game.countdown = 0.
	for hero in game.players:
		hero.human = true
		hero.shield = 0.
	f.p = Vector3.ZERO
	f.facing = Vector3.BACK
	f.aim = f.facing
	other.p = Vector3(-5., 0., -5.)
	world.ui.hide()
	world.camera.position = Vector3(0., 2.5, 7.)
	world.camera.look_at(Vector3(0., 1.35, 0.))
	world.camera.fov = 40.
	for i in game.drops.size():
		var d = game.drops[i]
		d.delay = 0. if i < 4 else 60.
		d.kind = i % 4
		d.p = Vector3([-3.5, -1.87, 1.87, 3.5][i % 4], .0, .15)
	frame(0.)
	for i in 4:
		var model = world.goodies[i]
		check(model.visible and model.kind_id == i and model._player.current_animation == "MapIdle", "MapIdle %d" % i)
		var time: float = model._player.current_animation_position
		frame(.1)
		check(model._player.current_animation_position != time, "animates %d" % i)
	await capture("01-idle")
	for d in game.drops:
		d.delay = 60.
	world.camera.position = Vector3(1.1, 2.65, 6.8)
	world.camera.look_at(Vector3(0., 1.7, 0.))
	f.hp = 65
	collect(Game.HEART)
	check(f.hp == 20, "heart heals once on contact")
	step(34)
	check(world.charges[0].occupied_hand() == 2, "both hands squeeze the heart")
	await capture("02-heart")
	step(32)
	await capture("03-heart-pop")
	step(38)
	check(f.hp == 20 and not world.charges[0].visible, "no delayed second heal")
	collect(Game.BOLT)
	game.control(0, Vector3.RIGHT, 0, Vector3.BACK)
	step(26)
	check(f.p.x > .1 and f.bolt > 0., "walking during charge")
	check(world.avatars[0].fist_position(1).y > 1.74, "lightning reaches raised glove")
	world.camera.position += Vector3.RIGHT * f.p.x
	await capture("04-lightning")
	game.control(0, Vector3.ZERO, 0, Vector3.BACK)
	step(21)
	check(f.bolt > 0. and world.charges[0].occupied_hand() == 0, "hand free after catching lightning")
	await capture("05-charged")
	collect(Game.HAMMER)
	step(33)
	check(world.hammers[0].visible, "hammer equipped")
	await capture("06-hammer")
	other.p = f.p + Vector3.BACK * 2.52
	other.facing = Vector3.FORWARD
	other.aim = other.facing
	game.control(0, Vector3.ZERO, Game.DOWN | Game.UP, Vector3.BACK)
	for i in 24:
		step(1)
		if other.paralysis > 0.:
			break
	check(f.strike_kind == 2 and other.hp > 0 and f.bolt == 0. and other.paralysis > 0., "charged hammer contact")
	await capture("07-impact")
	step(52)
	check(other.paralysis == 0., "paralysis resolves")
	f.hp = 84
	collect(Game.HEART)
	collect(Game.BOLT)
	collect(Game.BOMB)
	step(24)
	check(f.hp == 39 and f.held == Game.BOMB and f.hammer > 0. and f.bolt > 0., "stacked pickups")
	check(world.held_bombs[0].visible and world.hammers[0].visible and world.charges[0].visible, "stacked props rendered")
	await capture("08-combined")
	f.hammer = 0.
	step(90)
	check(world.held_bombs[0]._digit.name == "Digit4", "held clock")
	await capture("09-bomb")
	var before := f.bomb_age
	var guide := Game.bomb_for(f, Vector3.LEFT, 7.)
	var low := Game.bomb_for(f, Vector3.RIGHT, 6.)
	check(is_equal_approx(guide.position().y - f.p.y, 2.09), "overhead release")
	check(is_equal_approx(low.position().y - f.p.y, 1.33), "low release")
	game.control(0, Vector3.ZERO, Game.USE, Vector3.LEFT, 7.)
	step(3)
	var ball := game.bombs[0]
	check(is_equal_approx(ball.thrown_at, before), "throw preserves fuse")
	check(ball.position().distance_to(guide.position(3. * DT)) < .001, "preview and throw agree")
	await capture("10-throw")
	verify_wire(ball)
	step(54)
	check(ball.bounces() == 1, "first high bounce")
	step(18)
	var age := ball.age
	game.combat.deflect(other, 1, ball, Vector3.RIGHT)
	ball = game.bombs[0]
	check(ball.owner == other.id and ball.age == age and ball.velocity.x > 0., "bat preserves fuse and changes owner")
	verify_wire(ball)
	step(110)
	check(game.bombs.size() == 1 and world.projectiles[0]._digit.name == "Digit1", "last tick warning")
	check(View.pulse(ball.age) > .99, "solid red warning")
	step(1)
	check(game.bombs.is_empty(), "explosion exactly five seconds after pickup")
	var pool = world.impact.get_node_or_null("BombBursts")
	check(pool != null and pool.get_child(0).visible, "explosion rendered")
	check(View.covers_hit(world.impact, ball.position(), Game.BLAST_RADIUS), "suppress duplicate impact flashes")
	step(6)
	world.camera.position = ball.position() + Vector3(-5., 5., -6.)
	world.camera.look_at(ball.position())
	await capture("11-blast")
	if pool:
		check(not View.covers_hit(world.impact, ball.position(), Game.BLAST_RADIUS), "independent follow-up hits remain visible")
	world.activate("home")
	check(not world.charges[0].visible and not world.held_bombs[0].visible and not world.hammers[0].visible, "return to menu")
	if pool:
		check(not pool.get_child(0).visible, "no burst in menu")
	print("Live items: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func verify_wire(ball: Game.Bomb) -> void:
	var guest := Room.new()
	guest.game = Game.new()
	guest.game.player_count = 2
	guest.game.reset(1)
	guest.joined = true
	guest.mode = Room.GUEST
	guest._state(guest.round_id, world.room.pack())
	check(guest.updates == 1 and guest.game.bombs.size() == 1, "accepted bomb snapshot")
	if guest.game.bombs.size() == 1:
		var b := guest.game.bombs[0]
		check(b.owner == ball.owner and b.mode == ball.mode and absf(b.age - ball.age) < .001, "wire clock and ownership")
		for t in [0., .15, .5, .93, 1.]:
			check(b.point(t).distance_to(ball.point(t)) < .001, "wire trajectory")
	guest.free()

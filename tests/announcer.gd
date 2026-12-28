extends SceneTree
## One uninterrupted match in the arena. Run with --fixed-fps 60.
## Optional --write-movie round.avi --script res://tests/announcer.gd -- <PNG directory>
const Rules = preload("res://match.gd")
const POSITIONS := [
	Vector2(-0.85,0.35), Vector2(5.15,0.45), Vector2(-3.84,0.94),
	Vector2(-1.22,-3.19), Vector2(1.12,1.44), Vector2(2.36,-1.68)
]
const SAMPLES := {
	21:"opening", 37:"first_ko", 49:"first", 82:"first_close",
	143:"windup", 147:"sweep", 156:"match_point", 187:"four",
	240:"challenge", 268:"final_ko", 278:"winner", 326:"victory", 373:"scores"
}

var world
var output := ""
var frame := 0
var errors := 0
var captures := 0
var scored: Array[int] = []
var milestones: Array[int] = []
var won_at := -1
var over_at := -1
var finished := false





func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and DisplayServer.get_name() != "headless":
		output = args[0].trim_suffix("/") + "/"
		DirAccess.make_dir_recursive_absolute(output)
	world = load("res://main.tscn").instantiate()
	if not world.get_script():
		world.free()
		world = null
		quit(2)
		return
	root.add_child.call_deferred(world)
	world.pose_sampled.connect(_observe.unbind(1))


func check(ok: bool, message: String) -> void:
	if not ok:
		errors += 1
		printerr("FAIL frame ",frame," ",message)


func _capture(label: String) -> void:
	if output.is_empty():
		return
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output+label+".png")==OK,"save "+label)
	captures += 1


func _start_match() -> void:
	world.audio.muted = DisplayServer.get_name()=="headless"
	world.me = 1
	world.activate("play")
	world.game.effect.connect(_on_effect)
	world.game.countdown = 0
	world.game.clock = 98
	world.game.rng.seed = 218
	world.yaw = -PI/2
	for f: Rules.Fighter in world.game.players:
		var pos: Vector2 = POSITIONS[f.id]
		f.human = true
		f.p = Vector3(pos.x,0,pos.y)
		f.p.y = Rules.level(f.p)
		f.hp = 100 if f.id==0 else 12
		f.aim = Vector3(0.6,0,0.8) if f.id==0 else Vector3(-pos.x*0.19,0,1).normalized()
		f.facing = f.aim
		world.avatars[f.id].position = f.p
	for drop in world.game.drops:
		drop.delay = 99
	world._reset_orbit = true


func _on_effect(kind: int, _at: Vector3, who: int, value: int, _victim: int) -> void:
	if kind == Rules.MILESTONE:
		check(who==0,"milestone belongs to the scorer")
		milestones.append(value)


func _tap(key: Key) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		root.push_input(event,true)


func _physics_process(_dt: float) -> bool:
	if frame>0:
		world.yaw = -PI/2
	return false


func _process(_dt: float) -> bool:
	if not world or not world.is_node_ready():
		return false
	frame += 1
	# The challenger uses local keyboard input. The eventual winner uses
	# the normal second-player control path. No scores or events are injected.
	match frame:
		1:
			_start_match()
		27,258:
			var target := 4 if frame==27 else 1
			var aim: Vector3 = Rules.flat(world.game.players[target].p-world.game.players[0].p)
			world.game.control(0,Vector3.ZERO,Rules.DOWN|Rules.UP,aim.normalized())
		130:
			world.game.control(0,Vector3.ZERO,Rules.SKILL,Vector3.BACK)
		234:
			_tap(KEY_K)
		262:
			_tap(KEY_J)
	return false


func _message(keyword: String) -> void:
	var text: String = world.announcement
	check(world.announcement_time>0 and text.contains(keyword) and text.contains(world.NAMES[0]),
		"expected winner's name and "+keyword+", got "+text)


func _observe() -> void:
	if frame==0 or finished:
		return
	var cam: Camera3D = world.camera
	var wide := smoothstep(69,137,frame)*(1.0-smoothstep(183,241,frame))
	var finish := smoothstep(279,328,frame)
	# Orbit the final punch to reveal the winner's expression.
	var arc := 1.19*finish
	var distance := 5.23+1.42*wide-1.28*finish
	cam.position = Vector3(-0.42-0.61*wide+distance*sin(arc),3.23+2.55*wide-0.78*finish,
		0.35+distance*cos(arc))
	cam.look_at(Vector3(0.03-0.60*wide-0.87*finish,1.45-0.18*wide,0.74-1.16*wide-0.29*finish))
	var champ: Rules.Fighter = world.game.players[0]
	while scored.size()<champ.score:
		scored.append(frame)
	if won_at<0 and world.game.winner>=0:
		won_at = frame
	if over_at<0 and world.page=="over":
		over_at = frame
	match frame:
		21:
			check(champ.score==0 and world.announcement_time<=0,"silent before any KO")
		49:
			check(champ.score==1 and world.game.players[4].dead>0,"first point from a jab")
			_message("先拔头筹")
		143:
			check(champ.score==1 and champ.cast>0,"windup precedes the next three points")
		159:
			check(champ.score==4 and champ.cast_hits==3 and world.game.winner<0,"shockwave earns match point")
			_message("赛点")
		240:
			check(world.game.players[1].dash>0,"local challenger dashes into range")
		281:
			check(world.game.winner==0 and world.me!=0 and champ.score==5,"another fighter wins")
			_message("获胜")
		315:
			check(world.page=="game" and won_at>0,"final knockout stays visible before results")
		388:
			check(milestones==[1,4,5],"only first point, match point and victory are announced")
			check(won_at>0 and over_at-won_at>=60 and over_at-won_at<=120 and world.page=="over",
				"results follow the last KO within two seconds")
			finished = true
			_finish()
	if SAMPLES.has(frame):
		_capture(SAMPLES[frame])


func _finish() -> void:
	# Keep the last movie frame on the results screen.
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
	world.audio.muted=true
	world.activate("play")
	check(world.announcement=="" and world.announcement_time<=0 and world.game.winner<0,
		"restart clears the previous announcement")
	print("Announcer: ",errors," failures, scores on ",scored,", results on ",over_at,", PNGs ",captures)
	quit(1 if errors else 0)

extends SceneTree
## One uninterrupted match in the arena. Run with --fixed-fps 60.
## Optional --write-movie round.avi --script res://tests/announcer.gd -- <PNG directory>
const Rules = preload("res://match.gd")
# The east shore gives each opponent a clear outward path. Initial damage
# puts everyone in launch range. Only normal impacts and ring-outs add points.
const STAGE := Vector3(20.35,0,-4.5)
const POSITIONS := [
	Vector2.ZERO, Vector2(2.6,4.85), Vector2(2.36,-1.0),
	Vector2(1.1,-3.14), Vector2(2.52,1.01), Vector2(0.22,-1.70)
]
const PERCENT := [0, 375, 106, 111, 350, 115]
const SAMPLES := {
	21:"opening", 41:"first_hit", 77:"first_ko", 87:"first", 110:"first_close",
	166:"windup", 179:"sweep", 223:"match_point", 252:"four",
	280:"challenge", 315:"final_hit", 349:"final_ko", 402:"winner", 462:"victory", 548:"scores"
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
var ring_outs := 0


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
	world.audio.muted = true
	world.me = 1
	world.activate("play")
	world.game.effect.connect(_on_effect)
	world.game.countdown = 0
	world.game.clock = 98
	world.game.rng.seed = 218
	world.yaw = 0
	for f: Rules.Fighter in world.game.players:
		var pos: Vector2 = POSITIONS[f.id]
		f.human = true
		f.p = STAGE+Vector3(pos.x,0,pos.y)
		f.p.y = Rules.level(f.p)
		check(Rules.flat(f.p).length()<Rules.Terrain.RADIUS and not Rules.Cover.occupied(f.p), "clear shore start")
		f.hp = PERCENT[f.id]
		f.aim = Vector3(0.6,0,0.8) if f.id==0 else Rules.flat(STAGE-f.p).normalized()
		f.facing = f.aim
		world.avatars[f.id].position = f.p
	for drop in world.game.drops:
		drop.delay = 99
	world._reset_orbit = true


func _on_effect(kind: int, _at: Vector3, who: int, value: int, _victim: int) -> void:
	if kind == Rules.KNOCKOUT:
		var pos: Vector3 = world.game.players[who].p
		check(value==0 and (Rules.flat(pos).length()>=Rules.RING_OUT_RADIUS or pos.y<=Rules.Terrain.SEA_LEVEL),
			"every point follows a real boundary crossing")
		ring_outs += 1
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
		world.yaw = 0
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
		27,298:
			var target := 4 if frame==27 else 1
			var aim: Vector3 = Rules.flat(world.game.players[target].p-world.game.players[0].p)
			world.game.control(0,Vector3.ZERO,Rules.DOWN|Rules.UP,aim.normalized())
		153:
			world.game.control(0,Vector3.ZERO,Rules.SKILL,Vector3.BACK)
		274:
			_tap(KEY_K)
		302:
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
	var wide := smoothstep(118,165,frame)*(1.0-smoothstep(226,280,frame))
	var group := 1.0-smoothstep(260,290,frame)
	var finish := smoothstep(349,396,frame)
	# Follow each launch toward open water, then arc back around to the victor.
	var flight := smoothstep(35,64,frame)*(1.0-smoothstep(72,111,frame))
	var last_flight := smoothstep(307,337,frame)*(1.0-smoothstep(349,387,frame))
	flight += last_flight
	var center := STAGE + Vector3(1.15+4.2*flight-1.15*finish+0.55*group,1.27+0.95*flight,0.62*group+1.15*flight)
	center += Vector3(1.4,0.0,1.55)*last_flight
	var arc := -0.67-0.20*group-0.22*last_flight+1.82*finish
	var distance := 6.7+1.4*group+2.1*wide+4.4*flight+1.3*last_flight-2.82*finish
	if world.game.winner<0:
		cam.position = center+Vector3(distance*sin(arc),2.7+1.12*group+1.75*wide+1.32*flight-1.58*finish,distance*cos(arc))
		cam.look_at(center)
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
		41:
			check(champ.score==0 and world.game.players[4].hp>PERCENT[4],"first hit launches without immediately scoring")
		87:
			check(champ.score==1 and world.game.players[4].dead>0,"first point from a jab")
			_message("先拔头筹")
		166:
			check(champ.score==1 and champ.cast>0,"windup precedes the next three points")
		223:
			check(champ.score==4 and champ.cast_hits==3 and world.game.winner<0,"shockwave earns match point")
			_message("赛点")
		280:
			check(world.game.players[1].dash>0,"local challenger dashes into range")
		360:
			check(world.game.winner==0 and world.me!=0 and champ.score==5,"another fighter wins")
			_message("获胜")
		395:
			check(world.page=="game" and won_at>0,"final knockout stays visible before results")
		556:
			check(ring_outs==5 and scored.size()==5,"five credited ring-outs")
			check(milestones==[1,4,5],"only first point, match point and victory are announced")
			check(won_at>0 and absf(over_at-won_at-world.Victory.DURATION*60.)<=2 and world.page=="over",
				"results follow the entire winner presentation")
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
	check(world.announcement=="" and world.announcement_time<=0 and world.game.winner<0 and
		world.game.players[0].score==0 and world.game.players[1].hp==0, "restart clears the previous announcement, points and damage")
	print("Announcer: ",errors," failures, scores on ",scored,", results on ",over_at,", PNGs ",captures)
	quit(1 if errors else 0)

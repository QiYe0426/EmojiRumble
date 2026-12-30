extends SceneTree
## Six-second, two-shot replay. Run with --fixed-fps 30, 60, 144 or 240.
## Add --write-movie clip.avi before --script, or pass a PNG directory after --.
const Rules = preload("res://match.gd")
const STEP: AABB = Rules.Cover.Forts.BLOCKS[12]
const LANE_YAW := -.084 # Offset the shoulder camera to put the reticle on the lane.
const CUT := 108
const HOLD := 221
const RELEASE := 300
const END := 360
const SAMPLES := {
	32:"approach",46:"lane",55:"point",59:"pull",78:"round",
	133:"duel",145:"extend",196:"recoil",251:"charge",
	299:"hold",301:"release",312:"reach",324:"heavy_recoil",354:"settle"
}

var world
var frame := 0
var errors := 0
var output := ""
var captures := 0
var starts: Array[int] = []
var impacts: Array[int] = []
var pending := false
var expected := 0
var last_hp := 0
var pull_peak := 0.0
var held_hand := 0
var radius := 0.0
var largest_change := 0.0
var last_glove := Vector3.ZERO
var visible_hits:=0
var checked:=-1
var sample_time:=0.0
var jab_samples:=0
var last_extension:=0.0
var last_pull:=0.0
var pull_samples:=0


# Observe the game after every simulation step, including both steps that
# can occur before a single 30 Hz pose. Keep mesh checks on real poses.
class TickObserver extends Node:
	signal stepped

	func _physics_process(_dt: float) -> void:
		stepped.emit()


func _initialize() -> void:
	if not OS.get_cmdline_user_args().is_empty() and DisplayServer.get_name() != "headless":
		output = OS.get_cmdline_user_args()[0].trim_suffix("/") + "/"
		DirAccess.make_dir_recursive_absolute(output)
	world = load("res://main.tscn").instantiate()
	var observer := TickObserver.new()
	observer.process_physics_priority = world.process_physics_priority + 1
	observer.stepped.connect(_after_tick)
	world.add_child(observer)
	root.add_child.call_deferred(world)
	world.pose_sampled.connect(_after_pose.unbind(1))


func check(ok: bool, message: String) -> void:
	if not ok:
		errors += 1
		printerr("FAIL frame ",frame," ",message)


func capture(label: String) -> void:
	if output.is_empty():
		return
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output+label+".png") == OK,"write "+label)
	captures += 1


func stage(duel: bool) -> void:
	world.me = 1
	world.activate("play")
	world.game.countdown = 0
	world.game.clock = 98 if duel else 100
	world.yaw = PI/2 if duel else LANE_YAW
	if not duel:
		world.pitch = .222
	for f: Rules.Fighter in world.game.players:
		f.human = true
		if f.id > 1:
			f.dead = 100
			continue
		# The southern crate absorbs knockback. All movement after this cut
		# comes from live combat, including airborne reactions and recovery.
		if duel:
			f.p = Vector3(STEP.position.x-(2.77 if f.id==1 else 0.88),0,STEP.get_center().z)
			f.aim = Vector3.RIGHT if f.id == 1 else Vector3(-0.62,0,0.78).normalized()
		else:
			f.p = Vector3(0.75,0,4.03) if f.id == 1 else Vector3(-1.06,0,0)
			f.aim = Vector3.FORWARD if f.id == 1 else Vector3.BACK
		f.p.y = Rules.level(f.p)
		f.v = Vector3.ZERO
		f.grounded = true
		f.facing = f.aim
		world.avatars[f.id].position = f.p
	for drop in world.game.drops:
		drop.delay = 99
	world._reset_orbit = true


func mouse(down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = root.get_visible_rect().get_center()
	event.global_position = event.position
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	root.push_input(event,true)


func _physics_process(_dt: float) -> bool:
	# Ignore live pointer drift while the movie writer is recording.
	if frame >= CUT:
		world._face_closest()
	elif frame > 0:
		world.yaw = LANE_YAW
	return false


func _after_tick() -> void:
	frame += 1
	if frame==78:
		var a: Rules.Fighter = world.game.players[1]
		var b: Rules.Fighter = world.game.players[0]
		check(a.cast_hits == 1 and b.hp == 0 and a.damage == 0,"one harmless outer pull")
		check(absf(b.p.x-0.75)<0.02 and absf(b.p.z)<0.02,"perpendicular trajectory")
	if frame>CUT:
		_check_punch(world.game.players[1],world.game.players[0])
	# Queue the next command only after checking the completed game step.
	match frame:
		1:
			world.audio.muted = DisplayServer.get_name() == "headless"
			stage(false)
		32,42:
			for down in [true,false]:
				var event := InputEventKey.new()
				event.keycode = KEY_R
				event.physical_keycode = KEY_R
				event.pressed = down
				root.push_input(event,true)
		CUT:
			stage(true)
		138,151,167,HOLD:
			mouse(true)
		141,154,170,RELEASE:
			mouse(false)


func _after_pose() -> void:
	if frame==0:
		return
	var a: Rules.Fighter = world.game.players[1]
	var b: Rules.Fighter = world.game.players[0]
	# These two observer angles leave the game's aim, FOV and hit shake intact.
	var cam: Camera3D = world.camera
	var visual_frame:=frame+Engine.get_physics_interpolation_fraction()
	if frame < CUT:
		var glide := smoothstep(8,91,visual_frame)
		cam.position = Vector3(-1.67+0.41*glide,3.75-0.59*glide,4.45-0.86*glide)
		cam.look_at(Vector3(-0.48+0.68*glide,1.02,-0.24-0.63*glide))
		var victim = world.avatars[0]
		pull_peak = maxf(pull_peak,victim._force)
		if not is_equal_approx(last_pull,victim._force):
			pull_samples+=1
			last_pull=victim._force
		if checked==frame:
			return
		if checked<78 and frame>=78:
			check(pull_peak > 0.95 and not victim._deformed,"recovered after full stretch")
	else:
		var glide := smoothstep(CUT,RELEASE,visual_frame)
		var anchor := Vector3(STEP.position.x,0,STEP.get_center().z)
		cam.position = anchor+Vector3(-3.52+1.03*glide,3.14-0.48*glide,4.34-0.24*glide)
		cam.look_at(anchor+Vector3(-1.73-0.21*glide,1.08,-0.02))
		if frame>138 and frame<=148:
			var extension:float=world.avatars[1]._last_strike
			if frame<148:
				check(extension+0.0001>=last_extension,"no backwards step on the way to contact")
			if extension>0 and extension<1 and not is_equal_approx(extension,last_extension):
				jab_samples+=1
			last_extension=extension
			sample_time=world.get_process_delta_time()
		if checked==frame:
			return
		_check_glove(a,b)
	for sample in SAMPLES:
		if checked<sample and frame>=sample:
			capture(SAMPLES[sample])
	checked=frame
	if frame >= END:
		if sample_time>0 and sample_time<0.009:
			check(jab_samples>=11 and pull_samples>=14,"high-refresh display receives intermediate poses")
		print("Distinct extensions of first jab: ",jab_samples,", pull changes: ",pull_samples)
		check(starts.size()==5 and impacts.size()==5,"three quick taps, one held jab and one release")
		check(visible_hits==impacts.size(),"every impact shown on screen")
		check(b.hp == (5*Rules.FIST_DAMAGE[1]+6+22),"three-hit finisher and full heavy damage")
		check(not a.charging and a.fist<=0 and a.power==0,"complete recovery")
		print("Flow: ",errors," failures. Starts ",starts,", hits ",impacts,
			", max release radius step %.4f m, "%largest_change,captures," captures")
		quit(1 if errors else 0)


func _check_punch(a: Rules.Fighter, b: Rules.Fighter) -> void:
	if a.punch_pending and not pending:
		starts.append(frame)
		var windup := 16 if frame>RELEASE else 9
		check(roundi(a.strike_delay*60.0)==windup,"declared windup matches attack")
		expected = frame+windup
		check(a.strike_kind == (1 if frame>RELEASE else 0),"correct attack type")
	if b.hp != last_hp:
		impacts.append(frame)
		check(frame==expected and pending and not a.punch_pending,"damage on contact tick")
		var stop_ticks := 5 if a.combo==3 or a.strike_kind==1 else 3
		check(is_equal_approx(a.hitstop,stop_ticks/60.0) and b.hitstop>0. and b.hitstop<a.hitstop,"victim leaves impact pause first")
		check(Rules.invulnerable(a) and Rules.invulnerable(b),"both fighters protected on contact")
		check(Rules.punch_pose(a).x>0.98,"contact at full extension")
		last_hp = b.hp
	pending = a.punch_pending
	if frame==213:
		check(impacts.size()==3 and a.combo==3,"rapid inputs commit exactly three hits")
	if frame==RELEASE:
		check(a.power>=0.999 and a.charging and impacts.size()==4,"heavy punch stored until mouse up")
		held_hand = -a.hand


func _check_glove(a: Rules.Fighter, b: Rules.Fighter) -> void:
	var actor = world.avatars[1]
	if visible_hits<impacts.size():
		visible_hits+=1
		var glove: Transform3D = actor._fists[1 if a.hand>0 else 0].global_transform
		var gap:=preload("res://tests/glove_surface.gd")._gap(glove,world.avatars[b.id]._head.global_transform)
		check(absf(gap)<.001,"visible glove touches target, gap "+str(gap))
		capture("hit%d"%visible_hits)
	if frame>=RELEASE-1 and frame<=RELEASE+17:
		# At 30 Hz the last held pose may be one tick before mouse up.
		var hand := -a.hand if frame<RELEASE else held_hand
		var fist: MeshInstance3D = actor._fists[1 if hand>0 else 0]
		# A stretched glove can change axes without losing volume.
		var next := pow(absf(fist.basis.determinant()),1.0/3.0)
		if frame<=RELEASE:
			check(next>0.37,"enlarged glove before release")
		else:
			var steps := frame-checked
			var change := absf(next-radius)/steps
			largest_change = maxf(largest_change,change)
			check(change<0.055 and next>0.32,"no transient shrink on release")
			check(a.hand==held_hand,"held glove performs the strike")
			if checked<=RELEASE:
				check(fist.position.distance_to(last_glove)<0.20*steps,"no pose reset on mouse up")
		radius = next
		last_glove = fist.position

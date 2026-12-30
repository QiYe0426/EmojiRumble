extends SceneTree
## Six live duels, 18 seconds at 60 fps. Run with --fixed-fps 60.
## Add --write-movie showcase.avi before --script to record the viewport.
## An optional folder after -- receives strike0.png, skill0.png and phase stills.

const Rules = preload("res://match.gd")
const Face = preload("res://fighter_view.gd")
const SHOT := 180
const JAB := 24
const CAST := 83
const ICE_HOLD := 45
const TARGETS := [1, 0, 3, 2, 5, 4]
const LANE := [-0.24, 0.38, -1.20, 0.84, 1.84, -2.23]
const GAP := [2.30, 2.32, 2.35, 2.48, 1.61, 2.42]
const SIDE := [0.08, 0.26, -0.10, 0.08, 0.05, -0.20]
const ELEVATION := [1.60, 2.13, 1.45, 1.57, 2.21, 1.54]
const HERO_BEAT := [5, 7, 4, 7, 6, 16]

var world
var frame := -1
var shot := -1
var beat := 0
var errors := 0
var output := ""
var captures := 0
var last_tick := -1
var sampled := -1
var forward := Vector3.RIGHT
var side := Vector3.BACK
var focus := Vector3.ZERO
var radius := 0.0
var jab_contact := -1
var skill_contact := -1
var last_hp := 0
var swings := 0
var casts := 0
var lowest_distance := INF





func _initialize() -> void:
	# Fail before recording a silent or unanimated movie if a view cannot load.
	for path in ["res://main.gd", "res://fighter_view.gd", "res://skill_fx.gd", "res://impact.gd"]:
		var source := load(path) as Script
		if not source or not source.can_instantiate():
			printerr("Cannot load ", path)
			quit(1)
			return
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and DisplayServer.get_name() != "headless":
		output = args[0].replace("\\", "/").trim_suffix("/") + "/"
		if DirAccess.make_dir_recursive_absolute(output) != OK:
			printerr("Cannot create capture directory ", output)
			quit(1)
			return
	world = load("res://main.tscn").instantiate()
	root.add_child.call_deferred(world)
	world.pose_sampled.connect(_after_pose)


func _check(ok: bool, message: String) -> void:
	if not ok:
		errors += 1
		printerr("FAIL ", shot, " frame ", beat, " ", message)


func _capture(label: String) -> void:
	if output.is_empty():
		return
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(output + label + ".png") == OK, "save " + label)
	captures += 1


func _stage() -> void:
	world.me = shot
	world.nickname = "海岛高手"
	world.activate("play")
	world.game.countdown = 0
	world.game.clock = 108 - shot * 3
	world.yaw = PI / 2.0 + LANE[shot]
	forward = world.view_forward()
	side = forward.cross(Vector3.UP)
	var start := forward * (-1.35 if shot != 1 else -2.65)
	for f: Rules.Fighter in world.game.players:
		f.human = f.id == shot
		f.next_think = 10.0
		if f.id != shot and f.id != TARGETS[shot]:
			f.dead = 100
			continue
		f.p = start if f.id == shot else start + forward * GAP[shot] + side * SIDE[shot]
		f.p.y = Rules.level(f.p)
		f.aim = forward if f.id == shot else (side + forward * 0.07).normalized()
		f.facing = f.aim
		f.v = Vector3.ZERO
		f.grounded = true
		world.avatars[f.id].position = f.p
	# Give the last character room to demonstrate the skill's healing effect.
	if shot == 5:
		world.game.players[shot].hp = 81
	for drop in world.game.drops:
		drop.delay = 99.0
	world._reset_orbit = true
	jab_contact = -1
	skill_contact = -1
	last_hp = 0
	swings = 0
	casts = 0
	lowest_distance = INF


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	root.push_input(event, true)


func _physics_process(_dt: float) -> bool:
	if shot >= 0:
		world.yaw = PI / 2.0 + LANE[shot]
		if (shot == 1 and beat == CAST) or (shot == 3 and beat >= CAST and beat <= CAST + ICE_HOLD):
			world._face_closest()
		if shot == 1:
			# Turn back towards the opponent after dashing past them.
			world.yaw += 1.92 * smoothstep(114.0, 136.0, beat)
	return false


func _process(_dt: float) -> bool:
	if not world.is_node_ready() or last_tick == Engine.get_physics_frames():
		return false
	last_tick = Engine.get_physics_frames()
	frame += 1
	beat = frame % SHOT
	if frame == 0:
		world.audio.muted = DisplayServer.get_name() == "headless"
		world.game.effect.connect(_event)
		world.ui.draw.connect(_caption)
	if beat == 0:
		shot += 1
		_stage()
	if shot==1 and beat==CAST-8:
		_key(KEY_R,true)
		_key(KEY_R,false)
	match beat:
		JAB: _key(KEY_J, true)
		JAB + 2: _key(KEY_J, false)
	if beat == CAST - (0 if shot == 3 else 2):
		_key(KEY_R, true)
	if beat == CAST + (ICE_HOLD if shot == 3 else 0):
		_key(KEY_R, false)
	return false


func _event(kind: int, _at: Vector3, who: int, _value: int, _victim: int) -> void:
	if who != shot:
		return
	if kind == Rules.SWING:
		swings += 1
	elif kind == Rules.SPECIAL:
		casts += 1


# Draw into the live HUD so the type and button styling match the game.
func _caption() -> void:
	if shot < 0:
		return
	var ui = world.ui
	var tint := Face.tint(shot).lightened(0.28)
	var stage := smoothstep(0.0, 10.0, beat)
	var y := 746.0 + 94.0 * (1.0 - stage)
	var casting := beat >= CAST
	ui._box(Vector2(249, y), Vector2(442, 68), ui.INK, 26)
	ui._text("%02d" % (shot + 1), Vector2(67, y), 26, tint, 0, ui.INK, true)
	ui._text(world.NAMES[shot], Vector2(148, y), 24, ui.PAPER, 0, ui.INK, true)
	ui.draw_line(Vector2(208, y - 15), Vector2(208, y + 15), Color("405e83"), 2)
	ui._box(Vector2(246, y), Vector2(31, 32), tint if not casting else Color("355374"), 8)
	ui._text("J", Vector2(246, y), 19, ui.PAPER if casting else ui.INK)
	ui._text("快拳", Vector2(293, y), 18, ui.PAPER if not casting else Color("9ab1cd"))
	ui._box(Vector2(344, y), Vector2(31, 32), tint if casting else Color("355374"), 8)
	ui._text("R", Vector2(344, y), 19, ui.INK if casting else ui.PAPER)
	ui._text(Rules.SKILL_NAMES[shot], Vector2(410, y), 19, ui.PAPER if casting else Color("9ab1cd"))


# The observer only adjusts framing. Positions, aim, FOV, recoil and all
# contact timing continue to come from the normal game loop.
func _compose(dt: float) -> void:
	var actor: Vector3 = world.avatars[shot].position
	var target: Vector3 = world.avatars[TARGETS[shot]].position
	var separation := Rules.flat(target - actor).length()
	var time := beat + Engine.get_physics_interpolation_fraction()
	var glide := smoothstep(0.0, float(SHOT), time)
	var casting := smoothstep(CAST - 22, CAST + 7, time)
	var wide := smoothstep(3.7, 8.0, separation)
	var angle := lerpf(0.61 - 0.15 * glide, 0.19, wide)
	var desired := actor.lerp(target, 0.62 - 0.10 * wide) + Vector3.UP * 0.97
	var distance := maxf(4.32 - 0.40 * glide + 0.55 * casting, separation * 0.84 + 0.68)
	if shot == 1:
		var glide_past := smoothstep(87.0, 102.0, time) * (1.0 - smoothstep(106.0, 138.0, time))
		desired += forward * glide_past
		distance += 0.34 * casting + 0.61 * glide_past
		angle += 0.15 * casting * (1.0 - smoothstep(104.0, 140.0, time))
	elif shot == 3:
		distance += 0.81 * casting
	elif shot == 0 or shot == 2:
		# Open the framing just before the target is launched.
		distance += 0.88 * smoothstep(84.0, 101.0, time) * (1.0 - wide)
	if beat == 0:
		focus = desired
		radius = distance
	else:
		focus = focus.lerp(desired, 1.0 - exp(-dt * 15.0))
		radius = lerpf(radius, distance, 1.0 - exp(-dt * 12.0))
	var height: float = ELEVATION[shot] - glide * 0.28 + wide * 1.22
	var camera: Camera3D = world.camera
	camera.position = focus + (side * cos(angle) + forward * sin(angle)) * radius + Vector3.UP * height
	camera.look_at(focus)


func _after_pose(dt: float) -> void:
	if shot < 0:
		return
	_compose(dt)
	if sampled == frame:
		return
	sampled = frame
	var a: Rules.Fighter = world.game.players[shot]
	var b: Rules.Fighter = world.game.players[TARGETS[shot]]
	var strike := "strike%d" % shot
	var skill := "skill%d" % shot
	var arrival := CAST + 1 + (ICE_HOLD if shot == 3 else roundi(Rules.CAST_DELAY[shot] * 60.0))
	if beat == JAB + 4:
		_check(a.punch_pending and b.hp == 0, "jab anticipation")
		var hand: Vector3 = world.avatars[shot].fist_position(a.hand)
		_check((hand-world.avatars[shot].position).dot(a.facing)<-.35, "visible glove draw before extension")
		_capture(strike + "_windup")
	if beat == JAB + 8:
		_capture(strike + "_release")
	if beat == JAB + 30:
		_capture(strike + "_recover")
	if beat == CAST + 1 + roundi(Rules.CAST_DELAY[shot] * 32.0):
		_check(a.cast_pending and casts == 0, "skill anticipation")
		if shot == 3:
			_check(world._ice_foci[shot].visible, "ice gathers before the hold pose")
		_capture(skill + "_windup")
	if shot == 3 and beat == CAST + 30:
		var prism: Node3D = world._ice_foci[shot]
		var hands: Array = world.avatars[shot]._fists
		var up := a.facing.cross(Vector3.UP).cross(Rules.skill_axis(a))
		_check(prism.visible and a.cast_pending, "held prism stays visible")
		_check((hands[1].global_position-prism.global_position).dot(up)>.9, "upper hand above the prism")
		_check((hands[0].global_position-prism.global_position).dot(up)<-.3, "lower hand braces the prism")
	if beat == arrival - (0 if shot == 1 else 2):
		_capture(skill + "_release")
	if beat == arrival:
		_check(casts == 1 and not a.cast_pending, "one release on the advertised frame")
	if b.hp > last_hp:
		if beat < CAST:
			jab_contact = beat
			_check(beat == JAB + 10 and b.hp == Rules.FIST_DAMAGE[shot], "jab hit and damage")
			_check(a.hitstop > 0 and b.hitstop > 0, "hit stop")
			_capture(strike)
		elif skill_contact < 0:
			skill_contact = beat
			_check(beat >= arrival and beat <= arrival + 12, "skill contact timing")
			_capture(skill + "_impact")
		last_hp = b.hp
	if skill_contact >= 0 and beat == skill_contact + HERO_BEAT[shot]:
		_capture(skill)
	if beat == arrival + 40:
		_capture(skill + "_recover")
	if beat == jab_contact or beat == skill_contact:
		for id in [a.id, b.id]:
			var pos: Vector3 = world.avatars[id].position
			_check(world.camera.is_position_in_frustum(pos + Vector3.UP), "fighter in frame on contact")
	if beat >= CAST:
		lowest_distance = minf(lowest_distance, Rules.flat(a.p - b.p).length())
	if beat == SHOT - 1:
		_check(swings == 1 and casts == 1 and jab_contact >= 0 and skill_contact >= 0, "both attacks connected")
		_check(a.cast <= 0 and a.fist <= 0 and a.recovery <= 0 and not a.punch_pending, "complete follow-through")
		_check(b.hp > 0 and b.dead <= 0, "opponent survived the shot")
		match shot:
			1: _check(is_equal_approx(a.travel, Rules.SKILL_RANGES[shot]), "full dash")
			3: _check(b.frozen > 0, "target encased in ice")
			4: _check(not world.game.clouds.is_empty() and b.poisoned > 0, "active poison")
			5: _check(a.hp == 72 and lowest_distance < 2.5, "damage reduction and pull")
		print("Shot %d: jab %d, skill %d, target percent %d" % [shot, jab_contact, skill_contact, b.hp])
		if shot == Rules.COUNT - 1:
			print("Showcase: %d frames, %d captures, %d failures" % [frame + 1, captures, errors])
			quit(1 if errors else 0)

extends SceneTree
## The demo drives the regular controls from a small autoplayer.
## --write-movie .../game.avi --fixed-fps 60 --script res://tests/demo.gd
const Rules = preload("res://match.gd")
var world
var frame := 0
var held := {}
var swing := 0
var next_dash := 0
var next_jump := 0
var next_guard := 0
var guarding_until := 0
var next_throw := 0
var events := {}

func _on_effect(kind:int, _where:Vector3, who:int, _value:int, _victim:int) -> void:
	if who==world.me and kind>=Rules.GUARD_START:
		events.get_or_add(world.CUES[kind],[]).append(frame)

func _slide(x:float,down:bool) -> void:
	var event:=InputEventMouseButton.new()
	event.position=Vector2(x,405)
	event.global_position=event.position
	event.button_index=MOUSE_BUTTON_LEFT
	event.pressed=down
	event.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(event,true)

func _initialize() -> void:
	world = load("res://main.tscn").instantiate()
	root.add_child.call_deferred(world)

func press(code: Key, down: bool) -> void:
	if held.get(code,false) == down:
		return
	held[code] = down
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func _physics_process(_dt: float) -> bool:
	if not world.is_node_ready():
		return false
	frame += 1
	if frame in range(36,82):
		var drag:=InputEventMouseMotion.new()
		drag.position=Vector2(612.0+126.0*smoothstep(36,81,frame),405)
		drag.global_position=drag.position
		drag.button_mask=MOUSE_BUTTON_MASK_LEFT
		root.push_input(drag,true)
	match frame:
		18:
			world.audio.muted=DisplayServer.get_name()=="headless"
			if not world._automated or FileAccess.file_exists(world.settings_path):
				quit(1)
				return false
			world.activate("settings")
		35:
			_slide(612,true)
		82:
			_slide(738,false)
			if not is_equal_approx(world.sensitivity,1.7):
				printerr("Demo slider failed")
				quit(1)
			DirAccess.remove_absolute(ProjectSettings.globalize_path(world.settings_path))
		106:
			world.activate("back")
			world.activate("select")
		118, 141:
			press(KEY_D, true)
			press(KEY_D, false)
		164:
			press(KEY_ENTER,true)
			press(KEY_ENTER,false)
			if world.page != "game" or world.game.players[world.me].skin != 2:
				printerr("Input check failed")
				quit(1)
			var game: Rules = world.game
			game.effect.connect(_on_effect)
			game.rng.seed = 31051 if OS.get_cmdline_user_args().is_empty() else int(OS.get_cmdline_user_args()[0])
			for f in game.players:
				f.next_attack = game.rng.randf_range(0.2, 0.7)
				f.bot_special = game.rng.randf_range(1.5,3.5)
			var layout := [Vector2(0.7,3.6),Vector2(-3,4.8),Vector2(-4.5,-4.5),Vector2(4.5,-6),Vector2(3,5),Vector2(1.8,-8.8)]
			for i in game.drops.size():
				var place: Vector2 = layout[i]
				game._drop_at(game.drops[i],atan2(place.x,place.y),place.length(),[0,1,2,3,3,1][i])
		1320:
			print("DEMO RUN ",world.game.clock," seconds left, damage=",world.game.players[world.me].damage," score=",world.game.players[world.me].score)
			print("DEMO ACTIONS ",events)
			# The movie writer drains the last audio buffer after this frame.
			world.audio.muted=true
			for voice in world.audio._voices:
				voice.stop()
		1330:
			quit()
	if world.page == "game" and world.game.countdown <= 0:
		_pilot()
	return false

func _pilot() -> void:
	var game: Rules = world.game
	var f := game.players[world.me]
	var pos := Rules.flat(f.p)
	var target := game._nearest(f,34,2.5)
	var goal := Vector3.ZERO
	if target >= 0:
		goal = Rules.flat(game.players[target].p)
	var delta := goal - pos
	var strike_dist := delta.length()
	var best := minf(4.6,strike_dist * 0.83)
	if f.held<0:
		for item in game.drops:
			if item.delay > 0 or (item.kind == 2 and f.hp<=22):
				continue
			var d := Rules.flat(item.p)-pos
			if d.length()<best and not Rules.Cover.blocked(f.p+Vector3.UP,item.p+Vector3.UP):
				best=d.length()
				delta=d
	if pos.length()>14.9:
		delta = -pos
	if frame<262:
		delta = Vector3(0.38,0,-2)
	if f.dead>0 or f.frozen>0:
		for code in [KEY_J,KEY_W,KEY_A,KEY_D,KEY_E,KEY_R,KEY_SPACE,KEY_K,KEY_G,KEY_C,KEY_CTRL]:
			press(code,false)
		return
	var want := atan2(delta.x,-delta.z)
	var difference := wrapf(want-world.yaw,-PI,PI)
	var pitch_goal := 0.33
	if f.held==0:
		pitch_goal = clampf((12.6-strike_dist)/17,0.08,0.53)
	var ev := InputEventMouseMotion.new()
	ev.relative = Vector2(clampf(difference,-0.051,0.051)/0.0034,clampf(pitch_goal-world.pitch,-0.012,0.012)/0.0026)
	ev.relative /= world.sensitivity
	root.push_input(ev,true)
	var aligned := absf(difference)<0.52
	press(KEY_W,absf(difference)<1.1 and delta.length()>1.58)
	press(KEY_A,difference < -0.65 and difference > -1.7)
	press(KEY_D,difference > 0.65 and difference < 1.7)
	if aligned and next_guard<frame and f.guard_cd<=0 and strike_dist<2.65 and f.grounded:
		guarding_until=frame+22
		next_guard=frame+243
	var guarding:=frame<guarding_until
	var grabbing:=not guarding and next_throw<frame and aligned and strike_dist<2.1 and f.throw_cd<=0 and f.grounded
	if grabbing:
		next_throw=frame+202
	press(KEY_C,guarding)
	press(KEY_G,grabbing)
	press(KEY_CTRL,not f.grounded and f.p.y-Rules.level(f.p)>1.9 and strike_dist<3.3 and not f.diving)
	var punch_distance := Rules.reach_for(f.id,Rules.attack_type(f))-0.1+(0.58 if f.dash>0 else 0.0)
	if not guarding and not grabbing and aligned and strike_dist<punch_distance and swing<frame and f.recovery<=0.035:
		swing = frame + (26 if frame%4 == 0 else 3)
	press(KEY_J,not guarding and not grabbing and frame<swing)
	press(KEY_E,f.held>=0 and (f.held!=0 or (aligned and frame>226)))
	press(KEY_R,not guarding and not grabbing and aligned and f.skill_cd<=0.02 and strike_dist<4.65 and f.recovery<0.03 and not f.charging and frame>425)
	var dash := not guarding and next_dash<frame and aligned and delta.length()>3.4 and frame>268
	press(KEY_K,dash)
	if dash:
		next_dash=frame+110
	var jump := not guarding and f.grounded and next_jump<frame and frame>460
	press(KEY_SPACE,jump)
	if jump:
		next_jump = frame+149


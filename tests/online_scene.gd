extends SceneTree
## Start the relay separately and set EMOJI_RELAY_URL=ws://127.0.0.1:28427/room.
## godot --headless --path EmojiRumble --script res://tests/online_scene.gd
## Only an explicit -- --public-test permits the game's configured public URL.
## This script starts its own second Godot process. Only the six-digit invite
## crosses the filesystem. All inputs, events and snapshots go via the relay.

const Rules = preload("res://match.gd")
const Room = preload("res://room.gd")
const HOST_SKIN := 0
const GUEST_SKIN := 3
const HIT_DAMAGE := 16
const SCRIPT := "res://tests/online_scene.gd"

var world
var guest := false
var public_test := false
var phase := "boot"
var deadline := 0
var child := -1
var child_done := false
var invite_file := ""
var guest_log := ""
var invite := ""
var initial_updates := 0
var events: Array[int] = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	public_test = "--public-test" in args
	guest = "--guest" in args
	if not public_test and not _loopback(OS.get_environment("EMOJI_RELAY_URL")):
		_fail("set EMOJI_RELAY_URL to ws://127.0.0.1:28427/room before running")
		return
	var token := "%d%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	if guest:
		var index := args.find("--guest")+1
		if index>=args.size() or not _digits(args[index]):
			_fail("guest missing run identifier")
			return
		token = args[index]
	invite_file = "user://online_scene_%s.txt" % token
	guest_log = "user://online_scene_%s_guest.log" % token
	deadline = Time.get_ticks_msec() + (60000 if guest else 90000)
	var scene := load("res://main.tscn") as PackedScene
	if scene == null:
		_fail("main scene unavailable")
		return
	world = scene.instantiate()
	root.add_child.call_deferred(world)


func _digits(s: String) -> bool:
	if s.is_empty():
		return false
	for i in s.length():
		if s.unicode_at(i)<48 or s.unicode_at(i)>57:
			return false
	return true


func _loopback(url: String) -> bool:
	for prefix: String in ["ws://127.0.0.1:", "ws://localhost:", "ws://[::1]:"]:
		if url.begins_with(prefix) and url.ends_with("/room"):
			var port := url.trim_prefix(prefix).trim_suffix("/room")
			return _digits(port) and port.length()<=5 and port.to_int()>0 and port.to_int()<=65535
	return false


func _process(_dt: float) -> bool:
	if phase=="done":
		return false
	if Time.get_ticks_msec()>deadline:
		_fail("wall-clock timeout")
		return false
	if not world.is_node_ready():
		return false
	if phase=="boot":
		world.audio.muted = true
		world.room.lost.connect(_lost)
		world.activate("skin%d" % (GUEST_SKIN if guest else HOST_SKIN))
		world.activate("online")
		if guest:
			invite = FileAccess.get_file_as_string(invite_file).strip_edges()
			if invite.length()!=6 or not _digits(invite):
				_fail("missing or malformed shared invite")
				return false
			world.room.effect.connect(_event)
			world.ui.code.text = invite
			phase = "joining"
			world.activate("online_join")
		else:
			phase = "creating"
			world.activate("online_host")
	elif guest:
		_guest_frame()
	else:
		_host_frame()
	return false


func _launch_guest() -> void:
	var file := FileAccess.open(invite_file,FileAccess.WRITE)
	if file==null:
		_fail("could not write temporary invite")
		return
	file.store_string(invite)
	file.close()
	var token := invite_file.get_file().get_basename().trim_prefix("online_scene_")
	var script_path := (get_script() as Script).resource_path
	var args := PackedStringArray(["--headless"])
	# Embedded Windows exports carry the project inside the EXE, without a
	# filesystem res:// directory. Only the editor binary needs --path.
	if OS.has_feature("editor"):
		args.append_array(["--path",ProjectSettings.globalize_path("res://")])
	args.append_array(["--script",SCRIPT if script_path.is_empty() else script_path,
		"--log-file",guest_log,"--","--guest",token])
	if public_test:
		args.append("--public-test")
	phase = "waiting for guest"
	child = OS.create_process(OS.get_executable_path(),args)
	if child<=0:
		_fail("cannot start guest process")


func _host_frame() -> void:
	if phase=="host combat" and _frozen_hit():
		phase = "guest leaving"
	if child>0 and not child_done and not OS.is_process_running(child):
		child_done = true
		var status := OS.get_process_exit_code(child)
		if status!=0 or phase!="guest leaving":
			_fail("guest exited early or failed (%d), see %s" % [status,guest_log])
			return
	match phase:
		"creating":
			if world.page!="lobby" or world.room.connecting:
				return
			invite = world.room.code
			if not world.room.online or world.room.mode!=Room.HOST or invite.length()!=6 or not _digits(invite):
				_fail("host did not receive a six-digit online invite")
				return
			_launch_guest()
		"waiting for guest":
			if world.room.seats.size()!=2:
				return
			var skins: Array = world.room.seats.values()
			if HOST_SKIN not in skins or GUEST_SKIN not in skins or world.page!="lobby":
				_fail("wrong host or guest assignment")
				return
			world.activate("play")
			# Hold the other four bots still and set up a clear lane. Use the
			# normal countdown, R action, host physics and replicated effects.
			for f: Rules.Fighter in world.game.players:
				if f.id==HOST_SKIN or f.id==GUEST_SKIN:
					f.p = Vector3(0,0,-1.5 if f.id==HOST_SKIN else 1.5)
					f.p.y = Rules.level(f.p)
				else:
					f.next_think = 100.
			phase = "host combat"
		"guest leaving":
			if not child_done or world.room.seats.size()!=1:
				return
			if world.game.players[GUEST_SKIN].human or not world.game.players[HOST_SKIN].human:
				_fail("vacated slot was not returned to the computer")
				return
			if not world.room.online or world.room.code!=invite or world.page!="game":
				_fail("guest departure closed the host room")
				return
			_leave()


func _guest_frame() -> void:
	if phase=="joining":
		if world.page!="game" or world.room.connecting or world.room.updates<3 or world.game.countdown>0.:
			return
		if not world.room.online or not world.room.joined or world.room.mode!=Room.GUEST or world.me!=GUEST_SKIN:
			_fail("guest did not enter the match in the requested slot")
			return
		var host: Rules.Fighter = world.game.players[HOST_SKIN]
		var caster: Rules.Fighter = world.game.players[GUEST_SKIN]
		if not host.human or not caster.human or host.hp!=100 or caster.skill_cd>0. or absf(host.p.z+1.5)>.03:
			_fail("invalid initial host snapshot")
			return
		initial_updates = world.room.updates
		phase = "guest combat"
		world.yaw = 0.
		for pressed: bool in [true,false]:
			var key := InputEventKey.new()
			key.physical_keycode = KEY_R
			key.keycode = KEY_R
			key.pressed = pressed
			root.push_input(key,true)
	elif phase=="guest combat" and world.room.updates>initial_updates and _frozen_hit():
		if events==[Rules.WINDUP, Rules.SPECIAL, Rules.SKILL_RESULT]:
			_leave()


func _event(kind: int, _at: Vector3, who: int, value: int, _victim: int) -> void:
	if who!=GUEST_SKIN or kind not in [Rules.WINDUP,Rules.SPECIAL,Rules.SKILL_RESULT]:
		return
	events.append(kind)
	if kind==Rules.SKILL_RESULT and (value!=1 or events!=[Rules.WINDUP,Rules.SPECIAL,Rules.SKILL_RESULT]):
		_fail("expected one ordered ice cast hitting just the host, got %s, hits %d" % [events,value])


func _frozen_hit() -> bool:
	var target: Rules.Fighter = world.game.players[HOST_SKIN]
	var caster: Rules.Fighter = world.game.players[GUEST_SKIN]
	return target.hp==100-HIT_DAMAGE and target.frozen>0. and caster.damage==HIT_DAMAGE and caster.skill_cd>0.


func _lost(reason: String) -> void:
	if phase!="done":
		_fail("unexpected disconnect: "+reason)


func _leave() -> void:
	phase = "done"
	world.activate("home")
	if world.page!="home" or world.room.mode!=Room.SINGLE or world.room.connecting or world.game.active:
		_fail("returning home did not close the room")
		return
	if not guest:
		if FileAccess.file_exists(guest_log):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(guest_log))
		print("Online scene OK: shared invite, two processes, host start, guest R, ordered skill events, freeze and damage on both peers, AI takeover, room close")
	quit(0)


func _fail(reason: String) -> void:
	var details := ""
	if world!=null and world.is_node_ready():
		details = " page=%s status=%s updates=%d events=%s" % [world.page,world.status,world.room.updates,events]
	printerr("Online %s failed during %s: %s%s" % ["guest" if guest else "host",phase,reason,details])
	phase = "done"
	quit(1)


func _finalize() -> void:
	if guest:
		return
	if child>0 and not child_done and OS.is_process_running(child):
		OS.kill(child)
	if not invite_file.is_empty() and FileAccess.file_exists(invite_file):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(invite_file))

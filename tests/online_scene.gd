extends SceneTree
## Start server/authority.gd and set EMOJI_RELAY_URL=ws://127.0.0.1:28428/arena.
## godot --headless --audio-driver Dummy --path EmojiRumble --script res://tests/online_scene.gd
## Only an explicit -- --public-test permits the game's configured public URL.
## This script starts its own second Godot process. Only the six-digit invite
## crosses the filesystem. The two game processes only send inputs to the server.

const Rules = preload("res://match.gd")
const Room = preload("res://room.gd")
const HOST_SKIN := 0
const GUEST_SKIN := 3
const CREATOR := 0
const CASTER := 1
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
	AudioServer.set_bus_mute(0,true)
	var args := OS.get_cmdline_user_args()
	public_test = "--public-test" in args
	guest = "--guest" in args
	if not public_test and not _loopback(OS.get_environment("EMOJI_RELAY_URL")):
		_fail("set EMOJI_RELAY_URL to ws://127.0.0.1:28428/arena before running")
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
	const PREFIX := "ws://127.0.0.1:"
	if not OS.has_feature("editor") or not url.begins_with(PREFIX) or not url.ends_with("/arena"):
		return false
	var port := url.trim_prefix(PREFIX).trim_suffix("/arena")
	return _digits(port) and port.length()<=5 and port.to_int()>0 and port.to_int()<=65535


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
		world.room.effect.connect(_event)
		world.activate("skin%d" % (GUEST_SKIN if guest else HOST_SKIN))
		world.activate("online")
		if guest:
			invite = FileAccess.get_file_as_string(invite_file).strip_edges()
			if invite.length()!=6 or not _digits(invite):
				_fail("missing or malformed shared invite")
				return false
			world.ui.code.text = invite
			phase = "joining"
			world.activate("online_join")
		else:
			phase = "creating"
			world.activate("count:2")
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
	var args := PackedStringArray(["--headless","--audio-driver","Dummy"])
	# Embedded Windows exports carry the project inside the EXE, without a
	# filesystem res:// directory. Only the editor binary needs --path.
	if OS.has_feature("editor"):
		args.append_array(["--path",ProjectSettings.globalize_path("res://")])
	args.append_array(["--script",SCRIPT if script_path.is_empty() else script_path,
		"--log-file",guest_log,"--","--silent-test","--guest",token])
	if public_test:
		args.append("--public-test")
	phase = "waiting for guest"
	child = OS.create_process(OS.get_executable_path(),args)
	if child<=0:
		_fail("cannot start guest process")


func _host_frame() -> void:
	if phase=="host combat" and world.page=="game" and _frozen_hit():
		phase = "guest leaving"
	if child>0 and not child_done and not OS.is_process_running(child):
		child_done = true
		var status := OS.get_process_exit_code(child)
		if status!=0 or phase!="guest leaving":
			_fail("guest exited early or failed (%d), see %s" % [status,guest_log])
			return
	match phase:
		"creating":
			if world.page!="lobby" or world.room.connecting or not world.room.can_start():
				return
			invite = world.room.code
			if not world.room.online or world.room.mode!=Room.GUEST or not world.room.is_owner or world.me!=CREATOR or invite.length()!=6 or not _digits(invite):
				_fail("host did not receive a six-digit online invite")
				return
			_launch_guest()
		"waiting for guest":
			if not world.game.players[CASTER].human:
				return
			if world.room.skins[CREATOR]!=HOST_SKIN or world.room.skins[CASTER]!=GUEST_SKIN or world.page!="lobby" or world.game.player_count!=2:
				_fail("wrong host or guest assignment")
				return
			world.activate("play")
			if world.page!="lobby" or world.game.active:
				_fail("creator started simulating before the server replied")
				return
			phase = "host combat"
		"guest leaving":
			if not child_done or world.game.players[CASTER].human:
				return
			if not world.game.players[CREATOR].human or world.room.mode!=Room.GUEST:
				_fail("creator lost the original seat or became a simulator")
				return
			if not world.room.online or world.room.code!=invite or world.page!="game":
				_fail("guest departure closed the host room")
				return
			_leave()
		"solo":
			if world.page=="game" and world.room.mode==Room.SINGLE and world.game.clock<Rules.DURATION-.05:
				world.activate("home")
				if FileAccess.file_exists(guest_log):
					DirAccess.remove_absolute(ProjectSettings.globalize_path(guest_log))
				print("Online scene OK: two client processes, server start, guest R, ordered skill events, freeze and damage on both peers, AI takeover, home and solo")
				phase = "done"
				quit(0)


func _guest_frame() -> void:
	if phase=="joining":
		if world.page!="game" or world.room.connecting or world.room.updates<3 or world.game.countdown>0.:
			return
		if not world.room.online or not world.room.joined or world.room.mode!=Room.GUEST or world.me!=CASTER or world.room.is_owner:
			_fail("guest did not enter the match in the requested slot")
			return
		var host: Rules.Fighter = world.game.players[CREATOR]
		var caster: Rules.Fighter = world.game.players[CASTER]
		if not host.human or not caster.human or host.hp!=0 or caster.skill_cd>0. or caster.skin!=GUEST_SKIN or world.game.player_count!=2:
			_fail("invalid initial host snapshot")
			return
		initial_updates = world.room.updates
		phase = "guest combat"
		# The two actual spawn points are twelve metres apart on the flat court.
		world._face_closest()
		_skill(true)
	elif phase=="guest combat" and world.room.updates>initial_updates and world.game.players[CASTER].ice_charge>=.6:
		if not world.avatars[CREATOR]._skill_highlight:
			_fail("ice preview did not identify the exposed host")
			return
		_skill(false)
		phase="guest release"
	elif phase=="guest release" and _frozen_hit():
		_leave()

func _skill(pressed:bool) -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_R
	key.keycode = KEY_R
	key.pressed = pressed
	root.push_input(key,true)


func _event(kind: int, _at: Vector3, who: int, value: int, _victim: int) -> void:
	if who!=CASTER or kind not in [Rules.WINDUP,Rules.SPECIAL,Rules.SKILL_RESULT]:
		return
	events.append(kind)
	if kind==Rules.SKILL_RESULT and (value!=1 or events!=[Rules.WINDUP,Rules.SPECIAL,Rules.SKILL_RESULT]):
		_fail("expected one ordered ice cast hitting just the host, got %s, hits %d" % [events,value])


func _frozen_hit() -> bool:
	if events!=[Rules.WINDUP, Rules.SPECIAL, Rules.SKILL_RESULT]:
		return false
	var shot: Rules.Sweep = world.game.sweep
	if shot==null or shot.caster!=CASTER or shot.hits.size()!=1 or shot.hits[0].id!=CREATOR or not shot.hits[0].frozen:
		return false
	var target: Rules.Fighter = world.game.players[CREATOR]
	var caster: Rules.Fighter = world.game.players[CASTER]
	return target.hp==HIT_DAMAGE and target.frozen>0. and caster.damage==HIT_DAMAGE and caster.skill_cd>0.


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
		phase = "solo"
		world.activate("solo")
		world.activate("count:2")
		world.activate("select")
		world.activate("play")
		return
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

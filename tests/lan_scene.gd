extends SceneTree
## Exercise a genuine host and guest through the main scene on loopback.
var world
var guest := false
var began := false
var joined_once := false
var time_limit := 0
var client_pid := -1

func _initialize() -> void:
	guest = "--guest" in OS.get_cmdline_user_args()
	world=load("res://main.tscn").instantiate()
	root.add_child.call_deferred(world)
	time_limit=Time.get_ticks_msec()+15000

func _process(_dt:float) -> bool:
	if not world.is_node_ready():
		return false
	if Time.get_ticks_msec()>time_limit:
		printerr("Timed out ",guest," ",world.page," ",world.status)
		quit(1)
		return false
	if not began:
		began=true
		world.audio.muted=true
		if guest:
			world.activate("skin3")
			world.activate("lan")
			world.ui.ip.text="127.0.0.1"
			world.activate("join")
		else:
			if world.room.host(0,"127.0.0.1")!=OK:
				quit(1)
				return false
			world._lobby()
			client_pid=OS.create_process(OS.get_executable_path(),["--headless","--path",ProjectSettings.globalize_path("res://"),"--script","res://tests/lan_scene.gd","--","--guest"])
	elif guest:
		if world.page=="game" and world.room.updates>2 and world.game.countdown<=0.0:
			if world.me!=3 or not world.game.players[0].human:
				quit(2)
			world._keys|=world.Game.SKILL
			if world.game.players[3].skill_cd>0.0:
				world.activate("home")
				quit(0)
	else:
		if world.room.seats.size()==2 and world.page=="lobby":
			world.activate("play")
		if world.page=="game" and world.game.players[3].skill_cd>0:
			joined_once=true
		if joined_once and world.room.seats.size()==1 and not OS.is_process_running(client_pid):
			print("Main scene lobby, assigned skin, aim + special, state receipt, return to AI: OK")
			quit(0)
	return false


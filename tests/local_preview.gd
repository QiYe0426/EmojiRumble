extends SceneTree
## Exercise the local menu, restricted seats and HUD. Optional PNG directory.
var world
var frame := 0
var output := ""
var faults := 0

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" and not OS.get_cmdline_user_args().is_empty():
		output = OS.get_cmdline_user_args()[0].trim_suffix("/")+"/"
		DirAccess.make_dir_recursive_absolute(output)
	world = load("res://main.tscn").instantiate()
	root.add_child.call_deferred(world)

func check(value: bool, msg: String) -> void:
	if not value:
		faults += 1
		printerr("FAIL ",frame,": ",msg)

func capture(label: String) -> void:
	if output.is_empty():
		return
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output+label+".png")==OK,label)

func _process(_dt: float) -> bool:
	if not world.is_node_ready():
		return false
	frame += 1
	match frame:
		2:
			world.audio.muted = true
			check(world.popup=="nickname" and world.ui.nickname.visible,"initial name prompt")
		5:
			capture("nickname")
		7:
			world.ui.nickname.text="  "
			world.activate("save_nickname")
			check(world.popup=="nickname","empty names stay in prompt")
			world.ui.nickname.text="海岛高手"
			world.activate("save_nickname")
		12:
			check(world.nickname=="海岛高手" and world.popup=="","saved name")
			capture("home")
		13:
			world.activate("solo")
			world.activate("count:4")
			check(world.player_count==4,"count after mode")
			capture("solo_count")
		14:
			world.activate("select")
			world.activate("skin3")
		18:
			check(world.page=="select" and world.game.players[0].skin==3,"selection")
			for f in world.game.players:
				check(f.active==(f.id<4),"select seat count")
			capture("selection")
		21:
			world.activate("start")
			world.game.countdown=0
			world.game.clock=92.
			for f in world.game.players:
				f.hp=[65,116,32,0,0,0][f.id]
				f.next_think=9
				if f.active:
					f.p=Vector3([0.,-3.,1.,3.][f.id],0,[4.,-1.,-3.,1.][f.id])
					f.p.y=world.Game.level(f.p)
			world._reset_orbit=true
		24:
			world._keys=world.Game.SKILL
		38:
			check(world.game.players[0].cast_pending,"ice anticipation")
			capture("ice")
		56:
			check(world.game.players[0].skin==3 and world.game.players[0].human,"chosen hero")
			for i in 6:
				check(world.avatars[i].visible==(i<4),"inactive actors invisible")
			capture("combat")
		60:
			world.activate("home")
			world.activate("solo")
			world.activate("count:2")
			world.activate("select")
			world.activate("skin5")
		63:
			capture("duel")
		64:
			world.activate("start")
			check(world.game.players[0].skin==5 and world.game.players[1].active and not world.game.players[2].active,"duel with sixth hero")
		66:
			world.activate("home")
			world.activate("online")
			world.activate("count:5")
			capture("friend_count")
		68:
			world.activate("settings")
			capture("options")
		70:
			world.activate("bindings")
			capture("bindings")
		72:
			world.activate("bind:skill:0")
			capture("capture")
		74:
			world._propose_binding(KEY_F)
			capture("swap")
		76:
			world.activate("home")
			world.nickname=""
			world.load_sensitivity()
			check(world.nickname=="海岛高手" and world.me==5,"nickname saved and hero remembered")
			DirAccess.remove_absolute(ProjectSettings.globalize_path(world.settings_path))
			print("Local selection and HUD: ",faults," failures")
			quit(1 if faults else 0)
	return false

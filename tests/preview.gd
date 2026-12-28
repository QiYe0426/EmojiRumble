extends SceneTree
## Render actual frames through the normal scene, never a desktop capture.
var world
var step := 0
var busy := false
var output := "user://"
var num := 0
var start := 0
var peak := 0
var total := 0
var faults := 0

func _initialize() -> void:
	if OS.get_cmdline_user_args().size() > 0:
		output = OS.get_cmdline_user_args()[0].trim_suffix("/")+"/"
	DirAccess.make_dir_recursive_absolute(output)
	world = load("res://main.tscn").instantiate()
	root.add_child.call_deferred(world)

func save(label: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var result := image.save_png(output + label + ".png")
	if result != OK:
		faults += 1
	print("CAPTURE ",label," w=",image.get_width()," status=",result," draws=",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))

func _process(_dt: float) -> bool:
	if not world.is_node_ready():
		return false
	step += 1
	match step:
		2:
			world.audio.muted = true
		18:
			save("home")
		20:
			world.activate("help")
		23:
			save("help")
		24:
			world.activate("back")
			world.activate("lan")
		27:
			save("lan")
		28:
			world.activate("back")
			world.activate("skin1")
		46:
			save("devil")
		48:
			world.activate("play")
		69:
			save("ready")
		70:
			world.game.countdown = 0.0
			world._count = 0
			world.game.players[world.me].p = Vector3(0, 0, 2.8)
		100:
			world._keys = 4
		127:
			save("battle")
		131:
			world._keys = 8
		145:
			save("action")
		185:
			save("game")
			start = Time.get_ticks_usec()
		305:
			var elapsed := Time.get_ticks_usec()-start
			print("120 rendered frames: ", snappedf(120000000.0/elapsed,0.1)," fps (includes VSync + limit) / device: ", RenderingServer.get_video_adapter_name())
			world.activate("pause")
		310:
			save("pause")
		312:
			world.activate("back")
			world.game.winner = world.game.leader()
		318:
			save("over")
		321:
			world.activate("play")
		337:
			world.activate("home")
		346:
			print("FINISH ",faults)
			quit(faults)
	return false


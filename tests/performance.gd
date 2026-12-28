extends SceneTree
## Measure the live rendering path after shader compilation and startup.
var scene
var last := 0
var start := 0
var times := PackedInt32Array()
var warmup := 100

func _initialize() -> void:
	scene = load("res://main.tscn").instantiate()
	root.add_child.call_deferred(scene)

func _process(_dt: float) -> bool:
	if not scene.is_node_ready():
		return false
	if warmup > 0:
		if warmup == 100:
			scene.audio.muted = true
			scene.activate("play")
			scene.game.countdown = 0.0
		warmup -= 1
		start = Time.get_ticks_usec()
		last = start
		return false
	var now := Time.get_ticks_usec()
	times.append(now-last)
	last = now
	if now-start >= 6000000:
		times.sort()
		var n := times.size()
		print("Live 6-player test | ", RenderingServer.get_video_adapter_name(), " | ",root.size,
			" | ", n, " frames, ", snappedf(1000000.0*n/(now-start),0.1), " FPS | p95 ",
			times[floori(n*0.95)] / 1000.0," ms, p99 ",times[floori(n*0.99)]/1000.0," ms")
		if scene.game.clock > 115 or scene.page != "game":
			printerr("Match not running")
			quit(1)
		else:
			quit(0)
	return false


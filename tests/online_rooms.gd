extends SceneTree
## Real WebSocket room lifecycle. Each connection has an independent Godot API.
const Room = preload("res://room.gd")
const Game = preload("res://match.gd")
var peers: Array[Room] = []
var errors := {}
var skins := {}
var stage := ""
var deadline := 0

func _initialize() -> void:
	Engine.max_fps = 90
	if not "--public-test" in OS.get_cmdline_user_args() and OS.get_environment("EMOJI_RELAY_URL") != "ws://127.0.0.1:28427/room":
		printerr("Use the local relay or opt in with -- --public-test.")
		quit(1)
		return
	_run.call_deferred()

func _run() -> void:
	for i in 7:
		var r := Room.new()
		r.name = "Peer%d" % i
		r.game = Game.new()
		r.game.reset(0)
		r.game.active = false
		set_multiplayer(SceneMultiplayer.new(), NodePath("/root/"+r.name))
		root.add_child(r)
		r.assigned.connect(func(skin: int):
			skins[i] = skin
			r.game.reset(skin)
			r.game.active = false)
		r.started.connect(func(): r.game.reset(skins[i]))
		r.lost.connect(func(reason: String): errors[i] = reason)
		peers.append(r)
	var host := peers[0]
	peers[6].host_online(0)
	peers[6].close()
	host.host_online(0)
	if not await _until("host opens", func(): return skins.has(0)): return
	var invite := host.code
	for i in range(1,6):
		peers[i].join_online(invite,0)
	if not await _until("five guests, unique seats", func():
		return host.seats.size()==6 and skins.size()==6 and _unique()): return
	for i in 6:
		peers[i].select_fighter(4, "雪狼阿澈")
	if not await _until("six identical nicknames and fighters", func():
		for i in 6:
			for slot in 6:
				if peers[i].skins[slot] != 4 or peers[i].names[slot] != "雪狼阿澈":
					return false
		return true): return
	peers[6].join_online(invite,0)
	if not await _until("room full", func(): return "已满" in errors.get(6,"")): return
	host.game.reset(0)
	host.begin()
	host.broadcast()
	if not await _until("six players in round one", func():
		for i in range(1,6):
			if peers[i].round_id!=1 or peers[i].updates==0: return false
			for f in peers[i].game.players:
				if not f.human or f.skin != 4: return false
		return true): return
	var data := host.pack()
	var old := peers[1].updates
	data[8] = 255
	peers[1]._state(1,data)
	data[8] = 0
	data.encode_float(Room.HEADER_BYTES, NAN)
	peers[1]._state(1,data)
	if peers[1].updates!=old:
		_fail("malformed state accepted")
		return
	var free_skin: int = skins[4]
	peers[4].close()
	if not await _until("AI takeover", func(): return not host.game.players[free_skin].human): return
	errors.erase(6)
	peers[6].join_online(invite,0)
	if not await _until("late join", func():
		return peers[6].updates>0 and peers[6].round_id==1 and skins[6]==free_skin): return
	host.game.reset(0)
	host.begin()
	host.broadcast()
	if not await _until("rematch", func(): return peers[6].round_id==2 and peers[6].updates>=2): return
	host.close()
	if not await _until("host quit", func():
		for i in [1,2,3,5,6]:
			if "房主" not in errors.get(i,""): return false
		return true): return
	peers[4].join_online(invite,0)
	if not await _until("expired invitation", func(): return "不存在" in errors.get(4,"")): return
	print("Online rooms OK: cancel, six unique seats with identical names and fighters, full, invalid snapshots, disconnect, mid-match join, rematch, host quit, code expiry")
	quit()

func _unique() -> bool:
	for i in 6:
		if i not in skins.values(): return false
	return true

func _until(label: String, condition: Callable) -> bool:
	stage = label
	deadline = Time.get_ticks_msec()+12000
	while not condition.call():
		if Time.get_ticks_msec() > deadline:
			_fail("timeout")
			return false
		await process_frame
	return true

func _fail(reason: String) -> void:
	printerr("Online rooms ",stage," failed: ",reason," ",errors," ",skins)
	for peer in peers: peer.close()
	quit(1)

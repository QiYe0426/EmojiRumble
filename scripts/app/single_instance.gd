extends Node
## Windows releases this loopback binding when the process ends, even on
## a crash. No PID file, player identity or network adapter is needed.
const LOCAL := "127.0.0.1"
const PORT := 28425
const RAISE := "EmojiRumble:show"
const ACK := "EmojiRumble:ok"
var _socket := PacketPeerUDP.new()
var _game
var _deadline:=0

func _ready() -> void:
	set_process(false)
	if DisplayServer.get_name()=="headless":
		get_tree().change_scene_to_file.call_deferred("res://scenes/main.tscn")
		return
	if _socket.bind(PORT,LOCAL)==OK:
		_launch.call_deferred()
		return
	# Reuse the first window. Confirm the reply before silently exiting,
	# since an unrelated program could already own this port.
	_socket=PacketPeerUDP.new()
	if _socket.connect_to_host(LOCAL,PORT)==OK:
		_socket.put_packet(RAISE.to_ascii_buffer())
	_deadline=Time.get_ticks_msec()+1800
	set_process(true)

func _launch() -> void:
	# Defer construction of the world and its graphics until after the
	# claim. Preserve the /root/Rumble path used by LAN peers.
	var tree:=get_tree()
	_game=load("res://scenes/main.tscn").instantiate()
	tree.root.add_child(_game)
	tree.current_scene=_game
	set_process(true)

func _process(_dt:float) -> void:
	if _deadline>0:
		if _socket.get_available_packet_count()>0 and _socket.get_packet()==ACK.to_ascii_buffer():
			print("EmojiRumble | already running, requested original window")
			get_tree().quit()
		elif Time.get_ticks_msec()>_deadline:
			OS.alert("请检查游戏是否已打开，或本机 UDP 端口 28425 是否被其他程序占用。","无法启动疯狂 emoji 乱斗")
			get_tree().quit()
		return
	var show:=false
	for i in mini(8,_socket.get_available_packet_count()):
		var data:=_socket.get_packet()
		if data==RAISE.to_ascii_buffer() and _socket.get_packet_ip()==LOCAL:
			_socket.set_dest_address(LOCAL,_socket.get_packet_port())
			_socket.put_packet(ACK.to_ascii_buffer())
			show=true
	if show:
		if DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_MINIMIZED:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_move_to_foreground()
		DisplayServer.window_request_attention()
		_game.launch_notice_until=Time.get_ticks_msec()+2000
		print("EmojiRumble | original window requested")

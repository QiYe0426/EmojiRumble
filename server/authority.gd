extends SceneTree
## One loopback listener runs all rooms. TLS and public limits belong to nginx.
## godot --headless --audio-driver Dummy --path . --script res://server/authority.gd
const Room = preload("res://scripts/net/room.gd")
const Online = preload("res://scripts/net/online.gd")
const Protocol = preload("res://scripts/net/protocol.gd")
const Game = preload("res://scripts/sim/match.gd")
const HexTournament = preload("res://scripts/sim/hex_tournament.gd")
const HeroRegistry = preload("res://scripts/sim/heroes/hero_registry.gd")
const HELLO_MS := 5000
const IDLE_MS := 600000
const PLAY_IDLE_MS := 30000
const MAX_PENDING := 8
const TICKS := 60

class Client:
	var ws := WebSocketPeer.new()
	var number := ""
	var id := 0
	var joined := false
	var closing := false
	var close_reason := ""
	var since := Time.get_ticks_msec()
	var activity := since
	var window := since
	var packets := 0
	var changes := 0
	var skipped := 0

	func reject(reason: String) -> void:
		if closing:
			return
		closing = true
		close_reason = reason
		if ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			ws.send_text(JSON.stringify({"op":"error", "reason":reason}))

	func deliver(data: PackedByteArray) -> void:
		if not joined or closing or ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
			return
		var queued := ws.get_current_outbound_buffered_amount()
		if queued > 49152:
			reject("busy")
			return
		# Keep cues, round boundaries, sweep, draft, and victory frames reliable.
		if queued > 8192 and Protocol.is_droppable_state(data):
			skipped += 1
			return
		if ws.send(data) != OK:
			reject("busy")

class Transport extends Online:
	var clients := {}

	func poll() -> void:
		# The server polls sockets before advancing any game.
		pass

	func send(data: PackedByteArray) -> void:
		var target := data[0]
		data[0] = 1
		for id in clients:
			if target == 0 or id == target:
				clients[id].deliver(data)

class Arena:
	var room := Room.new()
	var relay := Transport.new()
	var frame := 0

	func _init(capacity: int, game_mode: int = Game.Mode.CLASSIC) -> void:
		room.mode = Room.HOST
		room.online = true
		room.game_mode = game_mode
		room.attach_relay(relay)
		room.game = Game.new()
		room.game.player_count = capacity
		room.game.reset(0)
		room.game.active = false
		room.game.effect.connect(room.send_effect)
		room.rematch.connect(_launch)

	func permissions(client: Client) -> void:
		client.deliver(PackedByteArray([1, Online.OWNER, int(room.owner_peer == client.id)]))

	func leave(id: int) -> void:
		relay.clients.erase(id)
		if id == room.owner_peer and not relay.clients.is_empty():
			room.owner_peer = relay.clients.keys()[0]
			permissions(relay.clients[room.owner_peer])
			if not room.seats.has(id):
				room.send_roster()
		room.peer_left(id)

	func start(id: int, number: int) -> void:
		if id!=room.owner_peer or room.round_id!=number or not room.all_ready():
			# A player may have joined or un-readied while BEGIN was in flight.
			relay.send(Online.frame(id,Online.START_DENIED,number,6))
			return
		_launch()

	func _launch() -> void:
		# Lobby and result screens do not send the in-game input heartbeat.
		for client: Client in relay.clients.values():
			client.activity = Time.get_ticks_msec()
		if room.is_hextech():
			room.begin()
		else:
			room.game.reset(room.seats.get(room.owner_peer,0))
			room.begin()
			room.broadcast()
		frame = 0

	func step(dt: float) -> void:
		var game := room.game
		if not game.active:
			return
		if room.is_hextech():
			room.step_hextech(dt, true)
			return
		if game.winner>=0 and game.sweep_left<=0.:
			room.advance_vote(dt)
			if not game.active or game.winner<0:
				return
		frame += 1
		var finished := game.winner >= 0
		# Reuse the normal 500 ms stuck-input release and its sweep exception.
		if not finished:
			room.step_host_timeouts(dt)
		if game.sweep_left > Game.SWEEP_BANNER or finished:
			game.sweep_left = Game.advance_sweep(game.sweep_left, dt, game.player_count - 1)
		else:
			game.tick(dt)
		if finished and game.sweep_left <= 0.0:
			if frame % 12 == 0:
				room.broadcast()
		elif frame % 2 == 0 or (not finished and game.winner >= 0):
			room.broadcast()

var _listener := TCPServer.new()
var _metrics := TCPServer.new()
var _probes := {}
var _draining := {}
var _clients: Array[Client] = []
var _rooms := {}
var _crypto := Crypto.new()
var _max_rooms := 4
var _ticks := 0
var _peak_usec := 0
var _over_budget := 0
var _skipped := 0

func _initialize() -> void:
	Engine.physics_ticks_per_second = TICKS
	Engine.max_fps = TICKS
	AudioServer.set_bus_mute(0, true)
	var port := 28428
	if OS.has_environment("EMOJI_PORT"):
		port = OS.get_environment("EMOJI_PORT").to_int()
	if OS.has_environment("EMOJI_MAX_ROOMS"):
		_max_rooms = OS.get_environment("EMOJI_MAX_ROOMS").to_int()
	if port < 1 or port > 65534 or _max_rooms < 1 or _max_rooms > 128:
		printerr("Invalid EMOJI_PORT or EMOJI_MAX_ROOMS")
		quit(1)
		return
	if _listener.listen(port, "127.0.0.1") != OK or _metrics.listen(port + 1, "127.0.0.1") != OK:
		printerr("Cannot bind authority or health port")
		quit(1)
		return
	print("Arena v%d listening on 127.0.0.1:%d, max rooms %d" % [Room.STATE_VERSION, port, _max_rooms])

func _accept() -> void:
	for i in MAX_PENDING:
		if not _listener.is_connection_available():
			break
		var stream := _listener.take_connection()
		if _clients.size() >= _max_rooms * Game.COUNT + MAX_PENDING:
			stream.disconnect_from_host()
			continue
		stream.set_no_delay(true)
		var client := Client.new()
		client.ws.inbound_buffer_size = 8192
		client.ws.outbound_buffer_size = 65536
		client.ws.max_queued_packets = 128
		client.ws.heartbeat_interval = 10.0
		if client.ws.accept_stream(stream) == OK:
			_clients.append(client)

func _register(client: Client, data: PackedByteArray) -> void:
	client.ws.set_no_delay(true)
	if data.size() > 256 or not client.ws.get_requested_url().ends_with("/arena"):
		client.reject("invalid")
		return
	var json := JSON.new()
	if json.parse(data.get_string_from_utf8()) != OK or not json.data is Dictionary:
		client.reject("invalid")
		return
	var msg: Dictionary = json.data
	if not msg.get("v") is float or msg.v != Room.STATE_VERSION:
		client.reject("version")
		return
	var capacity = msg.get("capacity")
	if (not msg.get("code") is String or not msg.get("op") is String or not capacity is float
			or capacity < 2 or capacity > Game.COUNT or capacity != floorf(capacity)):
		client.reject("invalid")
		return
	var req_mode := Game.Mode.CLASSIC
	if msg.has("mode"):
		var raw_mode = msg.get("mode")
		if not raw_mode is float or raw_mode != floorf(raw_mode) or raw_mode < 0 or raw_mode > Game.Mode.HEXTECH:
			client.reject("invalid")
			return
		req_mode = int(raw_mode)
	var number: String = msg.code
	if msg.get("op") == "create" and number.is_empty():
		if req_mode == Game.Mode.HEXTECH and not (int(capacity) in [4, 6]):
			client.reject("invalid")
			return
		if _rooms.size() >= _max_rooms:
			client.reject("busy")
			return
		while number.is_empty() or _rooms.has(number):
			number = str(100000 + _crypto.generate_random_bytes(4).decode_u32(0) % 900000)
		_rooms[number] = Arena.new(int(capacity), req_mode)
	elif msg.get("op") == "join" and Online.valid_code(number):
		if not _rooms.has(number):
			client.reject("missing")
			return
	else:
		client.reject("invalid")
		return
	var arena: Arena = _rooms[number]
	if arena.relay.clients.size() >= arena.room.game.player_count:
		client.reject("full")
		return
	client.id = 1
	while arena.relay.clients.has(client.id):
		client.id += 1
	client.number = number
	arena.relay.clients[client.id] = client
	var ready := JSON.stringify({"op":"ready", "code":number, "id":client.id})
	if client.ws.send_text(ready) != OK:
		client.reject("busy")

func _receive(client: Client, data: PackedByteArray) -> void:
	if client.number.is_empty() or client.ws.was_string_packet():
		if client.number.is_empty() and client.ws.was_string_packet():
			_register(client, data)
		else:
			client.reject("invalid")
		return
	if data.size() < 2 or data[0] != 1:
		client.reject("invalid")
		return
	var arena: Arena = _rooms[client.number]
	# Incoming byte zero is a destination. Room receives only the identity
	# assigned by this server to this socket.
	data[0] = client.id
	var op := data[1]
	if op == Online.HELLO and data.size() >= 3 and data.size() <= 27 and HeroRegistry.valid_id(data[2]):
		client.changes += 1
		if client.changes > 24:
			client.reject("rate")
			return
		var first := not client.joined
		client.joined = true
		arena.room.receive_frame(data)
		if first:
			arena.permissions(client)
	elif client.joined and op == Online.CHOICE and data.size()==8:
		client.changes+=1
		if client.changes>24:
			client.reject("rate")
			return
		arena.room.receive_frame(data)
	elif client.joined and op == Online.DRAFT_PICK and data.size() == Online.DRAFT_PICK_BYTES:
		client.changes += 1
		if client.changes > 24:
			client.reject("rate")
			return
		arena.room.receive_frame(data)
	elif client.joined and op == Online.INPUT and data.size() == Protocol.INPUT_BYTES:
		# v18 keeps held grab intent out of the action/ice tag word.
		if data[Protocol.INPUT_GRAB_OFFSET] > 2:
			client.reject("invalid")
			return
		arena.room.receive_frame(data)
	elif client.joined and op == Online.BEGIN and data.size() == 6:
		arena.start(client.id, data.decode_u32(2))
	elif client.joined and op == Online.KICK and data.size()==Online.KICK_BYTES:
		var target:=arena.room.kick_target(client.id,data.decode_u32(2),data[6],data.decode_u32(7))
		if target!=0:
			# Free the seat now. Let _remove drain the reason without
			# touching a new connection that reuses this transport ID.
			var guest:Client=arena.relay.clients[target]
			guest.reject("kicked")
			guest.number=""
			arena.leave(target)
	else:
		client.reject("invalid")

func _poll(client: Client, now: int) -> bool:
	var ws := client.ws
	ws.poll()
	var state := ws.get_ready_state()
	if client.closing or state == WebSocketPeer.STATE_CLOSED or state == WebSocketPeer.STATE_CLOSING:
		return false
	if not client.joined and now - client.since > HELLO_MS:
		client.reject("closed")
		return false
	if state != WebSocketPeer.STATE_OPEN:
		return true
	if now - client.window >= 1000:
		client.window = now
		client.packets = 0
		client.changes = 0
	while ws.get_available_packet_count() > 0:
		client.packets += 1
		if client.packets > 120:
			client.reject("rate")
			return false
		client.activity = now
		_receive(client, ws.get_packet())
		if client.closing:
			return false
	if client.joined:
		var arena: Arena = _rooms[client.number]
		var game: Game = arena.room.game
		var in_combat := game.active and game.winner < 0
		if arena.room.is_hextech():
			in_combat = arena.room.tournament.stage == HexTournament.Stage.FIGHT and not arena.room.tournament.is_spectating(int(arena.room.seats.get(client.id, 0)))
		var limit := PLAY_IDLE_MS if in_combat else IDLE_MS
		if now - client.activity > limit:
			client.reject("closed")
			return false
	return true

func _remove(client: Client) -> void:
	_skipped += client.skipped
	if not client.number.is_empty():
		var arena: Arena = _rooms[client.number]
		arena.leave(client.id)
		if arena.relay.clients.is_empty():
			_rooms.erase(client.number)
			arena.room.free()
	# Give TLS proxies and remote clients time to read the rejection.
	# Discarding the peer immediately can lose the final text frame.
	if client.closing and client.ws.get_ready_state()==WebSocketPeer.STATE_OPEN and _draining.size()<32:
		_draining[client] = Time.get_ticks_msec()
	elif client.ws.get_ready_state() == WebSocketPeer.STATE_CLOSING:
		client.ws.poll()

func _finish_rejections(now: int) -> void:
	for client: Client in _draining.keys():
		var elapsed: int = now - _draining[client]
		client.ws.poll()
		var state := client.ws.get_ready_state()
		if state == WebSocketPeer.STATE_CLOSED or elapsed > 1200:
			_draining.erase(client)
		elif state == WebSocketPeer.STATE_OPEN and elapsed >= 300:
			client.ws.close(1008,client.close_reason)

func _health(now: int) -> void:
	if _metrics.is_connection_available():
		var probe := _metrics.take_connection()
		if _probes.size() < 4:
			_probes[probe] = now
		else:
			probe.disconnect_from_host()
	for stream: StreamPeerTCP in _probes.keys():
		stream.poll()
		if stream.get_status() != StreamPeerTCP.STATUS_CONNECTED or now - _probes[stream] >= 1000:
			_probes.erase(stream)
			continue
		if stream.get_available_bytes() < 16:
			continue
		var request := stream.get_string(mini(1024, stream.get_available_bytes()))
		var status := "404 Not Found"
		var body := "{}"
		if request.begins_with("GET /health HTTP/1."):
			status = "200 OK"
			var players := 0
			var skipped := _skipped
			for client in _clients:
				players += int(client.joined)
				skipped += client.skipped
			body = JSON.stringify({"ok":true, "version":Room.STATE_VERSION, "rooms":_rooms.size(),
				"max_rooms":_max_rooms, "players":players, "connections":_clients.size(),
				"ticks":_ticks, "peak_tick_us":_peak_usec, "over_budget":_over_budget, "skipped_states":skipped})
		var response := "HTTP/1.1 %s\r\nConnection: close\r\nContent-Type: application/json\r\nContent-Length: %d\r\n\r\n%s"
		stream.put_partial_data((response % [status, body.length(), body]).to_utf8_buffer())
		_probes.erase(stream)

func _physics_process(dt: float) -> bool:
	var started := Time.get_ticks_usec()
	var now := Time.get_ticks_msec()
	_finish_rejections(now)
	_accept()
	for i in range(_clients.size() - 1, -1, -1):
		var client := _clients[i]
		if not _poll(client, now):
			_clients.remove_at(i)
			_remove(client)
	for arena: Arena in _rooms.values():
		arena.step(dt)
	_health(now)
	_ticks += 1
	var cost := Time.get_ticks_usec() - started
	_peak_usec = maxi(_peak_usec, cost)
	if cost > 16667:
		_over_budget += 1
	return false

func _finalize() -> void:
	_listener.stop()
	_metrics.stop()
	for client in _clients:
		client.ws.close(1001)
	for arena: Arena in _rooms.values():
		arena.room.free()

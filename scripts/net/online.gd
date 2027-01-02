extends RefCounted
## Each client connects directly to the authoritative game server.
## Only registration and errors use JSON. No remote Variant decoding.
const Protocol = preload("res://scripts/net/protocol.gd")
const ENDPOINT := "wss://62.234.188.16/emoji-rumble/arena"
const HELLO := Protocol.HELLO
const WELCOME := Protocol.WELCOME
const ROSTER := Protocol.ROSTER
const BEGIN := Protocol.BEGIN
const STATE := Protocol.STATE
const INPUT := Protocol.INPUT
const CUE := Protocol.CUE
const OWNER := Protocol.OWNER
const CHOICE := Protocol.CHOICE
const POLL := Protocol.POLL
const START_DENIED := Protocol.START_DENIED
const KICK := Protocol.KICK
const DRAFT_OFFER := Protocol.DRAFT_OFFER
const DRAFT_PICK := Protocol.DRAFT_PICK
const LOADOUT_SYNC := Protocol.LOADOUT_SYNC
const KICK_BYTES := Protocol.KICK_BYTES
const INPUT_BYTES := Protocol.INPUT_BYTES
const CUE_BYTES := Protocol.CUE_BYTES
const DRAFT_PICK_BYTES := Protocol.DRAFT_PICK_BYTES
const ERRORS := {
	"kicked": "你已被房主移出房间",
	"missing": "房间不存在或已关闭，请核对房间号",
	"full": "房间已满，请换一个房间",
	"version": "客户端与房间服务器版本不同，请使用配套版本",
	"closed": "房间已关闭，请重新联机",
	"busy": "房间服务繁忙，请稍后再试",
	"invalid": "联机数据异常，请重新加入",
	"rate": "操作太频繁，请稍后再试",
}

signal registered(code: String)
signal received(data: PackedByteArray)
signal failed(reason: String)

var _socket := WebSocketPeer.new()
var _request: Dictionary
var _sent := false
var _active := true
var _ready := false
var _write_error := false

static func valid_code(text: String) -> bool:
	if text.length() != 6:
		return false
	for i in 6:
		if text.unicode_at(i) < 48 or text.unicode_at(i) > 57:
			return false
	return true

func open(code: String, version: int, capacity: int, game_mode: int = 0) -> Error:
	_request = {"op": "create" if code.is_empty() else "join", "v": version,
		"code": code, "capacity": capacity, "mode": game_mode}
	var url := ENDPOINT
	if OS.has_feature("editor"):
		var test_url := OS.get_environment("EMOJI_RELAY_URL")
		if test_url.begins_with("ws://127.0.0.1:") and test_url.ends_with("/arena"):
			var port := test_url.trim_prefix("ws://127.0.0.1:").trim_suffix("/arena")
			if port.is_valid_int() and port.to_int() > 0 and port.to_int() <= 65535:
				url = test_url
	_socket.inbound_buffer_size = 256 * 1024
	_socket.outbound_buffer_size = 128 * 1024
	_socket.max_queued_packets = 512
	# Browsers manage WebSocket ping/pong and TCP settings themselves.
	if not OS.has_feature("web"):
		_socket.heartbeat_interval = 5.0
	return _socket.connect_to_url(url)

func close() -> void:
	_active = false
	if _socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_socket.close(1000)
		_socket.poll()

func send(data: PackedByteArray) -> void:
	if not _ready or not _active:
		return
	if _socket.send(data) != OK:
		_write_error = true

func poll() -> void:
	if not _active:
		return
	_socket.poll()
	var state := _socket.get_ready_state()
	if state == WebSocketPeer.STATE_OPEN and not _sent:
		if not OS.has_feature("web"):
			_socket.set_no_delay(true)
		_sent = true
		_write_error = _socket.send_text(JSON.stringify(_request)) != OK
	while _active and _socket.get_available_packet_count() > 0:
		var data := _socket.get_packet()
		if _socket.was_string_packet():
			_control(data)
		elif _ready and data.size() >= 2 and data.size() <= Protocol.MAX_PACKET_BYTES:
			received.emit(data)
	if _active and (_write_error or state == WebSocketPeer.STATE_CLOSED):
		var fallback := "网络连接已断开，请重新联机" if _ready else "连接房间服务失败，请检查网络"
		var reason := _socket.get_close_reason() if state == WebSocketPeer.STATE_CLOSED else ""
		failed.emit(ERRORS.get(reason, fallback))

func _control(data: PackedByteArray) -> void:
	if data.size() > 256:
		return
	var msg = JSON.parse_string(data.get_string_from_utf8())
	if not msg is Dictionary:
		return
	match msg.get("op"):
		"ready":
			var number := str(msg.get("code", ""))
			var id := int(msg.get("id", 0))
			# Transport IDs may be reused. Only OWNER grants start permission.
			if _ready or not valid_code(number) or id < 1 or id > 6:
				return
			if _request.op == "join" and number != _request.code:
				return
			_ready = true
			registered.emit(number)
		"error":
			failed.emit(ERRORS.get(msg.get("reason", ""), "联机失败，请重试"))

static func frame(to: int, kind: int, number: int, size: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(size)
	data[0] = to
	data[1] = kind
	data.encode_u32(2, number)
	return data

static func kick(number:int, slot:int, token:int) -> PackedByteArray:
	var data:=frame(1,KICK,number,KICK_BYTES)
	data[6]=slot
	data.encode_u32(7,token)
	return data

static func draft_pick(number: int, hex_round: int, aug_id: int) -> PackedByteArray:
	var data := frame(1, DRAFT_PICK, number, DRAFT_PICK_BYTES)
	data[6] = hex_round
	data.encode_u16(7, aug_id)
	return data

static func input(number: int, sequence: int, dir: Vector2, buttons: int, look: Vector2, distance: float, pitch:=0.) -> PackedByteArray:
	var data := frame(1, INPUT, number, INPUT_BYTES)
	data.encode_u32(6, sequence)
	data.encode_u16(10, buttons & 0xffff)
	data.encode_float(12, dir.x)
	data.encode_float(16, dir.y)
	data.encode_float(20, look.x)
	data.encode_float(24, look.y)
	data.encode_float(28, distance)
	data.encode_float(32, pitch)
	data[Protocol.INPUT_GRAB_OFFSET] = buttons >> 16
	return data

static func event(number: int, cue: int, at: Vector3, who: int, value: int, heading: Vector2, victim: int, pitch:=0., to: int = 0) -> PackedByteArray:
	var data := frame(to, CUE, number, CUE_BYTES)
	data[6] = cue
	data[7] = who
	data[8] = victim + 1
	data.encode_s16(9, value)
	data.encode_float(11, at.x)
	data.encode_float(15, at.y)
	data.encode_float(19, at.z)
	data.encode_float(23, heading.x)
	data.encode_float(27, heading.y)
	data.encode_float(31, pitch)
	return data

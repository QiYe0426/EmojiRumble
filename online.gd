extends RefCounted
## One TLS WebSocket per player. The server owns room codes and the sender byte.
## Only the short registration/leave messages are text. No remote Variant decoding.
const ENDPOINT := "wss://62.234.188.16/emoji-rumble/room"
const HELLO := 1
const WELCOME := 2
const ROSTER := 3
const BEGIN := 4
const STATE := 5
const INPUT := 6
const CUE := 7
const ERRORS := {
	"missing": "房间不存在或已关闭，请核对房间号",
	"full": "房间已满，最多 6 人",
	"version": "版本不同，请和房主使用同一版游戏",
	"closed": "房主已离开，房间已关闭",
	"busy": "房间服务繁忙，请稍后再试",
	"invalid": "联机数据异常，请重新加入",
	"rate": "操作太频繁，请稍后再试",
}

signal registered(code: String)
signal departed(id: int)
signal received(data: PackedByteArray)
signal failed(reason: String)

var _socket := WebSocketPeer.new()
var _request: Dictionary
var _sent := false
var _active := true
var _host := false
var _ready := false
var _write_error := false

static func valid_code(text: String) -> bool:
	if text.length() != 6:
		return false
	for i in 6:
		if text.unicode_at(i) < 48 or text.unicode_at(i) > 57:
			return false
	return true

func open(code: String, version: int) -> Error:
	_host = code.is_empty()
	_request = {"op": "create" if _host else "join", "v": version}
	if not _host:
		_request["code"] = code
	var url := ENDPOINT
	if OS.has_feature("editor"):
		var test_url := OS.get_environment("EMOJI_RELAY_URL")
		if test_url.begins_with("ws://127.0.0.1:") and test_url.ends_with("/room"):
			var port := test_url.trim_prefix("ws://127.0.0.1:").trim_suffix("/room")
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
	# Drop obsolete snapshots when the local send queue backs up. Keep actions.
	if data[1] == STATE and _socket.get_current_outbound_buffered_amount() > 8192:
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
		elif _ready and data.size() >= 2 and data.size() <= 1200:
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
			if _ready or not valid_code(number) or id < 1 or id > 6 or (id == 1) != _host:
				return
			if not _host and number != _request.code:
				return
			_ready = true
			registered.emit(number)
		"left":
			if _host and _ready:
				departed.emit(int(msg.get("id", 0)))
		"error":
			failed.emit(ERRORS.get(msg.get("reason", ""), "联机失败，请重试"))

static func frame(to: int, kind: int, number: int, size: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(size)
	data[0] = to
	data[1] = kind
	data.encode_u32(2, number)
	return data

static func input(number: int, sequence: int, dir: Vector2, buttons: int, look: Vector2, distance: float) -> PackedByteArray:
	var data := frame(1, INPUT, number, 32)
	data.encode_u32(6, sequence)
	data.encode_u16(10, buttons)
	data.encode_float(12, dir.x)
	data.encode_float(16, dir.y)
	data.encode_float(20, look.x)
	data.encode_float(24, look.y)
	data.encode_float(28, distance)
	return data

static func event(number: int, cue: int, at: Vector3, who: int, value: int, heading: Vector2, victim: int) -> PackedByteArray:
	var data := frame(0, CUE, number, 31)
	data[6] = cue
	data[7] = who
	data[8] = victim + 1
	data.encode_s16(9, value)
	data.encode_float(11, at.x)
	data.encode_float(15, at.y)
	data.encode_float(19, at.z)
	data.encode_float(23, heading.x)
	data.encode_float(27, heading.y)
	return data

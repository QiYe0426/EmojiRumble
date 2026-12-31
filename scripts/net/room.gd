extends Node
## LAN (ENet) and Internet (WSS) share the same host simulation and snapshots.
## Peer IDs own seats. Each seat chooses its fighter independently of the others.
const Game = preload("res://scripts/sim/match.gd")
const Online = preload("res://scripts/net/online.gd")
const PORT := 28426
const SINGLE := 0
const HOST := 1
const GUEST := 2
# v15 adds lobby voting, targeted skills and hero-specific combat state.
const STATE_VERSION := 15
const HEADER_BYTES := 18
const SWEEP_CUE := 255
const SWEEP_BYTES := 38
const CONTACT_BYTES := 78
# Six players and six drops. Store the static pickup coordinates to the
# nearest millimetre, leaving six more bytes per player within 1200 bytes.
const PLAYER_BYTES := 136
const DROP_BYTES := 10
const BOMB_BYTES := 30
const CLOUD_BYTES := 20
const MAX_PULL_SECONDS := 0.20
const ACTIONS := (Game.JUMP | Game.DASH | Game.DOWN | Game.UP | Game.USE |
	Game.SKILL | Game.SKILL_UP | Game.THROW_BTN | Game.DIVE | Game.CANCEL)
# Tags always accompany SKILL_UP. Standalone point actions use the same
# reliable sequence, carrying x/z in the movement fields for one message.
const POINT_TORNADO := 0x1000
const POINT_STEP := 0x2000
const POINT_UPPER := 0x3000
const POINT_ACTIONS := [POINT_TORNADO,POINT_STEP,POINT_UPPER]
const ICE_FRAME_BITS := 0xf120
const FACING_CUES := [Game.SWING, Game.SPECIAL, Game.FROST_FAN,
	Game.THROW, Game.SLAM, Game.REFLECT, Game.LUNGE, Game.WINDUP, Game.PIERCE,
	Game.ICE_GRAB, Game.ICE_THROW, Game.ICE_FORM]
var mode := SINGLE
var joined := false
var seats := {}
var preferred := 0
var nickname := ""
var skins := PackedByteArray([0,1,2,3,4,5])
var names := PackedStringArray(["","","","","",""])
var _human_mask := 0
var ready_mask := 0
var owner_peer := 1
var owner_slot := -1
# Occupancy numbers are independent of reusable transport IDs, nicknames
# and heroes. A confirmation for a departed guest cannot remove a replacement.
var _occupants:=PackedInt64Array([0,0,0,0,0,0])
var _next_occupant:=0
var _departing:={}
const VOTE_SECONDS := 10.0
enum Choice { NOT_READY, READY, KEEP, RESELECT }
var vote_left := 0.
var votes_cast := 0
var votes_change := 0
var game: Game
var last_seen := {}
var updates := 0
var waiting := 0.0
var round_id := 0
var _sweep_id := 0
var _snapshot_sweep_id := 0
var _action_sequence := 0
var _last_sent_move := Vector2.ZERO
var _accepted_actions := {}
var _relay: Online
var _state_burst: Array[PackedByteArray] = []
var online := false
var connecting := false
var is_owner := false
var start_pending := false
var code := ""
var lost_online := false

signal assigned(slot: int)
signal roster_changed
signal lost(reason: String)
signal started
signal reselect
signal rematch
signal sweep_ready(remaining: float)
signal effect(cue: int, at: Vector3, who: int, value: int, victim: int)

func _ready() -> void:
	# This node is a child of the game. Receive before the parent's fixed
	# simulation tick and again before presentation on high-refresh screens.
	process_physics_priority = -1
	process_priority = -1
	multiplayer.peer_disconnected.connect(_peer_left)
	multiplayer.server_disconnected.connect(_fail.bind("房主已离开"))
	multiplayer.connection_failed.connect(_fail.bind("未能连接，请检查房间地址"))
	multiplayer.connected_to_server.connect(_introduce)

func close() -> void:
	mode = SINGLE
	if _relay != null:
		_relay.close()
		_relay = null
	online = false
	connecting = false
	is_owner = false
	start_pending = false
	code = ""
	joined = false
	waiting = 0.0
	round_id = 0
	_sweep_id = 0
	_snapshot_sweep_id = 0
	seats.clear()
	_occupants.fill(0)
	_departing.clear()
	_human_mask = 0
	owner_peer = 1
	owner_slot = -1
	_reset_choices()
	for slot in Game.COUNT:
		skins[slot] = slot
		names[slot] = ""
	last_seen.clear()
	_accepted_actions.clear()
	_action_sequence = 0
	_last_sent_move = Vector2.ZERO
	_state_burst.clear()
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

func _fail(why: String) -> void:
	if mode != GUEST and not online:
		return
	lost_online = online
	close()
	lost.emit(why)

func _release_controls(f: Game.Fighter) -> void:
	Game.cancel_inputs(f)

func _poll_online() -> void:
	_relay.poll()
	_flush_states()

func _physics_process(_dt: float) -> void:
	if online:
		_poll_online()

func _process(dt: float) -> void:
	if online:
		_poll_online()
		if connecting:
			waiting += dt
			if waiting > 12.0:
				_fail("联机超时，请检查网络后重试")
	elif mode == GUEST and not joined:
		waiting += dt
		if waiting > 6.0:
			_fail("连接超时，请确认在同一局域网")
	if mode == HOST and not connecting:
		var now:=Time.get_ticks_msec()
		for key in last_seen:
			# Guests pause their input stream during the shared camera
			# shot. Give them the normal heartbeat window when play resumes.
			if game.sweep_left>Game.SWEEP_BANNER:
				last_seen[key]=now
			elif now - int(last_seen[key]) > 500:
				_release_controls(game.players[seats[key]])

func host(skin: int, bind_ip: String = "*") -> Error:
	close()
	var peer := ENetMultiplayerPeer.new()
	peer.set_bind_ip(bind_ip)
	var err := peer.create_server(PORT, Game.COUNT - 1)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	mode = HOST
	_host_seat(skin)
	return OK

func join(address: String, skin: int) -> Error:
	close()
	if not address.is_valid_ip_address():
		return ERR_INVALID_PARAMETER
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, PORT)
	if err != OK:
		return err
	preferred = skin
	mode = GUEST
	multiplayer.multiplayer_peer = peer
	return OK

func _introduce() -> void:
	if mode == GUEST and not online:
		_hello.rpc_id(1, preferred,STATE_VERSION,nickname)

static func clean_name(raw: String) -> String:
	# Limit network and HUD size, including pasted control characters.
	var text := ""
	for ch in raw.left(48):
		var n := ch.unicode_at(0)
		if n >= 32 and n <= 126 or n >= 0x3400 and n <= 0x9fff or ch == "·":
			text += ch
	return text.strip_edges().left(8)

func _host_seat(skin: int) -> void:
	preferred = skin
	var slot := skin if game.player_count == Game.COUNT else 0
	_take_seat(1,slot)
	_human_mask = 1 << slot
	owner_slot = slot
	skins[slot] = skin
	names[slot] = clean_name(nickname)

func _can_select() -> bool:
	return not game.active

func _take_seat(peer:int,slot:int) -> void:
	seats[peer]=slot
	_next_occupant=(_next_occupant%0xffffffff)+1
	_occupants[slot]=_next_occupant

func _guest_token(slot:int) -> int:
	if not game or game.active or vote_left>0. or slot<0 or slot>=game.player_count or slot==owner_slot:
		return 0
	return _occupants[slot] if _human_mask & (1<<slot) else 0

func kick_token(slot:int) -> int:
	return _guest_token(slot) if leads_room() and not start_pending else 0

func kick_target(sender:int,number:int,slot:int,token:int) -> int:
	# Only the authority resolves a seat to an actual transport peer.
	if mode!=HOST or sender!=owner_peer or not seats.has(sender) or number!=round_id:
		return 0
	if token<=0 or token!=_guest_token(slot):
		return 0
	var target:Variant=seats.find_key(slot)
	return int(target) if target!=null and target!=sender else 0

func kick(slot:int,token:int) -> bool:
	if token<=0 or token!=kick_token(slot):
		return false
	if online:
		_relay.send(Online.kick(round_id,slot,token))
		return true
	var target:=kick_target(1,round_id,slot,token)
	if target==0:
		return false
	# Flush the reliable reason before ENet closes the connection. Ignore
	# any late profile updates from this guest during the drain.
	var peer:=multiplayer.multiplayer_peer as ENetMultiplayerPeer
	_departing[target]=true
	_removed.rpc_id(target)
	_release_seat(target)
	peer.get_peer(target).peer_disconnect_later()
	return true

@rpc("authority", "call_remote", "reliable")
func _removed() -> void:
	_fail(Online.ERRORS["kicked"])

func select_fighter(skin: int, label: String) -> void:
	if not _can_select() or start_pending or mode == SINGLE or connecting or skin < 0 or skin >= Game.COUNT:
		return
	preferred = skin
	nickname = clean_name(label)
	if mode == HOST:
		_admit(1, preferred, nickname)
	elif joined:
		if online:
			_send_profile()
		else:
			_introduce()

func _send_profile() -> void:
	var data := PackedByteArray([1, Online.HELLO, preferred])
	data.append_array(clean_name(nickname).to_utf8_buffer())
	_relay.send(data)

func host_online(skin: int) -> Error:
	return _connect_online("", skin)

func join_online(number: String, skin: int) -> Error:
	if not Online.valid_code(number):
		return ERR_INVALID_PARAMETER
	return _connect_online(number, skin)

func _connect_online(number: String, skin: int) -> Error:
	close()
	_relay = Online.new()
	_relay.registered.connect(_registered)
	_relay.received.connect(_receive_frame)
	_relay.failed.connect(_fail)
	var err := _relay.open(number, STATE_VERSION, game.player_count)
	if err != OK:
		close()
		return err
	online = true
	connecting = true
	preferred = skin
	mode = GUEST
	return OK

func _registered(number: String) -> void:
	code = number
	_send_profile()

func _flush_states() -> void:
	# TCP can deliver a whole run of 30 Hz snapshots in one browser frame.
	# Keep its first sample and the newest valid sample. Intermediate states
	# cannot be displayed before poll returns. Never coalesce across a cue.
	var count := _state_burst.size()
	if count == 0:
		return
	_state(round_id, _state_burst[0].slice(6))
	var prior := updates
	for i in range(count-1, 0, -1):
		_state(round_id, _state_burst[i].slice(6))
		if updates != prior:
			break
	_state_burst.clear()

func _receive_frame(data: PackedByteArray) -> void:
	if data.size() < 2:
		return
	var sender := data[0]
	var op := data[1]
	if mode == HOST and sender >= 1 and sender <= Game.COUNT:
		if op == Online.HELLO and data.size() >= 3 and data.size() <= 27 and data[2] < Game.COUNT:
			_admit(sender, data[2],data.slice(3).get_string_from_utf8())
		elif op == Online.CHOICE and data.size()==8:
			_apply_choice(sender, data.decode_u32(2), data[6], data[7])
		elif op == Online.INPUT and data.size() == Online.INPUT_BYTES:
			_apply_input(data.decode_u32(2), data.decode_u32(6),
				Vector2(data.decode_float(12), data.decode_float(16)), data.decode_u16(10),
				Vector2(data.decode_float(20), data.decode_float(24)), data.decode_float(28), sender, data.decode_float(32))
		return
	if mode != GUEST or sender != 1:
		return
	# Only ordinary states in this round are replaceable. Preserve every
	# winner, sweep, roster change, reliable event and round boundary.
	if (joined and op == Online.STATE and data.size() >= 6 + HEADER_BYTES
			and data.decode_u32(2) == round_id and data[6+8] == 0 and data[6+15] == 0):
		_state_burst.append(data)
		return
	_flush_states()
	if not joined:
		if op == Online.WELCOME and data.size() == 4:
			connecting = false
			_welcome(data[2], STATE_VERSION, data[3])
		return
	if op == Online.ROSTER:
		_roster(data.slice(2))
		return
	if op == Online.OWNER:
		if online and data.size() == 3 and data[2] <= 1:
			is_owner = data[2] == 1
			if not is_owner:
				start_pending = false
		return
	if data.size() < 6:
		return
	var number := data.decode_u32(2)
	match op:
		Online.POLL:
			if data.size()==10:
				_poll_votes(number, data[6], data[7], data.decode_u16(8))
		Online.START_DENIED:
			if data.size()==6 and number==round_id:
				start_pending=false
		Online.BEGIN:
			if data.size() == 6 and number > round_id:
				_begin(number)
		Online.STATE:
			_state(number, data.slice(6))
		Online.CUE:
			if data.size() == Online.CUE_BYTES:
				_receive_effect(data, number)
			elif data.size() >= 6+SWEEP_BYTES and data[6] == SWEEP_CUE:
				_receive_sweep(number, data.slice(6))

func _receive_effect(data: PackedByteArray, number: int) -> void:
	var cue := data[6]
	var who := data[7]
	var victim := data[8] - 1
	var value := data.decode_s16(9)
	var at := _vector(data, 11)
	var heading := Vector2(data.decode_float(23), data.decode_float(27))
	var pitch := data.decode_float(31)
	if not is_finite(pitch) or absf(pitch)>Game.MAX_ELEVATION+.0001:
		return
	if cue > Game.MILESTONE or cue in [13,14] or who >= Game.COUNT or victim >= Game.COUNT:
		return
	if not at.is_finite() or at.length_squared() > 65536 or not heading.is_finite() or heading.length_squared() > 1.1:
		return
	if cue in [Game.FROST_FAN, Game.REFLECT, Game.THROW, Game.SPECIAL, Game.WINDUP, Game.SKILL_RESULT] and (value < 0 or value >= Game.COUNT):
		return
	if cue in [Game.TAKE, Game.USE_ITEM] and (value < 0 or value > Game.HAMMER):
		return
	if cue in [Game.ICE_GRAB, Game.ICE_THROW, Game.ICE_FORM, Game.PIERCE, Game.HIT] and victim < 0:
		return
	if cue == Game.KNOCKOUT and (value < -1 or value >= Game.COUNT):
		return
	if cue == Game.MILESTONE and (value <= 0 or value > Game.LIMIT):
		return
	_ordered_event(number, cue, at, who, value, heading, victim, pitch)

func _send_roster() -> void:
	_human_mask = 0
	for slot in seats.values():
		_human_mask |= 1 << int(slot)
	owner_slot = seats.get(owner_peer,-1)
	ready_mask &= needs_ready()
	votes_cast &= _human_mask
	votes_change &= _human_mask
	# Every idle roster includes the authoritative round for peers joining
	# a reselect lobby. The previous round's final state can arrive late.
	var payload := PackedByteArray([_human_mask, game.player_count, ready_mask, int(game.active),0,0,0,0])
	payload.encode_u32(4,round_id)
	payload.append(owner_slot+1)
	if online:
		# The WSS owner is a client. LAN hosts already have the serials.
		payload.resize(9+4*Game.COUNT)
		for slot in Game.COUNT:
			payload.encode_u32(9+4*slot,_occupants[slot])
	for slot in Game.COUNT:
		var label := names[slot].to_utf8_buffer()
		payload.append(skins[slot])
		payload.append(label.size())
		payload.append_array(label)
	apply_roster()
	if online:
		var message := PackedByteArray([0, Online.ROSTER])
		message.append_array(payload)
		_relay.send(message)
	else:
		_roster.rpc(payload)

func apply_roster() -> void:
	if mode == SINGLE:
		return
	for f in game.players:
		f.active = f.id < game.player_count
		f.human = f.active and bool(_human_mask & (1 << f.id))
		# Keep the replay and standings in the heroes that earned them.
		# The next round applies the latest roster after game.reset().
		if game.winner < 0 and f.skin != skins[f.id]:
			game.set_skin(f.id, skins[f.id])
	roster_changed.emit()

func _send_begin(to: int = 0) -> void:
	if online:
		_relay.send(Online.frame(to, Online.BEGIN, round_id, 6))
	elif to:
		_begin.rpc_id(to, round_id)
	else:
		_begin.rpc(round_id)

func _peer_left(id: int) -> void:
	_departing.erase(id)
	_release_seat(id)

func _release_seat(id:int) -> void:
	if mode == HOST and seats.has(id):
		var slot := int(seats[id])
		_occupants[slot]=0
		names[slot] = ""
		if not game.active:
			skins[slot] = slot
		game.players[seats[id]].human = false
		_release_controls(game.players[seats[id]])
		seats.erase(id)
		last_seen.erase(id)
		_accepted_actions.erase(id)
		_send_roster()

@rpc("any_peer", "call_remote", "reliable")
func _hello(skin: int,version:int=0,label:String="") -> void:
	if mode != HOST:
		return
	var id := multiplayer.get_remote_sender_id()
	if version!=STATE_VERSION:
		multiplayer.multiplayer_peer.disconnect_peer(id)
		return
	_admit(id, skin, label)

func _admit(id: int, skin: int, label: String) -> void:
	if skin < 0 or skin >= Game.COUNT or _departing.has(id):
		return
	if seats.has(id):
		if not _can_select():
			return
		var slot := int(seats[id])
		var next_name := clean_name(label)
		if skins[slot] == skin and names[slot] == next_name:
			return
		if skins[slot] != skin:
			ready_mask &= ~(1<<slot)
		skins[slot] = skin
		names[slot] = next_name
		_send_roster()
		return
	var capacity := game.player_count
	# Preserve the creator's first seat in smaller rooms even with hero six.
	var first := 0 if id == 1 and capacity < Game.COUNT and seats.is_empty() else skin
	for offset in capacity:
		var candidate := posmod(first + offset, capacity)
		if not seats.values().has(candidate):
			_take_seat(id,candidate)
			skins[candidate] = skin
			names[candidate] = clean_name(label)
			var f := game.players[candidate]
			f.human = true
			_release_controls(f)
			if online:
				_relay.send(PackedByteArray([id, Online.WELCOME, candidate, capacity]))
			else:
				_welcome.rpc_id(id, candidate,STATE_VERSION,capacity)
			_send_roster()
			if game.active:
				_send_begin(id)
				if game.sweep_left>0. and game.sweep!=null:
					_send_sweep(id)
				_send_state(id)
				if vote_left>0.:
					_send_votes()
			return
	if online:
		_relay.send(PackedByteArray([id, Online.WELCOME, 255, capacity]))
	else:
		_welcome.rpc_id(id, 255, STATE_VERSION, capacity)

@rpc("authority", "call_remote", "reliable")
func _roster(payload: PackedByteArray) -> void:
	if not joined or payload.size()<9 or payload[1]!=game.player_count or payload[0] >= (1 << game.player_count):
		return
	var number:=payload.decode_u32(4)
	if number<round_id or payload[2] & ~payload[0] or payload[3]>1 or payload[8]>game.player_count:
		return
	var next_skins := PackedByteArray()
	var next_names := PackedStringArray()
	var next_occupants:=PackedInt64Array()
	var i := 9
	if online:
		if payload.size()<i+4*Game.COUNT: return
		for slot in Game.COUNT:
			next_occupants.append(payload.decode_u32(i))
			i+=4
	for slot in Game.COUNT:
		if i+2 > payload.size() or payload[i] >= Game.COUNT:
			return
		var size := payload[i+1]
		if size > 24 or i+2+size > payload.size():
			return
		next_skins.append(payload[i])
		next_names.append(clean_name(payload.slice(i+2,i+2+size).get_string_from_utf8()))
		i += 2+size
	if i != payload.size():
		return
	_human_mask = payload[0]
	owner_slot = payload[8]-1
	ready_mask = payload[2]
	votes_cast &= _human_mask
	votes_change &= _human_mask
	skins = next_skins
	names = next_names
	if online: _occupants=next_occupants
	if not payload[3]:
		round_id=number
		if game.active:
			_return_to_lobby()
	apply_roster()

@rpc("authority", "call_remote", "reliable")
func _welcome(slot: int,version:int=0,capacity:int=Game.COUNT) -> void:
	if version!=STATE_VERSION:
		_fail("游戏版本不同，请和房主使用同一版游戏")
		return
	if slot == 255:
		_fail("房间已满，请换一个房间")
		return
	if capacity < 2 or capacity > Game.COUNT or slot < 0 or slot >= capacity:
		_fail("房间数据异常")
		return
	game.player_count = capacity
	joined = true
	assigned.emit(slot)

func leads_room() -> bool:
	return (mode==HOST and not online) or (mode==GUEST and joined and is_owner)

func is_ready(slot:int) -> bool:
	return bool(ready_mask & (1<<slot))

func needs_ready() -> int:
	return _human_mask & ~(1<<owner_slot) if owner_slot>=0 else _human_mask

func all_ready() -> bool:
	return not game.active and owner_slot>=0 and ready_mask==needs_ready()

func can_start() -> bool:
	return mode==SINGLE or (leads_room() and not start_pending and all_ready())

func _reset_choices() -> void:
	ready_mask=0
	votes_cast=0
	votes_change=0
	vote_left=0.
	start_pending=false

func set_ready(value:bool) -> void:
	if not game.active and mode==GUEST and not is_owner and not start_pending:
		_submit_choice(Choice.READY if value else Choice.NOT_READY)

func vote(change:bool) -> void:
	if vote_left>0.:
		_submit_choice(Choice.RESELECT if change else Choice.KEEP)

func _submit_choice(choice:int) -> void:
	if mode==SINGLE:
		_resolve_vote(choice==Choice.RESELECT)
	elif mode==HOST:
		_apply_choice(1,round_id,choice,preferred)
	elif joined:
		if online:
			var data:=Online.frame(1,Online.CHOICE,round_id,8)
			data[6]=choice
			data[7]=preferred
			_relay.send(data)
		else:
			_choose.rpc_id(1,round_id,choice,preferred)

@rpc("any_peer", "call_remote", "reliable")
func _choose(number:int,choice:int,skin:int) -> void:
	_apply_choice(multiplayer.get_remote_sender_id(),number,choice,skin)

func _apply_choice(peer:int,number:int,choice:int,skin:int) -> void:
	if mode!=HOST or number!=round_id or not seats.has(peer):
		return
	var slot:int=seats[peer]
	var bit:=1<<slot
	if not game.active and choice in [Choice.READY,Choice.NOT_READY]:
		if peer==owner_peer or skin!=skins[slot] or is_ready(slot)==(choice==Choice.READY):
			return
		ready_mask ^= bit
		_send_roster()
	elif vote_left>0. and choice in [Choice.KEEP,Choice.RESELECT]:
		if votes_cast & bit and bool(votes_change & bit)==(choice==Choice.RESELECT):
			return
		votes_cast |= bit
		votes_change = (votes_change | bit) if choice==Choice.RESELECT else (votes_change & ~bit)
		_send_votes()

func _send_votes() -> void:
	var ms:=clampi(ceili(vote_left*1000.),1,10000)
	if online:
		var data:=Online.frame(0,Online.POLL,round_id,10)
		data[6]=votes_cast
		data[7]=votes_change
		data.encode_u16(8,ms)
		_relay.send(data)
	else:
		_poll_votes.rpc(round_id,votes_cast,votes_change,ms)

@rpc("authority", "call_remote", "reliable")
func _poll_votes(number:int,cast:int,change:int,ms:int) -> void:
	if not joined or not game.active or number!=round_id or cast & ~_human_mask or change & ~cast or ms<=0 or ms>10000:
		return
	votes_cast=cast
	votes_change=change
	vote_left=ms/1000.

static func count_seats(mask:int) -> int:
	var count:=0
	for seat in Game.COUNT:
		count+=int(bool(mask & (1<<seat)))
	return count

func voter_count() -> int:
	return 1 if mode==SINGLE else count_seats(_human_mask)

func advance_vote(dt:float) -> void:
	if mode==GUEST:
		# Prediction is just for the clock. Only the host changes rounds.
		if vote_left>0.: vote_left=maxf(.001,vote_left-dt)
		return
	if not game.active or game.winner<0 or game.sweep_left>0.:
		return
	if vote_left<=0.:
		vote_left=VOTE_SECONDS
		if mode==HOST: _send_votes()
	vote_left-=dt
	if vote_left<.00001 or (mode==HOST and _human_mask!=0 and votes_cast==_human_mask):
		_resolve_vote(count_seats(votes_change)*2>voter_count())

func _resolve_vote(change:bool) -> void:
	if change:
		_return_to_lobby()
		if mode==HOST: _send_roster()
	else:
		_reset_choices()
		rematch.emit()

func _return_to_lobby() -> void:
	_reset_choices()
	game.active=false
	game.winner=-1
	game.sweep=null
	game.sweep_left=0.
	reselect.emit()

func request_start() -> bool:
	# The request names the current round. Only the server advances it;
	# every player, including the creator, waits for the same BEGIN.
	if not online or not can_start():
		return false
	start_pending = true
	_relay.send(Online.frame(1, Online.BEGIN, round_id, 6))
	return true

func begin() -> void:
	_reset_choices()
	if mode == HOST:
		round_id += 1
		_sweep_id = 0
		_accepted_actions.clear()
		last_seen.clear()
		_send_roster()
		_send_begin()
	elif mode == GUEST:
		apply_roster()

@rpc("authority", "call_remote", "reliable")
func _begin(number: int) -> void:
	_reset_choices()
	round_id = number
	_sweep_id = 0
	_snapshot_sweep_id = 0
	_action_sequence = 0
	_last_sent_move = Vector2.ZERO
	started.emit()
	apply_roster()

static func _ice_tag(clock:float) -> int:
	# A tag repeats after 63 ticks, well outside the history window.
	var tag:=posmod(roundi(clock*60.),63)+1
	return ((tag&15)<<12) | ((tag&16)<<4) | (tag&32)

func send_controls(dir: Vector3, buttons: int, look: Vector3 = Vector3.ZERO, throw_range: float = 7.0, ice_clock:float = -1.) -> void:
	if mode != GUEST or not joined or not game.active:
		return
	var movement := Vector2(dir.x, dir.z)
	var heading := Vector2(look.x, look.z).normalized()
	var pitch := Game.elevation(look)
	# Every direction references the last reliable action it followed. ENet orders
	# each channel separately, so a move can otherwise overtake a press/release.
	if buttons not in POINT_ACTIONS:
		buttons &= ACTIONS
	if buttons & Game.SKILL_UP and ice_clock>=0.:
		buttons |= _ice_tag(ice_clock)
	if buttons:
		_action_sequence += 1
	if online:
		# Send starts, stops and deliberate turns immediately. Keyboard
		# diagonals move a unit vector by .765; small mouse turns can wait
		# for the normal 30 Hz movement heartbeat.
		var changed := (movement.is_zero_approx() != _last_sent_move.is_zero_approx()
				or movement.distance_squared_to(_last_sent_move) >= .25)
		if buttons or changed or Engine.get_physics_frames() % 2 == 0:
			_last_sent_move = movement
			_relay.send(Online.input(round_id, _action_sequence, movement, buttons, heading, throw_range, pitch))
	elif buttons:
		_action.rpc_id(1, round_id, _action_sequence, movement, buttons, heading, throw_range, pitch)
	elif Engine.get_physics_frames() % 2 == 0:
		_move.rpc_id(1, round_id, _action_sequence, movement, heading, throw_range, pitch)

@rpc("any_peer", "call_remote", "reliable", 1)
func _action(number: int, sequence: int, dir: Vector2, buttons: int, look: Vector2, throw_range: float, pitch:float) -> void:
	_apply_input(number, sequence, dir, buttons, look, throw_range, 0, pitch)

@rpc("any_peer", "call_remote", "unreliable_ordered", 2)
func _move(number: int, sequence: int, dir: Vector2, look: Vector2, throw_range: float, pitch:float) -> void:
	_apply_input(number, sequence, dir, 0, look, throw_range, 0, pitch)

func _restore_ice_sight(f:Game.Fighter,tag:int,ray:Vector3) -> void:
	# Only the server's own samples on this charge are eligible. A stale
	# tag or inconsistent direction leaves the current cast unchanged.
	var axis:=Vector3.ZERO
	if tag:
		for shot in f.ice_frames:
			var age:=roundi((shot.clock-game.clock)*60.)
			if age<0 or age>=Game.ICE_WINDOW or _ice_tag(shot.clock)!=tag:
				continue
			if shot.axis.distance_squared_to(ray)<.00000001:
				f.ice_snapshot=shot
				axis=shot.axis
				break
	else:
		# An older client supplies just the visible direction.
		for sight in f.ice_sights:
			if sight.distance_squared_to(ray)<.00000001:
				axis=sight
				break
	if axis!=Vector3.ZERO:
		f.facing=Game.flat(axis).normalized()
		f.attack_pitch=Game.elevation(axis)

func _apply_input(number: int, sequence: int, dir: Vector2, buttons: int, look: Vector2, throw_range: float, id: int = 0, pitch:=0.) -> void:
	if not id:
		id = multiplayer.get_remote_sender_id()
	if mode != HOST or not seats.has(id) or number != round_id or not game.active:
		return
	if not dir.is_finite() or not look.is_finite() or not is_finite(throw_range) or not is_finite(pitch) or absf(pitch)>Game.MAX_ELEVATION+.0001:
		return
	if absf(dir.x) > 1.01 or absf(dir.y) > 1.01 or look.length_squared() > 1.02:
		return
	var ice_tag:=buttons & ICE_FRAME_BITS
	var target_action:=buttons in POINT_ACTIONS
	if not target_action:
		buttons &= ACTIONS
	var accepted := int(_accepted_actions.get(id, 0))
	if buttons:
		if sequence <= accepted:
			return
		_accepted_actions[id] = sequence
	elif sequence != accepted:
		return
	last_seen[id] = Time.get_ticks_msec()
	if target_action:
		var point:=Vector3(dir.x,0.,dir.y)*Game.Terrain.RADIUS
		if buttons==POINT_TORNADO:
			game.place_vortex(seats[id],point)
		else:
			game.ice_step(seats[id],point,buttons==POINT_UPPER)
		return
	# The two horizontal components are a unit heading even at the poles.
	# Preserve the previous yaw for an exactly vertical, headingless ray.
	var heading:=Vector3(look.x, 0, look.y).normalized()
	if heading.is_zero_approx() and pitch!=0.:
		heading=game.players[seats[id]].aim
	var ray:=Game.tilted(heading,clampf(pitch,-Game.MAX_ELEVATION,Game.MAX_ELEVATION))
	var caster:=game.players[seats[id]]
	if buttons & Game.SKILL_UP and caster.skin==3 and caster.cast_pending and caster.ice_held:
		_restore_ice_sight(caster,ice_tag,ray)
	game.control(seats[id], Vector3(dir.x, 0, dir.y), buttons, ray, clampf(throw_range, 3.0, 13.0))

func _has_clients() -> bool:
	# Only the LAN host occupies a local seat.
	return seats.size() >= (1 if online else 2)

func send_effect(cue: int, at: Vector3, who: int, value: int, victim: int=-1) -> void:
	# Advance even with no guests so a mid-cut join gets the same identifier.
	if mode==HOST and cue==Game.SKILL_RESULT and value==game.player_count-1 and game.sweep!=null and game.sweep.caster==who:
		_sweep_id+=1
		if _has_clients():
			_send_sweep(0)
	if mode == HOST and _has_clients():
		var heading := Vector2.ZERO
		var pitch := 0.
		if (cue in FACING_CUES or cue == Game.RUSH) and who >= 0 and who < game.players.size():
			var f := game.players[who]
			pitch = f.attack_pitch
			var direction := f.dash_dir if cue == Game.RUSH else f.facing
			heading = Vector2(direction.x, direction.z)
		if online:
			_relay.send(Online.event(round_id, cue, at, who, value, heading, victim,pitch))
		elif cue in [Game.WINDUP, Game.SPECIAL, Game.FROST_FAN, Game.PIERCE, Game.SKILL_RESULT, Game.KNOCKOUT, Game.MILESTONE]:
			_ordered_event.rpc(round_id, cue, at, who, value, heading, victim,pitch)
		else:
			_cue.rpc(round_id, cue, at, who, value, heading, victim,pitch)

# Reliable, before SKILL_RESULT. A complete sweep has up to five contacts.
func _send_sweep(to: int) -> void:
	var data := _pack_sweep()
	if online:
		var packet := Online.frame(to, Online.CUE, round_id, 6)
		packet.append_array(data)
		_relay.send(packet)
	elif to:
		_receive_sweep.rpc_id(to, round_id, data)
	else:
		_receive_sweep.rpc(round_id, data)

func _pack_sweep() -> PackedByteArray:
	var shot := game.sweep
	var data := PackedByteArray()
	data.resize(SWEEP_BYTES + shot.hits.size()*CONTACT_BYTES)
	data[0] = SWEEP_CUE
	data[1] = shot.caster
	data[2] = shot.skin
	data[3] = int(shot.airborne) | int(shot.hand>0)<<1
	data.encode_u16(4,_sweep_id)
	data.encode_float(6,game.sweep_left)
	data.encode_float(10,shot.power)
	_put_vector(data,14,shot.origin)
	_put_vector(data,26,shot.facing)
	var i := SWEEP_BYTES
	for hit in shot.hits:
		data[i] = hit.id
		data[i+1] = int(hit.frozen) | int(hit.armored)<<1 | int(hit.core)<<2 | int(hit.stuck_in_ice)<<3 | int(hit.ice_cracked)<<4
		data.encode_float(i+2,hit.time)
		_put_vector(data,i+6,hit.at)
		_put_vector(data,i+18,hit.facing)
		_put_vector(data,i+30,hit.source)
		_put_vector(data,i+42,hit.dir)
		_put_vector(data,i+54,hit.velocity)
		_put_vector(data,i+66,hit.ice_dir)
		i += CONTACT_BYTES
	return data

@rpc("authority", "call_remote", "reliable")
func _receive_sweep(number: int, data: PackedByteArray) -> void:
	if not joined or number!=round_id or data.size()!=SWEEP_BYTES+(game.player_count-1)*CONTACT_BYTES:
		return
	var serial := data.decode_u16(4)
	if serial<=_sweep_id or serial<_snapshot_sweep_id:
		return
	if data[0]!=SWEEP_CUE or data[1]>=game.player_count or data[2]>=Game.COUNT or data[3]>3:
		return
	for offset in range(6,SWEEP_BYTES,4):
		if not _sane(data.decode_float(offset)):
			return
	var remaining := data.decode_float(6)
	var shot := Game.Sweep.new()
	shot.caster = data[1]
	shot.skin = data[2]
	shot.airborne = bool(data[3]&1)
	shot.hand = 1 if data[3]&2 else -1
	shot.power = data.decode_float(10)
	shot.origin = _vector(data,14)
	shot.facing = _vector(data,26)
	if remaining<=0. or remaining>Game.SWEEP_DURATION+.0001 or shot.power<0. or shot.power>1.:
		return
	var seen := 1<<shot.caster
	for i in range(SWEEP_BYTES,data.size(),CONTACT_BYTES):
		if data[i]>=game.player_count or seen&(1<<data[i]) or data[i+1]>31:
			return
		seen |= 1<<data[i]
		for offset in range(i+2,i+CONTACT_BYTES,4):
			if not _sane(data.decode_float(offset)):
				return
		var hit := Game.Contact.new()
		hit.id = data[i]
		hit.frozen = bool(data[i+1]&1)
		hit.armored = bool(data[i+1]&2)
		hit.core = bool(data[i+1]&4)
		hit.stuck_in_ice = bool(data[i+1]&8)
		hit.ice_cracked = bool(data[i+1]&16)
		if (hit.stuck_in_ice and hit.frozen) or (hit.ice_cracked and not hit.stuck_in_ice):
			return
		hit.time = data.decode_float(i+2)
		if hit.time<0. or hit.time>8.:
			return
		hit.at = _vector(data,i+6)
		hit.facing = _vector(data,i+18)
		hit.source = _vector(data,i+30)
		hit.dir = _vector(data,i+42)
		hit.velocity = _vector(data,i+54)
		hit.ice_dir = _vector(data,i+66)
		shot.hits.append(hit)
	# Commit only a complete set. A final snapshot may already have arrived.
	if serial==_snapshot_sweep_id:
		remaining = minf(remaining,game.sweep_left)
	_sweep_id = serial
	game.sweep = shot
	game.sweep_owner = shot.caster
	game.sweep_left = remaining
	if remaining>0.:
		sweep_ready.emit(remaining)

# Use the same reliable channel as round changes. The HUD counts contacts
# before skill results and receives each KO before its score announcement.
@rpc("authority", "call_remote", "reliable")
func _ordered_event(number: int, cue: int, at: Vector3, who: int, value: int, heading: Vector2, victim: int, pitch:=0.) -> void:
	if not joined or number != round_id or who < 0 or who >= game.players.size():
		return
	if cue == Game.SKILL_RESULT:
		game.players[who].cast_hits = value
	if cue in [Game.SKILL_RESULT, Game.KNOCKOUT, Game.MILESTONE]:
		effect.emit(cue, at, who, value, victim)
	else:
		_cue(number, cue, at, who, value, heading, victim,pitch)

@rpc("authority", "call_remote", "unreliable", 3)
func _cue(number: int, cue: int, at: Vector3, who: int, value: int, heading: Vector2, victim: int, pitch:=0.) -> void:
	if not joined or number != round_id or not game.active:
		return
	# The next snapshot may arrive after the visual effect is spawned.
	if who >= 0 and who < game.players.size():
		var direction := Vector3(heading.x, 0, heading.y)
		if cue in FACING_CUES:
			game.players[who].facing = direction
			game.players[who].attack_pitch = pitch
		elif cue == Game.RUSH:
			game.players[who].dash_dir = direction
	effect.emit(cue, at, who, value, victim)

func broadcast() -> void:
	if mode == HOST and _has_clients():
		_send_state(0)

func _send_state(to: int) -> void:
	# Sample after movement, collisions and body separation. Only keep
	# snapshots actually sent to the controller of this cast.
	for id in seats:
		if (to and to!=id) or (not online and id==1): continue
		var f:=game.players[seats[id]]
		if f.skin!=3 or not f.cast_pending or not f.ice_held: continue
		if not f.ice_frames.is_empty() and f.ice_frames.back().clock==game.clock: continue
		f.ice_frames.append(game.ice_snapshot(f))
		if f.ice_frames.size()>Game.ICE_WINDOW: f.ice_frames.pop_front()
	if online:
		var packet := Online.frame(to, Online.STATE, round_id, 6)
		packet.append_array(pack())
		_relay.send(packet)
	elif to:
		_state.rpc_id(to, round_id, pack())
	else:
		_state.rpc(round_id, pack())

static func _put_vector(data: PackedByteArray, i: int, p: Vector3) -> void:
	data.encode_float(i, p.x)
	data.encode_float(i+4, p.y)
	data.encode_float(i+8, p.z)

static func _vector(data: PackedByteArray, i: int) -> Vector3:
	return Vector3(data.decode_float(i), data.decode_float(i+4), data.decode_float(i+8))

static func _put_half_vector(data: PackedByteArray, i: int, v: Vector3) -> void:
	data.encode_half(i, v.x)
	data.encode_half(i+2, v.y)
	data.encode_half(i+4, v.z)

static func _half_vector(data: PackedByteArray, i: int) -> Vector3:
	return Vector3(data.decode_half(i), data.decode_half(i+2), data.decode_half(i+4))

# Keep positions and aim at full precision. Velocity for visual interpolation,
# KO animation vectors and timers use half precision only on the guest.
static func _put_fighter(data: PackedByteArray, i: int, f: Game.Fighter) -> void:
	_put_vector(data, i, f.p)
	_put_half_vector(data, i+12, f.v)
	# KO and skill reactions are mutually exclusive. Use the dormant
	# vector during a live reaction, even if a rift moves a frozen body.
	_put_half_vector(data, i+18, f.reaction_dir if f.reaction_skin>=0 else f.ko_dir)
	data.encode_float(i+24, f.facing.x)
	data.encode_float(i+28, f.facing.z)
	data.encode_half(i+32, f.throw_range)
	data.encode_float(i+36, f.strike_reach)
	data.encode_u16(i+40, f.damage)
	data.encode_half(i+42, f.ice_flight)
	data[i+44] = int(f.active) | ((f.reaction_skin+1)<<1)
	var pulling := f.pull_left > 0.0
	data[i+45] = clampi(roundi(f.pull_left * 255.0 / MAX_PULL_SECONDS), 1, 255) if pulling else 0
	# Five 3-bit fields and the foot/contact animation bit.
	var links := ((f.held + 1) | f.score << 3 | (f.carried_by + 1) << 6 |
		(f.carrying + 1) << 9 | (f.ice_thrower + 1) << 12 | int(f.strike_kick) << 15)
	data.encode_u16(i+46, links)
	var flags := (int(f.grounded) | int(f.human) << 1 | int(f.hand > 0) << 2 |
		int(f.diving) << 3 | int(f.charging) << 4 | int(f.ice_held) << 5 | int(f.dash_followup>0.0) << 6 |
		int(f.punch_pending) << 7 | f.strike_kind << 8 | f.cast_hits << 10 |
		int(f.cast_pending) << 13 | f.combo << 14)
	data.encode_u16(i+48, flags)
	data.encode_half(i+50, f.strike_angle)
	data.encode_half(i+52, f.dead)
	data.encode_half(i+54, f.shield)
	data.encode_half(i+56, f.dash)
	data.encode_half(i+58, f.cooldown)
	data.encode_half(i+60, f.flash)
	data.encode_half(i+62, f.power)
	data.encode_half(i+64, f.fist)
	data.encode_half(i+66, f.hammer)
	# One byte each replaces the old speed timer. Quarter-tick units
	# preserve all 30 physics steps without changing the snapshot size.
	data[i+68] = int(f.bolt>0.) | (int(f.strike_bomb)<<1) | (clampi(roundi(f.wall_stun*60.),0,63)<<2)
	data[i+69] = clampi(roundi(f.paralysis*240.),1,120) if f.paralysis>0. else 0
	data[i+69] |= int(f.ice_cracked)<<7
	data.encode_half(i+70, f.skill_cd)
	data.encode_half(i+72, f.frozen)
	data.encode_half(i+74, f.cast)
	data.encode_half(i+76, f.stun)
	data.encode_half(i+78, f.combo_left)
	# These timers belong to different heroes. Keep the 1200-byte ceiling
	# for a full roster, including the longest victory replay.
	if f.skin==1:
		data.encode_u16(i+80,roundi(f.stealth*60.) | f.devil_energy<<9 | (roundi(f.vortex_left*60.)>>8)<<12)
	elif f.skin==2:
		data.encode_u16(i+80,roundi(f.hunt*60.))
	else:
		data.encode_half(i+80, f.ice_charge)
	data.encode_half(i+82, f.slowed)
	data.encode_s16(i+84,roundi(clampf(f.attack_pitch/Game.MAX_ELEVATION,-1.,1.)*32767.))
	data.encode_half(i+86, f.throw_cd)
	data.encode_half(i+88, f.hitstop)
	data.encode_half(i+90, f.lunge)
	data.encode_half(i+92, f.strike_delay)
	data.encode_half(i+94, f.cast_length)
	# The pull doubles as the hit direction but also preserves distance to the lane.
	var impact := f.pull_vector if pulling else f.impact_dir
	data.encode_half(i+34, impact.y)
	data.encode_float(i+96, impact.x)
	data.encode_float(i+100, impact.z)
	# Rift distance is nonnegative. While hanging or climbing, a negative
	# tag and the unused KO origin preserve the v15 snapshot layout.
	data.encode_float(i+104, -float(f.ledge) if f.ledge else f.travel)
	_put_half_vector(data, i+108, f.ledge_top if f.ledge else f.ko_start)
	data.encode_half(i+114, f.poisoned)
	data[i+116] = f.skin
	data[i+117] = clampi(roundi(255.0*f.dive_windup/Game.DIVE_WINDUP),0,255)
	data.encode_half(i+118,f.dive_recovery)
	data.encode_u16(i+120,f.hp)
	_put_half_vector(data,i+122,f.strike_offset)
	data.encode_u16(i+128,roundi(f.bomb_age*60.))
	data[i+130]=clampi(roundi(f.bleeding*60.),0,180)
	if f.skin==1:
		data.encode_s16(i+131,roundi(f.vortex_center.x*1000.))
		data.encode_s16(i+133,roundi(f.vortex_center.z*1000.))
		data[i+135]=roundi(f.vortex_left*60.)&255
	elif f.skin==2:
		for index in Game.COUNT:
			if index!=f.id:
				data[i+131+index-int(index>f.id)]=f.hunt_damage[index]
	elif f.skin==3:
		data[i+131]=f.ice_steps
		data[i+132]=f.blink_serial

static func _read_fighter(data: PackedByteArray, i: int, f: Game.Fighter) -> void:
	f.p = _vector(data, i)
	f.v = _half_vector(data, i+12)
	f.reaction_skin = (data[i+44]>>1)-1
	f.ko_dir = _half_vector(data,i+18) if f.reaction_skin<0 else Vector3.ZERO
	f.reaction_dir = _half_vector(data,i+18) if f.reaction_skin>=0 else Vector3.ZERO
	f.facing = Vector3(data.decode_float(i+24), 0, data.decode_float(i+28))
	f.throw_range = data.decode_half(i+32)
	f.strike_reach = data.decode_float(i+36)
	f.damage = data.decode_u16(i+40)
	f.ice_flight = data.decode_half(i+42)
	f.active = bool(data[i+44]&1)
	f.pull_left = data[i+45] * MAX_PULL_SECONDS / 255.0
	var links := data.decode_u16(i+46)
	f.held = (links & 7) - 1
	f.score = (links >> 3) & 7
	f.carried_by = ((links >> 6) & 7) - 1
	f.carrying = ((links >> 9) & 7) - 1
	f.ice_thrower = ((links >> 12) & 7) - 1
	var flags := data.decode_u16(i+48)
	f.grounded = bool(flags & 1)
	f.human = bool(flags & 2)
	f.hand = 1 if flags & 4 else -1
	f.diving = bool(flags & 8)
	f.charging = bool(flags & 16)
	f.ice_held = bool(flags & 32)
	f.dash_followup = 0.085 if flags & 64 else 0.0
	f.punch_pending = bool(flags & 128)
	f.strike_kind = (flags >> 8) & 3
	f.cast_hits = (flags >> 10) & 7
	f.cast_pending = bool(flags & 8192)
	f.combo = flags >> 14
	f.strike_angle = data.decode_half(i+50)
	f.dead = data.decode_half(i+52)
	f.shield = data.decode_half(i+54)
	f.dash = data.decode_half(i+56)
	f.cooldown = data.decode_half(i+58)
	f.flash = data.decode_half(i+60)
	f.power = data.decode_half(i+62)
	f.fist = data.decode_half(i+64)
	f.hammer = data.decode_half(i+66)
	f.bolt = float(data[i+68]&1)
	f.strike_bomb = bool(data[i+68]&2)
	f.paralysis = (data[i+69]&127)/240.
	f.ice_cracked=bool(data[i+69]&128)
	f.skill_cd = data.decode_half(i+70)
	f.frozen = data.decode_half(i+72)
	f.cast = data.decode_half(i+74)
	f.stun = data.decode_half(i+76)
	f.wall_stun = (data[i+68]>>2)/60.
	f.strike_kick = bool(links & 32768)
	f.combo_left = data.decode_half(i+78)
	f.skin = data[i+116]
	var hero:=data.decode_u16(i+80)
	f.stealth = (hero&511)/60. if f.skin==1 else 0.
	f.devil_energy=(hero>>9)&7 if f.skin==1 else 0
	f.vortex_left=(((hero>>12)<<8)|data[i+135])/60. if f.skin==1 else 0.
	if f.vortex_left>0.:
		f.vortex_center=Vector3(data.decode_s16(i+131)*.001,0.,data.decode_s16(i+133)*.001)
		f.vortex_center.y=Game.level(f.vortex_center)
	else:
		f.vortex_center=Vector3.ZERO
	f.bleeding=data[i+130]/60.
	f.reset_hunt(hero/60. if f.skin==2 else 0.)
	if f.skin==2:
		for index in Game.COUNT:
			if index!=f.id:
				f.hunt_damage[index]=data[i+131+index-int(index>f.id)]
	f.ice_steps=data[i+131] if f.skin==3 else 0
	f.blink_serial=data[i+132] if f.skin==3 else 0
	f.ice_charge = roundi(data.decode_half(i+80)*60.)/60. if f.skin==3 else 0.
	f.slowed = data.decode_half(i+82)
	f.attack_pitch = data.decode_s16(i+84)*Game.MAX_ELEVATION/32767.
	f.throw_cd = data.decode_half(i+86)
	f.hitstop = data.decode_half(i+88)
	f.lunge = data.decode_half(i+90)
	f.strike_delay = data.decode_half(i+92)
	f.cast_length = data.decode_half(i+94)
	var impact := Vector3(data.decode_float(i+96), data.decode_half(i+34), data.decode_float(i+100))
	f.pull_vector = impact if f.pull_left > 0.0 else Vector3.ZERO
	f.impact_dir = impact.normalized() if f.pull_left > 0.0 else impact
	var travel:=data.decode_float(i+104)
	var anchor:=_half_vector(data,i+108)
	f.ledge=-int(travel) if travel<0. else 0
	f.ledge_top=anchor if f.ledge else Vector3.ZERO
	f.travel=0. if f.ledge else travel
	f.ko_start=Vector3.ZERO if f.ledge else anchor
	f.poisoned = data.decode_half(i+114)
	f.dive_windup = data[i+117] * Game.DIVE_WINDUP / 255.0
	f.dive_recovery = data.decode_half(i+118)
	f.hp = data.decode_u16(i+120)
	f.strike_offset = _half_vector(data,i+122)
	f.bomb_age = data.decode_u16(i+128)/60.

func _state_size(bombs: int, clouds: int) -> int:
	return (HEADER_BYTES + game.players.size() * PLAYER_BYTES + game.drops.size() * DROP_BYTES +
		bombs * BOMB_BYTES + clouds * CLOUD_BYTES)

func pack() -> PackedByteArray:
	var data := PackedByteArray()
	# After the deciding KO no projectile can act. Use its packet budget for
	# the strike origin, launch direction and up to 23 real trajectory samples.
	var replay:=game.winning_victim>=0
	var size:=_state_size(0,0)+12*(2+game.winning_path.size()) if replay else _state_size(game.bombs.size(), game.clouds.size())
	data.resize(size)
	data.encode_float(0, game.clock)
	data.encode_float(4, game.countdown)
	data[8] = game.winner + 1
	data[9] = 0 if replay else game.bombs.size()
	data[10] = 0 if replay else game.clouds.size()
	data[11] = STATE_VERSION
	data[12] = game.player_count
	data[13] = game.winning_victim + 1
	# The final snapshot can precede the ordered skill announcement on LAN.
	data[14] = game.sweep_owner+1
	data[15] = roundi(game.sweep_left*60.)
	data.encode_u16(16,_sweep_id)
	var i := HEADER_BYTES
	for f in game.players:
		_put_fighter(data, i, f)
		i += PLAYER_BYTES
	for d in game.drops:
		for axis in 3:
			data.encode_s16(i+2*axis,roundi(d.p[axis]*1000.))
		data.encode_half(i+6, d.delay)
		data[i+8] = d.kind
		data[i+9] = d.swapped_by + 1
		i += DROP_BYTES
	if replay:
		_put_vector(data,i,game.winning_origin)
		_put_vector(data,i+12,game.players[game.winning_victim].ko_dir)
		i+=24
		for p in game.winning_path:
			_put_vector(data,i,p)
			i+=12
		return data
	for b in game.bombs:
		_put_vector(data, i, b.start)
		_put_vector(data, i+12, b.velocity)
		data[i+24] = b.owner
		data[i+25] = b.mode
		data.encode_u16(i+26,roundi(b.thrown_at*60.))
		data.encode_u16(i+28,roundi(b.age*60.))
		i += BOMB_BYTES
	for c in game.clouds:
		_put_vector(data, i, c.p)
		data[i+12] = c.owner
		data[i+13] = int(c.airborne)
		data.encode_half(i+14, c.pulse)
		data.encode_float(i+16, c.left)
		i += CLOUD_BYTES
	return data

# The relay authenticates the sender's seat, but the host is another player.
# Check the entire snapshot before mutating the scene, including indices used
# for items, carried ice, bombs and the result screen.
static func _sane(value: float) -> bool:
	return is_finite(value) and absf(value) <= 1024.0

static func _valid_snapshot(data: PackedByteArray) -> bool:
	if data.size()<HEADER_BYTES or data[11]!=STATE_VERSION or data[12]<2 or data[12]>Game.COUNT or data[8]>data[12]:
		return false
	if data[13]>data[12] or (data[13]!=0 and (data[8]==0 or data[8]==data[13])):
		return false
	var base:=HEADER_BYTES+Game.COUNT*PLAYER_BYTES+Game.DROP_COUNT*DROP_BYTES
	if data[13]!=0:
		var tail:=data.size()-base
		if data[9]!=0 or data[10]!=0 or tail<36 or tail>12*(2+Game.REPLAY_POINTS) or tail%12!=0:
			return false
		for offset in range(base,data.size(),4):
			if not _sane(data.decode_float(offset)):
				return false
	elif data.size()!=base+data[9]*BOMB_BYTES+data[10]*CLOUD_BYTES:
		return false
	if data[14]>data[12] or data[15]>roundi(Game.SWEEP_DURATION*60.) or (data[15]>0 and data[14]==0):
		return false
	if not _sane(data.decode_float(0)) or not _sane(data.decode_float(4)):
		return false
	var i := HEADER_BYTES
	for player in Game.COUNT:
		var links := data.decode_u16(i+46)
		var flags := data.decode_u16(i+48)
		if data[i+116] >= Game.COUNT or not _sane(data.decode_half(i+118)):
			return false
		var active:=player<data[12]
		if data.decode_s16(i+84)==-32768:
			return false
		var hero:=data.decode_u16(i+80)
		if data[i+130]>180: return false
		if data[i+116]==1:
			var stealth_ticks:=hero&511
			var storm:=((hero>>12)<<8)|data[i+135]
			if storm>600 or ((hero>>9)&7)>Game.VORTEX_COST:
				return false
			if storm>0 and Vector2(data.decode_s16(i+131),data.decode_s16(i+133)).length()>Game.Terrain.RADIUS*1000.+1.:
				return false
			if stealth_ticks>roundi(Game.STEALTH_TIME*60.) or (stealth_ticks>0 and (not active or data.decode_half(i+52)>0. or data.decode_half(i+70)>0.)):
				return false
		elif data[i+116]==2:
			if hero>roundi(Game.HUNT_TIME*60.): return false
			for slot in 5:
				if data[i+131+slot]>Game.HUNT_FINISH: return false
		elif data[i+116]==3 and data[i+131]>=Game.COUNT:
			return false
		var reaction:=data[i+44]>>1
		if bool(data[i+44]&1)!=active or reaction>Game.COUNT:
			return false
		if reaction>0 and (not active or data.decode_half(i+52)>0.):
			return false
		if (links & 7) > Game.HAMMER+1 or ((flags >> 8) & 3) > 2:
			return false
		for shift in [6,9,12]:
			if ((links >> shift) & 7) > Game.COUNT:
				return false
		if ((links >> 6) & 7) == player+1 or ((links >> 9) & 7) == player+1:
			return false
		for offset in [0,4,8,24,28,36,96,100,104]:
			if not _sane(data.decode_float(i+offset)):
				return false
		for offset in [12,14,16,18,20,22,32,34,42,108,110,112,114,122,124,126]:
			if not _sane(data.decode_half(i+offset)):
				return false
		if (data[i+68]>>2)>roundi(Game.WALL_STUN_BONUS*60.) or (data[i+69]&127)>120 or data.decode_u16(i+128)>roundi(Game.BOMB_FUSE*60.):
			return false
		for offset in range(50,96,2):
			if offset!=68 and offset!=84 and not _sane(data.decode_half(i+offset)):
				return false
		var travel:=data.decode_float(i+104)
		if travel<0.:
			if travel not in [-1.,-2.] or not active or (flags&1) or ((links>>6)&63):
				return false
			if data.decode_half(i+52)>0. or data.decode_half(i+72)>0.:
				return false
			# The landing can be higher than the lip on a sloping shore.
			# Also allow for rounding the anchor to half precision.
			var top:=_half_vector(data,i+108)
			var delta:=top-_vector(data,i)
			if Game.flat(top).length()>Game.Terrain.RADIUS+.025 or Game.flat(delta).length()>2.5 or delta.y<-.35 or delta.y>3.5:
				return false
		i += PLAYER_BYTES
	for drop in Game.DROP_COUNT:
		if data[i+8] > Game.HAMMER or data[i+9] > Game.COUNT or not _sane(data.decode_half(i+6)):
			return false
		i += DROP_BYTES
	for bomb in data[9]:
		var age := data.decode_u16(i+28)
		if data[i+24] >= data[12] or age>roundi(Game.BOMB_FUSE*60.):
			return false
		if data[i+25]>3 or data.decode_u16(i+26)>age:
			return false
		for offset in [0,4,8,12,16,20]:
			if not _sane(data.decode_float(i+offset)):
				return false
		i += BOMB_BYTES
	for cloud in data[10]:
		if data[i+12] >= data[12] or data[i+13] > 1 or not _sane(data.decode_half(i+14)):
			return false
		for offset in [0,4,8,16]:
			if not _sane(data.decode_float(i+offset)):
				return false
		i += CLOUD_BYTES
	return true

@rpc("authority", "call_remote", "unreliable_ordered", 4)
func _state(number: int, data: PackedByteArray) -> void:
	if not joined or number != round_id or not game.active:
		return
	if data.size() < HEADER_BYTES or data[11] != STATE_VERSION or data[12] != game.player_count:
		return
	var bomb_count := data[9]
	var cloud_count := data[10]
	if bomb_count > Game.DROP_COUNT or cloud_count > Game.COUNT:
		return
	if game.players.size() != Game.COUNT or game.drops.size() != Game.DROP_COUNT or not _valid_snapshot(data):
		return
	updates += 1
	game.clock = data.decode_float(0)
	game.countdown = data.decode_float(4)
	game.winner = data[8] - 1
	game.winning_victim = data[13] - 1
	# The unreliable state and reliable cut-in use independent ENet channels.
	# Neither a late old snapshot nor a second cast by the same fighter may
	# pair a timer with the previous cast's contact positions.
	var sweep_id := data.decode_u16(16)
	if sweep_id>=_sweep_id and sweep_id>=_snapshot_sweep_id:
		_snapshot_sweep_id = sweep_id
		if sweep_id>_sweep_id:
			game.sweep = null
		game.sweep_owner = data[14]-1
		game.sweep_left = data[15]/60.
	var i := HEADER_BYTES
	for f in game.players:
		_read_fighter(data, i, f)
		i += PLAYER_BYTES
	# A glove ends on the aim ray, not necessarily at the opponent's centre.
	# All positions and stealth timers must be current before selecting depth.
	for f in game.players:
		if f.punch_pending and f.strike_angle>0. and not f.strike_bomb:
			var target:=Game.strike_target(f,f.strike_kind,Game.attack_axis(f),game.players,f.strike_lock)
			f.strike_lock=target.id if target else -1
		else:
			f.strike_lock=-1
	for d in game.drops:
		d.p = Vector3(data.decode_s16(i),data.decode_s16(i+2),data.decode_s16(i+4))*.001
		d.delay = data.decode_half(i+6)
		d.kind = data[i+8]
		d.swapped_by = data[i+9] - 1
		i += DROP_BYTES
	if game.winning_victim>=0:
		game.winning_origin=_vector(data,i)
		game.players[game.winning_victim].ko_dir=_vector(data,i+12)
		game.winning_path.clear()
		for offset in range(i+24,data.size(),12):
			game.winning_path.append(_vector(data,offset))
	# A reflected bomb can change owner and trajectory without changing its slot.
	while game.bombs.size() < bomb_count:
		game.bombs.append(Game.Bomb.new())
	game.bombs.resize(bomb_count)
	for b in game.bombs:
		var launch:=_vector(data,i)
		var velocity:=_vector(data,i+12)
		var thrown_at:=data.decode_u16(i+26)/60.
		var changed:=b.start!=launch or b.velocity!=velocity or b.thrown_at!=thrown_at or b.mode!=data[i+25] or b.flight_time()<=0.
		b.start = launch
		b.velocity = velocity
		b.owner = data[i+24]
		b.mode = data[i+25]
		b.thrown_at = thrown_at
		b.reflected_at = thrown_at if b.mode>=2 else -1.
		b.age = data.decode_u16(i+28)/60.
		if changed:
			b.rebuild()
		i += BOMB_BYTES
	while game.clouds.size() < cloud_count:
		game.clouds.append(Game.Cloud.new())
	game.clouds.resize(cloud_count)
	for c in game.clouds:
		c.p = _vector(data, i)
		c.owner = data[i+12]
		c.airborne = bool(data[i+13])
		c.pulse = data.decode_half(i+14)
		c.left = data.decode_float(i+16)
		i += CLOUD_BYTES

static func addresses() -> String:
	var ips := PackedStringArray()
	for s in IP.get_local_addresses():
		if s.begins_with("192.168.") or s.begins_with("10.") or (s.begins_with("172.") and int(s.get_slice(".", 1)) in range(16, 32)):
			ips.append(s)
	return "127.0.0.1" if ips.is_empty() else "   /   ".join(ips.slice(0, 3))


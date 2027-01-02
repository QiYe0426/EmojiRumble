extends Node
## LAN (ENet) and Internet (WSS) share the same host simulation and snapshots.
## Peer IDs own seats. Each seat chooses its fighter independently of the others.
const Game = preload("res://scripts/sim/match.gd")
const HexTournament = preload("res://scripts/sim/hex_tournament.gd")
const HeroRegistry = preload("res://scripts/sim/heroes/hero_registry.gd")
const Online = preload("res://scripts/net/online.gd")
const Protocol = preload("res://scripts/net/protocol.gd")
const Codec = preload("res://scripts/net/snapshot_codec.gd")
const PORT := 28426
const SINGLE := 0
const HOST := 1
const GUEST := 2
const STATE_VERSION := Protocol.VERSION
const HEADER_BYTES := Codec.HEADER_BYTES
const SWEEP_CUE := Codec.SWEEP_CUE
const ACTIONS := (Game.JUMP | Game.DASH | Game.DOWN | Game.UP | Game.USE |
	Game.SKILL | Game.SKILL_UP | Game.THROW_BTN | Game.DIVE | Game.CANCEL)
const GRAB_MASK := Game.NO_GRAB | Game.MANUAL_GRAB
# Tags always accompany SKILL_UP. Standalone point actions use the same
# reliable sequence, carrying x/z in the movement fields for one message.
const POINT_TORNADO := 0x1000
const POINT_STEP := 0x2000
const POINT_UPPER := 0x3000
const POINT_ACTIONS := [POINT_TORNADO,POINT_STEP,POINT_UPPER]
const ICE_FRAME_BITS := 0xf120
# The LAN transport must also deliver one-shot item gestures between snapshots.
const ORDERED_CUES := [Game.WINDUP, Game.SPECIAL, Game.FROST_FAN, Game.PIERCE,
	Game.SKILL_RESULT, Game.KNOCKOUT, Game.MILESTONE, Game.TAKE, Game.USE_ITEM, Game.BOOM]
const FACING_CUES := [Game.SWING, Game.SPECIAL, Game.FROST_FAN,
	Game.THROW, Game.SLAM, Game.REFLECT, Game.LUNGE, Game.WINDUP, Game.PIERCE,
	Game.ICE_GRAB, Game.ICE_THROW, Game.ICE_FORM]
var mode := SINGLE
var game_mode := Game.Mode.CLASSIC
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
var tournament := HexTournament.new()
var hex_stage := HexTournament.Stage.IDLE
var hex_round := 0
var hex_stage_left := 0.0
var hex_confirmed_mask := 0
var hex_human_mask := 0
var hex_arena_masks := PackedInt32Array([0, 0])
var hex_last_winners := PackedInt32Array([-1, -1])
var hex_live_winners := PackedInt32Array([-1, -1])
var hex_bonus_points := PackedInt32Array([0, 0, 0, 0, 0, 0])
var hex_my_picked := PackedInt32Array()
var hex_my_offer := PackedInt32Array()
var hex_viewed_arena := -1
var _local_slot := 0
var _peer_viewed_arena := {}
var _host_frame := 0
var last_seen := {}
var updates := 0
var waiting := 0.0
var round_id := 0
var _sweep_id := 0
var _snapshot_sweep_id := 0
var _action_sequence := 0
var _last_sent_move := Vector2.ZERO
var _last_sent_grab := 0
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
signal hex_state_updated
signal arena_switched(new_arena: int, spectating: bool)

func _init() -> void:
	tournament.arena_effect.connect(_on_tournament_effect)
	tournament.state_changed.connect(_on_tournament_state_changed)
	tournament.fight_started.connect(_on_tournament_fight_started)

func is_hextech() -> bool:
	return game_mode == Game.Mode.HEXTECH

func _reset_hex_client() -> void:
	hex_stage = HexTournament.Stage.IDLE
	hex_round = 0
	hex_stage_left = 0.0
	hex_confirmed_mask = 0
	hex_human_mask = 0
	hex_arena_masks = PackedInt32Array([0, 0])
	hex_last_winners = PackedInt32Array([-1, -1])
	hex_live_winners = PackedInt32Array([-1, -1])
	hex_bonus_points = PackedInt32Array([0, 0, 0, 0, 0, 0])
	hex_my_picked.clear()
	hex_my_offer.clear()
	hex_viewed_arena = -1
	_peer_viewed_arena.clear()
	_host_frame = 0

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
	game_mode = Game.Mode.CLASSIC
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
	tournament.reset_idle()
	_reset_hex_client()
	for slot in Game.COUNT:
		skins[slot] = slot
		names[slot] = ""
	last_seen.clear()
	_accepted_actions.clear()
	_action_sequence = 0
	_last_sent_move = Vector2.ZERO
	_last_sent_grab = 0
	_state_burst.clear()
	if multiplayer != null:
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

func attach_relay(relay: Online) -> void:
	_relay = relay

func receive_frame(data: PackedByteArray) -> void:
	_receive_frame(data)

func peer_left(id: int) -> void:
	_peer_left(id)

func send_roster() -> void:
	_send_roster()

func step_host_timeouts(dt: float) -> void:
	_process(dt)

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
		if is_hextech() and tournament.is_active():
			for key in last_seen:
				if tournament.stage != HexTournament.Stage.FIGHT:
					last_seen[key] = now
					continue
				var slot: int = seats[key]
				var arena_g := tournament.arenas[tournament.arena_for_slot(slot)]
				if arena_g.sweep_left > Game.SWEEP_BANNER or arena_g.winner >= 0:
					last_seen[key] = now
				elif now - int(last_seen[key]) > 500:
					_release_controls(arena_g.players[slot])
		else:
			for key in last_seen:
				# Guests pause their input stream during the shared camera
				# shot. Give them the normal heartbeat window when play resumes.
				if game.sweep_left>Game.SWEEP_BANNER:
					last_seen[key]=now
				elif now - int(last_seen[key]) > 500:
					_release_controls(game.players[seats[key]])

func host(skin: int, bind_ip: String = "*", mode_in: int = Game.Mode.CLASSIC) -> Error:
	close()
	game_mode = mode_in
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
	if not _can_select() or start_pending or mode == SINGLE or connecting or not HeroRegistry.valid_id(skin):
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

func host_online(skin: int, mode_in: int = Game.Mode.CLASSIC) -> Error:
	return _connect_online("", skin, mode_in)

func join_online(number: String, skin: int) -> Error:
	if not Online.valid_code(number):
		return ERR_INVALID_PARAMETER
	return _connect_online(number, skin, Game.Mode.CLASSIC)

func _connect_online(number: String, skin: int, mode_in: int = Game.Mode.CLASSIC) -> Error:
	close()
	game_mode = mode_in
	_relay = Online.new()
	_relay.registered.connect(_registered)
	_relay.received.connect(_receive_frame)
	_relay.failed.connect(_fail)
	var err := _relay.open(number, STATE_VERSION, game.player_count, game_mode)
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
		if op == Online.HELLO and data.size() >= 3 and data.size() <= 27 and HeroRegistry.valid_id(data[2]):
			_admit(sender, data[2],data.slice(3).get_string_from_utf8())
		elif op == Online.CHOICE and data.size()==8:
			_apply_choice(sender, data.decode_u32(2), data[6], data[7])
		elif op == Online.DRAFT_PICK and data.size() == Online.DRAFT_PICK_BYTES:
			_apply_draft_pick(sender, data.decode_u32(2), data[6], data.decode_u16(7))
		elif op == Online.INPUT and data.size() == Online.INPUT_BYTES:
			var grab := data[Protocol.INPUT_GRAB_OFFSET] << 16
			if grab not in [0, Game.NO_GRAB, Game.MANUAL_GRAB]:
				return
			_apply_input(data.decode_u32(2), data.decode_u32(6),
				Vector2(data.decode_float(12), data.decode_float(16)), data.decode_u16(10) | grab,
				Vector2(data.decode_float(20), data.decode_float(24)), data.decode_float(28), sender, data.decode_float(32))
		return
	if mode != GUEST or sender != 1:
		return
	# Only ordinary states in this round are replaceable. Preserve every
	# winner, sweep, draft, roster change, reliable event and round boundary.
	if joined and Protocol.is_droppable_state(data) and data.decode_u32(2) == round_id:
		_state_burst.append(data)
		return
	_flush_states()
	if not joined:
		if op == Online.WELCOME and data.size() == 5:
			connecting = false
			_welcome(data[2], STATE_VERSION, data[3], data[4])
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
		Online.DRAFT_OFFER:
			_receive_hex_state(number, data.slice(6))
		Online.LOADOUT_SYNC:
			_receive_loadouts(number, data.slice(6))
		Online.CUE:
			if data.size() == Online.CUE_BYTES:
				_receive_effect(data, number)
			elif data.size() > 7 and data[6] == SWEEP_CUE:
				_receive_sweep(number, data.slice(6))

func _receive_effect(data: PackedByteArray, number: int) -> void:
	var cue := data[6]
	var who := data[7]
	var victim := data[8] - 1
	var value := data.decode_s16(9)
	var at := Vector3(data.decode_float(11), data.decode_float(15), data.decode_float(19))
	var heading := Vector2(data.decode_float(23), data.decode_float(27))
	var pitch := data.decode_float(31)
	if not is_finite(pitch) or absf(pitch)>Game.MAX_ELEVATION+.0001:
		return
	if cue > Game.MILESTONE or cue in [13,14] or who >= Game.COUNT or victim >= Game.COUNT:
		return
	if not at.is_finite() or at.length_squared() > 65536 or not heading.is_finite() or heading.length_squared() > 1.1:
		return
	if cue in [Game.SPECIAL, Game.WINDUP] and not HeroRegistry.valid_id(value):
		return
	if cue in [Game.FROST_FAN, Game.REFLECT, Game.THROW, Game.SKILL_RESULT] and (value < 0 or value >= Game.COUNT):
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
	var mode_active := int(game.active) | ((game_mode & 1) << 1)
	var payload := PackedByteArray([_human_mask, game.player_count, ready_mask, mode_active,0,0,0,0])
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
		_peer_viewed_arena.erase(id)
		last_seen.erase(id)
		_accepted_actions.erase(id)
		_send_roster()
		if is_hextech() and tournament.is_active():
			tournament.set_human_mask(_human_mask)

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
	if not HeroRegistry.valid_id(skin) or _departing.has(id):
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
				_relay.send(PackedByteArray([id, Online.WELCOME, candidate, capacity, game_mode]))
			else:
				_welcome.rpc_id(id, candidate,STATE_VERSION,capacity,game_mode)
			_send_roster()
			if game.active:
				_send_begin(id)
				if is_hextech() and tournament.is_active():
					tournament.set_human_mask(_human_mask)
					_send_hex_state(id, candidate)
					if tournament.stage in [HexTournament.Stage.FIGHT, HexTournament.Stage.FINISHED]:
						var a_idx := tournament.viewed_arena_for_slot(candidate)
						_peer_viewed_arena[id] = a_idx
						_send_arena_loadouts(id, a_idx)
						if tournament.round_num == 3 and tournament.arenas[0].sweep_left > 0.0 and tournament.arenas[0].sweep != null:
							_send_sweep(id, tournament.arenas[0])
						_send_state_for_game(id, tournament.arenas[a_idx])
				else:
					if game.sweep_left>0. and game.sweep!=null:
						_send_sweep(id)
					_send_state(id)
				if vote_left>0.:
					_send_votes()
			return
	if online:
		_relay.send(PackedByteArray([id, Online.WELCOME, 255, capacity, game_mode]))
	else:
		_welcome.rpc_id(id, 255, STATE_VERSION, capacity, game_mode)

@rpc("authority", "call_remote", "reliable")
func _roster(payload: PackedByteArray) -> void:
	if not joined or payload.size()<9 or payload[1]!=game.player_count or payload[0] >= (1 << game.player_count):
		return
	var number:=payload.decode_u32(4)
	if number<round_id or payload[2] & ~payload[0] or payload[3]>3 or payload[8]>game.player_count:
		return
	var active_flag := bool(payload[3] & 1)
	var next_mode := (payload[3] >> 1) & 1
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
		if i+2 > payload.size() or not HeroRegistry.valid_id(payload[i]):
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
	game_mode = next_mode
	votes_cast &= _human_mask
	votes_change &= _human_mask
	skins = next_skins
	names = next_names
	if online: _occupants=next_occupants
	if not active_flag:
		round_id=number
		if game.active:
			_return_to_lobby()
	apply_roster()

@rpc("authority", "call_remote", "reliable")
func _welcome(slot: int,version:int=0,capacity:int=Game.COUNT,mode_in:int=Game.Mode.CLASSIC) -> void:
	if version!=STATE_VERSION:
		_fail("游戏版本不同，请和房主使用同一版游戏")
		return
	if slot == 255:
		_fail("房间已满，请换一个房间")
		return
	if capacity < 2 or capacity > Game.COUNT or slot < 0 or slot >= capacity or mode_in < 0 or mode_in > Game.Mode.HEXTECH:
		_fail("房间数据异常")
		return
	game.player_count = capacity
	game_mode = mode_in
	_local_slot = slot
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
	tournament.reset_idle()
	_reset_hex_client()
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
		_peer_viewed_arena.clear()
		_host_frame = 0
		if is_hextech():
			game.active = true
			game.winner = -1
			game.sweep = null
			game.sweep_left = 0.0
			_send_roster()
			_send_begin()
			_local_slot = owner_slot if not online else -1
			tournament.start(game.player_count, skins, _human_mask)
		else:
			_send_roster()
			_send_begin()
	elif mode == GUEST:
		apply_roster()


func start_hextech_solo(slot: int, skins_in: PackedByteArray) -> void:
	_reset_choices()
	_reset_hex_client()
	game_mode = Game.Mode.HEXTECH
	_local_slot = slot
	for i in Game.COUNT:
		skins[i] = skins_in[i] if i < skins_in.size() else i
	game.active = true
	game.winner = -1
	game.sweep = null
	game.sweep_left = 0.0
	tournament.start(game.player_count, skins, 1 << slot)


func active_game_for(slot: int) -> Game:
	if is_hextech() and mode != GUEST and tournament.is_active() and tournament.stage in [HexTournament.Stage.FIGHT, HexTournament.Stage.FINISHED]:
		return tournament.viewed_game_for_slot(slot)
	return game


func is_client_spectating(slot: int) -> bool:
	if not is_hextech():
		return false
	if mode != GUEST:
		return tournament.is_spectating(slot)
	if hex_stage != HexTournament.Stage.FIGHT or hex_round >= 3:
		return false
	var own := 1 if (hex_arena_masks[1] & (1 << slot)) else 0
	return hex_live_winners[own] >= 0 and hex_live_winners[1 - own] < 0


func own_arena_winner(slot: int) -> int:
	if not is_hextech():
		return -1
	if mode != GUEST:
		return tournament.arenas[tournament.arena_for_slot(slot)].winner
	var own := 1 if (hex_arena_masks[1] & (1 << slot)) else 0
	return hex_live_winners[own]


func advance_hex_clock(dt: float) -> void:
	if is_hextech() and mode == GUEST and hex_stage in [HexTournament.Stage.DRAFT, HexTournament.Stage.ROUND_BANNER]:
		hex_stage_left = maxf(0.0, hex_stage_left - dt)


func submit_draft_pick(augment_id: int) -> bool:
	if not is_hextech():
		return false
	if mode == SINGLE:
		return tournament.pick_augment(_local_slot, augment_id)
	if mode == HOST and not online:
		return tournament.pick_augment(seats.get(1, owner_slot), augment_id)
	if mode == GUEST and joined and hex_stage == HexTournament.Stage.DRAFT:
		if online:
			_relay.send(Online.draft_pick(round_id, hex_round, augment_id))
		else:
			_draft_pick.rpc_id(1, round_id, hex_round, augment_id)
		return true
	return false


@rpc("any_peer", "call_remote", "reliable")
func _draft_pick(number: int, r_num: int, augment_id: int) -> void:
	_apply_draft_pick(multiplayer.get_remote_sender_id(), number, r_num, augment_id)


func _apply_draft_pick(peer: int, number: int, r_num: int, augment_id: int) -> void:
	if mode != HOST or not is_hextech() or number != round_id or not seats.has(peer):
		return
	if tournament.stage != HexTournament.Stage.DRAFT or tournament.round_num != r_num:
		return
	tournament.pick_augment(int(seats[peer]), augment_id)


func _mirror_tournament_local() -> void:
	if mode == GUEST or (mode == HOST and online):
		return
	var slot := _local_slot
	hex_stage = tournament.stage
	hex_round = tournament.round_num
	hex_stage_left = tournament.stage_left
	hex_confirmed_mask = tournament.confirmed_mask()
	hex_human_mask = tournament.human_mask
	hex_arena_masks = tournament.arena_masks.duplicate()
	hex_last_winners = tournament.last_round_winners.duplicate()
	hex_live_winners = PackedInt32Array([tournament.arenas[0].winner, tournament.arenas[1].winner])
	hex_bonus_points = tournament.bonus_points.duplicate()
	if slot >= 0 and slot < tournament.loadouts.size():
		hex_my_picked = tournament.loadouts[slot].picked.duplicate()
		hex_my_offer = tournament.loadouts[slot].offer.duplicate()
	if tournament.stage in [HexTournament.Stage.FIGHT, HexTournament.Stage.FINISHED]:
		var next_a := tournament.viewed_arena_for_slot(slot)
		if next_a != hex_viewed_arena:
			hex_viewed_arena = next_a
			arena_switched.emit(next_a, tournament.is_spectating(slot))
	else:
		hex_viewed_arena = -1


func _send_hex_state(to: int, viewer_slot: int) -> void:
	var payload := Codec.pack_hex_state(tournament, viewer_slot)
	if online:
		var packet := Online.frame(to, Online.DRAFT_OFFER, round_id, 6)
		packet.append_array(payload)
		_relay.send(packet)
	else:
		_receive_hex_state.rpc_id(to, round_id, payload)


@rpc("authority", "call_remote", "reliable")
func _receive_hex_state(number: int, payload: PackedByteArray) -> void:
	if not joined or number != round_id:
		return
	var parsed := Codec.unpack_hex_state(payload, game.player_count)
	if parsed.is_empty():
		return
	var prev_spectating := is_client_spectating(_local_slot)
	var prev_stage := hex_stage
	hex_stage = parsed.stage
	hex_round = parsed.round_num
	hex_stage_left = parsed.stage_left
	hex_confirmed_mask = parsed.confirmed_mask
	hex_human_mask = parsed.human_mask
	hex_arena_masks = parsed.arena_masks
	hex_last_winners = parsed.last_winners
	hex_live_winners = parsed.live_winners
	hex_bonus_points = parsed.bonus_points
	hex_my_picked = parsed.picked
	hex_my_offer = parsed.offer
	if hex_stage in [HexTournament.Stage.FIGHT, HexTournament.Stage.FINISHED]:
		var own := 1 if (hex_arena_masks[1] & (1 << _local_slot)) else 0
		var spec := is_client_spectating(_local_slot)
		var expected_a := (1 - own) if spec else own
		if prev_stage != hex_stage or spec != prev_spectating or expected_a != hex_viewed_arena:
			hex_viewed_arena = expected_a
			arena_switched.emit(expected_a, spec)
	else:
		hex_viewed_arena = -1
	hex_state_updated.emit()


func _send_arena_loadouts(to: int, arena_idx: int) -> void:
	var mask := tournament.arena_masks[arena_idx] if tournament.stage == HexTournament.Stage.FIGHT else -1
	var payload := Codec.pack_loadouts_from_array(game.player_count, tournament.loadouts, mask)
	if online:
		var packet := Online.frame(to, Online.LOADOUT_SYNC, round_id, 6)
		packet.append_array(payload)
		_relay.send(packet)
	elif to:
		_receive_loadouts.rpc_id(to, round_id, payload)
	else:
		_receive_loadouts.rpc(round_id, payload)


func _on_tournament_state_changed() -> void:
	if tournament.stage == HexTournament.Stage.FINISHED:
		game.winner = tournament.arenas[0].winner
		game.sweep_left = tournament.arenas[0].sweep_left
	_mirror_tournament_local()
	if mode == HOST:
		for peer_id in seats:
			if not online and peer_id == 1:
				continue
			var slot := int(seats[peer_id])
			_send_hex_state(peer_id, slot)
			if tournament.stage == HexTournament.Stage.FIGHT:
				var next_a := tournament.viewed_arena_for_slot(slot)
				if int(_peer_viewed_arena.get(peer_id, -1)) != next_a:
					_peer_viewed_arena[peer_id] = next_a
					_send_arena_loadouts(peer_id, next_a)
					_send_state_for_game(peer_id, tournament.arenas[next_a])
			elif tournament.stage == HexTournament.Stage.FINISHED:
				_send_arena_loadouts(peer_id, 0)
				_send_state_for_game(peer_id, tournament.arenas[0])
	hex_state_updated.emit()


func _on_tournament_fight_started(_r_num: int) -> void:
	_sweep_id = 0
	_peer_viewed_arena.clear()
	_mirror_tournament_local()
	if mode == HOST:
		for peer_id in seats:
			if not online and peer_id == 1:
				continue
			var slot := int(seats[peer_id])
			var a_idx := tournament.viewed_arena_for_slot(slot)
			_peer_viewed_arena[peer_id] = a_idx
			_send_arena_loadouts(peer_id, a_idx)
			_send_state_for_game(peer_id, tournament.arenas[a_idx])


func _on_tournament_effect(arena_idx: int, cue: int, at: Vector3, who: int, value: int, victim: int) -> void:
	var arena_g := tournament.arenas[arena_idx]
	if mode == SINGLE:
		if tournament.viewed_arena_for_slot(_local_slot) == arena_idx:
			effect.emit(cue, at, who, value, victim)
		return
	if mode != HOST:
		return
	if arena_g.ruleset.sweep_enabled and cue == Game.SKILL_RESULT and value == arena_g.active_count() - 1 and arena_g.sweep != null and arena_g.sweep.caster == who:
		_sweep_id += 1
		for peer_id in seats:
			if not online and peer_id == 1:
				continue
			if tournament.viewed_arena_for_slot(int(seats[peer_id])) == arena_idx:
				_send_sweep(peer_id, arena_g)
	var heading := Vector2.ZERO
	var pitch := 0.0
	if (cue in FACING_CUES or cue == Game.RUSH) and who >= 0 and who < arena_g.players.size():
		var f := arena_g.players[who]
		pitch = f.attack_pitch
		var direction := f.dash_dir if cue == Game.RUSH else f.facing
		heading = Vector2(direction.x, direction.z)
	for peer_id in seats:
		var slot := int(seats[peer_id])
		if tournament.viewed_arena_for_slot(slot) != arena_idx:
			continue
		if not online and peer_id == 1:
			effect.emit(cue, at, who, value, victim)
		elif online:
			_relay.send(Online.event(round_id, cue, at, who, value, heading, victim, pitch, peer_id))
		elif cue in ORDERED_CUES:
			_ordered_event.rpc_id(peer_id, round_id, cue, at, who, value, heading, victim, pitch)
		else:
			_cue.rpc_id(peer_id, round_id, cue, at, who, value, heading, victim, pitch)


func step_hextech(dt: float, advance_sweep: bool = true) -> void:
	if not is_hextech() or not tournament.is_active():
		return
	if tournament.stage == HexTournament.Stage.FINISHED:
		game.winner = tournament.arenas[0].winner
		game.sweep_left = tournament.arenas[0].sweep_left
		if game.sweep_left <= 0.0:
			advance_vote(dt)
			if not game.active or not tournament.is_active():
				return
	if mode == HOST and tournament.stage == HexTournament.Stage.FIGHT:
		step_host_timeouts(dt)
	var finished_before := tournament.stage == HexTournament.Stage.FINISHED
	tournament.tick(dt, advance_sweep)
	_mirror_tournament_local()
	if tournament.stage == HexTournament.Stage.FINISHED:
		game.winner = tournament.arenas[0].winner
		game.sweep_left = tournament.arenas[0].sweep_left
	if mode != HOST or not _has_clients():
		return
	_host_frame += 1
	if tournament.stage == HexTournament.Stage.FINISHED and tournament.arenas[0].sweep_left <= 0.0:
		if _host_frame % 12 == 0 or not finished_before:
			broadcast()
	elif tournament.stage in [HexTournament.Stage.FIGHT, HexTournament.Stage.FINISHED]:
		if _host_frame % 2 == 0 or (not finished_before and tournament.stage == HexTournament.Stage.FINISHED):
			broadcast()


@rpc("authority", "call_remote", "reliable")
func _begin(number: int) -> void:
	_reset_choices()
	if is_hextech():
		_reset_hex_client()
	round_id = number
	_sweep_id = 0
	_snapshot_sweep_id = 0
	_action_sequence = 0
	_last_sent_move = Vector2.ZERO
	_last_sent_grab = 0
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
	var grab := buttons & GRAB_MASK
	buttons &= ~GRAB_MASK
	var target_action := buttons in POINT_ACTIONS
	if target_action:
		grab = 0
	else:
		buttons &= ACTIONS
	if buttons & Game.SKILL_UP and ice_clock>=0.:
		buttons |= _ice_tag(ice_clock)
	# A held key must not consume action IDs or turn the 30 Hz heartbeat into
	# a 60 Hz reliable stream. On ENet only the transition requires ordering.
	var grab_changed := not target_action and grab != _last_sent_grab
	var ordered := buttons != 0 or (not online and grab_changed)
	if ordered:
		_action_sequence += 1
	if grab_changed:
		_last_sent_grab = grab
	# A direction change can complete a wall kick shortly after a jump.
	# Flush it immediately on both transports, even on odd simulation ticks.
	var changed := (movement.is_zero_approx() != _last_sent_move.is_zero_approx()
			or movement.distance_squared_to(_last_sent_move) >= .25)
	if not ordered and not grab_changed and not changed and Engine.get_physics_frames() % 2 != 0:
		return
	if not target_action:
		_last_sent_move = movement
	if online:
		_relay.send(Online.input(round_id, _action_sequence, movement, buttons | grab, heading, throw_range, pitch))
	elif ordered:
		_action.rpc_id(1, round_id, _action_sequence, movement, buttons | grab, heading, throw_range, pitch)
	else:
		_move.rpc_id(1, round_id, _action_sequence, movement, heading, throw_range, pitch, grab)

@rpc("any_peer", "call_remote", "reliable", 1)
func _action(number: int, sequence: int, dir: Vector2, buttons: int, look: Vector2, throw_range: float, pitch:float) -> void:
	_apply_input(number, sequence, dir, buttons, look, throw_range, 0, pitch, true)

@rpc("any_peer", "call_remote", "unreliable_ordered", 2)
func _move(number: int, sequence: int, dir: Vector2, look: Vector2, throw_range: float, pitch:float, grab:int) -> void:
	_apply_input(number, sequence, dir, grab & GRAB_MASK, look, throw_range, 0, pitch)

func _restore_ice_sight(f:Game.Fighter,tag:int,ray:Vector3,target_game:Game = null) -> void:
	var g := game if target_game == null else target_game
	# Only the server's own samples on this charge are eligible. A stale
	# tag or inconsistent direction leaves the current cast unchanged.
	var axis:=Vector3.ZERO
	if tag:
		for shot in f.ice_frames:
			var age:=roundi((shot.clock-g.clock)*60.)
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

func _apply_input(number: int, sequence: int, dir: Vector2, buttons: int, look: Vector2, throw_range: float, id: int = 0, pitch:=0., ordered:=false) -> void:
	if not id:
		id = multiplayer.get_remote_sender_id()
	if mode != HOST or not seats.has(id) or number != round_id or not game.active:
		return
	if not dir.is_finite() or not look.is_finite() or not is_finite(throw_range) or not is_finite(pitch) or absf(pitch)>Game.MAX_ELEVATION+.0001:
		return
	if absf(dir.x) > 1.01 or absf(dir.y) > 1.01 or look.length_squared() > 1.02:
		return
	var ice_tag:=buttons & ICE_FRAME_BITS
	var grab := buttons & GRAB_MASK
	if grab == GRAB_MASK:
		return
	buttons &= ~GRAB_MASK
	var target_action:=buttons in POINT_ACTIONS
	if not target_action:
		buttons &= ACTIONS
	var accepted := int(_accepted_actions.get(id, 0))
	if buttons or ordered:
		if sequence <= accepted:
			return
		_accepted_actions[id] = sequence
	elif sequence != accepted:
		return
	last_seen[id] = Time.get_ticks_msec()
	var slot := int(seats[id])
	var target_game: Game = game
	if is_hextech():
		if not tournament.is_active() or tournament.stage != HexTournament.Stage.FIGHT:
			return
		var a_idx := tournament.arena_for_slot(slot)
		target_game = tournament.arenas[a_idx]
		if target_game.winner >= 0:
			return
	if target_action:
		var point:=Vector3(dir.x,0.,dir.y)*Game.Terrain.RADIUS
		if buttons==POINT_TORNADO:
			target_game.place_vortex(slot,point)
		else:
			target_game.ice_step(slot,point,buttons==POINT_UPPER)
		return
	# The two horizontal components are a unit heading even at the poles.
	# Preserve the previous yaw for an exactly vertical, headingless ray.
	var heading:=Vector3(look.x, 0, look.y).normalized()
	if heading.is_zero_approx() and pitch!=0.:
		heading=target_game.players[slot].aim
	var ray:=Game.tilted(heading,clampf(pitch,-Game.MAX_ELEVATION,Game.MAX_ELEVATION))
	var caster:=target_game.players[slot]
	if buttons & Game.SKILL_UP and caster.skin==3 and caster.cast_pending and caster.ice_held:
		_restore_ice_sight(caster,ice_tag,ray,target_game)
	target_game.control(slot, Vector3(dir.x, 0, dir.y), buttons | grab, ray, clampf(throw_range, 3.0, 13.0))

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
		elif cue in ORDERED_CUES:
			_ordered_event.rpc(round_id, cue, at, who, value, heading, victim,pitch)
		else:
			_cue.rpc(round_id, cue, at, who, value, heading, victim,pitch)

# Reliable, before SKILL_RESULT. A complete sweep has up to five contacts.
func _send_sweep(to: int, target_game: Game = null) -> void:
	var g := game if target_game == null else target_game
	var data := Codec.pack_sweep(g, _sweep_id)
	if online:
		var packet := Online.frame(to, Online.CUE, round_id, 6)
		packet.append_array(data)
		_relay.send(packet)
	elif to:
		_receive_sweep.rpc_id(to, round_id, data)
	else:
		_receive_sweep.rpc(round_id, data)

func _pack_sweep() -> PackedByteArray:
	return Codec.pack_sweep(game, _sweep_id)

@rpc("authority", "call_remote", "reliable")
func _receive_sweep(number: int, data: PackedByteArray) -> void:
	if not joined or number != round_id:
		return
	var parsed := Codec.unpack_sweep(data, game.player_count)
	if parsed.is_empty():
		return
	var serial: int = parsed.serial
	if serial <= _sweep_id or serial < _snapshot_sweep_id:
		return
	var remaining: float = parsed.remaining
	if serial == _snapshot_sweep_id:
		remaining = minf(remaining, game.sweep_left)
	_sweep_id = serial
	game.sweep = parsed.shot
	game.sweep_owner = parsed.shot.caster
	game.sweep_left = remaining
	if remaining > 0.0:
		sweep_ready.emit(remaining)

func send_loadouts(to: int = 0) -> void:
	if mode != HOST or not _has_clients():
		return
	var payload := Codec.pack_loadouts(game)
	if online:
		var packet := Online.frame(to, Online.LOADOUT_SYNC, round_id, 6)
		packet.append_array(payload)
		_relay.send(packet)
	elif to:
		_receive_loadouts.rpc_id(to, round_id, payload)
	else:
		_receive_loadouts.rpc(round_id, payload)

@rpc("authority", "call_remote", "reliable")
func _receive_loadouts(number: int, payload: PackedByteArray) -> void:
	if not joined or number != round_id:
		return
	Codec.apply_loadouts(game, payload)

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
	if mode != HOST or not _has_clients():
		return
	if is_hextech() and tournament.is_active():
		if not (tournament.stage in [HexTournament.Stage.FIGHT, HexTournament.Stage.FINISHED]):
			return
		var packed_arenas := {}
		for peer_id in seats:
			if not online and peer_id == 1:
				continue
			var slot := int(seats[peer_id])
			var a_idx := tournament.viewed_arena_for_slot(slot)
			var arena_g := tournament.arenas[a_idx]
			if int(_peer_viewed_arena.get(peer_id, -1)) != a_idx:
				_peer_viewed_arena[peer_id] = a_idx
				_send_arena_loadouts(peer_id, a_idx)
			_sample_ice_frame_for_peer(peer_id, arena_g)
			if not packed_arenas.has(a_idx):
				packed_arenas[a_idx] = Codec.pack_snapshot(arena_g, _sweep_id)
			_deliver_snapshot(peer_id, packed_arenas[a_idx])
		return
	_send_state(0)

func _sample_ice_frame_for_peer(peer_id: int, target_game: Game) -> void:
	if not online and peer_id == 1:
		return
	var slot := int(seats[peer_id])
	if slot < 0 or slot >= target_game.players.size():
		return
	var f := target_game.players[slot]
	if not f.active or f.skin != HeroRegistry.Id.ICE or not f.cast_pending or not f.ice_held:
		return
	if not f.ice_frames.is_empty() and f.ice_frames.back().clock == target_game.clock:
		return
	f.ice_frames.append(target_game.ice_snapshot(f))
	if f.ice_frames.size() > Game.ICE_WINDOW:
		f.ice_frames.pop_front()

func _deliver_snapshot(to: int, data: PackedByteArray) -> void:
	if online:
		var packet := Online.frame(to, Online.STATE, round_id, 6)
		packet.append_array(data)
		_relay.send(packet)
	elif to:
		_state.rpc_id(to, round_id, data)
	else:
		_state.rpc(round_id, data)

func _send_state_for_game(to: int, target_game: Game) -> void:
	if to:
		_sample_ice_frame_for_peer(to, target_game)
	_deliver_snapshot(to, Codec.pack_snapshot(target_game, _sweep_id))

func _send_state(to: int) -> void:
	# Sample after movement, collisions and body separation. Only keep
	# snapshots actually sent to the controller of this cast.
	for id in seats:
		if (to and to!=id) or (not online and id==1): continue
		_sample_ice_frame_for_peer(id, game)
	_deliver_snapshot(to, pack())

func pack() -> PackedByteArray:
	return Codec.pack_snapshot(game, _sweep_id)

static func _valid_snapshot(data: PackedByteArray) -> bool:
	return Codec.validate_snapshot(data)

@rpc("authority", "call_remote", "unreliable_ordered", 4)
func _state(number: int, data: PackedByteArray) -> void:
	if not joined or number != round_id or not game.active:
		return
	var res := Codec.apply_snapshot(game, data, _sweep_id, _snapshot_sweep_id)
	if not res.ok:
		return
	updates += 1
	_snapshot_sweep_id = res.snapshot_sweep_id
	if is_hextech() and res.arena_id != hex_viewed_arena:
		hex_viewed_arena = res.arena_id
		arena_switched.emit(res.arena_id, is_client_spectating(_local_slot))

static func addresses() -> String:
	var ips := PackedStringArray()
	for s in IP.get_local_addresses():
		if s.begins_with("192.168.") or s.begins_with("10.") or (s.begins_with("172.") and int(s.get_slice(".", 1)) in range(16, 32)):
			ips.append(s)
	return "127.0.0.1" if ips.is_empty() else "   /   ".join(ips.slice(0, 3))


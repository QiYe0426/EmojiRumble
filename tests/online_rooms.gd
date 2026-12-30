extends SceneTree
## Run against server/authority.gd with EMOJI_RELAY_URL=ws://127.0.0.1:28428/arena.
## All players connect as clients. No client advances, edits or broadcasts a match.
## Add -- --full-round to wait for the actual match end and test a rematch.
const Room = preload("res://room.gd")
const Game = preload("res://match.gd")
const Online = preload("res://online.gd")
var peers: Array[Room] = []
var errors := {}
var slots := {}
var stage := ""
var sweep_timers := {}
var saw_result := {}

func _initialize() -> void:
	Engine.max_fps = 60
	AudioServer.set_bus_mute(0,true)
	var url := OS.get_environment("EMOJI_RELAY_URL")
	var port := url.trim_prefix("ws://127.0.0.1:").trim_suffix("/arena")
	var loopback := OS.has_feature("editor") and url=="ws://127.0.0.1:%s/arena"%port and port.is_valid_int() and port.to_int()>0 and port.to_int()<=65535
	if not loopback and not "--public-test" in OS.get_cmdline_user_args():
		printerr("Set EMOJI_RELAY_URL to ws://127.0.0.1:28428/arena before running.")
		quit(1)
		return
	_run.call_deferred()

func _run() -> void:
	for i in 9:
		var r := Room.new()
		r.name = "Peer%d" % i
		r.game = Game.new()
		r.game.reset(0)
		r.game.active = false
		set_multiplayer(SceneMultiplayer.new(), NodePath("/root/"+r.name))
		root.add_child(r)
		r.assigned.connect(func(slot: int):
			slots[i] = slot
			r.game.reset(slot)
			r.game.active = false)
		r.started.connect(func(): r.game.reset(slots[i]))
		r.lost.connect(func(reason: String): errors[i] = reason)
		r.sweep_ready.connect(func(remaining: float): sweep_timers[i]=remaining)
		r.effect.connect(func(cue, _at, who, value, _victim):
			if cue==Game.SKILL_RESULT and who==0 and value==5:
				saw_result[i]=sweep_timers.has(i) and r.game.sweep!=null)
		peers.append(r)
	var creator := peers[0]
	peers[8].host_online(0)
	peers[8].close()
	creator.host_online(0)
	if not await _until("creator admitted",func(): return creator.can_start() and slots.get(0)==0): return
	var invite := creator.code
	for i in range(1,6):
		peers[i].join_online(invite,0)
	if not await _until("six unique seats",func():
		for i in 6:
			if not peers[i].joined or peers[i].mode!=Room.GUEST or i not in slots.values(): return false
		return true): return
	# Exercise server-side permission checks even when the UI disables Start.
	# The subsequent profile updates serve as ordered acknowledgments.
	if peers[1].request_start():
		_fail("non-owner started through the client")
		return
	peers[1]._relay.send(Online.frame(1,Online.BEGIN,0,6))
	creator._relay.send(Online.frame(1,Online.BEGIN,12,6))
	for i in 6:
		peers[i].select_fighter(4,"雪狼阿澈")
	if not await _until("six identical nicknames and fighters",func():
		for i in 6:
			for slot in 6:
				if peers[i].skins[slot]!=4 or peers[i].names[slot]!="雪狼阿澈": return false
		return true): return
	for i in 6:
		if peers[i].round_id!=0 or peers[i].is_owner!=(i==0) or peers[i].game.active:
			_fail("invalid BEGIN or leaked owner privilege")
			return
	peers[8].join_online(invite,0)
	if not await _until("seventh player refused",func(): return "已满" in errors.get(8,"")): return
	errors.erase(8)

	# Leave a second lobby open while the first match starts.
	var duel := peers[6]
	var friend := peers[7]
	duel.game.player_count=2
	duel.host_online(5)
	if not await _until("duel opens",func(): return duel.can_start() and slots.get(6)==0): return
	var second := duel.code
	friend.join_online(second,4)
	if not await _until("two-seat room with hero IDs 6 and 5",func():
		return friend.joined and friend.game.player_count==2 and slots.get(7)==1 and friend.skins[0]==5 and friend.skins[1]==4): return
	peers[8].join_online(second,1)
	if not await _until("third player refused",func(): return "已满" in errors.get(8,"")): return
	errors.erase(8)
	if not creator.request_start() or creator.request_start() or creator.game.active:
		_fail("first request must wait for BEGIN and prevent double-clicks")
		return
	if not await _until("six clients receiving server snapshots",func():
		for i in 6:
			var peer := peers[i]
			if peer.round_id!=1 or peer.updates<2 or peer.start_pending: return false
			for f in peer.game.players:
				if not f.active or not f.human or f.skin!=4: return false
		return true): return
	if invite==second or duel.round_id!=0 or friend.updates!=0 or duel.game.active or friend.game.active:
		_fail("round crossed into another room")
		return
	if not _check_snapshot(creator): return
	creator._relay.send(Online.frame(1,Online.BEGIN,0,6))
	creator._relay.send(Online.frame(1,Online.BEGIN,1,6))
	if not await _until("server countdown",func(): return creator.game.clock<Game.DURATION): return
	if creator.round_id!=1 or creator.can_start():
		_fail("duplicate or mid-game restart")
		return

	# Drive five players towards the centre through real INPUT messages.
	# Wait until the first poison pulse before moving the last opponent.
	if not await _until("steer five players to centre",func(): return _gather(range(5))): return
	creator.send_controls(Vector3.ZERO,Game.SKILL,Vector3.FORWARD)
	if not await _until("first four contacts",func(): return creator.game.players[0].cast_hits==4): return
	if not await _until("last player enters the cloud",func(): return _gather([5]) or saw_result.get(0,false)): return
	if not await _until("six clients receive contacts before the result",func():
		for i in 6:
			if not saw_result.get(i,false) or not _same_sweep(creator.game.sweep,peers[i].game.sweep): return false
		return true): return
	var shot := creator.game.sweep
	if shot.hits.size()!=5 or shot.hits.back().time<.39 or shot.hits.back().id!=slots[5]:
		_fail("last poison victim was not recorded separately")
		return
	var free_slot: int = slots[4]
	peers[4].close()
	if not await _until("AI takeover",func(): return not creator.game.players[free_slot].human): return
	peers[8].join_online(invite,4)
	if not await _until("late join during cut",func():
		return peers[8].updates>0 and peers[8].round_id==1 and slots.get(8)==free_slot and peers[8].game.players[free_slot].human): return
	if sweep_timers.get(8,0.)<=0. or sweep_timers[8]>=Game.SWEEP_DURATION or not _same_sweep(shot,peers[8].game.sweep) or saw_result.has(8):
		_fail("late client missed the remaining cut or repeated the result")
		return
	print("Six players: exclusive start, inputs, staggered poison, ordered result, late join and AI takeover OK")

	# Leaving a lobby must transfer start permission and preserve the code.
	duel.close()
	if not await _until("lobby ownership transfer",func(): return friend.can_start() and not friend.game.players[0].human): return
	if not friend.request_start():
		_fail("successor cannot start")
		return
	if not await _until("one player with a bot, clock advances",func():
		return friend.updates>3 and friend.round_id==1 and friend.game.clock<Game.DURATION-.12): return
	for f in friend.game.players:
		if f.active!=(f.id<2) or f.human!=(f.id==1):
			_fail("incorrect active or bot seats after departure")
			return
	duel.join_online(second,1)
	if not await _until("original creator returns as ordinary client",func():
		return duel.joined and duel.round_id==1 and duel.updates>0 and friend.game.players[0].human): return
	if duel.is_owner or not friend.is_owner or slots[6]!=0 or duel.game.player_count!=2 or duel.game.sweep!=null:
		_fail("reusing transport ID 1 stole ownership or received the other match")
		return
	# Run both R presses through the real client and authority, with a view
	# so close to vertical that the original horizontal threshold lost yaw.
	var heading:=Vector3(.6,0.,-.8)
	var pitch:=deg_to_rad(89.99)
	for press in 2:
		duel.send_controls(Vector3.LEFT,Game.SKILL|Game.SKILL_UP,Game.tilted(heading,pitch))
		if not await _until("stealth stage %d"%(press+1),func():
			for peer in [duel,friend]:
				var hero:Game.Fighter=peer.game.players[0]
				if hero.skin!=1 or not hero.facing.is_equal_approx(heading) or absf(hero.attack_pitch-pitch)>.00005:
					return false
				if press==0 and (hero.stealth<=0. or hero.skill_cd>0.): return false
				if press==1 and (hero.stealth>0. or hero.skill_cd<=0.): return false
			return true): return
		pitch=-pitch
	print("Two-stage stealth, vertical aim and shared cooldown OK")
	# Also transfer ownership in a live six-player match.
	var updates := peers[1].updates
	creator.close()
	var survivors := [1,2,3,5,8]
	if not await _until("creator exit preserves live match",func():
		var owners := 0
		for index in survivors:
			var r := peers[index]
			if not r.joined or r.mode!=Room.GUEST or r.round_id!=1 or r.game.players[0].human: return false
			if r.is_owner: owners+=1
		return owners==1 and peers[1].updates>updates+2): return
	for index in survivors: peers[index].close()
	if not await _until("independent duel keeps running",func(): return duel.updates>5): return
	peers[4].join_online(invite,0)
	if not await _until("empty room expires",func(): return "不存在" in errors.get(4,"")): return
	errors.erase(4)
	if "--full-round" in OS.get_cmdline_user_args():
		if not await _until("server declares winner",func():
			# Idle players still send regular steering updates during a match.
			friend.send_controls(Vector3.ZERO,0)
			duel.send_controls(Vector3.ZERO,0)
			return friend.game.winner>=0 and duel.game.winner>=0,150000): return
		duel.select_fighter(2,"红队")
		friend.select_fighter(3,"蓝队")
		if not await _until("both players reselect without replacing the result",func():
			for peer in [duel,friend]:
				if peer.skins[0]!=2 or peer.skins[1]!=3 or peer.game.players[0].skin!=1 or peer.game.players[1].skin!=4:
					return false
			return true): return
		if duel.game.winner!=friend.game.winner or duel.request_start() or not friend.request_start():
			_fail("winner mismatch or invalid restart permission")
			return
		if not await _until("round two",func():
			for peer in [duel,friend]:
				if peer.round_id!=2 or peer.game.winner>=0 or peer.game.players[0].skin!=2 or peer.game.players[1].skin!=3:
					return false
			return duel.game.countdown<1.25): return
		print("Full match ended and new owner started a rematch OK")
	for peer in peers: peer.close()
	if not errors.is_empty():
		_fail("unexpected disconnect")
		return
	print("Online rooms OK: cancellation, capacity, isolation, snapshots, new owner in lobby and game, AI, rejoin and expiry")
	quit()

func _check_snapshot(peer: Room) -> bool:
	var data := peer.pack()
	var old := peer.updates
	peer._state(0,data)
	data[8]=255
	peer._state(1,data)
	data[8]=0
	data.encode_float(Room.HEADER_BYTES,NAN)
	peer._state(1,data)
	if peer.updates!=old:
		_fail("stale or malformed state accepted")
		return false
	return true

func _gather(indices: Array) -> bool:
	var done := true
	for i in indices:
		var peer := peers[i]
		var position := Game.flat(peer.game.players[slots[i]].p)
		var move := Vector3.ZERO if position.length()<1.4 else -position.normalized()
		peer.send_controls(move,0,move)
		if not move.is_zero_approx(): done=false
	return done

func _same_sweep(a: Game.Sweep, b: Game.Sweep) -> bool:
	if b==null or a.caster!=b.caster or a.skin!=b.skin or a.origin!=b.origin or a.facing!=b.facing:
		return false
	if a.hand!=b.hand or a.power!=b.power or a.airborne!=b.airborne or a.hits.size()!=b.hits.size():
		return false
	for i in a.hits.size():
		var x:=a.hits[i]
		var y:=b.hits[i]
		if x.id!=y.id or x.at!=y.at or x.facing!=y.facing or x.source!=y.source or x.dir!=y.dir:
			return false
		if x.stuck_in_ice!=y.stuck_in_ice or x.ice_dir!=y.ice_dir:
			return false
		if x.frozen!=y.frozen or x.core!=y.core or x.armored!=y.armored or x.velocity!=y.velocity or not is_equal_approx(x.time,y.time):
			return false
	return true

func _until(label: String, condition: Callable, timeout_ms:=12000) -> bool:
	stage = label
	var deadline := Time.get_ticks_msec()+timeout_ms
	while not condition.call():
		if Time.get_ticks_msec() > deadline:
			_fail("timeout")
			return false
		await process_frame
	return true

func _fail(reason: String) -> void:
	printerr("Online rooms ",stage," failed: ",reason," ",errors," ",slots)
	for peer in peers: peer.close()
	quit(1)

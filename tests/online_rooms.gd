extends SceneTree
## Real WebSocket room lifecycle. Each connection has an independent Godot API.
const Room = preload("res://room.gd")
const Game = preload("res://match.gd")
var peers: Array[Room] = []
var errors := {}
var skins := {}
var stage := ""
var deadline := 0
var sweep_timers := {}
var saw_result := {}

func _initialize() -> void:
	Engine.max_fps = 90
	if not "--public-test" in OS.get_cmdline_user_args() and (not OS.has_feature("editor") or OS.get_environment("EMOJI_RELAY_URL") != "ws://127.0.0.1:28427/room"):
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
		r.sweep_ready.connect(func(remaining: float): sweep_timers[i]=remaining)
		r.effect.connect(func(cue, _at, who, value, _victim):
			if cue==Game.SKILL_RESULT and who==0 and value==5:
				saw_result[i]=sweep_timers.has(i) and r.game.sweep!=null)
		peers.append(r)
	var host := peers[0]
	host.game.effect.connect(host.send_effect)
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
	# Move the caster and first victims before the fifth opponent enters the
	# cloud. The latest state alone cannot reconstruct this scene.
	_poison_sweep(host.game)
	var shot := host.game.sweep
	if shot==null or shot.hits.size()!=5 or shot.hits.back().time<.39:
		_fail("fixture did not trigger delayed sweep")
		return
	if not shot.hits[2].stuck_in_ice or shot.hits[2].ice_dir!=Vector3(.6,0.,-.8):
		_fail("first pulse lost the original ice pose")
		return
	host.broadcast()
	if not await _until("five guests receive real staggered contacts before the result", func():
		for i in range(1,6):
			if not saw_result.get(i,false) or not _same_sweep(shot,peers[i].game.sweep): return false
		return true): return
	host.game.sweep_left=.75
	var free_skin: int = skins[4]
	peers[4].close()
	if not await _until("AI takeover", func(): return not host.game.players[free_skin].human): return
	errors.erase(6)
	peers[6].join_online(invite,0)
	if not await _until("late join", func():
		return peers[6].updates>0 and peers[6].round_id==1 and skins[6]==free_skin): return
	if sweep_timers.get(6,0.)!=.75 or not _same_sweep(shot,peers[6].game.sweep) or saw_result.has(6):
		_fail("late guest missed the remaining cut or repeated the old result")
		return
	host.game.reset(0)
	host.begin()
	host.broadcast()
	if not await _until("rematch", func(): return peers[6].round_id==2 and peers[6].updates>=2): return
	if peers[6].game.sweep!=null or peers[6].game.sweep_left!=0.:
		_fail("old cut survived round change")
		return
	host.close()
	if not await _until("host quit", func():
		for i in [1,2,3,5,6]:
			if "房主" not in errors.get(i,""): return false
		return true): return
	peers[4].join_online(invite,0)
	if not await _until("expired invitation", func(): return "不存在" in errors.get(4,"")): return
	for peer in peers:
		peer.close()
	errors.clear()
	skins.clear()
	host.game.player_count=2
	host.host_online(5)
	if not await _until("two-seat host",func(): return skins.has(0)): return
	peers[1].join_online(host.code,4)
	if not await _until("two seats with high hero IDs",func():
		return peers[1].joined and peers[1].game.player_count==2 and peers[1].skins[0]==5 and peers[1].skins[1]==4): return
	peers[2].join_online(host.code,1)
	if not await _until("third player refused",func():return "已满" in errors.get(2,"")): return
	var previous:=peers[1].updates
	host.game.reset(0)
	host.begin()
	host.game.players[1].hp=312
	host.broadcast()
	if not await _until("duel snapshot with only two active fighters",func():
		if peers[1].updates<=previous or peers[1].game.players[1].hp!=312: return false
		for f in peers[1].game.players:
			if f.active!=(f.id<2) or f.human!=(f.id<2): return false
		return true): return
	# The casting seat can be the guest. Reuse that same client after a
	# disconnect while the camera is still travelling between actors.
	var guest_caster:=host.game.players[1]
	guest_caster.p=Vector3.ZERO
	host.game.players[0].p=Vector3(1.55,0.,.1)
	host.game.players[0].shield=0.
	host.game._release_skill(guest_caster)
	host.game._poison(1./60.)
	if host.game.sweep==null or host.game.sweep.caster!=1 or host.game.sweep.skin!=4:
		_fail("guest cast did not reach the other active player")
		return
	if not await _until("guest's own duel contact",func():
		return _same_sweep(host.game.sweep,peers[1].game.sweep)): return
	peers[1].close()
	if not await _until("duel guest disconnects",func(): return host.seats.size()==1): return
	sweep_timers.erase(1)
	host.game.sweep_left=1.25
	peers[1].join_online(host.code,4)
	if not await _until("same guest rejoins during camera move",func():
		return sweep_timers.get(1,0.)==1.25 and _same_sweep(host.game.sweep,peers[1].game.sweep)): return
	peers[1].close()
	host.close()
	print("Two-seat room: hero 6 and 5, capacity limit and 312% snapshot OK")
	print("Sweep: five staggered contacts before result, late join at 0.75, rematch, duel guest reconnect at 1.25")
	print("Online rooms OK: cancel, six unique seats with identical names and fighters, full, invalid snapshots, disconnect, mid-match join, rematch, host quit, code expiry")
	quit()

func _poison_sweep(game: Game) -> void:
	var caster := game.players[0]
	caster.p=Vector3(-.95,1.15,.65)
	caster.grounded=false
	caster.hand=-1
	caster.power=.875
	for f in game.players:
		f.p=caster.p+Vector3(.4*f.id,.13*f.id,-.32*f.id)
		f.shield=0.
		f.v=Vector3(f.id*1.25,-f.id*.21,2.)
	game.players[2].cast_pending=true
	var ice:=game.players[3]
	ice.frozen=1.2
	Game._reaction(ice,3,Vector3(.6,0.,-.8))
	game.players[5].p=Vector3(12.,0.,3.)
	game._release_skill(caster)
	game._poison(1./60.)
	# By the report, the live ice block is gone. Peers need its recorded
	# force direction to reconstruct the actual first pulse.
	game._break_ice(ice)
	for f in game.players:
		f.p+=Vector3.RIGHT*8.
	game.players[5].p=Vector3(-.62,.15,1.4)
	for tick in 24:
		game._poison(1./60.)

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

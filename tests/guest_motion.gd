extends SceneTree
## Deterministic input and snapshot timing. No sockets, desktop input or sleeps.
const Game = preload("res://match.gd")
const Room = preload("res://room.gd")
const DT := 1. / 60.
const GUEST := 1
const ORIGIN := Vector3(-2.,0.,0.)
var host := Room.new()
var world
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok:bool, label:String) -> void:
	checks+=1
	if not ok:
		failures+=1
		if failures<15: printerr("FAIL ",label)

func _key(key:Key,down:bool) -> void:
	var event:=InputEventKey.new()
	event.keycode=key
	event.physical_keycode=key
	event.pressed=down
	root.push_input(event,true)

func _deliver(data:PackedByteArray) -> void:
	var updates:int=world.room.updates
	world.room._state(host.round_id,data)
	check(world.room.updates==updates+1,"snapshot accepted")

func _setup(origin:=ORIGIN,runner:=GUEST) -> void:
	world.room.close()
	world.controls.reset()
	world.me=GUEST
	world.player_count=2
	world.activate("play")
	host.game=Game.new()
	host.game.player_count=2
	host.game.reset(0)
	host.mode=Room.HOST
	host.round_id=1
	host.game.countdown=0.
	host.game.clock=100.
	for f in host.game.players:
		if not f.active: continue
		f.human=true
		f.shield=0.
		f.p=origin if f.id==runner else Vector3(0.,0.,-5.)
		f.p.y=Game.level(f.p)
		f.previous_p=f.p
		f.grounded=true
		f.facing=Vector3.RIGHT
		f.aim=f.facing
		world.avatars[f.id].position=f.p
	for d in host.game.drops: d.delay=100.
	world.room.mode=Room.GUEST
	world.room.joined=true
	world.room.round_id=host.round_id
	world.room.online=true
	# An unopened relay discards sends. We advance the host independently.
	world.room._relay=Room.Online.new()
	_deliver(host.pack())
	world._waiting_peer_frame=-1
	world.yaw=0.
	world._update_world(0.)
	for i in 4:
		if i%2==0: _deliver(host.pack())
		_frame()

func _frame() -> void:
	world._physics_process(DT)
	world._update_world(DT)

func _walk() -> void:
	_setup()
	var actor:Node3D=world.avatars[GUEST]
	var guest:Game.Fighter=world.game.players[GUEST]
	var start:=guest.p
	_key(KEY_D,true)
	var peak:=0.
	var previous:=start
	for i in 42:
		_frame()
		if i==1:
			check(actor.position.x>start.x+.005,"motion visible before the host replies")
		check(guest.p==start and guest.v==Vector3.ZERO,"visual lead never modifies host state")
		peak=maxf(peak,actor.position.distance_to(start))
		if i>35: check(actor.position.distance_to(previous)<.005,"stale snapshot cannot sustain movement")
		previous=actor.position
	check(peak<1.5,"bounded lead without fresh snapshots")
	_key(KEY_D,false)
	for i in 24:
		if i%2==0: _deliver(host.pack())
		_frame()
	check(actor.position.distance_to(start)<.03,"stopped input settles on the server position")

func _walk_echo(lag:int,turn:bool,delivery_ticks:=1) -> void:
	_setup()
	var actor:Node3D=world.avatars[GUEST]
	var guest:Game.Fighter=world.game.players[GUEST]
	var source:Game.Fighter=host.game.players[GUEST]
	# The same delay applies in both directions. Pack in the starting
	# stance until the input arrives, then send every other host tick.
	var queue:Array[PackedByteArray]=[]
	var next_delivery:=lag
	var first:=-1
	var reversal:=0.
	var furthest:=-INF
	var backslide:=0.
	var turn_at:=-1
	var leftmost:=INF
	var rebound:=0.
	_key(KEY_D,true)
	for i in 96:
		if i==30:
			_key(KEY_D,false)
			if turn: _key(KEY_A,true)
		if turn and i==55: _key(KEY_A,false)
		if i==lag: host.game.control(GUEST,Vector3.RIGHT,0,Vector3.RIGHT)
		if i==30+lag: host.game.control(GUEST,Vector3.LEFT if turn else Vector3.ZERO,0,Vector3.RIGHT)
		if turn and i==55+lag: host.game.control(GUEST,Vector3.ZERO,0,Vector3.RIGHT)
		host.game.tick(DT)
		if i%2==0: queue.append(host.pack())
		if i%delivery_ticks==0:
			while next_delivery<=i:
				_deliver(queue.pop_front())
				next_delivery+=2
		var previous:=actor.position.x
		_frame()
		if first<0 and actor.position.x>ORIGIN.x+.005: first=i
		if i<lag*2: check(guest.p.x==ORIGIN.x,"waiting for the first moving snapshot")
		if i<30:
			reversal=maxf(reversal,previous-actor.position.x)
		elif not turn:
			furthest=maxf(furthest,maxf(previous,actor.position.x))
			backslide=maxf(backslide,furthest-actor.position.x)
		elif i<55:
			if turn_at<0 and previous-actor.position.x>.005: turn_at=i-30
			if turn_at>=0:
				leftmost=minf(leftmost,actor.position.x)
				rebound=maxf(rebound,actor.position.x-leftmost)
	var label:="%d ms round trip"%roundi(lag*DT*2000.)
	if delivery_ticks>1:
		label+=", %d ms batches"%roundi(delivery_ticks*DT*1000.)
	print(label,", first frame ",first,", backward after stop ",snappedf(backslide,.001)," m, turn frame ",turn_at,", rebound ",snappedf(rebound,.001)," m")
	check(first>=0 and first<2,"stale snapshots do not delay start "+label)
	check(reversal<.04,"stationary echoes cannot pull a walking guest backwards "+label)
	# One 60 Hz stride is about 16 cm. Replaying already confirmed input
	# previously made a stopping guest slide backwards by up to 66 cm.
	if turn:
		check(turn_at>=0 and turn_at<=8,"turn before waiting for the delayed response "+label)
		check(rebound<.17,"old movement does not undo a turn "+label)
	else:
		check(backslide<.17,"braking does not rewind the walk "+label)
	check(actor.position.distance_to(source.p)<.04,"walking guest settles after release")

func _running_action(lag:int,key:Key,buttons:int) -> void:
	# Run in a straight line into a jab without a target, a dash, or
	# a stationary ice cast. None of these should rewind the camera.
	_setup(Vector3(-5.,0.,0.))
	host.game.set_skin(GUEST,3)
	world.game.set_skin(GUEST,3)
	world.yaw=PI*.5
	var source:Game.Fighter=host.game.players[GUEST]
	var guest:Game.Fighter=world.game.players[GUEST]
	var actor:Node3D=world.avatars[GUEST]
	var queue:Array[PackedByteArray]=[]
	var confirmed:=false
	var peak:=actor.position.x
	world._update_camera(0.)
	var camera_peak:float=world._camera_anchor.x
	var rewind:=0.
	_key(KEY_W,true)
	for i in 80:
		if i==30:
			_key(key,true)
			_key(key,false)
		if i==lag or i==30+lag:
			host.game.control(GUEST,Vector3.RIGHT,buttons if i==30+lag else 0,Vector3.RIGHT)
		host.game.tick(DT)
		if i%2==0: queue.append(host.pack())
		if i>=lag and (i-lag)%2==0: _deliver(queue.pop_front())
		_frame()
		world._update_camera(DT)
		if guest.punch_pending or guest.cast>0. or guest.dash>0.: confirmed=true
		peak=maxf(peak,actor.position.x)
		camera_peak=maxf(camera_peak,world._camera_anchor.x)
		rewind=maxf(rewind,maxf(peak-actor.position.x,camera_peak-world._camera_anchor.x))
	_key(KEY_W,false)
	var label:="%d ticks, key %s"%[lag,OS.get_keycode_string(key)]
	check(confirmed and source.p.x>-2. and source.strike_lock<0,"running action confirmed "+label)
	check(rewind<.05,"no backwards camera or player step on action "+label)

func _blocked() -> void:
	var box:AABB=Game.Cover.Forts.BLOCKS[0]
	var limit:=box.position.x-Game.Cover.BODY_RADIUS
	_setup(Vector3(limit-.08,0.,box.get_center().z))
	_key(KEY_D,true)
	for i in 16:
		_frame()
		check(world.avatars[GUEST].position.x<=limit+.001,"walking preview respects the crate")
	_key(KEY_D,false)
	_setup()
	var source:Game.Fighter=host.game.players[GUEST]
	source.frozen=1.
	_deliver(host.pack())
	_key(KEY_D,true)
	for i in 10:
		_frame()
		check(world.avatars[GUEST].position.distance_to(source.p)<.001,"frozen guest cannot walk")
	_key(KEY_D,false)
	source.frozen=0.
	source.dead=.2
	_deliver(host.pack())
	_frame()
	source.dead=0.
	source.shield=1.
	source.p=Vector3(4.,0.,0.)
	source.p.y=Game.level(source.p)
	_deliver(host.pack())
	_frame()
	check(world.avatars[GUEST].position.distance_to(source.p)<.001,"respawn is not smoothed across the arena")

func _burst(runner:int,gap:int) -> void:
	_setup(ORIGIN,runner)
	var runner_view:Node3D=world.avatars[runner]
	var source:Game.Fighter=host.game.players[runner]
	var queue:Array[PackedByteArray]=[]
	var next_delivery:=3
	var peak:=0.
	var before:=runner_view.position
	# Three ticks in each direction. On the return path the ordered stream
	# holds all snapshots at the start of the dash, then delivers one burst.
	if runner==GUEST:
		_key(KEY_D,true)
		_key(KEY_K,true)
		_key(KEY_K,false)
	for i in 68:
		if i==3: host.game.control(runner,Vector3.RIGHT,Game.DASH,Vector3.RIGHT)
		if i==21: host.game.control(runner,Vector3.ZERO,0,Vector3.RIGHT)
		if i==18 and runner==GUEST: _key(KEY_D,false)
		host.game.tick(DT)
		if i%2==0: queue.append(host.pack())
		if i<7 or i>=7+gap:
			while next_delivery<=i:
				_deliver(queue.pop_front())
				next_delivery+=2
		_frame()
		peak=maxf(peak,before.distance_to(runner_view.position))
		before=runner_view.position
	var label:="seat %d, %d ms backlog"%[runner,roundi(gap*DT*1000.)]
	print(label," peak step ",snappedf(peak,.001)," m")
	check(source.p.x-ORIGIN.x>3.5,"actual dash occurred "+label)
	check(peak<=.65,"bounded catch-up "+label)
	check(before.distance_to(source.p)<.04,"catch-up converges "+label)

func _run() -> void:
	quit(2)
	world=load("res://main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.set_physics_process(false)
	world.audio.muted=true
	world.nickname="Guest"
	check(world._automated and AudioServer.is_bus_mute(0),"silent automated guest")
	_walk()
	for lag in [0,1,2,3]:
		_walk_echo(lag,false)
	_walk_echo(6,true)
	for lag in [3,6]:
		_running_action(lag,KEY_J,Game.DOWN|Game.UP)
		_running_action(lag,KEY_K,Game.DASH)
		_running_action(lag,KEY_R,Game.SKILL)
	# A congested stream can hide the first six acceleration steps.
	_walk_echo(3,false,6)
	_blocked()
	for runner in [GUEST,0]:
		for gap in [0,8,12]:
			_burst(runner,gap)
	world.free()
	host.free()
	print("Guest movement: ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)

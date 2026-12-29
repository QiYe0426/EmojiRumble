extends SceneTree
## No network or real inputs. Deliver complete WebSocket bursts to the
## room's ordinary signal handler and observe the parent node's tick order.
const Room=preload("res://room.gd")
const Game=preload("res://match.gd")
const Online=preload("res://online.gd")
const DT:=1./60.
var errors:=0
var checks:=0

class Link extends Online:
	var incoming:Array[PackedByteArray]=[]
	var sent:Array[PackedByteArray]=[]
	var physics_at:=-1
	var render_at:=-1

	func send(packet:PackedByteArray) -> void:
		sent.append(packet)

	func poll() -> void:
		if Engine.is_in_physics_frame(): physics_at=Engine.get_physics_frames()
		else: render_at=Engine.get_process_frames()
		for frame in incoming: received.emit(frame)
		incoming.clear()

class Parent extends Node:
	var link:=Link.new()
	var ticks:=0
	var draws:=0
	var missed_tick:=false
	var missed_draw:=false

	func _physics_process(_dt:float) -> void:
		ticks+=1
		if link.physics_at!=Engine.get_physics_frames(): missed_tick=true

	func _process(_dt:float) -> void:
		draws+=1
		if link.render_at!=Engine.get_process_frames(): missed_draw=true

func _initialize() -> void:
	_run.call_deferred()

func check(ok:bool,label:String) -> void:
	checks+=1
	if not ok:
		errors+=1
		printerr("FAIL ",label)

func _peer(link:Link) -> Room:
	var r:=Room.new()
	r.game=Game.new()
	r.game.player_count=2
	r.game.reset(1)
	r.mode=Room.GUEST
	r.online=true
	r._relay=link
	r.joined=true
	r._begin(1)
	link.received.connect(r._receive_frame)
	return r

func _run() -> void:
	AudioServer.set_bus_mute(0,true)
	_bursts()
	var parent:=Parent.new()
	var guest:=_peer(parent.link)
	parent.add_child(guest)
	root.add_child(parent)
	while Engine.get_physics_frames()%2==0:
		await physics_frame
	var packets:=parent.link.sent
	for dir:Vector3 in [Vector3.FORWARD,Vector3(1,0,-1).normalized(),Vector3.LEFT,Vector3.ZERO]:
		var size:=packets.size()
		guest.send_controls(dir,0)
		check(packets.size()==size+1,"send direction change now on odd tick "+str(dir))
		guest.send_controls(dir,0)
		check(packets.size()==size+1,"avoid extra idle packet")
		await physics_frame
		guest.send_controls(dir,0)
		check(packets.size()==size+2,"keep 30 Hz heartbeat")
		await physics_frame
	guest.send_controls(Vector3.FORWARD,Game.DOWN)
	var seq:int=packets.back().decode_u32(6)
	var start:=packets.size()
	for n in 20:
		await physics_frame
		var move:=Vector3.FORWARD.rotated(Vector3.UP,n*.04)
		guest.send_controls(move,0,move)
	check(packets.size()==start+10,"small aim changes keep 30 Hz cadence")
	guest.send_controls(Vector3.FORWARD,Game.UP)
	check(packets.back().decode_u32(6)==seq+1 and packets.back().decode_u16(10)==Game.UP,"movement never consumes action ids")
	guest._begin(2)
	var old:=packets.size()
	guest.send_controls(Vector3.FORWARD,0)
	check(packets.size()==old+1 and packets.back().decode_u32(6)==0,"new round starts from rest")
	guest.send_controls(Vector3.ZERO,0)
	var idle:=packets.size()
	guest.send_controls(Vector3.RIGHT*.2,0)
	guest.send_controls(Vector3.ZERO,0)
	check(packets.size()==idle+2,"small starts and stops are immediate too")
	check(parent.ticks>=20 and not parent.missed_tick,"network available before host physics")
	check(parent.draws>0 and not parent.missed_draw,"network available before guest rendering")
	parent.free()
	print("Relay timing: ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)

func _state(host:Room,clock:int,round_id:=1) -> PackedByteArray:
	host.game.clock=clock
	var frame:=Online.frame(1,Online.STATE,round_id,6)
	frame.append_array(host.pack())
	return frame

func _bursts() -> void:
	var link:=Link.new()
	var guest:=_peer(link)
	var host:=Room.new()
	host.game=Game.new()
	host.game.player_count=2
	host.game.reset(0)
	var observed:=[]
	guest.effect.connect(func(_cue,_p,_who,_v,_victim): observed.append(int(guest.game.clock)))
	for i in 12:
		link.incoming.append(_state(host,110-i))
	var cue:=Online.event(1,Game.SWING,Vector3.ZERO,0,0,Vector2.RIGHT,1)
	cue[0]=1
	link.incoming.append(cue)
	for i in 5:
		link.incoming.append(_state(host,98-i))
	var bad:=_state(host,93)
	bad.encode_float(6+Room.HEADER_BYTES,NAN)
	link.incoming.append(bad)
	link.incoming.append(cue)
	link.incoming.append(_state(host,91))
	guest._process(DT)
	check(observed==[99,94] and guest.game.clock==91.,"flush before events, fallback on malformed tail")
	check(guest.updates==5,"one poll keeps burst endpoints only, including first snapshot")
	var old:=guest.updates
	host.game.winner=1
	for clock in [90,89]:
		link.incoming.append(_state(host,clock))
	guest._process(DT)
	check(guest.game.winner==1 and guest.updates==old+2 and guest.game.clock==89.,"deliver terminal states")
	host.game.winner=-1
	link.incoming.append(Online.frame(1,Online.BEGIN,2,6))
	link.incoming.append(_state(host,120,2))
	link.incoming.append(_state(host,119,2))
	link.incoming.append(_state(host,118,2))
	link.incoming.append(_state(host,88,1))
	guest._process(DT)
	check(guest.round_id==2 and guest.game.clock==118. and guest.updates==old+4,"new round and stale round are separate")
	old=guest.updates
	host.game.sweep_owner=0
	for clock in [117,116,115]:
		host.game.sweep_left=1.5-(117-clock)*DT
		link.incoming.append(_state(host,clock,2))
	guest._process(DT)
	check(guest.updates==old+3 and is_equal_approx(guest.game.sweep_left,1.5-2.*DT),"keep replay frames in order")
	# A host must process both edges even when an entire tap arrives in
	# one read. A following direction is tied to that action sequence.
	host.mode=Room.HOST
	host.seats[2]=1
	host.round_id=2
	host.game.countdown=0.
	host.game.sweep_left=0.
	host.game.players[1].human=true
	var uplink:=Link.new()
	host.online=true
	host._relay=uplink
	uplink.received.connect(host._receive_frame)
	for action:Vector2i in [Vector2i(1,Game.DOWN),Vector2i(2,Game.UP),Vector2i(2,0)]:
		var packet:=Online.input(2,action.x,Vector2.RIGHT,action.y,Vector2.RIGHT,8.)
		packet[0]=2
		uplink.incoming.append(packet)
	host._physics_process(DT)
	var f:=host.game.players[1]
	check(host._accepted_actions.get(2)==2 and not f.holding and f.jab_buffer>0. and f.desired==Vector3.RIGHT,"press and release delivered before simulation")
	host.game.tick(DT)
	check(f.punch_pending and not f.charging,"tap starts a jab on that very physics tick")
	guest.free()
	host.free()

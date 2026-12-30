extends "res://tests/aim_and_skills.gd"
## Deliver real v14 packets in memory. The remote view is a few frames
## behind, even during a straight slide with no change in facing.

class Link extends Online:
	var packet:=PackedByteArray()
	func send(data:PackedByteArray) -> void:
		packet=data

enum Delivery { NORMAL, TURNING, MOVING_TARGET, BAD_AXIS, LEGACY, UNSENT }


func _trial(delay:int,delivery:=Delivery.NORMAL,frames:=40) -> void:
	var host:=Room.new()
	var guest:=Room.new()
	var outgoing:=Link.new()
	var returning:=Link.new()
	for peer in [host,guest]:
		peer.game=_arena(3,3)
		peer.round_id=3
		peer.online=true
	host.mode=Room.HOST
	host.seats[2]=0
	host._relay=outgoing
	guest.mode=Room.GUEST
	guest.joined=true
	guest._relay=returning
	var a:=host.game.players[0]
	var b:=host.game.players[1]
	var c:=host.game.players[2]
	b.p=Vector3(4,0,.98)
	c.p=Vector3(4,0,-1.3)
	guest.send_controls(Vector3.ZERO,Game.SKILL,Vector3.RIGHT)
	var send:=returning.packet
	check(send.decode_u16(10)==Game.SKILL,"ordinary press unchanged")
	send[0]=2
	host._receive_frame(send)
	_step(host.game,frames)
	# Start at a beam edge. A short airborne slide trades targets b and c.
	if delivery==Delivery.MOVING_TARGET:
		host.game.control(1,Vector3.BACK,0,Vector3.RIGHT)
	else:
		a.grounded=false
		a.p.y=.35
		a.v=Vector3.FORWARD*Game.ICE_GLIDE_SPEED
		host.game.control(0,Vector3.FORWARD,0,Vector3.RIGHT)
	if delivery==Delivery.UNSENT:
		host._send_state(3) # A unicast to another client isn't a valid sample.
	else:
		host.broadcast()
	guest._state(3,outgoing.packet.slice(6))
	var shown:=guest.game.players[0]
	var axis:=Game.skill_axis(shown)
	var expected:=Game.ice_duration(shown.ice_charge)
	var label:="delay=%d frames=%d case=%s"%[delay,frames,Delivery.keys()[delivery]]
	check(shown.cast_pending and Game.preview_hits(shown,guest.game.players[1],axis),"preview "+label)
	if delivery==Delivery.TURNING:
		host.game.control(0,Vector3.FORWARD,0,Game.tilted(Vector3.FORWARD,.43))
	for i in delay:
		host.game.tick(DT)
		if i%2==1: host.broadcast()
	if delivery==Delivery.BAD_AXIS: axis=Vector3.FORWARD
	guest.send_controls(Vector3.ZERO,Game.SKILL_UP,axis,9.5,guest.game.clock)
	send=returning.packet
	var buttons:=send.decode_u16(10)
	check(send.size()==36 and (buttons & Room.ACTIONS)==Game.SKILL_UP and send.decode_float(28)==9.5,"v14 wire "+label)
	if delivery==Delivery.LEGACY: send.encode_u16(10,buttons & Room.ACTIONS)
	send[0]=2
	host._receive_frame(send)
	host._receive_frame(send)
	var accepted:=delay<16 and delivery in [Delivery.NORMAL,Delivery.TURNING,Delivery.MOVING_TARGET]
	check((a.ice_snapshot!=null)==accepted,"only fresh, issued snapshots "+label)
	var origin:=shown.p if accepted else a.p
	var effects:Array[Vector3]=[]
	host.game.effect.connect(func(kind,at,who,_value,_victim):
		if who==0 and kind in [Game.SPECIAL,Game.FROST_FAN]: effects.append(at))
	host.game.tick(DT)
	check(effects.size()==1 and effects[0].is_equal_approx(origin+Vector3.UP),"single cast at verified origin "+label)
	check(a.p.distance_to(shown.p)>.2 or delivery==Delivery.MOVING_TARGET,"no caster teleport "+label)
	check(a.ice_snapshot==null and a.ice_frames.is_empty(),"consume on release "+label)
	if accepted and expected>0.:
		check(is_equal_approx(b.frozen,expected) and c.hp==0,"displayed targets and charge "+label)
	elif accepted:
		check(b.slowed>0. and b.hp==0,"fan remains a fan "+label)
	else:
		check(b.hp==0 and c.hp==16,"fallback uses authoritative position "+label)
	host.free()
	guest.free()


func _run() -> void:
	AudioServer.set_bus_mute(0,true)
	var tags:={}
	for i in 63:
		var tag:=Room._ice_tag(i*DT)
		tags[tag]=true
		check(tag>0 and tag<=65535 and (tag & Room.ACTIONS)==0,"old hosts ignore tag %d"%tag)
	check(tags.size()==63,"unique tags within a second")
	_trial(14)
	_trial(12,Delivery.TURNING)
	_trial(12,Delivery.MOVING_TARGET)
	_trial(8,Delivery.NORMAL,21)
	_trial(16)
	_trial(12,Delivery.BAD_AXIS)
	_trial(12,Delivery.LEGACY)
	_trial(12,Delivery.UNSENT)
	print("Ice release snapshots: ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)

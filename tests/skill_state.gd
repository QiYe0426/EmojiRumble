extends SceneTree
## Live reactions use the actual affected fighter's control clocks, both
## before and after transferring the authoritative battle to another seat.
const Game=preload("res://match.gd")
const Room=preload("res://room.gd")
const DT:=1./60.
var host:=Room.new()
var guest:=Room.new()
var game:=Game.new()
var checks:=0
var faults:=0

func check(ok:bool,label:String) -> void:
	checks+=1
	if not ok:
		printerr("FAIL ",label)
		faults+=1

func _initialize() -> void:
	quit(2)
	host.game=game
	host.mode=Room.HOST
	game.effect.connect(host.send_effect)
	guest.game=Game.new()
	guest.joined=true
	guest.mode=Room.GUEST
	for skin in [0,2,3,5]:
		_direct(skin)
	_ice()
	_rift()
	_frozen_rift(false)
	_frozen_rift(true)
	_frozen_cloud()
	_cloud()
	_redirect()
	_validation()
	host.free()
	guest.free()
	print("Live skill reactions: %d checks, %d failures"%[checks,faults])
	quit(1 if faults else 0)

func _setup(skin:int) -> void:
	for peer in [host,guest]:
		peer.game.player_count=3
		peer.game.reset(0)
	game.set_skin(0,skin)
	game.countdown=0.
	for f in game.players:
		f.p=Vector3.RIGHT*(f.id*2.)
		f.facing=Vector3.RIGHT if f.id==0 else Vector3.FORWARD
		f.aim=f.facing
		f.human=true
	for d in game.drops: d.delay=99.

func _sync() -> void:
	var packet:=host.pack()
	var prev:=guest.updates
	guest._state(guest.round_id,packet)
	check(guest.updates==prev+1 and packet.size()+6<=1200,"valid bounded snapshot")
	for i in game.player_count:
		var f:=game.players[i]
		var remote:=guest.game.players[i]
		check(remote.reaction_skin==f.reaction_skin,"source on seat "+str(i))
		check(absf(remote.reaction_left-f.reaction_left)<.002,"duration on seat "+str(i))
		check(remote.reaction_dir.distance_to(f.reaction_dir)<.002,"direction on seat "+str(i))
		check(remote.ko_dir.distance_to(f.ko_dir)<.002,"knockout direction on seat "+str(i))

func _idle(f:Game.Fighter,label:String) -> void:
	check(f.reaction_skin==-1 and f.reaction_left==0 and f.reaction_dir==Vector3.ZERO,label)

func _direct(skin:int) -> void:
	_setup(skin)
	var a:=game.players[0]
	var b:=game.players[1]
	var c:=game.players[2]
	b.p=Vector3(2.95,.23,.12)
	c.cast_pending=true
	game._release_skill(a)
	var direction:=(a.p-b.p).normalized() if skin==5 else Game.flat(b.p-a.p).normalized()
	check(b.reaction_skin==skin and b.reaction_dir.is_equal_approx(direction),"actual force "+str(skin))
	check(b.reaction_left==(b.frozen if skin==3 else b.stun) and b.reaction_left>0.,"timer "+str(skin))
	check(c.hp>0 and game.sweep!=null,"armor still takes damage")
	_idle(c,"armor resists forced reaction")
	_sync()
	var left:=b.reaction_left
	a.p=Vector3.RIGHT*12.
	game._advance_control(b,DT)
	check(is_equal_approx(b.reaction_left,left-DT) and b.reaction_dir.is_equal_approx(direction),"timed even during hit stop")
	game._advance_control(b,left)
	_idle(b,"release on control expiry")

func _ice() -> void:
	_setup(3)
	var a:=game.players[0]
	var b:=game.players[1]
	game._release_skill(a)
	b.hitstop=0.
	b.frozen=.33
	var axis:=b.reaction_dir
	check(game._handle_ice(a) and b.reaction_left==1.5,"lifting extends the same freeze frame")
	b.frozen=.4
	check(game._handle_ice(a) and b.reaction_left==1. and b.reaction_dir==axis,"throw preserves freeze")
	_sync()
	game._break_ice(b)
	_idle(b,"shattering clears the pose")

func _cast_rift() -> void:
	game.control(0,Vector3.ZERO,Game.SKILL,Vector3.RIGHT)
	game.tick(DT)
	game.control(0,Vector3.ZERO,Game.SKILL,Vector3.RIGHT)

func _rift() -> void:
	_setup(1)
	game.players[2].p=Vector3(1.95,0.,.2)
	game.players[1].p=Vector3(4.8,0.,-1.35)
	_cast_rift()
	for step in 40:
		game.tick(DT)
		if game.sweep: break
	check(game.sweep!=null and game.players[1].hp==0 and game.players[2].hp>0,"outer pull vs core")
	for i in [1,2]:
		var f:=game.players[i]
		check(f.reaction_skin==1 and f.reaction_left==f.pull_left and f.pull_left>0.,"rift timer "+str(i))
		check(f.reaction_dir.is_equal_approx(f.pull_vector.normalized()),"rift direction "+str(i))
	_sync()

func _check_ice_record(expected:Vector3) -> void:
	check(game.sweep!=null,"ice contact is part of a real sweep")
	if not game.sweep: return
	var packet:=host._pack_sweep()
	check(packet.size()+6<=1200,"reliable contact packet fits")
	guest._receive_sweep(guest.round_id,packet)
	for record in [game.sweep,guest.game.sweep]:
		check(record!=null,"synchronized ice record")
		if not record: continue
		for hit:Game.Contact in record.hits:
			var axis:=expected if hit.id==1 else Vector3.ZERO
			check(hit.ice_dir==axis and hit.stuck_in_ice==(not axis.is_zero_approx()),"original freeze direction per target")
			check(not hit.frozen,"contact did not create a new ice block")

func _frozen_rift(core:bool) -> void:
	_setup(1)
	var b:=game.players[1]
	var c:=game.players[2]
	b.p=Vector3(4.8,0.,-.15 if core else -1.35)
	c.p=b.p+Vector3.LEFT*2.
	c.facing=Vector3.RIGHT
	game.set_skin(2,3)
	game._release_skill(c)
	c.p=Vector3(1.95,0.,.2)
	_cast_rift()
	for step in 40:
		game.tick(DT)
		if game.sweep: break
	_sync()
	if core:
		_check_ice_record(Vector3.ZERO)
		check(b.frozen==0. and b.reaction_skin==1,"rift core shatters ice")
		return
	check(b.frozen>0. and b.pull_left>0. and b.reaction_skin==3,"outer rift moves ice without changing the pose")
	check(b.reaction_dir.is_equal_approx(Vector3.RIGHT) and b.impact_dir.dot(Vector3.BACK)>.99,"freeze and rift axes stay independent")
	_check_ice_record(Vector3.RIGHT)
	game._break_ice(b)
	check(b.reaction_skin==1 and b.reaction_dir==b.impact_dir,"thaw during suction restores the live pull")

func _frozen_cloud() -> void:
	_setup(4)
	var b:=game.players[1]
	var c:=game.players[2]
	game.set_skin(2,3)
	c.p=b.p+Vector3.BACK*2.
	game._release_skill(c)
	c.p=Vector3.BACK*6.
	c.hitstop=0.
	b.hitstop=0.
	game._release_skill(game.players[0])
	game._poison(DT)
	check(b.frozen>0. and game.sweep==null,"first pulse records existing ice")
	game._break_ice(b)
	c.p=Vector3.LEFT*2.
	game._poison(.4)
	_sync()
	_check_ice_record(Vector3.FORWARD)

func _cloud() -> void:
	_setup(4)
	var a:=game.players[0]
	var b:=game.players[1]
	game._release_skill(a)
	game._poison(DT)
	check(b.reaction_skin==4 and b.reaction_left==b.poisoned and b.reaction_dir.is_zero_approx(),"poison reaction")
	_sync()
	game._walk(b,.21)
	game._poison(.4)
	check(is_equal_approx(b.reaction_left,.44) and b.hp==14,"each pulse refreshes poison")
	game._walk(b,.45)
	_idle(b,"poison expires")
	game.set_skin(0,3)
	game._release_skill(a)
	b.hitstop=0.
	game._poison(.4)
	check(b.poisoned>0. and b.reaction_skin==3 and b.reaction_left==b.frozen,"poison never releases an ice pose")

func _redirect() -> void:
	_setup(0)
	var a:=game.players[0]
	var b:=game.players[1]
	b.hp=100 # Make the first launch longer than the fixed 0.25 s pull.
	game._release_skill(a)
	var old:=b.reaction_left
	b.hitstop=0.
	game.set_skin(0,5)
	game._release_skill(a)
	check(b.reaction_skin==5 and b.reaction_dir==Vector3.LEFT and b.reaction_left==old,"redirect without shortening longer stun")
	b.hitstop=0.
	game._hit(a,b,Vector3.BACK,14,12.)
	_idle(b,"ordinary attack replaces skill pose")
	b.hitstop=0.
	game._release_skill(a)
	game._out(b)
	_idle(b,"knockout")
	_sync()
	game._spawn(b,0.)
	_idle(b,"respawn")

func _validation() -> void:
	_setup(2)
	var packet:=host.pack()
	packet[Room.HEADER_BYTES+44]=15
	check(not Room._valid_snapshot(packet),"reject invalid reaction type")
	packet[Room.HEADER_BYTES+44]=255
	check(not Room._valid_snapshot(packet),"reject unexpected active flags")

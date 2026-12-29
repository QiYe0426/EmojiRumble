extends SceneTree
## Deterministically reverse the reliable and state channels of one LAN round.
const Game = preload("res://match.gd")
const Room = preload("res://room.gd")
const ROUND := 17
var host := Room.new()
var guest := Room.new()
var starts: Array[float] = []
var failures := 0
var checks := 0

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func _initialize() -> void:
	quit(2)
	for peer in [host,guest]:
		peer.game=Game.new()
		peer.game.player_count=3
		peer.game.reset(0)
		peer.round_id=ROUND
	host.mode=Room.HOST
	host.game.effect.connect(host.send_effect)
	guest.mode=Room.GUEST
	guest.joined=true
	guest.sweep_ready.connect(func(left:float): starts.append(left))
	_exercise()
	host.free()
	guest.free()
	print("Sweep wire: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)

func _exercise() -> void:
	var g:=host.game
	var a:=g.players[0]
	var b:=g.players[1]
	var c:=g.players[2]
	g.set_skin(0,3)
	a.facing=Vector3.RIGHT
	a.p=Vector3(.2,.56,.1)
	b.p=Vector3(2.95,.7,.3)
	c.p=Vector3(4.1,.48,-.26)
	c.cast_pending=true
	var pre:=host.pack()
	g._release_skill(a)
	check(g.sweep!=null,"ice hit both targets")
	if g.sweep==null: return
	var first:=host._pack_sweep()
	guest._receive_sweep(ROUND-1,first)
	guest._receive_sweep(ROUND,first.slice(0,first.size()-1))
	for offset in [6,10,14,26,Room.SWEEP_BYTES+2,first.size()-4]:
		var broken:=first.duplicate()
		broken.encode_float(offset,NAN)
		guest._receive_sweep(ROUND,broken)
	for offset in [0,1,2,3,Room.SWEEP_BYTES,Room.SWEEP_BYTES+1]:
		var broken:=first.duplicate()
		broken[offset]=128
		guest._receive_sweep(ROUND,broken)
	var duplicate:=first.duplicate()
	duplicate[Room.SWEEP_BYTES+Room.CONTACT_BYTES]=duplicate[Room.SWEEP_BYTES]
	guest._receive_sweep(ROUND,duplicate)
	var inconsistent:=first.duplicate()
	inconsistent[Room.SWEEP_BYTES+1]|=8
	guest._receive_sweep(ROUND,inconsistent)
	check(starts.is_empty() and guest.game.sweep==null,"reject malformed, duplicate or stale contacts atomically")
	guest._receive_sweep(ROUND,first)
	guest._state(ROUND,pre)
	guest._receive_sweep(ROUND,first)
	var ice:=guest.game.sweep
	check(starts.size()==1 and ice!=null and is_equal_approx(guest.game.sweep_left,Game.SWEEP_DURATION),
		"old snapshot cannot clear or repeat a newer cut")
	if ice==null: return
	check(ice.skin==3 and ice.hits[0].frozen and ice.hits[1].armored and not ice.hits[1].frozen,
		"successful freeze and armored contact kept separate")

	# The same caster hits again and scores the final point. Now deliver the
	# winning state first, while the old shot still has the same caster ID.
	for f in [a,b,c]:
		f.hitstop=0.
		f.frozen=0.
		f.cast_pending=false
	a.p=Vector3(1.,.125,-.25)
	a.score=Game.LIMIT-1
	b.p=Vector3(2.5,.24,-.20)
	var contact:=b.p
	g._release_skill(a)
	b.p=Vector3(28.,-7.,2.)
	g._out(b)
	check(g.winner==0 and g.sweep.origin==a.p,"second sweep leads to knockout")
	var second:=host._pack_sweep()
	g.sweep_left=.85
	guest._state(ROUND,host.pack())
	check(guest.game.winner==0 and guest.game.sweep==null and starts.size()==1,
		"new winner snapshot must not replay previous cast")
	guest._receive_sweep(ROUND,first)
	guest._receive_sweep(ROUND,second)
	check(starts.size()==2 and is_equal_approx(starts.back(),.85),"late record respects newer countdown")
	var finish:=guest.game.sweep
	check(finish!=null and finish.origin==a.p and finish.hits[0].at==contact and finish.hits[0].at!=b.p,
		"final snapshot and earlier contact coexist")
	guest._begin(ROUND+1)
	guest._receive_sweep(ROUND,second)
	check(starts.size()==2,"old reliable message cannot start a cut in the next round")

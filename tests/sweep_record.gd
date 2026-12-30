extends SceneTree
## Exercise the simulation and its synchronous signal path without a viewport.
const Game = preload("res://match.gd")
const DT := 1.0/60.0
var game := Game.new()
var checks := 0
var failures := 0
var results: Array[Game.Sweep] = []
var released_at := 0.0
var pierced := {}

func _initialize() -> void:
	quit(2)
	game.effect.connect(_on_effect)
	for skin in [0,2,3,5]:
		_single(skin)
	_roster_sizes()
	_rift()
	_poison(false)
	_poison(true)
	_recast()
	print("Sweep records: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)

func check(ok:bool, label:String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func _on_effect(kind:int, at:Vector3, who:int, value:int, victim:int) -> void:
	if kind==Game.SPECIAL:
		released_at=game.clock
	if kind==Game.PIERCE:
		pierced[victim]=[released_at-game.clock,game.players[who].p,at-Vector3.UP]
	if kind==Game.SKILL_RESULT and value==game.player_count-1:
		check(game.sweep!=null and game.sweep.caster==who and game.sweep.hits.size()==value,
			"all contacts available during the result callback")
		results.append(game.sweep)

func _setup(skin:int) -> void:
	results.clear()
	pierced.clear()
	game.player_count=3
	game.reset(0)
	game.set_skin(0,skin)
	game.countdown=0.
	game.drops.clear()
	for f in game.players:
		f.human=true
		f.facing=Vector3.RIGHT if f.id==0 else Vector3.BACK
		f.aim=f.facing
		f.p=Vector3.RIGHT*(2.*f.id)
	var a := game.players[0]
	a.hand=-1
	a.power=.72
	check(game.sweep==null,"reset clears the last full result")

func _single(skin:int) -> void:
	_setup(skin)
	var a := game.players[0]
	var b := game.players[1]
	var c := game.players[2]
	a.grounded=false
	a.p=Vector3(.2,.56,.1)
	b.p=Vector3(2.95,.7,.3)
	c.p=Vector3(4.1,.48,-.26)
	c.cast_pending=true
	c.v=Vector3.UP
	if skin==0:
		b.hp=Game.LAUGH_FINISH
	game._release_skill(a)
	var record := game.sweep
	check(results.size()==1 and record!=null and results[0]==record,"single release "+str(skin))
	if not record: return
	check(record.origin==a.p and record.facing==a.facing and record.skin==skin and record.airborne
		and record.hand==-1 and record.power==.72,"release pose "+str(skin))
	for hit in record.hits:
		var target := game.players[hit.id]
		check(hit.source==a.p and hit.time==0. and hit.at==target.p and hit.facing==target.facing,
			"simultaneous pre-impact transform")
		check(hit.armored==(target==c) and hit.frozen==(skin==3 and target==b),
			"actual armor and successful freeze flags")
		check(hit.velocity==target.v and not hit.core,"final motion after skill-specific overrides")
	if skin==0:
		check(b.dead>0 and record.hits[0].velocity.y>0,"launch retained before instant elimination")
	if skin==5:
		check(record.hits[0].dir.is_equal_approx((a.p-b.p).normalized()),"three-dimensional pull direction")
	var original := record.hits[0].at
	a.p=Vector3.LEFT*5.
	b.p=Vector3.RIGHT*9.
	c.cast_pending=false
	c.hitstop=0.
	game._hit(a,c,Vector3.BACK,5,2.)
	game._release_skill(a)
	check(game.sweep==record and record.hits[0].at==original and results.size()==1,
		"later ordinary hits and misses cannot mutate the replay")

func _roster_sizes() -> void:
	for count in range(2,7):
		game.player_count=count
		game.reset(0)
		var a := game.players[count-1]
		game.set_skin(a.id,0)
		a.p=Vector3.ZERO
		for i in count-1:
			game.players[i].p=Vector3.RIGHT.rotated(Vector3.UP,i*TAU/(count-1))*2.
		game._release_skill(a)
		check(game.sweep!=null and game.sweep.caster==a.id and game.sweep.hits.size()==count-1,
			"active opponents only, caster in last slot of "+str(count))

func _rift() -> void:
	_setup(1)
	game.players[2].p=Vector3(1.95,0.,.2)
	game.players[1].p=Vector3(4.8,0.,-1.7)
	game.control(0,Vector3.ZERO,Game.SKILL|Game.SKILL_UP,Vector3.RIGHT)
	game.tick(DT)
	game.control(0,Vector3.ZERO,Game.SKILL,Vector3.RIGHT)
	for i in 40:
		game.tick(DT)
		if game.sweep: break
	var record := game.sweep
	check(record!=null and results.size()==1,"rift completes")
	if not record: return
	check(record.hits[0].id==2 and record.hits[0].core and record.hits[1].id==1 and not record.hits[1].core,
		"travel order and distinct core versus suction-only hits")
	check(record.hits[0].time<record.hits[1].time and record.hits[0].dir.z<0 and record.hits[1].dir.z>0,
		"two pull directions on different frames")
	for hit in record.hits:
		var frame:Array=pierced[hit.id]
		check(is_equal_approx(hit.time,frame[0]) and hit.source==frame[1] and hit.at.is_equal_approx(frame[2]),
			"timing through impact pause and true moving caster position")

func _poison(respawn:bool) -> void:
	_setup(4)
	var a := game.players[0]
	var b := game.players[1]
	var c := game.players[2]
	a.grounded=false
	a.p.y=.75
	var origin := a.p
	c.p=Vector3(2.5,.42,1.)
	c.v=Vector3.BACK*2.
	var first := c.p
	b.p=Vector3.LEFT*9.
	game._release_skill(a)
	game._poison(DT)
	check(game.sweep==null and c.hp==7,"partial cloud does not publish")
	game._out(a)
	if respawn:
		game._spawn(a,PI)
	a.p=Vector3.BACK*14.
	c.p=Vector3(1.75,.15,0.)
	c.facing=Vector3.LEFT
	c.v=Vector3.ZERO
	game._poison(.4)
	check(c.hp==14 and game.sweep==null,"repeated pulse cannot substitute for another victim")
	b.p=Vector3.LEFT*2.
	game._poison(.4)
	var record := game.sweep
	check(record!=null and results.size()==1,"late poison after death, respawn="+str(respawn))
	if not record: return
	check(record.origin==origin and record.airborne and record.power==.72 and record.hand==-1,
		"cloud owns the original release pose")
	var early := record.hits[0]
	var late := record.hits[1]
	check(early.id==2 and early.at==first and early.facing==Vector3.BACK and early.velocity==Vector3.BACK*2.
		and early.time==0.,"retain the first contact, not the last damage pulse")
	check(late.id==1 and late.at==b.p and late.source==origin and is_equal_approx(late.time,.8),
		"delayed contact uses original cloud source and pulse time")
	game._poison(.4)
	check(record.hits.size()==2 and results.size()==1,"publish each cloud only once")

func _recast() -> void:
	_setup(4)
	var a := game.players[0]
	game._release_skill(a)
	game._poison(DT)
	game.players[1].p=Vector3.LEFT*8.
	game.players[2].p=Vector3.RIGHT*2.
	game._release_skill(a)
	game._poison(DT)
	check(game.sweep==null and results.is_empty(),"separate clouds cannot pool their partial contacts")

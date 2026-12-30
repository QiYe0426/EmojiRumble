extends SceneTree
## Charged ice movement, release-time geometry and boundary safety.
const Game=preload("res://match.gd")
const DT:=1./60.
var checks:=0
var failures:=0

func _initialize() -> void:
	_jump()
	_glide()
	_pads()
	_fire(0)
	_fire(1)
	_snapshot()
	_recoil()
	print("Ice glide: ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)

func check(ok:bool,message:String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",message)

func arena(seat:=0) -> Game:
	var game:=Game.new()
	game.player_count=2
	game.reset(seat)
	game.countdown=0.
	game.set_skin(seat,3)
	for f in game.players:
		f.human=true
		f.v=Vector3.ZERO
		f.p=Vector3.ZERO if f.id==seat else Vector3.LEFT*5.
		f.grounded=true
	for drop in game.drops:
		drop.delay=99.
	return game

func step(game:Game,ticks:int) -> void:
	for i in ticks:
		game.tick(DT)

func _jump() -> void:
	var game:=arena()
	var f:=game.players[0]
	game.control(0,Vector3.RIGHT,Game.SKILL,Vector3.RIGHT)
	step(game,36)
	check(f.grounded and f.p.is_zero_approx(),"ground windup stays planted")
	game=arena()
	f=game.players[0]
	game.control(0,Vector3.ZERO,Game.JUMP,Vector3.RIGHT)
	step(game,4)
	var rise:=f.v.y
	game.control(0,Vector3.ZERO,Game.SKILL,Vector3.RIGHT)
	game.tick(DT)
	check(is_equal_approx(f.v.y,rise-Game.GRAVITY*DT),"charging preserves jump ascent")
	step(game,39)
	check(f.p.y>3.4 and f.v.y<0. and f.v.y>-.8,"glide begins after apex")
	game.control(0,Vector3.ZERO,Game.CANCEL)
	var fall:=f.v.y
	game.tick(DT)
	check(not f.cast_pending and is_equal_approx(f.v.y,fall-Game.GRAVITY*DT),"cancel restores gravity")

func _glide() -> void:
	var game:=arena()
	var f:=game.players[0]
	f.grounded=false
	f.p.y=8.
	f.v=Vector3.DOWN*14.
	game.control(0,Vector3.RIGHT,Game.SKILL,Vector3.FORWARD)
	game.tick(DT)
	check(f.v.x>0. and f.v.x<4.5 and absf(f.v.y+.8)<.01,"capture a fall and accelerate sideways")
	step(game,22)
	check(absf(f.v.x-4.5)<.01 and Game.skill_axis(f).is_equal_approx(Vector3.FORWARD),"WASD glide is independent of shot")
	game.control(0,Vector3.ZERO,0,Vector3.FORWARD)
	game.tick(DT)
	check(f.v.x>0. and f.v.x<4.5,"brake smoothly")
	step(game,72)
	check(Game.flat(f.v).is_zero_approx() and absf(f.v.y+.475)<.01,"mid-charge descent")
	step(game,96)
	check(is_equal_approx(f.v.y,-.15) and absf(f.p.y-6.49)<.02,"full charge drift")
	step(game,60)
	check(f.cast_pending and is_equal_approx(f.v.y,-.15),"hold past full charge")
	f.slowed=1.
	game.control(0,Vector3(1,0,1),0,Vector3.FORWARD)
	step(game,30)
	check(absf(Game.flat(f.v).length()-2.25)<.01,"slow and diagonal movement obey glide cap")

func _pads() -> void:
	var game:=arena()
	var f:=game.players[0]
	var pad:Vector2=Game.Terrain.PADS[2]
	f.p=Vector3(pad.x,0,pad.y)
	f.p.y=Game.level(f.p)
	game.tick(DT)
	var launch:=f.v.y
	game.control(0,Vector3.ZERO,Game.SKILL,Vector3.FORWARD)
	game.tick(DT)
	check(launch>18. and is_equal_approx(f.v.y,launch-Game.GRAVITY*DT),"existing ground pad launch survives R")
	step(game,50)
	check(f.p.y>Game.level(f.p)+5.4 and f.v.y<0.,"keep pad apex")
	game=arena()
	f=game.players[0]
	f.p=Vector3(pad.x-2.4,6.,pad.y)
	f.grounded=false
	game.control(0,Vector3.RIGHT,Game.SKILL,Vector3.FORWARD)
	step(game,70)
	check(f.p.x>pad.x+Game.PAD_RADIUS and f.p.y<6. and f.v.y<0. and f.pad_ready,"flying over a pad never gives a boost")

func _fire(seat:int) -> void:
	var game:=arena(seat)
	var f:=game.players[seat]
	var g:=game.players[1-seat]
	f.p.y=7.
	f.grounded=false
	game.control(seat,Vector3.BACK,Game.SKILL,Vector3.RIGHT)
	step(game,50)
	var origin:=f.p
	var axis:=Game.skill_axis(f)
	g.p=f.p+axis*5.+Vector3.BACK*(Game.cone_radius(3,5.)-.02)
	g.grounded=false
	g.v=Vector3.BACK*8.
	game.control(g.id,Vector3.BACK,0,Vector3.FORWARD)
	check(Game.preview_hits(f,g,axis),"target just inside last shown rim")
	game.control(seat,Vector3.LEFT,Game.SKILL_UP,Vector3.LEFT)
	game.tick(DT)
	check(g.frozen>0. and g.hp==16 and game.sweep!=null,"release uses pre-motion targets for seat %d"%seat)
	if game.sweep:
		check(game.sweep.origin==origin and game.sweep.facing==axis,"release uses last shown origin and direction")
	step(game,12)
	check(f.p.x<origin.x and f.p.x>origin.x-.25,"kick after contact is short")

func _recoil() -> void:
	for rim in [false,true]:
		var game:=arena()
		var f:=game.players[0]
		if rim:
			f.p=Vector3(-Game.Terrain.RADIUS+.01,0.,0.)
			f.p.y=Game.level(f.p)
		var origin:=f.p
		if rim:
			game.players[1].p=Vector3.BACK*5.
		game.control(0,Vector3.ZERO,Game.SKILL,Vector3.RIGHT)
		step(game,195)
		game.control(0,Vector3.ZERO,Game.SKILL_UP,Vector3.FORWARD)
		step(game,12)
		check(f.grounded and f.recoil_velocity.is_zero_approx(),"kick ends and cannot throw caster off island")
		if not rim:
			check(f.p.x<origin.x-.05 and f.p.x>origin.x-.25,"miss has bounded kick")

func _snapshot() -> void:
	for mode in ["hit","immune","tap","cancel"]:
		var game:=arena()
		var f:=game.players[0]
		var g:=game.players[1]
		f.p.y=7.
		f.grounded=false
		game.control(0,Vector3.BACK,Game.SKILL,Vector3.RIGHT)
		step(game,16 if mode=="tap" else 60)
		g.p=f.p+Vector3.RIGHT*5.
		g.grounded=false
		var seen:=game.ice_snapshot(f)
		f.ice_frames.append(seen)
		g.p.z-=2.
		step(game,8)
		var live_caster:=f.p
		var live_target:=g.p
		check(not Game.skill_contains(f,g),"live beam has moved off target "+mode)
		f.ice_snapshot=seen
		if mode=="immune": g.shield=1.
		var events:Array[Vector3]=[]
		game.effect.connect(func(cue,at,_actor,_amount,_victim):
			if cue in [Game.SPECIAL,Game.FROST_FAN]: events.append(at))
		game.control(0,Vector3.ZERO,Game.CANCEL if mode=="cancel" else Game.SKILL_UP,Vector3.FORWARD)
		game.tick(DT)
		check(f.ice_snapshot==null and f.ice_frames.is_empty(),"historical shot is consumed "+mode)
		if mode=="cancel":
			check(events.is_empty() and g.frozen<=0.,"cancel does not fire")
			continue
		check(events==[seen.origin+Vector3.UP],"effect uses sampled origin "+mode)
		if mode=="hit":
			check(is_equal_approx(g.frozen,Game.ice_duration(seen.charge)) and game.sweep!=null,"sampled geometry and charge determine freeze")
			check(f.p==live_caster and g.p==live_target,"snapshot does not teleport bodies")
			if game.sweep:
				check(game.sweep.origin==seen.origin and game.sweep.facing==seen.axis and game.sweep.hits[0].at==seen.positions[g.id],"replay uses matching sampled geometry")
		elif mode=="immune":
			check(g.hp==0 and g.frozen<=0.,"current invulnerability still wins")
		else:
			check(g.hp==0 and g.frozen<=0. and g.slowed==1.,"shown tap does not become a charged shot")

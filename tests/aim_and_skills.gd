extends SceneTree
## Exercise the actual skill press/release edges, crosshair, and replicated combat state.
const Game = preload("res://match.gd")
const Room = preload("res://room.gd")
const Online = preload("res://online.gd")
const DT := 1./60.
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok:bool,message:String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",message)

func _arena(skin:int,count:=2) -> Game:
	var game:=Game.new()
	game.player_count=count
	game.reset(0)
	game.set_skin(0,skin)
	game.countdown=0.
	for f in game.players:
		f.human=true
		f.p=Vector3.RIGHT*3.*f.id
		f.v=Vector3.ZERO
		f.aim=Vector3.RIGHT
		f.facing=f.aim
	for d in game.drops:
		d.delay=99.
	return game

func _step(game:Game,n:int) -> void:
	for frame in n:
		game.tick(DT)

func _ice() -> void:
	for frames:int in [0,1,21,22,77,90,131,132,165,191,192,230]:
		var game:=_arena(3)
		var a:=game.players[0]
		var b:=game.players[1]
		var events: Array[int]=[]
		game.effect.connect(func(kind,_at,who,_value,_victim):
			if who==0 and kind in [Game.SPECIAL,Game.FROST_FAN]: events.append(kind))
		game.control(0,Vector3.ZERO,Game.SKILL,Vector3.RIGHT)
		_step(game,frames)
		check(b.hp==0 and b.frozen==0. and b.slowed==0. and events.is_empty(),"never fires before release, %d"%frames)
		game.control(0,Vector3.ZERO,Game.SKILL_UP,Vector3.RIGHT)
		game.tick(DT)
		if frames<22:
			check(events==[Game.FROST_FAN] and b.slowed==1. and b.hp==0 and b.frozen==0. and b.stun==0.,"tap at %d"%frames)
		else:
			var expected:=.5+3.5*minf(1.,float(frames-22)/(192-22))
			check(events==[Game.SPECIAL] and is_equal_approx(b.frozen,expected) and b.hp==16 and b.slowed==0.,"freeze at %d (%f)"%[frames,b.frozen])
		check(not a.cast_pending and is_equal_approx(a.skill_cd,5.6),"cooldown starts at release")
		game.control(0,Vector3.ZERO,Game.SKILL_UP|Game.SKILL,Vector3.RIGHT)
		_step(game,10)
		check(events.size()==1,"cooldown suppresses repeated release")

	var game:=_arena(3,5)
	var a:=game.players[0]
	var b:=game.players[1]
	a.bolt=1.
	game.players[2].p=Vector3.BACK*3.
	game.players[3].p=Vector3.LEFT*2.
	game.players[4].p=Vector3.RIGHT*14.
	game.control(0,Vector3.ZERO,Game.SKILL|Game.SKILL_UP,Vector3.RIGHT)
	game.tick(DT)
	check(b.slowed==1. and game.players[2].slowed==1. and a.cast_hits==2,"180 degree fan reaches its side edge")
	check(game.players[3].slowed==0. and game.players[4].slowed==0. and a.bolt==1. and b.paralysis==0.,"tap ignores rear and distant players, preserves lightning")
	game.control(1,Vector3.FORWARD,0)
	_step(game,20)
	check(absf(b.v.length()-Game.RUN_SPEED[b.skin]*.5)<.03,"half movement speed")
	_step(game,39)
	check(b.slowed>0.,"slow still active on frame 59")
	game.tick(DT)
	check(b.slowed==0.,"slow ends on frame 60")
	game=_arena(3)
	a=game.players[0]
	a.grounded=false
	a.p.y=6.
	a.v.y=10.
	game.control(0,Vector3.ZERO,Game.SKILL,Vector3.RIGHT)
	game.tick(DT)
	var aim:=Vector3(-.9,.3,.1).normalized()
	for i in 35:
		var previous:=Game.skill_axis(a)
		game.control(0,Vector3.ZERO,0,aim)
		game.tick(DT)
		var turn:=previous.angle_to(Game.skill_axis(a))
		check(turn>0. and turn<=deg_to_rad(56.)*DT+.00001,"limited turn tick %d"%i)
	check(a.p.y>7.4 and a.v.y<0. and a.v.y>=-Game.ICE_DRIFT,"ascent continues before the slow descent")
	_step(game,165)
	check(Game.skill_axis(a).is_equal_approx(aim),"held cone catches up to pitched aim")
	game.control(0,Vector3.ZERO,Game.CANCEL)
	game.tick(DT)
	check(not a.cast_pending and a.ice_charge==0. and a.v.y< -Game.ICE_DRIFT_FULL and a.cast_hits==0,"focus loss cancels hover without firing")

func _ice_beam() -> void:
	var game:=_arena(3)
	var a:=game.players[0]
	var b:=game.players[1]
	game.control(0,Vector3.ZERO,Game.SKILL,Vector3.RIGHT)
	_step(game,36)
	game.control(0,Vector3.ZERO,0,Vector3.FORWARD)
	game.tick(DT)
	var axis:=Game.skill_axis(a)
	check(absf(axis.angle_to(Vector3.RIGHT)-deg_to_rad(56.)*DT)<.00001,"beam turns 56 degrees per second")
	var radius:=Game.Terrain.RADIUS-.35
	a.p=Vector3.UP*9.-axis*radius
	b.p=a.p+axis*(radius*2.)
	a.grounded=false
	b.grounded=false
	check(Game.skill_contains(a,b) and b.frozen==0.,"charged warning reaches the other shore before release")
	game.control(0,Vector3.ZERO,Game.SKILL_UP,Vector3.FORWARD)
	game.tick(DT)
	check(Game.skill_axis(a).is_equal_approx(axis),"no additional steering on key up")
	check(a.cast_hits==1 and b.frozen>0. and b.hp==16,"instant freeze across the island on key up")
	a.p=Vector3(-22.,0.,0.)
	b.p=Vector3(22.,0.,0.)
	a.facing=Vector3.RIGHT
	check(not Game.skill_contains(a,b),"the fort still blocks a cross-island beam")
	# A real ground-level lane from the southwest shore under the bridge.
	game=_arena(3)
	a=game.players[0]
	b=game.players[1]
	a.p=Vector3(-22.37753,0.,6.841497)
	b.p=Vector3(22.97008,0.,-4.464931)
	var target:=a.p.direction_to(b.p)
	game.control(0,Vector3.ZERO,Game.SKILL,target)
	_step(game,roundi(Game.ICE_CHARGE_FULL/DT))
	check(a.grounded and b.grounded and a.p.distance_to(b.p)>46.7 and Game.skill_contains(a,b),"clear ground lane across the island")
	game.control(0,Vector3.ZERO,Game.SKILL_UP,target)
	game.tick(DT)
	check(a.cast_hits==1 and is_equal_approx(b.frozen,Game.ICE_TIME) and b.hp==16,"fully charged ground shot freezes on release across 46.7 metres")

func _counter() -> void:
	# Seat zero resolves its attack before seat one's buffered R in _walk.
	for effect in ["finisher","grab","rift edge","bolt cloud"]:
		var match_game:=_arena(0)
		match_game.set_skin(1,2)
		var enemy:=match_game.players[0]
		var red:=match_game.players[1]
		red.p=Vector3.RIGHT*1.9
		match_game.control(1,Vector3.ZERO,Game.SKILL,Vector3.LEFT)
		match effect:
			"finisher":
				red.hp=Game.LAUGH_FINISH
				match_game._release_skill(enemy)
				check(red.hp>Game.LAUGH_FINISH and enemy.score==0,"armor resists execution but takes damage")
			"grab":
				match_game._throw_enemy(enemy)
				check(red.v==Vector3.ZERO,"no throw velocity during a counter")
			"rift edge":
				red.p=Vector3(3.8,0.,1.35)
				match_game.set_skin(0,1)
				match_game._release_skill(enemy)
				enemy.cast_length=Game.CAST_LENGTH[1]
				for frame in 12:
					enemy.cast=enemy.cast_length-Game.DEVIL_START-frame*DT
					match_game._devil_step(enemy,DT)
			"bolt cloud":
				match_game.set_skin(0,4)
				enemy.bolt=1.
				match_game._release_skill(enemy)
				match_game._poison(DT)
				check(enemy.bolt==1. and red.hp>0,"armor preserves the attacker's bolt")
		check(Game.armored(red) and not Game.hard_controlled(red) and red.dead<=0.,"R wins simultaneous "+effect)
		_step(match_game,24)
		check(red.skill_cd>0. and not red.cast_pending,"R completes after simultaneous "+effect)
	for effect in ["jab","wall","lightning","pull","ice","self blast"]:
		var game:=_arena(2)
		var a:=game.players[0]
		var b:=game.players[1]
		game._hit(b,a,Vector3.LEFT,15,6.2)
		match effect:
			"wall": a.wall_stun=.7
			"lightning": a.paralysis=.5
			"pull": a.pull_left=Game.DEVIL_RUN
			"ice":
				a.frozen=2.
				b.carrying=0
				a.carried_by=1
		game.control(0,Vector3.LEFT,Game.SKILL,Vector3.RIGHT)
		check(a.cast_pending and not Game.hard_controlled(a) and a.carried_by<0 and b.carrying<0,"ready rocket accepted during "+effect)
		_step(game,4)
		if effect=="self blast":
			# Keep the intended rocket target outside the blast.
			game._explode(a,a.p+Vector3.UP+Vector3.LEFT*1.2)
		else:
			game._hit(b,a,Vector3.LEFT,13,10.)
		check(a.cast_pending and a.stun==0. and a.hp>15,"armor keeps damage but resists control during "+effect)
		_step(game,22)
		check(not a.cast_pending and a.cast_hits==1 and b.hp>=35 and a.skill_cd>0.,"rocket completes after "+effect)
		a.stun=.5
		game.control(0,Vector3.ZERO,Game.SKILL,Vector3.RIGHT)
		check(a.stun>0. and not a.cast_pending,"cooldown still enforced")
	var game:=_arena(0)
	game.control(0,Vector3.ZERO,Game.DOWN|Game.UP,Vector3.RIGHT)
	_step(game,10)
	var a:=game.players[0]
	var b:=game.players[1]
	check(b.hitstop<a.hitstop and b.stun>0.,"victim resumes animation first")
	_step(game,6)
	game.control(1,Vector3.BACK,Game.DASH)
	check(b.dash>0. and a.recovery>0.,"jab victim can dodge before attacker recovers")

func _aim() -> void:
	var game:=_arena(0,3)
	var a:=game.players[0]
	var b:=game.players[1]
	var c:=game.players[2]
	b.p=Vector3(4.,3.2,0.)
	b.grounded=false
	c.p=Vector3(1.7,0.,.6)
	var axis:=b.p.normalized()
	check(not Game.in_sector(a,b,0,Vector3.RIGHT) and Game.in_sector(a,b,0,axis),"height band rotates around aim axis")
	game.control(0,Vector3.LEFT,Game.DOWN|Game.UP,axis)
	game.tick(DT)
	check(a.strike_lock==1 and a.strike_offset.y>3.,"reticle wins over a closer off-axis opponent")
	game=_arena(0)
	a=game.players[0]
	game.control(0,Vector3.LEFT,0,axis)
	a.charging=true
	a.power=1.
	game._strike(a)
	check(a.strike_offset.normalized().is_equal_approx(axis) and a.facing==Vector3.RIGHT,"charged straight uses pitch without tilting the body")
	for skin:int in [1,2,3,5]:
		game=_arena(skin)
		a=game.players[0]
		b=game.players[1]
		b.p=axis*4.5
		a.attack_pitch=Game.elevation(axis)
		check(Game.skill_contains(a,b) and Game.skill_axis(a).is_equal_approx(axis),"directional skill aims uphill %d"%skin)
		a.attack_pitch=-a.attack_pitch
		check(not Game.skill_contains(a,b),"directional skill aimed down misses high target %d"%skin)

func _network() -> void:
	var host:=Room.new()
	host.game=_arena(3)
	host.mode=Room.HOST
	host.seats[2]=0
	host.round_id=4
	var packet:=Online.input(4,1,Vector2.ZERO,Game.SKILL,Vector2.RIGHT,7.,.31)
	packet[0]=2
	host._receive_frame(packet)
	var guest:=Room.new()
	guest.game=_arena(3)
	guest.mode=Room.GUEST
	guest.joined=true
	guest.round_id=4
	var f:=guest.game.players[0]
	_step(host.game,21)
	guest._state(4,host.pack())
	check(Game.ice_duration(f.ice_charge)==0.,"guest still shows the slow fan at frame 21")
	host.game.tick(DT)
	guest._state(4,host.pack())
	check(Game.ice_duration(f.ice_charge)==.5,"guest switches from slow to freeze at frame 22")
	_step(host.game,191-22)
	guest._state(4,host.pack())
	check(Game.ice_duration(f.ice_charge)<4.,"guest does not show full charge at frame 191")
	host.game.tick(DT)
	host.game.players[1].slowed=.75
	guest._state(4,host.pack())
	check(f.ice_held and f.cast_pending and Game.ice_duration(f.ice_charge)==4. and absf(f.attack_pitch-.31)<.001,"online press, aim and full charge replicate at frame 192")
	check(guest.game.players[1].slowed==.75,"slow timer replicates")
	packet=Online.input(4,2,Vector2.ZERO,Game.SKILL_UP,Vector2.RIGHT,7.,NAN)
	packet[0]=2
	host._receive_frame(packet)
	check(host.game.players[0].ice_held,"invalid pitch is rejected")
	# While a release packet is travelling, the server has kept turning.
	# Only a direction actually shown during this charge can be restored.
	var shown:=Game.skill_axis(f)
	host.game.control(0,Vector3.ZERO,0,Vector3.FORWARD)
	_step(host.game,14)
	check(Game.skill_axis(host.game.players[0]).angle_to(shown)>.2,"guest view can trail the authority")
	packet.encode_float(32,f.attack_pitch)
	host._receive_frame(packet)
	host.game.tick(DT)
	check(not host.game.players[0].cast_pending,"reliable release reaches authority")
	check(Game.skill_axis(host.game.players[0]).distance_to(shown)<.00005,"network release preserves the guest marker")
	for elapsed:int in [4,19]:
		host.game=_arena(3)
		host.game.control(0,Vector3.ZERO,Game.SKILL,Vector3.RIGHT)
		_step(host.game,30)
		host.game.control(0,Vector3.ZERO,0,Vector3.FORWARD)
		_step(host.game,elapsed)
		var current:=Game.skill_axis(host.game.players[0])
		var invalid:=Vector2.LEFT if elapsed==4 else Vector2.RIGHT
		packet=Online.input(4,3+elapsed,Vector2.ZERO,Game.SKILL_UP,invalid,7.,0.)
		packet[0]=2
		host._receive_frame(packet)
		host.game.tick(DT)
		check(Game.skill_axis(host.game.players[0]).is_equal_approx(current),"invalid or stale release cannot bypass turn speed")
	guest.free()
	host.free()

func _run() -> void:
	_ice()
	_ice_beam()
	_counter()
	_aim()
	_network()
	print("Crosshair and skill changes: ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)

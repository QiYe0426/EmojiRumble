extends SceneTree
## Godot --headless --audio-driver Dummy --fixed-fps 60 --path EmojiRumble --script res://tests/bomb_interaction.gd
const Game = preload("res://match.gd")
const Room = preload("res://room.gd")
const DT := 1.0/60.0
var checks := 0
var failures := 0

func _initialize() -> void:
	quit(2)
	_fuse()
	_self_damage()
	_capacity_and_knockout()
	_flight()
	_path()
	_interception()
	_prediction()
	_ground()
	_walls()
	_packet()
	print("Bomb interactions: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _check(ok:bool, message:String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)

func _duel() -> Game:
	var g := Game.new()
	g.player_count = 2
	g.reset(0)
	g.countdown = 0.0
	for d in g.drops:
		d.delay = 30.0
	for f in g.players:
		f.human = true
		f.shield = 0.0
		f.p = Vector3.RIGHT*5.0*f.id
		f.facing = Vector3.RIGHT if f.id == 0 else Vector3.LEFT
		f.strike_offset = f.facing*3.0
	return g

func _pickup(g:Game, id:=0, slot:=0) -> void:
	var d := g.drops[slot]
	d.delay = 0.0
	d.life = 20.0
	d.kind = Game.BOMB
	d.p = g.players[id].p
	g.tick(DT)

func _fuse() -> void:
	var g := _duel()
	var f := g.players[0]
	_pickup(g)
	_check(f.held==Game.BOMB and f.bomb_age==0.0 and Game.BOMB_FUSE==5.0,"contact starts a five-second fuse")
	for frame in 299:
		g.tick(DT)
	_check(f.held==Game.BOMB and f.hp==0 and is_equal_approx(f.bomb_age,299*DT),"no early in-hand explosion")
	g.tick(DT)
	_check(f.held<0 and f.hp==Game.BLAST_DAMAGE and f.bomb_age==0.0 and g.bombs.is_empty(),"in-hand detonation on tick 300")
	g.tick(DT)
	_check(f.hp==Game.BLAST_DAMAGE and f.attacker==-1 and f.damage==0,"one detonation without self-credit")
	g = _duel()
	f = g.players[0]
	var d := g.drops[0]
	d.kind = Game.BOMB
	d.p = f.p
	d.life = 15.0
	d.delay = 0.0
	g.tick(DT)
	_check(f.held==Game.BOMB and f.bomb_age==0.0,"walking over a bomb starts its own clock")
	for frame in 285:
		g.tick(DT)
	_pickup(g,0,1)
	_check(g.drops[1].delay==0.0 and is_equal_approx(f.bomb_age,286*DT),"duplicate pickup cannot reset a live fuse")
	g.drops[1].delay = 30.
	var guide := Game.bomb_for(f,Vector3.RIGHT,10.0)
	g.control(0,Vector3.ZERO,Game.USE,Vector3.RIGHT,10.0)
	var b := g.bombs[0]
	_check(f.held<0 and f.bomb_age==0.0 and is_equal_approx(b.thrown_at,286*DT) and b.thrown_at==b.age,
		"throw transfers the fuse to the projectile")
	var explosions: Array[Vector3] = []
	g.effect.connect(func(cue:int, p:Vector3, _who:int, _value:int, _victim:int):
		if cue==Game.BOOM:
			explosions.append(p))
	for frame in 13:
		g.tick(DT)
	_check(g.bombs.size()==1 and explosions.is_empty(),"late release does not detonate early")
	g.tick(DT)
	_check(g.bombs.is_empty() and explosions.size()==1 and explosions[0].distance_to(guide.point(1.0))<0.001
		and explosions[0].y>2.0 and Game.flat(explosions[0]-guide.end).length()<0.001 and f.hp==Game.BLAST_DAMAGE,
		"late throw explodes in midair over the warning center exactly at five seconds")

func _self_damage() -> void:
	for status in ["shield","dash","charge","hitstop","ice","cast"]:
		var g := _duel()
		var f := g.players[0]
		_pickup(g)
		f.bomb_age = Game.BOMB_FUSE-DT
		match status:
			"shield": f.shield = 1.
			"dash":
				f.dash = 0.10
				f.dash_dir = Vector3.RIGHT
			"charge": f.bolt = 1.
			"hitstop": f.hitstop = 0.1
			"ice": f.frozen = 0.5
			"cast":
				f.cast_pending = true
				f.cast = 1.0
				f.cast_length = 1.0
		g.tick(DT)
		_check(f.held<0 and f.hp==Game.BLAST_DAMAGE and f.stun>0 and f.v.y>0 and f.attacker==-1,
			"in-hand explosion bypasses "+status)
	var g := _duel()
	var f := g.players[0]
	_pickup(g)
	g.control(0,Vector3.ZERO,Game.USE,Vector3.RIGHT,3.0)
	g.bombs[0].age = Game.BOMB_FUSE-DT
	f.shield = 0.5
	g.tick(DT)
	_check(f.hp==55 and g.players[1].hp==55 and f.damage==55,"nearby throw exposes its owner even with a shield")
	_check(f.v.x < -30. and g.players[1].v.x > 30. and f.v.y>9., "stronger blast launches both fighters outward and up")
	g._out(f)
	_check(f.score==0 and g.players[1].score==0,"self knockouts never award a point")

func _capacity_and_knockout() -> void:
	var g := _duel()
	_pickup(g,0,0)
	_pickup(g,1,1)
	_check(g.players[0].held==Game.BOMB and g.players[1].held==Game.BOMB,"simultaneous held bombs")
	g.players[0].bomb_age = 2.0
	g._out(g.players[0],true)
	_check(g.bombs.size()==1 and g.bombs[0].age==2.0 and g.players[0].held<0,"on-island knockout drops a live fuse")
	g.players[1].p.x = Game.Terrain.RADIUS+1.0
	g._out(g.players[1])
	_check(g.players[1].held<0 and g.bombs.size()==1,"off-island knockout takes the bomb out with the player")
	g = _duel()
	for i in Game.DROP_COUNT-1:
		g.bombs.append(Game.bomb_for(g.players[0],Vector3.RIGHT,4.0))
	_pickup(g,0,0)
	_pickup(g,1,1)
	_check(g.players[1].held<0 and g.drops[1].delay==0.0,"held bombs reserve slots without consuming overflow pickups")
	g.control(0,Vector3.ZERO,Game.USE,Vector3.RIGHT,4.0)
	_check(g.bombs.size()==Game.DROP_COUNT and g.players[0].held<0,"last reserved slot can still be thrown")
	g.bombs.pop_back()
	g.tick(DT)
	_check(g.players[1].held==Game.BOMB and g.players[1].bomb_age==0.0,"spare becomes available with a fresh fuse")
	g = _duel()
	_pickup(g)
	var bot := g.players[0]
	bot.human = false
	bot.bomb_age = 3.3
	bot.next_use = 0.0
	g.players[1].dead = 30.
	g.tick(DT)
	_check(bot.held<0 and g.bombs.size()==1 and g.bombs[0].age>3.3,"bot can discard a live bomb without a target")

func _flight() -> void:
	var g := _duel()
	var f := g.players[0]
	var high := Game.bomb_for(f,Vector3.RIGHT,Game.HIGH_THROW)
	var low := Game.bomb_for(f,Vector3.RIGHT,Game.HIGH_THROW-1.0)
	_check(low.mode==Game.Bomb.LOW and low.grounded(0.26) and low.speed(0.3).x>low.speed(0.7).x
		and low.speed(0.7).x>0.0 and low.bounces(2.0)==0,"low throw transitions to a decelerating roll")
	_check(high.mode==Game.Bomb.HIGH and high.bounces(56*DT)==0 and high.bounces(57*DT)==1
		and high.bounces(83*DT)==2 and high.bounces(120*DT)==2,"two distinct bounces after a high throw")
	_check(high.position(70*DT).y>high.position(89*DT).y and high.position(89*DT).y>Game.BOMB_RADIUS
		and high.speed(2.0)==Vector3.ZERO,"bounce height decays before the bomb settles")
	var planted:=true
	for i in range(57,120):
		planted=planted and Game.flat(high.position(i*DT)-high.end).length()<.001
	_check(planted,"high throws bounce twice in place at the first point of contact")
	_check(high.end.distance_to(Vector3.RIGHT*7.0)<0.001 and low.end.distance_to(Vector3.RIGHT*6.0)<0.001,
		"level-ground aim includes all hops or rolling")

func _path() -> void:
	for kind in 3:
		var g := _duel()
		var f := g.players[0]
		var incoming := Game.bomb_for(g.players[1],Vector3.LEFT,4.0)
		incoming.age = 49*DT
		g.bombs.append(incoming)
		var at := incoming.position()
		g._deflect(f,kind)
		var b := g.bombs[0]
		_check(b.owner==0 and b.position().distance_to(at)<0.001 and b.age==incoming.age,
			"low incoming bomb changes hands at the point of contact")
		var range_x := 2.*b.velocity.x*b.velocity.y/Game.Bomb.GRAVITY
		_check(is_equal_approx(range_x,Game.BOMB_BAT_DISTANCE[kind]) and b.end.x>at.x+range_x,
			"each attack has a distinct ballistic range and follow-through")
		_check(not b.grounded() and b.position(.30).y>at.y+1.0 and b.speed(.30).x>0.,
			"contact launches the ball upward and forward")
		_check(b.bounces(2.)==1 and b.grounded(2.) and b.speed(2.).is_zero_approx(),
			"the returned bomb bounces once and rolls to a stop")
		g._deflect(f,kind)
		_check(b==g.bombs[0],"the same hit can't displace a bomb twice")
	var g := _duel()
	var f := g.players[0]
	var own := Game.bomb_for(f,Vector3.RIGHT,3.)
	g.bombs.append(own)
	g._deflect(f,0)
	_check(g.bombs[0]==own,"the throw can't be cut short inside the hand")
	own.age=Game.BOMB_FLIGHT
	g._deflect(f,0)
	_check(g.bombs[0].end.x>own.end.x+2.4 and g.bombs[0].age==own.age,"thrower can follow up after landing")
	g.bombs.clear()
	var high := Game.bomb_for(g.players[1],Vector3.LEFT,7.0)
	high.age = Game.BOMB_FLIGHT*0.5
	g.bombs.append(high)
	g._deflect(f,0)
	_check(g.bombs[0]==high,"level punch misses a high arc")
	f.strike_offset = high.position()-f.p-Vector3.UP
	g._deflect(f,0)
	_check(g.bombs[0].owner==0 and g.bombs[0].speed().y>0. and g.bombs[0].position(.20).y>high.position().y,
		"an angled punch can loft a bomb higher in midair")
	var side := Game.bomb_for(g.players[1],Vector3(-0.8,0,0.6),4.0)
	side.age = 1.5
	g.bombs[0] = side
	f.strike_offset = Vector3.RIGHT*3.0
	g._deflect(f,0)
	_check(g.bombs[0]==side,"bomb outside the punch path stays put")
	f.strike_offset = side.end
	g._deflect(f,0)
	_check((g.bombs[0].end-side.end).normalized().is_equal_approx(side.end.normalized()),
		"direction follows the locked strike instead of camera yaw")

func _interception() -> void:
	for kind in 3:
		var g := _duel()
		var f := g.players[0]
		var other := g.players[1]
		other.p.x = 3.5
		f.aim = Vector3.RIGHT
		f.bolt = 1.0
		if kind==1:
			f.power = 1.0
			f.charging = true
		elif kind==2:
			f.hammer = Game.HAMMER_TIME
		# Reverse storage order, with the nearer ball off the center line.
		var far := Game.Bomb.new()
		far.owner = other.id
		far.age = Game.BOMB_FLIGHT
		far.end = Vector3(2.8,0,0)
		var near := Game.Bomb.new()
		near.owner = other.id
		near.age = Game.BOMB_FLIGHT
		near.end = Vector3(1.9,0,0.42)
		g.bombs.append(far)
		g.bombs.append(near)
		g._strike(f)
		_check(f.strike_bomb and f.strike_lock==-1 and f.strike_kind==kind,
			"windup chooses a bomb before the opponent, attack %d" % kind)
		for i in roundi(f.strike_delay/DT):
			g.tick(DT)
		var bounced := g.bombs[1]
		_check(f.strike_bomb and (f.p+Vector3.UP+f.strike_offset).distance_to(near.position())<0.001,
			"glove stops at the nearer center, attack %d" % kind)
		_check(g.bombs[0]==far and bounced.owner==f.id and other.hp==0 and f.combo==0 and f.bolt==1.,
			"no second bounce, damage, combo or spent charge past a bomb, attack %d" % kind)
		_check(Game.flat(bounced.end-bounced.start).normalized().is_equal_approx(Vector3.RIGHT),
			"off-center contact preserves the horizontal swing, attack %d" % kind)
		for i in 13:
			g.tick(DT)
		_check(not f.strike_bomb,"clear interception at the end of recovery")
	# A sphere just behind the victim overlaps the glove but has greater depth.
	for straight:bool in [false,true]:
		var g := _duel()
		var f := g.players[0]
		g.players[1].p.x = 2.2
		var behind := Game.Bomb.new()
		behind.owner = 1
		behind.age = Game.BOMB_FLIGHT
		behind.end = Vector3(2.45,0,0)
		g.bombs.append(behind)
		f.aim = Vector3.RIGHT
		f.charging = straight
		f.power = 1.0 if straight else 0.0
		g._strike(f)
		for i in roundi(f.strike_delay/DT):
			g.tick(DT)
		_check(not f.strike_bomb and g.bombs[0]==behind and g.players[1].hp>0,
			"first fighter protects the bomb behind, straight=%s" % straight)

func _prediction() -> void:
	var g := _duel()
	var f := g.players[0]
	g.players[1].p.x=8.0
	var b := Game.bomb_for(g.players[1],Vector3.LEFT,7.0)
	b.age = 40*DT
	g.bombs.append(b)
	var expected := b.position(9*DT)
	_check(g.first_bomb(f,Vector3.RIGHT*4.0)==null and g.first_bomb(f,Vector3.RIGHT*4.0,9*DT)==b,
		"guide forecasts a descending ball outside the path at button press")
	g.control(0,Vector3.ZERO,Game.DOWN|Game.UP,Vector3.RIGHT)
	var aligned := true
	for i in 9:
		g.tick(DT)
		aligned = aligned and f.strike_bomb and f.strike_lock==-1 and g.bombs[0]==b and (
			f.p+Vector3.UP+f.strike_offset).distance_to(expected)<0.001
	_check(aligned,"every frame of windup forecasts the same contact point without early deflection")
	g.tick(DT)
	_check(g.bombs[0].owner==0 and g.bombs[0].mode==Game.Bomb.BAT and not f.strike_kick and is_equal_approx(g.bombs[0].reflected_at,49*DT)
		and (g.bombs[0].start+Vector3.UP*0.45).distance_to(expected)<0.001,
		"deflection occurs at the forecast frame before the projectile advances")
	b.age = Game.BOMB_FUSE-4*DT
	g.bombs[0] = b
	_check(g.first_bomb(f,Vector3.RIGHT*4.0,9*DT)==null,"no lock on an expired fuse")

func _ground() -> void:
	var g := _duel()
	var b := Game.bomb_for(g.players[1],Vector3.LEFT,4.0)
	b.age = Game.BOMB_FLIGHT
	g.bombs.append(b)
	g.players[1].shield = 0.2
	g.control(0,Vector3.ZERO,Game.DOWN|Game.UP,Vector3.RIGHT)
	g.tick(DT)
	_check(g.bombs[0]==b,"jab windup does not deflect a grounded bomb")
	for i in roundi(g.players[0].strike_delay/DT):
		g.tick(DT)
	_check(g.bombs[0].owner==0 and g.bombs[0].age>Game.BOMB_FLIGHT and g.players[0].strike_kick
		and g.bombs[0].mode==Game.Bomb.KICK and not g.bombs[0].grounded() and g.bombs[0].speed().y>0.,
		"kick on contact sends a live grounded bomb airborne")
	for i in roundi((Game.BOMB_FUSE-g.bombs[0].age)/DT)-1:
		g.tick(DT)
	_check(g.bombs.size()==1,"fuse lasts until the final tick")
	g.tick(DT)
	_check(g.bombs.is_empty() and g.players[0].hp==0 and g.players[1].hp==Game.BLAST_DAMAGE and g.players[1].attacker==0,
		"returned explosion travels beyond the kicker and credits that kick against the thrower")
	g = _duel()
	b = Game.bomb_for(g.players[1],Vector3.LEFT,4.0)
	b.age = 1.0
	g.bombs.append(b)
	g._deflect(g.players[0],0)
	var outbound := g.bombs[0]
	g.players[1].p.x = 3.0
	g._deflect(g.players[1],1)
	_check(g.bombs[0]==outbound,"simultaneous second contact cannot steal a return")
	outbound.age = Game.BOMB_FUSE-DT*3.0
	g.players[1].p.x = outbound.end.x+1.0
	g._deflect(g.players[1],1)
	_check(g.bombs[0].owner==1 and g.bombs[0].age==outbound.age and
		g.bombs[0].start.x-g.bombs[0].end.x>0.1 and g.bombs[0].start.x-g.bombs[0].end.x<0.4,
		"last three frames allow only the start of the return arc")
	for i in 3:
		g.tick(DT)
	_check(g.bombs.is_empty(),"back and forth punches cannot extend a fuse")

func _walls() -> void:
	var g := _duel()
	var f := g.players[0]
	f.p = Vector3(1,0,8.5)
	f.strike_offset = Vector3.LEFT*3.0
	var b := Game.Bomb.new()
	b.end = Vector3(-1.5,0,8.5)
	b.owner = 1
	b.age = Game.BOMB_FLIGHT
	g.bombs.append(b)
	g._deflect(f,2)
	var returned := g.bombs[0]
	_check(returned.owner==0 and returned.end.x > -3.2+Game.BOMB_RADIUS and returned.end.x > returned.start.x,
		"hammer sends the ball back from the near face of a crate")
	_check(returned.speed().x<0.0 and returned.speed(0.25).x>0.0,
		"airborne bomb rebounds from a vertical wall")
	f.p = Vector3(-6.6,0,8.5)
	f.strike_offset = Vector3.RIGHT*5.0
	g.bombs[0] = b
	g._deflect(f,2)
	_check(g.bombs[0]==b,"no punch through the crate")
	f.p = Vector3(-6.4,0,8.5)
	g._explode(g.players[1],Vector3(-3.0,0.45,8.5))
	_check(f.hp==0,"crate blocks an otherwise in-range blast")
	f.p = Vector3(14,-0.62,0)
	b = Game.bomb_for(f,Vector3.RIGHT,5.0)
	var clears := b.end.x>16.0
	for n in range(1,101):
		var p := b.point(n/100.0)
		clears = clears and p.y>Game.level(p)+0.25
		for box:AABB in Game.Cover.Forts.BLOCKS:
			clears = clears and not box.grow(0.25).has_point(p)
	_check(clears,"underpass throw travels below deck and stays above the ground")
	b = Game.bomb_for(f,Vector3.RIGHT,8.0)
	_check(b.speed(0.15).y>0.0 and b.speed(0.22).y<0.0 and b.position(0.2).y<=2.311,
		"high throw under the bridge deflects off the underside")
	f.p = Vector3(5.75,0,6.97)
	b = Game.bomb_for(f,Vector3.RIGHT,8.4)
	_check(b.bounces(3.0)==2 and b.grounded(3.0),"a rising bank still allows two contacts and a stop")
	f.p = Vector3(Game.Terrain.RADIUS-0.8,0.0,0.0)
	b = Game.bomb_for(f,Vector3.RIGHT,4.0)
	_check(b.speed(0.2).x<0.0 and Game.flat(b.end).length()<Game.Terrain.RADIUS,
		"rim keeps a rolling bomb and its warning on the island")

func _packet() -> void:
	var host := Room.new()
	var guest := Room.new()
	host.game = _duel()
	guest.game = _duel()
	guest.joined = true
	guest.mode = Room.GUEST
	var g := host.game
	_pickup(g,0)
	g.players[0].bomb_age = 267*DT
	var b := Game.bomb_for(g.players[1],Vector3.LEFT,4.0)
	b.age = 272*DT
	g.bombs.append(b)
	g._deflect(g.players[0],0)
	var hit := g.bombs[0]
	hit.age += 0.15
	var data := host.pack()
	guest._state(guest.round_id,data)
	_check(guest.updates==1 and guest.game.bombs.size()==1,"guest accepts batted bomb")
	_check(guest.game.players[0].strike_kick and guest.game.players[0].held==Game.BOMB
		and is_equal_approx(guest.game.players[0].bomb_age,267*DT),"late kick and separate in-hand fuse survive roundtrip")
	if guest.game.bombs.size()==1:
		var remote := guest.game.bombs[0]
		_check(remote.owner==hit.owner and remote.end==hit.end and is_equal_approx(remote.age,hit.age)
			and is_equal_approx(remote.reflected_at,272*DT) and remote.mode==Game.Bomb.KICK
			and remote.position().distance_to(hit.position())<0.001,"guest sees same trajectory and warning center")
	data[data.size()-Room.BOMB_BYTES+25] = 250
	guest._state(guest.round_id,data)
	_check(guest.updates==1,"reject invalid motion type")
	data = host.pack()
	data.encode_u16(data.size()-Room.BOMB_BYTES+26,290)
	guest._state(guest.round_id,data)
	_check(guest.updates==1,"reject impossible deflection clocks")
	host.free()
	guest.free()

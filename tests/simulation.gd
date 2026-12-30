extends SceneTree
## Run with Godot --headless --path EmojiRumble --script res://tests/simulation.gd

const Arena = preload("res://match.gd")
const DT := 1.0 / 60.0
const PUNCH := Arena.DOWN | Arena.UP
# Input is consumed by the first tick. Count windup frames from that pose.
const JAB := 9
const HEAVY := 16
const RUSH := 8
const CHARGED_RUSH := 12
var failures := 0
var checks := 0


func _initialize() -> void:
	# Fail even if a runtime error interrupts execution before the final report.
	quit(2)
	_test_field()
	_test_player_counts()
	_test_percent_scaling()
	_test_targeting()
	_test_assist_and_steering()
	_test_footwork()
	_test_shockwave_finish()
	_test_charge_cast()
	_test_skill_volumes()
	_test_jump()
	_test_pads_and_edges()
	_test_cover()
	_test_petal_walls()
	_test_fort()
	_test_drop_sites()
	_test_dash()
	_test_punches()
	_test_timing()
	_test_armor()
	_test_hitstop()
	_test_dive()
	_test_duplicate_skins()
	_test_responsiveness()
	_test_interactions()
	_test_contact_response()
	_test_aim()
	_test_fighters()
	_test_combo()
	_test_skills()
	_test_pierce()
	_test_ice()
	_test_items()
	_test_bombs()
	_test_fuse_boundaries()
	_test_scoring()
	_test_bots()
	print("Simulation: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", label)


func _place(f: Arena.Fighter, x: float, z: float) -> void:
	f.p = Vector3(x, 0, z)
	f.p.y = Arena.level(f.p)


func _arena(count: int = 1) -> Arena:
	var game := Arena.new()
	game.reset(0)
	game.countdown = 0
	game.drops.clear()
	game.rng.seed = 2831
	for f in game.players:
		f.human = true
		if f.id >= count:
			f.dead = 999
		else:
			_place(f, f.id * 1.8, 0)
	return game


func _tick(game: Arena, frames: int) -> void:
	for i in frames:
		game.tick(DT)


func _hide_devil(game: Arena, slot: int, look: Vector3 = Vector3.RIGHT) -> void:
	var f:=game.players[slot]
	if f.skin!=1:
		return
	game.control(slot,Vector3.ZERO,Arena.SKILL|Arena.SKILL_UP,look)
	game.tick(DT)
	_check(f.stealth==Arena.STEALTH_TIME and f.skill_cd==0. and not f.cast_pending,"first R hides the devil")


func _give(game: Arena, kind: int) -> Arena.Drop:
	var drop := Arena.Drop.new()
	drop.kind = kind
	drop.p = game.players[0].p
	drop.life = 15.0
	game.drops.append(drop)
	game.tick(DT)
	return drop


func _test_field() -> void:
	var area_ratio := pow(Arena.Terrain.RADIUS / 16.8, 2)
	_check(absf(area_ratio - 2.0) < 0.01, "playable island area doubles (%.3fx)" % area_ratio)
	var game := Arena.new()
	game.reset(3)
	_check(game.players.size() == Arena.COUNT and game.players[3].human, "chosen fighter")
	for fighter in game.players:
		var p := fighter.p
		_check(fighter.grounded and is_equal_approx(p.y, Arena.level(p)) and not Arena.Cover.occupied(p)
			and not Arena._on_pad(p, Arena.PAD_RADIUS) and Arena.flat(p).length() < Arena.Terrain.RADIUS,
			"spawn %d has clear ground at %s" % [fighter.id, p])
		for other in game.players:
			if other.id < fighter.id:
				_check(Arena.flat(p - other.p).length() > 1.34, "separate starting lanes")
	var kinds: Array[int] = []
	for d in game.drops:
		kinds.append(d.kind)
		_check(_valid_drop(d), "initial pickup has a free standing surface at %s" % d.p)
	_check(kinds.size() == 6 and kinds.size() == Arena.DROP_COUNT and kinds.min() == 0 and kinds.max() == 3 and
		Arena.HEART in kinds and Arena.BOLT in kinds, "six drops include all four pickup types")
	var before := game.players[3].p
	game.control(3, Vector3.FORWARD, Arena.JUMP | Arena.DASH | PUNCH)
	_tick(game, 60)
	_check(game.players[3].p == before and game.clock == Arena.DURATION, "countdown freezes play")

	game = _arena()
	var f := game.players[0]
	_place(f, -7.1, -16.85)
	var low := f.p.y
	game.control(0, Vector3(50, 3, 0), 0)
	var on_slope := true
	for i in 35:
		game.tick(DT)
		on_slope = on_slope and f.grounded and is_equal_approx(f.p.y, Arena.level(f.p))
	_check(on_slope and f.p.y - low > 1.7 and f.p.y >= 3.6, "walk up the north hill at terrain height (%.2f to %.2f)" % [low, f.p.y])
	_check(f.p.x > -2.9 and is_equal_approx(f.v.x, Arena.RUN_SPEED[f.id]) and is_equal_approx(f.p.z, -16.85), "horizontal speed cap")
	game.control(0, Vector3.ZERO, 0)
	_tick(game, 10)
	_check(f.v.is_zero_approx(), "released direction brakes promptly")
	game = _arena(2)
	_place(game.players[0], 1.0, -11.45)
	_place(game.players[1], 1.0, -11.55)
	var a := game.players[0]
	var b := game.players[1]
	for i in 5:
		var slope_start:=a.p
		game.tick(DT)
		_check(Arena.flat(a.p-slope_start).length()<=.1401 and a.grounded and b.grounded,
			"separate gradually with both feet on the slope")
	_check(a.grounded and b.grounded and Arena.flat(b.p - a.p).length() >= 1.33 and
		is_equal_approx(a.p.y, Arena.level(a.p)) and is_equal_approx(b.p.y, Arena.level(b.p)),
		"pushing apart on a slope keeps both feet grounded at %s and %s" % [a.p, b.p])


func _test_player_counts() -> void:
	var game := Arena.new()
	_check(game.player_count == 6, "six slots enabled by default")
	for count in range(2,Arena.COUNT+1):
		game.player_count = count
		game.reset(0)
		game.reset(0)
		var enabled := 0
		var spaced := true
		for f in game.players:
			if f.active:
				enabled += 1
				for other in game.players:
					if other.active and f.id < other.id:
						spaced = spaced and f.p.distance_to(other.p) > 1.34
		_check(enabled == count and game.players.size() == 6 and game.player_count == count and spaced,
			"rematch preserves %d playable slots and separate spawns" % count)
	game.player_count = 9
	_check(game.player_count == 6, "upper player limit")
	game.player_count = 1
	game.reset(0)
	_check(game.player_count == 2 and game.players[0].human and not game.players[1].human, "minimum is a duel")
	game.countdown = 0
	game.drops.clear()
	var f := game.players[0]
	var rival := game.players[1]
	var idle := game.players[2]
	f.p = Vector3.ZERO
	rival.p = Vector3.RIGHT*2.0
	rival.human = true
	idle.p = Vector3.RIGHT*1.8
	idle.score = Arena.LIMIT
	idle.damage = 9999
	game.control(2,Vector3.RIGHT,Arena.DASH|Arena.JUMP|PUNCH|Arena.SKILL)
	game.control(0,Vector3.ZERO,PUNCH,Vector3.RIGHT)
	_tick(game,1+JAB)
	_check(rival.hp>0 and idle.hp==0 and idle.v.is_zero_approx() and idle.p==Vector3.RIGHT*1.8 and
		idle.next_think==0.0 and idle.target==-1 and idle.fist==0 and idle.cast==0 and idle.dash==0,
		"disabled slots cannot move, run AI, collide, attack or take splash damage")
	_check(game._nearest(f,4.0,0.0)==rival.id and not Arena.skill_contains(f,idle) and
		Arena.strike_target(f,0,Vector3.RIGHT,game.players)==null, "targeting skips dormant slots during hitstop")
	var pickup := Arena.Drop.new()
	pickup.kind = Arena.BOLT
	pickup.life = 8.0
	idle.p = Vector3(-2.0,0.0,-1.0)
	pickup.p = idle.p
	game.drops.append(pickup)
	game.tick(DT)
	_check(idle.held == -1 and idle.bolt==0 and pickup.delay==0,
		"disabled fighters cannot collect nearby items")
	idle.dead = DT*0.5
	game.clock = DT
	game.tick(DT)
	_check(game.winner==0 and game.leader()==0 and idle.dead>0, "dormant scores cannot win and timers cannot respawn a slot")


func _test_percent_scaling() -> void:
	var previous := 0.0
	var previous_lift := 0.0
	for amount in [0,80,180,400]:
		var game := _arena(2)
		var target := game.players[1]
		target.hp = amount
		var start := target.p
		game.control(0,Vector3.ZERO,PUNCH,Vector3.RIGHT)
		_tick(game,1+JAB+24)
		var distance := target.p.x-start.x
		_check(target.hp==amount+Arena.FIST_DAMAGE[0] and target.dead==0 and distance>previous and
			target.p.y>=previous_lift, "same jab travels farther at %d%% (%.2f m)" % [amount,distance])
		previous = distance
		previous_lift = target.p.y
	var game := _arena(2)
	game.players[0].hp = 300
	_give(game,Arena.HEART)
	_check(game.players[0].hp==255 and game.players[0].held<0, "heart removes 45 percentage points above 100%")
	game.players[0].hp = 99
	var cloud := Arena.Cloud.new()
	cloud.owner = 1
	game.clouds.append(cloud)
	game.tick(DT)
	_check(game.players[0].hp==106 and game.players[0].dead==0 and game.players[1].score==0,
		"non-launching poison also accumulates past 100%")


func _test_targeting() -> void:
	var game := _arena(4)
	var f := game.players[0]
	var target := game.players[1]
	_place(target,2.6,0)
	_place(game.players[2],2.6,1.39)
	_place(game.players[3],2.0,-1.7)
	_check(Arena.in_sector(f,game.players[3],0,Vector3.RIGHT) and
		Arena.strike_target(f,0,Vector3.RIGHT,game.players)==target, "prioritize the central fighter in a crowded search sector")
	game.control(0,Vector3.ZERO,PUNCH,Vector3.RIGHT)
	_tick(game,1+JAB)
	_check(target.hp>0 and game.players[2].hp==target.hp and game.players[3].hp==0,
		"only bodies near the chosen contact take damage")
	for above in [true,false]:
		game = _arena(2)
		f = game.players[0]
		target = game.players[1]
		var upper := target if above else f
		upper.p.y += 2.4
		upper.grounded = false
		var baseline := _arena(2)
		baseline.players[0].p = f.p
		baseline.players[0].grounded = f.grounded
		for frame in 1+JAB:
			game.control(0,Vector3.ZERO,PUNCH if frame==0 else 0,(target.p-f.p).normalized())
			game.tick(DT)
		_tick(baseline,1+JAB)
		_check(target.hp==Arena.FIST_DAMAGE[0] and f.strike_offset.normalized().dot(Arena.attack_axis(f))>.99999 and
			(f.strike_offset.y>1.8 if above else f.strike_offset.y< -1.8) and f.facing==Vector3.RIGHT and
			is_equal_approx(f.p.y,baseline.players[0].p.y) and is_equal_approx(f.v.y,baseline.players[0].v.y),
			"diagonal punch follows the opponent without altering the attacker's elevation, upward=%s" % above)
	game = _arena(3)
	f = game.players[0]
	target = game.players[1]
	_place(target,2.6,0)
	game.players[2].p = target.p+Vector3.UP*2.25
	game.players[2].grounded = false
	game.control(0,Vector3.ZERO,PUNCH,Vector3.RIGHT)
	_tick(game,1+JAB)
	_check(target.hp>0 and game.players[2].hp==0, "the contact sphere excludes a second body directly above the fist")
	game = _duel(0,3.5)
	game.control(0,Vector3.ZERO,PUNCH,Vector3.RIGHT)
	_tick(game,1+JAB)
	_check(game.players[1].hp>0, "expanded search reaches beyond the original 3.26 m jab")


func _test_assist_and_steering() -> void:
	for i in Arena.COUNT:
		var game := _duel(i,0.)
		var a := game.players[i]
		var b := game.players[(i+1)%Arena.COUNT]
		var direction := Vector3.RIGHT.rotated(Vector3.UP,deg_to_rad(Arena.FIST_ANGLE[i]-2.))
		b.p = direction*(Arena.FIST_RANGE[i]-.08)
		game.control(i,Vector3.ZERO,PUNCH,direction)
		game.tick(DT) # Pose zero. The nine-frame clock starts here.
		var start := a.p
		var stepping := a.strike_lock==b.id and start==Vector3.ZERO
		var reaching := true
		var harmless := true
		var planted := start
		for frame in range(1,JAB+1):
			var before := a.p
			var previous := Arena.punch_pose(a).x
			var halfway := Arena.punch_pose(a,DT*.5).x
			var preview := game._assist_step(a,DT,true)
			game.tick(DT)
			var extension := Arena.punch_pose(a).x
			if frame<=4:
				var step := a.p-before
				stepping = stepping and step.length()<.40 and step.normalized().dot(direction)>.999 and (
					absf(step.y)<.0001 and extension<.0001 and halfway<.0001 and preview.distance_to(step)<.0001)
				planted = a.p
			else:
				reaching = reaching and a.p.distance_to(planted)<.0001 and preview.length()<.0001 and (
					previous<halfway and halfway<extension and (frame==JAB or extension<1.))
			if frame<JAB:
				harmless = harmless and a.punch_pending and b.hp==0 and a.damage==0 and b.stun==0
		_check(stepping and planted.length()>1.0 and planted.length()<=Arena.ASSIST_DISTANCE[0]+.001,
			"tracking jab steps diagonally with glove drawn through frame 4, skin %d"%i)
		_check(reaching,"tracking jab extends from planted feet on frames 5-9, skin %d"%i)
		_check(harmless and not a.punch_pending and Arena.punch_pose(a).x==1. and b.hp==Arena.FIST_DAMAGE[i]
			and a.damage==b.hp and b.stun>0,"tracking jab deals damage only on frame 9, skin %d"%i)
	# A short charge also takes nine frames but commits to a straight punch.
	var direct := _duel(0,4.5)
	var striker := direct.players[0]
	striker.aim = Vector3.RIGHT
	striker.power = .2
	striker.charging = true
	direct._strike(striker)
	_tick(direct,4)
	var during := striker.p.x
	_check(striker.strike_kind==0 and striker.strike_lock==-1 and striker.strike_angle==0.
		and Arena.punch_pose(striker).x>0. and during>0. and direct.players[1].hp==0,
		"straight release keeps overlapping extension and footwork")
	_tick(direct,JAB-4)
	_check(striker.p.x>during and is_equal_approx(striker.p.x,Arena.ASSIST_DISTANCE[1])
		and direct.players[1].hp>0,"straight release keeps its full nine-frame step")
	for gap in [1.72,Arena.FIST_RANGE[0]+.15,-3.2]:
		var game := _duel(0,gap)
		game.control(0,Vector3.ZERO,PUNCH,Vector3.RIGHT)
		_tick(game,1+JAB)
		_check(game.players[0].p==Vector3.ZERO,"no assist on misses or at point blank %s"%gap)
	var duel := _duel(0,3.9)
	var a := duel.players[0]
	var b := duel.players[1]
	a.p.x=Arena.Terrain.RADIUS-.21
	b.p.x=a.p.x+3.3
	b.grounded=false
	duel.control(0,Vector3.ZERO,PUNCH,Vector3.RIGHT)
	_tick(duel,JAB)
	_check(a.grounded and a.p.x<=Arena.Terrain.RADIUS-.19,"auto-step cannot spend the last foothold")
	duel = _duel(0,1.8)
	b=duel.players[1]
	b.hp=155
	duel.control(0,Vector3.ZERO,PUNCH,Vector3.RIGHT)
	_tick(duel,1+JAB)
	var forced := b.stun
	var before := b.facing
	duel.control(1,Vector3.FORWARD,Arena.JUMP|Arena.DASH|Arena.SKILL|PUNCH,Vector3.FORWARD)
	_tick(duel,8)
	_check(forced>8*DT and b.stun>0 and b.v.z==0 and b.facing==before and b.fist==0 and b.cast==0 and
		b.dash==0 and b.jumps==1,"knockback ignores commands during hitstun")
	_tick(duel,ceili(b.stun/DT)+2)
	_check(b.stun==0 and b.p.y>0 and b.v.z<0. and b.jumps==1 and b.dash==0 and b.cast==0,
		"recover air steering before landing, with no buffered launch actions")
	duel.control(1,Vector3.FORWARD,Arena.JUMP)
	duel.tick(DT)
	_check(b.v.y>12 and b.jumps==0,"air jump remains available after hitstun")

func _test_footwork() -> void:
	var original := [4.15,3.94,4.49,4.77,4.31,4.04]
	for skin in Arena.COUNT:
		_check(is_equal_approx(Arena.reach_for(skin,0),1.5*original[skin]),"light lock radius x1.5 %d"%skin)
		var game := _arena(2)
		game.set_skin(0,skin)
		var f := game.players[0]
		var rival := game.players[1]
		rival.p=Vector3(4.,0.,1.8)
		game.control(0,Vector3.ZERO,Arena.DOWN,Vector3.LEFT)
		_tick(game,45)
		game.control(0,Vector3.ZERO,Arena.UP,Vector3.RIGHT)
		game.tick(DT)
		var start := f.p
		game.control(0,Vector3.ZERO,0,Vector3.BACK)
		var straight := true
		for frame in HEAVY:
			game.tick(DT)
			straight=straight and f.strike_lock==-1 and absf(f.strike_offset.z)<.001 and f.facing==Vector3.RIGHT
		_check(straight and rival.hp==0 and f.p.distance_to(start+Vector3.RIGHT*.78)<.002,
			"no sideways lock and a full forward step on a charged miss %d"%skin)
		game=_arena(2)
		game.set_skin(0,skin)
		f=game.players[0]
		rival=game.players[1]
		rival.p=Vector3(4.,0.,.1)
		game.control(0,Vector3.ZERO,PUNCH,Vector3.RIGHT)
		game.control(1,Vector3.BACK,0)
		_tick(game,1+4)
		var planted := f.p
		var aim_at_plant := f.strike_offset
		_tick(game,JAB-4)
		_check(rival.hp>0 and rival.p.z>1. and planted.z>0. and f.p.is_equal_approx(planted)
			and f.strike_lock==1 and is_equal_approx(f.strike_offset.z,aim_at_plant.z) and f.strike_offset.normalized()==Vector3.RIGHT,
			"glove hits inside the contact radius without bending away from the crosshair, skin %d"%skin)
	var game := _arena(2)
	var a := game.players[0]
	var b := game.players[1]
	_place(b,4.,0.)
	game.control(0,Vector3.ZERO,Arena.DOWN,Vector3.LEFT)
	_tick(game,50)
	game.control(0,Vector3.ZERO,Arena.UP,Vector3.RIGHT)
	game.tick(DT)
	game.control(1,Vector3.BACK,0)
	_tick(game,HEAVY)
	_check(b.p.z>Arena.HEAVY_RADIUS and b.hp==0 and a.strike_offset.z==0.,"sidestep can evade a committed release")
	game=_arena()
	a=game.players[0]
	_place(a,Arena.Terrain.RADIUS-.22,0.)
	game.control(0,Vector3.ZERO,Arena.DOWN,Vector3.RIGHT)
	_tick(game,45)
	game.control(0,Vector3.ZERO,Arena.UP,Vector3.RIGHT)
	_tick(game,1+HEAVY)
	_check(a.grounded and a.p.x<=Arena.Terrain.RADIUS-.19,"charged step respects cliff edge")
	for percent in [0,80,150,240]:
		game=_arena(2)
		a=game.players[0]
		b=game.players[1]
		b.hp=percent
		game._hit(a,b,Vector3.RIGHT,15,16.)
		var growth := b.hp/(b.hp+260.)
		var old := minf(.115+.0075*16.+growth*.86,1.58*b.v.y/Arena.GRAVITY)
		_check(b.stun>0. and b.stun<old*.8 and b.stun<1.2*b.v.y/Arena.GRAVITY,"earlier recovery during launch %d"%percent)
	var v := Vector3.RIGHT*8.8
	for step in 9:
		var previous := v
		v=Arena.steer_velocity(v,Vector3.BACK*8.8,true,DT)
		_check(v.length()>7.8 and v.length()<8.81 and v.z>previous.z and v.x<previous.x,
			"quarter turn carries the stride smoothly %d"%step)

func _test_shockwave_finish() -> void:
	var game := _arena(6)
	var hero := game.players[0]
	for i in range(1,6):
		var enemy := game.players[i]
		enemy.p=Vector3.RIGHT.rotated(Vector3.UP,i*TAU/5.)*2.6
		enemy.hp=[0,199,200,240,250,300][i]
	game.players[4].shield=1.
	game.players[5].cast_pending=true
	hero.bolt=1.
	game._release_skill(hero)
	_check(game.players[1].hp==221 and game.players[1].dead==0 and Arena.flat(game.players[1].v).length()>36.,
		"crossing the threshold on this wave only adds knockback")
	_check(game.players[2].dead>0 and game.players[3].dead>0 and hero.score==2 and hero.bolt==0.,
		"simultaneous shockwave finish at and above threshold")
	_check(game.players[4].hp==250 and game.players[4].dead==0 and game.players[5].dead==0 and
		game.players[5].hp==322 and game.players[5].cast_pending,"immunity and armor prevent execution")
	_tick(game,90)
	_check(game.players[2].dead==0 and game.players[2].hp==0 and hero.score==2,"KO revives once, without double credit")
	game=_arena(2)
	game.players[1].hp=200
	game.players[1].p.x=4.6
	game._release_skill(game.players[0])
	_check(game.players[1].dead==0 and game.players[0].score==0,"finisher cannot reach past the shockwave")

func _test_charge_cast() -> void:
	for skin in Arena.COUNT:
		for early_release in [false,true]:
			var game := _arena()
			game.set_skin(0,skin)
			var f := game.players[0]
			game.control(0,Vector3.ZERO,Arena.DOWN,Vector3.RIGHT)
			_tick(game,23)
			var saved := f.power
			var hand := f.hand
			_hide_devil(game,0)
			game.control(0,Vector3.ZERO,Arena.SKILL,Vector3.RIGHT)
			_tick(game,4)
			_check(f.cast_pending and f.charging and f.power>saved and f.hand==hand,"charge grows during cast %d"%skin)
			var bank := f.power
			if early_release:
				game.control(0,Vector3.ZERO,Arena.UP)
			var intact := true
			for j in 46:
				if skin==3 and j==20:
					game.control(0,Vector3.ZERO,Arena.SKILL_UP,Vector3.RIGHT)
				game.tick(DT)
				if f.cast<=0.:
					break
				intact = intact and f.charging and f.fist==0 and f.hand==hand and (f.power==bank if early_release else f.power>=bank)
			_check(intact and f.cast==0.,"skill never consumes stored punch %d"%skin)
			if not early_release:
				_check(f.power==1. and f.charging,"hold through end of cast %d"%skin)
				game.control(0,Vector3.ZERO,Arena.UP)
				game.tick(DT)
			_check(f.punch_pending and f.hand==-hand and not f.charging and
				is_equal_approx(f.lunge_strength,smoothstep(.12,1.,bank if early_release else 1.)),
				"release at stored power %d during=%s"%[skin,early_release])
			_tick(game,62)
			_check(f.fist==0 and f.hand==-hand and not f.charge_armed,"no duplicate punch %d"%skin)
	var ice := _arena()
	ice.set_skin(0,3)
	ice.control(0,Vector3.ZERO,Arena.DOWN,Vector3.RIGHT)
	_tick(ice,36)
	ice.control(0,Vector3.ZERO,Arena.SKILL,Vector3.RIGHT)
	_tick(ice,6)
	ice.control(0,Vector3.ZERO,Arena.CANCEL)
	_tick(ice,36)
	_check(ice.players[0].power==0 and ice.players[0].fist==0,"pause cancels pending charge safely during cast")

func _test_skill_volumes() -> void:
	_check(Arena.CAST_DELAY[3] >= 20*DT and Arena.CAST_DELAY[3] < Arena.CAST_LENGTH[3], "ice cone has an extended visible tell")
	# Test both the warning helper and the actual contact path in clear air.
	var cases := [
		[0, Vector3(1.0,3.8,0.0), Vector3(3.5,3.0,0.0)],
		[2, Vector3(3.3,2.1,0.0), Vector3(2.0,2.5,0.0)],
		[3, Vector3(12.0,1.38,0.0), Vector3(4.0,0.80,0.80)],
		[5, Vector3(3.5,3.0,0.0), Vector3(1.0,1.6,0.0)]
	]
	for sample in cases:
		var game := _arena(3)
		var f := game.players[0]
		game.set_skin(0,sample[0])
		f.p = Vector3.UP*8.0
		f.facing = Vector3.RIGHT
		f.grounded = false
		var inside := game.players[1]
		var outside := game.players[2]
		inside.p = f.p+sample[1]
		outside.p = f.p+sample[2]
		_check(Arena.skill_contains(f,inside) and not Arena.skill_contains(f,outside), "3D skill warning %d" % f.skin)
		game._release_skill(f)
		_check(inside.hp>0 and outside.hp==0 and f.cast_hits==1, "3D damage volume matches warning %d" % f.skin)
	var game := _arena(3)
	var devil := game.players[0]
	game.set_skin(0,1)
	devil.facing = Vector3.RIGHT
	devil.p = Vector3.UP*8.0
	devil.grounded = false
	game.players[1].p = Vector3(2.0,8.8,0.0)
	game.players[2].p = Vector3(2.0,9.5,2.4)
	_check(Arena.skill_contains(devil,game.players[1]) and not Arena.skill_contains(devil,game.players[2]),
		"piercing lane is round in cross section")
	game._release_skill(devil)
	devil.cast_length = Arena.CAST_LENGTH[1]
	devil.cast = devil.cast_length-Arena.DEVIL_START-Arena.DEVIL_RUN*0.5
	game._devil_step(devil,DT)
	_check(devil.cast_hits==1 and game.players[1].pull_vector.y < -.7 and game.players[2].pull_left==0,
		"vertical attraction obeys the widening cone")
	for air in [false,true]:
		game = _arena(4)
		game.set_skin(0,4)
		var caster := game.players[0]
		caster.grounded = not air
		caster.p = Vector3.UP*6.0
		game._release_skill(caster)
		var cloud := game.clouds[0]
		var center := caster.p + (Vector3.UP if air else Vector3.ZERO)
		_check(cloud.airborne==air and cloud.p==center, "poison stays at its actual release altitude, airborne=%s" % air)
		game.players[1].p = center+Vector3(0.0,2.2,0.0)
		game.players[2].p = center+Vector3(0.0,-2.5,0.0)
		game.players[3].p = center+Vector3(2.8,1.5,0.0)
		game._poison(DT)
		_check(game.players[1].hp==7 and game.players[2].hp==(7 if air else 0) and game.players[3].hp==0,
			"poison upper cap, lower half and curved side, airborne=%s" % air)


func _test_jump() -> void:
	var game := _arena()
	var f := game.players[0]
	game.control(0, Vector3.ZERO, Arena.JUMP)
	game.tick(DT)
	_check(is_equal_approx(f.v.y + 27.8*DT, 14.8), "first jump impulse")
	_tick(game, 31)
	var first_peak := f.p.y
	_check(not f.grounded and f.jumps == 1 and first_peak > 3.75, "first jump clears a high ridge")
	game.control(0, Vector3.ZERO, Arena.JUMP)
	game.tick(DT)
	var second := f.v.y
	_check(f.jumps == 0 and is_equal_approx(second + 27.8*DT, 13.15), "second jump impulse")
	game.control(0, Vector3.ZERO, Arena.JUMP)
	game.tick(DT)
	_check(f.v.y < second and f.jumps == 0, "third jump refused")
	_tick(game, 26)
	_check(f.p.y > first_peak + 2.90, "double jump reaches a higher apex")
	_tick(game, 55)
	_check(f.grounded and f.jumps == 2 and is_equal_approx(f.p.y, Arena.level(f.p)), "landing restores jumps")


func _test_pads_and_edges() -> void:
	_check(Arena.Terrain.PADS.size() == 3, "three springboards")
	for pad: Vector2 in Arena.Terrain.PADS:
		var game := _arena()
		var f := game.players[0]
		_place(f, pad.x, pad.y)
		game.tick(DT)
		_check(not f.grounded and f.jumps == 1 and f.v.y > 17.0, "springboard launch and air jump")
		_tick(game, 38)
		_check(f.p.y - Arena.level(f.p) > 5.5, "springboard reaches above the mesas")
		_tick(game, 52)
		_check(f.grounded and not f.pad_ready, "standing on a pad cannot retrigger it")
		_place(f, pad.x + 2.0, pad.y)
		game.tick(DT)
		_check(f.grounded and f.pad_ready, "leaving the wider pad rearms it")
		_place(f, pad.x + 1.5, pad.y)
		game.tick(DT)
		_check(f.v.y > 17.0, "returning to the wider rim activates the pad")

	var edge := Arena.Terrain.RADIUS
	# Stand on the extra land in every direction, then step off its true edge.
	for i in 16:
		var radial := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 16)
		var island := _arena()
		var runner := island.players[0]
		_place(runner, radial.x * (edge - 0.3), radial.z * (edge - 0.3))
		island.tick(DT)
		var on_rim := runner.grounded and is_equal_approx(runner.p.y, Arena.level(runner.p))
		island.control(0, radial, 0)
		_tick(island, 6)
		_check(on_rim and not runner.grounded and Arena.flat(runner.p).length() > edge, "rim crossing %d" % i)
	var game := _arena()
	var f := game.players[0]
	_place(f, edge - 0.03, 0)
	game.tick(DT)
	_check(f.grounded, "inside rim has a floor")
	_place(f, edge + 0.03, 0)
	game.tick(DT)
	_check(not f.grounded and f.dead <= 0, "outside rim starts a fall")
	game.control(0, Vector3.LEFT, Arena.JUMP)
	_tick(game, 15)
	_check(f.p.x < edge and f.dead <= 0 and f.p.y > Arena.level(f.p), "air jump can rescue a ring-out")
	game = _arena()
	f = game.players[0]
	_place(f, edge + 0.005, 0)
	f.p.y -= 1.0
	f.grounded = false
	game.control(0, Vector3.LEFT, 0)
	_tick(game, 4)
	_check(f.p.x > edge and not f.grounded, "a low fall cannot pass through the cliff")
	_tick(game, 22)
	_check(f.dead <= 0 and f.p.y < -2.15 and Arena.Terrain.SEA_LEVEL <= -6.0, "deep water leaves time to recover below the old boundary")
	_tick(game, 27)
	_check(f.dead > 0 and f.p.y <= Arena.Terrain.SEA_LEVEL, "fall below sea level")


func _climb_crate(top: AABB, double_jump: bool) -> void:
	var game := _arena()
	var f := game.players[0]
	var face := top.position.z
	var name := "double crate" if double_jump else "single crate"
	_place(f, top.get_center().x, face - 1.15)
	game.control(0, Vector3.BACK, 0)
	_tick(game, 15)
	_check(f.grounded and is_equal_approx(f.p.z, face - Arena.Cover.BODY_RADIUS), name + " blocks walking")
	# Keep pushing into the wall while jumping. Release once the feet clear the lip.
	game.control(0, Vector3.BACK, Arena.JUMP)
	var released := false
	var peak := f.p.y
	for frame in 92:
		if double_jump and frame == 28:
			game.control(0, Vector3.BACK, Arena.JUMP)
		if not released and f.p.z >= face + 0.12:
			game.control(0, Vector3.ZERO, 0)
			released = true
		game.tick(DT)
		peak = maxf(peak, f.p.y)
	_check(peak > top.end.y, "%s jump clears top (peak %.2f)" % [name, peak])
	_check(f.grounded and Arena.Cover.within(top, f.p) and is_equal_approx(f.p.y, top.end.y),
		"%s landing at %s" % [name, f.p])
	if not released:
		return
	game.control(0, Vector3.BACK, 0)
	_tick(game, 21)
	_check(not f.grounded and f.v.y < 0 and f.p.y > Arena.level(f.p), name + " walk off into free fall")
	game.control(0, Vector3.ZERO, 0)
	_tick(game, 48)
	_check(f.grounded and is_equal_approx(f.p.y, Arena.level(f.p)), name + " walk off lands on grass")


func _test_cover() -> void:
	var single: AABB = Arena.Cover.Forts.BLOCKS[0]
	var stack: AABB = Arena.Cover.Forts.BLOCKS[2]
	_climb_crate(single, false)
	_climb_crate(stack, true)
	# The same separation that follows a slope must not snap a runner off a ledge.
	var pair := _arena(2)
	var edge := pair.players[0]
	edge.p = Vector3(single.end.x - 0.05, single.end.y, single.get_center().z)
	pair.players[1].p = edge.p + Vector3.LEFT * 0.10
	for i in 5:
		var old:=edge.p
		pair.tick(DT)
		_check(edge.p.distance_to(old)<.141,"no sudden displacement off the crate")
		if not edge.grounded: break
	_check(edge.p.x > single.end.x and not edge.grounded and is_equal_approx(edge.p.y, single.end.y),
		"pushed off a crate, the fighter starts a fall at the height of the lip")
	# A diagonal through one corner is short enough for a normal punch.
	for blocked in [true, false]:
		var duel := _arena(2)
		var a := duel.players[0]
		var b := duel.players[1]
		var corner := single.position - (Vector3.ZERO if blocked else Vector3(0.5, 0, 0.5))
		_place(a, corner.x - 0.65, corner.z + 0.87)
		_place(b, corner.x + 0.87, corner.z - 0.65)
		var face := Arena.flat(b.p - a.p).normalized()
		_check(Arena.Cover.blocked(a.p + Vector3.UP, b.p + Vector3.UP) == blocked, "crate corner line of sight")
		duel.control(0, Vector3.ZERO, PUNCH, face)
		_tick(duel,1+JAB)
		_check((b.hp == 0) == blocked, "crate blocks a punch only when between fighters")

	var game := _arena()
	var f := game.players[0]
	var bridge: AABB = Arena.Cover.Forts.BLOCKS[8]
	_place(f, 10.5, 0)
	game.control(0, Vector3.RIGHT, 0)
	var passed := true
	for frame in 43:
		game.tick(DT)
		passed = passed and f.grounded and is_equal_approx(f.p.y, Arena.level(f.p))
	_check(passed and f.p.x > bridge.end.x + 0.55, "pass beneath the bridge from side to side")
	game = _arena()
	f = game.players[0]
	_place(f, bridge.get_center().x, 0)
	var prize := Arena.Drop.new()
	prize.kind = Arena.HAMMER
	prize.life = 15
	prize.p = Vector3(f.p.x, bridge.end.y, 0)
	game.drops.append(prize)
	game.tick(DT)
	_check(f.hammer == 0.0 and prize.delay == 0, "a bridge pickup cannot be taken from the underpass")
	game.control(0, Vector3.ZERO, Arena.JUMP)
	var high := f.p.y
	for frame in 60:
		game.tick(DT)
		high = maxf(high, f.p.y)
	_check(is_equal_approx(high + Arena.Cover.BODY_HEIGHT, bridge.position.y) and f.grounded,
		"bridge underside stops a jump without lifting the player onto the deck")
	_check(f.hammer == 0.0 and prize.delay == 0, "jumping into the underside leaves the pickup on deck")
	_place(f, bridge.get_center().x, 6.7)
	game.control(0, Vector3.FORWARD, 0)
	_tick(game, 49)
	_check(absf(f.p.z) < 0.55 and f.grounded and is_equal_approx(f.p.y, bridge.end.y),
		"run across the top of the bridge, reached %s" % f.p)
	_check(f.held < 0 and f.hammer > 0 and prize.delay > 0, "crossing the deck activates the hammer")
	for sign_z: float in [-1.0, 1.0]:
		game = _arena()
		f = game.players[0]
		_place(f, bridge.get_center().x, 0)
		game.control(0, Vector3.BACK * sign_z, 0)
		_tick(game, 32)
		_check(f.grounded and is_equal_approx(f.p.z * sign_z, 3.26 - Arena.Cover.BODY_RADIUS)
			and is_equal_approx(f.p.y, Arena.level(f.p)), "bridge pier stops a runner below the deck at %s" % f.p)


func _test_petal_walls() -> void:
	for index: int in Arena.Cover.Forts.PETALS:
		var wall: AABB = Arena.Cover.Forts.BLOCKS[index]
		var buried := true
		for j in 21:
			for i in 41:
				var p := wall.position+wall.size*Vector3(i*.025, 0, j*.05)
				buried=buried and Arena.level(p)>=wall.position.y and Arena.level(p)<wall.end.y
		_check(buried, "north wall base "+str(index))
		for dir: Vector3 in [Vector3.FORWARD,Vector3.BACK]:
			var game:=_arena()
			var f:=game.players[0]
			var side := wall.end.z if dir.z<0. else wall.position.z
			_place(f,wall.get_center().x,side-dir.z*1.05)
			game.control(0,dir,0)
			_tick(game,15)
			_check(is_equal_approx(f.p.z,side-dir.z*Arena.Cover.BODY_RADIUS),"north wall blocks "+str(index))
			game.control(0,dir,Arena.JUMP)
			var crossed := false
			for i in 90:
				game.tick(DT)
				if not crossed and (f.p.z-side)*dir.z>0.:
					crossed = true
					game.control(0,Vector3.ZERO,0)
			_check(crossed and f.grounded and is_equal_approx(f.p.y,wall.end.y),"jump onto north wall %d %s, got %s" % [index,dir,f.p])
	var game:=_arena()
	var f:=game.players[0]
	_place(f,0.,-10.)
	game.control(0,Vector3.FORWARD,0)
	_tick(game,49)
	_check(f.grounded and f.p.z<-16. and is_equal_approx(f.p.y,3.65),"north aisle "+str(f.p))

func _test_fort() -> void:
	var fort: AABB = Arena.Cover.Forts.BLOCKS[3]
	var stair: AABB = Arena.Cover.Forts.BLOCKS[6]
	var game := _arena()
	var f := game.players[0]
	_place(f, stair.end.x + 1.4, stair.get_center().z)
	game.control(0, Vector3.LEFT, 0)
	_tick(game, 14)
	_check(is_equal_approx(f.p.x, stair.end.x + Arena.Cover.BODY_RADIUS), "front stair blocks walking")
	# Two separate grounded jumps reach the battlement via the gate.
	for surface: AABB in [stair, fort]:
		game.control(0, Vector3.LEFT, Arena.JUMP)
		for frame in 70:
			game.tick(DT)
			if f.p.x <= surface.get_center().x:
				game.control(0, Vector3.ZERO, 0)
				_tick(game, 69 - frame)
				break
		_check(f.grounded and is_equal_approx(f.p.y, surface.end.y) and Arena.Cover.within(surface, f.p),
			"fort stair route lands at %.2f m, reached %s" % [surface.end.y, f.p])
	game.control(0, Vector3.BACK, 0)
	_tick(game, 14)
	game.control(0, Vector3.RIGHT, 0)
	_tick(game, 36)
	var wall: AABB = Arena.Cover.Forts.BLOCKS[5]
	_check(f.grounded and is_equal_approx(f.p.y, fort.end.y) and
		is_equal_approx(f.p.x, wall.position.x - Arena.Cover.BODY_RADIUS), "solid raised parapet beside gate")


func _test_dash() -> void:
	var game := _arena()
	var f := game.players[0]
	game.control(0, Vector3.RIGHT, Arena.DASH)
	_tick(game, 8)
	_check(f.p.x > 2.9 and f.cooldown > 0.55 and f.cooldown < 0.60, "fast dash with shorter cooldown")
	game.control(0, Vector3.ZERO, 0)
	_tick(game, 8)
	game.control(0, Vector3.LEFT, Arena.DASH)
	_check(f.dash <= 0, "dash cooldown blocks repeat")
	game.control(0, Vector3.ZERO, 0)
	_tick(game, 65)
	game.control(0, Vector3.LEFT, Arena.DASH)
	_check(f.dash > 0 and f.dash_dir == Vector3.LEFT, "dash recharges")
	game = _arena(2)
	game.control(0, Vector3.ZERO, PUNCH, Vector3.RIGHT)
	_tick(game,JAB-1)
	game.control(1, Vector3.RIGHT, Arena.DASH)
	_tick(game,2)
	_check(game.players[1].hp == 0, "dash can dodge a punch")


func _test_punches() -> void:
	var game := _arena(2)
	game.control(0, Vector3.RIGHT, PUNCH)
	_tick(game,JAB)
	_check(game.players[1].hp == 0 and game.players[0].punch_pending, "jab waits nine frames from the initial pose")
	game.tick(DT)
	var jab := game.players[1].hp
	var force := game.players[1].v.x
	_check(jab > 0 and force > 0 and game.players[0].damage == jab, "tap hits and knocks back")
	game = _arena(2)
	game.control(0, Vector3.ZERO, Arena.DOWN, Vector3.RIGHT)
	_tick(game, 1)
	_check(game.players[1].hp == 0 and game.players[0].punch_pending and
		Arena.punch_pose(game.players[0]).x==0, "press begins anticipation without damage")
	_tick(game,JAB)
	_check(game.players[1].hp==jab and Arena.punch_pose(game.players[0]).x==1,
		"damage coincides with full extension")
	_tick(game, 29-JAB)
	_check(game.players[0].charging and game.players[1].hp == jab, "hold winds up second strike")
	game.control(0, Vector3.ZERO, Arena.UP)
	_tick(game,HEAVY)
	_check(game.players[1].hp==jab and game.players[0].punch_pending,"heavy waits sixteen frames")
	game.tick(DT)
	_check(game.players[1].hp > jab and game.players[1].v.x > force, "charged punch is stronger")
	_check(not game.players[0].charging and game.players[0].recovery > 0, "punch recovery")
	game = _arena(2)
	game.control(0, Vector3.ZERO, Arena.DOWN, Vector3.RIGHT)
	_tick(game, 600)
	var f:=game.players[0]
	_check(game.players[1].hp==jab and f.charging and f.power==1.0 and f.fist<=0,"ten seconds at full power without an automatic punch")
	game.control(0,Vector3.ZERO,Arena.UP,Vector3.RIGHT)
	_tick(game,1+HEAVY)
	_check(game.players[1].hp==2*jab+22 and not f.charging and f.power==0,"full punch on release")
	_tick(game,90)
	_check(f.damage==2*jab+22 and not f.charge_armed,"a single release cannot retrigger")
	game=_duel(0,-3.4)
	f=game.players[0]
	game.control(0,Vector3.ZERO,Arena.DOWN,Vector3.RIGHT)
	_tick(game,60)
	game.control(0,Vector3.LEFT,0,Vector3.LEFT)
	_tick(game,7)
	_check(f.power==1 and f.facing==Vector3.LEFT and f.v.x< -7.5,"can move and turn with a stored heavy punch")
	game.control(0,Vector3.ZERO,Arena.UP,Vector3.LEFT)
	_tick(game,1+HEAVY)
	_check(game.players[1].hp==jab+22 and f.facing==Vector3.LEFT,"uses facing at release")
	game=_duel(0,Arena.FIST_RANGE[0]+0.4)
	f=game.players[0]
	game.control(0,Vector3.ZERO,Arena.DOWN,Vector3.RIGHT)
	_tick(game,75)
	game.control(0,Vector3.ZERO,Arena.CANCEL)
	_tick(game,1)
	game.control(0,Vector3.ZERO,Arena.UP)
	_tick(game,5)
	_check(not f.charging and f.power==0 and f.damage==0 and f.fist==0,"cancel does not discharge")
	game=_arena()
	f=game.players[0]
	game.control(0,Vector3.ZERO,Arena.DOWN,Vector3.RIGHT)
	_tick(game,17)
	var partial:=f.power
	game.control(0,Vector3.LEFT,Arena.DASH,Vector3.RIGHT)
	_tick(game,4)
	_check(partial>0 and f.power>partial and f.power<1 and f.dash>0 and f.facing==Vector3.RIGHT,"windup continues through backward dodge")
	game.control(0,Vector3.ZERO,0,Vector3.RIGHT)
	_tick(game,54)
	_check(f.dash<=0 and f.power==1 and f.charging and f.holding and f.fist==0,"still held at full power after dash")
	game.control(0,Vector3.RIGHT,Arena.DASH)
	_tick(game,2)
	_check(f.charging and f.power==1 and f.dash>0,"second dash preserves full power")
	for gap in [3.5,4.45]:
		game=_duel(0,gap)
		f=game.players[0]
		game.control(0,Vector3.ZERO,Arena.DOWN,Vector3.LEFT)
		_tick(game,80)
		game.control(0,Vector3.RIGHT,Arena.DASH,Vector3.RIGHT)
		_tick(game,1)
		_check(f.charging and f.power==1.0 and f.damage==0,"dash never fires a stored punch")
		game.control(0,Vector3.ZERO,Arena.UP,Vector3.RIGHT)
		_tick(game,CHARGED_RUSH)
		_check(f.damage==0 and f.punch_pending,"fully charged rush prepares for twelve frames")
		game.tick(DT)
		_check(f.damage==jab+22+8 and not f.charging and f.power==0,"charged rush hits once at full power even on delayed contact")
	game = _arena(2)
	_place(game.players[1], Arena.FIST_RANGE[0]+0.35, 0)
	game.control(0, Vector3.ZERO, Arena.DOWN, Vector3.RIGHT)
	_tick(game, 23)
	game.control(0, Vector3.ZERO, Arena.UP, Vector3.RIGHT)
	_tick(game,1+HEAVY)
	_check(game.players[0].strike_reach == Arena.REACH[1] and game.players[1].hp > 0,
		"releasing a heavy punch reaches beyond the light punch")


func _test_timing() -> void:
	for escaping in [false,true]:
		var duel := _duel(0,Arena.FIST_RANGE[0]+(-.34 if escaping else .35))
		if escaping:
			duel.players[1].v=Vector3.RIGHT*Arena.RUN_SPEED[1]
		duel.control(0,Vector3.ZERO,PUNCH,Vector3.RIGHT)
		duel.control(1,Vector3.RIGHT if escaping else Vector3.LEFT,0)
		_tick(duel,JAB)
		_check(duel.players[1].hp == 0,"no early damage while crossing reach")
		duel.tick(DT)
		_check((duel.players[1].hp == 0)==escaping,"contact uses current positions, escaping=%s"%escaping)
	var game := _arena(2)
	var f := game.players[0]
	game.control(0,Vector3.ZERO,PUNCH,Vector3.RIGHT)
	_tick(game,5)
	game.control(1,Vector3.ZERO,Arena.THROW_BTN,Vector3.LEFT)
	_tick(game,JAB)
	_check(f.hp == 14 and not f.punch_pending and f.damage==0,"throw interrupts an uncommitted jab")
	game = _arena(2)
	f = game.players[0]
	game.control(0,Vector3.ZERO,PUNCH,Vector3.RIGHT)
	_tick(game,1+JAB+3)
	_check(f.fist>0 and f.recovery>0,"second input is made during recovery")
	game.control(0,Vector3.ZERO,PUNCH,Vector3.RIGHT)
	_tick(game,24)
	_check(f.combo==2 and f.damage==2*Arena.FIST_DAMAGE[0],"buffered tap starts exactly one follow-up")
	for skin in Arena.COUNT:
		var duel := _duel(skin,1.8)
		var attacker := (skin+1)%Arena.COUNT
		_hide_devil(duel,skin)
		duel.control(attacker,Vector3.ZERO,PUNCH,Vector3.LEFT)
		# Start the jab early enough to land inside even the shortest tell.
		var lead := maxi(0,1+JAB-roundi(Arena.CAST_DELAY[skin]/DT))
		_tick(duel,lead)
		duel.control(skin,Vector3.ZERO,Arena.SKILL,Vector3.RIGHT)
		_tick(duel,1+JAB-lead)
		var caster := duel.players[skin]
		_check(caster.hp == Arena.FIST_DAMAGE[attacker] and caster.cast_pending and
			caster.stun == 0 and caster.v.is_zero_approx(), "jab damages without breaking skill armor %d" % skin)
		var cast := caster.cast
		_tick(duel, 1)
		_check(caster.cast == cast and caster.cast_pending, "hit stop pauses skill preparation %d" % skin)
		if skin==3:
			_tick(duel,16)
			duel.control(skin,Vector3.ZERO,Arena.SKILL_UP,Vector3.RIGHT)
		_tick(duel, 38)
		_check(caster.damage > 0 and not caster.cast_pending and caster.cast == 0, "armored skill finishes %d" % skin)


func _test_armor() -> void:
	# Let each skill land while the opponent is winding up a rocket punch.
	for skin in Arena.COUNT:
		var duel := _arena(2)
		duel.set_skin(0, skin)
		duel.set_skin(1, 2)
		var target := duel.players[1]
		var start := target.p
		_hide_devil(duel,0)
		duel.control(0, Vector3.ZERO, Arena.SKILL, Vector3.RIGHT)
		_tick(duel, 8 if skin == 3 else 3)
		duel.control(1, Vector3.ZERO, Arena.SKILL, Vector3.LEFT)
		for frame in 17:
			if skin==3 and frame==14:
				duel.control(0,Vector3.ZERO,Arena.SKILL_UP,Vector3.RIGHT)
			duel.tick(DT)
			if target.hp > 0:
				break
		_check(target.hp == [22, 23, 35, 16, 7, 14][skin] and target.cast_pending,
			"skill damage against armor %d" % skin)
		_check(target.stun == 0 and target.frozen == 0 and target.pull_left == 0 and
			target.p == start and target.v.is_zero_approx(), "no launch, stun, ice or attraction from skill %d" % skin)
		if skin == 4:
			_check(target.hitstop == 0 and duel.players[0].hitstop == 0, "toxin does not stop either fighter")
	var game := _arena(2)
	var f := game.players[1]
	game.set_skin(1, 2)
	game.control(1, Vector3.ZERO, Arena.SKILL, Vector3.LEFT)
	game.tick(DT)
	game.control(0, Vector3.ZERO, Arena.THROW_BTN, Vector3.RIGHT)
	game.tick(DT)
	_check(f.cast_pending and f.hp == 0 and f.grounded and game.players[0].throw_cd < 0.5, "cannot grab armored caster")
	game = _arena(2)
	game.set_skin(0, 1)
	game.set_skin(1, 2)
	f = game.players[1]
	_place(f, 2.1, .89)
	_hide_devil(game,0)
	game.control(0, Vector3.ZERO, Arena.SKILL, Vector3.RIGHT)
	game.control(1, Vector3.ZERO, Arena.SKILL, Vector3.LEFT)
	_tick(game, 15)
	_check(f.cast_pending and f.pull_left == 0 and is_equal_approx(f.p.z, .89) and
		game.players[0].cast_hits == 0, "outer devil pull cannot catch an armored caster")
	game = _arena(2)
	game.set_skin(1, 4)
	f = game.players[1]
	game.control(1, Vector3.ZERO, Arena.SKILL, Vector3.LEFT)
	_tick(game, 11)
	game.control(0, Vector3.ZERO, Arena.THROW_BTN, Vector3.RIGHT)
	game.tick(DT)
	_check(not f.cast_pending and f.hp == 14 and f.stun > 0 and f.v.y > 8, "armor ends as the skill releases")
	game = _arena(2)
	game.set_skin(1, 2)
	f = game.players[1]
	f.hp = 99
	game.control(0, Vector3.ZERO, PUNCH, Vector3.RIGHT)
	game.control(1, Vector3.ZERO, Arena.SKILL, Vector3.LEFT)
	_tick(game, 1 + JAB)
	_check(f.hp == 99 + Arena.FIST_DAMAGE[0] and f.dead == 0 and f.cast_pending and f.cast > 0 and
		game.players[0].score == 0, "skill armor persists as damage climbs beyond 100%")


func _test_hitstop() -> void:
	var game := _arena(4)
	var a := game.players[0]
	var b := game.players[1]
	_place(game.players[2], 0.9, -2.1)
	# Keep the thrower outside the expanded search cone of player three.
	_place(game.players[3], -1.88, -.40)
	game.control(0, Vector3.ZERO, PUNCH, Vector3.RIGHT)
	game.tick(DT)
	game.control(2, Vector3.ZERO, PUNCH, Vector3.BACK)
	_tick(game, JAB)
	_check(is_equal_approx(a.hitstop, 3 * DT) and is_equal_approx(b.hitstop,2*DT), "light contact stops receiver for one less frame")
	var first := a.p
	var second := b.p
	var cloud := Arena.Cloud.new()
	cloud.owner = 3
	cloud.p = Vector3.RIGHT * 0.9
	game.clouds.append(cloud)
	var bomb := Arena.Bomb.new()
	bomb.owner = 3
	bomb.end = cloud.p
	game.control(3, Vector3.ZERO, Arena.THROW_BTN, Vector3.RIGHT)
	game.tick(DT)
	_check(a.p == first and b.p == second and a.hitstop>0 and b.hitstop>0 and
		a.hp==0 and b.hp==15 and game.players[2].damage==0 and game.players[3].throw_cd<.5,
		"jab, throw and poison cannot affect either stopped fighter")
	# The victim resumes a tick earlier. The attacker is still protected.
	bomb.age = Arena.BOMB_FUSE - DT * 0.5
	game.bombs.append(bomb)
	game.tick(DT)
	_check(a.p==first and b.p!=second and a.hitstop>0 and a.hp==0 and b.hp==15+Arena.BLAST_DAMAGE and game.bombs.is_empty(),
		"only the receiver has resumed movement and can take blast damage")
	cloud.pulse = 0
	game.tick(DT)
	_check(a.hitstop==0 and b.hitstop>0 and a.hp==7 and a.p!=first, "attacker resumes movement and becomes vulnerable")
	game = _arena(3)
	a = game.players[0]
	for i in [1, 2]:
		_place(game.players[i], 2.0, 0.85 if i == 1 else -0.85)
	a.hammer = 1.0
	game.control(0, Vector3.ZERO, PUNCH, Vector3.RIGHT)
	_tick(game, 1 + HEAVY)
	_check(is_equal_approx(a.hitstop, 5 * DT) and is_equal_approx(game.players[1].hitstop,3*DT) and
		game.players[1].hitstop == game.players[2].hitstop and a.damage == 54, "both heavy victims have shorter impact stops")
	_tick(game, 4)
	_check(a.hitstop > 0 and game.players[2].hitstop == 0, "heavy victims move before attacker")
	game.tick(DT)
	_check(a.hitstop == 0 and game.players[2].hitstop == 0, "heavy stop ends on time")
	game = _arena(3)
	game.set_skin(0, 1)
	a = game.players[0]
	b = game.players[1]
	_place(b, 1.8, .72)
	_place(game.players[2], 3.8, 0.0)
	_hide_devil(game,0)
	game.control(0, Vector3.ZERO, Arena.SKILL, Vector3.RIGHT)
	for frame in 20:
		game.tick(DT)
		if game.players[2].hp > 0:
			break
	_check(b.hp == 0 and b.pull_left > 0 and game.players[2].hp == 23 and a.cast_hits == 2 and
		is_equal_approx(a.hitstop, 3 * DT), "outer suction still allows a pause on the first damaging contact")


func _test_dive() -> void:
	var game := _duel(0, 2.8)
	var f := game.players[0]
	game.control(0, Vector3.ZERO, Arena.JUMP)
	_tick(game, 18)
	var apex := f.p
	game.control(0, Vector3.ZERO, Arena.DIVE)
	game.tick(DT)
	_check(f.diving and f.dive_windup == Arena.DIVE_WINDUP and f.v.is_zero_approx(), "dive signals before falling")
	_tick(game, 13)
	_check(f.diving and f.dive_windup > 0 and f.p == apex and game.players[1].hp == 0, "fourteen frames of anticipation")
	game.tick(DT)
	_check(f.diving and f.dive_windup == 0 and f.v.y < -22, "fast fall after windup")
	for frame in 9:
		if f.grounded:
			break
		game.tick(DT)
	_check(f.grounded and not f.diving and game.players[1].hp >= 20 and
		is_equal_approx(f.hitstop, 5 * DT) and f.dive_recovery == Arena.DIVE_RECOVERY, "slam lands into heavy stop and recovery")
	var landing := f.p
	game.control(0, Vector3.RIGHT, Arena.JUMP | Arena.DASH | PUNCH | Arena.SKILL | Arena.THROW_BTN)
	_tick(game, ceili(Arena.DIVE_RECOVERY/DT)-1)
	_check(f.dive_recovery > 0 and f.p == landing and f.fist == 0 and f.cast == 0 and
		f.dash == 0 and f.throw_cd == 0 and f.grounded, "landing recovery prevents attacks, dodges, jumps and movement")
	game.tick(DT)
	_check(f.dive_recovery == 0 and f.recovery == 0 and f.dash == 0 and f.grounded,
		"landing recovery and impact pause run together without a residual punch cooldown")
	game.control(0, Vector3.RIGHT, Arena.DASH)
	game.tick(DT)
	_check(f.dive_recovery == 0 and f.dash > 0 and f.p.x > landing.x, "movement resumes after landing recovery")
	game = _arena(2)
	f = game.players[0]
	game.control(0, Vector3.ZERO, Arena.JUMP)
	_tick(game, 4)
	game.control(0, Vector3.ZERO, Arena.DIVE)
	game.control(1, Vector3.ZERO, PUNCH, Vector3.LEFT)
	_tick(game, 1 + JAB)
	_check(f.hp > 0 and not f.diving and f.dive_windup == 0, "a jab interrupts the dive tell")
	_tick(game, 50)
	_check(f.dive_recovery == 0 and f.damage == 0, "interrupted dive cannot slam on landing")


func _test_duplicate_skins() -> void:
	var swapping := _arena(2)
	swapping.control(0, Vector3.ZERO, Arena.SKILL, Vector3.RIGHT)
	swapping.tick(DT)
	_check(swapping.players[0].cast_pending, "bot skill starts before late join")
	swapping.set_skin(0,3)
	_tick(swapping,20)
	_check(swapping.players[0].cast == 0 and not swapping.players[0].cast_pending and
		swapping.players[1].hp == 0, "new fighter cannot inherit the previous fighter's pending hit")
	for skin in Arena.COUNT:
		var game := _arena(2)
		for i in 2:
			game.set_skin(i, skin)
		var f := game.players[0]
		var target := game.players[1]
		game.set_skin(-1, 0)
		game.set_skin(Arena.COUNT, 2)
		game.set_skin(0, -1)
		game.set_skin(1, Arena.COUNT)
		_check(f.id == 0 and target.id == 1 and f.skin == skin and target.skin == skin and
			is_equal_approx(f.strike_reach, Arena.FIST_RANGE[skin]) and f.strike_angle == Arena.FIST_ANGLE[skin],
			"skin selection leaves slots and initial reach intact %d" % skin)
		_place(target, Arena.FIST_RANGE[skin] - 0.02, 0.0)
		game.control(0, Vector3.ZERO, PUNCH, Vector3.RIGHT)
		_tick(game, 1 + JAB)
		_check(target.hp == Arena.FIST_DAMAGE[skin] and target.attacker == 0, "mirrored skin jab %d" % skin)
		_tick(game, 28)
		game.control(0, Vector3.LEFT, 0)
		_tick(game, 11)
		_check(is_equal_approx(-f.v.x, Arena.RUN_SPEED[skin]), "skin controls run speed %d" % skin)
		var phases: Array[int] = []
		game.effect.connect(func(kind: int, _p: Vector3, who: int, value: int, _victim: int):
			if kind in [Arena.WINDUP, Arena.SPECIAL] and who == 0 and value == skin:
				phases.append(kind)
		)
		_hide_devil(game,0)
		game.control(0, Vector3.ZERO, Arena.SKILL, Vector3.RIGHT)
		game.tick(DT)
		_check(is_equal_approx(f.skill_cd, Arena.SKILL_CD[skin]) and is_equal_approx(f.cast, Arena.CAST_LENGTH[skin]),
			"skill timing uses skin %d" % skin)
		if skin==3:
			_tick(game,roundi(Arena.ICE_CHARGE_MIN/DT)-1)
			game.control(0,Vector3.ZERO,Arena.SKILL_UP,Vector3.RIGHT)
			game.tick(DT)
		else:
			_tick(game, roundi(Arena.CAST_DELAY[skin] / DT))
		_check(phases == [Arena.WINDUP, Arena.SPECIAL], "skill cues carry slot and skin %d" % skin)
		if skin == 1:
			_check(Arena.devil_running(f) and f.travel > 0, "devil moves outside slot one")
	var all := _arena(Arena.COUNT)
	for f in all.players:
		all.set_skin(f.id, 4)
		var angle := f.id * TAU / Arena.COUNT
		_place(f, cos(angle) * 2.2, sin(angle) * 2.2)
		all.control(f.id, Vector3.ZERO, Arena.SKILL)
	_tick(all, 11)
	var owners := {}
	for cloud in all.clouds:
		owners[cloud.owner] = true
	_check(owners.size() == 6 and all.clouds.size() == 6, "six independent poison clouds")
	for f in all.players:
		_check(f.hp == 14 and f.damage == 14 and f.hitstop == 0, "poison damages neighbors but spares its own slot %d" % f.id)
	if not all.clouds.is_empty():
		all.clouds.front().left = DT * 0.5
		all.tick(DT)
		_check(all.clouds.size() == 5, "one expiring cloud leaves the others active")


func _test_responsiveness() -> void:
	var game := _arena()
	var f := game.players[0]
	game.control(0,Vector3.RIGHT,0)
	_tick(game,4)
	_check(f.v.x>6.8 and f.v.x<7.9,"ease into the run, without a dead starting frame")
	game.control(0,Vector3.LEFT,0)
	_tick(game,5)
	_check(f.v.x< -5.8 and f.v.x> -8.7,"reverse smoothly within five frames")
	game.control(0,Vector3.ZERO,0)
	var released := f.p
	_tick(game,2)
	_check(f.v.x<-.4 and f.v.x> -2.8,"two braking frames still carry a little momentum")
	_tick(game,5)
	_check(Arena.flat(f.v).is_zero_approx() and f.p.distance_to(released)<.2,"come to rest without a long slide")
	game.control(0,Vector3.RIGHT,Arena.JUMP)
	_tick(game,7)
	game.control(0,Vector3.LEFT,0)
	_tick(game,6)
	_check(f.v.x<0 and not f.grounded,"reverse in the air")
	game = _arena(2)
	f = game.players[0]
	var g := game.players[1]
	game.control(0,Vector3.ZERO,Arena.DOWN,Vector3.RIGHT)
	_tick(game,1+JAB)
	_check(f.hitstop>g.hitstop and g.hitstop>0,"both stop, victim resumes first")
	game.control(0,Vector3.ZERO,Arena.UP | Arena.JUMP,Vector3.LEFT)
	_tick(game,3)
	_check(f.v.y>0 and not f.grounded,"queue a jump through the impact")
	_tick(game,30)
	_check(g.hp==Arena.FIST_DAMAGE[0] and not f.charging,"tap does not fire twice")
	game = _duel(0,Arena.FIST_RANGE[0]+0.44)
	game.control(0,Vector3.RIGHT,Arena.DASH | PUNCH)
	_tick(game,RUSH)
	_check(game.players[1].hp == 0 and game.players[0].punch_pending,"rush prepares for eight frames")
	game.tick(DT)
	_check(game.players[1].hp==Arena.FIST_DAMAGE[0]+8 and game.players[0].lunge>0,"punch during dash gains reach and damage")
	game = _duel(0,Arena.REACH[1]+0.70)
	game.control(0,Vector3.RIGHT,Arena.DASH | PUNCH)
	_tick(game,1)
	_check(game.players[1].hp == 0,"no premature hit outside dash punch range")
	_tick(game,10)
	_check(game.players[1].hp==Arena.FIST_DAMAGE[0]+8,"moving dash punch connects exactly once")


func _test_interactions() -> void:
	var game:=_arena(2)
	var g:=game.players[1]
	game.control(0,Vector3.ZERO,Arena.THROW_BTN,Vector3.RIGHT)
	_tick(game,1)
	_check(g.hp == 14 and g.v.x>15 and g.v.y>8,"close throw launches opponent")
	game=_duel(0,Arena.THROW_RANGE+0.15)
	game.control(0,Vector3.ZERO,Arena.THROW_BTN,Vector3.RIGHT)
	_tick(game,1)
	_check(game.players[1].hp == 0 and game.players[0].throw_cd<0.5,"whiff beyond throw range")
	game=_arena(2)
	game.control(0,Vector3.ZERO,Arena.JUMP)
	_tick(game,15)
	game.control(0,Vector3.ZERO,Arena.DIVE)
	_tick(game,1)
	game.control(0,Vector3.ZERO,Arena.JUMP)
	_tick(game,6)
	_check(not game.players[0].diving and game.players[0].v.y>0 and game.players[1].hp == 0,"double jump cancels dive")
	for heading in [Vector3.RIGHT,Vector3.LEFT]:
		game=_arena(2)
		game.control(0,Vector3.ZERO,PUNCH,heading,5.0)
		_tick(game,JAB)
		game.bombs.append(Arena.bomb_for(game.players[1],Vector3.LEFT,4.0))
		_tick(game,1)
		var b:=game.bombs[0]
		if heading==Vector3.RIGHT:
			_check(b.owner==0 and b.velocity.y>0 and b.end.x>b.start.x+Arena.BOMB_BAT_DISTANCE[0],
				"reflect changes bomb ownership and lifts from the actual contact point")
		else:
			_check(b.owner==1 and b.end.x<0,"a punch cannot reflect a bomb from behind")


func _test_contact_response() -> void:
	var game:=_duel(0,3.15)
	var f:=game.players[0]
	var start:=f.p
	game.control(0,Vector3.ZERO,PUNCH,Vector3.RIGHT)
	_tick(game,1+JAB)
	var contact_x := f.p.x
	_check(contact_x>start.x and contact_x<=Arena.ASSIST_DISTANCE[0] and f.recoil_velocity.x<0,"short step precedes impact recoil")
	_tick(game,8)
	var light:=f.p.x-contact_x
	_check(light< -0.045 and light> -0.15 and f.recoil_velocity==Vector3.ZERO,"bounded physical recoil with no residual drift")
	game=_duel(0,3.15)
	game.players[0].hammer=3.0
	game.control(0,Vector3.ZERO,PUNCH,Vector3.RIGHT)
	_tick(game,1+HEAVY)
	contact_x=game.players[0].p.x
	_tick(game,12)
	var heavy := game.players[0].p.x-contact_x
	_check(heavy<light and heavy> -0.3,"hammer recoils more strongly")
	game=_arena()
	game.control(0,Vector3.ZERO,PUNCH,Vector3.RIGHT)
	_tick(game,1+JAB+8)
	_check(game.players[0].p.x>=0,"a miss cannot kick the player back")
	game=_arena()
	game.control(0,Vector3.ZERO,Arena.USE)
	_give(game,Arena.BOMB)
	_tick(game,1)
	_check(game.bombs.size()==1 and game.players[0].held<0,"E buffered just before bomb pickup")
	game=_arena()
	f=game.players[0]
	f.hitstop=0.05
	var d:=Arena.Drop.new()
	d.p=f.p+Vector3.RIGHT*1.7
	d.kind=Arena.BOMB
	d.life=2.0
	game.drops.append(d)
	game.tick(DT)
	_check(f.held==Arena.BOMB and f.hitstop>0,"touch pickup during hitstop")


func _test_aim() -> void:
	var game := _arena(3)
	var f := game.players[0]
	_place(game.players[2], -1.6, 0)
	game.control(0, Vector3.FORWARD, PUNCH, Vector3.RIGHT)
	_tick(game,1+JAB)
	_check(f.v.z < 0 and f.facing == Vector3.RIGHT and game.players[1].hp > 0,
		"strafe while striking along the camera heading")
	_check(game.players[2].hp == 0, "closer target behind attacker is unharmed")
	game.control(0, Vector3.ZERO, 0, Vector3.LEFT)
	game.tick(DT)
	_check(f.facing == Vector3.RIGHT, "strike direction stays fixed during extension")
	_tick(game, 11)
	_check(f.facing == Vector3.LEFT, "new aim takes effect after extension")

	game = _arena(2)
	f = game.players[0]
	var target := game.players[1]
	game.control(0, Vector3.ZERO, PUNCH, Vector3.LEFT)
	_tick(game,1+JAB)
	_check(target.hp == 0 and f.facing == Vector3.LEFT, "no auto-turn toward a rear target")
	game = _arena(2)
	game.control(1, Vector3.ZERO, Arena.JUMP)
	_tick(game, 14)
	game.control(0, Vector3.ZERO, PUNCH, Vector3.RIGHT)
	_tick(game,1+JAB)
	_check(game.players[1].hp == 0 and not game.players[1].grounded, "jump over a real punch")


func _duel(skin: int, distance: float) -> Arena:
	var game := _arena()
	for f in game.players:
		f.dead = 999.0
	var caster := game.players[skin]
	var target := game.players[(skin + 1) % Arena.COUNT]
	caster.dead = 0.0
	target.dead = 0.0
	_place(caster, 0, 0)
	_place(target, distance, 0)
	return game


func _test_fighters() -> void:
	for skin in Arena.COUNT:
		var game := _duel(skin, -2.0)
		var f := game.players[skin]
		var target := game.players[(skin + 1) % Arena.COUNT]
		game.control(skin, Vector3.RIGHT, 0)
		_tick(game, 17)
		_check(is_equal_approx(f.v.x, Arena.RUN_SPEED[skin]), "run speed skin %d" % skin)
		# Sample the inside and outside of each fighter's attack cone clear of terrain.
		f.p = Vector3.UP * 6.0
		for kind in 3:
			var label := "skin %d, strike %d" % [skin, kind]
			var reach := Arena.reach_for(skin, kind)
			var arc := Arena.angle_for(skin, kind)
			for side in [-1, 1]:
				var angle := deg_to_rad(arc + side * 0.1)
				target.p = f.p + Vector3.RIGHT.rotated(Vector3.UP, angle) * 1.85
				_check(Arena.in_sector(f, target, kind, Vector3.RIGHT) == (side < 0), "angular limit " + label)
				target.p = f.p + Vector3.RIGHT * (reach + side * 0.002)
				_check(Arena.in_sector(f, target, kind, Vector3.RIGHT) == (side < 0), "reach limit " + label)
				var height:float = Arena.HEIGHT_LIMIT[kind]
				target.p = f.p + Vector3.RIGHT * 1.7 + Vector3.UP * (height + side * 0.002)
				_check(Arena.in_sector(f, target, kind, Vector3.RIGHT) == (side < 0), "vertical limit " + label)
			target.p = f.p + Vector3.LEFT * 1.6
			_check(not Arena.in_sector(f, target, kind, Vector3.RIGHT), "no rear hit " + label)
		game = _duel(skin, Arena.FIST_RANGE[skin] - 0.03)
		f = game.players[skin]
		target = game.players[(skin + 1) % Arena.COUNT]
		game.control(skin, Vector3.ZERO, PUNCH, Vector3.RIGHT)
		_tick(game,1+JAB)
		_check(target.hp == Arena.FIST_DAMAGE[skin] and is_equal_approx(f.strike_reach, Arena.FIST_RANGE[skin]),
			"actual jab damage and reach skin %d" % skin)


func _test_combo() -> void:
	var game := _duel(0, 1.8)
	var f := game.players[0]
	var target := game.players[1]
	for hit in range(1, 4):
		# Bring the opponent back into range without resetting the attacker's timers.
		_place(target, f.p.x + 1.8, 0)
		target.v = Vector3.ZERO
		var hp := target.hp
		game.control(0, Vector3.ZERO, PUNCH, Vector3.RIGHT)
		_tick(game,1+JAB)
		_check(f.combo == hit and f.combo_left > 0, "combo advances on hit %d" % hit)
		_check(target.hp - hp == Arena.FIST_DAMAGE[0] + (6 if hit == 3 else 0), "combo damage %d" % hit)
		if hit == 3:
			_check(target.v.x > 14, "finisher launches victim")
		_tick(game, 22)
	_tick(game, 60)
	_check(f.combo == 0 and f.combo_left == 0, "combo expires out of combat")


func _test_skills() -> void:
	for skin in Arena.COUNT:
		var game := _duel(skin, [-3.0, 4.1, 4.2, 7.2, 2.4, 5.25][skin])
		var f := game.players[skin]
		var target := game.players[(skin + 1) % Arena.COUNT]
		f.hp = 19
		_hide_devil(game,skin)
		game.control(skin, Vector3.ZERO, Arena.SKILL, Vector3.RIGHT)
		game.tick(DT)
		_check(f.cast > 0 and is_equal_approx(f.skill_cd, Arena.SKILL_CD[skin]) and f.facing == Vector3.RIGHT,
			"cast and cooldown skin %d" % skin)
		var delay := roundi((Arena.ICE_CHARGE_FULL if skin==3 else Arena.CAST_DELAY[skin])/DT)
		if delay>0:
			_tick(game,delay-1)
			_check(f.cast_pending and target.hp == 0 and game.clouds.is_empty() and f.p.x==0,
				"no movement or damage before skill release %d" % skin)
			if skin==3:
				game.control(skin,Vector3.ZERO,Arena.SKILL_UP,Vector3.RIGHT)
			game.tick(DT)
			_check(not f.cast_pending,"release on scheduled frame skin %d"%skin)
		match skin:
			0:
				_check(target.hp > 0 and target.v.x < -14.0, "radial shockwave reaches behind caster")
			1:
				_check(f.p.x>0 and f.p.x<.2 and target.hp == 0,"lunge starts with a small step")
				_tick(game,13)
				_check(f.p.x>5.0 and target.hp == 23 and f.shield>0,"lunge crosses and hits its target once")
			2:
				_check(target.hp == 35 and target.v.x > 17.0, "rocket punch damage and launch")
			3:
				_check(is_equal_approx(target.frozen,4.0) and target.hp == 16, "ice cone freezes distant target for four seconds")
			4:
				_check(game.clouds.size() == 1 and target.hp == 7 and f.hp == 19, "poison spares its caster")
			5:
				_check(target.v.x < -9.0 and target.hp > 0 and f.hp == 10, "heart pulls and removes nine percentage points")
		var cooldown := f.skill_cd
		game.control(skin, Vector3.ZERO, Arena.SKILL, Vector3.RIGHT)
		game.tick(DT)
		_check(f.skill_cd <= cooldown and f.skill_buffer <= 0 and (f.skill_cd < cooldown or f.hitstop > 0),
			"no repeat during cooldown skin %d" % skin)
		if skin == 3:
			var start := target.p
			game.control(target.id, Vector3.LEFT, Arena.DASH | Arena.JUMP | PUNCH)
			_tick(game, 20)
			_check(target.p.is_equal_approx(start) and target.dash == 0 and target.fist == 0, "frozen inputs are blocked")
			_tick(game, 210)
			_check(target.frozen>0 and target.p.is_equal_approx(start),"ice remains intact near the end of four seconds")
			_tick(game, 13)
			game.control(target.id,Vector3.LEFT,0)
			_tick(game, 4)
			_check(target.frozen == 0 and target.p.x < start.x, "movement resumes after thaw")
		if skin == 4:
			_tick(game, 22)
			_check(target.hp == 7, "poison does not pulse before 24 ticks")
			_tick(game, 1)
			_check(target.hp == 14, "poison recurs after exactly 0.4 seconds")
			_place(target, 5.0, 0)
			_tick(game, 175)
			_check(target.hp == 14 and game.clouds.is_empty(), "leaving poison stops damage and cloud expires")
		_tick(game, ceili(f.skill_cd / DT) + ceili(f.hitstop / DT) + 1)
		_check(f.skill_cd == 0 and f.cast == 0, "skill recharges skin %d" % skin)

	for skin in [1, 2, 3, 5]:
		var game := _duel(skin, -2.5)
		_hide_devil(game,skin)
		game.control(skin, Vector3.ZERO, Arena.SKILL, Vector3.RIGHT)
		if skin==3:
			_tick(game,24)
			game.control(skin,Vector3.ZERO,Arena.SKILL_UP,Vector3.RIGHT)
		_tick(game,1+roundi(Arena.CAST_LENGTH[skin]/DT))
		_check(game.players[(skin + 1) % Arena.COUNT].hp == 0, "directional skill ignores rear target %d" % skin)
	for skin in [1, 3]:
		var game := _duel(skin, 4.6)
		var f := game.players[skin]
		var target := game.players[skin + 1]
		_place(f, -4.5, 5.95)
		_place(target, -4.5, 10.55)
		_hide_devil(game,skin,Vector3.BACK)
		game.control(skin, Vector3.ZERO, Arena.SKILL, Vector3.BACK)
		if skin==3:
			_tick(game,24)
			game.control(skin,Vector3.ZERO,Arena.SKILL_UP,Vector3.BACK)
		_tick(game,1+roundi(Arena.CAST_LENGTH[skin]/DT))
		if skin==1:
			_check(f.p.z>10.5 and target.hp==23,"rift crosses the crate and hits the far side")
		else:
			_check(f.p.z < 7.2 and target.hp == 0 and target.frozen <= 0, "crate blocks skill %d" % skin)


func _test_pierce() -> void:
	var game := _arena(4)
	var f := game.players[1]
	_place(f,0,0)
	_place(game.players[0],2.0,-0.28)
	_place(game.players[2],4.1,.66)
	_place(game.players[3],3.0,-2.66)
	var pierced: Array[int] = []
	var damage: Array[int] = []
	var results: Array[int] = []
	var phases: Array[int] = []
	game.effect.connect(func(kind:int, _p:Vector3, who:int, value:int, victim:int):
		if who!=1:
			return
		if kind==Arena.PIERCE:
			pierced.append(victim)
			damage.append(value)
		if kind==Arena.SKILL_RESULT:
			results.append(value)
		if kind in [Arena.WINDUP,Arena.SPECIAL,Arena.SKILL_RESULT]:
			phases.append(kind)
	)
	_hide_devil(game,1)
	game.control(1,Vector3.ZERO,Arena.SKILL,Vector3.RIGHT)
	_tick(game,6)
	_check(phases==[Arena.WINDUP] and f.p.x==0,"no dash or damage during demon anticipation")
	var steps := 0
	var stops := 0
	for frame in 27:
		var before := f.p.x
		var previous := pierced.size()
		game.tick(DT)
		if results.is_empty() and f.hitstop>0 and previous==pierced.size():
			stops+=1
			_check(before==f.p.x,"hitstop suspends demon movement")
		if f.p.x>before:
			steps+=1
			_check(f.p.x-before<.74,"pierce advances continuously")
		if pierced.size()>previous:
			_check(is_equal_approx(f.hitstop,.05 if previous==0 else 0.0),"only the first touch freezes the dash")
			_check(absf(game.players[pierced[-1]].p.x-f.p.x)<.5,"pierce event occurs at contact")
		if not results.is_empty():
			break
	_check(steps==12 and stops==2,"twelve motion ticks and a single pause")
	_check(pierced==[0,2] and damage==[23,23] and f.damage==46 and game.players[3].hp == 0,"pierce hits once per target in travel order")
	_check(phases==[Arena.WINDUP,Arena.SPECIAL,Arena.SKILL_RESULT] and results==[2],"one final result counts both contacts")
	_tick(game,16)
	for victim in [0,2]:
		var end := game.players[victim].p
		_check(absf(end.z)<0.01 and is_equal_approx(end.x,2.0 if victim==0 else 4.1),"inner contact slides perpendicular to the dash")
	for side:float in [-1.17,.8]:
		game = _duel(1,2.6)
		var target := game.players[2]
		_place(target,2.6,side)
		var outer: Array[int] = []
		game.effect.connect(func(kind:int,_p:Vector3,_who:int,value:int,_victim:int):
			if kind==Arena.PIERCE:
				outer.append(value)
		)
		_hide_devil(game,1)
		game.control(1,Vector3.ZERO,Arena.SKILL,Vector3.RIGHT)
		_tick(game,15)
		_check(target.pull_left>0 and absf(target.p.z)<absf(side) and absf(target.p.z)>0.01,"outer contact pulls gradually")
		_tick(game,15)
		_check(target.hp == 0 and game.players[1].damage==0 and outer==[0],"outer contact cannot deal damage after entering the core")
		_check(absf(target.p.z)<0.01 and is_equal_approx(target.p.x,2.6),"outer contact finishes on the original perpendicular")
	for distance:float in [1.5,1.501,3.45,3.451]:
		game=_duel(1,2.4)
		var dir:=Vector3(0.6,0,-0.8)
		var side:=dir.cross(Vector3.UP)
		var original:=dir*2.35+side*distance*(2.35/Arena.SKILL_RANGES[1])
		var target:=game.players[2]
		_place(target,original.x,original.z)
		_hide_devil(game,1,dir)
		game.control(1,Vector3.ZERO,Arena.SKILL,dir)
		_tick(game,40)
		_check(target.hp==(23 if distance<=1.5 else 0),"diagonal dash damage boundary "+str(distance))
		var expected:=dir*2.35 if distance<=3.45 else original
		_check(Arena.flat(target.p).distance_to(expected)<0.01,"perpendicular attraction boundary "+str(distance))
	# Dash just outside the fort at roof height. Equal-height targets on the
	# battlement are separated from the lane by either a parapet or its gap.
	for blocked in [true, false]:
		game = _duel(1, 2.4)
		var caster := game.players[1]
		var target := game.players[2]
		var z := -0.25 if blocked else -2.2
		var roof: float = Arena.Cover.Forts.BLOCKS[3].end.y
		caster.p = Vector3(-9.65, roof, z - 5.4)
		caster.grounded = false
		target.p = Vector3(-12.05, roof, z)
		var lane := Vector3(caster.p.x, roof, z)
		_check(Arena.Cover.blocked(lane + Vector3.UP, target.p + Vector3.UP) == blocked, "fort parapet ray")
		_hide_devil(game,1,Vector3.BACK)
		game.control(1, Vector3.ZERO, Arena.SKILL, Vector3.BACK)
		_tick(game, 32)
		_check(caster.travel > 4.5 and caster.cast_hits == (0 if blocked else 1) and
			is_equal_approx(target.p.x, -12.05 if blocked else lane.x), "fort parapet stops lateral pull, gate admits it (%s)" % blocked)
	game = _duel(1,4.1)
	_place(game.players[2],4.1,1.86)
	_hide_devil(game,1)
	game.control(1,Vector3.ZERO,Arena.SKILL,Vector3.RIGHT)
	_tick(game,roundi(Arena.CAST_DELAY[1]/DT))
	game.control(2,Vector3.BACK,0)
	_tick(game,20)
	_check(game.players[2].hp == 0 and game.players[1].cast_hits==0,"sidestep after warning avoids actual dash path")


func _test_ice() -> void:
	var game := _duel(3,2.1)
	var caster := game.players[3]
	var ice := game.players[4]
	var events: Array[int] = []
	game.effect.connect(func(kind:int,_p:Vector3,_who:int,_value:int,_victim:int):
		if kind in [Arena.ICE_FORM,Arena.ICE_GRAB,Arena.ICE_THROW,Arena.ICE_BREAK]:
			events.append(kind)
	)
	game.control(3,Vector3.ZERO,Arena.SKILL,Vector3.RIGHT)
	_tick(game,45)
	game.control(3,Vector3.ZERO,Arena.SKILL_UP,Vector3.RIGHT)
	_tick(game,18)
	game.control(3,Vector3.RIGHT,0)
	_tick(game,10)
	_check(ice.frozen>0 and ice.p.x>2.35 and ice.v.x>0,"walking against an ice block pushes it")
	game.control(3,Vector3.ZERO,Arena.THROW_BTN,Vector3.RIGHT)
	game.tick(DT)
	_check(caster.carrying==4 and ice.carried_by==3 and is_equal_approx(ice.p.y-caster.p.y,1.90),"G lifts a nearby block")
	game.control(3,Vector3.BACK,Arena.DASH|PUNCH,Vector3.BACK)
	_tick(game,12)
	_check(caster.dash==0 and caster.fist==0 and caster.p.z>0.2 and ice.p.is_equal_approx(caster.p+Vector3(0,1.9,0.16)),"carried block follows movement and turning")
	var victim := game.players[5]
	victim.dead=0
	_place(victim,caster.p.x,caster.p.z+5.15)
	game.control(3,Vector3.ZERO,Arena.THROW_BTN,Vector3.BACK)
	game.tick(DT)
	_check(caster.carrying<0 and ice.carried_by<0 and ice.ice_thrower==3 and ice.ice_flight>0 and ice.v.z>15,"G again throws the block along the new aim")
	_tick(game,30)
	_check(victim.hp == 24 and ice.frozen==0 and ice.ice_flight==0,"thrown block hits once and breaks")
	_check(events==[Arena.ICE_FORM,Arena.ICE_GRAB,Arena.ICE_THROW,Arena.ICE_BREAK],"ice lifecycle events in order")


func _valid_drop(d: Arena.Drop) -> bool:
	# The underpass and deck share XZ but have different walkable floors.
	var floor_y := Arena.Cover.floor_at(d.p, d.p.y + 0.08)
	return d.delay <= 0 and d.life > 0 and d.p.is_finite() and is_equal_approx(d.p.y, floor_y) and (
		Arena.flat(d.p).length() < Arena.Terrain.RADIUS and not Arena.Cover.occupied(d.p) and not Arena._on_pad(d.p, Arena.PAD_RADIUS))


func _test_drop_sites() -> void:
	var game := Arena.new()
	game.reset(0)
	game.countdown = 0
	game.rng.seed = 2831
	for f in game.players:
		f.human = true
	var seen := {}
	var furthest := 0.0
	var inner := 0
	for d in game.drops:
		if d.route < 0:
			inner += 1
			_check(Arena.flat(d.p).length() <= 10.81, "opening pickup close to melee")
		else:
			_check(Vector2(d.p.x, d.p.z) in Arena.OUTER_ROUTES[d.route], "opening pickup on outer route")
	_check(inner == 3, "three nearby and three outer pickups at the start")
	# Exercise the actual delay-expiry path with a reproducible sequence.
	for wave in 48:
		for d in game.drops:
			d.delay = DT * 0.5
		game.tick(DT)
		var issue := ""
		for d in game.drops:
			if not _valid_drop(d):
				issue = "unsafe surface at %s" % d.p
			furthest = maxf(furthest, Arena.flat(d.p).length())
			for other in game.drops:
				if other != d and d.p.distance_squared_to(other.p) < 7.6:
					issue = "pickups overlap at %s and %s" % [d.p, other.p]
			for f in game.players:
				if f.p.distance_squared_to(d.p) < Arena.PICKUP_RADIUS*Arena.PICKUP_RADIUS:
					issue = "pickup %s overlaps player at %s" % [d.p, f.p]
			if d.route >= 0 and is_equal_approx(d.p.y, Arena.Cover.floor_at(d.p, INF)):
				seen[Vector2(d.p.x, d.p.z)] = true
		_check(game.drops.size() == 6 and issue.is_empty(), "six safe pickups on respawn %d, %s" % [wave, issue])
	_check(furthest > 17.0, "random pickups reach the enlarged outer lanes")
	for route in Arena.OUTER_ROUTES:
		for point: Vector2 in route:
			_check(seen.has(point), "respawn on top of outer landmark at %s" % point)


func _test_items() -> void:
	var game := _arena()
	var f := game.players[0]
	var heart := _give(game, Arena.HEART)
	_check(heart.delay == 0 and f.held < 0, "zero damage leaves a heart on the ground")
	f.hp = 20
	game.tick(DT)
	_check(f.hp == 0 and f.held < 0 and heart.delay > 0, "heart immediately reduces low damage to zero")
	var old := heart.p
	_tick(game, 330)
	_check(_valid_drop(heart) and heart.p.distance_to(old) > 1.5,
		"item respawns on a reachable surface at a new spot")
	heart.kind = Arena.BOLT
	heart.p = f.p + Vector3.UP * 1.5
	game.tick(DT)
	_check(f.bolt == 0 and heart.delay==0, "touch cannot reach through a height difference")
	heart.p = f.p + Vector3.RIGHT * (Arena.PICKUP_RADIUS+0.1)
	game.tick(DT)
	_check(f.bolt == 0 and heart.delay==0, "outside the automatic pickup radius")
	heart.p = f.p + Vector3.RIGHT * 1.7
	game.tick(DT)
	_check(f.bolt==1.0 and f.held<0 and heart.delay>0, "touch activates a nearby bolt immediately")
	game.control(0, Vector3.RIGHT, 0)
	_tick(game, 16)
	_check(game.players[0].bolt==1. and is_equal_approx(game.players[0].v.x,Arena.RUN_SPEED[game.players[0].skin]),
		"lightning arms one attack without changing speed")
	game.control(0, Vector3.ZERO, 0)
	_tick(game, 460)
	_check(game.players[0].bolt==1., "lightning persists until a direct hit")
	for distance:float in [0.0,1.7]:
		game = _arena()
		f = game.players[0]
		f.hp = 90
		_give(game,Arena.BOMB)
		var duplicate := _give(game,Arena.BOMB)
		var at := f.p+Vector3.RIGHT*distance
		for kind in [Arena.HEART,Arena.BOLT,Arena.HAMMER]:
			var drop := Arena.Drop.new()
			drop.p = at
			drop.kind = kind
			drop.life = 10.0
			game.drops.append(drop)
			game.tick(DT)
			_check(drop.delay>0 and f.held==Arena.BOMB and duplicate.delay==0 and game.bombs.is_empty(),
				"bonus %d preserves the bomb and leaves a spare on the ground at %.1f m" % [kind,distance])
		_check(f.hp==45 and f.bolt==1.0 and f.hammer==Arena.HAMMER_TIME,"three effects stack with a bomb")
		var bolt := _give(game,Arena.BOLT)
		var hammer := _give(game,Arena.HAMMER)
		_check(bolt.delay==0 and hammer.delay==0,"spare bolt and fresh hammer stay available")
		f.hammer = Arena.HAMMER_REFRESH
		game.tick(DT)
		_check(f.hammer==Arena.HAMMER_TIME and hammer.delay>0 and bolt.delay==0,"refresh hammer in the last two seconds")
		f.bolt = 0.0
		game.tick(DT)
		_check(f.bolt==1.0 and bolt.delay>0,"spent charge can be replaced")
		game.control(0,Vector3.ZERO,Arena.USE)
		_check(f.held<0 and game.bombs.size()==1,"E throws the preserved bomb")
	game = _arena(2)
	var contested := Arena.Drop.new()
	contested.kind = Arena.BOLT
	contested.p = Vector3.RIGHT*1.6
	contested.life = 10.0
	game.drops.append(contested)
	game.tick(DT)
	_check(game.players[0].bolt==0 and game.players[1].bolt==1., "the nearest fighter wins overlapping touch zones")
	game = _arena()
	f = game.players[0]
	f.hp = 60
	for kind in [Arena.HEART,Arena.BOLT,Arena.HAMMER]:
		f.held = kind
		game.control(0,Vector3.ZERO,Arena.USE)
		_check(f.held < 0,"E accepts a bonus from a scripted loadout")
	_check(f.hp==15 and f.bolt==1.0 and f.hammer==Arena.HAMMER_TIME,"scripted E effects match pickup effects")
	game = _arena(2)
	_place(game.players[1], 6.7, 0)
	game.control(0, Vector3.ZERO, PUNCH, Vector3.RIGHT)
	_tick(game,1+JAB)
	_check(game.players[1].hp == 0, "target beyond normal reach")
	game = _arena(2)
	_place(game.players[1], 6.7, 0)
	_give(game, Arena.HAMMER)
	game.control(0, Vector3.ZERO, PUNCH, Vector3.RIGHT)
	_tick(game,1+HEAVY)
	_check(game.players[1].hp > 20 and game.players[0].hammer > 0 and
		game.players[0].strike_reach == Arena.REACH[2], "hammer extends reach and damage")


func _test_bombs() -> void:
	var game := _arena(3)
	var f := game.players[0]
	var aim := Vector3.FORWARD
	var length := 8.75
	_place(game.players[2], aim.x * length, aim.z * length)
	_give(game, Arena.BOMB)
	_check(game.bombs.is_empty() and f.held == Arena.BOMB, "bomb remains in inventory before E")
	var guide := Arena.bomb_for(f, aim, length)
	game.control(0, Vector3.LEFT, Arena.USE, aim, length)
	game.control(0, Vector3.ZERO, 0)
	_check(game.bombs.size() == 1 and f.held == -1, "E throws the bomb")
	if game.bombs.is_empty():
		return
	var actual := game.bombs[0]
	_check(actual.end.is_equal_approx(guide.end) and Arena.flat(actual.end - f.p).is_equal_approx(aim * length)
		and is_equal_approx(actual.end.y, Arena.level(actual.end)), "aim determines landing point despite closer target")
	_tick(game, 17)
	guide.age = actual.age
	_check(actual.position().is_equal_approx(guide.position()) and actual.position().y > 2, "flight follows the guide")
	_tick(game, roundi(Arena.BOMB_FLIGHT / DT) - 17)
	_check(actual.bounces()==1 and actual.speed().y>0.0 and not actual.grounded(),
		"the first impact launches the smaller hop")
	_tick(game, roundi((actual.flight_time()-actual.age)/DT))
	_check(game.bombs.size()==1 and actual.bounces()==2 and actual.grounded()
		and actual.position().distance_to(actual.end+Vector3.UP*Arena.BOMB_RADIUS)<0.001,
		"two hops settle the bomb at its warning point with a live fuse")
	_tick(game, roundi((Arena.BOMB_FUSE - actual.age) / DT))
	_check(game.bombs.is_empty() and game.players[2].hp > 0 and game.players[1].hp == 0,
		"blast damages the aimed target and misses the nearer one")
	game = _arena()
	f = game.players[0]
	_give(game, Arena.BOMB)
	game.control(0, Vector3.ZERO, Arena.USE, Vector3.RIGHT, 0.2)
	_check(game.bombs[0].mode==Arena.Bomb.LOW and is_equal_approx(game.bombs[0].end.x, 3.0),
		"minimum throw rolls to three meters")
	_tick(game, roundi(Arena.BOMB_FUSE / DT))
	_check(f.hp==Arena.BLAST_DAMAGE and f.damage==0 and f.attacker==-1, "a close throw hurts the owner without granting credit")
	game = _arena()
	f = game.players[0]
	_give(game, Arena.BOMB)
	game.control(0, Vector3.ZERO, Arena.USE, Vector3.BACK, 24.0)
	_check(game.bombs[0].mode==Arena.Bomb.HIGH and is_equal_approx(game.bombs[0].end.z,13.0),
		"maximum throw with two bounces reaches thirteen meters on a flat lane")
	_place(f, Arena.Terrain.RADIUS - 1.0, 0)
	var edge := Arena.bomb_for(f, Vector3.RIGHT, 8.0)
	_check(Arena.flat(edge.end).length() <= Arena.Terrain.RADIUS, "bomb landing clamped to arena")


func _test_fuse_boundaries() -> void:
	var game := _arena()
	var f := game.players[0]
	var drop := Arena.Drop.new()
	drop.kind = Arena.BOMB
	drop.life = 10.0
	drop.p = f.p+Vector3.RIGHT*1.6
	game.drops.append(drop)
	game.control(0,Vector3.ZERO,Arena.USE,Vector3.RIGHT,5.0)
	game.tick(DT)
	_check(f.held==Arena.BOMB and f.bomb_age==0.0,"touch starts a fresh fuse with E already buffered")
	game.tick(DT)
	_check(f.held<0 and f.bomb_age==0.0 and game.bombs.size()==1 and is_equal_approx(game.bombs[0].age,DT),
		"buffered throw after pickup advances the fuse exactly once")
	for release:bool in [false,true]:
		game = _arena()
		f = game.players[0]
		_give(game,Arena.BOMB)
		_tick(game,299)
		_check(f.held==Arena.BOMB and f.hp==0 and is_equal_approx(f.bomb_age,299*DT),
			"auto pickup leaves exactly one frame after 299 ticks")
		if release:
			game.control(0,Vector3.ZERO,Arena.USE,Vector3.RIGHT,13.0)
			_check(game.bombs.size()==1 and is_equal_approx(game.bombs[0].thrown_at,299*DT),
				"release in the final frame carries all 299 elapsed ticks")
		game.tick(DT)
		_check(f.hp==Arena.BLAST_DAMAGE and f.held<0 and f.bomb_age==0.0 and game.bombs.is_empty(),
			"one explosion at tick 300, released=%s"%release)
	# Punch contact is resolved before the fuse advances. On its last live
	# frame a kick transfers credit and still detonates in that very tick.
	for expires_early:bool in [false,true]:
		game = _duel(0,1.8)
		f = game.players[0]
		var bomb := Arena.Bomb.new()
		bomb.owner = 1
		bomb.start = Vector3.RIGHT
		bomb.mode = Arena.Bomb.KICK
		bomb.age = Arena.BOMB_FUSE-(JAB+1-int(expires_early))*DT
		bomb.rebuild()
		game.bombs.append(bomb)
		var events:Array[int] = []
		game.effect.connect(func(cue:int,_at:Vector3,_who:int,_value:int,_victim:int):
			if cue in [Arena.REFLECT,Arena.BOOM]:
				events.append(cue))
		game.control(0,Vector3.ZERO,PUNCH,Vector3.RIGHT)
		_tick(game,JAB+1)
		_check(events==([Arena.BOOM] if expires_early else [Arena.REFLECT,Arena.BOOM])
			and game.bombs.is_empty() and f.hp==Arena.BLAST_DAMAGE and game.players[1].hp==Arena.BLAST_DAMAGE,
			"exactly one blast at the kick boundary, expired before contact=%s"%expires_early)
		_check((game.players[1] if expires_early else f).damage==Arena.BLAST_DAMAGE,
			"last live owner receives credit only for the opponent, early=%s"%expires_early)


func _test_scoring() -> void:
	var game := _arena(2)
	var victim := game.players[1]
	# Leave the east springboard clear for the entire windup.
	_place(game.players[0], Arena.Terrain.RADIUS - 2.2, -2.1)
	_place(victim, Arena.Terrain.RADIUS - 0.45, -2.1)
	game.control(0, Vector3.ZERO, PUNCH, Vector3.RIGHT)
	_tick(game, 1 + JAB)
	_check(victim.dead <= 0 and victim.hp == Arena.FIST_DAMAGE[0] and game.players[0].score == 0,
		"damage alone awards no points")
	_tick(game, 69)
	_check(victim.dead > 0 and game.players[0].score == 1, "ring-out credits attacker once at %s" % victim.p)
	_tick(game, 100)
	_check(victim.dead <= 0 and victim.hp == 0 and victim.shield > 0 and victim.grounded,
		"revival grants protection and clears percentage")
	_place(game.players[0], 0, 0)
	_place(victim, 1.8, 0)
	game.control(0, Vector3.ZERO, PUNCH, Vector3.RIGHT)
	_tick(game,1+JAB)
	_check(victim.hp == 0, "revival protection blocks hits")
	game = _arena(2)
	game.control(0, Vector3.RIGHT, 0)
	_place(game.players[0], Arena.Terrain.RADIUS - 0.15, -0.2)
	_tick(game, 60)
	_check(game.players[0].dead > 0 and game.players[1].score == 0, "unassisted fall gives no points")
	game = _arena(2)
	game.players[0].score = Arena.LIMIT - 1
	_place(game.players[0], Arena.Terrain.RADIUS - 2.2, -2.1)
	_place(game.players[1], Arena.Terrain.RADIUS - 0.45, -2.1)
	game.players[1].hp = 270
	game.control(0, Vector3.ZERO, PUNCH, Vector3.RIGHT)
	_tick(game,1+JAB)
	_check(game.players[1].hp == 270 + Arena.FIST_DAMAGE[0] and game.winner == -1, "passing 255% is nonlethal")
	_tick(game, 65)
	_check(game.winner == 0 and game.players[0].score == Arena.LIMIT and
		Arena.flat(game.players[1].p).length() >= Arena.RING_OUT_RADIUS and game.players[1].p.y > Arena.Terrain.SEA_LEVEL,
		"high damage sends the opponent through the outer boundary above water")
	var left := game.clock
	_tick(game, 120)
	_check(game.clock == left and game.players[1].dead > 0, "round stops after victory")
	game = _arena(2)
	game.clock = DT
	game.players[1].damage = 12
	game.tick(DT)
	_check(game.winner == 1, "time limit breaks score tie by damage")
	for same_attacker in [true,false]:
		game = _arena(4)
		for i in 2:
			game.players[i].score = Arena.LIMIT - 1
			var falling := game.players[i+2]
			falling.p = Vector3(Arena.Terrain.RADIUS+1, Arena.Terrain.SEA_LEVEL, i)
			falling.grounded = false
			falling.attacker = 0 if same_attacker else i
			falling.last_hit = 1.0
		game.tick(DT)
		_check(game.winner == 0 and game.players[0].score == Arena.LIMIT and game.players[1].score == Arena.LIMIT-1,
			"simultaneous ring-outs cannot overshoot the limit or replace a winner")


func _test_bots() -> void:
	var game := Arena.new()
	game.reset(-1)
	# reset() randomizes its own RNG. Normalize the few randomized initial
	# fields as well as its future choices to make failures reproducible.
	game.rng.seed = 404
	for f in game.players:
		f.next_attack = game.rng.randf_range(0.2, 0.7)
		f.bot_special = game.rng.randf_range(1.0, 3.6)
	for i in game.drops.size():
		var d := game.drops[i]
		var angle := i * TAU / game.drops.size() + 0.69
		d.p = Vector3(sin(angle), 0, cos(angle)) * 4.8
		d.p.y = Arena.level(d.p)
		d.life = game.rng.randf_range(11, 18)
		d.kind = i % 4
	for i in int((Arena.DURATION + 4) / DT):
		game.tick(DT)
		if game.winner >= 0:
			break
	var points := 0
	var valid := true
	for f in game.players:
		points += f.score
		valid = valid and not f.human and f.p.is_finite() and f.v.is_finite() and f.hp >= 0 and f.hp <= Arena.MAX_PERCENT
	_check(valid and points > 0, "bot-only round has valid fighters and real KOs")
	_check(game.winner >= 0 and (game.players[game.winner].score >= Arena.LIMIT or game.clock <= 0),
		"bot-only round reaches a valid result")
	print("Bot round: %.2f s, %d KOs, winner %d" % [Arena.DURATION - game.clock, points, game.winner])

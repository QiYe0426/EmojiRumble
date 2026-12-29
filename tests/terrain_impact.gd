extends SceneTree
## Godot --headless --path . --script res://tests/terrain_impact.gd
const Game = preload("res://match.gd")
const C = Game.Cover
const Island = Game.Terrain
const DT := 1.0/60.0
const PUNCH := Game.DOWN | Game.UP
var checks := 0
var failures := 0


func _initialize() -> void:
	quit(2)
	_banks()
	_structures()
	_rim()
	_wall_strikes()
	_parallel_wall_stun()
	_sweep()
	print("Terrain and wall impacts: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)


func check(ok:bool, label:String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",label)


func _duel(skin:int=2) -> Game:
	var game := Game.new()
	game.player_count = 2
	game.reset(0)
	game.set_skin(0,skin)
	game.countdown = 0.0
	game.drops.clear()
	for f in game.players:
		f.human = true
		f.p = Vector3(-4.5,0,4.3+1.9*f.id)
	return game


# Independent overlap check, including a glancing shoulder at a rounded corner.
func _inside_solid(p:Vector3) -> bool:
	if C.on_island(p) and p.y < Game.level(p)-0.0005:
		return true
	var foot := Vector2(p.x,p.z)
	for box:AABB in C.Forts.BLOCKS:
		if p.y>=box.end.y-0.002 or p.y+C.BODY_HEIGHT<=box.position.y+0.002:
			continue
		var nearest := foot.clamp(Vector2(box.position.x,box.position.z),Vector2(box.end.x,box.end.z))
		if foot.distance_to(nearest)<C.BODY_RADIUS-0.002:
			return true
	return false


func _banks() -> void:
	# A launch can still be rising when a steep slope overtakes the feet.
	# The old falling-only test buried the player and eventually awarded a KO.
	for pair in [
		[Vector3(0,0,-9.9), Vector3(0,9,-48)],
		[Vector3(9,0,7.25), Vector3(31,7,0)],
		[Vector3(-7,0,12.7), Vector3(-24,6,0)],
		[Vector3(-9,0,-16.85), Vector3(38,10,0)],
		[Vector3(-17.5,0,-1.5), Vector3(-19,5,0)],
	]:
		var game := _duel()
		var f := game.players[1]
		f.p = pair[0]
		f.p.y = Game.level(f.p)
		f.v = pair[1]
		f.grounded = false
		f.wall_armed = true
		f.stun = 0.09
		f.attacker = 0
		f.last_hit = 4.0
		var clean := true
		for i in 95:
			game.tick(DT)
			if f.dead>0 or f.wall_stun>0 or _inside_solid(f.p):
				clean = false
				break
		check(clean and f.grounded and game.players[0].score==0,
			"bank launch from %s remains on terrain, ended at %s" % [pair[0],f.p])
	var game := _duel()
	var rising := game.players[1]
	rising.grounded = false
	rising.p = Vector3(0,0.13,-10.0)
	rising.v = Vector3.UP*3.0
	Game._push_footing(rising,Vector3.FORWARD*0.65)
	check(not _inside_solid(rising.p) and not rising.grounded, "airborne body separation respects a rising bank")


func _structures() -> void:
	var bridge:AABB = C.Forts.BLOCKS[C.Forts.BRIDGE]
	var under := C.move_body(Vector3(14,-0.62,0),Vector3(14,6,0),false)
	check(under.ceiling_hit and is_equal_approx(under.p.y+C.BODY_HEIGHT,bridge.position.y)
		and under.wall_normal.is_zero_approx(), "jump beneath deck stops at its underside")
	var above := C.move_body(Vector3(14,6,0),Vector3(14,-4,0),false)
	check(above.grounded and is_equal_approx(above.p.y,bridge.end.y)
		and above.wall_normal.is_zero_approx(), "fast downward sweep stops on bridge")
	var tunnel := C.move_body(Vector3(10,0,0),Vector3(17,-0.01,0),true)
	check(tunnel.grounded and tunnel.p.x>16.9 and is_equal_approx(tunnel.p.y,Game.level(tunnel.p)),
		"underpass remains traversable side to side")
	var slab := C.move_body(Vector3(10,2,0),Vector3(17,2,0),false)
	check(is_equal_approx(slab.p.x,bridge.position.x-C.BODY_RADIUS) and slab.wall_normal.x< -0.99,
		"horizontal strike at deck height hits its narrow side")
	for z in [-6.8,6.8]:
		var approach := Vector3(14,0,z)
		approach.y = Game.level(approach)
		var crossing := C.move_body(approach,Vector3(14,approach.y-0.01,0),true)
		check(crossing.grounded and is_equal_approx(crossing.p.y,bridge.end.y) and absf(crossing.p.z)<0.01,
			"level approach at %s" % z)
	var battlement:AABB = C.Forts.BLOCKS[5]
	var parapet := C.move_body(Vector3(-13,4.3,0),Vector3(-8,4.3,0),false)
	check(is_equal_approx(parapet.p.x,battlement.position.x-C.BODY_RADIUS) and parapet.wall_normal.x< -0.99,
		"a high-speed crossing cannot skip the parapet")
	var corner := C.move_body(Vector3(3.35,3.23,18.78),Vector3(3.51,2.49,12.27),false)
	check(not _inside_solid(corner.p), "landing on the outer edge of the low south crate")


func _rim() -> void:
	var game := _duel()
	var f := game.players[1]
	f.grounded = false
	f.p = Vector3(Island.RADIUS+0.04,-1,0)
	game.control(1,Vector3.LEFT,0)
	for i in 8:
		game.tick(DT)
	check(not C.on_island(f.p) and f.dead==0, "recovery below cliff cannot cut through island")
	game.control(1,Vector3.LEFT,Game.JUMP)
	for i in 20:
		game.tick(DT)
	check(C.on_island(f.p) and not _inside_solid(f.p) and f.dead==0, "jump can clear cliff and return")
	for sea in [true,false]:
		game = _duel()
		f = game.players[1]
		f.p = Vector3(Island.RADIUS+.3,Island.SEA_LEVEL+.01,0) if sea else Vector3(Game.RING_OUT_RADIUS-.02,2,0)
		f.grounded = false
		f.v = Vector3.DOWN*4 if sea else Vector3.RIGHT*15
		f.stun = 0.2
		f.last_hit = 2.0
		f.attacker = 0
		game.tick(DT)
		check(f.dead>0 and game.players[0].score==1, "genuine sea or outer boundary KO, sea=%s"%sea)


func _rocket_wall_stun() -> void:
	var game := _duel()
	var f := game.players[1]
	game.control(0,Vector3.ZERO,Game.SKILL,Vector3.BACK)
	var before := 0.0
	for i in 50:
		before = f.stun
		game.tick(DT)
		if f.wall_stun>0:
			break
	check(f.hp>0 and f.wall_stun==.70 and not f.wall_armed and is_equal_approx(f.stun,before-DT),
		"only the rocket starts an independent wall stun")
	check(is_equal_approx(f.p.z,C.Forts.BLOCKS[0].position.z-C.BODY_RADIUS) and f.v.is_zero_approx(),
		"impact stops at the face of the crate")
	var remaining := f.wall_stun
	game.control(1,Vector3.RIGHT,Game.JUMP|Game.DASH|Game.SKILL)
	for i in 24:
		game.tick(DT)
	check(is_equal_approx(f.wall_stun,remaining-24*DT) and f.dash==0 and f.cast==0 and f.grounded,
		"stun counts down without retriggering on sustained contact")
	check(f.stun==0. and not Game.can_turn(f),"wall stun outlasts the original launch")
	game.control(1,Vector3.RIGHT,Game.DASH|Game.JUMP|Game.SKILL)
	for i in 17:
		game.tick(DT)
	check(f.wall_stun>0. and f.dash==0 and f.cast==0 and f.grounded,"still locked after 41 ticks")
	game.tick(DT)
	check(f.wall_stun==0 and f.stun==0 and Game.can_turn(f) and f.dead==0,"control returns on tick 42")
	game.control(1,Vector3.RIGHT,Game.DASH)
	check(f.dash>0,"fresh inputs work immediately after wall stun")


func _wall_strikes() -> void:
	_rocket_wall_stun()
	for attack in ["jab","charged","hammer","dash","charged dash","combo"]:
		var game := _duel()
		var striker := game.players[0]
		var target := game.players[1]
		striker.aim=Vector3.BACK
		if attack in ["charged","charged dash"]:
			striker.charging=true
			striker.power=1.
		if attack in ["dash","charged dash"]:
			striker.dash_followup=.08
		if attack=="hammer": striker.hammer=1.
		if attack=="combo":
			striker.combo=2
			striker.combo_left=1.
		game._strike(striker)
		var wall_z:float=C.Forts.BLOCKS[0].position.z-C.BODY_RADIUS
		var touched:=false
		var armed:=false
		for i in 50:
			var before:=target.stun
			game.tick(DT)
			armed=armed or target.wall_armed or target.wall_stun>0.
			if target.hp>0 and is_equal_approx(target.p.z,wall_z):
				touched=true
				check(target.stun>0. and is_equal_approx(target.stun,before-DT),
					attack+" maintains ordinary launch hitstun through contact")
				break
		check(touched and not armed,attack+" hits the crate without arming a wall stun")
		for i in 55:
			if target.stun<=0.: break
			game.tick(DT)
		check(target.wall_stun==0. and Game.can_turn(target),attack+" restores control after ordinary hitstun")
	for sample in [[0,PUNCH],[2,Game.THROW_BTN]]:
		var game := _duel(sample[0])
		game.control(0,Vector3.ZERO,sample[1],Vector3.BACK)
		var f := game.players[1]
		var stunned := false
		for i in 45:
			game.tick(DT)
			stunned = stunned or f.wall_stun>0
		check(f.hp>0 and not stunned,"other heroes and throws do not trigger the rocket wall stun")
	var game := _duel()
	var target := game.players[1]
	target.p = Vector3(14,0.97,0)
	target.grounded = false
	target.v = Vector3.UP*8.0
	target.wall_armed = true
	target.stun = 0.08
	for i in 40:
		game.tick(DT)
	check(not target.wall_armed and target.wall_stun==0 and target.grounded,"ceiling and landing are not wall hits")


func _parallel_wall_stun() -> void:
	for long_launch in [false,true]:
		var game := _duel()
		var f := game.players[1]
		f.p.z = C.Forts.BLOCKS[0].position.z-C.BODY_RADIUS-.05
		f.v = Vector3.BACK*12
		f.wall_armed = true
		f.stun = 1.0 if long_launch else .15
		game.tick(DT)
		check(f.wall_stun==.70,"wall clock starts from contact")
		var first := f.stun
		game._hit(game.players[0],f,Vector3.FORWARD,1,2.)
		Game._electrify(game.players[0],f,true)
		check(f.wall_stun==.70 and f.paralysis==.5 and f.stun>=first,"new hit preserves wall and launch clocks")
		for i in 30:
			game.tick(DT)
		check(is_equal_approx(f.wall_stun,.2) and f.paralysis==0. and not Game.can_turn(f),
			"wall counts down through electric hit and its pause")
		for i in 12:
			game.tick(DT)
		check(f.wall_stun==0. and Game.can_turn(f)!=long_launch,"wall effect ends independently at 0.70 seconds")
		if long_launch:
			for i in 17:
				game.tick(DT)
			check(f.stun==0. and Game.can_turn(f),"original launch can outlast wall stun")


func _sweep() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 3044
	var sampled := 0
	for launch in 900:
		var p := Vector3(random.randf_range(-21,21),0,random.randf_range(-21,21))
		if not C.on_island(p):
			continue
		p.y = Game.level(p)
		if launch%2==0:
			p.y += random.randf_range(0,5.5)
		if _inside_solid(p):
			continue
		var speed := random.randf_range(5,72)
		var v := Vector3.RIGHT.rotated(Vector3.UP,random.randf_range(0,TAU))*speed+Vector3.UP*random.randf_range(-21,18)
		var grounded := false
		for i in 22:
			v.y -= Game.GRAVITY*DT
			var hit := C.move_body(p,p+v*DT,grounded)
			if _inside_solid(hit.p):
				check(false, "sweep from %s at %s entered solid at %s" % [p,v,hit.p])
				return
			if hit.grounded or hit.ceiling_hit:
				v.y = 0.0
			if v.dot(hit.wall_normal)<0:
				v = v.slide(hit.wall_normal)
			p = hit.p
			grounded = hit.grounded
			sampled += 1
	check(sampled>12000, "randomized sweep coverage")
	print("Checked ",sampled," collision samples without penetration")

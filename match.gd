extends RefCounted
## Fixed-step authority for local play and network rooms. The renderer only
## consumes positions, timers and events. No collision nodes per body part.
const Terrain = preload("res://island.gd")
const Cover = preload("res://cover.gd")
const COUNT := 6
const LIMIT := 5
const DURATION := 120.0
const DASH_WAIT := 0.72
const GUARD_CD := 1.45
const THROW_CD := 1.25
const PARRY_TIME := 0.19
const SLAM_RADIUS := 3.85
const DIVE_WINDUP := 0.23
const DIVE_RECOVERY := 0.34
const LIGHT_STOP := 3.0 / 60.0
const HEAVY_STOP := 5.0 / 60.0
const POISON_RADIUS := 3.65
const POISON_HEIGHT := 1.25
const ICE_TIME := 3.0
const ICE_RANGE := 3.0
const GRAVITY := 27.8
const KO_TIME := 1.36
const THROW_RANGE := 2.18
const CHARGE_TIME := 0.52
const JUMP := 1
const DASH := 2
const DOWN := 4
const UP := 8
const USE := 16
const PICK := 32
const SKILL := 64
const GUARD_DOWN := 128
const GUARD_UP := 256
const THROW_BTN := 512
const DIVE := 1024
const CANCEL := 2048
const THROW_DOT := 0.65
const SKILL_NAMES := ["弹力震波","魔影裂隙","火箭重拳","冰霜射线","毒雾","心动牵引"]
const SKILL_HINTS := ["震飞周围敌人","冲刺，将两侧敌人吸向路径","重拳轰飞前方敌人","冻成冰块，可推、举、投","留下持续伤害的毒圈","拉近前方敌人并回血"]
const SKILL_CD := [4.2, 3.8, 4.6, 5.6, 5.4, 5.2]
const SKILL_RANGES := [4.5,5.6,4.9,10.0,3.65,7.0]
const FIST_RANGE := [3.26,3.05,3.60,3.88,3.42,3.15]
const FIST_ANGLE := [44.0,49.0,40.0,35.0,61.0,54.0]
const FIST_TIME := [0.176,0.14,0.236,0.218,0.201,0.158]
const FIST_DAMAGE := [15,12,21,15,14,13]
const RUN_SPEED := [8.8,9.8,8.0,8.45,8.25,9.25]
const DROP_COUNT := 6
# One contested pickup per outer route. Spawn locations are projected onto
# the actual deck or slope rather than painted on the ground under a bridge.
const OUTER_ROUTES := [
	[Vector2(-14.0,-2.3), Vector2(-13.2,-4.6), Vector2(-14.7,3.2)],
	[Vector2(14.0,0.0), Vector2(14.0,4.5), Vector2(14.0,-4.5)],
	[Vector2(0.0,-16.85), Vector2(-11.0,12.7), Vector2(7.0,10.5)],
]
const HEAVY_BONUS := 0.56
const REACH := [FIST_RANGE[0], FIST_RANGE[0]+HEAVY_BONUS, 4.45]
const HALF_ANGLE := [FIST_ANGLE[0], FIST_ANGLE[0]+14.0, 78.0]
const HEIGHT_LIMIT := [1.65,1.65,1.90]
const PICK_RANGE := 1.95
const BLAST_RADIUS := 3.8
const BOMB := 0
const BOLT := 1
const HEART := 2
const HAMMER := 3
const HIT := 0
const SWING := 1
const STEP := 2
const RUSH := 3
const TAKE := 4
const BOOM := 5
const KNOCKOUT := 6
const REVIVE := 7
const CLASH := 8
const USE_ITEM := 9
const PAD := 10
const SPECIAL := 11
const GUARD_START := 12
const BLOCK := 13
const PARRY := 14
const THROW := 15
const SLAM := 16
const REFLECT := 17
const LUNGE := 18
const WINDUP := 19
const SKILL_RESULT := 20
const PIERCE := 21
const ICE_GRAB := 22
const ICE_THROW := 23
const ICE_BREAK := 24
const TOXIN := 25
const ICE_FORM := 26
const MILESTONE := 27
const RETURN_TIME := 0.145
const HIT_TIME := 0.38
const DEVIL_START := 6.0/60.0
const DEVIL_RUN := 12.0/60.0
const DEVIL_WIDTH := 2.65
const DEVIL_CORE := 1.02
const CAST_LENGTH := [0.54,22.0/60,0.50,0.38,0.34,0.39]
const CAST_DELAY := [16.0/60,DEVIL_START,17.0/60,12.0/60,10.0/60,13.0/60]

signal effect(kind: int, at: Vector3, who: int, value: int, victim: int)

func _emit_effect(kind:int, at:Vector3, who:int, value:int, victim:int=-1) -> void:
	effect.emit(kind,at,who,value,victim)

class Fighter:
	var id: int
	# The slot never changes. A local game defaults to one skin per slot.
	var skin: int = -1:
		get:
			return id if skin < 0 else skin
	var p := Vector3.ZERO
	var v := Vector3.ZERO
	var facing := Vector3.FORWARD
	var aim := Vector3.ZERO
	var desired := Vector3.ZERO
	var dash_dir := Vector3.ZERO
	var grounded := true
	var jumps := 2
	var grace := 0.0
	var jump_buffer := 0.0
	var hp := 100
	var score := 0
	var damage := 0
	var dead := 0.0
	var shield := 0.0
	var attacker := -1
	var last_hit := 0.0
	var stun := 0.0
	var dash := 0.0
	var cooldown := 0.0
	var flash := 0.0
	var power := 0.0
	var charging := false
	var jab_buffer := 0.0
	var holding := false
	var hand := 1
	var fist := 0.0
	var recovery := 0.0
	var hammer := 0.0
	var bolt := 0.0
	var held := -1
	var throw_range := 7.0
	var strike_reach := 3.26
	var strike_angle := 44.0
	var strike_kind := 0
	var strike_delay := 0.0
	var punch_pending := false
	var impact_dir := Vector3.ZERO
	var cast_length := 0.0
	var cast_hits := 0
	var cast_pending := false
	var cast_mask := 0
	var pierce_stopped := false
	var travel := 0.0
	var travel_limit := 0.0
	var recoil_velocity := Vector3.ZERO
	var pad_ready := true
	var next_use := 0.0
	var skill_cd := 0.0
	var frozen := 0.0
	var carried_by := -1
	var carrying := -1
	var ice_thrower := -1
	var ice_flight := 0.0
	var poisoned := 0.0
	var pull_left := 0.0
	var pull_vector := Vector3.ZERO
	var ko_start := Vector3.ZERO
	var ko_dir := Vector3.ZERO
	var cast := 0.0
	var combo := 0
	var combo_left := 0.0
	var bot_special := 0.0
	var skill_buffer := 0.0
	var guard := 0.0
	var guard_cd := 0.0
	var parry := 0.0
	var throw_cd := 0.0
	var diving := false
	var dive_windup := 0.0
	var dive_recovery := 0.0
	var hitstop := 0.0
	var lunge := 0.0
	var lunge_pending := false
	var lunge_strength := 0.0
	var guard_buffer := 0.0
	var guard_held := false
	var dash_buffer := 0.0
	var throw_buffer := 0.0
	var dive_buffer := 0.0
	var item_buffer := 0.0
	var pickup_buffer := 0.0
	var hold_time := 0.0
	var charge_armed := false
	var dive_power := 0.0
	var dash_followup := 0.0
	var dash_steer := Vector3.ZERO
	var bot_guard := 0.0
	var bot_threat := -1
	var reaction := 0.0
	var next_think := 0.0
	var next_attack := 0.0
	var target := -1
	var tactic := 0.0
	var release_at := 0.0
	var human := false

class Drop:
	var route := -1
	var kind: int
	var p: Vector3
	var delay := 0.0
	var life := 0.0
	var swapped_by := -1

class Cloud:
	var p := Vector3.ZERO
	var owner := 0
	var left := 3.2
	var pulse := 0.0

class Bomb:
	var start: Vector3
	var end: Vector3
	var owner: int
	var age := 0.0
	func position() -> Vector3:
		var t := clampf(age / 0.62, 0.0, 1.0)
		return start.lerp(end, t) + Vector3.UP * (0.45 + 9.5 * t * (1.0 - t))

var players: Array[Fighter] = []
var drops: Array[Drop] = []
var bombs: Array[Bomb] = []
var clouds: Array[Cloud] = []
var clock := DURATION
var countdown := 2.4
var winner := -1
var rng := RandomNumberGenerator.new()
var active := false

func reset(my_slot: int) -> void:
	rng.randomize()
	players.clear()
	drops.clear()
	bombs.clear()
	clouds.clear()
	clock = DURATION
	countdown = 1.3
	winner = -1
	active = true
	for i in COUNT:
		var f := Fighter.new()
		f.id = i
		f.human = i == my_slot
		players.append(f)
		_spawn(f, (i - my_slot) * TAU / COUNT)
		f.shield = 0
	var kinds := [0, 1, 2, 3, rng.randi_range(0,3), rng.randi_range(0,3)]
	kinds.shuffle()
	for i in DROP_COUNT:
		var drop := Drop.new()
		if i < OUTER_ROUTES.size():
			drop.route = i
		drops.append(drop)
		_scatter(drop, true)
		drop.kind = kinds[i]

func set_skin(slot: int, skin: int) -> void:
	if slot < 0 or slot >= players.size() or skin < 0 or skin >= COUNT:
		return
	var f := players[slot]
	# A late join can replace a bot during its windup. Never resolve that
	# unfinished attack using a new fighter's hitbox or skill.
	if skin != f.skin and (f.cast > 0 or f.fist > 0):
		f.cast_pending = false
		f.cast = 0.0
		f.punch_pending = false
		f.fist = 0.0
		f.lunge_pending = false
		f.lunge = 0.0
	f.skin = skin
	if f.fist <= 0 and not f.punch_pending:
		f.strike_kind = 0
		f.strike_delay = 0.0
		f.strike_reach = FIST_RANGE[skin]
		f.strike_angle = FIST_ANGLE[skin]

static func level(p: Vector3) -> float:
	return Terrain.height_at(p.x, p.z)

static func flat(p: Vector3) -> Vector3:
	return Vector3(p.x, 0, p.z)

func _spawn(f: Fighter, a: float) -> void:
	f.p = Vector3(sin(a), 0, cos(a)) * 6.0
	for attempt in 15:
		if not Cover.occupied(Vector3(f.p.x,level(f.p),f.p.z),0.25) and not _on_pad(f.p,1.3):
			break
		a += 0.21
		f.p = Vector3(sin(a),0,cos(a))*6.0
	f.facing = -f.p.normalized()
	f.p.y = level(f.p)
	f.v = Vector3.ZERO
	f.desired = Vector3.ZERO
	f.aim = f.facing
	f.hp = 100
	f.dead = 0.0
	f.shield = 1.10
	f.attacker = -1
	f.last_hit = 0
	f.jumps = 2
	f.grounded = true
	f.grace = 0.10
	f.dash = 0
	f.cooldown = 0.0
	f.stun = 0
	f.flash = 0
	f.recovery = 0
	f.fist = 0
	f.power = 0
	f.charging = false
	f.holding = false
	f.jab_buffer = 0
	f.jump_buffer = 0
	f.hammer = 0
	f.bolt = 0
	f.held = -1
	f.pad_ready = true
	f.strike_reach = FIST_RANGE[f.skin]
	f.strike_angle = FIST_ANGLE[f.skin]
	f.strike_kind = 0
	f.strike_delay = 0.0
	f.punch_pending = false
	f.impact_dir = Vector3.ZERO
	f.cast_length = 0.0
	f.cast_hits = 0
	f.cast_pending = false
	f.cast_mask = 0
	f.pierce_stopped = false
	f.travel = 0.0
	f.travel_limit = 0.0
	f.recoil_velocity=Vector3.ZERO
	f.skill_cd = 0.0
	f.frozen = 0.0
	f.carried_by = -1
	f.carrying = -1
	f.ice_thrower = -1
	f.ice_flight = 0.0
	f.poisoned = 0.0
	f.pull_left = 0.0
	f.pull_vector = Vector3.ZERO
	f.ko_dir = Vector3.ZERO
	f.ko_start = Vector3.ZERO
	f.cast = 0.0
	f.combo = 0
	f.combo_left = 0.0
	f.bot_special = rng.randf_range(1.0,3.6)
	f.skill_buffer = 0.0
	f.guard = 0.0
	f.guard_cd = 0.0
	f.parry = 0.0
	f.throw_cd = 0.0
	f.diving = false
	f.dive_windup = 0.0
	f.dive_recovery = 0.0
	f.hitstop = 0.0
	f.lunge = 0.0
	f.lunge_pending = false
	f.lunge_strength = 0.0
	f.guard_buffer = 0.0
	f.guard_held = false
	f.dash_buffer = 0.0
	f.throw_buffer = 0.0
	f.dive_buffer = 0.0
	f.item_buffer = 0.0
	f.pickup_buffer = 0.0
	f.hold_time = 0.0
	f.charge_armed = false
	f.dive_power = 0.0
	f.dash_followup = 0.0
	f.bot_guard = 0.0
	f.bot_threat=-1
	f.reaction=0
	f.throw_range = 7.0
	f.next_use = 0.0
	f.next_attack = rng.randf_range(0.20, 0.70)
	f.next_think = 0.0
	f.target = -1
	f.release_at = 0.0

func _drop_at(d: Drop, a: float, r: float, kind: int) -> void:
	d.swapped_by = -1
	d.p = Vector3(sin(a), 0, cos(a)) * r
	d.p.y = Cover.floor_at(d.p,level(d.p)+0.08)
	d.kind = kind
	d.delay = 0
	d.life = rng.randf_range(11, 18)

func _clear_drop(d: Drop) -> bool:
	if _on_pad(d.p, 1.6) or Cover.occupied(d.p,0.35):
		return false
	for other in drops:
		if d != other and other.delay <= 0 and d.p.distance_squared_to(other.p) < 7.6:
			return false
	for f in players:
		if f.p.distance_squared_to(d.p) < 3.0:
			return false
	return true

func _scatter(d: Drop, opening: bool = false) -> void:
	var kind := rng.randi_range(0,3)
	# Keep half the pickups close enough to contest from the opening melee.
	# Outer pickups alternate between strongholds and the routes behind them.
	var outer := d.route >= 0
	if outer and (opening or rng.randf() < 0.65):
		var spots: Array = OUTER_ROUTES[d.route]
		var start := rng.randi_range(0, spots.size()-1)
		for j in spots.size():
			var spot: Vector2 = spots[(start+j)%spots.size()]
			_drop_at(d,0,0,kind)
			d.p = Vector3(spot.x,0,spot.y)
			d.p.y = Cover.floor_at(d.p,INF)
			if _clear_drop(d):
				return
	var inner := 11.0 if outer else (7.2 if opening else 2.0)
	var limit := Terrain.RADIUS - 2.4 if outer else 10.8
	for attempt in 32:
		var r := sqrt(rng.randf_range(inner*inner,limit*limit))
		_drop_at(d,rng.randf_range(0, TAU),r,kind)
		if _clear_drop(d):
			return
	# If every sampled spot was occupied, retry after players have moved.
	d.delay = 0.5

static func _on_pad(p: Vector3, radius: float) -> bool:
	for point: Vector2 in Terrain.PADS:
		if point.distance_squared_to(Vector2(p.x,p.z)) < radius*radius:
			return true
	return false

func control(id: int, dir: Vector3, buttons: int, look: Vector3 = Vector3.ZERO, throw_range: float = 7.0) -> void:
	if not active or id < 0 or id >= COUNT or winner >= 0:
		return
	var f := players[id]
	if f.dead > 0:
		return
	if buttons & CANCEL or f.frozen>0 or f.pull_left>0:
		cancel_inputs(f)
		return
	if f.carrying>=0:
		buttons &= THROW_BTN|JUMP
	f.desired = flat(dir).limit_length(1.0)
	if flat(look).length_squared() > 0.01:
		f.aim = flat(look).normalized()
	elif f.desired.length_squared() > 0.01:
		f.aim = f.desired.normalized()
	f.throw_range = clampf(throw_range,3.0,13.0)
	if can_turn(f):
		f.facing = f.aim
	# Keep releases even while frozen, paused or counting down.
	if buttons & GUARD_UP:
		f.guard_held = false
		f.guard = minf(f.guard,f.parry)
	if buttons & UP:
		f.holding = false
	if countdown > 0.10:
		return
	if buttons & GUARD_DOWN and f.guard_cd <= 0.14:
		f.guard_buffer = 0.16
		f.guard_held = not (buttons & GUARD_UP)
	if buttons & SKILL and f.skill_cd<=0.15:
		f.skill_buffer = 0.22
	if buttons & THROW_BTN and f.throw_cd<=0.15:
		f.throw_buffer = 0.18
	if buttons & DIVE:
		f.dive_buffer = 0.14
	if buttons & USE:
		f.item_buffer = 0.18
	if buttons & PICK:
		f.pickup_buffer = 0.14
	if buttons & JUMP:
		f.jump_buffer = 0.17
	if buttons & DASH and f.cooldown <= 0.16:
		f.dash_buffer = 0.19
		f.dash_steer = f.desired.normalized() if f.desired.length_squared()>0.01 else f.aim
	if buttons & DOWN and not (f.charge_armed and buttons & UP):
		# One queued tap survives the current jab. Never stack up several
		# future punches, and don't extend this window through other stuns.
		f.jab_buffer = maxf(0.20,f.recovery+0.02) if f.fist>0 and f.strike_kind==0 else 0.20
		f.holding = not (buttons & UP)
		f.hold_time = 0.0
		f.charge_armed = false
	if countdown>0 or f.frozen>0 or f.stun>0 or f.hitstop>0:
		return
	_immediate(f)

static func cancel_inputs(f:Fighter) -> void:
	# Losing focus or handing a fighter back to AI is not a release to attack.
	f.desired=Vector3.ZERO
	f.holding=false
	f.jab_buffer=0
	f.skill_buffer=0
	f.jump_buffer=0
	f.item_buffer=0
	f.pickup_buffer=0
	f.dash_buffer=0
	f.throw_buffer=0
	f.dive_buffer=0
	_cancel_charge(f)
	_lower_guard(f)

static func can_turn(f:Fighter) -> bool:
	return f.fist <= 0.103 and f.cast<=0.063 and f.frozen<=0.0 and f.pull_left<=0 and f.hitstop<=0

static func devil_running(f:Fighter) -> bool:
	if f.skin!=1 or f.cast<=0:
		return false
	var age:=f.cast_length-f.cast
	return age>=DEVIL_START-0.001 and age<DEVIL_START+DEVIL_RUN+0.001

static func pull_progress(u:float) -> float:
	# The leading cheek is caught first. Most of the body's travel comes
	# during the final five ticks, with a zero-velocity finish at the seam.
	u=clampf(u,0.0,1.0)
	return u*u*u*u*(5.0-4.0*u)

static func punch_pose(f:Fighter, elapsed:float=0.0) -> Vector2:
	# The animation and the contact test share the same clock. X is the
	# outward stroke and Y is the anticipation before the arm starts forward.
	if f.fist<=0:
		return Vector2.ZERO
	var left:=f.fist-(elapsed if f.hitstop<=0 else 0.0)
	if f.punch_pending and f.strike_delay>0.0:
		var u:=clampf(1.0-(left-RETURN_TIME)/f.strike_delay,0,1)
		var draw:=smoothstep(0.0,0.29,u)*(1.0-smoothstep(0.29,0.78,u))
		return Vector2(smoothstep(0.21,1.0,u),draw)
	var duration:=0.103 if f.strike_kind==0 else 0.133
	return Vector2(1.0-smoothstep(0.0,duration,RETURN_TIME-left),0)

static func _lower_guard(f:Fighter) -> void:
	f.guard=0
	f.parry=0
	f.guard_held=false
	f.guard_buffer=0

static func _cancel_charge(f:Fighter) -> void:
	f.charging=false
	f.charge_armed=false
	f.hold_time=0
	f.power=0

static func _cancel_dive(f: Fighter) -> void:
	f.diving = false
	f.dive_windup = 0.0
	f.dive_power = 0.0

func _immediate(f:Fighter) -> void:
	if f.cast>0.065 or f.dive_recovery>0:
		return
	if f.pickup_buffer>0:
		f.pickup_buffer=0
		var d := nearby_drop(f)
		if d:
			_collect(d, f)
	if f.item_buffer>0 and f.held>=0:
		f.item_buffer=0
		_use_item(f)
	if f.dash_buffer>0 and f.cooldown<=0:
		_lower_guard(f)
		# Dodging preserves the held punch and its current windup.
		f.dash_buffer=0
		_cancel_dive(f)
		f.dash_dir=f.dash_steer
		f.recoil_velocity=Vector3.ZERO
		f.dash=0.145
		f.punch_pending=false
		f.lunge_pending=false
		f.lunge=0
		f.cooldown=DASH_WAIT
		f.cast=0
		f.fist=0
		f.recovery=minf(f.recovery,0.035)
		f.v.y=maxf(0.0,f.v.y)
		_emit_effect(RUSH,f.p,f.id,0)
	elif f.guard_buffer>0 and f.guard_cd<=0:
		_cancel_charge(f)
		if f.diving:
			f.v.y=maxf(f.v.y,-3.0)
		_cancel_dive(f)
		f.guard_buffer=0
		f.guard=0.96 if f.guard_held else PARRY_TIME
		f.punch_pending=false
		f.lunge_pending=false
		f.guard_cd=GUARD_CD
		f.parry=PARRY_TIME
		f.facing=f.aim
		f.dash=0
		f.dash_followup=0
		f.lunge=0
		f.cast=0
		f.fist=0
		f.jab_buffer=0
		f.recovery=0
		f.v=flat(f.v).limit_length(RUN_SPEED[f.skin])+Vector3.UP*f.v.y
		_emit_effect(GUARD_START,f.p+Vector3.UP,f.id,0)

func _nearest(f: Fighter, max_dist: float, facing_bias: float) -> int:
	var choice := -1
	var best := 99999.0
	for g in players:
		if g == f or g.dead > 0 or g.shield > 0:
			continue
		var dif := g.p - f.p
		var dist := dif.length()
		if dist > max_dist:
			continue
		var metric := dist - f.facing.dot(flat(dif).normalized()) * facing_bias
		if metric < best:
			best = metric
			choice = g.id
	return choice

func _think(f: Fighter, dt: float) -> void:
	f.bot_special -= dt
	# React to a visible preparation, never to the opponent's input buffer.
	# A missed decision cannot be retried every frame of the same swing.
	if f.target>=0:
		var threat:=players[f.target]
		var danger:=threat.punch_pending or threat.cast_pending or threat.charging or threat.guard>0 or threat.diving
		if not danger:
			f.bot_threat=-1
		elif f.bot_threat!=threat.id:
			f.bot_threat=threat.id
			f.reaction=rng.randf_range(0.165,0.29) if rng.randf()<0.54 else 99.0
		else:
			f.reaction-=dt
	if f.bot_guard>0:
		f.bot_guard -= dt
		if f.bot_guard<=0:
			control(f.id,f.desired,GUARD_UP,f.aim)
	f.next_think -= dt
	f.next_attack -= dt
	if f.holding:
		f.release_at -= dt
		if f.release_at <= 0:
			control(f.id, f.desired, UP, f.aim, f.throw_range)
	if f.next_think > 0:
		return
	f.next_think = rng.randf_range(0.085, 0.155)
	var here := flat(f.p)
	var flags := 0
	if here.length() > Terrain.RADIUS - 1.6:
		if not f.grounded and f.v.y < 2 and f.jumps > 0:
			flags |= JUMP
		if here.length() > Terrain.RADIUS - 0.35:
			flags |= DASH
		control(f.id, -here.normalized(), flags)
		return
	if f.target < 0 or players[f.target].dead > 0 or players[f.target].shield > 0 or rng.randf() < 0.095:
		f.target = _nearest(f, Terrain.RADIUS*2.0 + 1.0, 0.35)
		f.tactic = rng.randf_range(-1, 1)
	var dir := -here.normalized()
	var dist := 20.0
	var look := dir
	var goal_y := f.p.y
	if f.target >= 0:
		var rival := players[f.target]
		goal_y = rival.p.y
		var offset := flat(rival.p) - here
		dir = offset.normalized()
		look = dir
		dist = offset.length()
		var can_react:=f.bot_threat==f.target and f.reaction<=0 and f.stun<=0 and f.frozen<=0
		if can_react:
			f.reaction=99.0
		if can_react and rival.guard>0 and dist<THROW_RANGE and f.throw_cd<=0:
			flags |= THROW_BTN
		elif can_react and rival.diving and dist<SLAM_RADIUS and f.cooldown<=0:
			dir=-dir
			flags |= DASH
		elif can_react and rival.cast_pending and dist<SKILL_RANGES[rival.skin] and f.cooldown<=0:
			dir=dir.cross(Vector3.UP) if rival.skin!=0 else -dir
			flags |= DASH
		elif can_react and f.guard_cd<=0 and dist<4.4 and (rival.charging or rival.punch_pending):
			flags |= GUARD_DOWN
			f.bot_guard=0.35
			f.next_attack=0.45
		elif f.p.y-rival.p.y>1.6 and not f.grounded and dist<2.8 and rng.randf()<0.28:
			flags |= DIVE
		if flags&DASH:
			control(f.id,dir,flags,look,dist)
			return
		if dist < 2.4 and f.next_attack > 0.30:
			dir = (-0.38 * dir + dir.cross(Vector3.UP) * f.tactic)
		elif dist < 4.4 and dist > 2.35:
			dir = (dir + dir.cross(Vector3.UP) * f.tactic * 0.62).normalized()
		if flags==0 and dist < (REACH[2]-0.25 if f.hammer > 0 else FIST_RANGE[f.skin]-0.12) and absf(f.p.y - rival.p.y) < HEIGHT_LIMIT[0] and f.next_attack <= 0 and not Cover.blocked(f.p+Vector3.UP,rival.p+Vector3.UP):
			flags |= DOWN
			f.release_at = rng.randf_range(0.34, 0.66) if rng.randf() < 0.31 else 0.04
			f.next_attack = f.release_at + rng.randf_range(0.50, 1.0)
			dir = offset.normalized()*clampf((dist-1.75)*0.7,0.05,1.0)
		elif dist > 4.1 and dist < 7 and rng.randf() < 0.095:
			flags |= DASH
		if flags==0 and f.skill_cd<=0 and f.bot_special<=0 and dist<SKILL_RANGES[f.skin]*0.85 and absf(rival.p.y-f.p.y)<1.5 and not Cover.blocked(f.p+Vector3.UP,rival.p+Vector3.UP):
			flags |= SKILL
			f.bot_special = SKILL_CD[f.skin]+rng.randf_range(0.6,2.6)
	if f.held >= 0 and f.next_use <= 0:
		if f.held == BOMB and dist < 13.0:
			look = flat(players[f.target].p + players[f.target].v * 0.24 - f.p).normalized()
			flags |= USE
		elif (f.held == HEART and f.hp <= 78) or f.held == BOLT or (f.held == HAMMER and dist < 6.5):
			flags |= USE
	if dist > 2.2 and f.held < 0:
		var best := minf(5.5, dist * 0.85)
		for d in drops:
			if d.delay > 0 or (d.kind == HEART and f.hp > 75):
				continue
			var delta := flat(d.p - f.p)
			var cost := (delta.length()+absf(d.p.y-f.p.y)*0.6) * (0.42 if d.kind == HEART and f.hp < 50 else 1.0)
			if cost < best:
				best = cost
				dir = delta.normalized()
				look = dir
				goal_y = d.p.y
	# If a bridge separates the bot from its goal, first get clear of the
	# deck. Jumping directly below it just bonks the underside indefinitely.
	if absf(goal_y-f.p.y)>2.3:
		var bridge: AABB = Cover.Forts.BLOCKS[Cover.Forts.BRIDGE]
		if Cover.within(bridge, f.p, 0.6) and ((goal_y>=bridge.end.y-0.1 and f.p.y<bridge.position.y) or (goal_y<bridge.position.y-1.0 and f.p.y>=bridge.end.y-0.1)):
			dir = Vector3.RIGHT if f.p.x > bridge.get_center().x else Vector3.LEFT
	var obstacle := Cover.occupied(f.p+dir*1.25)
	if obstacle and (f.grounded or (f.jumps>0 and f.v.y<1.8)) and Cover.ceiling(f.p,f.p.y+Cover.BODY_HEIGHT)==INF:
		flags |= JUMP
	elif f.grounded and rng.randf() < 0.018:
		flags |= JUMP
	control(f.id, dir * 0.92, flags, look, dist)

static func reach_for(skin: int, kind: int) -> float:
	if kind == 2:
		return REACH[2]
	return FIST_RANGE[skin] + (HEAVY_BONUS if kind == 1 else 0.0)

static func angle_for(skin: int, kind: int) -> float:
	if kind == 2:
		return HALF_ANGLE[2]
	return FIST_ANGLE[skin] + (14.0 if kind == 1 else 0.0)

static func special_length(at: Vector3, facing: Vector3, skin: int) -> float:
	if skin == 1 or skin == 3:
		return Cover.clearance(at,facing,SKILL_RANGES[skin],0.56 if skin==1 else 0.04)
	return SKILL_RANGES[skin]

static func attack_type(f: Fighter) -> int:
	if f.hammer > 0:
		return 2
	return 1 if f.power >= 0.54 or f.dash>0.0 or f.dash_followup>0.0 else 0

static func vertical_limit(f:Fighter,kind:int) -> float:
	if f.grounded:
		return HEIGHT_LIMIT[kind]
	return 1.10 if kind==2 else 0.90

static func invulnerable(f: Fighter) -> bool:
	return f.dead > 0 or f.shield > 0 or f.dash > 0.025 or f.hitstop > 0

static func in_sector(f: Fighter, g: Fighter, kind: int, facing: Vector3) -> bool:
	if f == g or invulnerable(g):
		return false
	var delta := g.p - f.p
	var across := flat(delta)
	var reach := reach_for(f.skin,kind)
	if absf(delta.y) > vertical_limit(f,kind) or across.length_squared() > reach*reach:
		return false
	if not f.grounded and g.grounded and delta.y < -0.05:
		return false
	if facing.dot(across.normalized()) < cos(deg_to_rad(angle_for(f.skin,kind))):
		return false
	if Cover.blocked(f.p+Vector3.UP,g.p+Vector3.UP):
		return false
	# A ridge between the two heads blocks the blow.
	for ratio in [0.27,0.5,0.73]:
		var p := f.p.lerp(g.p,ratio)
		if level(p) > p.y + 0.91:
			return false
	return true

func _guarded(f:Fighter, g:Fighter) -> bool:
	if g.guard<=0 or g.facing.dot(flat(f.p-g.p).normalized())<0.10:
		return false
	var where := g.p+Vector3.UP+g.facing*0.64
	if g.parry>0:
		f.stun=0.36
		f.hitstop=0.065
		f.v=-f.facing*6.5
		f.fist=0
		f.combo=0
		f.combo_left=0.0
		f.dash=0.0
		f.lunge=0.0
		f.jab_buffer=0
		_cancel_charge(f)
		g.cooldown=0
		g.recovery=0
		g.guard_cd=minf(0.55,g.guard_cd)
		_emit_effect(PARRY,where,g.id,f.id)
	else:
		g.v += flat(g.p-f.p).normalized()*6.8
		f.hitstop=0.025
		g.guard=maxf(0,g.guard-0.19)
		_emit_effect(BLOCK,where,g.id,f.id)
	return true

func nearby_ice(f:Fighter) -> Fighter:
	var best:=ICE_RANGE+0.001
	var closest:Fighter
	if f.frozen>0 or f.dead>0 or f.carrying>=0 or Cover.occupied(_lift_at(f),0.22):
		return null
	for ice in players:
		if ice.frozen<=0 or ice.carried_by>=0 or ice.ice_flight>0 or invulnerable(ice):
			continue
		var offset:=flat(ice.p-f.p)
		if offset.length()>=best or absf(ice.p.y-f.p.y)>1.7 or f.facing.dot(offset.normalized())<THROW_DOT:
			continue
		if not Cover.blocked(f.p+Vector3.UP,ice.p+Vector3.UP):
			best=offset.length()
			closest=ice
	return closest

static func _lift_at(f:Fighter) -> Vector3:
	return f.p+Vector3.UP*1.90+f.facing*0.16

static func ice_velocity(dir:Vector3) -> Vector3:
	return dir*17.5+Vector3.UP*0.7

func _drop_ice(f:Fighter) -> void:
	if f.carrying<0:
		return
	var ice:=players[f.carrying]
	f.carrying=-1
	ice.carried_by=-1
	ice.grounded=false
	ice.v=f.facing*3.6

func _break_ice(ice:Fighter) -> void:
	if ice.frozen<=0:
		return
	if ice.carried_by>=0:
		_drop_ice(players[ice.carried_by])
	ice.frozen=0
	ice.ice_thrower=-1
	ice.ice_flight=0.0
	_emit_effect(ICE_BREAK,ice.p+Vector3.UP,ice.id,0,ice.id)

func _handle_ice(f:Fighter) -> bool:
	if f.carrying>=0:
		var ice:=players[f.carrying]
		_drop_ice(f)
		ice.ice_thrower=f.id
		ice.ice_flight=0.90
		ice.frozen=maxf(1.0,ice.frozen)
		ice.attacker=f.id
		ice.last_hit=4.0
		ice.v=ice_velocity(f.facing)
		f.recoil_velocity=-f.facing*3.5
		_emit_effect(ICE_THROW,ice.p+Vector3.UP,f.id,0,ice.id)
		return true
	var ice:=nearby_ice(f)
	if not ice:
		return false
	f.carrying=ice.id
	f.fist=0
	f.throw_cd=0.12
	f.skill_buffer=0
	f.dash_buffer=0
	f.dive_buffer=0
	f.item_buffer=0
	f.pickup_buffer=0
	ice.carried_by=f.id
	ice.v=Vector3.ZERO
	ice.grounded=false
	ice.frozen=maxf(1.5,ice.frozen)
	ice.p=_lift_at(f)
	_emit_effect(ICE_GRAB,ice.p+Vector3.UP,f.id,0,ice.id)
	return true

func _check_flight(ice:Fighter,prev:Vector3,dt:float) -> void:
	var owner:=players[ice.ice_thrower]
	ice.ice_flight=maxf(0,ice.ice_flight-dt)
	var collision:=flat(ice.p-prev-ice.v*dt).length()>0.01
	var direction:=flat(ice.v).normalized()
	for victim in players:
		if victim==ice or victim==owner or invulnerable(victim):
			continue
		if absf(victim.p.y-ice.p.y)>1.64 or flat(ice.p-victim.p).length()>1.54:
			continue
		if Cover.blocked(ice.p+Vector3.UP,victim.p+Vector3.UP):
			continue
		_hit(owner,victim,direction,24,15.0)
		collision=true
		break
	if ice.grounded or collision or ice.ice_flight<=0:
		_break_ice(ice)
		ice.v=direction*3.0+Vector3.UP*1.4
		ice.stun=0.12
		ice.grounded=false

func _throw_enemy(f:Fighter) -> void:
	_lower_guard(f)
	_cancel_charge(f)
	f.throw_buffer=0
	f.facing=f.aim
	f.shield=0
	f.dash=0
	f.dash_followup=0
	f.lunge=0
	_cancel_dive(f)
	f.cast=0
	f.jab_buffer=0
	f.throw_cd=THROW_CD
	f.recovery=0.17
	f.fist=RETURN_TIME
	f.punch_pending=false
	f.strike_delay=0
	f.strike_kind=1
	f.strike_angle=minf(angle_for(f.skin,1),rad_to_deg(acos(THROW_DOT)))
	f.strike_reach=THROW_RANGE
	if _handle_ice(f):
		return
	var grabbed:Fighter
	var nearest:=THROW_RANGE+0.001
	for g in players:
		if g.cast_pending:
			continue
		if not in_sector(f,g,0,f.facing) and not in_sector(f,g,1,f.facing):
			continue
		var d:=flat(g.p-f.p)
		if d.length()<nearest and d.normalized().dot(f.facing)>=THROW_DOT:
			nearest=d.length()
			grabbed=g
	if not grabbed:
		f.throw_cd=0.48
		_emit_effect(SWING,f.p+Vector3.UP,f.id,0)
		return
	_lower_guard(grabbed)
	_hit(f,grabbed,f.facing,14,15.5)
	grabbed.v.y=8.4
	grabbed.stun=0.235
	_emit_effect(THROW,grabbed.p+Vector3.UP,f.id,grabbed.id)

func _slam(f:Fighter) -> void:
	var power := f.dive_power
	_cancel_dive(f)
	f.dive_recovery = DIVE_RECOVERY
	f.recovery = DIVE_RECOVERY
	f.v = Vector3.ZERO
	f.shield=0.0
	_emit_effect(SLAM,f.p,f.id,0)
	for g in players:
		if f==g or invulnerable(g):
			continue
		var d:=flat(g.p-f.p)
		if d.length()>SLAM_RADIUS or absf(g.p.y-f.p.y)>1.25 or Cover.blocked(f.p+Vector3.UP,g.p+Vector3.UP):
			continue
		if _guarded(f,g):
			continue
		_hit(f,g,d.normalized() if d.length()>0.01 else f.facing,roundi(15+11*power),9.5+5.5*power,HEAVY_STOP)

func _deflect(f:Fighter,kind:int) -> void:
	for i in bombs.size():
		var old:=bombs[i]
		var pos:=old.position()
		var diff:=pos-f.p-Vector3.UP
		if old.owner==f.id or absf(diff.y)>1.45 or flat(diff).length()>f.strike_reach+0.25:
			continue
		if flat(diff).length()>0.42 and flat(diff).normalized().dot(f.facing)<cos(deg_to_rad(angle_for(f.skin,kind)+8.0)):
			continue
		if Cover.blocked(f.p+Vector3.UP,pos):
			continue
		var b:=bomb_for(f,f.facing,f.throw_range,pos-Vector3.UP*0.45)
		bombs[i]=b
		f.lunge_pending=false
		f.hitstop=maxf(f.hitstop,0.033)
		_emit_effect(REFLECT,pos,f.id,old.owner)

func _strike(f: Fighter) -> void:
	_lower_guard(f)
	var rushing := f.dash>0.0 or f.dash_followup>0.0
	var strength := smoothstep(0.12, 1.0, f.power)
	var kind := attack_type(f)
	f.facing = f.aim
	if rushing:
		f.lunge=0.22
		f.dash=0.0
		f.dash_followup=0
		f.v=f.facing*10.5 + Vector3.UP*f.v.y
		_emit_effect(LUNGE,f.p+Vector3.UP,f.id,0)
	f.strike_reach = reach_for(f.skin,kind)
	f.strike_kind=kind
	f.strike_angle=angle_for(f.skin,kind)
	var frames:=9
	if kind==2 or strength>0.36:
		frames=16
	if rushing:
		frames=12 if strength>0.36 else 8
	if f.bolt>0:
		frames-=1
	f.strike_delay=frames/60.0
	f.punch_pending=true
	f.hand *= -1
	f.fist = RETURN_TIME+f.strike_delay
	var reset:=0.083 if kind==0 else 0.103
	f.recovery = maxf(f.strike_delay+reset,(FIST_TIME[f.skin] + 0.105 * strength) * (0.85 if f.bolt > 0 else 1.0))
	f.charging = false
	f.jab_buffer = 0
	f.shield = 0
	f.power = 0
	f.lunge_pending=rushing
	f.lunge_strength=strength

func _resolve_punch(f:Fighter) -> void:
	if f.dead>0 or f.hitstop>0 or f.stun>0 or f.frozen>0 or f.fist<=0:
		return
	if f.punch_pending and f.fist<=RETURN_TIME+0.0001:
		f.punch_pending=false
		f.fist=RETURN_TIME
		_emit_effect(SWING,f.p+Vector3.UP,f.id,f.strike_kind)
		_punch_contact(f,f.strike_kind,f.lunge_strength,f.lunge_pending)
	elif not f.punch_pending and f.lunge_pending and f.fist>RETURN_TIME-0.06:
		_punch_contact(f,f.strike_kind,f.lunge_strength,true)

func _punch_contact(f:Fighter,kind:int,strength:float,rushing:bool) -> void:
	var long_arm := kind==2
	_deflect(f,kind)
	var landed := false
	for g in players:
		if not in_sector(f, g, kind, f.facing):
			continue
		f.lunge_pending=false
		if _guarded(f,g):
			if f.stun>0:
				break
			continue
		if not landed:
			f.combo = (f.combo % 3)+1 if f.combo_left>0 else 1
			f.combo_left = 1.08
			landed = true
		var dir := flat(g.p - f.p).normalized()
		var finisher := f.combo==3
		var damage: int = FIST_DAMAGE[f.skin] + roundi(22 * strength) + (12 if long_arm else 0) + (6 if finisher else 0) + (8 if rushing else 0)
		if not f.human:
			damage = roundi(damage * 0.83)
		var force := (17.0 if finisher else 6.2) + strength * 12.0 + (5.6 if long_arm else 0.0) + (6.0 if rushing else 0.0)
		var pause:=HEAVY_STOP if kind!=0 or force>11 else LIGHT_STOP
		_hit(f, g, dir, damage, force,pause)
	if landed and f.stun<=0:
		# One impulse per punch, independent of targets hit. Movement input
		# remains responsive and cover still constrains the recoil.
		var kick := 2.5 if f.hitstop<0.06 else 4.6
		f.recoil_velocity=-f.facing*kick
		if rushing:
			f.v-=f.facing*maxf(0,f.v.dot(f.facing)-2.5)

func _hit(f: Fighter, g: Fighter, dir: Vector3, damage: int, force: float, pause:float=0.0, stop_attacker:=true) -> void:
	# Check only the victim here. A single sweep or blast must finish testing
	# all of its targets even after the first contact stops the attacker.
	if winner >= 0 or invulnerable(g):
		return
	var armored := g.cast_pending and damage < g.hp
	if not armored:
		_interrupt(g)
	g.hp -= damage
	f.damage += damage
	g.attacker = f.id
	g.last_hit = 4.0
	g.hitstop = pause if pause>0 else (HEAVY_STOP if force>11 else LIGHT_STOP)
	if stop_attacker and f.dead<=0:
		f.hitstop = maxf(f.hitstop, g.hitstop)
	g.impact_dir=dir
	g.flash = HIT_TIME * (1.0 if force>11 else 0.78)
	if not armored:
		g.stun = 0.067 + force * 0.005
		g.v = dir * (force * (1.0 + (100 - g.hp) * 0.004)) + Vector3.UP * (2.6 + force * 0.20)
		g.grounded = false
		g.jumps = mini(g.jumps, 1)
	_emit_effect(HIT, g.p + Vector3.UP, f.id, damage, g.id)
	if g.hp <= 0:
		_out(g)

func _interrupt(g:Fighter) -> void:
	_drop_ice(g)
	_break_ice(g)
	g.pull_left=0.0
	if g.cast_pending:
		_emit_effect(SKILL_RESULT,g.p+Vector3.UP,g.id,0,g.id)
	g.punch_pending=false
	g.jab_buffer=0
	g.lunge_pending=false
	g.cast=0.0
	g.cast_pending=false
	g.lunge = 0.0
	g.recoil_velocity=Vector3.ZERO
	_cancel_dive(g)
	g.dash_followup = 0.0
	_lower_guard(g)
	_cancel_charge(g)
	g.fist = 0

func _out(g: Fighter) -> void:
	if winner >= 0:
		return
	_interrupt(g)
	g.dive_recovery=0.0
	g.poisoned=0.0
	g.ko_start=g.p
	g.ko_dir=flat(g.v).normalized()
	if g.ko_dir.is_zero_approx():
		g.ko_dir=flat(g.p).normalized() if flat(g.p).length()>0.01 else -g.facing
	g.hp = 0
	g.dead = KO_TIME
	var killer := g.attacker if g.last_hit > 0 else -1
	if killer >= 0:
		players[killer].score += 1
		if players[killer].score >= LIMIT:
			winner = killer
	_emit_effect(KNOCKOUT, g.p + Vector3.UP * 0.8, g.id, killer)
	if killer>=0:
		var score:=players[killer].score
		if score==1:
			for other in players:
				if other.id!=killer and other.score>0:
					return
		if score==1 or score==LIMIT-1 or score==LIMIT:
			_emit_effect(MILESTONE,g.p,killer,score)

func _special(f: Fighter) -> void:
	_lower_guard(f)
	_cancel_charge(f)
	_cancel_dive(f)
	f.lunge=0
	f.dash=0
	f.recoil_velocity=Vector3.ZERO
	f.dash_followup=0
	f.lunge_pending=false
	f.punch_pending=false
	f.cast_length=CAST_LENGTH[f.skin]
	f.cast=f.cast_length
	f.cast_hits=0
	f.cast_mask=0
	f.pierce_stopped=false
	f.travel=0
	f.skill_cd=SKILL_CD[f.skin]
	f.skill_buffer=0
	f.recovery=0.13
	f.jab_buffer=0
	f.fist=0
	f.shield=0
	f.facing=f.aim
	f.cast_pending=CAST_DELAY[f.skin]>0
	if f.cast_pending:
		f.recovery=f.cast_length-0.05
		f.v.y=minf(f.v.y,2.0)
		_emit_effect(WINDUP,f.p+Vector3.UP,f.id,f.skin)
	else:
		_release_skill(f)

func _result(f:Fighter) -> void:
	if f.cast_hits==COUNT-1:
		# Shared punctuation, only for a true sweep. Movement and controller
		# state are never rewound and menu input remains live.
		for g in players:
			if g.dead<=0:
				g.hitstop=maxf(g.hitstop,0.19)
	_emit_effect(SKILL_RESULT,f.p+Vector3.UP,f.id,f.cast_hits)

func _release_skill(f:Fighter) -> void:
	f.cast_pending=false
	var source:=f.p+Vector3.UP
	var length:=special_length(source,f.facing,f.skin)
	_emit_effect(SPECIAL,source,f.id,f.skin)
	if f.skin==1:
		f.travel_limit=length
		f.shield=DEVIL_RUN+0.075
		f.v=Vector3.ZERO
		return
	if f.skin==4:
		var cloud:=Cloud.new()
		cloud.owner=f.id
		cloud.p=f.p
		cloud.p.y=Cover.floor_at(f.p,f.p.y+0.1)
		for i in range(clouds.size()-1,-1,-1):
			if clouds[i].owner == f.id:
				clouds.remove_at(i)
		clouds.append(cloud)
		return
	for g in players:
		if g==f or invulnerable(g) or winner>=0:
			continue
		var offset:=flat(g.p-f.p)
		var bearing:=offset.normalized()
		var forward:=f.facing.dot(offset)
		if absf(f.p.y-g.p.y)>1.7 or Cover.blocked(source,g.p+Vector3.UP):
			continue
		if f.skin==3:
			if forward<0 or forward>length or absf(f.facing.cross(offset).y)>0.95:
				continue
		elif offset.length()>length:
			continue
		if level(f.p.lerp(g.p,0.5)) > (g.p.y + f.p.y) * 0.5 + 1.0:
			continue
		var factor:=1.0 if f.human else 0.78
		var before:=g.hp
		match f.skin:
			0:
				_hit(f,g,bearing,roundi(22*factor),16.5)
			2:
				if bearing.dot(f.facing)>=cos(deg_to_rad(36.0)):
					_hit(f,g,bearing,roundi(35*factor),19.5)
			3:
				_hit(f,g,bearing,roundi(16*factor),2.0)
				if g.dead<=0 and not g.cast_pending:
					cancel_inputs(g)
					g.frozen=ICE_TIME
					g.v=Vector3.ZERO
					_emit_effect(ICE_FORM,g.p+Vector3.UP,f.id,0,g.id)
			5:
				if bearing.dot(f.facing)>=cos(deg_to_rad(55.0)):
					_hit(f,g,-bearing,roundi(14*factor),5.0)
					if g.dead<=0 and not g.cast_pending:
						g.stun=0.25
						g.v=-bearing*clampf((offset.length()-1.5)*3.32,0.0,17.4)
					f.hp=mini(100,f.hp+9)
		if g.hp<before:
			f.cast_hits+=1
	_result(f)

func _devil_step(f:Fighter,dt:float) -> void:
	# Move the body through the telegraphed lane. Sweep only this tick's
	# segment and mark each target once, including through hit stop.
	var elapsed:=f.cast_length-f.cast-DEVIL_START
	var t:=clampf((elapsed+dt)/DEVIL_RUN,0.0,1.0)
	var advance:=maxf(0.0,f.travel_limit*(0.5-0.5*cos(t*PI))-f.travel)
	var previous:=f.p
	var next:=previous+f.facing*advance
	if flat(next).length()>Terrain.RADIUS-0.12:
		next=flat(next).limit_length(Terrain.RADIUS-0.12)+Vector3.UP*previous.y
	f.p=Cover.resolve(previous,next)
	if f.grounded:
		var floor_y:=Cover.floor_at(f.p,previous.y+0.3,0.24)
		if absf(floor_y-previous.y)<0.58:
			f.p.y=floor_y
		else:
			f.grounded=false
	f.travel+=flat(f.p-previous).length()
	var segment:=flat(f.p-previous)
	for g in players:
		if f==g or invulnerable(g) or (f.cast_mask & (1<<g.id)) or winner>=0:
			continue
		var delta:=flat(g.p-previous)
		var along:=f.facing.dot(delta)
		if along < -0.001 or along>segment.length()+0.001:
			continue
		var lateral:=delta-f.facing*along
		var across:=lateral.length()
		var core:=across<=DEVIL_CORE+0.00001
		if across>DEVIL_WIDTH+0.00001 or absf(g.p.y-f.p.y)>1.7:
			continue
		if Cover.blocked(g.p-lateral+Vector3.UP,g.p+Vector3.UP):
			continue
		if not core and (g.carried_by>=0 or g.ice_flight>0 or g.cast_pending):
			continue
		# Classify once, before suction moves an outer target into the core.
		f.cast_mask|=1<<g.id
		f.cast_hits+=1
		var damage:=0
		var inward:=-lateral.normalized() if across>0.001 else Vector3.ZERO
		var grounded:=g.grounded
		if core:
			damage=23 if f.human else 18
			# An earlier suction-only contact must not consume the dash's
			# single impact pause. Later victims still have their own stop.
			_hit(f,g,inward if not inward.is_zero_approx() else f.facing,damage,2.0,LIGHT_STOP,not f.pierce_stopped)
			f.pierce_stopped=true
		elif g.frozen<=0:
			_interrupt(g)
		if g.dead<=0 and not g.cast_pending:
			cancel_inputs(g)
			g.dash=0.0
			g.pull_left=DEVIL_RUN
			g.pull_vector=-lateral
			g.impact_dir=inward
			g.stun=DEVIL_RUN
			g.grounded=grounded
			g.v=Vector3.ZERO
		_emit_effect(PIERCE,g.p+Vector3.UP,f.id,damage,g.id)
	if t>=0.999 or winner>=0:
		f.cast=minf(f.cast,CAST_LENGTH[1]-DEVIL_START-DEVIL_RUN-0.002)
		_result(f)

func _poison(dt:float) -> void:
	for i in range(clouds.size()-1,-1,-1):
		var cloud := clouds[i]
		cloud.left -= dt
		cloud.pulse -= dt
		if cloud.left<=0.00001:
			clouds.remove_at(i)
			continue
		if cloud.pulse>0.00001:
			continue
		cloud.pulse=0.40
		for g in players:
			if winner>=0 or g.id==cloud.owner or invulnerable(g) or g.dash>0:
				continue
			if flat(g.p-cloud.p).length()>POISON_RADIUS or absf(g.p.y-cloud.p.y)>POISON_HEIGHT or Cover.blocked(g.p+Vector3.UP,cloud.p+Vector3.UP):
				continue
			g.hp -= 7
			players[cloud.owner].damage+=7
			g.attacker=cloud.owner
			g.last_hit=4.0
			g.poisoned=0.44
			_emit_effect(TOXIN,g.p+Vector3.UP,cloud.owner,7,g.id)
			if g.hp<=0:
				_out(g)

func _punch_input(f:Fighter, dt:float) -> void:
	# Fire on the press. A deliberate hold winds up the opposite hand for
	# a follow-through. A quick release can never trigger a second attack.
	if f.jab_buffer>0 and f.recovery<=0:
		_cancel_charge(f)
		_strike(f)
		f.charge_armed=f.holding and f.stun<=0
		return
	if not f.charge_armed:
		return
	f.hold_time=minf(CHARGE_TIME, f.hold_time+dt)
	if f.hold_time>=0.135:
		f.charging=true
		f.power=clampf((f.hold_time-0.135)/(CHARGE_TIME-0.135),0,1)
	# Full power is a stable state. Only a real release commits the blow,
	# using the current aim and positions rather than the original jab's.
	if not f.holding:
		if f.hold_time>=0.235 and f.recovery<=0.02:
			f.charge_armed=false
			_strike(f)
		else:
			_cancel_charge(f)

func _walk(f: Fighter, dt: float) -> void:
	if f.hitstop>0:
		return
	f.dive_recovery = maxf(0.0, f.dive_recovery - dt)
	if f.dive_windup > 0:
		f.dive_windup = maxf(0.0, f.dive_windup - dt)
		if f.dive_windup <= 0:
			f.v = -Vector3.UP * 23.0
	f.lunge=maxf(0.0,f.lunge-dt)
	f.dash_followup=maxf(0.0,f.dash_followup-dt)
	f.throw_cd=maxf(0.0,f.throw_cd-dt)
	f.guard_cd=maxf(0.0,f.guard_cd-dt)
	f.parry=maxf(0.0,f.parry-dt)
	f.guard=maxf(0.0,f.guard-dt)
	if not f.guard_held:
		f.guard=minf(f.guard,f.parry)
	f.skill_cd = maxf(0,f.skill_cd-dt)
	f.cast = maxf(0,f.cast-dt)
	f.poisoned=maxf(0,f.poisoned-dt)
	if f.frozen>0:
		if f.frozen<=dt+0.00001:
			_break_ice(f)
		else:
			f.frozen-=dt
	f.combo_left = maxf(0,f.combo_left-dt)
	if f.combo_left<=0:
		f.combo = 0
	f.skill_buffer = maxf(0,f.skill_buffer-dt)
	f.cooldown = maxf(0, f.cooldown - dt)
	f.shield = maxf(0, f.shield - dt)
	f.last_hit -= dt
	f.flash = maxf(0, f.flash - dt)
	f.stun = maxf(0, f.stun - dt)
	f.recovery = maxf(0, f.recovery - dt)
	f.fist = maxf(0, f.fist - dt)
	f.hammer = maxf(0, f.hammer - dt)
	f.bolt = maxf(0, f.bolt - dt)
	f.next_use = maxf(0.0, f.next_use - dt)
	if f.carried_by>=0:
		return
	if f.cast_pending and f.cast_length-f.cast+0.0001>=CAST_DELAY[f.skin]:
		_release_skill(f)
	if devil_running(f):
		_devil_step(f,dt)
		return
	if can_turn(f):
		f.facing = f.aim
	if f.dash>0 and f.dash<=dt:
		f.dash_followup=0.085
	f.dash = maxf(0, f.dash - dt)
	f.grace = maxf(0, f.grace - dt)
	var pulled:=f.pull_left>0
	if pulled:
		# Only the perpendicular projection changes. Integrate the ease curve
		# over this tick so every target finishes on the original dash line.
		var before:=1.0-f.pull_left/DEVIL_RUN
		f.pull_left=f.pull_left-dt if f.pull_left>dt+0.00001 else 0.0
		var after:=1.0-f.pull_left/DEVIL_RUN
		var progress:=pull_progress(after)-pull_progress(before)
		f.v=f.pull_vector*progress/dt+Vector3.UP*f.v.y
	elif f.frozen>0:
		if f.ice_flight<=0:
			f.v=flat(f.v).move_toward(Vector3.ZERO,dt*7.2)+Vector3.UP*f.v.y
	elif f.cast>0.065:
		f.v=Vector3.UP*f.v.y
	elif f.stun <= 0 and f.frozen <= 0 and f.dive_recovery <= 0:
		_immediate(f)
		if f.throw_buffer>0 and f.throw_cd<=0 and f.fist<=0.103:
			_throw_enemy(f)
		elif f.skill_buffer>0 and f.skill_cd<=0 and f.fist<=0.103:
			_special(f)
		if f.jump_buffer > 0 and f.jumps > 0 and f.cast<=0:
			_cancel_dive(f)
			_lower_guard(f)
			f.v.y = 14.8 if f.jumps == 2 else 13.15
			f.jump_buffer = 0
			f.grounded = false
			f.grace = 0
			f.jumps -= 1
			_emit_effect(STEP, f.p, f.id, f.jumps)
		var elevation:=f.p.y-Cover.floor_at(f.p,f.p.y+0.02,0.1)
		if f.cast<=0 and not f.grounded and f.dive_buffer>0 and elevation>=0.38 and not f.diving:
			_lower_guard(f)
			_cancel_charge(f)
			f.dive_buffer=0
			f.jab_buffer=0
			f.diving=true
			f.dive_windup=DIVE_WINDUP
			f.dive_power=clampf(elevation/4.0,0,1)
			f.dash=0
			f.dash_followup=0
			f.lunge=0
			f.cast=0
			f.fist=0
			f.punch_pending=false
			f.lunge_pending=false
			f.v=Vector3.ZERO
			f.recoil_velocity=Vector3.ZERO
		if f.cast>0.065:
			f.v=Vector3.UP*f.v.y
		elif f.dive_windup>0:
			f.v=Vector3.ZERO
		elif f.diving:
			var slide:=flat(f.v).move_toward(f.desired*5.0,40*dt)
			f.v=slide+Vector3.UP*f.v.y
		elif f.dash > 0:
			if f.desired.length_squared()>0.01 and f.dash_dir.dot(f.desired)>-0.8:
				f.dash_dir=f.dash_dir.lerp(f.desired.normalized(),0.24).normalized()
			f.v = f.dash_dir * 23.5 + Vector3.UP * f.v.y
		else:
			var speed: float = RUN_SPEED[f.skin] * (1.0 if f.human else 0.88) * (1.42 if f.bolt > 0 else 1.0)
			var accel := 175.0 if f.grounded else 82.0
			if f.charging:
				speed *= 0.94
			if f.guard>0:
				speed *= 0.74
			if f.carrying>=0:
				speed*=0.82
			var desired := f.desired * speed
			var horizontal:=flat(f.v)
			if f.dash_followup>0:
				horizontal=horizontal.limit_length(speed*1.12)
			if f.lunge>0.06:
				accel=42.0
			elif horizontal.dot(desired)<0.0 or desired.is_zero_approx():
				accel*=1.55
			var velocity := horizontal.move_toward(desired, accel * dt)
			f.v = velocity + Vector3.UP * f.v.y
		if not f.diving and f.cast<=0.065:
			_punch_input(f,dt)
	f.jump_buffer -= dt
	f.jab_buffer -= dt
	f.dive_buffer -= dt
	f.throw_buffer -= dt
	f.guard_buffer -= dt
	f.item_buffer -= dt
	f.pickup_buffer -= dt
	f.dash_buffer -= dt
	if f.hitstop>0 or f.dive_windup>0:
		return
	f.v.y -= GRAVITY * dt
	var prev := f.p
	f.p += (f.v+f.recoil_velocity) * dt
	if pulled and f.pull_left<=0:
		# The final tick's average speed is not the exit velocity of the
		# curve. Stop on the seam instead of carrying that speed past it.
		f.v=Vector3.UP*f.v.y
	f.recoil_velocity = f.recoil_velocity.move_toward(Vector3.ZERO,dt*48.0)
	f.p = Cover.resolve(prev,f.p)
	if f.carrying>=0 and Cover.occupied(_lift_at(f),0.20):
		f.p=prev
		f.v=Vector3.ZERO
	var cap := Cover.ceiling(f.p,prev.y+Cover.BODY_HEIGHT)
	if f.v.y>0 and f.p.y + Cover.BODY_HEIGHT>cap:
		f.p.y = cap - Cover.BODY_HEIGHT
		f.v.y = 0.0
	var floor_y := Cover.floor_at(f.p,prev.y+0.08,0.24)
	var inside := flat(f.p).length() <= Terrain.RADIUS
	var above := prev.y >= level(prev)-0.15 or f.p.y >= floor_y-0.58
	var stepping := f.grounded and prev.y-floor_y<0.53
	if inside and (stepping or (above and f.p.y <= floor_y and f.v.y <= 0)):
		f.p.y = floor_y
		f.v.y = 0
		f.grounded = true
		f.grace = 0.11
		f.jumps = 2
		if f.diving:
			_slam(f)
		if not _on_pad(f.p,1.1):
			f.pad_ready = true
		elif f.pad_ready and f.frozen<=0:
			f.pad_ready = false
			f.grounded = false
			f.grace = 0.0
			f.jumps = 1
			f.v.y = 18.1
			_emit_effect(PAD,f.p,f.id,0)
	else:
		if inside and f.p.y < floor_y - 0.15 and not above:
			# Don't cut through the cliff when returning from over the sea.
			f.p.x = prev.x
			f.p.z = prev.z
		f.grounded = false
		if f.grace <= 0:
			f.jumps = mini(f.jumps, 1)
		if f.p.y < Terrain.SEA_LEVEL or flat(f.p).length() > Terrain.RADIUS + 6.0:
			_out(f)
	if f.ice_flight>0:
		_check_flight(f,prev,dt)

static func _push_footing(f: Fighter, shift: Vector3) -> void:
	var old := f.p
	f.p = Cover.resolve(old,old+shift)
	# A shove down a continuous slope keeps the feet planted. Falling off a
	# box, bridge or island edge still goes through the normal gravity step.
	if f.grounded and flat(f.p).length_squared() <= Terrain.RADIUS*Terrain.RADIUS and is_equal_approx(old.y,level(old)):
		var ground := level(f.p)
		if ground < old.y and is_equal_approx(ground,Cover.floor_at(f.p, old.y+0.12,0.24)):
			f.p.y = ground

static func _separates(f:Fighter) -> bool:
	return f.dead<=0 and f.hitstop<=0 and f.dash<=0 and not devil_running(f) and f.carried_by<0 and f.ice_flight<=0 and f.pull_left<=0

func _separate() -> void:
	for f in players:
		if not _separates(f):
			continue
		for j in range(f.id + 1, COUNT):
			var g := players[j]
			if not _separates(g) or absf(g.p.y - f.p.y) > 1.22:
				continue
			var d := flat(g.p - f.p)
			var dist := d.length()
			var spacing:=1.34+(0.31 if g.frozen>0 else 0.0)+(0.31 if f.frozen>0 else 0.0)
			if dist >= spacing:
				continue
			var n := d / dist if dist > 0.001 else Vector3.RIGHT
			if (g.frozen>0)!=(f.frozen>0):
				var ice:=g if g.frozen>0 else f
				var pusher:=f if ice==g else g
				var normal:=n if ice==g else -n
				var speed:=clampf(pusher.v.dot(normal),0,8.4)
				if speed>0.2 and not Cover.blocked(ice.p+Vector3.UP,pusher.p+Vector3.UP):
					ice.v+=normal*maxf(0,speed-ice.v.dot(normal))
					ice.attacker=pusher.id
					ice.last_hit=4.0
			var push := n * ((spacing - dist) * 0.5)
			_push_footing(g,push)
			_push_footing(f,-push)
		if f.grounded and flat(f.p).length() <= Terrain.RADIUS:
			var y := Cover.floor_at(f.p,f.p.y+0.12,0.24)
			if f.p.y-y > 0.52:
				f.grounded = false
			else:
				f.p.y = y

func nearby_drop(f: Fighter) -> Drop:
	var nearest: Drop
	var best := PICK_RANGE * PICK_RANGE
	for d in drops:
		if d.delay > 0 or absf(d.p.y-f.p.y)>1.3:
			continue
		var dist := d.p.distance_squared_to(f.p)
		if dist < best and not Cover.blocked(f.p+Vector3.UP,d.p+Vector3.UP):
			best = dist
			nearest = d
	return nearest

func _collect(d: Drop, f: Fighter) -> void:
	f.pickup_buffer=0
	var old := f.held
	f.held = d.kind
	if old >= 0:
		d.kind = old
		d.swapped_by = f.id
		d.life = 12.0
	else:
		d.delay = rng.randf_range(3.2, 5.4)
	f.next_use = 0.22
	_emit_effect(TAKE, d.p + Vector3.UP, f.id, f.held)

static func bomb_for(f: Fighter, dir: Vector3, length: float, launch:=Vector3.INF) -> Bomb:
	var b := Bomb.new()
	b.owner = f.id
	b.start = f.p + Vector3.UP * 0.88 if launch==Vector3.INF else launch
	b.end = flat(f.p + dir * clampf(length,3.0,13.0)).limit_length(Terrain.RADIUS-0.16)
	b.end.y = Cover.floor_at(b.end,b.start.y+2.25)
	var last := b.start + Vector3.UP*0.45
	# The ballistic guide and the authoritative throw use the same terrain samples.
	for i in range(1,24):
		b.age = i * 0.62 / 24.0
		var pos := b.position()
		if pos.y < level(pos)+0.28 or Cover.blocked(last,pos):
			b.end = Vector3(last.x,Cover.floor_at(last,last.y+0.06),last.z)
			break
		last = pos
	b.age = 0.0
	return b

func _use_item(f: Fighter) -> void:
	var kind := f.held
	if kind < 0:
		return
	match kind:
		HEART:
			if f.hp >= 100:
				return
			f.hp = mini(100, f.hp + 45)
		BOLT:
			f.bolt = 7.5
		HAMMER:
			f.hammer = 8
		BOMB:
			if bombs.size() >= DROP_COUNT:
				return
			bombs.append(bomb_for(f, f.aim, f.throw_range))
			f.shield = 0.0
	f.held = -1
	_emit_effect(USE_ITEM,f.p + Vector3.UP,f.id,kind)

func tick(dt: float) -> void:
	if not active or winner >= 0:
		return
	if countdown > 0:
		countdown = maxf(0, countdown - dt)
		return
	clock = maxf(0, clock - dt)
	# Advance both sides of an impact before simulation so avatar order
	# cannot shorten a victim's freeze by one tick. Camera and input stay live.
	for f in players:
		f.hitstop = f.hitstop-dt if f.hitstop>dt+0.0001 else 0.0
	for f in players:
		if f.dead > 0:
			f.dead -= dt
			if f.dead <= 0:
				var a := rng.randf_range(0, TAU)
				_spawn(f, a)
				_emit_effect(REVIVE, f.p, f.id, 0)
			continue
		if not f.human and f.frozen<=0 and f.pull_left<=0:
			_think(f, dt)
		_walk(f, dt)
		if winner >= 0:
			return
	_separate()
	for f in players:
		if f.carried_by>=0:
			f.p=_lift_at(players[f.carried_by])
		_resolve_punch(f)
		if winner>=0:
			return
	_poison(dt)
	for d in drops:
		if d.delay > 0:
			d.delay -= dt
			if d.delay <= 0:
				_scatter(d)
			continue
		d.life -= dt
		if d.life < 0:
			_scatter(d)
		for f in players:
			if d.swapped_by==f.id:
				if f.p.distance_squared_to(d.p)<2.0:
					continue
				d.swapped_by=-1
			if f.dead <= 0 and f.held < 0 and f.frozen<=0 and f.carrying<0 and f.p.distance_squared_to(d.p) < 1.30 and not Cover.blocked(f.p+Vector3.UP,d.p+Vector3.UP):
				if not f.human and d.kind == HEART and f.hp > 80:
					continue
				_collect(d, f)
				break
	for i in range(bombs.size() - 1, -1, -1):
		var b := bombs[i]
		b.age += dt
		if b.age >= 0.67:
			_emit_effect(BOOM, b.end + Vector3.UP * 0.6, b.owner, 0)
			for g in players:
				if g.id != b.owner and g.p.distance_to(b.end) < BLAST_RADIUS and not Cover.blocked(g.p+Vector3.UP,b.end+Vector3.UP*0.5):
					var dir := flat(g.p - b.end)
					if dir.length_squared() < 0.01:
						dir = flat(g.p - players[b.owner].p)
					_hit(players[b.owner], g, dir.normalized(), 38, 15.5)
			bombs.remove_at(i)
	if clock <= 0 and winner < 0:
		winner = leader()
		_emit_effect(MILESTONE,players[winner].p,winner,LIMIT)

func leader() -> int:
	var best := players[0]
	for f in players:
		if f.score > best.score or (f.score == best.score and f.damage > best.damage):
			best = f
	return best.id


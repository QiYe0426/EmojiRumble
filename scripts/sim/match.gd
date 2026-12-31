extends RefCounted
## Fixed-step authority for local play and network rooms. The renderer only
## consumes positions, timers and events. No collision nodes per body part.
const Terrain = preload("res://scripts/sim/island_geo.gd")
const Cover = preload("res://scripts/sim/cover.gd")
const Bomb = preload("res://scripts/sim/bomb_motion.gd")
const COUNT := 6
const LIMIT := 5
const REPLAY_POINTS := 23
const SWEEP_DURATION := 1.85
const SWEEP_BANNER := .79
const SWEEP_APPROACH := .55
const SWEEP_FIRST := SWEEP_APPROACH + .70
const SWEEP_RETURN := 1.
const SWEEP_LENGTH := SWEEP_FIRST + SWEEP_RETURN
const SWEEP_STEP := .50
const DURATION := 120.0

static func sweep_duration_for(n: int) -> float:
	return SWEEP_LENGTH + SWEEP_STEP * (n - 1)

static func advance_sweep(left: float, dt: float, n: int) -> float:
	# Leave the trailing HUD in real seconds. Encode the variable length
	# camera move in the first part of the shared replay timer.
	if left > SWEEP_BANNER:
		var rate := (SWEEP_DURATION - SWEEP_BANNER) / sweep_duration_for(n)
		var remaining := (left - SWEEP_BANNER) / rate - dt
		return SWEEP_BANNER + minf(remaining, remaining * rate)
	return maxf(0., left - dt)
const DASH_WAIT := 0.72
const THROW_CD := 1.25
const SLAM_RADIUS := 3.85
const DIVE_WINDUP := 0.23
const DIVE_RECOVERY := 0.34
const WALL_STUN_BONUS := 1.0
const BLEED_TIME := 3.0
const HUNT_TIME := 5.0
const HUNT_FINISH := 100
const LAUGH_FORCE := 21.5
const LIGHT_STOP := 3.0 / 60.0
const HEAVY_STOP := 5.0 / 60.0
const POISON_RADIUS := 3.65
const RING_OUT_RADIUS := Terrain.RADIUS + 8.0
const MAX_PERCENT := 65535 # u16 in room snapshots
const CONTACT_RADIUS := 1.45
const HEAVY_RADIUS := 1.70
const HAMMER_RADIUS := 2.05
const ICE_TIME := 4.0
const ICE_CHARGE_MIN := 22.0/60.0
const ICE_CHARGE_FULL := 3.2
const ICE_TURN_RATE := deg_to_rad(56.0)
const ICE_FAN_RANGE := 13.0
const ICE_BEAM_RANGE := 50.0
const ICE_BASE := 2.0
const ICE_TIP := 5.2
const ICE_DRIFT := 0.8
const ICE_DRIFT_FULL := 0.15
const ICE_GLIDE_SPEED := 4.5
const ICE_WINDOW := 16 # Authoritative release samples at 60 Hz.
const SLOW_TIME := 1.0
const SLOW_FACTOR := 0.5
const STEALTH_TIME := 6.0
const VORTEX_COST := 5
const VORTEX_RADIUS := Terrain.RADIUS*.75
const VORTEX_DURATION := 10.
const VORTEX_CD := 1.5
const VORTEX_SIGHT := 5.
const VORTEX_LANDING_SIGHT := 3.
# Keep an unambiguous planar heading for the feet and the network at the poles.
const MAX_ELEVATION := deg_to_rad(89.999)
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
const SKILL := 64
const SKILL_UP := 128
const THROW_BTN := 512
const DIVE := 1024
const CANCEL := 2048
const THROW_DOT := 0.65
const SKILL_NAMES := ["弹力震波","魔影裂隙","火箭重拳","冰霜锥","毒雾","心动牵引"]
const SKILL_HINTS := ["震飞周围敌人","隐身 %d 秒，伤到对手会现身"%STEALTH_TIME,"受击可反击，冻结时不能使用","点按减速，长按蓄力冻结","留下持续伤害的毒圈","拉近前方敌人，降低自身百分比"]
const SKILL_CD := [4.2, 3.8, 4.6, 5.6, 5.4, 5.2]
const SKILL_RANGES := [4.5,5.6,6.6,ICE_BEAM_RANGE,3.65,5.8]
const DEVIL_WIDTH := 3.45
const DEVIL_CORE := 1.50
const SKILL_ANGLES := [180.0, rad_to_deg(atan(DEVIL_WIDTH/SKILL_RANGES[1])), 48.0,
	rad_to_deg(atan((ICE_TIP-ICE_BASE)/ICE_BEAM_RANGE)), 180.0, 44.0]
const FIST_RANGE := [6.225,5.91,6.735,7.155,6.465,6.06]
const FIST_ANGLE := [56.0,61.0,52.0,47.0,73.0,66.0]
const ASSIST_DISTANCE := [1.05,0.78,0.95]
const JAB_PLANT := 4./9. # Tracking jabs plant on tick four, connect on tick nine.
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
const REACH := [FIST_RANGE[0], FIST_RANGE[0]+HEAVY_BONUS, 7.50]
const HALF_ANGLE := [FIST_ANGLE[0], FIST_ANGLE[0]+14.0, 84.0]
const HEIGHT_LIMIT := [2.45,2.85,3.20]
const PICKUP_RADIUS := 1.95
const PAD_RADIUS := 1.65
const BLAST_RADIUS := 3.8
const BLAST_DAMAGE := 55
const BLAST_FORCE := 22.0
const HIGH_THROW := 7.0
const BOMB_FLIGHT := Bomb.HIGH_TIME
const BOMB_FUSE := Bomb.FUSE
const BOMB_RADIUS := Bomb.RADIUS
const BOMB_BAT_DISTANCE := [3.60, 4.80, 5.60] # First landing on level ground.
const BOMB_CONTACT := 0.92
const BOMB := 0
const BOLT := 1
const PARALYSIS_TIME := .50
const HEART := 2
const HAMMER := 3
const HAMMER_TIME := 8.0
const HAMMER_REFRESH := 2.0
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
const FROST_FAN := 12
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
const CAST_LENGTH := [0.54,22.0/60,0.50,0.58,0.34,0.39]
const CAST_DELAY := [16.0/60,DEVIL_START,17.0/60,ICE_CHARGE_MIN,10.0/60,13.0/60]

signal effect(kind: int, at: Vector3, who: int, value: int, victim: int)

func _emit_effect(kind:int, at:Vector3, who:int, value:int, victim:int=-1) -> void:
	effect.emit(kind,at,who,value,victim)

# These records hold values only. A replay may begin after a victim has
# moved, shattered out of an ice block, or already left the arena.
class Contact:
	var id := -1
	var at := Vector3.ZERO
	var facing := Vector3.FORWARD
	var source := Vector3.ZERO
	var time := 0.0
	var dir := Vector3.ZERO
	var frozen := false
	# Preserve ice already present at contact, including a first impact.
	var stuck_in_ice := false
	var ice_cracked := false
	var ice_dir := Vector3.ZERO
	var armored := false
	var core := false
	var velocity := Vector3.ZERO

class Sweep:
	var caster := -1
	var skin := 0
	var origin := Vector3.ZERO
	var facing := Vector3.FORWARD
	var airborne := false
	var hand := 1
	var power := 0.0
	var hits: Array[Contact] = []

class IceSnapshot:
	var origin:Vector3
	var axis:Vector3
	var airborne:bool
	var positions:=PackedVector3Array()
	var eligible:=0
	var charge:float
	var clock:float

class Fighter:
	var id: int
	var active := true
	# The slot never changes. A local game defaults to one skin per slot.
	var skin: int = -1:
		get:
			return id if skin < 0 else skin
	var p := Vector3.ZERO
	var v := Vector3.ZERO
	var previous_p := Vector3.INF
	var facing := Vector3.FORWARD
	var aim := Vector3.ZERO
	# The body, movement and footwork stay upright. Only the attack tilts.
	var aim_pitch := 0.0
	var attack_pitch := 0.0
	var desired := Vector3.ZERO
	var dash_dir := Vector3.ZERO
	var grounded := true
	var ledge := 0 # 1 hangs from the lip, 2 pulls up onto the platform.
	var ledge_top := Vector3.ZERO
	var ledge_start := Vector3.ZERO
	var ledge_time := 0.
	var ledge_lock := 0.
	var jumps := 2
	var grace := 0.0
	var jump_buffer := 0.0
	var hp := 0 # Accumulated damage percentage since respawn
	var score := 0
	var damage := 0
	var dead := 0.0
	var shield := 0.0
	var attacker := -1
	var last_hit := 0.0
	var hit_origin := Vector3.ZERO
	var hit_path := PackedVector3Array()
	var separation_left := 0.
	var stun := 0.0
	var wall_armed := false
	var rocket_airborne := false
	var wall_stun := 0.0
	var bleeding := 0.0
	var hunt := 0.0
	var hunt_damage := PackedByteArray()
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
	var paralysis := 0.0
	var rift_bolt := false
	var held := -1
	var bomb_age := 0.0
	var throw_range := 7.0
	var strike_offset := Vector3.ZERO # From chest to fist at full extension
	var strike_lock := -1 # Authoritative target during the current swing
	var strike_bomb := false
	var strike_kick := false
	var strike_reach := FIST_RANGE[0]
	var strike_angle := FIST_ANGLE[0]
	var strike_kind := 0
	var strike_delay := 0.0
	var punch_pending := false
	var impact_dir := Vector3.ZERO
	# The force is captured at contact, not recomputed from a moving caster.
	# Use the real control clocks so carrying ice, hitstop and overlapping
	# stuns cannot let a second presentation timer drift out of sync.
	var reaction_skin := -1
	var reaction_dir := Vector3.ZERO
	var reaction_left:float:
		get:
			match reaction_skin:
				0,2,5: return stun
				1: return pull_left
				3: return frozen
				4: return poisoned
			return 0.
	var cast_length := 0.0
	var cast_hits := 0
	var cast_pending := false
	var cast_mask := 0
	var pierce_stopped := false
	var travel := 0.0
	var travel_limit := 0.0
	# Authoritative sweep origin. A dash can climb a slope after release.
	var rift_rise := 0.0
	var rift_record: Sweep
	var rift_release_clock := 0.0
	var recoil_velocity := Vector3.ZERO
	var pad_ready := true
	var next_use := 0.0
	var skill_cd := 0.0
	var stealth := 0.0
	var devil_energy := 0
	var vortex_left := 0.
	var vortex_center := Vector3.ZERO
	# Stay on the storm clock through a knockout and the final cooldown.
	var vortex_cycle := false
	var shadow_rift := false
	var shadow_strike := false
	var ice_held := false
	var ice_charge := 0.0
	var ice_steps := 0
	var blink_serial := 0
	var ice_sights: Array[Vector3] = []
	var ice_frames:Array[IceSnapshot]=[]
	var ice_snapshot:IceSnapshot
	var slowed := 0.0
	var frozen := 0.0
	var ice_cracked := false
	var carried_by := -1
	var carrying := -1
	var ice_thrower := -1
	var ice_flight := 0.0
	var poisoned := 0.0
	var pull_left := 0.0
	var pull_vector := Vector3.ZERO
	var pull_step := 0.0 # Fraction of the pull curve not yet applied during hit stop.
	var ko_start := Vector3.ZERO
	var ko_dir := Vector3.ZERO
	var cast := 0.0
	var combo := 0
	var combo_left := 0.0
	var bot_special := 0.0
	var skill_buffer := 0.0
	var skill_aim := Vector3.ZERO
	var throw_cd := 0.0
	var diving := false
	var dive_windup := 0.0
	var dive_recovery := 0.0
	var hitstop := 0.0
	var lunge := 0.0
	var lunge_pending := false
	var lunge_strength := 0.0
	var dash_buffer := 0.0
	var throw_buffer := 0.0
	var dive_buffer := 0.0
	var item_buffer := 0.0
	var hold_time := 0.0
	var charge_armed := false
	var release_buffered := false
	var dive_power := 0.0
	var dash_followup := 0.0
	var dash_steer := Vector3.ZERO
	var bot_threat := -1
	var reaction := 0.0
	var next_think := 0.0
	var next_attack := 0.0
	var target := -1
	var tactic := 0.0
	var release_at := 0.0
	var human := false

	func _init() -> void:
		hunt_damage.resize(COUNT)

	func reset_hunt(seconds:=0.) -> void:
		hunt=seconds
		hunt_damage.fill(0)

class Drop:
	var route := -1
	var kind: int
	var p: Vector3
	var delay := 0.0
	var life := 0.0
	var swapped_by := -1

class Cloud:
	var record: Sweep
	var elapsed := -1.0
	var hit_mask := 0
	var bolt := false # Eligible only on the release pulse.
	var p := Vector3.ZERO
	var airborne := false
	var owner := 0
	var left := 3.2
	var pulse := 0.0

var player_count: int = COUNT:
	set(value):
		player_count = clampi(value, 2, COUNT)
var players: Array[Fighter] = []
var drops: Array[Drop] = []
var bombs: Array[Bomb] = []
var clouds: Array[Cloud] = []
var clock := DURATION
var countdown := 2.4
var winner := -1
var winning_victim := -1 # A timeout has no final knockout.
var winning_origin := Vector3.ZERO
var winning_path := PackedVector3Array()
var sweep: Sweep = null
var sweep_owner := -1
var sweep_left := 0.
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
	winning_victim = -1
	winning_path.clear()
	sweep = null
	sweep_owner = -1
	sweep_left = 0.
	active = true
	for i in COUNT:
		var f := Fighter.new()
		f.id = i
		f.active = i < player_count
		f.human = f.active and i == my_slot
		players.append(f)
		if f.active:
			_spawn(f, (i - my_slot) * TAU / player_count)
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
	if skin != f.skin:
		f.reset_hunt()
		f.stealth = 0.
		f.devil_energy=0
		f.vortex_left=0.
		f.vortex_center=Vector3.ZERO
		f.vortex_cycle=false
		f.shadow_rift=false
		f.shadow_strike=false
		_clear_ice_sights(f)
		f.ice_charge = 0.
		f.ice_steps = 0
		f.blink_serial = 0
		f.ice_held = false
		f.skill_buffer = 0.
		f.skill_aim = Vector3.ZERO
	if skin != f.skin and (f.cast > 0 or f.fist > 0):
		_cancel_rift(f)
		_cancel_cast(f)
		f.punch_pending = false
		f.fist = 0.0
		f.lunge_pending = false
		f.lunge = 0.0
	f.skin = skin
	if f.fist <= 0 and not f.punch_pending:
		f.strike_bomb = false
		f.strike_kick = false
		f.strike_kind = 0
		f.strike_delay = 0.0
		f.strike_reach = FIST_RANGE[skin]
		f.strike_angle = FIST_ANGLE[skin]

static func level(p: Vector3) -> float:
	return Terrain.height_at(p.x, p.z)

static func flat(p: Vector3) -> Vector3:
	return Vector3(p.x, 0, p.z)

static func elevation(ray:Vector3) -> float:
	return clampf(atan2(ray.y,flat(ray).length()),-MAX_ELEVATION,MAX_ELEVATION)

static func tilted(heading:Vector3, pitch:float) -> Vector3:
	return heading*cos(pitch)+Vector3.UP*sin(pitch)

static func attack_axis(f:Fighter) -> Vector3:
	return tilted(f.facing,f.attack_pitch)

static func skill_axis(f:Fighter) -> Vector3:
	return f.facing if f.skin in [0,4] else attack_axis(f)

static func ice_duration(held:float) -> float:
	if held+.00001<ICE_CHARGE_MIN:
		return 0.
	return lerpf(.5,ICE_TIME,clampf(inverse_lerp(ICE_CHARGE_MIN,ICE_CHARGE_FULL,held),0.,1.))

func ice_snapshot(f:Fighter) -> IceSnapshot:
	var sample:=IceSnapshot.new()
	sample.origin=f.p
	sample.axis=skill_axis(f)
	sample.charge=f.ice_charge
	sample.airborne=not f.grounded
	sample.clock=clock
	for g in players:
		sample.positions.append(g.p)
		if not invulnerable(g):
			sample.eligible|=1<<g.id
	return sample

static func _clear_ice_sights(f:Fighter) -> void:
	f.ice_sights.clear()
	f.ice_frames.clear()
	f.ice_snapshot=null

func _spawn(f: Fighter, a: float) -> void:
	f.p = Vector3(sin(a), 0, cos(a)) * 6.0
	for attempt in 15:
		if not Cover.occupied(Vector3(f.p.x,level(f.p),f.p.z),0.25) and not _on_pad(f.p,PAD_RADIUS+0.2):
			break
		a += 0.21
		f.p = Vector3(sin(a),0,cos(a))*6.0
	f.facing = -f.p.normalized()
	f.p.y = level(f.p)
	f.v = Vector3.ZERO
	f.previous_p = Vector3.INF
	f.desired = Vector3.ZERO
	f.aim = f.facing
	f.aim_pitch = 0.
	f.attack_pitch = 0.
	f.ice_charge = 0.
	f.ice_steps = 0
	f.ice_held = false
	_clear_ice_sights(f)
	f.slowed = 0.
	f.hp = 0
	f.dead = 0.0
	f.shield = 1.10
	f.attacker = -1
	f.last_hit = 0
	f.hit_path.clear()
	f.jumps = 2
	f.grounded = true
	f.ledge=0
	f.ledge_top=Vector3.ZERO
	f.ledge_start=Vector3.ZERO
	f.ledge_time=0.
	f.ledge_lock=0.
	f.grace = 0.10
	f.dash = 0
	f.cooldown = 0.0
	f.stun = 0
	f.wall_armed = false
	f.rocket_airborne = false
	f.wall_stun = 0.0
	f.bleeding = 0.0
	f.reset_hunt()
	f.flash = 0
	f.recovery = 0
	f.fist = 0
	_cancel_charge(f)
	f.jab_buffer = 0
	f.jump_buffer = 0
	f.hammer = 0
	f.bolt = 0
	f.paralysis = 0.
	f.rift_bolt = false
	f.held = -1
	f.bomb_age = 0.0
	f.pad_ready = true
	f.strike_reach = FIST_RANGE[f.skin]
	f.strike_angle = FIST_ANGLE[f.skin]
	f.strike_kind = 0
	f.strike_delay = 0.0
	f.punch_pending = false
	f.impact_dir = Vector3.ZERO
	_reaction(f)
	f.strike_offset = Vector3.ZERO
	f.strike_lock = -1
	f.strike_bomb = false
	f.strike_kick = false
	f.cast_length = 0.0
	f.cast_hits = 0
	f.rift_record = null
	f.cast_pending = false
	f.cast_mask = 0
	f.pierce_stopped = false
	f.travel = 0.0
	f.travel_limit = 0.0
	f.recoil_velocity=Vector3.ZERO
	if not f.vortex_cycle:
		f.skill_cd = 0.0
	f.shadow_rift=false
	f.shadow_strike=false
	f.stealth = 0.0
	f.frozen = 0.0
	f.ice_cracked = false
	f.carried_by = -1
	f.carrying = -1
	f.ice_thrower = -1
	f.ice_flight = 0.0
	f.poisoned = 0.0
	f.pull_left = 0.0
	f.pull_step = 0.0
	f.pull_vector = Vector3.ZERO
	f.ko_dir = Vector3.ZERO
	f.ko_start = Vector3.ZERO
	f.cast = 0.0
	f.combo = 0
	f.combo_left = 0.0
	f.bot_special = rng.randf_range(1.0,3.6)
	f.skill_buffer = 0.0
	f.skill_aim = Vector3.ZERO
	f.throw_cd = 0.0
	f.diving = false
	f.dive_windup = 0.0
	f.dive_recovery = 0.0
	f.hitstop = 0.0
	f.lunge = 0.0
	f.lunge_pending = false
	f.lunge_strength = 0.0
	f.dash_buffer = 0.0
	f.throw_buffer = 0.0
	f.dive_buffer = 0.0
	f.item_buffer = 0.0
	f.dive_power = 0.0
	f.dash_followup = 0.0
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
	if _on_pad(d.p, PAD_RADIUS+0.5) or Cover.occupied(d.p,0.35):
		return false
	for other in drops:
		if d != other and other.delay <= 0 and d.p.distance_squared_to(other.p) < 7.6:
			return false
	for f in players:
		if f.active and f.p.distance_squared_to(d.p) < PICKUP_RADIUS*PICKUP_RADIUS:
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
	if not f.active or f.dead > 0:
		return
	if buttons & CANCEL:
		cancel_inputs(f)
		return
	# A held punch is already armed. Record the release even if this
	# frame rejects movement and all new attacks. Its stored power stays
	# unchanged until _punch_input can commit the single follow-up.
	if buttons & UP and f.holding:
		f.holding=false
		f.release_buffered=f.charge_armed and f.charging and hard_controlled(f)
	if buttons & SKILL_UP:
		f.ice_held=false
	if look.length_squared() > 0.01:
		if not flat(look).is_zero_approx():
			f.aim = flat(look).normalized()
		elif f.aim.is_zero_approx():
			f.aim=f.facing
		f.aim_pitch = elevation(look)
	elif flat(dir).length_squared() > 0.01:
		f.aim = flat(dir).normalized()
		f.aim_pitch = 0.
	# A frozen fighter cannot break the ice with a counter or store a cast.
	if f.frozen>0.:
		_clear_buffers(f)
		return
	if f.ledge!=0:
		f.desired=flat(dir).limit_length(1.)
		if f.ledge==1 and buttons & JUMP: f.jump_buffer=.17
		return
	# A ready rocket can still clear ordinary stun, including hitstop.
	if buttons & SKILL and f.skin==2 and f.skill_cd<=0 and countdown<=0 and f.carrying<0 and (hard_controlled(f) or f.hitstop>0):
		_counter_rocket(f)
		return
	if f.pull_left>0 or f.paralysis>0:
		_clear_buffers(f)
		return
	if f.carrying>=0:
		buttons &= THROW_BTN|JUMP
	f.desired = flat(dir).limit_length(1.0)
	f.throw_range = clampf(throw_range,3.0,13.0)
	# Turning after key-up must not redirect a committed skill.
	if can_turn(f) or (f.punch_pending and f.strike_angle>0.):
		f.facing = f.aim
		f.attack_pitch = f.aim_pitch
	if countdown > 0.10 or hard_controlled(f):
		return
	if buttons & SKILL and f.skill_cd<=0.15:
		f.skill_buffer = 0.22
		f.skill_aim=tilted(f.aim,f.aim_pitch) if f.skin in [1,2,5] else Vector3.ZERO
		f.ice_held = f.skin==3 and not (buttons & SKILL_UP)
	if buttons & THROW_BTN and f.throw_cd<=0.15:
		f.throw_buffer = 0.18
	if buttons & DIVE:
		f.dive_buffer = 0.14
	if buttons & USE:
		f.item_buffer = 0.18
	if buttons & JUMP:
		f.jump_buffer = 0.17
	if buttons & DASH and f.cooldown <= 0.16:
		f.dash_buffer = 0.19
		f.dash_steer = f.desired.normalized() if f.desired.length_squared()>0.01 else f.aim
	if buttons & DOWN and not f.charge_armed:
		# One queued tap survives the current jab. Never stack up several
		# future punches, and don't extend this window through other stuns.
		f.jab_buffer = maxf(0.20,f.recovery+0.02) if f.fist>0 and f.strike_kind==0 else 0.20
		f.holding = not (buttons & UP)
		f.hold_time = 0.0
		f.charge_armed = false
	if countdown>0 or f.hitstop>0:
		return
	_immediate(f)

static func cancel_inputs(f:Fighter) -> void:
	# Losing focus or handing a fighter back to AI is not a release to attack.
	if f.skin==3 and f.cast_pending:
		_cancel_cast(f)
	_clear_buffers(f)
	_cancel_charge(f)

static func _cancel_cast(f:Fighter) -> void:
	# Pending ends on release, before any contact. A miss or a live cloud
	# still spends cooldown even when the caster is hit during recovery.
	if f.cast_pending:
		f.skill_cd=0.
		f.recovery=0.
	f.cast_pending=false
	f.cast=0.
	f.rocket_airborne=false
	f.ice_charge=0.
	_clear_ice_sights(f)

static func _clear_buffers(f:Fighter) -> void:
	# Being hit cancels queued actions and the current swing. The other
	# hand keeps its existing hold, including any release awaiting recovery.
	f.desired=Vector3.ZERO
	if not f.charge_armed:
		f.holding=false
	f.jab_buffer=0
	f.skill_buffer=0
	f.skill_aim=Vector3.ZERO
	f.ice_held=false
	f.jump_buffer=0
	f.item_buffer=0
	f.dash_buffer=0
	f.throw_buffer=0
	f.dive_buffer=0

static func hard_controlled(f:Fighter) -> bool:
	return f.stun>0 or f.wall_stun>0 or f.paralysis>0 or f.frozen>0 or f.pull_left>0 or f.dive_recovery>0

static func armored(f:Fighter) -> bool:
	# Continuing to aim a charged ice cone cannot grant indefinite armor.
	# Allow for the half-float round trip at frame 22 on guests.
	return f.cast_pending and f.skin!=2 and (f.skin!=3 or f.ice_charge<=ICE_CHARGE_MIN+.0002)

static func can_turn(f:Fighter) -> bool:
	return f.ledge==0 and f.fist<=0.103 and f.cast<=0.063 and f.hitstop<=0 and not hard_controlled(f)

static func vortex_ready(f:Fighter) -> bool:
	# A fifth energy point replaces the ordinary skill immediately.
	return f.skin==1 and f.devil_energy>=VORTEX_COST and f.vortex_left<=0.

static func can_ice_step(f:Fighter) -> bool:
	return f.skin==3 and f.ice_steps>0 and f.active and f.dead<=0. and not f.cast_pending and f.carrying<0 and f.carried_by<0 and not f.diving and f.dive_windup<=0. and can_turn(f)

static func step_floor(point:Vector3,upper:bool) -> Vector3:
	if not point.is_finite() or not Cover.on_island(point):
		return Vector3.INF
	var at:=Vector3(point.x,level(point),point.z)
	if upper:
		at.y=Cover.floor_at(at,INF)
	# The server chooses the surface. Do not place a body inside a wall
	# or let a point over open water consume a charge.
	if Cover.occupied(at) or Cover.rift_exit(at).y>at.y+.01:
		return Vector3.INF
	return at

func ice_step(id:int,point:Vector3,upper:bool) -> bool:
	if not active or id<0 or id>=player_count or winner>=0 or countdown>0. or sweep_left>SWEEP_BANNER:
		return false
	var f:=players[id]
	if not can_ice_step(f): return false
	var dest:=step_floor(point,upper)
	if dest==Vector3.INF: return false
	_emit_effect(ICE_FORM,f.p+Vector3.UP,id,0,id)
	f.p=dest
	f.previous_p=dest
	f.v=Vector3.ZERO
	f.dash=0.
	f.recoil_velocity=Vector3.ZERO
	f.grounded=true
	f.ice_steps-=1
	f.blink_serial=(f.blink_serial+1)&255
	f.skill_buffer=0.
	_emit_effect(ICE_FORM,dest+Vector3.UP,id,0,id)
	return true

static func can_place_vortex(f:Fighter) -> bool:
	return vortex_ready(f) and f.active and f.dead<=0. and f.carrying<0 and f.carried_by<0 and not f.diving and f.dive_windup<=0. and not f.rift_record and can_turn(f)

func place_vortex(id:int,point:Vector3) -> bool:
	if not active or id<0 or id>=player_count or winner>=0 or countdown>0. or sweep_left>SWEEP_BANNER:
		return false
	var f:=players[id]
	# Allow one float32 rounding step at the rim of the placement disc.
	if not can_place_vortex(f) or not point.is_finite() or flat(point).length()>Terrain.RADIUS+.00001:
		return false
	f.vortex_center=Vector3(point.x,level(point),point.z)
	f.vortex_left=VORTEX_DURATION
	f.vortex_cycle=true
	f.devil_energy=0
	f.stealth=0.
	f.shadow_rift=false
	f.skill_buffer=0.
	f.skill_aim=Vector3.ZERO
	f.skill_cd=0.
	return true

static func _in_vortex(owner:Fighter,p:Vector3) -> bool:
	# The footprint is a disc, including the airspace above the island.
	return owner.vortex_left>0. and flat(p-owner.vortex_center).length_squared()<=VORTEX_RADIUS*VORTEX_RADIUS+.0001

static func vortex_dash(f:Fighter) -> bool:
	return f.skin==1 and _in_vortex(f,f.p)

static func _limited_sight(f:Fighter,roster:Array) -> bool:
	if f.skin==1 or f.dead>0.: return false
	for owner:Fighter in roster:
		if owner.active and _in_vortex(owner,f.p):
			return true
	return false

func blinded(f:Fighter) -> bool:
	return _limited_sight(f,players)

static func _can_see(f:Fighter,p:Vector3,roster:Array) -> bool:
	if f.skin==1: return true
	# Test each boundary separately. Being near someone in a second,
	# overlapping storm never lets us see into a field we haven't entered.
	for owner:Fighter in roster:
		if not owner.active or owner.vortex_left<=0.: continue
		if _in_vortex(owner,f.p):
			var delta:=p-f.p
			if f.dead<=0. and delta.length_squared()>VORTEX_SIGHT*VORTEX_SIGHT+.00001:
				# Preserve a landing area directly below, even above the normal sight range.
				if delta.y>=0. or flat(delta).length_squared()>VORTEX_LANDING_SIGHT*VORTEX_LANDING_SIGHT+.00001:
					return false
		elif _in_vortex(owner,p):
			return false
	return true

func visible_to(f:Fighter,p:Vector3) -> bool:
	return _can_see(f,p,players)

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
		if f.strike_kind==0 and f.strike_angle>0.:
			var pull:=smoothstep(0.,JAB_PLANT,u)*(1.-smoothstep(JAB_PLANT,.80,u))
			return Vector2(smoothstep(JAB_PLANT,1.,u),pull)
		var draw:=smoothstep(0.0,0.29,u)*(1.0-smoothstep(0.29,0.78,u))
		return Vector2(smoothstep(0.21,1.0,u),draw)
	var duration:=0.103 if f.strike_kind==0 else 0.133
	return Vector2(1.0-smoothstep(0.0,duration,RETURN_TIME-left),0)

static func _cancel_charge(f:Fighter,keep_button:=false) -> void:
	if not keep_button:
		f.holding=false
	f.charging=false
	f.charge_armed=false
	f.release_buffered=false
	f.hold_time=0
	f.power=0

static func _cancel_dive(f: Fighter) -> void:
	f.diving = false
	f.dive_windup = 0.0
	f.dive_power = 0.0

func _immediate(f:Fighter) -> void:
	if f.cast>0.065 or f.dive_recovery>0:
		return
	if f.item_buffer>0 and f.held>=0:
		f.item_buffer=0
		_use_item(f)
	if f.dash_buffer>0 and f.cooldown<=0:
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

func _nearest(f: Fighter, max_dist: float, facing_bias: float) -> int:
	var choice := -1
	var best := 99999.0
	for g in players:
		if not g.active or g == f or g.dead > 0 or g.shield > 0 or g.stealth > 0:
			continue
		var dif := g.p - f.p
		var dist := dif.length()
		if dist > max_dist or not visible_to(f,g.p):
			continue
		var metric := dist - f.facing.dot(flat(dif).normalized()) * facing_bias
		if metric < best:
			best = metric
			choice = g.id
	return choice

func _think(f: Fighter, dt: float) -> void:
	if f.ledge!=0:
		f.desired=f.facing
		return
	f.bot_special -= dt
	if f.target>=0 and (players[f.target].stealth>0. or not visible_to(f,players[f.target].p)):
		f.target=-1
		f.bot_threat=-1
		f.next_think=0.
	if f.skin==3 and f.cast_pending and f.ice_held:
		if f.target>=0 and players[f.target].dead<=0:
			var aim := (players[f.target].p-f.p).normalized()
			if not flat(aim).is_zero_approx():
				f.aim = flat(aim).normalized()
				f.aim_pitch = elevation(aim)
		if f.ice_charge>=.82:
			f.ice_held=false
		return
	# React to a visible preparation, never to the opponent's input buffer.
	# A missed decision cannot be retried every frame of the same swing.
	if f.target>=0:
		var threat:=players[f.target]
		var danger:=threat.punch_pending or threat.cast_pending or threat.charging or threat.diving
		if not danger:
			f.bot_threat=-1
		elif f.bot_threat!=threat.id:
			f.bot_threat=threat.id
			f.reaction=rng.randf_range(0.165,0.29) if rng.randf()<0.54 else 99.0
		else:
			f.reaction-=dt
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
		if f.held==BOMB and f.bomb_age>=BOMB_FUSE-1.8:
			flags |= USE
		control(f.id, -here.normalized(), flags, -here.normalized(), HIGH_THROW)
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
		var can_react:=f.bot_threat==f.target and f.reaction<=0 and not hard_controlled(f)
		if can_react:
			f.reaction=99.0
		if can_react and rival.charging and dist<THROW_RANGE and f.throw_cd<=0:
			flags |= THROW_BTN
		elif can_react and rival.diving and dist<SLAM_RADIUS and f.cooldown<=0:
			dir=-dir
			flags |= DASH
		elif can_react and rival.cast_pending and dist<SKILL_RANGES[rival.skin] and f.cooldown<=0:
			dir=dir.cross(Vector3.UP) if rival.skin!=0 else -dir
			flags |= DASH
		elif f.p.y-rival.p.y>1.6 and not f.grounded and dist<2.8 and rng.randf()<0.28:
			flags |= DIVE
		if flags&DASH:
			control(f.id,dir,flags,look,dist)
			return
		if dist < 2.4 and f.next_attack > 0.30:
			dir = (-0.38 * dir + dir.cross(Vector3.UP) * f.tactic)
		elif dist < 4.4 and dist > 2.35:
			dir = (dir + dir.cross(Vector3.UP) * f.tactic * 0.62).normalized()
		# Approach under cover, then spend the second press on a nearby rival.
		if can_place_vortex(f):
			# Catch the target and leave room to dash while inside.
			place_vortex(f.id,f.p.lerp(rival.p,.5).limit_length(Terrain.RADIUS-.25))
		if f.skin==1 and flags==0 and f.skill_cd<=0. and f.bot_special<=0. and not hard_controlled(f):
			if f.vortex_left<=0. and f.stealth<=0. and dist<10.:
				flags |= SKILL
				f.bot_special=rng.randf_range(.35,.7)
				f.next_attack=maxf(f.next_attack,f.bot_special+.25)
			elif (f.stealth>0. or vortex_dash(f)) and dist<SKILL_RANGES[1]*.9 and absf(rival.p.y-f.p.y)<1.5:
				flags |= SKILL
				look=(rival.p-f.p).normalized()
		if flags==0 and dist < (REACH[2]-0.25 if f.hammer > 0 else FIST_RANGE[f.skin]-0.12) and absf(f.p.y - rival.p.y) < HEIGHT_LIMIT[0] and f.next_attack <= 0 and not Cover.blocked(f.p+Vector3.UP,rival.p+Vector3.UP):
			flags |= DOWN
			f.release_at = rng.randf_range(0.34, 0.66) if rng.randf() < 0.31 else 0.04
			f.next_attack = f.release_at + rng.randf_range(0.50, 1.0)
			dir = offset.normalized()*clampf((dist-1.75)*0.7,0.05,1.0)
		elif flags==0 and dist > 4.1 and dist < 7 and rng.randf() < 0.095:
			flags |= DASH
		if f.skin!=1 and flags==0 and f.skill_cd<=0 and f.bot_special<=0 and dist<SKILL_RANGES[f.skin]*0.85 and absf(rival.p.y-f.p.y)<1.5 and not Cover.blocked(f.p+Vector3.UP,rival.p+Vector3.UP):
			flags |= SKILL
			f.bot_special = SKILL_CD[f.skin]+rng.randf_range(0.6,2.6)
	if f.held >= 0 and f.next_use <= 0:
		if f.held == BOMB and (dist < 13.0 or f.bomb_age >= BOMB_FUSE-1.8):
			if f.target>=0:
				look = flat(players[f.target].p + players[f.target].v * 0.24 - f.p).normalized()
			else:
				look = -here.normalized() if not here.is_zero_approx() else f.facing
			dist = maxf(dist,BLAST_RADIUS+1.0)
			flags |= USE
		elif f.held != BOMB and _can_collect(f,f.held):
			flags |= USE
	# A bot carrying a bomb can still pursue bonuses. Preserve its aim on a throw.
	if dist > 2.2 and not (flags & (USE|SKILL)):
		var best := minf(5.5, dist * 0.85)
		for d in drops:
			if d.delay > 0 or not _available_drop(f,d.kind) or (d.kind == HEART and f.hp < 25):
				continue
			var delta := flat(d.p - f.p)
			if not visible_to(f,d.p): continue
			var cost := (delta.length()+absf(d.p.y-f.p.y)*0.6) * (0.42 if d.kind == HEART and f.hp > 50 else 1.0)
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
	var reach: float = SKILL_RANGES[skin]
	# The rift always travels its full length, including over the edge.
	if skin == 3:
		return ice_lane_length(at,facing,Vector3.ZERO)
	return reach

# Each point on the near disk has its own path to the matching point on
# the far disk. A blocked centre ray only cuts the centre of the beam.
static func ice_lane_length(start:Vector3,axis:Vector3,radial:Vector3) -> float:
	var near:=start+radial*ICE_BASE
	var ray:=axis+radial*((ICE_TIP-ICE_BASE)/ICE_BEAM_RANGE)
	var scale:=ray.length()
	if scale<.00001:
		return 0.
	return Cover.clearance(near,ray/scale,ICE_BEAM_RANGE*scale,.04)/scale

static func devil_destination(origin:Vector3, axis:Vector3, reach:float=-1.) -> Vector3:
	if reach<0.:
		reach=special_length(origin,axis,1)
	return Cover.rift_exit(origin+axis*reach)

static func attack_type(f: Fighter) -> int:
	if f.hammer > 0:
		return 2
	return 1 if f.power >= 0.54 or f.dash>0.0 or f.dash_followup>0.0 else 0

static func vertical_limit(_f:Fighter,kind:int) -> float:
	return HEIGHT_LIMIT[kind]

static func invulnerable(f: Fighter) -> bool:
	return not f.active or f.dead > 0 or f.shield > 0 or f.dash > 0.025 or f.hitstop > 0

static func _clear_line(a:Vector3, b:Vector3) -> bool:
	if Cover.blocked(a,b):
		return false
	# Solid ridges obstruct attacks. A segment over the water has no floor.
	for ratio in [0.25,0.5,0.75]:
		var p := a.lerp(b,ratio)
		if flat(p).length_squared()<=Terrain.RADIUS*Terrain.RADIUS and level(p) > p.y:
			return false
	return true

static func in_sector(f: Fighter, g: Fighter, kind: int, facing: Vector3) -> bool:
	if not f.active or f == g or invulnerable(g):
		return false
	var delta := g.p - f.p
	var reach := reach_for(f.skin,kind)
	if delta.length_squared() > reach*reach:
		return false
	# Rotate the entire acquisition sector about the shoulder, including
	# the height band. An aimed high punch can reach above a level punch.
	var right := facing.cross(Vector3.UP).normalized()
	var up := right.cross(facing)
	if absf(delta.dot(up))>vertical_limit(f,kind):
		return false
	var across := Vector2(delta.dot(right),delta.dot(facing))
	if across.length_squared()>.0001 and across.normalized().y<cos(deg_to_rad(angle_for(f.skin,kind))):
		return false
	return _clear_line(f.p+Vector3.UP,g.p+Vector3.UP)

static func contact_radius(kind:int) -> float:
	return HAMMER_RADIUS if kind==2 else (HEAVY_RADIUS if kind==1 else CONTACT_RADIUS)

# The broad sector selects one aim point. Movement stays on the ground plane.
static func strike_target(f:Fighter,kind:int,facing:Vector3,roster:Array,preferred:int=-1,contact:=false) -> Fighter:
	var best: Fighter
	var cost := INF
	for g:Fighter in roster:
		if not in_sector(f,g,kind,facing):
			continue
		if not contact and (g.stealth>0. or not _can_see(f,g.p,roster)): continue
		var delta := g.p-f.p
		# Assist with depth, never by bending a swing to a side target.
		var depth:=delta.dot(facing)
		var radius:=contact_radius(kind)
		if depth<=0. or (delta-facing*depth).length_squared()>radius*radius:
			continue
		var score := facing.angle_to(delta)+.012*depth-(.02 if g.id==preferred else 0.)
		if score < cost:
			cost = score
			best = g
	return best

static func follows_target(f:Fighter) -> bool:
	# A zero aperture is a committed straight stroke, also in room snapshots.
	if f.fist>.103:
		return f.strike_angle>0.
	return not f.charging and f.dash<=0. and f.dash_followup<=0.

static func straight_offset(f:Fighter,kind:int,facing:Vector3,roster:Array,contact:=false) -> Vector3:
	# Only the depth of first contact can change. A sidestep or jump out of
	# the straight punch's path won't bend the trajectory or turn the body.
	var distance := reach_for(f.skin,kind)
	var radius := contact_radius(kind)
	for g:Fighter in roster:
		if g==f or invulnerable(g):
			continue
		if not contact and (g.stealth>0. or not _can_see(f,g.p,roster)): continue
		var delta := g.p-f.p
		var depth := delta.dot(facing)
		if depth<=.0 or depth>=distance or (delta-facing*depth).length_squared()>radius*radius:
			continue
		if _clear_line(f.p+Vector3.UP,g.p+Vector3.UP):
			distance=depth
	return facing*distance

func first_bomb(f:Fighter, path:Vector3, lead:float=0.0, contact:=false) -> Bomb:
	if bombs.is_empty() or path.is_zero_approx():
		return null
	var first: Bomb
	var origin := f.p+Vector3.UP
	var axis := path.normalized()
	var nearest := path.length()+0.0001
	var planar := flat(path)
	for b in bombs:
		var age := b.age+lead
		# Once clear of the throwing hand anyone can bat it. A spent
		# fuse or a second hit on the same frame cannot intercept a swing.
		if age>=BOMB_FUSE-0.00001 or (b.owner==f.id and age-b.thrown_at<0.12) or age-b.reflected_at<0.065:
			continue
		var pos := b.position(lead)
		if not contact and (not visible_to(f,b.position()) or not visible_to(f,pos)): continue
		var delta := pos-origin
		var depth := delta.dot(axis)
		# Permit contact at the attacker's feet, but stop at the chosen
		# opponent even if the bomb behind them overlaps the glove radius.
		if depth < -BOMB_RADIUS or depth >= nearest or delta.dot(planar)>planar.length_squared()+0.0001:
			continue
		if (delta-axis*maxf(0.0,depth)).length_squared()>BOMB_CONTACT*BOMB_CONTACT:
			continue
		if _clear_line(origin,pos):
			nearest = depth
			first = b
	return first

func _aim_punch(f:Fighter, contact_kind:int=-1) -> bool:
	var path: Vector3
	var target: Fighter
	var axis := attack_axis(f)
	if f.strike_angle<=0.:
		path = straight_offset(f,f.strike_kind,axis,players,contact_kind>=0)
	else:
		target = strike_target(f,f.strike_kind,axis,players,f.strike_lock,contact_kind>=0)
		path = axis*((target.p-f.p).dot(axis) if target else f.strike_reach)
	# Punches resolve before the bomb clock advances, so the exact remaining
	# windup predicts the pre-tick position on the eventual contact frame.
	var lead := maxf(0.0,f.fist-RETURN_TIME) if f.punch_pending else 0.0
	var bomb := first_bomb(f,path,lead,contact_kind>=0)
	f.strike_bomb = bomb != null
	f.strike_kick = f.grounded and bomb != null and bomb.grounded(lead)
	if bomb:
		f.strike_lock = -1
		f.strike_offset = bomb.position(lead)-f.p-Vector3.UP
		if contact_kind>=0:
			_deflect(f,contact_kind,bomb,path)
		return false
	f.strike_lock = target.id if target else -1
	f.strike_offset = path
	return target!=null or f.strike_angle<=0.

func _assist_step(f:Fighter,dt:float,preview:bool=false) -> Vector3:
	# Tracking jabs use the draw-back for travel. Do not impart
	# velocity, add height, double up with a dash or pull someone off a ledge.
	if not f.punch_pending or f.lunge_pending or f.strike_delay<=0.:
		return Vector3.ZERO
	var now := 1.-(f.fist-RETURN_TIME-(dt if preview else .0))/f.strike_delay
	var plant := JAB_PLANT if f.strike_kind==0 and f.strike_angle>0. else 1.
	var pulse := smoothstep(.0,plant,now)-smoothstep(.0,plant,now-dt/f.strike_delay)
	if pulse<=.000001:
		return Vector3.ZERO
	var shift:Vector3
	if f.strike_angle<=0.:
		# Plant the lead foot even on a miss. No sideways correction,
		# extra airborne thrust, or shove through a point-blank opponent.
		if not f.grounded:
			return Vector3.ZERO
		shift=flat(attack_axis(f))*minf(ASSIST_DISTANCE[1]*pulse,maxf(0.,f.strike_offset.length()-1.40))
	else:
		if f.strike_lock<0:
			return Vector3.ZERO
		var target := players[f.strike_lock]
		if not visible_to(f,target.p) or not in_sector(f,target,f.strike_kind,attack_axis(f)):
			return Vector3.ZERO
		var delta := flat(target.p-f.p)
		var gap := delta.length()
		if gap <= 1.90:
			return Vector3.ZERO
		var direction := delta/gap
		var weight := smoothstep(1.90,4.15,gap)*clampf(1.+f.desired.dot(direction),0.,1.)
		shift=direction*minf(gap-1.90,ASSIST_DISTANCE[f.strike_kind]*pulse*weight)
	var next := f.p + shift
	if flat(next).length() > Terrain.RADIUS-.20 and flat(next).length_squared()>flat(f.p).length_squared():
		return Vector3.ZERO
	if f.grounded and Cover.floor_at(next,f.p.y+.08,.24)<f.p.y-.40:
		return Vector3.ZERO
	return shift

static func _poison_contains(at:Vector3, airborne:bool, target:Vector3) -> bool:
	var delta := target-at
	if (not airborne and delta.y<0.0) or delta.length_squared()>POISON_RADIUS*POISON_RADIUS:
		return false
	# Lift the sight ray just clear of the emitting deck.
	return _clear_line(at if airborne else at+Vector3.UP*0.08,target)

# Use full, unobstructed reach for the slope. A wall cuts off the cone
# at its current width instead of expanding the short cast to full width.
static func cone_radius(skin:int, along:float, core:=false) -> float:
	if skin==3:
		return lerpf(ICE_BASE,ICE_TIP,clampf(along/ICE_BEAM_RANGE,0.,1.))
	var radius := DEVIL_CORE if core else DEVIL_WIDTH
	return radius * clampf(along/SKILL_RANGES[skin],0.,1.)

# Ice and the rift have flat ends. Rocket and heart have rounded ends.
static func skill_contains(f:Fighter,g:Fighter,preview_axis:=Vector3.ZERO,sample:IceSnapshot=null) -> bool:
	if not f.active or not g.active or f==g or f.dead>0 or g.dead>0:
		return false
	var source := (sample.origin if sample else f.p)+Vector3.UP
	var target := (sample.positions[g.id] if sample else g.p)+Vector3.UP
	if f.skin==4:
		return _poison_contains(f.p if f.grounded else source, not f.grounded, target)
	var offset := target-source
	var dir := skill_axis(f) if preview_axis==Vector3.ZERO else preview_axis
	if sample:
		dir=sample.axis
	if f.skin==3 and f.cast_pending and ice_duration(f.ice_charge)<=0.:
		return in_frost_fan(f,g)
	var length:float = SKILL_RANGES[f.skin]
	if f.skin==1 or f.skin==3:
		var along := offset.dot(dir)
		if along<-.00001 or along>length+.00001:
			return false
		var axis := dir*along
		var radius := cone_radius(f.skin,along)
		var lateral:=offset-axis
		if lateral.length_squared()>(radius+.00001)*(radius+.00001):
			return false
		if f.skin==3:
			var clear:=ice_lane_length(source,dir,lateral/radius)
			return clear>0. and along<=clear+.00001
		source+=axis
	else:
		if offset.length_squared()>length*length:
			return false
		if f.skin!=0 and offset.normalized().dot(dir)<cos(deg_to_rad(SKILL_ANGLES[f.skin])):
			return false
	return _clear_line(source,target)

# A preview never makes a hidden player detectable. Physical attacks can
# still affect a cloaked fighter, so keep this filter out of hit resolution.
static func preview_hits(f:Fighter,g:Fighter,axis:Vector3) -> bool:
	if g.stealth>0. or invulnerable(g) or not skill_contains(f,g,axis):
		return false
	if f.skin==3 and ice_duration(f.ice_charge)<=0.:
		return not armored(g)
	if f.skin==1:
		var delta:=g.p-f.p
		var along:=delta.dot(axis)
		var core:=(delta-axis*along).length()<=cone_radius(1,along,true)+.00001
		return core or (g.carried_by<0 and g.ice_flight<=0 and not armored(g))
	return f.skin!=4 or g.dash<=0.

func nearby_ice(f:Fighter,preview:=false) -> Fighter:
	var best:=ICE_RANGE+0.001
	var closest:Fighter
	if not f.active or f.frozen>0 or f.dead>0 or f.carrying>=0 or Cover.occupied(_lift_at(f),0.22):
		return null
	for ice in players:
		if ice.frozen<=0 or ice.carried_by>=0 or ice.ice_flight>0 or invulnerable(ice):
			continue
		if preview and (ice.stealth>0. or not visible_to(f,ice.p)): continue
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
	ice.ice_cracked=false
	if ice.reaction_skin==3:
		if ice.pull_left>0.:
			_reaction(ice,1,ice.impact_dir)
		else:
			_reaction(ice)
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
		_credit_hit(f,ice)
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
	f.skill_aim=Vector3.ZERO
	f.dash_buffer=0
	f.dive_buffer=0
	f.item_buffer=0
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
		ice.stun=maxf(ice.stun,0.12)
		ice.grounded=false

func _throw_enemy(f:Fighter) -> void:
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
	f.strike_offset=f.facing*THROW_RANGE
	f.strike_bomb=false
	f.strike_kick=false
	if _handle_ice(f):
		return
	var grabbed:Fighter
	var nearest:=THROW_RANGE+0.001
	for g in players:
		if armored(g) or absf(g.p.y-f.p.y)>1.65 or not in_sector(f,g,1,f.facing):
			continue
		var d:=flat(g.p-f.p)
		if d.length()<nearest and d.normalized().dot(f.facing)>=THROW_DOT:
			nearest=d.length()
			grabbed=g
	if not grabbed:
		f.throw_cd=0.48
		_emit_effect(SWING,f.p+Vector3.UP,f.id,0)
		return
	_hit(f,grabbed,f.facing,14,15.5)
	if grabbed.dead<=0. and grabbed.frozen<=0.:
		grabbed.v.y=maxf(grabbed.v.y,8.4)
		grabbed.stun=maxf(grabbed.stun,.32)
	_electrify(f,grabbed,f.bolt>0.)
	_emit_effect(THROW,grabbed.p+Vector3.UP,f.id,grabbed.id)

# Each attack snapshots its charge once, so an area hit (or the inner
# part of a multi-frame rift) can tag every victim of that same attack.
# Only direct, unarmored contacts reach this point. Hazards and projectiles
# use _hit independently and cannot spend a later charge.
static func _electrify(f:Fighter, g:Fighter, charged:bool) -> void:
	if not charged or armored(g) or g.dead>0. or not g.active:
		return
	f.bolt=0.
	_clear_buffers(g)
	g.paralysis=maxf(g.paralysis,PARALYSIS_TIME)

func _slam(f:Fighter) -> void:
	var power := f.dive_power
	_cancel_dive(f)
	f.dive_recovery = DIVE_RECOVERY
	# A second punch cooldown here would pause in hit stop and outlast the landing.
	f.recovery = 0.0
	f.v = Vector3.ZERO
	f.shield=0.0
	_emit_effect(SLAM,f.p,f.id,0)
	var charged := f.bolt>0.
	f.shadow_strike=f.stealth>0.
	for g in players:
		if winner>=0: break
		if f==g or invulnerable(g):
			continue
		var d:=flat(g.p-f.p)
		if d.length()>SLAM_RADIUS or absf(g.p.y-f.p.y)>1.25 or Cover.blocked(f.p+Vector3.UP,g.p+Vector3.UP):
			continue
		_hit(f,g,d.normalized() if d.length()>0.01 else f.facing,roundi(15+11*power),9.5+5.5*power,HEAVY_STOP)
		_electrify(f,g,charged)
	f.shadow_strike=false

func _deflect(f:Fighter,kind:int,old:Bomb=null,path:Vector3=Vector3.ZERO) -> void:
	if path.is_zero_approx():
		path = f.strike_offset if not f.strike_offset.is_zero_approx() else f.facing*f.strike_reach
	if not old:
		old = first_bomb(f,path,0.,true)
		if not old:
			return
	# The glove stops on the near surface. Its impulse follows
	# the original swing, including for off-center hits with a straight punch.
	var heading := flat(path).normalized()
	if heading.is_zero_approx():
		heading = f.facing
	var pos := old.position()
	f.strike_kick = f.grounded and old.grounded()
	bombs[bombs.find(old)] = bomb_for(f,heading,BOMB_BAT_DISTANCE[kind],pos-Vector3.UP*BOMB_RADIUS,old.age)
	f.lunge_pending=false
	f.hitstop=maxf(f.hitstop,0.033)
	_emit_effect(REFLECT,pos,f.id,old.owner)

static func punch_delay(f:Fighter) -> float:
	var heavy:=smoothstep(.12,1.,f.power)>.36
	if f.dash>0. or f.dash_followup>0.:
		return (12. if heavy else 8.)/60.
	return (16. if attack_type(f)==2 or heavy else 9.)/60.

func _strike(f: Fighter) -> void:
	var rushing := f.dash>0.0 or f.dash_followup>0.0
	var strength := smoothstep(0.12, 1.0, f.power)
	var kind := attack_type(f)
	f.strike_delay=punch_delay(f)
	f.facing = f.aim
	f.attack_pitch = f.aim_pitch
	if rushing:
		f.lunge=0.22
		f.dash=0.0
		f.dash_followup=0
		f.v=f.facing*10.5 + Vector3.UP*f.v.y
		_emit_effect(LUNGE,f.p+Vector3.UP,f.id,0)
	f.strike_reach = reach_for(f.skin,kind)
	f.strike_kind=kind
	f.strike_angle=0. if rushing or f.charging or f.power>0. else angle_for(f.skin,kind)
	f.strike_lock=-1
	f.punch_pending=true
	f.hand *= -1
	f.fist = RETURN_TIME+f.strike_delay
	_aim_punch(f)
	var reset:=0.083 if kind==0 else 0.103
	f.recovery = maxf(f.strike_delay+reset,FIST_TIME[f.skin]+0.105*strength)
	f.charging = false
	f.jab_buffer = 0
	f.shield = 0
	f.power = 0
	f.lunge_pending=rushing
	f.lunge_strength=strength

func _resolve_punch(f:Fighter) -> void:
	if f.fist<=0:
		f.strike_bomb=false
		f.strike_kick=false
		return
	if f.dead>0 or f.hitstop>0 or hard_controlled(f):
		return
	if f.punch_pending and f.fist>RETURN_TIME+0.0001:
		_aim_punch(f)
	elif f.punch_pending:
		f.punch_pending=false
		f.fist=RETURN_TIME
		_emit_effect(SWING,f.p+Vector3.UP,f.id,f.strike_kind)
		_punch_contact(f,f.strike_kind,f.lunge_strength,f.lunge_pending)
	elif not f.punch_pending and f.lunge_pending and f.fist>RETURN_TIME-0.06:
		_punch_contact(f,f.strike_kind,f.lunge_strength,true)

func _punch_contact(f:Fighter,kind:int,strength:float,rushing:bool) -> void:
	var long_arm := kind==2
	if not _aim_punch(f,kind):
		return
	var contact := f.p+Vector3.UP+f.strike_offset
	var radius := contact_radius(kind)
	var landed := false
	var charged := f.bolt>0.
	f.shadow_strike=f.stealth>0.
	for g in players:
		if winner>=0: break
		if g==f or invulnerable(g):
			continue
		var chest := g.p+Vector3.UP
		if (g.p-f.p).dot(attack_axis(f))<=0.:
			continue
		if chest.distance_squared_to(contact)>radius*radius or not _clear_line(f.p+Vector3.UP,chest) or not _clear_line(contact,chest):
			continue
		f.lunge_pending=false
		if not landed:
			f.combo = (f.combo % 3)+1 if f.combo_left>0 else 1
			f.combo_left = 1.08
			landed = true
		var dir := flat(g.p - f.p).normalized()
		if dir.is_zero_approx():
			dir = f.facing
		var finisher := f.combo==3
		var damage: int = FIST_DAMAGE[f.skin] + roundi(22 * strength) + (12 if long_arm else 0) + (6 if finisher else 0) + (8 if rushing else 0)
		if not f.human:
			damage = roundi(damage * 0.83)
		var force := (17.0 if finisher else 6.2) + strength * 12.0 + (5.6 if long_arm else 0.0) + (6.0 if rushing else 0.0)
		var pause:=HEAVY_STOP if kind!=0 or force>11 else LIGHT_STOP
		# Even a fully charged dash punch only causes ordinary hitstun.
		# Only the yellow shockwave opts into the separate wall stun.
		_hit(f,g,dir,damage,force,pause)
		_electrify(f,g,charged)
	f.shadow_strike=false
	if landed and f.stun<=0:
		# One impulse per punch, independent of targets hit. Movement input
		# remains responsive and cover still constrains the recoil.
		var kick := 2.5 if f.hitstop<0.06 else 4.6
		f.recoil_velocity=-f.facing*kick
		if rushing:
			f.v-=f.facing*maxf(0,f.v.dot(f.facing)-2.5)

# Keep the positions at the instant score ownership changes. An attacker may
# have walked away or respawned by the time the victim reaches the sea.
static func _credit_hit(f:Fighter,g:Fighter) -> void:
	g.attacker=f.id
	g.last_hit=4.
	g.hit_origin=f.p
	g.hit_path=PackedVector3Array([g.p])

func _save_finish(f:Fighter,g:Fighter) -> void:
	winning_origin=g.hit_origin if not g.hit_path.is_empty() else f.p
	if g.hit_path.is_empty() or g.hit_path[-1]!=g.p:
		g.hit_path.append(g.p)
	# Preserve exact endpoints and sample the intervening physics frames once,
	# so the local camera and every spectator see the same trajectory.
	var count:=mini(REPLAY_POINTS,g.hit_path.size())
	winning_path.resize(count)
	for i in count:
		winning_path[i]=g.hit_path[roundi(float(i)*(g.hit_path.size()-1)/maxi(1,count-1))]

static func _gain_devil_energy(f:Fighter) -> void:
	if f.skin==1 and f.vortex_left<=0.:
		f.devil_energy=mini(VORTEX_COST,f.devil_energy+1)

static func _end_stealth(f:Fighter) -> void:
	f.stealth=0.
	f.skill_buffer=0.
	f.skill_aim=Vector3.ZERO
	f.skill_cd=SKILL_CD[1]

static func _deal_damage(f:Fighter,g:Fighter,damage:int) -> int:
	if g.bleeding>0.:
		damage*=2
	g.hp=mini(MAX_PERCENT,g.hp+damage)
	# Delayed damage (including a bomb thrown before hiding) also counts.
	# Taking a hit or touching a target without damaging it does not.
	if f!=g:
		# Sample a whole swing or blast before it reveals the caster, so
		# simultaneous victims contribute equally regardless of seat order.
		if (f.stealth>0. or f.shadow_strike) and damage>0:
			_gain_devil_energy(f)
			if f.stealth>0.: _end_stealth(f)
		f.damage+=damage
		_credit_hit(f,g)
		if f.skin==2 and f.hunt>0. and g.bleeding>0.:
			f.hunt_damage[g.id]=mini(HUNT_FINISH,f.hunt_damage[g.id]+damage)
	return damage

func _hit(f: Fighter, g: Fighter, dir: Vector3, damage: int, force: float, pause:float=0.0,
		stop_attacker:=true, wall_launch:=false, fixed_stun:=0.0) -> int:
	# Check only the victim here. A single sweep or blast must finish testing
	# all of its targets even after the first contact stops the attacker.
	# Only a bomb may hit its own owner. A dash, cast or hitstop
	# cannot cancel that risk, and a self-hit never earns points or damage.
	var self_blast := f==g
	if winner>=0 or not f.active or g.dead>0 or (not self_blast and invulnerable(g)):
		return 0
	var protected := armored(g) and not self_blast
	# The first direct impact still deals damage, but keeps the shell,
	# freeze timer and any existing carry or flight intact.
	var crack:=g.frozen>0. and not g.ice_cracked
	if crack:
		g.ice_cracked=true
	elif not protected:
		_interrupt(g)
	damage=_deal_damage(f,g,damage)
	if self_blast:
		g.dash = 0.0
		g.shield = 0.0
		g.attacker = -1
		g.last_hit = 0.0
		g.hit_path.clear()
	var stop := pause if pause>0 else (HEAVY_STOP if force>11 else LIGHT_STOP)
	var victim_stop := 3./60. if stop>=HEAVY_STOP else 2./60.
	g.hitstop = maxf(g.hitstop,minf(stop,victim_stop))
	if stop_attacker and f.dead<=0:
		f.hitstop = maxf(f.hitstop,stop)
	g.impact_dir=dir
	g.flash = HIT_TIME * (1.0 if force>11 else 0.78)
	if not protected and not crack:
		# Smooth growth past 100%. Limit the top speed so a single 60 Hz
		# step stays shorter than a fighter and cannot skip a thin wall.
		var growth := g.hp / (g.hp+260.0)
		var speed := force + minf(1.9*force+12.0,75.0-force)*growth
		# The first part of the arc is forced, then steering and recovery
		# moves return in midair. Higher percentages gain height as well as range.
		var lift := 2.6 + force*.20 + growth*15.
		# A follow-up redirects the body, but cannot cut short the previous
		# control window. Heart and rift have fixed motion durations.
		var duration := fixed_stun if fixed_stun>0 else minf(.075 + force*.0055 + growth*.60, 1.18*lift/GRAVITY)
		if fixed_stun<=0. and force<=6.2:
			# Early jabs leave a dodge window. High damage still carries a
			# fighter across the ring-out boundary instead of braking mid-flight.
			var jab := minf(.10,.06+growth*.22)
			duration = lerpf(jab,duration,smoothstep(90.,235.,g.hp))
		g.stun = maxf(g.stun,duration)
		g.wall_armed = wall_launch and f.skin==0
		g.v = dir*speed + Vector3.UP*lift
		g.grounded = false
		g.jumps = mini(g.jumps, 1)
	_emit_effect(HIT, g.p + Vector3.UP, f.id, damage, g.id)
	if f.hunt>0. and f.hunt_damage[g.id]>=HUNT_FINISH:
		_out(g,true)
	return damage

static func _reaction(f:Fighter,skin:=-1,direction:=Vector3.ZERO) -> void:
	f.reaction_skin=skin
	f.reaction_dir=direction

static func _cancel_rift(f:Fighter) -> void:
	if f.rift_record:
		f.p=Cover.rift_exit(f.p)
		f.rift_record=null

func _interrupt(g:Fighter, replace_motion:=true) -> void:
	if g.ledge!=0: _release_ledge(g)
	_cancel_rift(g)
	_drop_ice(g)
	if replace_motion:
		g.wall_armed = false
		_break_ice(g)
		g.pull_left=0.0
		g.pull_step=0.0
		_reaction(g)
	if g.cast_pending:
		_emit_effect(SKILL_RESULT,g.p+Vector3.UP,g.id,0,g.id)
	_clear_buffers(g)
	g.punch_pending=false
	g.recovery=0.0
	g.lunge_pending=false
	_cancel_cast(g)
	g.lunge = 0.0
	g.recoil_velocity=Vector3.ZERO
	_cancel_dive(g)
	g.dash_followup = 0.0
	g.fist = 0
	g.strike_bomb = false
	g.strike_kick = false

func _out(g: Fighter, finisher:=false) -> void:
	if winner >= 0 or not g.active or g.dead > 0:
		return
	g.ice_steps=0
	if g.held == BOMB:
		_drop_bomb(g)
	_interrupt(g)
	_cancel_charge(g)
	g.stun=0.0
	g.wall_stun=0.0
	g.bleeding=0.
	g.reset_hunt()
	for attacker in players:
		attacker.hunt_damage[g.id]=0
	g.dive_recovery=0.0
	g.poisoned=0.0
	g.slowed=0.
	g.stealth=0.
	g.paralysis=0.
	g.bolt=0.
	g.ko_start=g.p
	g.ko_dir=flat(g.v).normalized()
	if g.ko_dir.is_zero_approx():
		g.ko_dir=flat(g.p).normalized() if flat(g.p).length()>0.01 else -g.facing
	g.hp = 0
	g.dead = KO_TIME
	var killer := g.attacker if g.last_hit>0 and g.attacker>=0 and players[g.attacker].active else -1
	if killer >= 0:
		players[killer].score += 1
		if players[killer].score >= LIMIT:
			winner = killer
			winning_victim = g.id
			_save_finish(players[killer],g)
	_emit_effect(KNOCKOUT, g.p + Vector3.UP * 0.8, g.id, killer, g.id if finisher else -1)
	if killer>=0:
		var score:=players[killer].score
		if score==1:
			for other in players:
				if other.active and other.id!=killer and other.score>0:
					return
		if score==1 or score==LIMIT-1 or score==LIMIT:
			_emit_effect(MILESTONE,g.p,killer,score)

func _counter_rocket(f:Fighter) -> void:
	_interrupt(f)
	f.stun=0.
	f.wall_stun=0.
	f.paralysis=0.
	f.dive_recovery=0.
	f.v=Vector3.ZERO
	_special(f)

func _special(f: Fighter) -> void:
	if vortex_ready(f) or (f.vortex_left>0. and not vortex_dash(f)):
		f.skill_buffer=0.
		f.skill_aim=Vector3.ZERO
		return
	if f.skin==1 and f.stealth<=0. and f.vortex_left<=0.:
		f.stealth=STEALTH_TIME
		f.skill_buffer=0.
		f.skill_aim=Vector3.ZERO
		return
	f.shadow_rift=f.skin==1 and f.stealth>0.
	f.stealth=0.
	_reaction(f)
	_cancel_dive(f)
	f.lunge=0
	f.dash=0
	f.recoil_velocity=Vector3.ZERO
	f.dash_followup=0
	f.lunge_pending=false
	f.punch_pending=false
	f.rocket_airborne=f.skin==2 and not f.grounded
	f.cast_length=CAST_LENGTH[f.skin]
	f.cast=f.cast_length
	f.cast_hits=0
	f.cast_mask=0
	f.pierce_stopped=false
	f.travel=0
	f.skill_cd=VORTEX_CD if vortex_dash(f) else SKILL_CD[f.skin]
	f.skill_buffer=0
	f.recovery=0.13
	f.jab_buffer=0
	f.fist=0
	f.shield=0
	f.facing=f.aim if f.skill_aim==Vector3.ZERO else flat(f.skill_aim).normalized()
	f.attack_pitch=f.aim_pitch if f.skill_aim==Vector3.ZERO else elevation(f.skill_aim)
	f.skill_aim=Vector3.ZERO
	f.ice_charge=0.
	_clear_ice_sights(f)
	f.cast_pending=CAST_DELAY[f.skin]>0
	if f.cast_pending:
		f.recovery=f.cast_length-0.05
		if f.skin!=3:
			f.v.y=minf(f.v.y,2.0)
		_emit_effect(WINDUP,f.p+Vector3.UP,f.id,f.skin)
	else:
		_release_skill(f)

static func _start_record(f:Fighter) -> Sweep:
	var record := Sweep.new()
	record.caster=f.id
	record.skin=f.skin
	record.origin=f.p
	record.facing=skill_axis(f)
	record.airborne=not f.grounded or (f.skin==2 and f.rocket_airborne)
	record.hand=f.hand
	record.power=f.power
	return record

static func _contact(g:Fighter, source:Vector3, time:float, dir:Vector3, preserves_ice:=false) -> Contact:
	var hit := Contact.new()
	hit.id=g.id
	hit.at=g.p
	hit.facing=g.facing
	hit.source=source
	hit.time=time
	hit.dir=dir
	hit.armored=armored(g)
	if preserves_ice and g.frozen>0.:
		hit.stuck_in_ice=true
		hit.ice_cracked=g.ice_cracked
		hit.ice_dir=g.reaction_dir if g.reaction_skin==3 else g.impact_dir
	return hit

func _result(f:Fighter, record:Sweep=null) -> void:
	# A sweep extends the announcement, never the control lock.
	if record:
		f.cast_hits=record.hits.size()
	if f.cast_hits==player_count-1:
		# Signal handlers and the room transport consume this synchronously.
		sweep=record
		sweep_owner=f.id
		sweep_left=SWEEP_DURATION
	_emit_effect(SKILL_RESULT,f.p+Vector3.UP,f.id,f.cast_hits)

static func in_frost_fan(f:Fighter,g:Fighter,sample:IceSnapshot=null) -> bool:
	var source:=sample.origin if sample else f.p
	var target:=sample.positions[g.id] if sample else g.p
	var delta:=target-source
	var axis:=sample.axis if sample else attack_axis(f)
	return g.active and g!=f and g.dead<=0. and delta.length_squared()<=ICE_FAN_RANGE*ICE_FAN_RANGE and delta.dot(axis)>=-.00001 and _clear_line(source+Vector3.UP,target+Vector3.UP)

static func _ice_recoil(f:Fighter,axis:Vector3,charge:float) -> void:
	# Use the same brief, friction-limited kick as a punch. Test its entire
	# travel first so it cannot carry a planted caster over a ledge.
	var kick:=-flat(axis)*lerpf(2.4,3.8,charge/ICE_CHARGE_FULL)
	var back:=f.p+kick*.065
	if not Cover.on_island(back):
		return
	if f.grounded and Cover.floor_at(back,f.p.y+Cover.TOP_SLOP,Cover.BODY_RADIUS)<f.p.y-Cover.STEP_DOWN:
		return
	f.recoil_velocity=kick

func _charge_ice(f:Fighter,dt:float) -> void:
	f.skill_cd=SKILL_CD[3]
	if f.ice_held:
		# Turn only while held. One extra step on release would shift a
		# cross-island shot by up to two metres past the displayed marker.
		var yaw := f.facing.signed_angle_to(f.aim,Vector3.UP)
		var step := Vector2(yaw,f.aim_pitch-f.attack_pitch).limit_length(ICE_TURN_RATE*dt)
		f.facing=f.facing.rotated(Vector3.UP,step.x).normalized()
		f.attack_pitch+=step.y
		# Keep a quarter-second of authoritative directions for delayed
		# releases. A full charge may be held indefinitely.
		f.ice_sights.append(skill_axis(f))
		if f.ice_sights.size()>ICE_WINDOW:
			f.ice_sights.pop_front()
		f.ice_charge=minf(ICE_CHARGE_FULL,f.ice_charge+dt)
		# Hold the windup pose until the player releases the key.
		f.cast=maxf(f.cast,f.cast_length-ICE_CHARGE_MIN+.01)
		f.recovery=f.cast-.05
		return
	# An accepted guest sample fixes the geometry of this shot only. Never
	# rewind either fighter's live body, health, invulnerability or timers.
	var sample:=f.ice_snapshot
	var charge:=sample.charge if sample else f.ice_charge
	var freeze := ice_duration(charge)
	_clear_ice_sights(f)
	f.cast=f.cast_length-ICE_CHARGE_MIN
	f.recovery=f.cast-.05
	if freeze>0.:
		_release_skill(f,freeze,sample)
		_ice_recoil(f,sample.axis if sample else skill_axis(f),charge)
	else:
		# A tap only slows. No knockback, stun, bolt consumption or ice replay.
		f.cast_pending=false
		for g in players:
			if sample and not (sample.eligible & (1<<g.id)):
				continue
			if not invulnerable(g) and not armored(g) and in_frost_fan(f,g,sample):
				g.slowed=SLOW_TIME
				f.cast_hits+=1
		_emit_effect(FROST_FAN,(sample.origin if sample else f.p)+Vector3.UP,f.id,f.cast_hits)
	f.ice_charge=0.

func _release_skill(f:Fighter, freeze:=ICE_TIME,sample:IceSnapshot=null) -> void:
	f.cast_pending=false
	var record := _start_record(f)
	f.rocket_airborne=false
	if sample:
		record.origin=sample.origin
		record.facing=sample.axis
		record.airborne=sample.airborne
	var source:=record.origin+Vector3.UP
	_emit_effect(SPECIAL,source,f.id,f.skin)
	if f.skin==1:
		f.rift_record=record
		f.rift_release_clock=clock
		f.rift_bolt=f.bolt>0.
		f.travel_limit=special_length(source,record.facing,f.skin)
		var exit:=devil_destination(f.p,record.facing,f.travel_limit)
		var projected:=f.p+record.facing*f.travel_limit
		f.rift_rise=exit.y-projected.y if exit.y>level(exit)+.001 else 0.
		f.shield=DEVIL_RUN+0.075
		f.v=Vector3.ZERO
		return
	if f.skin==4:
		var cloud:=Cloud.new()
		cloud.record=record
		cloud.bolt=f.bolt>0.
		cloud.owner=f.id
		cloud.airborne=not f.grounded
		cloud.p=source if cloud.airborne else f.p
		for i in range(clouds.size()-1,-1,-1):
			if clouds[i].owner == f.id:
				clouds.remove_at(i)
		clouds.append(cloud)
		return
	var charged := f.bolt>0.
	for g in players:
		if sample and not (sample.eligible & (1<<g.id)):
			continue
		if winner>=0 or invulnerable(g) or not skill_contains(f,g,record.facing,sample):
			continue
		var target:=sample.positions[g.id] if sample else g.p
		var offset:=target-record.origin
		var bearing:=flat(offset).normalized()
		if bearing.is_zero_approx():
			bearing=f.facing
		var factor:=1.0 if f.human else 0.78
		var hit := _contact(g,record.origin,0.,-offset.normalized() if f.skin==5 else bearing,
			f.skin!=3 and not g.ice_cracked)
		hit.at=target
		match f.skin:
			0:
				_hit(f,g,bearing,roundi(22*factor),LAUGH_FORCE,0.0,true,true)
			2:
				# The punch opens a fresh window after processing its own
				# impact. All opponents hit by the cone start at zero.
				if record.hits.is_empty():
					f.reset_hunt()
				_hit(f,g,bearing,roundi(35*factor),19.5)
				g.bleeding=BLEED_TIME
			3:
				_hit(f,g,bearing,roundi(16*factor),2.0)
				if g.dead<=0 and not armored(g):
					_clear_buffers(g)
					g.frozen=freeze
					g.ice_cracked=false
					g.v=Vector3.ZERO
					hit.frozen=true
			5:
				_hit(f,g,-bearing,roundi(14*factor),5.0,0.0,true,false,.25)
				if g.dead<=0 and not armored(g) and g.frozen<=0.:
					g.v=-offset.normalized()*clampf((offset.length()-1.5)*3.32,0.0,17.4)
				f.hp=maxi(0,f.hp-9)
		if hit.stuck_in_ice:
			hit.ice_cracked=g.ice_cracked
		elif not hit.armored:
			_reaction(g,f.skin,hit.dir)
		if hit.frozen:
			f.ice_steps+=1
			_emit_effect(ICE_FORM,g.p+Vector3.UP,f.id,0,g.id)
		_electrify(f,g,charged)
		hit.velocity=g.v
		record.hits.append(hit)
		f.cast_hits+=1
	if f.skin==2 and not record.hits.is_empty():
		f.hunt=HUNT_TIME
	_result(f,record)

func _devil_step(f:Fighter,dt:float) -> void:
	# Move the body through the telegraphed cone. Sweep only this tick's
	# segment and mark each target once, including through hit stop.
	var elapsed:=f.cast_length-f.cast-DEVIL_START
	var t:=clampf((elapsed+dt)/DEVIL_RUN,0.0,1.0)
	var progress:=0.5-0.5*cos(t*PI)
	var axis:=f.rift_record.facing
	var origin:=f.rift_record.origin
	var start:=f.travel
	f.travel=f.travel_limit*progress
	# Phase through structures. Keep the sweep on the exact warning ray,
	# even when a safe exit requires the body to rise onto a roof.
	f.p=origin+axis*f.travel
	f.p.y+=f.rift_rise*progress
	f.grounded=false
	if Cover.on_island(f.p):
		f.p.y=maxf(f.p.y,level(f.p))
		f.grounded=is_equal_approx(f.p.y,Cover.floor_at(f.p,f.p.y+.001,Cover.BODY_RADIUS))
	for g in players:
		if f==g or invulnerable(g) or (f.cast_mask & (1<<g.id)) or winner>=0:
			continue
		var along:=axis.dot(g.p-origin)
		if along < start-.00001 or along>f.travel+.00001:
			continue
		var lane:=origin+axis*along
		var lateral:=g.p-lane
		var across:=lateral.length()
		if across>cone_radius(1,along)+.00001:
			continue
		var core:=across<=cone_radius(1,along,true)+.00001
		if not _clear_line(lane+Vector3.UP,g.p+Vector3.UP):
			continue
		if not core and (g.carried_by>=0 or g.ice_flight>0 or armored(g)):
			continue
		# Classify once, before suction moves an outer target into the core.
		f.cast_mask|=1<<g.id
		if f.shadow_rift: _gain_devil_energy(f)
		f.cast_hits+=1
		var damage:=0
		var inward:=-lateral.normalized() if across>0.001 else Vector3.ZERO
		var grounded:=g.grounded
		# The animation clock stops briefly on core contact. The match
		# clock still advances, preserving the true spacing between hits.
		var time := maxf(elapsed,f.rift_release_clock-clock)
		var hit := _contact(g,f.p,maxf(0.,time),inward,not core or not g.ice_cracked)
		hit.core=core
		if core:
			damage=23 if f.human else 18
			# An earlier suction-only contact must not consume the dash's
			# single impact pause. Later victims still have their own stop.
			damage=_hit(f,g,inward if not inward.is_zero_approx() else f.facing,damage,2.0,LIGHT_STOP,not f.pierce_stopped,false,DEVIL_RUN)
			hit.ice_cracked=g.ice_cracked
			f.pierce_stopped=true
			_electrify(f,g,f.rift_bolt)
		elif g.frozen<=0:
			_interrupt(g)
		if g.dead<=0 and not armored(g) and g.carried_by<0 and g.ice_flight<=0.:
			_clear_buffers(g)
			g.dash=0.0
			g.pull_left=DEVIL_RUN
			g.pull_step=0.0
			g.pull_vector=-lateral
			g.impact_dir=inward
			if g.frozen<=0.:
				_reaction(g,1,inward)
			g.stun=maxf(g.stun,DEVIL_RUN)
			g.grounded=grounded and lateral.y>=-0.001
			g.v=Vector3.ZERO
		hit.velocity=g.v
		if f.rift_record:
			f.rift_record.hits.append(hit)
		_emit_effect(PIERCE,g.p+Vector3.UP,f.id,damage,g.id)
	if t>=0.999 or winner>=0:
		f.cast=minf(f.cast,CAST_LENGTH[1]-DEVIL_START-DEVIL_RUN-0.002)
		var record := f.rift_record
		f.rift_record=null
		_result(f,record)

func _poison(dt:float) -> void:
	for i in range(clouds.size()-1,-1,-1):
		var cloud := clouds[i]
		# A newly created cloud pulses on the release tick at t = 0.
		cloud.elapsed=0. if cloud.elapsed<0. else cloud.elapsed+dt
		cloud.left -= dt
		cloud.pulse -= dt
		if cloud.left<=0.00001:
			clouds.remove_at(i)
			continue
		if cloud.pulse>0.00001:
			continue
		cloud.pulse=0.40
		var owner := players[cloud.owner]
		var charged := cloud.bolt and owner.bolt>0. and owner.dead<=0.
		cloud.bolt=false
		for g in players:
			if winner>=0 or g.id==cloud.owner or invulnerable(g) or g.dash>0:
				continue
			if not _poison_contains(cloud.p,cloud.airborne,g.p+Vector3.UP):
				continue
			var hit: Contact
			if cloud.record and not (cloud.hit_mask & (1<<g.id)):
				hit=_contact(g,cloud.record.origin,cloud.elapsed,Vector3.ZERO,true)
			var damage:=_deal_damage(owner,g,7)
			g.poisoned=0.44
			# A damage pulse does not change an existing physical reaction.
			if not armored(g) and g.frozen<=0. and g.pull_left<=0. and g.stun<=0.:
				_reaction(g,4)
			if charged and not armored(g):
				# A cloud has no impact that could shatter ice or redirect a launch.
				_interrupt(g,false)
				_electrify(owner,g,true)
			if hit:
				hit.velocity=g.v
				cloud.record.hits.append(hit)
			_emit_effect(TOXIN,g.p+Vector3.UP,cloud.owner,damage,g.id)
			if owner.hunt>0. and owner.hunt_damage[g.id]>=HUNT_FINISH:
				_out(g,true)
			if not (cloud.hit_mask & (1<<g.id)):
				cloud.hit_mask |= 1<<g.id
				# Count distinct contacts on this cloud even if its owner respawns.
				owner.cast_hits=0
				for id in player_count:
					owner.cast_hits+=int(bool(cloud.hit_mask & (1<<id)))
				if owner.cast_hits==player_count-1:
					_result(owner,cloud.record)

static func _build_charge(f:Fighter,dt:float) -> void:
	f.hold_time=minf(CHARGE_TIME, f.hold_time+dt)
	if f.hold_time>=0.135:
		f.charging=true
		f.power=clampf((f.hold_time-0.135)/(CHARGE_TIME-0.135),0,1)

func _punch_input(f:Fighter, dt:float) -> void:
	# Fire on the press. A deliberate hold winds up the opposite hand for
	# a follow-through. A quick release can never trigger a second attack.
	if f.jab_buffer>0 and f.recovery<=0:
		_cancel_charge(f,true)
		_strike(f)
		f.charge_armed=f.holding and f.stun<=0
		return
	if not f.charge_armed:
		return
	if f.holding:
		_build_charge(f,dt)
		return
	# A visible charge released under control has already been confirmed.
	# The short-tap filter still applies to ordinary, uninterrupted jabs.
	if not f.release_buffered and (f.hold_time<0.235 or f.recovery>0.02):
		_cancel_charge(f)
	elif f.recovery<=0.02:
		f.charge_armed=false
		f.release_buffered=false
		_strike(f)

static func steer_velocity(horizontal:Vector3, desired:Vector3, grounded:bool, dt:float) -> Vector3:
	# Ease out of each change of input. Cap acceleration so a fighter
	# recovering from a launch can't discard all momentum in a single tick.
	var braking := desired.is_zero_approx()
	var reversing := horizontal.dot(desired)<0.
	var rate := (37. if braking else 25.) if grounded else (19. if braking else 14.)
	var limit := (158. if grounded else 78.) * (1.47 if reversing or braking else 1.)
	var change := (desired-horizontal)*(1.-exp(-rate*dt))
	var velocity := horizontal+change.limit_length(limit*dt)
	if not braking and not reversing:
		# A rolling turn keeps most of the stride instead of bringing the
		# fighter to a half-stop each time a diagonal key is pressed.
		var floor_speed := minf(horizontal.length(),desired.length())
		if velocity.length_squared()<floor_speed*floor_speed:
			velocity=velocity.normalized()*lerpf(velocity.length(),floor_speed,.76)
	return desired if velocity.distance_squared_to(desired)<.0225 else velocity

static func _cast_velocity(f:Fighter,dt:float) -> Vector3:
	var velocity:=Vector3.UP*f.v.y
	if f.skin==3 and f.cast_pending and not f.grounded:
		var speed:=ICE_GLIDE_SPEED*(SLOW_FACTOR if f.slowed>0. else 1.)
		var horizontal:=flat(f.v).limit_length(speed)
		# Glide into a strafe and coast a little farther on key-up than
		# an ordinary jump. Neither part changes the aim vector.
		velocity+=steer_velocity(horizontal,f.desired*speed,false,dt*(.40 if f.desired.is_zero_approx() else .68))
	return velocity

static func _remaining(seconds:float, dt:float) -> float:
	return seconds-dt if seconds>dt+.00001 else 0.0

func _advance_control(f:Fighter, dt:float) -> void:
	f.ledge_lock=_remaining(f.ledge_lock,dt)
	# All effects count down on the same clock, including during hit stop.
	# Process the whole roster before any attack can set a new timer.
	f.stun = _remaining(f.stun,dt)
	f.wall_stun = _remaining(f.wall_stun,dt)
	f.bleeding = _remaining(f.bleeding,dt)
	if f.hunt>0.:
		f.hunt = _remaining(f.hunt,dt)
		if f.hunt<=0.:
			f.reset_hunt()
	f.paralysis = _remaining(f.paralysis,dt)
	f.slowed = _remaining(f.slowed,dt)
	if f.hitstop<=0. or f.vortex_left>0.:
		f.skill_cd = _remaining(f.skill_cd,dt)
		if f.skill_cd<=0. and f.ice_steps>0:
			f.ice_steps=0
	if f.stealth>0.:
		f.stealth = _remaining(f.stealth,dt)
		if f.stealth<=0.:
			_end_stealth(f)
	f.dive_recovery = _remaining(f.dive_recovery,dt)
	if f.stun<=0:
		f.wall_armed = false
	if f.frozen>0:
		# A queued release must not run in either the early ice pass or
		# the normal windup pass, even on the last frozen tick.
		if f.cast_pending:
			_interrupt(f,false)
		if f.frozen<=dt+.00001:
			_break_ice(f)
		else:
			f.frozen-=dt
	if f.pull_left>0:
		# Preserve the complete displacement without extending the lock
		# if a contact pause blocks movement for part of the curve.
		var before := 1.0-f.pull_left/DEVIL_RUN
		f.pull_left = _remaining(f.pull_left,dt)
		var after := 1.0-f.pull_left/DEVIL_RUN
		f.pull_step += pull_progress(after)-pull_progress(before)
	if f.reaction_skin>=0 and f.reaction_left<=0.:
		_reaction(f)

static func _grab_ledge(f:Fighter) -> void:
	if f.ledge_lock>0. or f.v.y>0. or f.desired.length_squared()<.04 or hard_controlled(f):
		return
	if f.dash>0. or f.diving or f.carrying>=0 or f.ice_flight>0. or f.rift_record or f.cast>0. or f.fist>0. or f.charge_armed:
		return
	var grip:=Cover.ledge_at(f.p,f.desired)
	if not grip or f.v.dot(grip.inward)<-2.: return
	var direction:=f.desired
	var jump:=f.jump_buffer
	_clear_buffers(f)
	f.desired=direction
	f.jump_buffer=jump
	f.facing=grip.inward
	f.attack_pitch=0.
	f.v=Vector3.ZERO
	f.recoil_velocity=Vector3.ZERO
	f.grace=0.
	f.jumps=mini(1,f.jumps)
	f.ledge=1
	f.p=grip.hang
	f.ledge_start=grip.hang
	f.ledge_top=grip.top
	f.ledge_time=0.

static func _release_ledge(f:Fighter) -> void:
	f.ledge=0
	f.ledge_lock=.30
	f.jump_buffer=0.
	f.v=Vector3.ZERO

static func _climb(f:Fighter,dt:float) -> void:
	if f.ledge==1:
		var push:=f.desired.dot(f.facing)
		if push<-.35:
			_release_ledge(f)
			f.v=-f.facing*2.+Vector3.DOWN*2.
			return
		# Neutral holds indefinitely. A jump bypasses the short hold even
		# when both air jumps are spent. Only landing restores those jumps.
		f.ledge_time=f.ledge_time+dt if push>=.55 else 0.
		if f.jump_buffer<=0. and f.ledge_time+.00001<.25: return
		f.jump_buffer=0.
		f.ledge=2
		f.ledge_time=0.
	f.ledge_time+=dt
	var crest:=f.ledge_top+Vector3.UP*Cover.LEDGE_CLEARANCE
	var rise:=crest.y-f.ledge_start.y
	var lift:=.08+rise/14.
	var up:=f.ledge_start+Vector3.UP*rise
	var next:=f.ledge_start.lerp(up,smoothstep(0.,lift,f.ledge_time))
	if f.ledge_time>lift:
		var across:=smoothstep(lift,lift+.15,f.ledge_time)
		next=up.lerp(crest,across)
		next.y-=Cover.LEDGE_CLEARANCE*across*across
	f.v=(next-f.p)/dt
	f.p=next
	if f.ledge_time>=lift+.15:
		f.p=f.ledge_top
		_release_ledge(f)
		f.grounded=true
		f.grace=.11
		f.jumps=2

func _walk(f: Fighter, dt: float) -> void:
	# Charge follows held input, including blocked frames and carried ice.
	# Actual release still goes through the normal controllable branch below.
	if f.charge_armed and f.holding and hard_controlled(f):
		_build_charge(f,dt)
	if f.hitstop>0:
		return
	if f.dive_windup > 0:
		f.dive_windup = maxf(0.0, f.dive_windup - dt)
		if f.dive_windup <= 0:
			f.v = -Vector3.UP * 23.0
	f.lunge=maxf(0.0,f.lunge-dt)
	f.dash_followup=maxf(0.0,f.dash_followup-dt)
	f.throw_cd=maxf(0.0,f.throw_cd-dt)
	f.cast = maxf(0,f.cast-dt)
	f.poisoned=maxf(0,f.poisoned-dt)
	if f.reaction_skin==4 and f.poisoned<=0.:
		_reaction(f)
	f.combo_left = maxf(0,f.combo_left-dt)
	if f.combo_left<=0:
		f.combo = 0
	f.skill_buffer = maxf(0,f.skill_buffer-dt)
	f.cooldown = maxf(0, f.cooldown - dt)
	f.shield = maxf(0, f.shield - dt)
	f.last_hit -= dt
	f.flash = maxf(0, f.flash - dt)
	f.recovery = maxf(0, f.recovery - dt)
	f.fist = maxf(0, f.fist - dt)
	f.hammer = maxf(0, f.hammer - dt)
	f.next_use = maxf(0.0, f.next_use - dt)
	if f.carried_by>=0:
		return
	if f.ledge!=0:
		if not hard_controlled(f):
			_climb(f,dt)
			return
		_release_ledge(f)
	# The free hand can cast while the other keeps charging, even during a
	# rift dash. Releasing mid-cast banks the current power until recovery.
	if f.cast>0 and f.charge_armed and f.holding and not hard_controlled(f):
		_build_charge(f,dt)
	if f.cast_pending and f.skin==3:
		_charge_ice(f,dt)
	elif f.cast_pending and f.cast_length-f.cast+0.0001>=CAST_DELAY[f.skin]:
		_release_skill(f)
	if f.rift_record and devil_running(f):
		_devil_step(f,dt)
		return
	if can_turn(f):
		f.facing = f.aim
		f.attack_pitch = f.aim_pitch
	if f.dash>0 and f.dash<=dt:
		f.dash_followup=0.085
	f.dash = maxf(0, f.dash - dt)
	f.grace = maxf(0, f.grace - dt)
	var pulled:=f.pull_left>0 or f.pull_step>0
	if pulled:
		f.v=f.pull_vector*f.pull_step/dt
		f.pull_step=0.0
	elif f.frozen>0:
		if f.ice_flight<=0:
			f.v=flat(f.v).move_toward(Vector3.ZERO,dt*7.2)+Vector3.UP*f.v.y
	elif f.cast>0.065:
		f.v=_cast_velocity(f,dt)
	elif (f.paralysis>0. or f.wall_stun>0.) and f.stun<=0.:
		# An unsteerable fighter coasts to rest like a neutral controller.
		f.v=steer_velocity(flat(f.v),Vector3.ZERO,f.grounded,dt)+Vector3.UP*f.v.y
	elif not hard_controlled(f):
		_immediate(f)
		if f.throw_buffer>0 and f.throw_cd<=0 and f.fist<=0.103:
			_throw_enemy(f)
		elif f.skill_buffer>0 and f.skill_cd<=0 and f.fist<=0.103:
			_special(f)
			if f.skin==3:
				_charge_ice(f,dt)
		if f.jump_buffer > 0 and f.jumps > 0 and f.cast<=0:
			_cancel_dive(f)
			f.v.y = 14.8 if f.jumps == 2 else 13.15
			f.jump_buffer = 0
			f.grounded = false
			f.grace = 0
			f.jumps -= 1
			_emit_effect(STEP, f.p, f.id, f.jumps)
		var elevation:=f.p.y-Cover.floor_at(f.p,f.p.y+0.02,0.1)
		if f.cast<=0 and not f.grounded and f.dive_buffer>0 and elevation>=0.38 and not f.diving:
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
			f.v=_cast_velocity(f,dt)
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
			var speed: float = RUN_SPEED[f.skin] * (1.0 if f.human else 0.88)
			if f.charging:
				speed *= 0.94
			if f.slowed>0.:
				speed *= SLOW_FACTOR
			if f.carrying>=0:
				speed*=0.82
			var desired := f.desired * speed
			var horizontal:=flat(f.v)
			if f.dash_followup>0:
				horizontal=horizontal.limit_length(speed*1.12)
			var velocity := horizontal.move_toward(desired,42.*dt) if f.lunge>.06 else steer_velocity(horizontal,desired,f.grounded,dt)
			f.v = velocity + Vector3.UP * f.v.y
		if not f.diving and f.cast<=0.0:
			_punch_input(f,dt)
	f.jump_buffer -= dt
	f.jab_buffer -= dt
	f.dive_buffer -= dt
	f.throw_buffer -= dt
	f.item_buffer -= dt
	f.dash_buffer -= dt
	if f.hitstop>0 or f.dive_windup>0:
		return
	if f.skin==1 and f.cast_pending:
		f.v.y=0.
	elif f.skin==3 and f.cast_pending and not f.grounded:
		# Jump and ground-pad impulses finish their normal upward arc.
		# Only the falling half of the trajectory becomes a glide.
		if f.v.y>0.:
			f.v.y-=GRAVITY*dt
		if f.v.y<=0.:
			f.v.y=-lerpf(ICE_DRIFT,ICE_DRIFT_FULL,f.ice_charge/ICE_CHARGE_FULL)
	elif not pulled:
		f.v.y -= GRAVITY * dt
	var prev := f.p
	f.p += (f.v+f.recoil_velocity) * dt + _assist_step(f,dt)
	if pulled and f.pull_left<=0:
		# The final tick's average speed is not the exit velocity of the
		# curve. Stop on the seam instead of carrying that speed past it.
		f.v=Vector3.ZERO
	f.recoil_velocity = f.recoil_velocity.move_toward(Vector3.ZERO,dt*48.0)
	var motion := Cover.move_body(prev,f.p,f.grounded)
	f.p = motion.p
	if f.carrying>=0 and Cover.occupied(_lift_at(f),0.20):
		f.p=prev
		f.v=Vector3.ZERO
	else:
		f.grounded = motion.grounded
	if motion.ceiling_hit:
		f.v.y = 0.0
	# A wall strike requires launch velocity into a solid side face. Floors,
	# ceilings, climbing banks, body separation and crossing the rim do not count.
	if f.stun>0.0 and f.v.dot(motion.wall_normal)<-0.25:
		if f.wall_armed:
			f.wall_armed = false
			f.wall_stun = maxf(f.wall_stun,WALL_STUN_BONUS)
			f.v = Vector3.UP*minf(0.0,f.v.y)
		elif not pulled and f.ice_flight<=0.0:
			f.v = f.v.slide(motion.wall_normal)
	if f.grounded:
		f.v.y = 0
		f.grace = 0.11
		f.jumps = 2
		if f.diving:
			_slam(f)
		if not _on_pad(f.p,PAD_RADIUS):
			f.pad_ready = true
		elif f.pad_ready and f.frozen<=0:
			f.pad_ready = false
			f.grounded = false
			f.grace = 0.0
			f.jumps = 1
			f.v.y = 18.1
			_emit_effect(PAD,f.p,f.id,0)
	else:
		if f.grace <= 0:
			f.jumps = mini(f.jumps, 1)
		if not Cover.on_island(f.p) and (f.p.y <= Terrain.SEA_LEVEL or flat(f.p).length() >= RING_OUT_RADIUS):
			_out(f)
		elif not pulled and not motion.ceiling_hit:
			_grab_ledge(f)
	if f.ice_flight>0:
		_check_flight(f,prev,dt)

static func _push_footing(f: Fighter, shift: Vector3) -> void:
	var motion := Cover.move_body(f.p,f.p+shift,f.grounded)
	f.p = motion.p
	f.grounded = motion.grounded and f.v.y<=0.0

static func _separates(f:Fighter) -> bool:
	return f.active and f.dead<=0 and f.ledge==0 and f.hitstop<=0 and f.dash<=0 and not devil_running(f) and f.carried_by<0 and f.ice_flight<=0 and f.pull_left<=0

func _separate() -> void:
	# A dash can end inside another body. Resolve deep overlaps over several
	# steps, with one movement budget per fighter even in a six-player pile.
	for f in players:
		f.separation_left=.14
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
					_credit_hit(pusher,ice)
			var half:=(spacing-dist)*.5
			var a:=minf(half,f.separation_left)
			var b:=minf(half,g.separation_left)
			if b>0.:
				_push_footing(g,n*b)
				g.separation_left-=b
			if a>0.:
				_push_footing(f,-n*a)
				f.separation_left-=a

static func _can_collect(f: Fighter, kind: int) -> bool:
	match kind:
		BOMB:
			return f.held < 0
		HEART:
			return f.hp > 0
		BOLT:
			return f.bolt <= 0.0
		HAMMER:
			return f.hammer <= HAMMER_REFRESH
	return false

func _available_drop(f:Fighter, kind:int) -> bool:
	if not _can_collect(f,kind):
		return false
	if kind != BOMB:
		return true
	# Reserve one projectile slot for each live fuse, including held bombs.
	# A newly respawned pickup must never prevent a player throwing in time.
	var reserved := bombs.size()
	for holder in players:
		if holder.active and holder.held==BOMB:
			reserved += 1
	return reserved < DROP_COUNT

func _collect_on_contact(d: Drop) -> void:
	# When the expanded touch zones overlap, give the item to the nearest
	# eligible player with a clear line to it, regardless of player order.
	var f: Fighter
	var best := PICKUP_RADIUS * PICKUP_RADIUS
	for player in players:
		if not player.active or player.dead>0 or player.ledge!=0 or player.frozen>0 or player.carrying>=0 or player.carried_by>=0:
			continue
		var dist := d.p.distance_squared_to(player.p)
		if dist >= best or absf(d.p.y-player.p.y)>1.3 or not _available_drop(player,d.kind):
			continue
		if Cover.blocked(player.p+Vector3.UP,d.p+Vector3.UP):
			continue
		best = dist
		f = player
	if not f:
		return
	d.delay = rng.randf_range(3.2, 5.4)
	if d.kind == BOMB:
		f.held = BOMB
		f.bomb_age = 0.0
		f.next_use = 0.22
		_emit_effect(TAKE, d.p + Vector3.UP, f.id, BOMB)
	else:
		_use_item(f, d.kind)

static func bomb_for(f: Fighter, dir: Vector3, length: float, launch:=Vector3.INF, reflected_at:float=-1.0) -> Bomb:
	var b := Bomb.new()
	b.owner = f.id
	b.start = f.p + Vector3.UP * 0.88 if launch==Vector3.INF else launch
	b.age = reflected_at if reflected_at>=0.0 else f.bomb_age
	b.thrown_at = b.age
	if reflected_at>=0.0:
		b.mode = Bomb.KICK if f.strike_kick else Bomb.BAT
	else:
		b.mode = Bomb.HIGH if length>=HIGH_THROW else Bomb.LOW
		length = clampf(length,3.0,13.0)
	b.launch(flat(dir).normalized(),length)
	return b

func _drop_bomb(f:Fighter) -> void:
	if Cover.on_island(f.p) and f.p.y>Terrain.SEA_LEVEL and bombs.size()<DROP_COUNT:
		var b := Bomb.new()
		b.owner = f.id
		b.mode = Bomb.LOW
		b.start = f.p+Vector3.UP*0.88
		b.age = f.bomb_age
		b.thrown_at = b.age
		b.rebuild()
		bombs.append(b)
	f.held = -1
	f.bomb_age = 0.0

func _explode(owner:Fighter, center:Vector3) -> void:
	_emit_effect(BOOM, center, owner.id, 0)
	owner.shadow_strike=owner.stealth>0.
	for g in players:
		if winner>=0: break
		if not g.active or g.dead>0:
			continue
		var chest := g.p+Vector3.UP
		if chest.distance_squared_to(center)>BLAST_RADIUS*BLAST_RADIUS:
			continue
		if chest!=center and not _clear_line(chest,center):
			continue
		var dir := flat(g.p-center)
		if dir.length_squared()<0.01:
			dir = -g.facing if g==owner else flat(g.p-owner.p)
		_hit(owner,g,dir.normalized(),BLAST_DAMAGE,BLAST_FORCE,0.0,false)
	owner.shadow_strike=false

func _tick_bombs(dt:float) -> void:
	# The fuse advances once per simulation tick, even during hitstop or ice.
	for f in players:
		if not f.active or f.held!=BOMB:
			continue
		f.bomb_age += dt
		if f.bomb_age>=BOMB_FUSE-0.00001:
			f.bomb_age = 0.0
			f.held = -1
			_explode(f,f.p+Vector3.UP)
			if winner>=0: return
	for i in range(bombs.size()-1,-1,-1):
		var b := bombs[i]
		b.age += dt
		if b.age>=BOMB_FUSE-0.00001:
			bombs.remove_at(i)
			_explode(players[b.owner],b.position())
			if winner>=0: return

func _use_item(f: Fighter, pickup: int = -1) -> void:
	var kind := f.held if pickup < 0 else pickup
	if kind != BOMB and not _can_collect(f,kind):
		return
	match kind:
		HEART:
			f.hp = maxi(0, f.hp - 45)
		BOLT:
			f.bolt = 1.
		HAMMER:
			f.hammer = HAMMER_TIME
		BOMB:
			if bombs.size() >= DROP_COUNT:
				return
			bombs.append(bomb_for(f, f.aim, f.throw_range))
			f.bomb_age = 0.0
			f.shield = 0.0
	if pickup < 0:
		f.held = -1
	_emit_effect(USE_ITEM,f.p + Vector3.UP,f.id,kind)

func tick(dt: float) -> void:
	if not active or winner >= 0:
		return
	if countdown > 0:
		countdown = maxf(0, countdown - dt)
		return
	clock = maxf(0, clock - dt)
	sweep_left=_remaining(sweep_left,dt)
	# Advance both sides of an impact before simulation so avatar order
	# cannot shorten a victim's freeze by one tick. Camera and input stay live.
	for f in players:
		if not f.active:
			continue
		f.previous_p=f.p
		if f.last_hit>0. and f.dead<=0. and not f.hit_path.is_empty() and f.hit_path[-1]!=f.p:
			f.hit_path.append(f.p)
		f.hitstop = f.hitstop-dt if f.hitstop>dt+0.0001 else 0.0
		if f.dead<=0:
			_advance_control(f,dt)
		elif f.vortex_cycle:
			f.skill_cd=_remaining(f.skill_cd,dt)
		# World storms outlive a knockout and keep their own 10 s clock.
		if f.vortex_left>0.:
			f.vortex_left=_remaining(f.vortex_left,dt)
			if f.vortex_left<=0.:
				f.skill_cd=SKILL_CD[1]
				f.skill_buffer=0.
				f.skill_aim=Vector3.ZERO
		elif f.vortex_cycle and f.skill_cd<=0.:
			f.vortex_cycle=false
	# A key-up commits the beam against the last shown positions. Resolve
	# it before any seat walks away or takes a final glide/turn step.
	for f in players:
		if f.active and f.skin==3 and f.cast_pending and not f.ice_held and f.dead<=0. and f.hitstop<=0. and f.carried_by<0:
			_charge_ice(f,dt)
			# _walk still advances an unpaused caster's animation this tick.
			if f.hitstop<=0.:
				f.cast+=dt
				f.recovery+=dt
	for f in players:
		if not f.active:
			continue
		if f.dead > 0:
			f.dead -= dt
			if f.dead <= 0:
				var a := rng.randf_range(0, TAU)
				_spawn(f, a)
				_emit_effect(REVIVE, f.p, f.id, 0)
			continue
		if not f.human and f.frozen<=0 and f.pull_left<=0 and f.paralysis<=0:
			_think(f, dt)
		_walk(f, dt)
		if winner >= 0:
			return
	_separate()
	for f in players:
		if not f.active:
			continue
		if f.carried_by>=0:
			f.p=_lift_at(players[f.carried_by])
		_resolve_punch(f)
		if winner>=0:
			return
	_poison(dt)
	if winner>=0: return
	_tick_bombs(dt)
	if winner>=0: return
	for d in drops:
		if d.delay > 0:
			d.delay -= dt
			if d.delay <= 0:
				_scatter(d)
			continue
		d.life -= dt
		if d.life < 0:
			_scatter(d)
		if d.delay<=0:
			_collect_on_contact(d)
	if clock <= 0 and winner < 0:
		winner = leader()
		_emit_effect(MILESTONE,players[winner].p,winner,LIMIT)

static func match_point(f:Fighter) -> bool:
	return f.active and f.score==LIMIT-1

# Keep live standings, the final table and the timeout winner in agreement.
# A full tie retains the original seat order, including after a respawn.
static func _ranks_before(a:Fighter,b:Fighter) -> bool:
	if a.score!=b.score: return a.score>b.score
	if a.damage!=b.damage: return a.damage>b.damage
	return a.id<b.id

func ranking() -> Array[Fighter]:
	var ordered:Array[Fighter]=[]
	for f in players:
		if f.active: ordered.append(f)
	ordered.sort_custom(_ranks_before)
	return ordered

func leader() -> int:
	return ranking()[0].id


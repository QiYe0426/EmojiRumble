extends RefCounted
## Fixed-step authoritative match orchestrator for local play, LAN hosts, and
## dedicated rooms. Pure RefCounted — delegates hero logic to HeroRegistry,
## combat resolution to Combat, AI to BotAI, and augments to DraftEngine.

const Terrain = preload("res://scripts/sim/island_geo.gd")
const Cover = preload("res://scripts/sim/cover.gd")
const Bomb = preload("res://scripts/sim/bomb_motion.gd")
const MatchPhase = preload("res://scripts/sim/core/match_phase.gd")
const Fighter = preload("res://scripts/sim/core/fighter.gd")
const FighterStats = preload("res://scripts/sim/core/stats.gd")
const Zone = preload("res://scripts/sim/core/zone.gd")
const Combat = preload("res://scripts/sim/core/combat.gd")
const Controls = preload("res://scripts/sim/core/control_system.gd")
const Effects = preload("res://scripts/sim/core/effect_system.gd")
const Effect = Effects.Id
const BotAI = preload("res://scripts/sim/core/bot_ai.gd")
const HeroRegistry = preload("res://scripts/sim/heroes/hero_registry.gd")
const HeroDef = preload("res://scripts/sim/heroes/hero_def.gd")
const DevilHero = preload("res://scripts/sim/heroes/devil.gd")
const RageHero = preload("res://scripts/sim/heroes/rage.gd")
const IceHero = preload("res://scripts/sim/heroes/ice.gd")
const ToxicHero = preload("res://scripts/sim/heroes/toxic.gd")
const LaughHero = preload("res://scripts/sim/heroes/laugh.gd")
const TraitHook = preload("res://scripts/sim/augments/trait_hook.gd")
const DraftEngine = preload("res://scripts/sim/augments/draft_engine.gd")

const Cloud = Zone
const Phase = MatchPhase.Phase
const Mode = MatchPhase.Mode
const Ruleset = MatchPhase.Ruleset

# MAX_SEATS is fixed at 6 (2..6 players per match). HERO_COUNT lives in HeroRegistry.
const MAX_SEATS := 6
const COUNT := MAX_SEATS
const LIMIT := 5
const REPLAY_POINTS := 23
const SWEEP_DURATION := 1.85
const SWEEP_BANNER := 0.79
const SWEEP_APPROACH := 0.55
const SWEEP_FIRST := SWEEP_APPROACH + 0.70
const SWEEP_RETURN := 1.0
const SWEEP_LENGTH := SWEEP_FIRST + SWEEP_RETURN
const SWEEP_STEP := 0.50
const DURATION := 120.0

const DASH_WAIT := FighterStats.BASE_DASH_CD
const THROW_CD := FighterStats.BASE_THROW_CD
const SLAM_RADIUS := 3.85
const DIVE_WINDUP := 0.23
const DIVE_RECOVERY := 0.34
const WALL_STUN_BONUS := 1.0
const HANG_LIMIT := 2.0
const WALL_WINDOW := 0.10
const KICK_PUSH_TIME := Cover.KICK_PUSH_TIME
const VAULT_CORRECTION := 0.05
const BLEED_TIME := RageHero.BLEED_TIME
const HUNT_TIME := RageHero.HUNT_TIME
const HUNT_FINISH := RageHero.HUNT_FINISH
const LAUGH_FORCE := LaughHero.FORCE
const LIGHT_STOP := 3.0 / 60.0
const HEAVY_STOP := 5.0 / 60.0
const POISON_RADIUS := ToxicHero.POISON_RADIUS
const RING_OUT_RADIUS := Terrain.RADIUS + 8.0
const MAX_PERCENT := 65535
const CONTACT_RADIUS := 1.45
const HEAVY_RADIUS := 1.70
const HAMMER_RADIUS := 2.05

const ICE_TIME := IceHero.ICE_TIME
const ICE_CHARGE_MIN := IceHero.ICE_CHARGE_MIN
const ICE_CHARGE_FULL := IceHero.ICE_CHARGE_FULL
const ICE_TURN_RATE := IceHero.ICE_TURN_RATE
const ICE_FAN_RANGE := IceHero.ICE_FAN_RANGE
const ICE_BEAM_RANGE := IceHero.ICE_BEAM_RANGE
const ICE_BASE := IceHero.ICE_BASE
const ICE_TIP := IceHero.ICE_TIP
const ICE_DRIFT := IceHero.ICE_DRIFT
const ICE_DRIFT_FULL := IceHero.ICE_DRIFT_FULL
const ICE_GLIDE_SPEED := IceHero.ICE_GLIDE_SPEED
const ICE_WINDOW := IceHero.ICE_WINDOW
const SLOW_TIME := IceHero.SLOW_TIME
const SLOW_FACTOR := FighterStats.SLOW_FACTOR

const STEALTH_TIME := DevilHero.STEALTH_TIME
const DEVIL_START := DevilHero.DEVIL_START
const DEVIL_RUN := DevilHero.DEVIL_RUN
const DEVIL_WIDTH := DevilHero.DEVIL_WIDTH
const DEVIL_CORE := DevilHero.DEVIL_CORE
const VORTEX_COST := DevilHero.VORTEX_COST
const VORTEX_RADIUS := DevilHero.VORTEX_RADIUS
const VORTEX_DURATION := DevilHero.VORTEX_DURATION
const VORTEX_CD := DevilHero.VORTEX_CD
const VORTEX_EDGE := DevilHero.VORTEX_EDGE
const VORTEX_EXTINCTION := DevilHero.VORTEX_EXTINCTION
const VORTEX_DENSE := DevilHero.VORTEX_DENSE
const VORTEX_SIGHT := DevilHero.VORTEX_SIGHT
const VORTEX_LANDING_SIGHT := DevilHero.VORTEX_LANDING_SIGHT

const MAX_ELEVATION := Fighter.MAX_ELEVATION
const ICE_RANGE := 3.0
const GRAVITY := 27.8
const KO_TIME := 1.36
const THROW_RANGE := 2.18
const CHARGE_TIME := FighterStats.BASE_CHARGE_TIME

# Input button bitflags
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
# Held grab preference, separate from the low 16 bits of action/aim tags.
const NO_GRAB := 1 << 16
const MANUAL_GRAB := 1 << 17
const THROW_DOT := 0.65

# Legacy convenience tables (single truth lives in HeroRegistry; use hero(id) for new code)
const SKILL_NAMES := ["弹力震波", "魔影裂隙", "火箭重拳", "冰霜锥", "毒雾", "心动牵引"]
const SKILL_HINTS := ["震飞周围敌人", "隐身 %d 秒，伤到对手会现身" % STEALTH_TIME, "受击可反击，冻结时不能使用", "点按减速，长按蓄力冻结", "留下持续伤害的毒圈", "拉近前方敌人，降低自身百分比"]
const SKILL_CD := [4.2, 3.8, 4.6, 5.6, 5.4, 5.2]
const SKILL_RANGES := [4.5, 5.6, 6.6, ICE_BEAM_RANGE, 3.65, 5.8]
const SKILL_ANGLES := [180.0, rad_to_deg(atan(DEVIL_WIDTH / 5.6)), 48.0,
	rad_to_deg(atan((ICE_TIP - ICE_BASE) / ICE_BEAM_RANGE)), 180.0, 44.0]
const FIST_RANGE := [6.225, 5.91, 6.735, 7.155, 6.465, 6.06]
const FIST_ANGLE := [56.0, 61.0, 52.0, 47.0, 73.0, 66.0]
const FIST_TIME := [0.176, 0.14, 0.236, 0.218, 0.201, 0.158]
const FIST_DAMAGE := [15, 12, 21, 15, 14, 13]
const RUN_SPEED := [8.8, 9.8, 8.0, 8.45, 8.25, 9.25]
const CAST_LENGTH := [0.54, 22.0 / 60.0, 0.50, 0.58, 0.34, 0.39]
const CAST_DELAY := [16.0 / 60.0, DEVIL_START, 17.0 / 60.0, ICE_CHARGE_MIN, 10.0 / 60.0, 13.0 / 60.0]

const ASSIST_DISTANCE := [1.05, 0.78, 0.95]
const JAB_PLANT := 4.0 / 9.0
const DROP_COUNT := 6
const MAX_BOMBS := 96
const OUTER_ROUTES := [
	[Vector2(-14.0, -2.3), Vector2(-13.2, -4.6), Vector2(-14.7, 3.2)],
	[Vector2(14.0, 0.0), Vector2(14.0, 4.5), Vector2(14.0, -4.5)],
	[Vector2(0.0, -16.85), Vector2(-11.0, 12.7), Vector2(7.0, 10.5)],
]
const HEAVY_BONUS := 0.56
const REACH := [6.225, 6.225 + HEAVY_BONUS, 7.50]
const HALF_ANGLE := [56.0, 56.0 + 14.0, 84.0]
const HEIGHT_LIMIT := [2.45, 2.85, 3.20]
const PICKUP_RADIUS := 1.95
const PAD_RADIUS := 1.65
const BLAST_RADIUS := 3.8
const BLAST_DAMAGE := 55
const BLAST_FORCE := 22.0
const HIGH_THROW := 7.0
const BOMB_FLIGHT := Bomb.HIGH_TIME
const BOMB_FUSE := Bomb.FUSE
const BOMB_RADIUS := Bomb.RADIUS
const BOMB_BAT_DISTANCE := [3.60, 4.80, 5.60]
const BOMB_CONTACT := 0.92

# Item kinds
const BOMB := Effects.Catalog.Item.BOMB
const BOLT := Effects.Catalog.Item.BOLT
const PARALYSIS_TIME := 0.50
const HEART := Effects.Catalog.Item.HEART
const HAMMER := Effects.Catalog.Item.HAMMER
const HAMMER_TIME := 8.0
const HAMMER_REFRESH := 2.0

# Effect cues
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

signal effect(kind: int, at: Vector3, who: int, value: int, victim: int)


class Contact:
	var id := -1
	var at := Vector3.ZERO
	var facing := Vector3.FORWARD
	var source := Vector3.ZERO
	var time := 0.0
	var dir := Vector3.ZERO
	var frozen := false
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
	var origin: Vector3
	var axis: Vector3
	var airborne: bool
	var positions := PackedVector3Array()
	var eligible := 0
	var charge: float
	var clock: float


class Drop:
	var route := -1
	var kind: int
	var p: Vector3
	var delay := 0.0
	var life := 0.0
	var swapped_by := -1


var ruleset := Ruleset.classic()
var phase: int:
	get:
		if not active:
			return Phase.LOBBY
		if winner >= 0:
			return Phase.VICTORY if sweep_left <= 0.0 else Phase.SWEEP_REPLAY
		if draft_left > 0.0:
			return Phase.AUGMENT_DRAFT
		if sweep_left > SWEEP_BANNER:
			return Phase.SWEEP_REPLAY
		if countdown > 0.0:
			return Phase.COUNTDOWN
		return Phase.FIGHT
var draft_left: float = 0.0
var draft_tier: int = 0
var active_mask: int = 0
var arena_id: int = 0
var player_count: int = MAX_SEATS:
	set(value):
		player_count = clampi(value, 2, MAX_SEATS)
var players: Array[Fighter] = []
var drops: Array[Drop] = []
var bombs: Array[Bomb] = []
var clouds: Array[Zone] = []
var clock := DURATION
var countdown := 2.4
var winner := -1
var winning_victim := -1
var winning_origin := Vector3.ZERO
var winning_path := PackedVector3Array()
var sweep: Sweep = null
var sweep_owner := -1
var sweep_left := 0.0
var rng := RandomNumberGenerator.new()
var active := false
var combat: Combat
var effects := Effects.new()


func _init() -> void:
	combat = Combat.new(self)


static func hero_count() -> int:
	return HeroRegistry.count()


static func hero(hero_id: int) -> HeroDef:
	return HeroRegistry.get_hero(hero_id)


static func sweep_duration_for(n: int) -> float:
	return SWEEP_LENGTH + SWEEP_STEP * (n - 1)


static func advance_sweep(left: float, dt: float, n: int) -> float:
	if left > SWEEP_BANNER:
		var rate := (SWEEP_DURATION - SWEEP_BANNER) / sweep_duration_for(n)
		var remaining := (left - SWEEP_BANNER) / rate - dt
		return SWEEP_BANNER + minf(remaining, remaining * rate)
	return maxf(0.0, left - dt)


func sync_phase() -> void:
	pass


func emit_cue(kind: int, at: Vector3, who: int, value: int, victim: int = -1) -> void:
	effect.emit(kind, at, who, value, victim)


func active_count() -> int:
	var n := 0
	for i in MAX_SEATS:
		if i < players.size() and players[i].active:
			n += 1
	return maxi(2, n) if active else player_count


func reset(my_slot: int) -> void:
	rng.randomize()
	players.clear()
	drops.clear()
	bombs.clear()
	clouds.clear()
	clock = ruleset.match_duration
	countdown = 1.3
	draft_left = 0.0
	winner = -1
	winning_victim = -1
	winning_path.clear()
	sweep = null
	sweep_owner = -1
	sweep_left = 0.0
	arena_id = 0
	active_mask = (1 << player_count) - 1
	active = true
	for i in MAX_SEATS:
		var f := Fighter.new()
		f.id = i
		f.active = i < player_count
		f.human = f.active and i == my_slot
		f.recompute_stats()
		players.append(f)
		if f.active:
			_spawn(f, (i - my_slot) * TAU / player_count)
			f.shield = 0.0
	var kinds := [0, 1, 2, 3, rng.randi_range(0, 3), rng.randi_range(0, 3)]
	kinds.shuffle()
	for i in DROP_COUNT:
		var drop := Drop.new()
		if i < OUTER_ROUTES.size():
			drop.route = i
		drops.append(drop)
		_scatter(drop, true)
		drop.kind = kinds[i]
	sync_phase()


func reset_arena(mask: int, initial_scores: PackedInt32Array, skins_in: PackedByteArray,
		human_mask: int, loadouts: Array, round_rules: Ruleset, arena_idx: int = 0,
		seed_val: int = 0) -> void:
	if seed_val != 0:
		rng.seed = seed_val
	else:
		rng.randomize()
	ruleset = round_rules.duplicate_ruleset()
	arena_id = arena_idx
	active_mask = mask
	players.clear()
	drops.clear()
	bombs.clear()
	clouds.clear()
	clock = ruleset.match_duration
	countdown = 1.3
	draft_left = 0.0
	winner = -1
	winning_victim = -1
	winning_path.clear()
	sweep = null
	sweep_owner = -1
	sweep_left = 0.0
	active = true
	var seats_active: Array[int] = []
	for i in MAX_SEATS:
		if mask & (1 << i):
			seats_active.append(i)
	var seat_total := maxi(1, seats_active.size())
	for i in MAX_SEATS:
		var f := Fighter.new()
		f.id = i
		f.active = bool(mask & (1 << i))
		f.human = f.active and bool(human_mask & (1 << i))
		if i < skins_in.size():
			f.skin = skins_in[i]
		if i < loadouts.size() and loadouts[i] != null:
			f.augments.set_picked(loadouts[i].picked)
		f.recompute_stats()
		f.reset_augment_runtime()
		if i < initial_scores.size():
			f.score = initial_scores[i]
		players.append(f)
	for idx in seats_active.size():
		var f := players[seats_active[idx]]
		_spawn(f, idx * TAU / float(seat_total))
		f.shield = 0.0
	var kinds := [0, 1, 2, 3, rng.randi_range(0, 3), rng.randi_range(0, 3)]
	kinds.shuffle()
	for i in DROP_COUNT:
		var drop := Drop.new()
		if i < OUTER_ROUTES.size():
			drop.route = i
		drops.append(drop)
		_scatter(drop, true)
		drop.kind = kinds[i]
	sync_phase()


func begin_augment_draft(tier: int = -1) -> void:
	if not ruleset.augments_enabled or not active or winner >= 0:
		return
	draft_tier = tier
	draft_left = ruleset.draft_seconds
	DraftEngine.start_draft(players, tier, ruleset.draft_choices, ruleset.max_rerolls, rng)
	for f in players:
		if f.active:
			cancel_inputs(f)
	sync_phase()


func pick_augment(slot: int, augment_id: int) -> bool:
	if phase != Phase.AUGMENT_DRAFT or slot < 0 or slot >= players.size():
		return false
	var ok := DraftEngine.pick(players[slot], augment_id)
	if ok and DraftEngine.all_confirmed(players):
		draft_left = 0.0
		sync_phase()
	return ok


func reroll_augment(slot: int) -> bool:
	if phase != Phase.AUGMENT_DRAFT or slot < 0 or slot >= players.size():
		return false
	return DraftEngine.reroll(players[slot], draft_tier, ruleset.draft_choices, rng)


func set_skin(slot: int, skin: int) -> void:
	if slot < 0 or slot >= players.size() or not HeroRegistry.valid_id(skin):
		return
	var f := players[slot]
	if skin != f.skin:
		f.hero().reset_hero_state(f)
		f.skill_buffer = 0.0
		f.skill_aim = Vector3.ZERO
	if skin != f.skin and (f.cast > 0.0 or f.fist > 0.0):
		cancel_rift(f)
		f.cancel_cast()
		f.punch_pending = false
		f.fist = 0.0
		f.lunge_pending = false
		f.lunge = 0.0
	f.skin = skin
	if f.fist <= 0.0 and not f.punch_pending:
		f.strike_bomb = false
		f.strike_kick = false
		f.strike_kind = 0
		f.strike_delay = 0.0
		f.strike_reach = f.stats.fist_range
		f.strike_angle = f.stats.fist_angle


# --- Geometry & orientation utilities ---

static func level(p: Vector3) -> float:
	return Terrain.height_at(p.x, p.z)


static func flat(p: Vector3) -> Vector3:
	return Vector3(p.x, 0.0, p.z)


static func elevation(ray: Vector3) -> float:
	return clampf(atan2(ray.y, flat(ray).length()), -MAX_ELEVATION, MAX_ELEVATION)


static func tilted(heading: Vector3, pitch: float) -> Vector3:
	return heading * cos(pitch) + Vector3.UP * sin(pitch)


static func attack_axis(f: Fighter) -> Vector3:
	return f.attack_axis()


static func skill_axis(f: Fighter) -> Vector3:
	return f.attack_axis() if f.hero().uses_3d_skill_axis else f.facing


static func clear_line_between(a: Vector3, b: Vector3) -> bool:
	if Cover.blocked(a, b):
		return false
	for ratio in [0.25, 0.5, 0.75]:
		var p := a.lerp(b, ratio)
		if flat(p).length_squared() <= Terrain.RADIUS * Terrain.RADIUS and level(p) > p.y:
			return false
	return true


func clear_line(a: Vector3, b: Vector3) -> bool:
	return clear_line_between(a, b)


# --- Hero & combat stat queries ---

static func reach_for(skin: int, kind: int) -> float:
	if kind == 2:
		return REACH[2]
	return HeroRegistry.get_hero(skin).fist_range + (HEAVY_BONUS if kind == 1 else 0.0)


static func reach_for_fighter(f: Fighter, kind: int) -> float:
	if kind == 2:
		return REACH[2]
	return f.stats.fist_range + (HEAVY_BONUS if kind == 1 else 0.0)


static func angle_for(skin: int, kind: int) -> float:
	if kind == 2:
		return HALF_ANGLE[2]
	return HeroRegistry.get_hero(skin).fist_angle + (14.0 if kind == 1 else 0.0)


static func angle_for_fighter(f: Fighter, kind: int) -> float:
	if kind == 2:
		return HALF_ANGLE[2]
	return f.stats.fist_angle + (14.0 if kind == 1 else 0.0)


static func special_length(at: Vector3, facing: Vector3, skin: int) -> float:
	return HeroRegistry.get_hero(skin).special_length(at, facing)


static func cone_radius(skin: int, along: float, core: bool = false) -> float:
	return HeroRegistry.get_hero(skin).cone_radius(along, core)


static func ice_duration(held: float) -> float:
	return IceHero.duration_for(held)


static func ice_lane_length(start: Vector3, axis: Vector3, radial: Vector3) -> float:
	return IceHero.lane_length(start, axis, radial)


static func in_frost_fan(f: Fighter, g: Fighter, sample: IceSnapshot = null) -> bool:
	return IceHero.in_frost_fan(f, g, sample, clear_line_between)


static func devil_destination(origin: Vector3, axis: Vector3, reach: float = -1.0) -> Vector3:
	if reach < 0.0:
		reach = special_length(origin, axis, HeroRegistry.Id.DEVIL)
	return Cover.rift_exit(origin + axis * reach)


static func devil_running(f: Fighter) -> bool:
	return DevilHero.is_rift_running(f)


static func vortex_ready(f: Fighter) -> bool:
	return DevilHero.is_vortex_ready(f)


static func vortex_dash(f: Fighter) -> bool:
	return DevilHero.is_vortex_dash(f)


static func in_vortex(owner: Fighter, p: Vector3) -> bool:
	return DevilHero.in_vortex(owner, p)


static func pull_progress(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return u * u * u * u * (5.0 - 4.0 * u)


static func attack_type(f: Fighter) -> int:
	if f.hammer > 0.0:
		return 2
	return 1 if f.power >= 0.54 or f.dash > 0.0 or f.dash_followup > 0.0 else 0


static func vertical_limit(_f: Fighter, kind: int) -> float:
	return HEIGHT_LIMIT[kind]


static func contact_radius(kind: int) -> float:
	return HAMMER_RADIUS if kind == 2 else (HEAVY_RADIUS if kind == 1 else CONTACT_RADIUS)


static func invulnerable(f: Fighter) -> bool:
	return not f.active or f.dead > 0.0 or f.shield > 0.0 or f.dash > 0.025 or f.hitstop > 0.0


static func hard_controlled(f: Fighter) -> bool:
	# Preserve the existing action lock without classifying self-recovery as enemy CC.
	return f.dive_recovery > 0.0 or (Controls.active_mask(f) & Controls.Rules.HARD) != 0


static func armored(f: Fighter) -> bool:
	return f.is_armored()


static func can_turn(f: Fighter) -> bool:
	return f.ledge == 0 and f.fist <= 0.103 and f.cast <= 0.063 and f.hitstop <= 0.0 and not hard_controlled(f)


static func follows_target(f: Fighter) -> bool:
	if f.fist > 0.103:
		return f.strike_angle > 0.0
	return not f.charging and f.dash <= 0.0 and f.dash_followup <= 0.0


static func punch_delay(f: Fighter) -> float:
	var heavy := smoothstep(0.12, 1.0, f.power) > 0.36
	var base: float
	if f.dash > 0.0 or f.dash_followup > 0.0:
		base = (12.0 if heavy else 8.0) / 60.0
	else:
		base = (16.0 if attack_type(f) == 2 or heavy else 9.0) / 60.0
	return maxf(2.0 / 60.0, base / maxf(0.1, f.stats.punch_speed_scale))


static func punch_pose(f: Fighter, elapsed: float = 0.0) -> Vector2:
	if f.fist <= 0.0:
		return Vector2.ZERO
	var left := f.fist - (elapsed if f.hitstop <= 0.0 else 0.0)
	if f.punch_pending and f.strike_delay > 0.0:
		var u := clampf(1.0 - (left - RETURN_TIME) / f.strike_delay, 0.0, 1.0)
		if f.strike_kind == 0 and f.strike_angle > 0.0:
			var pull := smoothstep(0.0, JAB_PLANT, u) * (1.0 - smoothstep(JAB_PLANT, 0.80, u))
			return Vector2(smoothstep(JAB_PLANT, 1.0, u), pull)
		var draw := smoothstep(0.0, 0.29, u) * (1.0 - smoothstep(0.29, 0.78, u))
		return Vector2(smoothstep(0.21, 1.0, u), draw)
	var duration := 0.103 if f.strike_kind == 0 else 0.133
	return Vector2(1.0 - smoothstep(0.0, duration, RETURN_TIME - left), 0.0)


# --- Visibility & targeting ---

static func _limited_sight(f: Fighter, roster: Array) -> bool:
	if f.skin == HeroRegistry.Id.DEVIL or f.dead > 0.0:
		return false
	for owner: Fighter in roster:
		if owner.active and in_vortex(owner, f.p):
			return true
	return false


func blinded(f: Fighter) -> bool:
	return _limited_sight(f, players)


static func _sand_depth(f: Fighter, p: Vector3, roster: Array) -> float:
	if f.skin == HeroRegistry.Id.DEVIL:
		return 0.0
	var fraction := 0.0
	for owner: Fighter in roster:
		if not owner.active or owner.vortex_left <= 0.0:
			continue
		fraction += DevilHero.sand_fraction(f.p, p, owner.vortex_center)
		# Even overlapping storms cannot hide someone within melee range.
		if fraction >= 1.0:
			return f.p.distance_to(p)
	return fraction * f.p.distance_to(p) if fraction > 0.0 else 0.0


func sand_depth(f: Fighter, p: Vector3) -> float:
	return _sand_depth(f, p, players)


static func sand_opacity(depth: float) -> float:
	# Extinction applies from the very first grain. Fade the last bit of
	# contrast smoothly before gameplay hides the target completely.
	return 1.0 - exp(-VORTEX_EXTINCTION * depth) * (1.0 - smoothstep(VORTEX_DENSE, VORTEX_SIGHT, depth))


static func _can_see(f: Fighter, p: Vector3, roster: Array) -> bool:
	# The landing area is a terrain-only rendering aid, never a way to spot
	# opponents from above. Bots and aim previews use the same cutoff.
	return _sand_depth(f, p, roster) < VORTEX_SIGHT


func visible_to(f: Fighter, p: Vector3) -> bool:
	return _can_see(f, p, players)


func nearest_enemy(f: Fighter, max_dist: float, facing_bias: float) -> int:
	return BotAI.nearest(self, f, max_dist, facing_bias)


static func in_sector(f: Fighter, g: Fighter, kind: int, facing: Vector3) -> bool:
	if not f.active or f == g or invulnerable(g):
		return false
	var delta := g.p - f.p
	var reach := reach_for_fighter(f, kind)
	if delta.length_squared() > reach * reach:
		return false
	var right := facing.cross(Vector3.UP).normalized()
	var up := right.cross(facing)
	if absf(delta.dot(up)) > vertical_limit(f, kind):
		return false
	var across := Vector2(delta.dot(right), delta.dot(facing))
	if across.length_squared() > 0.0001 and across.normalized().y < cos(deg_to_rad(angle_for_fighter(f, kind))):
		return false
	return clear_line_between(f.p + Vector3.UP, g.p + Vector3.UP)


static func strike_target(f: Fighter, kind: int, facing: Vector3, roster: Array, preferred: int = -1, contact: bool = false) -> Fighter:
	var best: Fighter
	var cost := INF
	for g: Fighter in roster:
		if not in_sector(f, g, kind, facing):
			continue
		if not contact and (g.stealth > 0.0 or not _can_see(f, g.p, roster)):
			continue
		var delta := g.p - f.p
		var depth := delta.dot(facing)
		var radius := contact_radius(kind)
		if depth <= 0.0 or (delta - facing * depth).length_squared() > radius * radius:
			continue
		var score := facing.angle_to(delta) + 0.012 * depth - (0.02 if g.id == preferred else 0.0)
		if score < cost:
			cost = score
			best = g
	return best


static func straight_offset(f: Fighter, kind: int, facing: Vector3, roster: Array, contact: bool = false) -> Vector3:
	var distance := reach_for_fighter(f, kind)
	var radius := contact_radius(kind)
	for g: Fighter in roster:
		if g == f or invulnerable(g):
			continue
		if not contact and (g.stealth > 0.0 or not _can_see(f, g.p, roster)):
			continue
		var delta := g.p - f.p
		var depth := delta.dot(facing)
		if depth <= 0.0 or depth >= distance or (delta - facing * depth).length_squared() > radius * radius:
			continue
		if clear_line_between(f.p + Vector3.UP, g.p + Vector3.UP):
			distance = depth
	return facing * distance


func first_bomb(f: Fighter, path: Vector3, lead: float = 0.0, contact: bool = false) -> Bomb:
	if bombs.is_empty() or path.is_zero_approx():
		return null
	var first: Bomb
	var origin := f.p + Vector3.UP
	var axis := path.normalized()
	var nearest := path.length() + 0.0001
	var planar := flat(path)
	for b in bombs:
		var age := b.age + lead
		if age >= BOMB_FUSE - 0.00001 or (b.owner == f.id and age - b.thrown_at < 0.12) or age - b.reflected_at < 0.065:
			continue
		var pos := b.position(lead)
		if not contact and (not visible_to(f, b.position()) or not visible_to(f, pos)):
			continue
		var delta := pos - origin
		var depth := delta.dot(axis)
		if depth < -BOMB_RADIUS or depth >= nearest or delta.dot(planar) > planar.length_squared() + 0.0001:
			continue
		if (delta - axis * maxf(0.0, depth)).length_squared() > BOMB_CONTACT * BOMB_CONTACT:
			continue
		if clear_line_between(origin, pos):
			nearest = depth
			first = b
	return first


static func skill_contains(f: Fighter, g: Fighter, preview_axis: Vector3 = Vector3.ZERO, sample: IceSnapshot = null) -> bool:
	return f.hero().skill_contains(f, g, preview_axis, sample, clear_line_between)


static func preview_hits(f: Fighter, g: Fighter, axis: Vector3) -> bool:
	return f.hero().preview_hits(f, g, axis, clear_line_between, invulnerable)


# --- Location skills & ice helpers ---

func ice_snapshot(f: Fighter) -> IceSnapshot:
	var sample := IceSnapshot.new()
	sample.origin = f.p
	sample.axis = skill_axis(f)
	sample.charge = f.ice_charge
	sample.airborne = not f.grounded
	sample.clock = clock
	for g in players:
		sample.positions.append(g.p)
		if not invulnerable(g):
			sample.eligible |= 1 << g.id
	return sample


static func can_ice_step(f: Fighter) -> bool:
	return f.ice_steps > 0 and f.active and f.dead <= 0.0 and not f.cast_pending \
		and f.carrying < 0 and f.carried_by < 0 and not f.diving and f.dive_windup <= 0.0 and can_turn(f)


static func step_floor(point: Vector3, upper: bool) -> Vector3:
	if not point.is_finite() or not Cover.on_island(point):
		return Vector3.INF
	var at := Vector3(point.x, level(point), point.z)
	if upper:
		at.y = Cover.floor_at(at, INF)
	if Cover.occupied(at) or Cover.rift_exit(at).y > at.y + 0.01:
		return Vector3.INF
	return at


func ice_step(id: int, point: Vector3, upper: bool) -> bool:
	if not active or id < 0 or id >= MAX_SEATS or not players[id].active or winner >= 0 or countdown > 0.0 or sweep_left > SWEEP_BANNER or draft_left > 0.0:
		return false
	var f := players[id]
	if not can_ice_step(f):
		return false
	var dest := step_floor(point, upper)
	if dest == Vector3.INF:
		return false
	emit_cue(ICE_FORM, f.p + Vector3.UP, id, 0, id)
	f.p = dest
	f.previous_p = dest
	f.v = Vector3.ZERO
	f.dash = 0.0
	f.recoil_velocity = Vector3.ZERO
	f.restore_footing()
	f.ice_steps -= 1
	f.blink_serial = (f.blink_serial + 1) & 255
	f.skill_buffer = 0.0
	effects.record(Effect.BLINK, &"ice", id, id)
	emit_cue(ICE_FORM, dest + Vector3.UP, id, 0, id)
	return true


static func can_place_vortex(f: Fighter) -> bool:
	return vortex_ready(f) and f.active and f.dead <= 0.0 and f.carrying < 0 and f.carried_by < 0 \
		and not f.diving and f.dive_windup <= 0.0 and not f.rift_record and can_turn(f)


func place_vortex(id: int, point: Vector3) -> bool:
	if not active or id < 0 or id >= MAX_SEATS or not players[id].active or winner >= 0 or countdown > 0.0 or sweep_left > SWEEP_BANNER or draft_left > 0.0:
		return false
	var f := players[id]
	if not can_place_vortex(f) or not point.is_finite() or flat(point).length() > Terrain.RADIUS + 0.00001:
		return false
	f.vortex_center = Vector3(point.x, level(point), point.z)
	f.vortex_left = VORTEX_DURATION
	effects.record(Effect.VORTEX, &"devil", id, -1)
	f.vortex_cycle = true
	f.devil_energy = 0
	f.stealth = 0.0
	f.shadow_rift = false
	f.skill_buffer = 0.0
	f.skill_aim = Vector3.ZERO
	f.skill_cd = 0.0
	return true


func nearby_ice(f: Fighter, preview: bool = false) -> Fighter:
	var best := ICE_RANGE * (f.stats.throw_range / FighterStats.BASE_THROW_RANGE) + 0.001
	var closest: Fighter
	if not f.active or f.frozen > 0.0 or f.dead > 0.0 or f.carrying >= 0 or Cover.occupied(lift_at(f), 0.22):
		return null
	for ice in players:
		if ice.frozen <= 0.0 or ice.carried_by >= 0 or ice.ice_flight > 0.0 or invulnerable(ice):
			continue
		if preview and (ice.stealth > 0.0 or not visible_to(f, ice.p)):
			continue
		var offset := flat(ice.p - f.p)
		if offset.length() >= best or absf(ice.p.y - f.p.y) > 1.7 or f.facing.dot(offset.normalized()) < THROW_DOT:
			continue
		if not Cover.blocked(f.p + Vector3.UP, ice.p + Vector3.UP):
			best = offset.length()
			closest = ice
	return closest


static func lift_at(f: Fighter) -> Vector3:
	return f.p + Vector3.UP * 1.90 + f.facing * 0.16


static func ice_velocity(dir: Vector3) -> Vector3:
	return dir * 17.5 + Vector3.UP * 0.7


# --- Sweeps, reactions & KOs ---

static func set_reaction(f: Fighter, skin: int = -1, direction: Vector3 = Vector3.ZERO) -> void:
	f.reaction_skin = skin
	f.reaction_dir = direction


static func cancel_rift(f: Fighter) -> void:
	if f.rift_record:
		f.p = Cover.rift_exit(f.p)
		f.rift_record = null


static func start_sweep_record(f: Fighter) -> Sweep:
	var record := Sweep.new()
	record.caster = f.id
	record.skin = f.skin
	record.origin = f.p
	record.facing = skill_axis(f)
	record.airborne = not f.grounded or (f.skin == HeroRegistry.Id.RAGE and f.rocket_airborne)
	record.hand = f.hand
	record.power = f.power
	return record


static func make_contact(g: Fighter, source: Vector3, time: float, dir: Vector3, preserves_ice: bool = false) -> Contact:
	var hit := Contact.new()
	hit.id = g.id
	hit.at = g.p
	hit.facing = g.facing
	hit.source = source
	hit.time = time
	hit.dir = dir
	hit.armored = armored(g)
	if preserves_ice and g.frozen > 0.0:
		hit.stuck_in_ice = true
		hit.ice_cracked = g.ice_cracked
		hit.ice_dir = g.reaction_dir if g.reaction_skin == HeroRegistry.Id.ICE else g.impact_dir
	return hit


func finish_skill_result(f: Fighter, record: Sweep = null) -> void:
	if record:
		f.cast_hits = record.hits.size()
	if ruleset.sweep_enabled and f.cast_hits == active_count() - 1:
		sweep = record
		sweep_owner = f.id
		sweep_left = SWEEP_DURATION
		sync_phase()
	emit_cue(SKILL_RESULT, f.p + Vector3.UP, f.id, f.cast_hits)


static func credit_hit(f: Fighter, g: Fighter) -> void:
	g.attacker = f.id
	g.last_hit = 4.0
	g.hit_origin = f.p
	g.hit_path = PackedVector3Array([g.p])


func _save_finish(f: Fighter, g: Fighter) -> void:
	winning_origin = g.hit_origin if not g.hit_path.is_empty() else f.p
	if g.hit_path.is_empty() or g.hit_path[-1] != g.p:
		g.hit_path.append(g.p)
	var count := mini(REPLAY_POINTS, g.hit_path.size())
	winning_path.resize(count)
	for i in count:
		winning_path[i] = g.hit_path[roundi(float(i) * (g.hit_path.size() - 1) / maxi(1, count - 1))]


func knock_out(g: Fighter, finisher: bool = false) -> void:
	if winner >= 0 or not g.active or g.dead > 0.0:
		return
	g.ice_steps = 0
	if g.held == BOMB:
		_drop_bomb(g)
	combat.interrupt(g, true, &"knockout", g.attacker)
	g.cancel_charge()
	g.stun = 0.0
	g.wall_stun = 0.0
	g.bleeding = 0.0
	g.reset_hunt()
	for attacker in players:
		attacker.hunt_damage[g.id] = 0
	g.dive_recovery = 0.0
	g.poisoned = 0.0
	g.slowed = 0.0
	g.stealth = 0.0
	g.paralysis = 0.0
	g.bolt = 0.0
	g.ko_start = g.p
	g.ko_dir = flat(g.v).normalized()
	if g.ko_dir.is_zero_approx():
		g.ko_dir = flat(g.p).normalized() if flat(g.p).length() > 0.01 else -g.facing
	g.hp = 0
	g.dead = KO_TIME
	var killer := g.attacker if g.last_hit > 0.0 and g.attacker >= 0 and players[g.attacker].active else -1
	if killer >= 0:
		players[killer].score += 1
		combat.fire_ko_hooks(players[killer], g)
		if players[killer].score >= ruleset.target_score:
			winner = killer
			if ruleset.victory_replay_enabled:
				winning_victim = g.id
				_save_finish(players[killer], g)
			else:
				winning_victim = -1
				winning_path.clear()
			sync_phase()
	if finisher:
		effects.record(Effect.EXECUTE, &"rage", killer, g.id)
	emit_cue(KNOCKOUT, g.p + Vector3.UP * 0.8, g.id, killer, g.id if finisher else -1)
	if killer >= 0:
		var score := players[killer].score
		if score == 1:
			for other in players:
				if other.active and other.id != killer and other.score > 0:
					return
		if score == 1 or score == ruleset.target_score - 1 or score == ruleset.target_score:
			emit_cue(MILESTONE, g.p, killer, score)


# --- Input & special casts ---

static func cancel_inputs(f: Fighter) -> void:
	if f.skin == HeroRegistry.Id.ICE and f.cast_pending:
		f.cancel_cast()
	f.clear_buffers()
	f.cancel_charge()


func control(id: int, dir: Vector3, buttons: int, look: Vector3 = Vector3.ZERO, throw_range: float = 7.0) -> void:
	if not active or id < 0 or id >= MAX_SEATS or winner >= 0 or draft_left > 0.0:
		return
	var f := players[id]
	if not f.active or f.dead > 0.0:
		return
	if buttons & CANCEL:
		cancel_inputs(f)
		return
	f.grab_input = buttons & (NO_GRAB | MANUAL_GRAB)
	if buttons & UP and f.holding:
		f.holding = false
		f.release_buffered = f.charge_armed and f.charging and hard_controlled(f)
	if buttons & SKILL_UP:
		f.ice_held = false
	if look.length_squared() > 0.01:
		if not flat(look).is_zero_approx():
			f.aim = flat(look).normalized()
		elif f.aim.is_zero_approx():
			f.aim = f.facing
		f.aim_pitch = elevation(look)
	elif flat(dir).length_squared() > 0.01:
		f.aim = flat(dir).normalized()
		f.aim_pitch = 0.0
	if f.frozen > 0.0:
		f.clear_buffers()
		return
	if f.ledge != 0:
		f.desired = flat(dir).limit_length(1.0)
		if f.ledge == 1 and buttons & JUMP:
			f.wall_jump_pressed = true
			f.wall_jump_dir = f.desired
		return
	var h := f.hero()
	if buttons & SKILL and h.can_counter_cast(f) and f.skill_cd <= 0.0 and countdown <= 0.0 \
			and f.carrying < 0 and (hard_controlled(f) or f.hitstop > 0.0):
		_counter_cast(f)
		return
	if f.pull_left > 0.0 or f.paralysis > 0.0:
		f.clear_buffers()
		return
	if f.carrying >= 0:
		buttons &= THROW_BTN | JUMP
	f.desired = flat(dir).limit_length(1.0)
	f.throw_range = clampf(throw_range, 3.0, 13.0)
	if can_turn(f) or (f.punch_pending and f.strike_angle > 0.0):
		f.facing = f.aim
		f.attack_pitch = f.aim_pitch
	if countdown > 0.10 or hard_controlled(f):
		return
	if buttons & SKILL and f.skill_cd <= 0.15:
		f.skill_buffer = 0.22
		f.skill_aim = tilted(f.aim, f.aim_pitch) if h.buffers_skill_aim else Vector3.ZERO
		f.ice_held = f.skin == HeroRegistry.Id.ICE and not (buttons & SKILL_UP)
	if buttons & THROW_BTN and f.throw_cd <= 0.15:
		f.throw_buffer = 0.18
	if buttons & DIVE:
		f.dive_buffer = 0.14
	if buttons & USE:
		f.item_buffer = 0.18
	if buttons & JUMP:
		f.jump_buffer = 0.17
		f.wall_jump_pressed = true
		f.wall_jump_dir = f.desired
	if buttons & DASH and f.cooldown <= 0.16:
		f.dash_buffer = 0.19
		f.dash_steer = f.desired.normalized() if f.desired.length_squared() > 0.01 else f.aim
	if buttons & DOWN and not f.charge_armed:
		f.jab_buffer = maxf(0.20, f.recovery + 0.02) if f.fist > 0.0 and f.strike_kind == 0 else 0.20
		f.holding = not (buttons & UP)
		f.hold_time = 0.0
		f.charge_armed = false
	if countdown > 0.0 or f.hitstop > 0.0:
		return
	_immediate(f)


func _immediate(f: Fighter) -> void:
	if f.cast > 0.065 or f.dive_recovery > 0.0:
		return
	if f.item_buffer > 0.0 and f.held >= 0:
		f.item_buffer = 0.0
		_use_item(f)
	if f.dash_buffer > 0.0 and f.cooldown <= 0.0:
		f.wall_touch = 0.0
		f.kick_push = 0.0
		f.dash_buffer = 0.0
		f.cancel_dive()
		f.dash_dir = f.dash_steer
		f.recoil_velocity = Vector3.ZERO
		f.dash = 0.145
		f.punch_pending = false
		f.lunge_pending = false
		f.lunge = 0.0
		f.cooldown = f.stats.scaled_dash_cd()
		f.cast = 0.0
		f.fist = 0.0
		f.recovery = minf(f.recovery, 0.035)
		f.v.y = maxf(0.0, f.v.y)
		emit_cue(RUSH, f.p, f.id, 0)
		effects.record(Effect.DASH, &"dash", f.id, f.id)
		combat.fire_action_hooks(f, TraitHook.ActionKind.DASH)


func _counter_cast(f: Fighter) -> void:
	var before := Controls.active_mask(f)
	combat.interrupt(f, true, &"rage", f.id)
	f.stun = 0.0
	f.wall_stun = 0.0
	f.paralysis = 0.0
	f.dive_recovery = 0.0
	f.v = Vector3.ZERO
	if before != Controls.active_mask(f):
		effects.record(Effect.COUNTER_CLEANSE, &"rage", f.id, f.id)
	effects.record(Effect.COUNTER_CAST, &"rage", f.id, f.id)
	_special(f)


func _special(f: Fighter) -> void:
	var h := f.hero()
	f.wall_touch = 0.0
	f.kick_push = 0.0
	if h.on_special_press(self, f):
		return
	set_reaction(f)
	f.cancel_dive()
	f.lunge = 0.0
	f.dash = 0.0
	f.recoil_velocity = Vector3.ZERO
	f.dash_followup = 0.0
	f.lunge_pending = false
	f.punch_pending = false
	f.cast_length = h.cast_length
	f.cast = f.cast_length
	f.cast_hits = 0
	f.cast_mask = 0
	f.pierce_stopped = false
	f.travel = 0.0
	f.skill_buffer = 0.0
	f.recovery = 0.13
	f.jab_buffer = 0.0
	f.fist = 0.0
	f.shield = 0.0
	f.facing = f.aim if f.skill_aim == Vector3.ZERO else flat(f.skill_aim).normalized()
	f.attack_pitch = f.aim_pitch if f.skill_aim == Vector3.ZERO else elevation(f.skill_aim)
	f.skill_aim = Vector3.ZERO
	f.ice_charge = 0.0
	f.clear_ice_sights()
	h.on_cast_start(self, f)
	combat.fire_action_hooks(f, TraitHook.ActionKind.SKILL)
	f.cast_pending = h.cast_delay > 0.0
	if f.cast_pending:
		f.recovery = f.cast_length - 0.05
		if f.skin != HeroRegistry.Id.ICE:
			f.v.y = minf(f.v.y, 2.0)
		emit_cue(WINDUP, f.p + Vector3.UP, f.id, f.skin)
	else:
		h.on_cast_release(self, f, ICE_TIME, null)


# --- Movement, ledges & physics ---

static func steer_velocity(horizontal: Vector3, desired: Vector3, grounded: bool, dt: float) -> Vector3:
	var braking := desired.is_zero_approx()
	var reversing := horizontal.dot(desired) < 0.0
	var rate := (37.0 if braking else 25.0) if grounded else (19.0 if braking else 14.0)
	var limit := (158.0 if grounded else 78.0) * (1.47 if reversing or braking else 1.0)
	var change := (desired - horizontal) * (1.0 - exp(-rate * dt))
	var velocity := horizontal + change.limit_length(limit * dt)
	if not braking and not reversing:
		var floor_speed := minf(horizontal.length(), desired.length())
		if velocity.length_squared() < floor_speed * floor_speed:
			velocity = velocity.normalized() * lerpf(velocity.length(), floor_speed, 0.76)
	return desired if velocity.distance_squared_to(desired) < 0.0225 else velocity


static func _remaining(seconds: float, dt: float) -> float:
	return seconds - dt if seconds > dt + 0.00001 else 0.0


static func _build_charge(f: Fighter, dt: float) -> void:
	var window := maxf(0.01, (f.stats.charge_time - 0.135) / maxf(0.1, f.stats.charge_speed_scale))
	var limit := 0.135 + window
	f.hold_time = minf(limit, f.hold_time + dt)
	if f.hold_time >= 0.135:
		f.charging = true
		f.power = clampf((f.hold_time - 0.135) / window, 0.0, 1.0)


func _punch_input(f: Fighter, dt: float) -> void:
	if f.jab_buffer > 0.0 and f.recovery <= 0.0:
		f.cancel_charge(true)
		combat.strike(f)
		f.charge_armed = f.holding and f.stun <= 0.0
		return
	if not f.charge_armed:
		return
	if f.holding:
		_build_charge(f, dt)
		return
	if not f.release_buffered and (f.hold_time < 0.235 or f.recovery > 0.02):
		f.cancel_charge()
	elif f.recovery <= 0.02:
		f.charge_armed = false
		f.release_buffered = false
		combat.strike(f)


func _advance_control(f: Fighter, dt: float) -> void:
	f.ledge_lock = _remaining(f.ledge_lock, dt)
	f.kick_push = _remaining(f.kick_push, dt)
	f.stun = _remaining(f.stun, dt)
	f.wall_stun = _remaining(f.wall_stun, dt)
	f.bleeding = _remaining(f.bleeding, dt)
	if f.hunt > 0.0:
		f.hunt = _remaining(f.hunt, dt)
		if f.hunt <= 0.0:
			f.reset_hunt()
	f.paralysis = _remaining(f.paralysis, dt)
	f.slowed = _remaining(f.slowed, dt)
	if f.hitstop <= 0.0 or f.vortex_left > 0.0:
		f.skill_cd = _remaining(f.skill_cd, dt)
		if f.skill_cd <= 0.0 and f.ice_steps > 0:
			f.ice_steps = 0
	if f.stealth > 0.0:
		f.stealth = _remaining(f.stealth, dt)
		if f.stealth <= 0.0:
			f.stealth = 0.0
			f.skill_buffer = 0.0
			f.skill_aim = Vector3.ZERO
			f.skill_cd = f.stats.scaled_skill_cd()
	f.dive_recovery = _remaining(f.dive_recovery, dt)
	if f.stun <= 0.0:
		f.wall_armed = false
	if f.frozen > 0.0:
		if f.cast_pending:
			combat.interrupt(f, false, &"ice", f.attacker)
		if f.frozen <= dt + 0.00001:
			combat.break_ice(f)
		else:
			f.frozen -= dt
	if f.pull_left > 0.0:
		var before := 1.0 - f.pull_left / DEVIL_RUN
		f.pull_left = _remaining(f.pull_left, dt)
		var after := 1.0 - f.pull_left / DEVIL_RUN
		f.pull_step += pull_progress(after) - pull_progress(before)
	if f.reaction_skin >= 0 and f.reaction_left <= 0.0:
		set_reaction(f)


static func release_ledge(f: Fighter) -> void:
	f.ledge = 0
	f.ledge_lock = 0.30
	f.ledge_top = Vector3.ZERO
	f.ledge_start = Vector3.ZERO
	f.ledge_time = 0.0
	f.release_delay = 0.0
	f.release_blocked = false
	f.wall_jump_pressed = false
	f.wall_touch = 0.0
	f.jump_buffer = 0.0
	f.v = Vector3.ZERO


static func _wall_ready(f: Fighter) -> bool:
	return not f.grounded and f.v.y <= 0.0 and f.ledge_lock <= 0.0 and not hard_controlled(f) \
		and f.dash <= 0.0 and not f.diving and f.dive_windup <= 0.0 and f.carrying < 0 and f.carried_by < 0 \
		and f.ice_flight <= 0.0 and not f.rift_record and f.cast <= 0.0 and f.fist <= 0.0 \
		and not f.charge_armed and not f.punch_pending and f.hitstop <= 0.0 and f.pull_step <= 0.0


static func _outward(dir: Vector3, inward: Vector3) -> bool:
	return dir.length_squared() >= 0.04 and dir.normalized().dot(inward) <= -0.5


func _kick(f: Fighter, inward: Vector3, dir: Vector3) -> bool:
	if f.wall_kick_used or not Cover.kick_clear(f.p, inward):
		return false
	release_ledge(f)
	f.wall_kick_used = true
	f.wall_inward = inward
	f.kick_push = KICK_PUSH_TIME
	f.grace = 0.0
	f.recoil_velocity = Vector3.ZERO
	f.v = Vector3.UP * Cover.KICK_RISE + (dir.slide(inward) - inward) * Cover.KICK_SPEED
	effects.record(Effect.WALL_JUMP, &"wall_jump", f.id, f.id)
	emit_cue(STEP, f.p, f.id, f.jumps)
	return true


# Only a fresh press can use a wall. Air jumps still use the ordinary buffer.
func _try_wall_jump(f: Fighter) -> void:
	if not f.wall_jump_pressed:
		return
	f.wall_jump_pressed = false
	if f.wall_kick_used or not _wall_ready(f) or f.dive_buffer > 0.0:
		return
	var direction := f.wall_jump_dir if f.wall_jump_dir.length_squared() >= 0.04 else f.desired
	var inward := Cover.kick_wall(f.p, direction)
	if inward == Vector3.ZERO and f.wall_touch > 0.0:
		inward = f.wall_inward
	if _outward(f.wall_jump_dir, inward):
		_kick(f, inward, f.wall_jump_dir)
	elif _outward(f.desired, inward):
		_kick(f, inward, f.desired)


func _grab_ledge(f: Fighter) -> void:
	if not _wall_ready(f):
		f.wall_touch = 0.0
		return
	if not f.wall_kick_used:
		var inward := Cover.kick_wall(f.p, f.desired)
		if inward != Vector3.ZERO:
			f.wall_inward = inward
			f.wall_touch = WALL_WINDOW
	var manual := f.grab_input == MANUAL_GRAB
	if f.grab_input & NO_GRAB or f.hang_elapsed >= HANG_LIMIT or (not manual and f.desired.length_squared() < 0.04):
		return
	var grip := Cover.ledge_at(f.p, f.desired, manual)
	if not grip or f.v.dot(grip.inward) < -2.0:
		return
	var direction := f.desired
	f.clear_buffers()
	f.desired = direction
	f.facing = grip.inward
	f.attack_pitch = 0.0
	f.v = Vector3.ZERO
	f.recoil_velocity = Vector3.ZERO
	f.grace = 0.0
	f.jumps = mini(maxi(1, f.stats.max_jumps - 1), f.jumps)
	f.ledge = 1
	f.p = grip.hang
	f.ledge_start = grip.hang
	f.ledge_top = grip.top
	f.ledge_time = 0.0
	combat.fire_action_hooks(f, TraitHook.ActionKind.LEDGE_GRAB)


func _climb(f: Fighter, dt: float) -> void:
	if f.ledge == 1:
		var away := _outward(f.desired, f.facing)
		if f.desired.length_squared() < 0.04:
			f.release_blocked = false
		if f.wall_jump_pressed:
			f.wall_jump_pressed = false
			# A movement heartbeat may follow a press in the same server tick.
			if away or _outward(f.wall_jump_dir, f.facing):
				if _kick(f, f.facing, f.desired if away else f.wall_jump_dir):
					return
				f.release_blocked = true
			else:
				f.ledge = 2
				f.ledge_time = 0.0
		if f.ledge == 1:
			f.release_delay = f.release_delay + dt if away and not f.release_blocked else 0.0
			f.hang_elapsed = minf(HANG_LIMIT, f.hang_elapsed + dt)
			if f.release_delay + 0.00001 >= WALL_WINDOW or f.hang_elapsed + 0.00001 >= HANG_LIMIT:
				if f.hang_elapsed + 0.00001 >= HANG_LIMIT:
					f.hang_elapsed = HANG_LIMIT
				release_ledge(f)
				f.v = -f.facing * 2.0 + Vector3.DOWN * 2.0
			return
	elif f.ledge_time <= VAULT_CORRECTION + 0.00001 and _outward(f.desired, f.facing):
		if _kick(f, f.facing, f.desired):
			return
	f.ledge_time += dt
	var crest := f.ledge_top + Vector3.UP * Cover.LEDGE_CLEARANCE
	var rise := crest.y - f.ledge_start.y
	var lift := 0.08 + rise / 14.0
	var up := f.ledge_start + Vector3.UP * rise
	var next := f.ledge_start.lerp(up, smoothstep(0.0, lift, f.ledge_time))
	if f.ledge_time > lift:
		var across := smoothstep(lift, lift + 0.15, f.ledge_time)
		next = up.lerp(crest, across)
		next.y -= Cover.LEDGE_CLEARANCE * across * across
	f.v = (next - f.p) / dt
	f.p = next
	if f.ledge_time >= lift + 0.15:
		f.p = f.ledge_top
		release_ledge(f)
		f.restore_footing()


func _walk(f: Fighter, dt: float) -> void:
	if f.charge_armed and f.holding and hard_controlled(f):
		_build_charge(f, dt)
	if f.hitstop > 0.0:
		return
	if f.dive_windup > 0.0:
		f.dive_windup = maxf(0.0, f.dive_windup - dt)
		if f.dive_windup <= 0.0:
			f.v = -Vector3.UP * 23.0
	f.lunge = maxf(0.0, f.lunge - dt)
	f.dash_followup = maxf(0.0, f.dash_followup - dt)
	f.throw_cd = maxf(0.0, f.throw_cd - dt)
	f.cast = maxf(0.0, f.cast - dt)
	f.poisoned = maxf(0.0, f.poisoned - dt)
	if f.reaction_skin == HeroRegistry.Id.TOXIC and f.poisoned <= 0.0:
		set_reaction(f)
	f.combo_left = maxf(0.0, f.combo_left - dt)
	if f.combo_left <= 0.0:
		f.combo = 0
	f.skill_buffer = maxf(0.0, f.skill_buffer - dt)
	f.cooldown = maxf(0.0, f.cooldown - dt)
	f.shield = maxf(0.0, f.shield - dt)
	f.last_hit -= dt
	f.flash = maxf(0.0, f.flash - dt)
	f.recovery = maxf(0.0, f.recovery - dt)
	f.fist = maxf(0.0, f.fist - dt)
	f.hammer = maxf(0.0, f.hammer - dt)
	f.next_use = maxf(0.0, f.next_use - dt)
	if f.carried_by >= 0:
		return
	if f.ledge != 0:
		if not hard_controlled(f):
			_climb(f, dt)
			if f.kick_push <= 0.0:
				return
		else:
			release_ledge(f)
	if f.cast > 0.0 and f.charge_armed and f.holding and not hard_controlled(f):
		_build_charge(f, dt)
	var h := f.hero()
	if f.cast_pending and f.skin == HeroRegistry.Id.ICE:
		h.on_cast_tick(self, f, dt)
	elif f.cast_pending and f.cast_length - f.cast + 0.0001 >= h.cast_delay:
		f.cast_pending = false
		h.on_cast_release(self, f, ICE_TIME, null)
	if f.skin != HeroRegistry.Id.ICE and h.on_cast_tick(self, f, dt):
		return
	if can_turn(f):
		f.facing = f.aim
		f.attack_pitch = f.aim_pitch
	if f.dash > 0.0 and f.dash <= dt:
		f.dash_followup = 0.085
	f.dash = maxf(0.0, f.dash - dt)
	f.grace = maxf(0.0, f.grace - dt)
	var pulled := f.pull_left > 0.0 or f.pull_step > 0.0
	if pulled:
		f.v = f.pull_vector * f.pull_step / dt
		f.pull_step = 0.0
	elif f.frozen > 0.0:
		if f.ice_flight <= 0.0:
			f.v = flat(f.v).move_toward(Vector3.ZERO, dt * 7.2) + Vector3.UP * f.v.y
	elif f.cast > 0.065:
		f.v = h.cast_velocity(self, f, dt)
	elif (f.paralysis > 0.0 or f.wall_stun > 0.0) and f.stun <= 0.0:
		f.v = steer_velocity(flat(f.v), Vector3.ZERO, f.grounded, dt) + Vector3.UP * f.v.y
	elif not hard_controlled(f):
		_immediate(f)
		if f.throw_buffer > 0.0 and f.throw_cd <= 0.0 and f.fist <= 0.103:
			combat.throw_enemy(f)
		elif f.skill_buffer > 0.0 and f.skill_cd <= 0.0 and f.fist <= 0.103:
			_special(f)
			if f.skin == HeroRegistry.Id.ICE and f.cast_pending:
				h.on_cast_tick(self, f, dt)
		_try_wall_jump(f)
		f.wall_touch = _remaining(f.wall_touch, dt)
		if f.jump_buffer > 0.0 and f.jumps > 0 and f.cast <= 0.0:
			f.cancel_dive()
			f.v.y = f.stats.jump_impulse if f.jumps == f.stats.max_jumps else f.stats.air_jump_impulse
			f.jump_buffer = 0.0
			f.grounded = false
			f.grace = 0.0
			f.jumps -= 1
			effects.record(Effect.JUMP, &"jump", f.id, f.id)
			emit_cue(STEP, f.p, f.id, f.jumps)
			combat.fire_action_hooks(f, TraitHook.ActionKind.JUMP)
		var elev := f.p.y - Cover.floor_at(f.p, f.p.y + 0.02, 0.1)
		if f.cast <= 0.0 and not f.grounded and f.dive_buffer > 0.0 and elev >= 0.38 and not f.diving:
			f.cancel_charge()
			f.dive_buffer = 0.0
			f.jab_buffer = 0.0
			f.diving = true
			f.wall_touch = 0.0
			f.kick_push = 0.0
			f.dive_windup = DIVE_WINDUP
			f.dive_power = clampf(elev / 4.0, 0.0, 1.0)
			f.dash = 0.0
			f.dash_followup = 0.0
			f.lunge = 0.0
			f.cast = 0.0
			f.fist = 0.0
			f.punch_pending = false
			f.lunge_pending = false
			f.v = Vector3.ZERO
			f.recoil_velocity = Vector3.ZERO
			combat.fire_action_hooks(f, TraitHook.ActionKind.DIVE)
		if f.cast > 0.065:
			f.v = h.cast_velocity(self, f, dt)
		elif f.dive_windup > 0.0:
			f.v = Vector3.ZERO
		elif f.diving:
			var slide := flat(f.v).move_toward(f.desired * 5.0, 40.0 * dt)
			f.v = slide + Vector3.UP * f.v.y
		elif f.dash > 0.0:
			if f.desired.length_squared() > 0.01 and f.dash_dir.dot(f.desired) > -0.8:
				f.dash_dir = f.dash_dir.lerp(f.desired.normalized(), 0.24).normalized()
			f.v = f.dash_dir * f.stats.dash_speed + Vector3.UP * f.v.y
		else:
			var speed := f.stats.effective_run_speed(f.human, f.charging, f.slowed > 0.0, f.carrying >= 0, f.hp)
			var desired := f.desired * speed
			var horizontal := flat(f.v)
			if f.dash_followup > 0.0:
				horizontal = horizontal.limit_length(speed * 1.12)
			var velocity := horizontal.move_toward(desired, 42.0 * dt) if f.lunge > 0.06 else steer_velocity(horizontal, desired, f.grounded, dt)
			if f.kick_push > 0.0:
				velocity = velocity.slide(f.wall_inward) - f.wall_inward * Cover.KICK_SPEED
			f.v = velocity + Vector3.UP * f.v.y
		if not f.diving and f.cast <= 0.0:
			_punch_input(f, dt)
	f.jump_buffer -= dt
	f.jab_buffer -= dt
	f.dive_buffer -= dt
	f.throw_buffer -= dt
	f.item_buffer -= dt
	f.dash_buffer -= dt
	if f.hitstop > 0.0 or f.dive_windup > 0.0:
		return
	if not h.apply_cast_gravity(f, dt, GRAVITY) and not pulled:
		f.v.y -= GRAVITY * dt
	var prev := f.p
	f.p += (f.v + f.recoil_velocity) * dt + combat.assist_step(f, dt)
	if pulled and f.pull_left <= 0.0:
		f.v = Vector3.ZERO
	f.recoil_velocity = f.recoil_velocity.move_toward(Vector3.ZERO, dt * 48.0)
	var motion := Cover.move_body(prev, f.p, f.grounded)
	f.p = motion.p
	if f.carrying >= 0 and Cover.occupied(lift_at(f), 0.20):
		f.p = prev
		f.v = Vector3.ZERO
	else:
		f.grounded = motion.grounded
	if motion.ceiling_hit:
		f.v.y = 0.0
	if f.stun > 0.0 and f.v.dot(motion.wall_normal) < -0.25:
		if f.wall_armed:
			f.wall_armed = false
			Controls.apply(f, Controls.Kind.WALL_STUN, WALL_STUN_BONUS, Controls.Origin.CONFIRMED_HIT)
			effects.record(Effect.WALL_STUN, &"wall", f.attacker, f.id)
			f.v = Vector3.UP * minf(0.0, f.v.y)
		elif not pulled and f.ice_flight <= 0.0:
			f.v = f.v.slide(motion.wall_normal)
	if f.grounded:
		f.v.y = 0.0
		f.restore_footing()
		if f.diving:
			combat.slam(f)
		if not _on_pad(f.p, PAD_RADIUS):
			f.pad_ready = true
		elif f.pad_ready and f.frozen <= 0.0:
			f.pad_ready = false
			f.grounded = false
			f.grace = 0.0
			f.jumps = mini(maxi(1, f.stats.max_jumps - 1), f.stats.max_jumps)
			f.v.y = 18.1
			effects.record(Effect.PAD_BOUNCE, &"pad", -1, f.id)
			emit_cue(PAD, f.p, f.id, 0)
	else:
		if f.grace <= 0.0:
			f.jumps = mini(f.jumps, maxi(1, f.stats.max_jumps - 1))
		if not Cover.on_island(f.p) and (f.p.y <= Terrain.SEA_LEVEL or flat(f.p).length() >= RING_OUT_RADIUS):
			knock_out(f)
		elif not pulled and not motion.ceiling_hit:
			_grab_ledge(f)
		else:
			f.wall_touch = 0.0
	if f.ice_flight > 0.0:
		combat.check_flight(f, prev, dt)


static func _push_footing(f: Fighter, shift: Vector3) -> void:
	var motion := Cover.move_body(f.p, f.p + shift, f.grounded)
	f.p = motion.p
	f.grounded = motion.grounded and f.v.y <= 0.0


static func _separates(f: Fighter) -> bool:
	return f.active and f.dead <= 0.0 and f.ledge == 0 and f.hitstop <= 0.0 and f.dash <= 0.0 \
		and not devil_running(f) and f.carried_by < 0 and f.ice_flight <= 0.0 and f.pull_left <= 0.0


func _separate() -> void:
	for f in players:
		f.separation_left = 0.14
	for f in players:
		if not _separates(f):
			continue
		for j in range(f.id + 1, MAX_SEATS):
			var g := players[j]
			if not _separates(g) or absf(g.p.y - f.p.y) > 1.22:
				continue
			var d := flat(g.p - f.p)
			var dist := d.length()
			var body_pair := (f.stats.body_scale + g.stats.body_scale) * 0.5
			var spacing := 1.34 * body_pair + (0.31 if g.frozen > 0.0 else 0.0) + (0.31 if f.frozen > 0.0 else 0.0)
			if dist >= spacing:
				continue
			var n := d / dist if dist > 0.001 else Vector3.RIGHT
			if (g.frozen > 0.0) != (f.frozen > 0.0):
				var ice := g if g.frozen > 0.0 else f
				var pusher := f if ice == g else g
				var normal := n if ice == g else -n
				var speed := clampf(pusher.v.dot(normal), 0.0, 8.4)
				if speed > 0.2 and not Cover.blocked(ice.p + Vector3.UP, pusher.p + Vector3.UP):
					var impulse := maxf(0.0, speed - ice.v.dot(normal))
					ice.v += normal * impulse
					if impulse > 0.0:
						effects.record(Effect.ICE_PUSH, &"ice_push", pusher.id, ice.id)
					credit_hit(pusher, ice)
			var half := (spacing - dist) * 0.5
			var a := minf(half, f.separation_left)
			var b := minf(half, g.separation_left)
			if b > 0.0:
				_push_footing(g, n * b)
				g.separation_left -= b
			if a > 0.0:
				_push_footing(f, -n * a)
				f.separation_left -= a


# --- Zones, pickups & bombs ---

func _tick_zones(dt: float) -> void:
	for i in range(clouds.size() - 1, -1, -1):
		var cloud := clouds[i]
		cloud.elapsed = 0.0 if cloud.elapsed < 0.0 else cloud.elapsed + dt
		cloud.left -= dt
		cloud.pulse -= dt
		if cloud.left <= 0.00001:
			clouds.remove_at(i)
			continue
		if cloud.pulse > 0.00001:
			continue
		cloud.pulse = 0.40
		var owner := players[cloud.owner]
		var charged := cloud.bolt and owner.bolt > 0.0 and owner.dead <= 0.0
		cloud.bolt = false
		for g in players:
			if winner >= 0 or g.id == cloud.owner or invulnerable(g) or g.dash > 0.0:
				continue
			if not ToxicHero.contains_point(cloud.p, cloud.airborne, g.p + Vector3.UP, Callable(self, "clear_line")):
				continue
			var hit: Contact
			if cloud.record and not (cloud.hit_mask & (1 << g.id)):
				hit = make_contact(g, cloud.record.origin, cloud.elapsed, Vector3.ZERO, true)
			g.poisoned = 0.44
			effects.record(Effect.POISONED, &"toxic", owner.id, g.id)
			if not armored(g) and g.frozen <= 0.0 and g.pull_left <= 0.0 and g.stun <= 0.0:
				set_reaction(g, HeroRegistry.Id.TOXIC)
			if charged and not armored(g):
				combat.interrupt(g, false, &"bolt", owner.id)
				combat.electrify(owner, g, true)
			combat.apply_poison_damage(owner, g, 7)
			if hit:
				hit.velocity = g.v
				cloud.record.hits.append(hit)
			if not (cloud.hit_mask & (1 << g.id)):
				cloud.hit_mask |= 1 << g.id
				owner.cast_hits = 0
				for id in MAX_SEATS:
					owner.cast_hits += int(bool(cloud.hit_mask & (1 << id)))
				if owner.cast_hits == active_count() - 1:
					finish_skill_result(owner, cloud.record)


static func _on_pad(p: Vector3, radius: float) -> bool:
	for point: Vector2 in Terrain.PADS:
		if point.distance_squared_to(Vector2(p.x, p.z)) < radius * radius:
			return true
	return false


func _drop_at(d: Drop, a: float, r: float, kind: int) -> void:
	d.swapped_by = -1
	d.p = Vector3(sin(a), 0.0, cos(a)) * r
	d.p.y = Cover.floor_at(d.p, level(d.p) + 0.08)
	d.kind = kind
	d.delay = 0.0
	d.life = rng.randf_range(11.0, 18.0)


func _clear_drop(d: Drop) -> bool:
	if _on_pad(d.p, PAD_RADIUS + 0.5) or Cover.occupied(d.p, 0.35):
		return false
	for other in drops:
		if d != other and other.delay <= 0.0 and d.p.distance_squared_to(other.p) < 7.6:
			return false
	for f in players:
		if f.active and f.p.distance_squared_to(d.p) < PICKUP_RADIUS * PICKUP_RADIUS:
			return false
	return true


func _scatter(d: Drop, opening: bool = false) -> void:
	var kind := rng.randi_range(0, 3)
	var outer := d.route >= 0
	if outer and (opening or rng.randf() < 0.65):
		var spots: Array = OUTER_ROUTES[d.route]
		var start := rng.randi_range(0, spots.size() - 1)
		for j in spots.size():
			var spot: Vector2 = spots[(start + j) % spots.size()]
			_drop_at(d, 0.0, 0.0, kind)
			d.p = Vector3(spot.x, 0.0, spot.y)
			d.p.y = Cover.floor_at(d.p, INF)
			if _clear_drop(d):
				return
	var inner := 11.0 if outer else (7.2 if opening else 2.0)
	var limit := Terrain.RADIUS - 2.4 if outer else 10.8
	for _attempt in 32:
		var r := sqrt(rng.randf_range(inner * inner, limit * limit))
		_drop_at(d, rng.randf_range(0.0, TAU), r, kind)
		if _clear_drop(d):
			return
	d.delay = 0.5


static func can_collect(f: Fighter, kind: int) -> bool:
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


func available_drop(f: Fighter, kind: int) -> bool:
	if not can_collect(f, kind):
		return false
	if kind != BOMB:
		return true
	var reserved := 0
	for b in bombs:
		if not b.safe_owner:
			reserved += 1
	for holder in players:
		if holder.active and holder.held == BOMB:
			reserved += 1
	return reserved < DROP_COUNT


func _collect_on_contact(d: Drop) -> void:
	var f: Fighter
	var best := PICKUP_RADIUS * PICKUP_RADIUS
	for player in players:
		if not player.active or player.dead > 0.0 or player.ledge != 0 or player.frozen > 0.0 or player.carrying >= 0 or player.carried_by >= 0:
			continue
		var dist := d.p.distance_squared_to(player.p)
		if dist >= best or absf(d.p.y - player.p.y) > 1.3 or not available_drop(player, d.kind):
			continue
		if Cover.blocked(player.p + Vector3.UP, d.p + Vector3.UP):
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
		effects.record(Effect.HELD_BOMB, &"bomb", f.id, f.id)
		emit_cue(TAKE, d.p + Vector3.UP * .82, f.id, BOMB)
	else:
		_use_item(f, d.kind, d.p + Vector3.UP * .82)


static func bomb_for(f: Fighter, dir: Vector3, length: float, launch: Vector3 = Vector3.INF, reflected_at: float = -1.0) -> Bomb:
	var b := Bomb.new()
	b.owner = f.id
	b.start = launch
	b.age = reflected_at if reflected_at >= 0.0 else f.bomb_age
	b.thrown_at = b.age
	if reflected_at >= 0.0:
		b.mode = Bomb.KICK if f.strike_kick else Bomb.BAT
	else:
		b.mode = Bomb.HIGH if length >= HIGH_THROW else Bomb.LOW
		length = clampf(length, 3.0, 13.0)
	if launch == Vector3.INF:
		var height := Bomb.LOW_RELEASE
		if b.mode == Bomb.HIGH and Cover.ceiling(f.p, f.p.y + 1.7) >= f.p.y + Bomb.HIGH_RELEASE + BOMB_RADIUS:
			height = Bomb.HIGH_RELEASE
		b.start = f.p + Vector3.UP * (height - BOMB_RADIUS)
	b.launch(flat(dir).normalized(), length, b.start.y - f.p.y)
	return b


func spawn_dash_bomb(f: Fighter) -> void:
	if not Cover.on_island(f.p) or f.p.y <= Terrain.SEA_LEVEL:
		return
	var b := Bomb.new()
	b.owner = f.id
	b.mode = Bomb.LOW
	b.safe_owner = true
	b.start = f.p + Vector3.UP * 0.45
	b.velocity = Vector3.ZERO
	b.age = 0.0
	b.thrown_at = 0.0
	b.rebuild()
	if bombs.size() >= MAX_BOMBS:
		bombs.pop_front()
	bombs.append(b)
	effects.record(Effect.BOMB_SPAWN, &"demolitionist", f.id, -1)
	emit_cue(USE_ITEM, f.p + Vector3.UP, f.id, BOMB)


func _drop_bomb(f: Fighter) -> void:
	if Cover.on_island(f.p) and f.p.y > Terrain.SEA_LEVEL and bombs.size() < MAX_BOMBS:
		var b := Bomb.new()
		b.owner = f.id
		b.mode = Bomb.LOW
		b.start = f.p + Vector3.UP * 0.88
		b.age = f.bomb_age
		b.thrown_at = b.age
		b.rebuild()
		bombs.append(b)
	f.held = -1
	f.bomb_age = 0.0


func _explode(owner: Fighter, center: Vector3, safe_owner: bool = false) -> void:
	effects.record(Effect.BOMB_EXPLOSION, &"bomb", owner.id, -1)
	emit_cue(BOOM, center, owner.id, 0)
	owner.shadow_strike = owner.stealth > 0.0
	var blast_r := BLAST_RADIUS * owner.stats.bomb_radius_mult
	var blast_f := BLAST_FORCE * owner.stats.bomb_force_mult
	for g in players:
		if winner >= 0:
			break
		if not g.active or g.dead > 0.0:
			continue
		if safe_owner and g == owner:
			continue
		var chest := g.p + Vector3.UP
		if chest.distance_squared_to(center) > blast_r * blast_r:
			continue
		if chest != center and not clear_line_between(chest, center):
			continue
		var dir := flat(g.p - center)
		if dir.length_squared() < 0.01:
			dir = -g.facing if g == owner else flat(g.p - owner.p)
		combat.apply_hit(owner, g, dir.normalized(), BLAST_DAMAGE, blast_f, 0.0, false, false, 0.0, TraitHook.HitSource.BOMB)
	owner.shadow_strike = false


func _tick_bombs(dt: float) -> void:
	for f in players:
		if not f.active or f.held != BOMB:
			continue
		f.bomb_age += dt
		if f.bomb_age >= BOMB_FUSE - 0.00001:
			f.bomb_age = 0.0
			f.held = -1
			_explode(f, f.p + Vector3.UP, false)
			if winner >= 0:
				return
	for i in range(bombs.size() - 1, -1, -1):
		var b := bombs[i]
		b.age += dt
		if b.age >= BOMB_FUSE - 0.00001:
			bombs.remove_at(i)
			_explode(players[b.owner], b.position(), b.safe_owner)
			if winner >= 0:
				return


func _use_item(f: Fighter, pickup: int = -1, source: Vector3 = Vector3.INF) -> void:
	var kind := f.held if pickup < 0 else pickup
	if kind != BOMB and not can_collect(f, kind):
		return
	match kind:
		HEART:
			f.hp = maxi(0, f.hp - 45)
			effects.record(Effect.HEAL, &"heart", f.id, f.id)
		BOLT:
			f.bolt = 1.0
			effects.record(Effect.BOLT, &"bolt", f.id, f.id)
		HAMMER:
			f.hammer = HAMMER_TIME
			effects.record(Effect.HAMMER, &"hammer", f.id, f.id)
		BOMB:
			if bombs.size() >= MAX_BOMBS:
				return
			bombs.append(bomb_for(f, f.aim, f.throw_range))
			effects.record(Effect.BOMB_THROW, &"bomb", f.id, -1)
			f.bomb_age = 0.0
			f.shield = 0.0
	if pickup < 0:
		f.held = -1
	emit_cue(USE_ITEM, source if source.is_finite() else f.p + Vector3.UP, f.id, kind)
	combat.fire_action_hooks(f, TraitHook.ActionKind.USE_ITEM)


func _spawn(f: Fighter, a: float) -> void:
	f.p = Vector3(sin(a), 0.0, cos(a)) * 6.0
	for _attempt in 15:
		if not Cover.occupied(Vector3(f.p.x, level(f.p), f.p.z), 0.25) and not _on_pad(f.p, PAD_RADIUS + 0.2):
			break
		a += 0.21
		f.p = Vector3(sin(a), 0.0, cos(a)) * 6.0
	f.facing = -f.p.normalized()
	f.p.y = level(f.p)
	f.v = Vector3.ZERO
	f.previous_p = Vector3.INF
	f.desired = Vector3.ZERO
	f.aim = f.facing
	f.aim_pitch = 0.0
	f.attack_pitch = 0.0
	f.ice_charge = 0.0
	f.ice_steps = 0
	f.ice_held = false
	f.clear_ice_sights()
	f.slowed = 0.0
	f.hp = 0
	f.dead = 0.0
	f.shield = 1.10
	f.attacker = -1
	f.last_hit = 0.0
	f.hit_path.clear()
	f.restore_footing()
	f.ledge = 0
	f.ledge_top = Vector3.ZERO
	f.ledge_start = Vector3.ZERO
	f.ledge_time = 0.0
	f.ledge_lock = 0.0
	f.grab_input = 0
	f.grace = 0.10
	f.dash = 0.0
	f.cooldown = 0.0
	f.stun = 0.0
	f.wall_armed = false
	f.rocket_airborne = false
	f.wall_stun = 0.0
	f.bleeding = 0.0
	f.reset_hunt()
	f.flash = 0.0
	f.recovery = 0.0
	f.fist = 0.0
	f.cancel_charge()
	f.jab_buffer = 0.0
	f.jump_buffer = 0.0
	f.hammer = 0.0
	f.bolt = 0.0
	f.paralysis = 0.0
	f.rift_bolt = false
	f.held = -1
	f.bomb_age = 0.0
	f.pad_ready = true
	f.strike_reach = f.stats.fist_range
	f.strike_angle = f.stats.fist_angle
	f.strike_kind = 0
	f.strike_delay = 0.0
	f.punch_pending = false
	f.impact_dir = Vector3.ZERO
	set_reaction(f)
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
	f.recoil_velocity = Vector3.ZERO
	if not f.vortex_cycle:
		f.skill_cd = 0.0
	f.shadow_rift = false
	f.shadow_strike = false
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
	f.bot_special = rng.randf_range(1.0, 3.6)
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
	f.bot_threat = -1
	f.reaction = 0.0
	f.throw_range = 7.0
	f.next_use = 0.0
	f.next_attack = rng.randf_range(0.20, 0.70)
	f.next_think = 0.0
	f.target = -1
	f.release_at = 0.0


# --- Main fixed-step tick ---

func tick(dt: float) -> void:
	if not active or winner >= 0:
		sync_phase()
		return
	if draft_left > 0.0:
		draft_left = _remaining(draft_left, dt)
		if draft_left <= 0.0 or DraftEngine.all_confirmed(players):
			DraftEngine.auto_pick_remaining(players)
			draft_left = 0.0
		sync_phase()
		return
	if countdown > 0.0:
		countdown = maxf(0.0, countdown - dt)
		sync_phase()
		return
	clock = maxf(0.0, clock - dt)
	sweep_left = _remaining(sweep_left, dt)
	sync_phase()
	for f in players:
		if not f.active:
			continue
		f.previous_p = f.p
		if f.last_hit > 0.0 and f.dead <= 0.0 and not f.hit_path.is_empty() and f.hit_path[-1] != f.p:
			f.hit_path.append(f.p)
		f.hitstop = f.hitstop - dt if f.hitstop > dt + 0.0001 else 0.0
		if f.dead <= 0.0:
			_advance_control(f, dt)
			combat.tick_hooks(f, dt)
		elif f.vortex_cycle:
			f.skill_cd = _remaining(f.skill_cd, dt)
		if f.vortex_left > 0.0:
			f.vortex_left = _remaining(f.vortex_left, dt)
			if f.vortex_left <= 0.0:
				f.skill_cd = f.stats.scaled_skill_cd()
				f.skill_buffer = 0.0
				f.skill_aim = Vector3.ZERO
		elif f.vortex_cycle and f.skill_cd <= 0.0:
			f.vortex_cycle = false
	for f in players:
		if f.active:
			f.hero().on_early_tick(self, f, dt)
	for f in players:
		if not f.active:
			continue
		if f.dead > 0.0:
			f.dead -= dt
			if f.dead <= 0.0:
				_spawn(f, rng.randf_range(0.0, TAU))
				emit_cue(REVIVE, f.p, f.id, 0)
			continue
		if not f.human and f.frozen <= 0.0 and f.pull_left <= 0.0 and f.paralysis <= 0.0:
			BotAI.think(self, f, dt)
		_walk(f, dt)
		f.wall_jump_pressed = false
		if winner >= 0:
			return
	_separate()
	for f in players:
		if not f.active:
			continue
		if f.carried_by >= 0:
			f.p = lift_at(players[f.carried_by])
		combat.resolve_punch(f)
		if winner >= 0:
			return
	_tick_zones(dt)
	if winner >= 0:
		return
	_tick_bombs(dt)
	if winner >= 0:
		return
	for d in drops:
		if d.delay > 0.0:
			d.delay -= dt
			if d.delay <= 0.0:
				_scatter(d)
			continue
		d.life -= dt
		if d.life < 0.0:
			_scatter(d)
		if d.delay <= 0.0:
			_collect_on_contact(d)
	if clock <= 0.0 and winner < 0:
		winner = leader()
		sync_phase()
		emit_cue(MILESTONE, players[winner].p, winner, ruleset.target_score)


# --- Standings & helpers ---

static func match_point(f: Fighter, limit: int = LIMIT) -> bool:
	return f.active and f.score == limit - 1


func is_match_point(f: Fighter) -> bool:
	return f.active and f.score == ruleset.target_score - 1


static func _ranks_before(a: Fighter, b: Fighter) -> bool:
	if a.score != b.score:
		return a.score > b.score
	if a.damage != b.damage:
		return a.damage > b.damage
	return a.id < b.id


func ranking() -> Array[Fighter]:
	var ordered: Array[Fighter] = []
	for f in players:
		if f.active:
			ordered.append(f)
	ordered.sort_custom(_ranks_before)
	return ordered


func leader() -> int:
	return ranking()[0].id

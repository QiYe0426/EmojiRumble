extends RefCounted
## Authoritative fighter state for a single match seat (0..MAX_SEATS-1).
## Combines physical state, cached FighterStats, active Hextech AugmentLoadout,
## and hero-specific runtime clocks.

const HeroRegistry = preload("res://scripts/sim/heroes/hero_registry.gd")
const HeroDef = preload("res://scripts/sim/heroes/hero_def.gd")
const FighterStats = preload("res://scripts/sim/core/stats.gd")
const DraftEngine = preload("res://scripts/sim/augments/draft_engine.gd")
const TraitHook = preload("res://scripts/sim/augments/trait_hook.gd")

const MAX_SEATS := 6
const MAX_ELEVATION := deg_to_rad(89.999)

var id: int = 0
var active: bool = true
var human: bool = false
var stats := FighterStats.new()
var augments := DraftEngine.Loadout.new()

# Slot never changes. Local solo matches default to one hero per slot.
var skin: int = -1:
	get:
		return id if skin < 0 else skin
	set(value):
		skin = value
		recompute_stats()

# Kinematics & footing
var p := Vector3.ZERO
var v := Vector3.ZERO
var previous_p := Vector3.INF
var facing := Vector3.FORWARD
var aim := Vector3.ZERO
var aim_pitch := 0.0
var attack_pitch := 0.0
var desired := Vector3.ZERO
var dash_dir := Vector3.ZERO
var grounded := true
var jumps := 2
var grace := 0.0
var jump_buffer := 0.0
var separation_left := 0.0
var recoil_velocity := Vector3.ZERO
var pad_ready := true

# Ledge hang / climb (0=none, 1=hanging, 2=climbing)
var ledge := 0
var ledge_top := Vector3.ZERO
var ledge_start := Vector3.ZERO
var ledge_time := 0.0
var ledge_lock := 0.0
var grab_input := 0
var hang_elapsed := 0.0
var release_delay := 0.0
var release_blocked := false
var wall_kick_used := false
var wall_touch := 0.0
var wall_inward := Vector3.ZERO
var kick_push := 0.0
var wall_jump_pressed := false
var wall_jump_dir := Vector3.ZERO

# Match scoring & KO tracking
var hp := 0
var score := 0
var damage := 0
var dead := 0.0
var shield := 0.0
var attacker := -1
var last_hit := 0.0
var hit_origin := Vector3.ZERO
var hit_path := PackedVector3Array()
var ko_start := Vector3.ZERO
var ko_dir := Vector3.ZERO

# Shared status & control clocks (capability-based, hero-agnostic)
var stun := 0.0
var wall_armed := false
var wall_stun := 0.0
var bleeding := 0.0
var slowed := 0.0
var frozen := 0.0
var ice_cracked := false
var carried_by := -1
var carrying := -1
var ice_thrower := -1
var ice_flight := 0.0
var poisoned := 0.0
var paralysis := 0.0
var pull_left := 0.0
var pull_vector := Vector3.ZERO
var pull_step := 0.0
var hitstop := 0.0
var flash := 0.0
var impact_dir := Vector3.ZERO

# Presentation reaction source (reads authoritative clocks so view never drifts)
var reaction_skin := -1
var reaction_dir := Vector3.ZERO
var reaction_left: float:
	get:
		match reaction_skin:
			0, 2, 5: return stun
			1: return pull_left
			3: return frozen
			4: return poisoned
		return 0.0

# Melee, dash, grab, dive & items
var dash := 0.0
var cooldown := 0.0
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
var bomb_age := 0.0
var throw_range := 7.0
var next_use := 0.0
var strike_offset := Vector3.ZERO
var strike_lock := -1
var strike_bomb := false
var strike_kick := false
var strike_reach := 6.225
var strike_angle := 56.0
var strike_kind := 0
var strike_delay := 0.0
var punch_pending := false
var combo := 0
var combo_left := 0.0
var throw_cd := 0.0
var diving := false
var dive_windup := 0.0
var dive_recovery := 0.0
var dive_power := 0.0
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
var dash_followup := 0.0
var dash_steer := Vector3.ZERO

# Skill cast state
var cast := 0.0
var cast_length := 0.0
var cast_hits := 0
var cast_pending := false
var cast_mask := 0
var skill_cd := 0.0
var skill_buffer := 0.0
var skill_aim := Vector3.ZERO

# Hero-specific runtime clocks (serialized generically in v16 snapshot)
var stealth := 0.0
var devil_energy := 0
var vortex_left := 0.0
var vortex_center := Vector3.ZERO
var vortex_cycle := false
var shadow_rift := false
var shadow_strike := false
var rift_bolt := false
var pierce_stopped := false
var travel := 0.0
var travel_limit := 0.0
var rift_rise := 0.0
var rift_record = null
var rift_release_clock := 0.0

var rocket_airborne := false
var hunt := 0.0
var hunt_damage := PackedByteArray()

var ice_held := false
var ice_charge := 0.0
var ice_steps := 0
var blink_serial := 0
var ice_sights: Array[Vector3] = []
var ice_frames: Array = []
var ice_snapshot = null

# Bot AI memory
var bot_special := 0.0
var bot_threat := -1
var reaction := 0.0
var next_think := 0.0
var next_attack := 0.0
var target := -1
var tactic := 0.0
var release_at := 0.0


func _init() -> void:
	hunt_damage.resize(MAX_SEATS)
	recompute_stats()


func hero() -> HeroDef:
	return HeroRegistry.get_hero(self.skin)


func recompute_stats() -> void:
	var h := HeroRegistry.get_hero(self.skin)
	stats.reset_from_hero(h)
	if h.passive_hook != null:
		h.passive_hook.compute_stats(self, stats)
	for aug in augments.active_defs():
		aug.compute_stats(self, stats)


func active_hooks() -> Array[TraitHook]:
	var hooks: Array[TraitHook] = []
	var h := hero()
	if h.passive_hook != null:
		hooks.append(h.passive_hook)
	for aug in augments.active_defs():
		hooks.append(aug)
	return hooks


func augment_index(aug_id: int) -> int:
	return augments.picked.find(aug_id)


func reset_augment_runtime() -> void:
	augments.timers.resize(augments.picked.size())
	augments.timers.fill(0.0)
	augments.stacks.resize(augments.picked.size())
	augments.stacks.fill(0)


func attack_axis() -> Vector3:
	return facing * cos(attack_pitch) + Vector3.UP * sin(attack_pitch)


func is_armored() -> bool:
	return hero().is_armored(self)


func reset_hunt(seconds: float = 0.0) -> void:
	hunt = seconds
	hunt_damage.fill(0)


func clear_ice_sights() -> void:
	ice_sights.clear()
	ice_frames.clear()
	ice_snapshot = null


func restore_footing() -> void:
	grounded = true
	jumps = stats.max_jumps
	grace = 0.11
	wall_kick_used = false
	hang_elapsed = 0.0
	wall_touch = 0.0
	wall_inward = Vector3.ZERO
	kick_push = 0.0
	wall_jump_pressed = false
	release_delay = 0.0
	release_blocked = false


func clear_buffers() -> void:
	desired = Vector3.ZERO
	grab_input = 0
	wall_jump_pressed = false
	wall_touch = 0.0
	kick_push = 0.0
	if not charge_armed:
		holding = false
	jab_buffer = 0.0
	skill_buffer = 0.0
	skill_aim = Vector3.ZERO
	ice_held = false
	jump_buffer = 0.0
	item_buffer = 0.0
	dash_buffer = 0.0
	throw_buffer = 0.0
	dive_buffer = 0.0


func cancel_charge(keep_button: bool = false) -> void:
	if not keep_button:
		holding = false
	charging = false
	charge_armed = false
	release_buffered = false
	hold_time = 0.0
	power = 0.0


func cancel_dive() -> void:
	diving = false
	dive_windup = 0.0
	dive_power = 0.0


func cancel_cast() -> void:
	if cast_pending:
		skill_cd = 0.0
		recovery = 0.0
	cast_pending = false
	cast = 0.0
	rocket_airborne = false
	ice_charge = 0.0
	clear_ice_sights()

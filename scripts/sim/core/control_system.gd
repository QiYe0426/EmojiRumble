extends RefCounted
## Shared control clocks for local matches and authoritative rooms.
## Hit eligibility, damage, interruptions and motion stay with the caller.
const Fighter = preload("res://scripts/sim/core/fighter.gd")
const Rules = preload("res://scripts/sim/core/control_rules.gd")
const Kind = Rules.Kind

enum Result { REJECTED, IMMUNE, APPLIED }
enum Origin {
	DIRECT,
	# The original contact already checked armor before changing the target's cast.
	CONFIRMED_HIT,
	# Carry, throw and landing guarantee a minimum time for an existing motion.
	MOTION_FLOOR,
}


static func active_mask(f: Fighter) -> int:
	var mask := 0
	if f.stun > 0.0:
		mask |= Kind.HIT_STUN
	if f.wall_stun > 0.0:
		mask |= Kind.WALL_STUN
	if f.paralysis > 0.0:
		mask |= Kind.PARALYSIS
	if f.slowed > 0.0:
		mask |= Kind.SLOW
	if f.frozen > 0.0:
		mask |= Kind.FREEZE
	if f.pull_left > 0.0:
		mask |= Kind.PULL
	return mask


static func is_immune(f: Fighter, kind: Rules.Kind) -> bool:
	return (kind & Rules.ARMOR_BLOCKS) != 0 and f.is_armored()


## Apply one clock after target selection. Never recheck invulnerability here:
## a hit can already have applied hitstop before its additional effects run.
## APPLIED also includes a valid hit that didn't lengthen a longer clock.
static func apply(f: Fighter, kind: Rules.Kind, seconds: float, origin: Origin = Origin.DIRECT) -> Result:
	if not f.active or f.dead > 0.0 or not is_finite(seconds) or seconds <= 0.0:
		return Result.REJECTED
	# Category masks are for querying only. Mutate exactly one kind per call.
	if kind <= 0 or (kind & (kind - 1)) != 0:
		return Result.REJECTED
	match origin:
		Origin.DIRECT:
			if is_immune(f, kind):
				return Result.IMMUNE
		Origin.CONFIRMED_HIT:
			if kind != Kind.HIT_STUN and kind != Kind.WALL_STUN:
				return Result.REJECTED
		Origin.MOTION_FLOOR:
			if kind == Kind.FREEZE:
				f.frozen = maxf(f.frozen, seconds)
				return Result.APPLIED
			if kind != Kind.HIT_STUN:
				return Result.REJECTED
		_:
			return Result.REJECTED
	if origin != Origin.MOTION_FLOOR and (kind & Rules.SCALED) != 0:
		seconds *= f.stats.cc_duration_scale
	match kind:
		Kind.HIT_STUN:
			f.stun = maxf(f.stun, seconds)
		Kind.WALL_STUN:
			f.wall_stun = maxf(f.wall_stun, seconds)
		Kind.PARALYSIS:
			f.paralysis = maxf(f.paralysis, seconds)
		Kind.SLOW:
			f.slowed = maxf(f.slowed, seconds)
		Kind.FREEZE:
			f.frozen = seconds
			f.ice_cracked = false
		Kind.PULL:
			f.pull_left = seconds
			f.pull_step = 0.0
			f.stun = maxf(f.stun, seconds)
		_:
			return Result.REJECTED
	if kind & Rules.CLEARS_INPUT:
		f.clear_buffers()
	return Result.APPLIED

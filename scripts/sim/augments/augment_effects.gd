extends RefCounted
## Effects a card can provide. Owning the card alone does not trigger them.
const Effects = preload("res://scripts/sim/core/effect_catalog.gd")
const Id = Effects.Id

const BY_CODE := {
	"one_punch": [Id.CHARGE_SPEED, Id.DAMAGE_BONUS, Id.KNOCKBACK_BONUS],
	"long_arm": [Id.ATTACK_RANGE, Id.ATTACK_ANGLE],
	"wing_chun": [Id.ATTACK_SPEED, Id.SLOW],
	"reaper": [Id.KNOCKBACK_BONUS, Id.HEAL],
	"static_gloves": [Id.STATIC_CHARGE, Id.PARALYSIS],
	"berserker": [Id.MOVE_SPEED, Id.DAMAGE_BONUS],
	"juggernaut": [Id.BODY_SIZE, Id.KNOCKBACK_TAKEN, Id.ATTACK_RANGE, Id.KNOCKBACK_BONUS, Id.MOVE_SPEED],
	"mini_imp": [Id.BODY_SIZE, Id.MOVE_SPEED, Id.CONTROL_DURATION, Id.KNOCKBACK_TAKEN],
	"skywalker": [Id.JUMP_COUNT, Id.DAMAGE_BONUS, Id.KNOCKBACK_BONUS],
	"meteor_slam": [Id.SLAM_RADIUS, Id.DAMAGE_BONUS, Id.KNOCKBACK_BONUS],
	"phantom_step": [Id.DASH_COOLDOWN, Id.DASH_SPEED],
	"suplex_king": [Id.THROW_COOLDOWN, Id.THROW_RANGE, Id.DAMAGE_BONUS, Id.KNOCKBACK_BONUS],
	"rapid_cast": [Id.SKILL_COOLDOWN],
	"life_drain": [Id.HEAL],
	"thorns_shield": [Id.THORNS, Id.REFLECT_DAMAGE, Id.KNOCKBACK, Id.LAUNCH, Id.HIT_STUN],
	"demolitionist": [
		Id.BOMB_RADIUS, Id.KNOCKBACK_BONUS, Id.BOMB_SPAWN, Id.BOMB_EXPLOSION,
		Id.DAMAGE, Id.KNOCKBACK, Id.LAUNCH, Id.HIT_STUN,
	],
	"hammer_time": [Id.HAMMER, Id.KNOCKBACK_BONUS],
}

extends RefCounted
## Unified lifecycle hook contract shared by hero passives and Hextech augments.
## Hot paths invoke typed methods directly without signal or dictionary allocation.

enum HitSource {
	PUNCH = 0,
	SKILL = 1,
	SLAM = 2,
	BOMB = 3,
	THROW = 4,
	ICE_FLIGHT = 5,
	POISON = 6,
	PROC = 7,
}

enum ActionKind {
	JUMP = 0,
	DASH = 1,
	PUNCH = 2,
	SKILL = 3,
	THROW = 4,
	DIVE = 5,
	USE_ITEM = 6,
	LEDGE_GRAB = 7,
}


class HitContext:
	var game
	var attacker
	var victim
	var source: int = HitSource.PUNCH
	var dir: Vector3 = Vector3.ZERO
	var damage: int = 0
	var force: float = 0.0
	var pause: float = 0.0
	var stop_attacker: bool = true
	var wall_launch: bool = false
	var fixed_stun: float = 0.0
	# Derived proc hits increment depth so on-hit augments cannot recurse infinitely.
	var depth: int = 0
	var self_hit: bool = false
	var protected: bool = false
	var cracked_ice: bool = false
	var heavy_punch: bool = false
	var hammer_hit: bool = false
	var final_damage: int = 0

	func effect_source() -> StringName:
		match source:
			HitSource.PUNCH: return &"punch"
			HitSource.SKILL: return attacker.hero().code
			HitSource.SLAM: return &"slam"
			HitSource.BOMB: return &"bomb"
			HitSource.THROW: return &"throw"
			HitSource.ICE_FLIGHT: return &"ice_throw"
			HitSource.POISON: return &"toxic"
			HitSource.PROC: return &"thorns_shield"
		return &"unknown"


func compute_stats(_fighter, _stats) -> void:
	pass


func on_before_damage(_ctx: HitContext) -> void:
	pass


func on_after_damage(_ctx: HitContext) -> void:
	pass


func on_action(_game, _fighter, _action: int) -> void:
	pass


func on_ko(_game, _killer, _victim) -> void:
	pass


func on_tick(_game, _fighter, _dt: float) -> void:
	pass

extends RefCounted
## Cached runtime fighter attributes derived from HeroDef + active augments/traits.
## Simulation, guest prediction, aim guides, and HUD all read from this object.

const BASE_DASH_CD := 0.72
const BASE_THROW_CD := 1.25
const BASE_THROW_RANGE := 2.18
const BASE_CHARGE_TIME := 0.52
const BASE_JUMP_IMPULSE := 14.8
const BASE_AIR_JUMP_IMPULSE := 13.15
const BASE_DASH_SPEED := 23.5
const SLOW_FACTOR := 0.5
const BOT_SPEED_SCALE := 0.88

var run_speed: float = 8.8
var max_jumps: int = 2
var jump_impulse: float = BASE_JUMP_IMPULSE
var air_jump_impulse: float = BASE_AIR_JUMP_IMPULSE
var dash_cd: float = BASE_DASH_CD
var dash_speed: float = BASE_DASH_SPEED
var throw_cd: float = BASE_THROW_CD
var throw_range: float = BASE_THROW_RANGE
var skill_cd: float = 4.2
var skill_cd_scale: float = 1.0
var fist_range: float = 6.225
var fist_angle: float = 56.0
var fist_time: float = 0.176
var fist_damage: int = 15
var punch_speed_scale: float = 1.0
var charge_time: float = BASE_CHARGE_TIME
var charge_speed_scale: float = 1.0
var damage_mult: float = 1.0
var knockback_mult: float = 1.0
var knockback_taken_mult: float = 1.0
var cooldown_scale: float = 1.0
var cc_duration_scale: float = 1.0
var body_scale: float = 1.0
var slam_radius_mult: float = 1.0
var bomb_radius_mult: float = 1.0
var bomb_force_mult: float = 1.0
var hammer_knockback_mult: float = 1.0
var hp_speed_per_25: float = 0.0


func reset_from_hero(hero) -> void:
	run_speed = hero.run_speed
	max_jumps = 2
	jump_impulse = BASE_JUMP_IMPULSE
	air_jump_impulse = BASE_AIR_JUMP_IMPULSE
	dash_cd = BASE_DASH_CD
	dash_speed = BASE_DASH_SPEED
	throw_cd = BASE_THROW_CD
	throw_range = BASE_THROW_RANGE
	skill_cd = hero.skill_cd
	skill_cd_scale = 1.0
	fist_range = hero.fist_range
	fist_angle = hero.fist_angle
	fist_time = hero.fist_time
	fist_damage = hero.fist_damage
	punch_speed_scale = 1.0
	charge_time = BASE_CHARGE_TIME
	charge_speed_scale = 1.0
	damage_mult = 1.0
	knockback_mult = 1.0
	knockback_taken_mult = 1.0
	cooldown_scale = 1.0
	cc_duration_scale = 1.0
	body_scale = 1.0
	slam_radius_mult = 1.0
	bomb_radius_mult = 1.0
	bomb_force_mult = 1.0
	hammer_knockback_mult = 1.0
	hp_speed_per_25 = 0.0


func scaled_skill_cd(override_base: float = -1.0) -> float:
	var base := skill_cd if override_base < 0.0 else override_base
	return maxf(0.15, base * cooldown_scale * skill_cd_scale)


func scaled_dash_cd() -> float:
	return maxf(0.12, dash_cd * cooldown_scale)


func scaled_throw_cd() -> float:
	return maxf(0.15, throw_cd * cooldown_scale)


func effective_run_speed(is_human: bool, charging: bool, slowed: bool, carrying: bool, hp: int = 0) -> float:
	var speed := run_speed * (1.0 if is_human else BOT_SPEED_SCALE)
	if hp_speed_per_25 > 0.0 and hp >= 25:
		speed *= 1.0 + float(floori(float(hp) / 25.0)) * hp_speed_per_25
	if charging:
		speed *= 0.94
	if slowed:
		speed *= SLOW_FACTOR
	if carrying:
		speed *= 0.82
	return speed

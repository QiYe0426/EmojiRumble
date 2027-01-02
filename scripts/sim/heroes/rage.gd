extends "res://scripts/sim/heroes/hero_def.gd"
## Hero 2: Rage (暴脾气) — counter rocket punch out of stun, inflicts bleeding
## (2x damage taken) and opens a 5 s hunt window that executes at 100% damage.

const BLEED_TIME := 3.0
const HUNT_TIME := 5.0
const HUNT_FINISH := 100
const DAMAGE := 35
const FORCE := 19.5


class RagePassive extends TraitHook:
	func on_after_damage(ctx: HitContext) -> void:
		if ctx.self_hit or ctx.final_damage <= 0:
			return
		var f = ctx.attacker
		var g = ctx.victim
		if f.hunt > 0.0 and g.bleeding > 0.0:
			f.hunt_damage[g.id] = mini(HUNT_FINISH, f.hunt_damage[g.id] + ctx.final_damage)
			if f.hunt_damage[g.id] >= HUNT_FINISH:
				ctx.game.knock_out(g, true)


func _init() -> void:
	id = 2
	code = "rage"
	skill_name = "火箭重拳"
	skill_hint = "受击可反击，冻结时不能使用"
	skill_cd = 4.6
	skill_range = 6.6
	skill_angle = 48.0
	fist_range = 6.735
	fist_angle = 52.0
	fist_time = 0.236
	fist_damage = 21
	run_speed = 8.0
	cast_length = 0.50
	cast_delay = 17.0 / 60.0
	uses_3d_skill_axis = true
	buffers_skill_aim = true
	armored_on_windup = false
	passive_hook = RagePassive.new()


func can_counter_cast(_f) -> bool:
	return true


func on_cast_start(_game, f) -> void:
	f.rocket_airborne = not f.grounded
	f.skill_cd = f.stats.scaled_skill_cd()


func on_cast_release(game, f, _freeze: float, _sample) -> void:
	var record = game.start_sweep_record(f)
	f.rocket_airborne = false
	var source: Vector3 = record.origin + Vector3.UP
	game.emit_cue(game.SPECIAL, source, f.id, f.skin)
	var charged: bool = f.bolt > 0.0
	for g in game.players:
		if game.winner >= 0 or game.invulnerable(g) or not game.skill_contains(f, g, record.facing):
			continue
		var offset: Vector3 = g.p - record.origin
		var bearing: Vector3 = game.flat(offset).normalized()
		if bearing.is_zero_approx():
			bearing = f.facing
		var factor := 1.0 if f.human else 0.78
		var hit = game.make_contact(g, record.origin, 0.0, bearing, not g.ice_cracked)
		hit.at = g.p
		if record.hits.is_empty():
			f.reset_hunt()
		game.combat.apply_hit(f, g, bearing, roundi(DAMAGE * factor), FORCE, 0.0, true, false, 0.0, TraitHook.HitSource.SKILL)
		g.bleeding = BLEED_TIME
		game.effects.record(Effect.BLEEDING, code, f.id, g.id)
		if hit.stuck_in_ice:
			hit.ice_cracked = g.ice_cracked
		elif not hit.armored:
			game.set_reaction(g, id, hit.dir)
		game.combat.electrify(f, g, charged)
		hit.velocity = g.v
		record.hits.append(hit)
		f.cast_hits += 1
	if not record.hits.is_empty():
		f.hunt = HUNT_TIME
		game.effects.record(Effect.HUNT, code, f.id, f.id)
	game.finish_skill_result(f, record)


func reset_hero_state(f) -> void:
	f.reset_hunt()
	f.rocket_airborne = false

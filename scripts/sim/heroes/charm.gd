extends "res://scripts/sim/heroes/hero_def.gd"
## Hero 5: Charm (心动) — pulls enemies within a forward cone inward while
## reducing the caster's own damage percentage by 9% per target hit.

const DAMAGE := 14
const FORCE := 5.0
const SELF_HEAL := 9


func _init() -> void:
	id = 5
	code = "charm"
	skill_name = "心动牵引"
	skill_hint = "拉近前方敌人，降低自身百分比"
	skill_cd = 5.2
	skill_range = 5.8
	skill_angle = 44.0
	fist_range = 6.06
	fist_angle = 66.0
	fist_time = 0.158
	fist_damage = 13
	run_speed = 9.25
	cast_length = 0.39
	cast_delay = 13.0 / 60.0
	uses_3d_skill_axis = true
	buffers_skill_aim = true
	armored_on_windup = true


func on_cast_release(game, f, _freeze: float, _sample) -> void:
	var record = game.start_sweep_record(f)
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
		var hit = game.make_contact(g, record.origin, 0.0, -offset.normalized(), not g.ice_cracked)
		hit.at = g.p
		game.combat.apply_hit(f, g, -bearing, roundi(DAMAGE * factor), FORCE, 0.0, true, false, 0.25, TraitHook.HitSource.SKILL)
		if g.dead <= 0.0 and not game.armored(g) and g.frozen <= 0.0:
			g.v = -offset.normalized() * clampf((offset.length() - 1.5) * 3.32, 0.0, 17.4)
			game.effects.record(Effect.ATTRACT, code, f.id, g.id)
		var before: int = f.hp
		f.hp = maxi(0, f.hp - SELF_HEAL)
		if f.hp < before:
			game.effects.record(Effect.HEAL, code, f.id, f.id)
		if hit.stuck_in_ice:
			hit.ice_cracked = g.ice_cracked
		elif not hit.armored:
			game.set_reaction(g, id, hit.dir)
		game.combat.electrify(f, g, charged)
		hit.velocity = g.v
		record.hits.append(hit)
		f.cast_hits += 1
	game.finish_skill_result(f, record)

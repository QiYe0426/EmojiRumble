extends "res://scripts/sim/heroes/hero_def.gd"
## Hero 0: Laugh (大笑) — radial shockwave that arms wall-stun on launch.

const FORCE := 21.5
const DAMAGE := 22


func _init() -> void:
	id = 0
	code = "laugh"
	skill_name = "弹力震波"
	skill_hint = "震飞周围敌人"
	skill_cd = 4.2
	skill_range = 4.5
	skill_angle = 180.0
	fist_range = 6.225
	fist_angle = 56.0
	fist_time = 0.176
	fist_damage = 15
	run_speed = 8.8
	cast_length = 0.54
	cast_delay = 16.0 / 60.0
	uses_3d_skill_axis = false
	buffers_skill_aim = false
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
		var hit = game.make_contact(g, record.origin, 0.0, bearing, not g.ice_cracked)
		hit.at = g.p
		game.combat.apply_hit(f, g, bearing, roundi(DAMAGE * factor), FORCE, 0.0, true, true, 0.0, TraitHook.HitSource.SKILL)
		if hit.stuck_in_ice:
			hit.ice_cracked = g.ice_cracked
		elif not hit.armored:
			game.set_reaction(g, id, hit.dir)
		game.combat.electrify(f, g, charged)
		hit.velocity = g.v
		record.hits.append(hit)
		f.cast_hits += 1
	game.finish_skill_result(f, record)

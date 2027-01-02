extends "res://scripts/sim/heroes/hero_def.gd"
## Hero 4: Toxic (晕乎乎) — deploys a stationary poison dome / sphere zone
## that pulses damage every 0.40 s.

const Zone = preload("res://scripts/sim/core/zone.gd")
const POISON_RADIUS := 3.65


func _init() -> void:
	id = 4
	code = "toxic"
	skill_name = "毒雾"
	skill_hint = "留下持续伤害的毒圈"
	skill_cd = 5.4
	skill_range = POISON_RADIUS
	skill_angle = 180.0
	fist_range = 6.465
	fist_angle = 73.0
	fist_time = 0.201
	fist_damage = 14
	run_speed = 8.25
	cast_length = 0.34
	cast_delay = 10.0 / 60.0
	uses_3d_skill_axis = false
	buffers_skill_aim = false
	armored_on_windup = true


static func contains_point(at: Vector3, airborne: bool, target: Vector3, clear_line_fn: Callable) -> bool:
	var delta := target - at
	if (not airborne and delta.y < 0.0) or delta.length_squared() > POISON_RADIUS * POISON_RADIUS:
		return false
	return clear_line_fn.call(at if airborne else at + Vector3.UP * 0.08, target)


func skill_contains(f, g, _preview_axis: Vector3, _sample, clear_line_fn: Callable) -> bool:
	if not f.active or not g.active or f == g or f.dead > 0.0 or g.dead > 0.0:
		return false
	var source: Vector3 = f.p + Vector3.UP
	var target: Vector3 = g.p + Vector3.UP
	return contains_point(f.p if f.grounded else source, not f.grounded, target, clear_line_fn)


func preview_hits(f, g, axis: Vector3, clear_line_fn: Callable, invulnerable_fn: Callable) -> bool:
	if g.stealth > 0.0 or invulnerable_fn.call(g) or g.dash > 0.0:
		return false
	return skill_contains(f, g, axis, null, clear_line_fn)


func on_cast_release(game, f, _freeze: float, _sample) -> void:
	var record = game.start_sweep_record(f)
	var source: Vector3 = record.origin + Vector3.UP
	game.emit_cue(game.SPECIAL, source, f.id, f.skin)
	var cloud := Zone.make_poison(f.id, source if not f.grounded else f.p, not f.grounded, f.bolt > 0.0, record, POISON_RADIUS)
	for i in range(game.clouds.size() - 1, -1, -1):
		if game.clouds[i].owner == f.id:
			game.clouds.remove_at(i)
	game.clouds.append(cloud)
	game.effects.record(Effect.POISON_CLOUD, code, f.id, -1)

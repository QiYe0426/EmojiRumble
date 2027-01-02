extends RefCounted
## Base contract for a playable hero in the simulation layer.
## Pure RefCounted — zero rendering or scene dependencies so server/authority.gd
## and the client share identical hero definitions.

const TraitHook = preload("res://scripts/sim/augments/trait_hook.gd")
const EffectCatalog = preload("res://scripts/sim/core/effect_catalog.gd")
const Effect = EffectCatalog.Id
const Cover = preload("res://scripts/sim/cover.gd")
const Terrain = preload("res://scripts/sim/island_geo.gd")

var id: int = 0
var code: String = ""
var effect_ids: Array:
	get:
		return EffectCatalog.BY_HERO.get(code, [])
var tags: PackedStringArray:
	get:
		return EffectCatalog.tag_names_for(effect_ids)
var skill_name: String = ""
var skill_hint: String = ""
var skill_cd: float = 4.2
var skill_range: float = 4.5
var skill_angle: float = 180.0
var fist_range: float = 6.225
var fist_angle: float = 56.0
var fist_time: float = 0.176
var fist_damage: int = 15
var run_speed: float = 8.8
var cast_length: float = 0.54
var cast_delay: float = 16.0 / 60.0
var uses_3d_skill_axis: bool = false
var buffers_skill_aim: bool = false
var armored_on_windup: bool = true
var passive_hook: TraitHook = null


func is_armored(f) -> bool:
	return f.cast_pending and armored_on_windup


func can_preview(_f) -> bool:
	return true


func can_counter_cast(_f) -> bool:
	return false


func special_length(_at: Vector3, _facing: Vector3) -> float:
	return skill_range


func cone_radius(_along: float, _core: bool = false) -> float:
	return 0.0


func skill_contains(f, g, preview_axis: Vector3, _sample, clear_line_fn: Callable) -> bool:
	if not f.active or not g.active or f == g or f.dead > 0.0 or g.dead > 0.0:
		return false
	var source: Vector3 = f.p + Vector3.UP
	var target: Vector3 = g.p + Vector3.UP
	var offset := target - source
	if offset.length_squared() > skill_range * skill_range:
		return false
	if skill_angle < 179.9:
		var dir: Vector3 = preview_axis if preview_axis != Vector3.ZERO else (f.attack_axis() if uses_3d_skill_axis else f.facing)
		if offset.normalized().dot(dir) < cos(deg_to_rad(skill_angle)):
			return false
	return clear_line_fn.call(source, target)


func preview_hits(f, g, axis: Vector3, clear_line_fn: Callable, invulnerable_fn: Callable) -> bool:
	if g.stealth > 0.0 or invulnerable_fn.call(g):
		return false
	return skill_contains(f, g, axis, null, clear_line_fn)


func on_special_press(_game, _f) -> bool:
	return false


func on_cast_start(_game, f) -> void:
	f.skill_cd = f.stats.scaled_skill_cd()


func on_cast_tick(_game, _f, _dt: float) -> bool:
	return false


func on_cast_release(_game, _f, _freeze: float, _sample) -> void:
	pass


func on_early_tick(_game, _f, _dt: float) -> void:
	pass


func cast_velocity(_game, f, _dt: float) -> Vector3:
	return Vector3.UP * float(f.v.y)


func apply_cast_gravity(_f, _dt: float, _gravity: float) -> bool:
	return false


func reset_hero_state(_f) -> void:
	pass


func bot_decide(game, f, rival, dist: float, flags: int) -> Dictionary:
	if flags == 0 and f.skill_cd <= 0.0 and f.bot_special <= 0.0 and dist < skill_range * 0.85 \
			and absf(rival.p.y - f.p.y) < 1.5 and not Cover.blocked(f.p + Vector3.UP, rival.p + Vector3.UP):
		f.bot_special = f.stats.scaled_skill_cd() + game.rng.randf_range(0.6, 2.6)
		return {"flags": flags | game.SKILL, "look": Vector3.ZERO, "handled": false}
	return {"flags": flags, "look": Vector3.ZERO, "handled": false}

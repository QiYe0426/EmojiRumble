extends "res://scripts/sim/heroes/hero_def.gd"
## Hero 3: Ice (冰冰) — quick tap slows in 180 deg fan; charged hold fires a
## 50 m tapered freezing beam and grants one blink step per frozen opponent.

const ICE_TIME := 4.0
const ICE_CHARGE_MIN := 22.0 / 60.0
const ICE_CHARGE_FULL := 3.2
const ICE_TURN_RATE := deg_to_rad(56.0)
const ICE_FAN_RANGE := 13.0
const ICE_BEAM_RANGE := 50.0
const ICE_BASE := 2.0
const ICE_TIP := 5.2
const ICE_DRIFT := 0.8
const ICE_DRIFT_FULL := 0.15
const ICE_GLIDE_SPEED := 4.5
const ICE_WINDOW := 16
const SLOW_TIME := 1.0
const DAMAGE := 16


func _init() -> void:
	id = 3
	code = "ice"
	skill_name = "冰霜锥"
	skill_hint = "点按减速，长按蓄力冻结"
	skill_cd = 5.6
	skill_range = ICE_BEAM_RANGE
	skill_angle = rad_to_deg(atan((ICE_TIP - ICE_BASE) / ICE_BEAM_RANGE))
	fist_range = 7.155
	fist_angle = 47.0
	fist_time = 0.218
	fist_damage = 15
	run_speed = 8.45
	cast_length = 0.58
	cast_delay = ICE_CHARGE_MIN
	uses_3d_skill_axis = true
	buffers_skill_aim = false
	armored_on_windup = true


func is_armored(f) -> bool:
	return f.cast_pending and f.ice_charge <= ICE_CHARGE_MIN + 0.0002


static func duration_for(held: float) -> float:
	if held + 0.00001 < ICE_CHARGE_MIN:
		return 0.0
	return lerpf(0.5, ICE_TIME, clampf(inverse_lerp(ICE_CHARGE_MIN, ICE_CHARGE_FULL, held), 0.0, 1.0))


static func lane_length(start: Vector3, axis: Vector3, radial: Vector3) -> float:
	var near := start + radial * ICE_BASE
	var ray := axis + radial * ((ICE_TIP - ICE_BASE) / ICE_BEAM_RANGE)
	var scale := ray.length()
	if scale < 0.00001:
		return 0.0
	return Cover.clearance(near, ray / scale, ICE_BEAM_RANGE * scale, 0.04) / scale


func special_length(at: Vector3, facing: Vector3) -> float:
	return lane_length(at, facing, Vector3.ZERO)


func cone_radius(along: float, _core: bool = false) -> float:
	return lerpf(ICE_BASE, ICE_TIP, clampf(along / ICE_BEAM_RANGE, 0.0, 1.0))


static func in_frost_fan(f, g, sample, clear_line_fn: Callable) -> bool:
	var source: Vector3 = sample.origin if sample else f.p
	var target: Vector3 = sample.positions[g.id] if sample else g.p
	var delta := target - source
	var axis: Vector3 = sample.axis if sample else f.attack_axis()
	return g.active and g != f and g.dead <= 0.0 \
		and delta.length_squared() <= ICE_FAN_RANGE * ICE_FAN_RANGE \
		and delta.dot(axis) >= -0.00001 \
		and clear_line_fn.call(source + Vector3.UP, target + Vector3.UP)


func skill_contains(f, g, preview_axis: Vector3, sample, clear_line_fn: Callable) -> bool:
	if not f.active or not g.active or f == g or f.dead > 0.0 or g.dead > 0.0:
		return false
	if f.cast_pending and duration_for(f.ice_charge) <= 0.0 and sample == null:
		return in_frost_fan(f, g, null, clear_line_fn)
	var source: Vector3 = (sample.origin if sample else f.p) + Vector3.UP
	var target: Vector3 = (sample.positions[g.id] if sample else g.p) + Vector3.UP
	var offset := target - source
	var dir: Vector3 = sample.axis if sample else (preview_axis if preview_axis != Vector3.ZERO else f.attack_axis())
	var along := offset.dot(dir)
	if along < -0.00001 or along > ICE_BEAM_RANGE + 0.00001:
		return false
	var axis := dir * along
	var radius := cone_radius(along)
	var lateral := offset - axis
	if lateral.length_squared() > (radius + 0.00001) * (radius + 0.00001):
		return false
	var clear := lane_length(source, dir, lateral / radius)
	if clear <= 0.0 or along > clear + 0.00001:
		return false
	return clear_line_fn.call(source, target)


func preview_hits(f, g, axis: Vector3, clear_line_fn: Callable, invulnerable_fn: Callable) -> bool:
	if g.stealth > 0.0 or invulnerable_fn.call(g) or not skill_contains(f, g, axis, null, clear_line_fn):
		return false
	if duration_for(f.ice_charge) <= 0.0:
		return not g.is_armored()
	return true


static func _recoil(f, axis: Vector3, charge: float) -> void:
	var flat_axis := Vector3(axis.x, 0.0, axis.z)
	var kick := -flat_axis * lerpf(2.4, 3.8, charge / ICE_CHARGE_FULL)
	var back: Vector3 = f.p + kick * 0.065
	if not Cover.on_island(back):
		return
	if f.grounded and Cover.floor_at(back, f.p.y + Cover.TOP_SLOP, Cover.BODY_RADIUS) < f.p.y - Cover.STEP_DOWN:
		return
	f.recoil_velocity = kick


func charge_step(game, f, dt: float) -> void:
	f.skill_cd = f.stats.scaled_skill_cd()
	if f.ice_held:
		var yaw: float = f.facing.signed_angle_to(f.aim, Vector3.UP)
		var step := Vector2(yaw, f.aim_pitch - f.attack_pitch).limit_length(ICE_TURN_RATE * dt)
		f.facing = f.facing.rotated(Vector3.UP, step.x).normalized()
		f.attack_pitch += step.y
		f.ice_sights.append(f.attack_axis())
		if f.ice_sights.size() > ICE_WINDOW:
			f.ice_sights.pop_front()
		f.ice_charge = minf(ICE_CHARGE_FULL, f.ice_charge + dt)
		f.cast = maxf(f.cast, f.cast_length - ICE_CHARGE_MIN + 0.01)
		f.recovery = f.cast - 0.05
		return
	var sample = f.ice_snapshot
	var charge: float = sample.charge if sample else f.ice_charge
	var freeze := duration_for(charge)
	f.clear_ice_sights()
	f.cast = f.cast_length - ICE_CHARGE_MIN
	f.recovery = f.cast - 0.05
	if freeze > 0.0:
		on_cast_release(game, f, freeze, sample)
		_recoil(f, sample.axis if sample else f.attack_axis(), charge)
	else:
		f.cast_pending = false
		for g in game.players:
			if sample and not (sample.eligible & (1 << g.id)):
				continue
			if not game.invulnerable(g) and not game.armored(g) and in_frost_fan(f, g, sample, game.clear_line):
				g.slowed = maxf(g.slowed, SLOW_TIME * g.stats.cc_duration_scale)
				game.effects.record(Effect.SLOW, code, f.id, g.id)
				f.cast_hits += 1
		game.emit_cue(game.FROST_FAN, (sample.origin if sample else f.p) + Vector3.UP, f.id, f.cast_hits)
	f.ice_charge = 0.0


func on_early_tick(game, f, dt: float) -> void:
	if f.cast_pending and not f.ice_held and f.dead <= 0.0 and f.hitstop <= 0.0 and f.carried_by < 0:
		charge_step(game, f, dt)
		if f.hitstop <= 0.0:
			f.cast += dt
			f.recovery += dt


func on_cast_tick(game, f, dt: float) -> bool:
	if f.cast_pending:
		charge_step(game, f, dt)
	return false


func on_cast_release(game, f, freeze: float, sample) -> void:
	f.cast_pending = false
	var record = game.start_sweep_record(f)
	if sample:
		record.origin = sample.origin
		record.facing = sample.axis
		record.airborne = sample.airborne
	var source: Vector3 = record.origin + Vector3.UP
	game.emit_cue(game.SPECIAL, source, f.id, f.skin)
	var charged: bool = f.bolt > 0.0
	for g in game.players:
		if sample and not (sample.eligible & (1 << g.id)):
			continue
		if game.winner >= 0 or game.invulnerable(g) or not game.skill_contains(f, g, record.facing, sample):
			continue
		var target: Vector3 = sample.positions[g.id] if sample else g.p
		var offset: Vector3 = target - record.origin
		var bearing: Vector3 = game.flat(offset).normalized()
		if bearing.is_zero_approx():
			bearing = f.facing
		var factor := 1.0 if f.human else 0.78
		var hit = game.make_contact(g, record.origin, 0.0, bearing, false)
		hit.at = target
		game.combat.apply_hit(f, g, bearing, roundi(DAMAGE * factor), 2.0, 0.0, true, false, 0.0, TraitHook.HitSource.SKILL)
		if g.dead <= 0.0 and not game.armored(g):
			g.clear_buffers()
			g.frozen = freeze * g.stats.cc_duration_scale
			g.ice_cracked = false
			g.v = Vector3.ZERO
			hit.frozen = true
			game.effects.record(Effect.FREEZE, code, f.id, g.id)
		if not hit.armored:
			game.set_reaction(g, id, hit.dir)
		if hit.frozen:
			f.ice_steps += 1
			game.effects.record(Effect.BLINK_CHARGE, code, f.id, f.id)
			game.emit_cue(game.ICE_FORM, g.p + Vector3.UP, f.id, 0, g.id)
		game.combat.electrify(f, g, charged)
		hit.velocity = g.v
		record.hits.append(hit)
		f.cast_hits += 1
	game.finish_skill_result(f, record)


func cast_velocity(game, f, dt: float) -> Vector3:
	var velocity: Vector3 = Vector3.UP * float(f.v.y)
	if f.cast_pending and not f.grounded:
		var speed := ICE_GLIDE_SPEED * (0.5 if f.slowed > 0.0 else 1.0)
		var horizontal := Vector3(f.v.x, 0.0, f.v.z).limit_length(speed)
		var steered: Vector3 = game.steer_velocity(horizontal, f.desired * speed, false, dt * (0.40 if f.desired.is_zero_approx() else 0.68))
		velocity += steered
	return velocity


func apply_cast_gravity(f, dt: float, gravity: float) -> bool:
	if f.cast_pending and not f.grounded:
		if f.v.y > 0.0:
			f.v.y -= gravity * dt
		if f.v.y <= 0.0:
			f.v.y = -lerpf(ICE_DRIFT, ICE_DRIFT_FULL, f.ice_charge / ICE_CHARGE_FULL)
		return true
	return false


func reset_hero_state(f) -> void:
	f.clear_ice_sights()
	f.ice_charge = 0.0
	f.ice_steps = 0
	f.blink_serial = 0
	f.ice_held = false


func bot_decide(game, f, rival, dist: float, flags: int) -> Dictionary:
	if f.cast_pending and f.ice_held:
		if f.target >= 0 and game.players[f.target].dead <= 0.0:
			var aim: Vector3 = (game.players[f.target].p - f.p).normalized()
			if not game.flat(aim).is_zero_approx():
				f.aim = game.flat(aim).normalized()
				f.aim_pitch = game.elevation(aim)
		if f.ice_charge >= 0.82:
			f.ice_held = false
		return {"flags": flags, "look": Vector3.ZERO, "handled": true}
	return super.bot_decide(game, f, rival, dist, flags)

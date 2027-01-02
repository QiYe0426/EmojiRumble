extends "res://scripts/sim/heroes/hero_def.gd"
## Hero 1: Devil (小恶魔) — stealth, shadow rift dash with core/suction lanes,
## and 5-energy shadow vortex storm.

const STEALTH_TIME := 6.0
const DEVIL_START := 6.0 / 60.0
const DEVIL_RUN := 12.0 / 60.0
const DEVIL_WIDTH := 3.45
const DEVIL_CORE := 1.50
const VORTEX_COST := 5
const VORTEX_RADIUS := Terrain.RADIUS * 0.75
const VORTEX_DURATION := 10.0
const VORTEX_CD := 1.5
const VORTEX_EDGE := 1.0
const VORTEX_EXTINCTION := 0.14
const VORTEX_DENSE := 2.0
const VORTEX_SIGHT := 5.0
const VORTEX_LANDING_SIGHT := 3.0
# Increments of smoothstep at the fifths of the soft edge. Each concentric
# cylinder represents the middle of its band, as in vortex_view.gd.
const SAND_WEIGHTS := [0.104, 0.248, 0.296, 0.248, 0.104]


class DevilPassive extends TraitHook:
	func on_after_damage(ctx: HitContext) -> void:
		if ctx.self_hit or ctx.final_damage <= 0:
			return
		var f = ctx.attacker
		# Sample a whole swing or blast before revealing so simultaneous hits
		# each grant energy regardless of seat order.
		if f.stealth > 0.0 or f.shadow_strike:
			if f.vortex_left <= 0.0:
				f.devil_energy = mini(VORTEX_COST, f.devil_energy + 1)
			if f.stealth > 0.0:
				f.stealth = 0.0
				f.skill_buffer = 0.0
				f.skill_aim = Vector3.ZERO
				f.skill_cd = f.stats.scaled_skill_cd()


func _init() -> void:
	id = 1
	code = "devil"
	skill_name = "魔影裂隙"
	skill_hint = "隐身 %d 秒，伤到对手会现身" % STEALTH_TIME
	skill_cd = 3.8
	skill_range = 5.6
	skill_angle = rad_to_deg(atan(DEVIL_WIDTH / 5.6))
	fist_range = 5.91
	fist_angle = 61.0
	fist_time = 0.14
	fist_damage = 12
	run_speed = 9.8
	cast_length = 22.0 / 60.0
	cast_delay = DEVIL_START
	uses_3d_skill_axis = true
	buffers_skill_aim = true
	armored_on_windup = true
	passive_hook = DevilPassive.new()


func can_preview(f) -> bool:
	return f.stealth > 0.0 or is_vortex_dash(f)


func cone_radius(along: float, core: bool = false) -> float:
	var r := DEVIL_CORE if core else DEVIL_WIDTH
	return r * clampf(along / skill_range, 0.0, 1.0)


static func in_vortex(owner, p: Vector3) -> bool:
	return owner.vortex_left > 0.0 and Vector3(p.x - owner.vortex_center.x, 0.0, p.z - owner.vortex_center.z).length_squared() <= VORTEX_RADIUS * VORTEX_RADIUS + 0.0001


static func sand_fraction(a: Vector3, b: Vector3, center: Vector3) -> float:
	# Parameterize the segment about its midpoint, from -0.5 to +0.5.
	# Swapping the endpoints then produces the exact same chord lengths.
	var x := (a.x + b.x) * 0.5 - center.x
	var z := (a.z + b.z) * 0.5 - center.z
	var dx := b.x - a.x
	var dz := b.z - a.z
	var span_sq := dx * dx + dz * dz
	var mid_sq := x * x + z * z
	var dot := absf(x * dx + z * dz)
	const CORE := VORTEX_RADIUS - VORTEX_EDGE
	if mid_sq + span_sq * 0.25 + dot <= CORE * CORE:
		return 1.0

	# Near-vertical rays have constant density. Use the continuous edge
	# profile directly here to match the shader and avoid a tiny divisor.
	if span_sq < 0.0001 * 0.0001:
		return smoothstep(0.0, VORTEX_EDGE, VORTEX_RADIUS - sqrt(mid_sq))
	var projection := dot / span_sq
	var cross := x * dz - z * dx
	var perpendicular_sq := cross * cross / span_sq
	var fraction := 0.0
	for i in SAND_WEIGHTS.size():
		var r := VORTEX_RADIUS - (i + 0.5) * VORTEX_EDGE / SAND_WEIGHTS.size()
		var chord_sq := r * r - perpendicular_sq
		if chord_sq <= 0.0:
			break
		var half_chord := sqrt(chord_sq / span_sq)
		var start := maxf(-0.5, projection - half_chord)
		if start >= 0.5:
			break
		var end := minf(0.5, projection + half_chord)
		fraction += (end - start) * SAND_WEIGHTS[i]
	return fraction


static func is_vortex_ready(f) -> bool:
	return f.skin == 1 and f.devil_energy >= VORTEX_COST and f.vortex_left <= 0.0


static func is_vortex_dash(f) -> bool:
	return f.skin == 1 and in_vortex(f, f.p)


static func is_rift_running(f) -> bool:
	if f.skin != 1 or f.cast <= 0.0:
		return false
	var age: float = f.cast_length - f.cast
	return age >= DEVIL_START - 0.001 and age < DEVIL_START + DEVIL_RUN + 0.001


func skill_contains(f, g, preview_axis: Vector3, _sample, clear_line_fn: Callable) -> bool:
	if not f.active or not g.active or f == g or f.dead > 0.0 or g.dead > 0.0:
		return false
	var source: Vector3 = f.p + Vector3.UP
	var target: Vector3 = g.p + Vector3.UP
	var offset := target - source
	var dir: Vector3 = preview_axis if preview_axis != Vector3.ZERO else f.attack_axis()
	var along := offset.dot(dir)
	if along < -0.00001 or along > skill_range + 0.00001:
		return false
	var axis := dir * along
	var radius := cone_radius(along)
	var lateral := offset - axis
	if lateral.length_squared() > (radius + 0.00001) * (radius + 0.00001):
		return false
	return clear_line_fn.call(source + axis, target)


func preview_hits(f, g, axis: Vector3, clear_line_fn: Callable, invulnerable_fn: Callable) -> bool:
	if g.stealth > 0.0 or invulnerable_fn.call(g) or not skill_contains(f, g, axis, null, clear_line_fn):
		return false
	var delta: Vector3 = g.p - f.p
	var along := delta.dot(axis)
	var core := (delta - axis * along).length() <= cone_radius(along, true) + 0.00001
	return core or (g.carried_by < 0 and g.ice_flight <= 0.0 and not g.is_armored())


func on_special_press(game, f) -> bool:
	if is_vortex_ready(f) or (f.vortex_left > 0.0 and not is_vortex_dash(f)):
		f.skill_buffer = 0.0
		f.skill_aim = Vector3.ZERO
		return true
	if f.stealth <= 0.0 and f.vortex_left <= 0.0:
		f.stealth = STEALTH_TIME
		game.effects.record(Effect.STEALTH, code, f.id, f.id)
		f.skill_buffer = 0.0
		f.skill_aim = Vector3.ZERO
		return true
	return false


func on_cast_start(_game, f) -> void:
	f.shadow_rift = f.stealth > 0.0
	f.stealth = 0.0
	f.skill_cd = f.stats.scaled_skill_cd(VORTEX_CD) if is_vortex_dash(f) else f.stats.scaled_skill_cd()


func on_cast_release(game, f, _freeze: float, _sample) -> void:
	var record = game.start_sweep_record(f)
	var source: Vector3 = record.origin + Vector3.UP
	game.emit_cue(game.SPECIAL, source, f.id, f.skin)
	f.rift_record = record
	f.rift_release_clock = game.clock
	f.rift_bolt = f.bolt > 0.0
	f.travel_limit = skill_range
	var exit := Cover.rift_exit(f.p + record.facing * f.travel_limit)
	var projected: Vector3 = f.p + record.facing * f.travel_limit
	f.rift_rise = exit.y - projected.y if exit.y > Terrain.height_at(exit.x, exit.z) + 0.001 else 0.0
	f.shield = DEVIL_RUN + 0.075
	game.effects.record(Effect.SHIELD, code, f.id, f.id)
	f.v = Vector3.ZERO


func apply_cast_gravity(f, _dt: float, _gravity: float) -> bool:
	if f.cast_pending:
		f.v.y = 0.0
		return true
	return false


func on_cast_tick(game, f, dt: float) -> bool:
	if not f.rift_record or not is_rift_running(f):
		return false
	var elapsed: float = f.cast_length - f.cast - DEVIL_START
	var t := clampf((elapsed + dt) / DEVIL_RUN, 0.0, 1.0)
	var progress := 0.5 - 0.5 * cos(t * PI)
	var axis: Vector3 = f.rift_record.facing
	var origin: Vector3 = f.rift_record.origin
	var start: float = f.travel
	f.travel = f.travel_limit * progress
	f.p = origin + axis * f.travel
	f.p.y += f.rift_rise * progress
	f.grounded = false
	if Cover.on_island(f.p):
		f.p.y = maxf(f.p.y, Terrain.height_at(f.p.x, f.p.z))
		f.grounded = is_equal_approx(f.p.y, Cover.floor_at(f.p, f.p.y + 0.001, Cover.BODY_RADIUS))
	for g in game.players:
		if f == g or game.invulnerable(g) or (f.cast_mask & (1 << g.id)) or game.winner >= 0:
			continue
		var along: float = axis.dot(g.p - origin)
		if along < start - 0.00001 or along > f.travel + 0.00001:
			continue
		var lane := origin + axis * along
		var lateral: Vector3 = g.p - lane
		var across := lateral.length()
		if across > cone_radius(along) + 0.00001:
			continue
		var core := across <= cone_radius(along, true) + 0.00001
		if not game.clear_line(lane + Vector3.UP, g.p + Vector3.UP):
			continue
		if not core and (g.carried_by >= 0 or g.ice_flight > 0.0 or game.armored(g)):
			continue
		f.cast_mask |= 1 << g.id
		if f.shadow_rift and f.vortex_left <= 0.0:
			f.devil_energy = mini(VORTEX_COST, f.devil_energy + 1)
		f.cast_hits += 1
		var damage := 0
		var inward := -lateral.normalized() if across > 0.001 else Vector3.ZERO
		var grounded: bool = g.grounded
		var time := maxf(elapsed, f.rift_release_clock - game.clock)
		var hit = game.make_contact(g, f.p, maxf(0.0, time), inward, not core or not g.ice_cracked)
		hit.core = core
		if core:
			damage = 23 if f.human else 18
			damage = game.combat.apply_hit(
				f, g,
				inward if not inward.is_zero_approx() else f.facing,
				damage, 2.0, game.LIGHT_STOP, not f.pierce_stopped, false, DEVIL_RUN, TraitHook.HitSource.SKILL
			)
			hit.ice_cracked = g.ice_cracked
			f.pierce_stopped = true
			game.combat.electrify(f, g, f.rift_bolt)
		elif g.frozen <= 0.0:
			game.combat.interrupt(g, true, code, f.id)
		if g.dead <= 0.0 and not game.armored(g) and g.carried_by < 0 and g.ice_flight <= 0.0:
			g.clear_buffers()
			g.dash = 0.0
			g.pull_left = DEVIL_RUN
			g.pull_step = 0.0
			g.pull_vector = -lateral
			g.impact_dir = inward
			if g.frozen <= 0.0:
				game.set_reaction(g, id, inward)
			g.stun = maxf(g.stun, DEVIL_RUN)
			game.effects.record(Effect.PULL, code, f.id, g.id)
			# A core hit already reported its stun unless the ice absorbed it.
			if not core or hit.ice_cracked:
				game.effects.record(Effect.HIT_STUN, code, f.id, g.id)
			g.grounded = grounded and lateral.y >= -0.001
			g.v = Vector3.ZERO
		hit.velocity = g.v
		if f.rift_record:
			f.rift_record.hits.append(hit)
		game.emit_cue(game.PIERCE, g.p + Vector3.UP, f.id, damage, g.id)
	if t >= 0.999 or game.winner >= 0:
		f.cast = minf(f.cast, cast_length - DEVIL_START - DEVIL_RUN - 0.002)
		var record = f.rift_record
		f.rift_record = null
		game.finish_skill_result(f, record)
	return true


func reset_hero_state(f) -> void:
	f.stealth = 0.0
	f.devil_energy = 0
	f.vortex_left = 0.0
	f.vortex_center = Vector3.ZERO
	f.vortex_cycle = false
	f.shadow_rift = false
	f.shadow_strike = false


func bot_decide(game, f, rival, dist: float, flags: int) -> Dictionary:
	if game.can_place_vortex(f):
		game.place_vortex(f.id, f.p.lerp(rival.p, 0.5).limit_length(Terrain.RADIUS - 0.25))
	var look := Vector3.ZERO
	if flags == 0 and f.skill_cd <= 0.0 and f.bot_special <= 0.0 and not game.hard_controlled(f):
		if f.vortex_left <= 0.0 and f.stealth <= 0.0 and dist < 10.0:
			flags |= game.SKILL
			f.bot_special = game.rng.randf_range(0.35, 0.7)
			f.next_attack = maxf(f.next_attack, f.bot_special + 0.25)
		elif (f.stealth > 0.0 or is_vortex_dash(f)) and dist < skill_range * 0.9 and absf(rival.p.y - f.p.y) < 1.5:
			flags |= game.SKILL
			look = (rival.p - f.p).normalized()
	return {"flags": flags, "look": look, "handled": false}

extends RefCounted
## Authoritative combat resolution & unified Trait/Augment hook pipeline.
## Keeps damage, knockback, punches, grabs, dives, ice carry/throw, bomb
## deflection, and interruptions cleanly isolated from the main tick loop.

const Fighter = preload("res://scripts/sim/core/fighter.gd")
const Controls = preload("res://scripts/sim/core/control_system.gd")
const Effect = preload("res://scripts/sim/core/effect_catalog.gd").Id
const TraitHook = preload("res://scripts/sim/augments/trait_hook.gd")
const Cover = preload("res://scripts/sim/cover.gd")
const Terrain = preload("res://scripts/sim/island_geo.gd")
const HeroRegistry = preload("res://scripts/sim/heroes/hero_registry.gd")

var _game_ref: WeakRef


func _init(owner_game) -> void:
	_game_ref = weakref(owner_game)


var game:
	get:
		return _game_ref.get_ref() if _game_ref != null else null


func fire_action_hooks(f: Fighter, action: int) -> void:
	for hook in f.active_hooks():
		hook.on_action(game, f, action)


func fire_ko_hooks(killer: Fighter, victim: Fighter) -> void:
	if killer != null:
		for hook in killer.active_hooks():
			hook.on_ko(game, killer, victim)


func tick_hooks(f: Fighter, dt: float) -> void:
	for hook in f.active_hooks():
		hook.on_tick(game, f, dt)


func deal_damage(ctx: TraitHook.HitContext) -> int:
	var f: Fighter = ctx.attacker
	var g: Fighter = ctx.victim
	# Universal status: bleeding doubles incoming damage regardless of source.
	if g.bleeding > 0.0:
		ctx.damage *= 2
	if not ctx.self_hit and f.stats.damage_mult != 1.0:
		ctx.damage = maxi(1, roundi(float(ctx.damage) * f.stats.damage_mult))
	for hook in f.active_hooks():
		hook.on_before_damage(ctx)
	if g != f:
		for hook in g.active_hooks():
			hook.on_before_damage(ctx)
	ctx.final_damage = maxi(0, ctx.damage)
	g.hp = mini(game.MAX_PERCENT, g.hp + ctx.final_damage)
	if not ctx.self_hit:
		f.damage += ctx.final_damage
		game.credit_hit(f, g)
	game.effects.record_damage(ctx)
	return ctx.final_damage


func run_after_damage_hooks(ctx: TraitHook.HitContext) -> void:
	if ctx.depth > 0:
		return
	var f: Fighter = ctx.attacker
	var g: Fighter = ctx.victim
	for hook in f.active_hooks():
		hook.on_after_damage(ctx)
	if g != f:
		for hook in g.active_hooks():
			hook.on_after_damage(ctx)


func apply_hit(f: Fighter, g: Fighter, dir: Vector3, damage: int, force: float,
		pause: float = 0.0, stop_attacker: bool = true, wall_launch: bool = false,
		fixed_stun: float = 0.0, source: int = TraitHook.HitSource.PUNCH, depth: int = 0,
		heavy_punch: bool = false, hammer_hit: bool = false) -> int:
	var self_blast := f == g
	var blocked_by_invuln: bool = (not g.active or g.dead > 0.0 or g.shield > 0.0 or g.dash > 0.025) if depth > 0 else game.invulnerable(g)
	if game.winner >= 0 or not f.active or g.dead > 0.0 or (not self_blast and blocked_by_invuln):
		return 0
	var ctx := TraitHook.HitContext.new()
	ctx.game = game
	ctx.attacker = f
	ctx.victim = g
	ctx.source = source
	ctx.dir = dir
	ctx.damage = damage
	ctx.force = force
	ctx.pause = pause
	ctx.stop_attacker = stop_attacker
	ctx.wall_launch = wall_launch
	ctx.fixed_stun = fixed_stun
	ctx.depth = depth
	ctx.self_hit = self_blast
	ctx.protected = not self_blast and Controls.is_immune(g, Controls.Kind.HIT_STUN)
	ctx.cracked_ice = g.frozen > 0.0 and not g.ice_cracked
	ctx.heavy_punch = heavy_punch
	ctx.hammer_hit = hammer_hit
	if ctx.cracked_ice:
		g.ice_cracked = true
		game.effects.record(Effect.ICE_CRACKED, ctx.effect_source(), f.id, g.id)
	elif not ctx.protected:
		interrupt(g, true, ctx.effect_source(), f.id)
	var dealt := deal_damage(ctx)
	if self_blast:
		g.dash = 0.0
		g.shield = 0.0
		g.attacker = -1
		g.last_hit = 0.0
		g.hit_path.clear()
	var eff_force := ctx.force * (1.0 if self_blast else f.stats.knockback_mult) * g.stats.knockback_taken_mult
	var stop: float = ctx.pause if ctx.pause > 0.0 else (game.HEAVY_STOP if eff_force > 11.0 else game.LIGHT_STOP)
	var victim_stop: float = 3.0 / 60.0 if stop >= game.HEAVY_STOP else 2.0 / 60.0
	g.hitstop = maxf(g.hitstop, minf(stop, victim_stop))
	if ctx.stop_attacker and f.dead <= 0.0:
		f.hitstop = maxf(f.hitstop, stop)
	g.impact_dir = ctx.dir
	g.flash = game.HIT_TIME * (1.0 if eff_force > 11.0 else 0.78)
	if not ctx.protected and not ctx.cracked_ice:
		var growth := g.hp / (g.hp + 260.0)
		var speed := eff_force + minf(1.9 * eff_force + 12.0, 75.0 - eff_force) * growth
		var lift := 2.6 + eff_force * 0.20 + growth * 15.0
		var duration := ctx.fixed_stun if ctx.fixed_stun > 0.0 else minf(0.075 + eff_force * 0.0055 + growth * 0.60, 1.18 * lift / game.GRAVITY)
		if ctx.fixed_stun <= 0.0 and eff_force <= 6.2:
			var jab := minf(0.10, 0.06 + growth * 0.22)
			duration = lerpf(jab, duration, smoothstep(90.0, 235.0, g.hp))
		Controls.apply(g, Controls.Kind.HIT_STUN, duration, Controls.Origin.CONFIRMED_HIT)
		g.wall_armed = ctx.wall_launch
		g.v = ctx.dir * speed + Vector3.UP * lift
		g.grounded = false
		g.jumps = mini(g.jumps, maxi(1, g.stats.max_jumps - 1))
		game.effects.record_impact(ctx)
	game.emit_cue(game.HIT, g.p + Vector3.UP, f.id, dealt, g.id)
	run_after_damage_hooks(ctx)
	return dealt


func apply_poison_damage(owner: Fighter, g: Fighter, base_damage: int) -> int:
	var ctx := TraitHook.HitContext.new()
	ctx.game = game
	ctx.attacker = owner
	ctx.victim = g
	ctx.source = TraitHook.HitSource.POISON
	ctx.damage = base_damage
	var dealt := deal_damage(ctx)
	game.emit_cue(game.TOXIN, g.p + Vector3.UP, owner.id, dealt, g.id)
	run_after_damage_hooks(ctx)
	return dealt


func electrify(f: Fighter, g: Fighter, charged: bool) -> void:
	if charged and Controls.apply(g, Controls.Kind.PARALYSIS, game.PARALYSIS_TIME) == Controls.Result.APPLIED:
		f.bolt = 0.0
		game.effects.record(Effect.PARALYSIS, &"bolt", f.id, g.id)


func drop_ice(f: Fighter) -> void:
	if f.carrying < 0:
		return
	var ice: Fighter = game.players[f.carrying]
	f.carrying = -1
	ice.carried_by = -1
	ice.grounded = false
	ice.v = f.facing * 3.6


func break_ice(ice: Fighter, source: StringName = &"thaw", actor: int = -1) -> void:
	if ice.frozen <= 0.0:
		return
	if ice.carried_by >= 0:
		drop_ice(game.players[ice.carried_by])
	ice.frozen = 0.0
	ice.ice_cracked = false
	if ice.reaction_skin == HeroRegistry.Id.ICE:
		if ice.pull_left > 0.0:
			game.set_reaction(ice, HeroRegistry.Id.DEVIL, ice.impact_dir)
		else:
			game.set_reaction(ice)
	ice.ice_thrower = -1
	ice.ice_flight = 0.0
	game.effects.record(Effect.ICE_BREAK, source, actor, ice.id)
	game.emit_cue(game.ICE_BREAK, ice.p + Vector3.UP, ice.id, 0, ice.id)


func handle_ice(f: Fighter) -> bool:
	if f.carrying >= 0:
		var ice: Fighter = game.players[f.carrying]
		drop_ice(f)
		ice.ice_thrower = f.id
		ice.ice_flight = 0.90
		Controls.apply(ice, Controls.Kind.FREEZE, 1.0, Controls.Origin.MOTION_FLOOR)
		game.credit_hit(f, ice)
		ice.v = game.ice_velocity(f.facing)
		f.recoil_velocity = -f.facing * 3.5
		game.effects.record(Effect.ICE_THROW, &"ice_throw", f.id, ice.id)
		game.emit_cue(game.ICE_THROW, ice.p + Vector3.UP, f.id, 0, ice.id)
		return true
	var ice: Fighter = game.nearby_ice(f)
	if not ice:
		return false
	f.carrying = ice.id
	f.fist = 0.0
	f.throw_cd = 0.12
	f.skill_buffer = 0.0
	f.skill_aim = Vector3.ZERO
	f.dash_buffer = 0.0
	f.dive_buffer = 0.0
	f.item_buffer = 0.0
	ice.carried_by = f.id
	ice.v = Vector3.ZERO
	ice.grounded = false
	Controls.apply(ice, Controls.Kind.FREEZE, 1.5, Controls.Origin.MOTION_FLOOR)
	ice.p = game.lift_at(f)
	game.effects.record(Effect.ICE_CARRIED, &"ice_grab", f.id, ice.id)
	game.emit_cue(game.ICE_GRAB, ice.p + Vector3.UP, f.id, 0, ice.id)
	return true


func check_flight(ice: Fighter, prev: Vector3, dt: float) -> void:
	var owner: Fighter = game.players[ice.ice_thrower]
	ice.ice_flight = maxf(0.0, ice.ice_flight - dt)
	var collision: bool = game.flat(ice.p - prev - ice.v * dt).length() > 0.01
	var direction: Vector3 = game.flat(ice.v).normalized()
	for victim in game.players:
		if victim == ice or victim == owner or game.invulnerable(victim):
			continue
		if absf(victim.p.y - ice.p.y) > 1.64 or game.flat(ice.p - victim.p).length() > 1.54:
			continue
		if Cover.blocked(ice.p + Vector3.UP, victim.p + Vector3.UP):
			continue
		apply_hit(owner, victim, direction, 24, 15.0, 0.0, true, false, 0.0, TraitHook.HitSource.ICE_FLIGHT)
		collision = true
		break
	if ice.grounded or collision or ice.ice_flight <= 0.0:
		break_ice(ice, &"ice_throw", owner.id)
		ice.v = direction * 3.0 + Vector3.UP * 1.4
		Controls.apply(ice, Controls.Kind.HIT_STUN, 0.12, Controls.Origin.MOTION_FLOOR)
		game.effects.record(Effect.HIT_STUN, &"ice_throw", owner.id, ice.id)
		ice.grounded = false


func throw_enemy(f: Fighter) -> void:
	f.cancel_charge()
	f.throw_buffer = 0.0
	f.facing = f.aim
	f.shield = 0.0
	f.dash = 0.0
	f.dash_followup = 0.0
	f.lunge = 0.0
	f.cancel_dive()
	f.cast = 0.0
	f.jab_buffer = 0.0
	f.throw_cd = f.stats.scaled_throw_cd()
	f.recovery = 0.17
	f.fist = game.RETURN_TIME
	f.punch_pending = false
	f.strike_delay = 0.0
	f.strike_kind = 1
	f.strike_angle = minf(game.angle_for_fighter(f, 1), rad_to_deg(acos(game.THROW_DOT)))
	f.strike_reach = f.stats.throw_range
	f.strike_offset = f.facing * f.stats.throw_range
	f.strike_bomb = false
	f.strike_kick = false
	fire_action_hooks(f, TraitHook.ActionKind.THROW)
	if handle_ice(f):
		return
	var grabbed: Fighter
	var nearest: float = f.stats.throw_range + 0.001
	for g in game.players:
		if game.armored(g) or absf(g.p.y - f.p.y) > 1.65 or not game.in_sector(f, g, 1, f.facing):
			continue
		var d: Vector3 = game.flat(g.p - f.p)
		if d.length() < nearest and d.normalized().dot(f.facing) >= game.THROW_DOT:
			nearest = d.length()
			grabbed = g
	if not grabbed:
		f.throw_cd = 0.48 * f.stats.cooldown_scale * (f.stats.throw_cd / Fighter.FighterStats.BASE_THROW_CD)
		game.emit_cue(game.SWING, f.p + Vector3.UP, f.id, 0)
		return
	apply_hit(f, grabbed, f.facing, 14, 15.5, 0.0, true, false, 0.0, TraitHook.HitSource.THROW)
	if grabbed.dead <= 0.0 and grabbed.frozen <= 0.0:
		grabbed.v.y = maxf(grabbed.v.y, 8.4)
		Controls.apply(grabbed, Controls.Kind.HIT_STUN, 0.32, Controls.Origin.CONFIRMED_HIT)
	electrify(f, grabbed, f.bolt > 0.0)
	game.emit_cue(game.THROW, grabbed.p + Vector3.UP, f.id, grabbed.id)


func slam(f: Fighter) -> void:
	var power := f.dive_power
	f.cancel_dive()
	f.dive_recovery = game.DIVE_RECOVERY
	f.recovery = 0.0
	f.v = Vector3.ZERO
	f.shield = 0.0
	game.emit_cue(game.SLAM, f.p, f.id, 0)
	var charged := f.bolt > 0.0
	f.shadow_strike = f.stealth > 0.0
	var slam_radius: float = game.SLAM_RADIUS * f.stats.slam_radius_mult
	var v_limit: float = 1.25 * maxf(1.0, f.stats.slam_radius_mult * 0.75)
	for g in game.players:
		if game.winner >= 0:
			break
		if f == g or game.invulnerable(g):
			continue
		var d: Vector3 = game.flat(g.p - f.p)
		if d.length() > slam_radius or absf(g.p.y - f.p.y) > v_limit or Cover.blocked(f.p + Vector3.UP, g.p + Vector3.UP):
			continue
		apply_hit(f, g, d.normalized() if d.length() > 0.01 else f.facing,
			roundi(15 + 11 * power), 9.5 + 5.5 * power, game.HEAVY_STOP, true, false, 0.0, TraitHook.HitSource.SLAM)
		electrify(f, g, charged)
	f.shadow_strike = false


func deflect(f: Fighter, kind: int, old = null, path: Vector3 = Vector3.ZERO) -> void:
	if path.is_zero_approx():
		path = f.strike_offset if not f.strike_offset.is_zero_approx() else f.facing * f.strike_reach
	if not old:
		old = game.first_bomb(f, path, 0.0, true)
		if not old:
			return
	var heading: Vector3 = game.flat(path).normalized()
	if heading.is_zero_approx():
		heading = f.facing
	var pos: Vector3 = old.position()
	f.strike_kick = f.grounded and old.grounded()
	var batted = game.bomb_for(f, heading, game.BOMB_BAT_DISTANCE[kind], pos - Vector3.UP * game.BOMB_RADIUS, old.age)
	batted.safe_owner = old.safe_owner if f.id == old.owner else false
	game.bombs[game.bombs.find(old)] = batted
	game.effects.record(Effect.BOMB_DEFLECT, &"bomb", f.id, -1)
	f.lunge_pending = false
	f.hitstop = maxf(f.hitstop, 0.033)
	game.emit_cue(game.REFLECT, pos, f.id, old.owner)


func aim_punch(f: Fighter, contact_kind: int = -1) -> bool:
	var path: Vector3
	var target: Fighter
	var axis := f.attack_axis()
	if f.strike_angle <= 0.0:
		path = game.straight_offset(f, f.strike_kind, axis, game.players, contact_kind >= 0)
	else:
		target = game.strike_target(f, f.strike_kind, axis, game.players, f.strike_lock, contact_kind >= 0)
		path = axis * ((target.p - f.p).dot(axis) if target else f.strike_reach)
	var lead := maxf(0.0, f.fist - game.RETURN_TIME) if f.punch_pending else 0.0
	var bomb = game.first_bomb(f, path, lead, contact_kind >= 0)
	f.strike_bomb = bomb != null
	f.strike_kick = f.grounded and bomb != null and bomb.grounded(lead)
	if bomb:
		f.strike_lock = -1
		f.strike_offset = bomb.position(lead) - f.p - Vector3.UP
		if contact_kind >= 0:
			deflect(f, contact_kind, bomb, path)
		return false
	f.strike_lock = target.id if target else -1
	f.strike_offset = path
	return target != null or f.strike_angle <= 0.0


func assist_step(f: Fighter, dt: float, preview: bool = false) -> Vector3:
	if not f.punch_pending or f.lunge_pending or f.strike_delay <= 0.0:
		return Vector3.ZERO
	var now: float = 1.0 - (f.fist - game.RETURN_TIME - (dt if preview else 0.0)) / f.strike_delay
	var plant: float = game.JAB_PLANT if f.strike_kind == 0 and f.strike_angle > 0.0 else 1.0
	var pulse := smoothstep(0.0, plant, now) - smoothstep(0.0, plant, now - dt / f.strike_delay)
	if pulse <= 0.000001:
		return Vector3.ZERO
	var shift: Vector3
	if f.strike_angle <= 0.0:
		if not f.grounded:
			return Vector3.ZERO
		shift = game.flat(f.attack_axis()) * minf(game.ASSIST_DISTANCE[1] * pulse, maxf(0.0, f.strike_offset.length() - 1.40))
	else:
		if f.strike_lock < 0:
			return Vector3.ZERO
		var target: Fighter = game.players[f.strike_lock]
		if not game.visible_to(f, target.p) or not game.in_sector(f, target, f.strike_kind, f.attack_axis()):
			return Vector3.ZERO
		var delta: Vector3 = game.flat(target.p - f.p)
		var gap := delta.length()
		if gap <= 1.90:
			return Vector3.ZERO
		var direction := delta / gap
		var weight := smoothstep(1.90, 4.15, gap) * clampf(1.0 + f.desired.dot(direction), 0.0, 1.0)
		shift = direction * minf(gap - 1.90, game.ASSIST_DISTANCE[f.strike_kind] * pulse * weight)
	var next := f.p + shift
	if game.flat(next).length() > Terrain.RADIUS - 0.20 and game.flat(next).length_squared() > game.flat(f.p).length_squared():
		return Vector3.ZERO
	if f.grounded and Cover.floor_at(next, f.p.y + 0.08, 0.24) < f.p.y - 0.40:
		return Vector3.ZERO
	return shift


func strike(f: Fighter) -> void:
	var rushing := f.dash > 0.0 or f.dash_followup > 0.0
	var strength := smoothstep(0.12, 1.0, f.power)
	var kind: int = game.attack_type(f)
	f.strike_delay = game.punch_delay(f)
	f.facing = f.aim
	f.attack_pitch = f.aim_pitch
	if rushing:
		f.lunge = 0.22
		f.dash = 0.0
		f.dash_followup = 0.0
		f.v = f.facing * 10.5 + Vector3.UP * f.v.y
		game.emit_cue(game.LUNGE, f.p + Vector3.UP, f.id, 0)
	f.strike_reach = game.reach_for_fighter(f, kind)
	f.strike_kind = kind
	f.strike_angle = 0.0 if rushing or f.charging or f.power > 0.0 else game.angle_for_fighter(f, kind)
	f.strike_lock = -1
	f.punch_pending = true
	f.hand *= -1
	f.fist = game.RETURN_TIME + f.strike_delay
	aim_punch(f)
	var reset := (0.083 if kind == 0 else 0.103) / maxf(0.1, f.stats.punch_speed_scale)
	f.recovery = maxf(f.strike_delay + reset, f.stats.fist_time + 0.105 * strength / maxf(0.1, f.stats.punch_speed_scale))
	f.charging = false
	f.jab_buffer = 0.0
	f.shield = 0.0
	f.power = 0.0
	f.lunge_pending = rushing
	f.lunge_strength = strength
	fire_action_hooks(f, TraitHook.ActionKind.PUNCH)


func resolve_punch(f: Fighter) -> void:
	if f.fist <= 0.0:
		f.strike_bomb = false
		f.strike_kick = false
		return
	if f.dead > 0.0 or f.hitstop > 0.0 or game.hard_controlled(f):
		return
	if f.punch_pending and f.fist > game.RETURN_TIME + 0.0001:
		aim_punch(f)
	elif f.punch_pending:
		f.punch_pending = false
		f.fist = game.RETURN_TIME
		game.emit_cue(game.SWING, f.p + Vector3.UP, f.id, f.strike_kind)
		punch_contact(f, f.strike_kind, f.lunge_strength, f.lunge_pending)
	elif not f.punch_pending and f.lunge_pending and f.fist > game.RETURN_TIME - 0.06:
		punch_contact(f, f.strike_kind, f.lunge_strength, true)


func punch_contact(f: Fighter, kind: int, strength: float, rushing: bool) -> void:
	var long_arm := kind == 2
	if not aim_punch(f, kind):
		return
	var contact := f.p + Vector3.UP + f.strike_offset
	var radius: float = game.contact_radius(kind)
	var landed := false
	var charged := f.bolt > 0.0
	f.shadow_strike = f.stealth > 0.0
	for g: Fighter in game.players:
		if game.winner >= 0:
			break
		if g == f or game.invulnerable(g):
			continue
		var chest: Vector3 = g.p + Vector3.UP
		if (g.p - f.p).dot(f.attack_axis()) <= 0.0:
			continue
		if chest.distance_squared_to(contact) > radius * radius or not game.clear_line(f.p + Vector3.UP, chest) or not game.clear_line(contact, chest):
			continue
		f.lunge_pending = false
		if not landed:
			f.combo = (f.combo % 3) + 1 if f.combo_left > 0.0 else 1
			f.combo_left = 1.08
			landed = true
		var dir: Vector3 = game.flat(g.p - f.p).normalized()
		if dir.is_zero_approx():
			dir = f.facing
		var finisher := f.combo == 3
		var damage: int = f.stats.fist_damage + roundi(22.0 * strength) + (12 if long_arm else 0) + (6 if finisher else 0) + (8 if rushing else 0)
		if not f.human:
			damage = roundi(damage * 0.83)
		var force := (17.0 if finisher else 6.2) + strength * 12.0 + (5.6 if long_arm else 0.0) + (6.0 if rushing else 0.0)
		var pause: float = game.HEAVY_STOP if kind != 0 or force > 11.0 else game.LIGHT_STOP
		apply_hit(f, g, dir, damage, force, pause, true, false, 0.0, TraitHook.HitSource.PUNCH, 0, strength > 0.0 or rushing, long_arm)
		electrify(f, g, charged)
	f.shadow_strike = false
	if landed and f.stun <= 0.0:
		var kick := 2.5 if f.hitstop < 0.06 else 4.6
		f.recoil_velocity = -f.facing * kick
		if rushing:
			f.v -= f.facing * maxf(0.0, f.v.dot(f.facing) - 2.5)


func interrupt(g: Fighter, replace_motion: bool = true, source: StringName = &"interrupt", actor: int = -1) -> void:
	if g.ledge != 0:
		game.release_ledge(g)
	game.cancel_rift(g)
	drop_ice(g)
	if replace_motion:
		g.wall_armed = false
		break_ice(g, source, actor)
		g.pull_left = 0.0
		g.pull_step = 0.0
		game.set_reaction(g)
	if g.cast_pending:
		game.effects.record(Effect.INTERRUPT, source, actor, g.id)
		game.emit_cue(game.SKILL_RESULT, g.p + Vector3.UP, g.id, 0, g.id)
	g.clear_buffers()
	g.punch_pending = false
	g.recovery = 0.0
	g.lunge_pending = false
	g.cancel_cast()
	g.lunge = 0.0
	g.recoil_velocity = Vector3.ZERO
	g.cancel_dive()
	g.dash_followup = 0.0
	g.fist = 0.0
	g.strike_bomb = false
	g.strike_kick = false

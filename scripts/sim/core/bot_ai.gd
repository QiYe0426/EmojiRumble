extends RefCounted
## Standalone Bot AI decision module.
## Delegates hero-specific skill decisions to HeroDef.bot_decide so adding
## new heroes never requires editing core AI logic.

const Fighter = preload("res://scripts/sim/core/fighter.gd")
const Cover = preload("res://scripts/sim/cover.gd")
const Terrain = preload("res://scripts/sim/island_geo.gd")
const HeroRegistry = preload("res://scripts/sim/heroes/hero_registry.gd")


static func nearest(game, f: Fighter, max_dist: float, facing_bias: float) -> int:
	var choice := -1
	var best := 99999.0
	for g: Fighter in game.players:
		if not g.active or g == f or g.dead > 0.0 or g.shield > 0.0 or g.stealth > 0.0:
			continue
		var dif: Vector3 = g.p - f.p
		var dist: float = dif.length()
		if dist > max_dist or not game.visible_to(f, g.p):
			continue
		var metric: float = dist - f.facing.dot(game.flat(dif).normalized()) * facing_bias
		if metric < best:
			best = metric
			choice = g.id
	return choice


static func think(game, f: Fighter, dt: float) -> void:
	if f.ledge != 0:
		if f.ledge == 1:
			game.control(f.id, f.facing, game.JUMP, f.facing)
		return
	f.bot_special -= dt
	if f.target >= 0 and (game.players[f.target].stealth > 0.0 or not game.visible_to(f, game.players[f.target].p)):
		f.target = -1
		f.bot_threat = -1
		f.next_think = 0.0

	var hero := f.hero()
	# Allow heroes with active hold-to-aim states (e.g. Ice) to steer every tick.
	if f.cast_pending and f.ice_held:
		var hold := hero.bot_decide(game, f, null, 0.0, 0)
		if hold.handled:
			return

	# React to a visible preparation, never to the opponent's input buffer.
	if f.target >= 0:
		var threat: Fighter = game.players[f.target]
		var danger := threat.punch_pending or threat.cast_pending or threat.charging or threat.diving
		if not danger:
			f.bot_threat = -1
		elif f.bot_threat != threat.id:
			f.bot_threat = threat.id
			f.reaction = game.rng.randf_range(0.165, 0.29) if game.rng.randf() < 0.54 else 99.0
		else:
			f.reaction -= dt

	f.next_think -= dt
	f.next_attack -= dt
	if f.holding:
		f.release_at -= dt
		if f.release_at <= 0.0:
			game.control(f.id, f.desired, game.UP, f.aim, f.throw_range)
	if f.next_think > 0.0:
		return
	f.next_think = game.rng.randf_range(0.085, 0.155)

	var here: Vector3 = game.flat(f.p)
	var flags := 0
	if here.length() > Terrain.RADIUS - 1.6:
		if not f.grounded and f.v.y < 2.0 and f.jumps > 0:
			flags |= game.JUMP
		if here.length() > Terrain.RADIUS - 0.35:
			flags |= game.DASH
		if f.held == game.BOMB and f.bomb_age >= game.BOMB_FUSE - 1.8:
			flags |= game.USE
		game.control(f.id, -here.normalized(), flags, -here.normalized(), game.HIGH_THROW)
		return

	if f.target < 0 or game.players[f.target].dead > 0.0 or game.players[f.target].shield > 0.0 or game.rng.randf() < 0.095:
		f.target = nearest(game, f, Terrain.RADIUS * 2.0 + 1.0, 0.35)
		f.tactic = game.rng.randf_range(-1.0, 1.0)

	var dir := -here.normalized()
	var dist := 20.0
	var look := dir
	var goal_y := f.p.y
	if f.target >= 0:
		var rival: Fighter = game.players[f.target]
		goal_y = rival.p.y
		var offset: Vector3 = game.flat(rival.p) - here
		dir = offset.normalized()
		look = dir
		dist = offset.length()
		var can_react: bool = f.bot_threat == f.target and f.reaction <= 0.0 and not game.hard_controlled(f)
		if can_react:
			f.reaction = 99.0
		if can_react and rival.charging and dist < f.stats.throw_range and f.throw_cd <= 0.0:
			flags |= game.THROW_BTN
		elif can_react and rival.diving and dist < game.SLAM_RADIUS * rival.stats.slam_radius_mult and f.cooldown <= 0.0:
			dir = -dir
			flags |= game.DASH
		elif can_react and rival.cast_pending and dist < rival.hero().skill_range and f.cooldown <= 0.0:
			dir = dir.cross(Vector3.UP) if rival.hero().skill_angle < 179.9 else -dir
			flags |= game.DASH
		elif f.p.y - rival.p.y > 1.6 and not f.grounded and dist < 2.8 and game.rng.randf() < 0.28:
			flags |= game.DIVE
		if flags & game.DASH:
			game.control(f.id, dir, flags, look, dist)
			return
		if dist < 2.4 and f.next_attack > 0.30:
			dir = (-0.38 * dir + dir.cross(Vector3.UP) * f.tactic)
		elif dist < 4.4 and dist > 2.35:
			dir = (dir + dir.cross(Vector3.UP) * f.tactic * 0.62).normalized()

		# Hero-specific pre-punch skill decisions (e.g. Devil stealth / vortex)
		if hero.id == HeroRegistry.Id.DEVIL:
			var d_res := hero.bot_decide(game, f, rival, dist, flags)
			flags = d_res.flags
			if d_res.look != Vector3.ZERO:
				look = d_res.look

		var punch_reach: float = game.REACH[2] - 0.25 if f.hammer > 0.0 else f.stats.fist_range - 0.12
		if flags == 0 and dist < punch_reach and absf(f.p.y - rival.p.y) < game.HEIGHT_LIMIT[0] \
				and f.next_attack <= 0.0 and not Cover.blocked(f.p + Vector3.UP, rival.p + Vector3.UP):
			flags |= game.DOWN
			f.release_at = game.rng.randf_range(0.34, 0.66) if game.rng.randf() < 0.31 else 0.04
			f.next_attack = f.release_at + game.rng.randf_range(0.50, 1.0)
			dir = offset.normalized() * clampf((dist - 1.75) * 0.7, 0.05, 1.0)
		elif flags == 0 and dist > 4.1 and dist < 7.0 and game.rng.randf() < 0.095:
			flags |= game.DASH

		if hero.id != HeroRegistry.Id.DEVIL:
			var s_res := hero.bot_decide(game, f, rival, dist, flags)
			flags = s_res.flags
			if s_res.look != Vector3.ZERO:
				look = s_res.look

	if f.held >= 0 and f.next_use <= 0.0:
		if f.held == game.BOMB and (dist < 13.0 or f.bomb_age >= game.BOMB_FUSE - 1.8):
			if f.target >= 0:
				look = game.flat(game.players[f.target].p + game.players[f.target].v * 0.24 - f.p).normalized()
			else:
				look = -here.normalized() if not here.is_zero_approx() else f.facing
			dist = maxf(dist, game.BLAST_RADIUS * f.stats.bomb_radius_mult + 1.0)
			flags |= game.USE
		elif f.held != game.BOMB and game.can_collect(f, f.held):
			flags |= game.USE

	if dist > 2.2 and not (flags & (game.USE | game.SKILL)):
		var best := minf(5.5, dist * 0.85)
		for d in game.drops:
			if d.delay > 0.0 or not game.available_drop(f, d.kind) or (d.kind == game.HEART and f.hp < 25):
				continue
			var delta: Vector3 = game.flat(d.p - f.p)
			if not game.visible_to(f, d.p):
				continue
			var cost := (delta.length() + absf(d.p.y - f.p.y) * 0.6) * (0.42 if d.kind == game.HEART and f.hp > 50 else 1.0)
			if cost < best:
				best = cost
				dir = delta.normalized()
				look = dir
				goal_y = d.p.y

	if absf(goal_y - f.p.y) > 2.3:
		var bridge: AABB = Cover.Forts.BLOCKS[Cover.Forts.BRIDGE]
		if Cover.within(bridge, f.p, 0.6) and ((goal_y >= bridge.end.y - 0.1 and f.p.y < bridge.position.y) or (goal_y < bridge.position.y - 1.0 and f.p.y >= bridge.end.y - 0.1)):
			dir = Vector3.RIGHT if f.p.x > bridge.get_center().x else Vector3.LEFT
	var obstacle := Cover.occupied(f.p + dir * 1.25)
	if obstacle and (f.grounded or (f.jumps > 0 and f.v.y < 1.8)) and Cover.ceiling(f.p, f.p.y + Cover.BODY_HEIGHT) == INF:
		flags |= game.JUMP
	elif f.grounded and game.rng.randf() < 0.018:
		flags |= game.JUMP
	game.control(f.id, dir * 0.92, flags, look, dist)

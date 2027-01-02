extends RefCounted
## Synchronizes authoritative Match simulation state into 3D FighterViews,
## props, clouds, aim guides, gloves/hammers/ink trails, and launch handoffs.

const Game = preload("res://scripts/sim/match.gd")
const Land = preload("res://scripts/world/island_view.gd")
const Cover = preload("res://scripts/sim/cover.gd")
const Face = preload("res://scripts/fighter/fighter_view.gd")
const PoseInput = preload("res://scripts/fighter/pose_input.gd")
const Pickup = preload("res://scripts/objects/pickup_view.gd")
const HammerView = preload("res://scripts/objects/hammer_view.gd")
const BombView = preload("res://scripts/objects/bomb_view.gd")
const Poison = preload("res://scripts/objects/poison_view.gd")
const Room = preload("res://scripts/net/room.gd")
const GuestMotion = preload("res://scripts/net/guest_motion.gd")
const SweepCut = preload("res://scripts/replay/sweep_cut.gd")
const AbilityTarget = preload("res://scripts/sim/ability_target.gd")

var knockouts := {}
var _air_time := PackedFloat32Array()
var _seen_blink := PackedByteArray()
var _lifts: Dictionary = {}
var _recoil := PackedFloat32Array()
var _contact_point := PackedVector3Array()
var _swing := PackedVector2Array()
var _reaction_age := PackedFloat32Array()
var _reaction_kind := PackedInt32Array()
var _reaction_remaining := PackedFloat32Array()
var _launch_handoff: Dictionary = {}
var _snapshot_id := -1
var _snapshot_time := 0.0
var _guest_motion := GuestMotion.new()
var _other_clouds: Dictionary = {}


func _init() -> void:
	_air_time.resize(Game.COUNT)
	_seen_blink.resize(Game.COUNT)
	_recoil.resize(Game.COUNT)
	_contact_point.resize(Game.COUNT)
	_swing.resize(Game.COUNT)
	_reaction_age.resize(Game.COUNT)
	_reaction_kind.resize(Game.COUNT)
	_reaction_remaining.resize(Game.COUNT)


func reset_items(w) -> void:
	BombView.clear_bursts(w.impact)
	for i in Game.COUNT:
		_reset_hands(w, i)


func _reset_hands(w, i: int) -> void:
	w.charges[i].reset()
	w.hammers[i].reset()
	w.bomb_gestures[i].reset()


func reset_combat(w) -> void:
	reset_items(w)
	_seen_blink.fill(0)
	w.vortex_view.reset()
	for focus in w.ice_foci:
		focus.reset()
	_reaction_kind.fill(-1)
	_reaction_age.fill(0.0)
	_reaction_remaining.fill(0.0)
	_launch_handoff.clear()
	for i in Game.COUNT:
		w.ices[i].clear_all()
		w.exits[i].visible = false
		w.avatars[i].set_pull(Vector3.ZERO, 0.0, false)
		w.avatars[i].reset_reaction()
		w.avatars[i].set_stealth(false)
		w.avatars[i].set_rig_visible(true)
		w.avatars[i].set_aim_fade(0.0)
		w.avatars[i].set_foreground_fade(0.0)
	w.poison.clear_all()
	clear_extra_clouds()
	w.smoke.clear_all()
	w.hit_frame.clear_all()
	_air_time.fill(0.0)
	_lifts.clear()


func reset_round() -> void:
	_snapshot_id = -1
	_snapshot_time = 0.0
	_guest_motion.reset()
	_recoil.fill(0.0)
	_contact_point.fill(Vector3.ZERO)
	knockouts.clear()


func clear_guest_motion() -> void:
	_guest_motion.clear()


func remember_guest_input(f: Game.Fighter, dir: Vector3, keys: int) -> void:
	_guest_motion.remember(f, dir, keys)


func clear_extra_clouds() -> void:
	for field: Poison in _other_clouds.values():
		field.clear_all()


func extra_cloud_nodes() -> Array:
	return _other_clouds.values()


func clear_launch_handoffs() -> void:
	_launch_handoff.clear()


func set_reaction_handoff(id: int, r_age: float, kind: int, remaining: float) -> void:
	_reaction_age[id] = r_age
	_reaction_kind[id] = kind
	_reaction_remaining[id] = remaining


func register_launch_handoff(w, id: int, pos: Vector3, axis: Vector3, kind: int) -> void:
	_launch_handoff[id] = {"end": pos, "axis": axis, "kind": kind, "time": 0.0}
	if w.me == id:
		var offset: Vector3 = pos - w.camera_rig.last_follow_pos()
		w.camera_rig.shift_follow(offset)


func add_recoil(who: int, amount: float) -> void:
	_recoil[who] = maxf(_recoil[who], amount)


func set_recoil(who: int, amount: float) -> void:
	_recoil[who] = amount


func start_lift(victim: int, start_pos: Vector3) -> void:
	_lifts[victim] = {"age": 0.0, "start": start_pos}


func clear_air_time(who: int) -> void:
	_air_time[who] = 0.0


static func surface_normal(p: Vector3) -> Vector3:
	return Vector3(Land.height_at(p.x - 0.08, p.z) - Land.height_at(p.x + 0.08, p.z),
		0.16, Land.height_at(p.x, p.z - 0.08) - Land.height_at(p.x, p.z + 0.08)).normalized()


static func ground_node(node: Node3D, p: Vector3, lift: float) -> void:
	var base := Cover.floor_at(p, p.y + 0.18, 0.22)
	node.position = Vector3(p.x, base + lift, p.z)
	node.quaternion = Quaternion.IDENTITY if base > Game.level(p) + 0.08 else Quaternion(Vector3.UP, surface_normal(p))


func concealed(w, f: Game.Fighter) -> bool:
	return f.id != w.view_slot() and f.stealth > 0. and f.dead <= 0.


func _glove_target(f: Game.Fighter, dt: float) -> Vector3:
	if f.strike_kick and f.fist > 0.:
		return Vector3.UP + f.strike_offset
	if f.fist <= 0.:
		_contact_point[f.id] = Vector3.ZERO
		return Vector3.ZERO
	# Strike offset is the actual 3D aim authoritative on the host. Aim at
	# the near surface of the selected body, then hold it through hit-stop.
	if f.punch_pending or f.fist >= Game.RETURN_TIME - 0.001 or _contact_point[f.id].is_zero_approx():
		var delta := f.strike_offset
		if delta.is_zero_approx():
			delta = f.facing * f.strike_reach
		var inset := Pickup.BOMB_SIZE + .46 if f.strike_bomb else (1.12 if f.strike_lock >= 0 or delta.length() < f.strike_reach - .01 else .58)
		var target := Vector3.UP + delta.normalized() * maxf(.12, delta.length() - inset)
		var old := _contact_point[f.id]
		if old.is_zero_approx() or not f.punch_pending or f.strike_bomb:
			_contact_point[f.id] = target
		else:
			var blend := old.lerp(target, 1.0 - exp(-dt * 46.0))
			_contact_point[f.id] = Vector3.UP + (blend - Vector3.UP).limit_length((target - Vector3.UP).length())
	return _contact_point[f.id]


func _pose_offset(w, dt: float) -> float:
	# Sample the combat pose every render, without advancing the hit test.
	if w.page != "game" or dt <= 0. or w.game.winner >= 0 or w.game.countdown > 0.:
		return 0.0
	if w.room.mode != Room.GUEST:
		return Engine.get_physics_interpolation_fraction() / Engine.physics_ticks_per_second
	if _snapshot_id != w.room.updates:
		_snapshot_id = w.room.updates
		_snapshot_time = 0.0
	else:
		_snapshot_time = minf(_snapshot_time + dt, GuestMotion.MAX_GAP_TICKS * GuestMotion.TICK)
	return minf(_snapshot_time, 1. / 30.)


static func _local_position(f: Game.Fighter, between: float) -> Vector3:
	if f.carried_by >= 0 or not f.previous_p.is_finite() or f.previous_p.distance_squared_to(f.p) > 4.0:
		return f.p
	var alpha := clampf(between * Engine.physics_ticks_per_second, 0.0, 1.0)
	var pos := f.previous_p.lerp(f.p, alpha)
	if Game.devil_running(f):
		return pos
	if f.grounded:
		pos = Cover.resolve(f.previous_p, pos)
		pos.y = maxf(pos.y, Game.level(pos))
	return pos


func _continue_launch(f: Game.Fighter, live: Vector3, dt: float) -> Vector3:
	if not _launch_handoff.has(f.id):
		return live
	var entry: Dictionary = _launch_handoff[f.id]
	entry.time += dt
	var end: Vector3 = entry.end
	var axis: Vector3 = entry.axis
	if f.reaction_skin != entry.kind or (end - live).dot(axis) <= 0. or f.v.dot(axis) <= 0. or entry.time >= .24:
		_launch_handoff.erase(f.id)
		return live
	return end.lerp(live, smoothstep(.19, .24, entry.time))


func _show_reaction(a: Face, f: Game.Fighter, dt: float) -> void:
	var i := f.id
	var kind := f.reaction_skin
	var left := f.reaction_left
	if kind != _reaction_kind[i] or left > _reaction_remaining[i] + .001:
		_reaction_age[i] = 0.0
	elif f.hitstop <= 0. and f.frozen <= 0.:
		_reaction_age[i] += dt
	_reaction_kind[i] = kind
	_reaction_remaining[i] = left
	if kind < 0 or left <= 0.:
		return
	if kind == 4 and (f.cast > 0. or f.fist > 0. or f.charging):
		return
	var weight := 1.0 if f.frozen > 0. else smoothstep(0.0, .07, left)
	a.react_to_skill(kind, f.reaction_dir, weight, _reaction_age[i], f.cast_pending, f.v)


func update(w, dt: float) -> void:
	var game: Game = w.game
	w.ui.update_health(game, dt)
	var viewer_id: int = w.view_slot()
	var viewer: Game.Fighter = game.players[viewer_id]
	var first_snapshot: bool = w.room.mode == Room.GUEST and _snapshot_id < 0 and w.room.updates > 0
	var subframe := _pose_offset(w, dt)
	for f in game.players:
		_sync_fighter(w, f, viewer, first_snapshot, subframe, dt)
	_finish_gloves(w, dt, subframe)
	_sync_clouds(w, dt)
	_sync_drops_and_hazards(w, viewer, dt)
	BombView.tick_bursts(w.impact, dt)


func _sync_fighter(w, f: Game.Fighter, viewer: Game.Fighter, first_snapshot: bool, subframe: float, dt: float) -> void:
	var game: Game = w.game
	var a: Face = w.avatars[f.id]
	var dust := game.sand_depth(viewer, f.p) if f != viewer and f.active and game.winner < 0 else 0.
	var hidden := dust >= Game.VORTEX_SIGHT
	# Near the cutoff the face can be a metre closer than the fighter's
	# pivot. Fade the remaining silhouette before hiding the whole rig.
	a.set_foreground_fade(smoothstep(Game.VORTEX_SIGHT - 0.8, Game.VORTEX_SIGHT, dust))
	if not f.active or hidden or f.dead > 0. or f.skin != 3:
		w.ice_foci[f.id].reset()
	if not f.active or hidden or concealed(w, f):
		a.reset_wall_pose()
		if not f.active or hidden:
			a.set_stealth(false)
			a.visible = false
		w.shadows[f.id].visible = false
		w.hammers[f.id].visible = false
		w.exits[f.id].visible = false
		if f.active:
			w.ices[f.id].clear_all()
			_air_time[f.id] = 0.0
			w.smoke.clear_wake(f.id)
			_launch_handoff.erase(f.id)
			_lifts.erase(f.id)
			if not hidden:
				a.show_echo(f, subframe)
		return
	a.set_stealth(f.dead <= 0. and f.stealth > 0.)
	a.set_invulnerability(f.hitstop, f.shield, f.dash)
	a.wall_stun = f.wall_stun
	a.paralysis = f.paralysis
	a.bolt = f.bolt
	_recoil[f.id] = maxf(0.0, _recoil[f.id] - dt / 0.16)
	var entering := not a.visible
	a.visible = f.dead <= 0.
	if not a.visible:
		_recoil[f.id] = 0.0
		_air_time[f.id] = 0.0
		_launch_handoff.erase(f.id)
		a.reset_reaction()
		_reaction_kind[f.id] = -1
	var spectating: bool = w.is_spectating()
	var viewer_id: int = viewer.id
	w.shadows[f.id].visible = a.visible and f.ledge == 0 and Game.flat(f.p).length() < Land.RADIUS
	if f.id == viewer_id:
		w.focus_ring.visible = w.shadows[f.id].visible and not spectating
	var swinging_hammer := f.strike_kind == 2 and f.fist > 0.
	var equipped := (f.hammer > 0. or swinging_hammer) and a.visible and f.ledge == 0 and f.frozen <= 0 and f.carrying < 0
	if w.hammers[f.id].visible and not equipped:
		w.hammers[f.id].reset()
	w.hammers[f.id].visible = equipped
	var streak = w.exits[f.id]
	streak.visible = false
	if not a.visible:
		w.ices[f.id].update_ice(f.p, 0.0, false, false, dt)
		if f.dead <= Game.KO_TIME and not f.ko_dir.is_zero_approx():
			var age := maxf(Game.KO_TIME - f.dead, knockouts.get(f.id, 0.0))
			knockouts[f.id] = age + dt
			a.set_pull(Vector3.ZERO, 0.0, false)
			var ko_pose := PoseInput.idle(dt, f.facing, true, maxf(0.0, 1.0 - age / 0.31))
			ko_pose.render_dt = dt
			ko_pose.impact_dir = f.ko_dir
			a.apply_pose(ko_pose)
			streak.draw_flight(a, w.camera, f.ko_start, f.ko_dir, f.skin, age)
			w.smoke.trace(f.id, a.position + a.basis.y, dt)
		return
	knockouts.erase(f.id)
	var previous_position := a.position
	a.rotation = Vector3.ZERO
	a.scale = Vector3.ONE
	var between := subframe if f.hitstop <= 0. else 0.0
	var blink := _seen_blink[f.id] != f.blink_serial
	if blink:
		_seen_blink[f.id] = f.blink_serial
		_launch_handoff.erase(f.id)
		_lifts.erase(f.id)
		if f.id == w.me:
			w.camera_rig.mark_reset_orbit()
			_guest_motion.clear()
	if w.room.mode == Room.GUEST:
		if blink or entering or first_snapshot or dt <= 0. or game.winner >= 0:
			a.position = f.p
		else:
			a.position = _guest_motion.sample(f, not spectating and f.id == w.me, a.position, _snapshot_time, dt)
	else:
		a.position = _local_position(f, subframe)
	a.position = _continue_launch(f, a.position, dt)
	if _lifts.has(f.id):
		var lift: Dictionary = _lifts[f.id]
		lift.age += dt
		var u := smoothstep(0.0, 0.14, lift.age)
		if u >= 1.0 or f.ice_flight > 0 or f.frozen <= 0:
			_lifts.erase(f.id)
		elif f.carried_by >= 0:
			a.position = lift.start.lerp(a.position, u) + Vector3.UP * (0.43 * sin(PI * u))
	w.smoke.trace(f.id, a.position + Vector3.UP, dt)
	if f.grounded:
		if _air_time[f.id] > 0.27 and a.position.distance_squared_to(viewer.p) < 77.0:
			w.smoke.plant(a.position, Vector3.ZERO, 0.81)
		_air_time[f.id] = 0.0
	else:
		_air_time[f.id] += dt
	var pose := Game.punch_pose(f, between)
	var fist := pose.x
	var windup := pose.y
	if f.punch_pending and fist >= 0.21 and a.last_strike < 0.21:
		if f.id == viewer_id or a.position.distance_squared_to(viewer.p) < 12.25:
			w.audio.play_cue("sweep" if f.strike_kind > 0 or f.combo == 2 else "slice", 1.0 if f.id == viewer_id else 0.33)
	var progress := -1.0
	var rocket := 0.0
	var forward := Game.flat(w.crosshair_axis()).normalized() if (not spectating and f.id == w.me and Game.can_turn(f)) else f.facing
	if f.cast_pending or f.skin == 3:
		w.impact.follow_cast(f, f.p if f.skin == 3 else a.position)
	if f.cast > 0:
		var elapsed := clampf(f.cast_length - f.cast + between, 0.0, f.cast_length)
		progress = elapsed / maxf(0.001, f.cast_length)
		fist = 0.0
		windup = 0.0
		if f.skin == 1 and Game.devil_running(f):
			w.impact.demon_step(f.id, a.position, Game.skill_axis(f))
		if f.skin == 2:
			var delay: float = Game.CAST_DELAY[2]
			rocket = smoothstep(delay * 0.70, delay, elapsed) * (1.0 - smoothstep(delay + 0.028, delay + 0.135, elapsed))
	a.stroke.sample(f)
	var pull := maxf(0.0, f.pull_left - between) / Game.DEVIL_RUN
	var remaining := 0.0
	if pull > 0.:
		var sink := f.p + f.pull_vector * (1.0 - Game.pull_progress(1.0 - f.pull_left / Game.DEVIL_RUN))
		remaining = maxf(0.0, (sink - a.position).dot(f.impact_dir))
		w.impact.demon_target(f.id, a.position, sink, 1.0 - pull)
	var strain := smoothstep(0.04, 0.48, pull) * (1.0 - smoothstep(0.70, 1.0, pull))
	a.set_pull(f.impact_dir, strain, f.carrying >= 0, 1.0 - pull if pull > 0 else -1.0, remaining)
	w.ices[f.id].update_ice(a.position, f.frozen, f.carried_by >= 0, f.ice_flight > 0, dt, f.ice_cracked)
	var actor_pose := PoseInput.new()
	actor_pose.delta = 0.0 if f.hitstop > 0 or f.frozen > 0 else dt
	actor_pose.render_dt = dt
	actor_pose.facing = forward
	actor_pose.speed = 0.0 if pull > 0 or f.frozen > 0 else minf(10.0, Game.flat(f.v).length())
	actor_pose.airborne = not f.grounded
	actor_pose.vertical_speed = f.v.y
	actor_pose.bleeding = f.bleeding
	actor_pose.punch = fist
	actor_pose.hand = f.hand
	actor_pose.dash = maxf(0.0, maxf((f.dash - between) / 0.145, (f.lunge - between) / 0.22))
	actor_pose.hurt = maxf(0.0, f.flash - between) / Game.HIT_TIME
	actor_pose.power = f.power
	actor_pose.reach = f.strike_reach
	actor_pose.diving = f.diving
	actor_pose.recoil = _recoil[f.id]
	actor_pose.windup = windup
	actor_pose.impact_dir = f.impact_dir
	actor_pose.cast_progress = progress
	actor_pose.contact_point = _glove_target(f, dt)
	actor_pose.preparing = f.punch_pending
	actor_pose.cast_pending = Game.armored(f)
	actor_pose.dive_windup = f.dive_windup
	actor_pose.dive_recovery = f.dive_recovery
	actor_pose.hitstop = f.hitstop > 0
	actor_pose.frozen = f.frozen > 0.
	actor_pose.cast_pitch = f.attack_pitch
	a.model.begin_wall(f, a.rig.rotation.y, previous_position - a.position, dt, blink or entering or first_snapshot)
	a.apply_pose(actor_pose)
	_show_reaction(a, f, dt)
	a.wall_pose(f, f.id == viewer_id and not spectating)
	if f.skin == 3 and game.winner < 0 and w.finale <= SweepCut.BANNER:
		w.ice_foci[f.id].sample(f, a, w.t)
	var bs: float = f.stats.body_scale
	a.scale = Vector3.ONE * bs * w.smoke.flight_scale(f.id)
	_swing[f.id] = Vector2(fist, rocket)
	if w.shadows[f.id].visible:
		var s: MeshInstance3D = w.shadows[f.id]
		ground_node(s, a.position, 0.054)
		s.scale = Vector3.ONE * bs * clampf(1.0 - (a.position.y - s.position.y) * 0.14, 0.45, 1.0)
		if f.id == viewer_id and not spectating:
			ground_node(w.focus_ring, a.position, 0.08)
			w.focus_ring.scale = Vector3.ONE * bs


func _stop_punch(w, f: Game.Fighter, a: Face) -> void:
	var game: Game = w.game
	var impact := not f.punch_pending and f.fist >= Game.RETURN_TIME - .001
	var point := f.p + Vector3.UP + f.strike_offset
	var direct := f.strike_angle <= 0.
	var primary: Face
	if impact and not f.strike_bomb:
		var closest := 1.15 * 1.15 if direct else pow(Game.contact_radius(f.strike_kind), 2)
		for g in game.players:
			if g == f or not g.active or g.dead > 0. or concealed(w, g) or not w.avatars[g.id].visible:
				continue
			var dist := point.distance_squared_to(g.p + Vector3.UP)
			if dist < closest and (g.p - f.p).dot(Game.attack_axis(f)) > .0 and (direct or g.id == f.strike_lock):
				closest = dist
				primary = w.avatars[g.id]
	if f.strike_bomb and impact:
		var radius := Pickup.BOMB_SIZE
		for ball in game.bombs:
			if ball.owner == f.id and ball.reflected_at >= 0. and ball.point(0.).distance_squared_to(point) < .01:
				point = ball.position()
				radius = BombView.radius(ball.age)
				break
		a.stop_glove_at_ball(f.hand, point, radius, true)
	elif primary:
		a.stop_glove(f.hand, primary.head, true)
	else:
		a.stop_glove(f.hand, null, false)
	for g in game.players:
		if g == f or not g.active or g.dead > 0. or concealed(w, g) or not w.avatars[g.id].visible or w.avatars[g.id] == primary:
			continue
		var head: MeshInstance3D = w.avatars[g.id].head
		if a.fist_position(f.hand).distance_squared_to(head.global_position) < 3.24:
			a.stop_glove(f.hand, head, false)
	for ball in game.bombs:
		if a.fist_position(f.hand).distance_squared_to(ball.position()) < 1.69:
			a.stop_glove_at_ball(f.hand, ball.position(), BombView.radius(ball.age), false)


func _finish_gloves(w, dt: float, subframe: float) -> void:
	var game: Game = w.game
	for f in game.players:
		if not f.active or f.dead > 0. or concealed(w, f) or not w.avatars[f.id].visible:
			_reset_hands(w, f.id)
			continue
		var a: Face = w.avatars[f.id]
		var tool = w.hammers[f.id]
		var between := subframe if f.hitstop <= 0. else .0
		var fist := _swing[f.id].x
		var rocket := _swing[f.id].y
		var forward := Game.flat(w.crosshair_axis()).normalized() if (not w.is_spectating() and f.id == w.me and Game.can_turn(f)) else f.facing
		var kicking := f.strike_kick and f.fist > 0.
		if kicking:
			var point := f.p + Vector3.UP + f.strike_offset
			for ball in game.bombs:
				var contact := not f.punch_pending and f.fist >= Game.RETURN_TIME - .001 and ball.owner == f.id and ball.point(0.).distance_squared_to(point) < .01
				a.stop_foot_at_ball(f.hand, ball.position(), BombView.radius(ball.age), contact)
		elif fist > 0. and f.strike_delay > 0.:
			_stop_punch(w, f, a)
			a.model.fit_trails()
		var origin := a.position + Vector3.UP * 0.83 + Vector3(forward.z, 0, -forward.x) * f.hand * 0.79
		var strong := f.strike_kind > 0 or (f.combo == 3 and f.combo_left > 0.0) or rocket > 0
		var bend := Vector3(0.51 * f.hand, 0.51, 0.0) if rocket > 0 else a.stroke.bend
		if kicking:
			origin.y = a.position.y + .25
			bend = Vector3(.30 * f.hand, .22, .04)
		var tip := a.foot_position(f.hand) if kicking else a.fist_position(f.hand)
		var strength := maxf(fist, rocket)
		if f.strike_kind == 2 and f.fist > 0. and not kicking:
			strength = rocket # The hammer carries its own two trails.
		w.ink.sample(f.id, origin, tip, forward, f.hand, strength, strong, dt, bend, a.head_world_position(), f.skin)
		if tool.visible:
			tool.sample(a, f, forward, dt, between)
		var charge = w.charges[f.id]
		charge.sample(a, f, dt)
		w.bomb_gestures[f.id].sample(a, f, game, HammerView.occupied_hand(f), charge.occupied_hand())
		charge.fit_charge(a)


func _sync_clouds(w, dt: float) -> void:
	var game: Game = w.game
	w.poison.update_clouds(game, dt)
	for i in range(1, game.clouds.size()):
		var owner := game.clouds[i].owner
		if not _other_clouds.has(owner):
			var field := Poison.new()
			w.add_child(field)
			_other_clouds[owner] = field
	for owner in _other_clouds:
		var field: Poison = _other_clouds[owner]
		if not game.clouds.is_empty() and game.clouds[0].owner == owner:
			if field.visible:
				field.clear_all()
		else:
			field.update_clouds(game, dt, owner)


func _sync_drops_and_hazards(w, viewer: Game.Fighter, dt: float) -> void:
	var game: Game = w.game
	for i in w.goodies.size():
		var d = game.drops[i]
		var view: Pickup = w.goodies[i]
		if d.delay > 0 or not game.visible_to(viewer, d.p):
			view.visible = false
		elif not view.visible or view.kind_id != d.kind or view.position.distance_squared_to(d.p) > 0.001:
			view.visible = true
			view.position = d.p
			view.setup(d.kind, surface_normal(d.p))
		if view.visible:
			view.advance(dt)
	w.ensure_bomb_pool(game.bombs.size())
	for i in w.projectiles.size():
		if i >= game.bombs.size():
			w.projectiles[i].hide()
			w.hazards[i].hide()
			continue
		var b: Game.Bomb = game.bombs[i]
		var remaining := Game.BOMB_FUSE - b.age
		var blast_r: float = Game.BLAST_RADIUS * game.players[b.owner].stats.bomb_radius_mult
		w.hazards[i].visible = game.visible_to(viewer, b.end) and (remaining > 1.0 or cos(remaining * TAU * 7.0) > -0.55)
		var prev_r: float = float(w.hazards[i].get_meta("blast_r", 0.0))
		if w.hazards[i].visible and (w.hazards[i].position.distance_squared_to(b.end) > 0.0001 or not w.hazards[i].mesh is ImmediateMesh or absf(prev_r - blast_r) > 0.01):
			_warning_ring(w.hazards[i], b.end, blast_r)


func update_camera_props(w, f: Game.Fighter, inside: bool, ice_tip: Vector3, ice_kick: float,
		follow: Vector3, dt: float) -> void:
	var game: Game = w.game
	var cam: Camera3D = w.camera
	var spectating: bool = w.is_spectating()
	var viewer_id: int = f.id
	var playable: bool = not spectating and w.page == "game" and f.active and f.dead <= 0. and game.winner < 0 and f.ledge == 0 and not Game.hard_controlled(f) and f.carrying < 0 and f.cast <= .065
	w.guide.visible = playable and (w.debug_mode or f.held == Game.BOMB) and Game.flat(f.p).length() < Land.RADIUS
	if w.guide.visible:
		w.guide.update_guide(game, f, w.crosshair_axis(), w.throw_distance(), w.debug_mode)
	elif playable and game.countdown <= 0. and w.popup == "" and w.input_ctrl.preview_skin < 0 and not w.input_ctrl.choosing_storm and w.finale <= SweepCut.BANNER:
		w.guide.predict_punch(game, f, w.crosshair_axis())
	else:
		w.guide.clear_prediction()
	w.telegraph.visible = not spectating and w.page == "game" and f.dead <= 0.
	var preview: Vector3 = w.input_ctrl.preview_direction(w, f) if w.telegraph.visible else Vector3.ZERO
	w.input_ctrl.update_preview(w, f, preview)
	if not spectating and f.skin == 3 and preview != Vector3.ZERO:
		w.ice_projection.update_aim(game, viewer_id, cam, ice_tip)
		w.camera_rig.set_ice_draw(game.clock, preview)
		w.ice_frame.sample(f, w.t, w.ui.ice_reticle(f, ice_tip), 0.0)
	else:
		w.camera_rig.clear_ice_draw()
		w.ice_projection.clear()
		if not spectating and ice_kick > 0. and f.skin == 3 and not f.cast_pending and w.popup == "":
			w.ice_frame.sample(f, w.t, Vector2.ZERO, ice_kick)
		else:
			w.ice_frame.reset()
	if w.telegraph.visible:
		w.telegraph.update(game, viewer_id, w.debug_mode, preview)
	w.input_ctrl.step_spot = AbilityTarget.ice_point(cam, w.sight_pixel()) if not spectating and f.ice_steps > 0 and Game.can_ice_step(f) else Vector3.INF
	if w.page == "game" and game.winner < 0:
		w.vortex_view.sample(game, viewer_id, cam, dt, follow)
	for item in w.goodies:
		if item.visible:
			item.face_camera(cam)
	w.ensure_bomb_pool(game.bombs.size())
	for i in game.bombs.size():
		var lead := minf(_snapshot_time, 1. / 30.) if w.room.mode == Room.GUEST else 0.0
		var bomb = game.bombs[i]
		if game.visible_to(f, bomb.position(lead)):
			w.projectiles[i].show_projectile(bomb, cam, lead, w.bomb_gestures[bomb.owner].release_origin(bomb))
		else:
			w.projectiles[i].hide()
	for player in game.players:
		var held: BombView = w.held_bombs[player.id]
		held.visible = player.active and player.dead <= 0. and player.held == Game.BOMB and not concealed(w, player) and game.visible_to(f, player.p) and not (player == f and inside)
		if held.visible:
			held.show_held(w.avatars[player.id], player.bomb_age, cam, w.bomb_gestures[player.id].pickup)


static func _warning_ring(node: MeshInstance3D, location: Vector3, radius: float = Game.BLAST_RADIUS) -> void:
	# Bend the fuse warning onto the hills, once per bomb.
	node.position = location
	node.set_meta("blast_r", radius)
	var band := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color("ff5134")
	band.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, mat)
	for i in 73:
		var a := TAU * i / 72.0
		for r in [radius, radius - 0.11]:
			var p: Vector3 = location + Vector3(cos(a), 0, sin(a)) * r
			p.y = Cover.floor_at(p, location.y + 0.4) + 0.065
			band.surface_add_vertex(p - location)
	band.surface_end()
	node.mesh = band

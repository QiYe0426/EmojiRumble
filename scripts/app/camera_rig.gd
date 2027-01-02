extends RefCounted
## Third-person anti-clipping camera, first-person ice framing, look smoothing,
## mouse warp filtering, shake/FOV recoil, and crosshair raycasting.

const Game = preload("res://scripts/sim/match.gd")
const Land = preload("res://scripts/world/island_view.gd")
const Forts = preload("res://scripts/world/forts_view.gd")
const Cover = preload("res://scripts/sim/cover.gd")
const IceProjection = preload("res://scripts/guides/ice_projection.gd")
const Room = preload("res://scripts/net/room.gd")
const SweepCut = preload("res://scripts/replay/sweep_cut.gd")

const POINTER_PAIR_WINDOW := .024
const DEFAULT_ARM := 5.80
const ICE_FOV_BONUS := 10.
const ICE_LOOK_SCALE := .38
const ICE_LOOK_RESPONSE := 9.5
const ICE_LOOK_LIMIT := deg_to_rad(135.)

var yaw := 0.0
var pitch := 0.305
var arm := DEFAULT_ARM
var sensitivity := 1.0

var ice_draw_clock := -1.0
var ice_draw_axis := Vector3.ZERO

var kick := 0.0
var kick_axis := 1.0
var lens_kick := 0.0
var wave_shake := 0.0
var launch_view := 0.0
var ice_burst := 0.0
var ice_power := 0.0

var _pending_motion := Vector2.ZERO
var _last_report := Vector2.ZERO
var _report_age := POINTER_PAIR_WINDOW
var _ice_look := Vector2.ZERO
var _ice_view := 0.0
var _ledge_view := 0.0
var _ledge_tilt := 0.0
var _ice_parallax := Vector2.ZERO
var _pivot_y := 0.0
var _rise := 0.0
var _camera_anchor := Vector3.ZERO
var _orbit_bias := Vector3.ZERO
var _last_follow := Vector3.ZERO
var _last_yaw := 0.0
var _reset_orbit := false
var _carry_camera := 0.0
var _melee := 0.0
var _display_zoom := 0.0
var _devil_follow := Vector3.ZERO


func reset_combat() -> void:
	_ice_view = 0.0
	_ledge_view = 0.0
	_ledge_tilt = 0.0
	ice_burst = 0.0
	ice_power = 0.0
	_ice_look = Vector2.ZERO
	launch_view = 0.0
	_carry_camera = 0.0
	ice_draw_clock = -1.0


func reset_round() -> void:
	_melee = 0.0
	lens_kick = 0.0
	_display_zoom = 0.0
	wave_shake = 0.0
	_devil_follow = Vector3.ZERO
	kick = 0.0
	arm = DEFAULT_ARM
	_reset_orbit = true


func on_sweep_begin() -> void:
	ice_draw_clock = -1.0
	ice_burst = 0.0
	reset_look()
	wave_shake = 0.0
	lens_kick = 0.0


func mark_reset_orbit() -> void:
	_reset_orbit = true


func shift_follow(offset: Vector3) -> void:
	_camera_anchor += offset
	_last_follow += offset
	_pivot_y += offset.y


func last_follow_pos() -> Vector3:
	return _last_follow


func set_ice_draw(clock: float, axis: Vector3) -> void:
	ice_draw_clock = clock
	ice_draw_axis = axis


func clear_ice_draw() -> void:
	ice_draw_clock = -1.0


func recenter(pos: Vector3) -> void:
	_ice_view = 0.0
	_ice_look = Vector2.ZERO
	yaw = atan2(-pos.x, pos.z)
	pitch = 0.305
	_pivot_y = pos.y + 1.1
	_rise = 0.0


func reset_look() -> void:
	_pending_motion = Vector2.ZERO
	_ice_look = Vector2.ZERO
	_last_report = Vector2.ZERO
	_report_age = POINTER_PAIR_WINDOW


func view_forward() -> Vector3:
	return Vector3(sin(yaw), 0.0, -cos(yaw))


func throw_distance() -> float:
	return clampf(12.6 - pitch * 17.0, 3.0, 13.0)


func zoom_in() -> void:
	arm = maxf(4.8, arm - 0.5)


func zoom_out() -> void:
	arm = minf(9.5, arm + 0.5)


func look_scale(w) -> float:
	if w.is_spectating():
		return 1.0
	var vid: int = w.view_slot()
	if vid < 0 or vid >= w.game.players.size() or (w.input_ctrl.keys & Game.SKILL_UP) != 0:
		return 1.0
	var f: Game.Fighter = w.game.players[vid]
	if f.skin != 3 or f.dead > 0. or f.frozen > 0. or f.ledge != 0:
		return 1.0
	var starting: bool = f.skill_cd <= .15 and ((w.input_ctrl.keys & Game.SKILL) != 0 or (w.room.mode == Room.GUEST and w.controls.down("skill")))
	return ICE_LOOK_SCALE if f.cast_pending or starting else 1.0


func _apply_turn(delta: Vector2) -> void:
	yaw = wrapf(yaw + delta.x, -PI, PI)
	pitch = clampf(pitch + delta.y, -Game.MAX_ELEVATION, Game.MAX_ELEVATION)


func request_turn(w, delta: Vector2) -> void:
	if look_scale(w) < 1.0:
		_ice_look = (_ice_look + delta * ICE_LOOK_SCALE).limit_length(PI)
		_ice_look.y = clampf(_ice_look.y, -Game.MAX_ELEVATION - pitch, Game.MAX_ELEVATION - pitch)
	else:
		_apply_turn(delta)


func _turn_camera(w, motion: Vector2, remember: bool = true) -> void:
	if remember:
		_last_report = motion
		_report_age = 0.0
	request_turn(w, motion * Vector2(.0034, .0026) * sensitivity)


func advance_ice_look(w, dt: float) -> void:
	# Integrate once per physics step regardless of the mouse report rate.
	if look_scale(w) >= 1.0:
		_ice_look = Vector2.ZERO
	elif not _ice_look.is_zero_approx():
		var turn := (_ice_look * (1.0 - exp(-ICE_LOOK_RESPONSE * dt))).limit_length(ICE_LOOK_LIMIT * dt)
		_ice_look -= turn
		_apply_turn(turn)


func tick_pending_look(w, dt: float) -> void:
	if _pending_motion != Vector2.ZERO and _report_age >= POINTER_PAIR_WINDOW:
		_turn_camera(w, _pending_motion)
		_pending_motion = Vector2.ZERO
	_report_age += dt


func mouse_look(w, motion: Vector2) -> void:
	if not motion.is_finite() or motion == Vector2.ZERO:
		return
	# A cursor warp and its inverse can be several render frames apart.
	# Combine them in raw units before the pitch clamp loses information.
	if _pending_motion != Vector2.ZERO:
		var first := _pending_motion
		if motion.length_squared() <= minf(48. * 48., .04 * first.length_squared()):
			# Ordinary aim corrections do not need to wait behind a warp,
			# nor should they extend the time we wait for its inverse.
			_turn_camera(w, motion, false)
			return
		_pending_motion = Vector2.ZERO
		if first.dot(motion) > .35 * first.length_squared():
			# A second fast report in the same direction confirms a real turn.
			_turn_camera(w, first)
			_turn_camera(w, motion)
		elif (first + motion).length_squared() < .09 * first.length_squared():
			_turn_camera(w, first + motion)
		else:
			_pending_motion = first + motion
		return
	var size := motion.length_squared()
	var continuous := _report_age < POINTER_PAIR_WINDOW and _last_report.dot(motion) > .35 * size
	if not continuous and size * maxf(1.0, sensitivity * sensitivity) >= 128. * 128.:
		_pending_motion = motion
		_report_age = 0.0
	else:
		_turn_camera(w, motion)


func _sight_basis() -> Basis:
	# Keep yaw independent of pitch, even when the view is straight up.
	return Basis(Vector3.UP, -yaw) * Basis(Vector3.RIGHT, -pitch)


func _bank_frame(frame: Basis) -> Basis:
	# Look back down to the action as the boom rises above a steep bank.
	# Both aiming and rendering apply the same correction before recoil.
	var extra := atan2(_rise * cos(pitch), maxf(1.0, arm + _melee * .78 + 1.35 + _rise * sin(pitch)))
	return frame * Basis(Vector3.RIGHT, -minf(extra, Game.MAX_ELEVATION - pitch))


func _regular_arm(w, frame: Basis) -> Vector3:
	var distance := arm + _melee * .78
	var weight := cos(pitch)
	var shoulder := (.48 + _carry_camera * 2.4) * weight
	var offset := frame.y * (maxf(1.18, .195 * arm) * weight) + frame.x * shoulder
	# Retract along the sightline, preserving its projection. Just clamping
	# eye height points a short-range cast backwards at high elevation.
	if frame.z.y < -.001:
		var foot: Vector3 = w.game.players[w.view_slot()].p
		var room_above_floor := .68 + maxf(0.0, foot.y - Game.level(foot))
		var limit := (room_above_floor + offset.y) / -frame.z.y
		var blend := maxf(0.0, 1.0 - absf(distance - limit))
		distance = minf(distance, limit) - .25 * blend * blend
	return frame.z * distance + offset


func _orbit_arm(w, frame: Basis) -> Vector3:
	# The normal follow pivot is 8 cm higher than the ice ray.
	return _regular_arm(w, frame).lerp(Vector3.DOWN * .08, smoothstep(0.0, 1.0, _ice_view))


func crosshair_axis(w) -> Vector3:
	var point := sight_point(w)
	var heading := Game.flat(point)
	if heading.is_zero_approx():
		heading = view_forward()
	return Game.tilted(heading.normalized(), Game.elevation(point))


func sight_point(w) -> Vector3:
	var f: Game.Fighter = w.game.players[w.view_slot()]
	if f.carrying >= 0:
		return view_forward()
	var frame := _sight_basis()
	var sight := _bank_frame(frame)
	var ray := -sight.z
	var origin := f.p + Vector3.UP
	var cam: Camera3D = w.camera
	# Camera shake, bank clearance and interpolation are part of what the
	# player actually sees. Apply unsampled mouse changes before the next draw.
	var eye := _orbit_arm(w, frame) + Vector3.UP * .08
	if not _reset_orbit:
		eye += _orbit_bias + sight.x * cam.h_offset + sight.y * cam.v_offset
	# Keep a guest's beam sight distance while the first held snapshot is in flight.
	var pressing: bool = (w.input_ctrl.keys & Game.SKILL) != 0 or (f.skin == 3 and w.room.mode == Room.GUEST and w.controls.down("skill"))
	var skill: bool = w.input_ctrl.preview_skin == f.skin or (pressing and f.skill_cd <= .15) or f.cast_pending or f.skill_buffer > 0.
	var reach: float = Game.SKILL_RANGES[f.skin] if skill and f.skin in [1, 2, 3, 5] else Game.reach_for_fighter(f, Game.attack_type(f))
	# Intersect the centre ray with the reach sphere, not a guessed depth
	# in the horizontal plane. Use a visible body's depth under the cursor
	# when it is nearer, preserving the actual pixel (no centre snapping).
	var lateral := eye - ray * eye.dot(ray)
	var depth := sqrt(maxf(0.0, reach * reach - lateral.length_squared()))
	var max_depth := depth + .89
	const BODY_RADIUS_SQ := .89 * .89
	var best := BODY_RADIUS_SQ
	for g in w.game.players:
		if g == f or not g.active or g.dead > 0. or g.stealth > 0. or not w.game.visible_to(f, g.p):
			continue
		var delta: Vector3 = g.p - f.p
		var along := delta.dot(ray)
		if along < .03 or along > max_depth:
			continue
		var miss := (delta - lateral - ray * along).length_squared()
		if miss < best and ((skill and f.skin == 1) or Game.clear_line_between(origin, g.p + Vector3.UP)):
			best = miss
			depth = along
	if skill and f.skin == 3 and best == BODY_RADIUS_SQ:
		# Aim at the visible surface under the white sight. Otherwise a
		# 50 m ray pitched into nearby ground can land well below it.
		var surface := Cover.clearance(origin + lateral, ray, depth, .04)
		if surface > .1:
			depth = surface
		# The ground sampler can stop the two oblique rays a few centimetres
		# apart. Preserve a true vertical shot at the pitch limit.
		if _ice_view > 0. and absf(pitch) > 1.52:
			var contact := lateral + ray * depth
			return contact.lerp(-frame.z * contact.length(), smoothstep(1.52, Game.MAX_ELEVATION, absf(pitch)))
	return lateral + ray * depth


func face_closest(w) -> void:
	reset_look()
	var f: Game.Fighter = w.game.players[w.me]
	var target: int = w.game.nearest_enemy(f, 36.0, .85)
	if target < 0:
		return
	var offset: Vector3 = w.game.players[target].p - f.p
	var horizontal := Game.flat(offset).length()
	var bearing := atan2(offset.x, -offset.z) if horizontal > .001 else yaw
	if _ice_view >= 1.0:
		yaw = bearing
		pitch = -Game.elevation(offset)
		return
	# The sightline is offset .48 m to the side and 1.18 m above
	# the pivot in camera space. Solve for both angular corrections.
	var along := horizontal
	for i in 6:
		pitch = clampf(atan2(maxf(1.18, .195 * arm) + .08 - offset.y, along), -Game.MAX_ELEVATION, Game.MAX_ELEVATION)
		var shift := asin(clampf(.48 * cos(pitch) / maxf(.001, horizontal), 0.0, 1.0))
		yaw = wrapf(bearing - shift, -PI, PI)
		along = horizontal * cos(shift)


func _ice_framing(w, f: Game.Fighter, dt: float) -> void:
	if f.skin != 3 or f.dead > 0. or w.game.winner >= 0:
		_ice_view = 0.0
		ice_burst = 0.0
		return
	# A freeze encloses the caster. Pull back before the shell is drawn.
	if f.frozen > 0.:
		ice_burst = 0.0
		dt = 0.0
	var aiming := f.frozen <= 0. and f.cast_pending and f.ice_charge > .05
	if aiming and _ice_view <= 0.:
		# Sight over the same target as the camera moves to the cast origin.
		# Sample once so crossing a cover edge cannot pull the view mid-charge.
		var point := sight_point(w)
		var turn := angle_difference(yaw, atan2(point.x, -point.z)) if Game.flat(point).length() > .01 else 0.0
		_ice_parallax = Vector2(turn, -Game.elevation(point) - pitch)
	# Keep the release flash in first person. A tap skips the transition.
	if not aiming and _ice_view > 0. and not f.cast_pending and f.cast > 0. and dt > 0.:
		return
	var before := smoothstep(0.0, 1.0, _ice_view)
	var goal := 1.0 if aiming else 0.0
	if _ice_view == goal:
		return
	_ice_view = goal if dt == 0.0 else move_toward(_ice_view, goal, dt / (.30 if aiming else .32))
	var shift := _ice_parallax * (smoothstep(0.0, 1.0, _ice_view) - before)
	yaw = wrapf(yaw + shift.x, -PI, PI)
	pitch = clampf(pitch + shift.y, -Game.MAX_ELEVATION, Game.MAX_ELEVATION)


# Minimum extra height at the eye, measured from the rendered fighter.
# The smoothed pivot can trail a dash down a slope by half a body height.
static func _terrain_lift(foot: Vector3, eye: Vector3) -> float:
	var origin := foot + Vector3.UP * 0.96
	# While falling off the island, avoid magnifying a low target into a
	# high overhead shot. The eye still has to clear the grass at the rim.
	origin.y = maxf(origin.y, Game.level(foot) + 0.90)
	var lift := 0.0
	for i in range(2, 25):
		var u := i / 24.0
		var ray := origin.lerp(eye, u)
		if not Cover.on_island(ray):
			continue
		var clearance := 0.05 + 0.24 * u
		lift = maxf(lift, (Game.level(ray) + clearance - ray.y) / u)
	return lift


func update(w, dt: float) -> void:
	var game: Game = w.game
	var cam: Camera3D = w.camera
	var me: int = w.view_slot()
	var spectating: bool = w.is_spectating()
	var f: Game.Fighter = game.players[me]
	if spectating:
		_ice_view = 0.0
		ice_burst = 0.0
	else:
		_ice_framing(w, f, dt)
	var follow: Vector3 = w.avatars[me].position if f.dead <= 0 else f.p
	if f.dead > 0 and w.world_sync.knockouts.has(me):
		var fly := clampf((float(w.world_sync.knockouts[me]) - 0.10) / 0.83, 0.0, 1.0)
		follow += f.ko_dir * fly * 5.8 + Vector3.UP * fly * 6.6
	var target_y := maxf(follow.y + 1.08, Land.SEA_LEVEL + 1.4)
	var snap := _reset_orbit or dt == 0.0
	_reset_orbit = false
	# Integrate a short follow lag over the actual travelled segment. A
	# contact pause or the end of a dash cannot reverse the camera in one tick.
	if snap:
		_camera_anchor = follow
		_last_follow = follow
		_last_yaw = yaw
	var travel := follow - _last_follow
	if not snap:
		var weight := 1.0 - exp(-dt * 31.0)
		_camera_anchor = _camera_anchor.lerp(_last_follow, weight) + travel * (1.0 - weight / (dt * 31.0))
		_camera_anchor = follow + (_camera_anchor - follow).limit_length(1.15)
	var turn := 0.0 if snap else clampf(angle_difference(_last_yaw, yaw) / dt, -10.0, 10.0)
	var velocity := Vector3.ZERO if snap else (travel / dt).limit_length(32.0)
	_last_follow = follow
	_last_yaw = yaw
	_pivot_y = target_y if snap else lerpf(_pivot_y, target_y, 1.0 - exp(-dt * 14.0))
	_pivot_y = clampf(_pivot_y, target_y - 0.68, target_y + 0.68)
	var pivot := Vector3(_camera_anchor.x, _pivot_y, _camera_anchor.z)
	pivot = pivot.lerp(follow + Vector3.UP * 1.08, smoothstep(.92, 1.55, absf(pitch)))
	var frame := _sight_basis()
	_carry_camera = lerpf(_carry_camera, 1.0 if f.carrying >= 0 else 0.0, 1.0 - exp(-dt * 12.0))
	pivot += Vector3.UP * _carry_camera * 0.72
	var running := Game.devil_running(f)
	var lag := -Game.skill_axis(f) * minf(1.0, f.travel * 0.32) if running else Vector3.ZERO
	_devil_follow = _devil_follow.lerp(lag, 1.0 - exp(-dt * 15.0))
	pivot += _devil_follow
	var first_person := smoothstep(0.0, 1.0, _ice_view)
	pivot = pivot.lerp(f.p + Vector3.UP * 1.08, first_person)
	var tilt := 0.0
	if f.ledge > 0:
		var depth := (f.ledge_top - follow).dot(f.facing)
		var across := smoothstep(0.0, Cover.LEDGE_STEP + Cover.LEDGE_OFFSET, depth)
		_ledge_view = across if snap else minf(across, _ledge_view + dt * 8.0)
		# Only raise the orbit when it looks back across the lip. Keep the
		# player's yaw and movement axes free, even at the edge of the island.
		var over_lip := -view_forward().dot(f.facing)
		var clearance := atan2(maxf(.6, f.ledge_top.y - follow.y) * over_lip, .36)
		tilt = maxf(0.0, maxf(-.16, clearance) - pitch) * _ledge_view
	else:
		# A kick or drop can end a grip while the camera is still above the lip.
		_ledge_view = 0.0 if snap else move_toward(_ledge_view, 0.0, dt * 7.0)
	_ledge_tilt = tilt if snap else move_toward(_ledge_tilt, tilt, dt * 5.4)
	_ledge_tilt = minf(_ledge_tilt, maxf(0., Game.MAX_ELEVATION - pitch))
	if _ledge_tilt > 0.0:
		frame = frame * Basis(Vector3.RIGHT, -_ledge_tilt)
	var hanging := _ledge_view
	pivot = pivot.lerp(follow + Vector3.UP * 1.08, hanging)
	# Keep the player low in the frame. Look over the near ridge even when
	# backing into a hill, by raising the entire sight line, never clipping it.
	var near := 0.0
	for g in game.players:
		if not g.active or g.id == me or g.dead > 0 or g.stealth > 0. or not game.visible_to(f, g.p):
			continue
		var dist := Game.flat(g.p - f.p).length()
		near = maxf(near, 1.0 - smoothstep(2.0, 5.4, dist))
	_melee = lerpf(_melee, near, 1.0 - exp(-dt * 5.8))
	var boom := _orbit_arm(w, frame)
	if hanging > 0.:
		boom = boom.lerp(frame.z * arm + frame.y * .49, hanging)
	# Sample the turning arc before the eye enters a slope or a wall.
	var soon := velocity * 0.06
	var later := velocity * 0.12
	if f.grounded and velocity.length_squared() > 1.0 and absf(follow.y - Game.level(follow)) < .15:
		soon.y = Game.level(follow + soon) - follow.y
		later.y = Game.level(follow + later) - follow.y
	var next_eye := pivot + soon + boom.rotated(Vector3.UP, -turn * .06)
	var far_eye := pivot + later + boom.rotated(Vector3.UP, -turn * .12)
	var floor_lift := _terrain_lift(follow, pivot + boom)
	var lift := floor_lift
	if not snap and (absf(turn) > 0.02 or velocity.length_squared() > 0.01):
		lift = maxf(lift, _terrain_lift(follow + soon, next_eye) - 0.18)
		lift = maxf(lift, _terrain_lift(follow + later, far_eye) - 0.45)
	var desired_lift := lift + minf(0.55, lift * 2.0)
	var margin := 1.0 - smoothstep(.50, .80, pitch)
	if margin > 0.:
		for arc: float in [-.41, .41]:
			var side_lift := _terrain_lift(follow, pivot + boom.rotated(Vector3.UP, arc))
			desired_lift = maxf(desired_lift, margin * (side_lift - .65))
	var rise_speed := 14.5 + minf(11.5, maxf(0.0, -velocity.y) * 0.55) + maxf(0.0, absf(turn) - 3.65) * 2.2
	rise_speed *= maxf(1.0, arm / DEFAULT_ARM)
	rise_speed += maxf(0.0, arm - DEFAULT_ARM) * 2.0 * smoothstep(9.0, 22.0, velocity.length())
	if desired_lift < _rise:
		rise_speed = 8.0
	var eased := lerpf(_rise, desired_lift, 1.0 - exp(-dt * 36.0))
	_rise = desired_lift if snap else maxf(floor_lift, move_toward(_rise, eased, dt * rise_speed))
	_rise *= 1.0 - first_person
	boom.y += _rise
	next_eye.y += _rise
	far_eye.y += _rise
	cam.position = pivot + boom
	_orbit_bias = pivot - (f.p + Vector3.UP * 1.08) + Vector3.UP * _rise
	var sight_frame := _bank_frame(frame)
	var offset := cam.position - follow - Vector3.UP
	var gap := (offset - sight_frame.z * offset.dot(sight_frame.z)).length()
	var fade := 1.0 - smoothstep(.52, 1.14, gap) * smoothstep(1.55, 3.6, offset.length())
	# Hide the local face and equipped props before the eye passes inside them.
	var inside := first_person > 0. and (first_person >= .99 or offset.length() < 1.55)
	w.avatars[me].set_rig_visible(not inside)
	if inside:
		w.focus_ring.hide()
		w.shadows[me].hide()
		w.hammers[me].hide()
	var ice_tip := Vector3.INF
	if f.skin == 3 and f.cast_pending:
		w.ice_foci[me].hide()
		ice_tip = IceProjection.aim_point(game, f)
		var head: Vector3 = w.avatars[me].head_world_position()
		var sight := Geometry3D.get_closest_point_to_segment(head, cam.position, ice_tip)
		fade = maxf(fade, .88 * (1.0 - smoothstep(.74, 1.42, head.distance_to(sight))))
	w.avatars[me].set_aim_fade(fade * (1.0 - hanging))
	_update_occlusion(w, f, follow, pivot, next_eye, far_eye, soon, later, first_person, dt, snap)
	var ice_kick := _apply_lens_and_shake(w, f, sight_frame, first_person, dt, snap)
	w.world_sync.update_camera_props(w, f, inside, ice_tip, ice_kick, follow, dt)


func _update_occlusion(w, f: Game.Fighter, follow: Vector3, pivot: Vector3, next_eye: Vector3,
		far_eye: Vector3, soon: Vector3, later: Vector3, first_person: float, dt: float, snap: bool) -> void:
	var cam: Camera3D = w.camera
	var skull: Vector3 = w.avatars[w.view_slot()].head_world_position() if f.dead <= 0. else pivot
	var cheek := skull.move_toward(cam.position, .68)
	var body := follow + Vector3.UP * .56
	if f.dead <= 0. and follow.y >= Game.level(follow) - .12:
		w.stage.reveal_player(follow)
	else:
		w.stage.reveal_player()
	for i in Forts.BLOCKS.size():
		var box: AABB = Forts.BLOCKS[i]
		var support := f.ledge > 0 and absf(box.end.y - f.ledge_top.y) < .03 and Cover.within(box, f.ledge_top)
		if first_person >= .99 or (support and box.intersects_segment(cam.position, skull) == null):
			w.forts.set_obscured(i, false, dt, true)
			continue
		var obscures := box.grow(.74).intersects_segment(cam.position, cheek) != null or (
			box.grow(.48).intersects_segment(cam.position, body) != null)
		var ahead_box := box.grow(.38)
		var approaching := not snap and (ahead_box.intersects_segment(next_eye, cheek + soon) != null or
			ahead_box.intersects_segment(far_eye, cheek + later) != null)
		var crossing := box.grow(.25).has_point(cam.position) or box.intersects_segment(cam.position, skull) != null
		w.forts.set_obscured(i, obscures or approaching or crossing, dt, snap or crossing)


func _apply_lens_and_shake(w, f: Game.Fighter, sight_frame: Basis, first_person: float,
		dt: float, snap: bool) -> float:
	var cam: Camera3D = w.camera
	var t: float = w.t
	# Alter presentation only. Never feed recoil back into aim or mouse input.
	var zoom := -lens_kick + 3.0 * _devil_follow.length()
	launch_view = maxf(0.0, launch_view - dt)
	zoom += 6.4 * smoothstep(0.0, 0.43, launch_view) * (1.0 - smoothstep(0.49, 0.73, launch_view))
	_display_zoom = zoom if snap else lerpf(_display_zoom, zoom, 1.0 - exp(-dt * 30.0))
	var charged := smoothstep(.68, 1.0, f.ice_charge / Game.ICE_CHARGE_FULL) if f.cast_pending else 0.0
	var ice_kick := ice_burst * ice_burst * ice_power * _ice_view
	cam.fov = 56.5 + _display_zoom + first_person * ICE_FOV_BONUS + _ice_view * (charged * 2.3 + ice_kick * 9.0)
	cam.basis = sight_frame
	cam.h_offset = kick_axis * sin(t * 82.0) * kick * 0.36 + wave_shake * 0.10 * sin(t * 83.0)
	cam.v_offset = cos(t * 74.0) * kick * 0.31 + wave_shake * 0.17 * cos(t * 98.0)
	cam.h_offset *= 1.0 - first_person
	cam.v_offset *= 1.0 - first_person
	cam.h_offset += .063 * sin(114.0 * t) * ice_kick
	cam.v_offset += .085 * cos(98.0 * t) * ice_kick
	ice_burst = maxf(0.0, ice_burst - dt * 4.0)
	wave_shake = maxf(0.0, wave_shake - dt * 4.6)
	kick = maxf(0.0, kick - dt * 1.25)
	lens_kick *= exp(-dt * 18.0)
	return ice_kick

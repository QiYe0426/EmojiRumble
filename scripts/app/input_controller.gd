extends RefCounted
## Handles keyboard/mouse routing, binding capture, targeted skill selection
## (vortex map / ice blink), skill range preview highlighting, and movement vectors.

const Game = preload("res://scripts/sim/match.gd")
const HexTournament = preload("res://scripts/sim/hex_tournament.gd")
const Land = preload("res://scripts/world/island_view.gd")
const Room = preload("res://scripts/net/room.gd")
const LocalControls = preload("res://scripts/app/local_controls.gd")
const AbilityTarget = preload("res://scripts/sim/ability_target.gd")
const SweepCut = preload("res://scripts/replay/sweep_cut.gd")

var keys := 0
# Local-only until release. Do not arm a cast, alert bots, or give armor
# while inspecting a range. The skin also identifies a devil second press.
var preview_skin := -1
var preview_targets := 0
var choosing_storm := false
var storm_angle := 0.0
var storm_cursor := AbilityTarget.CENTER
var step_spot := Vector3.INF
var ranking_open := false
var binding_action := ""
var binding_slot := 0
var binding_candidate := 0

var _picked_skill := 0
var _picked_point := Vector3.ZERO
var _move_axes := Vector2.INF
var _move_world := Vector3.ZERO
var _vault_pressed := false
var _drop_held := false


func reset_combat(w) -> void:
	clear_focus_state()
	step_spot = Vector3.INF
	cancel_preview(w)


func clear_ledge_input() -> void:
	_move_axes = Vector2.INF
	_vault_pressed = false
	_drop_held = false


func clear_focus_state() -> void:
	clear_ledge_input()
	choosing_storm = false
	_picked_skill = 0
	ranking_open = false


func cancel_preview(w) -> void:
	w.camera_rig.clear_ice_draw()
	w.ice_frame.reset()
	w.ice_projection.clear()
	preview_skin = -1
	preview_targets = 0
	for actor in w.avatars:
		actor.set_skill_highlight(false)


func _can_preview(w, f: Game.Fighter) -> bool:
	return f.active and f.dead <= 0. and f.frozen <= 0. and f.ledge == 0 and w.game.countdown <= .1 and w.game.winner < 0 and f.carrying < 0 and f.skill_cd <= .15 and (f.skin != 1 or f.stealth > 0. or Game.vortex_dash(f))


func save_bindings(w) -> void:
	w.popup = "bindings"
	w.status = "键位已保存到本机" if w.controls.save_to(w.settings_path) == OK else "无法写入设置，改动仅本次有效"
	w.ui.update_field()


func propose_binding(w, code: int) -> void:
	w.status = w.controls.check(binding_action, binding_slot, code)
	if w.status != "":
		return
	var other: String = w.controls.owner(code)
	if other != "" and other != binding_action:
		binding_candidate = code
		w.popup = "swap_binding"
		w.ui.update_field()
	elif w.controls.assign(binding_action, binding_slot, code):
		save_bindings(w)


func _binding_input(w, event: InputEvent) -> void:
	if event is InputEventKey:
		w.get_viewport().set_input_as_handled()
		if not event.pressed or event.echo:
			return
		if event.keycode == KEY_ESCAPE:
			w.activate("back")
		elif w.popup == "capture":
			if event.keycode == KEY_BACKSPACE:
				propose_binding(w, 0)
			else:
				var code := LocalControls.code_for(event)
				if code:
					propose_binding(w, code)
	elif w.popup == "capture" and event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT and w.ui.hit_test(event.position) in ["back", "clear_binding"]:
			return
		w.get_viewport().set_input_as_handled()
		propose_binding(w, LocalControls.code_for(event))


func _storm_input(w, event: InputEvent) -> void:
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		storm_cursor = event.position
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			var at := AbilityTarget.map_point(storm_cursor, storm_angle)
			if not at.is_finite():
				return
			_picked_skill = Room.POINT_TORNADO
			_picked_point = at
		elif event.button_index != MOUSE_BUTTON_RIGHT:
			return
	elif not (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE):
		return
	choosing_storm = false
	w.set_mouse_capture(true)


func handle_input(w, event: InputEvent) -> void:
	if choosing_storm:
		_storm_input(w, event)
		w.get_viewport().set_input_as_handled()
		return
	# Tab is a read-only overlay. It leaves pointer capture and held attacks alone.
	if event is InputEventKey and LocalControls.code_for(event) == KEY_TAB and w.page == "game" and w.popup == "":
		if not event.echo:
			ranking_open = event.pressed and not event.alt_pressed and w.game.winner < 0
			w.ui.queue_redraw()
		w.get_viewport().set_input_as_handled()
		return
	if w.popup in ["bindings", "capture", "swap_binding", "reset_bindings"]:
		_binding_input(w, event)
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if _handle_menu_key(w, event.keycode):
			return
	if w.page != "game" or w.victory.winner >= 0 or w.popup != "" or w.is_hex_overlay_open() or (w.is_web and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED):
		return
	if event is InputEventMouseMotion:
		if w.finale <= SweepCut.BANNER:
			w.camera_rig.mouse_look(w, event.screen_relative if not w.is_automated else event.relative)
		return
	if w.is_spectating():
		if event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_LEFT:
				w.cycle_spectate(1)
			elif event.button_index == MOUSE_BUTTON_RIGHT:
				w.cycle_spectate(-1)
			elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
				w.camera_rig.zoom_in()
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				w.camera_rig.zoom_out()
		elif event is InputEventKey and event.pressed and not event.echo:
			if event.keycode in [KEY_SPACE, KEY_D, KEY_RIGHT]:
				w.cycle_spectate(1)
			elif event.keycode in [KEY_A, KEY_LEFT]:
				w.cycle_spectate(-1)
		return
	if (event is InputEventKey and not event.echo) or event is InputEventMouseButton:
		var action: String = w.controls.input_action(event)
		match action:
			"forward", "left", "right", "backward":
				# A release and a fresh press can arrive in one physics step.
				_move_axes = Vector2.INF
				# An approach key held through contact must not climb or drop.
				if w.controls.ledge_mode == LocalControls.LedgeMode.SEPARATE:
					var hanging: bool = w.game.players[w.me].ledge == 1
					if action == "forward" and event.pressed and hanging:
						_vault_pressed = true
					elif action == "backward":
						_drop_held = event.pressed and hanging
			"punch": keys |= Game.DOWN if event.pressed else Game.UP
			"dash": keys |= Game.DASH
			"jump": keys |= Game.JUMP
			"use": keys |= Game.USE
			"focus":
				if w.finale <= SweepCut.BANNER:
					w.camera_rig.face_closest(w)
			"skill":
				if not event.pressed and w.camera_rig.look_scale(w) < 1.0:
					w.camera_rig.reset_look()
				keys |= Game.SKILL if event.pressed else Game.SKILL_UP
			"throw": keys |= Game.THROW_BTN
			"dive": keys |= Game.DIVE
			"zoom_in":
				if w.finale <= SweepCut.BANNER:
					w.camera_rig.zoom_in()
			"zoom_out":
				if w.finale <= SweepCut.BANNER:
					w.camera_rig.zoom_out()


func _handle_menu_key(w, code: Key) -> bool:
	if w.popup == "nickname":
		if code == KEY_ESCAPE and not w.nickname.is_empty():
			w.activate("back")
		elif code in [KEY_ENTER, KEY_KP_ENTER] and not w.ui.nickname.has_focus():
			w.activate("save_nickname")
		return true
	if w.ui.nickname.has_focus():
		if code == KEY_ESCAPE:
			w.ui.nickname.release_focus()
		return true
	if code == KEY_F11:
		w.activate("screen")
	elif code == KEY_F3:
		w.debug_mode = not w.debug_mode
	elif code == KEY_M and not w.ui.ip.has_focus() and not w.ui.code.has_focus():
		w.activate("mute")
	elif code == KEY_ESCAPE:
		if w.popup == "connecting":
			w.activate("cancel")
		elif w.popup != "":
			w.activate("back")
		elif w.page == "game" and w.victory.winner >= 0:
			w.finish_match()
		elif w.page == "game":
			w.activate("pause")
		elif w.page == "select":
			w.activate("setup")
		elif w.page == "lobby":
			w.activate("leave_room")
		elif w.page == "over":
			w.activate("home")
	elif w.popup == "solo":
		if code in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			w.activate("select")
		elif code in [KEY_UP, KEY_W, KEY_DOWN, KEY_S]:
			w.activate("mode:0" if w.game_mode == Game.Mode.HEXTECH else "mode:1")
		elif code in [KEY_LEFT, KEY_A, KEY_RIGHT, KEY_D]:
			if w.game_mode == Game.Mode.HEXTECH:
				w.activate("count:%d" % (6 if w.player_count == 4 else 4))
			else:
				var delta := -1 if code in [KEY_LEFT, KEY_A] else 1
				w.activate("count:%d" % clampi(w.player_count + delta, 2, Game.COUNT))
		elif code >= KEY_2 and code <= KEY_6:
			var picked_n := code - KEY_0
			if w.game_mode != Game.Mode.HEXTECH or picked_n in [4, 6]:
				w.activate("count:%d" % picked_n)
		return true
	elif w.popup == "":
		if w.page == "game" and w.room.is_hextech() and w.room.hex_stage == HexTournament.Stage.DRAFT:
			var idx := -1
			if code in [KEY_1, KEY_KP_1]:
				idx = 0
			elif code in [KEY_2, KEY_KP_2]:
				idx = 1
			elif code in [KEY_3, KEY_KP_3]:
				idx = 2
			if idx >= 0 and idx < w.room.hex_my_offer.size():
				w.activate("augment:pick:%d" % w.room.hex_my_offer[idx])
				return true
			return false
		if w.page == "home":
			if code in [KEY_ENTER, KEY_SPACE, KEY_KP_ENTER]:
				# The opening key must not also submit the newly focused room field.
				w.get_viewport().set_input_as_handled()
				w.activate(w.ui.home_choice)
				return true
			elif code in [KEY_UP, KEY_DOWN, KEY_W, KEY_S]:
				w.ui.hovered = ""
				w.ui.home_choice = "online" if w.ui.home_choice == "solo" else "solo"
			elif code in [KEY_LEFT, KEY_A, KEY_RIGHT, KEY_D]:
				w.activate("prev" if code in [KEY_LEFT, KEY_A] else "next")
		elif w.page in ["select", "lobby"]:
			if code == KEY_A or code == KEY_LEFT:
				w.activate("prev")
			elif code == KEY_D or code == KEY_RIGHT:
				w.activate("next")
			elif code in [KEY_W, KEY_UP]:
				w.activate("hero_up")
			elif code in [KEY_S, KEY_DOWN]:
				w.activate("hero_down")
			elif code in [KEY_ENTER, KEY_SPACE, KEY_KP_ENTER]:
				w.activate("start" if w.page == "select" or w.room.leads_room() else "ready")
				return true
		elif code in [KEY_ENTER, KEY_KP_ENTER] and w.in_results():
			w.activate("play")
			return true
	return false


func _targeted_skill(w, f: Game.Fighter) -> bool:
	if choosing_storm:
		if not Game.vortex_ready(f) or f.dead > 0. or w.game.winner >= 0:
			choosing_storm = false
			if w.game.winner < 0:
				w.set_mouse_capture(true)
		return true
	if (keys & Game.SKILL) == 0 or w.game.countdown > 0. or w.game.winner >= 0:
		return false
	if Game.vortex_ready(f):
		if Game.can_place_vortex(f):
			choosing_storm = true
			storm_cursor = AbilityTarget.CENTER
			storm_angle = -w.camera_rig.yaw
			w.set_mouse_capture(false)
			keys = Game.CANCEL
		else:
			keys &= ~(Game.SKILL | Game.SKILL_UP)
		return true
	if f.skin == 3 and f.ice_steps > 0 and not f.cast_pending:
		keys &= ~(Game.SKILL | Game.SKILL_UP)
		if Game.can_ice_step(f) and step_spot.is_finite():
			_picked_point = step_spot
			_picked_skill = Room.POINT_UPPER if step_spot.y > Game.level(step_spot) + .01 else Room.POINT_STEP
		elif not step_spot.is_finite():
			w.fx_dispatch.set_notice("请瞄准岛上可落脚的位置", .8)
		return true
	return false


func process_skill_input(w, f: Game.Fighter) -> void:
	if f.frozen > 0. or f.ledge != 0:
		# Drop both edges and any uncommitted map click. Releasing the
		# original key after thaw must not fire a previously held preview.
		keys &= ~(Game.SKILL | Game.SKILL_UP)
		_picked_skill = 0
		if preview_skin >= 0:
			cancel_preview(w)
		if choosing_storm:
			choosing_storm = false
			w.set_mouse_capture(true)
		return
	if _targeted_skill(w, f):
		return
	if preview_skin >= 0 and (f.skin != preview_skin or not _can_preview(w, f)):
		cancel_preview(w)
	if f.skin == 3:
		return
	var down := (keys & Game.SKILL) != 0
	var up := (keys & Game.SKILL_UP) != 0
	keys &= ~(Game.SKILL | Game.SKILL_UP)
	if down:
		if f.skin == 1 and f.stealth <= 0. and not Game.vortex_dash(f):
			keys |= Game.SKILL
			return
		if _can_preview(w, f):
			preview_skin = f.skin
	if up and preview_skin == f.skin:
		keys |= Game.SKILL | Game.SKILL_UP
		cancel_preview(w)


func commit_point(w) -> void:
	if _picked_skill == 0:
		return
	if w.room.mode == Room.GUEST:
		w.room.send_controls(Game.flat(_picked_point) / Land.RADIUS, _picked_skill)
	elif w.room.is_hextech():
		if _picked_skill == Room.POINT_TORNADO:
			w.room.tournament.place_vortex(w.me, _picked_point)
		else:
			w.room.tournament.ice_step(w.me, _picked_point, _picked_skill == Room.POINT_UPPER)
	elif _picked_skill == Room.POINT_TORNADO:
		w.game.place_vortex(w.me, _picked_point)
	else:
		w.game.ice_step(w.me, _picked_point, _picked_skill == Room.POINT_UPPER)
	_picked_skill = 0


func preview_direction(w, f: Game.Fighter) -> Vector3:
	if w.popup != "" or w.game.winner >= 0 or f.dead > 0. or f.frozen > 0. or f.ledge != 0 or not f.active or w.finale > SweepCut.BANNER:
		return Vector3.ZERO
	if f.skin == 3 and f.cast_pending:
		return Game.skill_axis(f)
	if preview_skin != f.skin or not _can_preview(w, f):
		return Vector3.ZERO
	if f.skin != 2 and Game.hard_controlled(f):
		return Vector3.ZERO
	return Game.skill_axis(f) if f.skin in [0, 4] else w.crosshair_axis()


func update_preview(w, f: Game.Fighter, axis: Vector3) -> void:
	var mask := 0
	if axis != Vector3.ZERO:
		for g in w.game.players:
			if g != f and w.game.visible_to(f, g.p) and Game.preview_hits(f, g, axis):
				mask |= 1 << g.id
	for actor in w.game.players:
		if (mask | preview_targets) & (1 << actor.id):
			w.avatars[actor.id].set_skill_highlight((mask & (1 << actor.id)) != 0)
	preview_targets = mask


func movement_buttons(controls: LocalControls) -> int:
	# Held flags travel with movement, separate from one-shot button edges
	# and from the point-encoded skill commands.
	match controls.grab_mode:
		LocalControls.GrabMode.MANUAL:
			return keys | (Game.MANUAL_GRAB if controls.down("grab_edge") else Game.NO_GRAB)
		LocalControls.GrabMode.OFF:
			return keys | Game.NO_GRAB
	return keys


func build_move_and_turn(w, dt: float) -> Vector3:
	if w.popup != "":
		clear_ledge_input()
		return Vector3.ZERO
	var steer := float(w.controls.down("turn_right")) - float(w.controls.down("turn_left"))
	var tilt := float(w.controls.down("tilt_down")) - float(w.controls.down("tilt_up"))
	if steer != 0. or tilt != 0.:
		w.camera_rig.request_turn(w, Vector2(steer * 3.65, tilt * 1.9) * dt)
	w.camera_rig.advance_ice_look(w, dt)
	var side := float(w.controls.down("right")) - float(w.controls.down("left"))
	var fighter: Game.Fighter = w.game.players[w.me]
	if w.controls.ledge_mode == LocalControls.LedgeMode.SEPARATE and fighter.ledge == 1:
		# Both profiles feed the same simulation and ordered network actions.
		# Use the wall normal, independent of camera orbit. Jump wins a tie.
		var vault := _vault_pressed
		_vault_pressed = false
		var inward := fighter.facing.normalized()
		if keys & Game.JUMP:
			return (-inward + inward.cross(Vector3.UP) * side).normalized()
		if vault:
			keys |= Game.JUMP
			return Vector3.ZERO
		return -inward if _drop_held and w.controls.down("backward") else Vector3.ZERO
	_vault_pressed = false
	_drop_held = false
	if w.controls.ledge_mode == LocalControls.LedgeMode.SEPARATE and fighter.ledge == 2:
		# A later direction change cannot reinterpret a dedicated vault.
		return Vector3.ZERO
	var ahead := float(w.controls.down("forward")) - float(w.controls.down("backward"))
	# Turning the camera to watch an opponent must not turn a held approach
	# into a request to drop. A new movement chord uses the current camera.
	var axes := Vector2(side, ahead)
	if fighter.ledge != 0 and axes == _move_axes:
		return _move_world
	_move_axes = axes
	var forward: Vector3 = w.view_forward()
	_move_world = (forward * ahead + forward.cross(Vector3.UP) * side).normalized()
	return _move_world

extends Node3D
## Root scene orchestrator: assembles world/UI/network nodes, owns high-level
## page & popup lifecycle, and delegates camera, input, world sync, and combat
## effect presentation to focused controllers under scripts/app/.

signal pose_sampled(dt: float)

const Land = preload("res://scripts/world/island_view.gd")
const Game = preload("res://scripts/sim/match.gd")
const HexTournament = preload("res://scripts/sim/hex_tournament.gd")
const Face = preload("res://scripts/fighter/fighter_view.gd")
const Visuals = preload("res://scripts/fighter/hero_visual_registry.gd")
const PoseInput = preload("res://scripts/fighter/pose_input.gd")
const ChargeView = preload("res://scripts/objects/charge_view.gd")
const HammerView = preload("res://scripts/objects/hammer_view.gd")
const BombGesture = preload("res://scripts/objects/bomb_gesture.gd")
const BombView = preload("res://scripts/objects/bomb_view.gd")
const Victory = preload("res://scripts/replay/victory_director.gd")
const SweepCut = preload("res://scripts/replay/sweep_cut.gd")
const Pickup = preload("res://scripts/objects/pickup_view.gd")
const Room = preload("res://scripts/net/room.gd")
const NameFont = preload("res://scripts/ui/name_font.gd")
const PanelUI = preload("res://scripts/ui/interface.gd")
const LocalControls = preload("res://scripts/app/local_controls.gd")
const Audio = preload("res://scripts/app/sfx.gd")
const Sparks = preload("res://scripts/vfx/impact.gd")
const InkTrail = preload("res://scripts/vfx/ink_trail.gd")
const Momentum = preload("res://scripts/vfx/momentum.gd")
const ImpactFrame = preload("res://scripts/vfx/impact_frame.gd")
const Guide = preload("res://scripts/guides/aim_guide.gd")
const Telegraph = preload("res://scripts/guides/telegraph.gd")
const IceProjection = preload("res://scripts/guides/ice_projection.gd")
const IceFocus = preload("res://scripts/vfx/ice_focus.gd")
const IceFrame = preload("res://scripts/vfx/ice_frame.gd")
const Poison = preload("res://scripts/objects/poison_view.gd")
const Ice = preload("res://scripts/objects/ice_view.gd")
const ExitTrail = preload("res://scripts/vfx/exit_trail.gd")
const Forts = preload("res://scripts/world/forts_view.gd")
const VortexView = preload("res://scripts/objects/vortex_view.gd")

const CameraRig = preload("res://scripts/app/camera_rig.gd")
const WorldSync = preload("res://scripts/app/world_sync.gd")
const EffectDispatcher = preload("res://scripts/app/effect_dispatcher.gd")
const InputController = preload("res://scripts/app/input_controller.gd")

const SWEEP_DURATION := Game.SWEEP_DURATION

var launch_notice_until := 0
var game := Game.new()
var room := Room.new()
var audio := Audio.new()
var impact := Sparks.new()
var ink := InkTrail.new()
var smoke := Momentum.new()
var hit_frame := ImpactFrame.new()
var ice_frame := IceFrame.new()
var guide := Guide.new()
var telegraph := Telegraph.new()
var ice_projection := IceProjection.new()
var vortex_view := VortexView.new()
var ui := PanelUI.new()
var camera := Camera3D.new()
var stage := Land.new()
var forts := Forts.new()
var poison := Poison.new()
var victory := Victory.new()
var sweep_cut := SweepCut.new()
var controls := LocalControls.new()

var camera_rig := CameraRig.new()
var world_sync := WorldSync.new()
var fx_dispatch := EffectDispatcher.new()
var input_ctrl := InputController.new()

var avatars: Array[Face] = []
var shadows: Array[MeshInstance3D] = []
var hammers: Array[HammerView] = []
var charges: Array[ChargeView] = []
var bomb_gestures: Array[BombGesture] = []
var goodies: Array[Pickup] = []
var projectiles: Array[BombView] = []
var held_bombs: Array[BombView] = []
var ices: Array[Ice] = []
var exits: Array[ExitTrail] = []
var hazards: Array[MeshInstance3D] = []
var ice_foci: Array[IceFocus] = []
var focus_ring: MeshInstance3D

var nickname := ""
var player_count := Game.COUNT
var game_mode := Game.Mode.CLASSIC
var spectate_slot := -1
var page := "home"
var popup := ""
var kick_slot := -1
var me := 0
var t := 0.0
var status := ""
var local_ip := ""
var debug_mode := false
var settings_path := "user://controls.cfg"
var finale := 0.0
var finale_owner := 0
var winner_seen := false
var is_web := OS.has_feature("web")
var is_automated := false

var _lobby_game: Game
var _backdrop: MeshInstance3D
var _deferred_geometry: Array[GeometryInstance3D] = []
var _home_count := Game.COUNT
var _home_mode := Game.Mode.CLASSIC
var _last_hex_stage := HexTournament.Stage.IDLE
var _solo_skin := -1
var _browser_keys: JavaScriptObject
var _name_font := NameFont.new()
var _kick_token := 0
var _kick_round := -1
var _home_pop := 0.0
var _waiting_peer_frame := -1
var _was_dead := false
var _lock_deadline := 0
var _count := 3
var _net_frame := 0
var _loaded := false

# Clean public view properties delegated to controllers for UI & replay consumers.
var yaw: float:
	get: return camera_rig.yaw
	set(v): camera_rig.yaw = v
var pitch: float:
	get: return camera_rig.pitch
	set(v): camera_rig.pitch = v
var arm: float:
	get: return camera_rig.arm
	set(v): camera_rig.arm = v
var sensitivity: float:
	get: return camera_rig.sensitivity
var preview_skin: int:
	get: return input_ctrl.preview_skin
var preview_targets: int:
	get: return input_ctrl.preview_targets
var choosing_storm: bool:
	get: return input_ctrl.choosing_storm
var storm_angle: float:
	get: return input_ctrl.storm_angle
var storm_cursor: Vector2:
	get: return input_ctrl.storm_cursor
var step_spot: Vector3:
	get: return input_ctrl.step_spot
var ranking_open: bool:
	get: return input_ctrl.ranking_open
var binding_action: String:
	get: return input_ctrl.binding_action
var binding_slot: int:
	get: return input_ctrl.binding_slot
var binding_candidate: int:
	get: return input_ctrl.binding_candidate
var announcement: String:
	get: return fx_dispatch.announcement
var announcement_time: float:
	get: return fx_dispatch.announcement_time
var announcement_actor: int:
	get: return fx_dispatch.announcement_actor
var announcement_points: int:
	get: return fx_dispatch.announcement_points
var announcement_duration: float:
	get: return fx_dispatch.announcement_duration
var skill_report: String:
	get: return fx_dispatch.skill_report
var report_time: float:
	get: return fx_dispatch.report_time
var report_hits: int:
	get: return fx_dispatch.report_hits
var notice: String:
	get: return fx_dispatch.notice
var notice_time: float:
	get: return fx_dispatch.notice_time


func set_sensitivity(value: float, save: bool = true) -> void:
	if not is_finite(value):
		return
	camera_rig.sensitivity = snappedf(clampf(value, 0.20, 3.0), 0.05)
	if save:
		var cfg := ConfigFile.new()
		cfg.load(settings_path)
		cfg.set_value("mouse", "sensitivity", camera_rig.sensitivity)
		if cfg.save(settings_path) != OK:
			push_warning("Mouse settings could not be saved")


func load_sensitivity() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(settings_path) == OK:
		nickname = Room.clean_name(str(cfg.get_value("player", "nickname", "")))
		controls.load_from(cfg)
		var saved: Variant = cfg.get_value("mouse", "sensitivity", 1.0)
		if saved is float or saved is int:
			set_sensitivity(float(saved), false)


func _ready() -> void:
	var trace_startup := OS.has_feature("windows") and DisplayServer.get_name() != "headless"
	if trace_startup:
		print("EmojiRumble ", ProjectSettings.get_setting("application/config/version"), " | loading menu")
	Engine.max_fps = 144
	is_automated = get_tree().get_script() != null or DisplayServer.get_name() == "headless" or (
		not Engine.get_write_movie_path().is_empty() or "--silent-test" in OS.get_cmdline_user_args())
	if is_automated:
		AudioServer.set_bus_mute(0, true)
		settings_path = "user://test_controls_%d.cfg" % OS.get_process_id()
	load_sensitivity()
	_build_scene_tree()
	_home()
	if is_web:
		_preview_island()
	_loaded = true
	if nickname.is_empty():
		popup = "nickname"
		ui.update_field()
	if trace_startup:
		print("EmojiRumble | menu ready")
		RenderingServer.frame_post_draw.connect(_first_frame, CONNECT_ONE_SHOT)


func _build_scene_tree() -> void:
	add_child(stage)
	add_child(forts)
	add_child(poison)
	add_child(camera)
	camera.current = true
	camera.near = 0.15
	camera.far = 180.0
	add_child(sweep_cut)
	_lobby_game = game
	room.game = game
	room.name = "Room"
	add_child(room)
	room.assigned.connect(_assigned)
	room.lost.connect(_disconnected)
	room.started.connect(_start)
	room.rematch.connect(_start.bind(true))
	room.reselect.connect(_reselect)
	room.sweep_ready.connect(begin_sweep)
	room.effect.connect(_effect)
	room.roster_changed.connect(_apply_fighters)
	room.hex_state_updated.connect(_on_hex_state_updated)
	room.arena_switched.connect(_on_arena_switched)
	room.nickname = nickname
	game.effect.connect(_local_effect)
	for node in [audio, impact, ink, smoke, guide, telegraph, ice_projection, vortex_view]:
		add_child(node)
	ice_projection.clear()
	for i in Game.COUNT:
		var view := Face.new()
		add_child(view)
		view.setup(i)
		avatars.append(view)
		var focus := IceFocus.new()
		ice_foci.append(focus)
		add_child(focus)
		var held := BombView.new()
		add_child(held)
		held_bombs.append(held)
		var ice := Ice.new()
		add_child(ice)
		ices.append(ice)
		var streak := ExitTrail.new()
		add_child(streak)
		exits.append(streak)
		shadows.append(_disc(0.66, Color(0.065, 0.116, 0.17, 0.32), false))
		var charge := ChargeView.new()
		view.rig.add_child(charge)
		view.uses_charge_view = true
		charges.append(charge)
		bomb_gestures.append(BombGesture.new())
		var tool := HammerView.new()
		add_child(tool)
		hammers.append(tool)
	for i in Game.DROP_COUNT:
		var item := Pickup.new()
		add_child(item)
		goodies.append(item)
		var icon := BombView.new()
		add_child(icon)
		projectiles.append(icon)
		var warning := MeshInstance3D.new()
		warning.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(warning)
		hazards.append(warning)
	focus_ring = _disc(0.79, Color(1, 0.97, 0.61, 0.82), true)
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(ice_frame)
	layer.add_child(hit_frame)
	ui.root = self
	layer.add_child(ui)
	if is_web:
		_browser_keys = JavaScriptBridge.get_interface("islandKeys")
		_name_font.attach(ui.font)
		_name_font.include_text(nickname)
		ui.nickname.text_changed.connect(_name_font.include_text)


func _first_frame() -> void:
	print("EmojiRumble | first frame rendered")


func _preview_island() -> void:
	# Draw the baked opening view behind the animated hero in the same 3D pass.
	# A background CanvasLayer can disappear in WebGL's compatibility renderer.
	var stage_photo := QuadMesh.new()
	const DEPTH := 24.
	var height := 2. * DEPTH * tan(deg_to_rad(camera.fov) * .5)
	stage_photo.size = Vector2(height * 16. / 9., height)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_texture = preload("res://assets/preview.webp")
	stage_photo.material = paint
	_backdrop = MeshInstance3D.new()
	_backdrop.mesh = stage_photo
	_backdrop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_backdrop.position = Vector3.FORWARD * DEPTH
	camera.add_child(_backdrop)
	for node in stage.get_children():
		if node is GeometryInstance3D and node.visible:
			_deferred_geometry.append(node)
			node.hide()


func _show_island() -> void:
	if _backdrop == null:
		return
	for mesh in _deferred_geometry:
		mesh.show()
	_deferred_geometry.clear()
	_backdrop.queue_free()
	_backdrop = null


func _disc(radius: float, color: Color, hollow: bool) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = 2 if hollow else 0
	mat.no_depth_test = false
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(mat)
	for i in 48:
		var a := TAU * float(i) / 48.0
		var b := TAU * float(i + 1) / 48.0
		var v := Vector3(cos(a), 0, sin(a)) * radius
		var w := Vector3(cos(b), 0, sin(b)) * radius
		if hollow:
			for point in [v, w, v * 0.915, w, w * 0.915, v * 0.915]:
				st.add_vertex(point)
		else:
			for point in [v, w, Vector3.ZERO]:
				st.add_vertex(point)
	instance.mesh = st.commit()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance


# Replay & host public contract.
func ground_node(node: Node3D, p: Vector3, lift: float) -> void:
	WorldSync.ground_node(node, p, lift)

func sync_camera_now() -> void:
	camera_rig.update(self, 0.0)

func clear_extra_clouds() -> void:
	world_sync.clear_extra_clouds()

func replay_hide_nodes() -> Array:
	return avatars + shadows + hammers + held_bombs + ices + exits + hazards + projectiles + world_sync.extra_cloud_nodes() + [poison, impact, ink, smoke, hit_frame, guide, telegraph, focus_ring]

func clear_launch_handoffs() -> void:
	world_sync.clear_launch_handoffs()

func set_reaction_handoff(id: int, r_age: float, kind: int, remaining: float) -> void:
	world_sync.set_reaction_handoff(id, r_age, kind, remaining)

func register_launch_handoff(id: int, pos: Vector3, axis: Vector3, kind: int) -> void:
	world_sync.register_launch_handoff(self, id, pos, axis, kind)

func get_camera_follow_pos() -> Vector3:
	return camera_rig.last_follow_pos()

func view_forward() -> Vector3:
	return camera_rig.view_forward()

func crosshair_axis() -> Vector3:
	return camera_rig.crosshair_axis(self)

func throw_distance() -> float:
	return camera_rig.throw_distance()

func sight_pixel() -> Vector2:
	return PanelUI.C


func is_hex_overlay_open() -> bool:
	return page == "game" and room.is_hextech() and room.hex_stage in [HexTournament.Stage.DRAFT, HexTournament.Stage.ROUND_BANNER]


func is_spectating() -> bool:
	return page == "game" and room.is_client_spectating(me)


func view_slot() -> int:
	if not is_spectating():
		return me
	if spectate_slot >= 0 and spectate_slot < game.players.size() and game.players[spectate_slot].active:
		return spectate_slot
	for f in game.players:
		if f.active:
			spectate_slot = f.id
			return spectate_slot
	return me


func cycle_spectate(delta: int = 1) -> void:
	if not is_spectating():
		return
	var candidates: Array[int] = []
	for f in game.players:
		if f.active:
			candidates.append(f.id)
	if candidates.size() <= 1:
		return
	var cur := candidates.find(view_slot())
	var next_idx := posmod((0 if cur < 0 else cur) + delta, candidates.size())
	spectate_slot = candidates[next_idx]
	camera_rig.mark_reset_orbit()
	camera_rig.recenter(game.players[spectate_slot].p)


func ensure_bomb_pool(needed: int) -> void:
	while projectiles.size() < needed:
		var icon := BombView.new()
		icon.visible = false
		add_child(icon)
		projectiles.append(icon)
		var warning := MeshInstance3D.new()
		warning.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		warning.visible = false
		add_child(warning)
		hazards.append(warning)


func _prepare_arena_presentation() -> void:
	if room.mode != Room.GUEST:
		game = room.active_game_for(me)
	_clear_combat()
	camera_rig.reset_round()
	world_sync.reset_round()
	fx_dispatch.reset_round()
	impact.clear_all()
	ink.clear_all()
	ui.clear_transient()
	_count = 2
	_was_dead = false
	for i in Game.COUNT:
		avatars[i].scale = Vector3.ONE
		avatars[i].rotation = Vector3.ZERO
		if i < game.players.size():
			avatars[i].setup(game.players[i].skin)
			impact.skins[i] = game.players[i].skin
			avatars[i].position = game.players[i].p
	for g in goodies:
		g.visible = false
	for node in projectiles + hazards:
		node.visible = false
	var target := view_slot()
	if target >= 0 and target < game.players.size():
		camera_rig.recenter(game.players[target].p)
	world_sync.update(self, 0.0)
	camera_rig.update(self, 0.0)


func _on_hex_state_updated() -> void:
	if not room.is_hextech() or page != "game":
		return
	var stage := room.hex_stage
	var changed := stage != _last_hex_stage
	_last_hex_stage = stage
	if stage in [HexTournament.Stage.DRAFT, HexTournament.Stage.ROUND_BANNER]:
		spectate_slot = -1
		input_ctrl.keys = 0
		input_ctrl.cancel_preview(self)
		input_ctrl.ranking_open = false
		set_mouse_capture(false)
		for i in Game.COUNT:
			avatars[i].visible = false
			shadows[i].visible = false
			hammers[i].visible = false
			held_bombs[i].visible = false
			ices[i].clear_all()
			exits[i].visible = false
		for node in goodies + projectiles + hazards:
			node.visible = false
		focus_ring.visible = false
		guide.visible = false
		telegraph.visible = false
		if changed:
			world_sync.reset_items(self)
			vortex_view.reset()
			audio.play_cue("pickup" if stage == HexTournament.Stage.DRAFT else "go", 0.72)
	elif stage == HexTournament.Stage.FIGHT:
		if room.mode != Room.GUEST:
			game = room.active_game_for(me)
		if changed:
			spectate_slot = -1
			_prepare_arena_presentation()
			_waiting_peer_frame = room.updates if room.mode == Room.GUEST else -1
			if popup == "":
				if is_web:
					activate("pause")
				else:
					set_mouse_capture(true)
	elif stage == HexTournament.Stage.FINISHED:
		if room.mode != Room.GUEST:
			game = room.active_game_for(me)


func _on_arena_switched(_new_arena: int, spectating: bool) -> void:
	if not room.is_hextech() or page != "game":
		return
	spectate_slot = -1
	_prepare_arena_presentation()
	if spectating:
		var target := view_slot()
		camera_rig.recenter(game.players[target].p)
		audio.play_cue("click", 0.8)


func _showcase_draft_camera(dt: float) -> void:
	var angle := t * 0.14
	camera.position = Vector3(sin(angle) * 23.0, 13.5, cos(angle) * 23.0)
	camera.look_at(Vector3(0.0, 1.5, 0.0))
	camera.fov = 42.0
	camera.h_offset = 0.0
	camera.v_offset = 0.0
	stage.reveal_player()
	for i in forts.BLOCKS.size():
		forts.set_obscured(i, false, dt, true)


func _clear_combat() -> void:
	kick_slot = -1
	_kick_token = 0
	_kick_round = -1
	input_ctrl.reset_combat(self)
	camera_rig.reset_combat()
	world_sync.reset_combat(self)
	fx_dispatch.reset_combat()
	victory.reset()
	sweep_cut.stop()
	finale = 0.0
	winner_seen = false


func _home() -> void:
	if _lobby_game != null:
		game = _lobby_game
		room.game = _lobby_game
	if room.mode != Room.SINGLE and not room.connecting:
		me = room.preferred
	elif _solo_skin >= 0:
		me = _solo_skin
	_solo_skin = -1
	spectate_slot = -1
	_last_hex_stage = HexTournament.Stage.IDLE
	game_mode = _home_mode
	player_count = _home_count
	if game_mode == Game.Mode.HEXTECH and not (player_count in [4, 6]):
		player_count = 6 if player_count >= 5 else 4
		_home_count = player_count
	game.player_count = player_count
	room.close()
	room.game_mode = game_mode
	_clear_combat()
	forts.visible = false
	stage.reveal_player()
	guide.visible = false
	telegraph.visible = false
	world_sync.knockouts.clear()
	camera.h_offset = 0.0
	camera.v_offset = 0.0
	game.active = false
	page = "home"
	popup = ""
	set_mouse_capture(false)
	status = ""
	fx_dispatch.notice_time = 0.0
	input_ctrl.keys = 0
	camera_rig.kick = 0.0
	impact.clear_all()
	ink.clear_all()
	ui.clear_transient()
	for node in goodies + projectiles + held_bombs + hazards + hammers:
		node.visible = false
	camera.position = Vector3(0, 5.25, 9.95)
	camera.look_at(Vector3(0, 1.37, 0.0))
	camera.fov = 37.0
	_select(me)


func _solo_roster(skin: int) -> void:
	var hero_total := Game.hero_count()
	_solo_skin = posmod(skin, hero_total)
	game.set_skin(0, _solo_skin)
	var next_bot := 0
	for i in range(1, Game.COUNT):
		if next_bot == _solo_skin:
			next_bot = (next_bot + 1) % hero_total
		game.set_skin(i, next_bot)
		next_bot = (next_bot + 1) % hero_total
	_apply_fighters()


func _select_screen() -> void:
	var initial := _solo_skin if _solo_skin >= 0 else me
	page = "select"
	popup = ""
	me = 0
	game.player_count = player_count
	game.reset(me)
	game.active = false
	_solo_roster(initial)
	_hide_preview()


func _hide_preview() -> void:
	for i in Game.COUNT:
		avatars[i].visible = false
		shadows[i].visible = false


func _step_skin(delta: int) -> void:
	var total := Game.hero_count()
	if page == "select":
		_solo_roster(_solo_skin + delta)
	elif page == "lobby":
		room.select_fighter(posmod(room.preferred + delta, total), nickname)
	else:
		_select(me + delta)


func _select(hero_id: int) -> void:
	me = posmod(hero_id, Game.hero_count())
	_home_pop = 0.32
	for j in avatars.size():
		avatars[j].visible = j == 0
		shadows[j].visible = j == 0
		avatars[j].rotation = Vector3.ZERO
	avatars[0].setup(me)
	avatars[0].set_invulnerability(0.0, 0.0, 0.0)
	impact.skins[0] = me
	focus_ring.visible = false
	_showcase(0.0)


func _showcase(dt: float) -> void:
	var p := Vector3(2.22, 0, 0.83)
	p.y = Game.level(p)
	_home_pop = maxf(0.0, _home_pop - dt)
	var jump := sin(_home_pop / 0.32 * PI)
	# Leave room above the raised snowflake and below the heart as it
	# reaches toward the lens. Keep each hero at one scale across clips.
	var large_prop := me in [Game.HeroRegistry.Id.ICE, Game.HeroRegistry.Id.CHARM]
	var s := (1.41 if large_prop else 1.51) + .05 * jump
	var a := avatars[0]
	a.position = p + Vector3.UP * (jump * 0.42 + 0.08)
	a.scale = Vector3.ONE * s
	var show_pose := PoseInput.new()
	show_pose.delta = dt
	show_pose.facing = Vector3(-0.29 + 0.08 * sin(t * 1.6), 0, 1.)
	show_pose.showcase = true
	a.apply_pose(show_pose)
	ground_node(shadows[0], p, 0.068)
	shadows[0].scale = Vector3.ONE * (s - jump * 0.2)


func _lobby() -> void:
	page = "lobby"
	popup = ""
	player_count = game.player_count
	game.reset(me)
	game.active = false
	room.apply_roster()
	_hide_preview()
	local_ip = "" if room.online else Room.addresses()
	status = ""
	ui.update_field()
	if _backdrop:
		RenderingServer.frame_post_draw.connect(_show_island, CONNECT_ONE_SHOT | CONNECT_DEFERRED)


func _apply_fighters() -> void:
	if page == "lobby" and popup == "":
		status = ""
	elif popup == "kick" and (room.round_id != _kick_round or room.kick_token(kick_slot) != _kick_token):
		_close_kick()
		status = "玩家已离开，已取消踢出"
		ui.update_field()
	player_count = game.player_count
	for f in game.players:
		avatars[f.id].setup(f.skin)
		impact.skins[f.id] = f.skin
	if is_web:
		_name_font.include_text("".join(room.names))


func _base_name(slot: int) -> String:
	var src: Game = _lobby_game if _lobby_game != null else game
	var human := src.players[slot].human if room.mode == Room.SINGLE else bool(room._human_mask & (1 << slot))
	var skin: int = src.players[slot].skin if room.mode == Room.SINGLE else room.skins[slot]
	if human:
		var label := nickname if room.mode == Room.SINGLE else room.names[slot]
		if not label.is_empty():
			return label
	return Visuals.hero_name(skin)


func player_name(slot: int) -> String:
	var src: Game = _lobby_game if _lobby_game != null else game
	if slot < 0 or slot >= src.players.size():
		return ""
	var label := _base_name(slot)
	for i in player_count:
		if i != slot and _base_name(i) == label:
			return label + " #" + str(slot + 1)
	return label


func _rename() -> void:
	var label := Room.clean_name(ui.nickname.text)
	if label.is_empty():
		status = "请先输入昵称，或随机取名"
		return
	ui.nickname.text = label
	popup = ""
	if label != nickname:
		nickname = label
		room.nickname = nickname
		if is_web:
			_name_font.include_text(nickname)
		var cfg := ConfigFile.new()
		cfg.load(settings_path)
		cfg.set_value("player", "nickname", nickname)
		if cfg.save(settings_path) != OK:
			push_warning("Nickname is available for this session only")
		if page == "lobby":
			room.select_fighter(room.preferred, nickname)


func _assigned(slot: int) -> void:
	me = slot
	game_mode = room.game_mode
	_lobby()
	ui.update_field()


func _disconnected(why: String) -> void:
	_home()
	popup = "online" if room.lost_online else "lan"
	status = why
	ui.update_field()


func _start(auto_rematch: bool = false) -> void:
	if _lobby_game != null:
		game = _lobby_game
		room.game = _lobby_game
	_show_island()
	_clear_combat()
	spectate_slot = -1
	_last_hex_stage = HexTournament.Stage.IDLE
	page = "game"
	popup = ""
	ui.update_field()
	forts.visible = true
	camera_rig.reset_round()
	world_sync.reset_round()
	fx_dispatch.reset_round()
	finale = 0.0
	ink.local_id = me
	impact.local_id = me
	game.player_count = player_count
	game.ruleset = Game.Ruleset.hextech_round(1) if game_mode == Game.Mode.HEXTECH else Game.Ruleset.classic()
	game.reset(me)
	if room.mode == Room.SINGLE and _solo_skin >= 0:
		_solo_roster(_solo_skin)
	input_ctrl.keys = 0
	_count = 2
	_net_frame = 0
	ui.clear_transient()
	impact.clear_all()
	ink.clear_all()
	if room.mode == Room.SINGLE and game_mode == Game.Mode.HEXTECH:
		var solo_skins := PackedByteArray()
		for i in Game.COUNT:
			solo_skins.append(game.players[i].skin)
		room.start_hextech_solo(me, solo_skins)
		_on_hex_state_updated()
		return
	room.begin()
	if room.is_hextech():
		_on_hex_state_updated()
		return
	for i in Game.COUNT:
		avatars[i].scale = Vector3.ONE
		avatars[i].rotation = Vector3.ZERO
		avatars[i].position = game.players[i].p
	for g in goodies:
		g.visible = false
	_was_dead = false
	_waiting_peer_frame = room.updates if room.mode == Room.GUEST else -1
	camera_rig.recenter(game.players[me].p)
	if is_web and (room.mode == Room.GUEST or auto_rematch):
		activate("pause")
	else:
		set_mouse_capture(true)
	world_sync.update(self, 0.0)
	camera_rig.update(self, 0.0)


func finish_match() -> void:
	guide.visible = false
	page = "over"
	popup = ""
	set_mouse_capture(false)
	input_ctrl.keys = 0
	audio.play_cue("win" if me == game.winner else "lose")


func in_results() -> bool:
	return page == "over" or (page == "game" and victory.winner >= 0)


func _reselect() -> void:
	if _lobby_game != null:
		game = _lobby_game
		room.game = _lobby_game
	spectate_slot = -1
	_last_hex_stage = HexTournament.Stage.IDLE
	_clear_combat()
	ui.clear_transient()
	if room.mode == Room.SINGLE:
		_select_screen()
	else:
		game_mode = room.game_mode
		_lobby()
	set_mouse_capture(false)


func set_mouse_capture(capture: bool) -> void:
	camera_rig.reset_look()
	if not capture:
		input_ctrl.ranking_open = false
		input_ctrl.clear_ledge_input()
		input_ctrl.cancel_preview(self)
		controls.held.clear()
	if is_automated:
		return
	if _browser_keys:
		_browser_keys.setCombat(page == "game", page == "game" and capture)
	if is_web and capture:
		_lock_deadline = Time.get_ticks_msec() + 700
	Input.use_accumulated_input = not capture
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if capture else Input.MOUSE_MODE_VISIBLE


func _input(event: InputEvent) -> void:
	if not _loaded:
		return
	input_ctrl.handle_input(self, event)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		input_ctrl.clear_focus_state()
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and _loaded and page == "game" and victory.winner < 0 and popup == "" and not is_automated:
		activate("pause")


func _close_kick() -> void:
	popup = ""
	kick_slot = -1
	_kick_token = 0
	_kick_round = -1


func activate(action: String) -> void:
	status = ""
	if action != "mute":
		audio.play_cue("click", 0.65)
	match action:
		"prev":
			_step_skin(-1)
		"next":
			_step_skin(1)
		"hero_up", "hero_down":
			_step_skin(-3 if action == "hero_up" else 3)
		"setup":
			if page == "select":
				_home()
				popup = "solo"
		"solo":
			popup = "solo"
		"select":
			_select_screen()
		"confirm_kick":
			if page != "lobby" or popup != "kick":
				return
			var slot := kick_slot
			var token := _kick_token
			var same_round := _kick_round == room.round_id
			_close_kick()
			if not same_round or not room.kick(slot, token):
				status = "座位已变动，请重新选择玩家"
		"ready":
			if page == "lobby":
				room.set_ready(not room.is_ready(me))
		"reselect":
			if in_results():
				room.vote(true)
		"play", "start":
			if in_results():
				if room.mode == Room.SINGLE:
					_start()
				else:
					room.vote(false)
			elif room.online:
				if page == "lobby":
					room.request_start()
			elif room.can_start():
				_start()
		"nickname":
			popup = "nickname"
		"save_nickname", "rename":
			_rename()
		"online", "lan", "help", "pause", "settings", "bindings", "reset_bindings":
			popup = action
			input_ctrl.keys = 0
			if action == "pause" and page == "game":
				if room.mode == Room.GUEST:
					room.send_controls(Vector3.ZERO, Game.CANCEL, view_forward(), throw_distance())
				else:
					Game.cancel_inputs(game.players[me])
		"cancel":
			popup = "online" if room.online else "lan"
			room.close()
		"online_host", "online_join":
			var host := action == "online_host"
			var result := room.host_online(me, game_mode) if host else room.join_online(ui.code.text.strip_edges(), me)
			if result == OK:
				popup = "connecting"
				status = "正在创建好友房间…" if host else "正在加入好友房间…"
			elif result == ERR_INVALID_PARAMETER and not host:
				status = "请输入 6 位数字房间号"
			else:
				status = "连接房间服务失败，请检查网络"
		"copy_code":
			if room.online and room.code != "":
				DisplayServer.clipboard_set(room.code)
				status = "房间号已复制，发给好友即可加入"
		"host":
			if room.host(me, "*", game_mode) == OK:
				me = room.seats[1]
				_lobby()
			else:
				status = "无法创建房间，端口可能已占用"
		"join":
			var ip: String = ui.ip.text.strip_edges()
			if room.join(ip, me) == OK:
				popup = "connecting"
			else:
				status = "请输入有效的房主 IP 地址"
		"clear_binding":
			input_ctrl.propose_binding(self, 0)
		"confirm_swap":
			if popup == "swap_binding" and controls.assign(input_ctrl.binding_action, input_ctrl.binding_slot, input_ctrl.binding_candidate):
				input_ctrl.save_bindings(self)
		"confirm_reset":
			if popup == "reset_bindings":
				controls.reset()
				input_ctrl.save_bindings(self)
		"augment:reroll":
			game.reroll_augment(me)
		"back":
			match popup:
				"kick":
					_close_kick()
				"capture", "reset_bindings", "swap_binding":
					popup = "bindings"
				"bindings":
					popup = "pause" if page == "game" else "settings"
				_:
					if popup != "nickname" or not nickname.is_empty():
						popup = "pause" if popup in ["help", "leave_room"] and page == "game" else ""
		"leave_room":
			if room.mode != Room.SINGLE and room.voter_count() > 1:
				popup = "leave_room"
			else:
				_home()
		"home":
			_home()
		"mute":
			audio.muted = not audio.muted
			if not audio.muted:
				audio.play_cue("click")
		"screen":
			if _browser_keys:
				_browser_keys.toggleFullscreen()
				return
			var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
		"quit":
			get_tree().quit()
		_:
			_activate_parameterized(action)
	ui.update_field()
	var draft_open := is_hex_overlay_open() or (page == "game" and game.phase == Game.MatchPhase.Phase.AUGMENT_DRAFT)
	set_mouse_capture(page == "game" and victory.winner < 0 and popup == "" and not draft_open)


func _activate_parameterized(action: String) -> void:
	if popup in ["settings", "pause"] and action.get_slice(":", 0) in ["grab_mode", "ledge_mode"]:
		var value := action.get_slice(":", 1)
		if not value.is_valid_int():
			return
		var mode := value.to_int()
		if action.begins_with("grab_mode:") and mode in LocalControls.GrabMode.values():
			controls.grab_mode = mode
		elif action.begins_with("ledge_mode:") and mode in LocalControls.LedgeMode.values():
			controls.ledge_mode = mode
		else:
			return
		if controls.save_to(settings_path) != OK:
			status = "无法写入设置，改动仅本次有效"
	elif action.begins_with("kick:") and page == "lobby" and popup == "":
		var slot := action.get_slice(":", 1).to_int()
		var token := action.get_slice(":", 2).to_int()
		if token <= 0 or room.kick_token(slot) != token:
			return
		kick_slot = slot
		_kick_token = token
		_kick_round = room.round_id
		popup = "kick"
	elif action.begins_with("bind:") and popup == "bindings":
		input_ctrl.binding_action = action.get_slice(":", 1)
		input_ctrl.binding_slot = action.get_slice(":", 2).to_int()
		input_ctrl.binding_candidate = 0
		popup = "capture"
	elif action.begins_with("mode:") and page == "home" and popup in ["solo", "online", "lan"]:
		var next_mode := clampi(action.get_slice(":", 1).to_int(), 0, Game.Mode.HEXTECH)
		_home_mode = next_mode
		game_mode = next_mode
		room.game_mode = next_mode
		if next_mode == Game.Mode.HEXTECH and not (player_count in [4, 6]):
			_home_count = 6 if player_count >= 5 else 4
			player_count = _home_count
			game.player_count = player_count
	elif action.begins_with("count:") and page == "home" and popup in ["solo", "online", "lan"]:
		var picked_n := clampi(action.get_slice(":", 1).to_int(), 2, Game.COUNT)
		if game_mode == Game.Mode.HEXTECH and not (picked_n in [4, 6]):
			return
		_home_count = picked_n
		player_count = _home_count
		game.player_count = player_count
	elif action.begins_with("skin"):
		var skin := int(action.trim_prefix("skin:").trim_prefix("skin"))
		if page == "lobby":
			room.select_fighter(skin, nickname)
			_home_pop = 0.32
		elif page == "select":
			_solo_roster(skin)
		elif page == "home":
			_select(skin)
	elif action.begins_with("augment:pick:"):
		var aug_id := action.trim_prefix("augment:pick:").to_int()
		if room.is_hextech():
			room.submit_draft_pick(aug_id)
		else:
			game.pick_augment(me, aug_id)


func _send_guest_input(dir: Vector3) -> void:
	var caster := game.players[me]
	if game.countdown <= 0. and popup == "" and game.winner < 0:
		world_sync.remember_guest_input(caster, dir, input_ctrl.keys)
	else:
		world_sync.clear_guest_motion()
	var buttons := input_ctrl.movement_buttons(controls)
	var releasing_ice := (buttons & Game.SKILL_UP) != 0 and caster.skin == 3 and caster.cast_pending
	if releasing_ice and camera_rig.ice_draw_clock >= 0.:
		room.send_controls(dir, buttons, camera_rig.ice_draw_axis, throw_distance(), camera_rig.ice_draw_clock)
		camera_rig.clear_ice_draw()
	else:
		room.send_controls(dir, buttons, Game.skill_axis(caster) if releasing_ice else crosshair_axis(), throw_distance())


func _physics_process(dt: float) -> void:
	if room.is_hextech() and page in ["game", "over"]:
		_physics_process_hextech(dt)
		return
	if page in ["game", "over"] and game.winner >= 0:
		room.advance_vote(dt)
		if not game.active or game.winner < 0:
			return
		if page == "over" and room.mode == Room.HOST:
			if Engine.get_physics_frames() % 12 == 0:
				room.broadcast()
			return
	if page != "game" or (room.mode == Room.SINGLE and popup != ""):
		return
	if finale > SweepCut.BANNER or _waiting_for_sweep():
		if room.mode != Room.GUEST:
			game.sweep_left = finale
			_net_frame += 1
			if _net_frame % 2 == 0:
				room.broadcast()
		return
	if _waiting_peer_frame >= 0:
		if room.updates <= _waiting_peer_frame:
			return
		_waiting_peer_frame = -1
		camera_rig.mark_reset_orbit()
		camera_rig.recenter(game.players[me].p)
	var alive := game.players[me].dead <= 0.
	if alive and _was_dead:
		camera_rig.recenter(game.players[me].p)
		camera_rig.mark_reset_orbit()
	_was_dead = not alive
	input_ctrl.process_skill_input(self, game.players[me])
	input_ctrl.commit_point(self)
	var dir := input_ctrl.build_move_and_turn(self, dt)
	if room.mode == Room.GUEST:
		_send_guest_input(dir)
	else:
		game.control(me, dir, input_ctrl.movement_buttons(controls), crosshair_axis(), throw_distance())
		game.tick(dt)
		_net_frame += 1
		if _net_frame % 2 == 0 or game.winner >= 0:
			room.broadcast()
	input_ctrl.keys = 0
	var count := ceili(game.countdown)
	if count < _count:
		audio.play_cue("go" if count == 0 else "click")
		_count = count
	if game.winner >= 0 and fx_dispatch.announcement_points < game.ruleset.target_score:
		fx_dispatch.announce(self, game.winner, game.ruleset.target_score)
	if game.winner >= 0 and victory.elapsed >= Victory.DURATION:
		finish_match()


func _physics_process_hextech(dt: float) -> void:
	if room.mode == Room.GUEST:
		room.advance_hex_clock(dt)
		if room.hex_stage == HexTournament.Stage.FINISHED:
			room.advance_vote(dt)
			if not game.active or game.winner < 0:
				return
			if page == "over":
				return
		if page != "game":
			return
		if room.hex_stage in [HexTournament.Stage.DRAFT, HexTournament.Stage.ROUND_BANNER]:
			input_ctrl.keys = 0
			return
		if finale > SweepCut.BANNER or _waiting_for_sweep():
			return
		if _waiting_peer_frame >= 0:
			if room.updates <= _waiting_peer_frame:
				return
			_waiting_peer_frame = -1
			camera_rig.mark_reset_orbit()
			camera_rig.recenter(game.players[view_slot()].p)
		if is_spectating():
			input_ctrl.keys = 0
			world_sync.clear_guest_motion()
			return
		var alive := game.players[me].dead <= 0.
		if alive and _was_dead:
			camera_rig.recenter(game.players[me].p)
			camera_rig.mark_reset_orbit()
		_was_dead = not alive
		input_ctrl.process_skill_input(self, game.players[me])
		input_ctrl.commit_point(self)
		var dir := input_ctrl.build_move_and_turn(self, dt)
		_send_guest_input(dir)
		input_ctrl.keys = 0
		var count := ceili(game.countdown)
		if count < _count:
			audio.play_cue("go" if count == 0 else "click")
			_count = count
		if room.hex_stage == HexTournament.Stage.FINISHED and game.winner >= 0:
			if fx_dispatch.announcement_points < game.ruleset.target_score:
				fx_dispatch.announce(self, game.winner, game.ruleset.target_score)
			if victory.elapsed >= Victory.DURATION:
				finish_match()
		return

	# Authoritative Hextech path (Solo or LAN Host)
	if room.mode == Room.SINGLE and popup != "" and page == "game":
		return
	if room.hex_stage == HexTournament.Stage.FINISHED:
		game = room.active_game_for(me)
		if finale > SweepCut.BANNER:
			game.sweep_left = finale
			_net_frame += 1
			if _net_frame % 2 == 0:
				room.broadcast()
			return
		room.step_hextech(dt, false)
		if page == "game" and game.winner >= 0:
			if fx_dispatch.announcement_points < game.ruleset.target_score:
				fx_dispatch.announce(self, game.winner, game.ruleset.target_score)
			if victory.elapsed >= Victory.DURATION:
				finish_match()
		return
	if page != "game":
		return
	if room.hex_stage in [HexTournament.Stage.DRAFT, HexTournament.Stage.ROUND_BANNER]:
		input_ctrl.keys = 0
		room.step_hextech(dt, false)
		return
	if finale > SweepCut.BANNER:
		game.sweep_left = finale
		_net_frame += 1
		if _net_frame % 2 == 0:
			room.broadcast()
		return
	game = room.active_game_for(me)
	if not is_spectating():
		var alive := game.players[me].dead <= 0.
		if alive and _was_dead:
			camera_rig.recenter(game.players[me].p)
			camera_rig.mark_reset_orbit()
		_was_dead = not alive
		input_ctrl.process_skill_input(self, game.players[me])
		input_ctrl.commit_point(self)
		var dir := input_ctrl.build_move_and_turn(self, dt)
		room.tournament.control(me, dir, input_ctrl.movement_buttons(controls), crosshair_axis(), throw_distance())
	input_ctrl.keys = 0
	room.step_hextech(dt, false)
	if room.hex_stage in [HexTournament.Stage.FIGHT, HexTournament.Stage.FINISHED]:
		game = room.active_game_for(me)
		var count := ceili(game.countdown)
		if count < _count:
			audio.play_cue("go" if count == 0 else "click")
			_count = count
		if room.hex_stage == HexTournament.Stage.FINISHED and game.winner >= 0:
			if fx_dispatch.announcement_points < game.ruleset.target_score:
				fx_dispatch.announce(self, game.winner, game.ruleset.target_score)
			if victory.elapsed >= Victory.DURATION:
				finish_match()


func begin_sweep(remaining: float) -> void:
	if game.sweep == null or victory.winner >= 0:
		return
	for focus in ice_foci:
		focus.reset()
	finale_owner = game.sweep.caster
	input_ctrl.update_preview(self, game.players[me], Vector3.ZERO)
	ice_frame.reset()
	ice_projection.clear()
	finale = remaining
	world_sync.clear_guest_motion()
	camera_rig.on_sweep_begin()


func _waiting_for_sweep() -> bool:
	return room.mode == Room.GUEST and game.sweep_left > 0. and game.sweep == null


func _can_show_sweep() -> bool:
	var viewer := game.players[me]
	if not game.visible_to(viewer, game.sweep.origin):
		return false
	for hit in game.sweep.hits:
		if not game.visible_to(viewer, hit.at):
			return false
	return true


func _process(dt: float) -> void:
	t += dt
	camera_rig.tick_pending_look(self, dt)
	if is_web and page == "game" and not input_ctrl.choosing_storm and not is_hex_overlay_open() and victory.winner < 0 and popup == "" and Time.get_ticks_msec() > _lock_deadline:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			activate("pause")
	fx_dispatch.tick_notice(dt)
	var frozen := page == "game" and popup != "" and room.mode == Room.SINGLE
	impact.process_mode = Node.PROCESS_MODE_DISABLED if frozen else Node.PROCESS_MODE_INHERIT
	if page == "home":
		_showcase(dt)
	elif page == "game" and is_hex_overlay_open():
		if not frozen:
			_showcase_draft_camera(dt)
	elif page in ["game", "over"] and not frozen:
		_tick_match_presentation(dt)
	ui.queue_redraw()


func _tick_match_presentation(dt: float) -> void:
	if game.winner >= 0 and game.ruleset.victory_replay_enabled and not winner_seen:
		winner_seen = true
		input_ctrl.choosing_storm = false
		vortex_view.reset()
		for focus in ice_foci:
			focus.reset()
		ice_frame.reset()
	if _waiting_for_sweep():
		sweep_cut.stop()
		return
	finale = SweepCut.advance(finale, dt, game.active_count() - 1)
	if room.mode != Room.GUEST:
		game.sweep_left = finale
	if finale > SweepCut.BANNER and game.sweep != null and _can_show_sweep():
		vortex_view.reset()
		if sweep_cut.play(self, finale, dt):
			audio.play_cue("shock", .64)
		pose_sampled.emit(dt)
		return
	if sweep_cut.age >= 0.:
		sweep_cut.resume(self)
		sweep_cut.stop()
	var showing_victory := game.winner >= 0 and game.ruleset.victory_replay_enabled and finale <= 0.
	if showing_victory:
		if victory.winner < 0:
			world_sync.reset_items(self)
			for actor in avatars:
				actor.set_stealth(false)
				actor.set_rig_visible(true)
				actor.set_aim_fade(0.0)
				actor.set_foreground_fade(0.0)
			input_ctrl.keys = 0
			popup = ""
			ui.clear_transient()
			set_mouse_capture(false)
		victory.play(self, dt)
	else:
		world_sync.update(self, dt)
		camera_rig.update(self, dt)
	fx_dispatch.tick_reports(dt, showing_victory, victory.elapsed, game.ruleset.target_score)
	pose_sampled.emit(dt)
	hit_frame.advance(dt, camera)
	ink.advance(dt, camera)
	smoke.advance(dt, camera)


func _local_effect(cue: int, at: Vector3, who: int, value: int, victim: int) -> void:
	room.send_effect(cue, at, who, value, victim)
	_effect(cue, at, who, value, victim)


func _effect(cue: int, at: Vector3, who: int, value: int, victim: int) -> void:
	fx_dispatch.dispatch(self, cue, at, who, value, victim)

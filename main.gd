extends Node3D

## Lets replay cameras compose the shot before view-aligned effects are drawn.
signal pose_sampled(dt: float)

const Land = preload("res://island.gd")
const Game = preload("res://match.gd")
const Face = preload("res://fighter_view.gd")
const BombView = preload("res://bomb_view.gd")
const Victory = preload("res://victory_director.gd")
const SweepCut = preload("res://sweep_cut.gd")
const SWEEP_DURATION := Game.SWEEP_DURATION
const Pickup = preload("res://pickup_view.gd")
const Room = preload("res://room.gd")
const GuestMotion = preload("res://guest_motion.gd")
const NameFont = preload("res://name_font.gd")
const PanelUI = preload("res://interface.gd")
const LocalControls = preload("res://local_controls.gd")
const Audio = preload("res://sfx.gd")
const Sparks = preload("res://impact.gd")
const InkTrail = preload("res://ink_trail.gd")
const Momentum = preload("res://momentum.gd")
const ImpactFrame = preload("res://impact_frame.gd")
const Guide = preload("res://aim_guide.gd")
const Telegraph = preload("res://telegraph.gd")
const Poison = preload("res://poison_view.gd")
const Ice = preload("res://ice_view.gd")
const ExitTrail = preload("res://exit_trail.gd")
const Forts = preload("res://forts.gd")
const Cover = preload("res://cover.gd")
const NAMES := ["大笑", "小恶魔", "暴脾气", "冰冰", "晕乎乎", "心动"]
const ITEM_NAMES := ["炸弹", "闪电", "红心", "重锤"]
const ITEM_TEXT := ["炸弹投出！", "下次命中附加麻痹", "降低击飞百分比", "重锤出击"]
const CUES := ["hit", "punch", "jump", "dash", "pickup", "boom", "out", "spawn", "hit", "pickup", "jump","boom",
	"click","block","parry","throw","slam","reflect","dash","windup","","pierce","lift","throw","crack","toxin","frost","milestone"]

var game := Game.new()
var room := Room.new()
var audio := Audio.new()
var impact := Sparks.new()
var ink := InkTrail.new()
var smoke := Momentum.new()
var hit_frame := ImpactFrame.new()
var _air_time := PackedFloat32Array()
var _launch_view := 0.0
var guide := Guide.new()
var telegraph := Telegraph.new()
var ui := PanelUI.new()
var camera := Camera3D.new()
var stage := Land.new()
var _backdrop: CanvasLayer
var _deferred_geometry: Array[GeometryInstance3D] = []
var forts := Forts.new()
var poison:=Poison.new()
var _other_clouds := {}
var nickname := ""
var player_count := Game.COUNT
var _home_count := Game.COUNT
var _solo_skin := -1
var _browser_keys: JavaScriptObject
var _name_font := NameFont.new()
var ices:Array[Ice]=[]
var exits:Array[ExitTrail]=[]
var _core_hits:=0
var announcement:=""
var announcement_time:=0.0
var announcement_actor:=-1
var announcement_points:=0
var announcement_duration:=0.0
var _carry_camera:=0.0
var _lifts:Dictionary={}
var _melee := 0.0
var avatars: Array[Face] = []
var shadows: Array[MeshInstance3D] = []
var hammers: Array[Node3D] = []
var shields: Array[MeshInstance3D] = []
var goodies: Array[Pickup] = []
var projectiles: Array[BombView] = []
var held_bombs: Array[BombView] = []
var victory := Victory.new()
var sweep_cut := SweepCut.new()
var _reaction_age:=PackedFloat32Array()
var _reaction_kind:=PackedInt32Array()
var _reaction_remaining:=PackedFloat32Array()
var _launch_handoff:Dictionary={}
var _winner_seen:=false
var hazards: Array[MeshInstance3D] = []
var knockouts := {}
var focus_ring: MeshInstance3D
var page := "home"
var popup := ""
var me := 0
var t := 0.0
var notice := ""
var notice_time := 0.0
var status := ""
var local_ip := ""
var _keys := 0
var _kick := 0.0
var _home_pop := 0.0
var yaw := 0.0
var pitch := 0.305
const POINTER_PAIR_WINDOW := .024
var _pending_motion := Vector2.ZERO
var _last_report := Vector2.ZERO
var _report_age := POINTER_PAIR_WINDOW
const DEFAULT_ARM := 5.80
var arm := DEFAULT_ARM
var _pivot_y := 0.0
var _rise := 0.0
var _camera_anchor := Vector3.ZERO
var _last_follow := Vector3.ZERO
var _last_yaw := 0.0
var _reset_orbit := false
var _waiting_peer_frame := -1
var _was_dead := false
var _automated := false
var _web := OS.has_feature("web")
var _lock_deadline := 0
var _count := 3
var _net_frame := 0
var _loaded := false
var debug_mode := false
var sensitivity := 1.0
var controls := LocalControls.new()
var binding_action := ""
var binding_slot := 0
var binding_candidate := 0
var settings_path := "user://controls.cfg"
var _lens_kick := 0.0
var _display_zoom := 0.0
var _snapshot_id := -1
var _snapshot_time := 0.0
var _guest_motion:=GuestMotion.new()
var _kick_axis := 1.0
var _recoil := PackedFloat32Array()
var _contact_point:=PackedVector3Array()
var _swing:=PackedVector2Array()
var skill_report := ""
var report_time := 0.0
var report_hits := 0
var finale := 0.0
var finale_owner := 0
var _wave_shake := 0.0
var _devil_follow := Vector3.ZERO

func set_sensitivity(value:float, save:bool=true) -> void:
	if not is_finite(value):
		return
	sensitivity = snappedf(clampf(value,0.20,3.0),0.05)
	if save:
		var cfg := ConfigFile.new()
		cfg.load(settings_path)
		cfg.set_value("mouse","sensitivity",sensitivity)
		if cfg.save(settings_path)!=OK:
			push_warning("Mouse settings could not be saved")

func load_sensitivity() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(settings_path)==OK:
		nickname = Room.clean_name(str(cfg.get_value("player","nickname","")))
		controls.load_from(cfg)
		var saved:Variant = cfg.get_value("mouse","sensitivity",1.0)
		if saved is float or saved is int:
			set_sensitivity(float(saved),false)

func _ready() -> void:
	Engine.max_fps = 144
	_automated = get_tree().get_script() != null or DisplayServer.get_name()=="headless" or (
		not Engine.get_write_movie_path().is_empty() or "--silent-test" in OS.get_cmdline_user_args())
	if _automated:
		# Replays may toggle the in-game volume to test it. Keep the actual
		# output silent for the full session, including menu and victory cues.
		AudioServer.set_bus_mute(0,true)
		settings_path = "user://test_controls_%d.cfg" % OS.get_process_id()
	load_sensitivity()
	add_child(stage)
	add_child(forts)
	add_child(poison)
	add_child(camera)
	camera.current = true
	add_child(sweep_cut)
	camera.near = 0.15
	camera.far = 180
	room.game = game
	room.name = "Room"
	add_child(room)
	room.assigned.connect(_assigned)
	room.lost.connect(_disconnected)
	room.started.connect(_start)
	room.sweep_ready.connect(_begin_sweep)
	room.effect.connect(_effect)
	room.roster_changed.connect(_apply_fighters)
	room.nickname = nickname
	game.effect.connect(_local_effect)
	add_child(audio)
	add_child(impact)
	add_child(ink)
	add_child(smoke)
	_air_time.resize(Game.COUNT)
	_reaction_age.resize(Game.COUNT)
	_reaction_kind.resize(Game.COUNT)
	_reaction_remaining.resize(Game.COUNT)
	add_child(guide)
	add_child(telegraph)
	_recoil.resize(Game.COUNT)
	_contact_point.resize(Game.COUNT)
	_swing.resize(Game.COUNT)
	var shell := _guard_shell()
	for i in Game.COUNT:
		var view := Face.new()
		add_child(view)
		view.setup(i)
		avatars.append(view)
		var held:=BombView.new()
		add_child(held)
		held_bombs.append(held)
		var ice:=Ice.new()
		ices.append(ice)
		add_child(ice)
		var streak:=ExitTrail.new()
		add_child(streak)
		exits.append(streak)
		shadows.append(_disc(0.66, Color(0.065,0.116,0.17,0.32), false))
		var tool := Pickup.make_icon(3)
		add_child(tool)
		hammers.append(tool)
		var shield := MeshInstance3D.new()
		shield.mesh = shell
		shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(shield)
		shields.append(shield)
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
	focus_ring = _disc(0.79, Color(1,0.97,0.61,0.82), true)
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(hit_frame)
	ui.root = self
	layer.add_child(ui)
	if _web:
		_browser_keys = JavaScriptBridge.get_interface("islandKeys")
		_preview_island()
		_name_font.attach(ui.font)
		_name_font.include_text(nickname)
		ui.nickname.text_changed.connect(_name_font.include_text)
	_home()
	_loaded = true
	if nickname.is_empty():
		popup = "nickname"
		ui.update_field()

# The fixed menu camera can reuse a render of the island. Keep the actor and
# sun live without compiling every terrain material before the first input.
func _preview_island() -> void:
	_backdrop = CanvasLayer.new()
	_backdrop.layer = -2
	add_child(_backdrop)
	var image := TextureRect.new()
	image.texture = load("res://preview.webp")
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_backdrop.add_child(image)
	image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for node in stage.get_children():
		if node is WorldEnvironment:
			node.environment.background_mode = Environment.BG_CANVAS
			node.environment.background_canvas_max_layer = _backdrop.layer
		elif node is GeometryInstance3D and node.visible:
			_deferred_geometry.append(node)
			node.hide()

func _show_island() -> void:
	if _backdrop == null:
		return
	for node in stage.get_children():
		if node is WorldEnvironment:
			node.environment.background_mode = Environment.BG_SKY
	for mesh in _deferred_geometry:
		mesh.show()
	_deferred_geometry.clear()
	_backdrop.queue_free()
	_backdrop = null

func _guard_shell() -> ImmediateMesh:
	# A transparent forward cap. The bright edge stays visible from behind.
	var shell := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for band in [[0.0,0.93,0.08,0.32],[0.93,1.0,0.92,0.85]]:
		shell.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP,mat)
		for i in 41:
			var angle := TAU*i/40.0
			for j in 2:
				var r:float = band[j]
				shell.surface_set_color(Color(0.32,0.95,1.0,band[j+2]))
				shell.surface_add_vertex(Vector3(1.24*r*cos(angle),1.03*r*sin(angle),1.24-0.68*r*r))
		shell.surface_end()
	return shell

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
		var b := TAU * float(i+1) / 48.0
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

static func _normal(p: Vector3) -> Vector3:
	return Vector3(Land.height_at(p.x-0.08,p.z)-Land.height_at(p.x+0.08,p.z),
		0.16, Land.height_at(p.x,p.z-0.08)-Land.height_at(p.x,p.z+0.08)).normalized()

func _ground(node: Node3D, p: Vector3, lift: float) -> void:
	var base := Cover.floor_at(p,p.y+0.18,0.22)
	node.position = Vector3(p.x, base + lift, p.z)
	node.quaternion = Quaternion.IDENTITY if base>Game.level(p)+0.08 else Quaternion(Vector3.UP, _normal(p))

func _clear_combat() -> void:
	victory.reset()
	sweep_cut.stop()
	_reaction_kind.fill(-1)
	_reaction_age.fill(0.)
	_reaction_remaining.fill(0.)
	_launch_handoff.clear()
	finale=0.
	_winner_seen=false
	for i in Game.COUNT:
		ices[i].clear_all()
		exits[i].visible=false
		avatars[i].set_pull(Vector3.ZERO,0.0,false)
		avatars[i].reset_reaction()
	poison.clear_all()
	for field: Poison in _other_clouds.values():
		field.clear_all()
	smoke.clear_all()
	hit_frame.clear_all()
	_air_time.fill(0.0)
	_launch_view = 0.0
	_core_hits=0
	announcement=""
	announcement_time=0
	announcement_actor=-1
	announcement_points=0
	_carry_camera=0.0
	_lifts.clear()

func _home() -> void:
	if room.mode != Room.SINGLE and not room.connecting:
		me = room.preferred
	elif _solo_skin >= 0:
		me = _solo_skin
	_solo_skin = -1
	player_count = _home_count
	game.player_count = player_count
	room.close()
	_clear_combat()
	forts.visible = false
	stage.reveal_player()
	guide.visible = false
	telegraph.visible=false
	knockouts.clear()
	camera.h_offset = 0.0
	camera.v_offset = 0.0
	game.active = false
	page = "home"
	popup = ""
	_mouse(false)
	status = ""
	notice_time = 0
	_keys = 0
	_kick = 0
	impact.clear_all()
	ink.clear_all()
	ui.clear_transient()
	for node in goodies + projectiles + held_bombs + hazards + hammers + shields:
		node.visible = false
	camera.position = Vector3(0, 5.25, 9.95)
	camera.look_at(Vector3(0, 1.37, 0.0))
	camera.fov = 37
	_select(me)

func _solo_roster(skin: int) -> void:
	# Keep the human in seat one even when choosing hero six in a duel.
	_solo_skin = posmod(skin, Game.COUNT)
	for i in Game.COUNT:
		game.set_skin(i, _solo_skin if i==0 else (0 if i==_solo_skin else i))
	_apply_fighters()

func _select_screen() -> void:
	var initial := me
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
	if page == "select":
		_solo_roster(_solo_skin + delta)
	elif page == "lobby":
		room.select_fighter(posmod(room.preferred + delta,Game.COUNT),nickname)
	else:
		_select(me + delta)

func _select(i: int) -> void:
	me = posmod(i, Game.COUNT)
	_home_pop = 0.32
	for j in avatars.size():
		avatars[j].setup(j)
		avatars[j].set_invulnerability(0,0,0)
		impact.skins[j] = j
		avatars[j].visible = j == me
		avatars[j].rotation = Vector3.ZERO
		shadows[j].visible = j == me
	focus_ring.visible = false
	_showcase(0.0)

func _showcase(dt: float) -> void:
	var p := Vector3(2.34,0,0.83)
	p.y = Game.level(p)
	_home_pop = maxf(0, _home_pop - dt)
	var jump := sin(_home_pop / 0.32 * PI)
	var s := 1.92 + 0.025 * sin(t * 2.8) + 0.07 * jump
	var a := avatars[me]
	a.position = p + Vector3.UP * (jump * 0.42 + 0.08)
	a.scale = Vector3.ONE * s
	var wave := pow(maxf(0.0, sin(2.1 * t)), 26.0)
	a.animate_pose(dt, Vector3(-0.35 + 0.3 * sin(t*1.6),0,0.65), 0.0, false, wave * 0.46, -1, 0, 0, 0, 2.35, true)
	_ground(shadows[me], p, 0.068)
	shadows[me].scale = Vector3.ONE * (s - jump * 0.2)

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
		# Draw the roster before warming the arena for the first online match.
		RenderingServer.frame_post_draw.connect(_show_island, CONNECT_ONE_SHOT|CONNECT_DEFERRED)

func _apply_fighters() -> void:
	player_count = game.player_count
	for f in game.players:
		avatars[f.id].setup(f.skin)
		impact.skins[f.id] = f.skin
	if _web:
		_name_font.include_text("".join(room.names))

func _base_name(slot: int) -> String:
	var f := game.players[slot]
	if f.human:
		var label := nickname if room.mode == Room.SINGLE else room.names[slot]
		if not label.is_empty():
			return label
	return NAMES[f.skin]

func player_name(slot: int) -> String:
	if slot < 0 or slot >= game.players.size():
		return ""
	var label := _base_name(slot)
	for f in game.players:
		if f.active and f.id != slot and _base_name(f.id) == label:
			return label + " #" + str(slot+1)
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
		if _web:
			_name_font.include_text(nickname)
		var cfg := ConfigFile.new()
		cfg.load(settings_path)
		cfg.set_value("player","nickname",nickname)
		if cfg.save(settings_path) != OK:
			push_warning("Nickname is available for this session only")
		if page == "lobby":
			room.select_fighter(room.preferred,nickname)

func _assigned(skin: int) -> void:
	_select(skin)
	_lobby()
	ui.update_field()

func _disconnected(why: String) -> void:
	_home()
	popup = "online" if room.lost_online else "lan"
	status = why
	ui.update_field()

func _start() -> void:
	_show_island()
	_clear_combat()
	page = "game"
	popup = ""
	ui.update_field()
	forts.visible = true
	_melee = 0.0
	_lens_kick = 0
	_display_zoom = 0
	_snapshot_id = -1
	_snapshot_time = 0
	_guest_motion.reset()
	_recoil.fill(0.0)
	_contact_point.fill(Vector3.ZERO)
	skill_report=""
	report_time=0
	report_hits=0
	finale=0
	_wave_shake=0
	_devil_follow=Vector3.ZERO
	ink.local_id=me
	impact.local_id=me
	game.player_count = player_count
	game.reset(me)
	if room.mode == Room.SINGLE and _solo_skin >= 0:
		_solo_roster(_solo_skin)
	_keys = 0
	_kick = 0
	_count = 2
	_net_frame = 0
	knockouts.clear()
	notice_time = 0
	ui.clear_transient()
	impact.clear_all()
	ink.clear_all()
	room.begin()
	for i in Game.COUNT:
		avatars[i].scale = Vector3.ONE
		avatars[i].rotation = Vector3.ZERO
		avatars[i].position = game.players[i].p
	for g in goodies:
		g.visible = false
	arm = DEFAULT_ARM
	_was_dead = false
	_waiting_peer_frame = room.updates if room.mode == Room.GUEST else -1
	_reset_orbit = true
	_recenter()
	# The remote start event isn't a browser gesture. Let the guest click
	# once to take mouse control when the host starts or restarts a round.
	if _web and room.mode == Room.GUEST:
		activate("pause")
	else:
		_mouse(true)
	_update_world(0)
	_update_camera(0)

func _announce(id:int,points:int) -> void:
	if announcement_points==Game.LIMIT or page!="game":
		return
	announcement_actor=id
	announcement_points=points
	announcement_duration=1.75
	if points==Game.LIMIT:
		announcement=player_name(id)+"  获胜！"
		announcement_duration=Victory.DURATION
	elif points==Game.LIMIT-1:
		announcement=player_name(id)+"  进入赛点！"
		audio.play_cue("go",0.84)
	else:
		announcement=player_name(id)+"  先拔头筹！"
		audio.play_cue("pickup",1.0)
	announcement_time=announcement_duration
	notice_time=0

func _finish() -> void:
	guide.visible = false
	page = "over"
	popup = ""
	_mouse(false)
	_keys = 0
	audio.play_cue("win" if me == game.winner else "lose")

func _mouse(capture: bool) -> void:
	_reset_look()
	if not capture:
		controls.held.clear()
	if _automated:
		return
	if _browser_keys:
		_browser_keys.setCombat(page == "game",page == "game" and capture)
	if _web and capture:
		_lock_deadline = Time.get_ticks_msec() + 700
	Input.use_accumulated_input = not capture
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if capture else Input.MOUSE_MODE_VISIBLE

func _recenter() -> void:
	var pos := game.players[me].p
	yaw = atan2(-pos.x,pos.z)
	pitch = 0.305
	_pivot_y = pos.y + 1.1
	_rise = 0

func view_forward() -> Vector3:
	return Vector3(sin(yaw),0,-cos(yaw))

func throw_distance() -> float:
	return clampf(12.6 - pitch * 17.0, 3.0, 13.0)

func _face_closest() -> void:
	_reset_look()
	var f := game.players[me]
	var target := game._nearest(f,36.0,0.85)
	if target >= 0:
		var dir := game.players[target].p - f.p
		yaw = atan2(dir.x,-dir.z)
		pitch = clampf(0.32 - 0.5 * atan2(dir.y, Game.flat(dir).length()+1.0),0.05,0.70)

func _save_bindings() -> void:
	popup = "bindings"
	status = "键位已保存到本机" if controls.save_to(settings_path)==OK else "无法写入设置，改动仅本次有效"
	ui.update_field()

func _propose_binding(code:int) -> void:
	status = controls.check(binding_action,binding_slot,code)
	if status!="":
		return
	var other := controls.owner(code)
	if other!="" and other!=binding_action:
		binding_candidate = code
		popup = "swap_binding"
		ui.update_field()
	elif controls.assign(binding_action,binding_slot,code):
		_save_bindings()

func _binding_input(event:InputEvent) -> void:
	# Intercept before the menu, shortcuts and gameplay. Use a separate
	# confirmation for swaps, including those triggered with a mouse button.
	if event is InputEventKey:
		get_viewport().set_input_as_handled()
		if not event.pressed or event.echo:
			return
		if event.keycode==KEY_ESCAPE:
			activate("back")
		elif popup=="capture":
			if event.keycode==KEY_BACKSPACE:
				_propose_binding(0)
			else:
				var code := LocalControls.code_for(event)
				if code:
					_propose_binding(code)
	elif popup=="capture" and event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_LEFT and ui.hit_test(event.position) in ["back","clear_binding"]:
			return
		get_viewport().set_input_as_handled()
		_propose_binding(LocalControls.code_for(event))

func _reset_look() -> void:
	_pending_motion=Vector2.ZERO
	_last_report=Vector2.ZERO
	_report_age=POINTER_PAIR_WINDOW

func _turn_camera(motion:Vector2,remember:=true) -> void:
	if remember:
		_last_report=motion
		_report_age=0.
	yaw=wrapf(yaw+motion.x*.0034*sensitivity,-PI,PI)
	pitch=clampf(pitch+motion.y*.0026*sensitivity,-.13,1.06)

func _mouse_look(motion:Vector2) -> void:
	if not motion.is_finite() or motion==Vector2.ZERO: return
	# A cursor warp and its inverse can be several render frames apart.
	# Combine them in raw units before the pitch clamp loses information.
	if _pending_motion!=Vector2.ZERO:
		var first:=_pending_motion
		if motion.length_squared()<=minf(48.*48.,.04*first.length_squared()):
			# Ordinary aim corrections do not need to wait behind a warp,
			# nor should they extend the time we wait for its inverse.
			_turn_camera(motion,false)
			return
		_pending_motion=Vector2.ZERO
		if first.dot(motion)>.35*first.length_squared():
			# A second fast report in the same direction confirms a real turn.
			_turn_camera(first)
			_turn_camera(motion)
		elif (first+motion).length_squared()<.09*first.length_squared():
			_turn_camera(first+motion)
		else:
			_pending_motion=first+motion
		return
	var size:=motion.length_squared()
	var continuous:=_report_age<POINTER_PAIR_WINDOW and _last_report.dot(motion)>.35*size
	if not continuous and size*maxf(1.,sensitivity*sensitivity)>=128.*128.:
		_pending_motion=motion
		_report_age=0.
	else:
		_turn_camera(motion)

func _input(event: InputEvent) -> void:
	if not _loaded:
		return
	if popup in ["bindings","capture","swap_binding","reset_bindings"]:
		_binding_input(event)
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var code: Key = event.keycode
		if popup == "nickname":
			if code == KEY_ESCAPE and not nickname.is_empty():
				activate("back")
			elif code in [KEY_ENTER,KEY_KP_ENTER] and not ui.nickname.has_focus():
				activate("save_nickname")
			return
		if ui.nickname.has_focus():
			if code == KEY_ESCAPE:
				ui.nickname.release_focus()
			return
		if code == KEY_F11:
			activate("screen")
		elif code == KEY_F3:
			debug_mode = not debug_mode
		elif code == KEY_M and not ui.ip.has_focus() and not ui.code.has_focus():
			activate("mute")
		elif code == KEY_ESCAPE:
			if popup == "connecting":
				activate("cancel")
			elif popup != "":
				activate("back")
			elif page == "game":
				activate("pause")
			elif page != "home":
				activate("home")
		elif popup=="solo":
			if code in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:
				activate("select")
			elif code in [KEY_LEFT,KEY_A,KEY_RIGHT,KEY_D]:
				var delta := -1 if code in [KEY_LEFT,KEY_A] else 1
				activate("count:%d"%clampi(player_count+delta,2,Game.COUNT))
			elif code>=KEY_2 and code<=KEY_6:
				activate("count:%d"%(code-KEY_0))
			return
		elif popup == "":
			if page=="home" and code in [KEY_ENTER,KEY_SPACE,KEY_KP_ENTER]:
				activate("solo")
			elif page in ["select","lobby"]:
				if code == KEY_A or code == KEY_LEFT:
					activate("prev")
				elif code == KEY_D or code == KEY_RIGHT:
					activate("next")
				elif code in [KEY_W,KEY_UP]:
					activate("hero_up")
				elif code in [KEY_S,KEY_DOWN]:
					activate("hero_down")
				elif code in [KEY_ENTER,KEY_SPACE,KEY_KP_ENTER] and room.can_start():
					activate("start")
					return
			elif code in [KEY_ENTER,KEY_KP_ENTER] and page=="over" and room.can_start():
				activate("play")
				return
	if page != "game" or popup != "" or (_web and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED):
		return
	if event is InputEventMouseMotion:
		if finale<=SweepCut.BANNER:
			_mouse_look(event.screen_relative if not _automated else event.relative)
		return
	if (event is InputEventKey and not event.echo) or event is InputEventMouseButton:
		match controls.input_action(event):
			"punch": _keys |= Game.DOWN if event.pressed else Game.UP
			"guard": _keys |= Game.GUARD_DOWN if event.pressed else Game.GUARD_UP
			"dash": _keys |= Game.DASH
			"jump": _keys |= Game.JUMP
			"use": _keys |= Game.USE
			"pick": _keys |= Game.PICK
			"focus":
				if finale<=SweepCut.BANNER: _face_closest()
			"skill": _keys |= Game.SKILL
			"throw": _keys |= Game.THROW_BTN
			"dive": _keys |= Game.DIVE
			"zoom_in":
				if finale<=SweepCut.BANNER: arm = maxf(4.8,arm-0.5)
			"zoom_out":
				if finale<=SweepCut.BANNER: arm = minf(9.5,arm+0.5)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and _loaded and page == "game" and popup == "" and not _automated:
		activate("pause")

func activate(action: String) -> void:
	status = ""
	if action != "mute":
		audio.play_cue("click", 0.65)
	match action:
		"prev":
			_step_skin(-1)
		"next":
			_step_skin(1)
		"hero_up","hero_down":
			_step_skin(-3 if action=="hero_up" else 3)
		"solo":
			popup = "solo"
		"select":
			_select_screen()
		"play","start":
			if room.online:
				if page in ["lobby","over"]:
					room.request_start()
			elif room.can_start():
				_start()
		"nickname":
			popup = "nickname"
		"save_nickname","rename":
			_rename()
		"online", "lan", "help", "pause", "settings", "bindings", "reset_bindings":
			popup = action
			_keys = 0
			if action=="pause" and page=="game":
				if room.mode==Room.GUEST:
					room.send_controls(Vector3.ZERO,Game.CANCEL,view_forward(),throw_distance())
				else:
					Game.cancel_inputs(game.players[me])
		"cancel":
			popup = "online" if room.online else "lan"
			room.close()
		"online_host", "online_join":
			var host := action == "online_host"
			var result := room.host_online(me) if host else room.join_online(ui.code.text.strip_edges(), me)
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
			if room.host(me) == OK:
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
			_propose_binding(0)
		"confirm_swap":
			if popup=="swap_binding" and controls.assign(binding_action,binding_slot,binding_candidate):
				_save_bindings()
		"confirm_reset":
			if popup=="reset_bindings":
				controls.reset()
				_save_bindings()
		"back":
			match popup:
				"capture","reset_bindings","swap_binding":
					popup = "bindings"
				"bindings":
					popup = "pause" if page=="game" else "settings"
				_:
					if popup!="nickname" or not nickname.is_empty():
						popup = "pause" if popup=="help" and page=="game" else ""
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
			if action.begins_with("bind:") and popup=="bindings":
				binding_action = action.get_slice(":",1)
				binding_slot = action.get_slice(":",2).to_int()
				binding_candidate = 0
				popup = "capture"
			elif action.begins_with("count:") and page=="home" and popup in ["solo","online","lan"]:
				_home_count = clampi(action.get_slice(":",1).to_int(),2,Game.COUNT)
				player_count = _home_count
				game.player_count = player_count
			elif action.begins_with("skin"):
				var skin := int(action.right(1))
				if page == "lobby":
					room.select_fighter(skin,nickname)
					_home_pop = 0.32
				elif page == "select":
					_solo_roster(skin)
				elif page == "home":
					_select(skin)
	ui.update_field()
	_mouse(page == "game" and popup == "")

func _physics_process(dt: float) -> void:
	if page == "over" and room.mode == Room.HOST:
		if Engine.get_physics_frames() % 12 == 0:
			room.broadcast()
		return
	if page != "game" or (room.mode == Room.SINGLE and popup != ""):
		return
	# The camera revisits the recorded contacts while gameplay is paused.
	# Keep the room live and save pending input until everyone can see again.
	if finale>SweepCut.BANNER or _waiting_for_sweep():
		if room.mode!=Room.GUEST:
			game.sweep_left=finale
			_net_frame+=1
			if _net_frame%2==0: room.broadcast()
		return
	if _waiting_peer_frame >= 0:
		if room.updates <= _waiting_peer_frame:
			return
		_waiting_peer_frame = -1
		_reset_orbit = true
		_recenter()
	var alive := game.players[me].dead <= 0
	if alive and _was_dead:
		_recenter()
		_reset_orbit = true
	_was_dead = not alive
	var dir := Vector3.ZERO
	if popup == "":
		var steer := float(controls.down("turn_right")) - float(controls.down("turn_left"))
		var tilt := float(controls.down("tilt_down")) - float(controls.down("tilt_up"))
		yaw = wrapf(yaw+steer*dt*3.65,-PI,PI)
		pitch = clampf(pitch+tilt*dt*1.9,-0.13,1.06)
		var side := float(controls.down("right")) - float(controls.down("left"))
		var ahead := float(controls.down("forward")) - float(controls.down("backward"))
		var forward := view_forward()
		dir = (forward*ahead + forward.cross(Vector3.UP)*side).normalized()
	if room.mode == Room.GUEST:
		if game.countdown<=0. and popup=="" and game.winner<0:
			_guest_motion.remember(game.players[me],dir,_keys)
		else:
			_guest_motion.clear()
		room.send_controls(dir, _keys, view_forward(), throw_distance())
	else:
		game.control(me, dir, _keys, view_forward(), throw_distance())
		game.tick(dt)
		_net_frame += 1
		if _net_frame % 2 == 0 or game.winner >= 0:
			room.broadcast()
	_keys = 0
	var count := ceili(game.countdown)
	if count < _count:
		audio.play_cue("go" if count == 0 else "click")
		_count = count
	# The final state and reliable announcement travel on different channels.
	if game.winner>=0 and announcement_points!=Game.LIMIT:
		_announce(game.winner,Game.LIMIT)
	if game.winner>=0 and victory.elapsed>=Victory.DURATION:
		_finish()

func _begin_sweep(remaining:float) -> void:
	if game.sweep==null or victory.winner>=0: return
	finale_owner=game.sweep.caster
	finale=remaining
	_guest_motion.clear()
	_reset_look()
	_wave_shake=0.
	_lens_kick=0.

func _waiting_for_sweep() -> bool:
	return room.mode==Room.GUEST and game.sweep_left>0. and game.sweep==null

func _process(dt: float) -> void:
	t += dt
	if _pending_motion!=Vector2.ZERO and _report_age>=POINTER_PAIR_WINDOW:
		_turn_camera(_pending_motion)
		_pending_motion=Vector2.ZERO
	_report_age+=dt
	# Esc may be consumed by the browser when it releases pointer lock.
	if _web and page == "game" and popup == "" and Time.get_ticks_msec() > _lock_deadline:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			activate("pause")
	notice_time = maxf(0, notice_time - dt)
	var frozen := page == "game" and popup != "" and room.mode == Room.SINGLE
	impact.process_mode = Node.PROCESS_MODE_DISABLED if frozen else Node.PROCESS_MODE_INHERIT
	if page == "home":
		_showcase(dt)
	elif page in ["game","over"] and not frozen:
		if game.winner>=0 and not _winner_seen:
			_winner_seen=true
		# A final state can overtake the reliable contact record on LAN.
		if _waiting_for_sweep():
			sweep_cut.stop()
			ui.queue_redraw()
			return
		finale=SweepCut.advance(finale,dt,game.player_count-1)
		if room.mode!=Room.GUEST:
			game.sweep_left=finale
		if finale>SweepCut.BANNER and game.sweep!=null:
			if sweep_cut.play(self,finale,dt):
				audio.play_cue("shock",.64)
			pose_sampled.emit(dt)
			ui.queue_redraw()
			return
		if sweep_cut.age>=0.:
			sweep_cut.resume(self)
			sweep_cut.stop()
		report_time=maxf(0,report_time-dt)
		if game.winner>=0 and finale<=0.:
			victory.play(self,dt)
			announcement_time=maxf(0.,Victory.DURATION-victory.elapsed)
		else:
			if announcement_points!=Game.LIMIT:
				announcement_time=maxf(0,announcement_time-dt)
			_update_world(dt)
			_update_camera(dt)
		pose_sampled.emit(dt)
		hit_frame.advance(dt,camera)
		ink.advance(dt,camera)
		smoke.advance(dt,camera)
	ui.queue_redraw()

# Minimum extra height at the eye, measured from the rendered fighter.
# The smoothed pivot can trail a dash down a slope by half a body height.
func _terrain_lift(foot:Vector3, eye:Vector3) -> float:
	var origin := foot+Vector3.UP*0.96
	# While falling off the island, avoid magnifying a low target into a
	# high overhead shot. The eye still has to clear the grass at the rim.
	origin.y = maxf(origin.y,Game.level(foot)+0.90)
	var lift := 0.0
	for i in range(2,25):
		var u := i/24.0
		var ray := origin.lerp(eye,u)
		if not Cover.on_island(ray):
			continue
		var clearance := 0.05+0.24*u
		lift = maxf(lift,(Game.level(ray)+clearance-ray.y)/u)
	return lift

func _update_camera(dt: float) -> void:
	var f := game.players[me]
	var follow := avatars[me].position if f.dead <= 0 else f.p
	if f.dead>0 and knockouts.has(me):
		var fly:=clampf((float(knockouts[me])-0.10)/0.83,0.0,1.0)
		follow+=f.ko_dir*fly*5.8+Vector3.UP*fly*6.6
	var target_y := maxf(follow.y + 1.08, Land.SEA_LEVEL+1.4)
	var snap := _reset_orbit or dt == 0.0
	_reset_orbit = false
	# Integrate a short follow lag over the actual travelled segment. A
	# contact pause or the end of a dash cannot reverse the camera in one tick.
	if snap:
		_camera_anchor = follow
		_last_follow = follow
		_last_yaw = yaw
	var travel := follow-_last_follow
	if not snap:
		var weight := 1.0-exp(-dt*31.0)
		_camera_anchor = _camera_anchor.lerp(_last_follow,weight) + travel*(1.0-weight/(dt*31.0))
		_camera_anchor = follow+(_camera_anchor-follow).limit_length(1.15)
	var turn := 0.0 if snap else clampf(angle_difference(_last_yaw,yaw)/dt,-10.,10.)
	var velocity := Vector3.ZERO if snap else (travel/dt).limit_length(32.)
	_last_follow = follow
	_last_yaw = yaw
	_pivot_y = target_y if snap else lerpf(_pivot_y,target_y,1.0-exp(-dt*14.0))
	_pivot_y = clampf(_pivot_y, target_y-0.68, target_y+0.68)
	var pivot := Vector3(_camera_anchor.x,_pivot_y,_camera_anchor.z)
	var ahead := view_forward()
	_carry_camera=lerpf(_carry_camera,1.0 if f.carrying>=0 else 0.0,1-exp(-dt*12))
	pivot+=Vector3.UP*_carry_camera*0.72
	var running:=Game.devil_running(f)
	var lag:= -f.facing*minf(1.0,f.travel*0.32) if running else Vector3.ZERO
	_devil_follow=_devil_follow.lerp(lag,1.0-exp(-dt*15.0))
	pivot+=_devil_follow
	# Keep the player low in the frame. Look over the near ridge even when
	# backing into a hill, by raising the entire sight line, never clipping it.
	var near := 0.0
	for g in game.players:
		if not g.active or g.id == me or g.dead>0:
			continue
		var dist := Game.flat(g.p-f.p).length()
		near = maxf(near,1.0-smoothstep(2.0,5.4,dist))
	_melee = lerpf(_melee,near,1-exp(-dt*5.8))
	var angle := minf(1.49,pitch+0.195+0.23*_melee)
	var boom := (-ahead * cos(angle) + Vector3.UP * sin(angle)) * (arm+_melee*.78)
	boom += ahead.cross(Vector3.UP)*(.94+_carry_camera*2.4)
	# Sample the turning arc before the eye enters a slope or a wall.
	# Use actual displacement, so a dash stopped by a wall has no residual lead.
	var soon := velocity*0.06
	var later := velocity*0.12
	# Follow the sampled bank instead of extending the last vertical
	# velocity past a crest. Keep airborne motion and raised decks separate.
	if f.grounded and velocity.length_squared()>1. and absf(follow.y-Game.level(follow))<.15:
		soon.y=Game.level(follow+soon)-follow.y
		later.y=Game.level(follow+later)-follow.y
	var next_eye := pivot+soon+boom.rotated(Vector3.UP,-turn*0.06)
	var far_eye := pivot+later+boom.rotated(Vector3.UP,-turn*0.12)
	var floor_lift := _terrain_lift(follow,pivot+boom)
	var lift := floor_lift
	if not snap and (absf(turn)>0.02 or velocity.length_squared()>0.01):
		lift = maxf(lift,_terrain_lift(follow+soon,next_eye)-0.18)
		lift = maxf(lift,_terrain_lift(follow+later,far_eye)-0.45)
	var desired_lift := lift+minf(0.55,lift*2.0)
	# From rest there is no angular velocity to extrapolate. Leave some
	# clearance on either side of a low orbit so the first turn into the
	# bridge ramp doesn't require an instant jump to the new terrain floor.
	var margin:=1.-smoothstep(.7,1.,angle)
	if margin>0.:
		for arc:float in [-.41,.41]:
			var side_lift:=_terrain_lift(follow,pivot+boom.rotated(Vector3.UP,arc))
			desired_lift=maxf(desired_lift,margin*(side_lift-.65))
	# On a descent the pivot is already moving down. Compensate for this
	# speed during the approach, before a crest reaches the sightline.
	var rise_speed := 14.5 + minf(11.5,maxf(0.,-velocity.y)*0.55) + maxf(0.,absf(turn)-3.65)*2.2
	# The outer end of a longer arm travels farther at the same turn rate.
	rise_speed*=maxf(1.,arm/DEFAULT_ARM)
	if desired_lift<_rise:
		rise_speed = 8.0
	var eased := lerpf(_rise,desired_lift,1.-exp(-dt*36.))
	_rise = desired_lift if snap else maxf(floor_lift,move_toward(_rise,eased,dt*rise_speed))
	boom.y += _rise
	next_eye.y += _rise
	far_eye.y += _rise
	camera.position = pivot + boom
	camera.look_at(pivot+ahead.cross(Vector3.UP)*(0.42+_carry_camera*1.22),Vector3.UP)
	camera.rotate_object_local(Vector3.RIGHT,0.185)
	# Check the rendered body, including when landing or carrying a rival
	# shifts the camera target above it. Ignore the floor under our feet.
	var skull:=avatars[me]._head.global_position if f.dead<=0. else pivot
	# End at the near cheek. A wall tight behind the fighter should become
	# solid again as soon as the camera has crossed to the fighter's side.
	var cheek:=skull.move_toward(camera.position,.68)
	var body:=follow+Vector3.UP*.56
	if f.dead<=0. and follow.y>=Game.level(follow)-.12:
		stage.reveal_player(follow)
	else:
		stage.reveal_player()
	for i in Forts.BLOCKS.size():
		var box: AABB = Forts.BLOCKS[i]
		var obscures := box.grow(.74).intersects_segment(camera.position,cheek) != null or (
			box.grow(.48).intersects_segment(camera.position,body) != null)
		var ahead_box := box.grow(.38)
		var approaching := not snap and (ahead_box.intersects_segment(next_eye,cheek+soon)!=null or
			ahead_box.intersects_segment(far_eye,cheek+later)!=null)
		# A single large mouse sample can cross an entire corner. Hide the
		# solid immediately when it reaches the near plane or the player's face.
		var crossing := box.grow(.25).has_point(camera.position) or box.intersects_segment(camera.position,skull)!=null
		forts.set_obscured(i,obscures or approaching or crossing,dt,snap or crossing)
	# Alter presentation only. Never feed recoil back into aim or mouse input.
	var zoom:=-_lens_kick + 3.0*_devil_follow.length()
	_launch_view = maxf(0.0,_launch_view-dt)
	# Open the lens after the impact freeze. Keep aim and movement live.
	zoom += 6.4*smoothstep(0.0,0.43,_launch_view)*(1.0-smoothstep(0.49,0.73,_launch_view))
	_display_zoom=zoom if snap else lerpf(_display_zoom,zoom,1.0-exp(-dt*30.0))
	camera.fov=56.5+_display_zoom
	camera.h_offset = _kick_axis * sin(t * 82) * _kick * 0.36 + _wave_shake*0.10*sin(t*83)
	camera.v_offset = cos(t * 74) * _kick * 0.31 + _wave_shake*0.17*cos(t*98)
	_wave_shake=maxf(0.0,_wave_shake-dt*4.6)
	_kick = maxf(0.0,_kick-dt*1.25)
	_lens_kick *= exp(-dt*18.0)
	guide.visible = (debug_mode or f.held==Game.BOMB or f.guard>0.) and f.dead<=0 and page=="game" and f.cast<=0.065 and not Game.hard_controlled(f) and f.carrying<0 and Game.flat(f.p).length() < Land.RADIUS
	if guide.visible:
		guide.update_guide(game,f,ahead,throw_distance(),debug_mode)
	telegraph.visible=page=="game" and f.dead<=0
	if telegraph.visible:
		telegraph.update(game,me,debug_mode)
	for item in goodies:
		if item.visible:
			item.face_camera(camera)
	for i in game.bombs.size():
		projectiles[i].show_projectile(game.bombs[i],camera,minf(_snapshot_time,1./30.) if room.mode==Room.GUEST else .0)
	for player in game.players:
		var held:=held_bombs[player.id]
		held.visible=player.active and player.dead<=0. and player.held==Game.BOMB
		if held.visible:
			held.show_held(avatars[player.id],player.bomb_age,camera)

func _glove_target(f:Game.Fighter,dt:float) -> Vector3:
	if f.strike_kick and f.fist>0.:
		return Vector3.UP+f.strike_offset
	if f.fist<=0:
		_contact_point[f.id]=Vector3.ZERO
		return Vector3.ZERO
	# Strike offset is the actual 3D aim authoritative on the host. Aim at
	# the near surface of the selected body, then hold it through hit-stop.
	if f.punch_pending or f.fist>=Game.RETURN_TIME-0.001 or _contact_point[f.id].is_zero_approx():
		var delta:=f.strike_offset
		if delta.is_zero_approx():
			delta=f.facing*f.strike_reach
		var inset:=Pickup.BOMB_SIZE+.46 if f.strike_bomb else (1.12 if f.strike_lock>=0 or delta.length()<f.strike_reach-.01 else .58)
		var target:=Vector3.UP+delta.normalized()*maxf(.12,delta.length()-inset)
		var old:=_contact_point[f.id]
		if old.is_zero_approx() or not f.punch_pending or f.strike_bomb:
			_contact_point[f.id]=target
		else:
			var blend:=old.lerp(target,1.0-exp(-dt*46.0))
			_contact_point[f.id]=Vector3.UP+(blend-Vector3.UP).limit_length((target-Vector3.UP).length())
	return _contact_point[f.id]

func _pose_offset(dt:float) -> float:
	# Sample the combat pose every render, without advancing the hit test.
	# A guest can fill the space between two 30 Hz snapshots, but can't
	# decide that a blow connected before the host actually reports it.
	if page!="game" or dt<=0 or game.winner>=0 or game.countdown>0:
		return 0.0
	if room.mode!=Room.GUEST:
		return Engine.get_physics_interpolation_fraction()/Engine.physics_ticks_per_second
	if _snapshot_id!=room.updates:
		_snapshot_id=room.updates
		_snapshot_time=0.0
	else:
		_snapshot_time=minf(_snapshot_time+dt,GuestMotion.MAX_GAP_TICKS*GuestMotion.TICK)
	return minf(_snapshot_time,1./30.)

func _local_position(f:Game.Fighter,between:float) -> Vector3:
	# Interpolate the two resolved endpoints. Predicting with the last
	# velocity sends the camera past the end of a dash and then backwards.
	if f.carried_by>=0 or not f.previous_p.is_finite() or f.previous_p.distance_squared_to(f.p)>4.:
		return f.p
	var alpha:=clampf(between*Engine.physics_ticks_per_second,0.,1.)
	var pos:=f.previous_p.lerp(f.p,alpha)
	if f.grounded:
		# Keep horizontal clearance around corners. Replaying the vertical
		# displacement as another climb adds a second lift at convex crests.
		pos = Cover.resolve(f.previous_p,pos)
		pos.y = maxf(pos.y,Game.level(pos))
	return pos

func _continue_launch(f:Game.Fighter,live:Vector3,dt:float) -> Vector3:
	# The camera already showed the first fraction of the trajectory.
	# Hold that visual endpoint through the live hitstop. Never modify
	# collision coordinates or drag a redirected fighter backwards.
	if not _launch_handoff.has(f.id): return live
	var entry:Dictionary=_launch_handoff[f.id]
	entry.time+=dt
	var end:Vector3=entry.end
	var axis:Vector3=entry.axis
	if f.reaction_skin!=entry.kind or (end-live).dot(axis)<=0. or f.v.dot(axis)<=0. or entry.time>=.24:
		_launch_handoff.erase(f.id)
		return live
	return end.lerp(live,smoothstep(.19,.24,entry.time))

func _show_reaction(a:Face,f:Game.Fighter,dt:float) -> void:
	var i:=f.id
	var kind:=f.reaction_skin
	var left:=f.reaction_left
	if kind!=_reaction_kind[i] or left>_reaction_remaining[i]+.001:
		_reaction_age[i]=0.
	elif f.hitstop<=0. and f.frozen<=0.:
		_reaction_age[i]+=dt
	_reaction_kind[i]=kind
	_reaction_remaining[i]=left
	if kind<0 or left<=0.: return
	if kind==4 and (f.cast>0. or f.fist>0. or f.charging): return
	# Keep the pose under force. Only the end of the control interval
	# eases out. Ice must stay completely still up to its last frame.
	var weight:=1. if f.frozen>0. else smoothstep(0.,.07,left)
	a.react_to_skill(kind,f.reaction_dir,weight,_reaction_age[i],f.cast_pending,f.v)

func _update_world(dt: float) -> void:
	ui.update_health(game,dt)
	var first_snapshot:=room.mode==Room.GUEST and _snapshot_id<0 and room.updates>0
	var subframe:=_pose_offset(dt)
	for f in game.players:
		var a := avatars[f.id]
		if not f.active:
			a.visible = false
			shadows[f.id].visible = false
			hammers[f.id].visible = false
			shields[f.id].visible = false
			exits[f.id].visible = false
			continue
		a.set_invulnerability(f.hitstop,f.shield,f.dash)
		a.wall_stun = f.wall_stun
		a.paralysis = f.paralysis
		a.bolt = f.bolt
		_recoil[f.id]=maxf(0,_recoil[f.id]-dt/0.16)
		var entering:=not a.visible
		a.visible = f.dead <= 0
		if not a.visible:
			_recoil[f.id]=0
			_air_time[f.id]=0
			_launch_handoff.erase(f.id)
			a.reset_reaction()
			_reaction_kind[f.id]=-1
		if f.id == me:
			focus_ring.visible = a.visible and Game.flat(f.p).length() < Land.RADIUS
		shadows[f.id].visible = a.visible and Game.flat(f.p).length() < Land.RADIUS
		var tool := hammers[f.id]
		tool.visible = f.hammer > 0 and a.visible and f.frozen<=0 and f.carrying<0
		var shield := shields[f.id]
		shield.visible = a.visible and f.guard>0.0
		var streak:=exits[f.id]
		streak.visible=false
		if not a.visible:
			ices[f.id].update_ice(f.p,0.0,false,false,dt)
			if f.dead<=Game.KO_TIME and not f.ko_dir.is_zero_approx():
				var age:=maxf(Game.KO_TIME-f.dead,knockouts.get(f.id,0.0))
				knockouts[f.id]=age+dt
				a.set_pull(Vector3.ZERO,0,false)
				a.animate_pose(dt,f.facing,0,true,0,1,0,maxf(0,1-age/0.31),0,2.35,false,0,false,0,dt,0,f.ko_dir)
				streak.draw_flight(a,camera,f.ko_start,f.ko_dir,f.skin,age)
				smoke.trace(f.id,a.position+a.basis.y,dt)
			continue
		knockouts.erase(f.id)
		a.rotation = Vector3.ZERO
		a.scale = Vector3.ONE
		var between:=subframe if f.hitstop<=0 else 0.0
		if room.mode==Room.GUEST:
			if entering or first_snapshot or dt<=0. or game.winner>=0:
				a.position=f.p
			else:
				a.position=_guest_motion.sample(f,f.id==me,a.position,_snapshot_time,dt)
		else:
			# A frozen pose still interpolates the final movement into contact.
			a.position=_local_position(f,subframe)
		a.position=_continue_launch(f,a.position,dt)
		if _lifts.has(f.id):
			var lift:Dictionary=_lifts[f.id]
			lift.age+=dt
			var u:=smoothstep(0.0,0.14,lift.age)
			if u>=1 or f.ice_flight>0 or f.frozen<=0:
				_lifts.erase(f.id)
			elif f.carried_by>=0:
				a.position=lift.start.lerp(a.position,u)+Vector3.UP*(0.43*sin(PI*u))
		smoke.trace(f.id,a.position+Vector3.UP,dt)
		if f.grounded:
			if _air_time[f.id]>0.27 and a.position.distance_squared_to(game.players[me].p)<77:
				smoke.plant(a.position,Vector3.ZERO,0.81)
			_air_time[f.id]=0
		else:
			_air_time[f.id]+=dt
		var pose:=Game.punch_pose(f,between)
		var fist:=pose.x
		var windup:=pose.y
		if f.punch_pending and fist>=0.21 and a._last_strike<0.21:
			if f.id==me or a.position.distance_squared_to(game.players[me].p)<12.25:
				audio.play_cue("sweep" if f.strike_kind>0 or f.combo==2 else "slice",1.0 if f.id==me else 0.33)
		var progress := -1.0
		var rocket := 0.0
		var reach := f.strike_reach
		var forward := view_forward() if f.id == me and Game.can_turn(f) else f.facing
		if f.cast>0:
			var elapsed := clampf(f.cast_length-f.cast+between,0.0,f.cast_length)
			progress = elapsed/maxf(0.001,f.cast_length)
			fist = 0.0
			windup = 0.0
			if f.skin==1 and Game.devil_running(f):
				impact.demon_step(f.id,a.position,forward)
			if f.skin==2:
				var delay:float = Game.CAST_DELAY[2]
				rocket = smoothstep(delay*0.70,delay,elapsed)*(1.0-smoothstep(delay+0.028,delay+0.135,elapsed))
		a.stroke.sample(f)
		var pull:=maxf(0.0,f.pull_left-between)/Game.DEVIL_RUN
		var remaining:=0.0
		if pull>0:
			var sink:=f.p+f.pull_vector*(1.0-Game.pull_progress(1.0-f.pull_left/Game.DEVIL_RUN))
			remaining=maxf(0.0,(sink-a.position).dot(f.impact_dir))
			impact.demon_target(f.id,a.position,sink,1.0-pull)
		var strain:=smoothstep(0.04,0.48,pull)*(1-smoothstep(0.70,1.0,pull))
		a.set_pull(f.impact_dir,strain,f.carrying>=0,1.0-pull if pull>0 else -1.0,remaining)
		ices[f.id].update_ice(a.position,f.frozen,f.carried_by>=0,f.ice_flight>0,dt)
		a.animate_pose(0.0 if f.hitstop>0 or f.frozen>0 else dt, forward, 0 if pull>0 or f.frozen>0 else minf(10.0, Game.flat(f.v).length()), not f.grounded, fist, f.hand,
			maxf(0.0,maxf((f.dash-between)/0.145,(f.lunge-between)/0.22)), maxf(0,f.flash-between)/Game.HIT_TIME, f.power, reach,
			false, 1.0 if shield.visible else 0.0, f.diving, _recoil[f.id], dt, windup,f.impact_dir,progress,_glove_target(f,dt),f.punch_pending,
			f.cast_pending,f.dive_windup,f.dive_recovery,f.hitstop>0,f.frozen>0.)
		_show_reaction(a,f,dt)
		a.scale = Vector3.ONE * smoke.flight_scale(f.id)
		_swing[f.id]=Vector2(fist,rocket)
		if shield.visible:
			shield.position = a.position+Vector3.UP
			shield.rotation.y = atan2(forward.x,forward.z)
			shield.scale = Vector3.ONE * (1.0+f.parry*0.68)
		if shadows[f.id].visible:
			var s := shadows[f.id]
			_ground(s, a.position, 0.054)
			s.scale = Vector3.ONE * clampf(1.0 - (a.position.y-s.position.y)*0.14, 0.45, 1.0)
			if f.id == me:
				_ground(focus_ring, a.position, 0.08)
	_finish_gloves(dt,subframe)
	# Keep the first pool for the usual one-caster case. Additional casters
	# allocate a pool only on their first cast, then reuse it.
	poison.update_clouds(game,dt)
	for i in range(1, game.clouds.size()):
		var owner := game.clouds[i].owner
		if not _other_clouds.has(owner):
			var field := Poison.new()
			add_child(field)
			_other_clouds[owner] = field
	for owner in _other_clouds:
		var field: Poison = _other_clouds[owner]
		if not game.clouds.is_empty() and game.clouds[0].owner == owner:
			if field.visible:
				field.clear_all()
		else:
			field.update_clouds(game,dt,owner)
	for i in goodies.size():
		var d := game.drops[i]
		var view := goodies[i]
		if d.delay > 0:
			view.visible = false
		elif not view.visible or view.kind_id != d.kind or view.position.distance_squared_to(d.p) > 0.001:
			view.visible = true
			view.position = d.p
			view.setup(d.kind, _normal(d.p))
	for i in projectiles.size():
		projectiles[i].visible = i < game.bombs.size()
		hazards[i].visible = i < game.bombs.size()
		if i < game.bombs.size():
			var b := game.bombs[i]
			if hazards[i].position.distance_squared_to(b.end) > 0.0001 or not hazards[i].mesh is ImmediateMesh:
				_warning_ring(hazards[i], b.end)
			var remaining := Game.BOMB_FUSE-b.age
			hazards[i].visible = remaining>1. or cos(remaining*TAU*7.0)>-0.55

func _stop_punch(f:Game.Fighter, a:Face) -> void:
	# Resolve only after every face has its final world transform. A defender
	# may be crouching, airborne, squashed by the blow, or above the striker.
	var impact:=not f.punch_pending and f.fist>=Game.RETURN_TIME-.001
	var point:=f.p+Vector3.UP+f.strike_offset
	var direct:=f.strike_angle<=0.
	var primary:Face
	if impact and not f.strike_bomb:
		var closest:=1.15*1.15 if direct else .05
		for g in game.players:
			if g==f or not g.active or g.dead>0.:
				continue
			var dist:=point.distance_squared_to(g.p+Vector3.UP)
			if dist<closest and (not direct or (g.p-f.p).dot(f.facing)>.0):
				closest=dist
				primary=avatars[g.id]
	if f.strike_bomb and impact:
		var radius:=Pickup.BOMB_SIZE
		# The fuse keeps ticking during hit-stop. Follow the first few
		# centimetres of travel, then let the returning hand lose contact.
		for ball in game.bombs:
			if ball.owner==f.id and ball.reflected_at>=0. and ball.point(0.).distance_squared_to(point)<.01:
				point=ball.position()
				radius=BombView.radius(ball.age)
				break
		a.stop_glove_at_ball(f.hand,point,radius,true)
	elif primary:
		a.stop_glove(f.hand,primary._head,true)
	else:
		a.stop_glove(f.hand,null,false)
	for g in game.players:
		if g==f or not g.active or g.dead>0. or avatars[g.id]==primary:
			continue
		var head:=avatars[g.id]._head
		if a.fist_position(f.hand).distance_squared_to(head.global_position)<3.24:
			a.stop_glove(f.hand,head,false)
	for ball in game.bombs:
		if a.fist_position(f.hand).distance_squared_to(ball.position())<1.69:
			a.stop_glove_at_ball(f.hand,ball.position(),BombView.radius(ball.age),false)


func _finish_gloves(dt:float,subframe:float) -> void:
	for f in game.players:
		if not f.active or f.dead>0.:
			continue
		var a:=avatars[f.id]
		var tool:=hammers[f.id]
		var between:=subframe if f.hitstop<=0. else .0
		var fist:=_swing[f.id].x
		var rocket:=_swing[f.id].y
		var forward:=view_forward() if f.id==me and Game.can_turn(f) else f.facing
		var kicking:=f.strike_kick and f.fist>0.
		if kicking:
			var point:=f.p+Vector3.UP+f.strike_offset
			for ball in game.bombs:
				var contact:=not f.punch_pending and f.fist>=Game.RETURN_TIME-.001 and ball.owner==f.id and ball.point(0.).distance_squared_to(point)<.01
				a.stop_foot_at_ball(f.hand,ball.position(),BombView.radius(ball.age),contact)
		elif fist>0. and f.strike_delay>0.:
			_stop_punch(f,a)
		var origin := a.position+Vector3.UP*0.83+Vector3(forward.z,0,-forward.x)*f.hand*0.79
		var strong := f.strike_kind>0 or (f.combo==3 and f.combo_left>0.0) or rocket>0
		var bend := Vector3(0.51*f.hand,0.51,0.0) if rocket>0 else a.stroke.bend
		if kicking:
			origin.y=a.position.y+.25
			bend=Vector3(.30*f.hand,.22,.04)
		var tip:=a.foot_position(f.hand) if kicking else a.fist_position(f.hand)
		ink.sample(f.id,origin,tip,forward,f.hand,maxf(fist,rocket),strong,dt,bend,a._head.global_position,f.skin)
		if tool.visible:
			# Swing the handle over the crown into the next striking hand
			# during recovery. Never teleport the hammer across the face.
			var swap := 1.0-smoothstep(0.0,Game.RETURN_TIME,maxf(0.0,f.fist-between))
			var grip := a.fist_position(f.hand).lerp(a.fist_position(-f.hand),swap)
			grip += Vector3.UP*(1.14*sin(PI*swap))
			var side := Vector3(forward.z,0,-forward.x)*f.hand*(1.0-2.0*swap)
			var shaft := (Vector3.UP*(1.2-fist) + side*0.64 + forward*(1.2*fist-0.18-f.power)).normalized()
			tool.position = grip + shaft * 0.50
			tool.basis = Basis(Quaternion(Vector3(1,1,0).normalized(), shaft))
			tool.scale = Vector3.ONE * 1.28

func _warning_ring(node: MeshInstance3D, location: Vector3) -> void:
	# Bend the fuse warning onto the hills, once per bomb.
	node.position = location
	var band := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color("ff5134")
	var radius := Game.BLAST_RADIUS
	band.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, mat)
	for i in 73:
		var a := TAU*i/72.0
		for r in [radius,radius-0.11]:
			var p: Vector3 = location + Vector3(cos(a),0,sin(a))*r
			p.y = Cover.floor_at(p,location.y+0.4)+0.065
			band.surface_add_vertex(p-location)
	band.surface_end()

	node.mesh = band

func _local_effect(cue: int, at: Vector3, who: int, value: int, victim:int) -> void:
	room.send_effect(cue, at, who, value, victim)
	_effect(cue, at, who, value, victim)

func _effect(cue: int, at: Vector3, who: int, value: int, victim:int) -> void:
	if cue==Game.MILESTONE:
		_announce(who,value)
		return
	var f := game.players[who]
	var close := at.distance_to(game.players[me].p) < 3.2
	var involved:=who==me or victim==me
	var volume := 1.0 if involved else (0.32 if close else 0.075)
	var sound:String=CUES[cue]
	var force := 0
	var direction := f.dash_dir if cue==Game.RUSH else f.facing
	var contact := at
	if cue==Game.HIT and victim>=0:
		var target := game.players[victim]
		var launch := not target.cast_pending and (target.v.length()>28.0 or target.hp>=120)
		var heavy := value>=24 or (f.fist>0 and (f.strike_kind!=0 or f.combo==3)) or target.hitstop>0.06
		force = 3 if launch else (2 if heavy else 1)
		var axis := Game.flat(at-f.p)
		if not axis.is_zero_approx():
			direction = axis.normalized()
		contact -= (at-f.p-Vector3.UP).normalized()*.62
		if force>=2:
			sound="heavy"
			if involved:
				hit_frame.punch(contact,Face.tint(f.skin),1.0 if launch else .78,.32 if launch else .22)
			if not target.cast_pending:
				smoke.launch(victim,at,f.skin,false)
	elif cue==Game.REFLECT:
		contact-=(at-f.p-Vector3.UP).normalized()*Pickup.BOMB_SIZE
	elif cue==Game.SPECIAL:
		sound=["shock","vortex","rocket","chill","bubble","charm"][f.skin]
	elif cue==Game.PIERCE and value<=0:
		sound="vortex"
	if sound!="" and (involved or close or cue in [Game.BOOM,Game.SPECIAL,Game.KNOCKOUT]):
		audio.play_cue(sound, volume)
	if cue<=Game.ICE_FORM:
		impact.burst(cue, contact, who, value, direction, victim, force)
	if cue==Game.PARRY and (who==me or value==me):
		hit_frame.punch(at, Color("ffdc3b"),.69,.19)
	elif cue==Game.PIERCE and value>0 and involved:
		hit_frame.punch(at, Face.tint(1),.61,.17)
	if involved or close:
		if cue==Game.STEP or cue==Game.SLAM:
			smoke.plant(at,Vector3.ZERO,1.43 if cue==Game.SLAM else 0.83)
			_air_time[who]=0
		elif cue==Game.RUSH or (f.grounded and (cue==Game.LUNGE or cue==Game.SWING)):
			smoke.plant(f.p,direction,1.16 if cue!=Game.SWING or value>0 else 0.64)
	match cue:
		Game.TOXIN:
			if involved or close:
				ui.float_text("毒 +%d%%"%value,at+Vector3.UP*1.05+view_forward().cross(Vector3.UP)*1.18,Color("c2ff43"))
		Game.ICE_GRAB:
			_lifts[victim]={"age":0.0,"start":avatars[victim].position}
		Game.ICE_THROW:
			if who==me:
				_kick=0.085
				_recoil[who]=0.87
		Game.ICE_BREAK:
			if who==me or close:
				_kick=maxf(_kick,0.075)
		Game.WINDUP:
			if f.skin==1 and who==me:
				_core_hits=0
			if who==me:
				report_time=0
		Game.SPECIAL:
			if f.skin==0 and (who==me or close):
				_wave_shake=0.75
			if who==me and f.skin==4:
				skill_report="毒雾  ·  已释放"
				report_time=0.80
				report_hits=1
		Game.PIERCE:
			if value>0:
				if who==me:
					_core_hits+=1
			elif involved:
				ui.float_text("吸入",at+Vector3.UP*1.66,Color("e3b9ff"))
			if involved and value>0:
				_kick=0.12
				_lens_kick=1.65
		Game.SKILL_RESULT:
			if who==me:
				var label:="命中 %d 人"%value
				if f.skin==1:
					label="吸入%d人 · 伤到%d人"%[value,_core_hits]
				if value==0:
					label="被打断" if victim==who else "未命中"
				skill_report=Game.SKILL_NAMES[f.skin]+"   "+label
				report_hits=value
				report_time=1.05
				if value>0 and value<game.player_count-1:
					_lens_kick=2.8 if f.skin==0 else maxf(1.6,_lens_kick)
					if f.skin==0:
						_wave_shake=1.0
			if value==game.player_count-1 and not _winner_seen and room.mode!=Room.GUEST:
				_begin_sweep(SWEEP_DURATION)
		Game.HIT:
			if involved or close:
				audio.play_cue("puff",volume*(1.0 if value>=20 else 0.83))
			if value>=10 and (value!=38 or f.fist>0):
				_recoil[who]=maxf(_recoil[who],1.0 if value>=24 or f.lunge>0 else 0.74)
			if victim==me or who == me:
				_kick = maxf(_kick, 0.047 if value < 24 else 0.115)
				_kick_axis = f.hand
			if who==me and value>=10:
				_lens_kick=maxf(_lens_kick,1.25 if value<24 else 2.35)
			if who==me:
				ui.float_text("+%d%%"%value, at + Vector3.UP * 0.85, Color("fff472"))
			elif victim==me:
				ui.float_text("+%d%%"%value, at + Vector3.UP*0.65 - view_forward().cross(Vector3.UP)*0.9, Color("ff937a"))
		Game.BLOCK,Game.PARRY,Game.REFLECT,Game.THROW,Game.SLAM:
			if cue in [Game.BLOCK,Game.PARRY]:
				_recoil[value]=1.0
			else:
				_recoil[who]=0.85
			if who==me:
				_kick=maxf(_kick,0.065 if cue==Game.BLOCK else 0.12)
				_lens_kick=maxf(_lens_kick,0.8 if cue==Game.BLOCK else 2.0)
				if cue!=Game.SLAM:
					var words := {Game.BLOCK:"格挡", Game.PARRY:"完美格挡", Game.REFLECT:"踢走炸弹" if f.strike_kick else "打偏炸弹", Game.THROW:"抓投"}
					ui.float_text(words[cue], at+Vector3.UP*1.65,Color("91ffff") if cue in [Game.PARRY,Game.BLOCK] else Color("fff59b"))
		Game.BOOM:
			if close:
				_kick = 0.16
		Game.TAKE:
			if who == me:
				ui.float_text("拿到"+ITEM_NAMES[value],at + Vector3.UP*1.10,Color("fff992"))
		Game.USE_ITEM:
			if who == me:
				ui.float_text(ITEM_TEXT[value], at + Vector3.UP * 1.0, Color("fff992"))
		Game.KNOCKOUT:
			smoke.launch(who,at+Vector3.UP*0.20,f.skin,true)
			if value==me or who==me:
				_launch_view=0.79
			if value == me:
				notice = ("斩杀了  " if victim==who else "击飞了  ") + player_name(who) + "！"
				notice_time = 1.55
				_kick = 0.12
			elif who == me:
				notice_time = 0
				_kick = 0.15


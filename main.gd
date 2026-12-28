extends Node3D

## Lets replay cameras compose the shot before view-aligned effects are drawn.
signal pose_sampled(dt: float)

const Land = preload("res://island.gd")
const Game = preload("res://match.gd")
const Face = preload("res://fighter_view.gd")
const Pickup = preload("res://pickup_view.gd")
const Room = preload("res://room.gd")
const NameFont = preload("res://name_font.gd")
const PanelUI = preload("res://interface.gd")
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
const ITEM_TEXT := ["炸弹投出！", "闪电加速", "恢复生命", "重锤出击"]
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
var _name_font := NameFont.new()
var ices:Array[Ice]=[]
var exits:Array[ExitTrail]=[]
var _core_hits:=0
var _finish_delay:=0.0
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
var projectiles: Array[Node3D] = []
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
var arm := 6.85
var _pivot_y := 0.0
var _rise := 0.0
var _reset_orbit := false
var _waiting_peer_frame := -1
var _was_dead := false
var _automated := false
var _web := OS.has_feature("web")
var _lock_deadline := 0
var _count := 3
var _net_frame := 0
var _loaded := false
var show_fps := false
var sensitivity := 1.0
var settings_path := "user://controls.cfg"
var _lens_kick := 0.0
var _display_zoom := 0.0
var _snapshot_id := -1
var _snapshot_time := 0.0
var _kick_axis := 1.0
var _recoil := PackedFloat32Array()
var _contact_point:=PackedVector3Array()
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
		var saved:Variant = cfg.get_value("mouse","sensitivity",1.0)
		if saved is float or saved is int:
			set_sensitivity(float(saved),false)

func _ready() -> void:
	Engine.max_fps = 144
	_automated = get_tree().get_script() != null or DisplayServer.get_name()=="headless"
	if _automated:
		settings_path = "user://test_controls_%d.cfg" % OS.get_process_id()
	load_sensitivity()
	add_child(stage)
	add_child(forts)
	add_child(poison)
	add_child(camera)
	camera.current = true
	camera.near = 0.15
	camera.far = 180
	room.game = game
	room.name = "Room"
	add_child(room)
	room.assigned.connect(_assigned)
	room.lost.connect(_disconnected)
	room.started.connect(_start)
	room.effect.connect(_effect)
	room.roster_changed.connect(_apply_fighters)
	room.nickname = nickname
	game.effect.connect(_local_effect)
	add_child(audio)
	add_child(impact)
	add_child(ink)
	add_child(smoke)
	_air_time.resize(Game.COUNT)
	add_child(guide)
	add_child(telegraph)
	_recoil.resize(Game.COUNT)
	_contact_point.resize(Game.COUNT)
	var shell := _guard_shell()
	for i in Game.COUNT:
		var view := Face.new()
		add_child(view)
		view.setup(i)
		avatars.append(view)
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
		var icon := Pickup.make_icon(0)
		add_child(icon)
		icon.rotation.x = -0.59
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
		_preview_island()
		_name_font.attach(ui.font)
		_name_font.include_text(nickname)
		ui.nickname.text_changed.connect(_name_font.include_text)
	_home()
	_loaded = true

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
	for i in Game.COUNT:
		ices[i].clear_all()
		exits[i].visible=false
		avatars[i].set_pull(Vector3.ZERO,0.0,false)
	poison.clear_all()
	for field: Poison in _other_clouds.values():
		field.clear_all()
	smoke.clear_all()
	hit_frame.clear_all()
	_air_time.fill(0.0)
	_launch_view = 0.0
	_core_hits=0
	_finish_delay=0.0
	announcement=""
	announcement_time=0
	announcement_actor=-1
	announcement_points=0
	_carry_camera=0.0
	_lifts.clear()

func _home() -> void:
	if room.mode != Room.SINGLE and not room.connecting:
		me = room.preferred
	room.close()
	_clear_combat()
	forts.visible = false
	guide.visible = false
	telegraph.visible=false
	_mouse(false)
	knockouts.clear()
	camera.h_offset = 0.0
	camera.v_offset = 0.0
	game.active = false
	page = "home"
	popup = ""
	status = ""
	notice_time = 0
	_keys = 0
	_kick = 0
	impact.clear_all()
	ink.clear_all()
	ui.clear_transient()
	for node in goodies + projectiles + hazards + hammers + shields:
		node.visible = false
	camera.position = Vector3(0, 5.25, 9.95)
	camera.look_at(Vector3(0, 1.37, 0.0))
	camera.fov = 37
	_select(me)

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
	game.reset(me)
	game.active = false
	room.apply_roster()
	local_ip = "" if room.online else Room.addresses()
	status = ""
	ui.update_field()
	if _backdrop:
		# Draw the roster before warming the arena for the first online match.
		RenderingServer.frame_post_draw.connect(_show_island, CONNECT_ONE_SHOT|CONNECT_DEFERRED)

func _apply_fighters() -> void:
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
		if f.id != slot and _base_name(f.id) == label:
			return label + " #" + str(slot+1)
	return label

func _rename() -> void:
	if page != "lobby":
		return
	var label := Room.clean_name(ui.nickname.text)
	ui.nickname.text = label
	if label != nickname:
		nickname = label
		var cfg := ConfigFile.new()
		cfg.load(settings_path)
		cfg.set_value("player","nickname",nickname)
		if cfg.save(settings_path) != OK:
			push_warning("Nickname is available for this session only")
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
	if page == "lobby" and room.mode == Room.HOST:
		_rename()
	_clear_combat()
	page = "game"
	ui.update_field()
	forts.visible = true
	_melee = 0.0
	_lens_kick = 0
	_display_zoom = 0
	_snapshot_id = -1
	_snapshot_time = 0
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
	popup = ""
	game.reset(me)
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
	arm = 6.85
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
		announcement_duration=1.20
		_finish_delay=announcement_duration
	elif points==Game.LIMIT-1:
		announcement=player_name(id)+"  进入赛点！"
		audio.play_cue("go",0.84)
	else:
		announcement=player_name(id)+"  先拔头筹！"
		audio.play_cue("pickup",1.0)
	announcement_time=announcement_duration
	notice_time=0

func _finish() -> void:
	_mouse(false)
	guide.visible = false
	page = "over"
	popup = ""
	_keys = 0
	audio.play_cue("win" if me == game.winner else "lose")

func _mouse(capture: bool) -> void:
	if not _automated:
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
	var f := game.players[me]
	var target := game._nearest(f,36.0,0.85)
	if target >= 0:
		var dir := game.players[target].p - f.p
		yaw = atan2(dir.x,-dir.z)
		pitch = clampf(0.32 - 0.5 * atan2(dir.y, Game.flat(dir).length()+1.0),0.05,0.70)

func _input(event: InputEvent) -> void:
	if not _loaded:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var code: Key = event.keycode
		if ui.nickname.has_focus():
			if code == KEY_ESCAPE:
				ui.nickname.release_focus()
			return
		if code == KEY_F11:
			activate("screen")
		elif code == KEY_F3:
			show_fps = not show_fps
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
		elif popup == "":
			if page == "home":
				if code == KEY_A or code == KEY_LEFT:
					activate("prev")
				elif code == KEY_D or code == KEY_RIGHT:
					activate("next")
				elif code == KEY_ENTER or code == KEY_SPACE:
					activate("play")
			elif code == KEY_ENTER and page in ["over","lobby"] and room.mode != Room.GUEST:
				activate("play")
	if page != "game" or popup != "" or (_web and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED):
		return
	if event is InputEventMouseMotion:
		var motion: Vector2 = event.screen_relative if not _automated else event.relative
		yaw = wrapf(yaw + motion.x*0.0034*sensitivity, -PI, PI)
		pitch = clampf(pitch + motion.y*0.0026*sensitivity, -0.13, 1.06)
		return
	if event is InputEventKey and not event.echo:
		match event.physical_keycode:
			KEY_J:
				_keys |= Game.DOWN if event.pressed else Game.UP
			KEY_K, KEY_SHIFT:
				if event.pressed:
					_keys |= Game.DASH
			KEY_SPACE:
				if event.pressed:
					_keys |= Game.JUMP
			KEY_E:
				if event.pressed:
					_keys |= Game.USE
			KEY_F:
				if event.pressed:
					_keys |= Game.PICK
			KEY_Q:
				if event.pressed:
					_face_closest()
			KEY_R,KEY_L:
				if event.pressed:
					_keys |= Game.SKILL
			KEY_C:
				_keys |= Game.GUARD_DOWN if event.pressed else Game.GUARD_UP
			KEY_G:
				if event.pressed:
					_keys |= Game.THROW_BTN
			KEY_CTRL:
				if event.pressed:
					_keys |= Game.DIVE
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_keys |= Game.DOWN if event.pressed else Game.UP
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_keys |= Game.DASH
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			_keys |= Game.GUARD_DOWN if event.pressed else Game.GUARD_UP
		elif event.button_index == MOUSE_BUTTON_XBUTTON1 and event.pressed:
			_keys |= Game.THROW_BTN
		elif event.button_index == MOUSE_BUTTON_XBUTTON2 and event.pressed:
			_keys |= Game.DIVE
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			arm = maxf(4.8,arm-0.5)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			arm = minf(9.5,arm+0.5)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and _loaded and page == "game" and popup == "" and not _automated:
		activate("pause")

func activate(action: String) -> void:
	status = ""
	if action != "mute":
		audio.play_cue("click", 0.65)
	match action:
		"prev":
			_select(me - 1)
		"next":
			_select(me + 1)
		"play":
			if room.mode != Room.GUEST:
				_start()
		"rename":
			_rename()
		"online", "lan", "help", "pause", "settings":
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
				_lobby()
			else:
				status = "无法创建房间，端口可能已占用"
		"join":
			var ip: String = ui.ip.text.strip_edges()
			if room.join(ip, me) == OK:
				popup = "connecting"
			else:
				status = "请输入有效的房主 IP 地址"
		"back":
			popup = "pause" if popup=="help" and page=="game" else ""
		"home":
			_home()
		"mute":
			audio.muted = not audio.muted
			if not audio.muted:
				audio.play_cue("click")
		"screen":
			var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
		"quit":
			get_tree().quit()
		_:
			if action.begins_with("skin"):
				var skin := int(action.right(1))
				if page == "lobby":
					room.select_fighter(skin,nickname)
					_home_pop = 0.32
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
		var steer := float(Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_LEFT))
		var tilt := float(Input.is_key_pressed(KEY_DOWN)) - float(Input.is_key_pressed(KEY_UP))
		yaw = wrapf(yaw+steer*dt*3.65,-PI,PI)
		pitch = clampf(pitch+tilt*dt*1.9,-0.13,1.06)
		var side := float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
		var ahead := float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))
		var forward := view_forward()
		dir = (forward*ahead + forward.cross(Vector3.UP)*side).normalized()
	if room.mode == Room.GUEST:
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
	if game.winner>=0 and room.mode==Room.GUEST and announcement_points!=Game.LIMIT:
		_announce(game.winner,Game.LIMIT)
	if game.winner >= 0 and finale<=0 and _finish_delay<=0:
		_finish()

func _process(dt: float) -> void:
	t += dt
	# Esc may be consumed by the browser when it releases pointer lock.
	if _web and page == "game" and popup == "" and Time.get_ticks_msec() > _lock_deadline:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			activate("pause")
	notice_time = maxf(0, notice_time - dt)
	var frozen := page == "game" and popup != "" and room.mode == Room.SINGLE
	impact.process_mode = Node.PROCESS_MODE_DISABLED if frozen else Node.PROCESS_MODE_INHERIT
	if page == "home" or page == "lobby":
		_showcase(dt)
	elif not frozen:
		_finish_delay=maxf(0.0,_finish_delay-dt)
		announcement_time=maxf(0.0,announcement_time-dt)
		finale=maxf(0,finale-dt)
		report_time=maxf(0,report_time-dt)
		_update_world(dt)
		_update_camera(dt)
		pose_sampled.emit(dt)
		hit_frame.advance(dt,camera)
		ink.advance(dt,camera)
		smoke.advance(dt,camera)
	ui.queue_redraw()

func _update_camera(dt: float) -> void:
	var f := game.players[me]
	var follow := avatars[me].position if f.dead <= 0 else f.p
	if f.dead>0 and knockouts.has(me):
		var fly:=clampf((float(knockouts[me])-0.10)/0.83,0.0,1.0)
		follow+=f.ko_dir*fly*5.8+Vector3.UP*fly*6.6
	var target_y := maxf(follow.y + 1.08, 0.18)
	var snap := _reset_orbit or dt == 0.0
	_reset_orbit = false
	_pivot_y = target_y if snap else lerpf(_pivot_y,target_y,1.0-exp(-dt*14.0))
	_pivot_y = clampf(_pivot_y, target_y-0.68, target_y+0.68)
	var pivot := Vector3(follow.x,_pivot_y,follow.z)
	var ahead := view_forward()
	_carry_camera=lerpf(_carry_camera,1.0 if f.carrying>=0 else 0.0,1-exp(-dt*12))
	pivot+=Vector3.UP*_carry_camera*0.72
	var running:=Game.devil_running(f)
	var lag:= -f.facing*minf(1.0,f.travel*0.32) if running else Vector3.ZERO
	_devil_follow=_devil_follow.lerp(lag,1.0-exp(-dt*15.0))
	pivot+=_devil_follow
	var drama:=smoothstep(0.0,0.42,finale)*(1.0-smoothstep(0.60,0.76,finale))
	if finale>0.0:
		var focal:=avatars[finale_owner].position+Vector3.UP
		pivot=pivot.lerp(focal,drama*0.60)
	# Keep the player low in the frame. Look over the near ridge even when
	# backing into a hill, by raising the entire sight line, never clipping it.
	var near := 0.0
	for g in game.players:
		if g.id == me or g.dead>0:
			continue
		var dist := Game.flat(g.p-f.p).length()
		near = maxf(near,1.0-smoothstep(2.0,5.4,dist))
	_melee = lerpf(_melee,near,1-exp(-dt*5.8))
	var angle := minf(1.49,pitch+0.195+0.23*_melee+0.22*drama)
	var boom := (-ahead * cos(angle) + Vector3.UP * sin(angle)) * (arm+_melee*0.95+drama*3.55)
	boom += ahead.cross(Vector3.UP)*(1.10+_carry_camera*2.4)
	var lift := 0.0
	for i in range(2, 19):
		var portion := i/18.0
		var p := pivot + boom * portion
		if Game.flat(p).length_squared() > Land.RADIUS*Land.RADIUS:
			continue
		var extra := (Game.level(p) + 0.38 - p.y) / portion
		lift = maxf(lift,extra)
	_rise = lift if snap else maxf(lift,lerpf(_rise,lift,1-exp(-dt*8)))
	boom.y += _rise
	camera.position = pivot + boom
	camera.look_at(pivot+ahead.cross(Vector3.UP)*(0.42+_carry_camera*1.22),Vector3.UP)
	camera.rotate_object_local(Vector3.RIGHT,0.185-0.154*drama)
	for i in Forts.BLOCKS.size():
		var box: AABB = Forts.BLOCKS[i]
		var obscures := box.grow(0.25).intersects_segment(camera.position,pivot) != null
		forts.set_obscured(i,obscures)
	# Alter presentation only. Never feed recoil back into aim or mouse input.
	var zoom:=maxf(f.dash,minf(f.lunge,0.15))*18.0 - _lens_kick + 3.0*_devil_follow.length()+2.8*drama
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
	guide.visible = f.dead<=0 and page=="game" and f.cast<=0.065 and f.frozen<=0 and f.pull_left<=0 and f.carrying<0 and finale<=0.2 and Game.flat(f.p).length() < Land.RADIUS
	if guide.visible:
		guide.update_guide(game,f,ahead,throw_distance())
	telegraph.visible=page=="game" and f.dead<=0 and finale<=0.2
	if telegraph.visible:
		telegraph.update(game,me)
	for item in goodies:
		if item.visible:
			item.face_camera(camera)
	for i in game.bombs.size():
		projectiles[i].look_at(camera.position, Vector3.UP, true)
		projectiles[i].rotate_object_local(Vector3.BACK, -game.bombs[i].age * TAU * 1.5)

func _glove_target(f:Game.Fighter,dt:float) -> Vector3:
	# The end of a close punch should be the opponent's near cheek, not a
	# point several metres through their head. This affects only the glove.
	if f.fist<=0:
		_contact_point[f.id]=Vector3.ZERO
		return Vector3.ZERO
	if f.punch_pending or f.fist>=Game.RETURN_TIME-0.001:
		var target:=f.facing*(f.strike_reach-0.82)+Vector3.UP*0.96
		var best:=INF
		for g in game.players:
			if not Game.in_sector(f,g,f.strike_kind,f.facing):
				continue
			var delta:=g.p-f.p
			var offset:=Game.flat(delta)
			var dir:=offset.normalized()
			var cost:=offset.length()+1.45*(1.0-dir.dot(f.facing))
			if cost<best:
				best=cost
				target=dir*maxf(0.78,offset.length()-0.76)
				target.y=0.96+clampf(delta.y*0.77,-0.72,1.19)
		var old:=_contact_point[f.id]
		if old.is_zero_approx() or not f.punch_pending:
			if not (best==INF and f.hitstop>0 and not old.is_zero_approx()):
				_contact_point[f.id]=target
		else:
			_contact_point[f.id]=old.lerp(target,1.0-exp(-dt*46.0))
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
		_snapshot_time=minf(_snapshot_time+dt,1.0/30)
	return _snapshot_time

func _local_position(f:Game.Fighter,between:float) -> Vector3:
	if between<=0 or f.carried_by>=0:
		return f.p
	var pos:=f.p+(f.v+f.recoil_velocity)*between
	if Game.devil_running(f):
		# The dash uses its own cosine curve and intentionally has zero v.
		var age:=f.cast_length-f.cast-Game.DEVIL_START+1.0/60
		var u:=clampf((age+between)/Game.DEVIL_RUN,0,1)
		var next:=f.travel_limit*(0.5-0.5*cos(u*PI))
		pos=f.p+f.facing*maxf(0,next-f.travel)
		pos=Game.flat(pos).limit_length(Land.RADIUS-0.12)+Vector3.UP*f.p.y
	elif f.pull_left>0:
		var u:=1.0-f.pull_left/Game.DEVIL_RUN
		var v:=u+between/Game.DEVIL_RUN
		pos=f.p+f.pull_vector*(Game.pull_progress(v)-Game.pull_progress(u))+Vector3.UP*f.v.y*between
	pos=Cover.resolve(f.p,pos)
	if f.grounded:
		var y:=Cover.floor_at(pos,f.p.y+0.2,0.24)
		if absf(y-f.p.y)<0.52:
			pos.y=y
	return pos

func _update_world(dt: float) -> void:
	ui.update_health(game,dt)
	var subframe:=_pose_offset(dt)
	for f in game.players:
		var a := avatars[f.id]
		a.set_invulnerability(f.hitstop,f.shield,f.dash)
		_recoil[f.id]=maxf(0,_recoil[f.id]-dt/0.16)
		a.visible = f.dead <= 0
		if not a.visible:
			_recoil[f.id]=0
			_air_time[f.id]=0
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
		if room.mode == Room.GUEST and a.position.distance_squared_to(f.p)<12 and dt>0 and f.hitstop<=0:
			var predict:=Vector3.ZERO
			if f.hitstop<=0 and f.carried_by<0:
				var lead:=0.020 if f.id==me else 0.012
				if f.punch_pending:
					lead*=smoothstep(0.0,0.07,f.fist-Game.RETURN_TIME)
				predict=f.v*lead
			a.position=a.position.lerp(f.p+predict,1.0-exp(-dt*(62.0 if f.hitstop>0 else 42.0)))
		else:
			a.position=_local_position(f,between)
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
			f.cast_pending,f.dive_windup,f.dive_recovery,f.hitstop>0)
		var origin := a.position+Vector3.UP*0.83+Vector3(forward.z,0,-forward.x)*f.hand*0.79
		var strong := f.strike_kind>0 or (f.combo==3 and f.combo_left>0.0) or rocket>0
		var bend := Vector3(0.51*f.hand,0.51,0.0) if rocket>0 else a.stroke.bend
		ink.sample(f.id,origin,a.fist_position(f.hand),forward,f.hand,maxf(fist,rocket),strong,dt,bend,a._head.global_position,f.skin)
		if shield.visible:
			shield.position = a.position+Vector3.UP
			shield.rotation.y = atan2(forward.x,forward.z)
			shield.scale = Vector3.ONE * (1.0+f.parry*0.68)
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
		if shadows[f.id].visible:
			var s := shadows[f.id]
			_ground(s, a.position, 0.054)
			s.scale = Vector3.ONE * clampf(1.0 - (a.position.y-s.position.y)*0.14, 0.45, 1.0)
			if f.id == me:
				_ground(focus_ring, a.position, 0.08)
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
			projectiles[i].position = b.position()
			if hazards[i].position.distance_squared_to(b.end) > 0.0001 or not hazards[i].mesh is ImmediateMesh:
				_warning_ring(hazards[i], b.end)
			hazards[i].visible = b.age < 0.46 or sin(b.age * 70.0) > -0.48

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
		var lethal := target.hp<=0 or (room.mode==Room.GUEST and target.hp<=value and target.flash<=0)
		var heavy := value>=24 or (f.fist>0 and (f.strike_kind!=0 or f.combo==3)) or target.hitstop>0.06
		force = 3 if lethal else (2 if heavy else 1)
		var axis := Game.flat(at-f.p)
		if not axis.is_zero_approx():
			direction = axis.normalized()
		contact -= direction*0.58
		if force>=2:
			sound="heavy"
			if involved:
				hit_frame.punch(contact,Face.tint(f.skin),1.0 if lethal else .78,.32 if lethal else .22)
			if not lethal and (involved or close):
				smoke.launch(victim,at,f.skin,false)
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
				ui.float_text("毒 −%d"%value,at+Vector3.UP*1.05+view_forward().cross(Vector3.UP)*1.18,Color("c2ff43"))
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
				if value>0:
					_lens_kick=2.8 if f.skin==0 else maxf(1.6,_lens_kick)
					if f.skin==0:
						_wave_shake=1.0
			if value==Game.COUNT-1:
				finale_owner=who
				finale=0.76
				_wave_shake=0.95
				_lens_kick=4.0
				audio.play_cue("shock",1.0)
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
				ui.float_text(str(value), at + Vector3.UP * 0.85, Color("fff472"))
			elif victim==me:
				ui.float_text("−"+str(value), at + Vector3.UP*0.65 - view_forward().cross(Vector3.UP)*0.9, Color("ff937a"))
		Game.BLOCK,Game.PARRY,Game.REFLECT,Game.THROW,Game.SLAM:
			if cue in [Game.BLOCK,Game.PARRY]:
				_recoil[value]=1.0
			else:
				_recoil[who]=0.85
			if who==me:
				var words := {Game.BLOCK:"格挡", Game.PARRY:"完美格挡", Game.REFLECT:"打回炸弹", Game.THROW:"抓投", Game.SLAM:"下砸"}
				_kick=maxf(_kick,0.065 if cue==Game.BLOCK else 0.12)
				_lens_kick=maxf(_lens_kick,0.8 if cue==Game.BLOCK else 2.0)
				var height := 1.2 if cue==Game.SLAM else 1.65
				ui.float_text(words[cue], at+Vector3.UP*height,Color("91ffff") if cue in [Game.PARRY,Game.BLOCK] else Color("fff59b"))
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
			_finish_delay=maxf(_finish_delay,1.04)
			smoke.launch(who,at+Vector3.UP*0.20,f.skin,true)
			if value==me or who==me:
				_launch_view=0.79
			if value == me:
				notice = "击飞了  " + player_name(who) + "！"
				notice_time = 1.55
				_kick = 0.12
			elif who == me:
				notice_time = 0
				_kick = 0.15


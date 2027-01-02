extends Control
## Root UI canvas in the 1440 x 810 design viewport.
## Owns form controls, font/style/map caches, input hit-testing, and shared
## vector drawing primitives; delegates screen composition to view modules.

const Visuals = preload("res://scripts/fighter/hero_visual_registry.gd")
const IceProjection = preload("res://scripts/guides/ice_projection.gd")
const Game = preload("res://scripts/sim/match.gd")
const HexTournament = preload("res://scripts/sim/hex_tournament.gd")
const Forts = preload("res://scripts/sim/fort_geo.gd")
const HudView = preload("res://scripts/ui/hud_view.gd")
const LobbyView = preload("res://scripts/ui/lobby_view.gd")
const ModalsView = preload("res://scripts/ui/modals_view.gd")
const AugmentDraftView = preload("res://scripts/ui/augment_draft_view.gd")

const IslandSkin = preload("res://scripts/ui/island_skin.gd")
const INK := IslandSkin.INK
const BLUE := IslandSkin.BLUE
const PAPER := IslandSkin.PAPER
const LEMON := IslandSkin.LEMON
const AQUA := IslandSkin.AQUA
const CORAL := IslandSkin.CORAL
const DIM := Color("092f4a99")
const SHADE := IslandSkin.SHADE
const C := Vector2(720, 405)
const TRACK_LEFT := 468.0
const TRACK_RIGHT := 972.0
const STEP_COUNT := 56  # 0.20 through 3.00 in 0.05 increments.
const JOIN_CENTER := Vector2(1032, 462)
const JOIN_WIDTH := 394.

var root: Node
var ip := LineEdit.new()
var code := preload("res://scripts/ui/room_digits.gd").new()
var hero_search := LineEdit.new()
var skill_body := RichTextLabel.new()
var nickname := LineEdit.new()
var font: Font
var heavy := FontVariation.new()
var labels := {}
var hits := {}
var buttons := {}
var pops: Array[Dictionary] = []
var pulse := PackedFloat32Array()
var point_age := PackedFloat32Array()
var hovered := ""
var home_choice := "solo"
var _rendered_page := ""
var _rendered_popup := ""
var _last_click := ""
var pressed := ""
var circle := PackedVector2Array()
var is_web := OS.has_feature("web")
var map_texture: ImageTexture
var radar := Sprite2D.new()

var _hp := PackedInt32Array()
var _indices := PackedInt32Array()
var _glint: GradientTexture1D
var _gold_star: ImageTexture
var _native_names: JavaScriptObject
var _name_callback: JavaScriptObject
var _copy_done: JavaScriptObject
var _copy_failed: JavaScriptObject
var _native_search: JavaScriptObject
var _search_callback: JavaScriptObject

var _hud := HudView.new()
var _lobby := LobbyView.new()
var _modals := ModalsView.new()
var _draft := AugmentDraftView.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# The small map and HUD faces are drawn down to 24 pixels.
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	map_texture = _bake_map()
	_hud.setup_radar(radar, map_texture)
	add_child(radar)
	if is_web:
		font = load("res://assets/fonts/IslandSC.ttf") as Font
	else:
		var system := SystemFont.new()
		system.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans SC", "SimHei"])
		system.font_weight = 800
		font = system
	heavy.base_font = font
	heavy.variation_embolden = 0.18
	for i in 48:
		var p := Vector2.from_angle(TAU * i / 48.0)
		circle.append(p)
		if i >= 2:
			_indices.append_array(PackedInt32Array([0, i - 1, i]))
	_setup_form_fields()


func _setup_form_fields() -> void:
	for field in [ip, hero_search, nickname]:
		add_child(field)
		field.visible = false
		field.size = Vector2(JOIN_WIDTH, 66)
		field.position = JOIN_CENTER - field.size * .5
		field.add_theme_font_override("font", font)
		field.add_theme_font_size_override("font_size", 25)
		field.add_theme_color_override("font_color", INK)
		field.add_theme_color_override("caret_color", INK)
		field.add_theme_color_override("font_placeholder_color", Color("647997"))
		field.add_theme_color_override("selection_color", BLUE)
		field.add_theme_color_override("font_selected_color", PAPER)
		for state in ["normal", "focus"]:
			var style := StyleBoxFlat.new()
			style.bg_color = Color("edf6ff")
			style.set_corner_radius_all(17)
			style.set_border_width_all(3)
			style.border_color = BLUE if state == "focus" else Color("a7bfdf")
			style.content_margin_left = 16
			style.content_margin_right = 16
			field.add_theme_stylebox_override(state, style)
	ip.alignment = HORIZONTAL_ALIGNMENT_CENTER
	ip.max_length = 45
	ip.placeholder_text = "输入房主 IP"
	ip.text_changed.connect(func(_s: String) -> void: root.status = "")
	ip.text_submitted.connect(func(_s: String) -> void: root.activate("join"))
	add_child(code)
	code.hide()
	code.position = Vector2(776, 371)
	code.font = heavy
	code.text_submitted.connect(func(_s: String) -> void: root.activate("online_join"))
	code.text_changed.connect(func(_s: String) -> void: root.status = "")
	code.paste_failed.connect(func() -> void: root.status = "粘贴失败，请输入 6 位房间号")
	hero_search.size = Vector2(631, 57)
	hero_search.max_length = 32
	hero_search.placeholder_text = "搜索英雄"
	hero_search.add_theme_font_size_override("font_size", 21)
	hero_search.add_theme_color_override("font_color", Color("49145e"))
	for state in ["normal", "focus"]:
		var style := hero_search.get_theme_stylebox(state).duplicate() as StyleBoxFlat
		style.bg_color = Color("f4edff")
		style.border_color = Color("875aff") if state == "focus" else Color("e3cef9")
		hero_search.add_theme_stylebox_override(state, style)
	hero_search.text_changed.connect(_lobby.roster.filter_heroes)
	hero_search.text_submitted.connect(func(_s: String) -> void: _lobby.roster.select_first(self))
	add_child(skill_body)
	skill_body.hide()
	skill_body.position = Vector2(404, 279)
	skill_body.size = Vector2(632, 308)
	skill_body.add_theme_font_override("normal_font", font)
	skill_body.add_theme_font_size_override("normal_font_size", 23)
	skill_body.add_theme_color_override("default_color", Color("49145e"))
	skill_body.add_theme_constant_override("line_separation", 8)
	nickname.position = Vector2(504, 350)
	nickname.size = Vector2(432, 76)
	nickname.alignment = HORIZONTAL_ALIGNMENT_CENTER
	nickname.max_length = 8
	nickname.placeholder_text = "输入昵称"
	nickname.add_theme_font_size_override("font_size", 31)
	nickname.text_changed.connect(func(_s: String) -> void: root.status = "")
	nickname.text_submitted.connect(func(_s: String) -> void: root.activate("save_nickname"))
	nickname.keep_editing_on_text_submit = true
	if is_web:
		_native_search = JavaScriptBridge.get_interface("islandSearch")
		if _native_search:
			_search_callback = JavaScriptBridge.create_callback(_search_input)
			hero_search.modulate.a = 0.
			hero_search.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hero_search.focus_mode = Control.FOCUS_NONE
		_native_names = JavaScriptBridge.get_interface("islandNames")
		if _native_names:
			_name_callback = JavaScriptBridge.create_callback(_commit_native_name)
			nickname.modulate.a = 0.0
			nickname.mouse_filter = Control.MOUSE_FILTER_IGNORE
			nickname.focus_mode = Control.FOCUS_NONE


func copy_invite(value: String) -> void:
	if not is_web:
		DisplayServer.clipboard_set(value)
		_copy_result([], value, DisplayServer.clipboard_get() == value)
		return
	var browser := JavaScriptBridge.get_interface("navigator")
	if not browser.clipboard or not browser.clipboard.writeText:
		_copy_result([], value, false)
		return
	_copy_done = JavaScriptBridge.create_callback(_copy_result.bind(value, true))
	_copy_failed = JavaScriptBridge.create_callback(_copy_result.bind(value, false))
	browser.clipboard.writeText(value).then(_copy_done, _copy_failed)


func _copy_result(_args: Array, value: String, success: bool) -> void:
	if root.page == "lobby" and root.room.code == value:
		root.status = "房间号已复制，发给好友即可加入" if success else "无法复制，请将房间号 %s 发给好友" % value


func _search_input(args: Array) -> void:
	if root.popup != "roster":
		return
	_lobby.roster.filter_heroes(str(args[0]))
	match str(args[1]):
		"save":
			_lobby.roster.select_first(self)
		"cancel":
			root.activate("back")


func _commit_native_name(args: Array) -> void:
	if root.popup != "nickname":
		return
	nickname.text = str(args[0])
	match str(args[1]):
		"save":
			root.activate("save_nickname")
		"cancel":
			root.activate("back")
		_:
			root.status = ""


func _name_field() -> void:
	var show_name: bool = root.popup == "nickname"
	if show_name and not nickname.visible:
		nickname.text = root.nickname
		nickname.show()
		if _native_names:
			_native_names.edit(root.nickname, _name_callback)
		else:
			nickname.grab_focus()
			nickname.edit()
			nickname.select_all()
	elif not show_name and nickname.visible:
		nickname.hide()
		if _native_names:
			_native_names.hide()


func update_field() -> void:
	_name_field()
	if root.popup not in ["pause", "settings"]:
		_finish_slider()
	var online: bool = root.popup == "online"
	if online and not code.visible:
		code.show()
		code.grab_focus()
	elif not online:
		code.hide()
	if root.popup == "lan" and not ip.visible:
		ip.show()
		ip.grab_focus()
		ip.select_all()
	elif root.popup != "lan":
		ip.hide()
	if root.popup == "roster" and not hero_search.visible:
		hero_search.clear()
		_lobby.roster.open(self, portrait_skin(root.me))
		hero_search.show()
		if _native_search:
			_native_search.edit(hero_search.position.x, hero_search.position.y, hero_search.size.x,
					hero_search.size.y, hero_search.placeholder_text, _search_callback)
	elif root.popup != "roster" and hero_search.visible:
		hero_search.hide()
		if _native_search:
			_native_search.hide()
	skill_body.visible = root.popup == "skill_info"
	if skill_body.visible:
		_lobby.open_details(self)


func clear_transient() -> void:
	_hud.clear_punch_marks()
	_hp.resize(Game.COUNT)
	pulse.resize(Game.COUNT)
	point_age.resize(Game.COUNT)
	_hp.fill(-1)
	pulse.fill(0.0)
	point_age.fill(0.0)
	_finish_slider()
	pops.clear()
	hits.clear()
	pressed = ""
	home_choice = "solo"


func update_health(game: Game, dt: float) -> void:
	for f in game.players:
		var i := f.id
		if _hp[i] < 0 or f.hp < _hp[i] or not f.active:
			pulse[i] = 0.0
		elif f.hp > _hp[i]:
			pulse[i] = 0.44
		_hp[i] = f.hp
		pulse[i] = maxf(0.0, pulse[i] - dt)
		point_age[i] = point_age[i] + dt if game.is_match_point(f) else 0.0


func float_text(s: String, p: Vector3, col: Color) -> void:
	pops.append({"text": s, "where": p, "color": col, "born": root.t})
	if pops.size() > 16:
		pops.pop_front()


func hit_test(p: Vector2) -> String:
	# Two pointer events can arrive before the next redraw. Never dispatch an
	# action belonging to the page or dialog that just closed.
	if root.page != _rendered_page or root.popup != _rendered_popup:
		return ""
	for key in hits:
		var bounds: Rect2 = hits[key]
		if bounds.has_point(p):
			return key
	return ""


func _slide(x: float) -> void:
	var ratio := clampf(inverse_lerp(TRACK_LEFT, TRACK_RIGHT, x), 0.0, 1.0)
	var value := (4 + roundi(ratio * STEP_COUNT)) * 0.05
	root.set_sensitivity(value, false)


func _finish_slider() -> void:
	if pressed == "slider":
		pressed = ""
		root.set_sensitivity(root.sensitivity)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_finish_slider()
		pressed = ""


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if pressed == "slider":
			if root.popup in ["pause", "settings"]:
				_slide(event.position.x)
			else:
				_finish_slider()
			return
		hovered = hit_test(event.position)
		if root.page == "home" and root.popup == "" and hovered in ["solo", "online"]:
			home_choice = hovered
		if hovered == "slider":
			mouse_default_cursor_shape = Control.CURSOR_HSIZE
		else:
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hovered != "" else Control.CURSOR_ARROW
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var over := hit_test(event.position)
		if event.pressed:
			# A double click on the home shortcut must not create a room.
			if event.double_click and _last_click == "online" and over == "online_host":
				pressed = ""
				return
			pressed = over
			if over == "slider":
				_slide(event.position.x)
		elif pressed == "slider":
			_slide(event.position.x)
			_finish_slider()
		else:
			if over != "" and over == pressed:
				_last_click = over
				if over == "reset_sensitivity":
					root.set_sensitivity(1.0)
				elif over in ["roster_prev", "roster_next"]:
					_lobby.roster.step(-1 if over == "roster_prev" else 1)
				elif over.begins_with("invite:"):
					root.activate("invite")
				elif over == "random_nickname":
					_random_nickname()
				else:
					if root.page == "home" and root.popup == "" and over in ["solo", "online"]:
						home_choice = over
					root.activate(over)
			pressed = ""


func _random_nickname() -> void:
	var rng := RandomNumberGenerator.new()
	var prefixes := ["闪电", "海岛", "彩虹", "星光", "奶油", "柠檬", "泡泡", "冲浪"]
	var suffixes := ["团子", "小熊", "大王", "队长", "汽水", "布丁", "鲨鱼", "超人"]
	var pick := nickname.text
	while pick == nickname.text:
		pick = prefixes[rng.randi_range(0, 7)] + suffixes[rng.randi_range(0, 7)]
	nickname.text = pick
	root.status = ""
	if _native_names:
		_native_names.setName(pick)
	else:
		nickname.grab_focus()
		nickname.edit()
		nickname.select_all()


# Shared drawing primitives and view utilities.
func box(center: Vector2, extent: Vector2, fill: Color, radius: int, line: int = 0, stroke: Color = INK) -> void:
	var hash_id := hash([fill, radius, line, stroke])
	if not buttons.has(hash_id):
		var style := StyleBoxFlat.new()
		style.bg_color = fill
		style.set_corner_radius_all(radius)
		style.set_border_width_all(line)
		style.border_color = stroke
		style.corner_detail = 10
		style.anti_aliasing_size = 1.0
		if buttons.size() > 144:
			buttons.clear()
		buttons[hash_id] = style
	draw_style_box(buttons[hash_id], Rect2(center - extent * 0.5, extent))


func text_offset(s: String, size_px: int, chunky: bool = false) -> Vector2:
	var key := str(size_px) + ("b" if chunky else "r") + s
	if not labels.has(key):
		var face_font: Font = heavy if chunky else font
		if labels.size() > 640:
			labels.clear()
		labels[key] = Vector2(-face_font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x * 0.5,
			(face_font.get_ascent(size_px) - face_font.get_descent(size_px)) * 0.5)
	return labels[key]


func text(s: String, center: Vector2, size_px: int, color: Color = INK, border: int = 0, outline: Color = INK, chunky: bool = false) -> void:
	var face_font: Font = heavy if chunky else font
	var pos := (center + text_offset(s, size_px, chunky)).round()
	if border:
		draw_string_outline(face_font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, border, outline)
	draw_string(face_font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, color)


func fitted(s: String, center: Vector2, limit: float, size_px: int, color: Color, border: int = 0, chunky: bool = false) -> void:
	var width := -2.0 * text_offset(s, size_px, chunky).x
	if width > limit:
		size_px = maxi(12, floori(size_px * limit / width))
	text(s, center, size_px, color, border, Color(INK, color.a), chunky)


func star(p: Vector2, r: float, fill: Color, rot: float = -PI / 2, rays: int = 5, edge: float = 0) -> void:
	var poly := PackedVector2Array()
	for i in rays * 2:
		poly.append(p + Vector2.from_angle(rot + i * PI / rays) * (r if i % 2 == 0 else r * 0.52))
	if edge > 0:
		poly.append(poly[0])
		draw_polyline(poly, INK, edge, true)
		poly.resize(poly.size() - 1)
	draw_colored_polygon(poly, fill)


func star_sprite(p: Vector2, r: float, angle: float) -> void:
	if not _gold_star:
		var img := Image.new()
		img.load_svg_from_string("""<svg xmlns="http://www.w3.org/2000/svg" width="40" height="40" viewBox="0 0 64 64">
			<defs><linearGradient id="gold" x2="0" y2="1">
				<stop stop-color="#fffce3"/><stop offset=".45" stop-color="#ffe953"/><stop offset="1" stop-color="#ff9d12"/>
			</linearGradient></defs>
			<path d="M32 5 L41 22 60 25 46 39 49 58 32 49 15 58 18 39 4 25 23 22Z"
				stroke="#a65212" stroke-width="4" stroke-linejoin="round" fill="url(#gold)"/>
			<path d="M17 28 L26 26 32 15" fill="none" stroke="white" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/>
		</svg>""")
		_gold_star = ImageTexture.create_from_image(img)
	draw_set_transform(p, angle, Vector2.ONE * r)
	draw_texture_rect(_gold_star, Rect2(-1, -1, 2, 2), false)
	draw_set_transform(Vector2.ZERO, 0)


func face(p: Vector2, r: float, id: int, rim: Color = INK, thick: float = 3.0) -> void:
	draw_circle(p, r + thick, rim, true, -1, true)
	var extent := Vector2.ONE * (r * Visuals.PORTRAIT_SCALE)
	draw_texture_rect(Visuals.portrait(id), Rect2(p - extent, extent * 2.), false)


func portrait_glint(p: Vector2, r: float, age: float) -> void:
	var phase := fmod(age, 2.1)
	if phase >= 1.:
		return
	if not _glint:
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([.40, .43, .45, .463, .489, .504, .526, .595])
		ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, .39), Color(1, 1, 1, .04),
			Color(1, 1, 1, .04), Color(1, 1, 1, .54), Color(1, 1, .97, .78), Color(1, .98, .79, .33), Color(1, .95, .74, 0)])
		_glint = GradientTexture1D.new()
		_glint.gradient = ramp
	var shift := lerpf(-1.65, 1.65, phase)
	var uv := PackedVector2Array()
	for v in circle:
		uv.append(Vector2(.5 + (v.x - shift) / 6., .5))
	draw_set_transform(p, PI / 4., Vector2.ONE * r)
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _indices, circle, PackedColorArray([Color.WHITE]), uv, PackedInt32Array(), PackedFloat32Array(), _glint.get_rid())
	draw_set_transform(Vector2.ZERO, 0)


func button(key: String, pos: Vector2, extent: Vector2, label: String, color: Color, fs: int, icon: String = "") -> void:
	var p := IslandSkin.button_face(self, key, pos, extent, color)
	var shift := 0
	if icon == "play":
		var a := p + Vector2(text_offset(label, fs, true).x - 15, 1)
		draw_colored_polygon(PackedVector2Array([a + Vector2(-10, -16), a + Vector2(-10, 16), a + Vector2(14, 0)]), INK)
		shift = 17
	elif icon == "room":
		for side in [-1, 1]:
			var c := p + Vector2(text_offset(label, fs, true).x - 16 + side * 9, -6)
			draw_circle(c, 6.5, INK, true, -1, true)
			box(c + Vector2(0, 15), Vector2(17, 12), INK, 5)
		shift = 16
	elif icon == "sensitivity":
		for i in 3:
			var a := p + Vector2(-42, (i - 1) * 8)
			draw_line(a - Vector2(13, 0), a + Vector2(13, 0), INK, 3, true)
			draw_circle(a + Vector2(5 if i == 1 else -5, 0), 3.9, INK, true, -1, true)
		shift = 20
	text(label, p + Vector2(shift, -1), fs, INK, 0, INK, true)


func round_button(id: String, p: Vector2) -> void:
	hits[id] = Rect2(p - Vector2(29, 29), Vector2(58, 58))
	draw_circle(p + Vector2(0, 4), 29, INK, true, -1, true)
	var at := p + Vector2.DOWN * (2.0 if pressed == id else (-2.0 if hovered == id else 0.0))
	draw_circle(at, 29, INK, true, -1, true)
	draw_circle(at, 25.5, LEMON if hovered == id else PAPER, true, -1, true)
	match id:
		"screen":
			for i in 4:
				var x := 1 if i in [0, 1] else -1
				var y := 1 if i % 2 == 0 else -1
				var c := at + Vector2(11 * x, 10 * y)
				draw_polyline(PackedVector2Array([c - Vector2(x * 8, 0), c, c - Vector2(0, y * 8)]), INK, 4, true)
		"mute":
			var pts := PackedVector2Array()
			for d in [Vector2(-14, -5), Vector2(-8, -5), Vector2(1, -12), Vector2(1, 12), Vector2(-8, 5), Vector2(-14, 5)]:
				pts.append(at + d)
			draw_colored_polygon(pts, INK)
			if root.audio.muted:
				draw_line(at + Vector2(5, -5), at + Vector2(15, 5), CORAL, 4, true)
				draw_line(at + Vector2(5, 5), at + Vector2(15, -5), CORAL, 4, true)
			else:
				for rad in [8, 14]:
					draw_arc(at, rad, -0.8, 0.8, 12, INK, 3.4, true)
		"help":
			text("?", at - Vector2(0, 1), 33, INK, 0, INK, true)
		"pause":
			for side in [-1, 1]:
				box(at + Vector2(side * 6, 0), Vector2(7, 24), INK, 2)
		"back":
			for side in [-1, 1]:
				draw_line(at + Vector2(-10, -10 * side), at + Vector2(10, 10 * side), INK, 5, true)


func modal(title: String, h: float, w: float = 650, title_y: float = 65) -> void:
	hits.clear()
	draw_rect(Rect2(Vector2.ZERO, Vector2(1440, 810)), DIM)
	IslandSkin.board(self, C, Vector2(w, h))
	if title != "":
		IslandSkin.title(self, title, Vector2(720, 405 - h / 2 + title_y), w - 142.)


func room_note(message: String, y: float, color: Color, width: float = 570.0) -> void:
	var line := message.replace("\n", " ").replace("\r", " ")
	var size_px := 21
	var measured := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	if measured > width:
		size_px = maxi(16, floori(size_px * width / measured))
		var fit := line.length()
		while font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x > width:
			fit = mini(fit - 1, floori(width / size_px) * 2)
			line = line.left(fit) + "…"
	text(line, Vector2(720, y), size_px, color)


func map_item(p: Vector2, kind: int, scale_factor: float = 1.0, alpha: float = 1.0) -> void:
	draw_set_transform(p, 0, Vector2.ONE * scale_factor)
	draw_circle(Vector2.ZERO, 7.1, Color(INK, alpha), true, -1, true)
	draw_circle(Vector2.ZERO, 5.8, Color(PAPER, alpha), true, -1, true)
	match kind:
		Game.HEART:
			draw_line(Vector2(-3, 0), Vector2(3, 0), Color("ed3262", alpha), 2.7, true)
			draw_line(Vector2(0, -3), Vector2(0, 3), Color("ed3262", alpha), 2.7, true)
		Game.BOLT:
			draw_colored_polygon(PackedVector2Array([Vector2(2, -5), Vector2(-4, 1), Vector2(-1, 1), Vector2(-2, 5), Vector2(4, -1), Vector2(1, -1)]), Color("ed8700", alpha))
		Game.BOMB:
			draw_circle(Vector2(-0.6, 0.6), 3.4, Color(INK, alpha), true, -1, true)
			draw_circle(Vector2(2.2, -2.9), 1.7, Color(CORAL, alpha), true, -1, true)
		Game.HAMMER:
			draw_line(Vector2(-2.5, 3.4), Vector2(1, -1.2), Color(INK, alpha), 2.4, true)
			draw_line(Vector2(-2, -3.4), Vector2(3.5, 0.5), Color("7633c7", alpha), 3.7, true)
	draw_set_transform(Vector2.ZERO, 0)


func percent_color(f: Game.Fighter) -> Color:
	var tone := PAPER
	if f.hp >= 120:
		tone = Color("ff6178")
	elif f.hp >= 80:
		tone = Color("ff9853")
	elif f.hp >= 40:
		tone = LEMON
	if f.poisoned > 0:
		tone = Color("c6ff34")
	return tone.lerp(PAPER, smoothstep(0.26, 0.43, pulse[f.id]))


func percent_ring(f: Game.Fighter, at: Vector2) -> void:
	const RADIUS := 42.0
	const TOP := -PI * .5
	const TRACK := Color("345175")
	const PALETTE := [AQUA, LEMON, Color("ff893e"), Color("ff465d"), Color("ff62cf"), Color("b789ff")]
	var lap := maxi(0, floori((f.hp - 1) * .01))
	var ratio := (f.hp - lap * 100) * .01
	var from := mini(2 * lap, 4)
	var previous: Color = TRACK if lap == 0 else PALETTE[from]
	var middle: Color = PALETTE[from + 1]
	var tip: Color = PALETTE[mini(5, from + 2)]
	if lap >= 2:
		previous = PALETTE[4] if lap % 2 == 0 else PALETTE[5]
		tip = PALETTE[5] if lap % 2 == 0 else PALETTE[4]
		middle = previous.lerp(tip, .5)
	draw_circle(at, RADIUS, previous, false, 8, true)
	var start: Color = PALETTE[0] if lap == 0 else previous
	for i in ceili(ratio * 24):
		var a := i / 24.0
		var b := minf(ratio, (i + 1) / 24.0)
		var color := start.lerp(middle, b * 2) if b < .5 else middle.lerp(tip, b * 2 - 1)
		draw_arc(at, RADIUS, TOP + TAU * a - .008, TOP + TAU * b + .008, 5, color, 8, true)
	if ratio > 0.0:
		var end := at + Vector2.from_angle(TOP + TAU * ratio) * RADIUS
		draw_circle(end, 4.5 + smoothstep(.12, .44, pulse[f.id]), PAPER, true, -1, true)
	face(at, 32, f.skin, PAPER, 2)


func portrait_skin(slot: int) -> int:
	if root.page == "home":
		return slot
	if root.page == "lobby":
		return root.room.skins[slot]
	return root.game.players[slot].skin


func movement_keys() -> String:
	var keys := PackedStringArray()
	for name in ["forward", "left", "backward", "right"]:
		var key: String = root.controls.primary(name)
		keys.append(key.trim_suffix("箭头").replace("Num", "N"))
	var short := "".join(keys)
	return short if short.length() == 4 else " ".join(keys)


static func finish_threat(attacker: Game.Fighter, target: Game.Fighter) -> bool:
	return attacker.skin == 2 and attacker.hunt > 0. and target.bleeding > 0. and not Game.invulnerable(target)


static func control_status(f: Game.Fighter) -> String:
	if f.dead > 0 or not f.active:
		return ""
	if f.frozen > 0:
		return ("冰裂 %.1f" if f.ice_cracked else "冻结 %.1f") % maxf(.1, f.frozen)
	if f.pull_left > 0:
		return "吸扯"
	if f.wall_stun > 0:
		return "眩晕"
	if f.paralysis > 0:
		return "麻痹"
	if f.slowed > 0:
		return "减速 %.1f" % maxf(.1, f.slowed)
	if f.bleeding > 0:
		return "流血 ×2  %.1f" % maxf(.1, f.bleeding)
	return ""


static func control_tint(f: Game.Fighter) -> Color:
	if f.frozen > 0 or f.slowed > 0:
		return AQUA
	if f.bleeding > 0:
		return CORAL
	return Color("dda2ff") if f.pull_left > 0 else LEMON


func ice_reticle(f: Game.Fighter, tip: Vector3 = Vector3.INF) -> Vector2:
	var camera: Camera3D = root.camera
	if tip == Vector3.INF:
		tip = IceProjection.aim_point(root.game, f)
	var offset: Vector2
	if camera.is_position_behind(tip):
		var local := camera.to_local(tip)
		offset = Vector2(local.x, -local.y).normalized() * 1600.
	else:
		offset = camera.unproject_position(tip) - C
	var edge := maxf(absf(offset.x) / (C.x - 48.), absf(offset.y) / (C.y - 62.))
	return C + offset / maxf(1., edge)


func _bake_map() -> ImageTexture:
	const N := 224
	const SIZE := N * 2
	var image := Image.create(N, N, false, Image.FORMAT_RGBA8)
	var top := PackedFloat32Array()
	top.resize(N)
	for z in N:
		var left := 0.0
		for x in N:
			var uv := (Vector2(x + 0.5, z + 0.5) / N - Vector2(0.5, 0.5)) * 2.0
			if uv.length_squared() > 1.0:
				continue
			var world := uv * Game.Terrain.RADIUS
			var h := Game.Terrain.height_at(world.x, world.y)
			var slope := clampf((2.0 * h - left - top[x]) * 0.36, -0.22, 0.20)
			var tone := Color("205e68").lerp(Color("65b696"), smoothstep(-0.9, 3.5, h))
			if h > 0.65:
				tone = tone.lightened(floorf(h * 0.91) * 0.045)
			tone = tone.lightened(slope) if slope > 0 else tone.darkened(-slope)
			var q := ((world + Vector2(2.9, 0)).abs() - Vector2(6.9, 6.85)).max(Vector2.ZERO)
			var lane := absf(q.length() - 10.0)
			var d := world.length()
			if d >= 6.1 and (d < 17.2 or (world.x > 14.0 and d < 19.1)):
				lane = minf(lane, absf(world.x - 0.81 * sin((d - 6.4) * 0.38)) + 0.4)
				lane = minf(lane, absf(world.y + 2.2 * smoothstep(6.7, 9.2, -world.x)) + 0.4)
				if world.x < -5.5 and world.y >= 0.:
					var branch := Geometry2D.get_closest_point_to_segment(world,Vector2(-6.6,0.),Vector2(-11.,12.7))
					lane = minf(lane, world.distance_to(branch) + 0.6)
			tone = tone.lerp(Color("ffd29b"), 0.43 * (1.0 - smoothstep(1.05, 1.55, lane)))
			if absf(d - 6.2) < 0.29 and minf(absf(world.x), absf(world.y)) > 1.2:
				var flag := Color("ff945b") if world.x > 0 else Color("35dccf")
				if absf(world.y) > absf(world.x):
					flag = LEMON if world.y > 0 else Color("bb9dfd")
				tone = tone.lerp(flag, 0.76)
			var podium := (world.distance_squared_to(Vector2(0, -16.85)) / (2.38 * 2.38)
				if world.y < 0 else world.distance_squared_to(Vector2(-11, 12.7)) / (2.06 * 2.06))
			if podium <= 1.0:
				var paint := Color("9164d7") if world.y < 0 else Color("16a6a7")
				tone = tone.lerp(paint if podium < 0.64 else PAPER, 0.69)
			image.set_pixel(x, z, tone)
			top[x] = h
			left = h
	image.resize(SIZE, SIZE, Image.INTERPOLATE_BILINEAR)
	var scale_px := SIZE / (Game.Terrain.RADIUS * 2.0)
	_paint_forts(image, scale_px)
	return ImageTexture.create_from_image(image)


func _paint_forts(image: Image, scale_px: float) -> void:
	var order := range(Forts.BLOCKS.size())
	order.erase(Forts.BRIDGE)
	order.append(Forts.BRIDGE)
	var center := Vector2(image.get_size()) * 0.5
	for i in order:
		var box_aabb: AABB = Forts.BLOCKS[i]
		var xy := Vector2(box_aabb.position.x, box_aabb.position.z) * scale_px + center
		var extent := Vector2(box_aabb.size.x, box_aabb.size.z) * scale_px
		var rect := Rect2i(Vector2i(xy.round()), Vector2i(extent.round()))
		image.fill_rect(rect.grow(2), INK)
		if i in Forts.CRATES:
			image.fill_rect(rect, Color("fff5d9"))
			var stacked: bool = i == 1 or i == 2
			image.fill_rect(rect.grow(-2), Color("e95657") if stacked else Color("e58232"))
			for k in (2 if stacked else 1):
				for j in range(-6,7):
					var h := (5+k*7 if stacked else 8) + roundi(absf(float(j))*.65)
					image.fill_rect(Rect2i(rect.get_center().x+j-1,rect.position.y+h-1,3,4),Color("fff5d9"))
		elif i == Forts.BRIDGE:
			image.fill_rect(rect, Color("ff7863"))
			var deck := rect.grow_individual(-4, 0, -4, 0)
			image.fill_rect(deck, Color("9d5343"))
			for y in range(deck.position.y + 1, deck.end.y - 5, 9):
				image.fill_rect(Rect2i(deck.position.x + 2, y, deck.size.x - 4, 6), Color("ffd794"))
		elif i in Forts.PETALS:
			image.fill_rect(rect, Color("fff3f6"))
			image.fill_rect(rect.grow(-2), Color("ac89eb"))
		else:
			image.fill_rect(rect, Color("fff5d9"))
			image.fill_rect(rect.grow(-2), Color("137f9c") if box_aabb.position.y > 0 else Color("2ab5ac"))


func _draw() -> void:
	if root.page != _rendered_page or root.popup != _rendered_popup:
		_rendered_page = root.page
		_rendered_popup = root.popup
		hovered = ""
		pressed = ""
		mouse_default_cursor_shape = Control.CURSOR_ARROW
	if root.page not in ["select", "lobby"]:
		_lobby.clear_preview()
	var hex_overlay: bool = root.is_hex_overlay_open()
	var combat_hud: bool = root.page == "game" and not hex_overlay and not root.choosing_storm and root.victory.winner < 0 and root.sweep_cut.age < 0.
	radar.visible = combat_hud
	if not combat_hud or root.is_spectating():
		_hud.clear_punch_marks()
	hits.clear()
	_name_field()
	if root.page == "home":
		_modals.draw_title(self)
	elif root.page == "game":
		if hex_overlay:
			if root.popup == "":
				if root.room.hex_stage == HexTournament.Stage.DRAFT:
					_draft.draw_draft_hex(self, root.room, root.me)
				else:
					_draft.draw_round_banner(self, root.room)
		else:
			if root.choosing_storm and not root.is_spectating():
				_hud.draw_storm_map(self, root.game, root.me)
			else:
				_hud.draw_play_hud(self)
			if root.ranking_open and root.popup == "" and root.game.winner < 0:
				_hud.draw_live_table(self, root.game, root.view_slot())
			if root.game.phase == Game.MatchPhase.Phase.AUGMENT_DRAFT and root.popup == "":
				_draft.draw_draft(self, root.game, root.me)
	_modals.draw_overlay(self, _lobby, _hud)
	if root.launch_notice_until > Time.get_ticks_msec():
		var at := Vector2(720, 151)
		box(at, Vector2(312, 48), INK, 24, 2, AQUA)
		text("游戏已在本窗口运行", at, 22, PAPER)

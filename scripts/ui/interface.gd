extends Control
## All UI lives in the 1440 × 810 design viewport.
const Face = preload("res://scripts/fighter/fighter_view.gd")
const Visuals = preload("res://scripts/fighter/hero_visual_registry.gd")
const IceProjection = preload("res://scripts/guides/ice_projection.gd")
const Game = preload("res://scripts/sim/match.gd")
const Pick = preload("res://scripts/sim/ability_target.gd")
const Room = preload("res://scripts/net/room.gd")
const Forts = preload("res://scripts/sim/fort_geo.gd")
const LocalControls = preload("res://scripts/app/local_controls.gd")
const INK := Color("142b51")
const BLUE := Color("2c68c7")
const PAPER := Color("fcfeff")
const LEMON := Color("ffe054")
const AQUA := Color("62e9f9")
const CORAL := Color("ff6371")
const DIM := Color(0.026,0.067,0.19,0.56)
const SHADE := Color(0.018,0.053,0.16,0.26)
const C := Vector2(720,405)
const TRACK_LEFT := 468.0
const TRACK_RIGHT := 972.0
const STEP_COUNT := 56  # 0.20 through 3.00 in 0.05 increments.
const WEB_FORM_SHIFT := 32.0
const MAP_CENTER := Vector2(1286,153)
const MAP_RADIUS := 118.0
# Midpoint of the free space between the open standings and the radar.
const RANK_BANNER_X := 864.
const ACTION_Y := 740.
const SEATS := [Vector2(916,110), Vector2(578,262), Vector2(578,550),
				Vector2(916,702), Vector2(1254,550), Vector2(1254,262)]
const HEX_RADIUS := 66.0
const NIGHT := Color("0e1940")
const ICE := Color("addefa")
const SLOT_SHADOW := Color("080f30")

var root: Node
var ip := LineEdit.new()
var code := LineEdit.new()
var nickname := LineEdit.new()
var _native_names: JavaScriptObject
var _name_callback: JavaScriptObject
var font: Font
var heavy := FontVariation.new()
var labels := {}
var hits := {}
var buttons := {}
var pops: Array[Dictionary] = []
var _hp:=PackedInt32Array()
var _pulse:=PackedFloat32Array()
var _point_age:=PackedFloat32Array()
var _glint:GradientTexture1D
var _gold_star:ImageTexture
var _hovered := ""
var _pressed := ""
var _uv := PackedVector2Array()
var _circle := PackedVector2Array()
var _indices := PackedInt32Array()
var _web := OS.has_feature("web")
var _map: ImageTexture
var _arcade: GradientTexture2D
var _stealth_edge: ImageTexture
var _punch_glow: GradientTexture2D

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_map = _bake_map()
	if _web:
		font = load("res://assets/fonts/IslandSC.ttf") as Font
	else:
		var system := SystemFont.new()
		system.font_names = PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","Noto Sans SC","SimHei"])
		system.font_weight = 800
		font = system
	heavy.base_font = font
	heavy.variation_embolden = 0.18
	for i in 48:
		var p := Vector2.from_angle(TAU * i / 48.0)
		_uv.append(p*0.5+Vector2(0.5,0.5))
		_circle.append(p)
		if i >= 2:
			_indices.append_array(PackedInt32Array([0,i-1,i]))
	for field in [ip,code,nickname]:
		add_child(field)
		field.visible = false
		field.position = Vector2(445,472 - (WEB_FORM_SHIFT if _web else 0.0))
		field.size = Vector2(358,66)
		field.add_theme_font_override("font",font)
		field.add_theme_font_size_override("font_size",25)
		field.add_theme_color_override("font_color",INK)
		field.add_theme_color_override("caret_color",INK)
		field.add_theme_color_override("font_placeholder_color",Color("647997"))
		field.add_theme_color_override("selection_color",BLUE)
		field.add_theme_color_override("font_selected_color",PAPER)
		for state in ["normal","focus"]:
			var style := StyleBoxFlat.new()
			style.bg_color = Color("edf6ff")
			style.set_corner_radius_all(17)
			style.set_border_width_all(3)
			style.border_color = BLUE if state == "focus" else Color("a7bfdf")
			style.content_margin_left = 16
			style.content_margin_right = 16
			field.add_theme_stylebox_override(state,style)
	ip.max_length = 45
	ip.placeholder_text = "输入房主 IP"
	ip.text_changed.connect(func(_s: String) -> void: root.status = "")
	ip.text_submitted.connect(func(_s: String) -> void: root.activate("join"))
	code.alignment = HORIZONTAL_ALIGNMENT_CENTER
	code.max_length = 6
	code.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	code.placeholder_text = "6 位数字房间号"
	code.add_theme_font_size_override("font_size",30)
	code.text_changed.connect(_code_changed)
	code.text_submitted.connect(func(_s: String) -> void: root.activate("online_join"))
	nickname.position = Vector2(504,350)
	nickname.size = Vector2(432,76)
	nickname.alignment = HORIZONTAL_ALIGNMENT_CENTER
	nickname.max_length = 8
	nickname.placeholder_text = "输入昵称"
	nickname.add_theme_font_size_override("font_size",31)
	nickname.text_changed.connect(func(_s: String) -> void: root.status = "")
	nickname.text_submitted.connect(func(_s: String) -> void: root.activate("save_nickname"))
	nickname.keep_editing_on_text_submit = true
	if _web:
		_native_names = JavaScriptBridge.get_interface("islandNames")
		if _native_names:
			_name_callback = JavaScriptBridge.create_callback(_commit_native_name)
			nickname.modulate.a = 0.0
			nickname.mouse_filter = Control.MOUSE_FILTER_IGNORE
			nickname.focus_mode = Control.FOCUS_NONE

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
	var show_name: bool = root.popup=="nickname"
	if show_name and not nickname.visible:
		nickname.text = root.nickname
		nickname.show()
		if _native_names:
			_native_names.edit(root.nickname,_name_callback)
		else:
			nickname.grab_focus()
			nickname.edit()
			nickname.select_all()
	elif not show_name and nickname.visible:
		nickname.hide()
		if _native_names:
			_native_names.hide()

func _code_changed(value: String) -> void:
	# Keep leading zeroes and accept full-width digits from a Chinese IME.
	root.status = ""
	var digits := ""
	var caret := 0
	for i in value.length():
		var n := value.unicode_at(i)
		if n >= 0xff10 and n <= 0xff19:
			n -= 0xff10 - 48
		if n >= 48 and n <= 57:
			digits += String.chr(n)
			if i < code.caret_column:
				caret += 1
	if digits != value:
		code.text = digits
		code.caret_column = caret
	code.add_theme_color_override("caret_color",Color.TRANSPARENT if digits.is_empty() else INK)

func update_field() -> void:
	_name_field()
	if root.popup not in ["pause", "settings"]:
		_finish_slider()
	var online: bool = root.popup == "online" or (_web and root.popup == "lan")
	for field in [ip,code]:
		var showing: bool = online if field == code else (not _web and root.popup == "lan")
		if showing and not field.visible:
			field.show()
			field.grab_focus()
			field.select_all()
			if field == code:
				code.add_theme_color_override("caret_color",Color.TRANSPARENT if code.text.is_empty() else INK)
		elif not showing:
			if field.has_focus():
				field.release_focus()
			field.hide()

func clear_transient() -> void:
	_hp.resize(Game.COUNT)
	_pulse.resize(Game.COUNT)
	_point_age.resize(Game.COUNT)
	_hp.fill(-1)
	_pulse.fill(0.0)
	_point_age.fill(0.0)
	_finish_slider()
	pops.clear()
	hits.clear()
	_pressed = ""

func update_health(game:Game,dt:float) -> void:
	# Compare replicated percentages, including on clients that miss a hit cue.
	for f in game.players:
		var i:=f.id
		if _hp[i]<0 or f.hp<_hp[i] or not f.active:
			_pulse[i]=0
		elif f.hp>_hp[i]:
			_pulse[i]=0.44
		_hp[i]=f.hp
		_pulse[i]=maxf(0,_pulse[i]-dt)
		_point_age[i]=_point_age[i]+dt if Game.match_point(f) else 0.

func _percent_color(f: Game.Fighter) -> Color:
	var tone := PAPER
	if f.hp>=120:
		tone = Color("ff6178")
	elif f.hp>=80:
		tone = Color("ff9853")
	elif f.hp>=40:
		tone = LEMON
	if f.poisoned>0:
		tone = Color("c6ff34")
	return tone.lerp(PAPER,smoothstep(0.26,0.43,_pulse[f.id]))

func _percent_ring(f:Game.Fighter, at:Vector2) -> void:
	# A fresh colour sweeps over the last full lap every 100 percentage
	# points. There is no implied knockout threshold at the end of a lap.
	const RADIUS := 42.0
	const TOP := -PI*.5
	const TRACK := Color("345175")
	const PALETTE := [AQUA,LEMON,Color("ff893e"),Color("ff465d"),Color("ff62cf"),Color("b789ff")]
	var lap := maxi(0,floori((f.hp-1)*.01))
	var ratio := (f.hp-lap*100)*.01
	var from := mini(2*lap,4)
	var previous:Color = TRACK if lap==0 else PALETTE[from]
	var middle:Color = PALETTE[from+1]
	var tip:Color = PALETTE[mini(5,from+2)]
	if lap>=2:
		previous = PALETTE[4] if lap%2==0 else PALETTE[5]
		tip = PALETTE[5] if lap%2==0 else PALETTE[4]
		middle = previous.lerp(tip,.5)
	draw_circle(at,RADIUS,previous,false,8,true)
	var start:Color = PALETTE[0] if lap==0 else previous
	for i in ceili(ratio*24):
		var a := i/24.0
		var b := minf(ratio,(i+1)/24.0)
		var color := start.lerp(middle,b*2) if b<.5 else middle.lerp(tip,b*2-1)
		draw_arc(at,RADIUS,TOP+TAU*a-.008,TOP+TAU*b+.008,5,color,8,true)
	if ratio>0.0:
		var end := at+Vector2.from_angle(TOP+TAU*ratio)*RADIUS
		draw_circle(end,4.5+smoothstep(.12,.44,_pulse[f.id]),PAPER,true,-1,true)
	_face(at,32,f.skin,PAPER,2)

func float_text(s: String, p: Vector3, col: Color) -> void:
	pops.append({"text":s, "where":p, "color":col,"born":root.t})
	if pops.size() > 16:
		pops.pop_front()

func hit_test(p: Vector2) -> String:
	for key in hits:
		var bounds: Rect2 = hits[key]
		if not bounds.has_point(p):
			continue
		if key.begins_with("skin") and root.page in ["select","lobby"]:
			# Only the actual hex is clickable, not the neighbouring corners.
			var offset := (bounds.get_center()-p).abs()
			if offset.y + offset.x / sqrt(3.0) > HEX_RADIUS:
				continue
		return key
	return ""

func _slide(x: float) -> void:
	var ratio := clampf(inverse_lerp(TRACK_LEFT, TRACK_RIGHT, x), 0.0, 1.0)
	var value := (4 + roundi(ratio * STEP_COUNT)) * 0.05
	root.set_sensitivity(value, false)

func _finish_slider() -> void:
	if _pressed == "slider":
		_pressed = ""
		root.set_sensitivity(root.sensitivity)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_finish_slider()
		_pressed = ""

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if _pressed == "slider":
			if root.popup in ["pause", "settings"]:
				_slide(event.position.x)
			else:
				_finish_slider()
			return
		_hovered = hit_test(event.position)
		if _hovered == "slider":
			mouse_default_cursor_shape = Control.CURSOR_HSIZE
		else:
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _hovered != "" else Control.CURSOR_ARROW
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var over := hit_test(event.position)
		if event.pressed:
			_pressed = over
			if over == "slider":
				_slide(event.position.x)
		elif _pressed == "slider":
			_slide(event.position.x)
			_finish_slider()
		else:
			if over != "" and over == _pressed:
				if over == "reset_sensitivity":
					root.set_sensitivity(1.0)
				elif over == "random_nickname":
					_random_nickname()
				else:
					root.activate(over)
			_pressed = ""

func _box(center: Vector2, extent: Vector2, fill: Color, radius: int, line: int = 0, stroke: Color = INK) -> void:
	var hash_id := hash([fill, radius, line, stroke])
	if not buttons.has(hash_id):
		var style := StyleBoxFlat.new()
		style.bg_color = fill
		style.set_corner_radius_all(radius)
		style.set_border_width_all(line)
		style.border_color = stroke
		style.corner_detail = 10
		style.anti_aliasing_size = 1.0
		# Keep the cache bounded when using temporary colours.
		if buttons.size() > 144:
			buttons.clear()
		buttons[hash_id] = style
	draw_style_box(buttons[hash_id], Rect2(center-extent*0.5, extent))

func _text_offset(s:String, size_px:int, chunky:bool=false) -> Vector2:
	var key := str(size_px) + ("b" if chunky else "r") + s
	if not labels.has(key):
		var face: Font = heavy if chunky else font
		if labels.size() > 640:
			labels.clear()
		labels[key] = Vector2(-face.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px).x*0.5,
			(face.get_ascent(size_px)-face.get_descent(size_px))*0.5)
	return labels[key]

func _text(s: String, center: Vector2, size_px: int, color: Color = INK, border: int = 0, outline: Color = INK, chunky: bool = false) -> void:
	var face: Font = heavy if chunky else font
	var pos := (center + _text_offset(s,size_px,chunky)).round()
	if border:
		draw_string_outline(face, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, border, outline)
	draw_string(face, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, color)

func _fitted(s: String, center: Vector2, limit: float, size_px: int, color: Color, border: int = 0, chunky: bool = false) -> void:
	var width := -2.0*_text_offset(s,size_px,chunky).x
	if width>limit:
		size_px = maxi(12,floori(size_px*limit/width))
	_text(s,center,size_px,color,border,INK,chunky)

func _star(p: Vector2, r: float, fill: Color, rot: float = -PI/2, rays: int = 5, edge: float = 0) -> void:
	var poly := PackedVector2Array()
	for i in rays * 2:
		poly.append(p + Vector2.from_angle(rot+i*PI/rays) * (r if i%2==0 else r*0.52))
	if edge > 0:
		poly.append(poly[0])
		draw_polyline(poly,INK,edge,true)
		poly.resize(poly.size()-1)
	draw_colored_polygon(poly,fill)

func _face(p: Vector2, r: float, id: int, rim: Color = INK, thick: float = 3.0) -> void:
	draw_circle(p, r + thick, rim, true, -1, true)
	draw_set_transform(p,0,Vector2.ONE*r)
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _indices, _circle, PackedColorArray([Color.WHITE]), _uv, PackedInt32Array(), PackedFloat32Array(), Face.portrait(id).get_rid())
	draw_set_transform(Vector2.ZERO,0)
	if id == 1:
		for side in [-1,1]:
			var a := p + Vector2(side*r*0.77,-r*0.64)
			draw_colored_polygon(PackedVector2Array([a+Vector2(-side*r*0.25,0),a+Vector2(side*r*0.16,-r*0.42),a+Vector2(side*r*0.15,r*0.24)]), Color("65239c"))

func _button(key: String, pos: Vector2, extent: Vector2, label: String, color: Color, fs: int, icon: String="") -> void:
	hits[key] = Rect2(pos-extent*0.5,extent)
	var hot := _hovered == key
	var pressed := _pressed == key
	var p := pos + Vector2(0,4 if pressed else (-3 if hot else 0))
	var r := mini(roundi(extent.y * 0.42),30)
	var depth := 7 if extent.y >= 78 else 5
	_box(pos+Vector2(0,depth+3),extent,SHADE,r)
	_box(pos+Vector2(0,depth),extent,INK,r)
	_box(p,extent,color.lightened(0.11) if hot else color,r,4)
	var shift := 0
	if icon == "play":
		var a := p + Vector2(-111,1)
		draw_colored_polygon(PackedVector2Array([a+Vector2(-10,-16),a+Vector2(-10,16),a+Vector2(14,0)]),INK)
		shift = 17
	elif icon == "room":
		for side in [-1,1]:
			var c := p+Vector2(-80+side*9,-6)
			draw_circle(c,6.5,INK,true,-1,true)
			_box(c+Vector2(0,15),Vector2(17,12),INK,5)
		shift = 16
	elif icon == "sensitivity":
		for i in 3:
			var a := p + Vector2(-42, (i-1)*8)
			draw_line(a-Vector2(13,0),a+Vector2(13,0),INK,3,true)
			draw_circle(a+Vector2(5 if i==1 else -5,0),3.9,INK,true,-1,true)
		shift = 20
	_text(label,p+Vector2(shift,-1),fs, INK,0,INK,true)

func _round_button(id: String, p: Vector2) -> void:
	hits[id] = Rect2(p-Vector2(29,29),Vector2(58,58))
	draw_circle(p+Vector2(0,4),29,INK,true,-1,true)
	var at := p+Vector2.DOWN*(2.0 if _pressed == id else (-2.0 if _hovered == id else 0.0))
	draw_circle(at,29,INK,true,-1,true)
	draw_circle(at,25.5,LEMON if _hovered == id else PAPER,true,-1,true)
	match id:
		"screen":
			for i in 4:
				var x := 1 if i in [0,1] else -1
				var y := 1 if i%2==0 else -1
				var c := at+Vector2(11*x,10*y)
				draw_polyline(PackedVector2Array([c-Vector2(x*8,0),c,c-Vector2(0,y*8)]),INK,4,true)
		"mute":
			var pts := PackedVector2Array()
			for d in [Vector2(-14,-5),Vector2(-8,-5),Vector2(1,-12),Vector2(1,12),Vector2(-8,5),Vector2(-14,5)]:
				pts.append(at+d)
			draw_colored_polygon(pts,INK)
			if root.audio.muted:
				draw_line(at+Vector2(5,-5),at+Vector2(15,5),CORAL,4,true)
				draw_line(at+Vector2(5,5),at+Vector2(15,-5),CORAL,4,true)
			else:
				for rad in [8,14]:
					draw_arc(at,rad,-0.8,0.8,12,INK,3.4,true)
		"help":
			_text("?",at-Vector2(0,1),33,INK,0,INK,true)
		"pause":
			for side in [-1,1]:
				_box(at+Vector2(side*6,0),Vector2(7,24),INK,2)
		"back":
			for side in [-1,1]:
				draw_line(at+Vector2(-10,-10*side),at+Vector2(10,10*side),INK,5,true)

func _logo() -> void:
	draw_set_transform(Vector2(332,240+sin(root.t*2.6)*3.0),-0.082)
	_star(Vector2(-197,42),32,LEMON,-1.9,4,9)
	_star(Vector2(204,49),26,Color("ff7972"),-1.2,5,8)
	_star(Vector2(178,96),15,PAPER,-1.2,4,6)
	for line in 2:
		var s := "疯狂 emoji" if line == 0 else "乱斗"
		var p := Vector2(0,-78) if line == 0 else Vector2(0,54)
		var sz := 94 if line == 0 else 144
		_text(s,p+Vector2(0,10),sz,INK,27,INK,true)
		_text(s,p+Vector2(0,7),sz,BLUE if line==0 else Color("ff873a"),10,INK,true)
		_text(s,p,sz,PAPER if line==0 else LEMON,6,INK,true)
	draw_set_transform(Vector2.ZERO,0)

func _random_nickname() -> void:
	# Avoid advancing the match's random stream while picking a nickname.
	var rng := RandomNumberGenerator.new()
	var prefixes := ["闪电","海岛","彩虹","星光","奶油","柠檬","泡泡","冲浪"]
	var suffixes := ["团子","小熊","大王","队长","汽水","布丁","鲨鱼","超人"]
	var pick := nickname.text
	while pick == nickname.text:
		pick = prefixes[rng.randi_range(0,7)] + suffixes[rng.randi_range(0,7)]
	nickname.text = pick
	root.status = ""
	if _native_names:
		_native_names.setName(pick)
	else:
		nickname.grab_focus()
		nickname.edit()
		nickname.select_all()

func _nickname_modal() -> void:
	var first: bool = root.nickname.is_empty()
	_modal("",398,574)
	var badge := Vector2(720,211)
	_face(badge,48,0,INK,6)
	for side in [-1,1]:
		_star(badge+Vector2(side*80,-4),19,LEMON,-1.35,4,7)
		_star(badge+Vector2(side*110,18),10,AQUA,-1.6,4,5)
	_text("取个昵称吧！" if first else "修改昵称",Vector2(720,299),41,INK,0,INK,true)
	if not first:
		_round_button("back",Vector2(952,263))
	var warning: bool = root.status != ""
	_room_note(root.status if warning else "最多 8 个字，好友在房间里能看到你的昵称",459,
			Color("ba2547") if warning else Color("516c92"),478)
	_button("random_nickname",Vector2(554,537),Vector2(132,60),"随机",PAPER,23)
	_button("save_nickname",Vector2(796,537),Vector2(286,60),"进入游戏" if first else "保存昵称",LEMON,26)

func _portrait_skin(slot: int) -> int:
	if root.page == "home":
		return slot
	if root.page == "lobby":
		return root.room.skins[slot]
	return root.game.players[slot].skin

func _identity() -> void:
	var editable: bool = root.page in ["home","select","lobby"] and root.popup==""
	var binding_form:bool = root.popup in ["bindings","capture","swap_binding","reset_bindings"]
	var compact: bool = binding_form or root.page in ["game","over"]
	var center := Vector2(1283,33 if binding_form else (39 if compact else 55))
	var extent := Vector2(258,47 if compact else 58)
	if editable:
		hits["nickname"] = Rect2(center-extent*0.5,extent)
	_box(center+Vector2(0,4),extent,SLOT_SHADOW,26)
	var hot := editable and _hovered=="nickname"
	_box(center,extent,INK,26,3,LEMON if hot else PAPER)
	var skin := _portrait_skin(root.me)
	_face(center-Vector2(102 if compact else 97,0),16 if compact else 19,skin,PAPER,2)
	var label:String = root.nickname if root.nickname!="" else "设置昵称"
	_fitted(label,center+Vector2(4 if editable else 20,-1),157 if editable else 184,20,PAPER)
	if editable:
		draw_set_transform(center+Vector2(100,0),PI*0.25)
		_box(Vector2(0,-3),Vector2(9,18),LEMON,2)
		draw_line(Vector2(-5,-7),Vector2(5,-7),INK,2)
		draw_colored_polygon(PackedVector2Array([Vector2(-4,8),Vector2(4,8),Vector2(0,13)]),LEMON)
		draw_set_transform(Vector2.ZERO,0)

func _title() -> void:
	_logo()
	_button("solo",Vector2(335,480),Vector2(400,90),"单人乱斗",LEMON,38,"play")
	_button("online",Vector2(335,598),Vector2(400,84),"好友联机",PAPER,32,"room")
	_button("settings",Vector2(781,55),Vector2(180,57),"选项",PAPER,23,"sensitivity")
	_round_button("help",Vector2(948,55))
	_round_button("mute",Vector2(1022,55))
	_round_button("screen",Vector2(1096,55))

func _player_count(y:int) -> void:
	_box(Vector2(720,y),Vector2(550,84),INK,26)
	_text("游玩人数",Vector2(516,y-1),23,PAPER,0,INK,true)
	for n in range(2,Game.COUNT+1):
		var key := "count:%d"%n
		var at := Vector2(624+(n-2)*76,y)
		hits[key] = Rect2(at-Vector2(34,34),Vector2(68,68))
		var chosen: bool = n==root.player_count
		var hot := key==_hovered
		at.y += 2 if _pressed==key else (-3 if hot else 0)
		_box(at+Vector2(0,4),Vector2(62,56),Color("09183a"),17)
		_box(at,Vector2(62,56),LEMON if chosen else Color("31557e"),17,2 if hot or chosen else 0,PAPER if hot else Color("ffbd22"))
		_text(str(n),at-Vector2(0,1),30,INK if chosen else PAPER,0,INK,true)

func _solo_menu() -> void:
	_modal("单人乱斗",390,698,62)
	_round_button("back",Vector2(1007,271))
	_text("你将与 %d 位电脑对手同场乱斗"%(root.player_count-1),Vector2(720,321),21,BLUE)
	_player_count(394)
	_button("select",Vector2(720,514),Vector2(388,68),"选择英雄",LEMON,29,"play")

# Bake once at startup. The relief shares the play field's height function.
# The sharper obstacle layer comes directly from the solid collision bounds.
func _bake_map() -> ImageTexture:
	const N := 224
	const SIZE := N*2
	var image := Image.create(N,N,false,Image.FORMAT_RGBA8)
	var top := PackedFloat32Array()
	top.resize(N)
	for z in N:
		var left := 0.0
		for x in N:
			var uv := (Vector2(x+0.5,z+0.5)/N-Vector2(0.5,0.5))*2.0
			if uv.length_squared()>1.0:
				continue
			var world := uv*Game.Terrain.RADIUS
			var h := Game.Terrain.height_at(world.x,world.y)
			var slope := clampf((2.0*h-left-top[x])*0.36,-0.22,0.20)
			var tone := Color("235e64").lerp(Color("61af87"),smoothstep(-0.9,3.5,h))
			if h>0.65:
				tone = tone.lightened(floorf(h*0.91)*0.045)
			tone = tone.lightened(slope) if slope>0 else tone.darkened(-slope)
			# Keep paint from island.gd below the markers, including its
			# west-offset raceway, approach lanes and raised podiums.
			var q := ((world+Vector2(2.9,0)).abs()-Vector2(6.9,6.85)).max(Vector2.ZERO)
			var lane := absf(q.length()-10.0)
			var d := world.length()
			if d>=6.1 and d<17.2:
				lane = minf(lane,absf(world.x-0.81*sin((d-6.4)*0.48))+0.4)
				lane = minf(lane,absf(world.y+2.2*smoothstep(6.7,9.2,-world.x))+0.4)
			tone = tone.lerp(Color("e9c17c"),0.36*(1.0-smoothstep(0.90,1.29,lane)))
			if absf(d-6.2)<0.29 and minf(absf(world.x),absf(world.y))>1.2:
				var flag := Color("ff945b") if world.x>0 else Color("35dccf")
				if absf(world.y)>absf(world.x):
					flag = LEMON if world.y>0 else Color("bb9dfd")
				tone = tone.lerp(flag,0.76)
			var podium := (world.distance_squared_to(Vector2(0,-16.85))/(2.38*2.38)
				if world.y<0 else world.distance_squared_to(Vector2(-11,12.7))/(2.06*2.06))
			if podium<=1.0:
				var paint := Color("9164d7") if world.y<0 else Color("16a6a7")
				tone = tone.lerp(paint if podium<0.64 else PAPER,0.69)
			image.set_pixel(x,z,tone)
			top[x] = h
			left = h
	image.resize(SIZE,SIZE,Image.INTERPOLATE_BILINEAR)
	var scale_px := SIZE/(Game.Terrain.RADIUS*2.0)
	_paint_forts(image,scale_px)
	return ImageTexture.create_from_image(image)

func _paint_forts(image:Image,scale_px:float) -> void:
	var order := range(Forts.BLOCKS.size())
	order.erase(Forts.BRIDGE)
	order.append(Forts.BRIDGE) # The planks sit above both stone piers.
	var center := Vector2(image.get_size())*0.5
	for i in order:
		var box: AABB = Forts.BLOCKS[i]
		var xy := Vector2(box.position.x,box.position.z)*scale_px+center
		var extent := Vector2(box.size.x,box.size.z)*scale_px
		var rect := Rect2i(Vector2i(xy.round()),Vector2i(extent.round()))
		image.fill_rect(rect.grow(2),INK)
		if i in Forts.CRATES:
			image.fill_rect(rect,Color("ffd38a"))
			image.fill_rect(rect.grow(-3),Color("ca723b"))
			for j in range(3,rect.size.x-3):
				for y in [j,rect.size.y-j-1]:
					image.fill_rect(Rect2i(rect.position+Vector2i(j-1,y-1),Vector2i(3,3)),Color("ffe2a8"))
		elif i==Forts.BRIDGE:
			image.fill_rect(rect,Color("ffc067"))
			var deck := rect.grow_individual(-4,0,-4,0)
			image.fill_rect(deck,Color("9d5343"))
			for y in range(deck.position.y+1,deck.end.y-5,9):
				image.fill_rect(Rect2i(deck.position.x+2,y,deck.size.x-4,6),Color("ffd794"))
		elif i in Forts.PETALS:
			image.fill_rect(rect,Color("ffdc80"))
			image.fill_rect(rect.grow(-2),Color("9962db"))
		else:
			image.fill_rect(rect,Color("cff1ff"))
			image.fill_rect(rect.grow(-2),Color("789db9") if box.position.y>0 else Color("9bbdd4"))

func _map_item(p:Vector2,kind:int,scale_factor:=1.) -> void:
	# Compact white tiles distinguish pickups from the larger coloured fighters.
	draw_set_transform(p,0,Vector2.ONE*scale_factor)
	draw_circle(Vector2.ZERO,7.1,INK,true,-1,true)
	draw_circle(Vector2.ZERO,5.8,PAPER,true,-1,true)
	match kind:
		Game.HEART:
			draw_line(Vector2(-3,0),Vector2(3,0),Color("ed3262"),2.7,true)
			draw_line(Vector2(0,-3),Vector2(0,3),Color("ed3262"),2.7,true)
		Game.BOLT:
			draw_colored_polygon(PackedVector2Array([Vector2(2,-5),Vector2(-4,1),Vector2(-1,1),Vector2(-2,5),Vector2(4,-1),Vector2(1,-1)]),Color("ed8700"))
		Game.BOMB:
			draw_circle(Vector2(-0.6,0.6),3.4,INK,true,-1,true)
			draw_circle(Vector2(2.2,-2.9),1.7,CORAL,true,-1,true)
		Game.HAMMER:
			draw_line(Vector2(-2.5,3.4),Vector2(1,-1.2),INK,2.4,true)
			draw_line(Vector2(-2,-3.4),Vector2(3.5,0.5),Color("7633c7"),3.7,true)
	draw_set_transform(Vector2.ZERO,0)

func _storm_map(game:Game,id:int) -> void:
	var center:=Pick.CENTER
	var r:=Pick.RADIUS
	var angle:float=root.storm_angle
	var cursor:Vector2=root.storm_cursor
	var valid:=Pick.map_point(cursor,angle).is_finite()
	var violet:=Color("ca9bff")
	var projection:=Transform2D(angle,center).scaled_local(Vector2.ONE*r/Game.Terrain.RADIUS)
	draw_rect(Rect2(Vector2.ZERO,C*2.),Color(.028,.019,.107,.88))
	draw_circle(center,r+12.,Color("38255c"),true,-1,true)
	draw_circle(center,r+6.,violet,false,2.5,true)
	draw_set_transform(center,angle)
	draw_texture_rect(_map,Rect2(-Vector2.ONE*r,Vector2.ONE*r*2.),false)
	draw_set_transform(Vector2.ZERO,0.)
	var reach:=r*Game.VORTEX_RADIUS/Game.Terrain.RADIUS
	for g in game.players:
		if g.active and g.vortex_left>0.:
			draw_circle(projection*Vector2(g.vortex_center.x,g.vortex_center.z),reach,Color(.16,.04,.28,.5),true,-1,true)
	if valid:
		draw_circle(cursor,reach,Color(.19,.04,.37,.53),true,-1,true)
		draw_circle(cursor,reach,Color("562b83"),false,6.,true)
		draw_circle(cursor,reach,Color("efdeff"),false,2.,true)
		for i in 24:
			var a:float=i*TAU/24.+root.t*.18
			draw_arc(cursor,reach-8.,a,a+.16,8,violet,3.,true)
	for g in game.players:
		if not g.active or g.dead>0. or g.id==id or g.stealth>0. or not game.visible_to(game.players[id],g.p): continue
		var at:=projection*Vector2(g.p.x,g.p.z).limit_length(Game.Terrain.RADIUS)
		_face(at,13.,g.skin,INK,3.)
	var own:=game.players[id].p
	var marker:=projection*Vector2(own.x,own.z).limit_length(Game.Terrain.RADIUS)
	_face(marker,17.,game.players[id].skin,LEMON,3.)
	_text("我",marker+Vector2(0,33),18,LEMON,4)
	if valid:
		draw_circle(cursor,7.,PAPER,false,2.,true)
		for v:Vector2 in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
			draw_line(cursor+v*10.,cursor+v*19.,PAPER,2.5,true)
	_text("黑色龙卷风",Vector2(720,48),38,PAPER,5,Color("361d62"),true)
	_text("持续 %d 秒    ·    风暴内视野 %d 米    ·    小恶魔免疫"%[Game.VORTEX_DURATION,Game.VORTEX_SIGHT],Vector2(720,88),19,violet,3)
	_box(Vector2(720,757),Vector2(464,54),Color("271943"),26,2,violet)
	_text("左键放置" if valid else "请选择岛内位置",Vector2(615,756),21,LEMON if valid else CORAL)
	_text("右键 / Esc 取消",Vector2(816,756),21,PAPER)

func _radar_storm(eye:Vector2,reach:float,immune:bool) -> void:
	var fill:=Color(.1,.024,.22,.54 if immune else 1.)
	var edge:=Color("d7a3ff")
	var d:=eye.distance_to(MAP_CENTER)
	if d+reach<=MAP_RADIUS:
		draw_circle(eye,reach,fill,true,-1,true)
		draw_circle(eye,reach,edge,false,2.,true)
		return
	# On the coast only draw the two arcs inside the radar disc.
	var direction:=(eye-MAP_CENTER).angle()
	var arc:=acos(clampf((d*d+reach*reach-MAP_RADIUS*MAP_RADIUS)/(2.*d*reach),-1.,1.))
	var coast:=acos(clampf((d*d+MAP_RADIUS*MAP_RADIUS-reach*reach)/(2.*d*MAP_RADIUS),-1.,1.))
	var points:=PackedVector2Array()
	for i in 49:
		points.append(eye-Vector2.from_angle(direction+arc*(i/24.-1.))*reach)
	for i in range(1,24):
		points.append(MAP_CENTER+Vector2.from_angle(direction+coast*(i/12.-1.))*MAP_RADIUS)
	draw_colored_polygon(points,fill)
	draw_arc(eye,reach,direction+PI-arc,direction+PI+arc,49,edge,2.,true)

func _landing_map(foot:Vector3,angle:float) -> void:
	# A forward-facing camera can miss the ground entirely on a double jump.
	# Sample only static terrain below the player, without any actor or item markers.
	const R:=75.
	const REACH:=Game.VORTEX_LANDING_SIGHT
	const ISLAND:=Game.Terrain.RADIUS
	var here:=Vector2(foot.x,foot.z)
	var patch:=Transform2D.IDENTITY.scaled(Vector2.ONE*REACH)*_circle
	if here.length()+REACH>ISLAND:
		# Clip at the coast so water never samples a stretched border texel.
		var island:=Transform2D(0.,-here).scaled_local(Vector2.ONE*ISLAND)*_circle
		var coast:=Geometry2D.intersect_polygons(patch,island)
		patch=coast[0] if not coast.is_empty() else PackedVector2Array()
	draw_circle(MAP_CENTER,R+5.,Color("271943"),true,-1,true)
	draw_circle(MAP_CENTER,R,Color("1f6cbd"),true,-1,true)
	if patch.size()>=3:
		var projection:=Transform2D(angle,MAP_CENTER).scaled_local(Vector2.ONE*(R/REACH))
		var uv:=Transform2D(0.,Vector2.ONE*.5+here/(2.*ISLAND)).scaled_local(Vector2.ONE/(2.*ISLAND))
		draw_colored_polygon(projection*patch,Color(1.,1.,.76),uv*patch,_map)
	draw_circle(MAP_CENTER,R+1.,Color("ca9bff"),false,2.,true)
	for i in range(1,int(REACH)):
		draw_circle(MAP_CENTER,R*i/REACH,Color(1.,1.,1.,.28),false,1.2,true)
	draw_colored_polygon(PackedVector2Array([MAP_CENTER+Vector2(0,-20),MAP_CENTER+Vector2(-6,-11),MAP_CENTER+Vector2(6,-11)]),LEMON)
	draw_circle(MAP_CENTER,9.,INK,true,-1,true)
	draw_circle(MAP_CENTER,6.,LEMON,true,-1,true)
	_text("脚下半径 %d 米"%REACH,MAP_CENTER+Vector2(0,97),18,PAPER,3)

func _radar(game: Game, id: int) -> void:
	var viewer:=game.players[id]
	var ahead: Vector3 = root.view_forward()
	var angle := -atan2(ahead.x,-ahead.z)
	if game.blinded(viewer):
		var label:=MAP_CENTER+Vector2.UP*108.
		_box(label,Vector2(220,42),Color("271943"),18,2,Color("ca9bff"))
		_text("风暴中  ·  视野 %d 米"%Game.VORTEX_SIGHT,label,20,PAPER)
		if not viewer.grounded:
			_landing_map(viewer.p,angle)
		return
	var projection := Transform2D(angle,MAP_CENTER).scaled_local(Vector2.ONE*(MAP_RADIUS/Game.Terrain.RADIUS))
	var half := Vector2.ONE*MAP_RADIUS
	draw_circle(MAP_CENTER+Vector2(0,3),MAP_RADIUS+8,INK,true,-1,true)
	draw_circle(MAP_CENTER,MAP_RADIUS+8,INK,true,-1,true)
	draw_circle(MAP_CENTER,MAP_RADIUS+4,Color("b4efff"),true,-1,true)
	draw_circle(MAP_CENTER,MAP_RADIUS+2,Color("268ba6"),true,-1,true)
	draw_set_transform(MAP_CENTER,angle)
	draw_texture_rect(_map,Rect2(-half,half*2),false)
	draw_set_transform(Vector2.ZERO,0)
	for g in game.players:
		if not g.active or g.vortex_left<=0.: continue
		var eye:=projection*Vector2(g.vortex_center.x,g.vortex_center.z)
		var reach:=MAP_RADIUS*Game.VORTEX_RADIUS/Game.Terrain.RADIUS
		_radar_storm(eye,reach,viewer.skin==1)
	for pad: Vector2 in Game.Terrain.PADS:
		if not game.visible_to(viewer,Vector3(pad.x,0.,pad.y)): continue
		var at := projection*pad
		draw_circle(at,7,INK,true,-1,true)
		draw_circle(at,5.8,AQUA,false,1.9,true)
		draw_polyline(PackedVector2Array([at+Vector2(-3,1.6),at-Vector2(0,1.8),at+Vector2(3,1.6)]),AQUA,1.9,true)
	for d in game.drops:
		if d.delay<=0 and game.visible_to(viewer,d.p):
			_map_item(projection*Vector2(d.p.x,d.p.z),d.kind)
	var p := game.players[id].p
	var origin := projection*Vector2(p.x,p.z).limit_length(Game.Terrain.RADIUS)
	for g in game.players:
		if not g.active or g.dead > 0 or g.id==id or g.stealth>0. or not game.visible_to(viewer,g.p):
			continue
		var pos := projection*Vector2(g.p.x,g.p.z).limit_length(Game.Terrain.RADIUS)
		var face := Vector2(g.facing.x,g.facing.z).rotated(angle).normalized()
		if face.is_zero_approx():
			face = Vector2.UP
		var wing := face.orthogonal()*5.2
		var base := pos+face*3.1
		var accent := Face.tint(g.skin)
		draw_colored_polygon(PackedVector2Array([base-wing,pos+face*13.1,base+wing]),INK)
		draw_circle(pos,7.1,INK,true,-1,true)
		draw_colored_polygon(PackedVector2Array([base-wing*.63,pos+face*11.1,base+wing*.63]),PAPER)
		draw_circle(pos,5.1,accent,true,-1,true)
		if g.p.distance_to(p)<4.4 and ahead.dot(g.p-p)<-0.35:
			var direction := Vector2(g.p.x-p.x,g.p.z-p.z).rotated(angle).normalized()
			var marker := Vector2(720,515)+direction*146
			var edge := direction.orthogonal()*11
			draw_colored_polygon(PackedVector2Array([marker+direction*18,marker-edge,marker+edge]),INK)
			draw_colored_polygon(PackedVector2Array([marker+direction*13,marker-edge*0.69+direction*2,marker+edge*0.69+direction*2]),accent)
	var tip := PackedVector2Array([origin+Vector2(0,-12),origin+Vector2(9,9),origin+Vector2(0,5),origin+Vector2(-9,9)])
	draw_colored_polygon(tip,LEMON)
	tip.append(tip[0])
	draw_polyline(tip,INK,2.6,true)
	draw_line(origin+Vector2(0,-7),origin+Vector2(0,1),PAPER,2.2,true)

static func finish_threat(attacker:Game.Fighter, target:Game.Fighter) -> bool:
	return attacker.skin==2 and attacker.hunt>0. and target.bleeding>0. and not Game.invulnerable(target)

static func _control_status(f:Game.Fighter) -> String:
	if f.dead>0 or not f.active:
		return ""
	if f.frozen>0:
		return ("冰裂 %.1f" if f.ice_cracked else "冻结 %.1f")%maxf(.1,f.frozen)
	if f.pull_left>0:
		return "吸扯"
	if f.wall_stun>0:
		return "眩晕"
	if f.paralysis>0:
		return "麻痹"
	if f.slowed>0:
		return "减速 %.1f"%maxf(.1,f.slowed)
	if f.bleeding>0:
		return "流血 ×2  %.1f"%maxf(.1,f.bleeding)
	return ""

static func _control_tint(f:Game.Fighter) -> Color:
	if f.frozen>0 or f.slowed>0:
		return AQUA
	if f.bleeding>0: return CORAL
	return Color("dda2ff") if f.pull_left>0 else LEMON

func _overhead(f:Game.Fighter, at:Vector2, occupied:Array[Rect2], valid:bool, locked:bool, finish:bool, highlighted:=false) -> void:
	var status := _control_status(f)
	var tone := LEMON
	if status!="":
		tone=_control_tint(f)
	elif Game.armored(f):
		status="霸体"
	elif f.skin==3 and f.cast_pending:
		status="蓄力"
		tone=AQUA
	elif f.poisoned>0:
		status="中毒"
		tone=Color("cdff50")
	var title:String = root.player_name(f.id) if f.human else ""
	# Move the name, damage and status as a unit when players overlap.
	var percent := "%d%%"%f.hp
	var flash := smoothstep(0.18,0.44,_pulse[f.id])
	var fs := 21+roundi(flash*5)
	var pct_width := maxf(61,-2.0*_text_offset(percent,fs,true).x+18)+(60 if finish else 0)
	var width := maxf(pct_width,minf(136,-2.0*_text_offset(title,17).x))
	if status!="":
		width = maxf(width,90)
	var size_px := Vector2(width+12,36+23*int(title!="")+23*int(status!=""))
	var plate := Rect2(at-Vector2(size_px.x*0.5,size_px.y-8),size_px)
	plate.position.x = clampf(plate.position.x,6,1434-size_px.x)
	for i in occupied.size():
		var moved := false
		for prev in occupied:
			if plate.intersects(prev):
				plate.position.y = prev.position.y-size_px.y-1
				moved = true
		if not moved:
			break
	if plate.position.y<0:
		plate.position.y = maxf(0,at.y-size_px.y+8)
	occupied.append(plate)
	var p := Vector2(plate.get_center().x,plate.end.y-18)
	if plate.end.y<at.y-5:
		draw_line(at-Vector2(0,5),Vector2(at.x,plate.end.y),Color(PAPER,.68),1.5,true)
	_box(p,Vector2(pct_width,32),INK,15,3 if highlighted else (2 if valid else 0),AQUA if highlighted else (LEMON if locked else CORAL))
	_text(percent,p-Vector2(30 if finish else 0,1),fs,_percent_color(f),0,INK,true)
	if finish:
		var chip := p+Vector2(pct_width*.5-33,0)
		_box(chip,Vector2(58,24),Color("ff8b81"),11)
		_text("%d/100"%root.game.players[root.me].hunt_damage[f.id],chip-Vector2(0,1),15,NIGHT,0,INK,true)
	if title!="":
		_fitted(title,p-Vector2(0,29),136,17,PAPER,5)
	if status!="":
		_text(status,Vector2(p.x,plate.position.y+11),18,tone,5)
	if f.power > 0.14:
		_box(p+Vector2(0,17),Vector2((pct_width-12)*f.power,4),Color("ff9b24"),2)
	if f.bolt > 0:
		_map_item(p+Vector2(pct_width*0.5+9,-15),Game.BOLT)
	if locked:
		for sign_x in [-1,1]:
			var side := p+Vector2((pct_width*0.5+11)*sign_x,0)
			draw_colored_polygon(PackedVector2Array([side+Vector2(0,-8),side+Vector2(0,8),side-Vector2(9*sign_x,0)]),INK)
			draw_colored_polygon(PackedVector2Array([side+Vector2(0,-5),side+Vector2(0,5),side-Vector2(6*sign_x,0)]),LEMON)

func _slot(game: Game, f: Game.Fighter, status: String) -> void:
	var special := Vector2(C.x,ACTION_Y)
	if f.held==Game.BOMB and f.dead<=0:
		var spot:=Vector2(1266,ACTION_Y)
		var hint:="高抛 · 二次弹跳" if root.throw_distance()>=Game.HIGH_THROW else "低抛 · 贴地滚动"
		_box(spot,Vector2(282,86),INK,24)
		_box(spot+Vector2(-90,0),Vector2(56,54),LEMON,15)
		_fitted(root.controls.primary("use"),spot+Vector2(-90,0),48,28,INK,0,true)
		var remaining:=maxf(.0,Game.BOMB_FUSE-f.bomb_age)
		_text("投掷  %.1f 秒"%maxf(.1,remaining),spot+Vector2(32,-16),23,CORAL if remaining<1.5 else PAPER)
		var width:=238.*remaining/Game.BOMB_FUSE
		draw_line(spot+Vector2(-119,35),spot+Vector2(-119+width,35),CORAL if remaining<1.5 else LEMON,4.,true)
		_fitted(hint,spot+Vector2(32,15),185,17,Color("b6e4ff"))
	var cloaked := f.stealth>0. and f.dead<=0.
	var blink:=f.ice_steps>0
	var storm:=Game.vortex_ready(f)
	var in_wind:=Game.vortex_dash(f)
	var ready := f.ledge==0 and f.frozen<=0. and ((f.skill_cd<=0 and (f.vortex_left<=0 or in_wind)) or storm or blink)
	var aiming:bool=root.preview_skin==f.skin or (f.skin==3 and f.cast_pending)
	var rim:=Color("d3a1ff") if cloaked or storm or f.vortex_left>0. else (AQUA if aiming or blink else Color("43648c"))
	_box(special+Vector2(0,4),Vector2(282,86),SLOT_SHADOW,23)
	_box(special,Vector2(282,86),Color("361d62") if cloaked else INK,23,2,rim)
	_box(special+Vector2(-90,0),Vector2(56,54),Face.tint(f.skin).lightened(0.23) if ready else Color("365573"),15)
	_fitted(root.controls.primary("skill"),special+Vector2(-90,0),48,28,INK if ready else PAPER,0,true)
	if f.skin==1 and f.vortex_left<=0.:
		for i in Game.VORTEX_COST:
			var pip:=special+Vector2(-88+i*44,-43)
			_box(pip,Vector2(39,11),Color("eca9ff") if i<f.devil_energy else Color("53628f"),5,2,INK)
	if f.frozen>0. or f.ledge!=0:
		var title:String="黑色龙卷风" if storm else ("冰闪  ×%d"%f.ice_steps if blink else Game.SKILL_NAMES[f.skin])
		_text(title,special+Vector2(30,-12),23,PAPER)
		_fitted("抓边中 · 不能使用" if f.ledge!=0 else "冻结中 · 不能使用",special+Vector2(30,16),186,17,ICE)
		_slot_status(game,f,status)
		return
	if storm or f.vortex_left>0. or blink:
		var title:="黑色龙卷风"
		var caption:="能量已满  ·  打开地图"
		if blink:
			title="冰闪  ×%d"%f.ice_steps
			caption=("准星落地" if root.step_spot.is_finite() else "请瞄准岛内")+"  ·  %.1f 秒"%f.skill_cd
		elif not storm:
			title="风暴  %.1f 秒"%f.vortex_left
			caption="返回风暴内冲刺" if not in_wind else ("松开穿墙冲刺" if aiming else ("穿墙冲刺  ·  就绪" if ready else "穿墙冲刺  ·  %.1f 秒"%f.skill_cd))
		_text(title,special+Vector2(30,-12),23,LEMON if ready else PAPER)
		_fitted(caption,special+Vector2(30,16),186,17,rim)
		_slot_status(game,f,status)
		return
	if cloaked:
		_text("隐身  %.1f 秒"%maxf(.1,f.stealth),special+Vector2(30,-15),23,PAPER,0,INK,true)
		var prompt:="松开 %s · 穿墙冲刺" if root.preview_skin==1 else "按住 %s · 查看范围"
		_fitted(prompt%root.controls.primary("skill"),special+Vector2(30,13),184,18,Color("e5caff"))
		var extent:=238.*clampf(f.stealth/Game.STEALTH_TIME,0.,1.)
		draw_line(special+Vector2(-119,33),special+Vector2(-119+extent,33),Color("d6a1ff"),4.,true)
		_slot_status(game,f,status)
		return
	_text(Game.SKILL_NAMES[f.skin],special+Vector2(30,-12),23,LEMON if ready else PAPER)
	if f.skin==3 and f.cast_pending:
		var freeze := Game.ice_duration(f.ice_charge)
		var hint_ice := "松开减速 50%" if freeze<=0. else "松开冻结 %.1f 秒"%freeze
		_fitted(hint_ice,special+Vector2(30,16),186,18,AQUA)
	elif root.preview_skin==f.skin:
		_fitted("松开 %s 释放"%root.controls.primary("skill"),special+Vector2(30,16),186,18,AQUA)
	elif f.cast_pending:
		var progress := clampf((f.cast_length-f.cast)/Game.CAST_DELAY[f.skin],0.,1.)
		_box(special+Vector2(30,16),Vector2(130,8),Color("365573"),4)
		if progress>0:
			_box(special+Vector2(-35+65*progress,16),Vector2(130*progress,8),LEMON,4)
	else:
		var detail := "就绪" if ready else "%.1f 秒"%maxf(.1,f.skill_cd)
		if f.skin==0:
			detail += "  ·  撞墙晕眩 1 秒"
		elif f.hunt>0.:
			detail = "斩杀窗口 %.1f 秒"%f.hunt
		elif ready and f.skin==1:
			detail = "隐身 %d 秒 · 再按穿墙"%Game.STEALTH_TIME
		elif ready and f.skin==3:
			detail = "点按减速 · 长按冻结"
		elif ready and f.skin==2 and (Game.hard_controlled(f) or f.hitstop>0.):
			detail = "可反击"
		_fitted(detail,special+Vector2(30,16),186,17,Color("b6e4ff"))
	_slot_status(game,f,status)

func _slot_status(game:Game,f:Game.Fighter,status:String) -> void:
	if f.dead>0:
		return
	if f.combo_left>0 and f.combo>=2:
		_text("%d 连击！"%f.combo,Vector2(138,343),32,LEMON,8,INK,true)
	if f.poisoned>0:
		_text("中毒  +7%",Vector2(166,303),24,Color("c6ff34"),6,INK,true)
	if f.ledge!=0:
		if f.ledge==1:
			_box(Vector2(720,650),Vector2(294,46),INK,20,2,AQUA)
			_fitted("%s 上拉  ·  反向松手"%root.controls.primary("jump"),Vector2(720,650),266,22,AQUA)
		return
	if status!="" or f.stun>0 or f.cast>0.065 or f.cast_pending or f.diving or f.dive_recovery>0:
		return
	if f.carrying>=0 or game.nearby_ice(f,true):
		var throw_key:String = root.controls.primary("throw")
		var text_ice:=throw_key+"   举起冰块"
		if f.carrying>=0:
			text_ice=throw_key+"   投出冰块   %.1f s"%maxf(.1,game.players[f.carrying].frozen)
			_ice_path(f)
		_box(Vector2(720,650),Vector2(250,46),INK,20,2,AQUA)
		_fitted(text_ice,Vector2(720,650),226,22,AQUA)

func _ice_path(f:Game.Fighter) -> void:
	# Preview the free flight up to cover. Discrete gravity matches the 60 Hz step.
	var aim:Vector3=root.view_forward()
	var start:=f.p+Vector3.UP*1.90+aim*0.16
	var previous:=start
	var v:=Game.ice_velocity(aim)
	for i in range(2,47,2):
		var t:=i/60.0
		var pos:=start+v*t-Vector3.UP*(Game.GRAVITY*0.5*t*(t+1.0/60))
		if Game.Cover.occupied(pos) or pos.y<Game.Cover.floor_at(pos,previous.y+0.08,0.24):
			break
		previous=pos
		var center:=pos+Vector3.UP
		if i>4 and root.camera.is_position_in_frustum(center):
			var s:Vector2=root.camera.unproject_position(center)
			draw_circle(s,5.0,INK,true,-1,true)
			draw_circle(s,3.3,AQUA,true,-1,true)

func _action_meter(x: int, key: String, label: String, cooldown: float, duration: float,
		color: Color, active: bool = false) -> void:
	var center := Vector2(x,ACTION_Y+5)
	var fill := 1.0 - clampf(cooldown / duration,0.,1.)
	var key_size := 38 if key.length()>1 else 27
	_box(center+Vector2(0,4),Vector2(146,74),SLOT_SHADOW,20)
	_box(center,Vector2(146,74),INK,20,2,color if active else Color("43648c"))
	_box(center+Vector2(-34,-6),Vector2(key_size+6,31),color if active or fill>=1. else Color("355374"),9)
	_fitted(key,center+Vector2(-34,-7),key_size+2,17,INK if active or fill>=1. else PAPER,0,true)
	_text(label,center+Vector2(25,-6),20,color if active else PAPER)
	_box(center+Vector2(0,21),Vector2(112,5),Color("355374"),3)
	if fill > 0.:
		_box(center+Vector2(56*(fill-1),21),Vector2(112*fill,5),color,3)

func _portrait_glint(p:Vector2,r:float,age:float) -> void:
	# Slide the reflection across the same circle as the portrait. The local
	# x axis points down and right, and the reflection never leaves the disc.
	var phase:=fmod(age,2.1)
	if phase>=1.: return
	if not _glint:
		var ramp:=Gradient.new()
		ramp.offsets=PackedFloat32Array([.40,.43,.45,.463,.489,.504,.526,.595])
		ramp.colors=PackedColorArray([Color(1,1,1,0),Color(1,1,1,.39),Color(1,1,1,.04),
			Color(1,1,1,.04),Color(1,1,1,.54),Color(1,1,.97,.78),Color(1,.98,.79,.33),Color(1,.95,.74,0)])
		_glint=GradientTexture1D.new()
		_glint.gradient=ramp
	var shift:=lerpf(-1.65,1.65,phase)
	var uv:=PackedVector2Array()
	for v in _circle:
		uv.append(Vector2(.5+(v.x-shift)/6.,.5))
	draw_set_transform(p,PI/4.,Vector2.ONE*r)
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(),_indices,_circle,PackedColorArray([Color.WHITE]),uv,PackedInt32Array(),PackedFloat32Array(),_glint.get_rid())
	draw_set_transform(Vector2.ZERO,0)

func _star_sprite(p:Vector2,r:float,angle:float) -> void:
	if not _gold_star:
		var img:=Image.new()
		img.load_svg_from_string("""<svg xmlns="http://www.w3.org/2000/svg" width="40" height="40" viewBox="0 0 64 64">
			<defs><linearGradient id="gold" x2="0" y2="1">
				<stop stop-color="#fffce3"/><stop offset=".45" stop-color="#ffe953"/><stop offset="1" stop-color="#ff9d12"/>
			</linearGradient></defs>
			<path d="M32 5 L41 22 60 25 46 39 49 58 32 49 15 58 18 39 4 25 23 22Z"
				stroke="#a65212" stroke-width="4" stroke-linejoin="round" fill="url(#gold)"/>
			<path d="M17 28 L26 26 32 15" fill="none" stroke="white" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/>
		</svg>""")
		_gold_star=ImageTexture.create_from_image(img)
	draw_set_transform(p,angle,Vector2.ONE*r)
	draw_texture_rect(_gold_star,Rect2(-1,-1,2,2),false)
	draw_set_transform(Vector2.ZERO,0)

func _match_point_stars(p:Vector2,age:float) -> void:
	var at:=p+Vector2(-35,-1)
	var pulse:=sin(age*TAU/2.1)
	_star_sprite(at+Vector2(5,-17),7.2+.9*pulse,.28)
	_star_sprite(at+Vector2(-10,13),6.4-.8*pulse,-.28)
	_star_sprite(at+Vector2(8,14),5.6+.65*pulse,.15)
	_star_sprite(at,14.5+pulse,-.18+.08*pulse)
	_star(at+Vector2(-12,-12),4.+1.3*sin(age*7.),PAPER,-PI*.5,4)
	_star(at+Vector2(14,-21),3.3+sin(age*8.),PAPER,-PI*.5,4)

func _roster_name(s:String,p:Vector2,own:bool) -> void:
	# Preserve the entire nickname and seat suffix, even for eight Hanzi.
	const WIDTH:=103.
	var size_px:=17
	var width:=-2.*_text_offset(s,size_px).x
	if width>WIDTH:
		size_px=maxi(14,floori(size_px*WIDTH/width))
		width=-2.*_text_offset(s,size_px).x
	draw_set_transform(p,0,Vector2(minf(1.,WIDTH/maxf(1.,width)),1.))
	_text(s,Vector2.ZERO,size_px,LEMON if own else PAPER)
	draw_set_transform(Vector2.ZERO,0)

func _battle_roster(game:Game,me:int) -> void:
	# Preserve seat order through a KO, duplicate hero picks and respawns.
	var left:=ceili(game.player_count*.5)
	const STEP:=112.
	for side:int in [-1,1]:
		var n:=left if side<0 else game.player_count-left
		if n<=0: continue
		var length:=STEP*n
		var at:=Vector2(C.x+side*(99.+length*.5),61)
		_box(at,Vector2(length,108),Color(INK,.88),19)
		for i in n:
			var f:=game.players[left-1-i if side<0 else left+i]
			if not f.active: continue
			var p:=Vector2(C.x+side*(155.+i*STEP),37)
			if i>0:
				var divider:=p.x-side*STEP*.5
				draw_line(Vector2(divider,22),Vector2(divider,100),Color(PAPER,.15),1.)
			var own:=f.id==me
			var out:=f.dead>0.
			var point:=Game.match_point(f)
			var rim:=LEMON if own or point else (CORAL if out else Color("ccedff"))
			if point:
				draw_circle(p,30.,Color(LEMON,.24+.07*sin(root.t*4.)),true,-1,true)
			_face(p,24.,f.skin,rim,3. if own or point else 2.)
			if point:
				_portrait_glint(p,24.,_point_age[f.id])
			if out:
				draw_circle(p,24.,Color(INK,.74),true,-1,true)
				var elapsed:=1.-clampf(f.dead/Game.KO_TIME,0.,1.)
				draw_arc(p,25.,-PI*.5,-PI*.5+TAU*elapsed,44,AQUA,3.,true)
				_text("%.1f"%maxf(.1,f.dead),p,21,PAPER,3,INK,true)
			if point:
				_match_point_stars(p,_point_age[f.id])
			if own:
				var tag:=p+Vector2(23,-17)
				draw_circle(tag,12.,INK,true,-1,true)
				draw_circle(tag,10.,LEMON,true,-1,true)
				_text("我",tag,13,INK,0,INK,true)
			_roster_name(root.player_name(f.id),p+Vector2(0,37),own)
			var badge:=p+Vector2(0,61)
			_box(badge,Vector2(100 if point else 78,24),SLOT_SHADOW,12,2 if own else 0,rim)
			if point:
				var label:=badge-Vector2(29,0)
				_box(label,Vector2(42,24),LEMON,11)
				_text("赛点",label,15,INK,0,INK,true)
				badge.x+=20.
			if out:
				_text("复活中",badge,15,Color("ffaaa6"),0,INK,true)
			else:
				_fitted("%d%%"%f.hp,badge,53. if point else 68.,19,_percent_color(f),0,true)
	var timer:=Vector2(C.x,50)
	var remaining:=ceili(game.clock)
	_box(timer+Vector2(0,4),Vector2(188,72),SLOT_SHADOW,28)
	_box(timer,Vector2(188,72),INK,28,2,Color("527498"))
	_text("%02d:%02d"%[floori(remaining/60.),remaining%60],timer-Vector2(0,1),38,LEMON if remaining<=15 else PAPER,0,INK,true)

func _ranking_hint(game:Game) -> void:
	var p:=MAP_CENTER+Vector2(0,MAP_RADIUS+39.)
	var active:bool=root.ranking_open
	_box(p,Vector2(158,42),INK,21,2 if active else 0,AQUA)
	_box(p-Vector2(43,0),Vector2(46,25),AQUA if active else PAPER,7)
	_text("Tab",p-Vector2(43,0),16,INK,0,INK,true)
	_text("松开收起" if active else "实时排行",p+Vector2(27,0),18,PAPER)
	if root.room.mode!=Room.SINGLE:
		var total:=0
		for g in game.players:
			total+=int(g.active and g.human)
		_text("联机  %d / %d"%[total,game.player_count],p+Vector2(0,39),18,PAPER,5)

func _live_table(game:Game,me:int) -> void:
	var ordered:=game.ranking()
	# Fit between the top portraits and the danger / item badges at six seats.
	const ROW_STEP:=51.
	var height:=108.+ordered.size()*ROW_STEP
	var x:=297.
	var y:=330.-height*.5
	var center:=Vector2(x,y+height*.5)
	_box(center+Vector2(0,6),Vector2(542,height),SHADE,25)
	_box(center,Vector2(542,height),Color("0e2244f2"),25,2,Color("59799c"))
	# Three podium bars for the header.
	for i in 3:
		var h:float=[13.,24.,19.][i]
		_box(Vector2(57+10*i,y+44-h*.5),Vector2(7,h),LEMON,3)
	_text("实时排行",Vector2(153,y+32),26,PAPER,0,INK,true)
	_text("先得 %d 分获胜"%Game.LIMIT,Vector2(477,y+32),17,AQUA)
	var header:=y+77.
	draw_line(Vector2(46,y+58),Vector2(548,y+58),Color("365579"),1.5)
	var muted:=Color("b3cce8")
	_text("名次",Vector2(70,header),16,muted)
	_text("玩家",Vector2(191,header),16,muted)
	_text("得分",Vector2(329,header),16,LEMON)
	_text("总伤害",Vector2(414,header),16,muted)
	_text("受击",Vector2(508,header),16,muted)
	const MEDALS:=[LEMON,Color("e2edff"),Color("ffa573")]
	for i in ordered.size():
		var f:=ordered[i]
		var own:=f.id==me
		var row:=y+120.+ROW_STEP*i
		_box(Vector2(x,row),Vector2(514,46),Color("25476a") if own else Color("1a3455"),13,2 if own else 0,AQUA)
		var rank_color:Color=MEDALS[i] if i<3 else muted
		_text(str(i+1),Vector2(70,row),23,rank_color,0,INK,true)
		_face(Vector2(117,row),18.,f.skin,LEMON if own else Color("95b4d4"),2.)
		var name_text:String=root.player_name(f.id)
		_fitted(name_text,Vector2(205 if own else 218,row),117 if own else 143,19,PAPER)
		if own:
			_box(Vector2(277,row),Vector2(23,23),AQUA,8)
			_text("我",Vector2(277,row),15,INK,0,INK,true)
		if Game.match_point(f):
			_box(Vector2(329,row),Vector2(65,28),LEMON,10)
			_text("%d 赛点"%f.score,Vector2(329,row),16,INK,0,INK,true)
		else:
			_text(str(f.score),Vector2(329,row),23,LEMON,0,INK,true)
		_fitted("%d%%"%f.damage,Vector2(414,row),86,20,PAPER,0,true)
		if f.dead>0.:
			_text("复活 %.1f"%maxf(.1,f.dead),Vector2(508,row),16,CORAL)
		else:
			_fitted("%d%%"%f.hp,Vector2(508,row),79,19,_percent_color(f),0,true)

func _personal_score(f:Game.Fighter,danger:bool) -> void:
	var at:=Vector2(198,734)
	_box(at+Vector2(0,4),Vector2(350,104),SLOT_SHADOW,36)
	_box(at,Vector2(350,104),INK,36,3 if danger else 0,CORAL)
	_percent_ring(f,at-Vector2(119,0))
	var punch:=smoothstep(.18,.42,_pulse[f.id])
	_fitted("%d%%"%f.hp,at+Vector2(-15,-2.-punch*3),104,43+roundi(8*punch),_percent_color(f),0,true)
	draw_line(at+Vector2(46,-26),at+Vector2(46,26),Color("3f5b80"),2.,true)
	_fitted(root.player_name(f.id),at+Vector2(108,-16),108.,19,PAPER)
	for i in Game.LIMIT:
		_star(at+Vector2(66+i*21,15),10.8,LEMON if i<f.score else Color("506e94"))
	if danger:
		_box(Vector2(96,566),Vector2(142,39),INK,18,2,CORAL)
		_face(Vector2(47,566),12,2,LEMON,1)
		_text("斩杀危险",Vector2(109,565),19,Color("ff958a"),0,INK,true)

func _announcement() -> void:
	var who:int=root.announcement_actor
	var score:int=root.announcement_points
	var elapsed:float=root.announcement_duration-root.announcement_time
	var entry:=smoothstep(0.0,0.13,elapsed)
	var exit:=smoothstep(0.0,0.13,root.announcement_time)
	var reveal:=minf(entry,exit)
	var x:=RANK_BANNER_X if root.ranking_open else C.x+(1-entry)*74
	var center:=Vector2(x,155.-(1-reveal)*190.)
	var win:=score==Game.LIMIT
	var tint:=LEMON if win or score==1 else Color("ff9060")
	var size_px := 33 if win else 29
	var width := -2.0*_text_offset(root.announcement,size_px,true).x
	var extra := clampf((width-228)*.5,0,68 if root.ranking_open else 118)
	var p:=PackedVector2Array([center+Vector2(-188-extra,-31),center+Vector2(198+extra,-31),center+Vector2(169+extra,31),center+Vector2(-216-extra,31)])
	draw_colored_polygon(p,INK)
	draw_line(center+Vector2(-214-extra,31),center+Vector2(169+extra,31),tint,5,true)
	_face(center+Vector2(-158-extra,0),28,root.game.players[who].skin,tint,3)
	_fitted(root.announcement,center+Vector2(0,-1),228+extra*2,size_px,tint,0,true)
	_star(center+Vector2(143+extra,0),16+5*sin(PI*entry),tint,-PI/2+0.4*(1-entry))
	for side in [-1,1]:
		var flare:=1-smoothstep(0.17,0.51,elapsed)
		if flare>0.01:
			_star(center+Vector2(side*(204+extra+29*(1-flare)),-13*side),14*flare,PAPER,0,4)

func ice_reticle(f:Game.Fighter,tip:=Vector3.INF) -> Vector2:
	# The white mouse sight can be looking at a completely different
	# target. Measure depth along the actual beam, including solid cover.
	var camera:Camera3D=root.camera
	if tip==Vector3.INF:
		tip=IceProjection.aim_point(root.game,f)
	var offset:Vector2
	if camera.is_position_behind(tip):
		var local:=camera.to_local(tip)
		offset=Vector2(local.x,-local.y).normalized()*1600.
	else:
		offset=camera.unproject_position(tip)-C
	var edge:=maxf(absf(offset.x)/(C.x-48.),absf(offset.y)/(C.y-62.))
	return C+offset/maxf(1.,edge)

func _crosshair(f:Game.Fighter,compact:bool) -> void:
	var charging := f.skin==3 and f.cast_pending
	var sight:Vector2=root.sight_pixel()
	var tint := AQUA if charging else PAPER
	var marker:=ice_reticle(f) if charging else sight
	if f.ice_steps>0 and Game.can_ice_step(f):
		var valid:bool=root.step_spot.is_finite()
		draw_circle(sight,19.,AQUA if valid else Color(.8,.85,1.,.5),false,2.,true)
		if valid:
			_text("%.1f m"%f.p.distance_to(root.step_spot),sight+Vector2(0,36),16,AQUA,3)
	# Wrap the meter around a ground impact so its dial and timer never
	# cover the eyes. For airborne or elevated targets keep a small reticle.
	var radius:=19.
	if charging and root.ice_projection.visible:
		var ground:Vector3=root.ice_projection.global_position
		var cam:Camera3D=root.camera
		if not cam.is_position_behind(ground):
			var foot:=cam.unproject_position(ground)
			var rim:=cam.unproject_position(ground+cam.basis.x*(IceProjection.RADIUS*.85))
			var size_px:=clampf(foot.distance_to(rim),radius,92.)
			radius=lerpf(radius,size_px,1.-smoothstep(.17,.48,marker.distance_to(foot)/size_px))
	if marker.distance_squared_to(sight)>100.:
		# Show the intended mouse direction as well as the current beam.
		if marker.distance_to(sight)>39.:
			for d:Vector2 in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
				draw_line(sight+d*4.,sight+d*11.,INK,4.,true)
				draw_line(sight+d*4.,sight+d*10.,PAPER,2.,true)
			if marker.distance_to(sight)>radius+40.:
				var dir:=marker.direction_to(sight)
				var a:=marker+dir*(radius+10.)
				var b:=sight-dir*16.
				draw_dashed_line(a,b,Color(INK,.7),3.,6.,true,true)
				draw_dashed_line(a,b,Color(AQUA,.85),1.5,6.,true,true)
		draw_circle(sight,3.3,INK,true,-1,true)
		draw_circle(sight,2.,PAPER,true,-1,true)
	if not compact or charging:
		var ticks:=maxf(0.,radius-19.)
		for direction:Vector2 in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
			draw_line(marker+direction*(5.+ticks),marker+direction*(15.+ticks),INK,4.5,true)
			draw_line(marker+direction*(6.+ticks),marker+direction*(14.+ticks),tint,2.3,true)
	draw_circle(marker,3.1,INK,true,-1,true)
	draw_circle(marker,1.8,tint,true,-1,true)
	if not charging:
		return
	var progress := clampf(f.ice_charge/Game.ICE_CHARGE_FULL,0.,1.)
	var threshold := TAU*Game.ICE_CHARGE_MIN/Game.ICE_CHARGE_FULL-PI*.5
	var tone := LEMON if progress>=.999 else AQUA
	draw_arc(marker,radius,0,TAU,80,Color(INK,.62),3.6,true)
	draw_arc(marker,radius,-PI*.5,progress*TAU-PI*.5,80,tone,2.4,true)
	draw_line(marker+Vector2.from_angle(threshold)*(radius-3),marker+Vector2.from_angle(threshold)*(radius+3),PAPER,2.2,true)
	var freeze := Game.ice_duration(f.ice_charge)
	var hint := "减速" if freeze<=0. else "%.1f s"%freeze
	var side:=-1. if marker.x>C.x*2.-radius-65. else 1.
	_text(hint,marker+Vector2(side*(radius+28.),-18.),17,tone,4,INK,true)

func _draw_stealth(seconds:float) -> void:
	# Keep the view around the reticle clear and draw the HUD above the tint.
	if not _stealth_edge:
		var img:=Image.create(192,108,false,Image.FORMAT_RGBA8)
		for y in 108:
			for x in 192:
				var u:=absf(2.*x/191.-1.)
				var v:=absf(2.*y/107.-1.)
				var mask:=1.-(1.-pow(u,10.))*(1.-pow(v,8.))
				img.set_pixel(x,y,Color(.47,.08,.91,.61*mask))
		_stealth_edge=ImageTexture.create_from_image(img)
	var pulse:=.89+.11*cos(TAU*seconds*(2. if seconds<=1. else 1.))
	draw_texture_rect(_stealth_edge,Rect2(Vector2.ZERO,C*2.),false,Color(1.,1.,1.,pulse))

func _punch_ring(cam:Camera3D,at:Vector3,bomb:=false) -> bool:
	# A constant HUD radius keeps the target's face readable at close range.
	const RADIUS:=10.5
	const OUTLINE_WIDTH:=10.
	const RIM:=RADIUS+OUTLINE_WIDTH*.5
	const GLOW_WIDTH:=22.
	const HALO:=RIM+GLOW_WIDTH
	if not cam.is_position_in_frustum(at) or not Game.clear_line_between(cam.global_position,at):
		return false
	var center:=cam.unproject_position(at)
	# Cache a transparent-centred halo so the aim point and bomb stay crisp.
	if not _punch_glow:
		_punch_glow=GradientTexture2D.new()
		_punch_glow.width=112
		_punch_glow.height=112
		_punch_glow.fill=GradientTexture2D.FILL_RADIAL
		_punch_glow.fill_from=Vector2(.5,.5)
		_punch_glow.fill_to=Vector2(1.,.5)
		var fade:=Gradient.new()
		fade.set_color(0,Color(Color.WHITE,0.))
		fade.set_color(1,Color(Color.WHITE,0.))
		for stop in [[RIM-3.,0.],[RIM,.8],[RIM+GLOW_WIDTH*.18,.65],[RIM+GLOW_WIDTH*.42,.29],[RIM+GLOW_WIDTH*.68,.08]]:
			fade.add_point(stop[0]/HALO,Color(Color.WHITE,stop[1]))
		_punch_glow.gradient=fade
	draw_texture_rect(_punch_glow,Rect2(center-Vector2.ONE*HALO,Vector2.ONE*HALO*2.),false)
	if bomb: _map_item(center,Game.BOMB)
	draw_circle(center,RADIUS,INK,false,OUTLINE_WIDTH,true)
	draw_circle(center,RADIUS,Color.WHITE,false,6.5,true)
	# Only the bright core can obscure the crosshair arms.
	return center.distance_to(root.sight_pixel())<RIM+12.+16.

func _draw_punch_targets(game:Game,viewer:Game.Fighter,cam:Camera3D) -> bool:
	if game.countdown>0. or root.popup!="" or root.choosing_storm or root.preview_skin>=0 or root.finale>0.:
		return false
	var guide=root.guide
	if guide.bomb_target:
		var slot:=game.bombs.find(guide.bomb_target)
		if slot>=0 and root.projectiles[slot].visible:
			return _punch_ring(cam,root.projectiles[slot].global_position,true)
		return false
	var compact:=false
	for id:int in guide.targets:
		var target:=game.players[id]
		var actor:Face=root.avatars[id]
		if target==viewer or not actor.visible or target.stealth>0. or not game.visible_to(viewer,target.p):
			continue
		if _punch_ring(cam,actor.head_world_position()): compact=true
	return compact

func _play_hud() -> void:
	var game: Game = root.game
	var id: int = root.me
	var f := game.players[id]
	var cam: Camera3D = root.camera
	var guide: Node3D = root.guide
	if root.victory.winner>=0:
		_victory()
		return
	if root.sweep_cut.age>=0.:
		_sweep_replay()
		return
	if f.stealth>0. and f.dead<=0.:
		_draw_stealth(f.stealth)
	var compact_sight:=_draw_punch_targets(game,f,cam)
	var labels_shown:Array[Rect2] = []
	var danger := false
	for g in game.players:
		if not g.active or g.dead > 0 or g.id == id or g.stealth>0. or not game.visible_to(f,g.p):
			continue
		# An enemy behind the camera can still reach the local fighter.
		danger = danger or finish_threat(g,f)
		var pos: Vector3 = root.avatars[g.id].position
		var head := pos + Vector3.UP * (2.18 if g.skin==1 else 1.98)
		if g.frozen>0:
			head=pos+Vector3.UP*2.44
		elif g.dive_windup>0 or g.cast_pending:
			# Leave the raised gloves and recovery stars visible below the label.
			head=pos+Vector3.UP*2.84
		elif g.dive_recovery>0 or g.wall_stun>0 or g.paralysis>0:
			head=pos+Vector3.UP*2.52
		if g.held==Game.BOMB:
			head.y=maxf(head.y,pos.y+3.23)
		if not cam.is_position_in_frustum(head):
			continue
		var dist := head.distance_to(cam.position)
		if dist<1.5:
			continue
		var hidden := false
		for i in 9:
			var at := head.lerp(cam.position,(i+1)/10.0)
			if Game.flat(at).length()<Game.Terrain.RADIUS and Game.level(at)>at.y:
				hidden = true
				break
		if hidden or Game.Cover.blocked(head,cam.position):
			continue
		var s := cam.unproject_position(head)
		var jolt:=smoothstep(0.22,0.44,_pulse[g.id])
		s+=Vector2(4.0*sin(119*_pulse[g.id]),-7.0)*jolt
		var valid: bool = root.debug_mode and guide.visible and g.id in guide.targets
		var highlighted:bool=(root.preview_targets & (1<<g.id))!=0
		_overhead(g,s,labels_shown,valid,valid and guide.locked_id==g.id,finish_threat(f,g),highlighted)
		if g.shield>0:
			var middle := cam.unproject_position(pos+Vector3.UP)
			var size_px := minf(135.0,middle.distance_to(s)*1.09)
			draw_arc(middle,size_px,0,TAU,48,Color(0.7,1,1,0.75),3,true)
	if guide.visible:
		for point: Vector3 in guide.arc_points:
			if cam.is_position_in_frustum(point):
				var dot := cam.unproject_position(point)
				# Keep the bomb preview behind nameplates and finish indicators.
				var covered := false
				for plate in labels_shown:
					if plate.grow(5).has_point(dot):
						covered = true
						break
				if covered:
					continue
				draw_circle(dot,4.6,INK,true,-1,true)
				draw_circle(dot,3.1,LEMON,true,-1,true)
	# Charge is gameplay feedback even with attack guides off or while frozen.
	if f.charging and f.dead<=0 and not f.diving and f.dive_windup<=0 and f.dive_recovery<=0:
		var full := f.power>=0.999
		_box(Vector2(720,646),Vector2(282,55),INK,17,2 if full else 0,LEMON)
		var release := "蓄满  ·  向前冲拳" if f.dash>0 or f.dash_followup>0 else "蓄满  ·  向前重拳"
		_text(release if full else "向前蓄力  %d%%"%floori(100*f.power),Vector2(720,638),19,LEMON if full else PAPER)
		_box(Vector2(720,661),Vector2(246,8),Color("365573"),4)
		if f.power>0.0:
			_box(Vector2(597+123*f.power,661),Vector2(246*f.power,8),LEMON if full else CORAL,4)
	_radar(game,id)
	var status := _control_status(f)
	_slot(game,f,status)
	_personal_score(f,danger)
	var blocked:=f.ledge!=0 or f.frozen>0.
	_action_meter(493,root.controls.primary("dash"),"冲刺",f.cooldown,Game.DASH_WAIT,Color("7492ad") if blocked else AQUA,f.dash>0)
	_action_meter(947,root.controls.primary("throw"),"投冰" if f.carrying>=0 else "抓投",f.throw_cd,Game.THROW_CD,Color("7492ad") if blocked else LEMON)
	if status!="":
		# Reuse the attack readout instead of obscuring the opponent's nameplate.
		var tint := _control_tint(f)
		var message := "眩晕   %.1f 秒"%maxf(.1,f.wall_stun) if status=="眩晕" else status
		if status.begins_with("减速"):
			message = "减速 50%%   %.1f 秒"%maxf(.1,f.slowed)
		_box(Vector2(198,651),Vector2(348,37),INK,16,2,tint)
		_text(message,Vector2(198,650),21,tint,0,INK,true)
	elif guide.visible and guide.display_reach>0.0:
		var hit_ready:bool = not guide.targets.is_empty()
		var accent:Color = CORAL if hit_ready else (AQUA if guide.kind==0 else LEMON)
		var action:String = ["快拳","重拳","重锤"][guide.kind]
		var opening := roundi(Game.angle_for(f.skin,guide.kind)*2.0)
		var grabbing := is_equal_approx(guide.display_reach,Game.THROW_RANGE)
		if grabbing:
			action="抓投"
			opening=roundi(2*minf(rad_to_deg(acos(Game.THROW_DOT)),Game.angle_for(f.skin,1)))
		elif guide.kind==1 and (f.dash>0 or f.lunge>0 or f.dash_followup>0):
			action="冲拳"
		if not f.grounded and action!="抓投":
			action=["空拳","空重拳","空锤"][guide.kind]
		_box(Vector2(198,651),Vector2(348,37),INK,16)
		_text(action,Vector2(79,651),18,accent)
		_text("%.2f m"%guide.display_reach,Vector2(166,651),18,PAPER)
		var mode := "%d°"%opening if grabbing or Game.follows_target(f) else "直击"
		_text(mode,Vector2(251,651),18,Color("bddbef"))
		_text("%d 人"%guide.targets.size(),Vector2(325,651),17,accent)
	if f.dead<=0 and f.bolt>0:
		_box(Vector2(108,608),Vector2(166,34),INK,17)
		_map_item(Vector2(50,608),Game.BOLT)
		_text("下一击麻痹",Vector2(121,607),18,LEMON)
	if f.dead<=0 and f.hammer>0:
		# Keep this badge anchored while a lightning charge is gained or used.
		var badge := Vector2(288,608)
		_box(badge,Vector2(166,34),INK,17)
		_map_item(badge-Vector2(52,0),Game.HAMMER)
		_text("重锤 %.1f s"%maxf(.1,f.hammer),badge+Vector2(10,0),18,LEMON)
	if root.debug_mode:
		var debug_pos:=Vector2(126,43)
		_box(debug_pos,Vector2(196,34),INK,16)
		_text("F3 调试  ·  %d FPS"%Engine.get_frames_per_second(),debug_pos,18,AQUA)
	if root.finale<=0.:
		_battle_roster(game,id)
	var banner_x:=RANK_BANNER_X if root.ranking_open else C.x
	if root.announcement_time<=0 and root.report_time<=0 and root.notice_time<=0 and (game.countdown>0 or game.clock>Game.DURATION-2.0):
		_text("百分比越高，越容易被击飞  ·  先得 %d 分获胜"%Game.LIMIT,Vector2(banner_x,138),19,PAPER,6)
	_ranking_hint(game)
	if root.finale>0.:
		_show_sweep(root.finale,root.finale_owner)
	elif root.announcement_time>0:
		_announcement()
	elif root.report_time>0:
		var tone:=LEMON if root.report_hits>0 else Color("bbcddd")
		var y:=148+13*maxf(0,root.report_time-0.86)*5.0
		_box(Vector2(banner_x,y),Vector2(364 if root.report_hits>0 and id==1 else 322,46),INK,23,2,tone)
		_fitted(root.skill_report,Vector2(banner_x,y),304,23,tone,0,true)
	elif root.notice_time > 0:
		_text(root.notice,Vector2(banner_x,151),28,LEMON,7,INK,true)
	if game.countdown > 0:
		_text(str(ceili(game.countdown)),C,106,LEMON,17,INK,true)
	elif game.clock > Game.DURATION-0.54:
		_text("开打！",C-Vector2(0,95),73,LEMON,16,INK,true)
	elif f.dead > 0 and game.winner<0:
		_text("%.1f 秒后回场" % maxf(.1,f.dead), Vector2(720,602),32,PAPER,8,INK,true)
	var shown:Array[Vector2]=[]
	for i in range(pops.size()-1,-1,-1):
		var b := pops[i]
		var age: float = root.t - b.born
		if age >= 0.56:
			pops.remove_at(i)
			continue
		if not game.visible_to(f,b.where) or not cam.is_position_in_frustum(b.where):
			continue
		var col: Color = b.color
		col.a = minf(1,(0.56-age)*6)
		var anchor := cam.unproject_position(b.where) + Vector2(12,-age*92)
		if shown.size()>=4 or anchor.y<166 or anchor.y>715:
			continue
		for prev in shown:
			if absf(anchor.x-prev.x)<72 and absf(anchor.y-prev.y)<33:
				anchor.y=prev.y-34
		shown.append(anchor)
		_text(b.text,anchor,21+roundi(10*exp(-age*11)),col,5,Color(INK,col.a),true)
	if f.dead<=0. and game.winner<0 and game.countdown<=0. and root.popup=="":
		_crosshair(f,compact_sight)
	if game.clock<Game.DURATION-4.5 or f.ledge!=0 or f.charging or f.carrying>=0 or f.cast_pending or f.dead>0 or game.nearby_ice(f,true):
		return
	_box(Vector2(720,646),Vector2(668,42),Color(0.04,0.11,0.23,0.87),20)
	var controls:LocalControls = root.controls
	var keys := [_movement_keys(),controls.primary("jump"),controls.primary("punch"),controls.primary("dive"),controls.primary("focus"),"Esc"]
	var hints := ["移动","二段跳","蓄力拳","下砸","转向","菜单"]
	var xx := [448,561,676,785,875,970]
	var hint_x := [518,619,733,831,921,1019]
	for i in keys.size():
		var w := [93,44,44,40,40,42][i] as int
		_box(Vector2(xx[i],646),Vector2(w,25),PAPER,7)
		_fitted(keys[i],Vector2(xx[i],646),w-4,15,INK)
		_text(hints[i],Vector2(hint_x[i],646),16,PAPER)

func _movement_keys() -> String:
	var keys := PackedStringArray()
	for name in ["forward","left","backward","right"]:
		var key:String = root.controls.primary(name)
		keys.append(key.trim_suffix("箭头").replace("Num","N"))
	var short := "".join(keys)
	return short if short.length()==4 else " ".join(keys)

func _sweep_replay() -> void:
	var shot=root.sweep_cut
	var hue:Color=shot.fx.HUES[posmod(shot.skin,shot.fx.HUES.size())].lightened(.27)
	var bar:=Color(INK,.96)
	var done:=0
	for i in shot.count:
		if shot.age>=shot.contact_time(i): done+=1
	draw_rect(Rect2(0,0,1440,63),bar)
	draw_rect(Rect2(0,749,1440,61),bar)
	draw_rect(Rect2(0,61,1440*shot.age/shot.duration_for(shot.count),3),hue)
	_face(Vector2(45,31),22,shot.skin,hue,2)
	_fitted(root.player_name(shot.caster),Vector2(159,31),162,22,PAPER)
	draw_line(Vector2(259,19),Vector2(259,43),Color(PAPER,.38),2)
	_text(Game.SKILL_NAMES[shot.skin],Vector2(348,31),24,hue,0,INK,true)
	_text("全员命中" if done==shot.count else "命中",Vector2(1212,31),29,LEMON,0,INK,true)
	_text("%d / %d"%[done,shot.count],Vector2(1355,31),29,PAPER,0,INK,true)
	# Distinguish the highlight title from the regular ability name.
	var grow:=smoothstep(0.,.16,shot.age)
	var center:=Vector2(720.,711.+13.*(1.-grow))
	var width:=134.+24.*grow
	var plaque:=PackedVector2Array([center+Vector2(-width+24.,-34.),center+Vector2(width+24.,-34.),
		center+Vector2(width-14.,37.),center+Vector2(-width-14.,37.)])
	draw_colored_polygon(plaque,bar)
	draw_line(plaque[2],plaque[3],hue,4.,true)
	for side:float in [-1.,1.]:
		var point:=center+Vector2(side*(width-17.),0.)
		_star(point,9.,hue,-PI/2.,4)
		draw_line(point+Vector2(side*22.,0.),point+Vector2(side*(35.+60.*grow),0.),hue,3.,true)
	_text(Visuals.sweep_title(shot.skin),center,44,hue,2,INK,true)
	var step:=minf(243.,1280./shot.count)
	for i in shot.count:
		var id:int=shot.hits[i].id
		var pos:=Vector2(720.+(i-(shot.count-1)*.5)*step,780.)
		var pulse:=1.-smoothstep(.0,.24,absf(shot.age-shot.hit_time(i)))
		var tone:=hue if i<done else Color("8598bb")
		var radius:=18.+pulse*4.
		if shot.focus_id==id: draw_line(pos+Vector2(-98,27),pos+Vector2(104,27),hue,3.,true)
		_face(pos+Vector2(-77,0),radius,root.game.players[id].skin,tone,3)
		_fitted(root.player_name(id),pos+Vector2(14,0),125,20,PAPER if i<done else tone)
		if i<done:
			var mark:=pos+Vector2(94,0)
			draw_circle(mark,10,hue)
			draw_polyline(PackedVector2Array([mark+Vector2(-5,0),mark+Vector2(-1,4),mark+Vector2(5,-4)]),INK,2.5,true)

func _show_sweep(left:float,owner:int) -> void:
	var age:float=root.SWEEP_DURATION-left
	var k:=smoothstep(0.,.18,age)*smoothstep(0.,.27,left)
	var skin:int=root.game.players[owner].skin
	var tone:=Face.tint(skin).lightened(.25)
	var count:int=root.game.player_count-1
	var flash:=smoothstep(.0,.16,age)*(1.-smoothstep(.19,.84,age))
	if flash>.065:
		for i in 36:
			var phi:=TAU*i/36.0
			var ray:=Vector2(cos(phi),sin(phi))
			var normal:=ray.orthogonal()
			var length:=minf(742./maxf(absf(ray.x),.01),424./maxf(absf(ray.y),.01))
			var base:=C+ray*length
			var tail:=base-ray*length*flash*(.13+.15*absf(sin(i*11.2)))
			var w:=flash*(2.+3.*absf(cos(i*5.71)))
			draw_colored_polygon(PackedVector2Array([base+normal*w,tail,base-normal*w]),Color(tone if i%4==0 else PAPER,.55*flash))
	var origin:=Vector2(720,63.-182.*(1.-k))
	var poly:=PackedVector2Array([origin+Vector2(-245,-45),origin+Vector2(273,-45),origin+Vector2(245,45),origin+Vector2(-273,45)])
	draw_colored_polygon(poly,INK)
	draw_line(poly[2],poly[3],tone,5,true)
	_face(origin+Vector2(-195,0),34,skin,LEMON,3)
	_text("全员命中！",origin+Vector2(-34,-14),37,LEMON,0,INK,true)
	_fitted(root.player_name(owner)+"  ·  "+Game.SKILL_NAMES[skin],origin+Vector2(-28,21),281,19,PAPER)
	_text("%d / %d"%[count,count],origin+Vector2(165,0),34,tone,0,INK,true)
	var index:=0
	for g in root.game.players:
		if not g.active or g.id==owner: continue
		var pop:=smoothstep(.16+index*.075,.32+index*.075,age)*smoothstep(.12,.32,left)
		var point:=origin+Vector2((index-(count-1)*.5)*60,77.-24.*(1.-pop))
		if pop>.01:
			_face(point,22.*pop,g.skin,INK,3)
			var mark:=point+Vector2(16.,14.)
			draw_circle(mark,9.*pop,AQUA)
			draw_polyline(PackedVector2Array([mark+Vector2(-5,0),mark+Vector2(-1,4),mark+Vector2(5,-4)]),INK,2.5,true)
		index+=1


func _round_actions(y: float) -> void:
	var room:Room=root.room
	if room.vote_left<=0.: return
	var solo:=room.mode==Room.SINGLE
	var change:=Room.count_seats(room.votes_change)
	var keep:=Room.count_seats(room.votes_cast)-change
	var chosen:=bool(room.votes_cast & (1<<root.me))
	var mine:=bool(room.votes_change & (1<<root.me))
	var center:=Vector2(720,y)
	var change_label:="重选角色" if solo else "重选角色   %d 票"%change
	var keep_label:="继续下一局" if solo else "继续下一局   %d 票"%keep
	for option in 2:
		var selected:=chosen and mine==(option==0)
		var at:=center+Vector2(-176 if option==0 else 176,0)
		var tint:=AQUA if option==0 else LEMON
		if selected:
			_box(at+Vector2(0,2),Vector2(260,78),PAPER,32,3,tint)
		var label:=change_label if option==0 else keep_label
		_button("reselect" if option==0 else "play",at,Vector2(246,60),label,tint if not chosen or selected else ICE,23)
		if selected:
			var mark:=at+Vector2(-105,-25)
			draw_circle(mark,15,INK,true,-1,true)
			draw_polyline(PackedVector2Array([mark+Vector2(-7,0),mark+Vector2(-2,5),mark+Vector2(7,-5)]),tint,4,true)
	draw_circle(center,35,INK,true,-1,true)
	var dial:=CORAL if room.vote_left<=3. else LEMON
	draw_arc(center,30,-PI*.5,-PI*.5+TAU*room.vote_left/Room.VOTE_SECONDS,64,dial,4,true)
	_text("%d 秒"%ceili(room.vote_left),center-Vector2(0,1),18,PAPER,0,INK,true)

func _victory() -> void:
	var shot=root.victory
	var t:float=shot.elapsed
	var hero:Game.Fighter=root.game.players[shot.winner]
	var k:=smoothstep(.0,.38,t)
	var reveal:=smoothstep(.31,.68,t)
	var shade:=Color(INK,.95)
	draw_rect(Rect2(0,0,1440,36*k),shade)
	draw_rect(Rect2(0,810.-36*k,1440,36*k),shade)
	# A travelling glint on the letterbox frames the two live 3D actors.
	for side in [-1,1]:
		var x:float=720.+side*720.*k
		draw_line(Vector2(720,36*k),Vector2(x,36*k),LEMON,3.,true)
		draw_line(Vector2(720,810-36*k),Vector2(x,810-36*k),LEMON,3.,true)
	for i in 44:
		var phase:=fposmod(.31*i+t*(.22+.05*cos(i*1.63)),1.)
		var x:=fposmod(i*347.+46.*sin(t*2.1+i),1490.)-25.
		if x>380. and x<1080.: continue
		var at:=Vector2(x,36.+phase*736.)
		var tilt:=Vector2.from_angle(t*4.7+i*3.)
		var color:Color=[LEMON,PAPER,AQUA,CORAL][i%4]
		draw_line(at-tilt*8.,at+tilt*8.,Color(color,k*.85),3.+3.*absf(cos(t*4.+i)),true)
	if reveal<=.001: return
	var y:=590.+250.*(1.-reveal)
	var title:String=root.player_name(hero.id)+"  获胜！"
	var half:=clampf(-_text_offset(title,63,true).x+75.,277.,505.)
	var p:=PackedVector2Array([Vector2(720.-half+35.,y-54.),Vector2(720.+half,y-54.),Vector2(720.+half-35.,y+54.),Vector2(720.-half,y+54.)])
	draw_colored_polygon(p,shade)
	draw_line(p[2],p[3],LEMON,6.,true)
	for side in [-1,1]:
		for i in 3:
			var pos:=Vector2(720.+side*(half+3.+i*16.),y)
			draw_line(pos+Vector2(13,-41),pos+Vector2(-13,41),Color(LEMON,1.-i*.24),9.,true)
	_fitted(title,Vector2(720,y-1),half*2.-72.,63,LEMON,0,true)
	for i in hero.score:
		var u:=smoothstep(.34+i*.078,.57+i*.078,t)
		if u>.01:
			var size:=u*(19.+6.*sin(PI*u))
			_star(Vector2(720+(i-(hero.score-1)*.5)*49,y-61.),size,LEMON,-PI*.5+(1.-u),5,4)
	var detail:String="决胜击飞   "+root.player_name(shot.rival) if shot.rival>=0 else "时间到"
	_fitted("%s     ·     %d 分     ·     %d%% 伤害"%[detail,hero.score,hero.damage],Vector2(720,y+79.),765.,24,PAPER,7,true)
	if reveal >= 1.:
		_round_actions(732)

func _modal(title: String, h: float, w: float = 650, title_y: float = 65) -> void:
	hits.clear()
	draw_rect(Rect2(Vector2.ZERO,Vector2(1440,810)),DIM)
	_box(C+Vector2(0,10),Vector2(w,h),INK,42)
	_box(C,Vector2(w,h),PAPER,42,5)
	if title!="":
		_text(title,Vector2(720,405-h/2+title_y),42,INK,0,INK,true)

func _sensitivity(y: float) -> void:
	var value: float = root.sensitivity
	var x := lerpf(TRACK_LEFT, TRACK_RIGHT, clampf((value-.2)/2.8, 0, 1))
	var active := _pressed == "slider"
	var at := Vector2(x,y)
	_box(Vector2(720,y-18),Vector2(600,130),Color("e6f3ff"),24)
	# Mouse outline, centre split and scroll wheel.
	var mouse := Vector2(475,y-48)
	_box(mouse,Vector2(26,35),PAPER,13,3)
	draw_line(mouse-Vector2(0,16),mouse+Vector2(0,1),INK,2.5,true)
	draw_line(mouse-Vector2(11,0),mouse+Vector2(11,0),INK,2.5,true)
	_box(mouse-Vector2(0,6),Vector2(6,11),INK,3)
	_text("鼠标灵敏度",Vector2(568,y-48),24,INK,0,INK,true)
	_box(Vector2(720,y-48),Vector2(116,42),INK,16)
	_text("%.2f×"%value,Vector2(720,y-49),24,LEMON,0,INK,true)
	_button("reset_sensitivity",Vector2(916,y-51),Vector2(137,42),"恢复默认",PAPER,18)
	hits["slider"] = Rect2(TRACK_LEFT-19,y-20,TRACK_RIGHT-TRACK_LEFT+38,46)
	draw_line(Vector2(TRACK_LEFT,y),Vector2(TRACK_RIGHT,y),INK,17,true)
	draw_line(Vector2(TRACK_LEFT,y),Vector2(TRACK_RIGHT,y),Color("b4ccdf"),10,true)
	if x>TRACK_LEFT:
		draw_line(Vector2(TRACK_LEFT,y),at,AQUA,10,true)
	for edge in [TRACK_LEFT,TRACK_RIGHT]:
		draw_circle(Vector2(edge,y),8.5,INK,true,-1,true)
		draw_circle(Vector2(edge,y),5,AQUA if edge==TRACK_LEFT else Color("b4ccdf"),true,-1,true)
	# Mark the default, even when the knob is elsewhere.
	var normal := lerpf(TRACK_LEFT,TRACK_RIGHT,.8/2.8)
	draw_line(Vector2(normal,y-7),Vector2(normal,y+7),INK,3,true)
	var r := 18 if active or _hovered == "slider" else 16
	draw_circle(at+Vector2(0,3),r,SHADE,true,-1,true)
	draw_circle(at,r,INK,true,-1,true)
	draw_circle(at,r-4,LEMON if active else PAPER,true,-1,true)
	draw_circle(at,5,INK if active else BLUE,true,-1,true)
	_text("0.20×",Vector2(TRACK_LEFT+8,y+28),15,Color("526f94"))
	_text("1.00×",Vector2(normal,y+28),15,Color("526f94"))
	_text("3.00×",Vector2(TRACK_RIGHT-8,y+28),15,Color("526f94"))

func _bindings_menu() -> void:
	var controls:LocalControls = root.controls
	_modal("键位设置",674,1160,44)
	var actions := LocalControls.TITLES.keys()
	var rows := ceili(actions.size()/2.0)
	for side in 2:
		var shift := 579*side
		_box(Vector2(431+shift,386),Vector2(542,456),Color("e6f2ff"),24)
		for row in mini(rows,actions.size()-side*rows):
			var action:String = actions[side*rows+row]
			var y := 158+roundi((row+.5)*456./rows)
			_text(LocalControls.TITLES[action],Vector2(249+shift,y),20,INK)
			for slot in 3:
				var code:int = controls.slots[action][slot]
				var key := "bind:%s:%d"%[action,slot]
				var p := Vector2(382+shift+111*slot,y)
				var extent := Vector2(100,37)
				hits[key] = Rect2(p-extent*.5,extent)
				var hot := _hovered==key
				var tint := PAPER if code else Color("d9eafc")
				var stroke := BLUE if hot else Color("b3d1ef")
				if _pressed==key:
					p.y+=2
				_box(p,extent,LEMON if hot else tint,12,2,stroke)
				_text(LocalControls.label(code),p-Vector2(0,1),19 if code else 22,INK if hot or code else Color("7299be"),0,INK,true)
	var tip:String = "点击按键修改，点 + 添加备用键。仅保存在本机，联机时只影响自己。"
	_fitted(root.status if root.status!="" else tip,Vector2(720,642),1050,20,BLUE)
	_button("reset_bindings",Vector2(533,698),Vector2(300,55),"恢复默认键位",PAPER,23)
	_button("back",Vector2(898,698),Vector2(300,55),"完成",LEMON,23)
	if root.popup=="bindings":
		return
	if root.popup=="reset_bindings":
		_modal("恢复默认键位？",312,600,63)
		_text("这会清除本机的自定义键位，保留昵称与灵敏度。",Vector2(720,391),20,INK)
		_button("back",Vector2(604,481),Vector2(191,59),"取消",PAPER,24)
		_button("confirm_reset",Vector2(836,481),Vector2(191,59),"恢复默认",LEMON,24)
		return
	var action:String = root.binding_action
	var old:int = controls.slots[action][root.binding_slot]
	if root.popup=="swap_binding":
		var target:String = controls.owner(root.binding_candidate)
		var incoming := LocalControls.label(root.binding_candidate)
		_modal("这个键已被使用",350,660,60)
		_text("「%s」已绑定到「%s」"%[incoming,LocalControls.TITLES[target]],Vector2(720,354),22)
		var change := "改为「%s」，原动作移除这个备用键"%LocalControls.TITLES[action]
		if old!=0:
			change = "与「%s」的「%s」交换？"%[LocalControls.TITLES[action],LocalControls.label(old)]
		_fitted(change,Vector2(720,408),600,22,BLUE)
		_button("back",Vector2(604,504),Vector2(191,59),"取消",PAPER,24)
		_button("confirm_swap",Vector2(836,504),Vector2(191,59),"交换" if old else "移到这里",LEMON,24)
	else:
		_modal("设置「%s」"%LocalControls.TITLES[action],360,664,61)
		_text("现在按下键盘按键，或点击鼠标按键",Vector2(720,352),24)
		var hint := "按 Esc 取消，按退格键清除当前键位"
		_fitted(root.status if root.status!="" else hint,Vector2(720,416),600,21,Color("bd3150") if root.status!="" else BLUE)
		if old!=0:
			_button("clear_binding",Vector2(604,504),Vector2(191,59),"清除",PAPER,24)
		_button("back",Vector2(836 if old else 720,504),Vector2(191,59),"取消",LEMON,24)

func _help() -> void:
	var controls:LocalControls = root.controls
	_modal("第三人称乱斗",692,852)
	_round_button("back",Vector2(1086,122))
	_text("百分比越高，越容易被击飞。把对手打出场得 1 分，先得 %d 分获胜。"%Game.LIMIT,Vector2(720,170),21)
	_box(Vector2(720,360),Vector2(758,324),Color("e8f3ff"),24)
	var moves := [
		["鼠标 / "+controls.primary("focus"),"鼠标控制朝向，%s 和 %s 调远近，%s 转向对手"%[controls.primary("zoom_in"),controls.primary("zoom_out"),controls.primary("focus")]],
		[_movement_keys(),"按视角移动，%s 可二段跳。小地图蓝圈是弹跳垫"%controls.primary("jump")],
		[controls.primary("jump"),"下落时朝墙或岛内移动抓边，按跳跃上拉，反向松手"],
		[controls.labels("punch"),"圆圈标出下一拳会打到的对手或炸弹，长按蓄力"],
		[controls.labels("dash"),"冲刺保留蓄力，途中松开出拳键，朝准星打出冲拳"],
		[controls.labels("throw"),"近身抓投。面向冰块按一次举起，再按一次投出"],
		[controls.labels("dive"),"空中下砸，起跳越高，落地冲击越强"],
		[controls.labels("skill"),"按住查看范围，松开释放。小恶魔首次按下隐身，再按住预览冲刺"],
	]
	for i in moves.size():
		var y := 218 + i*34
		_fitted(moves[i][0],Vector2(442,y),182,20,BLUE)
		_fitted(moves[i][1],Vector2(814,y),530,20,INK)
	_box(Vector2(720,495),Vector2(726,38),INK,15)
	_fitted("大笑将对手震到墙上可晕眩 1 秒。暴脾气的重拳让对手流血，受到双倍伤害。",Vector2(720,494),700,18,LEMON)
	_fitted("碰到道具自动拾取  ·  %s 投掷炸弹  ·  其他道具拾取即用"%controls.primary("use"),Vector2(720,548),736,21,INK,0,true)
	for i in 4:
		var p := Vector2(531+(i%2)*378,602+floori(i/2.0)*53)
		_box(p,Vector2(360,44),Color("edf4fa"),17)
		_fitted(["炸弹   拾取后 5 秒爆炸，能炸伤自己","闪电   下一击麻痹 %.1f 秒"%Game.PARALYSIS_TIME,"红心   累积伤害 −45%","重锤   %d 秒内扩大攻击范围并增伤"%Game.HAMMER_TIME][i],p,338,19,INK)
	var shortcuts := "主页点全屏可加强快捷键保护     ·     %s 下砸     ·     Esc 释放鼠标"%controls.primary("dive") if _web else "F11 全屏     ·     M 音效     ·     Esc 进入菜单可调整灵敏度和键位"
	_fitted("按住 Tab 看排行   ·   F3 调试范围   ·   "+shortcuts,Vector2(720,709),744,18,Color("536789"))

func _room_note(message: String, y: float, color: Color, width: float = 570.0) -> void:
	var line := message.replace("\n"," ").replace("\r"," ")
	var size_px := 21
	var measured := font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px).x
	if measured > width:
		size_px = maxi(16,floori(size_px * width / measured))
		var fit := line.length()
		while font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px).x > width:
			fit = mini(fit-1,floori(width/size_px)*2)
			line = line.left(fit)+"…"
	_text(line,Vector2(720,y),size_px,color)

func _network_tab(key: String, x: float, title: String) -> void:
	var selected: bool = root.popup == key
	var center := Vector2(x,300)
	var tone := PAPER if selected else BLUE
	if selected:
		_box(center,Vector2(270,52),INK,19)
	else:
		hits[key] = Rect2(center-Vector2(135,26),Vector2(270,52))
		if _hovered == key:
			_box(center,Vector2(270,52),Color("cde6ff"),19)
	var icon := center-Vector2(47,0)
	if key == "online":
		draw_circle(icon,13,tone,false,2.5,true)
		draw_set_transform(icon,0,Vector2(.42,1))
		draw_circle(Vector2.ZERO,13,tone,false,4,true)
		draw_set_transform(Vector2.ZERO,0)
		draw_line(icon-Vector2(12,0),icon+Vector2(12,0),tone,2.2,true)
	else:
		for p in [Vector2(0,-9),Vector2(-10,9),Vector2(10,9)]:
			draw_line(icon+p,icon+Vector2(p.x,0),tone,2.5,true)
			_box(icon+p,Vector2(11,9),tone,3)
		draw_line(icon-Vector2(11,0),icon+Vector2(11,0),tone,2.5,true)
	_text(title,center+Vector2(18,-1),22,tone,0,INK,true)

func _network_menu() -> void:
	var online: bool = _web or root.popup == "online"
	var shift := WEB_FORM_SHIFT if _web else 0.0
	_modal("好友联机",624-2*shift,698,45)
	_round_button("back",Vector2(1007,147+shift))
	_player_count(258 if _web else 212)
	if not _web:
		_box(Vector2(720,300),Vector2(554,62),Color("e1effd"),23)
		_network_tab("online",584,"房间号")
		_network_tab("lan",856,"局域网")
	_button("online_host" if online else "host",Vector2(720,382-shift),Vector2(550,68),"创建房间",LEMON,28,"room")
	for side in [-1,1]:
		draw_line(Vector2(720+side*92,445-shift),Vector2(720+side*269,445-shift),Color("c8dced"),2,true)
	_text("或加入好友房间",Vector2(720,445-shift),19,Color("587597"))
	_button("online_join" if online else "join",Vector2(909,505-shift),Vector2(172,64),"加入房间",AQUA,24)
	var hint := "创建后，把房间号发给好友即可联机" if online else "请先和好友连接同一个局域网"
	var error: bool = root.status != ""
	_room_note(root.status if error else hint,579-shift,Color("bf3050") if error else BLUE)
	_box(Vector2(720,646-shift),Vector2(550,64),Color("e8f4ff"),21)
	for i in 3:
		_face(Vector2(520+i*34,646-shift),19,[1,0,5][i],PAPER,3)
	_text("创建 %d 人房间，电脑补齐空位"%root.player_count,Vector2(777,645-shift),21)

func _connecting() -> void:
	_modal("正在连接房间",340,622,66)
	var track := Vector2(720,366)
	_box(track,Vector2(338,14),Color("deecfa"),7)
	var x := sin(root.t*3.8)*129.
	_box(track+Vector2(x,0),Vector2(80,14),BLUE,7)
	_star(track+Vector2(x,0),15,LEMON,root.t*3.6,5,4)
	_room_note(root.status if root.status!="" else "请稍候…",418,BLUE,538)
	_button("cancel",Vector2(720,493),Vector2(266,63),"取消",PAPER,24)

func _arcade_stage() -> void:
	# The honeycomb and the six seats share one centre. Each seat has a
	# permanent position, even in a two-player match.
	if _arcade==null:
		_arcade = GradientTexture2D.new()
		_arcade.width = 512
		_arcade.height = 288
		_arcade.fill = GradientTexture2D.FILL_RADIAL
		_arcade.fill_from = Vector2(0.64,0.48)
		_arcade.fill_to = Vector2(0,0)
		_arcade.gradient = Gradient.new()
		_arcade.gradient.colors = PackedColorArray([Color("2778b7"),Color("1e438a"),Color("112254"),Color("0c173b")])
		_arcade.gradient.offsets = PackedFloat32Array([0,0.35,0.76,1])
	draw_texture_rect(_arcade,Rect2(0,0,1440,810),false)
	# Perspective floor, translucent spotlights, and a backlit stage rim.
	for i in range(-13,14):
		draw_line(Vector2(916+i*39,536),Vector2(916+i*143,810),Color(AQUA,0.11),1.5,true)
	for y in [537,548,566,594,635,696,782]:
		draw_line(Vector2(0,y),Vector2(1440,y),Color(AQUA,0.105),1.5,true)
	for side in [-1,1]:
		var start := Vector2(916+side*416,0)
		draw_colored_polygon(PackedVector2Array([start, start+Vector2(100*side,0),Vector2(916+side*162,539),Vector2(916-side*222,539)]),Color(AQUA,0.035))
	for i in 22:
		var p := Vector2(493+(761*i)%913,27+(i*163)%738)
		var size_px := 3.5 + 2.0*sin(root.t*2.6+i*3.1)
		_star(p,size_px,Color(PAPER,0.38),0,4)
	var path := PackedVector2Array(SEATS)
	draw_colored_polygon(path,Color(NIGHT,0.46))
	path.append(path[0])
	draw_polyline(path,Color("0a204a"),22,true)
	draw_polyline(path,Color("2376bd"),13,true)
	draw_polyline(path,AQUA,5,true)
	for i in Game.COUNT:
		var a:Vector2 = SEATS[i]
		var b:Vector2 = SEATS[(i+1)%Game.COUNT]
		var loc := a.lerp(b,0.5+0.12*sin(root.t*2.1))
		draw_circle(loc,11,Color(AQUA,0.22),true,-1,true)
		_star(loc,8,PAPER,0,4)
	# The character spotlight has its own sloping panel.
	for offset in [14,6,0]:
		var tint := Color("148bd4") if offset==14 else (AQUA if offset==6 else NIGHT)
		draw_colored_polygon(PackedVector2Array([Vector2.ZERO,Vector2(484+offset,0),Vector2(434+offset,810),Vector2(0,810)]),tint)
	for i in 8:
		var x := 323+i*17
		draw_line(Vector2(x,8),Vector2(x-56,94),Color(BLUE,0.27),8,true)

func _room_ticket(host:bool) -> void:
	var p := Vector2(639,64)
	if not root.room.online:
		_box(p,Vector2(267,77),NIGHT,19,2,AQUA)
		_text("局域网 · 房主 IP" if host else "局域网房间",p-Vector2(0,16),17,ICE)
		_fitted(root.local_ip if host else "已连接到房主",p+Vector2(0,13),240,21,PAPER)
		return
	_box(p,Vector2(280,76),NIGHT,20,2,AQUA)
	_text("房间号 · 你是房主" if root.room.is_owner else "好友房间号",p+Vector2(-49,-18),16,ICE)
	_text(root.room.code,p+Vector2(-49,12),32,LEMON,0,INK,true)
	_button("copy_code",p+Vector2(81,-2),Vector2(88,46),"复制",PAPER,20)

func _hero_spotlight(skin:int,solo:bool,can_start:bool) -> void:
	var tint := Face.tint(skin)
	var glow := tint.lerp(PAPER,.24)
	draw_set_transform(Vector2(232,72),-0.058)
	_text("英雄选择",Vector2(0,6),53,BLUE,9,SLOT_SHADOW,true)
	_text("英雄选择",Vector2.ZERO,53,PAPER,0,INK,true)
	_star(Vector2(-146,5),19,LEMON,-1.8,4)
	_star(Vector2(142,-8),14,AQUA,-1.4,4)
	draw_set_transform(Vector2.ZERO,0)
	var at := Vector2(232,274)
	for i in 14:
		var angle:float = TAU*i/14.0+root.t*.09
		var edge := Vector2.from_angle(angle)
		var distance := 164.0+12*sin(i*3.1+root.t*1.8)
		var beam := PackedVector2Array([at+edge*58,at+edge*distance,at+Vector2.from_angle(angle+.18)*distance])
		draw_polygon(beam,PackedColorArray([Color(tint,0.55),Color(tint,0),Color(tint,0)]))
	draw_circle(at,134,Color(tint,.14),true,-1,true)
	for i in 3:
		var phase:float = root.t*.47+i*TAU/3.0
		draw_arc(at,135,phase,phase+1.36,32,glow,4,true)
	for i in 6:
		var phi := i*TAU/6.0+.39
		var spark := at+Vector2.from_angle(phi)*(151+sin(root.t*2.0+i)*6)
		_star(spark,11 if i%2==0 else 6,LEMON if i%2==0 else PAPER,-1.57,4)
	var face_at := at+Vector2(0,4.0*sin(root.t*2.6))
	draw_circle(face_at+Vector2(0,9),120,SLOT_SHADOW,true,-1,true)
	_face(face_at,111,skin,PAPER,6)
	draw_set_transform(Vector2(232,407),-0.053)
	draw_colored_polygon(PackedVector2Array([Vector2(-127,-29),Vector2(138,-29),Vector2(112,30),Vector2(-150,30)]),glow)
	_text(Visuals.hero_name(skin),Vector2(0,-2),36,NIGHT,0,INK,true)
	draw_set_transform(Vector2.ZERO,0)
	_box(Vector2(232,562),Vector2(384,188),Color("1b315d"),27,2,Color("355789"))
	_box(Vector2(82,507),Vector2(43,40),glow,12)
	_fitted(root.controls.primary("skill"),Vector2(82,506),39,23,NIGHT,0,true)
	_text(Game.SKILL_NAMES[skin],Vector2(179,506),26,PAPER,0,INK,true)
	_text("冷却 %.1f 秒"%Game.SKILL_CD[skin],Vector2(338,506),18,ICE)
	var hint:String = Game.SKILL_HINTS[skin]
	if skin==3:
		hint = "点按前方 180° 减速 50%，持续 1 秒"
	elif skin==4:
		hint = "地面释放半球毒雾，空中释放球形毒雾"
	elif skin==5:
		hint = "牵引前方 5.8 米、88° 内的对手，降低自身百分比"
	if skin==0:
		_fitted("震飞身边的对手",Vector2(232,542),353,20,LEMON)
		_text("撞到墙壁后晕眩 1 秒",Vector2(232,568),17,ICE)
	elif skin in [1,2,3]:
		_fitted(hint,Vector2(232,542),353,19,LEMON)
		var second:String = [
			"隐身命中攒能量，满 5 点可放黑色龙卷风",
			"流血 3 秒，5 秒内对同一流血者打满 100% 斩杀",
			"长按冻结 0.5～4 秒，每冻住一人可瞬移一次",
		][skin-1]
		_fitted(second,Vector2(232,568),353,17,ICE)
	else:
		_fitted(hint,Vector2(232,554),353,20,PAPER)
	draw_line(Vector2(64,585),Vector2(400,585),Color("395581"),2,true)
	_fitted("轻拳追踪 %.2f m"%Game.reach_for(skin,0),Vector2(138,617),172,19,AQUA)
	_text("移速 %.2f m/s"%Game.RUN_SPEED[skin],Vector2(319,617),19,AQUA)
	_button("home",Vector2(109,723),Vector2(142,68),"返回" if solo else "退出房间",PAPER,23)
	if not solo and not root.room.leads_room():
		var ready:bool=root.room.is_ready(root.me)
		_button("ready",Vector2(312,723),Vector2(224,68),"取消准备" if ready else "准备",AQUA if ready else LEMON,28)
	elif can_start:
		_button("start" if solo else "play",Vector2(312,723),Vector2(224,68),"开始乱斗",LEMON,28)
	else:
		_box(Vector2(312,726),Vector2(224,68),Color("274372"),24,2,Color("4971ae"))
		_text("正在开局…" if root.room.start_pending else "开始乱斗",Vector2(312,725),26,ICE)

func _hex(pos:Vector2,radius:float,tint:Color) -> void:
	var points := PackedVector2Array()
	for i in 6:
		points.append(pos+Vector2.from_angle(i*PI/3-PI*.5)*radius)
	draw_colored_polygon(points,tint)
	points.append(points[0])
	draw_polyline(points,tint,1.6,true)

func _hero_hex(skin:int,chosen:bool) -> void:
	var key := "skin"+str(skin)
	var row := floori(skin/3.0)
	var p := Vector2(761+124*(skin%3)+62*row,352+108*row)
	var bounds := Vector2(HEX_RADIUS*sqrt(3.0),HEX_RADIUS*2.0)
	hits[key] = Rect2(p-bounds*.5,bounds)
	var hot := _hovered==key
	var tint := Face.tint(skin)
	var rim := LEMON if chosen else (PAPER if hot else Color("629ed9"))
	_hex(p+Vector2(0,6),HEX_RADIUS+1,SLOT_SHADOW)
	p.y += 2 if _pressed==key else (-3 if hot else 0)
	_hex(p,HEX_RADIUS,rim)
	_hex(p,HEX_RADIUS-5,NIGHT)
	_hex(p,HEX_RADIUS-8,tint.lerp(INK,.28 if chosen else .72))
	_face(p,40 if chosen or hot else 36,skin,NIGHT,3)
	if chosen:
		var mark := p+Vector2(36,34)
		draw_circle(mark,17,NIGHT,true,-1,true)
		draw_circle(mark,14,LEMON,true,-1,true)
		draw_polyline(PackedVector2Array([mark+Vector2(-8,0),mark+Vector2(-2,6),mark+Vector2(8,-6)]),NIGHT,4,true)

func _seat(f:Game.Fighter) -> void:
	var mine:bool = root.me==f.id
	var pos:Vector2 = SEATS[f.id]
	var size_px := Vector2(160,156)
	var rim := LEMON if mine else (AQUA if f.human else Color("72a9df"))
	if not f.active:
		rim = Color("845374")
	_box(pos+Vector2(0,7),size_px+Vector2(8,8),SLOT_SHADOW,29)
	_box(pos,size_px+Vector2(8,8),SLOT_SHADOW,29)
	_box(pos,size_px,NIGHT,25,4,rim)
	var number := pos+Vector2(-53,-51)
	if not f.active:
		_box(pos,Vector2(142,138),Color("302342"),18)
		for d in [Vector2(1,1),Vector2(1,-1)]:
			var a:Vector2 = pos-Vector2(0,8)-d*29
			var b:Vector2 = pos-Vector2(0,8)+d*29
			draw_line(a,b,Color("ff4356"),17,true)
			draw_circle(a,8.5,Color("ff4356"),true,-1,true)
			draw_circle(b,8.5,Color("ff4356"),true,-1,true)
		_text("未开放",pos+Vector2(0,49),17,Color("ff9eae"))
		return
	var skin := _portrait_skin(f.id)
	var tint := Face.tint(skin)
	_box(pos+Vector2(0,-16),Vector2(142,105),tint.lerp(NIGHT,.60 if f.human else .78),17)
	# A clipped shine across the top corner echoes the arcade cabinet.
	draw_colored_polygon(PackedVector2Array([pos+Vector2(-70,-40),pos+Vector2(-37,-68),pos+Vector2(7,-68),pos+Vector2(-70,4)]),Color(PAPER,.08))
	_face(pos+Vector2(0,-13),39,skin,SLOT_SHADOW,3)
	_box(number,Vector2(31,28),rim,8)
	_text(str(f.id+1),number-Vector2(0,1),17,NIGHT,0,INK,true)
	var tag := pos+Vector2(42,-52)
	var token:int=root.room.kick_token(f.id) if root.page=="lobby" and f.human and not mine else 0
	if token>0:
		var key:="kick:%d:%d"%[f.id,token]
		hits[key]=Rect2(tag-Vector2(31,18),Vector2(62,36))
		var hot:=_hovered==key or _pressed==key
		var accent:=Color("ff95a1")
		_box(tag,Vector2(57,30),accent if hot else Color("411e3c"),11,2,accent)
		_text("踢出",tag-Vector2(0,1),16,NIGHT if hot else accent,0,INK,true)
	else:
		var role := "你" if mine else ("玩家" if f.human else "电脑")
		_box(tag,Vector2(51,26),NIGHT,9)
		_text(role,tag-Vector2(0,1),15,rim)
	if f.human and root.page=="lobby":
		var leader:bool=f.id==root.room.owner_slot
		var ready:bool=root.room.is_ready(f.id)
		var badge:=pos+Vector2(0,25)
		var color:=LEMON if leader else (AQUA if ready else ICE)
		_box(badge,Vector2(82,25),NIGHT,11,2,color)
		_text("房主" if leader else ("已准备" if ready else "未准备"),badge-Vector2(0,1),15,color)
	_fitted(root.player_name(f.id),pos+Vector2(0,54),142,20,LEMON if mine else PAPER,0,mine)

func _lobby(can_start:bool) -> void:
	var game:Game = root.game
	var skin := _portrait_skin(root.me)
	var solo:bool = root.page=="select"
	_arcade_stage()
	_hero_spotlight(skin,solo,can_start)
	if not solo:
		_room_ticket(root.room.mode == Room.HOST)
	else:
		_box(Vector2(629,63),Vector2(214,52),NIGHT,21,2,Color("548ada"))
		_text("单人乱斗",Vector2(593,62),21,PAPER,0,INK,true)
		_text("%d 人"%root.player_count,Vector2(695,62),21,AQUA)
	for f in game.players:
		_seat(f)
	for i in Game.COUNT:
		_hero_hex(i,i==skin)
	_text("选择你的英雄",Vector2(916,240),25,PAPER,0,INK,true)
	for i in 4:
		var at := Vector2(916+[-168,-117,117,168][i],240)
		var key:String = ["prev","next","hero_up","hero_down"][i]
		hits[key] = Rect2(at-Vector2(24,23),Vector2(48,46))
		_box(at,Vector2(44,40),LEMON if _hovered==key else Color("34538b"),12,2,Color("719fd1"))
		_text(["A","D","W","S"][i],at,21,NIGHT if _hovered==key else PAPER,0,INK,true)
	var note := "点击头像切换   ·   回车开始"
	if not solo:
		var room:Room=root.room
		var guests:=Room.count_seats(room.needs_ready())
		if guests==0:
			note="空位由电脑补齐   ·   回车开始"
		else:
			var hint:="等待玩家准备" if room.leads_room() else "回车准备"
			if room.all_ready(): hint="回车开始" if room.leads_room() else "等待房主开始"
			elif room.is_ready(root.me): hint="更换角色将取消准备"
			note="已准备 %d / %d   ·   %s"%[Room.count_seats(room.ready_mask),guests,hint]
	var status:String = root.status.replace("\n"," ")
	_fitted(status if status!="" else note,Vector2(916,566),416,20,LEMON if status!="" else ICE)

func _confirm_kick() -> void:
	var slot:int=root.kick_slot
	_modal("踢出玩家？",384,552,62)
	var skin:=_portrait_skin(slot)
	_box(Vector2(720,370),Vector2(420,104),Color("e6f3ff"),23)
	_face(Vector2(573,370),36,skin,INK,3.)
	_fitted(root.player_name(slot),Vector2(756,351),296,27,INK,0,true)
	_text("%d 号位  ·  %s"%[slot+1,Visuals.hero_name(skin)],Vector2(756,391),19,BLUE)
	_text("踢出后，对方仍可重新加入房间。",Vector2(720,456),19,Color("526d8c"))
	_button("back",Vector2(608,527),Vector2(192,62),"取消",PAPER,25)
	_button("confirm_kick",Vector2(832,527),Vector2(192,62),"确认踢出",Color("ff8793"),25)

func _overlay() -> void:
	var host: bool = root.room.mode == Room.HOST
	var guest: bool = root.room.mode == Room.GUEST
	if root.page in ["select","lobby"]:
		_lobby(root.room.can_start())
	if root.page == "over":
		var game: Game = root.game
		var champ := game.winner
		_modal("你赢了！" if champ == root.me else root.player_name(champ)+" 获胜！",686,760)
		var sorted:=game.ranking()
		for i in sorted.size():
			var f: Game.Fighter = sorted[i]
			var y := 212+(Game.COUNT-sorted.size())*33+i*66
			_box(Vector2(720,y),Vector2(664,60),LEMON if f.id==root.me else Color("eaf3fd"),15)
			_text(str(i+1),Vector2(425,y),24)
			_face(Vector2(488,y),22,f.skin,INK,2)
			_fitted(root.player_name(f.id)+(" · 你" if f.id==root.me else ""),Vector2(648,y),232,21,INK)
			_text(str(f.damage)+"% 伤害",Vector2(855,y),18,Color("435c76"))
			_star(Vector2(960,y),15,Color("ffac21"),-1.5,5,2)
			_text(str(f.score),Vector2(1009,y),24)
		_button("home",Vector2(113,47),Vector2(158,52),"返回主页",PAPER,21)
		_round_actions(651)
		var hint:="倒计时结束后自动继续下一局"
		if root.room.mode!=Room.SINGLE:
			hint="换角需超过半数同意   ·   至少 %d 票   ·   平票继续下一局"%(floori(root.room.voter_count()*.5)+1)
		_text(hint,Vector2(720,719),17,Color("537193"))
	match root.popup:
		"kick":
			_confirm_kick()
		"nickname":
			_nickname_modal()
		"solo":
			_solo_menu()
		"help":
			_help()
		"settings":
			_modal("选项",384,688)
			_sensitivity(405)
			_button("bindings",Vector2(620,519),Vector2(242,64),"键位设置",AQUA,25)
			_button("back",Vector2(861,519),Vector2(202,64),"完成",LEMON,25)
		"bindings","capture","swap_binding","reset_bindings":
			_bindings_menu()
		"online","lan":
			_network_menu()
		"connecting":
			_connecting()
		"pause":
			var show_code: bool = (host or guest) and root.room.online and root.room.code != ""
			_modal("对战仍在继续" if host or guest else "暂停",694 if show_code else 622,688,52 if show_code else 48)
			_sensitivity(263)
			_button("back",Vector2(720,360),Vector2(354,68),"点击继续战斗" if _web else "继续战斗",LEMON,28)
			var exit_label := "退出房间" if root.room.online else ("解散房间" if host else "返回主页")
			_button("home",Vector2(720,458),Vector2(354,66),exit_label,PAPER,25)
			_round_button("mute",Vector2(462,562))
			_round_button("screen",Vector2(978,562))
			_button("help",Vector2(620,562),Vector2(185,56),"玩法与按键",AQUA,21)
			_button("bindings",Vector2(820,562),Vector2(185,56),"键位设置",PAPER,21)
			if _web:
				_text("点击继续战斗后，鼠标将重新控制视角",Vector2(720,641),19,Color("536789"))
			else:
				for i in 3:
					_text(["M  音效","Esc  继续","F11  全屏"][i],Vector2(521+199*i,641),19,Color("536789"))
			if show_code:
				_box(Vector2(720,701),Vector2(306,49),INK,19)
				_text("房间号",Vector2(654,700),21,AQUA)
				_text(root.room.code,Vector2(770,699),28,LEMON,0,INK,true)

func _draw() -> void:
	hits.clear()
	_name_field()
	if root.page == "home":
		_title()
	elif root.page == "game":
		if root.choosing_storm:
			_storm_map(root.game,root.me)
		else:
			_play_hud()
		if root.ranking_open and root.popup=="" and root.game.winner<0:
			_live_table(root.game,root.me)
	_overlay()
	if root.page!="game" or (root.popup!="" and root.victory.winner<0 and root.sweep_cut.age<0.):
		_identity()
	if root.launch_notice_until>Time.get_ticks_msec():
		var at:=Vector2(720,151)
		_box(at,Vector2(312,48),INK,24,2,AQUA)
		_text("游戏已在本窗口运行",at,22,PAPER)


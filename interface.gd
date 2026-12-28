extends Control
## All UI lives in the 1440 × 810 design viewport.
const Face = preload("res://fighter_view.gd")
const Game = preload("res://match.gd")
const Room = preload("res://room.gd")
const Forts = preload("res://forts.gd")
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
const WEB_FORM_SHIFT := 27.0
const MAP_CENTER := Vector2(1302,136)
const MAP_RADIUS := 106.0

var root: Node
var ip := LineEdit.new()
var code := LineEdit.new()
var nickname := LineEdit.new()
var _native_names: JavaScriptObject
var _name_callback: JavaScriptObject
var _renaming := false
var _name_saved_until := 0.0
var font: Font
var heavy := FontVariation.new()
var labels := {}
var hits := {}
var buttons := {}
var pops: Array[Dictionary] = []
var _hp:=PackedInt32Array()
var _lag:=PackedFloat32Array()
var _pulse:=PackedFloat32Array()
var _hovered := ""
var _pressed := ""
var _uv := PackedVector2Array()
var _circle := PackedVector2Array()
var _indices := PackedInt32Array()
var _web := OS.has_feature("web")
var _map: ImageTexture

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_map = _bake_map()
	if _web:
		font = load("res://fonts/IslandSC.ttf") as Font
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
		field.position = Vector2(445,431 - (WEB_FORM_SHIFT if _web else 0.0))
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
	nickname.position = Vector2(260,660)
	nickname.size = Vector2(260,56)
	nickname.max_length = 8
	nickname.placeholder_text = "昵称（最多 8 个字）"
	nickname.add_theme_font_size_override("font_size",21)
	nickname.text_submitted.connect(func(_s: String) -> void: _save_name())
	nickname.focus_exited.connect(_save_name)
	if _web:
		_native_names = JavaScriptBridge.get_interface("islandNames")
		if _native_names:
			_name_callback = JavaScriptBridge.create_callback(_commit_native_name)
			nickname.modulate.a = 0.0
			nickname.mouse_filter = Control.MOUSE_FILTER_IGNORE
			nickname.focus_mode = Control.FOCUS_NONE

func _commit_native_name(args: Array) -> void:
	nickname.text = str(args[0])
	_save_name()
	_native_names.setName(nickname.text)

func _save_name() -> void:
	if _renaming or not nickname.visible or root.page != "lobby":
		return
	# Enter, clicking Save and leaving the edit can all release focus.
	# Finish the edit exactly once, even if activate() calls update_field().
	_renaming = true
	if nickname.text != root.nickname:
		root.activate("rename")
		nickname.text = root.nickname
		_name_saved_until = root.t+1.8
	if nickname.has_focus():
		nickname.release_focus()
	_renaming = false

func _name_field() -> void:
	var show_name: bool = root.page=="lobby" and root.popup==""
	if show_name and not nickname.visible:
		nickname.text = root.nickname
		_name_saved_until = 0.0
		nickname.show()
		if _native_names:
			_native_names.edit(root.nickname,_name_callback)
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
	_lag.resize(Game.COUNT)
	_pulse.resize(Game.COUNT)
	_hp.fill(-1)
	_pulse.fill(0.0)
	_finish_slider()
	pops.clear()
	hits.clear()
	_pressed = ""

func update_health(game:Game,dt:float) -> void:
	# Drive both bars from replicated health, even when a packet includes
	# several simultaneous contacts or arrives ahead of its visual effect.
	for f in game.players:
		var i:=f.id
		if _hp[i]<0 or f.hp>_hp[i]:
			_lag[i]=float(f.hp)
			_pulse[i]=0
		elif f.hp<_hp[i]:
			_pulse[i]=0.44
			_lag[i]=maxf(_lag[i],_hp[i])
		_hp[i]=f.hp
		_pulse[i]=maxf(0,_pulse[i]-dt)
		if _pulse[i]<0.30:
			_lag[i]=move_toward(_lag[i],float(f.hp),dt*150)

func _life_bar(f:Game.Fighter,center:Vector2,width:float,h:float,fill:Color,local:bool=false) -> void:
	var flash:=smoothstep(0.20,0.42,_pulse[f.id])
	var poison:=f.poisoned>0
	var lost:=Color("b7f633") if poison else Color("ff854f")
	var height:=h+flash*3
	if not local:
		_box(center,Vector2(width+7,height+6),INK,7,2 if flash>0.1 else 0,lost)
	var left:=center-Vector2(width*0.5,0)
	if _lag[f.id]>f.hp:
		var lagged:=width*_lag[f.id]/100.0
		_box(left+Vector2(lagged*0.5,0),Vector2(lagged,height),lost.lerp(LEMON,flash*0.55),height*0.45)
	if f.hp>0:
		var bar:=maxf(2,width*f.hp/100.0)
		var tint:=Color("80ec66") if poison else fill
		_box(left+Vector2(bar*0.5,0),Vector2(bar,height),tint.lerp(Color.WHITE,flash),height*0.45)
		if flash>0.03:
			var tip:=left+Vector2(bar,0)
			draw_line(tip-Vector2(0,height*0.85),tip+Vector2(0,height*0.85),Color(PAPER,flash),3.0,true)

func float_text(s: String, p: Vector3, col: Color) -> void:
	pops.append({"text":s, "where":p, "color":col,"born":root.t})
	if pops.size() > 16:
		pops.pop_front()

func hit_test(p: Vector2) -> String:
	for key in hits:
		if (hits[key] as Rect2).has_point(p):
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
			if nickname.has_focus():
				_save_name()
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
				elif over == "rename":
					_save_name()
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
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _indices, _circle, PackedColorArray([Color.WHITE]), _uv, PackedInt32Array(), PackedFloat32Array(), Face._portrait(id).get_rid())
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
			var a := p + Vector2(-78, (i-1)*8)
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

func _title() -> void:
	_logo()
	_button("play",Vector2(335,480),Vector2(365,88),"开始乱斗",LEMON,38,"play")
	_button("online",Vector2(335,590),Vector2(365,76),"好友联机",PAPER,30,"room")
	var mid := 1015.0
	var hero: int = root.me
	_box(Vector2(335,714),Vector2(440,112),INK,26)
	_box(Vector2(181,691),Vector2(39,33),LEMON,10)
	_text("R",Vector2(181,691),22,INK)
	_text(Game.SKILL_NAMES[hero],Vector2(273,691),25,PAPER)
	_text("拳距 %.2f m" % Game.FIST_RANGE[hero],Vector2(448,692),20,AQUA)
	_text(Game.SKILL_HINTS[hero]+"   ·   %.1f 秒冷却" % Game.SKILL_CD[hero],Vector2(335,737),20,PAPER)
	var c := Vector2(mid,603)
	_box(c+Vector2(0,3),Vector2(190,52),INK,24)
	_text("‹   "+root.NAMES[root.me]+"   ›",c,27,PAPER)
	hits["prev"] = Rect2(c.x-95,c.y-26,55,55)
	hits["next"] = Rect2(c.x+40,c.y-26,55,55)
	for i in Game.COUNT:
		var p := Vector2(mid+(i-2.5)*98,707)
		var key := "skin"+str(i)
		hits[key] = Rect2(p-Vector2(46,52),Vector2(92,98))
		var chosen: bool = i == root.me
		if chosen:
			p.y -= 9
		if _hovered == key:
			p.y -= 5
		var r := 39.0 if chosen else 32.0
		draw_circle(p+Vector2(0,5),r+8,INK,true,-1,true)
		draw_circle(p,r+8,INK,true,-1,true)
		_face(p,r,i,LEMON if chosen else PAPER,5.0)
		if chosen:
			_star(p+Vector2(32,29),14,LEMON,-1.3,5,5)
	_button("settings",Vector2(1050,55),Vector2(228,57),"灵敏度  %.2f×"%root.sensitivity,PAPER,20,"sensitivity")
	_round_button("help",Vector2(1227,55))
	_round_button("mute",Vector2(1305,55))
	_round_button("screen",Vector2(1383,55))

# Bake once at startup. The relief shares the play field's height function.
# The sharper obstacle layer comes directly from the solid collision bounds.
func _bake_map() -> ImageTexture:
	const N := 144
	const SIZE := N*3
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
			var slope := clampf((2.0*h-left-top[x])*0.23,-0.22,0.20)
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

func _map_item(p:Vector2,kind:int) -> void:
	# Compact white tiles distinguish pickups from the larger coloured fighters.
	draw_set_transform(p,0)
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

func _radar(game: Game, id: int) -> void:
	var ahead: Vector3 = root.view_forward()
	var angle := -atan2(ahead.x,-ahead.z)
	var projection := Transform2D(angle,MAP_CENTER).scaled_local(Vector2.ONE*(MAP_RADIUS/Game.Terrain.RADIUS))
	var half := Vector2.ONE*MAP_RADIUS
	draw_circle(MAP_CENTER+Vector2(0,3),MAP_RADIUS+8,INK,true,-1,true)
	draw_circle(MAP_CENTER,MAP_RADIUS+8,INK,true,-1,true)
	draw_circle(MAP_CENTER,MAP_RADIUS+4,Color("b4efff"),true,-1,true)
	draw_circle(MAP_CENTER,MAP_RADIUS+2,Color("268ba6"),true,-1,true)
	draw_set_transform(MAP_CENTER,angle)
	draw_texture_rect(_map,Rect2(-half,half*2),false)
	draw_set_transform(Vector2.ZERO,0)
	for pad: Vector2 in Game.Terrain.PADS:
		var at := projection*pad
		draw_circle(at,7,INK,true,-1,true)
		draw_circle(at,5.8,AQUA,false,1.9,true)
		draw_polyline(PackedVector2Array([at+Vector2(-3,1.6),at-Vector2(0,1.8),at+Vector2(3,1.6)]),AQUA,1.9,true)
	for d in game.drops:
		if d.delay<=0:
			_map_item(projection*Vector2(d.p.x,d.p.z),d.kind)
	var p := game.players[id].p
	var origin := projection*Vector2(p.x,p.z).limit_length(Game.Terrain.RADIUS)
	for g in game.players:
		if g.dead > 0 or g.id==id:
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

func _action_state(f:Game.Fighter) -> bool:
	if f.dead>0 or (not f.cast_pending and f.dive_windup<=0 and f.dive_recovery<=0 and not f.diving):
		return false
	var label := "下砸中"
	var tone := LEMON
	var progress := 1.0
	if f.cast_pending:
		label = "霸体  ·  "+Game.SKILL_NAMES[f.skin]
		progress = (f.cast_length-f.cast)/Game.CAST_DELAY[f.skin]
	elif f.dive_windup>0:
		label = "下砸蓄力  %.2f 秒"%f.dive_windup
		progress = 1.0-f.dive_windup/Game.DIVE_WINDUP
		tone = AQUA
	elif f.dive_recovery>0:
		label = "落地硬直  %.2f 秒"%f.dive_recovery
		progress = f.dive_recovery/Game.DIVE_RECOVERY
		tone = Color("ff956d")
	progress = clampf(progress,0.0,1.0)
	_box(Vector2(720,678),Vector2(276,57),INK,20,2,tone)
	_text(label,Vector2(720,670),21,tone,0,INK,true)
	_box(Vector2(720,695),Vector2(236,7),Color("365573"),3)
	if progress>0:
		_box(Vector2(602+118*progress,695),Vector2(236*progress,7),tone,3)
	return true

func _overhead(f:Game.Fighter, at:Vector2, occupied:Array[Rect2]) -> void:
	var status := ""
	var tone := LEMON
	if f.frozen>0:
		status="冻结 %.1f"%f.frozen
		tone=AQUA
	elif f.cast_pending:
		status="霸体"
	elif f.dive_windup>0:
		status="下砸蓄力"
		tone=AQUA
	elif f.dive_recovery>0:
		status="落地硬直"
		tone=Color("ff956d")
	elif f.diving:
		status="下砸中"
	elif f.guard>0:
		status="格挡" if f.parry>0 else "防御"
		tone=LEMON if f.parry>0 else AQUA
	elif f.poisoned>0:
		status="中毒"
		tone=Color("cdff50")
	var title:String = root.player_name(f.id) if f.human else ""
	if title=="" and status=="":
		return
	# Separate name plates where two players project to almost the same spot.
	var width := minf(136,-2.0*_text_offset(title,17).x)
	if status!="":
		width = maxf(width,90)
	var size_px := Vector2(width+12,48 if title!="" and status!="" else 25)
	var plate := Rect2(at-Vector2(size_px.x*0.5,8+size_px.y),size_px)
	for i in occupied.size():
		var moved := false
		for prev in occupied:
			if plate.intersects(prev):
				plate.position.y = prev.position.y-size_px.y-1
				moved = true
		if not moved:
			break
	if plate.position.y<0:
		plate.position.y = maxf(0,at.y-size_px.y-8)
	occupied.append(plate)
	if plate.end.y<at.y-10:
		draw_line(at-Vector2(0,5),Vector2(at.x,plate.end.y),Color(PAPER,.68),1.5,true)
	if title!="":
		_fitted(title,Vector2(at.x,plate.end.y-12),136,17,PAPER,5)
	if status!="":
		_text(status,Vector2(at.x,plate.position.y+12),18,tone,5)

func _slot(game: Game, f: Game.Fighter) -> void:
	var spot := Vector2(1266,734)
	var waiting := f.held<0
	var text := "道具栏" if waiting else str(root.ITEM_NAMES[f.held])
	var hint := "碰到道具自动拾取" if waiting else ["抬高视角扔得更远","激活 7.5 秒加速","回复 45 点生命","激活 8 秒重锤"][f.held] as String
	if f.held==Game.HEART and f.hp>=100:
		hint = "满血时保留"
	_box(spot,Vector2(282,86),INK,24)
	_box(spot+Vector2(-90,0),Vector2(56,54),Color("365573") if waiting else LEMON,15)
	_text("E",spot+Vector2(-90,0),28,PAPER if waiting else INK,0,INK,true)
	_text(text if waiting else "使用"+text,spot+Vector2(32,-16),23,PAPER)
	_text(hint,spot+Vector2(32,15),17,Color("b6e4ff"))
	var special := spot-Vector2(0,99)
	var ready := f.skill_cd<=0
	_box(special,Vector2(282,90),INK,24)
	_box(special+Vector2(-90,0),Vector2(56,54),Face.tint(f.skin).lightened(0.23) if ready else Color("365573"),15)
	_text("R",special+Vector2(-90,0),28,INK if ready else PAPER,0,INK,true)
	_text(Game.SKILL_NAMES[f.skin],special+Vector2(30,-12),23,LEMON if ready else PAPER)
	_text("就绪" if ready else "%.1f 秒"%f.skill_cd,special+Vector2(30,16),17,Color("b6e4ff"))
	if f.combo_left>0 and f.combo>=2:
		_text("%d 连击！"%f.combo,Vector2(138,319),32,LEMON,8,INK,true)
	if f.frozen>0:
		_text("冻结  %.1f"%f.frozen,Vector2(720,310),30,AQUA,7,INK,true)
	elif f.pull_left>0:
		_text("吸扯",Vector2(720,304),24,Color("dda2ff"),6,INK,true)
	if f.poisoned>0:
		_text("中毒  −7",Vector2(166,288),24,Color("c6ff34"),6,INK,true)
	if f.frozen>0 or f.pull_left>0 or _action_state(f):
		return
	if f.carrying>=0 or game.nearby_ice(f):
		var text_ice:="G   举起冰块"
		if f.carrying>=0:
			text_ice="G   投出冰块   %.1f s"%game.players[f.carrying].frozen
			_ice_path(f)
		_box(Vector2(720,667),Vector2(250,46),INK,20,2,AQUA)
		_text(text_ice,Vector2(720,667),22,AQUA)
		return
	var drop := game.nearby_drop(f)
	if drop and f.dead <= 0:
		var y:=643 if f.charging else 678
		_box(Vector2(720,y),Vector2(236,46),INK,20)
		_box(Vector2(640,y),Vector2(38,30),LEMON,9)
		_text("F",Vector2(640,y),20)
		_text(("拾取 " if waiting else "换成 ")+root.ITEM_NAMES[drop.kind],Vector2(746,y),20,PAPER)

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
	var center := Vector2(x,164)
	var fill := 1.0 - clampf(cooldown / duration,0.,1.)
	var key_size := 38 if key.length()>1 else 27
	_box(center,Vector2(94,58),INK,17,2 if active else 0,color)
	_box(center+Vector2(-21,-6),Vector2(key_size,25),color if active or fill>=1. else Color("355374"),8)
	_text(key,center+Vector2(-21,-7),15,INK if active or fill>=1. else PAPER)
	_text(label,center+Vector2(20,-6),16,color if active else PAPER)
	_box(center+Vector2(0,15),Vector2(72,6),Color("355374"),3)
	if fill > 0.:
		_box(center+Vector2(36*(fill-1),15),Vector2(72*fill,6),color,3)

func _announcement(sweep:=false) -> void:
	var who:int=root.announcement_actor
	var score:int=root.announcement_points
	var elapsed:float=root.announcement_duration-root.announcement_time
	var entry:=smoothstep(0.0,0.13,elapsed)
	var exit:=smoothstep(0.0,0.13,root.announcement_time)
	var reveal:=minf(entry,exit)
	var y:=208.0 if sweep else 143.0
	var center:=Vector2(720+(1-entry)*74,y-(1-reveal)*166)
	var win:=score==Game.LIMIT
	var tint:=LEMON if win or score==1 else Color("ff9060")
	var size_px := 33 if win else 29
	var width := -2.0*_text_offset(root.announcement,size_px,true).x
	var extra := clampf((width-228)*.5,0,118)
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

func _play_hud() -> void:
	var game: Game = root.game
	var id: int = root.me
	var f := game.players[id]
	var cam: Camera3D = root.camera
	var guide: Node3D = root.guide
	if root.finale>0.0:
		_show_sweep(root.finale,root.finale_owner)
		if root.announcement_time>0:
			_announcement(true)
		return
	var labels_shown:Array[Rect2] = []
	for g in game.players:
		if g.dead > 0 or g.id == id:
			continue
		var pos: Vector3 = root.avatars[g.id].position
		var head := pos + Vector3.UP * (2.18 if g.skin==1 else 1.98)
		if g.frozen>0:
			head=pos+Vector3.UP*2.44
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
		var valid: bool = guide.visible and g.id in guide.targets
		_overhead(g,s,labels_shown)
		if g.shield>0:
			var middle := cam.unproject_position(pos+Vector3.UP)
			var size_px := minf(135.0,middle.distance_to(s)*1.09)
			draw_arc(middle,size_px,0,TAU,48,Color(0.7,1,1,0.75),3,true)
		var width := clampf(620.0/dist,32.0,78.0)
		_life_bar(g,s,width,7.0,CORAL if valid or g.hp<35 else PAPER)
		if g.power > 0.14:
			_box(s+Vector2(0,7),Vector2(width*g.power,4),Color("ff9b24"),2)
		if g.bolt > 0:
			_star(s+Vector2(width*0.5+9,0),7,LEMON,-1.5,4,2)
		if valid:
			for sign_x in [-1,1]:
				var side := s+Vector2((width*0.5+14)*sign_x,0)
				draw_colored_polygon(PackedVector2Array([side+Vector2(0,-6),side+Vector2(0,6),side-Vector2(7*sign_x,0)]),CORAL)
	if guide.visible:
		for point: Vector3 in guide.arc_points:
			if cam.is_position_in_frustum(point):
				var dot := cam.unproject_position(point)
				draw_circle(dot,4.6,INK,true,-1,true)
				draw_circle(dot,3.1,LEMON,true,-1,true)
		if f.charging and not f.cast_pending and not f.diving and f.dive_windup<=0 and f.dive_recovery<=0:
			var full := f.power>=0.999
			_box(Vector2(720,705),Vector2(282,55),INK,17,2 if full else 0,LEMON)
			var release := "蓄满  ·  松开出冲拳" if f.dash>0 or f.dash_followup>0 else "蓄满  ·  松开出重拳"
			_text(release if full else "蓄力  %d%%"%floori(100*f.power),Vector2(720,697),19,LEMON if full else PAPER)
			_box(Vector2(720,720),Vector2(246,8),Color("365573"),4)
			if f.power>0.0:
				_box(Vector2(597+123*f.power,720),Vector2(246*f.power,8),LEMON if full else CORAL,4)
	_radar(game,id)
	_slot(game,f)
	# Life, score and dodge cooldown.
	_box(Vector2(174,74),Vector2(292,102),INK,36)
	_face(Vector2(83,74),37,f.skin,PAPER,4)
	var networked:bool = root.room.mode!=Room.SINGLE
	if networked:
		_fitted(root.player_name(id),Vector2(220,42),162,17,PAPER)
	var life_y := 70 if networked else 51
	_text("%d" % f.hp,Vector2(158,life_y),24,PAPER,0,INK,true)
	_box(Vector2(245,life_y),Vector2(114,15),Color("375070"),7)
	_life_bar(f,Vector2(245,life_y),114,15,Color("67f3ae") if f.hp>25 else CORAL,true)
	for i in Game.LIMIT:
		_star(Vector2(152+i*34,100 if networked else 91),14,LEMON if i<f.score else Color("4b6484"))
	_action_meter(75,"右键","冲刺",f.cooldown,Game.DASH_WAIT,AQUA,f.dash>0)
	_action_meter(174,"C","格挡" if f.parry>0 else "防御",f.guard_cd,Game.GUARD_CD,
		LEMON if f.parry>0 else Color("78efb3"),f.guard>0)
	_action_meter(273,"G","投冰" if f.carrying>=0 else "抓投",f.throw_cd,Game.THROW_CD,LEMON)
	if guide.visible and guide.display_reach>0.0:
		var hit_ready:bool = not guide.targets.is_empty()
		var accent:Color = CORAL if hit_ready else (AQUA if guide.kind==0 else LEMON)
		var action:String = ["快拳","重拳","重锤"][guide.kind]
		var opening := roundi(Game.angle_for(f.skin,guide.kind)*2.0)
		if is_equal_approx(guide.display_reach,Game.THROW_RANGE):
			action="抓投"
			opening=roundi(2*minf(rad_to_deg(acos(Game.THROW_DOT)),Game.angle_for(f.skin,1)))
		elif guide.kind==1 and (f.dash>0 or f.lunge>0 or f.dash_followup>0):
			action="冲拳"
		if not f.grounded and action!="抓投":
			action=["空拳","空重拳","空锤"][guide.kind]
		_box(Vector2(174,218),Vector2(292,37),INK,16)
		_text(action,Vector2(67,218),18,accent)
		_text("%.2f m"%guide.display_reach,Vector2(145,218),18,PAPER)
		_text("%d°"%opening,Vector2(221,218),18,Color("bddbef"))
		_text("%d 人"%guide.targets.size(),Vector2(284,218),17,accent)
	var buff_x := 100
	for kind in [1,3]:
		var left := f.bolt if kind == 1 else f.hammer
		if left <= 0:
			continue
		_box(Vector2(buff_x,260),Vector2(142,34),INK,17)
		_text(("闪电 " if kind==1 else "重锤 ") + "%.1f s" % left,Vector2(buff_x,260),18,LEMON)
		buff_x += 149
	_box(Vector2(720,48),Vector2(204,76), INK,32)
	var remaining := ceili(game.clock)
	_text("%02d:%02d" % [floori(remaining/60.0),remaining%60],Vector2(720,47),39,LEMON if remaining<=15 else PAPER,0,INK,true)
	if root.announcement_time<=0 and (game.countdown>0 or game.clock>Game.DURATION-2.0):
		_text("率先击飞 %d 人获胜"%Game.LIMIT,Vector2(720,106),19,PAPER,6)
	var best := game.players[game.leader()]
	var leader := MAP_CENTER+Vector2(0,MAP_RADIUS+40)
	_box(leader,Vector2(159,45),INK,22)
	_face(leader-Vector2(53,0),15,best.skin,PAPER,2)
	var point:=best.score==Game.LIMIT-1
	_text("赛点" if point else "领先",leader-Vector2(9,0),16,LEMON if point else PAPER)
	_star(leader+Vector2(28,-1),11,LEMON)
	_text(str(best.score),leader+Vector2(55,0),21,PAPER,0,INK,true)
	if root.room.mode != Room.SINGLE:
		var total := 0
		for g in game.players:
			total += int(g.human)
		_fitted(root.player_name(best.id),leader+Vector2(0,39),186,18,PAPER,5)
		_text("联机  %d / 6" % total,leader+Vector2(0,66),18,PAPER,5)
	if root.announcement_time>0:
		_announcement()
	elif root.report_time>0:
		var tone:=LEMON if root.report_hits>0 else Color("bbcddd")
		var y:=139+13*maxf(0,root.report_time-0.86)*5.0
		_box(Vector2(720,y),Vector2(364 if root.report_hits>0 and id==1 else 322,46),INK,23,2,tone)
		_text(root.skill_report,Vector2(720,y),23,tone,0,INK,true)
	elif root.notice_time > 0:
		_text(root.notice,Vector2(720,151),28,LEMON,7,INK,true)
	if game.countdown > 0:
		_text(str(ceili(game.countdown)),C,106,LEMON,17,INK,true)
	elif game.clock > Game.DURATION-0.54:
		_text("开打！",C,73,LEMON,16,INK,true)
	elif f.dead > 0 and game.winner<0:
		_text("%.1f 秒后回场" % f.dead, Vector2(720,602),32,PAPER,8,INK,true)
	var shown:Array[Vector2]=[]
	for i in range(pops.size()-1,-1,-1):
		var b := pops[i]
		var age: float = root.t - b.born
		if age >= 0.56:
			pops.remove_at(i)
			continue
		if not cam.is_position_in_frustum(b.where):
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
	if game.clock<Game.DURATION-4.5:
		return
	_box(Vector2(556,760),Vector2(1042,46),Color(0.04,0.11,0.23,0.87),23)
	var keys := ["WASD","空格","左键","左 Ctrl","Q","F","Esc"]
	var hints := ["移动","二段跳","快拳 · 蓄力松开","空中下砸","转向","换道具","菜单"]
	var xx := [90,224,365,596,750,865,990]
	var hint_x := [154,289,472,675,795,918,1043]
	for i in keys.size():
		var w := [72,55,55,68,32,32,49][i] as int
		_box(Vector2(xx[i],760),Vector2(w,28),PAPER,8)
		_text(keys[i],Vector2(xx[i],760),16,INK)
		_text(hints[i],Vector2(hint_x[i],760),17,PAPER)

func _show_sweep(left:float,owner:int) -> void:
	# Keep the actual launch visible in the centre during the brief cut-in.
	var t:=1.0-left/0.76
	var k:=smoothstep(0,0.095,t)*(1.0-smoothstep(0.72,1,t))
	var skin:int=root.game.players[owner].skin
	var tone:=Face.tint(skin).lightened(0.20)
	for i in 54:
		var phi:=TAU*i/54.0+0.016*sin(7.0*t+i)
		var ray:=Vector2(cos(phi),sin(phi))
		var normal:=ray.orthogonal()
		var scale:=minf(742.0/maxf(absf(ray.x),0.01),424.0/maxf(absf(ray.y),0.01))
		var base:=C+ray*scale
		var tail:=base-ray*scale*k*(0.18+0.19*absf(sin(i*11.2+t*2.0)))
		var w:=k*(2.0+3.0*absf(cos(i*5.71)))
		draw_colored_polygon(PackedVector2Array([base+normal*w,tail,base-normal*w]),Color(tone if i%4==0 else PAPER,0.62*k))
	var dark:=Color(INK,0.97)
	draw_rect(Rect2(0,0,1440,55*k),dark)
	draw_rect(Rect2(0,810-55*k,1440,55*k),dark)
	var origin:=Vector2(720+52*(1-k),118-210*(1-k))
	var badge:=PackedVector2Array([origin+Vector2(-234,-36),origin+Vector2(250,-36),origin+Vector2(211,36),origin+Vector2(-265,36)])
	draw_colored_polygon(badge,dark)
	draw_line(origin+Vector2(-253,37),origin+Vector2(208,37),tone,6,true)
	_face(origin+Vector2(-182,0),32,skin,PAPER,3)
	_text("全员命中！",origin+Vector2(-20,0),44,LEMON,0,INK,true)
	_text("× 5",origin+Vector2(144,0),42,PAPER,0,INK,true)
	_text(Game.SKILL_NAMES[skin],Vector2(720,837-55*k),24,tone,0,INK,true)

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

func _help() -> void:
	_modal("第三人称乱斗",692,852)
	_round_button("back",Vector2(1086,122))
	_text("打空对手生命或将其击落海里，先得 %d 分获胜。小地图黄箭头代表你。"%Game.LIMIT,Vector2(720,179),21)
	_box(Vector2(720,363),Vector2(758,308),Color("e8f3ff"),24)
	var moves := [
		["鼠标 / 滚轮","鼠标控制朝向，滚轮调远近，Q 快速转向对手"],
		["WASD / 空格","按视角移动，空格可二段跳。小地图蓝圈是弹跳垫"],
		["左键 / J","按下快拳，按住蓄力，松开出重拳。能打回炸弹"],
		["右键 / K","冲刺保留蓄力，途中松开左键打出蓄力冲拳"],
		["C / 鼠标中键","按住防御，在被击中前一刻按下可精准格挡"],
		["G","近身抓投破防。面向冰块按 G 举起，再按 G 投出"],
		["左 Ctrl","空中蓄力下砸，落地后短暂硬直"],
		["R","英雄专属技能，起手有霸体，仍会受到伤害"],
	]
	for i in moves.size():
		var y := 236 + i*36
		_text(moves[i][0],Vector2(439,y),20,BLUE)
		_text(moves[i][1],Vector2(801,y),20)
	_text("空手自动拾取      F  换道具      E  使用",Vector2(720,548),22,INK,0,INK,true)
	for i in 4:
		var p := Vector2(531+(i%2)*378,602+floori(i/2.0)*53)
		_box(p,Vector2(360,44),Color("edf4fa"),17)
		_text(["炸弹   按抛物线投掷，抬高扔得更远","闪电   加快移动和出拳","红心   恢复 45 点生命","重锤   扩大前方范围并增伤"][i],p,19)
	var shortcuts := "Esc 释放鼠标，点击继续战斗恢复视角控制     ·     M 音效" if _web else "F11 全屏     ·     M 音效     ·     Esc 进入菜单可调鼠标灵敏度"
	_text(shortcuts,Vector2(720,709),18,Color("536789"))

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
	var center := Vector2(x,264)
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
	_modal("好友联机",548-2*shift,698,57)
	_round_button("back",Vector2(1007,190+shift))
	if not _web:
		_box(Vector2(720,264),Vector2(554,62),Color("e1effd"),23)
		_network_tab("online",584,"房间号")
		_network_tab("lan",856,"局域网")
	_button("online_host" if online else "host",Vector2(720,349-shift),Vector2(550,68),"创建房间",LEMON,28,"room")
	for side in [-1,1]:
		draw_line(Vector2(720+side*92,408-shift),Vector2(720+side*269,408-shift),Color("c8dced"),2,true)
	_text("或加入好友房间",Vector2(720,408-shift),19,Color("587597"))
	_button("online_join" if online else "join",Vector2(909,463-shift),Vector2(172,64),"加入房间",AQUA,24)
	var hint := "创建后，把房间号发给好友即可联机" if online else "请先和好友连接同一个局域网"
	var error: bool = root.status != ""
	_room_note(root.status if error else hint,537-shift,Color("bf3050") if error else BLUE)
	_box(Vector2(720,610-shift),Vector2(550,64),Color("e8f4ff"),21)
	for i in 3:
		_face(Vector2(520+i*34,610-shift),19,[1,0,5][i],PAPER,3)
	_text("最多 6 人，空位由电脑补齐",Vector2(777,609-shift),21)

func _connecting() -> void:
	_modal("正在连接房间",340,622,66)
	var track := Vector2(720,366)
	_box(track,Vector2(338,14),Color("deecfa"),7)
	var x := sin(root.t*3.8)*129.
	_box(track+Vector2(x,0),Vector2(80,14),BLUE,7)
	_star(track+Vector2(x,0),15,LEMON,root.t*3.6,5,4)
	_room_note(root.status if root.status!="" else "请稍候…",418,BLUE,538)
	_button("cancel",Vector2(720,493),Vector2(266,63),"取消",PAPER,24)

func _room_ticket(host:bool) -> void:
	var p := Vector2(956,95)
	if not (_web or root.room.online):
		_box(p,Vector2(616,76),Color("e8f4ff"),19)
		_text("把房主 IP 发给同一局域网的好友" if host else "已连接到房主",p-Vector2(0,17),18)
		_fitted(root.local_ip if host else "等待房主开始乱斗",p+Vector2(0,14),584,22,BLUE)
		return
	_box(p,Vector2(616,76),INK,21)
	for side in [-1,1]:
		draw_circle(p+Vector2(side*308,0),9,PAPER,true,-1,true)
	draw_dashed_line(Vector2(782,68),Vector2(782,122),Color("6581a8"),2.5,6)
	_text("房间号",Vector2(721,94),23,AQUA)
	_text(root.room.code,Vector2(915,93),44,LEMON,0,INK,true)
	_button("copy_code",Vector2(1146,95),Vector2(176,52),"复制房间号",PAPER,21)

func _hero_card(skin:int,chosen:bool) -> void:
	var key := "skin"+str(skin)
	var pos := Vector2(288+(skin%3)*236,291+floori(skin/3.0)*168)
	var extent := Vector2(218,148)
	hits[key] = Rect2(pos-extent*0.5,extent)
	var hot := _hovered==key
	var p := pos+Vector2(0,3 if _pressed==key else (-3 if hot else 0))
	var tint := Face.tint(skin)
	var tone := tint.lerp(PAPER,0.79)
	_box(pos+Vector2(0,6),extent,INK if chosen else Color("c9ddf1"),23)
	_box(p,extent,LEMON if chosen else tone,23,4 if chosen or hot else 2,INK if chosen else (BLUE if hot else tint.lerp(INK,0.28)))
	_face(p+Vector2(-56,-22),35,skin,INK if chosen else PAPER,4)
	_text(root.NAMES[skin],p+Vector2(41,-36),25,INK,0,INK,true)
	_text(Game.SKILL_NAMES[skin],p+Vector2(41,0),19,INK)
	_box(p+Vector2(0,42),Vector2(198,40),INK if chosen else Color(PAPER,0.86),14)
	_fitted(Game.SKILL_HINTS[skin],p+Vector2(0,41),186,17,PAPER if chosen else INK)
	if chosen:
		var mark := p+Vector2(93,-62)
		draw_circle(mark,17,INK,true,-1,true)
		draw_polyline(PackedVector2Array([mark+Vector2(-8,0),mark+Vector2(-2,6),mark+Vector2(9,-7)]),PAPER,4,true)

func _room_member(f:Game.Fighter) -> void:
	var mine:bool = root.me==f.id
	var center := Vector2(1086,242+f.id*68)
	var tone := LEMON if mine else (Color("e2f0ff") if f.human else Color("f1f5fa"))
	_box(center,Vector2(350,58),tone,20,3 if mine else 0)
	_face(center+Vector2(-140,0),21,f.skin,INK if mine else PAPER,2)
	if not f.human:
		draw_circle(center+Vector2(-140,0),22,Color(PAPER,0.56),true,-1,true)
	var color := INK if f.human else Color("65809f")
	_fitted(root.player_name(f.id),center-Vector2(16,1),185,21,color)
	var role := "你" if mine else ("玩家" if f.human else "电脑")
	_box(center+Vector2(122,0),Vector2(72,32),INK if mine else PAPER,12)
	_text(role,center+Vector2(122,-1),17,LEMON if mine else color)

func _lobby(host: bool) -> void:
	var online: bool = _web or root.room.online
	var game:Game = root.game
	var skin := game.players[root.me].skin
	_modal("",734,1180)
	_text("好友房间" if online else "局域网房间",Vector2(280,93),38,INK,0,INK,true)
	_box(Vector2(447,95),Vector2(106,43),LEMON if host else AQUA,17)
	_text("房主" if host else "玩家",Vector2(447,94),22)
	_room_ticket(host)
	for y in [149,635]:
		draw_line(Vector2(179,y),Vector2(1261,y),Color("dce8f6"),2,true)
	_text("选择英雄",Vector2(236,184),27,INK,0,INK,true)
	_text("可以和好友选同一位英雄",Vector2(754,185),19,Color("587597"))
	for i in Game.COUNT:
		_hero_card(i,i==skin)
	_box(Vector2(524,586),Vector2(690,59),INK,20)
	_box(Vector2(212,586),Vector2(37,33),Face.tint(skin).lightened(0.26),10)
	_text("R",Vector2(212,585),21,INK,0,INK,true)
	_text(Game.SKILL_NAMES[skin],Vector2(297,585),21,LEMON)
	_text("冷却 %.1f 秒"%Game.SKILL_CD[skin],Vector2(445,585),19,PAPER)
	_text("拳距 %.2f m"%Game.FIST_RANGE[skin],Vector2(604,585),19,AQUA)
	_text("移速 %.2f m/s"%Game.RUN_SPEED[skin],Vector2(775,585),18,PAPER)
	_text("房间成员",Vector2(969,184),27,INK,0,INK,true)
	var count := 0
	for f in game.players:
		count += int(f.human)
		_room_member(f)
	_text("%d / %d 人"%[count,Game.COUNT],Vector2(1210,185),20,BLUE)
	_text("昵称",Vector2(213,687),23)
	var saved:bool = root.t<_name_saved_until and nickname.text==root.nickname
	_button("rename",Vector2(588,688),Vector2(108,53),"已保存" if saved else "保存",Color("76efbc") if saved else AQUA,22)
	var note:String = root.status if root.status!="" else "最多 8 个字，留空使用默认昵称"
	_fitted(note.replace("\n"," "),Vector2(412,738),494,17,BLUE if root.status!="" else Color("587597"))
	_button("home",Vector2(846,688),Vector2(201,65),"退出房间",PAPER,23)
	if host:
		_button("play",Vector2(1120,688),Vector2(280,67),"开始乱斗",LEMON,28)
	else:
		_box(Vector2(1120,688),Vector2(280,65),Color("e6f3ff"),22)
		_text("等待房主开始",Vector2(1120,687),23,BLUE)

func _overlay() -> void:
	var host: bool = root.room.mode == Room.HOST
	var guest: bool = root.room.mode == Room.GUEST
	if root.page == "lobby":
		_lobby(host)
	if root.page == "over":
		var game: Game = root.game
		var champ := game.winner
		_modal("你赢了！" if champ == root.me else root.player_name(champ)+" 获胜！",686,760)
		var sorted := game.players.duplicate()
		sorted.sort_custom(func(a: Game.Fighter,b: Game.Fighter) -> bool: return a.score>b.score if a.score!=b.score else a.damage>b.damage)
		for i in sorted.size():
			var f: Game.Fighter = sorted[i]
			var y := 212+i*66
			_box(Vector2(720,y),Vector2(664,60),LEMON if f.id==root.me else Color("eaf3fd"),15)
			_text(str(i+1),Vector2(425,y),24)
			_face(Vector2(488,y),22,f.skin,INK,2)
			_fitted(root.player_name(f.id)+(" · 你" if f.id==root.me else ""),Vector2(648,y),232,21,INK)
			_text(str(f.damage)+" 伤害",Vector2(855,y),18,Color("435c76"))
			_star(Vector2(960,y),15,Color("ffac21"),-1.5,5,2)
			_text(str(f.score),Vector2(1009,y),24)
		_button("home",Vector2(577,651),Vector2(226,68),"返回主页",PAPER,24)
		if not guest:
			_button("play",Vector2(851,651),Vector2(244,68),"再来一局",LEMON,26)
		else:
			_text("等房主开下一局",Vector2(851,651),21,BLUE)
		_text("同分时，造成伤害更多的玩家胜出",Vector2(720,719),17,Color("537193"))
	match root.popup:
		"help":
			_help()
		"settings":
			_modal("视角设置",384,688)
			_sensitivity(405)
			_button("back",Vector2(720,519),Vector2(320,66),"完成",LEMON,26)
		"online","lan":
			_network_menu()
		"connecting":
			_connecting()
		"pause":
			var show_code: bool = (host or guest) and root.room.online and root.room.code != ""
			_modal("对战仍在继续" if host or guest else "暂停",694 if show_code else 622,688,52 if show_code else 48)
			_sensitivity(263)
			_button("back",Vector2(720,360),Vector2(354,68),"点击继续战斗" if _web else "继续战斗",LEMON,28)
			_button("home",Vector2(720,458),Vector2(354,66),"解散房间" if host else "返回主页",PAPER,25)
			_round_button("mute",Vector2(521,562))
			_round_button("screen",Vector2(919,562))
			_button("help",Vector2(720,562),Vector2(230,56),"玩法与按键",AQUA,22)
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
		_play_hud()
	_overlay()
	if root.show_fps:
		_text(str(Engine.get_frames_per_second())+" FPS",Vector2(80,775),20,PAPER,5)


extends RefCounted
## The home illustration also supplies the lettering and both button faces.
## Only their source rectangles use the mockup's 1600 x 900 coordinate system.
const Icon = preload("res://scripts/ui/menu_skin.gd")
const Visuals = preload("res://scripts/fighter/hero_visual_registry.gd")
const ART = preload("res://assets/ui/menu/home.png")
const CANVAS := Vector2(1440, 810)
const SOURCE := Vector2(1600, 900)
const INK := Color("44115e")
const CREAM := Color("fef7ee")
const TILE := Vector2(67, 67)

var _panel := PackedVector2Array()
var _edge := PackedVector2Array()
var _avatar := PackedVector2Array()
var _avatar_uv := PackedVector2Array()
var _last_choice := "solo"
var _keyboard := false


func _init() -> void:
	# Lay a clean curved panel over the original, fixed menu and lower nameplate.
	for i in 65:
		var p := Vector2(511, -20).bezier_interpolate(Vector2(663, 232),
				Vector2(669, 622), Vector2(468, 921), i / 64.)
		_edge.append(p * .9)
	_panel = _edge.duplicate()
	_panel.append_array(PackedVector2Array([Vector2(-18, 829), Vector2(-18, -18)]))
	# Clip the live portrait to the rounded square without a separate viewport.
	for corner in 4:
		var offset := Vector2.from_angle((corner + .5) * PI * .5).sign() * 17.5
		for j in 10:
			var local := offset + 17. * Vector2.from_angle((corner + j / 9.) * PI * .5)
			_avatar.append(local)
			_avatar_uv.append(Vector2(.5, .51) + local / 111.)


func _art(ui, dest: Rect2, source: Rect2, tint := Color.WHITE) -> void:
	var scale: Vector2 = ART.get_size() / SOURCE
	ui.draw_texture_rect_region(ART, dest, Rect2(source.position * scale, source.size * scale), tint)


func _background(ui) -> void:
	ui.draw_texture_rect(ART, Rect2(Vector2.ZERO, CANVAS), false)
	# Blend a nearby patch of sky across both baked-in controls.
	var x := PackedFloat32Array([1074.6, 1129.4, 1440.])
	var y := PackedFloat32Array([0., 102., 118.8])
	for i in 2:
		for j in 2:
			var quad := PackedVector2Array([Vector2(x[i], y[j]), Vector2(x[i+1], y[j]),
					Vector2(x[i+1], y[j+1]), Vector2(x[i], y[j+1])])
			var colors := PackedColorArray()
			var uv := PackedVector2Array()
			for p in quad:
				uv.append((p - Vector2(326.7, 0)) / CANVAS)
				colors.append(Color(1., 1., 1., 0. if p.x == x[0] or p.y == y[2] else 1.))
			ui.draw_polygon(quad, colors, uv, ART)
	ui.draw_colored_polygon(_panel, CREAM)
	ui.draw_polyline(_edge, Color("d9adfb"), 8., true)
	_art(ui, Rect2(69.3, 144, 418.5, 279), Rect2(69, 110, 465, 310))


func _target(ui, key: String, rect: Rect2) -> Vector2:
	ui.hits[key] = rect
	var lift := 3. if ui.pressed == key else (-3. if ui.hovered == key else 0.)
	return rect.get_center() + Vector2(0, lift)


func _mode(ui, key: String, rect: Rect2, source: Rect2) -> void:
	var p := _target(ui, key, rect)
	var hot: bool = ui.hovered == key
	var down: bool = ui.pressed == key
	var size := rect.size * (.99 if down else (1.025 if hot else 1.))
	_art(ui, Rect2(p - size * .5, size), source, Color(1.04, 1.04, 1.04) if hot else Color.WHITE)
	if _keyboard and ui.home_choice == key:
		ui.box(p, size + Vector2(12, 12), Color.TRANSPARENT, 35, 4, Color("ffb52a"))


func _tile(ui, key: String, icon: String, rect: Rect2) -> void:
	var p := _target(ui, key, rect)
	var gear := key == "settings"
	var shadow := Color("c8adee") if gear else Color("2872a355")
	var fill := Color("ece1ff") if gear else Color("fffbf3")
	ui.box(rect.get_center() + Vector2(0, 5), TILE, shadow, 21)
	ui.box(p, TILE, fill.lightened(.35) if ui.hovered == key else fill, 21)
	Icon.icon(ui, icon, p, 34., INK)


func _identity(ui) -> void:
	var label: String = ui.root.nickname if not ui.root.nickname.is_empty() else "设置昵称"
	var width := clampf(-2. * ui.text_offset(label, 24, true).x, 100., 208.)
	var rect := Rect2(54, 36, width + 144., 69.)
	var p := _target(ui, "nickname", rect)
	var left := p - Vector2(rect.size.x * .5, 0)
	ui.box(rect.get_center() + Vector2(0, 5), rect.size, Color("d9c5f2"), 23)
	ui.box(p, rect.size, Color.WHITE, 23, 3, Color("b891fb") if ui.hovered == "nickname" else Color("ead8f6"))
	var center := left + Vector2(34.5, 0)
	ui.box(center + Vector2(0, 4), Vector2(69, 69), Color("e9922c"), 17)
	ui.draw_set_transform(center, 0.)
	ui.draw_colored_polygon(_avatar, Color.WHITE, _avatar_uv, Visuals.portrait(ui.portrait_skin(ui.root.me)))
	ui.draw_set_transform(Vector2.ZERO, 0.)
	ui.fitted(label, left + Vector2(84 + width * .5, -1), width, 24, INK, 0, true)
	Icon.icon(ui, "pen", left + Vector2(width + 113, 0), 22., Color("6d3dba"))
	_tile(ui, "settings", "settings", Rect2(Vector2(rect.end.x + 16, 37), TILE))


func draw(ui) -> void:
	if ui.hovered != "":
		_keyboard = false
	elif _last_choice != ui.home_choice:
		_keyboard = true
	_last_choice = ui.home_choice
	_background(ui)
	_identity(ui)
	_tile(ui, "mute", "mute" if ui.root.audio.muted else "speaker", Rect2(1333.8, 34.2, 67, 67))
	_mode(ui, "solo", Rect2(55.8, 467.1, 432, 101.7), Rect2(62, 485, 480, 113))
	_mode(ui, "online", Rect2(55.8, 589.5, 432, 107.1), Rect2(61, 620, 480, 119))

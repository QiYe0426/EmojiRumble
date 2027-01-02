extends RefCounted
## Friend rooms. RoomDigits owns the six slots and the touch keypad above them.
const Menu = preload("res://scripts/ui/menu_view.gd")
const Icon = preload("res://scripts/ui/menu_skin.gd")
const Visuals = preload("res://scripts/fighter/hero_visual_registry.gd")
const TEAM = preload("res://assets/ui/menu/team.png")
const HOST_X := 408.
const JOIN_X := 1032.
const ACTION_SIZE := Vector2(511, 76)
const AMBER := Color("804126")
static var _banners: Dictionary[bool, ImageTexture] = {}


static func draw(ui) -> void:
	Menu.stage(ui, "好友联机")
	for x: float in [HOST_X, JOIN_X]:
		Menu.panel(ui, Vector2(x, 434), Vector2(581, 553))
		_banner(ui, x, x == HOST_X)
	Menu.setup(ui, HOST_X, 347.)
	Menu.action(ui, "online_host", Vector2(HOST_X, 638), ACTION_SIZE, "创建房间", "plus")
	_join(ui)
	_footer(ui)


# The rounded banner, printed dots and radial stripes never change. Rasterize
# twice, once per colourway, instead of redrawing hundreds of dots per frame.
static func _banner_texture(host: bool) -> ImageTexture:
	if _banners.has(host):
		return _banners[host]
	var dots := ""
	for x in range(14, 290, 14):
		for y in range(8, 136, 14):
			if x < 28 and y < 23:
				continue
			dots += '<circle cx="%d" cy="%d" r="1.9" fill-opacity="%.2f"/>' % [x, y, .31 * (1. - x / 290.)]
	var svg := """<svg xmlns="http://www.w3.org/2000/svg" width="1130" height="280" viewBox="0 0 565 140">
		<defs><linearGradient id="fill" x1="0" y1="0" x2="1" y2="0.2">
		<stop stop-color="#%s"/><stop offset="1" stop-color="#%s"/></linearGradient></defs>
		<path fill="url(#fill)" d="M35 0H530Q565 0 565 35V123Q565 140 548 140H17Q0 140 0 123V35Q0 0 35 0Z"/>
		<g fill="#fff">%s</g>
		<path fill="#fff" fill-opacity=".16" d="M429 126L151 105L146 125Z M429 126L166 0H249Z
		M429 126L322 0H368Z M429 126L401 0H431Z M429 126L461 0H496Z M429 126L546 12L561 32Z
		M429 126L565 59V87Z M429 126L565 106V123Z M429 126L505 140H474Z M429 126L444 140H436Z
		M429 126L423 140H414Z M429 126L391 140H364Z"/></svg>""" % [
			"ffb03a" if host else "7751ef", "ffe784" if host else "c18dff", dots]
	var image := Image.new()
	image.load_svg_from_string(svg)
	image.fix_alpha_edges()
	image.generate_mipmaps()
	_banners[host] = ImageTexture.create_from_image(image)
	return _banners[host]


static func _actor(ui, cell: Vector2, center: Vector2, size: float, angle: float) -> void:
	var tile: Vector2 = TEAM.get_size() / Vector2(3, 2)
	ui.draw_set_transform(center, angle)
	ui.draw_texture_rect_region(TEAM, Rect2(Vector2.ONE * (-.5 * size), Vector2.ONE * size), Rect2(tile * cell, tile))
	ui.draw_set_transform(Vector2.ZERO, 0.)


static func _banner(ui, x: float, host: bool) -> void:
	ui.draw_texture_rect(_banner_texture(host), Rect2(x - 282.5, 165, 565, 140), false)
	var label := "创建房间" if host else "加入房间"
	ui.draw_set_transform(Vector2(x - 162, 234), -.052)
	ui.text(label, Vector2(0, 3), 42, Color("fff4aa") if host else Color("5c2398"), 0, Menu.INK, true)
	ui.text(label, Vector2.ZERO, 42, Color("651f38") if host else Color.WHITE, 0, Menu.INK, true)
	ui.draw_set_transform(Vector2.ZERO, 0.)
	var t: float = ui.root.t * 1.8
	if host:
		_actor(ui, Vector2.ZERO, Vector2(x + 142, 208 + 4 * sin(t)), 193, 0.)
		ui.draw_set_transform(Vector2(x + 66, 173), -.43)
		Icon.icon(ui, "crown", Vector2(0, 4), 52., Color("e08a27"))
		Icon.icon(ui, "crown", Vector2.ZERO, 52., Color("fff8de"))
		Icon.icon(ui, "crown", Vector2.ZERO, 43., Color("ffcd25"))
		ui.draw_set_transform(Vector2.ZERO, 0.)
		Icon.icon(ui, "spark", Vector2(x + 19, 264), 31., Color.WHITE)
		Icon.icon(ui, "spark", Vector2(x + 238, 200), 33., Color.WHITE)
	else:
		_actor(ui, Vector2(0, 1), Vector2(x + 206, 231 - 4 * sin(t)), 137, .19)
		_actor(ui, Vector2(1, 0), Vector2(x + 90, 211 + 4 * sin(t)), 185, -.12)
		Icon.icon(ui, "spark", Vector2(x - 11, 259), 34., Color("fff47f"))
		Icon.icon(ui, "spark", Vector2(x + 259, 189), 26., Color("fff47f"))


static func _hotspot(ui, key: String, p: Vector2, size: Vector2) -> Vector2:
	ui.hits[key] = Rect2(p - size * .5, size)
	return p + Vector2(0, 2 if ui.pressed == key else (-2 if ui.hovered == key else 0))


static func _join(ui) -> void:
	ui.text("6 位房间号", Vector2(833, 346), 23, Menu.INK, 0, Menu.INK, true)
	var paste := _hotspot(ui, "paste_code", Vector2(1246, 345), Vector2(100, 42))
	Icon.icon(ui, "paste", paste - Vector2(21, 0), 23., Menu.PURPLE)
	ui.text("粘贴", paste + Vector2(13, 0), 19, Menu.PURPLE, 0, Menu.INK, true)
	var status: String = ui.root.status
	var hint := "输入好友发来的房间号，按回车或点击加入房间"
	ui.fitted(hint if status.is_empty() else status, Vector2(JOIN_X, 483), 509, 18,
			Menu.SUB if status.is_empty() else Color("bc2052"))
	var p := Vector2(JOIN_X, 540)
	var bar := Vector2(511, 71)
	if not ui.is_web:
		p = _hotspot(ui, "lan", p, bar)
	ui.box(p, bar, Color("ffe7b1") if ui.hovered == "lan" else Color("fff1d6"), 22)
	Icon.icon(ui, "users", p - Vector2(220, 0), 26., AMBER)
	if ui.is_web:
		ui.text("建好房间后，复制房间号发给好友即可邀请", p + Vector2(19, 0), 19, AMBER)
	else:
		ui.text("局域网联机", p - Vector2(140, 0), 21, AMBER, 0, AMBER, true)
		ui.text("使用房主 IP", p + Vector2(137, 0), 18, AMBER)
		Icon.icon(ui, "right", p + Vector2(222, 0), 25., AMBER)
	var join := Vector2(JOIN_X, 638)
	var ready: bool = ui.code.text.length() == 6
	Menu.action(ui, "online_join", join, ACTION_SIZE, "加入房间", "arrow", ready)
	# Allow an incomplete code to trigger the same validation as Enter.
	if not ready:
		ui.hits["online_join"] = Rect2(join - ACTION_SIZE * .5, ACTION_SIZE)


static func _footer(ui) -> void:
	var label: String = ui.root.nickname if not ui.root.nickname.is_empty() else "设置昵称"
	var width := clampf(-2. * ui.text_offset(label, 22, true).x, 88., 192.)
	var size := Vector2(width + 116, 52)
	var p := _hotspot(ui, "nickname", Vector2(47 + size.x * .5, 763), size)
	ui.box(p + Vector2(0, 4), size, Color("21639f3b"), 26)
	ui.box(p, size, Color("fffbf3"), 26)
	ui.draw_texture_rect(Visuals.portrait(ui.portrait_skin(ui.root.me)),
			Rect2(p - Vector2(size.x * .5 - 9, 21), Vector2(42, 42)), false)
	ui.fitted(label, p + Vector2(9, 0), width, 22, Menu.INK, 0, true)
	Icon.icon(ui, "pen", p + Vector2(width * .5 + 29, 0), 22., Menu.INK)
	size = Vector2(158, 48)
	p = _hotspot(ui, "help", Vector2(1314, 764), size)
	ui.box(p + Vector2(0, 4), size, Color("21639f3b"), 24)
	ui.box(p, size, Color("fffbf3"), 24)
	Icon.icon(ui, "help", p - Vector2(51, 0), 23., Menu.INK)
	ui.text("玩法与按键", p + Vector2(16, -1), 19, Menu.INK, 0, Menu.INK, true)

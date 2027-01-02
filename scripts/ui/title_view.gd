extends RefCounted
## The stage and active 3D fighter remain live behind the menu.
const Game = preload("res://scripts/sim/match.gd")
const Visuals = preload("res://scripts/fighter/hero_visual_registry.gd")
const IslandSkin = preload("res://scripts/ui/island_skin.gd")
const INK := IslandSkin.INK
const PAPER := IslandSkin.PAPER
const LEMON := IslandSkin.LEMON
const AQUA := IslandSkin.AQUA

var _glove: ImageTexture


func _boxing_glove() -> Texture2D:
	if not _glove:
		var image := Image.new()
		image.load_svg_from_string("""<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="0 0 128 128">
			<g stroke="#133553" stroke-width="6" stroke-linejoin="round">
				<path fill="#ff6356" d="M23 76 Q18 59 25 39 C31 10 53 4 81 13 Q113 22 113 52 Q113 78 85 88 L70 107 31 95 Z"/>
				<path fill="#c83542" stroke="none" d="M29 71 Q86 94 109 42 Q117 72 82 86 L69 101 29 86Z"/>
				<path fill="#ff7161" stroke-linecap="round" d="M28 86 C4 70 14 47 26 46 Q42 43 44 64 Q58 65 63 76"/>
				<rect x="15" y="88" width="61" height="26" rx="8" transform="rotate(18 46 101)" fill="#fffdf4"/>
				<path d="M25 96 L51 104" stroke="#55e4ce" stroke-width="8"/>
			</g>
			<path d="M42 37 Q49 20 68 24" stroke="#fff5dd" stroke-width="8" stroke-linecap="round" fill="none"/>
			<circle cx="81" cy="28" r="4" fill="#fff5dd"/>
		</svg>""")
		_glove = ImageTexture.create_from_image(image)
	return _glove


func _logo(ui) -> void:
	var center := Vector2(337, 249 + sin(ui.root.t * 2.2) * 3.)
	ui.draw_set_transform(center, -.067)
	# A common dark silhouette joins both rows into one sticker.
	var words := ["疯狂", "emoji", "乱斗"]
	var sizes := [94, 99, 150]
	var tones := [PAPER, Color("71ffe2"), LEMON]
	var depths := [Color("72c6e3"), Color("0eabb3"), Color("ff8e2d")]
	var first_w: float = -2. * ui.text_offset(words[0], sizes[0], true).x
	var second_w: float = -2. * ui.text_offset(words[1], sizes[1], true).x
	var places := [Vector2(-second_w * .5 - 7., -83), Vector2(first_w * .5 + 7., -91), Vector2(0, 48)]
	for layer in 3:
		for i in 3:
			var pos: Vector2 = places[i]
			var drop := 11 if i == 2 else 8
			if layer == 0:
				ui.text(words[i], pos + Vector2(0, drop), sizes[i], INK, 33, PAPER, true)
				ui.text(words[i], pos, sizes[i], INK, 33, PAPER, true)
			elif layer == 1:
				ui.text(words[i], pos + Vector2(0, drop), sizes[i], INK, 24, INK, true)
				ui.text(words[i], pos, sizes[i], INK, 24, INK, true)
			else:
				ui.text(words[i], pos + Vector2(0, drop), sizes[i], depths[i], 5, INK, true)
				ui.text(words[i], pos, sizes[i], tones[i], 5, INK, true)
	for side in [-1, 1]:
		ui.draw_texture_rect(_boxing_glove(), Rect2(side * 221 - 60, -12, -120 * side, 120), false)
		ui.star(Vector2(175 * side, 107), 17, PAPER, -.1, 4, 6)
		ui.star(Vector2(274 * side, -43), 22 if side < 0 else 18, LEMON, -.2, 4, 7)
	ui.draw_set_transform(Vector2.ZERO, 0)


func _mode(ui, key: String, y: float, label: String, primary: bool) -> void:
	var selected: bool = ui.home_choice == key
	var pos := Vector2(335, y)
	var p := IslandSkin.button_face(ui, key, pos, Vector2(438, 91), LEMON if selected else PAPER)
	var icon := p - Vector2(154, 0)
	ui.draw_circle(icon, 28, INK, true, -1, true)
	if primary:
		ui.draw_colored_polygon(PackedVector2Array([icon + Vector2(-7, -13), icon + Vector2(-7, 13), icon + Vector2(13, 0)]), LEMON if selected else AQUA)
	else:
		for s in [-1, 1]:
			var head := icon + Vector2(8 * s, -6)
			ui.draw_circle(head, 6.5, LEMON if selected else AQUA, true, -1, true)
			ui.box(head + Vector2(0, 15), Vector2(15, 11), LEMON if selected else AQUA, 5)
	ui.text(label, p - Vector2(12, 1), 36, INK, 0, INK, true)
	if selected:
		ui.box(p + Vector2(150, 0), Vector2(77, 36), Color(INK, .14), 10, 2, Color(INK, .65))
		ui.text("Enter", p + Vector2(150, -1), 19, INK, 0, INK, true)
	else:
		var arrow := p + Vector2(166, 0)
		ui.draw_polyline(PackedVector2Array([arrow - Vector2(7, 11), arrow + Vector2(4, 0), arrow + Vector2(-7, 11)]), INK, 5, true)


func _portraits(ui) -> void:
	var count := Game.hero_count()
	var step := minf(86., 604. / count)
	var center := Vector2(1014, 721)
	var width := step * count + 20.
	var size := Vector2(width, 88)
	ui.box(center + Vector2(0, 6), size, IslandSkin.SHADE, 44)
	ui.box(center, size, INK, 44, 4, PAPER)
	for i in count:
		var key := "skin:%d" % i
		var pos := center + Vector2((i - (count - 1) * .5) * step, 0)
		var chosen: bool = ui.root.me == i
		var hot: bool = ui.hovered == key
		ui.hits[key] = Rect2(pos - Vector2(step * .5, 40), Vector2(step, 80))
		var lift := 9. if chosen else (5. if hot else 0.)
		pos.y -= 0. if ui.pressed == key else lift
		var r := step * (.405 if chosen or hot else .34)
		ui.face(pos, r, i, LEMON if chosen else (PAPER if hot else Color("47728b")), 4.)
		if chosen:
			IslandSkin.check_mark(ui, pos + Vector2(.78, .75) * r, 12.)
		if hot:
			ui.box(pos - Vector2(0, 69), Vector2(114, 39), INK, 18, 2, PAPER)
			ui.text(Visuals.hero_name(i), pos - Vector2(0, 70), 20, PAPER)


func draw(ui) -> void:
	_logo(ui)
	_mode(ui, "solo", 481, "单人乱斗", true)
	_mode(ui, "online", 600, "好友联机", false)
	_portraits(ui)
	ui.button("settings", Vector2(781, 55), Vector2(180, 57), "选项", PAPER, 23, "sensitivity")
	ui.round_button("help", Vector2(948, 55))
	ui.round_button("mute", Vector2(1022, 55))
	ui.round_button("screen", Vector2(1096, 55))
	var hints := {"help": "玩法与按键", "mute": "开启音效  M" if ui.root.audio.muted else "关闭音效  M", "screen": "全屏" if ui.is_web else "全屏  F11"}
	if ui.hovered in hints:
		var p: Vector2 = ui.hits[ui.hovered].get_center() + Vector2(0, 64)
		ui.box(p, Vector2(148, 41), INK, 17, 2, PAPER)
		ui.text(hints[ui.hovered], p, 19, PAPER)

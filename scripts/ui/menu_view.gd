extends RefCounted
## Shared drawing and hit targets for the island menus.
const Icon = preload("res://scripts/ui/menu_skin.gd")
const Game = preload("res://scripts/sim/match.gd")
const BAY = preload("res://assets/ui/menu/bay.png")
const INK := Color("48135f")
const PURPLE := Color("6337ee")
const SUB := Color("836599")
const CREAM := Color("fffbf3")
const PALE := Color("eee2ff")


static func panel(ui, p: Vector2, size: Vector2, radius: int = 40) -> void:
	ui.box(p + Vector2(0, 13), size, Color("2f347134"), radius)
	ui.box(p + Vector2(0, 8), size, Color("ba9fe4"), radius)
	ui.box(p, size, CREAM, radius)


static func target(ui, key: String, p: Vector2, size: Vector2) -> Vector2:
	ui.hits[key] = Rect2(p - size * .5, size)
	return p + Vector2(0, 4 if ui.pressed == key else (-2 if ui.hovered == key else 0))


static func tile(ui, key: String, p: Vector2, glyph: String, label := "") -> void:
	var size := Vector2(63 if label.is_empty() else 74 - 2 * ui.text_offset(label, 24, true).x, 62)
	var face := target(ui, key, p, size)
	var radius := 32 if key in ["prev", "next"] else 21
	ui.box(p + Vector2(0, 5), size, Color("3219594a"), radius)
	ui.box(face, size, PALE if ui.hovered == key else CREAM, radius)
	Icon.icon(ui, glyph, face - Vector2(0 if label.is_empty() else size.x * .5 - 29, 0), 33, INK)
	if not label.is_empty():
		ui.text(label, face + Vector2(14, -1), 24, INK, 0, INK, true)


static func stage(ui, title: String, back: String = "back") -> void:
	ui.draw_texture_rect(BAY, Rect2(0, 0, 1440, 810), false)
	var bits := [Vector2(50, 195), Vector2(325, 97), Vector2(1089, 71), Vector2(1338, 152),
			Vector2(79, 639), Vector2(151, 751), Vector2(715, 744), Vector2(1216, 779), Vector2(1391, 491)]
	for i in bits.size():
		ui.draw_set_transform(bits[i], -.46 + (i % 3) * .8)
		ui.box(Vector2.ZERO, Vector2(13, 27), [Color("b170ff"), Color("ff7789"), Color("ffdb42")][i % 3], 3)
	ui.draw_set_transform(Vector2.ZERO, 0)
	var leave := back == "leave_room"
	tile(ui, back, Vector2(132 if leave else 108, 59), "left", "离开房间" if leave else "返回")
	tile(ui, "mute", Vector2(1279, 59), "mute" if ui.root.audio.muted else "speaker")
	tile(ui, "settings", Vector2(1362, 59), "settings")
	if not title.is_empty():
		var p := Vector2(720, 58)
		ui.text(title, p + Vector2(0, 6), 48, INK, 12, Color("4c209791"), true)
		ui.text(title, p, 48, INK, 10, Color.WHITE, true)
		for side in [-1, 1]:
			Icon.icon(ui, "spark", p + Vector2(143 * side, -4), 36, Color("ffe038"))


static func action(ui, key: String, p: Vector2, size: Vector2, label: String, icon := "", enabled := true, primary := true) -> void:
	var lit := enabled and primary
	var face := target(ui, key, p, size) if enabled else p
	var fill := Color("5638eb") if lit else Color("e5d6fd")
	var edge := Color("3716a8") if lit else Color("bd9de9")
	var ink := Color.WHITE if lit else (INK if enabled else SUB)
	ui.box(p + Vector2(0, 7), size, edge, 23)
	ui.box(face, size, fill.lightened(.1) if enabled and ui.hovered == key else fill, 23, 2, fill.lightened(.14))
	var px := 30 if primary else 25
	var offset := 0.
	if icon != "":
		var end := icon == "arrow"
		var half: float = -ui.text_offset(label, px, true).x
		Icon.icon(ui, icon, face + Vector2(half + 7 if end else -half - 7, 0), 33, ink)
		offset = -22. if end else 22.
	ui.fitted(label, face + Vector2(offset, -2), size.x - 2 * absf(offset) - 15, px, ink, 0, true)


static func setup(ui, x: float, y: float) -> void:
	var hex: bool = ui.root.game_mode == Game.Mode.HEXTECH
	for i in 2:
		var p := Vector2(x, y + 135 * i)
		ui.text("参战人数" if i else "对战模式", p - Vector2(208, 0), 23, INK, 0, INK, true)
		if i:
			ui.text("空位由电脑补齐", p + Vector2(190, 0), 18, SUB)
			continue
		var link := target(ui, "modes", p + Vector2(201, 0), Vector2(123, 38))
		Icon.icon(ui, "help", link - Vector2(44, 0), 21, PURPLE)
		ui.text("玩法说明", link + Vector2(14, -1), 19, PURPLE, 0, INK, true)
	for i in 2:
		var chosen: bool = hex == (i == 1)
		var size := Vector2(249, 69)
		var p := target(ui, "mode:%d" % i, Vector2(x + (131 if i else -131), y + 61), size)
		ui.box(p, size, Color("efe7ff") if chosen else Color.WHITE, 19, 3, PURPLE if chosen else Color("e4d6f4"))
		Icon.icon(ui, "hex" if i else "bolt", p - Vector2(75, 0), 33, Color.WHITE)
		ui.text("海克斯乱斗" if i else "经典乱斗", p + Vector2(8, -1), 21, PURPLE if chosen else INK, 0, INK, true)
		if chosen:
			ui.draw_circle(p + Vector2(98, 0), 13, PURPLE, true, -1, true)
			Icon.icon(ui, "check", p + Vector2(98, 0), 17, Color.WHITE)
	var counts := [4, 6] if hex else range(2, Game.COUNT + 1)
	var step := 523. / counts.size()
	for i in counts.size():
		var n: int = counts[i]
		var size := Vector2(step - 12, 60)
		var p := target(ui, "count:%d" % n, Vector2(x + step * (i - (counts.size() - 1) * .5), y + 198), size)
		var chosen: bool = n == ui.root.player_count
		ui.box(p, size, PURPLE if chosen else Color("f2ebfc"), 17)
		ui.text("%d 人" % n if hex else str(n), p - Vector2(0, 1), 25, Color.WHITE if chosen else INK, 0, INK, true)


static func dialog(ui, title: String, size: Vector2, close_key := "back") -> void:
	ui.hits.clear()
	ui.draw_rect(Rect2(0, 0, 1440, 810), Color("29124380"))
	panel(ui, ui.C, size)
	var top: float = ui.C.y - size.y * .5
	ui.text(title, Vector2(720, top + 55), 34, INK, 0, INK, true)
	var close := target(ui, close_key, Vector2(720 + size.x * .5 - 47, top + 47), Vector2(52, 52))
	ui.draw_circle(close, 25, PALE, true, -1, true)
	Icon.icon(ui, "close", close, 26, PURPLE)


static func modes(ui) -> void:
	dialog(ui, "玩法说明", Vector2(694, 392))
	for i in 2:
		var p := Vector2(720, 368 + 118 * i)
		ui.box(p, Vector2(604, 104), Color("efe6fc"), 20)
		Icon.icon(ui, "hex" if i else "bolt", p - Vector2(257, 0), 42, Color.WHITE)
		ui.text("海克斯乱斗" if i else "经典乱斗", p + Vector2(-167 if i else -179, -22), 23, INK, 0, INK, true)
		var note := "共 3 回合，每回合选择海克斯，终局全员决胜" if i else "把对手打出场得 1 分，先得 %d 分获胜" % Game.LIMIT
		ui.fitted(note, p + Vector2(20, 18), 488, 21, SUB)

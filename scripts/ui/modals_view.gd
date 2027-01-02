extends RefCounted
## Title screen, identity badge, match results screen, and modal dialogs
## (solo setup, online/LAN rooms, connecting, settings, key bindings, help,
## pause, nickname, and kick confirmation).

const Game = preload("res://scripts/sim/match.gd")
const Visuals = preload("res://scripts/fighter/hero_visual_registry.gd")
const AugmentRegistry = preload("res://scripts/sim/augments/augment_registry.gd")
const AugmentCatalog = preload("res://scripts/sim/augments/catalog.gd")
const Room = preload("res://scripts/net/room.gd")
const LocalControls = preload("res://scripts/app/local_controls.gd")

const IslandSkin = preload("res://scripts/ui/island_skin.gd")
const INK := IslandSkin.INK
const BLUE := IslandSkin.BLUE
const PAPER := IslandSkin.PAPER
const LEMON := IslandSkin.LEMON
const AQUA := IslandSkin.AQUA
const SHADE := IslandSkin.SHADE
const SLOT_SHADOW := Color("080f30")
const TRACK_LEFT := 468.0
const TRACK_RIGHT := 972.0

var _title := preload("res://scripts/ui/title_view.gd").new()


func draw_title(ui) -> void:
	_title.draw(ui)


func draw_identity(ui) -> void:
	var root = ui.root
	var center := Vector2(1283, 55)
	var extent := Vector2(258, 58)
	ui.hits["nickname"] = Rect2(center - extent * 0.5, extent)
	ui.box(center + Vector2(0, 4), extent, SLOT_SHADOW, 26)
	ui.box(center, extent, INK, 26, 3, LEMON if ui.hovered == "nickname" else PAPER)
	var skin: int = ui.portrait_skin(root.me)
	ui.face(center - Vector2(97, 0), 19, skin, PAPER, 2)
	var label: String = root.nickname if root.nickname != "" else "设置昵称"
	ui.fitted(label, center + Vector2(4, -1), 157, 20, PAPER)
	ui.draw_set_transform(center + Vector2(100, 0), PI * 0.25)
	ui.box(Vector2(0, -3), Vector2(9, 18), LEMON, 2)
	ui.draw_line(Vector2(-5, -7), Vector2(5, -7), INK, 2)
	ui.draw_colored_polygon(PackedVector2Array([Vector2(-4, 8), Vector2(4, 8), Vector2(0, 13)]), LEMON)
	ui.draw_set_transform(Vector2.ZERO, 0)


func _nickname_modal(ui) -> void:
	var root = ui.root
	var first: bool = root.nickname.is_empty()
	ui.modal("", 398, 574)
	var badge := Vector2(720, 211)
	ui.face(badge, 48, ui.portrait_skin(root.me), INK, 6)
	for side in [-1, 1]:
		ui.star(badge + Vector2(side * 80, -4), 19, LEMON, -1.35, 4, 7)
		ui.star(badge + Vector2(side * 110, 18), 10, AQUA, -1.6, 4, 5)
	ui.text("取个昵称吧！" if first else "修改昵称", Vector2(720, 299), 41, INK, 0, INK, true)
	if not first:
		ui.round_button("back", Vector2(952, 263))
	var warning: bool = root.status != ""
	ui.room_note(root.status if warning else "最多 8 个字，好友在房间里能看到你的昵称", 459,
			Color("ba2547") if warning else Color("516c92"), 478)
	ui.button("random_nickname", Vector2(554, 537), Vector2(132, 60), "随机", PAPER, 23)
	ui.button("save_nickname", Vector2(796, 537), Vector2(286, 60), "进入游戏" if first else "保存昵称", LEMON, 26)


func _mode_switch(ui, y: float, x: float = 720.) -> void:
	var hex: bool = ui.root.game_mode == Game.Mode.HEXTECH
	ui.box(Vector2(x, y), Vector2(550, 62), Color("d8eeec"), 22)
	for m in 2:
		var is_hex := m == 1
		var chosen := hex == is_hex
		var key := "mode:%d" % m
		var center := Vector2(x + (136 if is_hex else -136), y)
		if chosen:
			ui.box(center, Vector2(268, 52), Color("513581") if is_hex else INK, 18)
			IslandSkin.check_mark(ui, center - Vector2(80, 0), 12.)
		else:
			ui.hits[key] = Rect2(center - Vector2(134, 26), Vector2(268, 52))
			if ui.hovered == key:
				ui.box(center, Vector2(268, 52), Color("b1e7df"), 18)
		var label := "海克斯乱斗" if is_hex else "经典乱斗"
		ui.text(label, center + Vector2(12 if chosen else 0, -1), 23, PAPER if chosen else BLUE, 0, INK, true)


func _player_count(ui, y: int, x: float = 720.) -> void:
	var root = ui.root
	var hex: bool = root.game_mode == Game.Mode.HEXTECH
	ui.box(Vector2(x, y), Vector2(550, 84), INK, 26)
	ui.text("游玩人数", Vector2(x - 204, y - 1), 23, PAPER, 0, INK, true)
	var counts := [4, 6] if hex else [2, 3, 4, 5, 6]
	var step := 380. / counts.size()
	for idx in counts.size():
		var n: int = counts[idx]
		var key := "count:%d" % n
		var at := Vector2(x - 134 + (idx + .5) * step, y)
		var btn_w := step - 14.
		ui.hits[key] = Rect2(at - Vector2(btn_w * .5 + 4, 34), Vector2(btn_w + 8, 68))
		var chosen: bool = n == root.player_count
		var hot: bool = key == ui.hovered
		at.y += 2 if ui.pressed == key else (-3 if hot else 0)
		ui.box(at + Vector2(0, 4), Vector2(btn_w, 56), Color("dc892a") if chosen else Color("091e35"), 17)
		ui.box(at, Vector2(btn_w, 56), LEMON if chosen else Color("315d7a"), 17, 3 if hot else 0, PAPER)
		ui.text("%d 人" % n if hex else str(n), at - Vector2(0, 1), 25 if hex else 29, INK if chosen else PAPER, 0, INK, true)


func _solo_menu(ui) -> void:
	var hex: bool = ui.root.game_mode == Game.Mode.HEXTECH
	ui.modal("单人乱斗", 518, 698, 56)
	ui.round_button("back", Vector2(1007, 202))
	_mode_switch(ui, 278)
	var sub := "共 3 回合，每回合选择海克斯，终局全员决胜" if hex else "把对手打出场得 1 分，先得 %d 分获胜" % Game.LIMIT
	ui.fitted(sub, Vector2(720, 344), 560, 21, Color("5a349e") if hex else BLUE)
	_player_count(ui, 424)
	var detail := "你将与 %d 位电脑对手同场乱斗" % (ui.root.player_count - 1)
	ui.text(detail, Vector2(720, 497), 20, BLUE)
	ui.button("select", Vector2(720, 560), Vector2(388, 70), "选择英雄", LEMON, 29, "play")
	ui.text("上下切换模式    ·    左右调整人数    ·    回车继续", Vector2(720, 628), 17, Color("47647c"))


func _sensitivity(ui, y: float) -> void:
	var value: float = ui.root.sensitivity
	var x := lerpf(TRACK_LEFT, TRACK_RIGHT, clampf((value - .2) / 2.8, 0, 1))
	var active: bool = ui.pressed == "slider"
	var at := Vector2(x, y)
	ui.box(Vector2(720, y - 18), Vector2(600, 130), Color("e6f3ff"), 24)
	var mouse := Vector2(475, y - 48)
	ui.box(mouse, Vector2(26, 35), PAPER, 13, 3)
	ui.draw_line(mouse - Vector2(0, 16), mouse + Vector2(0, 1), INK, 2.5, true)
	ui.draw_line(mouse - Vector2(11, 0), mouse + Vector2(11, 0), INK, 2.5, true)
	ui.box(mouse - Vector2(0, 6), Vector2(6, 11), INK, 3)
	ui.text("鼠标灵敏度", Vector2(568, y - 48), 24, INK, 0, INK, true)
	ui.box(Vector2(720, y - 48), Vector2(116, 42), INK, 16)
	ui.text("%.2f×" % value, Vector2(720, y - 49), 24, LEMON, 0, INK, true)
	ui.button("reset_sensitivity", Vector2(916, y - 51), Vector2(137, 42), "恢复默认", PAPER, 18)
	ui.hits["slider"] = Rect2(TRACK_LEFT - 19, y - 20, TRACK_RIGHT - TRACK_LEFT + 38, 46)
	ui.draw_line(Vector2(TRACK_LEFT, y), Vector2(TRACK_RIGHT, y), INK, 17, true)
	ui.draw_line(Vector2(TRACK_LEFT, y), Vector2(TRACK_RIGHT, y), Color("b4ccdf"), 10, true)
	if x > TRACK_LEFT:
		ui.draw_line(Vector2(TRACK_LEFT, y), at, AQUA, 10, true)
	for edge in [TRACK_LEFT, TRACK_RIGHT]:
		ui.draw_circle(Vector2(edge, y), 8.5, INK, true, -1, true)
		ui.draw_circle(Vector2(edge, y), 5, AQUA if edge == TRACK_LEFT else Color("b4ccdf"), true, -1, true)
	var normal := lerpf(TRACK_LEFT, TRACK_RIGHT, .8 / 2.8)
	ui.draw_line(Vector2(normal, y - 7), Vector2(normal, y + 7), INK, 3, true)
	var r := 18 if active or ui.hovered == "slider" else 16
	ui.draw_circle(at + Vector2(0, 3), r, SHADE, true, -1, true)
	ui.draw_circle(at, r, INK, true, -1, true)
	ui.draw_circle(at, r - 4, LEMON if active else PAPER, true, -1, true)
	ui.draw_circle(at, 5, INK if active else BLUE, true, -1, true)
	ui.text("0.20×", Vector2(TRACK_LEFT + 8, y + 28), 15, Color("526f94"))
	ui.text("1.00×", Vector2(normal, y + 28), 15, Color("526f94"))
	ui.text("3.00×", Vector2(TRACK_RIGHT - 8, y + 28), 15, Color("526f94"))


func _mode_row(ui, y: float, action: String, current: int, names: Array, hint: String, warning: String = "") -> void:
	var width := 594. / names.size()
	ui.box(Vector2(720, y), Vector2(600, 48), Color("e1effd"), 20)
	for i in names.size():
		var center := Vector2(423 + width * (i + .5), y)
		var key := "%s:%d" % [action, i]
		var selected := current == i
		var size := Vector2(width - 4, 40)
		if selected:
			ui.box(center, size, INK, 16)
		else:
			ui.hits[key] = Rect2(center - Vector2(width * .5, 23), Vector2(width, 46))
			if ui.hovered == key:
				ui.box(center, size, Color("cde6ff"), 16)
		ui.fitted(names[i], center - Vector2(0, 1), width - 24, 20, PAPER if selected else BLUE, 0, true)
	ui.fitted(warning if warning != "" else hint, Vector2(720, y + 39), 592, 18,
			Color("ba2547") if warning != "" else Color("435e88"))


func _grab_hint(controls: LocalControls) -> String:
	match controls.grab_mode:
		LocalControls.GrabMode.MANUAL:
			return "下落时按住 %s 抓边，抓住后可以松开按键" % controls.primary("grab_edge")
		LocalControls.GrabMode.OFF:
			return "抓边已关闭，贴墙下落时仍可向外 + %s 蹬墙" % controls.primary("jump")
	return "下落时朝墙或岛内移动，自动抓住边缘"


func _ledge_hint(controls: LocalControls) -> String:
	if controls.grab_mode == LocalControls.GrabMode.OFF:
		return "可先选好操作方式，开启抓边后生效"
	if controls.ledge_mode == LocalControls.LedgeMode.SEPARATE:
		return "已按住 %s 时先松开再按  ·  %s / %s + %s 斜蹬  ·  按住 %s 松手" % [
			controls.primary("forward"), controls.primary("left"), controls.primary("right"),
			controls.primary("jump"), controls.primary("backward")]
	return "抓住后，按住远离墙面的方向即可松手"


func _wall_options(ui, y: float) -> void:
	var controls: LocalControls = ui.root.controls
	var jump := controls.primary("jump")
	_mode_row(ui, y, "grab_mode", controls.grab_mode,
			["朝墙抓边", "手动抓边", "关闭抓边"], _grab_hint(controls), ui.root.status)
	var names := ["%s 翻越 · 向外 + %s 蹬墙" % [jump, jump],
			"%s 翻越 · %s 蹬墙" % [controls.primary("forward"), jump]]
	_mode_row(ui, y + 84, "ledge_mode", controls.ledge_mode, names, _ledge_hint(controls))


func _bindings_menu(ui) -> void:
	var root = ui.root
	var controls: LocalControls = root.controls
	ui.modal("键位设置", 674, 1160, 44)
	var actions := LocalControls.TITLES.keys()
	var rows := ceili(actions.size() / 2.0)
	for side in 2:
		var shift := 579 * side
		ui.box(Vector2(431 + shift, 386), Vector2(542, 456), Color("e6f2ff"), 24)
		for row in mini(rows, actions.size() - side * rows):
			var action: String = actions[side * rows + row]
			var y := 158 + roundi((row + .5) * 456. / rows)
			ui.text(LocalControls.TITLES[action], Vector2(249 + shift, y), 20, INK)
			for slot in 3:
				var code: int = controls.slots[action][slot]
				var key := "bind:%s:%d" % [action, slot]
				var p := Vector2(382 + shift + 111 * slot, y)
				var extent := Vector2(100, 37)
				ui.hits[key] = Rect2(p - extent * .5, extent)
				var hot: bool = ui.hovered == key
				var tint := PAPER if code else Color("d9eafc")
				var stroke := BLUE if hot else Color("b3d1ef")
				if ui.pressed == key:
					p.y += 2
				ui.box(p, extent, LEMON if hot else tint, 12, 2, stroke)
				ui.text(LocalControls.label(code), p - Vector2(0, 1), 19 if code else 22, INK if hot or code else Color("7299be"), 0, INK, true)
	var tip := "点击按键修改，点 + 添加备用键。仅保存在本机，联机时只影响自己。"
	ui.fitted(root.status if root.status != "" else tip, Vector2(720, 642), 1050, 20, BLUE)
	ui.button("reset_bindings", Vector2(533, 698), Vector2(300, 55), "恢复默认键位", PAPER, 23)
	ui.button("back", Vector2(898, 698), Vector2(300, 55), "完成", LEMON, 23)
	if root.popup == "bindings":
		return
	if root.popup == "reset_bindings":
		ui.modal("恢复默认键位？", 312, 600, 63)
		ui.text("这会清除本机的自定义键位，保留昵称与灵敏度。", Vector2(720, 391), 20, INK)
		ui.button("back", Vector2(604, 481), Vector2(191, 59), "取消", PAPER, 24)
		ui.button("confirm_reset", Vector2(836, 481), Vector2(191, 59), "恢复默认", LEMON, 24)
		return
	var action: String = root.binding_action
	var old: int = controls.slots[action][root.binding_slot]
	if root.popup == "swap_binding":
		var target: String = controls.owner(root.binding_candidate)
		var incoming := LocalControls.label(root.binding_candidate)
		ui.modal("这个键已被使用", 350, 660, 60)
		ui.text("「%s」已绑定到「%s」" % [incoming, LocalControls.TITLES[target]], Vector2(720, 354), 22)
		var change := "改为「%s」，原动作移除这个备用键" % LocalControls.TITLES[action]
		if old != 0:
			change = "与「%s」的「%s」交换？" % [LocalControls.TITLES[action], LocalControls.label(old)]
		ui.fitted(change, Vector2(720, 408), 600, 22, BLUE)
		ui.button("back", Vector2(604, 504), Vector2(191, 59), "取消", PAPER, 24)
		ui.button("confirm_swap", Vector2(836, 504), Vector2(191, 59), "交换" if old else "移到这里", LEMON, 24)
	else:
		ui.modal("设置「%s」" % LocalControls.TITLES[action], 360, 664, 61)
		ui.text("现在按下键盘按键，或点击鼠标按键", Vector2(720, 352), 24)
		var hint := "按 Esc 取消，按退格键清除当前键位"
		ui.fitted(root.status if root.status != "" else hint, Vector2(720, 416), 600, 21, Color("bd3150") if root.status != "" else BLUE)
		if old != 0:
			ui.button("clear_binding", Vector2(604, 504), Vector2(191, 59), "清除", PAPER, 24)
		ui.button("back", Vector2(836 if old else 720, 504), Vector2(191, 59), "取消", PAPER, 24)


func _guide_column(ui, x: float, title: String, rows: Array, color: Color) -> void:
	ui.box(Vector2(x, 344), Vector2(549, 348), color, 23)
	ui.text(title, Vector2(x, 199), 23, INK, 0, INK, true)
	for i in rows.size():
		var entry: Array = rows[i]
		var key: String = entry[0]
		var y := 251 + i * 57
		var cap := Vector2(x - 183, y)
		ui.box(cap + Vector2(0, 3), Vector2(151, 38), Color("adcac9"), 12)
		ui.box(cap, Vector2(151, 38), PAPER, 12, 2, Color("99bfc3"))
		ui.fitted(key, cap, 141, 20, BLUE, 0, true)
		for line in range(1, entry.size()):
			var wording: String = entry[line]
			var size_px := 19 if line == 1 else 17
			var width := minf(345., -2. * ui.text_offset(wording, size_px).x)
			var line_y := y if entry.size() == 2 else (y - 11 if line == 1 else y + 12)
			ui.fitted(wording, Vector2(x - 89 + width * .5, line_y), 345, size_px, INK if line == 1 else Color("44617a"))


func _help(ui) -> void:
	var controls: LocalControls = ui.root.controls
	ui.modal("玩法与按键", 720, 1180, 48)
	ui.round_button("back", Vector2(1250, 99))
	ui.text("百分比越高，越容易被击飞。把对手打出场得 1 分，经典乱斗先得 %d 分获胜。" % Game.LIMIT, Vector2(720, 139), 21)
	var jump := controls.primary("jump")
	var climb := "%s 翻越，向外 + %s 蹬墙" % [jump, jump]
	var release := "按住向外松手"
	if controls.ledge_mode == LocalControls.LedgeMode.SEPARATE:
		climb = "松开再按 %s 翻越，%s 蹬墙" % [controls.primary("forward"), jump]
		release = "%s / %s + %s 斜蹬，按住 %s 松手" % [
			controls.primary("left"), controls.primary("right"), jump, controls.primary("backward")]
	var off := controls.grab_mode == LocalControls.GrabMode.OFF
	var movement := [
		[ui.movement_keys(), "按视角移动，%s 可二段跳" % jump, "小地图蓝圈是弹跳垫"],
		["鼠标 / " + controls.primary("focus"), "鼠标控制朝向，%s 转向对手" % controls.primary("focus"),
				"%s 和 %s 调远近" % [controls.primary("zoom_in"), controls.primary("zoom_out")]],
		["抓边", _grab_hint(controls)],
		["抓边设置", "可在选项或暂停菜单中开启抓边"] if off else ["抓住后", climb, release],
		["向外 + " + jump, "未抓边时贴墙下落也可蹬墙", "落地前最多蹬墙一次"],
	]
	var attack := [
		[controls.labels("punch"), "点按出拳，长按蓄力", "圆圈标出下一拳会打到的对手或炸弹"],
		[controls.labels("dash"), "冲刺保留蓄力", "途中松开出拳键，朝准星打出冲拳"],
		[controls.labels("throw"), "近身抓投", "面向冰块按一次举起，再按一次投出"],
		[controls.labels("dive"), "空中下砸", "起跳越高，落地冲击越强"],
		[controls.labels("skill"), "按住查看范围，松开释放", "小恶魔首次按下隐身，再按住预览冲刺"],
	]
	_guide_column(ui, 436, "移动与视角", movement, Color("dcf3ed"))
	_guide_column(ui, 1004, "攻击与技能", attack, Color("ffedcd"))
	ui.box(Vector2(720, 553), Vector2(1116, 46), INK, 18)
	ui.fitted("碰到道具自动拾取  ·  %s 投掷炸弹  ·  其他道具拾取即用" % controls.primary("use"), Vector2(720, 552), 1040, 21, PAPER, 0, true)
	var items := [
		[Game.BOMB, "炸弹", "5 秒后爆炸，能炸伤自己"],
		[Game.BOLT, "闪电", "下一击麻痹 %.1f 秒" % Game.PARALYSIS_TIME],
		[Game.HEART, "红心", "累积伤害 −45%"],
		[Game.HAMMER, "重锤", "%d 秒内扩大攻击范围并增伤" % Game.HAMMER_TIME],
	]
	for i in items.size():
		var p := Vector2(300 + i * 280, 623)
		ui.map_item(p - Vector2(31, 14), items[i][0], 2.)
		ui.text(items[i][1], p + Vector2(13, -14), 21, INK, 0, INK, true)
		ui.text(items[i][2], p + Vector2(0, 17), 18, INK)
	ui.text("大笑将对手震到墙上可晕眩 1 秒。暴脾气的重拳让对手流血，受到双倍伤害。", Vector2(720, 686), 19, BLUE)
	var shortcuts := "主页点全屏可加强快捷键保护   ·   Esc 释放鼠标" if ui.is_web else "F11 全屏   ·   M 音效   ·   Esc 调整灵敏度和键位"
	ui.fitted("按住 Tab 看排行   ·   F3 调试范围   ·   " + shortcuts, Vector2(720, 727), 1100, 18, Color("536789"))


func _network_tab(ui, key: String, x: float, title: String, y: float = 338.0) -> void:
	var selected: bool = ui.root.popup == key
	var center := Vector2(x, y)
	var tone := PAPER if selected else BLUE
	if selected:
		ui.box(center, Vector2(270, 48), INK, 18)
	else:
		ui.hits[key] = Rect2(center - Vector2(135, 24), Vector2(270, 48))
		if ui.hovered == key:
			ui.box(center, Vector2(270, 48), Color("cde6ff"), 18)
	var icon := center - Vector2(47, 0)
	if key == "online":
		ui.draw_circle(icon, 13, tone, false, 2.5, true)
		ui.draw_set_transform(icon, 0, Vector2(.42, 1))
		ui.draw_circle(Vector2.ZERO, 13, tone, false, 4, true)
		ui.draw_set_transform(Vector2.ZERO, 0)
		ui.draw_line(icon - Vector2(12, 0), icon + Vector2(12, 0), tone, 2.2, true)
	else:
		for p in [Vector2(0, -9), Vector2(-10, 9), Vector2(10, 9)]:
			ui.draw_line(icon + p, icon + Vector2(p.x, 0), tone, 2.5, true)
			ui.box(icon + p, Vector2(11, 9), tone, 3)
		ui.draw_line(icon - Vector2(11, 0), icon + Vector2(11, 0), tone, 2.5, true)
	ui.text(title, center + Vector2(18, -1), 22, tone, 0, INK, true)


func _network_menu(ui) -> void:
	var root = ui.root
	var online: bool = ui.is_web or root.popup == "online"
	var hex: bool = root.game_mode == Game.Mode.HEXTECH
	var shift: float = ui.WEB_FORM_SHIFT if ui.is_web else 0.
	var join_x: float = ui.JOIN_CENTER.x
	var host_x := 481.
	ui.modal("好友联机", 556 - 2 * shift, 1116, 53)
	ui.round_button("back", Vector2(1218, 181 + shift))
	if not ui.is_web:
		ui.box(Vector2(720, 261), Vector2(554, 58), Color("d8eeec"), 22)
		_network_tab(ui, "online", 584, "房间号", 261.)
		_network_tab(ui, "lan", 856, "局域网", 261.)
	# Creating configures the next game. Joining only needs a code or an IP.
	ui.draw_line(Vector2(793, 324 - shift), Vector2(793, 592 - shift), Color("bfdfda"), 3.)
	_mode_switch(ui, 352 - shift, host_x)
	_player_count(ui, 457 - shift, host_x)
	ui.button("online_host" if online else "host", Vector2(host_x, 561 - shift), Vector2(550, 69),
			"创建海克斯房间" if hex else "创建房间", LEMON, 27, "room")
	ui.text("空位由电脑补齐", Vector2(host_x, 632 - shift), 19, BLUE)
	for i in 3:
		ui.face(Vector2(join_x + (i - 1) * 53, 348 - shift), 29., [1, 0, 5][i], PAPER, 3.)
	var hint := "输入好友发来的房间号" if online else "输入同一局域网的房主 IP"
	ui.text(hint, Vector2(join_x, 403 - shift), 22, INK)
	ui.button("online_join" if online else "join", Vector2(join_x, 561 - shift), Vector2(ui.JOIN_WIDTH, 69), "加入房间", AQUA, 27)
	ui.text("模式和人数由房主设置", Vector2(join_x, 632 - shift), 19, BLUE)
	if root.status != "":
		ui.box(Vector2(720, 632 - shift), Vector2(1052, 48), Color("ffe1d9"), 16)
		ui.room_note(root.status, 632 - shift, Color("a32a38"), 1000.)


func _connecting(ui) -> void:
	var root = ui.root
	ui.modal("正在连接房间", 340, 622, 66)
	var track := Vector2(720, 366)
	ui.box(track, Vector2(338, 14), Color("deecfa"), 7)
	var x := sin(root.t * 3.8) * 129.
	ui.box(track + Vector2(x, 0), Vector2(80, 14), BLUE, 7)
	ui.star(track + Vector2(x, 0), 15, LEMON, root.t * 3.6, 5, 4)
	ui.room_note(root.status if root.status != "" else "请稍候…", 418, BLUE, 538)
	ui.button("cancel", Vector2(720, 493), Vector2(266, 63), "取消", PAPER, 24)


func _confirm_kick(ui) -> void:
	var root = ui.root
	var slot: int = root.kick_slot
	ui.modal("踢出玩家？", 384, 552, 62)
	var skin: int = ui.portrait_skin(slot)
	ui.box(Vector2(720, 370), Vector2(420, 104), Color("e6f3ff"), 23)
	ui.face(Vector2(573, 370), 36, skin, INK, 3.)
	ui.fitted(root.player_name(slot), Vector2(756, 351), 296, 27, INK, 0, true)
	ui.text("%d 号位  ·  %s" % [slot + 1, Visuals.hero_name(skin)], Vector2(756, 391), 19, BLUE)
	ui.text("踢出后，对方仍可重新加入房间。", Vector2(720, 456), 19, Color("526d8c"))
	ui.button("back", Vector2(608, 527), Vector2(192, 62), "取消", PAPER, 25)
	ui.button("confirm_kick", Vector2(832, 527), Vector2(192, 62), "确认踢出", Color("ff8793"), 25)


func _results_modal(ui, hud_view) -> void:
	var root = ui.root
	var game: Game = root.game
	var champ := game.winner
	var hex: bool = root.room.is_hextech()
	if hex:
		AugmentCatalog.ensure_registered()
	ui.modal("你赢了！" if champ == root.me else root.player_name(champ) + " 获胜！", 686, 780)
	if hex:
		ui.text("海克斯乱斗 · 终局战绩", Vector2(720, 166), 19, Color("5a349e"), 0, INK, true)
	var sorted := game.ranking()
	for i in sorted.size():
		var f: Game.Fighter = sorted[i]
		var y := (222 if hex else 212) + (Game.COUNT - sorted.size()) * 32 + i * 64
		ui.box(Vector2(720, y), Vector2(688, 58), LEMON if f.id == root.me else Color("eaf3fd"), 15)
		ui.text(str(i + 1), Vector2(414, y), 24)
		ui.face(Vector2(474, y), 21, f.skin, INK, 2)
		if hex and not f.augments.picked.is_empty():
			ui.fitted(root.player_name(f.id) + (" · 你" if f.id == root.me else ""), Vector2(616, y - 11), 220, 19, INK, 0, f.id == root.me)
			var titles := PackedStringArray()
			for aug_id in f.augments.picked:
				var def := AugmentRegistry.get_def(aug_id)
				if def != null:
					titles.append(def.title)
			ui.fitted(" · ".join(titles), Vector2(636, y + 14), 270, 15, Color("4d3186"))
		else:
			ui.fitted(root.player_name(f.id) + (" · 你" if f.id == root.me else ""), Vector2(636, y), 232, 21, INK)
		ui.text(str(f.damage) + "% 伤害", Vector2(868, y), 18, Color("435c76"))
		ui.star(Vector2(972, y), 15, Color("ffac21"), -1.5, 5, 2)
		ui.text(str(f.score), Vector2(1018, y), 24)
	ui.button("home", Vector2(113, 47), Vector2(158, 52), "返回主页", PAPER, 21)
	hud_view.draw_round_actions(ui, 651)
	var hint := "倒计时结束后自动继续下一局"
	if root.room.mode != Room.SINGLE:
		hint = "换角需超过半数同意   ·   至少 %d 票   ·   平票继续下一局" % (floori(root.room.voter_count() * .5) + 1)
	ui.text(hint, Vector2(720, 719), 17, Color("537193"))


func draw_overlay(ui, lobby_view, hud_view) -> void:
	var root = ui.root
	var host: bool = root.room.mode == Room.HOST
	var guest: bool = root.room.mode == Room.GUEST
	if root.page in ["select", "lobby"]:
		lobby_view.draw_lobby(ui, root.room.can_start())
	if root.page == "over":
		_results_modal(ui, hud_view)
	match root.popup:
		"kick":
			_confirm_kick(ui)
		"leave_room":
			var disband: bool = host and not root.room.online
			ui.modal("解散房间？" if disband else "退出房间？", 316, 606, 64)
			var note := "解散后，其他玩家也会退出房间" if disband else "退出后将返回主页"
			ui.text(note, Vector2(720, 392), 22, INK)
			ui.button("back", Vector2(600, 479), Vector2(202, 60), "取消", PAPER, 24)
			ui.button("home", Vector2(840, 479), Vector2(202, 60), "解散房间" if disband else "退出房间", Color("ff9f8d"), 24)
		"nickname":
			_nickname_modal(ui)
		"solo":
			_solo_menu(ui)
		"help":
			_help(ui)
		"settings":
			ui.modal("选项", 628, 688, 42)
			_wall_options(ui, 195)
			_sensitivity(ui, 425)
			ui.button("bindings", Vector2(620, 539), Vector2(242, 64), "键位设置", AQUA, 25)
			ui.button("back", Vector2(861, 539), Vector2(202, 64), "完成", LEMON, 25)
			var tip := "未抓边时，贴墙下落可向外 + %s 蹬墙跳" % root.controls.primary("jump")
			if root.controls.grab_mode == LocalControls.GrabMode.OFF:
				tip = "可在键位设置中修改前进、跳跃和手动抓边的按键"
			ui.fitted(tip, Vector2(720, 628), 590, 20, BLUE, 0, true)
			ui.text("落地前最多蹬墙一次，抓边时间累计不超过 %d 秒" % Game.HANG_LIMIT, Vector2(720, 666), 18, Color("435e88"))
		"bindings", "capture", "swap_binding", "reset_bindings":
			_bindings_menu(ui)
		"online", "lan":
			_network_menu(ui)
		"connecting":
			_connecting(ui)
		"pause":
			var show_code: bool = (host or guest) and root.room.online and root.room.code != ""
			ui.modal("对战仍在继续" if host or guest else "暂停", 744, 688, 48)
			_sensitivity(ui, 263)
			ui.button("back", Vector2(720, 360), Vector2(354, 68), "点击继续战斗" if ui.is_web else "继续战斗", LEMON, 28)
			var exit_label := "退出房间" if root.room.online else ("解散房间" if host else "返回主页")
			ui.button("leave_room" if host or guest else "home", Vector2(720, 450), Vector2(354, 66), exit_label, PAPER, 25)
			ui.round_button("mute", Vector2(462, 543))
			ui.round_button("screen", Vector2(978, 543))
			ui.button("help", Vector2(620, 543), Vector2(185, 56), "玩法与按键", AQUA, 21)
			ui.button("bindings", Vector2(820, 543), Vector2(185, 56), "键位设置", PAPER, 21)
			_wall_options(ui, 613)
			if show_code:
				ui.box(Vector2(720, 139), Vector2(306, 44), INK, 19)
				ui.text("房间号", Vector2(654, 138), 21, AQUA)
				ui.text(root.room.code, Vector2(770, 137), 28, LEMON, 0, INK, true)
			elif ui.is_web:
				ui.text("点击继续战斗后，鼠标将重新控制视角", Vector2(720, 139), 18, Color("536789"))
			else:
				for i in 3:
					ui.text(["M  音效", "Esc  继续", "F11  全屏"][i], Vector2(521 + 199 * i, 139), 18, Color("536789"))

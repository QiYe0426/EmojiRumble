extends RefCounted
## Title screen, match results screen, and modal dialogs
## (online/LAN rooms, connecting, settings, key bindings, help,
## pause, nickname, and kick confirmation).

const Game = preload("res://scripts/sim/match.gd")
const Visuals = preload("res://scripts/fighter/hero_visual_registry.gd")
const AugmentRegistry = preload("res://scripts/sim/augments/augment_registry.gd")
const AugmentCatalog = preload("res://scripts/sim/augments/catalog.gd")
const Room = preload("res://scripts/net/room.gd")
const LocalControls = preload("res://scripts/app/local_controls.gd")

const Menu = preload("res://scripts/ui/menu_view.gd")
const OnlineView = preload("res://scripts/ui/online_view.gd")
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
	if ui.root.online_menu:
		OnlineView.draw(ui)
	else:
		_title.draw(ui)


func _nickname_modal(ui) -> void:
	Menu.dialog(ui, "修改昵称", Vector2(574, 382))
	ui.room_note(ui.root.status if ui.root.status != "" else "最多 8 个字，好友在房间里能看到你的昵称", 457,
			Color("ba2547") if ui.root.status != "" else Menu.SUB, 482)
	Menu.action(ui, "random_nickname", Vector2(554, 527), Vector2(132, 60), "随机", "", true, false)
	Menu.action(ui, "save_nickname", Vector2(796, 527), Vector2(286, 60), "保存昵称")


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
		[controls.labels("skill"), "按住查看范围，松开释放"],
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
	var shortcuts := "设置中可切换全屏   ·   Esc 释放鼠标" if ui.is_web else "F11 全屏   ·   M 音效   ·   Esc 调整灵敏度和键位"
	ui.fitted("按住 Tab 看排行   ·   F3 调试范围   ·   " + shortcuts, Vector2(720, 727), 1100, 18, Color("536789"))


func _lan(ui) -> void:
	Menu.dialog(ui, "局域网联机", Vector2(1136, 550))
	ui.draw_line(Vector2(766, 246), Vector2(766, 607), Color("e8d8f5"), 2)
	Menu.setup(ui, 461, 276)
	Menu.action(ui, "host", Vector2(461, 577), Vector2(511, 70), "创建房间", "plus")
	for i in 3:
		ui.face(Vector2(ui.JOIN_CENTER.x + (i - 1) * 74, 307), 36., [1, 0, 5][i], Menu.PALE, 4.)
	ui.text("输入同一局域网的房主 IP", Vector2(ui.JOIN_CENTER.x, 391), 22, Menu.INK)
	Menu.action(ui, "join", Vector2(ui.JOIN_CENTER.x, 577), Vector2(ui.JOIN_WIDTH, 70), "加入房间", "arrow")
	if ui.root.status != "":
		ui.room_note(ui.root.status, 643, Color("a32a38"), 1000.)


func _connecting(ui) -> void:
	Menu.dialog(ui, "正在连接房间", Vector2(622, 340), "cancel_connection")
	var track := Vector2(720, 366)
	ui.box(track, Vector2(338, 14), Menu.PALE, 7)
	var x := sin(ui.root.t * 3.8) * 129.
	ui.box(track + Vector2(x, 0), Vector2(80, 14), Menu.PURPLE, 7)
	ui.room_note(ui.root.status if ui.root.status != "" else "请稍候…", 418, Menu.SUB, 538)
	Menu.action(ui, "cancel", Vector2(720, 493), Vector2(266, 63), "取消")


func _confirm_kick(ui) -> void:
	var root = ui.root
	var slot: int = root.kick_slot
	Menu.dialog(ui, "踢出玩家？", Vector2(552, 384), "dismiss")
	var skin: int = ui.portrait_skin(slot)
	ui.box(Vector2(720, 370), Vector2(420, 104), Menu.PALE, 23)
	ui.face(Vector2(573, 370), 36, skin, Color.WHITE, 4.)
	ui.fitted(root.player_name(slot), Vector2(756, 351), 296, 27, Menu.INK, 0, true)
	ui.text("%d 号位  ·  %s" % [slot + 1, Visuals.hero_name(skin)], Vector2(756, 391), 19, Menu.SUB)
	ui.text("踢出后，对方仍可重新加入房间。", Vector2(720, 456), 19, Menu.SUB)
	Menu.action(ui, "back", Vector2(608, 527), Vector2(192, 62), "取消", "", true, false)
	Menu.action(ui, "confirm_kick", Vector2(832, 527), Vector2(192, 62), "确认踢出")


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
			Menu.dialog(ui, "解散房间？" if disband else "退出房间？", Vector2(606, 316), "dismiss")
			var note := "解散后，其他玩家也会退出房间" if disband else "退出后将返回主页"
			ui.text(note, Vector2(720, 394), 22, Menu.SUB)
			Menu.action(ui, "back", Vector2(600, 479), Vector2(202, 60), "取消", "", true, false)
			Menu.action(ui, "home", Vector2(840, 479), Vector2(202, 60), "解散房间" if disband else "退出房间")
		"nickname":
			_nickname_modal(ui)
		"modes":
			Menu.modes(ui)
		"roster", "invite", "skill_info":
			lobby_view.draw_popup(ui)
		"help":
			_help(ui)
		"settings":
			ui.modal("选项", 628, 688, 42)
			ui.round_button("screen", Vector2(993, 134))
			ui.round_button("help", Vector2(447, 134))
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
		"lan":
			_lan(ui)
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

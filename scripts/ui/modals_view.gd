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
const WEB_FORM_SHIFT := 32.0


func _logo(ui) -> void:
	ui.draw_set_transform(Vector2(332, 240 + sin(ui.root.t * 2.6) * 3.0), -0.082)
	ui.star(Vector2(-197, 42), 32, LEMON, -1.9, 4, 9)
	ui.star(Vector2(204, 49), 26, Color("ff7972"), -1.2, 5, 8)
	ui.star(Vector2(178, 96), 15, PAPER, -1.2, 4, 6)
	for line in 2:
		var s := "疯狂 emoji" if line == 0 else "乱斗"
		var p := Vector2(0, -78) if line == 0 else Vector2(0, 54)
		var sz := 94 if line == 0 else 144
		ui.text(s, p + Vector2(0, 10), sz, INK, 27, INK, true)
		ui.text(s, p + Vector2(0, 7), sz, BLUE if line == 0 else Color("ff873a"), 10, INK, true)
		ui.text(s, p, sz, PAPER if line == 0 else LEMON, 6, INK, true)
	ui.draw_set_transform(Vector2.ZERO, 0)


func draw_title(ui) -> void:
	_logo(ui)
	ui.button("solo", Vector2(335, 480), Vector2(400, 90), "单人乱斗", LEMON, 38, "play")
	ui.button("online", Vector2(335, 598), Vector2(400, 84), "好友联机", PAPER, 32, "room")
	ui.button("settings", Vector2(781, 55), Vector2(180, 57), "选项", PAPER, 23, "sensitivity")
	ui.round_button("help", Vector2(948, 55))
	ui.round_button("mute", Vector2(1022, 55))
	ui.round_button("screen", Vector2(1096, 55))


func draw_identity(ui) -> void:
	var root = ui.root
	var editable: bool = root.page in ["home", "select", "lobby"] and root.popup == ""
	var binding_form: bool = root.popup in ["bindings", "capture", "swap_binding", "reset_bindings"]
	var compact: bool = binding_form or root.page in ["game", "over"]
	var center := Vector2(1283, 33 if binding_form else (39 if compact else 55))
	var extent := Vector2(258, 47 if compact else 58)
	if editable:
		ui.hits["nickname"] = Rect2(center - extent * 0.5, extent)
	ui.box(center + Vector2(0, 4), extent, SLOT_SHADOW, 26)
	var hot: bool = editable and ui.hovered == "nickname"
	ui.box(center, extent, INK, 26, 3, LEMON if hot else PAPER)
	var skin: int = ui.portrait_skin(root.me)
	ui.face(center - Vector2(102 if compact else 97, 0), 16 if compact else 19, skin, PAPER, 2)
	var label: String = root.nickname if root.nickname != "" else "设置昵称"
	ui.fitted(label, center + Vector2(4 if editable else 20, -1), 157 if editable else 184, 20, PAPER)
	if editable:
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
	ui.face(badge, 48, 0, INK, 6)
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


func _mode_switch(ui, y: float) -> void:
	var root = ui.root
	var hex: bool = root.game_mode == Game.Mode.HEXTECH
	ui.box(Vector2(720, y), Vector2(550, 58), Color("e1effd"), 22)
	for m in 2:
		var is_hex := m == 1
		var chosen := hex == is_hex
		var key := "mode:%d" % m
		var center := Vector2(584 if m == 0 else 856, y)
		if chosen:
			ui.box(center, Vector2(268, 48), Color("4f2d8c") if is_hex else INK, 18, 2 if is_hex else 0, LEMON)
		else:
			ui.hits[key] = Rect2(center - Vector2(134, 24), Vector2(268, 48))
			if ui.hovered == key:
				ui.box(center, Vector2(268, 48), Color("cde6ff"), 18)
		var label := "海克斯乱斗" if is_hex else "经典乱斗"
		var tone := LEMON if chosen and is_hex else (PAPER if chosen else BLUE)
		if is_hex:
			ui.star(center - Vector2(74, 0), 10, tone, -PI * 0.5, 4)
		ui.text(label, center + Vector2(8 if is_hex else 0, -1), 22, tone, 0, INK, true)


func _player_count(ui, y: int) -> void:
	var root = ui.root
	var hex: bool = root.game_mode == Game.Mode.HEXTECH
	ui.box(Vector2(720, y), Vector2(550, 84), INK, 26)
	ui.text("游玩人数", Vector2(516, y - 1), 23, PAPER, 0, INK, true)
	var counts: PackedInt32Array = PackedInt32Array([4, 6]) if hex else PackedInt32Array([2, 3, 4, 5, 6])
	for idx in counts.size():
		var n := counts[idx]
		var key := "count:%d" % n
		var at := Vector2(692 + idx * 144, y) if hex else Vector2(624 + idx * 76, y)
		var btn_w := 118.0 if hex else 62.0
		ui.hits[key] = Rect2(at - Vector2(btn_w * 0.5 + 4, 34), Vector2(btn_w + 8, 68))
		var chosen: bool = n == root.player_count
		var hot: bool = key == ui.hovered
		at.y += 2 if ui.pressed == key else (-3 if hot else 0)
		ui.box(at + Vector2(0, 4), Vector2(btn_w, 56), Color("09183a"), 17)
		ui.box(at, Vector2(btn_w, 56), LEMON if chosen else Color("31557e"), 17, 2 if hot or chosen else 0, PAPER if hot else Color("ffbd22"))
		ui.text("%d 人" % n if hex else str(n), at - Vector2(0, 1), 27 if hex else 30, INK if chosen else PAPER, 0, INK, true)


func _solo_menu(ui) -> void:
	var hex: bool = ui.root.game_mode == Game.Mode.HEXTECH
	ui.modal("单人乱斗", 476, 698, 56)
	ui.round_button("back", Vector2(1007, 224))
	_mode_switch(ui, 294)
	var sub := "3 回合海克斯乱斗 · 前两回合分场混战，终局全员决胜" if hex else "你将与 %d 位电脑对手同场乱斗" % (ui.root.player_count - 1)
	ui.fitted(sub, Vector2(720, 354), 560, 20, Color("5a349e") if hex else BLUE)
	_player_count(ui, 424)
	ui.button("select", Vector2(720, 548), Vector2(388, 68), "选择英雄", LEMON, 29, "play")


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


func _help(ui) -> void:
	var root = ui.root
	var controls: LocalControls = root.controls
	ui.modal("第三人称乱斗", 692, 852)
	ui.round_button("back", Vector2(1086, 122))
	ui.text("百分比越高，越容易被击飞。把对手打出场得 1 分，先得 %d 分获胜。" % Game.LIMIT, Vector2(720, 170), 21)
	ui.box(Vector2(720, 360), Vector2(758, 324), Color("e8f3ff"), 24)
	var moves := [
		["鼠标 / " + controls.primary("focus"), "鼠标控制朝向，%s 和 %s 调远近，%s 转向对手" % [controls.primary("zoom_in"), controls.primary("zoom_out"), controls.primary("focus")]],
		[ui.movement_keys(), "按视角移动，%s 可二段跳。小地图蓝圈是弹跳垫" % controls.primary("jump")],
		[controls.primary("jump"), "下落时朝墙或岛内移动抓边，按跳跃上拉，反向松手"],
		[controls.labels("punch"), "圆圈标出下一拳会打到的对手或炸弹，长按蓄力"],
		[controls.labels("dash"), "冲刺保留蓄力，途中松开出拳键，朝准星打出冲拳"],
		[controls.labels("throw"), "近身抓投。面向冰块按一次举起，再按一次投出"],
		[controls.labels("dive"), "空中下砸，起跳越高，落地冲击越强"],
		[controls.labels("skill"), "按住查看范围，松开释放。小恶魔首次按下隐身，再按住预览冲刺"],
	]
	for i in moves.size():
		var y := 218 + i * 34
		ui.fitted(moves[i][0], Vector2(442, y), 182, 20, BLUE)
		ui.fitted(moves[i][1], Vector2(814, y), 530, 20, INK)
	ui.box(Vector2(720, 495), Vector2(726, 38), INK, 15)
	ui.fitted("大笑将对手震到墙上可晕眩 1 秒。暴脾气的重拳让对手流血，受到双倍伤害。", Vector2(720, 494), 700, 18, LEMON)
	ui.fitted("碰到道具自动拾取  ·  %s 投掷炸弹  ·  其他道具拾取即用" % controls.primary("use"), Vector2(720, 548), 736, 21, INK, 0, true)
	for i in 4:
		var p := Vector2(531 + (i % 2) * 378, 602 + floori(i / 2.0) * 53)
		ui.box(p, Vector2(360, 44), Color("edf4fa"), 17)
		ui.fitted(["炸弹   拾取后 5 秒爆炸，能炸伤自己", "闪电   下一击麻痹 %.1f 秒" % Game.PARALYSIS_TIME, "红心   累积伤害 −45%", "重锤   %d 秒内扩大攻击范围并增伤" % Game.HAMMER_TIME][i], p, 338, 19, INK)
	var shortcuts := "主页点全屏可加强快捷键保护     ·     %s 下砸     ·     Esc 释放鼠标" % controls.primary("dive") if ui.is_web else "F11 全屏     ·     M 音效     ·     Esc 进入菜单可调整灵敏度和键位"
	ui.fitted("按住 Tab 看排行   ·   F3 调试范围   ·   " + shortcuts, Vector2(720, 709), 744, 18, Color("536789"))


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
	var shift := WEB_FORM_SHIFT if ui.is_web else 0.0
	ui.modal("好友联机", 686 - 2 * shift, 698, 42)
	ui.round_button("back", Vector2(1007, 114 + shift))
	_mode_switch(ui, 174 if ui.is_web else 160)
	_player_count(ui, 260 if ui.is_web else 244)
	if not ui.is_web:
		ui.box(Vector2(720, 328), Vector2(554, 58), Color("e1effd"), 22)
		_network_tab(ui, "online", 584, "房间号", 328.0)
		_network_tab(ui, "lan", 856, "局域网", 328.0)
	ui.button("online_host" if online else "host", Vector2(720, 404 - shift), Vector2(550, 64), "创建海克斯房间" if hex else "创建房间", LEMON, 27, "room")
	for side in [-1, 1]:
		ui.draw_line(Vector2(720 + side * 92, 456 - shift), Vector2(720 + side * 269, 456 - shift), Color("c8dced"), 2, true)
	ui.text("或加入好友房间", Vector2(720, 456 - shift), 18, Color("587597"))
	ui.button("online_join" if online else "join", Vector2(909, 505 - shift), Vector2(172, 64), "加入房间", AQUA, 24)
	var hint := "创建后，把房间号发给好友即可联机" if online else "请先和好友连接同一个局域网"
	var error: bool = root.status != ""
	ui.room_note(root.status if error else hint, 579 - shift, Color("bf3050") if error else BLUE)
	ui.box(Vector2(720, 646 - shift), Vector2(550, 64), Color("e8f4ff"), 21)
	for i in 3:
		ui.face(Vector2(520 + i * 34, 646 - shift), 19, [1, 0, 5][i], PAPER, 3)
	var desc := "创建 %d 人海克斯房间，电脑补齐空位" % root.player_count if hex else "创建 %d 人房间，电脑补齐空位" % root.player_count
	ui.text(desc, Vector2(777, 645 - shift), 20)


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
		"nickname":
			_nickname_modal(ui)
		"solo":
			_solo_menu(ui)
		"help":
			_help(ui)
		"settings":
			ui.modal("选项", 384, 688)
			_sensitivity(ui, 405)
			ui.button("bindings", Vector2(620, 519), Vector2(242, 64), "键位设置", AQUA, 25)
			ui.button("back", Vector2(861, 519), Vector2(202, 64), "完成", LEMON, 25)
		"bindings", "capture", "swap_binding", "reset_bindings":
			_bindings_menu(ui)
		"online", "lan":
			_network_menu(ui)
		"connecting":
			_connecting(ui)
		"pause":
			var show_code: bool = (host or guest) and root.room.online and root.room.code != ""
			ui.modal("对战仍在继续" if host or guest else "暂停", 694 if show_code else 622, 688, 52 if show_code else 48)
			_sensitivity(ui, 263)
			ui.button("back", Vector2(720, 360), Vector2(354, 68), "点击继续战斗" if ui.is_web else "继续战斗", LEMON, 28)
			var exit_label := "退出房间" if root.room.online else ("解散房间" if host else "返回主页")
			ui.button("home", Vector2(720, 458), Vector2(354, 66), exit_label, PAPER, 25)
			ui.round_button("mute", Vector2(462, 562))
			ui.round_button("screen", Vector2(978, 562))
			ui.button("help", Vector2(620, 562), Vector2(185, 56), "玩法与按键", AQUA, 21)
			ui.button("bindings", Vector2(820, 562), Vector2(185, 56), "键位设置", PAPER, 21)
			if ui.is_web:
				ui.text("点击继续战斗后，鼠标将重新控制视角", Vector2(720, 641), 19, Color("536789"))
			else:
				for i in 3:
					ui.text(["M  音效", "Esc  继续", "F11  全屏"][i], Vector2(521 + 199 * i, 641), 19, Color("536789"))
			if show_code:
				ui.box(Vector2(720, 701), Vector2(306, 49), INK, 19)
				ui.text("房间号", Vector2(654, 700), 21, AQUA)
				ui.text(root.room.code, Vector2(770, 699), 28, LEMON, 0, INK, true)

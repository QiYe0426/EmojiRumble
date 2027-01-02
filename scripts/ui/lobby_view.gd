extends RefCounted
## Keep the selectable roster separate from the players who will enter the match.

const Game = preload("res://scripts/sim/match.gd")
const Visuals = preload("res://scripts/fighter/hero_visual_registry.gd")
const FighterStyle = preload("res://scripts/fighter/fighter_style.gd")
const FaceActing = preload("res://scripts/fighter/face_acting.gd")
const Room = preload("res://scripts/net/room.gd")

const Menu = preload("res://scripts/ui/menu_view.gd")
const Icon = preload("res://scripts/ui/menu_skin.gd")
const INK := Menu.INK
const PURPLE := Menu.PURPLE
const SUB := Menu.SUB
const QUICK_SLOTS := 6
const BOARD := Vector2(1052, 439)

var roster := preload("res://scripts/ui/hero_grid.gd").new()
var _skills := preload("res://scripts/ui/skill_texts.gd").new()
var _preview: SubViewport
var _actor: Node3D
var _portrait: FaceActing
var _preview_skin := -1
var _animated_parts: Array[Node3D] = []


func clear_preview() -> void:
	if _preview:
		_preview.queue_free()
		_preview = null
		_actor = null
		_portrait = null
		_preview_skin = -1
		_animated_parts.clear()


func _preview_texture(ui, skin: int) -> Texture2D:
	# Render the real idle clip in its own world, independent of combat and replays.
	if not _preview:
		_preview = SubViewport.new()
		_preview.size = Vector2i(600, 600)
		_preview.transparent_bg = true
		_preview.own_world_3d = true
		_preview.msaa_3d = Viewport.MSAA_2X
		ui.add_child(_preview)
		var camera := Camera3D.new()
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = 2.74
		_preview.add_child(camera)
		var center := Vector3(0, 1.095, 0)
		camera.position = center + Vector3(0, .36, 6)
		camera.look_at(center)
	if skin != _preview_skin:
		_preview_skin = skin
		if _actor:
			_actor.free()
		_actor = Visuals.model(skin).instantiate()
		var paints := FighterStyle.make_paints()
		FighterStyle.apply(_actor, paints, _actor.get_node("Bounce/Sunshine"))
		_portrait = FaceActing.new(_actor.get_node("Bounce"), skin, paints[3])
		_preview.add_child(_actor)
		var player: AnimationPlayer = _actor.get_node("AnimationPlayer")
		player.animation_set_next(&"Idle", &"Idle")
		player.play(&"Idle")
		player.advance(0.)
		_animated_parts = FighterStyle.switches(_actor, player.get_animation(&"Idle"), false)
	var animation: AnimationPlayer = _actor.get_node("AnimationPlayer")
	_portrait.sample(animation.current_animation, animation.current_animation_position)
	for part in _animated_parts:
		part.visible = part.scale.length_squared() > .000001
	return _preview.get_texture()


func _showcase(ui, skin: int) -> void:
	var center := Vector2(371, 471)
	ui.draw_set_transform(center, 0, Vector2(1, .21))
	ui.draw_circle(Vector2(0, 49), 225, Color("198db856"), true, -1, true)
	ui.draw_circle(Vector2.ZERO, 237, Color("a8fff756"), true, -1, true)
	ui.draw_circle(Vector2.ZERO, 224, Color("baffff82"), true, -1, true)
	ui.draw_set_transform(Vector2.ZERO, 0)
	var ring := PackedVector2Array()
	for i in 81:
		ring.append(center + Vector2.from_angle(TAU * i / 80.) * Vector2(224, 46))
	ui.draw_polyline(ring, Color("ecfff4e3"), 5, true)
	ui.draw_set_transform(center, 0, Vector2(1, .14))
	for i in 10:
		ui.draw_circle(Vector2.ZERO, 144. - 10 * i, Color("17548c0b"), true, -1, true)
	ui.draw_set_transform(Vector2.ZERO, 0)
	Icon.icon(ui, "spark", Vector2(190, 202), 49, Color("fff692"))
	Icon.icon(ui, "spark", Vector2(548, 397), 32, Color.WHITE)
	ui.draw_texture_rect(_preview_texture(ui, skin), Rect2(170, 109, 402, 402), false)
	Menu.tile(ui, "prev", Vector2(113, 332), "left")
	Menu.tile(ui, "next", Vector2(629, 332), "right")
	var brief := _skills.brief(skin)
	var more := not _skills.details(skin).is_empty()
	var named := more or not brief.is_empty()
	var name := Visuals.hero_name(skin)
	ui.draw_set_transform(Vector2(371, 546 if named else 577), -.053)
	ui.text(name, Vector2(0, 6), 46, INK, 12, Color("3b225978"), true)
	ui.text(name, Vector2.ZERO, 46, INK, 10, Color.WHITE, true)
	ui.draw_set_transform(Vector2.ZERO, 0)
	if not named:
		return
	# No fallback to the old skill hints. Only a configured entry exposes this row.
	var title: String = Game.hero(skin).skill_name
	var text := title if brief.is_empty() else title + "   |   " + brief.replace("\n", " ")
	var width := clampf(-2. * ui.text_offset(text, 19, true).x + 92, 216, 625)
	var p := Vector2(371, 614)
	var size := Vector2(width, 52)
	if more:
		p = Menu.target(ui, "skill_info", p, size)
	ui.box(p + Vector2(0, 4), size, Color("2187966a"), 26)
	ui.box(p, size, Menu.CREAM, 26)
	Icon.icon(ui, "bolt", p - Vector2(width * .5 - 26, 0), 24, Color.WHITE)
	if more:
		Icon.icon(ui, "help", p + Vector2(width * .5 - 26, 0), 23, PURPLE)
	ui.fitted(text, p, width - 85, 19, INK, 0, true)


func open_details(ui) -> void:
	var skin: int = ui.portrait_skin(ui.root.me)
	ui.skill_body.text = _skills.details(skin)
	ui.skill_body.scroll_to_line(0)


func _quick_bar(ui, skin: int) -> void:
	var total := Game.hero_count()
	var first := clampi(skin - 2, 0, maxi(0, total - QUICK_SLOTS))
	var shown := mini(total, QUICK_SLOTS)
	for i in shown:
		var id := first + i
		var key := "skin:%d" % id
		var chosen := id == skin
		var p := Menu.target(ui, key, Vector2(97 + 90 * i, 723), Vector2(85, 86))
		if chosen:
			p.y -= 8
		ui.draw_circle(p + Vector2(0, 5), 42 if chosen else 37, Color("193e6866"), true, -1, true)
		if chosen:
			ui.draw_circle(p, 46, Color.WHITE, true, -1, true)
			ui.draw_circle(p, 42, PURPLE, true, -1, true)
		ui.face(p, 28, id, Menu.CREAM, 9)
		if chosen:
			var tick := p + Vector2(26, 25)
			ui.draw_circle(tick, 17, Color.WHITE, true, -1, true)
			ui.draw_circle(tick, 14, PURPLE, true, -1, true)
			Icon.icon(ui, "check", tick, 18, Color.WHITE)
	var size := Vector2(76, 76)
	var all := Menu.target(ui, "roster", Vector2(644, 723), size)
	ui.box(all + Vector2(0, 5), size, Color("193e6866"), 24)
	ui.box(all, size, Menu.CREAM, 24)
	Icon.icon(ui, "grid", all - Vector2(0, 12), 28, PURPLE)
	ui.text("全部", all + Vector2(0, 17), 16, PURPLE, 0, INK, true)


func _ticket(ui, room: Room) -> void:
	var p := Vector2(720, 59)
	var size := Vector2(340 if room.online else 412, 70)
	if room.online or room.leads_room():
		p = Menu.target(ui, "copy_code" if room.online else "copy_ip", p, size)
	ui.box(p + Vector2(0, 6), size, Color("3219594a"), 24)
	ui.box(p, size, Menu.CREAM, 24)
	if room.online:
		ui.text("房间号", p - Vector2(111, 0), 23, INK, 0, INK, true)
		ui.text(room.code.left(3) + " " + room.code.substr(3), p + Vector2(21, -1), 38, PURPLE, 0, INK, true)
	elif room.leads_room():
		ui.fitted("房主 IP   " + ui.root.local_ip.get_slice("   /   ", 0), p - Vector2(19, 1), 327, 25, INK, 0, true)
	else:
		ui.text("局域网房间", p, 26, INK, 0, INK, true)
		return
	Icon.icon(ui, "copy", p + Vector2(size.x * .5 - 34, 0), 25, PURPLE)


func _seat(ui, room: Room, slot: int, p: Vector2) -> void:
	var mine: bool = slot == ui.root.me
	var owner := room.owner_slot == slot
	var ready := room.is_ready(slot)
	var size := Vector2(285, 93)
	if not ui.root.game.players[slot].human:
		ui.box(p, size, Color("f8f3ff"), 23, 2, Color("d6bcf6"))
		var at := p - Vector2(46, 0)
		ui.draw_circle(at, 16, Color("e6d5f7"), true, -1, true)
		Icon.icon(ui, "plus", at, 21, PURPLE)
		ui.text("邀请好友", p + Vector2(20, -1), 20, SUB, 0, INK, true)
		ui.hits["invite:%d" % slot] = Rect2(p - size * .5, size)
		return
	ui.box(p, size, Color("eee4ff") if mine else Color("f2eafb"), 23, 4 if mine else 0, Color("8752ff"))
	ui.face(p - Vector2(98, 0), 27, ui.portrait_skin(slot), Color.TRANSPARENT, 0)
	var nick: String = ui.root.player_name(slot)
	var token := room.kick_token(slot) if not mine else 0
	var limit := 130. if token > 0 else 177.
	var width := minf(-2 * ui.text_offset(nick, 21, true).x, limit)
	ui.fitted(nick, p + Vector2(-54 + width * .5, -15), limit, 21, INK, 0, true)
	var label := "房主" if owner else ("已准备" if ready else "选角中")
	var ink := Color("a65306") if owner else (Color("00876d") if ready else SUB)
	var at := p + Vector2(-54, 17)
	if owner or ready:
		Icon.icon(ui, "crown" if owner else "check", at + Vector2(10, 0), 21, ink)
		at.x += 24
	var w: float = -2. * ui.text_offset(label, 17, true).x
	ui.text(label, at + Vector2(w * .5, 0), 17, ink, 0, INK, true)
	if mine:
		at.x += w + 26
		ui.box(at, Vector2(32, 23), Color.WHITE, 7)
		ui.text("我", at, 15, PURPLE, 0, INK, true)
	elif token > 0:
		var kick := Menu.target(ui, "kick:%d:%d" % [slot, token], p + Vector2(111, -11), Vector2(50, 50))
		ui.draw_circle(kick, 15, Color("ffdae2"), true, -1, true)
		Icon.icon(ui, "close", kick, 18, Color("b63157"))


func _lineup(ui, room: Room, can_start: bool) -> void:
	var total: int = ui.root.player_count
	var guests := Room.count_seats(room.needs_ready())
	var hex := room.is_hextech()
	var owner := room.leads_room()
	var ready := room.is_ready(ui.root.me)
	ui.text("房间成员", Vector2(822, 198), 31, INK, 0, INK, true)
	ui.box(Vector2(936, 198), Vector2(70, 37), Menu.PALE, 19)
	ui.text("%d / %d" % [guests + 1, total], Vector2(936, 197), 20, PURPLE, 0, INK, true)
	Icon.icon(ui, "hex" if hex else "bolt", Vector2(1241 if not hex else 1220, 197), 27, Color.WHITE)
	ui.text("海克斯乱斗" if hex else "经典乱斗", Vector2(1293 if hex else 1303, 197), 20, INK, 0, INK, true)
	ui.draw_dashed_line(Vector2(759, 240), Vector2(1345, 240), Color("eadcf4"), 3, 5)
	var start_y := 303 + (3 - ceili(total / 2.)) * 54
	for i in total:
		_seat(ui, room, i, Vector2(901 + (i % 2) * 301, start_y + floori(i / 2.) * 108))
	var hint := "选好英雄后点击准备，换角会取消准备"
	if owner:
		hint = "空位由电脑补齐" if guests == 0 else "已准备 %d / %d    空位由电脑补齐" % [Room.count_seats(room.ready_mask), guests]
	elif ready:
		hint = "等待房主开始，换角会取消准备"
	var status: String = ui.root.status
	ui.fitted(hint if status.is_empty() else status.replace("\n", " "), Vector2(1052, 589), 582, 18, SUB if status.is_empty() else PURPLE)
	Menu.action(ui, "invite", Vector2(846, 658), Vector2(174, 76), "邀请", "users", true, false)
	var go := Vector2(1147, 658)
	var size := Vector2(396, 76)
	if owner:
		var label := "开始乱斗" if can_start else ("正在开局…" if room.start_pending else "等待玩家准备")
		Menu.action(ui, "play", go, size, label, "play" if can_start else "", can_start)
	else:
		Menu.action(ui, "ready", go, size, "取消准备" if ready else "准备", "close" if ready else "check", not room.start_pending)


func _invite(ui) -> void:
	var room: Room = ui.root.room
	Menu.dialog(ui, "邀请好友", Vector2(628, 424))
	var online := room.online
	if not online and not room.leads_room():
		ui.text("请房主将局域网 IP 发给好友", Vector2(720, 404), 25, INK)
		Menu.action(ui, "dismiss", Vector2(720, 538), Vector2(442, 66), "知道了")
		return
	ui.text("好友在联机页输入房间号即可加入" if online else "让好友在局域网联机页输入房主 IP", Vector2(720, 313), 21, SUB)
	ui.box(Vector2(720, 404), Vector2(532, 100), Menu.PALE, 24)
	if online:
		ui.text(room.code.left(3) + " " + room.code.substr(3), Vector2(720, 400), 54, PURPLE, 0, INK, true)
	else:
		ui.fitted(ui.root.local_ip, Vector2(720, 402), 494, 29, PURPLE, 0, true)
	ui.fitted(ui.root.status, Vector2(720, 479), 510, 18, SUB)
	Menu.action(ui, "copy_code" if online else "copy_ip", Vector2(720, 544), Vector2(530, 67), "复制房间号" if online else "复制房主 IP", "copy")


func draw_popup(ui) -> void:
	var skin: int = ui.portrait_skin(ui.root.me)
	match ui.root.popup:
		"roster":
			roster.draw(ui, skin)
		"invite":
			_invite(ui)
		"skill_info":
			Menu.dialog(ui, Game.hero(skin).skill_name, Vector2(732, 476))


func draw_lobby(ui, can_start: bool) -> void:
	var solo: bool = ui.root.page == "select"
	var skin: int = ui.portrait_skin(ui.root.me)
	Menu.stage(ui, "选择英雄" if solo else "", "home" if solo else "leave_room")
	_showcase(ui, skin)
	_quick_bar(ui, skin)
	Menu.panel(ui, BOARD, Vector2(653, 585))
	if solo:
		ui.text("单人乱斗", Vector2(1052, 222), 37, INK, 0, INK, true)
		Menu.setup(ui, BOARD.x, 303)
		ui.text("你将与 %d 位电脑对手同场乱斗" % (ui.root.player_count - 1), Vector2(1052, 575), 20, SUB)
		Menu.action(ui, "start", Vector2(1052, 650), Vector2(511, 76), "开始乱斗", "play")
	else:
		_ticket(ui, ui.root.room)
		_lineup(ui, ui.root.room, can_start)

extends RefCounted
## Keep the selectable roster separate from the players who will enter the match.

const Game = preload("res://scripts/sim/match.gd")
const Visuals = preload("res://scripts/fighter/hero_visual_registry.gd")
const FighterStyle = preload("res://scripts/fighter/fighter_style.gd")
const FaceActing = preload("res://scripts/fighter/face_acting.gd")
const Room = preload("res://scripts/net/room.gd")

const IslandSkin = preload("res://scripts/ui/island_skin.gd")
const INK := IslandSkin.INK
const BLUE := IslandSkin.BLUE
const PAPER := IslandSkin.PAPER
const LEMON := IslandSkin.LEMON
const AQUA := IslandSkin.AQUA
const STAGE = preload("res://assets/preview.webp")
const BOARD_X := 990.
const BOARD_WIDTH := 818.
const COLS := 3

var _preview: SubViewport
var _actor: Node3D
var _portrait: FaceActing
var _preview_skin := -1
var _animated_parts: Array[Node3D] = []


func _room_ticket(ui, solo: bool) -> void:
	var root = ui.root
	var hex: bool = root.game_mode == Game.Mode.HEXTECH if solo else root.room.is_hextech()
	var tag := "海克斯乱斗" if hex else "经典乱斗"
	var p := Vector2(712, 55)
	ui.box(p, Vector2(262, 58), Color("50377a") if hex else INK, 26, 3, PAPER)
	ui.text(tag, p - Vector2(39, 1), 24, PAPER, 0, INK, true)
	ui.box(p + Vector2(82, 0), Vector2(70, 36), LEMON if hex else AQUA, 16)
	ui.text("%d 人" % root.player_count, p + Vector2(82, -1), 21, INK, 0, INK, true)
	if solo:
		return
	p = Vector2(997, 55)
	ui.box(p, Vector2(282, 78), INK, 24, 3, PAPER)
	if not root.room.online:
		var host: bool = root.room.mode == Room.HOST
		ui.text("局域网 · 房主 IP" if host else "局域网房间", p - Vector2(0, 16), 17, AQUA)
		ui.fitted(root.local_ip if host else "已连接到房主", p + Vector2(0, 13), 240, 21, PAPER)
		return
	ui.text("你是房主" if root.room.is_owner else "好友房间号", p + Vector2(-49, -18), 16, AQUA)
	ui.text(root.room.code, p + Vector2(-49, 12), 31, LEMON, 0, INK, true)
	ui.button("copy_code", p + Vector2(81, -2), Vector2(88, 46), "复制", PAPER, 20)


func clear_preview() -> void:
	if _preview:
		_preview.queue_free()
		_preview = null
		_actor = null
		_portrait = null
		_preview_skin = -1
		_animated_parts.clear()


func _preview_texture(ui, skin: int) -> Texture2D:
	# One isolated stage shared by solo and room selection. Battle rigs stay
	# untouched, even if a player starts while the props are being juggled.
	if not _preview:
		_preview = SubViewport.new()
		_preview.size = Vector2i(500, 400)
		_preview.transparent_bg = true
		_preview.own_world_3d = true
		_preview.msaa_3d = Viewport.MSAA_2X
		ui.add_child(_preview)
		var camera := Camera3D.new()
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		# Leave headroom for the ice blossom and room below for both feet.
		camera.size = 3.2
		_preview.add_child(camera)
		var center := Vector3(0, 1.22, 0)
		camera.position = center + Vector3(-.5, .6, 6)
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
		player.animation_set_next(&"Trick", &"Signature")
		player.animation_set_next(&"Signature", &"Trick")
		player.set_blend_time(&"Trick", &"Signature", .12)
		player.set_blend_time(&"Signature", &"Trick", .12)
		player.play(&"Trick")
		player.advance(0.)
		_animated_parts = FighterStyle.switches(_actor, player.get_animation(&"Trick"), false)
	var animation: AnimationPlayer = _actor.get_node("AnimationPlayer")
	_portrait.sample(animation.current_animation, animation.current_animation_position)
	for part in _animated_parts:
		part.visible = part.scale.length_squared() > .000001
	return _preview.get_texture()


func _hero_spotlight(ui, skin: int) -> void:
	var hero = Game.hero(skin)
	var vis := Visuals.get_visual(skin)
	var center := Vector2(299, 260)
	var tint := vis.color
	# The rays sit behind the actual animated model, leaving the props unobstructed.
	for i in 16:
		var a: float = i * TAU / 16. + ui.root.t * .08
		var v := Vector2.from_angle(a)
		ui.draw_polygon(PackedVector2Array([center + v * 70, center + v * 238, center + Vector2.from_angle(a + .19) * 238]),
				PackedColorArray([Color(PAPER, .65), Color(PAPER, 0.), Color(PAPER, 0.)]))
	for i in [0, 2, 3, 5]:
		var phi: float = i * TAU / 6. + .33
		var spot := center + Vector2.from_angle(phi) * Vector2(205, 148)
		ui.star(spot, 14. + 4. * sin(ui.root.t * 2. + i), PAPER if i % 2 else LEMON, -.12, 4, 5)
	ui.draw_set_transform(Vector2(299, 392), 0, Vector2(1., .19))
	ui.draw_circle(Vector2.ZERO, 122., IslandSkin.SHADE, true, -1, true)
	ui.draw_set_transform(Vector2.ZERO, 0)
	ui.draw_texture_rect(_preview_texture(ui, skin), Rect2(49, 46, 500, 400), false)
	ui.draw_set_transform(Vector2(299, 59), -.055)
	var title := "单人乱斗" if ui.root.page == "select" else "好友联机"
	ui.text(title, Vector2(0, 5), 50, AQUA, 16, INK, true)
	ui.text(title, Vector2.ZERO, 50, PAPER, 4, INK, true)
	ui.draw_set_transform(Vector2.ZERO, 0)
	var at := Vector2(299, 550)
	IslandSkin.board(ui, at, Vector2(506, 210), PAPER, 30)
	ui.draw_set_transform(Vector2(299, 439), -.045)
	ui.box(Vector2(0, 4), Vector2(211, 58), INK, 23)
	ui.box(Vector2.ZERO, Vector2(211, 58), tint.lerp(PAPER, .4), 23, 4, INK)
	ui.text(vis.display_name, Vector2(0, -2), 33, INK, 0, INK, true)
	ui.draw_set_transform(Vector2.ZERO, 0)
	ui.box(Vector2(108, 505), Vector2(66, 38), INK, 11)
	ui.fitted(ui.root.controls.primary("skill"), Vector2(108, 504), 59, 22, PAPER, 0, true)
	ui.fitted(hero.skill_name, Vector2(231, 504), 166, 27, INK, 0, true)
	ui.text("冷却 %.1f 秒" % hero.skill_cd, Vector2(450, 504), 20, BLUE)
	var sub := vis.spotlight_subhint != ""
	ui.fitted(vis.spotlight_hint, Vector2(299, 546 if sub else 560), 461, 21, INK)
	if sub:
		ui.fitted(vis.spotlight_subhint, Vector2(299, 576), 461, 20, INK)
	ui.draw_line(Vector2(77, 601), Vector2(521, 601), Color("c6e3df"), 2., true)
	ui.fitted("轻拳追踪 %.2f m" % Game.reach_for(skin, 0), Vector2(181, 626), 212, 20, BLUE)
	ui.text("移速 %.2f m/s" % hero.run_speed, Vector2(418, 626), 20, BLUE)


func _actions(ui, solo: bool, can_start: bool) -> void:
	var room: Room = ui.root.room
	var go := Vector2(387, 723)
	var size := Vector2(330, 78)
	ui.button("setup" if solo else "leave_room", Vector2(124, 723), Vector2(156, 78), "返回" if solo else "退出房间", PAPER, 23)
	if not solo and not room.leads_room():
		var ready := room.is_ready(ui.root.me)
		ui.button("ready", go, size, "取消准备" if ready else "准备", AQUA if ready else LEMON, 29)
	elif can_start:
		ui.button("start" if solo else "play", go, size, "开始乱斗", LEMON, 31, "play")
	else:
		ui.box(go, size, Color("d6e6e5"), 29, 4, INK)
		ui.text("正在开局…" if room.start_pending else "等待玩家准备", go, 25, Color("455f71"))


func _hero_tile(ui, skin: int, chosen: bool, count: int) -> void:
	var key := "skin:%d" % skin
	var rows := ceili(float(count) / COLS)
	var step := 336. / rows
	var scale := minf(1., step / 168.)
	var p := Vector2(BOARD_X + (skin % COLS - 1) * 256., 179 + step * (floori(float(skin) / COLS) + .5))
	var extent := Vector2(236, step - 17)
	var hot: bool = ui.hovered == key
	var tint := Visuals.tint(skin)
	ui.hits[key] = Rect2(p - extent * .5, extent)
	ui.box(p + Vector2(0, 5), extent, INK if chosen else Color("b0cfce"), 23)
	p.y += 3 if ui.pressed == key else (-3 if hot else 0)
	var rim := INK if chosen else (BLUE if hot else tint.lerp(INK, .32))
	ui.box(p, extent, tint.lerp(PAPER, .28 if chosen or hot else .66), 23, 4, rim)
	if chosen:
		ui.box(p, extent - Vector2.ONE * 9., Color.TRANSPARENT, 18, 5, LEMON)
	ui.star(p + Vector2(-77, -20 * scale), 12 * scale, Color(PAPER, .87), -.12, 4)
	ui.star(p + Vector2(71, 14 * scale), 8 * scale, Color(PAPER, .87), -.12, 4)
	ui.face(p - Vector2(0, 14 * scale), (46. if chosen or hot else 42.) * scale, skin, INK, 2.5)
	ui.text(Visuals.hero_name(skin), p + Vector2(0, 48 * scale), maxi(16, roundi(23 * scale)), INK, 0, INK, true)
	if chosen:
		IslandSkin.check_mark(ui, p + Vector2(89, -45 * scale))


func _roster(ui, skin: int) -> void:
	IslandSkin.board(ui, Vector2(BOARD_X, 326), Vector2(BOARD_WIDTH, 424))
	ui.text("选择你的英雄", Vector2(719, 149), 25, INK, 0, INK, true)
	for i in 4:
		var key: String = ["hero_up", "prev", "hero_down", "next"][i]
		var pos := Vector2(BOARD_X + 110 + 50 * i, 149)
		ui.hits[key] = Rect2(pos - Vector2(24, 23), Vector2(48, 46))
		var hot: bool = ui.hovered == key
		ui.box(pos + Vector2(0, 3), Vector2(42, 35), INK, 10)
		pos.y += 2 if ui.pressed == key else (-2 if hot else 0)
		ui.box(pos, Vector2(42, 35), LEMON if hot else AQUA, 10, 2, INK)
		ui.text(["W", "A", "S", "D"][i], pos, 20, INK, 0, INK, true)
	ui.text("切换", Vector2(1330, 149), 19, BLUE)
	var count := Game.hero_count()
	for i in count:
		_hero_tile(ui, i, i == skin, count)


func _seat(ui, f: Game.Fighter, at: Vector2) -> void:
	var root = ui.root
	var mine: bool = root.me == f.id
	var room: Room = root.room
	var rim := LEMON if mine else (AQUA if f.human else Color("a1c9d9"))
	var role := "你" if mine else "电脑"
	if f.human and root.page == "lobby":
		var owner := f.id == room.owner_slot
		role = "房主" if owner else ("已准备" if room.is_ready(f.id) else "未准备")
		if mine:
			role = "你 · " + role
	ui.face(at, 27, ui.portrait_skin(f.id), rim, 3.)
	if root.page == "lobby":
		var seat := at - Vector2(38, 17)
		ui.box(seat, Vector2(25, 25), rim, 9)
		ui.text(str(f.id + 1), seat, 16, INK, 0, INK, true)
	ui.fitted(root.player_name(f.id), at + Vector2(0, 44), 121, 19, LEMON if mine else PAPER, 0, mine)
	ui.fitted(role, at + Vector2(0, 70), 115, 16, rim)
	var token := room.kick_token(f.id) if root.page == "lobby" and f.human and not mine else 0
	if token > 0:
		var key := "kick:%d:%d" % [f.id, token]
		var tag := at + Vector2(35, -17)
		ui.hits[key] = Rect2(tag - Vector2(30, 20), Vector2(60, 40))
		var hot: bool = ui.hovered == key or ui.pressed == key
		ui.box(tag, Vector2(53, 29), IslandSkin.CORAL if hot else INK, 10, 2, IslandSkin.CORAL)
		ui.text("踢出", tag, 16, INK if hot else PAPER)


func _lineup(ui, solo: bool) -> void:
	var root = ui.root
	var room: Room = root.room
	ui.box(Vector2(BOARD_X, 669), Vector2(BOARD_WIDTH, 196), INK, 30, 4, PAPER)
	ui.text("本局阵容", Vector2(666, 604), 21, AQUA, 0, INK, true)
	var note := "回车开始"
	if not solo:
		var guests := Room.count_seats(room.needs_ready())
		if guests == 0:
			note = "空位由电脑补齐   ·   回车开始"
		else:
			var hint := "回车准备"
			if room.leads_room():
				hint = "回车开始" if room.all_ready() else "等待玩家准备"
			elif room.is_ready(root.me):
				hint = "等待房主开始   ·   更换角色将取消准备" if room.all_ready() else "更换角色将取消准备"
			note = "已准备 %d / %d   ·   %s" % [Room.count_seats(room.ready_mask), guests, hint]
	var status: String = root.status.replace("\n", " ")
	var message := status if status != "" else note
	var width := minf(-2. * ui.text_offset(message, 19).x, 607.)
	ui.fitted(message, Vector2(1364 - width / 2, 604), 607., 19, LEMON if status != "" else PAPER)
	ui.draw_line(Vector2(613, 626), Vector2(1367, 626), Color("3b6277"), 2.)
	var step := minf(170., 762. / root.player_count)
	var x: float = BOARD_X - (root.player_count - 1) * step * .5
	for f in root.game.players:
		if f.active:
			_seat(ui, f, Vector2(x, 667))
			x += step


func draw_lobby(ui, can_start: bool) -> void:
	var solo: bool = ui.root.page == "select"
	var skin: int = ui.portrait_skin(ui.root.me)
	# Re-selection can start over a victory camera or an arena replay.
	ui.draw_texture_rect(STAGE, Rect2(0, 0, 1440, 810), false)
	_room_ticket(ui, solo)
	_hero_spotlight(ui, skin)
	_roster(ui, skin)
	_lineup(ui, solo)
	_actions(ui, solo, can_start)

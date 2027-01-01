extends RefCounted
## Solo selection and multiplayer lobby screen renderer.
## Decouples the 6 fixed seat pods from HeroRegistry.count() so adding Hero #7+
## automatically scales the hero honeycomb without overlapping seats.

const Game = preload("res://scripts/sim/match.gd")
const Visuals = preload("res://scripts/fighter/hero_visual_registry.gd")
const FighterStyle = preload("res://scripts/fighter/fighter_style.gd")
const Room = preload("res://scripts/net/room.gd")

const INK := Color("142b51")
const BLUE := Color("2c68c7")
const PAPER := Color("fcfeff")
const LEMON := Color("ffe054")
const AQUA := Color("62e9f9")
const NIGHT := Color("0e1940")
const ICE := Color("addefa")
const SLOT_SHADOW := Color("080f30")

const SEATS := [Vector2(916, 110), Vector2(578, 262), Vector2(578, 550),
				Vector2(916, 702), Vector2(1254, 550), Vector2(1254, 262)]
const HEX_RADIUS := 66.0

var _arcade: GradientTexture2D
var _preview: SubViewport
var _actor: Node3D
var _preview_skin := -1
var _animated_parts: Array[Node3D] = []


static func hex_radius_for(hero_count: int) -> float:
	if hero_count <= 6:
		return HEX_RADIUS
	if hero_count <= 9:
		return 54.0
	if hero_count <= 12:
		return 48.0
	return 42.0


static func grid_cols_for(hero_count: int) -> int:
	if hero_count <= 9:
		return 3
	return 4


func _arcade_stage(ui) -> void:
	var root = ui.root
	if _arcade == null:
		_arcade = GradientTexture2D.new()
		_arcade.width = 512
		_arcade.height = 288
		_arcade.fill = GradientTexture2D.FILL_RADIAL
		_arcade.fill_from = Vector2(0.64, 0.48)
		_arcade.fill_to = Vector2(0, 0)
		_arcade.gradient = Gradient.new()
		_arcade.gradient.colors = PackedColorArray([Color("2778b7"), Color("1e438a"), Color("112254"), Color("0c173b")])
		_arcade.gradient.offsets = PackedFloat32Array([0, 0.35, 0.76, 1])
	ui.draw_texture_rect(_arcade, Rect2(0, 0, 1440, 810), false)
	for i in range(-13, 14):
		ui.draw_line(Vector2(916 + i * 39, 536), Vector2(916 + i * 143, 810), Color(AQUA, 0.11), 1.5, true)
	for y in [537, 548, 566, 594, 635, 696, 782]:
		ui.draw_line(Vector2(0, y), Vector2(1440, y), Color(AQUA, 0.105), 1.5, true)
	for side in [-1, 1]:
		var start := Vector2(916 + side * 416, 0)
		ui.draw_colored_polygon(PackedVector2Array([start, start + Vector2(100 * side, 0), Vector2(916 + side * 162, 539), Vector2(916 - side * 222, 539)]), Color(AQUA, 0.035))
	for i in 22:
		var p := Vector2(493 + (761 * i) % 913, 27 + (i * 163) % 738)
		var size_px := 3.5 + 2.0 * sin(root.t * 2.6 + i * 3.1)
		ui.star(p, size_px, Color(PAPER, 0.38), 0, 4)
	var path := PackedVector2Array(SEATS)
	ui.draw_colored_polygon(path, Color(NIGHT, 0.46))
	path.append(path[0])
	ui.draw_polyline(path, Color("0a204a"), 22, true)
	ui.draw_polyline(path, Color("2376bd"), 13, true)
	ui.draw_polyline(path, AQUA, 5, true)
	for i in Game.COUNT:
		var a: Vector2 = SEATS[i]
		var b: Vector2 = SEATS[(i + 1) % Game.COUNT]
		var loc := a.lerp(b, 0.5 + 0.12 * sin(root.t * 2.1))
		ui.draw_circle(loc, 11, Color(AQUA, 0.22), true, -1, true)
		ui.star(loc, 8, PAPER, 0, 4)
	for offset in [14, 6, 0]:
		var tint := Color("148bd4") if offset == 14 else (AQUA if offset == 6 else NIGHT)
		ui.draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2(484 + offset, 0), Vector2(434 + offset, 810), Vector2(0, 810)]), tint)
	for i in 8:
		var x := 323 + i * 17
		ui.draw_line(Vector2(x, 8), Vector2(x - 56, 94), Color(BLUE, 0.27), 8, true)


func _room_ticket(ui, host: bool) -> void:
	var root = ui.root
	var p := Vector2(639, 64)
	var hex: bool = root.room.is_hextech()
	var mode_tag := "海克斯 · " if hex else ""
	var border := Color("c78bff") if hex else AQUA
	if not root.room.online:
		ui.box(p, Vector2(267, 77), NIGHT, 19, 2, border)
		ui.text(mode_tag + ("局域网 · 房主 IP" if host else "局域网房间"), p - Vector2(0, 16), 17, LEMON if hex else ICE)
		ui.fitted(root.local_ip if host else "已连接到房主", p + Vector2(0, 13), 240, 21, PAPER)
		return
	ui.box(p, Vector2(280, 76), NIGHT, 20, 2, border)
	ui.text(mode_tag + ("你是房主" if root.room.is_owner else "好友房间号"), p + Vector2(-49, -18), 16, LEMON if hex else ICE)
	ui.text(root.room.code, p + Vector2(-49, 12), 32, LEMON, 0, INK, true)
	ui.button("copy_code", p + Vector2(81, -2), Vector2(88, 46), "复制", PAPER, 20)


func clear_preview() -> void:
	if _preview:
		_preview.queue_free()
		_preview = null
		_actor = null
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
		FighterStyle.style_preview(_actor)
		_preview.add_child(_actor)
		var player: AnimationPlayer = _actor.get_node("AnimationPlayer")
		player.animation_set_next(&"Trick", &"Signature")
		player.animation_set_next(&"Signature", &"Trick")
		player.set_blend_time(&"Trick", &"Signature", .12)
		player.set_blend_time(&"Signature", &"Trick", .12)
		player.play(&"Trick")
		player.advance(0.)
		_animated_parts = FighterStyle.switches(_actor, player.get_animation(&"Trick"), false)
	for part in _animated_parts:
		part.visible = part.scale.length_squared() > .000001
	return _preview.get_texture()


func _hero_spotlight(ui, skin: int, solo: bool, can_start: bool) -> void:
	var root = ui.root
	var hero_def = Game.hero(skin)
	var vis := Visuals.get_visual(skin)
	var tint := vis.color
	var glow := tint.lerp(PAPER, .24)
	ui.draw_set_transform(Vector2(232, 63), -0.058)
	ui.text("英雄选择", Vector2(0, 6), 53, BLUE, 9, SLOT_SHADOW, true)
	ui.text("英雄选择", Vector2.ZERO, 53, PAPER, 0, INK, true)
	ui.star(Vector2(-146, 5), 19, LEMON, -1.8, 4)
	ui.star(Vector2(142, -8), 14, AQUA, -1.4, 4)
	ui.draw_set_transform(Vector2.ZERO, 0)
	var at := Vector2(232, 264)
	for i in 14:
		var angle: float = TAU * i / 14.0 + root.t * .09
		var edge := Vector2.from_angle(angle)
		var distance := 164.0 + 12 * sin(i * 3.1 + root.t * 1.8)
		var beam := PackedVector2Array([at + edge * 58, at + edge * distance, at + Vector2.from_angle(angle + .18) * distance])
		ui.draw_polygon(beam, PackedColorArray([Color(tint, 0.55), Color(tint, 0), Color(tint, 0)]))
	ui.draw_circle(at, 134, Color(tint, .14), true, -1, true)
	for i in 3:
		var phase: float = root.t * .47 + i * TAU / 3.0
		ui.draw_arc(at, 135, phase, phase + 1.36, 32, glow, 4, true)
	for i in 6:
		var phi := i * TAU / 6.0 + .39
		var spark := at + Vector2.from_angle(phi) * (151 + sin(root.t * 2.0 + i) * 6)
		ui.star(spark, 11 if i % 2 == 0 else 6, LEMON if i % 2 == 0 else PAPER, -1.57, 4)
	ui.draw_set_transform(Vector2(232, 370), 0, Vector2(1, .15))
	ui.draw_circle(Vector2.ZERO, 84, Color(SLOT_SHADOW, .63), true, -1, true)
	ui.draw_set_transform(Vector2.ZERO, 0)
	ui.draw_texture_rect(_preview_texture(ui, skin), Rect2(32, 90, 400, 320), false)
	ui.draw_set_transform(Vector2(232, 420), -0.053)
	ui.draw_colored_polygon(PackedVector2Array([Vector2(-127, -29), Vector2(138, -29), Vector2(112, 30), Vector2(-150, 30)]), glow)
	ui.text(vis.display_name, Vector2(0, -2), 36, NIGHT, 0, INK, true)
	ui.draw_set_transform(Vector2.ZERO, 0)
	ui.box(Vector2(232, 562), Vector2(384, 188), Color("1b315d"), 27, 2, Color("355789"))
	ui.box(Vector2(82, 507), Vector2(43, 40), glow, 12)
	ui.fitted(root.controls.primary("skill"), Vector2(82, 506), 39, 23, NIGHT, 0, true)
	ui.text(hero_def.skill_name, Vector2(179, 506), 26, PAPER, 0, INK, true)
	ui.text("冷却 %.1f 秒" % hero_def.skill_cd, Vector2(338, 506), 18, ICE)
	if vis.spotlight_subhint != "":
		ui.fitted(vis.spotlight_hint, Vector2(232, 542), 353, 20 if skin == 0 else 19, LEMON)
		ui.fitted(vis.spotlight_subhint, Vector2(232, 568), 353, 17, ICE)
	else:
		ui.fitted(vis.spotlight_hint, Vector2(232, 554), 353, 20, PAPER)
	ui.draw_line(Vector2(64, 585), Vector2(400, 585), Color("395581"), 2, true)
	ui.fitted("轻拳追踪 %.2f m" % Game.reach_for(skin, 0), Vector2(138, 617), 172, 19, AQUA)
	ui.text("移速 %.2f m/s" % hero_def.run_speed, Vector2(319, 617), 19, AQUA)
	ui.button("home", Vector2(109, 723), Vector2(142, 68), "返回" if solo else "退出房间", PAPER, 23)
	if not solo and not root.room.leads_room():
		var ready: bool = root.room.is_ready(root.me)
		ui.button("ready", Vector2(312, 723), Vector2(224, 68), "取消准备" if ready else "准备", AQUA if ready else LEMON, 28)
	elif can_start:
		ui.button("start" if solo else "play", Vector2(312, 723), Vector2(224, 68), "开始乱斗", LEMON, 28)
	else:
		ui.box(Vector2(312, 726), Vector2(224, 68), Color("274372"), 24, 2, Color("4971ae"))
		ui.text("正在开局…" if root.room.start_pending else "开始乱斗", Vector2(312, 725), 26, ICE)


func _hex(ui, pos: Vector2, radius: float, tint: Color) -> void:
	var points := PackedVector2Array()
	for i in 6:
		points.append(pos + Vector2.from_angle(i * PI / 3 - PI * .5) * radius)
	ui.draw_colored_polygon(points, tint)
	points.append(points[0])
	ui.draw_polyline(points, tint, 1.6, true)


func _hero_hex(ui, skin: int, chosen: bool, hero_count: int) -> void:
	var key := "skin:%d" % skin
	var radius := hex_radius_for(hero_count)
	var p: Vector2
	if hero_count <= 6:
		var row := floori(skin / 3.0)
		p = Vector2(761 + 124 * (skin % 3) + 62 * row, 352 + 108 * row)
	else:
		var cols := grid_cols_for(hero_count)
		var rows := ceili(float(hero_count) / float(cols))
		var col := skin % cols
		var row := floori(float(skin) / float(cols))
		var step_x := radius * 1.88
		var step_y := radius * 1.64
		var start_x := 916.0 - (cols - 1) * step_x * 0.5 - (step_x * 0.25 if rows > 1 else 0.0)
		var start_y := 406.0 - (rows - 1) * step_y * 0.5
		p = Vector2(start_x + col * step_x + (step_x * 0.5 if row % 2 == 1 else 0.0), start_y + row * step_y)
	var bounds := Vector2(radius * sqrt(3.0), radius * 2.0)
	ui.hits[key] = Rect2(p - bounds * .5, bounds)
	var hot: bool = ui.hovered == key
	var tint := Visuals.tint(skin)
	var rim := LEMON if chosen else (PAPER if hot else Color("629ed9"))
	_hex(ui, p + Vector2(0, 6), radius + 1, SLOT_SHADOW)
	p.y += 2 if ui.pressed == key else (-3 if hot else 0)
	_hex(ui, p, radius, rim)
	_hex(ui, p, radius - 5, NIGHT)
	_hex(ui, p, radius - 8, tint.lerp(INK, .28 if chosen else .72))
	var face_r := (40.0 if chosen or hot else 36.0) * (radius / HEX_RADIUS)
	ui.face(p, face_r, skin, NIGHT, 3)
	if chosen:
		var mark := p + Vector2(36, 34) * (radius / HEX_RADIUS)
		ui.draw_circle(mark, 17 * (radius / HEX_RADIUS), NIGHT, true, -1, true)
		ui.draw_circle(mark, 14 * (radius / HEX_RADIUS), LEMON, true, -1, true)
		ui.draw_polyline(PackedVector2Array([mark + Vector2(-8, 0), mark + Vector2(-2, 6), mark + Vector2(8, -6)]), NIGHT, 4, true)


func _seat(ui, f: Game.Fighter) -> void:
	var root = ui.root
	var mine: bool = root.me == f.id
	var pos: Vector2 = SEATS[f.id]
	var size_px := Vector2(160, 156)
	var rim := LEMON if mine else (AQUA if f.human else Color("72a9df"))
	if not f.active:
		rim = Color("845374")
	ui.box(pos + Vector2(0, 7), size_px + Vector2(8, 8), SLOT_SHADOW, 29)
	ui.box(pos, size_px + Vector2(8, 8), SLOT_SHADOW, 29)
	ui.box(pos, size_px, NIGHT, 25, 4, rim)
	var number := pos + Vector2(-53, -51)
	if not f.active:
		ui.box(pos, Vector2(142, 138), Color("302342"), 18)
		for d in [Vector2(1, 1), Vector2(1, -1)]:
			var a: Vector2 = pos - Vector2(0, 8) - d * 29
			var b: Vector2 = pos - Vector2(0, 8) + d * 29
			ui.draw_line(a, b, Color("ff4356"), 17, true)
			ui.draw_circle(a, 8.5, Color("ff4356"), true, -1, true)
			ui.draw_circle(b, 8.5, Color("ff4356"), true, -1, true)
		ui.text("未开放", pos + Vector2(0, 49), 17, Color("ff9eae"))
		return
	var skin: int = ui.portrait_skin(f.id)
	var tint := Visuals.tint(skin)
	ui.box(pos + Vector2(0, -16), Vector2(142, 105), tint.lerp(NIGHT, .60 if f.human else .78), 17)
	ui.draw_colored_polygon(PackedVector2Array([pos + Vector2(-70, -40), pos + Vector2(-37, -68), pos + Vector2(7, -68), pos + Vector2(-70, 4)]), Color(PAPER, .08))
	ui.face(pos + Vector2(0, -13), 39, skin, SLOT_SHADOW, 3)
	ui.box(number, Vector2(31, 28), rim, 8)
	ui.text(str(f.id + 1), number - Vector2(0, 1), 17, NIGHT, 0, INK, true)
	var tag := pos + Vector2(42, -52)
	var token: int = root.room.kick_token(f.id) if root.page == "lobby" and f.human and not mine else 0
	if token > 0:
		var key := "kick:%d:%d" % [f.id, token]
		ui.hits[key] = Rect2(tag - Vector2(31, 18), Vector2(62, 36))
		var hot: bool = ui.hovered == key or ui.pressed == key
		var accent := Color("ff95a1")
		ui.box(tag, Vector2(57, 30), accent if hot else Color("411e3c"), 11, 2, accent)
		ui.text("踢出", tag - Vector2(0, 1), 16, NIGHT if hot else accent, 0, INK, true)
	else:
		var role := "你" if mine else ("玩家" if f.human else "电脑")
		ui.box(tag, Vector2(51, 26), NIGHT, 9)
		ui.text(role, tag - Vector2(0, 1), 15, rim)
	if f.human and root.page == "lobby":
		var leader: bool = f.id == root.room.owner_slot
		var ready: bool = root.room.is_ready(f.id)
		var badge := pos + Vector2(0, 25)
		var color := LEMON if leader else (AQUA if ready else ICE)
		ui.box(badge, Vector2(82, 25), NIGHT, 11, 2, color)
		ui.text("房主" if leader else ("已准备" if ready else "未准备"), badge - Vector2(0, 1), 15, color)
	ui.fitted(root.player_name(f.id), pos + Vector2(0, 54), 142, 20, LEMON if mine else PAPER, 0, mine)


func draw_lobby(ui, can_start: bool) -> void:
	var root = ui.root
	var game: Game = root.game
	var skin: int = ui.portrait_skin(root.me)
	var solo: bool = root.page == "select"
	var hero_count := Game.hero_count()
	_arcade_stage(ui)
	_hero_spotlight(ui, skin, solo, can_start)
	if not solo:
		_room_ticket(ui, root.room.mode == Room.HOST)
	else:
		var hex: bool = root.game_mode == Game.Mode.HEXTECH
		ui.box(Vector2(636, 63), Vector2(246 if hex else 214, 52), NIGHT, 21, 2, Color("c78bff") if hex else Color("548ada"))
		ui.text("海克斯乱斗" if hex else "单人乱斗", Vector2(593, 62), 21, LEMON if hex else PAPER, 0, INK, true)
		ui.text("%d 人" % root.player_count, Vector2(710 if hex else 695, 62), 21, AQUA)
	for f in game.players:
		_seat(ui, f)
	for i in hero_count:
		_hero_hex(ui, i, i == skin, hero_count)
	ui.text("选择你的英雄", Vector2(916, 240), 25, PAPER, 0, INK, true)
	for i in 4:
		var at := Vector2(916 + [-168, -117, 117, 168][i], 240)
		var key: String = ["prev", "next", "hero_up", "hero_down"][i]
		ui.hits[key] = Rect2(at - Vector2(24, 23), Vector2(48, 46))
		ui.box(at, Vector2(44, 40), LEMON if ui.hovered == key else Color("34538b"), 12, 2, Color("719fd1"))
		ui.text(["A", "D", "W", "S"][i], at, 21, NIGHT if ui.hovered == key else PAPER, 0, INK, true)
	var note := "点击头像切换   ·   回车开始"
	if not solo:
		var room: Room = root.room
		var guests := Room.count_seats(room.needs_ready())
		if guests == 0:
			note = "空位由电脑补齐   ·   回车开始"
		else:
			var hint := "等待玩家准备" if room.leads_room() else "回车准备"
			if room.all_ready():
				hint = "回车开始" if room.leads_room() else "等待房主开始"
			elif room.is_ready(root.me):
				hint = "更换角色将取消准备"
			note = "已准备 %d / %d   ·   %s" % [Room.count_seats(room.ready_mask), guests, hint]
	var status: String = root.status.replace("\n", " ")
	ui.fitted(status if status != "" else note, Vector2(916, 566), 416, 20, LEMON if status != "" else ICE)

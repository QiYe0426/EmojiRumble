extends RefCounted
## In-match HUD renderer: battle roster, personal damage ring, radar/storm map,
## live standings table, crosshair & punch rings, action meters, sweep replay,
## and victory banner.

const VortexView = preload("res://scripts/objects/vortex_view.gd")
const Game = preload("res://scripts/sim/match.gd")
const HexTournament = preload("res://scripts/sim/hex_tournament.gd")
const AugmentRegistry = preload("res://scripts/sim/augments/augment_registry.gd")
const AugmentCatalog = preload("res://scripts/sim/augments/catalog.gd")
const AugmentDraftView = preload("res://scripts/ui/augment_draft_view.gd")
const Face = preload("res://scripts/fighter/fighter_view.gd")
const Visuals = preload("res://scripts/fighter/hero_visual_registry.gd")
const IceProjection = preload("res://scripts/guides/ice_projection.gd")
const Pick = preload("res://scripts/sim/ability_target.gd")
const Room = preload("res://scripts/net/room.gd")
const LocalControls = preload("res://scripts/app/local_controls.gd")

const IslandSkin = preload("res://scripts/ui/island_skin.gd")
const INK := IslandSkin.INK
const PAPER := IslandSkin.PAPER
const LEMON := IslandSkin.LEMON
const AQUA := IslandSkin.AQUA
const CORAL := IslandSkin.CORAL
const SHADE := IslandSkin.SHADE
const NIGHT := Color("0e1940")
const ICE := Color("addefa")
const SLOT_SHADOW := Color("080f30")
const C := Vector2(720, 405)
const MAP_CENTER := Vector2(1286, 153)
const MAP_RADIUS := 118.0
const RANK_BANNER_X := 864.0
const ACTION_Y := 740.0
const PUNCH_FOCUS_TIME := .16
const PUNCH_FADE_TIME := .10


class PunchMark:
	var entered: float
	var left := 0.
	var hit_pause := false

	func acquire(now: float) -> void:
		# A real re-entry always starts wide, even during the previous fade.
		# Brief hit stop during a combo isn't a new approach.
		if not hit_pause or now - left >= PUNCH_FADE_TIME:
			entered = now
		left = -1.

	func fade(now: float, paused: bool) -> float:
		if left < 0.:
			left = now
			hit_pause = paused
		var remaining := maxf(0., 1. - (now - left) / PUNCH_FADE_TIME)
		return .76 * remaining * remaining

	func progress(now: float) -> float:
		# Freeze the size when a target leaves mid-animation.
		return clampf(((left if left >= 0. else now) - entered) / PUNCH_FOCUS_TIME, 0., 1.)


var _stealth_edge: ImageTexture
var _punch_glow: GradientTexture2D
var _punch_marks: Dictionary[int, PunchMark] = {}
var _radar_paint := ShaderMaterial.new()
var _fields := PackedVector4Array()


func draw_storm_map(ui, game: Game, id: int) -> void:
	var root = ui.root
	var center := Pick.CENTER
	var r := Pick.RADIUS
	var angle: float = root.storm_angle
	var cursor: Vector2 = root.storm_cursor
	var valid := Pick.map_point(cursor, angle).is_finite()
	var violet := Color("ca9bff")
	var projection := Transform2D(angle, center).scaled_local(Vector2.ONE * r / Game.Terrain.RADIUS)
	ui.draw_rect(Rect2(Vector2.ZERO, C * 2.), Color(.028, .019, .107, .88))
	ui.draw_circle(center, r + 12., Color("38255c"), true, -1, true)
	ui.draw_circle(center, r + 6., violet, false, 2.5, true)
	ui.draw_set_transform(center, angle)
	ui.draw_texture_rect(ui.map_texture, Rect2(-Vector2.ONE * r, Vector2.ONE * r * 2.), false)
	ui.draw_set_transform(Vector2.ZERO, 0.)
	var reach := r * Game.VORTEX_RADIUS / Game.Terrain.RADIUS
	for g in game.players:
		if g.active and g.vortex_left > 0.:
			ui.draw_circle(projection * Vector2(g.vortex_center.x, g.vortex_center.z), reach, Color(.16, .04, .28, .5), true, -1, true)
	if valid:
		ui.draw_circle(cursor, reach, Color(.19, .04, .37, .53), true, -1, true)
		ui.draw_circle(cursor, reach, Color("562b83"), false, 6., true)
		ui.draw_circle(cursor, reach, Color("efdeff"), false, 2., true)
		for i in 24:
			var a: float = i * TAU / 24. + root.t * .18
			ui.draw_arc(cursor, reach - 8., a, a + .16, 8, violet, 3., true)
	for g in game.players:
		if not g.active or g.dead > 0. or g.id == id or g.stealth > 0. or not game.visible_to(game.players[id], g.p):
			continue
		var at := projection * Vector2(g.p.x, g.p.z).limit_length(Game.Terrain.RADIUS)
		ui.face(at, 13., g.skin, INK, 3.)
	var own := game.players[id].p
	var marker := projection * Vector2(own.x, own.z).limit_length(Game.Terrain.RADIUS)
	ui.face(marker, 17., game.players[id].skin, LEMON, 3.)
	ui.text("我", marker + Vector2(0, 33), 18, LEMON, 4)
	if valid:
		ui.draw_circle(cursor, 7., PAPER, false, 2., true)
		for v: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			ui.draw_line(cursor + v * 10., cursor + v * 19., PAPER, 2.5, true)
	ui.text("黑色龙卷风", Vector2(720, 48), 38, PAPER, 5, Color("361d62"), true)
	ui.text("持续 %d 秒    ·    风暴中心视野 %d 米    ·    小恶魔免疫" % [Game.VORTEX_DURATION, Game.VORTEX_SIGHT], Vector2(720, 88), 19, violet, 3)
	ui.box(Vector2(720, 757), Vector2(464, 54), Color("271943"), 26, 2, violet)
	ui.text("左键放置" if valid else "请选择岛内位置", Vector2(615, 756), 21, LEMON if valid else CORAL)
	ui.text("右键 / Esc 取消", Vector2(816, 756), 21, PAPER)


# Shade the baked terrain in world coordinates, independently of the camera.
# The landing aid affects only terrain. Markers use full 3D sight lines.
const RADAR := """
shader_type canvas_item;
render_mode unshaded;
""" + VortexView.SAND_GLSL + """
uniform float island;
uniform float reach;
uniform float landing;
uniform vec2 focus;
uniform vec2 viewer;
uniform bool immune;
uniform bool airborne;
void fragment() {
	vec2 uv = UV * 2. - 1.;
	if (dot(uv,uv) > 1.) discard;
	vec2 p = focus + uv * reach;
	vec4 ground = texture(TEXTURE, p / (2. * island) + .5);
	// Zooming at the shore can sample beyond the map texture. Never
	// stretch the clamped coastal texels into a false landing surface.
	float land = 1. - smoothstep(island-.06, island+.06, length(p));
	vec3 paint = mix(vec3(.11,.41,.76), ground.rgb, ground.a * land);
	if (count > 0) {
		float border = 0.;
		float drift = 0.;
		for (int i = 0; i < 6; i++) {
			if (i >= count) break;
			float d = radius - distance(p, fields[i].xy);
			border = max(border, 1. - smoothstep(.04,.32,abs(d)*island/reach));
			drift = max(drift, smoothstep(0.,edge_width,d));
		}
		float dust = immune ? 0. : sand_depth(vec3(viewer.x,0.,viewer.y),vec3(p.x,0.,p.y));
		float fade = sand_opacity(dust);
		if (airborne) fade = mix(min(fade,.18),fade,smoothstep(landing,landing+1.,distance(viewer,p)));
		paint = mix(paint, vec3(.36,.14,.53), drift * (immune ? .46 : .08));
		paint = mix(paint, vec3(.15,.075,.28), fade);
		paint = mix(paint, vec3(.86,.69,1.), border*.88);
	}
	COLOR = vec4(paint,1.);
}
"""


func setup_radar(radar: Sprite2D, terrain: ImageTexture) -> void:
	radar.texture = terrain
	radar.position = MAP_CENTER
	radar.scale = Vector2.ONE * (2. * MAP_RADIUS / terrain.get_width())
	radar.show_behind_parent = true
	radar.hide()
	_fields.resize(Game.COUNT)
	_radar_paint.shader = Shader.new()
	_radar_paint.shader.code = RADAR
	_radar_paint.set_shader_parameter("radius", Game.VORTEX_RADIUS)
	_radar_paint.set_shader_parameter("edge_width", Game.VORTEX_EDGE)
	_radar_paint.set_shader_parameter("island", Game.Terrain.RADIUS)
	_radar_paint.set_shader_parameter("dense_range", Game.VORTEX_DENSE)
	_radar_paint.set_shader_parameter("extinction", Game.VORTEX_EXTINCTION)
	_radar_paint.set_shader_parameter("sight", Game.VORTEX_SIGHT)
	_radar_paint.set_shader_parameter("landing", Game.VORTEX_LANDING_SIGHT)
	radar.material = _radar_paint


static func _marker_alpha(game: Game, viewer: Game.Fighter, point: Vector3) -> float:
	return 1. - Game.sand_opacity(game.sand_depth(viewer, point))


func _radar(ui, game: Game, id: int) -> void:
	var viewer := game.players[id]
	var ahead: Vector3 = ui.root.view_forward()
	var angle := -atan2(ahead.x, -ahead.z)
	var here := Vector2(viewer.p.x, viewer.p.z)
	var immune := viewer.skin == Game.HeroRegistry.Id.DEVIL
	var count := 0
	var penetration := 0.
	for g in game.players:
		if not g.active or g.vortex_left <= 0.:
			continue
		var center := Vector2(g.vortex_center.x, g.vortex_center.z)
		_fields[count] = Vector4(center.x, center.y, 1., 1.)
		penetration = maxf(penetration, Game.VORTEX_RADIUS - here.distance_to(center))
		count += 1
	# Zoom progressively when surrounded, keeping room for a readable landing.
	var zoom := 0. if immune else smoothstep(Game.VORTEX_DENSE, Game.VORTEX_SIGHT + Game.VORTEX_EDGE, penetration)
	var reach := lerpf(Game.Terrain.RADIUS, Game.VORTEX_SIGHT * 1.5, zoom)
	var focus := here * zoom
	ui.radar.rotation = angle
	_radar_paint.set_shader_parameter("count", count)
	_radar_paint.set_shader_parameter("reach", reach)
	_radar_paint.set_shader_parameter("focus", focus)
	if count > 0:
		_radar_paint.set_shader_parameter("fields", _fields)
		_radar_paint.set_shader_parameter("viewer", here)
		_radar_paint.set_shader_parameter("immune", immune)
		_radar_paint.set_shader_parameter("airborne", not viewer.grounded)
	var projection := Transform2D(angle, MAP_CENTER).scaled_local(Vector2.ONE * MAP_RADIUS / reach).translated_local(-focus)
	ui.draw_circle(MAP_CENTER, MAP_RADIUS + 4., INK, false, 9., true)
	ui.draw_circle(MAP_CENTER, MAP_RADIUS + 2., Color("b4efff").lerp(Color("ca9bff"), zoom), false, 4., true)
	if not viewer.grounded and zoom > 0.:
		var landing := MAP_RADIUS * Game.VORTEX_LANDING_SIGHT / reach
		var rim := .55 * zoom * smoothstep(0., 8., MAP_RADIUS - (projection * here).distance_to(MAP_CENTER) - landing)
		ui.draw_circle(projection * here, landing, Color(PAPER, rim), false, 1.5, true)
	for pad: Vector2 in Game.Terrain.PADS:
		var alpha := _marker_alpha(game, viewer, Vector3(pad.x, .1, pad.y))
		var at := projection * pad
		if alpha <= 0. or at.distance_to(MAP_CENTER) > MAP_RADIUS:
			continue
		ui.draw_circle(at, 7, Color(INK, alpha), true, -1, true)
		ui.draw_circle(at, 5.8, Color(AQUA, alpha), false, 1.9, true)
		ui.draw_polyline(PackedVector2Array([at + Vector2(-3, 1.6), at - Vector2(0, 1.8), at + Vector2(3, 1.6)]), Color(AQUA, alpha), 1.9, true)
	for d in game.drops:
		if d.delay > 0.: continue
		var alpha := _marker_alpha(game, viewer, d.p)
		var at := projection * Vector2(d.p.x, d.p.z)
		if alpha > 0. and at.distance_to(MAP_CENTER) <= MAP_RADIUS:
			ui.map_item(at, d.kind, 1., alpha)
	var p := viewer.p
	var origin := MAP_CENTER + (projection * here - MAP_CENTER).limit_length(MAP_RADIUS)
	for g in game.players:
		if not g.active or g.dead > 0 or g.id == id or g.stealth > 0.:
			continue
		var alpha := _marker_alpha(game, viewer, g.p)
		var pos := projection * Vector2(g.p.x, g.p.z).limit_length(Game.Terrain.RADIUS)
		if alpha <= 0. or pos.distance_to(MAP_CENTER) > MAP_RADIUS + .01:
			continue
		# Keep a five-pixel marker distinct over its dark outline as both fade.
		alpha += .28 * alpha * (1. - alpha)
		var face := Vector2(g.facing.x, g.facing.z).rotated(angle).normalized()
		if face.is_zero_approx():
			face = Vector2.UP
		var wing := face.orthogonal() * 5.2
		var base := pos + face * 3.1
		var accent := Color(Face.tint(g.skin), alpha)
		ui.draw_colored_polygon(PackedVector2Array([base - wing, pos + face * 13.1, base + wing]), Color(INK, alpha))
		ui.draw_circle(pos, 7.1, Color(INK, alpha), true, -1, true)
		ui.draw_colored_polygon(PackedVector2Array([base - wing * .63, pos + face * 11.1, base + wing * .63]), Color(PAPER, alpha))
		ui.draw_circle(pos, 5.1, accent, true, -1, true)
		if g.p.distance_to(p) < 4.4 and ahead.dot(g.p - p) < -0.35:
			var direction := Vector2(g.p.x - p.x, g.p.z - p.z).rotated(angle).normalized()
			var marker := Vector2(720, 515) + direction * 146
			var edge := direction.orthogonal() * 11
			ui.draw_colored_polygon(PackedVector2Array([marker + direction * 18, marker - edge, marker + edge]), Color(INK, alpha))
			ui.draw_colored_polygon(PackedVector2Array([marker + direction * 13, marker - edge * 0.69 + direction * 2, marker + edge * 0.69 + direction * 2]), accent)
	var tip := PackedVector2Array([origin + Vector2(0, -12), origin + Vector2(9, 9), origin + Vector2(0, 5), origin + Vector2(-9, 9)])
	ui.draw_colored_polygon(tip, LEMON)
	tip.append(tip[0])
	ui.draw_polyline(tip, INK, 2.6, true)
	ui.draw_line(origin + Vector2(0, -7), origin + Vector2(0, 1), PAPER, 2.2, true)


func _overhead(ui, f: Game.Fighter, at: Vector2, occupied: Array[Rect2], valid: bool, locked: bool, finish: bool, alpha: float, highlighted: bool = false) -> void:
	var root = ui.root
	# Bound the palette used by the shared StyleBoxFlat cache.
	var ink := Color(INK, snappedf(alpha, .05))
	var yellow := Color(LEMON, ink.a)
	var status: String = ui.control_status(f)
	var tone := LEMON
	if status != "":
		tone = ui.control_tint(f)
	elif Game.armored(f):
		status = "霸体"
	elif f.skin == 3 and f.cast_pending:
		status = "蓄力"
		tone = AQUA
	elif f.poisoned > 0:
		status = "中毒"
		tone = Color("cdff50")
	var title: String = root.player_name(f.id) if f.human else ""
	var percent := "%d%%" % f.hp
	var flash := smoothstep(0.18, 0.44, ui.pulse[f.id])
	var fs := 21 + roundi(flash * 5)
	var pct_width := maxf(61, -2.0 * ui.text_offset(percent, fs, true).x + 18) + (60 if finish else 0)
	var width := maxf(pct_width, minf(136, -2.0 * ui.text_offset(title, 17).x))
	if status != "":
		width = maxf(width, 90)
	var size_px := Vector2(width + 12, 36 + 23 * int(title != "") + 23 * int(status != ""))
	var plate := Rect2(at - Vector2(size_px.x * 0.5, size_px.y - 8), size_px)
	plate.position.x = clampf(plate.position.x, 6, 1434 - size_px.x)
	for i in occupied.size():
		var moved := false
		for prev in occupied:
			if plate.intersects(prev):
				plate.position.y = prev.position.y - size_px.y - 1
				moved = true
		if not moved:
			break
	if plate.position.y < 0:
		plate.position.y = maxf(0, at.y - size_px.y + 8)
	occupied.append(plate)
	var p := Vector2(plate.get_center().x, plate.end.y - 18)
	if plate.end.y < at.y - 5:
		ui.draw_line(at - Vector2(0, 5), Vector2(at.x, plate.end.y), Color(PAPER, .68 * alpha), 1.5, true)
	ui.box(p, Vector2(pct_width, 32), ink, 15, 3 if highlighted else (2 if valid else 0), Color(AQUA if highlighted else (LEMON if locked else CORAL), ink.a))
	ui.text(percent, p - Vector2(30 if finish else 0, 1), fs, Color(ui.percent_color(f), alpha), 0, ink, true)
	if finish:
		var chip := p + Vector2(pct_width * .5 - 33, 0)
		ui.box(chip, Vector2(58, 24), Color("ff8b81", ink.a), 11)
		ui.text("%d/100" % root.game.players[root.me].hunt_damage[f.id], chip - Vector2(0, 1), 15, Color(NIGHT, alpha), 0, ink, true)
	if title != "":
		ui.fitted(title, p - Vector2(0, 29), 136, 17, Color(PAPER, alpha), 5)
	if status != "":
		ui.text(status, Vector2(p.x, plate.position.y + 11), 18, Color(tone, alpha), 5, ink)
	if f.power > 0.14:
		ui.box(p + Vector2(0, 17), Vector2((pct_width - 12) * f.power, 4), Color("ff9b24", ink.a), 2)
	if f.bolt > 0:
		ui.map_item(p + Vector2(pct_width * 0.5 + 9, -15), Game.BOLT, 1., alpha)
	if locked:
		for sign_x in [-1, 1]:
			var side := p + Vector2((pct_width * 0.5 + 11) * sign_x, 0)
			ui.draw_colored_polygon(PackedVector2Array([side + Vector2(0, -8), side + Vector2(0, 8), side - Vector2(9 * sign_x, 0)]), ink)
			ui.draw_colored_polygon(PackedVector2Array([side + Vector2(0, -5), side + Vector2(0, 5), side - Vector2(6 * sign_x, 0)]), yellow)


func _slot(ui, game: Game, f: Game.Fighter, status: String) -> void:
	var root = ui.root
	var special := Vector2(C.x, ACTION_Y)
	if f.held == Game.BOMB and f.dead <= 0:
		var spot := Vector2(1266, ACTION_Y)
		var hint := "高抛 · 二次弹跳" if root.throw_distance() >= Game.HIGH_THROW else "低抛 · 贴地滚动"
		ui.box(spot, Vector2(282, 86), INK, 24)
		ui.box(spot + Vector2(-90, 0), Vector2(56, 54), LEMON, 15)
		ui.fitted(root.controls.primary("use"), spot + Vector2(-90, 0), 48, 28, INK, 0, true)
		var remaining := maxf(.0, Game.BOMB_FUSE - f.bomb_age)
		ui.text("投掷  %.1f 秒" % maxf(.1, remaining), spot + Vector2(32, -16), 23, CORAL if remaining < 1.5 else PAPER)
		var width := 238. * remaining / Game.BOMB_FUSE
		ui.draw_line(spot + Vector2(-119, 35), spot + Vector2(-119 + width, 35), CORAL if remaining < 1.5 else LEMON, 4., true)
		ui.fitted(hint, spot + Vector2(32, 15), 185, 17, Color("b6e4ff"))
	var cloaked := f.stealth > 0. and f.dead <= 0.
	var blink := f.ice_steps > 0
	var storm := Game.vortex_ready(f)
	var in_wind := Game.vortex_dash(f)
	var ready := f.ledge == 0 and f.frozen <= 0. and ((f.skill_cd <= 0 and (f.vortex_left <= 0 or in_wind)) or storm or blink)
	var aiming: bool = root.preview_skin == f.skin or (f.skin == 3 and f.cast_pending)
	var rim := Color("d3a1ff") if cloaked or storm or f.vortex_left > 0. else (AQUA if aiming or blink else Color("43648c"))
	ui.box(special + Vector2(0, 4), Vector2(282, 86), SLOT_SHADOW, 23)
	ui.box(special, Vector2(282, 86), Color("361d62") if cloaked else INK, 23, 2, rim)
	ui.box(special + Vector2(-90, 0), Vector2(56, 54), Face.tint(f.skin).lightened(0.23) if ready else Color("365573"), 15)
	ui.fitted(root.controls.primary("skill"), special + Vector2(-90, 0), 48, 28, INK if ready else PAPER, 0, true)
	if f.skin == 1 and f.vortex_left <= 0.:
		for i in Game.VORTEX_COST:
			var pip := special + Vector2(-88 + i * 44, -43)
			ui.box(pip, Vector2(39, 11), Color("eca9ff") if i < f.devil_energy else Color("53628f"), 5, 2, INK)
	var hero_def = Game.hero(f.skin)
	if f.frozen > 0. or f.ledge != 0:
		var title: String = "黑色龙卷风" if storm else ("冰闪  ×%d" % f.ice_steps if blink else hero_def.skill_name)
		ui.text(title, special + Vector2(30, -12), 23, PAPER)
		ui.fitted("抓边中 · 不能使用" if f.ledge != 0 else "冻结中 · 不能使用", special + Vector2(30, 16), 186, 17, ICE)
		_slot_status(ui, game, f, status)
		return
	if storm or f.vortex_left > 0. or blink:
		var title := "黑色龙卷风"
		var caption := "能量已满  ·  打开地图"
		if blink:
			title = "冰闪  ×%d" % f.ice_steps
			caption = ("准星落地" if root.step_spot.is_finite() else "请瞄准岛内") + "  ·  %.1f 秒" % f.skill_cd
		elif not storm:
			title = "风暴  %.1f 秒" % f.vortex_left
			caption = "返回风暴内冲刺" if not in_wind else ("松开穿墙冲刺" if aiming else ("穿墙冲刺  ·  就绪" if ready else "穿墙冲刺  ·  %.1f 秒" % f.skill_cd))
		ui.text(title, special + Vector2(30, -12), 23, LEMON if ready else PAPER)
		ui.fitted(caption, special + Vector2(30, 16), 186, 17, rim)
		_slot_status(ui, game, f, status)
		return
	if cloaked:
		ui.text("隐身  %.1f 秒" % maxf(.1, f.stealth), special + Vector2(30, -15), 23, PAPER, 0, INK, true)
		var prompt := "松开 %s · 穿墙冲刺" if root.preview_skin == 1 else "按住 %s · 查看范围"
		ui.fitted(prompt % root.controls.primary("skill"), special + Vector2(30, 13), 184, 18, Color("e5caff"))
		var extent := 238. * clampf(f.stealth / Game.STEALTH_TIME, 0., 1.)
		ui.draw_line(special + Vector2(-119, 33), special + Vector2(-119 + extent, 33), Color("d6a1ff"), 4., true)
		_slot_status(ui, game, f, status)
		return
	ui.text(hero_def.skill_name, special + Vector2(30, -12), 23, LEMON if ready else PAPER)
	if f.skin == 3 and f.cast_pending:
		var freeze := Game.ice_duration(f.ice_charge)
		var hint_ice := "松开减速 50%" if freeze <= 0. else "松开冻结 %.1f 秒" % freeze
		ui.fitted(hint_ice, special + Vector2(30, 16), 186, 18, AQUA)
	elif root.preview_skin == f.skin:
		ui.fitted("松开 %s 释放" % root.controls.primary("skill"), special + Vector2(30, 16), 186, 18, AQUA)
	elif f.cast_pending:
		var progress := clampf((f.cast_length - f.cast) / maxf(hero_def.cast_delay, 0.001), 0., 1.)
		ui.box(special + Vector2(30, 16), Vector2(130, 8), Color("365573"), 4)
		if progress > 0:
			ui.box(special + Vector2(-35 + 65 * progress, 16), Vector2(130 * progress, 8), LEMON, 4)
	else:
		var detail := "就绪" if ready else "%.1f 秒" % maxf(.1, f.skill_cd)
		if f.skin == 0:
			detail += "  ·  撞墙晕眩 1 秒"
		elif f.hunt > 0.:
			detail = "斩杀窗口 %.1f 秒" % f.hunt
		elif ready and f.skin == 1:
			detail = "隐身 %d 秒 · 再按穿墙" % Game.STEALTH_TIME
		elif ready and f.skin == 3:
			detail = "点按减速 · 长按冻结"
		elif ready and f.skin == 2 and (Game.hard_controlled(f) or f.hitstop > 0.):
			detail = "可反击"
		ui.fitted(detail, special + Vector2(30, 16), 186, 17, Color("b6e4ff"))
	_slot_status(ui, game, f, status)


func _slot_status(ui, game: Game, f: Game.Fighter, status: String) -> void:
	var root = ui.root
	if f.dead > 0:
		return
	if f.combo_left > 0 and f.combo >= 2:
		ui.text("%d 连击！" % f.combo, Vector2(138, 343), 32, LEMON, 8, INK, true)
	if f.poisoned > 0:
		ui.text("中毒  +7%", Vector2(166, 303), 24, Color("c6ff34"), 6, INK, true)
	if f.ledge != 0:
		if f.ledge == 1:
			var controls: LocalControls = root.controls
			var jump := controls.primary("jump")
			var separate := controls.ledge_mode == LocalControls.LedgeMode.SEPARATE
			var left := maxf(0., Game.HANG_LIMIT - f.hang_elapsed)
			var tone := LEMON if left <= .4 else AQUA
			var hint := "%s 翻越" % jump
			if separate:
				hint = ("松开再按 %s 翻越" if controls.down("forward") else "%s 翻越") % controls.primary("forward")
			if f.wall_kick_used:
				hint += "  ·  蹬墙已用"
			elif Game.Cover.kick_clear(f.p, f.facing):
				if separate:
					hint += "  ·  %s 蹬墙（%s/%s 斜蹬）" % [jump, controls.primary("left"), controls.primary("right")]
				else:
					hint += "  ·  向外 + %s 蹬墙" % jump
			hint += "  ·  按住 %s 松手" % controls.primary("backward") if separate else "  ·  按住向外松手"
			ui.box(Vector2(720, 646), Vector2(552, 60), INK, 20, 2, tone)
			ui.fitted(hint, Vector2(720, 638), 516, 21, tone)
			ui.box(Vector2(720, 661), Vector2(500, 6), Color("365573"), 3)
			var width := 500. * clampf(left / Game.HANG_LIMIT, 0., 1.)
			if width > 0.:
				ui.box(Vector2(470 + width * .5, 661), Vector2(width, 6), tone, 3)
			if left <= .4:
				ui.text("即将滑落", Vector2(720, 596), 22, LEMON, 5, INK, true)
		return
	if f.wall_touch > 0. and not f.wall_kick_used and not f.charging and not Game.hard_controlled(f):
		var cue := Vector2(720, 650)
		ui.box(cue, Vector2(264, 46), INK, 20, 2, AQUA)
		ui.fitted("向外 + %s 蹬墙跳" % root.controls.primary("jump"), cue, 238, 22, AQUA)
		return
	if status != "" or f.stun > 0 or f.cast > 0.065 or f.cast_pending or f.diving or f.dive_recovery > 0:
		return
	if f.carrying >= 0 or game.nearby_ice(f, true):
		var throw_key: String = root.controls.primary("throw")
		var text_ice := throw_key + "   举起冰块"
		if f.carrying >= 0:
			text_ice = throw_key + "   投出冰块   %.1f s" % maxf(.1, game.players[f.carrying].frozen)
			_ice_path(ui, f)
		ui.box(Vector2(720, 650), Vector2(250, 46), INK, 20, 2, AQUA)
		ui.fitted(text_ice, Vector2(720, 650), 226, 22, AQUA)


func _ice_path(ui, f: Game.Fighter) -> void:
	var root = ui.root
	var aim: Vector3 = root.view_forward()
	var start := f.p + Vector3.UP * 1.90 + aim * 0.16
	var previous := start
	var v := Game.ice_velocity(aim)
	for i in range(2, 47, 2):
		var t := i / 60.0
		var pos := start + v * t - Vector3.UP * (Game.GRAVITY * 0.5 * t * (t + 1.0 / 60.0))
		if Game.Cover.occupied(pos) or pos.y < Game.Cover.floor_at(pos, previous.y + 0.08, 0.24):
			break
		previous = pos
		var center := pos + Vector3.UP
		if i > 4 and root.camera.is_position_in_frustum(center):
			var s: Vector2 = root.camera.unproject_position(center)
			ui.draw_circle(s, 5.0, INK, true, -1, true)
			ui.draw_circle(s, 3.3, AQUA, true, -1, true)


func _action_meter(ui, x: int, key: String, label: String, cooldown: float, duration: float,
		color: Color, active: bool = false) -> void:
	var center := Vector2(x, ACTION_Y + 5)
	var fill := 1.0 - clampf(cooldown / duration, 0., 1.)
	var lit := active or cooldown <= 0.
	var cap := center + Vector2(-33, -8)
	var cap_size := Vector2(52 if key.length() > 1 else 36, 32)
	ui.box(center + Vector2(0, 4), Vector2(146, 74), SLOT_SHADOW, 20)
	ui.box(center, Vector2(146, 74), INK, 20, 2, color if active else Color("48708a"))
	ui.box(cap + Vector2(0, 3), cap_size, color.darkened(.36) if lit else NIGHT, 10)
	ui.box(cap, cap_size, color if lit else Color("365571"), 10)
	ui.fitted(key, cap - Vector2(0, 1), cap_size.x - 6, 19, INK if lit else PAPER, 0, true)
	ui.text(label, center + Vector2(28, -8), 21, color if active else PAPER)
	var width := 70. if cooldown > 0. else 114.
	var start := center + Vector2(-57, 20)
	ui.box(start + Vector2(width * .5, 0), Vector2(width, 7), Color("40637d"), 4)
	if fill > 0.:
		ui.box(start + Vector2(width * fill * .5, 0), Vector2(width * fill, 7), color, 4)
	if cooldown > 0.:
		ui.text("%.1fs" % maxf(.1, cooldown), center + Vector2(39, 19), 16, PAPER)


func _match_point_stars(ui, p: Vector2, age: float) -> void:
	var at := p + Vector2(-35, -1)
	var pulse := sin(age * TAU / 2.1)
	ui.star_sprite(at + Vector2(5, -17), 7.2 + .9 * pulse, .28)
	ui.star_sprite(at + Vector2(-10, 13), 6.4 - .8 * pulse, -.28)
	ui.star_sprite(at + Vector2(8, 14), 5.6 + .65 * pulse, .15)
	ui.star_sprite(at, 14.5 + pulse, -.18 + .08 * pulse)
	ui.star(at + Vector2(-12, -12), 4. + 1.3 * sin(age * 7.), PAPER, -PI * .5, 4)
	ui.star(at + Vector2(14, -21), 3.3 + sin(age * 8.), PAPER, -PI * .5, 4)


func _roster_name(ui, s: String, p: Vector2, own: bool) -> void:
	const WIDTH := 103.
	var size_px := 17
	var width: float = -2. * ui.text_offset(s, size_px).x
	if width > WIDTH:
		size_px = maxi(14, floori(size_px * WIDTH / width))
		width = -2. * ui.text_offset(s, size_px).x
	ui.draw_set_transform(p, 0, Vector2(minf(1., WIDTH / maxf(1., width)), 1.))
	ui.text(s, Vector2.ZERO, size_px, LEMON if own else PAPER)
	ui.draw_set_transform(Vector2.ZERO, 0)


func _battle_roster(ui, game: Game, me: int) -> void:
	var root = ui.root
	var active_fighters: Array[Game.Fighter] = []
	for f in game.players:
		if f.active:
			active_fighters.append(f)
	var left := ceili(active_fighters.size() * .5)
	const STEP := 112.
	for side: int in [-1, 1]:
		var n := left if side < 0 else active_fighters.size() - left
		if n <= 0:
			continue
		var length := STEP * n
		var at := Vector2(C.x + side * (99. + length * .5), 61)
		ui.box(at, Vector2(length, 108), Color(INK, .92), 22, 2, INK)
		for i in n:
			var f := active_fighters[left - 1 - i if side < 0 else left + i]
			var p := Vector2(C.x + side * (155. + i * STEP), 37)
			if i > 0:
				var divider := p.x - side * STEP * .5
				ui.draw_line(Vector2(divider, 22), Vector2(divider, 100), Color(PAPER, .15), 1.)
			var own := f.id == me
			var out := f.dead > 0.
			var point := game.is_match_point(f)
			var rim: Color = LEMON if own or point else (CORAL if out else PAPER)
			if point:
				ui.draw_circle(p, 30., Color(LEMON, .24 + .07 * sin(root.t * 4.)), true, -1, true)
			ui.face(p, 24., f.skin, rim, 3. if own or point else 2.)
			if point:
				ui.portrait_glint(p, 24., ui.point_age[f.id])
			if out:
				ui.draw_circle(p, 24., Color(INK, .74), true, -1, true)
				var elapsed := 1. - clampf(f.dead / Game.KO_TIME, 0., 1.)
				ui.draw_arc(p, 25., -PI * .5, -PI * .5 + TAU * elapsed, 44, AQUA, 3., true)
				ui.text("%.1f" % maxf(.1, f.dead), p, 21, PAPER, 3, INK, true)
			if point:
				_match_point_stars(ui, p, ui.point_age[f.id])
			if own:
				var tag := p + Vector2(23, -17)
				ui.draw_circle(tag, 14., INK, true, -1, true)
				ui.draw_circle(tag, 12., LEMON, true, -1, true)
				ui.text("我", tag, 15, INK, 0, INK, true)
			_roster_name(ui, root.player_name(f.id), p + Vector2(0, 37), own)
			var badge := p + Vector2(0, 61)
			ui.box(badge, Vector2(100 if point else 78, 24), SLOT_SHADOW, 12, 2 if own else 0, rim)
			if point:
				var label := badge - Vector2(29, 0)
				ui.box(label, Vector2(42, 24), LEMON, 11)
				ui.text("赛点", label, 15, INK, 0, INK, true)
				badge.x += 20.
			if out:
				ui.text("复活中", badge, 15, Color("ffaaa6"), 0, INK, true)
			else:
				ui.fitted("%d%%" % f.hp, badge, 53. if point else 68., 19, ui.percent_color(f), 0, true)
	var clock_pos := Vector2(C.x, 42)
	var remaining := maxi(0, ceili(game.clock))
	var urgent := remaining <= 15
	ui.box(Vector2(C.x, 61), Vector2(186, 108), INK, 24)
	ui.box(clock_pos, Vector2(176, 60), LEMON if urgent else PAPER, 20)
	ui.text("%02d:%02d" % [floori(remaining / 60.), remaining % 60], clock_pos - Vector2(0, 1), 40, INK, 0, INK, true)
	var goal := "先得 %d 分获胜" % game.ruleset.target_score
	var tone: Color = AQUA
	if root.room.is_hextech() and game.ruleset.round_index > 0:
		var r_idx := game.ruleset.round_index
		var round_name := "终局大混战" if r_idx >= 3 else "第 %d/3 回合" % r_idx
		goal = "%s · %d 分" % [round_name, game.ruleset.target_score]
		if r_idx >= 3:
			tone = LEMON
	ui.fitted(goal, Vector2(C.x, 92), 168, 18, tone, 0, true)


func _ranking_hint(ui, game: Game) -> void:
	var root = ui.root
	var p := MAP_CENTER + Vector2(0, MAP_RADIUS + 39.)
	var active: bool = root.ranking_open
	ui.box(p, Vector2(166, 44), INK, 22, 2 if active else 0, AQUA)
	var cap := p + Vector2(-45, 1 if active else -1)
	if not active:
		ui.box(cap + Vector2(0, 3), Vector2(48, 26), Color("9bbcc9"), 8)
	ui.box(cap, Vector2(48, 26), AQUA if active else PAPER, 8)
	ui.text("Tab", cap, 17, INK, 0, INK, true)
	ui.text("松开收起" if active else "实时排行", p + Vector2(27, 0), 19, PAPER)
	if root.room.mode != Room.SINGLE:
		var total := 0
		for g in game.players:
			total += int(g.active and g.human)
		ui.text("联机  %d / %d" % [total, game.player_count], p + Vector2(0, 39), 18, PAPER, 5)


func draw_live_table(ui, game: Game, me: int) -> void:
	var root = ui.root
	var ordered := game.ranking()
	const ROW_STEP := 51.
	var height := 108. + ordered.size() * ROW_STEP
	var x := 297.
	var y := 330. - height * .5
	var center := Vector2(x, y + height * .5)
	ui.box(center + Vector2(0, 6), Vector2(542, height), SHADE, 25)
	ui.box(center, Vector2(542, height), Color("0e2244f2"), 25, 2, Color("59799c"))
	for i in 3:
		var h: float = [13., 24., 19.][i]
		ui.box(Vector2(57 + 10 * i, y + 44 - h * .5), Vector2(7, h), LEMON, 3)
	ui.text("实时排行", Vector2(153, y + 32), 26, PAPER, 0, INK, true)
	ui.text("先得 %d 分获胜" % game.ruleset.target_score, Vector2(477, y + 32), 17, AQUA)
	var header := y + 77.
	ui.draw_line(Vector2(46, y + 58), Vector2(548, y + 58), Color("365579"), 1.5)
	var muted := Color("b3cce8")
	ui.text("名次", Vector2(70, header), 16, muted)
	ui.text("玩家", Vector2(191, header), 16, muted)
	ui.text("得分", Vector2(329, header), 16, LEMON)
	ui.text("总伤害", Vector2(414, header), 16, muted)
	ui.text("受击", Vector2(508, header), 16, muted)
	const MEDALS := [LEMON, Color("e2edff"), Color("ffa573")]
	for i in ordered.size():
		var f := ordered[i]
		var own := f.id == me
		var row := y + 120. + ROW_STEP * i
		ui.box(Vector2(x, row), Vector2(514, 46), Color("25476a") if own else Color("1a3455"), 13, 2 if own else 0, AQUA)
		var rank_color: Color = MEDALS[i] if i < 3 else muted
		ui.text(str(i + 1), Vector2(70, row), 23, rank_color, 0, INK, true)
		ui.face(Vector2(117, row), 18., f.skin, LEMON if own else Color("95b4d4"), 2.)
		var name_text: String = root.player_name(f.id)
		ui.fitted(name_text, Vector2(205 if own else 218, row), 117 if own else 143, 19, PAPER)
		if own:
			ui.box(Vector2(277, row), Vector2(23, 23), AQUA, 8)
			ui.text("我", Vector2(277, row), 15, INK, 0, INK, true)
		if game.is_match_point(f):
			ui.box(Vector2(329, row), Vector2(65, 28), LEMON, 10)
			ui.text("%d 赛点" % f.score, Vector2(329, row), 16, INK, 0, INK, true)
		else:
			ui.text(str(f.score), Vector2(329, row), 23, LEMON, 0, INK, true)
		ui.fitted("%d%%" % f.damage, Vector2(414, row), 86, 20, PAPER, 0, true)
		if f.dead > 0.:
			ui.text("复活 %.1f" % maxf(.1, f.dead), Vector2(508, row), 16, CORAL)
		else:
			ui.fitted("%d%%" % f.hp, Vector2(508, row), 79, 19, ui.percent_color(f), 0, true)


func _personal_score(ui, game: Game, f: Game.Fighter, danger: bool) -> void:
	var at := Vector2(198, 734)
	ui.box(at + Vector2(0, 4), Vector2(350, 104), SLOT_SHADOW, 36)
	ui.box(at, Vector2(350, 104), INK, 36, 3 if danger else 2, CORAL if danger else Color("48708a"))
	ui.percent_ring(f, at - Vector2(119, 0))
	var punch := smoothstep(.18, .42, ui.pulse[f.id])
	ui.fitted("%d%%" % f.hp, at + Vector2(-15, -2. - punch * 3), 104, 43 + roundi(8 * punch), ui.percent_color(f), 0, true)
	ui.draw_line(at + Vector2(46, -26), at + Vector2(46, 26), Color("48708a"), 2., true)
	ui.fitted(ui.root.player_name(f.id), at + Vector2(108, -16), 108., 20, PAPER)
	var limit := maxi(1, game.ruleset.target_score)
	var step := 21.0 if limit >= 5 else 28.0
	var start_x := 108.0 - (limit - 1) * step * 0.5
	for i in limit:
		var pos := at + Vector2(start_x + i * step, 15)
		if i < f.score:
			ui.star_sprite(pos, 13., 0.)
		else:
			ui.star(pos, 10.8, Color("54758b"))
	if danger:
		ui.box(Vector2(96, 566), Vector2(142, 39), INK, 18, 2, CORAL)
		ui.face(Vector2(47, 566), 12, 2, LEMON, 1)
		ui.text("斩杀危险", Vector2(109, 565), 19, Color("ff958a"), 0, INK, true)


func _draw_own_augments(ui, f: Game.Fighter) -> void:
	if f.augments == null or f.augments.picked.is_empty():
		return
	AugmentCatalog.ensure_registered()
	for i in f.augments.picked.size():
		var aug_id := f.augments.picked[i]
		var def := AugmentRegistry.get_def(aug_id)
		if def == null:
			continue
		var pos := Vector2(114, 436 + i * 38)
		var accent := AQUA
		ui.box(pos, Vector2(184, 32), Color(NIGHT, 0.88), 14, 2, accent)
		var icon_c := Vector2(pos.x - 72, pos.y)
		ui.draw_circle(icon_c, 11, accent, true, -1, true)
		AugmentDraftView.draw_augment_icon(ui, def.code, icon_c, 8.5, accent)
		var extra := ""
		if aug_id == AugmentCatalog.Id.STATIC_GLOVES and i < f.augments.stacks.size():
			var st: int = f.augments.stacks[i]
			extra = " 满" if st >= 3 else " %d/3" % st
		elif aug_id == AugmentCatalog.Id.THORNS_SHIELD and i < f.augments.timers.size():
			extra = " 盾" if f.augments.timers[i] <= 0.0 else " %.0fs" % ceili(f.augments.timers[i])
		ui.fitted(def.title + extra, Vector2(pos.x + 12, pos.y - 1), 132, 16, LEMON if extra == " 满" or extra == " 盾" else PAPER, 0, true)


func _draw_spectate_overlay(ui, game: Game, watched: Game.Fighter) -> void:
	var root = ui.root
	var own_win: int = root.room.own_arena_winner(root.me)
	var top_msg := "本场已结束 · 正在观战另一场"
	if own_win >= 0:
		top_msg = "本场胜者：%s  ·  正在观战另一场" % root.player_name(own_win)
	ui.box(Vector2(C.x, 146), Vector2(540, 42), Color(NIGHT, 0.92), 20, 2, LEMON)
	ui.fitted(top_msg, Vector2(C.x, 145), 500, 21, LEMON, 0, true)

	var bar := Vector2(C.x, 738)
	ui.box(bar + Vector2(0, 4), Vector2(520, 84), SLOT_SHADOW, 30)
	ui.box(bar, Vector2(520, 84), Color(INK, 0.94), 30, 3, AQUA)
	ui.face(bar - Vector2(204, 0), 28, watched.skin, LEMON, 3)
	ui.fitted("观战视角  ·  " + root.player_name(watched.id), bar + Vector2(-46, -15), 250, 22, PAPER, 0, true)
	ui.text("%d%%" % watched.hp, bar + Vector2(132, -15), 24, ui.percent_color(watched), 0, INK, true)
	var limit := maxi(1, game.ruleset.target_score)
	for i in limit:
		ui.star(bar + Vector2(182 + i * 22, -15), 9.0, LEMON if i < watched.score else Color("506e94"))
	ui.text("点击左键 / 按空格切换视角", bar + Vector2(12, 18), 18, AQUA)


func _announcement(ui) -> void:
	var root = ui.root
	var who: int = root.announcement_actor
	var score: int = root.announcement_points
	var elapsed: float = root.announcement_duration - root.announcement_time
	var entry := smoothstep(0.0, 0.13, elapsed)
	var exit := smoothstep(0.0, 0.13, root.announcement_time)
	var reveal := minf(entry, exit)
	var x := RANK_BANNER_X if root.ranking_open else C.x + (1 - entry) * 74
	var center := Vector2(x, 155. - (1 - reveal) * 190.)
	var win: bool = score >= root.game.ruleset.target_score
	var tint := LEMON if win or score == 1 else Color("ff9060")
	var size_px := 33 if win else 29
	var width: float = -2.0 * ui.text_offset(root.announcement, size_px, true).x
	var extra := clampf((width - 228) * .5, 0, 68 if root.ranking_open else 118)
	var p := PackedVector2Array([center + Vector2(-188 - extra, -31), center + Vector2(198 + extra, -31), center + Vector2(169 + extra, 31), center + Vector2(-216 - extra, 31)])
	ui.draw_colored_polygon(p, INK)
	ui.draw_line(center + Vector2(-214 - extra, 31), center + Vector2(169 + extra, 31), tint, 5, true)
	ui.face(center + Vector2(-158 - extra, 0), 28, root.game.players[who].skin, tint, 3)
	ui.fitted(root.announcement, center + Vector2(0, -1), 228 + extra * 2, size_px, tint, 0, true)
	ui.star(center + Vector2(143 + extra, 0), 16 + 5 * sin(PI * entry), tint, -PI / 2 + 0.4 * (1 - entry))
	for side in [-1, 1]:
		var flare := 1 - smoothstep(0.17, 0.51, elapsed)
		if flare > 0.01:
			ui.star(center + Vector2(side * (204 + extra + 29 * (1 - flare)), -13 * side), 14 * flare, PAPER, 0, 4)


func _crosshair(ui, f: Game.Fighter, compact: bool) -> void:
	var root = ui.root
	var charging := f.skin == 3 and f.cast_pending
	var sight: Vector2 = root.sight_pixel()
	var tint := AQUA if charging else PAPER
	var marker: Vector2 = ui.ice_reticle(f) if charging else sight
	if f.ice_steps > 0 and Game.can_ice_step(f):
		var valid: bool = root.step_spot.is_finite()
		ui.draw_circle(sight, 19., AQUA if valid else Color(.8, .85, 1., .5), false, 2., true)
		if valid:
			ui.text("%.1f m" % f.p.distance_to(root.step_spot), sight + Vector2(0, 36), 16, AQUA, 3)
	var radius := 19.
	if charging and root.ice_projection.visible:
		var ground: Vector3 = root.ice_projection.global_position
		var cam: Camera3D = root.camera
		if not cam.is_position_behind(ground):
			var foot := cam.unproject_position(ground)
			var rim := cam.unproject_position(ground + cam.basis.x * (IceProjection.RADIUS * .85))
			var size_px := clampf(foot.distance_to(rim), radius, 92.)
			radius = lerpf(radius, size_px, 1. - smoothstep(.17, .48, marker.distance_to(foot) / size_px))
	if marker.distance_squared_to(sight) > 100.:
		if marker.distance_to(sight) > 39.:
			for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				ui.draw_line(sight + d * 4., sight + d * 11., INK, 4., true)
				ui.draw_line(sight + d * 4., sight + d * 10., PAPER, 2., true)
			if marker.distance_to(sight) > radius + 40.:
				var dir := marker.direction_to(sight)
				var a := marker + dir * (radius + 10.)
				var b := sight - dir * 16.
				ui.draw_dashed_line(a, b, Color(INK, .7), 3., 6., true, true)
				ui.draw_dashed_line(a, b, Color(AQUA, .85), 1.5, 6., true, true)
		ui.draw_circle(sight, 3.3, INK, true, -1, true)
		ui.draw_circle(sight, 2., PAPER, true, -1, true)
	if not compact or charging:
		var ticks := maxf(0., radius - 19.)
		for direction: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			ui.draw_line(marker + direction * (5. + ticks), marker + direction * (15. + ticks), INK, 4.5, true)
			ui.draw_line(marker + direction * (6. + ticks), marker + direction * (14. + ticks), tint, 2.3, true)
	ui.draw_circle(marker, 3.1, INK, true, -1, true)
	ui.draw_circle(marker, 1.8, tint, true, -1, true)
	if not charging:
		return
	var progress := clampf(f.ice_charge / Game.ICE_CHARGE_FULL, 0., 1.)
	var threshold := TAU * Game.ICE_CHARGE_MIN / Game.ICE_CHARGE_FULL - PI * .5
	var tone := LEMON if progress >= .999 else AQUA
	ui.draw_arc(marker, radius, 0, TAU, 80, Color(INK, .62), 3.6, true)
	ui.draw_arc(marker, radius, -PI * .5, progress * TAU - PI * .5, 80, tone, 2.4, true)
	ui.draw_line(marker + Vector2.from_angle(threshold) * (radius - 3), marker + Vector2.from_angle(threshold) * (radius + 3), PAPER, 2.2, true)
	var freeze := Game.ice_duration(f.ice_charge)
	var hint := "减速" if freeze <= 0. else "%.1f s" % freeze
	var side := -1. if marker.x > C.x * 2. - radius - 65. else 1.
	ui.text(hint, marker + Vector2(side * (radius + 28.), -18.), 17, tone, 4, INK, true)


func _draw_stealth(ui, seconds: float) -> void:
	if not _stealth_edge:
		var img := Image.create(192, 108, false, Image.FORMAT_RGBA8)
		for y in 108:
			for x in 192:
				var u := absf(2. * x / 191. - 1.)
				var v := absf(2. * y / 107. - 1.)
				var mask := 1. - (1. - pow(u, 10.)) * (1. - pow(v, 8.))
				img.set_pixel(x, y, Color(.47, .08, .91, .61 * mask))
		_stealth_edge = ImageTexture.create_from_image(img)
	var pulse := .89 + .11 * cos(TAU * seconds * (2. if seconds <= 1. else 1.))
	ui.draw_texture_rect(_stealth_edge, Rect2(Vector2.ZERO, C * 2.), false, Color(1., 1., 1., pulse))


func clear_punch_marks() -> void:
	_punch_marks.clear()


func _punch_ring(ui, cam: Camera3D, at: Vector3, alpha: float, focus: float, bomb := false) -> bool:
	const RADIUS := 11.5
	const WIDTH := 8.
	const BORDER := 2.4
	const RIM := RADIUS + WIDTH * .5 + BORDER
	const GLOW_WIDTH := 24.
	const HALO := RIM + GLOW_WIDTH
	# Ease out over a fixed interval, independent of range, camera zoom and FPS.
	var open := (1. - focus) * (1. - focus)
	var radius := lerpf(RADIUS, 43., open)
	var width := lerpf(WIDTH, 2., open)
	var rim := radius + width * .5 + BORDER
	alpha *= lerpf(.48, 1., smoothstep(0., .72, focus))
	var center := cam.unproject_position(at)
	if not _punch_glow:
		_punch_glow = GradientTexture2D.new()
		_punch_glow.width = 112
		_punch_glow.height = 112
		_punch_glow.fill = GradientTexture2D.FILL_RADIAL
		_punch_glow.fill_from = Vector2(.5, .5)
		_punch_glow.fill_to = Vector2(1., .5)
		var fade := Gradient.new()
		fade.set_color(0, Color(Color.WHITE, 0.))
		fade.set_color(1, Color(Color.WHITE, 0.))
		for stop in [[RIM - 3., 0.], [RIM, .8], [RIM + GLOW_WIDTH * .18, .65], [RIM + GLOW_WIDTH * .42, .29], [RIM + GLOW_WIDTH * .68, .08]]:
			fade.add_point(stop[0] / HALO, Color(Color.WHITE, stop[1]))
		_punch_glow.gradient = fade
	# The same radial texture follows the edge. Keep the wide initial halo faint.
	var halo := Vector2.ONE * HALO * (rim / RIM)
	ui.draw_texture_rect(_punch_glow, Rect2(center - halo, halo * 2.), false, Color(Color.WHITE, alpha * alpha * RIM / rim))
	if bomb:
		ui.map_item(center, Game.BOMB, 1., alpha)
	ui.draw_circle(center, radius, Color(NIGHT, alpha * alpha), false, width + 2. * BORDER, true)
	ui.draw_circle(center, radius, Color(Color.WHITE, alpha), false, width, true)
	# Base crosshair clearance on the settled ring so its arms don't blink
	# as a large ring contracts near (but not across) the sight.
	return alpha > .25 and center.distance_to(ui.root.sight_pixel()) < RIM + 28.


func _marker_visible(cam: Camera3D, at: Vector3) -> bool:
	return cam.is_position_in_frustum(at) and Game.clear_line_between(cam.global_position, at)


func _draw_punch_targets(ui, game: Game, viewer: Game.Fighter, cam: Camera3D) -> bool:
	var root = ui.root
	if game.countdown > 0. or game.winner >= 0 or root.popup != "" or root.choosing_storm \
			or root.preview_skin >= 0 or root.finale > 0. or viewer.dead > 0. or Game.hard_controlled(viewer):
		clear_punch_marks()
		return false
	var guide = root.guide
	if guide.bomb_target:
		clear_punch_marks()
		var slot := game.bombs.find(guide.bomb_target)
		if slot >= 0 and root.projectiles[slot].visible:
			var at: Vector3 = root.projectiles[slot].global_position
			var alpha := _marker_alpha(game, viewer, at)
			if alpha > 0. and _marker_visible(cam, at):
				return _punch_ring(ui, cam, at, alpha, 1., true)
		return false
	var now: float = root.t
	var compact := false
	# Only the combat predictor starts a mark. Keep each seat's animation
	# independent when a punch can reach several opponents at once.
	for target in game.players:
		var id := target.id
		var contact: bool = id in guide.targets
		var mark: PunchMark = _punch_marks.get(id)
		if not contact and not mark:
			continue
		var actor: Face = root.avatars[id]
		if target == viewer or not actor.visible or target.stealth > 0. or not target.active or target.dead > 0.:
			_punch_marks.erase(id)
			continue
		var at := actor.head_world_position()
		var alpha := _marker_alpha(game, viewer, target.p)
		if alpha <= 0. or not _marker_visible(cam, at):
			_punch_marks.erase(id)
			continue
		if contact:
			if not mark:
				mark = PunchMark.new()
				_punch_marks[id] = mark
			if mark.left >= 0.:
				mark.acquire(now)
		else:
			alpha *= mark.fade(now, target.hitstop > 0.)
			if alpha <= 0. or not Game.clear_line_between(viewer.p + Vector3.UP, target.p + Vector3.UP):
				_punch_marks.erase(id)
				continue
		if _punch_ring(ui, cam, at, alpha, mark.progress(now)) and contact:
			compact = true
	return compact


func draw_play_hud(ui) -> void:
	var root = ui.root
	var game: Game = root.game
	var spectating: bool = root.is_spectating()
	var id: int = root.view_slot()
	var f := game.players[id]
	var cam: Camera3D = root.camera
	var guide: Node3D = root.guide
	if root.victory.winner >= 0:
		_victory(ui)
		return
	if root.sweep_cut.age >= 0.:
		_sweep_replay(ui)
		return
	if not spectating and f.stealth > 0. and f.dead <= 0.:
		_draw_stealth(ui, f.stealth)
	var compact_sight := false if spectating else _draw_punch_targets(ui, game, f, cam)
	var labels_shown: Array[Rect2] = []
	var danger := false
	for g in game.players:
		if not g.active or g.dead > 0 or g.id == id or g.stealth > 0.:
			continue
		var alpha := _marker_alpha(game, f, g.p)
		if alpha <= 0.:
			continue
		danger = danger or ui.finish_threat(g, f)
		var pos: Vector3 = root.avatars[g.id].position
		var bs: float = g.stats.body_scale
		var head := pos + Vector3.UP * ((2.18 if g.skin == 1 else 1.98) * bs)
		if g.frozen > 0:
			head = pos + Vector3.UP * (2.44 * bs)
		elif g.dive_windup > 0 or g.cast_pending:
			head = pos + Vector3.UP * (2.84 * bs)
		elif g.dive_recovery > 0 or g.wall_stun > 0 or g.paralysis > 0:
			head = pos + Vector3.UP * (2.52 * bs)
		if g.held == Game.BOMB:
			head.y = maxf(head.y, pos.y + 3.23 * bs)
		if not cam.is_position_in_frustum(head):
			continue
		if head.distance_to(cam.position) < 1.5:
			continue
		var hidden := false
		for i in 9:
			var at := head.lerp(cam.position, (i + 1) / 10.0)
			if Game.flat(at).length() < Game.Terrain.RADIUS and Game.level(at) > at.y:
				hidden = true
				break
		if hidden or Game.Cover.blocked(head, cam.position):
			continue
		var s := cam.unproject_position(head)
		var jolt := smoothstep(0.22, 0.44, ui.pulse[g.id])
		s += Vector2(4.0 * sin(119 * ui.pulse[g.id]), -7.0) * jolt
		var valid: bool = not spectating and root.debug_mode and guide.visible and g.id in guide.targets
		var highlighted: bool = not spectating and (root.preview_targets & (1 << g.id)) != 0
		_overhead(ui, g, s, labels_shown, valid, valid and guide.locked_id == g.id, not spectating and ui.finish_threat(f, g), alpha, highlighted)
		if g.shield > 0:
			var middle := cam.unproject_position(pos + Vector3.UP)
			var size_px := minf(135.0, middle.distance_to(s) * 1.09)
			ui.draw_arc(middle, size_px, 0, TAU, 48, Color(0.7, 1, 1, 0.75 * alpha), 3, true)
	if not spectating and guide.visible:
		for point: Vector3 in guide.arc_points:
			var alpha := _marker_alpha(game, f, point)
			if alpha > 0. and cam.is_position_in_frustum(point):
				var dot := cam.unproject_position(point)
				var covered := false
				for plate in labels_shown:
					if plate.grow(5).has_point(dot):
						covered = true
						break
				if covered:
					continue
				ui.draw_circle(dot, 4.6, Color(INK, alpha), true, -1, true)
				ui.draw_circle(dot, 3.1, Color(LEMON, alpha), true, -1, true)
	if not spectating and f.charging and f.dead <= 0 and not f.diving and f.dive_windup <= 0 and f.dive_recovery <= 0:
		var full := f.power >= 0.999
		ui.box(Vector2(720, 646), Vector2(282, 55), INK, 17, 2 if full else 0, LEMON)
		var release := "蓄满  ·  向前冲拳" if f.dash > 0 or f.dash_followup > 0 else "蓄满  ·  向前重拳"
		ui.text(release if full else "向前蓄力  %d%%" % floori(100 * f.power), Vector2(720, 638), 19, LEMON if full else PAPER)
		ui.box(Vector2(720, 661), Vector2(246, 8), Color("365573"), 4)
		if f.power > 0.0:
			ui.box(Vector2(597 + 123 * f.power, 661), Vector2(246 * f.power, 8), LEMON if full else CORAL, 4)
	_radar(ui, game, id)
	if spectating:
		_draw_banners_and_pops(ui, game, f, id, cam, true)
		_draw_spectate_overlay(ui, game, f)
		return
	var status: String = ui.control_status(f)
	_slot(ui, game, f, status)
	_personal_score(ui, game, f, danger)
	if root.room.is_hextech():
		_draw_own_augments(ui, f)
	var blocked := f.ledge != 0 or f.frozen > 0.
	_action_meter(ui, 493, root.controls.primary("dash"), "冲刺", f.cooldown, f.stats.scaled_dash_cd(), Color("7492ad") if blocked else AQUA, f.dash > 0)
	_action_meter(ui, 947, root.controls.primary("throw"), "投冰" if f.carrying >= 0 else "抓投", f.throw_cd, f.stats.scaled_throw_cd(), Color("7492ad") if blocked else LEMON)
	_draw_status_and_badges(ui, game, f, guide, status)
	_draw_banners_and_pops(ui, game, f, id, cam, compact_sight)


func _draw_status_and_badges(ui, game: Game, f: Game.Fighter, guide: Node3D, status: String) -> void:
	var root = ui.root
	if status != "":
		var tint: Color = ui.control_tint(f)
		var message := "眩晕   %.1f 秒" % maxf(.1, f.wall_stun) if status == "眩晕" else status
		if status.begins_with("减速"):
			message = "减速 50%%   %.1f 秒" % maxf(.1, f.slowed)
		ui.box(Vector2(198, 651), Vector2(348, 37), INK, 16, 2, tint)
		ui.text(message, Vector2(198, 650), 21, tint, 0, INK, true)
	elif guide.visible and guide.display_reach > 0.0:
		var hit_ready: bool = not guide.targets.is_empty()
		var accent: Color = CORAL if hit_ready else (AQUA if guide.kind == 0 else LEMON)
		var action: String = ["快拳", "重拳", "重锤"][guide.kind]
		var opening := roundi(Game.angle_for_fighter(f, guide.kind) * 2.0)
		var grabbing := is_equal_approx(guide.display_reach, f.stats.throw_range)
		if grabbing:
			action = "抓投"
			opening = roundi(2 * minf(rad_to_deg(acos(Game.THROW_DOT)), Game.angle_for_fighter(f, 1)))
		elif guide.kind == 1 and (f.dash > 0 or f.lunge > 0 or f.dash_followup > 0):
			action = "冲拳"
		if not f.grounded and action != "抓投":
			action = ["空拳", "空重拳", "空锤"][guide.kind]
		ui.box(Vector2(198, 651), Vector2(348, 37), INK, 16)
		ui.text(action, Vector2(79, 651), 18, accent)
		ui.text("%.2f m" % guide.display_reach, Vector2(166, 651), 18, PAPER)
		var mode := "%d°" % opening if grabbing or Game.follows_target(f) else "直击"
		ui.text(mode, Vector2(251, 651), 18, Color("bddbef"))
		ui.text("%d 人" % guide.targets.size(), Vector2(325, 651), 17, accent)
	if f.dead <= 0 and f.bolt > 0:
		ui.box(Vector2(108, 608), Vector2(166, 34), INK, 17)
		ui.map_item(Vector2(50, 608), Game.BOLT)
		ui.text("下一击麻痹", Vector2(121, 607), 18, LEMON)
	if f.dead <= 0 and f.hammer > 0:
		var badge := Vector2(288, 608)
		ui.box(badge, Vector2(166, 34), INK, 17)
		ui.map_item(badge - Vector2(52, 0), Game.HAMMER)
		ui.text("重锤 %.1f s" % maxf(.1, f.hammer), badge + Vector2(10, 0), 18, LEMON)
	if root.debug_mode:
		var debug_pos := Vector2(126, 43)
		ui.box(debug_pos, Vector2(196, 34), INK, 16)
		ui.text("F3 调试  ·  %d FPS" % Engine.get_frames_per_second(), debug_pos, 18, AQUA)


func _draw_banners_and_pops(ui, game: Game, f: Game.Fighter, id: int, cam: Camera3D, compact_sight: bool) -> void:
	var root = ui.root
	if root.finale <= 0.:
		_battle_roster(ui, game, id)
	var banner_x := RANK_BANNER_X if root.ranking_open else C.x
	var dur := game.ruleset.match_duration
	var spectating: bool = root.is_spectating()
	if not spectating and root.announcement_time <= 0 and root.report_time <= 0 and root.notice_time <= 0 and (game.countdown > 0 or game.clock > dur - 2.0):
		ui.text("百分比越高，越容易被击飞  ·  先得 %d 分获胜" % game.ruleset.target_score, Vector2(banner_x, 138), 19, PAPER, 6)
	_ranking_hint(ui, game)
	if root.finale > 0.:
		_show_sweep(ui, root.finale, root.finale_owner)
	elif root.announcement_time > 0 and not spectating:
		_announcement(ui)
	elif root.report_time > 0 and not spectating:
		var tone := LEMON if root.report_hits > 0 else Color("bbcddd")
		var y: float = 148 + 13 * maxf(0, root.report_time - 0.86) * 5.0
		ui.box(Vector2(banner_x, y), Vector2(364 if root.report_hits > 0 and id == 1 else 322, 46), INK, 23, 2, tone)
		ui.fitted(root.skill_report, Vector2(banner_x, y), 304, 23, tone, 0, true)
	elif root.notice_time > 0 and not spectating:
		ui.text(root.notice, Vector2(banner_x, 151), 28, LEMON, 7, INK, true)
	if not spectating and game.countdown > 0:
		ui.text(str(ceili(game.countdown)), C, 106, LEMON, 17, INK, true)
	elif not spectating and game.clock > dur - 0.54:
		ui.text("开打！", C - Vector2(0, 95), 73, LEMON, 16, INK, true)
	elif not spectating and f.dead > 0 and game.winner < 0:
		ui.text("%.1f 秒后回场" % maxf(.1, f.dead), Vector2(720, 602), 32, PAPER, 8, INK, true)
	var shown: Array[Vector2] = []
	for i in range(ui.pops.size() - 1, -1, -1):
		var b: Dictionary = ui.pops[i]
		var age: float = root.t - b.born
		if age >= 0.56:
			ui.pops.remove_at(i)
			continue
		var alpha := _marker_alpha(game, f, b.where)
		if alpha <= 0. or not cam.is_position_in_frustum(b.where):
			continue
		var col: Color = b.color
		col.a = minf(1, (0.56 - age) * 6) * alpha
		var anchor := cam.unproject_position(b.where) + Vector2(12, -age * 92)
		if shown.size() >= 4 or anchor.y < 166 or anchor.y > 715:
			continue
		for prev in shown:
			if absf(anchor.x - prev.x) < 72 and absf(anchor.y - prev.y) < 33:
				anchor.y = prev.y - 34
		shown.append(anchor)
		ui.text(b.text, anchor, 21 + roundi(10 * exp(-age * 11)), col, 5, Color(INK, col.a), true)
	if not spectating and f.dead <= 0. and game.winner < 0 and game.countdown <= 0. and root.popup == "":
		_crosshair(ui, f, compact_sight)
	if spectating or game.clock < dur - 4.5 or f.ledge != 0 or f.wall_touch > 0. or f.charging or f.carrying >= 0 or f.cast_pending or f.dead > 0 or game.nearby_ice(f, true):
		return
	ui.box(Vector2(720, 646), Vector2(668, 42), Color(0.04, 0.11, 0.23, 0.87), 20)
	var controls: LocalControls = root.controls
	var keys := [ui.movement_keys(), controls.primary("jump"), controls.primary("punch"), controls.primary("dive"), controls.primary("focus"), "Esc"]
	var hints := ["移动", "二段跳", "蓄力拳", "下砸", "转向", "菜单"]
	var xx := [448, 561, 676, 785, 875, 970]
	var hint_x := [518, 619, 733, 831, 921, 1019]
	for i in keys.size():
		var w := [93, 44, 44, 40, 40, 42][i] as int
		ui.box(Vector2(xx[i], 646), Vector2(w, 25), PAPER, 7)
		ui.fitted(keys[i], Vector2(xx[i], 646), w - 4, 15, INK)
		ui.text(hints[i], Vector2(hint_x[i], 646), 16, PAPER)


func _sweep_replay(ui) -> void:
	var root = ui.root
	var shot = root.sweep_cut
	var hue: Color = shot.fx.HUES[posmod(shot.skin, shot.fx.HUES.size())].lightened(.27)
	var bar := Color(INK, .96)
	var done := 0
	for i in shot.count:
		if shot.age >= shot.contact_time(i):
			done += 1
	ui.draw_rect(Rect2(0, 0, 1440, 63), bar)
	ui.draw_rect(Rect2(0, 749, 1440, 61), bar)
	ui.draw_rect(Rect2(0, 61, 1440 * shot.age / shot.duration_for(shot.count), 3), hue)
	ui.face(Vector2(45, 31), 22, shot.skin, hue, 2)
	ui.fitted(root.player_name(shot.caster), Vector2(159, 31), 162, 22, PAPER)
	ui.draw_line(Vector2(259, 19), Vector2(259, 43), Color(PAPER, .38), 2)
	ui.text(Game.hero(shot.skin).skill_name, Vector2(348, 31), 24, hue, 0, INK, true)
	ui.text("全员命中" if done == shot.count else "命中", Vector2(1212, 31), 29, LEMON, 0, INK, true)
	ui.text("%d / %d" % [done, shot.count], Vector2(1355, 31), 29, PAPER, 0, INK, true)
	var grow := smoothstep(0., .16, shot.age)
	var center := Vector2(720., 711. + 13. * (1. - grow))
	var width := 134. + 24. * grow
	var plaque := PackedVector2Array([center + Vector2(-width + 24., -34.), center + Vector2(width + 24., -34.),
		center + Vector2(width - 14., 37.), center + Vector2(-width - 14., 37.)])
	ui.draw_colored_polygon(plaque, bar)
	ui.draw_line(plaque[2], plaque[3], hue, 4., true)
	for side: float in [-1., 1.]:
		var point := center + Vector2(side * (width - 17.), 0.)
		ui.star(point, 9., hue, -PI / 2., 4)
		ui.draw_line(point + Vector2(side * 22., 0.), point + Vector2(side * (35. + 60. * grow), 0.), hue, 3., true)
	ui.text(Visuals.sweep_title(shot.skin), center, 44, hue, 2, INK, true)
	var step := minf(243., 1280. / shot.count)
	for i in shot.count:
		var id: int = shot.hits[i].id
		var pos := Vector2(720. + (i - (shot.count - 1) * .5) * step, 780.)
		var pulse := 1. - smoothstep(.0, .24, absf(shot.age - shot.hit_time(i)))
		var tone := hue if i < done else Color("8598bb")
		var radius := 18. + pulse * 4.
		if shot.focus_id == id:
			ui.draw_line(pos + Vector2(-98, 27), pos + Vector2(104, 27), hue, 3., true)
		ui.face(pos + Vector2(-77, 0), radius, root.game.players[id].skin, tone, 3)
		ui.fitted(root.player_name(id), pos + Vector2(14, 0), 125, 20, PAPER if i < done else tone)
		if i < done:
			var mark := pos + Vector2(94, 0)
			ui.draw_circle(mark, 10, hue)
			ui.draw_polyline(PackedVector2Array([mark + Vector2(-5, 0), mark + Vector2(-1, 4), mark + Vector2(5, -4)]), INK, 2.5, true)


func _show_sweep(ui, left: float, owner: int) -> void:
	var root = ui.root
	var age: float = root.SWEEP_DURATION - left
	var k := smoothstep(0., .18, age) * smoothstep(0., .27, left)
	var skin: int = root.game.players[owner].skin
	var tone := Face.tint(skin).lightened(.25)
	var count: int = root.game.active_count() - 1
	var flash := smoothstep(.0, .16, age) * (1. - smoothstep(.19, .84, age))
	if flash > .065:
		for i in 36:
			var phi := TAU * i / 36.0
			var ray := Vector2(cos(phi), sin(phi))
			var normal := ray.orthogonal()
			var length := minf(742. / maxf(absf(ray.x), .01), 424. / maxf(absf(ray.y), .01))
			var base := C + ray * length
			var tail := base - ray * length * flash * (.13 + .15 * absf(sin(i * 11.2)))
			var w := flash * (2. + 3. * absf(cos(i * 5.71)))
			ui.draw_colored_polygon(PackedVector2Array([base + normal * w, tail, base - normal * w]), Color(tone if i % 4 == 0 else PAPER, .55 * flash))
	var origin := Vector2(720, 63. - 182. * (1. - k))
	var poly := PackedVector2Array([origin + Vector2(-245, -45), origin + Vector2(273, -45), origin + Vector2(245, 45), origin + Vector2(-273, 45)])
	ui.draw_colored_polygon(poly, INK)
	ui.draw_line(poly[2], poly[3], tone, 5, true)
	ui.face(origin + Vector2(-195, 0), 34, skin, LEMON, 3)
	ui.text("全员命中！", origin + Vector2(-34, -14), 37, LEMON, 0, INK, true)
	ui.fitted(root.player_name(owner) + "  ·  " + Game.hero(skin).skill_name, origin + Vector2(-28, 21), 281, 19, PAPER)
	ui.text("%d / %d" % [count, count], origin + Vector2(165, 0), 34, tone, 0, INK, true)
	var index := 0
	for g in root.game.players:
		if not g.active or g.id == owner:
			continue
		var pop := smoothstep(.16 + index * .075, .32 + index * .075, age) * smoothstep(.12, .32, left)
		var point := origin + Vector2((index - (count - 1) * .5) * 60, 77. - 24. * (1. - pop))
		if pop > .01:
			ui.face(point, 22. * pop, g.skin, INK, 3)
			var mark := point + Vector2(16., 14.)
			ui.draw_circle(mark, 9. * pop, AQUA)
			ui.draw_polyline(PackedVector2Array([mark + Vector2(-5, 0), mark + Vector2(-1, 4), mark + Vector2(5, -4)]), INK, 2.5, true)
		index += 1


func draw_round_actions(ui, y: float) -> void:
	var root = ui.root
	var room: Room = root.room
	if room.vote_left <= 0.:
		return
	var solo := room.mode == Room.SINGLE
	var change := Room.count_seats(room.votes_change)
	var keep := Room.count_seats(room.votes_cast) - change
	var chosen := bool(room.votes_cast & (1 << root.me))
	var mine := bool(room.votes_change & (1 << root.me))
	var center := Vector2(720, y)
	var change_label := "重选角色" if solo else "重选角色   %d 票" % change
	var keep_label := "继续下一局" if solo else "继续下一局   %d 票" % keep
	for option in 2:
		var selected := chosen and mine == (option == 0)
		var at := center + Vector2(-176 if option == 0 else 176, 0)
		var tint := AQUA if option == 0 else LEMON
		if selected:
			ui.box(at + Vector2(0, 2), Vector2(260, 78), PAPER, 32, 3, tint)
		var label := change_label if option == 0 else keep_label
		ui.button("reselect" if option == 0 else "play", at, Vector2(246, 60), label, tint if not chosen or selected else ICE, 23)
		if selected:
			var mark := at + Vector2(-105, -25)
			ui.draw_circle(mark, 15, INK, true, -1, true)
			ui.draw_polyline(PackedVector2Array([mark + Vector2(-7, 0), mark + Vector2(-2, 5), mark + Vector2(7, -5)]), tint, 4, true)
	ui.draw_circle(center, 35, INK, true, -1, true)
	var dial := CORAL if room.vote_left <= 3. else LEMON
	ui.draw_arc(center, 30, -PI * .5, -PI * .5 + TAU * room.vote_left / Room.VOTE_SECONDS, 64, dial, 4, true)
	ui.text("%d 秒" % ceili(room.vote_left), center - Vector2(0, 1), 18, PAPER, 0, INK, true)


func _victory(ui) -> void:
	var root = ui.root
	var shot = root.victory
	var t: float = shot.elapsed
	var hero: Game.Fighter = root.game.players[shot.winner]
	var k := smoothstep(.0, .38, t)
	var reveal := smoothstep(.31, .68, t)
	var shade := Color(INK, .95)
	ui.draw_rect(Rect2(0, 0, 1440, 36 * k), shade)
	ui.draw_rect(Rect2(0, 810. - 36 * k, 1440, 36 * k), shade)
	for side in [-1, 1]:
		var x: float = 720. + side * 720. * k
		ui.draw_line(Vector2(720, 36 * k), Vector2(x, 36 * k), LEMON, 3., true)
		ui.draw_line(Vector2(720, 810 - 36 * k), Vector2(x, 810 - 36 * k), LEMON, 3., true)
	for i in 44:
		var phase := fposmod(.31 * i + t * (.22 + .05 * cos(i * 1.63)), 1.)
		var x := fposmod(i * 347. + 46. * sin(t * 2.1 + i), 1490.) - 25.
		if x > 380. and x < 1080.:
			continue
		var at := Vector2(x, 36. + phase * 736.)
		var tilt := Vector2.from_angle(t * 4.7 + i * 3.)
		var color: Color = [LEMON, PAPER, AQUA, CORAL][i % 4]
		ui.draw_line(at - tilt * 8., at + tilt * 8., Color(color, k * .85), 3. + 3. * absf(cos(t * 4. + i)), true)
	if reveal <= .001:
		return
	var y := 590. + 250. * (1. - reveal)
	var title: String = root.player_name(hero.id) + "  获胜！"
	var half: float = clampf(-ui.text_offset(title, 63, true).x + 75., 277., 505.)
	var p := PackedVector2Array([Vector2(720. - half + 35., y - 54.), Vector2(720. + half, y - 54.), Vector2(720. + half - 35., y + 54.), Vector2(720. - half, y + 54.)])
	ui.draw_colored_polygon(p, shade)
	ui.draw_line(p[2], p[3], LEMON, 6., true)
	for side in [-1, 1]:
		for i in 3:
			var pos := Vector2(720. + side * (half + 3. + i * 16.), y)
			ui.draw_line(pos + Vector2(13, -41), pos + Vector2(-13, 41), Color(LEMON, 1. - i * .24), 9., true)
	ui.fitted(title, Vector2(720, y - 1), half * 2. - 72., 63, LEMON, 0, true)
	for i in hero.score:
		var u := smoothstep(.34 + i * .078, .57 + i * .078, t)
		if u > .01:
			var size := u * (19. + 6. * sin(PI * u))
			ui.star(Vector2(720 + (i - (hero.score - 1) * .5) * 49, y - 61.), size, LEMON, -PI * .5 + (1. - u), 5, 4)
	var detail: String = "决胜击飞   " + root.player_name(shot.rival) if shot.rival >= 0 else "时间到"
	ui.fitted("%s     ·     %d 分     ·     %d%% 伤害" % [detail, hero.score, hero.damage], Vector2(720, y + 79.), 765., 24, PAPER, 7, true)
	if reveal >= 1.:
		draw_round_actions(ui, 732)

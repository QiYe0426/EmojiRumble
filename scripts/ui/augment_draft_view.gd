extends RefCounted
## LOL-inspired Hextech augment selection overlay & round transition banner,
## styled in EmojiRumble's bright arcade-cartoon visual language.

const Game = preload("res://scripts/sim/match.gd")
const HexTournament = preload("res://scripts/sim/hex_tournament.gd")
const AugmentDef = preload("res://scripts/sim/augments/augment_def.gd")
const AugmentRegistry = preload("res://scripts/sim/augments/augment_registry.gd")
const AugmentCatalog = preload("res://scripts/sim/augments/catalog.gd")
const Room = preload("res://scripts/net/room.gd")

const INK := Color("142b51")
const BLUE := Color("2c68c7")
const PAPER := Color("fcfeff")
const LEMON := Color("ffe054")
const AQUA := Color("62e9f9")
const CORAL := Color("ff6371")
const NIGHT := Color("0e1940")
const CARD_BG := Color("13244f")
const ICE := Color("addefa")
const SLOT_SHADOW := Color("080f30")
const DIM := Color(0.024, 0.052, 0.145, 0.80)
const CARD_ACCENT := AQUA


static func _hex_points(center: Vector2, radius: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 6:
		pts.append(center + Vector2.from_angle(i * PI / 3.0 - PI * 0.5) * radius)
	return pts


static func _draw_hex(ui, center: Vector2, radius: float, fill: Color, stroke: Color = Color.TRANSPARENT, width: float = 0.0) -> void:
	var pts := _hex_points(center, radius)
	ui.draw_colored_polygon(pts, fill)
	if width > 0.0:
		pts.append(pts[0])
		ui.draw_polyline(pts, stroke, width, true)


static func _wrap_lines(font: Font, text: String, size_px: int, max_width: float) -> PackedStringArray:
	var lines := PackedStringArray()
	var current := ""
	for i in text.length():
		var ch := text.substr(i, 1)
		if ch == "\n":
			lines.append(current)
			current = ""
			continue
		var candidate := current + ch
		if not current.is_empty() and font.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x > max_width:
			lines.append(current)
			current = ch.strip_edges() if ch == " " else ch
		else:
			current = candidate
	if not current.is_empty():
		lines.append(current)
	return lines


static func _draw_wrapped(ui, text: String, center: Vector2, max_width: float, size_px: int, color: Color, line_height: float = 29.0) -> void:
	var lines := _wrap_lines(ui.font, text, size_px, max_width)
	if lines.is_empty():
		return
	var total_h := (lines.size() - 1) * line_height
	var start_y := center.y - total_h * 0.5
	for i in lines.size():
		ui.text(lines[i], Vector2(center.x, start_y + i * line_height), size_px, color)


static func draw_augment_icon(ui, code: String, c: Vector2, r: float, accent: Color) -> void:
	var s := r / 42.0
	match code:
		"one_punch":
			# Glowing impact rays + heavy cartoon fist
			for i in 8:
				var a := i * TAU / 8.0
				ui.draw_line(c + Vector2.from_angle(a) * (22.0 * s), c + Vector2.from_angle(a) * (31.0 * s), LEMON, 3.0 * s, true)
			ui.box(c + Vector2(0, 3 * s), Vector2(30 * s, 26 * s), LEMON, roundi(9 * s), 3, INK)
			for i in 3:
				ui.draw_line(c + Vector2((-8 + i * 8) * s, -8 * s), c + Vector2((-8 + i * 8) * s, 2 * s), INK, 2.6 * s, true)
		"long_arm":
			# Extended telescopic arm + glowing fist arrow
			ui.draw_line(c + Vector2(-24 * s, 8 * s), c + Vector2(10 * s, -6 * s), PAPER, 7.5 * s, true)
			ui.draw_line(c + Vector2(-24 * s, 8 * s), c + Vector2(10 * s, -6 * s), accent, 4.0 * s, true)
			ui.draw_circle(c + Vector2(15 * s, -9 * s), 12.0 * s, INK, true, -1, true)
			ui.draw_circle(c + Vector2(15 * s, -9 * s), 9.0 * s, LEMON, true, -1, true)
			ui.draw_arc(c + Vector2(-12 * s, 4 * s), 30.0 * s, -0.85, 0.35, 16, AQUA, 3.0 * s, true)
		"wing_chun":
			# Three rapid layered strike arcs + frost spark
			for i in 3:
				var off := Vector2((-10 + i * 10) * s, (8 - i * 8) * s)
				ui.draw_circle(c + off, (8.5 + i * 1.5) * s, INK, true, -1, true)
				ui.draw_circle(c + off, (6.0 + i * 1.3) * s, AQUA if i == 2 else LEMON, true, -1, true)
			ui.star(c + Vector2(14 * s, -12 * s), 9.0 * s, PAPER, 0.0, 4)
		"reaper":
			# Crescent blade + cross-hair spark
			ui.draw_arc(c + Vector2(-2 * s, 4 * s), 22.0 * s, -PI * 0.85, PI * 0.2, 24, CORAL, 7.0 * s, true)
			ui.draw_arc(c + Vector2(-2 * s, 4 * s), 22.0 * s, -PI * 0.82, PI * 0.16, 24, LEMON, 3.0 * s, true)
			ui.draw_line(c + Vector2(-18 * s, 20 * s), c + Vector2(14 * s, -14 * s), PAPER, 4.0 * s, true)
			ui.star(c + Vector2(14 * s, -14 * s), 9.0 * s, LEMON, -PI * 0.5, 4)
		"static_gloves":
			# Bright cartoon lightning bolt + 3 charge dots
			var bolt := PackedVector2Array([
				c + Vector2(4 * s, -26 * s), c + Vector2(-13 * s, 2 * s),
				c + Vector2(-1 * s, 2 * s), c + Vector2(-7 * s, 26 * s),
				c + Vector2(14 * s, -3 * s), c + Vector2(2 * s, -3 * s),
			])
			ui.draw_colored_polygon(bolt, LEMON)
			bolt.append(bolt[0])
			ui.draw_polyline(bolt, INK, 3.0 * s, true)
			for i in 3:
				ui.draw_circle(c + Vector2((-16 + i * 16) * s, 27 * s), 4.0 * s, AQUA, true, -1, true)
		"berserker":
			# Rising rage flame + upward chevron
			var flame := PackedVector2Array([
				c + Vector2(0, -26 * s), c + Vector2(16 * s, -4 * s),
				c + Vector2(19 * s, 14 * s), c + Vector2(0, 24 * s),
				c + Vector2(-19 * s, 14 * s), c + Vector2(-16 * s, -4 * s),
			])
			ui.draw_colored_polygon(flame, CORAL)
			var core := PackedVector2Array([
				c + Vector2(0, -12 * s), c + Vector2(9 * s, 6 * s),
				c + Vector2(0, 17 * s), c + Vector2(-9 * s, 6 * s),
			])
			ui.draw_colored_polygon(core, LEMON)
			ui.draw_polyline(PackedVector2Array([c + Vector2(-12 * s, -10 * s), c + Vector2(0, -22 * s), c + Vector2(12 * s, -10 * s)]), PAPER, 3.2 * s, true)
		"juggernaut":
			# Giant rounded body + heavy crown/shield rim
			ui.draw_circle(c + Vector2(0, 2 * s), 25.0 * s, INK, true, -1, true)
			ui.draw_circle(c + Vector2(0, 2 * s), 21.0 * s, LEMON, true, -1, true)
			ui.draw_circle(c + Vector2(-7 * s, -3 * s), 3.4 * s, INK, true, -1, true)
			ui.draw_circle(c + Vector2(7 * s, -3 * s), 3.4 * s, INK, true, -1, true)
			ui.draw_line(c + Vector2(-8 * s, 9 * s), c + Vector2(8 * s, 9 * s), INK, 3.5 * s, true)
			ui.draw_arc(c + Vector2(0, 2 * s), 28.0 * s, -PI * 0.85, -PI * 0.15, 16, AQUA, 3.5 * s, true)
		"mini_imp":
			# Tiny nimble orb + triple speed streaks
			for i in 3:
				var y := (-10 + i * 10) * s
				ui.draw_line(c + Vector2(-26 * s, y), c + Vector2(-4 * s, y), AQUA, 3.4 * s, true)
			ui.draw_circle(c + Vector2(11 * s, 0), 13.0 * s, INK, true, -1, true)
			ui.draw_circle(c + Vector2(11 * s, 0), 10.0 * s, Color("d8a0ff"), true, -1, true)
			ui.draw_circle(c + Vector2(14 * s, -2 * s), 2.5 * s, PAPER, true, -1, true)
		"skywalker":
			# Stylized double wings + 4 jump pips underneath
			for side in [-1.0, 1.0]:
				var wing := PackedVector2Array([
					c + Vector2(side * 4 * s, 2 * s),
					c + Vector2(side * 28 * s, -16 * s),
					c + Vector2(side * 24 * s, 4 * s),
					c + Vector2(side * 12 * s, 10 * s),
				])
				ui.draw_colored_polygon(wing, PAPER)
				wing.append(wing[0])
				ui.draw_polyline(wing, INK, 2.5 * s, true)
			for i in 4:
				ui.draw_circle(c + Vector2((-15 + i * 10) * s, 21 * s), 3.6 * s, LEMON, true, -1, true)
		"meteor_slam":
			# Falling meteor ball + double ground shockwaves
			ui.draw_line(c + Vector2(-12 * s, -26 * s), c + Vector2(0, -4 * s), CORAL, 9.0 * s, true)
			ui.draw_line(c + Vector2(-12 * s, -26 * s), c + Vector2(0, -4 * s), LEMON, 4.5 * s, true)
			ui.draw_circle(c + Vector2(2 * s, 2 * s), 11.0 * s, INK, true, -1, true)
			ui.draw_circle(c + Vector2(2 * s, 2 * s), 8.0 * s, LEMON, true, -1, true)
			ui.draw_arc(c + Vector2(0, 16 * s), 16.0 * s, PI * 1.1, PI * 1.9, 16, AQUA, 3.0 * s, true)
			ui.draw_arc(c + Vector2(0, 18 * s), 25.0 * s, PI * 1.12, PI * 1.88, 18, PAPER, 2.6 * s, true)
		"phantom_step":
			# Triple forward speed chevrons
			for i in 3:
				var x := (-16 + i * 14) * s
				var col := PAPER if i == 2 else (AQUA if i == 1 else Color(AQUA, 0.55))
				ui.draw_polyline(PackedVector2Array([
					c + Vector2(x - 6 * s, -16 * s),
					c + Vector2(x + 9 * s, 0),
					c + Vector2(x - 6 * s, 16 * s),
				]), col, 5.2 * s, true)
		"suplex_king":
			# Big throwing arc + launched star
			ui.draw_arc(c + Vector2(0, 14 * s), 23.0 * s, PI * 1.05, PI * 1.92, 22, LEMON, 5.0 * s, true)
			var tip := c + Vector2(21 * s, -6 * s)
			ui.draw_colored_polygon(PackedVector2Array([tip + Vector2(4 * s, 9 * s), tip + Vector2(-10 * s, 2 * s), tip + Vector2(2 * s, -8 * s)]), LEMON)
			ui.draw_circle(c + Vector2(-16 * s, 10 * s), 8.5 * s, PAPER, true, -1, true)
			ui.star(c + Vector2(14 * s, -14 * s), 8.5 * s, AQUA, -PI * 0.5, 4)
		"rapid_cast":
			# Spinning cooldown ring + central spark
			ui.draw_arc(c, 20.0 * s, -PI * 0.35, PI * 1.25, 28, AQUA, 5.5 * s, true)
			var arrow := c + Vector2.from_angle(-PI * 0.35) * (20.0 * s)
			ui.draw_colored_polygon(PackedVector2Array([arrow + Vector2(-9 * s, -4 * s), arrow + Vector2(7 * s, -9 * s), arrow + Vector2(5 * s, 7 * s)]), AQUA)
			ui.star(c, 12.0 * s, LEMON, -PI * 0.5, 4)
		"life_drain":
			# Glowing heart with siphon ring
			ui.draw_circle(c + Vector2(-8 * s, -5 * s), 10.5 * s, CORAL, true, -1, true)
			ui.draw_circle(c + Vector2(8 * s, -5 * s), 10.5 * s, CORAL, true, -1, true)
			ui.draw_colored_polygon(PackedVector2Array([c + Vector2(-18 * s, -2 * s), c + Vector2(18 * s, -2 * s), c + Vector2(0, 21 * s)]), CORAL)
			ui.draw_line(c + Vector2(-6 * s, 2 * s), c + Vector2(6 * s, 2 * s), PAPER, 3.5 * s, true)
			ui.draw_line(c + Vector2(0, -4 * s), c + Vector2(0, 8 * s), PAPER, 3.5 * s, true)
		"thorns_shield":
			# Hex shield + outward shock spikes
			for i in 6:
				var a := i * PI / 3.0 - PI * 0.5
				ui.draw_line(c + Vector2.from_angle(a) * (18.0 * s), c + Vector2.from_angle(a) * (29.0 * s), LEMON, 3.5 * s, true)
			_draw_hex(ui, c, 19.0 * s, AQUA, INK, 3.2 * s)
			_draw_hex(ui, c, 11.0 * s, PAPER)
		"demolitionist":
			# Cartoon bomb + glowing fuse spark
			ui.draw_circle(c + Vector2(-2 * s, 6 * s), 17.5 * s, INK, true, -1, true)
			ui.draw_circle(c + Vector2(-2 * s, 6 * s), 14.0 * s, Color("293a5e"), true, -1, true)
			ui.draw_circle(c + Vector2(-7 * s, 1 * s), 4.0 * s, Color(PAPER, 0.55), true, -1, true)
			ui.draw_line(c + Vector2(7 * s, -7 * s), c + Vector2(16 * s, -17 * s), LEMON, 4.0 * s, true)
			ui.star(c + Vector2(18 * s, -19 * s), 11.0 * s, CORAL, -PI * 0.5, 5)
			ui.star(c + Vector2(18 * s, -19 * s), 6.0 * s, LEMON, -PI * 0.5, 5)
		"hammer_time":
			# Purple/gold cartoon hammer
			ui.draw_line(c + Vector2(-18 * s, 20 * s), c + Vector2(8 * s, -6 * s), LEMON, 6.5 * s, true)
			var head := PackedVector2Array([
				c + Vector2(-6 * s, -22 * s), c + Vector2(22 * s, 6 * s),
				c + Vector2(12 * s, 16 * s), c + Vector2(-16 * s, -12 * s),
			])
			ui.draw_colored_polygon(head, Color("9d5cff"))
			head.append(head[0])
			ui.draw_polyline(head, INK, 3.2 * s, true)
			ui.star(c + Vector2(16 * s, -16 * s), 9.0 * s, LEMON, -PI * 0.5, 4)
		_:
			ui.star(c, 22.0 * s, accent, -PI * 0.5, 5, 3.0 * s)


func _draw_backdrop(ui) -> void:
	var root = ui.root
	ui.draw_rect(Rect2(Vector2.ZERO, Vector2(1440, 810)), DIM)
	# Subtle arcade horizon grid + sparkles matching lobby_view aesthetic
	for i in range(-12, 13):
		ui.draw_line(Vector2(720 + i * 54, 580), Vector2(720 + i * 136, 810), Color(AQUA, 0.075), 1.5, true)
	for y in [585, 610, 646, 696, 760]:
		ui.draw_line(Vector2(0, y), Vector2(1440, y), Color(AQUA, 0.065), 1.5, true)
	for i in 18:
		var p := Vector2(84 + (211 * i) % 1272, 62 + (i * 157) % 660)
		var sz := 3.5 + 1.8 * sin(root.t * 2.5 + i * 2.3)
		ui.star(p, sz, Color(PAPER, 0.28), 0.0, 4)


func _draw_picked_strip(ui, picked: PackedInt32Array) -> void:
	if picked.is_empty():
		return
	var y := 734.0
	var chip_w := 214.0
	var gap := 18.0
	var label_w := 124.0
	var total_w := label_w + picked.size() * chip_w + maxi(0, picked.size() - 1) * gap + 42.0
	ui.box(Vector2(720, y), Vector2(total_w, 60), Color(NIGHT, 0.94), 24, 2, Color("486da6"))
	var left_x := 720.0 - total_w * 0.5 + 24.0
	ui.text("已选海克斯", Vector2(left_x + 54.0, y - 1), 19, ICE, 0, INK, true)
	var start_x := left_x + label_w + chip_w * 0.5
	var hovered_def: AugmentDef = null
	var hovered_x := 720.0
	for i in picked.size():
		var def := AugmentRegistry.get_def(picked[i])
		if def == null:
			continue
		var cx := start_x + i * (chip_w + gap)
		var key := "augment:owned:%d" % def.id
		ui.hits[key] = Rect2(Vector2(cx - chip_w * 0.5, y - 22), Vector2(chip_w, 44))
		var hot: bool = ui.hovered == key
		var accent := CARD_ACCENT
		ui.box(Vector2(cx, y), Vector2(chip_w, 42), Color("1e376d") if hot else Color("172a57"), 15, 2, LEMON if hot else accent)
		_draw_hex(ui, Vector2(cx - chip_w * 0.5 + 24.0, y), 14.0, accent, INK, 2.0)
		draw_augment_icon(ui, def.code, Vector2(cx - chip_w * 0.5 + 24.0, y), 10.5, accent)
		ui.fitted(def.title, Vector2(cx + 14.0, y - 1), chip_w - 56.0, 19, PAPER, 0, true)
		if hot:
			hovered_def = def
			hovered_x = cx
	if hovered_def != null:
		var tip_x := clampf(hovered_x, 260.0, 1180.0)
		var tip_pos := Vector2(tip_x, y - 78.0)
		ui.box(tip_pos + Vector2(0, 4), Vector2(460, 74), SLOT_SHADOW, 18)
		ui.box(tip_pos, Vector2(460, 74), NIGHT, 18, 2, CARD_ACCENT)
		_draw_wrapped(ui, hovered_def.description, tip_pos, 424.0, 18, PAPER, 24.0)


func _draw_banned_strip(ui, banned: PackedInt32Array) -> void:
	var y := 158.0
	var chip_w := 168.0
	var gap := 10.0
	var label_w := 104.0
	var shown := mini(banned.size(), 3)
	var more := banned.size() - shown
	var chips_w := shown * chip_w + maxi(0, shown - 1) * gap + (44.0 if more > 0 else 0.0)
	var total_w := label_w + maxf(132.0, chips_w) + 40.0
	ui.box(Vector2(720, y), Vector2(total_w, 42), Color(NIGHT, 0.9), 20, 2, Color("5a6c95"))
	var left_x := 720.0 - total_w * 0.5 + 20.0
	ui.text("本局禁用", Vector2(left_x + label_w * 0.5 - 8.0, y - 1), 18, CORAL, 0, INK, true)
	if banned.is_empty():
		ui.text("无", Vector2(left_x + label_w + 66.0, y - 1), 19, PAPER, 0, INK, true)
		return
	var start_x := left_x + label_w + chip_w * 0.5
	for i in shown:
		var def := AugmentRegistry.get_def(banned[i])
		if def == null:
			continue
		var cx := start_x + i * (chip_w + gap)
		ui.box(Vector2(cx, y), Vector2(chip_w, 30), Color("3d2030"), 13, 2, CORAL)
		_draw_hex(ui, Vector2(cx - chip_w * 0.5 + 19.0, y), 12.0, CORAL, INK, 2.0)
		draw_augment_icon(ui, def.code, Vector2(cx - chip_w * 0.5 + 19.0, y), 9.0, CORAL)
		ui.fitted(def.title, Vector2(cx + 11.0, y - 1), chip_w - 52.0, 18, PAPER, 0, true)
	if more > 0:
		var more_x := start_x + (shown - 1) * (chip_w + gap) + chip_w * 0.5 + 22.0
		ui.text("+%d" % more, Vector2(more_x, y - 1), 17, PAPER, 0, INK, true)


func draw_draft_hex(ui, room: Room, slot: int) -> void:
	AugmentCatalog.ensure_registered()
	ui.hits.clear()
	_draw_backdrop(ui)

	var round_num := maxi(1, room.hex_round)
	var is_finale := round_num >= 3
	var remaining := maxf(0.0, room.hex_stage_left)
	var ratio := clampf(remaining / HexTournament.DRAFT_SECONDS, 0.0, 1.0)
	var urgent := remaining <= 5.0

	# Top round title + timer progress bar
	var headline := "终局大混战  ·  选择海克斯" if is_finale else "第 %d / 3 回合  ·  选择海克斯" % round_num
	var title_col := LEMON if is_finale else PAPER
	ui.text(headline, Vector2(720, 56), 40, title_col, 8, INK, true)
	if is_finale:
		ui.star(Vector2(452, 54), 16, LEMON, -PI * 0.5, 4)
		ui.star(Vector2(988, 54), 16, LEMON, -PI * 0.5, 4)

	var bar_center := Vector2(720, 108)
	var bar_w := 430.0
	ui.box(bar_center, Vector2(bar_w + 10, 16), INK, 8)
	ui.box(bar_center, Vector2(bar_w, 10), Color("253d6d"), 5)
	if ratio > 0.005:
		var fill_w := bar_w * ratio
		var fill_col := CORAL if urgent else (LEMON if is_finale else AQUA)
		ui.box(Vector2(bar_center.x - (bar_w - fill_w) * 0.5, bar_center.y), Vector2(fill_w, 10), fill_col, 5)
	var badge_pos := Vector2(720 + bar_w * 0.5 + 56, 108)
	ui.box(badge_pos, Vector2(88, 36), INK, 16, 2, CORAL if urgent else LEMON)
	ui.text("%d 秒" % ceili(remaining), badge_pos - Vector2(0, 1), 22, CORAL if urgent else LEMON, 0, INK, true)

	_draw_banned_strip(ui, room.hex_banned)

	var offer: PackedInt32Array = room.hex_my_offer
	var picked: PackedInt32Array = room.hex_my_picked
	var confirmed := bool(room.hex_confirmed_mask & (1 << slot)) or offer.is_empty()

	if confirmed:
		_draw_waiting_card(ui, room, picked)
		_draw_picked_strip(ui, picked)
		return

	var count := offer.size()
	var card_w := 346.0
	var card_h := 446.0
	var gap := 38.0
	var start_x := 720.0 - (count - 1) * (card_w + gap) * 0.5
	var base_y := 412.0

	for i in count:
		var def := AugmentRegistry.get_def(offer[i])
		if def == null:
			continue
		var center := Vector2(start_x + i * (card_w + gap), base_y)
		var key := "augment:pick:%d" % def.id
		ui.hits[key] = Rect2(center - Vector2(card_w, card_h) * 0.5, Vector2(card_w, card_h))
		var hot: bool = ui.hovered == key
		var down: bool = ui.pressed == key
		var shift := Vector2(0, 5 if down else (-10 if hot else 0))
		var accent := CARD_ACCENT
		var p := center + shift

		# Layered cartoon card shadow & glow
		ui.box(center + Vector2(0, 12), Vector2(card_w + 6, card_h + 6), SLOT_SHADOW, 32)
		if hot:
			ui.box(p, Vector2(card_w + 14, card_h + 14), Color(LEMON, 0.25), 35)
		ui.box(p, Vector2(card_w, card_h), CARD_BG, 30, 5 if hot else 4, LEMON if hot else accent)

		# Upper angled light band
		var top_y := p.y - card_h * 0.5
		ui.box(Vector2(p.x, top_y + 92), Vector2(card_w - 22, 162), accent.lerp(NIGHT, 0.72), 22)

		# Hotkey badge top-right
		var key_pos := Vector2(p.x + card_w * 0.5 - 38, top_y + 34)
		ui.box(key_pos, Vector2(34, 30), LEMON if hot else Color("284478"), 10, 2, INK)
		ui.text(str(i + 1), key_pos - Vector2(0, 1), 18, INK if hot else PAPER, 0, INK, true)

		# Hexagonal emblem medallion
		var hex_center := Vector2(p.x, top_y + 104)
		if hot:
			_draw_hex(ui, hex_center, 66.0, Color(LEMON, 0.24))
		_draw_hex(ui, hex_center + Vector2(0, 5), 58.0, SLOT_SHADOW)
		_draw_hex(ui, hex_center, 58.0, LEMON if hot else accent, INK, 4.0)
		_draw_hex(ui, hex_center, 50.0, NIGHT)
		draw_augment_icon(ui, def.code, hex_center, 40.0, accent)

		# Title + divider
		ui.fitted(def.title, Vector2(p.x, p.y - 16), card_w - 44, 31, LEMON if hot else PAPER, 0, true)
		ui.draw_line(Vector2(p.x - 110, p.y + 12), Vector2(p.x + 110, p.y + 12), Color(accent, 0.55), 2.5, true)
		ui.star(Vector2(p.x, p.y + 12), 7.0, accent, 0.0, 4)

		# Multi-line wrapped description
		_draw_wrapped(ui, def.description, Vector2(p.x, p.y + 78), card_w - 52, 20, PAPER, 29.0)

		# Bottom choose CTA
		var cta_pos := Vector2(p.x, p.y + 174)
		var cta_col := LEMON if hot else accent
		ui.box(cta_pos + Vector2(0, 5), Vector2(228, 52), INK, 22)
		ui.box(cta_pos, Vector2(228, 52), cta_col.lightened(0.08) if hot else cta_col, 22, 3, INK)
		ui.text("选择此海克斯", cta_pos - Vector2(0, 1), 22, INK, 0, INK, true)

		if hot:
			ui.star(p + Vector2(-card_w * 0.5 + 14, -card_h * 0.5 + 12), 11, LEMON, -PI * 0.5, 4)
			ui.star(p + Vector2(card_w * 0.5 - 14, card_h * 0.5 - 14), 10, AQUA, -PI * 0.5, 4)

	_draw_picked_strip(ui, picked)


func _draw_waiting_card(ui, room: Room, picked: PackedInt32Array) -> void:
	var latest_def: AugmentDef = AugmentRegistry.get_def(picked[picked.size() - 1]) if not picked.is_empty() else null
	var center := Vector2(720, 408)
	ui.box(center + Vector2(0, 10), Vector2(520, 292), SLOT_SHADOW, 34)
	var accent := CARD_ACCENT
	ui.box(center, Vector2(520, 292), CARD_BG, 34, 4, accent)
	if latest_def != null:
		var hex_c := Vector2(720, 342)
		_draw_hex(ui, hex_c, 50.0, accent, INK, 4.0)
		_draw_hex(ui, hex_c, 43.0, NIGHT)
		draw_augment_icon(ui, latest_def.code, hex_c, 34.0, accent)
		ui.text("已选择  ·  " + latest_def.title, Vector2(720, 424), 29, LEMON, 0, INK, true)
		_draw_wrapped(ui, latest_def.description, Vector2(720, 470), 440, 18, ICE, 24.0)
	else:
		ui.text("已准备", Vector2(720, 392), 36, AQUA, 0, INK, true)
	var total_humans := Room.count_seats(room.hex_human_mask)
	var done_humans := Room.count_seats(room.hex_confirmed_mask & room.hex_human_mask)
	var wait_text := "即将开打…" if done_humans >= total_humans else "等待其他玩家选择海克斯  （%d / %d）" % [done_humans, total_humans]
	ui.text(wait_text, Vector2(720, 524), 20, PAPER)


func draw_round_banner(ui, room: Room) -> void:
	var root = ui.root
	ui.hits.clear()
	_draw_backdrop(ui)

	var round_num := maxi(1, room.hex_round)
	var next_is_final := round_num >= 2
	ui.text("第 %d 回合结束！" % round_num, Vector2(720, 150), 54, LEMON, 10, INK, true)
	ui.text("两位胜者各获得  +1  终局开局分", Vector2(720, 212), 24, AQUA, 5, INK, true)
	if room.hex_banned.size() >= round_num:
		var ban_def := AugmentRegistry.get_def(room.hex_banned[room.hex_banned.size() - 1])
		if ban_def != null:
			ui.box(Vector2(720, 256), Vector2(360, 40), Color("3d2030"), 18, 2, CORAL)
			_draw_hex(ui, Vector2(566, 256), 12.0, CORAL, INK, 2.0)
			draw_augment_icon(ui, ban_def.code, Vector2(566, 256), 9.0, CORAL)
			ui.fitted("新禁用  ·  " + ban_def.title, Vector2(732, 255), 300, 19, PAPER, 0, true)

	var winners := room.hex_last_winners
	for idx in 2:
		var slot: int = winners[idx] if idx < winners.size() else -1
		var cx := 720.0 + (-246.0 if idx == 0 else 246.0)
		var card_c := Vector2(cx, 412)
		ui.box(card_c + Vector2(0, 10), Vector2(420, 250), SLOT_SHADOW, 32)
		ui.box(card_c, Vector2(420, 250), CARD_BG, 32, 4, LEMON if slot == root.me else AQUA)
		var arena_label := "A 场胜者" if idx == 0 else "B 场胜者"
		ui.box(Vector2(cx, 320), Vector2(146, 36), LEMON if slot == root.me else AQUA, 15)
		ui.text(arena_label, Vector2(cx, 319), 20, INK, 0, INK, true)
		if slot >= 0 and slot < Game.COUNT:
			var skin: int = root.room.skins[slot] if root.room.mode != Room.SINGLE else root.game.players[slot].skin
			ui.face(Vector2(cx - 112, 422), 48, skin, LEMON, 4)
			ui.fitted(root.player_name(slot), Vector2(cx + 46, 398), 210, 28, LEMON if slot == root.me else PAPER, 0, true)
			var pts: int = room.hex_bonus_points[slot] if slot < room.hex_bonus_points.size() else 1
			ui.box(Vector2(cx + 46, 452), Vector2(186, 40), NIGHT, 16, 2, LEMON)
			ui.star(Vector2(cx - 24, 452), 13, LEMON, -PI * 0.5, 5, 2)
			ui.text("终局分  %d" % pts, Vector2(cx + 62, 451), 21, LEMON, 0, INK, true)

	var next_note := "即将进入终局大混战海克斯选择…" if next_is_final else "即将进入第 %d 回合海克斯选择…" % (round_num + 1)
	ui.box(Vector2(720, 622), Vector2(460, 56), NIGHT, 24, 2, AQUA)
	ui.text(next_note, Vector2(720, 621), 23, PAPER, 0, INK, true)


## Legacy entry point kept for single-match draft tests / fallback.
func draw_draft(ui, game: Game, slot: int) -> void:
	if ui.root != null and ui.root.room != null and ui.root.room.is_hextech():
		draw_draft_hex(ui, ui.root.room, slot)
		return
	AugmentCatalog.ensure_registered()
	if slot < 0 or slot >= game.players.size():
		return
	var f: Game.Fighter = game.players[slot]
	if f.augments == null:
		return
	ui.hits.clear()
	_draw_backdrop(ui)
	var remaining := ceili(maxf(0.0, game.draft_left))
	ui.box(Vector2(720, 92), Vector2(220, 56), INK, 24, 3, LEMON)
	ui.text("%d 秒" % remaining, Vector2(720, 91), 30, LEMON, 0, INK, true)
	var offer: PackedInt32Array = f.augments.offer
	if f.augments.confirmed or offer.is_empty():
		ui.box(Vector2(720, 405), Vector2(460, 120), NIGHT, 28, 3, AQUA)
		ui.text("已准备", Vector2(720, 404), 34, AQUA, 0, INK, true)
		return
	var count := offer.size()
	var card_w := 340.0
	var card_h := 390.0
	var gap := 36.0
	var start_x := 720.0 - (count - 1) * (card_w + gap) * 0.5
	for i in count:
		var def := AugmentRegistry.get_def(offer[i])
		if def == null:
			continue
		var center := Vector2(start_x + i * (card_w + gap), 395.0)
		var accent := CARD_ACCENT
		var key := "augment:pick:%d" % def.id
		ui.hits[key] = Rect2(center - Vector2(card_w, card_h) * 0.5, Vector2(card_w, card_h))
		var hot: bool = ui.hovered == key
		var shift := Vector2(0, 4 if ui.pressed == key else (-6 if hot else 0))
		ui.box(center + Vector2(0, 8), Vector2(card_w, card_h), Color(0, 0, 0, 0.35), 28)
		ui.box(center + shift, Vector2(card_w, card_h), NIGHT, 28, 4 if hot else 3, LEMON if hot else accent)
		ui.box(center + shift + Vector2(0, -142), Vector2(card_w - 44, 48), accent, 14)
		ui.fitted(def.title if def.title != "" else def.code, center + shift + Vector2(0, -142), card_w - 64, 24, INK, 0, true)
		_draw_wrapped(ui, def.description, center + shift + Vector2(0, -10), card_w - 56, 20, PAPER, 28.0)
		ui.button(key, center + shift + Vector2(0, 128), Vector2(210, 56), "选择", LEMON if hot else accent, 24)

extends RefCounted
## Shared palette and raised edges for the island's boards, buttons and nameplates.
const INK := Color("133553")
const BLUE := Color("116a89")
const PAPER := Color("fffdf4")
const LEMON := Color("ffdc52")
const AQUA := Color("55e4ce")
const CORAL := Color("ff7562")
const SHADE := Color("0d294c48")
const SEA := Color("148b96")


static func board(ui, at: Vector2, size: Vector2, fill: Color = PAPER, radius: int = 36) -> void:
	ui.box(at + Vector2(0, 13), size, SHADE, radius)
	ui.box(at + Vector2(0, 8), size, INK, radius)
	ui.box(at + Vector2(0, 4), size - Vector2(8, 8), AQUA, radius - 4)
	ui.box(at, size, fill, radius, 5, INK)


static func check_mark(ui, at: Vector2, radius: float = 17.) -> void:
	ui.draw_circle(at, radius + 3., INK, true, -1, true)
	ui.draw_circle(at, radius, LEMON, true, -1, true)
	var path := PackedVector2Array([at + Vector2(-.55, 0) * radius, at + Vector2(-.12, .41) * radius,
			at + Vector2(.57, -.38) * radius])
	ui.draw_polyline(path, INK, radius * .28, true)


static func button_face(ui, key: String, pos: Vector2, size: Vector2, tint: Color) -> Vector2:
	# Keep the hit target fixed when the face lifts or compresses.
	ui.hits[key] = Rect2(pos - size * .5, size)
	var hot: bool = ui.hovered == key
	var down: bool = ui.pressed == key
	var big := size.y >= 76.
	var depth := 8 if big else 5
	var edge := 5 if big else 4
	var radius := mini(roundi(size.y * .43), 36)
	var p := pos + Vector2(0, depth - 1 if down else (-3 if hot else 0))
	var top := tint.lightened(.15) if hot else tint
	var side := Color("ff9b32") if tint == LEMON else (Color("b3dbe2") if tint == PAPER else tint.darkened(.19))
	ui.box(pos + Vector2(0, depth + 4), size, SHADE, radius)
	ui.box(pos + Vector2(0, depth), size, INK, radius)
	ui.box(pos + Vector2(0, depth - edge), size - Vector2(edge * 2, 0), side, radius - edge)
	ui.box(p, size, top, radius, edge, INK)
	var inner := size - Vector2.ONE * (edge * 2)
	ui.box(p, inner, top.lerp(Color.WHITE, .55), radius - edge)
	ui.box(p + Vector2(0, 2), inner - Vector2(0, 4), top, radius - edge)
	return p


static func title(ui, label: String, center: Vector2, limit: float) -> void:
	var width: float = -2. * ui.text_offset(label, 39, true).x
	ui.fitted(label, center, limit, 39, INK, 0, true)
	if width + 110. > limit:
		return
	for sign_x in [-1, 1]:
		var p := center + Vector2((width * .5 + 31.) * sign_x, 1.)
		ui.star(p, 14, Color("ffaf2b"), -1.57, 4)
		ui.star(p + Vector2(17 * sign_x, -11), 7, SEA, -1.57, 4)

extends RefCounted
## Icons shared by the home, multiplayer and hero selection screens.
## The 24-unit paths follow the interactive mockup. Cache by shape only,
## so hover colours and scaled controls never require another SVG decode.

const SVG := """<svg xmlns="http://www.w3.org/2000/svg" width="96" height="96" viewBox="0 0 24 24"
	fill="none" stroke="#fff" stroke-linecap="round" stroke-linejoin="round" stroke-width="2.7">%s</svg>"""
const PATHS := {
	"left": '<path d="m15 5-7 7 7 7"/>',
	"right": '<path d="m9 5 7 7-7 7"/>',
	"arrow": '<path d="M3 12h17m-7-7 7 7-7 7"/>',
	"close": '<path d="m6 6 12 12M18 6 6 18"/>',
	"plus": '<path d="M4 12h16M12 4v16"/>',
	"check": '<path d="m4 12 5 5L20 6"/>',
	"copy": '<rect x="8.5" y="8.5" width="12" height="12" rx="2.5"/><path d="M15 5V4a1 1 0 0 0-1-1H5Q3 3 3 5v9q0 1 1 1h1"/>',
	"paste": '<rect x="4" y="5" width="16" height="16" rx="3"/><rect x="9" y="2" width="6" height="5" rx="1.4"/><path d="M9 12h6M9 16h4"/>',
	"crown": '<path d="M3.8 17 2 6l6 4.5L12 3l4 7.5L22 6l-2 11Z" fill="#fff"/><path d="M5 20h14"/>',
	"spark": '<path fill="#fff" stroke-width="1" d="M12 1Q13.5 9.5 23 12Q14 14 12 23Q10 14 1 12Q10 10 12 1Z"/>',
	"hex": '<path d="m12 1 9 5v12l-9 5-9-5V6Z" stroke="#5d24b1" fill="#c785fd" stroke-width="1.7"/><path d="m5 7 7 5 7-5m-7 5v9" stroke="#fff" stroke-width="1.6"/><path d="m12 5 4 2-4 2.5L8 7Z" stroke="none" fill="#fff"/>',
	"bolt": '<path d="M14.6 2 3 14h7l-1 8 12-13h-8Z" fill="#ffd52c" stroke="#e78116" stroke-width="1.65"/>',
	"speaker": '<path d="M2 10q0-2 2-2h3l5-5v18l-5-5H4q-2 0-2-2Z" stroke-width="1.8" fill="#fff"/><path d="M16 8q4 4 0 8M19.5 4.8q6 7.2 0 14.4" stroke-width="2.1"/>',
	"mute": '<path d="M2 10q0-2 2-2h3l5-5v18l-5-5H4q-2 0-2-2Z" stroke-width="1.8" fill="#fff"/><path d="m16 9 6 6m-6 0 6-6"/>',
	"settings": '<path fill-rule="evenodd" fill="#fff" stroke="none" d="M10 1h4l1 2.7 1.6.7 2.6-1.1 2.6 2.9-1.2 2.6.5 1.3L24 11v3.3l-3 1-.6 1.5 1.1 2.4-2.9 2.6-2.4-1.2-1.5.6-.8 2.8H10l-.9-2.8-1.5-.6-2.5 1.2-2.8-2.9 1.1-2.5-.6-1.5L0 14v-3.8l2.8-.9.7-1.6-1.1-2.5 2.8-2.7 2.6 1.2L9 3.2Zm2 6.5a4.7 4.7 0 1 0 0 9.4 4.7 4.7 0 1 0 0-9.4"/>',
	"pen": '<path d="m3 21 5-1L21 7q1-1-4-5L4 15Z M14 5l5 5" stroke-width="2.1"/>',
	"help": '<circle cx="12" cy="12" r="10"/><path d="M9 9c0-4 7-4 6 0-.4 2-3 2-3 4m0 3.6v.1" stroke-width="2.25"/>',
	"play": '<path d="M6 4a1 1 0 0 1 1.5-1L21 11a1.1 1.1 0 0 1 0 2L7.5 21A1 1 0 0 1 6 20Z" fill="#fff" stroke-width="1.5"/>',
	"users": '<g fill="#fff" stroke="none"><circle cx="8" cy="7" r="4.5"/><circle cx="17.8" cy="6.6" r="4"/><path d="M0 21a8 8 0 0 1 16 0q0 1-1 1H1q-1 0-1-1M13 13Q23 9 24 19q0 1-1 1h-5q0-4-5-7"/></g>',
	"grid": '<g fill="#fff" stroke="none"><rect x="2" y="2" width="9" height="9" rx="2.3"/><rect x="13" y="2" width="9" height="9" rx="2.3"/><rect x="2" y="13" width="9" height="9" rx="2.3"/><rect x="13" y="13" width="9" height="9" rx="2.3"/></g>',
	"full": '<path d="M3 9V4h6m6 0h6v5m0 6v5h-6m-6 0H3v-5"/>',
	"back": '<path d="M8 5 2 11l6 6M3 11h11q8 0 8 9"/>',
}
static var _textures: Dictionary[String, ImageTexture] = {}


static func _texture(name: String) -> ImageTexture:
	if _textures.has(name):
		return _textures[name]
	if not PATHS.has(name):
		return null
	var image := Image.new()
	if image.load_svg_from_string(SVG % PATHS[name]) != OK:
		return null
	image.fix_alpha_edges()
	image.generate_mipmaps()
	var texture := ImageTexture.create_from_image(image)
	_textures[name] = texture
	return texture


static func icon(ui, name: String, p: Vector2, size: float, color: Color) -> void:
	if size <= 0.0 or color.a <= 0.0:
		return
	var texture := _texture(name)
	if texture == null:
		return
	var tint := Color(Color.WHITE, color.a) if name == "bolt" or name == "hex" else color
	var extent := Vector2.ONE * size
	ui.draw_texture_rect(texture, Rect2(p - extent * 0.5, extent), false, tint)

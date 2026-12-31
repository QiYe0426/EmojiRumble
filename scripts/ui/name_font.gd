extends RefCounted
## Only the UI character set ships in the download. Ask the browser to rasterize
## missing nickname characters locally instead of shipping a full CJK typeface.
const SIZE := 64
const ATLAS_SIDE := 8
var base: Font
var _seen := ""
var _canvas: JavaScriptObject

func attach(primary: Font) -> void:
	base = primary
	_canvas = JavaScriptBridge.get_interface("islandNames")

func include_text(raw: String) -> void:
	if _canvas == null or raw.is_empty():
		return
	var missing := ""
	for ch in raw:
		if not base.has_char(ch.unicode_at(0)) and not missing.contains(ch):
			missing += ch
	var new_glyph := false
	for ch in missing:
		if not _seen.contains(ch):
			new_glyph = true
			break
	if not new_glyph:
		return
	# Keep recent glyphs only, with room for all six players (8 chars each).
	var next := missing
	for ch in _seen:
		if next.length() == ATLAS_SIDE*ATLAS_SIDE:
			break
		if not next.contains(ch):
			next += ch
	_seen = next
	var data := JavaScriptBridge.js_buffer_to_packed_byte_array(_canvas.render(_seen,SIZE,ATLAS_SIDE))
	var width := SIZE*ATLAS_SIDE
	if data.size() != width*width*4:
		return
	var bitmap := Image.create_from_data(width,width,false,Image.FORMAT_RGBA8,data)
	bitmap.fix_alpha_edges()
	var atlas := FontFile.new()
	atlas.fixed_size = SIZE
	atlas.fixed_size_scale_mode = TextServer.FIXED_SIZE_SCALE_ENABLED
	atlas.set_cache_ascent(0,SIZE,54)
	atlas.set_cache_descent(0,SIZE,10)
	var key := Vector2i(SIZE,0)
	atlas.set_texture_image(0,key,0,bitmap)
	for i in _seen.length():
		var glyph := _seen.unicode_at(i)
		var pos := Vector2((i%ATLAS_SIDE)*SIZE,floori(float(i)/ATLAS_SIDE)*SIZE)
		atlas.set_glyph_advance(0,SIZE,glyph,Vector2(SIZE,0))
		atlas.set_glyph_offset(0,key,glyph,Vector2(0,-54))
		atlas.set_glyph_size(0,key,glyph,Vector2(SIZE,SIZE))
		atlas.set_glyph_uv_rect(0,key,glyph,Rect2(pos,Vector2(SIZE,SIZE)))
		atlas.set_glyph_texture_idx(0,key,glyph,0)
	base.fallbacks = [atlas]

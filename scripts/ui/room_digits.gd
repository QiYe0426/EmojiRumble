extends Control
## Six slots share one ordered sequence. Only filled slots and the first blank are selectable.
signal text_submitted(value: String)
signal text_changed(value: String)
signal paste_failed

const COUNT := 6
const PAD := Rect2(-22, -274, 555, 206)
const PAD_KEYS := ["1", "2", "3", "4", "5", "delete", "6", "7", "8", "9", "0", "close"]

var font: Font = preload("res://assets/fonts/IslandSC.ttf")
var text: String:
	get:
		return _digits
	set(value):
		_digits = _numeric(value).left(COUNT)
		_at = _digits.length()
		_gap = -1
		queue_redraw()

var _digits := ""
var _at := 0
# Delete moves the selection left. The next digit fills the gap the user just made.
var _gap := -1
var _hover := -1
var _pad_open := false
var _web_shortcut: JavaScriptObject
var _web_paste: JavaScriptObject
var _web_result: JavaScriptObject
var _web_error: JavaScriptObject


func _init() -> void:
	size = Vector2(511, 91)
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	focus_entered.connect(_focus)
	focus_exited.connect(_blur)
	mouse_exited.connect(_clear_hover)


func _focus() -> void:
	queue_redraw()
	if OS.has_feature("web"):
		if not _web_shortcut:
			_web_shortcut = JavaScriptBridge.create_callback(_allow_web_paste)
			_web_paste = JavaScriptBridge.create_callback(_receive_web_paste)
		var win := JavaScriptBridge.get_interface("window")
		win.addEventListener("keydown", _web_shortcut, true)
		win.addEventListener("paste", _web_paste, true)


func _exit_tree() -> void:
	_blur()


func _blur() -> void:
	if _web_shortcut:
		var win := JavaScriptBridge.get_interface("window")
		win.removeEventListener("keydown", _web_shortcut, true)
		win.removeEventListener("paste", _web_paste, true)
	_pad_open = false
	_web_result = null
	_web_error = null
	queue_redraw()


func _clear_hover() -> void:
	_hover = -1
	queue_redraw()


func _numeric(value: String) -> String:
	var result := ""
	for i in value.length():
		var n := value.unicode_at(i)
		if n >= 0xff10 and n <= 0xff19:
			n -= 0xff10 - 48
		if n >= 48 and n <= 57:
			result += String.chr(n)
			if result.length() > COUNT:
				break
	return result


func select_slot(index: int) -> void:
	_at = clampi(index, 0, mini(COUNT - 1, _digits.length()))
	_gap = -1
	if is_visible_in_tree():
		grab_focus()
	queue_redraw()


func paste_code(value: String) -> bool:
	var digits := _numeric(value)
	if digits.is_empty() or digits.length() > COUNT:
		return false
	if digits.length() == COUNT:
		text = digits
	else:
		if _gap < 0 and _at == COUNT:
			return false
		var start := _gap if _gap >= 0 else _at
		var skip := digits.length() - (1 if _gap >= 0 else 0)
		_digits = (_digits.left(start) + digits + _digits.substr(start + skip)).left(COUNT)
		_at = mini(start + digits.length(), COUNT)
		_gap = -1
		queue_redraw()
	text_changed.emit(_digits)
	return true


func _remove() -> void:
	if _digits.is_empty():
		return
	_gap = mini(_at, _digits.length() - 1)
	_digits = _digits.erase(_gap, 1)
	_at = maxi(0, _gap - 1)
	queue_redraw()
	text_changed.emit(_digits)


func paste_from_clipboard() -> void:
	if not is_visible_in_tree():
		return
	grab_focus()
	_pad_open = false
	queue_redraw()
	if not OS.has_feature("web"):
		if not paste_code(DisplayServer.clipboard_get()):
			paste_failed.emit()
		return
	# On Web the synchronous DisplayServer value may predate this clipboard read.
	var browser := JavaScriptBridge.get_interface("navigator")
	if not browser.clipboard or not browser.clipboard.readText:
		paste_failed.emit()
		return
	_web_result = JavaScriptBridge.create_callback(_read_clipboard)
	_web_error = JavaScriptBridge.create_callback(_read_error)
	browser.clipboard.readText().then(_web_result, _web_error)


func _read_clipboard(args: Array) -> void:
	if is_visible_in_tree() and has_focus() and not paste_code(str(args[0])):
		paste_failed.emit()


func _read_error(_args: Array) -> void:
	if is_visible_in_tree() and has_focus():
		paste_failed.emit()


func _allow_web_paste(args: Array) -> void:
	# The Web export cancels every canvas keydown. Let the browser dispatch paste,
	# scoped to this control so the native nickname editor continues to work.
	if not is_visible_in_tree() or not has_focus():
		return
	var event: JavaScriptObject = args[0]
	if event.target.tagName == "CANVAS" and (((event.ctrlKey or event.metaKey) and event.code == "KeyV") or
			(event.shiftKey and event.code == "Insert")):
		event.stopPropagation()


func _receive_web_paste(args: Array) -> void:
	if not is_visible_in_tree() or not has_focus():
		return
	var event: JavaScriptObject = args[0]
	if event.target.tagName != "CANVAS" or not event.clipboardData:
		return
	event.preventDefault()
	if not paste_code(str(event.clipboardData.getData("text/plain"))):
		paste_failed.emit()


func _key(event: InputEventKey) -> bool:
	var k := event.keycode
	if (event.is_command_or_control_pressed() and k == KEY_V) or (event.shift_pressed and k == KEY_INSERT):
		if not event.echo:
			paste_from_clipboard()
		return true
	if event.alt_pressed or event.ctrl_pressed or event.meta_pressed:
		return false
	match k:
		KEY_ENTER, KEY_KP_ENTER:
			_pad_open = false
			queue_redraw()
			if not event.echo:
				text_submitted.emit(text)
		KEY_DELETE, KEY_BACKSPACE:
			_remove()
		KEY_LEFT:
			select_slot(mini(_at, COUNT - 1) - 1)
		KEY_RIGHT:
			select_slot(_at + 1)
		KEY_HOME:
			select_slot(0)
		KEY_END:
			select_slot(_digits.length())
		_:
			if k >= KEY_KP_0 and k <= KEY_KP_9:
				paste_code(str(k - KEY_KP_0))
			elif k >= KEY_0 and k <= KEY_9 and not event.shift_pressed:
				paste_code(str(k - KEY_0))
			elif event.unicode and not _numeric(String.chr(event.unicode)).is_empty():
				paste_code(String.chr(event.unicode))
			else:
				return false
	return true


func _has_point(point: Vector2) -> bool:
	return Rect2(Vector2.ZERO, size).has_point(point) or (_pad_open and PAD.has_point(point))


func _input(event: InputEvent) -> void:
	if not has_focus():
		return
	if _pad_open and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_pad_open = false
		queue_redraw()
		get_viewport().set_input_as_handled()
	elif ((event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or
			(event is InputEventScreenTouch and event.pressed)):
		if not _has_point(make_canvas_position_local(event.position)):
			release_focus()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and has_focus() and _key(event):
		accept_event()
	elif event is InputEventMouseMotion:
		var over := _slot_at(event.position)
		if over != _hover:
			_hover = over
			queue_redraw()
	elif event is InputEventScreenTouch and event.pressed:
		_press(event.position, true)
		accept_event()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if event.device != InputEvent.DEVICE_ID_EMULATION:
			_press(event.position, false)
		accept_event()


func _press(point: Vector2, touch: bool) -> void:
	if _pad_open and PAD.has_point(point):
		for i in PAD_KEYS.size():
			if not _pad_key(i).has_point(point):
				continue
			match PAD_KEYS[i]:
				"delete": _remove()
				"close": _pad_open = false
				_: paste_code(PAD_KEYS[i])
			queue_redraw()
			return
		return
	var slot := _slot_at(point)
	if slot >= 0:
		_pad_open = touch
		select_slot(slot)


func _slot(i: int) -> Rect2:
	var width := (size.x - 61.) / COUNT
	return Rect2(i * (width + 10.) + (11. if i >= 3 else 0.), 0, width, size.y)


func _slot_at(point: Vector2) -> int:
	for i in COUNT:
		if _slot(i).has_point(point):
			return i
	return -1


func _pad_key(i: int) -> Rect2:
	return Rect2(PAD.position + Vector2(14 + (i % 6) * 90, 14 + floori(i / 6.) * 93), Vector2(77, 80))


func _box(rect: Rect2, fill: Color, radius: int, border := 0, edge := Color.TRANSPARENT) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(radius)
	style.set_border_width_all(border)
	style.border_color = edge
	draw_style_box(style, rect)


func _label(value: String, center: Vector2, px: int, ink: Color) -> void:
	var offset := Vector2(-font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x,
			font.get_ascent(px) - font.get_descent(px)) * 0.5
	draw_string(font, (center + offset).round(), value, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink)


func _draw() -> void:
	for i in COUNT:
		var rect := _slot(i)
		var active := has_focus() and i == mini(_at, COUNT - 1)
		var filled := i < _digits.length()
		var border := Color("cbb7ec") if filled else Color("e1d1f4")
		if active:
			_box(rect.grow(4.), Color("dfd5ff"), 22)
			_box(rect, Color("f5f1ff"), 18, 5, Color("6a3cf0"))
		else:
			_box(rect, Color.WHITE if filled else Color("e9def8"), 18, 3,
					Color("a889ec") if i == _hover else border)
			if not filled:
				_box(rect.grow_individual(-3., -7., -3., -3.), Color("f4edff"), 15)
		if filled:
			_label(_digits[i], rect.get_center(), 49, Color("4f21c0") if active else Color("5623ba"))
		else:
			_box(Rect2(rect.get_center() - Vector2(11, 3), Vector2(22, 6)),
					Color("7045eb") if active else Color("cebee0"), 3)
		if active and _gap >= 0:
			var x := rect.position.x + 8. if _gap == 0 else rect.end.x - 12.
			_box(Rect2(x, size.y * .25, 4., size.y * .5), Color("693eec"), 2)
	if _pad_open:
		_draw_pad()


func _draw_pad() -> void:
	_box(PAD.grow(2.), Color("c1a9e8"), 30)
	_box(PAD, Color("fffbf5"), 28)
	for i in PAD_KEYS.size():
		var rect := _pad_key(i)
		var c := rect.get_center()
		var key: String = PAD_KEYS[i]
		var fill := Color("ffe3ed") if key == "delete" else (Color("6342e3") if key == "close" else Color("eee5ff"))
		_box(rect, fill, 16)
		if key == "delete":
			var line := Color("a6254d")
			draw_polyline(PackedVector2Array([c + Vector2(-23, 0), c + Vector2(-9, -14),
					c + Vector2(19, -14), c + Vector2(19, 14), c + Vector2(-9, 14), c + Vector2(-23, 0)]), line, 4., true)
			draw_line(c + Vector2(-3, -6), c + Vector2(9, 6), line, 4., true)
			draw_line(c + Vector2(-3, 6), c + Vector2(9, -6), line, 4., true)
		elif key == "close":
			draw_polyline(PackedVector2Array([c + Vector2(-14, -6), c + Vector2(0, 7), c + Vector2(14, -6)]),
					Color.WHITE, 6., true)
		else:
			_label(key, c, 36, Color("47196b"))

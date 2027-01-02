extends RefCounted
## One local input profile per installation, never part of a room snapshot.
## Positive values are physical key codes, negative values are mouse buttons.
enum GrabMode { TOWARD, MANUAL, OFF }
enum LedgeMode { DIRECTIONAL, SEPARATE }

const DEFAULTS := {
	"forward":[KEY_W,0,0], "left":[KEY_A,0,0], "backward":[KEY_S,0,0], "right":[KEY_D,0,0],
	"jump":[KEY_SPACE,0,0], "punch":[-MOUSE_BUTTON_LEFT,KEY_J,0],
	"grab_edge":[KEY_F,0,0],
	"dash":[-MOUSE_BUTTON_RIGHT,KEY_K,KEY_SHIFT],
	"throw":[KEY_G,-MOUSE_BUTTON_XBUTTON1,0], "dive":[KEY_V,KEY_CTRL,-MOUSE_BUTTON_XBUTTON2],
	"skill":[KEY_R,KEY_L,0], "use":[KEY_E,0,0], "focus":[KEY_Q,0,0],
	"turn_left":[KEY_LEFT,0,0], "turn_right":[KEY_RIGHT,0,0],
	"tilt_up":[KEY_UP,0,0], "tilt_down":[KEY_DOWN,0,0],
	"zoom_in":[-MOUSE_BUTTON_WHEEL_UP,0,0], "zoom_out":[-MOUSE_BUTTON_WHEEL_DOWN,0,0],
}
const TITLES := {
	"forward":"前进", "left":"左移", "backward":"后退", "right":"右移",
	"jump":"跳跃", "grab_edge":"手动抓边", "punch":"出拳 / 蓄力", "dash":"冲刺",
	"throw":"抓投 / 举冰", "dive":"空中下砸", "skill":"英雄技能", "use":"投掷炸弹",
	"focus":"转向对手", "turn_left":"视角向左", "turn_right":"视角向右",
	"tilt_up":"抬高视角", "tilt_down":"压低视角", "zoom_in":"拉近镜头", "zoom_out":"拉远镜头",
}
const HELD := ["forward","left","backward","right","grab_edge","punch","skill","turn_left","turn_right","tilt_up","tilt_down"]
const MOUSE_NAMES := {
	-MOUSE_BUTTON_LEFT:"左键", -MOUSE_BUTTON_MIDDLE:"中键", -MOUSE_BUTTON_RIGHT:"右键",
	-MOUSE_BUTTON_XBUTTON1:"侧键1", -MOUSE_BUTTON_XBUTTON2:"侧键2",
	-MOUSE_BUTTON_WHEEL_UP:"上滚", -MOUSE_BUTTON_WHEEL_DOWN:"下滚",
}
const SPECIAL_KEYS := {KEY_SHIFT:"Shift", KEY_CTRL:"Ctrl", KEY_SPACE:"空格", KEY_LEFT:"左箭头", KEY_RIGHT:"右箭头", KEY_UP:"上箭头", KEY_DOWN:"下箭头"}

var slots:Dictionary = DEFAULTS.duplicate(true)
var held := {}
var grab_mode := GrabMode.TOWARD
var ledge_mode := LedgeMode.DIRECTIONAL

static func code_for(event:InputEvent) -> int:
	if event is InputEventMouseButton:
		return -event.button_index
	if event is InputEventKey:
		return event.physical_keycode if event.physical_keycode else event.keycode
	return 0

static func label(code:int) -> String:
	if code==0:
		return "+"
	if code<0:
		return MOUSE_NAMES.get(code,"")
	if code in SPECIAL_KEYS:
		return SPECIAL_KEYS[code]
	if code>=KEY_KP_0 and code<=KEY_KP_9:
		return "Num%d"%(code-KEY_KP_0)
	return OS.get_keycode_string(code)

func primary(action:String) -> String:
	for code:int in slots[action]:
		if code!=0:
			return label(code)
	return ""

func labels(action:String) -> String:
	var names := PackedStringArray()
	for code:int in slots[action]:
		if code!=0:
			names.append(label(code))
	return " / ".join(names)

func owner(code:int) -> String:
	if code!=0:
		for action:String in slots:
			if code in slots[action]:
				return action
	return ""

static func _supported(action:String, code:int) -> bool:
	if code<0:
		var wheel := code in [-MOUSE_BUTTON_WHEEL_UP,-MOUSE_BUTTON_WHEEL_DOWN]
		return code in MOUSE_NAMES and not (wheel and action in HELD)
	return (code>=KEY_A and code<=KEY_Z and code!=KEY_M) or (code>=KEY_0 and code<=KEY_9) or (code>=KEY_KP_0 and code<=KEY_KP_9) or code in SPECIAL_KEYS

func check(action:String, index:int, code:int) -> String:
	if code!=0 and not _supported(action,code):
		if code in [-MOUSE_BUTTON_WHEEL_UP,-MOUSE_BUTTON_WHEEL_DOWN]:
			return "这个动作需要按住，请换一个键"
		return "此键不可用，请试试字母、数字或鼠标按键"
	var old:int = slots[action][index]
	if code==0 and old!=0 and slots[action].count(0)>=2:
		return "每个动作至少保留一个键"
	var other := owner(code)
	if other!="" and other!=action:
		if old==0 and slots[other].count(0)>=2:
			return "请先给「%s」添加备用键"%TITLES[other]
		if old!=0 and not _supported(other,old):
			return "「%s」不能使用滚轮，请换一个键"%TITLES[other]
	return ""

func assign(action:String, index:int, code:int) -> bool:
	if check(action,index,code)!="":
		return false
	var other := owner(code)
	if other!="":
		slots[other][slots[other].find(code)] = slots[action][index]
	slots[action][index] = code
	held.clear()
	return true

func reset() -> void:
	slots = DEFAULTS.duplicate(true)
	held.clear()

func save_to(path:String) -> Error:
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value("controls","bindings",slots)
	cfg.set_value("controls","grab_mode",grab_mode)
	cfg.set_value("controls","ledge_mode",ledge_mode)
	return cfg.save(path)

func _add_grab_binding(seen:Dictionary) -> void:
	# Older profiles may already use F. Keep every existing binding intact.
	var options := [KEY_F, KEY_C, KEY_X]
	options.append_array(range(KEY_A, KEY_Z + 1))
	options.append_array(range(KEY_0, KEY_9 + 1))
	options.append_array(range(KEY_KP_0, KEY_KP_9 + 1))
	options.append_array(SPECIAL_KEYS.keys())
	options.append_array(MOUSE_NAMES.keys())
	for code:int in options:
		if not seen.has(code) and _supported("grab_edge",code):
			slots["grab_edge"] = [code,0,0]
			return

func load_from(cfg:ConfigFile) -> void:
	# An incomplete or corrupt profile must not disable a required action.
	reset()
	var mode:Variant = cfg.get_value("controls","grab_mode",GrabMode.TOWARD)
	grab_mode = mode if mode is int and mode in GrabMode.values() else GrabMode.TOWARD
	var ledge:Variant = cfg.get_value("controls","ledge_mode",LedgeMode.DIRECTIONAL)
	ledge_mode = ledge if ledge is int and ledge in LedgeMode.values() else LedgeMode.DIRECTIONAL
	var saved:Variant = cfg.get_value("controls","bindings",{})
	if not saved is Dictionary:
		return
	var seen := {}
	for action:String in DEFAULTS:
		if action=="grab_edge" and not saved.has(action):
			continue
		var row:Variant = saved.get(action)
		if not row is Array or row.size()!=3 or row.count(0)==3:
			return
		for code in row:
			if not code is int:
				return
			if code!=0:
				if seen.has(code) or not _supported(action,code):
					return
				seen[code] = true
	for action:String in DEFAULTS:
		if saved.has(action):
			slots[action] = saved[action].duplicate()
	if not saved.has("grab_edge"):
		_add_grab_binding(seen)

func down(action:String) -> bool:
	for code:int in slots[action]:
		if held.has(code):
			return true
	return false

func input_action(event:InputEvent) -> String:
	var code := code_for(event)
	var action := owner(code)
	if action not in HELD:
		return action if event.is_pressed() else ""
	# Keep a charge active until every bound input is released.
	var was_down := down(action)
	if event.is_pressed():
		held[code] = true
	else:
		held.erase(code)
	return action if was_down!=down(action) else ""

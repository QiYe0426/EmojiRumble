extends RefCounted

const Game = preload("res://scripts/sim/match.gd")

## 将 TEXT_PATH 填为 assets/ui 下 JSON 文件的 res:// 路径。留空时不读取文件。
## 格式为 {"<Game.hero(skin).code>": {"brief": "...", "details": "..."}}。
## 每个字段都是可选字符串。新增界面文字时同步更新字库。
const TEXT_PATH := ""

var _entries: Dictionary = {}


func _init() -> void:
	if TEXT_PATH.is_empty():
		return
	var file := FileAccess.open(TEXT_PATH, FileAccess.READ)
	if file == null:
		return
	var json := JSON.new()
	if json.parse(file.get_as_text()) == OK and json.data is Dictionary:
		_entries = json.data


func _text(skin: int, field: String) -> String:
	if _entries.is_empty() or skin < 0 or skin >= Game.hero_count():
		return ""
	var entry = _entries.get(Game.hero(skin).code)
	if not entry is Dictionary:
		return ""
	var value = entry.get(field)
	return value.strip_edges() if value is String else ""


func brief(skin: int) -> String:
	return _text(skin, "brief")


func details(skin: int) -> String:
	return _text(skin, "details")

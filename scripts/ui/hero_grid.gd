extends RefCounted
## Hero ids always follow the registry, independent of room seats or search order.
const Game = preload("res://scripts/sim/match.gd")
const Visuals = preload("res://scripts/fighter/hero_visual_registry.gd")
const Menu = preload("res://scripts/ui/menu_view.gd")
const COLS := 6
const PAGE_SIZE := 2 * COLS
const CELL := Vector2(134, 145)
const STEP := Vector2(149, 162)

var _results: Array[int] = []
var _page := 0
var _size := Vector2(962, 364)


func open(ui, skin: int) -> void:
	filter_heroes("")
	_page = clampi(floori(float(skin) / PAGE_SIZE), 0, _last_page())
	# Keep the focused input still as the filter narrows down the grid.
	_size.y = 364. + (STEP.y if _results.size() > COLS else 0.) + (68. if _last_page() > 0 else 0.)
	ui.hero_search.position = Vector2(281, ui.C.y - _size.y * .5 + 101)
	ui.hero_search.placeholder_text = "搜索英雄或技能"


func filter_heroes(value: String) -> void:
	var query := value.strip_edges()
	_page = 0
	_results.clear()
	for id in Game.hero_count():
		if query.is_empty() or Visuals.hero_name(id).containsn(query) or Game.hero(id).skill_name.containsn(query):
			_results.append(id)


func select_first(ui) -> void:
	var index := _page * PAGE_SIZE
	if index < _results.size():
		ui.root.activate("skin:%d" % _results[index])


func _last_page() -> int:
	return maxi(0, ceili(float(_results.size()) / PAGE_SIZE) - 1)


func step(delta: int) -> void:
	_page = clampi(_page + delta, 0, _last_page())


func _cell(ui, id: int, chosen: bool, at: Vector2) -> void:
	var key := "skin:%d" % id
	var p := Menu.target(ui, key, at, CELL)
	var fill := Color("eee5ff") if chosen else Color("f1e9ff")
	if ui.hovered == key:
		fill = Color("e3d4ff")
	ui.box(at + Vector2(0, 5), CELL, Color("b6a0f0") if chosen else Color("dfd2ee"), 22)
	ui.box(p, CELL, fill, 22, 4 if chosen else 0, Color("7548f8"))
	ui.draw_texture_rect(Visuals.portrait(id), Rect2(p - Vector2(46.5, 64), Vector2(93, 93)), false)
	ui.fitted(Visuals.hero_name(id), p + Vector2(0, 45), CELL.x - 14, 20,
			Menu.PURPLE if chosen else Menu.INK, 0, true)
	if chosen:
		var mark := p + Vector2(58, -66)
		ui.draw_circle(mark, 16, Menu.CREAM, true, -1, true)
		ui.draw_circle(mark, 13, Menu.PURPLE, true, -1, true)
		Menu.Icon.icon(ui, "check", mark, 18, Color.WHITE)


func _pager(ui, y: float) -> void:
	var last := _last_page()
	if last == 0:
		return
	ui.text("%d / %d" % [_page + 1, last + 1], Vector2(720, y - 1), 21, Menu.INK, 0, Menu.INK, true)
	for side in [-1, 1]:
		var enabled: bool = _page + side >= 0 and _page + side <= last
		var p := Vector2(720 + 87 * side, y)
		var size := Vector2(54, 45)
		if enabled:
			p = Menu.target(ui, "roster_prev" if side < 0 else "roster_next", p, size)
		ui.box(p, size, Menu.PALE if enabled else Color("f5eef8"), 16)
		Menu.Icon.icon(ui, "left" if side < 0 else "right", p, 22, Menu.INK if enabled else Color("c9b7d4"))


func draw(ui, skin: int) -> void:
	Menu.dialog(ui, "全部英雄", _size)
	var top: float = ui.C.y - _size.y * .5
	var count := "%d 位英雄" % _results.size()
	ui.text(count, Vector2(1159 + ui.text_offset(count, 21).x, top + 130), 21, Menu.SUB)
	if _results.is_empty():
		ui.text("没找到英雄，换个名字或技能试试", Vector2(720, top + 251), 22, Menu.SUB)
		return
	var start := _page * PAGE_SIZE
	for i in mini(PAGE_SIZE, _results.size() - start):
		var id := _results[start + i]
		var p := Vector2(347.5, top + 253) + STEP * Vector2(i % COLS, floori(float(i) / COLS))
		_cell(ui, id, id == skin, p)
	_pager(ui, top + _size.y - 59.)

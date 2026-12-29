extends SceneTree
## Drive the actual menus with local viewport events. Verify the automation
## save target before changing any setting, and remove only that test file.
var world
var frame := 0
var checks := 0
var failures := 0
var file := ""
var before_drag := ""

func _initialize() -> void:
	var expected := "user://test_controls_%d.cfg" % OS.get_process_id()
	if FileAccess.file_exists(expected):
		printerr("Sensitivity test target already exists, leaving it unchanged.")
		quit(1)
		return
	file = expected
	world = load("res://main.tscn").instantiate()
	root.add_child.call_deferred(world)

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", label)

func _value(expected: float, label: String) -> void:
	_check(is_equal_approx(world.sensitivity,expected),label)

func _press(p: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = p
	event.global_position = p
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	root.push_input(event,true)

func _click(x: int, y: int) -> void:
	_press(Vector2(x,y),true)
	_press(Vector2(x,y),false)

func _drag(x: int, y: int) -> void:
	var event := InputEventMouseMotion.new()
	event.position = Vector2(x,y)
	event.global_position = event.position
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(event,true)

func _escape() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.physical_keycode = KEY_ESCAPE
	event.pressed = true
	root.push_input(event,true)

func _turn() -> void:
	var event := InputEventMouseMotion.new()
	event.relative = Vector2(50,20)
	root.push_input(event,true)

func _process(_dt: float) -> bool:
	if world == null or not world.is_node_ready():
		return false
	frame += 1
	match frame:
		2:
			if world.settings_path != file or not world._automated:
				printerr("Expected an isolated automation settings file.")
				quit(1)
				return false
			world.audio.muted = true
			world.ui.nickname.text = "队长"
			world.activate("save_nickname")
			before_drag = FileAccess.get_file_as_string(file)
			_check(before_drag.contains("队长"),"nickname saved to isolated file")
		4:
			_value(1., "default")
			_click(781,55)
			_check(world.popup=="settings","home settings")
		6:
			_press(Vector2(468,405),true)
			_value(.2,"minimum")
			_drag(800,405)
			_value(2.05,"nearest 0.05 step")
			_drag(1190,610)
			_value(3.0,"drag outside the track clamps to maximum")
			_drag(242,580)
			_value(.2,"drag left clamps to minimum")
			_check(FileAccess.get_file_as_string(file)==before_drag,"no writes while dragging")
			_press(Vector2(720,509),false)
			_value(1.6,"release over Done still adjusts the slider")
			_check(world.popup=="settings","drag does not trigger underlying buttons")
			_check(FileAccess.file_exists(file),"release saves")
			world.set_sensitivity(.3,false)
			world.load_sensitivity()
			_check(world.nickname=="队长","saving sensitivity preserves nickname")
			_value(1.6,"reload from disk")
			_click(916,354)
			_value(1.0,"one-click reset")
			_click(792,405)
			_value(2.0,"click anywhere on the track")
			_click(861,519)
			_check(world.popup=="","close settings")
		9:
			_click(335,480)
			_check(world.popup=="solo","select player count after choosing solo")
		10:
			_click(720,514)
			_check(world.page=="select","hero selection")
		11:
			_click(312,723)
			_check(world.page=="game","match start")
		12:
			var yaw: float = world.yaw
			var pitch: float = world.pitch
			_turn()
			_check(is_equal_approx(world.yaw-yaw,.34) and is_equal_approx(world.pitch-pitch,.104),
				"mouse look applies saved multiplier on both axes")
			_escape()
			_check(world.popup=="pause","pause")
		15:
			_value(2.0,"pause opens with shared setting")
			_click(513,263)
			_value(.45,"pause slider")
			_click(620,562)
			_check(world.popup=="help","combat help")
		18:
			_escape()
			_check(world.popup=="pause","return from help")
		21:
			_click(916,212)
			_value(1.,"pause reset")
			world.set_sensitivity(3.,false)
			world.load_sensitivity()
			_value(1.,"reset persists")
			_click(720,356)
			_check(world.popup=="","resume")
			var yaw: float = world.yaw
			_turn()
			_check(is_equal_approx(world.yaw-yaw,.17),"default yaw speed restored")
			if FileAccess.file_exists(file):
				_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(file)) == OK,
					"remove automation-only settings")
			print("Sensitivity: %d checks, %d failures" % [checks,failures])
			quit(1 if failures else 0)
	return false

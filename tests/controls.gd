extends SceneTree
# Send ordinary Godot viewport events. No global desktop input.
var world
var n := 0
var failed := false
var saved := 0.0

func _initialize() -> void:
	world = load("res://main.tscn").instantiate()
	root.add_child.call_deferred(world)

func verify(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL: ",label)
		failed = true

func click(p: Vector2) -> void:
	for b in [true,false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = b
		ev.position = p
		ev.global_position = p
		root.push_input(ev, true)

func key(code: Key, down: bool = true) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = down
	root.push_input(ev,true)

func button(index: MouseButton, down: bool = true) -> void:
	var ev:=InputEventMouseButton.new()
	ev.button_index=index
	ev.pressed=down
	root.push_input(ev,true)

func _process(_dt: float) -> bool:
	if not world.is_node_ready():
		return false
	n += 1
	match n:
		5:
			world.audio.muted = true
			click(Vector2(1227,55))
			verify(world.popup == "help", "help")
		8:
			click(Vector2(1086,122))
			verify(world.popup == "", "close help")
		12:
			click(Vector2(1064,707))
			verify(world.me==3,"select skin by portrait")
			key(KEY_LEFT)
			verify(world.me==2,"select skin by keyboard")
		17:
			click(Vector2(335,590))
			verify(world.popup=="online" and world.ui.code.visible, "online popup")
		18:
			world.ui.code.text = "123"
			click(Vector2(909,463))
			verify(not world.status.is_empty() and world.room.mode==0, "reject incomplete room code")
		19:
			click(Vector2(856,264))
			verify(world.popup=="lan" and world.ui.ip.visible, "LAN popup")
		21:
			world.ui.ip.text = "not an IP"
			click(Vector2(911,445))
			verify(not world.status.is_empty() and world.room.mode==0, "reject invalid address")
			key(KEY_ESCAPE)
			verify(world.popup=="" and not world.ui.ip.visible, "close LAN form")
		26:
			click(Vector2(335,480))
			verify(world.page=="game", "new game")
			world.game.countdown = 0.0
			var mouse := InputEventMouseMotion.new()
			mouse.relative = Vector2(436,45)
			root.push_input(mouse,true)
			key(KEY_SPACE)
		34:
			verify(world.game.players[world.me].v.y>0.0,"jump")
			verify(world.game.players[world.me].facing.dot(Vector3.RIGHT)>0.97,"motion turns the avatar")
			verify(world.view_forward().dot(Vector3.RIGHT)>0.97,"view and aim agree")
			click(Vector2(740,488))
		41:
			verify(world.game.players[world.me].recovery>0, "left click punch")
			key(KEY_ESCAPE)
			verify(world.popup=="pause", "pause")
			saved = world.game.clock
		50:
			verify(world.game.clock==saved,"paused clock")
			click(Vector2(720,356))
			verify(world.popup=="", "resume")
			world.game.players[world.me].held = 1
			key(KEY_E)
		56:
			verify(world.game.players[world.me].bolt>7.0,"E activates held item")
			world.game.players[world.me].recovery = 0.0
			key(KEY_R)
		60:
			verify(world.game.players[world.me].skill_cd>0,"R activates fighter skill")
			world.game.players[world.me].score = 5
			world.game.winner = world.me
		65:
			verify(world.page=="over","score screen")
			click(Vector2(851,651))
			verify(world.page=="game" and world.game.players[world.me].score==0, "rematch")
			world.game.countdown = 0.0
			for f in world.game.players:
				if f.id!=world.me:
					f.dead=99
			key(KEY_C)
		73:
			verify(world.game.players[world.me].guard>0.6 and world.shields[world.me].visible,"C raises the shield")
			key(KEY_C,false)
		78:
			verify(not world.shields[world.me].visible,"C release lowers the shield")
			key(KEY_G)
		79:
			verify(world.game.players[world.me].throw_cd>0,"G starts a throw")
			key(KEY_SPACE)
		91:
			key(KEY_CTRL)
		93:
			verify(world.game.players[world.me].diving,"Ctrl starts a dive")
			button(MOUSE_BUTTON_RIGHT)
		95:
			verify(not world.game.players[world.me].diving and world.game.players[world.me].dash>0,"right click cancels dive")
			world.game.players[world.me].guard_cd=0.0
			button(MOUSE_BUTTON_MIDDLE)
		97:
			verify(world.shields[world.me].visible,"middle button guards")
			button(MOUSE_BUTTON_MIDDLE,false)
			world.game.players[world.me].throw_cd=0.0
			button(MOUSE_BUTTON_XBUTTON1)
		99:
			verify(world.game.players[world.me].throw_cd>0,"mouse side button throws")
			button(MOUSE_BUTTON_XBUTTON2)
		101:
			verify(world.game.players[world.me].diving,"second side button dives")
			key(KEY_ESCAPE)
		104:
			click(Vector2(720,460))
			verify(world.page=="home" and world.popup=="", "back to title")
			verify(not world.shields[world.me].visible,"no shield on title")
		109:
			print("Viewport input smoke: ", "FAIL" if failed else "OK")
			quit(1 if failed else 0)
	return false


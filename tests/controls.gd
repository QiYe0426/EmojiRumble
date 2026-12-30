extends SceneTree
# Send ordinary Godot viewport events. No global desktop input.
var world
var n := 0
var failed := false
var saved := 0.0
var file := ""

func _initialize() -> void:
	file = "user://test_controls_%d.cfg" % OS.get_process_id()
	if FileAccess.file_exists(file):
		printerr("Viewport test target already exists, leaving it unchanged.")
		quit(1)
		return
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
	if not world or not world.is_node_ready():
		return false
	if n==63 and world.page=="game" and world.victory.elapsed<world.Victory.DURATION:
		return false
	n += 1
	match n:
		3:
			if not world._automated or world.settings_path != file:
				printerr("Expected an isolated automation settings file.")
				quit(1)
				return false
			verify(AudioServer.is_bus_mute(0),"automated sessions mute all output buses")
			world._mouse(true)
			verify(Input.mouse_mode==Input.MOUSE_MODE_VISIBLE,"automated play never captures the pointer")
			world.audio.muted = true
			verify(world.popup=="nickname" and world.ui.nickname.visible,"initial nickname form")
			key(KEY_ESCAPE)
			verify(world.popup=="nickname","first nickname required")
			click(Vector2(796,537))
			verify(world.popup=="nickname" and world.status!="","empty nickname rejected")
			click(Vector2(554,537))
			verify(not world.ui.nickname.text.is_empty(),"random name")
			world.ui.nickname.text="海岛队长"
		4:
			key(KEY_ENTER)
			key(KEY_ENTER,false)
		5:
			verify(world.popup=="" and world.nickname=="海岛队长","nickname entered")
			if world.popup=="nickname":
				click(Vector2(796,537))
		6:
			click(Vector2(948,55))
			verify(world.popup == "help", "help")
		8:
			click(Vector2(1086,122))
			verify(world.popup == "", "close help")
		10:
			click(Vector2(1283,55))
			verify(world.popup=="nickname" and world.ui.nickname.text=="海岛队长","edit nickname")
		12:
			world.ui.nickname.text="未保存"
			key(KEY_ESCAPE)
			verify(world.popup=="" and world.nickname=="海岛队长","cancel rename")
		14:
			verify(not world.ui.hits.has("count:2") and not world.ui.hits.has("prev"),"home only shows game modes and utility buttons")
		17:
			click(Vector2(335,590))
			verify(world.popup=="online" and world.ui.code.visible, "online popup")
		18:
			click(Vector2(776,212))
			verify(world.player_count==4 and world.game.player_count==4,"online host count")
			world.ui.code.text = "123"
			click(Vector2(909,505))
			verify(not world.status.is_empty() and world.room.mode==0, "reject incomplete room code")
		19:
			click(Vector2(856,300))
			verify(world.popup=="lan" and world.ui.ip.visible, "LAN popup")
		21:
			world.ui.ip.text = "not an IP"
			click(Vector2(911,505))
			verify(not world.status.is_empty() and world.room.mode==0, "reject invalid address")
			key(KEY_ESCAPE)
			verify(world.popup=="" and not world.ui.ip.visible, "close LAN form")
		23:
			click(Vector2(335,480))
			verify(world.popup=="solo","single-player count prompt")
		24:
			for players in range(6,1,-1):
				click(Vector2(624+(players-2)*76,394))
				verify(world.player_count==players,"set player count")
			click(Vector2(720,514))
			verify(world.page=="select","single-player selection")
		25:
			verify(world.game.players[1].active and not world.game.players[2].active,"two active seats")
			verify(world.ui.hit_test(Vector2(578,550))=="","closed seats are decorations")
			for skin in range(6):
				var row := floori(skin/3.0)
				click(Vector2(761+124*(skin%3)+62*row,352+108*row))
				verify(world.game.players[world.me].skin==skin,"all six heroes selectable in a duel")
			key(KEY_LEFT)
			verify(world.game.players[world.me].skin==4,"select skin by keyboard")
			key(KEY_W)
			verify(world.game.players[world.me].skin==1,"W goes up one row")
			key(KEY_S)
			verify(world.game.players[world.me].skin==4,"S goes down one row")
			click(Vector2(1009,352))
			verify(world.game.players[world.me].skin==2,"select skin by portrait")
		26:
			click(Vector2(312,723))
			verify(world.page=="game", "new game")
			verify(world.game.players[world.me].hp==0 and not world.game.players[2].active,"damage starts at zero; inactive seats stay closed")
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
			var powerup=world.game.drops[0]
			powerup.delay=0.
			powerup.life=10.
			powerup.p=world.game.players[world.me].p
			powerup.kind=world.Game.BOLT
		56:
			verify(world.game.players[world.me].bolt==1.0 and world.game.players[world.me].held<0,"contact arms lightning without E")
			world.game.players[world.me].recovery = 0.0
			key(KEY_R)
		58:
			verify(world.game.players[world.me].skill_cd==0. and world._preview_skin==2,"R previews before release")
			key(KEY_R,false)
		60:
			verify(world.game.players[world.me].skill_cd>0,"releasing R activates fighter skill")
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
			verify(world.controls.owner(KEY_C)=="" and world.controls.owner(-MOUSE_BUTTON_MIDDLE)=="" and world.controls.owner(KEY_F)=="","retired default bindings are free")
		73:
			key(KEY_C)
			key(KEY_F)
			button(MOUSE_BUTTON_MIDDLE)
			verify(world._keys==0 and world.controls.held.is_empty(),"unused buttons cannot trigger an action")
			key(KEY_C,false)
			key(KEY_F,false)
			button(MOUSE_BUTTON_MIDDLE,false)
		78:
			key(KEY_G)
		79:
			verify(world.game.players[world.me].throw_cd>0,"G starts a throw")
			key(KEY_SPACE)
		91:
			key(KEY_CTRL)
		93:
			verify(world.game.players[world.me].dive_windup>0,"Ctrl starts a dive")
			button(MOUSE_BUTTON_RIGHT)
		95:
			verify(not world.game.players[world.me].diving and world.game.players[world.me].dash>0,"right click cancels dive")
		97:
			world.game.players[world.me].throw_cd=0.0
			button(MOUSE_BUTTON_XBUTTON1)
		99:
			verify(world.game.players[world.me].throw_cd>0,"mouse side button throws")
			button(MOUSE_BUTTON_XBUTTON2)
		101:
			verify(world.game.players[world.me].dive_windup>0,"second side button dives")
			key(KEY_ESCAPE)
		104:
			click(Vector2(720,460))
			verify(world.page=="home" and world.popup=="", "back to title")
		108:
			click(Vector2(781,55))
		110:
			click(Vector2(620,519))
			verify(world.popup=="bindings","local controls in options")
		112:
			verify(not world.ui.hits.has("bind:guard:0") and not world.ui.hits.has("bind:pick:0"),"retired bindings are absent")
			for action in world.LocalControls.DEFAULTS:
				verify(world.ui.hits.has("bind:"+action+":0"),"binding available for "+action)
			click(world.ui.hits["bind:skill:0"].get_center())
			verify(world.popup=="capture","accepting a new skill binding")
			button(MOUSE_BUTTON_WHEEL_UP)
			verify(world.popup=="capture","skill requires a key that can be held")
		113:
			key(KEY_ENTER)
			verify(world.popup=="capture" and world.page=="home","Enter cannot start a match during capture")
			key(KEY_M)
			verify(world.popup=="capture" and world.audio.muted,"mute reserved during capture")
			key(KEY_A)
			verify(world.popup=="swap_binding" and world.me==2,"reserved for input, not menu navigation")
			key(KEY_ESCAPE)
			verify(world.popup=="bindings" and world.controls.primary("skill")=="R","cancelling a swap changes neither action")
		115:
			click(world.ui.hits["bind:skill:0"].get_center())
			key(KEY_E)
			verify(world.popup=="swap_binding","conflict requires confirmation")
		117:
			click(Vector2(836,504))
			verify(world.controls.primary("use")=="R" and world.controls.primary("skill")=="E","confirmed keyboard swap")
		119:
			click(world.ui.hits["bind:jump:0"].get_center())
			button(MOUSE_BUTTON_RIGHT)
			button(MOUSE_BUTTON_RIGHT,false)
			verify(world.popup=="swap_binding","mouse binding conflict")
		121:
			click(Vector2(836,504))
			verify(world.controls.primary("jump")=="右键" and world.controls.primary("dash")=="空格","mouse and keyboard swap")
		123:
			click(world.ui.hits["bind:forward:0"].get_center())
			key(KEY_BACKSPACE)
			verify(world.popup=="capture","only movement key cannot be erased")
			button(MOUSE_BUTTON_WHEEL_UP)
			verify(world.popup=="capture","wheel cannot replace continuous movement")
			key(KEY_T)
			verify(world.controls.primary("forward")=="T","new movement binding")
			world.controls.reset()
			world.load_sensitivity()
			verify(world.controls.primary("forward")=="T" and world.controls.primary("jump")=="右键","reload saved keyboard and mouse")
			verify(world.nickname=="海岛队长","bindings preserve nickname")
		125:
			click(Vector2(898,698))
			verify(world.popup=="settings","return to options")
			key(KEY_ESCAPE)
			key(KEY_ENTER)
			key(KEY_ENTER)
			key(KEY_ENTER)
			verify(world.page=="game" and world.popup=="","keyboard start after rebinding")
			world.game.countdown=0.0
			verify(world._keys==0,"no input leaked from menus")
			key(KEY_R)
			verify(world._keys==world.Game.USE,"old skill key now throws a bomb")
			key(KEY_E)
			verify((world._keys & world.Game.SKILL)!=0,"new skill key fires")
			key(KEY_L)
			key(KEY_E,false)
			verify(world.controls.down("skill") and (world._keys & world.Game.SKILL_UP)==0,"alternate skill key keeps the charge")
			key(KEY_L,false)
			verify(not world.controls.down("skill") and (world._keys & world.Game.SKILL_UP)!=0,"last skill release ends the charge")
			button(MOUSE_BUTTON_RIGHT)
			verify((world._keys & world.Game.JUMP)!=0 and (world._keys & world.Game.DASH)==0,"new mouse action")
			key(KEY_T)
			verify(world.controls.down("forward"),"custom movement press")
			key(KEY_T,false)
			verify(not world.controls.down("forward"),"custom movement release")
			key(KEY_ESCAPE)
		127:
			click(Vector2(820,562))
			verify(world.popup=="bindings","bindings during pause")
		129:
			click(Vector2(533,698))
			verify(world.popup=="reset_bindings","reset needs confirmation")
		131:
			click(Vector2(836,481))
			world.load_sensitivity()
			verify(world.controls.slots==world.LocalControls.DEFAULTS,"all default alternatives restored")
			key(KEY_ESCAPE)
			verify(world.popup=="pause","back to pause after editing")
		133:
			if FileAccess.file_exists(file):
				verify(DirAccess.remove_absolute(ProjectSettings.globalize_path(file))==OK,"remove isolated config")
			print("Viewport input smoke: ", "FAIL" if failed else "OK")
			quit(1 if failed else 0)
	return false


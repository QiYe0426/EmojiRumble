extends "res://tests/combat_hud.gd"
## Hold Tab in the real scene, including through a credited KO and a restart.
## With a renderer, pass a directory after -- for 1280 x 720 viewport PNGs.

func _key(code:Key,down:bool,repeat:=false) -> void:
	var event:=InputEventKey.new()
	event.keycode=code
	event.physical_keycode=code
	event.pressed=down
	event.echo=repeat
	root.push_input(event,true)


func _order(expected:Array) -> void:
	var ids:=[]
	for f in game.ranking():
		ids.append(f.id)
	check(ids==expected,"ranking %s, expected %s"%[ids,expected])
	check(game.leader()==expected[0],"timeout and live leader agree")
	for i in game.players.size():
		check(game.players[i].id==i,"ranking preserves seat %d"%i)


func _points(seats:Array) -> void:
	for f in game.players:
		check(Game.match_point(f)==seats.has(f.id),"match point seat %d in %s"%[f.id,seats])


func _test_portraits() -> void:
	_stage([1,1,1,3,3,3],1)
	var room=world.room
	var names:=PackedStringArray(["风吹过蔚蓝的海岛","风吹过蔚蓝的海岛","我爱芒果","换我上场","海风","南瓜冰激凌"])
	var original_names:PackedStringArray=room.names
	room.mode=room.HOST
	room.names=names
	for f in game.players:
		f.human=true
		f.score=Game.LIMIT-1 if f.id in [0,2,4] else 2
	game.players[4].dead=.8
	check(world.player_name(0)==names[0]+" #1" and world.player_name(1)==names[1]+" #2","long identical nicknames retain their seat numbers")
	check(world.player_name(2)==names[2],"same hero can have an independent nickname")
	await _capture("names")
	var progress:=0.
	for t:float in [.3,.5,.7]:
		world.ui.update_health(game,t-progress)
		progress=t
		check(is_equal_approx(world.ui._point_age[0],t) and is_zero_approx(world.ui._point_age[1]),"only match point portraits animate")
		check(is_equal_approx(world.ui._point_age[4],t),"glint continues under KO timer")
		await _capture("shine_%d"%roundi(t*10))
	game.players[0].score=Game.LIMIT
	world.ui.update_health(game,0.)
	check(is_zero_approx(world.ui._point_age[0]),"last point clears glint")
	room.names=original_names
	room.mode=room.SINGLE
	world.ui.clear_transient()
	check(is_zero_approx(world.ui._point_age[4]),"new round clears glint")


func _run() -> void:
	# Native HUD fonts can mask missing characters in the offline Web build.
	var web_font:=load("res://fonts/IslandSC.ttf") as FontFile
	for glyph in "实时排行松开收起名次玩家得分总伤害受击我赛点复活中":
		check(web_font.has_char(glyph.unicode_at(0)),"web HUD glyph "+glyph)
	if DisplayServer.get_name()!="headless":
		root.size=SIZE
		var args:=OS.get_cmdline_user_args()
		if not args.is_empty() and not args[0].begins_with("--"):
			folder=args[0]
			check(DirAccess.make_dir_recursive_absolute(folder)==OK,"screenshot folder")
	world=load("res://main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.set_physics_process(false)
	world.audio.muted=true
	check(world._automated and AudioServer.is_bus_mute(0),"silent test")
	world.nickname="海岛高手"
	world.ui.draw.connect(func(): draws+=1)
	game=world.game

	_stage(SKINS,4)
	for f in game.players:
		f.score=[4,2,4,3,4,2][f.id]
		f.damage=[260,999,470,1120,260,321][f.id]
	game.players[2].dead=1.3
	check(not world.ranking_open,"hidden by default")
	_order([2,0,4,3,1,5])
	_points([0,2,4])
	world.ui.update_health(game,.44)
	await _capture("six")
	_key(KEY_TAB,true)
	check(world.ranking_open and world.popup=="","Tab opens without pausing")
	await _capture("tab")
	_key(KEY_TAB,true,true)
	check(world.ranking_open,"key repeat keeps the table open")

	# Seat 3 overtakes the leader on damage when credited with point four.
	# Never release or press Tab again between these two captures.
	var victim:=game.players[1]
	victim.attacker=3
	victim.last_hit=1.
	game._out(victim)
	victim.ko_dir=Vector3.ZERO # Keep the KO fly-off out of the HUD capture.
	var before:=game.clock
	world._physics_process(1./60.)
	world._process(1./60.)
	check(world.ranking_open and game.clock<before and game.players[2].dead<1.3,"live timers while held")
	check(game.players[3].score==4 and victim.dead>0.,"live KO")
	_order([3,2,0,4,1,5])
	_points([0,2,3,4])
	# Allow the score announcement to slide fully into view.
	for i in 12:
		world._physics_process(1./60.)
		world._process(1./60.)
	check(world.ranking_open,"still open with live score announcement")
	await _capture("updated")
	_key(KEY_TAB,false)
	check(not world.ranking_open,"Tab release closes immediately")

	_key(KEY_TAB,true)
	_key(KEY_ESCAPE,true)
	_key(KEY_ESCAPE,false)
	check(world.popup=="pause" and not world.ranking_open,"pause while held clears the table")
	_key(KEY_TAB,false)
	_key(KEY_TAB,true)
	check(not world.ranking_open,"Tab ignored while paused")
	_key(KEY_TAB,false)
	_key(KEY_ESCAPE,true)
	_key(KEY_ESCAPE,false)
	check(world.popup=="" and not world.ranking_open,"resume stays closed")

	world.nickname="小恶魔"
	var local:=_stage([1,2,1,3,1,5],4)
	for f in game.players:
		f.score=Game.LIMIT-1
		f.damage=[321,212,321,418,1040,301][f.id]
	game.players[0].dead=.6
	local.dead=1.3
	check(world.player_name(0)!=world.player_name(4) and world.player_name(4).ends_with("#5"),"duplicate name seats")
	_points([0,1,2,3,4,5])
	world.ui.update_health(game,.56)
	await _capture("match_points")
	_key(KEY_TAB,true)
	check(world.ranking_open,"local KO can still inspect standings")
	_order([4,3,0,2,5,1])
	await _capture("match_points_tab")

	world.nickname="海岛高手"
	_stage([0,5],1)
	check(not world.ranking_open,"restart while held clears the table")
	_key(KEY_TAB,false)
	game.players[0].score=3
	game.players[0].damage=920
	game.players[1].score=Game.LIMIT-1
	game.players[1].damage=313
	game.players[2].score=Game.LIMIT-1
	game.players[2].damage=1100
	_key(KEY_TAB,true)
	check(world.ranking_open,"new round accepts Tab")
	_order([1,0])
	_points([1])
	await _capture("duel")
	_key(KEY_TAB,false)
	game.players[1].score=Game.LIMIT
	_points([])
	await _test_portraits()

	print("Live ranking: ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)

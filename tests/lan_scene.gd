extends SceneTree
## Exercise a genuine host and guest through the main scene on loopback.
var world
var guest := false
var began := false
var joined_once := false
var time_limit := 0
var client_pid := -1
var portrait := false
var witnessed_cut := false
var received_before_result := false
var posed := 0
const STRIKER:=Vector3(-9.63,0.,-4.17)
const CONTACT:=Vector3(-6.7,.62,-3.7)
const FEET := [STRIKER, Vector3(-9.51,1.26,-6.31), Vector3(-7.70,.12,-5.86),
	CONTACT, Vector3(-8.36,0.,-4.12), Vector3(-6.05,.8,-5.93)]

func _initialize() -> void:
	guest = "--guest" in OS.get_cmdline_user_args()
	world=load("res://main.tscn").instantiate()
	root.add_child.call_deferred(world)
	time_limit=Time.get_ticks_msec()+15000

func _process(_dt:float) -> bool:
	if not world.is_node_ready():
		return false
	var cut=world.sweep_cut
	if cut.age>=0. and cut.caster==0 and cut.count==world.game.player_count-1:
		if cut.age>.45:
			witnessed_cut=true
		# The guest may have cast armour. Only a launched actor leaves
		# the point of impact, even though all five take damage.
		var id:int=cut.focus_id
		if id==0 and cut.actors[0].position.is_equal_approx(STRIKER):
			posed |= 1
		for i in cut.count:
			var mark=cut.hits[i]
			if id!=mark.id or not cut.actors[id].visible: continue
			var shift:Vector3=cut.actors[id].position-FEET[id]
			var reacted:=shift.is_zero_approx() if mark.armored else (shift.dot(mark.dir)>0. and shift.length()<4.)
			if mark.at==FEET[id] and reacted:
				posed |= 1<<id
	if Time.get_ticks_msec()>time_limit:
		printerr("Timed out ",guest," ",world.page," ",world.status)
		quit(1)
		return false
	if not began:
		began=true
		world.audio.muted=true
		if guest:
			world.room.effect.connect(func(cue, _at, who, value, _victim):
				if cue==world.Game.SKILL_RESULT and who==0 and value==FEET.size()-1:
					received_before_result=_exact_contacts())
			world.activate("skin3")
			world.activate("lan")
			world.ui.ip.text="127.0.0.1"
			world.activate("join")
		else:
			if world.room.host(0,"127.0.0.1")!=OK:
				quit(1)
				return false
			world._lobby()
			client_pid=OS.create_process(OS.get_executable_path(),["--headless","--audio-driver","Dummy","--path",ProjectSettings.globalize_path("res://"),"--script","res://tests/lan_scene.gd","--","--guest"])
	elif guest:
		if world.page=="game" and world.room.updates>2 and world.game.countdown<=0.0:
			if world.me!=3 or not world.game.players[0].human:
				quit(2)
			if world.game.winner<0:
				world._keys|=world.Game.SKILL
			elif world.victory.elapsed>.75:
				if not _sees_finish():
					quit(3)
					return false
				world.activate("home")
				quit(0)
	else:
		if world.room.seats.size()==2 and world.page=="lobby":
			world.activate("play")
		if world.page=="game" and not joined_once and world.game.players[3].skill_cd>0:
			joined_once=true
			world.game.players[0].score=world.Game.LIMIT-1
			var victim=world.game.players[3]
			var hero=world.game.players[0]
			# Actual contacts, then movement before the first winning packet.
			for f in world.game.players:
				f.p=FEET[f.id]
				f.shield=0.
				f.hitstop=0.
				f.dash=0.
				f.hp=0
			world.game._release_skill(hero)
			if not _exact_contacts():
				printerr("FAIL host did not record the five real contacts")
				quit(5)
				return false
			hero.p=Vector3.ZERO
			victim.p=Vector3(27.,-7.,-4.)
			world.game._out(victim)
		if not portrait and world.victory.elapsed>.6:
			portrait=_sees_finish()
		if joined_once and world.room.seats.size()==1 and not OS.is_process_running(client_pid):
			if OS.get_process_exit_code(client_pid)!=0 or not portrait:
				printerr("FAIL host or guest missed the winner or final knockout")
				quit(4)
				return false
			print("LAN lobby, guest skill, all-target insert, shared low-angle winner and last KO, return to AI: OK")
			quit(0)
	return false

func _exact_contacts() -> bool:
	var shot=world.game.sweep
	if shot==null or shot.caster!=0 or shot.origin!=STRIKER or shot.hits.size()!=FEET.size()-1:
		return false
	for hit in shot.hits:
		if hit.at!=FEET[hit.id] or hit.source!=STRIKER:
			return false
	return true

func _sees_finish() -> bool:
	if not _exact_contacts() or (guest and not received_before_result) or posed!=(1<<FEET.size())-1:
		printerr("Replay missing original contact or camera pose, guest=",guest,", actor mask=",posed)
		return false
	if not witnessed_cut or world.sweep_cut.age>=0. or world.game.winning_path.is_empty():
		return false
	if world.avatars[0].position!=STRIKER or world.game.winning_path[0]!=CONTACT or world.game.winning_path[-1]!=world.game.players[3].p:
		return false
	if world.victory.winner!=0 or world.victory.rival!=3 or world.camera.basis.z.y>=0.:
		return false
	for id in [0,3]:
		var actor=world.avatars[id]
		if not actor.visible or not world.camera.is_position_in_frustum(actor._head.global_position):
			return false
	return world.announcement.contains(world.player_name(0))


extends SceneTree
const Game=preload("res://match.gd")
const Room=preload("res://room.gd")
const Cut=preload("res://sweep_cut.gd")
const DT:=1./60.
var w
var errors:=0
var output:=""
var cameras: Array[Transform3D]=[]

func check(ok:bool, label:String) -> void:
	if not ok:
		printerr("FAIL ",label)
		errors+=1

func _initialize() -> void:
	_run.call_deferred()

func _start(count:int,slot:int) -> void:
	w.me=slot
	w.player_count=count
	w.activate("play")
	w.game.clock=75.
	w.game.countdown=0.
	for f in w.game.players:
		f.human=true
		f.p=Vector3.ZERO if f.id==0 else Vector3.RIGHT.rotated(Vector3.UP,(f.id-1)*TAU/(count-1))*2.8
		f.facing=Vector3.RIGHT if f.id==0 else Vector3.LEFT
		f.aim=f.facing
		f.shield=0.
		f.v=Vector3.ZERO
		w.avatars[f.id].position=f.p
	for d in w.game.drops:
		d.delay=99.
	w._update_world(0.)
	w._update_camera(0.)

func _capture(label:String) -> void:
	if output.is_empty():
		return
	w.ui.queue_redraw()
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output.path_join(label+".png"))==OK,label+" screenshot")

func _delayed_ko(label:String,from:Vector3,to:Vector3) -> void:
	_start(3,2)
	var hero:Game.Fighter=w.game.players[0]
	var rival:Game.Fighter=w.game.players[1]
	hero.score=Game.LIMIT-1
	hero.p=from
	rival.p=to
	# The final scoring hit must supersede a previous attack by another player.
	w.game._hit(w.game.players[2],rival,Vector3.RIGHT,5,10.)
	rival.hitstop=0.
	w.game._hit(hero,rival,Game.flat(to-from).normalized(),22,21.5)
	hero.p=from+Vector3(-2.,1.,.3)
	rival.p=to+Vector3(6.,2.,0.)
	w.game._out(rival)
	var before:=rival.p
	for i in 33:
		w._process(DT)
	var cam:Camera3D=w.camera
	check(w.avatars[0].position.is_equal_approx(from),label+" winner keeps original strike position")
	check(w.avatars[1].position.is_equal_approx(to),label+" victim starts at point of impact")
	check(cam.basis.z.y<0.,label+" angle points up")
	for id in [0,1]:
		check(cam.is_position_in_frustum(w.avatars[id]._head.global_position),label+" framing "+str(id))
	await _capture(label)
	for i in 38: w._process(DT)
	check(w.avatars[0].position.is_equal_approx(from),label+" no presentation jump")
	check(rival.p==before and hero.p==from+Vector3(-2.,1.,.3),label+" match state unchanged")

func _late_sweep() -> void:
	# A guest can receive the reliable contacts after a newer packet
	# has already advanced the replay timer. Begin at that guest's eye.
	for hz:int in [30,60,144]:
		var dt:=1./hz
		for delay:float in [.0,.22,.91,2.27]:
			_start(3,1)
			w.arm=9.4
			w.yaw=delay*2.5-2.8
			w.pitch=.75
			w._update_camera(0.)
			w.game._special(w.game.players[0])
			for i in 20: w.game.tick(DT)
			check(w.game.sweep!=null,"late replay fixture")
			w._begin_sweep(Cut.advance(Game.SWEEP_DURATION,delay,2))
			var cam:Camera3D=w.camera
			var prev:=cam.transform
			var lens:=cam.fov
			var peak:=Vector3.ZERO
			for frame in ceili((Cut.duration_for(2)-delay)*hz)+2:
				w._process(dt)
				var delta:=Vector3(prev.origin.distance_to(cam.position),
					rad_to_deg(prev.basis.get_rotation_quaternion().angle_to(cam.basis.get_rotation_quaternion())),
					absf(lens-cam.fov))
				if frame==0:
					check(delta.length()<.005,"first frame at rendered eye %d Hz %.2f s %s"%[hz,delay,delta])
				peak=peak.max(delta*hz)
				prev=cam.transform
				lens=cam.fov
			check(peak.x<78. and peak.y<425. and peak.z<75.,"smooth late entry %d Hz %.2f s %s"%[hz,delay,peak])
			check(w.sweep_cut.age<0. and w.finale>0.,"late join does not extend the time freeze")

func _run() -> void:
	if not OS.get_cmdline_user_args().is_empty() and DisplayServer.get_name()!="headless":
		output=OS.get_cmdline_user_args()[0]
	w=load("res://main.tscn").instantiate()
	root.add_child(w)
	w.audio.muted=true
	w.set_process(false)
	w.set_physics_process(false)
	w.nickname="海岛高手"
	_late_sweep()
	for count in range(2,7):
		_start(count,1)
		var caster:Game.Fighter=w.game.players[0]
		w.game._special(caster)
		for i in 20: w.game.tick(DT)
		check(w.finale>=1.4 and w.finale_owner==0,"all %d opponents"%[count-1])
		var stamp:float=w.game.clock
		for i in 34:
			w._physics_process(DT)
			w._process(DT)
			if i==0:
				for hit in w.sweep_cut.hits:
					check(w.sweep_cut.actors[hit.id].position.is_equal_approx(hit.at),"start together at true impact sites")
		check(w.game.clock==stamp,"no one plays blind during cut-in")
		if count==2 or count==6: await _capture("sweep"+str(count))
		var shown:={}
		for i in ceili(Cut.duration_for(count-1)*60.)-24:
			var continued:bool=w.sweep_cut.age>=0.
			var previous:Transform3D=w.camera.transform
			var previous_body:Vector3=w.sweep_cut.actors[1].position
			w._physics_process(DT)
			w._process(DT)
			var cut=w.sweep_cut
			if continued and cut.age<0.:
				check(previous.origin.distance_to(w.camera.position)<.4,"return to the local victim's follow camera")
				check(previous_body.distance_to(w.avatars[1].position)<.2,"local victim stays on the same trajectory")
			if cut.age<0.: continue
			check(w.game.clock==stamp,"all contacts pause the simulation")
			for j in cut.count:
				if absf(cut.age-cut.hit_time(j))>DT*.5: continue
				var mark:Game.Contact=cut.hits[j]
				shown[mark.id]=true
				var actor=cut.actors[mark.id]
				check(actor.visible and (actor.position-mark.at).dot(mark.dir)>0.,"wave already displaced every target")
				check(cut.actors[0].position==w.game.sweep.origin,"caster remains at launch point")
				check(w.camera.is_position_in_frustum(actor._head.global_position),"target is in shot")
				check(w.camera.position.distance_to(actor.position+Vector3.UP)<5.6,"close-up lens follows moving body")
		check(shown.size()==count-1,"every victim has a distinct close-up")
		check(w.game.clock<stamp and w.finale>0.,"resume while hit report remains visible")
		check(not w.sweep_cut.visible and w.avatars[1].visible and w.impact.visible,"return to regular arena")
		if count==2 or count==6: await _capture("resume"+str(count))
		_start(count,0)
		w.game.players[count-1].p=Vector3.RIGHT*10.
		w.game._special(w.game.players[0])
		for i in 20: w.game.tick(DT)
		check(w.finale==0.,"one missed target prevents sweep")
	for skin in Game.COUNT:
		_start(2,1)
		w.game.set_skin(0,skin)
		var source:Game.Fighter=w.game.players[0]
		# Use real casts against one opponent, with a lit bomb on the caster.
		source.held=Game.BOMB
		source.bomb_age=1.
		if skin==1:
			w.game.control(0,Vector3.ZERO,Game.SKILL|Game.SKILL_UP,source.aim)
			w.game.tick(DT)
		w.game.control(0,Vector3.ZERO,Game.SKILL,source.aim)
		for step in 52:
			if skin==3 and source.ice_held and source.ice_charge>=Game.ICE_CHARGE_MIN:
				w.game.control(0,Vector3.ZERO,Game.SKILL_UP,source.aim)
			w.game.tick(DT)
			if w.finale>0.: break
		var fuse:=source.bomb_age
		for step in 34: w._process(DT)
		w._physics_process(DT)
		check(w.sweep_cut.caster==0 and w.sweep_cut.skin==skin and w.sweep_cut.count==1,"skill-specific cut-in "+str(skin))
		check(source.bomb_age==fuse,"no fuse progress behind special "+str(skin))
		for step in 15: w._process(DT)
		check(w.sweep_cut.actors[0]._last_strike==0.,"no melee strike substituted for skill")
		check(w.sweep_cut.ices[1].visible==(skin==3),"ice forms only for actual freeze")
		await _capture("special"+str(skin))
	_start(3,1)
	w.game.set_skin(0,4)
	w.game.players[2].p=Vector3.RIGHT*7.
	w.game._release_skill(w.game.players[0])
	for i in 30: w.game.tick(DT)
	check(w.finale==0.,"repeated poison on one target is not a sweep")
	w.game.players[2].p=Vector3.LEFT*2.
	for i in 25: w.game.tick(DT)
	check(w.finale>0.,"poison counts distinct victims")
	for slot in [0,1,2]:
		_start(3,slot)
		w.yaw=slot*1.83
		w._update_camera(0.)
		w.game.players[0].score=Game.LIMIT-1
		var victim:Game.Fighter=w.game.players[1]
		w.game.players[0].p=Vector3(14.,3.35,-4.5)
		victim.p=Vector3(16.8,3.35,-4.5)
		victim.hp=240
		w.game._hit(w.game.players[0],victim,Vector3.RIGHT,21,17.)
		for tick in 120:
			w.game.tick(DT)
			if w.game.winner>=0: break
		check(w.game.winner==0 and w.game.winning_path.size()==Game.REPLAY_POINTS,"recorded full flight to KO")
		var frame:PackedByteArray=w.room.pack()
		check(Room._valid_snapshot(frame) and frame.size()+6<=1200,"valid winner packet")
		var damaged:=frame.duplicate()
		damaged.encode_float(damaged.size()-4,NAN)
		check(not Room._valid_snapshot(damaged),"invalid flight sample rejected")
		check(not Room._valid_snapshot(frame.slice(0,frame.size()-1)),"truncated flight rejected")
		var fixed:Vector3=victim.p
		for i in 230:
			w._physics_process(DT)
			w._process(DT)
			if i==65:
				var cam:Camera3D=w.camera
				cameras.append(cam.transform)
				check(w.page=="game" and w.announcement.contains(w.player_name(0)),"winner subtitle")
				check(-cam.basis.z.y>.08,"low angle")
				for id in [0,1]:
					var a=w.avatars[id]
					check(a.visible and cam.is_position_in_frustum(a._head.global_position),"both actors visible for seat "+str(slot))
				if slot==1: await _capture("duo")
			if i==123 and slot==1: await _capture("winner")
		check(w.page=="over" and victim.p==fixed,"scoreboard follows presentation without moving physics")
	check(cameras[0].is_equal_approx(cameras[1]) and cameras[1].is_equal_approx(cameras[2]),"all seats share winner shot")
	await _delayed_ko("parapet",Vector3(-12.13,4.25,-5.),Vector3(-10.,5.6,-4.))
	await _delayed_ko("corner",Vector3(-9.63,0.,-4.17),Vector3(-6.7,0.,-3.7))
	await _delayed_ko("air",Vector3(19.,3.4,.2),Vector3(22.,2.2,-2.))
	await _delayed_ko("ranged",Vector3(-5.,.4,1.),Vector3(8.,2.,6.))
	_start(2,1)
	w.game.clock=.001
	w.game.players[0].damage=500
	for i in 90:
		w._physics_process(DT)
		w._process(DT)
	check(w.game.winner==0 and w.avatars[0].visible and w.page=="game","timeout presents the leader")
	await _capture("timeout")
	w.queue_free()
	await process_frame
	print("Victory and sweeps: ",errors," failures")
	quit(1 if errors else 0)

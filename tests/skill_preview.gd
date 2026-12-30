extends SceneTree
## Drive the real bound key. In particular, holding a preview must not
## activate armor, consume a skill, or send a second devil press.
const Game=preload("res://match.gd")
const DT:=1./60.
var w
var errors:=0
var checks:=0
var output:=""

func _initialize() -> void:
	_run.call_deferred()

func check(ok:bool,what:String) -> void:
	checks+=1
	if not ok:
		errors+=1
		if errors<=15: printerr("FAIL ",what)

func key(down:bool) -> void:
	var event:=InputEventKey.new()
	event.physical_keycode=KEY_R
	event.keycode=KEY_R
	event.pressed=down
	root.push_input(event,true)

func step(count:int=1) -> void:
	for i in count: w._physics_process(DT)
	w._update_world(0.)
	w._update_camera(0.)

func capture(label:String) -> void:
	if output.is_empty():return
	w.ui.queue_redraw()
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output.path_join(label+".png"))==OK,label)

func stage(skin:int) -> Game.Fighter:
	var game:Game=w.game
	game.reset(0)
	game.set_skin(0,skin)
	game.set_skin(1,2)
	game.set_skin(2,0)
	game.countdown=0.
	game.clock=90.
	w._clear_combat()
	w.ui.clear_transient()
	w.impact.clear_all()
	w.ink.clear_all()
	w.report_time=0.
	w.notice_time=0.
	w._kick=0.
	w._lens_kick=0.
	w._wave_shake=0.
	w.arm=7.9
	w._apply_fighters()
	w._keys=0
	w.controls.held.clear()
	for f in game.players:
		if not f.active:continue
		f.human=true
		f.p=[Vector3(0.,0.,2.),Vector3(0.,0.,-.8),Vector3(4.9,0.,-1.8)][f.id]
		f.previous_p=f.p
		f.grounded=true
		f.v=Vector3.ZERO
		w.avatars[f.id].position=f.p
	for d in game.drops:d.delay=90.
	w._reset_orbit=true
	w._face_closest()
	if skin in [0,4]: w.pitch=.49
	step()
	return game.players[0]

func _hero(skin:int) -> void:
	var f:=stage(skin)
	var enemy:Game.Fighter=w.game.players[1]
	if skin==1:
		key(true)
		step(25)
		check(f.stealth>5. and f.cast==0. and f.skill_cd==0.,"first press starts stealth immediately")
		check(not w.avatars[1]._skill_highlight,"first press has no dash preview")
		key(false)
		step(10)
		check(f.stealth>5. and f.cast==0.,"first key up cannot start the second stage")
	key(true)
	step(46)
	var tag:=" hero %d"%skin
	check(enemy.hp==0 and enemy.frozen==0 and enemy.slowed==0. and f.cast_hits==0,"no early effect"+tag)
	if skin!=3:
		check(f.skill_cd==0. and not f.cast_pending and not Game.armored(f),"preview only"+tag)
	check(w.telegraph.visible and w.telegraph.mesh.get_surface_count()>0,"visible range"+tag)
	check(w.avatars[1]._skill_highlight and not w.avatars[2]._skill_highlight,"blue tint only on targets"+tag)
	await capture("range%d"%skin)
	if skin in [1,2,5]:
		w.yaw+=PI
		step()
		check(not w.avatars[1]._skill_highlight,"turn away clears the target"+tag)
		w._face_closest()
		step()
	var axis:Vector3=w.crosshair_axis()
	key(false)
	step()
	check(f.skill_cd>0. and not w.avatars[1]._skill_highlight,"one release clears preview"+tag)
	w.yaw+=PI
	step(28)
	if skin in [1,2,5]:
		check(f.cast_hits==1,"release direction stays committed"+tag+str(axis))
	else:
		check(enemy.hp>0,"release connects"+tag)

func _cover() -> void:
	var f:=stage(3)
	var b:Game.Fighter=w.game.players[1]
	var c:Game.Fighter=w.game.players[2]
	f.p=Vector3(-3.55,0.,2.)
	f.facing=Vector3.BACK
	b.p=Vector3(-3.55,0.,12.2)
	c.p=Vector3(-2.52,0.,12.2)
	f.cast_pending=true
	f.ice_charge=1.
	f.cast_length=Game.CAST_LENGTH[3]
	f.cast=f.cast_length
	f.attack_pitch=0.
	for actor in [f,b,c]:
		actor.previous_p=actor.p
		w.avatars[actor.id].position=actor.p
	w.yaw=PI
	w.pitch=.24
	w._reset_orbit=true
	w._update_world(0.)
	w._update_camera(0.)
	check(Game.special_length(f.p+Vector3.UP,f.facing,3)<6.,"the crate stops the centre")
	check(not Game.skill_contains(f,b) and Game.skill_contains(f,c),"one side continues past the crate")
	check(not w.avatars[1]._skill_highlight and w.avatars[2]._skill_highlight,"occlusion matches the glow")
	await capture("partial")
	if not output.is_empty():
		w.camera.position=Vector3(6.6,7.2,3.9)
		w.camera.look_at(Vector3(-3.3,1.,7.4))
		w.telegraph.update(w.game,0,true,Game.skill_axis(f))
		w.ui.hide()
		await capture("cover_angle")
		w.ui.show()
	c.stealth=1.
	w._update_camera(0.)
	check(not w.avatars[2]._skill_highlight,"no hidden position leak")
	c.stealth=0.
	c.shield=1.
	w._update_camera(0.)
	check(not w.avatars[2]._skill_highlight,"no invulnerable target")
	c.shield=0.
	w.game._release_skill(f)
	check(c.frozen>0. and c.hp==16 and b.hp==0 and b.frozen==0.,"only exposed side freezes")

func _above_cover() -> void:
	var f:=stage(3)
	var b:Game.Fighter=w.game.players[1]
	var c:Game.Fighter=w.game.players[2]
	f.p=Vector3(-4.5,.96,2.)
	f.facing=Vector3.BACK
	f.attack_pitch=0.
	f.cast_pending=true
	f.ice_charge=1.
	f.cast_length=Game.CAST_LENGTH[3]
	f.cast=f.cast_length
	b.p=Vector3(-4.5,.96,12.2)
	c.p=Vector3(-4.5,2.04,12.2)
	w._update_camera(0.)
	check(w._preview_targets==1<<2,"only the upper lane clears the roof")
	b.p=Vector3(-4.5,2.12,14.6)
	w._update_camera(0.)
	check(w._preview_targets==6,"two simultaneous targets above the roof")
	w.game._release_skill(f)
	check(c.frozen>0. and b.frozen>0. and f.cast_hits==2,"both highlighted targets freeze")

func _shoulder_view() -> void:
	# Play through the real camera transition on a near and a distant target.
	for distance:float in [2.8,9.]:
		var f:=stage(3)
		var other:Game.Fighter=w.game.players[1]
		w.game.players[2].dead=15.
		w.arm=w.DEFAULT_ARM
		w._melee=0.
		other.p=Vector3(0.,0.,f.p.z-distance)
		other.previous_p=other.p
		w.avatars[1].position=other.p
		w._face_closest()
		w._update_camera(0.)
		var normal:Transform3D=w.camera.transform
		var old:=normal.origin
		key(true)
		for i in 44:
			w._physics_process(DT)
			w._process(DT)
			var eye:Vector3=w.camera.position
			check(eye.distance_to(old)<.54,"smooth shoulder transition %s %d"%[distance,i])
			old=eye
			check(w.ice_projection.visible==(i>=21),"projection begins on the first freezing frame")
		var eye_offset:Vector3=w.camera.position-f.p-Vector3.UP
		check(eye_offset.length()<3. and eye_offset.x>1. and eye_offset.y>0.,"tight upper-right shoulder "+str(eye_offset))
		check(w.avatars[1]._skill_highlight and Game.skill_contains(f,other),"framing retains the intended target")
		var mark:Vector2=w.ui.ice_reticle(f)
		var head:Vector2=w.camera.unproject_position(w.avatars[0]._head.global_position)
		check(head.x<315. and head.y>420.,"caster fills left foreground "+str(head))
		check(mark.distance_to(Vector2(963,327))<6.,"blue reticle settles on offset sight "+str(mark)+" at "+str(distance))
		await capture("close" if distance<3. else "far")
		# Replay setup samples a camera pose even when this player is still holding R.
		w.finale=w.SWEEP_DURATION
		w._update_camera(0.)
		check(not w.ice_projection.visible and w._preview_targets==0,"replay hides local targeting feedback")
		w.finale=0.
		w._update_camera(0.)
		check(w.ice_projection.visible and w.avatars[1]._skill_highlight,"return restores a held shot")
		key(false)
		w._physics_process(DT)
		w._process(DT)
		check(not w.ice_projection.visible and other.frozen>0.,"release freezes and clears the stamp")
		check(w._ice_view>.95,"release flash remains over the shoulder")
		for i in 48:
			w._physics_process(DT)
			w._process(DT)
		check(w._ice_view==0.,"standard camera restored after release")
	var hero:=stage(3)
	hero.held=Game.BOMB
	hero.bomb_age=1.1
	w._update_world(0.)
	w._update_camera(0.)
	await capture("bomb")
	hero.held=-1
	key(true)
	key(false)
	step(2)
	check(w._ice_view==0. and not w.ice_projection.visible,"quick slow fan does not change camera")
	# A near focus at the start of a charge must not limit overhead shots.
	hero=stage(3)
	key(true)
	step(32)
	w.pitch=-Game.MAX_ELEVATION
	w._update_camera(0.)
	check(w.crosshair_axis().y>.9999,"aim straight overhead from close focus")
	w.pitch=Game.MAX_ELEVATION
	w._update_camera(0.)
	check(w.crosshair_axis().y<-.9999,"aim at own feet from close focus "+str(w._sight_point()))
	key(false)
	step()

func _run() -> void:
	if DisplayServer.get_name()!="headless" and not OS.get_cmdline_user_args().is_empty():
		output=OS.get_cmdline_user_args()[0]
		DirAccess.make_dir_recursive_absolute(output)
	w=load("res://main.tscn").instantiate()
	root.add_child(w)
	w.set_physics_process(false)
	w.set_process(false)
	w.audio.muted=true
	w.me=0
	w.player_count=3
	w.nickname="Snow"
	w.activate("play")
	for skin in Game.COUNT:
		await _hero(skin)
		var tap:=stage(skin)
		key(true)
		key(false)
		step(2)
		check(tap.stealth>0. if skin==1 else tap.skill_cd>0.,"quick tap hero %d"%skin)
	await _cover()
	_above_cover()
	await _shoulder_view()
	var red:=stage(2)
	key(true)
	step(15)
	red.stun=.5
	red.hitstop=.05
	key(false)
	step()
	check(red.cast_pending and Game.armored(red) and red.stun<=0.,"rocket release can counter while hit")
	var devil:=stage(1)
	key(true)
	key(false)
	step()
	devil.stealth=.03
	key(true)
	step(5)
	key(false)
	step()
	check(devil.stealth==0. and devil.cast==0. and not w.avatars[1]._skill_highlight,"expired preview cannot start another cast")
	var heart:=stage(5)
	key(true)
	step()
	w.activate("pause")
	check(not w.avatars[1]._skill_highlight,"pause immediately clears the glow")
	w.activate("back")
	key(false)
	step()
	check(heart.skill_cd==0. and heart.cast==0.,"no accidental release after pause")
	print("Hold previews: ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)

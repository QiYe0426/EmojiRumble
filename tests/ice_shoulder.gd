extends "res://tests/ice_burst.gd"
## Jump, strafe and aim with a loaded ice column. Both sights should agree
## with their own world rays, including while they're moving apart.

func _run() -> void:
	if DisplayServer.get_name()!="headless" and not OS.get_cmdline_user_args().is_empty():
		root.size=Vector2i(1280,720)
		output=OS.get_cmdline_user_args()[0]
		DirAccess.make_dir_recursive_absolute(output)
	w=load("res://main.tscn").instantiate()
	root.add_child(w)
	w.set_physics_process(false)
	w.set_process(false)
	w.audio.muted=true
	w.me=0
	w.player_count=3
	w.nickname="海岛高手"
	w.activate("play")
	var f:=stage(3)
	var g:Game.Fighter=w.game.players[1]
	f.p=Vector3(-1.,0.,4.)
	g.p=Vector3(0.,0.,-5.)
	w.game.players[2].p=Vector3(-11.,0.,2.)
	for u in [f,g,w.game.players[2]]:
		u.previous_p=u.p
		w.avatars[u.id].position=u.p
	w.arm=w.DEFAULT_ARM
	w._reset_orbit=true
	w._update_world(0.)
	w._face_closest()
	w._update_camera(0.)
	var origin:=Vector3.ZERO
	var axis:=Vector3.ZERO
	var separation:=0.
	for frame in range(-28,262):
		match frame:
			-28,-7: w._keys|=Game.JUMP
			0:
				w._face_closest()
				w._update_camera(0.)
				key(true)
			10,205: w.controls.held[KEY_D]=true
			45,213: w.controls.held.erase(KEY_D)
			54,140,182: w._face_closest()
			88: w._turn_camera(Vector2(-210.,-35.))
			95: w.controls.held[KEY_A]=true
			127: w.controls.held.erase(KEY_A)
			212:
				check(f.p.y>1. and Game.flat(f.v).length()>1.,"moving airborne at R-up")
				check(w.avatars[1]._skill_highlight and g.frozen==0.,"highlighted before R-up")
				origin=f.p+Vector3.UP
				axis=Game.skill_axis(f)
				w._turn_camera(Vector2(170.,30.))
				key(false)
		_tick()
		if frame>=28 and frame<212:
			var direction:Vector3=w.camera.project_ray_normal(w.sight_pixel())
			check(direction.dot(-w._bank_frame(w._sight_basis()).z)>.99999,"off-centre sight %s"%frame)
			var point:Vector2=w.camera.unproject_position(w.IceProjection.aim_point(w.game,f))
			if Rect2(48.,62.,1344.,686.).has_point(point):
				check(w.ui.ice_reticle(f).distance_to(point)<.01,"ice marker %s"%frame)
				separation=maxf(separation,point.distance_to(w.sight_pixel()))
		match frame:
			92: await capture("turn")
			195: await capture("air")
			211:
				check(w._ice_foci[0].visible and w.ice_frame.visible,"full charge foreground and rim")
				var head:Vector2=w.camera.unproject_position(f.p+Vector3.UP)
				var crystal:Vector2=w.camera.unproject_position(w._ice_foci[0].global_position)
				check(head.x<.24*1440 and head.y>405. and crystal.x>head.x and crystal.x<.45*1440,"left foreground")
				await capture("sight")
			212:
				var shot:=_cue(Game.SPECIAL)
				check(shot!=null and shot.p.is_equal_approx(origin) and shot.dir.is_equal_approx(axis),"last shown column")
				check(g.frozen>3.9 and g.hp==16,"instant full freeze")
				check(not w._ice_foci[0].visible and w.ice_frame.visible,"flash replaces crystal immediately")
				await capture("release")
			216: await capture("blast")
		if output.ends_with("film") and frame%2==0:
			await capture("ice%03d"%((frame+28)/2))
	check(separation>25.,"blue sight trails a quick mouse turn")
	check(w._ice_view==0. and not w.ice_frame.visible and not w._ice_foci[0].visible,"back to normal after recoil")
	print("Ice shoulder: ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)

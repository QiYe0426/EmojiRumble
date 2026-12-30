extends "res://tests/skill_preview.gd"
## Drive R through the production cast and sample the impact batch by hand
## at fixed frame boundaries. An optional folder after -- gets viewport PNGs.

const Effects=preload("res://impact.gd")

class LensTrace extends "res://impact.gd":
	var prism:=0.
	var flash:=0.

	func _stamp(shape:int,_p:Vector3,_x:Vector3,_y:Vector3,_color:Color,alpha:float,
			_width:=.0,_arc:=1.,_tail:=1.) -> void:
		if shape==ICE_PRISM: prism=maxf(prism,alpha)
		if shape==HALATION: flash=maxf(flash,alpha)


func _lens() -> void:
	var trace:=LensTrace.new()
	var origin:=Vector3(0.,1.,2.)
	var axis:=Vector3.FORWARD
	var reach:=Game.special_length(origin,axis,3)
	trace._camera_position=origin+axis*4.
	Effects.Skills.draw(trace,3,origin,axis,reach,0.)
	check(trace.flash==0. and trace.prism<.15,"inside the beam the core is faint, without a flash")
	trace._camera_position=origin+Vector3(1.8,.85,1.6)
	Effects.Skills.draw(trace,3,origin,axis,reach,0.)
	check(trace.flash>.5 and trace.prism>.8,"full release from the shoulder")
	trace.free()


func _tick(count:=1) -> void:
	for i in count:
		w._physics_process(DT)
		w._process(DT)
		w.impact._process(DT)
	w.impact.set_process(false)


func _cue(kind:int) -> Effects.Cue:
	for c in w.impact._cues:
		if c.kind==kind and c.skin==3:
			return c
	return null


func _six_casts() -> void:
	var fx:=Effects.new()
	root.add_child(fx)
	fx.skins.fill(3)
	for who in Game.COUNT:
		fx.burst(Game.SPECIAL,Vector3(who-2.5,1.,2.),who,3,Vector3.FORWARD)
	var peak:=0
	var surfaces:=0
	var start:=Time.get_ticks_usec()
	for frame in 30:
		fx._process(DT)
		peak=maxi(peak,fx._used)
		surfaces=maxi(surfaces,fx._floor.get_surface_count())
	print("Six ice casts, mean CPU ",(Time.get_ticks_usec()-start)/30," us, peak sprites ",peak,", surfaces ",surfaces)
	check(peak>0 and peak<Effects.CAP,"concurrent discharges fit the shared batch")
	check(surfaces<=Game.COUNT*2,"one column and one splinter surface per cast")
	check(fx._used==0 and fx._floor.get_surface_count()==0,"batch cleared")
	fx.free()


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
	w.nickname="冰冰"
	w.activate("play")
	var f:=stage(3)
	var victim:Game.Fighter=w.game.players[1]
	victim.p=Vector3(0.,0.,-7.)
	victim.previous_p=victim.p
	# Leave a fighter outside the shot to avoid the all-hit cutaway.
	var other:Game.Fighter=w.game.players[2]
	other.p=Vector3(-11.,0.,2.)
	other.previous_p=other.p
	w.arm=w.DEFAULT_ARM
	w._face_closest()
	w._update_camera(0.)
	key(true)
	var frames:=roundi(Game.ICE_CHARGE_FULL/DT)
	_tick(frames/2)
	var held:=_cue(Game.WINDUP)
	check(held!=null and w.impact._used>0,"crystals gather during windup")
	check(held!=null and held.full_age<0.,"no early pulse")
	await capture("gather")
	_tick(frames-frames/2+3)
	check(f.ice_charge>=Game.ICE_CHARGE_FULL-.0001,"held to maximum")
	check(held==_cue(Game.WINDUP) and held.full_age>0. and held.full_age<.1,"full pulse starts once")
	var peak:int=w.impact._used
	await capture("full")
	_tick(7)
	await capture("pulse")
	_tick(42)
	check(held==_cue(Game.WINDUP) and held.full_age>.8,"steady hold never retriggers")
	check(peak>w.impact._used and w.impact._used>0,"steady crystals remain after the wave")
	await capture("hold")

	var origin:=f.p+Vector3.UP
	var axis:=Game.skill_axis(f)
	key(false)
	_tick()
	var release:=_cue(Game.SPECIAL)
	check(release!=null and release.p.is_equal_approx(origin),"authoritative beam origin")
	check(release!=null and release.dir.is_equal_approx(axis),"last preview direction")
	check(release!=null and release.ice_level>.99 and not _cue(Game.WINDUP),"charged burst replaces the windup")
	check(victim.frozen>0. and w.impact._floor.get_surface_count()>0,"freeze and clipped shell on first frame")
	check(w.finale<=0.,"sampling the live shot")
	await capture("release")
	_tick(5)
	await capture("blast")
	_tick(6)
	await capture("splinters")
	_tick(7)
	await capture("tail")
	_tick(48)
	check(_cue(Game.SPECIAL)==null and w.impact._floor.get_surface_count()==0,"release leaves no surfaces")

	f=stage(3)
	key(true)
	_tick(28)
	Game.cancel_inputs(f)
	_tick()
	check(_cue(Game.SPECIAL)==null and _cue(Game.WINDUP)==null,"cancel closes without discharging")
	key(false)
	_tick()
	stage(3)
	key(true)
	_tick(5)
	key(false)
	_tick()
	check(_cue(Game.SPECIAL)==null and _cue(Game.WINDUP)==null,"tap never creates a column")
	_lens()
	_six_casts()
	print("Ice burst: ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)

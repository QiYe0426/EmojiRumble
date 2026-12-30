extends SceneTree
## Headless geometry checks plus optional gameplay frames on a real renderer.
const Rules=preload("res://match.gd")
const Stamp=preload("res://ice_projection.gd")
const Cover=preload("res://cover.gd")
var game:=Rules.new()
var face:=Stamp.new()
var camera:=Camera3D.new()
var f:Rules.Fighter
var faults:=0
var checks:=0


func _initialize() -> void:
	_run.call_deferred()


func check(ok:bool,message:String) -> void:
	checks+=1
	if not ok:
		faults+=1
		if faults<=12: printerr("FAIL ",message)


func pose(at:Vector3,axis:Vector3) -> void:
	f.p=at
	f.facing=Rules.flat(axis).normalized()
	if f.facing.is_zero_approx(): f.facing=Vector3.FORWARD
	f.attack_pitch=Rules.elevation(axis)
	f.aim=-f.facing
	f.aim_pitch=.95
	f.cast_pending=true
	f.ice_charge=1.
	for g in game.players:
		g.shield=0.
		g.stealth=0.
		g.dead=0. if g==f else 10.


func sample() -> void:
	face.update_aim(game,0,camera)


func _run() -> void:
	root.add_child(face)
	root.add_child(camera)
	game.player_count=3
	game.reset(0)
	game.countdown=0.
	game.set_skin(0,3)
	f=game.players[0]
	var g:=game.players[1]
	var h:=game.players[2]
	pose(Vector3(0.,0.,4.),Vector3.FORWARD)
	f.ice_charge=Rules.ICE_CHARGE_MIN-.01
	sample()
	check(not face.visible,"tap fan has no ice projection")
	check(Stamp.aim_point(game,f).distance_to(f.p+Vector3.UP)<=Rules.ICE_FAN_RANGE+.001,"tap sight range")
	f.ice_charge=Rules.ICE_CHARGE_MIN
	g.p=Vector3(0.,0.,-2.)
	h.p=Vector3(0.,0.,-5.)
	g.dead=0.
	h.dead=0.
	sample()
	check(face.visible and face.position.is_equal_approx(g.p),"first valid impact on held beam")
	var supplied:=Stamp.aim_point(game,f)
	check(supplied.is_equal_approx(g.p+Vector3.UP),"actual beam instead of mouse")
	camera.rotation.y=.92
	face.update_aim(game,0,camera,supplied)
	var side:=camera.global_basis.x
	var right:Vector2=face._paint.get_shader_parameter("right")
	check(right.is_equal_approx(Vector2(side.x,side.z)),"camera rotation with cached tip")
	g.stealth=4.
	sample()
	check(face.position.is_equal_approx(h.p),"hidden body cannot affect aim or projection")
	g.stealth=0.
	g.shield=3.
	sample()
	check(face.position.is_equal_approx(h.p),"shielded target skipped")
	pose(Vector3(-4.5,0.,4.),Vector3.BACK)
	g.p=Vector3(-4.5,0.,11.)
	g.dead=0.
	sample()
	var box:AABB=Cover.Forts.BLOCKS[0]
	check(face.visible and face.position.z<box.position.z,"stops at near crate wall")
	for point in face._points:
		check((face.position+point).z<box.position.z,"mark clipped before crate")
	pose(Vector3(-4.5,7.,8.6),Vector3.DOWN)
	sample()
	check(face.visible and is_equal_approx(face.position.y,box.end.y),"crate top")
	for point in face._points:
		check(Cover.within(box,face.position+point),"no spill from crate roof")
	pose(Vector3(14.,7.,0.),Vector3.DOWN)
	sample()
	check(face.visible and is_equal_approx(face.position.y,Cover.Forts.BLOCKS[Cover.Forts.BRIDGE].end.y),"bridge deck")
	pose(Vector3(10.,0.,0.),Vector3.RIGHT)
	g.p=Vector3(14.,0.,0.)
	g.dead=0.
	sample()
	check(face.visible and is_equal_approx(face.position.y,Rules.level(g.p)),"underpass floor")
	pose(Vector3(0.,8.,4.),Vector3.FORWARD)
	g.p=Vector3(0.,8.,-3.)
	g.dead=0.
	sample()
	check(face.visible and Rules.flat(face.position-g.p).length()<.001,"airborne target over valid terrain")
	g.stealth=1.
	sample()
	check(not face.visible,"empty airborne lane")
	pose(Vector3(0.,0.,-4.),Vector3.FORWARD)
	sample()
	check(face.visible and face.position.y>.5,"bank intercept")
	for point in face._points:
		var p:=face.position+point
		check(absf(p.y-Rules.level(p))<.08,"follow bank")
	pose(Vector3.ZERO,Vector3.RIGHT)
	sample()
	check(face.visible and face.position.x>18. and Cover.on_island(face.position),"flat open lane")
	pose(Vector3.ZERO,Vector3.UP)
	sample()
	check(not face.visible,"no misleading sky projection")
	pose(Vector3(25.,1.,0.),Vector3.RIGHT)
	sample()
	check(not face.visible,"no ocean projection")
	pose(Vector3(0.,2.,4.),Vector3(0.,-.5,-1.))
	sample()
	var tip:=Stamp.aim_point(game,f)
	check(face.visible and Rules.flat(face.position-tip).length()<.001,"actual beam footprint")
	f.cast_pending=false
	sample()
	check(not face.visible,"release")
	face.clear()
	face.free()
	camera.free()
	if DisplayServer.get_name()!="headless" and not OS.get_cmdline_user_args().is_empty():
		await _render(OS.get_cmdline_user_args()[0])
	print("Ice projection: ",checks," checks, ",faults," failures")
	quit(1 if faults else 0)


func _render(folder:String) -> void:
	var w=load("res://main.tscn").instantiate()
	root.add_child(w)
	w.set_process(false)
	w.set_physics_process(false)
	w.audio.muted=true
	w.nickname="海岛高手"
	w.me=0
	w.player_count=2
	w.activate("play")
	game=w.game
	game.set_skin(0,3)
	game.set_skin(1,2)
	w._apply_fighters()
	game.countdown=0.
	game.clock=90.
	f=game.players[0]
	camera=w.camera
	face=w.ice_projection
	for drop in game.drops: drop.delay=30.
	for view in [
		["dive",Vector3(0.,6.1,4.),Vector3(.24,-1.10,-1.),.96,0.],
		["court",Vector3(0.,2.7,4.5),Vector3(0.,-.46,-1.),.58,0.],
		["turn",Vector3(0.,3.4,4.),Vector3(.27,-.74,-1.),.72,0.],
		["slope",Vector3(0.,0.,-4.),Vector3.FORWARD,.14,0.],
		["bridge",Vector3(14.,7.,4.),Vector3(0.,-1.,-1.),.91,0.],
		["crate",Vector3(-4.5,0.,3.4),Vector3.BACK,.33,PI],
		["target",Vector3(0.,0.,4.),Vector3.FORWARD,.17,0.]
	]:
		pose(view[1],view[2])
		f.cast_length=Rules.CAST_LENGTH[3]
		f.cast=f.cast_length-.34
		f.grounded=f.p.y<=Rules.level(f.p)+.1
		f.ice_held=true
		game.players[1].dead=0.
		game.players[1].p=Vector3(0.,0.,-2.) if view[0]=="target" else Vector3(-7.,0.,2.)
		for g in game.players:
			g.previous_p=g.p
			w.avatars[g.id].position=g.p
		w.yaw=view[4]
		w.pitch=view[3]
		w._reset_orbit=true
		w._update_world(0.)
		w._update_camera(0.)
		w.ui.queue_redraw()
		await RenderingServer.frame_post_draw
		check(face.visible,"display "+view[0])
		check(root.get_texture().get_image().save_png(folder.path_join(view[0]+".png"))==OK,"save "+view[0])

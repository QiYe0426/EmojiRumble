extends SceneTree
## Run headless for assertions, or pass -- <output_directory> to save game frames.
const Game = preload("res://match.gd")
const Cover = preload("res://cover.gd")
const Forts = preload("res://forts.gd")
const DT := 1. / 60.
var w
var output := ""
var errors := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok:bool, label:String) -> void:
	if not ok:
		printerr("FAIL ",label)
		errors+=1

func _run() -> void:
	var args:=OS.get_cmdline_user_args()
	if not args.is_empty() and DisplayServer.get_name()!="headless":
		output=args[0]
		check(DirAccess.make_dir_recursive_absolute(output)==OK,"create capture folder")
	w=load("res://main.tscn").instantiate()
	root.add_child(w)
	w.set_process(false)
	w.set_physics_process(false)
	w.audio.muted=true
	w.player_count=2
	w.me=0
	w.nickname="海岛高手"
	w.activate("play")
	w.game.countdown=0.
	w.game.clock=Game.DURATION-15.
	for f in w.game.players:
		f.human=true
		f.shield=0.
	for d in w.game.drops:
		d.delay=99.
	# Keep the local fighter still and orbit the normal player camera.
	# Both pieces meeting at the corner must yield at the same time.
	await _orbit("corner",Vector3(-9.63,0,-4.17),PI*.25,-PI*.75,.15,[3,6])
	await _orbit("crate",Vector3(-4.5,0,6.65),0.,PI,.20,[0])
	await _orbit("stack",Vector3(7,0,8.30),0.,PI,.40,[1,2])
	await _orbit("pier",Vector3(14,0,2.45),0.,-PI*.5,.18,[8,10])
	await _orbit("parapet",Vector3(-12.13,4.25,-5.),-PI*.5,PI*.5,.12,[4])
	await _orbit("ridge",Vector3(-2.35,0,-13.55),PI,0.,.13,[14])
	w.game.players[1].dead=99.
	w._melee=0.
	for hz in [30,60,144]:
		for rate in [3.65,8.0]:
			_spin(hz,rate)
	print("Corner camera: ",errors," failures")
	quit(1 if errors else 0)

func _spin(hz:int, rate:float) -> void:
	# No movement input. Turn through the bridge, a ramp and a tight wall
	# junction, including the yaw wrap, at the lowest supported pitch.
	var player:Game.Fighter=w.game.players[w.me]
	var head:MeshInstance3D=w.avatars[w.me]._head
	var cam:Camera3D=w.camera
	var highest:=0.
	var largest_turn:=0.
	var blocked:=0
	var clips:=0
	var dt:=1./hz
	for home:Vector3 in [Vector3(14.,0,0),Vector3(8.5,0,-7.5),Vector3(-9.63,0,-4.17)]:
		home.y=Game.level(home)
		player.p=home
		player.previous_p=home
		w._update_world(0.)
		w.pitch=-.13
		w.yaw=0.
		w._update_camera(0.)
		for frame in ceili(TAU/(dt*rate)):
			var before:=cam.global_transform
			w.yaw=wrapf(w.yaw+rate*dt,-PI,PI)
			w._update_camera(dt)
			highest=maxf(highest,absf(cam.position.y-before.origin.y))
			largest_turn=maxf(largest_turn,before.basis.z.angle_to(cam.basis.z))
			for i in Forts.BLOCKS.size():
				var box:AABB=Forts.BLOCKS[i]
				if box.grow(.15).has_point(cam.position) or box.intersects_segment(cam.position,head.global_position)!=null:
					if w.forts.parts[i].visible:
						blocked+=1
			for i in range(1,21):
				var ray:=head.global_position.lerp(cam.position,i/20.)
				if Cover.on_island(ray) and ray.y<=Game.level(ray):
					clips+=1
	var label:="orbit %d Hz %.2f rad/s"%[hz,rate]
	print(label,"  vertical step=%.3f, turn=%.2f deg, solid crossings=%d, terrain clips=%d"%[
		highest,rad_to_deg(largest_turn),blocked,clips])
	check(highest<dt*(17. if rate<4. else 28.),label+" bounded vertical travel")
	check(largest_turn<dt*rate*1.30,label+" camera turn stays close to requested rate")
	check(blocked==0 and clips==0,label+" unobstructed near plane and sightline")

func _orbit(label:String, pos:Vector3, occluded:float, clear:float, pitch:float, expected:Array) -> void:
	var player:Game.Fighter=w.game.players[w.me]
	pos.y=Cover.floor_at(pos,maxf(pos.y,Game.level(pos))+.05)
	check(not Cover.occupied(pos),label+" valid standing position")
	player.p=pos
	player.previous_p=pos
	player.grounded=true
	w.pitch=pitch
	w.yaw=clear
	w._update_world(DT)
	w._update_camera(0.)
	for i in expected:
		check(w.forts.parts[i].visible,label+" initial solid %d"%i)
	check(_turn(clear,occluded,expected[0]),label+" blends into outline")
	var head:MeshInstance3D=w.avatars[w.me]._head
	var cam:Camera3D=w.camera
	check(head.is_visible_in_tree() and cam.is_position_in_frustum(head.global_position),label+" head in frame")
	# Raw simulation bounds independently verify this is a real obstruction
	# and that rendering it transparent has not removed the collision.
	var crossed: Array[int]=[]
	for i in Forts.BLOCKS.size():
		var box:AABB=Forts.BLOCKS[i]
		if box.intersects_segment(cam.position,head.global_position)!=null:
			crossed.append(i)
			check(not w.forts.parts[i].visible and w.forts._outlines[i].visible,label+" clear sight through %d"%i)
	print(label," sightline crosses ",crossed)
	for i in expected:
		check(i in crossed,label+" obstruction %d"%i)
	check(Cover.blocked(cam.position,head.global_position),label+" still blocks attacks")
	for step in range(1,20):
		var ray:=cam.position.lerp(head.global_position,step/20.)
		check(ray.y>Game.level(ray),label+" terrain below head sightline")
	check(w.forts.parts[11].visible and not w.forts._outlines[11].visible,label+" unrelated crate stays solid")
	await _capture(label)
	# A one-frame break in the obstruction must not flash the solid wall.
	w.yaw=clear
	w._update_camera(DT)
	for i in expected:
		check(not w.forts.parts[i].visible,label+" hold through jitter %d"%i)
	w.yaw=occluded
	w._update_camera(DT)
	check(_turn(occluded,clear,expected[0]),label+" blends back to solid")
	check(not Cover.blocked(cam.position,head.global_position),label+" clear sightline")
	for i in expected:
		check(w.forts.parts[i].visible and not w.forts._outlines[i].visible,label+" restores %d"%i)
	await _capture(label+"_clear")

func _turn(start:float, finish:float, sample:int) -> bool:
	var steps:=ceili(absf(finish-start)/(3.65*DT))
	var blended:=false
	for frame in steps+24:
		w.yaw=lerpf(start,finish,minf(1.,float(frame+1)/steps))
		w._update_world(DT)
		w._update_camera(DT)
		if w.forts.parts[sample].visible and w.forts._outlines[sample].visible:
			blended=true
	return blended

func _capture(label:String) -> void:
	if output.is_empty():
		return
	w.ui.queue_redraw()
	await RenderingServer.frame_post_draw
	var frame:=root.get_texture().get_image()
	check(frame.save_png(output.path_join(label+".png"))==OK,label+" saved")

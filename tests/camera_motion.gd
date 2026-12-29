extends SceneTree
## Deterministic camera checks using the same physics steps and camera controller as a match.
const Game = preload("res://match.gd")
const DT := 1./60.
var w
var errors := 0
func _initialize() -> void:
	w=load("res://main.tscn").instantiate()
	root.add_child.call_deferred(w)

func check(ok:bool,label:String) -> void:
	if not ok:
		errors+=1
		printerr("FAIL ",label)

func _process(_dt:float) -> bool:
	if not w.is_node_ready():
		return false
	w.audio.muted=true
	w.activate("play")
	w.game.countdown=0.
	for f in w.game.players:
		f.human=true
		if f.id!=w.me:
			f.dead=99.
	for d in w.game.drops:
		d.delay=99.
	var a:Game.Fighter=w.game.players[w.me]
	var cam:Camera3D=w.camera
	check(w.arm<6.2 and w.arm>5.,"closer starting distance")
	var switches:=0
	var max_lift:=.0
	var at:=Vector3.ZERO
	for home in [Vector3(-4.5,0,5.55),Vector3(-9.,0.,-5.),Vector3(14.,0.,0.),Vector3(-.1,0.,-10.5),Vector3(-16.,0.,-12.)]:
		a.p=home
		a.p.y=Game.level(a.p)
		w.avatars[w.me].position=a.p
		w.pitch=.12
		w.yaw=0.
		w._update_camera(0.)
		var previous:Array=[]
		for p in w.forts.parts:
			previous.append(p.mesh)
		for frame in 240:
			var y:=cam.position.y
			w.yaw+=TAU/240.
			w._update_camera(DT)
			if absf(cam.position.y-y)>max_lift:
				max_lift=absf(cam.position.y-y)
				at=a.p
			for i in previous.size():
				var mesh=w.forts.parts[i].mesh
				if mesh!=previous[i]:
					switches+=1
					previous[i]=mesh
	print("Orbit: mesh swaps=",switches,", peak vertical step=",max_lift," near ",at)
	check(switches==0,"occluders fade rather than replacing a whole mesh")
	check(max_lift<.29,"continuous orbit at the bridge, forts and ramps")
	w.pitch=.305
	w.yaw=0.
	a.p=Vector3.ZERO
	w.avatars[w.me].position=a.p
	w._update_camera(0.)
	var biggest:=0.
	var widest:=0.
	var jumped:=.0
	for i in 24:
		var prev_fov:=cam.fov
		var before:Vector3=w._local_position(a,DT*.999)
		w.game.control(w.me,Vector3.RIGHT,Game.DASH if i==3 else 0,Vector3.FORWARD)
		w.game.tick(DT)
		var next:Vector3=w._local_position(a,0.)
		jumped=maxf(jumped,before.distance_to(next))
		w.avatars[w.me].position=next
		w._update_camera(DT)
		biggest=maxf(biggest,absf(cam.fov-prev_fov))
		widest=maxf(widest,cam.fov-56.5)
	print("Dash: FOV step=",biggest,", amplitude=",widest,", render seam=",jumped)
	check(biggest<.28 and widest<1.15,"dash does not punch the lens")
	check(jumped<.09,"no position jump at a dash boundary")
	for hz in [30,60,144]:
		_routes(hz)
		_bank(hz)
	print("Camera motion: ",errors," failures")
	quit(1 if errors else 0)
	return false

func _routes(hz:int) -> void:
	var dt:=1./hz
	var cam:Camera3D=w.camera
	var avatar:Node3D=w.avatars[w.me]
	var highest:=0.
	var largest_turn:=0.
	var seam:=0.
	var clips:=0
	var solid:=0
	for route in [
		["bridge ramp",Vector3(9.,0,-7.),Vector3.RIGHT,-PI/2.,0.],
		["north descent",Vector3(0.,0,-14.),Vector3.BACK,PI,3.65],
		["pier",Vector3(14.,0,0),Vector3.BACK,0.,3.65],
		["stack",Vector3(1.4,0,8.3),Vector3.RIGHT,0.,0.],
		["wall slide",Vector3(-7.2,0,6.33),Vector3(1.,0,.3).normalized(),0.,3.65],
		["running jab",Vector3.ZERO,Vector3.RIGHT,PI/2.,0.]]:
		var jab:bool=route[0]=="running jab"
		w.game.reset(w.me)
		w.game.countdown=0.
		for fighter in w.game.players:
			fighter.human=true
			if fighter.id!=w.me:
				fighter.dead=99.
		for d in w.game.drops:
			d.delay=99.
		var f:Game.Fighter=w.game.players[w.me]
		var other:Game.Fighter=w.game.players[(w.me+1)%Game.COUNT]
		var direction:Vector3=route[2]
		f.p=route[1]
		f.p.y=Game.level(f.p)
		f.previous_p=f.p
		if jab:
			other.dead=0.
			other.p=Vector3.RIGHT*5.35
			other.previous_p=other.p
		w.pitch=-.13
		w.yaw=route[3]
		w._melee=0.
		w._update_world(0.)
		w._update_camera(0.)
		var tick:=0
		for frame in ceili(.43*hz):
			var before:=cam.global_transform
			var time:=(frame+1)*dt
			# Drive the same 60 Hz physics and sample the interval at each display rate.
			while (tick+1)*DT<=time+.0000001:
				var prior:Vector3=w._local_position(f,DT*.999)
				var action:=Game.DOWN|Game.UP if jab else Game.DASH
				var move:=direction if tick>=3 and tick<12 else Vector3.ZERO
				w.game.control(w.me,move,action if tick==3 else 0,direction)
				w.game.tick(DT)
				seam=maxf(seam,prior.distance_to(w._local_position(f,0.)))
				tick+=1
			w.yaw=wrapf(route[3]+route[4]*time,-PI,PI)
			avatar.position=w._local_position(f,time-tick*DT)
			w._update_camera(dt)
			highest=maxf(highest,absf(cam.position.y-before.origin.y))
			largest_turn=maxf(largest_turn,before.basis.z.angle_to(cam.basis.z))
			var head:Vector3=w.avatars[w.me]._head.global_position
			for i in Game.Cover.Forts.BLOCKS.size():
				var box:AABB=Game.Cover.Forts.BLOCKS[i]
				if w.forts.parts[i].visible and box.intersects_segment(cam.position,head)!=null:
					solid+=1
			for i in range(1,21):
				var ray:=head.lerp(cam.position,i/20.)
				if Game.Cover.on_island(ray) and ray.y<Game.level(ray):
					clips+=1
		if jab:
			check(other.hp>0,"running jab reached hitstop")
	var label:="action routes %d Hz"%hz
	print(label,"  vertical step=%.3f, turn=%.2f deg, interpolation gap=%.4f, solid=%d, clips=%d"%[
		highest,rad_to_deg(largest_turn),seam,solid,clips])
	check(highest<dt*33.,label+" bounded camera climb")
	check(largest_turn<dt*6.1,label+" bounded camera rotation")
	check(seam<.01,label+" no jump when hitstop begins or dash ends")
	check(solid==0 and clips==0,label+" unobstructed character")

func _bank(hz:int) -> void:
	# Begin a turn from rest at the shoulder of the bridge, then check
	# a walk and a dash from the low tunnel towards the steep approach.
	var dt:=1./hz
	var cam:Camera3D=w.camera
	var player:Game.Fighter=w.game.players[w.me]
	var body:Node3D=w.avatars[w.me]
	for f in w.game.players:
		if f.id!=w.me: f.dead=99.
	var peak:=0.
	var tilt:=0.
	var clips:=0
	for path in [
		[Vector3(17.23,0,3.29),5.8,.05,0.,9.,Vector3.ZERO],
		[Vector3(17.32,0,3.60),9.5,.05,0.,9.,Vector3.ZERO],
		[Vector3(18.77,0,-6.36),9.5,-.13,0.,4.,Vector3.ZERO],
		[Vector3(15.54,0,1.58),9.5,-.13,-.39,4.8,Vector3(-.659,0,.752)*7.5],
		[Vector3(17.04,0,.29),9.5,.05,-1.15,4.8,Vector3(-.698,0,.716)*23.5]]:
		var speed:Vector3=path[5]
		player.p=path[0]
		player.p.y=Game.level(player.p)
		player.previous_p=player.p
		player.grounded=true
		w.arm=path[1]
		w.pitch=path[2]
		w.yaw=path[3]
		w._melee=0.
		body.position=player.p
		w._update_camera(0.)
		for frame in ceili((.15 if speed.length()>8. else .43)*hz):
			var before:=cam.transform
			w.yaw=wrapf(w.yaw+path[4]*dt,-PI,PI)
			if speed!=Vector3.ZERO:
				player.p=Game.Cover.move_body(player.p,player.p+speed*dt,true).p
				body.position=player.p
			w._update_camera(dt)
			# Normalize by the zoomed arm. A farther eye travels farther
			# for the same apparent angular change on screen.
			peak=maxf(peak,absf(cam.position.y-before.origin.y)*w.DEFAULT_ARM/w.arm)
			tilt=maxf(tilt,before.basis.z.angle_to(cam.basis.z)/path[4])
			if w._terrain_lift(player.p,cam.position)>.001: clips+=1
	w.arm=w.DEFAULT_ARM
	print("Bridge %d Hz: lift %.3f, turn multiplier %.3f, clips %d"%[hz,peak,tilt*hz,clips])
	check(peak<dt*36.,"no forced vertical jump past the edge of the ramp")
	check(tilt<dt*1.4,"angle tracks the requested turn on uneven terrain")
	check(clips==0,"ramp never clips the sightline")

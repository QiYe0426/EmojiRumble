extends SceneTree
## Mouse events stay inside the automated viewport. Step at 60 Hz so the
## last dash frame and the first solid frame can be compared.
const Game = preload("res://match.gd")
const DT := 1./60.
const GAPS := [1.40,2.15,3.20,3.23,3.28,3.30,3.50,4.2,5.35,6.1,8.]
var w
var errors := 0
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok:bool,label:String) -> void:
	checks+=1
	if not ok:
		errors+=1
		if errors<=12:
			printerr("FAIL ",label)

func _input_event(code:int, pressed:bool) -> void:
	if code<0:
		var mouse:=InputEventMouseButton.new()
		mouse.button_index=-code
		mouse.pressed=pressed
		mouse.position=Vector2(720,405)
		mouse.global_position=mouse.position
		root.push_input(mouse,true)
	else:
		var key:=InputEventKey.new()
		key.keycode=code
		key.physical_keycode=code
		key.pressed=pressed
		root.push_input(key,true)

func _motion(amount:Vector2) -> void:
	var motion:=InputEventMouseMotion.new()
	motion.relative=amount
	root.push_input(motion,true)

func _test_mouse_only() -> void:
	w.activate("play")
	w.yaw=0.
	w.pitch=.3
	w.sensitivity=1.
	_motion(Vector2(10,2))
	_check(is_equal_approx(w.yaw,.034) and is_equal_approx(w.pitch,.3052),"normal mouse input is immediate")
	for code in [0,-MOUSE_BUTTON_LEFT,-MOUSE_BUTTON_RIGHT]:
		var start:=Vector2(w.yaw,w.pitch)
		# Synthetic pair of opposite raw cursor displacements, split across
		# render frames. A normal short turn must survive the pair.
		if code: _input_event(code,true)
		_motion(Vector2(640,360))
		w._process(DT)
		_check(Vector2(w.yaw,w.pitch).is_equal_approx(start),"single frame pointer excursion")
		_motion(Vector2(-640,-360))
		_motion(Vector2(6,-4))
		if code: _input_event(code,false)
		w._process(DT)
		_check(Vector2(w.yaw,w.pitch).is_equal_approx(start+Vector2(.0204,-.0104)),"opposite excursions cancel without pitch clamp")
	var original:float=w.yaw
	_motion(Vector2(321,0))
	for i in 3: w._process(DT)
	_check(is_equal_approx(w.yaw-original,321.*.0034),"genuine large turn preserved")
	# Raw pointer warps straddle more display frames on a fast monitor.
	# A pitch at its clamp exposes even a brief, later cancelled excursion.
	var largest:=.0
	for sample in [[60,1,Vector2(192,108)],[120,3,Vector2(432,342)],[144,2,Vector2(640,360)],[240,4,Vector2(500,250)]]:
		var dt:float=1./sample[0]
		w._mouse(true)
		w.yaw=.23
		w.pitch=.94
		var normal:=Vector2(4,-3)
		var goal:=Vector2(w.yaw,w.pitch)
		for frame in 14:
			if frame==0: _motion(sample[2])
			if frame==sample[1]: _motion(-sample[2])
			if frame in [1,5]:
				_motion(normal)
				goal+=normal*Vector2(.0034,.0026)
			w._process(dt)
			largest=maxf(largest,Vector2(w.yaw,w.pitch).distance_to(goal))
		_check(Vector2(w.yaw,w.pitch).is_equal_approx(goal),"mirror pair preserves pitch and real input at %d Hz"%sample[0])
	print("Mirrored input peak deviation %.4f degrees"%rad_to_deg(largest))
	_check(largest<.0001,"ordinary input remains immediate around delayed mirror pairs")
	w._mouse(true)
	original=w.yaw
	for frame in 9:
		_motion(Vector2(185,0))
		w._process(1./144.)
		if frame>0:
			_check(absf(angle_difference(w.yaw,original+(frame+1)*185.*.0034))<.00001,"continuous fast turns retain full input")

func _run() -> void:
	w=load("res://main.tscn").instantiate()
	root.add_child(w)
	w.set_process(false)
	w.set_physics_process(false)
	w.audio.muted=true
	_check(w._automated and AudioServer.is_bus_mute(0),"silent automated session")
	w.nickname="海岛高手"
	w.player_count=2
	w.me=0
	for dash in [false,true]:
		var mouse:=-MOUSE_BUTTON_RIGHT if dash else -MOUSE_BUTTON_LEFT
		var key:=KEY_K if dash else KEY_J
		for walk in [false,true]:
			var tag:=("right/K" if dash else "left/J")+(" with W" if walk else " from rest")
			var peaks:={}
			for gap:float in GAPS:
				var button_trace:=_play(mouse,dash,walk,gap,peaks)
				var keyboard_trace:=_play(key,dash,walk,gap,peaks)
				var same:=true
				for i in button_trace.size():
					same=same and button_trace[i].is_equal_approx(keyboard_trace[i])
				_check(same,tag+" mouse and keyboard agree at "+str(gap))
			var detail:PackedStringArray=[]
			for name in peaks:
				var p:Dictionary=peaks[name]
				detail.append("%s %.4f (%.2fm, frame %d)"%[name,p.value,p.gap,p.tick])
			print(tag," ",", ".join(detail))
			# The normal dash travels .392 m per tick. A full assisted
			# jab may combine a .361 m plant and one running step.
			_check(peaks.body.value<(.46 if dash else .55),tag+" body jump "+str(peaks.body))
			_check(peaks.back.value<.16,tag+" recoil without being hit "+str(peaks.back))
			_check(peaks.view.value<.50,tag+" camera jump "+str(peaks.view))
			_check(peaks.lens.value<.60,tag+" FOV jump "+str(peaks.lens))
			_check(peaks.seam.value<.01,tag+" interpolation seam "+str(peaks.seam))
			_check(peaks.tilt.value<.055,tag+" view rotation "+str(peaks.tilt))
	_test_mouse_only()
	print("Click motion: ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)

func _peak(data:Dictionary, key:String, value:float, gap:float, tick:int) -> void:
	if not data.has(key) or data[key].value<value:
		data[key]={"value":value,"gap":gap,"tick":tick}

func _play(code:int,dash:bool,walk:bool,gap:float,peaks:Dictionary) -> PackedVector3Array:
	w.activate("play")
	w.game.countdown=0.
	w.game.clock=90.
	w.yaw=PI*.5
	w.pitch=.305
	for f:Game.Fighter in w.game.players:
		if not f.active:
			continue
		f.human=true
		f.shield=0.
		f.p=Vector3.RIGHT*gap*f.id
		f.previous_p=f.p
		f.v=Vector3.ZERO
		f.facing=Vector3.RIGHT if f.id==0 else Vector3.LEFT
		f.aim=f.facing
		w.avatars[f.id].position=f.p
	for d in w.game.drops:
		d.delay=99.
	var a:Game.Fighter=w.game.players[0]
	var b:Game.Fighter=w.game.players[1]
	var cam:Camera3D=w.camera
	# Let the close-combat camera settle before sending the first click.
	# Reuse the same phase of the hit tremor for the keyboard comparison.
	w.t=1.
	w._update_world(DT)
	w._update_camera(0.)
	for i in 40:
		w._update_camera(DT)
	var trace:=PackedVector3Array()
	var triggered:=false
	if walk:
		_input_event(KEY_W,true)
	_input_event(code,true)
	for tick in range(1,25):
		if tick==3:
			_input_event(code,false)
		var before:=a.p
		var seam:Vector3=w._local_position(a,DT*.999)
		var old_pose:=cam.get_camera_transform()
		var old_fov:=cam.fov
		w._physics_process(DT)
		var next:Vector3=w._local_position(a,0.)
		w._process(DT)
		triggered=triggered or (a.dash>0. if dash else a.punch_pending)
		trace.append(a.p)
		trace.append(w.avatars[0].position)
		var view:=cam.get_camera_transform()
		trace.append(view.origin)
		trace.append(view.basis.z)
		trace.append(Vector3(cam.fov,cam.h_offset,cam.v_offset))
		var delta:=a.p-before
		_peak(peaks,"body",delta.length(),gap,tick)
		_peak(peaks,"back",maxf(.0,-delta.x),gap,tick)
		_peak(peaks,"view",old_pose.origin.distance_to(view.origin),gap,tick)
		_peak(peaks,"lens",absf(cam.fov-old_fov),gap,tick)
		_peak(peaks,"seam",seam.distance_to(next),gap,tick)
		_peak(peaks,"tilt",old_pose.basis.z.angle_to(view.basis.z),gap,tick)
		_check(absf(w.yaw-PI*.5)<.0001 and absf(w.pitch-.305)<.0001,"click changed yaw or pitch")
		_check(w.avatars[0]._head.is_visible_in_tree() and cam.is_position_in_frustum(w.avatars[0]._head.global_position),
			"local head left frame")
	if walk:
		_input_event(KEY_W,false)
	_check(triggered,"input delivered "+str(code))
	_check(a.hp==0 and (dash or gap>4. or b.hp>0),"uncontested action")
	return trace

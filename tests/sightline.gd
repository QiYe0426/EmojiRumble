extends SceneTree
## Compare the rendered centre pixel to real world-space casts and punches.
const Game=preload("res://match.gd")
const DT:=1./60.
var w
var checks:=0
var failures:=0
var peak:=0.

func _initialize() -> void:
	_run.call_deferred()

func check(ok:bool,label:String) -> void:
	checks+=1
	if not ok:
		failures+=1
		if failures<9: printerr("FAIL ",label)

func _run() -> void:
	w=load("res://main.tscn").instantiate()
	root.add_child(w)
	w.set_process(false)
	w.set_physics_process(false)
	w.audio.muted=true
	w.me=0
	w.player_count=2
	w.nickname="海岛高手"
	w.activate("play")
	var game:Game=w.game
	game.countdown=0.
	var f:=game.players[0]
	var g:=game.players[1]
	f.human=true
	g.human=true
	g.dead=99.
	# Test the unobstructed reach sphere above all terrain, including a
	# 50 m vertical beam. Ground and cover are checked separately below.
	f.p=Vector3(0.,60.,0.)
	f.grounded=false
	w.avatars[0].position=f.p
	var cam:Camera3D=w.camera
	var center:=root.get_visible_rect().size*.5
	for skin in Game.COUNT:
		game.set_skin(0,skin)
		for use_skill:bool in [false,true]:
			if use_skill and skin in [0,4]: continue
			w._keys=Game.SKILL if use_skill else Game.DOWN|Game.UP
			for zoom:float in [4.8,5.8,9.5]:
				w.arm=zoom
				for pitch:float in [-1.57,-1.1,-.4,.0,.305,.8,1.35,1.57]:
					w.pitch=pitch
					w.yaw=skin*.89+pitch
					w._update_camera(0.)
					game.control(0,Vector3.ZERO,0,w.crosshair_axis())
					var axis:=Game.skill_axis(f) if use_skill else Game.attack_axis(f)
					var reach:float=Game.SKILL_RANGES[skin] if use_skill else Game.reach_for(skin,0)
					var end:=f.p+Vector3.UP+axis*reach
					var pixels:=cam.unproject_position(end).distance_to(center)
					peak=maxf(peak,pixels)
					check(not cam.is_position_behind(end) and pixels<.5,"skin %d skill %s pitch %.2f zoom %.1f miss %.2fpx"%[skin,use_skill,pitch,zoom,pixels])
	w.arm=w.DEFAULT_ARM
	w._keys=0
	for sign_y:float in [-1.,1.]:
		w._turn_camera(Vector2(0.,sign_y*4000))
		w._update_camera(0.)
		var axis:Vector3=w.crosshair_axis()
		check(-axis.y*sign_y>.9999,"vertical mouse limit %s"%axis)
		game.control(0,Vector3.RIGHT,0,axis)
		check(Game.attack_axis(f).dot(axis)>.99999,"vertical aim survives movement")
	for pos:Vector3 in [Vector3(0.,0.,-.0),Vector3(3.,2.,-3.),Vector3(1.,-2.,.2),Vector3(-4.,5.,1.),Vector3(.1,4.,.1)]:
		if pos==Vector3.ZERO: continue
		g.dead=0.
		g.shield=0.
		g.p=f.p+pos
		w._face_closest()
		w._update_camera(0.)
		check(cam.unproject_position(g.p+Vector3.UP).distance_to(center)<.75,"Q centres target %s"%pos)
		check(w.crosshair_axis().dot(pos.normalized())>.99999,"Q matches the body under the reticle")
	g.p=f.p+Vector3(3.,0.,2.7)
	f.aim=Vector3.RIGHT
	f.aim_pitch=0.
	game._strike(f)
	check(f.strike_offset.normalized().dot(Vector3.RIGHT)>.99999 and f.strike_lock<0,"side target cannot reroute jab")
	_releases()
	_ground_orbit()
	_ice_aim()
	_ice_markers()
	_guest_rift()
	print("Centre-ray tests ",checks,", failures ",failures,", largest miss ",peak," px")
	quit(1 if failures else 0)

func _releases() -> void:
	# Actually press buttons through the player controller, including movement
	# of the mouse before contact. Inspect the axis recorded on the release tick.
	var game:Game=w.game
	var events:Array[Vector3]=[]
	var record:=func(kind,_p,who,_value,_victim):
		if who==0 and kind==Game.SPECIAL: events.append(Game.skill_axis(game.players[0]))
	game.effect.connect(record)
	for skin in Game.COUNT:
		for attack in ["light","heavy","hammer","skill"]:
			if attack=="skill" and skin in [0,4]: continue
			for tilt:float in [-1.36,.21,1.38]:
				var label:="%d %s %.2f"%[skin,attack,tilt]
				events.clear()
				game.reset(0)
				game.countdown=0.
				game.set_skin(0,skin)
				game.players[1].dead=99.
				var f:=game.players[0]
				f.human=true
				f.p=Vector3.UP*36.
				f.grounded=false
				f.hammer=5. if attack=="hammer" else 0.
				w.avatars[0].position=f.p
				w.pitch=tilt
				w.yaw=1.3
				w._update_camera(0.)
				var is_skill:bool=attack=="skill"
				if is_skill and skin==1:
					w._keys=Game.SKILL
					w._physics_process(DT)
					check(f.stealth>0.,"first R "+label)
				w._keys=Game.SKILL if is_skill else Game.DOWN
				if attack=="light" or attack=="hammer": w._keys|=Game.UP
				var axis:=Vector3.ZERO
				var found:=false
				for frame in 65:
					if frame==34:
						if attack=="heavy": w._keys=Game.UP
						if is_skill: w._keys=Game.SKILL_UP
					if frame==3: w._turn_camera(Vector2(-91.,32.))
					if frame==36 and is_skill: w._turn_camera(Vector2(143.,51.))
					w.avatars[0].position=f.p
					w._update_camera(0.)
					if frame<=34 or (not is_skill and attack!="heavy"): axis=w.crosshair_axis()
					w._physics_process(DT)
					if is_skill and not events.is_empty():
						found=events.back().dot(axis)>.99998
						break
					if not is_skill and f.fist>0. and not f.punch_pending:
						found=f.strike_offset.normalized().dot(axis)>.99998
						break
				check(found,"actual launch follows current sight "+label)
	game.effect.disconnect(record)
	# At release the hands should actually reach up and down with the cone.
	for skin in [2,3,5]:
		var f:=game.players[0]
		game.set_skin(0,skin)
		var view=w.avatars[0]
		view.setup(skin)
		f.hand=1
		f.cast_length=Game.CAST_LENGTH[skin]
		f.cast=f.cast_length-Game.CAST_DELAY[skin]
		f.facing=Vector3.FORWARD
		var heights:Array[float]=[]
		for angle:float in [-1.3,1.3]:
			f.attack_pitch=angle
			w._update_world(0.)
			heights.append(view.fist_position(1).y)
		check(heights[1]>heights[0]+.6,"cast glove follows elevation %d"%skin)

func _ground_orbit() -> void:
	var game:Game=w.game
	game.reset(0)
	game.countdown=0.
	game.set_skin(0,1)
	var f:=game.players[0]
	f.p=Vector3.ZERO
	w.avatars[0].position=f.p
	w.yaw=0.
	game.players[1].dead=99.
	w._keys=Game.SKILL
	for distance:float in [4.8,5.8,9.5]:
		w.arm=distance
		var last:=-PI
		for degree in 91:
			w.pitch=-deg_to_rad(degree)
			w._update_camera(0.)
			var aim:Vector3=w.crosshair_axis()
			var angle:=Game.elevation(aim)
			check(aim.z<=.0001 and angle>=last-.0001 and w.camera.position.y>.2,
				"looking up never flips direction at %d degrees, zoom %.1f"%[degree,distance])
			last=angle

func _ice_aim() -> void:
	var game:Game=w.game
	game.reset(0)
	game.set_skin(0,3)
	game.countdown=0.
	game.players[1].dead=99.
	var f:=game.players[0]
	f.p=Vector3.ZERO
	f.grounded=true
	w.arm=w.DEFAULT_ARM
	w.pitch=.15
	w.yaw=0.
	w.avatars[0].position=f.p
	w._update_camera(0.)
	w._keys=Game.SKILL
	for i in 30:
		w._physics_process(DT)
		w._update_camera(DT)
	var before:=Vector2(w.yaw,w.pitch)
	w._turn_camera(Vector2(290.,24.))
	var goal:Vector2=Vector2(290.*.0034,24.*.0026)*w.sensitivity*.38
	w._physics_process(DT)
	w._update_camera(DT)
	var first:=Vector2(w.yaw,w.pitch)-before
	check(first.x>0. and first.y>0. and first.length()<goal.length()*.25,"both axes ease into the slower charge camera")
	for i in 6:
		w._physics_process(DT)
		w._update_camera(DT)
	var dir:=Game.skill_axis(f)
	var tip:=f.p+Vector3.UP+dir*Game.special_length(f.p+Vector3.UP,dir,3)
	var expected:Vector2=w.camera.unproject_position(tip)
	check(w.ui.ice_reticle(f).distance_to(expected)<.6 and expected.distance_to(Vector2(963,327))>40.,"show the turning beam's actual ground contact")
	for i in 58:
		w._physics_process(DT)
		w._update_camera(DT)
	check((Vector2(w.yaw,w.pitch)-before).distance_to(goal)<.0002,"charged camera settles at 38 percent sensitivity")
	check(w.ui.ice_reticle(f).distance_to(Vector2(963,327))<5.,"ground marker converges on the offset white sight")
	w._turn_camera(Vector2(-421.,-200.))
	for i in 7:
		w._physics_process(DT)
		w._update_camera(DT)
	var held_axis:=Game.skill_axis(f)
	check(held_axis.angle_to(w.crosshair_axis())>.1,"charged reticle trails quick turns")
	w._keys=Game.SKILL_UP
	w._physics_process(DT)
	check(not f.cast_pending and Game.skill_axis(f).is_equal_approx(held_axis),"release locks the shown direction without one more turn")
	var old_yaw:float=w.yaw
	w._turn_camera(Vector2(50.,0.))
	check(is_equal_approx(w.yaw-old_yaw,50.*.0034*w.sensitivity),"restore normal camera speed immediately on release")
	old_yaw=w.yaw
	for i in 15: w._physics_process(DT)
	check(w.yaw==old_yaw,"discard unapplied inertia on release")

func _ice_markers() -> void:
	var game:Game=w.game
	game.reset(0)
	game.set_skin(0,3)
	var f:=game.players[0]
	var g:=game.players[1]
	f.p=Vector3.ZERO
	f.facing=Vector3.FORWARD
	f.attack_pitch=0.
	f.cast_pending=true
	f.ice_charge=1.
	g.p=Vector3(0.,0.,-4.)
	w.avatars[0].position=f.p
	w.pitch=.12
	w.yaw=.18
	w._update_camera(0.)
	var at:Vector2=w.camera.unproject_position(g.p+Vector3.UP)
	check(w.ui.ice_reticle(f).distance_to(at)<.6,"marker uses the depth of the fighter on the beam, not the mouse")
	g.stealth=5.
	var start:=f.p+Vector3.UP
	var tip:=start+f.facing*Game.special_length(start,f.facing,3)
	check(w.ui.ice_reticle(f).distance_to(w.camera.unproject_position(tip))<.6,"invisible targets cannot shift the marker")
	f.p=Vector3(-4.5,0.,4.)
	f.facing=Vector3.BACK
	w.avatars[0].position=f.p
	w.yaw=PI
	w._update_camera(0.)
	start=f.p+Vector3.UP
	tip=start+f.facing*Game.special_length(start,f.facing,3)
	check(tip.z<7.2 and w.ui.ice_reticle(f).distance_to(w.camera.unproject_position(tip))<.6,"actual impact marker stops at a crate")

func _guest_rift() -> void:
	var f:=Game.Fighter.new()
	f.skin=1
	f.facing=Vector3.BACK
	f.cast_length=Game.CAST_LENGTH[1]
	var start:=Vector3(-4.5,0.,5.7)
	var sampled:=start
	for frame in range(1,21):
		f.cast=f.cast_length-Game.DEVIL_START-minf(.24,frame*DT)
		f.travel=5.6*(.5-.5*cos(PI*minf(1.,frame/12.)))
		f.p=start+Vector3.BACK*f.travel
		var next:Vector3=w._guest_motion.sample(f,false,sampled,.0,DT)
		check(next.z>=sampled.z and next.z<=f.p.z+.001 and next.distance_to(sampled)<.93,"guest glides through crate tick %d"%frame)
		sampled=next
	check(sampled.distance_to(start+Vector3.BACK*5.6)<.05,"guest finishes beyond the crate")

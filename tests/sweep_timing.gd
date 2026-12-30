extends SceneTree
## Feed normal skill inputs into the battle, then step the real director.
## Camera focus and the time a victim starts reacting are independent.
const Game = preload("res://match.gd")
const Cut = preload("res://sweep_cut.gd")
const DT := 1./60.
var w
var checks := 0
var failures := 0
var skin := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok:bool, label:String) -> void:
	checks+=1
	if not ok:
		failures+=1
		if failures<=15:
			printerr("FAIL ",Game.SKILL_NAMES[skin]," ",label)

func _run() -> void:
	quit(2)
	w=load("res://main.tscn").instantiate()
	root.add_child(w)
	w.set_process(false)
	w.set_physics_process(false)
	w.audio.muted=true
	w.nickname="海岛高手"
	check(w._automated and AudioServer.is_bus_mute(0),"isolated silent run")
	for id in Game.COUNT:
		skin=id
		_exercise()
	w.free()
	print("Sweep timing: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)

func _cast() -> void:
	w.player_count=3
	w.me=0
	w.activate("play")
	var game:Game=w.game
	game.countdown=0.
	game.set_skin(0,skin)
	w._apply_fighters()
	var positions:=[Vector3.ZERO,Vector3(2.55,0.,.2),Vector3(4.3,0.,-.3)]
	match skin:
		0:
			positions[2]=Vector3(-2.4,0.,1.3)
			game.players[2].hp=124
		1:
			# Later contact belongs to the earlier roster slot.
			positions[1]=Vector3(4.8,0.,-1.7)
			positions[2]=Vector3(1.95,0.,.2)
		4:
			positions[1]=Vector3.LEFT*8.
			positions[2]=Vector3.RIGHT*2.5
	for f in game.players:
		if not f.active: continue
		f.human=true
		f.p=positions[f.id]
		f.previous_p=f.p
		f.aim=Vector3.RIGHT if f.id==0 else -f.p.normalized()
		f.facing=f.aim
		f.v=Vector3.ZERO
		w.avatars[f.id].position=f.p
	for d in game.drops: d.delay=99.
	if skin==1:
		game.control(0,Vector3.ZERO,Game.SKILL|Game.SKILL_UP,Vector3.RIGHT)
		game.tick(DT)
	game.control(0,Vector3.ZERO,Game.SKILL,Vector3.RIGHT)
	var full_hold:=ceili(Game.ICE_CHARGE_FULL/DT)+1 if skin==3 else 0
	for step in 90+full_hold:
		if skin==3 and step==full_hold:
			game.control(0,Vector3.ZERO,Game.SKILL_UP,Vector3.RIGHT)
		game.tick(DT)
		if game.sweep!=null: return
		if skin==4 and game.players[2].hp==14 and game.players[1].p.x< -6.:
			check(w.finale==0.,"two pulses on one rival do not start the sweep")
			# Enter the cloud after the first two pulses.
			game.players[1].p=Vector3.LEFT*2.1

func _physics() -> Array:
	var state:=[w.game.clock]
	for f in w.game.players:
		if f.active:
			state.append([f.p,f.v,f.hp,f.damage,f.score,f.frozen,f.stun,f.hitstop])
	return state

func _ice_pose(actor) -> Array:
	# The block can slide. Only compare transforms inside it.
	var pose:=[actor._rig.transform,actor._paints[0].get_shader_parameter("squint")]
	for part in [actor._head]+actor._fists+actor._shoes:
		pose.append(part.transform)
	return pose

func _thaw(frozen:Dictionary) -> void:
	check(frozen.size()==2,"both flinches captured")
	if frozen.size()!=2: return
	var released:={}
	for frame in ceili(Game.ICE_TIME/DT)+21:
		for id in [1,2]:
			var f:Game.Fighter=w.game.players[id]
			var sample:=_ice_pose(w.avatars[id])
			if f.frozen>0.:
				check(sample==frozen[id],"same pose after handoff until thaw")
				continue
			if not released.has(id):
				released[id]=frame
				check(sample==frozen[id],"no initial thaw pop")
				check(not Game.hard_controlled(f),"animation does not extend control lock")
			match frame-released[id]:
				6:
					check(sample[1]>.02 and sample[1]<frozen[id][1]-.02,"hurt expression easing off")
					for part in range(2,7):
						check(sample[part]!=frozen[id][part],"head and all limbs recovering")
				16:
					check(sample[1]<.01 and sample!=frozen[id],"fully thawed")
		if released.size()==2 and frame-maxi(released[1],released[2])>=16: return
		w._physics_process(DT)
		w._process(DT)
	check(false,"both ice timers expire naturally")

func _lean(actor,hit:Game.Contact) -> void:
	var radial:=Game.flat(hit.at-hit.source).normalized()
	var force:Vector3=-radial if skin==5 else radial
	var head:Vector3=actor._head.global_position
	var feet:Vector3=(actor._shoes[0].global_position+actor._shoes[1].global_position)*.5
	var hands:Vector3=(actor._fists[0].global_position+actor._fists[1].global_position)*.5
	check((head-feet).dot(force)>.1,"head leads the feet in the direction of force")
	check((hands-head).dot(force)*(-1. if skin==0 else 1.)>.1,"arms trail the wave but reach into the pull")

func _exercise() -> void:
	_cast()
	var shot:Game.Sweep=w.game.sweep
	check(shot!=null and shot.hits.size()==2 and w.finale>0.,"real cast confirmed on both rivals")
	if shot==null or shot.hits.size()!=2: return
	# Emulate a later live snapshot. Neither the moved caster nor this
	# moved victim may become the origin of the on-screen contact.
	w.game.players[0].p+=Vector3.BACK*1.9
	w.game.players[2].p+=Vector3.LEFT*1.1
	var fixed:=_physics()
	var cut=w.sweep_cut
	w._process(DT)
	check(cut.age>=0. and cut.count==2,"begin the confirmed sweep")
	if cut.age<0. or cut.count!=2: return
	for hit in cut.hits:
		check(cut.actors[hit.id].position.is_equal_approx(hit.at),"original contact position")
	var first:float=cut.contact_time(0)
	var second:float=cut.contact_time(1)
	var simultaneous:=skin not in [1,4]
	check(first<=.63001 and cut.hit_time(0)<cut.hit_time(1),"first contact precedes the second close-up")
	if simultaneous:
		check(is_equal_approx(first,second),"one contact time for the entire wave")
	else:
		check(first<second and cut.hits[0].id==2 and cut.hits[1].id==1,"follow real contact order")
	if skin==4:
		check(is_equal_approx(cut.hits[1].time,.8),"late entrant took the third pulse")
	var middle:=false
	var wide:=false
	var inspected:=false
	var frozen:={}
	var previous:=[-INF,-INF]
	for frame in 240:
		if cut.age<0.: break
		check(_physics()==fixed,"no damage, timer or movement added by replay")
		if not wide and cut.age>=Cut.APPROACH-.0001:
			wide=true
			for id in 3:
				var body=cut.actors[id]
				check(body.is_visible_in_tree() and w.camera.is_position_in_frustum(body._head.global_position),
					"caster and both rivals framed when the camera reaches the wide shot")
		if skin!=1:
			check(cut.actors[0].position.is_equal_approx(shot.origin),"original cast position")
		for i in 2:
			var hit:Game.Contact=cut.hits[i]
			var actor=cut.actors[hit.id]
			var elapsed:float=cut.reaction_age(i)
			check(elapsed>=previous[i],"reaction never restarts at camera focus")
			previous[i]=elapsed
			if cut.age<cut.contact_time(i)-.0001:
				check(elapsed<0. and actor.position.is_equal_approx(hit.at),"waiting at recorded impact site")
				check(not cut.ices[hit.id].visible,"no ice before contact")
			elif cut.age>cut.contact_time(i)+.0001:
				check(elapsed>=0.,"reaction active after actual contact")
				if skin==3:
					check(cut.ices[hit.id].visible,"both shells start on the impact frame")
					if not frozen.has(hit.id): frozen[hit.id]=_ice_pose(actor)
					check(frozen[hit.id]==_ice_pose(actor),"frozen head, hands and feet remain locked")
				if skin in [0,5] and absf(cut.age-cut.hit_time(i)-.08)<=DT*.5:
					_lean(actor,hit)
		if simultaneous and cut.age>first:
			check(is_equal_approx(previous[0],previous[1]),"shared slow-motion clock")
		if not simultaneous and first<cut.age and cut.age<second:
			middle=true
			check(previous[0]>=0. and previous[1]<0.,"later victim still untouched")
		if not inspected and cut.age>=first+.20:
			inspected=true
			if skin in [0,2,5]:
				check(cut.age<cut.hit_time(0),"both bodies move before the first close-up")
				var travel:={}
				for hit in cut.hits:
					var delta:Vector3=cut.actors[hit.id].position-hit.at
					var radial:=Game.flat(hit.at-shot.origin).normalized()
					travel[hit.id]=delta.dot(radial)*(-1. if skin==5 else 1.)
					check(travel[hit.id]>.001,"both bodies move in the skill direction")
				if skin==0:
					check(travel[2]>travel[1],"higher percentage flies farther at the same time")
		w._physics_process(DT)
		w._process(DT)
	check(inspected and (simultaneous or middle),"both reaction phases sampled")
	check(wide,"wide shot reached")
	check(cut.age<0. and _physics()==fixed,"release the camera without a second hit")
	if skin==3: _thaw(frozen)

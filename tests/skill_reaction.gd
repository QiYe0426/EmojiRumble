extends SceneTree
## Sample world-space reactions at full weight and through freeze, hitstop and thaw.
const Face=preload("res://fighter_view.gd")
const Contact=preload("res://tests/glove_surface.gd")
const DT:=1./60.
var actor:=Face.new()
var checks:=0
var errors:=0

func _initialize() -> void:
	_run.call_deferred()

func check(ok:bool,label:String) -> void:
	checks+=1
	if not ok:
		errors+=1
		if errors<=12: printerr("FAIL ",label)

func _sample(look:Vector3,stop:=false,frozen:=false) -> void:
	actor.animate_pose(DT,look,3.,false,0.,1,0.,.78,0.,2.35,false,0.,false,0.,DT,
		0.,Vector3.ZERO,-1.,Vector3.ZERO,false,false,0.,0.,stop,frozen)

func _pose(a:Face=actor) -> Array:
	return [a._rig.transform,a._head.transform,a._fists[0].transform,a._fists[1].transform,
		a._shoes[0].transform,a._shoes[1].transform,a._paints[0].get_shader_parameter("squint"),
		a._paints[0].get_shader_parameter("flash")]

func _directional(look:Vector3,ray:Vector3) -> void:
	for skin in [0,5]:
		for t:float in [0.,.06,.18,.46,.81]:
			_sample(look)
			var foot:=actor.global_transform
			var orientation:=actor._rig.transform
			actor.react_to_skill(skin,ray,1.,t)
			var head:=actor._head
			var arms:Vector3=(actor._fists[0].global_position+actor._fists[1].global_position)*.5
			var shoes:Vector3=(actor._shoes[0].global_position+actor._shoes[1].global_position)*.5
			check((head.global_position-shoes).dot(ray)>.41,"upper body follows the force through the entire reaction")
			check(head.global_basis.y.normalized().dot(ray)>.36,"tilt uses the force in world space")
			var leading:=(arms-head.global_position).dot(ray)
			check(leading>.49 if skin==5 else leading<-.38,"reaching inward versus flung outward")
			check(foot==actor.global_transform and orientation==actor._rig.transform,"physical origin and aim unchanged")

func _ice() -> void:
	_sample(Vector3.LEFT,true,true)
	actor.react_to_skill(3,Vector3.RIGHT,1.,0.)
	var held:=_pose()
	var head:=actor._head.global_position
	var start:=actor.global_position
	var time:=actor._phase
	check(held[6]>.36,"hurt expression captured")
	var live:=Face.new()
	root.add_child(live)
	live.setup(2)
	live.position=Vector3(6.,.8,4.)
	live.animate_pose(DT,Vector3.FORWARD,8.,false,.42,1,0.,0.,1.)
	var location:=live.global_transform
	live.adopt_frozen_pose(actor)
	check(live.global_transform==location and not live._halo.visible,"ice transfer preserves live position and hides old charge")
	live.animate_pose(DT,Vector3.FORWARD,0.,false,0.,1,0.,.3,0.,2.35,false,0.,false,0.,DT,
		0.,Vector3.FORWARD,-1.,Vector3.ZERO,false,false,0.,0.,true,true)
	live.react_to_skill(3,Vector3.FORWARD,1.,.2)
	var display:=actor
	actor=live
	check(held==_pose(),"local pose matches the final replay image")
	actor.animate_pose(DT,Vector3.FORWARD,0.,false,0.,1,0.,0.,0.)
	check(held==_pose(),"first thaw sample matches the actual transferred frame")
	actor.animate_pose(DT,Vector3.FORWARD,0.,false,0.,1,0.,0.,0.)
	check(held!=_pose(),"live pose thaws independently")
	actor.free()
	actor=display
	for frame in 180:
		actor.position+=Vector3(.012,.023,-.04)
		_sample(Vector3.BACK,frame<4,true)
		actor.react_to_skill(3,Vector3.BACK,1.,frame*DT)
		check(held==_pose() and time==actor._phase,"frame remains identical in ice")
		check((actor._head.global_position-head).is_equal_approx(actor.global_position-start),"rig follows carried or thrown block")
	actor.animate_pose(DT,Vector3.RIGHT,0.,false,0.,1,0.,0.,0.)
	check(_pose()==held and actor._phase>time,"thaw keeps contact frame while sampling resumes")
	_sample(Vector3.LEFT,false,true)
	actor.react_to_skill(3,Vector3.RIGHT,1.,0.)
	var previous:=_pose()
	actor.reset_reaction()
	_sample(Vector3.BACK,false,true)
	actor.react_to_skill(3,Vector3.FORWARD,1.,0.)
	check(_pose()!=previous,"consecutive replays start from fresh ice frames")
	actor.reset_reaction()

func _thaw(hz:int,power:float) -> void:
	var dt:=1./hz
	var live:=Face.new()
	var base:=Face.new()
	for a in [live,base]:
		root.add_child(a)
		a.setup(1)
		a.animate_pose(0.,Vector3.LEFT,0.,false,0.,1,0.,.78,power,2.35,false,0.,false,0.,0.,
			0.,Vector3.RIGHT,-1.,Vector3.ZERO,false,false,0.,0.,true,true)
		a.react_to_skill(3,Vector3.RIGHT,1.,0.)
	# Ensure the transition captures the actual frame, not a new pose based
	# on guessed facing or the usual hardcoded frost silhouette.
	live._fists[1].position+=Vector3(.023,.04,-.02)
	var ice:=_pose(live)
	base.reset_reaction()
	var prior:float=ice[6]
	var half:=false
	for frame in ceili(.29*hz):
		var t:=frame*dt
		for a in [live,base]:
			a.position=Vector3.RIGHT*t*4.
			a.animate_pose(dt,Vector3.BACK,4.,false,0.,1,0.,0.,power)
		var sample:=_pose(live)
		var target:=_pose(base)
		if frame==0: check(sample==ice,"start at frozen pose")
		if power>0.:
			check(live._halo.visible and live._halo.position.is_equal_approx(live._fists[0].position),"charge tracks thawing glove")
		check(sample[6]<=prior+.0001,"eyes steadily reopen")
		prior=sample[6]
		if not half and t>=.095:
			half=true
			for i in range(6):
				check(not sample[i].is_equal_approx(ice[i]) and not sample[i].is_equal_approx(target[i]),"body part in transition "+str(i))
			check(sample[6]>.05 and sample[6]<ice[6]-.05,"eyes half open during thaw")
			check(sample[7]>0. and sample[7]<ice[7],"flash fades with expression")
		if t>=.25: check(sample==target,"settle at current moving pose")
		check(live.position==base.position and live._phase==base._phase,"no motion or time lock")
	live.free()
	base.free()

func _interrupt() -> void:
	_sample(Vector3.FORWARD,true,true)
	actor.react_to_skill(3,Vector3.RIGHT,1.,0.)
	actor.animate_pose(DT,Vector3.LEFT,0.,false,0.,1,0.,0.,1.)
	actor.animate_pose(DT,Vector3.LEFT,0.,false,1.,1,0.,0.,0.,3.8)
	check(actor._rig.basis.z.is_equal_approx(Vector3.LEFT) and actor._fists[1].position.z>2.,"a punch immediately takes priority")
	_sample(Vector3.FORWARD,false,true)
	actor.react_to_skill(3,Vector3.LEFT,1.,0.)
	actor.animate_pose(DT,Vector3.LEFT,0.,false,0.,1,0.,0.,0.)
	_sample(Vector3.RIGHT,true)
	actor.react_to_skill(0,Vector3.LEFT,1.,0.)
	check(actor._rig.basis.z.is_equal_approx(Vector3.RIGHT) and actor._head.global_basis.y.x<-.25,"a new blow supersedes thaw")
	_sample(Vector3.LEFT,false,true)
	actor.react_to_skill(3,Vector3.RIGHT,1.,0.)
	actor.animate_pose(DT,Vector3.BACK,0.,false,0.,1,0.,0.,0.)
	_sample(Vector3.BACK,false,true)
	actor.react_to_skill(3,Vector3.FORWARD,1.,0.)
	var second:=_pose()
	for i in 5: _sample(Vector3.LEFT,false,true)
	check(_pose()==second and actor._rig.basis.z.is_equal_approx(Vector3.BACK),"second freeze replaces first thaw")
	actor.reset_reaction()

func _charge() -> void:
	for id in [0,1,2,3,5]:
		for hand in [-1,1]:
			var a:=Face.new()
			root.add_child(a)
			a.setup(0)
			a.animate_pose(0.,Vector3.FORWARD,0.,false,0.,hand,0.,.6,1.,2.35,false,0.,false,0.,DT,
				0.,Vector3.BACK,-1.,Vector3.ZERO,false,false,0.,0.,true,id==3)
			var loaded:=a._fists[1 if hand<0 else 0]
			var radius:=loaded.scale.x
			a.react_to_skill(id,Vector3.BACK,1.,.06)
			check(a._halo.visible and a._halo.position==loaded.position,"hit keeps aura attached to the loaded arm")
			if id!=3:
				check(loaded.scale.x>=radius-.0001,"loaded glove retains its size through hit")
			else:
				var live:=Face.new()
				root.add_child(live)
				live.setup(0)
				live.adopt_frozen_pose(a)
				check(live._halo.visible and live._halo.transform==a._halo.transform,"frozen handoff retains charge")
				live.free()
			a.free()
	var charging:=Face.new()
	root.add_child(charging)
	charging.setup(0)
	var locked:Array
	for i in 11:
		charging.animate_pose(0.,Vector3.LEFT,0.,false,0.,1,0.,0.,i*.1,2.35,false,0.,false,0.,DT,
			0.,Vector3.RIGHT,-1.,Vector3.ZERO,false,false,0.,0.,false,true)
		charging.react_to_skill(3,Vector3.RIGHT,1.,0.)
		if i==0:
			locked=_pose(charging)
		else:
			var ink:Vector2=charging._halo_paint.get_shader_parameter("charge") if charging._halo.visible else Vector2.ZERO
			check(_pose(charging)==locked and is_equal_approx(ink.x,i*.1),"charge builds inside the ice without moving the rig")
	charging.free()

func _thaw_silhouette() -> void:
	var a:=Face.new()
	root.add_child(a)
	for skin in 6:
		a.setup(skin)
		for i in 8:
			var force:=Vector3.BACK.rotated(Vector3.UP,TAU*i/8.)
			a.animate_pose(0.,Vector3.FORWARD,0.,false,0.,1,0.,.78,1.,2.35,false,0.,false,0.,0.,
				0.,force,-1.,Vector3.ZERO,false,false,0.,0.,true,true)
			a.react_to_skill(3,force,1.,0.)
			for frame in 14:
				var from:=[a._fists[0].position,a._fists[1].position]
				a.animate_pose(DT,Vector3.FORWARD,0.,false,0.,1,0.,0.,1.)
				for j in 2:
					var glove:=a._fists[j]
					var shoe:=a._shoes[j]
					check(glove.position.distance_to(from[j])<.5,"no hand jump across the face during thaw")
					check(Contact._gap(glove.transform,a._head.transform)>-.0003,"recovery hand clears the cheek")
					check(shoe.position.y>=(shoe.basis.transposed()*Vector3.UP).length()-.01,"shoe clears the ground")
	a.free()

func _run() -> void:
	root.add_child(actor)
	actor.setup(2)
	for look:Vector3 in [Vector3.RIGHT,Vector3.BACK,Vector3.FORWARD,Vector3.LEFT]:
		for i in 8:
			_directional(look,Vector3.BACK.rotated(Vector3.UP,TAU*i/8.))
	_ice()
	for hz in [30,60,144]:
		for power:float in [0.,1.]: _thaw(hz,power)
	_interrupt()
	_charge()
	_thaw_silhouette()
	for skill in [0,2,3,5]:
		_sample(Vector3.FORWARD)
		actor.react_to_skill(skill,Vector3.BACK,1.,.07,false,Vector3(0.,5.,4.))
		var light:=_pose()
		_sample(Vector3.FORWARD)
		actor.react_to_skill(skill,Vector3.BACK,1.,.07,false,Vector3(0.,16.,45.))
		var heavy:=_pose()
		if skill==3:
			check(light[1]==heavy[1] and light[2]==heavy[2],"ice pose does not depend on the block's velocity")
		else:
			check(light[1].basis.y.normalized().angle_to(heavy[1].basis.y.normalized())>.12,"launch velocity changes lean or spin")
			check(light[2].origin.distance_to(heavy[2].origin)>.15,"hands react to measured impulse")
	var samples:=[]
	for skin in 6:
		_sample(Vector3.FORWARD)
		var before:=_pose()
		actor.react_to_skill(skin,Vector3.BACK,1.,.1,true)
		check(_pose()==before,"armor preserves cast pose")
		actor.react_to_skill(skin,Vector3.BACK,0.,.1)
		check(_pose()==before,"zero weight keeps the underlying pose")
		_sample(Vector3.FORWARD,true)
		actor.react_to_skill(skin,Vector3.BACK,1.,.1)
		var frozen:=_pose()
		check(not samples.has(frozen[1]),"each skill has a distinct silhouette")
		samples.append(frozen[1])
		for i in 8:
			_sample(Vector3.RIGHT,true)
			actor.react_to_skill(skin,Vector3.LEFT,1.,.15+i*DT)
			check(frozen==_pose(),"held hitstop never compounds")
		for axis:Vector3 in [Vector3.ZERO,Vector3.UP,Vector3.DOWN,Vector3.RIGHT]:
			for strength:float in [.01,.33,.62,1.]:
				_sample(Vector3.LEFT)
				actor.react_to_skill(skin,axis,strength,.12)
				for part in [actor._head]+actor._fists+actor._shoes:
					check(part.transform.is_finite() and part.basis.determinant()>.0001,"valid non-flipped body parts")
					if part!=actor._head:
						check(Contact._gap(part.transform,actor._head.transform)>=-.0003,"limb clears face through release")
	actor.free()
	print("Skill reactions: ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)

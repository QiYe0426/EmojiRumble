extends SceneTree
## Six hero skills. With --fixed-fps 60 and --write-movie <file.avi>
## the recording stops automatically after the last return to play. An
## optional directory after -- receives the key frames of each exchange.
const Game=preload("res://match.gd")
const Cover=preload("res://cover.gd")
const SweepCut=preload("res://sweep_cut.gd")
const PRESS:=33
const ICE_HOLD:=roundi(Game.ICE_CHARGE_FULL*60.)+1
const RECOVERY:=64
const THAW:=roundi(Game.ICE_TIME*60.)
const THAW_WAIT:=THAW+55
# Player first, opponents in roster order. All x/z points use actual
# terrain heights, except the bridge deck and the top of the western fort.
const SCENES:=[
	{label="laugh", skins=[0,1,2,3,4,5], yaw=.08, pitch=.48, arm=9.3,
		points=[Vector2(0.,.65),Vector2(.12,-1.96),Vector2(2.92,-.53),
			Vector2(2.,2.17),Vector2(-1.65,2.61),Vector2(-3.1,-.03)]},
	{label="ice", skins=[3,2,5], yaw=-.037, pitch=.21, arm=6.35, floor=3.35,
		points=[Vector2(14.,4.95),Vector2(13.4,-2.35),Vector2(15.2,-4.72)]},
	{label="rocket", skins=[2,1,4,0], yaw=-1.64, pitch=.49, arm=7.,
		points=[Vector2(-4.65,-1.9),Vector2(-8.11,-4.32),Vector2(-6.86,-2.12),Vector2(-7.75,.05)]},
	{label="heart", skins=[5,0,3,1], yaw=.47, pitch=.55, arm=7.25,
		points=[Vector2(-11.5,11.9),Vector2(-11.67,8.3),Vector2(-9.69,9.07),Vector2(-7.86,10.21)]},
	{label="poison", skins=[4,3,5,2], yaw=-.12, pitch=.85, arm=8.1, floor=4.25,
		points=[Vector2(-14.1,-2.22),Vector2(-16.2,-3.6),Vector2(-13.65,-5.15),Vector2(-12.06,-.65)]},
	{label="devil", skins=[1,5,0], yaw=3.058, pitch=.25, arm=7.4,
		points=[Vector2(.4,-7.92),Vector2(1.43,-3.8),Vector2(-.76,-2.64)]},
]
const DAMAGE:=[22,23,35,16,7,14]
const START_PERCENT:=[0,0,52,88,124,168]
var world
var folder:=""
var frame:=-1
var stamp:=-1
var shot:=0
var beat:=-1
var contact:=-1
var resumed:=-1
var witnessed:=0
var frozen_clock:=0.
var last_replay:Transform3D
var prior_camera:Transform3D
var prior_fov:=0.
var peak:=Vector3.ZERO
var last_bodies:={}
var position_at_resume:=Vector3.ZERO
var captures:={}
var failures:=0
var checks:=0

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if DisplayServer.get_name()!="headless" and not args.is_empty():
		folder=args[0]
		DirAccess.make_dir_recursive_absolute(folder)
	world=load("res://main.tscn").instantiate()
	root.add_child.call_deferred(world)

func _check(ok:bool,label:String) -> void:
	checks+=1
	if not ok:
		failures+=1
		if failures<16:
			printerr("FAIL ",SCENES[shot].label," frame ",beat," ",label)

func _take(label:String) -> void:
	if captures.has(label):
		return
	captures[label]=beat
	if folder.is_empty():
		return
	var path:=folder.path_join(SCENES[shot].label+"_"+label+".png")
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(path)==OK,"capture "+label)

func _key(code:Key, pressed:bool) -> void:
	var event:=InputEventKey.new()
	event.keycode=code
	event.physical_keycode=code
	event.pressed=pressed
	root.push_input(event,true)

func _stage() -> void:
	contact=-1
	resumed=-1
	witnessed=0
	captures.clear()
	peak=Vector3.ZERO
	var stage:Dictionary=SCENES[shot]
	world.nickname="海岛高手"
	world.player_count=stage.skins.size()
	world.me=stage.skins[0]
	world.activate("select")
	world.activate("start")
	world.game.countdown=0.
	world.game.clock=94.
	world.yaw=stage.yaw
	world.pitch=stage.pitch
	world.arm=stage.arm
	world._reset_orbit=true
	for f:Game.Fighter in world.game.players:
		if not f.active:
			continue
		world.game.set_skin(f.id,stage.skins[f.id])
		if stage.skins[0]==0:
			f.hp=START_PERCENT[f.id]
		f.next_think=99.
		f.shield=0.
		f.v=Vector3.ZERO
		f.grounded=true
		var xz:Vector2=stage.points[f.id]
		f.p=Vector3(xz.x,0.,xz.y)
		f.p.y=Cover.floor_at(f.p,stage.get("floor",Game.level(f.p))+.05)
		f.previous_p=f.p
		f.aim=world.view_forward() if f.id==0 else Game.flat(world.game.players[0].p-f.p).normalized()
		f.facing=f.aim
		world.avatars[f.id].position=f.p
		_check(not Cover.occupied(f.p),"valid starting point "+str(f.id))
	world._apply_fighters()
	for item in world.game.drops:
		item.delay=99.

func _process(_dt:float) -> bool:
	if not world.is_node_ready() or stamp==Engine.get_physics_frames():
		return false
	stamp=Engine.get_physics_frames()
	frame+=1
	beat+=1
	if frame==0:
		world.audio.muted=true
		_check(world._automated and AudioServer.is_bus_mute(0),"silent automated replay")
	if beat==0:
		_stage()
	if world.game.players[0].skin==3:
		# In the bridge shot the front opponent is already holding a
		# heavy punch when the ice lands. Let the thaw finish, then fire.
		var rival:Game.Fighter=world.game.players[1]
		if beat==25:
			rival.human=true
			world.game.control(1,Vector3.ZERO,Game.DOWN,rival.facing)
		if resumed>=0 and beat-resumed==THAW+21:
			_check(rival.charging and rival.power>.99,"charge retained after thaw")
			world.game.control(1,Vector3.ZERO,Game.UP,rival.facing)
	if world.game.players[0].skin==1 and beat==PRESS-8:
		_key(KEY_R,true)
		_key(KEY_R,false)
	if beat==PRESS or beat==PRESS+(ICE_HOLD if world.game.players[0].skin==3 else 2):
		_key(KEY_R,beat==PRESS)
	if resumed>=0:
		var move:=KEY_S if world.game.players[0].skin==1 else KEY_W
		match beat-resumed:
			6: _key(move,true)
			34: _key(move,false)
		var delay:=THAW_WAIT if world.game.players[0].skin==3 else 0
		if beat-resumed==38+delay: _key(KEY_J,true)
		if beat-resumed==40+delay: _key(KEY_J,false)
	_observe.call_deferred()
	return false

func _check_cast(a:Game.Fighter,opponents:int) -> void:
	contact=beat
	frozen_clock=world.game.clock
	_check(a.cast_hits==opponents and world.report_hits==opponents,"all enemies hit")
	_check(world.finale_owner==0 and not a.cast_pending,"caster owns sweep")
	_check(world.sweep_cut.caster==0 and world.sweep_cut.skin==a.skin and world.sweep_cut.count==opponents,
		"replay matches actual cast")
	var record:Game.Sweep=world.game.sweep
	_check(record!=null and record.hits.size()==opponents,"complete combat record")
	if record:
		var positions:Array=SCENES[shot].points
		_check(Vector2(record.origin.x,record.origin.z).distance_to(positions[0])<.05,"actual cast origin")
		var seen:={}
		for hit:Game.Contact in record.hits:
			_check(hit.id in range(1,opponents+1) and not seen.has(hit.id),"unique opponent in replay")
			if hit.id<1 or hit.id>opponents:
				continue
			seen[hit.id]=true
			_check(Vector2(hit.at.x,hit.at.z).distance_to(positions[hit.id])<.1,"actual impact site "+str(hit.id))
			if a.skin==1:
				_check(hit.core and hit.time>0.,"dash core impact")
	for i in range(1,opponents+1):
		var rival:Game.Fighter=world.game.players[i]
		var initial:int=START_PERCENT[i] if a.skin==0 else 0
		_check(rival.hp==initial+DAMAGE[a.skin] and rival.dead<=0,"nonlethal skill damage to "+str(i))
		if a.skin==3:
			_check(rival.frozen>Game.ICE_TIME-.2,"both opponents frozen")

func _check_view() -> void:
	# Project the largest radius of each deformed head. Clear sightlines
	# through terrain alone would still allow two fighters to overlap.
	var eye:Camera3D=world.camera
	var centers:Array[Vector2]=[]
	var radii:Array[float]=[]
	for i in world.game.player_count:
		var head:MeshInstance3D=world.avatars[i]._head
		var p:=head.global_position
		var size:=head.global_basis.get_scale().abs()
		var center:=eye.unproject_position(p)
		var radius:=center.distance_to(eye.unproject_position(p+eye.global_basis.x*size[size.max_axis_index()]))
		_check(eye.is_position_in_frustum(p),"fighter in frame "+str(i))
		_check(not Cover.blocked(eye.global_position,p),"clear camera path "+str(i))
		for j in i:
			_check(centers[j].distance_to(center)>radii[j]+radius,"separate faces %d and %d"%[j,i])
		centers.append(center)
		radii.append(radius)

func _slow_motion(cut:SweepCut,opponents:int) -> void:
	_check(world.finale>0. and is_equal_approx(world.game.clock,frozen_clock),"clock held during sweep")
	var first:=SweepCut.hit_time(0)
	var last:=SweepCut.hit_time(opponents-1)
	# The opening shows the group, then each close-up observes the same
	# advancing clock. A camera cut must not start another contact.
	if cut.age<SweepCut.APPROACH+.14 and cut.skin in [0,2,3,5]:
		for i in cut.count:
			_check(cut.reaction_age(i)>=0.,"whole group reacts during opening")
			if cut.age<SweepCut.APPROACH: continue
			var head:=cut.actors[cut.hits[i].id]._head.global_position
			_check(world.camera.is_position_in_frustum(head),"opening shows each simultaneous hit")
			var height:float=world.camera.unproject_position(head).y/root.get_visible_rect().size.y
			_check(height>.15 and height<.76,"face clears the title and player list")
	if cut.age>=SweepCut.APPROACH+.08: _take("open")
	if cut.age>=first+.033: _take("first")
	if cut.age>=(first+last)*.5+.033: _take("middle")
	if cut.age>=last+.14: _take("late")
	if witnessed<opponents and cut.age>=SweepCut.hit_time(witnessed)+.033:
		var target:=cut.hits[witnessed].id
		var actor:=cut.actors[target]
		_check(cut.focus_id==target and actor.is_visible_in_tree(),"focus on hit "+str(witnessed))
		_check(world.camera.is_position_in_frustum(actor._head.global_position),"impact in frame "+str(witnessed))
		witnessed+=1

func _observe() -> void:
	var a:Game.Fighter=world.game.players[0]
	var opponents:int=world.game.player_count-1
	if beat==PRESS+(ICE_HOLD if a.skin==3 else roundi(Game.CAST_DELAY[a.skin]*60.))-3:
		_check(a.skin==SCENES[shot].skins[0] and a.cast_pending,"real skill windup")
		_check(world.telegraph.visible and world.telegraph.mesh.get_surface_count()>0,"visible warning")
		_check(world.finale<=0.,"no early sweep")
		_check_view()
		_take("windup")
	var age:float=world.sweep_cut.age
	if age>=0. or (contact>=0 and resumed<0):
		var cam:Camera3D=world.camera
		var step:=Vector3(cam.position.distance_to(prior_camera.origin),
			rad_to_deg(cam.basis.get_rotation_quaternion().angle_to(prior_camera.basis.get_rotation_quaternion())),
			absf(cam.fov-prior_fov))
		peak=peak.max(step)
		if contact<0:
			_check(step.length()<.2,"start at the actual gameplay view "+str(step))
		_check(step.x<1.12 and step.y<6.5 and step.z<1.25,"continuous camera travel, rotation, zoom "+str(step))
	prior_camera=world.camera.transform
	prior_fov=world.camera.fov
	if age>=0.:
		if contact<0:
			_check_cast(a,opponents)
		_slow_motion(world.sweep_cut,opponents)
		last_replay=world.camera.transform
		for hit in world.sweep_cut.hits:
			last_bodies[hit.id]=world.sweep_cut.actors[hit.id].position
	elif contact>=0 and resumed<0:
		if a.skin in [0,2,3,5]:
			for i in range(1,opponents+1):
				_check(world.avatars[i].position.distance_to(last_bodies[i])<.18,"continue the motion without rewinding "+str(i))
		_check(last_replay.basis.z.angle_to(world.camera.basis.z)<deg_to_rad(1.5),"return without a pitch jump")
		_check(last_replay.origin.distance_to(world.camera.position)<.4,"return without a camera jump")
		resumed=beat
		position_at_resume=a.p
		_check(witnessed==opponents,"every contact replayed")
		_check(absf((resumed-contact)/60.-SweepCut.duration_for(opponents))<.035,"full replay length")
		_check(world.finale>0.,"announcement continues after the slow motion")
	if resumed>=0:
		match beat-resumed:
			15:
				_check(world.finale>0. and world.game.clock<frozen_clock,"clock resumes during announcement")
				if a.skin==3:
					_check(world.game.players[1].frozen>0. and world.game.players[2].frozen>0.,"ice survives the replay")
				_take("resume")
			THAW-12,THAW+9:
				if a.skin==3:
					_check(world.game.players[1].power>.99,"full power through the frozen pose and thaw")
					for id in [1,2]:
						_check(world.avatars[id]._ice_frame==(beat-resumed<THAW),"keep the flinch until natural thaw")
			THAW+25:
				if a.skin==3:
					_check(world.game.players[1].punch_pending and world.game.players[1].strike_kind==1,"charged counter after thaw")
			THAW+48:
				if a.skin==3: _check(a.hp>0,"released heavy counter connects")
		var delay:=THAW_WAIT if a.skin==3 else 0
		if beat-resumed==42+delay:
			_check(a.punch_pending,"follow-up jab responds")
		if beat-resumed==RECOVERY+delay:
			_check(world.finale<=0. and a.p.distance_to(position_at_resume)>.5,"movement restored")
			_finish_shot()
	elif (beat>100+(ICE_HOLD if a.skin==3 else 0) and contact<0) or beat>600+(ICE_HOLD+THAW if a.skin==3 else 0):
		_check(false,"sweep missing or did not finish")
		_finish_shot()

func _finish_shot() -> void:
	_check(world.page=="game" and world.game.winner<0,"round continues")
	for f:Game.Fighter in world.game.players:
		if f.active:
			_check(f.dead<=0. and f.score==0,"no knockout")
	_check(captures.size()==6,"all key frames observed")
	print(SCENES[shot].label," hit=",contact," resume=",resumed," peak (m, deg, fov)=",peak," images=",captures)
	if shot==SCENES.size()-1:
		print("Sweep showcase: ",frame+1," frames, ",checks," checks, ",failures," failures")
		quit(1 if failures else 0)
	else:
		shot+=1
		beat=-1

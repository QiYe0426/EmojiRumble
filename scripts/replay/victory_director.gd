extends RefCounted
## Replay the credited impact, with identical world-space samples on every seat.
## The match remains frozen at the later, scoring frame.
const Game=preload("res://scripts/sim/match.gd")
const Face=preload("res://scripts/fighter/fighter_view.gd")
const PoseInput=preload("res://scripts/fighter/pose_input.gd")
const Id=Game.HeroRegistry.Id
const DURATION:=3.25
var elapsed:=0.
var winner:=-1
var rival:=-1
var anchor:=Vector3.ZERO
var front:=Vector3.BACK
var track:=PackedVector3Array()
var trailing:=false
var previous:Transform3D
var initial_fov:=0.
var _stage_distance:=6.2

func reset() -> void:
	winner=-1
	rival=-1
	elapsed=0.
	track.clear()
	trailing=false

func _floor(p:Vector3) -> float:
	return Game.level(p) if Game.Cover.on_island(p) else Game.Terrain.SEA_LEVEL

func _framing(other:Vector3,close:float) -> Vector3:
	# The lower third belongs to the title and controls. Measure the reach
	# both horizontally and vertically, including for a mid-air finisher.
	var delta:=(other-anchor)*(1.-close)
	var span:=Game.flat(delta).length()
	# Move in for the raised fists only after the props have retreated.
	var portrait:=lerpf(_stage_distance,5.5,smoothstep(2.46,3.20,elapsed))
	var depth:=maxf(portrait,maxf((span*.53+1.25)/.51,(absf(delta.y)*.5+1.17)/.30))
	return Vector3(depth,depth*.158,.89+delta.y*.5-minf(.22,absf(delta.y)*.13))

func _choose_side(direction:Vector3,other:Vector3) -> Vector3:
	# Move the camera, never a fighter. Prefer a clean broadside, then look
	# from across the lane or diagonally along it to avoid a bank or cliff.
	var best:=direction
	var cost:=INF
	var frame:=_framing(other,0.)
	var mid:=anchor+Game.flat(other-anchor)*.5+Vector3.UP*(frame.z-frame.y)
	for turn:float in [0.,PI,.36,-.36,PI+.36,PI-.36,.72,-.72,PI+.72,PI-.72]:
		var view:=direction.rotated(Vector3.UP,turn)
		var eye:=mid+view*frame.x
		var score:=1.-absf(view.dot(direction))+.35*maxf(.0,view.dot(Game.flat(other-anchor).normalized()))
		eye.y=maxf(eye.y,_floor(eye)+.24)
		score+=maxf(0.,eye.y-mid.y)*2.
		for point in [anchor,other]:
			var at:Vector3=point+Vector3.UP*.83
			for i in range(1,14):
				var ray:=eye.lerp(at,i/14.)
				score+=maxf(0.,_floor(ray)+.16-ray.y)*4.
			for box:AABB in Game.Cover.Forts.BLOCKS:
				if box.grow(.37).intersects_segment(eye,at)!=null: score+=.22
		if score<cost:
			cost=score
			best=view
	return best

func _sample(progress:float) -> Vector3:
	var sample:=clampf(progress,.0,1.)*(track.size()-1)
	var i:=floori(sample)
	return track[i].lerp(track[mini(i+1,track.size()-1)],sample-i)

func _begin(w) -> void:
	previous=w.camera.transform
	initial_fov=w.camera.fov
	winner=w.game.winner
	rival=w.game.winning_victim
	var hero:Game.Fighter=w.game.players[winner]
	match hero.skin:
		Id.ICE: _stage_distance=7.65
		Id.DEVIL,Id.CHARM: _stage_distance=7.
		_: _stage_distance=6.2
	anchor=w.game.winning_origin if rival>=0 else hero.p
	track=w.game.winning_path.duplicate()
	var other:=track[0] if rival>=0 else anchor
	var lane:=Game.flat(other-anchor)
	if lane.length_squared()<.01:
		lane=Game.flat(hero.facing)
	front=_choose_side(lane.normalized().cross(Vector3.UP) if lane.length_squared()>.01 else Vector3.BACK,other)
	w.stage.reveal_player(anchor)
	w.impact.clear_all()
	w.ink.clear_all()
	w.smoke.clear_all()
	w.hit_frame.clear_all()
	w.poison.clear_all()
	w.clear_extra_clouds()
	w.guide.visible=false
	w.telegraph.visible=false
	w.focus_ring.visible=false
	for prop in w.goodies+w.projectiles+w.held_bombs+w.hazards+w.hammers+w.exits:
		prop.visible=false
	for f in w.game.players:
		var a:Face=w.avatars[f.id]
		a.visible=f.id==winner or f.id==rival
		w.shadows[f.id].visible=f.id==winner and Game.Cover.on_island(anchor)
		w.ices[f.id].clear_all()
		if not a.visible: continue
		a.set_invulnerability(0.,0.,0.)
		a.basis=Basis.IDENTITY
		a.wall_stun=0.
		a.paralysis=0.
		a.bolt=0.
		a.set_pull(Vector3.ZERO,0.,false)

func play(w,dt:float) -> void:
	if winner<0:
		_begin(w)
	if elapsed>=DURATION:
		return
	elapsed=minf(DURATION,elapsed+dt)
	var cam:Camera3D=w.camera
	cam.h_offset=0.
	cam.v_offset=0.
	var closer:=smoothstep(1.16,2.72,elapsed)
	var orbit:=front.rotated(Vector3.UP,.16*closer)
	var t:=maxf(0.,elapsed-.62)
	# Hold the exact contact pose first. Instant finishers use the game's
	# normal elimination arc immediately. Ring-outs replay the flight first.
	var flight:=0. if track.size()<2 else 1.48
	var progress:=.25*(t/1.48)+.75*pow(t/1.48,3.)
	var age:=.035+.16*maxf(0.,t-flight)+.48*pow(maxf(0.,t-flight-.9),2.)
	var other:=anchor
	if rival>=0:
		other=_sample(progress)
		if t>=flight:
			other=w.exits[rival].path(track[-1],w.game.players[rival].ko_dir,clampf((age-.035)/.79,0.,1.))
	# Follow only the initial launch, then come in for the winner portrait.
	var framed:=anchor+(other-anchor).limit_length(maxf(5.,anchor.distance_to(track[0])+2.) if rival>=0 else 0.)
	var frame:=_framing(framed,closer)
	# The losing player can fly high above the winner. As the banner rises,
	# limit the upward pan to keep the winner's feet above the score stars.
	var stage_y:=minf(maxf(.46,frame.z-.43),.076*frame.x)
	var height:=lerpf(frame.z,stage_y,smoothstep(.31,.68,elapsed))
	var focus:=anchor+Game.flat(framed-anchor)*.5*(1.-closer)+Vector3.UP*height
	cam.position=focus+orbit*frame.x-Vector3.UP*frame.y
	cam.position.y=maxf(cam.position.y,minf(focus.y-.29,_floor(cam.position)+.23))
	# The gift travels directly down the viewing axis. Rise above it for
	# the handoff and turn the performer just enough to expose both eyes.
	var gift:=0.
	if w.game.players[winner].skin==Id.CHARM:
		gift=smoothstep(.50,1.36,elapsed)*(1.-smoothstep(1.95,2.61,elapsed))
		cam.position.y=lerpf(cam.position.y,anchor.y+2.54,gift)
		focus.y=lerpf(focus.y,anchor.y+.04,gift)
	cam.fov=44.-4.6*closer
	cam.look_at(focus,Vector3.UP)
	# Sweep down from each spectator's view to the same low-angle framing.
	var blend:=smoothstep(.0,.46,elapsed) if previous.origin.distance_to(anchor)<12. else 1.
	if blend<1.:
		cam.transform=previous.interpolate_with(cam.transform,blend)
		cam.position.y+=1.12*sin(blend*PI)
		cam.fov=lerpf(initial_fov,cam.fov,blend)
	var champ:Face=w.avatars[winner]
	var facing:Vector3=Game.flat(cam.position-anchor).normalized().rotated(Vector3.UP,.36*gift)
	champ.position=anchor
	champ.apply_pose(PoseInput.idle(dt,facing))
	# Finish the signature prop interaction before holding the victory pose.
	const CHEER := DURATION - .38
	if elapsed < CHEER:
		champ.model.seek(&"Trick", 4. * elapsed / CHEER)
	var raise:=smoothstep(CHEER,DURATION,elapsed)
	for index in 2:
		var hand:MeshInstance3D=champ.fists[index]
		var s:=float(index*2-1)
		var pump:=.11*sin(elapsed*6.+index)+(.25 if index==0 else .0)
		hand.position=hand.position.lerp(Vector3(s*.86,1.43+pump,.19),raise)
		hand.scale*=1.+.26*raise
	champ.head.rotate_z(.09*sin(4.*elapsed)*raise)
	w.ground_node(w.shadows[winner],anchor,.055)
	w.shadows[winner].scale=Vector3.ONE*clampf(.88-.15*(anchor.y-w.shadows[winner].position.y),.36,.88)
	if rival>=0:
		var losing:Face=w.avatars[rival]
		var knocked:Game.Fighter=w.game.players[rival]
		losing.basis=Basis.IDENTITY
		losing.apply_pose(PoseInput.idle(dt,front,true,.5))
		if t<flight:
			losing.position=other
			if t>0.:
				if not trailing:
					w.smoke.launch(rival,track[0]+Vector3.UP,w.game.players[winner].skin,true)
					trailing=true
				w.smoke.trace(rival,other+Vector3.UP,dt)
				losing.scale=Vector3.ONE*w.smoke.flight_scale(rival)
		else:
			w.exits[rival].draw_flight(losing,cam,track[-1],knocked.ko_dir,knocked.skin,age,true)
	for i in w.forts.BLOCKS.size():
		var box:AABB=w.forts.BLOCKS[i].grow(.46)
		var blocked:=box.intersects_segment(cam.position,anchor+Vector3.UP*.87)!=null
		if rival>=0 and closer<.8:
			blocked=blocked or box.intersects_segment(cam.position,other+Vector3.UP)!=null
		w.forts.set_obscured(i,blocked,dt,elapsed<=dt)

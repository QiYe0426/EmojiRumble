extends Node3D
## A separate set of rigs on the actual island. Only this director's
## presentation clock advances. The authoritative fighters are never posed.
const Game=preload("res://match.gd")
const Face=preload("res://fighter_view.gd")
const Ice=preload("res://ice_view.gd")
const Effects=preload("res://sweep_fx.gd")
const APPROACH:=.55
const FIRST:=APPROACH+.70
const RETURN:=1.
const LENGTH:=FIRST+RETURN
const STEP:=.50
const BANNER:=Game.SWEEP_BANNER
var age:=-1.
var caster:=-1
var count:=0
var skin:=0
var focus_id:=-1
var record:Game.Sweep
var hits:Array[Game.Contact]=[]
var actors:Array[Face]=[]
var ices:Array[Ice]=[]
var feet:Array[MeshInstance3D]=[]
var fx:=Effects.new()
var extent:=0.
var _views:=PackedVector3Array()
var _hidden:Array[Node]=[]
var _entry:Transform3D
var _entry_lens:Vector3
var _entry_age:=0.
var _entry_turn:=0.
var _previous:Transform3D
var _lens:Vector3
var _next:=0
var _contacts:=PackedFloat32Array()
var _wide_center:=Vector3.ZERO
var _wide_boom:=Vector3.ZERO
var _spin:=1.

static func duration_for(n:int) -> float:
	return LENGTH+STEP*(n-1)

static func hit_time(i:int) -> float:
	# Camera arrival only. Neither damage nor pose sampling uses this cue.
	return FIRST+STEP*i

func contact_time(i:int) -> float:
	return _contacts[i]

func _make_timeline() -> void:
	# Instant area hits share frame zero. Stretch short intervals on the
	# rift and condense idle gaps in a cloud, preserving exact ties.
	_contacts.clear()
	var previous:=0.
	var cursor:=0.
	for hit in hits:
		if hit.time>previous:
			cursor+=minf(.46,(hit.time-previous)*(4.4 if skin==1 else 1.12))
		_contacts.append(cursor)
		previous=hit.time

func reaction_age(i:int) -> float:
	# One simulation clock for every subject, independent of the lens.
	var delta:=age-contact_time(i)
	if delta<0.: return delta
	var span:float=[.072,Game.DEVIL_RUN,.072,.24,.39,.133][skin]
	return delta*span/(duration_for(count)-.28)

func _continue_motion(w,hit:Game.Contact) -> bool:
	var f:Game.Fighter=w.game.players[hit.id]
	if skin not in [0,2,5] or hit.armored or w.game.winner>=0 or f.reaction_skin!=skin:
		return false
	# A short victim hitstop can end a few ticks before the cut starts.
	# Resume anywhere on the sampled launch, never on a redirected path.
	var end:=actors[hit.id].position
	if (end-f.p).dot(f.v)<=0.:
		return false
	var nearest:=Geometry3D.get_closest_point_to_segment(f.p,hit.at,end)
	return f.p.distance_squared_to(nearest)<.16

func resume(w) -> void:
	w.impact.finish_sweep(caster)
	w._launch_handoff.clear()
	for i in count:
		var hit:=hits[i]
		var f:Game.Fighter=w.game.players[hit.id]
		if not f.active or f.dead>0. or f.reaction_skin!=skin or hit.armored: continue
		w._reaction_age[hit.id]=reaction_age(i)
		w._reaction_kind[hit.id]=skin
		w._reaction_remaining[hit.id]=f.reaction_left
		if _continue_motion(w,hit):
			var pos:=actors[hit.id].position
			var offset:=pos-hit.at
			w._launch_handoff[hit.id]={"end":pos,"axis":offset.normalized(),"kind":skin,"time":0.}
			if w.me==hit.id:
				offset=pos-w._last_follow
				w._camera_anchor+=offset
				w._last_follow+=offset
				w._pivot_y+=offset.y
		if hit.frozen and f.frozen>0.:
			w.avatars[hit.id].adopt_frozen_pose(actors[hit.id])
			w.ices[hit.id].update_ice(f.p,f.frozen,f.carried_by>=0,f.ice_flight>0,ices[hit.id]._age,f.ice_cracked)

static func advance(left:float,dt:float,n:int) -> float:
	# Leave the trailing HUD in real seconds. Encode the variable length
	# camera move in the first part of the shared replay timer.
	if left>BANNER:
		var rate:=(Game.SWEEP_DURATION-BANNER)/duration_for(n)
		var remaining:=(left-BANNER)/rate-dt
		return BANNER+minf(remaining,remaining*rate)
	return maxf(0.,left-dt)

func _ready() -> void:
	hide()
	add_child(fx)
	for i in Game.COUNT:
		var actor:=Face.new()
		actors.append(actor)
		add_child(actor)
		var ice:=Ice.new()
		ices.append(ice)
		add_child(ice)
		var shadow:=MeshInstance3D.new()
		shadow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		feet.append(shadow)
		add_child(shadow)

func stop() -> void:
	if record==null: return
	var w=get_parent()
	w.camera.transform=_previous
	w.camera.fov=_lens.x
	w.camera.h_offset=_lens.y
	w.camera.v_offset=_lens.z
	for node in _hidden:
		if is_instance_valid(node): node.show()
	_hidden.clear()
	w.impact.set_process(not w.impact._cues.is_empty())
	for ice in ices: ice.clear_all()
	fx.clear_all()
	hide()
	age=-1.
	record=null
	hits.clear()
	focus_id=-1
	caster=-1

func _order(a:Game.Contact,b:Game.Contact) -> bool:
	if a.time!=b.time: return a.time<b.time
	# Simultaneous radial hits are covered in one arc. Pan across a fan
	# and read a beam from the near end to the far end.
	var x:=a.at-record.origin
	var y:=b.at-record.origin
	if skin in [0,4]:
		var bias:=PI/hits.size()
		return fposmod(record.facing.signed_angle_to(Game.flat(x),Vector3.UP)+bias,TAU)<fposmod(record.facing.signed_angle_to(Game.flat(y),Vector3.UP)+bias,TAU)
	if skin in [2,5]:
		var side:=record.facing.cross(Vector3.UP)
		return x.dot(side)<y.dot(side)
	return x.dot(record.facing)<y.dot(record.facing)

func _start(w,shot:Game.Sweep) -> void:
	stop()
	record=shot
	caster=shot.caster
	skin=shot.skin
	hits.assign(shot.hits)
	hits.sort_custom(_order)
	count=hits.size()
	_make_timeline()
	extent=Game.special_length(shot.origin+Vector3.UP,shot.facing,skin)
	_next=0
	# Preserve what this player actually saw, including the lens kick.
	_entry=w.camera.transform
	_entry_lens=Vector3(w.camera.fov,w.camera.h_offset,w.camera.v_offset)
	# The last physics step of a dash may land well past the previous
	# render. Use the camera at the actual stop as the return destination.
	w._update_camera(0.)
	_previous=w.camera.transform
	_lens=Vector3(w.camera.fov,w.camera.h_offset,w.camera.v_offset)
	for node in w.avatars+w.shadows+w.hammers+w.held_bombs+w.ices+w.exits+w.hazards+w.projectiles+w._other_clouds.values()+[w.poison,w.impact,w.ink,w.smoke,w.hit_frame,w.guide,w.telegraph,w.focus_ring]:
		if node.visible:
			node.hide()
			_hidden.append(node)
	w.impact.set_process(false)
	for i in Game.COUNT:
		actors[i].visible=w.game.players[i].active
		feet[i].visible=false
		if actors[i].visible:
			actors[i].setup(w.game.players[i].skin)
			actors[i].reset_reaction()
			feet[i].mesh=w.shadows[i].mesh
			actors[i].set_pull(Vector3.ZERO,0.,false)
			actors[i].position=record.origin
	for hit in hits: actors[hit.id].position=hit.at
	_choose_views()
	_group_view()
	show()

func _group_view() -> void:
	# Frame the entire real group for the first beat, including a high
	# target at the far end of an ice cone. Leave room for the title.
	var bounds:=AABB(record.origin+Vector3.UP,Vector3.ZERO)
	for hit in hits: bounds=bounds.expand(hit.at+Vector3.UP)
	_wide_center=bounds.get_center()
	var best:=INF
	for j in 16:
		var view:=Vector3.BACK.rotated(Vector3.UP,TAU*j/16.)
		var axis:=(view+Vector3.UP*(.71 if count>=3 else .46)).normalized()
		var right:=Vector3.UP.cross(axis).normalized()
		var up:=axis.cross(right)
		var points:=PackedVector2Array()
		var distance:=5.5
		var turn:=Game.flat(_entry.basis.z).signed_angle_to(view,Vector3.UP)
		var pan:=view.signed_angle_to(_views[1],Vector3.UP)
		var score:=2.15*turn*turn+1.18*pan*pan+1.25*maxf(0.,-_spin*pan)
		for a in actors:
			if not a.visible: continue
			var delta:=a.position+Vector3.UP-_wide_center
			var xy:=Vector2(delta.dot(right),delta.dot(up))
			# Include the head's outward tilt. Below the centre line the
			# title occupies a second row above the player strip.
			var room:=.285 if xy.y<0. else .319
			distance=maxf(distance,delta.dot(axis)+maxf((absf(xy.x)+1.12)/.68,(absf(xy.y)+1.5)/room))
			for other in points: score+=maxf(0.,1.62-xy.distance_to(other))*1.35
			points.append(xy)
		score+=.11*distance
		if score<best:
			best=score
			_wide_boom=axis*distance
	_wide_center-=Vector3.UP*.27

func _choose_views() -> void:
	# Compare clockwise and counterclockwise routes. Each route keeps
	# turning in one direction as it passes the actual impact points.
	const STEPS:=24
	var views:=PackedVector3Array()
	for j in STEPS: views.append(Vector3.BACK.rotated(Vector3.UP,TAU*j/STEPS))
	var weights:Array[PackedFloat32Array]=[]
	for i in range(1,count+1):
		var row:=PackedFloat32Array()
		for view in views:
			var cost:=_view_cost(i,view)
			if i==1:
				cost+=.73*pow(Game.flat(_entry.basis.z).signed_angle_to(view,Vector3.UP),2.)
			if i==count:
				cost+=.66*pow(view.signed_angle_to(Game.flat(_previous.basis.z),Vector3.UP),2.)
			row.append(cost)
		weights.append(row)
	_views.resize(count+1)
	var best:=INF
	for spin:int in [1,-1]:
		var costs:=weights[0]
		var path:Array[PackedInt32Array]=[]
		for i in range(1,count):
			var choices:=PackedInt32Array()
			var row:=PackedFloat32Array()
			for j in STEPS:
				var minimum:=INF
				var prev:=0
				# Up to 75 degrees between close-ups, with the lowest
				# travel cost near a gentle 20-degree arc.
				for turn in 6:
					var k:=posmod(j-spin*turn,STEPS)
					var score:=costs[k]+.17*(turn-1.35)*(turn-1.35)
					if score<minimum:
						minimum=score
						prev=k
				row.append(weights[i][j]+minimum)
				choices.append(prev)
			costs=row
			path.append(choices)
		var choice:=0
		for j in STEPS:
			if costs[j]<costs[choice]: choice=j
		if costs[choice]>=best: continue
		best=costs[choice]
		_spin=spin
		for i in range(count,0,-1):
			_views[i]=views[choice]
			if i>1: choice=path[i-2][choice]

func _view_cost(i:int,view:Vector3) -> float:
	var id:=hits[i-1].id
	var facing:=hits[i-1].facing
	var look:=actors[id].position+Vector3.UP
	var eye:=look+view*4.3+Vector3.UP*1.43
	# Prefer a three-quarter face, and keep the beam out of the foreground.
	var face:=facing.dot(view)
	var score:=2.75*absf(.68-face)+maxf(0.,.26-face)*5.2
	if skin==3:
		# Look through the broad side of the ice, away from its bevels.
		score+=5.5*(1.-face)
	if skin==5:
		# Show the side of the extended arms rather than looking down them.
		score+=4.7*absf(view.dot(hits[i-1].dir)-.56)
	if skin in [1,2,3,5]:
		score+=.9*absf(view.dot(record.facing))
	if skin==3:
		var beam:=look-record.origin-Vector3.UP
		score+=maxf(0.,-view.dot(beam.slide(record.facing)))*3.
	for actor in actors:
		if not actor.visible or actor==actors[id]: continue
		var p:=actor.position+Vector3.UP
		if (p-look).dot(view)<.08: continue
		var ray:=Geometry3D.get_closest_point_to_segment(p,look,eye)
		score+=4.*maxf(0.,1.57-p.distance_to(ray))
	for j in range(1,10):
		var q:=look.lerp(eye,j/9.)
		if Game.Cover.on_island(q): score+=maxf(0.,Game.level(q)+.62-q.y)*4.
	return score

func _clear_foreground(cam:Camera3D,anchor:Vector3) -> void:
	for i in actors.size():
		var a:=actors[i]
		if not a.visible: continue
		var center:=a._head.global_position
		var diff:=center-cam.position
		var closest:=Geometry3D.get_closest_point_to_segment(center,cam.position,anchor)
		var fade:=1.-smoothstep(1.15,2.44,diff.length())
		if i!=focus_id and age>APPROACH+.14:
			var foreground:=smoothstep(.30,1.50,(center-anchor).dot(cam.basis.z))*smoothstep(APPROACH+.14,FIRST-.14,age)
			fade=maxf(fade,foreground*(1.-smoothstep(1.45,2.10,center.distance_to(closest))))
			# A raised glove can cross the subject while the attacker's
			# head stays outside the ray, especially during a heart pull.
			for hand in a._fists:
				var q:Vector3=hand.global_position
				var offset:=q.distance_to(Geometry3D.get_closest_point_to_segment(q,cam.position,anchor))
				fade=maxf(fade,foreground*(1.-smoothstep(.80,1.57,offset)))
		# A rift deliberately passes through the target. Let its violet
		# trail show through the caster for the fraction inside a rival.
		if skin==1 and i==caster and focus_id!=caster:
			var gap:=center.distance_to(actors[focus_id]._head.global_position)
			fade=maxf(fade,.94*(1.-smoothstep(.72,1.6,gap)))
		a.set_foreground_fade(fade)
		if ices[i].visible: ices[i].set_foreground_fade(fade)

func _source() -> Vector3:
	if skin!=1: return record.origin
	var from:=record.origin
	var start:=0.
	for i in count:
		var to:=hits[i].source
		if age<contact_time(i):
			return from.lerp(to,smoothstep(start,contact_time(i),age))
		from=to
		start=contact_time(i)
	return from

func _actor_poses(w,dt:float) -> void:
	var actor:=actors[caster]
	actor.position=_source()
	var delay:float=Game.CAST_DELAY[skin]
	var length:float=Game.CAST_LENGTH[skin]
	# The player already did the wind-up. Begin at the confirmed release.
	var slow:=age/duration_for(count)
	var progress:=lerpf(delay,length,.74*slow)
	actor.animate_pose(dt*.24,Game.flat(record.facing).normalized(),0.,record.airborne,0.,record.hand,0.,0.,record.power,
		2.35,false,false,0.,dt*.24,0.,Vector3.ZERO,progress/length,
		Vector3.ZERO,false,false,0.,0.,false,false,Game.elevation(record.facing))
	for i in count:
		var hit:=hits[i]
		var a:=actors[hit.id]
		var t:=reaction_age(i)
		var contact:=t>=0.
		var frozen:bool=(hit.frozen and contact) or hit.stuck_in_ice
		var flash:=.0 if not contact else .45*(1.-smoothstep(.04,.39,age-contact_time(i)))
		a.position=hit.at
		if not hit.frozen and not hit.armored and contact and skin!=4 and (skin==1 or not hit.stuck_in_ice):
			# Sample the opening fraction of the measured launch, including
			# gravity, wall clearance and the rift's nonlinear pull curve.
			var motion:=maxf(.0,t-.004)
			var travel:=hit.velocity*motion-Vector3.UP*(.5*Game.GRAVITY*motion*motion)
			if skin==1:
				var u:=clampf(t/Game.DEVIL_RUN,0.,1.)
				var lane:=record.origin+record.facing*(hit.at-record.origin).dot(record.facing)
				travel=(lane-hit.at)*Game.pull_progress(u)
				if not frozen: a.set_pull(hit.dir,sin(u*PI),false,u,(lane-hit.at-travel).length())
			if not travel.is_zero_approx():
				a.position=Game.Cover.move_body(hit.at,hit.at+travel,false).p
		if frozen:
			var ice:=ices[hit.id]
			var ice_age:=.35+age*.12 if hit.stuck_in_ice else (age-contact_time(i))*.49
			var cracked:=hit.ice_cracked and (contact or skin==4 or (skin==1 and not hit.core))
			ice.update_ice(a.position,Game.ICE_TIME,false,false,maxf(.0,ice_age-ice._age),cracked)
		var lifted:=a.position.y>Game.Cover.floor_at(a.position,a.position.y+.05)+.11
		var player:Game.Fighter=w.game.players[hit.id]
		a.animate_pose(dt*.12,hit.facing,0.,lifted,0.,player.hand,0.,flash,player.power,2.35,false,false,
			0.,dt*.12,0.,hit.dir,-1.,Vector3.ZERO,false,false,0.,0.,false,frozen)
		if hit.stuck_in_ice:
			a.react_to_skill(3,hit.ice_dir,1.,0.)
		elif contact:
			a.react_to_skill(skin,hit.dir,1.,t,hit.armored,hit.velocity)
	for i in Game.COUNT:
		if not actors[i].visible: continue
		var p:=actors[i].position
		w._ground(feet[i],p,.055)
		feet[i].visible=Game.Cover.on_island(p) and p.y>=feet[i].position.y-.2
		feet[i].scale=Vector3.ONE*clampf(.91-.14*(p.y-feet[i].position.y),.37,.91)

# Interpolate the horizontal bearing, radius and lift independently.
# A spherical interpolation between opposite viewpoints can pass through
# the zenith, where look_at flips the horizon by half a turn.
static func _orbit(a:Vector3,b:Vector3,u:float,turn:=INF) -> Vector3:
	var start:=Game.flat(a)
	var end:=Game.flat(b)
	if is_inf(turn): turn=start.signed_angle_to(end,Vector3.UP)
	var ray:=start.normalized().rotated(Vector3.UP,turn*u)
	return ray*lerpf(start.length(),end.length(),u)+Vector3.UP*lerpf(a.y,b.y,u)

func _frame(w,dt:float) -> void:
	var cam:Camera3D=w.camera
	var last:=hit_time(count-1)
	# A late guest starts from the view on their own screen. Keep every
	# contact on the host clock, even if we only catch the return move.
	var returning:=_entry_age>last+.15
	var arrive:=smoothstep(_entry_age,last+RETURN if returning else _entry_age+APPROACH,age)
	var push:=smoothstep(APPROACH+.14,FIRST,age)
	var leave:=1. if returning else smoothstep(last+.20,last+RETURN,age)
	var anchor:=_wide_center
	var boom:=_wide_boom
	focus_id=caster
	for i in count:
		var t:=age-hit_time(i)
		var blend:=push if i==0 else smoothstep(-STEP+.08,0.,t)
		if blend<=0.: break
		if blend>.5: focus_id=hits[i].id
		var subject:=actors[hits[i].id]
		var aim:=subject.position.lerp(subject._head.global_position-Vector3.UP,.72)
		aim+=Game.flat(hits[i].source-aim).limit_length(.31)
		aim.y+=1.03
		if Game.Cover.on_island(aim):
			aim.y=maxf(aim.y,Game.level(aim)+.84)
		anchor=anchor.lerp(aim,blend)
		var reach:=4.38-.44*smoothstep(-.06,.34,t)
		var close:=_views[i+1]*reach+Vector3.UP*(1.49+.19*sin(age*2.3))
		boom=_orbit(boom,close,blend)
		boom+=Game.flat(boom).normalized()*.47*sin(PI*blend)
	# Keep a small arc through the group portrait and each individual
	# reaction even when two subjects have exactly the same facing.
	var drift:=_spin*.46*(age/duration_for(count)-.5)
	var lens:=Vector3(46.-5.5*push,0.,0.)
	if leave>0.:
		var back:Vector3=_previous.basis.z*w.arm
		var aim:=_previous.origin-back
		for mark in hits:
			if mark.id==w.me and _continue_motion(w,mark):
				aim+=actors[mark.id].position-w._last_follow
		anchor=anchor.lerp(aim,leave)
		boom=_orbit(boom,back,leave)+Vector3.UP*sin(PI*leave)*.52
		lens=lens.lerp(_lens,leave)
	if arrive<1.:
		var from:Vector3=_entry.basis.z*w.arm
		anchor=(_entry.origin-from).lerp(anchor,arrive)
		var bearing:=Game.flat(from).signed_angle_to(Game.flat(boom),Vector3.UP)
		_entry_turn+=angle_difference(_entry_turn,bearing)
		boom=_orbit(from,boom,arrive,_entry_turn)
		lens=_entry_lens.lerp(lens,arrive)
	# Apply drift after the arc interpolations. Crossing +/-PI mid-return
	# must never change which side of the group we travel around.
	boom=boom.rotated(Vector3.UP,drift*arrive*(1.-leave))
	var eye:=anchor+boom
	# Near the live endpoints use the existing gameplay clearance. A
	# momentary terrain sample near the aim point must never launch the eye.
	var lift:=0.
	for i in range(1,13):
		var u:=i/12.
		var q:=anchor.lerp(eye,u)
		if Game.Cover.on_island(q):
			lift=maxf(lift,(Game.level(q)+.26-q.y)/maxf(.38,u))
	eye.y+=minf(lift,2.4)*arrive*(1.-leave)
	cam.position=eye
	cam.look_at(anchor)
	if age==_entry_age: cam.transform=_entry
	cam.fov=lens.x
	cam.h_offset=lens.y
	cam.v_offset=lens.z
	_clear_foreground(cam,anchor)
	var foot:=actors[focus_id].position
	w.stage.reveal_player(foot)
	for j in w.forts.BLOCKS.size():
		var box:AABB=w.forts.BLOCKS[j].grow(.47)
		var blocked:=box.intersects_segment(cam.position,foot+Vector3.UP)!=null or box.intersects_segment(cam.position,anchor)!=null
		if push<1.:
			for a in actors:
				if a.visible and box.intersects_segment(cam.position,a._head.global_position)!=null:
					blocked=true
					break
		w.forts.set_obscured(j,blocked,dt,blocked or age<=dt)

func play(w,left:float,dt:float) -> bool:
	var first:bool=record!=w.game.sweep
	if first: _start(w,w.game.sweep)
	age=duration_for(count)*clampf((Game.SWEEP_DURATION-left)/(Game.SWEEP_DURATION-BANNER),0.,1.)
	if first:
		_entry_age=age
		_entry_turn=0.
	_actor_poses(w,dt)
	_frame(w,dt)
	fx.sample(self,w.camera)
	var tapped:=false
	while _next<count and age>=contact_time(_next):
		_next+=1
		tapped=true
	return tapped

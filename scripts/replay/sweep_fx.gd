extends "res://scripts/vfx/impact.gd"
## Reuse the battle shaders, spell silhouettes and terrain strips with a
## seekable presentation clock. No live bursts or damage events are emitted.
const HUES := [Skills.HONEY,Skills.VIOLET,Skills.FIRE,Skills.ICE,Skills.MINT,Skills.PINK]
const MOTIFS := [Skills.NOTE,SCYTHE,CINDER,Skills.FLAKE,Skills.BUBBLE,Skills.HEART]

func sample(cut,cam:Camera3D) -> void:
	_used=0
	if _floor.get_surface_count()>0:
		_floor.clear_surfaces()
	_camera_position=cam.position
	_right=cam.basis.x
	_up=cam.basis.y
	_eye=cam.basis.z
	var shot:Rules.Sweep=cut.record
	var skin:=shot.skin
	var p:=shot.origin+Vector3.UP
	var age:float=cut.age
	var last:float=cut.hit_time(cut.count-1)
	var tail:=smoothstep(last+.08,last+.74,age)
	_weight=1.-tail
	if skin==1:
		var cue:=Cue.new()
		cue.p=p
		cue.dir=shot.facing
		cue.age=minf(.31,age*.24)
		cue.path=[p,cut.actors[cut.caster].position+Vector3.UP]
		cue.stamps=[0.,cue.age]
		Skills.trail(self,cue)
	else:
		# The opening is the impact itself. Keep a single wavefront and
		# let it dissipate behind the bodies instead of firing anew per cut.
		var visual_idx := posmod(skin, HUES.size())
		var start:float=[.28,.0,.24,.147,.32,.17][visual_idx]
		var end:float=[.62,.0,.52,.48,.78,.63][visual_idx]
		var phase:=lerpf(start,end,clampf(age/last,0.,1.))
		phase=lerpf(phase,.94,tail)
		var strength:float=[.68,1.,.20,.12,.56,.20][visual_idx]
		_weight*=lerpf(.81,strength,smoothstep(.07,.46,age))
		Skills.draw(self,skin,p,shot.facing,cut.extent,phase)
	for i in cut.count:
		var mark:Rules.Contact=cut.hits[i]
		var offset:float=age-cut.contact_time(i)
		if offset<0.: continue
		_weight=1.-tail
		var t:float=offset*.54/(last+.3)
		_contact_fx(shot,mark,cut.actors[mark.id].position+Vector3.UP,t)
	_batch.visible_instance_count=_used

func _contact_fx(shot:Rules.Sweep,hit:Rules.Contact,center:Vector3,t:float) -> void:
	var skin:=shot.skin
	var visual_idx:=posmod(skin,HUES.size())
	var hue:Color=HUES[visual_idx]
	var a:=hit.source+Vector3.UP
	var b:=hit.at+Vector3.UP
	var ray:=b-a
	var axis:=ray.normalized()
	var cross:=_eye.cross(axis).normalized()
	var u:=clampf(t/.62,0.,1.)
	var alpha:=1.-smoothstep(.26,1.,u)
	var flash:=1.-smoothstep(.0,.10,t)
	if skin==1:
		if t>=0.:
			var c:=Cue.new()
			c.p=b
			c.target=center
			c.anchor=a+shot.facing*ray.dot(shot.facing)
			c.value=23 if hit.core else 0
			c.age=u*Rules.DEVIL_RUN
			c.phase=2.7*hit.id
			Skills.pull(self,c,u)
			if hit.core: Skills.slice(self,center+_eye*.63,u,c.phase)
	elif skin==5:
		# Curved ribbons lead back to the caster while the target leans in.
		var pull:=a-center
		for hand:float in [-1.,1.]:
			var start:=center+cross*.54*hand
			for i in 9:
				var q:float=(i+1.)/10.
				var end:=center+pull*q+cross*hand*(.54+.23*sin(q*PI))*(1.-q)
				var leg:=(end-start)*.5
				_stamp(STRIP,start+leg,leg,cross*.022,hue,alpha*.56)
				start=end
	# The contact point remains fixed while fragments fan out and the
	# reacting body moves away. Keep the centre of the face readable.
	var edge:=b-axis*.59+_eye*.44
	if skin!=1 or hit.core:
		_stamp(HALATION,edge,_right*1.38,_up*.91,hue,flash*.79)
		_stamp(TWINKLE,edge,_right*(.29+u),_up*.39,WHITE,flash)
	var rim:=.62+.75*(1.-pow(1.-u,3.))
	if skin==0 or skin==2:
		_stamp(ARC,b,_right*rim,_up*rim,hue,alpha*.6,.039)
		_stamp(ARC,b,_right*rim*.94,_up*rim*.94,WHITE,alpha*.8,.018)
	for i in 9:
		var phi:=TAU*i/9.+hit.id*1.9+u*.48
		var side:=_right*cos(phi)+_up*sin(phi)
		var r:=(.09+.09*absf(sin(6.74*i+1.)))*alpha
		var at:=center+side*(rim*(.79+.28*absf(sin(8.3*i))))+_eye*.19
		if skin in [0,4,5]: at.y+=u*.39
		if skin==2:
			_stamp(FLARE,at,side*r*2.4,_eye.cross(side)*r,Skills.AMBER,alpha,phi)
		elif skin==1:
			_stamp(WEDGE,at,_eye.cross(side)*r*1.9,side*r*.68,Skills.VIOLET,alpha)
		else:
			_stamp(MOTIFS[visual_idx],at,_right*r,_up*r,hue,alpha)
		if i%2==0:
			_stamp(TWINKLE,at+side*.23,_right*r*.69,_up*r*1.24,WHITE,alpha)

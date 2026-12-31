extends RefCounted
## Guest presentation only. Replay recent steering from the last confirmed
## position without advancing any of the host's actions, hits or timers.
const Game=preload("res://scripts/sim/match.gd")
const Cover=preload("res://scripts/sim/cover.gd")
const TICK:=1./60.
const MAX_LAG:=12
const MAX_GAP_TICKS:=6
const HISTORY:=MAX_LAG+MAX_GAP_TICKS
const MAX_LEAD:=2.15
const CATCH_UP:=32.
var _directions:Array[Vector3]=[]
var _lag_ticks:=5
var _start_ticks:=-1
var _start_dir:=Vector3.ZERO
var _start_position:=Vector3.ZERO
var _last_velocity:=Vector3.ZERO
var _windup_ticks:=0

func clear() -> void:
	_directions.clear()
	_start_ticks=-1
	_windup_ticks=0
	_last_velocity=Vector3.ZERO

func reset() -> void:
	clear()
	_lag_ticks=5

static func _free(f:Game.Fighter) -> bool:
	return f.ledge==0 and f.dead<=0. and f.carried_by<0 and f.carrying<0 and not Game.hard_controlled(f) and f.hitstop<=0. and f.dash<=0. and f.lunge<=0. and f.cast<=.065 and f.fist<=.103 and not f.diving and f.dive_windup<=0.

static func _speed(f:Game.Fighter) -> float:
	var speed:float=Game.RUN_SPEED[f.skin]
	if f.charging: speed*=.94
	if f.slowed>0.: speed*=Game.SLOW_FACTOR
	return speed

func _confirmed_steps(f:Game.Fighter) -> int:
	# A burst may skip several samples during acceleration. Find the
	# closest step along the host's path from rest, including this tick.
	var distance:=(f.p-_start_position).dot(_start_dir)
	var target:=_start_dir*_speed(f)
	var velocity:=Vector3.ZERO
	var travel:=0.
	for i in range(_start_ticks+1):
		velocity=Game.steer_velocity(velocity,target,true,TICK)
		var step:=velocity.dot(_start_dir)*TICK
		if i>0 and travel+step*.5>distance: return i
		travel+=step
	return _start_ticks+1

func remember(f:Game.Fighter,dir:Vector3,buttons:int) -> void:
	if not _free(f):
		clear()
		return
	# Casting and diving plant the feet. Stop the walking preview at
	# the local press while the host is still reporting the approach.
	if _windup_ticks>0:
		_windup_ticks+=1
		if _windup_ticks>_lag_ticks+MAX_GAP_TICKS: _windup_ticks=0
	elif (buttons & Game.SKILL and f.skill_cd<=.15) or (buttons & Game.DIVE and not f.grounded):
		_windup_ticks=1
	# Measure the unconfirmed window only from clean starts on the ground.
	var velocity:=Game.flat(f.v)
	if not dir.is_zero_approx() and not _directions.is_empty() and _directions.back().is_zero_approx() and _last_velocity.length()<.12 and f.grounded:
		_start_ticks=0
		_start_dir=dir
		_start_position=f.p
	if _start_ticks>=0:
		if dir.dot(_start_dir)<.95 or not f.grounded or _start_ticks>MAX_LAG+1:
			_start_ticks=-1
		elif velocity.dot(_start_dir)>1.:
			_lag_ticks=clampi(_start_ticks+1-_confirmed_steps(f),0,MAX_LAG)
			_start_ticks=-1
		else:
			_start_ticks+=1
	_last_velocity=velocity
	if _directions.size()==HISTORY: _directions.pop_front()
	_directions.append(dir)

func _walking_lead(f:Game.Fighter,age:float) -> Vector3:
	var speed:=_speed(f)
	var velocity:=Game.flat(f.v).limit_length(speed*1.12)
	var travel:=Vector3.ZERO
	var extra:=floori(age/TICK+.0001)
	var pending:=maxi(_lag_ticks+extra,mini(_start_ticks,MAX_GAP_TICKS))
	for i in range(maxi(0,_directions.size()-pending),_directions.size()-_windup_ticks):
		var direction:=_directions[i]
		velocity=Game.steer_velocity(velocity,direction*speed,f.grounded,TICK)
		travel+=velocity*TICK
	return travel if _windup_ticks>0 else travel+velocity*maxf(0.,age-extra*TICK)

func sample(f:Game.Fighter,own:bool,current:Vector3,age:float,dt:float) -> Vector3:
	# Snap to the grip and follow only confirmed points on the climb.
	# Replaying steering or velocity here can push the body into the wall.
	if f.ledge==1: return f.p
	if f.ledge==2: return current.lerp(f.p,1.-exp(-dt*42.))
	var offset:=Vector3.ZERO
	if f.carried_by<0 and f.hitstop<=0.:
		# Only local steering can fill a longer gap. Never extrapolate
		# combat or another player for more than one snapshot interval.
		var lead:=minf(age,1./30.)
		if f.dash>0.: lead=minf(lead,maxf(0.,f.dash-TICK))
		if f.punch_pending: lead*=smoothstep(0.,.07,f.fist-Game.RETURN_TIME)
		offset=f.v*lead
		if own and not _directions.is_empty() and _free(f):
			offset=_walking_lead(f,age)+Vector3.UP*offset.y
			offset=offset.limit_length(MAX_LEAD)
	var destination:=f.p+offset
	# A punch or dash keeps moving forward. Let the confirmed motion
	# catch up with an earlier walking preview without reversing the run.
	if own and (f.fist>.103 or f.dash>0.) and f.hitstop<=0. and not Game.hard_controlled(f):
		var velocity:=Game.flat(f.v)
		var forward:=velocity.normalized()
		var ahead:=(current-destination).dot(forward)
		if ahead>0. and ahead<MAX_LEAD:
			var stride:=velocity.length()*TICK*.4 if age<=1./30. else 0.
			destination+=forward*minf(MAX_LEAD,ahead+stride)
	# Follow new snapshots at any frame rate. A burst can span an entire
	# dash. Limit the distance travelled during reconciliation even when
	# one render frame stalled, without slowing real high-speed launches.
	var next:=current.lerp(destination,1.-exp(-dt*42.))
	# The authority intentionally places a travelling rift inside cover.
	# A normal collision sweep would pull its image to one wall then pop
	# it to the opposite side. Follow confirmed samples through recovery.
	if f.skin==1 and f.travel>0. and f.cast>0.:
		var rift_speed:float=PI*.5*Game.SKILL_RANGES[1]/Game.DEVIL_RUN
		return current.move_toward(next,minf(dt,1./30.)*rift_speed)
	var max_speed:=maxf(CATCH_UP,minf(65.,f.v.length()*1.15))
	next=current.move_toward(next,minf(dt,1./30.)*max_speed)
	if f.carried_by>=0: return next
	# Sweep from the authoritative side of a corner. This prevents a
	# speculative move through a wall from trapping the camera behind it.
	return Cover.move_body(f.p,next,f.grounded).p

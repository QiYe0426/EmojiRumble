extends RefCounted
## One fixed-step trajectory for the guide, strike prediction and live bomb.
## Start and end are at foot level. Path samples are world-space ball centers.
const Cover = preload("res://scripts/sim/cover.gd")
const FUSE := 5.0
const RADIUS := 0.45
const HIGH := 0
const LOW := 1
const BAT := 2
const KICK := 3
const DT := 1.0/60.0
const GRAVITY := 24.0
const ROLL_DRAG := 8.0
const HIGH_RELEASE := 2.09 # Height of the centre at the end of the overhead throw.
const LOW_RELEASE := 1.33
const HIGH_TIME := 57*DT
const LOW_TIME := 15*DT
const BOUNCE_LIFT := 5.2
const WALL_RETENTION := 0.48
const BAT_SLOPE := 1.25 # Initial vertical speed relative to horizontal speed.
const BAT_RESTITUTION := 0.30
const BAT_RETENTION := 0.50

var start: Vector3
var end: Vector3
var velocity: Vector3
var owner: int
var mode := HIGH
var safe_owner := false
var age := 0.0
var thrown_at := 0.0
var reflected_at := -1.0
var _path := PackedVector3Array()
var _states := PackedByteArray()
var _p: Vector3
var _v: Vector3
var _ground := false
var _bounces := 0
var _hop_limit := BOUNCE_LIFT

# Release height is relative to the feet and excludes the radius. Under a
# low ceiling the carrier releases lower. Solve vy for the same landing mark.
func launch(heading:Vector3, distance:float, release_height:float=LOW_RELEASE-RADIUS) -> void:
	var lift := 0.0
	var speed_xz := 0.0
	match mode:
		HIGH:
			lift = GRAVITY*HIGH_TIME*0.5-release_height/HIGH_TIME
			# A high throw plants at the first landing, then rebounds vertically.
			speed_xz = distance/HIGH_TIME
		LOW:
			lift = GRAVITY*LOW_TIME*0.5-release_height/LOW_TIME
			var drag := ROLL_DRAG*LOW_TIME
			speed_xz = sqrt(drag*drag+2.0*ROLL_DRAG*distance)-drag
		KICK, BAT:
			# The same strike imparts the same impulse in midair and on the
			# ground. The height of interception changes the landing point.
			speed_xz = sqrt(distance*GRAVITY/(2.0*BAT_SLOPE))
			lift = speed_xz*BAT_SLOPE
	velocity = heading*speed_xz + Vector3.UP*lift
	rebuild()

func rebuild() -> void:
	reflected_at = thrown_at if mode>=BAT else -1.0
	_path.clear()
	_states.clear()
	_p = start + Vector3.UP*RADIUS
	_v = velocity
	_bounces = 0
	_hop_limit = BOUNCE_LIFT
	_ground = false
	_append_sample()
	var ticks := clampi(ceili((FUSE-thrown_at)/DT-0.00001),0,300)
	for i in ticks:
		_step()
		_append_sample()
		if _ground and _v.is_zero_approx():
			break
	end = Vector3(_p.x,Cover.floor_at(_p,_p.y-RADIUS+0.01,RADIUS),_p.z)

func _append_sample() -> void:
	_path.append(_p)
	_states.append(_bounces*2+int(_ground))

func _step() -> void:
	var next := _p + _v*DT
	if _ground:
		var remaining := _v.move_toward(Vector3.ZERO,ROLL_DRAG*DT)
		var moving_time := minf(DT,_v.length()/ROLL_DRAG)
		next = _p + (_v+remaining)*(0.5*moving_time)
		_v = remaining
	else:
		next.y -= 0.5*GRAVITY*DT*DT
		_v.y -= GRAVITY*DT
	next = _walls(next)
	var floor_y := Cover.floor_at(next,_p.y-RADIUS+0.005,RADIUS)+RADIUS
	# Rolling follows ordinary slopes, while a drop off a roof starts a fall.
	if next.y<=floor_y+0.0001 or (_ground and next.y-floor_y<0.24):
		next.y = floor_y
		if mode==HIGH and _bounces<2:
			# A rising bank can catch a ball while its world Y speed is
			# still positive. Resolve the impact against the surface normal.
			var normal := _normal(next)
			var lift := minf(_hop_limit,maxf(0.8,-_v.dot(normal)*0.5))
			_v = Vector3.UP*lift
			_hop_limit = lift*0.5
			_bounces += 1
			_ground = false
		elif mode>=BAT and not _ground:
			# Lose tangential speed on landing. Keep one short rebound before
			# rolling to a stop, including after impacts with a bank or deck.
			var normal := _normal(next)
			var lift := -_v.dot(normal)*BAT_RESTITUTION
			_v = _v.slide(normal)*BAT_RETENTION
			if _bounces==0 and lift>0.6:
				_v += normal*lift
				_bounces += 1
			else:
				_v.y = 0.0
				_ground = true
		else:
			_v.y = 0.0
			if mode==HIGH:
				_v = Vector3.ZERO
			_ground = true
	else:
		_ground = false
	_p = next

func _normal(p:Vector3) -> Vector3:
	if p.y-RADIUS>Cover.Ground.height_at(p.x,p.z)+0.005:
		return Vector3.UP
	var dx := Cover.Ground.height_at(p.x-0.05,p.z)-Cover.Ground.height_at(p.x+0.05,p.z)
	var dz := Cover.Ground.height_at(p.x,p.z-0.05)-Cover.Ground.height_at(p.x,p.z+0.05)
	return Vector3(dx,0.10,dz).normalized()

func _walls(next:Vector3) -> Vector3:
	# Even the fastest throw travels less than a radius per tick. Use the
	# previous side of the expanded solid to distinguish a wall from its roof.
	for box:AABB in Cover.Forts.BLOCKS:
		if not Cover.within(box,next,RADIUS) or _p.y>=box.end.y+RADIUS-0.001:
			continue
		var bottom := box.position.y-RADIUS
		if _p.y<=bottom+0.001:
			if next.y>bottom:
				next.y = bottom
				_v.y = -absf(_v.y)*WALL_RETENTION
			continue
		if _p.x<=box.position.x-RADIUS or _p.x>=box.end.x+RADIUS:
			next.x = box.position.x-RADIUS-0.001 if _p.x<=box.position.x else box.end.x+RADIUS+0.001
			_v.x *= -WALL_RETENTION
		elif _p.z<=box.position.z-RADIUS or _p.z>=box.end.z+RADIUS:
			next.z = box.position.z-RADIUS-0.001 if _p.z<=box.position.z else box.end.z+RADIUS+0.001
			_v.z *= -WALL_RETENTION
	var flat := Vector3(next.x,0,next.z)
	var rim := Cover.Ground.RADIUS-0.16
	if flat.length_squared()>rim*rim:
		var normal := flat.normalized()
		next = normal*rim + Vector3.UP*next.y
		_v -= normal*(1.0+WALL_RETENTION)*maxf(0.0,_v.dot(normal))
	return next

func flight_time() -> float:
	return maxf(0.0,(_path.size()-1)*DT)

func _index(lead:float) -> float:
	return clampf((age+lead-thrown_at)/DT,0.0,maxi(0,_path.size()-1))

func _sample(frame:float) -> Vector3:
	if _path.is_empty():
		return end+Vector3.UP*RADIUS
	var i := floori(frame)
	return _path[i].lerp(_path[mini(i+1,_path.size()-1)],frame-i)

func point(t:float) -> Vector3:
	return _sample(clampf(t,0.0,1.0)*(_path.size()-1))

func position(lead:float=0.0) -> Vector3:
	return _sample(_index(lead))

func speed(lead:float=0.0) -> Vector3:
	return (position(lead+DT)-position(lead))/DT

func grounded(lead:float=0.0) -> bool:
	return _states.is_empty() or (_states[floori(_index(lead)+0.00001)] & 1)!=0

func bounces(lead:float=0.0) -> int:
	return 0 if _states.is_empty() else _states[floori(_index(lead)+0.00001)] >> 1

extends RefCounted
## One source of solid geometry for movement, camera, and line of sight.
const Forts = preload("res://scripts/sim/forts.gd")
const Ground = preload("res://scripts/sim/island.gd")
const BODY_RADIUS := 0.54
const BODY_HEIGHT := 1.74
const TOP_SLOP := 0.08
const STEP_DOWN := 0.53
# Smaller than the foot support margin and the thinnest bridge slab.
const MAX_STEP := 0.20

class Motion:
	var p: Vector3
	var grounded: bool
	var ceiling_hit := false
	var wall_normal := Vector3.ZERO

static func on_island(p:Vector3) -> bool:
	return p.x*p.x+p.z*p.z <= Ground.RADIUS*Ground.RADIUS

static func within(b:AABB, p:Vector3, pad:float=0.0) -> bool:
	return p.x >= b.position.x-pad and p.x <= b.end.x+pad and p.z>=b.position.z-pad and p.z<=b.end.z+pad

# Exact footprint, excluding mere tangency. Jumping alongside stacked
# crates must not catch the underside of the crate on the second tier.
static func _under(b:AABB, p:Vector3) -> bool:
	var dx := p.x-clampf(p.x,b.position.x,b.end.x)
	var dz := p.z-clampf(p.z,b.position.z,b.end.z)
	return dx*dx+dz*dz < BODY_RADIUS*BODY_RADIUS-0.00001

static func floor_at(p:Vector3, ceiling_y:float, pad:float=0.0) -> float:
	var y := Ground.height_at(p.x,p.z)
	for b:AABB in Forts.BLOCKS:
		if b.end.y<=ceiling_y and b.end.y>y and (_under(b,p) if pad==BODY_RADIUS else within(b,p,pad)):
			y = b.end.y
	return y

static func ceiling(p:Vector3, head:float) -> float:
	var lowest := INF
	for b:AABB in Forts.BLOCKS:
		if b.position.y >= head-0.001 and b.position.y<lowest and _under(b,p):
			lowest = b.position.y
	return lowest

static func resolve(old: Vector3, p: Vector3) -> Vector3:
	# Horizontal capsule pushes. A downward sweep landing on a top is resolved
	# separately from wall contact, so a jump does not magnetize to tall boxes.
	for box:AABB in Forts.BLOCKS:
		if maxf(old.y,p.y)>=box.end.y-TOP_SLOP or p.y+BODY_HEIGHT <= box.position.y+0.001:
			continue
		if not within(box,p,BODY_RADIUS):
			continue
		# A body already beneath the deck hits its underside in move_body.
		if old.y+BODY_HEIGHT <= box.position.y+0.001 and _under(box,old):
			continue
		var foot := Vector2(p.x,p.z)
		var wall := foot.clamp(Vector2(box.position.x,box.position.z),Vector2(box.end.x,box.end.z))
		var delta := foot-wall
		var length := delta.length()
		if length >= BODY_RADIUS:
			continue
		if length < 0.00001:
			var near := Vector2(old.x,old.z)
			delta = near-near.clamp(Vector2(box.position.x,box.position.z),Vector2(box.end.x,box.end.z))
			if delta.is_zero_approx():
				p.x = old.x
				p.z = old.z
				continue
		foot = wall + delta.normalized()*BODY_RADIUS
		p.x = foot.x
		p.z = foot.y
	return p

# Movement, knockback, body separation and draw interpolation all sweep the
# same path. Once on the island, feet cannot descend through the heightfield,
# even when horizontal launch speed overtakes a rising jump on a steep bank.
static func move_body(old:Vector3, to:Vector3, grounded:bool) -> Motion:
	var hit := Motion.new()
	hit.p = old
	hit.grounded = grounded
	var delta := to-old
	var count := maxi(1,ceili(maxf(Vector2(delta.x,delta.z).length(),absf(delta.y))/MAX_STEP))
	var step := delta/count
	for i in count:
		var start := hit.p
		var next := start+step
		if not on_island(next):
			hit.p = next
			hit.grounded = false
			continue
		if not on_island(start):
			# A low recovery must clear the actual rim. Sliding around the
			# cliff still allows a second jump, or a genuine fall into water.
			var edge := Vector2(next.x,next.z).normalized()*Ground.RADIUS
			if next.y < Ground.height_at(edge.x,edge.y)-TOP_SLOP:
				edge += edge.normalized()*0.002
				hit.p = Vector3(edge.x,next.y,edge.y)
				hit.grounded = false
				continue
		var p := resolve(start,next)
		var correction := p-next
		if correction.length_squared()>0.00000001 and correction.dot(step)<0.0:
			var normal := correction.normalized()
			if normal.dot(delta) < hit.wall_normal.dot(delta):
				hit.wall_normal = normal
			step = step.slide(normal)
		if step.y>0.0:
			var cap := ceiling(p,start.y+BODY_HEIGHT)
			if p.y+BODY_HEIGHT>cap:
				p.y = cap-BODY_HEIGHT
				hit.ceiling_hit = true
				step.y = 0.0
		# The support footprint matches the circular wall collision. An
		# edge can no longer leave a gap between a side and its walkable top.
		var floor_y := floor_at(p,maxf(start.y,p.y)+TOP_SLOP,BODY_RADIUS)
		var walking := hit.grounded and step.y<=0.0 and start.y-floor_y<STEP_DOWN
		if walking or p.y<=floor_y:
			p.y = floor_y
			hit.grounded = step.y<=0.0
			step.y = maxf(0.0,step.y)
		else:
			hit.grounded = false
		hit.p = p
	return hit

static func blocked(a: Vector3, b: Vector3) -> bool:
	for box:AABB in Forts.BLOCKS:
		if box.intersects_segment(a,b) != null:
			return true
	return false

static func occupied(p:Vector3, extra:float=0.0) -> bool:
	for box:AABB in Forts.BLOCKS:
		if p.y < box.end.y-0.05 and p.y + BODY_HEIGHT > box.position.y and within(box,p,BODY_RADIUS+extra):
			return true
	return false

# A rift may cross solids, but must always end in free space. Only raise
# through overlapping layers, so a clear underpass stays at its own height.
static func rift_exit(p:Vector3) -> Vector3:
	if not on_island(p):
		return p
	p.y=maxf(p.y,Ground.height_at(p.x,p.z))
	while true:
		var height:=p.y
		for b:AABB in Forts.BLOCKS:
			if p.y<b.end.y and p.y+BODY_HEIGHT>b.position.y and _under(b,p):
				p.y=b.end.y
		if p.y==height:
			break
	return p

static func clearance(p:Vector3, dir:Vector3, length:float, pad:float) -> float:
	var end := p + dir*length
	for box:AABB in Forts.BLOCKS:
		var broad := box.grow(pad)
		var hit:Variant = broad.intersects_segment(p,end)
		if hit != null:
			length = minf(length,maxf(0.0,p.distance_to(hit)-0.035))
			if length<=0.:
				return 0.
	# Ground.height_at stays below 4 m including the clearance margin.
	# Keep the original sample spacing and skip only impossible contacts.
	var dy:=dir.y*length
	var low:=minf(p.y,p.y+dy)
	if length<=0. or low>4.:
		return length
	var steps := ceili(length/0.27)
	var first:=1
	var last:=steps
	if p.y>4.:
		first=maxi(1,floori((4.-p.y)*steps/dy))
	elif p.y+dy>4.:
		last=ceili((4.-p.y)*steps/dy)
	if low>.081:
		# Beyond the north ridge, south dune and east springboard the
		# heightfield is flat. The western slope extends past the island.
		var limit:=length
		if absf(dir.z)>.00001:
			limit=minf(limit,(signf(dir.z)*25.-p.z)/dir.z)
		if dir.x>.00001:
			limit=minf(limit,(22.-p.x)/dir.x)
		last=mini(last,ceili(maxf(0.,limit)*steps/length))
	for i in range(first,last+1):
		var d := length * i / steps
		var here := p+dir*d
		if here.y>.08 and absf(here.z)<6.85 and here.x>=-17.2 and here.x<=7.6:
			continue
		if Ground.height_at(here.x,here.z) >= here.y - 0.08:
			return maxf(0.0,d-0.23)
	return length


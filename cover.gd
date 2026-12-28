extends RefCounted
## One source of solid geometry for movement, camera, and line of sight.
const Forts = preload("res://forts.gd")
const Ground = preload("res://island.gd")
const BODY_RADIUS := 0.54
const BODY_HEIGHT := 1.74

static func within(b:AABB, p:Vector3, pad:float=0.0) -> bool:
	return p.x >= b.position.x-pad and p.x <= b.end.x+pad and p.z>=b.position.z-pad and p.z<=b.end.z+pad

static func floor_at(p:Vector3, ceiling_y:float, pad:float=0.0) -> float:
	var y := Ground.height_at(p.x,p.z)
	for b:AABB in Forts.BLOCKS:
		if b.end.y<=ceiling_y and b.end.y>y and within(b,p,pad):
			y = b.end.y
	return y

static func ceiling(p:Vector3, head:float) -> float:
	var lowest := INF
	for b:AABB in Forts.BLOCKS:
		if b.position.y >= head-0.05 and b.position.y<lowest and within(b,p,BODY_RADIUS*0.8):
			lowest = b.position.y
	return lowest

static func resolve(old: Vector3, p: Vector3) -> Vector3:
	# Horizontal capsule pushes. A downward sweep landing on a top is resolved
	# separately from wall contact, so a jump does not magnetize to tall boxes.
	for box:AABB in Forts.BLOCKS:
		if maxf(old.y,p.y)>=box.end.y-0.08 or p.y+BODY_HEIGHT <= box.position.y+0.025:
			continue
		if not within(box,p,BODY_RADIUS):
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

static func clearance(p:Vector3, dir:Vector3, length:float, pad:float) -> float:
	var end := p + dir*length
	for box:AABB in Forts.BLOCKS:
		var broad := box.grow(pad)
		var hit:Variant = broad.intersects_segment(p,end)
		if hit != null:
			length = minf(length,maxf(0.0,p.distance_to(hit)-0.035))
	var steps := ceili(length/0.27)
	for i in range(1,steps+1):
		var d := length * i / steps
		var here := p+dir*d
		if Ground.height_at(here.x,here.z) >= here.y - 0.08:
			return maxf(0.0,d-0.23)
	return length


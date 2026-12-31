extends RefCounted
## Cursor-to-world picking for the two location skills.
const Game=preload("res://scripts/sim/match.gd")
const Cover=preload("res://scripts/sim/cover.gd")
const CENTER:=Vector2(720.,407.)
const RADIUS:=281.

static func map_point(cursor:Vector2,angle:float) -> Vector3:
	var delta:=(cursor-CENTER).rotated(-angle)/RADIUS
	if not delta.is_finite() or delta.length_squared()>1.: return Vector3.INF
	var point:=Vector3(delta.x,0.,delta.y)*Game.Terrain.RADIUS
	point.y=Game.level(point)
	return point

static func ice_point(camera:Camera3D,sight:Vector2) -> Vector3:
	var eye:=camera.project_ray_origin(sight)
	var ray:=camera.project_ray_normal(sight)
	var limit:=90.
	var floor_point:=Vector3.INF
	# Pick the actual visible surface. A side wall blocks the ray, it
	# cannot silently promote a click on a wall to the roof above it.
	for box:AABB in Cover.Forts.BLOCKS:
		var hit:Variant=box.intersects_segment(eye,eye+ray*limit)
		if hit==null: continue
		limit=eye.distance_to(hit)
		floor_point=Game.step_floor(hit,true) if absf(hit.y-box.end.y)<.01 and ray.y<0. else Vector3.INF
	var last:=0.
	var distance:=.04
	while distance<limit:
		var at:=eye+ray*distance
		if at.y< -1.5 and ray.y<0.: break
		if at.y>4. and ray.y>=0.: break
		if Cover.on_island(at) and at.y<=Game.level(at):
			for i in 9:
				var mid:=(last+distance)*.5
				var p:=eye+ray*mid
				if p.y<=Game.level(p): distance=mid
				else: last=mid
			at=eye+ray*distance
			return Game.step_floor(at,false) if absf(at.y-Game.level(at))<.02 else Vector3.INF
		last=distance
		distance+=.16
	return floor_point

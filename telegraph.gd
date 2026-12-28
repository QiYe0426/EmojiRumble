extends MeshInstance3D
## All warnings share a single vertex-coloured triangle surface. A cast's
## visual clock is reconstructed from timers replicated to both peers.
const Rules = preload("res://match.gd")
const Cover = preload("res://cover.gd")
const Land = preload("res://island.gd")
const FRIEND := Color("#28eaff")
const DANGER := Color("#ff3b35")
const DIVE := -2

var _surface := ImmediateMesh.new()
var _origin := Vector3.ZERO
var _ink := FRIEND
var _progress := 0.0
var _full := 0
var _open := false
var _attack := -1

# Casters normally stand still through startup. Reuse the clipped contour
# across those frames, changing just the colour of the advancing edge.
class Contour:
	var key := -1
	var outer := 0
	var origin := Vector3.ZERO
	var dir := Vector3.ZERO
	var points := PackedVector3Array()
	var markers := PackedFloat32Array()

var _local := Contour.new()
var _enemy := Contour.new()
var _shape: Contour


func _ready() -> void:
	mesh = _surface
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = 4
	material_override = mat


static func _cast_progress(f: Rules.Fighter) -> float:
	if not f.cast_pending or f.cast <= 0.0 or f.cast_length <= 0.0 or f.dead > 0.0:
		return -1.0
	var ratio: float = (f.cast_length-f.cast)/Rules.CAST_DELAY[f.skin]
	return clampf(ratio,0.,1.)


static func _threatens(f: Rules.Fighter, target: Rules.Fighter) -> bool:
	var source := f.p + Vector3.UP
	var offset := Rules.flat(target.p-f.p)
	var start:=source+f.facing*offset.dot(f.facing) if f.skin==1 else source
	if absf(target.p.y-f.p.y) > (Rules.POISON_HEIGHT if f.skin==4 else 1.7) or Cover.blocked(start,target.p+Vector3.UP):
		return false
	if f.skin != 1 and f.skin != 4 and Rules.level(f.p.lerp(target.p,0.5)) > (f.p.y+target.p.y)*0.5+1.0:
		return false
	var length := Rules.special_length(source,f.facing,f.skin)
	if f.skin == 1 or f.skin == 3:
		var along := offset.dot(f.facing)
		return along >= 0.0 and along <= length and absf(f.facing.cross(offset).y) <= (Rules.DEVIL_WIDTH if f.skin == 1 else 0.95)
	if offset.length_squared() > length*length:
		return false
	if f.skin == 2 or f.skin == 5:
		return f.facing.dot(offset.normalized()) >= cos(deg_to_rad(36.0 if f.skin == 2 else 55.0))
	return true


static func _landing(f: Rules.Fighter) -> Vector4:
	# While hovering the ground directly below is the target. Once released,
	# lead by the actual slide velocity. Use the same support tolerance as
	# movement, including an elevated deck and the route beneath it.
	var at := f.p
	at.y = Cover.floor_at(at,f.p.y+.08,.24)
	var speed := 23. if f.dive_windup > 0. else maxf(0.,-f.v.y)
	var eta := (sqrt(speed*speed+2.*Rules.GRAVITY*maxf(0.,f.p.y-at.y))-speed)/Rules.GRAVITY
	if f.dive_windup <= 0. and Rules.flat(f.v).length_squared() > .001:
		at = Cover.resolve(f.p,f.p+Rules.flat(f.v)*eta)
		at.y = Cover.floor_at(at,f.p.y+.08,.24)
		eta = (sqrt(speed*speed+2.*Rules.GRAVITY*maxf(0.,f.p.y-at.y))-speed)/Rules.GRAVITY
	return Vector4(at.x,at.y,at.z,f.dive_windup+eta)


static func _slam_progress(f: Rules.Fighter, eta: float) -> float:
	if f.dive_windup > 0.:
		return .66*(1.-clampf(f.dive_windup/Rules.DIVE_WINDUP,0.,1.))
	return 1.-.34*clampf(eta/.23,0.,1.)


func update(game: Rules, me: int) -> void:
	if _surface.get_surface_count() > 0:
		_surface.clear_surfaces()
	_open = false
	if me < 0 or me >= game.players.size() or game.players[me].dead > 0.0:
		_full = 0
		return
	var player := game.players[me]
	var own := _cast_progress(player)
	if player.diving:
		var landing := _landing(player)
		var center := Vector3(landing.x,landing.y,landing.z)
		if Rules.flat(center).length() < Land.RADIUS:
			_draw_zone(player,DIVE,_slam_progress(player,landing.w),FRIEND,center)
	elif own >= 0.0:
		_draw_zone(player,-1,own,FRIEND)

	# Prefer an imminent hit over a charged fist that can still be held.
	var threat: Rules.Fighter
	var soonest := INF
	var kind := -1
	var meter := 0.0
	var target := Vector3.INF
	for f in game.players:
		if f == player:
			continue
		var bit := 1 << f.id
		if f.power >= 0.995:
			_full |= bit
		elif not f.punch_pending or f.dead > 0.0:
			_full &= ~bit
		if f.dead > 0.0:
			continue
		var progress := _cast_progress(f)
		var attack := -1
		var eta := 0.0
		var at := Vector3.INF
		if f.diving:
			if Rules.flat(f.p-player.p).length_squared() > 64.:
				continue
			var landing := _landing(f)
			at = Vector3(landing.x,landing.y,landing.z)
			if Rules.flat(at).length() >= Land.RADIUS or Rules.flat(at-player.p).length() > Rules.SLAM_RADIUS+1.7:
				continue
			if absf(player.p.y-at.y) > 2.4 or Cover.blocked(at+Vector3.UP,player.p+Vector3.UP):
				continue
			attack = DIVE
			eta = landing.w
			progress = _slam_progress(f,eta)
		elif progress >= 0.0:
			eta = (1.0-progress)*Rules.CAST_DELAY[f.skin]
			if not _threatens(f,player):
				continue
		elif f.punch_pending and (f.strike_kind == 2 or (f.strike_kind == 1 and _full & bit)):
			attack = f.strike_kind
			eta = maxf(0.0,f.fist-Rules.RETURN_TIME)
			progress = 1.0-clampf(eta/maxf(f.strike_delay,0.001),0.0,1.0)
		elif f.power >= 0.995:
			attack = Rules.attack_type(f)
			eta = 0.32
			progress = 0.84
		else:
			continue
		if eta >= soonest or player.shield > eta or player.dash > eta+0.025:
			continue
		if attack >= 0 and not Rules.in_sector(f,player,attack,f.facing):
			continue
		soonest = eta
		threat = f
		kind = attack
		meter = progress
		target = at
	if threat:
		_draw_zone(threat,kind,meter,DANGER,target)
	if _open:
		_surface.surface_end()


func _draw_zone(f: Rules.Fighter, attack: int, meter: float, color: Color, at: Vector3 = Vector3.INF) -> void:
	_origin = at if at.is_finite() else f.p
	_attack = attack
	_progress = meter
	_ink = color
	var dir := f.facing.normalized()
	if dir.is_zero_approx() or attack == DIVE:
		dir = Vector3.FORWARD
	_shape = _local if color == FRIEND else _enemy
	var key := (f.id*Rules.COUNT + f.skin)*8 + attack + 2
	if _shape.key != key or _shape.origin != _origin or _shape.dir != dir:
		_shape.key = key
		_shape.origin = _origin
		_shape.dir = dir
		_shape.points.clear()
		_shape.markers.clear()
		_shape.outer=0
		if attack == DIVE:
			_sector(dir,Rules.SLAM_RADIUS,PI)
		elif attack >= 0:
			_sector(dir,Rules.reach_for(f.skin,attack),deg_to_rad(Rules.angle_for(f.skin,attack)))
		else:
			var length := Rules.special_length(f.p+Vector3.UP,dir,f.skin)
			if f.skin == 1:
				_lane(dir,length,Rules.DEVIL_WIDTH)
				_shape.outer=_shape.markers.size()
				_lane(dir,length,Rules.DEVIL_CORE)
			elif f.skin==3:
				_lane(dir,length,0.95)
			elif f.skin == 2 or f.skin == 5:
				_sector(dir,length,deg_to_rad(36.0 if f.skin == 2 else 55.0))
			else:
				_sector(dir,length,PI)
	var pts := _shape.points
	for i in _shape.markers.size():
		_ink=Color("ad56ff") if i<_shape.outer else color
		var j := 6*i
		var lit := _shape.markers[i] <= _progress
		var hi := _ink.lerp(Color.WHITE,0.68 if lit else 0.06)
		_strip(pts[j],pts[j+1],pts[j+3],pts[j+4],Color(hi,0.98 if lit else 0.75),Color(_ink,0.92))
		_strip(pts[j+1],pts[j+2],pts[j+4],pts[j+5],Color(_ink,0.44 if lit else 0.23),Color(_ink,0.0))
		if attack == DIVE:
			# A segmented second ring closes on the impact point. The true
			# boundary stays put so the defender can see where to escape.
			var scale_in := lerpf(.86,.15,_progress)
			var a := _ground(_origin.lerp(pts[j],scale_in))
			var b := _ground(_origin.lerp(pts[j+3],scale_in))
			var inside := maxf(.02,scale_in-.055)
			var first := _ground(_origin.lerp(pts[j],inside))
			var last := _ground(_origin.lerp(pts[j+3],inside))
			var stroke := _ink.lerp(Color.WHITE,.55) if i%4 == 0 else _ink
			_strip(a,first,b,last,Color(stroke,.93),Color(stroke,.19))


func _ground(p: Vector3) -> Vector3:
	if _attack>=0 and _origin.y>Cover.floor_at(_origin,_origin.y+0.2)+0.10:
		p.y=_origin.y+1.0
		return p
	p.y = Cover.floor_at(p,_origin.y+0.36)+0.081
	return p


func _clip(ray: Vector3, distance: float) -> float:
	var start := _origin + Vector3.UP
	var along := Rules.flat(_origin).dot(ray)
	var margin := Land.RADIUS*Land.RADIUS - Rules.flat(_origin).length_squared()
	var length := minf(distance,sqrt(maxf(0.0,along*along+margin))-along)
	if length < 0.04:
		return 0.0
	var end := start+ray*length
	for box: AABB in Cover.Forts.BLOCKS:
		var hit: Variant = box.intersects_segment(start,end)
		if hit != null:
			length = minf(length,maxf(0.0,start.distance_to(hit)-0.035))
	if _attack == DIVE and absf(_ground(_origin+ray*length).y-.081-_origin.y) > 1.25:
		var low := 0.
		for i in 4:
			var test := (low+length)*.5
			if absf(_ground(_origin+ray*test).y-.081-_origin.y) > 1.25:
				length = test
			else:
				low = test
		length = low
	return length


func _vertex(p: Vector3, color: Color) -> void:
	_surface.surface_set_color(color)
	_surface.surface_add_vertex(p)


func _strip(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, inner: Color) -> void:
	# Do not bridge an occluder's silhouette with a long diagonal.
	if a.distance_squared_to(c) > 1.50 or b.distance_squared_to(d) > 1.50:
		return
	if not _open:
		_surface.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		_open = true
	_vertex(a,color)
	_vertex(b,inner)
	_vertex(c,color)
	_vertex(c,color)
	_vertex(b,inner)
	_vertex(d,inner)


func _edge(a: Vector3, b: Vector3, na: Vector3, nb: Vector3, marker: float) -> void:
	if a.distance_squared_to(b) > 1.50:
		return
	_shape.points.append(_ground(a))
	_shape.points.append(_ground(a-na*0.11))
	_shape.points.append(_ground(a-na*0.35))
	_shape.points.append(_ground(b))
	_shape.points.append(_ground(b-nb*0.11))
	_shape.points.append(_ground(b-nb*0.35))
	_shape.markers.append(marker)


func _straight(a: Vector3, b: Vector3, normal: Vector3) -> void:
	var steps := ceili(a.distance_to(b)/0.47)
	var prev := a
	for i in steps:
		var u := float(i+1)/steps
		var p := a.lerp(b,u)
		_edge(prev,p,normal,normal,u)
		prev = p


func _sector(dir: Vector3, radius: float, angle: float) -> void:
	var steps := maxi(12,ceili(2.0*angle*radius/0.53))
	var prev := Vector3.ZERO
	var previous_ray := Vector3.ZERO
	for i in steps+1:
		var u := 2.0*i/steps-1.0
		var ray := dir.rotated(Vector3.UP,u*angle)
		var distance := _clip(ray,radius)
		var p := _origin+ray*distance
		if i > 0 and distance > 0.38 and prev.distance_squared_to(_origin)>0.15:
			_edge(prev,p,previous_ray,ray,absf(u))
		if angle < PI and (i == 0 or i == steps) and distance > 0.58:
			_straight(_origin+ray*0.48,p,Vector3.UP.cross(ray)*u)
		prev = p
		previous_ray = ray


func _lane(dir: Vector3, length: float, half_width: float) -> void:
	if length < 0.20:
		return
	var side := Vector3.UP.cross(dir)
	var prev := Vector3.ZERO
	for i in 7:
		var u := float(i)/3.0-1.0
		var offset := dir*length+side*half_width*u
		var ray := offset.normalized()
		var p := _origin + ray*_clip(ray,offset.length())
		if i > 0:
			_edge(prev,p,dir,dir,0.8)
		if i == 0 or i == 6:
			var side_dist := _clip(side*u,half_width)
			var a := _origin+side*u*side_dist
			var cap := Cover.clearance(a+Vector3.UP,dir,length,0.012)
			var finish := minf(cap,(p-a).dot(dir))
			if finish > 0.05:
				_straight(a,a+dir*finish,side*u)
		prev = p

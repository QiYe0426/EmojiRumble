extends MeshInstance3D
## All warnings share a single vertex-coloured triangle surface. A cast's
## visual clock is reconstructed from timers replicated to both peers.
const Rules = preload("res://scripts/sim/match.gd")
const Cover = preload("res://scripts/sim/cover.gd")
const Land = preload("res://scripts/sim/island_geo.gd")
const VolumeGuide = preload("res://scripts/guides/volume_guide.gd")
var _wire := VolumeGuide.new()
const FRIEND := Color("#28eaff")
const DANGER := Color("#ff3b35")
const ICE_FRIEND := Color("#46c8ff")
const ICE_DANGER := Color("#ff5453")
const DIVE := -2

var _surface := ImmediateMesh.new()
var _origin := Vector3.ZERO
var _full := 0
var _open := false

# Dive rings conform to the landing surface. A stationary hover can reuse
# the clipped outer contour while the smaller timer ring contracts.
class Contour:
	var origin := Vector3.INF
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
	if f.skin==3:
		return clampf(f.ice_charge/Rules.ICE_CHARGE_FULL,0.,1.)
	var ratio: float = (f.cast_length-f.cast)/Rules.CAST_DELAY[f.skin]
	return clampf(ratio,0.,1.)


static func _threatens(f: Rules.Fighter, target: Rules.Fighter) -> bool:
	return Rules.skill_contains(f,target)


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


func update(game: Rules, me: int, show_attacks:=true,preview_axis:=Vector3.ZERO) -> void:
	if _surface.get_surface_count() > 0:
		_surface.clear_surfaces()
	_open = false
	if me < 0 or me >= game.players.size() or not game.players[me].active or game.players[me].dead > 0.0:
		_full = 0
		return
	var player := game.players[me]
	var own := _cast_progress(player)
	if preview_axis!=Vector3.ZERO and player.skin!=3:
		# The owner can inspect the full volume without starting the cast timer.
		_draw_zone(player,-1,.78,FRIEND,Vector3.INF,preview_axis)
	elif player.diving:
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
		if f == player or not f.active or f.stealth>0. or not game.visible_to(player,f.p):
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
		elif not show_attacks:
			continue
		elif f.punch_pending and (f.strike_kind == 2 or (f.strike_kind == 1 and _full & bit)):
			attack = f.strike_kind
			eta = maxf(0.0,f.fist-Rules.RETURN_TIME)
			progress = 1.0-clampf(eta/maxf(f.strike_delay,0.001),0.0,1.0)
		elif f.power >= 0.995 and f.cast<=.065:
			attack = Rules.attack_type(f)
			eta = 0.32
			progress = 0.84
		else:
			continue
		if eta >= soonest or player.shield > eta or player.dash > eta+0.025:
			continue
		if attack >= 0:
			if Rules.follows_target(f):
				var focus := Rules.strike_target(f,attack,Rules.attack_axis(f),game.players)
				if not focus:
					continue
				var axis:=Rules.attack_axis(f)
				at=f.p+Vector3.UP+axis*(focus.p-f.p).dot(axis)
			else:
				if (player.p-f.p).dot(Rules.attack_axis(f))<=0.:
					continue
				at=f.p+Vector3.UP+Rules.straight_offset(f,attack,Rules.attack_axis(f),game.players)
			var chest := player.p+Vector3.UP
			if at.distance_to(chest)>Rules.contact_radius(attack) or not Rules.clear_line_between(at,chest) or not Rules.clear_line_between(f.p+Vector3.UP,chest):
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


func _draw_zone(f: Rules.Fighter, attack: int, meter: float, color: Color, at: Vector3 = Vector3.INF, preview_axis:=Vector3.ZERO) -> void:
	if attack!=DIVE:
		if _open:
			_surface.surface_end()
			_open=false
		if attack<0 and f.skin==3 and Rules.ice_duration(f.ice_charge)>0.:
			color=ICE_FRIEND if color==FRIEND else ICE_DANGER
		_wire.begin(_surface,get_viewport().get_camera_3d(),color)
		if attack>=0:
			_wire.contact(f.p+Vector3.UP,at,Rules.contact_radius(attack),true)
		else:
			_wire.cast(f,Rules.skill_axis(f) if preview_axis==Vector3.ZERO else preview_axis,meter)
		_wire.finish()
		return
	_origin = at
	_shape = _local if color == FRIEND else _enemy
	if _shape.origin != _origin:
		_shape.origin = _origin
		_shape.points.clear()
		_shape.markers.clear()
		_landing_ring()
	var pts := _shape.points
	# A segmented second ring closes on the impact point. The true
	# boundary stays put so the defender can see where to escape.
	var scale_in := lerpf(.86,.15,meter)
	var inside := maxf(.02,scale_in-.055)
	for i in _shape.markers.size():
		var j := 6*i
		var lit := _shape.markers[i] <= meter
		var hi := color.lerp(Color.WHITE,0.68 if lit else 0.06)
		_strip(pts[j],pts[j+1],pts[j+3],pts[j+4],Color(hi,0.98 if lit else 0.75),Color(color,0.92))
		_strip(pts[j+1],pts[j+2],pts[j+4],pts[j+5],Color(color,0.44 if lit else 0.23),Color(color,0.0))
		var a := _ground(_origin.lerp(pts[j],scale_in))
		var b := _ground(_origin.lerp(pts[j+3],scale_in))
		var first := _ground(_origin.lerp(pts[j],inside))
		var last := _ground(_origin.lerp(pts[j+3],inside))
		var stroke := color.lerp(Color.WHITE,.55) if i%4 == 0 else color
		_strip(a,first,b,last,Color(stroke,.93),Color(stroke,.19))


func _ground(p: Vector3) -> Vector3:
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
	if absf(_ground(_origin+ray*length).y-.081-_origin.y) > 1.25:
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


func _landing_ring() -> void:
	var steps := ceili(TAU*Rules.SLAM_RADIUS/.53)
	var prev := Vector3.ZERO
	var previous_ray := Vector3.ZERO
	for i in steps+1:
		var u := 2.0*i/steps-1.0
		var ray := Vector3.FORWARD.rotated(Vector3.UP,u*PI)
		var distance := _clip(ray,Rules.SLAM_RADIUS)
		var p := _origin+ray*distance
		if i > 0 and distance > 0.38 and prev.distance_squared_to(_origin)>0.15:
			_edge(prev,p,previous_ray,ray,absf(u))
		prev = p
		previous_ray = ray

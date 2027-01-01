extends Node3D
## World-space landing mark for the local ice beam. The HUD and this mark
## share the same sight depth, including the turn delay of the charged cast.
const Rules = preload("res://scripts/sim/match.gd")
const Cover = preload("res://scripts/sim/cover.gd")
const Visuals = preload("res://scripts/fighter/hero_visual_registry.gd")
const RADIUS := 1.87
const SIDES := 40
const RINGS := 6
const MARK := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D portrait : source_color, filter_linear_mipmap, repeat_disable;
uniform float portrait_scale;
uniform vec2 right;
uniform float radius;
varying vec2 coord;
void vertex() {
	coord = vec2(dot(VERTEX.xz,right),dot(VERTEX.xz,vec2(-right.y,right.x)))/radius;
}
void fragment() {
	float d = length(coord);
	float pulse = .94+.06*sin(4.2*TIME);
	float glow = 1.-smoothstep(.68,1.,d);
	float face = 1.-smoothstep(.72,.80,d);
	float rim = 1.-smoothstep(.0,.049,abs(d-.757));
	float gleam = 1.-smoothstep(.0,.16,abs(d-.757));
	// Slightly larger features stay visible around the charge reticle.
	vec2 uv = .5+coord*mix(.556,.65,smoothstep(.45,.76,d))/portrait_scale;
	vec4 sample_color = texture(portrait,uv);
	vec3 frost = mix(vec3(.07,.58,1.),sample_color.rgb,sample_color.a);
	// Lift the blue into cyan while preserving the eyes and chattering teeth.
	float painted = smoothstep(.44,.78,frost.b);
	frost = mix(frost,vec3(.06,.78,1.),.13*painted);
	vec3 color = mix(vec3(.07,.58,1.),frost,face);
	color += vec3(.14,.26,.29)*gleam*pulse;
	ALBEDO = mix(color,vec3(.78,1.,1.),.90*rim);
	ALPHA = pulse*max(.92*rim,mix(.58*glow,.97-.15*painted,face));
}
"""

var _mesh:=ArrayMesh.new()
var _paint:=ShaderMaterial.new()
var _points:=PackedVector3Array()
var _spokes:=PackedVector3Array()
var _last:=Vector3.INF


static func aim_point(game:Rules,f:Rules.Fighter) -> Vector3:
	var axis:=Rules.skill_axis(f)
	var start:=f.p+Vector3.UP
	var depth:=Rules.special_length(start,axis,3)
	if Rules.ice_duration(f.ice_charge)<=0.:
		depth=minf(depth,Rules.ICE_FAN_RANGE)
	for g in game.players:
		if g==f or g.stealth>0. or Rules.invulnerable(g) or not game.visible_to(f,g.p):
			continue
		var delta:=g.p-f.p
		var along:=delta.dot(axis)
		if along<=.03 or along>=depth:
			continue
		if (delta-axis*along).length_squared()<=.89*.89 and Rules.skill_contains(f,g):
			depth=along
	return start+axis*depth


func _init() -> void:
	hide()


func clear() -> void:
	hide()


func update_aim(game:Rules,me:int,camera:Camera3D,tip:=Vector3.INF) -> void:
	if me<0 or me>=game.players.size() or not camera:
		clear()
		return
	var f:=game.players[me]
	if not f.active or f.dead>0. or f.skin!=3 or not f.cast_pending or Rules.ice_duration(f.ice_charge)<=0.:
		clear()
		return
	var origin:=f.p+Vector3.UP
	if tip==Vector3.INF:
		tip=aim_point(game,f)
	var axis:=Rules.skill_axis(f)
	var depth:=(tip-origin).dot(axis)
	var open_air:=depth>=Rules.ICE_BEAM_RANGE-.001
	if depth<.02:
		clear()
		return
	if not Cover.on_island(tip):
		# A horizontal beam can continue out to sea. Only use the last
		# supported patch when the beam actually skims the island there.
		var heading:=Rules.flat(axis)
		if heading.is_zero_approx() or not Cover.on_island(origin):
			clear()
			return
		depth=_shore(origin,heading.normalized(),Rules.Terrain.RADIUS-RADIUS)/heading.length()
		if depth<.15:
			clear()
			return
		tip=origin+axis*depth
	var floor_y:=Cover.floor_at(tip,tip.y+.02)
	if (open_air and tip.y-floor_y>Rules.cone_radius(3,depth)+1.) or tip.y<floor_y-.2:
		clear()
		return
	var center:=Vector3(tip.x,floor_y,tip.z)
	if _points.is_empty():
		_build()
	if center.distance_squared_to(_last)>.00001:
		_place(center)
		_last=center
	var side:=camera.global_basis.x
	_paint.set_shader_parameter("right",Vector2(side.x,side.z).normalized())
	show()


# Distance to the far intersection of a horizontal ray and the island.
static func _shore(at:Vector3,dir:Vector3,radius:float) -> float:
	var offset:=Rules.flat(at)
	var b:=offset.dot(dir)
	var disc:=b*b+radius*radius-offset.length_squared()
	return sqrt(disc)-b if disc>=0. else 0.


func _build() -> void:
	_paint.shader=Shader.new()
	_paint.shader.code=MARK
	_paint.set_shader_parameter("portrait",Visuals.portrait(3))
	_paint.set_shader_parameter("portrait_scale",Visuals.PORTRAIT_SCALE)
	_paint.set_shader_parameter("radius",RADIUS)
	var stamp:=MeshInstance3D.new()
	stamp.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stamp.material_override=_paint
	stamp.mesh=_mesh
	add_child(stamp)
	# One dynamic vertex stream, with topology and material kept across casts.
	var indices:=PackedInt32Array()
	for i in SIDES:
		var angle:=TAU*i/SIDES
		_spokes.append(Vector3(cos(angle),0.,sin(angle)))
		for ring in RINGS:
			var a:=1+i*RINGS+ring
			var b:=1+((i+1)%SIDES)*RINGS+ring
			indices.append_array(PackedInt32Array([0 if ring==0 else a-1,a,b]))
			if ring>0:
				indices.append_array(PackedInt32Array([a-1,b,b-1]))
	_points.resize(1+SIDES*RINGS)
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=_points
	arrays[Mesh.ARRAY_INDEX]=indices
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{},Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
	_mesh.custom_aabb=AABB(Vector3.ONE*(-RADIUS-.6),Vector3.ONE*(2.*RADIUS+1.2))


func _place(center:Vector3) -> void:
	position=center
	var deck:=center.y>Rules.level(center)+.001
	var near:Array[AABB]=[]
	for box:AABB in Cover.Forts.BLOCKS:
		if Cover.within(box,center,RADIUS) and box.end.y>=center.y-.001 and box.position.y<=center.y+.02:
			near.append(box)
	# Clip each radial strip to the edge of its own surface. A mark under
	# the bridge must stay underneath, and one above cannot spill down.
	var lift:=.018 if deck else .052
	_points[0]=Vector3.UP*lift
	var index:=1
	var at_shore:=Rules.flat(center).length()+RADIUS>Rules.Terrain.RADIUS
	for dir in _spokes:
		var reach:=minf(RADIUS,_shore(center,dir,Rules.Terrain.RADIUS)) if at_shore else RADIUS
		for box in near:
			var hit:Variant
			if is_equal_approx(box.end.y,center.y) and Cover.within(box,center):
				var at:=center-Vector3.UP*.01
				if Cover.within(box,at+dir*reach):
					continue
				hit=box.intersects_segment(at+dir*reach,at)
			else:
				var at:=center+Vector3.UP*.02
				hit=box.intersects_segment(at,at+dir*reach)
			if hit!=null:
				reach=minf(reach,maxf(0.,dir.dot(hit-center)-.008))
		for ring in RINGS:
			var p:=dir*(reach*float(ring+1)/RINGS)
			p.y=lift if deck else Rules.level(center+p)-center.y+lift
			_points[index]=p
			index+=1
	_mesh.surface_update_vertex_region(0,0,_points.to_byte_array())

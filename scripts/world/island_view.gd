extends Node3D
## 晴糖湾 / Sunbreak Cay. All playable heights and bounds live in sim.

const Bay = preload("res://scripts/world/bay_scenery.gd")
const Geo = preload("res://scripts/sim/island_geo.gd")
const Forts = preload("res://scripts/sim/fort_geo.gd")
const Coat = preload("res://scripts/world/marshmallow.gdshader")
const Court = preload("res://scripts/world/sugar_court.gdshader")
const Water = preload("res://scripts/world/soda_lagoon.gdshader")
const RADIUS := Geo.RADIUS
const SEA_LEVEL := Geo.SEA_LEVEL
const HORIZON := Color("b9e3f5")
const PADS := Geo.PADS
const SIDES := 320
const RINGS := 80

var _random := RandomNumberGenerator.new()
var _batches: Dictionary = {}
var _lawn_paint := ShaderMaterial.new()


static func height_at(x: float, z: float) -> float:
	return Geo.height_at(x, z)


func _ready() -> void:
	_random.seed = 2569
	_sunlight()
	_ocean()
	_lawn()
	_cliffs()
	_springboards()
	_meadow()
	_clouds()
	_flush_scenery()
	Bay.new().build(self)


func _sunlight() -> void:
	var world := WorldEnvironment.new()
	var sky := Environment.new()
	sky.background_mode = Environment.BG_SKY
	var gradient := ProceduralSkyMaterial.new()
	gradient.sky_top_color = Color("318eea")
	gradient.sky_horizon_color = HORIZON
	gradient.sky_curve = .41
	gradient.ground_horizon_color = gradient.sky_horizon_color
	gradient.ground_bottom_color = gradient.sky_horizon_color
	gradient.sun_angle_max = .01
	sky.sky = Sky.new()
	sky.sky.sky_material = gradient
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color("a3bce9")
	sky.ambient_light_energy = .46
	sky.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	world.environment = sky
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("fff1d7")
	sun.light_energy = .55
	sun.shadow_enabled = true
	sun.shadow_opacity = 0.8
	sun.shadow_blur = 1.5
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 43.0
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 1.4
	add_child(sun)
	sun.position = Vector3(-8.5, 11.0, 6.0)
	sun.look_at(Vector3.ZERO)



func _surface(label: String, mesh: Mesh, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance


func _ocean() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(480, 480)
	var mat := ShaderMaterial.new()
	mat.shader = Water
	mat.set_shader_parameter("radius", RADIUS)
	mat.set_shader_parameter("horizon", HORIZON)
	_surface("Lagoon", plane, mat).position.y = SEA_LEVEL


func _lawn() -> void:
	var points := PackedVector3Array()
	var norms := PackedVector3Array()
	var indices := PackedInt32Array()
	points.append(Vector3(0.0, height_at(0, 0), 0.0))
	norms.append(Vector3.UP)
	for r in range(RINGS):
		# The level court needs far fewer radial rows than the outer ramps.
		var radius := 6.6 + (RADIUS - 6.6) * r / (RINGS - 1)
		for i in range(SIDES):
			var theta := i * TAU / SIDES
			var x := radius * cos(theta)
			var z := radius * sin(theta)
			points.append(Vector3(x, height_at(x, z), z))
			norms.append(Vector3(height_at(x - 0.05, z) - height_at(x + 0.05, z),
				0.1, height_at(x, z - 0.05) - height_at(x, z + 0.05)).normalized())
			var a := 1 + r * SIDES + i
			var b := 1 + r * SIDES + ((i + 1) % SIDES)
			indices.append(0 if r == 0 else a - SIDES)
			indices.append(a)
			indices.append(b)
			if r > 0:
				indices.append(a - SIDES)
				indices.append(b)
				indices.append(b - SIDES)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_lawn_paint.shader = Court
	_lawn_paint.set_shader_parameter("radius", RADIUS)
	_lawn_paint.set_shader_parameter("spring_a", PADS[0])
	_lawn_paint.set_shader_parameter("spring_b", PADS[1])
	_lawn_paint.set_shader_parameter("spring_c", PADS[2])
	_surface("PlayingField", mesh, _lawn_paint)


func reveal_player(foot:=Vector3(0,100,0)) -> void:
	_lawn_paint.set_shader_parameter("player_foot",foot)


# Loft a closed curve of profiles into one smooth, indexed shell. Use the
# neighbours in both directions for normals, including at the circular seam.
func _loft(sections: Array[PackedVector3Array], dyes: PackedColorArray) -> ArrayMesh:
	var pts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var count := sections.size()
	var stride := dyes.size()
	for i in count:
		var after := (i+1)%count
		var start := i*stride
		for j in stride:
			pts.append(sections[i][j])
			colors.append(dyes[j])
			var u := sections[after][j]-sections[i-1][j]
			var v := sections[i][mini(stride-1,j+1)]-sections[i][maxi(0,j-1)]
			normals.append(u.cross(v).normalized())
			if j+1 < stride:
				var a := start+j
				var b := after*stride+j
				indices.append_array(PackedInt32Array([a,a+1,b+1,a,b+1,b]))
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = pts
	data[Mesh.ARRAY_NORMAL] = normals
	data[Mesh.ARRAY_COLOR] = colors
	data[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	return mesh


func _cliffs() -> void:
	# Grass above sandstone. Dark ledges separate the broad strata.
	# The first vertex is exactly on the walkable radius in every section.
	var dyes := PackedColorArray([
		Color("237988"),Color("297f84"),Color("57b896"),Color("419882"),
		Color("206975"),Color("3a8b73"),Color("74b47a"),Color("74b47a"),
		Color("488a70"),Color("775e51"),Color("efbd83"),Color("efbd83"),
		Color("bb7959"),Color("995941"),Color("d89767"),Color("ce8861"),
		Color("b07456"),Color("995941"),Color("daa273"),Color("e3b280"),
		Color("e3b280"),Color("d8a377"),Color("f1d3a2"),Color("cc976c")])
	var sections: Array[PackedVector3Array] = []
	for i in SIDES:
		var a := TAU*i/SIDES
		var dir := Vector3(cos(a),0.,sin(a))
		var top := height_at(dir.x*RADIUS,dir.z*RADIUS)
		var apron := -1.02+.77*top+.15*sin(11.*a)+.08*cos(19.*a)
		var seam := -3.43+.21*sin(7.*a)+.39*top
		var edge := dir*RADIUS
		var points := PackedVector3Array()
		for v: Vector2 in [
			Vector2(.0,top),Vector2(.105,top-.05),Vector2(.14,top-.19),
			Vector2(.115,top-.33),Vector2(.02,top-.42),Vector2(.065,top-.45),
			Vector2(.124,top-.52),Vector2(.127,apron+.12),Vector2(.067,apron),
			Vector2(-.09,apron-.065),Vector2(-.095,apron-.21),Vector2(-.095,seam+.21),
			Vector2(-.21,seam+.038),Vector2(-.19,seam),Vector2(-.085,seam-.17),
			Vector2(-.09,seam-.48),Vector2(-.07,seam-.57),Vector2(-.22,seam-.91),
			Vector2(-.12,seam-1.01),Vector2(-.076,seam-1.18),Vector2(-.11,-6.15),
			Vector2(-.04,-6.67),Vector2(.14,SEA_LEVEL+.08),Vector2(.14,SEA_LEVEL-.23)]:
			points.append(edge + dir*v.x + Vector3.UP*v.y)
		sections.append(points)
	var paint := ShaderMaterial.new()
	paint.shader = Coat
	_surface("LayerCake",_loft(sections,dyes),paint)



func _prop(kind: String, pos: Vector3, size: Vector3, tint: String, rotation: Basis = Basis.IDENTITY) -> void:
	if not _batches.has(kind):
		_batches[kind] = []
	var batch: Array = _batches[kind]
	batch.append(Transform3D(rotation * Basis.from_scale(size), pos))
	batch.append(Color(tint))


func _clear_for_grass(x: float, z: float, radius: float) -> bool:
	var q := Vector2(maxf(0., absf(x+2.9)-6.9), maxf(0., absf(z)-6.85))
	if absf(q.length()-10.) < 1.82 or radius < 7.05:
		return false
	if absf(x-.81*sin((radius-6.4)*.38)) < 1.24 or absf(z+2.2*smoothstep(6.7,9.2,-x)) < 1.24:
		return false
	var pos := Vector2(x,z)
	if pos.distance_squared_to(Geometry2D.get_closest_point_to_segment(pos,Vector2(-6.6,0.),Vector2(-11.,12.7))) < 1.24:
		return false
	if pos.distance_squared_to(Vector2(-11.,12.7)) < 6.25 or pos.distance_squared_to(Vector2(0.,-16.85)) < 7.29:
		return false
	for pad: Vector2 in PADS:
		if pos.distance_squared_to(pad) < 3.7:
			return false
	for box: AABB in Forts.BLOCKS:
		if x > box.position.x-.35 and x < box.end.x+.35 and z > box.position.z-.27 and z < box.end.z+.27:
			return false
	return true


func _flower(pos: Vector3, size: float, hue: String, tilt: Basis) -> void:
	for i in 5:
		var turn := tilt*Basis(Vector3.UP,i*TAU/5.)
		_prop("bud", pos+turn.z*.128*size, Vector3(.098,.058,.134)*size, hue, turn)
	_prop("bud",pos+tilt.y*.054*size, Vector3(.105,.079,.105)*size,"ffb43d",tilt)


func _meadow() -> void:
	# Small botanical groups at the footprint of a slope or on the verge.
	# Nothing with a trunk or a silhouette that could be mistaken for cover.
	for i in 288:
		var a := _random.randf_range(0.,TAU)
		var radius := _random.randf_range(RADIUS-3.8,RADIUS-1.2) if i < 84 else sqrt(_random.randf_range(52.,492.))
		var x := cos(a)*radius
		var z := sin(a)*radius
		if not _clear_for_grass(x,z,radius):
			continue
		var pos := Vector3(x,height_at(x,z),z)
		var slope := Vector2(height_at(x+.1,z)-pos.y,height_at(x,z+.1)-pos.y)
		if slope.length()>.045 or pos.y > 2.68:
			continue
		var up := Vector3(-slope.x,.1,-slope.y).normalized()
		var rot := Basis(Quaternion(Vector3.UP,up))*Basis(Vector3.UP,a*5.)
		var h := _random.randf_range(.074,.149)*(1.26 if i<84 else 1.)
		for j in [-1,0,1]:
			var b := rot*Basis(Vector3.BACK,float(j)*.83)
			var leaf := h*(.91 if j!=0 else 1.16)
			_prop("bud",pos+b.y*leaf*.65,Vector3(leaf*.41,leaf,leaf*.39),["56c894","b2e678","76da8d"][j+1],b)
		if i%5 == 0 or (i < 40 and i%2==0):
			_flower(pos+rot.x*.238+up*.073,_random.randf_range(.6,.92),["fff8dc","ff9479","fff6de","ffdb57"][i%4],rot*Basis(Vector3.RIGHT,.29))
	for i in 44:
		var a := TAU*i/44.+.026
		var dir := Vector3(cos(a),0.,sin(a))
		var pos := dir*(RADIUS+.045)
		pos.y = height_at(pos.x,pos.z)-.24
		var basis := Basis(Vector3.UP,-a)
		for j in [-1,0,1]:
			var b := basis*Basis(Vector3.RIGHT,float(j)*.76)*Basis(Vector3.BACK,-.29)
			_prop("leaf",pos+b.y*.24,Vector3(.17,.435,.168),["4db796","91de82","4bcaa0"][j+1],b)
		if i%3 == 1:
			_flower(pos+dir*.21+Vector3.UP*.26,1.26,"fff3dc",basis*Basis(Vector3.BACK,-1.14))


func _clouds() -> void:
	for i in 14:
		var a := TAU*(i+.3)/14.
		var base := Vector3(cos(a),0.,sin(a))*99.
		base.y = 9.7+4.2*sin(a*5.0)+_random.randf_range(-1.,2.7)
		var side := base.cross(Vector3.UP).normalized()
		var rot := Basis(side,Vector3.UP,side.cross(Vector3.UP))
		var s := _random.randf_range(.69,1.2)
		_prop("cloud",base,Vector3(12.,1.96,6.)*s,"ffffff",rot)
		_prop("cloud",base+side*6.*s+Vector3.UP*.79*s,Vector3(4.8,2.69,4.2)*s,"ffffff",rot)
		_prop("cloud",base-side*5.*s+Vector3.UP*s,Vector3(4.75,3.33,4.)*s,"ffffff",rot)
		_prop("cloud",base+Vector3.UP*2.7*s,Vector3(5.57,4.92,4.57)*s,"ffffff",rot)
		if i%2==0:
			_prop("cloud",base+side*17.*s+Vector3.UP*1.85,Vector3(3.44,1.1,3.1)*s,"ffffff",rot)


func _flush_scenery() -> void:
	for kind in _batches:
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.use_colors = true
		var ball := SphereMesh.new()
		ball.radius = 1.
		ball.height = 2.
		ball.radial_segments = 7 if kind=="bud" else (10 if kind=="leaf" else 15)
		ball.rings = 3 if kind=="bud" else (5 if kind=="leaf" else 8)
		instances.mesh = ball
		var batch: Array = _batches[kind]
		instances.instance_count = batch.size() >> 1
		for i in instances.instance_count:
			instances.set_instance_transform(i,batch[i*2])
			instances.set_instance_color(i,batch[i*2+1])
		var props := MultiMeshInstance3D.new()
		props.name = "Details_" + str(kind)
		props.multimesh = instances
		var material := ShaderMaterial.new()
		material.shader = Coat
		material.set_shader_parameter("cloud",kind=="cloud")
		props.material_override = material
		props.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(props)
	_batches.clear()


func _springboards() -> void:
	# One reusable inflatable shell and one depth-tested moving cue per pad.
	var profile := PackedVector2Array([
		# The launch surface shares the ground collision plane on landing.
		# Keep only a small depth offset above the grass inside the rim.
		Vector2(.001,.009), Vector2(.69,.008), Vector2(.82,.008), Vector2(.90,.009),
		Vector2(.947,.014), Vector2(1.0,.048), Vector2(1.08,.078), Vector2(1.17,.081),
		Vector2(1.232,.064), Vector2(1.283,.033), Vector2(1.269,-.016), Vector2(1.17,-.082)])
	var paint := PackedColorArray([
		Color("51dbda"),Color("22b8cd"),Color("138bb2"),Color("19539a"),Color("bd5446"),
		Color("f98440"),Color("ffbe55"),Color("ffb94e"),Color("ff8943"),Color("fa6244"),
		Color("cf4358"),Color("1b627c")])
	var sections: Array[PackedVector3Array] = []
	for i in 80:
		var a := TAU*i/80.
		var dir := Vector3(cos(a),0.,sin(a))
		var row := PackedVector3Array()
		for v in profile:
			row.append(dir*v.x+Vector3.UP*v.y)
		sections.append(row)
	var cushion := _loft(sections,paint)
	var vinyl := ShaderMaterial.new()
	vinyl.shader = preload("res://scripts/world/launch_cushion.gdshader")
	var sign_mesh := QuadMesh.new()
	sign_mesh.size = Vector2(1.19,1.2)
	var cue := ShaderMaterial.new()
	cue.shader = preload("res://scripts/world/launch_cue.gdshader")
	for i in PADS.size():
		var pad: Vector2 = PADS[i]
		var pos := Vector3(pad.x,height_at(pad.x,pad.y),pad.y)
		var launch := _surface("Cushion_%d" % i,cushion,vinyl)
		launch.position = pos
		launch.rotation.y = atan2(pad.x,pad.y)
		var icon := _surface("Lift_%d" % i,sign_mesh,cue)
		icon.position = pos+Vector3.UP*.97
		icon.extra_cull_margin = .25

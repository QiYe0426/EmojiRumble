extends MultiMeshInstance3D
## Bounded, world-space puffs. Trail samples use distance travelled, never
## the number of rendered frames. A hit stop or wall thus leaves no pile-up.
const Visuals = preload("res://scripts/fighter/hero_visual_registry.gd")
const COUNT := 432
const SPARKS := 144
const STEP := 0.34
const LAUNCH_LIFE := .62
const BOUNDS := AABB(Vector3(-62,-10,-62),Vector3(124,58,124))
const PAINT := """
shader_type spatial;
render_mode unshaded, fog_disabled;
varying vec3 world_n;
void vertex() {
	world_n = normalize(mat3(MODEL_MATRIX)*NORMAL);
}
void fragment() {
	float h = dot(normalize(world_n),normalize(vec3(-.24,.95,.36)));
	float shade = .034 + smoothstep(-.53,-.41,h)*.44 + smoothstep(-.04,.12,h)*.45;
	vec3 tint = mix(COLOR.rgb, vec3(1.0),shade);
	// A faint cool rim keeps overlapping round lobes legible against the sky.
	float rim = 1.-smoothstep(.04,.21,abs(dot(NORMAL,VIEW)));
	tint = mix(tint,COLOR.rgb,.24*rim);
	ALBEDO = OUTPUT_IS_SRGB ? tint : pow(tint,vec3(2.2));
}
"""

class Puff:
	var origin: Vector3
	var drift: Vector3
	var radius: float
	var age := 0.0
	var duration: float
	var tint: Color
	var flat: bool

class Wake:
	var last: Vector3
	var ttl: float
	var gap: float
	var hue: Color
	var big: bool
	var phase := 0.0
	var step := 0
	var distance := 0.0
	var color: Color

class Spark:
	var origin: Vector3
	var drift: Vector3
	var basis: Basis
	var duration := 0.0
	var age := 0.0
	var color: Color
	var ground: bool

var _puffs: Array[Puff] = []
var _wakes: Dictionary = {}
var _first := 0
var _rays: Array[Spark] = []
var _next := 0
var _glints := MultiMesh.new()

func clear_wake(id: int) -> void:
	_wakes.erase(id)


func _ready() -> void:
	var ball := SphereMesh.new()
	ball.radius = 1
	ball.height = 2
	ball.radial_segments = 10
	ball.rings = 6
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = PAINT
	ball.material = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = ball
	# Include all potential launch paths before the first non-empty draw.
	# At rest an empty batch otherwise risks being culled for an extra frame.
	multimesh.custom_aabb = BOUNDS
	multimesh.instance_count = COUNT
	multimesh.visible_instance_count = 0
	for i in COUNT:
		_puffs.append(Puff.new())
	# One extra draw for all ground crescents, grit and airborne streaks.
	var strokes := MultiMeshInstance3D.new()
	strokes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var prism := ArrayMesh.new()
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3.LEFT,Vector3.RIGHT,Vector3.UP*0.6,Vector3.BACK*0.6,
		Vector3.DOWN*0.6,Vector3.FORWARD*0.6])
	data[Mesh.ARRAY_INDEX] = PackedInt32Array([
		0,2,3, 0,3,4, 0,4,5, 0,5,2, 1,3,2, 1,4,3, 1,5,4, 1,2,5])
	prism.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.vertex_color_use_as_albedo = true
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	glow.render_priority = 3
	prism.surface_set_material(0,glow)
	_glints.transform_format = MultiMesh.TRANSFORM_3D
	_glints.use_colors = true
	_glints.mesh = prism
	_glints.custom_aabb = BOUNDS
	_glints.instance_count = SPARKS
	_glints.visible_instance_count = 0
	strokes.multimesh = _glints
	add_child(strokes)
	for i in SPARKS:
		_rays.append(Spark.new())

func clear_all() -> void:
	_wakes.clear()
	for puff in _puffs:
		puff.duration = 0.0
	multimesh.visible_instance_count = 0
	for s in _rays:
		s.duration = 0.0
	_glints.visible_instance_count = 0

func _ray(at: Vector3, drift: Vector3, along: Vector3, length: float, width: float, life: float, color: Color, ground: bool) -> void:
	var s := _rays[_next]
	_next = (_next + 1) % SPARKS
	var cross := along.cross(Vector3.UP if absf(along.y)<0.93 else Vector3.RIGHT).normalized()
	s.basis = Basis(along*length, cross.cross(along)*width, cross*width)
	s.origin = at
	s.drift = drift
	s.duration = life
	s.age = 0.0
	s.color = color
	s.ground = ground

func _emit(at: Vector3, drift: Vector3, r: float, life: float, color: Color, ground: bool) -> void:
	var puff := _puffs[_first]
	_first = (_first+1)%COUNT
	puff.origin = at
	puff.drift = drift
	puff.radius = r
	puff.duration = life
	puff.tint = color
	puff.flat = ground
	puff.age = 0

func plant(at: Vector3, direction: Vector3, size: float) -> void:
	# A dash throws its dust backwards, a landing throws it out to the sides.
	var radial := direction.is_zero_approx()
	var count := 12 if radial else 8
	var back := -Vector3(direction.x,0,direction.z).normalized()
	if back.is_zero_approx():
		back = Vector3.BACK
	for i in count:
		var phi := TAU*i/count if radial else lerpf(-1.20,1.20,i/7.0)
		var axis := Vector3(cos(phi),0,sin(phi)) if radial else back.rotated(Vector3.UP,phi)
		var r := size*(0.214+0.085*sin(i*2.38))
		var v := axis*(0.73+0.24*cos(i*4.61)) + Vector3.UP*(0.22+0.11*sin(i*2.41))
		_emit(at+axis*0.37+Vector3.UP*0.065,v*size,r,0.18+r*0.52,Color("bed0ec"),true)
		var tangent := axis.cross(Vector3.UP)
		var start := at + axis*0.43 + Vector3.UP*0.105
		if radial:
			# Broken, expanding pressure ring with independently flying chips.
			_ray(start,axis*size*1.42,tangent,0.33*size,0.123*size,0.225,Color("d7faff"),true)
		if i%2==0:
			var drift := (axis*1.39+Vector3.UP*(0.28+0.17*cos(phi*4)))*size
			_emit(start+tangent*0.13,drift,0.095*size,0.31,Color("89b7eb"),false)
			_ray(start,drift*1.17,drift.normalized(),0.19*size,0.092*size,0.24,Color("ffe089"),true)
	if not radial:
		# Twin rails fork behind the heels, leaving the aiming sector clear.
		for i: int in [-2,-1,1,2]:
			var axis := back.rotated(Vector3.UP,0.17*i)
			var start := at+back.cross(Vector3.UP)*0.18*i+Vector3.UP*0.126
			var inner: bool = absi(i)==1
			_ray(start+axis*0.36,axis*size*1.27,axis,size*(0.82 if inner else 0.50),
				size*(0.09 if inner else 0.055),0.19,Color.WHITE if inner else Color("84eaff"),true)

func launch(id: int, at: Vector3, skin: int, fatal: bool) -> void:
	var w := Wake.new()
	w.last = at
	w.ttl = .92 if fatal else LAUNCH_LIFE
	w.big = fatal
	w.gap = .41 if fatal else STEP
	var puff_hue := Visuals.get_visual(skin).puff_hue
	w.color = puff_hue
	w.hue = Color("b4c9e5").lerp(puff_hue,.28 if fatal else .16)
	_wakes[id] = w

func flight_scale(id: int) -> float:
	# Only recoil that actually sent the fighter flying should shrink it.
	# A wall or frozen snapshot cannot make a stationary body vanish.
	var w: Wake = _wakes.get(id)
	if not w or w.big:
		return 1.
	return 1.-.35*smoothstep(.36,3.8,w.distance)*smoothstep(.0,.25,w.ttl)

func trace(id: int, point: Vector3, dt: float) -> void:
	var w: Wake = _wakes.get(id)
	if not w:
		return
	w.ttl -= dt
	var offset := point-w.last
	var distance := offset.length()
	if w.ttl<=0 or distance>7.0:
		_wakes.erase(id)
		return
	if distance<w.gap:
		return
	var axis := offset/distance
	var lateral := Vector3(axis.z,0,-axis.x).normalized()
	if lateral.is_zero_approx():
		lateral = Vector3.RIGHT
	var vertical := axis.cross(lateral)
	while distance>=w.gap:
		w.distance += w.gap
		var swell := .72 + .28*smoothstep(.0,2.3,w.distance)
		var taper := 1.-.64*smoothstep(2.,23.,w.distance) if w.big else .94
		var r := (.53 if w.big else .38)*swell*taper*(1.0+.21*sin(w.phase))
		var drift := Vector3.UP*(.49+.18*cos(w.phase))+lateral*(.19*sin(w.phase)) - axis*.28
		var life := .83 if w.big else .58
		var side := lateral*cos(w.phase)+vertical*sin(w.phase)
		# The central puffs overlap. Smaller lobes roll out of the slipstream.
		var origin := w.last + side*r*.29 - axis*(.34*taper)
		_emit(origin,drift+side*.10,r,life,w.hue,false)
		if w.big or w.step%2==0:
			_emit(origin+side*r*.79,drift+side*.53,r*.73,life*.83,w.hue.lightened(.16),false)
		if w.big and w.step%2==1:
			_emit(origin-side*r*.83,drift-side*.85,r*.54,life*.91,w.hue.lightened(.31),false)
		# A coloured streak and a narrower hot edge break from each puff.
		var start := w.last + side*r*(2.0 if w.big else 1.34) - axis*r
		var spread := side*r*1.67-axis*r*0.78
		var line := (axis-side*0.16).normalized()
		if w.step%3==0:
			_ray(start,spread,line,r*1.84,r*.27,life*.48,w.color,false)
			_ray(start+side*r*.18,spread,line,r*1.37,r*.10,life*.46,Color.WHITE,false)
		w.last += axis*w.gap
		distance -= w.gap
		w.phase += 2.39
		w.step += 1

func advance(dt: float, camera: Camera3D) -> void:
	var count := 0
	for p in _puffs:
		if p.age>=p.duration:
			continue
		var t := p.age/p.duration
		p.age += dt
		var q := 1.0-(1.0-t)*(1.0-t)
		var pos := p.origin+p.drift*q+Vector3.UP*(0.15*t*t)
		var visibility := smoothstep(1.65,3.60,pos.distance_to(camera.position))
		var r := p.radius*(0.6+0.40*smoothstep(0,0.19,t))*(1.0-smoothstep(0.25,1.0,t))*visibility
		if r<0.009:
			continue
		var shape := Vector3(1.22,0.72,1.22) if p.flat else Vector3.ONE
		multimesh.set_instance_transform(count,Transform3D(Basis.from_scale(shape*r),pos))
		multimesh.set_instance_color(count,p.tint)
		count += 1
	multimesh.visible_instance_count = count
	count = 0
	for s in _rays:
		if s.age>=s.duration:
			continue
		var t := s.age/s.duration
		s.age += dt
		var pos := s.origin+s.drift*t*(2.0-t)
		var opacity := smoothstep(1.8,3.55,pos.distance_to(camera.position))*(1.0-smoothstep(0.26,1.0,t))
		if opacity<0.03:
			continue
		var scale_factor := 0.49+0.51*smoothstep(0.0,0.31,t) if s.ground else 1.0-0.62*t
		_glints.set_instance_transform(count,Transform3D(s.basis.scaled(Vector3.ONE*scale_factor),pos))
		_glints.set_instance_color(count,Color(s.color,opacity*0.85))
		count += 1
	_glints.visible_instance_count = count

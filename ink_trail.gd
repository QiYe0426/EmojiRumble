extends MeshInstance3D
## One world-space ribbon batch for every fighter. A sweep is born at the
## shoulder, follows the outbound glove, then dries in place on retraction.

const PALETTE := [
	Color("ffcb23"), Color("aa5bf4"), Color("ff5540"),
	Color("48c7fa"), Color("95db39"), Color("ff77aa"),
]
const MAX_SWEEPS := 18
const BRUSH := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;

// Noise coordinates are attached to the stroke, so its bristles do not swim
// when a fighter moves or the camera pans. UV2.x selects the mark type.
float grain(vec2 p) {
	vec3 a = fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	a += dot(a,a.yzx+33.33);
	return fract((a.x+a.y)*a.z);
}
float wash(vec2 p) {
	vec2 f = fract(p);
	f = f*f*(3.-2.*f);
	vec2 i = floor(p);
	return mix(mix(grain(i),grain(i+vec2(1.,0.)),f.x),
	           mix(grain(i+vec2(0.,1.)),grain(i+1.),f.x),f.y);
}
float edge(float d, float aa) {
	return smoothstep(-aa,aa,d);
}
void fragment() {
	float s = UV2.y;
	vec2 p = UV*2.-1.;
	float aa = clamp(fwidth(p.y)*.54,.006,.21);
	float alpha = 0.;
	vec3 paper = vec3(.996,.946,.811);
	vec3 ink = vec3(.027,.045,.097);
	vec3 dye = mix(ink,vec3(.105,.145,.25),.29);
	if (UV2.x < .5) {
		float t = UV.x;
		float end = 1.-t;
		float v = p.y + .049*sin(t*8.+s)+.023*sin(t*15.-s);
		float hair = wash(vec2(5.*t+s, v*31.));
		float fibre = wash(vec2(t*3.5+14.,v*13.+s*24.));
		float fleck = grain(floor(vec2(t*151.+s,v*43.)));
		float press = (.09+.91*smoothstep(-.09,.54,t))*smoothstep(.0,.23,end);
		float spread = .10 + press*.90;
		// Wet belly and torn, striated tail. Individual hairs run out at
		// different distances. Blank channels let the arena show through.
		float rag = (hair-.5)*.114 + (fibre-.5)*.23 + (fleck-.5)*.065;
		float d = press*.69 + rag - abs(v);
		float body = edge(d,aa);
		body *= smoothstep(-.08,.11,t-(1.-hair)*.21);
		body *= 1.-.78*smoothstep(.69,.87,hair+.21*(1.-press));
		float line = v + .055*sin(10.*t+s);
		float split = min(abs(line-.20*spread),abs(line+.31*spread)-.016);
		body *= 1.-edge((.017+.05*fibre)*press-split,aa)*.87;
		float bristle = max(.049*press - abs(v-.718*spread-.081*end),
		                    .038*press - abs(v+.746*spread+.088*end));
		bristle = max(bristle,.026*press-abs(v-.872*spread-.117*end));
		bristle = max(bristle,.027*press-abs(v+.89*spread+.147*end));
		float dry = edge(bristle+.102*(hair-.51),aa)*smoothstep(.11,.39,t+fibre*.21);
		dry *= smoothstep(.10,.39,hair+.27*fleck);
		dye = mix(ink,vec3(.139,.176,.278),fibre*.68+fleck*.21);
		float light = edge((.028+.056*hair)*press-abs(line+.298*spread),aa);
		light = max(light,.89*edge(.029*press-abs(v-.626*spread),aa)*smoothstep(.15,.52,t));
		dye = mix(dye,paper,light);
		alpha = max(max(body,dry),light)*smoothstep(.0,.055,t)*smoothstep(.0,.045,end);
		// The hot edge is continuous at the tip and breaks into bristles
		// at the wrist. The fighter's colour separates it from the ink.
		float ridge = abs(v+.42*spread-.065*sin(t*4.3));
		float flare = edge(.32*press-ridge+.024*hair,aa)*smoothstep(.03,.39,t);
		float gleam = edge(.155*press-ridge,aa)*smoothstep(.07,.48,t);
		dye = mix(dye,mix(COLOR.rgb,vec3(1.),.24),flare);
		dye = mix(dye,vec3(1.,.99,.92),gleam);
		alpha = max(alpha,flare*smoothstep(.0,.04,end));
	} else if (UV2.x < 1.5) {
		// Ghost knuckle. A broken, pressure-sensitive outer ink contour and
		// the smaller warm crescent give it the volume of the round glove.
		float r = length(p);
		float a = atan(p.y,p.x+.00001);
		float grit = wash(vec2(a*9.+s,3.*r));
		float rim = .79+.038*sin(5.*a+s)+.054*(grit-.5);
		float ring = edge(.105+.055*sin(a+s)-abs(r-rim),aa);
		float fringe = edge(.026-abs(r-rim-.127),aa)*smoothstep(.33,.62,grit);
		float glow = edge(.074-abs(length(p-vec2(.052,.086))-.556),aa)*smoothstep(.1,.54,p.y);
		float face = edge(rim-r,aa)*(.65+.14*p.y);
		dye = mix(vec3(.15,.19,.30),COLOR.rgb,.65+.19*p.y);
		dye = mix(dye,ink,max(ring,fringe));
		dye = mix(dye,paper,glow);
		alpha = max(max(face,glow),max(ring,fringe)*smoothstep(.04,.35,grit));
	} else if (UV2.x < 3.5) {
		float radius = 1.-p.x*p.x - pow(abs(p.y)*(1.2-.60*p.x),2.);
		alpha = edge(radius-.18+.16*sin(s+7.*p.y),aa*1.8);
		dye = mix(ink,paper,step(2.5,UV2.x));
	} else {
		// A tapered white blade, coloured underpainting and a second
		// splinter of light all share one narrow strip of geometry.
		float t = UV.x;
		float side = UV2.x < 4.5 ? 1. : -1.;
		float v = p.y*side + .09*sin(t*7.+s);
		float w = max(0.,sin(PI*t))*(.38+.94*t);
		float split = abs(v+.30*w+.20*(1.-t));
		float shadow = edge(.59*w-abs(v-.045),aa);
		float heat = edge(.43*w-abs(v+.078*w),aa);
		float white = edge(.22*w-abs(v+.18*w),aa);
		float scratch = edge(.073*w-abs(split-.52),aa)*smoothstep(.12,.57,t);
		float glint = max(white,scratch);
		dye = mix(ink,COLOR.rgb,heat);
		dye = mix(dye,vec3(1.,.996,.924),glint);
		alpha = max(shadow,glint)*smoothstep(0.,.06,w);
	}
	ALBEDO = OUTPUT_IS_SRGB ? dye : pow(dye,vec3(2.2));
	ALPHA = COLOR.a*alpha;
}
"""

class Sweep:
	var id: int
	var start: Vector3
	var tip: Vector3
	var aim: Vector3
	var bend: Vector3
	var hand: int
	var heavy: bool
	var age := 0.0
	var peak := 0.0
	var phase: float
	var tint: Color
	var frame: int

var local_id := -1
var _mesh := ImmediateMesh.new()
var _strokes: Array[Sweep] = []
var _current := {}
var _heads := {}
var _frame := 0
var _view := Vector3.BACK
var _right := Vector3.RIGHT
var _up := Vector3.UP


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	mesh = _mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = BRUSH
	material_override = mat


func clear_all() -> void:
	_strokes.clear()
	_current.clear()
	_heads.clear()
	_mesh.clear_surfaces()
	_frame = 0


func sample(id: int, base: Vector3, tip: Vector3, facing: Vector3, hand: int,
		extension: float, heavy: bool, dt: float, arc: Vector3, head: Vector3, skin: int = -1) -> void:
	_heads[id] = head
	if extension < .075:
		_current.erase(id)
		return
	if not base.is_finite() or not tip.is_finite() or not facing.is_finite():
		return
	var span := base.distance_squared_to(tip)
	if span < .064 or span > 49.0:
		return
	var stroke: Sweep = _current.get(id)
	if not stroke or stroke.hand != hand or stroke.frame < _frame - 1:
		# Build the complete arc even if the first combat tick already put the
		# fist at full reach. Holding on impact does not repeatedly emit ink.
		stroke = Sweep.new()
		stroke.id = id
		stroke.start = base
		stroke.tip = tip
		stroke.hand = hand
		stroke.aim = Vector3(facing.x,0.,facing.z).normalized()
		if stroke.aim.is_zero_approx():
			stroke.aim = Vector3.FORWARD
		stroke.bend = Vector3(stroke.aim.z,0,-stroke.aim.x)*arc.x + Vector3.UP*arc.y + stroke.aim*arc.z
		stroke.phase = fposmod(id*1.739 + _frame*.837 + hand*.52,TAU)
		stroke.tint = PALETTE[posmod(skin if skin >= 0 else id,PALETTE.size())]
		if _strokes.size() == MAX_SWEEPS:
			_strokes.pop_front()
		_strokes.append(stroke)
		_current[id] = stroke
	elif extension > stroke.peak:
		# A charged windup can outlast the whole trail. Keep drawing through
		# extension, then let it dry during contact and return.
		stroke.tip = tip
		stroke.age = minf(stroke.age,0.022)
	elif extension>=.999:
		# Contact may move during hit-stop as the struck face compresses.
		stroke.tip = tip
	elif stroke.age < .07 and extension >= stroke.peak - .01:
		stroke.tip = stroke.tip.lerp(tip,1.-exp(-maxf(dt,0.)*48.))
	stroke.frame = _frame
	stroke.heavy = stroke.heavy or heavy
	stroke.peak = maxf(extension,stroke.peak)


func advance(dt: float, camera: Camera3D) -> void:
	_frame += 1
	if _mesh.get_surface_count():
		_mesh.clear_surfaces()
	if _strokes.is_empty():
		return
	var drawing := false
	for i in range(_strokes.size()-1,-1,-1):
		var s := _strokes[i]
		var remote := local_id >= 0 and local_id != s.id
		var duration := .111 if remote else (.215 if s.heavy else .157)
		if s.age >= duration:
			_strokes.remove_at(i)
			continue
		var t := s.age/duration
		s.age += maxf(0.,dt)
		if not camera:
			continue
		var eye := camera.global_position-s.start.lerp(s.tip,.5)
		var dist := eye.length()
		# Near-camera strokes vanish before they can cover the viewport.
		if dist < 1.6 or (remote and (dist > 11.0 or dist < 3.3)) or camera.is_position_behind(s.tip) and camera.is_position_behind(s.start):
			continue
		if not drawing:
			_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			_right = camera.global_basis.x
			_up = camera.global_basis.y
			drawing = true
		_view = eye/dist
		_draw_stroke(s,t,dist,remote)
	if drawing:
		_mesh.surface_end()


func _clearance(offset: Vector3) -> float:
	# Fade only the part of a stroke that would obscure its owner's face
	# when the camera sees an overhand or a hook from the side.
	return 0.03+0.97*smoothstep(0.36,0.91,offset.slide(_view).length())


func _draw_stroke(s: Sweep, t: float, dist: float, remote: bool) -> void:
	var head: Vector3 = _heads[s.id]
	var side := Vector3(s.aim.z,0,-s.aim.x)*s.hand
	var length := s.start.distance_to(s.tip)
	var pressure := clampf(length*.67,.41,1.)
	var alpha := (1.-smoothstep(.28,1.,t))*smoothstep(1.18,2.66,dist)*pressure
	alpha *= .44*(1.-smoothstep(7.,11.,dist)) if remote else .95
	var scale := (.71 if s.heavy else .47)*sqrt(pressure)*(1.-.57*t*t)
	if remote:
		scale *= .68
	# Clip the same parametric arc as the glove at its current extension.
	# Subtract the tip's offset once so the ribbon ends exactly on the hand.
	var bend := s.bend*(1.+.14*t)
	var phase := PI*s.peak
	var start := s.start - s.aim*.16 + side*.034
	var path := s.tip - start - bend*sin(phase)
	var drift := s.aim*(.24*t) - Vector3.UP*(.16*t*t)
	start += drift
	var tail := .82*t*t
	var far := dist > 15.0
	var segments := 7 if remote or far else 14
	var prev_a := Vector3.ZERO
	var prev_b := Vector3.ZERO
	var across := _right
	_mesh.surface_set_uv2(Vector2(0.,s.phase))
	for i in segments+1:
		var u := float(i)/segments
		var k := lerpf(tail,1.,u)
		var p := start + path*k + bend*sin(phase*k)
		var tangent := path + bend*(phase*cos(phase*k))
		var n := _view.cross(tangent)
		if n.length_squared() > .0064:
			n = n.normalized()
			if i > 0 and n.dot(across) < 0:
				n = -n
			across = n
		var broad := scale*(.72+.28*smoothstep(.04,.36,k))*(1.-.49*smoothstep(.73,1.,k))
		var a := p-across*broad
		var b := p+across*broad
		if i > 0:
			_mesh.surface_set_color(Color(s.tint,alpha*_clearance((prev_a+prev_b+a+b)*0.25-head)))
			_patch(prev_a,prev_b,a,b,float(i-1)/segments,u)
		prev_a = a
		prev_b = b
	# The outer blades peel away from the wet brush as it dissipates.
	# Short, distant and remote strikes use fewer strips in the same batch.
	if not far and (not remote or s.heavy) and s.peak>.17:
		var strength := smoothstep(.17,.68,s.peak)*alpha
		var offset := side.slide(_view)+_up*.25
		if offset.length_squared()<.20:
			offset = _up
		offset = offset.normalized()
		_blade(s,head,start,path,bend,phase,tail,scale,offset,t,strength,1.)
		if not remote and s.heavy:
			_blade(s,head,start,path,bend,phase,tail,scale,-offset,t,strength*.84,-1.)
	if remote:
		return
	var count := 3 if s.heavy else 2
	for i in count:
		var k := .23+i*(.235 if s.heavy else .32) + .12*t
		var position3 := start+path*k+bend*sin(phase*k)
		var r := (.222+.132*k)*sqrt(pressure)*(1.-.41*t)* (1.23 if s.heavy else 1.)
		var fade := (.44+.29*k)*alpha*(1.-smoothstep(k*.4,k+.25,t))
		_mark(position3,_right*r,_up*r,1.,s.phase+i,Color(s.tint,fade*_clearance(position3-head)))
	var spots := 4 if far else (14 if s.heavy else 8)
	for i in spots:
		var seed := s.phase + i * 2.39996
		var k := .5+.425*sin(seed*1.71)
		var ray := (_right*cos(seed)+_up*sin(seed))
		var scatter := (.69*scale+.19*cos(seed*4.6)+t*(.61+.23*sin(seed*2.1)))*pressure
		var center := start+path*k+bend*sin(k*phase)+ray*scatter-Vector3.UP*t*t*.31
		var r := (.019+.031*(.5+.5*sin(seed*3.)))*sqrt(pressure)*(1.-t*.49)
		var axis := (_view.cross(path).cross(_view)+ray*.9).normalized()
		var span := r*(1.34+1.62*k)*(1.5 if i%3==1 else 1.)
		_mark(center,axis*span,_view.cross(axis)*r,3. if i%3==1 else 2.,seed,Color(s.tint,alpha*_clearance(center-head)))


func _blade(s: Sweep, head: Vector3, start: Vector3, path: Vector3, bend: Vector3,
		phase: float, tail: float, size: float, offset: Vector3, t: float, alpha: float, sign_x: float) -> void:
	if alpha<.03:
		return
	var outer := sign_x>0.
	var first := minf(.85,tail+(.0 if outer else .17))
	var last := .96 if outer else .86
	if first>=last-.04:
		return
	var prev_a := Vector3.ZERO
	var prev_b := Vector3.ZERO
	var across := Vector3.ZERO
	var wing := offset*size*(1.27+.65*t if outer else .94+.48*t)
	var width := size*(.38 if outer else .28)
	_mesh.surface_set_uv2(Vector2(4. if outer else 5.,s.phase))
	const STEPS := 10
	for i in STEPS+1:
		var u := float(i)/STEPS
		var k := lerpf(first,last,u)
		var p := start+path*k+bend*sin(phase*k)+wing*(sin(PI*k)+.39*(1.-k))
		var tangent := path+bend*(phase*cos(phase*k))+wing*(PI*cos(PI*k)-.39)
		var n := _view.cross(tangent)
		if n.length_squared()>.005:
			n = n.normalized()
			across = -n if n.dot(across)<0. else n
		var a := p-across*width
		var b := p+across*width
		if i>0:
			_mesh.surface_set_color(Color(s.tint,alpha*_clearance((a+b+prev_a+prev_b)*.25-head)))
			_patch(prev_a,prev_b,a,b,float(i-1)/STEPS,u)
		prev_a = a
		prev_b = b


func _mark(center: Vector3,x: Vector3,y: Vector3,kind: float,phase: float,tint: Color) -> void:
	if tint.a < .012:
		return
	_mesh.surface_set_color(tint)
	_mesh.surface_set_uv2(Vector2(kind,phase))
	_patch(center-x-y,center-x+y,center+x-y,center+x+y,0.,1.)


func _patch(a: Vector3,b: Vector3,c: Vector3,d: Vector3,u: float,v: float) -> void:
	_mesh.surface_set_uv(Vector2(u,0))
	_mesh.surface_add_vertex(a)
	_mesh.surface_set_uv(Vector2(u,1))
	_mesh.surface_add_vertex(b)
	_mesh.surface_set_uv(Vector2(v,0))
	_mesh.surface_add_vertex(c)
	_mesh.surface_set_uv(Vector2(v,0))
	_mesh.surface_add_vertex(c)
	_mesh.surface_set_uv(Vector2(u,1))
	_mesh.surface_add_vertex(b)
	_mesh.surface_set_uv(Vector2(v,1))
	_mesh.surface_add_vertex(d)

extends Node3D
## Outside observers see a solid rotating wind wall. The depth overlay
## handles only surface tint, the footprint and the limited view from inside.
const Game=preload("res://scripts/sim/match.gd")

const WIND:="""
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
uniform float elapsed;
uniform float power;
uniform float opacity;
uniform float radius;
uniform bool exterior;
varying float azimuth;
varying float height;
varying float stream;

void vertex(){
	// The column, broken helices, perimeter wind and orbiting shards
	// share one surface. Only the elapsed time has to change each frame.
	height=UV.y;
	stream=UV2.x;
	float h=height;
	float a=UV.x*TAU-elapsed*(2.4-1.12*h);
	float spin=(h*1.55-h*h*.47)*TAU;
	float r=.52+1.54*h+radius*.62*h*h;
	float y=14.3*h-1.48;
	if (stream>.5 && stream<1.5){
		r+=.92+1.26*h;
		a+=spin*.23;
	} else if(stream>1.5 && stream<2.5){
		r=radius*(.985+.015*h);
		y=h*9.-2.;
		a=UV.x*TAU-elapsed*.84+spin*.13;
	} else if(stream>2.5){
		// Debris starts wide at ground level and winds inwards before
		// flaring out again near the mouth of the funnel.
		h=fract(UV.y+elapsed*(.23+.17*UV.x));
		float spread=fract(UV.x*53.);
		r=1.+(1.+spread*3.)+(1.-h)*(1.-h)*spread*7.+radius*.70*h*h;
		y=.05+pow(h,1.8)*12.;
		a=UV.x*TAU*3.-elapsed*1.27-h*TAU;
		height=h;
	}
	azimuth=UV.x*TAU;
	vec2 drift=vec2(sin(elapsed*1.2+h*6.),cos(elapsed*1.4+h*5.))*(.17+1.2*h);
	if(stream>1.5 && stream<2.5){
		drift=vec2(0.);
		y+=sin(a*4.+h*3.)*.38;
	} else if(stream<1.5){
		r*=1.+sin(a*3.+spin-elapsed)*.055+cos(a*5.+h*7.+elapsed*.8)*.045;
		y+=sin(a*3.+h*5.+elapsed*2.)*.43*h;
	}
	r*=stream>1.5?1.:.5+.5*power;
	vec3 axis=vec3(cos(a),0.,sin(a));
	vec3 offset=vec3(0.);
	if(stream>2.5){
		float rot=h*14.+UV.x*43.;
		vec3 tangent=vec3(-axis.z,0.,axis.x);
		offset=tangent*VERTEX.x+vec3(0.,VERTEX.x*.31+VERTEX.y*cos(rot),0.)+axis*VERTEX.y*sin(rot);
	}
	VERTEX=axis*r+vec3(drift.x,y*(.45+.55*power),drift.y)+offset;
}

void fragment(){
	float h=height;
	float a=azimuth;
	float ripple=sin(a*3.+h*11.)*.067+sin(a*7.-h*8.)*.028;
	float band=fract(h*5.2+a*.318309886+ripple);
	float tip=smoothstep(-.5,.95,sin(a*3.+h*6.+elapsed*.65));
	float edge=smoothstep(.91,.99,band);
	vec3 ink=vec3(.023,.009,.057);
	vec3 plum=vec3(.22,.065,.38);
	vec3 glow=vec3(.73,.44,1.);
	vec3 color=mix(ink,plum,.08+.6*smoothstep(.62,.98,band)*tip);
	float alpha=.97;
	if(stream>.5 && stream<1.5){
		float curve=fract(h*3.6+a*.318309886+ripple*.32);
		float width=.19*tip;
		float tail=1.-smoothstep(width,width+.018,abs(curve-.45));
		float accent=1.-smoothstep(.005,.015+.009*tip,abs(curve-.45-width-.045));
		alpha=(tail*.94+accent*.87)*tip;
		color=mix(mix(ink,plum,smoothstep(.38,.64,curve)),glow,accent);
	} else if(stream>2.5){
		color=mix(ink,glow,step(.46,fract(a*88.)));
		alpha=.95;
	} else if(stream>1.5){
		float wind=fract(h*3.+a*.47746483+.11*sin(a*4.+h*4.));
		float tail=1.-smoothstep(.0,.026+.081*tip,abs(wind-.5));
		float accent=1.-smoothstep(.0,.018,abs(wind-.61));
		alpha=(tail*.57+accent*.77)*tip;
		color=mix(ink,glow,accent);
	} else {
		color+=glow*edge*tip*.43;
	}
	// The caster can see through the central column, even at arm's length.
	float near=smoothstep(.35,3.2,length(VERTEX));
	// On the outside, the solid wall carries its own streaks. The separate
	// perimeter ribbons must not sweep across the local fighter's face.
	if(exterior && stream>1.5 && stream<2.5) alpha=0.;
	ALBEDO=color;
	ALPHA=alpha*power*opacity*near*(1.-smoothstep(.93,1.,h))*smoothstep(.0,.07,h);
}
"""

# A depth-tested wind wall in world space. The shared mesh closes
# over the roof of the storm. Only the local chase camera needs clearance.
const SHELL:="""
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_always, fog_disabled;
uniform float radius;
uniform float elapsed;
uniform vec2 player;
varying vec3 flow_pos;

void vertex(){
	vec2 axis=UV;
	vec2 eye=CAMERA_POSITION_WORLD.xz-MODEL_MATRIX[3].xz;
	// Pull the nearest arc inside the camera boom, including when both
	// endpoints are outside and the boom cuts across a short chord.
	float extent=radius;
	for(int i=0;i<=6;i++){
		float t=float(i)/6.;
		vec2 point=mix(player,eye,t);
		float d=length(point);
		float lateral=length(axis*d-point);
		float clearance=mix(1.75,1.05,t);
		float inset=max(0.,radius+clearance-d);
		extent=min(extent,radius-inset*(1.-smoothstep(2.,6.+inset*.55,lateral)));
	}
	VERTEX.xz*=max(.12,extent/radius);
	flow_pos=VERTEX;
}

void fragment(){
	vec2 q=flow_pos.xz;
	float r=length(q);
	float u=atan(q.y,q.x+.00001)+elapsed*.82;
	float h=flow_pos.y+(radius-r)*.68;
	float curl=.32*sin(3.*u+h*.78)+.14*sin(7.*u-h*1.32+elapsed);
	float flow=h+curl+.09*sin(12.*u+h*2.3);
	float bands=.5+.5*cos(flow*3.3-u*4.);
	float streak=.5+.5*sin(flow*8.4-u*7.+.35*sin(u*3.+elapsed));
	float gust=smoothstep(-.7,.9,sin(u*5.+flow*1.25));
	float glint=smoothstep(.92,1.,streak)*gust*smoothstep(.36,.99,bands);
	float thread=sin(flow*19.-u*17.+sin(flow*4.+u*3.));
	glint+=smoothstep(.9,1.,thread)*smoothstep(.6,1.,bands)*(.42-.31*gust);
	vec3 ink=vec3(.041,.018,.092);
	vec3 plum=vec3(.28,.1,.46);
	vec3 edge=vec3(.78,.55,1.);
	vec3 wind=mix(ink,plum,bands*bands*(.28+.47*gust)+.1*streak);
	float lip=1.-smoothstep(0.,.7,abs(flow_pos.y-.2+curl*.18));
	wind+=edge*(glint*.56+lip*(.22+.24*gust));
	ALBEDO=mix(ink,wind,smoothstep(.2,2.6,r));
	// Draw after the footprint has sampled terrain depth, but write depth
	// before the transparent streamers, particles and skill effects.
	ALPHA=1.;
}
"""

const HAZE:="""
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, depth_test_disabled, fog_disabled;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 fields[6];
uniform int count;
uniform vec3 origin;
uniform float radius;
uniform float sight;
uniform float landing_sight;
uniform float island;
uniform float elapsed;
uniform bool blinded;
uniform bool immune;
uniform int exterior;
uniform vec3 body;
void vertex(){
	POSITION=vec4(VERTEX.xy,1.,1.);
}
void fragment(){
	float depth=textureLod(depth_texture,SCREEN_UV,0.).r;
	vec3 ndc=vec3(SCREEN_UV,depth)*2.-1.;
	#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
		ndc.z=depth;
	#endif
	vec4 world=INV_VIEW_MATRIX*INV_PROJECTION_MATRIX*vec4(ndc,1.);
	vec3 p=world.xyz/max(world.w,.00001);
	vec3 delta=p-origin;
	// Measure from a capsule around the player, never from the camera.
	float dist=length(vec3(delta.x,max(0.,abs(delta.y-.92)-.92),delta.z));
	float fog=blinded?smoothstep(sight-.82,sight,dist):0.;
	// Keep the landing area readable even at the peak of a double jump.
	// Outside storm walls still take precedence over this opening.
	if(blinded && delta.y<0.){
		fog=min(fog,smoothstep(landing_sight-.45,landing_sight,length(delta.xz)));
	}
	vec2 screen=SCREEN_UV-vec2(.5,.54);
	screen.x*=VIEWPORT_SIZE.x/VIEWPORT_SIZE.y;
	float len=length(screen);
	vec3 dark=vec3(.034,.016,.077);
	if(fog>0.){
		float spin=atan(screen.y,screen.x+.00001)*3.+len*7.+elapsed*1.19;
		float wavy=.55+.24*sin(spin)+.19*sin(spin*3.+sin(elapsed*1.7-len*10.)*1.5);
		float lip=smoothstep(.955,1.,sin(spin*4.+len*21.));
		float mist=smoothstep(.46,.85,wavy)*(.49+.34*lip);
		dark+=vec3(.127,.045,.203)*(wavy+mist)*smoothstep(.04,.48,len)*(1.-smoothstep(.4,1.2,len));
	}
	float rim=0.;
	float fill=0.;
	float ripple=0.;
	float shadow=0.;
	// The visible ground stripe always marks the exact gameplay radius.
	// Only tint exposed interior surfaces, never the player at the lip.
	if(fog<1. && p.y<8.){
		float dy=p.y-body.y;
		float on_body=smoothstep(.025,.18,dy)*(1.-smoothstep(2.5,3.,dy));
		float protect=1.-on_body*(1.-smoothstep(1.2,1.7,distance(p.xz,body.xz)));
		bool on_land=p.y> -1.5 && p.y<6.2 && length(p.xz)<island;
		for(int i=0;i<6;i++){
			if(i>=count)break;
			float d=length(p.xz-fields[i].xy);
			if((exterior & (1<<i))!=0){
				shadow=max(shadow,protect*(1.-smoothstep(radius-.75,radius,d)));
			}
			if(!on_land) continue;
			float arc=1.-smoothstep(.035,.14,abs(d-radius));
			// Let the opening pulse die at the rim, not park outside it.
			float shock=(1.-smoothstep(.85,1.,fields[i].z))*(1.-smoothstep(.0,.62,abs(d-radius*fields[i].z)));
			ripple=max(ripple,shock*fields[i].w);
			rim=max(rim,fields[i].w*arc);
			float whirl=(1.-smoothstep(1.,6.,d))*(.83+.17*sin(d*4.+elapsed*4.));
			fill=max(fill,fields[i].w*(.3+.67*whirl)*(1.-smoothstep(radius-.5,radius,d)));
		}
		rim*=protect;
		ripple*=protect;
		fill*=protect;
	}
	if(shadow>fog){
		float drift=.5+.5*sin(p.x*2.1+p.z*3.6+elapsed*4.);
		dark+=vec3(.058,.016,.09)*drift*shadow;
		fog=shadow;
	}
	vec3 tone=mix(vec3(.07,.021,.11),vec3(.83,.59,1.),max(rim,ripple));
	// Keep nearby fighters readable even right in the central funnel.
	float weight=max(fill*(blinded?.16:(immune?.44:.88)),max(rim*.88,ripple*.69));
	// Full opacity beyond the limit hides bright skills and silhouettes too.
	float a=weight*(1.-fog)+fog;
	ALBEDO=mix(tone,dark,fog/max(a,.00001));
	ALPHA=a;
}
"""

var _funnel:Array[MeshInstance3D]=[]
var _walls:Array[MeshInstance3D]=[]
var _screen:=MeshInstance3D.new()
var _haze:=ShaderMaterial.new()
var _fields:=PackedVector4Array()
var _elapsed:=0.

func _ready() -> void:
	var shader:=Shader.new()
	shader.code=WIND
	var mesh:=_surface()
	var shell:=Shader.new()
	shell.code=SHELL
	var canopy:=_wall_mesh()
	_fields.resize(Game.COUNT)
	for i in Game.COUNT:
		var paint:=ShaderMaterial.new()
		paint.shader=shader
		paint.set_shader_parameter("radius",Game.VORTEX_RADIUS)
		var wind:=MeshInstance3D.new()
		wind.mesh=mesh
		wind.material_override=paint
		wind.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(wind)
		_funnel.append(wind)
		var wall:=MeshInstance3D.new()
		var clouds:=ShaderMaterial.new()
		clouds.shader=shell
		clouds.render_priority=-126
		clouds.set_shader_parameter("radius",Game.VORTEX_RADIUS)
		wall.mesh=canopy
		wall.material_override=clouds
		wall.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(wall)
		_walls.append(wall)
	_haze.shader=Shader.new()
	_haze.shader.code=HAZE
	_haze.set_shader_parameter("radius",Game.VORTEX_RADIUS)
	_haze.set_shader_parameter("island",Game.Terrain.RADIUS)
	_haze.set_shader_parameter("sight",Game.VORTEX_SIGHT)
	_haze.set_shader_parameter("landing_sight",Game.VORTEX_LANDING_SIGHT)
	var quad:=QuadMesh.new()
	quad.size=Vector2(2.,2.)
	_screen.mesh=quad
	_screen.material_override=_haze
	_screen.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_screen.extra_cull_margin=100.
	add_child(_screen)
	reset()

func _wall_mesh() -> ArrayMesh:
	# One closed canopy per field, spanning from below the sea to above
	# the fort. The angular seam is welded and the crown shares one pole.
	const SIDES:=160
	const RINGS:=16
	var surface:=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(-1,RINGS):
		var t:=maxf(0.,float(i)/RINGS)*PI*.5
		var y:=Game.Terrain.SEA_LEVEL-2. if i<0 else 3.45+sin(t)*4.55
		for x in SIDES:
			var axis:=Vector2.from_angle(TAU*x/SIDES)
			surface.set_uv(axis)
			surface.add_vertex(Vector3(axis.x,0.,axis.y)*Game.VORTEX_RADIUS*cos(t)+Vector3.UP*y)
	surface.set_uv(Vector2.ZERO)
	surface.add_vertex(Vector3.UP*8.)
	var pole:=(RINGS+1)*SIDES
	for i in RINGS+1:
		for x in SIDES:
			var a:=i*SIDES+x
			var b:=i*SIDES+(x+1)%SIDES
			if i==RINGS:
				for k in [a,b,pole]: surface.add_index(k)
			else:
				for k in [a,b,b+SIDES,a,b+SIDES,a+SIDES]: surface.add_index(k)
	return surface.commit()

func _surface() -> ArrayMesh:
	# A single draw per field. The same immutable mesh is shared across seats.
	const SIDES:=72
	const LEVELS:=24
	var surface:=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for layer in 3:
		var base:=layer*(SIDES+1)*(LEVELS+1)
		for y in LEVELS+1:
			for x in SIDES+1:
				surface.set_uv(Vector2(float(x)/SIDES,float(y)/LEVELS))
				surface.set_uv2(Vector2(layer,0.))
				surface.add_vertex(Vector3(x,y,layer))
				if x>0 and y>0:
					var i:=base+y*(SIDES+1)+x
					for k in [i-SIDES-2,i-SIDES-1,i,i-SIDES-2,i,i-1]:
						surface.add_index(k)
	# Tapered chips swept up by the draft. Their paths and spin are
	# evaluated on the GPU, no extra resources or transforms each tick.
	var rng:=RandomNumberGenerator.new()
	rng.seed=1296
	for i in 128:
		var size:=rng.randf_range(.06,.42)
		surface.set_uv(Vector2(rng.randf(),rng.randf()))
		surface.set_uv2(Vector2(3.,0.))
		for corner in [Vector3(-1.,0.,0.),Vector3(0.,.33,0.),Vector3(.55,0.,0.),Vector3(0.,-.34,0.)]:
			surface.add_vertex(corner*size)
		var base:=3*(SIDES+1)*(LEVELS+1)+i*4
		for k in [0,1,2,2,3,0]: surface.add_index(base+k)
	var mesh:=surface.commit()
	var limit:=Game.VORTEX_RADIUS+2.
	mesh.custom_aabb=AABB(Vector3(-limit,-3.,-limit),Vector3(2.*limit,18.,2.*limit))
	return mesh

func reset() -> void:
	_elapsed=0.
	hide()

func sample(game:Game,me:int,camera:Camera3D,dt:float,body:=Vector3.INF) -> void:
	if me<0 or me>=game.players.size():
		reset()
		return
	var local:=game.players[me]
	var blind:=game.blinded(local)
	var count:=0
	var exterior:=0
	if not body.is_finite(): body=local.p
	_elapsed+=maxf(0.,dt)
	for owner in game.players:
		var wind:=_funnel[owner.id]
		wind.visible=owner.active and owner.vortex_left>0.
		var wall:=_walls[owner.id]
		wall.visible=wind.visible and local.skin!=1 and not Game._in_vortex(owner,local.p)
		if not wind.visible: continue
		var age:=Game.VORTEX_DURATION-owner.vortex_left
		var power:=(.12+.88*smoothstep(0.,.28,age))*smoothstep(0.,.45,owner.vortex_left)
		var center:=owner.vortex_center
		_fields[count]=Vector4(center.x,center.z,minf(1.,age*2.),power)
		if wall.visible:
			exterior|=1<<count
			wall.position=Vector3(center.x,0.,center.z)
			var clouds:=wall.material_override as ShaderMaterial
			clouds.set_shader_parameter("player",Vector2(body.x-center.x,body.z-center.z))
			clouds.set_shader_parameter("elapsed",_elapsed+float(owner.id)*.79)
		count+=1
		wind.position=center
		var paint:=wind.material_override as ShaderMaterial
		paint.set_shader_parameter("exterior",wall.visible)
		paint.set_shader_parameter("elapsed",_elapsed+float(owner.id)*.79)
		paint.set_shader_parameter("power",power)
		paint.set_shader_parameter("opacity",.24 if local.skin==1 or blind else 1.)
	if count==0:
		reset()
		return
	show()
	# Interior blindness has to cover even bright foreground effects.
	_haze.render_priority=127 if blind else -127
	_screen.global_position=camera.global_position-camera.global_basis.z
	_haze.set_shader_parameter("fields",_fields)
	_haze.set_shader_parameter("count",count)
	_haze.set_shader_parameter("origin",local.p)
	_haze.set_shader_parameter("body",body)
	_haze.set_shader_parameter("exterior",exterior)
	_haze.set_shader_parameter("elapsed",_elapsed)
	_haze.set_shader_parameter("blinded",blind)
	_haze.set_shader_parameter("immune",local.skin==1)

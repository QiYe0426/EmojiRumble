extends Node3D
## The funnel is a three-dimensional rotating surface with separate torn
## ribbons. The field boundary and blindness use the actual scene depth, so
## the clear area follows the fighter even on ramps or with the camera high.
const Game=preload("res://scripts/sim/match.gd")

const WIND:="""
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
uniform float elapsed;
uniform float power;
uniform float opacity;
uniform float radius;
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
	ALBEDO=color;
	ALPHA=alpha*power*opacity*near*(1.-smoothstep(.93,1.,h))*smoothstep(.0,.07,h);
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
uniform float island;
uniform float elapsed;
uniform bool blinded;
uniform bool immune;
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
	delta.y=max(0.,abs(delta.y-.92)-.92);
	float dist=length(delta);
	float fog=blinded?smoothstep(sight-.82,sight,dist):0.;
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
	if(fog<1. && p.y>-1.5 && p.y<4.7 && length(p.xz)<island){
		for(int i=0;i<6;i++){
			if(i>=count)break;
			vec2 v=p.xz-fields[i].xy;
			float d=length(v);
			float arc=1.-smoothstep(.035,.14,abs(d-radius));
			float shock=1.-smoothstep(.0,.62,abs(d-radius*fields[i].z));
			ripple=max(ripple,shock*fields[i].w);
			rim=max(rim,fields[i].w*arc);
			float whirl=(1.-smoothstep(1.,6.,d))*(.83+.17*sin(d*4.+elapsed*4.));
			fill=max(fill,fields[i].w*(.3+.67*whirl)*(1.-smoothstep(radius-.5,radius,d)));
		}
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
var _screen:=MeshInstance3D.new()
var _haze:=ShaderMaterial.new()
var _fields:=PackedVector4Array()
var _elapsed:=0.

func _ready() -> void:
	var shader:=Shader.new()
	shader.code=WIND
	var mesh:=_surface()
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
	_haze.shader=Shader.new()
	_haze.shader.code=HAZE
	_haze.render_priority=127
	_haze.set_shader_parameter("radius",Game.VORTEX_RADIUS)
	_haze.set_shader_parameter("island",Game.Terrain.RADIUS)
	_haze.set_shader_parameter("sight",Game.VORTEX_SIGHT)
	var quad:=QuadMesh.new()
	quad.size=Vector2(2.,2.)
	_screen.mesh=quad
	_screen.material_override=_haze
	_screen.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_screen.extra_cull_margin=100.
	add_child(_screen)
	reset()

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

func sample(game:Game,me:int,camera:Camera3D,dt:float) -> void:
	if me<0 or me>=game.players.size():
		reset()
		return
	var local:=game.players[me]
	var blind:=game.blinded(local)
	var count:=0
	_elapsed+=maxf(0.,dt)
	for owner in game.players:
		var wind:=_funnel[owner.id]
		wind.visible=owner.active and owner.vortex_left>0.
		if not wind.visible: continue
		var age:=Game.VORTEX_DURATION-owner.vortex_left
		var power:=(.12+.88*smoothstep(0.,.28,age))*smoothstep(0.,.45,owner.vortex_left)
		var center:=owner.vortex_center
		_fields[count]=Vector4(center.x,center.z,minf(1.1,age*2.),power)
		count+=1
		wind.position=center
		var paint:=wind.material_override as ShaderMaterial
		paint.set_shader_parameter("elapsed",_elapsed+float(owner.id)*.79)
		paint.set_shader_parameter("power",power)
		paint.set_shader_parameter("opacity",.24 if local.skin==1 or blind else 1.)
	if count==0:
		reset()
		return
	show()
	_screen.global_position=camera.global_position-camera.global_basis.z
	_haze.set_shader_parameter("fields",_fields)
	_haze.set_shader_parameter("count",count)
	_haze.set_shader_parameter("origin",local.p)
	_haze.set_shader_parameter("elapsed",_elapsed)
	_haze.set_shader_parameter("blinded",blind)
	_haze.set_shader_parameter("immune",local.skin==1)

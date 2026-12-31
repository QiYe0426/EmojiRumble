extends ColorRect
## Cold facets build at the periphery. On discharge, the streaks radiate
## from the last projected contact, not the faster mouse cursor.
const Rules=preload("res://scripts/sim/match.gd")
const GLASS:="""
shader_type canvas_item;
render_mode unshaded;
uniform vec2 focus;
uniform float pressure;
uniform float impact;
uniform float age;
float hash(float n){
	return fract(sin(mod(n,257.)*13.41+9.03)*2374.53);
}
void fragment(){
	vec2 d=UV-focus;
	vec2 safe=max(vec2(.01),mix(focus,1.-focus,step(vec2(0.),d)));
	vec2 extent=abs(d)/safe;
	float r=max(extent.x,extent.y);
	float dist=length((UV-.5)*vec2(1.42,1.28));
	float rim=smoothstep(.48,.97,r)*smoothstep(.23,.98,dist);
	float angle=atan(d.y,d.x+.00001)/TAU+.5;
	float i=floor(angle*58.);
	float j=fract(angle*58.);
	float a=hash(i);
	float b=hash(i+84.);
	float face=1.-abs(j-b)*1.32;
	float edge=.998-(.07+.16*a)*face*pressure;
	float ice=smoothstep(edge-.009,edge+.005,r);
	float grind=ice*(.24+.48*step(b,j)+.28*b);
	float ray=angle*157.;
	float lane=hash(floor(ray));
	float length_factor=smoothstep(.34+lane*.46,1.08,r);
	float streak=1.-smoothstep(.005,.022+.16*length_factor,abs(fract(ray)-.5));
	float inward=fract(r*.8+age*.96+b*6.);
	float live=pressure*(.13+.23*inward)+impact;
	float flashes=live*length_factor*streak;
	float frost=clamp(rim*(.39*pressure+.69*impact)+grind*.52*pressure+flashes,0.,.85);
	vec3 tint=mix(vec3(.055,.32,.81),vec3(.25,.91,1.),.29+.53*r);
	tint=mix(tint,vec3(.94,1.,1.),clamp(grind*.89+flashes+impact*.44,0.,1.));
	COLOR=vec4(tint,frost);
}
"""
var _paint:=ShaderMaterial.new()
var _full_at:=-1.
var _focus:=Vector2(.67,.40)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	_paint.shader=Shader.new()
	_paint.shader.code=GLASS
	material=_paint
	reset()

func reset() -> void:
	_full_at=-1.
	hide()

func sample(f:Rules.Fighter,clock:float,marker:Vector2,shot:float) -> void:
	var fraction:=f.ice_charge/Rules.ICE_CHARGE_FULL if f.cast_pending else 0.
	if fraction<.99999:
		_full_at=-1.
	elif _full_at<0.:
		_full_at=clock
	var pressure:=smoothstep(.25,1.,fraction)
	var pulse:=1.-smoothstep(0.,.33,clock-_full_at) if _full_at>=0. else 0.
	if pressure<=0. and shot<=0.:
		hide()
		return
	show()
	if f.cast_pending:
		_focus=marker/get_viewport_rect().size
	_paint.set_shader_parameter("focus",_focus)
	_paint.set_shader_parameter("pressure",pressure)
	_paint.set_shader_parameter("impact",shot+pulse*.76)
	_paint.set_shader_parameter("age",clock)

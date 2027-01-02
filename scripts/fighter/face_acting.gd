extends RefCounted
## Pose ink and the two attached hearts without writing any contact transform.
## All curves are seekable. A zero-delta sample, hit stop and a replay scrub
## produce the same print as the corresponding frame in the gallery.
const Print = preload("res://scripts/fighter/face_print.gd")
const REST := Vector4(1.,1.,0.,0.)
const SKILL_PEAK := [.956,.893,.816,.977,.907,1.477]

var enabled := true
var ink: Print.Ink
var _skin: int
var _base: Node3D
var _stamp := MeshInstance3D.new()
var _material: ShaderMaterial
var _hearts: Array[Node3D] = []
var _glints: Array[Transform3D] = []
var _rime: Node3D
var _icicles: Array[Node3D] = []
var _anchors: Array[Vector3] = []
var _drawing := -1
var _left := REST
var _right := REST
var _mouth := REST
var _sign := REST
var _angles := Vector4.ZERO
var _bend := 0.
var _brows := Vector4.ZERO
var _curl := Vector4.ZERO


func _init(pivot: Node3D, skin: int, material: ShaderMaterial) -> void:
	_skin = skin
	_material = material
	ink = Print.Ink.new(pivot,skin,material)
	_base = pivot.get_node("Expression")
	for face: MeshInstance3D in _base.find_children("*","MeshInstance3D",true,false):
		Print.tag_print(face,skin)
	_stamp.name = "ReactionPrint"
	_stamp.material_override = material
	_stamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stamp.extra_cull_margin = 2.5
	_stamp.hide()
	pivot.add_child(_stamp)
	if skin == 3:
		_rime = pivot.get_node("Details/GearRime1")
		for child: Node3D in _rime.get_children():
			if child.position.z > .5:
				_icicles.append(child)
				_anchors.append(child.position)
	if skin == 5:
		for i in 2:
			var heart: Node3D = pivot.get_node("Details/Valentine%d"%i)
			_hearts.append(heart)
			_glints.append(heart.get_child(1).transform)


static func _beat(t:float, center:float, width:float) -> float:
	return 1.-smoothstep(.0,width,absf(t-center))


func _reset() -> void:
	_left = REST
	_right = REST
	_mouth = REST
	_sign = REST
	_angles = Vector4.ZERO
	_bend = 0.
	_brows = Vector4.ZERO
	_curl = Vector4.ZERO


func _show(drawing: int) -> void:
	_stamp.rotation = _base.rotation if drawing == Print.Drawing.EFFORT else Vector3.ZERO
	if _rime:
		_hang_ice(drawing)
	if drawing != _drawing:
		_drawing = drawing
		_base.visible = drawing < 0 or drawing == Print.Drawing.EFFORT
		_stamp.visible = drawing >= 0
		if drawing >= 0:
			_stamp.mesh = Print.drawing(_skin,drawing)
	_material.set_shader_parameter("eye_l",_left)
	_material.set_shader_parameter("eye_r",_right)
	_material.set_shader_parameter("lip",_mouth)
	_material.set_shader_parameter("accent",_sign)
	_material.set_shader_parameter("cant",_angles)
	_material.set_shader_parameter("bow",_bend)
	_material.set_shader_parameter("brows",_brows)
	_material.set_shader_parameter("curl",_curl)
	# The animated heart parent still travels into the hands. Apply the
	# squash below it so a release or a frame seek cannot accumulate scale.
	for i in _hearts.size():
		var heart := _hearts[i]
		var shift := _left if i==0 else _right
		var attached := smoothstep(.73,1.,heart.position.z)*(1.-smoothstep(1.,1.22,heart.position.z))
		shift = REST.lerp(shift,attached)
		var xform := Transform3D(Basis(Vector3.BACK,_angles[i]*attached).scaled(
				Vector3(shift.x,shift.y,1.)), Vector3(shift.z,shift.w,.0)*2.33)
		heart.get_child(0).transform = xform
		heart.get_child(1).transform = xform*_glints[i]


# Keep only the lip icicles on the bottom edge of the painted teeth.
# The side clusters and the detached shard in Trick retain their own tracks.
func _hang_ice(drawing: int) -> void:
	var cold := drawing in [Print.Drawing.FROST, Print.Drawing.SHUDDER]
	if drawing < 0 or drawing == Print.Drawing.EFFORT:
		if _drawing >= 0 and _drawing != Print.Drawing.EFFORT:
			for i in _icicles.size():
				if _icicles[i].name != &"GearGlacier2": # keyed in every clip
					_icicles[i].position = _anchors[i]
		return
	var pivot := Vector2(0.,-.257 if cold else -.30)
	var tilt := 0.
	match drawing:
		Print.Drawing.FLINCH: tilt = .072
		Print.Drawing.CATCH: tilt = .006
		Print.Drawing.REBOUND: tilt = -.042
	var inv := _rime.transform.affine_inverse()
	for i in _icicles.size():
		var u := _anchors[i].x/.665
		var edge := sqrt(1.-pow(maxf(.0,absf(u)-.72)/.28,2.))
		var pt := Vector2((.619 if cold else .571)*u, (.0 if cold else .005)
				- (.193 if cold else .184)*edge + tilt*u - .029*u*u)
		pt = (pt * Vector2(_mouth.x,_mouth.y)).rotated(_angles.z) + pivot + Vector2(_mouth.z,_mouth.w)
		_icicles[i].position = inv * Vector3(pt.x,pt.y,sqrt(1.038-pt.length_squared()))


func sample(clip: StringName, t: float) -> void:
	if not enabled:
		_reset()
		_show(-1)
		return
	if clip == &"Hit" and t >= .058 and t < 1.283:
		impact(clampf((t-.13)/1.37,0.,1.))
		return
	if clip == &"Freeze" and t >= .12 and t < 1.99:
		frozen(t-.12)
		return
	_reset()
	_act(clip,t)


func impact(u: float) -> void:
	_reset()
	ink.impact(u)
	# Game flash is short (roughly a third of a second). Show a readable
	# contact pose immediately, then allow an uneven second beat and release.
	var hit := _beat(u,.106,.19)
	var after := _beat(u,.48,.21)
	var recoil := _beat(u,.282,.153)
	var open := _beat(u,.635,.203)
	var ease := 1.-smoothstep(.60,.846,u)
	var step := hit-.65*recoil+.7*after-.22*open
	var lag := _beat(u,.203,.198)-.62*_beat(u,.383,.157)+.59*_beat(u,.57,.183)
	var blink := _beat(u,.337,.086)+_beat(u,.832,.07)
	_left = Vector4(1.+.13*hit,1.-.27*hit-.32*blink+.13*recoil,.023*step,-.032*lag)
	_right = Vector4(1.-.12*lag,1.+.23*hit-.31*blink-.09*recoil,-.028*step,.039*lag)
	_angles.x = -.15*step
	_angles.y = .14*lag
	match _skin:
		0:
			_mouth = Vector4(1.+.10*step,1.-.34*hit+.30*lag+.14*open,.055*step,-.024*lag)
			_angles.z = -.16*lag
			_bend = .16*after
			_sign = Vector4(1.+.038*step,.82+.41*hit,.0,.053*lag)
		1:
			_left.w += .084*recoil
			_right.y *= 1.-.32*after
			_mouth = Vector4(1.+.11*step,1.+.45*lag,.064*lag,-.048*step)
			_angles.z = .17*step
		2:
			_angles.x = -.22*step-.094*after
			_angles.y = .17*step
			_right.w -= .048*step
			_mouth = Vector4(1.+.19*lag,1.+.27*step,.032*step,-.047*lag)
			# The vein swells twice. Each compression precedes its upward kick.
			var size := (.70+.61*hit-.17*recoil+.48*after)*ease
			_sign = Vector4(size,size-.075*lag,-.035*step,.067*step-.016*lag)
			_angles.w = -.21*lag
		3:
			_left.y += .18*recoil
			_right.w += .04*recoil
			_mouth = Vector4(1.+.094*step,1.-.34*hit+.24*recoil,.029*step,.042*sin(u*39.)*ease)
			_angles.z = -.121*lag
			_sign = Vector4(1.,1.+.48*lag,.0,.041*step)
		4:
			_left.w += .064*step
			_right.w -= .079*lag
			_angles.x = -.27*lag
			_angles.y = .24*step
			_mouth = Vector4(.95+.19*lag,1.+.33*step,.073*lag,-.02*step)
			_angles.z = .23*step
			_sign = Vector4(1.,1.+.21*lag,.0,.018*step)
		5:
			_left = Vector4(1.+.11*hit,1.-.31*hit+.14*after,-.048*hit,.092*step)
			_right = Vector4(1.-.16*lag,1.+.207*hit-.24*after,.049*lag,-.074*lag)
			_angles.x = -.37*lag
			_angles.y = .31*step
			_mouth = Vector4(1.-.16*step+.06*after,1.+.19*lag,.05*step,-.037*lag)
			_sign = Vector4(1.+.066*hit,1.+.44*lag,.0,.034*step)
	# The lids lead. Brows spring up independently, then the jaw responds.
	var raise := _beat(u,.264,.159)
	var settle := _beat(u,.558,.216)
	var lid := _beat(u,.193,.066)+_beat(u,.407,.065)
	var inhale := _beat(u,.316,.122)
	_left.y *= 1.-.43*lid
	_right.y *= 1.-.35*lid
	_brows = Vector4(.18*step,-.14*step,.077*raise-.028*hit,.061*raise-.019*settle)
	match _skin:
		0:
			_brows.z += .045*lag
			_curl = Vector4(-1.18*lag,.87*step,.36*lag,-.18*lag)
			_mouth.y *= 1.+.22*inhale+.096*settle
			_mouth.z -= .048*raise
		1:
			_brows = Vector4(.24*hit-.31*settle,-.14*lag,.149*raise+.076*settle,.032*step)
			_left.z -= .042*raise
			_right.z -= .057*raise
			_right.y *= 1.+.36*inhale
			_curl = Vector4(.36*hit,.96*settle,-.14*step,.32*settle)
		2:
			_brows = Vector4(-.204*step,.151*step,.073*raise-.02*after,.037*raise-.018*after)
			_left.y *= 1.-.23*after+.11*open
			_right.y *= 1.-.27*after+.112*open
			_mouth.y *= 1.+.26*inhale+.252*settle-.29*open
			_curl = Vector4(-.93*after,-.83*after,-.25*lag,.14*step)
		3:
			_brows = Vector4(.217*lag,-.20*step,.084*raise+.055*after,.068*lag)
			_left.y *= 1.+.223*raise
			_right.y *= 1.+.234*raise
			_mouth.y *= 1.-.37*inhale
		4:
			_brows = Vector4(.26*step,-.24*lag,-.027*raise,.086*raise-.044*settle)
			_left.z += .066*lag
			_right.z -= .058*step
			_curl = Vector4(.43*step,-.56*lag,.43*lag,-.36*lag)
			_mouth.x *= 1.-.14*inhale
		5:
			_left.y *= 1.+.24*raise
			_right.y *= 1.-.22*raise+.17*settle
			_mouth.y *= 1.+.20*inhale+.17*settle
			_curl.w = .31*lag
	var drawing := Print.Drawing.FLINCH
	if u >= .403:
		drawing = Print.Drawing.REBOUND
	elif u >= .198:
		drawing = Print.Drawing.CATCH
	_show(drawing)


# This clock belongs only to the ink. A long freeze can loop indefinitely
# while the game preserves the exact first frozen pose of all five spheres.
func frozen(seconds: float) -> void:
	_reset()
	var t := maxf(0.,seconds)
	ink.frozen(t)
	var chill := exp(-6.1*t)*sin(32.*t)
	var phase := t*TAU*(5.25+.37*_skin)
	var gust := .26+.74*pow(.5+.5*cos(t*8.55+_skin*.93),2.)
	var chatter := sin(phase)*gust
	var twitch := sin(phase-.95)*gust
	var flinch := _beat(fposmod(t+.14*_skin,1.31),.92,.107)
	_left = Vector4(1.-.07*chill,1.+.19*chill-.36*flinch,.012*twitch,.022*chatter)
	_right = Vector4(1.+.05*chill,1.-.21*chill-.21*flinch,.012*twitch,-.012*twitch)
	_sign = Vector4(1.+.04*twitch,1.+.27*chatter,.0,.024*twitch)
	_mouth = Vector4(1.+.065*chill,1.+.16*chatter,.009*twitch,.033*twitch)
	match _skin:
		0:
			_mouth.y += .21*chill-.19*flinch
			_angles.z = .071*chatter+.033*sin(9.*t)
			_bend = .126*twitch
		1:
			_left.w += .079*flinch+.046*chill
			_right.y -= .21*gust
			_angles.x = .097*gust
			_angles.z = -.14*chatter
			_mouth.z += .046*twitch
			_sign.w -= .016*gust
		2:
			_left.w -= .058*gust
			_right.w -= .05*gust
			_angles.x = .068*chatter
			_angles.y = -.078*chatter
			_mouth.y += .19*twitch
			var size := .75+.211*gust+.091*twitch
			_sign = Vector4(size,size,.008*chatter,.026*twitch)
			_angles.w = .13*chatter
		3:
			_left.y += .143*twitch
			_right.y += .19*twitch
			_mouth.x += .042*chatter
			_mouth.y += .19*chatter
			_mouth.w += .018*cos(2.*phase)
		4:
			_left.w += .022*sin(t*6.)
			_right.w -= .04*sin(t*6.)
			_mouth.z += .068*sin(t*6.1)
			_mouth.y += .24*chatter
			_angles.z = -.132*twitch
		5:
			_left.y = 1.-.15*chatter-.14*chill
			_right.y = 1.+.126*twitch+.18*chill
			_left.w += .04*twitch
			_right.w -= .04*chatter
			_angles.x = .158*chatter
			_angles.y = -.145*twitch
			_mouth.x += .21*twitch
			_mouth.y -= .28*twitch
	# Give the steady chatter a slower counter-rhythm. One eye closes
	# before the other, then the brows rise as the face unbraces.
	var cycle := fposmod(t,1.18+.068*_skin)
	var squeeze := _beat(cycle,.174,.199)
	var release := _beat(cycle,.445,.227)
	var brace := squeeze > .382
	_brows = Vector4(.11*twitch-.184*squeeze,.19*squeeze-.092*chatter,
			.078*release-.044*squeeze+.022*chatter,.049*release-.041*squeeze-.022*twitch)
	_left.y *= 1.-.32*squeeze
	_right.y *= 1.-.28*_beat(cycle,.212,.19)
	_mouth.y *= 1.-.22*squeeze+.163*release
	match _skin:
		0:
			_curl = Vector4(1.3*squeeze,-.71*twitch,.18*twitch,-.135*chatter)
			_mouth.x *= 1.-.12*squeeze
		1:
			_brows.z += .064*squeeze
			_brows.w += .048*release
			_right.z += .045*sin(5.*t)
			_curl.w = .216*chatter
		2:
			_brows.z *= .64
			_brows.w *= .74
			_right.z -= .031*release
			_left.z -= .027*release
			_angles.z = .09*twitch
		3:
			_brows.z += .032*release
			_left.z += .037*sin(t*7.)
			_right.z += .037*sin(t*7.)
			_mouth.y *= 1.+.149*chatter
		4:
			_brows.x -= .146*release
			_curl = Vector4(.94*chatter,.78*twitch,.32*twitch,-.276*twitch)
		5:
			_left.w += .046*squeeze
			_right.w -= .046*squeeze
			_mouth.x *= 1.-.22*release
			_mouth.z += .043*squeeze
	_show(Print.Drawing.SHUDDER if brace else Print.Drawing.FROST)


# Anticipation is carried by the eyes. The mouth follows a few frames later.
# A combo has three separate accents, the last one broader than the jabs.
func _act(clip: StringName, t: float) -> void:
	var pinch := 0.
	var jaw := 0.
	var look := 0.
	var spark := 0.
	var wind := 0.
	var contact := -1.
	var width := .15
	var side := 1.
	var phase := .47*_skin
	match clip:
		&"Punch":
			contact = .4
		&"DashStrike":
			contact = .4
			width = .209
			side = -1.
		&"Quick":
			contact = .15
			width = .071
		&"Combo":
			if t < .519:
				contact = .3
				width = .12
			elif t < 1.:
				contact = .75
				side = -1.
				width = .115
			else:
				contact = 1.3
				width = .198
		&"Heavy":
			contact = 1.
			width = .227
			wind = smoothstep(.08,.51,t)*(1.-smoothstep(.797,1.,t))
			wind *= .78+.22*sin(t*22.)
		&"Shockwave":
			contact = 1.054
			width = .25
			wind = _beat(t,.689,.324)
		&"Skill":
			contact = SKILL_PEAK[_skin]
			width = .263
			wind = _beat(t,contact*.49,.49*contact)
		&"Idle":
			var u := TAU*t/2.4+phase
			look = .23*sin(u)
			pinch = .12*sin(u*2.)
			jaw = .244*sin(u*2.-.97)
			# A quiet double take follows the authored blink.
			pinch += .435*_beat(t,1.67+.056*_skin,.109)
		&"Run", &"Climb":
			var climb := clip==&"Climb"
			var u := t*TAU/(1.6 if climb else .8)+phase
			pinch = (.48 if climb else .287)*cos(u*2.)
			look = (.67 if climb else .384)*sin(u+.28)
			jaw = .448*cos(2.*u-.97)
			spark = maxf(.0,pinch)*1.45 if climb else 0.
		&"Jump":
			var land := _beat(t,.92,.164)
			pinch = .84*_beat(t,.177,.127)+land-.54*_beat(t,.522,.299)
			jaw = .71*_beat(t,.48,.271)-.59*land+.47*_beat(t,1.073,.117)
			look = -.57*_beat(t,.56,.35)
			spark = land
		&"Bleed":
			for key in [.154,.691,1.252]:
				pinch += _beat(t,key,.134)
				jaw += _beat(t,key+.105,.148)-.39*_beat(t,key-.055,.101)
			look = .64*pinch*sin(8.*t)
			spark = pinch
		&"Stun":
			var wobble := smoothstep(0.,.21,t)*(1.-smoothstep(1.42,1.97,t))
			pinch = wobble*(.395+.39*cos(t*18.+phase))
			look = wobble*sin(t*11.27+phase)
			jaw = wobble*sin(t*13.6-.89+phase)
			spark = wobble*(.64+.32*sin(t*16.))
		&"Trick", &"Signature":
			var duration := 4. if clip==&"Trick" else 2.4
			var u := t*TAU/duration
			var window := smoothstep(0.,.276,t)*(1.-smoothstep(duration-.391,duration,t))
			look = .65*sin(u*2.+phase)*window
			pinch = (.25+.48*sin(u*3.+phase))*window
			jaw = .708*sin(u*3.-1.34+phase)*window
			spark = .79*maxf(.0,pinch)+.30*window
			if clip==&"Trick" and _skin==0:
				# Time the grin to the two bursts of the belly laugh.
				pinch = 0.
				jaw = 0.
				for key in [.537,.758,1.007,1.322,1.538,1.861,2.469,2.802,3.099,3.39]:
					pinch += _beat(t,key,.124)
					jaw += _beat(t,key+.038,.118)
				spark = .29*window+.68*jaw
			elif clip==&"Trick" and _skin==5:
				# The unprinted eye area stays clear as the hearts leave the face.
				spark = .85*_beat(t,.31,.28)+.95*_beat(t,3.55,.413)
		&"Hit":
			jaw = .44*_beat(t,1.327,.127)
		&"Freeze":
			pinch = .73*_beat(t,2.072,.131)
			jaw = .64*_beat(t,2.18,.191)
	if contact>=0.:
		var prep := _beat(t,contact-.83*width,width*.89)
		var pop := _beat(t,contact,width*.83)
		var trail := _beat(t,contact+.77*width,width*.94)
		pinch = .78*prep+.92*pop-.31*trail+.59*wind
		jaw = -.52*prep+.78*_beat(t,contact+.31*width,width*.96)-.21*wind
		look = (.64*prep-.77*pop+.35*trail)*side
		spark = .76*wind+.75*prep+.96*pop+.51*trail
	ink.sample(clip,t,contact,width,side)
	_personality(pinch,jaw,look,t)
	if spark > .115:
		var k := clampf(spark*1.17,.21,1.2)
		if _skin==2 or _skin==1:
			_sign = Vector4(k,k,.0,.022*pinch)
			_angles.w = .23*look
		else:
			_sign = Vector4(1.+.021*look,k,.0,.018*jaw)
		if contact >= 0. and t >= contact-.39*width and t < contact+.83*width:
			_show(Print.Drawing.STRIKE)
		else:
			_show(Print.Drawing.EFFORT)
	else:
		_show(-1)


func _personality(p: float, jaw: float, look: float, t: float) -> void:
	_left = Vector4(1.+.073*p,1.-.31*p+.066*look,.039*look,-.033*p)
	_right = Vector4(1.+.047*p,1.-.224*p-.089*look,.043*look,-.027*p)
	_angles = Vector4(.079*p,-.098*p,.069*look,0.)
	_mouth = Vector4(1.+.091*p,1.+.189*jaw,-.025*look,-.019*jaw)
	match _skin:
		0:
			_mouth.y += .125*jaw
			_mouth.x += .052*jaw
			_bend = .11*jaw
			_left.y -= .142*p
			_right.w += .051*look
		1:
			_left.w += .077*look
			_left.y -= .16*p
			_angles.x += .16*p
			_angles.y -= .085*p
			_angles.z += .187*jaw
			_mouth.z += .058*p
		2:
			_angles.x += .113*p
			_angles.y -= .126*p
			_right.w -= .048*p
			_left.w -= .046*p
			_mouth.x += .158*jaw
			_mouth.y += .123*p
		3:
			_right.y += .16*jaw
			_left.y += .14*jaw
			_mouth.y += .118*sin(t*49.)*p
			_mouth.w += .019*sin(t*46.)*p
			_angles.z += .066*jaw
		4:
			_left.w += .069*look
			_right.w -= .067*look
			_angles.x -= .167*look
			_angles.y += .167*look
			_mouth.z -= .076*look
			_angles.z += .168*p
			_bend = .352*jaw
		5:
			_left = Vector4(1.+.116*jaw,1.-.17*p+.109*jaw,.0,.042*look)
			_right = Vector4(1.+.082*jaw,1.+.081*jaw-.134*p,.0,-.042*look)
			_angles.x += .144*look
			_angles.y -= .136*look
			_mouth.x -= .163*p
			_mouth.y += .144*jaw
	# Ordinary clips keep their authored ink. Its disconnected eyebrows
	# can lift before contact, without scaling along with the pupils.
	_brows = Vector4(-.117*p,.119*p,.036*jaw-.011*p,.032*jaw-.014*p)
	_curl = Vector4(.96*look-.44*p,-.85*look-.42*p,.143*look,-.159*look)
	match _skin:
		0:
			_curl.x -= 1.12*jaw
			_curl.y -= .86*jaw
			_curl.w += .103*p
		1:
			_brows.x += .29*look
			_brows.z += .092*p+.023*look
			_brows.w += .024*jaw
			_curl.w += .276*p
		2:
			_brows.x -= .067*p
			_brows.y += .079*p
			_brows.z += .017*look
			_brows.w -= .021*look
			_curl.z -= .28*jaw
			_curl.w -= .26*jaw
		3:
			_curl.z = .0
			_curl.w = .0
		4:
			_brows = Vector4(.224*look,-.192*look,.024*p+.047*look,.024*p-.052*look)
			_curl.z += .19*p
			_curl.w -= .14*p
		5:
			_curl.z -= .117*p
			_curl.w += .128*p

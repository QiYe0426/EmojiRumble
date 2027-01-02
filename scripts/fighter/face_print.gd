extends RefCounted
## Flat ink on the unit head. UV is the pivot of the printed feature and UV2.x
## selects its motion channel. The vertex shader projects it back onto the
## sphere after posing. One cached surface per drawing, no per-frame meshing.

const Ink = preload("res://scripts/fighter/face_ink.gd")

enum Channel { LEFT = 1, RIGHT, LIPS, ACCENT, BROW_L, BROW_R, HEART_L, HEART_R }
enum Drawing { FLINCH, REBOUND, FROST, EFFORT, CATCH, SHUDDER, STRIKE }
const EYES := [Color("763702"), Color("320739"), Color("67200e"),
		Color("07376b"), Color("394b08"), Color("7e3213")]
const PEARL := Color("fff8e7")
const SNOW := Color("e2fbff")
const FROST := Color("89ddff")
const ROSE := Color("ff5567")
const DARK := Color("461426")

static var _cache := {}
var _xy := PackedVector3Array()
var _pivots := PackedVector2Array()
var _codes := PackedVector2Array()
var _tints := PackedColorArray()
var _ids := PackedInt32Array()
var _aim := Vector2.ZERO
var _code := 0
var _ink: Color
var _skin: int
var _frost := false


static func drawing(skin: int, variant: int) -> ArrayMesh:
	var key := Drawing.size() * skin + variant
	if not _cache.has(key):
		_cache[key] = new()._build(skin, variant)
	return _cache[key]


# Preserve the authored shapes, switches and colours on ordinary actions.
# Only the eight small front prints need pivots. Do not edit shared scene data.
static func tag_print(node: MeshInstance3D, skin: int) -> void:
	var label := str(node.name)
	var lip := label in ["CocoaMouth", "CocoaShort"]
	var eye := label.begins_with("CocoaLook") or label.begins_with("CocoaBlink") \
			or label.begins_with("CocoaShut") or label.begins_with("CocoaReleased")
	if not (eye or lip):
		return
	var key := StringName(str(skin) + label)
	if not _cache.has(key):
		var data := node.mesh.surface_get_arrays(0)
		var center := node.mesh.get_aabb().get_center()
		var count: int = data[Mesh.ARRAY_VERTEX].size()
		var pivots := PackedVector2Array()
		var codes := PackedVector2Array()
		pivots.resize(count)
		codes.resize(count)
		pivots.fill(Vector2(center.x,center.y))
		codes.fill(Vector2(Channel.LIPS if lip else (Channel.LEFT if center.x<0. else Channel.RIGHT),0.))
		if skin in [1,2,4] and (label.begins_with("CocoaLook") or label.begins_with("CocoaBlink")):
			_split_brow(data[Mesh.ARRAY_VERTEX], data[Mesh.ARRAY_INDEX], pivots, codes)
		data[Mesh.ARRAY_TEX_UV] = pivots
		data[Mesh.ARRAY_TEX_UV2] = codes
		Ink.laminate(data)
		var tagged := ArrayMesh.new()
		tagged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
		tagged.surface_set_material(0,node.mesh.surface_get_material(0))
		_cache[key] = tagged
	node.mesh = _cache[key]


# On three of the original faces a single surface contains two consecutive
# disconnected strips. Find their boundary once, including the blink drawing.
static func _split_brow(v:PackedVector3Array, ids:PackedInt32Array,
		pivots:PackedVector2Array, codes:PackedVector2Array) -> void:
	var last := -1
	var split := -1
	for i in range(0,ids.size(),3):
		var first := mini(ids[i],mini(ids[i+1],ids[i+2]))
		if i>0 and first>last:
			split = first
			break
		last = maxi(last,maxi(ids[i],maxi(ids[i+1],ids[i+2])))
	if split < 1 or split >= v.size():
		return
	var upper := AABB(v[0],Vector3.ZERO)
	var lower := AABB(v[split],Vector3.ZERO)
	for i in v.size():
		if i < split:
			upper = upper.expand(v[i])
		else:
			lower = lower.expand(v[i])
	if upper.get_center().y <= lower.get_center().y:
		return
	var brow := upper.get_center()
	var eye := lower.get_center()
	for i in v.size():
		if i < split:
			pivots[i] = Vector2(brow.x,brow.y)
			codes[i] = Vector2(Channel.BROW_L if brow.x<0. else Channel.BROW_R,0.)
		else:
			pivots[i] = Vector2(eye.x,eye.y)


func _build(skin: int, variant: int) -> ArrayMesh:
	_skin = skin
	_ink = EYES[skin]
	_frost = variant in [Drawing.FROST, Drawing.SHUDDER]
	if variant == Drawing.EFFORT:
		_effort()
	elif variant == Drawing.CATCH:
		_catch_breath()
	elif variant == Drawing.STRIKE:
		_strike()
	elif _frost:
		_cold(variant == Drawing.SHUDDER)
	else:
		_impact(variant == Drawing.REBOUND)
	if skin == 5 and variant in [Drawing.FLINCH,Drawing.CATCH]:
		_heart_shadows()
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = _xy
	data[Mesh.ARRAY_NORMAL] = _xy.duplicate()
	data[Mesh.ARRAY_COLOR] = _tints
	data[Mesh.ARRAY_TEX_UV] = _pivots
	data[Mesh.ARRAY_TEX_UV2] = _codes
	data[Mesh.ARRAY_INDEX] = _ids
	Ink.laminate(data, variant in [Drawing.FLINCH, Drawing.CATCH])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	return mesh


func _slot(channel: int, x: float, y: float) -> void:
	_code = channel
	_aim = Vector2(x,y)


func _v(p: Vector2, color: Color, layer: int) -> void:
	var z := sqrt(maxf(.001,1.-p.length_squared()))
	_xy.append(Vector3(p.x,p.y,z).normalized()*(1.007+.0026*layer))
	_pivots.append(_aim)
	_codes.append(Vector2(_code,0.))
	_tints.append(color)


func _tri(a: int,b: int,c: int) -> void:
	var n := (_xy[b]-_xy[a]).cross(_xy[c]-_xy[a])
	if absf(n.z) < .000000001:
		return
	_ids.append(a)
	_ids.append(b if n.z<0. else c)
	_ids.append(c if n.z<0. else b)


func _stitch(columns: int) -> void:
	var a := _xy.size()-columns*2
	for i in columns-1:
		_tri(a+i,a+i+1,a+i+columns)
		_tri(a+i+1,a+i+1+columns,a+i+columns)


func _oval(x:float,y:float,w:float,h:float,col:Color,layer:=0,tilt:=0.) -> void:
	var n := maxi(12,ceili(45.*w))
	var m := maxi(4,ceili(37.*h))
	for i in n+1:
		var a := PI*i/n
		for j in m+1:
			var u := float(j)/m
			var pos := Vector2(-w*cos(a), h*sin(a)*(2.*u-1.)).rotated(tilt)
			_v(Vector2(x,y)+pos,col.darkened(.085*u),layer)
		if i>0:
			_stitch(m+1)


func _curve(a:Vector2,b:Vector2,c:Vector2,r:float,col:Color,layer:=0,taper:=.76) -> void:
	var n := maxi(12,ceili((a.distance_to(b)+b.distance_to(c))*24.))
	for i in n+1:
		var u := float(i)/n
		var pos := a.lerp(b,u).lerp(b.lerp(c,u),u)
		var normal := (b-a).lerp(c-b,u).orthogonal().normalized()
		var half := r*lerpf(1.,sqrt(4.*u*(1.-u)),taper)
		for j in 4:
			_v(pos+normal*(half*(2.*j/3.-1.)),col,layer)
		if i>0:
			_stitch(4)
	if taper < .7:
		_oval(a.x,a.y,r*(1.-taper),r*(1.-taper),col,layer)
		_oval(c.x,c.y,r*(1.-taper),r*(1.-taper),col,layer)


func _arc(x:float,y:float,w:float,curve:float,r:float,col:Color,layer:=0,skew:=0.) -> void:
	_curve(Vector2(x-w,y-skew),Vector2(x,y+curve*2.),Vector2(x+w,y+skew),r,col,layer)


# A closed, curved ribbon with independently bowed upper and lower contours.
func _band(x:float,y:float,w:float,upper:float,lower:float,col:Color,layer:=0,tilt:=0.) -> void:
	var n := maxi(24,ceili(68.*w))
	var m := maxi(5,ceili(absf(upper-lower)*22.))
	for i in n+1:
		var a := PI*i/n
		var u := -cos(a)
		var cap := maxf(.0,sin(a))
		for j in m+1:
			var f := float(j)/m
			var h := lerpf(lower*pow(cap,1.46),upper*cap*cap+.022*cap,f)
			_v(Vector2(x+w*u,y+h+tilt*u),col.darkened(.16*f),layer)
		if i>0:
			_stitch(m+1)


func _eye(s:float,x:float,y:float) -> void:
	_slot(Channel.LEFT if s<0 else Channel.RIGHT,s*x,y)


func _squeeze(s:float,x:float,y:float) -> void:
	var inside := Vector2(s*(x-.125),y)
	for d in [-1.,1.]:
		_curve(inside,inside+Vector2(.118*s,.03*d),inside+Vector2(.262*s,.12*d),.053,_ink,0,.62)


func _pupil(x:float,y:float,w:float,h:float,glint:=false) -> void:
	_oval(x,y,w,h,_ink)
	if glint:
		_oval(x-w*.28,y+h*.38,w*.29,h*.235,PEARL,1)


func _brow(s:float,y:float,slant:float) -> void:
	_slot(Channel.BROW_L if s < 0. else Channel.BROW_R,.34*s,y+.5*slant)
	_curve(Vector2(.086*s,y),Vector2(.23*s,y+slant*.94+.068),Vector2(.595*s,y+slant),.052,_ink,1)


func _arch(s:float,y:float,rise:float,skew:float) -> void:
	_slot(Channel.BROW_L if s < 0. else Channel.BROW_R,s*.32,y)
	_arc(s*.32,y,.148,rise,.034,_ink,0,skew)


func _grit(x:float,y:float,w:float,h:float,tilt:=0.) -> void:
	# Two rows of teeth. Spacing broad enough to read through the ice.
	var n := 44
	var m := 10
	for i in n+1:
		var u := 2.*i/n-1.
		var dx := maxf(0.,absf(u)-.72)/.28
		var curve := sqrt(maxf(.0,1.-dx*dx))
		for j in m+1:
			var v := 2.*j/m-1.
			var col := SNOW.lerp(Color("a0e9fd"),absf(v)*.55)
			if j==0 or j==m or i<2 or i>n-2:
				col = _ink
			elif j==5 or i%8==6:
				col = Color("4796b2")
			_v(Vector2(x+w*u,y+h*curve*v+tilt*u-.029*u*u),col,0)
		if i>0:
			_stitch(m+1)


func _anger() -> void:
	# Four bent strokes, separated at the tips like a manga anger mark.
	var p := Vector2(-.23,.548) if _frost else Vector2(.318,.557)
	_slot(Channel.ACCENT,p.x,p.y)
	for i in 4:
		var a := PI*.5*i-.16
		var start := p+Vector2(.048,.169).rotated(a)
		var center := p+Vector2(.028,.028).rotated(a)
		var end := p+Vector2(.169,.048).rotated(a)
		_curve(start,center,end,.039,Color("8c0c23") if not _frost else Color("175889"),0,.4)
		_curve(start,center,end,.012,Color("ffedc8") if not _frost else FROST,1,.43)


func _shiver(s:float,x:float,y:float) -> void:
	for j in 2:
		var p := Vector2((x+.079*j)*s,y-.044*j)
		_curve(p+Vector2(.021*s,.103),p+Vector2(-.048*s,.027),p-Vector2(.005*s,.078),.024,
				SNOW,1,.44)


func _cheeks(y:float) -> void:
	_slot(Channel.ACCENT,0.,y)
	for s in [-1.,1.]:
		for j in 3:
			var p := Vector2(s*(.502+.077*j),y+.024*j)
			_curve(p-Vector2(.025,.051),p,p+Vector2(.025,.051),.022,Color("fc5265"),1,.28)


func _effort() -> void:
	match _skin:
		0:
			_cheeks(-.042)
		1:
			_slot(Channel.ACCENT,-.39,.437)
			# A small four-point glint above the leading brow.
			var d := Vector2(-.39,.437)
			for a in [0.,PI*.5]:
				var u := Vector2.from_angle(a)*.146
				_curve(d-u,d,d+u,.027,PEARL,0,1.)
		2:
			_anger()
		3:
			_slot(Channel.ACCENT,.0,.122)
			_shiver(-1.,.579,.141)
			_shiver(1.,.579,.141)
		4:
			_slot(Channel.ACCENT,-.392,.668)
			_stress(-.534,.704,Color("526c32"))
		5:
			_cheeks(-.259)


# Second beat of the hit. The face opens in surprise before the jaw
# catches up. Silhouettes are readable even at the size of a moving player.
func _catch_breath() -> void:
	match _skin:
		0:
			for s in [-1.,1.]:
				_arch(s,.42 if s<0. else .51,.062,.044*s)
				_eye(s,.304,.156)
				_arc(s*.304,.14,.15,.092,.055,_ink,0,-.034*s)
			_slot(Channel.LIPS,0.,-.323)
			_band(.0,-.178,.306,-.019,-.348,Color("83370c"),0,.045)
			_band(.0,-.208,.242,-.003,-.101,PEARL,1,.034)
			_band(.018,-.45,.137,.036,-.054,ROSE,2,.014)
			_cheeks(-.051)
		1:
			for s in [-1.,1.]:
				_brow(s,.171 if s<0. else .083,.038 if s<0. else .201)
				_eye(s,.31,-.072)
				_pupil(s*.29-.024,-.072,.127 if s<0. else .096,.161 if s<0. else .122,s<0.)
			_slot(Channel.LIPS,.034,-.423)
			_band(.024,-.458,.293,.096,-.129,Color("34052e"),0,.071)
			_band(.156,-.36,.069,-.002,-.134,PEARL,2,.002)
		2:
			for s in [-1.,1.]:
				_brow(s,.071,.115 if s<0. else .158)
				_eye(s,.28,-.116)
				_pupil(s*.273,-.128,.118 if s<0. else .088,.142 if s<0. else .124,true)
			_slot(Channel.LIPS,0.,-.483)
			_oval(0.,-.483,.184,.13,Color("671623"))
			_oval(.01,-.532,.108,.053,ROSE,1)
			_anger()
		3:
			for s in [-1.,1.]:
				_arch(s,.507,.055,-.024*s)
				_eye(s,.314,.192)
				_pupil(s*.314,.192,.13,.176,true)
			_slot(Channel.LIPS,0.,-.30)
			_grit(0.,-.295,.571,.184,.006)
			_slot(Channel.ACCENT,0.,.06)
			_shiver(-1.,.587,.1)
			_shiver(1.,.587,.1)
		4:
			for s in [-1.,1.]:
				_brow(s,.48,-.129)
				_eye(s,.34,.134)
				_pupil(s*.34,.134,.085 if s<0. else .123,.09 if s<0. else .147)
			_slot(Channel.LIPS,0.,-.273)
			_oval(0.,-.31,.165,.138,Color("3b490d"))
			_oval(-.015,-.371,.098,.044,Color("d9825f"),1)
			_slot(Channel.ACCENT,-.4,.68)
			_stress(-.51,.694,Color("53834b"))
		5:
			_slot(Channel.LIPS,.0,-.441)
			_oval(.0,-.441,.194,.198,Color("8a260f"))
			_oval(-.018,-.512,.121,.082,ROSE,1)
			_cheeks(-.25)


# Broad, angry upper lip and a short glimpse of the tongue.
func _snarl() -> void:
	_slot(Channel.LIPS,0.,-.499)
	_band(0.,-.596,.375,.225,-.088,Color("631b13"),0,-.018)
	_band(0.,-.553,.297,.144,.058,PEARL,1,-.008)
	_band(.022,-.63,.152,.033,-.031,ROSE,2,-.003)


func _strike() -> void:
	match _skin:
		0:
			for s in [-1.,1.]:
				_eye(s,.298,.185)
				_arc(.298*s,.12,.175,.156,.082,_ink,0,.052*s)
			_slot(Channel.LIPS,0.,-.36)
			_band(0.,-.112,.578,-.097,-.524,Color("8a3b0d"),0,.027)
			_band(0.,-.163,.524,-.057,-.18,PEARL,1,.026)
			_band(.0,-.54,.248,.064,-.057,Color("ff7d60"),2,.02)
		1:
			for s in [-1.,1.]:
				_brow(s,.018,.213)
				_eye(s,.30,-.112)
				_pupil(.29*s,-.112,.112,.112,s>0.)
			_slot(Channel.LIPS,0.,-.40)
			_band(0.,-.281,.481,-.132,-.317,Color("360838"),0,.056)
			_band(.213,-.36,.095,.002,-.128,PEARL,1,.025)
		2:
			for s in [-1.,1.]:
				_brow(s,.011,.228)
				_eye(s,.276,-.13)
				_pupil(.276*s,-.13,.124,.131)
			_snarl()
		3:
			for s in [-1.,1.]:
				_arch(s,.405,.027,s*.097)
				_eye(s,.308,.164)
				_pupil(s*.308,.164,.126,.129,true)
			_slot(Channel.LIPS,.0,-.30)
			_grit(0.,-.295,.571,.184,.0)
		4:
			for s in [-1.,1.]:
				_brow(s,.443,-.08)
				_eye(s,.327,.161)
				_squeeze(s,.327,.161)
			_slot(Channel.LIPS,0.,-.29)
			_wobble(.0,-.309,.388,.093)
		5:
			_slot(Channel.LIPS,.0,-.449)
			_band(0.,-.307,.385,-.061,-.321,Color("8c3112"),0,.025)
			_band(.0,-.554,.202,.061,-.044,ROSE,1,.016)
	_effort()


func _impact(second: bool) -> void:
	match _skin:
		0: # A laugh is knocked out of rhythm. One eye still smiles.
			for s in [-1.,1.]:
				if s < 0. and not second:
					_arch(s,.413,.051,-.036)
				_eye(s,.306,.145)
				if (s<0.) != second:
					_squeeze(s,.302,.152)
				else:
					_arc(s*.31,.065,.183,.174,.082,_ink,0,-.017*s)
			_slot(Channel.LIPS,0.,-.308)
			if second:
				_band(0.,-.15,.579,-.097,-.528,Color("8a3b0d"),0,.067)
				_band(0.,-.196,.521,-.068,-.225,PEARL,1,.063)
				_band(.041,-.579,.264,.065,-.057,Color("fc7460"),2,.025)
			else:
				_band(.0,-.177,.584,-.093,-.36,Color("773109"),0,-.052)
				_band(.0,-.218,.533,-.065,-.231,PEARL,1,-.052)
			_cheeks(-.038)
		1: # Maintain the slanted brow and one very pointed smile.
			for s in [-1.,1.]:
				_brow(s,.163 if s<0. else .092,.188 if s>0. else (.26 if second else .088))
				_eye(s,.31,.04)
				if s<0. and not second:
					_squeeze(s,.32,-.034)
				else:
					_pupil(.30*s,-.085,.114,.142 if s<0. or not second else .073,s>0.)
			_slot(Channel.LIPS,0.,-.404)
			_band(0.,-.345,.456,-.116,-.295,Color("370736"),0,.102 if second else -.033)
			var y := -.359 if second else -.436
			_band(.216,y,.083,.004,-.135,PEARL,2,.02)
		2: # Bite down, then glare at the attacker under the pulsing vein.
			for s in [-1.,1.]:
				_brow(s,.022 if second else .035,.228 if s<0. else .199)
				_eye(s,.301,.014)
				if second:
					_pupil(s*.277,-.132,.127,.154,true)
				else:
					_squeeze(s,.299,-.132)
			_slot(Channel.LIPS,.0,-.507)
			if second:
				_snarl()
			else:
				_band(0.,-.641,.39,.292,.026,_ink,0,.029)
				_band(0.,-.568,.306,.161,.03,PEARL,1,.028)
			_anger()
		3: # A surprised eye, pinched lid, crooked chattering teeth.
			for s in [-1.,1.]:
				_eye(s,.323,.197)
				if (s>0.) != second:
					_squeeze(s,.317,.18)
				else:
					_pupil(s*.304,.214,.123,.17,true)
				_arch(s,.458,.052,.033*s)
			_slot(Channel.LIPS,0.,-.30)
			_grit(.0,-.295,.571,.184,.072 if not second else -.042)
			_slot(Channel.ACCENT,0.,.06)
			_shiver(-1.,.587,.086)
			_shiver(1.,.587,.086)
		4: # Uneven eyes and a queasy mouth which rolls to one side.
			for s in [-1.,1.]:
				_brow(s,.546,-.165)
				_eye(s,.345,.258)
				if s<0. or second:
					_pupil(s*.335,.095,.109,.138 if s<0. else .09)
				else:
					_squeeze(s,.341,.089)
			_slot(Channel.LIPS,0.,-.291)
			_wobble(.0,-.346,.384,.088 if second else -.082)
			_slot(Channel.ACCENT,-.4,.67)
			_stress(-.519,.706,Color("53834b"))
		5: # The two physical hearts remain the only eyes.
			_slot(Channel.LIPS,0.,-.436)
			if second:
				_band(.0,-.294,.385,-.054,-.327,Color("9f4817"),0,.058)
				_band(.0,-.54,.207,.059,-.046,ROSE,1,.036)
			else:
				_wobble(.0,-.437,.224,.054)
			_cheeks(-.25)


# A pair of heart silhouettes for the detached shadow. No pupils or
# visible underprint on the ball, including during the heart transfer.
func _heart_shadows() -> void:
	for s in [-1.,1.]:
		var center := Vector2(.333*s,.143)
		_slot(Channel.HEART_L if s<0. else Channel.HEART_R,center.x,center.y)
		var hub := _xy.size()
		_v(center,Color.BLACK,0)
		for i in 49:
			var a := TAU*i/48.
			var h := Vector2(pow(sin(a),3.),(13.*cos(a)-5.*cos(2.*a)-2.*cos(3.*a)-cos(4.*a))/16.)
			_v(center+.267*h.rotated(-.245*s),Color.BLACK,0)
			if i>0:
				_tri(hub,hub+i,hub+i+1)


func _stress(x:float,y:float,col:Color) -> void:
	for j in 3:
		var p := Vector2(x+.088*j,y+.054*j)
		_curve(p,p-Vector2(.026,.072),p-Vector2(.021,.12-.017*j),.027,col,0,.53)


func _wobble(x:float,y:float,w:float,h:float) -> void:
	var n := 48
	for i in n+1:
		var u := 2.*i/n-1.
		var pos := y+h*sin(PI*u*1.42+.26)
		var thickness := .052*pow(maxf(.0,1.-u*u),.31)
		for j in 4:
			_v(Vector2(x+w*u,pos+thickness*(2.*j/3.-1.)),_ink,0)
		if i>0:
			_stitch(4)


func _cold(brace:bool) -> void:
	match _skin:
		0: # The grin freezes in place, lifting at only one corner.
			for s in [-1.,1.]:
				_arch(s,.417,.048,-.047*s)
				_eye(s,.31,.158)
				if brace and s>0.:
					_squeeze(s,.307,.143)
				else:
					_arc(s*.312,.098,.161,.135,.064,_ink,0,-s*.009)
			_slot(Channel.LIPS,0.,-.327)
			if brace:
				_band(0.,-.21,.477,-.044,-.277,Color("744025"),0,-.026)
				_band(.0,-.254,.419,-.038,-.168,SNOW,1,-.025)
			else:
				_band(.0,-.114,.585,-.084,-.48,Color("694125"),0,.028)
				_band(.0,-.167,.51,-.044,-.292,SNOW,1,.028)
				_curve(Vector2(-.403,-.277),Vector2(0.,-.442),Vector2(.403,-.247),.013,Color("509ec3"),2)
			_slot(Channel.ACCENT,0.,.058)
			_shiver(-1.,.601,.051)
			_shiver(1.,.601,.051)
		1: # The raised brow betrays an otherwise determined smirk.
			for s in [-1.,1.]:
				_brow(s,.112 if s<0. else .07,.196)
				_eye(s,.305,.0)
				if brace and s<0.:
					_squeeze(s,.304,-.094)
				else:
					_pupil(.30*s,-.078,.102,.151 if s<0. else .101,true)
			_slot(Channel.LIPS,0.,-.39)
			if brace:
				_band(.0,-.416,.28,.058,-.129,Color("281239"),0,-.009)
				_band(.106,-.373,.073,.0,-.126,SNOW,1,-.014)
			else:
				_band(.0,-.307,.397,-.072,-.245,Color("281239"),0,.083)
				_band(.18,-.337,.081,.012,-.149,SNOW,1,.028)
			_slot(Channel.ACCENT,-.36,.596)
			_stress(-.46,.597,FROST)
		2: # The brow stays furrowed; the pulsing vein turns pale blue.
			for s in [-1.,1.]:
				_brow(s,.023,.191)
				_eye(s,.316,.018)
				if brace:
					_arc(s*.287,-.113,.127,.011,.046,_ink,0,.067*s)
				else:
					_pupil(s*.276,-.095,.102,.128)
			_slot(Channel.LIPS,0.,-.427)
			_grit(0.,-.427,.422 if brace else .349,.083 if brace else .129,.012)
			_anger()
		3: # Cold even for the ice fighter. Tiny glints hang in the wide stare.
			for s in [-1.,1.]:
				_eye(s,.312,.223)
				if brace:
					_squeeze(s,.309,.204)
				else:
					_pupil(.31*s,.219,.139,.183,true)
				_arch(s,.494,.048,-s*.065)
			_slot(Channel.LIPS,0.,-.257)
			_grit(.0,-.257,.619,.193)
			_slot(Channel.ACCENT,.0,.12)
			_shiver(-1.,.606,.16)
			_shiver(1.,.606,.16)
		4: # A lopsided droop and a little puckered wave.
			for s in [-1.,1.]:
				_brow(s,.592,-.244)
				_eye(s,.331,.261)
				if brace and s<0.:
					_pupil(s*.32,.109,.093,.116)
				else:
					_arc(s*.32,.15,.132,-.073,.054,_ink,0,.036*s)
			_slot(Channel.LIPS,0.,-.269)
			_wobble(.0,-.287,.26 if brace else .343,-.07 if brace else .072)
			_slot(Channel.ACCENT,0.,.06)
			_shiver(-1.,.552,-.066)
			_shiver(1.,.552,-.066)
		5: # Hearts on, lips pursed, two small cold streaks on each cheek.
			_slot(Channel.LIPS,0.,-.421)
			_oval(0.,-.405,.154,.135,Color("863613"))
			_oval(.0,-.452,.101,.05,Color("ffa08d"),1)
			_slot(Channel.ACCENT,0.,-.28)
			_shiver(-1.,.441,-.276)
			_shiver(1.,.441,-.276)

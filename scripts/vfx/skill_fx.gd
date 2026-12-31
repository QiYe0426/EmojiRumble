extends RefCounted
## One small atlas and the same MultiMesh as the regular punches. Special
## effects are sampled by elapsed time, independent of the display frame rate.

const Rules = preload("res://scripts/sim/match.gd")
const Guide = preload("res://scripts/guides/volume_guide.gd")
const NIGHT := Color("#551091")
const VIOLET := Color("#d798ff")
const DURATION := [.54,.55,.425,.46,.52,.515]
const HONEY := Color("#ffac14")
const PURPLE := Color("#a145ff")
const FIRE := Color("#ff451b")
const ICE := Color("#20cfff")
const MINT := Color("#97ff43")
const PINK := Color("#ff478c")
const LIGHT := Color("#fffdf3")
const AMBER := Color("#ff6021")
const LILAC := Color("#f6deff")
const MAGMA := Color("#a51223")
const BLUE := Color("#1571ef")
const FROST := Color("#a6f8ff")
const PLUM := Color("#601784")
const ROSE := Color("#b62069")

# Instance codes below five are the primitive shapes in impact.gd.
enum {NOTE = 5, DEMON, FIST, SHARD, PUFF, HEART, FLAKE, BUBBLE}


static func atlas() -> Texture2D:
	var svg := """<svg xmlns="http://www.w3.org/2000/svg" width="512" height="256" viewBox="0 0 512 256">
	<g stroke-linecap="round" stroke-linejoin="round">
	<g stroke="#ff9612" stroke-width="7" fill="#fff372">
	<path d="M34 76 V31 L108 14 V82 C108 112 67 112 69 87 Q71 72 91 70 V43 L51 53 V93 C51 121 11 123 12 101 Q12 83 34 76Z"/>
	</g><path fill="white" d="M70 56 L75 65 L85 69 L75 73 L70 83 L66 73 L56 69 L66 65Z"/>
	<g transform="translate(128 0)">
	<path fill="#5d149c" stroke="#c361ff" stroke-width="6" d="M8 9Q22 31 42 30Q64 21 86 30Q106 31 120 9Q122 47 106 57Q126 84 100 100L107 83Q87 108 64 123Q65 107 52 104L49 118Q17 100 20 76L10 94Q3 67 22 57Q6 44 8 9Z"/>
	<path fill="#bc49ff" d="M16 27Q26 36 41 38L26 48Z M112 27Q102 36 87 38L102 48Z M28 74Q30 99 63 109L54 94Q81 105 95 82Q52 99 28 74Z"/>
	<path fill="#fff1ff" d="M27 48L57 60Q36 76 27 48Z M101 48L71 60Q92 76 101 48Z M33 71Q64 84 95 71L80 93L78 80H50L48 93Z"/>
	</g>
	<g transform="translate(256 0)">
	<path fill="#ff430b" stroke="#df2820" stroke-width="5" d="M13 37 Q4 67 30 91 L28 73 L46 105 L48 88 L64 123 L91 81 L90 101 Q127 64 112 36Z"/>
	<path fill="#fff57b" d="M31 56 L41 85 L48 69 L65 103 L80 64 L86 79 L103 48Z"/>
	<path fill="#ff8a15" stroke="#a62b19" stroke-width="6" d="M16 31 Q18 15 40 20 Q47 5 63 15 Q78 4 90 20 Q110 13 113 33 L109 53 Q104 77 80 79 L42 78 Q13 71 16 31Z"/>
	<g fill="#ffce40" stroke="#bd3319" stroke-width="5">
	<rect x="15" y="21" width="25" height="34" rx="10"/><rect x="39" y="13" width="26" height="43" rx="10"/>
	<rect x="64" y="13" width="26" height="42" rx="10"/><rect x="89" y="21" width="24" height="32" rx="10"/>
	<path d="M25 67 Q15 44 39 45 L69 47 Q83 47 76 60 H58 Q60 80 40 79Z"/>
	</g>
	<path stroke="#ffffce" stroke-width="6" d="M25 31 H31 M48 22 H56 M73 22 H82 M98 30 H103"/>
	</g>
	<g transform="translate(384 0)">
	<path fill="#29b9ff" stroke="#e4ffff" stroke-width="6" d="M64 5 L104 49 L65 122 L24 50Z"/>
	<path fill="#a6fbff" d="M64 9 L64 53 L29 49Z M66 116 L65 53 L100 49Z"/>
	<path fill="white" d="M64 11 L99 49 L65 53Z"/>
	</g>
	<g transform="translate(0 128)">
	<path fill="#84ca30" stroke="#4aa52a" stroke-width="4" d="M14 61 Q4 34 32 36 Q48 2 80 23 Q110 17 110 50 Q138 75 106 96 Q100 118 66 110 Q43 120 31 103 Q-6 102 14 61Z"/>
	<path fill="#c6ff45" d="M18 67 Q8 35 36 40 Q49 8 76 30 Q99 20 105 54 Q126 74 98 87 Q86 76 67 87 Q47 69 27 85 Q5 81 18 67Z"/>
	<path fill="none" stroke="#efff98" stroke-width="8" d="M29 55 Q29 48 42 47 Q49 30 62 34"/>
	</g>
	<g transform="translate(128 128)">
	<path fill="#ff3e83" stroke="#fff4f8" stroke-width="7" d="M64 112 C-42 46 30 -15 64 37 C98 -15 170 46 64 112Z"/>
	<path fill="#ff86ac" d="M20 54 Q30 7 64 45 Q74 24 96 27 Q119 32 104 60 Q88 36 64 63 Q40 37 20 54Z"/>
	<path fill="none" stroke="white" stroke-width="8" d="M29 50 Q31 38 43 38"/>
	</g>
	<g transform="translate(256 128)" stroke="#e2fcff" stroke-width="10" fill="none">
	<path d="M64 10 V118 M17 37 L111 91 M17 91 L111 37 M46 20 L64 38 L82 20 M46 108 L64 90 L82 108 M16 60 L41 51 L36 24 M16 68 L41 77 L36 104 M112 60 L87 51 L92 24 M112 68 L87 77 L92 104"/>
	<path fill="#23ceff" d="M64 44 L82 54 V74 L64 84 L46 74 V54Z"/>
	</g>
	<g transform="translate(384 128)">
	<circle cx="64" cy="64" r="53" fill="#acff31" fill-opacity=".4" stroke="#efff92" stroke-width="8"/>
	<path fill="none" stroke="white" stroke-width="12" d="M31 54 Q34 35 53 32"/>
	<circle cx="90" cy="87" r="7" fill="#eaff83"/>
	</g>
	</g></svg>"""
	var pixels := Image.new()
	if pixels.load_svg_from_string(svg) != OK:
		push_error("Could not draw ability icons")
		pixels = Image.create(4,2,false,Image.FORMAT_RGBA8)
		pixels.fill(Color.TRANSPARENT)
	pixels.fix_alpha_edges()
	pixels.generate_mipmaps()
	return ImageTexture.create_from_image(pixels)


static func _floor_point(p: Vector3, caster: Vector3) -> Vector3:
	p.y = Rules.Cover.floor_at(p,caster.y+.22)+.12
	return p


# The crystal at the caster's hands owns the centre. Particles converge on
# its perimeter in the plane normal to the actual (slow-turning) shot.
const MUZZLE:=1.1
const PULSE_SECONDS:=.34
const SHARD_SHADE:=[BLUE,FROST,ICE]
const SHARD_LIGHT:=[ICE,Color.WHITE,FROST]

static func _chip(fx,at:Vector3,long_axis:Vector3,size:float,alpha:float) -> void:
	# Turn the narrow facet toward the eye, including when viewed side-on.
	var across:Vector3=fx._eye.cross(long_axis)
	if across.length_squared()<.02:
		across=fx._right
		long_axis=fx._up
	fx._stamp(SHARD,at,across.normalized()*size*.95,long_axis*size,Color.WHITE,alpha)


static func _gather(fx,origin:Vector3,dir:Vector3,side:Vector3,up:Vector3,level:float,full_age:float) -> void:
	var strength:=smoothstep(.015,.21,level)
	if strength<=0.: return
	var reach:=Rules.Cover.clearance(origin,dir,MUZZLE,.04)
	if reach<.2: return
	var hub:=origin+dir*reach
	var clock:=level*Rules.ICE_CHARGE_FULL+maxf(full_age,0.)
	var heat:=smoothstep(.08,.99,level)
	var radius:=.65+.24*heat+.036*sin(clock*6.7)
	var twist:=clock*.54+level*level*1.32
	# Uneven travel times keep individual glints moving during an indefinite hold.
	for i in 16:
		var progress:=fposmod(clock*(.76+.14*(i%4))+i*.61803,1.)
		var alpha:=strength*smoothstep(0.,.21,progress)*(1.-smoothstep(.79,1.,progress))
		if alpha<.03: continue
		var phi:=i*2.39996+twist+.38*progress
		var ray:=side*cos(phi)+up*sin(phi)
		var across:=dir.cross(ray)
		var span:=(1.-progress*progress)*(.79+.13*(i%5))
		var at:=hub+ray*(radius+span)-dir*(.35*span)
		alpha*=smoothstep(.5,1.65,fx._camera_position.distance_to(at))
		if alpha<.03 or Rules.Cover.blocked(hub,at): continue
		var half:=(.075+.023*(i%4))*(.72+heat*.63)
		var axis:=(ray-across*(.37-.23*progress)).normalized()
		_chip(fx,at,axis,half,alpha)
		if i%3==0:
			fx._stamp(fx.TWINKLE,at,fx._right*half*.85,fx._up*half*1.21,FROST,alpha*.94)
		else:
			fx._stamp(fx.LINE,at+axis*half*1.35,-axis*half*1.5,across*.021,ICE,alpha*.78)
	if full_age<0.: return
	# Only the small inner accents loop. The fracture ring fires just once.
	for i in 6:
		var a:=i*TAU/6.+twist
		var ray:=side*cos(a)+up*sin(a)
		var at:=hub+ray*(radius+.12)+dir*.035
		var flash:=.5+.5*cos(6.6*clock+i*2.2)
		fx._stamp(fx.TWINKLE,at,fx._right*(.10+flash*.1),fx._up*(.13+flash*.16),FROST,.49+flash*.48)
	if full_age<PULSE_SECONDS:
		_fracture(fx,hub,dir,side,up,full_age/PULSE_SECONDS,.76)


# A radial pressure front, with ballistic chips that fly independently of
# the ring. All movement is relative to the shot, never a vertical draft.
static func _fracture(fx,hub:Vector3,dir:Vector3,side:Vector3,up:Vector3,t:float,power:float) -> void:
	var travel:=1.-(1.-t)*(1.-t)
	var fade:=1.-smoothstep(.21,1.,t)
	var radius:=1.+travel*1.65*power
	var offset:Vector3=fx._camera_position-hub
	var axial:=offset.dot(dir)
	var gap:=(offset-dir*axial).length()-radius
	fade*=smoothstep(.14,.92,axial*axial+gap*gap)
	var split:=.94+.08*cos(PI*t)
	fx._stamp(fx.PRESSURE,hub,side*radius,up*radius,FROST,fade*.85,travel*.48,.057-.039*travel)
	fx._stamp(fx.ARC,hub,side*radius*split,up*radius*split,ICE,fade*.78,.018-.012*travel)
	for i in 14:
		var phi:=i*2.39996
		var ray:=side*cos(phi)+up*sin(phi)
		var tangent:=dir.cross(ray)
		var distance:=(.98+.21*(i%5))*power*travel
		var delta:=ray*(.82+distance)+dir*(distance*.17)-Vector3.UP*(.27*t*t)
		var at:=hub+delta
		var opacity:=fade*smoothstep(.5,1.65,fx._camera_position.distance_to(at))
		if opacity<.03 or Rules.Cover.blocked(hub,at): continue
		var tip:=(ray+tangent*(.23+sin(i*2.3)*travel)).normalized()
		var size:=(.115+.043*(i%4))*power*(1.-t*.57)
		_chip(fx,at,tip,size,opacity)
		if i%2==0:
			fx._stamp(fx.MIST,hub+delta*.87,ray*.39,tangent*.54,ICE,opacity*.49,i+travel)
		else:
			fx._stamp(fx.LINE,at-ray*size,ray*size*1.54,tangent*size*.12,FROST,opacity*.92)


static func windup(fx, skin: int, p: Vector3, dir: Vector3, t: float, full_age:=-1.) -> void:
	var right: Vector3 = fx._right
	var up: Vector3 = fx._up
	var side := dir.cross(Vector3.UP).normalized()
	var normal := side.cross(dir)
	var k := 1.-t
	var compress := smoothstep(.0,1.,t)
	var alpha := .40+.60*smoothstep(.0,.24,t)
	match skin:
		0:
			# A compressed beat at the feet, with two spring-loaded notes.
			var r := 1.45-.67*compress+.1*sin(TAU*t)
			var foot := p-Vector3.UP*(.70+.15*compress)
			fx._ring(foot-Vector3.UP*.05,r*1.17,AMBER,.065,alpha*.71)
			fx._stamp(fx.ECHO,foot,side*r,dir*r,HONEY,alpha,5.*t)
			for i in 12:
				var a := i*TAU/12.+t*.42
				var height := (.16+.12*sin(11.*t+i*2.62))*(1.-compress*.56)
				var pos := foot+Vector3(cos(a)*r,height,sin(a)*r)
				fx._stamp(fx.STRIP,pos,right*.054,Vector3.UP*height,HONEY if i%2 else LIGHT,alpha*.91)
			for sign_x: int in [-1,1]:
				var pos := p+right*sign_x*(1.14-.29*compress)+up*(.46-.74*t+.23*sin(PI*t))
				var lift := .34*k
				fx._stamp(NOTE,pos,(right+up*sign_x*lift)*.24,up*(.29-.12*compress),Color.WHITE,alpha)
		1:
			# Curved horns snap shut, leaving a fine violet seam.
			for sign_x: int in [-1,1]:
				var horn := (right*sign_x*.55+up).normalized()
				var at := p+right*sign_x*(1.28-.65*compress)+up*(.11+.54*t)
				var outside := (up*.55-right*sign_x).normalized()
				fx._stamp(fx.SCYTHE,at-outside*.074,horn*.79,outside*.39,PURPLE,alpha*.79,.48)
				fx._stamp(fx.SCYTHE,at,horn*.55,outside*.22,NIGHT,alpha,.41)
				fx._stamp(fx.WEDGE,at+horn*.39,horn*.24,outside*.085,VIOLET,alpha)
				for j in 3:
					var base := p+side*sign_x*(.72+.37*j)-Vector3.UP*.73
					var axis := (Vector3.UP-side*sign_x*.31).normalized()
					var length := (.29+.15*j)*(.68+.50*t)
					fx._stamp(fx.MIST,base,side*.43,up*.39,NIGHT,alpha,.73*j+t*3.)
					fx._stamp(fx.FLARE,base+axis*length,-axis*length,side*.16,PURPLE,alpha*.74,5.*t+j)
			fx._stamp(fx.STRIP,p-Vector3.UP*.85+dir*.45,dir*.48,side*.055,PURPLE,alpha)
		2:
			# The two intake rings close towards the launch point.
			for j in 2:
				var q := clampf(t*1.35-j*.33,0.,1.)
				var center := p+dir*(1.65-.99*q)
				var r := 1.31-.77*q
				fx._stamp(fx.ARC,center,side*r,normal*r,FIRE if j==0 else HONEY,alpha,.049+.055*q)
			for i in 6:
				var a := i*TAU/6.+t*.61
				var radial := side*cos(a)+normal*sin(a)
				var pos := p+dir*(.90+.3*k)+radial*(1.32-.61*compress)
				fx._stamp(fx.MIST,pos,radial*.47,dir*.5,FIRE,alpha*.68,i+t*4.)
				fx._stamp(fx.FLARE,pos+dir*.47,-dir*.57,radial*.17,FIRE,alpha,12.*t+i)
				fx._stamp(fx.WEDGE,pos,-dir*(.27+.18*t),radial*.088,HONEY,alpha)
		3:
			_gather(fx,p,dir,side,normal,t,full_age)
		4:
			# Uneven bubbles climb and swell before the spill.
			fx._stamp(fx.ECHO,p-Vector3.UP*.81,side*1.43,dir*1.43,PLUM,.91*alpha,4.*t)
			fx._ring(p-Vector3.UP*.79,1.26,MINT,.067,alpha)
			for i in 7:
				var q := clampf(1.55*t-.085*i,0.,1.)
				var a := TAU*i/7.+q*.74
				var pos := p+Vector3(cos(a),0,sin(a))*(.91-.18*q)
				pos.y += -.79+.94*q+.16*sin(3.3*i)
				var size := .056+(.13+.051*(i%3))*q
				var base := pos-Vector3.UP*(.08+.82*q)
				fx._stamp(fx.MIST,base,right*.57,up*.33,PLUM,alpha*.79,i+3.*t)
				fx._stamp(PUFF,base,right*.29,up*.22,Color.WHITE,alpha*.84)
				fx._stamp(BUBBLE,pos,right*size,up*size,Color.WHITE,alpha)
		5:
			# Two hearts draw together, then beat once in unison.
			for sign_x: int in [-1,1]:
				var pos := p+right*sign_x*(1.18-.55*compress)+up*(.09+.72*compress)
				var size := .21+.15*sin(t*PI)
				for j in 3:
					var wing := (right*sign_x+up*(.71-.39*j)).normalized()
					var feather := pos+wing*(.26+.13*k)-up*(.37+.14*j)
					fx._stamp(fx.SCYTHE,feather,wing*(.57-.093*j),up*.17,PINK,alpha,.53)
					fx._stamp(fx.TWINKLE,feather+wing*.54,right*.13,up*.19,LILAC,alpha)
				fx._stamp(HEART,pos,(right+up*sign_x*.27)*size,up*size,Color.WHITE,alpha)
			var r := 1.08+.16*sin(t*TAU)
			fx._stamp(fx.BLOOM,p+up*.17,right*r,up*r,PINK,.74*alpha,.035)


static func slice(fx, p: Vector3, t: float, phase: float) -> void:
	var ray: Vector3 = fx._right * (.78 if sin(phase)>0 else -.78) + fx._up*.626
	var across: Vector3 = fx._eye.cross(ray)
	var k := 1.-t
	var half := ray*(.82+.55*(1.-k*k))
	p += ray*t*.32
	fx._stamp(fx.LINE,p,half,across*.195*k,Color("#6816d8"),k)
	fx._stamp(fx.LINE,p,half*.95,across*.069*k,Color("#ffe1ff"),k)
	fx._stamp(fx.LINE,p-across*.14,half*.72,across*.047*k,PURPLE,k)
	for i in [-1,1]:
		var at: Vector3 = p+ray*i*(.56+.65*t)
		fx._stamp(fx.TWINKLE,at,across*.22*k,ray*.34*k,Color("#ffcaff"),k)


static func pull(fx, c, _t: float) -> void:
	# Measured progress includes hitstop and display interpolation. Advance
	# only the last fraction ourselves when the final live sample is gone.
	var u: float = c.age/Rules.DEVIL_RUN
	if c.pull_progress >= 0.:
		u = c.pull_progress+maxf(0.,c.age-c.pull_sample)/Rules.DEVIL_RUN
	if u >= 1.:
		return
	var tip: Vector3 = c.anchor
	var open := smoothstep(.0,.18,u)
	var close := smoothstep(.50,.99,u)
	var opacity := open*(1.-smoothstep(.71,1.,u))
	var radius := (.20+.36*open)*(1.-.88*close)
	var tint := VIOLET if c.value>0 else PURPLE
	# Recess the disc slightly to let the actor's tapered silhouette cover
	# its centre. A single small quad carries the core and both spiral arms.
	var rot: float = .29*sin(c.phase)
	var across: Vector3 = fx._right*cos(rot)+fx._up*sin(rot)
	var vertical: Vector3 = fx._eye.cross(across)
	fx._stamp(fx.VORTEX,tip-fx._eye*.075,across*radius,vertical*(radius*.85),
		tint,opacity*.96,u,c.phase)
	var delta: Vector3 = tip-c.p
	if delta.length_squared() < .032:
		return
	var emit: Vector3 = c.p.lerp(c.target,.62*u)-Vector3.UP*.05
	var axis := (tip-emit)*.5
	var normal := axis.cross(Vector3.UP).cross(axis).normalized()
	var turn: float = c.phase+3.6*u+2.35*u*u
	var cross_section := normal.rotated(axis.normalized(),.42*sin(turn))*(.68-.33*close)
	fx._stamp(fx.CURRENT,emit+axis,axis,cross_section,tint,opacity*.79,smoothstep(.0,.90,u),c.phase)


static func _streams(fx, center: Vector3, side: Vector3, along: Vector3, age: float, index: int, distance: float) -> void:
	var t := clampf(age/.205,0.,1.)
	var fade := smoothstep(.0,.14,t)*(1.-smoothstep(.61,1.,t))
	if fade < .01:
		return
	var progress := 1.-(1.-t)*(1.-t)
	var tip := center-Vector3.UP*.68
	var width := Rules.cone_radius(1,distance)
	var core := Rules.cone_radius(1,distance,true)
	for hand: int in [-1,1]:
		var angle := index*2.4+hand*1.38
		var rise := .53+.14*sin(angle+progress*2.)
		var start := tip+side*hand*width*.96+Vector3.UP*rise
		var axis := (tip-start)*.5
		var tilt := hand*(.31+.34*progress)
		var across := (Vector3.UP*cos(tilt)+along*sin(tilt))*.68
		fx._stamp(fx.CURRENT,start+axis,axis,across,PURPLE,.72*fade,progress,angle)
		var ember := start.lerp(tip,progress)
		ember.y += .61*sin(PI*t)
		var toward := -side*hand
		fx._stamp(fx.MIST,ember,toward*.51,Vector3.UP*.44,NIGHT,fade*.88,angle+t*4.)
		fx._stamp(fx.SCYTHE,ember,toward*.52,Vector3.UP*.21,VIOLET,fade,.29)
		var fang := tip+side*hand*core
		var blade := (Vector3.UP+along*.41-toward*.20).normalized()
		var length := .12+.44*sin(t*PI)
		fx._stamp(fx.SCYTHE,fang+blade*length,blade*length,side*hand*.24,NIGHT,fade,.49)
		fx._stamp(fx.WEDGE,fang+blade*length,blade*length,side*.11,VIOLET,fade)
	if fx._weight>.54:
		fx._stamp(fx.VOLT,tip+Vector3.UP*.085,along*.63,side*.31,PURPLE,fade*.91)
	if index%2==0:
		var size := .48+.087*(1.-progress)
		var ghost := center+Vector3.UP*(.08+.19*progress)
		fx._stamp(DEMON,ghost,fx._right*size,fx._up*size,Color.WHITE,fade*.55)


static func trail(fx, c) -> void:
	var side := Vector3(c.dir.z,0.,-c.dir.x).normalized()
	var normal:Vector3=c.dir.cross(side)
	# Two moving fangs ride the leading edge. Stop as soon as the actual
	# sampled tip stops so this cannot turn into a phantom strike.
	var front_age: float = c.age-c.stamps[-1]
	var snap := 1.-smoothstep(.025,.105,front_age)
	if snap>0.:
		var rise := 1.-smoothstep(.0,.09,c.age)
		var distance: float = (c.path[-1]-c.p).dot(c.dir)
		var center: Vector3 = c.p+c.dir*distance
		for core: bool in [false,true]:
			var radius := Rules.cone_radius(1,distance,core)
			if radius>.25:
				fx._stamp(fx.ARC,center,side*radius,normal*radius,LILAC if core else PURPLE,
					snap*.64,.029 if core else .016)
		for hand: int in [-1,1]:
			var fang: Vector3 = c.path[-1]+side*(hand*(.76+.38*rise))
			var lift: Vector3 = normal*.57+c.dir*(.26+.23*rise)
			fx._stamp(fx.SCYTHE,fang,lift*1.43,side*hand*.53,NIGHT,snap*.93,.54)
			fx._stamp(fx.SCYTHE,fang,lift*1.17,side*hand*.39,PURPLE,snap,.41)
			fx._stamp(fx.WEDGE,fang+lift*.88,lift*.41,side*hand*.093,VIOLET,snap)
			for j in 3:
				var r := .25+.26*j
				var pos: Vector3 = fang-c.dir*r-Vector3.UP*(.13+j*.18)
				fx._stamp(fx.LINE,pos,c.dir*r,side*.119,LILAC if j==1 else PURPLE,snap)
	for i in range(c.path.size()-1,0,-1):
		var age: float = c.age-c.stamps[i]
		if age > .235:
			break
		var a: Vector3 = c.path[i-1]
		var b: Vector3 = c.path[i]
		var front: float = (b-c.p).dot(c.dir)
		var back: float = (a-c.p).dot(c.dir)
		if front <= back:
			continue
		var k := 1.-smoothstep(.035,.235,age)
		var tail := 1.-smoothstep(.035,.235,c.age-c.stamps[i-1])
		var half := (b-a)*.5
		var mid := a+half
		var low := mid-normal*.76
		fx._stamp(fx.RIFT,low,half,side*Rules.DEVIL_WIDTH,Color.WHITE,k,back,front,tail/maxf(.001,k))
		# Fixed distances from the launch point keep every curve anchored.
		# Interpolating the birth time also handles skipped render frames.
		var index := maxi(0,floori((back-.58)/1.32)+1)
		var mark := .58+index*1.32
		while mark <= front:
			var ratio := (mark-back)/(front-back)
			var born := lerpf(c.stamps[i-1],c.stamps[i],ratio)
			_streams(fx,a.lerp(b,ratio),side,c.dir,c.age-born,index,mark)
			index += 1
			mark = .58+index*1.32


static func draw(fx, skin: int, p: Vector3, dir: Vector3, extent: float, t: float, ice_level:=1.) -> void:
	match skin:
		0: _laugh(fx,p,extent,t)
		2: _rocket(fx,p,dir,extent,t)
		3: _freeze(fx,p,dir,extent,t,ice_level)
		4: _spill(fx,p,t)
		5: _heart(fx,p,dir,extent,t)


static func _laugh(fx, p: Vector3, extent: float, t: float) -> void:
	var go := 1.-pow(1.-minf(1.,t*1.75),3.)
	var radius := lerpf(.87,extent,go)
	var bounce := absf(sin(PI*t*2.66))*(1.-t)
	var fade := 1.-smoothstep(.41,.91,t)
	# Rebound in two pulses. The first stays low and the echo hops over it.
	fx._radius(p-Vector3.UP,radius,HONEY,fade*.83)
	var foot := p-Vector3.UP*.76
	fx._ring(foot,radius*1.01,AMBER,.055,fade*.75)
	fx._stamp(fx.ECHO,foot,Vector3.RIGHT*radius*.79,Vector3.BACK*radius*.79,AMBER,fade*.9,5.*t)
	var spokes := 12 if fx._weight>.55 else 8
	for i in spokes:
		var a := i*TAU/spokes+.095*go
		var ray := Vector3(cos(a),0,sin(a))
		var rim := _floor_point(p+ray*(radius-.23),p)
		if absf(rim.y-p.y)>2.6:
			continue
		var pulse := absf(sin(PI*(2.24*t+.33*(i%3))))
		var high := (.19+.59*pulse)*(1.-.59*t)
		var colour := HONEY if i%2 else AMBER
		var tangent := Vector3.UP.cross(ray)
		var wedge := (Vector3.UP+ray*.51)*high
		fx._stamp(fx.WEDGE,rim+wedge,wedge,fx._right*.125,colour,fade)
		fx._stamp(fx.SCYTHE,rim+Vector3.UP*.04,tangent*radius*.19,Vector3.UP*high*.73,colour,fade,.47)
		fx._stamp(fx.LINE,rim-ray*(.63+.27*pulse),ray*(.53+.37*pulse),tangent*.13,LIGHT,fade*.94)
		if i%2==0:
			var hop := rim+wedge*1.74+Vector3.UP*(t*.61)
			fx._stamp(fx.TWINKLE,hop,fx._right*.15,fx._up*.23,LIGHT,1.-smoothstep(.63,1.,t))
	for j in 2:
		var u := clampf((t-j*.16)*1.75,0.,1.)
		if u<=0. or u>=1.:
			continue
		var r := lerpf(.88,extent-.15-j*.52,1.-pow(1.-u,2.6))
		var point := p-Vector3.UP*(.73-.46*sin(PI*u)-j*.20)
		fx._stamp(fx.ECHO,point,Vector3.RIGHT*r,Vector3.BACK*r,HONEY if j==0 else LIGHT,
			(1.-smoothstep(.44,1.,u))*(.91-.39*j),u*6.+j*PI)
	var count := 8 if fx._weight>.55 else 4
	for i in count:
		var a := i*TAU/count+.26*go
		var pos := p+Vector3(cos(a),0,sin(a))*(radius-.28)
		var hop := absf(sin(t*PI*2.40+.31*i))*(1.-t)
		pos.y += -.54+hop*1.42+.67*t
		var turn := .44*sin(i*2.17+t*7.)
		var x: Vector3 = fx._right*cos(turn)+fx._up*sin(turn)
		var y: Vector3 = fx._up*cos(turn)-fx._right*sin(turn)
		var end := 1.-smoothstep(.56,1.,t)
		if i%2==0:
			fx._stamp(NOTE,pos,x*(.36-.08*bounce),y*(.27+.18*bounce),Color.WHITE,end)
		else:
			fx._stamp(fx.TWINKLE,pos,x*.20,y*(.18+.18*hop),HONEY,end)


static func _rocket(fx, p: Vector3, dir: Vector3, extent: float, t: float) -> void:
	var side := dir.cross(Vector3.UP).normalized()
	var normal:=side.cross(dir)
	var travel := 1.-pow(1.-minf(1.,t*3.1),2.)
	var reach := lerpf(.82,extent-.25,travel)
	var tip := p+dir*reach
	var fire := 1.-smoothstep(.19,.64,t)
	var fade := 1.-smoothstep(.29,.83,t)
	# A short-lived orange cone pushes the ring to full reach, followed by
	# a slower, separated fan of hot fragments on the way out.
	for j in 3:
		var wave := clampf(t*1.57-.14*j,0.,1.)
		var point := p+dir*reach*(.23+.245*j)
		var aperture := .57+.94*wave+.098*j
		var turn := .19*j+.57*wave
		var x := side*cos(turn)+normal*sin(turn)
		var y := normal*cos(turn)-side*sin(turn)
		var stroke := 1.-smoothstep(.19,.84,wave)
		fx._stamp(fx.ARC,point,x*aperture,y*aperture,MAGMA,stroke*.83,.086)
		fx._stamp(fx.ARC,point,x*aperture*.95,y*aperture*.95,HONEY,stroke,.046)
		fx._stamp(fx.MIST,point,side*aperture,normal*aperture,FIRE,stroke*.54,wave*4.)
	for i in 7:
		var a := TAU*i/7.+t*1.22
		var radial := side*cos(a)+normal*sin(a)
		var half := dir*reach*(.41-.055*(i%2))
		var at := tip-half+radial*(.53+.16*sin(PI*t))
		fx._stamp(fx.FLARE,at,half,radial*.41,FIRE,fire,17.*t+i)
		var slip := tip-dir*(reach*.45)+radial*(.96+.12*sin(PI*t+i))
		fx._stamp(fx.LINE,slip,half*.88,radial*.067,HONEY if i%2 else LIGHT,fire*.94)
	var spread := deg_to_rad(Rules.SKILL_ANGLES[2])
	var edge := 1.-smoothstep(.38,1.,t)
	if absf(dir.y)<.2:
		fx._radius(p-Vector3.UP,reach,AMBER,edge,dir,spread)
	for hand: int in [-1,1]:
		var ray := dir.rotated(normal,spread*hand)
		var foot := p+ray*reach*.69
		fx._stamp(fx.FLARE,foot,ray*reach*.31,normal*.41,FIRE,edge,17.*t)
		fx._stamp(fx.SCYTHE,foot,ray*reach*.37,side*hand*.61,HONEY,edge,.34)
		for i in 5:
			var u := clampf((t-.063*i)*1.51,0.,1.)
			var scatter := (side*hand*(.23+.124*i)+dir).normalized()
			var pos := p+scatter*reach*(.48+.49*u)
			pos.y += (.52+.24*i)*sin(u*PI)
			var axis := (scatter+Vector3.UP*(1.2-2.4*u)).normalized()
			fx._stamp(fx.WEDGE,pos,axis*(.47-.39*u),fx._eye.cross(axis)*.105,HONEY if i%2 else FIRE,1.-u)
	var r := .41+.76*smoothstep(.0,.55,t)
	fx._stamp(fx.ARC,tip-dir*.18,side*r,normal*r,HONEY,fade,.09*(1.-t))
	var twist := .39*sin(PI*t*2.)
	var size := (.64+.26*sin(PI*t))*(1.-.68*smoothstep(.25,.72,t))
	fx._stamp(FIST,tip,(fx._right+fx._up*twist)*size,(fx._up-fx._right*twist)*size,Color.WHITE,fade)
	var u := clampf((t-.23)/.77,0.,1.)
	if u>0.:
		var fan := 1.-pow(1.-u,3.)
		var count := 9 if fx._weight>.55 else 5
		for i in count:
			var a := TAU*i/count+.13
			var ray := side*cos(a)+normal*sin(a)
			var at := tip+ray*(.75+fan*(.57+.27*sin(i*3.4)))-dir*(fan*.39)
			at.y -= .83*u*u
			var axis := (ray-dir*.28).normalized()
			fx._stamp(fx.WEDGE,at,axis*(.43-.36*u),fx._eye.cross(axis)*.11,
				FIRE if i%2 else HONEY,(1.-u)*smoothstep(.0,.06,u))


static func frost_fan(fx,p:Vector3,dir:Vector3,t:float) -> void:
	var side := dir.cross(Vector3.UP).normalized()
	var up := side.cross(dir)
	var radius := (1.-pow(1.-t,3.))*Rules.ICE_FAN_RANGE
	var fade := 1.-smoothstep(.28,1.,t)
	for i in 32:
		var angle := (i+.5)*PI/32.
		var ray := side*cos(angle)+dir*sin(angle)
		var across := dir*cos(angle)-side*sin(angle)
		var tip := p+ray*radius
		if Rules.Cover.blocked(p,tip):
			continue
		fx._stamp(fx.STRIP,tip,across*radius*.051,ray*.16,ICE,.77*fade)
		fx._stamp(fx.LINE,tip-ray*.14,across*radius*.051,ray*.046,LIGHT,fade)
		if i%2==0:
			var at := tip-ray*(.5+.35*sin(i*12.))+up*(.21*sin(t*6.+i))
			fx._stamp(fx.MIST,at,across*.65,up*.45,ICE,.62*fade,i+t*2.)
			fx._stamp(FLAKE,at,fx._right*.16,fx._up*.16,FROST,fade)

static func _ice_shell(mesh:ImmediateMesh, lanes:Guide.IceLanes, alpha:float) -> void:
	# Trim both edges of each translucent panel at changes in cover.
	# A long diagonal across a blocked sector would draw through the wall.
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for sample in Guide.IceLanes.SIDES+1:
		var i:=sample%Guide.IceLanes.SIDES
		var j:=(i+1)%Guide.IceLanes.SIDES
		var d:=minf(lanes.depths[i],minf(lanes.depths[j],lanes.depths[i-1]))
		mesh.surface_set_color(Color(ICE if i%3 else BLUE,.18*alpha))
		mesh.surface_add_vertex(lanes.point(i,0.))
		mesh.surface_set_color(Color(FROST if i%3==1 else ICE,.36*alpha))
		mesh.surface_add_vertex(lanes.point(i,d))
	mesh.surface_end()

# The cut faces come from a narrow triangular ridge. All fragments share
# one dynamic surface. Their ballistic travel is sampled, including in replays.
static func _splinters(fx,lanes:Guide.IceLanes,t:float,power:float) -> void:
	var mesh:ImmediateMesh=fx._floor
	var opened:=false
	for i in range(1,Guide.IceLanes.SIDES,2):
		var depth:=lanes.depths[i]
		if depth<.6: continue
		var seed:=fposmod(i*.381966,1.)
		var u:=clampf((t-.14*seed)/.86,0.,1.)
		var opacity:float=smoothstep(.0,.14,u)*(1.-smoothstep(.49,1.,u))*fx._weight
		if opacity<.03: continue
		var along:=minf(depth*.75,.85+10.*seed*seed)
		var ray:=lanes.rays[i]
		var root:=lanes.point(i,along)
		var out:=1.-(1.-u)*(1.-u)
		var forward:=minf(depth-along,(.72+seed*2.3)*out)
		var pos:=root+ray*out*(.86+seed)*power+lanes.axis*forward-Vector3.UP*(.91*u*u)
		var size:=(.22+.28*seed)*power*(1.-u*.56)
		var axis:=(lanes.axis+ray*(.38+u*1.5)).normalized()
		var edge:=lanes.axis.cross(ray).rotated(axis,float(i)+u*4.6)*size*.29
		var a:=pos-axis*size
		var b:=pos+axis*size
		if Rules.Cover.blocked(root,b) or Rules.Cover.blocked(root,a): continue
		opacity*=smoothstep(.45,1.8,fx._camera_position.distance_to(pos))
		if opacity<.03: continue
		if not opened:
			mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			opened=true
		var crest:=pos+axis.cross(edge)
		for j in 3:
			var side:=pos+edge.rotated(axis,(j+1)*TAU/3.+PI*.5)
			mesh.surface_set_color(Color(SHARD_SHADE[j],opacity))
			mesh.surface_add_vertex(a)
			mesh.surface_add_vertex(crest)
			mesh.surface_add_vertex(side)
			mesh.surface_set_color(Color(SHARD_LIGHT[j],opacity))
			mesh.surface_add_vertex(b)
			mesh.surface_add_vertex(side)
			mesh.surface_add_vertex(crest)
			crest=side
		fx._stamp(fx.TWINKLE,b,fx._right*size*.40,fx._up*size*.58,FROST,opacity/fx._weight)
	if opened: mesh.surface_end()


static func _freeze(fx,p:Vector3,dir:Vector3,extent:float,t:float,level:float) -> void:
	var side:=dir.cross(Vector3.UP).normalized()
	var lanes:=Guide.IceLanes.sample(p,dir)
	var power:=lerpf(.67,1.,level)
	# Stay readable when the camera follows a target inside the volume.
	# Only the centre filament uses the centre ray's clearance.
	var eye:Vector3=fx._camera_position-p
	var along:=clampf(eye.dot(dir),0.,extent)
	var distance:=(eye-dir*along).length()
	var clear_view:=smoothstep(.53,2.23,distance)
	var fade:=(1.-smoothstep(.16,.61,t))*(.14+.86*clear_view)
	var impulse:=1.-smoothstep(.02,.29,t)
	var line:Vector3=fx._eye.cross(dir)
	line=side if line.length_squared()<.01 else line.normalized()
	var hub:=p+dir*minf(MUZZLE,extent)
	if extent>.04 and fade>.01:
		var reach:=dir*extent
		var size:=power*(.76+.37*impulse)
		fx._stamp(fx.ICE_PRISM,p+reach*.5,reach*.5,line*.64*size,ICE,fade*.97,t,extent*.19)
		fx._stamp(fx.STRIP,p+reach*.5,reach*.5,line*.27*size,ICE,fade*.78)
		fx._stamp(fx.STRIP,p+reach*.5,reach*.5,line*.12*size,FROST,fade*.97)
		# Concentrate the flash at the launcher, never on the camera axis.
		if extent>.25 and impulse*clear_view>.02:
			fx._stamp(fx.HALATION,hub,fx._right*1.48*power,fx._up*.74*power,ICE,impulse*clear_view*.76)
			fx._stamp(fx.TWINKLE,hub,fx._right*1.02*power,fx._up*.83*power,FROST,impulse*clear_view)
	if extent>.25 and t<.73 and clear_view>.1:
		_fracture(fx,hub,dir,side,side.cross(dir),t/.73,power*1.2)
	if fade*fx._weight>.01:
		_ice_shell(fx._floor,lanes,fade*fx._weight*power)
	# A second ring races along the shell. Split it into short edges so
	# every segment disappears as soon as either ray reaches cover.
	var wave:=MUZZLE+37.*t
	# The centre stays at the authoritative origin. Bring the decorative
	# ribs forward to the hands in the close view, clear of the face.
	var rib_start:=MUZZLE*(1.-smoothstep(3.,5.,eye.length()))
	for i in Guide.IceLanes.SIDES:
		var j:=(i+1)%Guide.IceLanes.SIDES
		var depth:=lanes.depths[i]
		if depth<.04: continue
		var a:=lanes.point(i,minf(rib_start,depth*.5))
		var b:=lanes.point(i,depth)
		var ray:=lanes.rays[i]
		var across:=dir.cross(ray)
		if i%3==0 or depth>minf(lanes.depths[j],lanes.depths[i-1])+.5:
			fx._stamp(fx.STRIP,(a+b)*.5,(b-a)*.5,across*.036,FROST,fade*.74)
		if lanes.depths[j]>.04:
			if wave<minf(depth,lanes.depths[j]):
				var q:=lanes.point(i,wave)
				var r:=lanes.point(j,wave)
				fx._stamp(fx.STRIP,(q+r)*.5,(r-q)*.5,dir*.14,FROST,fade*.83)
			if absf(depth-lanes.depths[j])<.45:
				var tip:=lanes.point(j,lanes.depths[j])
				fx._stamp(fx.STRIP,(b+tip)*.5,(tip-b)*.5,ray*.056,FROST,fade)
		if i%2==0:
			var d:=minf(depth,1.2+t*23.+.137*i)
			var span:=minf((d-minf(rib_start,d*.5))*.5,(.65+.069*i)*power)
			var streak:=lanes.point(i,d-span)
			fx._stamp(fx.LINE,streak,dir*span,across*.046,FROST,fade*.91)
	# Refracted light still flashes beyond a pillar in exposed sectors.
	for k in lanes.inner.size():
		var i:=k*3
		var depth:=lanes.inner[k]
		if depth<.04: continue
		var a:=lanes.point(i,minf(rib_start,depth*.5),.5)
		var b:=lanes.point(i,depth,.5)
		var across:=dir.cross(lanes.rays[i])
		fx._stamp(fx.STRIP,(a+b)*.5,(b-a)*.5,across*.076,ICE,fade*.57)
		var u:=clampf((t-.023*k)/.72,0.,1.)
		var pos:=a.lerp(b,.16+.1*k)
		var glint:=sin(PI*u)*smoothstep(.61,1.86,fx._camera_position.distance_to(pos))
		fx._stamp(fx.TWINKLE,pos,fx._right*.26,fx._up*.37,FROST,glint)
		_chip(fx,pos+across*.26*u,lanes.rays[i],.24,glint)
	if t>0. and fx._weight>.13:
		_splinters(fx,lanes,t,power)
	if extent>.08 and extent<Rules.ICE_BEAM_RANGE and clear_view>.05:
		var flake:=p+dir*extent
		var r:=.41+.17*sin(PI*t)
		fx._stamp(FLAKE,flake,(fx._right*cos(t)-fx._up*sin(t))*r,(fx._up*cos(t)+fx._right*sin(t))*r,
			Color.WHITE,(1.-smoothstep(.32,.76,t))*clear_view)


static func _spill(fx, p: Vector3, t: float) -> void:
	var blast := 1.-pow(1.-t,4.)
	var fade := 1.-smoothstep(.38,.95,t)
	var foot := p-Vector3.UP*.76
	# A dark splash lifts the fluorescent foam. Satellite drops precede
	# their own little ground ripples and stay inside the pool's footprint.
	var lobes := 10 if fx._weight>.5 else 6
	for i in lobes:
		var a := TAU*i/lobes+.35
		var ray := Vector3(cos(a),0,sin(a))
		var u := clampf((t-.027*(i%4))*1.31,0.,1.)
		var distance := Rules.POISON_RADIUS*(.69+.084*(i%3))
		var outer := _floor_point(p+ray*distance,p)
		if absf(p.y-.88-outer.y)>1. or Rules.Cover.blocked(p,outer+Vector3.UP):
			continue
		var land := smoothstep(.0,.76,u)
		var spout := foot.lerp(outer,land)
		spout.y += (.68+.28*(i%3))*sin(PI*land)
		var jet := (ray+Vector3.UP*(1.1-2.2*land)).normalized()
		var swell := .17+.09*sin(PI*land)
		fx._stamp(fx.MIST,spout-jet*.27,jet*.66,fx._up*.41,PLUM,fade,t*5.+i)
		fx._stamp(fx.WEDGE,spout-jet*.25,jet*.37,fx._eye.cross(jet)*.148,MINT,fade)
		fx._stamp(BUBBLE,spout,fx._right*swell,fx._up*swell,Color.WHITE,fade)
		var base := _floor_point(p+ray*(distance*.77*blast),p)
		var r := (.25+.37*sin(PI*u))*(.95+.11*sin(i*2.34))
		base.y += .48*r
		fx._stamp(fx.MIST,base,fx._right*r*1.53,fx._up*r*.76,PLUM,fade*.77,i)
		fx._stamp(PUFF,base+Vector3.UP*.049,fx._right*r,fx._up*r*.72,Color.WHITE,fade*.86)
		if u>.60:
			var ring := (u-.60)*1.62
			fx._ring(outer,ring,MINT,.11,1.-smoothstep(.71,1.,u))
	# Keep the froth near the source. The clipped persistent pool owns the
	# actual hazard boundary and its subsequent pulses.
	for i in 7:
		var a := TAU*i/7.+.47*t
		var ray := Vector3(cos(a),0,sin(a))
		var at := foot+ray*(.36+blast*(.72+.23*(i%2)))
		if Rules.Cover.blocked(p,at):
			continue
		at.y += sin(PI*t)*(.23+.12*(i%3))
		var radius := (.13+.24*sin(PI*t))*(1.-t*.27)
		fx._stamp(PUFF,at,fx._right*radius,fx._up*(radius*.73),Color.WHITE,fade*.79)
		var u := clampf((t-.062*i)*1.58,0.,1.)
		if u<=0. or u>=1.:
			continue
		var point := at+Vector3.UP*(.25+.88*u)
		var r := .093+.096*sin(PI*u)
		if u<.68:
			fx._stamp(BUBBLE,point,fx._right*r,fx._up*r,Color.WHITE,1.)
		else:
			fx._stamp(fx.ARC,point,fx._right*(.18+u*.08),fx._up*(.18+u*.08),MINT,(1.-u)*3.,.067)


static func _heart(fx, p: Vector3, dir: Vector3, extent: float, t: float) -> void:
	var right: Vector3 = fx._right
	var up: Vector3 = fx._up
	var angle := deg_to_rad(Rules.SKILL_ANGLES[5])
	var fade := 1.-smoothstep(.67,1.,t)
	var pulse := sin(PI*t)
	var travel := smoothstep(.0,.20,t)*(1.-smoothstep(.23,.94,t))
	var r0 := .86+(extent-.86)*travel
	var side := dir.cross(Vector3.UP).normalized()
	var normal:=side.cross(dir)
	# A single heart-shaped wave stamps the fan low, then the two raised
	# wings fold inward. The inner white rim trails the hot pink by a beat.
	var foot := p-normal*.78
	for j in 2:
		var r := r0*(1.-.22*j)
		var center := foot+dir*(.46*r)+Vector3.UP*(.15*j)
		var span := side*r*sin(angle)
		fx._stamp(fx.BLOOM,center,span,dir*r*.58,ROSE if j==0 else PINK,fade*.84,.056)
		fx._stamp(fx.BLOOM,center,span*.96,dir*r*.56,PINK if j==0 else LILAC,fade,.025)
	if absf(dir.y)<.2:
		fx._radius(p-Vector3.UP,r0,PINK,fade*.81,dir,angle)
	# Raise the rim of the returning wave into the same spherical sector
	# as the pull. The heart on the floor stays legible from above.
	var rim := r0*sin(angle)
	var rim_center := p+dir*(r0*cos(angle))
	fx._stamp(fx.ARC,rim_center,side*rim,normal*rim,PINK,fade*.59,.018)
	fx._stamp(fx.ARC,p,normal*r0,dir*r0,LILAC,fade*.63,.009,angle/PI)
	for hand: int in [-1,1]:
		for i in 4:
			var a := hand*angle*(.18+.23*i)
			var ray := dir.rotated(normal,a)
			var pos := p+ray*r0*(.72+.084*i)-normal*.65
			var wake := (ray+Vector3.UP*(.23+.17*i)).normalized()
			var length := (.49+.45*travel)*(1.-.098*i)
			var arc := side*hand*.36+Vector3.UP*.27
			var tip := pos+wake*length
			fx._stamp(fx.SCYTHE,tip,wake*length,arc,ROSE,fade,.44)
			fx._stamp(fx.SCYTHE,tip+Vector3.UP*.061,wake*length,arc*.87,PINK,fade,.29)
			fx._stamp(fx.TWINKLE,tip+wake*length,right*.18,up*.27,LIGHT,fade)
			var sparkle := p+ray*(r0*.52)+up*(.20+.71*sin(PI*t+i))
			fx._stamp(fx.MIST,sparkle,right*.57,up*.38,PINK,pulse*.48,t*4.+i)
			fx._stamp(fx.WEDGE,sparkle,-ray*.34,up*.096,PINK,fade)
	# Petals sweep out first, then curl back along pink threads. The
	# silhouette of the heart closes around the healer for the last beat.
	for i in 6:
		var u := clampf((t-.024*(i%3))/.91,0.,1.)
		var out := 1.-pow(1.-minf(u*6.,1.),3.)
		var back := smoothstep(.13,.94,u)
		var a := angle*((i+.5)/3.-1.)*(1.-.28*back)
		var ray := dir.rotated(normal,a)
		var r := .67+(extent-.79)*out*(1.-back)
		var top := p+ray*r
		top.y += .28+.44*sin(6.*u+i*2.31)
		var twist := .42*cos(4.8*u+i)
		var size := (.29+.15*sin(PI*u))*fade
		fx._stamp(HEART,top,(right+up*twist)*size,(up-right*twist)*size,Color.WHITE,fade)
		if i%2==0 and u>.14:
			var origin := p+ray*(extent-.10)
			var half := (top-origin)*.5
			fx._stamp(fx.CURRENT,origin+half,half,up*.49,PINK,fade*.82,back,i*.77)
		else:
			fx._stamp(fx.TWINKLE,top+right*.25+up*.16,right*.11,up*.18,LIGHT,fade)
	var beat := smoothstep(.38,.73,t)
	if beat>0.:
		var radius := .45+1.34*beat
		var centre := p+up*.18
		fx._stamp(fx.BLOOM,centre,right*radius,up*radius,ROSE,fade*beat,.083)
		fx._stamp(fx.BLOOM,centre,right*radius,up*radius,PINK,fade*beat,.047)


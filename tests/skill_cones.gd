extends SceneTree
## Check warning volume against contacts and sample both casting hands.
## A directory after -- enables stills from the live 60 Hz animation.

const Rules = preload("res://match.gd")
const View = preload("res://fighter_view.gd")
const Warnings = preload("res://telegraph.gd")
const Effects = preload("res://impact.gd")
const Island = preload("res://island.gd")
const DT := 1./60.
var game := Rules.new()
var actor := View.new()
var held := View.new()
var warnings := Warnings.new()
var camera := Camera3D.new()
var fx := Effects.new()
var errors := 0
var checks := 0
var output := ""

class GuideTrace extends "res://volume_guide.gd":
	var ends:=PackedVector3Array()
	var lines:=0
	var faces:=0
	var transparent:=true

	func _line(a:Vector3,b:Vector3,_width:float,_alpha:float,_bright:=.0) -> void:
		lines+=1
		ends.append(a)
		ends.append(b)

	func _ice_quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3,tint:Color,other:Color) -> void:
		faces+=1
		transparent=transparent and tint.a>0. and tint.a<.5 and other.a>0. and other.a<.5
		ends.append_array(PackedVector3Array([a,b,c,d]))

	func includes(p:Vector3) -> bool:
		for v in ends:
			if v.distance_squared_to(p)<.000001:
				return true
		return false

class BeamTrace extends "res://impact.gd":
	var trace:=GuideTrace.new()

	func _stamp(shape:int,p:Vector3,x:Vector3,_y:Vector3,_color:Color,alpha:float,
			_width:=.0,_arc:=1.,_tail:=1.) -> void:
		if shape==STRIP and alpha>0.:
			trace._line(p-x,p+x,0.,alpha)


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		errors+=1
		if errors<=12:
			printerr("FAIL ",label)


func _reset(skin: int) -> Rules.Fighter:
	game.player_count=2
	game.reset(0)
	game.countdown=0.
	game.set_skin(0,skin)
	for f in game.players:
		f.human=true
		f.grounded=false
		f.p=8.*Vector3.UP
		f.facing=Vector3.RIGHT
		f.aim=f.facing
	for drop in game.drops:
		drop.delay=90.
	return game.players[0]


func _ice_guide() -> void:
	# Skim the eastern edge of the southern crate. Its shadow covers the
	# central and left rays, leaving the right side open to the far plane.
	var f:=_reset(3)
	f.p=Vector3(-3.35,1.3,3.)
	f.facing=Vector3.BACK
	f.cast_pending=true
	var base:=f.p+Vector3.UP
	var trace:=GuideTrace.new()
	f.ice_charge=21.*DT
	trace.cast(f,f.facing,.15)
	check(trace.includes(base+Vector3.BACK*13.),"tap fan before the freeze threshold")
	check(trace.lines>0 and trace.faces==0,"tap fan keeps its original outline")
	trace.ends.clear()
	trace.lines=0
	f.ice_charge=22.*DT
	trace.cast(f,f.facing,1./6.)
	check(trace.lines==0 and trace.faces>0 and trace.transparent,"charged ice has only translucent faces")
	var centre:=Rules.special_length(base,f.facing,3)
	var left:=Rules.ice_lane_length(base,f.facing,Vector3.LEFT)
	check(centre>4. and centre<4.2 and left>4. and left<4.2,"crate cuts the covered lanes")
	check(trace.includes(base+Vector3.BACK*centre),"centre warning stops at the crate")
	check(trace.includes(base+Vector3.LEFT) and trace.includes(base+Vector3.RIGHT),"flat near face has radius one")
	check(trace.includes(base+Vector3.BACK*left+Vector3.LEFT*(1.+.032*left)),"wall does not expand the clipped radius")
	check(trace.includes(base+Vector3.BACK*50.+Vector3.RIGHT*2.6),"uncovered rim reaches the far face")
	check(not trace.includes(base+Vector3.BACK*50.+Vector3.LEFT*2.6),"covered rim does not extend behind the crate")
	check(trace.includes(base+Vector3.BACK*50.+Vector3.RIGHT*1.3),"open inner sector extends past the blocked centre")
	check(not trace.includes(base+Vector3.BACK*50.+Vector3.LEFT*1.3),"blocked inner sector ends at the crate")
	var lanes:=Warnings.VolumeGuide.IceLanes.sample(base,f.facing)
	check(lanes.cut.size()>33 and lanes.cut.size()<=73,"depth jumps trigger bounded extra samples")
	var area:=0.
	for i in range(0,lanes.faces.size(),3):
		var a:=lanes.faces[i]
		var b:=lanes.faces[i+1]
		var c:=lanes.faces[i+2]
		area+=(b-a).cross(c-a).length()*.5
	check(absf(area-PI)<.04,"the clipped cap covers one disk without overlapping sectors")
	check(trace.faces==2*lanes.faces.size()/3+lanes.rim.size(),"only two caps and the visible rim are drawn")
	for ray:Vector3 in lanes.cut:
		check(absf(lanes.cut[ray]-Rules.ice_lane_length(base,f.facing,ray))<.0001,"each adaptive endpoint matches its own clearance")
	var flash:=BeamTrace.new()
	Effects.Skills.draw(flash,3,base,f.facing,centre,0.)
	check(flash.trace.includes(base+Vector3.BACK*centre),"bright core stops at the crate on release")
	check(flash.trace.includes(base+Vector3.BACK*50.+Vector3.RIGHT*2.6),"exposed flash extends to the far face")
	check(not flash.trace.includes(base+Vector3.BACK*50.+Vector3.LEFT*2.6),"hidden flash stays clipped")
	flash.free()
	# A caster standing beside the crate has one side of the near disk
	# inside its wood. That lane cannot emerge on the far side.
	var close:=Vector3(-2.6,1.,8.)
	check(Rules.ice_lane_length(close,Vector3.BACK,Vector3.LEFT)==0.,"lane starting inside a crate stays blocked")
	check(Rules.ice_lane_length(close,Vector3.BACK,Vector3.RIGHT)>6.,"exposed side still extends along the crate")

func _ice_colors() -> void:
	var f:=_reset(3)
	game.players[1].p=f.p+Vector3.RIGHT*4.
	f.cast_pending=true
	f.cast_length=Rules.CAST_LENGTH[3]
	f.cast=f.cast_length
	f.ice_charge=Rules.ICE_CHARGE_MIN
	warnings.update(game,0)
	var own:=warnings._wire._ink
	check(warnings.mesh.get_surface_count()==1 and own.b>own.r,"owner sees one blue volume")
	warnings.update(game,1)
	var danger:=warnings._wire._ink
	check(warnings.mesh.get_surface_count()==1 and danger.r>danger.b,"threatened player sees red")
	f.cast_pending=false
	warnings.update(game,0)
	check(warnings.mesh.get_surface_count()==0,"release clears the preview")

func _volumes() -> void:
	_ice_guide()
	check(absf(2.*Rules.SKILL_ANGLES[3]-3.666)<.001,"full ice opening angle")
	for distance:float in [0.,.1,6.5,13.,25.,37.5,50.]:
		check(is_equal_approx(Rules.cone_radius(3,distance),1.+.032*distance),"linear ice radius at %.1f m"%distance)
	var shore:=2.*Island.RADIUS
	var shore_radius:=1.+shore*.032
	var edge := Vector3(Rules.Terrain.RADIUS-2.,9.,0.)
	check(is_equal_approx(Rules.special_length(edge,Vector3.RIGHT,1),5.6),"rift keeps its full range over the edge")
	check(is_equal_approx(Rules.special_length(edge+Vector3.RIGHT*3.,Vector3.LEFT,1),5.6),
		"unclipped return from sea")
	for sample in [
		[3,Vector3(-.001,0.,0.),false],
		[3,Vector3(0.,0.,1.),true],
		[3,Vector3(0.,0.,1.001),false],
		[3,Vector3(13.,1.416,0),true],
		[3,Vector3(13.,0,1.417),false],
		[3,Vector3(25.,1.08,1.44),true],
		[3,Vector3(25.,1.08,1.441),false],
		[3,Vector3(shore,0,shore_radius-.001),true],
		[3,Vector3(shore,0,shore_radius+.001),false],
		[3,Vector3(50.,0,2.6),true],
		[3,Vector3(50.,0,2.601),false],
		[3,Vector3(50.001,0,0),false],
		[5,Vector3(5.79,0,0),true],
		[5,Vector3(5.81,0,0),false],
		[5,Vector3.RIGHT.rotated(Vector3.UP,deg_to_rad(43.9))*5.2,true],
		[5,Vector3.RIGHT.rotated(Vector3.BACK,deg_to_rad(44.1))*5.2,false],
		[2,Vector3(4.,0,0),true],
		[2,Vector3(6.59,0,0),true],
		[2,Vector3(6.61,0,0),false],
		[2,Vector3.RIGHT.rotated(Vector3.UP,deg_to_rad(47.9))*6.3,true],
		[2,Vector3.RIGHT.rotated(Vector3.BACK,deg_to_rad(48.1))*6.3,false]
	]:
		var f := _reset(sample[0])
		var g := game.players[1]
		var inside: bool = sample[2]
		g.p=f.p+sample[1]
		check(Warnings._threatens(f,g)==inside,"warning for "+str(sample))
		game._release_skill(f)
		check((g.hp>0)==inside and f.cast_hits==int(inside),"contact for "+str(sample))
		check(g.wall_armed==(f.skin==2 and inside),"only a rocket hit arms wall launch")
		if f.skin==3:
			check((g.frozen>0)==inside,"freeze for "+str(sample))

	# Sample the same distance along diagonal, vertical and mixed radii.
	# Sweeping all twelve physics ticks catches accidental use of the
	# leading rim (or the full end radius) for an earlier contact.
	for d: float in [.55,2.35,4.8,5.6]:
		var ratio := d/5.6
		for pose:Vector2 in [Vector2.ZERO,Vector2(.94,0.),Vector2(PI*.5,0.),
				Vector2(.54,.63),Vector2(1.23,-.86),Vector2(.3,Rules.MAX_ELEVATION)]:
			for sample in [[1.5*ratio,23],[1.5*ratio+.001,0],[3.45*ratio,0],[3.45*ratio+.001,-1]]:
				var f := _reset(1)
				f.facing=Vector3(.6,0.,-.8)
				f.attack_pitch=pose.y
				var g := game.players[1]
				var axis:=Rules.skill_axis(f)
				var side := f.facing.cross(Vector3.UP)
				var lateral := (side*cos(pose.x)+side.cross(axis)*sin(pose.x))*float(sample[0])
				g.p=f.p+axis*d+lateral
				var caught: bool = sample[1]>=0
				var label := "rift at %.2f, %s, %.4f" % [d,pose,sample[0]]
				check(Warnings._threatens(f,g)==caught,"warning "+label)
				game._release_skill(f)
				f.cast_length=Rules.CAST_LENGTH[1]
				for frame in 12:
					f.cast=f.cast_length-Rules.DEVIL_START-frame*DT
					game._devil_step(f,DT)
				check(f.cast_hits==int(caught) and g.hp==maxi(0,sample[1]),"hit "+label)
				check((g.pull_left>0)==caught,"pull "+label)
				if caught:
					check((g.pull_vector+lateral).length()<.001,"axis "+label)


func _image(label: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.save_png(output.path_join(label+".png"))==OK,"save "+label)


func _effect(kind:int, at:Vector3, who:int, value:int, victim:int) -> void:
	if who==0 and kind in [Rules.WINDUP,Rules.SPECIAL]:
		fx.burst(kind,at,who,value,game.players[0].facing,victim)
		fx.set_process(false)


func _cast(skin:int, hand:int) -> void:
	var f := _reset(skin)
	f.grounded=true
	f.p=Vector3.ZERO
	f.hand=-hand
	game.players[1].p=Vector3(-7.,.0,-4.)
	game.control(0,Vector3.ZERO,Rules.DOWN,Vector3.BACK)
	for frame in 36:
		game.tick(DT)
	check(f.hand==hand and f.power>.99,"initial charge")
	actor.setup(skin)
	held.setup(skin)
	fx.clear_all()
	fx.skins[0]=skin
	if skin==1:
		game.control(0,Vector3.ZERO,Rules.SKILL,Vector3.BACK)
		game.tick(DT)
	game.control(0,Vector3.ZERO,Rules.SKILL,Vector3.BACK)
	var windup := roundi(Rules.CAST_DELAY[skin]/DT)
	var peak := .0
	var arc := AABB()
	var charged := 0 if hand>0 else 1
	var render := hand==1 and not output.is_empty()
	for frame in ceili(Rules.CAST_LENGTH[skin]/DT):
		if skin==3 and frame==windup:
			game.control(0,Vector3.ZERO,Rules.SKILL_UP,Vector3.BACK)
		game.tick(DT)
		var progress := 1.-f.cast/f.cast_length if f.cast>0. else -1.
		var label := "skin %d, hand %d, frame %d" % [skin,hand,frame]
		check(f.charging and f.hand==hand and f.power>.99,"retained charge "+label)
		if frame<=windup:
			check(f.cast>0. and f.cast_pending==(frame<windup),"release timing "+label)
		actor.position=f.p
		actor.animate_pose(DT,f.facing,0.,false,0.,f.hand,0.,0.,f.power,2.35,false,
			false,.0,DT,.0,Vector3.ZERO,progress,Vector3.ZERO,false,f.cast_pending)
		held.animate_pose(DT,f.facing,0.,false,0.,f.hand,0.,0.,f.power)
		var load := actor._fists[charged].position
		var cast := actor._fists[1-charged].position
		check(load.distance_to(held._fists[charged].position)<.001,"loaded glove "+label)
		check(actor._halo.visible and actor._halo.position.is_equal_approx(load),"halo "+label)
		check(cast.is_finite() and actor._head.basis.determinant()>.01,"finite pose "+label)
		peak=maxf(peak,cast.distance_to(held._fists[1-charged].position))
		if frame<windup:
			arc=AABB(cast,Vector3.ZERO) if frame==0 else arc.expand(cast)
		if skin==3 and frame==windup:
			check(cast.z>1.8 and absf(cast.x)<.12,"one palm pushed forward")
		if render:
			camera.position=f.p+Vector3(-4.3,2.73,4.84)
			camera.look_at(f.p+Vector3(.0,1.14,.1))
			warnings.update(game,0)
			if Rules.devil_running(f):
				fx.demon_step(0,f.p,f.facing)
			fx._process(DT)
			await process_frame
			if frame==roundi(windup*.54):
				await _image("held%d"%skin)
			if skin==3 and frame==roundi(windup*.36):
				await _image("ice_trace")
			if frame==windup:
				await _image("cast%d"%skin)
			if skin==1 and frame==windup+10:
				camera.position=Vector3(4.5,6.3,-4.9)
				camera.look_at(Vector3(.0,.55,2.7))
				await _image("rift")
	check(peak>.85,"distinct casting hand for skin %d"%skin)
	if skin==3:
		check(arc.size.x>1.75 and arc.size.y>1.75,"full circle before release")


func _run() -> void:
	_volumes()
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and DisplayServer.get_name()!="headless":
		output=args[0]
		DirAccess.make_dir_recursive_absolute(output)
		root.add_child(Island.new())
	for node: Node in [camera,actor,held,warnings,fx]:
		root.add_child(node)
	camera.current=true
	camera.fov=45.
	_ice_colors()
	held.visible=false
	game.effect.connect(_effect)
	for skin in Rules.COUNT:
		for hand: int in [-1,1]:
			await _cast(skin,hand)
	print("Skill cones and charged casts: ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)

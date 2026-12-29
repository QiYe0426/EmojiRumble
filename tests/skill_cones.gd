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


func _volumes() -> void:
	var end_radius := 10.*tan(deg_to_rad(10.))
	check(is_equal_approx(Rules.cone_radius(3,13.),end_radius),"original ice diameter")
	var edge := Vector3(Rules.DEVIL_EDGE-2.,9.,0.)
	check(is_equal_approx(Rules.special_length(edge,Vector3.RIGHT,1),2.),"rift clipped at edge")
	check(is_equal_approx(Rules.special_length(edge+Vector3.RIGHT*3.,Vector3.LEFT,1),5.6),
		"unclipped return from sea")
	for sample in [
		[3,Vector3(13.,end_radius-.001,0),true],
		[3,Vector3(13.,0,end_radius+.001),false],
		[3,Vector3(13.01,0,0),false],
		[3,Vector3(6.5,.69,.68),false],
		[5,Vector3(5.79,0,0),true],
		[5,Vector3(5.81,0,0),false],
		[5,Vector3.RIGHT.rotated(Vector3.UP,deg_to_rad(43.9))*5.2,true],
		[5,Vector3.RIGHT.rotated(Vector3.BACK,deg_to_rad(44.1))*5.2,false],
		[2,Vector3(4.,0,0),true]
	]:
		var f := _reset(sample[0])
		var g := game.players[1]
		var inside: bool = sample[2]
		g.p=f.p+sample[1]
		check(Warnings._threatens(f,g)==inside,"warning for "+str(sample))
		game._release_skill(f)
		check((g.hp>0)==inside and f.cast_hits==int(inside),"contact for "+str(sample))
		check(g.wall_armed==(f.skin==2),"only rocket arms wall launch")
		if f.skin==3:
			check((g.frozen>0)==inside,"freeze for "+str(sample))

	# Sample the same distance along diagonal, vertical and mixed radii.
	# Sweeping all twelve physics ticks catches accidental use of the
	# leading rim (or the full end radius) for an earlier contact.
	for d: float in [.55,2.35,4.8,5.6]:
		var ratio := d/5.6
		for angle: float in [0.,.94,PI*.5]:
			for sample in [[1.02*ratio,23],[1.02*ratio+.001,0],[2.65*ratio,0],[2.65*ratio+.001,-1]]:
				var f := _reset(1)
				f.facing=Vector3(.6,0.,-.8)
				var g := game.players[1]
				var side := f.facing.cross(Vector3.UP)
				var lateral := (side*cos(angle)+Vector3.UP*sin(angle))*float(sample[0])
				g.p=f.p+f.facing*d+lateral
				var caught: bool = sample[1]>=0
				var label := "rift at %.2f, %.2f, %.4f" % [d,angle,sample[0]]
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
	game.control(0,Vector3.ZERO,Rules.SKILL,Vector3.BACK)
	var windup := roundi(Rules.CAST_DELAY[skin]/DT)
	var peak := .0
	var arc := AABB()
	var charged := 0 if hand>0 else 1
	var render := hand==1 and not output.is_empty()
	for frame in ceili(Rules.CAST_LENGTH[skin]/DT):
		game.tick(DT)
		var progress := 1.-f.cast/f.cast_length if f.cast>0. else -1.
		var label := "skin %d, hand %d, frame %d" % [skin,hand,frame]
		check(f.charging and f.hand==hand and f.power>.99,"retained charge "+label)
		if frame<=windup:
			check(f.cast>0. and f.cast_pending==(frame<windup),"release timing "+label)
		actor.position=f.p
		actor.animate_pose(DT,f.facing,0.,false,0.,f.hand,0.,0.,f.power,2.35,false,
			.0,false,.0,DT,.0,Vector3.ZERO,progress,Vector3.ZERO,false,f.cast_pending)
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
	held.visible=false
	game.effect.connect(_effect)
	for skin in Rules.COUNT:
		for hand: int in [-1,1]:
			await _cast(skin,hand)
	print("Skill cones and charged casts: ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)

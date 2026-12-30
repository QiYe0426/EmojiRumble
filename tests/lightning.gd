extends SceneTree
## Optional directory after -- receives GPU stills of each state.
const Game = preload("res://match.gd")
const Room = preload("res://room.gd")
const Actor = preload("res://fighter_view.gd")
const Island = preload("res://island.gd")
const DT := 1./60.
var game := Game.new()
var f: Game.Fighter
var g: Game.Fighter
var errors := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok:bool, label:String) -> void:
	checks+=1
	if not ok:
		errors+=1
		if errors<=14:
			printerr("FAIL ",label)


func setup(skin:=0, count:=2) -> void:
	game.player_count=count
	game.reset(0)
	game.countdown=0.
	game.drops.clear()
	game.set_skin(0,skin)
	f=game.players[0]
	g=game.players[1]
	for who in game.players:
		who.p=Vector3.RIGHT*1.8*who.id
		who.human=true
		who.aim=Vector3.RIGHT if who==f else Vector3.LEFT
		who.facing=who.aim
	var bolt:=Game.Drop.new()
	bolt.kind=Game.BOLT
	bolt.p=f.p
	game._collect_on_contact(bolt)
	check(f.bolt==1. and f.held<0,"pickup arms one charge")


func punch() -> void:
	game._strike(f)
	game._punch_contact(f,f.strike_kind,f.lunge_strength,false)


func duration() -> void:
	setup()
	game.control(0,Vector3.ZERO,Game.DOWN|Game.UP,Vector3.RIGHT)
	for i in 10:
		game.tick(DT)
	check(g.hp>0 and f.bolt==0. and g.paralysis==.50,"jab consumes charge on contact")
	check(f.strike_delay==9.*DT,"no attack speed bonus")
	var forced := g.stun
	check(forced>0. and forced<.5 and g.hitstop>0.,"light hit starts all three timers together")
	g.held=Game.BOMB
	for frame in 30:
		game.control(1,Vector3.BACK,Game.DOWN|Game.SKILL|Game.JUMP|Game.DASH|Game.USE)
		check(g.fist==0. and g.cast==0. and g.dash==0. and g.held==Game.BOMB
			and g.jump_buffer==0. and g.desired.is_zero_approx() and not Game.can_turn(g),"locked frame "+str(frame))
		game.tick(DT)
		check(is_equal_approx(g.paralysis,(29-frame)*DT)
			and is_equal_approx(g.stun,maxf(0.,forced-(frame+1)*DT)),"parallel tick "+str(frame))
	check(g.paralysis==0. and g.stun==0. and Game.can_turn(g),"release after 30 ticks including hit stop")
	game.control(1,Vector3.BACK,Game.DASH)
	check(g.dash>0.,"responsive after recovery")


func attacks() -> void:
	for kind in 3:
		setup()
		f.power=1. if kind==1 else 0.
		f.hammer=2. if kind==2 else 0.
		punch()
		check(f.strike_kind==kind and g.paralysis==.5,"punch "+str(kind))
	setup()
	game._throw_enemy(f)
	check(g.paralysis==.5 and f.bolt==0.,"grab and throw")
	setup(0,3)
	game._slam(f)
	check(g.paralysis==.5 and game.players[2].paralysis==.5 and f.bolt==0.,"slam hits two")
	for skin in Game.COUNT:
		setup(skin,3)
		var other := game.players[2]
		if skin==4:
			other.p=Vector3.BACK*2.
		game._release_skill(f)
		if skin==1:
			f.cast_length=Game.CAST_LENGTH[1]
			for frame in 12:
				f.cast=f.cast_length-Game.DEVIL_START-frame*DT
				game._devil_step(f,DT)
		if skin==4:
			game._poison(DT)
		check(f.bolt==0. and g.paralysis==.5 and other.paralysis==.5,"both targets of skill "+str(skin))
		if skin==4:
			g.paralysis=.1
			f.bolt=1.
			game._poison(.4)
			check(g.paralysis==.1 and f.bolt==1. and g.hp==14,"lingering poison ignores later charge")
		if skin==3:
			for i in 45:
				game.tick(DT)
			check(is_equal_approx(g.frozen,Game.ICE_TIME-45*DT) and g.paralysis==0.
				and not Game.can_turn(g),"ice outlasts the original half-second")


func overlapping_hits() -> void:
	setup()
	g.recovery=.3
	g.skill_buffer=.22
	g.jump_buffer=.17
	g.dash_buffer=.19
	game._hit(f,g,Vector3.RIGHT,1,1.)
	for i in ceili(g.stun/DT):
		game.tick(DT)
	check(g.dash==0. and g.cast==0. and g.v.y<3. and Game.can_turn(g),"old inputs do not leak through a short interruption")
	game.control(1,Vector3.ZERO,Game.DOWN|Game.UP)
	game.tick(DT)
	check(g.punch_pending,"a fresh punch is available on recovery")

	setup()
	g.hp=400
	game._hit(f,g,Vector3.RIGHT,20,19.5)
	Game._electrify(f,g,true)
	var first := g.stun
	check(first>.5,"heavy launch lasts longer than paralysis")
	for i in 6:
		game.tick(DT)
	var previous := g.stun
	game._hit(f,g,Vector3.LEFT,1,1.)
	check(g.v.x<0. and g.stun==previous and is_equal_approx(g.paralysis,.4),
		"weaker follow-up redirects, without shortening or pausing either timer")
	for i in 24:
		game.tick(DT)
	check(g.paralysis==0. and is_equal_approx(g.stun,first-.5) and not Game.can_turn(g),
		"long launch still locked when electricity expires")
	game.control(1,Vector3.BACK,Game.JUMP|Game.DASH|Game.SKILL)
	for i in ceili(g.stun/DT):
		game.tick(DT)
	check(Game.can_turn(g) and g.dash==0 and g.jump_buffer<=0 and g.cast==0,"no action queued through launch")

	# Measure the same heavy hit in isolation so the test checks timer
	# overlap without duplicating the combat tuning formula.
	setup()
	g.hp=1
	game._hit(f,g,Vector3.LEFT,24,18.)
	var new_lock := g.stun
	setup()
	game._hit(f,g,Vector3.RIGHT,1,1.)
	for i in 4:
		game.tick(DT)
	var old := g.stun
	game._hit(f,g,Vector3.LEFT,24,18.)
	check(g.stun>old and is_equal_approx(g.stun,new_lock),"longer follow-up replaces rather than adds")
	Game._electrify(f,g,true)
	for i in 20:
		game.tick(DT)
	f.bolt=1.
	Game._electrify(f,g,true)
	check(g.paralysis==.5,"second charge refreshes one half-second from contact")
	for i in 30:
		game.tick(DT)
	check(g.paralysis==0. and Game.can_turn(g),"refreshed charge does not accumulate")


func overlapping_skills() -> void:
	setup()
	game._slam(f)
	check(f.dive_recovery==Game.DIVE_RECOVERY and f.stun==0. and f.bolt==0. and g.paralysis==.5,
		"direct slam spends charge and starts landing recovery")

	setup(3)
	game.control(0,Vector3.ZERO,Game.SKILL|Game.SKILL_UP,f.facing)
	game.tick(DT)
	game.tick(DT)
	check(g.slowed>0. and g.frozen==0. and g.paralysis==0. and f.bolt==1., "tapped ice slows without spending lightning")

	for caster in [0,1]:
		setup(3)
		var source := game.players[caster]
		var victim := game.players[1-caster]
		game.set_skin(caster,3)
		source.bolt=1.
		game.control(caster,Vector3.ZERO,Game.SKILL,source.facing)
		for i in roundi(Game.ICE_CHARGE_FULL/DT)+1:
			game.tick(DT)
		check(victim.frozen==0. and source.bolt==1., "ice retains the bolt through full charge")
		game.control(caster,Vector3.ZERO,Game.SKILL_UP,source.facing)
		game.tick(DT)
		check(victim.frozen==Game.ICE_TIME and victim.paralysis==.5,"same initial timers in either seat")
		for i in roundi(Game.ICE_TIME/DT)-1:
			game.tick(DT)
		check(victim.paralysis==0. and victim.frozen>0. and not Game.can_turn(victim),"ice is last")
		game.tick(DT)
		check(victim.frozen==0. and Game.can_turn(victim),"recover at thaw, no queued lightning")

	setup(4)
	g.frozen=1.
	game._release_skill(f)
	game._poison(DT)
	check(g.frozen==1. and g.paralysis==.5,"charged cloud leaves an intact block frozen")
	for i in 10:
		game.tick(DT)
	game._hit(f,g,Vector3.RIGHT,1,1.)
	check(g.frozen==0. and is_equal_approx(g.paralysis,20*DT),"direct hit shatters only the ice")

	setup(1)
	g.p.z=.2
	g.stun=.65
	game.control(0,Vector3.ZERO,Game.SKILL|Game.SKILL_UP,Vector3.RIGHT)
	game.tick(DT)
	game.control(0,Vector3.ZERO,Game.SKILL,Vector3.RIGHT)
	for i in 30:
		game.tick(DT)
		if g.pull_left>0:
			break
	check(g.pull_left==Game.DEVIL_RUN and g.paralysis==.5 and g.stun>g.pull_left,
		"rift core respects a previous longer lock")
	for i in roundi(Game.DEVIL_RUN/DT):
		game.tick(DT)
	check(g.pull_left==0. and absf(g.p.z)<.01 and is_equal_approx(g.paralysis,.5-Game.DEVIL_RUN),
		"rift finishes on its axis while paralysis runs")

	setup(5)
	g.stun=.65
	game._release_skill(f)
	check(g.stun==.65 and g.v.x<0. and g.paralysis==.5,"heart redirects without shortening an existing lock")
	game._out(g)
	check(not Game.hard_controlled(g),"defeat clears all control timers")


func retention() -> void:
	for state in ["miss","shield","dodge","armor"]:
		setup()
		match state:
			"miss": g.p=Vector3.LEFT*3.
			"shield": g.shield=.4
			"dodge": g.dash=.1
			"armor": g.cast_pending=true
		punch()
		check(f.bolt==1. and g.paralysis==0.,"preserve against "+state)
	setup()
	check(not Game._can_collect(f,Game.BOLT) and f.bolt==1.,"no accidental double consumption")
	game._hit(f,g,Vector3.RIGHT,Game.BLAST_DAMAGE,Game.BLAST_FORCE)
	check(f.bolt==1. and g.paralysis==0.,"unrelated item damage")
	setup()
	punch()
	g.hitstop=0.
	g.paralysis=0.
	punch()
	check(g.hp>Game.FIST_DAMAGE[0] and g.paralysis==0.,"next attack is ordinary")
	setup()
	f.paralysis=.375
	f.stun=.25
	f.wall_stun=.70
	f.strike_bomb=true
	var data := PackedByteArray()
	data.resize(Room.PLAYER_BYTES)
	Room._put_fighter(data,0,f)
	Room._read_fighter(data,0,g)
	check(g.paralysis==.375 and g.bolt==1. and g.strike_bomb,"snapshot preserves simultaneous states")
	check(g.stun==.25 and is_equal_approx(g.wall_stun,.70),"wall and hitstun round-trip independently")
	game._out(f)
	check(not Game.hard_controlled(f) and f.bolt==0.,"drop all statuses on defeat")


func visuals() -> void:
	var args := OS.get_cmdline_user_args()
	var render := not args.is_empty() and DisplayServer.get_name()!="headless"
	if render:
		DirAccess.make_dir_recursive_absolute(args[0])
		root.add_child(Island.new())
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position=Vector3(.35,2.3,5.6)
	camera.look_at(Vector3.UP)
	camera.fov=42.
	var actor := Actor.new()
	root.add_child(actor)
	actor.setup(1)
	for state in ["armed","paralyzed","clear"]:
		actor.bolt=1. if state=="armed" else 0.
		actor.paralysis=.37 if state=="paralyzed" else 0.
		for i in 7:
			actor.animate_pose(DT,Vector3.BACK,0,false,0,1,0,0,0)
		check(actor._signals.visible==(state!="clear"),"visual state "+state)
		if render:
			await RenderingServer.frame_post_draw
			check(root.get_texture().get_image().save_png(args[0].path_join(state+".png"))==OK,"still "+state)


func _run() -> void:
	duration()
	attacks()
	overlapping_hits()
	overlapping_skills()
	retention()
	await visuals()
	print("Lightning: ",checks," checks, ",errors," failures")
	quit(1 if errors else 0)

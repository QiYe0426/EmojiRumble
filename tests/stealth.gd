extends SceneTree
const Game=preload("res://match.gd")
const Room=preload("res://room.gd")
const Online=preload("res://online.gd")
const DT:=1./60.
var game:=Game.new()
var hero:Game.Fighter
var rival:Game.Fighter
var faults:=0

func check(ok:bool,label:String) -> void:
	if not ok:
		printerr("FAIL ",label)
		faults+=1

func setup() -> void:
	game.player_count=2
	game.reset(0)
	game.countdown=0.
	game.set_skin(0,1)
	game.set_skin(1,0)
	for d in game.drops: d.delay=99.
	hero=game.players[0]
	rival=game.players[1]
	hero.p=Vector3.ZERO
	rival.p=Vector3.RIGHT*3.8
	for f in [hero,rival]:
		f.human=true
		f.aim=Vector3.RIGHT if f==hero else Vector3.LEFT
		f.facing=f.aim

func step(frames:int) -> void:
	for frame in frames: game.tick(DT)

func press() -> void:
	game.control(0,Vector3.ZERO,Game.SKILL|Game.SKILL_UP,Vector3.RIGHT)
	game.tick(DT)

func hide_hero() -> void:
	setup()
	press()
	check(hero.stealth==6. and hero.skill_cd==0. and not hero.cast_pending and hero.cast==0.,"first R is instant stealth")
	check(game._nearest(rival,20.,0.)==-1,"AI cannot acquire hidden target")

func _initialize() -> void:
	quit(2)
	hide_hero()
	rival.target=0
	rival.next_think=1.
	game._think(rival,DT)
	check(rival.target==-1,"AI loses existing target")
	rival.desired=Vector3.ZERO
	hero.hitstop=.3
	step(359)
	check(is_equal_approx(hero.stealth,DT) and hero.skill_cd==0.,"six seconds include impact stops")
	step(1)
	check(hero.stealth==0. and hero.skill_cd==Game.SKILL_CD[1] and hero.cast==0.,"timeout charges cooldown without rift")
	press()
	check(hero.stealth==0. and hero.cast==0.,"cannot hide again during cooldown")
	hide_hero()
	step(23)
	press()
	check(hero.stealth==0. and hero.skill_cd==Game.SKILL_CD[1] and hero.cast_pending,"second R starts rift")
	step(32)
	check(rival.hp==23 and hero.cast_hits==1 and hero.travel>5.,"original rift runs on second press")
	hide_hero()
	game._hit(rival,hero,Vector3.LEFT,5,3.)
	check(hero.hp==5 and hero.stealth>0. and hero.skill_cd==0.,"taking damage does not reveal")
	hide_hero()
	game._explode(hero,hero.p+Vector3.UP+Vector3.LEFT)
	check(hero.hp>0 and hero.stealth>0.,"own explosion alone does not reveal")
	game._explode(hero,rival.p+Vector3.UP)
	check(rival.hp>0 and hero.stealth==0. and hero.skill_cd==Game.SKILL_CD[1],"delayed bomb hit reveals")
	hide_hero()
	game.control(0,Vector3.ZERO,Game.DOWN|Game.UP,Vector3.LEFT)
	step(24)
	check(hero.stealth>0. and rival.hp==0,"a miss preserves stealth")
	game.control(0,Vector3.ZERO,Game.DOWN|Game.UP,Vector3.RIGHT)
	step(11)
	check(hero.stealth==0. and hero.skill_cd>0. and rival.hp>0,"jab damage reveals")
	hide_hero()
	game._out(hero)
	check(hero.stealth==0. and hero.dead>0.,"death clears stealth")
	step(90)
	check(hero.stealth==0. and hero.skill_cd==0.,"respawn has no inherited timer")
	hide_hero()
	game.set_skin(0,3)
	check(hero.stealth==0.,"changing character clears stealth")
	setup()
	game.rng.seed=1729
	hero.human=false
	hero.bot_special=0.
	hero.next_attack=0.
	step(1)
	check(hero.stealth>0.,"bot approaches in stealth")
	step(64)
	check(hero.skill_cd>0. and hero.travel>0.,"bot activates second stage")
	_network()
	print("Stealth and vertical input: ",faults," failures")
	quit(1 if faults else 0)

func _network() -> void:
	setup()
	var host:=Room.new()
	host.game=game
	host.mode=Room.HOST
	host.seats[1]=0
	var guest:=Room.new()
	guest.game=Game.new()
	guest.game.player_count=2
	guest.game.reset(0)
	guest.mode=Room.GUEST
	guest.joined=true
	var remote:=guest.game.players[0]
	for i in 2:
		var pitch:=deg_to_rad(89.99)*(1.-2.*i)
		var heading:=Vector2(.6,-.8)
		var packet:=Online.input(0,i+1,Vector2.LEFT,Game.SKILL|Game.SKILL_UP,heading,5.,pitch)
		host._receive_frame(packet)
		host._receive_frame(packet)
		game.tick(DT)
		var state:=host.pack()
		guest._state(0,state)
		check(remote.facing.is_equal_approx(Vector3(.6,0.,-.8)) and absf(remote.attack_pitch-pitch)<.00005,"vertical yaw and pitch retained")
		if i==0:
			check(remote.stealth==6. and remote.skill_cd==0. and remote.ice_charge==0.,"guest sees first stage without a false cast")
			state.encode_u16(Room.HEADER_BYTES+80,361)
			check(not Room._valid_snapshot(state),"out-of-range stealth timer rejected")
		else:
			check(remote.stealth==0. and remote.cast_pending and remote.skill_cd>0.,"guest sees second stage")
	setup()
	rival.p.z=.45
	game.set_skin(1,1)
	game.control(0,Vector3.ZERO,Game.DOWN|Game.UP,Vector3.RIGHT)
	game.tick(DT)
	guest._state(0,host.pack())
	check(remote.strike_lock==1 and absf(remote.strike_offset.z)<.01,"off-axis target projected onto aim ray")
	game.control(1,Vector3.ZERO,Game.SKILL,Vector3.LEFT)
	game.tick(DT)
	guest._state(0,host.pack())
	check(remote.strike_lock==-1 and guest.game.players[1].stealth>0.,"hidden target no longer tracked on guest")
	host.free()
	guest.free()

extends SceneTree
## Send an actual press, receive an attack, and release before or after
## control returns. Simulate without a viewport or real input devices.
const Game=preload("res://match.gd")
const Room=preload("res://room.gd")
const DT:=1./60.
var game:=Game.new()
var f:Game.Fighter
var enemy:Game.Fighter
var swings:=0
var faults:=0
var checks:=0

func check(ok:bool,label:String) -> void:
	checks+=1
	if not ok:
		faults+=1
		if faults<=20: printerr("FAIL ",label)

func _initialize() -> void:
	quit(2)
	game.effect.connect(_event)
	for attack in ["jab","throw","self blast","parry","rift core","rift edge","bolt cloud","ice","heart","rocket","laugh"]:
		_release_under_control(attack)
	_hold_through_ice()
	_early_charge()
	_repeat_control()
	_tap()
	_cancel()
	_network()
	print("Charge through hits: %d checks, %d failures"%[checks,faults])
	quit(1 if faults else 0)

func _event(kind:int,_p:Vector3,who:int,_value:int,_victim:int) -> void:
	if who==0 and kind==Game.SWING: swings+=1

func _setup(frames:=23) -> void:
	game.player_count=2
	game.reset(0)
	game.countdown=0.
	for d in game.drops: d.delay=99.
	f=game.players[0]
	enemy=game.players[1]
	for p in [f,enemy]:
		p.human=true
		p.facing=Vector3.LEFT
		p.aim=Vector3.LEFT
	f.p=Vector3.ZERO
	enemy.p=Vector3.RIGHT*1.88
	game.control(0,Vector3.ZERO,Game.DOWN,Vector3.LEFT)
	for i in frames: game.tick(DT)
	check(f.holding and f.charge_armed,"held button registered")
	if frames>=20: check(f.charging and f.power>0.,"charging before attack")
	swings=0

func _receive(label:String) -> void:
	match label:
		"jab":
			game._strike(enemy)
			enemy.fist=Game.RETURN_TIME
			game._resolve_punch(enemy)
		"throw": game._throw_enemy(enemy)
		"self blast": game._explode(f,f.p+Vector3.UP)
		"parry":
			enemy.guard=.5
			enemy.parry=.1
			game._guarded(f,enemy)
		"rift core","rift edge":
			enemy.p=Vector3(3.8,0.,.3 if label=="rift core" else 1.35)
			game.set_skin(1,1)
			game._release_skill(enemy)
			enemy.cast_length=Game.CAST_LENGTH[1]
			for frame in 12:
				enemy.cast=enemy.cast_length-Game.DEVIL_START-frame*DT
				game._devil_step(enemy,DT)
			check(f.pull_left>0. and (f.hp>0)==(label=="rift core"),label+" received")
		"bolt cloud":
			game.set_skin(1,4)
			enemy.bolt=1.
			game._release_skill(enemy)
			game._poison(DT)
			game.clouds.clear()
		_:
			game.set_skin(1,{"ice":3,"heart":5,"rocket":2,"laugh":0}[label])
			game._release_skill(enemy)
	check(Game.hard_controlled(f),label+" actually controlled")

func _release_under_control(label:String) -> void:
	_setup()
	var start:=f.power
	var hand:=f.hand
	_receive(label)
	check(f.holding and f.charge_armed and f.charging and f.power==start,label+" preserves charge")
	for i in 3:
		game.control(0,Vector3.ZERO,0,Vector3.LEFT)
		game.tick(DT)
	check(f.power>start and f.holding,label+" hold continues growing")
	var saved:=f.power
	game.control(0,Vector3.ZERO,Game.UP,Vector3.LEFT)
	check(not f.holding and f.charge_armed and f.power==saved,label+" release records power")
	_check_release(label,saved,hand)

func _check_release(label:String,saved:float,hand:int) -> void:
	var locked:=true
	for frame in 240:
		game.control(0,Vector3.ZERO,0,Vector3.LEFT)
		game.tick(DT)
		if Game.hard_controlled(f) or f.hitstop>0.:
			locked=locked and not f.punch_pending and f.hand==hand and f.power==saved and swings==0
		if f.punch_pending: break
	check(locked,label+" cannot bypass control")
	check(f.punch_pending and f.hand==-hand and not f.charge_armed and not f.charging and
		is_equal_approx(f.lunge_strength,smoothstep(.12,1.,saved)),label+" punch uses stored power")
	for i in 55:
		game.control(0,Vector3.ZERO,Game.UP)
		game.tick(DT)
	check(swings==1 and not f.punch_pending and f.power==0.,label+" exactly once")

func _hold_through_ice() -> void:
	_setup()
	_receive("ice")
	for frame in 194:
		game.control(0,Vector3.ZERO,0,Vector3.LEFT)
		game.tick(DT)
	check(f.frozen==0. and f.power==1. and f.holding and swings==0,"thaw never releases a held button")
	game.control(0,Vector3.ZERO,Game.UP)
	_check_release("thaw",1.,f.hand)

func _early_charge() -> void:
	# The held glove has visibly started winding up, but the ordinary
	# quick-tap filter would still suppress its early release.
	_setup(12)
	var power:=f.power
	check(f.charging and power>0. and f.hold_time<.235,"small visible charge")
	_receive("ice")
	game.control(0,Vector3.ZERO,Game.UP)
	_check_release("early charge",power,f.hand)
	_setup(12)
	game.control(0,Vector3.ZERO,Game.UP)
	for i in 45: game.tick(DT)
	check(swings==0 and not f.charge_armed,"ordinary unhit tap timing unchanged")

func _repeat_control() -> void:
	_setup()
	_receive("ice")
	var saved:=f.power
	game.control(0,Vector3.ZERO,Game.UP)
	for frame in 12: game.tick(DT)
	enemy.bolt=1.
	game._throw_enemy(enemy)
	check(f.ice_flight>0. or enemy.carrying==0,"ice lifted")
	game._break_ice(f)
	game._hit(enemy,f,Vector3.LEFT,14,10.)
	Game._electrify(enemy,f,true)
	check(f.paralysis>f.stun and f.power==saved and not f.holding,"stacked effects retain release")
	_check_release("repeated control",saved,f.hand)

func _tap() -> void:
	_setup(2)
	_receive("jab")
	game.control(0,Vector3.ZERO,Game.UP)
	for frame in 90: game.tick(DT)
	check(swings==0 and not f.charge_armed,"interrupted quick tap never queues a second punch")
	game._hit(enemy,f,Vector3.LEFT,14,10.)
	game.control(0,Vector3.ZERO,Game.DOWN)
	for frame in 48: game.tick(DT)
	check(swings==0 and not f.charge_armed,"fresh press during control remains blocked")

func _cancel() -> void:
	for button in [Game.GUARD_DOWN,Game.THROW_BTN,Game.DIVE]:
		_setup()
		if button==Game.DIVE:
			f.p.y=1.5
			f.grounded=false
		game.control(0,Vector3.ZERO,button)
		game.tick(DT)
		check(not f.charging and not f.holding and not f.charge_armed and f.power==0.,"voluntary action cancels hold "+str(button))
	for mode in ["menu","disconnect","KO","released"]:
		_setup()
		_receive("ice")
		if mode=="released": game.control(0,Vector3.ZERO,Game.UP)
		match mode:
			"KO": game._out(f)
			"disconnect": Game.cancel_inputs(f)
			_: game.control(0,Vector3.ZERO,Game.CANCEL)
		check(not f.charging and not f.holding and not f.charge_armed and f.power==0.,mode+" clears immediately")
		for i in 205: game.tick(DT)
		check(swings==0,mode+" clears any queued strike")

func _network() -> void:
	var room:=Room.new()
	room.game=game
	room.mode=Room.HOST
	room.seats[42]=0
	_setup()
	_receive("ice")
	room.last_seen[42]=Time.get_ticks_msec()-600
	room._process(DT)
	check(f.charge_armed and f.holding,"cinematic pause is not a guest timeout")
	game.sweep_left=0.
	room._process(DT)
	check(f.charge_armed and f.holding,"allow first post-replay packet")
	var saved:=f.power
	room._apply_input(room.round_id,1,Vector2.ZERO,Game.UP,Vector2.LEFT,5.,42)
	room._apply_input(room.round_id,1,Vector2.ZERO,Game.DOWN,Vector2.LEFT,5.,42)
	_check_release("ordered guest release",saved,f.hand)
	_setup()
	room.last_seen[42]=Time.get_ticks_msec()-600
	room._process(DT)
	check(not f.holding and not f.charge_armed,"genuine timeout still clears inputs")
	_setup()
	_receive("heart")
	var data:=room.pack()
	var peer:=Game.Fighter.new()
	Room._read_fighter(data,Room.HEADER_BYTES,peer)
	check(peer.charging and absf(peer.stun-f.stun)<.001 and absf(peer.power-f.power)<.001,"remote held power and stun coexist")
	room._release_controls(f)
	check(not f.holding and not f.charge_armed and f.power==0.,"disconnect clears silently")
	room.free()

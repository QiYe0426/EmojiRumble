extends SceneTree
## Run once: godot --headless --audio-driver Dummy --path EmojiRumble --script res://tests/room_test.gd
## Starts its own headless client. Both processes have a wall-clock timeout.

const Game = preload("res://match.gd")
const Room = preload("res://room.gd")
const LOCAL := "127.0.0.1"
# The guest switches to the host's skin and back without moving seats.
const HOST_SKIN := 3
const GUEST_SKIN := 4
const DT := 1.0 / 60.0
const THROW_AIM := Vector3(0.6, 0, -0.8)
const THROW_DISTANCE := 8.75
const SKILL_AIM := Vector3(-0.8, 0, -0.6)
const CLOUD_ORIGIN := Vector3(-3.5, 0.125, -2.25)
const CHARGE_ROUND := 5
const FULL_HOLD_MS := 1050
const PIERCE_ROUND := 6
const ICE_ROUND := 7
const SCORE_ROUND := ICE_ROUND + 1
const TIMEOUT_ROUND := SCORE_ROUND + 1
const SCORE_EVENTS := [
	Vector3i(Game.KNOCKOUT, 5, -1),
	Vector3i(Game.KNOCKOUT, 0, HOST_SKIN),
	Vector3i(Game.MILESTONE, HOST_SKIN, 1),
	Vector3i(Game.KNOCKOUT, 1, GUEST_SKIN),
	Vector3i(Game.KNOCKOUT, 1, HOST_SKIN),
	Vector3i(Game.KNOCKOUT, 2, HOST_SKIN),
	Vector3i(Game.KNOCKOUT, 4, HOST_SKIN),
	Vector3i(Game.MILESTONE, HOST_SKIN, 4),
	Vector3i(Game.KNOCKOUT, 5, HOST_SKIN),
	Vector3i(Game.MILESTONE, HOST_SKIN, 5),
]
const DEVIL := 1
const ICE_TARGET := 2
const RUN_START := Vector3(-3, 0, 0)
const KO_START := Vector3(-5.125, 2.375, 8.75)
const KO_DIRECTION := Vector3(-0.75, 0.375, 0.5)

var game := Game.new()
var room := Room.new()
var client := false
var child := -1
var phase := "boot"
var deadline := 0
var received := 0
var cues := {}
var my_slot := -1
var rejoin_at := 0
var charge_frame := -1
var full_since := -1
var dashed_at_full := false
var swings: Array[int] = []
var pierced: Array[int] = []
var announcements: Array[Vector3i] = []


func _initialize() -> void:
	Engine.max_fps = 90
	client = "--client" in OS.get_cmdline_user_args()
	deadline = Time.get_ticks_msec() + (11000 if client else 14000)
	call_deferred("_boot")


func _boot() -> void:
	room.name = "Room"
	room.game = game
	root.add_child(room)
	game.reset(HOST_SKIN)
	game.active = false
	if client:
		room.assigned.connect(func(slot: int): my_slot = slot)
		room.started.connect(_started)
		room.effect.connect(_cue)
		room.effect.connect(_track_charge)
		room.lost.connect(_lost)
		_join()
		return
	game.effect.connect(room.send_effect)
	game.effect.connect(_track_charge)
	if room.host(HOST_SKIN, LOCAL) != OK:
		_fail("cannot bind loopback port %d" % Room.PORT)
		return
	phase = "lobby"
	child = OS.create_process(OS.get_executable_path(), [
		"--headless", "--audio-driver", "Dummy", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tests/room_test.gd", "--log-file", "user://room_client_test.log",
		"--quit-after", "1800", "--", "--client"
	])
	if child <= 0:
		_fail("could not launch client")


func _join() -> void:
	my_slot = -1
	phase = "connecting"
	if room.join(LOCAL, GUEST_SKIN) != OK:
		_fail("client could not connect")


func _started() -> void:
	if not room.joined or my_slot != GUEST_SKIN or room.skins[my_slot] != GUEST_SKIN:
		_fail("guest's slot or chosen skin changed after assignment")
		return
	if room.round_id == TIMEOUT_ROUND and announcements != SCORE_EVENTS:
		_fail("wrong KO or first point, match point and victory order: " + str(announcements))
		return
	if room.round_id == TIMEOUT_ROUND + 1 and rejoin_at == 0:
		if announcements != [Vector3i(Game.MILESTONE, GUEST_SKIN, Game.LIMIT)]:
			_fail("timeout winner announcement missing or duplicated")
			return
	announcements.clear()
	game.reset(my_slot)
	received = room.updates
	cues.clear()
	phase = "snapshot"


func _cue(kind: int, _at: Vector3, who: int, value: int, victim: int) -> void:
	if kind in [Game.KNOCKOUT, Game.MILESTONE] and room.round_id in [SCORE_ROUND, TIMEOUT_ROUND]:
		if victim != -1:
			_fail("unexpected victim field on a KO or milestone")
		announcements.append(Vector3i(kind, who, value))
		return
	if kind==Game.HIT and (victim<0 or victim>=Game.COUNT or victim==who):
		_fail("invalid hit recipient")
	if kind == Game.TOXIN and (who != GUEST_SKIN or value != 7 or victim != HOST_SKIN):
		_fail("poison damage was attributed to the wrong fighter")
	if room.round_id == ICE_ROUND and kind in [Game.ICE_FORM, Game.ICE_GRAB, Game.ICE_THROW, Game.ICE_BREAK]:
		var source := GUEST_SKIN
		if kind == Game.ICE_FORM:
			source = HOST_SKIN
		elif kind == Game.ICE_BREAK:
			source = ICE_TARGET
		if who != source or victim != ICE_TARGET:
			_fail("wrong ice actor or victim")
		if kind == Game.ICE_THROW and game.players[who].facing != Vector3.RIGHT:
			_fail("ice throw heading did not replicate")
		cues[kind] = value
		return
	if room.round_id == PIERCE_ROUND and who == DEVIL:
		if kind in [Game.WINDUP, Game.SPECIAL, Game.PIERCE] and game.players[DEVIL].facing != Vector3.RIGHT:
			_fail("devil effect did not use the locked cast direction")
		if kind == Game.SPECIAL and not cues.has(Game.WINDUP):
			_fail("skill launched without a windup event")
		if kind == Game.SKILL_RESULT and (cues.has(kind) or pierced.size() != value):
			_fail("skill result was duplicated or arrived before all contacts")
		if kind == Game.PIERCE:
			if not cues.has(Game.SPECIAL) or victim not in [HOST_SKIN, GUEST_SKIN] or victim in pierced:
				_fail("invalid or duplicate pierce target")
			if (victim == HOST_SKIN and value <= 0) or (victim == GUEST_SKIN and value != 0):
				_fail("pierce event confused the damage core with the suction area")
			pierced.append(victim)
		cues[kind] = value
		return
	if who != GUEST_SKIN:
		return
	var f := game.players[GUEST_SKIN]
	if kind in [Game.SWING, Game.GUARD_START, Game.PARRY, Game.BLOCK, Game.THROW, Game.REFLECT, Game.SLAM, Game.LUNGE]:
		var expected := Vector3.LEFT if room.round_id == 1 else Vector3.RIGHT
		if not f.facing.is_equal_approx(expected):
			_fail("effect %d used stale facing" % kind)
	if kind == Game.RUSH and not f.dash_dir.is_equal_approx(Vector3.RIGHT):
		_fail("dash effect used stale direction")
	if kind in [Game.WINDUP, Game.SPECIAL] and not f.facing.is_equal_approx(SKILL_AIM):
		_fail("skill effect used stale facing")
	cues[kind] = value


func _track_charge(kind: int, _at: Vector3, who: int, value: int, _victim: int) -> void:
	if room.round_id == CHARGE_ROUND and who == GUEST_SKIN and kind == Game.SWING:
		swings.append(value)


func _lost(reason: String) -> void:
	if phase != "host exit" or room.mode != Room.SINGLE or room.joined:
		_fail("unexpected disconnect: " + reason)
		return
	phase = "done"
	quit(0)


func _fail(reason: String) -> void:
	printerr("ENet %s failed at %s: %s" % ["client" if client else "host", phase, reason])
	phase = "done"
	quit(1)


func _process(_dt: float) -> bool:
	if phase == "done":
		return false
	if Time.get_ticks_msec() > deadline:
		_fail("timeout")
	elif phase != "boot":
		if client:
			_client_frame()
		else:
			_host_frame()
	return false


func _host_frame() -> void:
	if not OS.is_process_running(child):
		if phase != "client exit" or OS.get_process_exit_code(child) != 0:
			_fail("client exited early or failed; see user://room_client_test.log")
		else:
			print("ENet OK: shared skins, names, input order, strafe, aim, items, reflection, combos, skills, six clouds, parry, block, throw, slam timings, punch windup, held heavy punch, pierce, pull, skill result, ice push/grab/throw/break, milestones, timeout win, dash, lunge, restart, rejoin with KO, both disconnects")
			phase = "done"
			quit(0)
		return
	var f := game.players[GUEST_SKIN]
	match phase:
		"lobby":
			if room.seats.size() != 2:
				return
			if room.seats[1] != HOST_SKIN or GUEST_SKIN not in room.seats.values():
				_fail("wrong player slots")
				return
			if f.skin != HOST_SKIN:
				return
			if game.players[HOST_SKIN].skin != HOST_SKIN or room.names[GUEST_SKIN] != "同角客人":
				_fail("host lost a skin or nickname when two players selected ice")
				return
			room.select_fighter(HOST_SKIN, "同角房主")
			phase = "restore skin"
		"restore skin":
			if f.skin != GUEST_SKIN:
				return
			if room.names[GUEST_SKIN] != "毒雾客人":
				_fail("the guest's updated nickname did not reach the host")
				return
			_prepare_round()
			phase = "movement"
		"movement":
			if f.desired == Vector3.LEFT and room.last_seen.size() == 1:
				game.bombs.clear()
				game.clouds.clear()
				var host := game.players[HOST_SKIN]
				host.hitstop = 0.0
				host.hp = 0
				host.strike_offset = Vector3.ZERO
				host.lunge = 0.0
				host.diving = false
				host.dive_windup = 0.0
				host.guard = 0.0
				host.parry = 0.0
				host.punch_pending = false
				host.fist = 0.0
				game.players[0].carried_by = -1
				game.players[5].carrying = -1
				game.players[1].ice_thrower = -1
				game.players[1].ice_flight = 0.0
				game.tick(DT)
				game.drops[1].p = f.p + Vector3.RIGHT * 1.5
				game.drops[1].p.y = Game.level(game.drops[1].p)
				game.drops[1].kind = Game.HEART
				game.drops[1].delay = 0.0
				room.send_effect(Game.PAD, f.p, f.id, 41)
				phase = "pickup"
		"pickup":
			if f.throw_range == 3.0:
				game.tick(DT)
				if f.held != Game.BOMB or f.hp != 25 or game.drops[1].delay <= 0:
					_fail("PICK must apply the heart and keep the bomb ready")
					return
				phase = "use"
		"use":
			if f.throw_range == THROW_DISTANCE:
				game.tick(DT)
				if f.held != -1 or game.bombs.size() != 1:
					_fail("USE did not throw the bomb")
					return
				phase = "jump"
		"jump":
			if f.jump_buffer > 0:
				game.tick(DT)
				var target := game.players[HOST_SKIN]
				# Both fighters jump so they stay within reach until contact.
				target.p = f.p + Vector3.LEFT * 1.85
				target.grounded = false
				target.v = Vector3.UP * f.v.y
				target.frozen = 0.0
				target.stun = 0.0
				target.wall_stun = 0.
				# Return the same bomb from the host so a guest punch can deflect it.
				var bomb := game.bombs[0]
				bomb.owner = HOST_SKIN
				bomb.start = f.p + Vector3.LEFT + 1.16 * Vector3.UP
				bomb.velocity = Vector3.RIGHT+Vector3.UP*10.5
				bomb.mode = Game.Bomb.HIGH
				bomb.thrown_at = 0.
				bomb.age = 0.0
				bomb.rebuild()
				phase = "punch"
		"punch":
			if f.jab_buffer > 0:
				game.tick(DT)
				if f.fist <= 0 or not f.punch_pending or game.players[HOST_SKIN].hp != 0 or game.bombs[0].owner != HOST_SKIN:
					_fail("punch did not start with a harmless windup")
					return
				phase = "punch windup"
		"punch windup":
			if f.throw_range == 9.25:
				if not _finish_punch(f):
					return
				if not f.strike_bomb or f.combo != 0 or game.players[HOST_SKIN].hp != 0:
					_fail("the first jab must stop at the incoming bomb")
					return
				phase = "return confirmed"
		"return confirmed":
			if f.jab_buffer > 0:
				# Resolve the buffered second jab once the ball has passed the host.
				for frame in 30:
					game.tick(DT)
					if f.punch_pending:
						break
				if not _finish_punch(f):
					return
				phase = "swing confirmed"
		"swing confirmed":
			if f.jump_buffer > 0:
				_next_round()
				game.players[HOST_SKIN].p = game.players[GUEST_SKIN].p + Vector3.RIGHT * 1.8
				phase = "skill"
		"skill":
			if f.skill_buffer > 0:
				game.tick(DT)
				if not game.clouds.is_empty() or f.cast <= 0 or not f.cast_pending:
					_fail("poison cloud appeared before the spell finished winding up")
					return
				phase = "poison windup"
		"poison windup":
			if f.throw_range == 9.75:
				for n in 10:
					game.tick(DT)
					if n < 9 and not game.clouds.is_empty():
						_fail("poison released before the tenth frame")
						return
				if f.skill_cd <= 0 or game.clouds.size() != 1 or game.clouds[0].owner != f.id or f.cast <= 0:
					_fail("SKILL did not create a poison cloud")
					return
				phase = "skill confirmed"
		"skill confirmed":
			if f.desired == Vector3.FORWARD:
				var cooldown := f.skill_cd
				game.tick(DT)
				if game.clouds.size() != 1 or f.skill_cd >= cooldown:
					_fail("duplicate cloud on cooldown")
					return
				_next_round()
				var guard := game.players[GUEST_SKIN]
				guard.p = Vector3.ZERO
				guard.p.y = Game.level(guard.p)
				_attack_guard(guard)
				phase = "guard"
		"guard":
			if f.guard_held and f.parry > 0:
				if not _finish_punch(game.players[HOST_SKIN]):
					return
				phase = "parry"
		"parry":
			if f.throw_range == 9.5:
				# A second opponent attacks while the parried opponent is still stunned.
				for n in 18:
					game.tick(DT)
				var second := game.players[DEVIL]
				second.dead = 0.0
				second.next_think = 5.0
				_attack_guard(f, second.id)
				if not _finish_punch(second):
					return
				if f.guard <= 0 or f.parry > 0:
					_fail("second punch did not reach the normal block window")
					return
				second.dead = 30.0
				phase = "block"
		"block":
			if not f.guard_held and f.guard <= 0:
				game.players[HOST_SKIN].p = f.p + Vector3.RIGHT * 1.8
				phase = "grapple"
		"grapple":
			if f.throw_buffer > 0:
				game.tick(DT)
				phase = "grapple confirmed"
		"grapple confirmed":
			if f.jump_buffer > 0:
				_next_round()
				phase = "jump for slam"
		"jump for slam":
			if f.jump_buffer > 0:
				for n in 12:
					game.tick(DT)
				phase = "dive"
		"dive":
			if f.dive_buffer > 0:
				game.tick(DT)
				phase = "dive windup"
		"dive windup":
			if f.throw_range == 8.25:
				var start := f.p
				for n in 14:
					game.tick(DT)
					if n < 13 and (f.p != start or f.dive_windup <= 0):
						_fail("dive left the windup early")
						return
				if not f.diving or f.v.y >= 0 or f.dive_windup > 0:
					_fail("dive failed to launch after fourteen ticks")
					return
				phase = "falling"
		"falling":
			if f.throw_range == 8.5:
				for n in 18:
					game.tick(DT)
					if f.grounded:
						break
				phase = "dive recovery"
		"dive recovery":
			if f.throw_range == 8.75:
				for n in 26:
					game.tick(DT)
					if f.dive_recovery <= 0:
						break
				if f.dive_recovery > 0:
					_fail("landing recovery did not expire")
					return
				phase = "landed"
		"landed":
			if f.jump_buffer > 0:
				_next_round()
				phase = "charge"
		"charge":
			_tick_charge(f)
		"heavy windup":
			if f.throw_range == 9.25:
				if not _finish_punch(f):
					return
				if swings != [0, 1] or f.fist <= 0:
					_fail("release did not produce exactly one heavy swing")
					return
				phase = "heavy released"
		"heavy released":
			if f.jump_buffer > 0:
				# Continue past recovery to catch a second, buffered strike.
				for n in 36:
					game.tick(DT)
				if swings != [0, 1] or f.charging or f.fist > 0:
					_fail("heavy punch retriggered after release")
					return
				_next_round()
				_prepare_pierce()
				phase = "prepare pierce"
		"prepare pierce":
			if f.throw_range == 9.75:
				game.control(DEVIL, Vector3.ZERO, Game.SKILL, Vector3.RIGHT)
				game.tick(DT)
				phase = "pierce windup"
		"pierce windup":
			if f.throw_range == 10.25:
				# Aiming elsewhere during the cast must not turn the skill.
				game.control(DEVIL, Vector3.ZERO, 0, Vector3.LEFT)
				for n in 24:
					game.tick(DT)
					if n < 5 and (not game.players[DEVIL].cast_pending or game.players[DEVIL].travel > 0):
						_fail("devil attack started before the sixth frame")
						return
					if n == 5 and game.players[DEVIL].cast_pending:
						_fail("devil did not launch on the sixth frame")
						return
					if game.players[HOST_SKIN].pull_left > 0:
						break
				if game.players[HOST_SKIN].pull_left <= 0 or f.pull_left > 0:
					_fail("the moving dash did not pull the first opponent separately")
					return
				phase = "pierce travel"
		"pierce travel":
			if f.throw_range == 11.25:
				var devil := game.players[DEVIL]
				for n in 40:
					game.tick(DT)
					if devil.cast <= 0 and f.pull_left <= 0:
						break
				if devil.cast_hits != 2 or f.hp != 0 or game.players[HOST_SKIN].hp <= 0:
					_fail("expected one damaged target and one suction-only target")
					return
				phase = "pierce end"
		"pierce end":
			if f.throw_range == 12.25:
				_next_round()
				_prepare_ice()
				phase = "freeze"
		"freeze":
			if f.throw_range == 8.0:
				game.control(HOST_SKIN, Vector3.ZERO, Game.SKILL, Vector3.FORWARD)
				for n in 1+roundi(Game.CAST_DELAY[3]*60):
					game.tick(DT)
				if game.players[ICE_TARGET].frozen < 2.95:
					_fail("ice skill did not freeze a target for three seconds")
					return
				phase = "push ice"
		"push ice":
			if f.desired == Vector3.RIGHT:
				for n in 18:
					game.tick(DT)
				if game.players[ICE_TARGET].p.x <= 0.1:
					_fail("walking into ice did not push it")
					return
				phase = "grab ice"
		"grab ice":
			if f.throw_range == 9.0:
				game.tick(DT)
				game.tick(DT)
				if f.carrying != ICE_TARGET or game.players[ICE_TARGET].carried_by != f.id:
					_fail("G did not lift the frozen opponent")
					return
				phase = "carry ice"
		"carry ice":
			if f.throw_range == 10.0:
				for n in 16:
					game.tick(DT)
				phase = "throw ice"
		"throw ice":
			if f.throw_range == 11.0:
				game.tick(DT)
				game.tick(DT)
				if f.carrying != -1 or game.players[ICE_TARGET].ice_thrower != f.id:
					_fail("second G did not throw the frozen opponent")
					return
				phase = "ice flight"
		"ice flight":
			if f.throw_range == 12.0:
				var target := game.players[ICE_TARGET]
				for n in 100:
					game.tick(DT)
					if target.frozen <= 0:
						break
				if target.frozen > 0 or target.ice_thrower != -1 or target.ice_flight > 0:
					_fail("ice did not break on collision")
					return
				phase = "ice broken"
		"ice broken":
			if f.throw_range == 13.0:
				_score_rounds()
				_next_round()
				phase = "dash"
		"dash":
			if f.dash > 0:
				game.tick(DT)
				phase = "lunge"
		"lunge":
			if f.jab_buffer > 0:
				game.tick(DT)
				if not _finish_punch(f):
					return
				phase = "guest exit"
		"guest exit":
			if room.seats.size() == 1:
				if f.human or f.holding or not room.last_seen.is_empty():
					_fail("guest slot was not returned to AI")
					return
				# A returning guest must see the KO without receiving its original effect.
				var knocked := game.players[5]
				knocked.dead = 0.9375
				knocked.ko_start = KO_START
				knocked.ko_dir = KO_DIRECTION
				phase = "rejoin"
		"rejoin":
			if room.seats.size() == 2 and f.jump_buffer > 0:
				room.close()
				phase = "client exit"
	if room.mode == Room.HOST and game.active:
		room.broadcast()


func _finish_punch(f: Game.Fighter) -> bool:
	if not f.punch_pending or f.strike_delay <= 0:
		_fail("missing punch windup")
		return false
	var frames := roundi(f.strike_delay / DT)
	for n in frames:
		game.tick(DT)
		if f.punch_pending != (n + 1 < frames):
			_fail("contact frame differs from the announced punch delay")
			return false
	return true


func _tick_charge(f: Game.Fighter) -> void:
	# Follow real physics time while the guest holds the button over ENet.
	if charge_frame < 0:
		if not f.holding:
			return
		charge_frame = Engine.get_physics_frames() - 1
	if f.holding:
		while charge_frame < Engine.get_physics_frames():
			game.tick(DT)
			charge_frame += 1
			if (f.punch_pending and not swings.is_empty()) or (not f.punch_pending and swings != [0]):
				_fail("expected just the initial jab while holding")
				return
			if full_since < 0 and f.charging and f.power == 1.0:
				full_since = Time.get_ticks_msec()
			if full_since >= 0 and f.dash > 0:
				dashed_at_full = true
			if full_since >= 0 and (not f.charging or f.power != 1.0 or f.fist > 0):
				_fail("host lost the fully charged punch before release")
				return
		return
	var held_ms := Time.get_ticks_msec() - full_since
	if full_since < 0 or held_ms < FULL_HOLD_MS:
		_fail("guest released before holding full power for one second")
		return
	if not dashed_at_full or f.dash > 0:
		_fail("host did not finish a dash while holding full power")
		return
	game.tick(DT)
	if swings != [0] or f.charging or f.power != 0 or f.fist <= 0 or not f.punch_pending:
		_fail("release did not start a delayed heavy punch")
		return
	print("Held full power through a dash for %d ms before heavy windup" % held_ms)
	phase = "heavy windup"


func _prepare_pierce() -> void:
	var devil := game.players[DEVIL]
	devil.dead = 0.0
	devil.next_think = 5.0
	devil.p = RUN_START
	game.players[HOST_SKIN].p = RUN_START + Vector3(2.0, 0, 0.25)
	game.players[GUEST_SKIN].p = RUN_START + Vector3(4.0, 0, -1.6)
	for f in [devil, game.players[HOST_SKIN], game.players[GUEST_SKIN]]:
		f.p.y = Game.level(f.p)


func _prepare_ice() -> void:
	var target := game.players[ICE_TARGET]
	target.dead = 0.0
	target.next_think = 6.0
	target.p = Vector3.ZERO
	game.players[HOST_SKIN].p = Vector3.BACK * 3.0
	game.players[GUEST_SKIN].p = Vector3.LEFT * 2.0
	for f in [target, game.players[HOST_SKIN], game.players[GUEST_SKIN]]:
		f.p.y = Game.level(f.p)


func _score_rounds() -> void:
	# Both rounds finish between snapshots. Reliable announcements must arrive
	# in order before each restart, independently of the guest's score display.
	_next_round()
	for pair in [Vector2i(5, -1), Vector2i(0, HOST_SKIN), Vector2i(1, GUEST_SKIN),
			Vector2i(1, HOST_SKIN), Vector2i(2, HOST_SKIN), Vector2i(4, HOST_SKIN), Vector2i(5, HOST_SKIN)]:
		var target := game.players[pair.x]
		target.dead = 0
		target.attacker = pair.y
		target.last_hit = 1.0 if pair.y >= 0 else 0.0
		game._out(target)
	_next_round()
	game.players[GUEST_SKIN].damage = 1
	game.clock = DT * 0.5
	game.tick(DT)


func _next_round() -> void:
	game.reset(HOST_SKIN)
	game.countdown = 0
	# Keep random pickups away from the guest during the input checks.
	for drop in game.drops:
		drop.delay = 2.0
	room.begin()
	for bot in game.players:
		if not bot.human:
			bot.dead = 30.0


func _attack_guard(defender: Game.Fighter, attacker_id := HOST_SKIN) -> void:
	var attacker := game.players[attacker_id]
	attacker.p = defender.p + Vector3.RIGHT * 1.8
	attacker.v = Vector3.ZERO
	game.control(attacker_id, Vector3.ZERO, Game.DOWN | Game.UP, Vector3.LEFT)
	game.tick(DT)


func _prepare_round() -> void:
	_next_round()
	var host := game.players[HOST_SKIN]
	host.score = 2
	host.skill_cd = 3.75
	host.frozen = 0.375
	host.cast = 0.125
	host.stun = 0.25
	host.wall_stun = .70
	host.bolt = 1.
	host.paralysis = .375
	host.combo = 3
	host.combo_left = 0.875
	host.guard = 0.5
	host.guard_cd = 1.25
	host.parry = 0.0625
	host.throw_cd = 0.75
	host.diving = true
	host.dive_windup = Game.DIVE_WINDUP
	game.players[5].dive_recovery = 0.25
	game.set_skin(0, GUEST_SKIN)
	host.lunge = 0.125
	host.hitstop = 0.03125
	host.punch_pending = true
	host.fist = 0.1875
	host.strike_delay = 0.125
	host.strike_angle = 73.5
	host.strike_kind = 2
	host.impact_dir = THROW_AIM
	host.cast_length = 0.375
	host.cast_hits = 5
	host.travel = 3.125
	host.damage = 321
	host.hp = 417
	host.strike_offset = Vector3(1.25, -1.5, 2.5)
	game.players[0].carried_by = 5
	game.players[5].carrying = 0
	game.players[1].ice_thrower = GUEST_SKIN
	game.players[1].ice_flight = 0.4375
	var f := game.players[GUEST_SKIN]
	f.p = Vector3(0, 0, 4)
	f.p.y = Game.level(f.p)
	f.held = Game.BOMB
	f.bomb_age = 1.25
	f.hp = 70
	f.throw_range = 5.25
	f.strike_reach = 3.125
	game.drops[0].kind = Game.HEART
	# Exercise a full snapshot before clearing it for the live throwing test.
	for i in 6:
		var bomb := Game.Bomb.new()
		bomb.owner = i
		bomb.start = Vector3(i, 2, 3)
		bomb.mode = i%4
		bomb.thrown_at = 4.
		bomb.age = 4.25
		bomb.launch(Vector3.FORWARD,4.)
		game.bombs.append(bomb)
	for i in Game.COUNT:
		var cloud := Game.Cloud.new()
		cloud.p = CLOUD_ORIGIN + Vector3.RIGHT * i
		cloud.owner = (GUEST_SKIN + i) % Game.COUNT
		cloud.airborne = i % 2 == 1
		cloud.left = 2.5
		cloud.pulse = 0.125
		game.clouds.append(cloud)
	var packet := room.pack()
	var size := packet.size()
	print("Full ENet state: %d bytes" % size)
	if packet[11] != Room.STATE_VERSION or not Room._valid_snapshot(packet):
		_fail("unexpected state protocol revision")
	if size + 6 > 1200:
		_fail("snapshot leaves too little room for transport headers")


func _client_frame() -> void:
	var f := game.players[GUEST_SKIN]
	match phase:
		"connecting":
			if rejoin_at == 0 and room.joined and f.human:
				if my_slot != GUEST_SKIN or f.skin != GUEST_SKIN:
					_fail("guest did not initially receive the requested poison fighter")
					return
				room.select_fighter(HOST_SKIN, "同角客人")
				phase = "duplicate skin"
		"duplicate skin":
			if room.names[HOST_SKIN] == "同角房主":
				var host := game.players[HOST_SKIN]
				if host.skin != f.skin or host.skin != HOST_SKIN or host.id == f.id or not host.human or not f.human:
					_fail("duplicate skin selection changed a seat")
					return
				room.select_fighter(GUEST_SKIN, "毒雾客人")
				phase = "await start"
		"snapshot":
			if room.updates == received:
				return
			var host := game.players[HOST_SKIN]
			if not f.human or not host.human or game.players[1].human:
				_fail("wrong human/bot roster")
				return
			if room.round_id == 1:
				if host.score != 2 or game.drops.size() != 6 or game.drops[0].kind != Game.HEART or game.drops[0].delay != 2.0:
					_fail("bad score or pickup snapshot")
					return
				if f.held != Game.BOMB or f.bomb_age != 1.25 or f.hp != 70 or f.throw_range != 5.25 or f.strike_reach != 3.125:
					_fail("bad held item or range snapshot")
					return
				if host.skill_cd != 3.75 or host.frozen != 0.375 or host.cast != 0.125 or host.stun != 0.25 or host.wall_stun != .70:
					_fail("bad skill or status timers")
					return
				if host.combo != 3 or host.combo_left != 0.875:
					_fail("bad combo snapshot")
					return
				if host.bolt!=1. or host.paralysis!=.375:
					_fail("charge and paralysis must coexist in a snapshot")
					return
				if host.guard != 0.5 or host.guard_cd != 1.25 or host.parry != 0.0625 or host.throw_cd != 0.75:
					_fail("bad defense timers")
					return
				if not host.diving or host.lunge != 0.125 or host.hitstop != 0.03125 or not is_equal_approx(host.dive_windup, Game.DIVE_WINDUP):
					_fail("bad dive, lunge or hitstop state")
					return
				if game.players[5].dive_recovery != 0.25 or game.players[0].skin != GUEST_SKIN or game.players[0].id != 0:
					_fail("dive recovery or duplicate bot skin lost in snapshot")
					return
				if not host.punch_pending or host.fist != 0.1875 or host.strike_delay != 0.125 or host.strike_angle != 73.5 or host.strike_kind != 2:
					_fail("bad hammer windup snapshot")
					return
				if host.cast_length != 0.375 or host.cast_hits != 5 or host.travel != 3.125 or host.impact_dir != THROW_AIM:
					_fail("bad cast, travel or knockback snapshot")
					return
				if game.players[0].carried_by != 5 or game.players[5].carrying != 0 or f.carrying != -1 or f.carried_by != -1:
					_fail("bad ice carry links")
					return
				if host.hp != 417 or host.strike_offset != Vector3(1.25, -1.5, 2.5):
					_fail("damage percentage or 3D aim lost in snapshot")
					return
				if host.damage != 321 or game.players[1].ice_thrower != GUEST_SKIN or game.players[1].ice_flight != 0.4375:
					_fail("bad damage or ice projectile snapshot")
					return
				if game.bombs.size() != 6 or game.bombs[5].owner != 5 or game.bombs[5].start != Vector3(5, 2, 3) or game.bombs[5].age!=4.25 or game.bombs[5].thrown_at!=4. or game.bombs[5].mode!=Game.Bomb.LOW:
					_fail("bad projectile snapshot")
					return
				if game.clouds.size() != Game.COUNT:
					_fail("missing clouds after all six bombs")
					return
				for i in Game.COUNT:
					var cloud := game.clouds[i]
					if cloud.airborne != (i % 2 == 1) or cloud.p != CLOUD_ORIGIN + Vector3.RIGHT * i or cloud.owner != (GUEST_SKIN + i) % Game.COUNT or cloud.left != 2.5 or cloud.pulse != 0.125:
						_fail("wrong owner or timer on cloud %d" % i)
						return
				phase = "move"
			elif f.held != -1 or host.score != 0 or not game.bombs.is_empty() or not game.clouds.is_empty():
				_fail("stale round state")
			elif host.frozen > 0 or host.combo != 0 or f.skill_cd > 0:
				_fail("status or cooldown leaked across rounds")
			elif room.round_id == 2:
				room.send_controls(Vector3.ZERO, Game.SKILL, SKILL_AIM)
				phase = "poison windup"
			elif room.round_id == 3:
				if not host.punch_pending:
					_fail("guest could not see the incoming attack before parrying")
					return
				room.send_controls(Vector3.ZERO, Game.GUARD_DOWN, Vector3.RIGHT)
				phase = "guard"
			elif room.round_id == 4:
				room.send_controls(Vector3.ZERO, Game.JUMP, Vector3.RIGHT)
				phase = "jump for slam"
			elif room.round_id == CHARGE_ROUND:
				room.send_controls(Vector3.ZERO, Game.DOWN, Vector3.RIGHT)
				phase = "charge"
			elif room.round_id == PIERCE_ROUND:
				room.send_controls(Vector3.ZERO, Game.UP, Vector3.RIGHT, 9.75)
				phase = "pierce windup"
			elif room.round_id == ICE_ROUND:
				room.send_controls(Vector3.ZERO, Game.UP, Vector3.RIGHT, 8.0)
				phase = "freeze"
			elif room.round_id != TIMEOUT_ROUND + 1:
				_fail("unexpected round number")
			elif rejoin_at == 0:
				room.send_controls(Vector3.RIGHT, Game.DASH)
				phase = "dash"
			elif f.cooldown > 0.0:
				var knocked := game.players[5]
				if knocked.dead != 0.9375 or knocked.ko_start != KO_START or knocked.ko_dir != KO_DIRECTION:
					_fail("late join did not receive the active knockout")
					return
				room.send_controls(Vector3.RIGHT, Game.JUMP)
				phase = "host exit"
			else:
				_fail("late join did not receive the current match")
		"move":
			if f.v.x < 0:
				if not game.clouds.is_empty() or not game.bombs.is_empty():
					_fail("removed projectiles or cloud lingered")
					return
				if not f.facing.is_equal_approx(Vector3.FORWARD) or f.throw_range != 13.0:
					_fail("movement and camera aim were not independent")
					return
				room.send_controls(Vector3.ZERO, Game.PICK, Vector3.FORWARD, 1.0)
				phase = "pickup"
			else:
				room.send_controls(Vector3.LEFT, 0, Vector3.FORWARD, 15.0)
		"pickup":
			if f.held == Game.BOMB and f.hp == 25 and f.throw_range == 3.0 and cues.get(Game.PAD) == 41 and cues.get(Game.USE_ITEM) == Game.HEART:
				# PICK was reliable action 1. Force both forms of cross-channel reordering.
				room._move.rpc_id(1, room.round_id, 0, Vector2.RIGHT, Vector2.RIGHT, 12.0)
				room._move.rpc_id(1, room.round_id, 2, Vector2.LEFT, Vector2.LEFT, 6.0)
				room._action.rpc_id(1, room.round_id, 1, Vector2.RIGHT, Game.DASH, Vector2.RIGHT, 9.0)
				received = room.updates
				phase = "out of order"
		"out of order":
			if room.updates >= received + 5:
				if f.throw_range != 3.0 or f.facing != Vector3.FORWARD or f.dash > 0:
					_fail("stale, premature or duplicate control changed an accepted action")
					return
				room.send_controls(Vector3.ZERO, Game.USE, THROW_AIM, THROW_DISTANCE)
				phase = "throw"
		"throw":
			if f.held == -1 and game.bombs.size() == 1 and cues.get(Game.USE_ITEM) == Game.BOMB:
				var b := game.bombs[0]
				var delta := Game.flat(b.end - f.p)
				if b.owner != GUEST_SKIN or f.throw_range != THROW_DISTANCE or delta.distance_to(THROW_AIM * THROW_DISTANCE) > 0.15:
					_fail("bomb landed away from guest aim")
					return
				room.send_controls(Vector3.LEFT, Game.JUMP, Vector3.FORWARD)
				phase = "airborne"
		"airborne":
			if not f.grounded and f.v.y > 0 and cues.get(Game.STEP) == 1:
				if game.bombs[0].owner != HOST_SKIN:
					_fail("incoming bomb did not change owner")
					return
				room.send_controls(Vector3.ZERO, Game.DOWN | Game.UP, Vector3.LEFT)
				phase = "punch windup"
		"punch windup":
			if f.punch_pending:
				if not _check_windup(f, 0, 9) or cues.has(Game.SWING) or cues.has(Game.REFLECT):
					_fail("missing guest jab windup or contact happened early")
					return
				if game.players[HOST_SKIN].hp != 0 or game.bombs[0].owner != HOST_SKIN:
					_fail("damage or deflection before jab contact")
					return
				phase = "swing"
		"swing":
			if f.punch_pending:
				room.send_controls(Vector3.ZERO, 0, Vector3.LEFT, 9.25)
			elif f.fist > 0 and cues.has(Game.SWING) and cues.has(Game.REFLECT):
				var bomb := game.bombs[0]
				if bomb.owner != f.id or bomb.reflected_at<0.0 or absf(bomb.start.x-bomb.end.x-Game.BOMB_BAT_DISTANCE[0])>0.1 or cues[Game.REFLECT] != HOST_SKIN:
					_fail("reflected bomb retained its prior owner or trajectory")
					return
				if not f.strike_bomb or f.strike_lock!=-1 or f.combo!=0 or game.players[HOST_SKIN].hp!=0 or f.hitstop<=0:
					_fail("guest saw a punch travel through the bomb")
					return
				if (f.p+Vector3.UP+f.strike_offset).distance_to(bomb.start+Vector3.UP*0.45)>0.01:
					_fail("guest did not see the glove stop at bomb contact")
					return
				room.send_controls(Vector3.ZERO,Game.DOWN|Game.UP,Vector3.LEFT)
				phase = "followup"
		"followup":
			if f.combo>0:
				var target := game.players[HOST_SKIN]
				if f.strike_bomb or f.combo != 1 or f.combo_left <= 0 or target.hp <= 0 or target.stun <= 0 or f.hitstop <= 0:
					_fail("landed hit did not replicate combo and stun")
					return
				if target.impact_dir.dot(Vector3.LEFT) < 0.99:
					_fail("victim received incorrect knockback direction")
					return
				if not is_equal_approx(f.strike_reach, Game.reach_for(GUEST_SKIN, 0)):
					_fail("stale attack radius for selected fighter")
					return
				room.send_controls(Vector3.LEFT, Game.JUMP)
				phase = "restart"
		"poison windup":
			if f.cast_pending and cues.get(Game.WINDUP) == GUEST_SKIN:
				if f.cast <= 0 or f.cast_length < f.cast or not game.clouds.is_empty() or cues.has(Game.SPECIAL):
					_fail("guest did not see poison preparation before release")
					return
				room.send_controls(Vector3.ZERO, Game.UP, Vector3.RIGHT, 9.75)
				phase = "casting"
		"casting":
			if not f.cast_pending and cues.has(Game.SPECIAL) and cues.has(Game.TOXIN) and f.skill_cd > 0 and f.cast > 0:
				if game.clouds.size() != 1 or game.clouds[0].owner != f.id or game.clouds[0].left <= 0:
					_fail("missing guest poison cloud")
					return
				var victim := game.players[HOST_SKIN]
				if victim.hp != 7 or victim.poisoned <= 0 or game.clouds[0].pulse <= 0 or f.hp != 0:
					_fail("poison damage, pulse or victim marker did not replicate")
					return
				room.send_controls(Vector3.FORWARD, Game.SKILL, SKILL_AIM)
				phase = "restart"
		"guard":
			if f.guard_held and f.parry > 0 and cues.has(Game.GUARD_START) and cues.has(Game.PARRY):
				if game.players[HOST_SKIN].stun <= 0 or f.hp > 0:
					_fail("parry failed to protect the guest")
					return
				room.send_controls(Vector3.ZERO, Game.UP, Vector3.RIGHT, 9.5)
				phase = "blocking"
		"blocking":
			if f.guard > 0 and f.parry <= 0 and cues.has(Game.BLOCK):
				if f.hp > 0 or f.guard_cd <= 0:
					_fail("normal block failed")
					return
				room.send_controls(Vector3.ZERO, Game.GUARD_UP, Vector3.RIGHT)
				phase = "lower shield"
		"lower shield":
			if not f.guard_held and f.guard <= 0:
				room.send_controls(Vector3.ZERO, Game.THROW_BTN, Vector3.RIGHT)
				phase = "grapple"
		"grapple":
			if f.throw_cd > 0 and cues.has(Game.THROW):
				if game.players[HOST_SKIN].v.y <= 0 or f.hitstop <= 0:
					_fail("grapple failed to lift the target")
					return
				room.send_controls(Vector3.ZERO, Game.JUMP)
				phase = "restart"
		"jump for slam":
			if not f.grounded and f.v.y > 0:
				room.send_controls(Vector3.ZERO, Game.DIVE, Vector3.RIGHT)
				phase = "dive windup"
		"dive windup":
			if f.diving and f.dive_windup > 0:
				if not f.v.is_zero_approx() or not is_equal_approx(f.dive_windup, Game.DIVE_WINDUP):
					_fail("guest missed the opening hover")
					return
				room.send_controls(Vector3.ZERO, Game.UP, Vector3.RIGHT, 8.25)
				phase = "diving"
		"diving":
			if f.diving and f.v.y < 0:
				room.send_controls(Vector3.ZERO, Game.UP, Vector3.RIGHT, 8.5)
				phase = "slam"
		"slam":
			if f.grounded and not f.diving and cues.has(Game.SLAM):
				if absf(f.dive_recovery - Game.DIVE_RECOVERY) > 0.001 or f.dive_windup != 0:
					_fail("guest missed the landing recovery")
					return
				room.send_controls(Vector3.ZERO, Game.UP, Vector3.RIGHT, 8.75)
				phase = "dive recovery"
		"dive recovery":
			if f.grounded and f.dive_recovery <= 0:
				room.send_controls(Vector3.ZERO, Game.JUMP)
				phase = "restart"
		"charge":
			if full_since < 0 and f.charging and f.power == 1.0:
				full_since = Time.get_ticks_msec()
				room.send_controls(Vector3.RIGHT, Game.DASH, Vector3.RIGHT)
				return
			if full_since >= 0 and f.dash > 0:
				dashed_at_full = true
			if full_since >= 0 and (swings != [0] or not f.charging or f.power != 1.0 or f.fist > 0):
				_fail("guest did not retain the fully charged punch")
				return
			if full_since >= 0 and Time.get_ticks_msec() - full_since >= FULL_HOLD_MS:
				if not dashed_at_full or f.dash > 0 or not cues.has(Game.RUSH):
					_fail("guest did not observe a full dash while charged")
					return
				room.send_controls(Vector3.ZERO, Game.UP, Vector3.RIGHT)
				phase = "heavy windup"
			else:
				# Ordinary movement packets keep the connection active without another DOWN.
				room.send_controls(Vector3.ZERO, 0, Vector3.RIGHT)
		"heavy windup":
			if f.punch_pending:
				if swings != [0] or not _check_windup(f, 1, 16) or f.charging or f.power != 0:
					_fail("missing guest heavy punch windup or contact happened early")
					return
				phase = "heavy released"
		"heavy released":
			if f.punch_pending:
				room.send_controls(Vector3.ZERO, 0, Vector3.RIGHT, 9.25)
			elif swings.size() >= 2 and f.fist > 0:
				if swings != [0, 1] or f.charging or f.power != 0:
					_fail("guest did not receive a single heavy follow-through")
					return
				if not is_equal_approx(f.strike_reach, Game.reach_for(GUEST_SKIN, 1)):
					_fail("released punch did not replicate heavy reach")
					return
				room.send_controls(Vector3.ZERO, Game.JUMP)
				phase = "restart"
		"pierce windup":
			var devil := game.players[DEVIL]
			if devil.cast > 0 and cues.get(Game.WINDUP) == DEVIL:
				if not devil.cast_pending or roundi(devil.cast_length / DT) != 22 or devil.travel != 0 or devil.cast_hits != 0 or cues.has(Game.SPECIAL):
					_fail("devil travelled or fired before the cast finished winding up")
					return
				room.send_controls(Vector3.ZERO, Game.UP, Vector3.RIGHT, 10.25)
				phase = "pierce travel"
		"pierce travel":
			var devil := game.players[DEVIL]
			if devil.travel > 0 and cues.get(Game.SPECIAL) == DEVIL:
				var distance := Game.flat(devil.p - RUN_START)
				if devil.cast_pending or devil.facing != Vector3.RIGHT or not Game.devil_running(devil) or not distance.is_equal_approx(Vector3.RIGHT * devil.travel):
					_fail("devil position or direction diverged from active travel")
					return
				if devil.travel >= Game.SKILL_RANGES[DEVIL] or cues.has(Game.SKILL_RESULT):
					_fail("devil teleported to the end or announced a premature result")
					return
				var target := game.players[HOST_SKIN]
				if target.pull_left <= 0 or target.pull_left > 0.2 or target.impact_dir.dot(Vector3.FORWARD) < 0.99:
					_fail("first victim did not pull perpendicular to the dash")
					return
				if not target.pull_vector.is_equal_approx(Vector3.FORWARD * 0.25) or not target.impact_dir.is_normalized():
					_fail("the guest lost the original distance to the dash lane")
					return
				if roundi(devil.hitstop / DT) != 3:
					_fail("devil hit stop did not last three frames")
					return
				room.send_controls(Vector3.ZERO, Game.UP, Vector3.RIGHT, 11.25)
				phase = "pierce end"
		"pierce end":
			var devil := game.players[DEVIL]
			if devil.cast <= 0 and cues.has(Game.SKILL_RESULT) and pierced.size() == 2:
				if cues[Game.SKILL_RESULT] != 2 or devil.cast_hits != 2 or f.hp != 0 or game.players[HOST_SKIN].hp <= 0:
					_fail("skill result did not report both pierced opponents")
					return
				if f.pull_left > 0 or f.impact_dir.dot(Vector3.BACK) < 0.99 or absf(f.p.z) > 0.1 or absf(game.players[HOST_SKIN].p.z) > 0.1:
					_fail("opponents were not pulled onto the lane from opposite sides")
					return
				if not game.players[HOST_SKIN].pull_vector.is_zero_approx():
					_fail("stale suction vector after the pull ended")
					return
				room.send_controls(Vector3.ZERO, Game.UP, Vector3.RIGHT, 12.25)
				phase = "restart"
		"freeze":
			if cues.has(Game.ICE_FORM) and game.players[ICE_TARGET].frozen > 0:
				if game.players[ICE_TARGET].frozen < 2.95:
					_fail("client did not receive the three-second freeze")
					return
				phase = "push ice"
		"push ice":
			if game.players[ICE_TARGET].p.x > 0.1:
				room.send_controls(Vector3.ZERO, Game.THROW_BTN, Vector3.RIGHT, 9.0)
				phase = "grab ice"
			else:
				room.send_controls(Vector3.RIGHT, 0, Vector3.RIGHT)
		"grab ice":
			var target := game.players[ICE_TARGET]
			if cues.has(Game.ICE_GRAB) and f.carrying == target.id and target.carried_by == f.id:
				if target.frozen <= 0 or target.p.y < f.p.y + 1.0 or target.ice_thrower != -1:
					_fail("ice block was not lifted above the carrier")
					return
				room.send_controls(Vector3.FORWARD, Game.UP, Vector3.FORWARD, 10.0)
				phase = "carry ice"
		"carry ice":
			var target := game.players[ICE_TARGET]
			if f.p.z < -0.5:
				if target.p.z > -0.4 or target.carried_by != f.id or f.carrying != target.id:
					_fail("ice did not follow a moving carrier")
					return
				room.send_controls(Vector3.ZERO, Game.THROW_BTN, Vector3.RIGHT, 11.0)
				phase = "throw ice"
		"throw ice":
			var target := game.players[ICE_TARGET]
			if cues.has(Game.ICE_THROW) and target.ice_flight > 0:
				if target.v.x <= 0 or target.ice_thrower != f.id or target.carried_by != -1 or f.carrying != -1:
					_fail("ice flight retained a carrier or used the wrong aim")
					return
				room.send_controls(Vector3.ZERO, Game.UP, Vector3.RIGHT, 12.0)
				phase = "ice broken"
		"ice broken":
			var target := game.players[ICE_TARGET]
			if cues.has(Game.ICE_BREAK) and target.frozen <= 0:
				if target.ice_flight > 0 or target.ice_thrower != -1 or target.carried_by != -1:
					_fail("ice ownership or flight timer lingered after breakage")
					return
				room.send_controls(Vector3.ZERO, Game.UP, Vector3.RIGHT, 13.0)
				phase = "restart"
		"dash":
			if f.cooldown > 0 and f.v.x > 0 and cues.has(Game.RUSH):
				room.send_controls(Vector3.RIGHT, Game.DOWN | Game.UP, Vector3.RIGHT)
				phase = "lunge"
		"lunge":
			if f.lunge > 0 and cues.has(Game.LUNGE):
				room.close()
				game.active = false
				rejoin_at = Time.get_ticks_msec() + 280
				phase = "reconnect"
		"reconnect":
			if Time.get_ticks_msec() >= rejoin_at:
				_join()


func _check_windup(f: Game.Fighter, kind: int, frames: int) -> bool:
	return (f.fist > Game.RETURN_TIME and f.strike_kind == kind and
		roundi(f.strike_delay / DT) == frames and
		is_equal_approx(f.strike_angle, Game.angle_for(f.skin,0) if kind==0 else 0.) and
		(kind==0 or (f.strike_lock==-1 and f.strike_offset.normalized().dot(f.facing)>.999)) and
		is_equal_approx(f.strike_reach, Game.reach_for(f.skin, kind)))

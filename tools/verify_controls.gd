extends SceneTree
## godot --headless --path . --script res://tools/verify_controls.gd
const Game = preload("res://scripts/sim/match.gd")
const Codec = preload("res://scripts/net/snapshot_codec.gd")
const Catalog = preload("res://scripts/sim/augments/catalog.gd")
const Controls = Game.Controls
const Kind = Controls.Kind
const Result = Controls.Result
const DT := 1.0 / 60.0
var checks := 0
var failures := 0


func _initialize() -> void:
	# Fail closed if a script error prevents the suite from finishing.
	quit(2)
	_test_windup()
	_test_impact()
	_test_clocks()
	_test_ice()
	_test_counter()
	_test_entry()
	_test_existing_exceptions()
	print("Controls: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		printerr("FAIL ", label)
		failures += 1


func duel(skin: int = 0) -> Game:
	var game := Game.new()
	game.player_count = 2
	game.reset(0)
	game.countdown = 0.0
	game.set_skin(1, skin)
	for f in game.players:
		f.human = true
		f.p = Vector3.RIGHT * 2.0 * f.id
		f.aim = Vector3.LEFT if f.id else Vector3.RIGHT
		f.facing = f.aim
	for d in game.drops:
		d.delay = 99.0
	return game


func _test_windup() -> void:
	for skin in Game.hero_count():
		var game := duel(skin)
		var f := game.players[1]
		if skin == Game.HeroRegistry.Id.DEVIL:
			f.stealth = 2.0
		game.control(1, Vector3.ZERO, Game.SKILL, f.aim)
		game.tick(DT)
		check(f.cast_pending and Game.armored(f) == (skin != Game.HeroRegistry.Id.RAGE), "windup %d" % skin)
		if skin == Game.HeroRegistry.Id.ICE:
			for i in 21:
				game.tick(DT)
			check(Game.armored(f), "ice frame 22")
			game.tick(DT)
			check(not Game.armored(f) and f.cast_pending, "ice frame 23")


func _test_impact() -> void:
	var game := duel()
	var a := game.players[0]
	var f := game.players[1]
	game.control(1, Vector3.ZERO, Game.SKILL, f.aim)
	game.tick(DT)
	a.bolt = 1.0
	game.combat.apply_hit(a, f, Vector3.RIGHT, 15, 6.2)
	game.combat.electrify(a, f, true)
	check(f.hp == 15 and f.hitstop > 0.0 and f.cast_pending and f.stun == 0.0 and f.v.is_zero_approx(), "armor preserves damage and hitstop")
	check(f.paralysis == 0.0 and a.bolt == 1.0, "blocked lightning keeps charge")
	game.combat.apply_hit(f, f, Vector3.RIGHT, 10, 8.0)
	check(f.hp == 25 and f.stun > 0.0 and not f.cast_pending and f.skill_cd == 0.0, "self blast bypasses armor and hitstop")
	game = duel()
	f = game.players[1]
	f.stats.cc_duration_scale = 0.7
	game.combat.throw_enemy(game.players[0])
	check(f.hp == 14 and is_equal_approx(f.stun, 0.32 * 0.7), "throw sets scaled minimum stun")


func _test_clocks() -> void:
	var game := duel()
	var f := game.players[1]
	var crate: AABB = Game.Cover.Forts.BLOCKS[0]
	f.p = Vector3(crate.get_center().x, 0.0, crate.position.z - Game.Cover.BODY_RADIUS - 0.05)
	f.v = Vector3.BACK * 12.0
	f.wall_armed = true
	f.stun = 0.15
	game.tick(DT)
	check(f.wall_stun == 1.0 and not f.wall_armed, "one wall stun at contact")
	var a := game.players[0]
	a.bolt = 1.0
	game.combat.apply_hit(a, f, Vector3.FORWARD, 1, 2.0)
	game.combat.electrify(a, f, true)
	check(f.hitstop > 0.0 and f.stun > 0.0 and f.paralysis == 0.5 and a.bolt == 0.0, "lightning on same hit")
	var guest := duel()
	var snapshot := Codec.pack_snapshot(game, 0)
	check(Codec.apply_snapshot(guest, snapshot, 0, 0).ok, "decode active controls")
	var copy := guest.players[1]
	check(Game.hard_controlled(copy) and copy.paralysis == f.paralysis and copy.wall_stun == f.wall_stun, "guest sees concurrent clocks")
	for i in 30:
		game.tick(DT)
	check(f.paralysis == 0.0 and is_equal_approx(f.wall_stun, 0.5) and Game.hard_controlled(f), "clocks advance through hitstop")
	for i in 30:
		game.tick(DT)
	check(f.wall_stun == 0.0 and not Game.hard_controlled(f), "last control expires")


func _test_ice() -> void:
	var game := duel()
	var a := game.players[0]
	var f := game.players[1]
	f.frozen = 1.0
	game.combat.apply_hit(a, f, Vector3.RIGHT, 1, 6.2)
	check(f.ice_cracked and f.frozen > 0.0 and f.stun == 0.0, "first hit cracks ice")
	for i in 3:
		game.tick(DT)
	game.combat.apply_hit(a, f, Vector3.RIGHT, 1, 6.2)
	check(f.frozen == 0.0 and not f.ice_cracked and f.stun > 0.0, "second hit breaks ice")
	game = duel()
	f = game.players[1]
	f.stats.cc_duration_scale = 0.7
	f.frozen = 0.5
	f.ice_cracked = true
	a = game.players[0]
	check(game.combat.handle_ice(a) and f.frozen == 1.5 and f.ice_cracked, "lifting preserves cracks and sets a fixed floor")
	f.frozen = 0.4
	check(game.combat.handle_ice(a) and f.frozen == 1.0 and f.ice_cracked, "throwing preserves cracks and sets a fixed floor")
	f.ice_flight = DT
	game.combat.check_flight(f, f.p, DT)
	check(f.frozen == 0.0 and f.stun == 0.12, "ice landing recovery has fixed length")


func _test_counter() -> void:
	var game := duel(Game.HeroRegistry.Id.RAGE)
	var f := game.players[1]
	f.frozen = 0.5
	game.control(1, Vector3.ZERO, Game.SKILL)
	check(not f.cast_pending and f.frozen == 0.5, "freeze blocks counter")
	f.frozen = 0.0
	f.stun = 0.4
	f.paralysis = 0.5
	f.pull_left = 0.1
	f.wall_stun = 0.5
	f.hitstop = 0.05
	f.slowed = 1.0
	game.control(1, Vector3.ZERO, Game.SKILL)
	check(f.cast_pending and not Game.hard_controlled(f) and f.hitstop == 0.05 and f.slowed == 1.0, "counter keeps slow and hitstop")


func _test_entry() -> void:
	var f := Game.Fighter.new()
	f.stats.cc_duration_scale = 0.7
	check(Controls.apply(f, Kind.SLOW, 1.0) == Result.APPLIED and f.slowed == 0.7, "slow scaled once")
	check(not Game.hard_controlled(f), "slow permits actions")
	Controls.apply(f, Kind.SLOW, 0.5)
	check(f.slowed == 0.7, "shorter slow cannot shorten existing effect")
	f.cast_pending = true
	f.jump_buffer = 0.2
	for effect in Kind.values():
		check(Controls.apply(f, effect, 0.2) == Result.IMMUNE, "armor rejects incoming %d" % effect)
	check(f.jump_buffer == 0.2 and f.slowed == 0.7 and Controls.active_mask(f) == Kind.SLOW, "immune target keeps input and existing slow")
	f.cast_pending = false
	check(Controls.apply(f, Kind.PARALYSIS, 1.0) == Result.APPLIED and f.jump_buffer == 0.0 and f.paralysis == 0.7, "paralysis clears input")
	check(Controls.active_mask(f) == (Kind.PARALYSIS | Kind.SLOW), "parallel effects keep independent flags")
	for duration in [0.0, -1.0, NAN, INF]:
		check(Controls.apply(f, Kind.WALL_STUN, duration) == Result.REJECTED and f.wall_stun == 0.0, "reject invalid duration")
	f.frozen = 3.0
	f.ice_cracked = true
	Controls.apply(f, Kind.FREEZE, 2.0)
	check(f.frozen == 1.4 and not f.ice_cracked, "new freeze replaces the old clock")
	f.stun = 0.6
	Controls.apply(f, Kind.PULL, Game.DEVIL_RUN)
	check(f.pull_left == Game.DEVIL_RUN and f.stun == 0.6, "pull is fixed and cannot shorten hit stun")
	f.stun = 0.0
	Controls.apply(f, Kind.PULL, Game.DEVIL_RUN)
	check(f.stun == Game.DEVIL_RUN, "pull provides a matching hit stun floor")
	f = Game.Fighter.new()
	f.dive_recovery = 0.3
	f.hitstop = 0.1
	check(Controls.active_mask(f) == 0 and Game.hard_controlled(f), "own recovery locks actions outside enemy controls")
	f.dive_recovery = 0.0
	check(not Game.hard_controlled(f), "hitstop remains separate")
	f.dead = 1.0
	check(Controls.apply(f, Kind.HIT_STUN, 1.0) == Result.REJECTED and f.stun == 0.0, "no control on KO")
	f.dead = 0.0
	f.active = false
	check(Controls.apply(f, Kind.SLOW, 1.0) == Result.REJECTED and f.slowed == 0.0, "inactive seat")
	f.active = true
	f.cast_pending = true
	var combined = Kind.HIT_STUN | Kind.PARALYSIS
	check(Controls.apply(f, combined, 1.0) == Result.REJECTED, "category masks are not individual effects")
	check(Controls.apply(f, Kind.PARALYSIS, 1.0, Controls.Origin.CONFIRMED_HIT) == Result.REJECTED, "hit confirmation cannot bypass lightning immunity")
	check(Controls.apply(f, Kind.SLOW, 1.0, Controls.Origin.MOTION_FLOOR) == Result.REJECTED, "motion minimum excludes slow")
	f.cast_pending = false
	f.stats.cc_duration_scale = 0.7
	f.ice_cracked = true
	f.frozen = 1.7
	f.jump_buffer = 0.1
	Controls.apply(f, Kind.FREEZE, 1.5, Controls.Origin.MOTION_FLOOR)
	check(f.ice_cracked and f.frozen == 1.7 and f.jump_buffer == 0.1, "motion minimum never restarts a freeze")


# Characterization only. Revisit these expectations when migrating the original
# hero/augment callers, without baking their exceptions into the generic rules.
func _test_existing_exceptions() -> void:
	Catalog.ensure_registered()
	var game := duel()
	var a := game.players[0]
	var f := game.players[1]
	game.set_skin(0, Game.HeroRegistry.Id.TOXIC)
	a.augments.add(Catalog.Id.STATIC_GLOVES)
	a.augments.stacks[0] = 3
	game.control(0, Vector3.ZERO, Game.SKILL, a.aim)
	game.control(1, Vector3.ZERO, Game.SKILL, f.aim)
	for i in 14:
		game.tick(DT)
		if f.hp > 0:
			break
	check(Game.armored(f) and f.paralysis == 0.45 and a.augments.stacks[0] == 0, "existing poison and gloves interaction")
	game = duel()
	a = game.players[0]
	f = game.players[1]
	game.set_skin(0, Game.HeroRegistry.Id.DEVIL)
	f.augments.add(Catalog.Id.MINI_IMP)
	f.recompute_stats()
	a.stealth = 2.0
	game.control(0, Vector3.ZERO, Game.SKILL, a.aim)
	for i in 20:
		game.tick(DT)
		if f.pull_left > 0.0:
			break
	check(f.stats.cc_duration_scale == 0.7 and f.pull_left == Game.DEVIL_RUN and f.stun == Game.DEVIL_RUN, "existing mini-imp pull duration")

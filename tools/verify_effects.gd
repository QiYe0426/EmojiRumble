extends SceneTree
## godot --headless --path . --script res://tools/verify_effects.gd
const Game = preload("res://scripts/sim/match.gd")
const Codec = preload("res://scripts/net/snapshot_codec.gd")
const Effects = Game.Effects
const Catalog = Effects.Catalog
const Id = Effects.Id
const Tag = Effects.Tag
const Hero = Game.HeroRegistry.Id
const DT := 1.0 / 60.0
var events: Array = []
var checks := 0
var failures := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		printerr("FAIL ", label)
		failures += 1


func _initialize() -> void:
	quit(2)
	_test_catalog()
	_test_state()
	_test_hits()
	_test_windows()
	_test_heroes()
	_test_ice()
	_test_items_and_areas()
	print("Effects: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _capture(id: int, source: StringName, actor: int, target: int) -> void:
	events.append([id, source, actor, target])


func duel(skin: int = Hero.LAUGH) -> Game:
	var game := Game.new()
	game.player_count = 2
	game.reset(0)
	game.countdown = 0.0
	game.set_skin(0, skin)
	for f in game.players:
		f.human = true
		f.p = Vector3.RIGHT * 2.0 * f.id
		f.aim = Vector3.LEFT if f.id else Vector3.RIGHT
		f.facing = f.aim
	for d in game.drops:
		d.delay = 99.0
	events.clear()
	game.effects.applied.connect(_capture)
	return game


func _test_catalog() -> void:
	var forms := Tag.STATE | Tag.EVENT | Tag.ACTION | Tag.AREA | Tag.MODIFIER
	check(Id.size() == Catalog.TAGS.size(), "catalog covers exactly the registered IDs")
	for id in Id.values():
		var form := Catalog.tags(id) & forms
		check(form > 0 and (form & (form - 1)) == 0, "one form for %s" % Id.find_key(id))
	var rules = Game.Controls.Rules
	check(Catalog.find_all(Tag.CONTROL).size() == rules.Kind.size(), "only the six timed controls")
	for kind in rules.Kind.values():
		var id: int = Catalog.CONTROL_IDS[kind]
		check(Catalog.has(id, Tag.STATE | Tag.CONTROL | Tag.NEGATIVE), "control %d" % kind)
		check(Catalog.has(id, Tag.HARD) == bool(kind & rules.HARD) and Catalog.has(id, Tag.SOFT) == bool(kind & rules.SOFT), "control group %d" % kind)
	check(Catalog.has(Id.ATTRACT, Tag.FORCED_MOVE | Tag.EVENT) and not Catalog.has(Id.ATTRACT, Tag.CONTROL), "instant pull")
	check(Catalog.find_all(Tag.FORCED_MOVE | Tag.CONTROL) == [Id.PULL], "only sustained pull is a timed control")
	check(not Catalog.has(Id.BLEEDING, Tag.PERIODIC) and not Catalog.has(Id.POISONED, Tag.DAMAGE), "no extra damage clocks")
	check(not Catalog.has(Id.THORNS, Tag.PROTECTION) and Catalog.has(Id.ARMOR, Tag.CONTROL_PROTECTION), "protection types")
	for hero in Game.HeroRegistry.all():
		var ids := hero.effect_ids
		check(not ids.is_empty() and hero.tags == Catalog.tag_names_for(ids), "native skill metadata for " + hero.code)
		check(ids.has(Id.ARMOR) == hero.armored_on_windup, "possible armor for " + hero.code)
		check(not ids.has(Id.PARALYSIS), "lightning stays separate from " + hero.code)
		for id in ids:
			check(Catalog.tags(id) != 0 and ids.count(id) == 1, "known unique effect on " + hero.code)
	for item in [Game.BOMB, Game.BOLT, Game.HEART, Game.HAMMER]:
		var ids: Array = Catalog.BY_ITEM[item]
		check(not ids.is_empty(), "item metadata %d" % item)
		for id in ids:
			check(Catalog.tags(id) != 0 and ids.count(id) == 1, "known unique item effect %d" % item)
	check(Catalog.BY_ITEM[Game.HAMMER].has(Id.ATTACK_ANGLE), "hammer uses a dedicated attack angle")
	check(Catalog.has(Id.ICE_CARRY, Tag.SELF_LOCK | Tag.MOVEMENT) and not Catalog.has(Id.ICE_CARRY, Tag.CONTROL), "carrying ice changes own movement")
	check(Catalog.has(Id.CHARGING, Tag.SELF_LOCK | Tag.MOVEMENT) and not Catalog.has(Id.CHARGING, Tag.CONTROL), "charging changes own movement")
	check(Catalog.find_all(Tag.MODIFIER | Tag.COOLDOWN).size() == 3, "modifier flags above bit 31")
	for source in Catalog.BY_ACTION:
		var ids: Array = Catalog.BY_ACTION[source]
		for id in ids:
			check(Catalog.tags(id) != 0 and ids.count(id) == 1, "known unique effect for " + source)
	check(Catalog.BY_ACTION[&"throw"].has(Id.GRAB_THROW) and not Catalog.BY_ACTION[&"ice_throw"].has(Id.GRAB_THROW), "throw variants")
	check(Catalog.BY_ACTION[&"dash"].has(Id.DASH_PROTECTION) and not Catalog.BY_ACTION[&"dash"].has(Id.BOMB_SPAWN), "dash excludes augment effects")


func _test_state() -> void:
	var game := duel()
	var f := game.players[0]
	f.bleeding = 1.0
	check(Effects.has_active(f, Tag.NEGATIVE | Tag.VULNERABLE | Tag.MARK), "bleeding is a vulnerability")
	check(not Effects.has_active(f, Tag.CONTROL), "bleeding alone does not control")
	f.slowed = 1.0
	check(Effects.has_active(f, Tag.CONTROL | Tag.SOFT), "slowed")
	check(not Effects.has_active(f, Tag.CONTROL | Tag.MARK), "tag conjunction must match one effect")
	f.paralysis = 0.5
	var original := Codec.pack_snapshot(game, 0)
	var active := Effects.active_ids(f)
	check(active.has(Id.SLOW) and active.has(Id.PARALYSIS) and active.has(Id.BLEEDING), "independent clocks")
	check(Codec.pack_snapshot(game, 0) == original and events.is_empty(), "queries have no side effects")
	var guest := duel()
	check(Codec.apply_snapshot(guest, original, 0, 0).ok and Effects.active_ids(guest.players[0]) == active, "snapshot guest derives statuses")
	for i in 61:
		game.tick(DT)
	check(not Effects.has_active(f, Tag.CONTROL) and not Effects.has_active(f, Tag.MARK), "effects expire from original clocks")
	f.dive_recovery = 0.2
	f.hitstop = 0.1
	f.v = Vector3.RIGHT * 45.0
	check(Effects.has_active(f, Tag.SELF_LOCK) and not Effects.has_active(f, Tag.CONTROL), "recovery, speed and hitstop are not controls")
	f.combo = 2
	f.combo_left = 0.4
	f.dash_followup = 0.05
	check(Effects.has_active(f, Tag.ATTACK | Tag.RESOURCE) and Effects.has_active(f, Tag.ATTACK | Tag.TRIGGER), "combo and follow-up windows")
	check(not Effects.has_active(f, Tag.HIT_PROTECTION), "follow-up does not extend dash protection")
	f.dead = 0.5
	check(Effects.active_ids(f).is_empty(), "no stale effects while knocked out")
	f.dead = 0.0
	f.active = false
	check(Effects.active_ids(f).is_empty(), "no stale effects on unused seats")


func _test_hits() -> void:
	var game := duel()
	var a := game.players[0]
	var b := game.players[1]
	b.shield = 1.0
	game.combat.apply_hit(a, b, Vector3.RIGHT, 15, 6.2)
	check(events.is_empty() and Effects.has_active(b, Tag.HIT_PROTECTION), "protected from hit")
	b.shield = 0.0
	b.cast_pending = true
	a.bolt = 1.0
	game.combat.apply_hit(a, b, Vector3.RIGHT, 15, 6.2)
	game.combat.electrify(a, b, true)
	check(events.has([Id.DAMAGE, &"punch", 0, 1]) and Effects.has_active(b, Tag.CONTROL_PROTECTION), "damage through armor")
	check(not events.has([Id.HIT_STUN, &"punch", 0, 1]) and not events.has([Id.PARALYSIS, &"bolt", 0, 1]), "armor blocks both controls")
	b.cast_pending = false
	b.hitstop = 0.0
	game.combat.apply_hit(a, b, Vector3.RIGHT, 15, 6.2)
	game.combat.electrify(a, b, true)
	for id in [Id.HIT_STUN, Id.KNOCKBACK, Id.LAUNCH]:
		check(events.count([id, &"punch", 0, 1]) == 1, "confirmed punch %s" % Id.find_key(id))
	check(events.has([Id.PARALYSIS, &"bolt", 0, 1]), "lightning has its own source")
	game = duel()
	game.combat.throw_enemy(game.players[0])
	check(events.has([Id.GRAB_THROW, &"throw", 0, 1]), "ordinary grab")


func _test_windows() -> void:
	for skin in Game.hero_count():
		var game := duel(skin)
		var a := game.players[0]
		if skin == Hero.DEVIL:
			a.stealth = 1.0
		game.control(0, Vector3.ZERO, Game.SKILL, a.aim)
		for i in 32:
			game.tick(DT)
			var ids := Effects.active_ids(a)
			check(ids.has(Id.ARMOR) == Game.armored(a), "armor matches hero %d frame %d" % [skin, i])
			check(not a.cast_pending or ids.has(Id.WINDUP), "windup %d frame %d" % [skin, i])
	var game := duel()
	var a := game.players[0]
	a.dash = 0.025
	check(Effects.active_ids(a).has(Id.DASH) and not Effects.has_active(a, Tag.HIT_PROTECTION), "dash tail")
	a.dash = 0.026
	check(Effects.active_ids(a).has(Id.DASH_PROTECTION), "dash protection")
	game = duel(Hero.RAGE)
	a = game.players[0]
	a.stun = 0.3
	a.slowed = 1.0
	game.control(0, Vector3.ZERO, Game.SKILL, a.aim)
	check(events.has([Id.COUNTER_CLEANSE, &"rage", 0, 0]) and Effects.active_ids(a).has(Id.SLOW), "counter keeps slow")
	game = duel(Hero.RAGE)
	a = game.players[0]
	a.hitstop = 0.05
	game.control(0, Vector3.ZERO, Game.SKILL, a.aim)
	check(a.cast_pending and not events.has([Id.COUNTER_CLEANSE, &"rage", 0, 0]), "hitstop-only counter has no control to cleanse")
	check(events.has([Id.COUNTER_CAST, &"rage", 0, 0]), "hitstop still allows a counter")


func _test_heroes() -> void:
	var game := duel(Hero.RAGE)
	var a := game.players[0]
	var b := game.players[1]
	b.cast_pending = true
	a.hero().on_cast_release(game, a, 0.0, null)
	check(events.has([Id.BLEEDING, &"rage", 0, 1]) and events.has([Id.HUNT, &"rage", 0, 0]), "rage mark and hunt")
	check(b.bleeding > 0.0 and not Effects.has_active(b, Tag.CONTROL), "armor allows bleeding")
	b.hitstop = 0.0
	game.combat.apply_hit(a, b, Vector3.RIGHT, 50, 6.2)
	check(b.dead > 0.0 and events.has([Id.EXECUTE, &"rage", 0, 1]), "hunt execution")
	game = duel(Hero.CHARM)
	a = game.players[0]
	a.hp = 30
	a.hero().on_cast_release(game, a, 0.0, null)
	check(events.has([Id.HEAL, &"charm", 0, 0]) and events.has([Id.ATTRACT, &"charm", 0, 1]), "heart heal and attraction")
	check(not events.has([Id.KNOCKBACK, &"charm", 0, 1]) and not events.has([Id.PULL, &"charm", 0, 1]), "instant attraction only")
	game = duel(Hero.DEVIL)
	a = game.players[0]
	a.stealth = 1.0
	game.control(0, Vector3.ZERO, Game.SKILL, a.aim)
	for i in 36:
		game.tick(DT)
	check(events.count([Id.PULL, &"devil", 0, 1]) == 1, "sustained pull once")
	check(events.count([Id.HIT_STUN, &"devil", 0, 1]) == 1, "rift stun once")
	game = duel()
	a = game.players[0]
	b = game.players[1]
	a.hero().on_cast_release(game, a, 0.0, null)
	check(events.has([Id.WALL_ARMED, &"laugh", 0, 1]) and not Effects.active_ids(b).has(Id.WALL_STUN), "pending wall trigger")
	var crate: AABB = Game.Cover.Forts.BLOCKS[0]
	b.p = Vector3(crate.get_center().x, 0.0, crate.position.z - Game.Cover.BODY_RADIUS - 0.05)
	b.v = Vector3.BACK * 12.0
	b.hitstop = 0.0
	game.tick(DT)
	check(events.has([Id.WALL_STUN, &"wall", 0, 1]) and not Effects.active_ids(b).has(Id.WALL_ARMED), "wall contact triggers stun")


func _test_ice() -> void:
	var game := duel(Hero.ICE)
	var a := game.players[0]
	var b := game.players[1]
	a.hero().charge_step(game, a, DT)
	check(events.has([Id.SLOW, &"ice", 0, 1]) and not Effects.has_active(b, Tag.HARD), "ice tap")
	game = duel(Hero.ICE)
	a = game.players[0]
	b = game.players[1]
	a.hero().on_cast_release(game, a, 1.0, null)
	check(events.has([Id.FREEZE, &"ice", 0, 1]) and Effects.active_ids(b).has(Id.FREEZE), "charged freeze")
	check(not events.has([Id.LAUNCH, &"ice", 0, 1]), "freeze suppresses generic launch")
	game = duel()
	a = game.players[0]
	b = game.players[1]
	b.frozen = 1.0
	game.combat.handle_ice(a)
	check(Effects.active_ids(b).has(Id.ICE_CARRIED) and Effects.active_ids(a).has(Id.ICE_CARRY), "carrier and carried player differ")
	game.combat.handle_ice(a)
	check(events.has([Id.ICE_THROW, &"ice_throw", 0, 1]) and Effects.active_ids(b).has(Id.ICE_FLIGHT), "throw ice")
	b.ice_flight = DT
	game.combat.check_flight(b, b.p, DT)
	check(events.has([Id.ICE_BREAK, &"ice_throw", 0, 1]) and events.has([Id.HIT_STUN, &"ice_throw", 0, 1]), "break and stun on landing")


func _test_items_and_areas() -> void:
	var game := duel(Hero.TOXIC)
	var a := game.players[0]
	game._use_item(a, Game.HEART)
	check(events.is_empty(), "no healing without damage")
	a.hp = 35
	game._use_item(a, Game.HEART)
	check(events.has([Id.HEAL, &"heart", 0, 0]), "red heart heal")
	game._use_item(a, Game.BOLT)
	check(Effects.active_ids(a).has(Id.BOLT) and events.has([Id.BOLT, &"bolt", 0, 0]), "lightning pickup")
	a.hero().on_cast_release(game, a, 0.0, null)
	game._tick_zones(DT)
	check(events.has([Id.POISON_DAMAGE, &"toxic", 0, 1]) and events.has([Id.PARALYSIS, &"bolt", 0, 1]), "charged poison")
	var b := game.players[1]
	b.vortex_left = 1.0
	b.vortex_center = b.p
	var areas := Effects.areas(game)
	check(areas.size() == 2 and areas[0].id == Id.POISON_CLOUD and areas[1].id == Id.VORTEX, "separate arena areas")
	check(not Effects.has_active(b, Tag.AREA) and not Effects.has_active(b, Tag.DAMAGE), "area does not become a personal DoT")
	game.spawn_dash_bomb(a)
	check(events.has([Id.BOMB_SPAWN, &"demolitionist", 0, -1]), "dash bomb source")
	game._use_item(a, Game.HAMMER)
	check(events.has([Id.HAMMER, &"hammer", 0, 0]) and Effects.active_ids(a).has(Id.HAMMER), "hammer pickup")
	a.held = Game.BOMB
	check(Effects.active_ids(a).has(Id.HELD_BOMB), "held bomb")
	game._use_item(a)
	game._explode(a, a.p + Vector3.UP)
	check(events.has([Id.BOMB_THROW, &"bomb", 0, -1]) and events.has([Id.BOMB_EXPLOSION, &"bomb", 0, -1]), "throw and explosion")
	check(events.has([Id.DAMAGE, &"bomb", 0, 0]) and events.has([Id.HIT_STUN, &"bomb", 0, 0]), "self blast")

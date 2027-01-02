extends SceneTree
## godot --headless --path . --script res://tools/verify_augment_effects.gd
const Catalog = preload("res://scripts/sim/augments/catalog.gd")
const Registry = preload("res://scripts/sim/augments/augment_registry.gd")
const AugmentDef = preload("res://scripts/sim/augments/augment_def.gd")
const AugmentEffects = preload("res://scripts/sim/augments/augment_effects.gd")
const Effects = AugmentEffects.Effects
const Id = Effects.Id
const Game = preload("res://scripts/sim/match.gd")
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
	Catalog.ensure_registered()
	_test_cards()
	_test_control_sources()
	_test_healing()
	_test_thorns_and_hammer()
	print("Augment effects: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _test_cards() -> void:
	check(Registry.count() == Catalog.Id.size(), "all built-in cards registered")
	check(Registry.count() == AugmentEffects.BY_CODE.size(), "one entry per card")
	for card in Registry.all():
		check(not card.effect_ids.is_empty() and not card.tags.is_empty(), "effect metadata for " + card.code)
		check(card.tags == Effects.tag_names_for(card.effect_ids), "derived tags for " + card.code)
		for effect_id in card.effect_ids:
			check(effect_id in Id.values() and card.effect_ids.count(effect_id) == 1, "unique known effect on " + card.code)
	check(Registry.get_def(Catalog.Id.WING_CHUN).effect_ids.has(Id.SLOW), "wing chun can slow")
	check(not Registry.get_def(Catalog.Id.JUGGERNAUT).effect_ids.has(Id.SLOW), "move speed cost is not a slow")
	check(Registry.get_def(Catalog.Id.MINI_IMP).effect_ids.has(Id.CONTROL_DURATION), "mini imp scales control duration")
	var custom := AugmentDef.new()
	custom.tags = PackedStringArray(["custom-tag"])
	custom.code = "custom"
	check(custom.effect_ids.is_empty() and custom.tags == PackedStringArray(["custom-tag"]), "custom card defaults")


func _capture(effect_id: int, source: StringName, actor_id: int, target_id: int) -> void:
	events.append([effect_id, source, actor_id, target_id])


func _duel() -> Game:
	var game := Game.new()
	game.player_count = 2
	game.reset(0)
	game.countdown = 0.0
	game.players[0].p = Vector3.ZERO
	game.players[1].p = Vector3.RIGHT * 2.0
	events.clear()
	game.effects.applied.connect(_capture)
	return game


func _test_control_sources() -> void:
	var game := _duel()
	var a := game.players[0]
	var b := game.players[1]
	a.augments.add(Catalog.Id.WING_CHUN)
	a.augments.add(Catalog.Id.STATIC_GLOVES)
	a.recompute_stats()
	check(events.is_empty() and b.slowed == 0.0, "owning cards does not trigger effects")
	a.combo = 3
	game.combat.apply_hit(a, b, Vector3.RIGHT, 10, 6.2)
	check(b.slowed == 1.2 and events.has([Id.SLOW, &"wing_chun", 0, 1]), "finisher slows the victim")
	check(a.augments.stacks[1] == 1 and events.has([Id.STATIC_CHARGE, &"static_gloves", 0, 0]), "gloves charge on the owner")
	events.clear()
	a.augments.stacks[1] = 3
	b.cast_pending = true
	b.hitstop = 0.0
	game.combat.apply_hit(a, b, Vector3.RIGHT, 10, 6.2)
	check(a.augments.stacks[1] == 3 and not events.has([Id.PARALYSIS, &"static_gloves", 0, 1]), "armor retains charged gloves")
	check(not events.has([Id.SLOW, &"wing_chun", 0, 1]), "blocked slow has no event")
	game.combat.apply_poison_damage(a, b, 7)
	check(b.paralysis == 0.45 and a.augments.stacks[1] == 0 and events.has([Id.PARALYSIS, &"static_gloves", 0, 1]), "poison retains existing glove behavior")


func _test_healing() -> void:
	var game := _duel()
	var a := game.players[0]
	var b := game.players[1]
	a.augments.add(Catalog.Id.LIFE_DRAIN)
	a.augments.add(Catalog.Id.REAPER)
	a.hp = 50
	game.combat.apply_hit(a, b, Vector3.RIGHT, 20, 6.2)
	check(a.hp == 43 and events.has([Id.HEAL, &"life_drain", 0, 0]), "life drain heals the attacker")
	game.combat.fire_ko_hooks(a, b)
	check(a.hp == 8 and events.has([Id.HEAL, &"reaper", 0, 0]), "reaper heals the killer")
	events.clear()
	a.hp = 0
	game.combat.fire_ko_hooks(a, b)
	game.combat.apply_poison_damage(a, b, 7)
	check(not events.has([Id.HEAL, &"life_drain", 0, 0]) and not events.has([Id.HEAL, &"reaper", 0, 0]), "no healing at zero damage taken")


func _test_thorns_and_hammer() -> void:
	var game := _duel()
	var a := game.players[0]
	var b := game.players[1]
	b.augments.add(Catalog.Id.THORNS_SHIELD)
	b.augments.add(Catalog.Id.HAMMER_TIME)
	game.combat.apply_hit(a, b, Vector3.RIGHT, 20, 6.2)
	check(b.hp == 20 and a.hp == 15 and events.count([Id.THORNS, &"thorns_shield", 1, 1]) == 1, "thorns reacts once without absorbing damage")
	check(events.count([Id.REFLECT_DAMAGE, &"thorns_shield", 1, 0]) == 1, "actual reflected damage")
	events.clear()
	game.combat.apply_poison_damage(a, b, 7)
	check(not events.has([Id.THORNS, &"thorns_shield", 1, 1]), "thorns on cooldown")
	b.hammer = 8.0
	game.combat.tick_hooks(b, 1.0 / 60.0)
	check(b.hammer == 8.0 and not events.has([Id.HAMMER, &"hammer_time", 1, 1]), "longer hammer stays active")
	b.augments.timers[1] = 0.0
	b.hammer = 1.0
	game.combat.tick_hooks(b, 1.0 / 60.0)
	check(b.hammer == 5.0 and events.has([Id.HAMMER, &"hammer_time", 1, 1]), "automatic hammer extends shorter timer")

extends RefCounted
## Per-fighter augment loadout and deterministic Hextech draft/reroll engine.

const AugmentDef = preload("res://scripts/sim/augments/augment_def.gd")
const Registry = preload("res://scripts/sim/augments/augment_registry.gd")


class Loadout:
	var picked := PackedInt32Array()
	var offer := PackedInt32Array()
	var rerolls_left: int = 0
	var confirmed: bool = false
	# Lightweight per-card runtime state (cooldowns / stacks), indexed parallel to picked.
	var timers := PackedFloat32Array()
	var stacks := PackedInt32Array()

	func clear() -> void:
		picked.clear()
		offer.clear()
		timers.clear()
		stacks.clear()
		rerolls_left = 0
		confirmed = false

	func has_augment(id: int) -> bool:
		return id in picked

	func add(id: int) -> bool:
		if not Registry.valid_id(id):
			return false
		picked.append(id)
		timers.append(0.0)
		stacks.append(0)
		return true

	func set_picked(ids: PackedInt32Array) -> void:
		picked = ids.duplicate()
		timers.resize(picked.size())
		timers.fill(0.0)
		stacks.resize(picked.size())
		stacks.fill(0)

	func active_defs() -> Array[AugmentDef]:
		var list: Array[AugmentDef] = []
		for id in picked:
			var def := Registry.get_def(id)
			if def != null:
				list.append(def)
		return list


static func roll_offer_for_loadout(loadout: Loadout, skin: int, tier: int, count: int, rng: RandomNumberGenerator, exclude_ids: PackedInt32Array = PackedInt32Array()) -> PackedInt32Array:
	var pool: Array[int] = []
	for def in Registry.all():
		if tier >= 0 and def.tier != tier:
			continue
		if def.id in exclude_ids:
			continue
		if def.is_eligible_loadout(loadout, skin):
			pool.append(def.id)
	# Fall back across all tiers if a specific tier runs dry.
	if pool.size() < count and tier >= 0:
		for def in Registry.all():
			if def.id in pool or def.id in exclude_ids:
				continue
			if def.is_eligible_loadout(loadout, skin):
				pool.append(def.id)
	var result := PackedInt32Array()
	while result.size() < count and not pool.is_empty():
		var idx := rng.randi_range(0, pool.size() - 1)
		result.append(pool[idx])
		pool.remove_at(idx)
	return result


static func roll_offer(fighter, tier: int, count: int, rng: RandomNumberGenerator, exclude_ids: PackedInt32Array = PackedInt32Array()) -> PackedInt32Array:
	return roll_offer_for_loadout(fighter.augments, fighter.skin, tier, count, rng, exclude_ids)


static func start_draft(fighters: Array, tier: int, choices: int, rerolls: int, rng: RandomNumberGenerator) -> void:
	for f in fighters:
		if not f.active:
			continue
		f.augments.rerolls_left = rerolls
		f.augments.confirmed = false
		f.augments.offer = roll_offer(f, tier, choices, rng)
		if not f.human and not f.augments.offer.is_empty():
			pick(f, f.augments.offer[rng.randi_range(0, f.augments.offer.size() - 1)])


static func reroll(fighter, tier: int, choices: int, rng: RandomNumberGenerator) -> bool:
	if fighter.augments.confirmed or fighter.augments.rerolls_left <= 0:
		return false
	var previous: PackedInt32Array = fighter.augments.offer.duplicate()
	fighter.augments.rerolls_left -= 1
	var next := roll_offer(fighter, tier, choices, rng, previous)
	if next.is_empty():
		next = roll_offer(fighter, tier, choices, rng)
	fighter.augments.offer = next
	return not next.is_empty()


static func pick(fighter, augment_id: int) -> bool:
	if fighter.augments.confirmed:
		return false
	if not (augment_id in fighter.augments.offer):
		return false
	if not fighter.augments.add(augment_id):
		return false
	fighter.augments.confirmed = true
	fighter.augments.offer.clear()
	fighter.recompute_stats()
	return true


static func auto_pick_remaining(fighters: Array) -> void:
	for f in fighters:
		if f.active and not f.augments.confirmed and not f.augments.offer.is_empty():
			pick(f, f.augments.offer[0])


static func all_confirmed(fighters: Array) -> bool:
	for f in fighters:
		if f.active and f.human and not f.augments.confirmed and not f.augments.offer.is_empty():
			return false
	return true

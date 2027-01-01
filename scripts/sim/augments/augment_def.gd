extends "res://scripts/sim/augments/trait_hook.gd"
## Base definition for a Hextech augment card.
## Subclasses override compute_stats and/or combat/action/ko/tick hooks.

enum Tier {
	SILVER = 0,
	GOLD = 1,
	PRISMATIC = 2,
}

var id: int = 0
var code: String = ""
var title: String = ""
var description: String = ""
var tier: int = Tier.SILVER
var tags: PackedStringArray = PackedStringArray()
var unique: bool = true
# Empty array means available to all heroes; otherwise restricts to listed hero IDs.
var allowed_heroes: PackedInt32Array = PackedInt32Array()
# Augment IDs that cannot coexist with this augment on the same fighter.
var excludes: PackedInt32Array = PackedInt32Array()


func is_eligible_loadout(loadout, skin: int = -1) -> bool:
	if skin >= 0 and not allowed_heroes.is_empty() and not (skin in allowed_heroes):
		return false
	if loadout == null:
		return true
	if unique and loadout.has_augment(id):
		return false
	for banned in excludes:
		if loadout.has_augment(banned):
			return false
	return true


func is_eligible(fighter) -> bool:
	return is_eligible_loadout(fighter.augments, fighter.skin)

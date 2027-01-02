extends "res://scripts/sim/augments/trait_hook.gd"
## Base definition for a Hextech augment card.
## Subclasses override compute_stats and/or combat/action/ko/tick hooks.

const AugmentEffects = preload("res://scripts/sim/augments/augment_effects.gd")

enum Tier {
	SILVER = 0,
	GOLD = 1,
	PRISMATIC = 2,
}

var id: int = 0
var code: String = "":
	set(value):
		# Leave custom cards free to supply their own effects and tags.
		if AugmentEffects.BY_CODE.has(value) or AugmentEffects.BY_CODE.has(code):
			effect_ids = AugmentEffects.BY_CODE.get(value, [])
			tags = AugmentEffects.Effects.tag_names_for(effect_ids)
		code = value
var title: String = ""
var description: String = ""
var tier: int = Tier.SILVER
var effect_ids: Array = []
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

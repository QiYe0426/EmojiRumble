extends RefCounted
## Single simulation registry of all playable heroes.
## HERO_COUNT is completely decoupled from MAX_SEATS (6). Adding a new hero
## requires only adding one HeroDef script and appending it to _build().

const HeroDef = preload("res://scripts/sim/heroes/hero_def.gd")
const Laugh = preload("res://scripts/sim/heroes/laugh.gd")
const Devil = preload("res://scripts/sim/heroes/devil.gd")
const Rage = preload("res://scripts/sim/heroes/rage.gd")
const Ice = preload("res://scripts/sim/heroes/ice.gd")
const Toxic = preload("res://scripts/sim/heroes/toxic.gd")
const Charm = preload("res://scripts/sim/heroes/charm.gd")

enum Id {
	LAUGH = 0,
	DEVIL = 1,
	RAGE = 2,
	ICE = 3,
	TOXIC = 4,
	CHARM = 5,
}

static var _heroes: Array[HeroDef] = []


static func _ensure() -> void:
	if not _heroes.is_empty():
		return
	_heroes = [
		Laugh.new(),
		Devil.new(),
		Rage.new(),
		Ice.new(),
		Toxic.new(),
		Charm.new(),
	]


static func count() -> int:
	_ensure()
	return _heroes.size()


static func valid_id(hero_id: int) -> bool:
	_ensure()
	return hero_id >= 0 and hero_id < _heroes.size()


static func get_hero(hero_id: int) -> HeroDef:
	_ensure()
	if hero_id < 0 or hero_id >= _heroes.size():
		return _heroes[0]
	return _heroes[hero_id]


static func all() -> Array[HeroDef]:
	_ensure()
	return _heroes

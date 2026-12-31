extends RefCounted
## Central registry for all Hextech augments.
## Supports static built-in cards and dynamic registration for tests or expansions.

const AugmentDef = preload("res://scripts/sim/augments/augment_def.gd")

static var _by_id: Dictionary = {}
static var _ordered: Array[AugmentDef] = []


static func register(def: AugmentDef) -> void:
	if def == null or def.id <= 0:
		return
	if _by_id.has(def.id):
		var old: AugmentDef = _by_id[def.id]
		var idx := _ordered.find(old)
		if idx >= 0:
			_ordered[idx] = def
	else:
		_ordered.append(def)
	_by_id[def.id] = def


static func unregister(id: int) -> void:
	if not _by_id.has(id):
		return
	var old: AugmentDef = _by_id[id]
	_ordered.erase(old)
	_by_id.erase(id)


static func clear() -> void:
	_by_id.clear()
	_ordered.clear()


static func get_def(id: int) -> AugmentDef:
	return _by_id.get(id, null)


static func all() -> Array[AugmentDef]:
	return _ordered


static func count() -> int:
	return _ordered.size()


static func valid_id(id: int) -> bool:
	return _by_id.has(id)

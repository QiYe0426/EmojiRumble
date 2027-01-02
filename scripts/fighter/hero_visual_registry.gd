extends RefCounted
## Single client-side visual registry for all playable heroes.
## Mirrors scripts/sim/heroes/hero_registry.gd without leaking rendering assets
## into scripts/sim/ or server/authority.gd. Adding a new hero's visuals only
## requires adding one entry in _ensure().

# tools/bake_portraits.gd leaves room around the head for horns and icicles.
const PORTRAIT_SCALE := 1.25


class HeroVisual:
	var id: int = 0
	var scene: PackedScene
	var portrait: Texture2D
	var display_name: String = ""
	var color: Color = Color.WHITE
	var trail_color: Color = Color.WHITE
	var puff_hue: Color = Color.WHITE
	var sweep_title: String = ""
	var skill_sfx: String = "shock"


static var _visuals: Array[HeroVisual] = []


static func _make(
		id: int,
		scene: PackedScene,
		portrait: Texture2D,
		display_name: String,
		color_hex: String,
		trail_hex: String,
		puff_hex: String,
		sweep_title: String,
		skill_sfx: String
	) -> HeroVisual:
	var v := HeroVisual.new()
	v.id = id
	v.scene = scene
	v.portrait = portrait
	v.display_name = display_name
	v.color = Color(color_hex)
	v.trail_color = Color(trail_hex)
	v.puff_hue = Color(puff_hex)
	v.sweep_title = sweep_title
	v.skill_sfx = skill_sfx
	return v


static func _ensure() -> void:
	if not _visuals.is_empty():
		return
	_visuals = [
		_make(
			0, preload("res://assets/fighters/laugh.scn"), preload("res://assets/ui/laugh.png"),
			"大笑", "#ffcb23", "ffb532", "ffbf72",
			"震撼全场", "shock"
		),
		_make(
			1, preload("res://assets/fighters/devil.scn"), preload("res://assets/ui/devil.png"),
			"小恶魔", "#aa5bf4", "ac65ff", "c495ff",
			"魔影吞噬", "vortex"
		),
		_make(
			2, preload("res://assets/fighters/rage.scn"), preload("res://assets/ui/rage.png"),
			"暴脾气", "#ff5540", "ff4b46", "ff927b",
			"烈焰重击", "rocket"
		),
		_make(
			3, preload("res://assets/fighters/ice.scn"), preload("res://assets/ui/ice.png"),
			"冰冰", "#48c7fa", "51eaff", "74ddff",
			"冰封领域", "chill"
		),
		_make(
			4, preload("res://assets/fighters/dizzy.scn"), preload("res://assets/ui/dizzy.png"),
			"晕乎乎", "#95db39", "90e440", "b1ed64",
			"毒雾弥漫", "bubble"
		),
		_make(
			5, preload("res://assets/fighters/heart.scn"), preload("res://assets/ui/heart.png"),
			"心动", "#ff77aa", "ff67bc", "ff95ca",
			"心动引力", "charm"
		),
	]


static func get_visual(hero_id: int) -> HeroVisual:
	_ensure()
	return _visuals[posmod(hero_id, _visuals.size())]


static func model(hero_id: int) -> PackedScene:
	return get_visual(hero_id).scene


static func portrait(hero_id: int) -> Texture2D:
	return get_visual(hero_id).portrait


static func count() -> int:
	_ensure()
	return _visuals.size()


static func hero_name(hero_id: int) -> String:
	return get_visual(hero_id).display_name


static func tint(hero_id: int) -> Color:
	return get_visual(hero_id).color


static func skill_sfx(hero_id: int) -> String:
	return get_visual(hero_id).skill_sfx


static func sweep_title(hero_id: int) -> String:
	return get_visual(hero_id).sweep_title

extends Node3D
## A hand overlay on the live rig. Movement, combat and status effects still
## come from the match. No animation key can heal a player or spend a charge.

const Game = preload("res://scripts/sim/match.gd")
const Face = preload("res://scripts/fighter/fighter_view.gd")
const Hammer = preload("res://scripts/objects/hammer_view.gd")
const HEART = preload("res://assets/items/heart_use.scn")
const BOLT = preload("res://assets/items/bolt_use.scn")
const GATHER := .31
const PRESS := .68
const HEAL_END := 1.64
const CATCH := .64
const ARC_END := .42
const DROP := Vector3(1.72, .82, .48)

# Each scene contains only the item's meshes and the two palm targets.
# Meshes and animation data are shared between avatars. The small visible
# subset changes on every sample, including a seek straight into a clip.
class Layer:
	var root: Node3D
	var item: Node3D
	var player: AnimationPlayer
	var palms: Array[Node3D]
	var switches: Array[Node3D] = []

	func _init(parent: Node3D, scene: PackedScene) -> void:
		root = scene.instantiate()
		player = root.get_node("AnimationPlayer")
		item = root.get_node("Item")
		palms = [root.get_node("PalmL"), root.get_node("PalmR")]
		var clip := player.get_animation(&"Pickup")
		for i in clip.get_track_count():
			if clip.track_get_type(i) == Animation.TYPE_SCALE_3D:
				switches.append(root.get_node(clip.track_get_path(i)))
		parent.add_child(root)

	func seek(label: StringName, t: float) -> void:
		root.show()
		if player.current_animation != label:
			player.play(label)
		player.seek(t, true)
		item.position = Vector3.ZERO
		for n in switches:
			n.visible = n.scale.length_squared() > .000001

var _heart: Layer
var _bolt: Layer
var _shock: Layer
var _heart_age := INF
var _bolt_age := INF
var _release := INF
var _heart_from := Vector3.ZERO
var _bolt_from := Vector3.ZERO
var _heart_side := 0
var _bolt_side := 0
var _hands := 0
var _current_hand := 0
var _armed := false


func take(kind: int, at: Vector3) -> void:
	if kind == Game.HEART:
		_heart_age = 0.
		_heart_from = at
		_heart_side = 0
	elif kind == Game.BOLT:
		_bolt_age = 0.
		_bolt_from = at
		_bolt_side = 0
		_release = INF
		_armed = false


func reset() -> void:
	_heart_age = INF
	_bolt_age = INF
	_release = INF
	_hands = 0
	_current_hand = 0
	_armed = false
	hide()


func occupied_hand() -> int:
	return _hands


func sample(a: Face, f: Game.Fighter, dt: float) -> void:
	_hands = 0
	_current_hand = 0
	if f.dead > 0. or not f.active:
		reset()
		return
	# The pickup cue can precede the matching authoritative snapshot. On
	# re-entry after concealment just restore the current hand charge.
	if f.bolt > 0.:
		if is_inf(_bolt_age):
			_bolt_age = CATCH
			_bolt_side = 1
		_armed = true
		_release = INF
	elif _armed or (is_finite(_bolt_age) and _bolt_age >= .12):
		_bolt_age = INF
		_release = .0
		_armed = false
	var have_heart := _heart_age < HEAL_END
	var have_bolt := is_finite(_bolt_age) or _release < ARC_END
	visible = have_heart or have_bolt or f.paralysis > 0.
	if not visible:
		return
	# Never write over the hands used by a real hit test, ice hold or ledge.
	var can_pose := not Game.hard_controlled(f) and f.hitstop <= 0. and f.ledge == 0 and f.fist <= 0. \
		and f.carrying < 0 and f.carried_by < 0 and not f.diving and f.cast <= 0. \
		and not f.charge_armed and not f.charging and not f.punch_pending and f.lunge <= 0.
	var hammer := Hammer.occupied_hand(f)
	if have_bolt:
		_lightning(a, f, hammer, can_pose)
	elif _bolt:
		_bolt.root.hide()
	if have_heart:
		_squeeze(a, f, hammer, can_pose)
	elif _heart:
		_heart.root.hide()
	if f.paralysis > 0.:
		_shock_ring(a, f)
	elif _shock:
		_shock.root.hide()
	_heart_age += dt
	_bolt_age += dt
	_release += dt


func _squeeze(a: Face, f: Game.Fighter, hammer: int, can_pose: bool) -> void:
	if not _heart:
		_heart = Layer.new(self, HEART)
	if _heart_side == 0:
		_heart_side = -hammer if hammer != 0 else (-_hands if _hands != 0 else 1)
	var t := _heart_age
	if t < GATHER:
		_heart.seek(&"Pickup", t / GATHER)
	elif t < PRESS:
		_heart.seek(&"Hold", (t - GATHER) * 1.2 / (PRESS - GATHER))
	else:
		_heart.seek(&"Use", (t - PRESS) * 2.4 / (HEAL_END - PRESS))
	# Move the grasp slightly to one side, visible from the chase camera.
	# The eight tumbling pieces then curl back to the real avatar's chest.
	var gather := smoothstep(.31, .792, t / GATHER)
	var recover := smoothstep(1.02, 1.27, t)
	var offset := Vector3(1.34 * _heart_side, .62, -.72) * gather * (1. - recover)
	if t < GATHER:
		offset += (to_local(_heart_from) - DROP).limit_length(4.) * (1. - smoothstep(.05, .46, t / GATHER))
	_heart.item.position = offset
	if not can_pose or t >= 1.34:
		return
	var blend := smoothstep(.0, .08, t) * (1. - smoothstep(1.10, 1.34, t))
	for i in 2:
		var side := 2 * i - 1
		if side == hammer or side == _hands or (f.held == Game.BOMB and side != _heart_side):
			continue
		var palm := _heart.palms[i].transform
		var reach := smoothstep(.0, .313, t / GATHER) if side > 0 else smoothstep(.192, .734, t / GATHER)
		palm.origin += offset * reach
		var glove: Node3D = a.fists[i]
		glove.transform = glove.transform.interpolate_with(palm, blend)
		_hands = side if _hands == 0 else 2


func _lightning(a: Face, f: Game.Fighter, hammer: int, can_pose: bool) -> void:
	if not _bolt:
		_bolt = Layer.new(self, BOLT)
	if _bolt_side == 0:
		_bolt_side = -hammer if hammer != 0 else 1
	var side := f.hand if f.fist > 0. else _bolt_side
	if side == hammer and f.fist <= 0.:
		side = -hammer
	_current_hand = side
	var glove := a.fists[int(side > 0)]
	if _release < ARC_END:
		# Use the real strike origin, not the demo partner's fixed location.
		_bolt.seek(&"Use", .65 + _release)
		_bolt.item.position = glove.position - Vector3(2.34, 1.11, .848)
		for n in _bolt.switches:
			if String(n.name).begins_with("Arc") or String(n.name).begins_with("Charge"):
				n.hide()
		return
	if _bolt_age >= CATCH:
		_bolt.seek(&"Hold", fposmod(_bolt_age - CATCH, 1.2))
		_bolt.item.position = glove.position - _bolt.palms[1].position
		return
	var t := _bolt_age / CATCH
	_bolt.seek(&"Pickup", t)
	var palm := _bolt.palms[1].transform
	if side < 0:
		palm.origin.x *= -1.
	if can_pose:
		var blend := smoothstep(0., .24, t) * (1. - smoothstep(.81, 1., t))
		# Lift above the active side, clear of horns and an occupied other hand.
		palm.origin.x += side * .24 * smoothstep(.34, .61, t)
		glove.transform = glove.transform.interpolate_with(palm, blend)
		_hands = side
	var shift := glove.position - _bolt.palms[1].position
	var pickup := (to_local(_bolt_from) - DROP).limit_length(4.)
	_bolt.item.position = pickup.lerp(shift, smoothstep(.0, .36, t))


# A bomb throw or a simultaneous heart squeeze can move the glove after
# the base pose. Only the stored charge and its impact follow this change.
func fit_charge(a: Face) -> void:
	if _current_hand == 0 or _bolt_age < CATCH:
		return
	var target := a.fists[int(_current_hand > 0)].position
	var anchor := Vector3(2.34, 1.11, .848) if _release < ARC_END else _bolt.palms[1].position
	_bolt.item.position = target - anchor


func _shock_ring(a: Face, f: Game.Fighter) -> void:
	# The server can register multiple victims from a single charged attack.
	# Sample each stunned player's own countdown, including late snapshots.
	if not _shock:
		_shock = Layer.new(self, BOLT)
	var duration := Game.PARALYSIS_TIME * f.stats.cc_duration_scale
	var phase := 1. - clampf(f.paralysis / maxf(.001, duration), .0, 1.)
	_shock.seek(&"Use", .65 + .5 * phase)
	_shock.item.position = a.head.position - Vector3(3.262, 1.173, .457)
	for n in _shock.switches:
		n.visible = n.visible and (String(n.name).begins_with("Arc") or String(n.name).begins_with("Charge"))

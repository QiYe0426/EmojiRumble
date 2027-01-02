extends Node3D
## MapIdle clips share the same order as Match's network item IDs.
## The authored origins include the offset from the demo actor to the drop.
const BOMB_SIZE := .45
const SCENES := [
	preload("res://assets/items/bomb_idle.scn"),
	preload("res://assets/items/bolt_idle.scn"),
	preload("res://assets/items/heart_idle.scn"),
	preload("res://assets/items/hammer_idle.scn"),
]

var kind_id := -1
var _item: Node3D
var _player: AnimationPlayer
var _normal := Vector3.UP


func setup(kind: int, floor_normal: Vector3 = Vector3.UP) -> void:
	_normal = floor_normal.normalized()
	if kind != kind_id:
		if _item:
			_item.free()
		kind_id = kind
		_item = SCENES[kind].instantiate()
		_player = _item.get_node("AnimationPlayer")
		_player.autoplay = ""
		_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		add_child(_item)
		_player.play(&"MapIdle")
	# Stagger neighbouring drops without using the battle's random generator.
	var phase := fposmod(position.x * .29 + position.z * .17, _player.current_animation_length)
	_player.seek(phase, true)


func advance(dt: float) -> void:
	if _player:
		_player.advance(dt)


func face_camera(cam: Camera3D) -> void:
	# Keep the pickup ring flush with the slope while turning the front to
	# the viewer. Leave the authored bob, twist and squash inside this frame.
	var toward := (cam.global_position - global_position).slide(_normal)
	if toward.length_squared() > .0001:
		global_basis = Basis.looking_at(toward.normalized(), _normal, true)

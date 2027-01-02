extends RefCounted
## The five animated transforms are also the game's contact ellipsoids.
## Sample the scene manually so a hit stop, pause or replay can hold every
## part of a face (including a detached prop) on exactly the same frame.

const Visuals = preload("res://scripts/fighter/hero_visual_registry.gd")
const FaceActing = preload("res://scripts/fighter/face_acting.gd")
const Style = preload("res://scripts/fighter/fighter_style.gd")

var root: Node3D
var face: FaceActing
var head: MeshInstance3D
var ink: ShaderMaterial
var fists: Array[MeshInstance3D]
var shoes: Array[MeshInstance3D]
var parts: Array[MeshInstance3D]
var player: AnimationPlayer
var effects: Node3D
var ribbons: Array[Node3D] = []
var _switches: Array[Node3D] = []
var _props: Array[Node3D] = []
var clip: StringName
var time := 0.


func _init(skin: int, paints: Array[ShaderMaterial]) -> void:
	root = Visuals.model(skin).instantiate()
	player = root.get_node("AnimationPlayer")
	player.autoplay = ""
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	# Promote the unit sphere to the animated pivot. All paths below Bounce
	# stay intact and post-animation corrections also move the face and horns.
	var pivot: Node3D = root.get_node("Bounce")
	var sphere: MeshInstance3D = pivot.get_node("Sunshine")
	head = MeshInstance3D.new()
	head.mesh = sphere.mesh
	head.extra_cull_margin = 2.5
	head.transform = pivot.transform
	sphere.free()
	pivot.replace_by(head)
	head.name = "Bounce"
	pivot.free()
	fists = [root.get_node("PalmL"), root.get_node("PalmR")]
	shoes = [root.get_node("PuffL"), root.get_node("PuffR")]
	parts = [head, fists[0], fists[1], shoes[0], shoes[1]]
	ink = Style.apply(root, paints, head)
	face = FaceActing.new(head, skin, paints[3])
	# The arena renders a physical, carryable ice block of its own.
	for node in root.get_children():
		if String(node.name).begins_with("Ice"):
			node.hide()
	effects = root.get_node("Effects")
	for prop: Node3D in effects.get_children():
		# World-space ranges and impact flashes already follow the hit test.
		# Keep the authored hand props, small accents and signature gestures.
		var key := String(prop.name).rstrip("0123456789")
		if key == "StrikeRibbon":
			ribbons.append(prop)
		elif key in ["Mote", "Ruby", "AbilityFlash", "FirePet", "BigBubble", "LoveLetter",
				"SeedIce", "SnowBranch", "Smoke", "JetCollar", "Combustion", "FrostRune", "Bile"]:
			_props.append(prop)
		else:
			prop.hide()
	_switches = Style.switches(root, player.get_animation(&"Idle"), true)


func seek(label: StringName, at: float) -> void:
	if label != clip:
		clip = label
		player.play(clip)
	time = clampf(at, 0., player.current_animation_length - .00001)
	player.seek(time, true)
	face.sample(clip,time)
	effects.transform = Transform3D.IDENTITY
	for node in _switches:
		node.visible = node.scale.length_squared() > .000001
	for ribbon in ribbons:
		ribbon.hide()
	effects.visible = clip in [&"Trick", &"Signature", &"Bleed", &"Skill"]
	for prop in _props:
		prop.visible = effects.visible and prop.scale.length_squared() > .000001


func mirror() -> void:
	# Mirror only the pose. Keep lettering, emblems and normals right-handed.
	const FLIP := Basis(Vector3.LEFT, Vector3.UP, Vector3.BACK)
	for pair in [fists, shoes]:
		var left: Transform3D = pair[0].transform
		pair[0].transform = pair[1].transform
		pair[1].transform = left
	for node in parts:
		node.position.x = -node.position.x
		node.basis = FLIP * node.basis * FLIP

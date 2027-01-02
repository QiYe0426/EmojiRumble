extends SceneTree
## godot --headless --path . --script res://tools/bake_charge.gd -- <reference Godot directory>
## Retain the original pieces, contact positions and their 60 Hz keyframes.
## The live avatar supplies the face, hands and locomotion on each client.

const OUT := "res://assets/items"
const CLIPS := [&"Pickup", &"Hold", &"Use"]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("Pass the path to the Godot directory containing the two reference scenes")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var ok := bake(args[0].path_join("01_红心.scn"), "heart_use")
	ok = ok and bake(args[0].path_join("03_闪电.scn"), "bolt_use")
	quit(0 if ok else 1)


func bake(path: String, label: String) -> bool:
	var packed: PackedScene = load(path)
	if not packed:
		return false
	var actor: Node3D = packed.instantiate()
	actor.name = label
	for node in actor.get_children():
		if node.name in [&"PalmL", &"PalmR"]:
			var marker := Node3D.new()
			marker.name = node.name
			marker.transform = node.transform
			node.free()
			actor.add_child(marker)
			marker.owner = actor
		elif node.name not in [&"Item", &"AnimationPlayer"]:
			node.free()
	actor.get_node("Item/Spawn").free()
	var player: AnimationPlayer = actor.get_node("AnimationPlayer")
	player.autoplay = ""
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var clips := AnimationLibrary.new()
	for key in CLIPS:
		var anim := player.get_animation(key).duplicate() as Animation
		for i in range(anim.get_track_count() - 1, -1, -1):
			if not actor.has_node(anim.track_get_path(i)):
				anim.remove_track(i)
		clips.add_animation(key, anim)
	player.remove_animation_library("")
	player.add_animation_library("", clips)
	# A growing crack has 24 segments, each originally split into four
	# individual strokes. Keep the timing but batch the fixed geometry.
	for n in actor.find_children("Split*", "Node3D", true, false):
		_merge(n, actor)
	for n in actor.find_children("Fork*", "Node3D", true, false):
		_merge(n, actor)
	var out := PackedScene.new()
	var err := out.pack(actor)
	if err == OK:
		err = ResourceSaver.save(out, OUT.path_join(label + ".scn"),
			ResourceSaver.FLAG_COMPRESS | ResourceSaver.FLAG_BUNDLE_RESOURCES)
	actor.free()
	print(label, ": ", error_string(err))
	return err == OK


func _merge(group: Node3D, actor: Node3D) -> void:
	var builder := SurfaceTool.new()
	var mat: Material
	for n: MeshInstance3D in group.get_children():
		mat = n.get_active_material(0)
		builder.append_from(n.mesh, 0, n.transform)
		n.free()
	var joined := MeshInstance3D.new()
	joined.name = "Stroke"
	joined.mesh = builder.commit()
	joined.material_override = mat
	joined.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	group.add_child(joined)
	joined.owner = actor

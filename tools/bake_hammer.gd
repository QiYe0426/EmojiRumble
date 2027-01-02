extends SceneTree
## godot --headless --path . --script res://tools/bake_hammer.gd -- <reference Godot directory>
## Keep the 60 Hz grip tracks and bake the handle, star seals and barrel into
## one surface. The bound swing and the world-space impact run on separate clocks.

const OUT := "res://assets/items/hammer_swing.scn"
const CONTACT := .85
const IMPACT_CENTER := Vector3(1.582714 + 1.08, .011, .94)

var rig := Node3D.new()


func _initialize() -> void:
	_bake.call_deferred()


func _add(parent: Node, node: Node, label: String) -> void:
	node.name = label
	parent.add_child(node)
	node.owner = rig


func _player(label: String) -> AnimationLibrary:
	var player := AnimationPlayer.new()
	_add(rig, player, label)
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var clips := AnimationLibrary.new()
	player.add_animation_library("", clips)
	return clips


func _merge(source: Node3D) -> ArrayMesh:
	var surface := SurfaceTool.new()
	var inverse := source.global_transform.affine_inverse()
	var paint: Material
	for part: MeshInstance3D in source.find_children("*", "MeshInstance3D", true, false):
		paint = part.mesh.surface_get_material(0)
		surface.append_from(part.mesh, 0, inverse * part.global_transform)
	surface.set_material(paint)
	return surface.commit()


func _instance(parent: Node, label: String, mesh: Mesh) -> void:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(parent, part, label)


func _motion(src: Animation, pickup: bool) -> Animation:
	var dst := Animation.new()
	dst.length = src.length
	for i in src.get_track_count():
		var piece := str(src.track_get_path(i)).get_file()
		if piece != "StarMaul" and not (pickup and piece.begins_with("EquipShine")):
			continue
		var ix := dst.add_track(src.track_get_type(i))
		dst.track_set_path(ix, "Grip" if piece == "StarMaul" else "Shine/" + piece)
		for k in src.track_get_key_count(i):
			dst.track_insert_key(ix, src.track_get_key_time(i, k), src.track_get_key_value(i, k))
	return dst


func _impact(src: Animation, effects: Node3D) -> Animation:
	var dst := Animation.new()
	dst.length = .84
	for i in src.get_track_count():
		var piece := str(src.track_get_path(i)).get_file()
		if not effects.has_node(piece):
			continue
		var ix := dst.add_track(src.track_get_type(i))
		dst.track_set_path(ix, "Burst/" + piece)
		# Only the burst is downsampled. Cut away the long dormant sections
		# at either end of the reference clip and recenter on the contact.
		for j in 27:
			var elapsed := minf(j / 30., dst.length)
			var t := CONTACT + elapsed
			match src.track_get_type(i):
				Animation.TYPE_POSITION_3D:
					dst.track_insert_key(ix, elapsed, src.position_track_interpolate(i,t) - IMPACT_CENTER)
				Animation.TYPE_ROTATION_3D:
					dst.track_insert_key(ix, elapsed, src.rotation_track_interpolate(i,t))
				Animation.TYPE_SCALE_3D:
					dst.track_insert_key(ix, elapsed, src.scale_track_interpolate(i,t))
	return dst


func _bake() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("Pass the reference Godot directory containing 04_重锤.scn")
		quit(1)
		return
	var scene: PackedScene = load(args[0].path_join("04_重锤.scn"))
	if not scene:
		quit(1)
		return
	var src := scene.instantiate()
	root.add_child(src)
	var item: Node3D = src.get_node("Item")
	var player: AnimationPlayer = src.get_node("AnimationPlayer")
	rig.name = "SugarMaul"
	root.add_child(rig)
	var grip := Node3D.new()
	var shine := Node3D.new()
	var burst := Node3D.new()
	_add(rig, grip, "Grip")
	_add(rig, shine, "Shine")
	_add(rig, burst, "Burst")
	_instance(grip, "StarMaul", _merge(item.get_node("StarMaul")))
	for piece in item.get_children():
		if piece is MeshInstance3D and not piece.name.begins_with("SwingFlash"):
			_instance(shine if piece.name.begins_with("EquipShine") else burst, piece.name, piece.mesh)
	var trail := MultiMeshInstance3D.new()
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail.multimesh = MultiMesh.new()
	trail.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	trail.multimesh.mesh = item.get_node("SwingFlash0").mesh
	trail.multimesh.resource_local_to_scene = true
	_add(rig, trail, "Trail")
	var clips := _player("Motion")
	for clip in [&"Hold", &"Pickup", &"Use"]:
		clips.add_animation(clip, _motion(player.get_animation(clip), clip == &"Pickup"))
	_player("Impact").add_animation("Impact", _impact(player.get_animation("Use"), burst))
	var packed := PackedScene.new()
	var err := packed.pack(rig)
	if err == OK:
		err = DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT.get_base_dir()))
	if err == OK:
		err = ResourceSaver.save(packed, OUT, ResourceSaver.FLAG_COMPRESS | ResourceSaver.FLAG_BUNDLE_RESOURCES)
	print("Hammer ", OUT, " ", error_string(err))
	src.free()
	rig.free()
	quit(0 if err == OK else 1)

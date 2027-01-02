extends SceneTree
## godot --headless --path . --script res://tools/bake_bomb.gd -- <reference Godot directory>
## Keep the art from the sculpted bomb, with no demonstration actors, recorded
## trajectories or timers. In-game contacts and fuse age drive these pieces.
const OUT := "res://assets/items"
const RADIUS := .45


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("Pass the reference Godot directory containing 02_炸弹.scn")
		quit(1)
		return
	var scene: PackedScene = load(args[0].path_join("02_炸弹.scn"))
	if not scene:
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var src := scene.instantiate()
	var item: Node3D = src.get_node("Item")
	var ok := _bake_live(item) and _bake_burst(item.get_node("Blast"))
	src.free()
	quit(0 if ok else 1)


func _bake_live(item: Node3D) -> bool:
	var live := Node3D.new()
	live.name = "Live"
	var spin: Node3D = item.get_node("Bomb/Spin")
	var parts := [spin.get_node("BlackCherry")] + spin.get_node("Skull").get_children()
	parts.append_array([spin.get_node("Gleam"), spin.get_node("Pin")])
	var shell := _merge(live, "Shell", spin, parts, 1. / RADIUS)
	var collar: Node3D = spin.get_node("BrassSocket")
	var fittings := [collar.get_node("Ferrule")] + collar.find_children("Stud*", "MeshInstance3D", false, false)
	var cap := _merge(shell, "Socket", collar, fittings)
	cap.basis = collar.basis * (1. / RADIUS)
	_merge(cap, "Cord", collar, collar.find_children("Braid*", "MeshInstance3D", false, false))
	_part(cap, "Char", collar.get_node("Char").mesh)
	var flame: Node3D = item.get_node("Bomb/Ignition")
	_merge(live, "Flame", flame, flame.get_children())
	_batch(live, "Embers", item.get_node("Bomb/Spark0").mesh)
	_part(live, "Shadow", item.get_node("BombShadow").mesh)
	var timer: Node3D = item.get_node("Countdown")
	timer.get_node("LastSeconds").scale = Vector3.ONE
	for i in range(1, 6):
		var name := "Digit" + str(i)
		var digit: Node3D = timer.get_node(name)
		digit.scale = Vector3.ONE
		var dial := [timer.get_node("Dial"), digit]
		if i <= 2:
			dial.append(timer.get_node("LastSeconds"))
		_merge(live, name, timer, dial).visible = false
	return _save(live, "bomb_live")


func _bake_burst(blast: Node3D) -> bool:
	var burst := Node3D.new()
	burst.name = "Burst"
	for name in ["Pressure0", "Pressure1", "HollowBurst"]:
		_part(burst, name, blast.get_node(name).mesh)
	_batch(burst, "Lines", blast.get_node("FlashLine0").mesh)
	_batch(burst, "Amber", blast.get_node("Firework0").mesh)
	_batch(burst, "Scarlet", blast.get_node("Firework1").mesh)
	return _save(burst, "bomb_burst")


func _part(parent: Node3D, label: String, mesh: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


func _batch(parent: Node3D, label: String, mesh: Mesh) -> void:
	var inst := MultiMeshInstance3D.new()
	inst.name = label
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.multimesh = MultiMesh.new()
	inst.multimesh.resource_local_to_scene = true
	inst.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	inst.multimesh.mesh = mesh
	# Allocate transforms at runtime. Headless baking has no GPU buffer to save.
	parent.add_child(inst)


func _merge(parent: Node3D, label: String, origin: Node3D, parts: Array, unit := 1.) -> MeshInstance3D:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var tags := PackedVector2Array()
	var indices := PackedInt32Array()
	var mat: Material = parts[0].mesh.surface_get_material(0)
	for node: MeshInstance3D in parts:
		var offset := vertices.size()
		var tr := Transform3D.IDENTITY
		var a: Node3D = node
		while a != origin:
			tr = a.transform * tr
			a = a.get_parent()
		var data := node.mesh.surface_get_arrays(0)
		var normal_tr := tr.basis.inverse().transposed()
		var segment := parts.find(node)
		for i in data[Mesh.ARRAY_VERTEX].size():
			vertices.append((tr * data[Mesh.ARRAY_VERTEX][i]) * unit)
			normals.append((normal_tr * data[Mesh.ARRAY_NORMAL][i]).normalized())
			colors.append(data[Mesh.ARRAY_COLOR][i])
			# Tag only the casing for red flashes. The reference braid uses
			# five cross-sections of sixteen vertices per interval.
			if label == "Shell":
				tags.append(Vector2(1. if node.name == "BlackCherry" else 0., 0.))
			elif label == "Cord":
				var u := (segment + floori(i / 16.) * .25) / parts.size()
				tags.append(Vector2(0., u + 1.))
		for k in data[Mesh.ARRAY_INDEX]:
			indices.append(offset + k)
	var mesh := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	if tags.size():
		arrays[Mesh.ARRAY_TEX_UV] = tags
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if tags.is_empty():
		mesh.surface_set_material(0, mat)
	mesh.resource_name = label
	return _part(parent, label, mesh)


func _save(obj: Node3D, label: String) -> bool:
	for n in obj.find_children("*", "", true, false):
		n.owner = obj
	var resource := PackedScene.new()
	var err := resource.pack(obj)
	if err == OK:
		err = ResourceSaver.save(resource, OUT.path_join(label + ".scn"),
			ResourceSaver.FLAG_COMPRESS | ResourceSaver.FLAG_BUNDLE_RESOURCES)
	obj.free()
	print(label, ": ", error_string(err))
	return err == OK

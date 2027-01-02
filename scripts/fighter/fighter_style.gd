extends RefCounted
## A single finish for the live rig, the selection stage and the HUD bake.

const Paint = preload("res://scripts/fighter/fighter_paint.gdshader")
const Outline = preload("res://scripts/fighter/fighter_outline.gdshader")
const OFFSET_PLATES := [&"Lagoon", &"Afterglow"]
# Midtones of Sunshine, without the studio highlight baked into its vertices.
const MIDTONES := {
	"laugh": Color("ffca39"), "devil": Color("a14fac"), "rage": Color("fc7028"),
	"ice": Color("549ded"), "dizzy": Color("acca37"), "heart": Color("ffb640")
}


static func make_paints() -> Array[ShaderMaterial]:
	var paints: Array[ShaderMaterial] = []
	for part in 4:
		var mat := ShaderMaterial.new()
		mat.shader = Paint
		mat.set_shader_parameter("part", part)
		paints.append(mat)
	return paints


static func apply(root: Node3D, paints: Array[ShaderMaterial], head: MeshInstance3D) -> ShaderMaterial:
	var ink := ShaderMaterial.new()
	ink.shader = Outline
	var skin: Color = MIDTONES[root.scene_file_path.get_file().get_basename()]
	paints[0].set_shader_parameter("midtone", skin)
	paints[3].set_shader_parameter("midtone", skin)
	# The baked plates describe the old facial shapes. FacePrint now builds
	# both colours from the live print, including newly drawn expressions.
	for plate in OFFSET_PLATES:
		root.get_node("Bounce/" + String(plate)).hide()
	for node: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var part := 2
		if node == head:
			part = 0
		elif node.get_parent() == root and node.name in [&"PalmL", &"PalmR", &"PuffL", &"PuffR"]:
			part = 1
		elif node.get_active_material(0).resource_name == "ScreenPrint":
			part = 3
		node.material_override = paints[part]
		if part < 2:
			node.material_overlay = ink
		else:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return ink


static func style_preview(root: Node3D) -> void:
	apply(root, make_paints(), root.get_node("Bounce/Sunshine"))


static func switches(root: Node3D, animation: Animation, face_only: bool) -> Array[Node3D]:
	# Inactive props and expressions use a .0001 scale. Hiding the whole
	# branch saves draw calls and avoids tiny moving specks in the distance.
	var nodes: Array[Node3D] = []
	for i in animation.get_track_count():
		if animation.track_get_type(i) != Animation.TYPE_SCALE_3D:
			continue
		var path := animation.track_get_path(i)
		if path.get_name_count() > 1 and path.get_name(0) == &"Bounce":
			if path.get_name(1) in OFFSET_PLATES:
				continue
		elif face_only:
			continue
		nodes.append(root.get_node(path))
	return nodes

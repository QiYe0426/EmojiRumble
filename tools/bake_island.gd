extends SceneTree
## Rebuild the Web lobby still, or a script-free scene for inspection.
## godot --path . --script tools/bake_island.gd -- preview
## godot --headless --path . --script tools/bake_island.gd -- D:/art/bay.scn

const Island = preload("res://scripts/world/island_view.gd")
const Forts = preload("res://scripts/world/forts_view.gd")
var _shaders := {}


func _initialize() -> void:
	_build.call_deferred()


func _build() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not (args[0] == "preview" or args[0].ends_with(".scn")):
		printerr("Expected -- preview or -- <output.scn>")
		quit(1)
		return
	if args[0] == "preview":
		if DisplayServer.get_name() == "headless":
			printerr("Rendering the Web lobby still requires a graphics driver.")
			quit(1)
			return
		quit(await _preview())
	else:
		quit(_pack(args[0]))


func _preview() -> Error:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1920,1080)
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	root.add_child(viewport)
	viewport.add_child(Island.new())
	# Keep the same lens, position and empty arena as main._home().
	var camera := Camera3D.new()
	viewport.add_child(camera)
	camera.position = Vector3(0,5.25,9.95)
	camera.look_at(Vector3(0,1.37,0))
	camera.near = .15
	camera.far = 180.
	camera.fov = 37.
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for i in 3:
		await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	var error := image.save_webp("res://assets/preview.webp",true,.945)
	print("Web lobby ",image.get_size()," ",error_string(error))
	return error


func _pack(path: String) -> Error:
	var stage := Node3D.new()
	stage.name = "SunbreakCay"
	root.add_child(stage)
	var island := Island.new()
	island.name = "Island"
	var fort := Forts.new()
	fort.name = "Club"
	stage.add_child(island)
	stage.add_child(fort)
	# Only the live game needs the camera occlusion proxies.
	for box in fort.get_children():
		if not box.visible:
			box.free()
	island.set_script(null)
	fort.set_script(null)
	_own(island,stage)
	_own(fort,stage)
	var scene := PackedScene.new()
	var error := scene.pack(stage)
	if error == OK:
		error = ResourceSaver.save(scene,path,ResourceSaver.FLAG_COMPRESS)
	print("Standalone scene ",path," ",error_string(error))
	return error


func _own(node: Node, stage: Node) -> void:
	node.owner = stage
	if node is GeometryInstance3D:
		var mat: Material = node.material_override
		if mat is ShaderMaterial and not mat.shader.resource_path.is_empty():
			var path: String = mat.shader.resource_path
			if not _shaders.has(path):
				var embedded := Shader.new()
				embedded.code = mat.shader.code
				_shaders[path] = embedded
			mat.shader = _shaders[path]
	for child in node.get_children():
		_own(child,stage)

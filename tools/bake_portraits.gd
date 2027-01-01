extends SceneTree
## Run with a graphics driver: godot --path . --script tools/bake_portraits.gd
## Rebuild the small HUD portraits without starting a second 3D world in play.

const OUTPUT := "res://assets/ui"
const FighterStyle = preload("res://scripts/fighter/fighter_style.gd")


func _initialize() -> void:
	_bake.call_deferred()


func _bake() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("Portrait baking needs a graphics driver.")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(OUTPUT)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(512, 512)
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	root.add_child(viewport)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	# A unit head with 25% padding for horns and icicles (Visuals.PORTRAIT_SCALE).
	camera.size = 2.5
	camera.position = Vector3(0, 0, 5)
	viewport.add_child(camera)
	for file in DirAccess.get_files_at("res://assets/fighters"):
		if file.get_extension() != "scn":
			continue
		var actor: Node3D = load("res://assets/fighters/" + file).instantiate()
		FighterStyle.style_preview(actor)
		viewport.add_child(actor)
		var player: AnimationPlayer = actor.get_node("AnimationPlayer")
		player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		player.play(&"Idle")
		player.advance(0.0)
		var head: Node3D = actor.get_node("Bounce")
		head.transform = Transform3D.IDENTITY
		for part in actor.get_children():
			if part is Node3D and part != head:
				part.hide()
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		var image := viewport.get_texture().get_image()
		image.shrink_x2()
		var path := OUTPUT.path_join(file.get_basename() + ".png")
		if image.save_png(path) != OK:
			printerr("Could not save ", path)
			quit(1)
			return
		print(path, " ", image.get_used_rect())
		actor.free()
	quit()

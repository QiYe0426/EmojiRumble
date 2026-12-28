extends SceneTree
func _initialize() -> void:
	var f := FileAccess.open("res://发行版/Godot-LICENSE.txt", FileAccess.WRITE)
	f.store_line(Engine.get_license_text())
	for item in Engine.get_copyright_info():
		f.store_line("\n"+item.name)
		for part in item.parts:
			f.store_line("  "+part.license)
			for line in part.copyright:
				f.store_line("  "+line)
	var all := Engine.get_license_info()
	for key in all:
		f.store_line("\n"+key+"\n"+all[key])
	f.close()
	quit()


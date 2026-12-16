extends SceneTree

var failed := 0

func _walk(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if name.begins_with("."):
			name = dir.get_next()
			continue
		var p := dir_path.path_join(name)
		if dir.current_is_dir():
			_walk(p)
		elif name.ends_with(".gd"):
			var script = load(p)
			if script == null or not (script is Script) or not script.can_instantiate():
				print("COMPILE_FAIL ", p)
				failed += 1
		name = dir.get_next()
	dir.list_dir_end()

func _initialize() -> void:
	_walk("res://autoload")
	_walk("res://scripts")
	print("COMPILE_DONE failed=", failed)
	quit(1 if failed > 0 else 0)

extends SceneTree
## Packed scenes only: no _ready, no save access, no audio playback.
var checked := 0
var failures: PackedStringArray = []
var ukrainian_name := RegEx.new()

func _initialize() -> void:
	ukrainian_name.compile("[А-Яа-яІіЇїЄєҐґ]")
	_scan("res://scenes")
	if failures.is_empty():
		print("UKRAINIAN NODE CHECK PASSED: ", checked, " authored node instances, all Ukrainian and uniquely named")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _scan(directory: String) -> void:
	for folder in DirAccess.get_directories_at(directory):
		_scan(directory.path_join(folder))
	for filename in DirAccess.get_files_at(directory):
		if filename.ends_with(".tscn"):
			var scene_path := directory.path_join(filename)
			var packed := load(scene_path) as PackedScene
			if packed == null:
				failures.append("Cannot load " + scene_path)
				continue
			var instance := packed.instantiate()
			if instance == null:
				failures.append("Cannot instantiate " + scene_path)
				continue
			_walk(instance, scene_path)
			instance.free()

func _walk(node: Node, path: String) -> void:
	checked += 1
	var label := String(node.name)
	if ukrainian_name.search(label) == null:
		failures.append("Non-Ukrainian or invalid authored node: " + path + "/" + label)
	var names := {}
	for child in node.get_children():
		var name := String(child.name)
		if names.has(name):
			failures.append("Duplicate name: " + path + "/" + label + "/" + name)
		names[name] = true
		if node.get_node_or_null(NodePath(name)) != child:
			failures.append("Unresolved child: " + path + "/" + label + "/" + name)
		_walk(child, path + "/" + label)

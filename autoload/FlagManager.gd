extends Node

## Global story & choice flag registry with JSON serialization.

signal flag_changed(flag_name: String, value: Variant)

var _flags: Dictionary = {}


func _ready() -> void:
	set_flag("prototype_started", true)


func set_flag(flag_name: String, value: Variant = true) -> void:
	_flags[flag_name] = value
	flag_changed.emit(flag_name, value)


func get_flag(flag_name: String, default_value: Variant = null) -> Variant:
	return _flags.get(flag_name, default_value)


func has_flag(flag_name: String) -> bool:
	return _flags.has(flag_name)


func erase_flag(flag_name: String) -> void:
	if _flags.erase(flag_name):
		flag_changed.emit(flag_name, null)


func get_all_flags() -> Dictionary:
	return _flags.duplicate(true)


func clear_flags() -> void:
	_flags.clear()
	flag_changed.emit("", null)


func to_dict() -> Dictionary:
	return _flags.duplicate(true)


func from_dict(data: Dictionary) -> void:
	_flags = data.duplicate(true)
	flag_changed.emit("", null)


func save_to_json(path: String = "user://flags.json") -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(_flags, "\t"))
	file.close()
	return OK


func load_from_json(path: String = "user://flags.json") -> Error:
	if not FileAccess.file_exists(path):
		return ERR_FILE_NOT_FOUND
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return FileAccess.get_open_error()
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return ERR_PARSE_ERROR
	from_dict(parsed as Dictionary)
	return OK

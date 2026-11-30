extends Node

## Global story & choice flag registry with JSON serialization.

signal flag_changed(flag_name: String, value: Variant)

var _flags: Dictionary = {}


func _ready() -> void:
	set_flag("prototype_started", true)


func set_flag(flag_name: String, value: Variant = true) -> void:
	_flags[flag_name] = value
	flag_changed.emit(flag_name, value)


func add_flag_int(key: String, delta: int) -> int:
	var current: Variant = _flags.get(key, 0)
	var base_val: int = int(current) if (typeof(current) == TYPE_INT or typeof(current) == TYPE_FLOAT) else 0
	var new_val: int = base_val + delta
	set_flag(key, new_val)
	return new_val


func get_flag(flag_name: String, default_value: Variant = null) -> Variant:
	return _flags.get(flag_name, default_value)


func has_flag(flag_name: String) -> bool:
	return _flags.has(flag_name)


func evaluate_conditions(conditions: Array) -> bool:
	for entry: Variant in conditions:
		if not (entry is Dictionary):
			continue
		var cond: Dictionary = entry as Dictionary
		var flag_key: String = str(cond.get("flag", ""))
		if flag_key.is_empty():
			continue
		var op: String = str(cond.get("op", "=="))
		var expected: Variant = cond.get("value", null)
		if not _evaluate_single_condition(flag_key, op, expected):
			return false
	return true


func _evaluate_single_condition(flag_key: String, op: String, expected: Variant) -> bool:
	match op:
		"exists":
			return has_flag(flag_key)
		"not_exists":
			return not has_flag(flag_key)
		"==":
			return _variants_equal(get_flag(flag_key, null), expected)
		"!=":
			return not _variants_equal(get_flag(flag_key, null), expected)
		">=", "<=", ">", "<":
			return _compare_numeric(get_flag(flag_key, null), op, expected)
		_:
			push_warning("FlagManager: Unsupported condition operator '%s'" % op)
			return false


func _is_numeric(value: Variant) -> bool:
	var t: int = typeof(value)
	return t == TYPE_INT or t == TYPE_FLOAT


func _variants_equal(actual: Variant, expected: Variant) -> bool:
	if _is_numeric(actual) and _is_numeric(expected):
		return is_equal_approx(float(actual), float(expected))
	if typeof(actual) != typeof(expected):
		return false
	return actual == expected


func _compare_numeric(actual: Variant, op: String, expected: Variant) -> bool:
	if not _is_numeric(expected):
		return false
	var actual_num: float = 0.0
	if actual == null:
		actual_num = 0.0
	elif _is_numeric(actual):
		actual_num = float(actual)
	else:
		return false
	var expected_num: float = float(expected)
	match op:
		">=":
			return actual_num >= expected_num
		"<=":
			return actual_num <= expected_num
		">":
			return actual_num > expected_num
		"<":
			return actual_num < expected_num
		_:
			return false


func erase_flag(flag_name: String) -> void:
	if _flags.erase(flag_name):
		flag_changed.emit(flag_name, null)


func get_all_flags() -> Dictionary:
	return _flags.duplicate(true)


func clear_flags() -> void:
	_flags.clear()
	flag_changed.emit("", null)


func reset_to_defaults() -> void:
	_flags.clear()
	_flags["prototype_started"] = true
	flag_changed.emit("", null)


func serialize() -> Dictionary:
	return _flags.duplicate(true)


func deserialize(data: Dictionary) -> void:
	var source: Dictionary = data
	if data.has("flags") and data["flags"] is Dictionary and data.size() == 1:
		source = data["flags"] as Dictionary
	_flags = source.duplicate(true)
	flag_changed.emit("", null)


func to_dict() -> Dictionary:
	return serialize()


func from_dict(data: Dictionary) -> void:
	deserialize(data)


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

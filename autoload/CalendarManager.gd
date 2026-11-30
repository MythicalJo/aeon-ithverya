extends Node

## Trails-style semi-calendar manager.
## Tracks current_chapter, current_phase_index, bonding_points, and max_bonding_points
## loaded from res://data/calendar_config.tres. Automatically advances the phase when BP
## reaches 0 (deferred until dialogue closes) and emits phase_expiring before advancing so
## BondManager can mark unplayed events as missed.

signal phase_expiring(chapter: int, phase_name: String)
signal phase_changed(chapter: int, new_phase_name: String, bp: int)
signal phase_advanced(chapter: int, new_phase: String)
signal bonding_points_changed(current_bp: int, max_bp: int)

const DEFAULT_CONFIG_PATH := "res://data/calendar_config.tres"

@export var calendar_config: CalendarConfig = preload("res://data/calendar_config.tres")

var current_chapter: int = 1
var current_phase_index: int = 0
var bonding_points: int = 1
var max_bonding_points: int = 1

var _pending_phase_advance: bool = false
var _game_state_connected: bool = false

var time_phase: String:
	get:
		return get_current_phase_name()


func _ready() -> void:
	_ensure_config()
	_initialize_from_config()
	call_deferred("_connect_game_state")


func _ensure_config() -> void:
	if calendar_config == null:
		var loaded: Resource = ResourceLoader.load(DEFAULT_CONFIG_PATH)
		if loaded is CalendarConfig:
			calendar_config = loaded as CalendarConfig
		else:
			calendar_config = CalendarConfig.new()


func _initialize_from_config() -> void:
	_ensure_config()
	current_chapter = maxi(1, calendar_config.starting_chapter)
	var phases: Array[String] = get_phase_order()
	current_phase_index = clampi(calendar_config.starting_phase_index, 0, maxi(0, phases.size() - 1))
	_refill_bp_for_current_phase(false)


func _connect_game_state() -> void:
	if _game_state_connected:
		return
	var gs: Node = get_node_or_null("/root/GameState")
	if gs != null and gs.has_signal("dialogue_state_changed"):
		if not gs.dialogue_state_changed.is_connected(_on_dialogue_state_changed):
			gs.dialogue_state_changed.connect(_on_dialogue_state_changed)
		_game_state_connected = true


func _is_dialogue_active() -> bool:
	var gs: Node = get_node_or_null("/root/GameState")
	if gs != null:
		return bool(gs.get("is_in_dialogue"))
	return false


func _on_dialogue_state_changed(in_dialogue: bool) -> void:
	if not in_dialogue and _pending_phase_advance:
		_pending_phase_advance = false
		advance_phase()


func get_phase_order() -> Array[String]:
	_ensure_config()
	if calendar_config.phase_order.is_empty():
		var fallback: Array[String] = ["Afternoon", "Evening", "MainEvent"]
		return fallback
	return calendar_config.phase_order


func get_current_phase_name() -> String:
	var phases: Array[String] = get_phase_order()
	if phases.is_empty():
		return ""
	var idx: int = clampi(current_phase_index, 0, phases.size() - 1)
	return phases[idx]


func is_free_time_phase(phase_name: String = "") -> bool:
	_ensure_config()
	var target_phase: String = phase_name if not phase_name.is_empty() else get_current_phase_name()
	return calendar_config.free_time_phases.has(target_phase)


func get_remaining_phases_in_chapter() -> Array[String]:
	var phases: Array[String] = get_phase_order()
	var remaining: Array[String] = []
	for i: int in range(current_phase_index + 1, phases.size()):
		remaining.append(phases[i])
	return remaining


func get_chapter_label() -> String:
	return "Chapter %d" % current_chapter


func get_bp_label() -> String:
	return "%d/%d" % [bonding_points, max_bonding_points]


func get_hud_text() -> String:
	return "Chapter %d | %s | BP: %d/%d" % [
		current_chapter,
		get_current_phase_name(),
		bonding_points,
		max_bonding_points,
	]


func has_pending_phase_advance() -> bool:
	return _pending_phase_advance


func spend_bp(cost: int = 1) -> bool:
	if cost < 0 or bonding_points < cost:
		return false
	if cost == 0:
		return true
	bonding_points -= cost
	bonding_points_changed.emit(bonding_points, max_bonding_points)
	if bonding_points == 0 and is_free_time_phase():
		_connect_game_state()
		if _is_dialogue_active():
			_pending_phase_advance = true
		else:
			advance_phase()
	return true


func spend_bonding_point(amount: int = 1) -> bool:
	return spend_bp(amount)


func restore_bonding_points(amount: int = -1) -> void:
	if amount < 0:
		bonding_points = max_bonding_points
	else:
		bonding_points = mini(bonding_points + amount, max_bonding_points)
	bonding_points_changed.emit(bonding_points, max_bonding_points)


func _refill_bp_for_current_phase(should_emit: bool = true) -> void:
	_ensure_config()
	if is_free_time_phase():
		max_bonding_points = maxi(0, calendar_config.default_bp_per_free_phase)
	else:
		max_bonding_points = maxi(0, calendar_config.non_free_phase_bp)
	bonding_points = max_bonding_points
	if should_emit:
		bonding_points_changed.emit(bonding_points, max_bonding_points)


func advance_phase() -> void:
	_pending_phase_advance = false
	var expiring_chapter: int = current_chapter
	var expiring_phase: String = get_current_phase_name()
	phase_expiring.emit(expiring_chapter, expiring_phase)

	var phases: Array[String] = get_phase_order()
	if phases.is_empty():
		return

	if current_phase_index >= phases.size() - 1:
		current_chapter += 1
		current_phase_index = 0
	else:
		current_phase_index += 1

	_refill_bp_for_current_phase(true)

	var new_phase_name: String = get_current_phase_name()
	phase_changed.emit(current_chapter, new_phase_name, bonding_points)
	phase_advanced.emit(current_chapter, new_phase_name)


func reset_to_defaults() -> void:
	_pending_phase_advance = false
	_initialize_from_config()
	bonding_points_changed.emit(bonding_points, max_bonding_points)
	var phase_name: String = get_current_phase_name()
	phase_changed.emit(current_chapter, phase_name, bonding_points)
	phase_advanced.emit(current_chapter, phase_name)


func serialize() -> Dictionary:
	return {
		"current_chapter": current_chapter,
		"current_phase_index": current_phase_index,
		"bonding_points": bonding_points,
		"max_bonding_points": max_bonding_points,
	}


func deserialize(data: Dictionary) -> void:
	_ensure_config()
	_pending_phase_advance = false
	var phases: Array[String] = get_phase_order()
	current_chapter = maxi(1, int(data.get("current_chapter", calendar_config.starting_chapter)))
	if data.has("current_phase_index"):
		current_phase_index = clampi(int(data.get("current_phase_index", 0)), 0, maxi(0, phases.size() - 1))
	elif data.has("time_phase"):
		var found: int = phases.find(str(data.get("time_phase", "")))
		current_phase_index = found if found >= 0 else 0
	else:
		current_phase_index = clampi(calendar_config.starting_phase_index, 0, maxi(0, phases.size() - 1))

	var default_bp: int = calendar_config.default_bp_per_free_phase if is_free_time_phase() else calendar_config.non_free_phase_bp
	max_bonding_points = maxi(0, int(data.get("max_bonding_points", default_bp)))
	bonding_points = clampi(int(data.get("bonding_points", max_bonding_points)), 0, max_bonding_points)

	bonding_points_changed.emit(bonding_points, max_bonding_points)
	var phase_name: String = get_current_phase_name()
	phase_changed.emit(current_chapter, phase_name, bonding_points)
	phase_advanced.emit(current_chapter, phase_name)


func to_dict() -> Dictionary:
	return serialize()


func from_dict(data: Dictionary) -> void:
	deserialize(data)

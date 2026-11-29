extends Node

## Tracks party bond levels and evaluates bond event availability against CalendarManager & FlagManager.

signal bond_level_changed(character_id: String, new_level: int)
signal bond_event_completed(event_id: String, character_id: String)

var bond_levels: Dictionary = {}
var completed_events: Dictionary = {}


func get_bond_level(character_id: String) -> int:
	return int(bond_levels.get(character_id, 0))


func add_bond_level(character_id: String, amount: int = 1) -> void:
	var new_level: int = get_bond_level(character_id) + amount
	bond_levels[character_id] = new_level
	bond_level_changed.emit(character_id, new_level)


func is_event_completed(event_id: String) -> bool:
	return bool(completed_events.get(event_id, false))


func is_event_available(
	event_id: String,
	required_chapter: int,
	required_phase: String,
	required_flags: Array[String] = [],
	blocking_flags: Array[String] = []
) -> bool:
	if is_event_completed(event_id):
		return false
	if CalendarManager.current_chapter != required_chapter:
		return false
	if not required_phase.is_empty() and CalendarManager.time_phase != required_phase:
		return false
	for flag_name: String in required_flags:
		if not bool(FlagManager.get_flag(flag_name, false)):
			return false
	for flag_name: String in blocking_flags:
		if bool(FlagManager.get_flag(flag_name, false)):
			return false
	return true


func complete_event(event_id: String, character_id: String, bond_gain: int = 1) -> void:
	completed_events[event_id] = true
	CalendarManager.complete_timed_event(event_id)
	if bond_gain != 0:
		add_bond_level(character_id, bond_gain)
	bond_event_completed.emit(event_id, character_id)


func to_dict() -> Dictionary:
	return {
		"bond_levels": bond_levels.duplicate(true),
		"completed_events": completed_events.duplicate(true),
	}


func from_dict(data: Dictionary) -> void:
	bond_levels = (data.get("bond_levels", {}) as Dictionary).duplicate(true)
	completed_events = (data.get("completed_events", {}) as Dictionary).duplicate(true)

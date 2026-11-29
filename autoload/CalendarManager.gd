extends Node

## Tracks chapter progression, time phases, bonding points, and timed event expiry.

signal phase_advanced(chapter: int, new_phase: String)
signal bonding_points_changed(current_bp: int, max_bp: int)
signal event_missed(event_id: String)

const TIME_PHASES: Array[String] = ["Morning", "Afternoon", "Evening"]

var current_chapter: int = 1
var time_phase: String = "Afternoon"
var max_bonding_points: int = 2
var bonding_points: int = 2

## IDs of timed events active in the current phase; any remaining on phase advance are marked missed.
var active_timed_events: Array[String] = []


func get_chapter_label() -> String:
	return "Chapter %d" % current_chapter


func get_bp_label() -> String:
	return "%d/%d" % [bonding_points, max_bonding_points]


func register_timed_event(event_id: String) -> void:
	if not active_timed_events.has(event_id):
		active_timed_events.append(event_id)


func complete_timed_event(event_id: String) -> void:
	active_timed_events.erase(event_id)


func spend_bonding_point(amount: int = 1) -> bool:
	if bonding_points < amount:
		return false
	bonding_points -= amount
	bonding_points_changed.emit(bonding_points, max_bonding_points)
	return true


func restore_bonding_points(amount: int = -1) -> void:
	if amount < 0:
		bonding_points = max_bonding_points
	else:
		bonding_points = mini(bonding_points + amount, max_bonding_points)
	bonding_points_changed.emit(bonding_points, max_bonding_points)


func advance_phase() -> void:
	for event_id: String in active_timed_events:
		FlagManager.set_flag("missed_%s" % event_id, true)
		event_missed.emit(event_id)
	active_timed_events.clear()

	var current_idx: int = TIME_PHASES.find(time_phase)
	if current_idx == -1 or current_idx >= TIME_PHASES.size() - 1:
		current_chapter += 1
		time_phase = TIME_PHASES[0]
	else:
		time_phase = TIME_PHASES[current_idx + 1]

	restore_bonding_points()
	phase_advanced.emit(current_chapter, time_phase)


func to_dict() -> Dictionary:
	return {
		"current_chapter": current_chapter,
		"time_phase": time_phase,
		"max_bonding_points": max_bonding_points,
		"bonding_points": bonding_points,
		"active_timed_events": active_timed_events.duplicate(),
	}


func from_dict(data: Dictionary) -> void:
	current_chapter = int(data.get("current_chapter", 1))
	time_phase = str(data.get("time_phase", "Afternoon"))
	max_bonding_points = int(data.get("max_bonding_points", 2))
	bonding_points = int(data.get("bonding_points", max_bonding_points))
	active_timed_events.clear()
	var saved_events: Variant = data.get("active_timed_events", [])
	if saved_events is Array:
		for item: Variant in saved_events:
			active_timed_events.append(str(item))
	bonding_points_changed.emit(bonding_points, max_bonding_points)
	phase_advanced.emit(current_chapter, time_phase)

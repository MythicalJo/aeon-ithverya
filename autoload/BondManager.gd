extends Node

## Manages Persona/Fire Emblem-style character bonds, missable timed bond events,
## and unlocked combat perks loaded from res://data/bonds/*.tres.

signal bond_rank_changed(character_id: String, new_rank: int)
signal bond_event_completed(event_id: String, character_id: String)
signal bond_event_missed(event_id: String, character_id: String)
signal perk_unlocked(perk_id: String)
signal bonds_changed()

const BONDS_DIR := "res://data/bonds/"

var bond_ranks: Dictionary = {}
var completed_events: Array[String] = []
var missed_events: Array[String] = []
var unlocked_perks: Array[String] = []

var _all_events: Array[BondEventData] = []
var _events_by_id: Dictionary = {}


func _ready() -> void:
	_load_all_bond_events()
	if not CalendarManager.phase_expiring.is_connected(_on_phase_expiring):
		CalendarManager.phase_expiring.connect(_on_phase_expiring)


func _load_all_bond_events() -> void:
	_all_events.clear()
	_events_by_id.clear()
	var dir := DirAccess.open(BONDS_DIR)
	if dir == null:
		return

	var filenames: Array[String] = []
	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while not file_name.is_empty():
		if not dir.current_is_dir():
			var clean_name: String = file_name
			if clean_name.ends_with(".remap"):
				clean_name = clean_name.trim_suffix(".remap")
			if clean_name.ends_with(".tres") and not filenames.has(clean_name):
				filenames.append(clean_name)
		file_name = dir.get_next()
	dir.list_dir_end()
	filenames.sort()

	for fname: String in filenames:
		var path: String = BONDS_DIR + fname
		var loaded: Resource = ResourceLoader.load(path)
		if loaded is BondEventData:
			var event_data: BondEventData = loaded as BondEventData
			if event_data.event_id.is_empty():
				push_warning("BondManager: BondEventData at '%s' is missing event_id" % path)
				continue
			_all_events.append(event_data)
			_events_by_id[event_data.event_id] = event_data
		else:
			push_warning("BondManager: Resource at '%s' is not a BondEventData" % path)


func get_bond_rank(character_id: String) -> int:
	return int(bond_ranks.get(character_id, 0))


func get_bond_level(character_id: String) -> int:
	return get_bond_rank(character_id)


func add_bond_rank(character_id: String, amount: int = 1) -> void:
	if character_id.is_empty() or amount == 0:
		return
	var new_rank: int = maxi(0, get_bond_rank(character_id) + amount)
	bond_ranks[character_id] = new_rank
	bond_rank_changed.emit(character_id, new_rank)
	bonds_changed.emit()


func has_perk(perk_id: String) -> bool:
	return not perk_id.is_empty() and unlocked_perks.has(perk_id)


func is_event_completed(event_id: String) -> bool:
	return completed_events.has(event_id)


func is_event_missed(event_id: String) -> bool:
	return missed_events.has(event_id)


func get_event(event_id: String) -> BondEventData:
	return _events_by_id.get(event_id, null) as BondEventData


func get_all_events() -> Array[BondEventData]:
	return _all_events.duplicate()


func get_available_event(character_id: String) -> BondEventData:
	if character_id.is_empty():
		return null
	var current_chapter: int = CalendarManager.current_chapter
	var current_phase: String = CalendarManager.get_current_phase_name()
	var current_bp: int = CalendarManager.bonding_points
	var current_rank: int = get_bond_rank(character_id)

	for event_data: BondEventData in _all_events:
		if event_data == null or event_data.character_id != character_id:
			continue
		if is_event_completed(event_data.event_id) or is_event_missed(event_data.event_id):
			continue
		if event_data.valid_chapter != current_chapter:
			continue
		if not event_data.valid_phases.has(current_phase):
			continue
		if current_bp < event_data.bp_cost:
			continue
		if current_rank < event_data.required_rank:
			continue
		if not FlagManager.evaluate_conditions(event_data.required_flags):
			continue
		return event_data
	return null


func complete_bond_event(event_id: String) -> bool:
	var event_data: BondEventData = get_event(event_id)
	if event_data == null:
		push_warning("BondManager: Unknown bond event_id '%s'" % event_id)
		return false
	if is_event_completed(event_id):
		return false
	if event_data.bp_cost > 0 and CalendarManager.bonding_points < event_data.bp_cost:
		push_warning("BondManager: Insufficient BP to complete bond event '%s'" % event_id)
		return false

	completed_events.append(event_id)
	FlagManager.set_flag("bond_done_" + event_data.event_id, true)

	if event_data.rank_gain != 0 and not event_data.character_id.is_empty():
		var new_rank: int = maxi(0, get_bond_rank(event_data.character_id) + event_data.rank_gain)
		bond_ranks[event_data.character_id] = new_rank
		bond_rank_changed.emit(event_data.character_id, new_rank)

	if not event_data.on_complete_perk_id.is_empty() and not unlocked_perks.has(event_data.on_complete_perk_id):
		unlocked_perks.append(event_data.on_complete_perk_id)
		perk_unlocked.emit(event_data.on_complete_perk_id)

	for flag_key: Variant in event_data.on_complete_flags.keys():
		var key_str: String = str(flag_key)
		if not key_str.is_empty():
			FlagManager.set_flag(key_str, event_data.on_complete_flags[flag_key])

	bond_event_completed.emit(event_data.event_id, event_data.character_id)
	bonds_changed.emit()

	if event_data.bp_cost > 0:
		CalendarManager.spend_bp(event_data.bp_cost)

	return true


func _on_phase_expiring(chapter: int, phase_name: String) -> void:
	var remaining_phases: Array[String] = CalendarManager.get_remaining_phases_in_chapter()
	var changed: bool = false

	for event_data: BondEventData in _all_events:
		if event_data == null:
			continue
		if event_data.valid_chapter != chapter:
			continue
		if not event_data.valid_phases.has(phase_name):
			continue
		if is_event_completed(event_data.event_id) or is_event_missed(event_data.event_id):
			continue

		# Keep event alive if it is also valid in a later phase of this same chapter.
		var still_available_later: bool = false
		for future_phase: String in remaining_phases:
			if event_data.valid_phases.has(future_phase):
				still_available_later = true
				break
		if still_available_later:
			continue

		if not FlagManager.evaluate_conditions(event_data.required_flags):
			continue
		if get_bond_rank(event_data.character_id) < event_data.required_rank:
			continue

		missed_events.append(event_data.event_id)
		FlagManager.set_flag("bond_missed_" + event_data.event_id, true)
		for flag_key: Variant in event_data.on_miss_flags.keys():
			var key_str: String = str(flag_key)
			if not key_str.is_empty():
				FlagManager.set_flag(key_str, event_data.on_miss_flags[flag_key])
		bond_event_missed.emit(event_data.event_id, event_data.character_id)
		changed = true

	if changed:
		bonds_changed.emit()


func reset_to_defaults() -> void:
	bond_ranks.clear()
	completed_events.clear()
	missed_events.clear()
	unlocked_perks.clear()
	bonds_changed.emit()


func serialize() -> Dictionary:
	return {
		"bond_ranks": bond_ranks.duplicate(true),
		"completed_events": completed_events.duplicate(),
		"missed_events": missed_events.duplicate(),
		"unlocked_perks": unlocked_perks.duplicate(),
	}


func deserialize(data: Dictionary) -> void:
	bond_ranks.clear()
	var saved_ranks: Variant = data.get("bond_ranks", {})
	if saved_ranks is Dictionary:
		for key: Variant in (saved_ranks as Dictionary).keys():
			var norm_id: String = GameState.normalize_character_id(str(key))
			bond_ranks[norm_id] = int((saved_ranks as Dictionary)[key])

	completed_events.clear()
	var saved_completed: Variant = data.get("completed_events", [])
	if saved_completed is Array:
		for item: Variant in saved_completed:
			var eid: String = str(item)
			if not eid.is_empty() and not completed_events.has(eid):
				completed_events.append(eid)

	missed_events.clear()
	var saved_missed: Variant = data.get("missed_events", [])
	if saved_missed is Array:
		for item: Variant in saved_missed:
			var eid: String = str(item)
			if not eid.is_empty() and not missed_events.has(eid):
				missed_events.append(eid)

	unlocked_perks.clear()
	var saved_perks: Variant = data.get("unlocked_perks", [])
	if saved_perks is Array:
		for item: Variant in saved_perks:
			var pid: String = str(item)
			if not pid.is_empty() and not unlocked_perks.has(pid):
				unlocked_perks.append(pid)

	bonds_changed.emit()


func to_dict() -> Dictionary:
	return serialize()


func from_dict(data: Dictionary) -> void:
	deserialize(data)

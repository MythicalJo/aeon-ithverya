extends Node

## Tracks recruited roster, capped active battle party (main hero locked at slot 0),
## locked allies, inventory, unlocked skill trees, dialogue/party-menu/battle state,
## and decoupled scene transitions between Exploration and Combat.

signal dialogue_state_changed(in_dialogue: bool)
signal party_menu_state_changed(in_party_menu: bool)
signal dialogue_requested(speaker: String, lines: Array[String])
signal dialogue_tree_requested(dialogue_id: String, start_node: String)
signal party_changed()
signal party_vitals_changed()
signal party_healed()
signal inventory_changed(item_id: String)
signal ally_recruited(character: CharacterData)
signal ally_benched_on_recruit(character: CharacterData)
signal ally_locked(character_id: String)
signal escape_streak_changed(consecutive_escapes: int)
signal scene_transition_requested(scene_path: String)
signal battle_started(encounter_data: Dictionary)
signal battle_ended(result: String, encounter_data: Dictionary)
signal difficulty_changed(timing_scale: float, damage_scale: float)

enum Difficulty { EASY, NORMAL, HARD }

const DEBUG_OVERLAY_SCENE := preload("res://scenes/ui/debug_overlay.tscn")
const BATTLE_ARENA_SCENE_PATH := "res://scenes/combat/battle_arena.tscn"
const HERO_RESOURCE_PATH := "res://data/characters/hero.tres"
const CHARACTER_DATA_DIR := "res://data/characters/"

var is_in_dialogue: bool = false:
	set(value):
		if is_in_dialogue == value:
			return
		is_in_dialogue = value
		dialogue_state_changed.emit(is_in_dialogue)

var is_in_party_menu: bool = false:
	set(value):
		if is_in_party_menu == value:
			return
		is_in_party_menu = value
		party_menu_state_changed.emit(is_in_party_menu)

@export_group("Party & Roster")
@export_range(1, 6, 1) var max_active_party_size: int = 3
@export var starting_roster_paths: Array[String] = [
	"res://data/characters/hero.tres",
]

@export_group("Difficulty Scaling")
@export_range(0.25, 2.5, 0.05) var easy_timing_scale: float = 1.3
@export_range(0.25, 2.5, 0.05) var easy_damage_scale: float = 0.8
@export_range(0.25, 2.5, 0.05) var normal_timing_scale: float = 1.0
@export_range(0.25, 2.5, 0.05) var normal_damage_scale: float = 1.0
@export_range(0.25, 2.5, 0.05) var hard_timing_scale: float = 0.75
@export_range(0.25, 2.5, 0.05) var hard_damage_scale: float = 1.25

@export_group("Encounter Pacing")
@export var combat_config: CombatConfig = preload("res://data/combat_config.tres")
@export_range(0.0, 5.0, 0.1) var post_battle_grace_duration: float = 1.5

var is_in_battle: bool = false
var difficulty: Difficulty = Difficulty.NORMAL
var difficulty_timing_scale: float = 1.0
var difficulty_damage_scale: float = 1.0
var consecutive_escapes: int = 0
var can_escape: bool = true
var encounter_escape_multiplier: float = 1.0
var recruited_roster: Array[CharacterData] = []
var active_party: Array[CharacterData] = []
var party_vitals: Dictionary = {}
var locked_allies: Array[String] = []
var inventory: Array[String] = []
var unlocked_skill_trees: Array[String] = []
var current_world_scene: String = "res://scenes/world/test_hub.tscn"

# Battle transition & return state
var return_scene_path: String = "res://scenes/world/test_hub.tscn"
var return_player_position: Vector2 = Vector2.ZERO
var has_return_position: bool = false
var current_encounter: Dictionary = {}
var last_encounter_enemy_id: String = ""
var stunned_enemy_timers: Dictionary = {}
var defeated_encounter_ids: Array[String] = []
var encounter_grace_timer: float = 0.0
var last_battle_result: String = ""

var _debug_overlay: CanvasLayer = null


func _ready() -> void:
	_initialize_starting_roster()
	_mount_debug_overlay()


func _process(delta: float) -> void:
	if encounter_grace_timer > 0.0:
		encounter_grace_timer = maxf(0.0, encounter_grace_timer - delta)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_battle") and not is_in_battle:
		get_viewport().set_input_as_handled()
		is_in_party_menu = false
		var player_pos: Vector2 = Vector2.ZERO
		var capture_pos: bool = false
		var player_node: Node = get_tree().get_first_node_in_group("player")
		if player_node is Node2D:
			player_pos = (player_node as Node2D).global_position
			capture_pos = true
		start_battle(
			{
				"encounter_id": "",
				"enemy_name": "Slime Sentinel (Test)",
				"source": "debug_f2",
			},
			player_pos,
			current_world_scene,
			capture_pos
		)


func _initialize_starting_roster() -> void:
	if not recruited_roster.is_empty() or not active_party.is_empty():
		return
	for path: String in starting_roster_paths:
		var resolved: String = _resolve_character_path(path)
		if resolved.is_empty():
			continue
		var loaded: Resource = ResourceLoader.load(resolved)
		if loaded is CharacterData:
			_add_to_roster_internal(loaded as CharacterData)
		else:
			push_warning("GameState: Failed to load starting CharacterData at '%s'" % resolved)
	_ensure_locked_hero_at_slot_zero()
	party_changed.emit()


func _ensure_locked_hero_at_slot_zero() -> void:
	var hero_member: CharacterData = null
	for member: CharacterData in recruited_roster:
		if member != null and member.is_locked_in_party:
			hero_member = member
			break
	if hero_member == null:
		var fallback: Resource = ResourceLoader.load(HERO_RESOURCE_PATH)
		if fallback is CharacterData:
			hero_member = fallback as CharacterData
		else:
			hero_member = CharacterData.new()
			hero_member.is_locked_in_party = true
		recruited_roster.insert(0, hero_member)

	var existing_idx: int = active_party.find(hero_member)
	if existing_idx > 0:
		active_party.remove_at(existing_idx)
		active_party.insert(0, hero_member)
	elif existing_idx == -1:
		active_party.insert(0, hero_member)

	while active_party.size() > max_active_party_size:
		var last_member: CharacterData = active_party.back()
		if last_member != null and last_member.is_locked_in_party:
			break
		active_party.pop_back()


func _add_to_roster_internal(char_data: CharacterData) -> void:
	if char_data == null:
		return
	if not is_ally_recruited(char_data.character_id):
		recruited_roster.append(char_data)
		_ensure_character_vitals(char_data)
	if active_party.size() < max_active_party_size and not is_in_active_party(char_data.character_id):
		active_party.append(char_data)


func _ensure_character_vitals(char_data: CharacterData) -> void:
	if char_data == null or char_data.character_id.is_empty():
		return
	if not party_vitals.has(char_data.character_id):
		party_vitals[char_data.character_id] = {
			"hp": char_data.max_hp,
			"sp": char_data.max_sp,
		}


func get_vitals(char_data: CharacterData) -> Dictionary:
	if char_data == null:
		return {"hp": 0, "sp": 0}
	_ensure_character_vitals(char_data)
	var raw: Dictionary = party_vitals.get(char_data.character_id, {}) as Dictionary
	return {
		"hp": clampi(int(raw.get("hp", char_data.max_hp)), 0, char_data.max_hp),
		"sp": clampi(int(raw.get("sp", char_data.max_sp)), 0, char_data.max_sp),
	}


func set_vitals(character_id: String, hp: int, sp: int) -> void:
	if character_id.is_empty():
		return
	var char_data: CharacterData = _find_in_roster(character_id)
	var clamped_hp: int = maxi(0, hp)
	var clamped_sp: int = maxi(0, sp)
	if char_data != null:
		clamped_hp = clampi(hp, 0, char_data.max_hp)
		clamped_sp = clampi(sp, 0, char_data.max_sp)
	party_vitals[character_id] = {
		"hp": clamped_hp,
		"sp": clamped_sp,
	}
	party_vitals_changed.emit()


func heal_all_party() -> void:
	for member: CharacterData in recruited_roster:
		if member == null or member.character_id.is_empty():
			continue
		party_vitals[member.character_id] = {
			"hp": member.max_hp,
			"sp": member.max_sp,
		}
	party_vitals_changed.emit()
	party_healed.emit()


func _mount_debug_overlay() -> void:
	if _debug_overlay != null:
		return
	if DEBUG_OVERLAY_SCENE != null:
		_debug_overlay = DEBUG_OVERLAY_SCENE.instantiate() as CanvasLayer
		if _debug_overlay != null:
			add_child(_debug_overlay)


func add_item(item_id: String) -> void:
	if item_id.is_empty():
		return
	inventory.append(item_id)
	inventory_changed.emit(item_id)


func has_item(item_id: String) -> bool:
	return inventory.has(item_id)


func recruit_ally(character_resource_path: String) -> bool:
	var resolved_path: String = _resolve_character_path(character_resource_path)
	if resolved_path.is_empty():
		return false
	var loaded: Resource = ResourceLoader.load(resolved_path)
	if not (loaded is CharacterData):
		push_warning("GameState: Could not load CharacterData at '%s'" % resolved_path)
		return false
	var char_data: CharacterData = loaded as CharacterData
	if is_ally_locked(char_data.character_id):
		return false
	if is_ally_recruited(char_data.character_id):
		return false
	recruited_roster.append(char_data)
	_ensure_character_vitals(char_data)
	var added_to_active: bool = false
	if active_party.size() < max_active_party_size and not is_in_active_party(char_data.character_id):
		active_party.append(char_data)
		added_to_active = true
	_ensure_locked_hero_at_slot_zero()
	ally_recruited.emit(char_data)
	if not added_to_active:
		ally_benched_on_recruit.emit(char_data)
	party_changed.emit()
	return true


func lock_ally(character_id: String) -> void:
	if character_id.is_empty():
		return
	for member: CharacterData in recruited_roster:
		if member != null and member.character_id == character_id and member.is_locked_in_party:
			push_warning("GameState: Cannot lock out party-locked hero '%s'" % character_id)
			return
	var changed: bool = false
	if not locked_allies.has(character_id):
		locked_allies.append(character_id)
		changed = true
	for i: int in range(active_party.size() - 1, -1, -1):
		if active_party[i] != null and active_party[i].character_id == character_id:
			active_party.remove_at(i)
			changed = true
	for i: int in range(recruited_roster.size() - 1, -1, -1):
		if recruited_roster[i] != null and recruited_roster[i].character_id == character_id:
			recruited_roster.remove_at(i)
			changed = true
	if changed:
		ally_locked.emit(character_id)
		party_changed.emit()


func swap_party_member(active_slot_index: int, bench_character_id: String) -> bool:
	return set_active_slot(active_slot_index, bench_character_id)


func bench_active_slot(slot_index: int) -> bool:
	if slot_index < 0 or slot_index >= active_party.size():
		return false
	var occupant: CharacterData = active_party[slot_index]
	if occupant == null or occupant.is_locked_in_party:
		return false
	active_party.remove_at(slot_index)
	_ensure_locked_hero_at_slot_zero()
	party_changed.emit()
	return true


func set_active_slot(slot_index: int, character_id: String) -> bool:
	if slot_index < 0 or slot_index >= max_active_party_size:
		return false
	if slot_index < active_party.size():
		var current_occupant: CharacterData = active_party[slot_index]
		if current_occupant != null and current_occupant.is_locked_in_party:
			return false

	var candidate: CharacterData = _find_in_roster(character_id)
	if candidate == null or candidate.is_locked_in_party:
		return false

	var existing_active_idx: int = _find_active_index(character_id)
	if existing_active_idx == slot_index:
		return false

	if existing_active_idx != -1:
		# Swap two non-locked active party slots
		if slot_index < active_party.size():
			var temp: CharacterData = active_party[slot_index]
			active_party[slot_index] = candidate
			active_party[existing_active_idx] = temp
		else:
			active_party.remove_at(existing_active_idx)
			active_party.append(candidate)
	elif slot_index < active_party.size():
		active_party[slot_index] = candidate
	else:
		active_party.append(candidate)

	_ensure_locked_hero_at_slot_zero()
	party_changed.emit()
	return true


func get_bench_roster() -> Array[CharacterData]:
	var bench: Array[CharacterData] = []
	for member: CharacterData in recruited_roster:
		if member != null and not active_party.has(member):
			bench.append(member)
	return bench


func is_ally_recruited(character_id: String) -> bool:
	return _find_in_roster(character_id) != null


func is_in_active_party(character_id: String) -> bool:
	return _find_active_index(character_id) != -1


func is_ally_locked(character_id: String) -> bool:
	return locked_allies.has(character_id)


func _find_in_roster(character_id: String) -> CharacterData:
	for member: CharacterData in recruited_roster:
		if member != null and member.character_id == character_id:
			return member
	return null


func _find_active_index(character_id: String) -> int:
	for i: int in range(active_party.size()):
		if active_party[i] != null and active_party[i].character_id == character_id:
			return i
	return -1


func get_active_skill_trees() -> Array[String]:
	var trees: Array[String] = []
	for tree_id: String in unlocked_skill_trees:
		if not tree_id.is_empty() and not trees.has(tree_id):
			trees.append(tree_id)
	var flags: Dictionary = FlagManager.get_all_flags()
	for key: Variant in flags.keys():
		var flag_name: String = str(key)
		if flag_name.begins_with("skilltree_") and bool(flags[key]):
			if not trees.has(flag_name):
				trees.append(flag_name)
	trees.sort()
	return trees


func _resolve_character_path(path_or_id: String) -> String:
	var trimmed: String = path_or_id.strip_edges()
	if trimmed.is_empty():
		return ""
	if trimmed.begins_with("res://"):
		return trimmed
	if trimmed.ends_with(".tres"):
		return CHARACTER_DATA_DIR + trimmed
	return CHARACTER_DATA_DIR + trimmed + ".tres"


func _serialize_character_list(members: Array[CharacterData]) -> Array[String]:
	var paths: Array[String] = []
	for member: CharacterData in members:
		if member == null:
			continue
		if not member.resource_path.is_empty():
			paths.append(member.resource_path)
		else:
			paths.append(_resolve_character_path(member.character_id))
	return paths


func start_dialogue(speaker: String, lines: Array[String]) -> void:
	if lines.is_empty():
		return
	is_in_party_menu = false
	is_in_dialogue = true
	dialogue_requested.emit(speaker, lines)


func start_dialogue_tree(dialogue_id: String, start_node: String = "") -> void:
	if dialogue_id.is_empty():
		return
	is_in_party_menu = false
	is_in_dialogue = true
	dialogue_tree_requested.emit(dialogue_id, start_node)


func end_dialogue() -> void:
	is_in_dialogue = false


func can_trigger_encounter() -> bool:
	return not is_in_battle and not is_in_dialogue and not is_in_party_menu and encounter_grace_timer <= 0.0


func is_encounter_defeated(encounter_id: String) -> bool:
	return encounter_id != "" and defeated_encounter_ids.has(encounter_id)


func clear_defeated_encounter(encounter_id: String) -> void:
	defeated_encounter_ids.erase(encounter_id)


func start_battle(
	encounter_data: Dictionary = {},
	player_pos: Vector2 = Vector2.ZERO,
	from_scene: String = "",
	save_player_pos: bool = true
) -> void:
	if is_in_battle:
		return
	is_in_dialogue = false
	is_in_party_menu = false
	is_in_battle = true
	current_encounter = encounter_data.duplicate(true)
	last_encounter_enemy_id = str(current_encounter.get("encounter_id", ""))
	can_escape = bool(current_encounter.get("can_escape", true))
	encounter_escape_multiplier = maxf(0.1, float(current_encounter.get("encounter_escape_multiplier", 1.0)))
	return_scene_path = from_scene if from_scene != "" else current_world_scene
	if save_player_pos:
		return_player_position = player_pos
		has_return_position = true
	battle_started.emit(current_encounter)
	call_deferred("transition_to_scene", BATTLE_ARENA_SCENE_PATH)


func consume_enemy_stun_duration(enemy_id: String) -> float:
	if enemy_id.is_empty() or not stunned_enemy_timers.has(enemy_id):
		return 0.0
	var dur: float = float(stunned_enemy_timers[enemy_id])
	stunned_enemy_timers.erase(enemy_id)
	return maxf(0.0, dur)


func record_escape_success() -> void:
	consecutive_escapes += 1
	escape_streak_changed.emit(consecutive_escapes)


func end_battle(result: String) -> void:
	if not is_in_battle:
		return
	last_battle_result = result
	var finished_encounter: Dictionary = current_encounter.duplicate(true)
	var enc_id: String = str(finished_encounter.get("encounter_id", ""))
	if enc_id.is_empty():
		enc_id = last_encounter_enemy_id

	if result == "victory":
		if enc_id != "" and not defeated_encounter_ids.has(enc_id):
			defeated_encounter_ids.append(enc_id)
		if consecutive_escapes != 0:
			consecutive_escapes = 0
			escape_streak_changed.emit(consecutive_escapes)
		encounter_grace_timer = post_battle_grace_duration
	elif result == "escaped":
		if enc_id != "" and combat_config != null and combat_config.escape_enemy_stun_duration > 0.0:
			stunned_enemy_timers[enc_id] = combat_config.escape_enemy_stun_duration
		encounter_grace_timer = 0.0
	elif result == "defeat":
		heal_all_party()
		encounter_grace_timer = post_battle_grace_duration
	else:
		encounter_grace_timer = post_battle_grace_duration

	is_in_battle = false
	is_in_dialogue = false
	is_in_party_menu = false
	battle_ended.emit(result, finished_encounter)
	var target_scene: String = return_scene_path if return_scene_path != "" else "res://scenes/world/test_hub.tscn"
	call_deferred("transition_to_scene", target_scene)


func has_saved_return_position(scene_path: String) -> bool:
	return has_return_position and (return_scene_path == scene_path or return_scene_path == "")


func consume_return_position() -> Vector2:
	has_return_position = false
	return return_player_position


func set_difficulty(new_difficulty: Difficulty) -> void:
	difficulty = new_difficulty
	match difficulty:
		Difficulty.EASY:
			difficulty_timing_scale = easy_timing_scale
			difficulty_damage_scale = easy_damage_scale
		Difficulty.NORMAL:
			difficulty_timing_scale = normal_timing_scale
			difficulty_damage_scale = normal_damage_scale
		Difficulty.HARD:
			difficulty_timing_scale = hard_timing_scale
			difficulty_damage_scale = hard_damage_scale
	difficulty_changed.emit(difficulty_timing_scale, difficulty_damage_scale)


func transition_to_scene(scene_path: String) -> Error:
	scene_transition_requested.emit(scene_path)
	return get_tree().change_scene_to_file(scene_path)


func to_dict() -> Dictionary:
	return {
		"recruited_roster": _serialize_character_list(recruited_roster),
		"active_party": _serialize_character_list(active_party),
		"party_vitals": party_vitals.duplicate(true),
		"locked_allies": locked_allies.duplicate(),
		"inventory": inventory.duplicate(),
		"unlocked_skill_trees": unlocked_skill_trees.duplicate(),
		"current_world_scene": current_world_scene,
		"defeated_encounter_ids": defeated_encounter_ids.duplicate(),
		"difficulty": int(difficulty),
		"difficulty_timing_scale": difficulty_timing_scale,
		"difficulty_damage_scale": difficulty_damage_scale,
		"consecutive_escapes": consecutive_escapes,
	}


func from_dict(data: Dictionary) -> void:
	recruited_roster.clear()
	active_party.clear()

	var saved_roster: Variant = data.get("recruited_roster", [])
	if saved_roster is Array:
		for member: Variant in saved_roster:
			var resolved: String = _resolve_character_path(str(member))
			if resolved.is_empty():
				continue
			var loaded: Resource = ResourceLoader.load(resolved)
			if loaded is CharacterData and not is_ally_recruited((loaded as CharacterData).character_id):
				recruited_roster.append(loaded as CharacterData)

	var saved_party: Variant = data.get("active_party", [HERO_RESOURCE_PATH])
	if saved_party is Array:
		for member: Variant in saved_party:
			if active_party.size() >= max_active_party_size:
				break
			var resolved: String = _resolve_character_path(str(member))
			if resolved.is_empty():
				continue
			var loaded: Resource = ResourceLoader.load(resolved)
			if loaded is CharacterData:
				var char_data: CharacterData = loaded as CharacterData
				if not is_ally_recruited(char_data.character_id):
					recruited_roster.append(char_data)
				if not is_in_active_party(char_data.character_id):
					active_party.append(char_data)

	if recruited_roster.is_empty():
		_initialize_starting_roster()
	else:
		_ensure_locked_hero_at_slot_zero()

	party_vitals = (data.get("party_vitals", {}) as Dictionary).duplicate(true)
	for member: CharacterData in recruited_roster:
		_ensure_character_vitals(member)

	locked_allies.clear()
	var saved_locked: Variant = data.get("locked_allies", [])
	if saved_locked is Array:
		for ally_id: Variant in saved_locked:
			locked_allies.append(str(ally_id))

	inventory.clear()
	var saved_inventory: Variant = data.get("inventory", [])
	if saved_inventory is Array:
		for item: Variant in saved_inventory:
			inventory.append(str(item))

	unlocked_skill_trees.clear()
	var saved_trees: Variant = data.get("unlocked_skill_trees", [])
	if saved_trees is Array:
		for tree_id: Variant in saved_trees:
			unlocked_skill_trees.append(str(tree_id))

	current_world_scene = str(data.get("current_world_scene", "res://scenes/world/test_hub.tscn"))
	defeated_encounter_ids.clear()
	var saved_encounters: Variant = data.get("defeated_encounter_ids", [])
	if saved_encounters is Array:
		for enc_id: Variant in saved_encounters:
			defeated_encounter_ids.append(str(enc_id))

	difficulty = int(data.get("difficulty", int(Difficulty.NORMAL))) as Difficulty
	difficulty_timing_scale = float(data.get("difficulty_timing_scale", 1.0))
	difficulty_damage_scale = float(data.get("difficulty_damage_scale", 1.0))
	consecutive_escapes = maxi(0, int(data.get("consecutive_escapes", 0)))
	party_changed.emit()
	party_vitals_changed.emit()
	inventory_changed.emit("")
	escape_streak_changed.emit(consecutive_escapes)

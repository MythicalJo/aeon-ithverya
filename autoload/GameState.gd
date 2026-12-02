extends Node

## Tracks recruited roster, capped active battle party (main hero locked at slot 0),
## locked allies, inventory, unlocked skill trees, dialogue/party-menu/battle state,
## and decoupled scene transitions between Exploration and Combat.

signal dialogue_state_changed(in_dialogue: bool)
signal party_menu_state_changed(in_party_menu: bool)
signal pause_state_changed(paused: bool)
signal dialogue_requested(speaker: String, lines: Array[String])
signal dialogue_tree_requested(dialogue_id: String, start_node: String)
signal party_changed()
signal overworld_lead_changed(lead_index: int)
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
signal game_saved(slot: int, success: bool)
signal game_loaded(slot: int, success: bool)
signal chapter_route_selected(route_key: String, route_id: String, scene_path: String)
signal toast_requested(message: String, accent_color: Color)

enum Difficulty { EASY, NORMAL, HARD }

const DEBUG_OVERLAY_SCENE := preload("res://scenes/ui/debug_overlay.tscn")
const PAUSE_MENU_SCENE_PATH := "res://scenes/ui/pause_menu.tscn"
const BATTLE_ARENA_SCENE_PATH := "res://scenes/combat/battle_arena.tscn"
const HERO_RESOURCE_PATH := "res://data/characters/hero_1.tres"
const CHARACTER_DATA_DIR := "res://data/characters/"
const SAVE_FORMAT_VERSION := 2
const LEGACY_CHARACTER_ID_MAP := {
	"hero": "hero_1",
	"ally_a": "hero_5",
	"ally_b": "hero_4",
	"hero_6a": "hero_5",
	"hero_6b": "hero_4",
	"ally_c": "hero_3",
	"ally_d": "hero_2",
	"ally_e": "hero_4",
}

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

var is_paused: bool = false:
	set(value):
		if is_paused == value:
			return
		is_paused = value
		pause_state_changed.emit(is_paused)

@export_group("Party & Roster")
@export_range(1, 6, 1) var max_active_party_size: int = 3
@export var starting_roster_paths: Array[String] = [
	"res://data/characters/hero_1.tres",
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

@export_group("Save & Chapter Routing")
@export_file("*.json") var chapter_routes_path: String = "res://data/chapter_routes.json"
@export_file("*.tscn") var default_hub_scene_path: String = "res://scenes/world/test_hub.tscn"
@export var save_file_prefix: String = "user://save_slot_"
@export_range(1, 10, 1) var default_save_slot: int = 1

var is_in_battle: bool = false
var difficulty: Difficulty = Difficulty.NORMAL
var difficulty_timing_scale: float = 1.0
var difficulty_damage_scale: float = 1.0
var consecutive_escapes: int = 0
var can_escape: bool = true
var encounter_escape_multiplier: float = 1.0
var recruited_roster: Array[CharacterData] = []
var active_party: Array[CharacterData] = []
var overworld_lead_index: int = 0:
	set(value):
		var max_idx: int = maxi(0, active_party.size() - 1)
		var clamped: int = clampi(value, 0, max_idx)
		if overworld_lead_index == clamped:
			return
		overworld_lead_index = clamped
		overworld_lead_changed.emit(overworld_lead_index)
var party_vitals: Dictionary = {}
var hero_levels: Dictionary = {}
var hero_stat_bonuses: Dictionary = {}
var unlocked_skills: Dictionary = {}
var unlocked_secondary_attacks: Dictionary = {}
var equipped_skills: Dictionary = {}
var locked_allies: Array[String] = []
var inventory: Array[String] = []
var unlocked_skill_trees: Array[String] = []
var current_world_scene: String = "res://scenes/world/test_hub.tscn"
var current_scene_path: String = "res://scenes/world/test_hub.tscn"
var player_position: Vector2 = Vector2.ZERO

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
var _pause_menu: CanvasLayer = null
var _name_token_regex: RegEx = null


func _ready() -> void:
	_initialize_starting_roster()
	_mount_debug_overlay()
	_mount_pause_menu()


func _process(delta: float) -> void:
	if encounter_grace_timer > 0.0:
		encounter_grace_timer = maxf(0.0, encounter_grace_timer - delta)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_battle") and not is_in_battle and not is_paused and not is_in_dialogue:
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

	_clamp_overworld_lead_index()


func _clamp_overworld_lead_index() -> void:
	overworld_lead_index = clampi(overworld_lead_index, 0, maxi(0, active_party.size() - 1))


func get_overworld_order() -> Array[CharacterData]:
	var ordered: Array[CharacterData] = []
	if active_party.is_empty():
		return ordered
	var lead_idx: int = clampi(overworld_lead_index, 0, active_party.size() - 1)
	if active_party[lead_idx] != null:
		ordered.append(active_party[lead_idx])
	for i: int in range(active_party.size()):
		if i == lead_idx:
			continue
		if active_party[i] != null:
			ordered.append(active_party[i])
	return ordered


func cycle_overworld_lead(step: int = 1) -> int:
	if active_party.size() <= 1:
		overworld_lead_index = 0
		return overworld_lead_index
	var count: int = active_party.size()
	overworld_lead_index = (overworld_lead_index + step + count) % count
	party_changed.emit()
	return overworld_lead_index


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
		var stats: Dictionary = get_hero_effective_stats(char_data.character_id)
		party_vitals[char_data.character_id] = {
			"hp": int(stats.get("max_hp", char_data.base_max_hp)),
			"sp": int(stats.get("max_sp", char_data.base_max_sp)),
		}


func get_vitals(char_data: CharacterData) -> Dictionary:
	if char_data == null:
		return {"hp": 0, "sp": 0}
	_ensure_character_vitals(char_data)
	var stats: Dictionary = get_hero_effective_stats(char_data.character_id)
	var eff_max_hp: int = maxi(1, int(stats.get("max_hp", char_data.base_max_hp)))
	var eff_max_sp: int = maxi(0, int(stats.get("max_sp", char_data.base_max_sp)))
	var raw: Dictionary = party_vitals.get(char_data.character_id, {}) as Dictionary
	return {
		"hp": clampi(int(raw.get("hp", eff_max_hp)), 0, eff_max_hp),
		"sp": clampi(int(raw.get("sp", eff_max_sp)), 0, eff_max_sp),
	}


func set_vitals(character_id: String, hp: int, sp: int) -> void:
	if character_id.is_empty():
		return
	var char_data: CharacterData = _find_in_roster(character_id)
	var clamped_hp: int = maxi(0, hp)
	var clamped_sp: int = maxi(0, sp)
	if char_data != null:
		var stats: Dictionary = get_hero_effective_stats(char_data.character_id)
		var eff_max_hp: int = maxi(1, int(stats.get("max_hp", char_data.base_max_hp)))
		var eff_max_sp: int = maxi(0, int(stats.get("max_sp", char_data.base_max_sp)))
		clamped_hp = clampi(hp, 0, eff_max_hp)
		clamped_sp = clampi(sp, 0, eff_max_sp)
	party_vitals[character_id] = {
		"hp": clamped_hp,
		"sp": clamped_sp,
	}
	party_vitals_changed.emit()


func heal_all_party() -> void:
	for member: CharacterData in recruited_roster:
		if member == null or member.character_id.is_empty():
			continue
		var stats: Dictionary = get_hero_effective_stats(member.character_id)
		party_vitals[member.character_id] = {
			"hp": maxi(1, int(stats.get("max_hp", member.base_max_hp))),
			"sp": maxi(0, int(stats.get("max_sp", member.base_max_sp))),
		}
	party_vitals_changed.emit()
	party_healed.emit()


func _find_character_data(hero_id: String) -> CharacterData:
	var roster_match: CharacterData = _find_in_roster(hero_id)
	if roster_match != null:
		return roster_match
	var resolved_path: String = _resolve_character_path(hero_id)
	if not resolved_path.is_empty() and ResourceLoader.exists(resolved_path):
		var loaded: Resource = ResourceLoader.load(resolved_path)
		if loaded is CharacterData:
			return loaded as CharacterData
	return null


func get_hero_level(hero_id: String) -> int:
	var char_data: CharacterData = _find_character_data(hero_id)
	var key: String = char_data.character_id if char_data != null else normalize_character_id(hero_id)
	if key.is_empty():
		return 1
	return maxi(1, int(hero_levels.get(key, 1)))


func get_hero_effective_stats(hero_id: String) -> Dictionary:
	var char_data: CharacterData = _find_character_data(hero_id)
	if char_data == null:
		return {
			"max_hp": 50,
			"max_sp": 20,
			"pow": 12,
			"def": 10,
			"speed": 20,
			"luck": 10,
		}
	var bonus_var: Variant = hero_stat_bonuses.get(char_data.character_id, {})
	var bonus: Dictionary = bonus_var as Dictionary if bonus_var is Dictionary else {}
	return {
		"max_hp": maxi(1, char_data.base_max_hp + int(bonus.get("max_hp", 0))),
		"max_sp": maxi(0, char_data.base_max_sp + int(bonus.get("max_sp", 0))),
		"pow": maxi(1, char_data.base_pow + int(bonus.get("pow", 0))),
		"def": maxi(1, char_data.base_def + int(bonus.get("def", 0))),
		"speed": maxi(1, char_data.base_speed + int(bonus.get("speed", 0))),
		"luck": maxi(1, char_data.base_luck + int(bonus.get("luck", 0))),
	}


func get_unlocked_skills(hero_id: String) -> Array[AttackData]:
	var result: Array[AttackData] = []
	var char_data: CharacterData = _find_character_data(hero_id)
	if char_data == null:
		return result

	var seen: Dictionary = {}
	var hero_level: int = get_hero_level(char_data.character_id)

	# 1. Starting skills assigned in CharacterData Inspector
	for skill: AttackData in char_data.starting_skills:
		if skill == null:
			continue
		if not skill.required_power_tag.is_empty() and not char_data.power_tags.has(skill.required_power_tag):
			continue
		var key: String = skill.resource_path if not skill.resource_path.is_empty() else skill.move_name
		if not seen.has(key):
			seen[key] = true
			result.append(skill)

	# 2. Data-driven skill_learnset entries whose level, power_tag, and story flag gates are met
	for entry: SkillUnlockEntry in char_data.skill_learnset:
		if entry == null or entry.skill == null:
			continue
		if hero_level < entry.required_level:
			continue
		if not entry.required_power_tag.is_empty() and not char_data.power_tags.has(entry.required_power_tag):
			continue
		if not entry.required_flag.is_empty() and not bool(FlagManager.get_flag(entry.required_flag, false)):
			continue
		if not entry.skill.required_power_tag.is_empty() and not char_data.power_tags.has(entry.skill.required_power_tag):
			continue
		var key: String = entry.skill.resource_path if not entry.skill.resource_path.is_empty() else entry.skill.move_name
		if not seen.has(key):
			seen[key] = true
			result.append(entry.skill)

	# 3. Runtime-persisted explicit skill unlocks (for Phase 3B skill point unlocks / saves)
	var extra_var: Variant = unlocked_skills.get(char_data.character_id, [])
	if extra_var is Array:
		for path_var: Variant in extra_var:
			var skill_path: String = str(path_var)
			if skill_path.is_empty() or seen.has(skill_path) or not ResourceLoader.exists(skill_path):
				continue
			var loaded: Resource = ResourceLoader.load(skill_path)
			if loaded is AttackData:
				var extra_skill: AttackData = loaded as AttackData
				if not extra_skill.required_power_tag.is_empty() and not char_data.power_tags.has(extra_skill.required_power_tag):
					continue
				seen[skill_path] = true
				result.append(extra_skill)

	return result


func is_secondary_attack_unlocked(hero_id: String) -> bool:
	var char_data: CharacterData = _find_character_data(hero_id)
	var canon_id: String = char_data.character_id if char_data != null else normalize_character_id(hero_id)
	if unlocked_secondary_attacks.has(canon_id):
		return bool(unlocked_secondary_attacks[canon_id])
	return char_data != null and char_data.secondary_attack_unlocked_by_default


func unlock_secondary_attack(hero_id: String) -> void:
	var char_data: CharacterData = _find_character_data(hero_id)
	var canon_id: String = char_data.character_id if char_data != null else normalize_character_id(hero_id)
	if not canon_id.is_empty():
		unlocked_secondary_attacks[canon_id] = true


func _mount_debug_overlay() -> void:
	if _debug_overlay != null:
		return
	if DEBUG_OVERLAY_SCENE != null:
		_debug_overlay = DEBUG_OVERLAY_SCENE.instantiate() as CanvasLayer
		if _debug_overlay != null:
			add_child(_debug_overlay)


func _mount_pause_menu() -> void:
	if _pause_menu != null:
		return
	if ResourceLoader.exists(PAUSE_MENU_SCENE_PATH):
		var packed: Resource = ResourceLoader.load(PAUSE_MENU_SCENE_PATH)
		if packed is PackedScene:
			_pause_menu = (packed as PackedScene).instantiate() as CanvasLayer
			if _pause_menu != null:
				add_child(_pause_menu)


func show_toast(message: String, accent_color: Color = Color(1.0, 0.90, 0.45, 1.0)) -> void:
	toast_requested.emit(message, accent_color)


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
		_clamp_overworld_lead_index()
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
	var normalized: String = normalize_character_id(character_id)
	for member: CharacterData in recruited_roster:
		if member == null:
			continue
		if member.character_id == character_id or member.character_id == normalized:
			return member
		if not member.resource_path.is_empty() and member.resource_path.get_file().get_basename() == normalized:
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


func normalize_character_id(character_id: String) -> String:
	var trimmed: String = character_id.strip_edges()
	if trimmed.is_empty():
		return ""
	if LEGACY_CHARACTER_ID_MAP.has(trimmed):
		return str(LEGACY_CHARACTER_ID_MAP[trimmed])
	return trimmed


func get_character_name(character_id: String) -> String:
	var normalized_id: String = normalize_character_id(character_id)
	if normalized_id.is_empty():
		return ""
	var roster_match: CharacterData = _find_in_roster(normalized_id)
	if roster_match != null and not roster_match.display_name.is_empty():
		return roster_match.display_name
	var resolved_path: String = _resolve_character_path(normalized_id)
	if not resolved_path.is_empty() and ResourceLoader.exists(resolved_path):
		var loaded: Resource = ResourceLoader.load(resolved_path)
		if loaded is CharacterData:
			var char_data: CharacterData = loaded as CharacterData
			if not char_data.display_name.is_empty():
				return char_data.display_name
	return normalized_id


func resolve_name_tokens(raw_text: String) -> String:
	if raw_text.is_empty() or not raw_text.contains("{name:"):
		return raw_text
	if _name_token_regex == null:
		_name_token_regex = RegEx.new()
		_name_token_regex.compile("\\{name:([a-zA-Z0-9_]+)\\}")
	var result: String = raw_text
	var matches: Array[RegExMatch] = _name_token_regex.search_all(raw_text)
	for i: int in range(matches.size() - 1, -1, -1):
		var m: RegExMatch = matches[i]
		var char_id: String = m.get_string(1)
		var display: String = get_character_name(char_id)
		result = result.substr(0, m.get_start()) + display + result.substr(m.get_end())
	return result


func _resolve_character_path(path_or_id: String) -> String:
	var trimmed: String = path_or_id.strip_edges()
	if trimmed.is_empty():
		return ""
	if trimmed.begins_with("res://"):
		var base_id: String = trimmed.get_file().get_basename()
		if LEGACY_CHARACTER_ID_MAP.has(base_id):
			return CHARACTER_DATA_DIR + str(LEGACY_CHARACTER_ID_MAP[base_id]) + ".tres"
		return trimmed
	if trimmed.ends_with(".tres"):
		var base_id: String = trimmed.get_basename()
		if LEGACY_CHARACTER_ID_MAP.has(base_id):
			return CHARACTER_DATA_DIR + str(LEGACY_CHARACTER_ID_MAP[base_id]) + ".tres"
		return CHARACTER_DATA_DIR + trimmed
	var normalized: String = normalize_character_id(trimmed)
	return CHARACTER_DATA_DIR + normalized + ".tres"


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
	return (
		not is_in_battle
		and not is_in_dialogue
		and not is_in_party_menu
		and not is_paused
		and encounter_grace_timer <= 0.0
	)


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
	is_paused = false
	is_in_battle = true
	current_encounter = encounter_data.duplicate(true)
	last_encounter_enemy_id = str(current_encounter.get("encounter_id", ""))
	can_escape = bool(current_encounter.get("can_escape", true))
	encounter_escape_multiplier = maxf(0.1, float(current_encounter.get("encounter_escape_multiplier", 1.0)))
	return_scene_path = from_scene if from_scene != "" else current_world_scene
	if save_player_pos:
		return_player_position = player_pos
		player_position = player_pos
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


func apply_difficulty_preset(new_difficulty: Difficulty, timing_scale: float, damage_scale: float) -> void:
	difficulty = new_difficulty
	difficulty_timing_scale = maxf(0.25, timing_scale)
	difficulty_damage_scale = maxf(0.1, damage_scale)
	difficulty_changed.emit(difficulty_timing_scale, difficulty_damage_scale)


func get_difficulty_name() -> String:
	match difficulty:
		Difficulty.EASY:
			return "Easy"
		Difficulty.HARD:
			return "Hard"
		_:
			return "Normal"


func transition_to_scene(scene_path: String) -> Error:
	scene_transition_requested.emit(scene_path)
	return get_tree().change_scene_to_file(scene_path)


func transition_to_world_scene(scene_path: String, clear_saved_position: bool = true) -> Error:
	if scene_path.is_empty() or not ResourceLoader.exists(scene_path):
		push_warning("GameState: Target world scene not found: '%s'" % scene_path)
		return ERR_FILE_NOT_FOUND
	is_in_dialogue = false
	is_in_party_menu = false
	is_paused = false
	is_in_battle = false
	if clear_saved_position:
		has_return_position = false
	current_world_scene = scene_path
	current_scene_path = scene_path
	return transition_to_scene(scene_path)


func load_next_chapter(route_key: String) -> bool:
	if route_key.is_empty():
		push_warning("GameState: load_next_chapter called with empty route_key")
		return false
	if not FileAccess.file_exists(chapter_routes_path):
		push_warning("GameState: Chapter routes file not found at '%s'" % chapter_routes_path)
		return false

	var file := FileAccess.open(chapter_routes_path, FileAccess.READ)
	if file == null:
		push_warning("GameState: Failed to open chapter routes file at '%s'" % chapter_routes_path)
		return false
	var raw_text: String = file.get_as_text()
	file.close()

	var parsed: Variant = JSON.parse_string(raw_text)
	if not (parsed is Dictionary):
		push_warning("GameState: Invalid JSON root in '%s'" % chapter_routes_path)
		return false

	var routes_root: Dictionary = parsed as Dictionary
	if not routes_root.has(route_key):
		push_warning("GameState: Route key '%s' not found in '%s'" % [route_key, chapter_routes_path])
		return false

	var route_list_var: Variant = routes_root[route_key]
	var route_entries: Array = []
	if route_list_var is Array:
		route_entries = route_list_var as Array
	elif route_list_var is Dictionary and (route_list_var as Dictionary).has("routes"):
		var nested: Variant = (route_list_var as Dictionary).get("routes", [])
		if nested is Array:
			route_entries = nested as Array

	for entry_var: Variant in route_entries:
		if not (entry_var is Dictionary):
			continue
		var entry: Dictionary = entry_var as Dictionary
		var conds_var: Variant = entry.get("conditions", [])
		var conditions: Array = conds_var as Array if conds_var is Array else []
		if not FlagManager.evaluate_conditions(conditions):
			continue

		var target_scene: String = str(entry.get("scene_path", entry.get("scene", "")))
		var route_id: String = str(entry.get("id", ""))
		if target_scene.is_empty() or not ResourceLoader.exists(target_scene):
			push_warning("GameState: Matched route '%s' has invalid scene path '%s'" % [route_id, target_scene])
			return false

		is_in_dialogue = false
		is_in_party_menu = false
		is_paused = false
		is_in_battle = false
		has_return_position = false
		current_world_scene = target_scene
		current_scene_path = target_scene
		chapter_route_selected.emit(route_key, route_id, target_scene)
		call_deferred("transition_to_scene", target_scene)
		return true

	push_warning("GameState: No matching route condition found for route_key '%s'" % route_key)
	return false


func reset_for_new_run() -> void:
	is_in_dialogue = false
	is_in_party_menu = false
	is_paused = false
	is_in_battle = false
	has_return_position = false
	return_player_position = Vector2.ZERO
	player_position = Vector2.ZERO
	current_encounter.clear()
	last_encounter_enemy_id = ""
	stunned_enemy_timers.clear()
	defeated_encounter_ids.clear()
	encounter_grace_timer = 0.0
	last_battle_result = ""
	consecutive_escapes = 0
	recruited_roster.clear()
	active_party.clear()
	overworld_lead_index = 0
	party_vitals.clear()
	hero_levels.clear()
	hero_stat_bonuses.clear()
	unlocked_skills.clear()
	unlocked_secondary_attacks.clear()
	equipped_skills.clear()
	locked_allies.clear()
	inventory.clear()
	unlocked_skill_trees.clear()

	FlagManager.reset_to_defaults()
	BondManager.reset_to_defaults()
	CalendarManager.reset_to_defaults()
	_initialize_starting_roster()
	party_vitals_changed.emit()
	inventory_changed.emit("")
	escape_streak_changed.emit(consecutive_escapes)

	current_world_scene = default_hub_scene_path
	current_scene_path = default_hub_scene_path
	return_scene_path = default_hub_scene_path
	call_deferred("transition_to_scene", default_hub_scene_path)


func get_save_path(slot: int = 1) -> String:
	return "%s%d.json" % [save_file_prefix, maxi(1, slot)]


func has_save_file(slot: int = 1) -> bool:
	return FileAccess.file_exists(get_save_path(slot))


func _capture_live_world_state() -> void:
	var scene_tree: SceneTree = get_tree()
	if scene_tree != null:
		var current_scene: Node = scene_tree.current_scene
		if current_scene != null and not current_scene.scene_file_path.is_empty():
			if current_scene.scene_file_path != BATTLE_ARENA_SCENE_PATH:
				current_world_scene = current_scene.scene_file_path
				current_scene_path = current_scene.scene_file_path
		var player_node: Node = scene_tree.get_first_node_in_group("player")
		if player_node is Node2D:
			player_position = (player_node as Node2D).global_position
	if current_scene_path.is_empty():
		current_scene_path = current_world_scene if not current_world_scene.is_empty() else default_hub_scene_path


func save_game(slot: int = 1) -> bool:
	_capture_live_world_state()
	var save_payload: Dictionary = {
		"version": SAVE_FORMAT_VERSION,
		"saved_at_unix": int(Time.get_unix_time_from_system()),
		"flags": FlagManager.serialize(),
		"calendar": CalendarManager.serialize(),
		"bonds": BondManager.serialize(),
		"game_state": serialize(),
	}

	var path: String = get_save_path(slot)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("GameState: Failed to open save file '%s' (err %d)" % [path, FileAccess.get_open_error()])
		game_saved.emit(slot, false)
		return false
	file.store_string(JSON.stringify(save_payload, "\t"))
	file.close()
	game_saved.emit(slot, true)
	return true


func load_game(slot: int = 1) -> bool:
	var path: String = get_save_path(slot)
	if not FileAccess.file_exists(path):
		game_loaded.emit(slot, false)
		return false

	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("GameState: Failed to read save file '%s' (err %d)" % [path, FileAccess.get_open_error()])
		game_loaded.emit(slot, false)
		return false
	var raw_text: String = file.get_as_text()
	file.close()

	var parsed: Variant = JSON.parse_string(raw_text)
	if not (parsed is Dictionary):
		push_warning("GameState: Corrupted save JSON in '%s'" % path)
		game_loaded.emit(slot, false)
		return false

	var save_payload: Dictionary = parsed as Dictionary
	var flags_data: Dictionary = save_payload.get("flags", {}) as Dictionary if save_payload.get("flags") is Dictionary else {}
	var calendar_data: Dictionary = save_payload.get("calendar", {}) as Dictionary if save_payload.get("calendar") is Dictionary else {}
	var bonds_data: Dictionary = save_payload.get("bonds", {}) as Dictionary if save_payload.get("bonds") is Dictionary else {}
	var gs_data: Dictionary = save_payload.get("game_state", {}) as Dictionary if save_payload.get("game_state") is Dictionary else {}

	is_in_dialogue = false
	is_in_party_menu = false
	is_paused = false
	is_in_battle = false
	stunned_enemy_timers.clear()
	encounter_grace_timer = 0.0

	FlagManager.deserialize(flags_data)
	var saved_ally_choice: String = str(FlagManager.get_flag("choice_ch1_ally", ""))
	if LEGACY_CHARACTER_ID_MAP.has(saved_ally_choice):
		FlagManager.set_flag("choice_ch1_ally", str(LEGACY_CHARACTER_ID_MAP[saved_ally_choice]))
	BondManager.deserialize(bonds_data)
	CalendarManager.deserialize(calendar_data)
	deserialize(gs_data)

	var target_scene: String = current_scene_path
	if target_scene.is_empty() or not ResourceLoader.exists(target_scene):
		target_scene = default_hub_scene_path
		current_scene_path = target_scene
		current_world_scene = target_scene

	return_scene_path = target_scene
	return_player_position = player_position
	has_return_position = true

	game_loaded.emit(slot, true)
	call_deferred("transition_to_scene", target_scene)
	return true


func serialize() -> Dictionary:
	_capture_live_world_state()
	return {
		"recruited_roster": _serialize_character_list(recruited_roster),
		"active_party": _serialize_character_list(active_party),
		"overworld_lead_index": overworld_lead_index,
		"locked_allies": locked_allies.duplicate(),
		"party_vitals": party_vitals.duplicate(true),
		"hero_levels": hero_levels.duplicate(true),
		"hero_stat_bonuses": hero_stat_bonuses.duplicate(true),
		"unlocked_skills": unlocked_skills.duplicate(true),
		"unlocked_secondary_attacks": unlocked_secondary_attacks.duplicate(true),
		"equipped_skills": equipped_skills.duplicate(true),
		"inventory": inventory.duplicate(),
		"unlocked_skill_trees": unlocked_skill_trees.duplicate(),
		"defeated_encounter_ids": defeated_encounter_ids.duplicate(),
		"consecutive_escapes": consecutive_escapes,
		"difficulty": int(difficulty),
		"difficulty_timing_scale": difficulty_timing_scale,
		"difficulty_damage_scale": difficulty_damage_scale,
		"current_scene_path": current_scene_path,
		"current_world_scene": current_world_scene,
		"player_position": {
			"x": player_position.x,
			"y": player_position.y,
		},
	}


func deserialize(data: Dictionary) -> void:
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
	overworld_lead_index = int(data.get("overworld_lead_index", 0))

	hero_levels.clear()
	var saved_levels: Variant = data.get("hero_levels", {})
	if saved_levels is Dictionary:
		for lv_key: Variant in (saved_levels as Dictionary).keys():
			hero_levels[normalize_character_id(str(lv_key))] = maxi(1, int((saved_levels as Dictionary)[lv_key]))

	hero_stat_bonuses.clear()
	var saved_bonuses: Variant = data.get("hero_stat_bonuses", {})
	if saved_bonuses is Dictionary:
		for b_key: Variant in (saved_bonuses as Dictionary).keys():
			var b_val: Variant = (saved_bonuses as Dictionary)[b_key]
			if b_val is Dictionary:
				hero_stat_bonuses[normalize_character_id(str(b_key))] = (b_val as Dictionary).duplicate(true)

	unlocked_skills.clear()
	var saved_unlocked_skills: Variant = data.get("unlocked_skills", {})
	if saved_unlocked_skills is Dictionary:
		for sk_key: Variant in (saved_unlocked_skills as Dictionary).keys():
			var sk_val: Variant = (saved_unlocked_skills as Dictionary)[sk_key]
			if sk_val is Array:
				var cleaned_paths: Array[String] = []
				for p: Variant in sk_val:
					var spath: String = str(p)
					if not spath.is_empty():
						cleaned_paths.append(spath)
				unlocked_skills[normalize_character_id(str(sk_key))] = cleaned_paths

	unlocked_secondary_attacks.clear()
	var saved_sec_atks: Variant = data.get("unlocked_secondary_attacks", {})
	if saved_sec_atks is Dictionary:
		for sec_key: Variant in (saved_sec_atks as Dictionary).keys():
			unlocked_secondary_attacks[normalize_character_id(str(sec_key))] = bool((saved_sec_atks as Dictionary)[sec_key])

	equipped_skills.clear()
	var saved_equipped_skills: Variant = data.get("equipped_skills", {})
	if saved_equipped_skills is Dictionary:
		for eq_key: Variant in (saved_equipped_skills as Dictionary).keys():
			var eq_val: Variant = (saved_equipped_skills as Dictionary)[eq_key]
			if eq_val is Array:
				var cleaned_eq: Array[String] = []
				for p: Variant in eq_val:
					var epath: String = str(p)
					if not epath.is_empty():
						cleaned_eq.append(epath)
				equipped_skills[normalize_character_id(str(eq_key))] = cleaned_eq

	party_vitals.clear()
	var saved_vitals: Variant = data.get("party_vitals", {})
	if saved_vitals is Dictionary:
		for char_id_var: Variant in (saved_vitals as Dictionary).keys():
			var char_id: String = normalize_character_id(str(char_id_var))
			var entry_var: Variant = (saved_vitals as Dictionary)[char_id_var]
			if entry_var is Dictionary:
				var entry: Dictionary = entry_var as Dictionary
				var char_data: CharacterData = _find_in_roster(char_id)
				var stats: Dictionary = get_hero_effective_stats(char_data.character_id) if char_data != null else {"max_hp": 50, "max_sp": 20}
				var eff_max_hp: int = maxi(1, int(stats.get("max_hp", 50)))
				var eff_max_sp: int = maxi(0, int(stats.get("max_sp", 20)))
				var raw_hp: int = int(entry.get("hp", eff_max_hp))
				var raw_sp: int = int(entry.get("sp", eff_max_sp))
				if char_data != null:
					raw_hp = clampi(raw_hp, 0, eff_max_hp)
					raw_sp = clampi(raw_sp, 0, eff_max_sp)
				party_vitals[char_id] = {
					"hp": maxi(0, raw_hp),
					"sp": maxi(0, raw_sp),
				}
	for member: CharacterData in recruited_roster:
		_ensure_character_vitals(member)

	locked_allies.clear()
	var saved_locked: Variant = data.get("locked_allies", [])
	if saved_locked is Array:
		for ally_id: Variant in saved_locked:
			var normalized_locked: String = normalize_character_id(str(ally_id))
			if not normalized_locked.is_empty() and not locked_allies.has(normalized_locked):
				locked_allies.append(normalized_locked)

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

	var loaded_scene: String = str(data.get("current_scene_path", data.get("current_world_scene", default_hub_scene_path)))
	if loaded_scene.is_empty():
		loaded_scene = default_hub_scene_path
	current_scene_path = loaded_scene
	current_world_scene = loaded_scene

	var saved_pos: Variant = data.get("player_position", null)
	if saved_pos is Dictionary:
		var pos_dict: Dictionary = saved_pos as Dictionary
		player_position = Vector2(float(pos_dict.get("x", 0.0)), float(pos_dict.get("y", 0.0)))
	elif saved_pos is Array and (saved_pos as Array).size() >= 2:
		var pos_arr: Array = saved_pos as Array
		player_position = Vector2(float(pos_arr[0]), float(pos_arr[1]))
	else:
		player_position = Vector2.ZERO

	defeated_encounter_ids.clear()
	var saved_encounters: Variant = data.get("defeated_encounter_ids", [])
	if saved_encounters is Array:
		for enc_id: Variant in saved_encounters:
			defeated_encounter_ids.append(str(enc_id))

	var diff_int: int = clampi(int(data.get("difficulty", int(Difficulty.NORMAL))), int(Difficulty.EASY), int(Difficulty.HARD))
	difficulty = diff_int as Difficulty
	difficulty_timing_scale = maxf(0.25, float(data.get("difficulty_timing_scale", normal_timing_scale)))
	difficulty_damage_scale = maxf(0.1, float(data.get("difficulty_damage_scale", normal_damage_scale)))
	consecutive_escapes = maxi(0, int(data.get("consecutive_escapes", 0)))

	party_changed.emit()
	party_vitals_changed.emit()
	inventory_changed.emit("")
	escape_streak_changed.emit(consecutive_escapes)
	difficulty_changed.emit(difficulty_timing_scale, difficulty_damage_scale)


func to_dict() -> Dictionary:
	return serialize()


func from_dict(data: Dictionary) -> void:
	deserialize(data)

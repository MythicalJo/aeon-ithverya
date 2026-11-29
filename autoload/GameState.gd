extends Node

## Tracks active party, inventory, unlocked skill trees, dialogue/battle state,
## and decoupled scene transitions between Exploration and Combat.

signal dialogue_state_changed(in_dialogue: bool)
signal dialogue_requested(speaker: String, lines: Array[String])
signal scene_transition_requested(scene_path: String)
signal battle_started(encounter_data: Dictionary)
signal battle_ended(result: String, encounter_data: Dictionary)
signal difficulty_changed(timing_scale: float, damage_scale: float)

enum Difficulty { EASY, NORMAL, HARD }

const DEBUG_OVERLAY_SCENE := preload("res://scenes/ui/debug_overlay.tscn")
const BATTLE_ARENA_SCENE_PATH := "res://scenes/combat/battle_arena.tscn"

var is_in_dialogue: bool = false:
	set(value):
		if is_in_dialogue == value:
			return
		is_in_dialogue = value
		dialogue_state_changed.emit(is_in_dialogue)

@export_group("Difficulty Scaling")
@export_range(0.25, 2.5, 0.05) var easy_timing_scale: float = 1.3
@export_range(0.25, 2.5, 0.05) var easy_damage_scale: float = 0.8
@export_range(0.25, 2.5, 0.05) var normal_timing_scale: float = 1.0
@export_range(0.25, 2.5, 0.05) var normal_damage_scale: float = 1.0
@export_range(0.25, 2.5, 0.05) var hard_timing_scale: float = 0.75
@export_range(0.25, 2.5, 0.05) var hard_damage_scale: float = 1.25

var is_in_battle: bool = false
var difficulty: Difficulty = Difficulty.NORMAL
var difficulty_timing_scale: float = 1.0
var difficulty_damage_scale: float = 1.0
var active_party: Array[String] = ["protagonist"]
var inventory: Dictionary = {}
var unlocked_skill_trees: Array[String] = []
var current_world_scene: String = "res://scenes/world/test_hub.tscn"

# Battle transition & return state
var return_scene_path: String = "res://scenes/world/test_hub.tscn"
var return_player_position: Vector2 = Vector2.ZERO
var has_return_position: bool = false
var current_encounter: Dictionary = {}
var defeated_encounter_ids: Array[String] = []
var encounter_grace_timer: float = 0.0
var last_battle_result: String = ""

var _debug_overlay: CanvasLayer = null


func _ready() -> void:
	_mount_debug_overlay()


func _process(delta: float) -> void:
	if encounter_grace_timer > 0.0:
		encounter_grace_timer = maxf(0.0, encounter_grace_timer - delta)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_battle") and not is_in_battle:
		get_viewport().set_input_as_handled()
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


func _mount_debug_overlay() -> void:
	if _debug_overlay != null:
		return
	if DEBUG_OVERLAY_SCENE != null:
		_debug_overlay = DEBUG_OVERLAY_SCENE.instantiate() as CanvasLayer
		if _debug_overlay != null:
			add_child(_debug_overlay)


func start_dialogue(speaker: String, lines: Array[String]) -> void:
	if lines.is_empty():
		return
	is_in_dialogue = true
	dialogue_requested.emit(speaker, lines)


func end_dialogue() -> void:
	is_in_dialogue = false


func can_trigger_encounter() -> bool:
	return not is_in_battle and not is_in_dialogue and encounter_grace_timer <= 0.0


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
	is_in_battle = true
	current_encounter = encounter_data.duplicate(true)
	return_scene_path = from_scene if from_scene != "" else current_world_scene
	if save_player_pos:
		return_player_position = player_pos
		has_return_position = true
	battle_started.emit(current_encounter)
	call_deferred("transition_to_scene", BATTLE_ARENA_SCENE_PATH)


func end_battle(result: String) -> void:
	if not is_in_battle:
		return
	last_battle_result = result
	var finished_encounter: Dictionary = current_encounter.duplicate(true)
	var enc_id: String = str(finished_encounter.get("encounter_id", ""))
	if result == "victory" and enc_id != "" and not defeated_encounter_ids.has(enc_id):
		defeated_encounter_ids.append(enc_id)

	is_in_battle = false
	is_in_dialogue = false
	encounter_grace_timer = 1.5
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
		"active_party": active_party.duplicate(),
		"inventory": inventory.duplicate(true),
		"unlocked_skill_trees": unlocked_skill_trees.duplicate(),
		"current_world_scene": current_world_scene,
		"defeated_encounter_ids": defeated_encounter_ids.duplicate(),
		"difficulty": int(difficulty),
		"difficulty_timing_scale": difficulty_timing_scale,
		"difficulty_damage_scale": difficulty_damage_scale,
	}


func from_dict(data: Dictionary) -> void:
	active_party.clear()
	for member: Variant in data.get("active_party", ["protagonist"]):
		active_party.append(str(member))
	inventory = (data.get("inventory", {}) as Dictionary).duplicate(true)
	unlocked_skill_trees.clear()
	for tree_id: Variant in data.get("unlocked_skill_trees", []):
		unlocked_skill_trees.append(str(tree_id))
	current_world_scene = str(data.get("current_world_scene", "res://scenes/world/test_hub.tscn"))
	defeated_encounter_ids.clear()
	for enc_id: Variant in data.get("defeated_encounter_ids", []):
		defeated_encounter_ids.append(str(enc_id))
	difficulty = int(data.get("difficulty", int(Difficulty.NORMAL))) as Difficulty
	difficulty_timing_scale = float(data.get("difficulty_timing_scale", 1.0))
	difficulty_damage_scale = float(data.get("difficulty_damage_scale", 1.0))

extends Node

## Tracks active party, inventory, unlocked skill trees, dialogue lock state, and scene transitions.

signal dialogue_state_changed(in_dialogue: bool)
signal dialogue_requested(speaker: String, lines: Array[String])
signal scene_transition_requested(scene_path: String)

const DEBUG_OVERLAY_SCENE := preload("res://scenes/ui/debug_overlay.tscn")

var is_in_dialogue: bool = false:
	set(value):
		if is_in_dialogue == value:
			return
		is_in_dialogue = value
		dialogue_state_changed.emit(is_in_dialogue)

var active_party: Array[String] = ["protagonist"]
var inventory: Dictionary = {}
var unlocked_skill_trees: Array[String] = []
var current_world_scene: String = "res://scenes/world/test_hub.tscn"

var _debug_overlay: CanvasLayer = null


func _ready() -> void:
	_mount_debug_overlay()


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


func transition_to_scene(scene_path: String) -> Error:
	scene_transition_requested.emit(scene_path)
	return get_tree().change_scene_to_file(scene_path)


func to_dict() -> Dictionary:
	return {
		"active_party": active_party.duplicate(),
		"inventory": inventory.duplicate(true),
		"unlocked_skill_trees": unlocked_skill_trees.duplicate(),
		"current_world_scene": current_world_scene,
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

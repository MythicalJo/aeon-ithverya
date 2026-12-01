extends Node2D

## Graybox hub room. Restores player position after battles, configures Camera2D room bounds,
## and supports [F3] party heal, [F4] manual phase advance, [F5] debug slime spawning,
## and [F9] instant 3-hero Duo/Trio party + Bond Rank 1 setup.

const OVERWORLD_ENEMY_SCENE := preload("res://scenes/world/overworld_enemy.tscn")
const DEFAULT_SLIME_ID: String = "hub_slime_sentinel_01"

@export var room_bounds: Rect2i = Rect2i(0, 0, 960, 640)
@export var default_slime_spawn: Vector2 = Vector2(688.0, 416.0)
@export var safe_spawn_margin: float = 64.0
@export var safe_spawn_player_clearance: float = 72.0
@export var safe_spawn_offset_x: float = 96.0

@export_group("Debug Combo Party Setup (F9)")
@export_file("*.tres") var debug_ally_2_path: String = "res://data/characters/hero_2.tres"
@export_file("*.tres") var debug_ally_3_path: String = "res://data/characters/hero_3.tres"
@export var debug_ally_2_id: String = "hero_2"
@export var debug_ally_3_id: String = "hero_3"
@export_range(1, 5, 1) var debug_bond_rank_target: int = 1

@onready var _ysort_root: Node2D = $YSortRoot
@onready var _player: CharacterBody2D = $YSortRoot/Player

var _debug_spawn_counter: int = 0


func _ready() -> void:
	GameState.current_world_scene = scene_file_path
	GameState.current_scene_path = scene_file_path
	if _player != null:
		if GameState.has_saved_return_position(scene_file_path):
			_player.global_position = GameState.consume_return_position()
			_player.velocity = Vector2.ZERO
			if _player.has_method("reset_follower_trail"):
				_player.call("reset_follower_trail")
		if _player.has_method("set_camera_limits"):
			_player.set_camera_limits(room_bounds)
		if _player.has_method("snap_camera"):
			_player.snap_camera()


func _unhandled_input(event: InputEvent) -> void:
	if (
		GameState.is_in_dialogue
		or GameState.is_in_battle
		or GameState.is_in_party_menu
		or GameState.is_paused
	):
		return
	if event.is_action_pressed("debug_heal_party"):
		get_viewport().set_input_as_handled()
		GameState.heal_all_party()
		return
	if event.is_action_pressed("debug_advance_phase"):
		get_viewport().set_input_as_handled()
		CalendarManager.advance_phase()
		return
	if event.is_action_pressed("debug_spawn_enemy"):
		get_viewport().set_input_as_handled()
		_spawn_debug_slime()
		return
	if event.is_action_pressed("debug_setup_combo_party"):
		get_viewport().set_input_as_handled()
		_setup_debug_combo_party()


func _setup_debug_combo_party() -> void:
	GameState.recruit_ally(debug_ally_2_path)
	GameState.recruit_ally(debug_ally_3_path)
	GameState.set_active_slot(1, debug_ally_2_id)
	GameState.set_active_slot(2, debug_ally_3_id)

	var r2: int = BondManager.get_bond_rank(debug_ally_2_id)
	if r2 < debug_bond_rank_target:
		BondManager.add_bond_rank(debug_ally_2_id, debug_bond_rank_target - r2)
	var r3: int = BondManager.get_bond_rank(debug_ally_3_id)
	if r3 < debug_bond_rank_target:
		BondManager.add_bond_rank(debug_ally_3_id, debug_bond_rank_target - r3)

	GameState.heal_all_party()
	var n2: String = GameState.get_character_name(debug_ally_2_id)
	var n3: String = GameState.get_character_name(debug_ally_3_id)
	GameState.show_toast(
		"F9 Debug: %s & %s joined Active Party + Bond Rank %d! Duo/Trio ready!" % [n2, n3, debug_bond_rank_target],
		Color(0.60, 0.96, 1.0, 1.0)
	)


func _spawn_debug_slime() -> void:
	if _ysort_root == null or OVERWORLD_ENEMY_SCENE == null:
		return

	var existing_slime: Node = _ysort_root.get_node_or_null("SlimeSentinel")
	var slime := OVERWORLD_ENEMY_SCENE.instantiate() as CharacterBody2D
	if slime == null:
		return

	if existing_slime == null:
		GameState.clear_defeated_encounter(DEFAULT_SLIME_ID)
		slime.name = "SlimeSentinel"
		slime.set("encounter_id", DEFAULT_SLIME_ID)
		slime.position = _pick_safe_spawn_pos(default_slime_spawn)
	else:
		_debug_spawn_counter += 1
		var spawn_id: String = "hub_debug_slime_%d" % _debug_spawn_counter
		GameState.clear_defeated_encounter(spawn_id)
		slime.name = "SlimeSentinel_%d" % _debug_spawn_counter
		slime.set("encounter_id", spawn_id)
		var base_pos: Vector2 = _player.global_position + Vector2(safe_spawn_offset_x, 0.0) if _player != null else default_slime_spawn
		slime.position = _pick_safe_spawn_pos(base_pos)

	_ysort_root.add_child(slime)


func _pick_safe_spawn_pos(preferred: Vector2) -> Vector2:
	var min_x: float = float(room_bounds.position.x) + safe_spawn_margin
	var max_x: float = float(room_bounds.position.x + room_bounds.size.x) - safe_spawn_margin
	var min_y: float = float(room_bounds.position.y) + safe_spawn_margin
	var max_y: float = float(room_bounds.position.y + room_bounds.size.y) - safe_spawn_margin

	var candidate := Vector2(clampf(preferred.x, min_x, max_x), clampf(preferred.y, min_y, max_y))
	if _player != null and candidate.distance_to(_player.global_position) < safe_spawn_player_clearance:
		# Offset safely away from the player so spawning never ambushes on the same frame.
		var offset_x: float = safe_spawn_offset_x if _player.global_position.x < (min_x + max_x) * 0.5 else -safe_spawn_offset_x
		candidate = Vector2(
			clampf(_player.global_position.x + offset_x, min_x, max_x),
			clampf(_player.global_position.y, min_y, max_y)
		)
	return candidate

extends Node2D

## Shared controller for branching Chapter 2 / Finale route placeholder rooms
## (route_a.tscn and route_b.tscn). Configures camera limits, restores saved
## player position on load, and keeps GameState world scene path synchronized.

@export var room_bounds: Rect2i = Rect2i(0, 0, 800, 480)

@onready var _player: CharacterBody2D = $YSortRoot/Player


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

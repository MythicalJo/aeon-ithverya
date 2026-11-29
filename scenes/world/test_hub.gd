extends Node2D

## Milestone 1 graybox hub room. Passes room bounds to the player's Camera2D.

@export var room_bounds: Rect2i = Rect2i(0, 0, 640, 400)

@onready var _player: CharacterBody2D = $YSortRoot/Player


func _ready() -> void:
	GameState.current_world_scene = scene_file_path
	if _player != null and _player.has_method("set_camera_limits"):
		_player.set_camera_limits(room_bounds)

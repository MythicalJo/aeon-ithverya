# res://scripts/resources/OverworldConfig.gd
# Instantiated as res://data/overworld_config.tres so ALL overworld follower
# and enemy AI tuning knobs are editable in Godot's Inspector (Zero Magic Numbers).
class_name OverworldConfig
extends Resource

@export_group("Followers")
@export_range(6.0, 64.0, 1.0, "suffix:px") var follower_spacing_pixels: float = 18.0
@export_range(0.5, 16.0, 0.5, "suffix:px") var follower_record_step: float = 3.0
@export_range(1.0, 40.0, 0.5) var follower_move_smoothness: float = 14.0
@export_range(32, 512, 8) var follower_max_trail_points: int = 160
@export_range(0.0, 4.0, 0.25, "suffix:px") var follower_walk_bob_amplitude: float = 1.0
@export_range(1.0, 20.0, 0.5) var follower_walk_bob_speed: float = 10.0
@export_range(0.25, 8.0, 0.25, "suffix:px") var follower_snap_threshold: float = 0.75

@export_group("Character Shadow")
@export var shadow_size: Vector2 = Vector2(22.0, 7.0)
@export var shadow_offset: Vector2 = Vector2(0.0, 1.0)
@export var shadow_color: Color = Color(0.0, 0.0, 0.0, 0.38)

@export_group("Enemy AI")
@export_range(10.0, 200.0, 2.0, "suffix:px/s") var enemy_patrol_speed: float = 42.0
@export_range(10.0, 260.0, 2.0, "suffix:px/s") var enemy_chase_speed: float = 88.0
@export_range(24.0, 320.0, 4.0, "suffix:px") var enemy_detection_radius: float = 90.0
@export_range(40.0, 480.0, 4.0, "suffix:px") var enemy_leash_radius: float = 150.0
@export_range(0.0, 5.0, 0.1, "suffix:s") var enemy_patrol_wait_time: float = 1.2
@export_range(2.0, 24.0, 1.0, "suffix:px") var enemy_waypoint_arrive_distance: float = 6.0

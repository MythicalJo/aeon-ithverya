# res://scripts/resources/EncounterData.gd
class_name EncounterData
extends Resource

## Data-driven overworld/boss encounter configuration (Zero Magic Numbers).
## Assign to an OverworldEnemy trigger or pass into GameState.start_battle().

@export var enemy_name: String = "Slime Sentinel"

@export_group("Enemy Stats")
@export_range(1, 99999, 1) var max_hp: int = 95
@export_range(1, 999, 1) var enemy_pow: int = 11
@export_range(1, 999, 1) var enemy_def: int = 10
@export_range(1, 999, 1) var enemy_speed: int = 11
@export_range(1, 999, 1) var enemy_luck: int = 9

@export_group("Moves & Escape")
@export var moves: Array[EnemyMoveData] = []
@export var can_escape: bool = true
@export_range(0.1, 5.0, 0.1) var encounter_escape_multiplier: float = 1.0

@export_group("Placeholder Visuals")
@export var is_boss: bool = false
@export var body_color: Color = Color(0.76, 0.20, 0.32, 1.0)
@export var accent_color: Color = Color(0.94, 0.42, 0.50, 1.0)
@export var eye_color: Color = Color(1.0, 0.94, 0.40, 1.0)

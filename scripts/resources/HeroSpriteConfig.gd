# res://scripts/resources/HeroSpriteConfig.gd
class_name HeroSpriteConfig
extends Resource

## Inspector-editable sprite sheet grid and animation FPS configuration.
## Cell sizes are computed dynamically from each texture's actual pixel dimensions
## divided by its column/row counts (never hardcoded 16x32 rects).

@export_group("Sprite Sheets & Grids")
@export var idle_sheet: Texture2D = null
@export_range(1, 32, 1) var idle_cols: int = 4
@export_range(1, 16, 1) var idle_rows: int = 5

@export var walk_sheet: Texture2D = null
@export_range(1, 32, 1) var walk_cols: int = 4
@export_range(1, 16, 1) var walk_rows: int = 5

@export var run_sheet: Texture2D = null
@export_range(1, 32, 1) var run_cols: int = 6
@export_range(1, 16, 1) var run_rows: int = 5

@export var interact_sheet: Texture2D = null
@export_range(1, 32, 1) var interact_cols: int = 4
@export_range(1, 16, 1) var interact_rows: int = 5

@export var jump_sheet: Texture2D = null
@export_range(1, 32, 1) var jump_cols: int = 5
@export_range(1, 16, 1) var jump_rows: int = 5

@export var punch_sheet: Texture2D = null
@export_range(1, 32, 1) var punch_cols: int = 7
@export_range(1, 16, 1) var punch_rows: int = 5

@export var hit_sheet: Texture2D = null
@export_range(1, 32, 1) var hit_cols: int = 7
@export_range(1, 16, 1) var hit_rows: int = 5

@export var rotate_sheet: Texture2D = null
@export_range(1, 32, 1) var rotate_cols: int = 8
@export_range(1, 16, 1) var rotate_rows: int = 1

@export_group("Direction Row Mapping")
@export var direction_row_names: PackedStringArray = PackedStringArray([
	"down",
	"down_right",
	"right",
	"up_right",
	"up",
])
@export_range(0, 15, 1) var battle_facing_row: int = 2

@export_group("Overworld Animation FPS")
@export_range(1.0, 60.0, 0.5) var idle_fps: float = 6.0
@export_range(1.0, 60.0, 0.5) var walk_fps: float = 8.0
@export_range(1.0, 60.0, 0.5) var run_fps: float = 12.0
@export_range(1.0, 60.0, 0.5) var interact_fps: float = 10.0
@export_range(1.0, 60.0, 0.5) var rotate_fps: float = 10.0

@export_group("Battle Animation FPS")
@export_range(1.0, 60.0, 0.5) var battle_idle_fps: float = 6.0
@export_range(1.0, 60.0, 0.5) var battle_attack_fps: float = 16.0
@export_range(1.0, 60.0, 0.5) var battle_dodge_fps: float = 12.0
@export_range(1.0, 60.0, 0.5) var battle_hit_fps: float = 14.0
@export_range(1.0, 60.0, 0.5) var battle_run_fps: float = 12.0
@export_range(1.0, 60.0, 0.5) var select_hold_fps: float = 10.0
@export_range(0, 15, 1) var select_hold_start_col: int = 0
@export_range(0, 15, 1) var select_hold_end_col: int = 2

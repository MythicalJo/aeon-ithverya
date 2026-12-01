# res://scripts/resources/AttackData.gd
class_name AttackData
extends Resource

## Data-driven player offensive attack definition for interactive Mario & Luigi combat.

enum AttackCategory { REGULAR, SPECIAL_SKILL, DUO_TRIO }
enum CommandType { TIMED_STRIKE, CHARGE_RELEASE, RHYTHM_COMBO }
enum ScalingMode { PER_HIT, CUMULATIVE_FINISHER }

@export var move_name: String = "Jump Strike"
@export var description: String = ""
@export var category: AttackCategory = AttackCategory.REGULAR
@export var required_power_tag: String = ""  # Empty = personal/universal; e.g. "aether_spark" for shared power skills
@export var base_power: int = 10
@export var sp_cost: int = 0
@export var command_type: CommandType = CommandType.TIMED_STRIKE
@export var scaling_mode: ScalingMode = ScalingMode.PER_HIT
@export var approach_duration: float = 0.45
@export var excellent_window: float = 0.050  # Optional per-move override reference
@export var good_window: float = 0.145       # Optional per-move override reference
@export var max_chain_hits: int = 2
@export var requires_bond_rank: int = 0

@export_group("Elemental & Status Modifiers")
@export_range(0.1, 5.0, 0.05) var elemental_multiplier: float = 1.0
@export var elemental_trait: String = ""

@export_group("Action Command Tuning")
@export var sp_gain: int = 3                 # SP regenerated on Regular attacks
@export var excellent_multiplier: float = 2.0
@export var good_multiplier: float = 1.4
@export var miss_multiplier: float = 1.0
@export var bounce_duration: float = 0.42
@export var charge_low_duration: float = 0.55
@export var charge_peak_duration: float = 0.22
@export var charge_overcharge_grace: float = 0.35
@export var applies_stagger: bool = false
@export var prompt_hint: String = "Press {btn} right on impact!"

@export_group("Duo & Trio Rhythm Combo")
@export_range(2, 3, 1) var required_party_size: int = 2
@export var beat_intervals: Array[float] = [0.45, 0.45, 0.45]
@export var combo_participant_slots: Array[int] = [0, 1, 0, 1]

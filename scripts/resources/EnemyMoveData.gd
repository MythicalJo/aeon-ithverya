# res://scripts/resources/EnemyMoveData.gd
class_name EnemyMoveData
extends Resource

## Data-driven enemy attack & telegraph definition for the 3-grade Risk/Reward Active Defense system.

enum AttackTier { REGULAR, SPECIAL, BOSS_DUO_TRIO }

@export var move_name: String = "Slime Lunge"
@export var attack_tier: AttackTier = AttackTier.REGULAR
@export var base_power: int = 10
@export_range(0.1, 10.0, 0.05) var attack_multiplier: float = 1.0
@export var telegraph_duration: float = 0.65
@export var telegraph_color: Color = Color.YELLOW
@export var telegraph_label: String = "ATTACK!"
@export var lunge_duration: float = 0.25
@export var hit_count: int = 1
@export var counter_staggers_enemy: bool = false

@export_group("Boss Multi-Beat Sequence")
@export var multi_beat_delays: Array[float] = [0.65, 0.45, 0.45]
@export var multi_beat_tiers: Array[AttackTier] = [AttackTier.REGULAR, AttackTier.REGULAR, AttackTier.SPECIAL]
@export_enum("single", "cycle", "random") var target_mode: String = "cycle"

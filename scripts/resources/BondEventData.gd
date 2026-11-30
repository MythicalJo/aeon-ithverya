# res://scripts/resources/BondEventData.gd
# Data-driven bond event resource stored under res://data/bonds/*.tres.
class_name BondEventData
extends Resource

@export var event_id: String = ""
@export var character_id: String = ""
@export_range(0, 5, 1) var required_rank: int = 0
@export_range(1, 99, 1) var valid_chapter: int = 1
@export var valid_phases: Array[String] = ["Afternoon"]
@export_range(0, 10, 1) var bp_cost: int = 1
@export var required_flags: Array[Dictionary] = []
@export var dialogue_id: String = ""
@export_range(0, 5, 1) var rank_gain: int = 1
@export var on_complete_flags: Dictionary = {}
@export var on_complete_perk_id: String = ""
@export var on_miss_flags: Dictionary = {}

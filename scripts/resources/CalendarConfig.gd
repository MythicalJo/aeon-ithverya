# res://scripts/resources/CalendarConfig.gd
# Instantiated as res://data/calendar_config.tres so all calendar defaults are editable in the Inspector.
class_name CalendarConfig
extends Resource

@export_group("Calendar Phases")
@export_range(1, 99, 1) var starting_chapter: int = 1
@export_range(0, 10, 1) var starting_phase_index: int = 0
@export var phase_order: Array[String] = ["Afternoon", "Evening", "MainEvent"]
@export var free_time_phases: Array[String] = ["Afternoon", "Evening"]

@export_group("Bonding Point Economy")
@export_range(0, 10, 1) var default_bp_per_free_phase: int = 1
@export_range(0, 10, 1) var non_free_phase_bp: int = 0

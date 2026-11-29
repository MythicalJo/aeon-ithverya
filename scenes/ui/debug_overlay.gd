extends CanvasLayer

## Persistent debug overlay toggled with debug_toggle (F1).
## Displays Chapter, Time Phase, Bonding Points, and active Story Flags.

@onready var _chapter_label: Label = $Panel/VBox/ChapterLabel
@onready var _phase_label: Label = $Panel/VBox/PhaseLabel
@onready var _bp_label: Label = $Panel/VBox/BPLabel
@onready var _flags_label: Label = $Panel/VBox/FlagsLabel


func _ready() -> void:
	FlagManager.flag_changed.connect(_on_flag_changed)
	CalendarManager.phase_advanced.connect(_on_phase_advanced)
	CalendarManager.bonding_points_changed.connect(_on_bp_changed)
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_toggle"):
		visible = not visible
		get_viewport().set_input_as_handled()


func _on_flag_changed(_flag_name: String, _value: Variant) -> void:
	_refresh()


func _on_phase_advanced(_chapter: int, _new_phase: String) -> void:
	_refresh()


func _on_bp_changed(_current_bp: int, _max_bp: int) -> void:
	_refresh()


func _refresh() -> void:
	_chapter_label.text = "Chapter: %s" % CalendarManager.get_chapter_label()
	_phase_label.text = "Phase: %s" % CalendarManager.time_phase
	_bp_label.text = "BP: %s" % CalendarManager.get_bp_label()

	var all_flags: Dictionary = FlagManager.get_all_flags()
	if all_flags.is_empty():
		_flags_label.text = "Flags: (none)"
		return

	var keys: Array = all_flags.keys()
	keys.sort()
	var lines: PackedStringArray = PackedStringArray(["Flags:"])
	for key: Variant in keys:
		lines.append("  %s: %s" % [str(key), str(all_flags[key])])
	_flags_label.text = "\n".join(lines)

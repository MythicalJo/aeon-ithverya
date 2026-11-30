extends CanvasLayer

## Top-left Trails-style Calendar HUD showing Chapter, Time Phase, and Bonding Points.
## Updates live on CalendarManager.phase_changed and CalendarManager.bonding_points_changed.

@onready var _status_label: Label = $Panel/StatusLabel


func _ready() -> void:
	CalendarManager.phase_changed.connect(_on_phase_changed)
	CalendarManager.bonding_points_changed.connect(_on_bp_changed)
	_refresh()


func _on_phase_changed(_chapter: int, _new_phase_name: String, _bp: int) -> void:
	_refresh()


func _on_bp_changed(_current_bp: int, _max_bp: int) -> void:
	_refresh()


func _refresh() -> void:
	if _status_label == null:
		return
	_status_label.text = CalendarManager.get_hud_text()

extends CanvasLayer

## Decoupled dialogue box that listens to GameState.dialogue_requested
## and advances through lines using the "interact" InputMap action.

@onready var _root: Control = $Root
@onready var _speaker_label: Label = $Root/BoxPanel/VBox/SpeakerLabel
@onready var _body_label: Label = $Root/BoxPanel/VBox/BodyLabel
@onready var _prompt_label: Label = $Root/BoxPanel/VBox/PromptLabel

var _lines: Array[String] = []
var _current_index: int = 0
var _is_open: bool = false
var _opened_frame: int = -1


func _ready() -> void:
	_root.visible = false
	GameState.dialogue_requested.connect(_on_dialogue_requested)


func _unhandled_input(event: InputEvent) -> void:
	if not _is_open:
		return
	if Engine.get_process_frames() == _opened_frame:
		return
	if event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		_advance_dialogue()


func _on_dialogue_requested(speaker: String, lines: Array[String]) -> void:
	if lines.is_empty():
		return
	_speaker_label.text = speaker
	_lines = lines.duplicate()
	_current_index = 0
	_is_open = true
	_opened_frame = Engine.get_process_frames()
	_root.visible = true
	_display_current_line()


func _display_current_line() -> void:
	_body_label.text = _lines[_current_index]
	var step_text: String = "(%d/%d)" % [_current_index + 1, _lines.size()]
	if _current_index < _lines.size() - 1:
		_prompt_label.text = "[E / Enter / Space] Next %s" % step_text
	else:
		_prompt_label.text = "[E / Enter / Space] Close %s" % step_text


func _advance_dialogue() -> void:
	_current_index += 1
	if _current_index >= _lines.size():
		_close_dialogue()
	else:
		_display_current_line()


func _close_dialogue() -> void:
	_is_open = false
	_lines.clear()
	_current_index = 0
	_root.visible = false
	GameState.end_dialogue()

extends Control

## In-game Controls Remapping Menu (480x270 layout).
## Displays every remappable action's Keyboard + Gamepad binding, supports click-to-rebind
## ("Press any key or button... (Esc to cancel)"), Reset to Defaults, and Back.

signal back_requested()

@onready var _rows_container: VBoxContainer = $Panel/VBox/Scroll/Rows
@onready var _status_label: Label = $Panel/VBox/StatusLabel
@onready var _reset_button: Button = $Panel/VBox/Footer/ResetButton
@onready var _back_button: Button = $Panel/VBox/Footer/BackButton

var _is_capturing: bool = false
var _capture_action: String = ""
var _capture_label: String = ""
var _row_buttons: Dictionary = {}
var _btn_style_normal: StyleBoxFlat = null
var _btn_style_hover: StyleBoxFlat = null
var _btn_style_capture: StyleBoxFlat = null


func _ready() -> void:
	_setup_button_styles()
	_reset_button.pressed.connect(_on_reset_pressed)
	_back_button.pressed.connect(_on_back_pressed)
	InputManager.bindings_changed.connect(_refresh_binding_labels)
	_build_rows()
	_refresh_binding_labels()


func open_menu() -> void:
	_cancel_capture()
	visible = true
	_refresh_binding_labels()


func close_menu() -> void:
	_cancel_capture()
	visible = false


func is_capturing() -> bool:
	return _is_capturing


func _setup_button_styles() -> void:
	_btn_style_normal = StyleBoxFlat.new()
	_btn_style_normal.bg_color = Color(0.11, 0.13, 0.21, 0.96)
	_btn_style_normal.border_color = Color(0.36, 0.45, 0.64, 0.9)
	_btn_style_normal.set_border_width_all(1)
	_btn_style_normal.content_margin_left = 4.0
	_btn_style_normal.content_margin_right = 4.0
	_btn_style_normal.content_margin_top = 1.0
	_btn_style_normal.content_margin_bottom = 1.0

	_btn_style_hover = _btn_style_normal.duplicate() as StyleBoxFlat
	_btn_style_hover.bg_color = Color(0.18, 0.21, 0.34, 1.0)
	_btn_style_hover.border_color = Color(1.0, 0.88, 0.40, 1.0)

	_btn_style_capture = _btn_style_normal.duplicate() as StyleBoxFlat
	_btn_style_capture.bg_color = Color(0.28, 0.20, 0.08, 1.0)
	_btn_style_capture.border_color = Color(1.0, 0.86, 0.24, 1.0)


func _build_rows() -> void:
	for child: Node in _rows_container.get_children():
		child.queue_free()
	_row_buttons.clear()

	for entry: Dictionary in InputManager.get_remappable_actions():
		var action_name: String = str(entry.get("action", ""))
		var label_text: String = str(entry.get("label", action_name))

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)

		var name_lbl := Label.new()
		name_lbl.text = label_text
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.add_theme_font_size_override("font_size", 7)
		name_lbl.add_theme_color_override("font_color", Color(0.92, 0.95, 1.0, 1.0))
		row.add_child(name_lbl)

		var kb_btn := _make_bind_button()
		kb_btn.pressed.connect(_start_capture.bind(action_name, label_text, "keyboard"))
		row.add_child(kb_btn)

		var pad_btn := _make_bind_button()
		pad_btn.pressed.connect(_start_capture.bind(action_name, label_text, "gamepad"))
		row.add_child(pad_btn)

		_rows_container.add_child(row)
		_row_buttons[action_name] = {
			"kb": kb_btn,
			"pad": pad_btn,
		}


func _make_bind_button() -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(76.0, 16.0)
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 7)
	btn.add_theme_stylebox_override("normal", _btn_style_normal)
	btn.add_theme_stylebox_override("hover", _btn_style_hover)
	btn.add_theme_stylebox_override("pressed", _btn_style_hover)
	btn.add_theme_stylebox_override("focus", _btn_style_hover)
	btn.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0, 1.0))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.94, 0.56, 1.0))
	return btn


func _start_capture(action_name: String, label_text: String, _hint_device: String) -> void:
	_is_capturing = true
	_capture_action = action_name
	_capture_label = label_text
	_status_label.text = "Press any key or button... (Esc to cancel)"
	_status_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.34, 1.0))
	_refresh_binding_labels()


func _cancel_capture() -> void:
	_is_capturing = false
	_capture_action = ""
	_capture_label = ""
	if _status_label != null:
		_status_label.text = "Click any Keyboard or Gamepad slot to rebind. Changes auto-save."
		_status_label.add_theme_color_override("font_color", Color(0.68, 0.84, 0.98, 1.0))
	_refresh_binding_labels()


func _input(event: InputEvent) -> void:
	if not visible:
		return

	if _is_capturing:
		if event is InputEventKey:
			var key_ev: InputEventKey = event as InputEventKey
			if not key_ev.pressed or key_ev.echo:
				return
			get_viewport().set_input_as_handled()
			var code: Key = key_ev.physical_keycode if key_ev.physical_keycode != KEY_NONE else key_ev.keycode
			if code == KEY_ESCAPE:
				_cancel_capture()
				return
			InputManager.rebind_action_event(_capture_action, key_ev)
			var rebound_name: String = _capture_label
			_cancel_capture()
			_status_label.text = "Rebound %s -> %s" % [rebound_name, InputManager.format_key_code(code)]
			_status_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.72, 1.0))
			return

		if event is InputEventJoypadButton:
			var pad_ev: InputEventJoypadButton = event as InputEventJoypadButton
			if not pad_ev.pressed:
				return
			get_viewport().set_input_as_handled()
			InputManager.rebind_action_event(_capture_action, pad_ev)
			var rebound_name: String = _capture_label
			_cancel_capture()
			_status_label.text = "Rebound %s -> %s" % [rebound_name, InputManager.format_joypad_button(pad_ev.button_index)]
			_status_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.72, 1.0))
			return
		return

	if event.is_action_pressed("pause_toggle") or event.is_action_pressed("combat_cancel"):
		get_viewport().set_input_as_handled()
		_on_back_pressed()


func _refresh_binding_labels() -> void:
	for action_name_var: Variant in _row_buttons.keys():
		var action_name: String = str(action_name_var)
		var pair: Dictionary = _row_buttons[action_name] as Dictionary
		var kb_btn: Button = pair.get("kb") as Button
		var pad_btn: Button = pair.get("pad") as Button
		var is_target: bool = _is_capturing and _capture_action == action_name

		if kb_btn != null:
			kb_btn.text = "..." if is_target else InputManager.get_key_label(action_name)
			kb_btn.add_theme_stylebox_override("normal", _btn_style_capture if is_target else _btn_style_normal)
		if pad_btn != null:
			pad_btn.text = "..." if is_target else InputManager.get_gamepad_label(action_name)
			pad_btn.add_theme_stylebox_override("normal", _btn_style_capture if is_target else _btn_style_normal)


func _on_reset_pressed() -> void:
	_cancel_capture()
	InputManager.reset_to_defaults()
	_status_label.text = "Controls reset to defaults!"
	_status_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.72, 1.0))


func _on_back_pressed() -> void:
	_cancel_capture()
	back_requested.emit()

extends CanvasLayer

## Exploration Pause / Save-Load / Controls Menu toggled on [Esc].
## Supports Save Game (Slot 1), Load Game (Slot 1), Inspector-editable Difficulty presets
## (Easy / Normal / Hard), Controls Remapping, Resume, and [F6] Quick Save / [F7] Quick Load.
## Mounted persistently on GameState so toasts survive scene reloads on Load Game.

enum MenuOption {
	SAVE_GAME,
	LOAD_GAME,
	DIFFICULTY,
	CRT_FILTER,
	CONTROLS,
	RESUME,
}

@export_group("Save & Toast")
@export_range(1, 10, 1) var default_save_slot: int = 1
@export_range(0.5, 6.0, 0.25) var toast_duration: float = 2.25
@export var toast_success_color: Color = Color(0.55, 1.0, 0.72, 1.0)
@export var toast_warning_color: Color = Color(1.0, 0.56, 0.48, 1.0)
@export var toast_info_color: Color = Color(1.0, 0.90, 0.45, 1.0)

@export_group("Difficulty Presets")
@export_range(0.25, 2.5, 0.05) var easy_timing_scale: float = 1.3
@export_range(0.25, 2.5, 0.05) var easy_damage_scale: float = 0.8
@export_range(0.25, 2.5, 0.05) var normal_timing_scale: float = 1.0
@export_range(0.25, 2.5, 0.05) var normal_damage_scale: float = 1.0
@export_range(0.25, 2.5, 0.05) var hard_timing_scale: float = 0.75
@export_range(0.25, 2.5, 0.05) var hard_damage_scale: float = 1.25

@onready var _root: Control = $Root
@onready var _main_panel: PanelContainer = $Root/MainPanel
@onready var _controls_menu: Control = $Root/ControlsMenu
@onready var _toast_panel: PanelContainer = $ToastPanel
@onready var _toast_label: Label = $ToastPanel/ToastLabel
@onready var _save_button: Button = $Root/MainPanel/VBox/MenuList/SaveButton
@onready var _load_button: Button = $Root/MainPanel/VBox/MenuList/LoadButton
@onready var _difficulty_button: Button = $Root/MainPanel/VBox/MenuList/DifficultyButton
@onready var _crt_button: Button = $Root/MainPanel/VBox/MenuList/CrtButton
@onready var _controls_button: Button = $Root/MainPanel/VBox/MenuList/ControlsButton
@onready var _resume_button: Button = $Root/MainPanel/VBox/MenuList/ResumeButton
@onready var _scale_info_label: Label = $Root/MainPanel/VBox/ScaleInfoLabel
@onready var _slot_info_label: Label = $Root/MainPanel/VBox/SlotInfoLabel

var _is_open: bool = false
var _in_controls: bool = false
var _cursor: int = 0
var _toast_timer: float = 0.0
var _toast_style: StyleBoxFlat = null
var _empty_style: StyleBoxEmpty = StyleBoxEmpty.new()
var _menu_buttons: Array[Button] = []


func _ready() -> void:
	_root.visible = false
	_toast_panel.visible = false
	if _controls_menu != null:
		_controls_menu.visible = false
		if _controls_menu.has_signal("back_requested"):
			_controls_menu.connect("back_requested", _on_controls_back)

	_empty_style.content_margin_left = 4.0
	_empty_style.content_margin_top = 2.0
	_empty_style.content_margin_right = 4.0
	_empty_style.content_margin_bottom = 2.0

	var base_toast_style := _toast_panel.get_theme_stylebox("panel") as StyleBoxFlat
	if base_toast_style != null:
		_toast_style = base_toast_style.duplicate() as StyleBoxFlat
		_toast_panel.add_theme_stylebox_override("panel", _toast_style)

	_menu_buttons = [_save_button, _load_button, _difficulty_button, _crt_button, _controls_button, _resume_button]
	for i: int in range(_menu_buttons.size()):
		var btn: Button = _menu_buttons[i]
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_stylebox_override("normal", _empty_style)
		btn.add_theme_stylebox_override("hover", _empty_style)
		btn.add_theme_stylebox_override("pressed", _empty_style)
		btn.add_theme_stylebox_override("focus", _empty_style)
		btn.mouse_entered.connect(_set_cursor.bind(i))
		btn.pressed.connect(_activate_option.bind(i))

	GameState.pause_state_changed.connect(_on_pause_state_changed)
	GameState.difficulty_changed.connect(_on_difficulty_changed)
	GameState.toast_requested.connect(_show_toast)
	CrtOverlay.mode_changed.connect(_on_crt_mode_changed)
	_refresh()


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
		if _toast_timer <= 0.0:
			_toast_panel.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if GameState.is_in_battle or GameState.is_in_dialogue:
		return

	if _in_controls:
		return

	if event.is_action_pressed("debug_quick_save"):
		get_viewport().set_input_as_handled()
		_trigger_save()
		return

	if event.is_action_pressed("debug_quick_load"):
		get_viewport().set_input_as_handled()
		_trigger_load()
		return

	if event.is_action_pressed("pause_toggle"):
		if _is_open:
			get_viewport().set_input_as_handled()
			_close()
			return
		if GameState.is_in_party_menu:
			return
		get_viewport().set_input_as_handled()
		_open()
		return

	if not _is_open:
		return

	if event.is_action_pressed("combat_up"):
		get_viewport().set_input_as_handled()
		_move_cursor(-1)
		return

	if event.is_action_pressed("combat_down"):
		get_viewport().set_input_as_handled()
		_move_cursor(1)
		return

	if _cursor == MenuOption.DIFFICULTY:
		if event.is_action_pressed("combat_left"):
			get_viewport().set_input_as_handled()
			_cycle_difficulty(-1)
			return
		if event.is_action_pressed("combat_right"):
			get_viewport().set_input_as_handled()
			_cycle_difficulty(1)
			return

	if _cursor == MenuOption.CRT_FILTER:
		if event.is_action_pressed("combat_left"):
			get_viewport().set_input_as_handled()
			_cycle_crt_mode(-1)
			return
		if event.is_action_pressed("combat_right"):
			get_viewport().set_input_as_handled()
			_cycle_crt_mode(1)
			return

	if event.is_action_pressed("interact") or event.is_action_pressed("combat_confirm"):
		get_viewport().set_input_as_handled()
		_activate_option(_cursor)
		return

	if event.is_action_pressed("combat_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _open() -> void:
	_is_open = true
	_in_controls = false
	_cursor = 0
	GameState.is_paused = true
	_root.visible = true
	_main_panel.visible = true
	if _controls_menu != null and _controls_menu.has_method("close_menu"):
		_controls_menu.call("close_menu")
	_refresh()


func _close() -> void:
	_is_open = false
	_in_controls = false
	if _controls_menu != null and _controls_menu.has_method("close_menu"):
		_controls_menu.call("close_menu")
	_root.visible = false
	GameState.is_paused = false


func _open_controls() -> void:
	if _controls_menu == null:
		return
	_in_controls = true
	_main_panel.visible = false
	if _controls_menu.has_method("open_menu"):
		_controls_menu.call("open_menu")
	else:
		_controls_menu.visible = true


func _on_controls_back() -> void:
	_in_controls = false
	if _controls_menu != null and _controls_menu.has_method("close_menu"):
		_controls_menu.call("close_menu")
	_main_panel.visible = true
	_refresh()


func _on_pause_state_changed(paused: bool) -> void:
	if not paused and _is_open:
		_is_open = false
		_in_controls = false
		if _controls_menu != null and _controls_menu.has_method("close_menu"):
			_controls_menu.call("close_menu")
		_root.visible = false


func _on_difficulty_changed(_timing_scale: float, _damage_scale: float) -> void:
	if _is_open:
		_refresh()


func _on_crt_mode_changed(_new_mode: CrtOverlay.Mode) -> void:
	if _is_open:
		_refresh()


func _move_cursor(delta: int) -> void:
	_cursor = (_cursor + delta + _menu_buttons.size()) % _menu_buttons.size()
	_refresh()


func _set_cursor(index: int) -> void:
	if index < 0 or index >= _menu_buttons.size() or index == _cursor:
		return
	_cursor = index
	_refresh()


func _activate_option(index: int) -> void:
	_cursor = clampi(index, 0, _menu_buttons.size() - 1)
	match _cursor:
		MenuOption.SAVE_GAME:
			_trigger_save()
		MenuOption.LOAD_GAME:
			_trigger_load()
		MenuOption.DIFFICULTY:
			_cycle_difficulty(1)
		MenuOption.CRT_FILTER:
			_cycle_crt_mode(1)
		MenuOption.CONTROLS:
			_open_controls()
		MenuOption.RESUME:
			_close()


func _trigger_save() -> void:
	var ok: bool = GameState.save_game(default_save_slot)
	if ok:
		_show_toast("GAME SAVED!", toast_success_color)
	else:
		_show_toast("SAVE FAILED!", toast_warning_color)
	if _is_open:
		_refresh()


func _trigger_load() -> void:
	if not GameState.has_save_file(default_save_slot):
		_show_toast("NO SAVE FOUND", toast_warning_color)
		if _is_open:
			_refresh()
		return
	var ok: bool = GameState.load_game(default_save_slot)
	if ok:
		_close()
		_show_toast("GAME LOADED!", toast_success_color)
	else:
		_show_toast("NO SAVE FOUND", toast_warning_color)
		if _is_open:
			_refresh()


func _cycle_difficulty(step: int) -> void:
	var order: Array[GameState.Difficulty] = [
		GameState.Difficulty.EASY,
		GameState.Difficulty.NORMAL,
		GameState.Difficulty.HARD,
	]
	var current_idx: int = order.find(GameState.difficulty)
	if current_idx == -1:
		current_idx = 1
	var next_idx: int = (current_idx + step + order.size()) % order.size()
	var next_diff: GameState.Difficulty = order[next_idx]
	match next_diff:
		GameState.Difficulty.EASY:
			GameState.apply_difficulty_preset(next_diff, easy_timing_scale, easy_damage_scale)
		GameState.Difficulty.HARD:
			GameState.apply_difficulty_preset(next_diff, hard_timing_scale, hard_damage_scale)
		_:
			GameState.apply_difficulty_preset(next_diff, normal_timing_scale, normal_damage_scale)
	_show_toast("DIFFICULTY: %s" % GameState.get_difficulty_name().to_upper(), toast_info_color)
	_refresh()


func _cycle_crt_mode(step: int) -> void:
	CrtOverlay.cycle_mode(step)
	_show_toast("CRT FILTER: %s" % CrtOverlay.get_mode_name().to_upper(), toast_info_color)
	_refresh()


func _show_toast(message: String, accent_color: Color = Color(1.0, 0.90, 0.45, 1.0)) -> void:
	if _toast_label == null or _toast_panel == null:
		return
	_toast_label.text = message
	_toast_label.add_theme_color_override("font_color", accent_color)
	if _toast_style != null:
		_toast_style.border_color = accent_color
	_toast_panel.visible = true
	_toast_timer = toast_duration


func _refresh() -> void:
	var labels: Array[String] = [
		"Save Game (Slot %d)" % default_save_slot,
		"Load Game (Slot %d)" % default_save_slot,
		"Difficulty: < %s >" % GameState.get_difficulty_name(),
		"CRT Filter: %s" % CrtOverlay.get_mode_name(),
		"Controls",
		"Resume",
	]

	for i: int in range(_menu_buttons.size()):
		var btn: Button = _menu_buttons[i]
		var selected: bool = i == _cursor
		var prefix: String = "> " if selected else "  "
		btn.text = prefix + labels[i]
		var color: Color = Color(1.0, 0.90, 0.35, 1.0) if selected else Color(0.90, 0.94, 1.0, 1.0)
		btn.add_theme_color_override("font_color", color)
		btn.add_theme_color_override("font_hover_color", Color(1.0, 0.94, 0.55, 1.0))
		btn.add_theme_color_override("font_pressed_color", Color(0.55, 1.0, 0.72, 1.0))

	if _scale_info_label != null:
		_scale_info_label.text = "Timing Window: %.2fx  |  Enemy Damage: %.2fx" % [
			GameState.difficulty_timing_scale,
			GameState.difficulty_damage_scale,
		]

	if _slot_info_label != null:
		var has_save: bool = GameState.has_save_file(default_save_slot)
		_slot_info_label.text = "Slot %d: %s (%s)" % [
			default_save_slot,
			"Save Ready" if has_save else "Empty",
			GameState.get_save_path(default_save_slot),
		]

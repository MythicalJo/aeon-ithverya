extends CanvasLayer

## Exploration Pause / Save-Load / Display / Controls Menu toggled on [Esc].
## Supports Save Game (Slot 1), Load Game (Slot 1), Inspector-editable Difficulty presets
## (Easy / Normal / Hard), CRT Filter preset & live Curvature / Color Bleed sliders,
## Controls Remapping, Resume, and [F6] Quick Save / [F7] Quick Load.
## Mounted persistently on GameState so toasts survive scene reloads on Load Game.

enum MenuOption {
	SAVE_GAME,
	LOAD_GAME,
	DIFFICULTY,
	CRT_FILTER,
	CRT_CURVATURE,
	CRT_ABERRATION,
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
@onready var _curvature_row: HBoxContainer = $Root/MainPanel/VBox/MenuList/CurvatureRow
@onready var _curvature_name_label: Label = $Root/MainPanel/VBox/MenuList/CurvatureRow/NameLabel
@onready var _curvature_slider: HSlider = $Root/MainPanel/VBox/MenuList/CurvatureRow/Slider
@onready var _curvature_value_label: Label = $Root/MainPanel/VBox/MenuList/CurvatureRow/ValueLabel
@onready var _aberration_row: HBoxContainer = $Root/MainPanel/VBox/MenuList/AberrationRow
@onready var _aberration_name_label: Label = $Root/MainPanel/VBox/MenuList/AberrationRow/NameLabel
@onready var _aberration_slider: HSlider = $Root/MainPanel/VBox/MenuList/AberrationRow/Slider
@onready var _aberration_value_label: Label = $Root/MainPanel/VBox/MenuList/AberrationRow/ValueLabel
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
var _option_buttons: Dictionary = {}
var _syncing_sliders: bool = false


func _ready() -> void:
	_root.visible = false
	_toast_panel.visible = false
	if _controls_menu != null:
		_controls_menu.visible = false
		if _controls_menu.has_signal("back_requested"):
			_controls_menu.connect("back_requested", _on_controls_back)

	_empty_style.content_margin_left = 4.0
	_empty_style.content_margin_top = 1.5
	_empty_style.content_margin_right = 4.0
	_empty_style.content_margin_bottom = 1.5

	var base_toast_style := _toast_panel.get_theme_stylebox("panel") as StyleBoxFlat
	if base_toast_style != null:
		_toast_style = base_toast_style.duplicate() as StyleBoxFlat
		_toast_panel.add_theme_stylebox_override("panel", _toast_style)

	_option_buttons = {
		MenuOption.SAVE_GAME: _save_button,
		MenuOption.LOAD_GAME: _load_button,
		MenuOption.DIFFICULTY: _difficulty_button,
		MenuOption.CRT_FILTER: _crt_button,
		MenuOption.CONTROLS: _controls_button,
		MenuOption.RESUME: _resume_button,
	}
	for opt_var: Variant in _option_buttons.keys():
		var opt: int = int(opt_var)
		var btn: Button = _option_buttons[opt] as Button
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_stylebox_override("normal", _empty_style)
		btn.add_theme_stylebox_override("hover", _empty_style)
		btn.add_theme_stylebox_override("pressed", _empty_style)
		btn.add_theme_stylebox_override("focus", _empty_style)
		btn.mouse_entered.connect(_set_cursor.bind(opt))
		btn.pressed.connect(_activate_option.bind(opt))

	_setup_crt_sliders()

	GameState.pause_state_changed.connect(_on_pause_state_changed)
	GameState.difficulty_changed.connect(_on_difficulty_changed)
	GameState.toast_requested.connect(_show_toast)
	CrtOverlay.mode_changed.connect(_on_crt_mode_changed)
	CrtOverlay.tuning_changed.connect(_on_crt_tuning_changed)
	_refresh()


func _setup_crt_sliders() -> void:
	var track_style := StyleBoxFlat.new()
	track_style.bg_color = Color(0.14, 0.17, 0.26, 0.95)
	track_style.border_color = Color(0.36, 0.44, 0.62, 0.9)
	track_style.set_border_width_all(1)
	track_style.content_margin_top = 2.0
	track_style.content_margin_bottom = 2.0

	var fill_style := StyleBoxFlat.new()
	fill_style.bg_color = Color(0.38, 0.78, 0.96, 1.0)
	fill_style.content_margin_top = 2.0
	fill_style.content_margin_bottom = 2.0

	var fill_highlight_style := fill_style.duplicate() as StyleBoxFlat
	fill_highlight_style.bg_color = Color(1.0, 0.88, 0.38, 1.0)

	var grabber_tex := _make_slider_grabber_texture(Color(0.92, 0.96, 1.0, 1.0))
	var grabber_hi_tex := _make_slider_grabber_texture(Color(1.0, 0.92, 0.45, 1.0))

	var slider_pairs: Array[Array] = [
		[_curvature_row, _curvature_slider, MenuOption.CRT_CURVATURE, _on_curvature_slider_changed],
		[_aberration_row, _aberration_slider, MenuOption.CRT_ABERRATION, _on_aberration_slider_changed],
	]
	for pair: Array in slider_pairs:
		var row: HBoxContainer = pair[0] as HBoxContainer
		var slider: HSlider = pair[1] as HSlider
		var opt: int = int(pair[2])
		var handler: Callable = pair[3] as Callable

		row.mouse_entered.connect(_set_cursor.bind(opt))
		slider.focus_mode = Control.FOCUS_NONE
		slider.min_value = 0.0
		slider.max_value = 100.0
		slider.step = 1.0
		slider.add_theme_stylebox_override("slider", track_style)
		slider.add_theme_stylebox_override("grabber_area", fill_style)
		slider.add_theme_stylebox_override("grabber_area_highlight", fill_highlight_style)
		slider.add_theme_icon_override("grabber", grabber_tex)
		slider.add_theme_icon_override("grabber_highlight", grabber_hi_tex)
		slider.mouse_entered.connect(_set_cursor.bind(opt))
		slider.value_changed.connect(handler)


func _make_slider_grabber_texture(fill_color: Color) -> ImageTexture:
	var img := Image.create(5, 9, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.08, 0.1, 0.16, 1.0))
	for y: int in range(1, 8):
		for x: int in range(1, 4):
			img.set_pixel(x, y, fill_color)
	return ImageTexture.create_from_image(img)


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

	if event.is_action_pressed("combat_left") or event.is_action_pressed("combat_right"):
		var step_dir: int = -1 if event.is_action_pressed("combat_left") else 1
		if _handle_horizontal_adjustment(step_dir):
			get_viewport().set_input_as_handled()
			return

	if event.is_action_pressed("interact") or event.is_action_pressed("combat_confirm"):
		get_viewport().set_input_as_handled()
		_activate_option(_cursor)
		return

	if event.is_action_pressed("combat_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _handle_horizontal_adjustment(step_dir: int) -> bool:
	match _cursor:
		MenuOption.DIFFICULTY:
			_cycle_difficulty(step_dir)
			return true
		MenuOption.CRT_FILTER:
			_cycle_crt_mode(step_dir)
			return true
		MenuOption.CRT_CURVATURE:
			CrtOverlay.step_curvature(step_dir)
			return true
		MenuOption.CRT_ABERRATION:
			CrtOverlay.step_aberration(step_dir)
			return true
	return false


func _open() -> void:
	_is_open = true
	_in_controls = false
	_cursor = MenuOption.SAVE_GAME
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
	if not _is_option_navigable(_cursor):
		_cursor = MenuOption.CRT_FILTER
	if _is_open:
		_refresh()


func _on_crt_tuning_changed(_curvature: float, _aberration: float) -> void:
	if _is_open:
		_refresh()


func _on_curvature_slider_changed(value: float) -> void:
	if _syncing_sliders:
		return
	CrtOverlay.set_curvature_percent(value, true)


func _on_aberration_slider_changed(value: float) -> void:
	if _syncing_sliders:
		return
	CrtOverlay.set_aberration_percent(value, true)


func _is_option_navigable(option: int) -> bool:
	if option == MenuOption.CRT_CURVATURE or option == MenuOption.CRT_ABERRATION:
		return CrtOverlay.current_mode != CrtOverlay.Mode.OFF
	return true


func _move_cursor(delta: int) -> void:
	var total: int = MenuOption.size()
	var candidate: int = _cursor
	for _attempt: int in range(total):
		candidate = posmod(candidate + delta, total)
		if _is_option_navigable(candidate):
			_cursor = candidate
			_refresh()
			return


func _set_cursor(index: int) -> void:
	if index < 0 or index >= MenuOption.size() or index == _cursor or not _is_option_navigable(index):
		return
	_cursor = index
	_refresh()


func _activate_option(index: int) -> void:
	_cursor = clampi(index, 0, MenuOption.size() - 1)
	match _cursor:
		MenuOption.SAVE_GAME:
			_trigger_save()
		MenuOption.LOAD_GAME:
			_trigger_load()
		MenuOption.DIFFICULTY:
			_cycle_difficulty(1)
		MenuOption.CRT_FILTER:
			_cycle_crt_mode(1)
		MenuOption.CRT_CURVATURE:
			CrtOverlay.step_curvature(1)
		MenuOption.CRT_ABERRATION:
			CrtOverlay.step_aberration(1)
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
	var button_labels := {
		MenuOption.SAVE_GAME: "Save Game (Slot %d)" % default_save_slot,
		MenuOption.LOAD_GAME: "Load Game (Slot %d)" % default_save_slot,
		MenuOption.DIFFICULTY: "Difficulty: < %s >" % GameState.get_difficulty_name(),
		MenuOption.CRT_FILTER: "CRT Filter: %s" % CrtOverlay.get_mode_name(),
		MenuOption.CONTROLS: "Controls",
		MenuOption.RESUME: "Resume",
	}

	for opt_var: Variant in _option_buttons.keys():
		var opt: int = int(opt_var)
		var btn: Button = _option_buttons[opt] as Button
		var selected: bool = opt == _cursor
		var prefix: String = "> " if selected else "  "
		btn.text = prefix + str(button_labels.get(opt, ""))
		var color: Color = Color(1.0, 0.90, 0.35, 1.0) if selected else Color(0.90, 0.94, 1.0, 1.0)
		btn.add_theme_color_override("font_color", color)
		btn.add_theme_color_override("font_hover_color", Color(1.0, 0.94, 0.55, 1.0))
		btn.add_theme_color_override("font_pressed_color", Color(0.55, 1.0, 0.72, 1.0))

	var crt_enabled: bool = CrtOverlay.current_mode != CrtOverlay.Mode.OFF
	_curvature_row.visible = crt_enabled
	_aberration_row.visible = crt_enabled

	_syncing_sliders = true
	var curv_pct: float = CrtOverlay.get_curvature_percent()
	var curv_selected: bool = _cursor == MenuOption.CRT_CURVATURE
	_curvature_name_label.text = (">   " if curv_selected else "    ") + "Curvature"
	_curvature_name_label.add_theme_color_override(
		"font_color",
		Color(1.0, 0.90, 0.35, 1.0) if curv_selected else Color(0.84, 0.90, 1.0, 1.0)
	)
	_curvature_slider.value = curv_pct
	_curvature_value_label.text = "%d%%" % roundi(curv_pct)

	var ab_pct: float = CrtOverlay.get_aberration_percent()
	var ab_selected: bool = _cursor == MenuOption.CRT_ABERRATION
	_aberration_name_label.text = (">   " if ab_selected else "    ") + "Color Bleed"
	_aberration_name_label.add_theme_color_override(
		"font_color",
		Color(1.0, 0.90, 0.35, 1.0) if ab_selected else Color(0.84, 0.90, 1.0, 1.0)
	)
	_aberration_slider.value = ab_pct
	_aberration_value_label.text = "%d%%" % roundi(ab_pct)
	_syncing_sliders = false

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

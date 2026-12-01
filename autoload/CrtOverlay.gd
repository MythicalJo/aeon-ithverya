extends CanvasLayer

## Global CRT post-process overlay singleton (Autoload, layer 100).
## Renders a full-rect non-blocking ColorRect shader across Overworld, Battle, HUD, and Menus,
## supporting OFF / SUBTLE / CLASSIC presets driven by res://data/crt_config.tres
## and automatically persisting the player's selection to user://display.cfg.

signal mode_changed(new_mode: Mode)

enum Mode { OFF, SUBTLE, CLASSIC }

const CONFIG_PATH := "user://display.cfg"
const SECTION_DISPLAY := "display"
const KEY_CRT_MODE := "crt_mode"

const MODE_ORDER: Array[Mode] = [
	Mode.OFF,
	Mode.SUBTLE,
	Mode.CLASSIC,
]

const MODE_NAMES := {
	Mode.OFF: "Off",
	Mode.SUBTLE: "Subtle",
	Mode.CLASSIC: "Classic",
}

const MODE_STORAGE_KEYS := {
	Mode.OFF: "off",
	Mode.SUBTLE: "subtle",
	Mode.CLASSIC: "classic",
}

@export var config: CrtConfig = preload("res://data/crt_config.tres")
@export var default_mode: Mode = Mode.SUBTLE

@onready var _screen_filter: ColorRect = $ScreenFilter

var current_mode: Mode = Mode.SUBTLE


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	if _screen_filter != null:
		_screen_filter.set_anchors_preset(Control.PRESET_FULL_RECT)
		_screen_filter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if config != null and not config.changed.is_connected(_apply_current_mode):
		config.changed.connect(_apply_current_mode)

	var initial_mode: Mode = _load_saved_mode()
	set_mode(initial_mode, false)


func set_mode(new_mode: Mode, persist: bool = true) -> void:
	current_mode = new_mode
	_apply_current_mode()
	if persist:
		save_settings()
	mode_changed.emit(current_mode)


func cycle_mode(step: int = 1) -> Mode:
	var idx: int = MODE_ORDER.find(current_mode)
	if idx == -1:
		idx = MODE_ORDER.find(default_mode)
	var next_idx: int = posmod(idx + step, MODE_ORDER.size())
	set_mode(MODE_ORDER[next_idx], true)
	return current_mode


func get_mode_name(target_mode: Mode = current_mode) -> String:
	return str(MODE_NAMES.get(target_mode, "Subtle"))


func save_settings() -> Error:
	var cfg := ConfigFile.new()
	cfg.load(CONFIG_PATH)
	var mode_key: String = str(MODE_STORAGE_KEYS.get(current_mode, "subtle"))
	cfg.set_value(SECTION_DISPLAY, KEY_CRT_MODE, mode_key)
	return cfg.save(CONFIG_PATH)


func _load_saved_mode() -> Mode:
	var cfg := ConfigFile.new()
	var err: Error = cfg.load(CONFIG_PATH)
	if err != OK or not cfg.has_section_key(SECTION_DISPLAY, KEY_CRT_MODE):
		return default_mode

	var raw_val: Variant = cfg.get_value(SECTION_DISPLAY, KEY_CRT_MODE, "")
	var raw_str: String = str(raw_val).strip_edges().to_lower()
	for mode_val: Mode in MODE_STORAGE_KEYS.keys():
		if str(MODE_STORAGE_KEYS[mode_val]) == raw_str:
			return mode_val
	return default_mode


func _apply_current_mode() -> void:
	if _screen_filter == null:
		return
	if current_mode == Mode.OFF:
		_screen_filter.visible = false
		return

	_screen_filter.visible = true
	var mat := _screen_filter.material as ShaderMaterial
	if mat == null or config == null:
		return

	var params: Dictionary = config.get_preset_params(current_mode == Mode.CLASSIC)
	for param_name: Variant in params.keys():
		mat.set_shader_parameter(str(param_name), params[param_name])

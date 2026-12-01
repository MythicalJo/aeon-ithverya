extends CanvasLayer

## Global CRT post-process overlay singleton (Autoload, layer 100).
## Renders a full-rect non-blocking ColorRect shader across Overworld, Battle, HUD, and Menus,
## supporting OFF / SUBTLE / CLASSIC presets driven by res://data/crt_config.tres,
## live user overrides for curvature and color bleed (chromatic aberration),
## and automatic persistence in user://display.cfg.

signal mode_changed(new_mode: Mode)
signal tuning_changed(curvature: float, aberration: float)

enum Mode { OFF, SUBTLE, CLASSIC }

const CONFIG_PATH := "user://display.cfg"
const SECTION_DISPLAY := "display"
const KEY_CRT_MODE := "crt_mode"
const KEY_CUSTOM_CURVATURE := "custom_curvature"
const KEY_CUSTOM_ABERRATION := "custom_aberration"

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
var custom_curvature: float = 0.0
var custom_aberration: float = 0.0


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	if _screen_filter != null:
		_screen_filter.set_anchors_preset(Control.PRESET_FULL_RECT)
		_screen_filter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if config != null and not config.changed.is_connected(_on_config_changed):
		config.changed.connect(_on_config_changed)

	_load_saved_settings()
	_apply_current_mode()
	mode_changed.emit(current_mode)
	tuning_changed.emit(custom_curvature, custom_aberration)


func set_mode(new_mode: Mode, persist: bool = true, reset_overrides: bool = true) -> void:
	current_mode = new_mode
	if reset_overrides:
		_load_preset_defaults_for_mode(current_mode)
	_apply_current_mode()
	if persist:
		save_settings()
	mode_changed.emit(current_mode)
	tuning_changed.emit(custom_curvature, custom_aberration)


func cycle_mode(step: int = 1) -> Mode:
	var idx: int = MODE_ORDER.find(current_mode)
	if idx == -1:
		idx = MODE_ORDER.find(default_mode)
	var next_idx: int = posmod(idx + step, MODE_ORDER.size())
	set_mode(MODE_ORDER[next_idx], true, true)
	return current_mode


func get_mode_name(target_mode: Mode = current_mode) -> String:
	return str(MODE_NAMES.get(target_mode, "Subtle"))


func get_max_user_curvature() -> float:
	return config.max_user_curvature if config != null else 0.06


func get_max_user_aberration() -> float:
	return config.max_user_aberration if config != null else 0.007


func get_slider_step_percent() -> int:
	return config.slider_step_percent if config != null else 10


func get_curvature_percent() -> float:
	var max_val: float = maxf(get_max_user_curvature(), 0.0001)
	return clampf((custom_curvature / max_val) * 100.0, 0.0, 100.0)


func get_aberration_percent() -> float:
	var max_val: float = maxf(get_max_user_aberration(), 0.0001)
	return clampf((custom_aberration / max_val) * 100.0, 0.0, 100.0)


func set_curvature_percent(percent: float, persist: bool = true) -> void:
	var clamped_pct: float = clampf(percent, 0.0, 100.0)
	var max_val: float = get_max_user_curvature()
	custom_curvature = clampf((clamped_pct / 100.0) * max_val, 0.0, max_val)
	_apply_current_mode()
	if persist:
		save_settings()
	tuning_changed.emit(custom_curvature, custom_aberration)


func set_aberration_percent(percent: float, persist: bool = true) -> void:
	var clamped_pct: float = clampf(percent, 0.0, 100.0)
	var max_val: float = get_max_user_aberration()
	custom_aberration = clampf((clamped_pct / 100.0) * max_val, 0.0, max_val)
	_apply_current_mode()
	if persist:
		save_settings()
	tuning_changed.emit(custom_curvature, custom_aberration)


func step_curvature(step_dir: int) -> void:
	var next_pct: float = clampf(get_curvature_percent() + float(step_dir * get_slider_step_percent()), 0.0, 100.0)
	set_curvature_percent(next_pct, true)


func step_aberration(step_dir: int) -> void:
	var next_pct: float = clampf(get_aberration_percent() + float(step_dir * get_slider_step_percent()), 0.0, 100.0)
	set_aberration_percent(next_pct, true)


func save_settings() -> Error:
	var cfg := ConfigFile.new()
	cfg.load(CONFIG_PATH)
	var mode_key: String = str(MODE_STORAGE_KEYS.get(current_mode, "subtle"))
	cfg.set_value(SECTION_DISPLAY, KEY_CRT_MODE, mode_key)
	cfg.set_value(SECTION_DISPLAY, KEY_CUSTOM_CURVATURE, custom_curvature)
	cfg.set_value(SECTION_DISPLAY, KEY_CUSTOM_ABERRATION, custom_aberration)
	return cfg.save(CONFIG_PATH)


func _load_preset_defaults_for_mode(target_mode: Mode) -> void:
	if config == null:
		return
	var is_classic: bool = target_mode == Mode.CLASSIC
	var params: Dictionary = config.get_preset_params(is_classic)
	custom_curvature = clampf(float(params.get("curvature", 0.0)), 0.0, get_max_user_curvature())
	custom_aberration = clampf(float(params.get("aberration_amount", 0.0)), 0.0, get_max_user_aberration())


func _load_saved_settings() -> void:
	current_mode = default_mode
	var cfg := ConfigFile.new()
	var err: Error = cfg.load(CONFIG_PATH)
	if err == OK and cfg.has_section_key(SECTION_DISPLAY, KEY_CRT_MODE):
		var raw_val: Variant = cfg.get_value(SECTION_DISPLAY, KEY_CRT_MODE, "")
		var raw_str: String = str(raw_val).strip_edges().to_lower()
		for mode_val: Mode in MODE_STORAGE_KEYS.keys():
			if str(MODE_STORAGE_KEYS[mode_val]) == raw_str:
				current_mode = mode_val
				break

	_load_preset_defaults_for_mode(current_mode)

	if err == OK:
		if cfg.has_section_key(SECTION_DISPLAY, KEY_CUSTOM_CURVATURE):
			var raw_curv: float = float(cfg.get_value(SECTION_DISPLAY, KEY_CUSTOM_CURVATURE, custom_curvature))
			custom_curvature = clampf(raw_curv, 0.0, get_max_user_curvature())
		if cfg.has_section_key(SECTION_DISPLAY, KEY_CUSTOM_ABERRATION):
			var raw_ab: float = float(cfg.get_value(SECTION_DISPLAY, KEY_CUSTOM_ABERRATION, custom_aberration))
			custom_aberration = clampf(raw_ab, 0.0, get_max_user_aberration())


func _on_config_changed() -> void:
	_load_preset_defaults_for_mode(current_mode)
	_apply_current_mode()
	tuning_changed.emit(custom_curvature, custom_aberration)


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

	var is_classic: bool = current_mode == Mode.CLASSIC
	var params: Dictionary = config.get_preset_params(is_classic)
	params["curvature"] = custom_curvature
	params["aberration_amount"] = custom_aberration
	params["corner_radius"] = config.compute_corner_radius_for_curvature(custom_curvature, is_classic)

	for param_name: Variant in params.keys():
		mat.set_shader_parameter(str(param_name), params[param_name])

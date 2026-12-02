extends Node2D

## Mario & Luigi-style contextual action button prompt anchored to a battle hero's top-left.
## Renders a 2-state procedural keycap sprite (Unpressed vs. Pressed + highlight flash),
## displays the live InputManager key/button label, supports pulse cues, hold-pressed state,
## and a subtle Parry modifier tint/indicator.

@onready var _cap_sprite: Sprite2D = $CapSprite
@onready var _key_label: Label = $CapSprite/KeyLabel
@onready var _parry_tag: Label = $ParryTag

var _unpressed_tex: ImageTexture = null
var _pressed_tex: ImageTexture = null

var _is_active: bool = false
var _is_pressed: bool = false
var _hold_pressed: bool = false
var _press_flash_timer: float = 0.0
var _pulse_clock: float = 0.0
var _pulse_enabled: bool = false
var _pulse_speed_scale: float = 1.0
var _parry_held: bool = false
var _action_name: String = "combat_hero_1"

const BASE_CAP_TEXTURE_SIZE: int = 20
const UNPRESSED_LABEL_Y: float = -9.0
const PRESSED_LABEL_Y: float = -7.0

var _base_offset: Vector2 = Vector2(26.0, 74.0)
var _prompt_scale: float = 1.6
var _pulse_hz: float = 3.5
var _bob_amplitude: float = 1.5
var _flash_duration: float = 0.14
var _normal_tint: Color = Color(1.0, 0.94, 0.56, 1.0)
var _pressed_tint: Color = Color(1.25, 1.25, 1.25, 1.0)
var _parry_tint: Color = Color(0.55, 0.92, 1.0, 1.0)


func _ready() -> void:
	_unpressed_tex = _create_cap_texture(false)
	_pressed_tex = _create_cap_texture(true)
	if _cap_sprite != null:
		_cap_sprite.texture = _unpressed_tex
	if _parry_tag != null:
		_parry_tag.visible = false
	InputManager.bindings_changed.connect(_refresh_label)
	visible = false


func configure(config: CombatConfig) -> void:
	if config == null:
		return
	_prompt_scale = maxf(0.5, config.action_prompt_scale)
	scale = Vector2(_prompt_scale, _prompt_scale)
	_pulse_hz = config.action_prompt_pulse_hz
	_bob_amplitude = config.action_prompt_bob_amplitude
	_flash_duration = config.action_prompt_press_flash_duration
	_normal_tint = config.action_prompt_normal_tint
	_pressed_tint = config.action_prompt_pressed_tint
	_parry_tint = config.action_prompt_parry_tint


func set_anchor_position(screen_pos: Vector2) -> void:
	_base_offset = screen_pos
	if not _is_active or not _pulse_enabled or _hold_pressed or _press_flash_timer > 0.0:
		position = _base_offset


func get_visual_half_size() -> Vector2:
	return Vector2.ONE * (float(BASE_CAP_TEXTURE_SIZE) * 0.5 * _prompt_scale)


func show_cue(action_name: String, pulse: bool = true, allow_parry_indicator: bool = false, pulse_speed_scale: float = 1.0) -> void:
	_action_name = action_name
	_is_active = true
	_pulse_enabled = pulse
	_pulse_speed_scale = maxf(0.1, pulse_speed_scale)
	_hold_pressed = false
	_press_flash_timer = 0.0
	_pulse_clock = 0.0
	_parry_held = allow_parry_indicator and Input.is_action_pressed("combat_parry_mod")
	visible = true
	_refresh_label()
	_apply_visual_state(false)


func set_parry_held(held: bool) -> void:
	if _parry_held == held:
		return
	_parry_held = held
	if _is_active:
		_apply_visual_state(_is_pressed)


func trigger_press(action_name: String = "", hold: bool = false, is_parry: bool = false) -> void:
	if not action_name.is_empty():
		_action_name = action_name
	_is_active = true
	_hold_pressed = hold
	_press_flash_timer = maxf(0.05, _flash_duration)
	_parry_held = is_parry or (_parry_held and not hold)
	visible = true
	_refresh_label()
	_apply_visual_state(true)


func hide_prompt() -> void:
	_is_active = false
	_is_pressed = false
	_hold_pressed = false
	_press_flash_timer = 0.0
	_pulse_speed_scale = 1.0
	_parry_held = false
	visible = false
	position = _base_offset


func _process(delta: float) -> void:
	if not _is_active:
		return

	_pulse_clock += delta * _pulse_speed_scale
	if _press_flash_timer > 0.0:
		_press_flash_timer = maxf(0.0, _press_flash_timer - delta)
		if _press_flash_timer <= 0.0 and not _hold_pressed:
			_apply_visual_state(false)

	var pressed_now: bool = _hold_pressed or _press_flash_timer > 0.0
	if not pressed_now and _pulse_enabled:
		var phase: float = sin(_pulse_clock * _pulse_hz * TAU)
		var cue_pressed: bool = phase > 0.45
		if cue_pressed != _is_pressed:
			_apply_visual_state(cue_pressed)
		position = _base_offset + Vector2(0.0, sin(_pulse_clock * _pulse_hz * TAU) * _bob_amplitude)
	else:
		position = _base_offset


func _refresh_label() -> void:
	if _key_label == null:
		return
	var raw_badge: String = InputManager.get_action_badge_text(_action_name)
	var clean_text: String = raw_badge.trim_prefix("[").trim_suffix("]")
	_key_label.text = clean_text
	if clean_text.length() >= 4:
		_key_label.add_theme_font_size_override("font_size", 6)
	elif clean_text.length() >= 2:
		_key_label.add_theme_font_size_override("font_size", 7)
	else:
		_key_label.add_theme_font_size_override("font_size", 8)


func _apply_visual_state(pressed: bool) -> void:
	_is_pressed = pressed
	if _cap_sprite != null:
		_cap_sprite.texture = _pressed_tex if pressed else _unpressed_tex
		var active_tint: Color = _parry_tint if _parry_held else _normal_tint
		if pressed:
			_cap_sprite.modulate = active_tint * _pressed_tint
		else:
			_cap_sprite.modulate = active_tint
	if _key_label != null:
		_key_label.position.y = PRESSED_LABEL_Y if pressed else UNPRESSED_LABEL_Y
		_key_label.add_theme_color_override(
			"font_color",
			Color(1.0, 1.0, 1.0, 1.0) if pressed else (Color(0.68, 0.96, 1.0, 1.0) if _parry_held else Color(1.0, 0.94, 0.62, 1.0))
		)
	if _parry_tag != null:
		_parry_tag.visible = _parry_held


func _create_cap_texture(pressed: bool) -> ImageTexture:
	# 20x20 procedural 2-state button cap (scales cleanly to ~29-32px at 1.6x)
	var img := Image.create(BASE_CAP_TEXTURE_SIZE, BASE_CAP_TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	var outline := Color(0.05, 0.06, 0.10, 1.0)
	var rim := Color(0.95, 0.96, 1.0, 1.0) if pressed else Color(0.76, 0.82, 0.94, 1.0)
	var face := Color(0.32, 0.36, 0.48, 1.0) if pressed else Color(0.14, 0.17, 0.27, 1.0)
	var side := Color(0.09, 0.11, 0.18, 1.0)

	if pressed:
		# Pushed-down cap: shifted down 2px, compressed bottom lip, bright highlight rim
		img.fill_rect(Rect2i(1, 3, 18, 16), outline)
		img.fill_rect(Rect2i(2, 4, 16, 14), rim)
		img.fill_rect(Rect2i(3, 5, 14, 12), face)
	else:
		# Raised cap: full bottom bevel lip so pressing down reads unmistakably
		img.fill_rect(Rect2i(1, 1, 18, 18), outline)
		img.fill_rect(Rect2i(2, 14, 16, 4), side)
		img.fill_rect(Rect2i(2, 2, 16, 13), rim)
		img.fill_rect(Rect2i(3, 3, 14, 11), face)

	return ImageTexture.create_from_image(img)

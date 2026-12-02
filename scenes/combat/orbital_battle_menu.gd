# res://scenes/combat/orbital_battle_menu.gd
extends Node2D

## Diegetic Orbital Battle Menu (480x270 solo-dev scale).
## Arranges primary battle actions along an invisible tilted 3D ellipse centered on
## the active hero's world position with continuous depth sorting, per-badge 2D blur
## ShaderMaterials, compact hero-anchored sub-menus, world-space target selection,
## and live InputManager-driven per-hero confirm/cancel badges.

signal option_focused(option: Dictionary)
signal option_confirmed(option: Dictionary)
signal submenu_item_focused(item: Dictionary)
signal submenu_item_confirmed(item: Dictionary)
signal submenu_cancelled()
signal target_focused(target: Dictionary)
signal target_confirmed(target: Dictionary)
signal target_cancelled()

enum MenuMode {
	HIDDEN,
	ORBITAL,
	SUBMENU,
	TARGET_SELECT,
}

const ORBITAL_BLUR_SHADER: Shader = preload("res://shaders/orbital_icon_blur.gdshader")
const FRONT_FOCUS_ANGLE: float = PI * 0.5

@export var config: OrbitalMenuConfig = preload("res://data/orbital_menu_config.tres")

@onready var _ring_container: Node2D = $RingContainer
@onready var _focus_label_anchor: Node2D = $FocusLabelAnchor
@onready var _focus_panel: PanelContainer = $FocusLabelAnchor/CenterWrap/CenterBox/FocusPanel
@onready var _focus_title_label: Label = $FocusLabelAnchor/CenterWrap/CenterBox/FocusPanel/VBox/TitleLabel
@onready var _focus_subtitle_label: Label = $FocusLabelAnchor/CenterWrap/CenterBox/FocusPanel/VBox/SubtitleLabel

@onready var _submenu_root: Node2D = $SubMenuRoot
@onready var _submenu_panel: PanelContainer = $SubMenuRoot/SubMenuPanel
@onready var _submenu_header_label: Label = $SubMenuRoot/SubMenuPanel/VBox/HeaderLabel
@onready var _submenu_list_box: VBoxContainer = $SubMenuRoot/SubMenuPanel/VBox/ItemList
@onready var _submenu_footer_label: Label = $SubMenuRoot/SubMenuPanel/VBox/FooterLabel

@onready var _target_cursor_root: Node2D = $TargetCursorRoot
@onready var _target_cursor_arrow: Sprite2D = $TargetCursorRoot/CursorArrow
@onready var _target_label: Label = $TargetCursorRoot/LabelWrap/CenterBox/TargetPanel/TargetLabel

var _mode: MenuMode = MenuMode.HIDDEN
var _hero_world_pos: Vector2 = Vector2.ZERO
var _hero_sprite: CanvasItem = null
var _hero_base_z: int = 0

var _options: Array[Dictionary] = []
var _badge_nodes: Array[Node2D] = []
var _badge_sprites: Array[Sprite2D] = []
var _badge_materials: Array[ShaderMaterial] = []
var _selected_index: int = 0
var _current_orbit_angle: float = 0.0
var _target_orbit_angle: float = 0.0
var _ring_visibility_alpha: float = 0.0
var _anim_clock: float = 0.0

var _rotation_tween: Tween = null
var _fade_tween: Tween = null

var _submenu_items: Array[Dictionary] = []
var _submenu_index: int = 0
var _submenu_camera_rect: Rect2 = Rect2()

var _targets: Array[Dictionary] = []
var _target_index: int = 0
var _confirm_action: StringName = &"combat_hero_1"
var _active_slot_index: int = 0

var _icon_texture_cache: Dictionary = {}
var _cursor_arrow_texture: ImageTexture = null


func _ready() -> void:
	if config == null:
		config = OrbitalMenuConfig.new()
	_cursor_arrow_texture = _create_target_cursor_arrow_texture()
	_target_cursor_arrow.texture = _cursor_arrow_texture
	_apply_config_typography()
	InputManager.bindings_changed.connect(_refresh_dynamic_prompts)
	_refresh_dynamic_prompts()
	close_menu()


func get_mode() -> MenuMode:
	return _mode


func get_selected_option_index() -> int:
	return _selected_index


func get_confirm_badge_text() -> String:
	return InputManager.get_action_badge_text("combat_hero_%d" % (_active_slot_index + 1))


func _resolve_slot_from_action(action_name: StringName) -> int:
	match String(action_name):
		"combat_hero_2":
			return 1
		"combat_hero_3":
			return 2
		_:
			return 0


func _refresh_dynamic_prompts() -> void:
	if _submenu_footer_label == null:
		return
	var up_key: String = InputManager.get_key_label("move_up")
	var down_key: String = InputManager.get_key_label("move_down")
	var confirm_badge: String = get_confirm_badge_text()
	var cancel_badge: String = InputManager.get_action_badge_text("combat_cancel")
	_submenu_footer_label.text = "[%s/%s] Move  %s OK  %s Back" % [
		up_key,
		down_key,
		confirm_badge,
		cancel_badge,
	]


func open_orbital(
	hero_world_pos: Vector2,
	hero_sprite: CanvasItem,
	options: Array[Dictionary],
	initial_index: int = 0,
	confirm_action: StringName = &"combat_hero_1",
	active_slot: int = -1
) -> void:
	if config == null:
		config = OrbitalMenuConfig.new()

	_hero_world_pos = hero_world_pos
	_hero_sprite = hero_sprite
	_hero_base_z = _get_effective_z_index(hero_sprite)
	_confirm_action = confirm_action if not confirm_action.is_empty() else &"combat_hero_1"
	_active_slot_index = active_slot if active_slot >= 0 else _resolve_slot_from_action(_confirm_action)
	_options = options.duplicate(true)
	_selected_index = clampi(initial_index, 0, maxi(0, _options.size() - 1))

	var step: float = TAU / float(maxi(1, _options.size()))
	_current_orbit_angle = float(_selected_index) * step
	_target_orbit_angle = _current_orbit_angle
	_kill_rotation_tween()

	_rebuild_badges()
	_apply_config_typography()
	_refresh_dynamic_prompts()

	_submenu_root.visible = false
	_target_cursor_root.visible = false
	_ring_container.visible = true
	_focus_label_anchor.visible = true
	_mode = MenuMode.ORBITAL

	_ring_visibility_alpha = 0.0
	_update_orbital_layout()
	_fade_ring(true)

	if _selected_index >= 0 and _selected_index < _options.size():
		option_focused.emit(_options[_selected_index])


func return_to_orbital() -> void:
	if _options.is_empty():
		return
	_submenu_root.visible = false
	_target_cursor_root.visible = false
	_ring_container.visible = true
	_focus_label_anchor.visible = true
	_mode = MenuMode.ORBITAL
	_update_orbital_layout()
	_fade_ring(true)
	if _selected_index >= 0 and _selected_index < _options.size():
		option_focused.emit(_options[_selected_index])


func open_submenu(
	title: String,
	items: Array[Dictionary],
	camera_rect: Rect2,
	initial_index: int = 0
) -> void:
	if config == null:
		config = OrbitalMenuConfig.new()

	_submenu_items = items.duplicate(true)
	_submenu_index = clampi(initial_index, 0, maxi(0, _submenu_items.size() - 1))
	_submenu_camera_rect = camera_rect

	_fade_ring(false)
	_target_cursor_root.visible = false

	_submenu_header_label.text = title
	_submenu_panel.custom_minimum_size = Vector2(config.submenu_min_width, 0.0)
	_submenu_root.z_as_relative = false
	_submenu_root.z_index = _hero_base_z + config.front_z_offset + config.submenu_z_bonus
	_refresh_dynamic_prompts()

	_render_submenu_items()
	_submenu_root.visible = true
	_position_submenu_clamped()
	call_deferred("_position_submenu_clamped")

	_mode = MenuMode.SUBMENU
	if _submenu_index >= 0 and _submenu_index < _submenu_items.size():
		submenu_item_focused.emit(_submenu_items[_submenu_index])


func return_to_submenu() -> void:
	if _submenu_items.is_empty():
		return_to_orbital()
		return
	_target_cursor_root.visible = false
	_submenu_root.visible = true
	_refresh_dynamic_prompts()
	_position_submenu_clamped()
	_mode = MenuMode.SUBMENU
	if _submenu_index >= 0 and _submenu_index < _submenu_items.size():
		submenu_item_focused.emit(_submenu_items[_submenu_index])


func open_target_select(targets: Array[Dictionary], initial_index: int = 0) -> void:
	if targets.is_empty():
		return
	if config == null:
		config = OrbitalMenuConfig.new()

	_targets = targets.duplicate(true)
	_target_index = clampi(initial_index, 0, _targets.size() - 1)
	_fade_ring(false)
	_submenu_root.visible = false
	_target_cursor_root.visible = true
	_target_cursor_root.z_as_relative = false
	_target_cursor_root.z_index = _hero_base_z + config.front_z_offset + config.target_cursor_z_bonus
	_mode = MenuMode.TARGET_SELECT

	_update_target_cursor_visuals()
	target_focused.emit(_targets[_target_index])


func close_menu() -> void:
	_mode = MenuMode.HIDDEN
	_kill_rotation_tween()
	_kill_fade_tween()
	_ring_visibility_alpha = 0.0
	if _ring_container != null:
		_ring_container.visible = false
	if _focus_label_anchor != null:
		_focus_label_anchor.visible = false
	if _submenu_root != null:
		_submenu_root.visible = false
	if _target_cursor_root != null:
		_target_cursor_root.visible = false


func handle_input(event: InputEvent) -> bool:
	match _mode:
		MenuMode.ORBITAL:
			return _handle_orbital_input(event)
		MenuMode.SUBMENU:
			return _handle_submenu_input(event)
		MenuMode.TARGET_SELECT:
			return _handle_target_select_input(event)
		_:
			return false


func _process(delta: float) -> void:
	if _mode == MenuMode.HIDDEN and _ring_visibility_alpha <= 0.001:
		return

	_anim_clock += delta
	if _hero_sprite != null and is_instance_valid(_hero_sprite):
		_hero_base_z = _get_effective_z_index(_hero_sprite)

	if _ring_container.visible or _ring_visibility_alpha > 0.001:
		_update_orbital_layout()

	if _mode == MenuMode.TARGET_SELECT and _target_cursor_root.visible:
		_update_target_cursor_visuals()


func _is_confirm_pressed(event: InputEvent) -> bool:
	if _confirm_action.is_empty():
		return false
	return event.is_action_pressed(_confirm_action)


func _consume_non_active_confirm_inputs(event: InputEvent) -> bool:
	for action_name: String in ["combat_hero_1", "combat_hero_2", "combat_hero_3", "combat_confirm", "ui_accept"]:
		if StringName(action_name) == _confirm_action:
			continue
		if event.is_action_pressed(action_name):
			get_viewport().set_input_as_handled()
			return true
	return false


func _handle_orbital_input(event: InputEvent) -> bool:
	if _options.is_empty():
		return false
	if event.is_action_pressed("combat_left"):
		get_viewport().set_input_as_handled()
		_rotate_selection(-1)
		return true
	if event.is_action_pressed("combat_right"):
		get_viewport().set_input_as_handled()
		_rotate_selection(1)
		return true
	if _is_confirm_pressed(event):
		get_viewport().set_input_as_handled()
		if _selected_index >= 0 and _selected_index < _options.size():
			option_confirmed.emit(_options[_selected_index])
		return true
	if _consume_non_active_confirm_inputs(event):
		return true
	return false


func _handle_submenu_input(event: InputEvent) -> bool:
	if event.is_action_pressed("combat_up"):
		get_viewport().set_input_as_handled()
		if not _submenu_items.is_empty():
			_submenu_index = (_submenu_index - 1 + _submenu_items.size()) % _submenu_items.size()
			_render_submenu_items()
			submenu_item_focused.emit(_submenu_items[_submenu_index])
		return true
	if event.is_action_pressed("combat_down"):
		get_viewport().set_input_as_handled()
		if not _submenu_items.is_empty():
			_submenu_index = (_submenu_index + 1) % _submenu_items.size()
			_render_submenu_items()
			submenu_item_focused.emit(_submenu_items[_submenu_index])
		return true
	if _is_confirm_pressed(event):
		get_viewport().set_input_as_handled()
		if _submenu_index >= 0 and _submenu_index < _submenu_items.size():
			submenu_item_confirmed.emit(_submenu_items[_submenu_index])
		return true
	if event.is_action_pressed("combat_cancel"):
		get_viewport().set_input_as_handled()
		submenu_cancelled.emit()
		return true
	if _consume_non_active_confirm_inputs(event):
		return true
	return false


func _handle_target_select_input(event: InputEvent) -> bool:
	if _targets.is_empty():
		return false
	if event.is_action_pressed("combat_up") or event.is_action_pressed("combat_left"):
		get_viewport().set_input_as_handled()
		if _targets.size() > 1:
			_target_index = (_target_index - 1 + _targets.size()) % _targets.size()
			_update_target_cursor_visuals()
			target_focused.emit(_targets[_target_index])
		return true
	if event.is_action_pressed("combat_down") or event.is_action_pressed("combat_right"):
		get_viewport().set_input_as_handled()
		if _targets.size() > 1:
			_target_index = (_target_index + 1) % _targets.size()
			_update_target_cursor_visuals()
			target_focused.emit(_targets[_target_index])
		return true
	if _is_confirm_pressed(event):
		get_viewport().set_input_as_handled()
		target_confirmed.emit(_targets[_target_index])
		return true
	if event.is_action_pressed("combat_cancel"):
		get_viewport().set_input_as_handled()
		target_cancelled.emit()
		return true
	if _consume_non_active_confirm_inputs(event):
		return true
	return false


func _rotate_selection(direction: int) -> void:
	var count: int = _options.size()
	if count <= 1:
		return

	_selected_index = (_selected_index + direction + count) % count
	var step: float = TAU / float(count)
	_target_orbit_angle += float(direction) * step

	_kill_rotation_tween()
	var dur: float = maxf(0.01, config.rotation_duration)
	_rotation_tween = create_tween()
	_rotation_tween.set_trans(Tween.TRANS_CUBIC)
	_rotation_tween.set_ease(Tween.EASE_OUT)
	_rotation_tween.tween_method(_set_orbit_angle, _current_orbit_angle, _target_orbit_angle, dur)

	option_focused.emit(_options[_selected_index])


func _set_orbit_angle(angle: float) -> void:
	_current_orbit_angle = angle
	_update_orbital_layout()


func _fade_ring(show_ring: bool) -> void:
	_kill_fade_tween()
	var target_alpha: float = 1.0 if show_ring else 0.0
	var dur: float = maxf(0.01, config.ring_fade_duration)
	if show_ring:
		_ring_container.visible = true
		_focus_label_anchor.visible = true

	_fade_tween = create_tween()
	_fade_tween.set_trans(Tween.TRANS_QUAD)
	_fade_tween.set_ease(Tween.EASE_OUT)
	_fade_tween.tween_method(_set_ring_visibility_alpha, _ring_visibility_alpha, target_alpha, dur)
	if not show_ring:
		_fade_tween.tween_callback(_on_ring_fade_out_finished)


func _set_ring_visibility_alpha(alpha: float) -> void:
	_ring_visibility_alpha = clampf(alpha, 0.0, 1.0)
	_update_orbital_layout()


func _on_ring_fade_out_finished() -> void:
	if _mode != MenuMode.ORBITAL:
		_ring_container.visible = false
		_focus_label_anchor.visible = false


func _kill_rotation_tween() -> void:
	if _rotation_tween != null and _rotation_tween.is_valid():
		_rotation_tween.kill()
	_rotation_tween = null


func _kill_fade_tween() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = null


func _rebuild_badges() -> void:
	for child: Node in _ring_container.get_children():
		child.queue_free()
	_badge_nodes.clear()
	_badge_sprites.clear()
	_badge_materials.clear()

	for i: int in range(_options.size()):
		var opt: Dictionary = _options[i]
		var badge_root := Node2D.new()
		badge_root.name = "Badge_%d_%s" % [i, str(opt.get("id", "opt"))]
		badge_root.z_as_relative = false
		_ring_container.add_child(badge_root)

		var sprite := Sprite2D.new()
		sprite.name = "IconSprite"
		sprite.texture = _get_or_create_badge_texture(str(opt.get("icon_id", "default")))
		sprite.centered = true

		var mat := ShaderMaterial.new()
		mat.shader = ORBITAL_BLUR_SHADER
		mat.set_shader_parameter("blur_amount", 0.0)
		mat.set_shader_parameter("dim_factor", 1.0)
		sprite.material = mat
		badge_root.add_child(sprite)

		_badge_nodes.append(badge_root)
		_badge_sprites.append(sprite)
		_badge_materials.append(mat)


func _update_orbital_layout() -> void:
	var count: int = _options.size()
	if count == 0 or _badge_nodes.size() != count:
		return

	var center: Vector2 = _hero_world_pos + config.orbit_center_offset
	var rx: float = config.orbit_radius_x
	var ry: float = config.orbit_radius_y
	var step: float = TAU / float(count)

	var best_focus_weight: float = -1.0
	var best_index: int = _selected_index
	var best_pos: Vector2 = center + Vector2(0.0, ry)

	for i: int in range(count):
		var opt: Dictionary = _options[i]
		var enabled: bool = bool(opt.get("enabled", true))
		var angle: float = FRONT_FOCUS_ANGLE + (_current_orbit_angle - float(i) * step)
		var depth_sin: float = sin(angle)

		var angular_dist: float = absf(wrapf(angle - FRONT_FOCUS_ANGLE, -PI, PI))
		var dist_norm: float = clampf(angular_dist / PI, 0.0, 1.0)
		var depth_t: float = pow(dist_norm, config.depth_falloff_curve)
		var focus_weight: float = 1.0 - depth_t

		var bob_y: float = 0.0
		if focus_weight >= config.front_label_visibility_threshold and _mode == MenuMode.ORBITAL:
			bob_y = sin(_anim_clock * config.front_focus_bob_speed) * config.front_focus_bob_amplitude

		var badge_pos: Vector2 = center + Vector2(cos(angle) * rx, depth_sin * ry + bob_y)
		var badge_node: Node2D = _badge_nodes[i]
		var badge_sprite: Sprite2D = _badge_sprites[i]
		var badge_mat: ShaderMaterial = _badge_materials[i]

		badge_node.position = badge_pos

		var scale_val: float = lerpf(1.0, config.min_back_scale, depth_t)
		badge_node.scale = Vector2(scale_val, scale_val)

		var base_opacity: float = lerpf(1.0, config.min_back_opacity, depth_t)
		if not enabled:
			base_opacity *= config.disabled_opacity_mult
		badge_sprite.modulate = Color(1.0, 1.0, 1.0, base_opacity * _ring_visibility_alpha)

		var blur_val: float = config.max_blur_strength * depth_t
		var dim_val: float = lerpf(1.0, config.min_back_dim, depth_t)
		if not enabled:
			dim_val *= config.disabled_opacity_mult
		badge_mat.set_shader_parameter("blur_amount", blur_val)
		badge_mat.set_shader_parameter("dim_factor", dim_val)

		if depth_sin >= 0.0:
			var front_z: int = maxi(1, roundi(lerpf(1.0, float(config.front_z_offset), depth_sin)))
			badge_node.z_index = _hero_base_z + front_z
		else:
			var back_z: int = mini(-1, roundi(lerpf(-1.0, float(config.back_z_offset), -depth_sin)))
			badge_node.z_index = _hero_base_z + back_z

		if focus_weight > best_focus_weight:
			best_focus_weight = focus_weight
			best_index = i
			best_pos = badge_pos

	var threshold: float = clampf(config.front_label_visibility_threshold, 0.0, 0.99)
	var label_alpha: float = clampf((best_focus_weight - threshold) / maxf(0.01, 1.0 - threshold), 0.0, 1.0)
	label_alpha *= _ring_visibility_alpha

	_focus_label_anchor.z_as_relative = false
	_focus_label_anchor.z_index = _hero_base_z + config.front_z_offset + config.focus_label_z_bonus
	_focus_label_anchor.position = best_pos + config.focus_label_offset
	_focus_label_anchor.modulate = Color(1.0, 1.0, 1.0, label_alpha)
	_focus_label_anchor.visible = label_alpha > 0.01 and _ring_container.visible

	if best_index >= 0 and best_index < _options.size():
		var focused_opt: Dictionary = _options[best_index]
		var opt_enabled: bool = bool(focused_opt.get("enabled", true))
		_focus_title_label.text = str(focused_opt.get("label", ""))
		_focus_title_label.add_theme_color_override(
			"font_color",
			Color(1.0, 0.94, 0.56, 1.0) if opt_enabled else Color(0.76, 0.52, 0.52, 1.0)
		)
		var subtitle: String = str(focused_opt.get("subtitle", ""))
		_focus_subtitle_label.text = subtitle
		_focus_subtitle_label.visible = not subtitle.is_empty()
		if _focus_panel != null:
			_focus_panel.reset_size()


func _render_submenu_items() -> void:
	for child: Node in _submenu_list_box.get_children():
		child.queue_free()

	for i: int in range(_submenu_items.size()):
		var item: Dictionary = _submenu_items[i]
		var lbl := Label.new()
		var is_sel: bool = (i == _submenu_index)
		var enabled: bool = bool(item.get("enabled", true))
		var prefix: String = "> " if is_sel else "  "
		lbl.text = prefix + str(item.get("label", ""))
		lbl.add_theme_font_size_override("font_size", config.submenu_item_font_size)
		lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if is_sel:
			lbl.add_theme_color_override(
				"font_color",
				Color(1.0, 0.90, 0.35, 1.0) if enabled else Color(0.74, 0.48, 0.48, 1.0)
			)
		else:
			lbl.add_theme_color_override(
				"font_color",
				Color(0.92, 0.95, 1.0, 1.0) if enabled else Color(0.46, 0.48, 0.56, 1.0)
			)
		_submenu_list_box.add_child(lbl)


func _position_submenu_clamped() -> void:
	if _submenu_root == null or _submenu_panel == null:
		return
	var desired: Vector2 = _hero_world_pos + config.submenu_anchor_offset
	if _submenu_camera_rect.size.x > 0.0 and _submenu_camera_rect.size.y > 0.0:
		var panel_size: Vector2 = _submenu_panel.get_combined_minimum_size()
		panel_size.x = maxf(panel_size.x, config.submenu_min_width)
		var margin: float = config.submenu_viewport_margin
		var min_x: float = _submenu_camera_rect.position.x + margin
		var max_x: float = _submenu_camera_rect.end.x - panel_size.x - margin
		var min_y: float = _submenu_camera_rect.position.y + margin
		var max_y: float = _submenu_camera_rect.end.y - panel_size.y - margin
		desired.x = clampf(desired.x, min_x, maxf(min_x, max_x))
		desired.y = clampf(desired.y, min_y, maxf(min_y, max_y))
	_submenu_root.position = desired


func _update_target_cursor_visuals() -> void:
	if _target_index < 0 or _target_index >= _targets.size():
		return
	var target: Dictionary = _targets[_target_index]
	var target_world_pos: Vector2 = target.get("world_pos", Vector2.ZERO) as Vector2
	var bob: float = sin(_anim_clock * config.target_cursor_bob_speed) * config.target_cursor_bob_amplitude
	_target_cursor_root.position = target_world_pos + config.target_cursor_offset + Vector2(0.0, bob)
	_target_label.text = str(target.get("label", "Target"))
	var accent: Color = target.get("accent_color", Color(1.0, 0.90, 0.36, 1.0)) as Color
	_target_cursor_arrow.modulate = accent
	_target_label.add_theme_color_override("font_color", accent)


func _apply_config_typography() -> void:
	if config == null:
		return
	if _focus_panel != null:
		_focus_panel.custom_minimum_size = Vector2.ZERO
		_focus_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_focus_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	if _focus_title_label != null:
		_focus_title_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		_focus_title_label.max_lines_visible = 1
		_focus_title_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		_focus_title_label.add_theme_font_size_override("font_size", config.focus_label_font_size)
	if _focus_subtitle_label != null:
		_focus_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		_focus_subtitle_label.max_lines_visible = 1
		_focus_subtitle_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		_focus_subtitle_label.add_theme_font_size_override("font_size", config.stance_subtitle_font_size)
	if _submenu_header_label != null:
		_submenu_header_label.add_theme_font_size_override("font_size", config.submenu_title_font_size)
	if _submenu_footer_label != null:
		_submenu_footer_label.add_theme_font_size_override("font_size", maxi(5, config.submenu_item_font_size - 1))
	if _target_label != null:
		_target_label.add_theme_font_size_override("font_size", config.target_label_font_size)


func _get_effective_z_index(item: CanvasItem) -> int:
	if item == null:
		return 0
	var total_z: int = item.z_index
	var current: Node = item
	while current is CanvasItem and (current as CanvasItem).z_as_relative:
		var parent_node: Node = current.get_parent()
		if parent_node is CanvasItem:
			total_z += (parent_node as CanvasItem).z_index
			current = parent_node
		else:
			break
	return total_z


# ==============================================================================
# PROCEDURAL PLACEHOLDER PIXEL-ART BADGE TEXTURES (22x22 with 3px blur padding)
# ==============================================================================

func _get_or_create_badge_texture(icon_id: String) -> ImageTexture:
	if _icon_texture_cache.has(icon_id):
		return _icon_texture_cache[icon_id] as ImageTexture
	var tex: ImageTexture = _create_badge_texture(icon_id)
	_icon_texture_cache[icon_id] = tex
	return tex


func _create_badge_texture(icon_id: String) -> ImageTexture:
	# 22x22 canvas with 3px transparent border so 2D blur shader feathers softly on 480x270.
	var img := Image.create(22, 22, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	var bg_col := Color(0.11, 0.13, 0.21, 0.96)
	var border_col := Color(0.76, 0.84, 0.96, 1.0)
	var icon_main := Color(1.0, 0.94, 0.78, 1.0)
	var icon_accent := Color(0.95, 0.78, 0.30, 1.0)

	match icon_id:
		"attack":
			bg_col = Color(0.24, 0.09, 0.13, 0.96)
			border_col = Color(0.98, 0.48, 0.44, 1.0)
			icon_main = Color(0.95, 0.96, 1.0, 1.0)
			icon_accent = Color(1.0, 0.82, 0.28, 1.0)
		"secondary_attack":
			bg_col = Color(0.26, 0.14, 0.07, 0.96)
			border_col = Color(1.0, 0.68, 0.30, 1.0)
			icon_main = Color(0.96, 0.88, 0.72, 1.0)
			icon_accent = Color(0.74, 0.46, 0.24, 1.0)
		"special":
			bg_col = Color(0.14, 0.10, 0.28, 0.96)
			border_col = Color(0.54, 0.84, 1.0, 1.0)
			icon_main = Color(0.68, 0.96, 1.0, 1.0)
			icon_accent = Color(1.0, 0.92, 0.44, 1.0)
		"duo_trio":
			bg_col = Color(0.24, 0.08, 0.24, 0.96)
			border_col = Color(1.0, 0.62, 0.92, 1.0)
			icon_main = Color(1.0, 0.88, 0.42, 1.0)
			icon_accent = Color(0.98, 0.46, 0.84, 1.0)
		"defend":
			bg_col = Color(0.08, 0.20, 0.19, 0.96)
			border_col = Color(0.46, 0.94, 0.72, 1.0)
			icon_main = Color(0.72, 0.96, 0.88, 1.0)
			icon_accent = Color(0.32, 0.78, 0.95, 1.0)
		"item":
			bg_col = Color(0.11, 0.20, 0.12, 0.96)
			border_col = Color(0.74, 0.95, 0.46, 1.0)
			icon_main = Color(0.42, 0.96, 0.62, 1.0)
			icon_accent = Color(0.96, 0.84, 0.56, 1.0)
		"escape":
			bg_col = Color(0.20, 0.16, 0.10, 0.96)
			border_col = Color(0.96, 0.80, 0.40, 1.0)
			icon_main = Color(1.0, 0.92, 0.62, 1.0)
			icon_accent = Color(0.95, 0.62, 0.30, 1.0)

	# Rounded 16x16 badge centered at pixels [3..18]
	var cx: float = 10.5
	var cy: float = 10.5
	for y: int in range(3, 19):
		for x: int in range(3, 19):
			var dx: float = absf(float(x) - cx)
			var dy: float = absf(float(y) - cy)
			var corner_dist: float = maxf(0.0, dx - 5.0) + maxf(0.0, dy - 5.0)
			if corner_dist > 2.6:
				continue
			var is_outer: bool = (x == 3 or x == 18 or y == 3 or y == 18 or corner_dist > 1.8)
			var is_rim: bool = (x == 4 or x == 17 or y == 4 or y == 17 or corner_dist > 1.0)
			if is_outer:
				img.set_pixel(x, y, Color(0.05, 0.06, 0.10, 0.98))
			elif is_rim:
				img.set_pixel(x, y, border_col)
			else:
				img.set_pixel(x, y, bg_col)

	match icon_id:
		"attack":
			for s: int in range(6):
				img.set_pixel(9 + s, 12 - s, icon_main)
				img.set_pixel(10 + s, 12 - s, icon_main)
			img.set_pixel(15, 6, Color.WHITE)
			img.fill_rect(Rect2i(7, 11, 4, 2), icon_accent)
			img.fill_rect(Rect2i(9, 10, 2, 4), icon_accent)
			img.fill_rect(Rect2i(6, 14, 3, 2), icon_accent)
		"secondary_attack":
			img.fill_rect(Rect2i(7, 6, 8, 4), icon_main)
			img.fill_rect(Rect2i(7, 6, 8, 1), Color.WHITE)
			img.fill_rect(Rect2i(10, 10, 2, 6), icon_accent)
		"special":
			img.fill_rect(Rect2i(10, 6, 2, 10), icon_main)
			img.fill_rect(Rect2i(6, 10, 10, 2), icon_main)
			img.fill_rect(Rect2i(9, 9, 4, 4), icon_accent)
			img.fill_rect(Rect2i(10, 10, 2, 2), Color.WHITE)
		"duo_trio":
			img.fill_rect(Rect2i(8, 6, 2, 6), icon_main)
			img.fill_rect(Rect2i(6, 8, 6, 2), icon_main)
			img.fill_rect(Rect2i(12, 10, 2, 6), icon_accent)
			img.fill_rect(Rect2i(10, 12, 6, 2), icon_accent)
			img.fill_rect(Rect2i(10, 10, 2, 2), Color.WHITE)
		"defend":
			img.fill_rect(Rect2i(7, 6, 8, 5), icon_main)
			img.fill_rect(Rect2i(8, 11, 6, 2), icon_main)
			img.fill_rect(Rect2i(9, 13, 4, 2), icon_main)
			img.fill_rect(Rect2i(10, 15, 2, 1), icon_main)
			img.fill_rect(Rect2i(9, 8, 4, 4), icon_accent)
		"item":
			img.fill_rect(Rect2i(9, 6, 4, 2), icon_accent)
			img.fill_rect(Rect2i(10, 8, 2, 1), Color(0.86, 0.92, 0.98, 1.0))
			img.fill_rect(Rect2i(8, 9, 6, 6), icon_main)
			img.fill_rect(Rect2i(9, 15, 4, 1), icon_main)
			img.fill_rect(Rect2i(9, 10, 2, 2), Color.WHITE)
		"escape":
			for step_idx: int in range(3):
				img.fill_rect(Rect2i(7 + step_idx, 10 - step_idx, 2, 2), icon_main)
				img.fill_rect(Rect2i(7 + step_idx, 10 + step_idx, 2, 2), icon_main)
				img.fill_rect(Rect2i(11 + step_idx, 10 - step_idx, 2, 2), icon_accent)
				img.fill_rect(Rect2i(11 + step_idx, 10 + step_idx, 2, 2), icon_accent)
		_:
			img.fill_rect(Rect2i(9, 9, 4, 4), icon_main)

	return ImageTexture.create_from_image(img)


func _create_target_cursor_arrow_texture() -> ImageTexture:
	var img := Image.create(10, 8, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	for row: int in range(5):
		var start_x: int = row
		var width: int = 10 - row * 2
		if width > 0:
			img.fill_rect(Rect2i(start_x, row + 1, width, 1), Color.WHITE)
	return ImageTexture.create_from_image(img)

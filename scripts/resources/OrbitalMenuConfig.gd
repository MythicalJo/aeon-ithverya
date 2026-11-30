# res://scripts/resources/OrbitalMenuConfig.gd
# Instantiated as res://data/orbital_menu_config.tres so ALL orbital battle menu
# geometry, motion, blur, sorting, sub-menu, and hero animation placeholder knobs
# are editable in Godot's Inspector (Zero Magic Numbers).
class_name OrbitalMenuConfig
extends Resource

@export_group("Orbital Geometry & Motion")
@export_range(16.0, 140.0, 1.0, "suffix:px") var orbit_radius_x: float = 54.0
@export_range(6.0, 80.0, 1.0, "suffix:px") var orbit_radius_y: float = 22.0
@export var orbit_center_offset: Vector2 = Vector2(0.0, -34.0)
@export_range(0.04, 0.6, 0.01, "suffix:s") var rotation_duration: float = 0.16
@export_range(0.04, 0.5, 0.01, "suffix:s") var ring_fade_duration: float = 0.14

@export_group("Depth Blur & Sorting")
@export_range(0.0, 5.0, 0.1) var max_blur_strength: float = 2.5
@export_range(0.3, 1.0, 0.05) var min_back_scale: float = 0.65
@export_range(0.1, 1.0, 0.05) var min_back_opacity: float = 0.55
@export_range(0.2, 1.0, 0.05) var min_back_dim: float = 0.62
@export_range(0.5, 3.0, 0.05) var depth_falloff_curve: float = 1.15
@export_range(0.0, 1.0, 0.05) var front_label_visibility_threshold: float = 0.85
@export_range(1, 50, 1) var front_z_offset: int = 10
@export_range(-50, -1, 1) var back_z_offset: int = -10
@export_range(0.1, 1.0, 0.05) var disabled_opacity_mult: float = 0.52

@export_group("Badge & Focus Label Layout")
@export var focus_label_offset: Vector2 = Vector2(0.0, 18.0)
@export_range(1, 40, 1) var focus_label_z_bonus: int = 8
@export_range(6, 16, 1) var focus_label_font_size: int = 8
@export_range(5, 14, 1) var stance_subtitle_font_size: int = 7
@export_range(0.0, 6.0, 0.5) var front_focus_bob_amplitude: float = 1.5
@export_range(0.0, 12.0, 0.5) var front_focus_bob_speed: float = 4.5

@export_group("Compact Sub-Menu & Target Selector")
@export var submenu_anchor_offset: Vector2 = Vector2(46.0, -76.0)
@export_range(80.0, 260.0, 2.0, "suffix:px") var submenu_min_width: float = 154.0
@export_range(4.0, 64.0, 2.0, "suffix:px") var submenu_viewport_margin: float = 14.0
@export_range(1, 40, 1) var submenu_z_bonus: int = 12
@export_range(6, 14, 1) var submenu_title_font_size: int = 8
@export_range(6, 14, 1) var submenu_item_font_size: int = 8
@export var target_cursor_offset: Vector2 = Vector2(0.0, -78.0)
@export_range(1, 40, 1) var target_cursor_z_bonus: int = 14
@export_range(0.0, 8.0, 0.5) var target_cursor_bob_amplitude: float = 3.0
@export_range(0.0, 16.0, 0.5) var target_cursor_bob_speed: float = 9.0
@export_range(6, 14, 1) var target_label_font_size: int = 8

@export_group("Hero Animation Placeholders")
@export var hero_base_sprite_offset: Vector2 = Vector2(0.0, -32.0)
@export var hero_base_sprite_scale: Vector2 = Vector2(1.0, 1.0)
@export_range(0.0, 6.0, 0.25) var idle_bob_amplitude: float = 1.5
@export_range(0.0, 12.0, 0.25) var idle_bob_speed: float = 4.5
@export_range(0.0, 3.0, 0.05) var idle_phase_step: float = 0.85
@export_range(-8.0, 0.0, 0.5) var active_turn_lift: float = -2.0
@export var select_hold_offset: Vector2 = Vector2(3.0, -31.0)
@export var select_hold_scale: Vector2 = Vector2(1.07, 0.94)
@export_range(0.0, 0.2, 0.01) var select_hold_pulse_amplitude: float = 0.04
@export_range(0.0, 12.0, 0.5) var select_hold_pulse_speed: float = 6.0
@export var select_hold_tint: Color = Color(1.08, 1.14, 1.26, 1.0)
@export_range(0.05, 0.5, 0.01, "suffix:s") var menu_cancel_duration: float = 0.16
@export var menu_cancel_recoil_offset: Vector2 = Vector2(-4.0, -31.0)
@export var menu_cancel_scale: Vector2 = Vector2(0.94, 1.05)
@export var menu_cancel_tint: Color = Color(1.05, 0.92, 0.92, 1.0)

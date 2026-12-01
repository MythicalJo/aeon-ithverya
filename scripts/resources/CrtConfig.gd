# res://scripts/resources/CrtConfig.gd
# Instantiated as res://data/crt_config.tres so Subtle, Classic, and in-game slider
# bounds are directly tunable in Godot's Inspector (Zero Magic Numbers).
class_name CrtConfig
extends Resource

@export_group("Subtle Preset")
@export_range(0.0, 0.25, 0.005) var subtle_curvature: float = 0.012
@export_range(0.0, 0.2, 0.005) var subtle_corner_radius: float = 0.025
@export_range(0.001, 0.05, 0.001) var subtle_corner_softness: float = 0.012
@export_range(0.0, 0.6, 0.01) var subtle_scanline_opacity: float = 0.12
@export_range(90.0, 540.0, 1.0) var subtle_scanline_count: float = 270.0
@export_range(0.0, 1.0, 0.01) var subtle_vignette_strength: float = 0.20
@export_range(0.0, 0.01, 0.0001) var subtle_aberration_amount: float = 0.0022
@export_range(0.8, 1.4, 0.01) var subtle_brightness_boost: float = 1.08

@export_group("Classic Preset")
@export_range(0.0, 0.25, 0.005) var classic_curvature: float = 0.030
@export_range(0.0, 0.2, 0.005) var classic_corner_radius: float = 0.045
@export_range(0.001, 0.05, 0.001) var classic_corner_softness: float = 0.012
@export_range(0.0, 0.6, 0.01) var classic_scanline_opacity: float = 0.24
@export_range(90.0, 540.0, 1.0) var classic_scanline_count: float = 270.0
@export_range(0.0, 1.0, 0.01) var classic_vignette_strength: float = 0.35
@export_range(0.0, 0.01, 0.0001) var classic_aberration_amount: float = 0.0038
@export_range(0.8, 1.4, 0.01) var classic_brightness_boost: float = 1.14

@export_group("In-Game Slider Bounds")
@export_range(0.01, 0.25, 0.005) var max_user_curvature: float = 0.06
@export_range(0.001, 0.01, 0.0005) var max_user_aberration: float = 0.007
@export_range(1, 25, 1) var slider_step_percent: int = 10


func get_preset_params(is_classic: bool) -> Dictionary:
	if is_classic:
		return {
			"curvature": classic_curvature,
			"corner_radius": classic_corner_radius,
			"corner_softness": classic_corner_softness,
			"scanline_opacity": classic_scanline_opacity,
			"scanline_count": classic_scanline_count,
			"vignette_strength": classic_vignette_strength,
			"aberration_amount": classic_aberration_amount,
			"brightness_boost": classic_brightness_boost,
		}
	return {
		"curvature": subtle_curvature,
		"corner_radius": subtle_corner_radius,
		"corner_softness": subtle_corner_softness,
		"scanline_opacity": subtle_scanline_opacity,
		"scanline_count": subtle_scanline_count,
		"vignette_strength": subtle_vignette_strength,
		"aberration_amount": subtle_aberration_amount,
		"brightness_boost": subtle_brightness_boost,
	}


func compute_corner_radius_for_curvature(target_curvature: float, is_classic: bool) -> float:
	var preset_curvature: float = classic_curvature if is_classic else subtle_curvature
	var preset_corner: float = classic_corner_radius if is_classic else subtle_corner_radius
	if target_curvature <= 0.00001:
		return 0.0
	if preset_curvature <= 0.00001:
		return preset_corner
	if target_curvature <= preset_curvature:
		return preset_corner * clampf(target_curvature / preset_curvature, 0.0, 1.0)
	var max_corner: float = maxf(preset_corner, classic_corner_radius)
	var extra_t: float = clampf(
		(target_curvature - preset_curvature) / maxf(max_user_curvature - preset_curvature, 0.0001),
		0.0,
		1.0
	)
	return lerpf(preset_corner, max_corner, extra_t)

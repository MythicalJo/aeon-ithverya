# res://scripts/resources/CrtConfig.gd
# Instantiated as res://data/crt_config.tres so Subtle and Classic CRT filter
# presets are directly tunable in Godot's Inspector (Zero Magic Numbers).
class_name CrtConfig
extends Resource

@export_group("Subtle Preset")
@export_range(0.0, 0.25, 0.005) var subtle_curvature: float = 0.035
@export_range(0.0, 0.2, 0.005) var subtle_corner_radius: float = 0.045
@export_range(0.001, 0.05, 0.001) var subtle_corner_softness: float = 0.012
@export_range(0.0, 0.6, 0.01) var subtle_scanline_opacity: float = 0.14
@export_range(90.0, 540.0, 1.0) var subtle_scanline_count: float = 270.0
@export_range(0.0, 1.0, 0.01) var subtle_vignette_strength: float = 0.20
@export_range(0.0, 0.005, 0.0001) var subtle_aberration_amount: float = 0.0008
@export_range(0.8, 1.4, 0.01) var subtle_brightness_boost: float = 1.08

@export_group("Classic Preset")
@export_range(0.0, 0.25, 0.005) var classic_curvature: float = 0.075
@export_range(0.0, 0.2, 0.005) var classic_corner_radius: float = 0.07
@export_range(0.001, 0.05, 0.001) var classic_corner_softness: float = 0.012
@export_range(0.0, 0.6, 0.01) var classic_scanline_opacity: float = 0.28
@export_range(90.0, 540.0, 1.0) var classic_scanline_count: float = 270.0
@export_range(0.0, 1.0, 0.01) var classic_vignette_strength: float = 0.35
@export_range(0.0, 0.005, 0.0001) var classic_aberration_amount: float = 0.0018
@export_range(0.8, 1.4, 0.01) var classic_brightness_boost: float = 1.14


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

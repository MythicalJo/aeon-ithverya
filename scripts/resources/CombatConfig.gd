# res://scripts/resources/CombatConfig.gd
# Instantiated as res://data/combat_config.tres so ALL tuning knobs are editable in Godot's Inspector.
class_name CombatConfig
extends Resource

@export_group("Turn Order, Damage & Crits")
@export_range(100.0, 10000.0, 50.0) var turn_delay_base_constant: float = 1000.0
@export_range(0.0, 200.0, 5.0) var turn_delay_speed_floor: float = 60.0
@export var prevent_ally_lap_before_all_act: bool = true
@export_range(1.0, 3.0, 0.05) var lucky_crit_multiplier: float = 1.50
@export_range(0.0, 1.0, 0.01) var lucky_base_rate: float = 0.10
@export_range(0.0, 0.5, 0.01) var lucky_min_chance: float = 0.01
@export_range(0.05, 1.0, 0.01) var lucky_max_chance: float = 0.60
@export_range(0, 4, 1) var lucky_min_rating_tier: int = 2
@export_range(0.1, 1.0, 0.05) var downed_partner_evasion_penalty: float = 0.75
@export_range(0, 10, 1) var min_damage_floor: int = 1

@export_group("Offense 5-Tier Windows (Seconds)")
@export_range(0.01, 0.3, 0.005) var offense_excellent_window: float = 0.050
@export_range(0.02, 0.4, 0.005) var offense_great_window: float = 0.095
@export_range(0.03, 0.5, 0.005) var offense_good_window: float = 0.145
@export_range(0.04, 0.6, 0.005) var offense_ok_window: float = 0.210

@export_group("Offense 5-Tier Multipliers")
@export_range(1.0, 3.5, 0.05) var rating_excellent_mult: float = 2.00
@export_range(1.0, 3.0, 0.05) var rating_great_mult: float = 1.70
@export_range(1.0, 2.5, 0.05) var rating_good_mult: float = 1.40
@export_range(0.5, 2.0, 0.05) var rating_ok_mult: float = 1.15
@export_range(0.1, 2.0, 0.05) var rating_miss_mult: float = 1.00

@export_group("Offense 5-Tier Flavor Text Labels")
@export var rating_miss_label: String = "oof.."
@export var rating_ok_label: String = "nice!"
@export var rating_good_label: String = "awesome!"
@export var rating_great_label: String = "extreme!"
@export var rating_excellent_label: String = "outstanding!"

@export_group("Defense Timing Windows (Seconds)")
@export_range(0.01, 0.5, 0.005) var dodge_perfect_window: float = 0.065
@export_range(0.02, 0.6, 0.005) var dodge_good_window: float = 0.150
@export_range(0.01, 0.5, 0.005) var parry_perfect_window: float = 0.045
@export_range(0.02, 0.6, 0.005) var parry_good_window: float = 0.105

@export_group("Whiff Lockout Fatigue (Seconds)")
@export_range(0.0, 2.0, 0.05) var dodge_whiff_lockout: float = 0.50
@export_range(0.0, 2.0, 0.05) var parry_whiff_lockout: float = 0.60
@export_range(0.05, 0.5, 0.01) var whiff_motion_duration: float = 0.16

@export_group("Regular Attack Defense Reduction (0.0 - 1.0)")
@export_range(0.0, 1.0, 0.05) var regular_dodge_perfect_reduction: float = 1.00
@export_range(0.0, 1.0, 0.05) var regular_dodge_good_reduction: float = 0.75
@export_range(0.0, 1.0, 0.05) var regular_parry_perfect_reduction: float = 0.80
@export_range(0.0, 1.0, 0.05) var regular_parry_good_reduction: float = 0.45

@export_group("Special Attack Defense Reduction (0.0 - 1.0)")
@export_range(0.0, 1.0, 0.05) var special_guard_perfect_reduction: float = 0.85
@export_range(0.0, 1.0, 0.05) var special_guard_good_reduction: float = 0.60
@export_range(0.0, 1.0, 0.05) var special_parry_perfect_reduction: float = 0.50
@export_range(0.0, 1.0, 0.05) var special_parry_good_reduction: float = 0.25

@export_group("Parry Counter Multipliers")
@export_range(0.0, 3.0, 0.05) var regular_parry_perfect_counter_mult: float = 0.80
@export_range(0.0, 3.0, 0.05) var regular_parry_good_counter_mult: float = 0.35
@export_range(0.0, 3.0, 0.05) var special_parry_perfect_counter_mult: float = 0.90
@export_range(0.0, 3.0, 0.05) var special_parry_good_counter_mult: float = 0.40

@export_group("Offense Multipliers")
@export_range(1.0, 3.0, 0.05) var timed_strike_excellent_mult: float = 2.00
@export_range(1.0, 3.0, 0.05) var timed_strike_good_mult: float = 1.40
@export_range(0.5, 2.0, 0.05) var timed_strike_miss_mult: float = 1.00
@export_range(1.0, 3.0, 0.05) var charge_peak_excellent_mult: float = 2.00
@export_range(1.0, 3.0, 0.05) var charge_early_good_mult: float = 1.40
@export_range(0.1, 1.5, 0.05) var charge_overcharge_miss_mult: float = 1.00
@export_range(1.0, 2.5, 0.05) var armor_break_damage_mult: float = 1.20
@export_range(0.1, 1.0, 0.05) var charge_great_threshold_ratio: float = 0.75
@export_range(0.1, 1.0, 0.05) var charge_good_threshold_ratio: float = 0.45
@export_range(0.0, 0.2, 0.01) var charge_post_peak_great_grace: float = 0.05

@export_group("Duo & Trio Combos")
@export_range(0.01, 0.4, 0.005) var rhythm_excellent_window: float = 0.050
@export_range(0.02, 0.5, 0.005) var rhythm_good_window: float = 0.145
@export_range(1.0, 3.0, 0.05) var rhythm_excellent_mult: float = 2.00
@export_range(1.0, 3.0, 0.05) var rhythm_good_mult: float = 1.40
@export_range(0.1, 1.5, 0.05) var rhythm_miss_mult: float = 1.00
@export var rhythm_miss_breaks_chain: bool = true
@export_range(0.0, 0.1, 0.005) var bond_duo_window_per_rank: float = 0.015
@export_range(0.05, 0.6, 0.01) var rhythm_beat_pulse_scale: float = 0.24
@export var rhythm_strike_lunge_offset: Vector2 = Vector2(-52.0, 0.0)
@export_range(0.05, 0.6, 0.01) var rhythm_return_duration: float = 0.28

@export_group("Team Blast Escalating Chain & Tempo")
@export_range(1, 4, 1) var team_blast_hits_per_tier_step: int = 1
@export_range(0.50, 0.98, 0.02) var team_blast_tempo_decay_per_hit: float = 0.84
@export_range(0.12, 0.60, 0.02) var team_blast_min_beat_interval: float = 0.22

@export_group("Boss Multi-Beat Attacks")
@export_range(0.05, 0.8, 0.01) var boss_beat_return_duration: float = 0.20
@export var boss_regular_telegraph_color: Color = Color(1.0, 0.88, 0.2, 1.0)
@export var boss_special_telegraph_color: Color = Color(0.92, 0.22, 0.72, 1.0)

@export_group("Defend Stance Bonuses")
@export_range(0.0, 0.3, 0.005) var reflex_boost_window_bonus: float = 0.040
@export_range(1.0, 3.0, 0.05) var empower_next_damage_mult: float = 1.35
@export_range(0.0, 0.2, 0.005) var empower_next_window_bonus: float = 0.030
@export_range(0, 50, 1) var sp_battery_regen_amount: int = 8
@export_range(0.1, 1.0, 0.05) var sp_battery_damage_scale: float = 0.85
@export_range(0.1, 1.0, 0.05) var ally_cover_damage_scale: float = 0.80

@export_group("Skill Tree Bonuses")
@export_range(0.0, 0.2, 0.005) var agile_dodge_window_bonus: float = 0.020
@export_range(0, 5, 1) var agile_bonus_chain_hits: int = 1
@export_range(0.0, 0.2, 0.005) var bulwark_parry_window_bonus: float = 0.020
@export_range(0.0, 2.0, 0.05) var bulwark_counter_damage_bonus: float = 0.25

@export_group("Bond Perks")
@export_range(0.0, 0.2, 0.005) var bond_timing_boost_bonus: float = 0.015
@export_range(0.1, 3.0, 0.05) var bond_watch_out_counter_mult: float = 0.50
@export_range(1, 10, 1) var bond_watch_out_survive_hp: int = 1
@export_range(0, 5, 1) var bond_watch_out_uses_per_battle: int = 1

@export_group("Escape Mash Settings")
@export_range(0.5, 5.0, 0.1) var escape_duration: float = 2.0
@export_range(3.0, 30.0, 1.0) var escape_base_presses: float = 10.0
@export_range(0.0, 1.0, 0.05) var escape_streak_mult_step: float = 0.25
@export_range(0.0, 10.0, 0.25) var escape_bar_decay_rate: float = 1.5
@export_range(0.0, 10.0, 0.1) var escape_enemy_stun_duration: float = 2.5
@export_range(40.0, 360.0, 10.0, "suffix:px") var escape_sprint_distance: float = 160.0
@export_range(0.15, 1.5, 0.05, "suffix:s") var escape_sprint_duration: float = 0.45

@export_group("Game Feel (Hitstop & Shake)")
@export_range(0.0, 0.3, 0.01) var hitstop_good: float = 0.04
@export_range(0.0, 0.3, 0.01) var hitstop_great: float = 0.065
@export_range(0.0, 0.3, 0.01) var hitstop_excellent: float = 0.09
@export_range(0.0, 20.0, 0.5) var camera_shake_strength: float = 4.0
@export_range(0.05, 0.5, 0.01) var camera_shake_duration: float = 0.16
@export_range(0.0, 0.15, 0.005) var camera_zoom_punch: float = 0.035

@export_group("Turn Flow & Pacing (Seconds)")
@export_range(0.1, 2.0, 0.05) var battle_start_delay: float = 0.55
@export_range(0.1, 2.0, 0.05) var resolve_damage_delay: float = 0.45
@export_range(0.1, 1.0, 0.02) var player_return_duration: float = 0.30
@export_range(0.1, 1.0, 0.02) var hammer_swing_duration: float = 0.20
@export_range(0.1, 1.0, 0.02) var enemy_return_duration: float = 0.32
@export_range(0.1, 1.0, 0.02) var dodge_hop_duration: float = 0.34
@export_range(10.0, 80.0, 2.0) var dodge_hop_height: float = 52.0

@export_group("Battle Camera & Layout")
@export_range(0.5, 1.5, 0.02) var battle_camera_zoom: float = 1.0
@export var show_debug_target_tell: bool = true
@export var show_debug_combat_text: bool = true
@export_range(3, 8, 1) var turn_queue_preview_count: int = 5
@export_range(0.0, 40.0, 1.0) var enemy_telegraph_pullback_distance: float = 20.0
@export_range(0.0, 0.5, 0.02) var enemy_telegraph_aim_tilt_radians: float = 0.16
@export_range(0.0, 20.0, 1.0) var enemy_telegraph_line_width: float = 2.0
@export var slot_prompt_badges: PackedStringArray = PackedStringArray(["[Z/A]", "[X/B]", "[C/X]"])

@export_group("Contextual Action Button Prompt")
@export var action_prompt_hud_offset: Vector2 = Vector2(4.0, 8.0)
@export_range(0.5, 4.0, 0.1) var action_prompt_scale: float = 1.6
@export_range(0.5, 12.0, 0.25, "suffix:Hz") var action_prompt_pulse_hz: float = 3.5
@export_range(0.0, 6.0, 0.25, "suffix:px") var action_prompt_bob_amplitude: float = 1.5
@export_range(0.04, 0.5, 0.02, "suffix:s") var action_prompt_press_flash_duration: float = 0.14
@export var action_prompt_normal_tint: Color = Color(1.0, 0.94, 0.56, 1.0)
@export var action_prompt_pressed_tint: Color = Color(1.25, 1.25, 1.25, 1.0)
@export var action_prompt_parry_tint: Color = Color(0.55, 0.92, 1.0, 1.0)

@export_group("Actor Scale & Combat Offsets")
@export var enemy_base_sprite_offset: Vector2 = Vector2(0.0, -16.0)
@export var enemy_base_sprite_scale: Vector2 = Vector2(1.0, 1.0)
@export var timed_strike_target_offset: Vector2 = Vector2(-4.0, -26.0)
@export var timed_strike_ground_offset: Vector2 = Vector2(-4.0, 0.0)
@export var charge_approach_offset: Vector2 = Vector2(-28.0, 0.0)
@export var enemy_lunge_regular_offset: Vector2 = Vector2(12.0, 1.0)
@export var enemy_lunge_special_offset: Vector2 = Vector2(22.0, 0.0)
@export var floating_text_head_offset: Vector2 = Vector2(0.0, -44.0)
@export var floating_text_torso_offset: Vector2 = Vector2(0.0, -26.0)
@export var target_arrow_base_offset: Vector2 = Vector2(0.0, -44.0)
@export_range(20.0, 100.0, 2.0, "suffix:px") var charge_bar_width: float = 40.0

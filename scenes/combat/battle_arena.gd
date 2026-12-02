extends Node2D

## Interactive 2D Battle Arena Controller (Mario & Luigi Style + Multi-Member Party + Power System).
## Spawns every CharacterData currently in GameState.active_party at editable Marker2D slots,
## pulls Regular, Special, and Team Blast skills from GameState.get_unlocked_skills(), routes per-hero dedicated
## buttons (combat_hero_1/2/3 + combat_parry_mod), renders enemy target tells & reticles,
## and frames the full arena with CombatConfig.battle_camera_zoom.

enum BattleState {
	BATTLE_START,
	TURN_QUEUE_NEXT,
	PLAYER_MENU,
	PLAYER_ACTION_EXEC,
	ESCAPE_MASH,
	ENEMY_TELEGRAPH,
	ENEMY_ATTACK_EXEC,
	RESOLVE_DAMAGE,
	CHECK_VICTORY_OR_DEFEAT,
	VICTORY,
	DEFEAT,
}

enum MenuPage {
	ORBITAL_ROOT,
	ATTACK_LIST,
	SPECIAL_LIST,
	DUO_TRIO_LIST,
	ITEM_LIST,
	TARGET_SELECT,
}

enum OffensePhase {
	APPROACH,
	IMPACT_GRACE,
	BOUNCE,
	WAIT_CHARGE_HOLD,
	CHARGING,
	SWING,
	RHYTHM_BEAT,
	RHYTHM_GRACE,
	RHYTHM_RETURN,
	RETURN,
}

enum DefenseState {
	NONE,
	ACTIVE_POSE,
	LOCKOUT,
}

enum DefenseChoice {
	NONE,
	DODGE_OR_GUARD,
	PARRY,
}

enum DefenseGrade {
	MISS,
	GOOD,
	PERFECT,
}

enum OffenseRating {
	MISS,
	OK,
	GOOD,
	GREAT,
	EXCELLENT,
}


class PartyUnit:
	var data: CharacterData
	var index: int = 0
	var home_pos: Vector2 = Vector2.ZERO
	var max_hp: int = 50
	var hp: int = 50
	var max_sp: int = 20
	var sp: int = 20
	var is_downed: bool = false
	var action_value: float = 0.0
	var acted_in_party_cycle: bool = false
	var speed_modifier: float = 1.0
	var stance_active: bool = false
	var active_stance_type: CharacterData.DefendStanceType = CharacterData.DefendStanceType.REFLEX_BOOST
	var empower_next_active: bool = false
	var ally_cover_ready: bool = false
	var has_escaped: bool = false
	var flash_timer: float = 0.0
	var lockout_timer: float = 0.0
	var lockout_elapsed: float = 0.0
	var lockout_is_parry: bool = false

	var actor_root: Node2D
	var shadow: Sprite2D
	var sprite: Sprite2D
	var hammer: Sprite2D
	var target_reticle: Sprite2D
	var target_arrow: Sprite2D
	var target_prompt_panel: PanelContainer
	var target_prompt_label: Label
	var target_prompt_style: StyleBoxFlat
	var slot_badge_wrap: CenterContainer
	var slot_badge_panel: PanelContainer
	var slot_badge_label: Label
	var slot_badge_style: StyleBoxFlat
	var lockout_label: Label
	var charge_bar_root: Node2D
	var charge_bar_fill: ColorRect
	var charge_bar_peak: ColorRect
	var charge_stage_label: Label

	var card_panel: PanelContainer
	var name_label: Label
	var hp_bar: ProgressBar
	var hp_label: Label
	var sp_bar: ProgressBar
	var sp_label: Label
	var status_label: Label

	# Optional animation nodes (auto-bound if present; safe procedural fallback otherwise)
	var anim_player: AnimationPlayer = null
	var animated_sprite: AnimatedSprite2D = null
	var current_battle_anim: String = "battle_idle"
	var anim_elapsed: float = 0.0
	var using_node_anim: bool = false
	var sprite_tint: Color = Color.WHITE

	func is_alive() -> bool:
		return hp > 0 and not is_downed

	func is_in_battle() -> bool:
		return is_alive() and not has_escaped

	func bind_animation_nodes() -> void:
		anim_player = null
		animated_sprite = null
		if actor_root == null:
			return
		var ap := actor_root.get_node_or_null("AnimationPlayer")
		if ap is AnimationPlayer:
			anim_player = ap as AnimationPlayer
		else:
			for child: Node in actor_root.get_children():
				if child is AnimationPlayer:
					anim_player = child as AnimationPlayer
					break
		var anim_sp := actor_root.get_node_or_null("AnimatedSprite2D")
		if anim_sp is AnimatedSprite2D:
			animated_sprite = anim_sp as AnimatedSprite2D
		else:
			for child: Node in actor_root.get_children():
				if child is AnimatedSprite2D:
					animated_sprite = child as AnimatedSprite2D
					break

	func has_animated_sprite() -> bool:
		return animated_sprite != null and animated_sprite.visible and animated_sprite.sprite_frames != null

	func get_active_visual() -> CanvasItem:
		if has_animated_sprite():
			return animated_sprite
		return sprite

	func get_visual_base_offset(menu_config: OrbitalMenuConfig) -> Vector2:
		if has_animated_sprite():
			return Vector2.ZERO
		return menu_config.hero_base_sprite_offset if menu_config != null else Vector2(0.0, -16.0)

	func setup_animated_visual(frames: SpriteFrames, tint: Color = Color.WHITE) -> void:
		sprite_tint = tint
		if frames != null and animated_sprite != null:
			animated_sprite.sprite_frames = frames
			animated_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			animated_sprite.centered = true
			animated_sprite.position = Vector2.ZERO
			animated_sprite.offset = HeroSpriteFramesBuilder.compute_feet_offset(frames, &"battle_idle")
			animated_sprite.modulate = sprite_tint
			animated_sprite.visible = true
			if sprite != null:
				sprite.visible = false
			play_battle_anim("battle_idle")
		else:
			if animated_sprite != null:
				animated_sprite.visible = false
			if sprite != null:
				sprite.visible = true

	func set_visual_modulate(col: Color) -> void:
		if has_animated_sprite():
			animated_sprite.modulate = sprite_tint * col
		elif sprite != null:
			sprite.modulate = col

	func set_visual_flip_h(flipped: bool) -> void:
		if animated_sprite != null:
			animated_sprite.flip_h = flipped
		if sprite != null:
			sprite.flip_h = flipped

	func set_visual_scale(s: Vector2) -> void:
		if has_animated_sprite():
			animated_sprite.scale = s
		elif sprite != null:
			sprite.scale = s

	func set_visual_rotation(rot: float) -> void:
		if has_animated_sprite():
			animated_sprite.rotation = rot
		elif sprite != null:
			sprite.rotation = rot

	func set_visual_position(pos: Vector2) -> void:
		if has_animated_sprite():
			animated_sprite.position = pos
		elif sprite != null:
			sprite.position = pos

	func set_visual_delta_pos(delta_offset: Vector2, menu_config: OrbitalMenuConfig) -> void:
		set_visual_position(get_visual_base_offset(menu_config) + delta_offset)

	func play_battle_anim(anim_name: String, speed_scale: float = 1.0) -> void:
		current_battle_anim = anim_name
		anim_elapsed = 0.0
		using_node_anim = false

		var clamped_speed: float = maxf(0.1, speed_scale)
		if anim_player != null and anim_player.has_animation(anim_name):
			anim_player.speed_scale = clamped_speed
			anim_player.play(anim_name)
			using_node_anim = true
			return
		if has_animated_sprite():
			animated_sprite.speed_scale = clamped_speed
			if animated_sprite.sprite_frames.has_animation(anim_name):
				animated_sprite.play(anim_name)
				using_node_anim = true
				return
			if anim_name == "menu_cancel" and animated_sprite.sprite_frames.has_animation(&"battle_idle"):
				animated_sprite.speed_scale = 1.0
				animated_sprite.play(&"battle_idle")
				using_node_anim = true
				return

	func tick_node_anim(allow_auto_idle: bool) -> void:
		if not has_animated_sprite() or has_escaped:
			return
		if not is_alive():
			animated_sprite.stop()
			return
		if allow_auto_idle and current_battle_anim in ["battle_attack", "battle_dodge", "battle_hit"]:
			if not animated_sprite.is_playing():
				play_battle_anim("battle_idle")

	func update_battle_anim(
		delta: float,
		menu_config: OrbitalMenuConfig,
		is_active: bool,
		base_tint: Color,
		clock: float
	) -> void:
		if get_active_visual() == null or menu_config == null or has_escaped:
			return
		if not is_alive():
			var ko_y: float = 2.0 if has_animated_sprite() else 8.0
			set_visual_delta_pos(Vector2(0.0, ko_y), menu_config)
			set_visual_scale(menu_config.hero_base_sprite_scale)
			set_visual_rotation(-PI * 0.5)
			if flash_timer <= 0.0:
				set_visual_modulate(Color(0.45, 0.42, 0.48, 0.55))
			return
		set_visual_rotation(0.0)

		anim_elapsed += delta
		var base_pos: Vector2 = get_visual_base_offset(menu_config)
		var base_scale: Vector2 = menu_config.hero_base_sprite_scale

		if using_node_anim:
			if current_battle_anim == "menu_cancel":
				var dur: float = maxf(0.02, menu_config.menu_cancel_duration)
				var u: float = clampf(anim_elapsed / dur, 0.0, 1.0)
				var recoil_weight: float = sin(u * PI)
				var delta_recoil: Vector2 = menu_config.menu_cancel_recoil_offset - menu_config.hero_base_sprite_offset
				set_visual_position(base_pos + delta_recoil * recoil_weight)
				set_visual_scale(base_scale.lerp(menu_config.menu_cancel_scale, recoil_weight))
				if flash_timer <= 0.0:
					set_visual_modulate(base_tint.lerp(base_tint * menu_config.menu_cancel_tint, recoil_weight))
				if anim_elapsed >= dur:
					set_visual_position(base_pos)
					set_visual_scale(base_scale)
					play_battle_anim("battle_idle")
				return
			var lift_y: float = menu_config.active_turn_lift if (is_active and current_battle_anim == "battle_idle") else 0.0
			set_visual_position(Vector2(base_pos.x, base_pos.y + lift_y))
			set_visual_scale(base_scale)
			if flash_timer <= 0.0:
				set_visual_modulate(base_tint)
			return

		match current_battle_anim:
			"select_hold":
				var pulse: float = sin(anim_elapsed * menu_config.select_hold_pulse_speed) * menu_config.select_hold_pulse_amplitude
				set_visual_position(menu_config.select_hold_offset)
				set_visual_scale(Vector2(
					menu_config.select_hold_scale.x * (1.0 + pulse),
					menu_config.select_hold_scale.y * (1.0 - pulse)
				))
				if flash_timer <= 0.0:
					set_visual_modulate(base_tint * menu_config.select_hold_tint)
			"menu_cancel":
				var dur: float = maxf(0.02, menu_config.menu_cancel_duration)
				var u: float = clampf(anim_elapsed / dur, 0.0, 1.0)
				var recoil_weight: float = sin(u * PI)
				var idle_pos: Vector2 = base_pos + Vector2(0.0, menu_config.active_turn_lift if is_active else 0.0)
				set_visual_position(idle_pos.lerp(menu_config.menu_cancel_recoil_offset, recoil_weight))
				set_visual_scale(base_scale.lerp(menu_config.menu_cancel_scale, recoil_weight))
				if flash_timer <= 0.0:
					set_visual_modulate(base_tint.lerp(base_tint * menu_config.menu_cancel_tint, recoil_weight))
				if anim_elapsed >= dur:
					play_battle_anim("battle_idle")
			_:
				var phase_offset: float = float(index) * menu_config.idle_phase_step
				var lift: float = menu_config.active_turn_lift if is_active else 0.0
				var bob: float = sin(clock * menu_config.idle_bob_speed + phase_offset) * menu_config.idle_bob_amplitude
				set_visual_position(Vector2(base_pos.x, base_pos.y + lift + bob))
				set_visual_scale(base_scale)
				if flash_timer <= 0.0:
					set_visual_modulate(base_tint)


const FLOATING_TEXT_SCRIPT := preload("res://scenes/combat/floating_text.gd")
const HERO_INPUT_ACTIONS: Array[StringName] = [
	&"combat_hero_1",
	&"combat_hero_2",
	&"combat_hero_3",
]

@export var combat_config: CombatConfig = preload("res://data/combat_config.tres")
@export var orbital_menu_config: OrbitalMenuConfig = preload("res://data/orbital_menu_config.tres")
@export var fallback_character: CharacterData = preload("res://data/characters/hero_1.tres")
@export var enemy_moves: Array[EnemyMoveData] = [
	preload("res://data/skills/_placeholders/enemy_low_sweep.tres"),
	preload("res://data/skills/_placeholders/enemy_direct_lunge.tres"),
]

@export_group("Default Enemy Stats")
@export_range(1, 99999, 1) var enemy_max_hp: int = 95
@export_range(1, 999, 1) var default_enemy_pow: int = 11
@export_range(1, 999, 1) var default_enemy_def: int = 10
@export_range(1, 999, 1) var default_enemy_speed: int = 11
@export_range(1, 999, 1) var default_enemy_luck: int = 9

@export_group("Consumables")
@export_range(0, 99, 1) var starting_potions: int = 2
@export_range(1, 999, 1) var potion_heal_amount: int = 25
@export_range(0, 99, 1) var starting_revives: int = 1
@export_range(0.1, 1.0, 0.05) var revive_hp_ratio: float = 0.50

@export_group("Party Formation")
@export var ally_cover_intercept_offset: Vector2 = Vector2(14.0, 1.0)

# Scene nodes
@onready var _camera: Camera2D = $Camera2D
@onready var _party_slot_markers: Array[Marker2D] = [
	$FormationMarkers/PartySlot1,
	$FormationMarkers/PartySlot2,
	$FormationMarkers/PartySlot3,
]
@onready var _enemy_slot_marker: Marker2D = $FormationMarkers/EnemySlot1
@onready var _telegraph_line: Line2D = $TelegraphLine
@onready var _carry_tether_line: Line2D = $CarryTetherLine
@onready var _actors_root: Node2D = $Actors
@onready var _orbital_menu: Node2D = $OrbitalBattleMenu
@onready var _effects_layer: Node2D = $EffectsLayer
@onready var _player_actor_template: Node2D = $Actors/PlayerActor

@onready var _enemy_actor: Node2D = $Actors/EnemyActor
@onready var _enemy_shadow: Sprite2D = $Actors/EnemyActor/Shadow
@onready var _enemy_sprite: Sprite2D = $Actors/EnemyActor/Sprite
@onready var _telegraph_panel: PanelContainer = $Actors/EnemyActor/TelegraphPanel
@onready var _telegraph_label: Label = $Actors/EnemyActor/TelegraphPanel/TelegraphLabel

# HUD nodes
@onready var _party_cards_box: HBoxContainer = $HUD/Root/TopBar/PartyCards
@onready var _player_card_template: PanelContainer = $HUD/Root/TopBar/PartyCards/PlayerCard

@onready var _enemy_name_label: Label = $HUD/Root/TopBar/EnemyCard/VBox/NameLabel
@onready var _enemy_hp_bar: ProgressBar = $HUD/Root/TopBar/EnemyCard/VBox/HPBar
@onready var _enemy_hp_label: Label = $HUD/Root/TopBar/EnemyCard/VBox/HPLabel
@onready var _enemy_status_label: Label = $HUD/Root/TopBar/EnemyCard/VBox/StatusLabel

@onready var _banner_panel: PanelContainer = $HUD/Root/BannerPanel
@onready var _banner_label: Label = $HUD/Root/BannerPanel/BannerLabel
@onready var _turn_order_panel: PanelContainer = $HUD/Root/TurnOrderPanel
@onready var _turn_order_label: Label = $HUD/Root/TurnOrderPanel/TurnOrderLabel
@onready var _bottom_row: HBoxContainer = $HUD/Root/BottomRow
@onready var _info_label: Label = $HUD/Root/BottomRow/InfoPanel/InfoLabel

@onready var _result_overlay: PanelContainer = $HUD/Root/ResultOverlay
@onready var _result_title_label: Label = $HUD/Root/ResultOverlay/VBox/TitleLabel
@onready var _result_detail_label: Label = $HUD/Root/ResultOverlay/VBox/DetailLabel
@onready var _result_prompt_label: Label = $HUD/Root/ResultOverlay/VBox/PromptLabel

@onready var _escape_panel: PanelContainer = $HUD/Root/EscapePanel
@onready var _escape_prompt_label: Label = $HUD/Root/EscapePanel/VBox/PromptLabel
@onready var _escape_mash_bar: ProgressBar = $HUD/Root/EscapePanel/VBox/MashBar
@onready var _escape_timer_label: Label = $HUD/Root/EscapePanel/VBox/TimerLabel
@onready var _action_prompt: Node2D = $HUD/ActionButtonPrompt

# Dynamic party state
var _party_units: Array[PartyUnit] = []
var _active_unit: PartyUnit = null
var _target_unit: PartyUnit = null
var _defender_unit: PartyUnit = null
var _defender_anchor_pos: Vector2 = Vector2.ZERO

# Shared procedural textures & styles
var _shadow_texture: ImageTexture = null
var _hammer_texture: ImageTexture = null
var _target_arrow_texture: ImageTexture = null
var _target_reticle_texture: ImageTexture = null
var _card_style_normal: StyleBoxFlat = null
var _card_style_active: StyleBoxFlat = null
var _card_style_ko: StyleBoxFlat = null

# Scene-anchored layout positions read from Marker2D / Camera2D
var _enemy_home: Vector2 = Vector2.ZERO
var _camera_base_pos: Vector2 = Vector2.ZERO

# Battle runtime state
var _state: BattleState = BattleState.BATTLE_START
var _state_timer: float = 0.0
var _enemy_action_value: float = 0.0
var _enemy_speed_modifier: float = 1.0
var _current_turn_actor_label: String = ""
var _enemy_move_cursor: int = 0

var _enemy_hp: int = 75
var _enemy_pow: int = 12
var _enemy_def: int = 10
var _enemy_speed: int = 18
var _enemy_luck: int = 8
var _potions_left: int = 2
var _revives_left: int = 1
var _enemy_name: String = "Slime Sentinel"
var _enemy_staggered: bool = false

# Menu state
var _menu_page: MenuPage = MenuPage.ORBITAL_ROOT
var _pending_action_kind: String = ""
var _pending_attack: AttackData = null
var _target_return_page: MenuPage = MenuPage.ORBITAL_ROOT
var _menu_anim_clock: float = 0.0
var _last_focused_orbital_opt: Dictionary = {}
var _last_focused_submenu_item: Dictionary = {}
var _last_focused_target: Dictionary = {}

# Offense action command state
var _active_attack: AttackData = null
var _offense_phase: OffensePhase = OffensePhase.APPROACH
var _offense_timer: float = 0.0
var _current_chain_hit: int = 1
var _timed_press_recorded: bool = false
var _timed_press_offset: float = 999.0
var _timed_press_too_early: bool = false
var _charge_elapsed: float = 0.0
var _pending_hammer_rating: OffenseRating = OffenseRating.MISS
var _offense_start_pos: Vector2 = Vector2.ZERO
var _offense_target_pos: Vector2 = Vector2.ZERO
var _attack_had_excellent: bool = false
var _cumulative_rating_score_sum: float = 0.0
var _cumulative_rating_hits: int = 0

# Duo / Trio Rhythm Combo runtime state
var _rhythm_slots: Array[int] = []
var _rhythm_intervals: Array[float] = []
var _rhythm_beat_index: int = 0
var _rhythm_beat_elapsed: float = 0.0
var _rhythm_grace_timer: float = 0.0
var _rhythm_press_recorded: bool = false
var _rhythm_press_offset: float = 999.0
var _rhythm_press_too_early: bool = false
var _rhythm_hits_landed: int = 0
var _rhythm_consecutive_hits: int = 0
var _rhythm_base_beat_interval: float = 0.46
var _rhythm_current_beat_interval: float = 0.46
var _rhythm_chain_broken: bool = false
var _rhythm_bond_window_bonus: float = 0.0
var _rhythm_beat_start_pos: Vector2 = Vector2.ZERO
var _rhythm_return_starts: Dictionary = {}

# Enemy attack & 3-grade player defense state
var _encounter_data: EncounterData = null
var _active_enemy_move: EnemyMoveData = null
var _lunge_elapsed: float = 0.0
var _lunge_resolved: bool = false
var _in_late_grace: bool = false
var _late_grace_timer: float = 0.0
var _enemy_returning: bool = false
var _enemy_return_timer: float = 0.0
var _enemy_return_start: Vector2 = Vector2.ZERO
var _enemy_hits_remaining: int = 1

# Boss Multi-Beat (BOSS_DUO_TRIO) runtime state
var _is_multi_beat_move: bool = false
var _boss_beat_index: int = 0
var _boss_beat_count: int = 1
var _boss_current_beat_tier: EnemyMoveData.AttackTier = EnemyMoveData.AttackTier.REGULAR
var _boss_current_beat_delay: float = 0.65
var _boss_cycle_target_cursor: int = 0
var _boss_locked_single_target: PartyUnit = null
var _boss_continuing_beat: bool = false

var _defense_state: DefenseState = DefenseState.NONE
var _defense_choice: DefenseChoice = DefenseChoice.NONE
var _defense_grade: DefenseGrade = DefenseGrade.MISS
var _defense_pose_timer: float = 0.0

# Visual feedback: hitstop, hit flashes, camera shake
var _hitstop_timer: float = 0.0
var _enemy_flash_timer: float = 0.0
var _shake_intensity: float = 0.0
var _shake_duration: float = 0.0
var _shake_elapsed: float = 0.0
var _zoom_punch: float = 0.0

# Telemetry for result summary
var _excellent_count: int = 0
var _lucky_count: int = 0
var _counter_count: int = 0
var _bond_watch_out_uses_left: int = 0
var _rng := RandomNumberGenerator.new()

# Active Escape mash state
var _escape_required_presses: float = 10.0
var _escape_progress: float = 0.0
var _escape_time_left: float = 0.0
var _escape_resolved: bool = false
var _escape_succeeded: bool = false
var _escape_exit_timer: float = 0.0


func _ready() -> void:
	_rng.randomize()
	if combat_config == null:
		combat_config = CombatConfig.new()
	if orbital_menu_config == null:
		orbital_menu_config = OrbitalMenuConfig.new()
	if fallback_character == null:
		fallback_character = CharacterData.new()

	_setup_orbital_menu()

	_enemy_hp = enemy_max_hp
	_enemy_pow = maxi(1, default_enemy_pow)
	_enemy_def = maxi(1, default_enemy_def)
	_enemy_speed = maxi(1, default_enemy_speed)
	_enemy_luck = maxi(1, default_enemy_luck)
	_enemy_speed_modifier = 1.0
	_potions_left = starting_potions
	_revives_left = starting_revives
	_bond_watch_out_uses_left = combat_config.bond_watch_out_uses_per_battle if _has_bond_watch_out() else 0

	var encounter: Dictionary = GameState.current_encounter
	var enc_res_path: String = str(encounter.get("encounter_resource_path", ""))
	if not enc_res_path.is_empty() and ResourceLoader.exists(enc_res_path):
		var loaded_enc: Resource = ResourceLoader.load(enc_res_path)
		if loaded_enc is EncounterData:
			_encounter_data = loaded_enc as EncounterData
	elif encounter.get("encounter_data") is EncounterData:
		_encounter_data = encounter.get("encounter_data") as EncounterData

	if _encounter_data != null:
		_enemy_name = _encounter_data.enemy_name
		enemy_max_hp = maxi(1, _encounter_data.max_hp)
		_enemy_hp = enemy_max_hp
		_enemy_pow = maxi(1, _encounter_data.enemy_pow)
		_enemy_def = maxi(1, _encounter_data.enemy_def)
		_enemy_speed = maxi(1, _encounter_data.enemy_speed)
		_enemy_luck = maxi(1, _encounter_data.enemy_luck)
		if not _encounter_data.moves.is_empty():
			enemy_moves = _encounter_data.moves.duplicate()
		GameState.can_escape = _encounter_data.can_escape
		GameState.encounter_escape_multiplier = maxf(0.1, _encounter_data.encounter_escape_multiplier)
	else:
		if encounter.has("enemy_name") and str(encounter["enemy_name"]) != "":
			_enemy_name = str(encounter["enemy_name"])
		if encounter.has("enemy_hp"):
			enemy_max_hp = maxi(1, int(encounter["enemy_hp"]))
			_enemy_hp = enemy_max_hp
		if encounter.has("enemy_pow"):
			_enemy_pow = maxi(1, int(encounter["enemy_pow"]))
		elif encounter.has("base_attack"):
			_enemy_pow = maxi(1, int(encounter["base_attack"]))
		if encounter.has("enemy_def"):
			_enemy_def = maxi(1, int(encounter["enemy_def"]))
		if encounter.has("enemy_speed"):
			_enemy_speed = maxi(1, int(encounter["enemy_speed"]))
		if encounter.has("enemy_luck"):
			_enemy_luck = maxi(1, int(encounter["enemy_luck"]))

	_camera_base_pos = _camera.position
	var base_zoom: float = combat_config.battle_camera_zoom
	_camera.zoom = Vector2(base_zoom, base_zoom)
	_enemy_home = _enemy_slot_marker.position if _enemy_slot_marker != null else _enemy_actor.position
	_offense_target_pos = _enemy_home
	_enemy_return_start = _enemy_home
	if _telegraph_line != null:
		_telegraph_line.visible = false
		_telegraph_line.width = combat_config.enemy_telegraph_line_width
	if _carry_tether_line != null:
		_carry_tether_line.visible = false

	_setup_shared_assets()
	_spawn_party_from_gamestate()
	_build_turn_queue()
	_reset_actor_transforms()

	_telegraph_panel.visible = false
	_result_overlay.visible = false
	_escape_panel.visible = false
	if _action_prompt != null:
		_action_prompt.configure(combat_config)
		_action_prompt.hide_prompt()
	_enemy_name_label.text = _enemy_name
	InputManager.bindings_changed.connect(_on_input_bindings_changed)
	_update_status_ui()
	call_deferred("_update_action_prompt_anchor")

	_enter_state(BattleState.BATTLE_START)


func _setup_shared_assets() -> void:
	_shadow_texture = _create_shadow_texture()
	_hammer_texture = _create_hammer_texture()
	_target_arrow_texture = _create_target_arrow_texture()
	_target_reticle_texture = _create_target_reticle_texture()

	_enemy_sprite.texture = _create_enemy_texture()
	_enemy_shadow.texture = _shadow_texture

	var base_style := _player_card_template.get_theme_stylebox("panel") as StyleBoxFlat
	if base_style != null:
		_card_style_normal = base_style.duplicate() as StyleBoxFlat
		_card_style_active = base_style.duplicate() as StyleBoxFlat
		_card_style_active.border_color = Color(1.0, 0.88, 0.32, 1.0)
		_card_style_active.border_width_left = 2
		_card_style_active.border_width_top = 2
		_card_style_active.border_width_right = 2
		_card_style_active.border_width_bottom = 2
		_card_style_ko = base_style.duplicate() as StyleBoxFlat
		_card_style_ko.border_color = Color(0.45, 0.30, 0.34, 0.75)
		_card_style_ko.bg_color = Color(0.08, 0.06, 0.08, 0.85)


func _get_hero_input_action(slot_index: int) -> StringName:
	if slot_index >= 0 and slot_index < HERO_INPUT_ACTIONS.size():
		return HERO_INPUT_ACTIONS[slot_index]
	return HERO_INPUT_ACTIONS[0]


func _get_hero_badge(slot_index: int) -> String:
	var clamped_slot: int = clampi(slot_index, 0, HERO_INPUT_ACTIONS.size() - 1)
	return InputManager.get_action_badge_text("combat_hero_%d" % (clamped_slot + 1))


func _get_active_confirm_badge() -> String:
	var slot_idx: int = _active_unit.index if _active_unit != null else 0
	return _get_hero_badge(slot_idx)


func _get_cancel_badge() -> String:
	return InputManager.get_action_badge_text("combat_cancel")


func _get_parry_badge() -> String:
	return InputManager.get_action_badge_text("combat_parry_mod")


func _on_input_bindings_changed() -> void:
	for unit: PartyUnit in _party_units:
		if unit == null or unit.data == null:
			continue
		var badge: String = _get_hero_badge(unit.index)
		if unit.slot_badge_label != null:
			unit.slot_badge_label.text = badge
		if unit.name_label != null:
			unit.name_label.text = "%s %s" % [badge, unit.data.display_name]

	if _state == BattleState.PLAYER_MENU and _active_unit != null:
		_banner_label.text = "%s %s's TURN — Choose an action" % [_get_hero_badge(_active_unit.index), _active_unit.data.display_name.to_upper()]
		if _menu_page == MenuPage.ORBITAL_ROOT and not _last_focused_orbital_opt.is_empty():
			_on_orbital_option_focused(_last_focused_orbital_opt)
		elif _menu_page == MenuPage.TARGET_SELECT and not _last_focused_target.is_empty():
			_on_target_focused(_last_focused_target)
		elif not _last_focused_submenu_item.is_empty():
			_on_submenu_item_focused(_last_focused_submenu_item)
	elif _state == BattleState.ESCAPE_MASH and _active_unit != null and not _escape_resolved:
		var hero_btn: String = _get_hero_badge(_active_unit.index)
		_escape_prompt_label.text = "%s: MASH %s TO ESCAPE!" % [_active_unit.data.display_name.to_upper(), hero_btn]
		_banner_label.text = "%s FLEEING — MASH %s!" % [_active_unit.data.display_name.to_upper(), hero_btn]
		_info_label.text = "Mash %s before the timer hits 0! (Escape Streak: %d)" % [hero_btn, GameState.consecutive_escapes]
	elif _state == BattleState.VICTORY or _state == BattleState.DEFEAT:
		_result_prompt_label.text = "Press %s to return to Hub" % InputManager.get_action_badge_text("combat_hero_1")


func _format_attack_hint(attack: AttackData, slot_index: int) -> String:
	if attack == null:
		return ""
	if attack.category == AttackData.AttackCategory.DUO_TRIO or attack.command_type == AttackData.CommandType.RHYTHM_COMBO:
		var resolved_slots: Array[int] = _resolve_combo_slots(attack, slot_index)
		if not resolved_slots.is_empty():
			var seq_parts: PackedStringArray = []
			for s_idx: int in resolved_slots:
				seq_parts.append(_get_hero_badge(s_idx))
			return "Combo Rhythm! Tap %s on the beat!" % " -> ".join(seq_parts)
	return attack.prompt_hint.replace("{btn}", _get_hero_badge(slot_index))


func _get_party_slot_position(slot_index: int) -> Vector2:
	if slot_index >= 0 and slot_index < _party_slot_markers.size() and _party_slot_markers[slot_index] != null:
		return _party_slot_markers[slot_index].position
	if not _party_slot_markers.is_empty() and _party_slot_markers[0] != null:
		return _party_slot_markers[0].position
	return _player_actor_template.position


func _spawn_party_from_gamestate() -> void:
	_party_units.clear()
	var party_data: Array[CharacterData] = []
	for member: CharacterData in GameState.active_party:
		if member != null and party_data.size() < GameState.max_active_party_size:
			party_data.append(member)
	if party_data.is_empty():
		party_data.append(fallback_character)

	var count: int = party_data.size()
	for i: int in range(count):
		var char_data: CharacterData = party_data[i]
		var stats: Dictionary = GameState.get_hero_effective_stats(char_data.character_id)
		var eff_max_hp: int = maxi(1, int(stats.get("max_hp", char_data.base_max_hp)))
		var eff_max_sp: int = maxi(0, int(stats.get("max_sp", char_data.base_max_sp)))
		var vitals: Dictionary = GameState.get_vitals(char_data)
		var unit := PartyUnit.new()
		unit.data = char_data
		unit.index = i
		unit.max_hp = eff_max_hp
		unit.hp = clampi(maxi(1, int(vitals.get("hp", eff_max_hp))), 1, eff_max_hp)
		unit.max_sp = eff_max_sp
		unit.sp = clampi(int(vitals.get("sp", eff_max_sp)), 0, eff_max_sp)
		unit.is_downed = false
		unit.speed_modifier = 1.0
		unit.home_pos = _get_party_slot_position(i)

		# Actor node: reuse template for slot 0, duplicate for slots 1..N
		var actor_node: Node2D
		if i == 0:
			actor_node = _player_actor_template
		else:
			actor_node = _player_actor_template.duplicate() as Node2D
			actor_node.name = "PartyActor_%d" % i
			_actors_root.add_child(actor_node)

		unit.actor_root = actor_node
		unit.shadow = actor_node.get_node("Shadow") as Sprite2D
		unit.sprite = actor_node.get_node("Sprite") as Sprite2D
		unit.hammer = actor_node.get_node("HammerSprite") as Sprite2D
		unit.target_reticle = actor_node.get_node("TargetReticle") as Sprite2D
		unit.target_arrow = actor_node.get_node("TargetArrow") as Sprite2D
		unit.target_prompt_panel = actor_node.get_node("TargetPromptPanel") as PanelContainer
		unit.target_prompt_label = actor_node.get_node("TargetPromptPanel/TargetPromptLabel") as Label
		unit.slot_badge_wrap = actor_node.get_node("SlotBadgeWrap") as CenterContainer
		unit.slot_badge_panel = actor_node.get_node("SlotBadgeWrap/SlotBadgePanel") as PanelContainer
		unit.slot_badge_label = actor_node.get_node("SlotBadgeWrap/SlotBadgePanel/SlotBadgeLabel") as Label
		unit.lockout_label = actor_node.get_node("LockoutLabel") as Label
		unit.charge_bar_root = actor_node.get_node("ChargeBarRoot") as Node2D
		unit.charge_bar_fill = actor_node.get_node("ChargeBarRoot/FillRect") as ColorRect
		unit.charge_bar_peak = actor_node.get_node("ChargeBarRoot/PeakMarker") as ColorRect
		unit.charge_stage_label = actor_node.get_node("ChargeBarRoot/StageLabel") as Label

		var prompt_base := unit.target_prompt_panel.get_theme_stylebox("panel") as StyleBoxFlat
		if prompt_base != null:
			unit.target_prompt_style = prompt_base.duplicate() as StyleBoxFlat
			unit.target_prompt_panel.add_theme_stylebox_override("panel", unit.target_prompt_style)
		var badge_base := unit.slot_badge_panel.get_theme_stylebox("panel") as StyleBoxFlat
		if badge_base != null:
			unit.slot_badge_style = badge_base.duplicate() as StyleBoxFlat
			unit.slot_badge_panel.add_theme_stylebox_override("panel", unit.slot_badge_style)

		unit.sprite.texture = _create_character_texture(char_data)
		unit.shadow.texture = _shadow_texture
		unit.shadow.z_as_relative = false
		unit.shadow.z_index = -1
		unit.hammer.texture = _hammer_texture
		unit.target_reticle.texture = _target_reticle_texture
		unit.target_arrow.texture = _target_arrow_texture
		unit.hammer.visible = false
		unit.target_reticle.visible = false
		unit.target_arrow.visible = false
		unit.target_prompt_panel.visible = false
		unit.slot_badge_wrap.visible = false
		unit.slot_badge_panel.visible = false
		unit.slot_badge_label.text = _get_hero_badge(i)
		unit.lockout_label.visible = false
		unit.charge_bar_root.visible = false

		# HUD card: reuse template for slot 0, duplicate for slots 1..N
		var card_node: PanelContainer
		if i == 0:
			card_node = _player_card_template
		else:
			card_node = _player_card_template.duplicate() as PanelContainer
			card_node.name = "PartyCard_%d" % i
			_party_cards_box.add_child(card_node)

		unit.card_panel = card_node
		unit.name_label = card_node.get_node("VBox/NameLabel") as Label
		unit.hp_bar = card_node.get_node("VBox/HPBar") as ProgressBar
		unit.hp_label = card_node.get_node("VBox/HPLabel") as Label
		unit.sp_bar = card_node.get_node("VBox/SPBar") as ProgressBar
		unit.sp_label = card_node.get_node_or_null("VBox/SPLabel") as Label
		unit.status_label = card_node.get_node("VBox/StatusLabel") as Label
		unit.name_label.text = "%s %s" % [_get_hero_badge(i), char_data.display_name]
		unit.name_label.add_theme_color_override("font_color", char_data.trim_color)
		unit.bind_animation_nodes()
		unit.setup_animated_visual(char_data.get_resolved_sprite_frames(), char_data.sprite_tint)

		_party_units.append(unit)

	_active_unit = _party_units[0]
	_target_unit = _party_units[0]
	_defender_unit = _party_units[0]


func _get_unit_stat(unit: PartyUnit, stat_key: String) -> int:
	if unit == null or unit.data == null:
		return 10
	var stats: Dictionary = GameState.get_hero_effective_stats(unit.data.character_id)
	return maxi(1, int(stats.get(stat_key, 10)))


func _get_unit_current_speed(unit: PartyUnit) -> float:
	if unit == null:
		return 1.0
	var base_spd: float = float(_get_unit_stat(unit, "speed"))
	return maxf(1.0, base_spd * maxf(0.1, unit.speed_modifier))


func _get_enemy_current_speed() -> float:
	return maxf(1.0, float(_enemy_speed) * maxf(0.1, _enemy_speed_modifier))


func _calc_turn_delay(unit_speed: float) -> float:
	var base_const: float = combat_config.turn_delay_base_constant if combat_config != null else 1000.0
	var speed_floor: float = combat_config.turn_delay_speed_floor if combat_config != null else 60.0
	return base_const / maxf(1.0, unit_speed + speed_floor)


func apply_speed_modifier(is_enemy: bool, unit_index: int, new_modifier: float) -> void:
	var clamped_mod: float = maxf(0.1, new_modifier)
	var speed_floor: float = combat_config.turn_delay_speed_floor if combat_config != null else 60.0
	if is_enemy:
		var old_speed: float = _get_enemy_current_speed()
		_enemy_speed_modifier = clamped_mod
		var new_speed: float = _get_enemy_current_speed()
		var old_eff: float = maxf(1.0, old_speed + speed_floor)
		var new_eff: float = maxf(1.0, new_speed + speed_floor)
		_enemy_action_value = _enemy_action_value * (old_eff / new_eff)
	elif unit_index >= 0 and unit_index < _party_units.size():
		var unit: PartyUnit = _party_units[unit_index]
		if unit != null:
			var old_speed: float = _get_unit_current_speed(unit)
			unit.speed_modifier = clamped_mod
			var new_speed: float = _get_unit_current_speed(unit)
			var old_eff: float = maxf(1.0, old_speed + speed_floor)
			var new_eff: float = maxf(1.0, new_speed + speed_floor)
			unit.action_value = unit.action_value * (old_eff / new_eff)
	_update_turn_order_ui()


func _build_turn_queue() -> void:
	for unit: PartyUnit in _party_units:
		if unit == null:
			continue
		unit.acted_in_party_cycle = false
		unit.action_value = _calc_turn_delay(_get_unit_current_speed(unit))
	_enemy_action_value = _calc_turn_delay(_get_enemy_current_speed())
	_current_turn_actor_label = ""
	_update_turn_order_ui()


func _get_living_party_units() -> Array[PartyUnit]:
	var living: Array[PartyUnit] = []
	for unit: PartyUnit in _party_units:
		if unit.is_in_battle():
			living.append(unit)
	return living


func _get_downed_party_units() -> Array[PartyUnit]:
	var downed: Array[PartyUnit] = []
	for unit: PartyUnit in _party_units:
		if unit != null and unit.is_downed and not unit.has_escaped:
			downed.append(unit)
	return downed


func _has_downed_partner() -> bool:
	return not _get_downed_party_units().is_empty()


func _has_any_escaped_unit() -> bool:
	for unit: PartyUnit in _party_units:
		if unit != null and unit.has_escaped:
			return true
	return false


func _has_agile_tree() -> bool:
	return bool(FlagManager.get_flag("skilltree_agile", false))


func _has_bulwark_tree() -> bool:
	return bool(FlagManager.get_flag("skilltree_bulwark", false))


func _has_bond_timing_boost() -> bool:
	return BondManager.has_perk("perk_bond_timing_boost")


func _has_bond_watch_out() -> bool:
	return BondManager.has_perk("perk_bond_watch_out")


func _get_effective_max_chain_hits(attack: AttackData) -> int:
	if attack == null:
		return 1
	var hits: int = attack.max_chain_hits
	if attack.command_type == AttackData.CommandType.TIMED_STRIKE and _has_agile_tree():
		hits += combat_config.agile_bonus_chain_hits
	return maxi(1, hits)


func _unhandled_input(event: InputEvent) -> void:
	if _state == BattleState.PLAYER_MENU:
		_handle_menu_input(event)
		return

	if _state == BattleState.VICTORY or _state == BattleState.DEFEAT:
		if event.is_action_pressed("combat_hero_1") or event.is_action_pressed("interact"):
			get_viewport().set_input_as_handled()
			var outcome: String = "victory" if _state == BattleState.VICTORY else "defeat"
			GameState.end_battle(outcome)
		return

	if _hitstop_timer > 0.0:
		return

	if _state == BattleState.PLAYER_ACTION_EXEC:
		_handle_offense_input(event)
	elif _state == BattleState.ESCAPE_MASH:
		_handle_escape_input(event)
	elif _state == BattleState.ENEMY_TELEGRAPH or _state == BattleState.ENEMY_ATTACK_EXEC:
		_handle_defense_input(event)


func _process(delta: float) -> void:
	_update_camera_fx(delta)
	_update_hit_flashes(delta)
	var allow_auto_idle: bool = (_state != BattleState.PLAYER_ACTION_EXEC and _state != BattleState.ESCAPE_MASH and _state != BattleState.DEFEAT)
	for unit: PartyUnit in _party_units:
		if unit != null:
			unit.tick_node_anim(allow_auto_idle)

	if _hitstop_timer > 0.0:
		_hitstop_timer = maxf(0.0, _hitstop_timer - delta)
		return

	match _state:
		BattleState.BATTLE_START:
			_state_timer += delta
			if _state_timer >= combat_config.battle_start_delay:
				_enter_state(BattleState.TURN_QUEUE_NEXT)
		BattleState.TURN_QUEUE_NEXT:
			_advance_turn_queue()
		BattleState.PLAYER_MENU:
			_idle_bob_actors(delta)
		BattleState.PLAYER_ACTION_EXEC:
			_process_player_action(delta)
		BattleState.ESCAPE_MASH:
			_process_escape_mash(delta)
		BattleState.ENEMY_TELEGRAPH:
			_process_defense_timers(delta)
			_process_enemy_telegraph(delta)
		BattleState.ENEMY_ATTACK_EXEC:
			_process_defense_timers(delta)
			_process_enemy_attack(delta)
		BattleState.RESOLVE_DAMAGE:
			_process_defense_timers(delta)
			_state_timer += delta
			if _state_timer >= combat_config.resolve_damage_delay:
				_enter_state(BattleState.CHECK_VICTORY_OR_DEFEAT)
		BattleState.CHECK_VICTORY_OR_DEFEAT:
			_check_battle_outcome()
		BattleState.VICTORY, BattleState.DEFEAT:
			pass


func _enter_state(new_state: BattleState) -> void:
	_state = new_state
	_state_timer = 0.0

	match new_state:
		BattleState.BATTLE_START:
			_close_orbital_menu()
			_banner_label.text = "BATTLE START! — %s appears!" % _enemy_name
			var active_trees: Array[String] = GameState.get_active_skill_trees()
			var bonus_notes: PackedStringArray = PackedStringArray()
			if not active_trees.is_empty():
				bonus_notes.append("Skill Trees: %s" % ", ".join(PackedStringArray(active_trees)))
			if not BondManager.unlocked_perks.is_empty():
				bonus_notes.append("Bond Perks: %s" % ", ".join(PackedStringArray(BondManager.unlocked_perks)))
			var suffix_note: String = "" if bonus_notes.is_empty() else ("\n" + " | ".join(bonus_notes))
			_info_label.text = "Slots: %s Slot 1 | %s Slot 2 | %s Slot 3  |  Hold %s + Hero = Parry%s" % [
				_get_hero_badge(0),
				_get_hero_badge(1),
				_get_hero_badge(2),
				_get_parry_badge(),
				suffix_note,
			]
		BattleState.TURN_QUEUE_NEXT:
			_close_orbital_menu()
			_is_multi_beat_move = false
			_boss_continuing_beat = false
			_telegraph_panel.visible = false
			if _telegraph_line != null:
				_telegraph_line.visible = false
			_hide_all_unit_overlays()
			_clear_defense_state()
			_reset_actor_transforms()
		BattleState.PLAYER_MENU:
			_expire_turn_scoped_stances(_active_unit)
			_menu_page = MenuPage.ORBITAL_ROOT
			_pending_action_kind = ""
			_pending_attack = null
			_target_return_page = MenuPage.ORBITAL_ROOT
			for unit: PartyUnit in _party_units:
				if unit.is_in_battle():
					unit.play_battle_anim("battle_idle")
			_open_orbital_menu_for_active_unit()
			_update_status_ui()
			_banner_label.text = "%s %s's TURN — Choose an action" % [_get_hero_badge(_active_unit.index), _active_unit.data.display_name.to_upper()]
		BattleState.PLAYER_ACTION_EXEC:
			_close_orbital_menu()
			_update_status_ui()
			_start_player_attack()
		BattleState.ESCAPE_MASH:
			_close_orbital_menu()
			_start_escape_mash()
		BattleState.ENEMY_TELEGRAPH:
			_close_orbital_menu()
			_start_enemy_telegraph()
			_update_status_ui()
		BattleState.ENEMY_ATTACK_EXEC:
			_start_enemy_lunge()
		BattleState.RESOLVE_DAMAGE:
			_close_orbital_menu()
			_telegraph_panel.visible = false
			if _telegraph_line != null:
				_telegraph_line.visible = false
			_hide_all_unit_overlays()
			_update_status_ui()
		BattleState.CHECK_VICTORY_OR_DEFEAT:
			pass
		BattleState.VICTORY:
			_close_orbital_menu()
			_telegraph_panel.visible = false
			if _telegraph_line != null:
				_telegraph_line.visible = false
			_save_party_vitals_to_gamestate(true)
			_banner_label.text = "VICTORY!"
			_enemy_sprite.modulate = Color(0.4, 0.4, 0.4, 0.35)
			_show_result_overlay(true)
		BattleState.DEFEAT:
			_close_orbital_menu()
			_telegraph_panel.visible = false
			if _telegraph_line != null:
				_telegraph_line.visible = false
			_banner_label.text = "DEFEAT..."
			for unit: PartyUnit in _party_units:
				unit.set_visual_modulate(Color(0.4, 0.4, 0.4, 0.4))
			_show_result_overlay(false)


func _save_party_vitals_to_gamestate(clamp_ko_to_one: bool = true) -> void:
	for unit: PartyUnit in _party_units:
		if unit == null or unit.data == null:
			continue
		var saved_hp: int = maxi(1, unit.hp) if clamp_ko_to_one else maxi(0, unit.hp)
		GameState.set_vitals(unit.data.character_id, saved_hp, maxi(0, unit.sp))


func _build_turn_candidates() -> Array[Dictionary]:
	var actors: Array[Dictionary] = []
	for unit: PartyUnit in _party_units:
		if unit == null or not unit.is_in_battle():
			continue
		actors.append({
			"name": unit.data.display_name,
			"av": unit.action_value,
			"speed": _get_unit_current_speed(unit),
			"is_enemy": false,
			"slot": unit.index,
			"unit": unit,
			"acted": unit.acted_in_party_cycle,
		})
	if _enemy_hp > 0:
		actors.append({
			"name": _get_short_enemy_name(),
			"av": _enemy_action_value,
			"speed": _get_enemy_current_speed(),
			"is_enemy": true,
			"slot": 999,
			"unit": null,
			"acted": false,
		})
	return actors


func _sync_party_cycle_flags(actors: Array[Dictionary]) -> void:
	var has_unacted_ally: bool = false
	for cand: Dictionary in actors:
		if not bool(cand["is_enemy"]) and not bool(cand["acted"]):
			has_unacted_ally = true
			break
	if not has_unacted_ally:
		for cand: Dictionary in actors:
			if not bool(cand["is_enemy"]):
				cand["acted"] = false


func _select_next_turn_candidate_idx(actors: Array[Dictionary], prevent_ally_lap: bool) -> int:
	if actors.is_empty():
		return -1
	if prevent_ally_lap:
		_sync_party_cycle_flags(actors)

	var best_idx: int = -1
	var best_av: float = INF
	var best_speed: float = -1.0
	var best_slot: int = 999999
	for i: int in range(actors.size()):
		var cand: Dictionary = actors[i]
		if prevent_ally_lap and not bool(cand["is_enemy"]) and bool(cand["acted"]):
			continue
		var cand_av: float = float(cand["av"])
		var cand_speed: float = float(cand["speed"])
		var cand_slot: int = int(cand["slot"])
		var is_better: bool = false
		if best_idx < 0 or cand_av < best_av - 0.0001:
			is_better = true
		elif absf(cand_av - best_av) <= 0.0001:
			if cand_speed > best_speed + 0.0001:
				is_better = true
			elif absf(cand_speed - best_speed) <= 0.0001 and cand_slot < best_slot:
				is_better = true
		if is_better:
			best_idx = i
			best_av = cand_av
			best_speed = cand_speed
			best_slot = cand_slot
	return best_idx


func _advance_turn_queue() -> void:
	var living_units: Array[PartyUnit] = _get_living_party_units()
	if living_units.is_empty() or _enemy_hp <= 0:
		_check_battle_outcome()
		return

	var actors: Array[Dictionary] = _build_turn_candidates()
	var prevent_lap: bool = combat_config == null or combat_config.prevent_ally_lap_before_all_act
	var best_idx: int = _select_next_turn_candidate_idx(actors, prevent_lap)
	if best_idx < 0:
		_check_battle_outcome()
		return

	var winner: Dictionary = actors[best_idx]
	var delta_av: float = maxf(0.0, float(winner["av"]))
	for cand: Dictionary in actors:
		var updated_av: float = maxf(0.0, float(cand["av"]) - delta_av)
		if bool(cand["is_enemy"]):
			_enemy_action_value = updated_av
		else:
			var ally: PartyUnit = cand["unit"] as PartyUnit
			if ally != null:
				ally.action_value = updated_av
				ally.acted_in_party_cycle = bool(cand["acted"])

	if bool(winner["is_enemy"]):
		_enemy_action_value = _calc_turn_delay(_get_enemy_current_speed())
		_current_turn_actor_label = _get_short_enemy_name()
		_update_turn_order_ui()
		_pick_next_enemy_move()
		_enter_state(BattleState.ENEMY_TELEGRAPH)
	else:
		var best_unit: PartyUnit = winner["unit"] as PartyUnit
		if best_unit == null:
			_check_battle_outcome()
			return
		best_unit.action_value = _calc_turn_delay(_get_unit_current_speed(best_unit))
		best_unit.acted_in_party_cycle = true
		if prevent_lap:
			winner["acted"] = true
			_sync_party_cycle_flags(actors)
			for cand: Dictionary in actors:
				if not bool(cand["is_enemy"]):
					var ally: PartyUnit = cand["unit"] as PartyUnit
					if ally != null:
						ally.acted_in_party_cycle = bool(cand["acted"])
		_active_unit = best_unit
		_current_turn_actor_label = best_unit.data.display_name
		_update_turn_order_ui()
		_enter_state(BattleState.PLAYER_MENU)


func _get_short_enemy_name() -> String:
	var paren_idx: int = _enemy_name.find("(")
	var trimmed: String = _enemy_name.substr(0, paren_idx).strip_edges() if paren_idx > 0 else _enemy_name.strip_edges()
	return trimmed if not trimmed.is_empty() else "Enemy"


func _predict_upcoming_turns(count: int) -> Array[String]:
	var preview: Array[String] = []
	var actors: Array[Dictionary] = _build_turn_candidates()
	if actors.is_empty():
		return preview

	var prevent_lap: bool = combat_config == null or combat_config.prevent_ally_lap_before_all_act
	for _step: int in range(maxi(1, count)):
		var best_idx: int = _select_next_turn_candidate_idx(actors, prevent_lap)
		if best_idx < 0:
			break
		var winner: Dictionary = actors[best_idx]
		var min_av: float = maxf(0.0, float(winner["av"]))
		for j: int in range(actors.size()):
			actors[j]["av"] = maxf(0.0, float(actors[j]["av"]) - min_av)
		actors[best_idx]["av"] = _calc_turn_delay(float(winner["speed"]))
		if prevent_lap and not bool(winner["is_enemy"]):
			actors[best_idx]["acted"] = true
			_sync_party_cycle_flags(actors)
		preview.append(str(winner["name"]))

	return preview


func _update_turn_order_ui() -> void:
	if _turn_order_panel == null or _turn_order_label == null:
		return
	var show_debug_text: bool = combat_config == null or combat_config.show_debug_combat_text
	_turn_order_panel.visible = show_debug_text
	if not show_debug_text:
		return
	var total_slots: int = combat_config.turn_queue_preview_count if combat_config != null else 5
	var entries: PackedStringArray = PackedStringArray()
	if not _current_turn_actor_label.is_empty():
		entries.append("[%s]" % _current_turn_actor_label)
		var upcoming: Array[String] = _predict_upcoming_turns(maxi(1, total_slots - 1))
		for actor_name: String in upcoming:
			entries.append(actor_name)
	else:
		var upcoming: Array[String] = _predict_upcoming_turns(maxi(1, total_slots))
		for actor_name: String in upcoming:
			entries.append(actor_name)
	_turn_order_label.text = "TURN ORDER: %s" % " -> ".join(entries)


func _pick_next_enemy_move() -> void:
	if enemy_moves.is_empty():
		return
	if _enemy_move_cursor < enemy_moves.size():
		_active_enemy_move = enemy_moves[_enemy_move_cursor]
		_enemy_move_cursor += 1
	else:
		_active_enemy_move = enemy_moves[_rng.randi_range(0, enemy_moves.size() - 1)]


func _check_battle_outcome() -> void:
	if _enemy_hp <= 0:
		_enter_state(BattleState.VICTORY)
	elif _get_living_party_units().is_empty():
		if _has_any_escaped_unit():
			_save_party_vitals_to_gamestate(true)
			GameState.record_escape_success()
			GameState.end_battle("escaped")
		else:
			_enter_state(BattleState.DEFEAT)
	else:
		_enter_state(BattleState.TURN_QUEUE_NEXT)


# ==============================================================================
# PLAYER MENU, MODULAR SKILLS (GameState.get_unlocked_skills) & DEFEND STANCES
# ==============================================================================

func _get_regular_attacks(unit: PartyUnit = null) -> Array[AttackData]:
	var actor: PartyUnit = unit if unit != null else _active_unit
	var result: Array[AttackData] = []
	if actor == null or actor.data == null:
		return result
	for skill: AttackData in GameState.get_unlocked_skills(actor.data.character_id):
		if skill != null and skill.category == AttackData.AttackCategory.REGULAR:
			result.append(skill)
	return result


func _get_special_skills(unit: PartyUnit) -> Array[AttackData]:
	var result: Array[AttackData] = []
	if unit == null or unit.data == null:
		return result
	for skill: AttackData in GameState.get_unlocked_skills(unit.data.character_id):
		if skill != null and skill.category == AttackData.AttackCategory.SPECIAL_SKILL:
			result.append(skill)
	return result


func _get_duo_trio_skills(unit: PartyUnit = null) -> Array[AttackData]:
	var actor: PartyUnit = unit if unit != null else _active_unit
	var result: Array[AttackData] = []
	if actor == null or actor.data == null:
		return result
	for skill: AttackData in GameState.get_unlocked_skills(actor.data.character_id):
		if skill != null and skill.category == AttackData.AttackCategory.DUO_TRIO:
			result.append(skill)
	return result


func _get_duo_trio_lock_reason(attack: AttackData, unit: PartyUnit = null) -> String:
	if attack == null or attack.category != AttackData.AttackCategory.DUO_TRIO:
		return "Unavailable"
	var actor: PartyUnit = unit if unit != null else _active_unit
	var initiator_slot: int = actor.index if actor != null else 0
	var req_size: int = maxi(2, attack.required_party_size)
	var living_count: int = _get_living_party_units().size()
	if _party_units.size() < req_size:
		return "Needs %d Party Members" % req_size
	if living_count < req_size:
		if _has_downed_partner():
			return "Partner Downed (Needs %d)" % req_size
		return "Needs %d Active Heroes" % req_size
	var slots: Array[int] = _get_combo_required_slots(attack, initiator_slot)
	if slots.size() < req_size:
		return "Needs %d Active Heroes" % req_size
	for slot_idx: int in slots:
		if slot_idx < 0 or slot_idx >= _party_units.size() or not _party_units[slot_idx].is_in_battle():
			return "Partner Downed"
	if attack.requires_bond_rank > 0 and _get_combo_min_bond_rank(attack, initiator_slot) < attack.requires_bond_rank:
		return "Needs Bond Lv.%d" % attack.requires_bond_rank
	return ""


func _get_combo_living_participants(initiator_slot: int) -> Array[int]:
	var participants: Array[int] = []
	if initiator_slot >= 0 and initiator_slot < _party_units.size() and _party_units[initiator_slot].is_in_battle():
		participants.append(initiator_slot)
	for unit: PartyUnit in _party_units:
		if unit != null and unit.is_in_battle() and not participants.has(unit.index):
			participants.append(unit.index)
	return participants


func _resolve_combo_slots(attack: AttackData, initiator_slot: int) -> Array[int]:
	var resolved: Array[int] = []
	if attack == null:
		return resolved
	var participants: Array[int] = _get_combo_living_participants(initiator_slot)
	if participants.is_empty():
		return resolved
	if not attack.combo_participant_slots.is_empty():
		for rel_idx: int in attack.combo_participant_slots:
			if rel_idx >= 0 and rel_idx < participants.size():
				resolved.append(participants[rel_idx])
	else:
		for slot_idx: int in participants:
			resolved.append(slot_idx)
	return resolved


func _get_combo_required_slots(attack: AttackData, initiator_slot: int = 0) -> Array[int]:
	var unique_slots: Array[int] = []
	if attack == null:
		return unique_slots
	var resolved: Array[int] = _resolve_combo_slots(attack, initiator_slot)
	for slot_idx: int in resolved:
		if not unique_slots.has(slot_idx):
			unique_slots.append(slot_idx)
	return unique_slots


func _get_combo_min_bond_rank(attack: AttackData, initiator_slot: int = 0) -> int:
	if attack == null:
		return 0
	var slots: Array[int] = _get_combo_required_slots(attack, initiator_slot)
	var found_ally: bool = false
	var min_rank: int = 999
	for slot_idx: int in slots:
		if slot_idx < 0 or slot_idx >= _party_units.size():
			continue
		var unit: PartyUnit = _party_units[slot_idx]
		if unit == null or unit.data == null or unit.data.is_locked_in_party:
			continue
		found_ally = true
		min_rank = mini(min_rank, BondManager.get_bond_rank(unit.data.character_id))
	return min_rank if found_ally else 0


func _get_combo_bond_window_bonus(slots: Array[int]) -> float:
	if combat_config == null:
		return 0.0
	var seen_ids: Dictionary = {}
	var rank_sum: int = 0
	var ally_count: int = 0
	for slot_idx: int in slots:
		if slot_idx < 0 or slot_idx >= _party_units.size():
			continue
		var unit: PartyUnit = _party_units[slot_idx]
		if unit == null or unit.data == null or unit.data.is_locked_in_party:
			continue
		if seen_ids.has(unit.data.character_id):
			continue
		seen_ids[unit.data.character_id] = true
		var rank: int = BondManager.get_bond_rank(unit.data.character_id)
		rank_sum += maxi(0, rank)
		ally_count += 1
	var avg_rank: float = float(rank_sum) / float(ally_count) if ally_count > 0 else 0.0
	var rank_bonus: float = avg_rank * combat_config.bond_duo_window_per_rank
	var perk_bonus: float = combat_config.bond_timing_boost_bonus if _has_bond_timing_boost() else 0.0
	return rank_bonus + perk_bonus


func _is_duo_trio_skill_unlocked(attack: AttackData) -> bool:
	return _get_duo_trio_lock_reason(attack, _active_unit).is_empty()


func _get_unlocked_duo_trio_skills() -> Array[AttackData]:
	var result: Array[AttackData] = []
	for attack: AttackData in _get_duo_trio_skills(_active_unit):
		if _is_duo_trio_skill_unlocked(attack):
			result.append(attack)
	return result


func _get_hero_base_offset(unit: PartyUnit = null) -> Vector2:
	if unit != null and unit.has_animated_sprite():
		return Vector2.ZERO
	return orbital_menu_config.hero_base_sprite_offset if orbital_menu_config != null else Vector2(0.0, -16.0)


func _get_hero_base_scale() -> Vector2:
	return orbital_menu_config.hero_base_sprite_scale if orbital_menu_config != null else Vector2.ONE


func _get_enemy_base_offset() -> Vector2:
	return combat_config.enemy_base_sprite_offset if combat_config != null else Vector2(0.0, -16.0)


func _get_enemy_base_scale() -> Vector2:
	return combat_config.enemy_base_sprite_scale if combat_config != null else Vector2.ONE


func _setup_orbital_menu() -> void:
	if _orbital_menu == null:
		return
	_orbital_menu.config = orbital_menu_config
	if not _orbital_menu.option_focused.is_connected(_on_orbital_option_focused):
		_orbital_menu.option_focused.connect(_on_orbital_option_focused)
	if not _orbital_menu.option_confirmed.is_connected(_on_orbital_option_confirmed):
		_orbital_menu.option_confirmed.connect(_on_orbital_option_confirmed)
	if not _orbital_menu.submenu_item_focused.is_connected(_on_submenu_item_focused):
		_orbital_menu.submenu_item_focused.connect(_on_submenu_item_focused)
	if not _orbital_menu.submenu_item_confirmed.is_connected(_on_submenu_item_confirmed):
		_orbital_menu.submenu_item_confirmed.connect(_on_submenu_item_confirmed)
	if not _orbital_menu.submenu_cancelled.is_connected(_on_submenu_cancelled):
		_orbital_menu.submenu_cancelled.connect(_on_submenu_cancelled)
	if not _orbital_menu.target_focused.is_connected(_on_target_focused):
		_orbital_menu.target_focused.connect(_on_target_focused)
	if not _orbital_menu.target_confirmed.is_connected(_on_target_confirmed):
		_orbital_menu.target_confirmed.connect(_on_target_confirmed)
	if not _orbital_menu.target_cancelled.is_connected(_on_target_cancelled):
		_orbital_menu.target_cancelled.connect(_on_target_cancelled)


func _close_orbital_menu() -> void:
	if _orbital_menu != null:
		_orbital_menu.close_menu()


func _get_safe_submenu_world_rect() -> Rect2:
	var vp_size: Vector2 = get_viewport_rect().size
	var zoom_vec: Vector2 = _camera.zoom if _camera != null else Vector2.ONE
	var safe_zoom := Vector2(maxf(0.1, zoom_vec.x), maxf(0.1, zoom_vec.y))
	var world_size: Vector2 = vp_size / safe_zoom
	var top_left: Vector2 = _camera_base_pos - world_size * 0.5
	var top_hud_px: float = _party_cards_box.get_rect().end.y + 6.0
	if _turn_order_panel != null and _turn_order_panel.visible:
		top_hud_px = maxf(top_hud_px, _turn_order_panel.get_rect().end.y)
	elif _banner_panel != null and _banner_panel.visible:
		top_hud_px = maxf(top_hud_px, _banner_panel.get_rect().end.y)
	var bottom_hud_px: float = (vp_size.y - _bottom_row.get_rect().position.y) if (_bottom_row != null and _bottom_row.visible) else 6.0
	var top_hud_world: float = top_hud_px / safe_zoom.y
	var bottom_hud_world: float = bottom_hud_px / safe_zoom.y
	return Rect2(
		Vector2(top_left.x, top_left.y + top_hud_world),
		Vector2(world_size.x, maxf(1.0, world_size.y - top_hud_world - bottom_hud_world))
	)


func _build_primary_orbital_options() -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	if _active_unit == null or _active_unit.data == null:
		return options

	var hero_data: CharacterData = _active_unit.data
	var hero_btn: String = _get_hero_badge(_active_unit.index)
	var sp_name: String = hero_data.get_stat_label("sp")
	var regular_moves: Array[AttackData] = _get_regular_attacks(_active_unit)
	var primary_atk: AttackData = hero_data.primary_attack
	if primary_atk == null and not regular_moves.is_empty():
		primary_atk = regular_moves[0]
	var secondary_atk: AttackData = hero_data.secondary_attack
	var show_secondary: bool = secondary_atk != null and GameState.is_secondary_attack_unlocked(hero_data.character_id)
	var special_moves: Array[AttackData] = _get_special_skills(_active_unit)
	var all_duo_trio_moves: Array[AttackData] = _get_duo_trio_skills(_active_unit)
	var runnable_duo_trio: Array[AttackData] = _get_unlocked_duo_trio_skills()
	var living_active_count: int = _get_living_party_units().size()
	var escape_allowed: bool = GameState.can_escape

	# 1. Attack (always shown — executes primary_attack directly into target selection)
	var atk_hint: String = (
		"%s (0 %s, builds %s). %s" % [primary_atk.move_name, sp_name, sp_name, _format_attack_hint(primary_atk, _active_unit.index)]
		if primary_atk != null
		else "Regular Attack (0 %s, builds %s). Action button: %s" % [sp_name, sp_name, hero_btn]
	)
	options.append({
		"id": "attack",
		"icon_id": "attack",
		"label": "Attack",
		"subtitle": "",
		"kind": "primary_attack",
		"attack": primary_atk,
		"hint": atk_hint,
		"enabled": primary_atk != null,
	})

	# 2. [Secondary Attack] (shown only when unlocked and assigned)
	if show_secondary:
		var sec_label: String = hero_data.secondary_attack_label.strip_edges()
		if sec_label.is_empty():
			sec_label = secondary_atk.move_name
		options.append({
			"id": "secondary_attack",
			"icon_id": "secondary_attack",
			"label": sec_label,
			"subtitle": "",
			"kind": "secondary_attack",
			"attack": secondary_atk,
			"hint": "%s (0 %s, builds %s). %s" % [secondary_atk.move_name, sp_name, sp_name, _format_attack_hint(secondary_atk, _active_unit.index)],
			"enabled": true,
		})

	# 3. Ídeos (unlocked special abilities sub-menu)
	options.append({
		"id": "special",
		"icon_id": "special",
		"label": "Ídeos",
		"subtitle": "",
		"kind": "open_specials",
		"hint": "%s's Unlocked Ídeos (uses %s)." % [hero_data.display_name, sp_name],
		"enabled": not special_moves.is_empty(),
	})

	# 4. Team Blast (shown only when >= 2 living, non-escaped party members are active)
	if living_active_count >= 2 and not all_duo_trio_moves.is_empty():
		var any_duo_runnable: bool = not runnable_duo_trio.is_empty()
		var team_blast_subtitle: String = "" if any_duo_runnable else ("LOCKED (Partner Downed)" if _has_downed_partner() else "LOCKED")
		var team_blast_hint: String = (
			"Team Blast Combos (%d/%d ready, uses %s & party buttons)." % [runnable_duo_trio.size(), all_duo_trio_moves.size(), sp_name]
			if any_duo_runnable
			else "Team Blasts locked! Meet Bond Rank or SP requirements."
		)
		options.append({
			"id": "duo_trio",
			"icon_id": "duo_trio",
			"label": "Team Blast" if any_duo_runnable else "Team Blast [LOCKED]",
			"subtitle": team_blast_subtitle,
			"kind": "open_duo_trio",
			"hint": team_blast_hint,
			"enabled": any_duo_runnable,
		})

	# 5. Defend
	options.append({
		"id": "defend",
		"icon_id": "defend",
		"label": "Defend",
		"subtitle": hero_data.defend_stance_label,
		"kind": "defend_stance",
		"hint": _get_stance_description(hero_data),
		"enabled": true,
	})

	# 6. Item
	options.append({
		"id": "item",
		"icon_id": "item",
		"label": "Item",
		"subtitle": "",
		"kind": "open_items",
		"hint": "Use a consumable item from your shared pack.",
		"enabled": true,
	})

	# 7. Escape
	options.append({
		"id": "escape",
		"icon_id": "escape",
		"label": "Escape" if escape_allowed else "Escape [LOCKED]",
		"subtitle": "",
		"kind": "escape",
		"hint": "Mash %s to flee! (Streak: %d)" % [hero_btn, GameState.consecutive_escapes] if escape_allowed else "CAN'T ESCAPE! Stand and fight!",
		"enabled": escape_allowed,
	})
	return options


func _open_orbital_menu_for_active_unit() -> void:
	if _active_unit == null or _orbital_menu == null:
		return
	var options: Array[Dictionary] = _build_primary_orbital_options()
	_menu_page = MenuPage.ORBITAL_ROOT
	_orbital_menu.open_orbital(
		_active_unit.home_pos,
		_active_unit.get_active_visual(),
		options,
		0,
		_get_hero_input_action(_active_unit.index),
		_active_unit.index
	)


func _open_compact_submenu(page: MenuPage) -> void:
	if _active_unit == null or _orbital_menu == null:
		return
	_menu_page = page
	var hero_btn: String = _get_hero_badge(_active_unit.index)
	var title: String = ""
	var items: Array[Dictionary] = []

	var sp_name: String = _active_unit.data.get_stat_label("sp")
	var hp_name: String = _active_unit.data.get_stat_label("hp")
	var pow_name: String = _active_unit.data.get_stat_label("pow")

	match page:
		MenuPage.ATTACK_LIST:
			title = "ATTACK (%s)" % hero_btn
			for attack: AttackData in _get_regular_attacks(_active_unit):
				var max_hits: int = _get_effective_max_chain_hits(attack)
				var chain_note: String = " [Agile: %d-Hit]" % max_hits if (attack.command_type == AttackData.CommandType.TIMED_STRIKE and _has_agile_tree()) else ""
				items.append({
					"label": "%s  (%s %d)" % [attack.move_name, pow_name, attack.base_power],
					"kind": "attack",
					"attack": attack,
					"hint": _format_attack_hint(attack, _active_unit.index) + chain_note,
					"enabled": true,
				})
		MenuPage.SPECIAL_LIST:
			title = "ÍDEOS (%s)" % _active_unit.data.display_name.to_upper()
			for attack: AttackData in _get_special_skills(_active_unit):
				var enough_sp: bool = _active_unit.sp >= attack.sp_cost
				var hint_suffix: String = "" if enough_sp else " [Not enough %s!]" % sp_name
				items.append({
					"label": "%s  (%d %s | %s %d)" % [attack.move_name, attack.sp_cost, sp_name, pow_name, attack.base_power],
					"kind": "attack",
					"attack": attack,
					"hint": _format_attack_hint(attack, _active_unit.index) + hint_suffix,
					"enabled": enough_sp,
					"disabled_reason": "NOT ENOUGH %s!" % sp_name.to_upper(),
				})
		MenuPage.DUO_TRIO_LIST:
			title = "TEAM BLASTS (DUO / TRIO)"
			for attack: AttackData in _get_duo_trio_skills(_active_unit):
				var lock_reason: String = _get_duo_trio_lock_reason(attack, _active_unit)
				var party_ready: bool = lock_reason.is_empty()
				var enough_sp: bool = _active_unit.sp >= attack.sp_cost
				var can_use: bool = party_ready and enough_sp
				var resolved_slots: Array[int] = _resolve_combo_slots(attack, _active_unit.index)
				var beat_count: int = maxi(1, attack.combo_participant_slots.size() if not attack.combo_participant_slots.is_empty() else resolved_slots.size())
				var bond_bonus_ms: int = roundi(_get_combo_bond_window_bonus(resolved_slots) * 1000.0) if party_ready else 0
				var bond_note: String = " [Bond +%dms]" % bond_bonus_ms if bond_bonus_ms > 0 else ""
				var lock_note: String = "" if party_ready else " [LOCKED: %s]" % lock_reason
				var sp_note: String = "" if enough_sp else " [Not enough %s!]" % sp_name
				var label_suffix: String = "(%d %s | %d Beats)" % [attack.sp_cost, sp_name, beat_count] if party_ready else "[LOCKED: %s]" % lock_reason
				items.append({
					"label": "%s  %s" % [attack.move_name, label_suffix],
					"kind": "attack",
					"attack": attack,
					"hint": _format_attack_hint(attack, _active_unit.index) + bond_note + lock_note + sp_note,
					"enabled": can_use,
					"disabled_reason": lock_reason.to_upper() if not party_ready else ("NOT ENOUGH %s!" % sp_name.to_upper()),
				})
		MenuPage.ITEM_LIST:
			title = "ITEM"
			var can_heal: bool = _potions_left > 0
			items.append({
				"label": "Heal Potion  (x%d)" % _potions_left,
				"kind": "heal_potion",
				"hint": "Restores %d %s to any living ally. %s" % [potion_heal_amount, hp_name, "" if can_heal else "(Empty!)"],
				"enabled": can_heal,
				"disabled_reason": "EMPTY!",
			})
			var has_downed: bool = _has_downed_partner()
			var can_revive: bool = _revives_left > 0 and has_downed
			var revive_hint_suffix: String = "" if can_revive else (" (Empty!)" if _revives_left <= 0 else " (No downed allies)")
			items.append({
				"label": "Revive Tonic  (x%d)" % _revives_left,
				"kind": "revive_tonic",
				"hint": "Revives a downed ally at %d%% %s.%s" % [roundi(revive_hp_ratio * 100.0), hp_name, revive_hint_suffix],
				"enabled": can_revive,
				"disabled_reason": "EMPTY!" if _revives_left <= 0 else "NO DOWNED ALLY!",
			})

	_orbital_menu.open_submenu(title, items, _get_safe_submenu_world_rect(), 0)
	_update_status_ui()


func _open_enemy_target_select() -> void:
	if _orbital_menu == null:
		return
	var targets: Array[Dictionary] = [
		{
			"kind": "enemy",
			"label": "%s  (%d/%d HP)" % [_enemy_name, _enemy_hp, enemy_max_hp],
			"world_pos": _enemy_home,
			"accent_color": Color(1.0, 0.88, 0.34, 1.0),
		}
	]
	_menu_page = MenuPage.TARGET_SELECT
	_orbital_menu.open_target_select(targets, 0)
	_update_status_ui()


func _open_ally_target_select(downed_only: bool = false) -> void:
	if _orbital_menu == null:
		return
	var targets: Array[Dictionary] = []
	var default_idx: int = 0
	for unit: PartyUnit in _party_units:
		if unit.has_escaped:
			continue
		if downed_only:
			if not unit.is_downed:
				continue
		else:
			if not unit.is_in_battle():
				continue
		if unit == _active_unit:
			default_idx = targets.size()
		var hp_lbl: String = unit.data.get_stat_label("hp")
		targets.append({
			"kind": "ally",
			"unit": unit,
			"label": "%s  (%d/%d %s%s)" % [unit.data.display_name, unit.hp, unit.max_hp, hp_lbl, " - DOWNED" if unit.is_downed else ""],
			"world_pos": unit.home_pos,
			"accent_color": Color(1.0, 0.86, 0.42, 1.0) if downed_only else Color(0.45, 0.98, 0.68, 1.0),
		})
	if targets.is_empty():
		return
	_menu_page = MenuPage.TARGET_SELECT
	_orbital_menu.open_target_select(targets, default_idx)
	_update_status_ui()


func _handle_menu_input(event: InputEvent) -> void:
	if _orbital_menu != null:
		_orbital_menu.handle_input(event)


func _on_orbital_option_focused(opt: Dictionary) -> void:
	_last_focused_orbital_opt = opt
	var hint_text: String = str(opt.get("hint", ""))
	var left_k: String = InputManager.get_key_label("move_left")
	var right_k: String = InputManager.get_key_label("move_right")
	var confirm_badge: String = _get_active_confirm_badge()
	_info_label.text = "%s\n[%s/%s] Rotate Ring   %s Confirm" % [hint_text, left_k, right_k, confirm_badge]


func _on_orbital_option_confirmed(opt: Dictionary) -> void:
	if _active_unit == null:
		return
	var kind: String = str(opt.get("kind", ""))
	if not bool(opt.get("enabled", true)):
		if kind == "escape":
			_banner_label.text = "CAN'T ESCAPE!"
			_spawn_floating_text(_active_unit.actor_root.position + combat_config.floating_text_torso_offset, "CAN'T ESCAPE!", Color(1.0, 0.45, 0.45, 1.0), 9)
		elif kind == "open_duo_trio":
			var locked_msg: String = "PARTNER DOWNED!" if _has_downed_partner() else "TEAM BLAST LOCKED!"
			_banner_label.text = locked_msg
			_spawn_floating_text(_active_unit.actor_root.position + combat_config.floating_text_torso_offset, locked_msg, Color(0.95, 0.56, 0.44, 1.0), 8)
		else:
			_spawn_floating_text(_active_unit.actor_root.position + combat_config.floating_text_torso_offset, "UNAVAILABLE!", Color(0.90, 0.52, 0.52, 1.0), 8)
		return

	_active_unit.play_battle_anim("select_hold")

	match kind:
		"primary_attack", "secondary_attack":
			var chosen_atk: AttackData = opt.get("attack") as AttackData
			if chosen_atk == null:
				var regular_moves: Array[AttackData] = _get_regular_attacks(_active_unit)
				if not regular_moves.is_empty():
					chosen_atk = regular_moves[0]
			if chosen_atk != null:
				_pending_action_kind = "attack"
				_pending_attack = chosen_atk
				_target_return_page = MenuPage.ORBITAL_ROOT
				_open_enemy_target_select()
		"open_attacks":
			var regular_moves: Array[AttackData] = _get_regular_attacks(_active_unit)
			if regular_moves.size() == 1:
				_pending_action_kind = "attack"
				_pending_attack = regular_moves[0]
				_target_return_page = MenuPage.ORBITAL_ROOT
				_open_enemy_target_select()
			else:
				_open_compact_submenu(MenuPage.ATTACK_LIST)
		"open_specials":
			_open_compact_submenu(MenuPage.SPECIAL_LIST)
		"open_duo_trio":
			_open_compact_submenu(MenuPage.DUO_TRIO_LIST)
		"open_items":
			_open_compact_submenu(MenuPage.ITEM_LIST)
		"defend_stance":
			_close_orbital_menu()
			_execute_defend_stance()
		"escape":
			if not GameState.can_escape:
				_banner_label.text = "CAN'T ESCAPE!"
				_spawn_floating_text(_active_unit.actor_root.position + combat_config.floating_text_torso_offset, "CAN'T ESCAPE!", Color(1.0, 0.45, 0.45, 1.0), 9)
				_active_unit.play_battle_anim("menu_cancel")
			else:
				_close_orbital_menu()
				_enter_state(BattleState.ESCAPE_MASH)


func _on_submenu_item_focused(item: Dictionary) -> void:
	_last_focused_submenu_item = item
	var hint_text: String = str(item.get("hint", ""))
	var up_k: String = InputManager.get_key_label("move_up")
	var down_k: String = InputManager.get_key_label("move_down")
	var confirm_badge: String = _get_active_confirm_badge()
	var cancel_badge: String = _get_cancel_badge()
	_info_label.text = "%s\n[%s/%s] Select   %s Confirm   %s Back" % [hint_text, up_k, down_k, confirm_badge, cancel_badge]


func _on_submenu_item_confirmed(item: Dictionary) -> void:
	if _active_unit == null:
		return
	var kind: String = str(item.get("kind", ""))
	if not bool(item.get("enabled", true)):
		var msg: String = str(item.get("disabled_reason", "NOT ENOUGH SP!" if kind == "attack" else "EMPTY!"))
		_spawn_floating_text(_active_unit.actor_root.position + combat_config.floating_text_torso_offset, msg, Color(0.92, 0.50, 0.50, 1.0), 8)
		return

	match kind:
		"attack":
			_pending_action_kind = "attack"
			_pending_attack = item.get("attack") as AttackData
			_target_return_page = _menu_page
			_open_enemy_target_select()
		"heal_potion":
			_pending_action_kind = "heal_potion"
			_pending_attack = null
			_target_return_page = _menu_page
			_open_ally_target_select(false)
		"revive_tonic":
			_pending_action_kind = "revive_tonic"
			_pending_attack = null
			_target_return_page = _menu_page
			_open_ally_target_select(true)


func _on_submenu_cancelled() -> void:
	_menu_page = MenuPage.ORBITAL_ROOT
	if _active_unit != null:
		_active_unit.play_battle_anim("menu_cancel")
	if _orbital_menu != null:
		_orbital_menu.return_to_orbital()
	_update_status_ui()


func _on_target_focused(target: Dictionary) -> void:
	_last_focused_target = target
	var target_label: String = str(target.get("label", "Target"))
	var action_desc: String = "Heal Potion (+%d)" % potion_heal_amount
	if _pending_action_kind == "attack" and _pending_attack != null:
		action_desc = _pending_attack.move_name
	elif _pending_action_kind == "revive_tonic":
		action_desc = "Revive Tonic (%d%%)" % roundi(revive_hp_ratio * 100.0)
	var confirm_badge: String = _get_active_confirm_badge()
	var cancel_badge: String = _get_cancel_badge()
	_info_label.text = "Target: %s — %s\nSwitch Target   %s Confirm   %s Back" % [target_label, action_desc, confirm_badge, cancel_badge]


func _on_target_confirmed(target: Dictionary) -> void:
	if _active_unit == null:
		return
	_close_orbital_menu()
	match _pending_action_kind:
		"attack":
			_active_attack = _pending_attack
			if _active_attack != null and _active_attack.sp_cost > 0:
				_active_unit.sp = maxi(0, _active_unit.sp - _active_attack.sp_cost)
				_update_status_ui()
			_enter_state(BattleState.PLAYER_ACTION_EXEC)
		"heal_potion":
			var target_unit: PartyUnit = target.get("unit") as PartyUnit
			if target_unit == null or not target_unit.is_alive():
				target_unit = _active_unit
			_use_heal_potion(target_unit)
		"revive_tonic":
			var revive_unit: PartyUnit = target.get("unit") as PartyUnit
			if revive_unit != null and revive_unit.is_downed:
				_use_revive_tonic(revive_unit)


func _on_target_cancelled() -> void:
	if _target_return_page == MenuPage.ORBITAL_ROOT:
		_menu_page = MenuPage.ORBITAL_ROOT
		if _active_unit != null:
			_active_unit.play_battle_anim("menu_cancel")
		if _orbital_menu != null:
			_orbital_menu.return_to_orbital()
		_update_status_ui()
	else:
		_menu_page = _target_return_page
		if _orbital_menu != null:
			_orbital_menu.return_to_submenu()
		_update_status_ui()


func _execute_defend_stance() -> void:
	if _active_unit == null:
		return
	_close_orbital_menu()
	_active_unit.stance_active = true
	_active_unit.active_stance_type = _active_unit.data.defend_stance
	var pos: Vector2 = _active_unit.actor_root.position

	match _active_unit.data.defend_stance:
		CharacterData.DefendStanceType.REFLEX_BOOST:
			var bonus_ms: int = roundi(combat_config.reflex_boost_window_bonus * 1000.0)
			_banner_label.text = "%s enters %s!" % [_active_unit.data.display_name, _active_unit.data.defend_stance_label]
			_spawn_floating_text(pos + combat_config.floating_text_head_offset, "FOCUS STANCE!", Color(0.45, 0.94, 1.0, 1.0), 10)
			_spawn_floating_text(pos + combat_config.floating_text_torso_offset, "+%dms DEFENSE" % bonus_ms, Color(1.0, 0.90, 0.35, 1.0), 8)
		CharacterData.DefendStanceType.SP_BATTERY:
			var before_sp: int = _active_unit.sp
			_active_unit.sp = mini(_active_unit.max_sp, _active_unit.sp + combat_config.sp_battery_regen_amount)
			var gained: int = _active_unit.sp - before_sp
			var dr_pct: int = roundi((1.0 - combat_config.sp_battery_damage_scale) * 100.0)
			_banner_label.text = "%s channels SP Battery! (+%d SP, -%d%% dmg)" % [_active_unit.data.display_name, gained, dr_pct]
			_spawn_floating_text(pos + combat_config.floating_text_head_offset, "SP BATTERY!", Color(0.42, 0.78, 1.0, 1.0), 10)
			_spawn_floating_text(pos + combat_config.floating_text_torso_offset, "+%d SP" % gained, Color(0.55, 0.92, 1.0, 1.0), 9)
		CharacterData.DefendStanceType.EMPOWER_NEXT:
			_active_unit.empower_next_active = true
			_banner_label.text = "%s charges momentum! Next attack %.2fx!" % [_active_unit.data.display_name, combat_config.empower_next_damage_mult]
			_spawn_floating_text(pos + combat_config.floating_text_head_offset, "EMPOWERED!", Color(1.0, 0.64, 0.24, 1.0), 10)
			_spawn_floating_text(pos + combat_config.floating_text_torso_offset, "NEXT %.2fx" % combat_config.empower_next_damage_mult, Color(1.0, 0.88, 0.42, 1.0), 8)
		CharacterData.DefendStanceType.ALLY_COVER:
			_active_unit.ally_cover_ready = true
			_banner_label.text = "%s raises Ally Cover! (Ready to intercept + guard boost)" % _active_unit.data.display_name
			_spawn_floating_text(pos + combat_config.floating_text_head_offset, "ALLY COVER!", Color(0.55, 0.95, 0.65, 1.0), 10)

	_apply_stance_tint(_active_unit)
	_update_status_ui()
	_enter_state(BattleState.RESOLVE_DAMAGE)


func _expire_turn_scoped_stances(unit: PartyUnit) -> void:
	if unit == null or not unit.stance_active:
		return
	if unit.active_stance_type != CharacterData.DefendStanceType.EMPOWER_NEXT:
		unit.stance_active = false
		unit.ally_cover_ready = false
	elif not unit.empower_next_active:
		unit.stance_active = false


func _get_stance_description(char_data: CharacterData) -> String:
	match char_data.defend_stance:
		CharacterData.DefendStanceType.REFLEX_BOOST:
			var bonus_ms: int = roundi(combat_config.reflex_boost_window_bonus * 1000.0)
			return "%s — Widens Dodge, Guard & Parry windows by +%dms until next turn." % [char_data.defend_stance_label, bonus_ms]
		CharacterData.DefendStanceType.SP_BATTERY:
			var dr_pct: int = roundi((1.0 - combat_config.sp_battery_damage_scale) * 100.0)
			return "%s — Restores +%d SP and reduces incoming damage by %d%% until next turn." % [char_data.defend_stance_label, combat_config.sp_battery_regen_amount, dr_pct]
		CharacterData.DefendStanceType.EMPOWER_NEXT:
			return "%s — Next Attack or Ídeos deals %.2fx damage with a wider Excellent window." % [char_data.defend_stance_label, combat_config.empower_next_damage_mult]
		CharacterData.DefendStanceType.ALLY_COVER:
			var cover_pct: int = roundi((1.0 - combat_config.ally_cover_damage_scale) * 100.0)
			return "%s — Intercepts incoming hits for allies and grants +%d%% bonus guard reduction." % [char_data.defend_stance_label, cover_pct]
		_:
			return char_data.defend_stance_label


func _get_active_stance_badge(unit: PartyUnit) -> String:
	if unit == null:
		return ""
	if unit.has_escaped:
		return "ESCAPED"
	if not unit.is_alive():
		return "DOWNED"
	var parts: PackedStringArray = PackedStringArray()
	if _has_downed_partner():
		var pen_pct: int = roundi((1.0 - combat_config.downed_partner_evasion_penalty) * 100.0)
		parts.append("CARRY (-%d%% EVA)" % pen_pct)
	if unit.empower_next_active:
		parts.append("EMP %.2fx" % combat_config.empower_next_damage_mult)
	elif unit.stance_active:
		match unit.active_stance_type:
			CharacterData.DefendStanceType.REFLEX_BOOST:
				parts.append("FOCUS +%dms" % roundi(combat_config.reflex_boost_window_bonus * 1000.0))
			CharacterData.DefendStanceType.SP_BATTERY:
				parts.append("%s BAT -%d%%" % [unit.data.get_stat_label("sp"), roundi((1.0 - combat_config.sp_battery_damage_scale) * 100.0)])
			CharacterData.DefendStanceType.ALLY_COVER:
				parts.append("COVER")
	return " | ".join(parts)


func _get_stance_tint(unit: PartyUnit) -> Color:
	if unit == null:
		return Color.WHITE
	if not unit.is_alive():
		return Color(0.42, 0.40, 0.46, 0.52)
	if unit.stance_active or unit.empower_next_active:
		return Color(0.90, 1.08, 1.22, 1.0)
	if _has_downed_partner():
		return Color(0.88, 0.86, 0.94, 1.0)
	return Color.WHITE


func _apply_stance_tint(unit: PartyUnit) -> void:
	if unit == null:
		return
	unit.set_visual_modulate(_get_stance_tint(unit))


func _use_heal_potion(target_unit: PartyUnit = null) -> void:
	if _active_unit == null:
		return
	var recipient: PartyUnit = target_unit if (target_unit != null and target_unit.is_in_battle()) else _active_unit
	_potions_left = maxi(0, _potions_left - 1)
	var before: int = recipient.hp
	recipient.hp = mini(recipient.max_hp, recipient.hp + potion_heal_amount)
	var healed: int = recipient.hp - before
	var hp_lbl: String = recipient.data.get_stat_label("hp")
	_close_orbital_menu()
	if recipient == _active_unit:
		_banner_label.text = "%s used Heal Potion! Restored %d %s." % [_active_unit.data.display_name, healed, hp_lbl]
	else:
		_banner_label.text = "%s healed %s with Heal Potion! (+%d %s)" % [_active_unit.data.display_name, recipient.data.display_name, healed, hp_lbl]
	_spawn_floating_text(recipient.actor_root.position + combat_config.floating_text_torso_offset, "+%d %s" % [healed, hp_lbl], Color(0.40, 1.0, 0.58, 1.0), 10)
	_enter_state(BattleState.RESOLVE_DAMAGE)


func _use_revive_tonic(target_unit: PartyUnit) -> void:
	if _active_unit == null or target_unit == null or not target_unit.is_downed:
		return
	_revives_left = maxi(0, _revives_left - 1)
	target_unit.is_downed = false
	target_unit.acted_in_party_cycle = false
	var restored_hp: int = maxi(1, roundi(float(target_unit.max_hp) * revive_hp_ratio))
	target_unit.hp = mini(target_unit.max_hp, restored_hp)
	target_unit.action_value = _calc_turn_delay(_get_unit_current_speed(target_unit))
	target_unit.set_visual_rotation(0.0)
	target_unit.play_battle_anim("battle_idle")
	_apply_stance_tint(target_unit)
	var hp_lbl: String = target_unit.data.get_stat_label("hp")
	_close_orbital_menu()
	_banner_label.text = "%s revived %s! (+%d %s)" % [_active_unit.data.display_name, target_unit.data.display_name, target_unit.hp, hp_lbl]
	_spawn_floating_text(target_unit.actor_root.position + combat_config.floating_text_head_offset, "REVIVED!", Color(1.0, 0.92, 0.36, 1.0), 11)
	_spawn_floating_text(target_unit.actor_root.position + combat_config.floating_text_torso_offset, "+%d %s" % [target_unit.hp, hp_lbl], Color(0.45, 1.0, 0.65, 1.0), 9)
	_update_carry_tether_visual()
	_update_turn_order_ui()
	_enter_state(BattleState.RESOLVE_DAMAGE)


# ==============================================================================
# ACTIVE INDIVIDUAL CHARACTER ESCAPE MASH SEQUENCE
# ==============================================================================

func _start_escape_mash() -> void:
	if _active_unit == null:
		_enter_state(BattleState.TURN_QUEUE_NEXT)
		return
	var timing_scale: float = maxf(0.25, GameState.difficulty_timing_scale)
	_escape_required_presses = maxf(
		1.0,
		combat_config.escape_base_presses
		* (1.0 + float(GameState.consecutive_escapes) * combat_config.escape_streak_mult_step)
		* maxf(0.1, GameState.encounter_escape_multiplier)
		/ timing_scale
	)
	_escape_progress = 0.0
	_escape_time_left = maxf(0.1, combat_config.escape_duration)
	_escape_resolved = false
	_escape_succeeded = false
	_escape_exit_timer = 0.0

	var hero_btn: String = _get_hero_badge(_active_unit.index)
	var hero_name: String = _active_unit.data.display_name.to_upper()
	_escape_panel.visible = true
	_escape_prompt_label.text = "%s: MASH %s TO ESCAPE!" % [hero_name, hero_btn]
	_escape_mash_bar.max_value = _escape_required_presses
	_escape_mash_bar.value = 0.0
	_escape_timer_label.text = "Time: %.1fs   (0 / %d)" % [_escape_time_left, ceili(_escape_required_presses)]

	_banner_label.text = "%s FLEEING — MASH %s!" % [hero_name, hero_btn]
	_info_label.text = "Mash %s before the timer hits 0! (Escape Streak: %d)" % [hero_btn, GameState.consecutive_escapes]

	# Only the acting hero turns to flee and runs
	_active_unit.set_visual_flip_h(true)
	_active_unit.play_battle_anim("battle_run")
	if _action_prompt != null:
		_action_prompt.show_cue(_get_hero_input_action(_active_unit.index), true, false)


func _handle_escape_input(event: InputEvent) -> void:
	if _escape_resolved or _active_unit == null:
		return
	var hero_action: StringName = _get_hero_input_action(_active_unit.index)
	if event.is_action_pressed(hero_action):
		get_viewport().set_input_as_handled()
		if _action_prompt != null:
			_action_prompt.trigger_press(hero_action, false)
		_escape_progress = minf(_escape_required_presses, _escape_progress + 1.0)
		_escape_mash_bar.value = _escape_progress
		if _escape_progress >= _escape_required_presses:
			_on_escape_succeeded()
		return
	for other_action: String in ["combat_hero_1", "combat_hero_2", "combat_hero_3", "combat_confirm", "ui_accept"]:
		if StringName(other_action) != hero_action and event.is_action_pressed(other_action):
			get_viewport().set_input_as_handled()
			return


func _process_escape_mash(delta: float) -> void:
	if _active_unit == null:
		_escape_panel.visible = false
		_enter_state(BattleState.TURN_QUEUE_NEXT)
		return
	var base_pos: Vector2 = _get_hero_base_offset(_active_unit)
	if _escape_resolved:
		if _escape_succeeded:
			_escape_exit_timer += delta
			var dur: float = maxf(0.05, combat_config.escape_sprint_duration)
			var u: float = clampf(_escape_exit_timer / dur, 0.0, 1.0)
			_active_unit.actor_root.position = _active_unit.home_pos + Vector2(-combat_config.escape_sprint_distance * u, 0.0)
			var sprint_bob: float = 0.0 if _active_unit.has_animated_sprite() else absf(sin(_escape_exit_timer * 24.0)) * 3.5
			_active_unit.set_visual_position(Vector2(base_pos.x, base_pos.y - sprint_bob))
			if _escape_exit_timer >= dur:
				_escape_panel.visible = false
				_active_unit.actor_root.visible = false
				_update_status_ui()
				if _get_living_party_units().is_empty():
					_save_party_vitals_to_gamestate(true)
					GameState.record_escape_success()
					GameState.end_battle("escaped")
				else:
					_enter_state(BattleState.TURN_QUEUE_NEXT)
		return

	_escape_time_left = maxf(0.0, _escape_time_left - delta)
	_escape_progress = maxf(0.0, _escape_progress - combat_config.escape_bar_decay_rate * delta)
	_escape_mash_bar.value = _escape_progress
	_escape_timer_label.text = "Time: %.1fs   (%.1f / %.1f)" % [_escape_time_left, _escape_progress, _escape_required_presses]

	var run_bob: float = 0.0 if _active_unit.has_animated_sprite() else absf(sin((combat_config.escape_duration - _escape_time_left) * 20.0)) * 2.5
	_active_unit.set_visual_position(Vector2(base_pos.x, base_pos.y - run_bob))

	if _escape_time_left <= 0.0:
		_on_escape_failed()


func _on_escape_succeeded() -> void:
	_escape_resolved = true
	_escape_succeeded = true
	_escape_exit_timer = 0.0
	if _active_unit != null:
		if _action_prompt != null:
			_action_prompt.hide_prompt()
		_active_unit.has_escaped = true
		_active_unit.stance_active = false
		_active_unit.ally_cover_ready = false
		_active_unit.empower_next_active = false
		# Preserve this hero's current HP/SP immediately
		GameState.set_vitals(_active_unit.data.character_id, maxi(1, _active_unit.hp), maxi(0, _active_unit.sp))
		var remaining_allies: int = _get_living_party_units().size()
		_escape_prompt_label.text = "%s ESCAPED!" % _active_unit.data.display_name.to_upper()
		if remaining_allies > 0:
			_escape_timer_label.text = "%d ally still in battle!" % remaining_allies if remaining_allies == 1 else "%d allies still in battle!" % remaining_allies
			_banner_label.text = "%s escaped! Remaining allies hold the line!" % _active_unit.data.display_name
		else:
			_escape_timer_label.text = "All living heroes escaped! (Streak: %d)" % (GameState.consecutive_escapes + 1)
			_banner_label.text = "ALL HEROES ESCAPED!"
		_spawn_floating_text(_active_unit.actor_root.position + combat_config.floating_text_head_offset, "ESCAPED!", Color(0.45, 1.0, 0.72, 1.0), 10)
	_update_status_ui()


func _on_escape_failed() -> void:
	_escape_resolved = true
	_escape_succeeded = false
	_escape_panel.visible = false
	if _active_unit != null:
		var base_pos: Vector2 = _get_hero_base_offset(_active_unit)
		if _action_prompt != null:
			_action_prompt.hide_prompt()
		_active_unit.set_visual_flip_h(false)
		_active_unit.set_visual_position(base_pos)
		_active_unit.play_battle_anim("battle_idle")
		_banner_label.text = "ESCAPE FAILED! %s's turn ends!" % _active_unit.data.display_name
		_spawn_floating_text(_active_unit.actor_root.position + combat_config.floating_text_head_offset, "ESCAPE FAILED!", Color(1.0, 0.44, 0.42, 1.0), 9)
	else:
		_banner_label.text = "ESCAPE FAILED!"
	_enter_state(BattleState.RESOLVE_DAMAGE)


# ==============================================================================
# OFFENSE ACTION COMMANDS (5-TIER RATINGS, TIMED_STRIKE & CHARGE_RELEASE)
# ==============================================================================

func _get_offense_windows(is_rhythm: bool = false) -> Dictionary:
	var timing_scale: float = maxf(0.25, GameState.difficulty_timing_scale)
	var empower_bonus: float = combat_config.empower_next_window_bonus if (_active_unit != null and _active_unit.empower_next_active) else 0.0
	var bond_bonus: float = _rhythm_bond_window_bonus if is_rhythm else (combat_config.bond_timing_boost_bonus if _has_bond_timing_boost() else 0.0)
	var flat_bonus: float = empower_bonus + bond_bonus
	var exc: float = combat_config.offense_excellent_window * timing_scale + flat_bonus
	var grt: float = maxf(exc, combat_config.offense_great_window * timing_scale + flat_bonus)
	var good: float = maxf(grt, combat_config.offense_good_window * timing_scale + flat_bonus)
	var ok: float = maxf(good, combat_config.offense_ok_window * timing_scale + flat_bonus)
	return {
		"excellent": exc,
		"great": grt,
		"good": good,
		"ok": ok,
	}


func _evaluate_offense_timing(abs_offset: float, windows: Dictionary) -> OffenseRating:
	if abs_offset <= float(windows["excellent"]):
		return OffenseRating.EXCELLENT
	if abs_offset <= float(windows["great"]):
		return OffenseRating.GREAT
	if abs_offset <= float(windows["good"]):
		return OffenseRating.GOOD
	if abs_offset <= float(windows["ok"]):
		return OffenseRating.OK
	return OffenseRating.MISS


func _get_offense_rating_info(rating: OffenseRating) -> Dictionary:
	match rating:
		OffenseRating.EXCELLENT:
			return {
				"rating": rating,
				"mult": combat_config.rating_excellent_mult,
				"label": combat_config.rating_excellent_label,
				"color": Color(1.0, 0.88, 0.22, 1.0),
				"hitstop": combat_config.hitstop_excellent,
				"shake_scale": 1.15,
				"zoom_scale": 1.0,
				"score": 4.0,
			}
		OffenseRating.GREAT:
			return {
				"rating": rating,
				"mult": combat_config.rating_great_mult,
				"label": combat_config.rating_great_label,
				"color": Color(1.0, 0.68, 0.26, 1.0),
				"hitstop": combat_config.hitstop_great,
				"shake_scale": 0.85,
				"zoom_scale": 0.70,
				"score": 3.0,
			}
		OffenseRating.GOOD:
			return {
				"rating": rating,
				"mult": combat_config.rating_good_mult,
				"label": combat_config.rating_good_label,
				"color": Color(0.45, 0.94, 0.56, 1.0),
				"hitstop": combat_config.hitstop_good,
				"shake_scale": 0.55,
				"zoom_scale": 0.40,
				"score": 2.0,
			}
		OffenseRating.OK:
			return {
				"rating": rating,
				"mult": combat_config.rating_ok_mult,
				"label": combat_config.rating_ok_label,
				"color": Color(0.62, 0.84, 1.0, 1.0),
				"hitstop": combat_config.hitstop_good * 0.5,
				"shake_scale": 0.30,
				"zoom_scale": 0.20,
				"score": 1.0,
			}
		_:
			return {
				"rating": OffenseRating.MISS,
				"mult": combat_config.rating_miss_mult,
				"label": combat_config.rating_miss_label,
				"color": Color(0.75, 0.78, 0.85, 1.0),
				"hitstop": 0.0,
				"shake_scale": 0.0,
				"zoom_scale": 0.0,
				"score": 0.0,
			}


func _rating_from_cumulative_score(avg_score: float) -> OffenseRating:
	if avg_score >= 3.5:
		return OffenseRating.EXCELLENT
	if avg_score >= 2.5:
		return OffenseRating.GREAT
	if avg_score >= 1.5:
		return OffenseRating.GOOD
	if avg_score >= 0.5:
		return OffenseRating.OK
	return OffenseRating.MISS


func _spawn_hit_callouts(world_pos: Vector2, rating_info: Dictionary, dmg: int, is_lucky: bool) -> void:
	var fallback_miss: String = combat_config.rating_miss_label if combat_config != null else "oof.."
	var label_text: String = str(rating_info.get("label", fallback_miss))
	var label_color: Color = rating_info.get("color", Color.WHITE) as Color
	_spawn_floating_text(world_pos + combat_config.floating_text_head_offset, label_text, label_color, 11)
	if is_lucky:
		_spawn_floating_text(world_pos + combat_config.floating_text_head_offset + Vector2(0.0, -14.0), "LUCKY!", Color(1.0, 0.96, 0.35, 1.0), 11, 34.0)
	var dmg_color: Color = Color(1.0, 0.90, 0.28, 1.0) if is_lucky else Color(1.0, 0.42, 0.36, 1.0)
	_spawn_floating_text(world_pos + combat_config.floating_text_torso_offset + Vector2(18.0, 0.0), "-%d" % dmg, dmg_color, 10)


func _start_player_attack() -> void:
	if _active_attack == null or _active_unit == null:
		_enter_state(BattleState.RESOLVE_DAMAGE)
		return

	_offense_timer = 0.0
	_current_chain_hit = 1
	_timed_press_recorded = false
	_timed_press_offset = 999.0
	_timed_press_too_early = false
	_charge_elapsed = 0.0
	_pending_hammer_rating = OffenseRating.MISS
	_attack_had_excellent = false
	_cumulative_rating_score_sum = 0.0
	_cumulative_rating_hits = 0
	_offense_start_pos = _active_unit.home_pos

	var hero_action: StringName = _get_hero_input_action(_active_unit.index)
	var hero_btn: String = _get_hero_badge(_active_unit.index)
	_banner_label.text = "%s: %s — %s" % [_active_unit.data.display_name, _active_attack.move_name.to_upper(), _format_attack_hint(_active_attack, _active_unit.index)]

	match _active_attack.command_type:
		AttackData.CommandType.TIMED_STRIKE:
			_offense_phase = OffensePhase.APPROACH
			_offense_target_pos = _enemy_home + combat_config.timed_strike_target_offset
			_active_unit.play_battle_anim("battle_dodge")
			var max_hits: int = _get_effective_max_chain_hits(_active_attack)
			_info_label.text = "TIMED STRIKE (Max %d hits): Press %s right on impact!" % [max_hits, hero_btn]
			if _action_prompt != null:
				_action_prompt.show_cue(hero_action, true, false)
		AttackData.CommandType.CHARGE_RELEASE:
			_offense_phase = OffensePhase.APPROACH
			_offense_target_pos = _enemy_home + combat_config.charge_approach_offset
			_active_unit.play_battle_anim("battle_run")
			if not _active_unit.has_animated_sprite():
				_active_unit.hammer.visible = true
				_active_unit.hammer.rotation = -0.3
			_info_label.text = "CHARGE & RELEASE: Hold %s and release during the golden PEAK!" % hero_btn
			if _action_prompt != null:
				_action_prompt.show_cue(hero_action, true, false)
		AttackData.CommandType.RHYTHM_COMBO:
			_start_rhythm_combo()
		_:
			_offense_phase = OffensePhase.APPROACH
			_offense_target_pos = _enemy_home + combat_config.charge_approach_offset * 0.5


func _handle_offense_input(event: InputEvent) -> void:
	if _active_attack == null or _active_unit == null:
		return

	if _active_attack.command_type == AttackData.CommandType.RHYTHM_COMBO:
		_handle_rhythm_combo_input(event)
		return

	var hero_action: StringName = _get_hero_input_action(_active_unit.index)
	if _active_attack.command_type == AttackData.CommandType.TIMED_STRIKE:
		if not event.is_action_pressed(hero_action):
			for other_action: String in ["combat_hero_1", "combat_hero_2", "combat_hero_3", "combat_confirm", "ui_accept"]:
				if StringName(other_action) != hero_action and event.is_action_pressed(other_action):
					get_viewport().set_input_as_handled()
					return
			return
		get_viewport().set_input_as_handled()
		if _action_prompt != null:
			_action_prompt.trigger_press(hero_action, false)
		if _timed_press_recorded or _timed_press_too_early:
			return

		var windows: Dictionary = _get_offense_windows(false)
		var eff_ok: float = float(windows["ok"])
		if _offense_phase == OffensePhase.APPROACH or _offense_phase == OffensePhase.BOUNCE:
			var seg_duration: float = _active_attack.approach_duration if _offense_phase == OffensePhase.APPROACH else _active_attack.bounce_duration
			var time_to_impact: float = seg_duration - _offense_timer
			if time_to_impact <= eff_ok:
				_timed_press_recorded = true
				_timed_press_offset = -time_to_impact
			else:
				_timed_press_too_early = true
				_spawn_floating_text(_active_unit.actor_root.position + Vector2(0, -40), "EARLY", Color(0.82, 0.62, 0.52, 1.0), 8, 22.0)
		elif _offense_phase == OffensePhase.IMPACT_GRACE:
			_timed_press_recorded = true
			_timed_press_offset = _offense_timer
			_resolve_timed_strike_hit()

	elif _active_attack.command_type == AttackData.CommandType.CHARGE_RELEASE:
		if _offense_phase == OffensePhase.CHARGING and event.is_action_released(hero_action):
			get_viewport().set_input_as_handled()
			_release_hammer_charge()
			return
		for other_action: String in ["combat_hero_1", "combat_hero_2", "combat_hero_3", "combat_confirm", "ui_accept"]:
			if StringName(other_action) != hero_action and event.is_action_pressed(other_action):
				get_viewport().set_input_as_handled()
				return


func _process_player_action(delta: float) -> void:
	if _active_attack == null or _active_unit == null:
		_enter_state(BattleState.RESOLVE_DAMAGE)
		return

	match _active_attack.command_type:
		AttackData.CommandType.TIMED_STRIKE:
			_process_timed_strike(delta)
		AttackData.CommandType.CHARGE_RELEASE:
			_process_charge_release(delta)
		AttackData.CommandType.RHYTHM_COMBO:
			_process_rhythm_combo(delta)
		_:
			_enter_state(BattleState.RESOLVE_DAMAGE)


func _process_timed_strike(delta: float) -> void:
	var windows: Dictionary = _get_offense_windows(false)
	var eff_ok: float = float(windows["ok"])
	var base_pos: Vector2 = _get_hero_base_offset(_active_unit)
	var base_scale: Vector2 = _get_hero_base_scale()
	var land_offset_y: float = combat_config.timed_strike_target_offset.y
	match _offense_phase:
		OffensePhase.APPROACH:
			_offense_timer += delta
			var dur: float = maxf(0.05, _active_attack.approach_duration)
			var u: float = clampf(_offense_timer / dur, 0.0, 1.0)
			var ground_pos: Vector2 = _offense_start_pos.lerp(_enemy_home + combat_config.timed_strike_ground_offset, u)
			var arc_y: float = -42.0 * 4.0 * u * (1.0 - u) + land_offset_y * u
			_active_unit.actor_root.position = ground_pos
			_active_unit.set_visual_position(Vector2(base_pos.x, base_pos.y + arc_y))
			_update_unit_shadow(_active_unit, absf(arc_y))

			var remaining: float = dur - _offense_timer
			if remaining <= eff_ok and remaining > 0.0:
				_active_unit.set_visual_modulate(Color(1.25, 1.25, 0.85, 1.0))
			else:
				_active_unit.set_visual_modulate(Color.WHITE)

			if _offense_timer >= dur:
				if _timed_press_recorded or _timed_press_too_early:
					_resolve_timed_strike_hit()
				else:
					_offense_phase = OffensePhase.IMPACT_GRACE
					_offense_timer = 0.0
					_active_unit.set_visual_scale(Vector2(base_scale.x * 1.10, base_scale.y * 0.875))

		OffensePhase.IMPACT_GRACE:
			_offense_timer += delta
			if _offense_timer >= eff_ok:
				_resolve_timed_strike_hit()

		OffensePhase.BOUNCE:
			_offense_timer += delta
			var dur: float = maxf(0.05, _active_attack.bounce_duration)
			var u: float = clampf(_offense_timer / dur, 0.0, 1.0)
			var arc_y: float = land_offset_y - 34.0 * 4.0 * u * (1.0 - u)
			_active_unit.actor_root.position = _enemy_home + combat_config.timed_strike_ground_offset
			_active_unit.set_visual_position(Vector2(base_pos.x, base_pos.y + arc_y))
			_active_unit.set_visual_scale(base_scale)
			_update_unit_shadow(_active_unit, absf(arc_y))

			var remaining: float = dur - _offense_timer
			if remaining <= eff_ok and remaining > 0.0:
				_active_unit.set_visual_modulate(Color(1.25, 1.25, 0.85, 1.0))
			else:
				_active_unit.set_visual_modulate(Color.WHITE)

			if _offense_timer >= dur:
				if _timed_press_recorded or _timed_press_too_early:
					_resolve_timed_strike_hit()
				else:
					_offense_phase = OffensePhase.IMPACT_GRACE
					_offense_timer = 0.0
					_active_unit.set_visual_scale(Vector2(base_scale.x * 1.10, base_scale.y * 0.875))

		OffensePhase.RETURN:
			_offense_timer += delta
			var dur: float = combat_config.player_return_duration
			var u: float = clampf(_offense_timer / dur, 0.0, 1.0)
			_active_unit.actor_root.position = _offense_start_pos.lerp(_active_unit.home_pos, u)
			var arc_y: float = -20.0 * 4.0 * u * (1.0 - u)
			_active_unit.set_visual_position(Vector2(base_pos.x, base_pos.y + arc_y))
			_active_unit.set_visual_scale(base_scale)
			_active_unit.set_visual_modulate(Color.WHITE)
			_update_unit_shadow(_active_unit, absf(arc_y))
			if _offense_timer >= dur:
				_finish_player_attack_turn()


func _resolve_timed_strike_hit() -> void:
	_active_unit.set_visual_scale(_get_hero_base_scale())
	_active_unit.set_visual_modulate(Color.WHITE)
	_active_unit.play_battle_anim("battle_attack")

	var windows: Dictionary = _get_offense_windows(false)
	var abs_offset: float = absf(_timed_press_offset) if _timed_press_recorded else 999.0
	var rating: OffenseRating = _evaluate_offense_timing(abs_offset, windows) if _timed_press_recorded else OffenseRating.MISS
	var rating_info: Dictionary = _get_offense_rating_info(rating)

	_cumulative_rating_score_sum += float(rating_info["score"])
	_cumulative_rating_hits += 1

	var max_chain: int = _get_effective_max_chain_hits(_active_attack)
	var is_final_hit: bool = (rating == OffenseRating.MISS) or (_current_chain_hit >= max_chain)
	var applied_info: Dictionary = rating_info
	if _active_attack.scaling_mode == AttackData.ScalingMode.CUMULATIVE_FINISHER and is_final_hit and _cumulative_rating_hits > 0:
		var cum_rating: OffenseRating = _rating_from_cumulative_score(_cumulative_rating_score_sum / float(_cumulative_rating_hits))
		applied_info = _get_offense_rating_info(cum_rating)

	var multiplier: float = float(applied_info["mult"])
	var hitstop: float = float(applied_info["hitstop"])
	var shake_scale: float = float(applied_info["shake_scale"])
	var zoom_scale: float = float(applied_info["zoom_scale"])

	if rating == OffenseRating.EXCELLENT:
		_attack_had_excellent = true
		_excellent_count += 1
	if shake_scale > 0.0:
		var skill_mult: float = 1.20 if _active_attack.category == AttackData.AttackCategory.SPECIAL_SKILL else 1.0
		_trigger_camera_shake(
			combat_config.camera_shake_strength * shake_scale * skill_mult,
			combat_config.camera_shake_duration,
			combat_config.camera_zoom_punch * zoom_scale
		)

	var hit_result: Dictionary = _apply_damage_to_enemy(_active_attack.base_power, multiplier, _active_unit, _active_attack, int(applied_info["rating"]))
	var dmg: int = int(hit_result["damage"])
	var is_lucky: bool = bool(hit_result["is_lucky"])
	_spawn_hit_callouts(_enemy_home, applied_info, dmg, is_lucky)
	if hitstop > 0.0:
		_hitstop_timer = hitstop

	if rating != OffenseRating.MISS and _current_chain_hit < max_chain and _enemy_hp > 0:
		_current_chain_hit += 1
		_timed_press_recorded = false
		_timed_press_offset = 999.0
		_timed_press_too_early = false
		_offense_phase = OffensePhase.BOUNCE
		_offense_timer = 0.0
		_banner_label.text = "BOUNCE CHAIN (%d/%d)! Press %s on impact!" % [_current_chain_hit, max_chain, _get_hero_badge(_active_unit.index)]
	else:
		_offense_phase = OffensePhase.RETURN
		_offense_timer = 0.0
		_offense_start_pos = _active_unit.actor_root.position
		if not _timed_press_recorded and _action_prompt != null:
			_action_prompt.hide_prompt()


func _get_effective_charge_peak_duration() -> float:
	if _active_attack == null:
		return 0.0
	var timing_scale: float = maxf(0.25, GameState.difficulty_timing_scale)
	var empower_bonus: float = combat_config.empower_next_window_bonus if (_active_unit != null and _active_unit.empower_next_active) else 0.0
	var bond_bonus: float = combat_config.bond_timing_boost_bonus if _has_bond_timing_boost() else 0.0
	return _active_attack.charge_peak_duration * timing_scale + empower_bonus + bond_bonus


func _process_charge_release(delta: float) -> void:
	var hero_action: StringName = _get_hero_input_action(_active_unit.index)
	var hero_btn: String = _get_hero_badge(_active_unit.index)
	var base_pos: Vector2 = _get_hero_base_offset(_active_unit)
	var base_scale: Vector2 = _get_hero_base_scale()
	match _offense_phase:
		OffensePhase.APPROACH:
			_offense_timer += delta
			var dur: float = maxf(0.05, _active_attack.approach_duration)
			var u: float = clampf(_offense_timer / dur, 0.0, 1.0)
			_active_unit.actor_root.position = _offense_start_pos.lerp(_offense_target_pos, u)
			if _offense_timer >= dur:
				_offense_timer = 0.0
				_charge_elapsed = 0.0
				_setup_charge_bar_visuals()
				_active_unit.play_battle_anim("select_hold")
				if Input.is_action_pressed(hero_action):
					_offense_phase = OffensePhase.CHARGING
					if _action_prompt != null:
						_action_prompt.trigger_press(hero_action, true)
				else:
					_offense_phase = OffensePhase.WAIT_CHARGE_HOLD
					_active_unit.charge_stage_label.text = "HOLD %s!" % hero_btn
					if _action_prompt != null:
						_action_prompt.show_cue(hero_action, true, false)

		OffensePhase.WAIT_CHARGE_HOLD:
			_offense_timer += delta
			if Input.is_action_pressed(hero_action):
				_offense_phase = OffensePhase.CHARGING
				_charge_elapsed = 0.0
				if _action_prompt != null:
					_action_prompt.trigger_press(hero_action, true)
			elif _offense_timer >= 1.6:
				_pending_hammer_rating = OffenseRating.MISS
				_begin_hammer_swing()

		OffensePhase.CHARGING:
			_charge_elapsed += delta
			var low_end: float = _active_attack.charge_low_duration
			var peak_end: float = low_end + _get_effective_charge_peak_duration()
			var max_charge: float = peak_end + _active_attack.charge_overcharge_grace

			_update_charge_bar_progress(_charge_elapsed, low_end, peak_end, max_charge)

			if _charge_elapsed < low_end:
				var t: float = _charge_elapsed / maxf(0.01, low_end)
				_active_unit.set_visual_scale(Vector2(lerpf(base_scale.x, base_scale.x * 0.925, t), lerpf(base_scale.y, base_scale.y * 1.06, t)))
				_active_unit.set_visual_modulate(Color(0.85, 0.96, 1.15, 1.0))
				_active_unit.hammer.rotation = lerpf(-0.4, -1.25, t)
				_active_unit.charge_stage_label.text = "CHARGING..."
				_active_unit.charge_stage_label.add_theme_color_override("font_color", Color(0.68, 0.88, 1.0, 1.0))
			elif _charge_elapsed < peak_end:
				_active_unit.set_visual_scale(Vector2(base_scale.x * 1.175, base_scale.y * 1.125))
				_active_unit.set_visual_modulate(Color(1.5, 1.35, 0.45, 1.0))
				_active_unit.hammer.rotation = -1.65
				_active_unit.charge_stage_label.text = "PEAK! RELEASE!"
				_active_unit.charge_stage_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.25, 1.0))
			else:
				var jitter_x: float = sin(_charge_elapsed * 65.0) * 2.5
				_active_unit.set_visual_position(Vector2(base_pos.x + jitter_x, base_pos.y))
				_active_unit.set_visual_scale(Vector2(base_scale.x * 1.05, base_scale.y * 0.95))
				_active_unit.set_visual_modulate(Color(1.35, 0.45, 0.45, 1.0))
				_active_unit.hammer.rotation = -1.9 + sin(_charge_elapsed * 55.0) * 0.2
				_active_unit.charge_stage_label.text = "OVERCHARGE!"
				_active_unit.charge_stage_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35, 1.0))

			if not Input.is_action_pressed(hero_action):
				_release_hammer_charge()
			elif _charge_elapsed >= max_charge:
				_pending_hammer_rating = OffenseRating.MISS
				_begin_hammer_swing()

		OffensePhase.SWING:
			_offense_timer += delta
			var dur: float = combat_config.hammer_swing_duration
			var u: float = clampf(_offense_timer / dur, 0.0, 1.0)
			if _pending_hammer_rating == OffenseRating.MISS:
				_active_unit.hammer.rotation = lerpf(-1.6, 0.45, u)
				_active_unit.set_visual_position(Vector2(base_pos.x + lerpf(0.0, 6.0, u), base_pos.y + 2.0))
			else:
				_active_unit.hammer.rotation = lerpf(-1.6, 1.25, u)
			if _offense_timer >= dur:
				_resolve_hammer_hit()

		OffensePhase.RETURN:
			_offense_timer += delta
			var dur: float = combat_config.player_return_duration
			var u: float = clampf(_offense_timer / dur, 0.0, 1.0)
			_active_unit.actor_root.position = _offense_start_pos.lerp(_active_unit.home_pos, u)
			_active_unit.set_visual_position(base_pos)
			_active_unit.set_visual_scale(base_scale)
			_active_unit.set_visual_modulate(Color.WHITE)
			if _offense_timer >= dur:
				_finish_player_attack_turn()


func _release_hammer_charge() -> void:
	var low_end: float = maxf(0.05, _active_attack.charge_low_duration)
	var peak_end: float = low_end + _get_effective_charge_peak_duration()
	var post_peak_grace: float = combat_config.charge_post_peak_great_grace
	if _charge_elapsed >= low_end and _charge_elapsed <= peak_end:
		_pending_hammer_rating = OffenseRating.EXCELLENT
	elif (_charge_elapsed >= low_end * combat_config.charge_great_threshold_ratio and _charge_elapsed < low_end) or (_charge_elapsed > peak_end and _charge_elapsed <= peak_end + post_peak_grace):
		_pending_hammer_rating = OffenseRating.GREAT
	elif _charge_elapsed >= low_end * combat_config.charge_good_threshold_ratio and _charge_elapsed < low_end:
		_pending_hammer_rating = OffenseRating.GOOD
	elif _charge_elapsed < low_end:
		_pending_hammer_rating = OffenseRating.OK
	else:
		_pending_hammer_rating = OffenseRating.MISS
	_begin_hammer_swing()


func _begin_hammer_swing() -> void:
	_active_unit.charge_bar_root.visible = false
	if _action_prompt != null:
		_action_prompt.hide_prompt()
	_active_unit.set_visual_position(_get_hero_base_offset(_active_unit))
	_active_unit.set_visual_scale(_get_hero_base_scale())
	_active_unit.set_visual_modulate(Color.WHITE)
	_active_unit.play_battle_anim("battle_attack")
	_offense_phase = OffensePhase.SWING
	_offense_timer = 0.0


func _resolve_hammer_hit() -> void:
	var rating_info: Dictionary = _get_offense_rating_info(_pending_hammer_rating)
	var multiplier: float = float(rating_info["mult"])
	var hitstop: float = float(rating_info["hitstop"])
	var shake_scale: float = float(rating_info["shake_scale"])
	var zoom_scale: float = float(rating_info["zoom_scale"])
	var applied_stagger: bool = false

	if _pending_hammer_rating == OffenseRating.EXCELLENT:
		_attack_had_excellent = true
		_excellent_count += 1
		if _active_attack.applies_stagger:
			applied_stagger = true
	elif _pending_hammer_rating == OffenseRating.GREAT and _active_attack.applies_stagger:
		applied_stagger = true
	elif _pending_hammer_rating == OffenseRating.MISS:
		_spawn_floating_text(_active_unit.actor_root.position + combat_config.floating_text_head_offset, "STUMBLE!", Color(0.95, 0.55, 0.45, 1.0), 8, 20.0)

	if shake_scale > 0.0:
		_trigger_camera_shake(
			combat_config.camera_shake_strength * shake_scale * 1.15,
			combat_config.camera_shake_duration,
			combat_config.camera_zoom_punch * zoom_scale * 1.15
		)

	var hit_result: Dictionary = _apply_damage_to_enemy(_active_attack.base_power, multiplier, _active_unit, _active_attack, int(rating_info["rating"]))
	var dmg: int = int(hit_result["damage"])
	var is_lucky: bool = bool(hit_result["is_lucky"])
	if applied_stagger:
		_enemy_staggered = true
		_update_status_ui()
		_spawn_floating_text(_enemy_home + Vector2(0, -72), "ARMOR BREAK!", Color(1.0, 0.65, 0.20, 1.0), 8, 22.0)

	_spawn_hit_callouts(_enemy_home, rating_info, dmg, is_lucky)
	if hitstop > 0.0:
		_hitstop_timer = hitstop

	_active_unit.hammer.visible = false
	_offense_phase = OffensePhase.RETURN
	_offense_timer = 0.0
	_offense_start_pos = _active_unit.actor_root.position


func _finish_player_attack_turn() -> void:
	if _active_unit != null and _active_attack != null and _active_attack.category == AttackData.AttackCategory.REGULAR and _active_attack.sp_gain > 0:
		var bonus_sp: int = 1 if _attack_had_excellent else 0
		var before_sp: int = _active_unit.sp
		_active_unit.sp = mini(_active_unit.max_sp, _active_unit.sp + _active_attack.sp_gain + bonus_sp)
		var gained: int = _active_unit.sp - before_sp
		if gained > 0:
			var sp_lbl: String = _active_unit.data.get_stat_label("sp")
			_spawn_floating_text(_active_unit.home_pos + Vector2(0, -44), "+%d %s" % [gained, sp_lbl], Color(0.45, 0.85, 1.0, 1.0), 8, 22.0)

	if _active_unit != null and _active_unit.empower_next_active:
		_active_unit.empower_next_active = false
		if _active_unit.active_stance_type == CharacterData.DefendStanceType.EMPOWER_NEXT:
			_active_unit.stance_active = false

	_hide_all_unit_overlays()
	_reset_actor_transforms()
	_enter_state(BattleState.RESOLVE_DAMAGE)


func _setup_charge_bar_visuals() -> void:
	_active_unit.charge_bar_root.visible = true
	var bar_w: float = combat_config.charge_bar_width
	var half_w: float = bar_w * 0.5
	var low_end: float = _active_attack.charge_low_duration
	var peak_dur: float = _get_effective_charge_peak_duration()
	var peak_end: float = low_end + peak_dur
	var total: float = maxf(0.1, peak_end + _active_attack.charge_overcharge_grace)
	var peak_start_x: float = (low_end / total) * bar_w
	var peak_w: float = (peak_dur / total) * bar_w
	_active_unit.charge_bar_peak.position = Vector2(-half_w + peak_start_x, -2.0)
	_active_unit.charge_bar_peak.size = Vector2(maxf(3.0, peak_w), 4.0)
	_active_unit.charge_bar_fill.size = Vector2(0.0, 4.0)


func _update_charge_bar_progress(elapsed: float, low_end: float, peak_end: float, total: float) -> void:
	var bar_w: float = combat_config.charge_bar_width
	var frac: float = clampf(elapsed / maxf(0.1, total), 0.0, 1.0)
	_active_unit.charge_bar_fill.size = Vector2(bar_w * frac, 4.0)
	if elapsed < low_end:
		_active_unit.charge_bar_fill.color = Color(0.28, 0.76, 0.96, 1.0)
	elif elapsed < peak_end:
		_active_unit.charge_bar_fill.color = Color(1.0, 0.90, 0.22, 1.0)
	else:
		_active_unit.charge_bar_fill.color = Color(0.96, 0.24, 0.24, 1.0)


# ==============================================================================
# DUO / TRIO RHYTHMIC COMBO EXECUTION (RHYTHM_COMBO — 5-TIER RATINGS)
# ==============================================================================

func _get_rhythm_windows() -> Dictionary:
	return _get_offense_windows(true)


func _get_rhythm_excellent_window() -> float:
	return float(_get_rhythm_windows()["excellent"])


func _get_rhythm_ok_window() -> float:
	return float(_get_rhythm_windows()["ok"])


func _get_rhythm_tempo_scale(beat_dur: float) -> float:
	if _rhythm_base_beat_interval <= 0.05:
		return 1.0
	return maxf(1.0, _rhythm_base_beat_interval / maxf(0.05, beat_dur))


func _start_rhythm_combo() -> void:
	_rhythm_slots.clear()
	_rhythm_intervals.clear()
	_rhythm_return_starts.clear()
	_rhythm_beat_index = 0
	_rhythm_hits_landed = 0
	_rhythm_consecutive_hits = 0
	_rhythm_chain_broken = false

	var initiator_slot: int = _active_unit.index if _active_unit != null else 0
	_rhythm_slots = _resolve_combo_slots(_active_attack, initiator_slot)
	if _rhythm_slots.is_empty():
		_enter_state(BattleState.RESOLVE_DAMAGE)
		return

	var total_beats: int = _rhythm_slots.size()
	var intervals_src: Array[float] = _active_attack.beat_intervals
	var min_beat: float = combat_config.team_blast_min_beat_interval if combat_config != null else 0.22
	var initial_beat: float = maxf(min_beat, _active_attack.approach_duration)
	if not intervals_src.is_empty():
		initial_beat = maxf(min_beat, intervals_src[0])
	_rhythm_base_beat_interval = initial_beat
	_rhythm_current_beat_interval = initial_beat
	for _i: int in range(total_beats):
		_rhythm_intervals.append(initial_beat)

	_rhythm_bond_window_bonus = _get_combo_bond_window_bonus(_rhythm_slots)
	_begin_rhythm_beat(0)


func _begin_rhythm_beat(beat_idx: int) -> void:
	_rhythm_beat_index = beat_idx
	_rhythm_beat_elapsed = 0.0
	_rhythm_grace_timer = 0.0
	_rhythm_press_recorded = false
	_rhythm_press_offset = 999.0
	_rhythm_press_too_early = false
	_offense_phase = OffensePhase.RHYTHM_BEAT

	_hide_all_unit_overlays()
	if beat_idx < 0 or beat_idx >= _rhythm_slots.size():
		_begin_rhythm_return()
		return

	var slot_idx: int = _rhythm_slots[beat_idx]
	var beat_unit: PartyUnit = _party_units[slot_idx]
	_rhythm_beat_start_pos = beat_unit.actor_root.position

	var hero_btn: String = _get_hero_badge(slot_idx)
	var total_beats: int = _rhythm_slots.size()
	var beat_dur: float = _rhythm_intervals[beat_idx]
	var tempo_scale: float = _get_rhythm_tempo_scale(beat_dur)
	var eff_exc: float = _get_rhythm_excellent_window()
	var accent_col: Color = beat_unit.data.trim_color

	beat_unit.play_battle_anim("battle_dodge", tempo_scale)
	beat_unit.target_reticle.visible = true
	beat_unit.target_reticle.modulate = accent_col
	beat_unit.target_reticle.scale = Vector2.ONE
	beat_unit.target_arrow.visible = true
	beat_unit.target_arrow.modulate = Color(1.0, 0.92, 0.34, 1.0)
	beat_unit.target_prompt_panel.visible = true
	beat_unit.target_prompt_label.text = "%s BEAT %d/%d!" % [hero_btn, beat_idx + 1, total_beats]
	beat_unit.target_prompt_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.42, 1.0))
	if beat_unit.target_prompt_style != null:
		beat_unit.target_prompt_style.border_color = accent_col

	# Repurpose the hero's overhead bar as a crisp beat-sync meter
	var bar_w: float = combat_config.charge_bar_width
	var half_w: float = bar_w * 0.5
	var peak_frac: float = clampf(eff_exc / maxf(0.1, beat_dur), 0.12, 0.45)
	var peak_w: float = maxf(4.0, bar_w * peak_frac)
	beat_unit.charge_bar_root.visible = true
	beat_unit.charge_bar_peak.position = Vector2(-half_w + (bar_w - peak_w), -2.0)
	beat_unit.charge_bar_peak.size = Vector2(peak_w, 4.0)
	beat_unit.charge_bar_fill.size = Vector2(0.0, 4.0)
	beat_unit.charge_bar_fill.color = accent_col
	beat_unit.charge_stage_label.text = "PRESS %s!" % hero_btn
	beat_unit.charge_stage_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.56, 1.0))
	if _action_prompt != null:
		_action_prompt.show_cue(_get_hero_input_action(slot_idx), true, false, tempo_scale)

	var bond_ms: int = roundi(_rhythm_bond_window_bonus * 1000.0)
	var bond_suffix: String = "  |  Bond Bonus: +%dms" % bond_ms if bond_ms > 0 else ""
	_banner_label.text = "%s — BEAT %d/%d: %s %s!" % [
		_active_attack.move_name.to_upper(),
		beat_idx + 1,
		total_beats,
		hero_btn,
		beat_unit.data.display_name.to_upper(),
	]
	_info_label.text = "Tap %s right as the bar hits GOLD!%s" % [hero_btn, bond_suffix]


func _handle_rhythm_combo_input(event: InputEvent) -> void:
	if _offense_phase != OffensePhase.RHYTHM_BEAT and _offense_phase != OffensePhase.RHYTHM_GRACE:
		return
	if _rhythm_beat_index < 0 or _rhythm_beat_index >= _rhythm_slots.size():
		return

	var pressed_slot: int = -1
	for i: int in range(_party_units.size()):
		if event.is_action_pressed(_get_hero_input_action(i)):
			pressed_slot = i
			break
	if pressed_slot == -1:
		return

	get_viewport().set_input_as_handled()
	if _rhythm_press_recorded or _rhythm_press_too_early:
		return

	var expected_slot: int = _rhythm_slots[_rhythm_beat_index]
	var beat_unit: PartyUnit = _party_units[expected_slot]
	if pressed_slot != expected_slot:
		_rhythm_press_too_early = true
		var wrong_unit: PartyUnit = _party_units[pressed_slot]
		_spawn_floating_text(wrong_unit.actor_root.position + combat_config.floating_text_head_offset, "WRONG BTN!", Color(0.95, 0.45, 0.45, 1.0), 8, 22.0)
		if _offense_phase == OffensePhase.RHYTHM_GRACE:
			_resolve_rhythm_beat()
		return

	var expected_action: StringName = _get_hero_input_action(expected_slot)
	var eff_ok: float = _get_rhythm_ok_window()
	if _offense_phase == OffensePhase.RHYTHM_BEAT:
		var beat_dur: float = _rhythm_intervals[_rhythm_beat_index]
		var time_to_beat: float = beat_dur - _rhythm_beat_elapsed
		if time_to_beat <= eff_ok:
			_rhythm_press_recorded = true
			_rhythm_press_offset = -time_to_beat
			beat_unit.set_visual_modulate(Color(1.45, 1.40, 0.72, 1.0))
			if _action_prompt != null:
				_action_prompt.trigger_press(expected_action, false)
		else:
			_rhythm_press_too_early = true
			_spawn_floating_text(beat_unit.actor_root.position + combat_config.floating_text_head_offset, "EARLY!", Color(0.88, 0.60, 0.46, 1.0), 8, 22.0)
	elif _offense_phase == OffensePhase.RHYTHM_GRACE:
		_rhythm_press_recorded = true
		_rhythm_press_offset = _rhythm_grace_timer
		if _action_prompt != null:
			_action_prompt.trigger_press(expected_action, false)
		_resolve_rhythm_beat()


func _process_rhythm_combo(delta: float) -> void:
	var base_scale: Vector2 = _get_hero_base_scale()

	if _offense_phase == OffensePhase.RHYTHM_RETURN:
		_offense_timer += delta
		var ret_dur: float = maxf(0.05, combat_config.rhythm_return_duration)
		var u: float = clampf(_offense_timer / ret_dur, 0.0, 1.0)
		var arc_y: float = -24.0 * 4.0 * u * (1.0 - u)
		for unit: PartyUnit in _party_units:
			if unit.has_escaped:
				continue
			var u_base: Vector2 = _get_hero_base_offset(unit)
			if unit.is_downed:
				var ko_y: float = 2.0 if unit.has_animated_sprite() else 8.0
				unit.actor_root.position = unit.home_pos
				unit.set_visual_position(Vector2(u_base.x, u_base.y + ko_y))
				unit.set_visual_rotation(-PI * 0.5)
				unit.set_visual_scale(base_scale)
				_update_unit_shadow(unit, 0.0)
				_apply_stance_tint(unit)
				continue
			var start_pos: Vector2 = _rhythm_return_starts.get(unit.index, unit.home_pos) as Vector2
			unit.actor_root.position = start_pos.lerp(unit.home_pos, u)
			if start_pos.distance_to(unit.home_pos) > 1.0:
				unit.set_visual_position(Vector2(u_base.x, u_base.y + arc_y))
				_update_unit_shadow(unit, absf(arc_y))
			else:
				unit.set_visual_position(u_base)
				_update_unit_shadow(unit, 0.0)
			unit.set_visual_scale(base_scale)
			_apply_stance_tint(unit)
		if _offense_timer >= ret_dur:
			_finish_player_attack_turn()
		return

	if _rhythm_beat_index < 0 or _rhythm_beat_index >= _rhythm_slots.size():
		_begin_rhythm_return()
		return

	var active_slot: int = _rhythm_slots[_rhythm_beat_index]
	var beat_unit: PartyUnit = _party_units[active_slot]
	var beat_base: Vector2 = _get_hero_base_offset(beat_unit)
	var beat_dur: float = _rhythm_intervals[_rhythm_beat_index]
	var r_windows: Dictionary = _get_rhythm_windows()
	var eff_exc: float = float(r_windows["excellent"])
	var eff_ok: float = float(r_windows["ok"])

	# Gently return non-active heroes back toward home positions between beats
	for unit: PartyUnit in _party_units:
		if unit == beat_unit or unit.has_escaped:
			continue
		var u_base: Vector2 = _get_hero_base_offset(unit)
		if unit.is_downed:
			var ko_y: float = 2.0 if unit.has_animated_sprite() else 8.0
			unit.actor_root.position = unit.home_pos
			unit.set_visual_position(Vector2(u_base.x, u_base.y + ko_y))
			unit.set_visual_rotation(-PI * 0.5)
			unit.set_visual_scale(base_scale)
			_update_unit_shadow(unit, 0.0)
			_apply_stance_tint(unit)
			continue
		if unit.actor_root.position.distance_to(unit.home_pos) > 1.0:
			unit.actor_root.position = unit.actor_root.position.lerp(unit.home_pos, clampf(delta * 9.0, 0.0, 1.0))
		unit.set_visual_position(u_base)
		unit.set_visual_scale(base_scale)
		_update_unit_shadow(unit, 0.0)
		_apply_stance_tint(unit)

	if _offense_phase == OffensePhase.RHYTHM_BEAT:
		_rhythm_beat_elapsed += delta
		var u: float = clampf(_rhythm_beat_elapsed / maxf(0.05, beat_dur), 0.0, 1.0)
		var strike_target: Vector2 = _enemy_home + combat_config.rhythm_strike_lunge_offset + Vector2(0.0, float(active_slot - 1) * 10.0)
		var arc_y: float = -24.0 * 4.0 * u * (1.0 - u)
		beat_unit.actor_root.position = _rhythm_beat_start_pos.lerp(strike_target, u)
		beat_unit.set_visual_position(Vector2(beat_base.x, beat_base.y + arc_y))
		_update_unit_shadow(beat_unit, absf(arc_y))

		var remaining: float = maxf(0.0, beat_dur - _rhythm_beat_elapsed)
		var pulse_amt: float = combat_config.rhythm_beat_pulse_scale
		var beat_proximity: float = clampf(1.0 - (remaining / maxf(0.05, eff_ok * 1.4)), 0.0, 1.0)
		var reticle_scale: float = 1.0 + pulse_amt * beat_proximity
		beat_unit.target_reticle.scale = Vector2(reticle_scale, reticle_scale)
		beat_unit.target_arrow.position = combat_config.target_arrow_base_offset + Vector2(0.0, -3.0 * beat_proximity)

		var bar_w: float = combat_config.charge_bar_width
		beat_unit.charge_bar_fill.size = Vector2(bar_w * u, 4.0)
		if remaining <= eff_exc:
			beat_unit.charge_bar_fill.color = Color(1.0, 0.92, 0.24, 1.0)
			beat_unit.target_reticle.modulate = Color(1.0, 0.94, 0.30, 1.0)
			beat_unit.charge_stage_label.text = "NOW! %s" % _get_hero_badge(active_slot)
			beat_unit.set_visual_scale(Vector2(base_scale.x * (1.0 + pulse_amt * 0.45), base_scale.y * (1.0 - pulse_amt * 0.25)))
			if not _rhythm_press_recorded:
				beat_unit.set_visual_modulate(Color(1.38, 1.32, 0.72, 1.0))
		elif remaining <= eff_ok:
			beat_unit.charge_bar_fill.color = Color(0.45, 0.96, 0.58, 1.0)
			beat_unit.target_reticle.modulate = Color(0.50, 0.98, 0.65, 1.0)
			beat_unit.set_visual_scale(base_scale)
			if not _rhythm_press_recorded:
				beat_unit.set_visual_modulate(Color(1.12, 1.22, 1.08, 1.0))
		else:
			beat_unit.charge_bar_fill.color = beat_unit.data.trim_color
			beat_unit.set_visual_scale(base_scale)
			if not _rhythm_press_recorded:
				beat_unit.set_visual_modulate(Color.WHITE)

		if _rhythm_beat_elapsed >= beat_dur:
			if _rhythm_press_recorded or _rhythm_press_too_early:
				_resolve_rhythm_beat()
			else:
				_offense_phase = OffensePhase.RHYTHM_GRACE
				_rhythm_grace_timer = 0.0
				beat_unit.charge_bar_fill.size = Vector2(bar_w, 4.0)
				beat_unit.charge_bar_fill.color = Color(1.0, 0.92, 0.24, 1.0)
				beat_unit.set_visual_scale(Vector2(base_scale.x * 1.12, base_scale.y * 0.88))

	elif _offense_phase == OffensePhase.RHYTHM_GRACE:
		_rhythm_grace_timer += delta
		if _rhythm_grace_timer >= eff_ok:
			_resolve_rhythm_beat()


func _resolve_rhythm_beat() -> void:
	if _rhythm_beat_index < 0 or _rhythm_beat_index >= _rhythm_slots.size():
		_begin_rhythm_return()
		return

	var slot_idx: int = _rhythm_slots[_rhythm_beat_index]
	var beat_unit: PartyUnit = _party_units[slot_idx]
	var beat_dur: float = _rhythm_intervals[_rhythm_beat_index]
	var tempo_scale: float = _get_rhythm_tempo_scale(beat_dur)
	beat_unit.set_visual_scale(_get_hero_base_scale())
	beat_unit.set_visual_modulate(Color.WHITE)
	beat_unit.play_battle_anim("battle_attack", tempo_scale)
	_hide_all_unit_overlays()

	var r_windows: Dictionary = _get_rhythm_windows()
	var abs_offset: float = absf(_rhythm_press_offset) if _rhythm_press_recorded else 999.0
	var raw_rating: OffenseRating = _evaluate_offense_timing(abs_offset, r_windows) if _rhythm_press_recorded else OffenseRating.MISS
	var is_hit: bool = raw_rating != OffenseRating.MISS

	# Team Blast progressive tier climb: nice! -> awesome! -> extreme! -> outstanding!
	var applied_rating: OffenseRating = OffenseRating.MISS
	if is_hit:
		var hits_per_step: int = maxi(1, combat_config.team_blast_hits_per_tier_step if combat_config != null else 1)
		var tier_step: int = floori(float(_rhythm_consecutive_hits) / float(hits_per_step))
		var tier_idx: int = mini(int(OffenseRating.EXCELLENT), int(OffenseRating.OK) + tier_step)
		applied_rating = tier_idx as OffenseRating
		_rhythm_consecutive_hits += 1
		_rhythm_hits_landed += 1
	else:
		_rhythm_consecutive_hits = 0

	var applied_info: Dictionary = _get_offense_rating_info(applied_rating)
	_cumulative_rating_score_sum += float(applied_info["score"])
	_cumulative_rating_hits += 1

	var multiplier: float = float(applied_info["mult"])
	var hitstop: float = float(applied_info["hitstop"])
	var shake_scale: float = float(applied_info["shake_scale"])
	var zoom_scale: float = float(applied_info["zoom_scale"])

	if applied_rating == OffenseRating.EXCELLENT:
		_attack_had_excellent = true
		_excellent_count += 1
	if shake_scale > 0.0:
		_trigger_camera_shake(
			combat_config.camera_shake_strength * shake_scale,
			combat_config.camera_shake_duration,
			combat_config.camera_zoom_punch * zoom_scale
		)

	var hit_result: Dictionary = _apply_damage_to_enemy(_active_attack.base_power, multiplier, beat_unit, _active_attack, int(applied_info["rating"]))
	var dmg: int = int(hit_result["damage"])
	var is_lucky: bool = bool(hit_result["is_lucky"])
	_spawn_hit_callouts(_enemy_home, applied_info, dmg, is_lucky)
	if hitstop > 0.0:
		_hitstop_timer = hitstop

	if _enemy_hp <= 0:
		_begin_rhythm_return()
		return

	if not is_hit:
		_rhythm_chain_broken = true
		_spawn_floating_text(beat_unit.actor_root.position + combat_config.floating_text_torso_offset, "CHAIN BROKEN!", Color(1.0, 0.46, 0.42, 1.0), 9)
		_begin_rhythm_return()
		return

	if _rhythm_beat_index + 1 < _rhythm_slots.size():
		var decay: float = combat_config.team_blast_tempo_decay_per_hit if combat_config != null else 0.84
		var min_beat: float = combat_config.team_blast_min_beat_interval if combat_config != null else 0.22
		_rhythm_current_beat_interval = maxf(min_beat, _rhythm_current_beat_interval * decay)
		_rhythm_intervals[_rhythm_beat_index + 1] = _rhythm_current_beat_interval
		_begin_rhythm_beat(_rhythm_beat_index + 1)
	else:
		if _rhythm_hits_landed == _rhythm_slots.size():
			_spawn_floating_text(_enemy_home + combat_config.floating_text_head_offset + Vector2(0, -18), "COMBO FINISH!", Color(1.0, 0.92, 0.36, 1.0), 11)
		_begin_rhythm_return()


func _begin_rhythm_return() -> void:
	_hide_all_unit_overlays()
	_rhythm_return_starts.clear()
	for unit: PartyUnit in _party_units:
		if unit.has_animated_sprite():
			unit.animated_sprite.speed_scale = 1.0
		_rhythm_return_starts[unit.index] = unit.actor_root.position
	_offense_phase = OffensePhase.RHYTHM_RETURN
	_offense_timer = 0.0


# ==============================================================================
# ENEMY TURN, MULTI-TARGETING, ALLY COVER & 3-GRADE ACTIVE DEFENSE
# ==============================================================================

func _get_defense_windows(is_parry: bool, defender: PartyUnit = null) -> Vector2:
	var unit: PartyUnit = defender if defender != null else _defender_unit
	var diff_scale: float = maxf(0.25, GameState.difficulty_timing_scale)
	var downed_penalty: float = combat_config.downed_partner_evasion_penalty if _has_downed_partner() else 1.0
	var stance_bonus: float = 0.0
	if unit != null and unit.stance_active and unit.active_stance_type == CharacterData.DefendStanceType.REFLEX_BOOST:
		stance_bonus = combat_config.reflex_boost_window_bonus
	var bond_perfect_bonus: float = combat_config.bond_timing_boost_bonus if _has_bond_timing_boost() else 0.0
	var tree_bonus: float = 0.0
	if is_parry:
		if _has_bulwark_tree():
			tree_bonus = combat_config.bulwark_parry_window_bonus
		var parry_perfect: float = (combat_config.parry_perfect_window * diff_scale + stance_bonus + tree_bonus + bond_perfect_bonus) * downed_penalty
		var parry_good: float = maxf(parry_perfect, (combat_config.parry_good_window * diff_scale + stance_bonus + tree_bonus) * downed_penalty)
		return Vector2(parry_perfect, parry_good)
	if _has_agile_tree():
		tree_bonus = combat_config.agile_dodge_window_bonus
	var dodge_perfect: float = (combat_config.dodge_perfect_window * diff_scale + stance_bonus + tree_bonus + bond_perfect_bonus) * downed_penalty
	var dodge_good: float = maxf(dodge_perfect, (combat_config.dodge_good_window * diff_scale + stance_bonus + tree_bonus) * downed_penalty)
	return Vector2(dodge_perfect, dodge_good)


func _get_effective_enemy_tier() -> EnemyMoveData.AttackTier:
	if _is_multi_beat_move:
		return _boss_current_beat_tier
	if _active_enemy_move != null:
		return _active_enemy_move.attack_tier
	return EnemyMoveData.AttackTier.REGULAR


func _get_effective_telegraph_duration() -> float:
	if _is_multi_beat_move:
		return maxf(0.1, _boss_current_beat_delay)
	if _active_enemy_move != null:
		return maxf(0.1, _active_enemy_move.telegraph_duration)
	return 0.65


func _get_effective_telegraph_color() -> Color:
	if _is_multi_beat_move:
		if _boss_current_beat_tier == EnemyMoveData.AttackTier.SPECIAL:
			return combat_config.boss_special_telegraph_color
		return combat_config.boss_regular_telegraph_color
	if _active_enemy_move != null:
		return _active_enemy_move.telegraph_color
	return Color.YELLOW


func _get_effective_enemy_attack_mult() -> float:
	if _active_enemy_move != null:
		var move_pow: float = float(maxi(1, _active_enemy_move.base_power))
		return move_pow * maxf(0.1, _active_enemy_move.attack_multiplier)
	return 10.0


func _pick_enemy_target_and_defender(forced_target: PartyUnit = null) -> void:
	var living: Array[PartyUnit] = _get_living_party_units()
	if living.is_empty():
		_target_unit = null
		_defender_unit = null
		return

	if forced_target != null and forced_target.is_in_battle():
		_target_unit = forced_target
	else:
		_target_unit = living[_rng.randi_range(0, living.size() - 1)]
	_defender_unit = _target_unit
	_defender_anchor_pos = _target_unit.home_pos

	# Check if another living ally has ALLY_COVER ready to intercept for the targeted unit!
	for unit: PartyUnit in living:
		if unit == _target_unit:
			continue
		if unit.stance_active and unit.active_stance_type == CharacterData.DefendStanceType.ALLY_COVER and unit.ally_cover_ready:
			_defender_unit = unit
			_defender_anchor_pos = _target_unit.home_pos + ally_cover_intercept_offset
			_defender_unit.actor_root.position = _defender_anchor_pos
			_spawn_floating_text(_defender_anchor_pos + Vector2(0, -52), "ALLY COVER!", Color(0.55, 0.96, 0.66, 1.0), 9)
			break


func _pick_boss_beat_target() -> PartyUnit:
	var living: Array[PartyUnit] = _get_living_party_units()
	if living.is_empty():
		return null
	var mode: String = _active_enemy_move.target_mode.to_lower() if _active_enemy_move != null else "cycle"
	match mode:
		"single":
			if _boss_locked_single_target == null or not _boss_locked_single_target.is_in_battle():
				_boss_locked_single_target = living[_rng.randi_range(0, living.size() - 1)]
			return _boss_locked_single_target
		"random":
			return living[_rng.randi_range(0, living.size() - 1)]
		_:
			var chosen: PartyUnit = living[_boss_cycle_target_cursor % living.size()]
			_boss_cycle_target_cursor += 1
			return chosen


func _clear_beat_defense_state() -> void:
	_defense_choice = DefenseChoice.NONE
	_defense_grade = DefenseGrade.MISS
	_defense_pose_timer = 0.0
	if _action_prompt != null:
		_action_prompt.hide_prompt()
	var hero_scale: Vector2 = _get_hero_base_scale()
	for unit: PartyUnit in _party_units:
		if unit.has_escaped:
			continue
		var hero_pos: Vector2 = _get_hero_base_offset(unit)
		unit.actor_root.position = unit.home_pos
		if unit.is_downed:
			var ko_y: float = 2.0 if unit.has_animated_sprite() else 8.0
			unit.hammer.visible = false
			unit.set_visual_position(Vector2(hero_pos.x, hero_pos.y + ko_y))
			unit.set_visual_rotation(-PI * 0.5)
			unit.set_visual_scale(hero_scale)
			_update_unit_shadow(unit, 0.0)
			_apply_stance_tint(unit)
		elif unit.lockout_timer <= 0.0:
			unit.hammer.visible = false
			unit.set_visual_position(hero_pos)
			unit.set_visual_rotation(0.0)
			unit.set_visual_scale(hero_scale)
			_update_unit_shadow(unit, 0.0)
			_apply_stance_tint(unit)


func _setup_boss_beat_telegraph(beat_idx: int) -> void:
	_clear_beat_defense_state()
	_boss_beat_index = beat_idx

	var delays: Array[float] = _active_enemy_move.multi_beat_delays
	var tiers: Array[EnemyMoveData.AttackTier] = _active_enemy_move.multi_beat_tiers
	if not delays.is_empty():
		_boss_current_beat_delay = maxf(0.1, delays[mini(beat_idx, delays.size() - 1)])
	else:
		_boss_current_beat_delay = maxf(0.1, _active_enemy_move.telegraph_duration)

	if not tiers.is_empty():
		var raw_tier: EnemyMoveData.AttackTier = tiers[mini(beat_idx, tiers.size() - 1)]
		_boss_current_beat_tier = EnemyMoveData.AttackTier.SPECIAL if raw_tier == EnemyMoveData.AttackTier.SPECIAL else EnemyMoveData.AttackTier.REGULAR
	else:
		_boss_current_beat_tier = EnemyMoveData.AttackTier.REGULAR

	var chosen_target: PartyUnit = _pick_boss_beat_target()
	_pick_enemy_target_and_defender(chosen_target)
	if _defender_unit == null:
		_enter_state(BattleState.DEFEAT)
		return

	_defense_state = DefenseState.LOCKOUT if _defender_unit.lockout_timer > 0.0 else DefenseState.NONE

	var tell_color: Color = _get_effective_telegraph_color()
	var is_special_beat: bool = _boss_current_beat_tier == EnemyMoveData.AttackTier.SPECIAL
	var hero_btn: String = _get_hero_badge(_defender_unit.index)

	_show_defender_target_tell()
	_telegraph_panel.visible = true
	_telegraph_label.text = "BEAT %d/%d %s" % [beat_idx + 1, _boss_beat_count, "SPECIAL!" if is_special_beat else "ATTACK!"]
	_telegraph_label.add_theme_color_override("font_color", tell_color)

	if _defender_unit != _target_unit:
		_banner_label.text = "%s (Beat %d/%d): %s %s intercepts for %s!" % [
			_active_enemy_move.move_name,
			beat_idx + 1,
			_boss_beat_count,
			hero_btn,
			_defender_unit.data.display_name,
			_target_unit.data.display_name,
		]
	else:
		_banner_label.text = "%s (Beat %d/%d) targets %s %s!" % [
			_active_enemy_move.move_name,
			beat_idx + 1,
			_boss_beat_count,
			hero_btn,
			_defender_unit.data.display_name,
		]

	if is_special_beat:
		_info_label.text = "BEAT %d/%d SPECIAL on %s!  Tap %s Timed Guard   |   Hold %s + %s Parry" % [
			beat_idx + 1,
			_boss_beat_count,
			_defender_unit.data.display_name,
			hero_btn,
			_get_parry_badge(),
			hero_btn,
		]
	else:
		_info_label.text = "BEAT %d/%d ATTACK on %s!  Tap %s Dodge   |   Hold %s + %s Parry" % [
			beat_idx + 1,
			_boss_beat_count,
			_defender_unit.data.display_name,
			hero_btn,
			_get_parry_badge(),
			hero_btn,
		]


func _show_defender_target_tell() -> void:
	if _defender_unit == null or _active_enemy_move == null:
		return
	if combat_config != null and not combat_config.show_debug_target_tell:
		_hide_defender_target_tell()
		return
	var is_special: bool = _get_effective_enemy_tier() != EnemyMoveData.AttackTier.REGULAR
	var tell_color: Color = _get_effective_telegraph_color()
	var hero_btn: String = _get_hero_badge(_defender_unit.index)

	_defender_unit.target_reticle.visible = true
	_defender_unit.target_reticle.modulate = tell_color
	_defender_unit.target_reticle.scale = Vector2.ONE
	_defender_unit.target_arrow.visible = true
	_defender_unit.target_arrow.modulate = tell_color
	_defender_unit.target_prompt_panel.visible = true
	if _is_multi_beat_move:
		_defender_unit.target_prompt_label.text = "%s %d/%d %s" % [hero_btn, _boss_beat_index + 1, _boss_beat_count, "GUARD!" if is_special else "DODGE!"]
	else:
		_defender_unit.target_prompt_label.text = "%s %s" % [hero_btn, "GUARD!" if is_special else "DODGE!"]
	_defender_unit.target_prompt_label.add_theme_color_override("font_color", tell_color)
	if _defender_unit.target_prompt_style != null:
		_defender_unit.target_prompt_style.border_color = tell_color
	if _action_prompt != null:
		_action_prompt.show_cue(_get_hero_input_action(_defender_unit.index), true, true)


func _hide_defender_target_tell(hide_prompts: bool = true) -> void:
	if _telegraph_line != null:
		_telegraph_line.visible = false
	for unit: PartyUnit in _party_units:
		unit.target_reticle.visible = false
		unit.target_arrow.visible = false
		unit.target_prompt_panel.visible = false
	if hide_prompts and _action_prompt != null:
		_action_prompt.hide_prompt()


func _start_enemy_telegraph() -> void:
	if _active_enemy_move == null:
		_enter_state(BattleState.RESOLVE_DAMAGE)
		return

	if _boss_continuing_beat:
		_boss_continuing_beat = false
		_setup_boss_beat_telegraph(_boss_beat_index)
		return

	if _active_enemy_move.attack_tier == EnemyMoveData.AttackTier.BOSS_DUO_TRIO:
		_is_multi_beat_move = true
		_boss_beat_index = 0
		_boss_beat_count = maxi(1, maxi(_active_enemy_move.multi_beat_delays.size(), _active_enemy_move.multi_beat_tiers.size()))
		_boss_cycle_target_cursor = 0
		_boss_locked_single_target = null
		_enemy_hits_remaining = 1
		_clear_defense_state()
		_setup_boss_beat_telegraph(0)
		return

	_is_multi_beat_move = false
	_boss_beat_index = 0
	_boss_beat_count = 1
	_clear_defense_state()
	_pick_enemy_target_and_defender()
	if _defender_unit == null:
		_enter_state(BattleState.DEFEAT)
		return

	_enemy_hits_remaining = maxi(1, _active_enemy_move.hit_count)
	_show_defender_target_tell()
	_telegraph_panel.visible = true
	_telegraph_label.text = _active_enemy_move.telegraph_label
	_telegraph_label.add_theme_color_override("font_color", _get_effective_telegraph_color())

	var hero_btn: String = _get_hero_badge(_defender_unit.index)
	if _defender_unit != _target_unit:
		_banner_label.text = "%s %s intercepts %s's %s for %s!" % [
			hero_btn,
			_defender_unit.data.display_name,
			_enemy_name,
			_active_enemy_move.move_name,
			_target_unit.data.display_name,
		]
	else:
		_banner_label.text = "%s targets %s %s with %s!" % [
			_enemy_name,
			hero_btn,
			_defender_unit.data.display_name,
			_active_enemy_move.move_name,
		]

	if _get_effective_enemy_tier() == EnemyMoveData.AttackTier.SPECIAL:
		_info_label.text = "SPECIAL on %s!  Tap %s Timed Guard   |   Hold %s + %s Parry (+Counter!)" % [
			_defender_unit.data.display_name,
			hero_btn,
			_get_parry_badge(),
			hero_btn,
		]
	else:
		_info_label.text = "ATTACK on %s!  Tap %s Dodge   |   Hold %s + %s Parry (+Counter!)" % [
			_defender_unit.data.display_name,
			hero_btn,
			_get_parry_badge(),
			hero_btn,
		]


func _process_enemy_telegraph(delta: float) -> void:
	_state_timer += delta
	var dur: float = _get_effective_telegraph_duration()
	var u: float = clampf(_state_timer / dur, 0.0, 1.0)
	var tell_color: Color = _get_effective_telegraph_color()
	var eff_tier: EnemyMoveData.AttackTier = _get_effective_enemy_tier()

	var flash_pulse: float = 0.5 + 0.5 * sin(_state_timer * 26.0)
	_enemy_sprite.modulate = Color.WHITE.lerp(tell_color * 1.45, flash_pulse)

	var aim_vec: Vector2 = _defender_anchor_pos - _enemy_home
	var aim_dir: Vector2 = aim_vec.normalized() if aim_vec.length_squared() > 0.001 else Vector2.LEFT
	var pullback_dist: float = combat_config.enemy_telegraph_pullback_distance
	var aim_tilt: float = clampf(-aim_dir.y * 2.2, -1.0, 1.0) * combat_config.enemy_telegraph_aim_tilt_radians

	var show_debug_tell: bool = combat_config == null or combat_config.show_debug_target_tell
	if _defender_unit != null and show_debug_tell:
		_defender_unit.target_arrow.position = combat_config.target_arrow_base_offset + Vector2(0.0, sin(_state_timer * 18.0) * 3.0)
		var reticle_scale: float = 1.0 + 0.08 * sin(_state_timer * 22.0)
		_defender_unit.target_reticle.scale = Vector2(reticle_scale, reticle_scale)
		_defender_unit.target_reticle.modulate = Color.WHITE.lerp(tell_color, 0.45 + 0.55 * flash_pulse)
		if _action_prompt != null and _defense_state == DefenseState.NONE:
			_action_prompt.set_parry_held(Input.is_action_pressed("combat_parry_mod"))

	var enemy_base_scale: Vector2 = _get_enemy_base_scale()
	if eff_tier == EnemyMoveData.AttackTier.REGULAR:
		_enemy_sprite.scale = Vector2(lerpf(enemy_base_scale.x, enemy_base_scale.x * 1.15, u), lerpf(enemy_base_scale.y, enemy_base_scale.y * 0.825, u))
		_enemy_sprite.rotation = lerpf(0.0, aim_tilt, u)
		_enemy_actor.position = _enemy_home - aim_dir * lerpf(0.0, pullback_dist * 0.85, u)
	else:
		_enemy_sprite.scale = Vector2(lerpf(enemy_base_scale.x, enemy_base_scale.x * 1.20, u), lerpf(enemy_base_scale.y, enemy_base_scale.y * 1.175, u))
		_enemy_sprite.rotation = lerpf(0.0, aim_tilt * 1.15, u)
		var jitter_perp: Vector2 = Vector2(-aim_dir.y, aim_dir.x) * (sin(_state_timer * 42.0) * 1.5)
		_enemy_actor.position = _enemy_home - aim_dir * lerpf(0.0, pullback_dist * 1.25, u) + jitter_perp

	if _telegraph_line != null:
		if show_debug_tell and _defender_unit != null:
			_telegraph_line.visible = true
			_telegraph_line.width = combat_config.enemy_telegraph_line_width
			_telegraph_line.points = PackedVector2Array([
				_enemy_actor.position + Vector2(-10.0, -16.0),
				_defender_anchor_pos + Vector2(10.0, -16.0),
			])
			var line_col: Color = tell_color
			line_col.a = 0.25 + 0.45 * flash_pulse
			_telegraph_line.default_color = line_col
		else:
			_telegraph_line.visible = false

	if _state_timer >= dur:
		_enter_state(BattleState.ENEMY_ATTACK_EXEC)


func _start_enemy_lunge() -> void:
	_lunge_elapsed = 0.0
	_lunge_resolved = false
	_in_late_grace = false
	_late_grace_timer = 0.0
	_enemy_returning = false
	_enemy_return_timer = 0.0
	_enemy_sprite.modulate = Color.WHITE
	_enemy_sprite.scale = _get_enemy_base_scale()
	if _telegraph_line != null:
		_telegraph_line.visible = false
	_show_defender_target_tell()


func _get_time_until_enemy_impact() -> float:
	if _active_enemy_move == null:
		return 999.0
	if _state == BattleState.ENEMY_TELEGRAPH:
		var tele_left: float = maxf(0.0, _get_effective_telegraph_duration() - _state_timer)
		return tele_left + _active_enemy_move.lunge_duration
	if _state == BattleState.ENEMY_ATTACK_EXEC:
		if _in_late_grace:
			return -_late_grace_timer
		return _active_enemy_move.lunge_duration - _lunge_elapsed
	return 999.0


func _handle_defense_input(event: InputEvent) -> void:
	if _active_enemy_move == null or _defender_unit == null or _enemy_returning or _lunge_resolved:
		return

	var pressed_slot: int = -1
	for i: int in range(_party_units.size()):
		if event.is_action_pressed(_get_hero_input_action(i)):
			pressed_slot = i
			break
	if pressed_slot == -1:
		return

	get_viewport().set_input_as_handled()
	var unit: PartyUnit = _party_units[pressed_slot]
	if unit == null or not unit.is_in_battle():
		return
	if unit.lockout_timer > 0.0:
		return

	var is_parry: bool = Input.is_action_pressed("combat_parry_mod")
	if unit != _defender_unit:
		_trigger_unit_whiff_lockout(unit, is_parry, "WHIFF!")
		return

	if _defense_state != DefenseState.NONE:
		return

	var windows: Vector2 = _get_defense_windows(is_parry, _defender_unit)
	var perfect_w: float = windows.x
	var good_w: float = windows.y

	var t_to_impact: float = _get_time_until_enemy_impact()
	var abs_dt: float = absf(t_to_impact)

	if t_to_impact > good_w:
		_defense_state = DefenseState.LOCKOUT
		_defense_choice = DefenseChoice.NONE
		_defense_grade = DefenseGrade.MISS
		_trigger_unit_whiff_lockout(_defender_unit, is_parry, "TOO EARLY!")
		return

	if _in_late_grace and abs_dt > good_w:
		_defense_choice = DefenseChoice.PARRY if is_parry else DefenseChoice.DODGE_OR_GUARD
		_defense_grade = DefenseGrade.MISS
		_resolve_enemy_impact()
		return

	_defense_choice = DefenseChoice.PARRY if is_parry else DefenseChoice.DODGE_OR_GUARD
	_defense_grade = DefenseGrade.PERFECT if abs_dt <= perfect_w else DefenseGrade.GOOD
	_defense_state = DefenseState.ACTIVE_POSE
	_defense_pose_timer = 0.0
	_apply_defense_pose_visual()

	if _in_late_grace:
		_resolve_enemy_impact()


func _apply_defense_pose_visual() -> void:
	if _defender_unit == null:
		return
	var base_scale: Vector2 = _get_hero_base_scale()
	if _action_prompt != null:
		_action_prompt.trigger_press(
			_get_hero_input_action(_defender_unit.index),
			true,
			_defense_choice == DefenseChoice.PARRY
		)
	if _defense_choice == DefenseChoice.PARRY:
		if not _defender_unit.has_animated_sprite():
			_defender_unit.hammer.visible = true
			_defender_unit.hammer.rotation = -0.85
		_defender_unit.play_battle_anim("select_hold")
		_defender_unit.set_visual_modulate(Color(1.15, 1.25, 1.55, 1.0))
	elif _active_enemy_move != null and _get_effective_enemy_tier() == EnemyMoveData.AttackTier.SPECIAL:
		_defender_unit.play_battle_anim("select_hold")
		_defender_unit.set_visual_scale(Vector2(base_scale.x * 1.075, base_scale.y * 0.90))
		_defender_unit.set_visual_modulate(Color(0.70, 0.95, 1.35, 1.0))
	else:
		_defender_unit.play_battle_anim("battle_dodge")
		_defender_unit.set_visual_scale(Vector2(base_scale.x * 0.925, base_scale.y * 1.10))
		_defender_unit.set_visual_modulate(Color(0.85, 1.25, 1.15, 1.0))


func _trigger_unit_whiff_lockout(unit: PartyUnit, is_parry: bool, popup_text: String = "TOO EARLY!") -> void:
	if unit == null:
		return
	if unit == _defender_unit and _action_prompt != null:
		_action_prompt.hide_prompt()
	unit.lockout_is_parry = is_parry
	unit.lockout_elapsed = 0.0
	unit.lockout_timer = combat_config.parry_whiff_lockout if is_parry else combat_config.dodge_whiff_lockout

	unit.lockout_label.text = "TIRED"
	unit.lockout_label.visible = true
	if is_parry:
		if not unit.has_animated_sprite():
			unit.hammer.visible = true
			unit.hammer.rotation = -0.85
		unit.play_battle_anim("battle_attack")
	else:
		unit.hammer.visible = false
		unit.play_battle_anim("battle_dodge")
	_apply_unit_lockout_fatigue_visual(unit, true)
	_spawn_floating_text(unit.actor_root.position + combat_config.floating_text_head_offset, popup_text, Color(0.95, 0.62, 0.42, 1.0), 8, 22.0)


func _apply_unit_lockout_fatigue_visual(unit: PartyUnit, in_whiff_motion: bool = false) -> void:
	if unit == null:
		return
	var base_pos: Vector2 = _get_hero_base_offset(unit)
	var base_scale: Vector2 = _get_hero_base_scale()
	if unit.flash_timer <= 0.0:
		unit.set_visual_modulate(Color(0.50, 0.50, 0.58, 1.0))
	if not in_whiff_motion:
		unit.set_visual_scale(Vector2(base_scale.x * 1.08, base_scale.y * 0.86))
		unit.set_visual_position(Vector2(base_pos.x + 2.0, base_pos.y + 3.0))


func _end_unit_lockout_recovery(unit: PartyUnit) -> void:
	if unit == null:
		return
	unit.lockout_timer = 0.0
	unit.lockout_elapsed = 0.0
	unit.lockout_is_parry = false
	unit.lockout_label.visible = false
	unit.hammer.visible = false
	unit.set_visual_position(_get_hero_base_offset(unit))
	unit.set_visual_scale(_get_hero_base_scale())
	unit.play_battle_anim("battle_idle")
	_update_unit_shadow(unit, 0.0)
	if unit.flash_timer <= 0.0:
		_apply_stance_tint(unit)
	if unit == _defender_unit and _defense_state == DefenseState.LOCKOUT:
		_defense_state = DefenseState.NONE


func _process_defense_timers(delta: float) -> void:
	var base_scale: Vector2 = _get_hero_base_scale()
	if _defender_unit != null and _defense_state == DefenseState.ACTIVE_POSE:
		_defense_pose_timer += delta
		if (
			_defense_choice == DefenseChoice.DODGE_OR_GUARD
			and _active_enemy_move != null
			and _get_effective_enemy_tier() == EnemyMoveData.AttackTier.REGULAR
		):
			var def_base_pos: Vector2 = _get_hero_base_offset(_defender_unit)
			var hop_u: float = clampf(_defense_pose_timer / maxf(0.05, combat_config.dodge_hop_duration), 0.0, 1.0)
			var jump_h: float = combat_config.dodge_hop_height * 4.0 * hop_u * (1.0 - hop_u)
			_defender_unit.set_visual_position(Vector2(def_base_pos.x, def_base_pos.y - jump_h))
			_update_unit_shadow(_defender_unit, jump_h)

	var whiff_dur: float = maxf(0.02, combat_config.whiff_motion_duration)
	for unit: PartyUnit in _party_units:
		if unit == null or unit.lockout_timer <= 0.0:
			continue
		var unit_base_pos: Vector2 = _get_hero_base_offset(unit)
		unit.lockout_elapsed += delta
		unit.lockout_timer = maxf(0.0, unit.lockout_timer - delta)
		if unit.lockout_timer <= 0.0:
			_end_unit_lockout_recovery(unit)
		elif unit.lockout_elapsed < whiff_dur:
			var whiff_u: float = clampf(unit.lockout_elapsed / whiff_dur, 0.0, 1.0)
			if unit.lockout_is_parry:
				if not unit.has_animated_sprite():
					unit.hammer.visible = true
					unit.hammer.rotation = lerpf(-0.85, 0.95, whiff_u)
				unit.set_visual_position(Vector2(unit_base_pos.x + lerpf(0.0, 4.0, whiff_u), unit_base_pos.y + 1.0))
				unit.set_visual_scale(Vector2(base_scale.x * 1.03, base_scale.y * 0.94))
			elif _active_enemy_move != null and _get_effective_enemy_tier() == EnemyMoveData.AttackTier.REGULAR:
				var hop_h: float = (combat_config.dodge_hop_height * 0.42) * 4.0 * whiff_u * (1.0 - whiff_u)
				unit.set_visual_position(Vector2(unit_base_pos.x, unit_base_pos.y - hop_h))
				unit.set_visual_scale(Vector2(base_scale.x * lerpf(0.94, 1.06, whiff_u), base_scale.y * lerpf(1.06, 0.91, whiff_u)))
				_update_unit_shadow(unit, hop_h)
			else:
				unit.set_visual_position(Vector2(unit_base_pos.x, unit_base_pos.y + 2.0))
				unit.set_visual_scale(Vector2(base_scale.x * 1.06, base_scale.y * 0.92))
			_apply_unit_lockout_fatigue_visual(unit, true)
		else:
			unit.hammer.visible = false
			_update_unit_shadow(unit, 0.0)
			_apply_unit_lockout_fatigue_visual(unit, false)


func _process_enemy_attack(delta: float) -> void:
	var enemy_base_pos: Vector2 = _get_enemy_base_offset()
	var enemy_base_scale: Vector2 = _get_enemy_base_scale()
	if _enemy_returning:
		_enemy_return_timer += delta
		var has_next_boss_beat: bool = _is_multi_beat_move and (_boss_beat_index + 1 < _boss_beat_count) and _enemy_hp > 0 and not _get_living_party_units().is_empty()
		var return_dur: float = combat_config.boss_beat_return_duration if has_next_boss_beat else combat_config.enemy_return_duration
		var return_u: float = clampf(_enemy_return_timer / maxf(0.05, return_dur), 0.0, 1.0)
		_enemy_actor.position = _enemy_return_start.lerp(_enemy_home, return_u)
		_enemy_sprite.position = enemy_base_pos
		_enemy_sprite.rotation = 0.0
		if _enemy_return_timer >= return_dur:
			_enemy_actor.position = _enemy_home
			if _action_prompt != null:
				_action_prompt.hide_prompt()
			if _is_multi_beat_move:
				if has_next_boss_beat:
					_boss_beat_index += 1
					_boss_continuing_beat = true
					_enter_state(BattleState.ENEMY_TELEGRAPH)
				else:
					_is_multi_beat_move = false
					_enter_state(BattleState.RESOLVE_DAMAGE)
				return
			_enemy_hits_remaining -= 1
			if _enemy_hits_remaining > 0 and _enemy_hp > 0 and _defender_unit != null and _defender_unit.is_in_battle():
				_clear_defense_state()
				_start_enemy_lunge()
			else:
				_enter_state(BattleState.RESOLVE_DAMAGE)
		return

	if _in_late_grace:
		_late_grace_timer += delta
		var dodge_w: Vector2 = _get_defense_windows(false, _defender_unit)
		var parry_w: Vector2 = _get_defense_windows(true, _defender_unit)
		var max_late_window: float = maxf(dodge_w.y, parry_w.y)
		if _late_grace_timer >= max_late_window:
			_in_late_grace = false
			_resolve_enemy_impact()
		return

	var show_debug_tell: bool = combat_config == null or combat_config.show_debug_target_tell
	if show_debug_tell and _defender_unit != null and _action_prompt != null and _defense_state == DefenseState.NONE:
		_action_prompt.set_parry_held(Input.is_action_pressed("combat_parry_mod"))

	_lunge_elapsed += delta
	var dur: float = maxf(0.08, _active_enemy_move.lunge_duration)
	var lunge_u: float = clampf(_lunge_elapsed / dur, 0.0, 1.0)

	var eff_tier: EnemyMoveData.AttackTier = _get_effective_enemy_tier()
	var tell_color: Color = _get_effective_telegraph_color()
	var impact_pos: Vector2 = _defender_anchor_pos + combat_config.enemy_lunge_special_offset
	if eff_tier == EnemyMoveData.AttackTier.REGULAR:
		impact_pos = _defender_anchor_pos + combat_config.enemy_lunge_regular_offset
		_enemy_sprite.scale = Vector2(enemy_base_scale.x * 1.125, enemy_base_scale.y * 0.86)
	else:
		_enemy_sprite.scale = Vector2(enemy_base_scale.x * 1.175, enemy_base_scale.y * 1.075)
		_enemy_sprite.modulate = Color.WHITE.lerp(tell_color * 1.2, 0.45)

	_enemy_actor.position = _enemy_home.lerp(impact_pos, lunge_u)

	if _lunge_elapsed >= dur and not _lunge_resolved:
		if _defense_state == DefenseState.NONE and _defender_unit.lockout_timer <= 0.0:
			_in_late_grace = true
			_late_grace_timer = 0.0
		else:
			_resolve_enemy_impact()


func _resolve_enemy_impact() -> void:
	if _lunge_resolved or _defender_unit == null:
		return
	_lunge_resolved = true
	_in_late_grace = false
	_telegraph_panel.visible = false
	_hide_defender_target_tell(false)
	if _defense_grade == DefenseGrade.MISS and _action_prompt != null:
		_action_prompt.hide_prompt()

	var attack_mult: float = _get_effective_enemy_attack_mult() * maxf(0.1, GameState.difficulty_damage_scale)
	var enemy_pow: float = float(maxi(1, _enemy_pow))
	var hero_def: float = maxf(1.0, float(_get_unit_stat(_defender_unit, "def")))
	var reduction: float = 0.0
	var counter_mult: float = 0.0
	var label_text: String = "MISS"
	var label_color: Color = Color(0.95, 0.40, 0.38, 1.0)
	var hitstop: float = 0.0
	var shake_strength: float = combat_config.camera_shake_strength * 0.85
	var zoom_amount: float = 0.0

	var is_special: bool = _get_effective_enemy_tier() != EnemyMoveData.AttackTier.REGULAR
	var is_perfect_regular_dodge: bool = false

	if _defense_grade != DefenseGrade.MISS:
		if _defense_choice == DefenseChoice.DODGE_OR_GUARD:
			if not is_special:
				if _defense_grade == DefenseGrade.PERFECT:
					reduction = combat_config.regular_dodge_perfect_reduction
					is_perfect_regular_dodge = reduction >= 1.0
					label_text = "PERFECT DODGE!"
					label_color = Color(0.42, 1.0, 0.72, 1.0)
					hitstop = combat_config.hitstop_excellent
					shake_strength = combat_config.camera_shake_strength * 0.6
					zoom_amount = combat_config.camera_zoom_punch * 0.7
				else:
					reduction = combat_config.regular_dodge_good_reduction
					label_text = "DODGE!"
					label_color = Color(0.55, 0.92, 0.72, 1.0)
					hitstop = combat_config.hitstop_good
					shake_strength = combat_config.camera_shake_strength * 0.4
			else:
				if _defense_grade == DefenseGrade.PERFECT:
					reduction = combat_config.special_guard_perfect_reduction
					label_text = "PERFECT GUARD!"
					label_color = Color(0.45, 0.86, 1.0, 1.0)
					hitstop = combat_config.hitstop_excellent
					shake_strength = combat_config.camera_shake_strength * 0.65
					zoom_amount = combat_config.camera_zoom_punch * 0.55
				else:
					reduction = combat_config.special_guard_good_reduction
					label_text = "GUARD!"
					label_color = Color(0.62, 0.84, 0.98, 1.0)
					hitstop = combat_config.hitstop_good
					shake_strength = combat_config.camera_shake_strength * 0.5
		elif _defense_choice == DefenseChoice.PARRY:
			if not _defender_unit.has_animated_sprite():
				_defender_unit.hammer.visible = true
				_defender_unit.hammer.rotation = 0.95
			_defender_unit.play_battle_anim("battle_attack")
			if not is_special:
				if _defense_grade == DefenseGrade.PERFECT:
					reduction = combat_config.regular_parry_perfect_reduction
					counter_mult = combat_config.regular_parry_perfect_counter_mult
					label_text = "PERFECT PARRY!"
					label_color = Color(1.0, 0.90, 0.24, 1.0)
					hitstop = combat_config.hitstop_excellent
					shake_strength = combat_config.camera_shake_strength * 1.3
					zoom_amount = combat_config.camera_zoom_punch * 1.25
				else:
					reduction = combat_config.regular_parry_good_reduction
					counter_mult = combat_config.regular_parry_good_counter_mult
					label_text = "PARRY!"
					label_color = Color(1.0, 0.78, 0.36, 1.0)
					hitstop = combat_config.hitstop_good
					shake_strength = combat_config.camera_shake_strength * 0.8
					zoom_amount = combat_config.camera_zoom_punch * 0.55
			else:
				if _defense_grade == DefenseGrade.PERFECT:
					reduction = combat_config.special_parry_perfect_reduction
					counter_mult = combat_config.special_parry_perfect_counter_mult
					label_text = "PERFECT PARRY!"
					label_color = Color(1.0, 0.90, 0.24, 1.0)
					hitstop = combat_config.hitstop_excellent
					shake_strength = combat_config.camera_shake_strength * 1.5
					zoom_amount = combat_config.camera_zoom_punch * 1.4
				else:
					reduction = combat_config.special_parry_good_reduction
					counter_mult = combat_config.special_parry_good_counter_mult
					label_text = "PARRY!"
					label_color = Color(1.0, 0.78, 0.36, 1.0)
					hitstop = combat_config.hitstop_good
					shake_strength = combat_config.camera_shake_strength * 0.95
					zoom_amount = combat_config.camera_zoom_punch * 0.7

	# Apply stance bonus damage reduction if SP_BATTERY or ALLY_COVER is active on defender
	var remaining_ratio: float = clampf(1.0 - reduction, 0.0, 1.0)
	if remaining_ratio > 0.0 and _defender_unit.stance_active:
		if _defender_unit.active_stance_type == CharacterData.DefendStanceType.SP_BATTERY:
			remaining_ratio *= combat_config.sp_battery_damage_scale
		elif _defender_unit.active_stance_type == CharacterData.DefendStanceType.ALLY_COVER:
			remaining_ratio *= combat_config.ally_cover_damage_scale

	# Enemy Offense (DEF Mitigation): Perfect Regular Dodge deals 0; otherwise ratio formula with min_damage_floor
	var final_player_dmg: int = 0
	if not is_perfect_regular_dodge and remaining_ratio > 0.0:
		var mitigated_dmg: float = ((enemy_pow * attack_mult) / hero_def) * remaining_ratio
		final_player_dmg = maxi(combat_config.min_damage_floor, roundi(mitigated_dmg))

	var def_pos: Vector2 = _defender_unit.actor_root.position
	var defender_pow: float = float(_get_unit_stat(_defender_unit, "pow"))
	var defender_luck: int = _get_unit_stat(_defender_unit, "luck")
	var watch_out_triggered: bool = false
	if final_player_dmg > 0:
		var would_ko: bool = _defender_unit.hp - final_player_dmg <= 0
		if would_ko and _has_bond_watch_out() and _bond_watch_out_uses_left > 0:
			watch_out_triggered = true
			_bond_watch_out_uses_left -= 1
			var survive_hp: int = mini(_defender_unit.max_hp, maxi(1, combat_config.bond_watch_out_survive_hp))
			_defender_unit.hp = survive_hp
			_defender_unit.flash_timer = 0.16
			_defender_unit.play_battle_anim("battle_attack")
			_spawn_floating_text(def_pos + Vector2(-18, -32), "-%d" % final_player_dmg, Color(1.0, 0.38, 0.38, 1.0), 10)
			_spawn_floating_text(def_pos + Vector2(0, -72), "WATCH OUT!", Color(1.0, 0.92, 0.32, 1.0), 12)
			_spawn_floating_text(def_pos + Vector2(0, -40), "SURVIVED (%d %s)!" % [survive_hp, _defender_unit.data.get_stat_label("hp")], Color(0.45, 1.0, 0.80, 1.0), 9)
			_banner_label.text = "WATCH OUT! Bond saves %s at %d %s and fires a counterattack!" % [_defender_unit.data.display_name, survive_hp, _defender_unit.data.get_stat_label("hp")]
			var watch_out_dmg: int = maxi(combat_config.min_damage_floor, roundi(defender_pow * combat_config.bond_watch_out_counter_mult))
			_enemy_hp = maxi(0, _enemy_hp - watch_out_dmg)
			_enemy_flash_timer = 0.18
			_counter_count += 1
			_spawn_floating_text(_enemy_actor.position + Vector2(0, -56), "BOND COUNTER -%d" % watch_out_dmg, Color(1.0, 0.88, 0.30, 1.0), 10)
			hitstop = maxf(hitstop, combat_config.hitstop_excellent)
			shake_strength = maxf(shake_strength, combat_config.camera_shake_strength * 1.25)
			zoom_amount = maxf(zoom_amount, combat_config.camera_zoom_punch * 1.15)
			_enemy_hits_remaining = 1
			if _is_multi_beat_move:
				_boss_beat_index = _boss_beat_count
		else:
			_defender_unit.hp = maxi(0, _defender_unit.hp - final_player_dmg)
			_defender_unit.flash_timer = 0.16
			_spawn_floating_text(def_pos + Vector2(-18, -32), "-%d" % final_player_dmg, Color(1.0, 0.38, 0.38, 1.0), 10)
			if _defender_unit.hp <= 0:
				_on_unit_downed(_defender_unit)
			elif counter_mult <= 0.0:
				_defender_unit.play_battle_anim("battle_hit")
	else:
		_spawn_floating_text(def_pos + Vector2(-16, -32), "0", Color(0.55, 1.0, 0.78, 1.0), 9)

	if not watch_out_triggered or _defense_grade != DefenseGrade.MISS:
		_spawn_floating_text(def_pos + Vector2(0, -56), label_text, label_color, 11)

	# Execute Parry Counter damage back to enemy — scales off defending hero's POW (not DEF)
	if counter_mult > 0.0 and _defender_unit.is_alive():
		var bulwark_mult: float = 1.0 + (combat_config.bulwark_counter_damage_bonus if _has_bulwark_tree() else 0.0)
		var parry_tier: int = int(OffenseRating.EXCELLENT) if _defense_grade == DefenseGrade.PERFECT else int(OffenseRating.GOOD)
		var min_lucky_tier: int = combat_config.lucky_min_rating_tier if combat_config != null else 2
		var counter_lucky: bool = parry_tier >= min_lucky_tier and _roll_lucky_crit(defender_luck, _enemy_luck)
		var counter_crit_mult: float = combat_config.lucky_crit_multiplier if counter_lucky else 1.0
		var counter_dmg: int = maxi(
			combat_config.min_damage_floor,
			roundi(defender_pow * counter_mult * bulwark_mult * counter_crit_mult)
		)
		_enemy_hp = maxi(0, _enemy_hp - counter_dmg)
		_enemy_flash_timer = 0.18
		_counter_count += 1
		if counter_lucky:
			_lucky_count += 1
			_spawn_floating_text(_enemy_actor.position + Vector2(0, -56), "LUCKY!", Color(1.0, 0.96, 0.35, 1.0), 11, 34.0)
		var counter_label: String = "-%d" % counter_dmg
		_spawn_floating_text(_enemy_actor.position + Vector2(0, -40), counter_label, Color(1.0, 0.90, 0.28, 1.0) if counter_lucky else Color(1.0, 0.85, 0.30, 1.0), 10)
		if _defense_grade == DefenseGrade.PERFECT and _active_enemy_move.counter_staggers_enemy:
			_enemy_hits_remaining = 1
			if _is_multi_beat_move:
				_boss_beat_index = _boss_beat_count
				_spawn_floating_text(_enemy_actor.position + Vector2(0, -68), "COMBO BROKEN!", Color(1.0, 0.90, 0.32, 1.0), 9)

	if hitstop > 0.0:
		_hitstop_timer = hitstop
	if shake_strength > 0.0:
		_trigger_camera_shake(shake_strength, combat_config.camera_shake_duration, zoom_amount)

	_update_carry_tether_visual()
	_update_turn_order_ui()
	_update_status_ui()

	_enemy_returning = true
	_enemy_return_timer = 0.0
	_enemy_return_start = _enemy_actor.position
	_enemy_sprite.scale = _get_enemy_base_scale()
	_enemy_sprite.rotation = 0.0
	_enemy_sprite.modulate = Color.WHITE


func _on_unit_downed(unit: PartyUnit) -> void:
	if unit == null or unit.is_downed:
		return
	unit.is_downed = true
	unit.hp = 0
	unit.stance_active = false
	unit.ally_cover_ready = false
	unit.empower_next_active = false
	unit.lockout_timer = 0.0
	unit.lockout_label.visible = false
	unit.hammer.visible = false
	unit.set_visual_rotation(-PI * 0.5)
	_apply_stance_tint(unit)
	_spawn_floating_text(unit.actor_root.position + Vector2(0, -40), "DOWNED!", Color(1.0, 0.32, 0.36, 1.0), 11)
	if not _get_living_party_units().is_empty():
		var pen_pct: int = roundi((1.0 - combat_config.downed_partner_evasion_penalty) * 100.0)
		_banner_label.text = "%s collapsed! Carry penalty active (-%d%% Evasion)!" % [unit.data.display_name, pen_pct]


func _roll_lucky_crit(attacker_luck: int, target_luck: int) -> bool:
	var luck_ratio: float = float(maxi(1, attacker_luck)) / maxf(1.0, float(target_luck))
	var chance: float = clampf(
		luck_ratio * combat_config.lucky_base_rate,
		combat_config.lucky_min_chance,
		combat_config.lucky_max_chance
	)
	return _rng.randf() < chance


func _apply_damage_to_enemy(
	move_base_power: int,
	rating_mult: float,
	attacker_unit: PartyUnit = null,
	attack_data: AttackData = null,
	rating_tier: int = OffenseRating.EXCELLENT
) -> Dictionary:
	var attacker: PartyUnit = attacker_unit if attacker_unit != null else _active_unit
	var hero_pow: float = float(_get_unit_stat(attacker, "pow"))
	var hero_luck: int = _get_unit_stat(attacker, "luck")
	var enemy_def: float = maxf(1.0, float(_enemy_def))
	var min_lucky_tier: int = combat_config.lucky_min_rating_tier if combat_config != null else 2
	var is_lucky: bool = rating_tier >= min_lucky_tier and _roll_lucky_crit(hero_luck, _enemy_luck)
	var crit_mult: float = combat_config.lucky_crit_multiplier if is_lucky else 1.0
	var elemental_mult: float = attack_data.elemental_multiplier if attack_data != null else 1.0
	var stagger_bonus: float = combat_config.armor_break_damage_mult if _enemy_staggered else 1.0
	var empower_bonus: float = combat_config.empower_next_damage_mult if (attacker != null and attacker.empower_next_active) else 1.0

	var raw_dmg: float = ((hero_pow * float(maxi(1, move_base_power))) / enemy_def) * rating_mult * crit_mult * elemental_mult * stagger_bonus * empower_bonus
	var dmg: int = maxi(combat_config.min_damage_floor, roundi(raw_dmg))
	if is_lucky:
		_lucky_count += 1

	_enemy_staggered = false
	_enemy_hp = maxi(0, _enemy_hp - dmg)
	_enemy_flash_timer = 0.16
	_update_status_ui()
	return {
		"damage": dmg,
		"is_lucky": is_lucky,
	}


# ==============================================================================
# UI, FX & PROCEDURAL PLACEHOLDER TEXTURES
# ==============================================================================

func _update_carry_tether_visual() -> void:
	if _carry_tether_line == null:
		return
	var downed: Array[PartyUnit] = _get_downed_party_units()
	var living: Array[PartyUnit] = _get_living_party_units()
	if downed.is_empty() or living.is_empty():
		_carry_tether_line.visible = false
		return
	var pts: PackedVector2Array = PackedVector2Array()
	var anchor_downed: PartyUnit = downed[0]
	for hero: PartyUnit in living:
		pts.append(hero.actor_root.position + Vector2(0.0, -10.0))
		pts.append(anchor_downed.actor_root.position + Vector2(0.0, -6.0))
	_carry_tether_line.points = pts
	_carry_tether_line.visible = true


func _update_status_ui() -> void:
	for unit: PartyUnit in _party_units:
		var hp_lbl: String = unit.data.get_stat_label("hp")
		var sp_lbl: String = unit.data.get_stat_label("sp")
		unit.hp_bar.max_value = unit.max_hp
		unit.hp_bar.value = unit.hp
		unit.sp_bar.max_value = unit.max_sp
		unit.sp_bar.value = unit.sp
		if unit.sp_label != null:
			unit.hp_label.text = "%s %d/%d" % [hp_lbl, unit.hp, unit.max_hp]
			unit.sp_label.text = "%s %d/%d" % [sp_lbl, unit.sp, unit.max_sp]
		else:
			unit.hp_label.text = "%s%d/%d %s%d/%d" % [hp_lbl, unit.hp, unit.max_hp, sp_lbl, unit.sp, unit.max_sp]

		var stance_badge: String = _get_active_stance_badge(unit)
		unit.status_label.text = stance_badge
		unit.status_label.visible = stance_badge != ""

		var is_acting: bool = unit == _active_unit and (_state == BattleState.PLAYER_MENU or _state == BattleState.PLAYER_ACTION_EXEC)

		if not unit.is_in_battle():
			if _card_style_ko != null:
				unit.card_panel.add_theme_stylebox_override("panel", _card_style_ko)
		elif is_acting:
			if _card_style_active != null:
				unit.card_panel.add_theme_stylebox_override("panel", _card_style_active)
		else:
			if _card_style_normal != null:
				unit.card_panel.add_theme_stylebox_override("panel", _card_style_normal)

		var show_debug_text: bool = combat_config == null or combat_config.show_debug_combat_text
		if _banner_panel != null:
			_banner_panel.visible = show_debug_text
		if _turn_order_panel != null:
			_turn_order_panel.visible = show_debug_text
		if _bottom_row != null:
			_bottom_row.visible = show_debug_text
		if unit.slot_badge_wrap != null and unit.slot_badge_panel != null:
			unit.slot_badge_wrap.visible = false
			unit.slot_badge_panel.visible = false

	_enemy_hp_bar.max_value = enemy_max_hp
	_enemy_hp_bar.value = _enemy_hp
	_enemy_hp_label.text = "HP %d / %d" % [_enemy_hp, enemy_max_hp]
	_enemy_status_label.text = "ARMOR BREAK (+20%)" if _enemy_staggered else ""
	_enemy_status_label.visible = _enemy_staggered
	_update_carry_tether_visual()
	_update_turn_order_ui()
	call_deferred("_update_action_prompt_anchor")


func _update_action_prompt_anchor() -> void:
	if _action_prompt == null or _party_cards_box == null:
		return
	var hud_offset: Vector2 = combat_config.action_prompt_hud_offset if combat_config != null else Vector2(4.0, 8.0)
	var half_size: Vector2 = _action_prompt.get_visual_half_size()
	var stats_rect: Rect2 = _party_cards_box.get_global_rect()
	if stats_rect.size == Vector2.ZERO:
		stats_rect = Rect2(Vector2(6.0, 4.0), Vector2(300.0, 46.0))
	var anchor_pos := Vector2(
		stats_rect.position.x + hud_offset.x + half_size.x,
		stats_rect.end.y + hud_offset.y + half_size.y
	)
	_action_prompt.set_anchor_position(anchor_pos)


func _show_result_overlay(victory: bool) -> void:
	_result_overlay.visible = true
	if victory:
		_result_title_label.text = "VICTORY!"
		_result_title_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.32, 1.0))
		_result_detail_label.text = "Defeated %s!   Excellent: %d   Lucky: %d   Counters: %d" % [_enemy_name, _excellent_count, _lucky_count, _counter_count]
	else:
		_result_title_label.text = "DEFEAT..."
		_result_title_label.add_theme_color_override("font_color", Color(1.0, 0.36, 0.36, 1.0))
		_result_detail_label.text = "Your party fell in battle. Returning to hub with full health."
	_result_prompt_label.text = "Press %s to return to Hub" % InputManager.get_action_badge_text("combat_hero_1")


func _hide_all_unit_overlays() -> void:
	if _telegraph_line != null:
		_telegraph_line.visible = false
	for unit: PartyUnit in _party_units:
		unit.target_reticle.visible = false
		unit.target_arrow.visible = false
		unit.target_prompt_panel.visible = false
		unit.charge_bar_root.visible = false
		unit.hammer.visible = false
		unit.lockout_label.visible = false
	if _action_prompt != null:
		_action_prompt.hide_prompt()


func _clear_defense_state() -> void:
	_defense_state = DefenseState.NONE
	_defense_choice = DefenseChoice.NONE
	_defense_grade = DefenseGrade.MISS
	_defense_pose_timer = 0.0
	if _action_prompt != null:
		_action_prompt.hide_prompt()
	var hero_scale: Vector2 = _get_hero_base_scale()
	for unit: PartyUnit in _party_units:
		if unit.has_escaped:
			continue
		var hero_pos: Vector2 = _get_hero_base_offset(unit)
		unit.lockout_timer = 0.0
		unit.lockout_elapsed = 0.0
		unit.lockout_is_parry = false
		unit.lockout_label.visible = false
		unit.hammer.visible = false
		if unit.is_downed:
			var ko_y: float = 2.0 if unit.has_animated_sprite() else 8.0
			unit.set_visual_position(Vector2(hero_pos.x, hero_pos.y + ko_y))
			unit.set_visual_rotation(-PI * 0.5)
		else:
			unit.set_visual_position(hero_pos)
			unit.set_visual_rotation(0.0)
			unit.play_battle_anim("battle_idle")
		unit.set_visual_scale(hero_scale)
		_update_unit_shadow(unit, 0.0)
		_apply_stance_tint(unit)


func _reset_actor_transforms() -> void:
	var hero_scale: Vector2 = _get_hero_base_scale()
	for unit: PartyUnit in _party_units:
		if unit.has_escaped:
			unit.actor_root.visible = false
			continue
		var hero_pos: Vector2 = _get_hero_base_offset(unit)
		unit.actor_root.position = unit.home_pos
		if unit.is_downed:
			var ko_y: float = 2.0 if unit.has_animated_sprite() else 8.0
			unit.set_visual_position(Vector2(hero_pos.x, hero_pos.y + ko_y))
			unit.set_visual_rotation(-PI * 0.5)
		else:
			unit.set_visual_position(hero_pos)
			unit.set_visual_rotation(0.0)
			unit.play_battle_anim("battle_idle")
		unit.set_visual_scale(hero_scale)
		unit.set_visual_flip_h(false)
		_apply_stance_tint(unit)
		_update_unit_shadow(unit, 0.0)
	_update_carry_tether_visual()

	_enemy_actor.position = _enemy_home
	_enemy_sprite.position = _get_enemy_base_offset()
	_enemy_sprite.scale = _get_enemy_base_scale()
	_enemy_sprite.rotation = 0.0
	_enemy_sprite.modulate = Color.WHITE


func _idle_bob_actors(delta: float) -> void:
	_menu_anim_clock += delta
	for unit: PartyUnit in _party_units:
		unit.update_battle_anim(
			delta,
			orbital_menu_config,
			unit == _active_unit,
			_get_stance_tint(unit),
			_menu_anim_clock
		)
	var enemy_base: Vector2 = _get_enemy_base_offset()
	var enemy_bob: float = sin(_menu_anim_clock * orbital_menu_config.idle_bob_speed + 1.6) * (orbital_menu_config.idle_bob_amplitude * 1.25)
	_enemy_sprite.position = Vector2(enemy_base.x, enemy_base.y + enemy_bob)


func _update_unit_shadow(unit: PartyUnit, height: float) -> void:
	if unit == null:
		return
	var s: float = clampf(1.0 - (height / 140.0), 0.45, 1.0)
	unit.shadow.scale = Vector2(s, s)


func _trigger_camera_shake(intensity: float, duration: float, zoom_punch: float = 0.0) -> void:
	_shake_intensity = maxf(_shake_intensity, intensity)
	_shake_duration = maxf(_shake_duration, duration)
	_shake_elapsed = 0.0
	_zoom_punch = maxf(_zoom_punch, zoom_punch)


func _update_camera_fx(delta: float) -> void:
	if _shake_duration > 0.0:
		_shake_elapsed += delta
		if _shake_elapsed < _shake_duration:
			var decay: float = 1.0 - (_shake_elapsed / _shake_duration)
			var ox: float = _rng.randf_range(-1.0, 1.0) * _shake_intensity * decay
			var oy: float = _rng.randf_range(-1.0, 1.0) * _shake_intensity * decay
			_camera.position = _camera_base_pos + Vector2(ox, oy)
		else:
			_shake_duration = 0.0
			_shake_intensity = 0.0
			_camera.position = _camera_base_pos

	var base_zoom: float = combat_config.battle_camera_zoom
	if _zoom_punch > 0.001:
		_zoom_punch = maxf(0.0, _zoom_punch - delta * 0.35)
		var z: float = base_zoom + _zoom_punch
		_camera.zoom = Vector2(z, z)
	else:
		_camera.zoom = Vector2(base_zoom, base_zoom)


func _update_hit_flashes(delta: float) -> void:
	for unit: PartyUnit in _party_units:
		if unit.flash_timer > 0.0:
			unit.flash_timer = maxf(0.0, unit.flash_timer - delta)
			if unit.flash_timer > 0.0:
				unit.set_visual_modulate(Color(1.8, 0.55, 0.55, 1.0))
			elif unit.lockout_timer > 0.0 and _state != BattleState.DEFEAT:
				_apply_unit_lockout_fatigue_visual(unit, unit.lockout_elapsed < combat_config.whiff_motion_duration)
			elif _state != BattleState.DEFEAT:
				_apply_stance_tint(unit)

	if _enemy_flash_timer > 0.0:
		_enemy_flash_timer = maxf(0.0, _enemy_flash_timer - delta)
		if _enemy_flash_timer > 0.0:
			_enemy_sprite.modulate = Color(2.0, 1.6, 1.6, 1.0)
		elif _state != BattleState.VICTORY and _state != BattleState.ENEMY_TELEGRAPH:
			_enemy_sprite.modulate = Color.WHITE


func _spawn_floating_text(world_pos: Vector2, text: String, color: Color, font_size: int = 10, rise_speed: float = 28.0) -> void:
	var popup := Node2D.new()
	popup.set_script(FLOATING_TEXT_SCRIPT)
	popup.position = world_pos
	_effects_layer.add_child(popup)
	popup.call("setup", text, color, font_size, 0.85, rise_speed)


func _create_shadow_texture() -> ImageTexture:
	return HeroSpriteFramesBuilder.create_contact_shadow_texture()


func _create_character_texture(char_data: CharacterData) -> ImageTexture:
	# 16x32 solo-dev bounding box anchored at bottom-center (Sprite.position.y = -16)
	var img := Image.create(16, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var outline := Color(0.09, 0.14, 0.20, 1.0)
	var skin := Color(0.95, 0.80, 0.66, 1.0)
	var eye := Color(0.10, 0.12, 0.18, 1.0)
	var pants := Color(0.20, 0.24, 0.34, 1.0)
	var boots := Color(0.22, 0.20, 0.26, 1.0)

	# Dark outline (head + torso + legs)
	img.fill_rect(Rect2i(3, 2, 10, 11), outline)
	img.fill_rect(Rect2i(2, 12, 12, 11), outline)
	img.fill_rect(Rect2i(4, 22, 3, 9), outline)
	img.fill_rect(Rect2i(9, 22, 3, 9), outline)

	# Hair & head
	img.fill_rect(Rect2i(4, 3, 8, 4), char_data.hair_color)
	img.fill_rect(Rect2i(4, 7, 8, 5), skin)

	# Eyes facing right
	img.fill_rect(Rect2i(8, 8, 1, 2), eye)
	img.fill_rect(Rect2i(10, 8, 1, 2), eye)

	# Tunic, shoulder trim & belt from CharacterData
	img.fill_rect(Rect2i(3, 13, 10, 9), char_data.tunic_color)
	img.fill_rect(Rect2i(4, 13, 8, 2), char_data.trim_color)
	img.fill_rect(Rect2i(3, 19, 10, 1), char_data.accent_color)

	# Trousers & boots
	img.fill_rect(Rect2i(4, 22, 3, 4), pants)
	img.fill_rect(Rect2i(9, 22, 3, 4), pants)
	img.fill_rect(Rect2i(4, 26, 3, 4), boots)
	img.fill_rect(Rect2i(9, 26, 3, 4), boots)
	return ImageTexture.create_from_image(img)


func _create_hammer_texture() -> ImageTexture:
	var img := Image.create(14, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	img.fill_rect(Rect2i(6, 6, 2, 10), Color(0.58, 0.36, 0.18, 1.0))
	img.fill_rect(Rect2i(1, 1, 12, 7), Color(0.14, 0.15, 0.20, 1.0))
	img.fill_rect(Rect2i(2, 2, 10, 5), Color(0.65, 0.70, 0.80, 1.0))
	img.fill_rect(Rect2i(6, 2, 2, 5), Color(0.96, 0.80, 0.28, 1.0))
	return ImageTexture.create_from_image(img)


func _create_enemy_texture() -> ImageTexture:
	# 16x32 solo-dev enemy (22x32 for bosses) anchored at bottom-center (Sprite.position.y = -16)
	var is_boss_enemy: bool = _encounter_data != null and _encounter_data.is_boss
	var w: int = 22 if is_boss_enemy else 16
	var h: int = 32
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var body_col: Color = _encounter_data.body_color if _encounter_data != null else Color(0.76, 0.20, 0.32, 1.0)
	var accent_col: Color = _encounter_data.accent_color if _encounter_data != null else Color(0.94, 0.42, 0.50, 1.0)
	var eye_col: Color = _encounter_data.eye_color if _encounter_data != null else Color(1.0, 0.94, 0.40, 1.0)
	var dark_body: Color = body_col.darkened(0.22)
	var x_off: int = int((w - 16) * 0.5)

	# Horns (plus golden boss crown if boss)
	img.fill_rect(Rect2i(x_off + 2, 7, 3, 6), Color(0.92, 0.86, 0.72, 1.0))
	img.fill_rect(Rect2i(x_off + 11, 7, 3, 6), Color(0.92, 0.86, 0.72, 1.0))
	if is_boss_enemy:
		img.fill_rect(Rect2i(x_off + 4, 4, 8, 7), Color(1.0, 0.84, 0.24, 1.0))
		img.fill_rect(Rect2i(x_off + 4, 2, 2, 2), Color(1.0, 0.92, 0.48, 1.0))
		img.fill_rect(Rect2i(x_off + 7, 1, 2, 3), Color(1.0, 0.92, 0.48, 1.0))
		img.fill_rect(Rect2i(x_off + 10, 2, 2, 2), Color(1.0, 0.92, 0.48, 1.0))
		img.fill_rect(Rect2i(x_off + 7, 6, 2, 2), Color(1.0, 0.28, 0.38, 1.0))
	# Outer dark silhouette
	img.fill_rect(Rect2i(2, 11, w - 4, 19), Color(0.18, 0.06, 0.12, 1.0))
	img.fill_rect(Rect2i(1, 14, w - 2, 14), Color(0.18, 0.06, 0.12, 1.0))
	# Body & highlight
	img.fill_rect(Rect2i(3, 12, w - 6, 17), body_col)
	img.fill_rect(Rect2i(2, 15, w - 4, 12), dark_body)
	img.fill_rect(Rect2i(4, 13, w - 8, 2), accent_col)
	# Glowing eyes facing left
	img.fill_rect(Rect2i(x_off + 3, 17, 3, 3), eye_col)
	img.fill_rect(Rect2i(x_off + 8, 17, 3, 3), eye_col)
	img.fill_rect(Rect2i(x_off + 3, 18, 1, 2), Color(0.14, 0.04, 0.08, 1.0))
	img.fill_rect(Rect2i(x_off + 8, 18, 1, 2), Color(0.14, 0.04, 0.08, 1.0))
	# Scowl
	img.fill_rect(Rect2i(x_off + 4, 23, 6, 2), Color(0.18, 0.04, 0.08, 1.0))
	return ImageTexture.create_from_image(img)


func _create_target_arrow_texture() -> ImageTexture:
	var img := Image.create(10, 8, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for row: int in range(5):
		var start_x: int = row
		var width: int = 10 - row * 2
		if width > 0:
			img.fill_rect(Rect2i(start_x, row + 1, width, 1), Color.WHITE)
	return ImageTexture.create_from_image(img)


func _create_target_reticle_texture() -> ImageTexture:
	var w: int = 26
	var h: int = 36
	var arm: int = 7
	var thick: int = 2
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	# Top-left corner bracket
	img.fill_rect(Rect2i(0, 0, arm, thick), Color.WHITE)
	img.fill_rect(Rect2i(0, 0, thick, arm), Color.WHITE)
	# Top-right corner bracket
	img.fill_rect(Rect2i(w - arm, 0, arm, thick), Color.WHITE)
	img.fill_rect(Rect2i(w - thick, 0, thick, arm), Color.WHITE)
	# Bottom-left corner bracket
	img.fill_rect(Rect2i(0, h - thick, arm, thick), Color.WHITE)
	img.fill_rect(Rect2i(0, h - arm, thick, arm), Color.WHITE)
	# Bottom-right corner bracket
	img.fill_rect(Rect2i(w - arm, h - thick, arm, thick), Color.WHITE)
	img.fill_rect(Rect2i(w - thick, h - arm, thick, arm), Color.WHITE)
	return ImageTexture.create_from_image(img)

extends Node2D

## Interactive 2D Battle Arena Controller (Mario & Luigi Style + Multi-Member Party + Power System).
## Spawns every CharacterData currently in GameState.active_party at editable Marker2D slots,
## populates Special skills from personal_skills + shared power_tags, routes per-hero dedicated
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


class PartyUnit:
	var data: CharacterData
	var index: int = 0
	var home_pos: Vector2 = Vector2.ZERO
	var max_hp: int = 50
	var hp: int = 50
	var max_sp: int = 20
	var sp: int = 20
	var stance_active: bool = false
	var active_stance_type: CharacterData.DefendStanceType = CharacterData.DefendStanceType.REFLEX_BOOST
	var empower_next_active: bool = false
	var ally_cover_ready: bool = false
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
	var status_label: Label

	# Optional animation nodes (auto-bound if present; safe procedural fallback otherwise)
	var anim_player: AnimationPlayer = null
	var animated_sprite: AnimatedSprite2D = null
	var current_battle_anim: String = "battle_idle"
	var anim_elapsed: float = 0.0
	var using_node_anim: bool = false

	func is_alive() -> bool:
		return hp > 0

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

	func play_battle_anim(anim_name: String) -> void:
		current_battle_anim = anim_name
		anim_elapsed = 0.0
		using_node_anim = false

		if anim_player != null and anim_player.has_animation(anim_name):
			anim_player.play(anim_name)
			using_node_anim = true
			return
		if animated_sprite != null and animated_sprite.sprite_frames != null and animated_sprite.sprite_frames.has_animation(anim_name):
			animated_sprite.play(anim_name)
			using_node_anim = true
			return

	func update_battle_anim(
		delta: float,
		menu_config: OrbitalMenuConfig,
		is_active: bool,
		base_tint: Color,
		clock: float
	) -> void:
		if sprite == null or menu_config == null:
			return
		if not is_alive():
			sprite.position = Vector2(menu_config.hero_base_sprite_offset.x, menu_config.hero_base_sprite_offset.y + 4.0)
			sprite.scale = menu_config.hero_base_sprite_scale
			return

		anim_elapsed += delta
		if using_node_anim:
			if current_battle_anim == "menu_cancel":
				var ap_done: bool = (anim_player != null and not anim_player.is_playing())
				var sp_done: bool = (animated_sprite != null and not animated_sprite.is_playing())
				if ap_done or sp_done:
					play_battle_anim("battle_idle")
			return

		var base_pos: Vector2 = menu_config.hero_base_sprite_offset
		var base_scale: Vector2 = menu_config.hero_base_sprite_scale
		match current_battle_anim:
			"select_hold":
				var pulse: float = sin(anim_elapsed * menu_config.select_hold_pulse_speed) * menu_config.select_hold_pulse_amplitude
				sprite.position = menu_config.select_hold_offset
				sprite.scale = Vector2(
					menu_config.select_hold_scale.x * (1.0 + pulse),
					menu_config.select_hold_scale.y * (1.0 - pulse)
				)
				if flash_timer <= 0.0:
					sprite.modulate = base_tint * menu_config.select_hold_tint
			"menu_cancel":
				var dur: float = maxf(0.02, menu_config.menu_cancel_duration)
				var u: float = clampf(anim_elapsed / dur, 0.0, 1.0)
				# Smooth recoil peak at u = 0.5, returning cleanly to battle_idle by u = 1.0
				var recoil_weight: float = sin(u * PI)
				var idle_pos: Vector2 = base_pos + Vector2(0.0, menu_config.active_turn_lift if is_active else 0.0)
				sprite.position = idle_pos.lerp(menu_config.menu_cancel_recoil_offset, recoil_weight)
				sprite.scale = base_scale.lerp(menu_config.menu_cancel_scale, recoil_weight)
				if flash_timer <= 0.0:
					sprite.modulate = base_tint.lerp(base_tint * menu_config.menu_cancel_tint, recoil_weight)
				if anim_elapsed >= dur:
					play_battle_anim("battle_idle")
			_:
				var phase_offset: float = float(index) * menu_config.idle_phase_step
				var lift: float = menu_config.active_turn_lift if is_active else 0.0
				var bob: float = sin(clock * menu_config.idle_bob_speed + phase_offset) * menu_config.idle_bob_amplitude
				sprite.position = Vector2(base_pos.x, base_pos.y + lift + bob)
				sprite.scale = base_scale
				if flash_timer <= 0.0:
					sprite.modulate = base_tint


const FLOATING_TEXT_SCRIPT := preload("res://scenes/combat/floating_text.gd")
const HERO_INPUT_ACTIONS: Array[StringName] = [
	&"combat_hero_1",
	&"combat_hero_2",
	&"combat_hero_3",
]

@export var combat_config: CombatConfig = preload("res://data/combat_config.tres")
@export var orbital_menu_config: OrbitalMenuConfig = preload("res://data/orbital_menu_config.tres")
@export var fallback_character: CharacterData = preload("res://data/characters/hero_1.tres")
@export var player_attacks: Array[AttackData] = [
	preload("res://data/attacks/jump_strike.tres"),
	preload("res://data/attacks/heavy_hammer.tres"),
	preload("res://data/attacks/tactician_aether_surge.tres"),
	preload("res://data/attacks/power_iron_breaker.tres"),
	preload("res://data/attacks/power_gale_rush.tres"),
]
@export var enemy_moves: Array[EnemyMoveData] = [
	preload("res://data/attacks/enemy_low_sweep.tres"),
	preload("res://data/attacks/enemy_direct_lunge.tres"),
]
@export var enemy_max_hp: int = 75
@export var starting_potions: int = 2
@export var potion_heal_amount: int = 25

@export_group("Party Formation")
@export var ally_cover_intercept_offset: Vector2 = Vector2(22.0, 2.0)

# Scene nodes
@onready var _camera: Camera2D = $Camera2D
@onready var _party_slot_markers: Array[Marker2D] = [
	$FormationMarkers/PartySlot1,
	$FormationMarkers/PartySlot2,
	$FormationMarkers/PartySlot3,
]
@onready var _enemy_slot_marker: Marker2D = $FormationMarkers/EnemySlot1
@onready var _telegraph_line: Line2D = $TelegraphLine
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
var _turn_queue: Array[Dictionary] = []
var _turn_index: int = 0
var _enemy_move_cursor: int = 0

var _enemy_hp: int = 75
var _potions_left: int = 2
var _enemy_name: String = "Slime Sentinel"
var _enemy_staggered: bool = false

# Menu state
var _menu_page: MenuPage = MenuPage.ORBITAL_ROOT
var _pending_action_kind: String = ""
var _pending_attack: AttackData = null
var _target_return_page: MenuPage = MenuPage.ORBITAL_ROOT
var _menu_anim_clock: float = 0.0

# Offense action command state
var _active_attack: AttackData = null
var _offense_phase: OffensePhase = OffensePhase.APPROACH
var _offense_timer: float = 0.0
var _current_chain_hit: int = 1
var _timed_press_recorded: bool = false
var _timed_press_offset: float = 999.0
var _timed_press_too_early: bool = false
var _charge_elapsed: float = 0.0
var _pending_hammer_rating: String = "miss"
var _offense_start_pos: Vector2 = Vector2.ZERO
var _offense_target_pos: Vector2 = Vector2.ZERO
var _attack_had_excellent: bool = false

# Enemy attack & 3-grade player defense state
var _active_enemy_move: EnemyMoveData = null
var _lunge_elapsed: float = 0.0
var _lunge_resolved: bool = false
var _in_late_grace: bool = false
var _late_grace_timer: float = 0.0
var _enemy_returning: bool = false
var _enemy_return_timer: float = 0.0
var _enemy_return_start: Vector2 = Vector2.ZERO
var _enemy_hits_remaining: int = 1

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
	_potions_left = starting_potions
	_bond_watch_out_uses_left = combat_config.bond_watch_out_uses_per_battle if _has_bond_watch_out() else 0

	var encounter: Dictionary = GameState.current_encounter
	if encounter.has("enemy_name") and str(encounter["enemy_name"]) != "":
		_enemy_name = str(encounter["enemy_name"])
	if encounter.has("enemy_hp"):
		enemy_max_hp = int(encounter["enemy_hp"])
		_enemy_hp = enemy_max_hp

	_camera_base_pos = _camera.position
	var base_zoom: float = combat_config.battle_camera_zoom
	_camera.zoom = Vector2(base_zoom, base_zoom)
	_enemy_home = _enemy_slot_marker.position if _enemy_slot_marker != null else _enemy_actor.position
	_offense_target_pos = _enemy_home
	_enemy_return_start = _enemy_home
	if _telegraph_line != null:
		_telegraph_line.visible = false
		_telegraph_line.width = combat_config.enemy_telegraph_line_width

	_setup_shared_assets()
	_spawn_party_from_gamestate()
	_build_turn_queue()
	_reset_actor_transforms()

	_telegraph_panel.visible = false
	_result_overlay.visible = false
	_escape_panel.visible = false
	_enemy_name_label.text = _enemy_name
	_update_status_ui()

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
	if combat_config != null and slot_index >= 0 and slot_index < combat_config.slot_prompt_badges.size():
		return combat_config.slot_prompt_badges[slot_index]
	match slot_index:
		1:
			return "[X/B]"
		2:
			return "[C/X]"
		_:
			return "[Z/A]"


func _format_attack_hint(attack: AttackData, slot_index: int) -> String:
	if attack == null:
		return ""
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
		var vitals: Dictionary = GameState.get_vitals(char_data)
		var unit := PartyUnit.new()
		unit.data = char_data
		unit.index = i
		unit.max_hp = char_data.max_hp
		unit.hp = maxi(1, int(vitals.get("hp", char_data.max_hp)))
		unit.max_sp = char_data.max_sp
		unit.sp = clampi(int(vitals.get("sp", char_data.max_sp)), 0, char_data.max_sp)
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
		unit.slot_badge_panel = actor_node.get_node("SlotBadgePanel") as PanelContainer
		unit.slot_badge_label = actor_node.get_node("SlotBadgePanel/SlotBadgeLabel") as Label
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
		unit.hammer.texture = _hammer_texture
		unit.target_reticle.texture = _target_reticle_texture
		unit.target_arrow.texture = _target_arrow_texture
		unit.hammer.visible = false
		unit.target_reticle.visible = false
		unit.target_arrow.visible = false
		unit.target_prompt_panel.visible = false
		unit.slot_badge_panel.visible = true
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
		unit.status_label = card_node.get_node("VBox/StatusLabel") as Label
		unit.name_label.text = "%s %s" % [_get_hero_badge(i), char_data.display_name]
		unit.name_label.add_theme_color_override("font_color", char_data.trim_color)
		unit.bind_animation_nodes()

		_party_units.append(unit)

	_active_unit = _party_units[0]
	_target_unit = _party_units[0]
	_defender_unit = _party_units[0]


func _build_turn_queue() -> void:
	_turn_queue.clear()
	for i: int in range(_party_units.size()):
		_turn_queue.append({"side": "party", "unit_index": i})
	_turn_queue.append({"side": "enemy", "unit_index": -1})
	_turn_index = 0


func _get_living_party_units() -> Array[PartyUnit]:
	var living: Array[PartyUnit] = []
	for unit: PartyUnit in _party_units:
		if unit.is_alive():
			living.append(unit)
	return living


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
		if event.is_action_pressed("combat_confirm") or event.is_action_pressed("interact"):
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
			_info_label.text = "Slots: [Z/A] Slot 1 | [X/B] Slot 2 | [C/X] Slot 3   |   Hold [Shift/RB] + Hero Btn = Parry%s" % suffix_note
		BattleState.TURN_QUEUE_NEXT:
			_close_orbital_menu()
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
				if unit.is_alive():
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
				unit.sprite.modulate = Color(0.4, 0.4, 0.4, 0.4)
			_show_result_overlay(false)


func _save_party_vitals_to_gamestate(clamp_ko_to_one: bool = true) -> void:
	for unit: PartyUnit in _party_units:
		if unit == null or unit.data == null:
			continue
		var saved_hp: int = maxi(1, unit.hp) if clamp_ko_to_one else maxi(0, unit.hp)
		GameState.set_vitals(unit.data.character_id, saved_hp, maxi(0, unit.sp))


func _advance_turn_queue() -> void:
	if _turn_queue.is_empty():
		return
	for _attempt: int in range(_turn_queue.size()):
		var entry: Dictionary = _turn_queue[_turn_index]
		_turn_index = (_turn_index + 1) % _turn_queue.size()
		if str(entry["side"]) == "party":
			var idx: int = int(entry["unit_index"])
			if idx >= 0 and idx < _party_units.size() and _party_units[idx].is_alive():
				_active_unit = _party_units[idx]
				_enter_state(BattleState.PLAYER_MENU)
				return
		else:
			_pick_next_enemy_move()
			_enter_state(BattleState.ENEMY_TELEGRAPH)
			return
	_enter_state(BattleState.DEFEAT)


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
		_enter_state(BattleState.DEFEAT)
	else:
		_enter_state(BattleState.TURN_QUEUE_NEXT)


# ==============================================================================
# PLAYER MENU, PERSONAL/SHARED SKILLS & DEFEND STANCES
# ==============================================================================

func _get_regular_attacks() -> Array[AttackData]:
	var result: Array[AttackData] = []
	for attack: AttackData in player_attacks:
		if attack != null and attack.category == AttackData.AttackCategory.REGULAR:
			result.append(attack)
	return result


func _get_special_skills(unit: PartyUnit) -> Array[AttackData]:
	var result: Array[AttackData] = []
	if unit == null or unit.data == null:
		return result
	var seen: Dictionary = {}
	for personal: AttackData in unit.data.personal_skills:
		if personal == null:
			continue
		var key: String = personal.resource_path if not personal.resource_path.is_empty() else personal.move_name
		if not seen.has(key):
			seen[key] = true
			result.append(personal)
	for attack: AttackData in player_attacks:
		if attack == null or attack.category != AttackData.AttackCategory.SPECIAL_SKILL:
			continue
		if attack.required_power_tag.is_empty() or not unit.data.power_tags.has(attack.required_power_tag):
			continue
		var key: String = attack.resource_path if not attack.resource_path.is_empty() else attack.move_name
		if not seen.has(key):
			seen[key] = true
			result.append(attack)
	return result


func _get_hero_base_offset() -> Vector2:
	return orbital_menu_config.hero_base_sprite_offset if orbital_menu_config != null else Vector2(0.0, -32.0)


func _get_hero_base_scale() -> Vector2:
	return orbital_menu_config.hero_base_sprite_scale if orbital_menu_config != null else Vector2.ONE


func _get_enemy_base_offset() -> Vector2:
	return combat_config.enemy_base_sprite_offset if combat_config != null else Vector2(0.0, -32.0)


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
	var top_hud_px: float = _banner_panel.get_rect().end.y if _banner_panel != null else 0.0
	var bottom_hud_px: float = (vp_size.y - _bottom_row.get_rect().position.y) if _bottom_row != null else 0.0
	var top_hud_world: float = top_hud_px / safe_zoom.y
	var bottom_hud_world: float = bottom_hud_px / safe_zoom.y
	return Rect2(
		Vector2(top_left.x, top_left.y + top_hud_world),
		Vector2(world_size.x, maxf(1.0, world_size.y - top_hud_world - bottom_hud_world))
	)


func _build_primary_orbital_options() -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	if _active_unit == null:
		return options

	var hero_btn: String = _get_hero_badge(_active_unit.index)
	var regular_moves: Array[AttackData] = _get_regular_attacks()
	var special_moves: Array[AttackData] = _get_special_skills(_active_unit)
	var escape_allowed: bool = GameState.can_escape

	options.append({
		"id": "attack",
		"icon_id": "attack",
		"label": "Attack",
		"subtitle": "",
		"kind": "open_attacks",
		"hint": "Regular Attacks (0 SP, builds SP). Action button: %s" % hero_btn,
		"enabled": not regular_moves.is_empty(),
	})
	options.append({
		"id": "special",
		"icon_id": "special",
		"label": "Special",
		"subtitle": "",
		"kind": "open_specials",
		"hint": "%s's Personal & Shared Power Skills (uses SP)." % _active_unit.data.display_name,
		"enabled": not special_moves.is_empty(),
	})
	options.append({
		"id": "defend",
		"icon_id": "defend",
		"label": "Defend",
		"subtitle": _active_unit.data.defend_stance_label,
		"kind": "defend_stance",
		"hint": _get_stance_description(_active_unit.data),
		"enabled": true,
	})
	options.append({
		"id": "item",
		"icon_id": "item",
		"label": "Item",
		"subtitle": "",
		"kind": "open_items",
		"hint": "Use a consumable item from your shared pack.",
		"enabled": true,
	})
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
	_orbital_menu.open_orbital(_active_unit.home_pos, _active_unit.sprite, options, 0)


func _open_compact_submenu(page: MenuPage) -> void:
	if _active_unit == null or _orbital_menu == null:
		return
	_menu_page = page
	var hero_btn: String = _get_hero_badge(_active_unit.index)
	var title: String = ""
	var items: Array[Dictionary] = []

	match page:
		MenuPage.ATTACK_LIST:
			title = "ATTACK (%s)" % hero_btn
			for attack: AttackData in _get_regular_attacks():
				var max_hits: int = _get_effective_max_chain_hits(attack)
				var chain_note: String = " [Agile: %d-Hit]" % max_hits if (attack.command_type == AttackData.CommandType.TIMED_STRIKE and _has_agile_tree()) else ""
				items.append({
					"label": "%s  (Pow %d)" % [attack.move_name, attack.base_power],
					"kind": "attack",
					"attack": attack,
					"hint": _format_attack_hint(attack, _active_unit.index) + chain_note,
					"enabled": true,
				})
		MenuPage.SPECIAL_LIST:
			title = "SPECIAL (%s)" % _active_unit.data.display_name.to_upper()
			for attack: AttackData in _get_special_skills(_active_unit):
				var enough_sp: bool = _active_unit.sp >= attack.sp_cost
				var hint_suffix: String = "" if enough_sp else " [Not enough SP!]"
				items.append({
					"label": "%s  (%d SP | Pow %d)" % [attack.move_name, attack.sp_cost, attack.base_power],
					"kind": "attack",
					"attack": attack,
					"hint": _format_attack_hint(attack, _active_unit.index) + hint_suffix,
					"enabled": enough_sp,
				})
		MenuPage.ITEM_LIST:
			title = "ITEM"
			var can_heal: bool = _potions_left > 0
			items.append({
				"label": "Heal Potion  (x%d)" % _potions_left,
				"kind": "heal_potion",
				"hint": "Restores %d HP to any living ally. %s" % [potion_heal_amount, "" if can_heal else "(Empty!)"],
				"enabled": can_heal,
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


func _open_ally_target_select() -> void:
	if _orbital_menu == null:
		return
	var targets: Array[Dictionary] = []
	var default_idx: int = 0
	for unit: PartyUnit in _party_units:
		if not unit.is_alive():
			continue
		if unit == _active_unit:
			default_idx = targets.size()
		targets.append({
			"kind": "ally",
			"unit": unit,
			"label": "%s  (%d/%d HP)" % [unit.data.display_name, unit.hp, unit.max_hp],
			"world_pos": unit.home_pos,
			"accent_color": Color(0.45, 0.98, 0.68, 1.0),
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
	var hint_text: String = str(opt.get("hint", ""))
	_info_label.text = "%s\n[A/D or Left/Right] Rotate Ring   [Z/Space/Enter] Confirm" % hint_text


func _on_orbital_option_confirmed(opt: Dictionary) -> void:
	if _active_unit == null:
		return
	var kind: String = str(opt.get("kind", ""))
	if not bool(opt.get("enabled", true)):
		if kind == "escape":
			_banner_label.text = "CAN'T ESCAPE!"
			_spawn_floating_text(_active_unit.actor_root.position + combat_config.floating_text_torso_offset, "CAN'T ESCAPE!", Color(1.0, 0.45, 0.45, 1.0), 9)
		else:
			_spawn_floating_text(_active_unit.actor_root.position + combat_config.floating_text_torso_offset, "UNAVAILABLE!", Color(0.90, 0.52, 0.52, 1.0), 8)
		return

	_active_unit.play_battle_anim("select_hold")

	match kind:
		"open_attacks":
			var regular_moves: Array[AttackData] = _get_regular_attacks()
			if regular_moves.size() == 1:
				_pending_action_kind = "attack"
				_pending_attack = regular_moves[0]
				_target_return_page = MenuPage.ORBITAL_ROOT
				_open_enemy_target_select()
			else:
				_open_compact_submenu(MenuPage.ATTACK_LIST)
		"open_specials":
			_open_compact_submenu(MenuPage.SPECIAL_LIST)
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
	var hint_text: String = str(item.get("hint", ""))
	_info_label.text = "%s\n[W/S or Up/Down] Select   [Z/Space/Enter] Confirm   [Esc/Backspace] Back" % hint_text


func _on_submenu_item_confirmed(item: Dictionary) -> void:
	if _active_unit == null:
		return
	var kind: String = str(item.get("kind", ""))
	if not bool(item.get("enabled", true)):
		var msg: String = "NOT ENOUGH SP!" if kind == "attack" else "EMPTY!"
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
			_open_ally_target_select()


func _on_submenu_cancelled() -> void:
	_menu_page = MenuPage.ORBITAL_ROOT
	if _active_unit != null:
		_active_unit.play_battle_anim("menu_cancel")
	if _orbital_menu != null:
		_orbital_menu.return_to_orbital()
	_update_status_ui()


func _on_target_focused(target: Dictionary) -> void:
	var target_label: String = str(target.get("label", "Target"))
	var action_desc: String = _pending_attack.move_name if (_pending_action_kind == "attack" and _pending_attack != null) else "Heal Potion (+%d HP)" % potion_heal_amount
	_info_label.text = "Target: %s — %s\n[Arrows/WASD] Switch Target   [Z/Space/Enter] Confirm   [Esc/Backspace] Back" % [target_label, action_desc]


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
			return "%s — Next Attack or Special deals %.2fx damage with a wider Excellent window." % [char_data.defend_stance_label, combat_config.empower_next_damage_mult]
		CharacterData.DefendStanceType.ALLY_COVER:
			var cover_pct: int = roundi((1.0 - combat_config.ally_cover_damage_scale) * 100.0)
			return "%s — Intercepts incoming hits for allies and grants +%d%% bonus guard reduction." % [char_data.defend_stance_label, cover_pct]
		_:
			return char_data.defend_stance_label


func _get_active_stance_badge(unit: PartyUnit) -> String:
	if unit == null:
		return ""
	if not unit.is_alive():
		return "KO"
	if unit.empower_next_active:
		return "EMPOWERED (%.2fx)" % combat_config.empower_next_damage_mult
	if not unit.stance_active:
		return ""
	match unit.active_stance_type:
		CharacterData.DefendStanceType.REFLEX_BOOST:
			return "FOCUS (+%dms)" % roundi(combat_config.reflex_boost_window_bonus * 1000.0)
		CharacterData.DefendStanceType.SP_BATTERY:
			return "SP BATTERY (-%d%%)" % roundi((1.0 - combat_config.sp_battery_damage_scale) * 100.0)
		CharacterData.DefendStanceType.ALLY_COVER:
			return "ALLY COVER"
		_:
			return ""


func _get_stance_tint(unit: PartyUnit) -> Color:
	if unit == null:
		return Color.WHITE
	if not unit.is_alive():
		return Color(0.4, 0.4, 0.4, 0.45)
	if unit.stance_active or unit.empower_next_active:
		return Color(0.90, 1.08, 1.22, 1.0)
	return Color.WHITE


func _apply_stance_tint(unit: PartyUnit) -> void:
	if unit == null:
		return
	unit.sprite.modulate = _get_stance_tint(unit)


func _use_heal_potion(target_unit: PartyUnit = null) -> void:
	if _active_unit == null:
		return
	var recipient: PartyUnit = target_unit if (target_unit != null and target_unit.is_alive()) else _active_unit
	_potions_left = maxi(0, _potions_left - 1)
	var before: int = recipient.hp
	recipient.hp = mini(recipient.max_hp, recipient.hp + potion_heal_amount)
	var healed: int = recipient.hp - before
	_close_orbital_menu()
	if recipient == _active_unit:
		_banner_label.text = "%s used Heal Potion! Restored %d HP." % [_active_unit.data.display_name, healed]
	else:
		_banner_label.text = "%s healed %s with Heal Potion! (+%d HP)" % [_active_unit.data.display_name, recipient.data.display_name, healed]
	_spawn_floating_text(recipient.actor_root.position + combat_config.floating_text_torso_offset, "+%d HP" % healed, Color(0.40, 1.0, 0.58, 1.0), 10)
	_enter_state(BattleState.RESOLVE_DAMAGE)


# ==============================================================================
# ACTIVE ESCAPE MASH SEQUENCE
# ==============================================================================

func _start_escape_mash() -> void:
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

	var hero_btn: String = _get_hero_badge(_active_unit.index) if _active_unit != null else _get_hero_badge(0)
	_escape_panel.visible = true
	_escape_prompt_label.text = "MASH %s TO ESCAPE!" % hero_btn
	_escape_mash_bar.max_value = _escape_required_presses
	_escape_mash_bar.value = 0.0
	_escape_timer_label.text = "Time: %.1fs   (0 / %d)" % [_escape_time_left, ceili(_escape_required_presses)]

	_banner_label.text = "FLEEING — MASH %s TO ESCAPE!" % hero_btn
	_info_label.text = "Mash %s before the timer hits 0! (Escape Streak: %d)" % [hero_btn, GameState.consecutive_escapes]

	for unit: PartyUnit in _party_units:
		if unit.is_alive():
			unit.sprite.flip_h = true


func _handle_escape_input(event: InputEvent) -> void:
	if _escape_resolved:
		return
	var hero_action: StringName = _get_hero_input_action(_active_unit.index) if _active_unit != null else HERO_INPUT_ACTIONS[0]
	if event.is_action_pressed(hero_action):
		get_viewport().set_input_as_handled()
		_escape_progress = minf(_escape_required_presses, _escape_progress + 1.0)
		_escape_mash_bar.value = _escape_progress
		if _escape_progress >= _escape_required_presses:
			_on_escape_succeeded()


func _process_escape_mash(delta: float) -> void:
	var base_pos: Vector2 = _get_hero_base_offset()
	if _escape_resolved:
		if _escape_succeeded:
			_escape_exit_timer += delta
			var dur: float = maxf(0.05, combat_config.resolve_damage_delay)
			var u: float = clampf(_escape_exit_timer / dur, 0.0, 1.0)
			for unit: PartyUnit in _party_units:
				if unit.is_alive():
					unit.actor_root.position = unit.home_pos + Vector2(-180.0 * u, 0.0)
					unit.sprite.position = Vector2(base_pos.x, base_pos.y - absf(sin(_escape_exit_timer * 24.0)) * 5.0)
			if _escape_exit_timer >= dur:
				_escape_panel.visible = false
				GameState.end_battle("escaped")
		return

	_escape_time_left = maxf(0.0, _escape_time_left - delta)
	_escape_progress = maxf(0.0, _escape_progress - combat_config.escape_bar_decay_rate * delta)
	_escape_mash_bar.value = _escape_progress
	_escape_timer_label.text = "Time: %.1fs   (%.1f / %.1f)" % [_escape_time_left, _escape_progress, _escape_required_presses]

	var run_bob: float = absf(sin((combat_config.escape_duration - _escape_time_left) * 20.0)) * 4.0
	for unit: PartyUnit in _party_units:
		if unit.is_alive():
			unit.sprite.position = Vector2(base_pos.x, base_pos.y - run_bob)

	if _escape_time_left <= 0.0:
		_on_escape_failed()


func _on_escape_succeeded() -> void:
	_escape_resolved = true
	_escape_succeeded = true
	_escape_exit_timer = 0.0
	_save_party_vitals_to_gamestate(true)
	GameState.record_escape_success()
	_escape_prompt_label.text = "ESCAPED!"
	_escape_timer_label.text = "Escape Streak: %d" % GameState.consecutive_escapes
	_banner_label.text = "ESCAPED!"
	if _active_unit != null:
		_spawn_floating_text(_active_unit.actor_root.position + combat_config.floating_text_head_offset, "ESCAPED!", Color(0.45, 1.0, 0.72, 1.0), 11)


func _on_escape_failed() -> void:
	_escape_resolved = true
	_escape_succeeded = false
	_escape_panel.visible = false
	var base_pos: Vector2 = _get_hero_base_offset()
	for unit: PartyUnit in _party_units:
		unit.sprite.flip_h = false
		unit.sprite.position = base_pos
	if _active_unit != null:
		_banner_label.text = "ESCAPE FAILED! %s's turn ends!" % _active_unit.data.display_name
		_spawn_floating_text(_active_unit.actor_root.position + combat_config.floating_text_head_offset, "ESCAPE FAILED!", Color(1.0, 0.44, 0.42, 1.0), 10)
	else:
		_banner_label.text = "ESCAPE FAILED!"
	_enter_state(BattleState.RESOLVE_DAMAGE)


# ==============================================================================
# OFFENSE ACTION COMMANDS (TIMED_STRIKE & CHARGE_RELEASE)
# ==============================================================================

func _get_offense_excellent_window() -> float:
	if _active_attack == null:
		return 0.0
	var timing_scale: float = maxf(0.25, GameState.difficulty_timing_scale)
	var empower_bonus: float = combat_config.empower_next_window_bonus if (_active_unit != null and _active_unit.empower_next_active) else 0.0
	var bond_bonus: float = combat_config.bond_timing_boost_bonus if _has_bond_timing_boost() else 0.0
	return _active_attack.excellent_window * timing_scale + empower_bonus + bond_bonus


func _get_offense_good_window() -> float:
	if _active_attack == null:
		return 0.0
	var timing_scale: float = maxf(0.25, GameState.difficulty_timing_scale)
	return maxf(_active_attack.good_window * timing_scale, _get_offense_excellent_window())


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
	_pending_hammer_rating = "miss"
	_attack_had_excellent = false
	_offense_start_pos = _active_unit.home_pos

	var hero_btn: String = _get_hero_badge(_active_unit.index)
	_banner_label.text = "%s: %s — %s" % [_active_unit.data.display_name, _active_attack.move_name.to_upper(), _format_attack_hint(_active_attack, _active_unit.index)]

	match _active_attack.command_type:
		AttackData.CommandType.TIMED_STRIKE:
			_offense_phase = OffensePhase.APPROACH
			_offense_target_pos = _enemy_home + combat_config.timed_strike_target_offset
			var max_hits: int = _get_effective_max_chain_hits(_active_attack)
			_info_label.text = "TIMED STRIKE (Max %d hits): Press %s right on impact!" % [max_hits, hero_btn]
		AttackData.CommandType.CHARGE_RELEASE:
			_offense_phase = OffensePhase.APPROACH
			_offense_target_pos = _enemy_home + combat_config.charge_approach_offset
			_active_unit.hammer.visible = true
			_active_unit.hammer.rotation = -0.3
			_info_label.text = "CHARGE & RELEASE: Hold %s and release during the golden PEAK!" % hero_btn
		_:
			_offense_phase = OffensePhase.APPROACH
			_offense_target_pos = _enemy_home + combat_config.charge_approach_offset * 0.5


func _handle_offense_input(event: InputEvent) -> void:
	if _active_attack == null or _active_unit == null:
		return

	var hero_action: StringName = _get_hero_input_action(_active_unit.index)
	if _active_attack.command_type == AttackData.CommandType.TIMED_STRIKE:
		if not event.is_action_pressed(hero_action):
			return
		get_viewport().set_input_as_handled()
		if _timed_press_recorded or _timed_press_too_early:
			return

		var eff_good: float = _get_offense_good_window()
		if _offense_phase == OffensePhase.APPROACH or _offense_phase == OffensePhase.BOUNCE:
			var seg_duration: float = _active_attack.approach_duration if _offense_phase == OffensePhase.APPROACH else _active_attack.bounce_duration
			var time_to_impact: float = seg_duration - _offense_timer
			if time_to_impact <= eff_good:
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


func _process_player_action(delta: float) -> void:
	if _active_attack == null or _active_unit == null:
		_enter_state(BattleState.RESOLVE_DAMAGE)
		return

	match _active_attack.command_type:
		AttackData.CommandType.TIMED_STRIKE:
			_process_timed_strike(delta)
		AttackData.CommandType.CHARGE_RELEASE:
			_process_charge_release(delta)
		_:
			_enter_state(BattleState.RESOLVE_DAMAGE)


func _process_timed_strike(delta: float) -> void:
	var eff_good: float = _get_offense_good_window()
	var base_pos: Vector2 = _get_hero_base_offset()
	var base_scale: Vector2 = _get_hero_base_scale()
	var land_offset_y: float = combat_config.timed_strike_target_offset.y
	match _offense_phase:
		OffensePhase.APPROACH:
			_offense_timer += delta
			var dur: float = maxf(0.05, _active_attack.approach_duration)
			var u: float = clampf(_offense_timer / dur, 0.0, 1.0)
			var ground_pos: Vector2 = _offense_start_pos.lerp(_enemy_home + combat_config.timed_strike_ground_offset, u)
			var arc_y: float = -72.0 * 4.0 * u * (1.0 - u) + land_offset_y * u
			_active_unit.actor_root.position = ground_pos
			_active_unit.sprite.position = Vector2(base_pos.x, base_pos.y + arc_y)
			_update_unit_shadow(_active_unit, absf(arc_y))

			var remaining: float = dur - _offense_timer
			if remaining <= eff_good and remaining > 0.0:
				_active_unit.sprite.modulate = Color(1.25, 1.25, 0.85, 1.0)
			else:
				_active_unit.sprite.modulate = Color.WHITE

			if _offense_timer >= dur:
				if _timed_press_recorded or _timed_press_too_early:
					_resolve_timed_strike_hit()
				else:
					_offense_phase = OffensePhase.IMPACT_GRACE
					_offense_timer = 0.0
					_active_unit.sprite.scale = Vector2(base_scale.x * 1.10, base_scale.y * 0.875)

		OffensePhase.IMPACT_GRACE:
			_offense_timer += delta
			if _offense_timer >= eff_good:
				_resolve_timed_strike_hit()

		OffensePhase.BOUNCE:
			_offense_timer += delta
			var dur: float = maxf(0.05, _active_attack.bounce_duration)
			var u: float = clampf(_offense_timer / dur, 0.0, 1.0)
			var arc_y: float = land_offset_y - 58.0 * 4.0 * u * (1.0 - u)
			_active_unit.actor_root.position = _enemy_home + combat_config.timed_strike_ground_offset
			_active_unit.sprite.position = Vector2(base_pos.x, base_pos.y + arc_y)
			_active_unit.sprite.scale = base_scale
			_update_unit_shadow(_active_unit, absf(arc_y))

			var remaining: float = dur - _offense_timer
			if remaining <= eff_good and remaining > 0.0:
				_active_unit.sprite.modulate = Color(1.25, 1.25, 0.85, 1.0)
			else:
				_active_unit.sprite.modulate = Color.WHITE

			if _offense_timer >= dur:
				if _timed_press_recorded or _timed_press_too_early:
					_resolve_timed_strike_hit()
				else:
					_offense_phase = OffensePhase.IMPACT_GRACE
					_offense_timer = 0.0
					_active_unit.sprite.scale = Vector2(base_scale.x * 1.10, base_scale.y * 0.875)

		OffensePhase.RETURN:
			_offense_timer += delta
			var dur: float = combat_config.player_return_duration
			var u: float = clampf(_offense_timer / dur, 0.0, 1.0)
			_active_unit.actor_root.position = _offense_start_pos.lerp(_active_unit.home_pos, u)
			var arc_y: float = -34.0 * 4.0 * u * (1.0 - u)
			_active_unit.sprite.position = Vector2(base_pos.x, base_pos.y + arc_y)
			_active_unit.sprite.scale = base_scale
			_active_unit.sprite.modulate = Color.WHITE
			_update_unit_shadow(_active_unit, absf(arc_y))
			if _offense_timer >= dur:
				_finish_player_attack_turn()


func _resolve_timed_strike_hit() -> void:
	_active_unit.sprite.scale = _get_hero_base_scale()
	_active_unit.sprite.modulate = Color.WHITE

	var eff_excellent: float = _get_offense_excellent_window()
	var eff_good: float = _get_offense_good_window()
	var abs_offset: float = absf(_timed_press_offset) if _timed_press_recorded else 999.0

	var multiplier: float = combat_config.timed_strike_miss_mult
	var rating_text: String = "MISS"
	var rating_color: Color = Color(0.75, 0.78, 0.85, 1.0)
	var hitstop: float = 0.0
	var is_excellent: bool = false

	if _timed_press_recorded and abs_offset <= eff_excellent:
		multiplier = combat_config.timed_strike_excellent_mult
		rating_text = "EXCELLENT!"
		rating_color = Color(1.0, 0.88, 0.22, 1.0)
		hitstop = combat_config.hitstop_excellent
		is_excellent = true
		_attack_had_excellent = true
		_excellent_count += 1
		var shake_mult: float = 1.25 if _active_attack.category == AttackData.AttackCategory.SPECIAL_SKILL else 1.0
		_trigger_camera_shake(combat_config.camera_shake_strength * shake_mult, combat_config.camera_shake_duration, combat_config.camera_zoom_punch)
	elif _timed_press_recorded and abs_offset <= eff_good:
		multiplier = combat_config.timed_strike_good_mult
		rating_text = "GOOD!"
		rating_color = Color(0.45, 0.94, 0.56, 1.0)
		hitstop = combat_config.hitstop_good
		_trigger_camera_shake(combat_config.camera_shake_strength * 0.5, combat_config.camera_shake_duration * 0.65, combat_config.camera_zoom_punch * 0.4)

	var dmg: int = _apply_damage_to_enemy(_active_attack.base_power, multiplier)
	_spawn_floating_text(_enemy_home + combat_config.floating_text_head_offset, rating_text, rating_color, 11)
	_spawn_floating_text(_enemy_home + combat_config.floating_text_torso_offset + Vector2(18, 0), "-%d" % dmg, Color(1.0, 0.42, 0.36, 1.0), 10)
	if hitstop > 0.0:
		_hitstop_timer = hitstop

	var max_chain: int = _get_effective_max_chain_hits(_active_attack)
	if is_excellent and _current_chain_hit < max_chain and _enemy_hp > 0:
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
	var base_pos: Vector2 = _get_hero_base_offset()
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
				if Input.is_action_pressed(hero_action):
					_offense_phase = OffensePhase.CHARGING
				else:
					_offense_phase = OffensePhase.WAIT_CHARGE_HOLD
					_active_unit.charge_stage_label.text = "HOLD %s!" % hero_btn

		OffensePhase.WAIT_CHARGE_HOLD:
			_offense_timer += delta
			if Input.is_action_pressed(hero_action):
				_offense_phase = OffensePhase.CHARGING
				_charge_elapsed = 0.0
			elif _offense_timer >= 1.6:
				_pending_hammer_rating = "miss"
				_begin_hammer_swing()

		OffensePhase.CHARGING:
			_charge_elapsed += delta
			var low_end: float = _active_attack.charge_low_duration
			var peak_end: float = low_end + _get_effective_charge_peak_duration()
			var max_charge: float = peak_end + _active_attack.charge_overcharge_grace

			_update_charge_bar_progress(_charge_elapsed, low_end, peak_end, max_charge)

			if _charge_elapsed < low_end:
				var t: float = _charge_elapsed / maxf(0.01, low_end)
				_active_unit.sprite.scale = Vector2(lerpf(base_scale.x, base_scale.x * 0.925, t), lerpf(base_scale.y, base_scale.y * 1.06, t))
				_active_unit.sprite.modulate = Color(0.85, 0.96, 1.15, 1.0)
				_active_unit.hammer.rotation = lerpf(-0.4, -1.25, t)
				_active_unit.charge_stage_label.text = "CHARGING..."
				_active_unit.charge_stage_label.add_theme_color_override("font_color", Color(0.68, 0.88, 1.0, 1.0))
			elif _charge_elapsed < peak_end:
				_active_unit.sprite.scale = Vector2(base_scale.x * 1.175, base_scale.y * 1.125)
				_active_unit.sprite.modulate = Color(1.5, 1.35, 0.45, 1.0)
				_active_unit.hammer.rotation = -1.65
				_active_unit.charge_stage_label.text = "PEAK! RELEASE!"
				_active_unit.charge_stage_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.25, 1.0))
			else:
				var jitter_x: float = sin(_charge_elapsed * 65.0) * 2.5
				_active_unit.sprite.position = Vector2(base_pos.x + jitter_x, base_pos.y)
				_active_unit.sprite.scale = Vector2(base_scale.x * 1.05, base_scale.y * 0.95)
				_active_unit.sprite.modulate = Color(1.35, 0.45, 0.45, 1.0)
				_active_unit.hammer.rotation = -1.9 + sin(_charge_elapsed * 55.0) * 0.2
				_active_unit.charge_stage_label.text = "OVERCHARGE!"
				_active_unit.charge_stage_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35, 1.0))

			if not Input.is_action_pressed(hero_action):
				_release_hammer_charge()
			elif _charge_elapsed >= max_charge:
				_pending_hammer_rating = "miss"
				_begin_hammer_swing()

		OffensePhase.SWING:
			_offense_timer += delta
			var dur: float = combat_config.hammer_swing_duration
			var u: float = clampf(_offense_timer / dur, 0.0, 1.0)
			if _pending_hammer_rating == "miss":
				_active_unit.hammer.rotation = lerpf(-1.6, 0.45, u)
				_active_unit.sprite.position = Vector2(base_pos.x + lerpf(0.0, 6.0, u), base_pos.y + 2.0)
			else:
				_active_unit.hammer.rotation = lerpf(-1.6, 1.25, u)
			if _offense_timer >= dur:
				_resolve_hammer_hit()

		OffensePhase.RETURN:
			_offense_timer += delta
			var dur: float = combat_config.player_return_duration
			var u: float = clampf(_offense_timer / dur, 0.0, 1.0)
			_active_unit.actor_root.position = _offense_start_pos.lerp(_active_unit.home_pos, u)
			_active_unit.sprite.position = base_pos
			_active_unit.sprite.scale = base_scale
			_active_unit.sprite.modulate = Color.WHITE
			if _offense_timer >= dur:
				_finish_player_attack_turn()


func _release_hammer_charge() -> void:
	var low_end: float = _active_attack.charge_low_duration
	var peak_end: float = low_end + _get_effective_charge_peak_duration()
	if _charge_elapsed >= low_end and _charge_elapsed < peak_end:
		_pending_hammer_rating = "excellent"
	elif _charge_elapsed < low_end:
		_pending_hammer_rating = "good"
	else:
		_pending_hammer_rating = "miss"
	_begin_hammer_swing()


func _begin_hammer_swing() -> void:
	_active_unit.charge_bar_root.visible = false
	_active_unit.sprite.position = _get_hero_base_offset()
	_active_unit.sprite.scale = _get_hero_base_scale()
	_active_unit.sprite.modulate = Color.WHITE
	_offense_phase = OffensePhase.SWING
	_offense_timer = 0.0


func _resolve_hammer_hit() -> void:
	var multiplier: float = combat_config.charge_overcharge_miss_mult
	var rating_text: String = "MISS"
	var rating_color: Color = Color(0.85, 0.45, 0.45, 1.0)
	var hitstop: float = 0.0
	var applied_stagger: bool = false

	match _pending_hammer_rating:
		"excellent":
			multiplier = combat_config.charge_peak_excellent_mult
			rating_text = "EXCELLENT!"
			rating_color = Color(1.0, 0.88, 0.22, 1.0)
			hitstop = combat_config.hitstop_excellent
			_attack_had_excellent = true
			_excellent_count += 1
			_trigger_camera_shake(combat_config.camera_shake_strength * 1.25, combat_config.camera_shake_duration, combat_config.camera_zoom_punch * 1.2)
			if _active_attack.applies_stagger:
				applied_stagger = true
		"good":
			multiplier = combat_config.charge_early_good_mult
			rating_text = "GOOD!"
			rating_color = Color(0.45, 0.94, 0.56, 1.0)
			hitstop = combat_config.hitstop_good
			_trigger_camera_shake(combat_config.camera_shake_strength * 0.55, combat_config.camera_shake_duration * 0.65, combat_config.camera_zoom_punch * 0.4)
		_:
			multiplier = combat_config.charge_overcharge_miss_mult
			rating_text = "MISS"
			rating_color = Color(0.85, 0.50, 0.48, 1.0)
			_spawn_floating_text(_active_unit.actor_root.position + combat_config.floating_text_head_offset, "STUMBLE!", Color(0.95, 0.55, 0.45, 1.0), 8, 20.0)

	var dmg: int = _apply_damage_to_enemy(_active_attack.base_power, multiplier)
	if applied_stagger:
		_enemy_staggered = true
		_update_status_ui()
		_spawn_floating_text(_enemy_home + Vector2(0, -72), "ARMOR BREAK!", Color(1.0, 0.65, 0.20, 1.0), 8, 22.0)

	_spawn_floating_text(_enemy_home + combat_config.floating_text_head_offset, rating_text, rating_color, 11)
	_spawn_floating_text(_enemy_home + combat_config.floating_text_torso_offset + Vector2(18, 0), "-%d" % dmg, Color(1.0, 0.42, 0.36, 1.0), 10)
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
			_spawn_floating_text(_active_unit.home_pos + Vector2(0, -44), "+%d SP" % gained, Color(0.45, 0.85, 1.0, 1.0), 8, 22.0)

	if _active_unit != null and _active_unit.empower_next_active:
		_active_unit.empower_next_active = false
		if _active_unit.active_stance_type == CharacterData.DefendStanceType.EMPOWER_NEXT:
			_active_unit.stance_active = false

	_reset_actor_transforms()
	_enter_state(BattleState.RESOLVE_DAMAGE)


func _setup_charge_bar_visuals() -> void:
	_active_unit.charge_bar_root.visible = true
	var bar_w: float = 52.0
	var low_end: float = _active_attack.charge_low_duration
	var peak_dur: float = _get_effective_charge_peak_duration()
	var peak_end: float = low_end + peak_dur
	var total: float = maxf(0.1, peak_end + _active_attack.charge_overcharge_grace)
	var peak_start_x: float = (low_end / total) * bar_w
	var peak_w: float = (peak_dur / total) * bar_w
	_active_unit.charge_bar_peak.position = Vector2(-26.0 + peak_start_x, -3.0)
	_active_unit.charge_bar_peak.size = Vector2(maxf(4.0, peak_w), 6.0)
	_active_unit.charge_bar_fill.size = Vector2(0.0, 6.0)


func _update_charge_bar_progress(elapsed: float, low_end: float, peak_end: float, total: float) -> void:
	var bar_w: float = 52.0
	var frac: float = clampf(elapsed / maxf(0.1, total), 0.0, 1.0)
	_active_unit.charge_bar_fill.size = Vector2(bar_w * frac, 6.0)
	if elapsed < low_end:
		_active_unit.charge_bar_fill.color = Color(0.28, 0.76, 0.96, 1.0)
	elif elapsed < peak_end:
		_active_unit.charge_bar_fill.color = Color(1.0, 0.90, 0.22, 1.0)
	else:
		_active_unit.charge_bar_fill.color = Color(0.96, 0.24, 0.24, 1.0)


# ==============================================================================
# ENEMY TURN, MULTI-TARGETING, ALLY COVER & 3-GRADE ACTIVE DEFENSE
# ==============================================================================

func _get_defense_windows(is_parry: bool, defender: PartyUnit = null) -> Vector2:
	var unit: PartyUnit = defender if defender != null else _defender_unit
	var diff_scale: float = maxf(0.25, GameState.difficulty_timing_scale)
	var stance_bonus: float = 0.0
	if unit != null and unit.stance_active and unit.active_stance_type == CharacterData.DefendStanceType.REFLEX_BOOST:
		stance_bonus = combat_config.reflex_boost_window_bonus
	var bond_perfect_bonus: float = combat_config.bond_timing_boost_bonus if _has_bond_timing_boost() else 0.0
	var tree_bonus: float = 0.0
	if is_parry:
		if _has_bulwark_tree():
			tree_bonus = combat_config.bulwark_parry_window_bonus
		var parry_perfect: float = combat_config.parry_perfect_window * diff_scale + stance_bonus + tree_bonus + bond_perfect_bonus
		var parry_good: float = maxf(parry_perfect, combat_config.parry_good_window * diff_scale + stance_bonus + tree_bonus)
		return Vector2(parry_perfect, parry_good)
	if _has_agile_tree():
		tree_bonus = combat_config.agile_dodge_window_bonus
	var dodge_perfect: float = combat_config.dodge_perfect_window * diff_scale + stance_bonus + tree_bonus + bond_perfect_bonus
	var dodge_good: float = maxf(dodge_perfect, combat_config.dodge_good_window * diff_scale + stance_bonus + tree_bonus)
	return Vector2(dodge_perfect, dodge_good)


func _pick_enemy_target_and_defender() -> void:
	var living: Array[PartyUnit] = _get_living_party_units()
	if living.is_empty():
		_target_unit = null
		_defender_unit = null
		return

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


func _show_defender_target_tell() -> void:
	if _defender_unit == null or _active_enemy_move == null:
		return
	if combat_config != null and not combat_config.show_debug_target_tell:
		_hide_defender_target_tell()
		return
	var is_special: bool = _active_enemy_move.attack_tier != EnemyMoveData.AttackTier.REGULAR
	var tell_color: Color = _active_enemy_move.telegraph_color
	var hero_btn: String = _get_hero_badge(_defender_unit.index)

	_defender_unit.target_reticle.visible = true
	_defender_unit.target_reticle.modulate = tell_color
	_defender_unit.target_reticle.scale = Vector2.ONE
	_defender_unit.target_arrow.visible = true
	_defender_unit.target_arrow.modulate = tell_color
	_defender_unit.target_prompt_panel.visible = true
	_defender_unit.target_prompt_label.text = "%s %s" % [hero_btn, "GUARD!" if is_special else "DODGE!"]
	_defender_unit.target_prompt_label.add_theme_color_override("font_color", tell_color)
	if _defender_unit.target_prompt_style != null:
		_defender_unit.target_prompt_style.border_color = tell_color


func _hide_defender_target_tell() -> void:
	if _telegraph_line != null:
		_telegraph_line.visible = false
	for unit: PartyUnit in _party_units:
		unit.target_reticle.visible = false
		unit.target_arrow.visible = false
		unit.target_prompt_panel.visible = false


func _start_enemy_telegraph() -> void:
	if _active_enemy_move == null:
		_enter_state(BattleState.RESOLVE_DAMAGE)
		return

	_clear_defense_state()
	_pick_enemy_target_and_defender()
	if _defender_unit == null:
		_enter_state(BattleState.DEFEAT)
		return

	_enemy_hits_remaining = maxi(1, _active_enemy_move.hit_count)
	_show_defender_target_tell()
	_telegraph_panel.visible = true
	_telegraph_label.text = _active_enemy_move.telegraph_label
	_telegraph_label.add_theme_color_override("font_color", _active_enemy_move.telegraph_color)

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

	if _active_enemy_move.attack_tier == EnemyMoveData.AttackTier.SPECIAL:
		_info_label.text = "SPECIAL on %s!  Tap %s Timed Guard   |   Hold [Shift/RB] + %s Parry (+Counter!)" % [
			_defender_unit.data.display_name,
			hero_btn,
			hero_btn,
		]
	else:
		_info_label.text = "ATTACK on %s!  Tap %s Dodge   |   Hold [Shift/RB] + %s Parry (+Counter!)" % [
			_defender_unit.data.display_name,
			hero_btn,
			hero_btn,
		]


func _process_enemy_telegraph(delta: float) -> void:
	_state_timer += delta
	var dur: float = maxf(0.1, _active_enemy_move.telegraph_duration)
	var u: float = clampf(_state_timer / dur, 0.0, 1.0)

	var flash_pulse: float = 0.5 + 0.5 * sin(_state_timer * 26.0)
	_enemy_sprite.modulate = Color.WHITE.lerp(_active_enemy_move.telegraph_color * 1.45, flash_pulse)

	var aim_vec: Vector2 = _defender_anchor_pos - _enemy_home
	var aim_dir: Vector2 = aim_vec.normalized() if aim_vec.length_squared() > 0.001 else Vector2.LEFT
	var pullback_dist: float = combat_config.enemy_telegraph_pullback_distance
	var aim_tilt: float = clampf(-aim_dir.y * 2.2, -1.0, 1.0) * combat_config.enemy_telegraph_aim_tilt_radians

	var show_debug_tell: bool = combat_config == null or combat_config.show_debug_target_tell
	if _defender_unit != null and show_debug_tell:
		_defender_unit.target_arrow.position = combat_config.target_arrow_base_offset + Vector2(0.0, sin(_state_timer * 18.0) * 3.0)
		var reticle_scale: float = 1.0 + 0.08 * sin(_state_timer * 22.0)
		_defender_unit.target_reticle.scale = Vector2(reticle_scale, reticle_scale)
		_defender_unit.target_reticle.modulate = Color.WHITE.lerp(_active_enemy_move.telegraph_color, 0.45 + 0.55 * flash_pulse)

	var enemy_base_scale: Vector2 = _get_enemy_base_scale()
	if _active_enemy_move.attack_tier == EnemyMoveData.AttackTier.REGULAR:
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
				_enemy_actor.position + Vector2(-20.0, -28.0),
				_defender_anchor_pos + Vector2(18.0, -28.0),
			])
			var line_col: Color = _active_enemy_move.telegraph_color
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
		var tele_left: float = maxf(0.0, _active_enemy_move.telegraph_duration - _state_timer)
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
	if unit == null or not unit.is_alive():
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
	if _defense_choice == DefenseChoice.PARRY:
		_defender_unit.hammer.visible = true
		_defender_unit.hammer.rotation = -0.85
		_defender_unit.sprite.modulate = Color(1.15, 1.25, 1.55, 1.0)
	elif _active_enemy_move != null and _active_enemy_move.attack_tier == EnemyMoveData.AttackTier.SPECIAL:
		_defender_unit.sprite.scale = Vector2(base_scale.x * 1.075, base_scale.y * 0.90)
		_defender_unit.sprite.modulate = Color(0.70, 0.95, 1.35, 1.0)
	else:
		_defender_unit.sprite.scale = Vector2(base_scale.x * 0.925, base_scale.y * 1.10)
		_defender_unit.sprite.modulate = Color(0.85, 1.25, 1.15, 1.0)


func _trigger_unit_whiff_lockout(unit: PartyUnit, is_parry: bool, popup_text: String = "TOO EARLY!") -> void:
	if unit == null:
		return
	unit.lockout_is_parry = is_parry
	unit.lockout_elapsed = 0.0
	unit.lockout_timer = combat_config.parry_whiff_lockout if is_parry else combat_config.dodge_whiff_lockout

	unit.lockout_label.text = "TIRED"
	unit.lockout_label.visible = true
	if is_parry:
		unit.hammer.visible = true
		unit.hammer.rotation = -0.85
	else:
		unit.hammer.visible = false
	_apply_unit_lockout_fatigue_visual(unit, true)
	_spawn_floating_text(unit.actor_root.position + combat_config.floating_text_head_offset, popup_text, Color(0.95, 0.62, 0.42, 1.0), 8, 22.0)


func _apply_unit_lockout_fatigue_visual(unit: PartyUnit, in_whiff_motion: bool = false) -> void:
	if unit == null:
		return
	var base_pos: Vector2 = _get_hero_base_offset()
	var base_scale: Vector2 = _get_hero_base_scale()
	if unit.flash_timer <= 0.0:
		unit.sprite.modulate = Color(0.50, 0.50, 0.58, 1.0)
	if not in_whiff_motion:
		unit.sprite.scale = Vector2(base_scale.x * 1.08, base_scale.y * 0.86)
		unit.sprite.position = Vector2(base_pos.x + 2.0, base_pos.y + 3.0)


func _end_unit_lockout_recovery(unit: PartyUnit) -> void:
	if unit == null:
		return
	unit.lockout_timer = 0.0
	unit.lockout_elapsed = 0.0
	unit.lockout_is_parry = false
	unit.lockout_label.visible = false
	unit.hammer.visible = false
	unit.sprite.position = _get_hero_base_offset()
	unit.sprite.scale = _get_hero_base_scale()
	_update_unit_shadow(unit, 0.0)
	if unit.flash_timer <= 0.0:
		_apply_stance_tint(unit)
	if unit == _defender_unit and _defense_state == DefenseState.LOCKOUT:
		_defense_state = DefenseState.NONE


func _process_defense_timers(delta: float) -> void:
	var base_pos: Vector2 = _get_hero_base_offset()
	var base_scale: Vector2 = _get_hero_base_scale()
	if _defender_unit != null and _defense_state == DefenseState.ACTIVE_POSE:
		_defense_pose_timer += delta
		if (
			_defense_choice == DefenseChoice.DODGE_OR_GUARD
			and _active_enemy_move != null
			and _active_enemy_move.attack_tier == EnemyMoveData.AttackTier.REGULAR
		):
			var hop_u: float = clampf(_defense_pose_timer / maxf(0.05, combat_config.dodge_hop_duration), 0.0, 1.0)
			var jump_h: float = combat_config.dodge_hop_height * 4.0 * hop_u * (1.0 - hop_u)
			_defender_unit.sprite.position = Vector2(base_pos.x, base_pos.y - jump_h)
			_update_unit_shadow(_defender_unit, jump_h)

	var whiff_dur: float = maxf(0.02, combat_config.whiff_motion_duration)
	for unit: PartyUnit in _party_units:
		if unit == null or unit.lockout_timer <= 0.0:
			continue
		unit.lockout_elapsed += delta
		unit.lockout_timer = maxf(0.0, unit.lockout_timer - delta)
		if unit.lockout_timer <= 0.0:
			_end_unit_lockout_recovery(unit)
		elif unit.lockout_elapsed < whiff_dur:
			var whiff_u: float = clampf(unit.lockout_elapsed / whiff_dur, 0.0, 1.0)
			if unit.lockout_is_parry:
				unit.hammer.visible = true
				unit.hammer.rotation = lerpf(-0.85, 0.95, whiff_u)
				unit.sprite.position = Vector2(base_pos.x + lerpf(0.0, 4.0, whiff_u), base_pos.y + 1.0)
				unit.sprite.scale = Vector2(base_scale.x * 1.03, base_scale.y * 0.94)
			elif _active_enemy_move != null and _active_enemy_move.attack_tier == EnemyMoveData.AttackTier.REGULAR:
				var hop_h: float = (combat_config.dodge_hop_height * 0.42) * 4.0 * whiff_u * (1.0 - whiff_u)
				unit.sprite.position = Vector2(base_pos.x, base_pos.y - hop_h)
				unit.sprite.scale = Vector2(base_scale.x * lerpf(0.94, 1.06, whiff_u), base_scale.y * lerpf(1.06, 0.91, whiff_u))
				_update_unit_shadow(unit, hop_h)
			else:
				unit.sprite.position = Vector2(base_pos.x, base_pos.y + 2.0)
				unit.sprite.scale = Vector2(base_scale.x * 1.06, base_scale.y * 0.92)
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
		var return_dur: float = combat_config.enemy_return_duration
		var return_u: float = clampf(_enemy_return_timer / return_dur, 0.0, 1.0)
		_enemy_actor.position = _enemy_return_start.lerp(_enemy_home, return_u)
		_enemy_sprite.position = enemy_base_pos
		_enemy_sprite.rotation = 0.0
		if _enemy_return_timer >= return_dur:
			_enemy_actor.position = _enemy_home
			_enemy_hits_remaining -= 1
			if _enemy_hits_remaining > 0 and _enemy_hp > 0 and _defender_unit != null and _defender_unit.is_alive():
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

	_lunge_elapsed += delta
	var dur: float = maxf(0.08, _active_enemy_move.lunge_duration)
	var lunge_u: float = clampf(_lunge_elapsed / dur, 0.0, 1.0)

	var impact_pos: Vector2 = _defender_anchor_pos + combat_config.enemy_lunge_special_offset
	if _active_enemy_move.attack_tier == EnemyMoveData.AttackTier.REGULAR:
		impact_pos = _defender_anchor_pos + combat_config.enemy_lunge_regular_offset
		_enemy_sprite.scale = Vector2(enemy_base_scale.x * 1.125, enemy_base_scale.y * 0.86)
	else:
		_enemy_sprite.scale = Vector2(enemy_base_scale.x * 1.175, enemy_base_scale.y * 1.075)
		_enemy_sprite.modulate = Color.WHITE.lerp(_active_enemy_move.telegraph_color * 1.2, 0.45)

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
	_hide_defender_target_tell()

	var raw_dmg: float = float(_active_enemy_move.base_power) * maxf(0.1, GameState.difficulty_damage_scale)
	var reduction: float = 0.0
	var counter_mult: float = 0.0
	var label_text: String = "MISS"
	var label_color: Color = Color(0.95, 0.40, 0.38, 1.0)
	var hitstop: float = 0.0
	var shake_strength: float = combat_config.camera_shake_strength * 0.85
	var zoom_amount: float = 0.0

	var is_special: bool = _active_enemy_move.attack_tier != EnemyMoveData.AttackTier.REGULAR

	if _defense_grade != DefenseGrade.MISS:
		if _defense_choice == DefenseChoice.DODGE_OR_GUARD:
			if not is_special:
				if _defense_grade == DefenseGrade.PERFECT:
					reduction = combat_config.regular_dodge_perfect_reduction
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
			_defender_unit.hammer.visible = true
			_defender_unit.hammer.rotation = 0.95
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

	var final_player_dmg: int = 0
	if remaining_ratio > 0.0:
		final_player_dmg = maxi(1, roundi(raw_dmg * remaining_ratio))

	var def_pos: Vector2 = _defender_unit.actor_root.position
	var watch_out_triggered: bool = false
	if final_player_dmg > 0:
		var would_ko: bool = _defender_unit.hp - final_player_dmg <= 0
		if would_ko and _has_bond_watch_out() and _bond_watch_out_uses_left > 0:
			watch_out_triggered = true
			_bond_watch_out_uses_left -= 1
			var survive_hp: int = mini(_defender_unit.max_hp, maxi(1, combat_config.bond_watch_out_survive_hp))
			_defender_unit.hp = survive_hp
			_defender_unit.flash_timer = 0.16
			_spawn_floating_text(def_pos + Vector2(-18, -32), "-%d" % final_player_dmg, Color(1.0, 0.38, 0.38, 1.0), 10)
			_spawn_floating_text(def_pos + Vector2(0, -72), "WATCH OUT!", Color(1.0, 0.92, 0.32, 1.0), 12)
			_spawn_floating_text(def_pos + Vector2(0, -40), "SURVIVED (%d HP)!" % survive_hp, Color(0.45, 1.0, 0.80, 1.0), 9)
			_banner_label.text = "WATCH OUT! Bond saves %s at %d HP and fires a counterattack!" % [_defender_unit.data.display_name, survive_hp]
			var watch_out_dmg: int = maxi(1, roundi(float(_active_enemy_move.base_power) * combat_config.bond_watch_out_counter_mult))
			_enemy_hp = maxi(0, _enemy_hp - watch_out_dmg)
			_enemy_flash_timer = 0.18
			_counter_count += 1
			_spawn_floating_text(_enemy_actor.position + Vector2(0, -56), "BOND COUNTER -%d" % watch_out_dmg, Color(1.0, 0.88, 0.30, 1.0), 10)
			hitstop = maxf(hitstop, combat_config.hitstop_excellent)
			shake_strength = maxf(shake_strength, combat_config.camera_shake_strength * 1.25)
			zoom_amount = maxf(zoom_amount, combat_config.camera_zoom_punch * 1.15)
			_enemy_hits_remaining = 1
		else:
			_defender_unit.hp = maxi(0, _defender_unit.hp - final_player_dmg)
			_defender_unit.flash_timer = 0.16
			_spawn_floating_text(def_pos + Vector2(-18, -32), "-%d" % final_player_dmg, Color(1.0, 0.38, 0.38, 1.0), 10)
			if not _defender_unit.is_alive():
				_spawn_floating_text(def_pos + Vector2(0, -40), "KO!", Color(1.0, 0.32, 0.36, 1.0), 11)
	else:
		_spawn_floating_text(def_pos + Vector2(-16, -32), "0", Color(0.55, 1.0, 0.78, 1.0), 9)

	if not watch_out_triggered or _defense_grade != DefenseGrade.MISS:
		_spawn_floating_text(def_pos + Vector2(0, -56), label_text, label_color, 11)

	# Execute Parry Counter damage back to enemy (scaled by Bulwark Skill Tree if unlocked)
	if counter_mult > 0.0:
		var bulwark_mult: float = 1.0 + (combat_config.bulwark_counter_damage_bonus if _has_bulwark_tree() else 0.0)
		var counter_dmg: int = maxi(1, roundi(float(_active_enemy_move.base_power) * counter_mult * bulwark_mult))
		_enemy_hp = maxi(0, _enemy_hp - counter_dmg)
		_enemy_flash_timer = 0.18
		_counter_count += 1
		var counter_label: String = "-%d" % counter_dmg
		_spawn_floating_text(_enemy_actor.position + Vector2(0, -40), counter_label, Color(1.0, 0.85, 0.30, 1.0), 10)
		if _defense_grade == DefenseGrade.PERFECT and _active_enemy_move.counter_staggers_enemy:
			_enemy_hits_remaining = 1

	if hitstop > 0.0:
		_hitstop_timer = hitstop
	if shake_strength > 0.0:
		_trigger_camera_shake(shake_strength, combat_config.camera_shake_duration, zoom_amount)

	_update_status_ui()

	_enemy_returning = true
	_enemy_return_timer = 0.0
	_enemy_return_start = _enemy_actor.position
	_enemy_sprite.scale = _get_enemy_base_scale()
	_enemy_sprite.rotation = 0.0
	_enemy_sprite.modulate = Color.WHITE


func _apply_damage_to_enemy(base_power: int, multiplier: float) -> int:
	var stagger_bonus: float = combat_config.armor_break_damage_mult if _enemy_staggered else 1.0
	var empower_bonus: float = combat_config.empower_next_damage_mult if (_active_unit != null and _active_unit.empower_next_active) else 1.0
	var dmg: int = maxi(1, roundi(float(base_power) * multiplier * stagger_bonus * empower_bonus))
	_enemy_staggered = false
	_enemy_hp = maxi(0, _enemy_hp - dmg)
	_enemy_flash_timer = 0.16
	_update_status_ui()
	return dmg


# ==============================================================================
# UI, FX & PROCEDURAL PLACEHOLDER TEXTURES
# ==============================================================================

func _update_status_ui() -> void:
	for unit: PartyUnit in _party_units:
		unit.hp_bar.max_value = unit.max_hp
		unit.hp_bar.value = unit.hp
		unit.sp_bar.max_value = unit.max_sp
		unit.sp_bar.value = unit.sp
		unit.hp_label.text = "HP%d/%d SP%d/%d" % [unit.hp, unit.max_hp, unit.sp, unit.max_sp]

		var stance_badge: String = _get_active_stance_badge(unit)
		unit.status_label.text = stance_badge
		unit.status_label.visible = stance_badge != ""

		var is_acting: bool = unit == _active_unit and (_state == BattleState.PLAYER_MENU or _state == BattleState.PLAYER_ACTION_EXEC)
		var is_targeted: bool = unit == _defender_unit and (_state == BattleState.ENEMY_TELEGRAPH or _state == BattleState.ENEMY_ATTACK_EXEC)

		if not unit.is_alive():
			if _card_style_ko != null:
				unit.card_panel.add_theme_stylebox_override("panel", _card_style_ko)
		elif is_acting:
			if _card_style_active != null:
				unit.card_panel.add_theme_stylebox_override("panel", _card_style_active)
		else:
			if _card_style_normal != null:
				unit.card_panel.add_theme_stylebox_override("panel", _card_style_normal)

		var show_debug_tell: bool = combat_config == null or combat_config.show_debug_target_tell
		var orbital_open_on_unit: bool = (
			unit == _active_unit
			and _state == BattleState.PLAYER_MENU
			and _menu_page == MenuPage.ORBITAL_ROOT
		)
		if unit.slot_badge_panel != null:
			unit.slot_badge_panel.visible = unit.is_alive() and not orbital_open_on_unit
			if unit.is_alive():
				var badge_color: Color = Color(0.76, 0.86, 0.98, 0.90)
				var border_color: Color = Color(0.42, 0.54, 0.74, 0.80)
				if is_targeted and _active_enemy_move != null and show_debug_tell:
					badge_color = _active_enemy_move.telegraph_color
					border_color = _active_enemy_move.telegraph_color
				elif is_acting:
					badge_color = Color(1.0, 0.92, 0.42, 1.0)
					border_color = Color(1.0, 0.88, 0.34, 1.0)
				unit.slot_badge_label.add_theme_color_override("font_color", badge_color)
				if unit.slot_badge_style != null:
					unit.slot_badge_style.border_color = border_color

	_enemy_hp_bar.max_value = enemy_max_hp
	_enemy_hp_bar.value = _enemy_hp
	_enemy_hp_label.text = "HP %d / %d" % [_enemy_hp, enemy_max_hp]
	_enemy_status_label.text = "ARMOR BREAK (+20%)" if _enemy_staggered else ""
	_enemy_status_label.visible = _enemy_staggered


func _show_result_overlay(victory: bool) -> void:
	_result_overlay.visible = true
	if victory:
		_result_title_label.text = "VICTORY!"
		_result_title_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.32, 1.0))
		_result_detail_label.text = "Defeated %s!   Excellent Hits: %d   Counters: %d" % [_enemy_name, _excellent_count, _counter_count]
	else:
		_result_title_label.text = "DEFEAT..."
		_result_title_label.add_theme_color_override("font_color", Color(1.0, 0.36, 0.36, 1.0))
		_result_detail_label.text = "Your party fell in battle. Returning to hub with full health."
	_result_prompt_label.text = "Press [Z / Space / Enter] to return to Hub"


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


func _clear_defense_state() -> void:
	_defense_state = DefenseState.NONE
	_defense_choice = DefenseChoice.NONE
	_defense_grade = DefenseGrade.MISS
	_defense_pose_timer = 0.0
	var hero_pos: Vector2 = _get_hero_base_offset()
	var hero_scale: Vector2 = _get_hero_base_scale()
	for unit: PartyUnit in _party_units:
		unit.lockout_timer = 0.0
		unit.lockout_elapsed = 0.0
		unit.lockout_is_parry = false
		unit.lockout_label.visible = false
		unit.hammer.visible = false
		unit.sprite.position = hero_pos
		unit.sprite.scale = hero_scale
		_update_unit_shadow(unit, 0.0)
		_apply_stance_tint(unit)


func _reset_actor_transforms() -> void:
	var hero_pos: Vector2 = _get_hero_base_offset()
	var hero_scale: Vector2 = _get_hero_base_scale()
	for unit: PartyUnit in _party_units:
		unit.actor_root.position = unit.home_pos
		unit.sprite.position = hero_pos
		unit.sprite.scale = hero_scale
		unit.sprite.flip_h = false
		_apply_stance_tint(unit)
		_update_unit_shadow(unit, 0.0)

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
				unit.sprite.modulate = Color(1.8, 0.55, 0.55, 1.0)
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
	var w: int = 42
	var h: int = 12
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var cx: float = w * 0.5
	var cy: float = h * 0.5
	for y: int in range(h):
		for x: int in range(w):
			var dx: float = (x + 0.5 - cx) / (cx - 1.0)
			var dy: float = (y + 0.5 - cy) / (cy - 1.0)
			if dx * dx + dy * dy <= 1.0:
				img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.38))
	return ImageTexture.create_from_image(img)


func _create_character_texture(char_data: CharacterData) -> ImageTexture:
	# 32x64 Eastward-blueprint bounding box anchored at bottom-center (Sprite.position.y = -32)
	var img := Image.create(32, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var outline := Color(0.09, 0.14, 0.20, 1.0)
	var skin := Color(0.95, 0.80, 0.66, 1.0)
	var eye := Color(0.10, 0.12, 0.18, 1.0)
	var pants := Color(0.20, 0.24, 0.34, 1.0)
	var boots := Color(0.22, 0.20, 0.26, 1.0)

	# Dark outline (head + torso + legs)
	img.fill_rect(Rect2i(7, 5, 18, 21), outline)
	img.fill_rect(Rect2i(5, 25, 22, 22), outline)
	img.fill_rect(Rect2i(8, 45, 7, 16), outline)
	img.fill_rect(Rect2i(17, 45, 7, 16), outline)

	# Hair & head
	img.fill_rect(Rect2i(9, 7, 14, 7), char_data.hair_color)
	img.fill_rect(Rect2i(8, 10, 16, 4), char_data.hair_color)
	img.fill_rect(Rect2i(9, 14, 14, 10), skin)

	# Eyes facing right
	img.fill_rect(Rect2i(15, 17, 2, 4), eye)
	img.fill_rect(Rect2i(20, 17, 2, 4), eye)

	# Tunic, shoulder trim & belt from CharacterData
	img.fill_rect(Rect2i(7, 26, 18, 18), char_data.tunic_color)
	img.fill_rect(Rect2i(8, 26, 16, 4), char_data.trim_color)
	img.fill_rect(Rect2i(6, 39, 20, 2), char_data.accent_color)

	# Trousers & boots
	img.fill_rect(Rect2i(9, 45, 5, 8), pants)
	img.fill_rect(Rect2i(18, 45, 5, 8), pants)
	img.fill_rect(Rect2i(9, 53, 5, 7), boots)
	img.fill_rect(Rect2i(18, 53, 5, 7), boots)
	return ImageTexture.create_from_image(img)


func _create_hammer_texture() -> ImageTexture:
	var img := Image.create(24, 28, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	img.fill_rect(Rect2i(10, 10, 4, 17), Color(0.58, 0.36, 0.18, 1.0))
	img.fill_rect(Rect2i(2, 2, 20, 11), Color(0.14, 0.15, 0.20, 1.0))
	img.fill_rect(Rect2i(4, 4, 16, 7), Color(0.65, 0.70, 0.80, 1.0))
	img.fill_rect(Rect2i(10, 4, 4, 7), Color(0.96, 0.80, 0.28, 1.0))
	return ImageTexture.create_from_image(img)


func _create_enemy_texture() -> ImageTexture:
	# 48x64 Sentinel enemy scaled to pair cleanly with 32x64 Eastward heroes
	var img := Image.create(48, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	# Horns
	img.fill_rect(Rect2i(10, 8, 6, 11), Color(0.92, 0.86, 0.72, 1.0))
	img.fill_rect(Rect2i(32, 8, 6, 11), Color(0.92, 0.86, 0.72, 1.0))
	# Outer dark silhouette
	img.fill_rect(Rect2i(6, 17, 36, 42), Color(0.18, 0.06, 0.12, 1.0))
	img.fill_rect(Rect2i(2, 26, 44, 30), Color(0.18, 0.06, 0.12, 1.0))
	# Crimson-violet body & highlight
	img.fill_rect(Rect2i(8, 20, 32, 36), Color(0.76, 0.20, 0.32, 1.0))
	img.fill_rect(Rect2i(4, 28, 40, 24), Color(0.62, 0.14, 0.28, 1.0))
	img.fill_rect(Rect2i(12, 22, 24, 5), Color(0.94, 0.42, 0.50, 1.0))
	# Glowing eyes facing left
	img.fill_rect(Rect2i(10, 31, 6, 6), Color(1.0, 0.94, 0.40, 1.0))
	img.fill_rect(Rect2i(23, 31, 6, 6), Color(1.0, 0.94, 0.40, 1.0))
	img.fill_rect(Rect2i(10, 33, 2, 4), Color(0.14, 0.04, 0.08, 1.0))
	img.fill_rect(Rect2i(23, 33, 2, 4), Color(0.14, 0.04, 0.08, 1.0))
	# Scowl
	img.fill_rect(Rect2i(12, 44, 15, 4), Color(0.18, 0.04, 0.08, 1.0))
	return ImageTexture.create_from_image(img)


func _create_target_arrow_texture() -> ImageTexture:
	var img := Image.create(12, 10, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for row: int in range(6):
		var start_x: int = row
		var width: int = 12 - row * 2
		if width > 0:
			img.fill_rect(Rect2i(start_x, row + 2, width, 1), Color.WHITE)
	return ImageTexture.create_from_image(img)


func _create_target_reticle_texture() -> ImageTexture:
	var w: int = 48
	var h: int = 68
	var arm: int = 12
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

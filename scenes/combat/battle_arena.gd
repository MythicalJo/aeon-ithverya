extends Node2D

## Milestone 2 (Risk/Reward Edition): Mario & Luigi Interactive 2D Battle Arena Controller.
## Strictly delta-time-based timing windows scaled by GameState.difficulty_timing_scale,
## data-driven CharacterData / AttackData / EnemyMoveData resources, 3-grade Risk/Reward
## Active Defense (Dodge/Timed Guard vs stricter Parry), SP specials, and class-specific Defend stances.

enum BattleState {
	BATTLE_START,
	TURN_QUEUE_NEXT,
	PLAYER_MENU,
	PLAYER_ACTION_EXEC,
	ENEMY_TELEGRAPH,
	ENEMY_ATTACK_EXEC,
	RESOLVE_DAMAGE,
	CHECK_VICTORY_OR_DEFEAT,
	VICTORY,
	DEFEAT,
}

enum MenuPage {
	ROOT,
	ATTACK_LIST,
	SPECIAL_LIST,
	ITEM_LIST,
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

const FLOATING_TEXT_SCRIPT := preload("res://scenes/combat/floating_text.gd")

const PLAYER_HOME: Vector2 = Vector2(124.0, 174.0)
const ENEMY_HOME: Vector2 = Vector2(356.0, 174.0)
const CAMERA_BASE_POS: Vector2 = Vector2(240.0, 135.0)

@export var combat_config: CombatConfig = preload("res://data/combat_config.tres")
@export var active_character: CharacterData = preload("res://data/characters/hero.tres")
@export var player_attacks: Array[AttackData] = [
	preload("res://data/attacks/jump_strike.tres"),
	preload("res://data/attacks/heavy_hammer.tres"),
	preload("res://data/attacks/duelist_flurry.tres"),
]
@export var enemy_moves: Array[EnemyMoveData] = [
	preload("res://data/attacks/enemy_low_sweep.tres"),
	preload("res://data/attacks/enemy_direct_lunge.tres"),
]
@export var enemy_max_hp: int = 75
@export var starting_potions: int = 1
@export var potion_heal_amount: int = 25

# Scene nodes
@onready var _camera: Camera2D = $Camera2D
@onready var _effects_layer: Node2D = $EffectsLayer

@onready var _player_actor: Node2D = $Actors/PlayerActor
@onready var _player_shadow: Sprite2D = $Actors/PlayerActor/Shadow
@onready var _player_sprite: Sprite2D = $Actors/PlayerActor/Sprite
@onready var _player_hammer: Sprite2D = $Actors/PlayerActor/HammerSprite
@onready var _player_lockout_label: Label = $Actors/PlayerActor/LockoutLabel
@onready var _player_target_arrow: Sprite2D = $Actors/PlayerActor/TargetArrow
@onready var _charge_bar_root: Node2D = $Actors/PlayerActor/ChargeBarRoot
@onready var _charge_bar_fill: ColorRect = $Actors/PlayerActor/ChargeBarRoot/FillRect
@onready var _charge_bar_peak: ColorRect = $Actors/PlayerActor/ChargeBarRoot/PeakMarker
@onready var _charge_stage_label: Label = $Actors/PlayerActor/ChargeBarRoot/StageLabel

@onready var _enemy_actor: Node2D = $Actors/EnemyActor
@onready var _enemy_shadow: Sprite2D = $Actors/EnemyActor/Shadow
@onready var _enemy_sprite: Sprite2D = $Actors/EnemyActor/Sprite
@onready var _telegraph_panel: PanelContainer = $Actors/EnemyActor/TelegraphPanel
@onready var _telegraph_label: Label = $Actors/EnemyActor/TelegraphPanel/TelegraphLabel

# HUD nodes
@onready var _player_name_label: Label = $HUD/Root/TopBar/PlayerCard/VBox/NameLabel
@onready var _player_hp_bar: ProgressBar = $HUD/Root/TopBar/PlayerCard/VBox/HPBar
@onready var _player_hp_label: Label = $HUD/Root/TopBar/PlayerCard/VBox/HPLabel
@onready var _player_sp_bar: ProgressBar = $HUD/Root/TopBar/PlayerCard/VBox/SPBar
@onready var _player_status_label: Label = $HUD/Root/TopBar/PlayerCard/VBox/StatusLabel

@onready var _enemy_name_label: Label = $HUD/Root/TopBar/EnemyCard/VBox/NameLabel
@onready var _enemy_hp_bar: ProgressBar = $HUD/Root/TopBar/EnemyCard/VBox/HPBar
@onready var _enemy_hp_label: Label = $HUD/Root/TopBar/EnemyCard/VBox/HPLabel
@onready var _enemy_status_label: Label = $HUD/Root/TopBar/EnemyCard/VBox/StatusLabel

@onready var _banner_label: Label = $HUD/Root/BannerPanel/BannerLabel
@onready var _menu_panel: PanelContainer = $HUD/Root/BottomRow/MenuPanel
@onready var _menu_title_label: Label = $HUD/Root/BottomRow/MenuPanel/VBox/MenuTitle
@onready var _menu_list_box: VBoxContainer = $HUD/Root/BottomRow/MenuPanel/VBox/MenuList
@onready var _info_label: Label = $HUD/Root/BottomRow/InfoPanel/InfoLabel

@onready var _result_overlay: PanelContainer = $HUD/Root/ResultOverlay
@onready var _result_title_label: Label = $HUD/Root/ResultOverlay/VBox/TitleLabel
@onready var _result_detail_label: Label = $HUD/Root/ResultOverlay/VBox/DetailLabel
@onready var _result_prompt_label: Label = $HUD/Root/ResultOverlay/VBox/PromptLabel

# Battle runtime state
var _state: BattleState = BattleState.BATTLE_START
var _state_timer: float = 0.0
var _turn_queue: Array[String] = ["player", "enemy"]
var _turn_index: int = 0
var _enemy_move_cursor: int = 0

var _player_max_hp: int = 50
var _player_hp: int = 50
var _player_max_sp: int = 20
var _player_sp: int = 20
var _enemy_hp: int = 75
var _potions_left: int = 1
var _enemy_name: String = "Slime Sentinel"
var _enemy_staggered: bool = false

# Class-specific Defend stance state (persists until player's next turn)
var _stance_active: bool = false
var _active_stance_type: CharacterData.DefendStanceType = CharacterData.DefendStanceType.REFLEX_BOOST
var _empower_next_active: bool = false
var _ally_cover_ready: bool = false

# Menu state
var _menu_page: MenuPage = MenuPage.ROOT
var _menu_cursor: int = 0
var _menu_entries: Array[Dictionary] = []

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
var _offense_start_pos: Vector2 = PLAYER_HOME
var _offense_target_pos: Vector2 = ENEMY_HOME
var _attack_had_excellent: bool = false

# Enemy attack & 3-grade player defense state
var _active_enemy_move: EnemyMoveData = null
var _lunge_elapsed: float = 0.0
var _lunge_resolved: bool = false
var _in_late_grace: bool = false
var _late_grace_timer: float = 0.0
var _enemy_returning: bool = false
var _enemy_return_timer: float = 0.0
var _enemy_return_start: Vector2 = ENEMY_HOME
var _enemy_hits_remaining: int = 1

var _defense_state: DefenseState = DefenseState.NONE
var _defense_choice: DefenseChoice = DefenseChoice.NONE
var _defense_grade: DefenseGrade = DefenseGrade.MISS
var _defense_pose_timer: float = 0.0
var _lockout_timer: float = 0.0
var _lockout_elapsed: float = 0.0
var _lockout_is_parry: bool = false

# Visual feedback: hitstop, hit flashes, camera shake
var _hitstop_timer: float = 0.0
var _player_flash_timer: float = 0.0
var _enemy_flash_timer: float = 0.0
var _shake_intensity: float = 0.0
var _shake_duration: float = 0.0
var _shake_elapsed: float = 0.0
var _zoom_punch: float = 0.0

# Telemetry for result summary
var _excellent_count: int = 0
var _counter_count: int = 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	if combat_config == null:
		combat_config = CombatConfig.new()
	if active_character == null:
		active_character = CharacterData.new()

	_player_max_hp = active_character.max_hp
	_player_hp = _player_max_hp
	_player_max_sp = active_character.max_sp
	_player_sp = _player_max_sp
	_enemy_hp = enemy_max_hp
	_potions_left = starting_potions

	var encounter: Dictionary = GameState.current_encounter
	if encounter.has("enemy_name") and str(encounter["enemy_name"]) != "":
		_enemy_name = str(encounter["enemy_name"])
	if encounter.has("enemy_hp"):
		enemy_max_hp = int(encounter["enemy_hp"])
		_enemy_hp = enemy_max_hp

	_setup_procedural_sprites()
	_reset_actor_transforms()
	_telegraph_panel.visible = false
	_charge_bar_root.visible = false
	_player_hammer.visible = false
	_player_lockout_label.visible = false
	_player_target_arrow.visible = false
	_result_overlay.visible = false

	_player_name_label.text = "%s [%s]" % [active_character.display_name, active_character.class_tag.capitalize()]
	_enemy_name_label.text = _enemy_name
	_update_status_ui()

	_enter_state(BattleState.BATTLE_START)


func _unhandled_input(event: InputEvent) -> void:
	if _state == BattleState.PLAYER_MENU:
		_handle_menu_input(event)
		return

	if _state == BattleState.VICTORY or _state == BattleState.DEFEAT:
		if event.is_action_pressed("combat_action_a") or event.is_action_pressed("interact"):
			get_viewport().set_input_as_handled()
			var outcome: String = "victory" if _state == BattleState.VICTORY else "defeat"
			GameState.end_battle(outcome)
		return

	if _hitstop_timer > 0.0:
		return

	if _state == BattleState.PLAYER_ACTION_EXEC:
		_handle_offense_input(event)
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
			_menu_panel.visible = false
			_banner_label.text = "BATTLE START! — %s appears!" % _enemy_name
			_info_label.text = "[Z/Space] Confirm / Dodge / Guard   [X/Shift] Hammer / Parry   [Esc/C] Back"
		BattleState.TURN_QUEUE_NEXT:
			_telegraph_panel.visible = false
			_player_target_arrow.visible = false
			_charge_bar_root.visible = false
			_player_hammer.visible = false
			_clear_defense_state()
			_reset_actor_transforms()
		BattleState.PLAYER_MENU:
			# Turn-scoped Defend stances expire at the start of the hero's next turn.
			# EMPOWER_NEXT stays active until the hero spends it on an attack/special.
			_expire_turn_scoped_stances()
			_menu_panel.visible = true
			_menu_page = MenuPage.ROOT
			_menu_cursor = 0
			_rebuild_menu_entries()
			_update_status_ui()
			_banner_label.text = "%s's TURN — Choose an action" % active_character.display_name.to_upper()
		BattleState.PLAYER_ACTION_EXEC:
			_menu_panel.visible = false
			_start_player_attack()
		BattleState.ENEMY_TELEGRAPH:
			_menu_panel.visible = false
			_start_enemy_telegraph()
		BattleState.ENEMY_ATTACK_EXEC:
			_start_enemy_lunge()
		BattleState.RESOLVE_DAMAGE:
			_telegraph_panel.visible = false
			_player_target_arrow.visible = false
			_charge_bar_root.visible = false
			_player_hammer.visible = false
			_update_status_ui()
		BattleState.CHECK_VICTORY_OR_DEFEAT:
			pass
		BattleState.VICTORY:
			_menu_panel.visible = false
			_telegraph_panel.visible = false
			_banner_label.text = "VICTORY!"
			_enemy_sprite.modulate = Color(0.4, 0.4, 0.4, 0.35)
			_show_result_overlay(true)
		BattleState.DEFEAT:
			_menu_panel.visible = false
			_telegraph_panel.visible = false
			_banner_label.text = "DEFEAT..."
			_player_sprite.modulate = Color(0.4, 0.4, 0.4, 0.4)
			_show_result_overlay(false)


func _advance_turn_queue() -> void:
	var actor: String = _turn_queue[_turn_index]
	_turn_index = (_turn_index + 1) % _turn_queue.size()
	if actor == "player":
		_enter_state(BattleState.PLAYER_MENU)
	else:
		_pick_next_enemy_move()
		_enter_state(BattleState.ENEMY_TELEGRAPH)


func _pick_next_enemy_move() -> void:
	if enemy_moves.is_empty():
		return
	# Cycle through REGULAR and SPECIAL first so players experience both tiers immediately.
	if _enemy_move_cursor < enemy_moves.size():
		_active_enemy_move = enemy_moves[_enemy_move_cursor]
		_enemy_move_cursor += 1
	else:
		_active_enemy_move = enemy_moves[_rng.randi_range(0, enemy_moves.size() - 1)]


func _check_battle_outcome() -> void:
	if _enemy_hp <= 0:
		_enter_state(BattleState.VICTORY)
	elif _player_hp <= 0:
		_enter_state(BattleState.DEFEAT)
	else:
		_enter_state(BattleState.TURN_QUEUE_NEXT)


# ==============================================================================
# PLAYER MENU & CLASS-SPECIFIC DEFEND STANCES
# ==============================================================================

func _get_regular_attacks() -> Array[AttackData]:
	var result: Array[AttackData] = []
	for attack: AttackData in player_attacks:
		if attack != null and attack.category == AttackData.AttackCategory.REGULAR:
			result.append(attack)
	return result


func _get_class_specials() -> Array[AttackData]:
	var result: Array[AttackData] = []
	for attack: AttackData in player_attacks:
		if attack == null or attack.category != AttackData.AttackCategory.CLASS_SPECIAL:
			continue
		if attack.required_class_tag == "" or attack.required_class_tag == active_character.class_tag:
			result.append(attack)
	return result


func _rebuild_menu_entries() -> void:
	_menu_entries.clear()
	match _menu_page:
		MenuPage.ROOT:
			_menu_title_label.text = "COMMAND"
			var regular_moves: Array[AttackData] = _get_regular_attacks()
			var special_moves: Array[AttackData] = _get_class_specials()
			_menu_entries.append({
				"label": "Attack",
				"kind": "open_attacks",
				"hint": "Regular Attacks (0 SP, builds SP).",
				"enabled": not regular_moves.is_empty(),
			})
			_menu_entries.append({
				"label": "Special",
				"kind": "open_specials",
				"hint": "%s Class Specials (uses SP)." % active_character.class_tag.capitalize(),
				"enabled": not special_moves.is_empty(),
			})
			_menu_entries.append({
				"label": "Defend: %s" % active_character.defend_stance_label,
				"kind": "defend_stance",
				"hint": _get_stance_description(active_character.defend_stance),
				"enabled": true,
			})
			_menu_entries.append({
				"label": "Item",
				"kind": "open_items",
				"hint": "Use a consumable item from your pack.",
				"enabled": true,
			})

		MenuPage.ATTACK_LIST:
			_menu_title_label.text = "ATTACK (REGULAR)"
			for attack: AttackData in _get_regular_attacks():
				_menu_entries.append({
					"label": "%s (Pow %d)" % [attack.move_name, attack.base_power],
					"kind": "attack",
					"attack": attack,
					"hint": attack.prompt_hint,
					"enabled": true,
				})

		MenuPage.SPECIAL_LIST:
			_menu_title_label.text = "SPECIAL (%s)" % active_character.class_tag.to_upper()
			for attack: AttackData in _get_class_specials():
				var enough_sp: bool = _player_sp >= attack.sp_cost
				var hint_suffix: String = "" if enough_sp else " [Not enough SP!]"
				_menu_entries.append({
					"label": "%s (%d SP | Pow %d)" % [attack.move_name, attack.sp_cost, attack.base_power],
					"kind": "attack",
					"attack": attack,
					"hint": attack.prompt_hint + hint_suffix,
					"enabled": enough_sp,
				})

		MenuPage.ITEM_LIST:
			_menu_title_label.text = "ITEM"
			var can_heal: bool = _potions_left > 0
			_menu_entries.append({
				"label": "Heal Potion (x%d)" % _potions_left,
				"kind": "heal_potion",
				"hint": "Restores %d HP. %s" % [potion_heal_amount, "" if can_heal else "(Empty!)"],
				"enabled": can_heal,
			})

	_menu_cursor = clampi(_menu_cursor, 0, maxi(0, _menu_entries.size() - 1))
	_render_menu_list()


func _render_menu_list() -> void:
	for child: Node in _menu_list_box.get_children():
		child.queue_free()

	for i: int in range(_menu_entries.size()):
		var entry: Dictionary = _menu_entries[i]
		var lbl := Label.new()
		var prefix: String = "> " if i == _menu_cursor else "  "
		lbl.text = prefix + str(entry["label"])
		lbl.add_theme_font_size_override("font_size", 8)
		lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var enabled: bool = bool(entry.get("enabled", true))
		if i == _menu_cursor:
			lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.35, 1.0) if enabled else Color(0.68, 0.50, 0.50, 1.0))
		else:
			lbl.add_theme_color_override("font_color", Color(0.92, 0.94, 1.0, 1.0) if enabled else Color(0.46, 0.48, 0.55, 1.0))
		_menu_list_box.add_child(lbl)

	if _menu_cursor >= 0 and _menu_cursor < _menu_entries.size():
		var hint_text: String = str(_menu_entries[_menu_cursor].get("hint", ""))
		var nav_text: String = "[W/S/Arrows] Move  [Z/Space] Confirm"
		if _menu_page != MenuPage.ROOT:
			nav_text += "  [Esc/C] Back"
		_info_label.text = "%s\n%s" % [hint_text, nav_text]


func _handle_menu_input(event: InputEvent) -> void:
	if event.is_action_pressed("combat_up"):
		get_viewport().set_input_as_handled()
		if not _menu_entries.is_empty():
			_menu_cursor = (_menu_cursor - 1 + _menu_entries.size()) % _menu_entries.size()
			_render_menu_list()
	elif event.is_action_pressed("combat_down"):
		get_viewport().set_input_as_handled()
		if not _menu_entries.is_empty():
			_menu_cursor = (_menu_cursor + 1) % _menu_entries.size()
			_render_menu_list()
	elif event.is_action_pressed("combat_cancel"):
		get_viewport().set_input_as_handled()
		if _menu_page != MenuPage.ROOT:
			_menu_page = MenuPage.ROOT
			_menu_cursor = 0
			_rebuild_menu_entries()
	elif event.is_action_pressed("combat_action_a"):
		get_viewport().set_input_as_handled()
		_confirm_menu_selection()


func _confirm_menu_selection() -> void:
	if _menu_entries.is_empty():
		return
	var entry: Dictionary = _menu_entries[_menu_cursor]
	if not bool(entry.get("enabled", true)):
		_spawn_floating_text(_player_actor.position + Vector2(0, -36), "UNAVAILABLE!", Color(0.90, 0.52, 0.52, 1.0), 8)
		return

	var kind: String = str(entry["kind"])
	match kind:
		"open_attacks":
			_menu_page = MenuPage.ATTACK_LIST
			_menu_cursor = 0
			_rebuild_menu_entries()
		"open_specials":
			_menu_page = MenuPage.SPECIAL_LIST
			_menu_cursor = 0
			_rebuild_menu_entries()
		"open_items":
			_menu_page = MenuPage.ITEM_LIST
			_menu_cursor = 0
			_rebuild_menu_entries()
		"defend_stance":
			_execute_defend_stance()
		"attack":
			_active_attack = entry["attack"] as AttackData
			if _active_attack != null and _active_attack.sp_cost > 0:
				_player_sp = maxi(0, _player_sp - _active_attack.sp_cost)
				_update_status_ui()
			_enter_state(BattleState.PLAYER_ACTION_EXEC)
		"heal_potion":
			_use_heal_potion()


func _execute_defend_stance() -> void:
	_menu_panel.visible = false
	_stance_active = true
	_active_stance_type = active_character.defend_stance

	match active_character.defend_stance:
		CharacterData.DefendStanceType.REFLEX_BOOST:
			var bonus_ms: int = roundi(combat_config.reflex_boost_window_bonus * 1000.0)
			_banner_label.text = "%s enters %s!" % [active_character.display_name, active_character.defend_stance_label]
			_spawn_floating_text(_player_actor.position + Vector2(0, -48), "FOCUS STANCE!", Color(0.45, 0.94, 1.0, 1.0), 10)
			_spawn_floating_text(_player_actor.position + Vector2(0, -32), "+%dms DEFENSE" % bonus_ms, Color(1.0, 0.90, 0.35, 1.0), 8)
		CharacterData.DefendStanceType.SP_BATTERY:
			var before_sp: int = _player_sp
			_player_sp = mini(_player_max_sp, _player_sp + combat_config.sp_battery_regen_amount)
			var gained: int = _player_sp - before_sp
			var dr_pct: int = roundi((1.0 - combat_config.sp_battery_damage_scale) * 100.0)
			_banner_label.text = "%s channels SP Battery! (+%d SP, -%d%% dmg)" % [active_character.display_name, gained, dr_pct]
			_spawn_floating_text(_player_actor.position + Vector2(0, -48), "SP BATTERY!", Color(0.42, 0.78, 1.0, 1.0), 10)
			_spawn_floating_text(_player_actor.position + Vector2(0, -32), "+%d SP" % gained, Color(0.55, 0.92, 1.0, 1.0), 9)
		CharacterData.DefendStanceType.EMPOWER_NEXT:
			_empower_next_active = true
			_banner_label.text = "%s charges momentum! Next attack %.2fx!" % [active_character.display_name, combat_config.empower_next_damage_mult]
			_spawn_floating_text(_player_actor.position + Vector2(0, -48), "EMPOWERED!", Color(1.0, 0.64, 0.24, 1.0), 10)
			_spawn_floating_text(_player_actor.position + Vector2(0, -32), "NEXT %.2fx" % combat_config.empower_next_damage_mult, Color(1.0, 0.88, 0.42, 1.0), 8)
		CharacterData.DefendStanceType.ALLY_COVER:
			_ally_cover_ready = true
			_banner_label.text = "%s raises Ally Cover! (Ready to intercept + guard boost)" % active_character.display_name
			_spawn_floating_text(_player_actor.position + Vector2(0, -48), "ALLY COVER!", Color(0.55, 0.95, 0.65, 1.0), 10)

	_apply_stance_tint()
	_update_status_ui()
	_enter_state(BattleState.RESOLVE_DAMAGE)


func _expire_turn_scoped_stances() -> void:
	if not _stance_active:
		return
	if _active_stance_type != CharacterData.DefendStanceType.EMPOWER_NEXT:
		_stance_active = false
		_ally_cover_ready = false
	elif not _empower_next_active:
		_stance_active = false


func _get_stance_description(stance: CharacterData.DefendStanceType) -> String:
	match stance:
		CharacterData.DefendStanceType.REFLEX_BOOST:
			var bonus_ms: int = roundi(combat_config.reflex_boost_window_bonus * 1000.0)
			return "%s — Widens Dodge, Guard & Parry windows by +%dms until your next turn." % [active_character.defend_stance_label, bonus_ms]
		CharacterData.DefendStanceType.SP_BATTERY:
			var dr_pct: int = roundi((1.0 - combat_config.sp_battery_damage_scale) * 100.0)
			return "%s — Restores +%d SP and reduces incoming damage by %d%% until next turn." % [active_character.defend_stance_label, combat_config.sp_battery_regen_amount, dr_pct]
		CharacterData.DefendStanceType.EMPOWER_NEXT:
			return "%s — Next Attack or Special deals %.2fx damage with a wider Excellent window." % [active_character.defend_stance_label, combat_config.empower_next_damage_mult]
		CharacterData.DefendStanceType.ALLY_COVER:
			var cover_pct: int = roundi((1.0 - combat_config.ally_cover_damage_scale) * 100.0)
			return "%s — Intercepts incoming hits for allies and grants +%d%% bonus guard reduction." % [active_character.defend_stance_label, cover_pct]
		_:
			return active_character.defend_stance_label


func _get_active_stance_badge() -> String:
	if _empower_next_active:
		return "EMPOWERED (NEXT %.2fx)" % combat_config.empower_next_damage_mult
	if not _stance_active:
		return ""
	match _active_stance_type:
		CharacterData.DefendStanceType.REFLEX_BOOST:
			return "FOCUS STANCE (+%dms)" % roundi(combat_config.reflex_boost_window_bonus * 1000.0)
		CharacterData.DefendStanceType.SP_BATTERY:
			return "SP BATTERY (-%d%% DMG)" % roundi((1.0 - combat_config.sp_battery_damage_scale) * 100.0)
		CharacterData.DefendStanceType.ALLY_COVER:
			return "ALLY COVER (GUARD+)"
		_:
			return ""


func _apply_stance_tint() -> void:
	if _stance_active or _empower_next_active:
		_player_sprite.modulate = Color(0.90, 1.08, 1.22, 1.0)
	else:
		_player_sprite.modulate = Color.WHITE


func _use_heal_potion() -> void:
	_potions_left = maxi(0, _potions_left - 1)
	var before: int = _player_hp
	_player_hp = mini(_player_max_hp, _player_hp + potion_heal_amount)
	var healed: int = _player_hp - before
	_menu_panel.visible = false
	_banner_label.text = "Used Heal Potion! Restored %d HP." % healed
	_spawn_floating_text(_player_actor.position + Vector2(0, -38), "+%d HP" % healed, Color(0.40, 1.0, 0.58, 1.0), 10)
	_enter_state(BattleState.RESOLVE_DAMAGE)


# ==============================================================================
# OFFENSE ACTION COMMANDS (TIMED_STRIKE & CHARGE_RELEASE)
# ==============================================================================

func _get_offense_excellent_window() -> float:
	if _active_attack == null:
		return 0.0
	var timing_scale: float = maxf(0.25, GameState.difficulty_timing_scale)
	var empower_bonus: float = combat_config.empower_next_window_bonus if _empower_next_active else 0.0
	return _active_attack.excellent_window * timing_scale + empower_bonus


func _get_offense_good_window() -> float:
	if _active_attack == null:
		return 0.0
	var timing_scale: float = maxf(0.25, GameState.difficulty_timing_scale)
	return _active_attack.good_window * timing_scale


func _start_player_attack() -> void:
	if _active_attack == null:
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
	_offense_start_pos = PLAYER_HOME

	_banner_label.text = "%s — %s" % [_active_attack.move_name.to_upper(), _active_attack.prompt_hint]

	match _active_attack.command_type:
		AttackData.CommandType.TIMED_STRIKE:
			_offense_phase = OffensePhase.APPROACH
			_offense_target_pos = ENEMY_HOME + Vector2(-6.0, -30.0)
			_info_label.text = "TIMED STRIKE: Press [Z / Space] right as you land on the enemy!"
		AttackData.CommandType.CHARGE_RELEASE:
			_offense_phase = OffensePhase.APPROACH
			_offense_target_pos = ENEMY_HOME + Vector2(-42.0, 0.0)
			_player_hammer.visible = true
			_player_hammer.rotation = -0.3
			_info_label.text = "CHARGE & RELEASE: Hold [X / Shift] and release during the golden PEAK!"
		_:
			_offense_phase = OffensePhase.APPROACH
			_offense_target_pos = ENEMY_HOME + Vector2(-24.0, 0.0)


func _handle_offense_input(event: InputEvent) -> void:
	if _active_attack == null:
		return

	if _active_attack.command_type == AttackData.CommandType.TIMED_STRIKE:
		if not event.is_action_pressed(_active_attack.action_input):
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
				_spawn_floating_text(_player_actor.position + Vector2(0, -40), "EARLY", Color(0.82, 0.62, 0.52, 1.0), 8, 22.0)
		elif _offense_phase == OffensePhase.IMPACT_GRACE:
			_timed_press_recorded = true
			_timed_press_offset = _offense_timer
			_resolve_timed_strike_hit()

	elif _active_attack.command_type == AttackData.CommandType.CHARGE_RELEASE:
		if _offense_phase == OffensePhase.CHARGING and event.is_action_released(_active_attack.action_input):
			get_viewport().set_input_as_handled()
			_release_hammer_charge()


func _process_player_action(delta: float) -> void:
	if _active_attack == null:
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
	match _offense_phase:
		OffensePhase.APPROACH:
			_offense_timer += delta
			var dur: float = maxf(0.05, _active_attack.approach_duration)
			var u: float = clampf(_offense_timer / dur, 0.0, 1.0)
			var ground_pos: Vector2 = _offense_start_pos.lerp(ENEMY_HOME + Vector2(-4.0, 0.0), u)
			var arc_y: float = -66.0 * 4.0 * u * (1.0 - u) - 26.0 * u
			_player_actor.position = ground_pos
			_player_sprite.position = Vector2(0.0, -22.0 + arc_y)
			_update_player_shadow(absf(arc_y))

			var remaining: float = dur - _offense_timer
			if remaining <= eff_good and remaining > 0.0:
				_player_sprite.modulate = Color(1.25, 1.25, 0.85, 1.0)
			else:
				_player_sprite.modulate = Color.WHITE

			if _offense_timer >= dur:
				if _timed_press_recorded or _timed_press_too_early:
					_resolve_timed_strike_hit()
				else:
					_offense_phase = OffensePhase.IMPACT_GRACE
					_offense_timer = 0.0
					_player_sprite.scale = Vector2(2.2, 1.75)

		OffensePhase.IMPACT_GRACE:
			_offense_timer += delta
			if _offense_timer >= eff_good:
				_resolve_timed_strike_hit()

		OffensePhase.BOUNCE:
			_offense_timer += delta
			var dur: float = maxf(0.05, _active_attack.bounce_duration)
			var u: float = clampf(_offense_timer / dur, 0.0, 1.0)
			var arc_y: float = -26.0 - 54.0 * 4.0 * u * (1.0 - u)
			_player_actor.position = ENEMY_HOME + Vector2(-4.0, 0.0)
			_player_sprite.position = Vector2(0.0, -22.0 + arc_y)
			_player_sprite.scale = Vector2(2.0, 2.0)
			_update_player_shadow(absf(arc_y))

			var remaining: float = dur - _offense_timer
			if remaining <= eff_good and remaining > 0.0:
				_player_sprite.modulate = Color(1.25, 1.25, 0.85, 1.0)
			else:
				_player_sprite.modulate = Color.WHITE

			if _offense_timer >= dur:
				if _timed_press_recorded or _timed_press_too_early:
					_resolve_timed_strike_hit()
				else:
					_offense_phase = OffensePhase.IMPACT_GRACE
					_offense_timer = 0.0
					_player_sprite.scale = Vector2(2.2, 1.75)

		OffensePhase.RETURN:
			_offense_timer += delta
			var dur: float = combat_config.player_return_duration
			var u: float = clampf(_offense_timer / dur, 0.0, 1.0)
			_player_actor.position = _offense_start_pos.lerp(PLAYER_HOME, u)
			var arc_y: float = -28.0 * 4.0 * u * (1.0 - u)
			_player_sprite.position = Vector2(0.0, -22.0 + arc_y)
			_player_sprite.scale = Vector2(2.0, 2.0)
			_player_sprite.modulate = Color.WHITE
			_update_player_shadow(absf(arc_y))
			if _offense_timer >= dur:
				_finish_player_attack_turn()


func _resolve_timed_strike_hit() -> void:
	_player_sprite.scale = Vector2(2.0, 2.0)
	_player_sprite.modulate = Color.WHITE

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
		var shake_mult: float = 1.25 if _active_attack.category == AttackData.AttackCategory.CLASS_SPECIAL else 1.0
		_trigger_camera_shake(combat_config.camera_shake_strength * shake_mult, combat_config.camera_shake_duration, combat_config.camera_zoom_punch)
	elif _timed_press_recorded and abs_offset <= eff_good:
		multiplier = combat_config.timed_strike_good_mult
		rating_text = "GOOD!"
		rating_color = Color(0.45, 0.94, 0.56, 1.0)
		hitstop = combat_config.hitstop_good
		_trigger_camera_shake(combat_config.camera_shake_strength * 0.5, combat_config.camera_shake_duration * 0.65, combat_config.camera_zoom_punch * 0.4)

	var dmg: int = _apply_damage_to_enemy(_active_attack.base_power, multiplier)
	_spawn_floating_text(ENEMY_HOME + Vector2(0, -56), rating_text, rating_color, 11)
	_spawn_floating_text(ENEMY_HOME + Vector2(18, -34), "-%d" % dmg, Color(1.0, 0.42, 0.36, 1.0), 10)
	if hitstop > 0.0:
		_hitstop_timer = hitstop

	if is_excellent and _current_chain_hit < _active_attack.max_chain_hits and _enemy_hp > 0:
		_current_chain_hit += 1
		_timed_press_recorded = false
		_timed_press_offset = 999.0
		_timed_press_too_early = false
		_offense_phase = OffensePhase.BOUNCE
		_offense_timer = 0.0
		_banner_label.text = "BOUNCE CHAIN (%d/%d)! Press [Z / Space] on impact!" % [_current_chain_hit, _active_attack.max_chain_hits]
	else:
		_offense_phase = OffensePhase.RETURN
		_offense_timer = 0.0
		_offense_start_pos = _player_actor.position


func _get_effective_charge_peak_duration() -> float:
	if _active_attack == null:
		return 0.0
	var timing_scale: float = maxf(0.25, GameState.difficulty_timing_scale)
	var empower_bonus: float = combat_config.empower_next_window_bonus if _empower_next_active else 0.0
	return _active_attack.charge_peak_duration * timing_scale + empower_bonus


func _process_charge_release(delta: float) -> void:
	match _offense_phase:
		OffensePhase.APPROACH:
			_offense_timer += delta
			var dur: float = maxf(0.05, _active_attack.approach_duration)
			var u: float = clampf(_offense_timer / dur, 0.0, 1.0)
			_player_actor.position = _offense_start_pos.lerp(_offense_target_pos, u)
			if _offense_timer >= dur:
				_offense_timer = 0.0
				_charge_elapsed = 0.0
				_setup_charge_bar_visuals()
				if Input.is_action_pressed(_active_attack.action_input):
					_offense_phase = OffensePhase.CHARGING
				else:
					_offense_phase = OffensePhase.WAIT_CHARGE_HOLD
					_charge_stage_label.text = "HOLD [X/Shift]!"

		OffensePhase.WAIT_CHARGE_HOLD:
			_offense_timer += delta
			if Input.is_action_pressed(_active_attack.action_input):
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
				_player_sprite.scale = Vector2(lerpf(2.0, 1.85, t), lerpf(2.0, 2.12, t))
				_player_sprite.modulate = Color(0.85, 0.96, 1.15, 1.0)
				_player_hammer.rotation = lerpf(-0.4, -1.25, t)
				_charge_stage_label.text = "CHARGING..."
				_charge_stage_label.add_theme_color_override("font_color", Color(0.68, 0.88, 1.0, 1.0))
			elif _charge_elapsed < peak_end:
				_player_sprite.scale = Vector2(2.35, 2.25)
				_player_sprite.modulate = Color(1.5, 1.35, 0.45, 1.0)
				_player_hammer.rotation = -1.65
				_charge_stage_label.text = "PEAK! RELEASE!"
				_charge_stage_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.25, 1.0))
			else:
				var jitter_x: float = sin(_charge_elapsed * 65.0) * 2.5
				_player_sprite.position = Vector2(jitter_x, -22.0)
				_player_sprite.scale = Vector2(2.1, 1.9)
				_player_sprite.modulate = Color(1.35, 0.45, 0.45, 1.0)
				_player_hammer.rotation = -1.9 + sin(_charge_elapsed * 55.0) * 0.2
				_charge_stage_label.text = "OVERCHARGE!"
				_charge_stage_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35, 1.0))

			if not Input.is_action_pressed(_active_attack.action_input):
				_release_hammer_charge()
			elif _charge_elapsed >= max_charge:
				_pending_hammer_rating = "miss"
				_begin_hammer_swing()

		OffensePhase.SWING:
			_offense_timer += delta
			var dur: float = combat_config.hammer_swing_duration
			var u: float = clampf(_offense_timer / dur, 0.0, 1.0)
			if _pending_hammer_rating == "miss":
				_player_hammer.rotation = lerpf(-1.6, 0.45, u)
				_player_sprite.position = Vector2(lerpf(0.0, 6.0, u), -20.0)
			else:
				_player_hammer.rotation = lerpf(-1.6, 1.25, u)
			if _offense_timer >= dur:
				_resolve_hammer_hit()

		OffensePhase.RETURN:
			_offense_timer += delta
			var dur: float = combat_config.player_return_duration
			var u: float = clampf(_offense_timer / dur, 0.0, 1.0)
			_player_actor.position = _offense_start_pos.lerp(PLAYER_HOME, u)
			_player_sprite.position = Vector2(0.0, -22.0)
			_player_sprite.scale = Vector2(2.0, 2.0)
			_player_sprite.modulate = Color.WHITE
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
	_charge_bar_root.visible = false
	_player_sprite.position = Vector2(0.0, -22.0)
	_player_sprite.scale = Vector2(2.0, 2.0)
	_player_sprite.modulate = Color.WHITE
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
			_spawn_floating_text(_player_actor.position + Vector2(0, -48), "STUMBLE!", Color(0.95, 0.55, 0.45, 1.0), 8, 20.0)

	var dmg: int = _apply_damage_to_enemy(_active_attack.base_power, multiplier)
	if applied_stagger:
		_enemy_staggered = true
		_update_status_ui()
		_spawn_floating_text(ENEMY_HOME + Vector2(0, -72), "ARMOR BREAK!", Color(1.0, 0.65, 0.20, 1.0), 8, 22.0)

	_spawn_floating_text(ENEMY_HOME + Vector2(0, -56), rating_text, rating_color, 11)
	_spawn_floating_text(ENEMY_HOME + Vector2(18, -34), "-%d" % dmg, Color(1.0, 0.42, 0.36, 1.0), 10)
	if hitstop > 0.0:
		_hitstop_timer = hitstop

	_player_hammer.visible = false
	_offense_phase = OffensePhase.RETURN
	_offense_timer = 0.0
	_offense_start_pos = _player_actor.position


func _finish_player_attack_turn() -> void:
	# Regular attacks regenerate SP
	if _active_attack != null and _active_attack.category == AttackData.AttackCategory.REGULAR and _active_attack.sp_gain > 0:
		var bonus_sp: int = 1 if _attack_had_excellent else 0
		var before_sp: int = _player_sp
		_player_sp = mini(_player_max_sp, _player_sp + _active_attack.sp_gain + bonus_sp)
		var gained: int = _player_sp - before_sp
		if gained > 0:
			_spawn_floating_text(PLAYER_HOME + Vector2(0, -44), "+%d SP" % gained, Color(0.45, 0.85, 1.0, 1.0), 8, 22.0)

	# Consume EMPOWER_NEXT once the empowered attack finishes
	if _empower_next_active:
		_empower_next_active = false
		if _active_stance_type == CharacterData.DefendStanceType.EMPOWER_NEXT:
			_stance_active = false

	_reset_actor_transforms()
	_enter_state(BattleState.RESOLVE_DAMAGE)


func _setup_charge_bar_visuals() -> void:
	_charge_bar_root.visible = true
	var bar_w: float = 52.0
	var low_end: float = _active_attack.charge_low_duration
	var peak_dur: float = _get_effective_charge_peak_duration()
	var peak_end: float = low_end + peak_dur
	var total: float = maxf(0.1, peak_end + _active_attack.charge_overcharge_grace)
	var peak_start_x: float = (low_end / total) * bar_w
	var peak_w: float = (peak_dur / total) * bar_w
	_charge_bar_peak.position = Vector2(-26.0 + peak_start_x, -3.0)
	_charge_bar_peak.size = Vector2(maxf(4.0, peak_w), 6.0)
	_charge_bar_fill.size = Vector2(0.0, 6.0)


func _update_charge_bar_progress(elapsed: float, low_end: float, peak_end: float, total: float) -> void:
	var bar_w: float = 52.0
	var frac: float = clampf(elapsed / maxf(0.1, total), 0.0, 1.0)
	_charge_bar_fill.size = Vector2(bar_w * frac, 6.0)
	if elapsed < low_end:
		_charge_bar_fill.color = Color(0.28, 0.76, 0.96, 1.0)
	elif elapsed < peak_end:
		_charge_bar_fill.color = Color(1.0, 0.90, 0.22, 1.0)
	else:
		_charge_bar_fill.color = Color(0.96, 0.24, 0.24, 1.0)


# ==============================================================================
# ENEMY TURN & 3-GRADE RISK/REWARD ACTIVE DEFENSE
# ==============================================================================

func _get_defense_windows(is_parry: bool) -> Vector2:
	var diff_scale: float = maxf(0.25, GameState.difficulty_timing_scale)
	var stance_bonus: float = 0.0
	if _stance_active and _active_stance_type == CharacterData.DefendStanceType.REFLEX_BOOST:
		stance_bonus = combat_config.reflex_boost_window_bonus
	if is_parry:
		return Vector2(
			combat_config.parry_perfect_window * diff_scale + stance_bonus,
			combat_config.parry_good_window * diff_scale + stance_bonus
		)
	return Vector2(
		combat_config.dodge_perfect_window * diff_scale + stance_bonus,
		combat_config.dodge_good_window * diff_scale + stance_bonus
	)


func _start_enemy_telegraph() -> void:
	if _active_enemy_move == null:
		_enter_state(BattleState.RESOLVE_DAMAGE)
		return

	_clear_defense_state()
	_enemy_hits_remaining = maxi(1, _active_enemy_move.hit_count)
	_player_target_arrow.visible = true
	_telegraph_panel.visible = true
	_telegraph_label.text = _active_enemy_move.telegraph_label
	_telegraph_label.add_theme_color_override("font_color", _active_enemy_move.telegraph_color)

	_banner_label.text = "%s prepares %s!" % [_enemy_name, _active_enemy_move.move_name]
	if _active_enemy_move.attack_tier == EnemyMoveData.AttackTier.SPECIAL:
		_info_label.text = "SPECIAL INCOMING!  [Z/Space] Timed Guard (Safer)   |   [X/Shift] Parry (Stricter + Counter!)"
	else:
		_info_label.text = "ATTACK INCOMING!  [Z/Space] Dodge (Safer)   |   [X/Shift] Parry (Stricter + Counter!)"


func _process_enemy_telegraph(delta: float) -> void:
	_state_timer += delta
	var dur: float = maxf(0.1, _active_enemy_move.telegraph_duration)
	var u: float = clampf(_state_timer / dur, 0.0, 1.0)

	_player_target_arrow.position = Vector2(0.0, -56.0 + sin(_state_timer * 18.0) * 3.0)

	var flash_pulse: float = 0.5 + 0.5 * sin(_state_timer * 26.0)
	_enemy_sprite.modulate = Color.WHITE.lerp(_active_enemy_move.telegraph_color * 1.45, flash_pulse)

	if _active_enemy_move.attack_tier == EnemyMoveData.AttackTier.REGULAR:
		_enemy_sprite.scale = Vector2(lerpf(2.0, 2.30, u), lerpf(2.0, 1.65, u))
		_enemy_actor.position = ENEMY_HOME + Vector2(lerpf(0.0, 12.0, u), 0.0)
	else:
		# Dramatic charge-up pulse for SPECIAL / BOSS_DUO_TRIO
		_enemy_sprite.scale = Vector2(lerpf(2.0, 2.40, u), lerpf(2.0, 2.35, u))
		_enemy_actor.position = ENEMY_HOME + Vector2(lerpf(0.0, 20.0, u), sin(_state_timer * 42.0) * 1.5)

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
	_enemy_sprite.scale = Vector2(2.0, 2.0)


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
	if _active_enemy_move == null or _enemy_returning or _lunge_resolved:
		return

	var pressed_a: bool = event.is_action_pressed("combat_action_a")
	var pressed_b: bool = event.is_action_pressed("combat_action_b")
	if not pressed_a and not pressed_b:
		return

	get_viewport().set_input_as_handled()

	# Ignore both buttons completely while in recovery fatigue lockout or already in an active defense pose
	if _lockout_timer > 0.0 or _defense_state != DefenseState.NONE:
		return

	var is_parry: bool = pressed_b
	var windows: Vector2 = _get_defense_windows(is_parry)
	var perfect_w: float = windows.x
	var good_w: float = windows.y

	var t_to_impact: float = _get_time_until_enemy_impact()
	var abs_dt: float = absf(t_to_impact)

	# Pressed earlier than the Good window -> whiff motion + recovery fatigue lockout!
	if t_to_impact > good_w:
		_trigger_whiff_lockout(is_parry)
		return

	# Pressed during late grace, outside this action's Good window -> MISS
	if _in_late_grace and abs_dt > good_w:
		_defense_choice = DefenseChoice.PARRY if is_parry else DefenseChoice.DODGE_OR_GUARD
		_defense_grade = DefenseGrade.MISS
		_resolve_enemy_impact()
		return

	# Valid timed input inside Perfect or Good window!
	_defense_choice = DefenseChoice.PARRY if is_parry else DefenseChoice.DODGE_OR_GUARD
	_defense_grade = DefenseGrade.PERFECT if abs_dt <= perfect_w else DefenseGrade.GOOD
	_defense_state = DefenseState.ACTIVE_POSE
	_defense_pose_timer = 0.0
	_apply_defense_pose_visual()

	if _in_late_grace:
		_resolve_enemy_impact()


func _apply_defense_pose_visual() -> void:
	if _defense_choice == DefenseChoice.PARRY:
		_player_hammer.visible = true
		_player_hammer.rotation = -0.85
		_player_sprite.modulate = Color(1.15, 1.25, 1.55, 1.0)
	elif _active_enemy_move != null and _active_enemy_move.attack_tier == EnemyMoveData.AttackTier.SPECIAL:
		# Timed Guard stance (braced on ground — cannot dodge SPECIAL)
		_player_sprite.scale = Vector2(2.15, 1.80)
		_player_sprite.modulate = Color(0.70, 0.95, 1.35, 1.0)
	else:
		# Agile Dodge hop pose on REGULAR
		_player_sprite.scale = Vector2(1.85, 2.20)
		_player_sprite.modulate = Color(0.85, 1.25, 1.15, 1.0)


func _trigger_whiff_lockout(is_parry: bool) -> void:
	_defense_state = DefenseState.LOCKOUT
	_defense_choice = DefenseChoice.NONE
	_defense_grade = DefenseGrade.MISS
	_lockout_is_parry = is_parry
	_lockout_elapsed = 0.0
	_lockout_timer = combat_config.parry_whiff_lockout if is_parry else combat_config.dodge_whiff_lockout

	_player_lockout_label.text = "TIRED"
	_player_lockout_label.visible = true
	if is_parry:
		_player_hammer.visible = true
		_player_hammer.rotation = -0.85
	else:
		_player_hammer.visible = false
	_apply_lockout_fatigue_visual(true)
	_spawn_floating_text(_player_actor.position + Vector2(0, -48), "TOO EARLY!", Color(0.95, 0.62, 0.42, 1.0), 8, 22.0)


func _apply_lockout_fatigue_visual(in_whiff_motion: bool = false) -> void:
	if _player_flash_timer <= 0.0:
		_player_sprite.modulate = Color(0.50, 0.50, 0.58, 1.0)
	if not in_whiff_motion:
		_player_sprite.scale = Vector2(2.16, 1.72)
		_player_sprite.position = Vector2(2.0, -19.0)


func _end_lockout_recovery() -> void:
	_defense_state = DefenseState.NONE
	_lockout_timer = 0.0
	_lockout_elapsed = 0.0
	_lockout_is_parry = false
	_player_lockout_label.visible = false
	_player_hammer.visible = false
	_player_sprite.position = Vector2(0.0, -22.0)
	_player_sprite.scale = Vector2(2.0, 2.0)
	_update_player_shadow(0.0)
	if _player_flash_timer <= 0.0:
		_apply_stance_tint()


func _process_defense_timers(delta: float) -> void:
	match _defense_state:
		DefenseState.ACTIVE_POSE:
			_defense_pose_timer += delta
			# Animate Dodge hop arc on REGULAR + Dodge
			if (
				_defense_choice == DefenseChoice.DODGE_OR_GUARD
				and _active_enemy_move != null
				and _active_enemy_move.attack_tier == EnemyMoveData.AttackTier.REGULAR
			):
				var hop_u: float = clampf(_defense_pose_timer / maxf(0.05, combat_config.dodge_hop_duration), 0.0, 1.0)
				var jump_h: float = combat_config.dodge_hop_height * 4.0 * hop_u * (1.0 - hop_u)
				_player_sprite.position = Vector2(0.0, -22.0 - jump_h)
				_update_player_shadow(jump_h)
		DefenseState.LOCKOUT:
			_lockout_elapsed += delta
			_lockout_timer = maxf(0.0, _lockout_timer - delta)
			var whiff_dur: float = maxf(0.02, combat_config.whiff_motion_duration)
			if _lockout_timer <= 0.0:
				_end_lockout_recovery()
			elif _lockout_elapsed < whiff_dur:
				var whiff_u: float = clampf(_lockout_elapsed / whiff_dur, 0.0, 1.0)
				if _lockout_is_parry:
					_player_hammer.visible = true
					_player_hammer.rotation = lerpf(-0.85, 0.95, whiff_u)
					_player_sprite.position = Vector2(lerpf(0.0, 4.0, whiff_u), -21.0)
					_player_sprite.scale = Vector2(2.06, 1.88)
				elif _active_enemy_move != null and _active_enemy_move.attack_tier == EnemyMoveData.AttackTier.REGULAR:
					var hop_h: float = (combat_config.dodge_hop_height * 0.42) * 4.0 * whiff_u * (1.0 - whiff_u)
					_player_sprite.position = Vector2(0.0, -22.0 - hop_h)
					_player_sprite.scale = Vector2(lerpf(1.88, 2.12, whiff_u), lerpf(2.12, 1.82, whiff_u))
					_update_player_shadow(hop_h)
				else:
					_player_sprite.position = Vector2(0.0, -20.0)
					_player_sprite.scale = Vector2(2.12, 1.84)
				_apply_lockout_fatigue_visual(true)
			else:
				_player_hammer.visible = false
				_update_player_shadow(0.0)
				_apply_lockout_fatigue_visual(false)
		DefenseState.NONE:
			pass


func _process_enemy_attack(delta: float) -> void:
	if _enemy_returning:
		_enemy_return_timer += delta
		var return_dur: float = combat_config.enemy_return_duration
		var return_u: float = clampf(_enemy_return_timer / return_dur, 0.0, 1.0)
		_enemy_actor.position = _enemy_return_start.lerp(ENEMY_HOME, return_u)
		_enemy_sprite.position = Vector2(0.0, -22.0)
		_enemy_sprite.rotation = 0.0
		if _enemy_return_timer >= return_dur:
			_enemy_actor.position = ENEMY_HOME
			_enemy_hits_remaining -= 1
			if _enemy_hits_remaining > 0 and _enemy_hp > 0 and _player_hp > 0:
				_clear_defense_state()
				_start_enemy_lunge()
			else:
				_enter_state(BattleState.RESOLVE_DAMAGE)
		return

	if _in_late_grace:
		_late_grace_timer += delta
		var dodge_w: Vector2 = _get_defense_windows(false)
		var parry_w: Vector2 = _get_defense_windows(true)
		var max_late_window: float = maxf(dodge_w.y, parry_w.y)
		if _late_grace_timer >= max_late_window:
			_in_late_grace = false
			_resolve_enemy_impact()
		return

	_lunge_elapsed += delta
	var dur: float = maxf(0.08, _active_enemy_move.lunge_duration)
	var lunge_u: float = clampf(_lunge_elapsed / dur, 0.0, 1.0)

	var impact_pos: Vector2 = PLAYER_HOME + Vector2(28.0, 0.0)
	if _active_enemy_move.attack_tier == EnemyMoveData.AttackTier.REGULAR:
		impact_pos = PLAYER_HOME + Vector2(10.0, 2.0)
		_enemy_sprite.scale = Vector2(2.25, 1.72)
	else:
		_enemy_sprite.scale = Vector2(2.35, 2.15)
		_enemy_sprite.modulate = Color.WHITE.lerp(_active_enemy_move.telegraph_color * 1.2, 0.45)

	_enemy_actor.position = ENEMY_HOME.lerp(impact_pos, lunge_u)

	if _lunge_elapsed >= dur and not _lunge_resolved:
		# If player hasn't pressed yet and isn't locked out, enter symmetric post-impact grace window
		if _defense_state == DefenseState.NONE and _lockout_timer <= 0.0:
			_in_late_grace = true
			_late_grace_timer = 0.0
		else:
			_resolve_enemy_impact()


func _resolve_enemy_impact() -> void:
	if _lunge_resolved:
		return
	_lunge_resolved = true
	_in_late_grace = false
	_telegraph_panel.visible = false
	_player_target_arrow.visible = false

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
				# REGULAR + Dodge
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
				# SPECIAL + Timed Guard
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
			_player_hammer.visible = true
			_player_hammer.rotation = 0.95
			if not is_special:
				# REGULAR + Parry (stricter, chip + Full/Light Counter)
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
				# SPECIAL + Parry (stricter, chip + Full/Light Counter)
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

	# Apply stance bonus damage reduction if SP_BATTERY or ALLY_COVER is active
	var remaining_ratio: float = clampf(1.0 - reduction, 0.0, 1.0)
	if remaining_ratio > 0.0 and _stance_active:
		if _active_stance_type == CharacterData.DefendStanceType.SP_BATTERY:
			remaining_ratio *= combat_config.sp_battery_damage_scale
		elif _active_stance_type == CharacterData.DefendStanceType.ALLY_COVER:
			remaining_ratio *= combat_config.ally_cover_damage_scale

	var final_player_dmg: int = 0
	if remaining_ratio > 0.0:
		final_player_dmg = maxi(1, roundi(raw_dmg * remaining_ratio))

	if final_player_dmg > 0:
		_player_hp = maxi(0, _player_hp - final_player_dmg)
		_player_flash_timer = 0.16
		_spawn_floating_text(_player_actor.position + Vector2(-18, -32), "-%d" % final_player_dmg, Color(1.0, 0.38, 0.38, 1.0), 10)
	else:
		_spawn_floating_text(_player_actor.position + Vector2(-16, -32), "0", Color(0.55, 1.0, 0.78, 1.0), 9)

	_spawn_floating_text(_player_actor.position + Vector2(0, -56), label_text, label_color, 11)

	# Execute Parry Counter damage back to enemy
	if counter_mult > 0.0:
		var counter_dmg: int = maxi(1, roundi(float(_active_enemy_move.base_power) * counter_mult))
		_enemy_hp = maxi(0, _enemy_hp - counter_dmg)
		_enemy_flash_timer = 0.18
		_counter_count += 1
		_spawn_floating_text(_enemy_actor.position + Vector2(0, -40), "-%d" % counter_dmg, Color(1.0, 0.85, 0.30, 1.0), 10)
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
	_enemy_sprite.scale = Vector2(2.0, 2.0)
	_enemy_sprite.modulate = Color.WHITE


func _apply_damage_to_enemy(base_power: int, multiplier: float) -> int:
	var stagger_bonus: float = combat_config.armor_break_damage_mult if _enemy_staggered else 1.0
	var empower_bonus: float = combat_config.empower_next_damage_mult if _empower_next_active else 1.0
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
	_player_hp_bar.max_value = _player_max_hp
	_player_hp_bar.value = _player_hp
	_player_sp_bar.max_value = _player_max_sp
	_player_sp_bar.value = _player_sp
	_player_hp_label.text = "HP %d/%d   SP %d/%d" % [_player_hp, _player_max_hp, _player_sp, _player_max_sp]

	var stance_badge: String = _get_active_stance_badge()
	_player_status_label.text = stance_badge
	_player_status_label.visible = stance_badge != ""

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
		_result_detail_label.text = "You fell in battle. Returning to hub with full health."
	_result_prompt_label.text = "Press [Z / Space / E] to return to Hub"


func _clear_defense_state() -> void:
	_defense_state = DefenseState.NONE
	_defense_choice = DefenseChoice.NONE
	_defense_grade = DefenseGrade.MISS
	_defense_pose_timer = 0.0
	_lockout_timer = 0.0
	_lockout_elapsed = 0.0
	_lockout_is_parry = false
	_player_lockout_label.visible = false
	_player_hammer.visible = false
	_player_sprite.position = Vector2(0.0, -22.0)
	_player_sprite.scale = Vector2(2.0, 2.0)
	_update_player_shadow(0.0)
	_apply_stance_tint()


func _reset_actor_transforms() -> void:
	_player_actor.position = PLAYER_HOME
	_player_sprite.position = Vector2(0.0, -22.0)
	_player_sprite.scale = Vector2(2.0, 2.0)
	_apply_stance_tint()
	_update_player_shadow(0.0)

	_enemy_actor.position = ENEMY_HOME
	_enemy_sprite.position = Vector2(0.0, -22.0)
	_enemy_sprite.scale = Vector2(2.0, 2.0)
	_enemy_sprite.modulate = Color.WHITE


func _idle_bob_actors(_delta: float) -> void:
	var t: float = Time.get_ticks_msec() * 0.0045
	_player_sprite.position = Vector2(0.0, -22.0 + sin(t) * 1.2)
	_enemy_sprite.position = Vector2(0.0, -22.0 + sin(t + 1.6) * 1.5)


func _update_player_shadow(height: float) -> void:
	var s: float = clampf(1.0 - (height / 140.0), 0.45, 1.0)
	_player_shadow.scale = Vector2(s, s)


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
			_camera.position = CAMERA_BASE_POS + Vector2(ox, oy)
		else:
			_shake_duration = 0.0
			_shake_intensity = 0.0
			_camera.position = CAMERA_BASE_POS

	if _zoom_punch > 0.001:
		_zoom_punch = maxf(0.0, _zoom_punch - delta * 0.35)
		var z: float = 1.0 + _zoom_punch
		_camera.zoom = Vector2(z, z)
	else:
		_camera.zoom = Vector2.ONE


func _update_hit_flashes(delta: float) -> void:
	if _player_flash_timer > 0.0:
		_player_flash_timer = maxf(0.0, _player_flash_timer - delta)
		if _player_flash_timer > 0.0:
			_player_sprite.modulate = Color(1.8, 0.55, 0.55, 1.0)
		elif _defense_state == DefenseState.LOCKOUT and _state != BattleState.DEFEAT:
			_apply_lockout_fatigue_visual(_lockout_elapsed < combat_config.whiff_motion_duration)
		elif _state != BattleState.DEFEAT:
			_apply_stance_tint()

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


func _setup_procedural_sprites() -> void:
	_player_sprite.texture = _create_player_texture()
	_enemy_sprite.texture = _create_enemy_texture()
	_player_hammer.texture = _create_hammer_texture()
	_player_target_arrow.texture = _create_target_arrow_texture()
	var shadow_tex: ImageTexture = _create_shadow_texture()
	_player_shadow.texture = shadow_tex
	_enemy_shadow.texture = shadow_tex


func _create_shadow_texture() -> ImageTexture:
	var w: int = 34
	var h: int = 10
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


func _create_player_texture() -> ImageTexture:
	var img := Image.create(16, 22, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	# Dark outline
	img.fill_rect(Rect2i(3, 1, 10, 8), Color(0.09, 0.14, 0.20, 1.0))
	img.fill_rect(Rect2i(2, 8, 12, 11), Color(0.09, 0.14, 0.20, 1.0))
	# Hair & head
	img.fill_rect(Rect2i(4, 2, 8, 3), Color(0.16, 0.24, 0.38, 1.0))
	img.fill_rect(Rect2i(4, 5, 8, 4), Color(0.95, 0.80, 0.66, 1.0))
	# Eyes facing right
	img.fill_rect(Rect2i(8, 6, 1, 2), Color(0.10, 0.12, 0.18, 1.0))
	img.fill_rect(Rect2i(11, 6, 1, 2), Color(0.10, 0.12, 0.18, 1.0))
	# Cyan tunic & gold belt
	img.fill_rect(Rect2i(3, 9, 10, 7), Color(0.18, 0.76, 0.84, 1.0))
	img.fill_rect(Rect2i(4, 9, 8, 2), Color(0.45, 0.92, 0.96, 1.0))
	img.fill_rect(Rect2i(3, 14, 10, 1), Color(0.95, 0.82, 0.38, 1.0))
	# Boots
	img.fill_rect(Rect2i(4, 16, 3, 3), Color(0.22, 0.20, 0.26, 1.0))
	img.fill_rect(Rect2i(9, 16, 3, 3), Color(0.22, 0.20, 0.26, 1.0))
	return ImageTexture.create_from_image(img)


func _create_hammer_texture() -> ImageTexture:
	var img := Image.create(16, 18, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	# Wooden handle
	img.fill_rect(Rect2i(7, 6, 2, 11), Color(0.58, 0.36, 0.18, 1.0))
	# Iron hammer head with gold band
	img.fill_rect(Rect2i(2, 1, 12, 7), Color(0.14, 0.15, 0.20, 1.0))
	img.fill_rect(Rect2i(3, 2, 10, 5), Color(0.65, 0.70, 0.80, 1.0))
	img.fill_rect(Rect2i(7, 2, 2, 5), Color(0.96, 0.80, 0.28, 1.0))
	return ImageTexture.create_from_image(img)


func _create_enemy_texture() -> ImageTexture:
	var img := Image.create(24, 22, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	# Horns
	img.fill_rect(Rect2i(5, 1, 3, 4), Color(0.92, 0.86, 0.72, 1.0))
	img.fill_rect(Rect2i(16, 1, 3, 4), Color(0.92, 0.86, 0.72, 1.0))
	# Dark outline body
	img.fill_rect(Rect2i(3, 5, 18, 15), Color(0.18, 0.06, 0.12, 1.0))
	img.fill_rect(Rect2i(1, 9, 22, 10), Color(0.18, 0.06, 0.12, 1.0))
	# Crimson-violet body fill
	img.fill_rect(Rect2i(4, 6, 16, 13), Color(0.76, 0.20, 0.32, 1.0))
	img.fill_rect(Rect2i(2, 10, 20, 8), Color(0.62, 0.14, 0.28, 1.0))
	# Top highlight
	img.fill_rect(Rect2i(6, 7, 12, 2), Color(0.94, 0.42, 0.50, 1.0))
	# Fierce eyes facing left
	img.fill_rect(Rect2i(5, 10, 3, 3), Color(1.0, 0.94, 0.40, 1.0))
	img.fill_rect(Rect2i(11, 10, 3, 3), Color(1.0, 0.94, 0.40, 1.0))
	img.fill_rect(Rect2i(5, 11, 1, 2), Color(0.14, 0.04, 0.08, 1.0))
	img.fill_rect(Rect2i(11, 11, 1, 2), Color(0.14, 0.04, 0.08, 1.0))
	# Mouth
	img.fill_rect(Rect2i(6, 15, 7, 2), Color(0.18, 0.04, 0.08, 1.0))
	return ImageTexture.create_from_image(img)


func _create_target_arrow_texture() -> ImageTexture:
	var img := Image.create(12, 10, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for row: int in range(6):
		var start_x: int = row
		var width: int = 12 - row * 2
		if width > 0:
			img.fill_rect(Rect2i(start_x, row + 2, width, 1), Color(1.0, 0.88, 0.24, 1.0))
	return ImageTexture.create_from_image(img)

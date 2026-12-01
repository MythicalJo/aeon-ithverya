extends CharacterBody2D

## Overworld placeholder enemy (16x32 solo-dev scale, CharacterBody2D).
## Reads patrol/chase/leash speeds and radii from OverworldConfig.
## Supports PATROL (editable Marker2D waypoints), CHASE (with compact `!` alert),
## RETURN (leash back to home), and STUNNED (post-escape blink + disabled hitbox).

enum AIState {
	PATROL,
	CHASE,
	RETURN,
	STUNNED,
}

@export var encounter_id: String = "hub_slime_sentinel_01"
@export var encounter_data: EncounterData = null
@export var label_override: String = ""
@export var enemy_name: String = "Slime Sentinel"
@export var enemy_hp: int = 95
@export_range(1, 999, 1) var enemy_pow: int = 11
@export_range(1, 999, 1) var enemy_def: int = 10
@export_range(1, 999, 1) var enemy_speed: int = 11
@export_range(1, 999, 1) var enemy_luck: int = 9
@export var can_escape: bool = true
@export_range(0.1, 5.0, 0.1) var encounter_escape_multiplier: float = 1.0

@export_group("Overworld AI")
@export var overworld_config: OverworldConfig = preload("res://data/overworld_config.tres")
@export var ai_enabled: bool = true
@export var patrol_waypoint_paths: Array[NodePath] = []
@export_range(0.1, 1.0, 0.05) var reaggro_leash_ratio: float = 0.75

@export_group("Idle Motion")
@export_range(0.0, 8.0, 0.25) var bob_amplitude: float = 1.25
@export_range(0.5, 15.0, 0.5) var bob_speed: float = 4.5

@export_group("Post-Escape Stun")
@export_range(2.0, 30.0, 1.0) var stun_blink_hz: float = 12.0
@export_range(0.1, 1.0, 0.05) var stun_blink_min_alpha: float = 0.25

@onready var _sprite: Sprite2D = $Sprite
@onready var _body_collision: CollisionShape2D = $CollisionShape2D
@onready var _encounter_area: Area2D = $EncounterArea
@onready var _encounter_shape: CollisionShape2D = $EncounterArea/CollisionShape2D
@onready var _tag_label: Label = $TagLabel
@onready var _alert_panel: PanelContainer = $AlertPanel

var ai_state: AIState = AIState.PATROL
var is_stunned: bool = false
var _stun_timer: float = 0.0
var _base_sprite_y: float = -16.0
var _bob_time: float = 0.0
var _home_position: Vector2 = Vector2.ZERO
var _waypoints: Array[Vector2] = []
var _waypoint_index: int = 0
var _patrol_wait_timer: float = 0.0


func _get_display_tag() -> String:
	if not label_override.is_empty():
		return label_override
	if encounter_data != null and not encounter_data.enemy_name.is_empty():
		return encounter_data.enemy_name
	return enemy_name


func _ready() -> void:
	if GameState.is_encounter_defeated(encounter_id):
		queue_free()
		return
	if overworld_config == null:
		overworld_config = OverworldConfig.new()
	if encounter_data != null:
		enemy_name = encounter_data.enemy_name
		enemy_hp = encounter_data.max_hp
		enemy_pow = encounter_data.enemy_pow
		enemy_def = encounter_data.enemy_def
		enemy_speed = encounter_data.enemy_speed
		enemy_luck = encounter_data.enemy_luck
		can_escape = encounter_data.can_escape
		encounter_escape_multiplier = encounter_data.encounter_escape_multiplier

	_home_position = global_position
	_resolve_patrol_waypoints()
	reset_physics_interpolation()

	_sprite.texture = _create_placeholder_texture()
	_base_sprite_y = _sprite.position.y
	_tag_label.text = _get_display_tag()
	if encounter_data != null and encounter_data.is_boss:
		_tag_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.36, 1.0))
	if _alert_panel != null:
		_alert_panel.visible = false

	if _encounter_area != null:
		_encounter_area.body_entered.connect(_on_body_entered)

	var pending_stun: float = GameState.consume_enemy_stun_duration(encounter_id)
	if pending_stun > 0.0:
		apply_stun(pending_stun)


func _resolve_patrol_waypoints() -> void:
	_waypoints.clear()
	for path: NodePath in patrol_waypoint_paths:
		if path.is_empty():
			continue
		var node: Node = get_node_or_null(path)
		if node is Node2D:
			_waypoints.append((node as Node2D).global_position)
	_waypoint_index = 0


func _physics_process(delta: float) -> void:
	if is_stunned or ai_state == AIState.STUNNED:
		velocity = Vector2.ZERO
		_stun_timer = maxf(0.0, _stun_timer - delta)
		var blink_phase: float = sin(_stun_timer * stun_blink_hz * TAU)
		_sprite.modulate.a = 1.0 if blink_phase >= 0.0 else stun_blink_min_alpha
		if _stun_timer <= 0.0:
			_clear_stun()
		return

	_bob_time += delta * bob_speed
	_sprite.position.y = _base_sprite_y + sin(_bob_time) * bob_amplitude

	if not ai_enabled:
		velocity = Vector2.ZERO
		return

	if (
		GameState.is_in_dialogue
		or GameState.is_in_battle
		or GameState.is_in_party_menu
		or GameState.is_paused
	):
		velocity = Vector2.ZERO
		return

	var player: Node2D = get_tree().get_first_node_in_group("player") as Node2D
	var dist_to_player: float = global_position.distance_to(player.global_position) if player != null else INF
	var dist_from_home: float = global_position.distance_to(_home_position)
	var detect_r: float = overworld_config.enemy_detection_radius
	var leash_r: float = overworld_config.enemy_leash_radius
	var arrive_d: float = overworld_config.enemy_waypoint_arrive_distance
	var can_aggro: bool = player != null and GameState.can_trigger_encounter()

	match ai_state:
		AIState.PATROL:
			if _alert_panel != null:
				_alert_panel.visible = false
			if can_aggro and dist_to_player <= detect_r and dist_from_home <= leash_r:
				ai_state = AIState.CHASE
				if _alert_panel != null:
					_alert_panel.visible = true
			else:
				_step_patrol(delta, arrive_d)

		AIState.CHASE:
			if _alert_panel != null:
				_alert_panel.visible = true
			if not can_aggro or dist_from_home > leash_r:
				ai_state = AIState.RETURN
				if _alert_panel != null:
					_alert_panel.visible = false
			else:
				var dir: Vector2 = (player.global_position - global_position).normalized()
				velocity = dir * overworld_config.enemy_chase_speed
				if absf(velocity.x) > 1.0:
					_sprite.flip_h = velocity.x < 0.0
				move_and_slide()

		AIState.RETURN:
			if _alert_panel != null:
				_alert_panel.visible = false
			if can_aggro and dist_to_player <= detect_r and dist_from_home <= leash_r * reaggro_leash_ratio:
				ai_state = AIState.CHASE
				if _alert_panel != null:
					_alert_panel.visible = true
				return
			var to_home: Vector2 = _home_position - global_position
			if to_home.length() <= arrive_d:
				velocity = Vector2.ZERO
				_patrol_wait_timer = overworld_config.enemy_patrol_wait_time
				ai_state = AIState.PATROL
			else:
				velocity = to_home.normalized() * overworld_config.enemy_patrol_speed
				if absf(velocity.x) > 1.0:
					_sprite.flip_h = velocity.x < 0.0
				move_and_slide()


func _step_patrol(delta: float, arrive_d: float) -> void:
	if _waypoints.is_empty():
		velocity = Vector2.ZERO
		return
	if _patrol_wait_timer > 0.0:
		_patrol_wait_timer = maxf(0.0, _patrol_wait_timer - delta)
		velocity = Vector2.ZERO
		return

	var target_wp: Vector2 = _waypoints[_waypoint_index]
	var diff: Vector2 = target_wp - global_position
	if diff.length() <= arrive_d:
		velocity = Vector2.ZERO
		_patrol_wait_timer = overworld_config.enemy_patrol_wait_time
		_waypoint_index = (_waypoint_index + 1) % _waypoints.size()
		return

	velocity = diff.normalized() * overworld_config.enemy_patrol_speed
	if absf(velocity.x) > 1.0:
		_sprite.flip_h = velocity.x < 0.0
	move_and_slide()


func apply_stun(duration: float) -> void:
	if duration <= 0.0:
		return
	is_stunned = true
	ai_state = AIState.STUNNED
	_stun_timer = duration
	velocity = Vector2.ZERO
	if _alert_panel != null:
		_alert_panel.visible = false
	if _encounter_area != null:
		_encounter_area.set_deferred("monitoring", false)
	if _encounter_shape != null:
		_encounter_shape.set_deferred("disabled", true)
	if _body_collision != null:
		_body_collision.set_deferred("disabled", true)
	_tag_label.text = "%s (STUNNED)" % _get_display_tag()


func _clear_stun() -> void:
	is_stunned = false
	ai_state = AIState.PATROL
	_stun_timer = 0.0
	_sprite.modulate.a = 1.0
	_tag_label.text = _get_display_tag()
	if _encounter_area != null:
		_encounter_area.set_deferred("monitoring", true)
	if _encounter_shape != null:
		_encounter_shape.set_deferred("disabled", false)
	if _body_collision != null:
		_body_collision.set_deferred("disabled", false)


func _on_body_entered(body: Node2D) -> void:
	if is_stunned or ai_state == AIState.STUNNED or not body.is_in_group("player"):
		return
	if not GameState.can_trigger_encounter():
		return
	var payload: Dictionary = {
		"encounter_id": encounter_id,
		"enemy_name": encounter_data.enemy_name if encounter_data != null else enemy_name,
		"enemy_hp": encounter_data.max_hp if encounter_data != null else enemy_hp,
		"enemy_pow": encounter_data.enemy_pow if encounter_data != null else enemy_pow,
		"enemy_def": encounter_data.enemy_def if encounter_data != null else enemy_def,
		"enemy_speed": encounter_data.enemy_speed if encounter_data != null else enemy_speed,
		"enemy_luck": encounter_data.enemy_luck if encounter_data != null else enemy_luck,
		"can_escape": encounter_data.can_escape if encounter_data != null else can_escape,
		"encounter_escape_multiplier": encounter_data.encounter_escape_multiplier if encounter_data != null else encounter_escape_multiplier,
		"source": "overworld_contact",
	}
	if encounter_data != null and not encounter_data.resource_path.is_empty():
		payload["encounter_resource_path"] = encounter_data.resource_path
	GameState.start_battle(
		payload,
		body.global_position,
		GameState.current_world_scene,
		true
	)


func _create_placeholder_texture() -> ImageTexture:
	# 16x32 solo-dev enemy sprite anchored at bottom-center (Sprite.position.y = -16)
	var img := Image.create(16, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var body_col: Color = encounter_data.body_color if encounter_data != null else Color(0.76, 0.20, 0.32, 1.0)
	var accent_col: Color = encounter_data.accent_color if encounter_data != null else Color(0.94, 0.42, 0.50, 1.0)
	var eye_col: Color = encounter_data.eye_color if encounter_data != null else Color(1.0, 0.94, 0.40, 1.0)
	var dark_body: Color = body_col.darkened(0.22)
	var is_boss_enemy: bool = encounter_data != null and encounter_data.is_boss

	# Ground shadow
	img.fill_rect(Rect2i(2, 29, 12, 3), Color(0.0, 0.0, 0.0, 0.35))

	# Horns (plus golden boss crown for bosses)
	img.fill_rect(Rect2i(2, 8, 3, 5), Color(0.92, 0.86, 0.72, 1.0))
	img.fill_rect(Rect2i(11, 8, 3, 5), Color(0.92, 0.86, 0.72, 1.0))
	if is_boss_enemy:
		img.fill_rect(Rect2i(5, 5, 6, 6), Color(1.0, 0.84, 0.24, 1.0))
		img.fill_rect(Rect2i(5, 3, 2, 2), Color(1.0, 0.92, 0.48, 1.0))
		img.fill_rect(Rect2i(9, 3, 2, 2), Color(1.0, 0.92, 0.48, 1.0))
		img.fill_rect(Rect2i(7, 7, 2, 2), Color(1.0, 0.32, 0.42, 1.0))

	# Dark outline & body
	img.fill_rect(Rect2i(2, 12, 12, 17), Color(0.18, 0.06, 0.12, 1.0))
	img.fill_rect(Rect2i(1, 15, 14, 12), Color(0.18, 0.06, 0.12, 1.0))
	img.fill_rect(Rect2i(3, 13, 10, 15), body_col)
	img.fill_rect(Rect2i(2, 16, 12, 10), dark_body)
	img.fill_rect(Rect2i(4, 14, 8, 2), accent_col)

	# Glowing eyes
	img.fill_rect(Rect2i(4, 18, 3, 3), eye_col)
	img.fill_rect(Rect2i(9, 18, 3, 3), eye_col)
	img.fill_rect(Rect2i(5, 19, 1, 2), Color(0.14, 0.04, 0.08, 1.0))
	img.fill_rect(Rect2i(10, 19, 1, 2), Color(0.14, 0.04, 0.08, 1.0))

	return ImageTexture.create_from_image(img)

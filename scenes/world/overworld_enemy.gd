extends Area2D

## Overworld placeholder enemy that triggers battle_arena.tscn via GameState on contact.
## Supports post-escape stun cooldown (halts AI/movement, disables hitbox, and blinks).

@export var encounter_id: String = "hub_slime_sentinel_01"
@export var enemy_name: String = "Slime Sentinel"
@export var enemy_hp: int = 75
@export var can_escape: bool = true
@export_range(0.1, 5.0, 0.1) var encounter_escape_multiplier: float = 1.0

@export_group("Idle Motion")
@export_range(0.0, 8.0, 0.5) var bob_amplitude: float = 2.0
@export_range(0.5, 15.0, 0.5) var bob_speed: float = 4.5

@export_group("Post-Escape Stun")
@export_range(2.0, 30.0, 1.0) var stun_blink_hz: float = 12.0
@export_range(0.1, 1.0, 0.05) var stun_blink_min_alpha: float = 0.25

@onready var _sprite: Sprite2D = $Sprite
@onready var _tag_label: Label = $TagLabel
@onready var _collision_shape: CollisionShape2D = $CollisionShape2D

var is_stunned: bool = false
var _stun_timer: float = 0.0
var _base_sprite_y: float = -18.0
var _bob_time: float = 0.0


func _ready() -> void:
	if GameState.is_encounter_defeated(encounter_id):
		queue_free()
		return
	_sprite.texture = _create_placeholder_texture()
	_base_sprite_y = _sprite.position.y
	_tag_label.text = enemy_name
	body_entered.connect(_on_body_entered)

	var pending_stun: float = GameState.consume_enemy_stun_duration(encounter_id)
	if pending_stun > 0.0:
		apply_stun(pending_stun)


func _process(delta: float) -> void:
	if is_stunned:
		_stun_timer = maxf(0.0, _stun_timer - delta)
		var blink_phase: float = sin(_stun_timer * stun_blink_hz * TAU)
		_sprite.modulate.a = 1.0 if blink_phase >= 0.0 else stun_blink_min_alpha
		if _stun_timer <= 0.0:
			_clear_stun()
		return

	_bob_time += delta * bob_speed
	_sprite.position.y = _base_sprite_y + sin(_bob_time) * bob_amplitude


func apply_stun(duration: float) -> void:
	if duration <= 0.0:
		return
	is_stunned = true
	_stun_timer = duration
	set_deferred("monitoring", false)
	if _collision_shape != null:
		_collision_shape.set_deferred("disabled", true)
	_tag_label.text = "%s (STUNNED)" % enemy_name


func _clear_stun() -> void:
	is_stunned = false
	_stun_timer = 0.0
	_sprite.modulate.a = 1.0
	_tag_label.text = enemy_name
	set_deferred("monitoring", true)
	if _collision_shape != null:
		_collision_shape.set_deferred("disabled", false)


func _on_body_entered(body: Node2D) -> void:
	if is_stunned or not body.is_in_group("player"):
		return
	if not GameState.can_trigger_encounter():
		return
	GameState.start_battle(
		{
			"encounter_id": encounter_id,
			"enemy_name": enemy_name,
			"enemy_hp": enemy_hp,
			"can_escape": can_escape,
			"encounter_escape_multiplier": encounter_escape_multiplier,
			"source": "overworld_contact",
		},
		body.global_position,
		GameState.current_world_scene,
		true
	)


func _create_placeholder_texture() -> ImageTexture:
	# 32x36 Eastward-grid enemy sentinel anchored at bottom-center (Sprite.position.y = -18)
	var img := Image.create(32, 36, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	# Ground shadow
	img.fill_rect(Rect2i(4, 31, 24, 5), Color(0.0, 0.0, 0.0, 0.35))

	# Horns
	img.fill_rect(Rect2i(6, 2, 5, 7), Color(0.92, 0.86, 0.72, 1.0))
	img.fill_rect(Rect2i(21, 2, 5, 7), Color(0.92, 0.86, 0.72, 1.0))

	# Dark outline & crimson-violet body
	img.fill_rect(Rect2i(3, 8, 26, 24), Color(0.18, 0.06, 0.12, 1.0))
	img.fill_rect(Rect2i(1, 14, 30, 16), Color(0.18, 0.06, 0.12, 1.0))
	img.fill_rect(Rect2i(5, 10, 22, 20), Color(0.76, 0.20, 0.32, 1.0))
	img.fill_rect(Rect2i(3, 15, 26, 13), Color(0.62, 0.14, 0.28, 1.0))
	img.fill_rect(Rect2i(8, 11, 16, 3), Color(0.94, 0.42, 0.50, 1.0))

	# Glowing yellow eyes
	img.fill_rect(Rect2i(8, 17, 5, 4), Color(1.0, 0.94, 0.40, 1.0))
	img.fill_rect(Rect2i(19, 17, 5, 4), Color(1.0, 0.94, 0.40, 1.0))
	img.fill_rect(Rect2i(10, 18, 2, 3), Color(0.14, 0.04, 0.08, 1.0))
	img.fill_rect(Rect2i(21, 18, 2, 3), Color(0.14, 0.04, 0.08, 1.0))

	return ImageTexture.create_from_image(img)

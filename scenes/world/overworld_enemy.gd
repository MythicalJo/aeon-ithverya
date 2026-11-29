extends Area2D

## Overworld placeholder enemy that triggers battle_arena.tscn via GameState on contact.

@export var encounter_id: String = "hub_slime_sentinel_01"
@export var enemy_name: String = "Slime Sentinel"
@export var enemy_hp: int = 75

@onready var _sprite: Sprite2D = $Sprite
@onready var _tag_label: Label = $TagLabel

var _base_sprite_y: float = -11.0
var _bob_time: float = 0.0


func _ready() -> void:
	if GameState.is_encounter_defeated(encounter_id):
		queue_free()
		return
	_sprite.texture = _create_placeholder_texture()
	_base_sprite_y = _sprite.position.y
	_tag_label.text = enemy_name
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	_bob_time += delta * 4.5
	_sprite.position.y = _base_sprite_y + sin(_bob_time) * 1.4


func _on_body_entered(body: Node2D) -> void:
	if not body.is_in_group("player"):
		return
	if not GameState.can_trigger_encounter():
		return
	GameState.start_battle(
		{
			"encounter_id": encounter_id,
			"enemy_name": enemy_name,
			"enemy_hp": enemy_hp,
			"source": "overworld_contact",
		},
		body.global_position,
		GameState.current_world_scene,
		true
	)


func _create_placeholder_texture() -> ImageTexture:
	var img := Image.create(20, 20, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	# Ground shadow
	img.fill_rect(Rect2i(3, 17, 14, 3), Color(0.0, 0.0, 0.0, 0.35))

	# Horns
	img.fill_rect(Rect2i(4, 1, 3, 4), Color(0.92, 0.86, 0.72, 1.0))
	img.fill_rect(Rect2i(13, 1, 3, 4), Color(0.92, 0.86, 0.72, 1.0))

	# Dark outline & crimson-violet body
	img.fill_rect(Rect2i(2, 5, 16, 13), Color(0.18, 0.06, 0.12, 1.0))
	img.fill_rect(Rect2i(3, 6, 14, 11), Color(0.76, 0.20, 0.32, 1.0))
	img.fill_rect(Rect2i(5, 7, 10, 2), Color(0.94, 0.42, 0.50, 1.0))

	# Glowing yellow eyes
	img.fill_rect(Rect2i(5, 10, 3, 2), Color(1.0, 0.94, 0.40, 1.0))
	img.fill_rect(Rect2i(12, 10, 3, 2), Color(1.0, 0.94, 0.40, 1.0))
	img.fill_rect(Rect2i(6, 10, 1, 2), Color(0.14, 0.04, 0.08, 1.0))
	img.fill_rect(Rect2i(13, 10, 1, 2), Color(0.14, 0.04, 0.08, 1.0))

	return ImageTexture.create_from_image(img)

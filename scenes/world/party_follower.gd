extends Node2D

## Y-sorted 16x32 bottom-center overworld party follower.
## Smoothly tracks a sampled breadcrumb position behind the lead hero.

@onready var _sprite: Sprite2D = $Sprite

var character_data: CharacterData = null
var _base_sprite_y: float = -16.0
var _walk_clock: float = 0.0


func _ready() -> void:
	if _sprite != null:
		_base_sprite_y = _sprite.position.y
		if character_data != null:
			_sprite.texture = _create_character_texture(character_data)


func setup(data: CharacterData) -> void:
	character_data = data
	if _sprite != null and character_data != null:
		_sprite.texture = _create_character_texture(character_data)


func snap_to(target_pos: Vector2, face_left: bool = false) -> void:
	global_position = target_pos
	if _sprite != null:
		_sprite.flip_h = face_left
		_sprite.position.y = _base_sprite_y
	reset_physics_interpolation()


func follow_target(
	target_pos: Vector2,
	smoothness: float,
	delta: float,
	bob_amplitude: float,
	bob_speed: float,
	snap_threshold: float
) -> void:
	var diff: Vector2 = target_pos - global_position
	var dist: float = diff.length()
	if dist <= snap_threshold:
		global_position = target_pos
		if _sprite != null:
			_sprite.position.y = _base_sprite_y
		return

	var weight: float = 1.0 - exp(-maxf(0.1, smoothness) * delta)
	var step: Vector2 = diff * weight
	global_position += step

	if _sprite != null:
		if absf(diff.x) > 0.25:
			_sprite.flip_h = diff.x < 0.0
		_walk_clock += delta * bob_speed
		_sprite.position.y = _base_sprite_y - absf(sin(_walk_clock)) * bob_amplitude


func _create_character_texture(char_data: CharacterData) -> ImageTexture:
	# 16x32 solo-dev bounding box anchored at bottom-center (Sprite.position.y = -16)
	var img := Image.create(16, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var outline := Color(0.09, 0.14, 0.20, 1.0)
	var skin := Color(0.95, 0.80, 0.66, 1.0)
	var eye := Color(0.10, 0.12, 0.18, 1.0)
	var pants := Color(0.20, 0.24, 0.34, 1.0)
	var boots := Color(0.22, 0.20, 0.26, 1.0)

	# Ground shadow
	img.fill_rect(Rect2i(3, 29, 10, 3), Color(0.0, 0.0, 0.0, 0.35))

	# Dark outline (head + torso + legs)
	img.fill_rect(Rect2i(3, 2, 10, 11), outline)
	img.fill_rect(Rect2i(2, 12, 12, 11), outline)
	img.fill_rect(Rect2i(4, 22, 3, 9), outline)
	img.fill_rect(Rect2i(9, 22, 3, 9), outline)

	# Hair & face
	img.fill_rect(Rect2i(4, 3, 8, 4), char_data.hair_color)
	img.fill_rect(Rect2i(4, 7, 8, 5), skin)

	# Eyes facing right (flip_h flips cleanly)
	img.fill_rect(Rect2i(7, 8, 1, 2), eye)
	img.fill_rect(Rect2i(10, 8, 1, 2), eye)

	# Tunic, trim & belt
	img.fill_rect(Rect2i(3, 13, 10, 9), char_data.tunic_color)
	img.fill_rect(Rect2i(4, 13, 8, 2), char_data.trim_color)
	img.fill_rect(Rect2i(3, 19, 10, 1), char_data.accent_color)

	# Trousers & boots
	img.fill_rect(Rect2i(4, 22, 3, 4), pants)
	img.fill_rect(Rect2i(9, 22, 3, 4), pants)
	img.fill_rect(Rect2i(4, 26, 3, 4), boots)
	img.fill_rect(Rect2i(9, 26, 3, 4), boots)

	return ImageTexture.create_from_image(img)

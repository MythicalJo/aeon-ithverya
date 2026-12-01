extends Node2D

## Y-sorted 16x32 bottom-center overworld party follower.
## Uses AnimatedSprite2D + character_data.sprite_tint when character_data has
## sprite_frames assigned, falling back to procedural Sprite2D otherwise.

@export var overworld_config: OverworldConfig = preload("res://data/overworld_config.tres")

@onready var _shadow: Sprite2D = $Shadow
@onready var _sprite: Sprite2D = $Sprite
@onready var _animated_sprite: AnimatedSprite2D = $AnimatedSprite2D

var character_data: CharacterData = null
var _base_sprite_y: float = -16.0
var _walk_clock: float = 0.0
var _facing_dir_suffix: String = "down"
var _facing_flip_h: bool = false


func _ready() -> void:
	if _sprite != null:
		_base_sprite_y = _sprite.position.y
	HeroSpriteFramesBuilder.apply_contact_shadow(_shadow, overworld_config)
	_apply_character_visual()


func setup(data: CharacterData) -> void:
	character_data = data
	_apply_character_visual()


func _using_animated_sprite() -> bool:
	return _animated_sprite != null and _animated_sprite.visible and _animated_sprite.sprite_frames != null


func _apply_character_visual() -> void:
	if _shadow == null:
		_shadow = get_node_or_null("Shadow") as Sprite2D
	HeroSpriteFramesBuilder.apply_contact_shadow(_shadow, overworld_config)
	if character_data == null:
		return
	if _sprite == null:
		_sprite = get_node_or_null("Sprite") as Sprite2D
	if _animated_sprite == null:
		_animated_sprite = get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
	var frames: SpriteFrames = character_data.get_resolved_sprite_frames()
	if frames != null and _animated_sprite != null:
		_animated_sprite.sprite_frames = frames
		_animated_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_animated_sprite.centered = true
		_animated_sprite.position = Vector2.ZERO
		_animated_sprite.offset = HeroSpriteFramesBuilder.compute_feet_offset(frames)
		_animated_sprite.modulate = character_data.sprite_tint
		_animated_sprite.flip_h = _facing_flip_h
		_animated_sprite.visible = true
		if _sprite != null:
			_sprite.visible = false
		_play_follower_anim("idle")
	else:
		if _animated_sprite != null:
			_animated_sprite.visible = false
		if _sprite != null:
			_sprite.texture = _create_character_texture(character_data)
			_sprite.visible = true


func _play_follower_anim(prefix: String) -> void:
	if not _using_animated_sprite():
		return
	_animated_sprite.flip_h = _facing_flip_h
	var anim_name := StringName("%s_%s" % [prefix, _facing_dir_suffix])
	if not _animated_sprite.sprite_frames.has_animation(anim_name):
		anim_name = StringName("idle_%s" % _facing_dir_suffix)
	if _animated_sprite.sprite_frames.has_animation(anim_name):
		if _animated_sprite.animation != anim_name or not _animated_sprite.is_playing():
			_animated_sprite.play(anim_name)


func snap_to(target_pos: Vector2, face_left: bool = false) -> void:
	global_position = target_pos
	_facing_flip_h = face_left
	if face_left:
		_facing_dir_suffix = "right"
	if _using_animated_sprite():
		_animated_sprite.position = Vector2.ZERO
		_play_follower_anim("idle")
	elif _sprite != null:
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
		if _using_animated_sprite():
			_animated_sprite.position = Vector2.ZERO
			_play_follower_anim("idle")
		elif _sprite != null:
			_sprite.position.y = _base_sprite_y
		return

	var weight: float = 1.0 - exp(-maxf(0.1, smoothness) * delta)
	var step: Vector2 = diff * weight
	global_position += step

	if _using_animated_sprite():
		var facing: Dictionary = HeroSpriteFramesBuilder.resolve_direction_from_vector(diff)
		_facing_dir_suffix = str(facing["suffix"])
		_facing_flip_h = bool(facing["flip_h"])
		_animated_sprite.position = Vector2.ZERO
		_play_follower_anim("walk")
	elif _sprite != null:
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

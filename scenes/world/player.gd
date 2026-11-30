extends CharacterBody2D

## 8-directional top-down player controller with procedural placeholder sprite
## and dialogue movement lock.

@export_group("Movement")
@export_range(20.0, 400.0, 5.0) var move_speed: float = 170.0
@export_range(100.0, 4000.0, 50.0) var acceleration: float = 1800.0
@export_range(100.0, 4000.0, 50.0) var friction: float = 2000.0

@export_group("Camera")
@export var camera_smoothing_enabled: bool = true
@export_range(1.0, 30.0, 0.5) var camera_smoothing_speed: float = 8.0

@onready var _sprite: Sprite2D = $Sprite
@onready var _camera: Camera2D = $Camera2D


func _ready() -> void:
	add_to_group("player")
	_sprite.texture = _create_placeholder_texture()
	if _camera != null:
		_camera.position_smoothing_enabled = camera_smoothing_enabled
		_camera.position_smoothing_speed = camera_smoothing_speed


func set_camera_limits(bounds: Rect2i) -> void:
	_camera.limit_left = bounds.position.x
	_camera.limit_top = bounds.position.y
	_camera.limit_right = bounds.position.x + bounds.size.x
	_camera.limit_bottom = bounds.position.y + bounds.size.y


func snap_camera() -> void:
	if _camera != null:
		_camera.reset_smoothing()


func _physics_process(delta: float) -> void:
	if (
		GameState.is_in_dialogue
		or GameState.is_in_battle
		or GameState.is_in_party_menu
		or GameState.is_paused
	):
		velocity = Vector2.ZERO
		return

	var input_dir: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if input_dir != Vector2.ZERO:
		velocity = velocity.move_toward(input_dir * move_speed, acceleration * delta)
		if absf(input_dir.x) > 0.05:
			_sprite.flip_h = input_dir.x < 0.0
	else:
		velocity = velocity.move_toward(Vector2.ZERO, friction * delta)

	move_and_slide()


func _create_placeholder_texture() -> ImageTexture:
	# 32x64 Eastward-blueprint bounding box anchored at bottom-center (Sprite.position.y = -32)
	var width: int = 32
	var height: int = 64
	var img := Image.create(width, height, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var outline := Color(0.09, 0.14, 0.20, 1.0)
	var hair := Color(0.16, 0.24, 0.38, 1.0)
	var skin := Color(0.95, 0.80, 0.66, 1.0)
	var eye := Color(0.10, 0.12, 0.18, 1.0)
	var tunic := Color(0.18, 0.76, 0.84, 1.0)
	var trim := Color(0.45, 0.92, 0.96, 1.0)
	var belt := Color(0.95, 0.82, 0.38, 1.0)
	var pants := Color(0.20, 0.24, 0.34, 1.0)
	var boots := Color(0.24, 0.20, 0.26, 1.0)

	# Ground shadow at feet
	img.fill_rect(Rect2i(6, 59, 20, 5), Color(0.0, 0.0, 0.0, 0.35))

	# Dark silhouette outline (head + torso + legs)
	img.fill_rect(Rect2i(7, 5, 18, 21), outline)
	img.fill_rect(Rect2i(5, 25, 22, 22), outline)
	img.fill_rect(Rect2i(8, 45, 7, 16), outline)
	img.fill_rect(Rect2i(17, 45, 7, 16), outline)

	# Hair & face
	img.fill_rect(Rect2i(9, 7, 14, 7), hair)
	img.fill_rect(Rect2i(8, 10, 16, 4), hair)
	img.fill_rect(Rect2i(9, 14, 14, 10), skin)

	# Eyes (slightly offset right so flip_h reads clearly)
	img.fill_rect(Rect2i(13, 17, 2, 4), eye)
	img.fill_rect(Rect2i(19, 17, 2, 4), eye)

	# Cyan/teal tunic, shoulder trim & gold belt
	img.fill_rect(Rect2i(7, 26, 18, 18), tunic)
	img.fill_rect(Rect2i(8, 26, 16, 4), trim)
	img.fill_rect(Rect2i(6, 39, 20, 2), belt)

	# Trousers & boots
	img.fill_rect(Rect2i(9, 45, 5, 8), pants)
	img.fill_rect(Rect2i(18, 45, 5, 8), pants)
	img.fill_rect(Rect2i(9, 53, 5, 7), boots)
	img.fill_rect(Rect2i(18, 53, 5, 7), boots)

	return ImageTexture.create_from_image(img)

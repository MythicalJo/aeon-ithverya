extends CharacterBody2D

## 8-directional top-down player controller (480x270 / 16x32 solo-dev scale) with
## dynamic AnimatedSprite2D support (falling back to procedural Sprite2D for allies
## without SpriteFrames), OverworldConfig caterpillar follower trail & dynamic party refresh.

const FOLLOWER_SCENE := preload("res://scenes/world/party_follower.tscn")

@export_group("Config")
@export var overworld_config: OverworldConfig = preload("res://data/overworld_config.tres")

@export_group("Movement")
@export_range(20.0, 400.0, 5.0) var move_speed: float = 115.0
@export_range(100.0, 4000.0, 50.0) var acceleration: float = 1600.0
@export_range(100.0, 4000.0, 50.0) var friction: float = 1800.0
@export_range(1.0, 60.0, 1.0) var walk_anim_min_velocity: float = 8.0
@export_range(40.0, 350.0, 5.0) var run_anim_min_velocity: float = 140.0

@export_group("Camera")
@export var camera_smoothing_enabled: bool = false
@export_range(1.0, 30.0, 0.5) var camera_smoothing_speed: float = 8.0

@onready var _shadow: Sprite2D = $Shadow
@onready var _sprite: Sprite2D = $Sprite
@onready var _animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var _camera: Camera2D = $Camera2D

var _trail_points: Array[Vector2] = []
var _followers: Array[Node2D] = []
var _last_facing_dir: Vector2 = Vector2.DOWN
var _facing_dir_suffix: String = "down"
var _facing_flip_h: bool = false
var _is_interacting: bool = false


func _ready() -> void:
	add_to_group("player")
	if overworld_config == null:
		overworld_config = OverworldConfig.new()
	if _camera != null:
		_camera.zoom = Vector2.ONE
		_camera.process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
		_camera.limit_smoothed = false
		_camera.position_smoothing_enabled = camera_smoothing_enabled
		_camera.position_smoothing_speed = camera_smoothing_speed

	if _animated_sprite != null:
		_animated_sprite.animation_finished.connect(_on_animated_sprite_finished)

	_refresh_lead_visual()
	reset_follower_trail()
	call_deferred("_rebuild_followers")
	call_deferred("reset_interpolation")

	GameState.party_changed.connect(_on_party_or_lead_changed)
	GameState.overworld_lead_changed.connect(_on_overworld_lead_changed)


func _input(event: InputEvent) -> void:
	if (
		GameState.is_in_dialogue
		or GameState.is_in_battle
		or GameState.is_in_party_menu
		or GameState.is_paused
	):
		return
	if event.is_action_pressed("interact") and _using_animated_sprite():
		_trigger_interact_anim()


func set_camera_limits(bounds: Rect2i) -> void:
	if _camera == null:
		return
	_camera.limit_left = bounds.position.x
	_camera.limit_top = bounds.position.y
	_camera.limit_right = bounds.position.x + bounds.size.x
	_camera.limit_bottom = bounds.position.y + bounds.size.y


func snap_camera() -> void:
	if _camera != null:
		_camera.reset_smoothing()


func reset_interpolation() -> void:
	reset_physics_interpolation()
	if _camera != null:
		_camera.reset_physics_interpolation()
	for follower: Node2D in _followers:
		if follower != null and is_instance_valid(follower):
			follower.reset_physics_interpolation()


func reset_follower_trail() -> void:
	_trail_points.clear()
	var step: float = maxf(0.5, overworld_config.follower_record_step) if overworld_config != null else 3.0
	var spacing: float = overworld_config.follower_spacing_pixels if overworld_config != null else 18.0
	var max_needed_dist: float = spacing * float(maxi(2, GameState.max_active_party_size))
	var back_dir: Vector2 = -_last_facing_dir.normalized() if _last_facing_dir.length_squared() > 0.01 else Vector2.UP
	var point_count: int = int(ceil(max_needed_dist / step)) + 2
	for i: int in range(point_count):
		_trail_points.append(global_position + back_dir * (float(i) * step))
	_snap_followers_to_trail()
	reset_interpolation()


func _physics_process(delta: float) -> void:
	var locked: bool = (
		GameState.is_in_dialogue
		or GameState.is_in_battle
		or GameState.is_in_party_menu
		or GameState.is_paused
	)
	if locked:
		velocity = Vector2.ZERO
		_update_overworld_animation()
		return

	var input_dir: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if input_dir != Vector2.ZERO:
		velocity = velocity.move_toward(input_dir * move_speed, acceleration * delta)
		_last_facing_dir = input_dir.normalized()
		_update_facing_from_vector(input_dir)
		_is_interacting = false
	else:
		velocity = velocity.move_toward(Vector2.ZERO, friction * delta)

	move_and_slide()
	_update_overworld_animation()
	_record_trail_point()
	_update_followers(delta)


func _using_animated_sprite() -> bool:
	return _animated_sprite != null and _animated_sprite.visible and _animated_sprite.sprite_frames != null


func _update_facing_from_vector(dir: Vector2) -> void:
	if dir.length_squared() <= 0.0001:
		return
	var facing: Dictionary = HeroSpriteFramesBuilder.resolve_direction_from_vector(dir)
	_facing_dir_suffix = str(facing["suffix"])
	_facing_flip_h = bool(facing["flip_h"])
	if _sprite != null and absf(dir.x) > 0.05:
		_sprite.flip_h = dir.x < 0.0
	if _animated_sprite != null:
		_animated_sprite.flip_h = _facing_flip_h


func _trigger_interact_anim() -> void:
	if not _using_animated_sprite():
		return
	var anim_name := StringName("interact_%s" % _facing_dir_suffix)
	if not _animated_sprite.sprite_frames.has_animation(anim_name):
		return
	_is_interacting = true
	_animated_sprite.flip_h = _facing_flip_h
	_animated_sprite.play(anim_name)


func _on_animated_sprite_finished() -> void:
	if _is_interacting:
		_is_interacting = false
		_update_overworld_animation()


func _update_overworld_animation() -> void:
	if not _using_animated_sprite():
		return
	_animated_sprite.flip_h = _facing_flip_h
	if _is_interacting:
		return

	var speed: float = velocity.length()
	var desired_prefix: String = "idle"
	if speed >= run_anim_min_velocity and _animated_sprite.sprite_frames.has_animation(StringName("run_%s" % _facing_dir_suffix)):
		desired_prefix = "run"
	elif speed >= walk_anim_min_velocity:
		desired_prefix = "walk"

	var anim_name := StringName("%s_%s" % [desired_prefix, _facing_dir_suffix])
	if not _animated_sprite.sprite_frames.has_animation(anim_name):
		anim_name = StringName("idle_%s" % _facing_dir_suffix)
	if _animated_sprite.sprite_frames.has_animation(anim_name):
		if _animated_sprite.animation != anim_name or not _animated_sprite.is_playing():
			_animated_sprite.play(anim_name)


func _record_trail_point() -> void:
	var step: float = maxf(0.5, overworld_config.follower_record_step)
	if _trail_points.is_empty():
		_trail_points.append(global_position)
		return
	var head: Vector2 = _trail_points[0]
	var moved_dist: float = global_position.distance_to(head)
	if moved_dist >= step:
		_trail_points.insert(0, global_position)
		var max_pts: int = maxi(16, overworld_config.follower_max_trail_points)
		while _trail_points.size() > max_pts:
			_trail_points.pop_back()


func _sample_trail_position(distance_behind: float) -> Vector2:
	if _trail_points.is_empty():
		return global_position
	if distance_behind <= 0.0 or _trail_points.size() == 1:
		return _trail_points[0]

	var remaining: float = distance_behind
	var prev: Vector2 = global_position
	for i: int in range(_trail_points.size()):
		var pt: Vector2 = _trail_points[i]
		var seg_len: float = prev.distance_to(pt)
		if seg_len >= remaining and seg_len > 0.0001:
			return prev.lerp(pt, remaining / seg_len)
		remaining -= seg_len
		prev = pt
	return _trail_points.back()


func _update_followers(delta: float) -> void:
	if _followers.is_empty() or overworld_config == null:
		return
	var spacing: float = overworld_config.follower_spacing_pixels
	var smoothness: float = overworld_config.follower_move_smoothness
	var bob_amp: float = overworld_config.follower_walk_bob_amplitude
	var bob_spd: float = overworld_config.follower_walk_bob_speed
	var snap_thresh: float = overworld_config.follower_snap_threshold

	for i: int in range(_followers.size()):
		var follower: Node2D = _followers[i]
		if follower == null or not is_instance_valid(follower):
			continue
		var target_pos: Vector2 = _sample_trail_position(spacing * float(i + 1))
		if follower.has_method("follow_target"):
			follower.call("follow_target", target_pos, smoothness, delta, bob_amp, bob_spd, snap_thresh)


func _snap_followers_to_trail() -> void:
	if _followers.is_empty() or overworld_config == null:
		return
	var spacing: float = overworld_config.follower_spacing_pixels
	var face_left: bool = _facing_flip_h
	for i: int in range(_followers.size()):
		var follower: Node2D = _followers[i]
		if follower == null or not is_instance_valid(follower):
			continue
		var target_pos: Vector2 = _sample_trail_position(spacing * float(i + 1))
		if follower.has_method("snap_to"):
			follower.call("snap_to", target_pos, face_left)


func _on_party_or_lead_changed() -> void:
	_refresh_lead_visual()
	_rebuild_followers()


func _on_overworld_lead_changed(_lead_index: int) -> void:
	_refresh_lead_visual()
	_rebuild_followers()


func _refresh_lead_visual() -> void:
	HeroSpriteFramesBuilder.apply_contact_shadow(_shadow, overworld_config)
	var order: Array[CharacterData] = GameState.get_overworld_order()
	var lead_data: CharacterData = order[0] if not order.is_empty() else null
	var frames: SpriteFrames = lead_data.get_resolved_sprite_frames() if lead_data != null else null
	if frames != null and _animated_sprite != null:
		_is_interacting = false
		_animated_sprite.sprite_frames = frames
		_animated_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_animated_sprite.centered = true
		_animated_sprite.position = Vector2.ZERO
		_animated_sprite.offset = HeroSpriteFramesBuilder.compute_feet_offset(frames)
		_animated_sprite.modulate = lead_data.sprite_tint
		_animated_sprite.flip_h = _facing_flip_h
		_animated_sprite.visible = true
		if _sprite != null:
			_sprite.visible = false
		_update_overworld_animation()
	else:
		if _animated_sprite != null:
			_animated_sprite.visible = false
		if _sprite != null:
			_sprite.texture = _create_placeholder_texture(lead_data)
			_sprite.visible = true


func _clear_followers() -> void:
	for follower: Node2D in _followers:
		if follower != null and is_instance_valid(follower):
			follower.queue_free()
	_followers.clear()


func _rebuild_followers() -> void:
	_clear_followers()
	var ysort_parent: Node = get_parent()
	if ysort_parent == null or FOLLOWER_SCENE == null:
		return

	var order: Array[CharacterData] = GameState.get_overworld_order()
	if order.size() <= 1:
		return

	var spacing: float = overworld_config.follower_spacing_pixels if overworld_config != null else 18.0
	for i: int in range(1, order.size()):
		var char_data: CharacterData = order[i]
		if char_data == null:
			continue
		var follower := FOLLOWER_SCENE.instantiate() as Node2D
		if follower == null:
			continue
		follower.name = "PartyFollower_%d_%s" % [i, char_data.character_id]
		ysort_parent.add_child(follower)
		if follower.has_method("setup"):
			follower.call("setup", char_data)
		var start_pos: Vector2 = _sample_trail_position(spacing * float(i))
		if follower.has_method("snap_to"):
			follower.call("snap_to", start_pos, _facing_flip_h)
		follower.reset_physics_interpolation()
		_followers.append(follower)


func _create_placeholder_texture(char_data: CharacterData = null) -> ImageTexture:
	# 16x32 solo-dev bounding box anchored at bottom-center (Sprite.position.y = -16)
	var width: int = 16
	var height: int = 32
	var img := Image.create(width, height, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var outline := Color(0.09, 0.14, 0.20, 1.0)
	var hair: Color = char_data.hair_color if char_data != null else Color(0.16, 0.24, 0.38, 1.0)
	var skin := Color(0.95, 0.80, 0.66, 1.0)
	var eye := Color(0.10, 0.12, 0.18, 1.0)
	var tunic: Color = char_data.tunic_color if char_data != null else Color(0.18, 0.76, 0.84, 1.0)
	var trim: Color = char_data.trim_color if char_data != null else Color(0.45, 0.92, 0.96, 1.0)
	var belt: Color = char_data.accent_color if char_data != null else Color(0.95, 0.82, 0.38, 1.0)
	var pants := Color(0.20, 0.24, 0.34, 1.0)
	var boots := Color(0.24, 0.20, 0.26, 1.0)

	# Ground shadow at feet
	img.fill_rect(Rect2i(3, 29, 10, 3), Color(0.0, 0.0, 0.0, 0.35))

	# Dark silhouette outline (head + torso + legs)
	img.fill_rect(Rect2i(3, 2, 10, 11), outline)
	img.fill_rect(Rect2i(2, 12, 12, 11), outline)
	img.fill_rect(Rect2i(4, 22, 3, 9), outline)
	img.fill_rect(Rect2i(9, 22, 3, 9), outline)

	# Hair & face
	img.fill_rect(Rect2i(4, 3, 8, 4), hair)
	img.fill_rect(Rect2i(4, 7, 8, 5), skin)

	# Eyes (slightly offset right so flip_h reads clearly)
	img.fill_rect(Rect2i(7, 8, 1, 2), eye)
	img.fill_rect(Rect2i(10, 8, 1, 2), eye)

	# Tunic, shoulder trim & belt
	img.fill_rect(Rect2i(3, 13, 10, 9), tunic)
	img.fill_rect(Rect2i(4, 13, 8, 2), trim)
	img.fill_rect(Rect2i(3, 19, 10, 1), belt)

	# Trousers & boots
	img.fill_rect(Rect2i(4, 22, 3, 4), pants)
	img.fill_rect(Rect2i(9, 22, 3, 4), pants)
	img.fill_rect(Rect2i(4, 26, 3, 4), boots)
	img.fill_rect(Rect2i(9, 26, 3, 4), boots)

	return ImageTexture.create_from_image(img)

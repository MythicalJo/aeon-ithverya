# res://scripts/utils/HeroSpriteFramesBuilder.gd
class_name HeroSpriteFramesBuilder
extends RefCounted

## Dynamically slices padded character sprite sheets into a reusable SpriteFrames
## resource using cell_w = tex.get_width() / cols and cell_h = tex.get_height() / rows.

static var _cache: Dictionary = {}

const SECTOR_DIR_SUFFIXES: Array[String] = [
	"right",       # 0: E
	"down_right",  # 1: SE
	"down",        # 2: S
	"down_right",  # 3: SW (flip_h = true)
	"right",       # 4: W  (flip_h = true)
	"up_right",    # 5: NW (flip_h = true)
	"up",          # 6: N
	"up_right",    # 7: NE
]
const SECTOR_FLIP_H: Array[bool] = [
	false,  # E
	false,  # SE
	false,  # S
	true,   # SW
	true,   # W
	true,   # NW
	false,  # N
	false,  # NE
]


static func resolve_direction_from_vector(dir: Vector2) -> Dictionary:
	if dir.length_squared() <= 0.0001:
		return {"suffix": "down", "flip_h": false}
	var sector: int = posmod(roundi(dir.angle() / (PI * 0.25)), 8)
	return {
		"suffix": SECTOR_DIR_SUFFIXES[sector],
		"flip_h": SECTOR_FLIP_H[sector],
	}


static func build_sprite_frames(config: HeroSpriteConfig, use_cache: bool = true) -> SpriteFrames:
	if config == null:
		return null
	var cache_key: int = config.get_instance_id()
	if use_cache and _cache.has(cache_key):
		var cached: Variant = _cache[cache_key]
		if cached is SpriteFrames:
			return cached as SpriteFrames

	var frames := SpriteFrames.new()
	if frames.has_animation(&"default"):
		frames.remove_animation(&"default")

	var row_names: PackedStringArray = config.direction_row_names
	if row_names.is_empty():
		row_names = PackedStringArray(["down", "down_right", "right", "up_right", "up"])

	# Overworld 5-direction sets (down, down_right, right, up_right, up)
	_add_directional_set(frames, "idle", config.idle_sheet, config.idle_cols, config.idle_rows, row_names, config.idle_fps, true)
	_add_directional_set(frames, "walk", config.walk_sheet, config.walk_cols, config.walk_rows, row_names, config.walk_fps, true)
	_add_directional_set(frames, "run", config.run_sheet, config.run_cols, config.run_rows, row_names, config.run_fps, true)
	_add_directional_set(frames, "interact", config.interact_sheet, config.interact_cols, config.interact_rows, row_names, config.interact_fps, false)

	# 8-direction spin/rotate sheet (row 0)
	if config.rotate_sheet != null:
		_add_row_animation(frames, &"rotate", config.rotate_sheet, config.rotate_cols, config.rotate_rows, 0, config.rotate_fps, true)

	# Battle animations (Row 2 — facing right toward enemies)
	var battle_row: int = maxi(0, config.battle_facing_row)
	_add_row_animation(frames, &"battle_idle", config.idle_sheet, config.idle_cols, config.idle_rows, battle_row, config.battle_idle_fps, true)
	_add_row_animation(frames, &"battle_attack", config.punch_sheet, config.punch_cols, config.punch_rows, battle_row, config.battle_attack_fps, false)
	_add_row_animation(frames, &"battle_dodge", config.jump_sheet, config.jump_cols, config.jump_rows, battle_row, config.battle_dodge_fps, false)
	_add_row_animation(frames, &"battle_hit", config.hit_sheet, config.hit_cols, config.hit_rows, battle_row, config.battle_hit_fps, false)
	_add_row_animation(frames, &"battle_run", config.run_sheet, config.run_cols, config.run_rows, battle_row, config.battle_run_fps, true)

	# select_hold: Interact-Sheet Row 2, animating to and holding on frame 2/3 while browsing sub-menus/targets
	_add_row_animation(
		frames,
		&"select_hold",
		config.interact_sheet,
		config.interact_cols,
		config.interact_rows,
		battle_row,
		config.select_hold_fps,
		false,
		config.select_hold_start_col,
		config.select_hold_end_col
	)

	if use_cache:
		_cache[cache_key] = frames
	return frames


static func clear_cache() -> void:
	_cache.clear()


static func compute_feet_offset(frames: SpriteFrames, fallback_anim: StringName = &"idle_down") -> Vector2:
	if frames == null:
		return Vector2.ZERO
	var anim_to_check: StringName = fallback_anim
	if not frames.has_animation(anim_to_check) or frames.get_frame_count(anim_to_check) <= 0:
		var names: PackedStringArray = frames.get_animation_names()
		if names.is_empty():
			return Vector2.ZERO
		anim_to_check = StringName(names[0])
	if frames.get_frame_count(anim_to_check) <= 0:
		return Vector2.ZERO
	var tex: Texture2D = frames.get_frame_texture(anim_to_check, 0)
	if tex == null:
		return Vector2.ZERO
	return Vector2(0.0, -float(tex.get_height()) * 0.5)


static func create_contact_shadow_texture(
	shadow_size: Vector2 = Vector2(10.0, 4.0),
	shadow_color: Color = Color(0.0, 0.0, 0.0, 0.35)
) -> ImageTexture:
	var w: int = maxi(2, roundi(shadow_size.x))
	var h: int = maxi(2, roundi(shadow_size.y))
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var cx: float = float(w) * 0.5
	var cy: float = float(h) * 0.5
	var rx: float = maxf(0.5, cx - 0.5)
	var ry: float = maxf(0.5, cy - 0.5)
	for y: int in range(h):
		for x: int in range(w):
			var dx: float = (float(x) + 0.5 - cx) / rx
			var dy: float = (float(y) + 0.5 - cy) / ry
			if dx * dx + dy * dy <= 1.0:
				img.set_pixel(x, y, shadow_color)
	return ImageTexture.create_from_image(img)


static func apply_contact_shadow(shadow_node: Sprite2D, config: OverworldConfig) -> void:
	if shadow_node == null:
		return
	var cfg: OverworldConfig = config if config != null else OverworldConfig.new()
	shadow_node.texture = create_contact_shadow_texture(cfg.shadow_size, cfg.shadow_color)
	shadow_node.position = cfg.shadow_offset
	shadow_node.z_as_relative = false
	shadow_node.z_index = -1
	shadow_node.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	shadow_node.visible = true


static func _add_directional_set(
	frames: SpriteFrames,
	prefix: String,
	tex: Texture2D,
	cols: int,
	rows: int,
	row_names: PackedStringArray,
	fps: float,
	loop: bool
) -> void:
	if tex == null:
		return
	var safe_rows: int = maxi(1, rows)
	var count: int = mini(safe_rows, row_names.size())
	for row_idx: int in range(count):
		var dir_name: String = row_names[row_idx].strip_edges()
		if dir_name.is_empty():
			continue
		var anim_name := StringName("%s_%s" % [prefix, dir_name])
		_add_row_animation(frames, anim_name, tex, cols, rows, row_idx, fps, loop)


static func _add_row_animation(
	frames: SpriteFrames,
	anim_name: StringName,
	tex: Texture2D,
	cols: int,
	rows: int,
	row: int,
	fps: float,
	loop: bool,
	start_col: int = 0,
	end_col: int = -1
) -> void:
	if tex == null:
		return
	var safe_cols: int = maxi(1, cols)
	var safe_rows: int = maxi(1, rows)
	var safe_row: int = clampi(row, 0, safe_rows - 1)
	var tex_w: int = tex.get_width()
	var tex_h: int = tex.get_height()
	if tex_w <= 0 or tex_h <= 0:
		return
	var cell_w: int = floori(float(tex_w) / float(safe_cols))
	var cell_h: int = floori(float(tex_h) / float(safe_rows))
	if cell_w <= 0 or cell_h <= 0:
		return

	if not frames.has_animation(anim_name):
		frames.add_animation(anim_name)
	else:
		frames.clear(anim_name)
	frames.set_animation_speed(anim_name, maxf(0.1, fps))
	frames.set_animation_loop(anim_name, loop)

	var first_col: int = clampi(start_col, 0, safe_cols - 1)
	var last_col: int = (safe_cols - 1) if end_col < 0 else clampi(end_col, first_col, safe_cols - 1)
	for col_idx: int in range(first_col, last_col + 1):
		var atlas := AtlasTexture.new()
		atlas.atlas = tex
		atlas.filter_clip = true
		atlas.region = Rect2(
			float(col_idx * cell_w),
			float(safe_row * cell_h),
			float(cell_w),
			float(cell_h)
		)
		frames.add_frame(anim_name, atlas)

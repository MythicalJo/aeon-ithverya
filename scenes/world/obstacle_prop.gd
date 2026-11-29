extends StaticBody2D

## Procedural top-down placeholder prop (crate/pillar) for Y-sort depth testing.
## Sprite bottom aligns with node origin (y = 0) to match bottom-aligned collision.

@export var prop_size: Vector2i = Vector2i(24, 24)
@export var top_face_height: int = 10
@export var fill_color: Color = Color(0.54, 0.36, 0.22, 1.0)
@export var top_color: Color = Color(0.72, 0.52, 0.32, 1.0)
@export var outline_color: Color = Color(0.16, 0.11, 0.08, 1.0)

@onready var _sprite: Sprite2D = $Sprite


func _ready() -> void:
	_sprite.texture = _create_prop_texture()
	_sprite.position = Vector2(0.0, -float(prop_size.y) * 0.5)


func _create_prop_texture() -> ImageTexture:
	var w: int = maxi(prop_size.x, 6)
	var h: int = maxi(prop_size.y, 6)
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	# Outer border
	img.fill_rect(Rect2i(0, 0, w, h - 1), outline_color)

	# Front face
	img.fill_rect(Rect2i(1, 1, w - 2, h - 3), fill_color)

	# Top face cap (gives clear 2.5D top-down depth read)
	var cap_h: int = clampi(top_face_height, 2, h - 4)
	img.fill_rect(Rect2i(1, 1, w - 2, cap_h), top_color)
	img.fill_rect(Rect2i(1, cap_h + 1, w - 2, 1), outline_color)

	# Subtle ground shadow along bottom edge
	img.fill_rect(Rect2i(1, h - 1, w - 2, 1), Color(0.0, 0.0, 0.0, 0.35))

	return ImageTexture.create_from_image(img)

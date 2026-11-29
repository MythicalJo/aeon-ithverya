extends Node2D

## World-space floating combat text popup (GOOD!, EXCELLENT!, COUNTER!, GUARD, MISS, damage/heal).

var _elapsed: float = 0.0
var _lifetime: float = 0.85
var _rise_speed: float = 28.0
var _label: Label = null


func setup(text: String, color: Color, font_size: int = 10, lifetime: float = 0.85, rise_speed: float = 28.0) -> void:
	_lifetime = lifetime
	_rise_speed = rise_speed
	z_index = 40

	_label = Label.new()
	_label.text = text
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", font_size)
	_label.add_theme_color_override("font_color", color)
	_label.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.08, 1.0))
	_label.add_theme_constant_override("outline_size", 3)
	_label.custom_minimum_size = Vector2(120, 18)
	_label.position = Vector2(-60, -9)
	add_child(_label)
	scale = Vector2(1.35, 1.35)


func _process(delta: float) -> void:
	_elapsed += delta
	position.y -= _rise_speed * delta * maxf(0.2, 1.0 - (_elapsed / _lifetime))

	var pop_t: float = clampf(_elapsed / 0.12, 0.0, 1.0)
	var s: float = lerpf(1.35, 1.0, pop_t)
	scale = Vector2(s, s)

	var fade_start: float = _lifetime * 0.55
	if _elapsed >= fade_start:
		var alpha: float = clampf(1.0 - ((_elapsed - fade_start) / (_lifetime - fade_start)), 0.0, 1.0)
		modulate.a = alpha

	if _elapsed >= _lifetime:
		queue_free()

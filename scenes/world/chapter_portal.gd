extends StaticBody2D

## Reusable 2D placeholder archway/gate interactable used for the Chapter 1 Exit
## and Route Return / New Run portals. Triggers a data-driven JSON dialogue tree.

@export var portal_name: String = "Chapter 1 Exit"
@export var dialogue_id: String = "chapter_1_exit"
@export var prompt_text: String = "[E] Advance"

@export_group("Placeholder Appearance")
@export var frame_color: Color = Color(0.54, 0.44, 0.24, 1.0)
@export var frame_highlight_color: Color = Color(0.88, 0.74, 0.36, 1.0)
@export var inner_glow_color: Color = Color(0.28, 0.72, 0.96, 1.0)
@export var core_glow_color: Color = Color(0.76, 0.96, 1.0, 1.0)
@export var outline_color: Color = Color(0.10, 0.11, 0.16, 1.0)
@export var label_color: Color = Color(1.0, 0.92, 0.56, 1.0)

@onready var _sprite: Sprite2D = $Sprite
@onready var _interaction_area: Area2D = $InteractionArea
@onready var _prompt_panel: PanelContainer = $InteractPrompt
@onready var _prompt_label: Label = $InteractPrompt/Label
@onready var _name_label: Label = $NameLabel

var _player_in_range: bool = false


func _ready() -> void:
	_sprite.texture = _create_portal_texture()
	_prompt_panel.visible = false
	_update_prompt_text()
	if _name_label != null:
		_name_label.text = portal_name
		_name_label.add_theme_color_override("font_color", label_color)
	_interaction_area.body_entered.connect(_on_body_entered)
	_interaction_area.body_exited.connect(_on_body_exited)
	GameState.dialogue_state_changed.connect(_on_modal_state_changed)
	GameState.party_menu_state_changed.connect(_on_modal_state_changed)
	GameState.pause_state_changed.connect(_on_modal_state_changed)
	InputManager.bindings_changed.connect(_update_prompt_text)


func _unhandled_input(event: InputEvent) -> void:
	if (
		not _player_in_range
		or GameState.is_in_dialogue
		or GameState.is_in_party_menu
		or GameState.is_paused
		or GameState.is_in_battle
	):
		return
	if event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		if not dialogue_id.is_empty():
			GameState.start_dialogue_tree(dialogue_id)


func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		_player_in_range = true
		_update_prompt_visibility()


func _on_body_exited(body: Node2D) -> void:
	if body.is_in_group("player"):
		_player_in_range = false
		_update_prompt_visibility()


func _on_modal_state_changed(_active: bool) -> void:
	_update_prompt_visibility()


func _update_prompt_text() -> void:
	if _prompt_label == null:
		return
	var verb: String = prompt_text
	var close_bracket: int = prompt_text.find("]")
	if close_bracket != -1:
		verb = prompt_text.substr(close_bracket + 1).strip_edges()
	_prompt_label.text = "%s %s" % [InputManager.get_action_badge_text("interact"), verb]


func _update_prompt_visibility() -> void:
	_prompt_panel.visible = (
		_player_in_range
		and not GameState.is_in_dialogue
		and not GameState.is_in_party_menu
		and not GameState.is_paused
	)


func _create_portal_texture() -> ImageTexture:
	# 40x44 archway matching 16x32 solo-dev character scale (Sprite.position.y = -22)
	var img := Image.create(40, 44, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	img.fill_rect(Rect2i(4, 40, 32, 4), Color(0.0, 0.0, 0.0, 0.38))
	img.fill_rect(Rect2i(4, 4, 32, 37), outline_color)
	img.fill_rect(Rect2i(5, 5, 30, 35), frame_color)
	img.fill_rect(Rect2i(6, 6, 28, 4), frame_highlight_color)
	img.fill_rect(Rect2i(6, 10, 4, 28), frame_highlight_color)
	img.fill_rect(Rect2i(30, 10, 4, 28), frame_highlight_color)

	img.fill_rect(Rect2i(11, 12, 18, 28), outline_color)
	img.fill_rect(Rect2i(12, 13, 16, 26), inner_glow_color)
	img.fill_rect(Rect2i(15, 16, 10, 22), core_glow_color)
	img.fill_rect(Rect2i(18, 19, 4, 18), Color(1.0, 1.0, 1.0, 0.92))

	img.fill_rect(Rect2i(17, 1, 6, 6), outline_color)
	img.fill_rect(Rect2i(18, 2, 4, 4), core_glow_color)

	return ImageTexture.create_from_image(img)

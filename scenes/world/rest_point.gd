extends StaticBody2D

## Hub "Rest / Advance Time" interactable placeholder.
## Opens the data-driven rest_advance_time dialogue tree so the player can manually
## advance the calendar phase (expiring any unplayed bond events in the current phase).

@export var interactable_name: String = "Rest / Advance Time"
@export var dialogue_id: String = "rest_advance_time"
@export var prompt_text: String = "[E] Rest"

@onready var _sprite: Sprite2D = $Sprite
@onready var _interaction_area: Area2D = $InteractionArea
@onready var _prompt_panel: PanelContainer = $InteractPrompt
@onready var _prompt_label: Label = $InteractPrompt/Label
@onready var _name_label: Label = $NameLabel

var _player_in_range: bool = false


func _ready() -> void:
	_sprite.texture = _create_bench_texture()
	_prompt_panel.visible = false
	if _prompt_label != null:
		_prompt_label.text = prompt_text
	if _name_label != null:
		_name_label.text = interactable_name
	_interaction_area.body_entered.connect(_on_body_entered)
	_interaction_area.body_exited.connect(_on_body_exited)
	GameState.dialogue_state_changed.connect(_on_dialogue_state_changed)
	GameState.party_menu_state_changed.connect(_on_dialogue_state_changed)
	GameState.pause_state_changed.connect(_on_dialogue_state_changed)


func _unhandled_input(event: InputEvent) -> void:
	if (
		not _player_in_range
		or GameState.is_in_dialogue
		or GameState.is_in_party_menu
		or GameState.is_paused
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


func _on_dialogue_state_changed(_in_dialogue: bool) -> void:
	_update_prompt_visibility()


func _update_prompt_visibility() -> void:
	_prompt_panel.visible = (
		_player_in_range
		and not GameState.is_in_dialogue
		and not GameState.is_in_party_menu
		and not GameState.is_paused
	)


func _create_bench_texture() -> ImageTexture:
	var img := Image.create(28, 18, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	# Shadow
	img.fill_rect(Rect2i(2, 15, 24, 3), Color(0.0, 0.0, 0.0, 0.35))
	# Dark outline
	img.fill_rect(Rect2i(2, 3, 24, 12), Color(0.14, 0.11, 0.09, 1.0))
	# Wooden backrest
	img.fill_rect(Rect2i(3, 4, 22, 4), Color(0.56, 0.38, 0.22, 1.0))
	img.fill_rect(Rect2i(4, 5, 20, 1), Color(0.74, 0.54, 0.34, 1.0))
	# Seat plank
	img.fill_rect(Rect2i(3, 9, 22, 3), Color(0.64, 0.44, 0.26, 1.0))
	# Bench legs
	img.fill_rect(Rect2i(4, 12, 3, 3), Color(0.32, 0.22, 0.14, 1.0))
	img.fill_rect(Rect2i(21, 12, 3, 3), Color(0.32, 0.22, 0.14, 1.0))
	# Small golden hourglass emblem on the center of the bench
	img.fill_rect(Rect2i(12, 1, 4, 1), Color(0.98, 0.86, 0.36, 1.0))
	img.fill_rect(Rect2i(13, 2, 2, 2), Color(0.58, 0.90, 1.0, 1.0))
	img.fill_rect(Rect2i(12, 4, 4, 1), Color(0.98, 0.86, 0.36, 1.0))

	return ImageTexture.create_from_image(img)

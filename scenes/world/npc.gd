extends StaticBody2D

## Interactable NPC with procedural placeholder sprite, Area2D proximity trigger,
## floating [E] Talk prompt, and decoupled GameState dialogue request.

@export var npc_name: String = "Archivist Mira"
@export var dialogue_lines: Array[String] = [
	"Welcome to the Aeon of Ithverya graybox hub! Walk behind those stone pillars to test the 2D Y-sorting.",
	"Your movement is locked while we talk, and you can press F1 at any time to inspect Chapter, Phase, BP, and active Flags.",
	"Once exploration feels right, we'll build the interactive turn-based combat arena in Milestone 2!"
]

@onready var _sprite: Sprite2D = $Sprite
@onready var _interaction_area: Area2D = $InteractionArea
@onready var _prompt_panel: PanelContainer = $InteractPrompt

var _player_in_range: bool = false


func _ready() -> void:
	_sprite.texture = _create_placeholder_texture()
	_prompt_panel.visible = false
	_interaction_area.body_entered.connect(_on_body_entered)
	_interaction_area.body_exited.connect(_on_body_exited)
	GameState.dialogue_state_changed.connect(_on_dialogue_state_changed)


func _unhandled_input(event: InputEvent) -> void:
	if not _player_in_range or GameState.is_in_dialogue:
		return
	if event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		GameState.start_dialogue(npc_name, dialogue_lines)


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
	_prompt_panel.visible = _player_in_range and not GameState.is_in_dialogue


func _create_placeholder_texture() -> ImageTexture:
	var width: int = 16
	var height: int = 22
	var img := Image.create(width, height, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	# Ground shadow
	img.fill_rect(Rect2i(3, 19, 10, 3), Color(0.0, 0.0, 0.0, 0.35))

	# Dark outline
	img.fill_rect(Rect2i(3, 1, 10, 8), Color(0.22, 0.12, 0.08, 1.0))
	img.fill_rect(Rect2i(2, 8, 12, 11), Color(0.22, 0.12, 0.08, 1.0))

	# Hood / hair & face
	img.fill_rect(Rect2i(4, 2, 8, 3), Color(0.68, 0.24, 0.24, 1.0))
	img.fill_rect(Rect2i(4, 5, 8, 4), Color(0.94, 0.78, 0.64, 1.0))

	# Eyes
	img.fill_rect(Rect2i(5, 6, 1, 2), Color(0.14, 0.10, 0.10, 1.0))
	img.fill_rect(Rect2i(10, 6, 1, 2), Color(0.14, 0.10, 0.10, 1.0))

	# Amber/gold cloak & sash
	img.fill_rect(Rect2i(3, 9, 10, 8), Color(0.90, 0.60, 0.20, 1.0))
	img.fill_rect(Rect2i(4, 9, 8, 2), Color(1.0, 0.82, 0.42, 1.0))
	img.fill_rect(Rect2i(6, 11, 4, 6), Color(0.75, 0.28, 0.24, 1.0))

	# Boots
	img.fill_rect(Rect2i(4, 17, 3, 2), Color(0.24, 0.16, 0.12, 1.0))
	img.fill_rect(Rect2i(9, 17, 3, 2), Color(0.24, 0.16, 0.12, 1.0))

	return ImageTexture.create_from_image(img)

extends StaticBody2D

## Interactable NPC with procedural placeholder sprite, Area2D proximity trigger,
## floating [E] Talk prompt, optional nameplate, JSON branching dialogue support,
## and live visual reactivity for recruited/locked allies.

@export var npc_name: String = "Archivist Mira"
@export var dialogue_id: String = ""
@export var dialogue_lines: Array[String] = [
	"Welcome to the Aeon of Ithverya graybox hub! Walk behind those stone pillars to test the 2D Y-sorting.",
	"Your movement is locked while we talk, and you can press F1 at any time to inspect Chapter, Phase, BP, and active Flags.",
	"Talk to the Guide for the Starting Quiz, or recruit Vanguard or Tactician before testing battle!"
]

@export_group("Placeholder Appearance")
@export var hair_color: Color = Color(0.68, 0.24, 0.24, 1.0)
@export var cloak_color: Color = Color(0.90, 0.60, 0.20, 1.0)
@export var trim_color: Color = Color(1.0, 0.82, 0.42, 1.0)
@export var sash_color: Color = Color(0.75, 0.28, 0.24, 1.0)
@export var show_nameplate: bool = true

@export_group("Ally Reactivity")
@export var linked_ally_id: String = ""
@export var locked_tint: Color = Color(0.54, 0.44, 0.50, 0.72)
@export var recruited_tint: Color = Color(0.86, 1.08, 0.92, 1.0)

@onready var _sprite: Sprite2D = $Sprite
@onready var _interaction_area: Area2D = $InteractionArea
@onready var _prompt_panel: PanelContainer = $InteractPrompt
@onready var _name_label: Label = $NameLabel

var _player_in_range: bool = false


func _ready() -> void:
	_sprite.texture = _create_placeholder_texture()
	_prompt_panel.visible = false
	_interaction_area.body_entered.connect(_on_body_entered)
	_interaction_area.body_exited.connect(_on_body_exited)
	GameState.dialogue_state_changed.connect(_on_dialogue_state_changed)
	GameState.party_changed.connect(_refresh_reactivity_visuals)
	FlagManager.flag_changed.connect(_on_flag_changed)
	_refresh_reactivity_visuals()


func _unhandled_input(event: InputEvent) -> void:
	if not _player_in_range or GameState.is_in_dialogue or GameState.is_in_party_menu:
		return
	if event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		if not dialogue_id.is_empty():
			GameState.start_dialogue_tree(dialogue_id)
		else:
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


func _on_flag_changed(_flag_name: String, _value: Variant) -> void:
	_refresh_reactivity_visuals()


func _update_prompt_visibility() -> void:
	_prompt_panel.visible = _player_in_range and not GameState.is_in_dialogue


func _refresh_reactivity_visuals() -> void:
	var label_text: String = npc_name
	var label_color: Color = Color(0.95, 0.96, 1.0, 0.92)
	var sprite_tint: Color = Color.WHITE

	if not linked_ally_id.is_empty():
		if GameState.is_ally_recruited(linked_ally_id):
			label_text = "%s [IN PARTY]" % npc_name
			label_color = Color(0.55, 1.0, 0.72, 1.0)
			sprite_tint = recruited_tint
		elif GameState.is_ally_locked(linked_ally_id):
			label_text = "%s [LOCKED]" % npc_name
			label_color = Color(0.95, 0.48, 0.52, 0.92)
			sprite_tint = locked_tint

	_sprite.modulate = sprite_tint
	if _name_label != null:
		_name_label.visible = show_nameplate
		_name_label.text = label_text
		_name_label.add_theme_color_override("font_color", label_color)


func _create_placeholder_texture() -> ImageTexture:
	var width: int = 16
	var height: int = 22
	var img := Image.create(width, height, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	# Ground shadow
	img.fill_rect(Rect2i(3, 19, 10, 3), Color(0.0, 0.0, 0.0, 0.35))

	# Dark outline
	img.fill_rect(Rect2i(3, 1, 10, 8), Color(0.16, 0.12, 0.14, 1.0))
	img.fill_rect(Rect2i(2, 8, 12, 11), Color(0.16, 0.12, 0.14, 1.0))

	# Hood / hair & face
	img.fill_rect(Rect2i(4, 2, 8, 3), hair_color)
	img.fill_rect(Rect2i(4, 5, 8, 4), Color(0.94, 0.78, 0.64, 1.0))

	# Eyes
	img.fill_rect(Rect2i(5, 6, 1, 2), Color(0.14, 0.10, 0.10, 1.0))
	img.fill_rect(Rect2i(10, 6, 1, 2), Color(0.14, 0.10, 0.10, 1.0))

	# Cloak, shoulder trim & sash
	img.fill_rect(Rect2i(3, 9, 10, 8), cloak_color)
	img.fill_rect(Rect2i(4, 9, 8, 2), trim_color)
	img.fill_rect(Rect2i(6, 11, 4, 6), sash_color)

	# Boots
	img.fill_rect(Rect2i(4, 17, 3, 2), Color(0.24, 0.16, 0.12, 1.0))
	img.fill_rect(Rect2i(9, 17, 3, 2), Color(0.24, 0.16, 0.12, 1.0))

	return ImageTexture.create_from_image(img)

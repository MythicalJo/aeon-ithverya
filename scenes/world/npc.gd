extends StaticBody2D

## Interactable NPC with procedural placeholder sprite, Area2D proximity trigger,
## floating [E] Talk prompt, optional nameplate, JSON branching dialogue support,
## floating [BOND]/[TALK] status tag, and live visual reactivity for allies & bonds.

@export var npc_name: String = "Archivist Mira"
@export var dialogue_id: String = ""
@export var dialogue_lines: Array[String] = [
	"Welcome to the Aeon of Ithverya graybox hub, {name:hero_1}! Walk behind those stone pillars to test the 2D Y-sorting.",
	"Your movement is locked while we talk, and you can press F1 at any time to inspect Chapter, Phase, BP, Bonds, and active Flags.",
	"Talk to {name:hero_3} or {name:hero_2} during Afternoon to test competing missable Bond Events, or invite them and {name:hero_5}/{name:hero_4} to test a 3-hero battle!"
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

@export_group("Bond System")
@export var bond_character_id: String = ""
@export var show_bond_status_tag: bool = false
@export var bond_tag_text: String = "[BOND]"
@export var talk_tag_text: String = "[TALK]"
@export var bond_tag_text_color: Color = Color(1.0, 0.88, 0.34, 1.0)
@export var bond_tag_border_color: Color = Color(1.0, 0.82, 0.26, 0.96)
@export var talk_tag_text_color: Color = Color(0.82, 0.90, 0.98, 0.92)
@export var talk_tag_border_color: Color = Color(0.42, 0.54, 0.70, 0.82)

@export_group("Prompt Layout")
@export var prompt_top_with_tag: float = -62.0
@export var prompt_bottom_with_tag: float = -48.0
@export var prompt_top_no_tag: float = -48.0
@export var prompt_bottom_no_tag: float = -34.0

@onready var _sprite: Sprite2D = $Sprite
@onready var _interaction_area: Area2D = $InteractionArea
@onready var _prompt_panel: PanelContainer = $InteractPrompt
@onready var _prompt_label: Label = $InteractPrompt/Label
@onready var _name_label: Label = $NameLabel
@onready var _status_tag_panel: PanelContainer = $StatusTag
@onready var _status_tag_label: Label = $StatusTag/Label

var _player_in_range: bool = false
var _status_tag_style: StyleBoxFlat = null


func _ready() -> void:
	_sprite.texture = _create_placeholder_texture()
	_prompt_panel.visible = false
	if _status_tag_panel != null:
		var base_style := _status_tag_panel.get_theme_stylebox("panel") as StyleBoxFlat
		if base_style != null:
			_status_tag_style = base_style.duplicate() as StyleBoxFlat
			_status_tag_panel.add_theme_stylebox_override("panel", _status_tag_style)

	_interaction_area.body_entered.connect(_on_body_entered)
	_interaction_area.body_exited.connect(_on_body_exited)
	GameState.dialogue_state_changed.connect(_on_dialogue_state_changed)
	GameState.party_menu_state_changed.connect(_on_dialogue_state_changed)
	GameState.pause_state_changed.connect(_on_dialogue_state_changed)
	GameState.party_changed.connect(_refresh_reactivity_visuals)
	FlagManager.flag_changed.connect(_on_flag_changed)
	CalendarManager.phase_changed.connect(_on_phase_changed)
	CalendarManager.bonding_points_changed.connect(_on_bp_changed)
	BondManager.bonds_changed.connect(_refresh_reactivity_visuals)
	InputManager.bindings_changed.connect(_update_prompt_visibility)
	_refresh_reactivity_visuals()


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
		if not bond_character_id.is_empty():
			var avail_event: BondEventData = BondManager.get_available_event(bond_character_id)
			if avail_event != null and not avail_event.dialogue_id.is_empty():
				GameState.start_dialogue_tree(avail_event.dialogue_id)
				return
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


func _on_phase_changed(_chapter: int, _new_phase_name: String, _bp: int) -> void:
	_refresh_reactivity_visuals()


func _on_bp_changed(_current_bp: int, _max_bp: int) -> void:
	_refresh_reactivity_visuals()


func _update_prompt_visibility() -> void:
	_prompt_panel.visible = (
		_player_in_range
		and not GameState.is_in_dialogue
		and not GameState.is_in_party_menu
		and not GameState.is_paused
	)
	if _prompt_label != null:
		var has_bond: bool = not bond_character_id.is_empty() and BondManager.get_available_event(bond_character_id) != null
		var interact_badge: String = InputManager.get_action_badge_text("interact")
		_prompt_label.text = "%s Bond" % interact_badge if has_bond else "%s Talk" % interact_badge
	if _prompt_panel != null:
		if _status_tag_panel != null and _status_tag_panel.visible:
			_prompt_panel.offset_top = prompt_top_with_tag
			_prompt_panel.offset_bottom = prompt_bottom_with_tag
		else:
			_prompt_panel.offset_top = prompt_top_no_tag
			_prompt_panel.offset_bottom = prompt_bottom_no_tag


func _refresh_reactivity_visuals() -> void:
	var resolved_name: String = GameState.resolve_name_tokens(npc_name)
	var label_text: String = resolved_name
	var label_color: Color = Color(0.95, 0.96, 1.0, 0.92)
	var sprite_tint: Color = Color.WHITE

	if not linked_ally_id.is_empty():
		if GameState.is_ally_recruited(linked_ally_id):
			label_text = "%s [IN PARTY]" % resolved_name
			label_color = Color(0.55, 1.0, 0.72, 1.0)
			sprite_tint = recruited_tint
		elif GameState.is_ally_locked(linked_ally_id):
			label_text = "%s [LOCKED]" % resolved_name
			label_color = Color(0.95, 0.48, 0.52, 0.92)
			sprite_tint = locked_tint

	var has_bond_event: bool = false
	if not bond_character_id.is_empty():
		has_bond_event = BondManager.get_available_event(bond_character_id) != null
		var rank: int = BondManager.get_bond_rank(bond_character_id)
		if rank > 0:
			label_text = "%s [Rank %d]" % [label_text, rank]
			label_color = Color(1.0, 0.90, 0.42, 1.0)

	if _status_tag_panel != null and _status_tag_label != null:
		if show_bond_status_tag and not bond_character_id.is_empty():
			_status_tag_panel.visible = true
			if has_bond_event:
				_status_tag_label.text = bond_tag_text
				_status_tag_label.add_theme_color_override("font_color", bond_tag_text_color)
				if _status_tag_style != null:
					_status_tag_style.border_color = bond_tag_border_color
			else:
				_status_tag_label.text = talk_tag_text
				_status_tag_label.add_theme_color_override("font_color", talk_tag_text_color)
				if _status_tag_style != null:
					_status_tag_style.border_color = talk_tag_border_color
		else:
			_status_tag_panel.visible = false

	_sprite.modulate = sprite_tint
	if _name_label != null:
		_name_label.visible = show_nameplate
		_name_label.text = label_text
		_name_label.add_theme_color_override("font_color", label_color)

	_update_prompt_visibility()


func _create_placeholder_texture() -> ImageTexture:
	# 16x32 solo-dev scale bounding box anchored at bottom-center (Sprite.position.y = -16)
	var width: int = 16
	var height: int = 32
	var img := Image.create(width, height, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var outline := Color(0.16, 0.12, 0.14, 1.0)
	var skin := Color(0.94, 0.78, 0.64, 1.0)
	var eye := Color(0.14, 0.10, 0.10, 1.0)
	var boots := Color(0.24, 0.16, 0.12, 1.0)

	# Ground shadow
	img.fill_rect(Rect2i(3, 29, 10, 3), Color(0.0, 0.0, 0.0, 0.35))

	# Dark outline (head + cloak + boots)
	img.fill_rect(Rect2i(3, 2, 10, 11), outline)
	img.fill_rect(Rect2i(2, 12, 12, 14), outline)
	img.fill_rect(Rect2i(4, 25, 3, 6), outline)
	img.fill_rect(Rect2i(9, 25, 3, 6), outline)

	# Hood / hair & face
	img.fill_rect(Rect2i(4, 3, 8, 4), hair_color)
	img.fill_rect(Rect2i(4, 7, 8, 5), skin)

	# Eyes
	img.fill_rect(Rect2i(5, 8, 1, 2), eye)
	img.fill_rect(Rect2i(10, 8, 1, 2), eye)

	# Cloak, shoulder trim & sash
	img.fill_rect(Rect2i(3, 13, 10, 12), cloak_color)
	img.fill_rect(Rect2i(4, 13, 8, 2), trim_color)
	img.fill_rect(Rect2i(7, 15, 2, 10), sash_color)

	# Boots
	img.fill_rect(Rect2i(4, 26, 3, 4), boots)
	img.fill_rect(Rect2i(9, 26, 3, 4), boots)

	return ImageTexture.create_from_image(img)

extends CanvasLayer

## Data-driven branching dialogue box.
## Supports both legacy linear lines (GameState.dialogue_requested) and JSON dialogue
## trees in res://data/dialogue/*.json (GameState.dialogue_tree_requested) with
## conditional starting nodes, conditional choice filtering, keyboard/gamepad
## navigation, and reactivity effects (set_flag, add_flag_int, add_item,
## recruit_ally, lock_ally, complete_bond_event, advance_phase).

const DIALOGUE_DIR := "res://data/dialogue/"

@onready var _root: Control = $Root
@onready var _choice_margin: MarginContainer = $Root/DialogStack/ChoiceMargin
@onready var _choice_list: VBoxContainer = $Root/DialogStack/ChoiceMargin/ChoicePanel/ChoiceList
@onready var _speaker_label: Label = $Root/DialogStack/BoxPanel/VBox/SpeakerLabel
@onready var _body_label: Label = $Root/DialogStack/BoxPanel/VBox/BodyLabel
@onready var _prompt_label: Label = $Root/DialogStack/BoxPanel/VBox/PromptLabel

# Shared state
var _is_open: bool = false
var _opened_frame: int = -1
var _using_tree: bool = false

# Linear mode state
var _lines: Array[String] = []
var _current_index: int = 0

# Branching JSON tree mode state
var _tree_nodes: Dictionary = {}
var _current_node_id: String = ""
var _current_node: Dictionary = {}
var _node_pages: Array[String] = []
var _node_page_index: int = 0
var _visible_choices: Array[Dictionary] = []
var _choice_buttons: Array[Button] = []
var _choice_cursor: int = 0
var _choice_empty_style: StyleBoxEmpty = StyleBoxEmpty.new()


func _ready() -> void:
	_root.visible = false
	_choice_margin.visible = false
	_choice_empty_style.content_margin_left = 2.0
	_choice_empty_style.content_margin_top = 1.0
	_choice_empty_style.content_margin_right = 2.0
	_choice_empty_style.content_margin_bottom = 1.0
	GameState.dialogue_requested.connect(_on_dialogue_requested)
	GameState.dialogue_tree_requested.connect(_on_dialogue_tree_requested)


func _unhandled_input(event: InputEvent) -> void:
	if not _is_open:
		return
	if Engine.get_process_frames() == _opened_frame:
		return

	if _is_showing_choices():
		if event.is_action_pressed("combat_up"):
			get_viewport().set_input_as_handled()
			_move_choice_cursor(-1)
			return
		if event.is_action_pressed("combat_down"):
			get_viewport().set_input_as_handled()
			_move_choice_cursor(1)
			return
		if event.is_action_pressed("interact") or event.is_action_pressed("combat_confirm"):
			get_viewport().set_input_as_handled()
			_select_choice(_choice_cursor)
			return
		return

	if event.is_action_pressed("interact") or event.is_action_pressed("combat_confirm"):
		get_viewport().set_input_as_handled()
		if _using_tree:
			_advance_tree_node()
		else:
			_advance_linear_dialogue()


# ==============================================================================
# LEGACY LINEAR DIALOGUE MODE
# ==============================================================================

func _on_dialogue_requested(speaker: String, lines: Array[String]) -> void:
	if lines.is_empty():
		GameState.end_dialogue()
		return
	_using_tree = false
	_choice_margin.visible = false
	_visible_choices.clear()
	_clear_choice_buttons()
	_speaker_label.text = GameState.resolve_name_tokens(speaker)
	_lines = lines.duplicate()
	_current_index = 0
	_is_open = true
	_opened_frame = Engine.get_process_frames()
	_root.visible = true
	_display_linear_line()


func _display_linear_line() -> void:
	_body_label.text = GameState.resolve_name_tokens(_lines[_current_index])
	var step_text: String = "(%d/%d)" % [_current_index + 1, _lines.size()]
	if _current_index < _lines.size() - 1:
		_prompt_label.text = "[E / Enter / Space] Next %s" % step_text
	else:
		_prompt_label.text = "[E / Enter / Space] Close %s" % step_text


func _advance_linear_dialogue() -> void:
	_current_index += 1
	if _current_index >= _lines.size():
		_close_dialogue()
	else:
		_display_linear_line()


# ==============================================================================
# JSON BRANCHING DIALOGUE TREE MODE
# ==============================================================================

func _on_dialogue_tree_requested(dialogue_id: String, start_node: String) -> void:
	var tree_data: Dictionary = _load_dialogue_tree(dialogue_id)
	if tree_data.is_empty():
		push_warning("DialogueBox: Could not load dialogue tree '%s'" % dialogue_id)
		GameState.end_dialogue()
		return

	var nodes_variant: Variant = tree_data.get("nodes", {})
	if not (nodes_variant is Dictionary) or (nodes_variant as Dictionary).is_empty():
		push_warning("DialogueBox: Dialogue tree '%s' has no 'nodes' dictionary" % dialogue_id)
		GameState.end_dialogue()
		return

	_tree_nodes = nodes_variant as Dictionary
	var resolved_start: String = _resolve_start_node(tree_data, start_node)
	if resolved_start.is_empty() or not _tree_nodes.has(resolved_start):
		push_warning("DialogueBox: Start node '%s' not found in '%s'" % [resolved_start, dialogue_id])
		GameState.end_dialogue()
		return

	_using_tree = true
	_is_open = true
	_opened_frame = Engine.get_process_frames()
	_root.visible = true
	_enter_tree_node(resolved_start)


func _load_dialogue_tree(dialogue_id: String) -> Dictionary:
	var path: String = dialogue_id
	if not path.begins_with("res://"):
		path = DIALOGUE_DIR + dialogue_id
	if not path.ends_with(".json"):
		path += ".json"
	if not FileAccess.file_exists(path):
		push_warning("DialogueBox: Dialogue JSON not found at '%s'" % path)
		return {}

	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("DialogueBox: Failed to open '%s'" % path)
		return {}
	var raw_text: String = file.get_as_text()
	file.close()

	var parsed: Variant = JSON.parse_string(raw_text)
	if not (parsed is Dictionary):
		push_warning("DialogueBox: Invalid JSON root in '%s'" % path)
		return {}

	var root_dict: Dictionary = parsed as Dictionary
	var key_id: String = dialogue_id.get_file().get_basename()
	if root_dict.has(key_id) and root_dict[key_id] is Dictionary:
		return root_dict[key_id] as Dictionary
	if root_dict.has("nodes"):
		return root_dict
	if root_dict.size() == 1:
		var only_val: Variant = root_dict.values()[0]
		if only_val is Dictionary and (only_val as Dictionary).has("nodes"):
			return only_val as Dictionary
	return {}


func _resolve_start_node(tree_data: Dictionary, explicit_start: String) -> String:
	if not explicit_start.is_empty() and _tree_nodes.has(explicit_start):
		return explicit_start

	var entry_nodes: Variant = tree_data.get("entry_nodes", [])
	if entry_nodes is Array:
		for entry: Variant in entry_nodes:
			if not (entry is Dictionary):
				continue
			var entry_dict: Dictionary = entry as Dictionary
			var conds: Variant = entry_dict.get("conditions", [])
			var passes: bool = true
			if conds is Array:
				passes = FlagManager.evaluate_conditions(conds as Array)
			if passes:
				var candidate: String = str(entry_dict.get("node", ""))
				if not candidate.is_empty() and _tree_nodes.has(candidate):
					return candidate

	if _tree_nodes.has("start"):
		return "start"
	return ""


func _enter_tree_node(node_id: String) -> void:
	if node_id.is_empty() or not _tree_nodes.has(node_id):
		_close_dialogue()
		return

	var node_variant: Variant = _tree_nodes[node_id]
	if not (node_variant is Dictionary):
		_close_dialogue()
		return

	_current_node_id = node_id
	_current_node = node_variant as Dictionary

	var node_effects: Variant = _current_node.get("effects", [])
	if node_effects is Array:
		_execute_effects(node_effects as Array)

	_speaker_label.text = GameState.resolve_name_tokens(str(_current_node.get("speaker", "")))

	_node_pages.clear()
	var text_variant: Variant = _current_node.get("text", "")
	if text_variant is Array:
		for line: Variant in text_variant:
			_node_pages.append(str(line))
	else:
		_node_pages.append(str(text_variant))
	if _node_pages.is_empty():
		_node_pages.append("")

	_node_page_index = 0
	_display_tree_page()


func _display_tree_page() -> void:
	_body_label.text = GameState.resolve_name_tokens(_node_pages[_node_page_index])
	var on_last_page: bool = _node_page_index >= _node_pages.size() - 1

	_visible_choices.clear()
	if on_last_page:
		var raw_choices: Variant = _current_node.get("choices", [])
		if raw_choices is Array:
			for choice_var: Variant in raw_choices:
				if not (choice_var is Dictionary):
					continue
				var choice: Dictionary = choice_var as Dictionary
				var conds: Variant = choice.get("conditions", [])
				var passes: bool = true
				if conds is Array:
					passes = FlagManager.evaluate_conditions(conds as Array)
				if passes:
					_visible_choices.append(choice)

	if not _visible_choices.is_empty():
		_choice_cursor = 0
		_choice_margin.visible = true
		_build_choice_buttons()
		_prompt_label.text = "[W/S/Arrows] Choose   [E / Enter / Space] Select"
	else:
		_choice_margin.visible = false
		_clear_choice_buttons()
		var has_more_pages: bool = not on_last_page
		var has_next_node: bool = not _resolve_next_node_id().is_empty()
		if has_more_pages or has_next_node:
			_prompt_label.text = "[E / Enter / Space] Next"
		else:
			_prompt_label.text = "[E / Enter / Space] Close"


func _is_showing_choices() -> bool:
	return _using_tree and _choice_margin.visible and not _visible_choices.is_empty()


func _clear_choice_buttons() -> void:
	_choice_buttons.clear()
	for child: Node in _choice_list.get_children():
		_choice_list.remove_child(child)
		child.queue_free()


func _build_choice_buttons() -> void:
	_clear_choice_buttons()
	for i: int in range(_visible_choices.size()):
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.focus_mode = Control.FOCUS_NONE
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.add_theme_font_size_override("font_size", 8)
		btn.add_theme_stylebox_override("normal", _choice_empty_style)
		btn.add_theme_stylebox_override("hover", _choice_empty_style)
		btn.add_theme_stylebox_override("pressed", _choice_empty_style)
		btn.add_theme_stylebox_override("focus", _choice_empty_style)
		btn.mouse_entered.connect(_set_choice_cursor.bind(i))
		btn.pressed.connect(_select_choice.bind(i))
		_choice_list.add_child(btn)
		_choice_buttons.append(btn)
	_update_choice_selection_visuals()


func _update_choice_selection_visuals() -> void:
	for i: int in range(_choice_buttons.size()):
		var btn: Button = _choice_buttons[i]
		var choice: Dictionary = _visible_choices[i]
		var is_selected: bool = i == _choice_cursor
		var prefix: String = "> " if is_selected else "  "
		btn.text = prefix + GameState.resolve_name_tokens(str(choice.get("label", "...")))
		var text_color: Color = Color(1.0, 0.90, 0.35, 1.0) if is_selected else Color(0.90, 0.93, 1.0, 1.0)
		btn.add_theme_color_override("font_color", text_color)
		btn.add_theme_color_override("font_hover_color", Color(1.0, 0.94, 0.55, 1.0))
		btn.add_theme_color_override("font_pressed_color", Color(1.0, 0.96, 0.65, 1.0))


func _move_choice_cursor(delta: int) -> void:
	if _visible_choices.is_empty():
		return
	_choice_cursor = (_choice_cursor + delta + _visible_choices.size()) % _visible_choices.size()
	_update_choice_selection_visuals()


func _set_choice_cursor(index: int) -> void:
	if index < 0 or index >= _visible_choices.size() or index == _choice_cursor:
		return
	_choice_cursor = index
	_update_choice_selection_visuals()


func _select_choice(index: int) -> void:
	if index < 0 or index >= _visible_choices.size():
		return
	var choice: Dictionary = _visible_choices[index]
	var effects: Variant = choice.get("effects", [])
	if effects is Array:
		_execute_effects(effects as Array)

	var next_id: String = _resolve_choice_next_id(choice)
	if next_id.is_empty():
		_close_dialogue()
	else:
		_enter_tree_node(next_id)


func _resolve_choice_next_id(choice: Dictionary) -> String:
	var branches: Variant = choice.get("branches", [])
	if branches is Array:
		for branch_var: Variant in branches:
			if not (branch_var is Dictionary):
				continue
			var branch: Dictionary = branch_var as Dictionary
			var conds: Variant = branch.get("conditions", [])
			var passes: bool = true
			if conds is Array:
				passes = FlagManager.evaluate_conditions(conds as Array)
			if passes:
				return str(branch.get("next", ""))
	var raw_next: Variant = choice.get("next", null)
	return "" if raw_next == null else str(raw_next)


func _resolve_next_node_id() -> String:
	var branches: Variant = _current_node.get("branches", [])
	if branches is Array:
		for branch_var: Variant in branches:
			if not (branch_var is Dictionary):
				continue
			var branch: Dictionary = branch_var as Dictionary
			var conds: Variant = branch.get("conditions", [])
			var passes: bool = true
			if conds is Array:
				passes = FlagManager.evaluate_conditions(conds as Array)
			if passes:
				return str(branch.get("next", ""))
	var raw_next: Variant = _current_node.get("next", null)
	return "" if raw_next == null else str(raw_next)


func _advance_tree_node() -> void:
	if _node_page_index < _node_pages.size() - 1:
		_node_page_index += 1
		_display_tree_page()
		return

	var next_id: String = _resolve_next_node_id()
	if next_id.is_empty():
		_close_dialogue()
	else:
		_enter_tree_node(next_id)


func _execute_effects(effects: Array) -> void:
	for effect_var: Variant in effects:
		if not (effect_var is Dictionary):
			continue
		var effect: Dictionary = effect_var as Dictionary
		var effect_type: String = str(effect.get("type", ""))
		match effect_type:
			"set_flag":
				var flag_name: String = str(effect.get("flag", ""))
				if not flag_name.is_empty():
					FlagManager.set_flag(flag_name, effect.get("value", true))
			"add_flag_int":
				var flag_name: String = str(effect.get("flag", ""))
				if not flag_name.is_empty():
					FlagManager.add_flag_int(flag_name, int(effect.get("delta", 1)))
			"add_item":
				var item_id: String = str(effect.get("item_id", ""))
				if not item_id.is_empty():
					GameState.add_item(item_id)
			"recruit_ally":
				var path_or_id: String = str(
					effect.get("character_resource_path", effect.get("character_path", effect.get("character_id", "")))
				)
				if not path_or_id.is_empty():
					GameState.recruit_ally(path_or_id)
			"lock_ally":
				var ally_id: String = str(effect.get("character_id", ""))
				if not ally_id.is_empty():
					GameState.lock_ally(ally_id)
			"complete_bond_event":
				var event_id: String = str(effect.get("event_id", ""))
				if not event_id.is_empty():
					BondManager.complete_bond_event(event_id)
			"advance_phase":
				CalendarManager.advance_phase()
			"load_next_chapter":
				var route_key: String = str(effect.get("route_key", ""))
				if not route_key.is_empty():
					GameState.load_next_chapter(route_key)
			"transition_scene":
				var scene_path: String = str(effect.get("scene_path", ""))
				if not scene_path.is_empty():
					GameState.call_deferred("transition_to_world_scene", scene_path, true)
			"new_run":
				GameState.reset_for_new_run()
			_:
				push_warning("DialogueBox: Unknown dialogue effect type '%s'" % effect_type)


func _close_dialogue() -> void:
	_is_open = false
	_using_tree = false
	_lines.clear()
	_current_index = 0
	_tree_nodes.clear()
	_current_node_id = ""
	_current_node.clear()
	_node_pages.clear()
	_node_page_index = 0
	_visible_choices.clear()
	_choice_cursor = 0
	_choice_margin.visible = false
	_clear_choice_buttons()
	_root.visible = false
	GameState.end_dialogue()

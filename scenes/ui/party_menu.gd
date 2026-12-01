extends CanvasLayer

## Party Swap UI overlay toggled with [P] or [Tab] during hub exploration.
## Left column shows Active Party (Slot 1 locked for the main hero);
## Right column shows Benched Roster members + option to unequip/bench Slots 2-3.
## Also displays a brief toast when a newly recruited ally overflows to the bench.

enum FocusColumn {
	ACTIVE,
	BENCH,
}

@export_group("Toast")
@export_range(0.5, 10.0, 0.25) var bench_toast_duration: float = 3.5
@export_range(0.5, 6.0, 0.25) var heal_toast_duration: float = 2.0

@onready var _root: Control = $Root
@onready var _toast_panel: PanelContainer = $ToastPanel
@onready var _toast_label: Label = $ToastPanel/ToastLabel
@onready var _count_label: Label = $Root/MainPanel/VBox/HeaderRow/CountLabel
@onready var _active_list: VBoxContainer = $Root/MainPanel/VBox/Columns/ActiveColumn/VBox/ActiveList
@onready var _bench_list: VBoxContainer = $Root/MainPanel/VBox/Columns/BenchColumn/VBox/BenchList
@onready var _detail_label: Label = $Root/MainPanel/VBox/DetailLabel

var _is_open: bool = false
var _focus_column: FocusColumn = FocusColumn.ACTIVE
var _active_cursor: int = 1
var _bench_cursor: int = 0
var _selected_active_slot: int = -1
var _bench_entries: Array[Dictionary] = []
var _status_override: String = ""
var _empty_style: StyleBoxEmpty = StyleBoxEmpty.new()
var _toast_timer: float = 0.0


func _ready() -> void:
	_root.visible = false
	_toast_panel.visible = false
	_empty_style.content_margin_left = 3.0
	_empty_style.content_margin_top = 2.0
	_empty_style.content_margin_right = 3.0
	_empty_style.content_margin_bottom = 2.0
	GameState.party_changed.connect(_on_party_changed)
	GameState.ally_benched_on_recruit.connect(_on_ally_benched_on_recruit)
	GameState.party_healed.connect(_on_party_healed)


func _process(delta: float) -> void:
	if _toast_timer > 0.0 and not GameState.is_in_dialogue:
		_toast_timer = maxf(0.0, _toast_timer - delta)
		if _toast_timer <= 0.0:
			_toast_panel.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if GameState.is_in_battle or GameState.is_in_dialogue or GameState.is_paused:
		return

	if event.is_action_pressed("party_menu_toggle"):
		get_viewport().set_input_as_handled()
		if _is_open:
			_close()
		else:
			_open()
		return

	if not _is_open:
		return

	if event.is_action_pressed("combat_cancel"):
		get_viewport().set_input_as_handled()
		if _selected_active_slot != -1 and _focus_column == FocusColumn.BENCH:
			_selected_active_slot = -1
			_focus_column = FocusColumn.ACTIVE
			_status_override = ""
			_refresh()
		else:
			_close()
		return

	if event.is_action_pressed("combat_left"):
		get_viewport().set_input_as_handled()
		_focus_column = FocusColumn.ACTIVE
		_status_override = ""
		_refresh()
		return

	if event.is_action_pressed("combat_right"):
		get_viewport().set_input_as_handled()
		if not _bench_entries.is_empty():
			_focus_column = FocusColumn.BENCH
			_status_override = ""
			_refresh()
		return

	if event.is_action_pressed("combat_up"):
		get_viewport().set_input_as_handled()
		_move_cursor(-1)
		return

	if event.is_action_pressed("combat_down"):
		get_viewport().set_input_as_handled()
		_move_cursor(1)
		return

	if event.is_action_pressed("combat_hero_2"):
		get_viewport().set_input_as_handled()
		if _focus_column == FocusColumn.ACTIVE:
			_bench_slot(_active_cursor)
		elif _selected_active_slot != -1:
			_bench_slot(_selected_active_slot)
		return

	if event.is_action_pressed("interact") or event.is_action_pressed("combat_confirm"):
		get_viewport().set_input_as_handled()
		_confirm_selection()


func _open() -> void:
	_is_open = true
	_toast_panel.visible = false
	_toast_timer = 0.0
	GameState.is_in_party_menu = true
	_focus_column = FocusColumn.ACTIVE
	_active_cursor = mini(1, maxi(0, GameState.max_active_party_size - 1))
	_bench_cursor = 0
	_selected_active_slot = -1
	_status_override = ""
	_root.visible = true
	_refresh()


func _close() -> void:
	_is_open = false
	_selected_active_slot = -1
	_status_override = ""
	_root.visible = false
	GameState.is_in_party_menu = false


func _on_party_changed() -> void:
	if _is_open:
		_refresh()


func _on_ally_benched_on_recruit(character: CharacterData) -> void:
	if character == null:
		return
	_toast_label.text = "Party full (%d/%d)! %s sent to Bench — press [P] to swap." % [
		GameState.active_party.size(),
		GameState.max_active_party_size,
		character.display_name,
	]
	_toast_panel.visible = true
	_toast_timer = bench_toast_duration


func _on_party_healed() -> void:
	_toast_label.text = "PARTY HEALED!"
	_toast_panel.visible = true
	_toast_timer = heal_toast_duration


func _move_cursor(delta: int) -> void:
	_status_override = ""
	if _focus_column == FocusColumn.ACTIVE:
		var slot_count: int = maxi(1, GameState.max_active_party_size)
		_active_cursor = (_active_cursor + delta + slot_count) % slot_count
	else:
		if not _bench_entries.is_empty():
			_bench_cursor = (_bench_cursor + delta + _bench_entries.size()) % _bench_entries.size()
	_refresh()


func _confirm_selection() -> void:
	if _focus_column == FocusColumn.ACTIVE:
		_on_active_slot_activated(_active_cursor)
	else:
		_on_bench_entry_activated(_bench_cursor)


func _is_slot_occupied_and_unlocked(slot_idx: int) -> bool:
	if slot_idx < 0 or slot_idx >= GameState.active_party.size():
		return false
	var occupant: CharacterData = GameState.active_party[slot_idx]
	return occupant != null and not occupant.is_locked_in_party


func _bench_slot(slot_idx: int) -> void:
	if slot_idx < GameState.active_party.size():
		var occupant: CharacterData = GameState.active_party[slot_idx]
		if occupant != null and occupant.is_locked_in_party:
			_status_override = "%s is [LOCKED] in Slot 1 and cannot be benched." % occupant.display_name
			_refresh()
			return
	if GameState.bench_active_slot(slot_idx):
		_selected_active_slot = -1
		_focus_column = FocusColumn.ACTIVE
		_status_override = "Moved Slot %d hero to the Bench." % (slot_idx + 1)
	else:
		_status_override = "Slot %d is already empty." % (slot_idx + 1)
	_refresh()


func _on_active_slot_activated(slot_idx: int) -> void:
	_active_cursor = slot_idx
	if slot_idx < GameState.active_party.size():
		var occupant: CharacterData = GameState.active_party[slot_idx]
		if occupant != null and occupant.is_locked_in_party:
			_status_override = "%s is [LOCKED] in Slot 1 and cannot be swapped or benched." % occupant.display_name
			_refresh()
			return

	_selected_active_slot = slot_idx
	_build_bench_entries()
	if _bench_entries.is_empty():
		_status_override = "No benched heroes available to swap right now."
	else:
		_focus_column = FocusColumn.BENCH
		_bench_cursor = clampi(_bench_cursor, 0, _bench_entries.size() - 1)
		_status_override = "Pick a Bench hero (or Unequip) for Active Slot %d." % (slot_idx + 1)
	_refresh()


func _on_bench_entry_activated(entry_idx: int) -> void:
	if entry_idx < 0 or entry_idx >= _bench_entries.size():
		return
	_bench_cursor = entry_idx
	var entry: Dictionary = _bench_entries[entry_idx]
	var kind: String = str(entry.get("kind", ""))

	if kind == "unequip":
		var unequip_slot: int = int(entry.get("slot_index", _selected_active_slot))
		_bench_slot(unequip_slot)
		return

	var bench_char: CharacterData = entry.get("character", null) as CharacterData
	if bench_char == null:
		return

	var target_slot: int = _selected_active_slot
	if target_slot == -1:
		target_slot = _active_cursor
	if target_slot == 0 and not GameState.active_party.is_empty() and GameState.active_party[0] != null and GameState.active_party[0].is_locked_in_party:
		target_slot = 1 if GameState.max_active_party_size > 1 else 0

	if GameState.swap_party_member(target_slot, bench_char.character_id):
		_selected_active_slot = -1
		_focus_column = FocusColumn.ACTIVE
		_active_cursor = clampi(target_slot, 0, maxi(0, GameState.max_active_party_size - 1))
		_status_override = "Placed %s into Active Slot %d!" % [bench_char.display_name, mini(target_slot + 1, GameState.active_party.size())]
	else:
		_status_override = "Slot %d cannot be swapped (Hero is locked)." % (target_slot + 1)
	_refresh()


func _build_bench_entries() -> void:
	_bench_entries.clear()
	var bench_members: Array[CharacterData] = GameState.get_bench_roster()
	for member: CharacterData in bench_members:
		if member != null:
			_bench_entries.append({
				"kind": "character",
				"character": member,
			})
	var candidate_slot: int = _selected_active_slot if _selected_active_slot != -1 else _active_cursor
	if _is_slot_occupied_and_unlocked(candidate_slot):
		var occupant: CharacterData = GameState.active_party[candidate_slot]
		_bench_entries.append({
			"kind": "unequip",
			"slot_index": candidate_slot,
			"character": occupant,
		})


func _refresh() -> void:
	_active_cursor = clampi(_active_cursor, 0, maxi(0, GameState.max_active_party_size - 1))
	_build_bench_entries()
	_bench_cursor = clampi(_bench_cursor, 0, maxi(0, _bench_entries.size() - 1))

	_count_label.text = "Active %d/%d | Roster %d" % [
		GameState.active_party.size(),
		GameState.max_active_party_size,
		GameState.recruited_roster.size(),
	]

	_clear_box(_active_list)
	for i: int in range(GameState.max_active_party_size):
		var member: CharacterData = GameState.active_party[i] if i < GameState.active_party.size() else null
		var is_focused: bool = (_focus_column == FocusColumn.ACTIVE and _active_cursor == i)
		var is_picked: bool = (_selected_active_slot == i)
		var prefix: String = "> " if is_focused else ("* " if is_picked else "  ")
		var label_text: String
		var color: Color

		if member != null:
			var lock_tag: String = " [LOCKED]" if member.is_locked_in_party else ""
			var power_summary: String = _format_power_tags(member)
			label_text = "%s%d. %s%s%s" % [prefix, i + 1, member.display_name, power_summary, lock_tag]
			if member.is_locked_in_party:
				color = Color(0.66, 0.90, 1.0, 1.0) if is_focused else Color(0.55, 0.78, 0.90, 1.0)
			elif is_picked:
				color = Color(0.52, 1.0, 0.68, 1.0)
			elif is_focused:
				color = Color(1.0, 0.90, 0.35, 1.0)
			else:
				color = Color(0.92, 0.95, 1.0, 1.0)
		else:
			label_text = "%s%d. (Empty Slot)" % [prefix, i + 1]
			color = Color(1.0, 0.90, 0.35, 1.0) if is_focused else Color(0.55, 0.58, 0.66, 1.0)

		var btn := _make_row_button(label_text, color)
		btn.pressed.connect(_on_active_slot_activated.bind(i))
		_active_list.add_child(btn)

	_clear_box(_bench_list)
	if _bench_entries.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "  (No heroes on bench)"
		empty_lbl.add_theme_font_size_override("font_size", 8)
		empty_lbl.add_theme_color_override("font_color", Color(0.56, 0.60, 0.68, 1.0))
		_bench_list.add_child(empty_lbl)
	else:
		for j: int in range(_bench_entries.size()):
			var entry: Dictionary = _bench_entries[j]
			var is_focused: bool = (_focus_column == FocusColumn.BENCH and _bench_cursor == j)
			var prefix: String = "> " if is_focused else "  "
			var text: String
			var color: Color
			if str(entry.get("kind", "")) == "unequip":
				var occupant: CharacterData = entry.get("character", null) as CharacterData
				var occ_name: String = occupant.display_name if occupant != null else "Ally"
				text = "%s[Bench %s (Slot %d)]" % [prefix, occ_name, int(entry.get("slot_index", 1)) + 1]
				color = Color(1.0, 0.68, 0.52, 1.0) if is_focused else Color(0.88, 0.56, 0.48, 1.0)
			else:
				var bench_char: CharacterData = entry.get("character", null) as CharacterData
				text = "%s%s%s" % [prefix, bench_char.display_name, _format_power_tags(bench_char)]
				color = Color(1.0, 0.90, 0.35, 1.0) if is_focused else Color(0.92, 0.95, 1.0, 1.0)
			var btn := _make_row_button(text, color)
			btn.pressed.connect(_on_bench_entry_activated.bind(j))
			_bench_list.add_child(btn)

	_update_detail_text()


func _make_row_button(text: String, font_color: Color) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.focus_mode = Control.FOCUS_NONE
	btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	btn.add_theme_font_size_override("font_size", 8)
	btn.add_theme_stylebox_override("normal", _empty_style)
	btn.add_theme_stylebox_override("hover", _empty_style)
	btn.add_theme_stylebox_override("pressed", _empty_style)
	btn.add_theme_stylebox_override("focus", _empty_style)
	btn.add_theme_color_override("font_color", font_color)
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.94, 0.55, 1.0))
	btn.add_theme_color_override("font_pressed_color", Color(0.55, 1.0, 0.72, 1.0))
	return btn


func _update_detail_text() -> void:
	if not _status_override.is_empty():
		_detail_label.text = _status_override
		return

	var inspected: CharacterData = null
	if _focus_column == FocusColumn.ACTIVE:
		if _active_cursor < GameState.active_party.size():
			inspected = GameState.active_party[_active_cursor]
	elif _bench_cursor < _bench_entries.size():
		var entry: Dictionary = _bench_entries[_bench_cursor]
		if str(entry.get("kind", "")) == "unequip":
			var occupant: CharacterData = entry.get("character", null) as CharacterData
			_detail_label.text = "Unequip %s from Active Slot %d and move them to the Bench." % [
				occupant.display_name if occupant != null else "ally",
				int(entry.get("slot_index", 1)) + 1,
			]
			return
		inspected = entry.get("character", null) as CharacterData

	if inspected == null:
		_detail_label.text = "Select Active Slot 2 or 3, then pick a Bench hero to swap or unequip."
	else:
		var stats: Dictionary = GameState.get_hero_effective_stats(inspected.character_id)
		var lock_note: String = " | LOCKED in Slot 1" if inspected.is_locked_in_party else ""
		_detail_label.text = "%s — %s %d  %s %d  %s %d  %s %d  %s %d  %s %d | Stance: %s%s" % [
			inspected.display_name,
			inspected.get_stat_label("hp"),
			int(stats.get("max_hp", inspected.base_max_hp)),
			inspected.get_stat_label("sp"),
			int(stats.get("max_sp", inspected.base_max_sp)),
			inspected.get_stat_label("pow"),
			int(stats.get("pow", inspected.base_pow)),
			inspected.get_stat_label("def"),
			int(stats.get("def", inspected.base_def)),
			inspected.get_stat_label("speed"),
			int(stats.get("speed", inspected.base_speed)),
			inspected.get_stat_label("luck"),
			int(stats.get("luck", inspected.base_luck)),
			inspected.defend_stance_label,
			lock_note,
		]


func _format_power_tags(member: CharacterData) -> String:
	if member == null or member.power_tags.is_empty():
		return ""
	var formatted: PackedStringArray = PackedStringArray()
	for tag: String in member.power_tags:
		formatted.append(tag.replace("_", " ").capitalize())
	return " [%s]" % ", ".join(formatted)


func _clear_box(container: Control) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()

extends CanvasLayer

## Persistent debug overlay toggled with debug_toggle (F1).
## Displays Chapter, Time Phase, Bonding Points, Active Party (X/Y), Bench Roster,
## Locked Allies, Inventory, active Skill Trees, and active Story Flags live via signals.

@onready var _chapter_label: Label = $Panel/VBox/ChapterLabel
@onready var _phase_label: Label = $Panel/VBox/PhaseLabel
@onready var _bp_label: Label = $Panel/VBox/BPLabel
@onready var _party_label: Label = $Panel/VBox/PartyLabel
@onready var _bench_label: Label = $Panel/VBox/BenchLabel
@onready var _locked_label: Label = $Panel/VBox/LockedLabel
@onready var _inventory_label: Label = $Panel/VBox/InventoryLabel
@onready var _skill_trees_label: Label = $Panel/VBox/SkillTreesLabel
@onready var _escape_streak_label: Label = $Panel/VBox/EscapeStreakLabel
@onready var _flags_label: Label = $Panel/VBox/FlagsLabel


func _ready() -> void:
	FlagManager.flag_changed.connect(_on_flag_changed)
	CalendarManager.phase_advanced.connect(_on_phase_advanced)
	CalendarManager.bonding_points_changed.connect(_on_bp_changed)
	GameState.party_changed.connect(_on_party_changed)
	GameState.party_vitals_changed.connect(_on_party_vitals_changed)
	GameState.inventory_changed.connect(_on_inventory_changed)
	GameState.escape_streak_changed.connect(_on_escape_streak_changed)
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_toggle"):
		visible = not visible
		get_viewport().set_input_as_handled()


func _on_flag_changed(_flag_name: String, _value: Variant) -> void:
	_refresh()


func _on_phase_advanced(_chapter: int, _new_phase: String) -> void:
	_refresh()


func _on_bp_changed(_current_bp: int, _max_bp: int) -> void:
	_refresh()


func _on_party_changed() -> void:
	_refresh()


func _on_party_vitals_changed() -> void:
	_refresh()


func _on_inventory_changed(_item_id: String) -> void:
	_refresh()


func _on_escape_streak_changed(_streak: int) -> void:
	_refresh()


func _refresh() -> void:
	_chapter_label.text = "Chapter: %s" % CalendarManager.get_chapter_label()
	_phase_label.text = "Phase: %s" % CalendarManager.time_phase
	_bp_label.text = "BP: %s" % CalendarManager.get_bp_label()

	# Active Party (X/max) with persisted HP/SP vitals
	var party_header: String = "Active Party (%d/%d):" % [GameState.active_party.size(), GameState.max_active_party_size]
	if GameState.active_party.is_empty():
		_party_label.text = "%s (none)" % party_header
	else:
		var party_lines: PackedStringArray = PackedStringArray([party_header])
		for member: CharacterData in GameState.active_party:
			if member != null:
				var lock_suffix: String = "*" if member.is_locked_in_party else ""
				var vitals: Dictionary = GameState.get_vitals(member)
				party_lines.append("  %s%s [%s] HP %d/%d SP %d/%d" % [
					member.display_name,
					lock_suffix,
					member.class_tag.capitalize(),
					int(vitals.get("hp", member.max_hp)),
					member.max_hp,
					int(vitals.get("sp", member.max_sp)),
					member.max_sp,
				])
		_party_label.text = "\n".join(party_lines)

	# Bench Roster
	var bench: Array[CharacterData] = GameState.get_bench_roster()
	if bench.is_empty():
		_bench_label.text = "Bench Roster: (empty)"
	else:
		var bench_names: PackedStringArray = PackedStringArray()
		for member: CharacterData in bench:
			if member != null:
				bench_names.append("%s [%s]" % [member.display_name, member.class_tag.capitalize()])
		_bench_label.text = "Bench Roster: %s" % ", ".join(bench_names)

	# Locked Allies
	if GameState.locked_allies.is_empty():
		_locked_label.text = "Locked Allies: (none)"
	else:
		_locked_label.text = "Locked Allies: %s" % ", ".join(PackedStringArray(GameState.locked_allies))

	# Inventory
	if GameState.inventory.is_empty():
		_inventory_label.text = "Inventory: (empty)"
	else:
		_inventory_label.text = "Inventory: %s" % ", ".join(PackedStringArray(GameState.inventory))

	# Active Skill Trees
	var active_trees: Array[String] = GameState.get_active_skill_trees()
	if active_trees.is_empty():
		_skill_trees_label.text = "Skill Trees: (none)"
	else:
		_skill_trees_label.text = "Skill Trees: %s" % ", ".join(PackedStringArray(active_trees))

	_escape_streak_label.text = "Escape Streak: %d" % GameState.consecutive_escapes

	# Story Flags
	var all_flags: Dictionary = FlagManager.get_all_flags()
	if all_flags.is_empty():
		_flags_label.text = "Flags: (none)"
		return

	var keys: Array = all_flags.keys()
	keys.sort()
	var lines: PackedStringArray = PackedStringArray(["Flags:"])
	for key: Variant in keys:
		lines.append("  %s: %s" % [str(key), str(all_flags[key])])
	_flags_label.text = "\n".join(lines)

extends CanvasLayer

## Persistent debug overlay toggled with debug_toggle (F1).
## Displays Chapter/Phase/BP, Bond Ranks, Completed Bonds, Missed Bonds, Unlocked Perks,
## Active Party (X/Y), Bench Roster, Locked Allies, Inventory, active Skill Trees,
## Escape Streak, and active Story Flags live via signals.

@onready var _calendar_label: Label = $Panel/VBox/CalendarLabel
@onready var _bond_ranks_label: Label = $Panel/VBox/BondRanksLabel
@onready var _completed_bonds_label: Label = $Panel/VBox/CompletedBondsLabel
@onready var _missed_bonds_label: Label = $Panel/VBox/MissedBondsLabel
@onready var _unlocked_perks_label: Label = $Panel/VBox/UnlockedPerksLabel
@onready var _party_label: Label = $Panel/VBox/PartyLabel
@onready var _bench_label: Label = $Panel/VBox/BenchLabel
@onready var _locked_label: Label = $Panel/VBox/LockedLabel
@onready var _inventory_label: Label = $Panel/VBox/InventoryLabel
@onready var _skill_trees_label: Label = $Panel/VBox/SkillTreesLabel
@onready var _escape_streak_label: Label = $Panel/VBox/EscapeStreakLabel
@onready var _difficulty_label: Label = $Panel/VBox/DifficultyLabel
@onready var _flags_label: Label = $Panel/VBox/FlagsLabel


func _ready() -> void:
	FlagManager.flag_changed.connect(_on_flag_changed)
	CalendarManager.phase_changed.connect(_on_phase_changed)
	CalendarManager.bonding_points_changed.connect(_on_bp_changed)
	BondManager.bonds_changed.connect(_on_bonds_changed)
	GameState.party_changed.connect(_on_party_changed)
	GameState.party_vitals_changed.connect(_on_party_vitals_changed)
	GameState.inventory_changed.connect(_on_inventory_changed)
	GameState.escape_streak_changed.connect(_on_escape_streak_changed)
	GameState.difficulty_changed.connect(_on_difficulty_changed)
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_toggle"):
		visible = not visible
		get_viewport().set_input_as_handled()


func _on_flag_changed(_flag_name: String, _value: Variant) -> void:
	_refresh()


func _on_phase_changed(_chapter: int, _new_phase: String, _bp: int) -> void:
	_refresh()


func _on_bp_changed(_current_bp: int, _max_bp: int) -> void:
	_refresh()


func _on_bonds_changed() -> void:
	_refresh()


func _on_party_changed() -> void:
	_refresh()


func _on_party_vitals_changed() -> void:
	_refresh()


func _on_inventory_changed(_item_id: String) -> void:
	_refresh()


func _on_escape_streak_changed(_streak: int) -> void:
	_refresh()


func _on_difficulty_changed(_timing_scale: float, _damage_scale: float) -> void:
	_refresh()


func _refresh() -> void:
	_calendar_label.text = CalendarManager.get_hud_text()

	# Bond Ranks
	if BondManager.bond_ranks.is_empty():
		_bond_ranks_label.text = "Bond Ranks: (none)"
	else:
		var rank_keys: Array = BondManager.bond_ranks.keys()
		rank_keys.sort()
		var rank_parts: PackedStringArray = PackedStringArray()
		for k: Variant in rank_keys:
			rank_parts.append("%s:Lv%d" % [str(k), int(BondManager.bond_ranks[k])])
		_bond_ranks_label.text = "Bond Ranks: %s" % ", ".join(rank_parts)

	# Completed Bonds
	if BondManager.completed_events.is_empty():
		_completed_bonds_label.text = "Completed Bonds: (none)"
	else:
		_completed_bonds_label.text = "Completed Bonds: %s" % ", ".join(PackedStringArray(BondManager.completed_events))

	# Missed Bonds
	if BondManager.missed_events.is_empty():
		_missed_bonds_label.text = "Missed Bonds: (none)"
	else:
		_missed_bonds_label.text = "Missed Bonds: %s" % ", ".join(PackedStringArray(BondManager.missed_events))

	# Unlocked Perks
	if BondManager.unlocked_perks.is_empty():
		_unlocked_perks_label.text = "Unlocked Perks: (none)"
	else:
		_unlocked_perks_label.text = "Unlocked Perks: %s" % ", ".join(PackedStringArray(BondManager.unlocked_perks))

	# Active Party (X/max) with persisted HP/SP vitals
	var party_header: String = "Active Party (%d/%d):" % [GameState.active_party.size(), GameState.max_active_party_size]
	if GameState.active_party.is_empty():
		_party_label.text = "%s (none)" % party_header
	else:
		var party_lines: PackedStringArray = PackedStringArray([party_header])
		for member: CharacterData in GameState.active_party:
			if member != null:
				var lock_suffix: String = "*" if member.is_locked_in_party else ""
				var stats: Dictionary = GameState.get_hero_effective_stats(member.character_id)
				var eff_hp: int = int(stats.get("max_hp", member.base_max_hp))
				var eff_sp: int = int(stats.get("max_sp", member.base_max_sp))
				var vitals: Dictionary = GameState.get_vitals(member)
				var powers_text: String = ", ".join(PackedStringArray(member.power_tags)) if not member.power_tags.is_empty() else "none"
				party_lines.append("  %s%s [%s] %s %d/%d %s %d/%d %s:%d" % [
					member.display_name,
					lock_suffix,
					powers_text,
					member.get_stat_label("hp"),
					int(vitals.get("hp", eff_hp)),
					eff_hp,
					member.get_stat_label("sp"),
					int(vitals.get("sp", eff_sp)),
					eff_sp,
					member.get_stat_label("speed"),
					int(stats.get("speed", member.base_speed)),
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
				var powers_text: String = ", ".join(PackedStringArray(member.power_tags)) if not member.power_tags.is_empty() else "none"
				bench_names.append("%s [%s]" % [member.display_name, powers_text])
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
	if _difficulty_label != null:
		_difficulty_label.text = "Difficulty: %s (Timing %.2fx / Dmg %.2fx)" % [
			GameState.get_difficulty_name(),
			GameState.difficulty_timing_scale,
			GameState.difficulty_damage_scale,
		]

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

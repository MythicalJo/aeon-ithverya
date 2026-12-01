extends Node

## Global input remapping singleton (Autoload).
## Snapshots default InputMap bindings on startup, supports Keyboard + Gamepad rebinding
## with safe duplicate conflict swapping/clearing, persists to user://controls.cfg,
## emits bindings_changed, and provides live dynamic prompt badges.

signal bindings_changed()

const CONFIG_PATH := "user://controls.cfg"
const CONFIG_VERSION := 2
const SECTION_META := "meta"
const SECTION_KEYBOARD := "keyboard"
const SECTION_GAMEPAD := "gamepad"

const REMAPPABLE_ACTIONS: Array[Dictionary] = [
	{"action": "combat_hero_1", "label": "Hero 1 Action"},
	{"action": "combat_hero_2", "label": "Hero 2 Action"},
	{"action": "combat_hero_3", "label": "Hero 3 Action"},
	{"action": "combat_cancel", "label": "Cancel / Back"},
	{"action": "combat_parry_mod", "label": "Parry Modifier"},
	{"action": "interact", "label": "Interact"},
	{"action": "move_up", "label": "Move Up"},
	{"action": "move_down", "label": "Move Down"},
	{"action": "move_left", "label": "Move Left"},
	{"action": "move_right", "label": "Move Right"},
]

const MIRRORED_DIRECTION_ACTIONS := {
	"move_up": "combat_up",
	"move_down": "combat_down",
	"move_left": "combat_left",
	"move_right": "combat_right",
}

const JOYPAD_BUTTON_NAMES := {
	JOY_BUTTON_A: "A",
	JOY_BUTTON_B: "B",
	JOY_BUTTON_X: "X",
	JOY_BUTTON_Y: "Y",
	JOY_BUTTON_BACK: "Select",
	JOY_BUTTON_GUIDE: "Home",
	JOY_BUTTON_START: "Start",
	JOY_BUTTON_LEFT_STICK: "L3",
	JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_LEFT_SHOULDER: "LB",
	JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_DPAD_UP: "D-Up",
	JOY_BUTTON_DPAD_DOWN: "D-Down",
	JOY_BUTTON_DPAD_LEFT: "D-Left",
	JOY_BUTTON_DPAD_RIGHT: "D-Right",
}

var _default_bindings: Dictionary = {}
var _using_gamepad: bool = false


func _ready() -> void:
	_snapshot_defaults()
	_sanitize_ui_cancel_action()
	load_bindings()


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_ev := event as InputEventKey
		if key_ev.pressed and not key_ev.echo and _using_gamepad:
			_using_gamepad = false
			bindings_changed.emit()
	elif event is InputEventJoypadButton:
		var pad_ev := event as InputEventJoypadButton
		if pad_ev.pressed and not _using_gamepad:
			_using_gamepad = true
			bindings_changed.emit()
	elif event is InputEventJoypadMotion:
		var motion_ev := event as InputEventJoypadMotion
		if absf(motion_ev.axis_value) >= 0.5 and not _using_gamepad:
			_using_gamepad = true
			bindings_changed.emit()


func _sanitize_ui_cancel_action() -> void:
	if not InputMap.has_action("ui_cancel"):
		return
	var events: Array[InputEvent] = InputMap.action_get_events("ui_cancel")
	var kept: Array[InputEvent] = []
	for ev: InputEvent in events:
		if ev is InputEventKey:
			var code: Key = _extract_keycode(ev as InputEventKey)
			if code == KEY_X or code == KEY_C:
				continue
		elif ev is InputEventJoypadButton:
			if (ev as InputEventJoypadButton).button_index == JOY_BUTTON_B:
				continue
		kept.append(ev)
	if kept.size() != events.size():
		InputMap.action_erase_events("ui_cancel")
		for ev: InputEvent in kept:
			InputMap.action_add_event("ui_cancel", ev)


func _snapshot_defaults() -> void:
	_default_bindings.clear()
	for action_name: String in _get_all_managed_action_names():
		if not InputMap.has_action(action_name):
			continue
		var cloned: Array[InputEvent] = []
		for ev: InputEvent in InputMap.action_get_events(action_name):
			if ev != null:
				cloned.append(ev.duplicate())
		_default_bindings[action_name] = cloned


func _get_all_managed_action_names() -> Array[String]:
	var names: Array[String] = []
	for entry: Dictionary in REMAPPABLE_ACTIONS:
		var act: String = str(entry.get("action", ""))
		if not act.is_empty() and not names.has(act):
			names.append(act)
	for mirror_act: Variant in MIRRORED_DIRECTION_ACTIONS.values():
		var m_name: String = str(mirror_act)
		if not m_name.is_empty() and not names.has(m_name):
			names.append(m_name)
	return names


func get_remappable_actions() -> Array[Dictionary]:
	return REMAPPABLE_ACTIONS


func get_primary_key_event(action_name: String) -> InputEventKey:
	if not InputMap.has_action(action_name):
		return null
	for ev: InputEvent in InputMap.action_get_events(action_name):
		if ev is InputEventKey:
			return ev as InputEventKey
	return null


func get_primary_joypad_event(action_name: String) -> InputEventJoypadButton:
	if not InputMap.has_action(action_name):
		return null
	for ev: InputEvent in InputMap.action_get_events(action_name):
		if ev is InputEventJoypadButton:
			return ev as InputEventJoypadButton
	return null


func _extract_keycode(ev: InputEventKey) -> Key:
	if ev == null:
		return KEY_NONE
	if ev.physical_keycode != KEY_NONE:
		return ev.physical_keycode
	return ev.keycode


func _make_key_event(code: Key) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	return ev


func _make_joypad_event(button_idx: JoyButton) -> InputEventJoypadButton:
	var ev := InputEventJoypadButton.new()
	ev.button_index = button_idx
	return ev


func get_key_label(action_name: String) -> String:
	var key_ev: InputEventKey = get_primary_key_event(action_name)
	if key_ev == null:
		return "---"
	return format_key_code(_extract_keycode(key_ev))


func get_gamepad_label(action_name: String) -> String:
	var pad_ev: InputEventJoypadButton = get_primary_joypad_event(action_name)
	if pad_ev == null:
		return "---"
	return format_joypad_button(pad_ev.button_index)


func format_key_code(code: Key) -> String:
	if code == KEY_NONE:
		return "---"
	match code:
		KEY_ESCAPE:
			return "Esc"
		KEY_SHIFT:
			return "Shift"
		KEY_CTRL:
			return "Ctrl"
		KEY_ALT:
			return "Alt"
		KEY_SPACE:
			return "Space"
		KEY_ENTER, KEY_KP_ENTER:
			return "Enter"
		KEY_BACKSPACE:
			return "Bksp"
		KEY_TAB:
			return "Tab"
		KEY_UP:
			return "Up"
		KEY_DOWN:
			return "Down"
		KEY_LEFT:
			return "Left"
		KEY_RIGHT:
			return "Right"
		_:
			var text: String = OS.get_keycode_string(code)
			return text if not text.is_empty() else "Key%d" % int(code)


func format_joypad_button(button_idx: JoyButton) -> String:
	if JOYPAD_BUTTON_NAMES.has(button_idx):
		return str(JOYPAD_BUTTON_NAMES[button_idx])
	return "Pad%d" % int(button_idx)


func get_action_badge_text(action_name: String) -> String:
	var kb: String = get_key_label(action_name)
	var pad: String = get_gamepad_label(action_name)
	var has_kb: bool = kb != "---"
	var has_pad: bool = pad != "---"
	if _using_gamepad and has_pad:
		return "[%s]" % pad
	if has_kb:
		return "[%s]" % kb
	if has_pad:
		return "[%s]" % pad
	return "[---]"


func get_action_short_key_badge(action_name: String) -> String:
	return get_action_badge_text(action_name)


func rebind_action_event(action_name: String, raw_event: InputEvent) -> bool:
	if not InputMap.has_action(action_name) or raw_event == null:
		return false

	if raw_event is InputEventKey:
		var code: Key = _extract_keycode(raw_event as InputEventKey)
		if code == KEY_NONE:
			return false
		var old_ev: InputEventKey = get_primary_key_event(action_name)
		var old_code: Key = _extract_keycode(old_ev)
		if old_code == code:
			return true

		# Resolve duplicate conflicts safely by swapping with previous key (or clearing if unbound)
		for entry: Dictionary in REMAPPABLE_ACTIONS:
			var other_act: String = str(entry.get("action", ""))
			if other_act == action_name or not InputMap.has_action(other_act):
				continue
			var other_key: InputEventKey = get_primary_key_event(other_act)
			if other_key != null and _extract_keycode(other_key) == code:
				_set_device_binding(other_act, _make_key_event(old_code) if old_code != KEY_NONE else null, false)
				_sync_mirrored_direction(other_act)

		_set_device_binding(action_name, _make_key_event(code), false)
		_sync_mirrored_direction(action_name)
		save_bindings()
		bindings_changed.emit()
		return true

	if raw_event is InputEventJoypadButton:
		var btn_idx: JoyButton = (raw_event as InputEventJoypadButton).button_index
		var old_pad: InputEventJoypadButton = get_primary_joypad_event(action_name)
		var has_old_pad: bool = old_pad != null
		var old_btn: JoyButton = old_pad.button_index if has_old_pad else JOY_BUTTON_INVALID
		if has_old_pad and old_btn == btn_idx:
			return true

		# Resolve duplicate gamepad conflicts safely by swapping (or clearing if previously unbound)
		for entry: Dictionary in REMAPPABLE_ACTIONS:
			var other_act: String = str(entry.get("action", ""))
			if other_act == action_name or not InputMap.has_action(other_act):
				continue
			var other_pad: InputEventJoypadButton = get_primary_joypad_event(other_act)
			if other_pad != null and other_pad.button_index == btn_idx:
				_set_device_binding(other_act, _make_joypad_event(old_btn) if has_old_pad else null, true)
				_sync_mirrored_direction(other_act)

		_set_device_binding(action_name, _make_joypad_event(btn_idx), true)
		_sync_mirrored_direction(action_name)
		save_bindings()
		bindings_changed.emit()
		return true

	return false


func _set_device_binding(action_name: String, new_event: InputEvent, is_gamepad: bool) -> void:
	if not InputMap.has_action(action_name):
		return
	var existing: Array[InputEvent] = InputMap.action_get_events(action_name)
	var kept: Array[InputEvent] = []
	for ev: InputEvent in existing:
		if is_gamepad and ev is InputEventJoypadButton:
			continue
		if not is_gamepad and ev is InputEventKey:
			continue
		kept.append(ev)

	InputMap.action_erase_events(action_name)
	if not is_gamepad:
		if new_event != null:
			InputMap.action_add_event(action_name, new_event)
		for ev: InputEvent in kept:
			InputMap.action_add_event(action_name, ev)
	else:
		for ev: InputEvent in kept:
			InputMap.action_add_event(action_name, ev)
		if new_event != null:
			InputMap.action_add_event(action_name, new_event)


func _sync_mirrored_direction(action_name: String) -> void:
	if not MIRRORED_DIRECTION_ACTIONS.has(action_name):
		return
	var mirror_name: String = str(MIRRORED_DIRECTION_ACTIONS[action_name])
	if not InputMap.has_action(mirror_name):
		return

	var primary_kb: InputEventKey = get_primary_key_event(action_name)
	var primary_pad: InputEventJoypadButton = get_primary_joypad_event(action_name)
	InputMap.action_erase_events(mirror_name)
	if primary_kb != null:
		InputMap.action_add_event(mirror_name, primary_kb.duplicate())
	# Preserve default arrow key as fallback on combat_* navigation so arrows always work unless rebound
	var arrow_fallback: Key = _get_arrow_key_for_move_action(action_name)
	if arrow_fallback != KEY_NONE and (primary_kb == null or _extract_keycode(primary_kb) != arrow_fallback):
		InputMap.action_add_event(mirror_name, _make_key_event(arrow_fallback))
	if primary_pad != null:
		InputMap.action_add_event(mirror_name, primary_pad.duplicate())
	else:
		var default_dpad: JoyButton = _get_default_dpad_for_move_action(action_name)
		if default_dpad != JOY_BUTTON_INVALID:
			InputMap.action_add_event(mirror_name, _make_joypad_event(default_dpad))


func _get_arrow_key_for_move_action(action_name: String) -> Key:
	match action_name:
		"move_up":
			return KEY_UP
		"move_down":
			return KEY_DOWN
		"move_left":
			return KEY_LEFT
		"move_right":
			return KEY_RIGHT
		_:
			return KEY_NONE


func _get_default_dpad_for_move_action(action_name: String) -> JoyButton:
	match action_name:
		"move_up":
			return JOY_BUTTON_DPAD_UP
		"move_down":
			return JOY_BUTTON_DPAD_DOWN
		"move_left":
			return JOY_BUTTON_DPAD_LEFT
		"move_right":
			return JOY_BUTTON_DPAD_RIGHT
		_:
			return JOY_BUTTON_INVALID


func reset_to_defaults() -> void:
	for action_name: Variant in _default_bindings.keys():
		var act: String = str(action_name)
		if not InputMap.has_action(act):
			continue
		InputMap.action_erase_events(act)
		var events: Array = _default_bindings[action_name] as Array
		for ev: Variant in events:
			if ev is InputEvent:
				InputMap.action_add_event(act, (ev as InputEvent).duplicate())
	save_bindings()
	bindings_changed.emit()


func save_bindings() -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value(SECTION_META, "version", CONFIG_VERSION)
	for entry: Dictionary in REMAPPABLE_ACTIONS:
		var act: String = str(entry.get("action", ""))
		if act.is_empty():
			continue
		var key_ev: InputEventKey = get_primary_key_event(act)
		var pad_ev: InputEventJoypadButton = get_primary_joypad_event(act)
		cfg.set_value(SECTION_KEYBOARD, act, int(_extract_keycode(key_ev)) if key_ev != null else -1)
		cfg.set_value(SECTION_GAMEPAD, act, int(pad_ev.button_index) if pad_ev != null else -1)
	return cfg.save(CONFIG_PATH)


func _has_duplicate_bindings() -> bool:
	var seen_keys: Dictionary = {}
	var seen_pads: Dictionary = {}
	for entry: Dictionary in REMAPPABLE_ACTIONS:
		var act: String = str(entry.get("action", ""))
		if act.is_empty():
			continue
		var key_ev: InputEventKey = get_primary_key_event(act)
		if key_ev != null:
			var code: int = int(_extract_keycode(key_ev))
			if code > 0:
				if seen_keys.has(code):
					return true
				seen_keys[code] = act
		var pad_ev: InputEventJoypadButton = get_primary_joypad_event(act)
		if pad_ev != null:
			var btn: int = int(pad_ev.button_index)
			if seen_pads.has(btn):
				return true
			seen_pads[btn] = act
	return false


func load_bindings() -> bool:
	var cfg := ConfigFile.new()
	var err: Error = cfg.load(CONFIG_PATH)
	if err != OK:
		return false

	var saved_version: int = int(cfg.get_value(SECTION_META, "version", 0))
	if saved_version != CONFIG_VERSION:
		reset_to_defaults()
		return false

	for entry: Dictionary in REMAPPABLE_ACTIONS:
		var act: String = str(entry.get("action", ""))
		if act.is_empty() or not InputMap.has_action(act):
			continue
		if cfg.has_section_key(SECTION_KEYBOARD, act):
			var raw_key: int = int(cfg.get_value(SECTION_KEYBOARD, act, -1))
			if raw_key > 0:
				_set_device_binding(act, _make_key_event(raw_key as Key), false)
			elif raw_key == -1:
				_set_device_binding(act, null, false)
		if cfg.has_section_key(SECTION_GAMEPAD, act):
			var raw_pad: int = int(cfg.get_value(SECTION_GAMEPAD, act, -1))
			if raw_pad >= 0:
				_set_device_binding(act, _make_joypad_event(raw_pad as JoyButton), true)
			elif raw_pad == -1:
				_set_device_binding(act, null, true)
		_sync_mirrored_direction(act)

	if _has_duplicate_bindings():
		reset_to_defaults()
		return false

	bindings_changed.emit()
	return true

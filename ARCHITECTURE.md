# Project Architecture — Raw Gameplay Prototype (Godot 4.3 / GDScript)

## Core Rules for AI Development
1. **Placeholders Only:** Use pure 2D nodes (`Node2D`, `CharacterBody2D`, `StaticBody2D`, `TileMapLayer`, `ColorRect`, procedural `Sprite2D` textures) and default Godot UI controls. Do not spend time on art, shaders, or lighting polish until gameplay loops work.
2. **Pixel-Art Viewport Setup:** Base viewport `480x270` (scales cleanly 4x to 1080p), window override `1280x720`, stretch mode `canvas_items` (sharp native UI text with crisp Nearest pixel sprites), default texture filter set to `Nearest`.
3. **Data-Driven Design:** Store characters, attacks, items, bond events, and choices in Godot `Resource` (`.tres`) files or JSON inside `res://data/`. Never hardcode RPG content inside scripts.
4. **Zero Magic Numbers (Inspector-First Tuning):** Never hardcode gameplay tuning numbers (walk speeds, timing windows, damage reduction percentages, counter multipliers, whiff lockouts, hitstop durations, camera shake, difficulty multipliers, etc.) inside GDScript logic. Every tunable value MUST be exposed with `@export` (organized using `@export_group` and `@export_range`) on dedicated `.tres` config Resources (such as `res://data/combat_config.tres`) or node scripts so the developer can tweak every single variable directly in the Godot Inspector without editing code.
5. **Decoupled Systems:** Use Godot Signals and Autoload singletons so Combat, Exploration, Calendar, and Story Flags never directly hard-reference each other's scene trees.

## Folder Structure
- `res://autoload/` — Global singletons (`GameState.gd`, `FlagManager.gd`, `CalendarManager.gd`, `BondManager.gd`)
- `res://scenes/world/` — 2D top-down exploration maps (Y-sorted `Node2D` rooms, `TileMapLayer` / placeholder geometry, `Sprite2D` entities)
- `res://scenes/combat/` — 2D interactive turn-based battle arena & action command controllers
- `res://scenes/ui/` — Dialogue box, choice menu, HUD (Chapter/Time/BP), debug flag viewer
- `res://scripts/resources/` — Custom Resource definitions (`CombatConfig.gd`, `CharacterData.gd`, `AttackData.gd`, `EnemyMoveData.gd`, `BondEventData.gd`, `ItemData.gd`)
- `res://data/` — Actual `.tres` or `.json` content files (including `res://data/combat_config.tres`)

## Core Singletons (Autoloads)
1. **`FlagManager`**: Stores a `Dictionary` of story/choice flags (`set_flag`, `get_flag`, `has_flag`). Supports saving/loading to JSON.
2. **`CalendarManager`**: Tracks `current_chapter`, `time_phase`, and `bonding_points`. Emits `phase_advanced` signal; automatically marks uncompleted timed events as `missed`.
3. **`BondManager`**: Tracks party bond levels and checks `BondEventData` availability against `CalendarManager` + `FlagManager`.
4. **`GameState`**: Tracks active party, inventory, unlocked skill trees, difficulty scaling hooks, and handles scene transitions between Exploration and Combat.

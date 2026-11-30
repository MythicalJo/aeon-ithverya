# Project Architecture — Raw Gameplay Prototype (Godot 4.3 / GDScript)

## Core Rules for AI Development
1. **Placeholders Only:** Use pure 2D nodes (`Node2D`, `CharacterBody2D`, `StaticBody2D`, `TileMapLayer`, `ColorRect`, procedural `Sprite2D` textures) and default Godot UI controls. Do not spend time on art, shaders, or lighting polish until gameplay loops work.
2. **Eastward-Blueprint Pixel Scale & Viewport Setup:**
   - **Base Viewport:** `640x360` (16:9 hi-bit pixel canvas; scales cleanly by integer multiples: `2x` = 720p, `3x` = 1080p, `4x` = 1440p, `6x` = 4K).
   - **Window & Stretch:** Window override `1280x720`, stretch mode `canvas_items` (sharp native UI text with crisp `Nearest` pixel sprites), default texture filter set to `Nearest`.
   - **Unified Camera View:** Overworld exploration and Battle Arena share the exact same `640x360` view at `1.0` camera zoom (`CombatConfig.battle_camera_zoom = 1.0`), eliminating scale jumps between exploration and combat.
   - **Character Proportions & Collisions:** `32x64` pixel bounding box anchored at **bottom-center** (`Sprite2D.position = Vector2(0, -32)`), paired with a feet-only `CollisionShape2D` (`~20x12`) so tall characters Y-sort cleanly behind props, walls, and doorways.
   - **World Tile Grid:** `16x16` base tiles and `32x32` macro-blocks for walls, pillars, and doorways.
3. **Data-Driven Design:** Store characters, attacks, items, bond events, and choices in Godot `Resource` (`.tres`) files or JSON inside `res://data/`. Never hardcode RPG content inside scripts.
4. **Zero Magic Numbers (Inspector-First Tuning):** Never hardcode gameplay tuning numbers (walk speeds, timing windows, damage reduction percentages, counter multipliers, whiff lockouts, hitstop durations, camera shake, difficulty multipliers, party size caps, orbital menu radii/blur, etc.) inside GDScript logic. Every tunable value MUST be exposed with `@export` (organized using `@export_group` and `@export_range`) on dedicated `.tres` config Resources (such as `res://data/combat_config.tres`, `res://data/orbital_menu_config.tres`, `res://data/calendar_config.tres`) or node scripts so the developer can tweak every single variable directly in the Godot Inspector without editing code.
5. **Decoupled Systems:** Use Godot Signals and Autoload singletons so Combat, Exploration, Calendar, and Story Flags never directly hard-reference each other's scene trees.

## Folder Structure
- `res://autoload/` — Global singletons (`GameState.gd`, `FlagManager.gd`, `CalendarManager.gd`, `BondManager.gd`)
- `res://scenes/world/` — 2D top-down exploration maps (Y-sorted `Node2D` rooms, `TileMapLayer` / placeholder geometry, `Sprite2D` entities)
- `res://scenes/combat/` — 2D interactive turn-based battle arena, diegetic orbital battle menu (`orbital_battle_menu.tscn`), and action command controllers
- `res://scenes/ui/` — Dialogue box, choice menu, party swap menu (`party_menu.tscn`), HUD (Chapter/Time/BP), debug overlay
- `res://scripts/resources/` — Custom Resource definitions (`CombatConfig.gd`, `OrbitalMenuConfig.gd`, `CalendarConfig.gd`, `CharacterData.gd`, `AttackData.gd`, `EnemyMoveData.gd`, `BondEventData.gd`, `ItemData.gd`)
- `res://shaders/` — Lightweight `canvas_item` shaders (e.g., `orbital_icon_blur.gdshader`)
- `res://data/` — Actual `.tres` or `.json` content files (including `res://data/combat_config.tres`, `res://data/orbital_menu_config.tres`, `res://data/characters/*.tres`, `res://data/attacks/*.tres`, and `res://data/dialogue/*.json`)

## Party & Roster Architecture (5–6+ Swappable Cast)
1. **Roster vs. Active Battle Party Pools:**
   - `GameState.recruited_roster: Array[CharacterData]` holds every unlocked and recruited hero across the broader 5–6+ cast.
   - `GameState.active_party: Array[CharacterData]` holds the active combat lineup, capped at `@export var max_active_party_size: int = 3`.
2. **Main Protagonist Lock:**
   - `CharacterData.is_locked_in_party: bool` (set `true` on `res://data/characters/hero.tres`) pins the main hero at `active_party[0]`.
   - `swap_party_member()` and `set_active_slot()` refuse to bench, replace, or remove any locked character; only slots `1` and `2` are swappable with bench members.
3. **Auto-Bench & Overflow:**
   - `GameState.recruit_ally(character_resource_path)` always adds the hero to `recruited_roster` (unless permanently locked out in `locked_allies`) and adds them to `active_party` only if `active_party.size() < max_active_party_size`; otherwise they remain on the bench for swapping in `res://scenes/ui/party_menu.tscn`.

## Core Singletons (Autoloads)
1. **`FlagManager`**: Stores a `Dictionary` of story/choice flags (`set_flag`, `add_flag_int`, `get_flag`, `has_flag`, `evaluate_conditions`). Supports saving/loading to JSON.
2. **`CalendarManager`**: Tracks `current_chapter`, `time_phase`, and `bonding_points`. Emits `phase_advanced` signal; automatically marks uncompleted timed events as `missed`.
3. **`BondManager`**: Tracks party bond levels and checks `BondEventData` availability against `CalendarManager` + `FlagManager`.
4. **`GameState`**: Tracks `recruited_roster`, `active_party`, `locked_allies`, `inventory`, unlocked skill trees, difficulty scaling hooks, and handles decoupled transitions between Exploration and Combat.

	# Project Architecture — Raw Gameplay Prototype (Godot 4.3 / GDScript)

## Core Rules for AI Development
1. **Placeholders Only:** Use pure 2D nodes (`Node2D`, `CharacterBody2D`, `StaticBody2D`, `TileMapLayer`, `ColorRect`, procedural `Sprite2D` textures) and default Godot UI controls. Do not spend time on art, shaders, or lighting polish until gameplay loops work.
2. **Solo-Dev Pixel Scale & Viewport Setup (`480x270` / `16x32`):**
   - **Base Viewport:** `480x270` (16:9 solo-dev pixel canvas; scales cleanly by integer multiples: `2x` = 540p, `3x` = 810p, `4x` = 1080p, `8x` = 4K).
   - **Window & Stretch:** Window override `1280x720`, stretch mode `canvas_items` (sharp native UI text with crisp `Nearest` pixel sprites), default texture filter set to `Nearest` (`default_texture_filter=0`).
   - **Unified Camera View:** Overworld exploration and Battle Arena share the exact same `480x270` view at `1.0` camera zoom (`CombatConfig.battle_camera_zoom = 1.0`), eliminating scale jumps between exploration and combat.
   - **Character Proportions & Collisions:** `16x32` pixel bounding box anchored at **bottom-center** (`Sprite2D.position = Vector2(0, -16)`), paired with a feet-only `CollisionShape2D` (`~12x8`) so characters Y-sort cleanly behind props, walls, and doorways.
   - **World Tile Grid:** `16x16` base tiles and `32x32` macro-blocks for walls, pillars, and doorways.
3. **Data-Driven Design:** Store characters, attacks, encounters, items, bond events, and choices in Godot `Resource` (`.tres`) files or JSON inside `res://data/`. Never hardcode RPG content inside scripts.
4. **Zero Magic Numbers (Inspector-First Tuning):** Never hardcode gameplay tuning numbers (walk speeds, follower spacing/smoothing, enemy AI patrol/chase/leash speeds and radii, timing windows, damage reduction percentages, counter multipliers, whiff lockouts, hitstop durations, camera shake, difficulty multipliers, party size caps, orbital menu radii/blur, etc.) inside GDScript logic. Every tunable value MUST be exposed with `@export` (organized using `@export_group` and `@export_range`) on dedicated `.tres` config Resources (such as `res://data/combat_config.tres`, `res://data/orbital_menu_config.tres`, `res://data/overworld_config.tres`, `res://data/calendar_config.tres`) or node scripts so the developer can tweak every single variable directly in the Godot Inspector without editing code.
5. **Decoupled Systems:** Use Godot Signals and Autoload singletons so Combat, Exploration, Calendar, Input Remapping, and Story Flags never directly hard-reference each other's scene trees.

## Folder Structure
- `res://autoload/` — Global singletons (`FlagManager.gd`, `CalendarManager.gd`, `BondManager.gd`, `InputManager.gd`, `GameState.gd`)
- `res://scenes/world/` — 2D top-down exploration maps (`test_hub.tscn`, `route_a.tscn`, `route_b.tscn`), Y-sorted `Node2D` rooms, player, caterpillar party followers (`party_follower.tscn`), and `CharacterBody2D` overworld enemy AI (`overworld_enemy.tscn`)
- `res://scenes/combat/` — 2D interactive turn-based battle arena (`battle_arena.tscn`), diegetic orbital battle menu (`orbital_battle_menu.tscn`), and action command controllers
- `res://scenes/ui/` — Dialogue box (`dialogue_box.tscn`), party swap menu (`party_menu.tscn`), pause menu (`pause_menu.tscn`), controls remapping menu (`controls_menu.tscn`), HUD (`calendar_hud.tscn`), debug overlay (`debug_overlay.tscn`)
- `res://scripts/resources/` — Custom Resource definitions (`CombatConfig.gd`, `OrbitalMenuConfig.gd`, `OverworldConfig.gd`, `CalendarConfig.gd`, `CharacterData.gd`, `AttackData.gd`, `EnemyMoveData.gd`, `EncounterData.gd`, `BondEventData.gd`)
- `res://shaders/` — Lightweight `canvas_item` shaders (e.g., `orbital_icon_blur.gdshader`)
- `res://data/` — Actual `.tres` or `.json` content files (`combat_config.tres`, `orbital_menu_config.tres`, `overworld_config.tres`, `calendar_config.tres`, `characters/hero_1.tres` through `hero_5.tres`, `attacks/*.tres`, `encounters/*.tres`, `skills/_placeholders/*.tres`, `dialogue/*.json`, `chapter_routes.json`)

## Party & Roster Architecture (5-Hero Solo-Scope Cast)
1. **Roster vs. Active Battle Party Pools:**
   - `res://data/characters/` contains the 5 playable heroes (`hero_1.tres` through `hero_5.tres`).
   - `GameState.recruited_roster: Array[CharacterData]` holds every unlocked and recruited hero across the 5-hero cast.
   - `GameState.active_party: Array[CharacterData]` holds the active combat lineup, capped at `@export var max_active_party_size: int = 3`.
2. **Main Protagonist Lock & Overworld Formation Hook:**
   - `CharacterData.is_locked_in_party: bool` (set `true` on `res://data/characters/hero_1.tres`) pins the main hero at battle `active_party[0]`.
   - `swap_party_member()` and `set_active_slot()` refuse to bench, replace, or remove any locked character; only slots `1` and `2` are swappable with bench members.
   - `GameState.overworld_lead_index` (clamped to `active_party.size() - 1`) and `GameState.get_overworld_order()` allow cycling the visible overworld lead and caterpillar follower order without disturbing the battle Slot 0 lock.
3. **Auto-Bench & Overflow:**
   - `GameState.recruit_ally(character_resource_path)` always adds the hero to `recruited_roster` (unless permanently locked out in `locked_allies`) and adds them to `active_party` only if `active_party.size() < max_active_party_size`; otherwise they remain on the bench for swapping in `res://scenes/ui/party_menu.tscn`.

## Core Singletons (Autoloads)
1. **`FlagManager`**: Stores a `Dictionary` of story/choice flags (`set_flag`, `add_flag_int`, `get_flag`, `has_flag`, `evaluate_conditions`). Supports saving/loading to JSON.
2. **`CalendarManager`**: Tracks `current_chapter`, `time_phase`, and `bonding_points`. Emits `phase_advanced` / `phase_changed` signals; automatically marks uncompleted timed events as `missed`.
3. **`BondManager`**: Tracks party bond levels and checks `BondEventData` availability against `CalendarManager` + `FlagManager`.
4. **`InputManager`**: Snapshots default `InputMap` bindings for `reset_to_defaults()`, supports Keyboard + Gamepad rebinding with duplicate conflict handling, persists to `user://controls.cfg`, emits `bindings_changed`, and exposes `get_action_badge_text(action_name)` for live dynamic UI prompts.
5. **`GameState`**: Tracks `recruited_roster`, `active_party`, `overworld_lead_index`, `locked_allies`, `inventory`, unlocked skill trees, difficulty scaling, escape streak / enemy stun timers, and handles decoupled transitions between Exploration and Combat.

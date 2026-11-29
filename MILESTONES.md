# Phased Development Roadmap (Raw Gameplay Milestones)

Build one pillar per milestone. Playtest and commit to Git after every completed checkbox.

## Milestone 1: 2D Top-Down Graybox & Exploration (Eastward Style)
> Adapted from the notebook's HD-2D spec to pure 2D Top-Down per `ARCHITECTURE.md`.

- [x] Set up pure 2D room (`Node2D`) with floor `ColorRect`, `StaticBody2D` perimeter walls, `YSortRoot` (`y_sort_enabled = true`) with placeholder props, and smooth-follow `Camera2D` with room boundary limits.
- [x] Add a `CharacterBody2D` player with a procedural placeholder `Sprite2D` that moves smoothly in 8 directions, collides cleanly with walls/props, and pauses movement during dialogue.
- [x] Add 1 interactable NPC (`StaticBody2D` + `Area2D` trigger) with an `[E] Talk` prompt that opens a `CanvasLayer` dialogue box (`res://scenes/ui/dialogue_box.tscn`).
- [x] Add a persistent **Debug Overlay** (toggleable with F1) showing current Chapter, Time Phase, Bonding Points, and active Story Flags.

## Milestone 2: Mario & Luigi Interactive Combat (Standalone Arena)
- [x] Build a battle scene triggered by touching an enemy placeholder (or a debug hotkey).
- [x] Implement turn order + basic menu (`Attack`, `Skill`, `Item`).
- [x] **Offense Action Command:** Pressing Action during a timed window boosts damage (`Miss` / `Good` / `Excellent`).
- [x] **Defense Action Command:** Enemy displays a clear telegraph (color flash + wind-up delay), then attacks. Player can time a **Jump/Dodge** (avoid damage) or **Counter** (reflect damage).

## Milestone 3: Fallout-Style Choice & Consequence Core
- [ ] Upgrade dialogue system to support branching choices that write to `FlagManager`.
- [ ] Build a **Starting Quiz / Choice Test**: 2 questions that immediately grant different placeholder equipment or unlock Skill Tree A vs. Skill Tree B.
- [ ] Build an **Ally Choice Test**: Choosing Option A recruits Placeholder Ally A and locks out Ally B (reflected in `GameState` and usable in Combat).

## Milestone 4: Trails Semi-Calendar & Missable Bonds
- [ ] Implement `CalendarManager` with 1 test chapter, 2 time phases, and `1 Bonding Point` per phase.
- [ ] Place **2 Bond Events** in the hub (Character A and Character B).
- [ ] Spending your point on Character A advances the phase, **expires Character B's event**, sets a `missed_char_b_ch1` flag, and unlocks a combat passive for Character A.
- [ ] Verify that Character B reacts differently in the next phase because you skipped them.

## Milestone 5: Branching Chapter Loader (Endgame Proof of Concept)
- [ ] Create two tiny placeholder "Final Chapter" rooms (`Route_A.tscn` and `Route_B.tscn`).
- [ ] Verify that finishing the hub chapter checks `FlagManager` and loads the matching route automatically, plus full Save/Load support for all flags, bonds, and inventory.

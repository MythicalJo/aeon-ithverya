# res://scripts/resources/CharacterData.gd
class_name CharacterData
extends Resource

## Data-driven playable character stats, class identity, and class-specific Defend stance.

enum DefendStanceType { REFLEX_BOOST, SP_BATTERY, EMPOWER_NEXT, ALLY_COVER }

@export var character_id: String = "hero"
@export var display_name: String = "Hero"
@export var class_tag: String = "duelist"
@export var max_hp: int = 50
@export var max_sp: int = 20
@export var base_attack: int = 10
@export var defend_stance: DefendStanceType = DefendStanceType.REFLEX_BOOST
@export var defend_stance_label: String = "Focus Stance (+Parry/Dodge Window)"

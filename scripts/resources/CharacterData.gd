# res://scripts/resources/CharacterData.gd
class_name CharacterData
extends Resource

## Data-driven playable character stats, editable codename, personal skills,
## shared story-linked power tags, and individual Defend stance.

enum DefendStanceType { REFLEX_BOOST, SP_BATTERY, EMPOWER_NEXT, ALLY_COVER }

@export var character_id: String = "hero_1"
@export var display_name: String = "Ike"
@export var power_tags: Array[String] = []
@export var personal_skills: Array[AttackData] = []
@export var max_hp: int = 50
@export var max_sp: int = 20
@export var base_attack: int = 10
@export var defend_stance: DefendStanceType = DefendStanceType.REFLEX_BOOST
@export var defend_stance_label: String = "Focus Stance (+Parry/Dodge Window)"
@export var is_locked_in_party: bool = false

@export_group("Placeholder Visuals")
@export var tunic_color: Color = Color(0.18, 0.76, 0.84, 1.0)
@export var trim_color: Color = Color(0.45, 0.92, 0.96, 1.0)
@export var accent_color: Color = Color(0.95, 0.82, 0.38, 1.0)
@export var hair_color: Color = Color(0.16, 0.24, 0.38, 1.0)

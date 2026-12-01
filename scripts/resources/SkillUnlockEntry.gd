# res://scripts/resources/SkillUnlockEntry.gd
class_name SkillUnlockEntry
extends Resource

## Inspector-editable unlock condition entry for CharacterData.skill_learnset.
## Evaluated dynamically by GameState.get_unlocked_skills().

@export var skill: AttackData = null
@export_range(1, 99, 1) var required_level: int = 1
@export_range(0, 99, 1) var skill_point_cost: int = 0
@export var required_power_tag: String = ""
@export var required_flag: String = ""

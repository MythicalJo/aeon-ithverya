# res://scripts/resources/CharacterData.gd
class_name CharacterData
extends Resource

## Data-driven playable character stats, custom per-character stat display names,
## Inspector-driven starting skills & learnset, shared power tags, and Defend stance.

enum DefendStanceType { REFLEX_BOOST, SP_BATTERY, EMPOWER_NEXT, ALLY_COVER }

@export var character_id: String = "hero_1"
@export var display_name: String = "Icron"
@export var power_tags: Array[String] = []
@export var defend_stance: DefendStanceType = DefendStanceType.REFLEX_BOOST
@export var defend_stance_label: String = "Focus Stance (+Parry/Dodge Window)"
@export var is_locked_in_party: bool = false

@export_group("Base Stats")
@export_range(1, 9999, 1) var base_max_hp: int = 50
@export_range(0, 999, 1) var base_max_sp: int = 20
@export_range(1, 999, 1) var base_pow: int = 12
@export_range(1, 999, 1) var base_def: int = 10
@export_range(1, 999, 1) var base_speed: int = 20
@export_range(1, 999, 1) var base_luck: int = 10

@export_group("Custom Stat Display Names")
@export var stat_display_names: Dictionary = {
	"hp": "HP",
	"sp": "SP",
	"pow": "POW",
	"def": "DEF",
	"speed": "SPEED",
	"luck": "LUCK",
}

@export_group("Modular Skills & Learnset")
@export var primary_attack: AttackData = null
@export var secondary_attack: AttackData = null
@export var secondary_attack_label: String = "Hammer"
@export var secondary_attack_unlocked_by_default: bool = false
@export var starting_skills: Array[AttackData] = []
@export var skill_learnset: Array[SkillUnlockEntry] = []

@export_group("Placeholder Visuals")
@export var tunic_color: Color = Color(0.18, 0.76, 0.84, 1.0)
@export var trim_color: Color = Color(0.45, 0.92, 0.96, 1.0)
@export var accent_color: Color = Color(0.95, 0.82, 0.38, 1.0)
@export var hair_color: Color = Color(0.16, 0.24, 0.38, 1.0)

@export_group("Sprite Animations")
@export var sprite_frames: SpriteFrames = null
@export var sprite_tint: Color = Color.WHITE
@export var sprite_config: HeroSpriteConfig = null


func get_resolved_sprite_frames() -> SpriteFrames:
	if sprite_frames != null:
		return sprite_frames
	if sprite_config != null:
		return HeroSpriteFramesBuilder.build_sprite_frames(sprite_config)
	return null


func get_stat_label(stat_key: String) -> String:
	var key_lower: String = stat_key.strip_edges().to_lower()
	if key_lower.is_empty():
		return ""
	if stat_display_names.has(key_lower):
		var custom_lower: String = str(stat_display_names[key_lower]).strip_edges()
		if not custom_lower.is_empty():
			return custom_lower
	var key_upper: String = key_lower.to_upper()
	if stat_display_names.has(key_upper):
		var custom_upper: String = str(stat_display_names[key_upper]).strip_edges()
		if not custom_upper.is_empty():
			return custom_upper
	if stat_display_names.has(stat_key):
		var custom_exact: String = str(stat_display_names[stat_key]).strip_edges()
		if not custom_exact.is_empty():
			return custom_exact
	return key_upper

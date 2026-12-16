class_name BuffData
extends Resource
## A Roguelite boon. Effects are implemented in Player / CombatFeedbackManager
## keyed by `id`, while this resource drives reward cards and stack limits.

@export var id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export_multiline var upgraded_description: String = ""
@export var max_stacks: int = 2
@export var rarity: int = 1
@export var accent: Color = Color(0.55, 0.85, 1.0)
@export var icon_path: String = ""
@export var tag: String = "战斗"
@export var weight: float = 1.0


func description_for(stack: int) -> String:
	if stack > 1 and upgraded_description != "":
		return upgraded_description
	return description

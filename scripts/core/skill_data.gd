class_name SkillData
extends Resource
## Data-only description of one combat action. Runtime nodes never own combat
## tuning; they read this resource. `hits` is an ordered list of hit windows:
##   time, shape (cone/circle/line/projectile/delay_*), damage, range, angle,
##   width, knockback, launch, hitstun, poise, level, origin, telegraph, ...
## Twelve slots per class are ordered by flashiness:
##   skill_1..3 = 初阶, skill_4..6 = 进阶, skill_7..9 = 高阶,
##   skill_10..11 = 禁式, skill_12 = 终式（全屏大招）.

@export var id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var class_id: StringName = &"sword"
@export var slot: StringName = &"skill_1"
@export var icon_path: String = ""

@export var cooldown: float = 0.0
@export var cast_time: float = 0.12
@export var active_time: float = 0.1
@export var recovery_time: float = 0.22
@export var hits: Array[Dictionary] = []
## Presentation timeline (time, fx event name, args). Purely visual: never used
## for damage decisions. Resolved by SkillFX through VFXPoolManager.
@export var events: Array[Dictionary] = []
@export var dodge_cancel_from: float = -1.0
@export var can_be_interrupted: bool = true
@export var super_armor: bool = false
## Large-area / high-tier skills are fully invulnerable for the whole action.
## Assigned in SkillLibrary (_build) to skill_6..skill_12 of every class.
@export var grants_invincibility: bool = false
@export var tags: Array[StringName] = []

@export var animation: StringName = &"swipe"
@export var vfx_color: Color = Color(0.6, 0.9, 1.0)
@export var vfx_accent: Color = Color(0.9, 0.98, 1.0)
@export var trail: bool = false
@export var cast_vfx: StringName = &""
@export var impact_vfx: StringName = &""
@export var sfx_cast: StringName = &""
@export var sfx_impact: StringName = &""
@export var sfx_tail: StringName = &""

@export var light_energy: float = 1.2
@export var light_radius: float = 4.5
@export var camera_impact: float = 0.0
@export var impact_frames: int = 0
@export var chromatic: float = 0.0
@export var distortion: float = 0.0
@export var radial_blur: float = 0.0
@export var is_ultimate: bool = false
@export var special: StringName = &""
@export var unlock_level: int = 1
## Directional skills anchor delayed areas this far in front of the fish along
## the facing direction (there is no mouse/cursor aiming).
@export var aim_distance: float = 5.2


func total_time() -> float:
	return cast_time + active_time + recovery_time


func skill_number() -> int:
	var text := str(slot)
	if text.begins_with("skill_"):
		return clampi(int(text.trim_prefix("skill_")), 1, 12)
	return 1


func tier_index() -> int:
	var n := skill_number()
	if n <= 3:
		return 0
	if n <= 6:
		return 1
	if n <= 9:
		return 2
	if n <= 11:
		return 3
	return 4


func tier_name() -> String:
	return ["初阶", "进阶", "高阶", "禁式", "终式"][tier_index()]


func slot_label() -> String:
	var labels: Array[String] = ["A", "S", "D", "F", "G", "H", "Q", "W", "E", "R", "T", "Y"]
	return labels[skill_number() - 1]


func has_tag(tag: StringName) -> bool:
	return tags.has(tag)

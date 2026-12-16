class_name SkillData
extends Resource
## Data-only description of one combat action. Runtime nodes never own combat
## tuning; they read this resource. `hits` is an ordered list of hit windows:
##   time, shape (cone/circle/line/projectile), damage, range, angle, width,
##   knockback, launch, hitstun, poise, level, origin, telegraph, ...

@export var id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var class_id: StringName = &"sword"
@export var slot: StringName = &"basic_1"
@export var icon_path: String = ""

@export var cooldown: float = 0.0
@export var cast_time: float = 0.12
@export var active_time: float = 0.1
@export var recovery_time: float = 0.22
@export var hits: Array[Dictionary] = []
## Presentation timeline (time, fx event name, args). Purely visual: never used
## for damage decisions. Resolved by SkillFX through VFXPoolManager.
@export var events: Array[Dictionary] = []
@export var combo_next: StringName = &""
@export var chain_window: float = 0.22
@export var dodge_cancel_from: float = -1.0
@export var can_be_interrupted: bool = true
@export var super_armor: bool = false
@export var tags: Array[StringName] = []

@export var animation: StringName = &"slash"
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


func total_time() -> float:
	return cast_time + active_time + recovery_time


func slot_label() -> String:
	match slot:
		&"basic_1", &"basic_2", &"basic_3":
			return "左键"
		&"heavy":
			return "右键"
		&"skill_1":
			return "Q"
		&"skill_2":
			return "E"
		&"skill_3":
			return "Shift"
		&"ultimate":
			return "R"
	return str(slot)

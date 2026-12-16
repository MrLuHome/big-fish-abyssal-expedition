class_name HitEvent
extends RefCounted
## The single payload every combat feedback system listens to. Damage,
## hitstop, camera, post-processing, audio, VFX and damage numbers all derive
## from this object so they can never drift out of sync.

var attacker: Node
var target: Node
var damage: float = 0.0
var hit_position: Vector3 = Vector3.ZERO
var hit_direction: Vector3 = Vector3.FORWARD
var attack_type: StringName = &""
var attack_slot: StringName = &""
var hit_level: int = GameConstants.HitLevel.LIGHT
var is_critical: bool = false
var is_kill: bool = false
var hit_index: int = 0
var hitstop_duration: float = -1.0
var impact_frames: int = 0
var chromatic: float = -1.0
var distortion: float = -1.0
var radial_blur: float = 0.0
var camera_shake: float = -1.0
var light_color: Color = Color(0.65, 0.88, 1.0)
var light_energy: float = 1.0
var sfx_impact: StringName = &""
var is_ultimate: bool = false
var source_is_player: bool = true
var decal_kind: String = ""
var decal_pos: Vector3 = Vector3.ZERO
var decal_yaw: float = 0.0
var fx_kind: String = ""
var skill_id: StringName = &""
var attack_class: StringName = &""
var impact_color: Color = Color(0.65, 0.88, 1.0)
var impact_accent: Color = Color(0.9, 0.97, 1.0)
var knockback: float = 0.0
var launch: float = 0.0
var pull: float = 0.0
var hitstun: float = 0.0
var poise_damage: float = 0.0
var metadata: Dictionary = {}


func summary() -> String:
	return "%s -> %s | %.1f dmg | %s | crit=%s kill=%s" % [
		attacker.name if is_instance_valid(attacker) else "?",
		target.name if is_instance_valid(target) else "?",
		damage,
		GameConstants.HIT_LEVEL_NAMES[hit_level],
		str(is_critical),
		str(is_kill),
	]

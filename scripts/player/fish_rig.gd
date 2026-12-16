class_name FishRig
extends Node3D
## DeepSeek 大肥鱼 — 2.5D camera-facing chibi whale maid.
##
## The supplied reference image is keyed out and dressed in three outfits
## (see tools/generate_chibi_sprites.py). A camera-aligned quad renders the
## sprite with a derived outline, hit-flash and invincibility shimmer; the
## whole character is animated in the billboard plane (bob / lean / hop /
## swivel / squash) with a soft ground shadow and a golden aura for
## invincible large-area casts.
##
## Public API is compatible with the old StickRig / fish FishRig:
##   setup, begin_action, end_action, set_mode, set_locomotion, flash_hit,
##   get_effect_material_count, _class_id.

const CLASS_SPRITES := {
	"sword": "res://art/player/chibi_sword.png",
	"gun": "res://art/player/chibi_gun.png",
	"fist": "res://art/player/chibi_fist.png",
}
const ART_SIZE := Vector2(600.0, 690.0)
const ART_HEIGHT := 2.5
const ART_WIDTH := 2.5 * 600.0 / 690.0
const SPRITE_BOTTOM := -0.07
const AURA_COLOR := Color(1.0, 0.84, 0.42)

var _class_id := "sword"
var _setup_done := false
var _display_scale := 1.0
var _art_top: Node3D
var _pivot: Node3D
var _sprite: MeshInstance3D
var _sprite_material: ShaderMaterial
var _aura: MeshInstance3D
var _aura_material: ShaderMaterial
var _shadow: MeshInstance3D
var _shadow_material: ShaderMaterial
var _cam_basis := Basis.IDENTITY
var _facing_screen := Vector2.ZERO
var _flip := 1.0
var _flip_target := 1.0
var _shadow_scale := 1.0
var _cached_player: Node = null

var _action_skill: SkillData
var _anim := &""
var _action_elapsed := 0.0
var _action_cast := 0.0
var _action_active := 0.0
var _action_recovery := 0.0
var _action_total := 0.0
var _mode := &"normal"
var _mode_time := 0.0
var _moving := 0.0
var _speed_ratio := 0.0
var _run_phase := 0.0
var _clock := 0.0
var _flash := 0.0
var _invincible_glow := 0.0


func setup(class_id: String) -> void:
	if _setup_done:
		return
	_setup_done = true
	_class_id = class_id if CLASS_SPRITES.has(class_id) else "sword"
	_build_billboard()
	# Snap the camera-facing transform once immediately (so the menu hero is
	# visible on the very first rendered frame).
	_update_camera_basis()
	_apply_frame(0.0)


func set_display_scale(scale: float) -> void:
	_display_scale = clampf(scale, 0.3, 2.5)
	if _setup_done:
		_place_billboard()


func _build_billboard() -> void:
	_art_top = Node3D.new()
	_art_top.name = "SpriteBillboard"
	_art_top.top_level = true
	add_child(_art_top)

	_pivot = Node3D.new()
	_pivot.name = "AnimPivot"
	_art_top.add_child(_pivot)

	var quad := QuadMesh.new()
	quad.size = Vector2(ART_WIDTH, ART_HEIGHT)
	_sprite = MeshInstance3D.new()
	_sprite.name = "WhaleMaidSprite"
	_sprite.mesh = quad
	_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sprite.position = Vector3(0.0, SPRITE_BOTTOM + ART_HEIGHT * 0.5, 0.0)
	_sprite_material = ShaderMaterial.new()
	_sprite_material.shader = load("res://shaders/chibi_sprite.gdshader")
	_sprite_material.set_shader_parameter("tex", load(CLASS_SPRITES[_class_id]))
	_sprite_material.set_shader_parameter("flash", 0.0)
	_sprite_material.set_shader_parameter("invincible", 0.0)
	_sprite_material.set_shader_parameter("alpha_mul", 1.0)
	_sprite_material.render_priority = 2
	_sprite.material_override = _sprite_material
	_pivot.add_child(_sprite)

	# Additive golden ring behind the character while a large-area cast is
	# granting invincibility. Uses the regular additive particle material.
	var aura_quad := QuadMesh.new()
	aura_quad.size = Vector2(3.25, 3.25)
	_aura = MeshInstance3D.new()
	_aura.name = "InvincibleAura"
	_aura.mesh = aura_quad
	_aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_aura.position = Vector3(0.0, 1.28, -0.04)
	_aura_material = ShaderMaterial.new()
	_aura_material.shader = load("res://shaders/particle_add.gdshader")
	_aura_material.set_shader_parameter("tex", load("res://art/player/aura_ring.png"))
	_aura_material.set_shader_parameter("tint", AURA_COLOR)
	_aura_material.set_shader_parameter("energy", 1.7)
	_aura_material.set_shader_parameter("opacity", 0.0)
	_aura_material.render_priority = 0
	_aura.material_override = _aura_material
	_aura.visible = false
	_art_top.add_child(_aura)

	# Soft world-space shadow under the feet (not camera-facing).
	_shadow = MeshInstance3D.new()
	_shadow.name = "GroundShadow"
	_shadow.top_level = true
	var sq := QuadMesh.new()
	sq.size = Vector2(1.95, 1.15)
	_shadow.mesh = sq
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow_material = ShaderMaterial.new()
	_shadow_material.shader = load("res://shaders/chibi_shadow.gdshader")
	_shadow.material_override = _shadow_material
	add_child(_shadow)

# ─── Player-facing API ──────────────────────────────────────────────────────
func begin_action(skill: SkillData) -> void:
	_action_skill = skill
	_anim = skill.animation
	_action_elapsed = 0.0
	_action_cast = skill.cast_time
	_action_active = skill.active_time
	_action_recovery = skill.recovery_time
	_action_total = skill.total_time()
	_mode = &"normal"
	_mode_time = 0.0


func end_action() -> void:
	_action_skill = null
	_anim = &""
	_mode = &"normal"


func set_mode(mode: StringName) -> void:
	if _mode != mode:
		_mode = mode
		_mode_time = 0.0
	elif mode == &"normal":
		_mode_time = 0.0


func set_locomotion(moving_amount: float, speed_ratio: float) -> void:
	_moving = clampf(moving_amount, 0.0, 1.0)
	_speed_ratio = clampf(speed_ratio, 0.0, 1.5)


func flash_hit(amount: float = 1.0) -> void:
	_flash = maxf(_flash, amount)


func get_effect_material_count() -> int:
	return 1


# ─── Frame update ───────────────────────────────────────────────────────────
func _process(delta: float) -> void:
	if not _setup_done:
		return
	_clock += delta
	_mode_time += delta
	if _action_skill != null:
		_action_elapsed += delta
	if _moving > 0.01:
		_run_phase += delta * (8.0 + 5.0 * _speed_ratio) * (0.45 + 0.55 * _moving)
	else:
		_run_phase = lerpf(_run_phase, 0.0, 0.08)
	if _flash > 0.01:
		_flash = maxf(_flash - delta * 5.5, 0.0)
	_update_camera_basis()
	_apply_frame(delta)
	_place_billboard()
	_update_effects(delta)


func _find_player() -> Node:
	if _cached_player != null and is_instance_valid(_cached_player):
		return _cached_player
	var n: Node = get_parent()
	while n != null:
		if n.has_method("is_invincible") and n.has_method("get_facing_dir") and n.has_method("get_state"):
			_cached_player = n
			return n
		n = n.get_parent()
	return null


func _update_camera_basis() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam != null:
		_cam_basis = cam.global_transform.basis.orthonormalized()


func _place_billboard() -> void:
	if _art_top == null:
		return
	var host := get_parent() as Node3D
	if host == null:
		return
	var ground := Vector3(host.global_position.x, 0.0, host.global_position.z)
	var sb := _cam_basis * Basis.from_scale(Vector3.ONE * _display_scale)
	_art_top.global_transform = Transform3D(sb, ground)
	# Shadow: flat on the arena floor, shrinking when the character leaves ground.
	var sh_basis := Basis(Vector3.RIGHT, -PI * 0.5) * Basis.from_scale(Vector3(_shadow_scale, _shadow_scale, 1.0))
	_shadow.global_transform = Transform3D(sh_basis, ground + Vector3(0.0, 0.028, 0.0))
	_shadow.visible = _mode != &"dead"
func _update_effects(delta: float) -> void:
	var p := _find_player()
	var inv_target := 0.0
	if p != null and p.is_invincible():
		var sk: SkillData = p.get("action_skill")
		if sk != null and sk.grants_invincibility:
			inv_target = 1.0
	_invincible_glow = move_toward(_invincible_glow, inv_target, delta * 9.0)
	_sprite_material.set_shader_parameter("flash", clampf(_flash, 0.0, 1.0))
	_sprite_material.set_shader_parameter("invincible", _invincible_glow)
	_aura.visible = _invincible_glow > 0.01
	if _invincible_glow > 0.01:
		var pulse := 0.72 + 0.28 * sin(_clock * 8.5)
		_aura_material.set_shader_parameter("opacity", _invincible_glow * (0.62 + 0.22 * pulse))
		_aura_material.set_shader_parameter("energy", 1.35 + 0.55 * pulse)
		_aura.scale = Vector3.ONE * (0.94 + 0.05 * pulse)


func _ease(t: float) -> float:
	var v := clampf(t, 0.0, 1.0)
	return v * v * (3.0 - 2.0 * v)


func _apply_frame(delta: float) -> void:
	# Read facing direction (player only). Mirror left/right, but keep the
	# rich front illustration rather than pretending to be a 3D back view.
	var p := _find_player()
	var facing := Vector3.ZERO
	if p != null:
		facing = p.get_facing_dir()
		_facing_screen = Vector2(facing.dot(_cam_basis.x), facing.dot(_cam_basis.y))
		if absf(facing.x) > 0.16:
			_flip_target = -1.0 if facing.x < 0.0 else 1.0
	else:
		_facing_screen = Vector2.ZERO
		_flip_target = 1.0
	_flip = lerpf(_flip, _flip_target, 1.0 - exp(-20.0 * delta))
	if absf(_flip) < 0.05:
		_flip = 0.05 * signf(_flip_target)

	# Idle: gentle breathing, sway, bob.
	var bob := sin(_clock * 2.1) * 0.022
	var rot := sin(_clock * 1.45) * 0.024
	var sx := 1.0 + 0.006 * sin(_clock * 2.1 + 0.3)
	var sy := 1.0 - 0.005 * sin(_clock * 2.1 + 0.3)
	var shift := Vector2.ZERO
	var shadow_s := 1.0
	var aura_extra := 1.0
	var swing_axis := _flip_target
	if absf(_facing_screen.x) > 0.22:
		swing_axis = signf(_facing_screen.x)

	if _moving > 0.01:
		var hop := absf(sin(_run_phase)) * 0.12 * _moving
		bob += hop
		shadow_s -= 0.12 * (hop / 0.12)
		rot += sin(_run_phase) * 0.085 * _moving
		sx += 0.012 * sin(_run_phase)
		sy -= 0.012 * sin(_run_phase)
		shift.x += sin(_run_phase * 0.5) * 0.025 * _moving

	var t := _action_elapsed
	var total := maxf(_action_total, 0.01)
	var cast := maxf(_action_cast, 0.001)
	var active := maxf(_action_active, 0.001)
	var recovery := maxf(_action_recovery, 0.001)
	var w := _ease(clampf(t / cast, 0.0, 1.0))
	var strike := _ease(clampf((t - cast) / active, 0.0, 1.0))
	var settle := _ease(clampf((t - cast - active) / recovery, 0.0, 1.0))
	var u := clampf(t / total, 0.0, 1.0)

	if _mode == &"dodge":
		var e := sin(PI * clampf(_mode_time / 0.29, 0.0, 1.0))
		shift += _facing_screen * 0.30 * e
		rot += _facing_screen.x * 0.28 * e + swing_axis * 0.10 * e
		bob -= 0.05 * e
		sx = 1.0 - 0.04 * e
		sy = 1.0 + 0.05 * e
		shadow_s *= 1.0 - 0.12 * e
	elif _mode == &"hitstun":
		var e2 := clampf(_mode_time / 0.36, 0.0, 1.0)
		shift.x += sin(_clock * 46.0) * 0.045 * (1.0 - e2)
		rot += -swing_axis * 0.19 * (1.0 - e2) + sin(_clock * 38.0) * 0.06 * (1.0 - e2)
		bob -= 0.035
		sx = 1.035
		sy = 0.955
	elif _mode == &"dead":
		var e3 := _ease(clampf((_mode_time - 0.06) / 0.42, 0.0, 1.0))
		rot += _flip_target * 1.34 * e3
		bob -= 0.24 * e3
		sx = 1.0 + 0.04 * e3
		sy = 1.0 - 0.10 * e3
		shadow_s *= 1.0 - 0.20 * e3
	elif _action_skill != null:
		var n := _action_skill.skill_number()
		match _anim:
			&"swipe":
				var swivel := (-0.26 * w + 0.60 * strike - 0.34 * strike * settle) * swing_axis
				rot += swivel
				shift += _facing_screen * 0.22 * strike * (1.0 - settle)
				bob += 0.065 * strike * (1.0 - settle) - 0.02 * w
				sx += 0.045 * strike * (1.0 - settle)
				sy -= 0.03 * strike * (1.0 - settle)
				shadow_s *= 1.0 - 0.10 * strike * (1.0 - settle)
			&"spin":
				var turns := 1.0
				if n == 6:
					turns = 2.05
				elif n == 8:
					turns = 2.1
				elif n == 9:
					turns = 1.6
				rot += swing_axis * TAU * turns * _ease(u)
				bob += 0.10 * sin(PI * u)
				sx += 0.03 * sin(PI * u)
				sy -= 0.02 * sin(PI * u)
				shadow_s *= 1.0 - 0.14 * sin(PI * u)
			&"dash":
				var e := sin(PI * u)
				shift += _facing_screen * 0.34 * e
				rot += _facing_screen.x * 0.34 * e + swing_axis * 0.12 * e
				bob -= 0.06 * e
				sx = 1.0 - 0.05 * e
				sy = 1.0 + 0.06 * e
				shadow_s *= 1.0 - 0.12 * e
			&"uppercut":
				var hop := sin(PI * clampf((t - cast * 0.55) / (active + recovery * 0.35), 0.0, 1.0))
				bob += -0.14 * w + 0.58 * hop * (1.0 - 0.35 * settle)
				rot += swing_axis * (0.14 * w + 0.18 * strike * (1.0 - settle))
				shift += _facing_screen * 0.10 * strike * (1.0 - settle)
				sx = 1.0 + 0.05 * w - 0.05 * strike
				sy = 1.0 - 0.14 * w + 0.16 * hop - 0.06 * settle
				shadow_s *= 1.0 - 0.35 * hop
			&"slam":
				var lift := 0.50 * w * (1.0 - strike)
				bob += lift - 0.11 * strike * (1.0 - settle)
				rot += swing_axis * (0.12 * w - 0.18 * strike * (1.0 - settle))
				sx = 1.0 - 0.04 * w + 0.10 * strike * (1.0 - settle)
				sy = 1.0 + 0.08 * w - 0.17 * strike * (1.0 - settle)
				shadow_s *= 1.0 - 0.35 * w * (1.0 - strike)
			&"shoot":
				var e := sin(PI * u)
				shift -= _facing_screen * 0.13 * e
				shift.x += sin(_clock * 70.0) * 0.009 * e
				rot += -_facing_screen.x * 0.12 * e
				bob += 0.035 * e
				sx += 0.035 * e
				sy -= 0.03 * e
				shadow_s *= 1.0 - 0.06 * e
			&"cast":
				var e := _ease(clampf(t / (cast + active * 0.42), 0.0, 1.0)) * (1.0 - _ease(clampf((t - cast - active * 0.55) / recovery, 0.0, 1.0)))
				bob += 0.11 * e
				sx += 0.055 * e
				sy += 0.04 * e
				rot += sin(_clock * 3.0) * 0.02 * e
				shadow_s *= 1.0 - 0.12 * e
				aura_extra += 0.10 * e
			&"roar":
				var e := _ease(clampf(t / (cast + active * 0.32), 0.0, 1.0)) * (1.0 - _ease(clampf((t - cast - active * 0.55) / recovery, 0.0, 1.0)))
				bob += 0.16 * e
				sx += 0.075 * e
				sy += 0.055 * e
				rot += sin(_clock * 37.0) * 0.014 * e
				shift.x += sin(_clock * 29.0) * 0.018 * e
				shadow_s *= 1.0 - 0.16 * e
				aura_extra += 0.16 * e
			&"ultimate":
				var air := _ease(clampf((t - cast * 0.65) / (total - cast * 0.65), 0.0, 1.0))
				var jump := sin(PI * air)
				bob += -0.10 * w + 0.72 * jump
				sx += 0.09 * jump - 0.04 * w
				sy += 0.09 * jump - 0.04 * w
				rot += swing_axis * (0.14 * w + 0.10 * sin(air * TAU))
				shadow_s *= 1.0 - 0.42 * jump
				aura_extra += 0.20 * jump
			_:
				rot += swing_axis * 0.14 * sin(PI * u)

	_flip = clampf(_flip, -1.0, 1.0)
	_pivot.position = Vector3(shift.x, bob, 0.0)
	_pivot.rotation = Vector3(0.0, 0.0, rot)
	_pivot.scale = Vector3(_flip * sx, sy, 1.0)
	_shadow_scale = clampf(shadow_s, 0.55, 1.15)
	_aura.scale = Vector3.ONE * aura_extra

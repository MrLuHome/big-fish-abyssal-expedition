class_name CameraRig
extends Node3D
## Fixed isometric combat camera: exponential follow, cursor look-ahead,
## bounded arena framing, and additive camera impacts that always return to
## the dynamic baseline. Shake/pulses never Tween the real camera transform.

const BASE_FOV := 50.0
const OFFSET := Vector3(0.0, 9.25, 6.9)
const LOOK_HEIGHT := 1.0
const MAX_LOOKAHEAD := 1.65

var camera: Camera3D
var target_node: Node3D
var base_fov: float = BASE_FOV
var follow_offset: Vector3 = OFFSET
var lookahead_enabled := true
var focus_bias: Vector3 = Vector3.ZERO
var _target := Vector3(0, 1, 0)
var _lookahead := Vector3.ZERO
var _shake_energy := 0.0
var _shake_decay := 7.5
var _shake_seed := 0.0
var _clock := 0.0
var _fov_offset := 0.0
var _fov_velocity := 0.0
var _fov_pulse_remaining := 0.0
var _fov_pulse_duration := 0.0
var _fov_pulse_strength := 0.0
var _fov_pulse_priority := 0
var _roll_energy := 0.0
var _ring_feedback := 0.0
var _impact_count := 0
var _last_target := Vector3.ZERO
var enabled := true


func _ready() -> void:
	camera = Camera3D.new()
	camera.name = "CombatCamera"
	camera.fov = BASE_FOV
	camera.near = 0.2
	camera.far = 120.0
	add_child(camera)
	camera.current = true
	seed(1701)
	_shake_seed = randf() * 100.0


func set_target(node: Node3D) -> void:
	target_node = node
	if node != null:
		_target = node.global_position + Vector3(0, LOOK_HEIGHT, 0) + focus_bias
		_last_target = _target
	_snap()


func snap_to_arena() -> void:
	_target = Vector3(0, LOOK_HEIGHT, 0)
	_lookahead = Vector3.ZERO
	_snap()


func _snap() -> void:
	if camera == null:
		return
	camera.fov = base_fov
	var pos := _target + follow_offset
	camera.global_position = pos
	camera.look_at(_target, Vector3.UP)


func _process(delta: float) -> void:
	_clock += delta
	if camera == null or target_node == null or not is_instance_valid(target_node):
		return
	var player_pos := target_node.global_position
	var desired := player_pos + Vector3(0, LOOK_HEIGHT, 0) + focus_bias
	# Soft arena bounds. The extra margin sits inside the 21:9 extra width.
	desired.x = clampf(desired.x, -GameConstants.ROOM_HALF_EXTENTS.x + 2.4, GameConstants.ROOM_HALF_EXTENTS.x - 2.4)
	desired.z = clampf(desired.z, -GameConstants.ROOM_HALF_EXTENTS.y + 1.55, GameConstants.ROOM_HALF_EXTENTS.y - 1.55)
	var follow := 1.0 - exp(-8.5 * delta)
	_target = _target.lerp(desired, follow)
	_update_lookahead(delta, player_pos)
	_update_shake(delta)
	var look_point := _target + _lookahead
	var pos := _target + follow_offset
	# Additive shake: computed fresh from baseline each frame, never accumulated.
	var shake_offset := Vector3(sin(_clock * 73.0 + _shake_seed) * 0.7 + sin(_clock * 131.0) * 0.3,
		sin(_clock * 97.0 + _shake_seed * 1.7) * 0.55, sin(_clock * 61.0 + 1.5) * 0.35) * _shake_energy
	pos += shake_offset
	camera.global_position = pos
	camera.look_at(look_point, Vector3.UP)
	camera.rotate_object_local(Vector3.FORWARD, sin(_clock * 47.0 + _shake_seed) * _roll_energy)
	camera.fov = clampf(base_fov + _fov_offset, base_fov - 6.0, base_fov + 7.0)
	_last_target = look_point


func _update_lookahead(delta: float, player_pos: Vector3) -> void:
	if not lookahead_enabled:
		_lookahead = _lookahead.lerp(Vector3.ZERO, 1.0 - exp(-8.0 * delta))
		return
	var aim_point := get_pointer_ground_point()
	var offset := Vector3.ZERO
	if aim_point != Vector3.INF:
		var away := aim_point - player_pos
		away.y = 0.0
		offset = away.limit_length(MAX_LOOKAHEAD) * 0.85
	elif target_node.has_method("get_aim_point"):
		var aimp: Vector3 = target_node.get_aim_point()
		offset = (aimp - player_pos).limit_length(MAX_LOOKAHEAD) * 0.4
	var k := 1.0 - exp(-3.6 * delta)
	_lookahead = _lookahead.lerp(offset, k)


func _update_shake(delta: float) -> void:
	if _shake_energy > 0.0001:
		_shake_energy *= exp(-_shake_decay * delta)
		if _shake_energy < 0.0004:
			_shake_energy = 0.0
	_roll_energy = clampf(_shake_energy * 0.035, 0.0, 0.022)
	if _fov_pulse_remaining > 0.0:
		_fov_pulse_remaining = maxf(_fov_pulse_remaining - delta, 0.0)
		var k := _fov_pulse_remaining / maxf(_fov_pulse_duration, 0.001)
		_fov_offset = _fov_pulse_strength * pow(k, 1.7)
		if _fov_pulse_remaining <= 0.0:
			_fov_offset = 0.0
			_fov_pulse_priority = 0
			_fov_pulse_strength = 0.0
	elif absf(_fov_offset) > 0.0001:
		# Always drift the dynamic baseline back to zero offset.
		_fov_offset = lerpf(_fov_offset, 0.0, 1.0 - exp(-12.0 * delta))
		if absf(_fov_offset) < 0.002:
			_fov_offset = 0.0


func pulse_fov(amount: float, duration: float = 0.35, priority: int = 1) -> void:
	if _fov_pulse_remaining > 0.0 and priority < _fov_pulse_priority:
		return
	_fov_pulse_strength = amount
	_fov_pulse_duration = maxf(duration, 0.04)
	_fov_pulse_remaining = _fov_pulse_duration
	_fov_pulse_priority = priority


func add_shake(strength: float) -> void:
	if strength <= 0.0:
		return
	var setting := clampf(float(SaveManager.get_setting("screen_shake")), 0.0, 1.5)
	if setting <= 0.001:
		return
	# Merge requests: never stack unbounded; keep the larger of new / residual.
	_shake_energy = maxf(_shake_energy, strength * setting * 0.33)


func apply_hit_impact(hit: HitEvent) -> void:
	_impact_count += 1
	var strength := hit.camera_shake
	if strength < 0.0:
		strength = float(GameConstants.CAMERA_SHAKE[hit.hit_level])
	if hit.source_is_player:
		add_shake(strength)
	else:
		add_shake(maxf(strength, 0.34))
	if hit.hit_level == GameConstants.HitLevel.FINISHER or hit.is_ultimate:
		pulse_fov(3.4, 0.5, 2)
	elif hit.hit_level == GameConstants.HitLevel.BREAK:
		pulse_fov(1.0, 0.22, 1)
	elif hit.hit_level == GameConstants.HitLevel.HEAVY:
		pulse_fov(0.36, 0.16, 0)
	if not hit.source_is_player:
		_roll_energy = maxf(_roll_energy, 0.02)


func clear_feedback() -> void:
	_shake_energy = 0.0
	_roll_energy = 0.0
	_fov_offset = 0.0
	_fov_pulse_remaining = 0.0
	_fov_pulse_duration = 0.0
	_fov_pulse_strength = 0.0
	_fov_pulse_priority = 0
	if camera != null:
		camera.fov = base_fov
	_snap()


func get_pointer_ground_point() -> Vector3:
	## Cursor aim: cast a ray from the camera through the mouse pointer and
	## intersect the gameplay XZ plane at waist height (y = 0).
	if camera == null or not is_inside_tree():
		return Vector3.INF
	var mouse := get_viewport().get_mouse_position()
	var origin := camera.project_ray_origin(mouse)
	var normal := camera.project_ray_normal(mouse)
	if absf(normal.y) < 0.0001:
		return Vector3.INF
	var t := -origin.y / normal.y
	if t <= 0.0:
		return Vector3.INF
	var p := origin + normal * t
	if absf(p.x) > 55.0 or absf(p.z) > 55.0:
		return Vector3.INF
	return p


func debug_state() -> Dictionary:
	return {
		"fov_offset": _fov_offset, "shake_energy": _shake_energy, "lookahead": _lookahead,
		"target": _target, "fov": camera.fov if camera != null else 0.0,
		"impacts": _impact_count, "pulse_remaining": _fov_pulse_remaining,
	}

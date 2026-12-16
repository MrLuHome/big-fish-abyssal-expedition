extends Node
## Single owner of all full-screen post effects. Skills call request_*() and
## never touch the CanvasLayer shader directly. Requests merge by priority and
## remaining duration; every timer runs in real time and always returns to zero.

const LAYER := 5

var _layer: CanvasLayer
var _rect: ColorRect
var _material: ShaderMaterial
var _last_usec := 0

var _impact_frames_left := 0
var _impact_priority := -1

var _chromatic_strength := 0.0
var _chromatic_remaining := 0.0
var _chromatic_duration := 0.0
var _chromatic_priority := -1

var _blur_strength := 0.0
var _blur_remaining := 0.0
var _blur_duration := 0.0
var _blur_priority := -1

var _heat_strength := 0.0
var _heat_remaining := 0.0
var _heat_duration := 0.0
var _heat_priority := -1

var _ult_remaining := 0.0
var _ult_duration := 0.0
var _ult_elapsed := 0.0
var _ult_style := 0.0
var _ult_strength := 0.0
var _ult_color := Vector3(0.45, 0.68, 1.0)

var _danger := 0.0
var _visible := false
var _settings_cache: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 90
	_layer = CanvasLayer.new()
	_layer.name = "PostProcessLayer"
	_layer.layer = LAYER
	add_child(_layer)
	_rect = ColorRect.new()
	_rect.name = "PostProcessRect"
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.color = Color.WHITE
	_rect.visible = false
	_material = ShaderMaterial.new()
	_material.shader = load("res://shaders/post_process.gdshader")
	_rect.material = _material
	_layer.add_child(_rect)
	_last_usec = Time.get_ticks_usec()
	SaveManager.settings_changed.connect(_on_setting_changed)
	_cache_settings()


func _cache_settings() -> void:
	_settings_cache = {
		"impact_frames_mode": SaveManager.get_setting("impact_frames_mode"),
		"chromatic_enabled": SaveManager.get_setting("chromatic_enabled"),
		"radial_blur_enabled": SaveManager.get_setting("radial_blur_enabled"),
	}


func _on_setting_changed(key: String, _value: Variant) -> void:
	if key in ["impact_frames_mode", "chromatic_enabled", "radial_blur_enabled"]:
		_cache_settings()
	if key == "impact_frames_mode" and _value == "off":
		_impact_frames_left = 0
	if key == "chromatic_enabled" and not _value:
		_chromatic_remaining = 0.0
		_chromatic_strength = 0.0
	if key == "radial_blur_enabled" and not _value:
		_blur_remaining = 0.0
		_blur_strength = 0.0
	_refresh_visibility()


func request_impact(frames: int, priority: int = 2, is_ultimate: bool = false) -> void:
	if frames <= 0:
		return
	var mode: String = str(_settings_cache.get("impact_frames_mode", "all"))
	if mode == "off":
		return
	if mode == "ultimate" and not is_ultimate:
		return
	if _impact_frames_left > 0 and priority < _impact_priority:
		return
	if priority >= _impact_priority:
		_impact_priority = priority
		_impact_frames_left = maxi(_impact_frames_left, frames)
	_refresh_visibility()


func request_chromatic(strength: float, duration: float = 0.12, priority: int = 1) -> void:
	if not bool(_settings_cache.get("chromatic_enabled", true)):
		return
	if strength <= 0.0 or duration <= 0.0:
		return
	if _chromatic_remaining > 0.0 and priority < _chromatic_priority:
		_chromatic_remaining = maxf(_chromatic_remaining, duration)
		return
	_chromatic_strength = maxf(_chromatic_strength, strength) if _chromatic_remaining > 0.0 else strength
	_chromatic_remaining = maxf(_chromatic_remaining, duration)
	_chromatic_duration = maxf(duration, _chromatic_remaining)
	_chromatic_priority = maxi(_chromatic_priority, priority)
	_refresh_visibility()


func request_radial_blur(strength: float, duration: float = 0.18, priority: int = 1) -> void:
	if not bool(_settings_cache.get("radial_blur_enabled", true)):
		return
	if strength <= 0.0 or duration <= 0.0:
		return
	if _blur_remaining > 0.0 and priority < _blur_priority:
		_blur_remaining = maxf(_blur_remaining, duration)
		return
	_blur_strength = maxf(_blur_strength, strength) if _blur_remaining > 0.0 else strength
	_blur_remaining = maxf(_blur_remaining, duration)
	_blur_duration = maxf(duration, _blur_remaining)
	_blur_priority = maxi(_blur_priority, priority)
	_refresh_visibility()


func request_heat(strength: float, duration: float = 0.3, priority: int = 1) -> void:
	if strength <= 0.0 or duration <= 0.0:
		return
	if _heat_remaining > 0.0 and priority < _heat_priority:
		_heat_remaining = maxf(_heat_remaining, duration)
		return
	_heat_strength = maxf(_heat_strength, strength) if _heat_remaining > 0.0 else strength
	_heat_remaining = maxf(_heat_remaining, duration)
	_heat_duration = maxf(duration, _heat_remaining)
	_heat_priority = maxi(_heat_priority, priority)
	_refresh_visibility()


func request_ultimate_visual(style: String, color: Color, duration: float = 2.2) -> void:
	## Full-screen "终式" energy overlay. 3D arena effects and the HUD stay
	## separate; this only adds a screen-space light pattern below the UI.
	_ult_style = 0.0
	match style:
		"gun":
			_ult_style = 1.0
		"fist":
			_ult_style = 2.0
	_ult_duration = maxf(duration, 0.25)
	_ult_remaining = _ult_duration
	_ult_elapsed = 0.0
	_ult_strength = 1.0
	_ult_color = Vector3(color.r, color.g, color.b)
	_refresh_visibility()


func clear_feedback() -> void:
	_impact_frames_left = 0
	_impact_priority = -1
	_chromatic_strength = 0.0
	_chromatic_remaining = 0.0
	_chromatic_duration = 0.0
	_chromatic_priority = -1
	_blur_strength = 0.0
	_blur_remaining = 0.0
	_blur_duration = 0.0
	_blur_priority = -1
	_heat_strength = 0.0
	_heat_remaining = 0.0
	_heat_duration = 0.0
	_heat_priority = -1
	_ult_remaining = 0.0
	_ult_duration = 0.0
	_ult_elapsed = 0.0
	_ult_strength = 0.0
	_push_uniforms()
	_refresh_visibility()


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var real_dt := float(now - _last_usec) / 1_000_000.0
	_last_usec = now
	real_dt = clampf(real_dt, 0.0, 0.2)

	if _impact_frames_left > 0:
		# One decrement per rendered frame = the requested 2-4 frame flash.
		_impact_frames_left -= 1
		if _impact_frames_left <= 0:
			_impact_frames_left = 0
			_impact_priority = -1

	_chromatic_remaining = _decay(_chromatic_remaining, real_dt)
	_blur_remaining = _decay(_blur_remaining, real_dt)
	_heat_remaining = _decay(_heat_remaining, real_dt)
	if _ult_remaining > 0.0:
		_ult_remaining = maxf(_ult_remaining - real_dt, 0.0)
		_ult_elapsed += real_dt
		if _ult_remaining <= 0.0:
			_ult_strength = 0.0
	if _chromatic_remaining <= 0.0:
		_chromatic_strength = 0.0
		_chromatic_duration = 0.0
		_chromatic_priority = -1
	if _blur_remaining <= 0.0:
		_blur_strength = 0.0
		_blur_duration = 0.0
		_blur_priority = -1
	if _heat_remaining <= 0.0:
		_heat_strength = 0.0
		_heat_duration = 0.0
		_heat_priority = -1

	_update_danger()
	_push_uniforms()
	_refresh_visibility()


func _decay(remaining: float, dt: float) -> float:
	return maxf(remaining - dt, 0.0)


func _update_danger() -> void:
	var active := GameManager.is_run_live()
	if not active:
		_danger = 0.0
		return
	var max_hp := float(GameManager.max_hp)
	if max_hp <= 0.0:
		_danger = 0.0
		return
	var ratio := float(GameManager.hp) / max_hp
	_danger = clampf((0.32 - ratio) / 0.32, 0.0, 1.0)


func _envelope(remaining: float, duration: float) -> float:
	if remaining <= 0.0 or duration <= 0.0:
		return 0.0
	var t := clampf(remaining / duration, 0.0, 1.0)
	return t * t


func _push_uniforms() -> void:
	if _material == null:
		return
	_material.set_shader_parameter("impact", 1.0 if _impact_frames_left > 0 else 0.0)
	_material.set_shader_parameter("chromatic", _chromatic_strength * _envelope(_chromatic_remaining, _chromatic_duration))
	_material.set_shader_parameter("radial_blur", _blur_strength * _envelope(_blur_remaining, _blur_duration))
	_material.set_shader_parameter("heat", _heat_strength * _envelope(_heat_remaining, _heat_duration))
	_material.set_shader_parameter("ult_strength", _ult_strength if _ult_remaining > 0.0 else 0.0)
	_material.set_shader_parameter("ult_time", _ult_elapsed)
	_material.set_shader_parameter("ult_duration", _ult_duration)
	_material.set_shader_parameter("ult_style", _ult_style)
	_material.set_shader_parameter("ult_color", _ult_color)
	_material.set_shader_parameter("danger", _danger)


func _refresh_visibility() -> void:
	var should_show := _impact_frames_left > 0 or _chromatic_remaining > 0.0 or _blur_remaining > 0.0 or _heat_remaining > 0.0 or _ult_remaining > 0.0 or _danger > 0.001
	if _rect != null:
		_rect.visible = should_show
	_visible = should_show


func is_busy() -> bool:
	return _impact_frames_left > 0 or _chromatic_remaining > 0.0 or _blur_remaining > 0.0 or _heat_remaining > 0.0 or _ult_remaining > 0.0


func debug_state() -> Dictionary:
	return {
		"impact_frames_left": _impact_frames_left,
		"impact_priority": _impact_priority,
		"chromatic_remaining": _chromatic_remaining,
		"chromatic_strength": _chromatic_strength,
		"blur_remaining": _blur_remaining,
		"blur_strength": _blur_strength,
		"heat_remaining": _heat_remaining,
		"heat_strength": _heat_strength,
		"ult_remaining": _ult_remaining,
		"ult_strength": _ult_strength,
		"ult_style": _ult_style,
		"danger": _danger,
		"visible": _visible,
	}

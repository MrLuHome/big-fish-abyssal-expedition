extends Node
## The ONLY script allowed to write Engine.time_scale for combat feel.
## Handles merged hitstop requests plus the Perfect Dodge slow-motion channel.
## Timers use real wall-clock microseconds so they expire correctly while the
## game is slowed. UI, audio and post-processing are not scaled by this.

signal hitstop_started(duration: float, priority: int)
signal slowmo_started(duration: float)
signal time_restored

var _base_time_scale := 1.0
var _last_usec := 0
var _hit_active := false
var _hit_remaining := 0.0
var _hit_priority := 0
var _hit_factor := 1.0
var _slow_active := false
var _slow_remaining := 0.0
var _slow_priority := 0
var _slow_factor := 1.0
var _was_active := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -100
	_last_usec = Time.get_ticks_usec()
	_base_time_scale = Engine.time_scale if Engine.time_scale > 0.01 else 1.0


func _any_active() -> bool:
	return _hit_active or _slow_active


func request(duration: float, priority: int = 1, strength: float = 0.05) -> void:
	if duration <= 0.0:
		return
	if not _any_active():
		_base_time_scale = Engine.time_scale if Engine.time_scale > 0.01 else 1.0
		_last_usec = Time.get_ticks_usec()
	if not _hit_active:
		_hit_active = true
		_hit_remaining = duration
		_hit_priority = priority
		_hit_factor = clampf(strength, 0.01, 1.0)
		hitstop_started.emit(duration, priority)
	else:
		# Extend the remaining freeze, but never let a weaker follow-up shorten
		# or weaken an already-stronger freeze.
		_hit_remaining = maxf(_hit_remaining, duration)
		if priority >= _hit_priority:
			_hit_priority = priority
			_hit_factor = minf(_hit_factor, clampf(strength, 0.01, 1.0))
	_apply_time_scale()
	_was_active = true


func request_slowmo(scale: float = 0.35, duration: float = 0.25, priority: int = 1) -> void:
	if duration <= 0.0:
		return
	if not _any_active():
		_base_time_scale = Engine.time_scale if Engine.time_scale > 0.01 else 1.0
		_last_usec = Time.get_ticks_usec()
	if not _slow_active:
		_slow_active = true
		_slow_remaining = duration
		_slow_priority = priority
		_slow_factor = clampf(scale, 0.02, 1.0)
		slowmo_started.emit(duration)
	else:
		_slow_remaining = maxf(_slow_remaining, duration)
		if priority >= _slow_priority:
			_slow_priority = priority
			_slow_factor = minf(_slow_factor, clampf(scale, 0.02, 1.0))
	_apply_time_scale()
	_was_active = true


func _apply_time_scale() -> void:
	if not _any_active():
		Engine.time_scale = _base_time_scale
		if _was_active:
			time_restored.emit()
		_was_active = false
		return
	var factor := 1.0
	if _hit_active:
		factor *= _hit_factor
	if _slow_active:
		factor *= _slow_factor
	Engine.time_scale = clampf(_base_time_scale * factor, 0.01, 4.0)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var real_dt := float(now - _last_usec) / 1_000_000.0
	_last_usec = now
	real_dt = clampf(real_dt, 0.0, 0.25)
	if real_dt <= 0.0:
		return
	var changed := false
	if _hit_active:
		_hit_remaining -= real_dt
		if _hit_remaining <= 0.0:
			_hit_active = false
			_hit_remaining = 0.0
			_hit_priority = 0
			_hit_factor = 1.0
			changed = true
	if _slow_active:
		_slow_remaining -= real_dt
		if _slow_remaining <= 0.0:
			_slow_active = false
			_slow_remaining = 0.0
			_slow_priority = 0
			_slow_factor = 1.0
			changed = true
	if changed or not _any_active():
		_apply_time_scale()


func clear() -> void:
	_hit_active = false
	_hit_remaining = 0.0
	_hit_priority = 0
	_hit_factor = 1.0
	_slow_active = false
	_slow_remaining = 0.0
	_slow_priority = 0
	_slow_factor = 1.0
	Engine.time_scale = _base_time_scale if _base_time_scale > 0.01 else 1.0
	_was_active = false
	_last_usec = Time.get_ticks_usec()
	time_restored.emit()


func is_active() -> bool:
	return _any_active()


func debug_state() -> Dictionary:
	return {
		"hit_active": _hit_active,
		"hit_remaining": _hit_remaining,
		"hit_priority": _hit_priority,
		"hit_factor": _hit_factor,
		"slow_active": _slow_active,
		"slow_remaining": _slow_remaining,
		"slow_factor": _slow_factor,
		"time_scale": Engine.time_scale,
		"base": _base_time_scale,
	}

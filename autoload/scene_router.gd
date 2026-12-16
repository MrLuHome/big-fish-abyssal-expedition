extends Node
## Persistent fade layer and scene switching. Used for cold-start boot fade and
## menu transitions; room-to-room swaps are handled in-world with soft fades so
## the key art stays visible.

signal scene_changed(path: String)

const FADE_LAYER := 110

var _layer: CanvasLayer
var _rect: ColorRect
var _label: Label
var _tween: Tween
var transitioning := false
var current_scene_path := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_layer = CanvasLayer.new()
	_layer.layer = FADE_LAYER
	add_child(_layer)
	_rect = ColorRect.new()
	_rect.color = Color(0.004, 0.006, 0.012, 0.0)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_rect)
	_label = Label.new()
	_label.text = ""
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 28)
	_label.add_theme_color_override("font_color", Color(0.85, 0.92, 1.0, 0.9))
	_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_label)


func set_alpha(alpha: float) -> void:
	## Instant cover for cold boot before the first reveal animation.
	if _rect == null:
		_ready()
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_rect.color.a = clampf(alpha, 0.0, 1.0)


func _get_rect() -> ColorRect:
	if _rect == null:
		_ready()
	return _rect


func _fade_tween(alpha: float, duration: float) -> Tween:
	var rect := _get_rect()
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_tween.tween_property(rect, "color:a", alpha, maxf(duration, 0.001))
	return _tween


func blackout(duration: float = 0.22) -> void:
	await _fade_tween(1.0, duration).finished


func reveal(duration: float = 0.28) -> void:
	await _fade_tween(0.0, duration).finished


func set_loading_text(text: String) -> void:
	_label.text = text


func change_scene(path: String, duration: float = 0.22) -> void:
	if transitioning:
		return
	transitioning = true
	await blackout(duration)
	var err := get_tree().change_scene_to_file(path)
	if err != OK:
		push_error("场景切换失败：%s" % path)
	await get_tree().process_frame
	await get_tree().process_frame
	current_scene_path = path
	await reveal(duration)
	transitioning = false
	scene_changed.emit(path)


func reload_current(duration: float = 0.2) -> void:
	transitioning = false
	await change_scene("res://scenes/main/main.tscn", duration)


func is_covered() -> bool:
	return _rect != null and _rect.color.a > 0.95

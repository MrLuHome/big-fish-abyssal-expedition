class_name SafeArea
extends Control
## 16:9 design canvas centred inside any aspect ratio. On 21:9 displays the
## extra width becomes atmospheric margin instead of pushing UI to the edges.

const DESIGN := Vector2(1920.0, 1080.0)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)
	_update_size()


func _process(_delta: float) -> void:
	_update_size()


func _update_size() -> void:
	var vp := get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return
	var s := minf(vp.x / DESIGN.x, vp.y / DESIGN.y)
	var new_pos := (vp - DESIGN * s) * 0.5
	if scale != Vector2(s, s) or size != DESIGN or position != new_pos:
		scale = Vector2(s, s)
		size = DESIGN
		position = new_pos


func design_scale() -> float:
	return size.x / DESIGN.x if size.x > 0.0 else 1.0

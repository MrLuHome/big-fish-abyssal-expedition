class_name Telegraph
extends MeshInstance3D
## Pooled ground warning/target-area indicator. Geometry and timing match the
## real hit test; the shader animates fill progress, scanning wave and border.
## It always disappears when its duration ends, even if the owner dies.

static var _mesh_cache: Dictionary = {}

var active := false
var elapsed := 0.0
var duration := 0.5
var base_scale := Vector3.ONE
var _mat: ShaderMaterial


func _init() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/telegraph.gdshader")
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false
	set_process(false)


func setup(shape: String, center: Vector3, dir: Vector3, radius: float, angle_deg: float,
		length: float, width: float, inner_ratio: float, fill_color: Color, edge_color: Color,
		show_time: float, opacity: float = 1.0) -> void:
	active = true
	elapsed = 0.0
	duration = maxf(show_time, 0.02)
	var shape_mode := 0
	match shape:
		"circle":
			shape_mode = 0
			mesh = _get_mesh("circle")
			base_scale = Vector3(radius, 1.0, radius)
		"cone":
			shape_mode = 1
			mesh = _get_cone(angle_deg)
			base_scale = Vector3(radius, 1.0, radius)
		"line":
			shape_mode = 2
			mesh = _get_mesh("line")
			base_scale = Vector3(width, 1.0, length)
		"ring":
			shape_mode = 3
			mesh = _get_ring(inner_ratio)
			base_scale = Vector3(radius, 1.0, radius)
		_:
			shape_mode = 0
			mesh = _get_mesh("circle")
			base_scale = Vector3(radius, 1.0, radius)
	_mat.set_shader_parameter("fill_color", fill_color)
	_mat.set_shader_parameter("edge_color", edge_color)
	_mat.set_shader_parameter("shape_mode", shape_mode)
	_mat.set_shader_parameter("progress", 0.0)
	_mat.set_shader_parameter("flash", 0.0)
	_mat.set_shader_parameter("opacity", opacity)
	_mat.set_shader_parameter("intensity", 1.04)
	var basis := VfxGeometry.facing_basis(dir)
	basis = basis * Basis.from_scale(base_scale)
	global_transform = Transform3D(basis, center + Vector3(0, 0.045, 0))
	visible = true
	set_process(true)


static func _get_mesh(kind: String) -> Mesh:
	if not _mesh_cache.has(kind):
		match kind:
			"circle":
				_mesh_cache[kind] = VfxGeometry.circle(56)
			"line":
				_mesh_cache[kind] = VfxGeometry.line_rect(1.0, 1.0)
			"ring":
				_mesh_cache[kind] = VfxGeometry.ring(0.72, 1.0, 56, 3)
		# duplicate to avoid sharing ArrayMesh if a future variant changes it
		_mesh_cache[kind] = (_mesh_cache[kind] as Mesh).duplicate()
	return _mesh_cache[kind]


static func _get_cone(angle_deg: float) -> Mesh:
	var key := "cone_%d" % int(round(angle_deg))
	if not _mesh_cache.has(key):
		_mesh_cache[key] = VfxGeometry.cone(angle_deg, 18, 4)
	return _mesh_cache[key]


static func _get_ring(inner_ratio: float) -> Mesh:
	var key := "ring_%d" % int(round(inner_ratio * 100.0))
	if not _mesh_cache.has(key):
		_mesh_cache[key] = VfxGeometry.ring(clampf(inner_ratio, 0.05, 0.92), 1.0, 56, 3)
	return _mesh_cache[key]


func _process(delta: float) -> void:
	if not active:
		set_process(false)
		return
	elapsed += delta
	var progress := clampf(elapsed / duration, 0.0, 1.0)
	_mat.set_shader_parameter("progress", progress)
	var remaining := duration - elapsed
	_mat.set_shader_parameter("flash", clampf((0.1 - remaining) / 0.1, 0.0, 1.0) * 0.45 if remaining < 0.1 else 0.0)
	if elapsed >= duration:
		release()


func release() -> void:
	active = false
	visible = false
	set_process(false)

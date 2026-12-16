class_name EnemyRig
extends Node3D
## Distinct procedural silhouettes for every enemy archetype, with a compact
## set of readable actions: hover/bob, move stride, wind-up, lunge, hit flash,
## topple-and-settle death. Uses the same ink + fresnel material as the player.

const TYPES := ["melee", "ranged", "heavy", "elite", "boss"]
const RIM := {"sword": Color(0.55, 0.9, 1.0), "gun": Color(1, 0.72, 0.34), "fist": Color(1, 0.46, 0.27)}

var enemy_type := "melee"
var accent := Color(1, 1, 1)
var base_color := Color(1, 1, 1)
var _root: Node3D
var _body: Node3D
var _arm_r: Node3D
var _arm_l: Node3D
var _leg_r: Node3D
var _leg_l: Node3D
var _head: Node3D
var _mats: Array[ShaderMaterial] = []
var _xray: ShaderMaterial
var _flash := 0.0
var _clock := 0.0
var _hover := 0.0
var _moving := 0.0
var _stride := 0.0
var _windup_t := 0.0
var _windup_total := 0.5
var _striking := false
var _strike_t := 0.0
var _death_t := -1.0
var _spawn_scale := 1.0
var _dead := false
var _is_caster := false
var _halo: Node3D
var _core_mat: ShaderMaterial
var _torso_base_y := 1.0
var _height := 1.8
var _eye_light: OmniLight3D
var _death_sign := 1.0


func setup(type: String, color: Color, accent_color: Color) -> void:
	enemy_type = type if TYPES.has(type) else "melee"
	accent = accent_color
	base_color = color
	_build()
	_spawn_scale = 0.0


func _make_ink(body: Color, rim: Color, energy: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/ink_body.gdshader")
	m.set_shader_parameter("body_color", body)
	m.set_shader_parameter("rim_color", rim)
	m.set_shader_parameter("rim_power", 2.6)
	m.set_shader_parameter("rim_energy", energy)
	m.render_priority = 2
	_mats.append(m)
	return m


func _part(parent: Node3D, mesh: Mesh, pos: Vector3, rot: Vector3, mat: ShaderMaterial, outline: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	if outline and enemy_type in ["elite", "boss"]:
		var o := MeshInstance3D.new()
		o.mesh = mesh
		o.material_override = _xray
		mi.add_child(o)
	return mi


func _capsule(r: float, h: float, segs: int = 12) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = h
	m.radial_segments = segs
	m.rings = 4
	return m


func _sphere(r: float, segs: int = 14) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = segs
	m.rings = maxi(segs / 2, 4)
	return m


func _box(s: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = s
	return m


func _cone(r: float, h: float, segs: int = 12) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = 0.0
	m.bottom_radius = r
	m.height = h
	m.radial_segments = segs
	m.rings = 1
	return m


func _build() -> void:
	_xray = ShaderMaterial.new()
	_xray.shader = load("res://shaders/xray_outline.gdshader")
	_xray.set_shader_parameter("outline_color", base_color.lerp(accent, 0.35))
	_xray.set_shader_parameter("intensity", 1.6)
	_xray.set_shader_parameter("opacity", 0.8)
	_xray.set_shader_parameter("grow", 0.03)
	_xray.render_priority = 10
	var rim_col := base_color.lerp(accent, 0.22)
	var body_mat := _make_ink(Color(0.006, 0.008, 0.013), rim_col, 1.35)
	var armor_mat := _make_ink(Color(0.012, 0.014, 0.02), rim_col.lerp(Color.WHITE, 0.08), 1.55)
	var bright_mat := _make_ink(Color(0.09, 0.065, 0.05), rim_col.lerp(accent, 0.35), 1.7)
	_core_mat = _make_ink(Color(0.34, 0.085, 0.035), accent.lerp(Color.WHITE, 0.2), 2.0)
	_root = Node3D.new()
	_root.name = "VisualRoot"
	add_child(_root)
	_body = Node3D.new()
	_root.add_child(_body)
	match enemy_type:
		"melee":
			_build_melee(body_mat, bright_mat)
		"ranged":
			_build_ranged(body_mat, bright_mat, armor_mat)
		"heavy":
			_build_heavy(body_mat, armor_mat, bright_mat)
		"elite":
			_build_elite(body_mat, armor_mat, bright_mat)
		"boss":
			_build_boss(body_mat, armor_mat, bright_mat)
	_eye_light = OmniLight3D.new()
	_eye_light.light_color = accent
	_eye_light.light_energy = 0.35 if enemy_type != "boss" else 0.8
	_eye_light.omni_range = 1.7 if enemy_type != "boss" else 3.0
	_eye_light.shadow_enabled = false
	_eye_light.position = Vector3(0, _height, -0.15)
	_root.add_child(_eye_light)


func _build_melee(body_mat: ShaderMaterial, bright_mat: ShaderMaterial) -> void:
	_height = 1.85
	_hover = 0.12
	# floating wraith: hooded head, long clawed arms, tattered tail
	var torso := _capsule(0.22, 0.78)
	_part(_body, torso, Vector3(0, 1.15, 0), Vector3(-0.16, 0, 0), body_mat, true)
	_head = Node3D.new()
	_head.position = Vector3(0, 1.62, -0.06)
	_body.add_child(_head)
	var hood := _cone(0.29, 0.56)
	_part(_head, hood, Vector3(0, 0.18, 0.02), Vector3(-0.22, 0, 0), bright_mat, true)
	_part(_head, _sphere(0.17, 12), Vector3(0, 0.0, -0.04), Vector3.ZERO, body_mat)
	# eyes
	_part(_head, _box(Vector3(0.055, 0.037, 0.035)), Vector3(0.07, -0.01, -0.2), Vector3.ZERO, _core_mat)
	_part(_head, _box(Vector3(0.055, 0.037, 0.035)), Vector3(-0.07, -0.01, -0.2), Vector3.ZERO, _core_mat)
	# tattered tail
	for k in 3:
		_part(_body, _box(Vector3(0.16 - k * 0.035, 0.5 - k * 0.1, 0.055)), Vector3((k - 1) * 0.14, 0.5 - k * 0.08, 0.12 + k * 0.06),
			Vector3(0.3, 0, (k - 1) * 0.24), body_mat, false)
	_arm_r = Node3D.new()
	_arm_r.position = Vector3(0.29, 1.36, 0)
	_body.add_child(_arm_r)
	_part(_arm_r, _capsule(0.075, 0.52), Vector3(0, -0.22, 0), Vector3.ZERO, body_mat, true)
	_part(_arm_r, _box(Vector3(0.09, 0.72, 0.035)), Vector3(0, -0.68, -0.03), Vector3(-0.1, 0, 0), bright_mat)
	_part(_arm_r, _box(Vector3(0.07, 0.52, 0.03)), Vector3(0.07, -0.58, -0.08), Vector3(-0.1, 0.3, 0), bright_mat)
	_arm_l = Node3D.new()
	_arm_l.position = Vector3(-0.29, 1.36, 0)
	_body.add_child(_arm_l)
	_part(_arm_l, _capsule(0.075, 0.52), Vector3(0, -0.22, 0), Vector3.ZERO, body_mat, true)
	_part(_arm_l, _box(Vector3(0.09, 0.72, 0.035)), Vector3(0, -0.68, -0.03), Vector3(-0.1, 0, 0), bright_mat)
	_part(_arm_l, _box(Vector3(0.07, 0.52, 0.03)), Vector3(-0.07, -0.58, -0.08), Vector3(-0.1, -0.3, 0), bright_mat)


func _build_ranged(body_mat: ShaderMaterial, bright_mat: ShaderMaterial, armor_mat: ShaderMaterial) -> void:
	_height = 2.2
	_is_caster = true
	# robe body, tall collar, floating oracle eye
	var robe := CylinderMesh.new()
	robe.top_radius = 0.21
	robe.bottom_radius = 0.46
	robe.height = 1.12
	robe.radial_segments = 14
	_part(_body, robe, Vector3(0, 0.56, 0), Vector3.ZERO, body_mat, true)
	_part(_body, _capsule(0.2, 0.64), Vector3(0, 1.28, 0), Vector3.ZERO, armor_mat, true)
	_head = Node3D.new()
	_head.position = Vector3(0, 1.85, 0)
	_body.add_child(_head)
	_part(_head, _sphere(0.2), Vector3.ZERO, Vector3.ZERO, body_mat, true)
	# tall collar cones
	_part(_head, _cone(0.13, 0.5, 10), Vector3(0.24, 0.2, 0.08), Vector3(0.1, 0, -0.5), bright_mat)
	_part(_head, _cone(0.13, 0.5, 10), Vector3(-0.24, 0.2, 0.08), Vector3(0.1, 0, 0.5), bright_mat)
	# glowing single eye
	_part(_head, _sphere(0.085, 12), Vector3(0, 0.01, -0.17), Vector3.ZERO, _core_mat)
	_arm_r = Node3D.new()
	_arm_r.position = Vector3(0.25, 1.42, 0)
	_body.add_child(_arm_r)
	_part(_arm_r, _capsule(0.065, 0.6), Vector3(0, -0.24, -0.05), Vector3(-0.25, 0, 0), body_mat, true)
	var staff := CylinderMesh.new()
	staff.top_radius = 0.028
	staff.bottom_radius = 0.04
	staff.height = 1.65
	staff.radial_segments = 8
	_part(_arm_r, staff, Vector3(0, -0.6, -0.33), Vector3(-0.22, 0, 0), bright_mat)
	_part(_arm_r, _sphere(0.13, 12), Vector3(0, -1.36, -0.48), Vector3.ZERO, _core_mat)
	_arm_l = Node3D.new()
	_arm_l.position = Vector3(-0.25, 1.42, 0)
	_body.add_child(_arm_l)
	_part(_arm_l, _capsule(0.065, 0.6), Vector3(0, -0.24, -0.05), Vector3(-0.35, 0, 0), body_mat, true)
	_part(_arm_l, _sphere(0.095, 10), Vector3(0, -0.55, -0.15), Vector3.ZERO, _core_mat)


func _build_heavy(body_mat: ShaderMaterial, armor_mat: ShaderMaterial, bright_mat: ShaderMaterial) -> void:
	_height = 2.5
	_hover = 0.0
	# colossal torso and pauldrons, tiny visored head, hammer fists
	_part(_body, _capsule(0.34, 1.02), Vector3(0, 1.22, 0), Vector3.ZERO, armor_mat, false)
	_part(_body, _box(Vector3(0.7, 0.55, 0.48)), Vector3(0, 1.08, 0), Vector3.ZERO, body_mat, true)
	_part(_body, _sphere(0.28, 14), Vector3(0.46, 1.6, 0), Vector3.ZERO, armor_mat, false)
	_part(_body, _sphere(0.28, 14), Vector3(-0.46, 1.6, 0), Vector3.ZERO, armor_mat, false)
	_part(_body, _box(Vector3(0.72, 0.085, 0.4)), Vector3(0, 1.7, 0), Vector3.ZERO, bright_mat)
	_head = Node3D.new()
	_head.position = Vector3(0, 1.84, 0)
	_body.add_child(_head)
	_part(_head, _box(Vector3(0.28, 0.22, 0.26)), Vector3.ZERO, Vector3.ZERO, body_mat, true)
	_part(_head, _box(Vector3(0.24, 0.036, 0.035)), Vector3(0, 0.01, -0.14), Vector3.ZERO, _core_mat)
	# molten chest cracks
	_part(_body, _box(Vector3(0.045, 0.45, 0.03)), Vector3(0.08, 1.2, -0.24), Vector3(0, 0, 0.32), _core_mat)
	_part(_body, _box(Vector3(0.04, 0.3, 0.03)), Vector3(-0.1, 1.12, -0.24), Vector3(0, 0, -0.46), _core_mat)
	# arms
	_arm_r = Node3D.new()
	_arm_r.position = Vector3(0.5, 1.5, 0)
	_body.add_child(_arm_r)
	_part(_arm_r, _capsule(0.15, 0.8), Vector3(0, -0.35, 0), Vector3.ZERO, armor_mat, true)
	_part(_arm_r, _box(Vector3(0.34, 0.4, 0.38)), Vector3(0, -0.82, -0.02), Vector3.ZERO, armor_mat, false)
	_part(_arm_r, _box(Vector3(0.37, 0.09, 0.4)), Vector3(0, -0.92, -0.02), Vector3.ZERO, bright_mat)
	_arm_l = Node3D.new()
	_arm_l.position = Vector3(-0.5, 1.5, 0)
	_body.add_child(_arm_l)
	_part(_arm_l, _capsule(0.15, 0.8), Vector3(0, -0.35, 0), Vector3.ZERO, armor_mat, true)
	_part(_arm_l, _box(Vector3(0.34, 0.4, 0.38)), Vector3(0, -0.82, -0.02), Vector3.ZERO, armor_mat, false)
	_part(_arm_l, _box(Vector3(0.37, 0.09, 0.4)), Vector3(0, -0.92, -0.02), Vector3.ZERO, bright_mat)
	# short thick legs
	_leg_r = Node3D.new()
	_leg_r.position = Vector3(0.24, 0.72, 0)
	_body.add_child(_leg_r)
	_part(_leg_r, _capsule(0.15, 0.58), Vector3(0, -0.24, 0), Vector3.ZERO, armor_mat, true)
	_part(_leg_r, _box(Vector3(0.27, 0.14, 0.4)), Vector3(0, -0.48, -0.06), Vector3.ZERO, body_mat)
	_leg_l = Node3D.new()
	_leg_l.position = Vector3(-0.24, 0.72, 0)
	_body.add_child(_leg_l)
	_part(_leg_l, _capsule(0.15, 0.58), Vector3(0, -0.24, 0), Vector3.ZERO, armor_mat, true)
	_part(_leg_l, _box(Vector3(0.27, 0.14, 0.4)), Vector3(0, -0.48, -0.06), Vector3.ZERO, body_mat)


func _build_elite(body_mat: ShaderMaterial, armor_mat: ShaderMaterial, bright_mat: ShaderMaterial) -> void:
	_height = 2.5
	_is_caster = true
	# tall, ornate horned sentinel with hovering halo and paired ritual blades
	var robe := CylinderMesh.new()
	robe.top_radius = 0.22
	robe.bottom_radius = 0.52
	robe.height = 1.28
	robe.radial_segments = 14
	_part(_body, robe, Vector3(0, 0.64, 0), Vector3.ZERO, body_mat, true)
	_part(_body, _capsule(0.23, 0.62), Vector3(0, 1.36, 0), Vector3.ZERO, armor_mat, true)
	_part(_body, _box(Vector3(0.58, 0.12, 0.42)), Vector3(0, 1.58, 0), Vector3.ZERO, bright_mat)
	_head = Node3D.new()
	_head.position = Vector3(0, 1.94, 0)
	_body.add_child(_head)
	_part(_head, _sphere(0.215, 14), Vector3.ZERO, Vector3.ZERO, body_mat, true)
	_part(_head, _box(Vector3(0.3, 0.07, 0.05)), Vector3(0, 0.02, -0.185), Vector3.ZERO, _core_mat)
	# twin sweeping horns
	_part(_head, _cone(0.105, 0.62, 10), Vector3(0.23, 0.28, 0.02), Vector3(0.16, 0, -0.55), bright_mat)
	_part(_head, _cone(0.105, 0.62, 10), Vector3(-0.23, 0.28, 0.02), Vector3(0.16, 0, 0.55), bright_mat)
	_part(_head, _cone(0.05, 0.34, 8), Vector3(0.44, 0.42, 0.02), Vector3(0.1, 0, -0.9), bright_mat)
	_part(_head, _cone(0.05, 0.34, 8), Vector3(-0.44, 0.42, 0.02), Vector3(0.1, 0, 0.9), bright_mat)
	_halo = Node3D.new()
	_halo.position = Vector3(0, 2.42, 0.06)
	_halo.rotation = Vector3(PI * 0.5, 0, 0)
	_body.add_child(_halo)
	var halo_mesh := TorusMesh.new()
	halo_mesh.inner_radius = 0.34
	halo_mesh.outer_radius = 0.39
	halo_mesh.rings = 28
	halo_mesh.ring_segments = 8
	_part(_halo, halo_mesh, Vector3.ZERO, Vector3.ZERO, bright_mat)
	_arm_r = Node3D.new()
	_arm_r.position = Vector3(0.3, 1.46, 0)
	_body.add_child(_arm_r)
	_part(_arm_r, _capsule(0.075, 0.6), Vector3(0, -0.25, 0), Vector3(-0.3, 0, 0), body_mat, true)
	_part(_arm_r, _box(Vector3(0.075, 1.25, 0.035)), Vector3(0, -0.7, -0.2), Vector3(-0.95, 0, 0), bright_mat)
	_part(_arm_r, _box(Vector3(0.25, 0.05, 0.08)), Vector3(0, -0.58, -0.12), Vector3(-0.7, 0, 0), _core_mat)
	_arm_l = Node3D.new()
	_arm_l.position = Vector3(-0.3, 1.46, 0)
	_body.add_child(_arm_l)
	_part(_arm_l, _capsule(0.075, 0.6), Vector3(0, -0.25, 0), Vector3(-0.3, 0, 0), body_mat, true)
	_part(_arm_l, _box(Vector3(0.075, 1.25, 0.035)), Vector3(0, -0.7, -0.2), Vector3(-0.95, 0, 0), bright_mat)
	_part(_arm_l, _box(Vector3(0.25, 0.05, 0.08)), Vector3(0, -0.58, -0.12), Vector3(-0.7, 0, 0), _core_mat)


func _build_boss(body_mat: ShaderMaterial, armor_mat: ShaderMaterial, bright_mat: ShaderMaterial) -> void:
	_height = 3.8
	_is_caster = true
	# Baelor, Lord of the Abyss: horned crown, mantle, giant cleaver, ember core.
	_part(_body, _box(Vector3(1.12, 1.5, 0.72)), Vector3(0, 1.8, 0), Vector3.ZERO, armor_mat, true)
	_part(_body, _capsule(0.52, 1.5), Vector3(0, 2.0, 0), Vector3.ZERO, body_mat, true)
	# layered mantle / cape
	_part(_body, _box(Vector3(1.65, 1.5, 0.1)), Vector3(0, 1.85, 0.52), Vector3(-0.18, 0, 0), body_mat, true)
	_part(_body, _box(Vector3(1.42, 0.85, 0.1)), Vector3(0, 1.2, 0.66), Vector3(-0.3, 0, 0), armor_mat)
	# pauldrons with horn spikes
	_part(_body, _sphere(0.46, 14), Vector3(0.72, 2.42, 0), Vector3.ZERO, armor_mat, true)
	_part(_body, _sphere(0.46, 14), Vector3(-0.72, 2.42, 0), Vector3.ZERO, armor_mat, true)
	_part(_body, _cone(0.16, 0.9, 10), Vector3(0.94, 2.75, 0.04), Vector3(0.15, 0, -0.5), bright_mat, true)
	_part(_body, _cone(0.16, 0.9, 10), Vector3(-0.94, 2.75, 0.04), Vector3(0.15, 0, 0.5), bright_mat, true)
	# burning chest core
	_part(_body, _sphere(0.21, 14), Vector3(0, 2.05, -0.36), Vector3.ZERO, _core_mat, true)
	_part(_body, _sphere(0.31, 14), Vector3(0, 2.05, -0.25), Vector3(0.3, 0, 0), body_mat)
	_head = Node3D.new()
	_head.position = Vector3(0, 2.9, -0.06)
	_body.add_child(_head)
	_part(_head, _sphere(0.33, 16), Vector3.ZERO, Vector3.ZERO, body_mat, true)
	_part(_head, _box(Vector3(0.42, 0.09, 0.08)), Vector3(0, 0.01, -0.29), Vector3.ZERO, _core_mat)
	_part(_head, _box(Vector3(0.1, 0.045, 0.06)), Vector3(0.15, 0.02, -0.31), Vector3(0, 0, 0), bright_mat)
	_part(_head, _box(Vector3(0.1, 0.045, 0.06)), Vector3(-0.15, 0.02, -0.31), Vector3(0, 0, 0), bright_mat)
	# massive crown horns
	_part(_head, _cone(0.17, 1.05, 12), Vector3(0.35, 0.58, 0.04), Vector3(0.08, 0, -0.48), bright_mat, true)
	_part(_head, _cone(0.17, 1.05, 12), Vector3(-0.35, 0.58, 0.04), Vector3(0.08, 0, 0.48), bright_mat, true)
	_part(_head, _cone(0.085, 0.55, 10), Vector3(0.58, 0.82, 0.04), Vector3(0.04, 0, -0.95), bright_mat)
	_part(_head, _cone(0.085, 0.55, 10), Vector3(-0.58, 0.82, 0.04), Vector3(0.04, 0, 0.95), bright_mat)
	# arms
	_arm_r = Node3D.new()
	_arm_r.position = Vector3(0.78, 2.32, 0)
	_body.add_child(_arm_r)
	_part(_arm_r, _capsule(0.23, 1.15), Vector3(0, -0.52, 0), Vector3.ZERO, armor_mat, true)
	_part(_arm_r, _box(Vector3(0.5, 0.55, 0.54)), Vector3(0, -1.2, -0.02), Vector3.ZERO, armor_mat, true)
	# giant cleaver in right hand
	_part(_arm_r, _box(Vector3(0.13, 0.36, 0.13)), Vector3(0, -1.55, -0.04), Vector3.ZERO, body_mat)
	_part(_arm_r, _box(Vector3(0.2, 1.85, 0.09)), Vector3(0.06, -2.55, -0.04), Vector3(0, 0, 0.05), bright_mat, true)
	_part(_arm_r, _box(Vector3(0.36, 0.26, 0.11)), Vector3(0.1, -1.74, -0.04), Vector3.ZERO, _core_mat)
	_arm_l = Node3D.new()
	_arm_l.position = Vector3(-0.78, 2.32, 0)
	_body.add_child(_arm_l)
	_part(_arm_l, _capsule(0.23, 1.15), Vector3(0, -0.52, 0), Vector3.ZERO, armor_mat, true)
	_part(_arm_l, _box(Vector3(0.5, 0.55, 0.54)), Vector3(0, -1.2, -0.02), Vector3.ZERO, armor_mat, true)
	# legs
	_leg_r = Node3D.new()
	_leg_r.position = Vector3(0.35, 1.2, 0)
	_body.add_child(_leg_r)
	_part(_leg_r, _capsule(0.25, 0.95), Vector3(0, -0.4, 0), Vector3.ZERO, armor_mat, true)
	_part(_leg_r, _box(Vector3(0.44, 0.24, 0.66)), Vector3(0, -0.82, -0.12), Vector3.ZERO, body_mat)
	_leg_l = Node3D.new()
	_leg_l.position = Vector3(-0.35, 1.2, 0)
	_body.add_child(_leg_l)
	_part(_leg_l, _capsule(0.25, 0.95), Vector3(0, -0.4, 0), Vector3.ZERO, armor_mat, true)
	_part(_leg_l, _box(Vector3(0.44, 0.24, 0.66)), Vector3(0, -0.82, -0.12), Vector3.ZERO, body_mat)


# ─── Runtime animation API ──────────────────────────────────────────────────
func set_moving(amount: float, speed: float) -> void:
	_moving = clampf(amount, 0.0, 1.0)
	_stride += speed * 0.0  # stride advances by amount in _process


func play_windup(duration: float, caster: bool = false) -> void:
	_windup_t = 0.0001
	_windup_total = maxf(duration, 0.05)
	_striking = false
	_is_caster = caster or _is_caster
	_last_cast_anim = caster


var _last_cast_anim := false


func play_strike(caster: bool = false) -> void:
	_windup_t = 0.0
	_striking = true
	_strike_t = 0.0
	_last_cast_anim = caster or _last_cast_anim


func play_hit() -> void:
	_flash = 1.0


func play_death(sign: float = 1.0) -> void:
	if _dead:
		return
	_dead = true
	_death_t = 0.0
	_death_sign = sign
	_striking = false


func is_dead() -> bool:
	return _dead


func _process(delta: float) -> void:
	if _root == null:
		return
	_clock += delta
	_spawn_scale = minf(_spawn_scale + delta * 4.2, 1.0)
	_flash = maxf(_flash - delta * 7.5, 0.0)
	for m in _mats:
		m.set_shader_parameter("flash", clampf(_flash, 0.0, 1.0) * 0.78)
	if _dead and _death_t >= 0.0:
		_death_t += delta
		var k := clampf(_death_t / 0.52, 0.0, 1.0)
		var s := _spawn_scale
		_root.scale = Vector3(s, s, s)
		_root.rotation.z = _death_sign * pow(k, 2.0) * 1.38
		_root.position.y = -k * 0.42
		_body.position.y = -k * 0.12
		_arm_r.rotation.x = lerpf(_arm_r.rotation.x, 0.2, delta * 5.0)
		_arm_l.rotation.x = lerpf(_arm_l.rotation.x, -0.2, delta * 5.0)
		_eye_light.light_energy = lerpf(_eye_light.light_energy, 0.0, delta * 4.0)
		return
	# spawn pop
	# hover base for wraiths, slight breathing for everyone
	var hover := _hover * (1.0 + 0.3 * sin(_clock * 1.9 + 0.5)) + sin(_clock * 1.6) * 0.025
	_body.position.y = hover
	_root.scale = Vector3(_spawn_scale, _spawn_scale, _spawn_scale)
	_root.rotation.x = lerpf(_root.rotation.x, 0.0, 1.0 - exp(-18.0 * delta))
	_root.rotation.z = lerpf(_root.rotation.z, 0.0, 1.0 - exp(-18.0 * delta))
	if _is_caster and _halo != null:
		_halo.rotation.y += delta * 1.1
		_halo.position.y = 2.42 + sin(_clock * 2.0) * 0.09
	# stride / idle sway
	var step := sin(_stride)
	if _leg_r != null and _leg_l != null:
		_leg_r.rotation.x = lerpf(_leg_r.rotation.x, step * 0.55 * _moving, 1.0 - exp(-16.0 * delta))
		_leg_l.rotation.x = lerpf(_leg_l.rotation.x, -step * 0.55 * _moving, 1.0 - exp(-16.0 * delta))
	_stride += delta * (5.4 + 3.2 * _moving) * _moving
	_body.rotation.z = sin(_clock * 1.2) * 0.024 * (1.0 - _moving) + step * 0.035 * _moving
	_body.rotation.x = lerpf(_body.rotation.x, 0.05 * _moving + (0.14 if enemy_type == "melee" else 0.0), 1.0 - exp(-10.0 * delta))
	# attack arm animation
	var arm_r_target := 0.12 + sin(_clock * 1.8) * 0.06
	var arm_l_target := -0.1
	var arm_z_r := 0.18
	if enemy_type in ["heavy", "boss", "melee"]:
		arm_z_r = 0.28 if enemy_type != "boss" else 0.42
	if _windup_t > 0.0:
		_windup_t += delta
		var u := clampf(_windup_t / _windup_total, 0.0, 1.0)
		var e := u * u * (3.0 - 2.0 * u)
		if _last_cast_anim and enemy_type in ["ranged", "elite", "boss"]:
			arm_r_target = lerpf(arm_r_target, 1.9, e)
			arm_l_target = lerpf(arm_l_target, 1.2, e)
			arm_z_r = lerpf(arm_z_r, 0.8, e)
		else:
			arm_r_target = lerpf(arm_r_target, 2.75, e)
			arm_z_r = lerpf(arm_z_r, 0.5, e)
			arm_l_target = lerpf(arm_l_target, -0.35, e)
		_root.rotation.x = -0.07 * e
		_body.position.y = hover + 0.08 * e
	if _striking:
		_strike_t += delta
		var s := clampf(_strike_t / 0.2, 0.0, 1.0)
		var snap := 1.0 - exp(-32.0 * delta)
		arm_r_target = lerpf(2.75, 0.55, minf(s * 1.55, 1.0))
		arm_z_r = lerpf(0.5, 0.12, minf(s * 1.55, 1.0))
		arm_l_target = -0.25
		_root.position.z = -sin(minf(s * 1.2, PI)) * (0.55 if enemy_type != "boss" else 0.9)
		if s >= 1.0:
			_striking = false
			_root.position.z = 0.0
		body_lerp_snap = snap
	else:
		_root.position.z = lerpf(_root.position.z, 0.0, 1.0 - exp(-12.0 * delta))
	_arm_r.rotation.x = lerpf(_arm_r.rotation.x, arm_r_target, 1.0 - exp(-22.0 * delta))
	_arm_r.rotation.z = lerpf(_arm_r.rotation.z, arm_z_r, 1.0 - exp(-22.0 * delta))
	_arm_l.rotation.x = lerpf(_arm_l.rotation.x, arm_l_target, 1.0 - exp(-18.0 * delta))
	_arm_l.rotation.z = lerpf(_arm_l.rotation.z, -arm_z_r * 0.6, 1.0 - exp(-18.0 * delta))
	_eye_light.light_energy = 0.25 + 0.15 * sin(_clock * 3.1)


var body_lerp_snap := 0.0

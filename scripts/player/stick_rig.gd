class_name StickRig
extends Node3D
## Fully procedural ink-silhouette stick figure (no imported assets).
## Body parts are simple capsules/spheres on pivot nodes; every skill drives a
## pose with wind-up → strike → recovery interpolation. Squash & stretch and
## short holds come from the same pose data. A depth-test-disabled inverted-
## hull outline keeps the silhouette readable through any effect.

const RIM_ACCENT := {
	"sword": Color(0.55, 0.9, 1.0),
	"gun": Color(1.0, 0.72, 0.34),
	"fist": Color(1.0, 0.46, 0.27),
}
const BLADE_COLOR := Color(0.72, 0.93, 1.0)
const RIM_POWER := 2.25

var _body: Node3D
var _torso_pivot: Node3D
var _arm_r: Node3D
var _arm_l: Node3D
var _elbow_r: Node3D
var _elbow_l: Node3D
var _hand_r: Node3D
var _hand_l: Node3D
var _weapon_r: Node3D
var _weapon_l: Node3D
var _leg_r: Node3D
var _leg_l: Node3D
var _knee_r: Node3D
var _knee_l: Node3D
var _head: Node3D
var _head_crest: Node3D

var _ink_body: ShaderMaterial
var _ink_blade: ShaderMaterial
var _ink_weapon: ShaderMaterial
var _ink_glow: ShaderMaterial
var _xray_material: ShaderMaterial
var _outline_meshes: Array[MeshInstance3D] = []
var _all_body_materials: Array[ShaderMaterial] = []
var _materials_for_flash: Array[ShaderMaterial] = []

var _class_id := "sword"
var _base: Dictionary = {}
var _current: Dictionary = {}
var _defs: Dictionary = {}
var _action_skill: SkillData
var _anim := &""
var _action_elapsed := 0.0
var _action_cast := 0.0
var _action_active := 0.0
var _action_recovery := 0.0
var _action_total := 0.0
var _spin_rate := 0.0
var _from_pose: Dictionary = {}
var _mode := &"normal"
var _mode_time := 0.0
var _moving := 0.0
var _speed_ratio := 0.0
var _run_phase := 0.0
var _clock := 0.0
var _flash := 0.0
var _flash_decay := 12.0
var _dead_pose_started := false
var _setup_done := false


func _init() -> void:
	# The rig is built explicitly in setup() once the class is known.
	pass


func setup(class_id: String) -> void:
	if _setup_done:
		return
	_setup_done = true
	_class_id = class_id if RIM_ACCENT.has(class_id) else "sword"
	_build_materials()
	_build_skeleton()
	_base = _base_pose()
	_define_poses()
	_current = _base.duplicate()
	_apply_pose(_current)


# ─── Materials ──────────────────────────────────────────────────────────────
func _make_ink(body_color: Color, rim_color: Color, rim_power: float, rim_energy: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/ink_body.gdshader")
	m.set_shader_parameter("body_color", body_color)
	m.set_shader_parameter("rim_color", rim_color)
	m.set_shader_parameter("rim_power", rim_power)
	m.set_shader_parameter("rim_energy", rim_energy)
	m.set_shader_parameter("flash", 0.0)
	m.render_priority = 2
	return m


func _build_materials() -> void:
	var accent: Color = RIM_ACCENT[_class_id]
	_ink_body = _make_ink(Color(0.006, 0.008, 0.013), accent, 2.5, 1.22)
	_all_body_materials.append(_ink_body)
	_materials_for_flash.append(_ink_body)
	_xray_material = ShaderMaterial.new()
	_xray_material.shader = load("res://shaders/xray_outline.gdshader")
	_xray_material.set_shader_parameter("outline_color", accent)
	_xray_material.set_shader_parameter("grow", 0.027)
	_xray_material.render_priority = 10
	_xray_material.set_shader_parameter("intensity", 1.45)
	_xray_material.set_shader_parameter("opacity", 0.68)
	match _class_id:
		"sword":
			_ink_blade = _make_ink(Color(0.56, 0.77, 0.88), accent.lerp(Color.WHITE, 0.4), 1.9, 2.4)
			_ink_weapon = _make_ink(Color(0.055, 0.07, 0.095), accent, 2.0, 1.6)
			_ink_glow = _make_ink(Color(0.12, 0.26, 0.34), accent.lerp(Color.WHITE, 0.4), 1.7, 2.2)
		"gun":
			_ink_blade = _make_ink(Color(0.32, 0.19, 0.07), Color(1.0, 0.8, 0.48), 1.8, 2.1)
			_ink_weapon = _make_ink(Color(0.13, 0.085, 0.04), Color(1.0, 0.7, 0.32), 1.9, 1.9)
			_ink_glow = _make_ink(Color(0.26, 0.15, 0.05), accent.lerp(Color.WHITE, 0.4), 1.7, 2.3)
		"fist":
			_ink_blade = _make_ink(Color(0.32, 0.085, 0.035), accent, 1.9, 2.2)
			_ink_weapon = _make_ink(Color(0.24, 0.065, 0.03), Color(1.0, 0.76, 0.46), 1.8, 2.0)
			_ink_glow = _make_ink(Color(0.36, 0.11, 0.045), accent.lerp(Color.WHITE, 0.3), 1.65, 2.6)
	_materials_for_flash.append_array([_ink_blade, _ink_weapon, _ink_glow])


# ─── Geometry ───────────────────────────────────────────────────────────────
func _part(parent: Node3D, mesh: Mesh, pos: Vector3, rot: Vector3, mat: ShaderMaterial,
		outline: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	if outline:
		var o := MeshInstance3D.new()
		o.mesh = mesh
		o.material_override = _xray_material
		o.position = Vector3.ZERO
		# Outline is a sibling inside the same parent so it inherits exactly the
		# same pose transform; the body then draws over its centre.
		o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.add_child(o)
		_outline_meshes.append(o)
	return mi


func _capsule(radius: float, height: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = radius
	m.height = height
	m.radial_segments = 12
	m.rings = 4
	return m


func _sphere(radius: float, segments: int = 16) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = segments
	m.rings = segments / 2
	return m


func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


func _build_skeleton() -> void:
	_body = Node3D.new()
	_body.name = "InkBody"
	add_child(_body)
	# Torso + neck + head
	_torso_pivot = Node3D.new()
	_torso_pivot.name = "TorsoPivot"
	_torso_pivot.position = Vector3(0, 0.93, 0)
	_body.add_child(_torso_pivot)
	_part(_torso_pivot, _capsule(0.135, 0.67), Vector3(0, 0.22, 0), Vector3.ZERO, _ink_body, true)
	# Shoulder line (subtle silhouette bar) makes the shoulders read sharply.
	_part(_torso_pivot, _capsule(0.044, 0.53), Vector3(0, 0.49, 0), Vector3(0, 0, PI * 0.5), _ink_body, false)
	_part(_torso_pivot, _capsule(0.045, 0.17), Vector3(0, 0.64, -0.01), Vector3.ZERO, _ink_body, false)
	_head = Node3D.new()
	_head.name = "Head"
	_head.position = Vector3(0, 0.85, -0.015)
	_torso_pivot.add_child(_head)
	_part(_head, _sphere(0.195, 20), Vector3.ZERO, Vector3.ZERO, _ink_body, true)
	_head_crest = Node3D.new()
	_head.add_child(_head_crest)
	# Class-specific head silhouettes / accessories.
	match _class_id:
		"sword":
			# swept crest + long scarf tail
			_part(_head_crest, _box(Vector3(0.085, 0.25, 0.05)), Vector3(0.0, 0.21, 0.085), Vector3(0.42, 0, 0), _ink_glow, true)
			_part(_head_crest, _box(Vector3(0.055, 0.055, 0.5)), Vector3(0.13, -0.22, 0.22), Vector3(0.28, -0.42, 0.15), _ink_glow, false)
			_part(_head_crest, _box(Vector3(0.045, 0.045, 0.36)), Vector3(0.19, -0.27, 0.5), Vector3(0.22, -0.33, 0.1), _ink_glow, false)
		"gun":
			# wide-brim ranger hat + glowing visor
			var brim := CylinderMesh.new()
			brim.top_radius = 0.34
			brim.bottom_radius = 0.38
			brim.height = 0.035
			brim.radial_segments = 18
			_part(_head_crest, brim, Vector3(0, 0.16, -0.01), Vector3(0.08, 0, 0), _ink_glow, true)
			var crown := CylinderMesh.new()
			crown.top_radius = 0.17
			crown.bottom_radius = 0.23
			crown.height = 0.2
			crown.radial_segments = 16
			_part(_head_crest, crown, Vector3(0, 0.26, 0), Vector3.ZERO, _ink_body, false)
			_part(_head_crest, _box(Vector3(0.33, 0.055, 0.035)), Vector3(0, 0.03, -0.2), Vector3.ZERO, _ink_blade, true)
		"fist":
			# headband knot with flowing tails
			var band := TorusMesh.new()
			band.inner_radius = 0.2
			band.outer_radius = 0.245
			band.rings = 20
			band.ring_segments = 8
			_part(_head_crest, band, Vector3(0, 0.075, 0), Vector3(PI * 0.5, 0, 0), _ink_glow, false)
			_part(_head_crest, _box(Vector3(0.07, 0.05, 0.5)), Vector3(-0.1, 0.08, 0.3), Vector3(0.18, 0.3, 0.18), _ink_glow, true)
			_part(_head_crest, _box(Vector3(0.055, 0.045, 0.38)), Vector3(-0.16, 0.01, 0.56), Vector3(0.3, 0.42, 0.1), _ink_glow, false)
	# Arms
	_arm_r = Node3D.new()
	_arm_r.name = "ArmR"
	_arm_r.position = Vector3(0.225, 0.49, 0.0)
	_torso_pivot.add_child(_arm_r)
	_part(_arm_r, _capsule(0.06, 0.43), Vector3(0, -0.17, 0), Vector3.ZERO, _ink_body, true)
	_elbow_r = Node3D.new()
	_elbow_r.position = Vector3(0, -0.34, 0)
	_arm_r.add_child(_elbow_r)
	_part(_elbow_r, _capsule(0.053, 0.4), Vector3(0, -0.165, 0), Vector3.ZERO, _ink_body, true)
	_hand_r = Node3D.new()
	_hand_r.position = Vector3(0, -0.34, 0)
	_elbow_r.add_child(_hand_r)
	_arm_l = Node3D.new()
	_arm_l.name = "ArmL"
	_arm_l.position = Vector3(-0.225, 0.49, 0.0)
	_torso_pivot.add_child(_arm_l)
	_part(_arm_l, _capsule(0.06, 0.43), Vector3(0, -0.17, 0), Vector3.ZERO, _ink_body, true)
	_elbow_l = Node3D.new()
	_elbow_l.position = Vector3(0, -0.34, 0)
	_arm_l.add_child(_elbow_l)
	_part(_elbow_l, _capsule(0.053, 0.4), Vector3(0, -0.165, 0), Vector3.ZERO, _ink_body, true)
	_hand_l = Node3D.new()
	_hand_l.position = Vector3(0, -0.34, 0)
	_elbow_l.add_child(_hand_l)
	# Legs
	_leg_r = Node3D.new()
	_leg_r.name = "LegR"
	_leg_r.position = Vector3(0.12, 0.93, 0.0)
	_body.add_child(_leg_r)
	_part(_leg_r, _capsule(0.071, 0.52), Vector3(0, -0.225, 0), Vector3.ZERO, _ink_body, true)
	_knee_r = Node3D.new()
	_knee_r.position = Vector3(0, -0.44, 0)
	_leg_r.add_child(_knee_r)
	_part(_knee_r, _capsule(0.061, 0.5), Vector3(0, -0.22, 0), Vector3.ZERO, _ink_body, true)
	_part(_knee_r, _box(Vector3(0.125, 0.058, 0.25)), Vector3(0, -0.45, -0.065), Vector3.ZERO, _ink_body, false)
	_leg_l = Node3D.new()
	_leg_l.name = "LegL"
	_leg_l.position = Vector3(-0.12, 0.93, 0.0)
	_body.add_child(_leg_l)
	_part(_leg_l, _capsule(0.071, 0.52), Vector3(0, -0.225, 0), Vector3.ZERO, _ink_body, true)
	_knee_l = Node3D.new()
	_knee_l.position = Vector3(0, -0.44, 0)
	_leg_l.add_child(_knee_l)
	_part(_knee_l, _capsule(0.061, 0.5), Vector3(0, -0.22, 0), Vector3.ZERO, _ink_body, true)
	_part(_knee_l, _box(Vector3(0.125, 0.058, 0.25)), Vector3(0, -0.45, -0.065), Vector3.ZERO, _ink_body, false)
	# Weapons / gauntlets
	_weapon_r = Node3D.new()
	_weapon_r.name = "WeaponR"
	_hand_r.add_child(_weapon_r)
	_weapon_l = Node3D.new()
	_weapon_l.name = "WeaponL"
	_hand_l.add_child(_weapon_l)
	match _class_id:
		"sword":
			# Long pale-blue tempered greatsword.
			_part(_weapon_r, _box(Vector3(0.06, 1.38, 0.03)), Vector3(0, 0.78, 0), Vector3.ZERO, _ink_blade, true)
			_part(_weapon_r, _box(Vector3(0.265, 0.046, 0.068)), Vector3(0, 0.10, 0), Vector3.ZERO, _ink_glow, false)
			_part(_weapon_r, _box(Vector3(0.052, 0.26, 0.052)), Vector3(0, -0.075, 0), Vector3.ZERO, _ink_weapon, false)
			_part(_weapon_r, _sphere(0.055, 10), Vector3(0, -0.22, 0), Vector3.ZERO, _ink_glow, false)
			# glowing fuller line down the centre of the blade
			_part(_weapon_r, _box(Vector3(0.014, 1.06, 0.034)), Vector3(0, 0.84, 0.002), Vector3.ZERO, _ink_blade, false)
		"gun":
			for w in [_weapon_r, _weapon_l]:
				_part(w, _box(Vector3(0.085, 0.36, 0.085)), Vector3(0, -0.2, -0.025), Vector3.ZERO, _ink_weapon, false)
				_part(w, _box(Vector3(0.105, 0.125, 0.11)), Vector3(0, -0.02, -0.04), Vector3.ZERO, _ink_blade, false)
				_part(w, _box(Vector3(0.028, 0.075, 0.03)), Vector3(0, -0.02, -0.1), Vector3.ZERO, _ink_glow, false)
				var ring := CylinderMesh.new()
				ring.top_radius = 0.055
				ring.bottom_radius = 0.05
				ring.height = 0.05
				ring.radial_segments = 10
				_part(w, ring, Vector3(0, -0.39, -0.025), Vector3.ZERO, _ink_glow, false)
		"fist":
			for w in [_weapon_r, _weapon_l]:
				_part(w, _sphere(0.135, 14), Vector3(0, -0.045, 0), Vector3.ZERO, _ink_blade, true)
				var cuff := CylinderMesh.new()
				cuff.top_radius = 0.105
				cuff.bottom_radius = 0.12
				cuff.height = 0.125
				cuff.radial_segments = 12
				_part(w, cuff, Vector3(0, 0.105, 0), Vector3.ZERO, _ink_glow, false)
				_part(w, _box(Vector3(0.23, 0.05, 0.14)), Vector3(0, -0.085, 0), Vector3.ZERO, _ink_weapon, false)


# ─── Pose plumbing ──────────────────────────────────────────────────────────
func _base_pose() -> Dictionary:
	var p := {
		"bob": 0.0, "hi": 0.0, "lean": 0.0, "twist": 0.0, "body_roll": 0.0, "squash": 1.0,
		"ra_x": 0.0, "ra_z": 0.12, "re": 0.2, "la_x": 0.0, "la_z": -0.12, "le": 0.2,
		"rl_x": 0.0, "rl_z": -0.04, "rk": -0.06, "ll_x": 0.0, "ll_z": 0.04, "lk": -0.06,
		"wr_x": 0.0, "wr_y": 0.0, "wr_z": 0.0, "wl_x": 0.0, "wl_y": 0.0, "wl_z": 0.0,
		"head_x": 0.0, "head_y": 0.0, "head_z": 0.0,
	}
	match _class_id:
		"sword":
			p.merge({
				"bob": 0.012, "lean": 0.055, "twist": 0.24,
				"ra_x": 0.34, "ra_z": 0.2, "re": 0.62, "la_x": 0.1, "la_z": -0.24, "le": 0.48,
				"rl_x": 0.1, "rl_z": -0.08, "rk": -0.12, "ll_x": -0.13, "ll_z": 0.09, "lk": -0.16,
				"wr_x": -1.2, "wr_y": 0.0, "wr_z": 0.1, "head_y": -0.12,
			}, true)
		"gun":
			p.merge({
				"bob": 0.02, "lean": 0.075, "twist": 0.05,
				"ra_x": 0.86, "ra_z": 0.14, "re": 0.7, "la_x": 0.93, "la_z": -0.18, "le": 0.62,
				"rl_x": 0.13, "rl_z": -0.11, "rk": -0.16, "ll_x": -0.14, "ll_z": 0.12, "lk": -0.2,
				"wl_x": -0.06, "wl_z": 0.0, "wr_x": -0.04, "wr_z": 0.0,
			}, true)
		"fist":
			p.merge({
				"bob": 0.035, "lean": 0.13, "twist": -0.2,
				"ra_x": 0.68, "ra_z": 0.34, "re": 1.28, "la_x": 0.76, "la_z": -0.32, "le": 1.34,
				"rl_x": 0.12, "rl_z": -0.16, "rk": -0.24, "ll_x": -0.15, "ll_z": 0.19, "lk": -0.28,
			}, true)
	return p


func _p(overrides: Dictionary) -> Dictionary:
	var d := _base.duplicate()
	d.merge(overrides, true)
	return d


func _def(name: String, wind: Dictionary, strike: Dictionary, end: Dictionary = {}) -> void:
	_defs[name] = {"wind": _p(wind), "strike": _p(strike), "end": _p(end)}


func _lerp_pose(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out: Dictionary = {}
	for k in a.keys():
		out[k] = lerpf(float(a[k]), float(b.get(k, a[k])), t)
	return out


func _smooth(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)


func _define_poses() -> void:
	if _class_id == "sword":
		_def("slash_1",
			{"twist": 0.85, "ra_x": 1.7, "ra_z": 0.95, "re": 0.75, "wr_x": -1.8, "wr_z": 0.6, "la_x": -0.4, "la_z": -0.45, "le": 0.7, "lean": -0.04, "bob": 0.04, "squash": 0.96, "rl_x": 0.05, "rk": -0.2},
			{"twist": -0.95, "ra_x": 1.32, "ra_z": -0.62, "re": 0.06, "wr_x": -0.86, "wr_z": -0.65, "la_x": 0.95, "la_z": -0.55, "le": 0.4, "lean": 0.36, "bob": -0.045, "squash": 1.06, "ll_x": 0.34, "rl_x": -0.25, "rk": -0.22, "lk": -0.32, "body_roll": -0.05},
			{"twist": -0.15, "ra_x": 0.6, "ra_z": 0.1})
		_def("slash_2",
			{"twist": -0.8, "ra_x": 0.85, "ra_z": -0.82, "re": 0.45, "wr_x": -0.92, "wr_z": -0.7, "la_x": 0.5, "la_z": -0.4, "le": 0.75, "lean": 0.06, "bob": 0.025, "squash": 0.97, "rl_x": -0.12},
			{"twist": 0.9, "ra_x": 1.42, "ra_z": 0.78, "re": 0.06, "wr_x": -1.05, "wr_z": 0.66, "la_x": -0.45, "la_z": -0.5, "le": 0.55, "lean": 0.3, "bob": -0.03, "squash": 1.06, "rl_x": 0.34, "ll_x": -0.22, "lk": -0.3, "rk": -0.14, "body_roll": 0.05},
			{"twist": 0.3, "ra_x": 0.55})
		_def("slash_3",
			{"twist": 0.95, "ra_x": 1.35, "ra_z": 0.86, "re": 0.85, "wr_x": -1.92, "wr_z": 0.45, "la_x": -0.6, "la_z": -0.5, "le": 0.6, "lean": -0.08, "bob": 0.07, "squash": 0.95, "rl_x": -0.1, "ll_x": 0.15, "lk": -0.35},
			{"twist": -1.03, "ra_x": 1.1, "ra_z": 0.15, "re": 0.05, "wr_x": -0.98, "wr_z": -0.64, "la_x": 1.05, "la_z": -0.62, "le": 0.32, "lean": 0.34, "bob": -0.035, "squash": 1.14, "rl_x": 0.36, "ll_x": -0.36, "lk": -0.33, "rk": -0.12, "body_roll": -0.06},
			{"twist": -0.42, "ra_x": 0.6, "ra_z": 0.12, "re": 0.5, "wr_x": -1.1, "wr_z": 0.1})
		_def("uppercut_sword",
			{"lean": 0.4, "bob": -0.12, "squash": 0.86, "twist": 0.45, "ra_x": -0.35, "ra_z": 0.22, "re": 0.25, "wr_x": -0.55, "wr_z": 0.2, "la_x": -0.25, "la_z": -0.3, "le": 0.4, "rl_x": 0.4, "ll_x": -0.3, "rk": -0.7, "lk": -0.5},
			{"bob": 0.14, "squash": 1.22, "lean": -0.08, "twist": -0.25, "ra_x": 2.62, "ra_z": 0.1, "re": 0.08, "wr_x": -0.2, "wr_z": -0.12, "la_x": -0.55, "la_z": -0.42, "le": 0.45, "rl_x": -0.22, "ll_x": 0.22, "rk": -0.06, "lk": -0.08},
			{"bob": 0.0, "squash": 1.0, "ra_x": 0.5, "re": 0.6})
		_def("dash_slash",
			{"lean": 0.52, "bob": -0.09, "squash": 0.9, "twist": 0.35, "ra_x": -0.55, "ra_z": 0.25, "re": 0.2, "wr_x": -0.6, "wr_z": 0.2, "la_x": 0.5, "la_z": -0.45, "le": 0.6, "ll_x": 0.6, "rl_x": -0.5, "lk": -0.45, "rk": -0.2},
			{"lean": 0.68, "twist": -0.5, "ra_x": 1.45, "ra_z": -0.25, "re": 0.05, "wr_x": -1.42, "wr_z": -0.4, "la_x": -0.85, "la_z": -0.35, "le": 0.4, "bob": -0.03, "squash": 1.07, "ll_x": 0.8, "rl_x": -0.75, "lk": -0.35, "rk": -0.16},
			{"lean": 0.28, "ra_x": 0.5, "wr_x": -1.0})
		_def("whirlwind_sword",
			{"lean": 0.15, "bob": -0.06, "squash": 0.97, "twist": 0.15, "ra_x": 0.55, "ra_z": 0.95, "re": 0.16, "wr_x": -0.95, "wr_z": -0.3, "la_x": 0.45, "la_z": -0.95, "le": 0.18, "rl_x": 0.22, "rl_z": -0.25, "rk": -0.28, "ll_x": -0.25, "ll_z": 0.25, "lk": -0.3},
			{"lean": 0.18, "bob": 0.02, "squash": 1.02, "twist": 0.15, "ra_x": 0.7, "ra_z": 0.9, "re": 0.1, "wr_x": -1.05, "wr_z": -0.2, "la_x": -0.2, "la_z": -0.9, "le": 0.25, "rl_z": -0.18, "ll_z": 0.2},
			{"ra_z": 0.2, "twist": 0.2, "bob": 0.0})
		_def("ground_cleave",
			{"bob": 0.28, "squash": 1.17, "lean": -0.1, "twist": 0.1, "ra_x": 2.85, "ra_z": 0.05, "re": 0.15, "wr_x": -0.1, "wr_z": 0.05, "la_x": 0.55, "la_z": -0.5, "le": 0.5, "rl_x": 0.55, "ll_x": 0.38, "rk": -0.95, "lk": -0.8},
			{"bob": -0.16, "squash": 0.87, "lean": 0.5, "twist": -0.16, "ra_x": 0.8, "ra_z": 0.06, "re": 0.08, "wr_x": -0.82, "wr_z": -0.2, "la_x": 0.95, "la_z": -0.52, "le": 0.4, "rl_x": -0.32, "rl_z": -0.2, "ll_x": 0.45, "ll_z": 0.16, "rk": -0.35, "lk": -0.58},
			{"lean": 0.2, "bob": -0.02, "squash": 1.0, "ra_x": 0.55})
		_def("ultimate_swords",
			{"bob": 0.11, "hi": 0.3, "squash": 1.06, "lean": -0.12, "twist": 0.0, "ra_x": 2.65, "ra_z": 0.2, "re": 0.12, "wr_x": 0.15, "wr_z": 0.0, "la_x": 2.6, "la_z": -0.2, "le": 0.16, "rl_x": 0.1, "ll_x": -0.1, "rk": -0.12, "lk": -0.12},
			{"bob": 0.14, "hi": 0.55, "squash": 1.1, "lean": -0.16, "twist": 0.08, "ra_x": 2.82, "ra_z": 0.34, "re": 0.06, "wr_x": 0.25, "wr_z": 0.08, "la_x": 2.78, "la_z": -0.34, "le": 0.08},
			{"hi": 0.1, "bob": 0.02, "ra_x": 0.6, "re": 0.5, "wr_x": -1.0, "twist": 0.15})
	elif _class_id == "gun":
		_def("shoot_1",
			{"ra_x": 1.03, "re": 0.4, "ra_z": 0.12, "wr_x": -0.04, "twist": 0.08, "lean": 0.08, "la_x": 0.93, "le": 0.6, "squash": 0.98, "bob": 0.03},
			{"ra_x": 0.9, "re": 0.23, "wr_x": -0.14, "twist": 0.12, "lean": -0.045, "la_x": 0.95, "le": 0.62, "bob": 0.02, "squash": 1.03},
			{"ra_x": 0.86, "re": 0.7, "wr_x": -0.04, "twist": 0.05, "lean": 0.075})
		_def("shoot_2",
			{"ra_x": 0.78, "re": 0.8, "twist": 0.18, "la_x": 1.1, "la_z": -0.2, "le": 0.34, "wl_x": -0.1, "lean": 0.06, "squash": 0.98},
			{"ra_x": 0.9, "re": 0.72, "twist": -0.12, "la_x": 0.92, "le": 0.22, "wl_x": -0.18, "lean": -0.035, "squash": 1.035, "bob": 0.025},
			{"twist": 0.05, "ra_x": 0.86, "re": 0.7, "la_x": 0.93, "le": 0.62, "wl_x": -0.06})
		_def("shoot_3",
			{"ra_x": 1.06, "re": 0.36, "twist": -0.2, "la_x": 0.82, "le": 0.7, "lean": 0.06, "squash": 0.97, "bob": 0.045},
			{"ra_x": 0.92, "re": 0.22, "twist": 0.17, "la_x": 1.0, "le": 0.48, "lean": -0.085, "squash": 1.04, "bob": 0.02},
			{"twist": 0.05, "ra_x": 0.86, "re": 0.7, "la_x": 0.93, "le": 0.62})
		_def("aim_railgun",
			{"bob": -0.045, "lean": -0.15, "twist": -0.24, "squash": 0.95, "ra_x": 1.14, "ra_z": 0.02, "re": 0.35, "wr_x": -0.025, "la_x": 1.05, "la_z": -0.36, "le": 0.55, "rl_x": 0.3, "rl_z": -0.22, "rk": -0.35, "ll_x": -0.35, "ll_z": 0.22, "lk": -0.3},
			{"bob": -0.06, "lean": 0.28, "twist": 0.2, "squash": 1.05, "ra_x": 1.0, "re": 0.17, "wr_x": 0.06, "la_x": 0.95, "le": 0.5, "rl_x": 0.2, "ll_x": -0.2},
			{"bob": 0.02, "lean": 0.08, "twist": 0.05, "squash": 1.0, "ra_x": 0.86, "re": 0.7, "wr_x": -0.04, "la_x": 0.93, "le": 0.62})
		_def("slide",
			{"bob": -0.53, "lean": 0.74, "twist": -0.25, "squash": 0.92, "ra_x": 0.55, "ra_z": 0.6, "re": 0.35, "wr_x": -0.05, "la_x": 0.35, "la_z": -0.5, "le": 0.55, "rl_x": 1.05, "rl_z": -0.12, "rk": -0.1, "ll_x": 0.3, "ll_z": 0.26, "lk": -0.9},
			{"bob": -0.55, "lean": 0.8, "twist": 0.15, "squash": 0.94, "ra_x": 0.75, "ra_z": 0.42, "re": 0.2, "wr_x": -0.12, "la_x": 0.5, "la_z": -0.45, "le": 0.4, "rl_x": 1.1, "rk": -0.05, "ll_x": 0.25, "lk": -1.0},
			{"bob": -0.1, "lean": 0.32, "squash": 0.98, "rl_x": 0.4, "ll_x": -0.2, "lk": -0.35, "ra_x": 0.86, "re": 0.7})
		_def("throw_grenade",
			{"twist": -0.85, "ra_x": 2.02, "ra_z": 0.4, "re": 0.55, "wr_x": -0.6, "la_x": 1.1, "le": 0.5, "lean": -0.08, "bob": 0.045, "squash": 1.04, "rl_x": -0.15, "ll_x": 0.2, "lk": -0.28},
			{"twist": 0.82, "ra_x": 0.38, "ra_z": 0.16, "re": 0.1, "wr_x": -0.85, "la_x": 0.6, "le": 0.75, "lean": 0.31, "bob": -0.03, "squash": 0.97, "ll_x": 0.38, "rl_x": -0.24, "rk": -0.3, "lk": -0.12},
			{"twist": 0.05, "ra_x": 0.86, "re": 0.7, "lean": 0.075})
		_def("rocket_launcher",
			{"lean": 0.14, "twist": 0.3, "bob": -0.04, "squash": 0.97, "ra_x": 0.82, "ra_z": 0.2, "re": 0.35, "wr_x": 0.35, "wr_z": 0.1, "la_x": 1.26, "la_z": -0.28, "le": 0.82, "wl_x": -0.22, "rl_x": 0.25, "rl_z": -0.24, "rk": -0.35, "ll_x": -0.28, "ll_z": 0.22, "lk": -0.32},
			{"lean": -0.34, "twist": 0.2, "bob": -0.025, "squash": 0.94, "ra_x": 0.56, "re": 0.2, "wr_x": 0.56, "la_x": 1.1, "le": 0.7, "rl_x": 0.12, "ll_x": -0.16, "rk": -0.45, "lk": -0.46},
			{"lean": 0.09, "twist": 0.05, "ra_x": 0.86, "re": 0.7, "wr_x": -0.04, "la_x": 0.93, "le": 0.62, "squash": 1.0})
		_def("ultimate_barrage",
			{"bob": 0.08, "lean": -0.14, "twist": -0.25, "squash": 1.06, "ra_x": 2.62, "ra_z": 0.1, "re": 0.2, "wr_x": 0.2, "la_x": 0.8, "la_z": -0.42, "le": 0.72, "rl_x": 0.1, "ll_x": -0.1},
			{"bob": -0.035, "lean": 0.12, "twist": 0.5, "squash": 1.02, "ra_x": 1.05, "ra_z": 0.1, "re": 0.35, "wr_x": -0.05, "la_x": 0.86, "la_z": -0.24, "le": 0.54, "rl_x": 0.3, "rl_z": -0.2, "rk": -0.32, "ll_x": -0.28, "ll_z": 0.2, "lk": -0.32},
			{"twist": 0.05, "lean": 0.075, "bob": 0.02, "squash": 1.0, "ra_x": 0.86, "re": 0.7, "wr_x": -0.04, "la_x": 0.93, "le": 0.62})
	else:
		_def("jab_1",
			{"twist": 0.28, "ra_x": 0.8, "re": 1.35, "ra_z": 0.28, "la_x": 0.86, "le": 1.35, "lean": 0.1, "squash": 0.98, "bob": 0.05},
			{"twist": -0.36, "ra_x": 1.52, "re": 0.06, "ra_z": 0.14, "la_x": 0.75, "le": 1.3, "lean": 0.23, "bob": 0.01, "squash": 1.04, "ll_x": 0.26, "rl_x": -0.14, "lk": -0.28, "rk": -0.2},
			{"twist": -0.12, "ra_x": 0.7, "re": 1.2})
		_def("jab_2",
			{"twist": -0.4, "la_x": 0.9, "le": 1.25, "la_z": -0.3, "ra_x": 1.0, "re": 1.1, "lean": 0.1, "squash": 0.98, "bob": 0.045},
			{"twist": 0.46, "la_x": 1.56, "le": 0.05, "la_z": -0.14, "ra_x": 0.8, "re": 1.25, "lean": 0.24, "bob": 0.01, "squash": 1.04, "rl_x": 0.27, "ll_x": -0.15, "rk": -0.28, "lk": -0.2},
			{"twist": 0.1, "la_x": 0.75, "le": 1.3})
		_def("jab_3",
			{"twist": 0.66, "ra_x": 0.54, "ra_z": 0.32, "re": 1.72, "la_x": 0.85, "le": 1.3, "lean": 0.04, "bob": -0.08, "squash": 0.94, "rl_x": 0.25, "ll_x": -0.2, "lk": -0.3},
			{"twist": -0.52, "ra_x": 1.65, "ra_z": 0.16, "re": 0.05, "la_x": 0.7, "le": 1.0, "lean": 0.3, "bob": -0.02, "squash": 1.09, "ll_x": 0.36, "rl_x": -0.36, "lk": -0.26, "rk": -0.26},
			{"twist": -0.1, "ra_x": 0.68, "re": 1.28})
		_def("uppercut_punch",
			{"bob": -0.21, "squash": 0.8, "lean": 0.38, "twist": 0.46, "ra_x": -0.45, "ra_z": 0.38, "re": 1.5, "la_x": 1.2, "la_z": -0.3, "le": 1.5, "rl_x": 0.3, "ll_x": 0.3, "rl_z": -0.25, "ll_z": 0.25, "rk": -0.78, "lk": -0.78},
			{"bob": 0.25, "squash": 1.22, "lean": -0.17, "twist": -0.5, "ra_x": 2.92, "ra_z": 0.1, "re": 0.05, "la_x": -0.4, "la_z": -0.46, "le": 0.5, "rl_x": -0.16, "ll_x": 0.16, "rl_z": -0.16, "ll_z": 0.16, "rk": -0.06, "lk": -0.06},
			{"bob": 0.03, "squash": 1.0, "ra_x": 0.7, "re": 1.2, "twist": -0.15})
		_def("comet_dash",
			{"lean": 0.56, "twist": 0.78, "bob": -0.13, "squash": 0.94, "ra_x": -0.35, "re": 1.75, "ra_z": 0.55, "la_x": 0.9, "le": 1.1, "ll_x": 0.65, "rl_x": -0.6, "lk": -0.32, "rk": -0.12},
			{"lean": 0.7, "twist": -0.95, "bob": -0.03, "squash": 1.05, "ra_x": 1.44, "ra_z": 0.14, "re": 0.04, "la_x": -0.65, "le": 0.6, "ll_x": 0.8, "rl_x": -0.75, "lk": -0.38, "rk": -0.14},
			{"lean": 0.24, "twist": 0.0, "ra_x": 0.72, "re": 1.2})
		_def("spin_kick",
			{"lean": 0.2, "bob": -0.1, "squash": 0.94, "twist": 0.1, "ra_x": 0.9, "ra_z": 0.92, "re": 0.3, "la_x": 0.5, "la_z": -0.92, "le": 0.3, "ll_x": 1.12, "lk": -0.25, "ll_z": 0.1, "rl_x": -0.14, "rk": -0.18, "rl_z": -0.2},
			{"lean": 0.25, "bob": 0.02, "squash": 1.02, "ra_x": 0.7, "ra_z": 1.02, "re": 0.15, "la_x": 0.4, "la_z": -1.02, "le": 0.2, "ll_x": 1.35, "lk": -0.08, "rl_x": 0.05, "rk": -0.5},
			{"ra_z": 0.34, "la_z": -0.32, "ll_x": 0.0, "rl_x": 0.0, "lean": 0.13})
		_def("ground_slam_punch",
			{"bob": 0.27, "squash": 1.13, "lean": -0.07, "twist": 0.0, "ra_x": 2.88, "ra_z": 0.32, "re": 0.3, "la_x": 2.84, "la_z": -0.32, "le": 0.25, "rl_x": 0.12, "ll_x": 0.12, "rl_z": -0.22, "ll_z": 0.22, "rk": -0.12, "lk": -0.12},
			{"bob": -0.27, "squash": 0.82, "lean": 0.42, "twist": 0.0, "ra_x": 0.94, "ra_z": 0.28, "re": 0.35, "la_x": 0.94, "la_z": -0.28, "le": 0.35, "rl_z": -0.32, "ll_z": 0.32, "rl_x": 0.2, "ll_x": -0.15, "rk": -0.95, "lk": -0.95},
			{"bob": 0.025, "squash": 1.0, "ra_x": 0.68, "re": 1.28, "lean": 0.13})
		_defs["meteor_leap"] = {"wind": _p({}), "strike": _p({}), "end": _p({})}


# ─── Player-facing controls ────────────────────────────────────────────────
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
	_spin_rate = 0.0
	if _anim == &"whirlwind_sword" or _anim == &"spin_kick":
		_spin_rate = 21.0 if _anim == &"whirlwind_sword" else 25.0
	elif _anim == &"slash_3":
		_spin_rate = 4.5
	elif _anim == &"ultimate_swords":
		_spin_rate = 0.55
	_from_pose = _current.duplicate()


func end_action() -> void:
	_action_skill = null
	_anim = &""
	_spin_rate = 0.0
	_mode = &"normal"


func set_mode(mode: StringName) -> void:
	if _mode != mode:
		_mode = mode
		_mode_time = 0.0


func set_locomotion(moving_amount: float, speed_ratio: float) -> void:
	_moving = clampf(moving_amount, 0.0, 1.0)
	_speed_ratio = clampf(speed_ratio, 0.0, 1.5)


func flash_hit(amount: float = 1.0) -> void:
	_flash = maxf(_flash, amount)


func _process(delta: float) -> void:
	if not _setup_done:
		return
	_clock += delta
	_mode_time += delta
	if _action_skill != null:
		_action_elapsed += delta
	var target: Dictionary
	if _mode == &"dead":
		target = _dead_target()
	elif _mode == &"hitstun":
		target = _p({"lean": -0.3 + sin(_clock * 31.0) * 0.08, "twist": 0.25, "bob": 0.05,
			"ra_x": 0.2, "ra_z": 0.55, "re": 0.5, "la_x": -0.2, "la_z": -0.45, "le": 0.4,
			"rl_x": 0.28, "rl_z": -0.26, "rk": -0.42, "ll_x": -0.2, "ll_z": 0.25, "lk": -0.4,
			"squash": 0.94, "body_roll": 0.1})
	elif _mode == &"dodge":
		var d := _p({"lean": 0.78, "bob": -0.12, "squash": 0.9, "twist": 0.0,
			"ra_x": -0.4, "ra_z": 0.55, "re": 0.35, "la_x": -0.35, "la_z": -0.55, "le": 0.45,
			"rl_x": 0.7, "rl_z": -0.16, "rk": -0.3, "ll_x": -0.65, "ll_z": 0.16, "lk": -0.4})
		if _class_id == "sword":
			d.merge({"wr_x": -0.75, "wr_z": 0.2}, true)
		d["hi"] = 0.04
		target = d
	elif _action_skill != null:
		target = _action_target()
	else:
		target = _locomotion_target(delta)
	var blend := 1.0 - exp(-32.0 * delta) if (_action_skill != null or _mode != &"normal") else 1.0 - exp(-14.0 * delta)
	_current = _lerp_pose(_current, target, blend)
	var spin := 0.0
	if _action_skill != null and _spin_rate > 0.0:
		var ramp := clampf(_action_elapsed / maxf(_action_cast, 0.01), 0.0, 1.0)
		var fading := 1.0
		if _action_elapsed > _action_cast + _action_active:
			fading = 1.0 - smoothstep(_action_cast + _action_active, _action_total, _action_elapsed)
		spin = _action_elapsed * _spin_rate * fading * ramp
	_apply_pose(_current, spin)
	# hit flash decays fast, shared across all materials on this rig
	if _flash > 0.01:
		_flash = maxf(_flash - delta * _flash_decay * 6.0, 0.0)
		for m in _materials_for_flash:
			m.set_shader_parameter("flash", clampf(_flash, 0.0, 1.0))


func _locomotion_target(delta: float) -> Dictionary:
	var target := _base.duplicate()
	if _moving > 0.02:
		_run_phase += delta * (8.6 + 4.8 * _speed_ratio) * (0.45 + 0.55 * _moving)
		var amp := 0.8 * _moving
		var s := sin(_run_phase)
		var c := cos(_run_phase)
		target["bob"] = _base["bob"] + absf(c) * 0.07 * _moving - 0.035 * _moving
		target["lean"] = float(_base["lean"]) + 0.2 * _moving
		target["rl_x"] = float(_base["rl_x"]) + s * amp
		target["ll_x"] = float(_base["ll_x"]) - s * amp
		target["rk"] = float(_base["rk"]) - maxf(0.0, -s) * 0.8 * _moving - 0.12 * _moving
		target["lk"] = float(_base["lk"]) - maxf(0.0, s) * 0.8 * _moving - 0.12 * _moving
		target["ra_x"] = float(_base["ra_x"]) - s * amp * 0.58
		target["la_x"] = float(_base["la_x"]) + s * amp * 0.58
		target["twist"] = float(_base["twist"]) + s * 0.12 * _moving
		if _class_id == "sword":
			target["wr_x"] = float(_base["wr_x"]) + 0.08 * s
		elif _class_id == "gun":
			target["ra_x"] = float(_base["ra_x"]) - 0.1 * _moving
	else:
		_run_phase = lerpf(_run_phase, 0.0, 0.08)
	# Idle breathing / weight shift (only fully when standing).
	var idle_weight := 1.0 - _moving * 0.7
	match _class_id:
		"sword":
			target["bob"] = float(target["bob"]) + sin(_clock * 2.1) * 0.014 * idle_weight
			target["ra_z"] = float(target["ra_z"]) + sin(_clock * 2.1) * 0.025 * idle_weight
			target["wr_x"] = float(target["wr_x"]) + sin(_clock * 2.1 + 0.4) * 0.035 * idle_weight
			target["twist"] = float(target["twist"]) + sin(_clock * 0.85) * 0.03
		"gun":
			target["bob"] = float(target["bob"]) + sin(_clock * 2.5) * 0.012 * idle_weight
			target["ra_x"] = float(target["ra_x"]) + sin(_clock * 2.5 + 0.3) * 0.03 * idle_weight
			target["la_x"] = float(target["la_x"]) + sin(_clock * 2.5 + 0.8) * 0.03 * idle_weight
			target["twist"] = float(target["twist"]) + sin(_clock * 1.1) * 0.03
		"fist":
			target["bob"] = float(target["bob"]) + sin(_clock * 3.3) * 0.026 * idle_weight
			target["ra_x"] = float(target["ra_x"]) + sin(_clock * 3.3 + 0.5) * 0.05 * idle_weight
			target["la_x"] = float(target["la_x"]) + sin(_clock * 3.3 + 1.1) * 0.05 * idle_weight
			target["ra_z"] = float(target["ra_z"]) + sin(_clock * 1.5) * 0.045 * idle_weight
			target["la_z"] = float(target["la_z"]) - sin(_clock * 1.5) * 0.045 * idle_weight
	return target


func _dead_target() -> Dictionary:
	var collapse := _smooth(clampf((_mode_time - 0.12) / 0.5, 0.0, 1.0))
	var start := _p({"lean": -0.3, "ra_z": 0.5, "la_z": -0.5, "bob": 0.03, "squash": 0.95})
	var fallen := _p({"body_roll": 1.32, "bob": -0.38, "hi": 0.0, "squash": 1.0, "lean": 0.18,
		"twist": 0.45, "ra_x": 0.5, "ra_z": 0.8, "re": 0.1, "la_x": -0.3, "la_z": -0.65, "le": 0.15,
		"rl_x": 0.3, "rl_z": -0.25, "rk": -0.35, "ll_x": -0.2, "ll_z": 0.3, "lk": -0.2,
		"wr_x": -1.0, "wr_z": 0.4})
	return _lerp_pose(start, fallen, collapse)


func _action_target() -> Dictionary:
	var t := _action_elapsed
	if _anim == &"meteor_leap":
		return _meteor_pose(t)
	var def: Dictionary = _defs.get(_anim, {})
	if def.is_empty():
		return _base
	var w: Dictionary = def["wind"]
	var s: Dictionary = def["strike"]
	var e: Dictionary = def["end"]
	var pose: Dictionary
	if t < _action_cast:
		var u := _smooth(clampf(t / maxf(_action_cast, 0.001), 0.0, 1.0))
		pose = _lerp_pose(_from_pose, w, u)
	elif t < _action_cast + _action_active:
		var strike_at := _action_cast + maxf(_action_active * 0.42, 0.01)
		if t < strike_at:
			var u := _smooth(clampf((t - _action_cast) / maxf(strike_at - _action_cast, 0.001), 0.0, 1.0))
			pose = _lerp_pose(w, s, u)
		else:
			var u2 := clampf((t - strike_at) / maxf(_action_cast + _action_active - strike_at, 0.001), 0.0, 1.0)
			pose = _lerp_pose(s, e, u2 * 0.35)
	else:
		var u3 := _smooth(clampf((t - _action_cast - _action_active) / maxf(_action_recovery, 0.001), 0.0, 1.0))
		# Blend from the held post-strike pose toward the idle base.
		pose = _lerp_pose(_lerp_pose(s, e, 0.35), _base, u3)
	# Micro shake during charge-up for weight: amplitude grows with time.
	if _action_cast >= 0.25 and t < _action_cast:
		var charge := clampf(t / _action_cast, 0.0, 1.0)
		pose["body_roll"] = float(pose.get("body_roll", 0.0)) + sin(_clock * 53.0) * 0.008 * charge
		pose["bob"] = float(pose["bob"]) - 0.012 * charge
	return pose


func _meteor_pose(t: float) -> Dictionary:
	var crouch := _p({"bob": -0.22, "squash": 0.84, "lean": 0.28, "ra_x": 0.5, "re": 1.5, "ra_z": 0.4,
		"la_x": 0.5, "la_z": -0.4, "le": 1.5, "rl_x": 0.28, "ll_x": 0.28, "rl_z": -0.25, "ll_z": 0.25, "rk": -0.8, "lk": -0.8})
	var fly := _p({"bob": 0.05, "hi": 4.7, "squash": 1.16, "lean": -0.22, "twist": 0.0,
		"ra_x": 2.45, "ra_z": 0.75, "re": 1.05, "la_x": 2.45, "la_z": -0.75, "le": 1.05,
		"rl_x": 0.55, "rl_z": -0.25, "rk": -1.1, "ll_x": 0.2, "ll_z": 0.22, "lk": -0.85})
	var slam := _p({"bob": -0.28, "squash": 0.78, "lean": 0.38, "ra_x": 0.95, "ra_z": 0.55, "re": 0.25,
		"la_x": 0.95, "la_z": -0.55, "le": 0.25, "rl_x": 0.22, "ll_x": -0.18, "rl_z": -0.36, "ll_z": 0.36, "rk": -0.95, "lk": -0.95})
	if t < 0.26:
		return _lerp_pose(_from_pose, crouch, _smooth(t / 0.26))
	if t < 0.78:
		var u := _smooth(clampf((t - 0.26) / 0.48, 0.0, 1.0))
		return _lerp_pose(crouch, fly, u)
	if t < 0.91:
		var u2 := pow(clampf((t - 0.78) / 0.13, 0.0, 1.0), 2.0)
		return _lerp_pose(fly, slam, u2)
	if t < _action_total:
		return _lerp_pose(slam, _base, _smooth(clampf((t - 0.91) / maxf(_action_total - 0.91, 0.01), 0.0, 1.0)))
	return _base


func _apply_pose(pose: Dictionary, spin_extra: float = 0.0) -> void:
	if _body == null:
		return
	_body.position = Vector3(0.0, float(pose.get("hi", 0.0)) + float(pose.get("bob", 0.0)), 0.0)
	_body.rotation = Vector3(-float(pose.get("lean", 0.0)), float(pose.get("twist", 0.0)) + spin_extra, float(pose.get("body_roll", 0.0)))
	# Anchor the bottom of the feet at y=0 in rest pose. Squash around feet:
	# slight negative y offset prevents feet from sinking during squash.
	var s := clampf(float(pose.get("squash", 1.0)), 0.55, 1.55)
	_body.scale = Vector3(1.0 / sqrt(s), s, 1.0 / sqrt(s))
	_arm_r.rotation = Vector3(float(pose["ra_x"]), 0.0, float(pose["ra_z"]))
	_arm_l.rotation = Vector3(float(pose["la_x"]), 0.0, float(pose["la_z"]))
	_elbow_r.rotation = Vector3(float(pose["re"]), 0.0, 0.0)
	_elbow_l.rotation = Vector3(float(pose["le"]), 0.0, 0.0)
	_weapon_r.rotation = Vector3(float(pose["wr_x"]), float(pose["wr_y"]), float(pose["wr_z"]))
	_weapon_l.rotation = Vector3(float(pose["wl_x"]), float(pose["wl_y"]), float(pose["wl_z"]))
	_leg_r.rotation = Vector3(float(pose["rl_x"]), 0.0, float(pose["rl_z"]))
	_leg_l.rotation = Vector3(float(pose["ll_x"]), 0.0, float(pose["ll_z"]))
	_knee_r.rotation = Vector3(float(pose["rk"]), 0.0, 0.0)
	_knee_l.rotation = Vector3(float(pose["lk"]), 0.0, 0.0)
	_head.rotation = Vector3(float(pose.get("head_x", 0.0)), float(pose.get("head_y", 0.0)), float(pose.get("head_z", 0.0)))


func get_effect_material_count() -> int:
	return _materials_for_flash.size()

class_name FishRig
extends Node3D
## DeepSeek 大肥鱼 — fully procedural 3D mascot for the player character.
## One chubby blue whale-fish, three distinct outfits (sword captain / gunner
## aviator / molten boxer). The API mirrors the old StickRig so Player, Main and
## the VFX systems can drive it without knowing about meshes.
##
## Fish head points toward -Z (same convention as the old rig); visual_root
## rotation handles facing. Every part is generated from primitives + the
## fish_body/ink_body/xray shaders — no external assets.

const ACCENT := {
	"sword": Color(0.47, 0.86, 1.0),
	"gun": Color(1.0, 0.69, 0.28),
	"fist": Color(1.0, 0.42, 0.22),
}
const BODY_BLUE := Color(0.20, 0.34, 0.88)
const BODY_DARK := Color(0.10, 0.17, 0.46)
const BELLY := Color(0.86, 0.91, 1.0)
const INK := Color(0.014, 0.022, 0.055)
const GOLD := Color(1.0, 0.78, 0.34)
const PINK := Color(1.0, 0.55, 0.68)

var _class_id := "sword"
var _setup_done := false

var _body: Node3D
var _tail_pivot: Node3D
var _fin_l: Node3D
var _fin_r: Node3D
var _hat: Node3D
var _weapon_pivot: Node3D
var _cape_pivot: Node3D
var _scarf_pivot: Node3D
var _bandana_pivot: Node3D
var _glove_l: Node3D
var _glove_r: Node3D
var _gun_l: Node3D
var _gun_r: Node3D
var _bubbles: Array[MeshInstance3D] = []
var _bubble_defs: Array[Dictionary] = []

var _fin_l_base := Vector3(0.0, -0.28, -0.16)
var _fin_r_base := Vector3(0.0, 0.28, 0.16)
var _weapon_base_rot := Vector3.ZERO
var _weapon_base_pos := Vector3.ZERO
var _cape_base_rot := Vector3.ZERO
var _scarf_base_pos := Vector3.ZERO
var _bandana_base_rot := Vector3.ZERO
var _glove_l_base := Vector3.ZERO
var _glove_r_base := Vector3.ZERO
var _gun_l_base := Vector3.ZERO
var _gun_r_base := Vector3.ZERO

var _materials_for_flash: Array[ShaderMaterial] = []
var _outline_material: ShaderMaterial
var _mat_body: ShaderMaterial
var _mat_body_dark: ShaderMaterial
var _mat_belly: ShaderMaterial
var _mat_accent: ShaderMaterial
var _mat_accent_soft: ShaderMaterial
var _mat_accent_dark: ShaderMaterial
var _mat_ink: ShaderMaterial
var _mat_white: ShaderMaterial
var _mat_eye_glow: ShaderMaterial
var _mat_gold: ShaderMaterial
var _mat_pink: ShaderMaterial
var _mat_leather: ShaderMaterial
var _mat_ice: ShaderMaterial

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


func setup(class_id: String) -> void:
	if _setup_done:
		return
	_setup_done = true
	_class_id = class_id if ACCENT.has(class_id) else "sword"
	_build_materials()
	_build_fish()
	_apply_frame(0.0)


# ─── Materials ──────────────────────────────────────────────────────────────
func _make_mat(body: Color, rim: Color, energy: float = 0.62, top_light: float = 0.22,
		stripe: float = 0.0, glow: float = 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/fish_body.gdshader")
	m.set_shader_parameter("body_color", body)
	m.set_shader_parameter("rim_color", rim)
	m.set_shader_parameter("rim_energy", energy)
	m.set_shader_parameter("rim_power", 2.2)
	m.set_shader_parameter("top_light", top_light)
	m.set_shader_parameter("stripe_amount", stripe)
	m.set_shader_parameter("glow", glow)
	m.set_shader_parameter("flash", 0.0)
	_materials_for_flash.append(m)
	return m


func _build_materials() -> void:
	var accent: Color = ACCENT[_class_id]
	_outline_material = ShaderMaterial.new()
	_outline_material.shader = load("res://shaders/xray_outline.gdshader")
	_outline_material.set_shader_parameter("outline_color", accent.lerp(Color.WHITE, 0.22))
	_outline_material.set_shader_parameter("grow", 0.026)
	_outline_material.set_shader_parameter("intensity", 1.0)
	_outline_material.set_shader_parameter("opacity", 0.55)
	_outline_material.render_priority = 10

	_mat_body = _make_mat(BODY_BLUE, accent.lerp(Color.WHITE, 0.5), 0.58, 0.24, 0.0, 0.03)
	_mat_body_dark = _make_mat(BODY_DARK, accent, 0.92, 0.20, 0.0, 0.02)
	_mat_belly = _make_mat(BELLY, Color(0.72, 0.86, 1.0), 0.26, 0.16, 0.0, 0.03)
	_mat_accent = _make_mat(accent.lerp(BODY_BLUE, 0.22), accent.lerp(Color.WHITE, 0.55), 0.85, 0.30, 0.0, 0.06)
	_mat_accent_soft = _make_mat(accent.lerp(Color.WHITE, 0.35), Color.WHITE, 0.6, 0.34, 0.0, 0.07)
	_mat_accent_dark = _make_mat(accent.darkened(0.38), accent, 0.8, 0.20, 0.0, 0.02)
	_mat_ink = _make_mat(INK, accent.lerp(Color.WHITE, 0.25), 1.2, 0.12, 0.0, 0.0)
	_mat_white = _make_mat(Color(0.96, 0.98, 1.0), Color(0.8, 0.92, 1.0), 0.22, 0.16, 0.0, 0.05)
	_mat_eye_glow = _make_mat(Color(0.58, 0.9, 1.0), Color.WHITE, 0.45, 0.2, 0.0, 0.35)
	_mat_gold = _make_mat(GOLD, Color(1.0, 0.96, 0.72), 0.55, 0.32, 0.0, 0.07)
	_mat_pink = _make_mat(PINK, Color(1.0, 0.8, 0.85), 0.3, 0.26, 0.0, 0.03)
	_mat_leather = _make_mat(Color(0.34, 0.20, 0.08), GOLD, 0.65, 0.26, 0.0, 0.0)
	_mat_ice = _make_mat(accent.lerp(Color.WHITE, 0.32), Color(0.92, 0.98, 1.0), 0.9, 0.3, 0.0, 0.16)


# ─── Primitive helpers ──────────────────────────────────────────────────────
func _sphere(radius: float, radial: int = 20, rings: int = 10) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = radial
	m.rings = rings
	return m


func _cyl(top: float, bottom: float, height: float, segs: int = 18) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = height
	m.radial_segments = segs
	return m


func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


func _torus(inner: float, outer: float, rings: int = 20, segs: int = 8) -> TorusMesh:
	var m := TorusMesh.new()
	m.inner_radius = inner
	m.outer_radius = outer
	m.rings = rings
	m.ring_segments = segs
	return m


func _prism(size: Vector3) -> PrismMesh:
	var m := PrismMesh.new()
	m.size = size
	return m


func _part(parent: Node3D, mesh: Mesh, pos: Vector3, rot: Vector3, scl: Vector3,
		mat: Material, outline: bool = false, cast_shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	if outline:
		var o := MeshInstance3D.new()
		o.mesh = mesh
		o.material_override = _outline_material
		o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.add_child(o)
	return mi


# ─── Fish body ──────────────────────────────────────────────────────────────
func _build_fish() -> void:
	_body = Node3D.new()
	_body.name = "FatFish"
	add_child(_body)

	# Main oval body (chubby whale/fish silhouette; ~2.0m long, ~1.25m tall).
	_part(_body, _sphere(0.66, 32, 16), Vector3(0.0, 1.02, 0.0), Vector3.ZERO,
		Vector3(0.94, 0.88, 1.50), _mat_body, true)
	# Cream belly patch pushing forward/low so it reads in the menu and top-down view.
	_part(_body, _sphere(0.58, 28, 14), Vector3(0.0, 0.80, -0.36), Vector3.ZERO,
		Vector3(0.88, 0.66, 1.25), _mat_belly)
	# Soft muzzle patch.
	_part(_body, _sphere(0.40, 24, 12), Vector3(0.0, 1.00, -0.93), Vector3.ZERO,
		Vector3(0.88, 0.58, 0.28), _mat_belly)

	# Belly stripes: 3 light arcs on the front-lower body.
	for i in 3:
		_part(_body, _torus(0.16 + i * 0.055, 0.19 + i * 0.055, 18, 5),
			Vector3(-0.30 + i * 0.035, 0.72 + i * 0.08, -0.82 + i * 0.045), Vector3(PI * 0.5, 0.0, 0.22),
			Vector3(1.0, 1.0, 0.35), _mat_belly, false, false)

	# Big friendly eyes with dark outline + pupils + highlights.
	for side in [-1, 1]:
		var sx := float(side)
		_part(_body, _torus(0.125, 0.185, 22, 7), Vector3(sx * 0.35, 1.26, -0.795),
			Vector3(PI * 0.5, 0.0, 0.0), Vector3(1.0, 1.0, 1.0), _mat_ink, false, false)
		_part(_body, _sphere(0.16, 20, 10), Vector3(sx * 0.35, 1.26, -0.79),
			Vector3(0.0, 0.0, sx * 0.10), Vector3(0.90, 1.12, 0.68), _mat_white, false, false)
		_part(_body, _sphere(0.082, 16, 8), Vector3(sx * 0.35 + 0.015, 1.255, -0.895),
			Vector3(0.0, 0.0, 0.0), Vector3(0.90, 1.16, 0.48), _mat_ink, false, false)
		_part(_body, _sphere(0.030, 10, 6), Vector3(sx * 0.35 - 0.012, 1.30, -0.93),
			Vector3.ZERO, Vector3(1.0, 1.0, 0.6), _mat_white, false, false)
		# Eyebrows — determined for sword/fist, neutral for gunner.
		var brow_tilt := -0.34 if _class_id == "sword" else (0.18 if _class_id == "fist" else 0.05)
		_part(_body, _capsule(0.026, 0.24), Vector3(sx * 0.36, 1.48, -0.77),
			Vector3(0.0, 0.0, sx * brow_tilt), Vector3.ONE, _mat_ink, false, false)
		# Blush.
		_part(_body, _sphere(0.095, 14, 8), Vector3(sx * 0.48, 1.10, -0.80),
			Vector3.ZERO, Vector3(1.0, 0.58, 0.20), _mat_pink, false, false)

	# Mouth: small “o” ring + tiny coral tongue.
	_part(_body, _torus(0.055, 0.098, 20, 7), Vector3(0.0, 0.985, -1.045),
		Vector3(PI * 0.5, 0.0, 0.0), Vector3(1.15, 0.72, 1.0), _mat_ink, false, false)
	_part(_body, _sphere(0.038, 12, 8), Vector3(0.0, 0.965, -1.04), Vector3.ZERO,
		Vector3(1.0, 0.7, 0.45), _mat_pink, false, false)

	# Upper-back highlight patches.
	_part(_body, _sphere(0.24, 18, 9), Vector3(-0.22, 1.53, -0.32), Vector3(-0.35, 0.2, -0.2),
		Vector3(0.72, 0.18, 1.25), _mat_accent_soft, false, false)
	_part(_body, _sphere(0.12, 14, 8), Vector3(0.14, 1.565, -0.55), Vector3.ZERO,
		Vector3(0.8, 0.2, 1.1), _mat_accent_soft, false, false)

	# Blowhole + animated bubbles.
	_part(_body, _torus(0.040, 0.072, 16, 6), Vector3(0.0, 1.605, 0.16), Vector3.ZERO,
		Vector3(1.15, 0.6, 1.15), _mat_ink, false, false)
	for i in 4:
		var b := _part(_body, _sphere(0.055 + 0.012 * (i % 2), 12, 6), Vector3(0, 0, 0),
			Vector3.ZERO, Vector3.ONE, _mat_belly, false, false)
		_bubbles.append(b)
		_bubble_defs.append({"phase": float(i) * 0.27, "x": (-0.08 if i % 2 == 0 else 0.09) + 0.04 * i, "z": 0.16 + 0.04 * (i % 3), "size": 0.8 + 0.25 * (i % 3)})

	# Whale fluke tail (two lobes on a pivot for swishing).
	_tail_pivot = Node3D.new()
	_tail_pivot.name = "Tail"
	_tail_pivot.position = Vector3(0.0, 1.10, 0.84)
	_body.add_child(_tail_pivot)
	_part(_tail_pivot, _sphere(0.34, 20, 10), Vector3(-0.25, 0.20, 0.17),
		Vector3(0.0, 0.0, 0.58), Vector3(0.74, 0.68, 0.15), _mat_body_dark, true)
	_part(_tail_pivot, _sphere(0.34, 20, 10), Vector3(0.25, 0.20, 0.17),
		Vector3(0.0, 0.0, -0.58), Vector3(0.74, 0.68, 0.15), _mat_body_dark, true)
	_part(_tail_pivot, _sphere(0.17, 16, 8), Vector3(0.0, 0.03, 0.08), Vector3.ZERO,
		Vector3(0.90, 0.85, 0.70), _mat_body)

	# Dorsal fin.
	_part(_body, _prism(Vector3(0.66, 0.46, 0.11)), Vector3(0.0, 1.63, 0.18),
		Vector3(-0.16, 0.0, 0.0), Vector3.ONE, _mat_accent_dark, true)

	# Pectoral fins (pivot at the shoulder; the mesh is offset outward so rotation
	# around Z makes them flap like little arms).
	_fin_l = Node3D.new()
	_fin_l.name = "FinL"
	_fin_l.position = Vector3(-0.49, 1.05, -0.16)
	_fin_l.rotation = _fin_l_base
	_body.add_child(_fin_l)
	_part(_fin_l, _sphere(0.32, 18, 9), Vector3(-0.20, 0.0, 0.0), Vector3(0.0, 0.18, 0.0),
		Vector3(0.95, 0.34, 0.72), _mat_body)
	_fin_r = Node3D.new()
	_fin_r.name = "FinR"
	_fin_r.position = Vector3(0.49, 1.05, -0.16)
	_fin_r.rotation = _fin_r_base
	_body.add_child(_fin_r)
	_part(_fin_r, _sphere(0.32, 18, 9), Vector3(0.20, 0.0, 0.0), Vector3(0.0, -0.18, 0.0),
		Vector3(0.95, 0.34, 0.72), _mat_body)

	match _class_id:
		"sword":
			_build_sword_outfit()
		"gun":
			_build_gun_outfit()
		_:
			_build_fist_outfit()


func _capsule(radius: float, height: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = radius
	m.height = height
	m.radial_segments = 10
	m.rings = 4
	return m


# ─── Outfit: 霜鳍剑客 ───────────────────────────────────────────────────────
func _build_sword_outfit() -> void:
	var accent: Color = ACCENT["sword"]
	# Captain hat: wide brim + crown + gold band + feather + star badge.
	_hat = Node3D.new()
	_hat.name = "CaptainHat"
	_hat.position = Vector3(0.0, 1.63, -0.30)
	_hat.rotation = Vector3(0.07, 0.0, 0.0)
	_body.add_child(_hat)
	_part(_hat, _cyl(0.48, 0.58, 0.055, 26), Vector3(0.0, 0.0, 0.0), Vector3.ZERO,
		Vector3(1.0, 1.0, 0.92), _mat_ink, true)
	_part(_hat, _cyl(0.27, 0.38, 0.25, 22), Vector3(0.0, 0.14, 0.0), Vector3.ZERO,
		Vector3.ONE, _mat_accent_dark)
	_part(_hat, _torus(0.335, 0.395, 22, 7), Vector3(0.0, 0.055, 0.0), Vector3.ZERO,
		Vector3(1.0, 0.52, 1.0), _mat_gold)
	_part(_hat, _sphere(0.105, 14, 8), Vector3(0.0, 0.14, -0.335), Vector3(0.0, 0.0, 0.0),
		Vector3(1.0, 1.0, 0.35), _mat_gold)
	_part(_hat, _sphere(0.055, 12, 6), Vector3(0.0, 0.14, -0.375), Vector3.ZERO,
		Vector3(1.0, 1.0, 0.35), _mat_white, false, false)
	# Feather plume.
	_part(_hat, _sphere(0.24, 16, 8), Vector3(0.38, 0.25, 0.06), Vector3(0.12, 0.2, 0.62),
		Vector3(1.65, 0.32, 0.32), _mat_accent_soft)
	_part(_hat, _sphere(0.16, 14, 7), Vector3(0.55, 0.35, 0.11), Vector3(0.12, 0.2, 0.95),
		Vector3(1.55, 0.30, 0.3), _mat_accent)

	# Two flowing ice-blue cape ribbons (not a solid board: the tail and back
	# stay readable from the top-down combat camera).
	_cape_pivot = Node3D.new()
	_cape_pivot.name = "Cape"
	_cape_pivot.position = Vector3(0.0, 1.35, 0.56)
	_cape_pivot.rotation = Vector3(-0.48, 0.0, 0.0)
	_cape_base_rot = _cape_pivot.rotation
	_body.add_child(_cape_pivot)
	_part(_cape_pivot, _box(Vector3(0.28, 1.12, 0.05)), Vector3(-0.37, -0.56, 0.23), Vector3(0.06, 0.0, -0.15),
		Vector3.ONE, _mat_accent_dark)
	_part(_cape_pivot, _box(Vector3(0.28, 0.075, 0.06)), Vector3(-0.46, -1.11, 0.29), Vector3(0.06, 0.0, -0.15),
		Vector3.ONE, _mat_accent)
	_part(_cape_pivot, _box(Vector3(0.045, 1.04, 0.06)), Vector3(-0.52, -0.55, 0.23), Vector3(0.06, 0.0, -0.15),
		Vector3.ONE, _mat_accent)
	_part(_cape_pivot, _box(Vector3(0.24, 0.96, 0.05)), Vector3(0.38, -0.48, 0.25), Vector3(0.08, 0.0, 0.16),
		Vector3.ONE, _mat_accent_dark)
	_part(_cape_pivot, _box(Vector3(0.24, 0.07, 0.06)), Vector3(0.45, -0.95, 0.30), Vector3(0.08, 0.0, 0.16),
		Vector3.ONE, _mat_accent)
	_part(_cape_pivot, _box(Vector3(0.045, 0.90, 0.06)), Vector3(0.51, -0.48, 0.25), Vector3(0.08, 0.0, 0.16),
		Vector3.ONE, _mat_accent)
	# High collar behind the neck.
	_part(_body, _torus(0.44, 0.55, 20, 7), Vector3(0.0, 1.35, 0.28), Vector3(PI * 0.5, 0.0, 0.0),
		Vector3(1.0, 0.62, 0.55), _mat_accent)

	# Frost blade strapped to the back, angled so it reads from top-down.
	_weapon_pivot = Node3D.new()
	_weapon_pivot.name = "FrostBlade"
	_weapon_pivot.position = Vector3(-0.50, 1.32, 0.45)
	_weapon_pivot.rotation = Vector3(-0.42, 0.0, 0.62)
	_weapon_base_rot = _weapon_pivot.rotation
	_weapon_base_pos = _weapon_pivot.position
	_body.add_child(_weapon_pivot)
	_part(_weapon_pivot, _box(Vector3(0.085, 1.48, 0.036)), Vector3(0.0, 0.85, 0.0), Vector3.ZERO,
		Vector3.ONE, _mat_ice)
	_part(_weapon_pivot, _box(Vector3(0.026, 1.24, 0.046)), Vector3(0.0, 0.88, 0.002), Vector3.ZERO,
		Vector3.ONE, _mat_white)
	_part(_weapon_pivot, _box(Vector3(0.30, 0.06, 0.075)), Vector3(0.0, 0.08, 0.0), Vector3.ZERO,
		Vector3.ONE, _mat_gold)
	_part(_weapon_pivot, _box(Vector3(0.058, 0.28, 0.058)), Vector3(0.0, -0.08, 0.0), Vector3.ZERO,
		Vector3.ONE, _mat_ink)
	_part(_weapon_pivot, _sphere(0.058, 12, 6), Vector3(0.0, -0.25, 0.0), Vector3.ZERO,
		Vector3.ONE, _mat_gold)
	# Little ice shard charm.
	_part(_weapon_pivot, _prism(Vector3(0.16, 0.26, 0.04)), Vector3(0.16, 0.20, 0.02),
		Vector3(0.0, 0.0, -0.5), Vector3.ONE, _mat_accent_soft, false, false)


# ─── Outfit: 星炮枪手 ───────────────────────────────────────────────────────
func _build_gun_outfit() -> void:
	# Aviator cap + fluffy band.
	_hat = Node3D.new()
	_hat.name = "AviatorCap"
	_hat.position = Vector3(0.0, 1.50, -0.26)
	_body.add_child(_hat)
	_part(_hat, _sphere(0.50, 26, 12), Vector3(0.0, 0.01, 0.0), Vector3.ZERO,
		Vector3(0.94, 0.58, 0.82), _mat_leather)
	_part(_hat, _sphere(0.20, 16, 8), Vector3(-0.43, -0.10, -0.02), Vector3(0.0, 0.0, 0.12),
		Vector3(0.62, 1.0, 0.66), _mat_leather)
	_part(_hat, _sphere(0.20, 16, 8), Vector3(0.43, -0.10, -0.02), Vector3(0.0, 0.0, -0.12),
		Vector3(0.62, 1.0, 0.66), _mat_leather)
	_part(_hat, _torus(0.44, 0.58, 24, 8), Vector3(0.0, -0.06, 0.0), Vector3.ZERO,
		Vector3(1.0, 0.60, 0.87), _mat_belly)
	# Fur tuft on top.
	_part(_hat, _sphere(0.15, 14, 8), Vector3(0.05, 0.31, 0.08), Vector3.ZERO,
		Vector3(0.9, 0.7, 0.9), _mat_belly)
	# Goggles pushed up onto the cap, gold rims + glowing icy lenses.
	for side in [-1, 1]:
		var sx := float(side)
		_part(_hat, _torus(0.105, 0.17, 22, 8), Vector3(sx * 0.23, 0.01, -0.43),
			Vector3(PI * 0.5, 0.0, 0.0), Vector3(1.0, 1.0, 1.0), _mat_gold)
		_part(_hat, _sphere(0.105, 18, 8), Vector3(sx * 0.23, 0.01, -0.435),
			Vector3.ZERO, Vector3(1.0, 1.0, 0.30), _mat_eye_glow)
		_part(_hat, _sphere(0.028, 10, 5), Vector3(sx * 0.23 - 0.03, 0.05, -0.468),
			Vector3.ZERO, Vector3.ONE, _mat_white, false, false)
	# Goggle strap around the cap.
	_part(_hat, _torus(0.47, 0.52, 24, 6), Vector3(0.0, 0.01, 0.0), Vector3.ZERO,
		Vector3(1.0, 0.38, 0.81), _mat_ink, false, false)

	# Amber scarf wrapped around the neck + two flowing tails.
	_part(_body, _torus(0.50, 0.68, 24, 8), Vector3(0.0, 1.22, -0.04), Vector3.ZERO,
		Vector3(1.0, 0.52, 1.0), _mat_accent)
	_scarf_pivot = Node3D.new()
	_scarf_pivot.name = "ScarfTails"
	_scarf_pivot.position = Vector3(0.05, 1.24, 0.50)
	_body.add_child(_scarf_pivot)
	_part(_scarf_pivot, _box(Vector3(0.22, 0.06, 0.62)), Vector3(-0.16, -0.14, 0.28), Vector3(0.16, 0.20, -0.10),
		Vector3.ONE, _mat_accent)
	_part(_scarf_pivot, _box(Vector3(0.22, 0.06, 0.08)), Vector3(-0.25, -0.20, 0.575), Vector3(0.16, 0.20, -0.10),
		Vector3.ONE, _mat_accent_soft)
	_part(_scarf_pivot, _box(Vector3(0.18, 0.055, 0.52)), Vector3(0.18, -0.04, 0.36), Vector3(0.25, -0.12, 0.18),
		Vector3.ONE, _mat_accent_dark)

	# Bandolier strip across the back with gold cartridges.
	_part(_body, _box(Vector3(0.14, 0.06, 1.28)), Vector3(0.0, 1.565, 0.05), Vector3(0.0, 0.62, 0.0),
		Vector3.ONE, _mat_leather)
	for i in 3:
		_part(_body, _sphere(0.055, 10, 6), Vector3(-0.34 + i * 0.30, 1.59, -0.04 * i),
			Vector3.ZERO, Vector3(0.8, 0.85, 1.35), _mat_gold, false, false)

	# Twin bubble blasters mounted beside the fins.
	_gun_l = Node3D.new()
	_gun_l.name = "StarBlasterL"
	_gun_l.position = Vector3(-0.68, 1.04, -0.17)
	_gun_l_base = _gun_l.position
	_body.add_child(_gun_l)
	_gun_r = Node3D.new()
	_gun_r.name = "StarBlasterR"
	_gun_r.position = Vector3(0.68, 1.04, -0.17)
	_gun_r_base = _gun_r.position
	_body.add_child(_gun_r)
	for g in [_gun_l, _gun_r]:
		_part(g, _sphere(0.16, 18, 9), Vector3(0.0, 0.04, 0.0), Vector3.ZERO,
			Vector3(0.92, 0.9, 1.05), _mat_accent_dark)
		_part(g, _cyl(0.085, 0.12, 0.58, 18), Vector3(0.0, 0.04, -0.36), Vector3(PI * 0.5, 0.0, 0.0),
			Vector3.ONE, _mat_leather)
		_part(g, _torus(0.075, 0.13, 20, 7), Vector3(0.0, 0.04, -0.63), Vector3(PI * 0.5, 0.0, 0.0),
			Vector3.ONE, _mat_gold)
		_part(g, _sphere(0.06, 14, 7), Vector3(0.0, 0.04, -0.65), Vector3.ZERO,
			Vector3(1.0, 1.0, 0.35), _mat_accent_soft, false, false)
		_part(g, _box(Vector3(0.06, 0.20, 0.08)), Vector3(0.0, 0.16, -0.05), Vector3.ZERO,
			Vector3.ONE, _mat_gold, false, false)
	# One glowing "charged" ring on each shoulder.
	_part(_body, _torus(0.10, 0.14, 18, 6), Vector3(-0.54, 1.24, 0.0), Vector3(0.0, 0.3, 0.35),
		Vector3(1.0, 1.0, 1.0), _mat_gold, false, false)
	_part(_body, _torus(0.10, 0.14, 18, 6), Vector3(0.54, 1.24, 0.0), Vector3(0.0, -0.3, -0.35),
		Vector3(1.0, 1.0, 1.0), _mat_gold, false, false)


# ─── Outfit: 熔岩拳手 ───────────────────────────────────────────────────────
func _build_fist_outfit() -> void:
	# Flame headband + knot + trailing tails.
	_part(_body, _torus(0.405, 0.535, 24, 9), Vector3(0.0, 1.43, 0.03), Vector3.ZERO,
		Vector3(1.0, 0.62, 1.22), _mat_accent)
	_part(_body, _sphere(0.10, 14, 8), Vector3(0.0, 1.43, 0.55), Vector3.ZERO,
		Vector3(1.0, 0.9, 0.9), _mat_accent_dark)
	_part(_body, _sphere(0.062, 10, 6), Vector3(0.0, 1.43, -0.67), Vector3.ZERO,
		Vector3(1.0, 1.0, 0.4), _mat_gold)
	_bandana_pivot = Node3D.new()
	_bandana_pivot.name = "HeadbandTails"
	_bandana_pivot.position = Vector3(0.0, 1.40, 0.56)
	_bandana_base_rot = _bandana_pivot.rotation
	_body.add_child(_bandana_pivot)
	_part(_bandana_pivot, _box(Vector3(0.10, 0.045, 0.50)), Vector3(-0.16, -0.16, 0.28), Vector3(0.25, 0.25, -0.18),
		Vector3.ONE, _mat_accent)
	_part(_bandana_pivot, _box(Vector3(0.09, 0.04, 0.42)), Vector3(0.16, -0.22, 0.36), Vector3(0.35, -0.22, 0.22),
		Vector3.ONE, _mat_accent_dark)
	_part(_bandana_pivot, _box(Vector3(0.10, 0.045, 0.09)), Vector3(-0.25, -0.24, 0.51), Vector3(0.25, 0.25, -0.18),
		Vector3.ONE, _mat_accent_soft)

	# Lava-crack belly accents (three glowing arcs).
	for i in 3:
		_part(_body, _torus(0.14 + i * 0.05, 0.17 + i * 0.05, 16, 5),
			Vector3(-0.26 + i * 0.035, 0.72 + i * 0.08, -0.82 + i * 0.05), Vector3(PI * 0.5, 0.0, 0.2),
			Vector3(1.0, 1.0, 0.35), _mat_accent_soft, false, false)

	# Championship belt + big gold buckle + side plates.
	_part(_body, _torus(0.55, 0.69, 26, 8), Vector3(0.0, 0.70, 0.0), Vector3.ZERO,
		Vector3(1.05, 0.82, 1.33), _mat_gold)
	_part(_body, _cyl(0.25, 0.27, 0.09, 22), Vector3(0.0, 0.68, -0.78), Vector3(PI * 0.5, 0.0, 0.0),
		Vector3(1.0, 1.0, 0.92), _mat_gold)
	_part(_body, _sphere(0.14, 18, 9), Vector3(0.0, 0.68, -0.845), Vector3.ZERO,
		Vector3(1.0, 1.0, 0.34), _mat_accent)
	_part(_body, _sphere(0.065, 12, 7), Vector3(0.0, 0.68, -0.875), Vector3.ZERO,
		Vector3(1.0, 1.0, 0.4), _mat_white, false, false)
	for side in [-1, 1]:
		_part(_body, _sphere(0.13, 14, 8), Vector3(float(side) * 0.54, 0.69, -0.50), Vector3.ZERO,
			Vector3(0.72, 1.0, 1.0), _mat_gold, false, false)
		_part(_body, _sphere(0.055, 10, 6), Vector3(float(side) * 0.60, 0.69, -0.56), Vector3.ZERO,
			Vector3(1.0, 1.0, 0.5), _mat_accent, false, false)

	# Huge lava boxing gloves (pivot nodes so they can punch forward).
	_glove_l = Node3D.new()
	_glove_l.name = "LavaGloveL"
	_glove_l.position = Vector3(-0.70, 0.98, -0.19)
	_glove_l_base = _glove_l.position
	_body.add_child(_glove_l)
	_glove_r = Node3D.new()
	_glove_r.name = "LavaGloveR"
	_glove_r.position = Vector3(0.70, 0.98, -0.19)
	_glove_r_base = _glove_r.position
	_body.add_child(_glove_r)
	for g in [_glove_l, _glove_r]:
		_part(g, _sphere(0.27, 22, 11), Vector3(0.0, 0.0, 0.0), Vector3.ZERO,
			Vector3(1.0, 0.90, 0.95), _mat_accent)
		_part(g, _sphere(0.27, 18, 9), Vector3(0.0, 0.02, -0.15), Vector3.ZERO,
			Vector3(0.82, 0.64, 0.55), _mat_accent_dark)
		_part(g, _torus(0.22, 0.30, 20, 7), Vector3(0.0, 0.0, 0.13), Vector3(PI * 0.5, 0.0, 0.0),
			Vector3(1.0, 1.0, 0.9), _mat_gold)
		for k in 3:
			_part(g, _sphere(0.052, 10, 6), Vector3(-0.12 + k * 0.12, 0.08, -0.27), Vector3.ZERO,
				Vector3(1.0, 0.85, 0.55), _mat_gold, false, false)
	# A few embers attached to the shoulders.
	for i in 4:
		_part(_body, _sphere(0.035 + 0.012 * (i % 2), 8, 5),
			Vector3(-0.46 + 0.30 * (i % 2), 1.50, 0.20 + 0.13 * i), Vector3.ZERO,
			Vector3(1.2, 0.8, 1.2), _mat_accent_soft, false, false)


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
	else:
		_mode_time = 0.0 if mode == &"normal" else _mode_time


func set_locomotion(moving_amount: float, speed_ratio: float) -> void:
	_moving = clampf(moving_amount, 0.0, 1.0)
	_speed_ratio = clampf(speed_ratio, 0.0, 1.5)


func flash_hit(amount: float = 1.0) -> void:
	_flash = maxf(_flash, amount)


func get_effect_material_count() -> int:
	return _materials_for_flash.size()


# ─── Per-frame pose / animation ─────────────────────────────────────────────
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
		_flash = maxf(_flash - delta * 6.0, 0.0)
		for m in _materials_for_flash:
			m.set_shader_parameter("flash", clampf(_flash, 0.0, 1.0))
	_apply_frame(delta)


func _ease(t: float) -> float:
	var v := clampf(t, 0.0, 1.0)
	return v * v * (3.0 - 2.0 * v)


func _apply_frame(delta: float) -> void:
	# Start from idle breathing / weight shift.
	var pos := Vector3(0.0, sin(_clock * 2.1) * 0.018, 0.0)
	var rot := Vector3(0.0, 0.0, sin(_clock * 1.5) * 0.028)
	var scl := Vector3.ONE
	var spin := 0.0
	var tail_y := sin(_clock * 2.4) * 0.22
	var tail_z := sin(_clock * 1.9 + 0.7) * 0.05
	var fin_l_off := Vector3(0.0, sin(_clock * 2.2) * 0.06, sin(_clock * 2.6) * 0.10)
	var fin_r_off := Vector3(0.0, -sin(_clock * 2.2) * 0.06, -sin(_clock * 2.6) * 0.10)
	var weapon_swing := 0.0
	var cape_sway := sin(_clock * 2.0) * 0.06
	var scarf_sway := sin(_clock * 2.6 + 0.4) * 0.10
	var bandana_sway := sin(_clock * 2.8 + 0.2) * 0.14
	var glove_l_off := Vector3.ZERO
	var glove_r_off := Vector3.ZERO
	var gun_l_off := Vector3.ZERO
	var gun_r_off := Vector3.ZERO
	var hat_tilt := 0.0
	var bubble_boost := 0.0

	# Locomotion: bouncy hop, side-to-side waddle, faster tail.
	if _moving > 0.01:
		var hop := absf(sin(_run_phase)) * 0.085 * _moving
		pos.y += hop
		rot.x += -0.07 * _moving + sin(_run_phase * 0.5) * 0.03 * _moving
		rot.z += sin(_run_phase) * 0.13 * _moving
		tail_y += sin(_run_phase * 1.15) * 0.38 * _moving
		fin_l_off.z += sin(_run_phase + PI) * 0.26 * _moving - 0.10 * _moving
		fin_r_off.z += sin(_run_phase) * 0.26 * _moving + 0.10 * _moving
		cape_sway += sin(_run_phase * 0.9) * 0.12 * _moving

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
		pos.y += -0.10 * e
		rot.x += -0.34 * e
		scl = Vector3(1.0 - 0.04 * e, 1.0 - 0.10 * e, 1.0 + 0.20 * e)
		tail_y += -0.30 * e
		fin_l_off.z += -0.35 * e
		fin_r_off.z += -0.35 * e
		hat_tilt += 0.10 * e
	elif _mode == &"hitstun":
		var e2 := clampf(_mode_time / 0.35, 0.0, 1.0)
		pos.x = sin(_clock * 48.0) * 0.035 * (1.0 - e2)
		rot.z += -0.22 * (1.0 - e2) + sin(_clock * 38.0) * 0.08 * (1.0 - e2)
		rot.x += -0.08
		scl = Vector3(1.04, 0.92, 1.0)
		fin_l_off.z += 0.32
		fin_r_off.z += 0.32
	elif _mode == &"dead":
		var e3 := _ease(clampf((_mode_time - 0.06) / 0.42, 0.0, 1.0))
		rot.z = lerp_angle(rot.z, -1.42, e3)
		rot.x = lerpf(rot.x, 0.12, e3)
		pos.y += -0.30 * e3
		scl = Vector3(1.0 + 0.04 * e3, 1.0 - 0.10 * e3, 1.0)
		tail_y = lerpf(tail_y, -0.4, e3)
		fin_l_off.z = lerpf(fin_l_off.z, 0.5, e3)
		fin_r_off.z = lerpf(fin_r_off.z, 0.5, e3)
	elif _action_skill != null:
		var n := _action_skill.skill_number()
		match _anim:
			&"swipe":
				var swivel := -0.52 * w + 1.08 * strike - 0.56 * strike * settle
				spin += swivel
				pos.y += -0.035 * strike * (1.0 - settle)
				rot.x += -0.11 * strike + 0.11 * strike * settle
				rot.z += 0.12 * sin(PI * u)
				fin_l_off.z += -0.30 * strike * (1.0 - settle)
				fin_r_off.z += 0.34 * strike * (1.0 - settle)
				weapon_swing = -0.65 * strike * (1.0 - settle)
				tail_y += 0.45 * strike * (1.0 - settle)
				hat_tilt += 0.08 * sin(PI * u)
			&"spin":
				var turns := 1.0
				if n == 6:
					turns = 2.3
				elif n == 8:
					turns = 2.2
				elif n == 9:
					turns = 1.7
				spin += TAU * turns * _ease(u)
				pos.y += 0.06 * sin(PI * u)
				rot.x += -0.06
				rot.z += 0.08 * sin(PI * u)
				fin_l_off.z += -0.34 * sin(PI * u)
				fin_r_off.z += 0.34 * sin(PI * u)
				tail_y += 0.65 * sin(PI * u)
				cape_sway += sin(PI * u) * 0.25
				scarf_sway += sin(PI * u) * 0.35
				bandana_sway += sin(PI * u) * 0.38
			&"dash":
				var e := sin(PI * u)
				pos.y += -0.08 * e
				rot.x += -0.34 * e
				scl = Vector3(1.0 - 0.06 * e, 1.0 - 0.09 * e, 1.0 + 0.20 * e)
				fin_l_off.z += -0.32 * e
				fin_r_off.z += -0.32 * e
				tail_y += -0.35 * e
				cape_sway += 0.30 * e
				scarf_sway += 0.42 * e
				bandana_sway += 0.45 * e
				weapon_swing += -0.35 * e
			&"uppercut":
				var hop := sin(PI * clampf((t - cast * 0.6) / (active + recovery * 0.35), 0.0, 1.0))
				pos.y += -0.14 * w + 0.40 * (hop if strike > 0.0 else 0.0)
				rot.x += 0.22 * w + 0.16 * strike * (1.0 - settle)
				scl = Vector3(1.0 + 0.07 * w, 1.0 - 0.14 * w + 0.14 * strike, 1.0 + 0.05 * w)
				fin_l_off.z += 0.42 * strike * (1.0 - settle)
				fin_r_off.z += -0.42 * strike * (1.0 - settle)
				glove_l_off.z += -0.25 * strike * (1.0 - settle)
				glove_r_off.z += -0.25 * strike * (1.0 - settle)
				tail_y += 0.35 * w - 0.55 * strike * (1.0 - settle)
				hat_tilt += 0.10 * w
			&"slam":
				var lift := 0.38 * w * (1.0 - strike)
				pos.y += lift - 0.10 * strike * (1.0 - settle)
				rot.x += 0.20 * w - 0.30 * strike * (1.0 - settle)
				scl = Vector3(1.0 + 0.05 * w + 0.08 * strike * (1.0 - settle), 1.0 + 0.10 * w - 0.20 * strike * (1.0 - settle), 1.0)
				fin_l_off.z += 0.45 * w - 0.25 * strike * (1.0 - settle)
				fin_r_off.z += -0.45 * w + 0.25 * strike * (1.0 - settle)
				glove_l_off.z += -0.30 * strike * (1.0 - settle)
				glove_r_off.z += -0.30 * strike * (1.0 - settle)
				tail_y += 0.35 * w - 0.3 * strike
			&"shoot":
				var e := sin(PI * u)
				pos.z += 0.11 * e
				pos.x = sin(_clock * 70.0) * 0.008 * e
				rot.x += 0.14 * e
				scl = Vector3(1.0 + 0.03 * e, 1.0 + 0.02 * e, 1.0 - 0.07 * e)
				gun_l_off.z += 0.10 * e
				gun_r_off.z += 0.10 * e
				fin_l_off.z += -0.15 * e
				fin_r_off.z += 0.15 * e
				hat_tilt += -0.08 * e
				scarf_sway += 0.22 * e
			&"cast":
				var e := _ease(clampf(t / (cast + active * 0.45), 0.0, 1.0)) * (1.0 - _ease(clampf((t - cast - active * 0.6) / recovery, 0.0, 1.0)))
				pos.y += 0.09 * e
				rot.x += -0.06 * e
				scl = Vector3.ONE + Vector3(0.075, 0.06, 0.035) * e
				fin_l_off.z += 0.35 * e
				fin_r_off.z += -0.35 * e
				weapon_swing += 0.35 * e
				cape_sway += 0.22 * e
				scarf_sway += 0.25 * e
				bandana_sway += 0.30 * e
				bubble_boost = e
			&"roar":
				var e := _ease(clampf(t / (cast + active * 0.35), 0.0, 1.0)) * (1.0 - _ease(clampf((t - cast - active * 0.55) / recovery, 0.0, 1.0)))
				pos.y += 0.13 * e
				rot.x += 0.14 * e
				rot.z += sin(_clock * 34.0) * 0.018 * e
				scl = Vector3.ONE + Vector3(0.11, 0.09, 0.05) * e
				fin_l_off.z += 0.50 * e
				fin_r_off.z += -0.50 * e
				weapon_swing += 0.5 * e
				cape_sway += sin(_clock * 11.0) * 0.28 * e
				scarf_sway += sin(_clock * 12.0) * 0.35 * e
				bandana_sway += sin(_clock * 12.0 + 0.5) * 0.38 * e
				bubble_boost = e
			&"ultimate":
				var air := _ease(clampf((t - cast * 0.65) / (total - cast * 0.65), 0.0, 1.0))
				var jump := sin(PI * air)
				pos.y += -0.10 * w + 0.58 * jump
				rot.x += 0.16 * w - 0.22 * jump
				rot.z += sin(_clock * 30.0) * 0.012 * w
				scl = Vector3(1.0 - 0.07 * w + 0.13 * jump, 1.0 - 0.07 * w + 0.15 * jump, 1.0 - 0.05 * w + 0.05 * jump)
				spin += TAU * _ease(air)
				fin_l_off.z += 1.0 * sin(PI * air)
				fin_r_off.z += -1.0 * sin(PI * air)
				weapon_swing += 0.8 * jump
				cape_sway += sin(_clock * 10.0) * 0.22 + 0.2 * jump
				scarf_sway += sin(_clock * 11.0 + 0.4) * 0.3
				bandana_sway += sin(_clock * 11.0) * 0.35
				bubble_boost = jump
			_:
				spin += 0.3 * sin(PI * u)

	# Apply transform state.
	_body.position = pos
	_body.rotation = Vector3(rot.x, spin + rot.y, rot.z)
	_body.scale = scl
	_tail_pivot.rotation = Vector3(0.05, tail_y, tail_z)
	_fin_l.rotation = _fin_l_base + fin_l_off
	_fin_r.rotation = _fin_r_base + fin_r_off

	if _weapon_pivot != null:
		_weapon_pivot.position = _weapon_base_pos
		_weapon_pivot.rotation = _weapon_base_rot + Vector3(0.0, weapon_swing * 0.4, weapon_swing)
	if _cape_pivot != null:
		_cape_pivot.rotation = Vector3(_cape_base_rot.x + cape_sway, _cape_base_rot.y, _cape_base_rot.z)
	if _scarf_pivot != null:
		_scarf_pivot.rotation = Vector3(0.08 * sin(_clock * 2.2), scarf_sway * 0.5, scarf_sway * 0.3)
	if _bandana_pivot != null:
		_bandana_pivot.rotation = _bandana_base_rot + Vector3(bandana_sway * 0.35, 0.0, bandana_sway * 0.3)
	if _glove_l != null:
		_glove_l.position = _glove_l_base + glove_l_off
	if _glove_r != null:
		_glove_r.position = _glove_r_base + glove_r_off
	if _gun_l != null:
		_gun_l.position = _gun_l_base + gun_l_off
	if _gun_r != null:
		_gun_r.position = _gun_r_base + gun_r_off
	if _hat != null:
		_hat.rotation.x = 0.07 + hat_tilt + sin(_clock * 2.1 + 0.2) * 0.008

	# Bubbles rise from the blowhole, looping gently. Boost during casts.
	for i in _bubbles.size():
		var b := _bubbles[i]
		var def: Dictionary = _bubble_defs[i]
		var ph := fposmod(_clock * (0.20 + 0.04 * i) + float(def["phase"]) + bubble_boost * 0.5, 1.0)
		b.visible = ph < 0.86
		b.position = Vector3(float(def["x"]) + sin(_clock * 1.4 + i) * 0.035,
			1.66 + ph * 0.78 + bubble_boost * 0.25, float(def["z"]) + cos(_clock * 1.1 + i) * 0.03)
		var grow := sin(PI * clampf(ph / 0.86, 0.0, 1.0))
		b.scale = Vector3.ONE * (0.35 + 0.9 * grow) * float(def["size"])

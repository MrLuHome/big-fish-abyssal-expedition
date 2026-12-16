extends Node
## Central pool and animation driver for world-space combat VFX.
## Every transient light, flare, tracer, shock ring, slash ribbon, GPU particle
## burst and ballistic fragment is borrowed here and returned on completion.
## Lifecycles use scaled delta, so they freeze during pause and HitStop.

const LIGHT_POOL_SIZE := 16
const FLARE_POOL_SIZE := 28
const TRACER_POOL_SIZE := 28
const RING_POOL_SIZE := 22
const RIBBON_POOL_SIZE := 28
const DEBRIS_POOL_SIZE := 56

const PARTICLE_DEFS: Dictionary = {
	"spark": {"amount": 28, "lifetime": 0.44, "pool": 9, "size": 0.29, "energy": 2.6, "tex": "spark", "blend": "add",
		"gravity": Vector3(0, -17, 0), "spread": 85.0, "speed": 8.5, "damping": 4.0, "scale_min": 0.45, "scale_max": 1.15,
		"explosive": 0.94},
	"ember": {"amount": 20, "lifetime": 1.55, "pool": 7, "size": 0.13, "energy": 2.1, "tex": "glow", "blend": "add",
		"gravity": Vector3(0, 2.0, 0), "spread": 75.0, "speed": 4.0, "damping": 1.8, "scale_min": 0.5, "scale_max": 1.3,
		"explosive": 0.75},
	"smoke": {"amount": 12, "lifetime": 1.35, "pool": 6, "size": 1.05, "energy": 1.0, "tex": "smoke", "blend": "mix",
		"gravity": Vector3(0, 1.6, 0), "spread": 70.0, "speed": 2.6, "damping": 2.2, "scale_min": 0.65, "scale_max": 1.55,
		"explosive": 0.82},
	"dust": {"amount": 18, "lifetime": 0.85, "pool": 6, "size": 0.55, "energy": 1.0, "tex": "smoke", "blend": "mix",
		"gravity": Vector3(0, 0.45, 0), "spread": 88.0, "speed": 3.2, "damping": 2.8, "scale_min": 0.4, "scale_max": 1.15,
		"explosive": 0.9},
	"mote": {"amount": 22, "lifetime": 1.75, "pool": 5, "size": 0.07, "energy": 1.8, "tex": "glow", "blend": "add",
		"gravity": Vector3(0, 0.6, 0), "spread": 80.0, "speed": 1.45, "damping": 1.2, "scale_min": 0.5, "scale_max": 1.25,
		"explosive": 0.5},
}

var _root: Node3D
var _lights: Array[OmniLight3D] = []
var _light_states: Array[Dictionary] = []
var _flares: Array[MeshInstance3D] = []
var _flare_states: Array[Dictionary] = []
var _tracers: Array[MeshInstance3D] = []
var _tracer_states: Array[Dictionary] = []
var _rings: Array[MeshInstance3D] = []
var _ring_states: Array[Dictionary] = []
var _ribbons: Array[Node3D] = []
var _ribbon_states: Array[Dictionary] = []
var _debris: Array[MeshInstance3D] = []
var _debris_states: Array[Dictionary] = []
var _particle_pools: Dictionary = {}
var _particle_cursor: Dictionary = {}
var _delayed: Array[Dictionary] = []
var _mesh_cache: Dictionary = {}
var _glow_tex: Texture2D
var _mesh_quad_small: Mesh
var _ghosts: Array[Node3D] = []
var _ghost_states: Array[Dictionary] = []
var _ribbon_shader: Shader
var _sound_cursor := 0
var quality_id := "high"


func _ready() -> void:
	_glow_tex = load("res://art/vfx/glow.png")
	_ribbon_shader = load("res://shaders/slash_ribbon.gdshader")
	_root = Node3D.new()
	_root.name = "VFXWorld"
	add_child(_root)
	quality_id = str(SaveManager.get_setting("quality"))
	SaveManager.settings_changed.connect(_on_setting_changed)
	_build_lights()
	_build_flares()
	_build_tracers()
	_build_rings()
	_build_ribbons()
	_build_ghosts()
	_build_debris()
	_build_explosion_rock_materials()
	_build_particles()


func _on_setting_changed(key: String, _value: Variant) -> void:
	if key == "quality":
		quality_id = str(SaveManager.get_setting("quality"))


func quality_info() -> Dictionary:
	return GameConstants.QUALITY_INFO.get(quality_id, GameConstants.QUALITY_INFO["high"])


func _particle_scale() -> float:
	return float(quality_info().get("particle_scale", 1.0))


# ─── Pools construction ─────────────────────────────────────────────────────
func _build_lights() -> void:
	for i in LIGHT_POOL_SIZE:
		var light := OmniLight3D.new()
		light.name = "PoolLight%02d" % i
		light.light_color = Color.WHITE
		light.light_energy = 0.0
		light.omni_range = 5.0
		light.omni_attenuation = 1.3
		light.light_specular = 1.0
		light.shadow_enabled = false
		light.visible = false
		_root.add_child(light)
		_lights.append(light)
		_light_states.append({"active": false, "t": 0.0, "duration": 0.0, "energy": 0.0, "priority": 1})


func _make_billboard_material(tex: Texture2D, tint: Color, energy: float, additive: bool = true) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/particle_add.gdshader" if additive else "res://shaders/particle_smoke.gdshader")
	mat.set_shader_parameter("tex", tex)
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("energy", energy)
	mat.set_shader_parameter("opacity", 1.0)
	return mat


func _build_flares() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	for i in FLARE_POOL_SIZE:
		var node := MeshInstance3D.new()
		node.name = "PoolFlare%02d" % i
		node.mesh = quad
		node.material_override = _make_billboard_material(_glow_tex, Color.WHITE, 1.0)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visible = false
		_root.add_child(node)
		_flares.append(node)
		_flare_states.append({"active": false, "t": 0.0, "duration": 0.0, "size": 1.0, "energy": 1.0, "priority": 1, "pos": Vector3.ZERO})


func _build_tracers() -> void:
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.5
	cyl.bottom_radius = 0.5
	cyl.height = 1.0
	cyl.radial_segments = 8
	cyl.rings = 1
	for i in TRACER_POOL_SIZE:
		var node := MeshInstance3D.new()
		node.name = "PoolTracer%02d" % i
		node.mesh = cyl
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/flat_glow.gdshader")
		mat.set_shader_parameter("glow_color", Color.WHITE)
		mat.set_shader_parameter("intensity", 2.0)
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visible = false
		_root.add_child(node)
		_tracers.append(node)
		_tracer_states.append({"active": false, "t": 0.0, "duration": 0.0, "priority": 1, "intensity": 3.0})


func _build_rings() -> void:
	var ring_mesh := VfxGeometry.ring(0.78, 1.0, 64, 3)
	for i in RING_POOL_SIZE:
		var node := MeshInstance3D.new()
		node.name = "PoolRing%02d" % i
		node.mesh = ring_mesh
		node.material_override = _make_flat_glow_material(Color.WHITE, 2.0, 1.0)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visible = false
		_root.add_child(node)
		_rings.append(node)
		_ring_states.append({"active": false, "t": 0.0, "duration": 0.0, "radius": 2.0, "priority": 1, "pos": Vector3.ZERO, "vertical": false})


func _make_flat_glow_material(color: Color, intensity: float, fade: float = 1.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/flat_glow.gdshader")
	mat.set_shader_parameter("glow_color", color)
	mat.set_shader_parameter("intensity", intensity)
	mat.set_shader_parameter("fade", fade)
	return mat


func _build_ribbons() -> void:
	for i in RIBBON_POOL_SIZE:
		var pivot := Node3D.new()
		pivot.name = "PoolRibbon%02d" % i
		var mesh_node := MeshInstance3D.new()
		mesh_node.name = "RibbonMesh"
		var mat := ShaderMaterial.new()
		mat.shader = _ribbon_shader
		mesh_node.material_override = mat
		mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(mesh_node)
		pivot.visible = false
		_root.add_child(pivot)
		_ribbons.append(pivot)
		_ribbon_states.append({"active": false, "t": 0.0, "duration": 0.3, "priority": 1, "reveal": 0.1})


func _build_debris() -> void:
	_debris_meshes = [BoxMesh.new(), PrismMesh.new(), BoxMesh.new()]
	(_debris_meshes[0] as BoxMesh).size = Vector3(0.16, 0.12, 0.21)
	(_debris_meshes[1] as PrismMesh).size = Vector3(0.17, 0.19, 0.15)
	(_debris_meshes[2] as BoxMesh).size = Vector3(0.13, 0.2, 0.12)
	_shell_mesh = CylinderMesh.new()
	(_shell_mesh as CylinderMesh).top_radius = 0.045
	(_shell_mesh as CylinderMesh).bottom_radius = 0.045
	(_shell_mesh as CylinderMesh).height = 0.21
	(_shell_mesh as CylinderMesh).radial_segments = 8
	for i in DEBRIS_POOL_SIZE:
		var node := MeshInstance3D.new()
		node.name = "PoolDebris%02d" % i
		node.mesh = _debris_meshes[0]
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visible = false
		_root.add_child(node)
		_debris.append(node)
		_debris_states.append({"active": false, "pos": Vector3.ZERO, "vel": Vector3.ZERO, "angvel": Vector3.ZERO,
			"t": 0.0, "life": 1.0, "bounces": 0, "kind": "rock", "color": Color.WHITE, "size": 1.0})


func _build_ghosts() -> void:
	## Lightweight whale-maid snapshots: big head + hair, bell maid dress,
	## legs, arms and whale tail. Shared geometry, fresnel/dissolve material.
	## No stick-figure or fish-blob residue in dash/dodge trails.
	var head := SphereMesh.new()
	head.radius = 0.36
	head.height = 0.72
	head.radial_segments = 18
	head.rings = 9
	var hair := SphereMesh.new()
	hair.radius = 0.45
	hair.height = 0.90
	hair.radial_segments = 18
	hair.rings = 9
	var hair_lock := CapsuleMesh.new()
	hair_lock.radius = 0.15
	hair_lock.height = 0.95
	hair_lock.radial_segments = 10
	hair_lock.rings = 4
	var dress := CylinderMesh.new()
	dress.top_radius = 0.27
	dress.bottom_radius = 0.56
	dress.height = 0.82
	dress.radial_segments = 20
	var torso := SphereMesh.new()
	torso.radius = 0.26
	torso.height = 0.52
	torso.radial_segments = 16
	torso.rings = 8
	var limb := CapsuleMesh.new()
	limb.radius = 0.075
	limb.height = 0.44
	limb.radial_segments = 8
	limb.rings = 4
	var leg := CapsuleMesh.new()
	leg.radius = 0.09
	leg.height = 0.52
	leg.radial_segments = 8
	leg.rings = 4
	var tail := SphereMesh.new()
	tail.radius = 0.22
	tail.height = 0.44
	tail.radial_segments = 14
	tail.rings = 7
	var ghost_shader: Shader = load("res://shaders/ghost.gdshader")
	for i in 8:
		var root := Node3D.new()
		root.name = "PoolGhost%02d" % i
		var mat := ShaderMaterial.new()
		mat.shader = ghost_shader
		mat.set_shader_parameter("tint", Color(0.55, 0.85, 1.0))
		mat.set_shader_parameter("progress", 0.0)
		# Head + big hair mass + two long side locks.
		_add_ghost_part(root, head, Vector3(0, 1.86, -0.12), Vector3.ZERO, mat, Vector3(0.96, 1.0, 0.94))
		_add_ghost_part(root, hair, Vector3(0, 1.95, 0.06), Vector3.ZERO, mat, Vector3(1.06, 1.0, 0.98))
		_add_ghost_part(root, hair_lock, Vector3(-0.39, 1.40, 0.06), Vector3(0.10, 0.0, 0.20), mat, Vector3(1.0, 1.16, 0.78))
		_add_ghost_part(root, hair_lock, Vector3(0.39, 1.40, 0.06), Vector3(0.10, 0.0, -0.20), mat, Vector3(1.0, 1.16, 0.78))
		# Maid dress silhouette + torso + arms + legs.
		_add_ghost_part(root, dress, Vector3(0, 0.96, 0), Vector3.ZERO, mat, Vector3(1.0, 1.0, 0.90))
		_add_ghost_part(root, torso, Vector3(0, 1.35, 0), Vector3.ZERO, mat, Vector3(0.93, 0.92, 0.78))
		_add_ghost_part(root, limb, Vector3(-0.37, 1.18, 0), Vector3(0.0, 0.0, 0.40), mat, Vector3(1.0, 1.0, 1.0))
		_add_ghost_part(root, limb, Vector3(0.37, 1.18, 0), Vector3(0.0, 0.0, -0.40), mat, Vector3(1.0, 1.0, 1.0))
		_add_ghost_part(root, leg, Vector3(-0.17, 0.38, 0), Vector3.ZERO, mat, Vector3(1.0, 1.0, 1.0))
		_add_ghost_part(root, leg, Vector3(0.17, 0.38, 0), Vector3.ZERO, mat, Vector3(1.0, 1.0, 1.0))
		# Whale tail curling behind the dress.
		_add_ghost_part(root, tail, Vector3(0.0, 1.02, 0.55), Vector3(0.32, 0.0, 0.0), mat, Vector3(0.78, 0.78, 1.25))
		_add_ghost_part(root, tail, Vector3(-0.20, 1.26, 0.86), Vector3(0.0, 0.0, -0.52), mat, Vector3(0.52, 0.50, 0.95))
		_add_ghost_part(root, tail, Vector3(0.20, 1.26, 0.86), Vector3(0.0, 0.0, 0.52), mat, Vector3(0.52, 0.50, 0.95))
		root.visible = false
		_root.add_child(root)
		_ghosts.append(root)
		_ghost_states.append({"active": false, "t": 0.0, "duration": 0.3})


func _add_ghost_part(parent: Node3D, mesh: Mesh, pos: Vector3, rot: Vector3, mat: Material,
		part_scale: Vector3 = Vector3.ONE) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = part_scale
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func spawn_afterimage(player: Node3D, color: Color, duration: float = 0.3) -> void:
	if player == null or not is_instance_valid(player):
		return
	var chosen := 0
	var oldest := -1.0
	for i in _ghosts.size():
		var st: Dictionary = _ghost_states[i]
		if not st["active"]:
			chosen = i
			break
		var ratio: float = st["t"] / maxf(float(st["duration"]), 0.01)
		if ratio > oldest:
			oldest = ratio
			chosen = i
	var root := _ghosts[chosen]
	var vr: Node = player.get("visual_root")
	if vr != null and vr is Node3D:
		root.global_transform = (vr as Node3D).global_transform
	else:
		root.position = player.global_position
		root.rotation = Vector3(0, float(player.get("facing_yaw")), 0)
	root.visible = true
	var mat: ShaderMaterial = (root.get_child(0) as MeshInstance3D).material_override
	mat.set_shader_parameter("tint", color)
	mat.set_shader_parameter("progress", 0.0)
	var st := _ghost_states[chosen]
	st["active"] = true
	st["t"] = 0.0
	st["duration"] = maxf(duration, 0.04)


var _debris_meshes: Array[Mesh] = []
var _shell_mesh: Mesh
var _rock_material: ShaderMaterial
var _shell_material: ShaderMaterial


func _build_explosion_rock_materials() -> void:
	_rock_material = ShaderMaterial.new()
	_rock_material.shader = load("res://shaders/ink_body.gdshader")
	_rock_material.set_shader_parameter("rim_color", Color(0.55, 0.64, 0.76))
	_rock_material.set_shader_parameter("rim_energy", 0.8)
	_rock_material.set_shader_parameter("rim_power", 1.7)
	_shell_material = ShaderMaterial.new()
	_shell_material.shader = load("res://shaders/ink_body.gdshader")
	_shell_material.set_shader_parameter("body_color", Color(0.15, 0.065, 0.015))
	_shell_material.set_shader_parameter("rim_color", Color(1.0, 0.68, 0.26))
	_shell_material.set_shader_parameter("rim_energy", 1.7)
	_shell_material.set_shader_parameter("rim_power", 1.9)


func _fade_ramp(start_alpha: float = 0.0, peak_alpha: float = 1.0, fade_in: float = 0.08) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, fade_in, 0.55, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, start_alpha), Color(1, 1, 1, peak_alpha),
		Color(1, 1, 1, peak_alpha * 0.8), Color(1, 1, 1, 0.0)])
	var tex := GradientTexture1D.new()
	tex.gradient = g
	return tex


func _build_particles() -> void:
	for kind in PARTICLE_DEFS.keys():
		var def: Dictionary = PARTICLE_DEFS[kind]
		var pool: Array[GPUParticles3D] = []
		var tex: Texture2D = load("res://art/vfx/%s.png" % def["tex"])
		var ramp := _fade_ramp(0.0, 1.0, 0.08) if kind != "smoke" and kind != "dust" else _fade_ramp(0.35, 0.95, 0.1)
		for i in int(def["pool"]):
			var particles := GPUParticles3D.new()
			particles.name = "Pool%s%02d" % [kind.capitalize(), i]
			particles.amount = maxi(2, int(int(def["amount"]) * _particle_scale()))
			particles.lifetime = float(def["lifetime"])
			particles.one_shot = true
			particles.explosiveness = float(def["explosive"])
			particles.randomness = 0.35
			particles.fixed_fps = 60
			particles.local_coords = false
			particles.visibility_aabb = AABB(Vector3(-18, -6, -18), Vector3(36, 32, 36))
			particles.position = Vector3(0, -40, 0)
			particles.emitting = false
			var quad := QuadMesh.new()
			var sz := float(def["size"])
			quad.size = Vector2(sz, sz)
			var mat := _make_billboard_material(tex, Color.WHITE, float(def["energy"]), def["blend"] == "add")
			mat.set_shader_parameter("opacity", 0.82 if def["blend"] == "mix" else 1.0)
			quad.material = mat
			particles.draw_pass_1 = quad
			var pm := ParticleProcessMaterial.new()
			pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
			pm.emission_sphere_radius = 0.14
			pm.direction = Vector3.UP
			pm.spread = float(def["spread"])
			pm.initial_velocity_min = float(def["speed"]) * 0.35
			pm.initial_velocity_max = float(def["speed"])
			pm.gravity = def["gravity"]
			pm.damping_min = float(def["damping"])
			pm.damping_max = float(def["damping"]) * 1.3
			pm.scale_min = float(def["scale_min"])
			pm.scale_max = float(def["scale_max"])
			pm.angle_min = -180.0
			pm.angle_max = 180.0
			pm.color = Color.WHITE
			pm.color_ramp = ramp
			var curve := Curve.new()
			curve.add_point(Vector2(0.0, 0.45))
			curve.add_point(Vector2(0.35, 1.0))
			curve.add_point(Vector2(1.0, 0.25))
			var curve_tex := CurveTexture.new()
			curve_tex.curve = curve
			pm.scale_curve = curve_tex
			particles.process_material = pm
			_root.add_child(particles)
			pool.append(particles)
		_particle_pools[kind] = pool
		_particle_cursor[kind] = 0


# ─── Public emitters: lights, flares, tracers, rings, arcs ───────────────────
func flash_light(pos: Vector3, color: Color, energy: float = 2.0, radius: float = 5.0,
		duration: float = 0.22, priority: int = 1) -> void:
	var limit := mini(int(quality_info().get("light_limit", 16)), _lights.size())
	if limit <= 0 or energy <= 0.0:
		return
	var chosen := -1
	var worst_score := INF
	for i in limit:
		var st: Dictionary = _light_states[i]
		if not st["active"]:
			chosen = i
			break
		var ratio: float = st["t"] / maxf(float(st["duration"]), 0.001)
		var score := float(st["priority"]) * 10.0 + ratio * 10.0
		if float(st["priority"]) > priority + 0.2:
			continue
		if score < worst_score:
			worst_score = score
			chosen = i
	if chosen < 0:
		return
	var light := _lights[chosen]
	var st := _light_states[chosen]
	st["active"] = true
	st["t"] = 0.0
	st["duration"] = maxf(duration, 0.02)
	st["energy"] = energy
	st["priority"] = priority
	light.position = pos + Vector3(0, 0.45, 0)
	light.light_color = color
	light.omni_range = radius
	energy *= 0.6
	st["energy"] = energy
	light.light_energy = energy
	light.visible = true


func spawn_flare(pos: Vector3, color: Color, size: float = 1.4, duration: float = 0.2,
		energy: float = 4.0, priority: int = 1, kind: String = "glow") -> void:
	var chosen := -1
	var worst_score := INF
	var active_count := 0
	for i in _flares.size():
		var st: Dictionary = _flare_states[i]
		if not st["active"]:
			chosen = i
			break
		active_count += 1
		var ratio: float = st["t"] / maxf(float(st["duration"]), 0.001)
		var score := float(st["priority"]) * 10.0 + ratio * 10.0
		if score < worst_score:
			worst_score = score
			chosen = i
	if chosen < 16 and active_count > 22:
		# plenty of free feedback slots; keep it simple
		pass
	var node := _flares[chosen]
	var texture := _glow_tex
	if kind == "cross" and ResourceLoader.exists("res://art/vfx/flare_cross.png"):
		texture = load("res://art/vfx/flare_cross.png")
	var mat: ShaderMaterial = node.material_override
	mat.set_shader_parameter("tex", texture)
	mat.set_shader_parameter("tint", color)
	mat.set_shader_parameter("opacity", 1.0)
	node.position = pos
	energy *= 0.55
	size *= 0.86
	node.scale = Vector3.ONE * size * 0.55
	node.visible = true
	var st := _flare_states[chosen]
	st["active"] = true
	st["t"] = 0.0
	st["duration"] = maxf(duration, 0.02)
	st["size"] = size
	st["energy"] = energy
	st["priority"] = priority
	st["pos"] = pos


func tracer(from: Vector3, to: Vector3, color: Color, width: float = 0.08, duration: float = 0.14,
		priority: int = 1, intensity: float = 3.2) -> void:
	var delta := to - from
	var length := delta.length()
	if length < 0.02:
		return
	var chosen := -1
	var worst_score := INF
	for i in _tracers.size():
		var st: Dictionary = _tracer_states[i]
		if not st["active"]:
			chosen = i
			break
		var ratio: float = st["t"] / maxf(float(st["duration"]), 0.001)
		var score := float(st["priority"]) * 10.0 + ratio * 10.0
		if score < worst_score:
			worst_score = score
			chosen = i
	var node := _tracers[chosen]
	var mat: ShaderMaterial = node.material_override
	mat.set_shader_parameter("glow_color", color)
	intensity *= 0.62
	mat.set_shader_parameter("intensity", intensity)
	mat.set_shader_parameter("fade", 1.0)
	node.position = (from + to) * 0.5
	node.basis = VfxGeometry.align_y_basis(delta)
	node.scale = Vector3(width, length, width)
	node.visible = true
	var st := _tracer_states[chosen]
	st["active"] = true
	st["t"] = 0.0
	st["duration"] = maxf(duration, 0.02)
	st["priority"] = priority
	st["intensity"] = intensity


func tracer_bullet(from: Vector3, to: Vector3, color: Color, width: float = 0.075, priority: int = 1) -> void:
	tracer(from, to, color, width, 0.075, priority, 4.6)
	tracer(from, to, color.lightened(0.55), width * 0.4, 0.14, priority, 6.0)


func shockwave(pos: Vector3, color: Color, radius: float = 2.0, duration: float = 0.34,
		priority: int = 1, thickness: float = 1.0, vertical: bool = false) -> void:
	var chosen := -1
	var worst_score := INF
	for i in _rings.size():
		var st: Dictionary = _ring_states[i]
		if not st["active"]:
			chosen = i
			break
		var ratio: float = st["t"] / maxf(float(st["duration"]), 0.001)
		var score := float(st["priority"]) * 10.0 + ratio * 10.0
		if score < worst_score:
			worst_score = score
			chosen = i
	var node := _rings[chosen]
	var mat: ShaderMaterial = node.material_override
	mat.set_shader_parameter("glow_color", color)
	mat.set_shader_parameter("intensity", 3.0)
	mat.set_shader_parameter("fade", 1.0)
	node.position = pos + Vector3(0, 0.09, 0)
	node.rotation = Vector3.ZERO
	if vertical:
		node.rotation.x = PI * 0.5
	node.basis = Basis.from_scale(Vector3.ONE * maxf(radius * 0.15, 0.2)) * node.basis
	node.scale = Vector3.ONE * maxf(radius * 0.15, 0.2)
	node.visible = true
	var st := _ring_states[chosen]
	st["active"] = true
	st["t"] = 0.0
	st["duration"] = maxf(duration, 0.03)
	st["radius"] = radius
	st["priority"] = priority
	st["pos"] = pos + Vector3(0, 0.09, 0)
	st["thickness"] = thickness
	st["vertical"] = vertical


func _ribbon_mesh(radius: float, width: float, angle: float, segments: int = 34) -> ArrayMesh:
	var key := "%.3f|%.3f|%.1f|%d" % [radius, width, angle, segments]
	if not _mesh_cache.has(key):
		_mesh_cache[key] = VfxGeometry.arc_ribbon(radius, width, angle, segments)
	return _mesh_cache[key]


func slash_arc(origin: Vector3, dir: Vector3, radius: float, width: float, angle_deg: float,
		color: Color, accent: Color, tilt: float = 0.0, mirror: bool = false,
		duration: float = 0.3, height: float = 1.05, priority: int = 1, sweep_start: float = 0.0) -> void:
	var chosen := -1
	var worst_score := INF
	for i in _ribbons.size():
		var st: Dictionary = _ribbon_states[i]
		if not st["active"]:
			chosen = i
			break
		var ratio: float = st["t"] / maxf(float(st["duration"]), 0.001)
		var score := float(st["priority"]) * 10.0 + ratio * 10.0
		if score < worst_score:
			worst_score = score
			chosen = i
	var pivot := _ribbons[chosen]
	var mesh_node: MeshInstance3D = pivot.get_child(0)
	mesh_node.mesh = _ribbon_mesh(radius, width, angle_deg)
	var mat: ShaderMaterial = mesh_node.material_override
	mat.set_shader_parameter("core_color", color.lerp(Color.WHITE, 0.55))
	mat.set_shader_parameter("edge_color", accent if accent != null else color)
	mat.set_shader_parameter("reveal", 0.0)
	mat.set_shader_parameter("fade", 1.0)
	mat.set_shader_parameter("intensity", 1.55)
	mat.set_shader_parameter("seed", randf() * 10.0)
	mat.set_shader_parameter("softness", 1.8)
	var basis := VfxGeometry.facing_basis(dir)
	basis = basis.rotated(basis.x, tilt)
	if mirror:
		basis = basis * Basis.from_scale(Vector3(-1, 1, 1))
	pivot.transform = Transform3D(basis, origin + Vector3(0, height, 0))
	pivot.visible = true
	var st := _ribbon_states[chosen]
	st["active"] = true
	st["t"] = 0.0
	st["duration"] = maxf(duration, 0.05)
	st["priority"] = priority
	st["reveal"] = clampf(0.22 + sweep_start, 0.05, 1.0)


func ring_arc(origin: Vector3, radius: float, width: float, color: Color, accent: Color,
		angle_deg: float = 360.0, duration: float = 0.32, tilt: float = 0.0, priority: int = 1, height: float = 1.0) -> void:
	slash_arc(origin, Vector3.FORWARD, radius, width, angle_deg, color, accent, tilt, false, duration, height, priority)


# ─── Particle and debris emission ───────────────────────────────────────────
func emit_particles(kind: String, pos: Vector3, color: Color, direction: Vector3 = Vector3.UP,
		count_scale: float = 1.0, speed_scale: float = 1.0, size_scale: float = 1.0,
		spread: float = -1.0, gravity_scale: float = 1.0) -> void:
	if not _particle_pools.has(kind):
		return
	var pool: Array = _particle_pools[kind]
	var def: Dictionary = PARTICLE_DEFS[kind]
	var cursor: int = (_particle_cursor[kind] + 1) % pool.size()
	_particle_cursor[kind] = cursor
	var node: GPUParticles3D = pool[cursor]
	var pm: ParticleProcessMaterial = node.process_material
	var dir := direction
	if dir.length_squared() < 0.001:
		dir = Vector3.UP
	pm.direction = dir.normalized()
	pm.spread = spread if spread >= 0.0 else float(def["spread"])
	pm.color = color
	pm.gravity = (def["gravity"] as Vector3) * gravity_scale
	pm.initial_velocity_min = float(def["speed"]) * 0.35 * speed_scale
	pm.initial_velocity_max = float(def["speed"]) * speed_scale
	var s := maxf(size_scale, 0.1)
	pm.scale_min = float(def["scale_min"]) * s
	pm.scale_max = float(def["scale_max"]) * s
	node.amount = maxi(2, int(round(float(def["amount"]) * _particle_scale() * count_scale)))
	node.lifetime = float(def["lifetime"]) * (0.9 + randf() * 0.25)
	node.position = pos
	node.emitting = false
	node.restart()
	node.emitting = true


func emit_sparks(pos: Vector3, color: Color, direction: Vector3 = Vector3.UP, count_scale: float = 1.0, speed_scale: float = 1.0) -> void:
	emit_particles("spark", pos, color.lerp(Color.WHITE, 0.35), direction, count_scale, speed_scale)


func emit_embers(pos: Vector3, color: Color, count_scale: float = 1.0) -> void:
	emit_particles("ember", pos, color, Vector3.UP, count_scale, 1.0, 1.0, 80.0)


func emit_smoke(pos: Vector3, color: Color, count_scale: float = 1.0, size_scale: float = 1.0) -> void:
	emit_particles("smoke", pos, color, Vector3.UP, count_scale, 1.0, size_scale)


func emit_dust(pos: Vector3, color: Color, count_scale: float = 1.0) -> void:
	emit_particles("dust", pos, color, Vector3.UP, count_scale, 1.0, 1.0, 86.0)


func emit_motes(pos: Vector3, color: Color, count_scale: float = 1.0) -> void:
	emit_particles("mote", pos, color, Vector3.UP, count_scale, 1.0)


func emit_shells(pos: Vector3, aim_dir: Vector3, force: float = 1.0) -> void:
	var right := aim_dir.cross(Vector3.UP).normalized()
	for i in 2:
		var node_idx := _next_debris()
		var vel := aim_dir * randf_range(0.6, 1.6) + right * randf_range(2.2, 3.9) * force
		vel += Vector3.UP * randf_range(2.5, 4.1)
		_spawn_debris(node_idx, "shell", pos + right * randf_range(-0.15, 0.15),
			vel, Vector3(randf_range(-16, 16), randf_range(8, 18), randf_range(-14, 14)),
			2.6, 1.0, Color(1.0, 0.7, 0.3))


func emit_rocks(pos: Vector3, direction: Vector3, color: Color, count: int = 8, force: float = 1.0) -> void:
	var flat_dir := Vector3(direction.x, 0.0, direction.z)
	if flat_dir.length_squared() < 0.001:
		flat_dir = Vector3.BACK
	flat_dir = flat_dir.normalized()
	var right := flat_dir.cross(Vector3.UP).normalized()
	for i in count:
		var node_idx := _next_debris()
		var vel := flat_dir * randf_range(1.5, 6.0) * force + right * randf_range(-3.5, 3.5) * force
		vel += Vector3.UP * randf_range(4.0, 8.2) * force
		_spawn_debris(node_idx, "rock", pos + Vector3(randf_range(-0.4, 0.4), 0.12, randf_range(-0.4, 0.4)),
			vel, Vector3(randf_range(-10, 10), randf_range(-9, 9), randf_range(-12, 12)),
			2.3, randf_range(0.75, 1.45), color)


func _next_debris() -> int:
	for i in _debris.size():
		if not bool(_debris_states[i]["active"]):
			return i
	var chosen := 0
	var oldest := -1.0
	for i in _debris.size():
		var st: Dictionary = _debris_states[i]
		var used: float = float(st["t"]) / maxf(float(st["life"]), 0.001)
		if used > oldest:
			oldest = used
			chosen = i
	return chosen


func _spawn_debris(idx: int, kind: String, pos: Vector3, vel: Vector3, angvel: Vector3,
		life: float, size: float, color: Color) -> void:
	var node := _debris[idx]
	node.mesh = _shell_mesh if kind == "shell" else _debris_meshes[randi_range(0, 2)]
	node.material_override = _shell_material if kind == "shell" else _rock_material
	node.position = pos
	node.rotation = Vector3(randf_range(0, TAU), randf_range(0, TAU), randf_range(0, TAU))
	node.scale = Vector3.ONE * size
	node.visible = true
	var st: Dictionary = _debris_states[idx]
	st["active"] = true
	st["kind"] = kind
	st["pos"] = pos
	st["vel"] = vel
	st["angvel"] = angvel
	st["t"] = 0.0
	st["life"] = life
	st["bounces"] = 0
	st["size"] = size
	st["color"] = color


func on_hit_feedback(hit: HitEvent, color: Color, accent: Color) -> void:
	## Composite hit response driven by the unified HitEvent.
	var lvl: int = hit.hit_level
	var pos: Vector3 = hit.hit_position
	var dir: Vector3 = hit.hit_direction
	if dir.length_squared() < 0.001:
		dir = Vector3.UP
	var q := _particle_scale()
	var flare_size := float([0.72, 1.75, 2.25, 1.1, 3.3][lvl])
	var flare_time := float([0.11, 0.2, 0.26, 0.16, 0.42][lvl])
	var flare_energy := float([2.5, 4.5, 5.2, 3.0, 7.0][lvl])
	spawn_flare(pos, accent.lerp(Color.WHITE, 0.45), flare_size, flare_time, flare_energy, lvl, "cross" if lvl in [HEAVY_LEVEL, BREAK_LEVEL, FINISHER_LEVEL] else "glow")
	if lvl >= HEAVY_LEVEL:
		spawn_flare(pos, color, flare_size * 1.9, flare_time * 1.35, flare_energy * 0.32, lvl, "glow")
	var light_energy := float([1.5, 3.5, 4.2, 2.3, 6.0][lvl])
	flash_light(pos, color, light_energy, 4.0 + lvl * 0.8, 0.16 + lvl * 0.035, lvl)
	emit_sparks(pos, accent, dir + Vector3.UP * 0.45, float([0.4, 1.0, 1.35, 0.85, 2.1][lvl]), 1.0 + 0.15 * lvl)
	if lvl >= HEAVY_LEVEL:
		emit_smoke(pos, Color(0.26, 0.29, 0.36), 0.35 + lvl * 0.1, 0.6 + lvl * 0.12)
		emit_embers(pos, accent, 0.35 + lvl * 0.16)
	if lvl >= BREAK_LEVEL:
		shockwave(Vector3(pos.x, 0.02, pos.z), color, 2.1 + lvl * 0.5, 0.22 + lvl * 0.045, lvl)
	if lvl == BREAK_LEVEL or lvl == FINISHER_LEVEL:
		emit_rocks(Vector3(pos.x, 0.1, pos.z), dir, color, 4 + lvl * 2, 0.75 + lvl * 0.13)


const HEAVY_LEVEL := GameConstants.HitLevel.HEAVY
const BREAK_LEVEL := GameConstants.HitLevel.BREAK
const FINISHER_LEVEL := GameConstants.HitLevel.FINISHER


func emit_explosion(pos: Vector3, color: Color, accent: Color, radius: float = 3.0, big: bool = false, priority: int = 2) -> void:
	var s := maxf(radius / 3.2, 0.55)
	spawn_flare(pos + Vector3(0, 0.5, 0), accent.lerp(Color.WHITE, 0.4), 3.1 * s, 0.24 + (0.12 if big else 0.0), 6.0, priority, "cross")
	spawn_flare(pos + Vector3(0, 0.7, 0), color, 5.4 * s, 0.42, 3.4, priority, "glow")
	flash_light(pos + Vector3(0, 0.6, 0), color, 4.2 + (1.5 if big else 0.0), 6.0 + radius, 0.24 + (0.14 if big else 0.0), priority)
	shockwave(Vector3(pos.x, 0.02, pos.z), color, radius * 1.15, 0.34 + (0.1 if big else 0.0), priority, 1.0)
	if big:
		shockwave(Vector3(pos.x, 0.02, pos.z), accent, radius * 1.6, 0.52, priority, 0.75)
	emit_sparks(pos + Vector3(0, 0.35, 0), accent, Vector3.UP, 1.4 * s + (0.7 if big else 0.0), 1.25)
	emit_embers(pos + Vector3(0, 0.4, 0), color, 0.9 * s + (0.5 if big else 0.0))
	emit_smoke(pos + Vector3(0, 0.5, 0), Color(0.24, 0.24, 0.29), 0.55 * s + (0.35 if big else 0.0), 0.8 * s + (0.35 if big else 0.0))
	emit_dust(Vector3(pos.x, 0.08, pos.z), Color(0.3, 0.28, 0.3), 0.6 * s)
	emit_rocks(Vector3(pos.x, 0.1, pos.z), Vector3.UP, color, int(round((8 + (5 if big else 0)) * s)), 0.9 + (0.35 if big else 0.0))
	# Delayed fireballs and rolling fire for a 5-layer arc: ignition → core → smoke → cooling embers.
	delayed_call(0.05, func() -> void:
		spawn_flare(pos + Vector3(randf_range(-0.5, 0.5) * s, 0.45 + randf_range(0, 0.6), randf_range(-0.5, 0.5) * s),
			color, 2.0 * s, 0.32, 3.8, priority, "glow"))
	delayed_call(0.12, func() -> void:
		emit_smoke(pos + Vector3(0, 0.8, 0), Color(0.18, 0.18, 0.22), 0.45 * s, 1.1 * s)
		emit_embers(pos + Vector3(0, 0.4, 0), color, 0.45 * s))
	if big:
		delayed_call(0.18, func() -> void:
			spawn_flare(pos + Vector3(0, 0.45, 0), color.lightened(0.2), 7.0 * s, 0.45, 3.2, priority, "glow"))


func delayed_call(delay: float, callable: Callable) -> void:
	if delay <= 0.0:
		callable.call()
		return
	_delayed.append({"t": delay, "fn": callable})


# ─── Frame updates ──────────────────────────────────────────────────────────
func _process(delta: float) -> void:
	_update_delayed(delta)
	_update_lights(delta)
	_update_flares(delta)
	_update_tracers(delta)
	_update_rings(delta)
	_update_ribbons(delta)
	_update_ghosts(delta)


func _update_ghosts(delta: float) -> void:
	for i in _ghosts.size():
		var st: Dictionary = _ghost_states[i]
		if not st["active"]:
			continue
		st["t"] = float(st["t"]) + delta
		var duration: float = st["duration"]
		if float(st["t"]) >= duration:
			st["active"] = false
			_ghosts[i].visible = false
			continue
		var k := float(st["t"]) / duration
		var mat: ShaderMaterial = (_ghosts[i].get_child(0) as MeshInstance3D).material_override
		mat.set_shader_parameter("progress", k)


func _update_delayed(delta: float) -> void:
	if _delayed.is_empty():
		return
	var i := _delayed.size() - 1
	while i >= 0:
		_delayed[i]["t"] = float(_delayed[i]["t"]) - delta
		if float(_delayed[i]["t"]) <= 0.0:
			var fn: Callable = _delayed[i]["fn"]
			_delayed.remove_at(i)
			if fn.is_valid():
				fn.call()
		i -= 1


func _update_lights(delta: float) -> void:
	for i in _lights.size():
		var st: Dictionary = _light_states[i]
		if not st["active"]:
			continue
		st["t"] = float(st["t"]) + delta
		var t: float = st["t"]
		var dur: float = st["duration"]
		if t >= dur:
			st["active"] = false
			_lights[i].light_energy = 0.0
			_lights[i].visible = false
			continue
		var k := 1.0 - t / dur
		_lights[i].light_energy = float(st["energy"]) * (k * k * 0.75 + k * 0.25)


func _update_flares(delta: float) -> void:
	for i in _flares.size():
		var st: Dictionary = _flare_states[i]
		if not st["active"]:
			continue
		st["t"] = float(st["t"]) + delta
		var t: float = st["t"]
		var dur: float = st["duration"]
		if t >= dur:
			st["active"] = false
			_flares[i].visible = false
			continue
		var k := t / dur
		var env := (1.0 - k) * (1.0 - k)
		var node := _flares[i]
		node.position = st["pos"]
		node.scale = Vector3.ONE * float(st["size"]) * (0.55 + 0.55 * k)
		var mat: ShaderMaterial = node.material_override
		mat.set_shader_parameter("energy", float(st["energy"]) * env)
		mat.set_shader_parameter("opacity", clampf(env * 1.5, 0.0, 1.0))


func _update_tracers(delta: float) -> void:
	for i in _tracers.size():
		var st: Dictionary = _tracer_states[i]
		if not st["active"]:
			continue
		st["t"] = float(st["t"]) + delta
		var t: float = st["t"]
		var dur: float = st["duration"]
		if t >= dur:
			st["active"] = false
			_tracers[i].visible = false
			continue
		var mat: ShaderMaterial = _tracers[i].material_override
		var k := 1.0 - t / dur
		mat.set_shader_parameter("fade", k)
		mat.set_shader_parameter("intensity", float(st["intensity"]) * (0.4 + 0.6 * k))


func _update_rings(delta: float) -> void:
	for i in _rings.size():
		var st: Dictionary = _ring_states[i]
		if not st["active"]:
			continue
		st["t"] = float(st["t"]) + delta
		var t: float = st["t"]
		var dur: float = st["duration"]
		if t >= dur:
			st["active"] = false
			_rings[i].visible = false
			continue
		var k := t / dur
		var eased := 1.0 - pow(1.0 - k, 3.0)
		var node := _rings[i]
		var scale_value := maxf(float(st["radius"]) * (0.15 + 0.85 * eased), 0.2)
		node.scale = Vector3.ONE * scale_value
		node.position = st["pos"]
		if st["vertical"]:
			node.rotation = Vector3(PI * 0.5, 0, 0)
		var mat: ShaderMaterial = node.material_override
		mat.set_shader_parameter("fade", (1.0 - k) * (1.0 - k))
		mat.set_shader_parameter("intensity", 1.35 + 0.9 * (1.0 - k))


func _update_ribbons(delta: float) -> void:
	for i in _ribbons.size():
		var st: Dictionary = _ribbon_states[i]
		if not st["active"]:
			continue
		st["t"] = float(st["t"]) + delta
		var t: float = st["t"]
		var dur: float = st["duration"]
		if t >= dur:
			st["active"] = false
			_ribbons[i].visible = false
			continue
		var k := t / dur
		var mesh_node: MeshInstance3D = _ribbons[i].get_child(0)
		var mat: ShaderMaterial = mesh_node.material_override
		var reveal_t := minf(k / 0.34, 1.0)
		mat.set_shader_parameter("reveal", lerpf(float(st["reveal"]) - 0.22, 1.0, 1.0 - pow(1.0 - reveal_t, 2.0)))
		var fade_value := 1.0 - smoothstep(0.38, 1.0, k)
		mat.set_shader_parameter("fade", fade_value)
		mat.set_shader_parameter("intensity", 1.55 * (0.45 + 0.55 * fade_value))


func _physics_process(delta: float) -> void:
	_update_debris(delta)


func _update_debris(delta: float) -> void:
	if delta <= 0.0:
		return
	for i in _debris.size():
		var st: Dictionary = _debris_states[i]
		if not st["active"]:
			continue
		st["t"] = float(st["t"]) + delta
		var t: float = st["t"]
		var life: float = st["life"]
		if t >= life:
			st["active"] = false
			_debris[i].visible = false
			continue
		var pos: Vector3 = st["pos"]
		var vel: Vector3 = st["vel"]
		vel.y -= 24.0 * delta
		pos += vel * delta
		var rest_y := 0.07 * float(st["size"]) + 0.025
		if pos.y <= rest_y:
			pos.y = rest_y
			if vel.y < -1.5 and int(st["bounces"]) < 2:
				var bounce := -vel.y * (0.36 if st["kind"] == "rock" else 0.46)
				vel.y = bounce
				vel.x *= 0.72
				vel.z *= 0.72
				st["bounces"] = int(st["bounces"]) + 1
				st["angvel"] = (st["angvel"] as Vector3) * 0.65
				# Secondary sparks right at the bounce point — a tiny, readable
				# reward for the physics interaction.
				if bounce > 0.7:
					emit_particles("spark", pos, (st["color"] as Color).lerp(Color.WHITE, 0.4),
						Vector3.UP, 0.24, 0.55, 0.55, 90.0, 1.3)
			else:
				vel.x *= 0.83
				vel.z *= 0.83
				vel.y = 0.0
				st["angvel"] = (st["angvel"] as Vector3) * 0.85
		st["pos"] = pos
		st["vel"] = vel
		var node := _debris[i]
		node.position = pos
		var ang: Vector3 = st["angvel"]
		if ang.length_squared() > 0.0002:
			node.rotate_x(ang.x * delta)
			node.rotate_y(ang.y * delta)
			node.rotate_z(ang.z * delta)
		var left := life - t
		if left < 0.25:
			node.scale = Vector3.ONE * float(st["size"]) * clampf(left / 0.25, 0.0, 1.0)


# ─── Warm-up / cleanup ──────────────────────────────────────────────────────
func warm_up_shaders() -> void:
	## Instantiates every pooled visual once at an off-screen location during
	## Loading so Forward+ pipelines are compiled before the first kill. This
	## uses the very same nodes/materials as combat; no separate fake shaders.
	var far := Vector3(0, -60, -200)
	slash_arc(far, Vector3.FORWARD, 2.5, 0.8, 130.0, Color(0.5, 0.85, 1.0), Color(0.9, 0.98, 1.0), 0.1, false, 0.05, 0.0)
	shockwave(far, Color(1.0, 0.6, 0.3), 3.0, 0.05)
	tracer(far, far + Vector3(0, 2, -3), Color(1.0, 0.7, 0.35), 0.1, 0.05)
	spawn_flare(far, Color(1.0, 0.7, 0.4), 1.2, 0.05, 2.0, 0, "cross")
	flash_light(far, Color(1.0, 0.7, 0.4), 0.5, 3.0, 0.06, 0)
	for kind in PARTICLE_DEFS.keys():
		var pool: Array = _particle_pools[kind]
		var node: GPUParticles3D = pool[0]
		node.amount = maxi(2, int(int(PARTICLE_DEFS[kind]["amount"]) * _particle_scale()))
		node.position = far
		node.restart()
		node.emitting = true
	emit_explosion(far, Color(1.0, 0.55, 0.3), Color(1.0, 0.86, 0.6), 2.5, false, 0)
	for kind in ["smoke", "dust", "spark", "ember", "mote"]:
		emit_particles(kind, far, Color(0.8, 0.75, 0.7), Vector3.UP, 0.1, 0.4)
	# Extra shader variants: additive smoke is used by dust, particle_add covers both.
	# The post-processing shader is compiled by setting every uniform once.
	PostProcessDirector.request_chromatic(0.2, 0.02, 0)
	PostProcessDirector.request_radial_blur(0.2, 0.02, 0)
	PostProcessDirector.request_heat(0.2, 0.02, 0)
	PostProcessDirector.request_impact(1, 0, true)
	PostProcessDirector.request_ultimate_visual("sword", Color(0.47, 0.86, 1.0), 0.02)
	PostProcessDirector.request_ultimate_visual("gun", Color(1.0, 0.69, 0.28), 0.02)
	PostProcessDirector.request_ultimate_visual("fist", Color(1.0, 0.42, 0.22), 0.02)
	# Decal projection pipelines: compile every texture now, then return the
	# off-screen marks so the real battlefield starts empty.
	for kind in ["crack_blue", "crack_orange", "scorch", "slash", "ring", "sword_lines"]:
		DecalManager.spawn(kind, far, 0.0, 2.2, Color(0.55, 0.86, 1.0), 1, 2.0, 1.0, 3.0)
	DecalManager.clear_all()


func clear_all() -> void:
	_delayed.clear()
	for i in _light_states.size():
		_light_states[i]["active"] = false
		_lights[i].light_energy = 0.0
		_lights[i].visible = false
	for i in _flare_states.size():
		_flare_states[i]["active"] = false
		_flares[i].visible = false
	for i in _tracer_states.size():
		_tracer_states[i]["active"] = false
		_tracers[i].visible = false
	for i in _ring_states.size():
		_ring_states[i]["active"] = false
		_rings[i].visible = false
	for i in _ribbon_states.size():
		_ribbon_states[i]["active"] = false
		_ribbons[i].visible = false
	for i in _debris_states.size():
		_debris_states[i]["active"] = false
		_debris[i].visible = false
	for i in _ghosts.size():
		_ghost_states[i]["active"] = false
		_ghosts[i].visible = false
	for kind in _particle_pools.keys():
		for node in _particle_pools[kind]:
			node.emitting = false
			node.position = Vector3(0, -40, 0)


func active_counts() -> Dictionary:
	var d := {"lights": 0, "flares": 0, "tracers": 0, "rings": 0, "ribbons": 0, "debris": 0, "delayed": _delayed.size()}
	for st in _light_states:
		if st["active"]:
			d["lights"] += 1
	for st in _flare_states:
		if st["active"]:
			d["flares"] += 1
	for st in _tracer_states:
		if st["active"]:
			d["tracers"] += 1
	for st in _ring_states:
		if st["active"]:
			d["rings"] += 1
	for st in _ribbon_states:
		if st["active"]:
			d["ribbons"] += 1
	for st in _debris_states:
		if st["active"]:
			d["debris"] += 1
	return d

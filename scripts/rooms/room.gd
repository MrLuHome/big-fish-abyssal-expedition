class_name Room
extends Node3D
## Builds one themed combat arena, spawns its encounter, owns the camera rig and
## counts deaths by unique enemy id. Room-clear transitions fire exactly once.
## Persistent decals / VFX are cleared by Main at room swap.

signal cleared(is_boss_room: bool)
signal portal_entered

const SPAWN_POINT := Vector3(0.0, 0.0, 4.1)
const PORTAL_POINT := Vector3(0.0, 0.0, -3.8)
const FLOOR_SIZE := Vector2(31.0, 23.0)

var room_index := 0
var room_def: Dictionary = {}
var is_boss_room := false
var camera_rig: CameraRig
var portal_active := false
var near_portal := false
var cleared_flag := false
var _world: Node3D
var _environment: Environment
var _sun: DirectionalLight3D
var _ambient_lights: Array[Dictionary] = []
var _portal_node: Node3D
var _portal_light: OmniLight3D
var _portal_rings: Array[MeshInstance3D] = []
var _portal_label: Label3D
var _portal_entered := false
var _alive_ids: Dictionary = {}
var _enemies: Array[Enemy] = []
var _next_enemy_id := 1
var _rng := RandomNumberGenerator.new()
var _rune_ring: MeshInstance3D
var _built := false
var _player_interact_connected := false


func begin(index: int, def: Dictionary, player: Node3D) -> void:
	room_index = index
	room_def = def
	is_boss_room = bool(def.get("boss", false))
	_rng.seed = int(GameManager.rng.randi())
	_build_arena()
	_build_environment()
	camera_rig = CameraRig.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)
	player.prepare_room(SPAWN_POINT)
	if is_boss_room:
		# Wider, mildly forward-biased framing keeps both the player and the
		# towering boss (plus its full crown) visible behind the boss HUD bar.
		camera_rig.follow_offset = Vector3(0.0, 11.3, 8.4)
		camera_rig.base_fov = 55.0
		camera_rig.camera.fov = 55.0
		camera_rig.focus_bias = Vector3(0.0, 0.15, -2.15)
		camera_rig.lookahead_enabled = true
	camera_rig.set_target(player)
	if player.has_signal("interact_pressed") and not _player_interact_connected:
		player.interact_pressed.connect(_on_player_interact)
		_player_interact_connected = true
	_spawn_encounter()
	_built = true
	GameManager.notify(str(def.get("intro", def.get("name", ""))), def.get("accent", Color(0.6, 0.85, 1.0)))
	AudioManager.play_sfx("wave_start", -6.0)


func _exit_tree() -> void:
	var player: Node = GameManager.player
	if player != null and is_instance_valid(player) and _player_interact_connected:
		if player.has_signal("interact_pressed") and player.interact_pressed.is_connected(_on_player_interact):
			player.interact_pressed.disconnect(_on_player_interact)
		_player_interact_connected = false


# ─── Static materials ───────────────────────────────────────────────────────
func _stone_material(tile_x: float, tile_y: float, tint: Color = Color.WHITE) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://art/environments/stone_wall_albedo.png")
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = load("res://art/environments/stone_wall_normal.png")
	m.normal_scale = 0.9
	m.roughness = 0.78
	m.metallic = 0.08
	m.metallic_specular = 0.55
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(tile_x, tile_y, tile_x)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


func _mesh_node(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material, _name: String = "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if _name != "":
		mi.name = _name
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _box_mesh(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


func _build_lighting_materials() -> Dictionary:
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_texture = load("res://art/environments/basalt_albedo.png")
	floor_mat.normal_enabled = true
	floor_mat.normal_texture = load("res://art/environments/basalt_normal.png")
	floor_mat.normal_scale = 0.88
	floor_mat.roughness = 1.0
	floor_mat.roughness_texture = load("res://art/environments/basalt_roughness.png")
	floor_mat.metallic = 0.16
	floor_mat.metallic_specular = 0.82
	floor_mat.uv1_scale = Vector3(3.45, 2.55, 1.0)
	floor_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	floor_mat.albedo_color = Color(1.35, 1.42, 1.6)
	return {"floor": floor_mat, "abyss": _make_dark_material()}


func _make_dark_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.012, 0.016, 0.025)
	m.roughness = 0.92
	m.metallic = 0.05
	return m


func _ink_material(accent: Color, energy: float = 0.9) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/ink_body.gdshader")
	m.set_shader_parameter("body_color", Color(0.01, 0.013, 0.02))
	m.set_shader_parameter("rim_color", accent)
	m.set_shader_parameter("rim_energy", energy)
	m.set_shader_parameter("rim_power", 2.2)
	return m


func _build_arena() -> void:
	_world = Node3D.new()
	_world.name = "Arena"
	add_child(_world)
	var accent: Color = room_def.get("accent", Color(0.47, 0.86, 1.0))
	var mats := _build_lighting_materials()
	# Floor
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = FLOOR_SIZE
	_mesh_node(_world, floor_mesh, Vector3(0, 0, 0), mats["floor"], "BasaltFloor")
	# Underlay so gaps and the far horizon never show raw clear colour.
	var under := PlaneMesh.new()
	under.size = Vector2(90, 80)
	_mesh_node(_world, under, Vector3(0, -0.16, -10), mats["abyss"], "AbyssGround")
	# Outer rim slabs
	var rim_mat := _stone_material(2.6, 1.1, Color(0.8, 0.88, 1.0))
	var hx := GameConstants.ROOM_HALF_EXTENTS.x
	var hz := GameConstants.ROOM_HALF_EXTENTS.y
	_mesh_node(_world, _box_mesh(Vector3(FLOOR_SIZE.x + 2.4, 1.0, 1.25)), Vector3(0, 0.05, -hz - 0.95), rim_mat, "FarParapet")
	_mesh_node(_world, _box_mesh(Vector3(1.2, 0.75, FLOOR_SIZE.y)), Vector3(-hx - 0.9, -0.05, 0), rim_mat, "LeftParapet")
	_mesh_node(_world, _box_mesh(Vector3(1.2, 0.75, FLOOR_SIZE.y)), Vector3(hx + 0.9, -0.05, 0), rim_mat, "RightParapet")
	_mesh_node(_world, _box_mesh(Vector3(FLOOR_SIZE.x + 2.4, 0.26, 0.9)), Vector3(0, -0.08, hz + 0.72), rim_mat, "NearCurb")
	# Corner plinths and edge pillars (outside the playable rectangle).
	var pillar_positions := [
		Vector3(-11.9, 0, -8.05), Vector3(-5.8, 0, -8.55), Vector3(5.8, 0, -8.55), Vector3(11.9, 0, -8.05),
		Vector3(-12.5, 0, -3.9), Vector3(-12.5, 0, 2.0), Vector3(12.5, 0, -3.9), Vector3(12.5, 0, 2.0),
	]
	var pillar_heights := [5.2, 3.6, 4.6, 5.7, 4.3, 3.3, 5.0, 3.9]
	var pillar_mat := _stone_material(1.35, 1.4, Color(0.72, 0.79, 0.93))
	var cap_mat := _stone_material(1.6, 0.45, Color(0.92, 0.92, 1.0))
	for i in pillar_positions.size():
		var pos: Vector3 = pillar_positions[i]
		var h: float = pillar_heights[i]
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.5
		cyl.bottom_radius = 0.64
		cyl.height = h
		cyl.radial_segments = 12
		cyl.rings = 3
		_mesh_node(_world, cyl, pos + Vector3(0, h * 0.5, 0), pillar_mat, "Pillar%d" % i)
		_mesh_node(_world, _box_mesh(Vector3(1.55, 0.36, 1.55)), pos + Vector3(0, h + 0.14, 0), cap_mat)
		_mesh_node(_world, _box_mesh(Vector3(1.7, 0.3, 1.7)), pos + Vector3(0, 0.15, 0), cap_mat)
		if i in [0, 3, 4, 6]:
			# Emissive basalt vein band just under the capital.
			var band := TorusMesh.new()
			band.inner_radius = 0.53
			band.outer_radius = 0.62
			band.rings = 22
			band.ring_segments = 6
			var band_mat := ShaderMaterial.new()
			band_mat.shader = load("res://shaders/flat_glow.gdshader")
			band_mat.set_shader_parameter("glow_color", accent)
			band_mat.set_shader_parameter("intensity", 1.4)
			band_mat.set_shader_parameter("fade", 0.42)
			_mesh_node(_world, band, pos + Vector3(0, h - 0.38, 0), band_mat)
	# Three static accent lights at pillars so the scene reads without VFX.
	var light_positions := [Vector3(-11.0, 3.0, -5.5), Vector3(11.0, 3.2, -5.0), Vector3(0.0, 2.7, -8.2)]
	for i in light_positions.size():
		var l := OmniLight3D.new()
		l.position = light_positions[i]
		l.light_color = accent.lerp(Color(0.55, 0.65, 1.0), 0.35)
		l.light_energy = 1.25 if i == 2 else 0.95
		l.omni_range = 8.5
		l.omni_attenuation = 1.15
		l.shadow_enabled = false
		add_child(l)
		_ambient_lights.append({"light": l, "base": l.light_energy, "phase": float(i) * 1.9 + 0.3})
	# Entirely decorative rubble: pushed to the edges, never inside hit zones.
	var rock_mat := _ink_material(accent.lerp(Color(0.8, 0.86, 0.96), 0.4), 0.55)
	for i in 16:
		var a := _rng.randf_range(0.0, TAU)
		var rx := _rng.randf_range(10.5, 12.1) * (1.0 if i % 2 == 0 else -1.0)
		var rz := _rng.randf_range(-7.2, 5.5)
		if i < 6:
			rx = _rng.randf_range(-10.5, 10.5)
			rz = _rng.randf_range(-8.8, -8.25)
		var rock := BoxMesh.new()
		rock.size = Vector3(_rng.randf_range(0.4, 1.1), _rng.randf_range(0.24, 0.62), _rng.randf_range(0.35, 0.8))
		var rn := _mesh_node(_world, rock, Vector3(rx, 0.2 + rock.size.y * 0.3, rz), rock_mat)
		rn.rotation = Vector3(_rng.randf_range(-0.35, 0.35), _rng.randf_range(0.0, TAU), _rng.randf_range(-0.3, 0.3))
	# Distant abyssal spires / floating monoliths for depth behind the volumetric fog.
	var spire_mat := _ink_material(accent, 0.7)
	var heights := [17.0, 24.0, 12.0, 28.0, 19.0, 15.0]
	var xs := [-15.0, -7.5, 0.5, 8.5, 15.5, -22.0]
	var zs := [-19.0, -28.0, -24.0, -31.0, -21.0, -35.0]
	for i in heights.size():
		var c := CylinderMesh.new()
		c.top_radius = 0.4
		c.bottom_radius = 2.2 + (i % 3) * 0.6
		c.height = heights[i]
		c.radial_segments = 7
		c.rings = 2
		var sp := _mesh_node(_world, c, Vector3(xs[i], heights[i] * 0.5 - 6.0, zs[i]), spire_mat)
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 7:
		var slab := BoxMesh.new()
		slab.size = Vector3(_rng.randf_range(1.2, 3.0), _rng.randf_range(0.35, 0.8), _rng.randf_range(1.0, 2.2))
		var f := _mesh_node(_world, slab, Vector3(_rng.randf_range(-18, 18), _rng.randf_range(4.0, 10.0), _rng.randf_range(-24, -14)), spire_mat)
		f.rotation = Vector3(_rng.randf_range(-0.5, 0.5), _rng.randf_range(0, TAU), _rng.randf_range(-0.4, 0.4))
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Subtle arena rune ring (additive, very low intensity so it never fights warnings).
	var ring_mesh := VfxGeometry.ring(0.93, 1.0, 96, 2)
	var ring_mat := ShaderMaterial.new()
	ring_mat.shader = load("res://shaders/flat_glow.gdshader")
	ring_mat.set_shader_parameter("glow_color", accent.darkened(0.15))
	ring_mat.set_shader_parameter("intensity", 0.2)
	ring_mat.set_shader_parameter("fade", 0.16)
	_rune_ring = _mesh_node(_world, ring_mesh, Vector3(0, 0.018, 0.3), ring_mat, "RuneRing")
	_rune_ring.scale = Vector3(3.6, 1.0, 2.65)
	_rune_ring.rotation.y = 0.0


func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.004, 0.006, 0.011)
	env.background_energy_multiplier = 1.0
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.17, 0.22, 0.32)
	env.ambient_light_energy = 0.32
	env.reflected_light_source = Environment.REFLECTION_SOURCE_BG
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.98
	env.tonemap_white = 4.8
	env.glow_enabled = true
	env.glow_normalized = false
	env.glow_intensity = 0.62
	env.glow_strength = 0.95
	env.glow_bloom = 0.04
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_hdr_threshold = 1.18
	env.glow_hdr_scale = 1.65
	env.glow_hdr_luminance_cap = 12.0
	for gi in 7:
		env.set_glow_level(gi, [0.0, 0.0, 0.3, 0.65, 0.9, 0.8, 0.5, 0.22][gi])
	env.ssao_enabled = true
	env.ssao_radius = 0.95
	env.ssao_intensity = 2.2
	env.ssao_power = 1.45
	env.ssao_detail = 0.5
	env.ssao_light_affect = 0.2
	env.ssil_enabled = false
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.012
	env.volumetric_fog_albedo = Color(0.16, 0.23, 0.37)
	env.volumetric_fog_emission = Color(0.02, 0.03, 0.06)
	env.volumetric_fog_emission_energy = 0.45
	env.volumetric_fog_gi_inject = 0.35
	env.volumetric_fog_anisotropy = 0.45
	env.volumetric_fog_length = 38.0
	env.volumetric_fog_detail_spread = 2.0
	env.volumetric_fog_ambient_inject = 0.35
	_environment = env
	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)
	# Cool key light from upper-left with soft shadows; a weak violet rim from behind.
	var sun := DirectionalLight3D.new()
	sun.name = "BasaltKeyLight"
	sun.rotation_degrees = Vector3(-52.0, -34.0, 0.0)
	sun.light_color = Color(0.61, 0.73, 1.0)
	sun.light_energy = 0.62
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 42.0
	sun.shadow_bias = 0.045
	sun.shadow_normal_bias = 1.3
	sun.shadow_blur = 2.0
	sun.light_specular = 0.8
	add_child(sun)
	_sun = sun
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-22.0, 152.0, 0.0)
	rim.light_color = Color(0.56, 0.42, 1.0)
	rim.light_energy = 0.22
	rim.shadow_enabled = false
	rim.light_specular = 0.5
	add_child(rim)
	_apply_environment_settings()
	SaveManager.settings_changed.connect(_on_setting_changed)


func _apply_environment_settings() -> void:
	if _environment == null:
		return
	var quality_id := str(SaveManager.get_setting("quality"))
	var q: Dictionary = GameConstants.QUALITY_INFO.get(quality_id, GameConstants.QUALITY_INFO["high"])
	_environment.volumetric_fog_enabled = bool(q.get("fog", true))
	_environment.ssil_enabled = bool(q.get("ssil", false))
	_environment.ssao_enabled = bool(q.get("ssao", true))
	if _sun != null:
		_sun.shadow_enabled = bool(q.get("shadow", true))
	var bloom_setting := clampf(float(SaveManager.get_setting("bloom")), 0.0, 2.0)
	_environment.glow_bloom = 0.04 * bloom_setting
	_environment.glow_intensity = 0.62 * lerpf(0.6, 1.15, clampf(bloom_setting * 0.5, 0.0, 1.0))
	_environment.glow_hdr_threshold = 1.2 - 0.04 * clampf(bloom_setting - 0.5, 0.0, 1.0)


func _on_setting_changed(key: String, _value: Variant) -> void:
	if key in ["quality", "bloom"]:
		_apply_environment_settings()


func screen_shake_scale_debug() -> float:
	return float(SaveManager.get_setting("screen_shake"))


# ─── Enemy encounter lifecycle ──────────────────────────────────────────────
func _spawn_encounter() -> void:
	var entries: Array = room_def.get("enemies", [])
	var spawn_list: Array[String] = []
	for entry in entries:
		for c in int(entry.get("count", 1)):
			spawn_list.append(str(entry.get("type", "melee")))
	if is_boss_room:
		_spawn_enemy("boss", Vector3(0.0, 0.0, -2.3))
		return
	var used: Array[Vector2] = []
	for type in spawn_list:
		var pos := _pick_spawn_position(type, used)
		used.append(Vector2(pos.x, pos.z))
		var enemy := _spawn_enemy(type, pos)
		if enemy != null:
			enemy._spawn_time = 0.58 + 0.06 * float(used.size() % 5)


func _pick_spawn_position(type: String, used: Array[Vector2]) -> Vector3:
	var best := Vector3(0.0, 0.0, -4.0)
	for attempt in 80:
		var ang := _rng.randf_range(-72.0, 72.0) * (PI / 180.0)
		var dist := _rng.randf_range(3.7, 5.5)
		var p := Vector3(sin(ang) * dist + _rng.randf_range(-0.4, 0.4), 0.0, -cos(ang) * dist - 0.3)
		p = GameConstants.clamp_to_arena(p, 1.3)
		if p.distance_to(Vector3(SPAWN_POINT.x, 0.0, SPAWN_POINT.z)) < 2.9:
			continue
		var ok := true
		for u in used:
			if Vector2(p.x - u.x, p.z - u.y).length() < 1.65:
				ok = false
				break
		if ok:
			best = p
			break
	return best


func _spawn_enemy(type: String, pos: Vector3) -> Enemy:
	var id := _next_enemy_id
	_next_enemy_id += 1
	var enemy: Enemy
	if type == "boss":
		enemy = Boss.new()
	else:
		enemy = Enemy.new()
	enemy.name = "%s_%d" % [type.capitalize(), id]
	enemy.configure(type, room_index, id, pos)
	add_child(enemy)
	enemy.died.connect(_on_enemy_died)
	_alive_ids[id] = true
	_enemies.append(enemy)
	return enemy


func get_alive_enemies() -> Array:
	var result: Array = []
	for e in _enemies:
		if e != null and is_instance_valid(e) and e.is_alive():
			result.append(e)
	return result


func get_enemies_snapshot() -> Array:
	return _enemies.duplicate()


func enemy_count_alive() -> int:
	return get_alive_enemies().size()


func total_spawned() -> int:
	return _next_enemy_id - 1


func enemies_remaining() -> int:
	return _alive_ids.size()


func _on_enemy_died(enemy: Enemy) -> void:
	# Count exactly once, by unique enemy id. Removal, unloading or queue_free
	# never emits died and therefore can never be mistaken for a kill.
	if enemy == null or not is_instance_valid(enemy):
		return
	var id := enemy.unique_id
	if not _alive_ids.has(id):
		return
	_alive_ids.erase(id)
	_enemies.erase(enemy)
	GameManager.on_enemy_killed(enemy)
	SkillManager.on_enemy_killed()
	var alive_count := _alive_ids.size()
	if alive_count == 0 and not cleared_flag:
		_on_room_cleared()
	enemy.died.disconnect(_on_enemy_died)


func _on_room_cleared() -> void:
	if cleared_flag:
		return
	cleared_flag = true
	GameManager.mark_room_cleared()
	AudioManager.play_sfx("victory" if is_boss_room else "pickup", -5.0)
	cleared.emit(is_boss_room)


func _process(delta: float) -> void:
	if not _built:
		return
	# Ambient lights breathe slowly; no gameplay effect.
	for item in _ambient_lights:
		var l: OmniLight3D = item["light"]
		if is_instance_valid(l):
			l.light_energy = float(item["base"]) * (0.92 + 0.08 * sin(Time.get_ticks_msec() * 0.001 * 1.25 + float(item["phase"])))
	if portal_active:
		_update_portal(delta)


# ─── Exit portal ────────────────────────────────────────────────────────────
func activate_portal() -> void:
	if portal_active or is_boss_room or not cleared_flag:
		return
	portal_active = true
	_portal_entered = false
	var accent: Color = room_def.get("accent", Color(0.5, 0.85, 1.0))
	_portal_node = Node3D.new()
	_portal_node.name = "AbyssPortal"
	_portal_node.position = PORTAL_POINT + Vector3(0, 1.7, 0)
	add_child(_portal_node)
	for i in 3:
		var torus := TorusMesh.new()
		torus.inner_radius = 1.02 - i * 0.09
		torus.outer_radius = 1.11 - i * 0.09
		torus.rings = 48
		torus.ring_segments = 8
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/flat_glow.gdshader")
		mat.set_shader_parameter("glow_color", [accent, accent.lerp(Color.WHITE, 0.5), Color(0.8, 0.95, 1.0)][i])
		mat.set_shader_parameter("intensity", [2.3, 1.9, 2.6][i])
		mat.set_shader_parameter("fade", 1.0)
		var mi := MeshInstance3D.new()
		mi.mesh = torus
		mi.material_override = mat
		mi.rotation.x = PI * 0.5 + (i - 1) * 0.16
		mi.rotation.z = (i - 1) * 0.3
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_portal_node.add_child(mi)
		_portal_rings.append(mi)
	# glowing veil
	var veil := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2.25, 2.25)
	veil.mesh = quad
	var veil_mat := ShaderMaterial.new()
	veil_mat.shader = load("res://shaders/particle_add.gdshader")
	veil_mat.set_shader_parameter("tex", load("res://art/vfx/glow.png"))
	veil_mat.set_shader_parameter("tint", accent)
	veil_mat.set_shader_parameter("energy", 1.15)
	veil_mat.set_shader_parameter("opacity", 0.55)
	veil.material_override = veil_mat
	veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_portal_node.add_child(veil)
	_portal_light = OmniLight3D.new()
	_portal_light.light_color = accent
	_portal_light.light_energy = 2.6
	_portal_light.omni_range = 6.5
	_portal_light.omni_attenuation = 1.15
	_portal_light.shadow_enabled = false
	_portal_node.add_child(_portal_light)
	_portal_label = Label3D.new()
	_portal_label.text = "F · 深入下一层"
	_portal_label.position = Vector3(0, 1.72, 0)
	_portal_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_portal_label.no_depth_test = true
	_portal_label.font_size = 46
	_portal_label.outline_size = 14
	_portal_label.pixel_size = 0.0052
	_portal_label.modulate = accent.lerp(Color.WHITE, 0.5)
	_portal_label.outline_modulate = Color(0.0, 0.0, 0.0, 0.9)
	_portal_node.add_child(_portal_label)
	VFXPoolManager.flash_light(PORTAL_POINT + Vector3(0, 1.8, 0), accent, 4.0, 7.0, 0.8, 2)
	VFXPoolManager.shockwave(Vector3(PORTAL_POINT.x, 0.05, PORTAL_POINT.z), accent, 3.4, 0.55, 2)
	VFXPoolManager.emit_particles("mote", PORTAL_POINT + Vector3(0, 1.2, 0), accent, Vector3.UP, 0.8, 1.4, 1.0)
	AudioManager.play_sfx("portal", -2.0)
	AudioManager.play_sfx("pickup", -6.0, 0.8)


func _update_portal(delta: float) -> void:
	if _portal_node == null:
		return
	_portal_node.position.y = 1.7 + sin(Time.get_ticks_msec() * 0.001 * 1.6) * 0.07
	for i in _portal_rings.size():
		_portal_rings[i].rotate_y(delta * (0.5 + i * 0.27))
	if _portal_light != null:
		_portal_light.light_energy = 2.4 + sin(Time.get_ticks_msec() * 0.0023) * 0.6
	var player: Node3D = GameManager.player
	if player != null and is_instance_valid(player):
		near_portal = Vector2(player.global_position.x - PORTAL_POINT.x, player.global_position.z - PORTAL_POINT.z).length() <= 2.5
		if _portal_label != null:
			_portal_label.modulate = (room_def.get("accent", Color(0.5, 0.85, 1.0)) as Color).lerp(Color.WHITE, 0.65 if near_portal else 0.3)
			_portal_label.outline_size = 20 if near_portal else 14
	if randf() < delta * 2.2:
		VFXPoolManager.emit_particles("mote", PORTAL_POINT + Vector3(randf_range(-0.75, 0.75), 0.35, randf_range(-0.25, 0.25)),
			room_def.get("accent", Color(0.5, 0.85, 1.0)), Vector3.UP, 0.16, 0.8, 0.7, 65.0)


func is_portal_ready() -> bool:
	return portal_active


func is_player_near_portal() -> bool:
	return portal_active and near_portal


func _on_player_interact() -> void:
	if not portal_active or _portal_entered:
		return
	var player: Node3D = GameManager.player
	if player == null or not is_instance_valid(player):
		return
	if Vector2(player.global_position.x - PORTAL_POINT.x, player.global_position.z - PORTAL_POINT.z).length() > 2.5:
		return
	_portal_entered = true
	AudioManager.play_sfx("ui_confirm", -4.0)
	VFXPoolManager.flash_light(PORTAL_POINT + Vector3(0, 1.3, 0), room_def.get("accent", Color(0.5, 0.85, 1.0)), 4.0, 7.5, 0.4, 3)
	VFXPoolManager.spawn_flare(PORTAL_POINT + Vector3(0, 1.5, 0), Color(0.9, 0.97, 1.0), 4.8, 0.42, 5.0, 3, "cross")
	portal_entered.emit()


func debug_summary() -> Dictionary:
	return {
		"room": room_index, "id": room_def.get("id", ""), "alive": enemies_remaining(),
		"cleared": cleared_flag, "portal": portal_active, "near": near_portal,
		"camera": camera_rig, "enemies": get_alive_enemies(),
	}

class_name Enemy
extends CharacterBody3D
## Enemy lifecycle, poise/armor rules, hit reactions and archetype AI.
## Death is an explicit state: `died` fires once after the death animation
## settles (never via tree_exited). Boss extends this class for phases.

signal died(enemy: Enemy)
signal hp_changed(hp: float, max_hp: float)

enum EState { SPAWN, CHASE, WINDUP, RECOVER, STAGGER, DEAD }
const STATE_NAMES: Array[String] = ["SPAWN", "CHASE", "WINDUP", "RECOVER", "STAGGER", "DEAD"]

var enemy_type := "melee"
var def: Dictionary = {}
var unique_id := -1
var room_index := 0
var display_name := "游魂"
var alive := true
var hp := 1.0
var max_hp := 1.0
var poise := 0.0
var max_poise := 1.0
var hurt_radius := 0.55
var hit_height := 1.02
var move_speed := 3.5
var color := Color(0.72, 0.52, 1.0)
var accent := Color(0.9, 0.82, 1.0)
var essence := 8
var state: int = EState.SPAWN
var state_time := 0.0
var facing_yaw := 0.0
var rig: EnemyRig
var rng := RandomNumberGenerator.new()

var _spawn_time := 0.6
var _attack_cd := 0.9
var _windup_remaining := 0.0
var _recover_remaining := 0.0
var _recover_time := 0.45
var _stun_remaining := 0.0
var _armored_broken := false
var _poise_regen_delay := 0.0
var _vuln_mult := 1.0
var _vuln_remaining := 0.0
var _knock_velocity := Vector3.ZERO
var _air_y := 0.0
var _y_vel := 0.0
var _last_hit_dir := Vector3.BACK
var _dying := false
var _dying_time := 0.0
var _death_emitted := false
var _death_remove_at := 0.0
var _hit_flash_cooldown := 0.0
var _strafe_sign := 1.0
var _strafe_timer := 0.0
var _pending_volley: Dictionary = {}
var _dash_remaining := 0.0
var _dash_dir := Vector3.ZERO
var _dash_speed := 0.0
var _attack_count := 0
var _spawn_pos := Vector3.ZERO
var _def_override: Dictionary = {}
var _bar_root: Node3D
var _bar_bg: MeshInstance3D
var _bar_fill: MeshInstance3D
var _bar_poise: MeshInstance3D
var _bar_fill_mat: ShaderMaterial
var _bar_poise_mat: ShaderMaterial
var _bar_width := 1.05
var _hit_count := 0
var _debug_invulnerable := false


func configure(type: String, in_room_index: int, id: int, spawn_pos: Vector3) -> void:
	enemy_type = type
	room_index = in_room_index
	unique_id = id
	def = EnemyDB.scaled_def(type, in_room_index)
	if not _def_override.is_empty():
		def.merge(_def_override, true)
	_spawn_pos = spawn_pos
	position = Vector3(spawn_pos.x, 0.0, spawn_pos.z)
	display_name = str(def.get("name", "敌人"))
	max_hp = float(def["hp"])
	hp = max_hp
	max_poise = float(def.get("poise", 20.0))
	poise = max_poise
	hurt_radius = float(def.get("radius", 0.55))
	hit_height = float(def.get("hit_height", 1.0))
	move_speed = float(def.get("speed", 3.4))
	color = def.get("color", Color(0.72, 0.52, 1.0))
	accent = def.get("accent", Color(0.9, 0.82, 1.0))
	essence = int(def.get("essence", 8))
	rng.seed = int(unique_id) * 7919 + int(room_index) * 131 + 977
	_strafe_sign = 1.0 if rng.randf() > 0.5 else -1.0
	_strafe_timer = rng.randf_range(1.4, 3.2)
	_attack_cd = rng.randf_range(1.3, 2.05)
	_spawn_time = 0.58


func _ready() -> void:
	collision_layer = 4
	collision_mask = 1
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = hurt_radius * 0.82
	cap.height = maxf(float(def.get("head_height", 2.0)) * 0.82, 1.2)
	shape.shape = cap
	shape.position = Vector3(0, cap.height * 0.5, 0)
	add_child(shape)
	rig = EnemyRig.new()
	rig.name = "EnemyRig"
	add_child(rig)
	rig.setup(enemy_type, color, accent)
	rig.rotation.y = facing_yaw
	_build_bar()
	state = EState.SPAWN
	state_time = 0.0
	_dash_remaining = 0.0


func _build_bar() -> void:
	if enemy_type == "boss":
		return
	_bar_root = Node3D.new()
	_bar_root.name = "HealthBar"
	_bar_root.position = Vector3(0, float(def.get("head_height", 2.0)), 0)
	add_child(_bar_root)
	var bar_shader: Shader = load("res://shaders/bar.gdshader")
	_bar_width = 1.12 if enemy_type in ["elite", "heavy"] else 0.86
	_bar_bg = _make_bar_mesh(Vector2(_bar_width, 0.085 if enemy_type in ["elite", "heavy"] else 0.065),
		Color(0.015, 0.02, 0.03, 0.82), bar_shader, Vector3(0, 0, 0.01))
	_bar_root.add_child(_bar_bg)
	_bar_fill = _make_bar_mesh(Vector2(_bar_width - 0.04, 0.042 if enemy_type in ["elite", "heavy"] else 0.032),
		accent, bar_shader, Vector3(0, 0, 0.0))
	_bar_root.add_child(_bar_fill)
	_bar_fill_mat = _bar_fill.material_override
	_bar_poise = _make_bar_mesh(Vector2(_bar_width - 0.1, 0.022), Color(1.0, 0.8, 0.48, 0.95), bar_shader,
		Vector3(0, -0.07, 0.0))
	_bar_root.add_child(_bar_poise)
	_bar_poise_mat = _bar_poise.material_override
	if not bool(def.get("armor", false)):
		_bar_poise.visible = false


func _make_bar_mesh(size: Vector2, bar_color: Color, bar_shader: Shader, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	mi.mesh = quad
	var mat := ShaderMaterial.new()
	mat.shader = bar_shader
	mat.set_shader_parameter("bar_color", bar_color)
	mi.material_override = mat
	mi.position = pos
	mi.scale = Vector3(size.x, size.y, 1.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func get_essence_reward() -> int:
	return essence


func get_hurt_radius() -> float:
	return hurt_radius


func get_hit_height() -> float:
	return hit_height


func get_facing_dir() -> Vector3:
	return Vector3(sin(facing_yaw), 0.0, -cos(facing_yaw))


func is_alive() -> bool:
	return alive


func is_attacking() -> bool:
	return state == EState.WINDUP or state == EState.RECOVER


func is_armored() -> bool:
	return bool(def.get("armor", false)) and _armored_broken == false and state != EState.STAGGER


func is_attack_suppressed(_cfg: Dictionary) -> bool:
	return not alive


func get_damage_taken_mult() -> float:
	return _vuln_mult if _vuln_remaining > 0.0 else 1.0


func apply_vulnerability(mult: float, duration: float) -> void:
	if mult >= _vuln_mult:
		_vuln_mult = maxf(_vuln_mult, mult)
		_vuln_remaining = maxf(_vuln_remaining, duration)
	else:
		_vuln_remaining = maxf(_vuln_remaining, duration * 0.5)
	# Small visual marker for vulnerable targets.
	VFXPoolManager.spawn_flare(global_position + Vector3(0, hit_height + 0.25, 0), Color(1.0, 0.86, 0.55), 0.8, 0.3, 2.0, 1, "glow")


# ─── Damage entry (AttackResolver is the only caller) ───────────────────────
func apply_hit(hit: HitEvent) -> bool:
	if not alive or _dying or state == EState.DEAD:
		return false
	if _is_invulnerable():
		return false
	var dmg := float(hit.damage)
	if _vuln_remaining > 0.0:
		dmg *= _vuln_mult
	dmg = maxf(round(dmg), 1.0)
	hit.damage = dmg
	hit.target = self
	hp = maxf(hp - dmg, 0.0)
	_hit_count += 1
	# Coalesced hit-flash: rapid multi-hits do not re-trigger the flash until the
	# short cooldown expires, so enemies never strobe into a solid white block.
	if _hit_flash_cooldown <= 0.0:
		_hit_flash_cooldown = 0.115
		rig.play_hit()
	hp_changed.emit(hp, max_hp)
	_last_hit_dir = hit.hit_direction
	# Reaction / poise rules ------------------------------------------------
	var armored := is_armored()
	if armored:
		var pd := hit.poise_damage
		if hit.hit_level == GameConstants.HitLevel.BREAK:
			pd *= 1.4
		poise = maxf(poise - pd, 0.0)
		_poise_regen_delay = 2.2
		if poise <= 0.001:
			_enter_stagger(true, hit)
	else:
		if hit.launch > 0.0:
			_y_vel = maxf(_y_vel, hit.launch)
		if hit.pull > 0.0 and not armored:
			_knock_velocity += hit.hit_direction * hit.pull * 2.2
		elif hit.knockback > 0.0 and not armored:
			_knock_velocity += hit.hit_direction * hit.knockback * 1.45
		if hit.hitstun > 0.0:
			_stun_remaining = maxf(_stun_remaining, hit.hitstun)
			if state != EState.STAGGER:
				_enter_stagger(false, hit)
	_on_hp_changed_after_hit(hit)
	if hp <= 0.0:
		_begin_death(hit)
		hit.is_kill = true
		return true
	return true


func _is_invulnerable() -> bool:
	return false


func _on_hp_changed_after_hit(_hit: HitEvent) -> void:
	pass


func _enter_stagger(guard_break: bool, hit: HitEvent) -> void:
	if not alive:
		return
	AttackResolver.cancel_owner(self)
	_pending_volley.clear()
	_dash_remaining = 0.0
	if guard_break:
		_armored_broken = true
		if state != EState.STAGGER:
			_stun_remaining = maxf(_stun_remaining, float(def.get("break_stun", 1.1)))
		else:
			_stun_remaining = maxf(_stun_remaining, float(def.get("break_stun", 1.1)) * 0.6)
		poise = max_poise
		# Upgrade this hit's feedback tier so the break moment gets the
		# impact-frame / chromatic treatment required by the spec.
		hit.hit_level = GameConstants.HitLevel.BREAK
		hit.impact_frames = maxi(hit.impact_frames, 2)
		hit.chromatic = maxf(hit.chromatic, 0.62)
		hit.camera_shake = maxf(hit.camera_shake, 0.32)
		hit.metadata["guard_broken"] = true
		GameManager.notify("破防 · %s" % display_name, accent)
		AudioManager.play_sfx("hit_break", -3.0, 1.0, 0.04)
		VFXPoolManager.spawn_flare(global_position + Vector3(0, hit_height + 0.2, 0), Color(1.0, 0.9, 0.7), 2.3, 0.26, 4.6, 3, "cross")
		VFXPoolManager.shockwave(Vector3(global_position.x, 0.05, global_position.z), accent, 2.6, 0.32, 3)
	else:
		if _stun_remaining <= 0.0:
			_stun_remaining = maxf(hit.hitstun, 0.12)
		if state == EState.STAGGER and guard_break == false:
			pass
	if _hit_flash_cooldown <= 0.0:
		_hit_flash_cooldown = 0.115
		rig.play_hit()
	state = EState.STAGGER
	state_time = 0.0


func _on_stagger_started(_guard_break: bool) -> void:
	pass


# ─── Death ──────────────────────────────────────────────────────────────────
func _begin_death(hit: HitEvent) -> void:
	if not alive:
		return
	alive = false
	_dying = true
	_dying_time = 0.0
	state = EState.DEAD
	state_time = 0.0
	AttackResolver.cancel_owner(self)
	_pending_volley.clear()
	_dash_remaining = 0.0
	var sign_flip := 1.0 if hit.hit_direction.x * cos(facing_yaw) + hit.hit_direction.z * sin(facing_yaw) > 0.0 else -1.0
	rig.play_death(sign_flip)
	VFXPoolManager.spawn_flare(global_position + Vector3(0, hit_height, 0), accent, 1.7, 0.3, 3.6, 2, "glow")
	VFXPoolManager.emit_particles("mote", global_position + Vector3(0, hit_height, 0), accent,
		Vector3.UP, 0.7 if enemy_type != "boss" else 2.5, 1.15, 1.0)
	VFXPoolManager.emit_particles("ember", global_position + Vector3(0, hit_height * 0.7, 0), color,
		Vector3.UP, 0.4 if enemy_type != "boss" else 1.4, 1.0, 1.0)
	VFXPoolManager.flash_light(global_position + Vector3(0, hit_height, 0), color, 2.4, 4.2, 0.28, 2)
	_death_remove_at = 1.9 if enemy_type != "boss" else 2.6


func _process(delta: float) -> void:
	# Bar + death timers use visual delta (pauses with the tree).
	if rig != null:
		rig.rotation.y = facing_yaw
	if _dying:
		_dying_time += delta
		if _dying_time >= 0.55 and not _death_emitted:
			_death_emitted = true
			died.emit(self)
		if _dying_time >= _death_remove_at:
			queue_free()
		_show_bar(false)
		return
	if _bar_root != null:
		_update_bar()


func _show_bar(show_it: bool) -> void:
	if _bar_root != null:
		_bar_root.visible = show_it


func _update_bar() -> void:
	if _bar_root == null:
		return
	var ratio := clampf(hp / max_hp, 0.0, 1.0)
	var full_w := _bar_width - 0.04
	var fill_w := maxf(full_w * ratio, 0.02)
	_bar_fill.scale.x = fill_w
	_bar_fill.position.x = -(full_w - fill_w) * 0.5
	var col: Color = accent.lerp(Color(1.0, 0.95, 0.9), 0.2)
	if ratio < 0.35:
		col = Color(1.0, 0.44, 0.36, 0.98)
	_bar_fill_mat.set_shader_parameter("bar_color", col)
	# Fade the bar slightly when the enemy is at full health and idle.
	_bar_fill_mat.set_shader_parameter("opacity", 1.0 if ratio < 1.0 else 0.8)
	if _bar_poise != null and _bar_poise.visible:
		var pr := clampf(poise / maxf(max_poise, 0.001), 0.0, 1.0)
		var pw := maxf((_bar_width - 0.1) * pr, 0.02)
		_bar_poise.scale.x = pw
		_bar_poise.position.x = -(_bar_width - 0.1 - pw) * 0.5
		_bar_poise.visible = not (_dying or state == EState.SPAWN)
		if pr < 0.99 or state == EState.STAGGER:
			_bar_poise_mat.set_shader_parameter("bar_color",
				Color(1.0, 0.84, 0.52, 0.98) if state != EState.STAGGER else Color(1.0, 0.5, 0.42, 0.98))
			_bar_poise.visible = true
		else:
			_bar_poise.visible = false
	# hide bar while spawning (materialising)
	_bar_root.visible = state != EState.SPAWN


func _physics_process(delta: float) -> void:
	if _dying or not alive:
		return
	if delta <= 0.0:
		return
	_tick_timers(delta)
	var player: Node3D = GameManager.player
	var player_dead: bool = player == null or not is_instance_valid(player) or player.is_dead()
	# Vertical motion (launch / juggle) -------------------------------------
	if _air_y > 0.0 or _y_vel != 0.0:
		_y_vel -= 26.0 * delta
		_air_y += _y_vel * delta
		if _air_y <= 0.0:
			_air_y = 0.0
			if _y_vel < -3.0:
				VFXPoolManager.emit_dust(Vector3(global_position.x, 0.07, global_position.z), Color(0.42, 0.38, 0.43), 0.35)
			_y_vel = 0.0
	if state == EState.SPAWN:
		_spawn_time -= delta
		if _spawn_time <= 0.0 and not player_dead:
			state = EState.CHASE
		_apply_motion(Vector3.ZERO, delta)
		return
	var desired := Vector3.ZERO
	match state:
		EState.CHASE:
			if not player_dead:
				desired = _ai_move(delta, player)
		EState.WINDUP:
			_windup_remaining -= delta
			if _windup_remaining <= 0.0:
				_on_windup_finished(player)
				state = EState.RECOVER
				_recover_remaining = _recover_time
				rig.play_strike(_used_caster_strike)
		EState.RECOVER:
			_recover_remaining -= delta
			if _dash_remaining > 0.0:
				_dash_remaining -= delta
				desired = _dash_dir * _dash_speed
				_dash_speed = maxf(_dash_speed * 0.96, 0.0) if false else _dash_speed
			if _recover_remaining <= 0.0 and _dash_remaining <= 0.0:
				state = EState.CHASE
				_attack_cd = maxf(_attack_cd, rng.randf_range(0.65, 1.25))
		EState.STAGGER:
			_stun_remaining -= delta
			if _stun_remaining <= 0.0 and _air_y <= 0.05:
				_stun_remaining = 0.0
				if _y_vel < 0.0:
					_y_vel = 0.0
				state = EState.CHASE
				_attack_cd = maxf(_attack_cd, rng.randf_range(0.45, 0.9))
				_poise_regen_delay = 0.5
	_apply_motion(desired, delta)
	# Regen poise when left alone; broken armor recovers when stagger ends.
	if not bool(def.get("armor", false)):
		return
	if state != EState.STAGGER:
		if _armored_broken and _stun_remaining <= 0.0 and state == EState.CHASE:
			_armored_broken = false
			poise = max_poise
		if _poise_regen_delay > 0.0:
			_poise_regen_delay -= delta
		elif not _armored_broken:
			poise = minf(max_poise, poise + max_poise * 0.08 * delta)
	# Once stagger expires and the body is grounded, restore armor.
	if state == EState.CHASE and _armored_broken and _stun_remaining <= 0.0 and _air_y <= 0.05:
		_armored_broken = false
		poise = max_poise


func _tick_timers(delta: float) -> void:
	if _attack_cd > 0.0:
		_attack_cd = maxf(_attack_cd - delta, 0.0)
	if _vuln_remaining > 0.0:
		_vuln_remaining -= delta
		if _vuln_remaining <= 0.0:
			_vuln_mult = 1.0
	if _hit_flash_cooldown > 0.0:
		_hit_flash_cooldown -= delta
	_strafe_timer -= delta
	if _strafe_timer <= 0.0:
		_strafe_timer = rng.randf_range(1.5, 3.0)
		_strafe_sign = -_strafe_sign
	state_time += delta


func _apply_motion(desired: Vector3, _delta: float) -> void:
	# Desired velocity is stored in rig terms; knockback is additive and decays.
	velocity.x = desired.x + _knock_velocity.x
	velocity.z = desired.z + _knock_velocity.z
	velocity.y = 0.0
	global_position.y = _air_y
	move_and_slide()
	# clamp inside the arena
	var p := global_position
	p.x = clampf(p.x, -GameConstants.ROOM_HALF_EXTENTS.x + hurt_radius + 0.25, GameConstants.ROOM_HALF_EXTENTS.x - hurt_radius - 0.25)
	p.z = clampf(p.z, -GameConstants.ROOM_HALF_EXTENTS.y + hurt_radius + 0.15, GameConstants.ROOM_HALF_EXTENTS.y - hurt_radius - 0.15)
	p.y = _air_y
	global_position = p
	if not _dying and rig != null:
		var moving_amt := clampf(Vector2(desired.x, desired.z).length() / maxf(move_speed, 0.1), 0.0, 1.2)
		if state == EState.CHASE:
			rig.set_moving(moving_amt, move_speed)
		else:
			rig.set_moving(0.0, 0.0)


func _update_facing(dir: Vector3, delta: float, snap: bool = false) -> void:
	if dir.length_squared() < 0.0001:
		return
	var target_yaw := atan2(dir.x, -dir.z)
	var k := 1.0 if snap else 1.0 - exp(-9.0 * delta)
	facing_yaw = lerp_angle(facing_yaw, target_yaw, k)
	if rig != null:
		rig.rotation.y = facing_yaw


func _flat_to_player(player: Node3D) -> Vector3:
	var d := Vector3(player.global_position.x - global_position.x, 0.0, player.global_position.z - global_position.z)
	if d.length_squared() < 0.0001:
		return get_facing_dir()
	return d.normalized()


func _distance_to_player(player: Node3D) -> float:
	return Vector2(player.global_position.x - global_position.x, player.global_position.z - global_position.z).length()


func _separation() -> Vector3:
	var push := Vector3.ZERO
	var room := GameManager.current_room
	if room == null or not is_instance_valid(room) or not room.has_method("get_alive_enemies"):
		return push
	for other in room.get_alive_enemies():
		if other == self or not is_instance_valid(other):
			continue
		var dx: float = global_position.x - other.global_position.x
		var dz: float = global_position.z - other.global_position.z
		var min_sep: float = hurt_radius + float(other.get_hurt_radius()) + 0.28
		var d2 := dx * dx + dz * dz
		if d2 < min_sep * min_sep and d2 > 0.0001:
			var d := sqrt(d2)
			push += Vector3(dx / d, 0, dz / d) * (min_sep - d) * 4.2
	return push


func _ai_move(delta: float, player: Node3D) -> Vector3:
	if enemy_type == "ranged":
		return _ai_move_ranged(delta, player)
	if enemy_type == "heavy":
		return _ai_move_heavy(delta, player)
	if enemy_type == "elite":
		return _ai_move_elite(delta, player)
	# Default melee wraith: approach, hover at striking distance, slash.
	var to_player := _flat_to_player(player)
	var dist := _distance_to_player(player)
	if state == EState.CHASE and rig != null:
		rig.rotation.y = facing_yaw  # set below by _update_facing
	_update_facing(to_player, delta)
	var desired := Vector3.ZERO
	if _attack_cd <= 0.0 and dist <= float(def.get("range", 3.0)) - 0.15 and _air_y < 0.1:
		_begin_attack("melee")
		return Vector3.ZERO
	if dist > 2.0:
		desired = to_player * move_speed
	elif dist < 1.15:
		desired = -to_player * (move_speed * 0.45)
	else:
		# light orbiting at edge of range while attack is cooling down
		desired = Vector3(-to_player.z, 0, to_player.x) * _strafe_sign * (move_speed * 0.22)
	desired += _separation()
	return desired


# ─── Attack definitions ─────────────────────────────────────────────────────
var _used_caster_strike := false
var _dash_pending: Dictionary = {}


func _begin_attack(kind: String) -> void:
	var dir := _flat_to_player(GameManager.player)
	match enemy_type:
		"melee":
			var cfg := {
				"kind": "cone", "windup": float(def["windup"]), "recover": float(def.get("recover", 0.46)),
				"range": float(def["range"]), "angle": float(def["angle"]), "damage": float(def["damage"]),
				"knockback": 2.6, "hitstun": 0.28, "level": GameConstants.HitLevel.LIGHT,
				"name": "wraith_slash", "source_name": "游魂斩击", "dir": dir,
				"color": accent, "accent": Color(0.94, 0.86, 1.0), "fx": "enemy_slash",
				"windup_sfx": "enemy_melee",
			}
			_update_facing(dir, 0.016, true)
			_schedule_windup(cfg, false)
		"ranged":
			_update_facing(dir, 0.016, true)
			_begin_ranged_cast(dir)
		"heavy":
			if _distance_to_player(GameManager.player) > 3.1 and kind == "heavy_charge":
				_begin_heavy_charge(dir)
			else:
				_begin_heavy_slam(dir, kind)
		"elite":
			_begin_elite_attack(dir, kind)


func _begin_ranged_cast(dir: Vector3) -> void:
	_used_caster_strike = true
	_windup_remaining = float(def["windup"])
	_recover_time = float(def.get("recover", 0.5))
	_attack_count += 1
	_attack_cd = maxf(float(def["attack_interval"].y), _windup_remaining + _recover_time + 0.2)
	AttackResolver.show_enemy_warning(self, "line", dir, {
		"length": 12.0, "width": 0.68, "windup": _windup_remaining, "warn_sfx": "telegraph",
	})
	_pending_volley = {
		"dir": dir, "count": 3, "spread": 24.0, "speed": 10.2, "radius": 0.52, "lifetime": 3.2,
		"damage": float(def["damage"]), "color": Color(1.0, 0.42, 0.22), "accent": Color(1.0, 0.78, 0.54),
		"level": GameConstants.HitLevel.LIGHT, "knockback": 2.2, "hitstun": 0.22, "visual": "orb",
		"name": "hex_bolts", "source_name": "虚瞳咒弹", "launch_sfx": "enemy_shoot",
		"windup_sfx": "", "fx": "",
	}
	state = EState.WINDUP
	state_time = 0.0
	if rig != null:
		rig.play_windup(_windup_remaining, true)


func _ai_move_ranged(delta: float, player: Node3D) -> Vector3:
	var to_player := _flat_to_player(player)
	var dist := _distance_to_player(player)
	_update_facing(to_player, delta)
	var pmin := float(def.get("preferred_min", 5.2))
	var pmax := float(def.get("preferred_max", 8.6))
	var tangent := Vector3(-to_player.z, 0.0, to_player.x) * _strafe_sign
	var desired := Vector3.ZERO
	if _attack_cd <= 0.0 and dist <= 12.0 and _air_y < 0.1:
		_begin_attack("ranged")
		return Vector3.ZERO
	if dist < pmin:
		desired = -to_player * (move_speed * 0.86) + tangent * (move_speed * 0.4)
	elif dist > pmax:
		desired = to_player * move_speed + tangent * (move_speed * 0.22)
	else:
		desired = tangent * (move_speed * 0.48)
	desired += _separation()
	return _keep_off_walls(desired)


func _begin_heavy_slam(dir: Vector3, kind: String) -> void:
	var cfg := {
		"kind": "circle", "windup": 0.94 if kind != "slam_fast" else 0.72,
		"range": 3.6, "damage": float(def["damage"]), "knockback": 4.3, "hitstun": 0.38,
		"level": GameConstants.HitLevel.HEAVY, "name": "iron_slam", "source_name": "重卫震地",
		"dir": dir, "color": accent, "accent": Color(1.0, 0.84, 0.62), "fx": "boss_slam",
		"windup_sfx": "enemy_heavy",
	}
	_update_facing(dir, 0.016, true)
	_schedule_windup(cfg, false)


func _begin_heavy_charge(dir: Vector3) -> void:
	var cfg := {
		"kind": "line", "windup": 0.9, "recover": 0.82, "length": 8.0, "width": 2.25,
		"damage": float(def["damage"]) * 0.9, "knockback": 4.0, "hitstun": 0.36,
		"level": GameConstants.HitLevel.HEAVY, "name": "iron_charge", "source_name": "重卫冲撞",
		"dir": dir, "color": accent, "accent": Color(1.0, 0.84, 0.62), "fx": "boss_charge",
		"windup_sfx": "telegraph",
	}
	_update_facing(dir, 0.016, true)
	_dash_pending = {"distance": 6.8, "duration": 0.3}
	_schedule_windup(cfg, false)


func _ai_move_heavy(delta: float, player: Node3D) -> Vector3:
	var to_player := _flat_to_player(player)
	var dist := _distance_to_player(player)
	_update_facing(to_player, delta)
	if _attack_cd <= 0.0 and _air_y < 0.1:
		if dist <= 3.55:
			_begin_attack("heavy_slam")
			return Vector3.ZERO
		elif dist <= 9.0 and rng.randf() < 0.55:
			_begin_attack("heavy_charge")
			return Vector3.ZERO
	var desired := Vector3.ZERO
	if dist > 2.4:
		desired = to_player * move_speed
	elif dist < 1.6:
		desired = -to_player * (move_speed * 0.35)
	desired += _separation()
	return _keep_off_walls(desired)


func _begin_elite_attack(dir: Vector3, kind: String) -> void:
	var dist := _distance_to_player(GameManager.player)
	var chosen := kind
	if chosen == "":
		if dist <= 3.3:
			chosen = "elite_nova" if rng.randf() < 0.45 else "elite_slash"
		else:
			chosen = "elite_blight" if rng.randf() < 0.55 else "elite_slash"
	_update_facing(dir, 0.016, true)
	match chosen:
		"elite_slash":
			_schedule_windup({
				"kind": "cone", "windup": 0.67, "recover": 0.56, "range": 4.15, "angle": 124.0,
				"damage": float(def["damage"]) * 1.1, "knockback": 3.7, "hitstun": 0.3,
				"level": GameConstants.HitLevel.HEAVY, "name": "elite_rift_slash",
				"source_name": "祭司裂隙斩", "dir": dir, "color": accent,
				"accent": Color(1.0, 0.8, 0.96), "fx": "boss_slash", "windup_sfx": "boss_slash",
			}, false)
		"elite_nova":
			_schedule_windup({
				"kind": "circle", "windup": 0.9, "recover": 0.65, "range": 3.7,
				"damage": float(def["damage"]) * 1.12, "knockback": 4.5, "hitstun": 0.36,
				"level": GameConstants.HitLevel.HEAVY, "name": "elite_nova", "source_name": "祭司暗月新星",
				"dir": dir, "color": accent, "accent": Color(1.0, 0.82, 0.96), "fx": "boss_slam",
				"windup_sfx": "boss_orb",
			}, true)
		"elite_blight":
			_schedule_windup({
				"kind": "circle", "at_target": true, "windup": 0.8, "recover": 0.52, "range": 2.35,
				"damage": float(def["damage"]) * 0.95, "knockback": 3.3, "hitstun": 0.3,
				"level": GameConstants.HitLevel.HEAVY, "name": "elite_blight", "source_name": "祭司枯萎法阵",
				"dir": dir, "color": accent, "accent": Color(1.0, 0.82, 0.96), "fx": "orb_burst",
				"windup_sfx": "boss_orb",
			}, true)


func _ai_move_elite(delta: float, player: Node3D) -> Vector3:
	var to_player := _flat_to_player(player)
	var dist := _distance_to_player(player)
	_update_facing(to_player, delta)
	if _attack_cd <= 0.0 and _air_y < 0.1:
		_begin_attack("")
		return Vector3.ZERO
	var desired := Vector3.ZERO
	if dist > 3.0:
		desired = to_player * move_speed
	elif dist < 1.8:
		desired = -to_player * (move_speed * 0.4) + Vector3(-to_player.z, 0, to_player.x) * _strafe_sign * move_speed * 0.35
	else:
		desired = Vector3(-to_player.z, 0, to_player.x) * _strafe_sign * (move_speed * 0.38)
	desired += _separation()
	return _keep_off_walls(desired)


func _keep_off_walls(desired: Vector3) -> Vector3:
	if desired.length_squared() < 0.001:
		return desired
	var margin := 1.3
	var x_limit := GameConstants.ROOM_HALF_EXTENTS.x - margin
	var z_limit := GameConstants.ROOM_HALF_EXTENTS.y - margin
	var push := Vector3.ZERO
	if global_position.x > x_limit:
		push.x -= 1.0
	elif global_position.x < -x_limit:
		push.x += 1.0
	if global_position.z > z_limit:
		push.z -= 1.0
	elif global_position.z < -z_limit:
		push.z += 1.0
	if push.length_squared() > 0.0:
		return (desired.normalized() * 0.42 + push.normalized() * 0.95).normalized() * desired.length()
	return desired


func _schedule_windup(cfg: Dictionary, caster_anim: bool) -> void:
	## Shared setup: tee up AttackResolver's telegraph+delayed-hit with the exact
	## cfg; state machine and rig are driven by the same windup timer.
	var dir: Vector3 = cfg.get("dir", get_facing_dir())
	cfg["dir"] = Vector3(dir.x, 0, dir.z).normalized()
	_used_caster_strike = caster_anim
	_windup_remaining = float(cfg.get("windup", 0.55))
	_recover_time = float(cfg.get("recover", def.get("recover", 0.5)))
	_attack_count += 1
	_attack_cd = maxf(float(def["attack_interval"].y), _windup_remaining + _recover_time + 0.15)
	if cfg.get("center", null) == null:
		cfg["center"] = Vector3(global_position.x, 0.0, global_position.z)
	var telegraph_cfg := cfg.duplicate(true)
	AttackResolver.schedule_enemy_attack(self, telegraph_cfg)
	_pending_volley = cfg.get("volley", {}).duplicate(true) if cfg.has("volley") else {}
	state = EState.WINDUP
	state_time = 0.0
	if rig != null:
		rig.play_windup(_windup_remaining, caster_anim)
	_update_facing(dir, 0.016, true)


func _on_windup_finished(_player: Node3D) -> void:
	if not _pending_volley.is_empty():
		var volley := _pending_volley.duplicate(true)
		volley["dir"] = get_facing_dir()
		AttackResolver.spawn_enemy_projectile(self, volley)
		_pending_volley.clear()
	if not _dash_pending.is_empty():
		_dash_for(float(_dash_pending["distance"]), float(_dash_pending["duration"]))
		_dash_pending.clear()


func _dash_for(distance: float, duration: float) -> void:
	_dash_remaining = duration
	_dash_dir = get_facing_dir()
	_dash_speed = distance / maxf(duration, 0.05)

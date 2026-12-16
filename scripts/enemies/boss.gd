class_name Boss
extends Enemy
## 深渊领主·巴洛尔 — three phases with telegraphed, learnable attacks:
## 暗影重斩 (cone), 深渊震地 (circle), 追踪暗球 (homing orbs),
## 地刺连击 (sequential circles), 末日陨石 (multiple delayed circles),
## 狂暴冲撞 (line + dash). Phase breaks cancel pending attacks, give a short
## invulnerable transition, and never swallow hits silently.

const PHASE_THRESHOLDS: Array[float] = [0.66, 0.33]

var phase := 1
var max_phase := 3
var _phase_invulnerable := false
var _phase_transitioning := false
var _phase_timer := 0.0
var _phase_next := 2
var _sequences: Array[Dictionary] = []
var _last_attack := ""
var _intro_announced := false
var _phase_shift_count := 0
var _arena_timer := 0.0


func _ready() -> void:
	super._ready()
	_spawn_time = 1.45
	_attack_cd = 0.6
	display_name = "深渊领主·巴洛尔"
	GameManager.current_boss = self
	GameManager.boss_title = display_name
	# The boss is too big for the standard offset bar; HUD draws a top boss bar.
	max_hp = float(def["hp"])
	hp = max_hp
	phase = 1
	max_phase = 3


func get_phase() -> int:
	return phase


func get_max_phase() -> int:
	return max_phase


func _cd_mult() -> float:
	return [1.0, 0.82, 0.67][clampi(phase - 1, 0, 2)]


func _boss_damage() -> float:
	return float(def.get("damage", 20.0))


func _is_invulnerable() -> bool:
	return _phase_invulnerable or _spawn_time > 0.32 or _phase_transitioning


func _physics_process(delta: float) -> void:
	if _dying or not alive:
		return
	if not _intro_announced and _spawn_time <= 0.7:
		_intro_announced = true
		AudioManager.play_sfx("boss_roar", -1.0, 1.0)
		CombatFeedbackManager.cinematic_banner.emit("深渊领主 · 巴洛尔", "深渊王座 · 领主降临", accent)
		var rig_cam := GameManager.current_room.get("camera_rig") as CameraRig
		if rig_cam != null:
			rig_cam.pulse_fov(-2.4, 0.5, 2)
			rig_cam.add_shake(0.26)
		VFXPoolManager.flash_light(global_position + Vector3(0, 2.5, 0), accent, 3.5, 7.5, 0.5, 2)
		VFXPoolManager.shockwave(Vector3(global_position.x, 0.05, global_position.z), accent, 5.0, 0.55, 2)
	super._physics_process(delta)
	# Invulnerable phase-shift timing (uses scaled delta, so pause/HitStop behave).
	if _phase_transitioning:
		_phase_timer -= delta
		if _phase_timer <= 0.0:
			_end_phase_transition()
	# Spawn follow-up hazards while the boss winds down an attack.
	if not _sequences.is_empty() and not _phase_transitioning:
		for i in range(_sequences.size() - 1, -1, -1):
			_sequences[i]["timer"] = float(_sequences[i]["timer"]) - delta
			if float(_sequences[i]["timer"]) <= 0.0:
				var seq: Dictionary = _sequences[i]
				_sequences.remove_at(i)
				if alive:
					_spawn_sequence_strike(seq)
	# Phase 3: shorter actual rest between attacks, never below a safe window.
	if phase >= 3 and state == EState.CHASE and _attack_cd > 0.32:
		_attack_cd = maxf(_attack_cd - delta * 0.55, 0.32)
	# Ambient arena pressure in phase 3: slow embers around the boss.
	if phase >= 3:
		_arena_timer -= delta
		if _arena_timer <= 0.0:
			_arena_timer = 0.16
			VFXPoolManager.emit_embers(global_position + Vector3(randf_range(-3, 3), 0.15, randf_range(-2, 2)),
				Color(1.0, 0.36, 0.22), 0.08)


func _ai_move(delta: float, player: Node3D) -> Vector3:
	if _phase_transitioning:
		return Vector3.ZERO
	var to_player := _flat_to_player(player)
	var dist := _distance_to_player(player)
	_update_facing(to_player, delta)
	if _attack_cd <= 0.0 and _air_y < 0.1:
		_begin_attack("")
		return Vector3.ZERO
	var desired := Vector3.ZERO
	if dist > 3.9:
		desired = to_player * move_speed * (1.0 + (phase - 1) * 0.12)
	elif dist < 2.4:
		desired = -to_player * (move_speed * 0.34) + Vector3(-to_player.z, 0, to_player.x) * _strafe_sign * move_speed * 0.24
	else:
		desired = Vector3(-to_player.z, 0, to_player.x) * _strafe_sign * (move_speed * 0.25)
	return desired


func _begin_attack(kind: String) -> void:
	if _phase_transitioning:
		return
	var dir := _flat_to_player(GameManager.player)
	var dist := _distance_to_player(GameManager.player)
	if kind == "":
		kind = _choose_attack(dist, dir)
	_attack_count += 1
	_update_facing(dir, 0.016, true)
	match kind:
		"shadow_slash":
			var w := 0.78 if phase < 3 else 0.66
			_schedule_windup({
				"kind": "cone", "windup": w, "recover": 0.60, "range": 5.25, "angle": 100.0,
				"damage": _boss_damage() * 1.16, "knockback": 4.6, "hitstun": 0.36,
				"level": GameConstants.HitLevel.HEAVY, "name": "shadow_slash", "source_name": "巴洛尔·暗影重斩",
				"dir": dir, "color": accent, "accent": Color(1.0, 0.74, 0.62), "fx": "boss_slash",
				"windup_sfx": "boss_roar" if phase >= 3 else "telegraph",
			}, false)
			_attack_cd = float(def["attack_interval"].y) * _cd_mult()
			if phase >= 2 and rng.randf() < 0.35:
				_attack_cd = 0.28  # quick follow-up, still readable through a fresh telegraph
			_last_attack = kind
		"abyss_slam":
			var w2 := 0.96 if phase < 3 else 0.82
			_schedule_windup({
				"kind": "circle", "windup": w2, "recover": 0.76, "range": 4.15,
				"damage": _boss_damage() * 1.05, "knockback": 5.0, "hitstun": 0.42,
				"level": GameConstants.HitLevel.HEAVY, "name": "abyss_slam", "source_name": "巴洛尔·深渊震地",
				"dir": dir, "color": accent, "accent": Color(1.0, 0.74, 0.62), "fx": "boss_slam",
				"windup_sfx": "boss_slam",
			}, false)
			_attack_cd = float(def["attack_interval"].y) * _cd_mult() + 0.3
			_last_attack = kind
		"orbs":
			_begin_orbs(dir)
			_last_attack = kind
		"charge":
			_schedule_windup({
				"kind": "line", "windup": 0.84 if phase < 3 else 0.72, "recover": 0.82,
				"length": 11.4, "width": 2.65, "damage": _boss_damage() * 1.22,
				"knockback": 5.2, "hitstun": 0.38, "level": GameConstants.HitLevel.HEAVY,
				"name": "fury_charge", "source_name": "巴洛尔·狂暴冲撞", "dir": dir,
				"color": accent, "accent": Color(1.0, 0.74, 0.62), "fx": "boss_charge",
				"windup_sfx": "boss_charge",
			}, false)
			_dash_pending = {"distance": 10.2, "duration": 0.34}
			_attack_cd = float(def["attack_interval"].y) * _cd_mult() + 0.34
			_last_attack = kind
		"spikes":
			_begin_spikes(dir)
			_last_attack = kind
		"meteors":
			_begin_meteors(dir)
			_last_attack = kind
		_:
			_begin_orbs(dir)


func _choose_attack(dist: float, dir: Vector3) -> String:
	var pool: Array[String] = []
	if phase == 1:
		if dist <= 6.2:
			pool.append_array(["shadow_slash", "shadow_slash", "abyss_slam"])
		pool.append_array(["orbs", "orbs"] if dist > 3.4 else ["orbs"])
		if dist > 4.5:
			pool.append("shadow_slash")
	else:
		if dist <= 6.5:
			pool.append_array(["shadow_slash", "shadow_slash", "abyss_slam"])
		if dist > 3.0:
			pool.append_array(["charge", "charge"])
		pool.append_array(["orbs", "spikes", "meteors"])
		if dist <= 4.4:
			pool.append("spikes")
		if dist <= 8.0:
			pool.append("shadow_slash")
	if phase >= 3:
		pool.append_array(["spikes", "meteors", "orbs", "abyss_slam"])
	# Avoid immediate repeats when another choice is available.
	if pool.size() > 1:
		var filtered: Array[String] = []
		for p in pool:
			if p != _last_attack:
				filtered.append(p)
		if not filtered.is_empty():
			pool = filtered
	if pool.is_empty():
		return "orbs"
	return pool[rng.randi_range(0, pool.size() - 1)]


func _begin_orbs(dir: Vector3) -> void:
	_used_caster_strike = true
	_windup_remaining = 0.72 if phase < 3 else 0.62
	_recover_time = 0.55
	_attack_cd = float(def["attack_interval"].y) * _cd_mult() + 0.6
	AttackResolver.show_enemy_warning(self, "line", dir, {
		"length": 13.0, "width": 2.8, "windup": _windup_remaining, "warn_sfx": "boss_orb",
	})
	_pending_volley = {
		"dir": dir, "count": 1 + phase, "spread": 52.0 + phase * 6.0, "speed": 5.6 + phase * 0.45,
		"radius": 0.68, "lifetime": 5.2, "homing": 2.1 + phase * 0.25,
		"damage": _boss_damage() * 0.62, "color": Color(0.96, 0.29, 0.46),
		"accent": Color(1.0, 0.65, 0.72), "level": GameConstants.HitLevel.LIGHT,
		"knockback": 2.6, "hitstun": 0.24, "visual": "orb", "name": "abyss_orbs",
		"source_name": "巴洛尔·追踪暗球", "launch_sfx": "boss_orb", "fx": "",
	}
	state = EState.WINDUP
	state_time = 0.0
	if rig != null:
		rig.play_windup(_windup_remaining, true)


func _begin_spikes(dir: Vector3) -> void:
	# First spike appears on the player's current spot right now; subsequent
	# spikes emerge in sequence so the player can keep walking to safety.
	_used_caster_strike = true
	_windup_remaining = 0.50
	_recover_time = 0.62
	_pending_volley.clear()
	_dash_pending.clear()
	var count := 4 if phase == 2 else 6
	AttackResolver.schedule_enemy_attack(self, _spike_cfg(dir))
	for i in range(1, count):
		_sequences.append({"timer": 0.30 + float(i - 1) * 0.34, "kind": "spike", "dir": dir})
	_attack_cd = float(def["attack_interval"].y) * _cd_mult() + 1.0
	state = EState.WINDUP
	state_time = 0.0
	if rig != null:
		rig.play_windup(_windup_remaining, true)
	if _windup_remaining <= 0.0:
		_windup_remaining = 0.05


func _spike_cfg(dir: Vector3) -> Dictionary:
	var player: Node3D = GameManager.player
	var c := Vector3(global_position.x + dir.x * 3.0, 0.0, global_position.z + dir.z * 3.0)
	if player != null and is_instance_valid(player):
		c = Vector3(player.global_position.x, 0.0, player.global_position.z)
	c.x += rng.randf_range(-0.55, 0.55)
	c.z += rng.randf_range(-0.45, 0.45)
	c = GameConstants.clamp_to_arena(c, 1.0)
	return {
		"kind": "circle", "center": Vector3(c.x, 0.0, c.z), "windup": 0.62, "range": 2.15,
		"damage": _boss_damage() * 0.62, "knockback": 3.8, "hitstun": 0.30,
		"level": GameConstants.HitLevel.HEAVY, "name": "spike_rain", "source_name": "巴洛尔·地刺连击",
		"dir": dir, "color": accent, "accent": Color(1.0, 0.74, 0.62), "fx": "boss_spike",
		"windup_sfx": "boss_spike", "warn_color": Color(1.0, 0.4, 0.26), "warn_edge": Color(1.0, 0.86, 0.66),
	}


func _begin_meteors(dir: Vector3) -> void:
	_used_caster_strike = true
	_windup_remaining = 0.62
	_recover_time = 0.55
	_pending_volley.clear()
	_dash_pending.clear()
	var count := 4 if phase == 2 else 6
	for i in count:
		_sequences.append({"timer": 0.0 if i == 0 else 0.07 + float(i - 1) * 0.13, "kind": "meteor", "dir": dir})
	_attack_cd = float(def["attack_interval"].y) * _cd_mult() + 1.3
	state = EState.WINDUP
	state_time = 0.0
	if rig != null:
		rig.play_windup(_windup_remaining, true)
	AudioManager.play_sfx("boss_roar", -7.0, 1.04, 0.03)


func _spawn_sequence_strike(seq: Dictionary) -> void:
	var player: Node3D = GameManager.player
	if player == null or not is_instance_valid(player):
		return
	var dir := _flat_to_player(player)
	if str(seq["kind"]) == "spike":
		AttackResolver.schedule_enemy_attack(self, _spike_cfg(dir))
	elif str(seq["kind"]) == "meteor":
		var c: Vector3
		if rng.randf() < 0.58:
			c = Vector3(player.global_position.x + rng.randf_range(-3.4, 3.4), 0.0,
				player.global_position.z + rng.randf_range(-2.8, 2.8))
		else:
			c = Vector3(rng.randf_range(-9.2, 9.2), 0.0, rng.randf_range(-5.6, 5.6))
		c = GameConstants.clamp_to_arena(c, 1.2)
		AttackResolver.schedule_enemy_attack(self, {
			"kind": "circle", "center": c, "windup": 1.08, "range": 2.65,
			"damage": _boss_damage() * 0.95, "knockback": 4.2, "hitstun": 0.36,
			"level": GameConstants.HitLevel.HEAVY, "name": "doom_meteor", "source_name": "巴洛尔·末日陨石",
			"dir": Vector3(c.x - global_position.x, 0, c.z - global_position.z).normalized(),
			"color": Color(1.0, 0.4, 0.24), "accent": Color(1.0, 0.8, 0.56), "fx": "boss_meteor",
			"windup_sfx": "", "warn_color": Color(1.0, 0.36, 0.2), "warn_edge": Color(1.0, 0.9, 0.72),
		})


func _on_windup_finished(player: Node3D) -> void:
	super._on_windup_finished(player)


# ─── Phase transitions ──────────────────────────────────────────────────────
func _on_hp_changed_after_hit(hit: HitEvent) -> void:
	if hp <= 0.0 or _phase_transitioning or phase >= max_phase:
		return
	if _phase_shift_count >= max_phase - 1:
		return
	var ratio := hp / max_hp
	if phase == 1 and ratio <= PHASE_THRESHOLDS[0]:
		_start_phase_transition(2, hit)
	elif phase == 2 and ratio <= PHASE_THRESHOLDS[1]:
		_start_phase_transition(3, hit)


func _start_phase_transition(next_phase: int, hit: HitEvent) -> void:
	_phase_transitioning = true
	_phase_invulnerable = true
	_phase_next = next_phase
	_phase_timer = 1.28
	_phase_shift_count += 1
	# Cancel all scheduled attacks from this boss, including queued hazards.
	AttackResolver.cancel_owner(self)
	_pending_volley.clear()
	_dash_pending.clear()
	_sequences.clear()
	_armored_broken = true
	state = EState.STAGGER
	state_time = 0.0
	_stun_remaining = 1.28
	poise = max_poise
	_attack_cd = 0.1
	# Upgrade this hit's feedback to a phase-break cinematic impact.
	hit.impact_frames = 4
	hit.chromatic = 0.92
	hit.distortion = 0.6
	hit.radial_blur = 0.45
	hit.camera_shake = maxf(hit.camera_shake, 0.6)
	hit.hit_level = GameConstants.HitLevel.BREAK
	hit.metadata["phase_break"] = true
	CombatFeedbackManager.cinematic_banner.emit("巴洛尔 · %s" % ("怒火觉醒" if next_phase == 2 else "深渊终幕"),
		"第 %d 阶段" % next_phase, accent)
	AudioManager.play_sfx("phase_shift", -1.0)
	AudioManager.play_sfx("boss_roar", -4.0, 0.9)
	var c := global_position + Vector3(0, 2.3, 0)
	VFXPoolManager.emit_explosion(c, accent, Color(1.0, 0.86, 0.7), 4.2, true, 4)
	VFXPoolManager.shockwave(global_position + Vector3(0, 0.05, 0), Color(1.0, 0.5, 0.42), 7.0, 0.62, 4)
	VFXPoolManager.flash_light(c, Color(1.0, 0.45, 0.36), 6.0, 10.0, 0.6, 4)
	VFXPoolManager.emit_rocks(global_position + Vector3(0, 0.15, 0), Vector3.UP, accent, 16, 1.25)
	PostProcessDirector.request_heat(0.6, 0.5, 4)
	PostProcessDirector.request_chromatic(0.8, 0.22, 5)
	var cm := GameManager.current_room.get("camera_rig") as CameraRig
	if cm != null:
		cm.pulse_fov(3.4, 0.55, 4)
		cm.add_shake(0.55)
	GameManager.notify("巴洛尔 · 进入第 %d 阶段" % next_phase, Color(1.0, 0.55, 0.5))


func _end_phase_transition() -> void:
	phase = _phase_next
	_phase_invulnerable = false
	_phase_transitioning = false
	_armored_broken = false
	poise = max_poise
	_attack_cd = 0.35
	state = EState.CHASE
	_stun_remaining = 0.0
	if rig != null:
		rig.play_hit()
		rig._eye_light.light_energy = 0.55 + 0.25 * phase
	# Phase 2: adds two ground spikes as a hello; phase 3: meteor pressure.
	if phase == 2:
		_sequences.append({"timer": 0.5, "kind": "spike", "dir": _flat_to_player(GameManager.player) if GameManager.player != null else Vector3.FORWARD})
		_sequences.append({"timer": 0.9, "kind": "spike", "dir": _flat_to_player(GameManager.player) if GameManager.player != null else Vector3.FORWARD})
	elif phase == 3:
		_sequences.append({"timer": 0.5, "kind": "meteor", "dir": Vector3.FORWARD})
		_sequences.append({"timer": 0.9, "kind": "meteor", "dir": Vector3.FORWARD})


func _begin_death(hit: HitEvent) -> void:
	if not alive:
		return
	_phase_invulnerable = false
	_phase_transitioning = false
	_sequences.clear()
	_pending_volley.clear()
	_dash_pending.clear()
	_attack_cd = 999.0
	super._begin_death(hit)
	hit.impact_frames = maxi(hit.impact_frames, 4)
	hit.chromatic = maxf(hit.chromatic, 1.0)
	hit.camera_shake = maxf(hit.camera_shake, 0.8)
	hit.radial_blur = maxf(hit.radial_blur, 0.7)
	hit.is_ultimate = true
	# Layered death spectacle timed across ~1.4s.
	for i in 6:
		var idx := i
		VFXPoolManager.delayed_call(0.09 * float(i), func() -> void:
			var off := Vector3(rng.randf_range(-2.0, 2.0), 0.0, rng.randf_range(-1.5, 1.5))
			VFXPoolManager.emit_explosion(global_position + off + Vector3(0, 0.5 + 0.3 * float(idx), 0),
				accent, Color(1.0, 0.86, 0.7), 2.8 + float(idx) * 0.25, idx % 2 == 0, 4)
			VFXPoolManager.flash_light(global_position + Vector3(0, 2.0, 0), Color(1.0, 0.55, 0.4), 5.0, 9.0, 0.4, 4))
	VFXPoolManager.delayed_call(0.62, func() -> void:
		VFXPoolManager.shockwave(Vector3(global_position.x, 0.05, global_position.z), Color(1.0, 0.8, 0.66), 10.5, 0.85, 5)
		VFXPoolManager.emit_particles("mote", global_position + Vector3(0, 2.0, 0), Color(1.0, 0.7, 0.5), Vector3.UP, 3.2, 2.4, 1.8)
		PostProcessDirector.request_heat(0.7, 0.75, 5))
	CombatFeedbackManager.cinematic_banner.emit("深渊领主 · 陨落", "远征达成", Color(1.0, 0.86, 0.64))

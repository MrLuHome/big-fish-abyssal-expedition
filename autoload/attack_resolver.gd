extends Node
## Authoritative combat resolution for player skills and enemy attacks.
## - Damage decisions are independent of VFX: hit tests use XZ geometry only.
## - Multi-hit windows have per-window hit id sets (no double hits per window).
## - Dash sweeps are sampled across the whole dash, not just the pose frame.
## - Delayed areas telegraph the exact radius / cone / line / ring that hits.
## - Buff-triggered waves, shockwaves, burn fields and bounces live here too.

const TELEGRAPH_POOL_SIZE := 28
const DASH_DISTANCE: Dictionary = {"sword": 6.6, "gun": 5.9, "fist": 6.2}
const ENEMY_WARN_FILL := Color(1.0, 0.31, 0.22, 1.0)
const ENEMY_WARN_EDGE := Color(1.0, 0.86, 0.68, 1.0)
const PLAYER_WARN_FILL := Color(1.0, 0.83, 0.52, 1.0)
const PLAYER_WARN_EDGE := Color(1.0, 0.96, 0.86, 1.0)

var _telegraph_root: Node3D
var _telegraphs: Array[Telegraph] = []
var _skills: Dictionary = {}
var _next_skill_id := 1
var _delayed_areas: Array[Dictionary] = []
var _standalone_warnings: Array[Dictionary] = []
var _projectiles: Array[Dictionary] = []
var _burn_zones: Array[Dictionary] = []
var _bonus_hits: Array[Dictionary] = []
var _enemy_attack_id := 1
var _debug_root: Node3D
var _debug_hitboxes: Array[MeshInstance3D] = []
var _debug_ttl: Array[float] = []
var _debug_cursor := 0
var _latest_skill_id := 0
var _total_hits_applied := 0


func _ready() -> void:
	process_priority = -10
	_telegraph_root = Node3D.new()
	_telegraph_root.name = "TelegraphPool"
	add_child(_telegraph_root)
	for i in TELEGRAPH_POOL_SIZE:
		var t := Telegraph.new()
		t.name = "Telegraph%02d" % i
		_telegraph_root.add_child(t)
		_telegraphs.append(t)
	_debug_root = Node3D.new()
	_debug_root.name = "JudgementDebug"
	add_child(_debug_root)
	_build_debug_pool()
	SaveManager.settings_changed.connect(_on_setting_changed)


func _on_setting_changed(key: String, _value: Variant) -> void:
	if key == "show_hitboxes":
		set_debug_enabled(bool(_value))


func set_debug_enabled(enabled: bool) -> void:
	if not enabled:
		_clear_debug_hitboxes()


func _build_debug_pool() -> void:
	var debug_shader: Shader = load("res://shaders/telegraph.gdshader")
	for i in 40:
		var mi := MeshInstance3D.new()
		mi.name = "JudgementDebug%02d" % i
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := ShaderMaterial.new()
		mat.shader = debug_shader
		mat.set_shader_parameter("fill_color", Color(0.16, 1.0, 0.46, 1.0))
		mat.set_shader_parameter("edge_color", Color(0.9, 1.0, 0.84, 1.0))
		mat.set_shader_parameter("progress", 1.0)
		mat.set_shader_parameter("opacity", 0.92)
		mat.set_shader_parameter("intensity", 1.18)
		mat.set_shader_parameter("shape_mode", 0)
		mi.material_override = mat
		mi.visible = false
		_debug_root.add_child(mi)
		_debug_hitboxes.append(mi)
		_debug_ttl.append(0.0)


# ─── Player skill entry (called once from Player after cast_requested) ───────
func begin_skill(skill: SkillData, caster: Node3D, dir: Vector3, aim_point: Vector3) -> Dictionary:
	if skill == null or caster == null or not is_instance_valid(caster):
		return {}
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.0001:
		flat = Vector3(0, 0, 1)
	flat = flat.normalized()
	var start: Vector3 = caster.global_position
	start.y = 0.0
	var aim := GameConstants.clamp_to_arena(Vector3(aim_point.x, 0.0, aim_point.z), 0.6)
	var end_pos := start
	if skill.special == &"dash":
		end_pos = dash_endpoint(str(skill.class_id), start, flat)
	var mult := 1.0
	if caster.has_method("consume_empower_mult"):
		mult = float(caster.consume_empower_mult())
	var inst := {
		"id": _next_skill_id, "skill": skill, "caster": caster, "is_player": true,
		"dir": flat, "aim": aim, "start": start, "end": end_pos, "elapsed": 0.0,
		"hits": [], "events": [], "event_index": 0, "damage_mult": mult,
		"color": skill.vfx_color, "accent": skill.vfx_accent, "hit_any": false,
		"charge_exempt": skill.is_ultimate,
	}
	_next_skill_id += 1
	_latest_skill_id = inst["id"]
	for h in skill.hits:
		var copy: Dictionary = h.duplicate(true)
		copy["_fired"] = false
		copy["_hit_ids"] = {}
		copy["_sfx_played"] = false
		inst["hits"].append(copy)
	var events: Array = []
	for e in skill.events:
		events.append(e)
	events.sort_custom(func(a, b): return float(a["time"]) < float(b["time"]))
	inst["events"] = events
	_skills[inst["id"]] = inst
	return inst


func dash_endpoint(class_id: String, start: Vector3, dir: Vector3) -> Vector3:
	var flat := Vector3(dir.x, 0.0, dir.z).normalized()
	var dist: float = float(DASH_DISTANCE.get(class_id, 6.0))
	var end := start + flat * dist
	var clamped := GameConstants.clamp_to_arena(end, 0.75)
	clamped.y = 0.0
	return clamped


func make_ctx(inst: Dictionary) -> Dictionary:
	return {
		"skill": inst["skill"], "caster": inst["caster"], "dir": inst["dir"], "aim": inst["aim"],
		"start": inst["start"], "end": inst["end"], "color": inst["color"], "accent": inst["accent"],
		"class_id": str(inst["skill"].class_id), "is_player": true, "inst": inst,
	}


# ─── Main tick ──────────────────────────────────────────────────────────────
func _physics_process(delta: float) -> void:
	if delta <= 0.0:
		return
	_tick_skills(delta)
	_tick_delayed_areas(delta)
	_tick_projectiles(delta)
	_tick_burn_zones(delta)
	_tick_bonus_hits(delta)
	_update_debug_hitboxes(delta)


func _skill_caster_alive(inst: Dictionary) -> bool:
	var caster: Node = inst["caster"]
	if caster == null or not is_instance_valid(caster):
		return false
	if inst["is_player"]:
		return not caster.is_dead()
	if caster.has_method("is_alive"):
		return bool(caster.is_alive())
	return true


func _tick_skills(delta: float) -> void:
	for id in _skills.keys():
		var inst: Dictionary = _skills[id]
		var skill: SkillData = inst["skill"]
		inst["elapsed"] = float(inst["elapsed"]) + delta
		var elapsed: float = inst["elapsed"]
		if not _skill_caster_alive(inst):
			_skills.erase(id)
			continue
		var caster: Node3D = inst["caster"]
		# Timed presentation events (pure VFX + SFX; never perform hit tests).
		while int(inst["event_index"]) < inst["events"].size():
			var ev: Dictionary = inst["events"][int(inst["event_index"])]
			if elapsed < float(ev["time"]):
				break
			inst["event_index"] = int(inst["event_index"]) + 1
			SkillFX.play_event(ev, make_ctx(inst))
		# Dash skill: sweep enemies along the whole travel, once per hit window.
		if skill.special == &"dash":
			var dash_from: float = skill.cast_time
			var dash_to: float = skill.cast_time + skill.active_time
			if elapsed >= dash_from and elapsed <= dash_to:
				for hit in inst["hits"]:
					if not bool(hit.get("dash_sweep", true)):
						continue
					if not ["cone", "circle"].has(str(hit.get("shape", ""))):
						continue
					if str(hit.get("center", "caster")) != "caster":
						continue
					if elapsed < float(hit["time"]):
						continue
					_sweep_dash_hit(hit, inst)
		for hit in inst["hits"]:
			if bool(hit["_fired"]) or elapsed < float(hit["time"]):
				continue
			var shape := str(hit.get("shape", "cone"))
			if shape.begins_with("delay_"):
				hit["_fired"] = true
				_schedule_delayed_hit(hit, inst)
			elif shape == "projectile":
				hit["_fired"] = true
				_spawn_player_projectile(hit, inst)
			else:
				hit["_fired"] = true
				_resolve_normal_hit(hit, inst)
		if elapsed > skill.total_time() + 0.8:
			_skills.erase(id)


func _sweep_dash_hit(hit_def: Dictionary, inst: Dictionary) -> void:
	## Continuous overlap check around the moving caster so a dash never tunnels
	## through an enemy between two sampled frames.
	var caster: Node3D = inst["caster"]
	var center: Vector3 = caster.global_position
	var radius := maxf(float(hit_def.get("range", 2.8)), 2.55) * 0.94
	var ids: Dictionary = hit_def["_hit_ids"]
	for enemy in _enemy_targets():
		var eid: int = enemy.get_instance_id()
		if ids.has(eid):
			continue
		var ep: Vector3 = enemy.global_position
		if Vector2(ep.x - center.x, ep.z - center.z).length() <= radius + enemy.get_hurt_radius():
			var pos: Vector3 = ep + Vector3(0, enemy.get_hit_height(), 0)
			var h := _apply_enemy_hit_def(inst, hit_def, enemy, pos, inst["dir"], {})
			if h != null:
				ids[eid] = true
				inst["hit_any"] = true


func _resolve_normal_hit(hit_def: Dictionary, inst: Dictionary) -> void:
	var caster: Node3D = inst["caster"]
	var shape := str(hit_def.get("shape", "cone"))
	var center: Vector3 = caster.global_position
	var dir: Vector3 = inst["dir"]
	var any_target := false
	var suppress := shape == "circle"
	# Immediate (non-telegraphed) hits may still request a one-off shared hit FX.
	# Delayed hits call their FX from _detonate_player_area instead.
	var immediate_fx := str(hit_def.get("fx", ""))
	if immediate_fx != "" and not bool(hit_def.get("_immediate_fx_done", false)):
		hit_def["_immediate_fx_done"] = true
		SkillFX.play_hit_fx(immediate_fx, make_ctx(inst), center, hit_def)
	for enemy in _enemy_targets():
		var eid: int = enemy.get_instance_id()
		if (hit_def["_hit_ids"] as Dictionary).has(eid):
			continue
		if not _shape_contains(shape, center, dir, hit_def, enemy.global_position, enemy.get_hurt_radius()):
			continue
		var hp: Vector3 = enemy.global_position + Vector3(0, enemy.get_hit_height(), 0)
		var away := Vector3(enemy.global_position.x - center.x, 0, enemy.global_position.z - center.z)
		if away.length_squared() < 0.0004:
			away = dir
		var h := _apply_enemy_hit_def(inst, hit_def, enemy, hp, away.normalized(),
			{"suppress_event_decal": suppress})
		if h != null:
			(hit_def["_hit_ids"] as Dictionary)[eid] = true
			any_target = true
			inst["hit_any"] = true
	if shape == "circle":
		_spawn_center_decal(hit_def, inst, center)
	_debug_area(shape, center, dir, float(hit_def.get("range", hit_def.get("radius", 1.0))),
		float(hit_def.get("angle", 90.0)), float(hit_def.get("length", hit_def.get("range", 1.0))),
		float(hit_def.get("width", 1.5)), Color(0.35, 0.95, 0.7))
	if any_target:
		_play_hit_sfx_once(hit_def, inst)


func _play_hit_sfx_once(hit_def: Dictionary, inst: Dictionary) -> void:
	if bool(hit_def.get("_sfx_played", false)):
		return
	hit_def["_sfx_played"] = true
	var sfx_name := str(hit_def.get("sfx", ""))
	if sfx_name != "":
		AudioManager.play_sfx(sfx_name, -2.5, 1.0, 0.04)


# ─── Geometry helpers ───────────────────────────────────────────────────────
func _enemy_targets() -> Array:
	var room: Node = GameManager.current_room
	if room == null or not is_instance_valid(room):
		return []
	if room.has_method("get_alive_enemies"):
		return room.get_alive_enemies()
	return []


func _shape_contains(shape: String, center: Vector3, dir: Vector3, hit_def: Dictionary,
		target_pos: Vector3, target_radius: float) -> bool:
	var rel := Vector2(target_pos.x - center.x, target_pos.z - center.z)
	var distance := rel.length()
	var direction := Vector2(dir.x, dir.z)
	if direction.length_squared() < 0.0001:
		direction = Vector2(0, 1)
	direction = direction.normalized()
	match shape:
		"circle", "delay_circle":
			return distance <= float(hit_def.get("radius", hit_def.get("range", 1.0))) + target_radius
		"cone", "delay_cone":
			var reach := float(hit_def.get("range", hit_def.get("radius", 3.0))) + target_radius
			if distance > reach:
				return false
			if distance <= target_radius + 0.55:
				return true
			var angle_deg := float(hit_def.get("angle", 90.0))
			var to_target := rel.normalized()
			var cos_limit := cos(deg_to_rad((angle_deg + rad_to_deg(asin(clampf(target_radius / maxf(distance, 0.01), 0.0, 1.0)))) * 0.5))
			# The above widens the wedge slightly for edge-hugging bodies.
			return to_target.dot(direction) >= cos_limit
		"line", "delay_line":
			var length := float(hit_def.get("length", hit_def.get("range", 6.0)))
			var width := float(hit_def.get("width", 1.5))
			var forward := rel.dot(direction)
			if forward < -target_radius * 0.75 or forward > length + target_radius:
				return false
			var lateral := absf(direction.x * rel.y - direction.y * rel.x)
			return lateral <= width * 0.5 + target_radius
		"ring", "delay_ring":
			var outer := float(hit_def.get("radius", hit_def.get("range", 4.0)))
			var inner := float(hit_def.get("inner", outer * 0.45))
			return distance <= outer + target_radius and distance >= inner - target_radius
	return false


# ─── Hit application ────────────────────────────────────────────────────────
func _apply_enemy_hit_def(inst: Dictionary, hit_def: Dictionary, target: Node3D,
		hit_pos: Vector3, hit_dir: Vector3, overrides: Dictionary = {}, run_after: bool = true) -> HitEvent:
	if target == null or not is_instance_valid(target) or not target.has_method("apply_hit"):
		return null
	if not target.is_alive():
		return null
	var skill: SkillData = inst["skill"]
	var lvl := int(overrides.get("level", hit_def.get("level", GameConstants.HitLevel.LIGHT)))
	var hit := HitEvent.new()
	hit.attacker = inst["caster"]
	hit.target = target
	hit.hit_position = hit_pos
	hit.hit_direction = hit_dir
	hit.source_is_player = true
	hit.hit_level = clampi(lvl, 0, GameConstants.HitLevel.size() - 1)
	hit.hitstun = float(hit_def.get("hitstun", 0.15))
	hit.knockback = float(hit_def.get("knockback", 0.0))
	hit.launch = float(hit_def.get("launch", 0.0))
	hit.pull = float(hit_def.get("pull", 0.0))
	hit.poise_damage = float(hit_def.get("poise", 10.0))
	hit.attack_type = StringName(overrides.get("attack_type", hit_def.get("attack_type", skill.id)))
	hit.attack_slot = StringName(overrides.get("attack_slot", hit_def.get("attack_slot", skill.slot)))
	hit.attack_class = StringName(overrides.get("attack_class", hit_def.get("attack_class", skill.class_id)))
	hit.skill_id = skill.id
	hit.impact_color = inst["color"]
	hit.impact_accent = inst["accent"]
	hit.is_ultimate = bool(hit_def.get("is_ultimate", false))
	hit.impact_frames = int(hit_def.get("impact_frames", 0))
	var high_tier := lvl >= GameConstants.HitLevel.HEAVY
	hit.chromatic = float(hit_def.get("chromatic", skill.chromatic if high_tier else -1.0))
	hit.distortion = float(hit_def.get("distortion", skill.distortion if high_tier else -1.0))
	hit.radial_blur = float(hit_def.get("radial_blur", skill.radial_blur if high_tier else 0.0))
	hit.camera_shake = float(hit_def.get("camera_shake", skill.camera_impact if high_tier else -1.0))
	hit.hitstop_duration = float(hit_def.get("hitstop_duration", -1.0))
	hit.fx_kind = str(hit_def.get("fx", ""))
	hit.metadata["charge_exempt"] = bool(inst.get("charge_exempt", false))
	hit.metadata["explosive"] = bool(hit_def.get("explosive", false))
	if not bool(overrides.get("suppress_event_decal", false)):
		hit.decal_kind = str(hit_def.get("decal", ""))
		if hit.decal_kind != "" and str(hit_def.get("decal_at", "")) == "line":
			hit.decal_pos = (target.global_position * 0.65 + inst["caster"].global_position * 0.35).snapped(Vector3(0.1, 0.1, 0.1))
			hit.decal_pos.y = 0.0
		else:
			hit.decal_pos = Vector3(target.global_position.x, 0.0, target.global_position.z)
		hit.decal_yaw = atan2(inst["dir"].x, -inst["dir"].z)
	# Damage roll ------------------------------------------------------------
	if overrides.has("damage_override"):
		hit.damage = float(overrides["damage_override"])
		hit.is_critical = bool(overrides.get("crit_override", false))
	else:
		var dmg := float(hit_def.get("damage", 0.0))
		if not bool(hit_def.get("_pre_scaled", false)):
			dmg *= float(inst.get("damage_mult", 1.0)) * GameManager.damage_mult
		if not bool(hit_def.get("no_crit", false)):
			hit.is_critical = randf() < GameManager.crit_chance
			if hit.is_critical:
				dmg *= GameManager.crit_mult
		hit.damage = dmg
	if hit.damage <= 0.0:
		return null
	# Boon: armor break adds poise damage to any heavy-tagged skill hit.
	if GameManager.buff_stacks(&"armor_break") > 0 and skill.tags.has(&"heavy") and not bool(hit_def.get("_buff_hit", false)):
		hit.poise_damage *= 1.45 if GameManager.buff_stacks(&"armor_break") == 1 else 1.80
	# Fist passive: heavy-class strikes shatter more guard.
	if hit.attack_class == &"fist" and not hit_def.has("_buff_hit") and lvl >= GameConstants.HitLevel.HEAVY:
		hit.poise_damage *= 1.15
	if not target.apply_hit(hit):
		return null
	# Ranged "灼热"? Not implemented as a status; crit bonus is applied in GameManager.
	CombatFeedbackManager.dispatch(hit)
	_total_hits_applied += 1
	if run_after and inst["is_player"]:
		_after_player_hit(inst, hit_def, target, hit)
	return hit


func _after_player_hit(inst: Dictionary, hit_def: Dictionary, target: Node3D, applied: HitEvent) -> void:
	var skill: SkillData = inst["skill"]
	if bool(hit_def.get("_buff_hit", false)):
		return
	# 锋刃共鸣: every third hit with a basic-tagged skill fires a piercing wave.
	if skill.tags.has(&"basic"):
		var stacks := GameManager.buff_stacks(&"blade_resonance")
		if stacks > 0:
			var caster: Node = inst["caster"]
			caster.resonance_counter = int(caster.get("resonance_counter")) + 1
			if int(caster.resonance_counter) >= 3:
				caster.resonance_counter = 0
				_spawn_resonant_wave(inst, stacks)
	# 破甲冲击: heavy-tagged skill hits leave the target vulnerable.
	if skill.tags.has(&"heavy"):
		var stacks := GameManager.buff_stacks(&"armor_break")
		if stacks > 0 and target.has_method("apply_vulnerability"):
			target.apply_vulnerability(1.15 if stacks == 1 else 1.25, 4.0 if stacks == 1 else 5.0)
		# 震荡余波: one delayed shockwave per heavy attack.
		var after_stacks := GameManager.buff_stacks(&"shock_after")
		if after_stacks > 0 and not bool(inst.get("shock_done", false)):
			inst["shock_done"] = true
			var base_dmg := float(hit_def.get("damage", 0.0)) * float(inst.get("damage_mult", 1.0)) * GameManager.damage_mult
			var bonus_dmg := base_dmg * (0.55 if after_stacks == 1 else 0.80)
			var bonus_def := {
				"shape": "circle", "radius": 3.0 if after_stacks == 1 else 3.7, "level": GameConstants.HitLevel.HEAVY,
				"damage": bonus_dmg, "knockback": 3.4, "hitstun": 0.26, "poise": 16.0,
				"launch": 2.8 if after_stacks >= 2 else 0.0, "_pre_scaled": true, "_buff_hit": true,
				"no_crit": true, "fx": "shock_after", "decal": "ring", "decal_size": 3.0,
				"hitstop_duration": 0.035, "camera_shake": 0.22, "chromatic": 0.34, "distortion": 0.0,
			}
			_push_bonus_area(inst, Vector3(target.global_position.x, 0.0, target.global_position.z), bonus_def, 0.35)
	# 连锁弹射: gun skill hits bounce to nearby enemies.
	if skill.class_id == &"gun" and not skill.tags.has(&"basic"):
		if GameManager.buff_stacks(&"chain_bounce") > 0:
			_queue_bounce(inst, applied, [], 1)


func _spawn_resonant_wave(inst: Dictionary, stacks: int) -> void:
	var caster: Node3D = inst["caster"]
	var dir: Vector3 = inst["dir"]
	var color: Color = inst["color"]
	var wave_damage := (16.0 if stacks == 1 else 25.0) * GameManager.damage_mult
	var hit_def := {
		"level": GameConstants.HitLevel.LIGHT if stacks == 1 else GameConstants.HitLevel.HEAVY,
		"damage": wave_damage, "_pre_scaled": true, "_buff_hit": true,
		"knockback": 2.4, "hitstun": 0.18, "poise": 14.0 if stacks == 1 else 22.0,
		"attack_type": &"buff_blade_wave", "attack_slot": &"buff", "decal": "slash",
		"impact_frames": 0, "no_crit": true, "hitstop_duration": 0.0, "camera_shake": 0.07,
	}
	var origin := caster.global_position + Vector3(0, 1.0, 0) + dir * 0.9
	_projectiles.append({
		"team": "player", "pos": origin, "dir": dir, "speed": 23.0, "radius": 0.95 if stacks == 1 else 1.25,
		"lifetime": 0.72, "t": 0.0, "hits_left": 99, "hit_ids": {}, "hit_def": hit_def, "inst": inst,
		"visual": "sword_wave", "color": color, "accent": inst["accent"], "priority": 2,
		"explosive_radius": 0.0, "explosive_damage": 0.0, "extra_scale": 1.0 if stacks == 1 else 1.25,
		"trail_timer": 0.0, "homing": 0.0, "no_bounce": true, "start_pos": origin,
	})
	VFXPoolManager.slash_arc(caster.global_position, dir, 4.0, 0.75, 95.0, color, inst["accent"], -0.2, false, 0.28, 0.95, 2)
	AudioManager.play_sfx("swing_light_2", -4.0, 0.9)


func _queue_bounce(inst: Dictionary, hit: HitEvent, visited: Array, depth_limit: int) -> void:
	var target: Node3D = hit.target
	if target == null or not is_instance_valid(target):
		return
	var stacks := GameManager.buff_stacks(&"chain_bounce")
	if stacks <= 0:
		return
	var max_hops := 2 if stacks == 1 else 3
	var used: Array = visited.duplicate()
	used.append(target.get_instance_id())
	# Find nearest targets first; each hop continues from the newest victim.
	for hop in max_hops:
		if _bonus_hits.size() > 18:
			break
		var best: Node3D = null
		var best_d := 5.8 * 5.8
		for enemy in _enemy_targets():
			if used.has(enemy.get_instance_id()):
				continue
			var d2 := Vector2(enemy.global_position.x - target.global_position.x, enemy.global_position.z - target.global_position.z).length_squared()
			if d2 < best_d and d2 > 0.04:
				best_d = d2
				best = enemy
		if best == null:
			break
		used.append(best.get_instance_id())
		var frac := 0.50 if stacks == 1 else 0.65
		_bonus_hits.append({
			"timer": 0.08 + hop * 0.095, "inst": inst, "target": best,
			"damage": hit.damage * frac, "max_hops": max_hops, "depth": hop + 1,
			"visited": used.duplicate(), "source_pos": target.global_position,
			"color": inst["color"], "accent": inst["accent"], "class_id": inst["skill"].class_id,
			"priority": 2,
		})
		target = best


func _tick_bonus_hits(delta: float) -> void:
	for i in range(_bonus_hits.size() - 1, -1, -1):
		# Nested hit reactions can legitimately cancel an owner's pending attacks,
		# shrinking this array mid-loop; skip stale indices.
		if i >= _bonus_hits.size():
			continue
		var e: Dictionary = _bonus_hits[i]
		e["timer"] = float(e["timer"]) - delta
		if float(e["timer"]) > 0.0:
			continue
		_bonus_hits.remove_at(i)
		var inst: Dictionary = e["inst"]
		if not _skill_caster_alive(inst):
			continue
		var target: Node3D = e["target"]
		if target == null or not is_instance_valid(target) or not target.is_alive():
			continue
		var from_pos: Vector3 = e["source_pos"]
		var tp: Vector3 = target.global_position + Vector3(0, 1.0, 0)
		# Visual electric/ember arc from previous victim to the next.
		VFXPoolManager.tracer(from_pos + Vector3(0, 1.0, 0), tp, e["color"].lerp(Color.WHITE, 0.25), 0.12, 0.14, 2, 4.2)
		VFXPoolManager.flash_light(tp, e["color"], 1.8, 3.2, 0.15, 2)
		var bounce_def := {
			"level": GameConstants.HitLevel.LIGHT, "damage": e["damage"], "_pre_scaled": true, "_buff_hit": true,
			"knockback": 1.4, "hitstun": 0.12, "poise": 5.0, "no_crit": true, "hitstop_duration": 0.0,
			"camera_shake": 0.0, "decal": "", "attack_type": &"gun_bounce", "attack_slot": &"buff",
			"attack_class": e["class_id"],
		}
		var h := _apply_enemy_hit_def(inst, bounce_def, target, tp, Vector3(tp.x - from_pos.x, 0, tp.z - from_pos.z).normalized(),
			{"damage_override": float(e["damage"]), "crit_override": false}, false)
		if h != null and int(e["depth"]) < int(e["max_hops"]):
			var visited: Array = e["visited"]
			var next_best: Node3D = null
			var next_d := 5.8 * 5.8
			for enemy in _enemy_targets():
				if visited.has(enemy.get_instance_id()):
					continue
				var d2 := Vector2(enemy.global_position.x - target.global_position.x, enemy.global_position.z - target.global_position.z).length_squared()
				if d2 < next_d and d2 > 0.04:
					next_d = d2
					next_best = enemy
			if next_best != null:
				visited.append(next_best.get_instance_id())
				_bonus_hits.append({
					"timer": 0.095, "inst": inst, "target": next_best, "damage": float(e["damage"]) * (0.68 if GameManager.buff_stacks(&"chain_bounce") == 1 else 0.78),
					"max_hops": int(e["max_hops"]), "depth": int(e["depth"]) + 1, "visited": visited.duplicate(),
					"source_pos": target.global_position, "color": e["color"], "accent": e["accent"], "class_id": e["class_id"], "priority": 2,
				})


# ─── Delayed areas and telegraphs ───────────────────────────────────────────
func _acquire_telegraph() -> Telegraph:
	for t in _telegraphs:
		if not t.active:
			return t
	# All busy: steal the one closest to finishing.
	var chosen := 0
	var best_ratio := -1.0
	for i in _telegraphs.size():
		var t := _telegraphs[i]
		var ratio := t.elapsed / maxf(t.duration, 0.01)
		if ratio > best_ratio:
			best_ratio = ratio
			chosen = i
	_telegraphs[chosen].release()
	return _telegraphs[chosen]


func _show_telegraph(shape: String, center: Vector3, dir: Vector3, radius: float,
		angle_deg: float, length: float, width: float, inner_ratio: float, color: Color,
		accent: Color, duration: float, opacity: float = 1.0) -> Telegraph:
	var t := _acquire_telegraph()
	t.setup(shape, center, dir, radius, angle_deg, length, width, inner_ratio, color, accent, duration, opacity)
	return t


func _resolve_at_position(hit_def: Dictionary, inst: Dictionary) -> Vector3:
	## Target point for a delay/teleport hit. Captured once at telegraph time so
	## the warning circle and the real detonation can never disagree.
	var caster: Node3D = inst["caster"]
	var at := str(hit_def.get("at", "aim"))
	var jitter := float(hit_def.get("jitter", 0.0))
	var pos: Vector3 = inst["aim"]
	match at:
		"caster":
			pos = Vector3(inst["start"].x, 0.0, inst["start"].z)
		"endpoint":
			pos = inst["end"]
		"front":
			# Mid-action keyboard anchors: straight ahead (or laterally offset)
			# from the cast origin along the facing direction.
			var right_f := Vector3(inst["dir"].z, 0.0, -inst["dir"].x)
			pos = (Vector3(inst["start"].x, 0.0, inst["start"].z) + inst["dir"] * float(hit_def.get("distance", 4.0))
				+ right_f * float(hit_def.get("lateral", 0.0)))
		"aim_offset":
			var right_a := Vector3(inst["dir"].z, 0.0, -inst["dir"].x)
			pos = (inst["aim"] + inst["dir"] * float(hit_def.get("distance", 0.0))
				+ right_a * float(hit_def.get("lateral", 0.0)))
		"aim", "aim_cluster":
			pos = inst["aim"]
		"random_arena":
			var targets := _enemy_targets()
			if targets.size() > 0 and randf() < 0.7:
				var pick: Node3D = targets[randi_range(0, targets.size() - 1)]
				pos = pick.global_position
			else:
				pos = Vector3(randf_range(-9.6, 9.6), 0.0, randf_range(-6.0, 6.0))
		_:
			pos = inst["aim"]
	pos.y = 0.0
	if jitter > 0.0:
		var a := randf() * TAU
		var r := sqrt(randf()) * jitter
		pos.x += cos(a) * r
		pos.z += sin(a) * r
	return Vector3(clampf(pos.x, -GameConstants.ROOM_HALF_EXTENTS.x + 0.5, GameConstants.ROOM_HALF_EXTENTS.x - 0.5), 0.0,
		clampf(pos.z, -GameConstants.ROOM_HALF_EXTENTS.y + 0.45, GameConstants.ROOM_HALF_EXTENTS.y - 0.45))


func _schedule_delayed_hit(hit_def: Dictionary, inst: Dictionary) -> void:
	var center := _resolve_at_position(hit_def, inst)
	var delay := float(hit_def.get("delay", 0.3))
	var shape := str(hit_def.shape).trim_prefix("delay_")
	var radius := float(hit_def.get("radius", 3.0))
	var inner_ratio := float(hit_def.get("inner", 0.0)) / maxf(radius, 0.001)
	var telegraph_shape := shape
	if shape != "cone" and shape != "line" and shape != "ring":
		telegraph_shape = "circle"
	if shape == "ring" and inner_ratio <= 0.0:
		telegraph_shape = "ring"
		inner_ratio = float(hit_def.get("inner_ratio", 0.55))
	var teleg := _show_telegraph(telegraph_shape, center, inst["dir"], radius,
		float(hit_def.get("angle", 90.0)), float(hit_def.get("length", radius)), float(hit_def.get("width", 2.0)),
		inner_ratio, PLAYER_WARN_FILL.lerp(inst["color"], 0.55), PLAYER_WARN_EDGE, delay)
	hit_def["_center"] = center
	_delayed_areas.append({
		"timer": delay, "hit": hit_def, "inst": inst, "center": center, "dir": inst["dir"],
		"shape": shape, "owner": inst["caster"], "is_player": true, "telegraph": teleg,
		"priority": 1, "color": inst["color"], "accent": inst["accent"], "burn": bool(hit_def.get("explosive", false)),
	})
	_debug_area(telegraph_shape, center, inst["dir"], radius, float(hit_def.get("angle", 90.0)),
		float(hit_def.get("length", radius)), float(hit_def.get("width", 2.0)), inst["color"])
	# Small predictive light at the telegraph center so the player can see it in the dark.
	VFXPoolManager.spawn_flare(center + Vector3(0, 0.16, 0), inst["color"].lerp(inst["accent"], 0.4), 0.9, delay * 0.6, 0.55, 0)


func _push_bonus_area(inst: Dictionary, center: Vector3, hit_def: Dictionary, delay: float) -> void:
	hit_def["shape"] = str(hit_def.get("shape", "circle"))
	hit_def["_center"] = center
	_delayed_areas.append({
		"timer": delay, "hit": hit_def, "inst": inst, "center": center, "dir": inst["dir"],
		"shape": hit_def["shape"], "owner": inst["caster"], "is_player": true, "telegraph": null,
		"priority": 2, "color": inst["color"], "accent": inst["accent"], "burn": false, "bonus": true,
	})


func _owner_alive(owner: Node, is_player: bool) -> bool:
	if owner == null or not is_instance_valid(owner):
		return false
	if is_player:
		return not owner.is_dead() and GameManager.run_state != GameConstants.RunState.GAME_OVER
	if owner.has_method("is_alive"):
		return bool(owner.is_alive())
	return true


func _tick_delayed_areas(delta: float) -> void:
	for i in range(_delayed_areas.size() - 1, -1, -1):
		var area: Dictionary = _delayed_areas[i]
		area["timer"] = float(area["timer"]) - delta
		if float(area["timer"]) > 0.0:
			continue
		_delayed_areas.remove_at(i)
		var teleg: Telegraph = area.get("telegraph")
		if teleg != null and is_instance_valid(teleg):
			teleg.release()
		if not _owner_alive(area["owner"], bool(area["is_player"])):
			continue
		if area["is_player"]:
			_detonate_player_area(area)
		else:
			_detonate_enemy_area(area)


func _detonate_player_area(area: Dictionary) -> void:
	var inst: Dictionary = area["inst"]
	var hit_def: Dictionary = area["hit"]
	var center: Vector3 = area["center"]
	var shape: String = area["shape"]
	var dir: Vector3 = area["dir"]
	var fx := str(hit_def.get("fx", ""))
	if fx != "":
		SkillFX.play_hit_fx(fx, make_ctx(inst), center, hit_def)
	_play_hit_sfx_once(hit_def, inst)
	# Persistent residue uses the warning's exact center.
	if not area.get("bonus", false):
		_spawn_center_decal(hit_def, inst, center)
	if bool(area.get("burn", false)):
		_maybe_add_burn_zone(center, hit_def, inst)
	for enemy in _enemy_targets():
		if not _shape_contains(shape, center, dir, hit_def, enemy.global_position, enemy.get_hurt_radius()):
			continue
		var hp: Vector3 = enemy.global_position + Vector3(0, enemy.get_hit_height(), 0)
		var away := Vector3(enemy.global_position.x - center.x, 0, enemy.global_position.z - center.z)
		if away.length_squared() < 0.0004:
			away = Vector3.UP
		away = away.normalized()
		if float(hit_def.get("pull", 0.0)) > 0.0:
			# Pull skills aim impulses toward the area centre.
			away = -away
		_apply_enemy_hit_def(inst, hit_def, enemy, hp, away, {"suppress_event_decal": true})


func _spawn_center_decal(hit_def: Dictionary, inst: Dictionary, center: Vector3) -> void:
	var kind := str(hit_def.get("decal", ""))
	if kind == "":
		return
	var yaw := atan2(inst["dir"].x, -inst["dir"].z)
	var size := float(hit_def.get("decal_size", 0.0))
	var length_scale := 1.0
	var life := 11.0
	if size <= 0.0:
		match kind:
			"crack_blue":
				size = 3.5 if bool(hit_def.get("is_ultimate", false)) else 2.9
			"crack_orange":
				size = 4.6 if bool(hit_def.get("is_ultimate", false)) else 3.4
				life = 13.0
			"scorch":
				size = 3.5
				life = 11.0
			"slash":
				size = 2.5
				length_scale = 1.6
				life = 8.5
			"ring":
				size = 4.6
				life = 8.0
			"sword_lines":
				size = 8.2
				life = 12.0
			_:
				size = 3.0
	var color: Color = inst["color"]
	var hot := float(hit_def.get("decal_energy", 4.2))
	var priority := int(hit_def.get("level", 1)) + (3 if bool(hit_def.get("is_ultimate", false)) else 0)
	DecalManager.spawn(kind, Vector3(center.x, 0.0, center.z), yaw, size, color, priority, life, length_scale, hot)
	if bool(hit_def.get("is_ultimate", false)) and str(inst["skill"].class_id) == "sword":
		DecalManager.spawn("sword_lines", Vector3(center.x, 0.0, center.z), yaw + 0.4, 8.8, color, 7, 13.0, 1.0, 4.8)
	elif str(inst["skill"].class_id) == "fist" and kind == "crack_orange":
		DecalManager.spawn("scorch", Vector3(center.x, 0.0, center.z), yaw, size * 0.88, color, priority, life, 1.0, 2.4)


# ─── Player projectiles ─────────────────────────────────────────────────────
func _spawn_player_projectile(hit_def: Dictionary, inst: Dictionary) -> void:
	var caster: Node3D = inst["caster"]
	var dir: Vector3 = inst["dir"]
	var spread_deg := float(hit_def.get("spread", 0.0))
	if absf(spread_deg) > 0.01:
		dir = dir.rotated(Vector3.UP, -deg_to_rad(spread_deg)).normalized()
	var right := Vector3(dir.z, 0, -dir.x)
	var lateral := float(hit_def.get("lateral", 0.0))
	var origin: Vector3 = caster.global_position + Vector3(0, 1.02, 0) + dir * 0.95 + right * lateral
	var is_rocket := str(hit_def.get("fx", "")) == "rocket"
	var proj := {
		"team": "player", "pos": origin, "dir": dir, "speed": float(hit_def.get("speed", 30.0)),
		"radius": float(hit_def.get("radius", 0.5)), "lifetime": float(hit_def.get("lifetime", 0.9)),
		"t": 0.0, "hits_left": int(hit_def.get("pierce", 0)) + 1, "hit_ids": {}, "hit_def": hit_def,
		"inst": inst, "visual": "rocket" if is_rocket else "bullet", "color": inst["color"], "accent": inst["accent"],
		"priority": 1, "explosive_radius": float(hit_def.get("eff_radius", 0.0)),
		"explosive_damage": float(hit_def.get("eff_damage", 0.0)),
		"extra_scale": float(hit_def.get("scale_extra", 1.0)), "trail_timer": 0.0, "homing": 0.0,
		"start_pos": origin, "no_bounce": bool(hit_def.get("_buff_hit", false)), "burn": bool(hit_def.get("explosive", false)),
	}
	_projectiles.append(proj)
	# Muzzle pop: short bright flare + light.
	VFXPoolManager.spawn_flare(origin + dir * 0.22, inst["accent"], 0.95 if not is_rocket else 1.8, 0.085,
		3.5 if not is_rocket else 5.0, 1, "cross")
	VFXPoolManager.flash_light(origin + dir * 0.55, inst["color"], 2.5 if not is_rocket else 4.0, 4.5, 0.085, 1)


func _tick_projectiles(delta: float) -> void:
	for i in range(_projectiles.size() - 1, -1, -1):
		var p: Dictionary = _projectiles[i]
		p["t"] = float(p["t"]) + delta
		var pos: Vector3 = p["pos"]
		var prev_pos := pos
		var dir: Vector3 = p["dir"]
		# Homing (boss orbs)
		if float(p.get("homing", 0.0)) > 0.0 and p["team"] == "enemy" and GameManager.player != null and is_instance_valid(GameManager.player):
			var target_pos: Vector3 = GameManager.player.global_position + Vector3(0, 1.05, 0)
			var desired := (target_pos - pos)
			desired.y = 0.0
			if desired.length_squared() > 0.01:
				desired = desired.normalized()
				var turn := clampf(float(p["homing"]) * delta, 0.0, 0.6)
				dir = (dir + desired * turn).normalized()
				p["dir"] = dir
		pos += dir * float(p["speed"]) * delta
		p["pos"] = pos
		# Visual trail (pooled, no persistent nodes per projectile)
		if p["team"] == "player":
			var visual := str(p["visual"])
			if visual == "rocket":
				VFXPoolManager.tracer(prev_pos, pos, p["color"], 0.24, 0.16, 2, 4.4)
				VFXPoolManager.tracer(prev_pos, pos + dir * 0.6, Color(0.92, 0.88, 0.8), 0.1, 0.22, 1, 2.0)
				p["trail_timer"] = float(p["trail_timer"]) - delta
				if float(p["trail_timer"]) <= 0.0:
					p["trail_timer"] = 0.065
					VFXPoolManager.emit_particles("smoke", pos - dir * 0.25, Color(0.6, 0.58, 0.54), Vector3.UP, 0.15, 0.8, 0.45, 80.0)
					VFXPoolManager.emit_sparks(pos - dir * 0.15, p["accent"], -dir + Vector3.UP * 0.2, 0.12, 0.6)
			elif visual == "sword_wave":
				VFXPoolManager.tracer(prev_pos, pos + dir * 0.5, p["color"], 0.45, 0.1, 2, 3.2)
				VFXPoolManager.tracer(prev_pos, pos + dir * 0.5, p["accent"], 0.12, 0.14, 2, 4.5)
			else:
				VFXPoolManager.tracer(prev_pos - dir * 0.35, pos + dir * 0.4, p["accent"], 0.085 if bool(p["hit_def"].get("big", false)) == false else 0.17, 0.075, 1, 4.2)
				if randf() < 0.4:
					VFXPoolManager.emit_sparks(pos, p["color"], dir + Vector3.UP * 0.1, 0.05, 0.25)
		else:
			# enemy glow orb / bone shard
			if str(p.get("visual", "orb")) == "orb":
				VFXPoolManager.tracer(prev_pos, pos, p["color"], 0.3, 0.12, 1, 2.4)
				p["trail_timer"] = float(p["trail_timer"]) - delta
				if float(p["trail_timer"]) <= 0.0:
					p["trail_timer"] = 0.05
					VFXPoolManager.spawn_flare(pos, p["accent"], 0.95, 0.16, 3.0, 1, "glow")
					VFXPoolManager.flash_light(pos, p["color"], 1.5, 3.4, 0.15, 1)
			else:
				VFXPoolManager.tracer(prev_pos, pos + dir * 0.2, p["color"], 0.15, 0.12, 1, 3.0)
		# Lifetime / arena exit
		var bounds_ok: bool = absf(pos.x) < GameConstants.ROOM_HALF_EXTENTS.x + 3.0 and absf(pos.z) < GameConstants.ROOM_HALF_EXTENTS.y + 3.0
		if float(p["t"]) >= float(p["lifetime"]) or not bounds_ok:
			if p["team"] == "player" and float(p.get("explosive_radius", 0.0)) > 0.0 and bounds_ok:
				_explode_player_projectile(p, pos)
			if bounds_ok and p.get("hit_def") != null and float(p["t"]) < float(p["lifetime"]):
				if str(p.get("visual", "")) in ["bullet", "sword_wave"] and bounds_ok:
					VFXPoolManager.emit_sparks(pos, p["color"], -dir, 0.15, 0.6)
			_projectiles.remove_at(i)
			continue
		if p["team"] == "player":
			if _projectile_hits_enemies(p, i):
				continue
		else:
			if _projectile_hits_player(p, i):
				continue


func _projectile_hits_enemies(p: Dictionary, index: int) -> bool:
	var pos: Vector3 = p["pos"]
	var hit_def: Dictionary = p["hit_def"]
	for enemy in _enemy_targets():
		var eid: int = enemy.get_instance_id()
		if (p["hit_ids"] as Dictionary).has(eid):
			continue
		var ep: Vector3 = enemy.global_position
		if Vector2(pos.x - ep.x, pos.z - ep.z).length() > float(p["radius"]) + enemy.get_hurt_radius():
			continue
		(p["hit_ids"] as Dictionary)[eid] = true
		var inst: Dictionary = p["inst"]
		var hp: Vector3 = ep + Vector3(0, enemy.get_hit_height(), 0)
		var h := _apply_enemy_hit_def(inst, hit_def, enemy, hp, p["dir"], {}, not bool(p["no_bounce"]))
		if h == null:
			continue
		inst["hit_any"] = true
		_play_hit_sfx_once(hit_def, inst)
		var explode_radius := float(p.get("explosive_radius", 0.0))
		if explode_radius > 0.0:
			_explode_player_projectile(p, pos)
			_projectiles.remove_at(index)
			return true
		p["hits_left"] = int(p["hits_left"]) - 1
		if int(p["hits_left"]) <= 0:
			_projectiles.remove_at(index)
			return true
		if str(p["visual"]) == "bullet":
			VFXPoolManager.emit_sparks(pos, p["color"], -p["dir"] + Vector3.UP * 0.3, 0.3, 0.8)
	# Arena bounds: bullets are stopped by the wall plane with a small spark.
	var pos2: Vector3 = p["pos"]
	if absf(pos2.x) > GameConstants.ROOM_HALF_EXTENTS.x or absf(pos2.z) > GameConstants.ROOM_HALF_EXTENTS.y:
		if float(p.get("explosive_radius", 0.0)) > 0.0:
			_explode_player_projectile(p, pos2)
		VFXPoolManager.emit_sparks(pos2, p["color"], -p["dir"], 0.25, 0.7)
		_projectiles.remove_at(index)
		return true
	return false


func _explode_player_projectile(p: Dictionary, at: Vector3) -> void:
	var inst: Dictionary = p["inst"]
	var radius := float(p.get("explosive_radius", 0.0))
	if radius <= 0.0:
		return
	var center := Vector3(at.x, 0.0, at.z)
	var hit_def: Dictionary = p["hit_def"]
	var ex_def := {
		"shape": "circle", "radius": radius, "level": GameConstants.HitLevel.HEAVY,
		"damage": float(p.get("explosive_damage", 0.0)) * float(inst.get("damage_mult", 1.0)) * GameManager.damage_mult,
		"knockback": float(hit_def.get("knockback", 3.0)) * 0.8, "hitstun": 0.3, "poise": 20.0,
		"launch": 1.4, "_pre_scaled": true, "_buff_hit": false, "no_crit": true,
		"fx": "explosion", "decal": "scorch", "explosive": true, "dead_decal": true,
		"impact_frames": 0, "chromatic": 0.28, "distortion": 0.46, "camera_shake": 0.3,
		"hitstop_duration": 0.038,
	}
	# Center FX + one extra area detonation (no telegraph; it is a projectile impact).
	SkillFX.play_hit_fx("explosion", make_ctx(inst), center, ex_def)
	AudioManager.play_sfx("rocket_explosion", -1.0, 1.0, 0.03)
	_spawn_center_decal(ex_def, inst, center)
	_maybe_add_burn_zone(center, ex_def, inst)
	for enemy in _enemy_targets():
		if _shape_contains("circle", center, inst["dir"], ex_def, enemy.global_position, enemy.get_hurt_radius()):
			var hp: Vector3 = enemy.global_position + Vector3(0, enemy.get_hit_height(), 0)
			var away := Vector3(enemy.global_position.x - center.x, 0, enemy.global_position.z - center.z)
			away = away.normalized() if away.length_squared() > 0.0004 else Vector3.UP
			_apply_enemy_hit_def(inst, ex_def, enemy, hp, away, {"suppress_event_decal": true})
	# Impact camera + post are requested on a damage-zero synthetic hit would be
	# wrong; instead let the main collision event carry them (see hit_def).
	_debug_area("circle", center, inst["dir"], radius, 0.0, 0.0, 0.0, inst["color"])


func _projectile_hits_player(p: Dictionary, index: int) -> bool:
	var player: Node3D = GameManager.player
	if player == null or not is_instance_valid(player) or player.is_dead():
		return false
	var pos: Vector3 = p["pos"]
	var pp: Vector3 = player.global_position
	if Vector2(pos.x - pp.x, pos.z - pp.z).length() > float(p["radius"]) + 0.5:
		return false
	var cfg: Dictionary = p["config"]
	var hit := _make_enemy_hit_event(cfg, p["owner"], Vector3(pp.x, 1.0, pp.z), Vector3(pos.x - pp.x, 0, pos.z - pp.z).normalized())
	if hit == null:
		return false
	# Homing orb explosion option
	var hit_applied := _deliver_to_player(hit, cfg, p["owner"])
	if float(p.get("explode_radius", 0.0)) > 0.0:
		VFXPoolManager.emit_explosion(Vector3(pos.x, 0.0, pos.z), p["color"], p["accent"], float(p["explode_radius"]), false, 2)
		AudioManager.play_sfx("explosion", -4.0, 1.1)
	if hit_applied or str(p.get("visual", "orb")) != "orb":
		_projectiles.remove_at(index)
		return true
	return false


# ─── Enemy attacks ──────────────────────────────────────────────────────────
func _make_enemy_hit_event(cfg: Dictionary, owner: Node, hit_pos: Vector3, direction: Vector3) -> HitEvent:
	if owner == null or not is_instance_valid(owner):
		return null
	var h := HitEvent.new()
	h.attacker = owner
	h.target = GameManager.player
	h.damage = float(cfg.get("damage", 10.0))
	h.hit_position = hit_pos
	h.hit_direction = direction
	h.attack_type = StringName("enemy_%s" % str(cfg.get("name", "attack")))
	h.attack_slot = &"enemy"
	h.attack_class = &"enemy"
	h.hit_level = int(cfg.get("level", GameConstants.HitLevel.HEAVY))
	h.hitstun = float(cfg.get("hitstun", 0.24))
	h.knockback = float(cfg.get("knockback", 3.0))
	h.launch = float(cfg.get("launch", 0.0))
	h.poise_damage = 0.0
	h.source_is_player = false
	h.is_ultimate = false
	h.impact_frames = 0
	h.impact_color = cfg.get("color", Color(1.0, 0.38, 0.26))
	h.impact_accent = cfg.get("accent", Color(1.0, 0.8, 0.58))
	h.camera_shake = float(cfg.get("camera_shake", -1.0))
	h.chromatic = float(cfg.get("chromatic", 0.15))
	h.distortion = float(cfg.get("distortion", 0.0))
	h.fx_kind = str(cfg.get("fx", ""))
	h.decal_kind = ""
	h.metadata["source_name"] = str(cfg.get("source_name", cfg.get("name", "深渊攻击")))
	h.metadata["knockup"] = float(cfg.get("launch", 0.0))
	h.metadata["enemy_attack"] = true
	h.metadata["charge_exempt"] = true
	return h


func _deliver_to_player(hit: HitEvent, cfg: Dictionary, owner: Node) -> bool:
	var player: Node3D = GameManager.player
	if player == null or not is_instance_valid(player) or player.is_dead():
		return false
	if GameManager.run_state != GameConstants.RunState.RUNNING or GameManager.input_blocked:
		return false
	# Player owns dodge/invulnerability/shield/hitstun rules.
	var applied: bool = player.receive_enemy_hit(hit)
	if applied:
		CombatFeedbackManager.dispatch(hit)
	return applied


func schedule_enemy_attack(owner: Node3D, cfg: Dictionary) -> int:
	## Generic telegraph → delayed hit pipeline for every melee/aoe enemy move.
	## cfg.kind: circle / cone / line / ring ; center: Vector3 (optional, defaults
	## to owner position) ; dir: Vector3 (optional, uses owner.get_facing_dir()).
	## windup: seconds of telegraph ; range / radius / length / width / angle ;
	## damage, knockback, hitstun, level, name, source_name, color, accent.
	if owner == null or not is_instance_valid(owner):
		return 0
	var kind := str(cfg.get("kind", "circle"))
	var windup := float(cfg.get("windup", 0.5))
	var dir: Vector3 = cfg.get("dir", owner.get_facing_dir() if owner.has_method("get_facing_dir") else Vector3.FORWARD)
	dir = Vector3(dir.x, 0, dir.z)
	if dir.length_squared() < 0.0001:
		dir = Vector3(0, 0, 1)
	dir = dir.normalized()
	var center: Vector3 = cfg.get("center", owner.global_position)
	center.y = 0.0
	if cfg.get("at_target", false) and GameManager.player != null and is_instance_valid(GameManager.player):
		center = Vector3(GameManager.player.global_position.x, 0.0, GameManager.player.global_position.z)
	var radius := float(cfg.get("range", cfg.get("radius", 3.0)))
	var angle_deg := float(cfg.get("angle", 90.0))
	var length := float(cfg.get("length", cfg.get("range", 6.0)))
	var width := float(cfg.get("width", 1.8))
	var inner_ratio := float(cfg.get("inner_ratio", 0.0))
	var fill_color: Color = cfg.get("warn_color", ENEMY_WARN_FILL)
	var edge_color: Color = cfg.get("warn_edge", ENEMY_WARN_EDGE)
	var teleg := _show_telegraph(kind, center, dir, radius, angle_deg, length, width,
		inner_ratio, fill_color, edge_color, windup)
	var hit_def := cfg.duplicate(true)
	hit_def["shape"] = kind
	hit_def["_center"] = center
	var aid := _enemy_attack_id
	_enemy_attack_id += 1
	hit_def["_attack_id"] = aid
	hit_def["_hit_ids"] = {}
	_delayed_areas.append({
		"timer": windup, "hit": hit_def, "inst": {}, "center": center, "dir": dir,
		"shape": kind, "owner": owner, "is_player": false, "telegraph": teleg,
		"priority": 2, "color": fill_color, "accent": edge_color, "cfg": cfg,
	})
	_debug_area(kind, center, dir, radius, angle_deg, length, width, edge_color)
	# Optional windup cue once per attack (not per target).
	var cue := str(cfg.get("windup_sfx", ""))
	if cue != "":
		AudioManager.play_sfx(cue, -5.0, 1.0, 0.05)
	VFXPoolManager.flash_light(center + Vector3(0, 1.3, 0), fill_color, 0.9, 3.6, windup * 0.7, 0)
	return aid


func show_enemy_warning(owner: Node3D, kind: String, dir: Vector3, cfg: Dictionary) -> Telegraph:
	## Shows a telegraph for attacks whose damage is delivered by a projectile
	## volley (Enemy counts down the same windup itself). No hit is scheduled.
	if owner == null or not is_instance_valid(owner):
		return null
	var windup := float(cfg.get("windup", 0.6))
	var flat_dir := Vector3(dir.x, 0.0, dir.z)
	if flat_dir.length_squared() < 0.0001:
		flat_dir = Vector3(0, 0, 1)
	flat_dir = flat_dir.normalized()
	var center: Vector3 = owner.global_position
	center.y = 0.0
	if cfg.has("center"):
		center = cfg["center"]
	else:
		# A line telegraph should start slightly ahead so it doesn't cover the
		# caster silhouette; a circle telegraph is centered directly on the target.
		if kind == "line":
			center += flat_dir * 0.6
	var is_line_volley := kind == "line"
	var teleg := _show_telegraph(kind, center, flat_dir, float(cfg.get("range", 3.0)),
		float(cfg.get("angle", 90.0)), float(cfg.get("length", 12.0)), float(cfg.get("width", 1.0)),
		float(cfg.get("inner_ratio", 0.0)), ENEMY_WARN_FILL, ENEMY_WARN_EDGE, windup, 0.58 if is_line_volley else 1.0)
	var cue := str(cfg.get("warn_sfx", ""))
	if cue != "":
		AudioManager.play_sfx(cue, -10.0, 1.0, 0.02)
	_debug_area(kind, center, flat_dir, float(cfg.get("range", 3.0)), float(cfg.get("angle", 90.0)),
		float(cfg.get("length", 12.0)), float(cfg.get("width", 1.0)), ENEMY_WARN_EDGE)
	if teleg != null:
		_standalone_warnings.append({"owner": owner, "telegraph": teleg})
	return teleg


func _detonate_enemy_area(area: Dictionary) -> void:
	var cfg: Dictionary = area["hit"]
	var center: Vector3 = area["center"]
	var dir: Vector3 = area["dir"]
	var shape: String = area["shape"]
	var owner: Node = area["owner"]
	if owner == null or not is_instance_valid(owner):
		return
	if owner.has_method("is_alive") and not owner.is_alive():
		return
	if owner.has_method("is_attack_suppressed") and owner.is_attack_suppressed(cfg):
		return
	var player: Node3D = GameManager.player
	if player == null or not is_instance_valid(player) or player.is_dead():
		return
	var hp: Vector3 = player.global_position + Vector3(0, 1.0, 0)
	var h := _make_enemy_hit_event(cfg, owner, hp, Vector3(hp.x - center.x, 0, hp.z - center.z).normalized() if Vector2(hp.x - center.x, hp.z - center.z).length() > 0.01 else dir)
	if h == null:
		return
	# AttackResolver's actual hit test uses the same shape data as the telegraph.
	if _shape_contains(shape, center, dir, cfg, player.global_position, 0.48):
		var applied := _deliver_to_player(h, cfg, owner)
		if not applied and h.metadata.get("evaded_perfect", false):
			VFXPoolManager.emit_dust(Vector3(player.global_position.x, 0.05, player.global_position.z), Color(0.75, 0.9, 1.0), 0.45)
	else:
		# Near misses: tiny sparks on the ground at the actual border.
		pass
	# Enemy AoE FX: hit feedback supplies sparks/shock ring; add impact flare at
	# the actual hit target when a hit landed, or dust at center for a whiff.
	if not bool(cfg.get("silent_fx", false)):
		var accent: Color = h.impact_accent
		if str(shape) in ["circle", "ring"] and float(cfg.get("range", 0.0)) > 1.4:
			VFXPoolManager.shockwave(Vector3(center.x, 0.02, center.z), h.impact_color, float(cfg.get("range", 1.0)), 0.34, 1, 1.0)
			VFXPoolManager.emit_dust(Vector3(center.x, 0.08, center.z), Color(0.42, 0.36, 0.37), 0.8)
		_detonation_fx_for_enemy(str(cfg.get("fx", "")), center, dir, h.impact_color, accent, cfg)


func _detonation_fx_for_enemy(fx: String, center: Vector3, dir: Vector3, color: Color, accent: Color, cfg: Dictionary) -> void:
	match fx:
		"boss_slash":
			VFXPoolManager.slash_arc(center, dir, float(cfg.get("range", 3.6)), 1.0, 125.0, Color(0.78, 0.34, 0.42), color, -0.25, false, 0.36, 1.05, 3)
			VFXPoolManager.emit_sparks(center + Vector3(0, 0.8, 0) + dir * 1.5, accent, dir + Vector3.UP, 0.7, 1.2)
		"boss_slam":
			VFXPoolManager.emit_explosion(Vector3(center.x, 0.25, center.z), color, accent, float(cfg.get("radius", 5.0)), true, 3)
		"boss_spike":
			for k in 3:
				var p := center + dir * (float(k) * 0.5 - 0.3)
				VFXPoolManager.tracer(p, p + Vector3(0, 2.3 + k * 0.35, 0), color, 0.36 - k * 0.06, 0.38, 3, 3.2)
				VFXPoolManager.spawn_flare(p + Vector3(0, 0.6, 0), accent, 1.2, 0.24, 3.0, 2, "cross")
			VFXPoolManager.emit_rocks(center, dir, color, 5, 0.65)
		"boss_meteor":
			VFXPoolManager.emit_explosion(Vector3(center.x, 0.25, center.z), color, accent, float(cfg.get("radius", 3.2)), false, 3)
			VFXPoolManager.emit_embers(center + Vector3(0, 0.5, 0), accent, 0.7)
		"boss_charge":
			VFXPoolManager.slash_arc(center, dir, 2.4, 0.7, 270.0, color, accent, PI * 0.5, false, 0.34, 0.55, 2)
			VFXPoolManager.emit_dust(center, Color(0.45, 0.36, 0.36), 1.0)
		"orb_burst":
			VFXPoolManager.spawn_flare(center + Vector3(0, 0.8, 0), accent, 2.5, 0.3, 4.0, 2, "glow")
			VFXPoolManager.shockwave(Vector3(center.x, 0.03, center.z), color, float(cfg.get("radius", 2.2)), 0.32, 2)
		_:
			pass


func spawn_enemy_projectile(owner: Node3D, cfg: Dictionary) -> void:
	if owner == null or not is_instance_valid(owner):
		return
	var origin: Vector3 = owner.global_position + Vector3(0, 1.05, 0)
	var dir: Vector3 = cfg.get("dir", owner.get_facing_dir() if owner.has_method("get_facing_dir") else Vector3.FORWARD)
	dir = Vector3(dir.x, 0, dir.z).normalized()
	var count := int(cfg.get("count", 1))
	var spread := float(cfg.get("spread", 0.0))
	for i in count:
		var d := dir
		if count > 1:
			d = dir.rotated(Vector3.UP, deg_to_rad(-spread * 0.5 + spread * float(i) / float(maxi(count - 1, 1)))).normalized()
		var p := {
			"team": "enemy", "owner": owner, "config": cfg, "pos": origin + d * 0.55, "dir": d,
			"speed": float(cfg.get("speed", 9.0)), "radius": float(cfg.get("radius", 0.55)),
			"lifetime": float(cfg.get("lifetime", 3.2)), "t": 0.0, "hits_left": 1, "hit_ids": {},
			"hit_def": null, "inst": {}, "visual": str(cfg.get("visual", "orb")), "homing": float(cfg.get("homing", 0.0)),
			"color": cfg.get("color", Color(0.95, 0.38, 0.45)), "accent": cfg.get("accent", Color(1.0, 0.78, 0.72)),
			"trail_timer": 0.0, "explode_radius": float(cfg.get("explode_radius", 0.0)), "priority": 1,
		}
		_projectiles.append(p)
	AudioManager.play_sfx(str(cfg.get("launch_sfx", "enemy_shoot")), -5.0, 1.0, 0.06)
	VFXPoolManager.spawn_flare(origin + dir * 0.5, cfg.get("accent", Color(1.0, 0.8, 0.7)), 1.2, 0.16, 3.0, 1, "glow")


# ─── Burning zones (余烬回响) ──────────────────────────────────────────────
func _maybe_add_burn_zone(center: Vector3, hit_def: Dictionary, inst: Dictionary) -> void:
	if not inst.get("is_player", false):
		return
	var stacks := GameManager.buff_stacks(&"ember_echo")
	if stacks <= 0:
		return
	if GameManager.current_room_cleared:
		return
	var radius := 2.4 if stacks == 1 else 3.2
	var duration := 3.0 if stacks == 1 else 4.5
	var tick_damage := 9.0 if stacks == 1 else 13.0
	# Charge the ember echo once per affected cluster.
	for z in _burn_zones:
		if (z["pos"] as Vector3).distance_to(center) < 1.3:
			z["remaining"] = maxf(float(z["remaining"]), duration)
			z["radius"] = maxf(float(z["radius"]), radius)
			z["tick_damage"] = maxf(float(z["tick_damage"]), tick_damage)
			return
	if _burn_zones.size() >= 5:
		var oldest := 0
		for i in _burn_zones.size():
			if float(_burn_zones[i]["remaining"]) < float(_burn_zones[oldest]["remaining"]):
				oldest = i
		_burn_zones.remove_at(oldest)
	_burn_zones.append({"pos": Vector3(center.x, 0.0, center.z), "radius": radius, "remaining": duration,
		"duration": duration, "tick_damage": tick_damage, "tick_timer": 0.22, "inst": inst, "ticks": 0, "color": inst["color"]})
	VFXPoolManager.emit_dust(Vector3(center.x, 0.08, center.z), Color(0.95, 0.48, 0.22), 0.5)
	VFXPoolManager.spawn_flare(center + Vector3(0, 0.12, 0), Color(1.0, 0.5, 0.24), 2.2, 0.5, 1.2, 1, "glow")


func _tick_burn_zones(delta: float) -> void:
	for i in range(_burn_zones.size() - 1, -1, -1):
		var z: Dictionary = _burn_zones[i]
		z["remaining"] = float(z["remaining"]) - delta
		z["tick_timer"] = float(z["tick_timer"]) - delta
		if float(z["remaining"]) <= 0.0:
			_burn_zones.remove_at(i)
			continue
		var pos: Vector3 = z["pos"]
		if float(z["tick_timer"]) <= 0.0:
			z["tick_timer"] = float(z["tick_timer"]) + 0.5
			z["ticks"] = int(z["ticks"]) + 1
			# Small ambient embers/dust on each pulse (not every frame).
			if int(z["ticks"]) % 2 == 0:
				VFXPoolManager.emit_embers(Vector3(pos.x + randf_range(-0.8, 0.8), 0.15, pos.z + randf_range(-0.8, 0.8)), Color(1.0, 0.48, 0.2), 0.28)
			# Gameplay tick uses the same authoritative resolver.
			var inst: Dictionary = z["inst"]
			if not _skill_caster_alive(inst):
				continue
			var tick_def := {
				"level": GameConstants.HitLevel.LIGHT, "damage": z["tick_damage"], "_pre_scaled": true,
				"_buff_hit": true, "no_crit": true, "knockback": 0.0, "hitstun": 0.05, "poise": 0.0,
				"hitstop_duration": 0.0, "camera_shake": 0.0, "attack_type": &"buff_ember", "attack_slot": &"buff",
				"fx": "", "decal": "",
			}
			for enemy in _enemy_targets():
				if Vector2(enemy.global_position.x - pos.x, enemy.global_position.z - pos.z).length() <= float(z["radius"]) + enemy.get_hurt_radius():
					_apply_enemy_hit_def(inst, tick_def, enemy, enemy.global_position + Vector3(0, 0.8, 0),
						Vector3(enemy.global_position.x - pos.x, 0, enemy.global_position.z - pos.z).normalized(), {}, false)


# ─── Debug hitboxes ─────────────────────────────────────────────────────────
func _debug_area(shape: String, center: Vector3, dir: Vector3, radius: float, angle: float,
		length: float, width: float, _color: Color, inner_ratio: float = 0.55) -> void:
	## Debug mode: draws the REAL judgement region (same shape data the hit test
	## uses) in bright green. Pooled; fades after 0.22s; never allocates nodes.
	if not bool(SaveManager.get_setting("show_hitboxes")):
		return
	var chosen := _debug_cursor
	for i in _debug_hitboxes.size():
		if _debug_ttl[i] <= 0.0:
			chosen = i
			break
	_debug_cursor = (chosen + 1) % _debug_hitboxes.size()
	var mi := _debug_hitboxes[chosen]
	var mat: ShaderMaterial = mi.material_override
	var shape_key := shape.replace("delay_", "")
	var scale_vec := Vector3.ONE
	match shape_key:
		"circle":
			mi.mesh = Telegraph._get_mesh("circle")
			scale_vec = Vector3(maxf(radius, 0.05), 1.0, maxf(radius, 0.05))
			mat.set_shader_parameter("shape_mode", 0)
		"cone":
			mi.mesh = Telegraph._get_cone(angle)
			scale_vec = Vector3(maxf(radius, 0.05), 1.0, maxf(radius, 0.05))
			mat.set_shader_parameter("shape_mode", 1)
		"line":
			mi.mesh = Telegraph._get_mesh("line")
			scale_vec = Vector3(maxf(width, 0.05), 1.0, maxf(length, 0.05))
			mat.set_shader_parameter("shape_mode", 2)
		"ring":
			mi.mesh = Telegraph._get_ring(inner_ratio)
			scale_vec = Vector3(maxf(radius, 0.05), 1.0, maxf(radius, 0.05))
			mat.set_shader_parameter("shape_mode", 3)
		_:
			mi.mesh = Telegraph._get_mesh("circle")
			scale_vec = Vector3(maxf(radius, 0.05), 1.0, maxf(radius, 0.05))
	mat.set_shader_parameter("progress", 1.0)
	var basis := VfxGeometry.facing_basis(dir) * Basis.from_scale(scale_vec)
	mi.global_transform = Transform3D(basis, center + Vector3(0, 0.075, 0))
	mi.visible = true
	_debug_ttl[chosen] = 0.22


func _update_debug_hitboxes(delta: float) -> void:
	if _debug_ttl.is_empty():
		return
	for i in _debug_ttl.size():
		if _debug_ttl[i] <= 0.0:
			continue
		_debug_ttl[i] = maxf(_debug_ttl[i] - delta, 0.0)
		if _debug_ttl[i] <= 0.0 and _debug_hitboxes[i].visible:
			_debug_hitboxes[i].visible = false


func _clear_debug_hitboxes() -> void:
	for i in _debug_hitboxes.size():
		_debug_ttl[i] = 0.0
		_debug_hitboxes[i].visible = false


# ─── Cleanup / diagnostics ──────────────────────────────────────────────────
func clear_all() -> void:
	_skills.clear()
	_delayed_areas.clear()
	_projectiles.clear()
	_burn_zones.clear()
	_bonus_hits.clear()
	for t in _telegraphs:
		t.release()
	_standalone_warnings.clear()
	_next_skill_id = 1
	_latest_skill_id = 0
	_total_hits_applied = 0
	_enemy_attack_id = 1
	_clear_debug_hitboxes()


func cancel_owner(owner: Node) -> void:
	## Phase shifts / boss death: drop pending attacks and telegraphs from owner.
	for i in range(_standalone_warnings.size() - 1, -1, -1):
		var w: Dictionary = _standalone_warnings[i]
		if w["owner"] == owner or not is_instance_valid(w["owner"]):
			var wt: Telegraph = w["telegraph"]
			if wt != null and is_instance_valid(wt):
				wt.release()
			_standalone_warnings.remove_at(i)
	for id in _skills.keys():
		if _skills[id]["caster"] == owner:
			_skills.erase(id)
	for i in range(_delayed_areas.size() - 1, -1, -1):
		var a: Dictionary = _delayed_areas[i]
		if not a["is_player"] and a["owner"] == owner:
			var t: Telegraph = a.get("telegraph")
			if t != null and is_instance_valid(t):
				t.release()
			_delayed_areas.remove_at(i)
	for i in range(_projectiles.size() - 1, -1, -1):
		var p: Dictionary = _projectiles[i]
		if p["team"] == "enemy" and p["owner"] == owner:
			_projectiles.remove_at(i)
	for i in range(_burn_zones.size() - 1, -1, -1):
		if _burn_zones[i]["inst"].get("caster") == owner:
			_burn_zones.remove_at(i)
	for i in range(_bonus_hits.size() - 1, -1, -1):
		if _bonus_hits[i]["inst"].get("caster") == owner:
			_bonus_hits.remove_at(i)


func debug_state() -> Dictionary:
	return {
		"skills": _skills.size(), "delayed_areas": _delayed_areas.size(), "projectiles": _projectiles.size(),
		"burn_zones": _burn_zones.size(), "bonus_hits": _bonus_hits.size(),
		"telegraphs": _telegraphs.filter(func(t): return t.active).size(), "hits_applied": _total_hits_applied,
		"debug_visible": _debug_hitboxes.filter(func(m): return m.visible).size(),
	}


func cancel_player_skill(inst_id: int) -> void:
	## Dodge-cancel or stagger: stop future windows/events of this action. Already
	## flying projectiles and pending delayed areas remain (they were committed).
	if _skills.has(inst_id):
		_skills.erase(inst_id)

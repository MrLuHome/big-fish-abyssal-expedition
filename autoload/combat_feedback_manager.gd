extends Node
## Single fan-out for every valid hit. Damage, hitstop, camera impulse, post
## processing, SFX, VFX, decals, damage numbers and ultimate charge all consume
## the same HitEvent from here. No skill script triggers feedback on its own.

signal hit_resolved(hit: HitEvent)
signal feedback_cleared
signal cinematic_banner(title: String, subtitle: String, color: Color)

const NUMBER_POOL_SIZE := 36
const HITSTOP_STRENGTH: Array[float] = [0.085, 0.045, 0.032, 0.075, 0.028]
const RECENT_MERGE_WINDOW := 0.11

var _numbers: Array[Label3D] = []
var _number_states: Array[Dictionary] = []
var _label_root: Node3D
var _recent_by_target: Dictionary = {}
var _number_cursor := 0
var _number_clock := 0.0
var _dispatch_count := 0
var _last_hit_summary := ""


func _ready() -> void:
	_label_root = Node3D.new()
	_label_root.name = "DamageNumbers"
	add_child(_label_root)
	for i in NUMBER_POOL_SIZE:
		var label := Label3D.new()
		label.name = "Damage%02d" % i
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.fixed_size = false
		label.font_size = 58
		label.outline_size = 16
		label.pixel_size = 0.0048
		label.render_priority = 8
		label.modulate = Color.WHITE
		label.outline_modulate = Color(0.0, 0.0, 0.0, 0.92)
		label.visible = false
		_label_root.add_child(label)
		_numbers.append(label)
		_number_states.append({"active": false, "t": 0.0, "life": 0.6, "base": Vector3.ZERO,
			"text": "", "color": Color.WHITE, "size": 1.0, "target": null, "accum": 0.0, "age": 999.0})


func dispatch(hit: HitEvent) -> void:
	## The one and only feedback entry. AttackResolver calls this after applying
	## damage, hit reaction and any kill event to the target.
	if hit == null:
		return
	if hit.metadata.get("feedback_dispatched", false):
		return
	hit.metadata["feedback_dispatched"] = true
	_dispatch_count += 1
	_last_hit_summary = hit.summary()
	var lvl: int = clampi(hit.hit_level, 0, GameConstants.HitLevel.size() - 1)
	var color := hit.impact_color
	var accent := hit.impact_accent
	var dir := hit.hit_direction

	VFXPoolManager.on_hit_feedback(hit, color, accent)
	AudioManager.play_hit(lvl, hit.is_kill, hit.is_critical, hit.sfx_impact)

	if hit.source_is_player and hit.damage > 0.0:
		GameManager.on_player_hit_landed(hit.damage)
		if not hit.is_ultimate and not bool(hit.metadata.get("charge_exempt", false)):
			SkillManager.on_enemy_hit(lvl, hit.is_kill)
	# Post-process layer: all through the director; skills never set uniforms.
	var chrom := hit.chromatic
	if chrom < 0.0:
		chrom = float(GameConstants.CHROMATIC[lvl]) * 0.62
	if chrom > 0.01 and lvl >= GameConstants.HitLevel.HEAVY:
		PostProcessDirector.request_chromatic(chrom, 0.12 if lvl < GameConstants.HitLevel.FINISHER else 0.16, lvl + 1)
	var distortion := hit.distortion
	if distortion < 0.0:
		distortion = float(GameConstants.DISTORTION[lvl]) * 0.55
	if distortion > 0.01 and lvl >= GameConstants.HitLevel.HEAVY:
		PostProcessDirector.request_heat(distortion, 0.24 if lvl < GameConstants.HitLevel.FINISHER else 0.38, lvl + 1)
	if hit.radial_blur > 0.01:
		PostProcessDirector.request_radial_blur(hit.radial_blur, 0.2, lvl + 1)
	if hit.impact_frames > 0:
		PostProcessDirector.request_impact(hit.impact_frames, lvl + 1, hit.is_ultimate)

	# Camera impulse is additive and self-decaying.
	if GameManager.current_room != null and is_instance_valid(GameManager.current_room):
		var rig: CameraRig = GameManager.current_room.get("camera_rig")
		if rig != null and is_instance_valid(rig):
			rig.apply_hit_impact(hit)

	# HitStop: one merged request through the manager, tiered duration.
	var stop_duration := hit.hitstop_duration
	if stop_duration < 0.0:
		stop_duration = float(GameConstants.HITSTOP_DURATION[lvl])
	if stop_duration > 0.0 and lvl >= GameConstants.HitLevel.LIGHT:
		HitstopManager.request(stop_duration, int(GameConstants.HITSTOP_PRIORITY[lvl]), float(HITSTOP_STRENGTH[lvl]))

	# Persistent battlefield marks (capped + cooled by DecalManager).
	if hit.decal_kind != "" and hit.damage > 0.0:
		_spawn_hit_decal(hit)

	if hit.damage > 0.5:
		_spawn_damage_number(hit)

	if hit.is_kill and hit.metadata.has("extra_aftermath"):
		VFXPoolManager.emit_motes(hit.hit_position, accent, 0.45)
	hit_resolved.emit(hit)


func _spawn_hit_decal(hit: HitEvent) -> void:
	var size := 2.5
	var length_scale := 1.0
	var lifetime := 11.0
	var hot_energy := 4.0
	match hit.decal_kind:
		"crack_blue":
			size = 3.3 if hit.is_ultimate else 2.7
			lifetime = 12.0 if hit.is_ultimate else 10.0
			hot_energy = 5.0 if hit.is_ultimate else 3.6
		"crack_orange":
			size = 5.2 if hit.is_ultimate else 3.6
			lifetime = 14.0 if hit.is_ultimate else 11.0
			hot_energy = 5.5 if hit.is_ultimate else 4.1
		"scorch":
			size = 3.8 if hit.is_ultimate else 2.9
			lifetime = 13.0 if hit.is_ultimate else 9.5
			hot_energy = 3.4
		"slash":
			size = 2.3
			length_scale = 1.7
			lifetime = 8.5
			hot_energy = 4.4
		"ring":
			size = 4.6
			lifetime = 9.0
			hot_energy = 3.7
		"sword_lines":
			size = 8.3 if hit.is_ultimate else 5.4
			lifetime = 12.0
			hot_energy = 4.8
	var pos := hit.decal_pos
	var yaw := hit.decal_yaw
	if hit.decal_kind == "sword_lines":
		yaw = hit.decal_yaw + randf_range(-0.2, 0.2)
	elif hit.decal_kind == "slash":
		yaw = hit.decal_yaw + randf_range(-0.9, 0.9)
	DecalManager.spawn(hit.decal_kind, Vector3(pos.x, 0.0, pos.z), yaw, size, hit.impact_color,
		hit.hit_level + (2 if hit.is_ultimate else 0), lifetime, length_scale, hot_energy)
	# Crossed long blade marks when the ultimate lands / first sword rain hits.
	if hit.is_ultimate and hit.attack_class == &"sword":
		DecalManager.spawn("sword_lines", Vector3(pos.x, 0.0, pos.z), yaw + 0.35, 8.6, hit.impact_color,
			6, 13.0, 1.0, 4.4)
	elif hit.attack_type == &"sword_ultimate" and hit.fx_kind == "sword_strike":
		DecalManager.spawn("slash", Vector3(pos.x, 0.0, pos.z), yaw + randf_range(-1.2, 1.2), 2.7,
			hit.impact_color, 2, 9.0, 1.7, 3.8)


func _spawn_damage_number(hit: HitEvent) -> void:
	var amount := maxf(hit.damage, 1.0)
	var is_big := hit.is_critical or hit.hit_level >= GameConstants.HitLevel.BREAK
	var color := hit.impact_accent.lerp(Color.WHITE, 0.35)
	if hit.is_critical:
		color = Color(1.0, 0.84, 0.36)
	elif hit.hit_level == GameConstants.HitLevel.KILL:
		color = Color(0.86, 0.95, 1.0)
	elif not hit.source_is_player:
		color = Color(1.0, 0.5, 0.44)
	# Merge rapid hits on the same target (e.g. multi-hit whirlwind / barrage).
	if hit.source_is_player and hit.target != null and is_instance_valid(hit.target):
		var key := hit.target.get_instance_id()
		var recent: Dictionary = _recent_by_target.get(key, {})
		if not recent.is_empty() and _number_clock - float(recent["time"]) <= RECENT_MERGE_WINDOW:
			var state: Dictionary = _number_states[int(recent["slot"])]
			if bool(state["active"]):
				state["accum"] = float(state["accum"]) + amount
				state["age"] = 0.0
				state["time"] = _number_clock
				state["big"] = bool(state["big"]) or is_big
				state["color"] = color if is_big else state["color"]
				state["t"] = 0.0
				state["life"] = 0.72 if is_big else 0.56
				state["text"] = _format_number(float(state["accum"]), bool(state["big"]), bool(state["crit"]))
				recent["time"] = _number_clock
				_recent_by_target[key] = recent
				_refresh_label(int(recent["slot"]))
				return
	var slot := _number_cursor
	_number_cursor = (_number_cursor + 1) % NUMBER_POOL_SIZE
	for i in NUMBER_POOL_SIZE:
		var idx := (_number_cursor + i) % NUMBER_POOL_SIZE
		if not bool(_number_states[idx]["active"]):
			slot = idx
			break
	var st: Dictionary = _number_states[slot]
	st["active"] = true
	st["t"] = 0.0
	st["age"] = 0.0
	st["life"] = 0.74 if is_big else 0.56
	st["base"] = hit.hit_position + Vector3(randf_range(-0.22, 0.22), 1.0 + randf_range(0.0, 0.24), 0.25)
	st["accum"] = amount
	st["big"] = is_big
	st["crit"] = hit.is_critical
	st["size"] = 1.32 if hit.is_critical else (1.12 if is_big else 0.86)
	st["color"] = color
	st["text"] = _format_number(amount, is_big, hit.is_critical)
	st["target"] = hit.target
	if hit.source_is_player and hit.target != null and is_instance_valid(hit.target):
		_recent_by_target[hit.target.get_instance_id()] = {"slot": slot, "time": _number_clock}
	_refresh_label(slot)


func _format_number(amount: float, big: bool, crit: bool) -> String:
	var n := int(round(amount))
	if crit:
		return "%d!" % n
	if big:
		return "%d" % n
	return "%d" % n


func _refresh_label(slot: int) -> void:
	var st: Dictionary = _number_states[slot]
	var label := _numbers[slot]
	label.visible = true
	label.text = st["text"]
	label.modulate = st["color"]
	label.outline_modulate = Color(0, 0, 0, 0.9)
	label.position = st["base"]
	label.pixel_size = 0.0048 * float(st["size"])
	label.scale = Vector3.ONE


func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	_number_clock += delta
	for i in NUMBER_POOL_SIZE:
		var st: Dictionary = _number_states[i]
		if not bool(st["active"]):
			continue
		st["t"] = float(st["t"]) + delta
		st["age"] = float(st["age"]) + delta
		var t: float = st["t"]
		var life: float = st["life"]
		var label := _numbers[i]
		if t >= life:
			st["active"] = false
			label.visible = false
			continue
		var k := t / life
		var label_pos: Vector3 = st["base"]
		label_pos.y += 2.2 * t - 1.6 * t * t
		label.position = label_pos
		var pop := 1.0 + 0.32 * (1.0 - minf(st["age"] / 0.09, 1.0))
		if float(st["age"]) < 0.09:
			pop = lerpf(0.55, 1.28, clampf(float(st["age"]) / 0.07, 0.0, 1.0))
		elif float(st["age"]) < 0.2:
			pop = lerpf(1.28, 1.0, clampf((float(st["age"]) - 0.09) / 0.11, 0.0, 1.0))
		label.scale = Vector3.ONE * pop
		var alpha := 1.0
		if k > 0.62:
			alpha = clampf((1.0 - k) / 0.38, 0.0, 1.0)
		var c: Color = st["color"]
		c.a = alpha
		label.modulate = c


func clear_feedback_visuals() -> void:
	_recent_by_target.clear()
	for i in NUMBER_POOL_SIZE:
		_number_states[i]["active"] = false
		_numbers[i].visible = false
	feedback_cleared.emit()


func _exit_tree() -> void:
	pass


func debug_counts() -> Dictionary:
	var active := 0
	for st in _number_states:
		if st["active"]:
			active += 1
	return {"dispatched": _dispatch_count, "active_numbers": active, "last": _last_hit_summary}

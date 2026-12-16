class_name Player
extends CharacterBody3D
## Player controller. Combat commands flow:
##   _unhandled_input → buffer → SkillManager.try_cast → cast_requested → _on_cast_requested
## Only _on_cast_requested starts an action. AttackResolver owns all hit geometry,
## timing, hit ids and buff-triggered extra hits. All state changes go through
## CombatStateMachine; rendering is handled by StickRig.

signal died
signal health_low(ratio: float)
signal dodge_performed(perfect: bool)
signal interact_pressed

const BASE_SPEED: Dictionary = {"sword": 7.2, "gun": 7.5, "fist": 7.4}
const ACCELERATION := 62.0
const DECELERATION := 72.0
const BUFFER_WINDOW := 0.16
const DODGE_DURATION := 0.29
const DODGE_DISTANCE := 3.5
const DODGE_IFRAMES := 0.19
const HURT_RADIUS := 0.46
const HIT_HEIGHT := 1.05
const ACTION_NAMES: Array[String] = ["attack", "heavy", "skill_1", "skill_2", "skill_3", "ultimate", "dodge"]

var class_id := "sword"
var fsm := CombatStateMachine.new()
var rig: StickRig
var visual_root: Node3D
var shape_node: CollisionShape3D

var aim_point := Vector3(0, 0, -4)
var aim_dir := Vector3(0, 0, -1)
var facing_yaw := 0.0
var aim_override: Variant = null

var action_skill: SkillData
var action_inst_id: int = -1
var action_elapsed := 0.0
var action_duration := 0.0
var action_dir := Vector3.FORWARD
var action_aim := Vector3.ZERO
var action_start := Vector3.ZERO
var action_end := Vector3.ZERO
var action_empowered := false
var _action_tick_ghost := 0.0

var buffered_slot: StringName = &""
var buffer_time := 0.0
var combo_next_slot: StringName = &""
var combo_timer := 0.0

var dodge_cd_remaining := 0.0
var dodge_elapsed := 0.0
var _dodge_start := Vector3.ZERO
var _dodge_end := Vector3.ZERO
var _dodge_dir := Vector3.FORWARD
var _dodge_ghost_timer := 0.0
var _perfect_this_dodge := false
var _dodge_count_this_frame := 0

var empowered_mult := 1.0
var resonance_counter := 0

var hitstun_remaining := 0.0
var push_velocity := Vector3.ZERO
var _was_input_blocked := false
var _auto_repeat_guard := 0.0
var _debug_auto_attack := false
var _request_count := 0
var _input_blocked_cleared := false
var _last_damage_source := ""


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	shape_node = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.75
	shape_node.shape = cap
	shape_node.position = Vector3(0, 0.88, 0)
	add_child(shape_node)
	visual_root = Node3D.new()
	visual_root.name = "VisualRoot"
	add_child(visual_root)
	rig = StickRig.new()
	rig.name = "StickRig"
	visual_root.add_child(rig)
	rig.setup(class_id)
	fsm.state_changed.connect(_on_fsm_changed)
	SkillManager.register_player(self)
	SkillManager.cast_requested.connect(_on_cast_requested)
	GameManager.run_state_changed.connect(_on_run_state_changed)
	GameManager.player = self
	action_inst_id = -1
	facing_yaw = atan2(aim_dir.x, -aim_dir.z)
	visual_root.rotation.y = facing_yaw
	rig.set_locomotion(0.0, 0.0)


func _exit_tree() -> void:
	if SkillManager.cast_requested.is_connected(_on_cast_requested):
		SkillManager.cast_requested.disconnect(_on_cast_requested)
	SkillManager.unregister_player(self)


func _notification(what: int) -> void:
	# Losing window focus must never leave a held command or stale buffer behind.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_clear_buffered()
		for action in ["attack", "heavy", "skill_1", "skill_2", "skill_3", "ultimate", "dodge"]:
			Input.action_release(action)


func get_state() -> int:
	return fsm.state


func is_dead() -> bool:
	return fsm.state == GameConstants.PlayerState.DEAD


func get_hurt_radius() -> float:
	return HURT_RADIUS


func get_hit_height() -> float:
	return HIT_HEIGHT


func get_facing_dir() -> Vector3:
	return Vector3(sin(facing_yaw), 0.0, -cos(facing_yaw))


func get_aim_point() -> Vector3:
	return aim_point


func debug_set_aim(point: Vector3) -> void:
	aim_override = point


func clear_debug_aim() -> void:
	aim_override = null


func _on_fsm_changed(previous: int, current: int) -> void:
	if previous == GameConstants.PlayerState.ACTION and current != GameConstants.PlayerState.ACTION:
		pass


func _on_run_state_changed(state: int) -> void:
	if state != GameConstants.RunState.RUNNING:
		_clear_buffered()
		# When reward/result overlays take control, stop the current action cleanly.
		if not is_dead() and fsm.state in [GameConstants.PlayerState.ACTION, GameConstants.PlayerState.DODGE, GameConstants.PlayerState.HITSTUN]:
			_abort_action(false)
			fsm.transition(GameConstants.PlayerState.IDLE)
			rig.end_action()
			rig.set_mode(&"normal")
		velocity = Vector3.ZERO
		push_velocity = Vector3.ZERO
		Input.action_release("attack")
		Input.action_release("heavy")
		Input.action_release("skill_1")
		Input.action_release("skill_2")
		Input.action_release("skill_3")
		Input.action_release("ultimate")
		Input.action_release("dodge")


func _input_blocked_tick() -> bool:
	## Called at the top of every physics tick. Returns true when combat input
	## must be suppressed (overlay, paused tick, result screen).
	if GameManager.run_state != GameConstants.RunState.RUNNING or GameManager.input_blocked:
		if not _was_input_blocked:
			_clear_buffered()
			velocity = Vector3.ZERO
			_was_input_blocked = true
		return true
	_was_input_blocked = false
	return false


func _clear_buffered() -> void:
	buffered_slot = &""
	buffer_time = 0.0


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if event.is_action_pressed("interact"):
		if GameManager.run_state == GameConstants.RunState.RUNNING and not GameManager.input_blocked and not is_dead():
			interact_pressed.emit()
			get_viewport().set_input_as_handled()
		return
	for action in ACTION_NAMES:
		if event.is_action_pressed(action):
			_request_terminal_action(action)
			get_viewport().set_input_as_handled()
			return


func _request_terminal_action(action: String) -> void:
	if GameManager.run_state != GameConstants.RunState.RUNNING or GameManager.input_blocked:
		return
	if is_dead() or fsm.state == GameConstants.PlayerState.DEAD:
		return
	_request_count += 1
	if action == "dodge":
		_handle_dodge_request()
		return
	var slot := StringName(action)
	if fsm.state == GameConstants.PlayerState.IDLE or fsm.state == GameConstants.PlayerState.MOVE:
		_attempt_slot(slot)
	elif fsm.state == GameConstants.PlayerState.ACTION:
		var remaining := action_duration - action_elapsed
		# Buffer only inside the final 0.16s so mashing doesn't queue stale commands.
		# Dodge can cancel recovery from skill.dodge_cancel_from directly.
		if remaining <= BUFFER_WINDOW + 0.02:
			buffered_slot = slot
			buffer_time = BUFFER_WINDOW
		elif remaining <= float(action_skill.chain_window) and action_skill.slot in [&"basic_1", &"basic_2", &"basic_3"] and action == "attack":
			# Slightly earlier combo input is allowed so fast three-hit strings feel fluid.
			buffered_slot = slot
			buffer_time = remaining + 0.05


func _handle_dodge_request() -> void:
	if fsm.state == GameConstants.PlayerState.IDLE or fsm.state == GameConstants.PlayerState.MOVE:
		_start_dodge()
	elif fsm.state == GameConstants.PlayerState.ACTION:
		if dodge_cd_remaining > 0.0:
			SkillManager.cast_denied.emit(&"dodge", "闪避冷却中")
			return
		if action_elapsed >= float(action_skill.dodge_cancel_from):
			_start_dodge()
		elif action_duration - action_elapsed <= BUFFER_WINDOW:
			buffered_slot = &"dodge"
			buffer_time = BUFFER_WINDOW


func _attempt_slot(slot: StringName) -> bool:
	if GameManager.run_state != GameConstants.RunState.RUNNING or GameManager.input_blocked:
		return false
	if slot == &"dodge":
		return _start_dodge()
	var target := slot
	if slot == &"attack":
		if combo_timer > 0.0 and combo_next_slot != &"":
			target = combo_next_slot
		else:
			target = &"basic_1"
	# Single authoritative cast call. SkillManager validates state, cooldown, charge.
	return SkillManager.try_cast(target)


func validate_cast(_skill: SkillData) -> bool:
	if GameManager.run_state != GameConstants.RunState.RUNNING or GameManager.input_blocked:
		return false
	if fsm.state != GameConstants.PlayerState.IDLE and fsm.state != GameConstants.PlayerState.MOVE:
		return false
	return not is_dead()


func _on_cast_requested(skill: SkillData) -> void:
	## THE single execution entry. Emitted exactly once by SkillManager.try_cast.
	if skill == null:
		return
	action_skill = skill
	action_elapsed = 0.0
	action_duration = skill.total_time()
	action_start = Vector3(global_position.x, 0.0, global_position.z)
	action_empowered = empowered_mult > 1.001
	var aim_data := _resolve_cast_aim(skill)
	action_dir = aim_data["dir"]
	action_aim = aim_data["point"]
	if skill.special == &"dash":
		action_end = AttackResolver.dash_endpoint(str(skill.class_id), action_start, action_dir)
	else:
		action_end = action_start
	# Reset combo memory for any non-basic action. Basic chains advance at finish.
	if not (skill.slot in [&"basic_1", &"basic_2", &"basic_3"]):
		combo_timer = 0.0
		combo_next_slot = &""
	fsm.transition(GameConstants.PlayerState.ACTION)
	rig.begin_action(skill)
	rig.set_mode(&"normal")
	_action_tick_ghost = 0.0
	_clear_buffered()
	var inst := AttackResolver.begin_skill(skill, self, action_dir, action_aim)
	action_inst_id = int(inst.get("id", -1))
	# Face aim immediately for crisp attack direction readability.
	facing_yaw = atan2(action_dir.x, -action_dir.z)
	visual_root.rotation.y = facing_yaw
	velocity.x = 0.0
	velocity.z = 0.0


func _resolve_cast_aim(skill: SkillData) -> Dictionary:
	var raw_point := _read_aim_point()
	var origin := Vector3(global_position.x, 0.0, global_position.z)
	var raw_dir := Vector3(raw_point.x - origin.x, 0.0, raw_point.z - origin.z)
	if raw_dir.length_squared() < 0.01:
		raw_dir = get_facing_dir()
	raw_dir = raw_dir.normalized()
	var point := raw_point
	var dir := raw_dir
	var melee := skill.class_id in [&"sword", &"fist"] or skill.tags.has(&"melee")
	if melee and not (skill.tags.has(&"dash") and skill.class_id == &"gun"):
		# Smart orientation snap: cursor-near enemy or a tight 34° cone ahead.
		var best: Node3D = null
		var best_score := INF
		for enemy in _room_enemies():
			var ep: Vector3 = enemy.global_position
			var to_e := Vector3(ep.x - origin.x, 0, ep.z - origin.z)
			var d := to_e.length()
			if d < 0.05 or d > 5.2:
				continue
			var ang := rad_to_deg(acos(clampf(to_e.normalized().dot(raw_dir), -1.0, 1.0)))
			var cursor_dist := Vector2(ep.x - raw_point.x, ep.z - raw_point.z).length()
			var near_cursor := cursor_dist <= 2.1 + float(enemy.get_hurt_radius())
			if ang <= 34.0 or near_cursor:
				var score := ang * 0.7 + d * 0.35 + cursor_dist * 0.15
				if score < best_score:
					best_score = score
					best = enemy
		if best != null:
			var bp: Vector3 = best.global_position
			var snap := Vector3(bp.x - origin.x, 0, bp.z - origin.z)
			if snap.length_squared() > 0.0025:
				dir = snap.normalized()
				# For aim-point abilities snap to the target's feet; for cones/lines
				# this direction is what matters.
				point = Vector3(bp.x, 0.0, bp.z)
	point = GameConstants.clamp_to_arena(Vector3(point.x, 0.0, point.z), 0.5)
	return {"dir": dir, "point": point}


func _room_enemies() -> Array:
	var room: Node = GameManager.current_room
	if room != null and is_instance_valid(room) and room.has_method("get_alive_enemies"):
		return room.get_alive_enemies()
	return []


func _read_aim_point() -> Vector3:
	if aim_override != null:
		var o: Vector3 = aim_override
		return Vector3(o.x, 0.0, o.z)
	var room: Node = GameManager.current_room
	if room != null and is_instance_valid(room):
		var cam_rig: CameraRig = room.get("camera_rig")
		if cam_rig != null and is_instance_valid(cam_rig):
			var p := cam_rig.get_pointer_ground_point()
			if p != Vector3.INF:
				return Vector3(p.x, 0.0, p.z)
	if aim_point != Vector3.ZERO:
		return aim_point
	return Vector3(global_position.x, 0.0, global_position.z - 4.0)


func _process(delta: float) -> void:
	if rig == null:
		return
	# Visual interpolation here; gameplay stays in _physics_process.
	visual_root.rotation.y = lerp_angle(visual_root.rotation.y, facing_yaw, 1.0 - exp(-24.0 * delta))


func _physics_process(delta: float) -> void:
	if _input_blocked_tick():
		return
	# Timers -----------------------------------------------------------------
	if buffer_time > 0.0:
		buffer_time = maxf(buffer_time - delta, 0.0)
		if buffer_time <= 0.0 and fsm.state == GameConstants.PlayerState.ACTION:
			buffered_slot = &""
	if combo_timer > 0.0:
		combo_timer = maxf(combo_timer - delta, 0.0)
		if combo_timer <= 0.0:
			combo_next_slot = &""
	if dodge_cd_remaining > 0.0:
		dodge_cd_remaining = maxf(dodge_cd_remaining - delta, 0.0)
	if _auto_repeat_guard > 0.0:
		_auto_repeat_guard = maxf(_auto_repeat_guard - delta, 0.0)
	_update_aim()
	# State branches ----------------------------------------------------------
	match fsm.state:
		GameConstants.PlayerState.IDLE, GameConstants.PlayerState.MOVE:
			_physics_locomotion(delta)
		GameConstants.PlayerState.ACTION:
			_physics_action(delta)
		GameConstants.PlayerState.DODGE:
			_physics_dodge(delta)
		GameConstants.PlayerState.HITSTUN:
			_physics_hitstun(delta)
		GameConstants.PlayerState.DEAD:
			velocity = Vector3.ZERO
			rig.set_locomotion(0.0, 0.0)
	# Visual locomotion hint (speed ratio for stride frequency).
	var planar_speed := Vector2(velocity.x, velocity.z).length()
	if fsm.state in [GameConstants.PlayerState.IDLE, GameConstants.PlayerState.MOVE]:
		rig.set_locomotion(clampf(planar_speed / 2.2, 0.0, 1.0), clampf(planar_speed / maxf(float(BASE_SPEED[class_id]), 0.01), 0.0, 1.3))
	else:
		rig.set_locomotion(0.0, 0.0)


func _update_aim() -> void:
	if aim_override != null:
		var o: Vector3 = aim_override
		var origin := Vector3(global_position.x, 0.0, global_position.z)
		var d := Vector3(o.x - origin.x, 0.0, o.z - origin.z)
		if d.length_squared() > 0.004:
			aim_dir = d.normalized()
		aim_point = Vector3(o.x, 0.0, o.z)
		if fsm.state != GameConstants.PlayerState.ACTION:
			facing_yaw = atan2(aim_dir.x, -aim_dir.z)
		return
	var p := _read_aim_point()
	aim_point = p
	var flat := Vector3(p.x - global_position.x, 0.0, p.z - global_position.z)
	if flat.length_squared() > 0.09:
		aim_dir = flat.normalized()
		if fsm.state != GameConstants.PlayerState.ACTION:
			facing_yaw = atan2(aim_dir.x, -aim_dir.z)
	elif fsm.state != GameConstants.PlayerState.ACTION:
		facing_yaw = atan2(aim_dir.x, -aim_dir.z)


func _read_move_input() -> Vector2:
	return Vector2(
		Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
		Input.get_action_strength("move_down") - Input.get_action_strength("move_up")
	)


func _physics_locomotion(delta: float) -> void:
	var input_vec := _read_move_input()
	if input_vec.length() > 1.0:
		input_vec = input_vec.normalized()
	var speed := float(BASE_SPEED[class_id]) * GameManager.move_speed_mult
	var target := Vector3(input_vec.x, 0.0, input_vec.y) * speed
	var rate := ACCELERATION if input_vec.length_squared() > 0.01 else DECELERATION
	velocity.x = move_toward(velocity.x, target.x, rate * delta)
	velocity.z = move_toward(velocity.z, target.z, rate * delta)
	velocity.y = 0.0
	if input_vec.length_squared() > 0.01:
		if fsm.state == GameConstants.PlayerState.IDLE:
			fsm.transition(GameConstants.PlayerState.MOVE)
	else:
		if fsm.state == GameConstants.PlayerState.MOVE:
			fsm.transition(GameConstants.PlayerState.IDLE)
	if fsm.state == GameConstants.PlayerState.IDLE and velocity.length() < 0.3:
		velocity.x = move_toward(velocity.x, 0.0, DECELERATION * delta)
		velocity.z = move_toward(velocity.z, 0.0, DECELERATION * delta)
	move_and_slide()
	_clamp_to_arena()
	# Holding LMB repeats the basic chain / rapid fire once each swing ends.
	if _debug_auto_attack or Input.is_action_pressed("attack"):
		if _auto_repeat_guard <= 0.0 and Input.is_action_just_released("attack") == false:
			if _debug_auto_attack or Input.is_action_pressed("attack"):
				_attempt_slot(&"attack")


func _physics_action(delta: float) -> void:
	action_elapsed += delta
	var skill := action_skill
	if skill == null:
		fsm.transition(GameConstants.PlayerState.IDLE)
		return
	if skill.special == &"dash":
		var dash_start: float = skill.cast_time
		var dash_end: float = skill.cast_time + skill.active_time
		var u := clampf((action_elapsed - dash_start) / maxf(dash_end - dash_start, 0.001), 0.0, 1.0)
		# Linear dash: sampled by AttackResolver every physics frame, so no tunnelling.
		var pos := action_start.lerp(action_end, u)
		global_position = Vector3(pos.x, 0.0, pos.z)
		velocity = Vector3.ZERO
		if u > 0.0 and u < 0.995:
			_action_tick_ghost -= delta
			if _action_tick_ghost <= 0.0:
				_action_tick_ghost = 0.07
				if VFXPoolManager.has_method("spawn_afterimage"):
					VFXPoolManager.spawn_afterimage(self, skill.vfx_color, 0.34)
				rig.set_locomotion(1.0, 1.0)
		move_and_slide()
		_clamp_to_arena()
	elif skill.special == &"dash_alt":
		pass
	else:
		velocity.x = move_toward(velocity.x, 0.0, DECELERATION * delta)
		velocity.z = move_toward(velocity.z, 0.0, DECELERATION * delta)
		velocity.y = 0.0
		move_and_slide()
	if action_elapsed >= action_duration:
		_finish_action()


func _finish_action() -> void:
	var finished := action_skill
	action_inst_id = -1
	# Basic chain memory survives into the idle gap for `chain_window` seconds.
	if finished != null and finished.slot in [&"basic_1", &"basic_2", &"basic_3"]:
		combo_next_slot = finished.combo_next
		combo_timer = finished.chain_window
	else:
		combo_next_slot = &""
		combo_timer = 0.0
	_auto_repeat_guard = 0.035
	# Leave ACTION first so validate_cast accepts the buffered follow-up.
	fsm.transition(GameConstants.PlayerState.IDLE)
	var next_slot := buffered_slot
	if next_slot != &"" and buffer_time > 0.0:
		buffered_slot = &""
		buffer_time = 0.0
		# Auto-repeat LMB takes priority over a stale buffered skill.
		if _attempt_slot(next_slot):
			return
	# Holding LMB auto-chains (also covers test bots that use _debug_auto_attack).
	if Input.is_action_pressed("attack") or _debug_auto_attack:
		if _attempt_slot(&"attack"):
			return
	action_skill = null
	rig.end_action()
	rig.set_mode(&"normal")


func _start_dodge() -> bool:
	if not fsm.state in [GameConstants.PlayerState.IDLE, GameConstants.PlayerState.MOVE, GameConstants.PlayerState.ACTION]:
		return false
	if dodge_cd_remaining > 0.0:
		SkillManager.cast_denied.emit(&"dodge", "闪避冷却中")
		return false
	if fsm.state == GameConstants.PlayerState.ACTION:
		if action_elapsed < float(action_skill.dodge_cancel_from):
			return false
		_abort_action(true)
	var input_vec := _read_move_input()
	var dir := Vector3(input_vec.x, 0, input_vec.y)
	if dir.length_squared() < 0.01:
		dir = Vector3(aim_dir.x, 0, aim_dir.z)
	dir = dir.normalized()
	_dodge_start = Vector3(global_position.x, 0.0, global_position.z)
	var dist := DODGE_DISTANCE * GameManager.dodge_distance_mult
	var end := GameConstants.clamp_to_arena(_dodge_start + dir * dist, 0.62)
	_dodge_end = Vector3(end.x, 0.0, end.z)
	_dodge_dir = dir
	dodge_elapsed = 0.0
	_dodge_ghost_timer = 0.0
	_perfect_this_dodge = false
	dodge_cd_remaining = GameManager.dodge_cooldown
	fsm.transition(GameConstants.PlayerState.DODGE)
	rig.set_mode(&"dodge")
	rig.end_action()
	_clear_buffered()
	velocity = Vector3.ZERO
	AudioManager.play_sfx("dodge", -5.0, 1.0, 0.05)
	if VFXPoolManager.has_method("spawn_afterimage"):
		VFXPoolManager.spawn_afterimage(self, GameColor.dodge_color(), 0.3)
	VFXPoolManager.emit_particles("dust", Vector3(_dodge_start.x, 0.08, _dodge_start.z), Color(0.44, 0.5, 0.6),
		Vector3.UP, 0.35, 0.5, 0.55, 88.0)
	dodge_performed.emit(false)
	return true


func _physics_dodge(delta: float) -> void:
	dodge_elapsed += delta
	var dur := DODGE_DURATION
	var u := clampf(dodge_elapsed / dur, 0.0, 1.0)
	var eased := 1.0 - pow(1.0 - u, 2.2)
	var pos := _dodge_start.lerp(_dodge_end, eased)
	global_position = Vector3(pos.x, 0.0, pos.z)
	velocity = Vector3.ZERO
	_dodge_ghost_timer -= delta
	if _dodge_ghost_timer <= 0.0:
		_dodge_ghost_timer = 0.055
		if VFXPoolManager.has_method("spawn_afterimage"):
			VFXPoolManager.spawn_afterimage(self, GameColor.dodge_color() if not _perfect_this_dodge else Color(1.0, 0.95, 0.7), 0.28)
	if dodge_elapsed >= dur:
		fsm.transition(GameConstants.PlayerState.IDLE)
		rig.set_mode(&"normal")
		_snap_facing()
		# Consume a buffered follow-up that was pressed during the final frames.
		if buffered_slot != &"" and buffer_time > 0.0:
			var slot := buffered_slot
			_clear_buffered()
			_attempt_slot(slot)


func is_invincible() -> bool:
	if fsm.state == GameConstants.PlayerState.DEAD:
		return true
	return fsm.state == GameConstants.PlayerState.DODGE and dodge_elapsed <= DODGE_IFRAMES


func can_be_hit() -> bool:
	return not is_invincible()


func receive_enemy_hit(hit: HitEvent) -> bool:
	## Only AttackResolver calls this after the authoritative shape test passed.
	## Returns true if the hit was applied (even if a shield absorbed it); false
	## if evaded through invulnerability frames.
	if is_dead() or GameManager.run_state != GameConstants.RunState.RUNNING:
		return false
	if is_invincible():
		if fsm.state == GameConstants.PlayerState.DODGE and dodge_elapsed <= DODGE_IFRAMES:
			_trigger_perfect_dodge(hit)
			hit.metadata["evaded_perfect"] = true
		else:
			hit.metadata["evaded_perfect"] = false
		return false
	var source := str(hit.metadata.get("source_name", "深渊"))
	var before_hp := GameManager.hp
	var effective := GameManager.take_damage(hit.damage, source)
	# Damage numbers should show actual HP damage, not shield-absorbed amount.
	hit.damage = float(effective)
	hit.is_kill = GameManager.hp <= 0
	_last_damage_source = source
	if effective <= 0:
		# Shield fully absorbed the blow: light flash and feedback, no stagger.
		rig.flash_hit(0.45)
		VFXPoolManager.flash_light(global_position + Vector3(0, 1.1, 0), Color(0.62, 0.85, 1.0), 2.4, 3.4, 0.18, 2)
		return true
	_on_damaged(hit)
	return true


func _on_damaged(hit: HitEvent) -> void:
	rig.flash_hit(1.0)
	AudioManager.play_sfx("player_hurt", -3.0, 1.0, 0.04)
	if GameManager.hp <= 0:
		_die(hit)
		return
	# Super-armoured actions keep going (damage lands, no stagger).
	if fsm.state == GameConstants.PlayerState.ACTION and action_skill != null and action_skill.super_armor:
		GameManager.notify("霸体承受了冲击", Color(0.9, 0.8, 0.7))
		return
	_abort_action(false)
	hitstun_remaining = maxf(hit.hitstun, 0.16)
	var push_dir := hit.hit_direction
	if push_dir.length_squared() < 0.001:
		push_dir = Vector3(global_position.x - hit.attacker.global_position.x, 0, global_position.z - hit.attacker.global_position.z).normalized() if hit.attacker != null and is_instance_valid(hit.attacker) else -get_facing_dir()
	push_velocity = Vector3(push_dir.x, 0, push_dir.z).normalized() * maxf(hit.knockback * 2.3, 4.0)
	fsm.transition(GameConstants.PlayerState.HITSTUN)
	rig.set_mode(&"hitstun")
	rig.end_action()
	combo_timer = 0.0
	combo_next_slot = &""
	_clear_buffered()


func _physics_hitstun(delta: float) -> void:
	hitstun_remaining -= delta
	var decay := exp(-7.5 * delta)
	push_velocity *= decay
	velocity.x = push_velocity.x
	velocity.z = push_velocity.z
	velocity.y = 0.0
	move_and_slide()
	_clamp_to_arena()
	if hitstun_remaining <= 0.0 or push_velocity.length() < 0.25:
		push_velocity = Vector3.ZERO
		rig.set_mode(&"normal")
		fsm.transition(GameConstants.PlayerState.IDLE)


func _die(hit: HitEvent) -> void:
	if fsm.state == GameConstants.PlayerState.DEAD:
		return
	_abort_action(false)
	_clear_buffered()
	velocity = Vector3.ZERO
	push_velocity = Vector3.ZERO
	fsm.transition(GameConstants.PlayerState.DEAD)
	rig.end_action()
	rig.set_mode(&"dead")
	AudioManager.play_sfx("player_death", -1.0)
	died.emit()


func _trigger_perfect_dodge(hit: HitEvent) -> void:
	if _perfect_this_dodge:
		return
	_perfect_this_dodge = true
	GameManager.on_perfect_dodge()
	HitstopManager.request_slowmo(0.3, 0.25, 3)
	PostProcessDirector.request_chromatic(0.65, 0.22, 4)
	PostProcessDirector.request_heat(0.3, 0.28, 3)
	PostProcessDirector.request_radial_blur(0.3, 0.18, 4)
	AudioManager.play_sfx("perfect_dodge", -1.0)
	SkillManager.add_charge(10.0)
	var stacks := GameManager.buff_stacks(&"dodge_counter")
	var p := center_of_body()
	VFXPoolManager.spawn_flare(p, Color(1.0, 0.96, 0.8), 2.8, 0.24, 5.0, 4, "cross")
	VFXPoolManager.spawn_flare(p, Color(0.65, 0.85, 1.0), 3.8, 0.34, 2.4, 3, "glow")
	VFXPoolManager.flash_light(p, Color(0.72, 0.9, 1.0), 4.0, 5.6, 0.26, 4)
	VFXPoolManager.shockwave(Vector3(p.x, 0.03, p.z), Color(0.8, 0.93, 1.0), 2.6, 0.32, 4)
	VFXPoolManager.emit_particles("mote", p, Color(0.84, 0.92, 1.0), Vector3.UP, 0.55, 1.5, 1.1)
	rig.flash_hit(0.8)
	var rumble := GameManager.current_room.get("camera_rig") as CameraRig
	if rumble != null:
		rumble.pulse_fov(-1.6, 0.22, 3)
		rumble.add_shake(0.16)
	if stacks > 0:
		empowered_mult = 1.45 if stacks == 1 else 1.80
		var cd := 1.5 if stacks == 1 else 2.5
		var reduced := SkillManager.reduce_cooldowns(cd)
		GameManager.notify("极限闪避 · 反击已强化" + ("（冷却 -%.1fs）" % reduced if reduced > 0.0 else ""),
			Color(1.0, 0.94, 0.7))
	else:
		GameManager.notify("极限闪避 · 大招充能 +10", Color(0.8, 0.94, 1.0))
	dodge_performed.emit(true)


func consume_empower_mult() -> float:
	var m := empowered_mult
	empowered_mult = 1.0
	return m


func on_buff_changed(_id: StringName) -> void:
	pass


func _abort_action(cancel_resolver: bool) -> void:
	if action_inst_id >= 0 and cancel_resolver:
		AttackResolver.cancel_player_skill(action_inst_id)
	action_inst_id = -1
	action_skill = null
	rig.end_action()


func _snap_facing() -> void:
	facing_yaw = atan2(aim_dir.x, -aim_dir.z)


func center_of_body() -> Vector3:
	return global_position + Vector3(0, 1.15, 0)


func prepare_room(spawn_pos: Vector3) -> void:
	## Called between rooms / on run start. Clears transient control state but
	## keeps health, boons and (by design) skill cooldowns.
	global_position = Vector3(spawn_pos.x, 0.0, spawn_pos.z)
	velocity = Vector3.ZERO
	push_velocity = Vector3.ZERO
	_abort_action(false)
	_clear_buffered()
	hitstun_remaining = 0.0
	resonance_counter = 0
	empowered_mult = 1.0
	combo_timer = 0.0
	combo_next_slot = &""
	dodge_cd_remaining = 0.0
	dodge_elapsed = 0.0
	aim_dir = Vector3(0.0, 0.0, -1.0)
	facing_yaw = 0.0
	visual_root.rotation.y = 0.0
	rig.end_action()
	rig.set_mode(&"normal")
	if fsm.state != GameConstants.PlayerState.IDLE:
		fsm.state = GameConstants.PlayerState.IDLE
		fsm.state_changed.emit(GameConstants.PlayerState.IDLE, GameConstants.PlayerState.IDLE)


func _clamp_to_arena() -> void:
	var p := global_position
	p.x = clampf(p.x, -GameConstants.ROOM_HALF_EXTENTS.x + 0.55, GameConstants.ROOM_HALF_EXTENTS.x - 0.55)
	p.z = clampf(p.z, -GameConstants.ROOM_HALF_EXTENTS.y + 0.55, GameConstants.ROOM_HALF_EXTENTS.y - 0.55)
	p.y = 0.0
	global_position = p


func debug_force_action(action: String) -> void:
	## Test rig hook; still goes through the exact same buffered public entry.
	_request_terminal_action(action)


func debug_set_auto_attack(enabled: bool) -> void:
	_debug_auto_attack = enabled


func debug_snapshot() -> Dictionary:
	return {
		"state": GameConstants.STATE_NAMES[fsm.state], "skill": action_skill.id if action_skill != null else &"",
		"elapsed": action_elapsed, "duration": action_duration, "buffered": buffered_slot,
		"dodge_cd": dodge_cd_remaining, "dodge_elapsed": dodge_elapsed, "invincible": is_invincible(),
		"empowered": empowered_mult, "requests": _request_count, "resonance": resonance_counter,
		"combo_next": combo_next_slot, "pos": global_position,
	}

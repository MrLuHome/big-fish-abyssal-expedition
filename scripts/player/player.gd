class_name Player
extends CharacterBody3D
## Player controller (keyboard-only controls).
##   Arrow keys → 8-way movement; the pressed direction also turns the fish.
##   A S D F G H Q W E R T Y → 12 skills cast exactly along the facing direction.
##   Space → dodge. No mouse position is read for aiming or attacks.
## Combat commands flow:
##   _unhandled_input → buffer → SkillManager.try_cast → cast_requested → _on_cast_requested
## Only _on_cast_requested starts an action. AttackResolver owns all hit geometry,
## timing, hit ids and buff-triggered extra hits. All state changes go through
## CombatStateMachine; rendering is handled by FishRig.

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
const ACTION_NAMES: Array[String] = [
	"skill_1", "skill_2", "skill_3", "skill_4", "skill_5", "skill_6",
	"skill_7", "skill_8", "skill_9", "skill_10", "skill_11", "skill_12", "dodge",
]

var class_id := "sword"
var fsm := CombatStateMachine.new()
var rig: FishRig
var visual_root: Node3D
var shape_node: CollisionShape3D

var aim_point := Vector3(0, 0, -4)
var aim_dir := Vector3(0, 0, -1)
var facing_yaw := 0.0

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
var _request_count := 0
var _input_blocked_cleared := false
var _last_damage_source := ""
var _invincible_hint_given := false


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
	rig = FishRig.new()
	rig.name = "FishRig"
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
		for action in ACTION_NAMES:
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


func get_aim_dir() -> Vector3:
	return aim_dir


func debug_set_aim(point: Vector3) -> void:
	## Test/scripting hook. With mouse aiming removed this simply turns the fish
	## toward a world point; combat direction remains the facing direction.
	var origin := Vector3(global_position.x, 0.0, global_position.z)
	var d := Vector3(point.x - origin.x, 0.0, point.z - origin.z)
	if d.length_squared() > 0.0004:
		aim_dir = d.normalized()
		facing_yaw = atan2(aim_dir.x, -aim_dir.z)
		aim_point = Vector3(point.x, 0.0, point.z)
		visual_root.rotation.y = facing_yaw


func clear_debug_aim() -> void:
	pass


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
		for action in ACTION_NAMES:
			Input.action_release(action)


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
		if remaining <= BUFFER_WINDOW + 0.02:
			buffered_slot = slot
			buffer_time = BUFFER_WINDOW
	elif fsm.state == GameConstants.PlayerState.DODGE:
		var remaining_dodge := DODGE_DURATION - dodge_elapsed
		if remaining_dodge <= BUFFER_WINDOW + 0.02:
			buffered_slot = slot
			buffer_time = BUFFER_WINDOW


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
	# Single authoritative cast call. SkillManager validates state, cooldown, charge.
	return SkillManager.try_cast(slot)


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
	_invincible_hint_given = false
	# Holding an arrow key while pressing a skill turns first, then casts: the
	# keyboard direction is the only aiming input in the game.
	_face_move_input()
	var aim_data := _resolve_cast_aim(skill)
	action_dir = aim_data["dir"]
	action_aim = aim_data["point"]
	if skill.special == &"dash":
		action_end = AttackResolver.dash_endpoint(str(skill.class_id), action_start, action_dir)
	else:
		action_end = action_start
	fsm.transition(GameConstants.PlayerState.ACTION)
	rig.begin_action(skill)
	rig.set_mode(&"normal")
	_action_tick_ghost = 0.0
	_clear_buffered()
	var inst := AttackResolver.begin_skill(skill, self, action_dir, action_aim)
	action_inst_id = int(inst.get("id", -1))
	# Face the committed action direction immediately for crisp readability.
	facing_yaw = atan2(action_dir.x, -action_dir.z)
	visual_root.rotation.y = facing_yaw
	velocity.x = 0.0
	velocity.z = 0.0


func _resolve_cast_aim(skill: SkillData) -> Dictionary:
	var origin := Vector3(global_position.x, 0.0, global_position.z)
	var dir := aim_dir
	if dir.length_squared() < 0.0004:
		dir = Vector3(0.0, 0.0, -1.0)
	dir = Vector3(dir.x, 0.0, dir.z).normalized()
	# No cursor, no target snapping: delayed areas land straight ahead along the
	# facing direction at the skill's own anchor distance.
	var reach := maxf(skill.aim_distance, 0.5)
	var point := origin + dir * reach
	point = GameConstants.clamp_to_arena(Vector3(point.x, 0.0, point.z), 0.5)
	return {"dir": dir, "point": point}


func _room_enemies() -> Array:
	var room: Node = GameManager.current_room
	if room != null and is_instance_valid(room) and room.has_method("get_alive_enemies"):
		return room.get_alive_enemies()
	return []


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
		if buffer_time <= 0.0 and fsm.state in [GameConstants.PlayerState.ACTION, GameConstants.PlayerState.DODGE]:
			buffered_slot = &""
	if dodge_cd_remaining > 0.0:
		dodge_cd_remaining = maxf(dodge_cd_remaining - delta, 0.0)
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
	## Facing is driven purely by the last movement direction. During an action
	## or dodge the direction is locked; after it ends, held arrows turn again.
	if fsm.state == GameConstants.PlayerState.IDLE or fsm.state == GameConstants.PlayerState.MOVE:
		_face_move_input()
	if aim_dir.length_squared() < 0.0004:
		aim_dir = Vector3(0.0, 0.0, -1.0)
	facing_yaw = atan2(aim_dir.x, -aim_dir.z)
	aim_point = Vector3(global_position.x + aim_dir.x * 4.0, 0.0, global_position.z + aim_dir.z * 4.0)


func _face_move_input() -> void:
	## Direction keys both move and aim. This is also called right before a cast
	## so pressing a direction and a skill on the same frame turns first.
	var input_vec := _read_move_input()
	if input_vec.length_squared() > 0.0004:
		input_vec = input_vec.normalized()
		aim_dir = Vector3(input_vec.x, 0.0, input_vec.y).normalized()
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
	action_inst_id = -1
	# Leave ACTION first so validate_cast accepts the buffered follow-up.
	fsm.transition(GameConstants.PlayerState.IDLE)
	var next_slot := buffered_slot
	if next_slot != &"" and buffer_time > 0.0:
		buffered_slot = &""
		buffer_time = 0.0
		if _attempt_slot(next_slot):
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
	aim_dir = dir
	facing_yaw = atan2(aim_dir.x, -aim_dir.z)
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
	if fsm.state == GameConstants.PlayerState.DODGE and dodge_elapsed <= DODGE_IFRAMES:
		return true
	# Large-area skills (H..Y, i.e. skill_6..skill_12) are fully invulnerable
	# from cast start through recovery. Normal attacks and dashes are not.
	return (fsm.state == GameConstants.PlayerState.ACTION
		and action_skill != null
		and action_skill.grants_invincibility)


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
			if fsm.state == GameConstants.PlayerState.ACTION and action_skill != null and action_skill.grants_invincibility:
				hit.metadata["evaded_skill_invincible"] = true
				if not _invincible_hint_given:
					_invincible_hint_given = true
					GameManager.notify("大范围招式 · 无敌施放，伤害无效", Color(1.0, 0.88, 0.55))
					VFXPoolManager.spawn_flare(global_position + Vector3(0, 1.2, 0), Color(1.0, 0.87, 0.5), 2.3, 0.28, 3.4, 3, "cross")
					VFXPoolManager.flash_light(global_position + Vector3(0, 1.1, 0), Color(1.0, 0.83, 0.45), 2.2, 4.2, 0.20, 3)
					AudioManager.play_sfx("perfect_dodge", -7.0, 0.8, 0.03)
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


func debug_snapshot() -> Dictionary:
	return {
		"state": GameConstants.STATE_NAMES[fsm.state], "skill": action_skill.id if action_skill != null else &"",
		"elapsed": action_elapsed, "duration": action_duration, "buffered": buffered_slot,
		"dodge_cd": dodge_cd_remaining, "dodge_elapsed": dodge_elapsed, "invincible": is_invincible(),
		"empowered": empowered_mult, "requests": _request_count, "resonance": resonance_counter,
		"facing": aim_dir, "aim": aim_point, "pos": global_position,
		"grants_invincibility": action_skill.grants_invincibility if action_skill != null else false,
	}

extends Node
## Single entry point for player abilities. Input never spawns attacks directly:
## it goes through try_cast(), which performs all validation, consumes cooldown
## and ultimate charge, and emits exactly one cast_requested(skill) event.
## Cooldowns tick in combat time (pause stops them; HitStop slows them).

signal cast_requested(skill: SkillData)
signal cast_denied(slot: StringName, reason: String)
signal cooldowns_changed
signal charge_changed(value: float)
signal skills_changed

const CORE_SLOTS: Array[StringName] = [&"heavy", &"skill_1", &"skill_2", &"skill_3", &"ultimate"]
const ALL_SLOTS: Array[StringName] = [&"basic_1", &"basic_2", &"basic_3", &"heavy", &"skill_1", &"skill_2", &"skill_3", &"ultimate"]

var class_id: String = ""
var skills: Dictionary = {}
var cooldowns: Dictionary = {}
var ult_charge: float = 0.0
var player_ref: Node3D
var _last_emitted_charge := -1.0


func setup_for_class(selected_class: String) -> void:
	class_id = selected_class
	skills.clear()
	cooldowns.clear()
	for slot in ALL_SLOTS:
		var s := SkillLibrary.get_by_slot(selected_class, slot)
		if s != null:
			skills[slot] = s
			cooldowns[slot] = 0.0
	ult_charge = 35.0
	_last_emitted_charge = -1.0
	charge_changed.emit(ult_charge)
	skills_changed.emit()
	cooldowns_changed.emit()


func clear_session() -> void:
	player_ref = null
	skills.clear()
	cooldowns.clear()
	class_id = ""
	ult_charge = 0.0


func register_player(player: Node3D) -> void:
	player_ref = player


func unregister_player(player: Node3D) -> void:
	if player_ref == player:
		player_ref = null


func get_skill(slot: StringName) -> SkillData:
	return skills.get(slot, null)


func get_basic(step: int) -> SkillData:
	return skills.get(StringName("basic_%d" % clampi(step, 1, 3)), null)


func get_ultimate_ready() -> bool:
	return ult_charge >= 100.0


func is_on_cooldown(slot: StringName) -> bool:
	return float(cooldowns.get(slot, 0.0)) > 0.001


func get_cooldown_remaining(slot: StringName) -> float:
	return maxf(float(cooldowns.get(slot, 0.0)), 0.0)


func get_cooldown_ratio(slot: StringName) -> float:
	var s: SkillData = get_skill(slot)
	if s == null:
		return 0.0
	var total := maxf(s.cooldown * GameManager.cooldown_mult, 0.001)
	return clampf(get_cooldown_remaining(slot) / total, 0.0, 1.0)


func try_cast(slot: StringName) -> bool:
	if GameManager.run_state != GameConstants.RunState.RUNNING or GameManager.input_blocked:
		cast_denied.emit(slot, "当前无法行动")
		return false
	var player := player_ref
	if player == null or not is_instance_valid(player) or not player.has_method("validate_cast"):
		return false
	if not skills.has(slot):
		cast_denied.emit(slot, "技能未解锁")
		return false
	var skill: SkillData = skills[slot]
	if is_on_cooldown(slot):
		cast_denied.emit(slot, "冷却中")
		return false
	if skill.is_ultimate and not get_ultimate_ready():
		cast_denied.emit(slot, "大招充能不足")
		return false
	if not bool(player.validate_cast(skill)):
		return false
	# Validation complete → single authoritative cast event.
	if skill.cooldown > 0.0:
		cooldowns[slot] = skill.cooldown * GameManager.cooldown_mult
	if skill.is_ultimate:
		_set_charge(0.0)
	cast_requested.emit(skill)
	return true


func _set_charge(value: float) -> void:
	ult_charge = clampf(value, 0.0, 100.0)
	charge_changed.emit(ult_charge)
	cooldowns_changed.emit()


func add_charge(amount: float) -> void:
	if class_id == "":
		return
	if amount == 0.0:
		return
	_set_charge(ult_charge + amount)


func on_enemy_hit(level: int, is_kill: bool) -> void:
	var gain := 0.0
	match level:
		GameConstants.HitLevel.LIGHT:
			gain = 1.1
		GameConstants.HitLevel.HEAVY:
			gain = 2.2
		GameConstants.HitLevel.BREAK:
			gain = 3.0
		GameConstants.HitLevel.KILL:
			gain = 4.0
		GameConstants.HitLevel.FINISHER:
			gain = 4.0
	if is_kill:
		gain += 2.5
	add_charge(gain)


func on_enemy_killed() -> void:
	var stacks := GameManager.buff_stacks(&"cooldown_backflow")
	if stacks <= 0:
		return
	var active: Array[StringName] = []
	for slot in CORE_SLOTS:
		if slot != &"ultimate" and float(cooldowns.get(slot, 0.0)) > 0.05:
			active.append(slot)
	if not active.is_empty():
		var chosen: StringName = active[GameManager.rng.randi_range(0, active.size() - 1)]
		var reduction := 2.0 if stacks == 1 else 3.5
		cooldowns[chosen] = maxf(float(cooldowns[chosen]) - reduction, 0.0)
		cooldowns_changed.emit()
	if stacks >= 2:
		add_charge(2.0)


func reduce_cooldowns(amount: float, exclude: StringName = &"") -> float:
	## Returns the largest actual reduction so feedback can be matched to it.
	var largest := 0.0
	for slot in CORE_SLOTS:
		if slot == exclude or slot == &"ultimate":
			continue
		var remaining := float(cooldowns.get(slot, 0.0))
		if remaining > 0.05:
			var new_value := maxf(remaining - amount, 0.0)
			largest = maxf(largest, remaining - new_value)
			cooldowns[slot] = new_value
	if largest > 0.0:
		cooldowns_changed.emit()
	return largest


func _process(delta: float) -> void:
	if class_id == "":
		return
	if GameManager.run_state != GameConstants.RunState.RUNNING or GameManager.input_blocked:
		return
	var changed := false
	for slot in cooldowns.keys():
		var remaining := float(cooldowns[slot])
		if remaining > 0.0:
			var new_value := maxf(remaining - delta, 0.0)
			cooldowns[slot] = new_value if new_value > 0.001 else 0.0
			changed = true
	if changed:
		cooldowns_changed.emit()


func debug_reset_cooldowns() -> void:
	for slot in cooldowns.keys():
		cooldowns[slot] = 0.0
	cooldowns_changed.emit()


func debug_fill_ultimate() -> void:
	_set_charge(100.0)

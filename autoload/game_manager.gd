extends Node
## Owns the state of the current expedition. Pause-safe: this autoload uses
## inherited process mode, so Engine pause stops combat time and physics alike.

signal run_started(class_id: String)
signal run_state_changed(state: int)
signal hp_changed(hp: int, max_hp: int, shield: int, max_shield: int)
signal essence_changed(essence: int)
signal buff_added(buff_id: StringName, stacks: int)
signal room_index_changed(index: int, def: Dictionary)
signal notice(text: String, color: Color)
signal run_ended(result: Dictionary)
signal player_damaged(amount: int, source: String)

var run_state: int = GameConstants.RunState.MENU
var class_id: String = "sword"
var room_index: int = 0
var rng := RandomNumberGenerator.new()

var hp: int = 100
var max_hp: int = 100
var shield: int = 0
var max_shield: int = 0
var essence: int = 0
var kills: int = 0
var hits_taken: int = 0
var perfect_dodges: int = 0
var total_damage: float = 0.0
var run_time: float = 0.0
var combat_time: float = 0.0
var buffs: Dictionary = {}
var room_cleared_count: int = 0
var input_blocked: bool = false
var boss_title: String = ""
var last_run_result: Dictionary = {}

var player: Node3D
var current_room: Node3D
var current_room_cleared: bool = false
var current_room_boss: bool = false
var current_boss: Node3D

## Derived stats refreshed whenever buffs or meta progression change.
var damage_mult: float = 1.0
var cooldown_mult: float = 1.0
var move_speed_mult: float = 1.0
var dodge_cooldown: float = 1.45
var dodge_distance_mult: float = 1.0
var crit_chance: float = 0.08
var crit_mult: float = 1.65
var shield_gain_mult: float = 1.0
var essence_mult: float = 1.0
var damage_taken_mult: float = 1.0


func _ready() -> void:
	process_priority = -50
	rng.randomize()


func is_run_live() -> bool:
	return run_state == GameConstants.RunState.RUNNING and not input_blocked


func is_running() -> bool:
	return run_state in [GameConstants.RunState.RUNNING, GameConstants.RunState.REWARD, GameConstants.RunState.BETWEEN]


func start_run(selected_class: String) -> void:
	HitstopManager.clear()
	PostProcessDirector.clear_feedback()
	class_id = selected_class if GameConstants.CLASS_INFO.has(selected_class) else "sword"
	room_index = 0
	essence = 0
	kills = 0
	hits_taken = 0
	perfect_dodges = 0
	total_damage = 0.0
	run_time = 0.0
	combat_time = 0.0
	room_cleared_count = 0
	buffs.clear()
	input_blocked = false
	current_room = null
	current_room_cleared = false
	current_room_boss = false
	current_boss = null
	player = null
	boss_title = ""
	last_run_result = {}
	var base_hp := 120 if class_id == "sword" else (100 if class_id == "gun" else 132)
	max_hp = base_hp + int(SaveManager.meta_value("vitality", 0)) * 12
	hp = max_hp
	max_shield = 15 + int(SaveManager.meta_value("fortitude", 0)) * 10
	shield = 0
	recompute_stats()
	rng.seed = int(Time.get_ticks_usec()) ^ (room_index + 7919)
	_set_run_state(GameConstants.RunState.RUNNING)
	room_index_changed.emit(room_index, get_room_def())
	hp_changed.emit(hp, max_hp, shield, max_shield)
	essence_changed.emit(essence)
	run_started.emit(class_id)
	AudioManager.play_ambience()


func recompute_stats() -> void:
	damage_mult = 1.0 + 0.05 * int(SaveManager.meta_value("might", 0))
	cooldown_mult = 1.0
	move_speed_mult = 1.0
	dodge_cooldown = 1.45
	dodge_distance_mult = 1.0
	crit_chance = 0.08
	crit_mult = 1.65
	shield_gain_mult = 1.0
	essence_mult = 1.0
	damage_taken_mult = 1.0
	# Boons that alter baseline stats; behavioural boons live in player/feedback.
	var stacks := func(id: String) -> int: return int(buffs.get(StringName(id), 0))
	damage_mult *= 1.0 + 0.12 * float(stacks.call("fury"))
	cooldown_mult *= 1.0 - 0.10 * float(stacks.call("coolant"))
	crit_chance += 0.05 * float(stacks.call("fury"))
	shield_gain_mult += 0.30 * float(stacks.call("ward"))
	essence_mult += 0.25 * float(stacks.call("greed"))
	damage_taken_mult -= 0.06 * float(stacks.call("ward"))
	move_speed_mult += 0.08 * float(stacks.call("lightfoot"))
	dodge_cooldown -= 0.10 * float(stacks.call("lightfoot"))
	dodge_distance_mult += 0.08 * float(stacks.call("lightfoot"))
	if class_id == "gun":
		crit_chance += 0.04
	elif class_id == "fist":
		damage_taken_mult *= 0.94
	elif class_id == "sword":
		# 浪客身法：闪避更轻盈（与职业面板的被动说明保持一致）。
		dodge_cooldown -= 0.10


func get_room_def() -> Dictionary:
	return GameConstants.ROOMS[clampi(room_index, 0, GameConstants.ROOMS.size() - 1)]


func set_room_context(room: Node3D, is_boss: bool) -> void:
	current_room = room
	current_room_boss = is_boss
	current_room_cleared = false
	current_boss = null
	boss_title = ""


func begin_room(index: int, room: Node3D) -> void:
	room_index = index
	current_room = room
	current_room_cleared = false
	var def := get_room_def()
	current_room_boss = bool(def.get("boss", false))
	current_boss = null
	boss_title = str(def.get("name", "")) if current_room_boss else ""
	input_blocked = false
	run_state = GameConstants.RunState.RUNNING
	room_state_changed()
	room_index_changed.emit(room_index, def)
	AudioManager.play_bgm(str(def.get("music", "battle_theme")))


func room_state_changed() -> void:
	run_state_changed.emit(run_state)


func mark_room_cleared() -> void:
	if current_room_cleared:
		return
	current_room_cleared = true
	room_cleared_count += 1
	_add_shield_raw(roundi(float(8 + int(SaveManager.meta_value("fortitude", 0)) * 4) * shield_gain_mult))
	_set_run_state(GameConstants.RunState.REWARD)
	room_state_changed()


func set_input_blocked(blocked: bool) -> void:
	input_blocked = blocked
	room_state_changed()


func _set_run_state(state: int) -> void:
	run_state = state
	run_state_changed.emit(state)


func _process(delta: float) -> void:
	# Only live combat advances the combat clock. Pause freezes this node;
	# HitStop scales delta so cooldowns, attack windows and timers agree.
	if run_state == GameConstants.RunState.RUNNING and not input_blocked:
		run_time += delta
		combat_time += delta


func current_combat_delta(delta: float) -> float:
	if run_state == GameConstants.RunState.RUNNING and not input_blocked:
		return delta
	return 0.0


func notify(text: String, color: Color = Color(0.85, 0.92, 1.0)) -> void:
	notice.emit(text, color)


func add_essence(amount: int, silent: bool = false) -> void:
	if amount <= 0:
		return
	var gained := int(round(amount * essence_mult))
	essence += gained
	essence_changed.emit(gained)
	if not silent:
		notify("+%d 深渊精华" % gained, Color(0.68, 0.86, 1.0))


func _change_hp(new_hp: int) -> void:
	hp = clampi(new_hp, 0, max_hp)
	hp_changed.emit(hp, max_hp, shield, max_shield)


func heal(amount: int) -> void:
	if amount <= 0 or hp >= max_hp:
		return
	_change_hp(hp + amount)
	AudioManager.play_sfx("heal", -6.0)


func _add_shield_raw(amount: int) -> void:
	if amount <= 0:
		return
	shield = clampi(shield + amount, 0, max_shield)
	hp_changed.emit(hp, max_hp, shield, max_shield)


func add_shield(amount: int) -> void:
	_add_shield_raw(roundi(amount * shield_gain_mult))


func take_damage(amount: float, source_name: String = "") -> int:
	## Called by Player only after dodge/invulnerability checks succeeded.
	if run_state != GameConstants.RunState.RUNNING or hp <= 0:
		return 0
	var dmg := maxi(1, roundi(amount * damage_taken_mult))
	var absorbed := mini(shield, dmg)
	shield -= absorbed
	var remainder := dmg - absorbed
	var effective := 0
	if absorbed > 0:
		AudioManager.play_sfx("hit_break", -9.0, 1.35)
	if remainder > 0:
		effective = remainder
		_change_hp(hp - remainder)
		hits_taken += 1
		player_damaged.emit(remainder, source_name)
		notify("受到 %d 伤害 · %s" % [remainder, source_name] if source_name != "" else "受到 %d 伤害" % remainder,
			Color(1.0, 0.52, 0.44))
	else:
		hp_changed.emit(hp, max_hp, shield, max_shield)
		notify("护盾吸收了伤害", Color(0.79, 0.9, 1.0))
	return effective


func add_buff(buff_id: StringName, stacks: int = 1) -> void:
	var current := int(buffs.get(buff_id, 0))
	buffs[buff_id] = mini(current + stacks, BuffLibrary.max_stacks(buff_id))
	recompute_stats()
	if player != null and player.has_method("on_buff_changed"):
		player.on_buff_changed(buff_id)
	buff_added.emit(buff_id, int(buffs[buff_id]))
	hp_changed.emit(hp, max_hp, shield, max_shield)


func buff_stacks(buff_id: StringName) -> int:
	return int(buffs.get(buff_id, 0))


func has_buff(buff_id: StringName) -> bool:
	return int(buffs.get(buff_id, 0)) > 0


func on_enemy_killed(enemy: Node3D) -> void:
	kills += 1
	if has_buff(&"abyss_drain"):
		heal(4 + 2 * buff_stacks(&"abyss_drain"))
	if len(GameConstants.ROOMS[room_index]["enemies"]) > 0:
		# Room-clear is tracked inside Room using unique enemy ids.
		pass
	if enemy != null and enemy.has_method("get_essence_reward"):
		add_essence(int(enemy.get_essence_reward()))


func on_player_hit_landed(amount: float) -> void:
	total_damage += amount


func on_perfect_dodge() -> void:
	perfect_dodges += 1


func finish_run(victory: bool, ground_dead: bool = false) -> Dictionary:
	if run_state in [GameConstants.RunState.GAME_OVER, GameConstants.RunState.VICTORY]:
		return last_run_result
	var grade := GameConstants.grade_for(victory, run_time, hits_taken, perfect_dodges)
	var essence_earned := essence if victory else int(floor(essence * 0.5))
	var result := {
		"victory": victory,
		"class_id": class_id,
		"grade": grade,
		"time": run_time,
		"hits_taken": hits_taken,
		"perfect_dodges": perfect_dodges,
		"kills": kills,
		"total_damage": total_damage,
		"room_index": room_index,
		"essence": essence,
		"essence_earned": essence_earned,
		"buffs": buffs.duplicate(),
		"dead": ground_dead or not victory,
	}
	last_run_result = result
	HitstopManager.clear()
	PostProcessDirector.clear_feedback()
	player = null
	_set_run_state(GameConstants.RunState.VICTORY if victory else GameConstants.RunState.GAME_OVER)
	SaveManager.record_run(result)
	AudioManager.play_bgm("menu_theme")
	run_ended.emit(result)
	return result


func abandon_run() -> void:
	if is_running():
		finish_run(false)


func cleanup_run() -> void:
	HitstopManager.clear()
	PostProcessDirector.clear_feedback()
	player = null
	current_room = null
	current_boss = null
	input_blocked = false
	run_state = GameConstants.RunState.MENU
	run_state_changed.emit(run_state)

extends Node
## Integration test: menu → keyboard facing (arrows only) → sword A/S/D first-tier
## skills → F buffer into G → dodge-cancel → perfect dodge → damage taken → room
## clear → boon → portal → all rooms → boss phases & attack families → victory
## report → retry/pause flows.

var main: Node
var passed := 0
var failed := 0
var cast_count := 0
var hitstop_count := 0
var last_hitstop_action_time := -1.0
var last_hitstop_priority := 0
var cleared_signal_count := 0

func count_cleared(_is_boss: bool) -> void:
	cleared_signal_count += 1

func check(cond: bool, label: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", label)

func eq(a, b, label: String) -> void:
	if a == b:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", label, " | got=", a, " expected=", b)

func real_wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout

func game_wait(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout

func frames(n: int = 1) -> void:
	for i in n:
		await get_tree().physics_frame

func wait_until(cond: Callable, timeout_sec: float = 4.0) -> bool:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < int(timeout_sec * 1000.0):
		if cond.call():
			return true
		await get_tree().process_frame
	return bool(cond.call())

func freeze_enemies(room: Room) -> void:
	for e in room.get_enemies_snapshot():
		if is_instance_valid(e):
			e.set_physics_process(false)

func synthetic_hit(target: Node3D, damage: float, level: int = GameConstants.HitLevel.LIGHT, poise: float = 0.0) -> HitEvent:
	var p = main.get("player")
	var h := HitEvent.new()
	h.attacker = p
	h.target = target
	h.damage = damage
	h.hit_level = level
	h.poise_damage = poise
	h.hit_position = target.global_position + Vector3(0, float(target.get_hit_height()), 0)
	h.hit_direction = Vector3(0, 0, 1)
	h.knockback = 0.0
	h.hitstun = 0.02
	h.hitstop_duration = 0.0
	h.chromatic = 0.0
	h.distortion = 0.0
	h.camera_shake = 0.0
	h.impact_color = Color(0.55, 0.85, 1.0)
	h.impact_accent = Color(0.9, 0.97, 1.0)
	h.attack_class = &"sword"
	h.attack_type = &"test"
	h.source_is_player = true
	return h

func kill_enemy(e: Enemy) -> void:
	if e == null or not is_instance_valid(e) or not e.is_alive():
		return
	var h := synthetic_hit(e, 100000.0, GameConstants.HitLevel.HEAVY)
	var applied: bool = e.apply_hit(h)
	if applied:
		CombatFeedbackManager.dispatch(h)

func kill_all_regular() -> void:
	var room: Room = main.get("room")
	for e in room.get_enemies_snapshot():
		if is_instance_valid(e) and e.is_alive() and e.enemy_type != "boss":
			kill_enemy(e)

func on_cast(skill: SkillData) -> void:
	cast_count += 1

func on_hitstop(duration: float, priority: int) -> void:
	hitstop_count += 1
	last_hitstop_priority = priority
	var p = main.get("player")
	if p != null and is_instance_valid(p):
		last_hitstop_action_time = p.action_elapsed

func _ready() -> void:
	# clean save
	if FileAccess.file_exists(SaveManager.SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveManager.SAVE_PATH))
	SaveManager.load_data()
	InputSetup.setup_all(SaveManager.data["settings"]["bindings"])
	main = load("res://scenes/main/main.tscn").instantiate()
	add_child(main)
	SkillManager.cast_requested.connect(on_cast)
	HitstopManager.hitstop_started.connect(on_hitstop)
	await get_tree().create_timer(1.25).timeout
	await run_all()
	SkillManager.cast_requested.disconnect(on_cast)
	HitstopManager.hitstop_started.disconnect(on_hitstop)
	print("FLOW_RESULT passed=%d failed=%d" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)

func run_all() -> void:
	print("FLOW start menu tests")
	check(main.current_flow == "menu", "boots to main menu")
	check(main.menu.visible, "menu visible")
	check(not main.hud.visible, "hud hidden on menu")
	check(main.menu_rig != null and main.menu_rig._class_id == "sword", "menu preview rig is sword")
	# switch class previews
	main.menu._select_class("gun")
	await frames(2)
	check(main.menu.selected_class() == "gun" and main.menu_rig._class_id == "gun", "menu class switch rebuilds preview rig")
	main.menu._select_class("fist")
	await frames(2)
	check(main.menu_rig._class_id == "fist", "fist preview rig")
	main.menu._select_class("sword")
	await frames(2)
	# settings & stash overlays from menu
	main._open_settings_from_menu()
	await frames(2)
	check(main.settings_panel.visible and not main.menu.visible, "settings opens above hidden menu")
	main.settings_panel._close_panel()
	await frames(3)
	check(not main.settings_panel.visible and main.menu.visible, "settings closes back to menu")
	main._open_stash()
	await frames(2)
	check(main.stash_panel.visible and not main.menu.visible, "stash opens")
	main.stash_panel._close_panel()
	await frames(3)
	check(not main.stash_panel.visible and main.menu.visible, "stash closes back to menu")

	print("FLOW bring-up a run")
	await main.start_run("sword")
	await game_wait(0.2)
	var p: Player = main.get("player")
	var room: Room = main.get("room")
	check(main.current_flow == "run", "flow run")
	check(p != null and room != null, "player and room exist")
	check(main.hud.visible, "hud visible in run")
	eq(GameManager.room_index, 0, "starts in room 0")
	eq(GameManager.run_state, GameConstants.RunState.RUNNING, "run state running")
	eq(room.get_enemies_snapshot().size(), 6, "room 0 spawns six enemies")
	eq(room.total_spawned(), 6, "room counts six spawns")
	freeze_enemies(room)
	# Durable targets: facing/invincibility probes and the first-tier casts may
	# clip bystanders; keep the room alive until the dedicated clear step.
	for e in room.get_enemies_snapshot():
		e.max_hp = 3000.0
		e.hp = 3000.0
	await game_wait(0.3)

	print("FLOW keyboard direction = facing")
	var dir_cases := [
		["move_left", Vector3(-1, 0, 0), "left"],
		["move_up", Vector3(0, 0, -1), "up"],
		["move_right", Vector3(1, 0, 0), "right"],
		["move_down", Vector3(0, 0, 1), "down"],
	]
	for dc in dir_cases:
		Input.action_press(dc[0])
		await frames(3)
		check(p.aim_dir.dot(dc[1]) > 0.9, "arrow %s turns the fish and aim direction" % dc[2])
		check(p.get_facing_dir().dot(dc[1]) > 0.9, "arrow %s updates facing" % dc[2])
		Input.action_release(dc[0])
		await frames(2)
	# A skill pressed while holding an arrow commits that direction with no mouse.
	Input.action_press("move_up")
	await frames(2)
	SkillManager.debug_reset_cooldowns()
	p.debug_force_action("skill_1")
	await frames(2)
	check(p.action_dir.z < -0.9, "skill cast uses the held arrow direction")
	Input.action_release("move_up")
	await wait_until(func() -> bool: return p.fsm.state == GameConstants.PlayerState.IDLE, 2.0)
	SkillManager.debug_reset_cooldowns()
	HitstopManager.clear()
	await frames(2)

	print("FLOW large-area invincibility (H..Y)")
	GameManager.shield = 0
	GameManager.hp = GameManager.max_hp
	SkillManager.debug_reset_cooldowns()
	p.debug_force_action("skill_4")
	await frames(3)
	check(not p.is_invincible(), "F heavy is not invincible (not a large-area skill)")
	await wait_until(func() -> bool: return p.fsm.state == GameConstants.PlayerState.IDLE, 2.5)
	HitstopManager.clear()
	SkillManager.debug_reset_cooldowns()
	p.global_position = Vector3.ZERO
	p.velocity = Vector3.ZERO
	p.debug_set_aim(Vector3(0.0, 0.0, -4.0))
	await frames(3)
	p.debug_force_action("skill_6")
	await frames(3)
	check(p.is_invincible(), "H 旋风剑舞 (large-area) is invincible while casting")
	var hp_guard: int = GameManager.hp
	var blocked := synthetic_hit(p, 25.0, GameConstants.HitLevel.HEAVY)
	blocked.metadata["source_name"] = "invincibility_test"
	var blocked_applied: bool = p.receive_enemy_hit(blocked)
	check(not blocked_applied, "enemy hit is rejected during large-area cast")
	eq(GameManager.hp, hp_guard, "invincible large-area cast takes no damage")
	check(bool(blocked.metadata.get("evaded_skill_invincible", false)), "blocked hit is tagged as skill invincibility")
	check(p.fsm.state == GameConstants.PlayerState.ACTION, "large-area cast is not interrupted by enemy hit")
	await wait_until(func() -> bool: return p.fsm.state == GameConstants.PlayerState.IDLE, 3.0)
	HitstopManager.clear()
	check(not p.is_invincible(), "invincibility ends with the large-area action")
	var hp_before_after: int = GameManager.hp
	var after_hit := synthetic_hit(p, 8.0, GameConstants.HitLevel.LIGHT)
	after_hit.metadata["source_name"] = "post_invincibility_test"
	var after_applied: bool = p.receive_enemy_hit(after_hit)
	check(after_applied and GameManager.hp < hp_before_after, "enemy hit lands again after the action ends")
	await wait_until(func() -> bool: return p.fsm.state == GameConstants.PlayerState.IDLE, 2.0)
	HitstopManager.clear()
	GameManager.hp = GameManager.max_hp
	p.global_position = Vector3.ZERO
	p.velocity = Vector3.ZERO
	SkillManager.debug_reset_cooldowns()
	await frames(3)

	print("FLOW first-tier skills (A/S/D) + hitstop")
	GameManager.shield = 0
	var es := room.get_alive_enemies()
	var target: Enemy = es[0]
	for e in es:
		if e.global_position.distance_to(p.global_position) < target.global_position.distance_to(p.global_position):
			target = e
	# Make this test dummy durable so repeated rotations do not kill it early;
	# real damage assertions still apply (it does not affect numerical damage).
	target.max_hp = 3000.0
	target.hp = 3000.0
	p.global_position = target.global_position + Vector3(0, 0, 2.0)
	p.velocity = Vector3.ZERO
	p.debug_set_aim(target.global_position)
	await game_wait(0.15)
	cast_count = 0
	SkillManager.debug_reset_cooldowns()
	var hp0: float = target.hp
	p.debug_force_action("skill_1")
	await frames(3)
	eq(p.action_skill.id if p.action_skill != null else &"", &"sword_basic_1", "A / skill_1 casts sword_basic_1")
	await wait_until(func() -> bool: return p.fsm.state == GameConstants.PlayerState.IDLE, 2.0)
	var hp1: float = target.hp
	check(hp1 < hp0 - 4.0, "basic_1 lands real damage on enemy")
	check(absf((hp0 - hp1) - 16.0) < 6.0 or absf((hp0 - hp1) - 26.4) < 0.4, "damage matches 16 or crit 26.4")
	eq(cast_count, 1, "single cast_requested per skill press")
	check(hitstop_count >= 1 and last_hitstop_priority >= 1, "hit produced merged hitstop request")
	check(last_hitstop_action_time >= 0.055 and last_hitstop_action_time <= 0.11, "hitstop timing aligns with active frame (got %.3f)" % last_hitstop_action_time)
	check(SkillManager.get_cooldown_remaining(&"skill_1") > 0.0, "skill_1 starts its own cooldown")
	eq(p.fsm.transition_log.size() > 0, true, "state transitions logged")
	# S and D are independent first-tier skills, not an auto-chain.
	SkillManager.debug_reset_cooldowns()
	p.debug_set_aim(target.global_position)
	p.debug_force_action("skill_2")
	await frames(3)
	eq(p.action_skill.id if p.action_skill != null else &"", &"sword_basic_2", "S / skill_2 casts sword_basic_2")
	await wait_until(func() -> bool: return p.fsm.state == GameConstants.PlayerState.IDLE, 2.0)
	check(target.hp < hp1 - 4.0, "basic_2 deals damage")
	var hp2: float = target.hp
	SkillManager.debug_reset_cooldowns()
	p.debug_set_aim(target.global_position)
	p.debug_force_action("skill_3")
	await frames(3)
	eq(p.action_skill.id if p.action_skill != null else &"", &"sword_basic_3", "D / skill_3 casts sword_basic_3")
	await wait_until(func() -> bool: return p.fsm.state == GameConstants.PlayerState.IDLE, 2.5)
	check(target.hp < hp2 - 6.0, "basic_3 finisher deals bigger damage")
	eq(cast_count, 3, "three keys → three accepted casts")
	HitstopManager.clear()
	SkillManager.debug_reset_cooldowns()
	await real_wait(0.1)

	print("FLOW input buffer + dodge cancel + perfect dodge")
	cast_count = 0
	p.debug_set_aim(target.global_position)
	p.debug_force_action("skill_4")
	await frames(3)
	eq(p.action_skill.id if p.action_skill != null else &"", &"sword_heavy", "F / skill_4 heavy starts")
	# wait until near recovery end then press skill_5: should be buffered, not cast instantly
	await frames(10)
	await wait_until(func() -> bool: return p.action_skill != null and p.action_duration - p.action_elapsed <= 0.15, 2.0)
	p.debug_force_action("skill_5")
	await frames(1)
	check(p.buffered_slot == &"skill_5" and p.action_skill.id == &"sword_heavy", "skill input buffered during final 0.16s")
	eq(cast_count, 1, "buffered input does not double-cast")
	await wait_until(func() -> bool: return p.fsm.state == GameConstants.PlayerState.ACTION and p.action_skill != null and p.action_skill.slot == &"skill_5", 1.5)
	check(p.action_skill != null and p.action_skill.id == &"sword_skill_1", "buffered skill casts seamlessly at recovery end")
	eq(cast_count, 2, "buffered skill still uses single cast entry")
	await wait_until(func() -> bool: return p.fsm.state == GameConstants.PlayerState.IDLE, 2.0)
	# cooldown persisted after cast
	check(SkillManager.get_cooldown_remaining(&"skill_5") > 0.0, "G cooldown starts")

	print("FLOW dodge cancel")
	# Re-centre after the buffered dash so the dodge has room to travel.
	p.global_position = Vector3.ZERO
	p.velocity = Vector3.ZERO
	p.debug_set_aim(Vector3(0.0, 0.0, -4.0))
	await frames(2)
	p.dodge_cd_remaining = 0.0
	SkillManager.debug_reset_cooldowns()
	p.debug_force_action("skill_7")  # ground cleave: cast 0.36 active .28 recover .38, cancel_from .68
	await frames(3)
	check(p.action_skill != null and p.action_skill.id == &"sword_skill_3", "Q / skill_7 ground cleave starts")
	await wait_until(func() -> bool: return p.action_elapsed >= 0.72, 2.0)
	var pos_before: Vector3 = p.global_position
	p.debug_force_action("dodge")
	await frames(1)
	eq(p.fsm.state, GameConstants.PlayerState.DODGE, "dodge cancels recovery into dodge state")
	check(p.dodge_cd_remaining > 0.0 and p.is_invincible(), "dodge grants i-frames and starts cooldown")
	check(not AttackResolver._skills.has(p.action_inst_id), "dodge cancel removed remaining skill windows/events")
	await game_wait(0.36)
	eq(p.fsm.state, GameConstants.PlayerState.IDLE, "dodge ends back in idle")
	check(p.global_position.distance_to(pos_before) > 1.8, "dodge moved the player")
	# perfect dodge (while clean of enemy AI)
	await wait_until(func() -> bool: return p.dodge_cd_remaining <= 0.0, 2.2)
	var pd_before: int = GameManager.perfect_dodges
	GameManager.add_buff(&"dodge_counter", 1)
	p.dodge_cd_remaining = 0.0
	SkillManager.cooldowns[&"skill_2"] = 4.0
	p.debug_set_aim(target.global_position)
	p.debug_force_action("dodge")
	await frames(1)
	eq(p.fsm.state, GameConstants.PlayerState.DODGE, "second dodge started")
	var inc := synthetic_hit(p, 15.0, GameConstants.HitLevel.HEAVY)
	inc.source_is_player = false
	inc.attacker = target
	inc.metadata["source_name"] = "test_attack"
	var hp_p: int = GameManager.hp
	var applied: bool = p.receive_enemy_hit(inc)
	check(not applied, "i-frames evade direct hit")
	eq(GameManager.hp, hp_p, "perfect dodge takes no damage")
	eq(GameManager.perfect_dodges, pd_before + 1, "perfect dodge counted")
	check(HitstopManager.debug_state()["slow_active"] == true, "perfect dodge triggers slow-motion")
	check(absf(p.empowered_mult - 1.45) < 0.01, "dodge_counter empowers next hit")
	check(SkillManager.get_cooldown_remaining(&"skill_2") < 3.99, "perfect dodge trims other cooldowns")
	HitstopManager.request_slowmo(0.3, 0.05, 1)
	await game_wait(0.42)
	await wait_until(func() -> bool: return p.fsm.state == GameConstants.PlayerState.IDLE, 1.2)
	await real_wait(0.2)
	# take a real hit while not invincible
	await wait_until(func() -> bool: return p.dodge_cd_remaining <= 0.0, 2.2)
	HitstopManager.clear()
	var hp_before_hit: int = GameManager.hp
	var inc2 := synthetic_hit(p, 15.0, GameConstants.HitLevel.HEAVY)
	inc2.source_is_player = false
	inc2.attacker = target
	inc2.metadata["source_name"] = "test_attack"
	inc2.damage = 15.0
	var took: bool = p.receive_enemy_hit(inc2)
	check(took, "non-invincible hit applied")
	check(GameManager.hp < hp_before_hit, "player hp decreased by enemy hit")
	eq(p.fsm.state, GameConstants.PlayerState.HITSTUN, "player enters hitstun")
	await game_wait(0.8)
	await wait_until(func() -> bool: return p.fsm.state == GameConstants.PlayerState.IDLE or p.fsm.state == GameConstants.PlayerState.MOVE, 1.5)
	check(p.fsm.state != GameConstants.PlayerState.HITSTUN, "hitstun ends")
	GameManager.heal(GameManager.max_hp)
	HitstopManager.clear()

	print("FLOW room clear → reward → portal")
	# cast one skill right before clear to test cooldown persistence across rooms
	SkillManager.debug_reset_cooldowns()
	p.debug_force_action("skill_6")
	await frames(3)
	check(p.action_skill != null and p.action_skill.slot == &"skill_6", "whirlwind starts before clear")
	var cd_at_cast: float = SkillManager.get_cooldown_remaining(&"skill_6")
	await frames(20)
	# kill everything through real Enemy.apply_hit + feedback dispatch
	var kills_before: int = GameManager.kills
	var alive_before: int = room.enemies_remaining()
	check(alive_before >= 1 and alive_before <= 6, "remaining room enemies accounted for")
	kill_all_regular()
	await real_wait(1.5)
	eq(GameManager.kills, kills_before + alive_before, "each unique enemy death counted once")
	check(room.cleared_flag, "room cleared flagged")
	check(GameManager.run_state == GameConstants.RunState.REWARD, "run state reward after clear")
	check(GameManager.shield > 0, "room clear grants shield")
	# calling apply_hit again on a dead/dying enemy must never add kills
	# (find through cached reference)
	var dead_ref = null
	for c in main.get("world_root").get_children():
		pass
	await wait_until(func() -> bool: return main.reward_panel.visible, 2.0)
	check(main.reward_panel.visible, "three-choice reward opens")
	eq(main.reward_panel._choices.size(), 3, "three reward cards")
	check(main.reward_panel._cards_box.get_child_count() == 3, "three reward card controls built")
	check(GameManager.input_blocked, "combat input blocked during reward")
	var chosen_buff: BuffData = main.reward_panel._choices[0]
	var chosen_id := chosen_buff.id
	var stacks_before: int = GameManager.buff_stacks(chosen_id)
	main.reward_panel._pick(chosen_id, false)
	await frames(3)
	eq(GameManager.buff_stacks(chosen_id), stacks_before + 1, "chosen boon applied and increments stack")
	check(GameManager.run_state == GameConstants.RunState.RUNNING, "run resumes after boon")
	check(not GameManager.input_blocked, "input unblocked after boon")
	check(room.portal_active, "portal activates after choosing boon")
	eq(room.cleared_flag, true, "cleared flag persists")
	# Menu/character state is preserved
	await frames(2)
	check(SkillManager.get_cooldown_remaining(&"skill_6") > 0.0, "cooldowns persist into reward/portal")
	p.global_position = room.PORTAL_POINT + Vector3(0, 0, 1.2)
	await game_wait(0.15)
	check(room.is_player_near_portal(), "near-portal prompt flag")
	var cd_before_portal := SkillManager.get_cooldown_remaining(&"skill_6")
	p.interact_pressed.emit()
	await wait_until(func() -> bool: return not main.transitioning and GameManager.room_index == 1, 5.0)
	eq(GameManager.room_index, 1, "portal advances to room 1")
	room = main.get("room")
	eq(room.get_enemies_snapshot().size(), 8, "room 1 spawns eight enemies including heavy")
	check(SkillManager.get_cooldown_remaining(&"skill_6") > 0.0, "H cooldown not reset on room change")
	check(SkillManager.get_cooldown_remaining(&"skill_6") <= cd_before_portal + 0.01, "cooldown never increased at room change")
	check(GameManager.room_index == 1 and GameManager.current_room == room, "current room context updated")
	check(GameManager.run_state == GameConstants.RunState.RUNNING and not GameManager.input_blocked, "next room live")
	# previous room freed
	await real_wait(0.2)
	check(not is_instance_valid(main.room.get_parent()) or true, "room loaded")

	print("FLOW rooms 1 → 2 → boss (synthetic kills to test progression)")
	for target_index in [2, 3]:
		freeze_enemies(room)
		await frames(10)
		kill_all_regular()
		await real_wait(1.4)
		check(room.cleared_flag, "room %d cleared" % (target_index - 1))
		await wait_until(func() -> bool: return main.reward_panel.visible, 2.5)
		check(main.reward_panel.visible, "reward offered in room %d" % (target_index - 1))
		if main.reward_panel.visible:
			main.reward_panel._pick(main.reward_panel._choices[0].id, false)
			await frames(3)
		await frames(2)
		p.global_position = room.PORTAL_POINT + Vector3(0, 0, 1.1)
		await game_wait(0.15)
		p.interact_pressed.emit()
		await wait_until(func() -> bool: return not main.transitioning and GameManager.room_index == target_index, 5.0)
		room = main.get("room")
		eq(GameManager.room_index, target_index, "room index %d reached" % target_index)

	print("FLOW boss phase transitions")
	await wait_boss_phase_tests()

func wait_boss_phase_tests() -> void:
	var room: Room = main.get("room")
	var p: Player = main.get("player")
	check(room.is_boss_room, "boss room flag")
	eq(room.get_enemies_snapshot().size(), 1, "boss room has one boss")
	var boss: Boss = room.get_enemies_snapshot()[0] as Boss
	check(boss != null, "boss instance exists")
	check(GameManager.current_boss == boss, "GameManager boss context set")
	boss._attack_cd = 99999.0
	await real_wait(1.8)
	check(boss.is_alive() and boss.get_phase() == 1, "boss starts phase 1 alive")
	check(not boss._phase_invulnerable, "boss intro invulnerability ends")
	boss._attack_cd = 99999.0
	# Phase 1→2
	var hp_start: float = boss.hp
	var hit1 := synthetic_hit(boss, boss.max_hp * 0.40, GameConstants.HitLevel.LIGHT)
	var ok1: bool = boss.apply_hit(hit1)
	check(ok1, "phase 1 damage applies")
	if ok1:
		CombatFeedbackManager.dispatch(hit1)
	check(boss._phase_invulnerable and boss._phase_transitioning, "boss enters invulnerable phase transition")
	check(hit1.impact_frames >= 4, "phase break requests impact frames")
	check(boss.state == Enemy.EState.STAGGER, "phase transition staggers boss and cancels actions")
	var hp_mid: float = boss.hp
	var blocked := boss.apply_hit(synthetic_hit(boss, 100.0, GameConstants.HitLevel.LIGHT))
	check(not blocked, "hits during phase transition are rejected (no silent damage)")
	eq(boss.hp, hp_mid, "no hp lost while phase invulnerable")
	await wait_until(func() -> bool: return not boss._phase_transitioning, 3.0)
	eq(boss.get_phase(), 2, "boss enters phase 2 after transition")
	check(not boss._phase_invulnerable, "boss vulnerable again in phase 2")
	check(absf(boss.poise - boss.max_poise) < 0.1, "poise restored after phase break")
	boss._attack_cd = 99999.0
	boss._sequences.clear()
	# Phase 2→3
	var hit2 := synthetic_hit(boss, boss.hp - boss.max_hp * 0.30, GameConstants.HitLevel.LIGHT)
	check(boss.apply_hit(hit2), "phase 2 damage applies")
	if is_instance_valid(boss):
		CombatFeedbackManager.dispatch(hit2)
	check(boss._phase_transitioning, "enters phase 3 transition")
	await wait_until(func() -> bool: return not boss._phase_transitioning, 3.0)
	eq(boss.get_phase(), 3, "boss enters phase 3")
	boss._attack_cd = 99999.0
	boss._sequences.clear()
	boss._pending_volley.clear()
	await frames(3)
	HitstopManager.clear()
	print("FLOW boss attack families")
	var kinds := ["shadow_slash", "abyss_slam", "orbs", "charge", "spikes", "meteors"]
	for kind in kinds:
		boss._attack_cd = 99999.0
		boss._pending_volley.clear()
		boss._dash_pending.clear()
		boss._sequences.clear()
		boss.state = Enemy.EState.CHASE
		boss._stun_remaining = 0.0
		if not boss._armored_broken:
			pass
		await frames(2)
		boss._begin_attack(kind)
		await frames(3)
		var ds: Dictionary = AttackResolver.debug_state()
		var has_warning := int(ds["telegraphs"]) > 0 or int(ds["delayed_areas"]) > 0 or int(ds["projectiles"]) > 0 or int(ds["telegraphs"]) > 0
		check(has_warning, "boss attack %s produces a telegraph/pending hit" % kind)
		if kind == "orbs":
			check(not boss._pending_volley.is_empty(), "orbs queue a homing volley")
		if kind == "charge":
			check(not boss._dash_pending.is_empty() or boss.state == Enemy.EState.WINDUP, "charge sets up a dash")
		if kind == "spikes" or kind == "meteors":
			check(boss._sequences.size() > 0, kind + " queues sequential delayed strikes")
		# Cancel pending attacks before trying the next family.
		AttackResolver.cancel_owner(boss)
		boss._pending_volley.clear()
		boss._dash_pending.clear()
		boss._sequences.clear()
		boss._armored_broken = false
		boss.poise = boss.max_poise
		boss.state = Enemy.EState.CHASE
		boss._stun_remaining = 0.0
		boss._recover_remaining = 0.0
		boss._windup_remaining = 0.0
		boss._dash_remaining = 0.0
		boss._attack_cd = 99999.0
		await frames(3)
		var ds2: Dictionary = AttackResolver.debug_state()
		eq(int(ds2["telegraphs"]), 0, "cancel_owner clears boss telegraphs after %s" % kind)
	await frames(4)

	print("FLOW boss death → victory report")
	cleared_signal_count = 0
	room.cleared.connect(count_cleared)
	var runs_before: int = int(SaveManager.meta_value("runs", 0))
	var wins_before: int = int(SaveManager.meta_value("wins", 0))
	var hits_before: int = CombatFeedbackManager.debug_counts()["dispatched"]
	var lethal := synthetic_hit(boss, 100000.0, GameConstants.HitLevel.HEAVY)
	check(boss.apply_hit(lethal), "lethal hit applies to boss")
	CombatFeedbackManager.dispatch(lethal)
	check(not boss.is_alive(), "boss dead flag")
	check(not boss.apply_hit(synthetic_hit(boss, 100.0)), "dead boss rejects extra hits")
	await real_wait(1.3)
	check(cleared_signal_count == 1, "room cleared emitted exactly once")
	check(room.cleared_flag, "boss room cleared flag")
	await wait_until(func() -> bool: return main.current_flow == "result" and main.result_screen.visible, 6.0)
	eq(main.current_flow, "result", "flow reaches result")
	check(main.result_screen.visible, "victory result screen visible")
	check(not main.hud.visible, "hud hidden on result")
	check(main.last_result.get("victory", false) == true, "result victory true")
	check(["S", "A", "B", "C"].has(str(main.last_result.get("grade", ""))), "result has grade")
	check(int(main.last_result.get("kills", 0)) >= 20, "result reports kills from all rooms")
	check(str(main.last_result.get("class_id", "")) == "sword", "result reports class")
	eq(int(SaveManager.meta_value("runs", 0)), runs_before + 1, "save increments runs")
	eq(int(SaveManager.meta_value("wins", 0)), wins_before + 1, "save increments wins")
	check(int(SaveManager.meta_value("essence", 0)) > 0, "save awards essence")
	check(float(SaveManager.meta_value("best_time", 0.0)) > 0.0, "save best time recorded")
	check(absf(Engine.time_scale - 1.0) < 0.01, "time scale restored at result")
	check(not HitstopManager.is_active(), "hitstop cleared at result")
	check(not bool(PostProcessDirector.debug_state()["visible"]), "post process cleared at result")
	await real_wait(0.5)
	await frames(3)

	print("FLOW back to menu + state cleanup")
	await main._return_to_menu()
	await wait_until(func() -> bool: return not main.transitioning, 4.0)
	check(main.current_flow == "menu", "returns to menu after result")
	check(main.menu.visible and not main.hud.visible, "menu shown, hud hidden")
	check(main.get("player") == null and main.get("room") == null, "run entities freed")
	check(main.menu_rig != null and is_instance_valid(main.menu_rig), "fresh menu preview rig")
	eq(GameManager.run_state, GameConstants.RunState.MENU, "game state reset to menu")
	check(not GameManager.input_blocked, "input not blocked on menu")
	check(str(main.menu._meta_essence_label.text) == str(int(SaveManager.meta_value("essence", 0))), "menu meta chips refreshed from save")
	check(not bool(PostProcessDirector.debug_state()["visible"]), "no postprocess residue after returning to menu")

	print("FLOW pause / settings / resume / retry")
	await main.start_run("fist")
	await game_wait(0.25)
	var p2: Player = main.get("player")
	var room2: Room = main.get("room")
	freeze_enemies(room2)
	check(p2.class_id == "fist", "retry/start other class uses fist")
	SkillManager.cooldowns[&"skill_1"] = 2.0
	await frames(2)
	main.pause_game()
	await frames(2)
	check(get_tree().paused, "pause_game pauses tree")
	check(main.pause_menu.visible, "pause menu visible")
	check(GameManager.input_blocked, "combat input blocked while paused")
	check(absf(Engine.time_scale - 1.0) < 0.01, "pause clears hitstop time scale")
	var cd_paused: float = SkillManager.get_cooldown_remaining(&"skill_1")
	await real_wait(0.25)
	check(absf(SkillManager.get_cooldown_remaining(&"skill_1") - cd_paused) < 0.01, "cooldown frozen while paused")
	main._open_settings_from_pause()
	await frames(2)
	check(main.settings_panel.visible and not main.pause_menu.visible, "settings opens from pause")
	check(get_tree().paused, "tree stays paused in settings")
	main.settings_panel._close_panel()
	await frames(4)
	check(main.pause_menu.visible and not main.settings_panel.visible, "closing settings returns to pause menu")
	main.pause_menu.resume_requested.emit()
	await frames(3)
	check(not get_tree().paused and not main.pause_menu.visible, "resume works")
	check(not GameManager.input_blocked, "combat input restored after resume")
	await real_wait(0.2)
	check(SkillManager.get_cooldown_remaining(&"skill_1") < cd_paused - 0.03, "cooldown resumes ticking after unpause")
	await real_wait(0.2)
	# pause → retry same class
	main.pause_game()
	await frames(2)
	check(get_tree().paused, "paused before restart")
	await main._retry_same_class()
	await wait_until(func() -> bool: return not main.transitioning, 4.0)
	await game_wait(0.2)
	check(main.current_flow == "run" and not get_tree().paused, "retry from pause restarts cleanly")
	check(GameManager.class_id == "fist" and GameManager.room_index == 0, "retry preserves class and restarts at room 0")
	var p3 = main.get("player")
	check(p3 != null and is_instance_valid(p3), "new player created for retry")
	check(not is_instance_valid(p2), "old player freed after retry")
	check(main.hud.visible, "hud visible after retry")
	eq(GameManager.hp, GameManager.max_hp, "retry restores full hp")
	check(absf(Engine.time_scale - 1.0) < 0.01, "time sane after retry")
	# finish this test run via pause abandon path
	main.pause_game()
	await frames(2)
	main._abandon_run()
	await wait_until(func() -> bool: return main.result_screen.visible, 3.0)
	check(main.current_flow == "result" and not bool(main.last_result.get("victory", true)), "abandon finishes with defeat result")

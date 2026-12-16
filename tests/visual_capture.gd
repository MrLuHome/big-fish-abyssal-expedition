extends Node
## Final windowed capture tour (Forward+, 1600x900). Produces curated screenshots
## in tests/screens/final_*.png while freezing exact moments for inspection.
var main: Node
var out_dir: String

func wait(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout

func real_wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout

func frames(n: int = 1) -> void:
	for i in n:
		await get_tree().physics_frame

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("CAPTURE ", name)

func freeze_shot(name: String) -> void:
	get_tree().paused = true
	PostProcessDirector.process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("CAPTURE ", name)
	PostProcessDirector.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = false

func wait_until(cond: Callable, timeout_sec: float = 4.0) -> bool:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < int(timeout_sec * 1000.0):
		if cond.call():
			return true
		await get_tree().process_frame
	return bool(cond.call())

func _ready() -> void:
	out_dir = ProjectSettings.globalize_path("res://tests/screens")
	if FileAccess.file_exists(SaveManager.SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveManager.SAVE_PATH))
	SaveManager.load_data()
	main = load("res://scenes/main/main.tscn").instantiate()
	add_child(main)
	await real_wait(1.25)
	await shot("final_menu")
	main.menu._select_class("gun")
	await wait(0.28)
	await shot("final_menu_gun")
	main.menu._select_class("fist")
	await wait(0.28)
	await shot("final_menu_fist")
	main.menu._select_class("sword")
	await wait(0.12)
	await main.start_run("sword")
	await wait(0.3)
	var p = main.get("player")
	var room = main.get("room")
	for e in room.get_enemies_snapshot():
		e.set_physics_process(false)
	var dummy = room.get_alive_enemies()[0]
	for e in room.get_alive_enemies():
		if e.global_position.distance_to(p.global_position) < dummy.global_position.distance_to(p.global_position):
			dummy = e
	dummy.max_hp = 99999.0
	dummy.hp = 99999.0
	p.global_position = dummy.global_position + Vector3(0.0, 0.0, 2.0)
	p.velocity = Vector3.ZERO
	p.debug_set_aim(dummy.global_position)
	await wait_until(func() -> bool: return main.hud._banner.is_empty(), 4.0)
	await wait(0.25)
	await shot("final_combat")
	# basic hit freeze
	var before: float = dummy.hp
	p.debug_force_action("skill_1")
	await frames(3)
	await wait_until(func() -> bool: return dummy.hp < before, 1.0)
	await get_tree().process_frame
	await freeze_shot("final_combat_hit")
	await wait_until(func() -> bool: return p.fsm.state == GameConstants.PlayerState.IDLE, 2.0)
	HitstopManager.clear()
	await real_wait(0.2)
	# heavy: capture shortly after impact
	SkillManager.debug_reset_cooldowns()
	before = dummy.hp
	p.debug_set_aim(dummy.global_position)
	p.debug_force_action("skill_4")
	await frames(3)
	await wait_until(func() -> bool: return dummy.hp < before, 1.5)
	await wait(0.035)
	await freeze_shot("final_heavy")
	await wait_until(func() -> bool: return p.fsm.state == GameConstants.PlayerState.IDLE, 2.5)
	HitstopManager.clear()
	await real_wait(0.25)
	# whirlwind: capture mid-spin
	SkillManager.debug_reset_cooldowns()
	p.debug_force_action("skill_6")
	await frames(3)
	await wait_until(func() -> bool: return p.action_elapsed >= 0.42, 1.5)
	await freeze_shot("final_whirlwind")
	await wait_until(func() -> bool: return p.fsm.state == GameConstants.PlayerState.IDLE, 3.0)
	HitstopManager.clear()
	await real_wait(0.25)
	# Q: capture delay rift burst
	SkillManager.debug_reset_cooldowns()
	p.global_position = dummy.global_position + Vector3(0, 0, 2.0)
	p.debug_set_aim(dummy.global_position)
	await frames(4)
	p.debug_force_action("skill_5")
	await frames(3)
	await wait_until(func() -> bool: return p.action_elapsed >= 0.26, 1.0)
	await freeze_shot("final_dash")
	await wait_until(func() -> bool: return p.fsm.state == GameConstants.PlayerState.IDLE, 2.0)
	HitstopManager.clear()
	await real_wait(0.2)
	# ultimate: capture exact impact-frame moment (4 frames)
	SkillManager.debug_reset_cooldowns()
	SkillManager.debug_fill_ultimate()
	p.global_position = dummy.global_position + Vector3(0, 0, 2.0)
	p.dodge_cd_remaining = 0.0
	p.debug_set_aim(dummy.global_position)
	await frames(3)
	p.debug_force_action("skill_12")
	# Wait for the shader uniform itself (not just the request state) so the
	# freeze-frame captures the true black/white posterized effect on screen.
	var got_impact: bool = await wait_until(func() -> bool:
		var v = PostProcessDirector._material.get_shader_parameter("impact")
		return v != null and float(v) > 0.5, 4.0)
	print("CAPTURE ultimate impact=", got_impact)
	if got_impact:
		await freeze_shot("final_ultimate_impact")
	else:
		await shot("final_ultimate_miss")
	await wait_until(func() -> bool: return p.fsm.state == GameConstants.PlayerState.IDLE, 4.0)
	HitstopManager.clear()
	await real_wait(0.3)
	# reward + portal
	for e in room.get_alive_enemies():
		if e.is_alive():
			var h := HitEvent.new()
			h.attacker = p; h.target = e; h.damage = 999999.0; h.hit_level = GameConstants.HitLevel.LIGHT
			h.hit_position = e.global_position + Vector3(0, 1, 0); h.hitstop_duration = 0.0; h.source_is_player = true
			h.chromatic = 0.0; h.distortion = 0.0; h.camera_shake = 0.0
			if e.apply_hit(h):
				CombatFeedbackManager.dispatch(h)
	var got_reward: bool = await wait_until(func() -> bool: return main.reward_panel.visible, 3.0)
	if got_reward:
		await wait(0.25)
		await shot("final_reward")
		main.reward_panel._pick(main.reward_panel._choices[0].id, false)
		await wait(0.3)
		p.global_position = room.PORTAL_POINT + Vector3(0, 0, 1.25)
		await wait(0.4)
		await shot("final_portal")
	# Report layout over the arena backdrop (menu/hud hidden for clean capture).
	# Kept at the end so its hidden-focus state cannot influence combat captures.
	main.hud.set_hud_visible(false)
	main.result_screen.show_result({
		"victory": true, "class_id": "sword", "grade": "S", "time": 284.6, "kills": 28,
		"hits_taken": 1, "perfect_dodges": 5, "total_damage": 4360.0, "room_index": 3,
		"essence_earned": 88, "buffs": {"armor_break": 1, "ember_echo": 1, "dodge_counter": 1, "abyss_drain": 1},
	})
	await real_wait(0.25)
	await shot("final_result")
	print("CAPTURE_DONE reward=", got_reward)
	get_tree().quit(0)

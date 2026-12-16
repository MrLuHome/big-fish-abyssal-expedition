extends Node
## Windowed Forward+ capture tour for the DeepSeek Big Fish / 12-skill build.
## Produces docs-ready stills in tests/screens/new_*.png. Run:
##   HOME="$PWD/.runtime_home_capture" /Applications/Godot.app/Contents/MacOS/Godot \
##     --path . res://tests/final_capture.tscn

var main: Node
var p: Player
var room: Room
var dummy: Enemy
var out_dir: String


func wait(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


func real_wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


func frames(n: int = 1) -> void:
	for i in n:
		await get_tree().physics_frame


func wait_until(cond: Callable, timeout_sec: float = 5.0) -> bool:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < int(timeout_sec * 1000.0):
		if cond.call():
			return true
		await get_tree().process_frame
	return bool(cond.call())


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


func _ready() -> void:
	out_dir = ProjectSettings.globalize_path("res://tests/screens")
	if FileAccess.file_exists(SaveManager.SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveManager.SAVE_PATH))
	SaveManager.load_data()
	main = load("res://scenes/main/main.tscn").instantiate()
	add_child(main)
	await wait_until(func() -> bool:
		return bool(main.get("_booted")) and SceneRouter._get_rect().color.a < 0.02, 10.0)
	await real_wait(0.55)
	print("BOOT capture fade alpha=", SceneRouter._get_rect().color.a)

	# ── Menu: three fish outfits + overlays ─────────────────────────────────
	await shot("new_menu_sword")
	main.menu._select_class("gun")
	await wait(0.40)
	await shot("new_menu_gun")
	main.menu._select_class("fist")
	await wait(0.40)
	await shot("new_menu_fist")
	main._open_stash()
	await wait(0.30)
	await shot("new_stash")
	main.stash_panel._close_panel()
	await wait(0.30)
	main._open_settings_from_menu()
	await wait(0.30)
	await shot("new_settings")
	main.settings_panel._close_panel()
	await wait(0.35)
	main.menu._select_class("sword")
	await wait(0.25)

	# ── Run: sword ───────────────────────────────────────────────────────────
	await main.start_run("sword")
	await wait(0.45)
	p = main.get("player") as Player
	room = main.get("room") as Room
	for e in room.get_enemies_snapshot():
		e.set_physics_process(false)
		e.max_hp = 99999.0
		e.hp = 99999.0
	await _place_dummy_and_player(2.0)
	await wait_until(func() -> bool: return main.hud._banner.is_empty(), 5.0)
	await real_wait(0.3)
	await shot("new_combat_idle")
	main.hud._first_room_hint = false
	main.hud.queue_redraw()
	await frames(2)

	# A · 潮刃起势
	SkillManager.debug_reset_cooldowns()
	await _face_dummy()
	var before: float = dummy.hp
	p.debug_force_action("skill_1")
	await frames(3)
	await wait_until(func() -> bool: return dummy.hp < before, 1.2)
	await get_tree().process_frame
	await freeze_shot("new_combat_hit")
	await wait_until(func() -> bool: return p.fsm.state == GameConstants.PlayerState.IDLE, 2.0)
	HitstopManager.clear()
	await real_wait(0.2)

	# F · 裂空上挑
	await _reset_for_skill(2.0)
	SkillManager.debug_reset_cooldowns()
	before = dummy.hp
	p.debug_force_action("skill_4")
	await frames(3)
	await wait_until(func() -> bool: return dummy.hp < before, 2.0)
	await wait(0.03)
	await freeze_shot("new_skill4_upcut")
	await wait_until(func() -> bool: return p.fsm.state == GameConstants.PlayerState.IDLE, 2.5)
	HitstopManager.clear()
	await real_wait(0.25)

	# H · 旋风剑舞
	await _reset_for_skill(2.0)
	SkillManager.debug_reset_cooldowns()
	p.debug_force_action("skill_6")
	await frames(3)
	await wait_until(func() -> bool: return p.action_elapsed >= 0.46 and p.action_skill != null and p.action_skill.slot == &"skill_6", 1.6)
	await freeze_shot("new_skill6_whirlwind")
	await wait_until(func() -> bool: return p.fsm.state == GameConstants.PlayerState.IDLE, 3.0)
	HitstopManager.clear()
	await real_wait(0.25)

	# W · 霜轮乱舞
	await _reset_for_skill(2.0)
	SkillManager.debug_reset_cooldowns()
	p.debug_force_action("skill_8")
	await frames(3)
	await wait_until(func() -> bool: return p.action_elapsed >= 0.50 and p.action_skill != null and p.action_skill.slot == &"skill_8", 1.8)
	await shot("new_skill8_frostwheel")
	await wait_until(func() -> bool: return p.fsm.state == GameConstants.PlayerState.IDLE, 3.0)
	HitstopManager.clear()
	await real_wait(0.3)

	# R · 千刃潮生 (pre-finale 禁式)
	await _reset_for_skill(3.0)
	SkillManager.debug_reset_cooldowns()
	p.debug_force_action("skill_10")
	await frames(3)
	await wait_until(func() -> bool: return p.action_elapsed >= 0.86 and p.action_skill != null and p.action_skill.slot == &"skill_10", 2.0)
	await shot("new_skill10_swordrain")
	if p.is_invincible():
		var hp_before_block: int = GameManager.hp
		var fake_hit := HitEvent.new()
		fake_hit.attacker = null
		fake_hit.target = p
		fake_hit.damage = 18.0
		fake_hit.hit_level = GameConstants.HitLevel.HEAVY
		fake_hit.hit_position = p.global_position + Vector3(0.0, 1.2, 0.0)
		fake_hit.hit_direction = Vector3(0.0, 0.0, 1.0)
		fake_hit.knockback = 2.0
		fake_hit.hitstun = 0.2
		fake_hit.metadata["source_name"] = "深渊试炼"
		var blocked_applied: bool = p.receive_enemy_hit(fake_hit)
		await wait(0.10)
		await shot("new_invincible_block")
		print("CAPTURE invincible_block applied=", blocked_applied, " hp=", hp_before_block, "->", GameManager.hp)
	await wait_until(func() -> bool: return p.fsm.state == GameConstants.PlayerState.IDLE, 4.0)
	HitstopManager.clear()
	await real_wait(2.2)
	SkillManager.debug_reset_cooldowns()
	await wait_until(func() -> bool: return main.hud._banner.is_empty(), 4.0)

	# Y · 万剑归宗 — 全屏终式 (overlay still + true impact frame)
	p.global_position = Vector3.ZERO
	p.velocity = Vector3.ZERO
	p.debug_set_aim(Vector3(0.0, 0.0, -3.0))
	var arrangement := [
		Vector3(-4.2, 0, -3.2), Vector3(4.2, 0, -3.2), Vector3(-5.0, 0, 1.6),
		Vector3(4.9, 0, 1.8), Vector3(0.0, 0, -5.2), Vector3(0.0, 0, 3.6),
	]
	var arranged := room.get_alive_enemies()
	for i in arranged.size():
		var e: Enemy = arranged[i]
		e.global_position = arrangement[i % arrangement.size()]
		e.velocity = Vector3.ZERO
	p.global_position = Vector3(0.0, 0.0, 2.5)
	p.debug_set_aim(Vector3(0.0, 0.0, -3.0))
	await frames(4)
	SkillManager.debug_reset_cooldowns()
	SkillManager.debug_fill_ultimate()
	HitstopManager.clear()
	p.debug_force_action("skill_12")
	await frames(3)
	await wait_until(func() -> bool: return p.action_elapsed >= 1.08 and p.action_skill != null and p.action_skill.slot == &"skill_12", 1.6)
	await shot("new_ultimate_aura")
	var got_impact: bool = await wait_until(func() -> bool:
		var v: Variant = PostProcessDirector._material.get_shader_parameter("impact")
		return v != null and float(v) > 0.5, 4.0)
	print("CAPTURE ultimate impact=", got_impact)
	if got_impact:
		await freeze_shot("new_ultimate_impact")
	else:
		await shot("new_ultimate_miss")
	await wait_until(func() -> bool: return p.fsm.state == GameConstants.PlayerState.IDLE, 4.5)
	HitstopManager.clear()
	await real_wait(0.45)

	# Pause overlay (mid-run, before clearing the room).
	main.pause_game()
	await frames(3)
	await shot("new_pause")
	main.resume_game()
	await frames(3)
	await real_wait(0.3)

	# Kill the room -> reward -> portal.
	for e in room.get_alive_enemies():
		if e.is_alive():
			var h := HitEvent.new()
			h.attacker = p
			h.target = e
			h.damage = 999999.0
			h.hit_level = GameConstants.HitLevel.LIGHT
			h.hit_position = e.global_position + Vector3(0, 1, 0)
			h.hitstop_duration = 0.0
			h.source_is_player = true
			h.chromatic = 0.0
			h.distortion = 0.0
			h.camera_shake = 0.0
			if e.apply_hit(h):
				CombatFeedbackManager.dispatch(h)
	var got_reward: bool = await wait_until(func() -> bool: return main.reward_panel.visible, 4.0)
	if got_reward:
		await wait(0.3)
		await shot("new_reward")
		main.reward_panel._pick(main.reward_panel._choices[0].id, false)
		await wait(0.35)
		p.global_position = room.PORTAL_POINT + Vector3(0, 0, 1.25)
		await wait(0.45)
		await shot("new_portal")

	# Boss framing for the new fish model.
	main._clear_combat_world_effects()
	main._free_current_room()
	main._load_room_now(3)
	await wait(0.25)
	p = main.get("player") as Player
	room = main.get("room") as Room
	var boss: Node = room.get_enemies_snapshot()[0]
	boss._attack_cd = 99999.0
	await wait_until(func() -> bool: return main.hud._banner.is_empty(), 4.0)
	await real_wait(0.5)
	await shot("new_boss")

	# Result layout over the arena backdrop.
	main._clear_combat_world_effects()
	for e in room.get_enemies_snapshot():
		e.visible = false
	main.hud.set_hud_visible(false)
	main.result_screen.show_result({
		"victory": true, "class_id": "sword", "grade": "S", "time": 284.6, "kills": 28,
		"hits_taken": 1, "perfect_dodges": 5, "total_damage": 4360.0, "room_index": 3,
		"essence_earned": 88, "buffs": {"armor_break": 1, "ember_echo": 1, "dodge_counter": 1, "abyss_drain": 1},
	})
	await real_wait(0.25)
	await shot("new_result")
	print("CAPTURE_DONE reward=", got_reward)
	get_tree().quit(0)


func _place_dummy_and_player(offset: float) -> void:
	var es := room.get_alive_enemies()
	if es.is_empty():
		return
	dummy = es[0]
	for e in es:
		if e.global_position.distance_to(p.global_position) < dummy.global_position.distance_to(p.global_position):
			dummy = e
	# Arrange the six targets as a loose group in front of the camera.
	for i in es.size():
		var e: Enemy = es[i]
		if e == dummy:
			continue
		var ang := float(i) * 1.35
		e.global_position = dummy.global_position + Vector3(cos(ang) * 3.2, 0.0, sin(ang) * 2.3 - 0.9)
	p.global_position = dummy.global_position + Vector3(0.0, 0.0, offset)
	p.velocity = Vector3.ZERO
	p.debug_set_aim(dummy.global_position)
	await frames(4)


func _face_dummy() -> void:
	if dummy != null and is_instance_valid(dummy):
		p.debug_set_aim(dummy.global_position)
	await frames(3)


func _reset_for_skill(offset: float) -> void:
	HitstopManager.clear()
	await _face_dummy()
	# Re-centre on the dummy (without moving the dummy) so directional skills line up.
	p.global_position = dummy.global_position + Vector3(0.0, 0.0, offset)
	p.velocity = Vector3.ZERO
	p.debug_set_aim(dummy.global_position)
	await frames(4)

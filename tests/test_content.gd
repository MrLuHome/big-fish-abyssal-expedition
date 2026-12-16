extends Node
## Every playable class: all twelve skills must start through the single cast
## entry, produce real damage on a training dummy, use cooldown/charge rules and
## return to neutral. Also covers the full-screen terminal hitting opposite
## corners and several Roguelite behaviour hooks.

var main: Node
var passed := 0
var failed := 0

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

var _cast_log: Array[StringName] = []
var _saw_resonance := false
var _saw_bounce_hit := false

func _on_cast(skill: SkillData) -> void:
	_cast_log.append(skill.slot)

func _on_fb_hit(hit: HitEvent) -> void:
	if hit.attack_type == &"buff_blade_wave":
		_saw_resonance = true
	if hit.attack_type == &"gun_bounce":
		_saw_bounce_hit = true

func _ready() -> void:
	if FileAccess.file_exists(SaveManager.SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveManager.SAVE_PATH))
	SaveManager.load_data()
	InputSetup.setup_all(SaveManager.data["settings"]["bindings"])
	main = load("res://scenes/main/main.tscn").instantiate()
	add_child(main)
	SkillManager.cast_requested.connect(_on_cast)
	CombatFeedbackManager.hit_resolved.connect(_on_fb_hit)
	await get_tree().create_timer(1.25).timeout
	await test_classes()
	await test_buffs()
	SkillManager.cast_requested.disconnect(_on_cast)
	CombatFeedbackManager.hit_resolved.disconnect(_on_fb_hit)
	print("CONTENT_RESULT passed=%d failed=%d" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)

func _pick_dummy(room: Room, p: Player, offset_z: float = 2.1):
	var es := room.get_alive_enemies()
	var dummy: Enemy = es[0]
	for e in es:
		if e.global_position.distance_to(p.global_position) < dummy.global_position.distance_to(p.global_position):
			dummy = e
	for e in es:
		e.set_physics_process(false)
		# Full-screen terminal skills hit the whole arena; keep every bystander
		# alive so testing them never clears the room mid-suite.
		e.max_hp = 99999.0
		e.hp = 99999.0
	p.global_position = dummy.global_position + Vector3(0.0, 0.0, offset_z)
	p.velocity = Vector3.ZERO
	p.debug_set_aim(dummy.global_position)
	await frames(3)
	return dummy

func test_classes() -> void:
	for cid in ["sword", "gun", "fist"]:
		print("CONTENT class ", cid)
		await main.start_run(cid)
		await game_wait(0.35)
		var p: Player = main.get("player")
		var room: Room = main.get("room")
		for e in room.get_enemies_snapshot():
			e.set_physics_process(false)
		check(p.rig._class_id == cid, cid + " rig class")
		check(main.menu_rig == null, cid + " menu preview removed during run")
		var dummy = await _pick_dummy(room, p, 2.05)
		var skills := SkillManager.CORE_SLOTS.duplicate()
		for slot in skills:
			var skill: SkillData = SkillManager.get_skill(slot)
			SkillManager.debug_reset_cooldowns()
			if slot == &"skill_12":
				SkillManager.debug_fill_ultimate()
			HitstopManager.clear()
			p.dodge_cd_remaining = 0.0
			p.global_position = dummy.global_position + Vector3(0.0, 0.0, 2.05)
			p.velocity = Vector3.ZERO
			p.debug_set_aim(dummy.global_position)
			await frames(3)
			_cast_log.clear()
			var hp0: float = dummy.hp
			p.debug_force_action(String(slot))
			await frames(3)
			eq(_cast_log.size(), 1, "%s %s single cast log" % [cid, slot])
			check(p.fsm.state == GameConstants.PlayerState.ACTION, "%s %s enters ACTION" % [cid, slot])
			eq(p.action_skill.id if p.action_skill != null else &"", skill.id, "%s %s correct skill executes" % [cid, slot])
			if slot == &"skill_12":
				check(SkillManager.ult_charge < 1.0, cid + " ultimate consumes charge")
				eq(skill.cooldown, 0.0, cid + " ultimate is charge-gated")
			else:
				check(SkillManager.get_cooldown_remaining(slot) > 0.0, "%s %s cooldown starts" % [cid, slot])
			var finished := await wait_until(func() -> bool: return p.fsm.state != GameConstants.PlayerState.ACTION, skill.total_time() + 3.0)
			check(finished, "%s %s returns to neutral" % [cid, slot])
			# Allow delayed portions to resolve: derive the wait from the last
			# scheduled hit so long terminal skills are not under-waited.
			var last_hit_time := skill.total_time()
			for h in skill.hits:
				last_hit_time = maxf(last_hit_time, float(h.get("time", 0.0)) + float(h.get("delay", 0.0)))
			var extra := clampf(last_hit_time - skill.total_time() + 0.5, 0.9, 2.4)
			await real_wait(extra)
			check(dummy.hp < hp0 - 1.0, "%s %s deals real damage (%.0f lost)" % [cid, slot, hp0 - dummy.hp])
			HitstopManager.clear()
			SkillManager.debug_reset_cooldowns()
			await real_wait(0.12)
		# Full-screen proof: the Y terminal must hit enemies at opposite corners
		# no matter where the fish faces.
		var arena_targets := room.get_alive_enemies()
		if arena_targets.size() >= 2:
			var corner_a: Enemy = arena_targets[0]
			var corner_b: Enemy = arena_targets[1]
			corner_a.global_position = Vector3(-10.5, 0.0, -6.5)
			corner_b.global_position = Vector3(10.5, 0.0, 6.5)
			p.global_position = Vector3.ZERO
			p.velocity = Vector3.ZERO
			p.debug_set_aim(Vector3(0.0, 0.0, -5.0))
			await frames(3)
			HitstopManager.clear()
			SkillManager.debug_reset_cooldowns()
			SkillManager.debug_fill_ultimate()
			var ha: float = corner_a.hp
			var hb: float = corner_b.hp
			p.debug_force_action("skill_12")
			await frames(3)
			await wait_until(func() -> bool: return p.fsm.state != GameConstants.PlayerState.ACTION, 4.0)
			await real_wait(2.0)
			HitstopManager.clear()
			check(corner_a.hp < ha - 10.0 and corner_b.hp < hb - 10.0,
				"%s full-screen terminal hits opposite corners regardless of facing" % cid)
		# cleanup before next class
		await main._return_to_menu()
		await wait_until(func() -> bool: return not main.transitioning, 4.0)


func test_buffs() -> void:
	print("CONTENT buff behaviours")
	await main.start_run("sword")
	await game_wait(0.35)
	var p: Player = main.get("player")
	var room: Room = main.get("room")
	var dummy = await _pick_dummy(room, p, 2.05)
	# --- 锋刃共鸣 ---
	GameManager.add_buff(&"blade_resonance", 1)
	SkillManager.debug_reset_cooldowns()
	await frames(4)
	for i in 3:
		if i == 2:
			_saw_resonance = false
		SkillManager.debug_reset_cooldowns()
		p.debug_set_aim(dummy.global_position)
		p.debug_force_action("skill_%d" % (i + 1))
		await frames(3)
		await wait_until(func() -> bool: return p.fsm.state == GameConstants.PlayerState.IDLE, 2.0)
		await frames(2)
		if i == 2:
			await wait_until(func() -> bool: return _saw_resonance, 1.0)
			check(_saw_resonance, "blade_resonance third basic hit launches sword wave (attributed buff hit)")
	HitstopManager.clear()
	SkillManager.debug_reset_cooldowns()
	# --- 破甲冲击 + 震荡余波 ---
	GameManager.add_buff(&"armor_break", 1)
	GameManager.add_buff(&"shock_after", 1)
	p.global_position = dummy.global_position + Vector3(0, 0, 2.05)
	p.velocity = Vector3.ZERO
	p.debug_set_aim(dummy.global_position)
	p.dodge_cd_remaining = 0.0
	await frames(4)
	p.debug_force_action("skill_4")
	var saw_shock := await wait_until(func() -> bool:
		for a in AttackResolver._delayed_areas:
			if str(a.get("hit", {}).get("fx", "")) == "shock_after":
				return true
		return false, 2.2)
	check(saw_shock, "shock_after schedules delayed secondary shockwave on heavy hit")
	check(dummy.get_damage_taken_mult() > 1.0, "armor_break heavy hit applies vulnerability")
	check(dummy._vuln_remaining > 0.0, "vulnerability has a timed duration")
	await wait_until(func() -> bool: return p.fsm.state == GameConstants.PlayerState.IDLE, 2.5)
	HitstopManager.clear()
	SkillManager.debug_reset_cooldowns()
	# --- 深渊汲取 + 冷却回流 on kill ---
	GameManager.add_buff(&"abyss_drain", 1)
	GameManager.add_buff(&"cooldown_backflow", 1)
	GameManager.hp = 40
	SkillManager.cooldowns[&"skill_1"] = 4.0
	SkillManager.cooldowns[&"skill_2"] = 4.0
	await frames(2)
	var cd_before: float = SkillManager.cooldowns[&"skill_1"]
	var victim: Enemy = null
	for e in room.get_alive_enemies():
		if e != dummy and e.is_alive():
			victim = e
			break
	check(victim != null, "a regular enemy exists for life/cooldown hook test")
	if victim != null:
		var h := HitEvent.new()
		h.attacker = p
		h.target = victim
		h.damage = 100000.0
		h.hit_level = GameConstants.HitLevel.HEAVY
		h.hit_position = victim.global_position
		h.source_is_player = true
		var applied: bool = victim.apply_hit(h)
		if applied:
			CombatFeedbackManager.dispatch(h)
		await real_wait(1.0)
		check(GameManager.hp >= 45, "abyss_drain heals on kill (hp=%d)" % GameManager.hp)
		var cd1_after: float = SkillManager.cooldowns[&"skill_1"]
		var cd2_after: float = SkillManager.cooldowns[&"skill_2"]
		check(minf(cd1_after, cd2_after) < maxf(cd1_after, cd2_after) - 0.8 or cd1_after < 1.4, "cooldown_backflow shortens one active cooldown by ~2s")
	await main._return_to_menu()
	await wait_until(func() -> bool: return not main.transitioning, 4.0)

	# --- 余烬回响 + 连锁弹射 (gun) ---
	print("CONTENT gun buff behaviours")
	await main.start_run("gun")
	await game_wait(0.35)
	p = main.get("player")
	room = main.get("room")
	dummy = await _pick_dummy(room, p, 2.7)
	GameManager.add_buff(&"ember_echo", 1)
	GameManager.add_buff(&"chain_bounce", 1)
	await frames(4)
	SkillManager.debug_reset_cooldowns()
	p.debug_set_aim(dummy.global_position)
	p.debug_force_action("skill_6")
	var saw_zone := await wait_until(func() -> bool: return int(AttackResolver.debug_state()["burn_zones"]) > 0, 3.0)
	check(saw_zone, "ember_echo leaves a burning zone after explosion skill")
	await wait_until(func() -> bool: return p.fsm.state == GameConstants.PlayerState.IDLE, 2.0)
	HitstopManager.clear()
	# bounce: use another enemy near the dummy
	var other: Enemy = null
	for e in room.get_alive_enemies():
		if e != dummy and e.is_alive():
			other = e
			break
	check(other != null, "second enemy exists for chain bounce test")
	if other != null:
		other.set_physics_process(false)
		other.max_hp = 99999.0
		other.hp = 99999.0
		other.global_position = dummy.global_position + Vector3(0.0, 0.0, -1.2)
		SkillManager.debug_reset_cooldowns()
		p.global_position = dummy.global_position + Vector3(0, 0, 2.6)
		p.debug_set_aim(dummy.global_position)
		_saw_bounce_hit = false
		await frames(5)
		var hp_before: float = other.hp
		p.debug_force_action("skill_7")  # rocket: direct hit then bounce
		await wait_until(func() -> bool: return p.fsm.state == GameConstants.PlayerState.IDLE, 2.0)
		await real_wait(1.2)
		await wait_until(func() -> bool: return _saw_bounce_hit, 1.0)
		var bounced: bool = _saw_bounce_hit
		check(bounced, "chain_bounce triggers attributed follow-up hits after gun skill")
	HitstopManager.clear()

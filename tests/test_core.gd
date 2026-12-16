extends Node
## Headless unit/regression tests for data, event fan-out, pools, camera,
## skill gating, cooldowns, save/binding helpers. Run with --headless.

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

func approx(a: float, b: float, tol: float, label: String) -> void:
	if absf(a - b) <= tol:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", label, " | got=", a, " expected=", b, " ±", tol)

func real_wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout

func frame_wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func t_data() -> void:
	var all := SkillLibrary.get_all()
	eq(all.size(), 36, "36 skills defined (3 classes × 12)")
	eq(SkillManager.SKILL_SLOTS.size(), 12, "twelve skill slots")
	for cid in ["sword", "gun", "fist"]:
		SkillManager.setup_for_class(cid)
		eq(SkillManager.skills.size(), 12, cid + " has 12 skill resources")
		eq(SkillManager.CORE_SLOTS.size(), 12, "12 HUD skill slots")
		var seen_ids := {}
		var expected_tiers := ["初阶", "初阶", "初阶", "进阶", "进阶", "进阶", "高阶", "高阶", "高阶", "禁式", "禁式", "终式"]
		for slot in SkillManager.ALL_SLOTS:
			var s: SkillData = SkillManager.get_skill(slot)
			check(s != null, "%s %s exists" % [cid, slot])
			if s == null:
				continue
			eq(s.skill_number(), SkillManager.SKILL_SLOTS.find(slot) + 1, "%s %s slot index" % [cid, slot])
			eq(s.tier_name(), expected_tiers[SkillManager.SKILL_SLOTS.find(slot)], "%s %s tier name" % [cid, slot])
			var slot_no := int(str(slot).trim_prefix("skill_"))
			eq(s.grants_invincibility, slot_no >= 6, "%s %s invincibility flag follows H-or-later rule" % [cid, slot])
			eq(s.tags.has(&"invincible"), slot_no >= 6, "%s %s invincible tag follows H-or-later rule" % [cid, slot])
			eq(s.description.begins_with("【无敌】"), slot_no >= 6, "%s %s invincibility is announced in text" % [cid, slot])
			check(not seen_ids.has(s.id), "%s %s unique id" % [cid, s.id])
			seen_ids[s.id] = true
			check(s.total_time() > 0.05, "%s %s has positive duration" % [cid, slot])
			check(ResourceLoader.exists(s.icon_path), "%s %s icon" % [cid, slot])
			check(not s.hits.is_empty(), "%s %s has hit windows" % [cid, slot])
			check(not s.description.is_empty(), "%s %s has description" % [cid, slot])
			if slot == &"skill_12":
				check(s.is_ultimate, cid + " terminal skill is ultimate")
				eq(s.cooldown, 0.0, cid + " ultimate uses charge not cooldown")
				# The terminal skill must cover the whole arena, not just the facing cone.
				var fullscreen := false
				for h in s.hits:
					if str(h.get("shape", "")) == "circle" and float(h.get("range", 0.0)) >= 25.0:
						fullscreen = true
				check(fullscreen, cid + " ultimate has a full-screen hit window")
			else:
				check(not s.is_ultimate, "%s %s not marked ultimate" % [cid, slot])
				check(s.cooldown > 0.0, "%s %s has a cooldown" % [cid, slot])
			if int(str(slot).trim_prefix("skill_")) <= 3:
				check(s.tags.has(&"basic"), "%s %s tagged basic" % [cid, slot])
			if s.cast_vfx != &"":
				pass
			for h in s.hits:
				var lvl: int = int(h["level"])
				check(lvl >= 0 and lvl < GameConstants.HitLevel.size(), "%s %s valid hit level" % [cid, slot])
				check(float(h["damage"]) > 0.0, "%s %s damage > 0" % [cid, slot])
				check(float(h["time"]) >= 0.0, "%s %s hit time >= 0" % [cid, slot])
				if not str(h.get("shape", "")).begins_with("delay_"):
					check(float(h["time"]) <= s.total_time() + 0.05, "%s %s hit within action time" % [cid, slot])
	for b in BuffLibrary.all():
		check(b.display_name != "" and b.description != "", "buff %s text" % b.id)
		check(ResourceLoader.exists(b.icon_path), "buff %s icon" % b.id)
		check(b.max_stacks >= 1, "buff %s max stacks" % b.id)
	eq(BuffLibrary.CORE_BEHAVIOURAL.size(), 8, "eight behavioural record boons")
	for cid in ["blade_resonance", "armor_break", "ember_echo", "dodge_counter", "chain_bounce", "shock_after", "abyss_drain", "cooldown_backflow"]:
		check(BuffLibrary.get_by_id(StringName(cid)) != null, "buff " + cid)
	check(GameConstants.ROOMS.size() == 4, "four rooms")
	check(bool(GameConstants.ROOMS[3]["boss"]), "last room is boss")
	eq(GameConstants.QUALITY_INFO.size(), 3, "three quality presets")
	for cid in ["sword", "gun", "fist"]:
		eq(GameConstants.CLASS_INFO[cid]["moves"].size(), 12, cid + " menu lists 12 moves")
		eq(GameConstants.CLASS_INFO[cid]["keys"].size(), 12, cid + " menu lists 12 keys")
	# every hit-triggered sfx payload exists as a wav
	for s in all:
		for sfx_name in [str(s.sfx_cast), str(s.sfx_impact), str(s.sfx_tail)]:
			if sfx_name != "":
				check(ResourceLoader.exists("res://audio/sfx/%s.wav" % sfx_name), "%s sfx %s exists" % [s.id, sfx_name])
		for h in s.hits:
			var sfx_name := str(h.get("sfx", ""))
			if sfx_name != "":
				check(ResourceLoader.exists("res://audio/sfx/%s.wav" % sfx_name), "%s hit sfx %s exists" % [s.id, sfx_name])


func t_hitstop() -> void:
	HitstopManager.clear()
	await real_wait(0.05)
	approx(Engine.time_scale, 1.0, 0.02, "time restored baseline")
	HitstopManager.request(0.10, 1, 0.05)
	approx(Engine.time_scale, 0.05, 0.02, "hitstop slows")
	HitstopManager.request(0.10, 3, 0.02)
	approx(Engine.time_scale, 0.02, 0.01, "higher priority/stronger overrides")
	HitstopManager.request(0.10, 1, 0.05)
	approx(Engine.time_scale, 0.02, 0.01, "weaker follow-up cannot weaken freeze")
	await real_wait(0.22)
	approx(Engine.time_scale, 1.0, 0.02, "hitstop restored after merging")
	check(not HitstopManager.is_active(), "manager cleared activity")
	HitstopManager.request_slowmo(0.3, 0.08, 2)
	HitstopManager.request(0.06, 1, 0.05)
	approx(Engine.time_scale, 0.015, 0.01, "slow-mo * hitstop multiply")
	await real_wait(0.25)
	approx(Engine.time_scale, 1.0, 0.02, "slow-mo restored")
	HitstopManager.request(0.4, 2, 0.01)
	HitstopManager.clear()
	approx(Engine.time_scale, 1.0, 0.02, "clear restores baseline")
	check(not HitstopManager.is_active(), "clear deactivates")
	# no accumulated drift after many merges
	for i in 30:
		HitstopManager.request(0.03, 1 + i % 4, 0.03)
		await frame_wait(1)
	HitstopManager.clear()
	approx(Engine.time_scale, 1.0, 0.01, "many merges do not corrupt baseline")


func t_postprocess() -> void:
	PostProcessDirector.clear_feedback()
	await frame_wait(2)
	var saved_chrom: bool = SaveManager.get_setting("chromatic_enabled")
	var saved_mode: String = str(SaveManager.get_setting("impact_frames_mode"))
	SaveManager.set_setting("impact_frames_mode", "all")
	SaveManager.set_setting("chromatic_enabled", true)
	PostProcessDirector.request_impact(4, 3, true)
	PostProcessDirector.request_chromatic(1.0, 0.12, 2)
	PostProcessDirector.request_radial_blur(0.5, 0.2, 2)
	PostProcessDirector.request_heat(0.4, 0.2, 2)
	PostProcessDirector.request_ultimate_visual("sword", Color(0.47, 0.86, 1.0), 0.22)
	await frame_wait(2)
	var st: Dictionary = PostProcessDirector.debug_state()
	check(int(st["impact_frames_left"]) <= 3, "impact frames decrement per rendered frame")
	check(bool(st["visible"]), "director visible when active")
	check(float(st["ult_strength"]) > 0.9, "full-screen ultimate overlay active")
	await real_wait(0.4)
	st = PostProcessDirector.debug_state()
	approx(float(st["chromatic_remaining"]), 0.0, 0.001, "chromatic expires")
	approx(float(st["heat_remaining"]), 0.0, 0.001, "heat expires")
	approx(float(st["blur_remaining"]), 0.0, 0.001, "blur expires")
	eq(int(st["impact_frames_left"]), 0, "impact frames expire")
	check(not bool(st["visible"]), "director hides when idle")
	# Accessibility switches respected
	SaveManager.set_setting("impact_frames_mode", "off")
	PostProcessDirector.request_impact(4, 3, true)
	await frame_wait(2)
	eq(int(PostProcessDirector.debug_state()["impact_frames_left"]), 0, "impact frames disabled by setting")
	SaveManager.set_setting("impact_frames_mode", "ultimate")
	PostProcessDirector.request_impact(4, 3, false)
	await frame_wait(2)
	eq(int(PostProcessDirector.debug_state()["impact_frames_left"]), 0, "ultimate-only rejects non-ultimate")
	SaveManager.set_setting("chromatic_enabled", false)
	PostProcessDirector.request_chromatic(1.0, 0.2, 3)
	await frame_wait(2)
	approx(float(PostProcessDirector.debug_state()["chromatic_remaining"]), 0.0, 0.001, "chromatic switch")
	PostProcessDirector.request_heat(0.5, 0.5, 3)
	PostProcessDirector.clear_feedback()
	var cleared: Dictionary = PostProcessDirector.debug_state()
	approx(float(cleared["heat_remaining"]), 0.0, 0.001, "clear removes heat")
	eq(int(cleared["impact_frames_left"]), 0, "clear removes impact frames")
	SaveManager.set_setting("chromatic_enabled", saved_chrom)
	SaveManager.set_setting("impact_frames_mode", saved_mode)


func t_pools() -> void:
	DecalManager.clear_all()
	var saved_quality: String = str(SaveManager.get_setting("quality"))
	SaveManager.set_setting("quality", "high")
	eq(DecalManager.pool_limit(), 48, "high quality decal budget")
	for i in 70:
		DecalManager.spawn("crack_blue", Vector3(randf_range(-8, 8), 0, randf_range(-5, 5)), 0.0, 2.6, Color(0.5, 0.85, 1.0), 1, 11.0)
	check(DecalManager.active_count() <= 48, "decal ring pool capped at budget")
	SaveManager.set_setting("quality", "medium")
	eq(DecalManager.pool_limit(), 24, "medium quality decal budget")
	check(DecalManager.active_count() <= 24, "shrinking quality trims active decals")
	SaveManager.set_setting("quality", "ultra")
	eq(DecalManager.pool_limit(), 80, "ultra decal budget")
	DecalManager.clear_all()
	eq(DecalManager.active_count(), 0, "clear_all empties decals")
	VFXPoolManager.clear_all()
	for i in 40:
		VFXPoolManager.flash_light(Vector3(0, 1, 0), Color(0.5, 0.85, 1.0), 2.0, 4.0, 0.25, i % 3)
	check(VFXPoolManager.active_counts()["lights"] <= 16, "dynamic light pool capped")
	await real_wait(0.6)
	# Pool lifecycle must complete; timing can be paused by lingering hitstop
	HitstopManager.clear()
	approx(float(VFXPoolManager.active_counts()["lights"]), 0.0, 0.0, "lights returned after lifetime")
	VFXPoolManager.clear_all()
	eq(VFXPoolManager.active_counts()["ribbons"], 0, "ribbons cleared")
	SaveManager.set_setting("quality", saved_quality)
	# Warm up paths should not throw and should settle back to zero.
	VFXPoolManager.warm_up_shaders()
	PostProcessDirector.clear_feedback()
	await real_wait(1.0)
	HitstopManager.clear()
	check(VFXPoolManager.active_counts()["lights"] <= 16, "warmup pooled lights respect budget")
	VFXPoolManager.clear_all()


func t_camera() -> void:
	HitstopManager.clear()
	var holder := Node3D.new()
	add_child(holder)
	var rig := CameraRig.new()
	holder.add_child(rig)
	var target := Node3D.new()
	target.position = Vector3(2, 0, -2)
	holder.add_child(target)
	rig.set_target(target)
	await frame_wait(2)
	var base: Dictionary = rig.debug_state()
	var base_pos: Vector3 = rig.camera.global_position
	rig.apply_hit_impact(_fake_hit(GameConstants.HitLevel.HEAVY))
	await frame_wait(2)
	check(float(rig.debug_state()["shake_energy"]) > 0.0, "heavy hit shakes")
	check(float(rig.debug_state()["fov_offset"]) > 0.0, "heavy hit nudges fov")
	HitstopManager.clear()
	await real_wait(1.3)
	check(float(rig.debug_state()["shake_energy"]) < 0.002, "shake decays to zero")
	approx(float(rig.debug_state()["fov_offset"]), 0.0, 0.02, "fov returns to dynamic baseline")
	approx(rig.camera.fov, rig.base_fov, 0.05, "camera baseline fov restored")
	rig.clear_feedback()
	approx(rig.camera.global_position.distance_to(base_pos), 0.0, 0.05, "no camera drift after impact")
	SaveManager.set_setting("screen_shake", 0.0)
	rig.add_shake(1.0)
	await frame_wait(2)
	approx(float(rig.debug_state()["shake_energy"]), 0.0, 0.0001, "shake setting can disable all shake")
	SaveManager.set_setting("screen_shake", 1.0)
	holder.queue_free()


func _fake_hit(level: int) -> HitEvent:
	var h := HitEvent.new()
	h.hit_level = level
	h.source_is_player = true
	return h


func t_skill_gating() -> void:
	HitstopManager.clear()
	var fake := FakePlayer.new()
	add_child(fake)
	GameManager.run_state = GameConstants.RunState.RUNNING
	GameManager.input_blocked = false
	GameManager.cleanup_run()
	GameManager.run_state = GameConstants.RunState.RUNNING
	SkillManager.setup_for_class("sword")
	SkillManager.register_player(fake)
	var count := [0]
	var on_cast := func(_s: SkillData) -> void: count[0] += 1
	SkillManager.cast_requested.connect(on_cast)
	var ok := SkillManager.try_cast(&"skill_1")
	check(ok, "A/skill_1 casts when ready")
	eq(count[0], 1, "single cast_requested per successful input")
	check(SkillManager.get_cooldown_remaining(&"skill_1") > 0.0, "cooldown consumed on cast")
	var ok2 := SkillManager.try_cast(&"skill_1")
	check(not ok2, "cooldown blocks second cast")
	eq(count[0], 1, "denied cast emits no cast_requested")
	SkillManager.debug_reset_cooldowns()
	fake.allow = false
	check(not SkillManager.try_cast(&"skill_1"), "invalid player state blocks cast")
	approx(SkillManager.get_cooldown_remaining(&"skill_1"), 0.0, 0.001, "failed state check does not consume cooldown")
	fake.allow = true
	check(not SkillManager.try_cast(&"skill_12"), "ultimate requires full charge")
	approx(SkillManager.ult_charge, 35.0, 0.01, "starting charge untouched")
	SkillManager.debug_fill_ultimate()
	check(SkillManager.try_cast(&"skill_12"), "ultimate casts at full charge")
	approx(SkillManager.ult_charge, 0.0, 0.01, "ultimate consumes charge")
	eq(count[0], 2, "two successful casts total")
	SkillManager.debug_reset_cooldowns()
	var before := SkillManager.get_cooldown_remaining(&"skill_2") if SkillManager.try_cast(&"skill_2") else 0.0
	check(before > 0.0, "skill 2 cast")
	await real_wait(0.20)
	var after := SkillManager.get_cooldown_remaining(&"skill_2")
	check(after < before - 0.08, "cooldown ticks during RUNNING")
	GameManager.input_blocked = true
	var frozen := SkillManager.get_cooldown_remaining(&"skill_2")
	await real_wait(0.18)
	approx(SkillManager.get_cooldown_remaining(&"skill_2"), frozen, 0.01, "cooldown frozen while input blocked/reward")
	GameManager.input_blocked = false
	await real_wait(0.12)
	check(SkillManager.get_cooldown_remaining(&"skill_2") < frozen, "cooldown resumes")
	SkillManager.cast_requested.disconnect(on_cast)
	SkillManager.unregister_player(fake)
	SkillManager.clear_session()
	GameManager.run_state = GameConstants.RunState.MENU
	GameManager.input_blocked = false
	fake.queue_free()


class FakePlayer extends Node3D:
	var allow := true
	func validate_cast(_skill: SkillData) -> bool:
		return allow
	func is_dead() -> bool:
		return false


func t_bindings() -> void:
	SaveManager.reset_bindings()
	eq(InputSetup.binding_from_event(_key_event(KEY_F)).get("code", -1), KEY_F, "binding capture from key event")
	eq(str(InputSetup.binding_from_event(_mouse_event(MOUSE_BUTTON_RIGHT)).get("kind", "")), "mouse", "binding capture from mouse event")
	# Default scheme: arrow keys move/turn; A S D F G H Q W E R T Y are the 12 skills.
	var expected_skill_codes := [KEY_A, KEY_S, KEY_D, KEY_F, KEY_G, KEY_H, KEY_Q, KEY_W, KEY_E, KEY_R, KEY_T, KEY_Y]
	for i in 12:
		eq(int(SaveManager.get_binding(InputSetup.SKILL_ACTIONS[i]).get("code", 0)), expected_skill_codes[i],
			"default key for skill_%d" % (i + 1))
	eq(int(SaveManager.get_binding("move_up").get("code", 0)), KEY_UP, "default move_up is arrow Up")
	eq(int(SaveManager.get_binding("move_down").get("code", 0)), KEY_DOWN, "default move_down is arrow Down")
	eq(int(SaveManager.get_binding("move_left").get("code", 0)), KEY_LEFT, "default move_left is arrow Left")
	eq(int(SaveManager.get_binding("move_right").get("code", 0)), KEY_RIGHT, "default move_right is arrow Right")
	eq(int(SaveManager.get_binding("dodge").get("code", 0)), KEY_SPACE, "default dodge remains Space")
	eq(int(SaveManager.get_binding("interact").get("code", 0)), KEY_ENTER, "default interact is Enter (F is a skill key)")
	eq(int(SaveManager.get_binding("pause").get("code", 0)), KEY_ESCAPE, "default pause is Escape")
	eq(InputSetup.action_binding_text("move_up"), "↑", "arrow key label is compact arrow")
	# No default action depends on a mouse button.
	for action in InputSetup.ACTIONS:
		eq(str(SaveManager.get_binding(action).get("kind", "")), "key", "%s defaults to keyboard" % action)
	check(InputSetup.SKILL_ACTIONS.size() == 12, "twelve skill actions in InputSetup")
	# Rebind skill_1 to F: the prior owner of F (skill_4) receives the old A key.
	SaveManager.set_binding("skill_1", {"kind": "key", "code": KEY_F})
	var sf: Dictionary = SaveManager.get_binding("skill_1")
	var s4: Dictionary = SaveManager.get_binding("skill_4")
	eq(int(sf.get("code", 0)), KEY_F, "skill rebounded to F")
	eq(int(s4.get("code", 0)), KEY_A, "conflicting action swapped to old key")
	eq(InputSetup.action_binding_text("skill_1"), "F", "binding label updates immediately")
	SaveManager.reset_bindings()
	eq(int(SaveManager.get_binding("skill_1").get("code", 0)), KEY_A, "reset restores default skill bindings")
	eq(int(SaveManager.get_binding("move_up").get("code", 0)), KEY_UP, "reset restores arrow movement")
	eq(int(SaveManager.get_binding("interact").get("code", 0)), KEY_ENTER, "reset restores Enter interact")
	eq(InputSetup.ACTION_LABELS.size(), InputSetup.ACTIONS.size(), "every action has a label")
	eq(InputSetup.ACTIONS.size(), 19, "19 remappable actions")


func _key_event(code: int) -> InputEventKey:
	var e := InputEventKey.new()
	e.pressed = true
	e.physical_keycode = code as Key
	return e


func _mouse_event(btn: int) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.pressed = true
	e.button_index = btn
	return e


func t_save() -> void:
	var path_ok := FileAccess.file_exists(SaveManager.SAVE_PATH)
	check(path_ok, "save file written atomically")
	var before: int = SaveManager.meta_value("essence", 0)
	SaveManager.data["meta"]["essence"] = 777
	SaveManager.data["meta"]["runs"] = 5
	SaveManager.data["meta"]["wins"] = 2
	SaveManager.data["meta"]["best_time"] = 412.5
	SaveManager.data["meta"]["best_grade"] = "A"
	check(SaveManager.save_data(), "manual save succeeds")
	SaveManager.data = {}
	SaveManager.load_data()
	eq(int(SaveManager.meta_value("essence", 0)), 777, "essence persisted")
	eq(int(SaveManager.meta_value("runs", 0)), 5, "runs persisted")
	eq(str(SaveManager.meta_value("best_grade", "")), "A", "best grade persisted")
	var upgraded := SaveManager.buy_upgrade("vitality")
	check(upgraded, "buy upgrade with essence")
	eq(int(SaveManager.meta_value("vitality", 0)), 1, "upgrade rank increments")
	check(int(SaveManager.meta_value("essence", 0)) < 777, "essence spent")
	var legacy := {"version": 1, "master_volume": 0.6, "meta": {"essence": 12}}
	var mig := SaveManager._migrate(legacy)
	eq(int(mig.get("version", 0)), SaveManager.SAVE_VERSION, "legacy save migrated to current version")
	eq(float(mig["settings"].get("master_volume", -1)), 0.6, "legacy volume preserved in migration")
	# v2 (old mouse/WASD scheme) resets only action bindings, keeping progress.
	var v2 := {"version": 2, "settings": {"quality": "ultra", "bindings": {"skill_1": {"kind": "key", "code": KEY_Q}}}, "meta": {"essence": 321, "runs": 4}}
	var mig2 := SaveManager._migrate(v2)
	eq(int(mig2.get("version", 0)), SaveManager.SAVE_VERSION, "v2 save migrated to current version")
	eq(int(mig2["meta"].get("essence", 0)), 321, "v2 meta progress preserved")
	eq(str(mig2["settings"].get("quality", "")), "ultra", "v2 settings preserved")
	eq(int(mig2["settings"]["bindings"]["skill_1"].get("code", 0)), KEY_A, "v2 old bindings reset to new 12-skill defaults")
	eq(mig2["settings"]["bindings"].size(), InputSetup.ACTIONS.size(), "migrated bindings contain all 19 actions")
	# cleanup: restore a clean default save for following tests
	SaveManager.data = SaveManager._default_data()
	SaveManager.save_data()


func _ready() -> void:
	await get_tree().process_frame
	print("=== CORE TESTS ===")
	t_data()
	await t_hitstop()
	await t_postprocess()
	await t_pools()
	await t_camera()
	await t_skill_gating()
	t_bindings()
	t_save()
	HitstopManager.clear()
	PostProcessDirector.clear_feedback()
	SkillManager.clear_session()
	GameManager.run_state = GameConstants.RunState.MENU
	GameManager.input_blocked = false
	print("CORE_RESULT passed=%d failed=%d" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)

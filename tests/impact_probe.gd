extends Node
func _ready() -> void:
	if FileAccess.file_exists(SaveManager.SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveManager.SAVE_PATH))
	SaveManager.load_data()
	var main = load("res://scenes/main/main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.25).timeout
	await main.start_run("sword")
	await get_tree().create_timer(0.3, false).timeout
	var p = main.get("player")
	var room = main.get("room")
	for e in room.get_enemies_snapshot():
		e.set_physics_process(false)
	var dummy = room.get_alive_enemies()[0]
	dummy.max_hp = 99999.0; dummy.hp = 99999.0
	p.global_position = dummy.global_position + Vector3(0, 0, 2.0)
	p.debug_set_aim(dummy.global_position)
	while not main.hud._banner.is_empty():
		await get_tree().process_frame
	await get_tree().create_timer(0.2, false).timeout
	SkillManager.debug_reset_cooldowns()
	SkillManager.debug_fill_ultimate()
	p.debug_force_action("skill_12")
	var seen := false
	for i in 600:
		await get_tree().process_frame
		var v = PostProcessDirector._material.get_shader_parameter("impact")
		if v != null and float(v) > 0.5:
			seen = true
			print("IMPACT_UNIFORM_ON at frame ", i)
			break
	if seen:
		get_tree().paused = true
		PostProcessDirector.process_mode = Node.PROCESS_MODE_DISABLED
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://tests/screens/impact_frame_true.png"))
		PostProcessDirector.process_mode = Node.PROCESS_MODE_ALWAYS
		get_tree().paused = false
	print("IMPACT_PROBE_DONE seen=", seen)
	get_tree().quit(0)

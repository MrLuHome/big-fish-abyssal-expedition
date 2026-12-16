extends Node
var main: Node
var out_dir: String

func real_wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("UISHOT2 ", name)

func _ready() -> void:
	out_dir = ProjectSettings.globalize_path("res://tests/screens")
	if FileAccess.file_exists(SaveManager.SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveManager.SAVE_PATH))
	SaveManager.load_data()
	main = load("res://scenes/main/main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.25).timeout
	# synthetic result report layout check (same widget the real flow uses)
	main.result_screen.show_result({
		"victory": true, "class_id": "sword", "grade": "S", "time": 284.6, "kills": 28,
		"hits_taken": 1, "perfect_dodges": 5, "total_damage": 4360.0, "room_index": 3,
		"essence_earned": 88, "buffs": {"armor_break": 1, "ember_echo": 1, "dodge_counter": 1, "abyss_drain": 1},
	})
	await real_wait(0.2)
	await shot("ui_10_result_victory")
	main.result_screen.visible = false
	await main.start_run("sword")
	await real_wait(0.3)
	var p = main.get("player")
	var room = main.get("room")
	for e in room.get_enemies_snapshot():
		e.set_physics_process(false)
	# jump straight to the boss room to inspect the boss HUD under load
	main._clear_combat_world_effects()
	main._free_current_room()
	main._load_room_now(3)
	await real_wait(0.2)
	room = main.get("room")
	var boss = room.get_enemies_snapshot()[0]
	boss._attack_cd = 9999.0
	await real_wait(1.9)
	await shot("ui_11_boss_phase1")
	boss._sequences.clear()
	boss._pending_volley.clear()
	main.pause_game()
	await get_tree().process_frame
	await get_tree().process_frame
	await shot("ui_08_pause")
	main._open_settings_from_pause()
	await get_tree().process_frame
	await get_tree().process_frame
	await real_wait(0.1)
	await shot("ui_09_settings_from_pause")
	main.settings_panel._close_panel()
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	main.resume_game()
	await real_wait(0.2)
	print("UISHOT2 DONE")
	get_tree().quit(0)

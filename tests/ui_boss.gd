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
	var room = main.get("room")
	for e in room.get_enemies_snapshot():
		e.set_physics_process(false)
	main._clear_combat_world_effects()
	main._free_current_room()
	main._load_room_now(3)
	await get_tree().create_timer(0.2, false).timeout
	room = main.get("room")
	var boss = room.get_enemies_snapshot()[0]
	boss._attack_cd = 9999.0
	await get_tree().create_timer(2.15, false).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://tests/screens/ui_12_boss_framed.png"))
	print("BOSS_TOUR_DONE")
	get_tree().quit(0)

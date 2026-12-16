extends Node
## Headless smoke: boot → menu → start sword run → cast actions → inspect.

var main: Node
var ok := true

func _ready() -> void:
	var save_path := SaveManager.SAVE_PATH
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	SaveManager.load_data()
	InputSetup.setup_all(SaveManager.data["settings"]["bindings"])
	main = load("res://scenes/main/main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.6).timeout
	print("SMOKE boot flow=", main.get("current_flow"), " booted=", main.get("_booted"))
	await main.start_run("sword")
	await get_tree().create_timer(0.9, false).timeout
	print("SMOKE started flow=", main.get("current_flow"), " player=", main.get("player") != null, " room=", main.get("room") != null)
	if main.get("player") == null:
		print("SMOKE FAIL no player")
		get_tree().quit(2)
		return
	var p = main.get("player")
	var room = main.get("room")
	print("SMOKE enemies=", room.get_alive_enemies().size(), " player_state=", p.debug_snapshot())
	var es = room.get_alive_enemies()
	if es.is_empty():
		print("SMOKE FAIL no enemies")
		get_tree().quit(2)
		return
	var e = es[0]
	p.debug_set_aim(e.global_position)
	await get_tree().create_timer(0.5, false).timeout
	print("SMOKE before attack enemy hp=", e.hp)
	p.debug_force_action("skill_1")
	await get_tree().create_timer(0.12, false).timeout
	print("SMOKE mid action player=", p.debug_snapshot())
	await get_tree().create_timer(0.6, false).timeout
	print("SMOKE after attack enemy hp=", e.hp, " alive=", e.is_alive(), " resolver=", AttackResolver.debug_state(), " feedback=", CombatFeedbackManager.debug_counts())
	print("SMOKE DONE")
	get_tree().quit(0)

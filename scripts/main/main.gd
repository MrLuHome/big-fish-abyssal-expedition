extends Node
## Root orchestrator for the shell + run flow:
##   boot/menu backdrop → start run → rooms → reward → portal → boss → result.
## Combat rules live in systems/AttackResolver; this file only arranges flows,
## screen state (pause/reward/result) and cleanup guarantees.

@onready var world_root: Node3D = $WorldRoot

var ui_layer: CanvasLayer
var menu: MainMenu
var hud: Hud
var reward_panel: RewardPanel
var pause_menu: PauseMenu
var result_screen: ResultScreen
var stash_panel: StashPanel
var settings_panel: SettingsPanel

var room: Room
var player: Player
var menu_room: Room
var menu_anchor: Node3D
var menu_hero_holder: Node3D
var menu_rig: FishRig
var menu_camera: CameraRig

var transitioning := false
var settings_origin := "menu"
var current_flow := "boot"   # boot / menu / run / result
var last_result: Dictionary = {}
var _pause_guard := false
var _abandon_started := false
var _booted := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_ensure_world_root()
	SceneRouter.set_alpha(1.0)
	_build_ui()
	_connect_signals()
	_apply_fullscreen(false)
	_enter_menu_now()
	await get_tree().process_frame
	await get_tree().process_frame
	# Compile every core Forward+ VFX pipeline behind the boot cover.
	VFXPoolManager.warm_up_shaders()
	await get_tree().create_timer(0.18).timeout
	await SceneRouter.reveal(0.55)
	_booted = true


func _ensure_world_root() -> void:
	if world_root != null:
		return
	world_root = Node3D.new()
	world_root.name = "WorldRoot"
	add_child(world_root)


func _build_ui() -> void:
	ui_layer = CanvasLayer.new()
	ui_layer.name = "UILayer"
	ui_layer.layer = 20
	add_child(ui_layer)
	menu = MainMenu.new()
	menu.name = "MainMenu"
	ui_layer.add_child(menu)
	hud = Hud.new()
	hud.name = "HUD"
	ui_layer.add_child(hud)
	hud.set_hud_visible(false)
	reward_panel = RewardPanel.new()
	reward_panel.name = "RewardPanel"
	ui_layer.add_child(reward_panel)
	pause_menu = PauseMenu.new()
	pause_menu.name = "PauseMenu"
	ui_layer.add_child(pause_menu)
	result_screen = ResultScreen.new()
	result_screen.name = "ResultScreen"
	ui_layer.add_child(result_screen)
	stash_panel = StashPanel.new()
	stash_panel.name = "StashPanel"
	ui_layer.add_child(stash_panel)
	settings_panel = SettingsPanel.new()
	settings_panel.name = "SettingsPanel"
	ui_layer.add_child(settings_panel)


func _connect_signals() -> void:
	menu.start_requested.connect(start_run)
	menu.settings_requested.connect(_open_settings_from_menu)
	menu.stash_requested.connect(_open_stash)
	menu.quit_requested.connect(func() -> void: get_tree().quit())
	menu.class_changed.connect(_on_menu_class_changed)
	hud.pause_requested.connect(func() -> void: pause_game())
	reward_panel.chosen.connect(_on_reward_chosen)
	pause_menu.resume_requested.connect(resume_game)
	pause_menu.settings_requested.connect(_open_settings_from_pause)
	pause_menu.restart_requested.connect(_retry_same_class)
	pause_menu.abandon_requested.connect(_abandon_run)
	pause_menu.quit_requested.connect(func() -> void: get_tree().quit())
	stash_panel.closed.connect(_on_stash_closed)
	settings_panel.closed.connect(_on_settings_closed)
	result_screen.retry_requested.connect(_retry_same_class)
	result_screen.menu_requested.connect(_return_to_menu)
	GameManager.run_ended.connect(_on_run_ended)
	SaveManager.settings_changed.connect(_on_setting_changed)
	SaveManager.bindings_changed.connect(_on_bindings_changed)


func _on_setting_changed(key: String, value: Variant) -> void:
	if key == "fullscreen":
		_apply_fullscreen.call_deferred(bool(value))
	elif key == "show_hitboxes":
		AttackResolver.set_debug_enabled(bool(value))


func _on_bindings_changed() -> void:
	if menu != null:
		menu.on_bindings_changed()


func _apply_fullscreen(enabled: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var desired := DisplayServer.WINDOW_MODE_FULLSCREEN if enabled else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != desired:
		DisplayServer.window_set_mode(desired)


# ─── Main menu + live backdrop ──────────────────────────────────────────────
func _destroy_menu_backdrop() -> void:
	if menu_room != null and is_instance_valid(menu_room):
		if menu_room.get_parent() != null:
			menu_room.get_parent().remove_child(menu_room)
		menu_room.queue_free()
	menu_room = null
	menu_anchor = null
	menu_hero_holder = null
	menu_rig = null
	menu_camera = null


func _build_menu_backdrop() -> void:
	_destroy_menu_backdrop()
	menu_room = Room.new()
	menu_room.name = "MenuBackdrop"
	menu_room.room_def = {"id": "menu", "accent": Color(0.47, 0.8, 1.0), "enemies": [], "name": "", "kind": "menu"}
	menu_room.is_boss_room = false
	menu_room._rng.seed = 20261216
	menu_room._build_arena()
	menu_room._build_environment()
	world_root.add_child(menu_room)
	menu_room._built = true
	# Hero stands slightly left of where the camera looks, leaving the class panel clear.
	menu_anchor = Node3D.new()
	menu_anchor.name = "MenuCameraTarget"
	menu_anchor.position = Vector3(0.88, 0.0, 0.65)
	menu_room.add_child(menu_anchor)
	menu_hero_holder = Node3D.new()
	menu_hero_holder.name = "HeroPreview"
	menu_hero_holder.position = Vector3(0.0, 0.0, 0.65)
	menu_hero_holder.rotation.y = PI
	menu_room.add_child(menu_hero_holder)
	menu_camera = CameraRig.new()
	menu_camera.name = "MenuCameraRig"
	menu_room.add_child(menu_camera)
	menu_camera.follow_offset = Vector3(0.0, 3.05, 5.1)
	menu_camera.base_fov = 36.0
	menu_camera.lookahead_enabled = false
	menu_camera.set_target(menu_anchor)
	menu_room.camera_rig = menu_camera
	_spawn_menu_rig(menu.selected_class())


func _spawn_menu_rig(class_id: String) -> void:
	if menu_hero_holder == null or not is_instance_valid(menu_hero_holder):
		return
	if menu_rig != null and is_instance_valid(menu_rig):
		menu_hero_holder.remove_child(menu_rig)
		menu_rig.queue_free()
	menu_rig = FishRig.new()
	menu_rig.name = "PreviewRig"
	menu_hero_holder.add_child(menu_rig)
	menu_rig.setup(class_id)
	# Camera-facing chibi sprite: slightly reduce the preview so the outfit
	# reads clearly without covering the title or the class panel.
	menu_rig.set_display_scale(0.86)
	menu_rig.set_locomotion(0.0, 0.0)


func _on_menu_class_changed(class_id: String) -> void:
	_spawn_menu_rig(class_id)


func _enter_menu_now() -> void:
	current_flow = "menu"
	hud.set_hud_visible(false)
	result_screen.visible = false
	reward_panel.visible = false
	pause_menu.visible = false
	stash_panel.visible = false
	settings_panel.visible = false
	menu.visible = true
	menu.refresh_meta()
	_build_menu_backdrop()
	AudioManager.play_bgm("menu_theme")
	AudioManager.play_ambience()
	menu.focus_default.call_deferred()


# ─── Opening overlays from menu ─────────────────────────────────────────────
func _open_settings_panel(origin: String) -> void:
	settings_origin = origin
	settings_panel.open()


func _open_settings_from_menu() -> void:
	menu.visible = false
	_open_settings_panel("menu")


func _open_settings_from_pause() -> void:
	pause_menu.visible = false
	_open_settings_panel("pause")


func _on_settings_closed() -> void:
	if settings_origin == "menu":
		if current_flow == "menu":
			menu.visible = true
			menu.refresh_meta()
			menu.focus_default.call_deferred()
	elif settings_origin == "pause":
		if get_tree().paused and GameManager.is_running() and not result_screen.visible:
			pause_menu.visible = true
			pause_menu.open.call_deferred()


func _open_stash() -> void:
	menu.visible = false
	stash_panel.open()


func _on_stash_closed() -> void:
	if current_flow == "menu":
		menu.visible = true
		menu.refresh_meta()
		menu.focus_default.call_deferred()


# ─── Run lifecycle ──────────────────────────────────────────────────────────
func start_run(class_id: String) -> void:
	if transitioning:
		return
	transitioning = true
	await SceneRouter.blackout(0.22)
	_begin_new_run_now(class_id)
	await get_tree().process_frame
	await SceneRouter.reveal(0.44)
	transitioning = false


func _begin_new_run_now(class_id: String) -> void:
	get_tree().paused = false
	_close_overlays_now()
	_destroy_menu_backdrop()
	_clear_combat_world_effects()
	_free_run_entities()
	GameManager.cleanup_run()
	SkillManager.clear_session()
	var chosen := class_id if GameConstants.CLASS_INFO.has(class_id) else "sword"
	SkillManager.setup_for_class(chosen)
	GameManager.start_run(chosen)
	player = Player.new()
	player.name = "Player"
	player.class_id = chosen
	world_root.add_child(player)
	player.died.connect(_on_player_died)
	hud.set_hud_visible(true)
	menu.visible = false
	result_screen.visible = false
	reward_panel.visible = false
	current_flow = "run"
	_abandon_started = false
	last_result = {}
	GameManager.set_input_blocked(false)
	GameManager.run_state = GameConstants.RunState.RUNNING
	GameManager.room_state_changed()
	_load_room_now(0)


func _close_overlays_now() -> void:
	pause_menu.visible = false
	settings_panel.visible = false
	stash_panel.visible = false
	reward_panel.visible = false
	result_screen.visible = false


func _clear_combat_world_effects() -> void:
	HitstopManager.clear()
	PostProcessDirector.clear_feedback()
	AttackResolver.clear_all()
	VFXPoolManager.clear_all()
	DecalManager.clear_all()
	CombatFeedbackManager.clear_feedback_visuals()


func _load_room_now(index: int) -> void:
	_clear_combat_world_effects()
	var def: Dictionary = GameConstants.ROOMS[index]
	room = Room.new()
	room.name = "Room_%d" % index
	world_root.add_child(room)
	GameManager.begin_room(index, room)
	room.begin(index, def, player)
	room.cleared.connect(_on_room_cleared)
	room.portal_entered.connect(_on_portal_entered)
	GameManager.set_input_blocked(false)
	hud.show_banner(str(def.get("name", "")), str(def.get("subtitle", "")), def.get("accent", UIKit.FROST), 1.85)


func _free_current_room() -> void:
	if room != null and is_instance_valid(room):
		if room.get_parent() != null:
			room.get_parent().remove_child(room)
		room.queue_free()
	room = null
	GameManager.current_room = null
	GameManager.current_boss = null


func _free_run_entities() -> void:
	_free_current_room()
	if player != null and is_instance_valid(player):
		if player.get_parent() != null:
			player.get_parent().remove_child(player)
		player.queue_free()
	player = null


func _on_room_cleared(is_boss_room: bool) -> void:
	if is_boss_room:
		# Let the death spectacle breathe before the report.
		var timer := get_tree().create_timer(2.05, false)
		await timer.timeout
		if current_flow != "run" or transitioning:
			return
		if GameManager.run_state == GameConstants.RunState.REWARD and player != null and is_instance_valid(player) and not player.is_dead():
			GameManager.finish_run(true)
		return
	await get_tree().create_timer(0.55, false).timeout
	if current_flow != "run" or transitioning or room == null or not is_instance_valid(room):
		return
	if GameManager.run_state != GameConstants.RunState.REWARD:
		return
	GameManager.set_input_blocked(true)
	var choices := BuffLibrary.roll_choices(3)
	reward_panel.open(choices)


func _on_reward_chosen(buff_id: StringName, skipped: bool) -> void:
	if current_flow != "run":
		return
	if skipped:
		GameManager.heal(8)
		GameManager.notify("放弃刻印 · 回复 8 点生命", Color(0.72, 0.9, 0.82))
	else:
		GameManager.add_buff(buff_id, 1)
		var buff := BuffLibrary.get_by_id(buff_id)
		if buff != null:
			GameManager.notify("获得刻印 · %s" % buff.display_name, buff.accent)
			AudioManager.play_sfx("pickup", -2.0)
	GameManager.set_input_blocked(false)
	GameManager.run_state = GameConstants.RunState.RUNNING
	GameManager.room_state_changed()
	if room != null and is_instance_valid(room):
		room.activate_portal()
	hud.push_toast("传送门已开启 · 走向光门按 %s 进入下一层" % InputSetup.action_binding_text("interact"), Color(0.66, 0.88, 1.0))


func _on_portal_entered() -> void:
	if transitioning or room == null:
		return
	transitioning = true
	GameManager.set_input_blocked(true)
	await SceneRouter.blackout(0.24)
	var next_index := GameManager.room_index + 1
	if next_index >= GameConstants.ROOMS.size():
		transitioning = false
		await SceneRouter.reveal(0.2)
		return
	_free_current_room()
	_load_room_now(next_index)
	await get_tree().process_frame
	await SceneRouter.reveal(0.36)
	transitioning = false


func _on_player_died() -> void:
	await get_tree().create_timer(1.05, false).timeout
	if GameManager.run_state in [GameConstants.RunState.GAME_OVER, GameConstants.RunState.VICTORY]:
		return
	if _abandon_started:
		return
	GameManager.finish_run(false, true)


func _on_run_ended(result: Dictionary) -> void:
	last_result = result
	get_tree().paused = false
	pause_menu.visible = false
	reward_panel.visible = false
	settings_panel.visible = false
	stash_panel.visible = false
	hud.set_hud_visible(false)
	menu.visible = false
	for action in InputSetup.ACTIONS:
		Input.action_release(action)
	current_flow = "result"
	transitioning = false
	result_screen.show_result(result)
	AudioManager.play_bgm("menu_theme")


func _cleanup_run_to_blank() -> void:
	get_tree().paused = false
	_close_overlays_now()
	_clear_combat_world_effects()
	_free_run_entities()
	GameManager.input_blocked = false
	GameManager.cleanup_run()
	SkillManager.clear_session()
	hud.set_hud_visible(false)


func _return_to_menu() -> void:
	if transitioning:
		return
	transitioning = true
	await SceneRouter.blackout(0.22)
	_cleanup_run_to_blank()
	await get_tree().process_frame
	_enter_menu_now()
	await get_tree().process_frame
	await SceneRouter.reveal(0.42)
	transitioning = false


func _retry_same_class() -> void:
	var cid := str(last_result.get("class_id", GameManager.class_id))
	if get_tree().paused:
		_resume_now(false)
	if not GameConstants.CLASS_INFO.has(cid):
		cid = "sword"
	# start_run guards against being called mid-transition.
	await start_run(cid)


# ─── Pause / settings / abandon ─────────────────────────────────────────────
func pause_game() -> void:
	if _pause_guard or get_tree().paused or transitioning:
		return
	if current_flow != "run" or GameManager.run_state != GameConstants.RunState.RUNNING:
		return
	if result_screen.visible or reward_panel.visible or settings_panel.visible or stash_panel.visible:
		return
	_pause_guard = true
	# Clean feedback before freezing so HitStop, post effects and camera offsets
	# can never resume stale after a pause.
	HitstopManager.clear()
	PostProcessDirector.clear_feedback()
	if room != null and is_instance_valid(room) and room.camera_rig != null:
		room.camera_rig.clear_feedback()
	GameManager.set_input_blocked(true)
	get_tree().paused = true
	pause_menu.open()
	_pause_guard = false


func _resume_now(unblock: bool) -> void:
	pause_menu.visible = false
	settings_panel.visible = false
	get_tree().paused = false
	if unblock:
		GameManager.set_input_blocked(false)
	for action in InputSetup.ACTIONS:
		Input.action_release(action)
	HitstopManager.clear()
	PostProcessDirector.clear_feedback()
	if room != null and is_instance_valid(room) and room.camera_rig != null:
		room.camera_rig.clear_feedback()


func resume_game() -> void:
	if not get_tree().paused:
		return
	_resume_now(true)


func _abandon_run() -> void:
	# Comes from the pause menu (tree paused).
	_abandon_started = true
	_resume_now(false)
	GameManager.set_input_blocked(false)
	GameManager.run_state = GameConstants.RunState.RUNNING
	GameManager.room_state_changed()
	GameManager.finish_run(false, false)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if event.is_action_pressed("pause"):
		if get_tree().paused:
			return
		if transitioning or current_flow != "run":
			return
		if result_screen.visible or reward_panel.visible or settings_panel.visible or stash_panel.visible:
			return
		pause_game()
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		pass


func debug_summary() -> Dictionary:
	return {
		"flow": current_flow, "transitioning": transitioning, "paused": get_tree().paused,
		"room": room, "player": player, "hud": hud, "menu": menu, "reward": reward_panel,
		"pause": pause_menu, "result": result_screen, "settings": settings_panel,
		"stash": stash_panel, "last_result": last_result,
	}

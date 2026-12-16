class_name PauseMenu
extends Control
## Pause overlay. Works while the SceneTree is paused (process_mode ALWAYS) and
## never runs gameplay logic itself; Main owns pause/resume side effects.

signal resume_requested
signal settings_requested
signal restart_requested
signal abandon_requested
signal quit_requested

var _resume_button: Button
var _abandon_button: Button
var _stats_box: VBoxContainer
var _abandon_armed := false
var _subtitle: Label


func _ready() -> void:
	theme = UIKit.theme()
	UIKit.full_rect(self)
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()


func _build() -> void:
	add_child(UIKit.modal_scrim(0.78))
	var center := CenterContainer.new()
	UIKit.full_rect(center)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel := UIKit.panel(Color(0.025, 0.035, 0.052, 0.98), Color(0.31, 0.44, 0.58, 0.62), 10, 36, 28)
	panel.custom_minimum_size = Vector2(760, 0)
	center.add_child(panel)
	var col := UIKit.vbox(11)
	panel.add_child(col)
	var header := UIKit.hbox(12)
	header.add_child(UIKit.label("暂停", 43, UIKit.TEXT, 800))
	header.add_child(UIKit.spacer(0, 0, true))
	var tag := UIKit.label("EXPEDITION   /   PAUSED", 14, Color(0.46, 0.6, 0.75), 600)
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(tag)
	col.add_child(header)
	_subtitle = UIKit.label("", 17, Color(0.62, 0.74, 0.86), 400)
	col.add_child(_subtitle)
	col.add_child(UIKit.divider())
	_stats_box = UIKit.vbox(9)
	col.add_child(_stats_box)
	col.add_child(UIKit.divider())
	_resume_button = UIKit.button("继续征程", true, UIKit.FROST, 56, 23)
	_resume_button.name = "ResumeButton"
	_resume_button.pressed.connect(func() -> void: resume_requested.emit())
	col.add_child(_resume_button)
	var settings := UIKit.button("设置", false, UIKit.FROST, 44, 19)
	settings.pressed.connect(func() -> void: settings_requested.emit())
	col.add_child(settings)
	var restart := UIKit.button("重新挑战本局", false, UIColorGold(), 44, 19)
	restart.pressed.connect(func() -> void: restart_requested.emit())
	col.add_child(restart)
	_abandon_button = UIKit.button("放弃本局", false, UIKit.DANGER, 44, 19)
	_abandon_button.name = "AbandonButton"
	_abandon_button.pressed.connect(_on_abandon_pressed)
	col.add_child(_abandon_button)
	var quit := UIKit.button("退出游戏", false, UIKit.DIM, 42, 18)
	quit.pressed.connect(func() -> void: quit_requested.emit())
	col.add_child(quit)
	col.add_child(UIKit.label("Esc 返回战斗   ·   暂停时战斗时钟、冷却与 HitStop 全部冻结", 14, Color(0.46, 0.58, 0.7), 400))


func UIColorGold() -> Color:
	return UIKit.GOLD


func _on_abandon_pressed() -> void:
	if not _abandon_armed:
		_abandon_armed = true
		_abandon_button.text = "再次点击确认放弃本局（将结算为失败）"
		AudioManager.play_ui("ui_hover", -7.0)
		return
	_abandon_button.text = "放弃本局"
	_abandon_armed = false
	AudioManager.play_ui("ui_confirm", -6.0)
	abandon_requested.emit()


func open() -> void:
	visible = true
	_abandon_armed = false
	_abandon_button.text = "放弃本局"
	_refresh_stats()
	_resume_button.grab_focus.call_deferred()


func _refresh_stats() -> void:
	for c in _stats_box.get_children():
		_stats_box.remove_child(c)
		c.queue_free()
	var info: Dictionary = GameConstants.CLASS_INFO[GameManager.class_id]
	var c: Color = info["color"]
	_subtitle.text = "%s  ·  %s  ·  第 %d 层" % [info["name"], GameManager.get_room_def().get("name", ""), GameManager.room_index + 1]
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 32)
	grid.add_theme_constant_override("v_separation", 9)
	var pairs := [
		["远征时间", GameConstants.format_time(GameManager.run_time)],
		["已击杀", str(GameManager.kills)],
		["深渊精华", str(GameManager.essence)],
		["当前生命", "%d / %d" % [GameManager.hp, GameManager.max_hp]],
		["极限闪避", str(GameManager.perfect_dodges)],
		["受到伤害次数", str(GameManager.hits_taken)],
	]
	for p in pairs:
		var cell := UIKit.vbox(0)
		cell.custom_minimum_size = Vector2(215, 0)
		cell.add_child(UIKit.label(str(p[0]), 14, Color(0.47, 0.59, 0.72), 500))
		cell.add_child(UIKit.label(str(p[1]), 24, Color(0.92, 0.95, 0.99), 600))
		grid.add_child(cell)
	_stats_box.add_child(grid)
	var buffs := UIKit.hbox(8)
	var title := UIKit.label("本局刻印", 15, Color(0.5, 0.62, 0.76), 500)
	title.custom_minimum_size = Vector2(92, 0)
	buffs.add_child(title)
	var any := false
	for b in BuffLibrary.all():
		if GameManager.has_buff(b.id):
			any = true
			var chip := HBoxContainer.new()
			chip.add_child(UIKit.icon(b.icon_path, 26, b.accent.lerp(Color.WHITE, 0.25)))
			chip.add_child(UIKit.label("%s ×%d" % [b.display_name, GameManager.buff_stacks(b.id)], 15, b.accent.lerp(Color.WHITE, 0.2), 500))
			buffs.add_child(chip)
	if not any:
		buffs.add_child(UIKit.label("暂无（通过房间后三选一获得）", 15, Color(0.48, 0.58, 0.7), 400))
	_stats_box.add_child(buffs)
	var tips := UIKit.vbox(3)
	tips.add_child(UIKit.label("操作速查", 14, Color(0.5, 0.62, 0.75), 600))
	var move_keys: Array[String] = []
	for action in ["move_up", "move_left", "move_down", "move_right"]:
		move_keys.append(InputSetup.action_binding_text(action))
	var skill_keys: Array[String] = []
	for action in InputSetup.SKILL_ACTIONS:
		skill_keys.append(InputSetup.action_binding_text(action))
	var line := "%s 移动并转向  ·  %s 闪避  ·  %s 交互  ·  %s 暂停" % [
		" ".join(move_keys), InputSetup.action_binding_text("dodge"),
		InputSetup.action_binding_text("interact"), InputSetup.action_binding_text("pause")]
	tips.add_child(UIKit.label(line, 14, Color(0.55, 0.67, 0.8), 400, true))
	tips.add_child(UIKit.label("十二技能  " + " ".join(skill_keys), 14, Color(0.55, 0.67, 0.8), 400, true))
	tips.add_child(UIKit.label("初阶 → 进阶 → 高阶 → 禁式 → 终式（Y 为充能 100 的全屏大招）", 13, Color(0.48, 0.6, 0.73), 400, true))
	tips.add_child(UIKit.label("H 起大范围招式施放期间无敌（HUD 金盾标识；金色「无敌」亮起时伤害无效）", 13, Color(0.86, 0.74, 0.44), 500, true))
	_stats_box.add_child(tips)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		resume_requested.emit()
		get_viewport().set_input_as_handled()

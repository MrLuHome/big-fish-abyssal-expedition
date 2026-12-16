class_name ResultScreen
extends Control
## Run summary: victory / defeat, grade, time, kills, damage taken, total
## damage, essence earned and boons. Buttons retry or return to the menu.

signal retry_requested
signal menu_requested

var _content: CenterContainer
var _retry_button: Button


func _ready() -> void:
	theme = UIKit.theme()
	UIKit.full_rect(self)
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(UIKit.modal_scrim(0.82, Color(0.004, 0.006, 0.015)))
	_content = CenterContainer.new()
	UIKit.full_rect(_content)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_content)


func show_result(result: Dictionary) -> void:
	for c in _content.get_children():
		_content.remove_child(c)
		c.queue_free()
	var victory := bool(result.get("victory", false))
	var class_id := str(result.get("class_id", "sword"))
	var accent: Color = GameConstants.class_color(class_id) if victory else UIKit.DANGER
	var class_info: Dictionary = GameConstants.CLASS_INFO.get(class_id, GameConstants.CLASS_INFO["sword"])
	var wrap := UIKit.vbox(16)
	wrap.custom_minimum_size = Vector2(1380, 0)
	_content.add_child(wrap)
	var head := UIKit.vbox(2)
	var kicker := UIKit.label("EXPEDITION REPORT   /   %s" % ("VICTORY" if victory else "DEFEATED"), 15,
		accent.lerp(Color.WHITE, 0.25), 600)
	kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_child(kicker)
	var title := UIKit.label("远征达成" if victory else "远征中断", 76, Color(0.96, 0.98, 1.0), 800)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_child(title)
	var room_name := str(GameConstants.ROOMS[clampi(int(result.get("room_index", 0)), 0, GameConstants.ROOMS.size() - 1)]["name"])
	var subtitle := "深渊领主 · 巴洛尔 已坠落。深渊记住了你的名字。" if victory else "你止步于「%s」。调整构筑与闪避时机，再次向深渊发起远征。" % room_name
	var sub_l := UIKit.label(subtitle, 21, Color(0.68, 0.79, 0.91), 400)
	sub_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_child(sub_l)
	wrap.add_child(head)
	wrap.add_child(UIKit.spacer(0, 6))
	# main report panel
	var panel := UIKit.panel(Color(0.025, 0.035, 0.052, 0.96), Color(accent.r, accent.g, accent.b, 0.42), 10, 40, 30)
	panel.custom_minimum_size = Vector2(1380, 444)
	wrap.add_child(panel)
	var row := UIKit.hbox(36)
	panel.add_child(row)
	# grade column
	var grade_col := UIKit.vbox(2)
	grade_col.custom_minimum_size = Vector2(262, 0)
	var grade := str(result.get("grade", "C"))
	var grade_l := UIKit.label(grade, 190, accent.lerp(Color.WHITE, 0.35), 800)
	grade_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	grade_l.add_theme_constant_override("line_spacing", -30)
	grade_col.add_child(grade_l)
	var grade_tag := UIKit.label("远 征 评 级", 17, Color(0.62, 0.74, 0.86), 600)
	grade_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	grade_col.add_child(grade_tag)
	var grade_note := UIKit.label("S：几乎无伤且迅捷\nA：稳健的深渊行者\nB：成功穿越险境\nC：幸存已是证明", 14, Color(0.48, 0.6, 0.73), 400)
	grade_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	grade_col.add_child(UIKit.spacer(0, 8))
	grade_col.add_child(grade_note)
	row.add_child(grade_col)
	# stats + buffs column
	var right := UIKit.vbox(14)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hero_line := UIKit.hbox(10)
	hero_line.add_child(UIKit.icon(str(class_info["icon"]), 42, accent.lerp(Color.WHITE, 0.4)))
	hero_line.add_child(UIKit.label("%s  ·  %s" % [class_info["name"], class_info["subtitle"]], 24, accent.lerp(Color.WHITE, 0.45), 700))
	hero_line.add_child(UIKit.spacer(0, 0, true))
	hero_line.add_child(UIKit.label("用时 %s" % GameConstants.format_time(float(result.get("time", 0.0))), 20, Color(0.84, 0.9, 0.97), 600))
	right.add_child(hero_line)
	right.add_child(UIKit.divider())
	var stats := GridContainer.new()
	stats.columns = 4
	stats.add_theme_constant_override("h_separation", 24)
	stats.add_theme_constant_override("v_separation", 16)
	var stat_items := [
		["击杀", str(int(result.get("kills", 0))), Color(0.92, 0.95, 0.99)],
		["受到伤害次数", str(int(result.get("hits_taken", 0))), UIKit.DANGER if int(result.get("hits_taken", 0)) > 6 else Color(0.92, 0.95, 0.99)],
		["极限闪避", str(int(result.get("perfect_dodges", 0))), UIKit.FROST],
		["总伤害", str(int(result.get("total_damage", 0.0))), UIKit.GOLD],
	]
	for item in stat_items:
		var cell := UIKit.vbox(1)
		cell.custom_minimum_size = Vector2(220, 0)
		cell.add_child(UIKit.label(str(item[0]), 15, Color(0.5, 0.63, 0.77), 500))
		cell.add_child(UIKit.label(str(item[1]), 34, item[2], 700))
		stats.add_child(cell)
	right.add_child(stats)
	right.add_child(UIKit.divider())
	right.add_child(UIKit.label("本局刻印", 15, Color(0.5, 0.63, 0.77), 600))
	var buffs_row := HFlowContainer.new()
	buffs_row.add_theme_constant_override("h_separation", 8)
	buffs_row.add_theme_constant_override("v_separation", 6)
	var has_buff := false
	var buffs: Dictionary = result.get("buffs", {})
	for b in BuffLibrary.all():
		var stacks := int(buffs.get(str(b.id), buffs.get(b.id, 0)))
		if stacks > 0:
			has_buff = true
			var chip := PanelContainer.new()
			chip.add_theme_stylebox_override("panel", UIKit.stylebox(Color(b.accent.r * 0.1 + 0.03, b.accent.g * 0.1 + 0.03, b.accent.b * 0.1 + 0.04, 0.9), Color(b.accent.r, b.accent.g, b.accent.b, 0.35), 1, 4, 8, 5))
			var ch := UIKit.hbox(6)
			ch.add_child(UIKit.icon(b.icon_path, 24, b.accent.lerp(Color.WHITE, 0.3)))
			ch.add_child(UIKit.label("%s ×%d" % [b.display_name, stacks], 15, Color(0.86, 0.91, 0.96), 500))
			chip.add_child(ch)
			buffs_row.add_child(chip)
	if not has_buff:
		buffs_row.add_child(UIKit.label("这次远征没有携带任何刻印。", 16, Color(0.5, 0.62, 0.75), 400))
	right.add_child(buffs_row)
	row.add_child(right)
	# buttons row
	var buttons := UIKit.hbox(16)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_retry_button = UIKit.button("再战一局   ▸", true, accent, 60, 24)
	_retry_button.name = "RetryButton"
	_retry_button.custom_minimum_size = Vector2(330, 60)
	_retry_button.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_confirm", -4.0)
		retry_requested.emit())
	buttons.add_child(_retry_button)
	var menu := UIKit.button("返回主菜单", false, UIKit.FROST, 60, 22)
	menu.name = "ResultMenuButton"
	menu.custom_minimum_size = Vector2(250, 60)
	menu.pressed.connect(func() -> void: menu_requested.emit())
	buttons.add_child(menu)
	wrap.add_child(buttons)
	var earned := int(result.get("essence_earned", 0))
	var total_essence := int(SaveManager.meta_value("essence", 0))
	var note := "本次获得  %d  深渊精华   ·   当前共有  %d   ·   可在主菜单「深渊刻印」中进行永久强化" % [earned, total_essence]
	var note_l := UIKit.label(note, 17, Color(0.7, 0.82, 0.94), 500)
	note_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wrap.add_child(note_l)
	visible = true
	if _retry_button != null:
		_retry_button.grab_focus.call_deferred()

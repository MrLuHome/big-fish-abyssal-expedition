class_name MainMenu
extends Control
## Main menu: live animated hero preview is rendered in 3D behind this UI
## (owned by Main), while this layer provides title, class browser and actions.

signal start_requested(class_id: String)
signal settings_requested
signal stash_requested
signal quit_requested
signal class_changed(class_id: String)

const ORDER: Array[String] = ["sword", "gun", "fist"]
const SKILL_HINTS: Dictionary = {
	"sword": ["起势横斩", "反手回斩", "旋身横斩", "上挑浮空", "瞬影位移", "周身刀环", "裂地直线",
		"霜轮连斩", "三道裂隙", "禁式剑雨", "环身剑域", "全屏终式"],
	"gun": ["单发速射", "双发齐射", "三连爆射", "磁轨贯穿", "滑铲散射", "集束手雷", "火箭重炮",
		"三枚鱼雷", "星环弹幕", "轨道齐射", "全域轰炸", "全屏终式"],
	"fist": ["迅捷刺拳", "反身摆拳", "崩拳爆裂", "升龙浮空", "彗星冲拳", "聚怪扫堂", "崩山震地",
		"六连怒涛", "鲸尾聚怪", "巨浪拳墙", "全域熔岩", "全屏终式"],
}
const SKILL_ACTIONS: Array[String] = [
	"skill_1", "skill_2", "skill_3", "skill_4", "skill_5", "skill_6",
	"skill_7", "skill_8", "skill_9", "skill_10", "skill_11", "skill_12",
]

var _class_id := "sword"
var _safe: SafeArea
var _tabs: Dictionary = {}
var _name_label: Label
var _subtitle_label: Label
var _role_label: Label
var _description_label: Label
var _passive_label: Label
var _class_icon: TextureRect
var _skill_cells: Array[Dictionary] = []
var _meta_essence_label: Label
var _meta_runs_label: Label
var _start_button: Button
var _title_accent: Label
var _class_panel: PanelContainer
var _help_label: Label


func _ready() -> void:
	theme = UIKit.theme()
	UIKit.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_safe = SafeArea.new()
	_safe.name = "MenuSafeArea"
	add_child(_safe)
	_build_left()
	_build_class_panel()
	_select_class(_class_id, false)
	refresh_meta()


func _build_left() -> void:
	# Left readability wash: deep ink fading to transparent toward the hero.
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.34, 0.62, 1.0])
	grad.colors = PackedColorArray([
		Color(0.005, 0.007, 0.014, 0.94), Color(0.005, 0.007, 0.014, 0.82),
		Color(0.005, 0.007, 0.014, 0.28), Color(0.005, 0.007, 0.014, 0.0),
	])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.width = 256
	gtex.height = 8
	gtex.fill_from = Vector2(0.0, 0.5)
	gtex.fill_to = Vector2(1.0, 0.5)
	var wash := TextureRect.new()
	wash.texture = gtex
	wash.stretch_mode = TextureRect.STRETCH_SCALE
	wash.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wash.position = Vector2(0, 0)
	wash.size = Vector2(1140, 1080)
	wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_safe.add_child(wash)

	# Bottom-left rune ornament and title
	var title_box := UIKit.vbox(0)
	title_box.name = "TitleBlock"
	title_box.position = Vector2(88, 76)
	title_box.custom_minimum_size = Vector2(820, 0)
	_safe.add_child(title_box)
	var kicker := UIKit.label("DEEPSEEK BIG FISH    /    ABYSS EXPEDITION    /    KEYBOARD ACTION", 15, Color(0.55, 0.83, 1.0, 0.92), 600)
	title_box.add_child(kicker)
	title_box.add_child(UIKit.spacer(0, 16))
	var title1 := UIKit.label("大肥鱼", 92, Color(0.95, 0.97, 1.0), 800)
	title1.add_theme_constant_override("line_spacing", -8)
	title_box.add_child(title1)
	var subtitle_row := UIKit.hbox(20)
	_title_accent = UIKit.label("深渊远征", 60, Color(0.6, 0.88, 1.0), 800)
	subtitle_row.add_child(_title_accent)
	var title_col := UIKit.vbox(2)
	title_col.add_child(UIKit.spacer(0, 24))
	title_col.add_child(UIKit.label("DEEPSEEK BIG FISH :", 15, Color(0.68, 0.78, 0.9, 0.9), 600))
	title_col.add_child(UIKit.label("ABYSS EXPEDITION", 15, Color(0.68, 0.78, 0.9, 0.9), 600))
	subtitle_row.add_child(title_col)
	title_box.add_child(subtitle_row)
	title_box.add_child(UIKit.spacer(0, 18))
	var accent_line := ColorRect.new()
	accent_line.color = Color(0.55, 0.86, 1.0, 0.9)
	accent_line.custom_minimum_size = Vector2(92, 3)
	accent_line.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	accent_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_box.add_child(accent_line)
	title_box.add_child(UIKit.spacer(0, 16))
	title_box.add_child(UIKit.label("圆滚滚的身躯   ×   装得下整片星海", 23, Color(0.82, 0.9, 0.98), 500))
	title_box.add_child(UIKit.spacer(0, 6))
	title_box.add_child(UIKit.label("十二式键盘动作 · 越后越华丽 · 无需鼠标", 18, Color(0.58, 0.67, 0.78, 0.95), 400))

	# Menu actions
	var actions := UIKit.vbox(10)
	actions.name = "MenuActions"
	actions.position = Vector2(88, 640)
	actions.custom_minimum_size = Vector2(382, 0)
	_safe.add_child(actions)
	_start_button = UIKit.button("开始远征    ▸", true, Color(0.55, 0.86, 1.0), 74, 27)
	_start_button.name = "StartButton"
	_start_button.pressed.connect(func() -> void:
		AudioManager.play_ui("ui_confirm", -4.0)
		start_requested.emit(_class_id))
	actions.add_child(_start_button)
	var stash := UIKit.button("深渊刻印", false, Color(0.55, 0.86, 1.0), 48, 20)
	stash.name = "StashButton"
	stash.pressed.connect(func() -> void: stash_requested.emit())
	actions.add_child(stash)
	var settings := UIKit.button("设置", false, Color(0.55, 0.86, 1.0), 48, 20)
	settings.name = "SettingsButton"
	settings.pressed.connect(func() -> void: settings_requested.emit())
	actions.add_child(settings)
	var quit := UIKit.button("退出游戏", false, Color(1.0, 0.55, 0.5), 48, 20)
	quit.name = "QuitButton"
	quit.pressed.connect(func() -> void: quit_requested.emit())
	actions.add_child(quit)

	_help_label = UIKit.label("↑ ↓ ← → 移动并转向   ·   A S D / F G H / Q W E R T Y 十二技能   ·   空格 闪避   ·   Enter 交互   ·   Esc 暂停", 15,
		Color(0.53, 0.63, 0.74, 0.95), 400)
	_help_label.position = Vector2(88, 1024)
	_safe.add_child(_help_label)
	var ver := UIKit.label("v1.0.0   /   GODOT 4.8   /   FORWARD+", 14, Color(0.42, 0.52, 0.63, 0.8), 500)
	ver.position = Vector2(1420, 1026)
	ver.size = Vector2(420, 30)
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_safe.add_child(ver)


func _build_class_panel() -> void:
	_class_panel = UIKit.panel(Color(0.024, 0.034, 0.052, 0.88), Color(0.3, 0.43, 0.58, 0.5), 10, 32, 26)
	_class_panel.position = Vector2(1062, 82)
	_class_panel.size = Vector2(778, 912)
	_safe.add_child(_class_panel)
	var col := UIKit.vbox(10)
	_class_panel.add_child(col)
	# Header
	var header := UIKit.hbox(10)
	header.add_child(UIKit.label("选择你的远征者", 26, UIKit.TEXT, 700))
	header.add_child(UIKit.spacer(0, 0, true))
	var tag := UIKit.label("CLASS   /   12-SKILL KIT", 14, Color(0.47, 0.6, 0.74), 600)
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(tag)
	col.add_child(header)
	# Tabs
	var tabs := UIKit.hbox(10)
	for cid in ORDER:
		var info: Dictionary = GameConstants.CLASS_INFO[cid]
		var btn := UIKit.button("%s   ·   %s" % [info["name"], ["近战", "远程", "近身"][ORDER.find(cid)]],
			false, info["color"], 52, 21)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(func() -> void: _select_class(cid))
		tabs.add_child(btn)
		_tabs[cid] = btn
	col.add_child(tabs)
	col.add_child(UIKit.spacer(0, 4))
	# Identity block
	var identity := UIKit.hbox(22)
	_class_icon = UIKit.icon("res://art/ui/icon_blade.png", 118, Color.WHITE)
	_class_icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	identity.add_child(_class_icon)
	var id_text := UIKit.vbox(2)
	id_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_label = UIKit.label("", 43, UIKit.FROST, 800)
	id_text.add_child(_name_label)
	_subtitle_label = UIKit.label("", 18, Color(0.72, 0.82, 0.92), 500)
	id_text.add_child(_subtitle_label)
	id_text.add_child(UIKit.spacer(0, 4))
	var role_chip := PanelContainer.new()
	role_chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	role_chip.add_theme_stylebox_override("panel", UIKit.stylebox(Color(0.08, 0.12, 0.17, 0.85), Color(0.35, 0.5, 0.65, 0.55), 1, 3, 12, 4))
	_role_label = UIKit.label("", 16, Color(0.78, 0.86, 0.94), 600)
	role_chip.add_child(_role_label)
	id_text.add_child(role_chip)
	id_text.add_child(UIKit.spacer(0, 5))
	_description_label = UIKit.label("", 17, Color(0.76, 0.84, 0.92), 400, true)
	_description_label.custom_minimum_size = Vector2(540, 0)
	id_text.add_child(_description_label)
	identity.add_child(id_text)
	col.add_child(identity)
	col.add_child(UIKit.divider())
	# Passive
	var passive_kicker := UIKit.label("战斗被动   /   PASSIVE", 14, Color(0.47, 0.6, 0.74), 600)
	col.add_child(passive_kicker)
	_passive_label = UIKit.label("", 16, Color(0.86, 0.91, 0.96), 500, true)
	col.add_child(_passive_label)
	col.add_child(UIKit.divider())
	# Twelve-skill kit (3 columns × 4 tiers, in exact key order A→Y)
	var kit_header := UIKit.hbox(10)
	kit_header.add_child(UIKit.label("十二式 · 十二键", 20, UIKit.TEXT, 700))
	kit_header.add_child(UIKit.spacer(0, 0, true))
	var kit_hint := UIKit.label("H 起无敌 · 初阶 → 终式", 14, Color(0.72, 0.63, 0.4), 500)
	kit_header.add_child(kit_hint)
	col.add_child(kit_header)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	for i in 12:
		var cell := UIKit.hbox(7)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.custom_minimum_size = Vector2(222, 0)
		var ic := UIKit.icon("res://art/ui/skill_sword_1.png", 40, UIKit.FROST)
		cell.add_child(ic)
		var tv := UIKit.vbox(0)
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var key_label := UIKit.label("", 12, UIKit.FROST, 600)
		tv.add_child(key_label)
		var name_label := UIKit.label("", 16, Color(0.92, 0.95, 0.99), 600)
		tv.add_child(name_label)
		var hint_label := UIKit.label("", 11, Color(0.52, 0.64, 0.76), 400)
		tv.add_child(hint_label)
		cell.add_child(tv)
		grid.add_child(cell)
		_skill_cells.append({"icon": ic, "key": key_label, "name": name_label, "hint": hint_label})
	col.add_child(grid)
	var flex := UIKit.spacer(0, 2)
	flex.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(flex)
	col.add_child(UIKit.divider())
	var footer := UIKit.hbox(12)
	var coin_icon := UIKit.icon("res://art/ui/icon_coin.png", 24, UIKit.GOLD)
	coin_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	footer.add_child(coin_icon)
	_meta_essence_label = UIKit.label("0", 19, UIKit.GOLD, 600)
	footer.add_child(_meta_essence_label)
	var essence_cap := UIKit.label("深渊精华", 15, Color(0.55, 0.64, 0.75), 400)
	footer.add_child(essence_cap)
	footer.add_child(UIKit.spacer(0, 0, true))
	_meta_runs_label = UIKit.label("", 16, Color(0.64, 0.74, 0.85), 500)
	footer.add_child(_meta_runs_label)
	col.add_child(footer)


func _style_tab(btn: Button, selected: bool, accent: Color) -> void:
	var bg := Color(accent.r * 0.24, accent.g * 0.24, accent.b * 0.24, 0.96) if selected else Color(0.045, 0.06, 0.085, 0.86)
	var border := Color(accent.r, accent.g, accent.b, 0.92) if selected else Color(0.25, 0.35, 0.46, 0.45)
	btn.add_theme_stylebox_override("normal", UIKit.stylebox(bg, border, 1, 4, 8, 8))
	btn.add_theme_stylebox_override("hover", UIKit.stylebox(bg.lightened(0.05), border.lightened(0.15), 1, 4, 8, 8))
	btn.add_theme_stylebox_override("pressed", UIKit.stylebox(bg.darkened(0.08), border.lightened(0.1), 2, 4, 8, 8))
	btn.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0) if selected else Color(0.66, 0.76, 0.86))
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_focus_color", Color.WHITE)


func _select_class(id: String, emit: bool = true) -> void:
	if not GameConstants.CLASS_INFO.has(id):
		return
	_class_id = id
	_refresh_class_panel()
	if emit:
		AudioManager.play_ui("ui_confirm", -7.0)
		class_changed.emit(id)


func selected_class() -> String:
	return _class_id


func _refresh_class_panel() -> void:
	var info: Dictionary = GameConstants.CLASS_INFO[_class_id]
	var accent: Color = info["color"]
	for cid in ORDER:
		_style_tab(_tabs[cid], cid == _class_id, GameConstants.CLASS_INFO[cid]["color"])
	_class_icon.texture = load(info["icon"]) if ResourceLoader.exists(info["icon"]) else null
	_class_icon.modulate = accent.lerp(Color.WHITE, 0.45)
	_name_label.text = info["name"]
	_name_label.add_theme_color_override("font_color", accent.lerp(Color.WHITE, 0.3))
	_subtitle_label.text = info["subtitle"]
	_role_label.text = info["role"]
	_description_label.text = info["description"]
	_passive_label.text = "◆  " + info["passive"]
	_passive_label.add_theme_color_override("font_color", accent.lerp(Color.WHITE, 0.65))
	_title_accent.add_theme_color_override("font_color", accent.lerp(Color.WHITE, 0.25))
	var hints: Array = SKILL_HINTS[_class_id]
	for i in 12:
		var cell: Dictionary = _skill_cells[i]
		var skill := SkillLibrary.get_by_slot(_class_id, StringName(SKILL_ACTIONS[i]))
		var icon_path := skill.icon_path if skill != null else "res://art/ui/skill_%s_1.png" % _class_id
		cell["icon"].texture = load(icon_path) if ResourceLoader.exists(icon_path) else null
		cell["icon"].modulate = accent.lerp(Color.WHITE, 0.55)
		cell["key"].text = _skill_key_caption(i)
		cell["key"].add_theme_color_override("font_color", accent.lerp(Color.WHITE, 0.35))
		cell["name"].text = info["moves"][i]
		var hint_text: String = hints[i]
		if skill != null and skill.grants_invincibility:
			hint_text += " · 无敌"
			cell["hint"].add_theme_color_override("font_color", Color(1.0, 0.83, 0.48))
		else:
			cell["hint"].add_theme_color_override("font_color", Color(0.52, 0.64, 0.76))
		cell["hint"].text = hint_text


func refresh_meta() -> void:
	if _meta_essence_label == null:
		return
	_meta_essence_label.text = str(int(SaveManager.meta_value("essence", 0)))
	var runs := int(SaveManager.meta_value("runs", 0))
	var wins := int(SaveManager.meta_value("wins", 0))
	if runs > 0:
		var best := float(SaveManager.meta_value("best_time", 0.0))
		var grade := str(SaveManager.meta_value("best_grade", ""))
		var extra := ""
		if best > 0.0:
			extra = "   ·   最佳 %s %s" % [grade, GameConstants.format_time(best)]
		_meta_runs_label.text = "通关 %d / 挑战 %d%s" % [wins, runs, extra]
	else:
		_meta_runs_label.text = "尚无远征记录"
	_refresh_class_keys()


func _refresh_class_keys() -> void:
	if _skill_cells.size() < 12:
		return
	var info: Dictionary = GameConstants.CLASS_INFO[_class_id]
	var accent: Color = info["color"]
	for i in 12:
		_skill_cells[i]["key"].text = _skill_key_caption(i)
		_skill_cells[i]["key"].add_theme_color_override("font_color", accent.lerp(Color.WHITE, 0.35))


func _skill_key_caption(i: int) -> String:
	var tier := "初阶"
	if i == 11:
		tier = "终式 · 全屏"
	elif i >= 9:
		tier = "禁式"
	elif i >= 6:
		tier = "高阶"
	elif i >= 3:
		tier = "进阶"
	return "%s · %s" % [InputSetup.action_binding_text(SKILL_ACTIONS[i]), tier]


func on_bindings_changed() -> void:
	_refresh_class_keys()


func focus_default() -> void:
	if is_inside_tree() and _start_button != null and _start_button.is_visible_in_tree():
		_start_button.grab_focus()

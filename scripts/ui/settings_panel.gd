class_name SettingsPanel
extends Control
## Full settings overlay: audio mix, PC graphics/post-process options, keyboard
## remapping (automatic conflict swap) and accessibility toggles.
## Works from both the main menu and the pause menu (process_mode = ALWAYS).

signal closed

const AUDIO_ROWS: Array = [
	["master_volume", "主音量", "Master"],
	["bgm_volume", "背景音乐", "BGM"],
	["sfx_volume", "战斗音效", "SFX"],
	["ui_volume", "界面音", "UI"],
	["ambience_volume", "环境氛围", "Ambience"],
]

var _panel: PanelContainer
var _scroll: ScrollContainer
var _close_button: Button
var _sliders: Dictionary = {}
var _slider_labels: Dictionary = {}
var _quality_buttons: Dictionary = {}
var _quality_desc: Label
var _toggle_buttons: Dictionary = {}
var _impact_button: Button
var _key_labels: Dictionary = {}
var _bind_buttons: Dictionary = {}
var _capture_hint: Label
var _capture_action: String = ""
var _capture_button: Button
var _opened_once := false


func _ready() -> void:
	theme = UIKit.theme()
	UIKit.full_rect(self)
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()


func _build() -> void:
	add_child(UIKit.modal_scrim(0.82))
	var center := CenterContainer.new()
	UIKit.full_rect(center)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_panel = UIKit.panel(Color(0.026, 0.036, 0.053, 0.98), Color(0.34, 0.47, 0.62, 0.62), 10, 34, 26)
	_panel.custom_minimum_size = Vector2(1240, 940)
	center.add_child(_panel)
	var root := UIKit.vbox(12)
	_panel.add_child(root)
	var header := UIKit.hbox(14)
	header.add_child(UIKit.label("设置", 36, UIKit.TEXT, 800))
	header.add_child(UIKit.spacer(0, 0, true))
	header.add_child(UIKit.label("SETTINGS   /   PC", 15, Color(0.46, 0.6, 0.75), 600))
	_close_button = UIKit.button("返回   Esc", false, UIKit.FROST, 44, 18)
	_close_button.custom_minimum_size = Vector2(160, 44)
	_close_button.pressed.connect(_close_panel)
	header.add_child(_close_button)
	root.add_child(header)
	root.add_child(UIKit.divider())
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.custom_minimum_size = Vector2(0, 750)
	root.add_child(_scroll)
	var content := UIKit.vbox(16)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.custom_minimum_size = Vector2(1140, 0)
	_scroll.add_child(content)
	_build_audio(content)
	content.add_child(UIKit.divider())
	_build_visuals(content)
	content.add_child(UIKit.divider())
	_build_controls(content)
	content.add_child(UIKit.spacer(0, 12))
	_capture_hint = UIKit.label("", 16, UIKit.GOLD, 500)
	root.add_child(_capture_hint)
	root.add_child(UIKit.label("提示：Tab / 方向键 切换焦点，Enter 确认，Esc 返回。所有更改即时生效并自动保存。", 14, Color(0.48, 0.59, 0.71)))
	# Let Esc work while paused without requiring focus on any specific button.
	process_mode = Node.PROCESS_MODE_ALWAYS


func _section_title(text: String, sub: String = "") -> HBoxContainer:
	var h := UIKit.hbox(12)
	h.add_child(UIKit.label(text, 23, UIKit.TEXT, 700))
	if sub != "":
		var s := UIKit.label(sub, 14, Color(0.44, 0.56, 0.7), 600)
		s.size_flags_vertical = Control.SIZE_SHRINK_END
		h.add_child(s)
	return h


func _build_audio(content: VBoxContainer) -> void:
	content.add_child(_section_title("音频", "MIX   /   BGM · SFX · UI · AMBIENCE"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 30)
	grid.add_theme_constant_override("v_separation", 7)
	for item in AUDIO_ROWS:
		var key: String = item[0]
		var name: String = item[1]
		var cell := UIKit.hbox(12)
		cell.custom_minimum_size = Vector2(555, 34)
		var name_label := UIKit.label(name, 18, Color(0.82, 0.88, 0.95), 500)
		name_label.custom_minimum_size = Vector2(112, 0)
		cell.add_child(name_label)
		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.01
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.custom_minimum_size = Vector2(300, 24)
		slider.focus_mode = Control.FOCUS_ALL
		cell.add_child(slider)
		var val_label := UIKit.label("", 17, Color(0.67, 0.82, 0.96), 500)
		val_label.custom_minimum_size = Vector2(54, 0)
		val_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		cell.add_child(val_label)
		var tag := UIKit.label(str(item[2]), 12, Color(0.42, 0.52, 0.65), 500)
		tag.custom_minimum_size = Vector2(64, 0)
		cell.add_child(tag)
		slider.value_changed.connect(_on_slider_changed.bind(key, val_label))
		_sliders[key] = slider
		_slider_labels[key] = val_label
		grid.add_child(cell)
	content.add_child(grid)


func _on_slider_changed(value: float, key: String, val_label: Label) -> void:
	SaveManager.set_setting(key, value)
	val_label.text = "%d%%" % int(round(value * 100.0))


func _build_visuals(content: VBoxContainer) -> void:
	content.add_child(_section_title("画质与表现", "PC QUALITY   /   POST-PROCESS   /   ACCESSIBILITY"))
	# Quality preset row
	var qrow := UIKit.hbox(10)
	var qcaption := UIKit.label("画质预设", 18, Color(0.82, 0.88, 0.95), 600)
	qcaption.custom_minimum_size = Vector2(128, 0)
	qrow.add_child(qcaption)
	for qid in ["ultra", "high", "medium"]:
		var b := UIKit.button(str(GameConstants.QUALITY_INFO[qid]["name"]), false, UIKit.FROST, 42, 17)
		b.custom_minimum_size = Vector2(172, 42)
		b.pressed.connect(_on_quality_pressed.bind(qid))
		qrow.add_child(b)
		_quality_buttons[qid] = b
	qrow.add_child(UIKit.spacer(0, 0, true))
	content.add_child(qrow)
	_quality_desc = UIKit.label("", 15, Color(0.55, 0.67, 0.79), 400, true)
	content.add_child(_quality_desc)
	# Sliders: bloom & shake
	var sgrid := GridContainer.new()
	sgrid.columns = 2
	sgrid.add_theme_constant_override("h_separation", 30)
	sgrid.add_theme_constant_override("v_separation", 7)
	var bloom_cell := _make_slider_cell("辉光强度", "bloom", 0.0, 2.0, 0.05, false)
	sgrid.add_child(bloom_cell)
	var shake_cell := _make_slider_cell("屏幕震动", "screen_shake", 0.0, 1.5, 0.05, true)
	sgrid.add_child(shake_cell)
	content.add_child(sgrid)
	# Options grid
	var ogrid := GridContainer.new()
	ogrid.columns = 2
	ogrid.add_theme_constant_override("h_separation", 34)
	ogrid.add_theme_constant_override("v_separation", 8)
	ogrid.add_child(_make_toggle("漫画黑白冲击帧", "impact_frames", Color(0.84, 0.78, 1.0)))
	ogrid.add_child(_make_toggle("径向色散", "chromatic_enabled", UIKit.FROST))
	ogrid.add_child(_make_toggle("径向动态模糊", "radial_blur_enabled", UIKit.FROST))
	ogrid.add_child(_make_toggle("全屏显示", "fullscreen", Color(0.75, 0.86, 0.98)))
	ogrid.add_child(_make_toggle("显示真实判定范围（调试）", "show_hitboxes", UIKit.GOLD))
	content.add_child(ogrid)


func _make_slider_cell(title: String, key: String, minv: float, maxv: float, step: float, percent: bool) -> HBoxContainer:
	var cell := UIKit.hbox(12)
	cell.custom_minimum_size = Vector2(555, 34)
	var name_label := UIKit.label(title, 18, Color(0.82, 0.88, 0.95), 500)
	name_label.custom_minimum_size = Vector2(128, 0)
	cell.add_child(name_label)
	var slider := HSlider.new()
	slider.min_value = minv
	slider.max_value = maxv
	slider.step = step
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size = Vector2(300, 24)
	slider.focus_mode = Control.FOCUS_ALL
	cell.add_child(slider)
	var val_label := UIKit.label("", 17, Color(0.67, 0.82, 0.96), 500)
	val_label.custom_minimum_size = Vector2(76, 0)
	val_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cell.add_child(val_label)
	slider.value_changed.connect(_on_special_slider_changed.bind(key, val_label, percent))
	_sliders[key] = slider
	_slider_labels[key] = val_label
	return cell


func _on_special_slider_changed(value: float, key: String, val_label: Label, percent: bool) -> void:
	SaveManager.set_setting(key, value)
	val_label.text = _format_special(key, value, percent)


func _format_special(key: String, value: float, percent: bool) -> String:
	if key == "screen_shake":
		return "关闭" if value <= 0.001 else "%d%%" % int(round(value * 100.0))
	if key == "bloom":
		return "%d%%" % int(round(value * 100.0))
	return ("%d%%" % int(round(value * 100.0))) if percent else "%.1f" % value


func _make_toggle(title: String, key: String, accent: Color) -> HBoxContainer:
	var h := UIKit.hbox(10)
	h.custom_minimum_size = Vector2(555, 40)
	var l := UIKit.label(title, 18, Color(0.82, 0.88, 0.95), 500)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	var b := UIKit.button("", false, accent, 40, 17)
	b.custom_minimum_size = Vector2(128, 40)
	b.pressed.connect(_on_toggle_pressed.bind(key))
	h.add_child(b)
	_toggle_buttons[key] = b
	return h


func _on_toggle_pressed(key: String) -> void:
	var current: Variant = SaveManager.get_setting(key)
	if key == "impact_frames":
		var order := ["all", "ultimate", "off"]
		var idx := order.find(str(current))
		SaveManager.set_setting(key, order[(idx + 1) % order.size()])
	else:
		SaveManager.set_setting(key, not bool(current))
	AudioManager.play_ui("ui_click", -6.0)
	_sync_from_save()


func _impact_text(mode: String) -> String:
	match mode:
		"all":
			return "开启"
		"ultimate":
			return "仅大招"
		"off":
			return "关闭"
	return "开启"


func _on_quality_pressed(qid: String) -> void:
	SaveManager.set_setting("quality", qid)
	AudioManager.play_ui("ui_click", -5.0)
	_sync_from_save()


func _build_controls(content: VBoxContainer) -> void:
	content.add_child(_section_title("操作键位", "KEYBOARD (DEFAULT)   /   FULL REMAPPING"))
	var note := UIKit.label("默认纯键盘：方向键移动并转向 · A S D / F G H / Q W E R T Y 施放 12 个技能 · 空格闪避 · Enter 交互 · Esc 暂停。H 起大范围招式施放期间无敌（HUD 金盾标识）。点击「更改」后按下新按键（也支持鼠标键），冲突时自动交换。手柄固定映射：左摇杆移动 · A/X/Y/B / LB/RB / LT/RT / 十字键施放 12 技能 · L3 闪避 · Back 交互 · Start 暂停。",
		15, Color(0.54, 0.66, 0.79), 400, true)
	content.add_child(note)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 34)
	grid.add_theme_constant_override("v_separation", 5)
	for action in InputSetup.ACTIONS:
		var row := UIKit.hbox(9)
		row.custom_minimum_size = Vector2(550, 34)
		var name_label := UIKit.label(str(InputSetup.ACTION_LABELS[action]), 17, Color(0.8, 0.87, 0.94), 500)
		name_label.custom_minimum_size = Vector2(172, 0)
		row.add_child(name_label)
		var key_label := UIKit.label("", 16, UIKit.FROST.lerp(Color.WHITE, 0.25), 600)
		key_label.custom_minimum_size = Vector2(190, 0)
		key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(key_label)
		_key_labels[action] = key_label
		var change := UIKit.button("更改", false, UIKit.FROST, 32, 15)
		change.custom_minimum_size = Vector2(98, 32)
		change.pressed.connect(_begin_capture.bind(action, change))
		row.add_child(change)
		_bind_buttons[action] = change
		grid.add_child(row)
	content.add_child(grid)
	var bottom := UIKit.hbox(12)
	bottom.add_child(UIKit.spacer(0, 0, true))
	var reset := UIKit.button("恢复默认键位", false, UIKit.GOLD, 40, 17)
	reset.custom_minimum_size = Vector2(200, 40)
	reset.pressed.connect(_reset_bindings)
	bottom.add_child(reset)
	content.add_child(bottom)


func _begin_capture(action: String, btn: Button) -> void:
	_cancel_capture()
	_capture_action = action
	_capture_button = btn
	btn.text = "请按键…"
	_capture_hint.text = "正在为「%s」设置新按键：按下键盘按键（也支持鼠标键）。按 Esc 取消。" % InputSetup.ACTION_LABELS[action]
	_capture_hint.add_theme_color_override("font_color", UIKit.GOLD)


func _cancel_capture() -> void:
	if _capture_button != null and is_instance_valid(_capture_button):
		_capture_button.text = "更改"
	_capture_action = ""
	_capture_button = null
	if _capture_hint != null:
		_capture_hint.text = ""


func _reset_bindings() -> void:
	_cancel_capture()
	SaveManager.reset_bindings()
	_refresh_key_labels()
	AudioManager.play_ui("ui_confirm", -6.0)
	_capture_hint.text = "已恢复默认键位。"
	_capture_hint.add_theme_color_override("font_color", UIKit.OK)


func _refresh_key_labels() -> void:
	for action in _key_labels.keys():
		_key_labels[action].text = InputSetup.action_binding_text(action)


func _sync_from_save() -> void:
	for key in _sliders.keys():
		var slider: HSlider = _sliders[key]
		var value := float(SaveManager.get_setting(key))
		slider.set_value_no_signal(value)
		_slider_labels[key].text = _format_special(key, value, key != "screen_shake" and key != "bloom")
	for qid in _quality_buttons.keys():
		var b: Button = _quality_buttons[qid]
		var selected: bool = str(SaveManager.get_setting("quality")) == qid
		var accent: Color = UIKit.FROST
		_style_segment(b, selected, accent)
	var q: Dictionary = GameConstants.QUALITY_INFO[str(SaveManager.get_setting("quality"))]
	_quality_desc.text = "当前：%s   ·   持久贴花 %d   ·   动态光源上限 %d   ·   粒子预算 ×%.2f   ·   体积雾 %s   ·   SSIL %s   ·   实时阴影 %s\n「流畅」保留核心刀光 / 动态光 / 预警 / 冲击帧，仅关闭次级装饰粒子与环境细节。" % [
		str(q["name"]), int(q["decal_limit"]), int(q["light_limit"]), float(q["particle_scale"]),
		"开" if bool(q["fog"]) else "关", "开" if bool(q["ssil"]) else "关", "开" if bool(q["shadow"]) else "关"]
	for key in _toggle_buttons.keys():
		var b: Button = _toggle_buttons[key]
		if key == "impact_frames":
			var mode := str(SaveManager.get_setting(key))
			b.text = _impact_text(mode) + "  ◂"
			_style_segment(b, mode != "off", Color(0.82, 0.74, 1.0))
		else:
			var enabled := bool(SaveManager.get_setting(key))
			b.text = ("开启" if enabled else "关闭") + "  ◂"
			_style_segment(b, enabled, UIKit.FROST if key != "show_hitboxes" else UIKit.GOLD)
	_refresh_key_labels()


func _style_segment(b: Button, selected: bool, accent: Color) -> void:
	if selected:
		b.add_theme_stylebox_override("normal", UIKit.stylebox(Color(accent.r * 0.24, accent.g * 0.24, accent.b * 0.24, 0.96), Color(accent.r, accent.g, accent.b, 0.9), 1, 4, 8, 6))
		b.add_theme_stylebox_override("hover", UIKit.stylebox(Color(accent.r * 0.32, accent.g * 0.32, accent.b * 0.32, 0.98), Color(accent.r, accent.g, accent.b, 1.0), 1, 4, 8, 6))
		b.add_theme_color_override("font_color", Color(accent.r * 0.3 + 0.68, accent.g * 0.3 + 0.68, accent.b * 0.3 + 0.68))
	else:
		b.add_theme_stylebox_override("normal", UIKit.stylebox(Color(0.045, 0.06, 0.085, 0.86), Color(0.26, 0.36, 0.47, 0.45), 1, 4, 8, 6))
		b.add_theme_stylebox_override("hover", UIKit.stylebox(Color(0.075, 0.1, 0.14, 0.92), Color(0.4, 0.54, 0.68, 0.7), 1, 4, 8, 6))
		b.add_theme_color_override("font_color", Color(0.65, 0.75, 0.85))


func open() -> void:
	visible = true
	_cancel_capture()
	_capture_hint.text = ""
	_sync_from_save()
	_scroll.scroll_vertical = 0
	if not _opened_once:
		_opened_once = true
		SaveManager.bindings_changed.connect(_on_bindings_changed)
	_close_button.grab_focus.call_deferred()
	AudioManager.play_ui("ui_confirm", -8.0)


func _on_bindings_changed() -> void:
	_refresh_key_labels()


func _close_panel() -> void:
	_cancel_capture()
	visible = false
	closed.emit()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if _capture_action != "":
			_cancel_capture()
			_capture_hint.text = "已取消按键更改。"
			_capture_hint.add_theme_color_override("font_color", UIKit.DIM)
		else:
			_close_panel()
		get_viewport().set_input_as_handled()
		return
	if _capture_action != "" and event is InputEvent:
		var binding := InputSetup.binding_from_event(event)
		if binding.is_empty():
			return
		var action := _capture_action
		_capture_action = ""
		var btn := _capture_button
		_capture_button = null
		if btn != null and is_instance_valid(btn):
			btn.text = "更改"
		SaveManager.set_binding(action, binding)
		_refresh_key_labels()
		_capture_hint.text = "「%s」已绑定为 %s。" % [InputSetup.ACTION_LABELS[action], InputSetup.binding_text(binding)]
		_capture_hint.add_theme_color_override("font_color", UIKit.OK)
		AudioManager.play_ui("ui_confirm", -7.0)
		get_viewport().set_input_as_handled()

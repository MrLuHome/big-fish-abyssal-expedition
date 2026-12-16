class_name RewardPanel
extends Control
## Post-room three-choice boon selection. Every option describes a concrete
## behaviour change; clicking or pressing 1/2/3 picks it. The panel stays open
## until a choice (or the small skip) is made — combat stays blocked meanwhile.

signal chosen(buff_id: StringName, skipped: bool)

var _return_label: Label
var _choices: Array[BuffData] = []
var _chosen_guard := false
var _cards_box: HBoxContainer
var _subtitle: Label


func _ready() -> void:
	theme = UIKit.theme()
	UIKit.full_rect(self)
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()


func _build() -> void:
	add_child(UIKit.modal_scrim(0.77))
	var center := CenterContainer.new()
	UIKit.full_rect(center)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var wrap := UIKit.vbox(16)
	wrap.custom_minimum_size = Vector2(1560, 0)
	center.add_child(wrap)
	var head := UIKit.vbox(2)
	var kicker := UIKit.label("ABYSSAL ECHO   /   CHOOSE ONE", 15, Color(0.55, 0.76, 0.94), 600)
	kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_child(kicker)
	var title := UIKit.label("深渊回响 · 三选一", 44, Color(0.95, 0.98, 1.0), 800)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_child(title)
	_subtitle = UIKit.label("战斗的余韵凝成三项刻印。它应当改变你的打法，而不只是让数字变大。", 18,
		Color(0.62, 0.73, 0.86), 400)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_child(_subtitle)
	wrap.add_child(head)
	wrap.add_child(UIKit.spacer(0, 4))
	_cards_box = UIKit.hbox(22)
	_cards_box.alignment = BoxContainer.ALIGNMENT_CENTER
	wrap.add_child(_cards_box)
	var footer := UIKit.hbox(14)
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	var skip := UIKit.button("不取刻印  ·  回复 8 点生命", false, UIKit.DIM, 44, 17)
	skip.custom_minimum_size = Vector2(300, 44)
	skip.pressed.connect(func() -> void: _pick(&"", true))
	footer.add_child(skip)
	var hint := UIKit.label("按 1 / 2 / 3 也可以快速选择   ·   刻印在本局内持续生效", 15, Color(0.47, 0.59, 0.72), 400)
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	footer.add_child(hint)
	wrap.add_child(footer)


func open(choices: Array[BuffData]) -> void:
	_choices = choices
	_chosen_guard = false
	for child in _cards_box.get_children():
		_cards_box.remove_child(child)
		child.queue_free()
	var first_button: Button = null
	for i in choices.size():
		var card := _build_card(choices[i], i)
		_cards_box.add_child(card)
		if first_button == null:
			first_button = card.get_meta("choose_button")
	visible = true
	AudioManager.play_sfx("portal", -8.0, 0.9)
	if first_button != null:
		first_button.grab_focus.call_deferred()


func _build_card(buff: BuffData, index: int) -> PanelContainer:
	var accent := buff.accent
	var current := GameManager.buff_stacks(buff.id)
	var card := UIKit.panel(Color(0.028, 0.038, 0.056, 0.98), Color(accent.r, accent.g, accent.b, 0.45), 8, 30, 24)
	card.custom_minimum_size = Vector2(500, 472)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col := UIKit.vbox(9)
	card.add_child(col)
	# top row: number + icon + tag
	var top := UIKit.hbox(12)
	var num_chip := PanelContainer.new()
	num_chip.add_theme_stylebox_override("panel", UIKit.stylebox(Color(accent.r * 0.16, accent.g * 0.16, accent.b * 0.16, 0.95), Color(accent.r, accent.g, accent.b, 0.65), 1, 4, 10, 4))
	num_chip.add_child(UIKit.label(str(index + 1), 18, accent.lerp(Color.WHITE, 0.4), 700))
	num_chip.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top.add_child(num_chip)
	top.add_child(UIKit.icon(buff.icon_path, 78, accent.lerp(Color.WHITE, 0.35)))
	top.add_child(UIKit.spacer(0, 0, true))
	var tag := PanelContainer.new()
	tag.add_theme_stylebox_override("panel", UIKit.stylebox(Color(accent.r * 0.16, accent.g * 0.16, accent.b * 0.16, 0.9), Color(accent.r, accent.g, accent.b, 0.42), 1, 3, 12, 4))
	tag.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	tag.add_child(UIKit.label(buff.tag, 15, accent.lerp(Color.WHITE, 0.3), 600))
	top.add_child(tag)
	col.add_child(top)
	var name_l := UIKit.label(buff.display_name, 31, accent.lerp(Color.WHITE, 0.42), 800)
	col.add_child(name_l)
	var stack_text := "未持有  →  Lv.1" if current == 0 else "Lv.%d  →  Lv.%d" % [current, current + 1]
	var stack_l := UIKit.label(stack_text, 16, Color(0.62, 0.74, 0.86), 500)
	col.add_child(stack_l)
	col.add_child(UIKit.divider(Color(accent.r, accent.g, accent.b, 0.3)))
	col.add_child(UIKit.label("下一级效果", 14, Color(0.47, 0.6, 0.73), 600))
	var desc_l := UIKit.label(buff.description_for(current + 1), 20, Color(0.86, 0.92, 0.97), 400, true)
	desc_l.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(desc_l)
	var stack_bar := HBoxContainer.new()
	for s in buff.max_stacks:
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2((450.0 - float(buff.max_stacks - 1) * 6.0) / float(buff.max_stacks), 4)
		pip.color = accent if s <= current else Color(0.22, 0.3, 0.4, 0.8)
		stack_bar.add_child(pip)
		stack_bar.add_theme_constant_override("separation", 6)
	col.add_child(stack_bar)
	var btn := UIKit.button("选择此刻印   [%d]" % (index + 1), true, accent, 52, 21)
	btn.name = "ChooseButton%d" % (index + 1)
	btn.pressed.connect(func() -> void: _pick(buff.id, false))
	col.add_child(btn)
	card.set_meta("choose_button", btn)
	return card


func _pick(buff_id: StringName, skipped: bool) -> void:
	if not visible or _chosen_guard:
		return
	_chosen_guard = true
	AudioManager.play_ui("ui_confirm", -4.0)
	visible = false
	chosen.emit(buff_id, skipped)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key: int = int(event.keycode)
		if key >= KEY_1 and key <= KEY_9:
			var idx: int = key - int(KEY_1)
			if idx < _choices.size():
				_pick(_choices[idx].id, false)
				get_viewport().set_input_as_handled()

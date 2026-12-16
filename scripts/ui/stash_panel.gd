class_name StashPanel
extends Control
## Meta progression ("深渊刻印") shown from the main menu. Essence earned in
## runs buys persistent ranks that apply to every future run.

signal closed

var _panel: PanelContainer
var _essence_label: Label
var _cards_box: HBoxContainer
var _record_box: VBoxContainer
var _close_button: Button


func _ready() -> void:
	theme = UIKit.theme()
	UIKit.full_rect(self)
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(UIKit.modal_scrim(0.82))
	var center := CenterContainer.new()
	UIKit.full_rect(center)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_panel = UIKit.panel(Color(0.025, 0.035, 0.052, 0.98), Color(0.34, 0.47, 0.62, 0.62), 10, 36, 28)
	_panel.custom_minimum_size = Vector2(1320, 0)
	center.add_child(_panel)
	var col := UIKit.vbox(14)
	_panel.add_child(col)
	var header := UIKit.hbox(12)
	header.add_child(UIKit.label("深渊刻印", 40, UIKit.TEXT, 800))
	var sub := UIKit.label("永久成长  /  每次远征的收获都会保留", 17, Color(0.56, 0.69, 0.83), 500)
	sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(sub)
	header.add_child(UIKit.spacer(0, 0, true))
	header.add_child(UIKit.icon("res://art/ui/icon_coin.png", 28, UIKit.GOLD))
	_essence_label = UIKit.label("0", 26, UIKit.GOLD, 700)
	header.add_child(_essence_label)
	var ecap := UIKit.label("深渊精华", 15, Color(0.58, 0.68, 0.8), 400)
	ecap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(ecap)
	_close_button = UIKit.button("返回", false, UIKit.FROST, 44, 18)
	_close_button.custom_minimum_size = Vector2(120, 44)
	_close_button.pressed.connect(_close_panel)
	header.add_child(_close_button)
	col.add_child(header)
	col.add_child(UIKit.divider())
	col.add_child(UIKit.label("用精华点亮刻印，让下一次远征拥有更高的起点；它们不会替代你的操作。", 18, Color(0.68, 0.79, 0.9), 400))
	_cards_box = UIKit.hbox(18)
	col.add_child(_cards_box)
	_record_box = UIKit.vbox(5)
	col.add_child(_record_box)
	col.add_child(UIKit.divider())
	col.add_child(UIKit.label("Esc 返回主菜单   ·   精华为永久货币，购买刻印不会影响当前已开始的对局。", 14, Color(0.47, 0.59, 0.72), 400))


func open() -> void:
	visible = true
	_refresh()
	_close_button.grab_focus.call_deferred()
	AudioManager.play_ui("ui_confirm", -8.0)


func _refresh() -> void:
	_essence_label.text = str(int(SaveManager.meta_value("essence", 0)))
	for c in _cards_box.get_children():
		_cards_box.remove_child(c)
		c.queue_free()
	for key in SaveManager.UPGRADE_ORDER:
		_cards_box.add_child(_build_upgrade_card(key))
	for c in _record_box.get_children():
		_record_box.remove_child(c)
		c.queue_free()
	var runs := int(SaveManager.meta_value("runs", 0))
	var wins := int(SaveManager.meta_value("wins", 0))
	var best := float(SaveManager.meta_value("best_time", 0.0))
	var grade := str(SaveManager.meta_value("best_grade", ""))
	var text := "远征记录   ·   挑战 %d 次   ·   通关 %d 次   ·   累计击杀 %d" % [runs, wins, int(SaveManager.meta_value("total_kills", 0))]
	if best > 0.0:
		text += "   ·   最佳评级 %s   ·   最佳用时 %s" % [grade, GameConstants.format_time(best)]
	var rec := UIKit.label(text, 17, Color(0.66, 0.77, 0.89), 500)
	_record_box.add_child(rec)


func _build_upgrade_card(key: String) -> PanelContainer:
	var info: Dictionary = SaveManager.UPGRADES[key]
	var rank := int(SaveManager.meta_value(key, 0))
	var max_rank := int(info["max"])
	var cost := SaveManager.upgrade_cost(key)
	var can_buy := SaveManager.can_buy_upgrade(key)
	var maxed := rank >= max_rank
	var colors := {"vitality": Color(1.0, 0.55, 0.54), "might": Color(1.0, 0.72, 0.4), "fortitude": Color(0.58, 0.83, 1.0)}
	var icons := {"vitality": "res://art/ui/icon_heart.png", "might": "res://art/ui/icon_blade.png", "fortitude": "res://art/ui/icon_shield.png"}
	var accent: Color = colors.get(key, UIKit.FROST)
	var card := UIKit.panel(Color(0.032, 0.045, 0.064, 0.96), Color(accent.r, accent.g, accent.b, 0.42), 8, 26, 22)
	card.custom_minimum_size = Vector2(404, 0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col := UIKit.vbox(8)
	card.add_child(col)
	var top := UIKit.hbox(12)
	top.add_child(UIKit.icon(str(icons.get(key, "res://art/ui/icon_arrow.png")), 62, accent.lerp(Color.WHITE, 0.35)))
	var namebox := UIKit.vbox(0)
	var nl := UIKit.label(str(info["name"]), 27, accent.lerp(Color.WHITE, 0.4), 800)
	namebox.add_child(nl)
	namebox.add_child(UIKit.label("等级 %d / %d" % [rank, max_rank], 15, Color(0.62, 0.74, 0.86), 500))
	top.add_child(namebox)
	col.add_child(top)
	col.add_child(UIKit.label(str(info["description"]), 19, Color(0.84, 0.9, 0.96), 400, true))
	var pips := HBoxContainer.new()
	pips.add_theme_constant_override("separation", 6)
	for i in max_rank:
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(46, 5)
		pip.color = accent if i < rank else Color(0.19, 0.27, 0.37, 0.9)
		pips.add_child(pip)
	col.add_child(UIKit.spacer(0, 3))
	col.add_child(pips)
	col.add_child(UIKit.spacer(0, 4))
	var buy_row := UIKit.hbox(8)
	if maxed:
		var max_label := UIKit.label("已 达 满 级", 19, accent.lerp(Color.WHITE, 0.35), 700)
		max_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		max_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buy_row.add_child(max_label)
	else:
		var price := UIKit.hbox(5)
		price.add_child(UIKit.icon("res://art/ui/icon_coin.png", 22, UIKit.GOLD))
		price.add_child(UIKit.label(str(cost), 21, UIKit.GOLD if can_buy else Color(0.6, 0.56, 0.48), 700))
		price.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		buy_row.add_child(price)
		buy_row.add_child(UIKit.spacer(0, 0, true))
		var btn := UIKit.button("刻印强化", true, accent, 42, 18)
		btn.custom_minimum_size = Vector2(170, 42)
		btn.disabled = not can_buy
		btn.pressed.connect(_on_buy.bind(key))
		buy_row.add_child(btn)
	col.add_child(buy_row)
	return card


func _on_buy(key: String) -> void:
	if SaveManager.buy_upgrade(key):
		AudioManager.play_sfx("pickup", -3.0, 1.0)
		AudioManager.play_sfx("heal", -11.0, 0.9)
		if _essence_label != null:
			_refresh_keep_focus(key)
	else:
		AudioManager.play_ui("ui_hover", -8.0)


func _refresh_keep_focus(key: String) -> void:
	_refresh()
	# restore keyboard focus to the same upgrade's buy button if still available
	var index := SaveManager.UPGRADE_ORDER.find(key)
	if index >= 0 and index < _cards_box.get_child_count():
		var card := _cards_box.get_child(index)
		for child in card.find_children("*", "Button", true, false):
			if not (child as Button).disabled and (child as Button).is_visible_in_tree():
				(child as Button).grab_focus.call_deferred()
				return
	if _close_button != null:
		_close_button.grab_focus.call_deferred()


func _close_panel() -> void:
	visible = false
	closed.emit()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		_close_panel()
		get_viewport().set_input_as_handled()

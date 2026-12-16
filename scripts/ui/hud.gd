class_name Hud
extends Control
## Custom-drawn combat HUD anchored to a centered 16:9 safe rectangle so 21:9
## displays keep all information near the action, not at the far edges.
## Shows HP/shield, class/floor, boons, essence, timer, boss phases & poise,
## a twelve-skill keyboard hotbar (A S D / F G H / Q W E R T Y), cooldown masks
## + live key labels, ultimate charge, dodge availability, notices and banners.

signal pause_requested

const SKILL_SLOTS: Array[StringName] = [
	&"skill_1", &"skill_2", &"skill_3", &"skill_4", &"skill_5", &"skill_6",
	&"skill_7", &"skill_8", &"skill_9", &"skill_10", &"skill_11", &"skill_12",
]
const SKILL_ACTIONS: Array[String] = [
	"skill_1", "skill_2", "skill_3", "skill_4", "skill_5", "skill_6",
	"skill_7", "skill_8", "skill_9", "skill_10", "skill_11", "skill_12",
]
const TIER_GROUPS: Array[Dictionary] = [
	{"from": 0, "to": 3, "label": "初阶"},
	{"from": 3, "to": 6, "label": "进阶"},
	{"from": 6, "to": 9, "label": "高阶"},
	{"from": 9, "to": 11, "label": "禁式"},
	{"from": 11, "to": 12, "label": "终式 · 全屏"},
]
const SLOT_CENTER_SIZE := 64.0
const SLOT_GAP := 6.0
const DODGE_GAP := 18.0
const DODGE_COLOR := Color(0.62, 0.88, 1.0)

var _time := 0.0
var _pause_button: Button
var _style_cache: Dictionary = {}
var _tex_cache: Dictionary = {}
var _toasts: Array[Dictionary] = []
var _banner: Dictionary = {}
var _slot_feedback: Dictionary = {"slot": &"", "t": 0.0, "reason": ""}
var _skill_icons: Dictionary = {}
var _icons_for_class := ""
var _boss_bar_alpha := 0.0
var _last_boss: Node = null
var _boss_ghost_hp := 1.0
var _notice_title := ""
var _tutorial := 0.0
var _first_room_hint := true


func _ready() -> void:
	theme = UIKit.theme()
	UIKit.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_pause_button = Button.new()
	_pause_button.name = "PauseButton"
	_pause_button.focus_mode = Control.FOCUS_ALL
	_pause_button.tooltip_text = "暂停 / 设置 (Esc)"
	_pause_button.custom_minimum_size = Vector2(54, 54)
	_pause_button.size = Vector2(54, 54)
	_pause_button.icon = load("res://art/ui/icon_pause.png") if ResourceLoader.exists("res://art/ui/icon_pause.png") else null
	_pause_button.expand_icon = true
	_pause_button.add_theme_constant_override("icon_max_width", 26)
	_pause_button.add_theme_stylebox_override("normal", UIKit.stylebox(Color(0.04, 0.055, 0.08, 0.78), Color(0.3, 0.42, 0.56, 0.55), 1, 5, 8, 8))
	_pause_button.add_theme_stylebox_override("hover", UIKit.stylebox(Color(0.09, 0.13, 0.18, 0.94), Color(0.62, 0.84, 1.0, 0.8), 1, 5, 8, 8))
	_pause_button.add_theme_stylebox_override("pressed", UIKit.stylebox(Color(0.14, 0.2, 0.28, 0.96), Color(0.72, 0.9, 1.0, 0.9), 1, 5, 8, 8))
	_pause_button.add_theme_stylebox_override("focus", UIKit.stylebox(Color.TRANSPARENT, Color(0.86, 0.94, 1.0, 0.9), 2, 5, 8, 8))
	_pause_button.pressed.connect(func() -> void: pause_requested.emit())
	add_child(_pause_button)
	CombatFeedbackManager.cinematic_banner.connect(show_banner)
	GameManager.notice.connect(push_toast)
	SkillManager.cast_denied.connect(_on_cast_denied)
	GameManager.run_started.connect(_on_run_started)
	_skill_icons.clear()


func _on_run_started(_class_id: String) -> void:
	_skill_icons.clear()
	_icons_for_class = ""
	_toasts.clear()
	_banner = {}
	_boss_bar_alpha = 0.0
	_last_boss = null
	_boss_ghost_hp = 1.0
	_first_room_hint = true
	_slot_feedback = {"slot": &"", "t": 0.0, "reason": ""}


func set_hud_visible(show_it: bool) -> void:
	visible = show_it
	_pause_button.visible = show_it


func show_banner(title: String, subtitle: String, accent: Color = Color(0.55, 0.86, 1.0), duration: float = 2.0) -> void:
	_banner = {"title": title, "subtitle": subtitle, "color": accent, "t": 0.0, "duration": duration}


func push_toast(text: String, color: Color = Color(0.85, 0.92, 1.0)) -> void:
	# Ignore exact duplicate spam while the previous identical notice is fresh.
	for t in _toasts:
		if t["text"] == text and float(t["age"]) < 0.6:
			t["age"] = 0.0
			return
	_toasts.append({"text": text, "color": color, "age": 0.0, "duration": 2.5})
	while _toasts.size() > 4:
		_toasts.pop_front()


func _on_cast_denied(slot: StringName, reason: String) -> void:
	_slot_feedback = {"slot": slot, "t": 0.42, "reason": reason}
	AudioManager.play_ui("ui_hover", -14.0)


func _safe_rect() -> Rect2:
	var vp := get_viewport_rect().size
	var sw := minf(vp.x, vp.y * 16.0 / 9.0)
	var sh := sw * 9.0 / 16.0
	return Rect2((vp.x - sw) * 0.5, (vp.y - sh) * 0.5, sw, sh)


func _process(delta: float) -> void:
	_time += delta
	if not visible:
		return
	var sr := _safe_rect()
	_pause_button.position = Vector2(sr.position.x + sr.size.x - 84.0, sr.position.y + 26.0)
	_pause_button.focus_mode = Control.FOCUS_NONE if GameManager.input_blocked else Control.FOCUS_ALL
	for i in range(_toasts.size() - 1, -1, -1):
		_toasts[i]["age"] = float(_toasts[i]["age"]) + delta
		if float(_toasts[i]["age"]) >= float(_toasts[i]["duration"]):
			_toasts.remove_at(i)
	if not _banner.is_empty():
		_banner["t"] = float(_banner["t"]) + delta
		if float(_banner["t"]) >= float(_banner["duration"]) + 0.32:
			_banner = {}
	_slot_feedback["t"] = maxf(float(_slot_feedback["t"]) - delta, 0.0)
	if _first_room_hint and GameManager.is_running():
		_tutorial += delta
		if _tutorial > 9.0:
			_first_room_hint = false
	queue_redraw()


func _draw() -> void:
	if not GameManager.is_running() and GameManager.run_state != GameConstants.RunState.REWARD:
		return
	var sr := _safe_rect()
	var ox := sr.position.x
	var oy := sr.position.y
	var sw := sr.size.x
	var sh := sr.size.y
	_draw_status_card(ox, oy)
	_draw_buff_chips(ox, oy)
	_draw_top_right(ox, oy, sw)
	_draw_boss_bar(ox, oy, sw)
	_draw_banner(ox, oy, sw)
	_draw_portal_prompt(ox, oy, sw, sh)
	_draw_toasts(ox, oy, sh)
	_draw_controls_hint(ox, oy, sw, sh)
	_draw_skill_bar(ox, oy, sw, sh)


# ─── Drawing helpers ────────────────────────────────────────────────────────
func _box(rect: Rect2, fill: Color, border: Color = Color.TRANSPARENT, bw: int = 0, radius: int = 4) -> void:
	var key := "%s|%s|%d|%d" % [fill.to_html(true), border.to_html(true), bw, radius]
	var sb: StyleBoxFlat = _style_cache.get(key)
	if sb == null:
		if _style_cache.size() > 320:
			_style_cache.clear()
		sb = UIKit.stylebox(fill, border, bw, radius, 0.0, 0.0)
		_style_cache[key] = sb
	draw_style_box(sb, rect)


func _txt(text: String, x: float, baseline: float, size: int, color: Color, weight: int = 400,
		align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	draw_string(UIKit.font(weight), Vector2(x, baseline), text, align, width, size, color)


func _ctxt(text: String, center_x: float, baseline: float, size: int, color: Color, weight: int = 400, width: float = 400.0) -> void:
	draw_string(UIKit.font(weight), Vector2(center_x - width * 0.5, baseline), text, HORIZONTAL_ALIGNMENT_CENTER, width, size, color)


func _texture(path: String) -> Texture2D:
	if not _tex_cache.has(path):
		_tex_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _tex_cache[path]


func _draw_icon(path: String, rect: Rect2, tint: Color) -> void:
	var tex := _texture(path)
	if tex != null:
		draw_texture_rect(tex, rect, false, tint)


func _progress_bar(rect: Rect2, ratio: float, fill: Color, bg: Color = Color(0.02, 0.03, 0.045, 0.85),
		border: Color = Color(0.2, 0.3, 0.4, 0.55)) -> void:
	draw_rect(rect, bg, true)
	var clamped := clampf(ratio, 0.0, 1.0)
	if clamped > 0.001:
		var fr := Rect2(rect.position + Vector2(1, 1), Vector2(maxf((rect.size.x - 2.0) * clamped, 1.0), rect.size.y - 2.0))
		draw_rect(fr, fill, true)
		# subtle top highlight strip on the fill for a glassy PC look
		draw_rect(Rect2(fr.position, Vector2(fr.size.x, maxf(fr.size.y * 0.32, 1.0))), Color(1, 1, 1, 0.14), true)
	draw_rect(rect, border, false, 1.0)


func _pulse(rate: float = 3.0, lo: float = 0.65, hi: float = 1.0) -> float:
	return lerpf(lo, hi, 0.5 + 0.5 * sin(_time * rate))


# ─── Top-left status ────────────────────────────────────────────────────────
func _draw_status_card(ox: float, oy: float) -> void:
	var x := ox + 34.0
	var y := oy + 26.0
	var w := 462.0
	var h := 98.0
	var accent: Color = GameConstants.class_color(GameManager.class_id)
	var icon_path: String = GameConstants.CLASS_INFO[GameManager.class_id]["icon"]
	_box(Rect2(x, y, w, h), Color(0.022, 0.032, 0.048, 0.78), Color(0.26, 0.36, 0.49, 0.45), 1, 5)
	draw_rect(Rect2(x, y + 10, 3, h - 20), accent, true)
	# class emblem disc
	draw_circle(Vector2(x + 48, y + 49), 30.0, Color(accent.r * 0.13, accent.g * 0.13, accent.b * 0.16, 0.95))
	draw_arc(Vector2(x + 48, y + 49), 30.0, 0.0, TAU, 32, Color(accent.r, accent.g, accent.b, 0.55), 1.5, true)
	_draw_icon(icon_path, Rect2(x + 25, y + 26, 46, 46), accent.lerp(Color.WHITE, 0.35))
	var tx := x + 92.0
	var info: Dictionary = GameConstants.CLASS_INFO[GameManager.class_id]
	_txt(str(info["name"]), tx, y + 30, 23, accent.lerp(Color.WHITE, 0.38), 700)
	_txt("  /  第 %d 层  ·  %s" % [GameManager.room_index + 1, GameManager.get_room_def().get("name", "")], tx + 64, y + 29, 15,
		Color(0.62, 0.72, 0.84), 400)
	var hp_ratio := float(GameManager.hp) / maxf(float(GameManager.max_hp), 1.0)
	var hp_color := Color(0.77, 0.9, 0.97)
	if hp_ratio < 0.3:
		hp_color = UIKit.DANGER.lerp(Color.WHITE, _pulse(8.0) * 0.2)
	elif hp_ratio < 0.55:
		hp_color = Color(1.0, 0.75, 0.5)
	var bar_x := tx
	var bar_w := w - 92.0 - 24.0
	_progress_bar(Rect2(bar_x, y + 41, bar_w, 16), hp_ratio, hp_color, Color(0.015, 0.022, 0.032, 0.92))
	# shield overlay: thin ice-blue line across the hp bar top
	if GameManager.max_shield > 0 and GameManager.shield > 0:
		var sr := clampf(float(GameManager.shield) / float(GameManager.max_shield), 0.0, 1.0)
		_progress_bar(Rect2(bar_x, y + 61, bar_w, 4), sr, Color(0.62, 0.86, 1.0, 0.92), Color(0.02, 0.035, 0.05, 0.65), Color.TRANSPARENT)
	_txt("生命  %d / %d" % [GameManager.hp, GameManager.max_hp], bar_x, y + 86, 16, Color(0.86, 0.92, 0.98), 600)
	if GameManager.shield > 0:
		_txt("护盾  %d / %d" % [GameManager.shield, GameManager.max_shield], bar_x + 162, y + 86, 16, Color(0.62, 0.84, 1.0), 600)
	var hud_player := GameManager.player as Player
	var invincible_cast := (hud_player != null and hud_player.is_invincible()
		and hud_player.action_skill != null and hud_player.action_skill.grants_invincibility)
	# Facing compass: the chibi sprite is camera-facing (left/right mirrored),
	# so this keeps the arrow-key facing direction readable for all 8 directions.
	if hud_player != null:
		var cpos := Vector2(x + w - 32.0, y + 42.0)
		draw_circle(cpos, 20.0, Color(0.02, 0.03, 0.045, 0.92))
		draw_arc(cpos, 20.0, 0.0, TAU, 32, Color(accent.r, accent.g, accent.b, 0.58), 1.4, true)
		for k in 4:
			var ang := float(k) * PI * 0.5
			var dv := Vector2(cos(ang), sin(ang))
			draw_line(cpos + dv * 14.5, cpos + dv * 18.5, Color(0.55, 0.68, 0.8, 0.55), 1.3)
		var fd := Vector2(hud_player.aim_dir.x, hud_player.aim_dir.z)
		if fd.length_squared() > 0.001:
			fd = fd.normalized()
			var tip := cpos + fd * 13.0
			var perp := Vector2(-fd.y, fd.x)
			var base := cpos - fd * 4.0
			draw_colored_polygon(PackedVector2Array([tip, base + perp * 6.5, base - fd * 2.5, base - perp * 6.5]),
				accent.lerp(Color.WHITE, 0.35))
		draw_circle(cpos, 2.4, accent.lerp(Color.WHITE, 0.65))
	if invincible_cast:
		_txt("◆ 无敌施放中", x + w - 20, y + 86, 16,
			Color(1.0, 0.88, 0.52, _pulse(8.0, 0.72, 1.0)), 700, HORIZONTAL_ALIGNMENT_RIGHT, 150)
	elif hp_ratio < 0.3:
		_txt("生命垂危", x + w - 20, y + 86, 16, Color(1.0, 0.52, 0.44, _pulse(6.0, 0.5, 1.0)), 700, HORIZONTAL_ALIGNMENT_RIGHT, 110)


func _draw_buff_chips(ox: float, oy: float) -> void:
	var x := ox + 36.0
	var y := oy + 134.0
	var shown := 0
	for b in BuffLibrary.all():
		if not GameManager.has_buff(b.id):
			continue
		if shown >= 6:
			break
		var chip := Rect2(x + shown * 49.0, y, 41.0, 41.0)
		_box(chip, Color(0.03, 0.042, 0.06, 0.8), Color(b.accent.r, b.accent.g, b.accent.b, 0.42), 1, 6)
		_draw_icon(b.icon_path, Rect2(chip.position + Vector2(7, 6), Vector2(27, 27)), b.accent.lerp(Color.WHITE, 0.3))
		var stacks := GameManager.buff_stacks(b.id)
		_txt("×%d" % stacks, chip.position.x + 29, chip.position.y + 39, 14, Color(0.98, 0.96, 0.9), 700, HORIZONTAL_ALIGNMENT_RIGHT, 28)
		shown += 1


func _draw_top_right(ox: float, oy: float, sw: float) -> void:
	var right := ox + sw - 100.0
	var cy := oy + 62.0
	var essence := "%d" % GameManager.essence
	# timer
	_txt(GameConstants.format_time(GameManager.run_time), right - 110.0, cy, 22, Color(0.86, 0.92, 0.98), 600, HORIZONTAL_ALIGNMENT_RIGHT, 110)
	# essence pill group
	_draw_icon("res://art/ui/icon_coin.png", Rect2(right - 286.0, cy - 24.0, 28.0, 28.0), UIKit.GOLD)
	_txt(essence, right - 172.0, cy, 25, Color(1.0, 0.86, 0.56), 700, HORIZONTAL_ALIGNMENT_RIGHT, 82)
	var rooms: Array = GameConstants.ROOMS
	var progress_text := "房间  %d / %d" % [GameManager.room_index + 1, rooms.size()]
	_txt(progress_text, right - 110.0, oy + 92.0, 15, Color(0.6, 0.71, 0.84), 500, HORIZONTAL_ALIGNMENT_RIGHT, 110)
	_txt("远征  %s" % ("进行中" if GameManager.run_state == GameConstants.RunState.RUNNING else "结算中"), right - 260.0, oy + 92.0, 15, Color(0.5, 0.62, 0.75), 400, HORIZONTAL_ALIGNMENT_RIGHT, 130)


func _draw_boss_bar(ox: float, oy: float, sw: float) -> void:
	var boss: Node = GameManager.current_boss
	if boss == null or not is_instance_valid(boss) or not boss.is_alive() or not boss.is_inside_tree():
		_boss_bar_alpha = maxf(_boss_bar_alpha - 0.06, 0.0)
		_last_boss = null
		return
	_boss_bar_alpha = minf(_boss_bar_alpha + 0.05, 1.0)
	if _last_boss != boss:
		_last_boss = boss
		_boss_ghost_hp = float(boss.hp) / maxf(float(boss.max_hp), 1.0)
	var a := _boss_bar_alpha
	var ratio: float = clampf(float(boss.hp) / maxf(float(boss.max_hp), 1.0), 0.0, 1.0)
	_boss_ghost_hp = maxf(lerpf(_boss_ghost_hp, ratio, 0.035), ratio)
	var cx := ox + sw * 0.5
	var w := 780.0
	var x := cx - w * 0.5
	var y := oy + 38.0
	var accent: Color = boss.color
	# name (small caps style top line)
	_ctxt("深渊领主 · 巴洛尔" if not GameManager.current_room_boss == false else str(boss.display_name), cx, y + 2.0, 20,
		accent.lerp(Color.WHITE, 0.68) if boss.enemy_type == "boss" else Color(0.92, 0.94, 0.98), 700, 500)
	# phase pips right
	var max_phase: int = boss.get_max_phase() if boss.has_method("get_max_phase") else 1
	var phase: int = boss.get_phase() if boss.has_method("get_phase") else 1
	var pip_txt := "◆ ◆ ◆" if max_phase >= 3 else ""
	_txt("阶段 %d / %d" % [phase, max_phase], x + w, y + 2.0, 16, Color(0.86, 0.85, 0.9), 600, HORIZONTAL_ALIGNMENT_RIGHT, 170)
	# main bar
	var bar := Rect2(x, y + 14.0, w, 18.0)
	draw_rect(bar.grow(2.0), Color(0.016, 0.022, 0.032, 0.8 * a), true)
	_progress_bar(bar, _boss_ghost_hp, Color(1.0, 0.84, 0.78, 0.42 * a), Color(0.03, 0.035, 0.05, 0.85 * a), Color(0.34, 0.3, 0.34, 0.62 * a))
	_progress_bar(Rect2(x, y + 14.0, w, 18.0), ratio, Color(accent.r, accent.g * 0.52, accent.b * 0.56, a),
		Color(0.0, 0.0, 0.0, 0.0), Color(accent.r, accent.g, accent.b, 0.55 * a))
	# phase thresholds
	for th in [0.66, 0.33]:
		draw_line(Vector2(x + w * th, y + 14.0), Vector2(x + w * th, y + 32.0), Color(1.0, 0.92, 0.84, 0.55 * a), 1.5)
	# poise bar under main bar
	var poise_ratio: float = clampf(float(boss.poise) / maxf(float(boss.max_poise), 0.001), 0.0, 1.0)
	if not bool(boss._armored_broken):
		draw_rect(Rect2(x, y + 36.0, w, 4.0), Color(0.02, 0.03, 0.04, 0.6 * a), true)
		draw_rect(Rect2(x + 1, y + 37.0, maxf((w - 2.0) * poise_ratio, 1.0), 2.0), Color(1.0, 0.78, 0.44, 0.85 * a), true)
		_txt("韧性", x - 8.0, y + 40.0, 12, Color(0.78, 0.7, 0.62, 0.8 * a), 500, HORIZONTAL_ALIGNMENT_RIGHT, 54)
	else:
		_ctxt("破 防 · 把 握 输 出 窗 口", cx, y + 42.0, 14, Color(1.0, 0.86, 0.6, _pulse(7.0, 0.6, 1.0) * a), 700, 400)
	if boss.get("_phase_transitioning") == true or boss.get("_phase_invulnerable") == true:
		_ctxt("阶 段 转 换  ·  无 敌", cx, y + 67.0, 15, Color(0.96, 0.9, 0.98, 0.9 * a), 600, 460)


func _draw_banner(ox: float, oy: float, sw: float) -> void:
	if _banner.is_empty():
		return
	var t: float = _banner["t"]
	var dur: float = _banner["duration"]
	var a := 1.0
	if t < 0.18:
		a = clampf(t / 0.18, 0.0, 1.0)
	elif t > dur - 0.42:
		a = clampf((dur + 0.32 - t) / 0.5, 0.0, 1.0)
	var col: Color = _banner["color"]
	var c := clampf(t / 0.28, 0.0, 1.0)
	var slide := (1.0 - c * c * (3.0 - 2.0 * c)) * 22.0
	var cx := ox + sw * 0.5
	var top := oy + 158.0
	# soft horizontal glow band behind the title
	draw_rect(Rect2(ox + 260.0, top + 8.0, sw - 520.0, 116.0), Color(0.01, 0.014, 0.024, 0.42 * a), true)
	draw_line(Vector2(cx - 280.0, top + 10.0), Vector2(cx + 280.0, top + 10.0), Color(col.r, col.g, col.b, 0.42 * a), 1.0)
	_txt(str(_banner["subtitle"]).to_upper(), cx - 300.0, top + 35.0 - slide, 16, Color(col.r, col.g, col.b, 0.92 * a), 600, HORIZONTAL_ALIGNMENT_CENTER, 600.0)
	_ctxt(str(_banner["title"]), cx, top + 86.0 - slide, 51, Color(0.96, 0.98, 1.0, a), 800, 1100.0)
	draw_line(Vector2(cx - 96.0, top + 103.0), Vector2(cx - 18.0, top + 103.0), Color(col.r, col.g, col.b, 0.85 * a), 2.0)
	draw_line(Vector2(cx + 18.0, top + 103.0), Vector2(cx + 96.0, top + 103.0), Color(col.r, col.g, col.b, 0.85 * a), 2.0)
	draw_circle(Vector2(cx, top + 103.0), 3.0, Color(col.r, col.g, col.b, 0.9 * a))


func _draw_portal_prompt(ox: float, oy: float, sw: float, sh: float) -> void:
	var room := GameManager.current_room
	if room == null or not is_instance_valid(room) or not room.has_method("is_portal_ready"):
		return
	if not room.is_portal_ready():
		return
	var cx := ox + sw * 0.5
	if room.is_player_near_portal():
		var key := InputSetup.action_binding_text("interact")
		var text := "  %s  ·  进入下一层  " % key
		var w := 310.0
		var rect := Rect2(cx - w * 0.5, oy + 886.0, w, 42.0)
		_box(rect, Color(0.045, 0.07, 0.1, 0.92), Color(0.62, 0.86, 1.0, _pulse(4.0, 0.5, 0.95)), 1, 6)
		_ctxt(text, cx, rect.position.y + 28.0, 20, Color(0.9, 0.97, 1.0), 700, w)
	else:
		_ctxt("传送门已苏醒   ·   靠近后按  %s  深入下一层" % InputSetup.action_binding_text("interact"), cx, oy + 910.0, 16,
			Color(0.64, 0.8, 0.93, 0.82), 500, 620.0)


func _draw_controls_hint(ox: float, oy: float, sw: float, sh: float) -> void:
	## Keyboard-only controls refresher during the opening seconds of a run.
	if not _first_room_hint or GameManager.room_index != 0:
		return
	if GameManager.current_room == null or not is_instance_valid(GameManager.current_room):
		return
	var a := clampf((9.0 - _tutorial) / 1.5, 0.0, 1.0)
	if a <= 0.01:
		return
	var cx := ox + sw * 0.5
	var hy := oy + sh - 256.0
	_box(Rect2(cx - 466.0, hy - 27.0, 932.0, 60.0), Color(0.012, 0.018, 0.03, 0.54 * a),
		Color(0.3, 0.43, 0.58, 0.28 * a), 1, 5)
	_ctxt("↑ ↓ ← → 移动并转向  ·  A S D / F G H / Q W E R T Y 十二技能  ·  空格 闪避（可取消后摇）", cx, hy, 17,
		Color(0.76, 0.87, 0.97, 0.94 * a), 500, 920.0)
	_ctxt("初阶 → 终式  ·  Y 为充能 100 的全屏终式  ·  H 起大范围招式施放期间无敌  ·  极限闪避：慢动作 + 充能", cx, hy + 24.0, 15,
		Color(0.64, 0.78, 0.91, 0.8 * a), 400, 920.0)


func _draw_toasts(ox: float, oy: float, sh: float) -> void:
	if _toasts.is_empty():
		return
	var count := _toasts.size()
	for i in count:
		var t: Dictionary = _toasts[i]
		var age: float = t["age"]
		var dur: float = t["duration"]
		var a := 1.0
		if age < 0.14:
			a = clampf(age / 0.14, 0.0, 1.0)
		elif age > dur - 0.45:
			a = clampf((dur - age) / 0.45, 0.0, 1.0)
		if a <= 0.005:
			continue
		var size := 19
		var text: String = t["text"]
		var w := clampf(28.0 + float(text.length()) * 18.0, 120.0, 700.0)
		var x := ox + 38.0 - (1.0 - a) * 10.0
		var y := oy + 860.0 - float(count - 1 - i) * 40.0
		# soft backing so notices stay readable over any VFX
		_box(Rect2(x, y, w, 33.0), Color(0.012, 0.018, 0.03, 0.62 * a), Color(0.26, 0.36, 0.48, 0.22 * a), 1, 4)
		draw_rect(Rect2(x, y + 5.0, 2.5, 23.0), Color((t["color"] as Color).r, (t["color"] as Color).g, (t["color"] as Color).b, a), true)
		_txt(text, x + 13.0, y + 23.5, size, Color((t["color"] as Color).r, (t["color"] as Color).g, (t["color"] as Color).b, a), 500)


func _slot_icon_path(slot: StringName) -> String:
	if slot == &"dodge":
		return "res://art/ui/icon_dodge.png"
	var skill: SkillData = SkillManager.get_skill(slot)
	if skill != null and skill.icon_path != "":
		return skill.icon_path
	return "res://art/ui/skill_%s_1.png" % GameManager.class_id


func _draw_skill_bar(ox: float, oy: float, sw: float, sh: float) -> void:
	## One 12-slot row in the exact user-facing order A S D F G H Q W E R T Y,
	## grouped by tier labels (初阶 → 进阶 → 高阶 → 禁式 → 终式). The dodge slot
	## sits separately on the right. Key labels always read live bindings.
	var accent: Color = GameConstants.class_color(GameManager.class_id)
	var accent_soft: Color = GameConstants.class_accent(GameManager.class_id)
	var slot_w := SLOT_CENTER_SIZE
	var gap := SLOT_GAP
	var skills_w := float(SKILL_SLOTS.size()) * slot_w + float(SKILL_SLOTS.size() - 1) * gap
	var total_w := skills_w + DODGE_GAP + slot_w
	var x0 := ox + sw * 0.5 - total_w * 0.5
	var slot_y := oy + 980.0
	var key_y := oy + 973.0
	var header_y := oy + 952.0
	# backing strip
	var back := Rect2(x0 - 22.0, oy + 936.0, total_w + 44.0, 122.0)
	_box(back, Color(0.018, 0.026, 0.04, 0.68), Color(0.24, 0.34, 0.47, 0.38), 1, 8)
	draw_line(Vector2(back.position.x + 22.0, back.position.y), Vector2(back.position.x + 92.0, back.position.y),
		Color(accent.r, accent.g, accent.b, 0.7), 2.0)
	draw_line(Vector2(back.end.x - 92.0, back.position.y), Vector2(back.end.x - 22.0, back.position.y),
		Color(accent.r, accent.g, accent.b, 0.7), 2.0)
	# tier captions + group dividers
	for gi in TIER_GROUPS.size():
		var group: Dictionary = TIER_GROUPS[gi]
		var from_i := int(group["from"])
		var to_i := int(group["to"])
		var gx0 := x0 + float(from_i) * (slot_w + gap)
		var gx1 := x0 + float(to_i - 1) * (slot_w + gap) + slot_w
		var is_final := to_i == SKILL_SLOTS.size()
		var cap_col := accent_soft.lerp(Color.WHITE, 0.25) if is_final else Color(0.6, 0.72, 0.84, 0.88)
		_ctxt(str(group["label"]), (gx0 + gx1) * 0.5, header_y, 12, cap_col, 700 if is_final else 600, gx1 - gx0 + gap)
		if from_i > 0:
			var split_x := gx0 - gap * 0.5
			draw_line(Vector2(split_x, header_y - 11.0), Vector2(split_x, slot_y + slot_w - 7.0),
				Color(accent.r, accent.g, accent.b, 0.16), 1.0)
	var player: Player = GameManager.player as Player
	for i in SKILL_SLOTS.size():
		var slot: StringName = SKILL_SLOTS[i]
		var x := x0 + float(i) * (slot_w + gap)
		var rect := Rect2(x, slot_y, slot_w, slot_w)
		var key_text := InputSetup.action_binding_text(SKILL_ACTIONS[i])
		var is_ult := i == SKILL_SLOTS.size() - 1
		var skill: SkillData = SkillManager.get_skill(slot)
		var cd := SkillManager.get_cooldown_remaining(slot)
		var cd_ratio := SkillManager.get_cooldown_ratio(slot)
		var ready := cd <= 0.001
		if is_ult:
			ready = SkillManager.get_ultimate_ready()
		var tier_t := float(i) / float(maxi(SKILL_SLOTS.size() - 1, 1))
		var tint := accent.lerp(Color.WHITE, 0.4 + 0.28 * tier_t)
		var active_skill := player != null and skill != null and player.action_skill == skill
		var grants_invincible := skill != null and skill.grants_invincibility
		var invincible_now := active_skill and grants_invincible and player.is_invincible()
		var is_fed: bool = _slot_feedback["slot"] == slot and float(_slot_feedback["t"]) > 0.0
		var border := Color(accent.r, accent.g, accent.b, 0.45)
		var bg := Color(accent.r * 0.075 + 0.025, accent.g * 0.075 + 0.03, accent.b * 0.075 + 0.04, 0.9)
		if is_ult and SkillManager.get_ultimate_ready():
			var pul := _pulse(4.2, 0.72, 1.0)
			bg = Color(accent.r * 0.20 + 0.04, accent.g * 0.20 + 0.04, accent.b * 0.20 + 0.055, 0.95)
			border = Color(accent.r, accent.g, accent.b, 0.95 * pul)
		if active_skill:
			border = accent_soft.lerp(Color.WHITE, 0.45)
			bg = Color(accent.r * 0.18 + 0.03, accent.g * 0.18 + 0.03, accent.b * 0.18 + 0.04, 0.97)
		if invincible_now:
			border = Color(1.0, 0.86, 0.5, 0.72 + 0.28 * _pulse(13.0))
			bg = Color(0.24, 0.17, 0.055, 0.97)
		if is_fed:
			border = Color(1.0, 0.42, 0.35, 0.9 + 0.1 * _pulse(22.0))
			bg = Color(0.16, 0.05, 0.045, 0.92)
		_box(rect, bg, border, 2 if (is_ult and ready) or is_fed or active_skill else 1, 5)
		# icon
		var icon_tint := tint if ready else Color(tint.r, tint.g, tint.b, 0.36)
		var icon_path := _slot_icon_path(slot)
		_draw_icon(icon_path, Rect2(x + 11.0, slot_y + 11.0, 42.0, 42.0), icon_tint)
		# Golden shield pip = this large-area skill grants invincibility while cast.
		if grants_invincible:
			var sx := x + slot_w - 8.5
			var sy := slot_y + 9.0
			var shield_pts := PackedVector2Array([
				Vector2(sx, sy - 5.5), Vector2(sx + 4.6, sy - 3.2), Vector2(sx + 4.2, sy + 2.2),
				Vector2(sx, sy + 5.8), Vector2(sx - 4.2, sy + 2.2), Vector2(sx - 4.6, sy - 3.2),
			])
			draw_colored_polygon(shield_pts, Color(1.0, 0.85, 0.43, 0.94))
			draw_circle(Vector2(sx, sy + 0.5), 1.6, Color(0.2, 0.13, 0.03, 0.9))
		# key label above the slot (always reflects current bindings)
		_ctxt(key_text, x + slot_w * 0.5, key_y, 14, Color(0.76, 0.86, 0.97, 0.98) if ready else Color(0.52, 0.62, 0.73, 0.9), 700, slot_w + 18.0)
		# cooldown mask
		if is_ult:
			var charge := clampf(SkillManager.ult_charge / 100.0, 0.0, 1.0)
			if not SkillManager.get_ultimate_ready():
				draw_rect(Rect2(x + 2.0, slot_y + 2.0, slot_w - 4.0, slot_w - 4.0), Color(0.015, 0.022, 0.035, 0.62), true)
				draw_rect(Rect2(x + 7.0, slot_y + 53.0, slot_w - 14.0, 5.0), Color(0.02, 0.03, 0.045, 0.92), true)
				draw_rect(Rect2(x + 8.0, slot_y + 54.0, (slot_w - 16.0) * charge, 3.0), accent.lerp(Color.WHITE, 0.25), true)
				_ctxt("%d%%" % int(round(SkillManager.ult_charge)), x + slot_w * 0.5, slot_y + 47.0, 16, Color(0.94, 0.97, 1.0), 700, slot_w)
			else:
				_ctxt("就绪", x + slot_w * 0.5, slot_y + 55.0, 12, accent_soft.lerp(Color.WHITE, 0.3), 700, slot_w)
		elif cd > 0.0:
			# bottom-up mask + bright boundary, seconds in the center
			var mask_h := float(slot_w - 4) * clampf(cd_ratio, 0.0, 1.0)
			var top := slot_y + 2.0 + (float(slot_w - 4) - mask_h)
			draw_rect(Rect2(x + 2.0, top, slot_w - 4.0, mask_h), Color(0.012, 0.018, 0.03, 0.82), true)
			if mask_h > 0.7:
				draw_line(Vector2(x + 4.0, top), Vector2(x + slot_w - 4.0, top), Color(accent.r, accent.g, accent.b, 0.62), 1.5)
			_ctxt("%.1f" % cd, x + slot_w * 0.5, slot_y + 42.0, 21, Color(0.95, 0.97, 1.0), 700, slot_w)
		if invincible_now:
			# Replace the cooldown number with a bright, unmistakable state label.
			draw_rect(Rect2(x + 3.5, slot_y + 22.0, slot_w - 7.0, 28.0), Color(0.19, 0.12, 0.025, 0.90), true)
			_ctxt("无敌", x + slot_w * 0.5, slot_y + 43.0, 18, Color(1.0, 0.93, 0.68), 800, slot_w)
	# dodge slot on the right, visually separated from the twelve skills
	var dx := x0 + skills_w + DODGE_GAP
	var drect := Rect2(dx, slot_y, slot_w, slot_w)
	var dcd := 0.0
	if player != null:
		dcd = player.dodge_cd_remaining
	var d_ratio := clampf(dcd / maxf(GameManager.dodge_cooldown, 0.01), 0.0, 1.0)
	var d_ready := dcd <= 0.001
	_box(drect, Color(0.04, 0.07, 0.105, 0.92), Color(0.5, 0.74, 0.95, 0.62 if d_ready else 0.32), 2 if d_ready else 1, 5)
	_draw_icon(_slot_icon_path(&"dodge"), Rect2(dx + 11.0, slot_y + 11.0, 42.0, 42.0),
		Color(0.77, 0.92, 1.0) if d_ready else Color(0.48, 0.62, 0.74, 0.55))
	_ctxt("闪避", dx + slot_w * 0.5, header_y, 12, Color(0.64, 0.83, 0.98, 0.9), 600, slot_w + 18.0)
	_ctxt(InputSetup.action_binding_text("dodge"), dx + slot_w * 0.5, key_y, 14, Color(0.78, 0.9, 1.0, 0.98) if d_ready else Color(0.52, 0.63, 0.74, 0.9), 700, slot_w + 18.0)
	if dcd > 0.0:
		var dh := float(slot_w - 4) * d_ratio
		draw_rect(Rect2(dx + 2.0, slot_y + 2.0 + (float(slot_w - 4) - dh), slot_w - 4.0, dh), Color(0.012, 0.018, 0.03, 0.76), true)
		_ctxt("%.1f" % dcd, dx + slot_w * 0.5, slot_y + 42.0, 21, Color(0.95, 0.97, 1.0), 700, slot_w)
	else:
		_ctxt("READY", dx + slot_w * 0.5, slot_y + 55.0, 11, Color(0.65, 0.87, 1.0, 0.9), 600, slot_w)
	# denied reason drawn above the bar centre (brief, non-blocking)
	if float(_slot_feedback["t"]) > 0.0 and str(_slot_feedback["reason"]) != "":
		var reason := str(_slot_feedback["reason"])
		var w2 := 260.0
		var rect2 := Rect2(ox + sw * 0.5 - w2 * 0.5, oy + 904.0, w2, 30.0)
		_box(rect2, Color(0.07, 0.03, 0.03, 0.84), Color(1.0, 0.48, 0.4, 0.55), 1, 4)
		_ctxt(reason, ox + sw * 0.5, oy + 926.0, 16, Color(1.0, 0.7, 0.62), 500, w2)

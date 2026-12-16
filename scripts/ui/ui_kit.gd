class_name UIKit
extends RefCounted
## Shared fonts, theme, and small Control factory helpers. All UI is built in
## code so every screen uses the same palette and keyboard focus rules.

const INK := Color(0.035, 0.045, 0.06)
const TEXT := Color(0.9, 0.94, 0.98)
const DIM := Color(0.56, 0.65, 0.75)
const GOLD := Color(1.0, 0.8, 0.48)
const DANGER := Color(1.0, 0.42, 0.35)
const OK := Color(0.52, 0.92, 0.78)
const FROST := Color(0.55, 0.86, 1.0)
const VIOLET := Color(0.78, 0.68, 1.0)

static var _fonts: Dictionary = {}
static var _theme: Theme


static func font(weight: int = 400) -> SystemFont:
	if not _fonts.has(weight):
		var f := SystemFont.new()
		f.font_names = PackedStringArray([
			"PingFang SC", "Hiragino Sans GB", "Heiti SC", "Noto Sans CJK SC",
			"Microsoft YaHei", "WenQuanYi Micro Hei", "sans-serif",
		])
		f.font_weight = weight
		f.allow_system_fallback = true
		_fonts[weight] = f
	return _fonts[weight]


static func stylebox(bg: Color, border: Color = Color.TRANSPARENT, border_w: int = 0,
		radius: int = 4, pad_h: float = 12.0, pad_v: float = 8.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.border_width_left = border_w
	s.border_width_top = border_w
	s.border_width_right = border_w
	s.border_width_bottom = border_w
	s.corner_radius_top_left = radius
	s.corner_radius_top_right = radius
	s.corner_radius_bottom_left = radius
	s.corner_radius_bottom_right = radius
	s.content_margin_left = pad_h
	s.content_margin_right = pad_h
	s.content_margin_top = pad_v
	s.content_margin_bottom = pad_v
	return s


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = font(400)
	t.default_font_size = 19
	# Buttons: slim dark glass, accent focus ring, generous focus for keyboard.
	var normal := stylebox(Color(0.055, 0.075, 0.105, 0.92), Color(0.27, 0.37, 0.49, 0.55), 1, 3, 20, 10)
	var hover := stylebox(Color(0.085, 0.125, 0.175, 0.97), Color(0.62, 0.82, 1.0, 0.8), 1, 3, 20, 10)
	var pressed := stylebox(Color(0.11, 0.18, 0.25, 0.98), Color(0.8, 0.92, 1.0, 0.95), 1, 3, 20, 10)
	var disabled := stylebox(Color(0.04, 0.05, 0.065, 0.7), Color(0.2, 0.24, 0.3, 0.4), 1, 3, 20, 10)
	var focus := stylebox(Color(0.0, 0.0, 0.0, 0.0), Color(0.86, 0.94, 1.0, 0.95), 2, 3, 20, 10)
	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("disabled", "Button", disabled)
	t.set_stylebox("focus", "Button", focus)
	t.set_font("font", "Button", font(600))
	t.set_font_size("font_size", "Button", 20)
	t.set_color("font_color", "Button", Color(0.87, 0.93, 0.99))
	t.set_color("font_hover_color", "Button", Color(1, 1, 1))
	t.set_color("font_pressed_color", "Button", Color(1, 1, 1))
	t.set_color("font_focus_color", "Button", Color(1, 1, 1))
	t.set_color("font_disabled_color", "Button", Color(0.42, 0.48, 0.55))
	t.set_constant("outline_size", "Button", 0)
	# Labels
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.45))
	t.set_constant("shadow_offset_x", "Label", 1)
	t.set_constant("shadow_offset_y", "Label", 2)
	t.set_constant("line_spacing", "Label", 5)
	# HSlider (volume / bloom / shake)
	t.set_stylebox("slider", "HSlider", stylebox(Color(0.1, 0.14, 0.19, 0.95), Color(0.3, 0.4, 0.5, 0.4), 1, 3, 0, 3))
	t.set_stylebox("grabber_area", "HSlider", stylebox(Color(0.45, 0.75, 1.0, 0.9), Color.TRANSPARENT, 0, 3, 0, 3))
	t.set_stylebox("grabber_area_highlight", "HSlider", stylebox(Color(0.55, 0.85, 1.0, 1.0), Color.TRANSPARENT, 0, 3, 0, 3))
	# Scrollbars (settings / stash)
	t.set_stylebox("scroll", "VScrollBar", stylebox(Color(0.05, 0.07, 0.1, 0.5), Color.TRANSPARENT, 0, 3, 0, 2))
	t.set_stylebox("grabber", "VScrollBar", stylebox(Color(0.34, 0.47, 0.61, 0.8), Color.TRANSPARENT, 0, 3, 0, 2))
	t.set_stylebox("grabber_highlight", "VScrollBar", stylebox(Color(0.5, 0.68, 0.86, 0.9), Color.TRANSPARENT, 0, 3, 0, 2))
	t.set_stylebox("grabber_pressed", "VScrollBar", stylebox(Color(0.65, 0.82, 1.0, 1.0), Color.TRANSPARENT, 0, 3, 0, 2))
	_theme = t
	return t


static func label(text: String, size: int = 20, color: Color = TEXT, weight: int = 400,
		wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(weight))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func button(text: String, primary: bool = false, accent: Color = FROST,
		min_height: float = 48.0, font_size: int = 21) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, min_height)
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_font_override("font", font(600))
	if primary:
		b.add_theme_stylebox_override("normal", stylebox(Color(accent.r * 0.22, accent.g * 0.26, accent.b * 0.32, 0.95), Color(accent.r, accent.g, accent.b, 0.85), 1, 4, 22, 12))
		b.add_theme_stylebox_override("hover", stylebox(Color(accent.r * 0.34, accent.g * 0.4, accent.b * 0.48, 0.98), Color(accent.r, accent.g, accent.b, 1.0), 2, 4, 22, 12))
		b.add_theme_stylebox_override("pressed", stylebox(Color(accent.r * 0.42, accent.g * 0.5, accent.b * 0.58, 1.0), Color(1, 1, 1, 0.95), 1, 4, 22, 12))
		b.add_theme_stylebox_override("focus", stylebox(Color(0, 0, 0, 0), Color(0.96, 0.98, 1.0, 0.95), 2, 4, 22, 12))
		b.add_theme_color_override("font_color", Color(accent.r * 0.65 + 0.32, accent.g * 0.65 + 0.32, accent.b * 0.65 + 0.32))
		b.add_theme_color_override("font_hover_color", Color.WHITE)
		b.add_theme_color_override("font_focus_color", Color.WHITE)
	b.mouse_entered.connect(func() -> void: AudioManager.play_ui("ui_hover", -14.0))
	b.pressed.connect(func() -> void: AudioManager.play_ui("ui_click", -6.0))
	return b


static func panel(bg: Color = Color(0.028, 0.04, 0.058, 0.92), border: Color = Color(0.26, 0.36, 0.48, 0.55),
		radius: int = 8, pad_h: float = 28.0, pad_v: float = 24.0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", stylebox(bg, border, 1, radius, pad_h, pad_v))
	return p


static func margin(child: Control, l: int = 24, t: int = 20, r: int = 24, b: int = 20) -> MarginContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", l)
	m.add_theme_constant_override("margin_top", t)
	m.add_theme_constant_override("margin_right", r)
	m.add_theme_constant_override("margin_bottom", b)
	if child != null:
		m.add_child(child)
	return m


static func vbox(separation: int = 12) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", separation)
	return v


static func hbox(separation: int = 12) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", separation)
	return h


static func icon(path: String, size: float = 44.0, tint: Color = Color.WHITE) -> TextureRect:
	var tr := TextureRect.new()
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(size, size)
	tr.modulate = tint
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(path):
		tr.texture = load(path)
	return tr


static func divider(color: Color = Color(0.26, 0.36, 0.48, 0.45), thickness: int = 1) -> ColorRect:
	var c := ColorRect.new()
	c.color = color
	c.custom_minimum_size = Vector2(0, thickness)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func spacer(width: float = 0.0, height: float = 0.0, expand: bool = false) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(width, height)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if expand:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


static func full_rect(c: Control) -> void:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.offset_left = 0
	c.offset_top = 0
	c.offset_right = 0
	c.offset_bottom = 0


static func modal_scrim(alpha: float = 0.78, tint: Color = Color(0.004, 0.006, 0.014)) -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(tint.r, tint.g, tint.b, alpha)
	r.mouse_filter = Control.MOUSE_FILTER_STOP
	full_rect(r)
	return r


static func key_chip(key: String, accent: Color = FROST) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", stylebox(Color(0.09, 0.125, 0.17, 0.92), Color(accent.r, accent.g, accent.b, 0.55), 1, 3, 9, 3))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := label(key, 15, accent.lerp(Color.WHITE, 0.2), 600)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	return p


static func bullet_lines(lines: Array) -> VBoxContainer:
	var v := vbox(7)
	for item in lines:
		var h := hbox(10)
		var dot := label("◆", 10, item[1] if item.size() > 1 else GOLD, 400)
		dot.custom_minimum_size = Vector2(18, 0)
		h.add_child(dot)
		var text: String = item[0]
		var l := label(text, 18, Color(0.78, 0.85, 0.93), 400, true)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(h)
	return v

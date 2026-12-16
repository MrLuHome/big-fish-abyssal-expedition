class_name GameColor
extends RefCounted
## UI/semantic palette helpers. Keeps hud, menus and afterimage colours aligned.

const INK := Color(0.035, 0.045, 0.06)
const INK_DEEP := Color(0.012, 0.016, 0.024)
const PANEL := Color(0.028, 0.038, 0.055, 0.9)
const PANEL_LIGHT := Color(0.06, 0.08, 0.115, 0.9)
const LINE := Color(0.25, 0.36, 0.48, 0.55)
const TEXT := Color(0.9, 0.94, 0.98)
const TEXT_DIM := Color(0.56, 0.64, 0.72)
const GOLD := Color(1.0, 0.8, 0.48)
const FROST := Color(0.55, 0.86, 1.0)
const DANGER := Color(1.0, 0.42, 0.35)
const OK := Color(0.52, 0.92, 0.78)
const VIOLET := Color(0.78, 0.68, 1.0)


static func dodge_color() -> Color:
	return Color(0.62, 0.85, 1.0)


static func class_color(class_id: String) -> Color:
	return GameConstants.class_color(class_id)

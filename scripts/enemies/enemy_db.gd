class_name EnemyDB
extends RefCounted
## Enemy archetype table. Runtime tuning lives here, visuals in EnemyRig, AI in
## Enemy / Boss. Room index scales health and damage modestly.

const TYPES: Dictionary = {
	"melee": {
		"name": "游魂", "title": "深渊游魂", "hp": 68.0, "speed": 3.5, "radius": 0.55, "hit_height": 1.02,
		"head_height": 2.12, "essence": 8, "color": Color(0.72, 0.52, 1.0), "accent": Color(0.9, 0.82, 1.0),
		"poise": 24.0, "armor": false, "windup": 0.52, "damage": 11.0, "range": 3.0, "angle": 100.0,
		"attack_interval": Vector2(0.85, 1.55), "recover": 0.46, "break_stun": 0.36,
	},
	"ranged": {
		"name": "咒眼", "title": "虚瞳咒者", "hp": 52.0, "speed": 2.85, "radius": 0.52, "hit_height": 1.04,
		"head_height": 2.22, "essence": 10, "color": Color(1.0, 0.45, 0.28), "accent": Color(1.0, 0.8, 0.58),
		"poise": 20.0, "armor": false, "windup": 0.78, "damage": 9.0, "preferred_min": 5.2, "preferred_max": 8.6,
		"attack_interval": Vector2(1.9, 3.0), "recover": 0.5, "break_stun": 0.34,
	},
	"heavy": {
		"name": "玄铁重卫", "title": "玄铁重卫", "hp": 172.0, "speed": 2.05, "radius": 0.86, "hit_height": 1.3,
		"head_height": 2.78, "essence": 20, "color": Color(1.0, 0.52, 0.24), "accent": Color(1.0, 0.82, 0.58),
		"poise": 92.0, "armor": true, "windup": 0.9, "damage": 21.0, "range": 3.75, "angle": 110.0,
		"attack_interval": Vector2(1.5, 2.3), "recover": 0.75, "break_stun": 1.2,
	},
	"elite": {
		"name": "深渊祭司", "title": "祭坛守卫 · 噬光祭司", "hp": 255.0, "speed": 2.95, "radius": 0.76, "hit_height": 1.28,
		"head_height": 2.78, "essence": 35, "color": Color(0.82, 0.42, 1.0), "accent": Color(1.0, 0.72, 0.96),
		"poise": 112.0, "armor": true, "windup": 0.72, "damage": 17.0, "range": 3.8, "angle": 120.0,
		"attack_interval": Vector2(1.05, 1.75), "recover": 0.55, "break_stun": 1.35,
	},
	"boss": {
		"name": "深渊领主·巴洛尔", "title": "深渊领主 · 巴洛尔", "hp": 1480.0, "speed": 2.3, "radius": 1.3, "hit_height": 1.72,
		"head_height": 4.15, "essence": 120, "color": Color(1.0, 0.31, 0.3), "accent": Color(1.0, 0.78, 0.62),
		"poise": 210.0, "armor": true, "windup": 0.72, "damage": 20.0, "range": 4.9, "angle": 105.0,
		"attack_interval": Vector2(1.2, 1.8), "recover": 0.65, "break_stun": 1.35,
	},
}


static func get_def(type: String) -> Dictionary:
	return TYPES.get(type, TYPES["melee"]).duplicate(true)


static func scaled_def(type: String, room_index: int) -> Dictionary:
	var def := get_def(type)
	var hp_scale := 1.0 + float(room_index) * 0.085
	var dmg_scale := 1.0 + float(room_index) * 0.045
	def["hp"] = float(def["hp"]) * hp_scale
	def["poise"] = float(def["poise"]) * (1.0 + float(room_index) * 0.03)
	def["damage"] = float(def["damage"]) * dmg_scale
	return def

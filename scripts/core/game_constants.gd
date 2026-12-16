class_name GameConstants
extends RefCounted
## Shared enums, labels, and visual tier data. Keeping these in one place makes
## combat feedback and UI agree on what each hit level means.

enum HitLevel { LIGHT = 0, HEAVY = 1, BREAK = 2, KILL = 3, FINISHER = 4 }
enum PlayerState { IDLE, MOVE, ACTION, DODGE, HITSTUN, DEAD }
enum RunState { MENU, RUNNING, REWARD, BETWEEN, GAME_OVER, VICTORY }

const HIT_LEVEL_NAMES: Array[String] = ["轻击", "重击", "破防", "击杀", "终结"]
const HIT_LEVEL_COLORS: Array[Color] = [
	Color(0.82, 0.94, 1.0),
	Color(1.0, 0.82, 0.42),
	Color(1.0, 0.48, 0.34),
	Color(1.0, 0.93, 0.7),
	Color(1.0, 0.98, 0.92),
]
const STATE_NAMES: Array[String] = ["IDLE", "MOVE", "ACTION", "DODGE", "HITSTUN", "DEAD"]

## Hitstop duration in real seconds. Tiered so light strings stay crisp while
## break / finisher hits land with weight.
const HITSTOP_DURATION: Array[float] = [0.014, 0.05, 0.082, 0.035, 0.11]
const HITSTOP_PRIORITY: Array[int] = [1, 2, 3, 2, 4]
const CAMERA_SHAKE: Array[float] = [0.06, 0.2, 0.34, 0.15, 0.55]
const CHROMATIC: Array[float] = [0.0, 0.55, 0.75, 0.25, 1.0]
const DISTORTION: Array[float] = [0.0, 0.25, 0.35, 0.15, 0.6]

const CLASS_ORDER: Array[String] = ["sword", "gun", "fist"]

const CLASS_INFO: Dictionary = {
	"sword": {
		"name": "剑士",
		"subtitle": "苍白炽蓝 · 空间裂隙",
		"role": "近战 / 爆发 / 位移",
		"description": "干脆迅猛的大幅斩击。以丝带刀光、墨黑刃边与延迟裂隙主宰战场节奏。",
		"color": Color(0.47, 0.86, 1.0),
		"accent": Color(0.84, 0.97, 1.0),
		"dark": Color(0.05, 0.15, 0.22),
		"icon": "res://art/ui/icon_blade.png",
		"passive": "剑心：连段收尾范围更大，重击可快速削韧",
		"moves": ["三段横斩", "裂空上挑", "瞬影突进", "旋风剑舞", "震地裂斩", "万剑归宗"],
		"keys": ["左键", "右键", "Q", "E", "Shift", "R"],
	},
	"gun": {
		"name": "神枪手",
		"subtitle": "炽金钨丝 · 烈焰橙",
		"role": "远程 / 穿透 / 范围",
		"description": "灵活连射与重型火力交织。瞄准线、曳光弹、弹壳与热浪让每次开火都有回响。",
		"color": Color(1.0, 0.69, 0.28),
		"accent": Color(1.0, 0.91, 0.68),
		"dark": Color(0.22, 0.12, 0.04),
		"icon": "res://art/ui/icon_gun.png",
		"passive": "枪斗术：暴击率额外 +4%，以密集火力与距离掌控战机",
		"moves": ["疾风连射", "磁轨贯穿", "战术滑铲", "高爆集束", "火箭重炮", "苍穹轰炸"],
		"keys": ["左键", "右键", "Q", "E", "Shift", "R"],
	},
	"fist": {
		"name": "格斗家",
		"subtitle": "熔岩赤橙 · 音爆紫白",
		"role": "贴身 / 控制 / 浮空",
		"description": "拳风撕裂空气，音爆环与熔岩裂地近在咫尺。以控制与爆发压制敌群。",
		"color": Color(1.0, 0.42, 0.22),
		"accent": Color(0.84, 0.72, 1.0),
		"dark": Color(0.24, 0.07, 0.04),
		"icon": "res://art/ui/icon_fist.png",
		"passive": "震劲：重击与升龙类招式对破防条造成额外削韧",
		"moves": ["连环重拳", "升龙破空", "彗星冲拳", "飓风扫堂", "崩山震地", "陨星天降"],
		"keys": ["左键", "右键", "Q", "E", "Shift", "R"],
	},
}

const ROOMS: Array[Dictionary] = [
	{
		"id": "ember_hall",
		"name": "余烬前厅",
		"subtitle": "第一层 · 普通战斗房",
		"kind": "combat",
		"boss": false,
		"music": "battle_theme",
		"accent": Color(0.42, 0.8, 1.0),
		"intro": "清理前厅的深渊游魂",
		"enemies": [
			{"type": "melee", "count": 4},
			{"type": "ranged", "count": 2},
		],
	},
	{
		"id": "broken_corridor",
		"name": "断桥回廊",
		"subtitle": "第二层 · 普通战斗房",
		"kind": "combat",
		"boss": false,
		"music": "battle_theme",
		"accent": Color(0.58, 0.74, 1.0),
		"intro": "重甲与游魂堵住了去路",
		"enemies": [
			{"type": "melee", "count": 5},
			{"type": "ranged", "count": 2},
			{"type": "heavy", "count": 1},
		],
	},
	{
		"id": "warden_altar",
		"name": "祭坛守卫",
		"subtitle": "第三层 · 精英房",
		"kind": "elite",
		"boss": false,
		"music": "battle_theme",
		"accent": Color(0.86, 0.55, 1.0),
		"intro": "精英守卫正在唤醒深渊",
		"enemies": [
			{"type": "elite", "count": 2},
			{"type": "melee", "count": 2},
			{"type": "ranged", "count": 1},
		],
	},
	{
		"id": "balor_throne",
		"name": "深渊王座",
		"subtitle": "最终层 · 深渊领主",
		"kind": "boss",
		"boss": true,
		"music": "boss_theme",
		"accent": Color(1.0, 0.4, 0.38),
		"intro": "深渊领主·巴洛尔",
		"enemies": [
			{"type": "boss", "count": 1},
		],
	},
]

const QUALITY_INFO: Dictionary = {
	"ultra": {"name": "极致", "decal_limit": 80, "light_limit": 16, "particle_scale": 1.35, "fog": true, "ssil": true, "ssao": true, "shadow": true},
	"high": {"name": "高（推荐）", "decal_limit": 48, "light_limit": 16, "particle_scale": 1.0, "fog": true, "ssil": false, "ssao": true, "shadow": true},
	"medium": {"name": "流畅", "decal_limit": 24, "light_limit": 12, "particle_scale": 0.65, "fog": false, "ssil": false, "ssao": false, "shadow": false},
}

const ROOM_HALF_EXTENTS := Vector2(12.5, 8.5)


static func class_color(class_id: String) -> Color:
	if CLASS_INFO.has(class_id):
		return CLASS_INFO[class_id]["color"]
	return Color(0.65, 0.88, 1.0)


static func class_accent(class_id: String) -> Color:
	if CLASS_INFO.has(class_id):
		return CLASS_INFO[class_id]["accent"]
	return Color(0.9, 0.97, 1.0)


static func clamp_to_arena(p: Vector3, margin: float = 0.6) -> Vector3:
	return Vector3(
		clampf(p.x, -ROOM_HALF_EXTENTS.x + margin, ROOM_HALF_EXTENTS.x - margin),
		p.y,
		clampf(p.z, -ROOM_HALF_EXTENTS.y + margin, ROOM_HALF_EXTENTS.y - margin)
	)


static func format_time(seconds: float) -> String:
	var s := maxi(int(floor(seconds)), 0)
	return "%02d:%02d" % [s / 60, s % 60]


static func grade_for(victory: bool, time_sec: float, hits_taken: int, perfect_dodges: int) -> String:
	if not victory:
		return "C"
	var score := 100
	score -= int(maxf(time_sec - 300.0, 0.0) / 12.0)
	score -= hits_taken * 4
	score += perfect_dodges * 3
	if score >= 88:
		return "S"
	if score >= 72:
		return "A"
	if score >= 54:
		return "B"
	return "C"

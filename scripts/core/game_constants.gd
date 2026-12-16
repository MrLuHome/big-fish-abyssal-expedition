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
		"name": "霜鳍剑客",
		"subtitle": "DeepSeek 大肥鱼 · 鲸鱼女仆 / 蓝白女仆装 / 霜刃长剑",
		"role": "剑士 · 近战 / 位移 / 剑阵",
		"description": "蓝色长发、白色蕾丝发饰与蓝色蝴蝶结的 DeepSeek 鲸鱼女仆，手持霜刃长剑。潮刃起手，霜轮回旋，十二式逐阶绽放——最后一式「万剑归宗」让整片战场化作鲸落星海。",
		"color": Color(0.47, 0.86, 1.0),
		"accent": Color(0.84, 0.97, 1.0),
		"dark": Color(0.05, 0.15, 0.22),
		"icon": "res://art/ui/icon_blade.png",
		"passive": "浪客身法：闪避冷却 −0.10 秒。以潮刃、位移与层层展开的剑阵主宰节奏。",
		"outfit": "蓝白女仆装 · 蓝色蝴蝶结 · 霜刃长剑",
		"moves": ["潮刃·起势", "潮刃·回锋", "潮刃·终式", "裂空上挑", "瞬影突进", "旋风剑舞",
			"震地裂斩", "霜轮乱舞", "星潮裂隙", "千刃潮生", "沧溟剑域", "万剑归宗"],
		"keys": ["A", "S", "D", "F", "G", "H", "Q", "W", "E", "R", "T", "Y"],
	},
	"gun": {
		"name": "星炮枪手",
		"subtitle": "DeepSeek 大肥鱼 · 鲸鱼女仆 / 黄铜护目镜 / 星环双炮",
		"role": "枪手 · 远程 / 穿透 / 弹幕",
		"description": "把蝴蝶结与围裙鲸鱼换成琥珀金的鲸鱼女仆：头顶黄铜护目镜，双手星环双炮，身后琥珀围巾飘起。从泡泡速射一路升级到轨道齐射，终式「苍穹轰炸」以全屏弹雨覆盖深渊。",
		"color": Color(1.0, 0.69, 0.28),
		"accent": Color(1.0, 0.91, 0.68),
		"dark": Color(0.22, 0.12, 0.04),
		"icon": "res://art/ui/icon_gun.png",
		"passive": "星炮校准：暴击率 +4%。以高密度弹幕、鱼雷和轨道光柱掌控距离。",
		"outfit": "琥珀蝴蝶结 · 黄铜护目镜 · 星环双炮",
		"moves": ["疾风连射·单发", "疾风连射·双发", "疾风连射·爆射", "磁轨贯穿", "战术滑铲", "高爆集束",
			"火箭重炮", "回旋鱼雷", "星环弹幕", "轨道齐射", "天基炮阵", "苍穹轰炸"],
		"keys": ["A", "S", "D", "F", "G", "H", "Q", "W", "E", "R", "T", "Y"],
	},
	"fist": {
		"name": "熔岩拳手",
		"subtitle": "DeepSeek 大肥鱼 · 鲸鱼女仆 / 赤焰蝴蝶结 / 重拳套",
		"role": "拳手 · 近身 / 控制 / 浮空",
		"description": "将蝴蝶结与围裙鲸鱼燃成赤焰色的鲸鱼女仆，一对熔岩重拳套几乎比脑袋还大。从刺拳、上勾到鲸尾回旋与天地熔炉，终式「陨星天降」将整座深渊砸成熔岩。",
		"color": Color(1.0, 0.42, 0.22),
		"accent": Color(0.84, 0.72, 1.0),
		"dark": Color(0.24, 0.07, 0.04),
		"icon": "res://art/ui/icon_fist.png",
		"passive": "熔岩体魄：受到的伤害 −6%；带「重击」标签的招式削韧额外 +15%。",
		"outfit": "赤焰蝴蝶结 · 熔岩重拳套 · 鲸尾",
		"moves": ["连环重拳·刺拳", "连环重拳·摆拳", "连环重拳·崩拳", "升龙破空", "彗星冲拳", "飓风扫堂",
			"崩山震地", "怒涛连打", "鲸尾回旋", "怒海崩拳", "天地熔炉", "陨星天降"],
		"keys": ["A", "S", "D", "F", "G", "H", "Q", "W", "E", "R", "T", "Y"],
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

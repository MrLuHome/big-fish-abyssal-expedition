class_name BuffLibrary
extends RefCounted
## Static, cached database of Roguelite boons. Descriptions are explicit about
## trigger conditions and actual effects; behavioural hooks live in Player,
## AttackResolver and CombatFeedbackManager.

static var _cache: Array[BuffData] = []
static var _by_id: Dictionary = {}

const CORE_BEHAVIOURAL: Array[StringName] = [
	&"blade_resonance", &"armor_break", &"ember_echo", &"dodge_counter",
	&"chain_bounce", &"shock_after", &"abyss_drain", &"cooldown_backflow",
]


static func _add(def: Dictionary) -> void:
	var b := BuffData.new()
	b.id = StringName(def["id"])
	b.display_name = def["name"]
	b.description = def["description"]
	b.upgraded_description = def.get("upgraded", def["description"])
	b.max_stacks = def.get("max", 2)
	b.rarity = def.get("rarity", 1)
	b.accent = def.get("accent", Color(0.55, 0.85, 1.0))
	b.icon_path = def.get("icon", "res://art/ui/icon_arrow.png")
	b.tag = def.get("tag", "战斗")
	b.weight = def.get("weight", 1.0)
	_cache.append(b)
	_by_id[b.id] = b


static func _ensure() -> void:
	if not _cache.is_empty():
		return
	_add({"id": "blade_resonance", "name": "锋刃共鸣", "tag": "连段",
		"description": "每第三次「初阶」技能（A/S/D）命中，追加一道穿透剑气，造成 55% 攻击力的伤害。",
		"upgraded": "每第三次「初阶」技能命中，追加一道更宽、伤害 80% 的穿透剑气，并额外削韧。",
		"accent": Color(0.5, 0.88, 1.0), "icon": "res://art/ui/skill_sword_1.png"})
	_add({"id": "armor_break", "name": "破甲冲击", "tag": "重击",
		"description": "带「重击」标签技能的削韧 +45%，命中后使目标 4 秒内受到的伤害 +15%。",
		"upgraded": "「重击」技能削韧 +80%，命中后使目标 5 秒内受到的伤害 +25%。",
		"accent": Color(1.0, 0.78, 0.45), "icon": "res://art/ui/icon_shield.png"})
	_add({"id": "ember_echo", "name": "余烬回响", "tag": "爆炸",
		"description": "爆炸类技能留下持续 3 秒的燃烧区，每 0.5 秒造成小范围伤害。",
		"upgraded": "爆炸类技能留下持续 4.5 秒的燃烧区，范围 +35%，每跳伤害提高。",
		"accent": Color(1.0, 0.55, 0.25), "icon": "res://art/ui/skill_fist_5.png", "max": 2})
	_add({"id": "dodge_counter", "name": "闪避反击", "tag": "闪避",
		"description": "极限闪避强化的下一击伤害 +45%，并立刻缩减其余技能 1.5 秒冷却。",
		"upgraded": "极限闪避强化的下一击伤害 +80%，并立刻缩减其余技能 2.5 秒冷却。",
		"accent": Color(0.8, 0.72, 1.0), "icon": "res://art/ui/icon_dodge.png"})
	_add({"id": "chain_bounce", "name": "连锁弹射", "tag": "远程",
		"description": "枪手非初阶技能命中后，会弹射至 2 个附近敌人，造成 50% 伤害。",
		"upgraded": "枪手高阶技能命中后，会弹射至 3 个附近敌人，造成 65% 伤害，并附加灼热。",
		"accent": Color(1.0, 0.74, 0.34), "icon": "res://art/ui/skill_gun_1.png"})
	_add({"id": "shock_after", "name": "震荡余波", "tag": "重击",
		"description": "「重击」技能命中 0.35 秒后，在落点生成范围 3 米的二次冲击波，造成 55% 伤害。",
		"upgraded": "二次冲击波范围 3.7 米、伤害 80%，并击飞命中的敌人。",
		"accent": Color(0.85, 0.7, 1.0), "icon": "res://art/ui/skill_fist_4.png"})
	_add({"id": "abyss_drain", "name": "深渊汲取", "tag": "生存",
		"description": "每次击杀回复 5 点生命。对 Boss 无效，不会超过生命上限。",
		"upgraded": "每次击杀回复 9 点生命。", "accent": Color(0.95, 0.55, 0.55),
		"icon": "res://art/ui/icon_heart.png"})
	_add({"id": "cooldown_backflow", "name": "冷却回流", "tag": "冷却",
		"description": "击杀敌人时，随机缩减一个冷却中的主动技能 2.0 秒剩余冷却。",
		"upgraded": "击杀敌人时，随机缩减一个冷却中的主动技能 3.5 秒剩余冷却，大招充能 +2。",
		"accent": Color(0.55, 0.92, 0.86), "icon": "res://art/ui/icon_gear.png"})
	_add({"id": "fury", "name": "战意沸腾", "tag": "通用", "rarity": 2,
		"description": "全部伤害 +12%，暴击率 +5%。", "upgraded": "全部伤害 +24%，暴击率 +10%。",
		"accent": Color(1.0, 0.47, 0.42), "icon": "res://art/ui/icon_blade.png", "weight": 0.55})
	_add({"id": "ward", "name": "壁垒铭文", "tag": "生存", "rarity": 2,
		"description": "获得的护盾 +30%，受到的伤害 -6%。", "upgraded": "获得的护盾 +60%，受到的伤害 -12%。",
		"accent": Color(0.65, 0.84, 1.0), "icon": "res://art/ui/icon_shield.png", "weight": 0.65})
	_add({"id": "greed", "name": "深渊贪婪", "tag": "收益", "rarity": 2,
		"description": "本局获得的深渊精华 +25%。", "upgraded": "本局获得的深渊精华 +50%。",
		"accent": Color(1.0, 0.85, 0.55), "icon": "res://art/ui/icon_coin.png", "weight": 0.55})
	_add({"id": "coolant", "name": "静滞回路", "tag": "冷却", "rarity": 2,
		"description": "所有主动技能冷却时间 -10%。", "upgraded": "所有主动技能冷却时间 -20%。",
		"accent": Color(0.58, 0.9, 1.0), "icon": "res://art/ui/skill_gun_2.png", "weight": 0.6})
	_add({"id": "lightfoot", "name": "轻装疾行", "tag": "身法", "rarity": 2,
		"description": "移动速度 +8%，闪避距离 +8%，闪避冷却 -0.10 秒。",
		"upgraded": "移动速度 +16%，闪避距离 +16%，闪避冷却 -0.20 秒。",
		"accent": Color(0.76, 0.92, 1.0), "icon": "res://art/ui/icon_dodge.png", "weight": 0.55})


static func all() -> Array[BuffData]:
	_ensure()
	return _cache


static func get_by_id(buff_id: StringName) -> BuffData:
	_ensure()
	return _by_id.get(buff_id, null)


static func max_stacks(buff_id: StringName) -> int:
	var b := get_by_id(buff_id)
	return b.max_stacks if b != null else 1


static func roll_choices(offered_count: int = 3) -> Array[BuffData]:
	## Guarantee at least two behaviour-changing options when available, then
	## fill with weighted picks. Never offer a fully stacked boon.
	_ensure()
	var rng := GameManager.rng
	var pool: Array[BuffData] = []
	for b in _cache:
		if GameManager.buff_stacks(b.id) < b.max_stacks:
			pool.append(b)
	var result: Array[BuffData] = []
	var core_pool: Array[BuffData] = []
	for b in pool:
		if CORE_BEHAVIOURAL.has(b.id):
			core_pool.append(b)
	for i in mini(2, mini(offered_count, core_pool.size())):
		var pick := core_pool[rng.randi_range(0, core_pool.size() - 1)]
		result.append(pick)
		core_pool.erase(pick)
		pool.erase(pick)
	while result.size() < offered_count and not pool.is_empty():
		var total := 0.0
		for b in pool:
			total += b.weight
		var roll := rng.randf() * total
		var chosen: BuffData = pool[pool.size() - 1]
		for b in pool:
			roll -= b.weight
			if roll <= 0.0:
				chosen = b
				break
		result.append(chosen)
		pool.erase(chosen)
	return result

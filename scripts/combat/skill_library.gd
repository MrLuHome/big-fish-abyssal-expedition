class_name SkillLibrary
extends RefCounted
## Data-driven definitions for all 36 player skills: three classes × 12 slots.
## Slot order is also the escalation order:
##   1-3 A/S/D 初阶 · 4-6 F/G/H 进阶 · 7-9 Q/W/E 高阶
##   10-11 R/T 禁式 · 12 Y 终式（全屏大招）
## Runtime behaviour is implemented by AttackResolver, SkillFX and FishRig;
## this file only owns numbers, hit windows and intent tags.

static var _cache: Array[SkillData] = []
static var _by_slot: Dictionary = {}  # class_id -> slot(StringName) -> SkillData

const LIGHT := GameConstants.HitLevel.LIGHT
const HEAVY := GameConstants.HitLevel.HEAVY
const BREAK := GameConstants.HitLevel.BREAK
const FINISHER := GameConstants.HitLevel.FINISHER


static func _base(id: String, cls: String, slot: String, title: String, desc: String,
		icon: String, cooldown: float, cast: float, active: float, recovery: float) -> SkillData:
	var s := SkillData.new()
	s.id = StringName(id)
	s.class_id = StringName(cls)
	s.slot = StringName(slot)
	s.display_name = title
	s.description = desc
	s.icon_path = "res://art/ui/" + icon + ".png"
	s.cooldown = cooldown
	s.cast_time = cast
	s.active_time = active
	s.recovery_time = recovery
	s.vfx_color = GameConstants.class_color(cls)
	s.vfx_accent = GameConstants.class_accent(cls)
	s.dodge_cancel_from = cast + active * 0.55
	s.sfx_impact = &"hit_light_1"
	s.sfx_tail = &"tail_hit"
	s.light_energy = 1.26
	s.light_radius = 4.6
	if slot in ["skill_1", "skill_2", "skill_3"]:
		s.tags.append(&"basic")
	return s


static func _hit(s: SkillData, h: Dictionary) -> void:
	s.hits.append(h)


static func _ev(s: SkillData, time: float, fx: StringName, args: Dictionary = {}) -> void:
	s.events.append({"time": time, "fx": fx, "args": args})


static func _tags(s: SkillData, tags: Array) -> void:
	for t in tags:
		s.tags.append(StringName(t))


static func _h(level: int, damage: float, h: Dictionary) -> Dictionary:
	var d := {
		"level": level, "damage": damage, "knockback": 2.0, "launch": 0.0,
		"pull": 0.0, "hitstun": 0.15, "poise": 10.0,
	}
	for k in h.keys():
		d[k] = h[k]
	return d


static func _build() -> void:
	if not _cache.is_empty():
		return
	_build_sword()
	_build_gun()
	_build_fist()
	for s in _cache:
		if not _by_slot.has(s.class_id):
			_by_slot[s.class_id] = {}
		_by_slot[s.class_id][s.slot] = s
		# H..Y are the large-area / high-tier skills. Casting any of them makes
		# the fish fully invulnerable for the entire action (see Player.is_invincible).
		if s.skill_number() >= 6:
			s.grants_invincibility = true
			if not s.tags.has(&"invincible"):
				s.tags.append(&"invincible")
			if not s.description.begins_with("【无敌】"):
				s.description = "【无敌】" + s.description


# ─── 霜鳍剑客 · sword ─────────────────────────────────────────────────────────
static func _build_sword() -> void:
	var cls := "sword"
	var s := _base("sword_basic_1", cls, "skill_1", "潮刃 · 起势", "按下面朝方向挥出迅捷潮刃。初阶三式冷却短、前摇小，是衔接十二式的基础。",
		"skill_sword_1", 0.65, 0.065, 0.085, 0.17)
	s.animation = &"swipe"
	s.sfx_cast = &"swing_light_1"
	s.sfx_impact = &"hit_light_1"
	_hit(s, _h(LIGHT, 16.0, {"time": 0.075, "shape": "cone", "range": 3.3, "angle": 130.0,
		"knockback": 2.0, "hitstun": 0.16, "poise": 10.0}))
	_ev(s, 0.025, &"sword_arc", {"radius": 3.25, "width": 0.95, "angle": 138.0, "tilt": -0.32, "mirror": true})
	_ev(s, 0.06, &"light_flash", {"radius": 3.0, "energy": 2.4})
	_ev(s, 0.06, &"sfx", {"name": "swing_light_1"})
	_cache.append(s)

	s = _base("sword_basic_2", cls, "skill_2", "潮刃 · 回锋", "反手回斩，比「起势」更宽；用来补足空档，为高阶剑式续上节奏。",
		"skill_sword_1", 0.90, 0.07, 0.09, 0.18)
	s.animation = &"swipe"
	s.sfx_cast = &"swing_light_2"
	s.sfx_impact = &"hit_light_2"
	_hit(s, _h(LIGHT, 19.0, {"time": 0.08, "shape": "cone", "range": 3.5, "angle": 140.0,
		"knockback": 2.5, "hitstun": 0.18, "poise": 14.0}))
	_ev(s, 0.025, &"sword_arc", {"radius": 3.5, "width": 1.0, "angle": 150.0, "tilt": 0.25, "mirror": false})
	_ev(s, 0.06, &"light_flash", {"radius": 3.0, "energy": 2.0})
	_ev(s, 0.06, &"sfx", {"name": "swing_light_2"})
	_cache.append(s)

	s = _base("sword_basic_3", cls, "skill_3", "潮刃 · 终式", "旋身大范围横斩，范围更宽、削韧更高，并带轻微空气折射与弹地火花。",
		"skill_sword_1", 1.60, 0.13, 0.17, 0.27)
	s.animation = &"spin"
	s.sfx_cast = &"swing_heavy"
	s.sfx_impact = &"hit_heavy_1"
	s.camera_impact = 0.12
	s.chromatic = 0.22
	s.distortion = 0.18
	s.light_energy = 1.9
	_hit(s, _h(HEAVY, 35.0, {"time": 0.145, "shape": "cone", "range": 4.1, "angle": 175.0,
		"knockback": 4.6, "hitstun": 0.28, "poise": 30.0}))
	_ev(s, 0.04, &"sword_arc", {"radius": 4.1, "width": 1.5, "angle": 230.0, "tilt": 0.1, "mirror": false, "big": true})
	_ev(s, 0.09, &"light_flash", {"radius": 4.0, "energy": 3.2})
	_ev(s, 0.09, &"sfx", {"name": "swing_heavy"})
	_ev(s, 0.14, &"heat", {"strength": 0.18})
	_cache.append(s)

	s = _base("sword_heavy", cls, "skill_4", "裂空上挑", "蓄力后向上斩裂地面，强削韧并使敌人浮空。命中触发短促冲击帧。",
		"skill_sword_2", 2.5, 0.40, 0.22, 0.30)
	s.animation = &"uppercut"
	s.tags.assign([&"heavy", &"melee", &"launcher", &"poised"])
	s.super_armor = true
	s.dodge_cancel_from = 0.72
	s.sfx_cast = &"cast_charge"
	s.sfx_impact = &"hit_heavy_2"
	s.camera_impact = 0.26
	s.impact_frames = 2
	s.chromatic = 0.38
	s.distortion = 0.42
	s.light_energy = 2.4
	s.light_radius = 6.0
	_hit(s, _h(BREAK, 48.0, {"time": 0.43, "shape": "cone", "range": 3.3, "angle": 104.0, "impact_frames": 2,
		"knockback": 3.0, "launch": 5.4, "hitstun": 0.36, "poise": 60.0, "decal": "crack_blue", "decal_at": "hit"}))
	_ev(s, 0.02, &"charge_aura", {"duration": 0.34, "radius": 1.3})
	_ev(s, 0.37, &"sword_arc", {"radius": 3.3, "width": 1.15, "angle": 105.0, "tilt": -1.18, "mirror": false, "vertical": true})
	_ev(s, 0.38, &"light_flash", {"radius": 4.2, "energy": 4.0})
	_ev(s, 0.38, &"sfx", {"name": "skill_sword_wave", "pitch": 0.94})
	_cache.append(s)

	s = _base("sword_skill_1", cls, "skill_5", "瞬影突进", "化作三道残影穿越战场，沿途斩击；0.25 秒后裂隙延迟爆裂。",
		"skill_sword_3", 4.3, 0.04, 0.32, 0.22)
	s.animation = &"dash"
	s.tags.assign([&"dash", &"melee", &"mobility"])
	s.special = &"dash"
	s.dodge_cancel_from = 0.30
	s.sfx_cast = &"dash"
	s.sfx_impact = &"hit_heavy_1"
	s.light_energy = 2.3
	s.distortion = 0.28
	s.hits.append(_h(HEAVY, 28.0, {"time": 0.11, "shape": "circle", "range": 2.9, "center": "caster",
		"knockback": 2.0, "hitstun": 0.24, "poise": 24.0, "dash_hit": true}))
	s.hits.append(_h(HEAVY, 34.0, {"time": 0.47, "shape": "delay_circle", "radius": 3.5, "delay": 0.25,
		"at": "endpoint", "knockback": 3.8, "hitstun": 0.28, "poise": 26.0, "decal": "crack_blue",
		"distortion": 0.35, "sfx": "skill_sword_wave", "fx": "rift"}))
	_ev(s, 0.0, &"dash_ghosts", {"count": 3, "color": s.vfx_color})
	_ev(s, 0.035, &"slash_line", {"length": 6.0, "width": 0.24, "duration": 0.45})
	_ev(s, 0.035, &"sfx", {"name": "skill_sword_wave", "pitch": 1.2})
	_cache.append(s)

	s = _base("sword_skill_2", cls, "skill_6", "旋风剑舞", "7 段 360° 交叉刀环。范围持续伤害，可被闪避取消后摇。",
		"skill_sword_4", 7.5, 0.08, 0.74, 0.24)
	s.animation = &"spin"
	s.tags.assign([&"melee", &"spin", &"multi"])
	s.sfx_cast = &"skill_whirlwind"
	s.sfx_impact = &"hit_light_1"
	s.light_energy = 2.05
	s.light_radius = 5.2
	s.distortion = 0.2
	s.camera_impact = 0.16
	s.radial_blur = 0.0
	for i in 7:
		s.hits.append(_h(LIGHT, 14.0, {"time": 0.14 + i * 0.10, "shape": "circle", "range": 3.6,
			"center": "caster", "knockback": 0.9, "hitstun": 0.09, "poise": 6.0}))
	s.hits.append(_h(HEAVY, 24.0, {"time": 0.855, "shape": "circle", "range": 4.15, "center": "caster",
		"knockback": 4.2, "hitstun": 0.26, "poise": 28.0}))
	_ev(s, 0.06, &"sfx", {"name": "skill_whirlwind", "pitch": 0.95})
	_ev(s, 0.10, &"arc_barrage", {"count": 7, "radius": 3.7, "duration": 0.8, "spin": 0.6})
	_cache.append(s)

	s = _base("sword_skill_3", cls, "skill_7", "震地裂斩", "跃起下劈，直线裂开炽蓝熔纹，前方碎石飞溅并伴随短促径向色散。",
		"skill_sword_5", 8.5, 0.36, 0.28, 0.38)
	s.animation = &"slam"
	s.tags.assign([&"heavy", &"melee", &"line", &"poised"])
	s.super_armor = true
	s.dodge_cancel_from = 0.68
	s.sfx_cast = &"cast_charge"
	s.sfx_impact = &"hit_heavy_2"
	s.camera_impact = 0.38
	s.chromatic = 0.5
	s.distortion = 0.42
	s.radial_blur = 0.24
	s.light_energy = 2.8
	s.light_radius = 6.5
	_hit(s, _h(BREAK, 58.0, {"time": 0.405, "shape": "line", "range": 8.2, "width": 2.9,
		"knockback": 5.0, "launch": 1.5, "hitstun": 0.32, "poise": 75.0, "decal": "crack_blue", "decal_at": "line"}))
	_ev(s, 0.02, &"charge_aura", {"duration": 0.3, "radius": 1.0})
	_ev(s, 0.33, &"sword_arc", {"radius": 4.4, "width": 1.6, "angle": 100.0, "tilt": 1.05, "mirror": false, "vertical": true})
	_ev(s, 0.38, &"ground_crack", {"length": 8.0, "width": 2.8, "color": s.vfx_color, "decal": "crack_blue"})
	_ev(s, 0.38, &"shockwave", {"radius": 4.0, "duration": 0.32})
	_ev(s, 0.38, &"sfx", {"name": "skill_ground_slash"})
	_ev(s, 0.38, &"heat", {"strength": 0.34})
	_cache.append(s)

	# skill_8 · 霜轮乱舞 — 多段旋转霜刃
	s = _base("sword_skill_4", cls, "skill_8", "霜轮乱舞", "冰蓝月轮在周身高速回旋，五道霜刃向前次第绽开，最后以一轮满月横斩扫清正面。",
		"skill_sword_7", 7.2, 0.18, 0.72, 0.30)
	s.animation = &"spin"
	s.tags.assign([&"melee", &"spin", &"multi", &"heavy"])
	s.sfx_cast = &"skill_whirlwind"
	s.sfx_impact = &"hit_heavy_2"
	s.camera_impact = 0.18
	s.chromatic = 0.22
	s.distortion = 0.24
	s.light_energy = 2.2
	s.light_radius = 5.6
	for i in 5:
		_hit(s, _h(LIGHT, 12.0, {"time": 0.30 + i * 0.095, "shape": "cone", "range": 4.2, "angle": 170.0,
			"knockback": 0.9, "hitstun": 0.08, "poise": 6.0}))
	_hit(s, _h(HEAVY, 28.0, {"time": 0.86, "shape": "cone", "range": 4.6, "angle": 240.0,
		"knockback": 4.8, "hitstun": 0.28, "poise": 32.0, "decal": "slash"}))
	_ev(s, 0.02, &"charge_aura", {"duration": 0.16, "radius": 1.0})
	_ev(s, 0.10, &"arc_barrage", {"count": 7, "radius": 4.3, "duration": 0.68, "spin": 0.82})
	_ev(s, 0.82, &"sword_arc", {"radius": 4.6, "width": 1.35, "angle": 235.0, "tilt": 0.12, "mirror": false, "big": true})
	_ev(s, 0.84, &"light_flash", {"radius": 4.6, "energy": 3.2})
	_ev(s, 0.86, &"sfx", {"name": "swing_heavy", "pitch": 1.04})
	_cache.append(s)

	# skill_9 · 星潮裂隙 — 三道纵向裂隙 + 近身环斩
	s = _base("sword_skill_5", cls, "skill_9", "星潮裂隙", "在身前撕开三道星潮裂隙，星辉沿直线依次爆裂；最后一记满月环斩震碎近身敌群。",
		"skill_sword_8", 9.0, 0.28, 0.58, 0.32)
	s.animation = &"cast"
	s.tags.assign([&"melee", &"area", &"rift", &"heavy"])
	s.super_armor = true
	s.dodge_cancel_from = 0.62
	s.sfx_cast = &"skill_sword_rain"
	s.sfx_impact = &"hit_heavy_2"
	s.camera_impact = 0.32
	s.impact_frames = 2
	s.chromatic = 0.38
	s.distortion = 0.36
	s.radial_blur = 0.25
	s.light_energy = 2.8
	s.light_radius = 7.0
	s.aim_distance = 2.8
	for i in 3:
		_hit(s, _h(HEAVY, 26.0, {"time": 0.16 + i * 0.14, "shape": "delay_line", "length": 11.0, "width": 2.3,
			"delay": 0.26, "at": "front", "distance": 2.7, "lateral": (i - 1) * 0.9,
			"knockback": 3.0, "hitstun": 0.24, "poise": 26.0, "decal": "slash",
			"sfx": "skill_sword_wave", "fx": "sword_strike"}))
	_hit(s, _h(BREAK, 42.0, {"time": 0.60, "shape": "delay_circle", "radius": 4.5, "delay": 0.28,
		"at": "caster", "knockback": 4.8, "hitstun": 0.32, "poise": 48.0, "decal": "crack_blue",
		"sfx": "skill_ground_slash", "fx": "sword_strike", "impact_frames": 2}))
	_ev(s, 0.02, &"charge_aura", {"duration": 0.24, "radius": 1.1})
	_ev(s, 0.12, &"star_rift", {"length": 11.0, "count": 3, "duration": 0.52})
	_ev(s, 0.56, &"sword_arc", {"radius": 5.0, "width": 1.5, "angle": 280.0, "tilt": 0.1, "mirror": false, "big": true})
	_ev(s, 0.58, &"shockwave", {"radius": 5.0, "duration": 0.34})
	_ev(s, 0.58, &"sfx", {"name": "skill_sword_rain", "pitch": 1.05})
	_ev(s, 0.60, &"heat", {"strength": 0.26})
	_cache.append(s)

	# skill_10 · 千刃潮生 — 禁式剑雨
	s = _base("sword_skill_6", cls, "skill_10", "千刃潮生", "踏浪召来漫天光剑：剑雨自天穹沿潮线层层垂落，最后巨剑斩断潮头，触发 2 帧冲击帧与全屏余波。",
		"skill_sword_9", 12.0, 0.50, 1.25, 0.55)
	s.animation = &"cast"
	s.tags.assign([&"melee", &"area", &"summon", &"heavy", &"poised"])
	s.super_armor = true
	s.dodge_cancel_from = 1.55
	s.aim_distance = 5.5
	s.sfx_cast = &"skill_sword_rain"
	s.sfx_impact = &"hit_heavy_2"
	s.camera_impact = 0.45
	s.chromatic = 0.55
	s.distortion = 0.5
	s.radial_blur = 0.4
	s.light_energy = 3.1
	s.light_radius = 8.0
	for i in 6:
		_hit(s, _h(HEAVY, 24.0, {"time": 0.58 + i * 0.12, "shape": "delay_circle", "radius": 2.5, "delay": 0.30,
			"at": "aim_offset", "distance": -3.3 + i * 1.1, "lateral": (i % 2) * 1.6 - 0.8,
			"jitter": 1.2, "knockback": 2.0, "hitstun": 0.18, "poise": 16.0, "decal": "slash",
			"sfx": "skill_sword_wave", "fx": "sword_strike"}))
	_hit(s, _h(BREAK, 62.0, {"time": 1.56, "shape": "delay_circle", "radius": 4.6, "delay": 0.32,
		"at": "aim", "knockback": 6.0, "launch": 1.8, "hitstun": 0.42, "poise": 80.0,
		"decal": "crack_blue", "sfx": "hit_finisher", "fx": "great_sword", "impact_frames": 2,
		"radial_blur": 0.4, "chromatic": 0.5}))
	_ev(s, 0.0, &"ultimate_banner", {"title": "千刃潮生", "subtitle": "禁式 · 剑雨随潮"})
	_ev(s, 0.05, &"sword_summon", {"count": 16, "duration": 1.35})
	_ev(s, 0.08, &"sfx", {"name": "skill_sword_rain", "pitch": 0.92})
	_ev(s, 0.18, &"radial_blur", {"strength": 0.42, "duration": 0.35, "priority": 2})
	_ev(s, 1.50, &"sword_arc", {"radius": 6.0, "width": 1.9, "angle": 200.0, "tilt": 0.85, "mirror": false, "big": true})
	_ev(s, 1.52, &"shockwave", {"radius": 5.8, "duration": 0.36})
	_ev(s, 1.56, &"heat", {"strength": 0.4})
	_cache.append(s)

	# skill_11 · 沧溟剑域 — 禁式环形剑域
	s = _base("sword_skill_7", cls, "skill_11", "沧溟剑域", "以自身为心展开沧溟剑域：九道剑轮封锁大半个战场，潮汐剑光在域内来回切割，最终收束为贯穿天际的巨剑。",
		"skill_sword_10", 15.0, 0.55, 1.05, 0.62)
	s.animation = &"roar"
	s.tags.assign([&"melee", &"area", &"domain", &"heavy", &"poised"])
	s.super_armor = true
	s.dodge_cancel_from = 1.55
	s.sfx_cast = &"skill_sword_rain"
	s.sfx_impact = &"hit_heavy_2"
	s.camera_impact = 0.55
	s.impact_frames = 2
	s.chromatic = 0.62
	s.distortion = 0.58
	s.radial_blur = 0.5
	s.light_energy = 3.3
	s.light_radius = 9.5
	for i in 5:
		_hit(s, _h(HEAVY, 24.0, {"time": 0.66 + i * 0.14, "shape": "circle", "range": 8.5,
			"center": "caster", "knockback": 2.0, "hitstun": 0.16, "poise": 14.0}))
	_hit(s, _h(BREAK, 56.0, {"time": 1.46, "shape": "circle", "range": 9.0, "center": "caster",
		"knockback": 5.6, "launch": 2.0, "hitstun": 0.36, "poise": 68.0, "decal": "crack_blue",
		"sfx": "hit_heavy_2", "fx": "great_sword", "impact_frames": 2, "radial_blur": 0.5, "chromatic": 0.62}))
	_ev(s, 0.0, &"ultimate_banner", {"title": "沧溟剑域", "subtitle": "禁式 · 万潮归刃"})
	_ev(s, 0.05, &"arc_barrage", {"count": 9, "radius": 8.0, "duration": 1.05, "spin": 1.0})
	_ev(s, 0.10, &"ground_crack", {"radius": 8.0, "width": 3.0, "decal": "crack_blue", "ring": true})
	_ev(s, 0.16, &"sword_summon", {"count": 14, "duration": 1.15})
	_ev(s, 0.20, &"sfx", {"name": "skill_sword_rain", "pitch": 0.88})
	_ev(s, 0.30, &"radial_blur", {"strength": 0.5, "duration": 0.4, "priority": 2})
	_ev(s, 1.40, &"sword_arc", {"radius": 8.6, "width": 2.0, "angle": 270.0, "tilt": 0.15, "mirror": false, "big": true})
	_ev(s, 1.44, &"shockwave", {"radius": 8.8, "duration": 0.42})
	_ev(s, 1.46, &"heat", {"strength": 0.46})
	_cache.append(s)

	# skill_12 · 万剑归宗 — 全屏终式
	s = _base("sword_ultimate", cls, "skill_12", "万剑归宗", "终式 · 全屏：剑阵悬空，光剑如雨覆盖整片战场；最终巨剑落下，触发 4 帧黑白冲击帧与全屏热浪。",
		"skill_sword_6", 0.0, 0.75, 1.95, 0.60)
	s.animation = &"ultimate"
	s.tags.assign([&"ultimate", &"melee", &"area", &"poised"])
	s.is_ultimate = true
	s.super_armor = true
	s.dodge_cancel_from = 2.5
	s.sfx_cast = &"skill_sword_rain"
	s.sfx_impact = &"hit_finisher"
	s.camera_impact = 0.72
	s.impact_frames = 4
	s.chromatic = 0.9
	s.distortion = 0.8
	s.radial_blur = 0.8
	s.light_energy = 3.6
	s.light_radius = 9.5
	s.aim_distance = 5.5
	for i in 8:
		var at := 0.42 + i * 0.12
		s.hits.append(_h(LIGHT, 20.0, {"time": at, "shape": "delay_circle", "radius": 2.1, "delay": 0.23,
			"at": "aim_cluster" if i % 2 == 0 else "random_arena", "jitter": 3.4, "knockback": 1.2,
			"hitstun": 0.14, "poise": 8.0, "decal": "slash", "sfx": "skill_sword_wave", "fx": "sword_strike"}))
	# 全屏终式：不依赖面朝方向，整片战场逐波受击；保证 BOSS 转阶段与清场稳定。
	for i in 6:
		s.hits.append(_h(LIGHT, 20.0, {"time": 0.52 + i * 0.16, "shape": "circle", "range": 30.0,
			"center": "caster", "knockback": 0.8, "hitstun": 0.10, "poise": 6.0, "no_crit": true}))
	s.hits.append(_h(FINISHER, 100.0, {"time": 1.72, "shape": "circle", "range": 30.0, "center": "caster",
		"knockback": 6.5, "launch": 2.2, "hitstun": 0.55, "poise": 110.0,
		"decal": "crack_blue", "fx": "great_sword", "sfx": "hit_finisher", "is_ultimate": true, "impact_frames": 4, "radial_blur": 0.8, "chromatic": 0.9, "distortion": 0.8}))
	_ev(s, 0.0, &"ultimate_banner", {"title": "万剑归宗", "subtitle": "终式 · 全屏 · 鲸落星海"})
	_ev(s, 0.04, &"screen_ultimate", {"style": "sword", "duration": 2.3})
	_ev(s, 0.06, &"sword_summon", {"count": 22, "duration": 1.5})
	_ev(s, 0.06, &"sfx", {"name": "skill_sword_rain", "pitch": 0.94})
	_ev(s, 0.10, &"radial_blur", {"strength": 0.55, "duration": 0.45, "priority": 2})
	_ev(s, 0.22, &"shake", {"strength": 0.12, "duration": 0.2})
	_ev(s, 0.70, &"star_rift", {"length": 14.0, "count": 5, "duration": 0.7})
	_ev(s, 1.62, &"sword_arc", {"radius": 7.5, "width": 2.2, "angle": 260.0, "tilt": 0.2, "mirror": false, "big": true})
	_ev(s, 1.66, &"shockwave", {"radius": 8.4, "duration": 0.5})
	_ev(s, 1.72, &"heat", {"strength": 0.6})
	_cache.append(s)


# ─── 星炮枪手 · gun ──────────────────────────────────────────────────────────
static func _build_gun() -> void:
	var cls := "gun"
	var s := _base("gun_basic_1", cls, "skill_1", "疾风连射 · 单发", "按下面朝方向射出一发高速炽金弹道。逐键施放，弹壳会真实弹地。",
		"skill_gun_1", 0.55, 0.028, 0.046, 0.135)
	s.animation = &"shoot"
	s.dodge_cancel_from = 0.06
	s.sfx_cast = &"gun_shot_1"
	s.sfx_impact = &"hit_light_1"
	s.camera_impact = 0.045
	s.light_energy = 1.7
	s.light_radius = 3.8
	s.tags.assign([&"basic", &"ranged"])
	_hit(s, _h(LIGHT, 11.0, {"time": 0.036, "shape": "projectile", "speed": 35.0, "radius": 0.55,
		"lifetime": 0.86, "pierce": 0, "knockback": 1.2, "hitstun": 0.06, "poise": 5.0, "fx": "bullet"}))
	_ev(s, 0.0, &"muzzle", {"length": 1.0, "energy": 2.4, "sfx": "gun_shot_1"})
	_ev(s, 0.025, &"shell", {})
	_cache.append(s)

	s = _base("gun_basic_2", cls, "skill_2", "疾风连射 · 双发", "左右手交替点射，两发曳光覆盖更宽扇面。",
		"skill_gun_1", 0.90, 0.032, 0.07, 0.14)
	s.animation = &"shoot"
	s.dodge_cancel_from = 0.08
	s.sfx_cast = &"gun_shot_2"
	s.sfx_impact = &"hit_light_2"
	s.camera_impact = 0.055
	s.light_energy = 1.75
	s.tags.assign([&"basic", &"ranged"])
	_hit(s, _h(LIGHT, 8.0, {"time": 0.034, "shape": "projectile", "speed": 36.0, "radius": 0.5,
		"lifetime": 0.82, "knockback": 1.0, "hitstun": 0.06, "poise": 4.0, "spread": 7.0, "fx": "bullet"}))
	_hit(s, _h(LIGHT, 8.0, {"time": 0.066, "shape": "projectile", "speed": 36.0, "radius": 0.5,
		"lifetime": 0.82, "knockback": 1.0, "hitstun": 0.06, "poise": 4.0, "spread": -7.0, "fx": "bullet"}))
	_ev(s, 0.0, &"muzzle", {"length": 1.0, "energy": 2.3, "sfx": "gun_shot_2"})
	_ev(s, 0.02, &"shell", {})
	_ev(s, 0.035, &"muzzle", {"length": 1.0, "energy": 2.0, "sfx": "gun_shot_1", "pitch": 1.08})
	_ev(s, 0.055, &"shell", {})
	_cache.append(s)

	s = _base("gun_basic_3", cls, "skill_3", "疾风连射 · 三连爆射", "最后三发快速倾泻，末发重弹造成击退。",
		"skill_gun_1", 1.60, 0.06, 0.19, 0.21)
	s.animation = &"shoot"
	s.dodge_cancel_from = 0.28
	s.sfx_cast = &"gun_shot_1"
	s.sfx_impact = &"hit_heavy_1"
	s.camera_impact = 0.11
	s.light_energy = 2.05
	s.light_radius = 4.2
	s.chromatic = 0.12
	s.tags.assign([&"basic", &"ranged"])
	for i in 2:
		_hit(s, _h(LIGHT, 9.0, {"time": 0.05 + i * 0.062, "shape": "projectile", "speed": 37.0,
			"radius": 0.5, "lifetime": 0.8, "knockback": 1.2, "hitstun": 0.06, "poise": 4.0,
			"spread": -6.0 if i == 0 else 6.0, "fx": "bullet"}))
	_hit(s, _h(HEAVY, 24.0, {"time": 0.19, "shape": "projectile", "speed": 41.0, "radius": 0.85,
		"lifetime": 0.8, "pierce": 1, "knockback": 4.0, "hitstun": 0.22, "poise": 22.0, "big": true, "fx": "bullet"}))
	_ev(s, 0.0, &"muzzle", {"length": 0.9, "energy": 2.1, "sfx": "gun_shot_1"})
	_ev(s, 0.018, &"shell", {})
	_ev(s, 0.06, &"muzzle", {"length": 1.0, "energy": 2.3, "sfx": "gun_shot_2"})
	_ev(s, 0.08, &"shell", {})
	_ev(s, 0.15, &"muzzle", {"length": 1.5, "energy": 3.5, "sfx": "gun_shot_2", "pitch": 0.82})
	_ev(s, 0.17, &"shell", {})
	_cache.append(s)

	s = _base("gun_heavy", cls, "skill_4", "磁轨贯穿", "朝面朝方向蓄力，红色定位线锁定路径。击发瞬间贯穿直线上所有敌人，留下长条折射空气波与焦黑轨迹。",
		"skill_gun_2", 3.2, 0.48, 0.16, 0.44)
	s.animation = &"shoot"
	s.tags.assign([&"heavy", &"ranged", &"line", &"piercing"])
	s.super_armor = true
	s.dodge_cancel_from = 0.72
	s.sfx_cast = &"railgun_charge"
	s.sfx_impact = &"hit_heavy_2"
	s.camera_impact = 0.34
	s.chromatic = 0.5
	s.distortion = 0.5
	s.radial_blur = 0.32
	s.light_energy = 2.7
	s.light_radius = 6.5
	_hit(s, _h(BREAK, 68.0, {"time": 0.50, "shape": "line", "range": 19.0, "width": 1.5,
		"knockback": 3.8, "hitstun": 0.32, "poise": 62.0, "decal": "scorch", "decal_at": "line",
		"sfx": "railgun_fire", "fx": "rail"}))
	_ev(s, 0.04, &"rail_aim", {"duration": 0.43, "length": 19.0})
	_ev(s, 0.45, &"rail_fire", {"length": 19.0, "width": 1.5})
	_ev(s, 0.46, &"sfx", {"name": "railgun_fire"})
	_ev(s, 0.46, &"heat", {"strength": 0.3})
	_cache.append(s)

	s = _base("gun_skill_1", cls, "skill_5", "战术滑铲", "低身滑铲穿过敌阵并倾泻三向散射弹幕，地面摩擦迸发连续火花。",
		"skill_gun_3", 4.5, 0.03, 0.34, 0.30)
	s.animation = &"dash"
	s.tags.assign([&"dash", &"ranged", &"mobility"])
	s.special = &"dash"
	s.super_armor = true
	s.dodge_cancel_from = 0.32
	s.sfx_cast = &"dash"
	s.sfx_impact = &"hit_light_1"
	s.camera_impact = 0.08
	s.light_energy = 1.8
	s.light_radius = 4.2
	for i in 3:
		for j in 3:
			_hit(s, _h(LIGHT, 12.0, {"time": 0.09 + i * 0.07, "shape": "projectile", "speed": 33.0,
				"radius": 0.5, "lifetime": 0.75, "knockback": 1.2, "hitstun": 0.07, "poise": 5.0,
				"spread": float(j - 1) * 15.0, "fx": "bullet"}))
	_ev(s, 0.0, &"dash_ghosts", {"count": 3, "color": s.vfx_color})
	_ev(s, 0.0, &"ground_scrape", {"duration": 0.30, "color": s.vfx_color})
	for i in 3:
		_ev(s, 0.05 + i * 0.07, &"muzzle", {"length": 1.0, "energy": 2.2, "sfx": "gun_shot_2" if i % 2 else "gun_shot_1"})
		_ev(s, 0.07 + i * 0.07, &"shell", {})
	_cache.append(s)

	s = _base("gun_skill_2", cls, "skill_6", "高爆集束", "朝面朝方向掷出高能手雷，清晰的落地预警圈后爆炸；散布数枚延迟集束子雷，留下焦黑爆坑。",
		"skill_gun_4", 6.5, 0.20, 0.12, 0.46)
	s.animation = &"cast"
	s.tags.assign([&"ranged", &"area", &"explosive"])
	s.dodge_cancel_from = 0.35
	s.sfx_cast = &"grenade_throw"
	s.sfx_impact = &"hit_heavy_1"
	s.camera_impact = 0.28
	s.chromatic = 0.28
	s.distortion = 0.42
	s.light_energy = 2.4
	s.light_radius = 6.0
	_hit(s, _h(HEAVY, 46.0, {"time": 0.10, "shape": "delay_circle", "radius": 3.7, "delay": 0.48,
		"at": "aim", "knockback": 4.5, "hitstun": 0.30, "poise": 36.0, "decal": "scorch",
		"sfx": "explosion", "fx": "explosion", "explosive": true}))
	for i in 2:
		_hit(s, _h(HEAVY, 20.0, {"time": 0.16 + i * 0.07, "shape": "delay_circle", "radius": 2.4,
			"delay": 0.64 + i * 0.07, "at": "aim", "jitter": 3.0, "knockback": 3.0,
			"hitstun": 0.22, "poise": 18.0, "decal": "scorch", "sfx": "explosion",
			"fx": "explosion_small", "explosive": true}))
	_ev(s, 0.02, &"grenade_arc", {"duration": 0.40, "color": s.vfx_color})
	_cache.append(s)

	s = _base("gun_skill_3", cls, "skill_7", "火箭重炮", "扛起重炮发射带螺旋白烟拖尾的火箭弹。命中引发大范围冲击环与热浪，触发 2 帧冲击帧与强屏震。",
		"skill_gun_5", 9.0, 0.30, 0.22, 0.60)
	s.animation = &"shoot"
	s.tags.assign([&"heavy", &"ranged", &"rocket", &"explosive"])
	s.super_armor = true
	s.dodge_cancel_from = 0.66
	s.sfx_cast = &"rocket_launch"
	s.sfx_impact = &"hit_heavy_2"
	s.camera_impact = 0.45
	s.impact_frames = 2
	s.chromatic = 0.5
	s.distortion = 0.55
	s.radial_blur = 0.3
	s.super_armor = true
	s.light_energy = 2.9
	s.light_radius = 7.0
	_hit(s, _h(BREAK, 78.0, {"time": 0.32, "shape": "projectile", "speed": 20.0, "radius": 1.2,
		"lifetime": 1.25, "pierce": 0, "knockback": 6.0, "launch": 2.4, "hitstun": 0.42, "poise": 78.0, "impact_frames": 2,
		"eff_radius": 3.7, "eff_damage": 32.0, "decal": "scorch", "sfx": "rocket_explosion",
		"fx": "rocket"}))
	_ev(s, 0.02, &"rocket_charge", {"duration": 0.28})
	_ev(s, 0.30, &"muzzle", {"length": 1.9, "energy": 4.0, "sfx": "rocket_launch"})
	_ev(s, 0.33, &"shell", {"large": true})
	_cache.append(s)

	# skill_8 · 回旋鱼雷 — 扇形三连爆炸弹
	s = _base("gun_skill_4", cls, "skill_8", "回旋鱼雷", "向面朝方向扇形射出三枚回旋鱼雷，各自炸开大片水花；弹体命中即爆，白烟拖尾划出弧线。",
		"skill_gun_7", 6.8, 0.20, 0.16, 0.40)
	s.animation = &"shoot"
	s.tags.assign([&"heavy", &"ranged", &"rocket", &"explosive"])
	s.super_armor = true
	s.dodge_cancel_from = 0.36
	s.sfx_cast = &"rocket_launch"
	s.sfx_impact = &"hit_heavy_2"
	s.camera_impact = 0.24
	s.chromatic = 0.25
	s.distortion = 0.35
	s.light_energy = 2.4
	s.light_radius = 6.0
	for i in 3:
		_hit(s, _h(HEAVY, 26.0, {"time": 0.16 + i * 0.055, "shape": "projectile", "speed": 25.0, "radius": 0.7,
			"lifetime": 1.1, "pierce": 0, "spread": float(i - 1) * 16.0, "knockback": 4.0, "hitstun": 0.24,
			"poise": 22.0, "eff_radius": 2.5, "eff_damage": 18.0, "explosive": true, "decal": "scorch", "fx": "rocket"}))
	_ev(s, 0.0, &"rocket_charge", {"duration": 0.17})
	_ev(s, 0.16, &"muzzle", {"length": 1.5, "energy": 3.6, "sfx": "rocket_launch", "pitch": 1.08})
	_ev(s, 0.20, &"shell", {"large": true})
	_ev(s, 0.22, &"muzzle", {"length": 1.5, "energy": 3.6, "sfx": "rocket_launch"})
	_ev(s, 0.24, &"shell", {"large": true})
	_ev(s, 0.26, &"muzzle", {"length": 1.5, "energy": 3.6, "sfx": "rocket_launch", "pitch": 0.94})
	_ev(s, 0.30, &"shell", {"large": true})
	_ev(s, 0.30, &"shake", {"strength": 0.08, "duration": 0.16})
	_cache.append(s)

	# skill_9 · 星环弹幕 — 三波放射弹幕
	s = _base("gun_skill_5", cls, "skill_9", "星环弹幕", "双鳍炮展开星环阵列，三波放射弹幕沿扇面倾泻，弹道织成环状光栅。",
		"skill_gun_8", 9.0, 0.28, 0.70, 0.30)
	s.animation = &"cast"
	s.tags.assign([&"ranged", &"multi", &"barrage"])
	s.sfx_cast = &"railgun_charge"
	s.sfx_impact = &"hit_light_2"
	s.camera_impact = 0.22
	s.chromatic = 0.28
	s.distortion = 0.24
	s.light_energy = 2.4
	s.light_radius = 5.8
	for wave in 3:
		for k in 5:
			_hit(s, _h(LIGHT, 13.0, {"time": 0.30 + wave * 0.17 + k * 0.008, "shape": "projectile", "speed": 29.0,
				"radius": 0.52, "lifetime": 0.82, "knockback": 1.3, "hitstun": 0.08, "poise": 5.0,
				"spread": -68.0 + k * 34.0, "fx": "bullet"}))
	_ev(s, 0.02, &"charge_aura", {"duration": 0.22, "radius": 1.0})
	_ev(s, 0.26, &"muzzle", {"length": 1.7, "energy": 3.0, "sfx": "gun_shot_2", "pitch": 0.9})
	_ev(s, 0.28, &"shockwave", {"radius": 2.4, "duration": 0.24})
	_ev(s, 0.43, &"muzzle", {"length": 1.7, "energy": 3.0, "sfx": "gun_shot_1", "pitch": 1.1})
	_ev(s, 0.60, &"muzzle", {"length": 2.0, "energy": 3.6, "sfx": "gun_shot_2", "pitch": 1.2})
	_ev(s, 0.62, &"flare", {"duration": 0.34})
	_ev(s, 0.64, &"sfx", {"name": "barrage", "pitch": 1.18})
	_cache.append(s)

	# skill_10 · 轨道齐射 — 禁式贯穿光柱
	s = _base("gun_skill_6", cls, "skill_10", "轨道齐射", "天基轨道锁定面朝方向：六道巨型光柱依次贯穿战场，焦黑弹坑沿直线排开，触发 2 帧冲击帧。",
		"skill_gun_9", 12.0, 0.55, 0.88, 0.45)
	s.animation = &"roar"
	s.tags.assign([&"heavy", &"ranged", &"line", &"piercing", &"poised"])
	s.super_armor = true
	s.dodge_cancel_from = 1.15
	s.sfx_cast = &"railgun_charge"
	s.sfx_impact = &"hit_heavy_2"
	s.camera_impact = 0.42
	s.impact_frames = 2
	s.chromatic = 0.5
	s.distortion = 0.5
	s.radial_blur = 0.35
	s.light_energy = 3.0
	s.light_radius = 8.5
	s.aim_distance = 5.5
	for i in 6:
		_hit(s, _h(HEAVY, 28.0, {"time": 0.62 + i * 0.14, "shape": "line", "range": 19.0, "width": 2.6,
			"knockback": 2.8, "hitstun": 0.22, "poise": 24.0, "decal": "scorch", "decal_at": "line",
			"sfx": "railgun_fire", "fx": "rail"}))
	for i in 3:
		_hit(s, _h(HEAVY, 24.0, {"time": 0.66 + i * 0.18, "shape": "delay_circle", "radius": 2.6, "delay": 0.3,
			"at": "front", "distance": 3.8 + i * 3.0, "lateral": (i - 1) * 1.9, "knockback": 3.0,
			"hitstun": 0.24, "poise": 20.0, "decal": "scorch", "sfx": "explosion", "fx": "explosion", "explosive": true}))
	_ev(s, 0.0, &"ultimate_banner", {"title": "轨道齐射", "subtitle": "禁式 · 星海光栅"})
	_ev(s, 0.04, &"rail_aim", {"duration": 0.50, "length": 19.0})
	_ev(s, 0.06, &"sfx", {"name": "railgun_charge", "pitch": 0.85})
	for i in 6:
		_ev(s, 0.56 + i * 0.14, &"rail_fire", {"length": 19.0, "width": 2.0 + i * 0.08})
		_ev(s, 0.58 + i * 0.14, &"shake", {"strength": 0.12, "duration": 0.16})
	_ev(s, 0.55, &"sky_barrage", {"count": 7, "mode": "arena", "duration": 0.85})
	_ev(s, 0.62, &"heat", {"strength": 0.35})
	_ev(s, 0.75, &"radial_blur", {"strength": 0.4, "duration": 0.32, "priority": 2})
	_cache.append(s)

	# skill_11 · 天基炮阵 — 禁式全域轰炸
	s = _base("gun_skill_7", cls, "skill_11", "天基炮阵", "标记整片战场，九门天基轨道炮同时校准：连续贯穿光柱与毁灭光球覆盖全域，天穹在寂灭中归于寂静。",
		"skill_gun_10", 15.0, 0.60, 1.18, 0.50)
	s.animation = &"roar"
	s.tags.assign([&"heavy", &"ranged", &"area", &"barrage", &"poised"])
	s.super_armor = true
	s.dodge_cancel_from = 1.65
	s.sfx_cast = &"barrage"
	s.sfx_impact = &"hit_heavy_2"
	s.camera_impact = 0.58
	s.impact_frames = 2
	s.chromatic = 0.62
	s.distortion = 0.6
	s.radial_blur = 0.5
	s.light_energy = 3.4
	s.light_radius = 9.5
	s.aim_distance = 5.5
	for i in 6:
		_hit(s, _h(HEAVY, 30.0, {"time": 0.64 + i * 0.14, "shape": "delay_circle", "radius": 3.0, "delay": 0.34,
			"at": "random_arena" if i % 2 == 0 else "aim_cluster", "jitter": 4.0, "knockback": 3.2,
			"hitstun": 0.24, "poise": 24.0, "decal": "scorch", "sfx": "explosion", "fx": "explosion", "explosive": true}))
	for i in 2:
		_hit(s, _h(BREAK, 46.0, {"time": 0.72 + i * 0.34, "shape": "line", "range": 19.0, "width": 3.0,
			"knockback": 4.0, "hitstun": 0.3, "poise": 48.0, "decal": "scorch", "decal_at": "line",
			"sfx": "railgun_fire", "fx": "rail"}))
	s.hits.append(_h(BREAK, 64.0, {"time": 1.58, "shape": "circle", "range": 9.5, "center": "caster",
		"knockback": 5.8, "launch": 2.0, "hitstun": 0.4, "poise": 76.0, "decal": "scorch",
		"sfx": "hit_finisher", "fx": "explosion_big", "explosive": true, "impact_frames": 2,
		"radial_blur": 0.5, "chromatic": 0.62}))
	_ev(s, 0.0, &"ultimate_banner", {"title": "天基炮阵", "subtitle": "禁式 · 九门齐鸣"})
	_ev(s, 0.05, &"sky_barrage", {"count": 9, "mode": "arena", "duration": 1.05})
	_ev(s, 0.08, &"sfx", {"name": "barrage", "pitch": 0.82})
	_ev(s, 0.18, &"radial_blur", {"strength": 0.45, "duration": 0.4, "priority": 2})
	_ev(s, 0.68, &"rail_fire", {"length": 19.0, "width": 3.0})
	_ev(s, 1.02, &"rail_fire", {"length": 19.0, "width": 3.2})
	_ev(s, 1.56, &"shockwave", {"radius": 10.0, "duration": 0.5})
	_ev(s, 1.58, &"heat", {"strength": 0.55})
	_cache.append(s)

	# skill_12 · 苍穹轰炸 — 全屏终式
	s = _base("gun_ultimate", cls, "skill_12", "苍穹轰炸", "终式 · 全屏：信号弹升空，激光锁定区与重重炮火覆盖整片战场，最终核心轰炸触发 4 帧黑白冲击帧与满屏余烬。",
		"skill_gun_6", 0.0, 0.56, 2.1, 0.66)
	s.animation = &"ultimate"
	s.tags.assign([&"ultimate", &"ranged", &"area", &"explosive"])
	s.is_ultimate = true
	s.super_armor = true
	s.dodge_cancel_from = 2.75
	s.sfx_cast = &"barrage"
	s.sfx_impact = &"hit_finisher"
	s.camera_impact = 0.72
	s.impact_frames = 4
	s.chromatic = 0.95
	s.distortion = 0.8
	s.radial_blur = 0.8
	s.light_energy = 3.6
	s.light_radius = 9.5
	s.aim_distance = 5.5
	for i in 7:
		_hit(s, _h(HEAVY, 22.0, {"time": 0.62 + i * 0.16, "shape": "delay_circle", "radius": 2.55,
			"delay": 0.33, "at": "random_arena" if i % 2 == 0 else "aim_cluster", "jitter": 4.2,
			"knockback": 3.2, "hitstun": 0.22, "poise": 22.0, "decal": "scorch",
			"sfx": "explosion", "fx": "explosion", "explosive": true}))
	# 全屏终式：七轮星海弹雨 + 终结一击，不依赖面朝方向，覆盖全战场。
	for i in 6:
		_hit(s, _h(LIGHT, 20.0, {"time": 0.56 + i * 0.16, "shape": "circle", "range": 30.0, "center": "caster",
			"knockback": 0.8, "hitstun": 0.10, "poise": 6.0, "no_crit": true}))
	s.hits.append(_h(FINISHER, 96.0, {"time": 1.92, "shape": "circle", "range": 30.0, "center": "caster",
		"knockback": 6.5, "launch": 2.4, "hitstun": 0.5, "poise": 110.0, "decal": "scorch",
		"sfx": "hit_finisher", "fx": "explosion_big", "explosive": true, "is_ultimate": true, "impact_frames": 4, "radial_blur": 0.8, "chromatic": 0.95, "distortion": 0.8}))
	_ev(s, 0.0, &"ultimate_banner", {"title": "苍穹轰炸", "subtitle": "终式 · 全屏 · 苍穹寂灭"})
	_ev(s, 0.04, &"screen_ultimate", {"style": "gun", "duration": 2.4})
	_ev(s, 0.06, &"sky_barrage", {"count": 14, "mode": "arena", "duration": 1.25})
	_ev(s, 0.04, &"flare", {"duration": 0.5})
	_ev(s, 0.08, &"sfx", {"name": "barrage", "pitch": 0.92})
	_ev(s, 0.14, &"radial_blur", {"strength": 0.45, "duration": 0.3, "priority": 2})
	_cache.append(s)


# ─── 熔岩拳手 · fist ─────────────────────────────────────────────────────────
static func _build_fist() -> void:
	var cls := "fist"
	var s := _base("fist_basic_1", cls, "skill_1", "连环重拳 · 刺拳", "短促高密度刺拳，附带一圈拳风空气环。",
		"skill_fist_1", 0.65, 0.06, 0.08, 0.15)
	s.animation = &"swipe"
	s.dodge_cancel_from = 0.10
	s.sfx_cast = &"swing_light_1"
	s.sfx_impact = &"punch_light_1"
	s.camera_impact = 0.05
	s.light_energy = 1.45
	s.light_radius = 3.8
	s.tags.assign([&"basic", &"melee"])
	_hit(s, _h(LIGHT, 15.0, {"time": 0.07, "shape": "cone", "range": 2.7, "angle": 125.0,
		"knockback": 1.8, "hitstun": 0.17, "poise": 10.0}))
	_ev(s, 0.035, &"air_ring", {"radius": 1.0, "forward": 1.9, "duration": 0.22, "tilt": 0.0})
	_ev(s, 0.05, &"sfx", {"name": "swing_light_1", "pitch": 0.82})
	_cache.append(s)

	s = _base("fist_basic_2", cls, "skill_2", "连环重拳 · 摆拳", "反身摆拳，拳风带出向外的紫色音爆弧。",
		"skill_fist_1", 0.90, 0.065, 0.085, 0.15)
	s.animation = &"swipe"
	s.dodge_cancel_from = 0.10
	s.sfx_cast = &"swing_light_2"
	s.sfx_impact = &"punch_light_2"
	s.camera_impact = 0.055
	s.tags.assign([&"basic", &"melee"])
	_hit(s, _h(LIGHT, 18.0, {"time": 0.075, "shape": "cone", "range": 2.85, "angle": 130.0,
		"knockback": 2.2, "hitstun": 0.18, "poise": 13.0}))
	_ev(s, 0.04, &"air_ring", {"radius": 1.15, "forward": 2.0, "duration": 0.22, "tilt": 0.55})
	_ev(s, 0.055, &"sfx", {"name": "swing_light_2", "pitch": 0.8})
	_cache.append(s)

	s = _base("fist_basic_3", cls, "skill_3", "连环重拳 · 崩拳", "蓄势重拳砸出小型熔岩爆裂，火花迸射并点亮周围地面。",
		"skill_fist_1", 1.60, 0.12, 0.14, 0.22)
	s.animation = &"swipe"
	s.dodge_cancel_from = 0.24
	s.sfx_cast = &"swing_heavy"
	s.sfx_impact = &"punch_heavy"
	s.camera_impact = 0.13
	s.chromatic = 0.18
	s.distortion = 0.22
	s.light_energy = 2.2
	s.tags.assign([&"basic", &"melee"])
	_hit(s, _h(HEAVY, 34.0, {"time": 0.14, "shape": "cone", "range": 3.2, "angle": 145.0,
		"knockback": 4.4, "hitstun": 0.28, "poise": 32.0}))
	s.hits.append(_h(LIGHT, 15.0, {"time": 0.23, "shape": "delay_circle", "radius": 2.3, "delay": 0.10,
		"at": "aim", "jitter": 0.4, "knockback": 1.8, "hitstun": 0.16, "poise": 8.0,
		"sfx": "explosion", "fx": "lava_burst", "explosive": true}))
	_ev(s, 0.06, &"air_ring", {"radius": 1.5, "forward": 2.1, "duration": 0.3, "tilt": 0.2})
	_ev(s, 0.11, &"light_flash", {"radius": 3.5, "energy": 3.0})
	_ev(s, 0.12, &"sfx", {"name": "punch_heavy", "pitch": 0.9})
	_cache.append(s)

	s = _base("fist_heavy", cls, "skill_4", "升龙破空", "身体拉长蓄力后暴起上勾拳，多层紫白音爆折射环将敌人击飞并破防；触发 2 帧冲击帧。",
		"skill_fist_2", 2.6, 0.34, 0.22, 0.42)
	s.animation = &"uppercut"
	s.tags.assign([&"heavy", &"melee", &"launcher", &"poised"])
	s.super_armor = true
	s.dodge_cancel_from = 0.68
	s.sfx_cast = &"cast_charge"
	s.sfx_impact = &"punch_heavy"
	s.camera_impact = 0.29
	s.impact_frames = 2
	s.chromatic = 0.4
	s.distortion = 0.5
	s.light_energy = 2.5
	s.light_radius = 6.0
	_hit(s, _h(BREAK, 46.0, {"time": 0.37, "shape": "cone", "range": 3.0, "angle": 105.0, "impact_frames": 2,
		"knockback": 1.8, "launch": 6.4, "hitstun": 0.36, "poise": 66.0, "decal": "ring"}))
	_ev(s, 0.02, &"charge_aura", {"duration": 0.29, "radius": 1.1, "color": s.vfx_accent})
	_ev(s, 0.31, &"airburst_rings", {"count": 3, "radius": 2.0, "height": 1.2, "duration": 0.38})
	_ev(s, 0.33, &"sfx", {"name": "airburst", "pitch": 1.0})
	_cache.append(s)

	s = _base("fist_skill_1", cls, "skill_5", "彗星冲拳", "拳套燃起炽橙焰流，向前猛冲留下炽热残影；撞击瞬间爆出扇形空气震荡波并拖出地面刮痕。",
		"skill_fist_3", 4.3, 0.09, 0.26, 0.30)
	s.animation = &"dash"
	s.tags.assign([&"dash", &"melee", &"mobility"])
	s.special = &"dash"
	s.super_armor = true
	s.dodge_cancel_from = 0.30
	s.sfx_cast = &"comet_dash"
	s.sfx_impact = &"punch_heavy"
	s.camera_impact = 0.24
	s.chromatic = 0.3
	s.distortion = 0.35
	s.radial_blur = 0.28
	s.light_energy = 2.4
	s.light_radius = 5.5
	_hit(s, _h(HEAVY, 42.0, {"time": 0.12, "shape": "cone", "range": 3.4, "angle": 115.0,
		"knockback": 5.0, "hitstun": 0.28, "poise": 40.0, "soft_clip": 0.25}))
	_ev(s, 0.02, &"charge_aura", {"duration": 0.08, "radius": 0.8})
	_ev(s, 0.05, &"dash_ghosts", {"count": 4, "color": s.vfx_color})
	_ev(s, 0.04, &"heat", {"strength": 0.22})
	_ev(s, 0.07, &"ground_scrape", {"duration": 0.26, "color": s.vfx_accent})
	_cache.append(s)

	s = _base("fist_skill_2", cls, "skill_6", "飓风扫堂", "贴地高速回旋踢卷起紫白音爆气流与尘埃环，前三段将周围敌人向中心吸附，收尾将其击飞。",
		"skill_fist_4", 7.0, 0.10, 0.72, 0.22)
	s.animation = &"spin"
	s.tags.assign([&"melee", &"spin", &"multi", &"control"])
	s.sfx_cast = &"hurricane"
	s.sfx_impact = &"punch_light_2"
	s.camera_impact = 0.16
	s.distortion = 0.25
	s.light_energy = 2.15
	s.light_radius = 5.4
	for i in 5:
		s.hits.append(_h(LIGHT, 12.0, {"time": 0.17 + i * 0.105, "shape": "circle", "range": 3.8,
			"center": "caster", "pull": 3.5 if i < 3 else 0.0, "knockback": 0.4 if i < 3 else 1.5,
			"hitstun": 0.08, "poise": 5.0}))
	s.hits.append(_h(HEAVY, 32.0, {"time": 0.72, "shape": "circle", "range": 3.9, "center": "caster",
		"knockback": 3.8, "launch": 4.4, "hitstun": 0.32, "poise": 30.0}))
	_ev(s, 0.06, &"sfx", {"name": "hurricane", "pitch": 0.96})
	_ev(s, 0.10, &"dust_ring", {"radius": 3.8, "duration": 0.72})
	_ev(s, 0.11, &"arc_barrage", {"count": 5, "radius": 3.7, "duration": 0.63, "spin": 0.9, "kick": true})
	_cache.append(s)

	s = _base("fist_skill_3", cls, "skill_7", "崩山震地", "双拳砸地，以落点为中心扩散环形熔岩裂纹并由亮橙冷却为暗红；碎石块物理弹地飞溅。",
		"skill_fist_5", 8.0, 0.34, 0.20, 0.56)
	s.animation = &"slam"
	s.tags.assign([&"heavy", &"melee", &"area", &"poised"])
	s.super_armor = true
	s.dodge_cancel_from = 0.66
	s.sfx_cast = &"cast_charge"
	s.sfx_impact = &"ground_slam"
	s.camera_impact = 0.4
	s.chromatic = 0.42
	s.distortion = 0.55
	s.radial_blur = 0.26
	s.light_energy = 2.9
	s.light_radius = 6.8
	_hit(s, _h(BREAK, 52.0, {"time": 0.385, "shape": "circle", "range": 4.4, "center": "caster",
		"knockback": 5.2, "launch": 1.6, "hitstun": 0.34, "poise": 82.0, "decal": "crack_orange"}))
	_ev(s, 0.01, &"charge_aura", {"duration": 0.3, "radius": 0.9, "color": s.vfx_accent})
	_ev(s, 0.35, &"ground_crack", {"radius": 4.4, "width": 3.0, "color": s.vfx_color, "decal": "crack_orange", "ring": true})
	_ev(s, 0.35, &"shockwave", {"radius": 4.4, "duration": 0.34})
	_ev(s, 0.36, &"sfx", {"name": "ground_slam"})
	_ev(s, 0.36, &"heat", {"strength": 0.36})
	_cache.append(s)

	# skill_8 · 怒涛连打 — 六连打 + 收式重拳
	s = _base("fist_skill_4", cls, "skill_8", "怒涛连打", "双拳化作残影，如怒涛般向前倾泻六连打；每一击卷起音爆环，收式重拳将敌人打飞。",
		"skill_fist_7", 7.2, 0.16, 0.75, 0.28)
	s.animation = &"swipe"
	s.tags.assign([&"melee", &"multi", &"heavy"])
	s.sfx_cast = &"hurricane"
	s.sfx_impact = &"punch_heavy"
	s.camera_impact = 0.16
	s.chromatic = 0.2
	s.distortion = 0.22
	s.light_energy = 2.2
	s.light_radius = 5.2
	for i in 6:
		_hit(s, _h(LIGHT, 10.0, {"time": 0.22 + i * 0.085, "shape": "cone", "range": 3.2, "angle": 135.0,
			"knockback": 0.7, "hitstun": 0.08, "poise": 6.0}))
	_hit(s, _h(HEAVY, 32.0, {"time": 0.82, "shape": "cone", "range": 3.9, "angle": 165.0,
		"knockback": 4.8, "launch": 4.0, "hitstun": 0.3, "poise": 36.0, "decal": "ring"}))
	_ev(s, 0.02, &"charge_aura", {"duration": 0.14, "radius": 1.0})
	for i in 6:
		_ev(s, 0.20 + i * 0.085, &"air_ring", {"radius": 0.95 + 0.07 * i, "forward": 2.0 + 0.08 * i,
			"duration": 0.24, "tilt": -0.45 + i * 0.18})
	_ev(s, 0.80, &"airburst_rings", {"count": 4, "radius": 2.3, "height": 1.15, "duration": 0.38})
	_ev(s, 0.82, &"sfx", {"name": "airburst", "pitch": 0.9})
	_ev(s, 0.82, &"light_flash", {"radius": 4.2, "energy": 3.2})
	_cache.append(s)

	# skill_9 · 鲸尾回旋 — 聚怪聚浪 + 鲸尾击飞
	s = _base("fist_skill_5", cls, "skill_9", "鲸尾回旋", "大肥鱼借浪旋身，甩出鲸尾般的环形冲击：将四周敌人卷入潮心，再以一圈巨浪击飞。",
		"skill_fist_8", 9.0, 0.26, 0.76, 0.34)
	s.animation = &"spin"
	s.tags.assign([&"melee", &"spin", &"multi", &"control", &"heavy"])
	s.super_armor = true
	s.dodge_cancel_from = 0.70
	s.sfx_cast = &"hurricane"
	s.sfx_impact = &"punch_heavy"
	s.camera_impact = 0.3
	s.chromatic = 0.3
	s.distortion = 0.35
	s.light_energy = 2.5
	s.light_radius = 6.4
	for i in 4:
		s.hits.append(_h(LIGHT, 14.0, {"time": 0.32 + i * 0.12, "shape": "circle", "range": 4.8,
			"center": "caster", "pull": 4.2, "knockback": 0.5, "hitstun": 0.09, "poise": 7.0}))
	s.hits.append(_h(HEAVY, 38.0, {"time": 0.88, "shape": "circle", "range": 5.4, "center": "caster",
		"knockback": 4.6, "launch": 4.4, "hitstun": 0.34, "poise": 38.0, "decal": "ring"}))
	_ev(s, 0.02, &"charge_aura", {"duration": 0.24, "radius": 1.1, "color": s.vfx_accent})
	_ev(s, 0.08, &"dust_ring", {"radius": 5.2, "duration": 0.76})
	_ev(s, 0.12, &"arc_barrage", {"count": 7, "radius": 4.9, "duration": 0.72, "spin": 0.85, "kick": true})
	_ev(s, 0.86, &"ground_crack", {"radius": 5.4, "width": 3.0, "decal": "crack_orange", "ring": true})
	_ev(s, 0.88, &"shockwave", {"radius": 5.4, "duration": 0.36})
	_ev(s, 0.88, &"sfx", {"name": "ground_slam", "pitch": 1.1})
	_cache.append(s)

	# skill_10 · 怒海崩拳 — 禁式直线海啸
	s = _base("fist_skill_6", cls, "skill_10", "怒海崩拳", "沉腰蓄力，向前轰出吞没走廊的巨浪拳墙；直线上的敌人被连续推挤贯穿，拳落处再爆开一片海啸。",
		"skill_fist_9", 12.0, 0.48, 0.58, 0.45)
	s.animation = &"slam"
	s.tags.assign([&"heavy", &"melee", &"area", &"line", &"poised"])
	s.super_armor = true
	s.dodge_cancel_from = 1.05
	s.aim_distance = 6.0
	s.sfx_cast = &"cast_charge"
	s.sfx_impact = &"ground_slam"
	s.camera_impact = 0.42
	s.impact_frames = 2
	s.chromatic = 0.5
	s.distortion = 0.55
	s.radial_blur = 0.4
	s.light_energy = 2.9
	s.light_radius = 8.0
	for i in 3:
		_hit(s, _h(HEAVY, 30.0, {"time": 0.52 + i * 0.12, "shape": "delay_line", "length": 11.5, "width": 3.2,
			"delay": 0.26, "at": "front", "distance": 2.5, "lateral": (i - 1) * 0.7,
			"knockback": 5.0, "hitstun": 0.26, "poise": 34.0, "decal": "crack_orange",
			"sfx": "ground_slam", "fx": "explosion", "explosive": true}))
	_hit(s, _h(BREAK, 56.0, {"time": 1.02, "shape": "delay_circle", "radius": 4.8, "delay": 0.30,
		"at": "aim", "knockback": 5.8, "launch": 3.2, "hitstun": 0.36, "poise": 66.0,
		"decal": "crack_orange", "sfx": "hit_heavy_2", "fx": "explosion_big", "explosive": true,
		"impact_frames": 2, "radial_blur": 0.4, "chromatic": 0.5}))
	_ev(s, 0.0, &"ultimate_banner", {"title": "怒海崩拳", "subtitle": "禁式 · 巨浪穿城"})
	_ev(s, 0.02, &"charge_aura", {"duration": 0.42, "radius": 1.3, "color": s.vfx_accent})
	_ev(s, 0.46, &"airburst_rings", {"count": 4, "radius": 2.6, "height": 1.2, "duration": 0.42})
	_ev(s, 0.48, &"ground_crack", {"length": 12.0, "width": 3.2, "color": s.vfx_color, "decal": "crack_orange"})
	_ev(s, 0.50, &"ground_scrape", {"duration": 0.45, "color": s.vfx_accent})
	_ev(s, 0.52, &"sfx", {"name": "ground_slam", "pitch": 0.8})
	_ev(s, 0.98, &"shockwave", {"radius": 7.0, "duration": 0.4})
	_ev(s, 1.00, &"heat", {"strength": 0.4})
	_cache.append(s)

	# skill_11 · 天地熔炉 — 禁式全域熔岩
	s = _base("fist_skill_7", cls, "skill_11", "天地熔炉", "引动地心：熔炉在脚下亮起，数道火柱冲天而起，最后以陨星般的重拳把大半个战场砸成熔岩炼狱。",
		"skill_fist_10", 15.0, 0.58, 1.02, 0.55)
	s.animation = &"roar"
	s.tags.assign([&"heavy", &"melee", &"area", &"domain", &"poised"])
	s.super_armor = true
	s.dodge_cancel_from = 1.55
	s.sfx_cast = &"meteor"
	s.sfx_impact = &"hit_heavy_2"
	s.camera_impact = 0.68
	s.impact_frames = 2
	s.chromatic = 0.75
	s.distortion = 0.7
	s.radial_blur = 0.55
	s.light_energy = 3.4
	s.light_radius = 9.5
	for i in 6:
		_hit(s, _h(HEAVY, 30.0, {"time": 0.64 + i * 0.14, "shape": "delay_circle", "radius": 3.0, "delay": 0.34,
			"at": "random_arena" if i % 2 == 0 else "aim_cluster", "jitter": 3.8, "knockback": 3.0,
			"launch": 1.2, "hitstun": 0.22, "poise": 22.0, "decal": "crack_orange", "sfx": "explosion",
			"fx": "explosion", "explosive": true}))
	s.hits.append(_h(BREAK, 68.0, {"time": 1.52, "shape": "circle", "range": 7.5, "center": "caster",
		"knockback": 6.2, "launch": 4.0, "hitstun": 0.42, "poise": 86.0, "decal": "crack_orange",
		"sfx": "hit_finisher", "fx": "explosion_big", "explosive": true, "impact_frames": 2,
		"radial_blur": 0.55, "chromatic": 0.75}))
	_ev(s, 0.0, &"ultimate_banner", {"title": "天地熔炉", "subtitle": "禁式 · 万象俱焚"})
	_ev(s, 0.04, &"meteor_leap_fx", {"duration": 0.55})
	_ev(s, 0.14, &"sky_barrage", {"count": 7, "mode": "arena", "duration": 0.9})
	_ev(s, 0.42, &"ground_crack", {"radius": 7.2, "width": 3.0, "decal": "crack_orange", "ring": true})
	_ev(s, 0.52, &"charge_aura", {"duration": 0.42, "radius": 1.4, "color": s.vfx_accent})
	_ev(s, 0.90, &"shockwave", {"radius": 8.0, "duration": 0.42})
	_ev(s, 0.94, &"heat", {"strength": 0.45})
	_ev(s, 1.50, &"shockwave", {"radius": 9.0, "duration": 0.5})
	_ev(s, 1.52, &"heat", {"strength": 0.6})
	_cache.append(s)

	# skill_12 · 陨星天降 — 全屏终式
	s = _base("fist_ultimate", cls, "skill_12", "陨星天降", "终式 · 全屏：大肥鱼跃起聚能，整片天空被染成熔岩色；陨星砸落全战场，触发 4 帧黑白冲击帧、巨大熔岩爆坑与漫天火星。",
		"skill_fist_6", 0.0, 0.85, 1.10, 0.85)
	s.animation = &"ultimate"
	s.tags.assign([&"ultimate", &"melee", &"area", &"poised"])
	s.is_ultimate = true
	s.super_armor = true
	s.dodge_cancel_from = 2.1
	s.sfx_cast = &"meteor"
	s.sfx_impact = &"hit_finisher"
	s.camera_impact = 0.88
	s.impact_frames = 4
	s.chromatic = 1.05
	s.distortion = 0.95
	s.radial_blur = 0.9
	s.light_energy = 4.0
	s.light_radius = 10.5
	s.aim_distance = 5.5
	# 全屏终式：五轮星火坠落后，终结陨石落向全战场，不依赖面朝方向。
	for i in 4:
		s.hits.append(_h(LIGHT, 24.0, {"time": 0.60 + i * 0.16, "shape": "circle", "range": 30.0, "center": "caster",
			"knockback": 1.4, "hitstun": 0.12, "poise": 10.0, "no_crit": true}))
	s.hits.append(_h(FINISHER, 110.0, {"time": 1.72, "shape": "circle", "range": 30.0, "center": "caster",
		"knockback": 6.5, "launch": 4.2, "hitstun": 0.52, "poise": 120.0,
		"decal": "crack_orange", "sfx": "hit_finisher", "fx": "meteor", "explosive": true,
		"is_ultimate": true, "impact_frames": 4, "radial_blur": 0.9, "chromatic": 1.05, "distortion": 0.95}))
	_ev(s, 0.0, &"ultimate_banner", {"title": "陨星天降", "subtitle": "终式 · 全屏 · 熔岩炼狱"})
	_ev(s, 0.04, &"screen_ultimate", {"style": "fist", "duration": 2.4})
	_ev(s, 0.02, &"meteor_leap_fx", {"duration": 0.82})
	_ev(s, 0.34, &"sky_barrage", {"count": 9, "mode": "arena", "duration": 1.1})
	_ev(s, 0.08, &"sfx", {"name": "meteor", "pitch": 0.92})
	_ev(s, 0.62, &"radial_blur", {"strength": 0.6, "duration": 0.3, "priority": 2})
	_ev(s, 1.66, &"shockwave", {"radius": 10.0, "duration": 0.55})
	_ev(s, 1.72, &"heat", {"strength": 0.65})
	_cache.append(s)


# ─── Public accessors ───────────────────────────────────────────────────────
static func get_all() -> Array[SkillData]:
	_build()
	return _cache


static func get_core(class_id: String) -> Array[SkillData]:
	_build()
	var result: Array[SkillData] = []
	for slot in _by_slot[class_id].keys():
		result.append(_by_slot[class_id][slot])
	return result


static func get_by_slot(class_id: String, slot: StringName) -> SkillData:
	_build()
	if not _by_slot.has(class_id):
		return null
	return _by_slot[class_id].get(slot, null)


static func first_basic(class_id: String) -> SkillData:
	return get_by_slot(class_id, &"skill_1")

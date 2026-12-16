# 大肥鱼：深渊远征 · DeepSeek Big Fish: Abyss Expedition

> **DeepSeek 大肥鱼 × 纯键盘十二式 × 极致战斗光影** — Godot 4.8.stable / Forward+ / PC。
>
> 圆滚滚的身躯，装得下整片星海。方向键决定朝向，`A S D F G H Q W E R T Y` 十二个技能逐阶绽放，`Y` 是充能 100 的全屏终式。

这是按《火柴人：深渊远征 — Godot PC 端开发与极致战斗表现规范 v2.0 修订版（正文 v2.1）》实现的
**可游玩纵向切片 + 完整系统骨架**，并在 v1.0.0 改造为「DeepSeek 大肥鱼」主角与纯键盘 12 技能玩法：
主菜单 → 三职业大肥鱼 → 四个房间 → 三选一构筑 → 传送门 → 三阶段 Boss → 远征结算。
存档、永久成长、19 项全键位重映射、三档 PC 画质与可访问性开关均已保留。除用户提供的角色参考图 `art/player/reference.webp` 外，其余美术、音频、图标均由仓库内脚本程序化生成或处理，无外部下载素材。

![主菜单：霜鳍剑客](docs/screenshots/menu_sword.png)

| 战斗：潮刃命中 | 全屏终式：万剑归宗 |
|---|---|
| ![战斗命中](docs/screenshots/combat_hit.png) | ![全屏终式](docs/screenshots/ultimate_aura.png) |
| **大范围招式施放中：无敌 + 金环** | **三职业鲸鱼女仆穿搭** |
| ![无敌施放](docs/screenshots/invincible_block.png) | ![枪手](docs/screenshots/menu_gun.png) ![拳手](docs/screenshots/menu_fist.png) |
| **Boss：深渊领主·巴洛尔** | **远征结算** |
| ![Boss](docs/screenshots/boss.png) | ![结算](docs/screenshots/result.png) |

---

## 1. 立即运行

环境：**Godot 4.8.stable（Forward+）**，macOS（Apple M4 / Metal 验证）。Windows / Linux 使用同一 Godot 版本与 Forward+ 即可打开；本仓库只在 macOS 上做过实际运行验证。

```bash
# 首次打开：导入资源并扫描脚本类
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --editor --quit
# 正常游玩（窗口化）
/Applications/Godot.app/Contents/MacOS/Godot --path .
# 或用 Godot 编辑器打开 project.godot 后按 F5
```

> macOS 首次运行若沙盒禁止写 `~/Library/Application Support`，可临时 `HOME="$PWD/.runtime_home"`；正常桌面不需要。
> 本机 Godot 4.8 导出模板目录为空，因此交付**可运行工程**，未附三平台原生安装包（详见 §7）。

### 1.1 默认键位：不需要鼠标

| 操作 | 默认按键 | 说明 |
|---|---|---|
| 移动 + 转向 | **↑ ↓ ← →** | 8 向归一移动；**按哪个方向，大肥鱼就朝哪个方向**，同时决定技能方向 |
| 十二技能 | **A S D F G H Q W E R T Y** | 与 12 个槽位一一对应，按「初阶 → 进阶 → 高阶 → 禁式 → 终式」排列 |
| 闪避 | **空格** | 3.5m 位移、0.29s 总时长、0.19s 无敌帧、1.45s 冷却；可取消技能后摇 |
| 交互 / 传送门 | **Enter** | 靠近传送门后进入下一层（原 F 已让位给技能 4） |
| 暂停 / 设置 | **Esc** | 或点击右上角暂停按钮 |

- **朝向规则**：待机/移动时按住方向键即转向；按住方向键同时按技能会先转向再出招；动作与闪避期间锁定方向，收招后恢复方向键转向。没有鼠标瞄准、没有准星吸附、没有目标锁定。鲸鱼女仆立绘左右移动会镜像；HUD 左上角**朝向罗盘**实时指示 8 向朝向（配合方向键与技能方向）。
- **19 项可重映射**：4 个移动 + 闪避 + 12 技能 + 交互 + 暂停。**设置 → 操作键位** 可逐项改键，冲突自动交换旧绑定，一键恢复默认；HUD 键帽、菜单技能格、暂停速查、传送门提示均动态读取当前绑定。
- **固定手柄映射**：左摇杆移动 · A/X/Y/B = 技能 1–4 · LB/RB = 技能 5/6 · LT/RT = 技能 7/8 · 十字键上/下/左/右 = 技能 9–12 · L3 闪避 · Back 交互 · Start 暂停。
- **输入缓冲 0.16s**：动作收招最后 0.16s 内按下的任意技能或闪避会被缓存，并在收招结束瞬间无缝接出。
- **极限闪避**：敌人命中判定的同一帧处于闪避无敌帧 → 0.25s 慢动作、镜头/FOV 脉冲、大招充能 +10；持有「闪避反击」时下一击 +45%/+80% 伤害并缩短其他技能冷却 1.5/2.5 秒。
- UI / 奖励 / 暂停打开时战斗输入被屏蔽并清理残留动作；窗口失焦不会卡住方向键或技能键。

---

## 2. 玩法内容

### 2.1 一局流程（约 5–8 分钟，待真人试玩校准）

主菜单 → 选择大肥鱼职业并预览十二式 → **余烬前厅**（4 游魂 + 2 虚瞳咒者）→ 三选一 →
**断桥回廊**（5 游魂 + 2 虚瞳咒者 + 1 玄铁重卫）→ 三选一 →
**祭坛守卫**（2 深渊祭司 + 2 游魂 + 1 虚瞳咒者）→ 三选一 →
**深渊王座**（深渊领主·巴洛尔，三阶段）→ 远征报告（评级 / 统计 / 精华）→ 永久刻印 / 再次挑战。

- 清空非 Boss 房：结算护盾 + 弹出 **三选一「深渊回响」**（至少 2 个行为型刻印选项）→ 选择后获得刻印并生成传送门 → 走近按 `Enter`（HUD 会显示当前绑定）进入下一层。
- 也可以「不取刻印 · 回复 8 生命」。清房护盾 `8 + 壁垒刻印等级 × 4`。
- 旧版《火柴人：深渊远征》存档：首次启动会从旧 `app_userdata` 目录自动搬迁；**进度、精华、设置保留，旧键位重置为新的 19 项默认方案**。

### 2.2 主角：DeepSeek 鲸鱼女仆「大肥鱼」（按参考图重做 + 三种穿搭）

参照用户提供的蓝发鲸鱼女仆图重做：**深蓝→青绿渐变长发、蓝色大眼、白色蕾丝发饰、鲸鱼耳饰、蓝白女仆装、围裙鲸鱼刺绣、鲸尾、白袜蓝鞋**。`tools/generate_chibi_sprites.py` 从 `art/player/reference.webp` 抠出透明角色（528×680，去除右上角视频播放按钮），再生成三套可辨穿搭：

| 职业 | 鲸鱼女仆造型与穿搭 | 色彩 | 战斗身份 |
|---|---|---|---|
| **霜鳍剑客**（剑士） | 参考图原色女仆装 + **蓝色蝴蝶结 / 蓝围裙鲸鱼 / 霜刃长剑**（背持于右手侧） | 冰蓝 × 月白 | 近战 / 位移 / 剑阵；浪客身法：闪避冷却 −0.10s |
| **星炮枪手**（枪手） | **琥珀金蝴蝶结 / 琥珀围裙鲸鱼 / 黄铜护目镜 / 琥珀飘带围巾 / 双手星环双炮** | 炽金 × 暖橙 | 远程 / 穿透 / 弹幕；星炮校准：暴击率 +4% |
| **熔岩拳手**（拳手） | **赤焰蝴蝶结 / 赤焰围裙鲸鱼 / 一对超大熔岩重拳套**，鲸尾保留 | 珊瑚橙 × 熔岩红 | 近身 / 控制 / 浮空；熔岩体魄：受伤 −6%，重击系削韧 +15% |

- **2.5D 相机朝向立绘 + 3D 场景**：`FishRig` 把立绘放在始终正对相机的 billboard 平面上（自行推导 1.7px 描边，无需额外贴图），并叠加受击闪白、无敌金色光泽、地面软阴影与金色符环。左右移动时自动镜像；**HUD 左上角的朝向罗盘**显示真实 8 向朝向，避免相机朝向立绘在上下方向产生歧义。
- **动作与反馈**：待机呼吸/摇摆、移动小跳、受击震退/闪白、倒地、闪避前倾；9 类技能动作（`swipe / spin / dash / uppercut / slam / shoot / cast / roar / ultimate`）通过前倾、旋转、跃起、下砸、后坐与挤压拉伸完成；命中仍通过统一 HitEvent 闪白/火光/伤害数字/顿帧。
- **残影池同步重做**：冲刺/闪避残影改为同一鲸鱼女仆剪影（大头 + 长发 + 女仆裙 + 双腿 + 鲸尾），不再出现旧火柴人或鱼形残影。
- 主菜单左侧预览在三职业间切换同一只鲸鱼女仆的穿搭；右侧「十二式 · 十二键」按 3×4 排列，初阶→终式，H 起技能带金色「无敌」标注。

### 2.3 十二式技能阶梯（3 职业 × 12 = 36 个 SkillData）

| 阶 | 键 | 霜鳍剑客 | 星炮枪手 | 熔岩拳手 |
|---|---|---|---|---|
| 初阶 | **A** | 潮刃·起势（短 CD 横斩） | 疾风连射·单发 | 连环重拳·刺拳 |
| 初阶 | **S** | 潮刃·回锋（反手宽斩） | 疾风连射·双发 | 连环重拳·摆拳 |
| 初阶 | **D** | 潮刃·终式（旋身横斩 + 火星） | 疾风连射·三连爆射 | 连环重拳·崩拳（小熔岩） |
| 进阶 | **F** | 裂空上挑（浮空 / 2 帧冲击帧） | 磁轨贯穿（19m 直线） | 升龙破空（浮空 / 2 帧） |
| 进阶 | **G** | 瞬影突进（冲刺 + 延迟裂隙） | 战术滑铲（冲刺 + 3×3 散射） | 彗星冲拳（冲刺 + 音爆） |
| 进阶 | **H** | 旋风剑舞（7 段 360°） | 高爆集束（手雷 + 双集束子雷） | 飓风扫堂（聚怪 + 击飞） |
| 高阶 | **Q** | 震地裂斩（直线裂地 / 碎石） | 火箭重炮（白烟火箭 + 大爆炸） | 崩山震地（环形熔岩 / 碎石） |
| 高阶 | **W** | 霜轮乱舞（五段霜刃 + 满月斩） | 回旋鱼雷（三枚扇形爆弹） | 怒涛连打（六连打 + 收式重拳） |
| 高阶 | **E** | 星潮裂隙（三道直线裂隙 + 环斩） | 星环弹幕（三波放射弹幕） | 鲸尾回旋（聚怪 + 鲸尾击飞） |
| 禁式 | **R** | 千刃潮生（16 剑雨 + 巨剑） | 轨道齐射（六道贯穿光柱） | 怒海崩拳（三线拳墙 + 海啸） |
| 禁式 | **T** | 沧溟剑域（九道剑轮 / 8.5m 剑域） | 天基炮阵（九门轨道炮 / 全域光雨） | 天地熔炉（全域熔岩柱 / 7.5m 爆发） |
| 终式 | **Y** | 万剑归宗（全屏剑雨 + 鲸落星海） | 苍穹轰炸（全屏弹雨 + 核心轰炸） | 陨星天降（全屏陨星 + 熔岩炼狱） |

- **递进设计**：初阶 3 式冷却短、起手快（0.55–1.6s CD）；进阶 3 式带位移/浮空/聚怪与 2 帧冲击帧；高阶 3 式（7–9 键）加入大范围、多段与专属新特效；禁式 `R / T` 有「禁式」横幅、镜头 FOV、径向模糊、大范围/多段攻击；终式 `Y` 是 **全屏**。
- **大范围招式 · 施放期间无敌**：每职业的 **H / Q / W / E / R / T / Y（`skill_6`–`skill_12`）** 都带 `grants_invincibility`：从起手到收招**全程无敌**——敌人命中判定直接返回 false，不扣血、不进入硬直、不打断动作，并在 HitEvent 上标记 `evaded_skill_invincible`。`A–G`（含 F 单体重击、G 位移突进）没有无敌，仍需靠闪避/走位。设计意图：让前摇/收招较长的大范围招式不被杂兵打断，同时保留 `F/G` 的贴身风险。
  - 反馈：H–Y 槽右上角常驻**金色盾徽**；施放时该槽变金并显示「**无敌**」、左上状态卡显示「**◆ 无敌施放中**」、角色脚下出现**金色符环 + 金色轮廓光泽**；首次挡下伤害时弹出「**大范围招式 · 无敌施放，伤害无效**」并触发金色光爆/音效。`tests/test_flow` 用真实流程验证：F 非无敌；H 施放中吃敌方 25 伤不扣血、不打断、`evaded_skill_invincible=true`；动作结束后同一攻击正常扣血。
- **全屏终式**：`Y` 的命中窗口是 `range 30` 的全战场圆（不是面朝扇面）：无论敌人在哪个角落，甚至背对敌人，也会逐波受击并吃到 FINISHER 终结；释放伴随**全屏能量纹样 overlay**（三职业不同图案：剑客旋转剑纹、枪手星芒光栅、拳手熔岩震环）、全屏天降光柱/爆炸、多轮伤害与 **4 帧黑白冲击帧**。`Y` 需 **充能 100**（起始 35，命中 / 击杀 / 极限闪避充能）；HUD 的 Y 槽显示百分比与充能条，释放后清零，终式命中不回充。
- 所有 12 个槽位都独立占用一个默认键，各自拥有冷却、图标（128px 单色线稿）、说明、命中窗口、SFX 与动作；没有自动普攻连段，没有鼠标左右键。
- 华丽度：`skill_1..12` 的 `tier_name()` 依次为 初阶/进阶/高阶/禁式/终式；`skill_12.is_ultimate=true` 且冷却为 0（充能门控）。`SkillLibrary.get_all()` 共 36 条。

### 2.4 Roguelite · 三选一增益（13 个刻印；8 行为型 + 5 通用）

| 刻印 | 实际效果（Lv.1 → Lv.2） |
|---|---|
| 锋刃共鸣 | 每第三次「初阶」技能（A/S/D）命中，发射穿透剑气（55% → 80% 伤害、更宽、额外削韧） |
| 破甲冲击 | 带「重击」标签技能的削韧 +45% → +80%，命中后使目标 4s/5s 内受伤 +15%/+25% |
| 余烬回响 | 爆炸技能留下 3s/4.5s 燃烧区（半径 2.4→3.2m，每 0.5s 伤害 9→13） |
| 闪避反击 | 极限闪避后下一击 +45%/+80% 伤害，其他技能冷却 −1.5/−2.5s |
| 连锁弹射 | 枪手非初阶技能命中后弹射 2→3 个近邻敌人（50%→65% 伤害，逐跳衰减） |
| 震荡余波 | 重击标签技能命中 0.35s 后，在落点生成 3.0→3.7m 二次冲击波（55%→80% 伤害，Lv.2 击飞） |
| 深渊汲取 | 每次击杀回复 5→9 生命（不超过上限） |
| 冷却回流 | 击杀随机缩减一个冷却中主动技能 2.0→3.5s（Lv.2 大招充能 +2） |
| 战意沸腾（通用） | 全伤 +12%/+24%，暴击 +5%/+10% |
| 壁垒铭文（生存） | 护盾获取 +30%/+60%，受伤 −6%/−12% |
| 深渊贪婪（收益） | 本局精华 +25%/+50% |
| 静滞回路（冷却） | 主动技能冷却 −10%/−20% |
| 轻装疾行（身法） | 移速 +8%/+16%，闪避距离 +8%/+16%，闪避冷却 −0.10/−0.20s |

> 行为刻印按**标签**工作：`basic` = 槽位 1–3，`heavy` = 所有带重击标签的招式（F/裂空、Q/震地、W/霜轮，以及各职业相应禁式），所以 12 个技能都能参与构筑。永久成长与旧版一致：生命/战意/壁垒各 5 级，精华购买，结算自动入账，失败返还 50%。

### 2.5 敌人与 Boss（沿用并保留）

| 类型 | 行为与可读预警 | 生命/韧性 |
|---|---|---|
| 游魂（近战） | 0.52s 扇形预警重斩 | 68 HP |
| 虚瞳咒者（远程） | 5.2–8.6m 游走，方向预警 → 3 发可闪咒弹 | 52 HP |
| 玄铁重卫（重型） | 震地圆形 / 直线冲撞预警，高韧甲，破韧硬直 | 172 HP / 92 韧 |
| 深渊祭司（精英） | 扇形裂隙斩 / 暗月新星圆形 / 枯萎法阵落点 | 255 HP / 112 韧 |
| **巴洛尔** | 三阶段（66% / 33%）；6 类攻击族；1.28s 阶段无敌 + 4 帧冲击帧；破防 | 1480 HP（按层缩放）/ 210 韧 |

- Boss 阶段一：暗影重斩（前方 100° 扇形）、深渊震地（自身圆形）、追踪暗球；阶段二加入狂暴冲撞（直线 + 冲刺）、地刺连击（4 次顺序圆形）、末日陨石（4 个错开落点）；阶段三缩短间隔、增加落点。
- 预警与真实命中由同一份 shape 数据驱动：同一 `AttackResolver._shape_contains()` 同时服务玩家和敌人；几何中心在预警生成时固化，不会看到与打到不一致。
- 敌人仍为深渊剪影体系（与蓝发鲸鱼女仆形成色彩/造型对比）；玩家侧为相机朝向的 2.5D 立绘（alpha 推导描边，可读性优先于「穿实体」）。

---

## 3. 从方向键到全屏终式：一条事件链

```text
方向键 / 技能键（_unhandled_input）
  ↓ 方向键 = 移动 + 朝向；松开保持
  ↓ 输入缓冲 0.16s / 闪避取消 / 朝向锁定
SkillManager.try_cast(skill_1..skill_12)       ← 唯一释放入口
  ├─ 校验：存活 / 状态 / 冷却 / Y 充能（skill_12）/ UI 屏蔽
  ├─ 成功：扣冷却（Y 清零充能）
  └─ 发出一次 cast_requested(skill)
Player._on_cast_requested(skill)               ← 唯一执行入口
  ├─ 若方向键按住则先转向 → action_dir = 当前 facing
  ├─ 锚点 = 面前方向 × skill.aim_distance（不用鼠标）
  ├─ CombatStateMachine: IDLE/MOVE → ACTION
  ├─ H–Y 大范围招式 → grants_invincibility：整段动作 is_invincible=true、金环/金盾/无敌标签
  └─ AttackResolver.begin_skill(...)            ← 只负责规则
       命中窗口 / 多段去重 / 冲刺逐帧扫掠 / 延迟区域 / 弹道 / 燃烧区 / 增益触发
       ↓ 命中成立
     HitEvent { attacker,target,damage,hit_position,hit_direction,hit_level,... }
       ↓ CombatFeedbackManager.dispatch(hit)（幂等）
        ├─ VFXPoolManager：光暴 / 冲击环 / 巨石 / 鲸鱼女仆残影 / 动态光源
        ├─ AudioManager：分层命中音
        ├─ HitstopManager：分级合并停顿 + 极限闪避慢动作
        ├─ PostProcessDirector：冲击帧 / 色散 / 热浪 / 径向模糊 / **终式全屏 overlay**
        ├─ CameraRig：屏震 + FOV 脉冲 + 朝向前瞻
        ├─ DecalManager / 伤害数字池
        └─ SkillManager 充能、GameManager 统计
```

- **规则与表现分离**：`AttackResolver` 不依赖任何粒子节点；9 个技能 + 终式的视觉全部经 `SkillFX.play_event()` 或 `play_hit_fx()` 进入统一对象池。
- **键盘朝向**：`Player._face_move_input()` 在 `_update_aim()` 和施法前调用；`action_dir` 在动作期间冻结，冲刺终点由 `AttackResolver.dash_endpoint()` 计算。
- **多段防重复**：每个命中窗口独立 `_hit_ids`；冲刺逐帧扫掠；终式的多轮全屏圈（`circle range 30`）每轮对同一目标只命中一次。
- **统一时钟**：冷却/动作/预警/VFX/弹道共用一个缩放时标；暂停冻结、HitStop 放慢、奖励/结算停止；切房不重置冷却，充能跨房保留。
- **清理**：暂停 / 切房 / 退出均清理 HitStop、后处理（含终式 overlay）、镜头、待判区域、预警、弹道、燃烧区、贴花、伤害数字和池残留。

### 3.1 核心文件地图

| 路径 | 作用 |
|---|---|
| `autoload/game_manager.gd` | 单局状态、生命/护盾/精华、增益统计、结算、职业被动（剑客闪避 CD / 枪手暴击 / 拳手减伤） |
| `autoload/skill_manager.gd` | 12 槽位技能表、冷却/充能、唯一 `try_cast → cast_requested`、击杀冷却回流 |
| `autoload/attack_resolver.gd` | 权威判定：技能/敌人攻击、Telegraph、延迟区、弹道、燃烧区、增益触发、`front`/`aim_offset` 锚点 |
| `autoload/combat_feedback_manager.gd` | 唯一 HitEvent 分发、伤害数字池、贴花请求、镜头/停顿/后处理/音效请求 |
| `autoload/post_process_director.gd` | 唯一全屏后处理（CanvasLayer 5，UI 之下）；新增终式 overlay：`request_ultimate_visual(style,color,duration)` |
| `autoload/vfx_pool_manager.gd` | 光源 16 / 光暴 28 / 曳光 28 / 冲击环 22 / 丝带 28 / 石屑 56 / **鲸鱼女仆残影 8** / 5 类 GPU 粒子池 |
| `autoload/decal_manager.gd` | 80 个 Decal 环形池（高 48 / 流畅 24），HDR 炽热 → 焦痕 → 淡出 |
| `autoload/save_manager.gd` | 原子写盘；v1→v2→v3 迁移（v3 重置 12 技能键位）；旧游戏名存档目录迁移 |
| `scripts/core/input_setup.gd` | 19 个动作、默认键位、手柄映射、键帽文本；方向键/空格/Enter 可读标签 |
| `scripts/core/skill_data.gd` | SkillData：`tier_index()/tier_name()/slot_label()`，`aim_distance`，`is_ultimate`，**`grants_invincibility`（H–Y）** |
| `scripts/player/player.gd` | 方向键移动/朝向、12 槽单入口、缓冲、闪避取消、受击；**`is_invincible()` 覆盖闪避无敌帧 + H–Y 施放全程无敌**；没有鼠标瞄准或连段记忆 |
| `scripts/player/fish_rig.gd` | **鲸鱼女仆 2.5D 相机朝向立绘**：三套穿搭 PNG、描边 shader、九类动作平面变换、金色无敌光环、地面软阴影、左右翻转 |
| `art/player/chibi_{sword,gun,fist}.png` | 参考图抠像 + 三职业穿搭成品（600×690 RGBA）；`tools/generate_chibi_sprites.py` 可重建；`reference.webp` 为用户提供原图 |
| `scripts/combat/skill_library.gd` | 36 条 SkillData 的数据源（12 槽 × 3 职业）；初阶→终式递进；4 个新技能（8–11）与新终式 |
| `scripts/combat/skill_fx.gd` | 技能视觉事件：新增 `star_rift`、`sky_barrage`、`screen_ultimate` 及原剑雨/巨剑/陨石/爆炸/轨道等 |
| `scripts/combat/buff_library.gd` | 13 个 BuffData，按标签描述触发条件 |
| `scripts/enemies/*`、`scripts/rooms/*` | 敌人数据/造型/AI/受击/Boss 阶段；玄武岩场景与 CameraRig（无鼠标前瞻，改为朝向前瞻） |
| `scripts/ui/*.gd` | 主菜单（12 技能 3×4 格 + H 起「无敌」标）、HUD（12 槽 + 闪避 + tier 标头 + **金盾徽 / 无敌槽 / 朝向罗盘 / 无敌施放中**）、奖励、暂停、结算、设置、刻印 |
| `shaders/chibi_sprite.gdshader` / `chibi_shadow.gdshader` | 立绘采样、alpha 推导描边、受击闪白、无敌金边/光泽；地面软阴影 |
| `shaders/post_process.gdshader` | 热浪/色散/径向模糊/冲击帧/危险边缘 + **终式全屏纹样**（3 种风格） |
| `tools/*.py` | PBR / VFX / 贴花 / 旧 31 图标 / **新 12 个高阶技能图标** / **chibi 立绘与金环** / 64 SFX + 3 BGM + 环境音 |

---

## 4. 画面 / 音效 / 性能

### 4.1 画面与职业识别
- **Forward+**：ACES Filmic 曝光 0.98、选择性 HDR Glow、体积雾、SSAO、极致档 SSIL、软阴影；玄武岩与石墙 PBR；暖/冷双向补光。
- **角色**：按用户参考图制作的蓝发鲸鱼女仆（2.5D 相机朝向立绘，由 3D 场景、描边、闪白、阴影、金环和全屏后处理共同包裹）；**职业穿搭分别提供霜刃长剑、黄铜护目镜 + 星环双炮、熔岩重拳套**，并分别把蝴蝶结与围裙鲸鱼换成冰蓝 / 琥珀 / 赤焰。
- **HDR 明度阶梯**：A/S/D 初阶 → F/G/H 进阶 → Q/W/E 高阶 → R/T 禁式 → Y 终式；终式有独立全场 overlay 与 4 帧冲击帧。
- **终式全屏 overlay**：`PostProcessDirector` 在现有后处理 pass 内增加 `ult_strength / ult_time / ult_style / ult_color`：剑客旋转剑纹、枪手星芒光栅、拳手熔岩震环；只作用于 3D 画面，**HUD 位于 CanvasLayer 20，保持清晰不被染色**。它由所有玩家伤害的真实事件驱动，不参与任何伤害判定。
- **预警可读性**：危险区用 shape + 扫线 + 边框，不只靠红色；玩家高光与敌人紫/橙/红/紫红剪影形成对比；HUD 在 16:9 安全区内。
- **无敌可读性**：H–Y 槽右上角金盾徽常驻；施放瞬间金环符阵 + 角色金边 + 槽位「无敌」+ 左上「◆ 无敌施放中」+ 首次挡伤浮字，确保「为什么没掉血」一眼可见。HUD 左上还新增圆形**朝向罗盘**（指针 = 当前 facing），配合左右镜像的立绘，8 向转向都清楚。

### 4.2 新技能特效补充
- `star_rift`：三道/多道带角度的星潮裂隙，各含双层曳光 + 大型丝带弧 + 地裂贴花 + 点光 + 火花。
- `sky_barrage`：天穹垂直光柱 + 爆闪 + 冲击环 + 碎石 + 烟尘 + scorch 贴花；用于禁式与终式。
- `screen_ultimate`：风格化全屏 overlay + 镜头 FOV/震动 + 全战场天降光柱 + 多轮丝带/冲击环/熔岩爆裂 + 终局白环。
- 旧有特效链（`sword_arc / arc_barrage / sword_summon / ground_crack / shockwave / rail_fire / rocket / explosion_big / meteor / airburst_rings / dust_ring` 等）全部复用；9 个动画姿态由 FishRig 按 `skill.animation` 驱动。

### 4.3 设置与可访问性（全部即时生效并写盘）
- 5 个音量滑块（主/BGM/SFX/UI/环境）；画质三档（极致/高/流畅）：贴花 80/48/24、光源 16/16/12、粒子 ×1.35/×1.0/×0.65、雾/SSIL/SSAO/阴影。
- 辉光 0–200%、屏震 0–150%（0 即关闭）；冲击帧 开启 / 仅大招 / 关闭；色散 / 径向模糊独立开关；全屏；显示真实判定范围；真实判定调试显示。
- **19 项键位**重映射，冲突自动交换，恢复默认键位。设置面板可滚动，支持纯键盘操作；主菜单帮助条/暂停速查/HUD 教程条均更新为方向键 + A–Y 十二键方案。
- 低血量：`PostProcessDirector` 危险边缘脉冲 + HUD 文字；不使用整屏红。

### 4.4 对象池与预热
- 光源、光暴、曳光、冲击环、丝带、**鲸鱼女仆残影**、石屑、GPUParticles、伤害数字、Telegraph、调试形状全部池化；池满按优先级/最旧替换。
- 启动黑幕期间 `VFXPoolManager.warm_up_shaders()` 触发同一批节点/材质；并预热后处理（含 `request_ultimate_visual` 三种风格）与 6 类贴花；随后清空。
- 本机（Apple M4，1600×900，高画质）窗口巡游未见崩溃或 SCRIPT ERROR；**尚未做跨硬件/长时间压测/PSO 计时**，见 §7。

### 4.5 可复现资产
```bash
PY=/Users/lu/.dsh/dsh-runtimes/dsh-primary-runtime/dependencies/python/bin/python3
$PY tools/generate_textures.py       # 玄武岩/石墙 PBR
$PY tools/generate_vfx_textures.py   # 13 VFX + 6 Decal + 31 个旧图标
$PY tools/generate_skill_icons_v2.py # 新增 12 个高阶技能图标（skill_{sword,gun,fist}_{7..10}.png）
$PY tools/generate_chibi_sprites.py  # 参考图抠像 + 三职业鲸鱼女仆立绘 + 无敌金环
$PY tools/generate_audio.py         # 64 SFX + 3 循环 BGM + 1 环境音
```
- 新图标：128×128 透明底白色单色 glyph，4× 超采样、Pillow 生成、可重复运行；HUD/菜单按职业 accent 着色。旧 1–6 号图标继续用于初阶→禁式旧技能（映射 1→1, 4→2, 5→3, 6→4, 7→5, 12→6）。
- 鲸鱼女仆立绘：`generate_chibi_sprites.py` 读取用户提供的 `art/player/reference.webp`，颜色键去除纯色背景并挖掉右上角播放按钮，居中到 600×690 透明画布；随后以 3× 超采样手绘三职业穿搭（剑客霜刃、枪手护目镜/围巾/双炮、拳手熔岩重拳套）与 `aura_ring.png`。生成结果完全确定、可重复运行。
- 其余美术/音频全部程序化；没有外部下载素材。

---

## 5. 测试与实机截图

### 5.1 自动化（headless，可重复）

```bash
bash tests/run_all.sh        # core → flow → content；当前约 3–4 分钟
# 单独：
HOME="$PWD/.runtime_home_flow" /Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/test_flow.tscn
```

| 套件 | 覆盖点 | 当前结果 |
|---|---|---|
| `tests/test_core.tscn` | 36 SkillData（每职业 12 槽、tier 名称、唯一 id、**H–Y `grants_invincibility`/`invincible` 标签/【无敌】文案、A–G 不受保护**、全屏终式 range 30、图标/描述/冷却/命中窗/音效存在）；13 Buff、4 房间、三档画质；HitStop；PostProcess（含终式 overlay）；Decal/光池；CameraRig；SkillManager 单入口/12 槽/充能/冻结；**19 动作默认键位（方向键/ASDFGHQWERTY/空格/Enter）、无鼠标默认绑定、冲突交换、v1/v2 存档迁移**；写盘/Meta | **1447 通过 / 0 失败** |
| `tests/test_flow.tscn` | 真实主场景：三职业预览、设置/刻印浮层；**方向键转向 + 无鼠标施法方向**；A/S/D 三段独立初阶技能真实命中/伤害/冷却/HitStop；F 重击 + 缓冲接 G 突进；空格闪避取消；极限闪避；**大范围无敌：F 非无敌、H 施放中挡下 25 伤（不扣血/不打断/`evaded_skill_invincible`）、动作结束后同一攻击正常扣血**；清房/三选一/传送门/跨房冷却；Boss 三阶段、6 类攻击、无敌期拒伤；Boss 死亡→结算→存档；回菜单清理；暂停/设置/重开/放弃 | **182 通过 / 0 失败** |
| `tests/test_content.tscn` | 三职业 × 12 槽全部经 `debug_force_action → try_cast → cast_requested` 单入口启动、正确技能、扣冷却/耗充能、回中立、真实伤害（动态等待延迟部分）；**全屏终式同时命中两个对角远点**；8 个行为刻印与枪手燃烧区/弹射 | **238 通过 / 0 失败** |

**最终全量结果：`SUITE_OK`，1447 + 182 + 238 = 1867 通过 / 0 失败**；三个日志 `SCRIPT ERROR` / `Parse Error` 均为 0，原始日志见 `tests/artifacts/`。

原始结果已写入 `tests/artifacts/` 与 [`docs/TEST_REPORT.md`](docs/TEST_REPORT.md)。测试使用隔离 `HOME` 避免真实存档；`Main` 的所有交互都能走真实按键路径，测试只额外使用 `debug_force_action` / `debug_set_aim` 直接进入同一施法/转向入口。

### 5.2 窗口巡游与截图（非 headless，Forward+，1600×900）

- `tests/final_capture.tscn`：按完整流程拍 **新版菜单三职业 → 刻印/设置 → 战斗待机（含朝向罗盘/金盾徽）→ 潮刃命中 → 裂空上挑 → 旋风剑舞 → 霜轮乱舞 → 千刃潮生 + 无敌挡伤（金环/「无敌」槽/浮字，HP 120→120）→ 全屏终式（overlay + 真实冲击帧）→ 暂停 → 奖励 → 传送门 → Boss → 结算**，共 19 张 `new_*.png`；脚本等待启动黑幕 alpha<0.02 后再拍菜单，逐帧轮询后处理 `impact` uniform 捕捉真实 4 帧黑白冲击。
- 旧 `tests/visual_capture.tscn`、`tests/impact_probe.tscn` 也已更新到 12 槽（skill_1/4/5/6/12），用于回归。
- 本机输出在 `tests/screens/new_*.png`，精选图复制到 [`docs/screenshots`](docs/screenshots)。截图仅能证明该机/该分辨率下的画面结果，不代表所有 GPU。
- **尚缺真人试玩**：请用 [`docs/PLAYTEST_CHECKLIST.md`](docs/PLAYTEST_CHECKLIST.md) 作为下一步验收；自动测试不能替代「好不好玩 / 顺不顺手」的主观判断。

### 5.3 手动重点复核
1. 主菜单三职业：蓝发鲸鱼女仆造型切换（蓝蝴蝶结+霜刃剑 / 琥珀蝴蝶结+护目镜+双炮 / 赤焰蝴蝶结+重拳套）；12 格技能名称/图标/键位及 H 起「无敌」标；设置 19 键位可改；改绑后 HUD 键帽立即更新。
2. 开局：方向键转身（HUD 左上罗盘指针跟随；左右立绘镜像）；面向左按 A 向左斩；按住 ← + A 先转后斩；全程不摸鼠标。
3. 依次按 A/S/D/F/G/H/Q/W/E/R/T/Y：确认每键放对应技能、冷却遮罩、各阶横幅与华丽度提升；Y 满 100 时亮起、全屏命中、释放后清零。
4. **大范围无敌**：F 施放中不应无敌；H–Y 任一技能施放期间，让敌人打中自己，应看到金环/金色「无敌」槽/「无敌施放中」/伤害无效浮字且 HP 不变、动作不断；收招结束再吃同一招应正常扣血。闪避与极限闪避仍按原规则。
5. 按空格在动作收招内取消后摇/缓冲；极限闪避慢动作与充能；清房三选一；Enter 进传送门。
6. Boss 三阶段与 6 类预警；暂停/设置/继续/重开；结算与重进存档。
7. 旧存档：从旧目录自动搬迁后进度还在、键位是新 12 技能方案（可在设置恢复默认）。

---

## 6. 需求落地对照（摘要）

| 规范 / 本轮要求 | 落地状态 | 证据 / 位置 |
|---|---|---|
| 文档 v2.1：极简剪影战斗语言、ACES/选择性 Bloom/体积雾/SSAO/SSIL、玄武岩 PBR | ✅ 保留；主角换成参考图鲸鱼女仆 | `fish_rig.gd`、`enemy_rig.gd`、`room.gd`、`generate_textures.py` |
| 命中五件套、五级反馈、HitStop 合并、镜头冲击、冲击帧/色散/热浪/径向模糊 | ✅ 自动+截图 | `HitEvent`、`combat_feedback_manager.gd`、`hitstop_manager.gd`、`post_process_director.gd`、`camera_rig.gd` |
| 多层音效、BGM/SFX/UI/Ambience 总线 | ✅ 合成资产 + 全接线 | `audio_manager.gd`、`generate_audio.py` |
| 五层编排、丝带、残影、GPU 粒子、CPU 弹地石屑、动态光池、贴花冷却池 | ✅ 核心 + 鲸鱼女仆残影；GPU 碰撞为 CPU 物理池取舍 | `vfx_pool_manager.gd`、`decal_manager.gd`、`skill_fx.gd` |
| 固定斜俯视、朝向前瞻、边界、FOV 脉动 | ✅（不再读取鼠标） | `camera_rig.gd`、`room.gd` |
| **方向键移动并决定朝向、无鼠标操作** | ✅ 自动 flow 断言 + 实机 | `input_setup.gd`、`player.gd`、`test_flow.gd` |
| **12 技能键 A S D F G H Q W E R T Y；空格闪避；键位重映射** | ✅ | `input_setup.gd`、`hud.gd`、`settings_panel.gd`、`test_core.gd` |
| **主角按用户参考图重做（蓝发鲸鱼女仆）+ 三职业穿搭** | ✅ 参考图抠像 + 3× 超采样手绘穿搭 + 截图 | `art/player/*`、`tools/generate_chibi_sprites.py`、`fish_rig.gd`、`main_menu.gd` |
| **大范围招式施放期间无敌** | ✅ H–Y 全程无敌；F/G 非无敌；金环/金盾/「无敌」槽/无效浮字；单测+流程测+实机截图 | `skill_data.gd`、`skill_library.gd`、`player.gd`、`hud.gd`、`fish_rig.gd`、`test_core/flow`、`invincible_block.png` |
| **12 技能/职业，越后越华丽；终式全屏** | ✅ 36 SkillData + 新 12 图标 + 新特效 + 全屏 overlay | `skill_library.gd`、`skill_fx.gd`、`post_process.gdshader`、`test_core/content` |
| 玩家状态机、加速/减速、闪避参数、无敌可视化 | ✅（闪避无敌帧 + 大范围施放无敌 + 金环/金盾/标签） | `combat_state_machine.gd`、`player.gd`、`FishRig`、`hud.gd` |
| 数据驱动技能、单一 `try_cast`、冷却 UI、充能 | ✅ 12 槽 | `skill_data.gd`、`skill_library.gd`、`skill_manager.gd`、`hud.gd` |
| 敌人受击、轻重破防、霸体、闪白、死亡事件、数字合并 | ✅ | `enemy.gd`、`enemy_rig.gd` |
| Boss 三阶段、六类预警、血条、破防 | ✅ | `boss.gd`、`hud.gd` |
| 三选一、行为改变、构筑、8 核心增益、13 刻印 | ✅ | `buff_library.gd`、`reward_panel.gd`、`attack_resolver.gd` |
| HUD/冷却/动态键位/充能/Boss条/宽屏安全区/设置 | ✅（HUD 12 槽 + tier 标头） | `hud.gd`、`settings_panel.gd` |
| 三档画质、对象池预算、事件链、预热 | ✅ 核心；跨硬件与 PSO 见 §7 | §4、§5 |
| 阶段流程与最终验收 | 🟡 全部内容可玩；真人试玩、原生打包与压测仍待 | §7 |

---

## 7. 已知边界与下一步

1. **没有原生安装包**：本机 Godot 4.8 的 `export_templates` 为空，未生成已签名 macOS/Windows/Linux 构建。装好 Godot 4.8 导出模板后可按 Forward+ 导出。系统 CJK 字体是运行时回退；正式发行前建议内置 OFL 中文字体。
2. **没有真人试玩与长期性能认证**：自动化证明规则与流程正确，但「好不好玩、是否顺手、不同硬件上是否 60–144fps」没有认证。`docs/PLAYTEST_CHECKLIST.md` 是下一步工具；本轮未做跨硬件/4K/21:9/Medium/Ultra 的全量截图回归。
3. **主角是相机朝向的 2.5D 立绘，不是可 360° 旋转的 3D 模型**：按用户要求优先还原参考图外观，左右移动会镜像立绘，上下方向由动作/VFX 与 HUD 朝向罗盘表达；没有单独的背面/侧面立绘。原图为 552×716 的 webp，抠像后生成 600×690 三套 PNG；在 4K 大屏上可能看到位图边缘，描边由 alpha 采样生成而非 X-Ray 穿墙。若后续需要完整 3D 角色，可保留 `FishRig` 接口，替换为真实骨骼模型。
4. **GPU 粒子碰撞取舍**：弹壳/碎石用确定性 CPU 物理池（56 个实例：重力/弹力/阻尼/碰撞/次级火花）+ GPUParticles 视觉层；没有字面意义的 `GPUParticlesCollisionSDF` 地面碰撞。
5. **手柄**：默认映射已扩展到 12 技能（见 §1.1），但改键 UI 只覆盖键盘/可选鼠标；没有手柄专用改键界面或死区设置。
6. **技能平衡**：12 技能/职业、冷却与伤害按现有敌人血量做过一轮静态调整（content 三职业全技能实测可命中），但未做多轮真人难度曲线调参；R/T/Y 在高密度怪物房可能较强。
7. **旧版内容命名**：`SkillData.id` 保留 `sword_basic_1` / `sword_skill_1` 等稳定 id（测试与存档标识），槽位已重排为 `skill_1..skill_12`；UI 一律显示新名与新键。旧存档迁移会重置键位（v2→v3）。
8. **后续扩展**：增加技能/职业/敌人只需扩展 `SkillLibrary` 数据、`FishRig` 穿搭图与少量 `SkillFX` 事件；角色残影池、无敌金环与终式 overlay 已是独立扩展点。若换 3D 模型，保留 `_class_id / setup / begin_action / set_mode / set_locomotion / flash_hit` 接口即可。

---

*项目根目录：`/Users/lu/Documents/火柴人ds`。Godot 版本锁定 `4.8.stable.official.6b1d9928d`。全部代码、生成资产与测试记录均随工程提交。*

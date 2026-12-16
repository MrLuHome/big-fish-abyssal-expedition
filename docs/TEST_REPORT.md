# 自动化测试与实机截图复核报告 — 大肥鱼 v1.0.0

- **引擎**：Godot `4.8.stable.official.6b1d9928d`，Forward+（Metal，Apple M4 / macOS 27.3）
- **运行日期**：2026-12-17（Asia/Shanghai）
- **工程**：`/Users/lu/Documents/火柴人ds`
- **最终全量命令**：`bash tests/run_all.sh`
- **最终结果**：`SUITE_OK` — core **1447** / flow **182** / content **238**，共 **1867 通过，0 失败**；三个日志中 `SCRIPT ERROR` 与 `Parse Error` 均为 0。
- **原始日志**：`tests/artifacts/core.log`、`tests/artifacts/flow.log`、`tests/artifacts/content.log`、`tests/artifacts_run_all.log`
- **窗口巡游日志**：`tests/artifacts/final_capture.log`（exit 0，`ultimate impact=true`，`reward=true`，`invincible_block applied=false hp=120->120`）

> 「通过」指代码断言成功。headless 模式不渲染像素；视觉与构图由独立的 Forward+ 窗口巡游（`tests/final_capture.tscn`）逐张截图检查，见 §2。最后一节列出尚未完成的真实验收项。

---

## 1. 自动化套件

### 1.1 `test_core.tscn` — 1447 passed / 0 failed

| 分组 | 断言覆盖 |
|---|---|
| 数据/资源 | **36 个 SkillData**：三职业各 12 槽（`skill_1..skill_12`）；`tier_name()` 依次为初阶/进阶/高阶/禁式/终式；唯一 id；图标 128px 文件存在；描述/命中窗/合法等级/正伤害；1–3 槽带 `basic` 标签；`skill_12` 为终极、无冷却（充能门控）且至少有一个 `range ≥ 25` 的全屏命中窗；非终极均有正冷却；所有命中/施法 SFX 存在；4 个新技能图标（7–10）已导入并存在；**`grants_invincibility`、`invincible` 标签与描述里的「【无敌】」严格只出现在 H–Y（skill_6..12），A–G 一律没有** |
| 内容表 | 13 个 Buff（8 个行为型 + 5 个通用/身法/收益/冷却），每个有文案/图标/叠层；4 房间（末房 Boss）；三档画质表；三职业菜单各列 12 招 12 键 |
| HitStop | 基线恢复；低/高优先级合并；弱请求不削弱强冻结；慢动作与 HitStop 相乘；真实时间到期恢复；大量请求后基准仍 1.0；`clear()` 立即回 1.0 |
| PostProcess | 4 帧冲击帧逐帧递减归零；色散/热浪/径向模糊独立到期；清空归零且层隐藏；`impact_frames_mode=off/ultimate` 行为；色散开关；**新增终式 overlay：`request_ultimate_visual` 后 `ult_strength>0.9` 且按时衰减** |
| 贴花/光源池 | 高/流畅/极致上限 48/24/80；满池覆盖最旧且活跃不超限；切档立即隐藏超限；`clear_all`；40 次闪光请求活跃灯 ≤16；预热后不超限 |
| CameraRig | 重击屏震非零并衰减；BREAK 轻推 FOV 后回基准；`clear_feedback` 后位置回基准；`screen_shake=0` 无屏震；不再读取鼠标指针 |
| SkillManager | 单次 `try_cast` 只发一次 `cast_requested`；冷却扣减/拒绝不重复；状态不合法拒绝且不扣 CD；`skill_12` 需满 100 充能，释放清零；输入屏蔽时冷却冻结、恢复继续 |
| 键位/输入 | 19 个动作；**默认 `move_up/down/left/right = ↑↓←→`**；**A S D F G H Q W E R T Y ↔ skill_1..12**；空格闪避；Enter 交互（F 不再冲突）；Esc 暂停；**所有默认绑定均为键盘（无鼠标默认）**；事件捕获；改绑冲突自动交换（skill_1→F 时 skill_4 得旧 A）；标签即时更新；reset 恢复全部新默认；每个动作有中文标签 |
| 存档迁移 | v1 平面音量迁移；**v2 → v3：保留 meta/settings，重置为新的 19 项默认键位**；原子写盘、读回、购买升级、扣费 |

### 1.2 `test_flow.tscn` — 182 passed / 0 failed

真实 `main.tscn` + 自动加载 + 场景树/物理/信号/控件（headless，仍运行全部 GDScript 与 UI）关键断言：

1. 启动到主菜单；三职业切换菜单预览 `FishRig`（`sword→gun→fist`）；设置/刻印浮层打开/关闭并恢复菜单可见与焦点。
2. `start_run("sword")`：6 敌人、HUD 可见、房间 0、RUNNING。
3. **键盘方向 = 朝向**：逐个按 `move_left/up/right/down`，`aim_dir` 与 `get_facing_dir()` 在 3 个物理帧内对齐；**按住 ↑ 时按 skill_1，`action_dir.z < -0.9`**——没有鼠标，技能方向完全来自方向键。
4. **大范围招式施放无敌**：先按 F（裂空上挑）确认 `is_invincible()==false`；再施放 H（旋风剑舞），确认 `is_invincible()==true`；直接以 `receive_enemy_hit` 投喂 25 点敌方 HitEvent → 返回 false、HP 不变、动作仍 ACTION、`metadata.evaded_skill_invincible=true`；待动作收招回到 IDLE 后 `is_invincible()==false`，再投喂 8 点伤害 → 正常扣血并进入硬直。该段使用真实 Player/GameManager 状态机与 HitEvent。
5. **初阶三式是三个独立技能**：A/S/D 分别执行 `sword_basic_1/2/3`；各自单次 `cast_requested`、各自进入冷却；真实命中伤害为 16/26.4、19、35 档；HitStop 触发时 `action_elapsed` 在 0.055–0.11s，与 0.075s 命中帧对齐。
6. **输入缓冲**：F 重击收招最后 ≤0.15s 按 G（skill_5），不立刻重复施放、`buffered_slot=skill_5`；动作结束后无缝接出 `sword_skill_1`，仍只发一次 cast；G 冷却开始。
7. **闪避取消**：Q 震地裂斩收招窗口内按空格 → 立即 DODGE、无敌帧生效、有冷却；AttackResolver 中该技能待判被移除；3.5m 位移后回 IDLE。
8. **极限闪避**：DODGE 无敌帧内接收敌方 HitEvent → 不扣血、`perfect_dodges+1`、慢动作通道 active、`empowered_mult=1.45`、其他技能冷却缩短；随后真实受伤 → 扣血、HITSTUN、恢复。
9. **清房**：真实 `Enemy.apply_hit + CombatFeedbackManager.dispatch` 击杀；`kills` 不重复计数；清房只置位一次；RUNNING→REWARD；护盾增加；3 张奖励卡；`input_blocked=true`。
10. 选卡 → buff 叠层、REWARD→RUNNING、输入解锁、传送门激活；此前技能冷却保留；靠近传送门 `near_portal` 置位；`interact_pressed` → 房间 1（8 敌含 heavy），冷却不重置、不增加。
11. 依次推进房间 2（精英）、房间 3（Boss）；每房索引/清房标志正确。
12. **Boss**：阶段 1；60% → 转阶段（无敌、HitEvent 升级 BREAK、`impact_frames≥4`、STAGGER、后续序列）；无敌期再打被拒且不扣血；等后进入阶段 2、韧性回满；30% → 阶段 3。6 类攻击逐一 `_begin_attack`：均生成 Telegraph/延迟区/追踪弹/待发序列；`cancel_owner(boss)` 后可见预警清零。
13. **Boss 死亡**：立即 `is_alive=false`、再打被拒；`room.cleared` 恰好 1 次；约 2s 演出后进入 result；victory=true、评级合法、击杀≥20、职业正确；runs/wins +1、essence>0、best_time>0、最佳评级写入；`Engine.time_scale=1`、HitStop 非 active、后处理不可见。
14. 返回主菜单：flow=menu、HUD 隐藏、player/room 清空、新菜单预览 rig 存在、run_state=MENU、input_blocked=false、菜单精华与存档一致、无后处理残留。
15. **暂停 / 设置 / 重开**：fist 开局；暂停冻结（2.0s 冷却 0.25s 真实时间内不变）；设置往返；恢复后冷却继续；暂停中重开同职业 → 旧 Player 释放、新 Player 满血、冷却重置；暂停/放弃 → 失败结算。

### 1.3 `test_content.tscn` — 238 passed / 0 failed

- 三职业每职业 12 槽（36 个）逐一走 `debug_force_action → SkillManager.try_cast → cast_requested → Player._on_cast_requested → AttackResolver`（同一真实入口）：
  - 只发 1 次 cast；进入 ACTION；执行正确 `skill.id`；非终式扣冷却；终式清零充能；动作结束回中立；对高血量训练靶造成真实伤害（动态等待由最后命中时刻 + delay 推导，最长 2.4s）。
- **全屏终式专项**：把两个敌人分别移到 `(-10.5,-6.5)` 与 `(10.5,6.5)` 两个对角，鱼在原点且面向正前——按 Y 后两者都掉血 >10；证明全屏不依赖面朝方向。每职业各测一次。
- **8 个行为刻印实测**：
  - 锋刃共鸣：A/S/D 三轮初阶命中，第三次 `hit_resolved` 出现 `attack_type=buff_blade_wave`；
  - 破甲冲击 + 震荡余波：F 重击命中后目标 `_vuln_remaining>0`、`get_damage_taken_mult()>1`，并出现 `fx=shock_after` 的延迟区域；
  - 深渊汲取 + 冷却回流：击杀回血、随机削减冷却中的主动技能；
  - 余烬回响：gun skill_6 爆炸后 `burn_zones>0`；
  - 连锁弹射：gun skill_7 命中后出现 `attack_type=gun_bounce` 的弹射命中。
- 训练靶旁的其他敌人也设为高血量且冻结 AI，避免新的全屏终式在测试中提前清房导致套件中断。

### 1.4 可重复运行

```bash
cd /Users/lu/Documents/火柴人ds
bash tests/run_all.sh     # 隔离 HOME：.runtime_home_core / _flow / _content
```

三个场景使用各自的 `HOME`，不会污染真实存档；`tests/screens` 为忽略的截图输出目录，`tests/artifacts/*.log` 与 `tests/artifacts_run_all.log` 留档。测试里 `Main` 的交互全部可由真实按键触发，仅用 `debug_force_action` / `debug_set_aim` 直接进入同一施法与转向入口。

---

## 2. 窗口巡游与截图复核（Forward+，1600×900，高画质）

`tests/final_capture.tscn`（`HOME="$PWD/.runtime_home_capture" Godot --path . res://tests/final_capture.tscn`，exit 0）实际跑完：
主菜单（三职业鲸鱼女仆）→ 深渊刻印 → 设置 → 开局 → 待机（朝向罗盘/金盾徽）→ 潮刃命中 → 裂空上挑 → 旋风剑舞 → 霜轮乱舞 → 千刃潮生 + 无敌挡伤 → 万剑归宗（全屏 overlay 与 4 帧冲击帧）→ 暂停 → 清房三选一 → 传送门 → Boss → 结算；共 **19 张** `new_*.png`，全部精选在 `docs/screenshots/`。

**截图能确认的事实（仅限本机此分辨率/画质）**
- **参考图造型已落地**：蓝发鲸鱼女仆（深蓝→青绿渐变发、蓝色大眼、白色蕾丝发饰、鲸鱼耳饰、蓝白女仆装、围裙鲸鱼、鲸尾、白袜蓝鞋）在菜单与战斗中清晰可见，三职业穿搭可一眼区分：
  - 剑客 = 参考原色 + 蓝色蝴蝶结 + 霜刃长剑；
  - 枪手 = 琥珀金蝴蝶结/围裙鲸鱼 + 黄铜护目镜 + 琥珀飘带围巾 + 双手星环双炮；
  - 拳手 = 赤焰蝴蝶结/围裙鲸鱼 + 一对超大熔岩重拳套。
- **菜单**：12 格技能按「初阶 → 终式」四行三列；H–Y 的提示带金色「· 无敌」与标题栏「H 起无敌 · 初阶 → 终式」；三职业切换时造型与文案同步更新（subtitle 已改为「鲸鱼女仆 / 蓝白女仆装 / 霜刃长剑」等，不再使用旧鱼/旧船长文案）。面板与文案完整未溢出。
- **HUD**：12 槽 + 独立闪避槽、初阶/进阶/高阶/禁式/终式标头、冷却数字、Y 充能百分比；H–Y 槽右上角金盾徽；左上状态卡新增**朝向罗盘**（指针跟 aim_dir；截图待机时为朝上）；无敌施放时该槽变金显示「无敌」、状态卡显示「◆ 无敌施放中」。
- **无敌施放实拍**（`new_invincible_block.png`）：千刃潮生施放中，角色脚下金色符环 + 金色轮廓；R 槽显示「无敌」；左上「◆ 无敌施放中」；左下浮字「大范围招式 · 无敌施放，伤害无效」；日志记录 `invincible_block applied=false hp=120->120`。流程测试另证明 F/G 不无敌、收招结束后同一攻击正常扣血。
- **战斗**：鲸鱼女仆剪影残影（不再出现旧火柴人或鱼形残影）；F 重击冲击环/伤害数字；H 旋风剑舞 7 段刀环；W 霜轮乱舞；R 千刃潮生「禁式」横幅/剑雨；Y 全屏终式的全屏能量纹样 + 全屏光柱/剑雨 + 真实触发的 4 帧黑白冲击帧（轮询 `impact` uniform 命中）。
- **修复记录（截图驱动）**：
  1. 新立绘首次进菜单过大 → `set_display_scale(0.86)`，并把过长的标题副文案缩回单行，避免盖住头发/剑；三职业菜单截图复核完整可读。
  2. 立绘初次进入战斗时 `MeshInstance3D.render_priority` 非法赋值导致 setup 中断 → 改用材质的 `render_priority`，重拍通过。
  3. 首张菜单截图发暗（SceneRouter 揭开未完成时 `is_covered()` 已为 false）→ `final_capture` 等 `SceneRouter` alpha<0.02 并打印 `BOOT capture fade alpha=0.0`；恢复明亮。
  4. 原计划的地面朝向箭头会被女仆裙/剑遮挡，depth_test_disabled 后又会压在角色身上 → 改为 **HUD 朝向罗盘**，从根上保持 8 向朝向清晰且不污染立绘。
  5. 旧版全部经验保留：终式 overlay 降低强度/光柱数量；6 张 `decal_*.png` 预乘 alpha 修掉「发光方块」；ui/菜单/无敌反馈均在真实截图里复核。
- 日志：`final_capture.log` 无 `SCRIPT ERROR` / `SHADER ERROR` / `ERROR`。轮询 `impact` 得到 `ultimate impact=true`，奖励面板成功弹出并捕获。
- **无法由截图证明**：其他 GPU/驱动、其他分辨率、Medium/Ultra 画质表现、主观手感与长时稳定性。

---

## 3. 对照本次用户要求

| 本轮要求 | 实现与证据 | 状态 |
|---|---|---|
| **大肥鱼应该长参考图的样子** | 用户 `reference.webp` → alpha 抠像（去背景/播放按钮）→ 600×690 透明立绘；蓝发鲸鱼女仆各特征已保留；3× 超采样手绘三套穿搭；菜单/战斗截图复核 | ✅ |
| 不同角色大肥鱼穿搭不同（保留上一轮要求） | 参考原色蓝蝴蝶结+霜刃；琥珀蝴蝶结/围裙鲸鱼+护目镜+围巾+星环双炮；赤焰蝴蝶结+超大熔岩重拳套；菜单/战斗可辨 | ✅ |
| **使用大范围招式时无敌** | H–Y 共 21 个技能 `grants_invincibility=true`（每职业 `skill_6..12`），整段动作 `Player.is_invincible()`；金环+金边+金盾+槽位「无敌」+左上标签+挡伤浮字；flow 断言与实拍 `invincible_block` | ✅ |
| **立绘与朝向仍然一致** | 左右镜像 + 动作/技能 VFX 方向 + HUD 朝向罗盘（8 向）；flow 4 方向 + 按住方向施法测试 | ✅ |
| 不需要鼠标，键盘方向即朝向 | `Player._face_move_input/_update_aim`；`CameraRig` 不再读鼠标位置；flow 测试 4 方向 + 按住方向施法方向断言；全流程可纯键盘 | ✅ |
| 方向键移动 | `move_up/down/left/right = ↑↓←→`；8 向归一移动与加减速保留 | ✅ |
| asdfghqwerty 12 个技能键 | 默认 `skill_1..12` = A S D F G H Q W E R T Y；19 动作全可重映射；HUD/菜单/暂停/设置动态显示当前绑定 | ✅ |
| 空格闪避保留 | Space 闪避，3.5m / 0.29s / 0.19s 无敌帧 / 1.45s CD；保留闪避取消与极限闪避 | ✅ |
| 技能 12 个；越后面越华丽 | 36 条 SkillData（3×12）；初阶/进阶/高阶/禁式/终式；8–11 为新增技能与专属新特效/12 个新图标；12 槽全量实测 | ✅ |
| 大招全屏 | `skill_12` 三职业技能均为 `range 30` 全战场命中 + 专属终式全屏 overlay + 天降光柱/爆炸/剑雨 + 4 帧冲击帧；测试证明同时命中两个对角远点 | ✅ |
| 设计并修改 | `GameConstants`/菜单/设计文档已改为「大肥鱼：深渊远征」；`README` 有设计说明与 12 招式表；`PLAYTEST_CHECKLIST` 更新 | ✅ |

---

## 3.1 未完成 / 不应被自动化结果掩盖的事项

1. **真人试玩（原规范 §17.4）**：只有开发代理的自动断言与截图审查；没有第三方玩家评分、盲测、真实手感长期测试。请使用 `docs/PLAYTEST_CHECKLIST.md`。
2. **原生三平台构建**：本机 Godot 4.8 导出模板目录为空，没有 macOS/Windows/Linux 可执行包，也无签名/公证。
3. **性能与 PSO 微秒数据**：未做跨硬件矩阵、≥10min 可重复帧时间采集；未验证「满编敌人 + 终式 Y 连发」在目标 PC 上的帧率。启动黑幕内 `warm_up_shaders()` 已加入终式 overlay 预热，但不等于 0 卡顿认证。
4. **GPU 真实地面碰撞**：弹地碎石/弹壳仍为确定性 CPU 物理池（56 实例）+ GPU 粒子视觉层；没有 `GPUParticlesCollisionSDF` 地面碰撞。
5. **主角是 2.5D 相机朝向立绘，不是 360° 3D 模型**：左右移动镜像、8 向朝向由动作/VFX 与 HUD 罗盘表达，没有背面/侧面专绘；描边为 alpha 推导，不是 X-Ray 穿墙；原图为 552×716，4K 大屏可能看到位图边缘。
6. **多目标/逐技能打断/死亡状态施法**：逐技能全量命中已测；多目标只对全屏终式做了明确双目标断言，其他 AoE 未逐技能做多目标断言；玩家施法中被打断未逐技能自动断言，按清单手测。
7. **其他职业专项视觉截图**：窗口截图主要走剑士流程 + 三职业菜单预览；枪手/拳手 36 技能执行与伤害在 headless content 全量验证，其专属 8–11 技能特效未逐张存证。
8. **手柄**：默认映射扩展到 12 技能；无手柄改键 UI、死区设置。
9. **平衡曲线**：12 技能/职业、冷却与伤害按现有敌人血量做过静态调整并通过命中/伤害断言；未做真人难度曲线与多轮调参。R/T/Y 在怪物密集时可能偏强。
10. **旧版内容 id**：`SkillData.id` 仍保留 `sword_basic_1` / `sword_skill_1` 等稳定标识，槽位已重排为 `skill_1..skill_12`；UI 均为新名/新键。v2→v3 会重置键位，旧游戏名存档目录首次启动会被搬迁。

> 立场：自动化通过说明系统跑得通、关键规则未被破坏，不等于「好玩」或「在目标 PC 上一定 60–144 FPS」。后者需要按清单真实试玩、录帧和采集硬件数据。

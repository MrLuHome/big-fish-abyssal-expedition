# 自动化测试与实机截图复核报告

- **引擎**：Godot `4.8.stable.official.6b1d9928d`，主渲染器 Forward+（Metal，Apple M4 / macOS 27.3）
- **运行日期**：2026-12-16（Asia/Shanghai）
- **工程**：`/Users/lu/Documents/火柴人ds`
- **最终全量命令**：`bash tests/run_all.sh`
- **最终结果**：`SUITE_OK` — core 601 / flow 166 / content 109，共 **876 通过，0 失败**；三个日志中 `SCRIPT ERROR` 与 `^FAIL` 计数均为 0。
- 原始日志：`tests/artifacts/core.log`、`tests/artifacts/flow.log`、`tests/artifacts/content.log`、`tests/artifacts_run_all.log`

> 说明：这里的「通过」指代码断言成功。headless 模式不渲染像素；视觉与构图在单独的窗口巡游中检查（§2）。最后一节列出尚未完成的真实验收项。

---

## 1. 自动化套件

### 1.1 `test_core.tscn` — 601 passed / 0 failed

| 分组 | 断言覆盖 |
|---|---|
| 数据/资源 | 24 个 SkillData；三职业各 8 个动作（3 普攻段 + 5 HUD 槽）；每个动作有时长、图标、描述、命中窗口、合法等级与伤害；大招 `is_ultimate=true` 且无冷却；8 个行为型 Buff、图标/叠层；4 房间（末房为 Boss）；三档画质表；动作引用的所有 SFX WAV 均存在 |
| HitStop | 基线恢复；低优先级停顿时长/强度与高优先级请求合并；弱请求不会削弱强 freeze；慢动作与 HitStop 相乘；合并后真实时间到期恢复；大量连续请求后基准倍率仍为 1.0；`clear()` 立即回 1.0 |
| PostProcess | 4 帧冲击帧逐帧递减并归零；色散/热浪/径向模糊独立到期；清空归零且层隐藏；`impact_frames_mode=off` 时忽略所有请求、`ultimate` 时忽略非大招；色散开关关闭后请求不生效 |
| 贴花/光源池 | 高/流畅/极致档位上限 48/24/80；满池覆盖最旧且活跃数不超限；切到「流畅」立即隐藏超限贴花；`clear_all` 归零；40 次闪光请求活跃灯 ≤16（后续真实周期归还）；预热后无报错、光源数仍 ≤16 |
| CameraRig | 重击屏震非零并衰减到接近零；BREAK 轻推 FOV 后回到动态基准；`clear_feedback` 后位置与初始基准偏差 <0.05；`screen_shake=0` 时完全无屏震 |
| SkillManager | 单次 `try_cast` 只发一次 `cast_requested`；成功时扣 CD；CD 中拒绝且不重复发事件；玩家状态不合法时拒绝且不扣 CD；大招需满充能，释放清零；输入屏蔽（奖励/UI）时 CD 冻结，恢复后继续计时 |
| 键位 | 键盘与鼠标事件捕获为 binding；把 skill_1 改为 W 后原 W 动作自动换到 Q；标签立即更新；reset 恢复 WASD/Q 等默认；13 个动作都有中文名 |
| 存档 | 写盘前后 JSON 读回（精华、runs、最佳评级/时间）；用精华购买升级并正确扣费；v1 平面设置迁移到 v2 后原音量值保留；测试结束恢复默认存档 |

### 1.2 `test_flow.tscn` — 166 passed / 0 failed

真实 `main.tscn` + 真实自动加载 + 真实场景树（headless，仍运行全部 GDScript、物理、信号与 UI 控件）。关键断言：

1. 启动到主菜单；三职业切换菜单预览 rig（`sword→gun→fist`）；设置/刻印浮层打开/关闭并恢复菜单可见与焦点。
2. `start_run("sword")`：6 个敌人、HUD 可见、房间 0、状态 RUNNING。
3. **真实剑士普攻**（冻结敌方 AI 的训练靶，3000 HP 防止提前打死）：按一次左键 `cast_requested` 只发生 1 次；首次为 `sword_basic_1`；命中伤害为 16（或暴击 26.4）；`HitstopManager.hitstop_started` 触发时玩家 `action_elapsed` 在 0.055–0.11s（与 0.075s 命中帧对齐）；连击记忆指向 basic_2 → 再按为 basic_2 → 再按为 basic_3，三次按键对应三次接收；basic_3 伤害更大且连击终止。
4. **输入缓冲**：在 heavy 收招最后 ≤0.15s 按 Q，确认没有立刻多放一次、`buffered_slot=skill_1`；动作结束后自动接出 `sword_skill_1`，仍只发一次 cast 事件。Q 冷却开始。
5. **闪避取消**：Shift 震地裂斩收招窗口内按空格→立即进 DODGE，i-frames 生效并有冷却；`AttackResolver._skills` 中该动作 id 被移除；位移约 3.5m，结束后回 IDLE。
6. **极限闪避**：DODGE 状态下无敌帧内调用 `receive_enemy_hit` → 返回 false、无伤害、`perfect_dodges+1`、慢动作通道 active、`empowered_mult=1.45`、另一技能冷却被缩短（1.5s 级）。未无敌时同伤命中：扣血、进入 HITSTUN、随后恢复。测试期间使用真实 `create_timer` 与物理帧。
7. **清房**：通过 `Enemy.apply_hit(致命 HitEvent)` + `CombatFeedbackManager.dispatch` 的真实伤害/死亡结算击杀剩余敌人；`kills` 恰好增加存活数（不重复计数）；清房只置位一次；RUNNING → REWARD；获得护盾；奖励面板可见且 3 张卡；`input_blocked=true`。
8. 选第一张刻印 → 该 Buff 叠层 +1、REWARD → RUNNING、输入解锁、传送门激活；此前手动施放的 Q 冷却仍保留（reward 期间暂停计时）。把玩家放到传送门旁 → `near_portal` 置位；发出 `interact_pressed` → 转场到房间 1；8 个敌人（含 heavy）、冷却仍未重置且不增加。
9. 用同样合成击杀/奖励/传送流程推进到房间 2（精英）与房间 3（Boss）；每房房间索引和敌人清空标志正确。
10. **Boss**：入场后第 1 阶段；把血打到 60% → 进入阶段切换、`_phase_invulnerable`、`_phase_transitioning`、HitEvent 被升级为 BREAK 且 `impact_frames≥4`、`state=STAGGER`、有后续序列；无敌期间再打不扣血且 `apply_hit=false`；等待后进入阶段 2、韧性回满、可再受伤；把血打到 30% → 阶段 3。对 6 类攻击逐一 `boss._begin_attack(kind)`：都生成 Telegraph/延迟区/追踪弹/待发序列；`cancel_owner(boss)` 后全部可见预警为 0（包括独立远程方向预警与已排队序列）。
11. **Boss 死亡**：致命命中；立即 `is_alive=false`、再打被拒绝；`room.cleared` 信号**恰好 1 次**；约 2s 演出后进入 `result`；`victory=true`、评级 ∈ {S,A,B,C}、击杀数 ≥20、职业正确；`SaveManager` runs/wins 各 +1、essence>0、best_time>0；Engine.time_scale=1、HitStop 非 active、后处理不可见。
12. 返回主菜单：当前 flow=menu、HUD 隐藏、player/room 为空、新菜单预览 rig 存在、run_state=MENU、input_blocked=false、菜单精华标签与存档一致、无后处理残留。
13. **暂停 / 设置 / 重开**：开局 fist；暂停后 tree.paused=true、暂停菜单可见、输入阻塞、time_scale=1；手动设置的 2.0s 冷却在 0.25s 真实时间内完全不变；打开设置（暂停菜单隐藏、仍暂停）→ 关闭 → 回暂停；恢复后冷却继续减少。暂停中调用 `_retry_same_class` → 1s 过渡后新一局：flow=run、未暂停、职业仍为 fist、房间 0、旧 Player 已被释放、新 Player 有效、满血、HUD 可见、time_scale=1。暂停→放弃本局 → 进入失败结算。

### 1.3 `test_content.tscn` — 109 passed / 0 failed

- 对 `sword` / `gun` / `fist` 各开局，在同一个高血量训练靶上逐个尝试 **heavy / skill_1 / skill_2 / skill_3 / ultimate**：
  - 每个技能经 `debug_force_action(slot)` → `SkillManager.try_cast` 单入口；`_cast_log` 恰好 +1；进入 ACTION 且 `action_skill.id` 等于期望 SkillData；非大招冷却 >0；大招消耗充能到 0；动作结束回到非 ACTION；等待延迟部分后训练靶 HP 实际下降（确认技能路径与判定真的工作，非仅起手动画）。
- **行为刻印实测**：
  - 锋刃共鸣：挂 1 层；连续三次普攻，第三次命中后 `CombatFeedbackManager.hit_resolved` 出现 `attack_type=buff_blade_wave` 的附加命中。
  - 破甲冲击：右键重击命中后训练靶 `_vuln_remaining>0` 且 `get_damage_taken_mult()>1`。
  - 震荡余波：重击命中后 `AttackResolver._delayed_areas` 中出现 `fx=shock_after` 的延迟区域。
  - 深渊汲取 + 冷却回流：把生命设为 40 后击杀敌人 → 生命 ≥45；两个主动技能同时在 4s 冷却时击杀 → 至少一个减少约 2s（测试按差值 ≥0.8 断言，考虑其他冷却自然流逝）。
  - 余烬回响 + 连锁弹射（枪手）：高爆集束爆炸后 `burn_zones>0`；火箭重炮技能命中后 `hit_resolved` 中出现 `attack_type=gun_bounce` 的弹射命中。
  - 闪避反击在 `test_flow` 中验证（极限闪避后下一击 +45% 强化与冷却缩减）。
- 所有 18 个核心主动技能在三职业的实机测试都成功启动、刷新正确冷却/充能并造成伤害；测试中未见脚本错误。

---

## 2. 窗口实测（Forward+ / 1600×900 渲染分辨率）

运行在真实 Metal 窗口、非 headless。输出目录 `tests/screens/`（测试产物，git 忽略），精选副本 `docs/screenshots/`。

| 脚本 | 观察点 | 结果 |
|---|---|---|
| `tests/visual_capture.tscn` | 三职业菜单预览；开局；对训练靶普攻命中；重击；旋风剑舞中段；瞬影突进；万剑归宗；三选一；传送门；结算 | 13 张 `final_*.png`；无 SCRIPT ERROR；基础普攻命中两张伤害数字 16；旋风屏幕显示冷却 7.1s 遮罩与 50% 充能；菜单/结算无 HUD 残留；首轮截图发现的顶栏后残余形状定位为「先展示合成结算再开局」的测试顺序效应，调整巡游顺序后消失（正常玩家路径不复现） |
| `tests/impact_probe.tscn` | 万剑归宗终结时的全屏冲击帧 | 轮询后处理后处理 uniform `impact>0.5` 的同一帧冻结截图，确认黑白强对比画面：场景/地面压黑、巨剑爆心与余烬纯白、玩家剪影在爆心可辨；HUD 因位于后处理 CanvasLayer 之上保持清晰。根据截图亮度分布（该时刻中位亮度 0.25、90 分位 0.88）将冲击帧阈值从 0.18–0.52 调为 0.93–1.08，避免整屏白爆；同时降低巨剑光束发射宽度/爆炸半径 |
| `tests/ui_tour2.tscn` | 设置、刻印、奖励面板、传送门提示、暂停、暂停中设置、结算布局 | 文本与卡片均清晰无截断；奖励三卡、词条描述与按键图标正常；暂停统计与操作速查正常 |
| `tests/ui_boss.tscn` | Boss 阶段 1 入场与血条 | 初次截图发现 Boss 上半身被顶栏裁切；为 Boss 房设置 `follow_offset(0,11.3,8.4)`、FOV 55、`focus_bias(0,0.15,-2.15)` 后完整可见（角冠、披风、巨刃、核心），普通房保持较近的 50° 构图与鼠标前瞻 |
| `tests/visual_tour.tscn` / `visual_tour2.tscn` | 初始 3D/HUD 迭代反馈：xray 轮廓过曝、Bloom 强度、角色比例、菱形贴花/预警亮度 | 迭代修复：xray 由不透明反向壳改为深度感知 halo（避免覆盖角色主体）；Bloom 从 1.08 阈值/0.92 强度降到 1.18/0.62；丝带/光暴/点光统一降 HDR 系数；h 角色胶囊变细 25%、调整边缘光；HUD 置于后处理层之上保持清晰；Boss 房间重新取景；预警填充/边透明降低并缩窄远程预警线 |

**视觉结论（在本机、本截图中）**：角色为深色主体 + 职业色边缘光；敌人（紫游魂、橙咒者、红重甲、紫精英、红黑巨领主）可区分；三段普攻为清晰双弧丝带 + 实际命中火花/伤害数字/受击闪白；7 段旋风刀环与冷却 UI 正常；Boss 房层次清楚；无整屏糊白（除刻意的大招爆发瞬间），黑白冲击帧真正渲染为高反差画面。不能据此推断其他 GPU/驱动表现。

---

## 3. 规范 §17.3「必须进行的实机测试」对照

| §17.3 项目 | 当前证据 | 状态 |
|---|---|---|
| 对单个敌人连续用轻击、重击、大招 | content 三职业逐技能对单个高血量靶实测命中；flow 普攻三连+重击；visual_capture 截图 | ✅ 自动+截图 |
| 同时攻击多个敌人 | visual_capture 普攻两敌同时 -16；content 多弹道/范围技；flow 清房 | 🟡 截图与伤害有多目标证据，未对每个 AoE 单独做多目标断言 |
| 多段技能连续命中同一目标 | content 的旋风/滑铲/轰炸等对单靶多次命中；代码按窗口 `_hit_ids` 去重；core 未单独输出逐跳伤害次数 | 🟡 间接验证；建议补逐窗口伤害计数日志 |
| 玩家被攻击时释放技能 | 实现部分：额外有霸体的技能（heavy/Q/Shift/冲拳/大招）吃伤不硬直，普通技能被打断；flow 只自动测了非闪避受伤硬直 | 🟡 未逐技能自动断言；请按清单 C2/C6 手测 |
| 玩家在闪避、硬直、死亡状态尝试释放技能 | SkillManager 在 validate_cast 处仅允许 IDLE/MOVE；flow 覆盖闪避启动与硬直进入/恢复；死亡路径到失败结算；未显式在死亡期间按技能断言 | 🟡 门控逻辑在，建议补自动断言 |
| 多个 HitStop 请求同时发生 | core 多种组合+30 连请求；flow 真实连击触发 signal 计数 | ✅ |
| 连续释放多个大型特效 | content 三职业技能依次施放；visual_capture 依次 heavy→E→Q→R；未做长时间「连发」压力 | 🟡 |
| Boss 进入阶段切换时玩家正在施法 | Boss `_start_phase_transition` 取消 Boss 待判并设无敌；玩家技能可在转换期间继续命中后可能被无敌拒绝。未专门断言 | 🟡 请按清单 C7 手测 |
| 暂停、恢复、切房、退出时倍率/后处理/镜头归零 | flow 捕获 time_scale、HitStop、PostProcess 在结算/恢复后的归零；Camera 归零在 core 单独断言；切房后清池（core/flow） | ✅（退出=回菜单/放弃路径；强杀进程未测） |
| 冷启动首次每大招/冲击帧 Shader 编译卡顿 | `warm_up_shaders()` 启动黑幕内同管线同材质实例触发；本机窗口巡游无明显卡顿但**无 GPU 帧时间量测** | 🟡 未认证 0 卡顿 |
| Medium 与 Ultra 分别检查预警/命中/光源/轮廓 | 档位逻辑、池上限、参数切换自动测试；截图仅在「高」+1600×900；未在 Medium/Ultra 逐项视觉过 | 🟡 |

---

## 4. 未完成 / 不应被自动化结果掩盖的事项

1. **真人试玩（§17.4）**：本次只有开发代理的自动断言与截图审查；没有第三方玩家评分、没有盲测、没有真实手感长期测试。请使用 `docs/PLAYTEST_CHECKLIST.md`。
2. **原生三平台构建**：本机 Godot 4.8 导出模板目录为空，没有生成 macOS/Windows/Linux 可执行包，也无签名/公证。
3. **性能与 PSO 微秒数据**：未进行跨硬件矩阵、时限≥10min 的可重复帧时间采集；未验证极端「满编敌人数 + 大招连发」帧率门槛。
4. **GPU 真实地面碰撞**：弹地碎石/弹壳为确定性 CPU 物理池 + GPU 粒子编排（见 README §7），与文档字面「GPUParticles3D 碰撞」存在实现取舍。
5. **X-Ray 穿实体遮挡**：当前为深度感知描边，不穿完全不透明几何；体积光、粒子、光束、贴花前可读。
6. **多目标/逐技能打断/死亡状态施法等**：如 §3 标记 🟡 的行，建议补充自动断言或按清单手动覆盖。
7. **神枪手 / 格斗家的专项视觉截图**：三职业技能执行与伤害已在 headless content 全量验证；窗口截图巡游主要记录了剑士的技能表现与三职业菜单预览，尚未为另外两职业逐技能截图存证（可复用 `visual_capture` 的冻结截图方法扩展）。

> 本报告的立场：自动化通过说明系统可以运行且关键规则未被破坏，不等于「好玩」或「在目标 PC 上一定 60–144 FPS」。后者需要按清单真实试玩、录帧和采集硬件数据。

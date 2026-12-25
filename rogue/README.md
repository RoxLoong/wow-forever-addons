# Rogue Forever —— 盗贼升级期插件讨论记录

> 插件名：**Rogue Forever**（目录名 `RogueForever`，TOC Title 写 `Rogue Forever`）
> 目录：`/Users/rox/Projects/wow/rogue/`
> 目标：为「魔兽世界：无限」（WoW Forever 1.60.1）的盗贼做**升级阶段（1–59 级）**的自研插件。
> 60 级之后的内容（团本循环、Endgame 冷却协同等）和自动识别技能等级——**本期不做**。

## 一、边界（本期做什么 / 不做什么）

- 做：升级过程 1–59 级的循环提示、能量/连击点辅助、升级期技能与天赋提示。
- 不做：60 级端游/团本内容；自动识别技能等级（先按客户端 `GetSpellInfo` 拿当前最高级，或先用 `GetSpellInfo(技能名)` 名字匹配）。
- 不做：自动施法（只提示/高亮）。

## 二、参考资料

1. `docs/` 下的《魔兽世界无限-萨满天赋树》《魔兽世界无限-战士备忘录》《魔兽世界宏命令速查》
2. `Rogue Arsenal`（`Interface/AddOns/RogueEnergyCombo`）—— 盗贼 HUD，已有护盾/能量/连击点/毒药/冷却等，无循环提示。
3. `MaxDps` + `MaxDps_Rogue` —— 全职业循环提示；Forever 盗贼循环只有 3 个 17 行文件，很精简。
4. Wowhead Forever 战斗盗贼 PvE 指南（1.60.1，作者 warstry，存档于 2026-11-17）—— 见 `docs/` 中导出的要点。

## 三、第一步：验证「可玩性」的最小插件（Step 1）

目标不是做完整功能，而是**确认 Forevern 客户端上按名字拿技能 + 读能量/连击点 + 输出提示这条链路通不通**。
预计：一个 `/reload` 就能看到效果的最小插件 `RogueLeveler`，纯提示、零配置。

- [ ] 1. 新建 `Interface/AddOns/RogueLeveler/`，TOC `## Interface: 16001`，1–2 个 Lua 文件。
- [ ] 2. 技能按**客户端本地化名字**查（`C_Spell.GetSpellInfo("邪恶攻击")` / fallback `GetSpellInfo`），先不硬编码 ID。
- [ ] 3. 读：`UnitPower("player", Enum.PowerType.Energy)`、`GetComboPoints("player","target")`、`UnitPowerMax`、`IsStealthed()`，全部按 secret 值安全读（读不到就降级成“未知”，不要报错）。
- [ ] 4. 一个**独立悬浮小图标**（居中偏下，可拖），显示 1 个“下一个该按的技能”+ 技能名 + 能量/星数。
- [ ] 5. 先用最小优先级（战斗贼升级流）：
   - 没星 / 星不足 → 邪恶攻击
   - 有星且【切割不在】→ 切割（有 1 星就能补）
   - 有星且能量够 → 剔骨（优先 4~5 星）
- [ ] 6. 加 `/rl debug` 斜杠命令，把读到的 能量/星数/各 `GetSpellInfo` 结果打到聊天框——用这个在游戏里验证数据源，再决定后续。
- [ ] 7. 装好后进游戏看一眼：图标是否出现、提示是否随能量/星数变化、有没有报错。

## 三·补：HUD 不能挡视线（用户的硬要求）

用户明确反馈：**HUD 还是很挡视线**。所以 Rogue Forever 的呈现原则：

- 不做一个常驻的大面板；**默认不显示任何常驻 HUD**。
- 只做「**需要时才出现、一瞬即走**」的提示：例如“该补切割了”“毒药没了”。
- 提示体量要小：小图标/短文字，贴近屏幕边缘（可拖到不挡视线处），透明度可调。
- 闲置时隐藏（脱战、无目标、没提示时隐藏）。
- 参考 Rogue Arsenal 的做法：它已有「Hide/Fade out of combat」「Main UI Transparency」「可拖动」这些开关，我们不要重复它的常驻条，只做**按需闪现**。
- ⚠️ 修正（讨论后）：能量条**不能省**。理由：盗贼的节奏由能量决定，提示只回答“按什么”不回答“还差多少/等多久”；而且 Forever 战斗里 `UnitPower` 可能是 secret，MaxDps 的 `Power()` 遇到 secret 直接当 `math.huge`，纯 Lua 提示判断会失真；原生 StatusBar 的 `SetValue` 能接 secret 值，所以能量条反而更可信。形态做成“小而只在战斗中显示”，不做大面板。


## 三·补 2：原则 —— 指示器不重复显示

用户明确的硬原则：**同一条信息只在一个地方显示**。理由：如果同样的信息在两处出现（比如怪物姓名板 + 目标头像框），玩家就没法养成「看一个固定地方」的习惯，视野会被拉来拉去。

推论（对 Rogue Forever 的设计约束）：

- 我们**不再自己画**已经有的信息：目标血量靠现有的姓名板 / 目标框之一，不在插件里再画一份。
- 我们新增的每个指示器（能量、连击点、下一技能、低血提醒等）都要**指定唯一位置**，不做「两处都显示」的选项。
- 选位置要选**玩家本来就会看的地方**（动作条旁、屏幕中下），不要四处散落。
- 宁可先把现有显示修好（比如姓名板 CVar 调好 = 一个可信的地方），也不要加第二处。


## 五、第一步（已确认）：默认关闭系统目标头像框（TargetFrame）

用户决定：插件装好后**默认关闭暴雪的 TargetFrame（目标头像框）**，作为"指示器不重复显示"原则的第一步（目标信息只留姓名板一处）。

实现要点（参考 DaylightUI `DaylightUI_UnitFrames/Blizzard.lua`，Forever 上已验证可用）：
- 拿到 `_G.TargetFrame`；若 `IsProtected() and InCombatLockdown()` 则等 `PLAYER_REGEN_ENABLED` 再动。
- `UnregisterAllEvents()`（含子元素：`totFrame` 等）→ `Hide()` → `SetParent(hiddenFrame)`（一个隐藏的父框，避免被游戏重新显示）。
- 重新 parking：监听 `PLAYER_ENTERING_WORLD`、`EDIT_MODE_LAYOUTS_UPDATED`、`PLAYER_SPECIALIZATION_CHANGED`、`GROUP_ROSTER_UPDATE`、`UNIT_EXITED_VEHICLE`、`PLAYER_REGEN_ENABLED`。
- Edit Mode 打开时不 park，`C_Timer.After(0.25)` 重试。
- 开关做成 SavedVariable，默认开；关闭后需 `/reload` 才完全恢复。

## 五·补：玩家 3D 模型悬停齿轮光标 + 右键菜单（WorldMenu.lua）

藏掉 TargetFrame 后，「对友好玩家右键 → 交易/组队/邀请/密语/决斗…」的入口没了，所以：

- **右键菜单**：监听 `GLOBAL_MOUSE_DOWN` / `GLOBAL_MOUSE_UP`，在「世界」上（`GetMouseFoci` 为空或 `WorldFrame`）右键一个**友好真实玩家**（`UnitIsPlayer` + `UnitIsFriend` + 非敌对、非自己），且按下→抬起位移不超过阈值（不是拖动转镜头），就调暴雪 `UnitPopup_OpenMenu(which, {unit="mouseover", name=UnitName(...), ownerFrame=UIParent})`（`which` 按 RAID_PLAYER / PARTY / PLAYER 判断）。战斗中不弹。
- **悬停齿轮光标（现行做法，✅ 别再用全屏层）**：`OnUpdate` 里**每帧**对友好玩家 `SetCursor("INTERACT_CURSOR")`，离开/进战斗/拿东西/选目标/转镜头时不设并 `ResetCursor()` 一次。
  - 为什么必须每帧：引擎在鼠标悬停世界时**每帧**都会把光标写回它自己的默认（普通指针）——只靠 `UPDATE_MOUSEOVER_UNIT` SetCursor 一次会被立刻覆盖。LairWatch `Cursor.lua`（Forever 同类客户端）注释原话："The game sets its own cursor back whenever it changes it, so this sets it again each frame"；SurvivorUI 也每帧调 SetCursor。之前用 0.05s 节流（`OnUpdate` 每 50ms）也是这个原因失败——间隔不够密。
  - 判断"鼠标在玩家模型上"仍靠 `mouseover`（`UnitExists("mouseover")` + `UnitIsPlayer` + `UnitIsFriend` + 非敌对、非自己）+ `GetMouseFoci()[1] == WorldFrame`（鼠标焦点在世界，不在 UI）。
  - **⚠️ 走过的弯路（别再试）：全屏透明 mouse-motion 层**（`SetMouseMotionEnabled(true)` + `SetMouseClickEnabled(false)`）——它把鼠标移动/按压焦点从 WorldFrame 抢走 → **鼠标不能控制视角、左右键全失灵**（用户实测，已回滚）。PlateSmith 用的是**每块姓名板一个小区域**的 motion-only frame，不是全屏层。
  - **⚠️ 走过的弯路（别再试）：官方 Soft Target CVar**（`SoftTargetFriend=3` / `SoftTargetIconFriend=1` / `SoftTargetLowPriorityIcons=1`）——`SoftTargetForce` 会把软目标自动设成 loose target（"走路都自动锁定玩家目标"）+ 头顶手指图标；不是"鼠标悬停才变光标"。已回退，并在加载时按 `RogueForeverDB.softTargetBackup` 把残留 CVar 恢复原值；旧版在**角色级** `config-cache.wtf` 里遗留的 `SoftTargetFriend "3"` 会在加载时被强制拉回 `0`（玩家自己设成 1/2 的不动）。
- 调试：`/rf worldmenu` 开关（含悬停光标）；`/rf worlddiag` 打印 mouseover / GetMouseFoci / hoverActive / wantsHover / hasBusyCursor / 状态。
## 六、连击点显示位置（已定）

背景：以前连击点显示在（系统）目标头像框上；现在目标框要默认关闭，连击点需要换个地方显示。

已知选项（参考 DaylightUI `DaylightUI_Nameplates/Combo.lua`，Forever 上验证过）：
- **放在目标姓名板下方的一条小点/小条（5 个 pip）**：每个 pip 是一条 `StatusBar`，`SetMinMaxValues(i-1, i)` + `SetValue(GetComboPoints("player","target"))` 直接接 secret 值；连击点属于目标，所以一条横条跟着"当前目标的姓名板"移动（换目标就换 plate）；目标攻击不到/没目标就隐藏。
- 也可以放在自己身上（动作条附近/屏幕中下）——但那是"目标相关的信息"，按"不重复显示"原则，要么放姓名板、要么放自己附近，不能两处都放。
- 参考事件：`COMBO_TARGET_CHANGED`、`UNIT_POWER_FREQUENT`（player）、`PLAYER_TARGET_CHANGED`、`NAME_PLATE_UNIT_ADDED/REMOVED`。


### 定案：连击点放到目标姓名板「血条上方（名字下面）」，且**始终占位**

- 目的：连击点在施法条之上（施法条在血条下方，互不干扰），并且**空状态也保留位置**，避免出现/消失时版面跳动。
- 效果：姓名板血条上方固定一行 5 个 pip；0 星时显示空的（暗），1~5 星点亮。目标换人/无目标时隐藏这一行（它是"目标的"信息）。
- 实现参考：DaylightUI `Nameplates/Combo.lua`（5 个 pip，每个 `StatusBar` `SetMinMaxValues(i-1,i)`+`SetValue(GetComboPoints("player","target"))`，secret 安全；行跟着当前目标 plate 走）+ `Combo.Lift` 抬名字；我们"始终占位"是指 0/1 星之间版面不跳动，但名字仍要上抬以让出连击点行（血条上方只有 2px 间距）。
- 实现细节：名字原来紧贴血条上方（名字底 = 血条顶 + 2，Thin/AboveHealthBar 样式），连击点行（高 6 + 间距 2）插在中间，所以把名字往上抬 8px；用 `AdjustPointsOffset(0, +8)` 改偏移（**不能**用 `GetPoint` 读锚点：战斗中姓名板子区域是 restricted region，测量会报 `Can't measure restricted regions`）。暴雪 `UpdateAnchors()` 会重置名字锚点，用 `hooksecurefunc(uf,"UpdateAnchors", ...)` 在重置后再抬一次；换目标时把上一块的名字恢复（`AdjustPointsOffset(0, -8)`）。Modern/Block 样式名字在血条内，不用抬。
- 血条上方 = 不碰施法条；"空状态始终占位" = 不让姓名板版面在 0/1 星之间跳动。

## 四、Step 1 完成后再讨论

- 循环优先级做成配置（战斗/背刺/毒药流派）
- 天赋动态判定（`IsPlayerSpell` 读关键天赋）
- 升级期提醒（毒药/磨刀石/低血/关键等级）
- 设置面板与位置/缩放记忆


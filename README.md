# WoW: Forever 资料与插件

「魔兽世界：无限」（WoW Forever，客户端 1.60.1 / interface 16001）的个人资料仓库，外加自研盗贼插件 **Rogue Forever**。

## 目录

| 路径 | 内容 |
|---|---|
| `RogueForever/` | 自研盗贼插件源码（WoW AddOn，直接拷到 `Interface/AddOns/` 即可） |
| `rogue/` | 盗贼插件设计讨论、实现原理、插件开发文档总结 |
| `docs/` | 各职业资料：萨满天赋树/图腾全表、战士备忘录、副本任务路线、宏命令速查 |

## Rogue Forever 当前进度

- 默认关闭暴雪目标头像框（TargetFrame），目标信息只留姓名板一处
- 目标姓名板上显示连击点（5 个 pip，血条正下方；施法条整体下移让位，不被遮挡）
- 右键点击友好玩家的 3D 模型 → 弹出暴雪单位菜单（交易/组队/邀请/密语/决斗…）；悬停齿轮光标需求已放弃并删除（全屏透明层会导致视角/左右键失灵）
- `/rogueforever` 或 `/rf` 唤出状态面板；`/rf hide|show` 切目标框；`/rf combo` 切连击点；`/rf worldmenu` 切 3D 模型右键菜单；`/rf probe`、`/rf worlddiag` 调试

设计原则：**指示器不重复显示**（同一条信息只在一个地方出现）、**不做常驻 HUD**（需要时才出现）。

## 本地开发

插件源码在仓库里 `RogueForever/`，同时同步到客户端 `_forever_/Interface/AddOns/RogueForever/`。改动后 `/reload` 生效。

> 注意：客户端路径是 macOS 本机路径，换机器后按实际游戏目录拷贝。

## 连击点回归验证

在仓库根目录执行（需要 `uv`，测试依赖在隔离环境中运行）：

```sh
uv run --with lupa==2.9 python tests/combo_points_width.py
```

测试通过 Lua 5.1 执行实际插件的目标切换事件，检查血条宽度正常、为零、缺失、受限，以及测量 API 抛错时，连击点行仍能显示并收到连击点数值。模拟环境不包含游戏渲染器和真正的 secret-value 机制；同步插件后仍需在游戏内 `/reload` 验证。

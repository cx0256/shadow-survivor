# 《暗影幸存者》项目宪法（Project Constitution）

本文件基于 `github/spec-kit` 规范驱动理念制定，是所有人类开发者与 AI Agent 不可逾越的工程与体验底线。

## 1. 模拟层与表现层严格隔离（Simulation vs. Presentation）
- 核心战斗模拟（`Dungeon.lua`、`Survival.lua`、`SoulBlessings.lua`）严禁依赖渲染帧率、屏幕尺寸或 NanoVG 上下文。
- 所有的相机震动（Trauma²）、挤压拉伸（Squash & Stretch）、粒子火花、音效与埋点**严禁调用 `math.random()`**，确保同一种子（如每日试炼榜）在不同设备与帧率下 100% 确定性一致。

## 2. 移动端触控与可读性铁律
- 在竖屏（`390×844`）与短横屏（`568×320`）手机视口下，所有可点击按钮物理触控热区必须 **`>= 44×44 CSS px`**，正文字号下限 **`>= 11 CSS px`**。
- 左半屏空白区域始终保留给自由浮动摇杆，右半屏与底栏承载低频高价值主动决策（翻滚、引燃、药水、撤离/护卫）。

## 3. 存档向前兼容与双端单一事实源
- 历史存档槽位交替写入与损坏回退（`ProgressSave.lua`）必须向前兼容，`save.bestWave` 保持 `1..8` 战役边界，无尽深渊独立记录于 `journal.bestEndlessWave`。
- 角色、武器、遗物、进化配方、赛季词缀与 LDtk 关卡数据统一由 Python 工具链导出同步至微信工程（`export_shared_config.py --check` 必须通过）。

## 4. 零红灯无头验收门禁
- 任何玩法、UI、关卡或美术提交前，必须通过 `python dev/taptap_pipeline.py validate` 全部 10+ 组无头 `UrhoXRuntime` 验证套件（`lua_errors = 0`）及 `dev/balance_sim.py` 数值健康度检查。

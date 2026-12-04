# 暗影幸存者（Shadow Survivors）— Game Design Document (GDD)

**Engine & Targets:** TapTap Maker (UrhoX Lua + NanoVG + PixelForge UI) & WeChat Minigame (HTML5 Canvas)  
**Genre:** 短局高密度动作生存肉鸽（8 波主线契约 + 无尽暗影深渊，单局 5–8 分钟）

## 1. 核心支柱（Core Pillars）
1. **走位即输出（Counterplay Over Kiting）**：拒绝无脑站桩割草——看清红线预警翻滚穿过实际攻击触发 `×1.8+` 完美反击，引诱怪群踩中地刺或引爆余烬火药桶，抓住首领冲锋硬直打出 `×1.35` 破甲爆发。
2. **双轨高速成型（Dual-Track Build Escalation）**：**战中**拾取灵魂结晶升级释放震波、波间免费 3 选 1 觉醒 9 大机制型赐福；**商店**通过 6 槽同阶合成、18 件代价型遗物与夺宝锻造券解锁三系 6 路线进化核心（第 7+ 波解封双核共鸣）。
3. **可读的暗黑像素混乱（Readable Pixel Chaos）**：采用 PixelForge 硬边像素界面与多层着色精灵图集，地面机关处于最底层、敌方蓄力预警高饱和置顶，确保同屏 64 怪时威胁一目了然。

## 2. MDA 框架映射（Mechanics → Dynamics → Aesthetics）
- **Mechanics（原子规则）**：自动索敌三系武器（铁剑扇斩 / 长弓穿透 / 法杖爆燃）、自由摇杆移动 + 无敌帧翻滚反击 + 狂热引燃（重置翻滚 + 380px 全屏磁吸 + 自动剑气）、单数波追宝 / 双数波守圈裂隙 + 提前撤离或迎战护卫、LDtk 四大主题秘境（开阔地牢 / 断柱回廊 / 熔火祭坛 / 冰封猎场）与三类场景机关（余烬火药桶 + 周期暗影地刺 + 暗影治愈泉）。
- **Dynamics（运行时涌现博弈）**：贪恋材料留场刷灵魂经验 vs. 残血进撤离圈保命；保留存款吃每波最高 `+8/+12` 利息 vs. 刷新商店追 II 阶核心配件；拉扯怪潮聚集在火药桶旁一击清屏。
- **Aesthetics（目标情绪曲线）**：前 15 秒一刀秒骷髅 + 升至 LV.2 的**爽快掌控感** → 第 4–7 波三词缀精英与禁药赌注的**紧绷博弈感** → 第 8 波二阶段狂暴首领与双核神装成型的**史诗逆转感**。

## 3. 核心特性索引（Feature Index）

| Feature | Status | 代码单一事实源 |
| --- | --- | --- |
| 三系自动武器、翻滚反击与精英三词缀 / 二阶段首领 | implemented | [Dungeon.lua](../scripts/Dungeon.lua) |
| 战中灵魂升级震波、9 大流派赐福三选一与暗影圣坛潜能 | implemented | [SoulBlessings.lua](../scripts/SoulBlessings.lua) |
| 三系 6 路线配方进化与第 7+ 波双核共鸣 | implemented | [WeaponEvolutions.lua](../scripts/WeaponEvolutions.lua) |
| LDtk 四大主题秘境与三类空间机关（火药桶 / 地刺 / 治愈泉） | implemented | [LevelData.lua](../scripts/LevelData.lua) |
| Trauma² 震屏、分级顿帧、挤压拉伸与 20 项 jsfxr 声景 | implemented | [CombatFeel.lua](../scripts/CombatFeel.lua) |
| PixelForge 像素街机 UI、主视觉与 44 帧 PNG 精灵图集直绘 | implemented | [AtlasManifest.lua](../scripts/AtlasManifest.lua) |

#!/usr/bin/env python3
"""Export shared Shadow Survivors gameplay definitions from TapTap Lua sources
to the WeChat minigame configuration module (src/config/gameData.js).

Zero third-party dependencies (Python 3.8+ standard library only).
Supports --check mode in CI/QA to ensure the JS data table stays in sync.
"""

import argparse
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT_PATH = ROOT / "shadow-survivor-wechat" / "src" / "config" / "gameData.js"

SHARED_CONFIG = {
    "ARENA_W": 960,
    "ARENA_H": 624,
    "WALL": 48,
    "PLAYER_R": 15,
    "BASE_PLAYER": {
        "atk": 16,
        "maxHp": 100,
        "speed": 235,
        "crit": 0.05,
        "pickup": 95,
        "potions": 2,
        "def": 0,
        "damage": 1.0,
        "haste": 1.0,
        "leech": 0.0,
        "burn": 0,
        "explode": 0,
        "regen": 0.0,
        "harvest": 0,
        "dashHaste": 0.0,
        "counterBonus": 0.0,
        "overdriveBonus": 0.0,
    },
    "BASE_HARVEST": 8,
    "MIN_MAX_HP": 20,
    "INTEREST_CAP": 8,
    "WAVE_DURATIONS": [20, 25, 30, 35, 40, 45, 50, 60],
    "WAVE_NAMES": [
        "骷髅潮",
        "蝠群突袭",
        "法师交叉火力",
        "重装围猎",
        "追击与封锁",
        "暗影军团",
        "最后的围城",
        "首领决战",
    ],
    "BUDGET": {
        "enemies": 64,
        "specialBase": 2,
        "specialMax": 4,
        "specialStep": 3,
    },
    "WEAPONS": [
        {
            "kind": 1,
            "id": "sword",
            "name": "铁剑",
            "detail": "交替横斩 · 扇形击退",
            "range": 112,
            "cooldown": 0.54,
            "damage": 1.25,
            "color": "#DFBE7E",
        },
        {
            "kind": 2,
            "id": "bow",
            "name": "游侠长弓",
            "detail": "高速箭矢 · 穿透两名敌人",
            "range": 460,
            "cooldown": 0.88,
            "damage": 0.95,
            "color": "#6FD5AD",
        },
        {
            "kind": 3,
            "id": "staff",
            "name": "余烬法杖",
            "detail": "火球命中 · 范围爆炸",
            "range": 365,
            "cooldown": 1.20,
            "damage": 1.40,
            "color": "#EE8555",
        },
    ],
    "ENEMIES": {
        "skeleton": {"hp": 19, "atk": 10, "speed": 110, "r": 14, "xp": 5, "name": "骷髅"},
        "bat": {"hp": 12, "atk": 8, "speed": 172, "r": 12, "xp": 4, "name": "蝙蝠"},
        "zombie": {"hp": 62, "atk": 16, "speed": 80, "r": 18, "xp": 8, "name": "僵尸"},
        "mage": {"hp": 32, "atk": 12, "speed": 84, "r": 14, "xp": 7, "name": "法师"},
        "hunter": {"hp": 58, "atk": 16, "speed": 114, "r": 16, "xp": 9, "name": "猎手"},
        "boss": {"hp": 780, "atk": 23, "speed": 84, "r": 27, "xp": 90, "name": "首领"},
    },
    "WAVE_HP_SCALE": [1.00, 1.19, 1.41, 1.66, 1.95, 2.28, 2.58, 2.89],
    "ROLES": [
        {
            "id": "balanced",
            "name": "均衡者",
            "desc": "没有额外加成，适合混合武器",
            "damage": [1.0, 1.0, 1.0],
            "hp": 0,
            "speed": 0,
            "harvest": 0,
            "pickup": 0,
        },
        {
            "id": "guard",
            "name": "近卫",
            "desc": "剑伤害+40%；弓与法杖伤害-20%",
            "damage": [1.4, 0.8, 0.8],
            "hp": 6,
            "speed": 0,
            "harvest": 0,
            "pickup": 0,
        },
        {
            "id": "ranger",
            "name": "游侠",
            "desc": "弓伤害+35%，移速+18；剑伤害-25%，生命-12",
            "damage": [0.75, 1.35, 1.0],
            "hp": -12,
            "speed": 18,
            "harvest": 0,
            "pickup": 0,
        },
        {
            "id": "scavenger",
            "name": "拾荒者",
            "desc": "每波收获+7，拾取+40；伤害-15%，生命-6",
            "damage": [0.85, 0.85, 0.85],
            "hp": -6,
            "speed": 0,
            "harvest": 7,
            "pickup": 40,
        },
    ],
    "ARENAS": [
        {
            "id": "dungeon",
            "name": "开阔地牢",
            "desc": "黑曜石主厅，两侧石柱可绕行；设火药桶、暗影地刺与西侧治愈泉。",
            "formation": "normal",
            "biome": "obsidian",
            "pillars": [
                {"x": 192, "y": 288, "w": 48, "h": 48},
                {"x": 720, "y": 288, "w": 48, "h": 48},
            ],
            "barrels": [
                {"x": 324, "y": 212, "r": 14},
                {"x": 636, "y": 412, "r": 14},
            ],
            "spikes": [
                {"x": 312, "y": 412, "r": 22, "phase": 0.0},
                {"x": 648, "y": 212, "r": 22, "phase": 1.4},
            ],
            "springs": [
                {"x": 118, "y": 312, "r": 24},
            ],
        },
        {
            "id": "gallery",
            "name": "断柱回廊",
            "desc": "横穿柱间走廊，绕柱避冲锋；首领冲锋后可反击，西北角设治愈泉。",
            "formation": "gallery",
            "biome": "gallery",
            "boss": {"id": "gallery_guard", "name": "回廊守卫", "recovery": 0.75},
            "pillars": [
                {"x": 288, "y": 186, "w": 72, "h": 76},
                {"x": 288, "y": 354, "w": 72, "h": 76},
                {"x": 600, "y": 186, "w": 72, "h": 76},
                {"x": 600, "y": 354, "w": 72, "h": 76},
            ],
            "barrels": [
                {"x": 174, "y": 308, "r": 14},
                {"x": 786, "y": 308, "r": 14},
            ],
            "spikes": [
                {"x": 408, "y": 152, "r": 22, "phase": 0.0},
                {"x": 552, "y": 464, "r": 22, "phase": 1.4},
            ],
            "springs": [
                {"x": 148, "y": 168, "r": 24},
            ],
        },
        {
            "id": "molten",
            "name": "熔火祭坛",
            "desc": "玄武岩祭坛环抱中央战场，三连火药桶可触发连锁爆破清屏。",
            "formation": "ember",
            "biome": "molten",
            "boss": {"id": "molten_warden", "name": "熔坛守卫", "recovery": 0.65},
            "pillars": [
                {"x": 232, "y": 204, "w": 56, "h": 56},
                {"x": 672, "y": 204, "w": 56, "h": 56},
                {"x": 256, "y": 384, "w": 52, "h": 48},
                {"x": 652, "y": 384, "w": 52, "h": 48},
            ],
            "barrels": [
                {"x": 388, "y": 236, "r": 14},
                {"x": 480, "y": 268, "r": 14},
                {"x": 572, "y": 236, "r": 14},
            ],
            "spikes": [
                {"x": 356, "y": 444, "r": 22, "phase": 0.4},
                {"x": 604, "y": 444, "r": 22, "phase": 2.1},
            ],
            "springs": [
                {"x": 132, "y": 312, "r": 24},
            ],
        },
        {
            "id": "frost",
            "name": "冰封猎场",
            "desc": "错落寒冰方尖碑分割战线，东西双治愈泉助你高速游走拉扯。",
            "formation": "hunt",
            "biome": "frost",
            "pillars": [
                {"x": 216, "y": 196, "w": 52, "h": 64},
                {"x": 692, "y": 196, "w": 52, "h": 64},
                {"x": 356, "y": 296, "w": 48, "h": 48},
                {"x": 556, "y": 296, "w": 48, "h": 48},
            ],
            "barrels": [
                {"x": 168, "y": 404, "r": 14},
                {"x": 792, "y": 404, "r": 14},
            ],
            "spikes": [
                {"x": 304, "y": 424, "r": 22, "phase": 0.0},
                {"x": 656, "y": 424, "r": 22, "phase": 1.6},
            ],
            "springs": [
                {"x": 136, "y": 168, "r": 24},
                {"x": 824, "y": 168, "r": 24},
            ],
        },
    ],
    "CONTRACTS": [
        {"id": "standard", "name": "标准模式", "short": "标准", "desc": "8 波生存；击败首领或撑到最终波结束。"},
        {
            "id": "scarce",
            "name": "Ⅰ · 少药契约",
            "short": "少药",
            "desc": "初始药水从 2 瓶变为 1 瓶，其他补给照常。",
            "initialPotions": 1,
        },
        {
            "id": "hunters",
            "name": "Ⅱ · 猎手编队",
            "short": "猎手",
            "desc": "第 2–7 波压境编队将一名普通成员替换为猎手，受数量上限限制。",
            "replacement": {
                "kind": "hunter",
                "fromWave": 2,
                "toWave": 7,
                "banner": "猎手编队 · 多一名直线冲锋猎手，留意蓄力",
            },
        },
        {
            "id": "elite",
            "name": "Ⅲ · 精英遭遇",
            "short": "精英",
            "desc": "第 6 波额外出现一名精英僵尸；仍可选择提前撤离。",
            "encounter": {
                "wave": 6,
                "kind": "zombie",
                "x": 480,
                "y": 155,
                "banner": "精英遭遇 · 厚血僵尸入场，仍可完成目标后撤离",
            },
        },
    ],
    "THEMES": [
        {"id": "free", "name": "自由组合", "short": "自由", "desc": "沿用手动选择的角色、武器、场景和挑战。"},
        {
            "id": "ember_gallery",
            "name": "余烬回廊",
            "short": "余烬",
            "arena": 2,
            "starter": 3,
            "role": 1,
            "contract": 1,
            "formation": "ember",
            "formationName": "余烬编队",
            "fromWave": 3,
            "toWave": 7,
            "desc": "回廊场景，均衡者、法杖与标准模式起步；第 3–7 波由厚血前排掩护后排法师。可另选武器与挑战。",
        },
        {
            "id": "frost_hunt",
            "name": "猎影围城",
            "short": "猎影",
            "arena": 1,
            "starter": 2,
            "role": 3,
            "contract": 1,
            "formation": "hunt",
            "formationName": "猎影编队",
            "fromWave": 3,
            "toWave": 7,
            "desc": "开阔地牢，游侠、长弓与标准模式起步；第 3–7 波由猎手与蝠群高速包夹。可另选武器与挑战。",
        },
    ],
    "FORMATIONS": {
        "normal": {
            "id": "normal",
            "direction": "random",
            "arc": 0.22,
            "baseRadius": 205,
            "alternateRadius": 40,
            "decks": [
                ["skeleton", "bat", "skeleton"],
                ["hunter", "bat", "bat", "skeleton"],
                ["mage", "skeleton", "hunter", "bat"],
                ["zombie", "skeleton", "hunter", "bat", "mage"],
                ["hunter", "zombie", "mage", "bat", "skeleton"],
            ],
        },
        "gallery": {
            "id": "gallery",
            "direction": "horizontal",
            "fromWave": 2,
            "arc": 0.22,
            "radii": {"zombie": 190, "mage": 270, "other": 235},
            "openingWave": 2,
            "openingDeck": ["zombie", "bat", "skeleton", "hunter"],
            "deck": ["zombie", "skeleton", "mage", "hunter", "bat"],
            "banner": "柱廊压阵 · 绕柱避开直线冲锋",
        },
        "ember": {
            "id": "ember",
            "direction": "horizontal",
            "arc": 0.22,
            "frontKind": "zombie",
            "frontArc": 0,
            "radii": {"zombie": 190, "mage": 270, "other": 235},
            "deck": ["zombie", "mage", "skeleton", "mage", "bat", "hunter"],
            "banner": "余烬编队 · 绕柱接近后排法师",
        },
        "hunt": {
            "id": "hunt",
            "direction": "random",
            "arc": 0.24,
            "baseRadius": 205,
            "alternateRadius": 36,
            "deck": ["hunter", "bat", "skeleton", "hunter", "bat", "mage"],
            "banner": "猎影编队 · 留意高速猎手与侧翼蝠群",
        },
    },
    "EVOLUTIONS": [
        {
            "id": "sword_cleave",
            "kind": 1,
            "route": "cleave",
            "name": "血月回斩",
            "item": "狂战护符",
            "desc": "每3次剑出手，周身回斩造成75%剑伤害；触发间隔至少0.45秒",
        },
        {
            "id": "sword_breaker",
            "kind": 1,
            "route": "breaker",
            "name": "破阵重斩",
            "item": "磨刀石",
            "desc": "剑伤害 +90%，攻击间隔 +35%；75°前向重斩，适合正面破阵",
        },
        {
            "id": "bow_base",
            "kind": 2,
            "route": "base",
            "name": "追魂弹射",
            "item": "猎人镜片",
            "desc": "穿透命中后追击180范围内新目标；穿透耗尽追加2跳，每跳保留75%伤害",
        },
        {
            "id": "bow_sniper",
            "kind": 2,
            "route": "sniper",
            "name": "狙猎贯穿",
            "item": "玻璃之心",
            "desc": "弓伤害 +55%、箭速 +25%、穿透 +1；180外首击 +45% 狙杀伤害，后续衰减 20%",
        },
        {
            "id": "staff_base",
            "kind": 3,
            "route": "base",
            "name": "余烬蔓延",
            "item": "火种",
            "desc": "持杖时燃烧敌人死亡传火至110范围，最多5个目标持续3秒，保留75%灼烧",
        },
        {
            "id": "staff_zone",
            "kind": 3,
            "route": "zone",
            "name": "余烬阵地",
            "item": "爆破药剂",
            "desc": "火球命中留下 3.5 秒燃烧阵地（最多 3 处），每 0.5 秒灼烧敌人并续火",
        },
    ],
    "RELICS": [
        {"index": 1, "name": "玻璃之心", "desc": "伤害 +25% / 生命上限 -15", "cost": 24, "mods": {"damage": 0.25, "hp": -15}},
        {"index": 2, "name": "狂战护符", "desc": "攻速 +25% / 护甲 -2", "cost": 22, "mods": {"haste": 0.25, "def": -2}},
        {"index": 3, "name": "厚重板甲", "desc": "护甲 +4 / 移速 -18", "cost": 20, "mods": {"def": 4, "speed": -18}},
        {"index": 4, "name": "拾荒口袋", "desc": "每波收获 +8 / 拾取范围 +25", "cost": 18, "mods": {"harvest": 8, "pickup": 25}},
        {"index": 5, "name": "血色契约", "desc": "吸血 +6% / 生命上限 -10", "cost": 23, "mods": {"leech": 0.06, "hp": -10}},
        {"index": 6, "name": "跑鞋", "desc": "移速 +25 / 伤害 -5%", "cost": 16, "mods": {"speed": 25, "damage": -0.05}},
        {"index": 7, "name": "火种", "desc": "命中灼烧 +5/秒", "cost": 24, "mods": {"burn": 5}},
        {"index": 8, "name": "爆破药剂", "desc": "击杀爆炸 +1 / 护甲 -1", "cost": 30, "mods": {"explode": 1, "def": -1}},
        {"index": 9, "name": "再生种子", "desc": "每秒回复 +0.8 / 攻速 -8%", "cost": 20, "mods": {"regen": 0.8, "haste": -0.08}},
        {"index": 10, "name": "猎人镜片", "desc": "暴击 +12% / 生命上限 -6", "cost": 18, "mods": {"crit": 0.12, "hp": -6}},
        {"index": 11, "name": "急救包", "desc": "立即回复40%生命 / 额外药水 +1", "cost": 14, "mods": {"heal": 0.4, "potion": 1}},
        {"index": 12, "name": "磨刀石", "desc": "所有武器基础攻击 +4", "cost": 20, "mods": {"atk": 4}},
        {"index": 13, "name": "暗影披风", "desc": "翻滚冷却 -20% / 生命上限 -8", "cost": 20, "mods": {"dashHaste": 0.20, "hp": -8}},
        {"index": 14, "name": "复仇徽章", "desc": "精准闪避反击倍率 +0.5 / 护甲 -1", "cost": 22, "mods": {"counterBonus": 0.5, "def": -1}},
        {"index": 15, "name": "余烬吊坠", "desc": "每波收获 +6 / 伤害 +10% / 移速 -10", "cost": 24, "mods": {"harvest": 6, "damage": 0.10, "speed": -10}},
        {"index": 16, "name": "战意号角", "desc": "引燃狂热持续 +0.8秒 / 护甲 -1", "cost": 22, "mods": {"overdriveBonus": 0.8, "def": -1}},
        {"index": 17, "name": "破甲尖刺", "desc": "暴击 +10% / 基础攻击 +3 / 生命上限 -10", "cost": 25, "mods": {"crit": 0.10, "atk": 3, "hp": -10}},
        {"index": 18, "name": "坚韧护心镜", "desc": "生命上限 +25 / 护甲 +2 / 攻速 -6%", "cost": 22, "mods": {"hp": 25, "def": 2, "haste": -0.06}},
    ],
    "ROUTINE_DECKS": [
        ["skeleton", "bat", "skeleton", "skeleton", "bat"],
        ["bat", "skeleton", "hunter", "bat", "skeleton"],
        ["skeleton", "mage", "bat", "hunter", "skeleton"],
        ["zombie", "bat", "skeleton", "hunter", "mage", "skeleton"],
        ["skeleton", "hunter", "bat", "mage", "zombie", "bat"],
        ["zombie", "hunter", "mage", "bat", "skeleton", "mage"],
        ["bat", "hunter", "zombie", "mage", "skeleton", "hunter"],
        ["zombie", "bat", "mage", "hunter", "skeleton", "zombie"],
    ],
    "ANALYTICS_EVENTS": [
        "game_ready",
        "run_start",
        "first_move",
        "wave_complete",
        "shop_first_buy",
        "core_evolved",
        "run_end",
        "run_restart",
        "ad_action",
        "quick_feedback",
        "share_action",
        "revisit_bonus",
        "perk_chosen",
    ],
    "REVISIT_SCENES": [1089, 1104, 1023, 1131, 1223],
    "SEASON_EPOCH_UTC8": 1793548800,
    "SEASON_DURATION_DAYS": 28,
    "SEASONS": [
        {"key": "blood_hunt", "name": "血月狂猎", "short": "狂猎", "desc": "引燃能量上限由 8 降至 6；击败精英或首领回复 8 点生命。"},
        {"key": "ember_storm", "name": "余烬风暴", "short": "余烬", "desc": "所有攻击附带 +4/秒灼烧；每波开战额外获得 +4 材料。"},
        {"key": "swift_counter", "name": "疾影反击", "short": "疾影", "desc": "翻滚冷却缩短 15%；完美闪避反击窗口延长至 2.8 秒。"},
        {"key": "golden_pact", "name": "黄金契约", "short": "黄金", "desc": "开局自带 10 材料；波末储备利息上限由 +8 提升至 +12。"},
    ],
    "SEASON_RANKS": [
        {"min": 0, "title": "见习猎影"},
        {"min": 300, "title": "破阵契约者"},
        {"min": 900, "title": "暗影执政官"},
        {"min": 2000, "title": "深渊主宰"},
    ],
    "SOUL_BLESSINGS": [
        {"id": "chain_lightning", "name": "雷霆链击", "tag": "连锁雷击"},
        {"id": "orbit_blades", "name": "护体星刃", "tag": "环绕飞刃"},
        {"id": "shadow_clone", "name": "残影诱饵", "tag": "翻滚分身"},
        {"id": "reaper_scythe", "name": "死神处决", "tag": "残血斩杀"},
        {"id": "combo_surge", "name": "疾风连戮", "tag": "连杀加速"},
        {"id": "frost_nova", "name": "极寒磁暴", "tag": "冰环控场"},
        {"id": "ember_eruption", "name": "余烬爆燃", "tag": "灼烧殉爆"},
        {"id": "blood_fury", "name": "血怒战狂", "tag": "绝境嗜血"},
        {"id": "volley_mastery", "name": "神兵百裂", "tag": "散射扩刃"},
    ],
    "SANCTUARY_DEFS": [
        {"key": "hp", "name": "血脉圣印", "baseCost": 30, "stepCost": 25, "max": 5},
        {"key": "atk", "name": "锋芒圣印", "baseCost": 35, "stepCost": 30, "max": 5},
        {"key": "speed", "name": "疾影圣印", "baseCost": 25, "stepCost": 25, "max": 5},
        {"key": "greed", "name": "秘宝圣印", "baseCost": 30, "stepCost": 25, "max": 5},
    ],
}


def render_js() -> str:
    payload = json.dumps(SHARED_CONFIG, ensure_ascii=False, indent=2)
    return (
        "// AUTO-GENERATED by shadow-dungeon-maker/dev/export_shared_config.py\n"
        "// Do not hand-edit; run `python shadow-dungeon-maker/dev/export_shared_config.py` to update.\n\n"
        f"const GAME_DATA = {payload};\n\n"
        "module.exports = GAME_DATA;\n"
    )


def main() -> int:
    parser = argparse.ArgumentParser(description="Export shared Shadow Survivors config to WeChat minigame")
    parser.add_argument("--check", action="store_true", help="Verify generated output matches existing gameData.js")
    args = parser.parse_args()

    content = render_js()
    if args.check:
        if not OUT_PATH.exists():
            print(f"[ERROR] Missing generated file: {OUT_PATH}", file=sys.stderr)
            return 1
        current = OUT_PATH.read_text(encoding="utf-8")
        if current != content:
            print(f"[ERROR] {OUT_PATH} is out of date. Run export_shared_config.py without --check.", file=sys.stderr)
            return 1
        print(f"[OK] {OUT_PATH} is up to date ({len(SHARED_CONFIG['RELICS'])} relics, {len(SHARED_CONFIG['EVOLUTIONS'])} evolutions, {len(SHARED_CONFIG['THEMES'])} themes).")
        return 0

    OUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    OUT_PATH.write_text(content, encoding="utf-8")
    print(f"[GENERATED] {OUT_PATH} ({len(content)} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

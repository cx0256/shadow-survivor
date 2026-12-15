-- Complete Data-Driven Item Catalog (6 Classes, 7 Artifacts, 35 Consumables, 39 Relics,
-- 6 Working Curses, 7 Blessings, 29 Achievements) + Filter/Event Hook Engine + Trophy Weighted Pools.
local Items = {}

Items.RARITY = {
    common = { id = "common", rank = 1, name = "普通", price = 12, color = { 168, 178, 198, 255 } },
    rare = { id = "rare", rank = 2, name = "稀有", price = 20, color = { 62, 214, 178, 255 } },
    epic = { id = "epic", rank = 3, name = "史诗", price = 30, color = { 182, 134, 248, 255 } },
    legendary = { id = "legendary", rank = 4, name = "传说", price = 44, color = { 248, 202, 92, 255 } },
}

-- 6 Playable Classes modeled faithfully after Minato (fixing Veteran unlock to RunSuccess >= 3)
Items.Classes = {
    {
        id = "oracle", name = "先知", title = "预言之眼",
        desc = "开局标记 3 个安全格，掌控精准探测与零风险开局。",
        hearts = 3, maxHearts = 3, blue = 0, gold = 0, black = 0, shields = 0, maxShields = 0,
        artifact = "crystal_ball", trait = "foresight",
        relics = { "hawk_eye", "insight_glasses" },
        unlockText = "默认解锁",
        isUnlocked = function(_stats) return true end,
    },
    {
        id = "gambler", name = "赌徒", title = "命运庄家",
        desc = "商店购买后立即补货，配合恶魔骰子滚动构建经济流。",
        hearts = 2, maxHearts = 2, blue = 0, gold = 0, black = 0, shields = 0, maxShields = 0,
        artifact = "devils_dice", trait = "wholesale",
        relics = { "hawk_eye", "insight_glasses" },
        unlockText = "单局商店累计刷新 ≥ 8 次",
        isUnlocked = function(stats) return (stats.maxShopRerolls or 0) >= 8 end,
    },
    {
        id = "sentinel", name = "哨兵", title = "铁壁排雷手",
        desc = "3 层坚固护盾吸收爆破伤害，金属探测器精准锁定地雷。",
        hearts = 0, maxHearts = 0, blue = 1, gold = 0, black = 0, shields = 3, maxShields = 3,
        artifact = "metal_detector", trait = nil,
        relics = { "hawk_eye" },
        unlockText = "单局累计获得 ≥ 3 枚护盾",
        isUnlocked = function(stats) return (stats.maxShieldsGained or 0) >= 3 end,
    },
    {
        id = "reaper", name = "死神", title = "魂域收割者",
        desc = "以蓝魂心构筑防线，挥动死神镰刀成片清空雷区。",
        hearts = 0, maxHearts = 0, blue = 3, gold = 0, black = 0, shields = 0, maxShields = 0,
        artifact = "scythe", trait = nil,
        relics = { "hawk_eye" },
        unlockText = "同时持有 ≥ 9 颗蓝魂心",
        isUnlocked = function(stats) return (stats.maxBlueHeartsHeld or 0) >= 9 end,
    },
    {
        id = "veteran", name = "老兵", title = "深渊爆破专家",
        desc = "仅 1 颗红心极限出征，裂地钻头直接贯穿整片雷区。",
        hearts = 1, maxHearts = 1, blue = 0, gold = 0, black = 0, shields = 0, maxShields = 0,
        artifact = "drill", trait = nil,
        relics = {},
        unlockText = "累计通关 ≥ 3 次",
        isUnlocked = function(stats) return (stats.runSuccess or 0) >= 3 end,
    },
    {
        id = "heretic", name = "异端", title = "禁忌咒术师",
        desc = "携暗影诅咒心步入深渊，秘法权杖释放莫测禁忌之力。",
        hearts = 1, maxHearts = 1, blue = 0, gold = 0, black = 2, shields = 0, maxShields = 0,
        artifact = "magic_staff", trait = nil,
        relics = {},
        unlockText = "累计破碎 ≥ 5 颗暗影心",
        isUnlocked = function(stats) return (stats.totalBlackHeartsBroken or 0) >= 5 end,
    },
}

-- 6 Working Curses (every single one actively alters board/HUD mechanics!)
Items.Curses = {
    warped_ground = { id = "warped_ground", name = "扭曲地形", desc = "棋盘化为菱形/环形/十字等异形结构。" },
    decaying_ground = { id = "decaying_ground", name = "崩解地面", desc = "随机 10%~18% 棋盘格塌陷为虚空。" },
    madness_sigil = { id = "madness_sigil", name = "疯狂符文", desc = "数字 1~8 被暗影置换为错乱符文。" },
    spreading_doom = { id = "spreading_doom", name = "蔓延厄运", desc = "踩雷爆炸范围 +1，引发连锁引爆！" },
    darkening_veil = { id = "darkening_veil", name = "黑暗帷幕", desc = "暗影笼罩棋盘，仅光标/落点周围可见。" },
    blinding_seal = { id = "blinding_seal", name = "致盲封印", desc = "隐藏顶部剩余雷数、计时器与点击统计。" },
}
Items.CurseList = { "warped_ground", "decaying_ground", "madness_sigil", "spreading_doom", "darkening_veil", "blinding_seal" }

-- 7 Event-Driven Blessings
Items.Blessings = {
    ferrymans_coin = { id = "ferrymans_coin", name = "摆渡人之币", desc = "濒死时免死一次并恢复 1 颗心（消耗）。", color = { 248, 202, 92, 255 } },
    soul_bloom = { id = "soul_bloom", name = "灵魂绽放", desc = "每通关 2 个房间自动获得 1 颗蓝魂心。", color = { 84, 182, 242, 255 } },
    soul_coins = { id = "soul_coins", name = "灵魂铸币", desc = "拾取金币格时额外 +2 金币。", color = { 236, 192, 98, 255 } },
    egg = { id = "egg", name = "回响之卵", desc = "通关 3 个房间后孵化为一件随机稀有+遗物！", color = { 62, 214, 178, 255 } },
    debt = { id = "debt", name = "深渊借贷", desc = "每通关一房扣除 4 金币（持续 4 房）。", color = { 235, 77, 85, 255 } },
    ggez = { id = "ggez", name = "清醒狂潮", desc = "免疫「疯狂符文」并使所有房间点击数计费 -1（最低 0）。", color = { 182, 134, 248, 255 } },
    safe_start = { id = "safe_start", name = "绝对护佑", desc = "本层每个棋盘开局额外自动翻开 2 个安全格。", color = { 108, 224, 152, 255 } },
}

-- 7 Artifacts (active rechargeable tools)
Items.Artifacts = {
    crystal_ball = {
        id = "crystal_ball", name = "水晶球", maxCharge = 2, price = 26, sprite = "art_crystal_ball",
        desc = "立刻安全翻开 3 个未探索的安全数字格（优先金币格）。",
    },
    devils_dice = {
        id = "devils_dice", name = "恶魔骰子", maxCharge = 3, price = 28, sprite = "art_devils_dice",
        desc = "棋盘中：重随 2 枚未踩地雷为安全格并获 +5 金币；商店中：免费刷新全部商品。",
    },
    metal_detector = {
        id = "metal_detector", name = "金属探测器", maxCharge = 2, price = 26, sprite = "art_metal_detector",
        desc = "精准定位并永久锁定排雷 2 枚隐藏地雷（不计插旗惩罚）。",
    },
    scythe = {
        id = "scythe", name = "死神镰刀", maxCharge = 3, price = 32, sprite = "art_scythe",
        desc = "收割最后点击周围 3×3 区域：安全销毁地雷并翻开安全格。",
    },
    drill = {
        id = "drill", name = "裂地钻头", maxCharge = 3, price = 30, sprite = "art_drill",
        desc = "贯穿最后点击所在整行，直接安全清除并翻开所有格子。",
    },
    magic_staff = {
        id = "magic_staff", name = "秘法权杖", maxCharge = 2, price = 30, sprite = "art_magic_staff",
        desc = "随机触发强力秘法：翻开 4 安全格 / 排雷 3 枚 / 净化 1 诅咒 / 获得 1 蓝心。",
    },
    hourglass = {
        id = "hourglass", name = "时之沙漏", maxCharge = 3, price = 28, sprite = "art_hourglass",
        desc = "回溯时间：当前棋盘计时 -15 秒、点击数 -5，并标记 2 安全格。",
    },
}
Items.ArtifactList = { "crystal_ball", "devils_dice", "metal_detector", "scythe", "drill", "magic_staff", "hourglass" }

-- 35 Consumables (instant-use items bought in Shop/BloodShop or dropped from Chests/Rewards)
Items.Consumables = {
    -- Healing & Hearts (8)
    { id = "red_potion", name = "生命药水", rarity = "common", price = 9, desc = "恢复 1 颗红心（若满则 +6 金币）。", kind = "heal_red", val = 1 },
    { id = "elixir", name = "深红圣剂", rarity = "rare", price = 16, desc = "红心上限 +1 并回满全部红心。", kind = "max_red_full", val = 1 },
    { id = "soul_orb", name = "魂灵宝珠", rarity = "common", price = 11, desc = "获得 1 颗蓝魂心。", kind = "gain_blue", val = 1 },
    { id = "twin_souls", name = "双生魂晶", rarity = "rare", price = 19, desc = "获得 2 颗蓝魂心。", kind = "gain_blue", val = 2 },
    { id = "gilded_heart", name = "镀金之心", rarity = "rare", price = 14, desc = "获得 1 颗黄金心（破损扣金币抵伤）。", kind = "gain_gold_heart", val = 1 },
    { id = "shadow_heart", name = "暗影血心", rarity = "common", price = 8, desc = "获得 1 颗暗影心并附赠 +8 金币。", kind = "gain_black", val = 1 },
    { id = "iron_plate", name = "铁壁护甲", rarity = "rare", price = 15, desc = "获得 1 层可修复护盾。", kind = "gain_shield", val = 1 },
    { id = "repair_kit", name = "锻造修补箱", rarity = "common", price = 10, desc = "立即修复全部破损护盾；若无破损则获得 1 蓝心。", kind = "repair_shields", val = 99 },

    -- Economy & Shop Vouchers (9)
    { id = "coin_pouch", name = "沉重钱袋", rarity = "common", price = 6, desc = "立刻获得 14 金币。", kind = "gain_gold", val = 14 },
    { id = "gold_bar", name = "精炼金锭", rarity = "rare", price = 12, desc = "立刻获得 26 金币。", kind = "gain_gold", val = 26 },
    { id = "loan", name = "深渊契约贷", rarity = "common", price = 3, desc = "立刻获得 30 金币，并附加「深渊借贷」祝福（每房扣 4 金，持续 4 房）。", kind = "loan", val = 30 },
    { id = "dice_shard", name = "骰子碎片", rarity = "common", price = 7, desc = "下次商店刷新完全免费！", kind = "free_reroll", val = 1 },
    { id = "discount_voucher", name = "贵宾折扣券", rarity = "rare", price = 13, desc = "商店永久享额外 10% 折扣（最多叠加 5 层）。", kind = "discount_voucher", val = 1 },
    { id = "artifact_voucher", name = "神器货架券", rarity = "rare", price = 14, desc = "解锁/升级商店中的神器货位，并立即刷新。", kind = "artifact_voucher", val = 1 },
    { id = "relic_voucher", name = "遗物扩容券", rarity = "rare", price = 14, desc = "商店遗物货位 +1（上限 3）。", kind = "relic_voucher", val = 1 },
    { id = "supply_voucher", name = "补给扩容券", rarity = "common", price = 10, desc = "商店消耗品货位 +1（上限 5）。", kind = "supply_voucher", val = 1 },
    { id = "battery_cell", name = "魔能充能池", rarity = "common", price = 9, desc = "立即为当前神器充能回满。", kind = "charge_artifact", val = 99 },

    -- Keys for Vault & Chests (3)
    { id = "green_key", name = "翡翠钥匙", rarity = "common", price = 10, desc = "地牢钥匙 +1（可在金库开启宝藏，并提升宝箱最低稀有度）。", kind = "gain_key", val = 1 },
    { id = "blue_key", name = "苍穹钥匙", rarity = "rare", price = 16, desc = "地牢钥匙 +2。", kind = "gain_key", val = 2 },
    { id = "purple_key", name = "虚空万能钥", rarity = "epic", price = 24, desc = "地牢钥匙 +2 且获得 +1 幸运。", kind = "gain_key_luck", val = 2 },

    -- Board & Combat Scrolls (8)
    { id = "reveal_scroll", name = "启明卷轴", rarity = "common", price = 10, desc = "为下个/当前棋盘标记 4 个绝对安全格。", kind = "foresight_boost", val = 4 },
    { id = "defuse_kit", name = "拆弹钳", rarity = "common", price = 11, desc = "立刻安全锁定当前棋盘 2 枚地雷（或储备至下房生效）。", kind = "defuse_mines", val = 2 },
    { id = "bomb_jar", name = "炼金爆破瓶", rarity = "rare", price = 16, desc = "立刻安全清除当前棋盘 3 枚地雷并翻开 3 个安全格。", kind = "clear_mix", val = 3 },
    { id = "radar_pulse", name = "地脉声呐", rarity = "rare", price = 14, desc = "本层激活行列雷数辅助（计数镜效果）。", kind = "floor_radar", val = 1 },
    { id = "purify_salt", name = "圣洁净盐", rarity = "rare", price = 15, desc = "净化当前 1 项活跃诅咒，并使本层守卫诅咒数 -1。", kind = "cleanse_curse", val = 1 },
    { id = "holy_water", name = "大圣水", rarity = "epic", price = 24, desc = "净化全部活跃诅咒并恢复 1 颗红心！", kind = "cleanse_all", val = 1 },
    { id = "clover_tea", name = "四叶草露", rarity = "rare", price = 14, desc = "永久幸运 +1（提升稀有遗物与宝箱掉率）。", kind = "gain_luck", val = 1 },
    { id = "mystery_box", name = "暗影盲盒", rarity = "rare", price = 16, desc = "立即开启 3 选 1 随机遗物界面！", kind = "open_relic_pick", val = 1 },

    -- Blessings & Synergy Consumables (7)
    { id = "echo_egg", name = "回响灵蛋", rarity = "rare", price = 15, desc = "获得「回响之卵」祝福：3 房后孵化出稀有+遗物。", kind = "grant_blessing", blessing = "egg" },
    { id = "ferryman_token", name = "冥河渡币", rarity = "epic", price = 22, desc = "获得「摆渡人之币」祝福：抵挡一次致命伤害。", kind = "grant_blessing", blessing = "ferrymans_coin" },
    { id = "soul_seed", name = "灵魂花种", rarity = "epic", price = 22, desc = "获得「灵魂绽放」祝福：每通关 2 房 +1 蓝心。", kind = "grant_blessing", blessing = "soul_bloom" },
    { id = "midas_seal", name = "点金圣印", rarity = "rare", price = 16, desc = "获得「灵魂铸币」祝福：金币格额外 +2 金。", kind = "grant_blessing", blessing = "soul_coins" },
    { id = "player_madness", name = "狂喜面具", rarity = "epic", price = 22, desc = "获得「清醒狂潮」祝福：免疫疯狂符文且所有点击计费 -1！", kind = "grant_blessing", blessing = "ggez" },
    { id = "ward_charm", name = "圣佑符箓", rarity = "rare", price = 14, desc = "获得「绝对护佑」祝福：每局开局自动翻开 2 安全格。", kind = "grant_blessing", blessing = "safe_start" },
    { id = "artifact_swap", name = "遗失圣匣", rarity = "epic", price = 24, desc = "从 3 件随机神器中任选 1 件替换当前神器并回满充能。", kind = "open_artifact_pick", val = 1 },
}

-- 39 Passive Relics powering Minato's signature synergies & Hook Filters
Items.Relics = {
    -- Starting & Vision / Board Intel (8)
    { id = "hawk_eye", name = "鹰眼", rarity = "common", desc = "每次首次点击必定清空周围 3×3 全部地雷，稳定大开局。" },
    { id = "insight_glasses", name = "洞察眼镜", rarity = "common", desc = "地牢地图直接显示未进入的特殊房间类型。" },
    { id = "counting_lens", name = "计数镜", rarity = "rare", desc = "在棋盘边缘实时显示每行与每列的总雷数（数织辅助）！" },
    { id = "foresight_amulet", name = "先觉护符", rarity = "rare", desc = "每进入新棋盘额外标记 2 个绝对安全格。" },
    { id = "lantern_eye", name = "破雾提灯", rarity = "rare", desc = "大幅扩大「黑暗帷幕」可见视野并穿透「致盲封印」。" },
    { id = "golden_compass", name = "黄金罗盘", rarity = "common", desc = "每层进入时额外解锁 1 个相邻房间并 +5 金币。" },
    { id = "scholars_monocle", name = "学者单片镜", rarity = "rare", desc = "和弦翻开 (Chord) 点击计费降为 0，极易拿效率满星！" },
    { id = "swift_quill", name = "疾风羽笔", rarity = "common", desc = "插旗 (Flag) 点击计费降为 0，且每房速度奖励宽容 +4 秒。" },

    -- Gold & Economy (10)
    { id = "extra_coin", name = "聚宝磁铁", rarity = "common", desc = "每个棋盘额外生成 +1 个金币格（可叠加经济流）。", refs = { "lucky_three", "prospectors_pick" } },
    { id = "lucky_three", name = "幸运之三", rarity = "rare", desc = "翻开数字为 3 的金币格时，额外 +3 金币！", refs = { "extra_coin" } },
    { id = "prospectors_pick", name = "淘金镐", rarity = "rare", desc = "通过和弦 (Chord) 挖开金币格时，额外 +2 金币。", refs = { "scholars_monocle", "extra_coin" } },
    { id = "tip_jar", name = "小费罐", rarity = "epic", desc = "每项达成的结算奖励（效率/速度/无伤/无旗）额外 +3 金币！" },
    { id = "loyalty_card", name = "常客贵宾卡", rarity = "rare", desc = "商店每第 4 次购买享额外 25% 折扣并返 3 金币。" },
    { id = "gold_tooth", name = "镶金牙", rarity = "common", desc = "黄金心破损扣除的金币减少 5 点，且立刻获得 1 颗黄金心。" },
    { id = "merchant_seal", name = "商会印章", rarity = "rare", desc = "所有商店商品价格降低 15%，出售遗物返还提升至 65%。" },
    { id = "greedy_crown", name = "贪婪王冠", rarity = "legendary", desc = "每通过 1 个房间，按当前金币的 15% 结算复利（单次上限 +18 金）。" },
    { id = "midas_ring", name = "迈达斯指环", rarity = "epic", desc = "每踩爆或排雷 5 枚地雷，立即获得 6 金币。" },
    { id = "thrift_pouch", name = "节俭钱囊", rarity = "common", desc = "每未消耗 1 次商店刷新即在过层时返还 4 金币（固定过层 +10 金）。" },

    -- Survival, Hearts & Shields (9)
    { id = "iron_bulwark", name = "玄铁壁垒", rarity = "rare", desc = "立刻获得 +1 护盾上限与 1 层护盾；每进入新层自动修复 1 层破损护盾。" },
    { id = "blood_chalice", name = "鲜血圣杯", rarity = "rare", desc = "无伤通过守卫者或挑战房时，恢复 1 颗红心并 +1 红心上限。" },
    { id = "soul_lantern", name = "引魂提灯", rarity = "epic", desc = "每通关 3 个房间获得 1 颗蓝魂心。" },
    { id = "phoenix_ash", name = "余烬之羽", rarity = "legendary", desc = "立刻赋予「摆渡人之币」免死祝福，且每层额外 +1 红心回复。" },
    { id = "kevlar_vest", name = "防爆背心", rarity = "epic", desc = "每房首次踩雷伤害减免 1 点（单倍雷直接免疫！）。" },
    { id = "bone_charm", name = "白骨护符", rarity = "common", desc = "重雷（2 伤）对你仅造成 1 点伤害。" },
    { id = "vampire_fang", name = "血族獠牙", rarity = "rare", desc = "在血之契约店或祭坛献祭生命时，每次额外获得 10 金币。" },
    { id = "sacred_aegis", name = "神圣庇护", rarity = "legendary", desc = "每进入新层自动获得 1 颗蓝魂心与 1 层护盾。" },
    { id = "stone_skin", name = "磐石之肤", rarity = "common", desc = "地窖踩中陷阱不会退出房间，改为安全摧毁陷阱！" },

    -- Artifacts, Rarity & Utility (12)
    { id = "battery_pack", name = "超载电池", rarity = "rare", desc = "每通关 1 个房间，神器额外多充能 +1。" },
    { id = "arcane_capacitor", name = "奥术电容", rarity = "epic", desc = "所有神器最大充能需求 -1（最低为 1）。" },
    { id = "relic_magnet", name = "遗物磁石", rarity = "rare", desc = "宝箱 100% 开出遗物，且绝不会出现拟态怪！" },
    { id = "wreckers_hammer", name = "碎器重锤", rarity = "epic", desc = "在篝火或铁匠铺摧毁遗物时，获得 +1 红心上限、1 蓝心与 15 金币！" },
    { id = "four_leaf_clover", name = "四叶幸运草", rarity = "rare", desc = "幸运 +2，显著提高史诗与传说遗物出现权重。" },
    { id = "curse_ward", name = "镇咒圣钉", rarity = "epic", desc = "每层守卫者房间承载的诅咒数 -1，且暗影心破碎有 50% 概率不附加诅咒。" },
    { id = "shadow_cloak", name = "暗影斗篷", rarity = "rare", desc = "每个棋盘的地雷总数减少 2 枚（最低 2 枚）。" },
    { id = "flag_master", name = "旗帜宗师", rarity = "common", desc = "每房前 3 次插旗不会破坏「无旗」结算奖励！" },
    { id = "quick_chord", name = "迅捷和弦", rarity = "common", desc = "和弦翻开 4 格及以上时，立即返还 +1 金币。" },
    { id = "mirror_shard", name = "镜像碎片", rarity = "legendary", desc = "每使用一次神器，有 50% 概率立刻返还 1 点充能并标记 1 安全格。" },
    { id = "vault_pass", name = "金库通行令", rarity = "rare", desc = "进入金库只需消耗 1 把钥匙（而非 2 把），并立刻赠送 1 把钥匙。" },
    { id = "chaos_orb", name = "混沌魔珠", rarity = "epic", desc = "每持有 1 项活跃诅咒，通关任意房间额外 +5 金币。" },
}

-- 29 Achievements (tracked persistently in Profile)
Items.Achievements = {
    { id = "first_clear", name = "初入暗影", desc = "完成任意 1 个扫雷房间。", check = function(s) return (s.totalStagesDone or 0) >= 1 end },
    { id = "floor1_boss", name = "洞窟征服者", desc = "击败第 1 层暗影洞窟守卫。", check = function(s) return (s.maxFloorReached or 1) >= 2 end },
    { id = "floor2_boss", name = "裂隙行者", desc = "击败第 2 层虚空裂隙守卫。", check = function(s) return (s.maxFloorReached or 1) >= 3 end },
    { id = "floor3_boss", name = "地幔破阵", desc = "击败第 3 层熔岩地幔守卫。", check = function(s) return (s.maxFloorReached or 1) >= 4 end },
    { id = "first_win", name = "深渊凯旋", desc = "击败第 4 层深渊核心赢得整局胜利！", check = function(s) return (s.runSuccess or 0) >= 1 end },
    { id = "three_wins", name = "老兵归来", desc = "累计赢得 3 次完整胜利（解锁老兵）。", check = function(s) return (s.runSuccess or 0) >= 3 end },
    { id = "endless_walker", name = "无尽深潜", desc = "在无尽模式抵达第 5 层或更深。", check = function(s) return (s.maxFloorReached or 1) >= 5 end },
    { id = "no_damage_stage", name = "纤尘不染", desc = "单房达成无伤结算。", check = function(s) return (s.noDamageStages or 0) >= 1 end },
    { id = "no_flag_stage", name = "盲扫大师", desc = "单房达成无旗结算。", check = function(s) return (s.noFlagStages or 0) >= 1 end },
    { id = "perfect_quad", name = "四星大满贯", desc = "单房同时拿满效率/速度/无伤/无旗 4 项奖励。", check = function(s) return (s.quadBonuses or 0) >= 1 end },
    { id = "challenge_ace", name = "挑战克星", desc = "成功完成 1 个挑战房并兑现托管金币。", check = function(s) return (s.challengesWon or 0) >= 1 end },
    { id = "shop_reroll_8", name = "豪掷千金", desc = "单局商店累计刷新 ≥ 8 次（解锁赌徒）。", check = function(s) return (s.maxShopRerolls or 0) >= 8 end },
    { id = "shields_3", name = "铜墙铁壁", desc = "单局累计获得 ≥ 3 层护盾（解锁哨兵）。", check = function(s) return (s.maxShieldsGained or 0) >= 3 end },
    { id = "blue_9", name = "魂海之主", desc = "同时持有 ≥ 9 颗蓝魂心（解锁死神）。", check = function(s) return (s.maxBlueHeartsHeld or 0) >= 9 end },
    { id = "black_5", name = "禁忌裂痕", desc = "累计破碎 ≥ 5 颗暗影心（解锁异端）。", check = function(s) return (s.totalBlackHeartsBroken or 0) >= 5 end },
    { id = "gold_100", name = "暗影财阀", desc = "单局同时持有 ≥ 100 金币。", check = function(s) return (s.maxGoldHeld or 0) >= 100 end },
    { id = "relics_8", name = "博物藏家", desc = "单局同时持有 ≥ 8 件遗物。", check = function(s) return (s.maxRelicsHeld or 0) >= 8 end },
    { id = "artifact_10", name = "神器掌控", desc = "累计发动神器 ≥ 10 次。", check = function(s) return (s.artifactsUsed or 0) >= 10 end },
    { id = "altar_purge", name = "血祭降咒", desc = "在暗影祭坛完成全部 3 阶献祭降低本层诅咒。", check = function(s) return (s.altarFullPurges or 0) >= 1 end },
    { id = "crypt_clear", name = "地窖生还", desc = "成功扫清 1 座地窖赢取遗物。", check = function(s) return (s.cryptsCleared or 0) >= 1 end },
    { id = "vault_open", name = "金库盗影", desc = "消耗钥匙开启 1 座金库。", check = function(s) return (s.vaultsOpened or 0) >= 1 end },
    { id = "mimic_survivor", name = "拟态克星", desc = "遭遇拟态怪宝箱并存活。", check = function(s) return (s.mimicsSurvived or 0) >= 1 end },
    { id = "angel_blessed", name = "天使垂青", desc = "达成天使恩典并领取史诗+遗物。", check = function(s) return (s.angelsVisited or 0) >= 1 end },
    { id = "ferryman_saved", name = "死里逃生", desc = "通过摆渡人之币免死一次。", check = function(s) return (s.ferrymanSaves or 0) >= 1 end },
    { id = "egg_hatched", name = "破壳回响", desc = "成功孵化 1 枚回响之卵。", check = function(s) return (s.eggsHatched or 0) >= 1 end },
    { id = "cursed_win", name = "携咒凯旋", desc = "携带 ≥ 2 项诅咒完成任意房间。", check = function(s) return (s.cursedStagesWon or 0) >= 1 end },
    { id = "mines_50", name = "排雷专家", desc = "累计安全排雷或通关房间 ≥ 25 次。", check = function(s) return (s.totalStagesDone or 0) >= 25 end },
    { id = "score_1000", name = "深渊传奇", desc = "单局最终得分达到 1000 分以上。", check = function(s) return (s.bestScore or 0) >= 1000 end },
    { id = "all_classes", name = "六道皆通", desc = "解锁全部 6 位地牢探索者。", check = function(s)
        local unlocked = 0
        for _, cls in ipairs(Items.Classes) do
            if cls.isUnlocked(s) then unlocked = unlocked + 1 end
        end
        return unlocked >= 6
    end },
}

-- Build fast ID lookup tables
Items.ClassById = {}
for _, c in ipairs(Items.Classes) do Items.ClassById[c.id] = c end
Items.ConsumableById = {}
for _, c in ipairs(Items.Consumables) do Items.ConsumableById[c.id] = c end
Items.RelicById = {}
for _, r in ipairs(Items.Relics) do Items.RelicById[r.id] = r end

-- Floor-scaled rarity tables (matching Minato's PoolPerFloor & HeartRoomPoolPerFloor)
local POOL_PER_FLOOR = {
    [1] = { common = 62, rare = 28, epic = 8, legendary = 2 },
    [2] = { common = 48, rare = 34, epic = 14, legendary = 4 },
    [3] = { common = 36, rare = 36, epic = 20, legendary = 8 },
    [4] = { common = 26, rare = 36, epic = 25, legendary = 13 },
}

local HEART_POOL_PER_FLOOR = {
    [1] = { common = 25, rare = 45, epic = 24, legendary = 6 },
    [2] = { common = 15, rare = 42, epic = 31, legendary = 12 },
    [3] = { common = 10, rare = 35, epic = 37, legendary = 18 },
    [4] = { common = 5, rare = 30, epic = 40, legendary = 25 },
}

-- Pick items with floor rarity, Luck, minRarity, ReferenceIDs 2-ticket synergy, and Trophy (-3..+3) weights!
function Items.RollRelics(session, count, opts)
    opts = opts or {}
    local floorKey = math.max(1, math.min(4, session.effectiveFloor or session.floor or 1))
    local basePool = opts.heartPool and HEART_POOL_PER_FLOOR[floorKey] or POOL_PER_FLOOR[floorKey]
    local luck = (session.luck or 0) + (session:HasRelic("four_leaf_clover") and 2 or 0)
    local minRank = opts.minRank or 1
    local exclude = {}
    for _, rId in ipairs(session.relics or {}) do exclude[rId] = true end
    if opts.exclude then
        for id in pairs(opts.exclude) do exclude[id] = true end
    end

    local trophyWeights = (session.profile and session.profile.trophyWeights) or {}
    local candidates = {}
    for _, rel in ipairs(Items.Relics) do
        local rInfo = Items.RARITY[rel.rarity] or Items.RARITY.common
        if (not exclude[rel.id]) and rInfo.rank >= minRank then
            local baseW = basePool[rel.rarity] or 20
            -- Luck shifts weight toward rare/epic/legendary
            if rInfo.rank >= 3 then baseW = baseW + luck * 6
            elseif rInfo.rank == 2 then baseW = baseW + luck * 3 end
            -- ReferenceIDs synergy: if player already owns a referenced partner relic, x2 tickets!
            if rel.refs then
                for _, refId in ipairs(rel.refs) do
                    if session:HasRelic(refId) then
                        baseW = baseW * 2.0
                        break
                    end
                end
            end
            -- Trophy weight tuner (-3..+3): each step adjusts weight by +/- 28% (min 15%)
            local tw = trophyWeights[rel.id] or 0
            local mult = math.max(0.15, 1.0 + tw * 0.28)
            candidates[#candidates + 1] = { item = rel, weight = baseW * mult }
        end
    end

    local out = {}
    local rng = session.rng
    for _ = 1, count do
        if #candidates == 0 then break end
        local picked, idx = rng:WeightedPick(candidates, function(e) return e.weight end)
        if picked then
            out[#out + 1] = picked.item
            table.remove(candidates, idx)
        end
    end
    return out
end

function Items.RollConsumables(session, count, opts)
    opts = opts or {}
    local floorKey = math.max(1, math.min(4, session.effectiveFloor or session.floor or 1))
    local basePool = POOL_PER_FLOOR[floorKey]
    local luck = (session.luck or 0) + (session:HasRelic("four_leaf_clover") and 2 or 0)
    local minRank = opts.minRank or 1
    local used = {}
    local out = {}
    local rng = session.rng

    local candidates = {}
    for _, cons in ipairs(Items.Consumables) do
        local rInfo = Items.RARITY[cons.rarity] or Items.RARITY.common
        if rInfo.rank >= minRank then
            local w = basePool[cons.rarity] or 20
            if rInfo.rank >= 3 then w = w + luck * 4 end
            candidates[#candidates + 1] = { item = cons, weight = w }
        end
    end

    for _ = 1, count do
        local pool = {}
        for _, c in ipairs(candidates) do
            if not used[c.item.id] then pool[#pool + 1] = c end
        end
        if #pool == 0 then pool = candidates end
        local picked = rng:WeightedPick(pool, function(e) return e.weight end)
        if picked then
            used[picked.item.id] = true
            out[#out + 1] = picked.item
        end
    end
    return out
end

-- Data-Driven Filter / Event Hook Engine bound to a session
function Items.CreateHooks(session)
    local h = {}

    function h:ApplyFilter(hookName, value, ctx)
        ctx = ctx or {}
        local v = value
        if hookName == "MinesOnBoard" then
            if session:HasRelic("shadow_cloak") then v = v - 2 end
        elseif hookName == "GoldCells" then
            if session:HasRelic("extra_coin") then v = v + 1 end
        elseif hookName == "GoldCellValue" then
            if session:HasBlessing("soul_coins") then v = v + 2 end
            if ctx.cell and ctx.cell.number == 3 and session:HasRelic("lucky_three") then
                v = v + 3
            end
            if ctx.viaChord and session:HasRelic("prospectors_pick") then
                v = v + 2
            end
        elseif hookName == "NormalClick" then
            if session:HasBlessing("ggez") then v = math.max(0, v - 1) end
        elseif hookName == "ChordClick" then
            if session:HasRelic("scholars_monocle") or session:HasBlessing("ggez") then v = 0 end
        elseif hookName == "FlagClick" then
            if session:HasRelic("swift_quill") or session:HasBlessing("ggez") then v = 0 end
        elseif hookName == "StageBonusEarnings" then
            if session:HasRelic("tip_jar") then v = v + 3 end
        elseif hookName == "MineDamage" then
            if ctx.cell and (ctx.cell.weight or 1) >= 2 and session:HasRelic("bone_charm") then
                v = 1
            end
            if session:HasRelic("kevlar_vest") and not session.stageKevlarUsed then
                session.stageKevlarUsed = true
                v = math.max(0, v - 1)
            end
        elseif hookName == "ShopDiscountPct" then
            local pct = v + math.min(50, (session.discountStacks or 0) * 10)
            if session:HasRelic("merchant_seal") then pct = pct + 15 end
            if session:HasRelic("loyalty_card") and ((session.shopPurchases or 0) + 1) % 4 == 0 then
                pct = pct + 25
            end
            v = math.min(75, pct)
        elseif hookName == "GoldHeartCost" then
            v = math.max(0, 15 - (session:HasRelic("gold_tooth") and 5 or 0))
        elseif hookName == "ArtifactMaxCharge" then
            if session:HasRelic("arcane_capacitor") then v = math.max(1, v - 1) end
        elseif hookName == "VaultKeyCost" then
            if session:HasRelic("vault_pass") then v = 1 end
        end
        return v
    end

    return h
end

return Items

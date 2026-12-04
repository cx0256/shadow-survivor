-- AUTO-GENERATED from levels/shadow_arenas.ldtk by dev/compile_ldtk.py
-- Edit levels/shadow_arenas.ldtk in LDtk or via ldtk-mcp, then re-run compile_ldtk.py.
local LevelData = {}
LevelData.Arenas = {
    {
        id = "Arena_1_OpenDungeon",
        name = "开阔地牢",
        desc = "黑曜石主厅，两侧石柱可绕行；设火药桶、暗影地刺与西侧治愈泉。",
        formation = "normal",
        biome = "obsidian",
        pillars = {{x=192,y=288,w=48,h=48}, {x=720,y=288,w=48,h=48}},
        barrels = {{x=324,y=212,r=14}, {x=636,y=412,r=14}},
        spikes = {{x=312,y=412,r=22,phase=0.00}, {x=648,y=212,r=22,phase=1.40}},
        springs = {{x=118,y=312,r=24}},
        torches = {{x=144,y=97}, {x=480,y=97}, {x=816,y=97}, {x=144,y=515}, {x=816,y=515}},
    },
    {
        id = "Arena_2_BrokenGallery",
        name = "断柱回廊",
        desc = "横穿柱间走廊，绕柱避冲锋；首领冲锋后可反击，西北角设治愈泉。",
        formation = "gallery",
        biome = "gallery",
        pillars = {{x=288,y=186,w=72,h=76}, {x=288,y=354,w=72,h=76}, {x=600,y=186,w=72,h=76}, {x=600,y=354,w=72,h=76}},
        barrels = {{x=174,y=308,r=14}, {x=786,y=308,r=14}},
        spikes = {{x=408,y=152,r=22,phase=0.00}, {x=552,y=464,r=22,phase=1.40}},
        springs = {{x=148,y=168,r=24}},
        torches = {{x=144,y=97}, {x=480,y=97}, {x=816,y=97}, {x=144,y=515}, {x=816,y=515}},
    },
    {
        id = "Arena_3_MoltenAltar",
        name = "熔火祭坛",
        desc = "玄武岩祭坛环抱中央战场，三连火药桶可触发连锁爆破清屏。",
        formation = "ember",
        biome = "molten",
        pillars = {{x=232,y=204,w=56,h=56}, {x=672,y=204,w=56,h=56}, {x=256,y=384,w=52,h=48}, {x=652,y=384,w=52,h=48}},
        barrels = {{x=388,y=236,r=14}, {x=480,y=268,r=14}, {x=572,y=236,r=14}},
        spikes = {{x=356,y=444,r=22,phase=0.40}, {x=604,y=444,r=22,phase=2.10}},
        springs = {{x=132,y=312,r=24}},
        torches = {{x=120,y=97}, {x=336,y=97}, {x=624,y=97}, {x=840,y=97}, {x=240,y=515}, {x=720,y=515}},
    },
    {
        id = "Arena_4_FrostHuntingGround",
        name = "冰封猎场",
        desc = "错落寒冰方尖碑分割战线，东西双治愈泉助你高速游走拉扯。",
        formation = "hunt",
        biome = "frost",
        pillars = {{x=216,y=196,w=52,h=64}, {x=692,y=196,w=52,h=64}, {x=356,y=296,w=48,h=48}, {x=556,y=296,w=48,h=48}},
        barrels = {{x=168,y=404,r=14}, {x=792,y=404,r=14}},
        spikes = {{x=304,y=424,r=22,phase=0.00}, {x=656,y=424,r=22,phase=1.60}},
        springs = {{x=136,y=168,r=24}, {x=824,y=168,r=24}},
        torches = {{x=144,y=97}, {x=480,y=97}, {x=816,y=97}, {x=144,y=515}, {x=816,y=515}},
    },
}
return LevelData

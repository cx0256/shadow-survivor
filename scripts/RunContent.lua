-- Small, shared content definitions. Gameplay owns execution and safety checks.
-- Existing array order and save IDs remain stable when adding new entries.
---@class RunContentAPI
---@field Durations number[]
---@field Budget table<string, number>
---@field Contracts table[]
---@field Arenas table[]
---@field Themes table[]
---@field WaveNames string[]
---@field RoutineDecks string[][]
---@field GuardDecks table<string, table>
---@field GuardSchedule string[]
---@field NextWaveRisk table
---@field Formations table<string, table>
---@field SpecialCap fun(wave: number): number
---@field Formation fun(g: table): table, boolean
---@type RunContentAPI
local Content={}
local LevelData=require "LevelData"
Content.Durations={20,25,30,35,40,45,50,60}
Content.Budget={enemies=64,specialBase=2,specialMax=4,specialStep=3}
-- Wave 3–7 optional encounters. No new enemy types, currency or wave time.
Content.GuardDecks={
    rush={id="rush",name="突进",hint="侧移躲开冲锋",kinds={"zombie","hunter","bat"}},
    armored={id="armored",name="重装",hint="留够时间清理厚血",kinds={"zombie","zombie","skeleton"}},
    ranged={id="ranged",name="远程",hint="优先处理法师",kinds={"mage","skeleton","bat"}},
}
Content.GuardSchedule={"rush","ranged","armored","ranged","rush"}
-- One optional wave per run; no potion is consumed or permanently removed.
Content.NextWaveRisk={id="no_potion",reward=20,fromWave=3,toWave=7}
Content.Contracts={
    {id="standard",name="标准模式",short="标准",desc="8 波生存；击败首领或撑到最终波结束。"},
    {id="scarce",name="Ⅰ · 少药契约",short="少药",desc="初始药水从 2 瓶变为 1 瓶，其他补给照常。",initialPotions=1},
    {id="hunters",name="Ⅱ · 猎手编队",short="猎手",desc="第 2–7 波压境编队将一名普通成员替换为猎手，受数量上限限制。",
        replacement={kind="hunter",fromWave=2,toWave=7,banner="猎手编队 · 多一名直线冲锋猎手，留意蓄力"}},
    {id="elite",name="Ⅲ · 精英遭遇",short="精英",desc="第 6 波额外出现一名精英僵尸；仍可选择提前撤离。",
        encounter={wave=6,kind="zombie",x=480,y=155,banner="精英遭遇 · 厚血僵尸入场，仍可完成目标后撤离"}},
}
local function arenaEntry(index,fallbackName,fallbackDesc,fallbackFormation,fallbackBiome,fallbackPillars,bossProfile)
    local ld=LevelData.Arenas and LevelData.Arenas[index]
    return {
        name=(ld and ld.name) or fallbackName,
        desc=(ld and ld.desc) or fallbackDesc,
        formation=(ld and ld.formation) or fallbackFormation,
        biome=(ld and ld.biome) or fallbackBiome,
        boss=bossProfile,
        pillars=(ld and ld.pillars) or fallbackPillars,
        barrels=(ld and ld.barrels) or {},
        spikes=(ld and ld.spikes) or {},
        springs=(ld and ld.springs) or {},
        torches=(ld and ld.torches) or {},
    }
end

Content.Arenas={
    arenaEntry(1,"开阔地牢","黑曜石主厅，两侧短柱可绕行；设火药桶、暗影地刺与西侧治愈泉。","normal","obsidian",
        {{x=192,y=288,w=48,h=48},{x=720,y=288,w=48,h=48}},nil),
    arenaEntry(2,"断柱回廊","横穿柱间通道，绕柱避冲锋；首领冲锋后可反击。","gallery","gallery",
        {{x=288,y=186,w=72,h=76},{x=288,y=354,w=72,h=76},{x=600,y=186,w=72,h=76},{x=600,y=354,w=72,h=76}},
        {id="gallery_guard",name="回廊守卫",recovery=0.75}),
    arenaEntry(3,"熔火祭坛","玄武岩祭坛环抱中央战场，三连火药桶可触发连锁爆破清屏。","ember","molten",
        {{x=232,y=204,w=56,h=56},{x=672,y=204,w=56,h=56},{x=256,y=384,w=52,h=48},{x=652,y=384,w=52,h=48}},
        {id="molten_warden",name="熔坛守卫",recovery=0.65}),
    arenaEntry(4,"冰封猎场","错落寒冰方尖碑分割战线，东西双治愈泉助你高速游走拉扯。","hunt","frost",
        {{x=216,y=196,w=52,h=64},{x=692,y=196,w=52,h=64},{x=356,y=296,w=48,h=48},{x=556,y=296,w=48,h=48}},nil),
}
Content.Themes={
    {id="free",name="自由组合",short="自由",desc="沿用手动选择的角色、武器、场景和挑战。"},
    {id="ember_gallery",name="余烬回廊",short="余烬",arena=2,starter=3,role=1,contract=1,
        formation="ember",formationName="余烬编队",fromWave=3,toWave=7,
        desc="回廊场景，均衡者、法杖与标准模式起步；第 3–7 波由厚血前排掩护后排法师。可另选武器与挑战。"},
    {id="frost_hunt",name="猎影围城",short="猎影",arena=1,starter=2,role=3,contract=1,
        formation="hunt",formationName="猎影编队",fromWave=3,toWave=7,
        desc="开阔地牢，游侠、长弓与标准模式起步；第 3–7 波由猎手与蝠群高速包夹。可另选武器与挑战。"},
}
Content.WaveNames={"骷髅潮","蝠群突袭","法师交叉火力","重装围猎",
    "追击与封锁","暗影军团","最后的围城","首领决战"}
Content.RoutineDecks={
    {"skeleton","bat","skeleton","skeleton","bat"},
    {"bat","skeleton","hunter","bat","skeleton"},
    {"skeleton","mage","bat","hunter","skeleton"},
    {"zombie","bat","skeleton","hunter","mage","skeleton"},
    {"skeleton","hunter","bat","mage","zombie","bat"},
    {"zombie","hunter","mage","bat","skeleton","mage"},
    {"bat","hunter","zombie","mage","skeleton","hunter"},
    {"zombie","bat","mage","hunter","skeleton","zombie"},
}
---@type table<string, table>
Content.Formations={
    normal={id="normal",direction="random",arc=0.22,baseRadius=205,alternateRadius=40,
        decks={{"skeleton","bat","skeleton"},{"hunter","bat","bat","skeleton"},
            {"mage","skeleton","hunter","bat"},{"zombie","skeleton","hunter","bat","mage"},
            {"hunter","zombie","mage","bat","skeleton"}}},
    gallery={id="gallery",direction="horizontal",fromWave=2,arc=0.22,
        radii={zombie=190,mage=270,other=235},openingWave=2,
        openingDeck={"zombie","bat","skeleton","hunter"},deck={"zombie","skeleton","mage","hunter","bat"},
        banner="柱廊压阵 · 绕柱避开直线冲锋"},
    ember={id="ember",direction="horizontal",arc=0.22,frontKind="zombie",frontArc=0,
        radii={zombie=190,mage=270,other=235},deck={"zombie","mage","skeleton","mage","bat","hunter"},
        banner="余烬编队 · 绕柱接近后排法师"},
    hunt={id="hunt",direction="random",arc=0.24,baseRadius=205,alternateRadius=36,
        deck={"hunter","bat","skeleton","hunter","bat","mage"},
        banner="猎影编队 · 留意高速猎手与侧翼蝠群"},
}

function Content.SpecialCap(wave)
    return math.min(Content.Budget.specialMax,Content.Budget.specialBase+math.floor(wave/Content.Budget.specialStep))
end

function Content.Formation(g)
    local theme=Content.Themes[g.theme or 1]
    if theme and theme.formation and g.arena==theme.arena and g.wave>=theme.fromWave and g.wave<=theme.toWave then
        return Content.Formations[theme.formation],true
    end
    ---@type table
    local arena=Content.Arenas[g.arena]
    local profile=rawget(Content.Formations,arena.formation)
    if profile.fromWave and g.wave<profile.fromWave then return Content.Formations.normal,false end
    return profile,false
end

return Content

local UI=require "urhox-libs/UI"
local T=require "DungeonTheme"
---@type {Roles: table[], Merge: fun(g: table, index: number): boolean}
local Builds=require "Builds"
local Survival=require "Survival"
---@type RunContentAPI
local Content=require "RunContent"
---@type CombatTrialsAPI
local Trials=require "CombatTrials"
---@type DungeonModuleAPI
local Dungeon=require "Dungeon"
local RewardAds=require "RewardAds"
---@type AnalyticsAPI
local Analytics=require "Analytics"
---@type DailyTrialAPI
local DailyTrial=require "DailyTrial"
---@type AchievementsAPI
local Achievements=require "Achievements"
---@type SeasonPassAPI
local SeasonPass=require "SeasonPass"
---@type SoulBlessingsAPI
local Soul=require "SoulBlessings"
local WeaponEvolutions=require "WeaponEvolutions"
local Screens={}
local C=T.C

---@param hud table
local function feedback(hud,message)
    hud.message=message hud.lastState=""
end

local function section(number,title)
    return T.Row({T.Badge(number,C.gold),T.Label(title,15,C.paper)})
end

---@param g table
local function unlockedRecipes(g)
    local names={}
    for kind=1,3 do
        if g.weaponEvolutions[kind] then names[#names+1]=g:RecipeStatus(kind).name end
    end
    return names
end

---@param g table
local function unlockedPerks(g)
    local names={}
    for _,id in ipairs(g.perkOrder or {}) do
        local def=Soul.ById[id]
        local rank=Soul.Rank(g,id)
        if def and rank>0 then names[#names+1]=def.name.." Lv."..rank end
    end
    return names
end

---@param hud table
function Screens.Title(hud)
    local g=hud.game
    local compact=UI.GetWidth()<760
    local unlocks=g:Unlocks(DungeonApp and DungeonApp.testing or false)
    local keyArtWindow=UI.Panel{id="title-keyart-window",width="100%",height=compact and 92 or 128,
        backgroundColor={6,8,16,38},borderColor=C.gold,borderWidth=2,padding=8,justifyContent="flex-end",
        children={UI.Panel{width="100%",padding=4,backgroundColor={11,13,22,186},
            children={T.Label("◆ 暗影深渊 · 灵魂觉醒 · 四大秘境 ◆",11,C.gold,"center")}}}}
    ---@type Widget[]
    local intro={keyArtWindow,T.Label("S H A D O W   /   S U R V I V O R S",10,C.gold),
        T.Label("暗影幸存者",compact and 30 or 34,C.paper),T.Rule(C.gold),
        T.Label("带着你的武器，\n签下最后一份生存契约。",15,C.muted),
        T.Row({T.Badge("8 波生存"),T.Badge("6 武器槽"),T.Badge("主动闯关")},{flexWrap="wrap"}),
        T.Label("追宝或封印裂隙，完成可开捷径\n完成后可撤离，也可留下收集\n翻滚避开攻击，下一击反击1.8倍\n武器、遗物与锻造券，组成进化",12,C.muted),
        T.Label("最高第 "..g.save.bestWave.." 波  ·  胜利 "..g.save.clears.." 局"
            ..((g.save.journal.bestEndlessWave or 0)>8 and ("  ·  深渊 "..g.save.journal.bestEndlessWave.." 波") or ""),12,C.gold)}
    if compact then
        table.remove(intro,5)
        table.remove(intro,2) -- The fixed header already carries the English kicker.
    end
    if unlocks.arenasAndThemes then
        intro[#intro+1]=T.Button("场景 · "..Dungeon.Arenas[g.arena].name.."  [切换]",function()
            g:SetArena(g.arena%#Dungeon.Arenas+1)
        end,"100%","arena-toggle")
        intro[#intro+1]=T.Label(Dungeon.Arenas[g.arena].desc,12,C.muted)
    end
    ---@type Widget[]
    local choices={}
    if unlocks.roles then
        choices[#choices+1]=section("01","选择契约者")
        local roles={}
        for i,role in ipairs(Builds.Roles) do
            local index=i
            local b=T.Button((g.role==i and "◆ " or "")..role.name,function() g.role=index hud.lastState="" end,compact and "48%" or "23%","role-"..i,g.role==i and "primary" or nil)
            roles[#roles+1]=b
        end
        choices[#choices+1]=T.Row(roles,{flexWrap="wrap",gap=6})
        choices[#choices+1]=T.Label(Builds.Roles[g.role].desc,13,C.gold)
    end
    choices[#choices+1]=section(unlocks.roles and "02" or "01","选择初始武器")
    local weaponCards={}
    for i,w in ipairs(Dungeon.Weapons) do
        local index=i
        local detail=w.detail..(i==2 and "\n拉开距离，让追兵排成一线" or "")
        local select=T.Button(g.starter==i and "◆ 已装备" or ("选用  ["..i.."]"),function() g:SetWeapon(index) hud.lastState="" end,"100%","starter-"..i)
        weaponCards[#weaponCards+1]=T.ActionCard({
            T.Badge("0"..i,T.Weapon[i]),T.Label(w.name,16,T.Weapon[i]),
            T.Label(detail,12,C.muted)
        },select,{id="starter-card-"..i,width=compact and "100%" or "31%",height=(compact and 172 or 210)+T.ButtonHeight()-42,
            flexGrow=1,flexShrink=0,padding=10,gap=8,borderColor=g.starter==i and T.Weapon[i] or C.line})
    end
    choices[#choices+1]=T.Row(weaponCards,{width="100%",flexWrap="wrap",alignItems="stretch",gap=7})
    if unlocks.contracts then
        choices[#choices+1]=section("03","选择本局规则")
        local contracts={}
        for i,contract in ipairs(Dungeon.Contracts) do
            local index=i
            local selected=g.contract==i
            local button=T.Button((selected and "◆ " or "")..contract.name,function() g:SetContract(index) end,
                compact and "48%" or "23%","contract-select-"..i,selected and "primary" or nil)
            button:SetDisabled(selected)
            contracts[#contracts+1]=button
        end
        choices[#choices+1]=T.Row(contracts,{width="100%",flexWrap="wrap",gap=6})
        choices[#choices+1]=T.Label(Dungeon.Contracts[g.contract].desc,13,C.gold,nil,"contract-rule")
        choices[#choices+1]=T.Label("每局只选一条规则，三档挑战互不叠加。通关获得记录标记。",12,C.muted)
    end
    if unlocks.arenasAndThemes then
        choices[#choices+1]=section("04","主题试玩")
        choices[#choices+1]=T.Button("主题 · "..Dungeon.Themes[g.theme].name.."  [切换]",function()
            g:SetTheme(g.theme%#Dungeon.Themes+1)
        end,"100%","theme-toggle",g.theme>1 and "primary" or nil)
        choices[#choices+1]=T.Label(Dungeon.Themes[g.theme].desc,13,C.gold,nil,"theme-rule")
    end
    if unlocks.daily then
        local cfg=DailyTrial.Config()
        local best=g.save.journal.dailyBest and g.save.journal.dailyBest[cfg.dateKey] or 0
        choices[#choices+1]=T.Button("今日暗影试炼 · 固定种子排行"..(best>0 and ("（最高 "..best.."）") or ""),function()
            if g.state=="title" then
                g.seasonMode=false
                g.state="daily"
                DailyTrial.RefreshLeaderboard(g)
            end
        end,"100%","open-daily")
    end
    if unlocks.season then
        local season=g.seasonConfig or SeasonPass.Current()
        local pts=g.save.journal.seasonPoints and g.save.journal.seasonPoints[season.id] or 0
        local rank=SeasonPass.RankInfo(pts)
        choices[#choices+1]=T.Button((g.seasonMode and "◆ 赛季词缀已开启 · " or "开启赛季词缀 · ")..season.name,function()
            if g:ToggleSeason() then hud.lastState="" end
        end,"100%","season-toggle",g.seasonMode and "primary" or nil)
        choices[#choices+1]=T.Label("称号「"..rank.title.."」("..rank.points.."分) · "..season.desc,12,g.seasonMode and C.jade or C.muted,nil,"season-rule")
    end
    if unlocks.sanctuary then
        local sanctuaryItems={
            T.Label("暗影圣坛 · 余烬潜能（持有 "..(g.save.gold or 0).." 余烬）",14,C.gold),
            T.Label("消费累计结算余烬强化永久潜能；每日试炼榜自动屏蔽加成以确保公平。",11,C.muted),
        }
        local upgradeBtns={}
        for _,def in ipairs(Soul.SanctuaryDefs) do
            local key=def.key
            local lv=Soul.SanctuaryLevel(g.save,key)
            local cost=Soul.SanctuaryCost(key,lv)
            local maxed=lv>=def.max
            local canAfford=not maxed and (g.save.gold or 0)>=cost
            local btnLabel=maxed and (def.name.." MAX · "..def.summary(lv))
                or (def.name.." Lv."..lv.."→"..(lv+1).." · "..cost.."余烬")
            local btn=T.Button(btnLabel,function()
                local _,msg=g:UpgradeSanctuary(key)
                feedback(hud,msg)
            end,compact and "100%" or "48%","sanctuary-"..key,canAfford and "primary" or nil)
            btn:SetDisabled(not canAfford)
            upgradeBtns[#upgradeBtns+1]=btn
        end
        sanctuaryItems[#sanctuaryItems+1]=T.Row(upgradeBtns,{width="100%",flexWrap="wrap",justifyContent="space-between",gap=6})
        local spent=Soul.SanctuaryTotalSpent(g.save)
        if spent>0 then
            sanctuaryItems[#sanctuaryItems+1]=T.Button("重置圣印（全额返还 "..spent.." 余烬）",function()
                local _,msg=g:ResetSanctuary()
                feedback(hud,msg)
            end,"100%","sanctuary-reset")
        end
        if hud.message and hud.message~="" then
            sanctuaryItems[#sanctuaryItems+1]=T.Label(hud.message,11,C.jade)
        end
        choices[#choices+1]=T.Panel(sanctuaryItems,{id="sanctuary-panel",width="100%",padding=10,gap=7,borderColor=C.gold})
    end
    if not unlocks.roles then
        choices[#choices+1]=T.Label("完成 1 局解锁更多契约者；通关或游玩 3 局解锁新场景与挑战规则。",12,C.muted,nil,"title-unlock-hint")
    elseif not unlocks.contracts then
        choices[#choices+1]=T.Label("通关任意一局后，解锁三档独立挑战与完整图鉴。",12,C.muted,nil,"title-unlock-hint")
    end
    local body=T.Row({T.Panel(intro,{id="title-intro",width=compact and "100%" or "36%",
        minHeight=(compact and 330 or 420)+T.ButtonHeight(),borderColor=C.gold,padding=compact and 14 or 22}),
        UI.Panel{id="title-choices",width=compact and "100%" or "61%",gap=10,children=choices}},
        {alignItems="stretch",flexDirection=compact and "column" or "row",width="100%"})
    -- Row helper intentionally fixes row direction; explicitly set compact flow.
    body:SetStyle({flexDirection=compact and "column" or "row"})
    local touch=T.TouchLayout()
    local startText=touch and (Dungeon.Weapons[g.starter].name.." · 开始一局") or "签订契约 · 开始一局  [Enter]"
    if g.contract>1 then startText=Dungeon.Contracts[g.contract].short.."挑战 · 开始"..(touch and "" or "  [Enter]") end
    if g.theme>1 then
        startText=Dungeon.Themes[g.theme].name..(g.contract>1 and (" · "..Dungeon.Contracts[g.contract].short) or "").." · 开始"
    end
    local footerActions={T.Button(startText,function() g:Start() end,unlocks.journal and "64%" or "100%","start","primary")}
    if unlocks.journal then
        footerActions[#footerActions+1]=T.Button("打法记录",function() if g.state=="title" then g.state="journal" end end,"34%","open-journal")
    end
    return {body}, {T.Label(touch and "左半屏拖动移动 · 3键操作 · 自动攻击" or "WASD 移动 · 空格翻滚 · E 引燃 · Q 切换角色",T.TouchUnits(11),C.muted),
        T.Row(footerActions,{width="100%",justifyContent="space-between"})}
end

---@param hud table
function Screens.Journal(hud)
    local g=hud.game
    local journal=g.save.journal
    local goals=g:MasteryGoals()
    local done,nextGoal=0,nil
    for _,goal in ipairs(goals) do
        if goal.done then done=done+1 elseif not nextGoal then nextGoal=goal end
    end
    local nextText=nextGoal and ("下一步 · "..nextGoal.name.."\n"..nextGoal.desc)
        or "本批目标与挑战已完成，试试不同角色和场景组合。"
    if not nextGoal then
        local outstanding=false
        for i=2,#Dungeon.Contracts do
            local contract=Dungeon.Contracts[i]
            if journal.contracts[contract.id]==0 then
                nextText="下一步 · "..contract.name.."\n"..contract.desc
                outstanding=true
                break
            end
        end
        if not outstanding then
            for i=2,#Dungeon.Themes do
                local theme=Dungeon.Themes[i]
                if journal.themes[theme.id]==0 then nextText="下一步 · 主题试玩「"..theme.name.."」" break end
            end
        end
    end
    local suggestion=T.Label(nextText,13,C.paper,nil,"journal-next-goal")
    ---@type Widget[]
    local body={T.Panel({T.Label("熟练标记  "..done.." / "..#goals,16,C.gold),suggestion,
        T.Label("完成目标获得记录标记。战力通过本局武器、遗物和进化获得。",12,C.muted)},
        {id="journal-summary",width="100%",padding=12,gap=8,borderColor=C.gold}),section("01","核心图鉴")}
    ---@type {kind: number, route: string, id: string}[]
    local catalog={{kind=1,route="cleave",id="sword_cleave"},{kind=1,route="breaker",id="sword_breaker"},
        {kind=2,route="base",id="bow_base"},{kind=2,route="sniper",id="bow_sniper"},
        {kind=3,route="base",id="staff_base"},{kind=3,route="zone",id="staff_zone"}}
    ---@type table<number, number[]>
    local weaponColors=T.Weapon
    for _,build in ipairs(catalog) do
        local recipe=g:RecipeStatus(build.kind,build.route)
        local record=journal.cores[build.id]
        body[#body+1]=T.Panel({T.Label(recipe.name,16,weaponColors[build.kind]),
            T.Label("II 阶"..Dungeon.Weapons[build.kind].name.." + "..recipe.item.." + 1 张夺宝券",12,C.paper),
            T.Label(recipe.desc,12,C.muted),
            T.Label((record.formed and "◆ 已成型" or "尚未成型").." · 携带通关 "..record.clears.." 次",12,record.formed and C.jade or C.muted)},
            {id="journal-core-"..build.id,width="100%",minHeight=164,padding=12,gap=6})
    end
    body[#body+1]=section("02","契约者战绩")
    local roles={}
    for i,role in ipairs(Builds.Roles) do
        local key=({"balanced","guard","ranger","scavenger"})[i]
        roles[#roles+1]=T.Badge(role.name.." · "..journal.roles[key].." 次通关",C.gold)
    end
    body[#body+1]=T.Row(roles,{width="100%",flexWrap="wrap"})
    body[#body+1]=section("03","熟练目标")
    for _,goal in ipairs(goals) do
        body[#body+1]=T.Panel({T.Row({T.Label((goal.done and "◆ " or "◇ ")..goal.name,14,goal.done and C.jade or C.paper),
            T.Label(goal.value.." / "..goal.target,12,C.gold)},{width="100%",justifyContent="space-between"}),
            T.Label(goal.desc,12,C.muted)},
            {id="mastery-"..goal.id,width="100%",minHeight=80,padding=10,gap=6})
    end
    for _,goal in ipairs(g:BranchGoals()) do
        body[#body+1]=T.Panel({T.Row({T.Label((goal.done and "◆ " or "◇ ")..goal.name,14,goal.done and C.jade or C.paper),
            T.Label(goal.value.." / "..goal.target,12,C.gold)},{width="100%",justifyContent="space-between"}),
            T.Label(goal.desc,12,C.muted)},
            {id="mastery-"..goal.id,width="100%",minHeight=80,padding=10,gap=6})
    end
    body[#body+1]=section("04","挑战记录")
    for i=2,#Dungeon.Contracts do
        local index=i
        local contract=Dungeon.Contracts[i]
        local clears=journal.contracts[contract.id]
        body[#body+1]=T.ActionCard({T.Label(contract.name,16,C.gold),T.Label(contract.desc,12,C.muted),
            T.Label((clears>0 and "◆ 已通关 · " or "尚未通关 · ")..clears.." 次",12,clears>0 and C.jade or C.muted)},
            T.Button("准备此挑战",function()
                if g.state~="journal" then return end
                g.state="title" g:SetContract(index)
            end,"100%","prepare-contract-"..i),
            {id="journal-contract-"..contract.id,width="100%",height=156+T.ButtonHeight(),padding=12,gap=7})
    end
    body[#body+1]=section("05","主题试玩")
    for i=2,#Dungeon.Themes do
        local index=i
        local theme=Dungeon.Themes[i]
        local clears=journal.themes[theme.id]
        body[#body+1]=T.ActionCard({T.Label(theme.name,16,C.gold),T.Label(theme.desc,12,C.muted),
            T.Label((clears>0 and "◆ 已通关 · " or "尚未通关 · ")..clears.." 次",12,clears>0 and C.jade or C.muted)},
            T.Button("准备此主题",function()
                if g.state~="journal" then return end
                g.state="title" g:SetTheme(index)
            end,"100%","prepare-theme-"..i),
            {id="journal-theme-"..theme.id,width="100%",height=182+T.ButtonHeight(),padding=12,gap=7})
    end
    body[#body+1]=T.Label("打法明细从支持记录的版本开始累计。旧版总战绩继续保留。",12,C.muted)
    local footer={T.Button("返回开局选择",function() if g.state=="journal" then g.state="title" end end,260,"journal-back","primary")}
    if Achievements.CanShowNative() then
        footer[#footer+1]=T.Button("TapTap 成就",function() Achievements.ShowNative() end,210,"show-native-achievements")
    end
    return body,footer
end

---@param hud table
function Screens.Daily(hud)
    local g=hud.game
    local cfg=DailyTrial.Config()
    local best=g.save.journal.dailyBest and g.save.journal.dailyBest[cfg.dateKey] or 0
    local body={
        T.Panel({
            T.Label(cfg.title,18,C.gold),
            T.Label("固定种子："..cfg.seed.." · 今日场景："..Dungeon.Arenas[cfg.arena].name
                .."\n初始武器："..Dungeon.Weapons[cfg.starter].name.." · 规则："..Dungeon.Contracts[cfg.contract].name,13,C.paper),
            T.Label("个人今日最高分："..(best>0 and tostring(best) or "暂无记录"),13,C.jade,nil,"daily-personal-best"),
            T.Label(g.dailyBoardStatus or "正在准备今日榜单…",12,C.muted,nil,"daily-board-status"),
        },{id="daily-summary",width="100%",padding=12,gap=8,borderColor=C.gold}),
        section("01","今日排行榜（前 20 名）"),
    }
    local board=g.dailyBoard or {}
    if #board==0 then
        body[#body+1]=T.Panel({
            T.Label("尚无排行榜数据，完成一局今日试炼即可争抢榜首。",12,C.muted)
        },{width="100%",padding=12})
    else
        for _,row in ipairs(board) do
            body[#body+1]=T.Panel({
                T.Row({
                    T.Label("#"..row.rank.."  "..row.nickname..(row.isMe and "（我）" or ""),13,row.isMe and C.gold or C.paper),
                    T.Label(tostring(row.score).." 分",13,C.jade),
                },{width="100%",justifyContent="space-between"}),
            },{padding=8})
        end
    end
    return body,{
        T.Button("返回契约选择",function() g.dailyMode=false g.state="title" end,210,"daily-back"),
        T.Button("进入今日试炼",function()
            DailyTrial.Prepare(g,cfg.dateKey)
            g:Start()
        end,260,"daily-start","primary"),
    }
end

---@param hud table
function Screens.Revive(hud)
    local g=hud.game
    local ad=RewardAds.ReviveView(g)
    local source=g.pendingDefeatSource or "unknown"
    local body={
        T.Panel({
            T.Label("濒死瞬间 · 剩余 "..math.ceil(g.reviveCountdown or 0).." 秒",18,C.gold,nil,"revive-countdown"),
            T.Label("当前第 "..g.wave.." / 8 波 · 本局还可自愿复活 1 次",13,C.paper),
            T.Label("完整观看激励视频后，立即恢复 60% 生命并震退周围敌人，继续当前波次。",12,C.muted),
            T.Label(ad.hint,12,C.gold,nil,"revive-hint"),
        },{id="revive-panel",width="100%",padding=14,gap=9,borderColor=C.gold}),
    }
    if source~="unknown" then
        body[#body+1]=T.Label("致命来源："..source,11,C.muted)
    end
    local watch=T.Button(ad.text,function()
        local _,msg=g:RequestReviveAd()
        if msg and msg~="" then feedback(hud,msg) end
    end,260,"revive-watch","primary")
    watch:SetDisabled(ad.disabled)
    return body,{
        T.Button("直接结算",function() g:DeclineRevive() end,210,"revive-decline"),
        watch,
    }
end

---@param hud table
function Screens.Shop(hud)
    local g=hud.game
    local function reserveChange(cost)
        -- Keep the first shop focused on its starter upgrade. Later shops
        -- disclose only a changed tier, alongside the existing price/result.
        if g.wave<2 then return "" end
        local before,after=Survival.InterestQuote(g.gold,cost,SeasonPass.InterestCap(g))
        if after and after<before then return "储备利息 +"..before.."→+"..after end
        return ""
    end
    local cards={}
    local narrow=UI.GetWidth()<620
    local recipes={}
    local starterProgress,readyRecipe
    local activeRecipe=g.recipeUnlocks[1] and g:RecipeStatus(g.recipeUnlocks[1].kind)
    local function evolveRecipe(kind,route)
        local _,message=g:EvolveWeapon(kind,route)
        feedback(hud,message)
    end
    for kind=1,3 do
        local choice=kind
        local recipe=g:RecipeStatus(kind)
        local route=recipe.route
        local missing={}
        if not recipe.weaponReady then missing[#missing+1]="II 阶"..Dungeon.Weapons[kind].name end
        if not recipe.itemReady then missing[#missing+1]=recipe.item end
        if g.forgeVouchers<=0 then missing[#missing+1]="夺宝券 ×1" end
        local committed=#g.recipeUnlocks>=g.recipeLimit and not recipe.unlocked
        local ready=recipe.canEvolve
        if ready and (not readyRecipe or kind==g.starter) then readyRecipe=recipe end
        if kind==g.starter then
            starterProgress=recipe.name.." · 还缺 "..table.concat(missing,"、")
        end
        local state=recipe.unlocked and "◆ 本局已激活" or committed and "本局核心已确定，下局可尝试此路线"
            or (#missing>0 and ("还缺："..table.concat(missing," / ")) or "◆ 配方齐备，可以进化")
        local evolve=T.Button(recipe.unlocked and "已激活" or committed and "本局已选其他核心" or "选为本局核心 · 1 券",function()
            evolveRecipe(choice,route)
        end,"100%","recipe-evolve-"..kind,ready and "primary" or nil)
        evolve:SetDisabled(not ready)
        recipes[#recipes+1]=T.ActionCard({T.Label(recipe.name,16,T.Weapon[kind]),
            T.Label("II 阶"..Dungeon.Weapons[kind].name.." + "..recipe.item,11,C.muted),
            T.Label(recipe.desc,12,C.paper),T.Label(state,11,ready and C.gold or recipe.unlocked and C.jade or C.muted)},
            evolve,{id="recipe-card-"..kind,width=UI.GetWidth()>=840 and "31%" or "100%",height=240+T.ButtonHeight()-42,flexGrow=1,padding=10,gap=7,
            borderColor=recipe.unlocked and C.jade or ready and C.gold or C.line})
    end
    local coreLimit=WeaponEvolutions.CurrentLimit(g)
    local recipeTitle=coreLimit>=2 and ("选择本局进化核心 · 双核共鸣（"..#g.recipeUnlocks.." / "..coreLimit.."）")
        or "选择本局进化核心 · 每局一种"
    local recipePanel=T.Panel({section("01",recipeTitle),
        T.Label("II 阶武器 + 对应遗物 + 1 张夺宝券\n同类武器继承进化；基础武器仍可混搭。",12,C.muted),
        T.Row(recipes,{width="100%",flexWrap="wrap",alignItems="stretch",gap=8}),
        T.Label("持有夺宝券 ×"..g.forgeVouchers.." · 可用于配方进化或免费 I 阶武器，任选一种用途。",11,C.gold)},
        {id="weapon-recipes",width="100%",padding=12,gap=9,borderColor=C.gold})
    local quickRecipe
    if activeRecipe then
        quickRecipe=T.Panel({T.Label(activeRecipe.name.." · 本局已激活",14,C.jade),
            T.Label(activeRecipe.desc,12,C.paper)},{id="recipe-active",width="100%",borderColor=C.jade})
    elseif readyRecipe then
        local kind=readyRecipe.kind
        local route=readyRecipe.route
        quickRecipe=T.Panel({T.Label("配方齐备 · "..readyRecipe.name,14,C.gold),
            T.Button("进化 · 消耗 1 张夺宝券",function() evolveRecipe(kind,route) end,"100%","recipe-quick-evolve","primary")},
            {width="100%",padding=8,gap=4,borderColor=C.gold})
    end
    local progressPanel=not quickRecipe and T.Panel({T.Label(starterProgress,12,C.muted)},
        {id="recipe-progress",width="100%",padding=8})
    if #g.recipeUnlocks==0 then
        local routeKind
        if g:RecipeStatus(g.starter).tier>0 then
            routeKind=g.starter
        else
            for k=1,3 do if g:RecipeStatus(k).tier>0 then routeKind=k break end end
        end
        if routeKind then
            local routeOptions={
                {{"cleave","回斩 · 清群"},{"breaker","重斩 · 单体"}},
                {{"base","追魂 · 弹射"},{"sniper","狙猎 · 贯穿"}},
                {{"base","蔓延 · 传火"},{"zone","阵地 · 灼烧"}},
            }
            local prefix=({"sword-route-","bow-route-","staff-route-"})[routeKind]
            local currentRoute=routeKind==1 and g.swordRecipeRoute
                or routeKind==2 and (g.bowRecipeRoute or "base")
                or (g.staffRecipeRoute or "base")
            local choices={}
            for _,option in ipairs(routeOptions[routeKind]) do
                local route=option[1]
                local selected=currentRoute==route
                local button=T.Button(option[2],function()
                    local _,message=g:SelectWeaponRoute(routeKind,route)
                    feedback(hud,message)
                end,"48%",prefix..route,selected and "primary" or nil)
                button:SetDisabled(selected)
                choices[#choices+1]=button
            end
            local host=quickRecipe or progressPanel
            host:AddChild(T.Row(choices,{width="100%",justifyContent="space-between"}))
            host:SetStyle({minHeight=T.ButtonHeight()*(quickRecipe and 2 or 1)+65,flexShrink=0})
        end
    end
    local replacingStarter=false
    for i,offer in ipairs(g.shop) do
        local index=i
        local weapon=offer.type=="weapon" and Dungeon.Weapons[offer.kind] or false
        local accent=weapon and T.Rarity[offer.tier] or C.blue
        local detail=weapon and weapon.detail or offer.item.desc
        if offer.recipeHint then detail="◆ 配方补给 · "..detail end
        local title=weapon and T.WeaponName(offer.kind,offer.tier) or offer.item.name
        local statsLine="局内道具 · 购买后即刻生效"
        local outcome=""
        local requiredHp=not weapon and Survival.RequiredMaxHp(offer.item) or 0
        local blocked=requiredHp>g.player.maxHp
        local capacityBlocked=false
        if weapon then
            local plan=Survival.PlanWeapon(g,offer.kind,offer.tier)
            capacityBlocked=not plan.allowed
            local stats=Survival.Stats(g,plan.weapon,Dungeon.Weapons,plan.loadout)
            local reach=offer.kind==2 and ("穿透 "..stats.pierce.." 名") or string.format("射程 %.0f",stats.range)
            statsLine=string.format("%s伤害 %.0f / 间隔 %.2fs / %s",
                plan.mergeIndex and "合成后 " or plan.allowed and "新增武器 " or "",
                stats.damage,stats.cooldown,reach)
            if plan.mergeIndex then
                outcome="合成至 "..T.Tiers[plan.weapon.tier].." 阶 · 两把总基础输出 +10% · 共鸣保留"
            elseif capacityBlocked then
                outcome=plan.matchingIndex and "槽位已满；切换合成优先可购入" or "槽位已满；先合成或回收武器"
            else outcome="购买后占用 1 槽（"..#g.loadout.."→"..plan.slotsAfter.." / 6）" end
        elseif requiredHp>0 then
            outcome=blocked and ("需要至少 "..requiredHp.." 生命上限")
                or ("购买后生命上限 "..(g.player.maxHp+offer.item.mods.hp))
        end
        if not offer.sold and not blocked and not capacityBlocked then
            local reserve=reserveChange(offer.cost)
            if reserve~="" then outcome=outcome..(outcome~="" and "\n" or "")..reserve end
        end
        local buyText=offer.sold and "已购入" or blocked and "生命上限不足"
            or capacityBlocked and "武器槽已满"
            or g.gold<offer.cost and ("还差 "..(offer.cost-g.gold).." 材料") or ("购买 "..offer.cost.."  ["..i.."]")
        local buy=T.Button(buyText,function()
            hud:BuyShop(index)
        end,"70%","buy-"..i,g.gold>=offer.cost and not offer.sold and not blocked and not capacityBlocked and "primary" or nil)
        buy:SetDisabled(offer.sold or blocked or capacityBlocked)
        local lock=T.Button(offer.locked and "◆ 锁定" or "锁定",function() g:LockOffer(index) end,"28%","lock-"..i)
        lock:SetDisabled(offer.sold)
        local starter=offer.starterDiscount and g.wave==1
        if starter and not offer.sold and not offer.locked then replacingStarter=true end
        local category=weapon and ("武器 / "..T.Tiers[offer.tier]) or "遗物 / 道具"
        local content={T.Row({T.Label(starter and (i==2 and "首波补给 · 近战" or "首波补给") or category,10,accent),
            T.Label(offer.sold and "已售出" or offer.locked and "保留至下波" or (offer.cost.." 材料"),11,offer.locked and C.gold or C.muted)},
            {justifyContent="space-between"}),T.Label(title,18,offer.sold and C.muted or C.paper)}
        if not starter then
            content[#content+1]=T.Label(detail,12,C.muted)
            content[#content+1]=T.Rule(accent)
            content[#content+1]=T.Label(statsLine,12,accent,nil,"shop-stats-"..i)
        end
        if not offer.sold then content[#content+1]=T.Label(outcome,11,C.muted) end
        cards[#cards+1]=T.ActionCard(content,T.Row({buy,lock},{justifyContent="space-between"}),
        {id="shop-card-"..i,width=(starter or narrow) and "100%" or "48%",minHeight=starter and 170 or narrow and 242 or 270,
            flexGrow=1,padding=12,gap=8,borderColor=offer.locked and C.gold or C.line,
            opacity=offer.sold and 0.55 or 1})
    end
    local rerollText=replacingStarter and "刷新会替换首波补给，锁定可保留" or "锁定的商品会跨刷新、跨波次保留"
    local unlocked=false
    for _,offer in ipairs(g.shop) do if not offer.locked then unlocked=true break end end
    local rerollReserve=unlocked and reserveChange(g:RerollCost()) or ""
    if rerollReserve~="" then rerollText=rerollText.."\n刷新后"..rerollReserve end
    local rerollHint=T.Label(rerollText,
        11,replacingStarter and C.gold or C.muted)
    local stockTitle=g.wave==1 and g.shop[2] and g.shop[2].starterDiscount and "本波补给 · 合成或补近战" or "本波补给"
    if g.wave==1 and progressPanel then
        table.insert(cards,math.min(2,#cards+1),progressPanel)
    end
    ---@type Widget[]
    local stock={section("02",stockTitle),T.Row(cards,{flexWrap="wrap",alignItems="stretch"}),
        T.Row({rerollHint,T.Button("刷新 "..g:RerollCost().."  [R]",function()
            if not g:RerollShop() then feedback(hud,"材料不足，或所有商品已锁定") end
        end,190,"reroll")},{id="shop-reroll-row",flexWrap="wrap",alignItems="flex-start"})}
    local ad=RewardAds.View(g)
    if ad.visible then
        local button=T.Button(ad.text,function()
            if g.rewardAd.credits>0 then
                local _,message=g:FreeRerollShop() feedback(hud,message)
            else
                local ok,message=g:RequestRewardAd() feedback(hud,ok and "" or message)
            end
        end,"100%","reward-ad")
        button:SetDisabled(ad.disabled)
        stock[#stock+1]=button
        stock[#stock+1]=T.Label(ad.hint,11,C.muted,nil,"reward-ad-hint")
    end
    ---@type Widget[]
    local inventory={section("03","随身武装  "..#g.loadout.." / 6"),
        T.Button(g.autoFuse and "购入：合成优先" or "购入：扩充槽位",function()
            if g:ShopLocked() then return end
            g.autoFuse=not g.autoFuse g.shopRevision=g.shopRevision+1
        end,"100%","fusion-mode")}
    if g.forgeVouchers>0 then
        ---@type Widget[]
        local forge={T.Label("夺宝锻造券 ×"..g.forgeVouchers,14,C.gold),
            T.Label("每券任选一把 I 阶武器；同阶按当前模式合成\n与配方进化共用券，也可留到本局后续波次",11,C.muted)}
        for kind,weapon in ipairs(Dungeon.Weapons) do
            local choice=kind
            local plan=Survival.PlanWeapon(g,kind,1)
            local claim=T.Button(plan.allowed and ("免费选取 · "..weapon.name..(kind==g.starter and "（初始）" or ""))
                or (weapon.name.." · 槽位已满"),function()
                local _,message=g:ClaimForge(choice)
                feedback(hud,message)
            end,"100%","forge-claim-"..kind,kind==g.starter and "primary" or nil)
            claim:SetDisabled(not plan.allowed)
            forge[#forge+1]=claim
        end
        for _,child in ipairs(forge) do child:SetStyle({flexShrink=0}) end
        inventory[#inventory+1]=T.Panel(forge,{padding=10,gap=8,borderColor=C.gold,flexShrink=0})
    end
    for i,w in ipairs(g.loadout) do
        local index=i
        local sell=T.Button("回收",function()
            if not g:SellWeapon(index) then feedback(hud,"至少保留一把武器") end
        end,"48%","sell-"..i)
        sell:SetDisabled(#g.loadout<=1)
        local canMerge=false
        for j,other in ipairs(g.loadout) do if j~=i and other.kind==w.kind and other.tier==w.tier and w.tier<4 then canMerge=true break end end
        local merge=T.Button("合成",function()
            feedback(hud,Builds.Merge(g,index) and "合成成功：两把总基础输出 +10%，保留共鸣，空出 1 槽" or "需要同类同阶武器，最高 IV 阶")
        end,"48%","merge-"..i)
        merge:SetDisabled(not canMerge)
        inventory[#inventory+1]=T.Panel({T.Label(T.WeaponName(w.kind,w.tier),14,T.Weapon[w.kind]),
            T.Row({sell,merge},{justifyContent="space-between"})},{padding=9,gap=7})
    end
    local p=g.player
    local perkNames=unlockedPerks(g)
    if #perkNames>0 then
        inventory[#inventory+1]=T.Label("已觉醒赐福："..table.concat(perkNames," / "),11,C.jade)
    end
    inventory[#inventory+1]=T.Label(string.format("灵魂 LV.%d (%d/%d)  /  攻击 %d  /  护甲 %d\n伤害 %+.0f%%  /  攻速 %+.0f%%\n收获 %d  /  暴击 %.0f%%",g.level or 1,g.xp or 0,g.xpNeed or 18,p.atk,p.def,(p.damage-1)*100,(p.haste-1)*100,p.harvest,p.crit*100),12,C.muted)
    inventory[#inventory+1]=T.Button(hud.shopRulesExpanded and "收起共鸣与利息说明" or "查看共鸣与利息说明",function()
        hud.shopRulesExpanded=not hud.shopRulesExpanded
        hud.lastState=""
    end,"100%","shop-rules-toggle")
    if hud.shopRulesExpanded then
        inventory[#inventory+1]=T.Label("同类武器多目标优先分散；合成后总基础输出 +10%，保留共鸣并释放 1 槽。",11,C.muted)
        inventory[#inventory+1]=T.Label("锻造券：拾取宝箱或封印裂隙获得，宝箱波末消失。\n每存10材料，波末利息+1，最多+8。",11,C.muted)
        inventory[#inventory+1]=T.Label("共鸣：I=1 / II=2 / III=4 / IV=8（每类上限6点）\n剑 2/4/6点攻速+20/35/50%；弓 3点穿透+1；杖每2点灼烧+4/秒",11,C.muted)
    end
    -- This column is scrolled at its natural height. Shrinking nested text and
    -- fixed actions during a rebuild can destabilize native Yoga before render.
    for _,child in ipairs(inventory) do child:SetStyle({flexShrink=0}) end
    local wide=UI.GetWidth()>=840
    local body=T.Row({UI.Panel{width=wide and "65%" or "100%",gap=12,children=stock},
        T.Panel(inventory,{width=wide and "33%" or "100%",padding=12,gap=8})},
        {alignItems="stretch",width="100%"})
    body:SetStyle({flexDirection=wide and "row" or "column"})
    local stockFirst=T.TouchLayout() or g.wave==1
    ---@type Widget[]
    local sections=stockFirst and {body,recipePanel} or {recipePanel,body}
    if quickRecipe then table.insert(sections,1,quickRecipe)
    elseif g.wave>1 then table.insert(sections,1,progressPanel) end
    if (g.perkPoints or 0)>0 then
        if not g.perkChoices or #g.perkChoices==0 then Soul.RollChoices(g) end
        local perkCards={}
        local keys={"Z","X","C"}
        local touch=T.TouchLayout()
        for idx,perkId in ipairs(g.perkChoices) do
            local pIndex=idx
            local def=Soul.ById[perkId]
            if def then
                local nextLv=math.min(3,Soul.Rank(g,perkId)+1)
                local pickBtn=T.Button(touch and "觉醒此赐福" or ("觉醒赐福  ["..(keys[idx] or idx).."]"),function()
                    local _,msg=g:ChoosePerk(pIndex)
                    feedback(hud,msg)
                end,"100%","perk-pick-"..idx,"primary")
                perkCards[#perkCards+1]=T.ActionCard({
                    T.Badge(def.tag,def.color),
                    T.Label(def.name.."  Lv."..nextLv,16,def.color),
                    T.Label(def.desc(nextLv),12,C.paper),
                },pickBtn,{id="perk-card-"..idx,width=UI.GetWidth()>=840 and "31%" or "100%",
                    height=188+T.ButtonHeight()-42,flexGrow=1,padding=10,gap=7,borderColor=def.color})
            end
        end
        if #perkCards>0 then
            table.insert(sections,1,T.Panel({
                T.Label("◆ 灵魂赐福 · 免费三选一（印记 ×"..g.perkPoints.." · 灵魂 LV."..(g.level or 1).."）",15,C.gold),
                T.Label("战斗拾取灵魂结晶升级获得，不消耗商店材料；同赐福最高叠至 Lv.3。",11,C.muted),
                T.Row(perkCards,{width="100%",flexWrap="wrap",alignItems="stretch",gap=8}),
            },{id="perk-panel",width="100%",padding=12,gap=8,borderColor=C.gold}))
        end
    end
    local risk=Content.NextWaveRisk
    if g.wave+1>=risk.fromWave and g.wave+1<=risk.toWave and not g.riskUsed then
        local startingHp=Survival.StartingHealth(g)
        local supplies=T.Label(string.format("开战生命 %d / %d · 药水 %d 瓶",
            math.ceil(startingHp),math.ceil(g.player.maxHp),g.player.potions),12,
            startingHp/g.player.maxHp<0.3 and C.red or C.paper,nil,"wave-risk-supplies")
        local choose=T.Button(g.riskPlanned and "取消下波禁药" or "选择下波禁药",function()
            g:ToggleWaveRisk()
        end,"100%","wave-risk")
        choose:SetDisabled(not g.riskPlanned and not Trials.CanPlanRisk(g))
        sections[#sections+1]=T.Panel({T.Label("下波冒险 · 撑完整波 +"..risk.reward.." 材料",14,C.gold),
            supplies,
            T.Label((g.player.potions>0 and "本局限选一次；下波禁用药水，药水留到以后。"
                or "需保留至少一瓶药水才能选择；本局限选一次。")
                .."\n第"..(g.wave+1).."波需撑满"..Content.Durations[g.wave+1].."秒；提前撤离不领奖，开战前可取消。",11,C.muted),
            choose}, {gap=8,padding=10})
    elseif g.riskOutcome and g.riskOutcome.wave==g.wave then
        sections[#sections+1]=T.Label(Trials.RiskReceipt(g),12,C.gold,nil,"wave-risk-result")
    end
    return sections,{T.Label("材料 "..g.gold.." · 储备利息+"..Survival.Interest(g.gold,SeasonPass.InterestCap(g)),12,C.gold,nil,"shop-reserve"),
        T.Button(g.endlessMode and ("进入深渊第 "..(g.wave+1).." 波  [Enter]") or ("进入第 "..(g.wave+1).." 波  [Enter]"),function() hud.message="" g:BeginWave() end,270,"next-wave","primary")}
end

---@param hud table
function Screens.Pause(hud)
    local g=hud.game
    local recipes=unlockedRecipes(g)
    local touch=T.TouchLayout()
    local controls=T.Label(touch
        and "左半屏任意空白拖动移动。\n武器自动攻击，靠近拾取材料。\n底部 3 键：翻滚 / 引燃 / 药水。\n引燃狂热期间自动释放穿透剑气。"
        or "WASD / 方向键：移动    空格：翻滚\nJ：旋风    K：剑气    F：药水\nE：击杀蓄能后引燃，留给密集敌群\n1 / 2 / 3 / 4：商店购买    Enter：开始下一波",
        14,C.muted,nil,"pause-controls")
    local rules=touch
        and "翻滚躲过攻击，下一击可反击。\n反击限2秒内，伤害×1.8。\n击倒携宝怪后，靠近拾取宝箱。\n第2/4/6波守圈2.6秒封印裂隙。\n目标完成，回圈点「撤离本波」。\n站稳0.6秒撤离，也可留场收集。\n撤离前拾取宝箱，避免波末消失。"
        or "翻滚躲过实际攻击后，2 秒内的下一次武器攻击获得 1.8 倍伤害。\n单数波追宝；第 2 / 4 / 6 波进入光圈，累计站稳 2.6 秒封印裂隙。\n完成目标后，可在圈内点「撤离本波」或按 X，站稳 0.6 秒即可撤离。\n也可以留在战场继续收集材料；撤离时未拾取的宝箱会消失。"
    ---@type Widget[]
    local content={T.Label(touch and "战斗已暂停" or "时间停在这里，阴影也会等待。",20,C.paper)}
    if touch then content[#content+1]=controls end
    local arena=Dungeon.Arenas[g.arena]
    local contract=Dungeon.Contracts[g.contract]
    local function summary(name,description)
        if touch then return name.."\n"..description:gsub("，","\n"):gsub("；","\n") end
        return name.." · "..description
    end
    content[#content+1]=T.Label(summary(arena.name,arena.desc),13,C.gold)
    content[#content+1]=T.Label(summary(contract.name,contract.desc),13,C.gold)
    content[#content+1]=T.Label("主题 · "..Dungeon.Themes[g.theme].name,13,C.gold)
    if not touch then content[#content+1]=controls end
    content[#content+1]=T.Label(rules,13,C.jade,nil,"pause-rules")
    content[#content+1]=T.Label("本局武器进化\n"..(#recipes>0 and table.concat(recipes," / ") or "尚未激活；在商店查看配方进度"),
        13,#recipes>0 and C.jade or C.muted)
    content[#content+1]=T.Rule()
    content[#content+1]=T.Button((g.soundMuted and "开启音效" or "关闭音效")..(touch and "" or "  [M]"),function()
        g.soundMuted=not g.soundMuted hud.lastState=""
    end,260,"pause-audio")
    -- A scrollable instruction stack keeps its natural height. Shrinking its
    -- nested text and fixed controls against a short viewport can destabilize
    -- Yoga's flex calculation before the first render settles text heights.
    for _,child in ipairs(content) do child:SetStyle({flexShrink=0}) end
    return {T.Panel(content,{padding=touch and 12 or 22,gap=touch and 10 or 16,flexShrink=0})},
        {T.Button("结算并结束本局",function() g:Finish(false) end,210,"abandon"),
        T.Button(touch and "回到战场" or "回到战场  [Esc / P]",function() g.state="playing" end,260,"resume","primary")}
end

---@param hud table
function Screens.Result(hud)
    local g=hud.game
    local defeat,defeatTip=g:DefeatFeedback()
    local function addDefeatFeedback(children)
        if defeat then
            children[#children+1]=T.Label(defeat,13,C.red,nil,"defeat-source")
            if defeatTip then children[#children+1]=T.Label(defeatTip,12,C.muted,nil,"defeat-tip") end
        end
    end
    local stats={}
    local compactStats=UI.GetWidth()<620
    for index,pair in ipairs({{"波次",g.endlessMode and ("深渊 "..g.wave) or (g.wave.." / 8")},{"击杀",g.kills},{"材料",g.earnedGold},{"战斗时间",math.floor(g.runTime).."s"}}) do
        local value=T.Label(pair[2],27,C.gold,nil,"result-stat-value-"..index)
        value:SetStyle({whiteSpace="nowrap",flexShrink=0})
        stats[#stats+1]=T.Panel({T.Label(pair[1],11,C.muted),value},
            {id="result-stat-"..index,width=compactStats and "47%" or "23%",flexGrow=1,padding=13})
    end
    local weapons={}
    for _,w in ipairs(g.loadout) do weapons[#weapons+1]=T.Badge(T.WeaponName(w.kind,w.tier),T.Weapon[w.kind]) end
    local counts={}
    for _,name in ipairs(g.items) do counts[name]=(counts[name] or 0)+1 end
    local items={}
    for name,n in pairs(counts) do items[#items+1]=T.Badge(name..(n>1 and (" ×"..n) or ""),C.muted) end
    local recipes=unlockedRecipes(g)
    ---@type Widget[]
    local recipeBadges={}
    for _,name in ipairs(recipes) do recipeBadges[#recipeBadges+1]=T.Badge(name,C.jade) end
    if #recipeBadges==0 then recipeBadges[1]=T.Label("尚未激活配方进化",12,C.muted) end
    ---@type Widget[]
    local equipment={section("01","本局武装 · "..Builds.Roles[g.role].name),T.Row(weapons,{flexWrap="wrap"}),
        T.Label("狂热 "..g.burstCount.." 次 · 夺宝 "..g.bountyKills.." 次",13,C.muted),
        T.Label("完成目标 "..(g.trialWins or 0).." 次 · 精准闪避 "..(g.perfectDodges or 0).." 次 · 捷径节省 "..math.floor(g.trialTimeSaved or 0).." 秒",13,C.jade),
        T.Label("迎战护卫 "..(g.challengeWins or 0).." / "..(g.challengeAttempts or 0).." 次 · 额外材料 +"..(g.challengeGold or 0),12,C.gold)}
    local riskReceipt=Trials.RiskReceipt(g)
    if riskReceipt then
        equipment[#equipment+1]=T.Label(riskReceipt,12,g.riskOutcome.reward>0 and C.gold or C.muted,nil,"wave-risk-result")
    end
    local perkBadges={}
    for _,name in ipairs(unlockedPerks(g)) do perkBadges[#perkBadges+1]=T.Badge(name,C.gold) end
    if #perkBadges==0 then perkBadges[1]=T.Label("尚未觉醒灵魂赐福",12,C.muted) end
    for _,child in ipairs({T.Rule(),T.Label("本局灵魂赐福（LV."..(g.level or 1).."）",14,C.paper),T.Row(perkBadges,{flexWrap="wrap"}),
        T.Rule(),T.Label("本局进化核心",14,C.paper),T.Row(recipeBadges,{flexWrap="wrap"}),
        T.Rule(),T.Label("收集的遗物",14,C.paper),T.Row(items,{flexWrap="wrap"})}) do equipment[#equipment+1]=child end
    local body={T.Row(stats,{flexWrap="wrap",alignItems="stretch"}),T.Panel(equipment,{padding=18,gap=13})}
    if #g.journalNewGoals>0 then
        body[#body+1]=T.Panel({T.Label("熟练记录新增 "..#g.journalNewGoals.." 项",14,C.jade),
            T.Label(table.concat(g.journalNewGoals," / ").."\n可在开局页的「打法记录」查看。",12,C.muted)},
            {id="journal-result",width="100%",padding=12,gap=6})
    end
    if g.contract>1 then
        local contract=Dungeon.Contracts[g.contract]
        body[#body+1]=T.Panel({T.Label(contract.name..(g.state=="win" and " · 挑战通关" or " · 本局未通关"),14,C.gold),
            T.Label("累计通关 "..g.save.journal.contracts[contract.id].." 次；失败保留已有记录。",12,C.muted)},
            {id="contract-result",width="100%",padding=12,gap=6})
    end
    if g.theme>1 then
        local theme=Dungeon.Themes[g.theme]
        body[#body+1]=T.Panel({T.Label(theme.name..(g.state=="win" and " · 主题通关" or " · 本局未通关"),14,C.gold),
            T.Label("累计通关 "..g.save.journal.themes[theme.id].." 次 · "..(theme.formationName or "余烬编队").."入场 "..g.themeFormationCount.." 次",12,C.muted)},
            {id="theme-result",width="100%",padding=12,gap=6})
    end
    if g.dailyMode and g.dailyConfig then
        body[#body+1]=T.Panel({
            T.Label(g.dailyConfig.title..(g.dailyNewBest and " · 今日新纪录" or ""),14,C.gold),
            T.Label("本局试炼积分："..tostring(g.dailyScore or 0).." 分",13,C.jade,nil,"daily-result-score"),
        },{id="daily-result",width="100%",padding=12,gap=6,borderColor=C.gold})
    end
    if g.state=="win" and not g.dailyMode then
        local bestEndless=g.save.journal.bestEndlessWave or 0
        body[#body+1]=T.Panel({
            T.Label("暗影深渊已开启"..(bestEndless>8 and (" · 历史最高第 "..bestEndless.." 波") or ""),14,C.gold),
            T.Label("保留本局全部武器、进化核心与遗物，进入第 9+ 波高阶无尽冲层并冲击深渊榜。",12,C.paper),
            T.Button("踏入暗影深渊 · 挑战第 "..(g.wave+1).." 波",function()
                if g:ContinueEndless() then hud.lastState="" end
            end,"100%","enter-endless","primary"),
        },{id="endless-entry-panel",width="100%",padding=12,gap=8,borderColor=C.gold})
    elseif g.state=="dead" and not g.dailyMode and not g.endlessMode and (g.save.runs or 0)>=1 and g.wave>=2 then
        body[#body+1]=T.Button("挑战今日暗影试炼 · 全服固定种子同台排行",function()
            if g.state=="dead" then
                g.seasonMode=false
                g.state="daily"
                DailyTrial.RefreshLeaderboard(g)
            end
        end,"100%","result-open-daily")
    end
    if g.state=="win" or g.dailyMode or g.endlessMode or g.seasonMode or #g.recipeUnlocks>0 then
        local season=g.seasonConfig or SeasonPass.Current()
        local seasonPts=g.save.journal.seasonPoints and g.save.journal.seasonPoints[season.id] or 0
        local rankTitle=SeasonPass.RankInfo(seasonPts).title
        local modeLabel=g.endlessMode and ("暗影深渊 · 第 "..g.wave.." 波")
            or g.dailyMode and g.dailyConfig and g.dailyConfig.title
            or g.seasonMode and season.name
            or g.theme>1 and Dungeon.Themes[g.theme].name
            or "标准生存"
        local coreSummary=#recipes>0 and table.concat(recipes," / ") or Dungeon.Weapons[g.starter].name
        local scoreSuffix=g.dailyMode and (" · 试炼积分 "..tostring(g.dailyScore or 0))
            or ((g.seasonMode or g.endlessMode) and (" · 称号「"..rankTitle.."」") or "")
        local waveText=g.endlessMode and ("深渊第 "..g.wave.." 波") or ("第 "..g.wave.." / 8 波")
        body[#body+1]=T.Panel({
            T.Label("暗影战报卡 · "..modeLabel,14,C.gold,nil,"share-card-title"),
            T.Label(Builds.Roles[g.role].name.." · "..coreSummary.." · "..Dungeon.Arenas[g.arena].name,12,C.paper,nil,"share-card-build"),
            T.Label(string.format("%s · 击杀 %d · 用时 %ds%s",waveText,g.kills,math.floor(g.runTime),scoreSuffix),12,C.jade,nil,"share-card-stats"),
            T.Label("精准闪避 "..tostring(g.perfectDodges or 0).." · 狂热 "..tostring(g.burstCount or 0).." · 截屏即可晒单到 TapTap 社区",11,C.muted,nil,"share-card-hint"),
        },{id="share-card",width="100%",padding=12,gap=6,borderColor=C.gold})
    end
    if g.state=="dead" and g.wave==1 and g.save.bestWave<2 then
        local move=T.TouchLayout() and "左下拖动移动，怪物靠近时点翻滚。" or "方向键移动，怪物靠近时按空格翻滚。"
        local retryContent={T.Label("再试一次",14,C.gold)}
        addDefeatFeedback(retryContent)
        retryContent[#retryContent+1]=T.Label(move.."武器自动攻击；撑过首波即可购物升级。",13,C.paper)
        table.insert(body,1,T.Panel(retryContent,
            {id="first-wave-retry-tip",borderColor=C.gold}))
    else
        local best=g.save.bestWave
        local record=(g.newBestWave and "新纪录" or "最高纪录").." · 第 "..best.." 波"
        local nextGoal="下局目标 · 抵达第 "..(best+1).." 波"
        local core=g.recipeUnlocks[1]
        local kind=core and core.kind or g.starter
        ---@type string[]
        local tactics={"聚拢追兵，利用回斩打开周围空间。","拉开距离，让追兵排成一线触发追魂。","聚拢燃烧敌人，利用死亡传火清群。"}
        if g.swordRecipeRoute=="breaker" then tactics[1]="寻找正面空隙，蓄力重斩厚血敌人。" end
        local detail=core and tactics[kind] or ""
        local suggestedKind=0
        local suggestedRoute
        if best>=8 then
            nextGoal="下局目标 · 击败首领或撑到计时结束"
            if g.save.clears>0 and core then
                nextGoal="下局目标 · 用"..g:RecipeStatus(kind).name.."再次通关"
            end
        end
        if g.state=="win" then
            suggestedKind=kind%3+1
            if kind==1 and g.swordRecipeRoute~="breaker" then
                suggestedKind=1
                suggestedRoute="breaker"
            elseif suggestedKind==1 then suggestedRoute="cleave" end
            local recipe=g:RecipeStatus(suggestedKind,suggestedRoute)
            local tactic=tactics[suggestedKind]
            if suggestedRoute=="breaker" then tactic="寻找正面空隙，蓄力重斩厚血敌人。"
            elseif suggestedRoute=="cleave" then tactic="聚拢追兵，利用回斩打开周围空间。" end
            nextGoal="下局目标 · 试试"..recipe.name
            detail="II阶"..Dungeon.Weapons[suggestedKind].name.." + "..recipe.item.." + 1张夺宝券\n"..tactic
        elseif not core then
            local recipe=g:RecipeStatus(g.starter)
            nextGoal="下局目标 · 激活"..recipe.name
            detail="先合成II阶武器，追宝取券，再买"..recipe.item.."。"
        end
        ---@type Widget[]
        local goalContent={T.Label(record,14,C.gold)}
        addDefeatFeedback(goalContent)
        goalContent[#goalContent+1]=T.Label(nextGoal,13,C.paper,nil,"retry-goal-target")
        if detail~="" then goalContent[#goalContent+1]=T.Label(detail,12,C.muted,nil,"retry-goal-detail") end
        ---@type Widget
        local goalPanel
        if suggestedKind>0 then
            local nextKind=suggestedKind
            local route=suggestedRoute
            local buildName=route=="breaker" and "重斩路线" or route=="cleave" and "回斩路线" or Dungeon.Weapons[nextKind].name
            local action=T.Button("均衡者 · "..buildName.."开局",function()
                if g.state~="win" then return end
                Analytics.Track(g,"run_restart",{prev_result=g.state,prev_wave=g.wave,used_recommend=true})
                g.state="title"
                g.role=1
                if route then g.swordRecipeRoute=route end
                g:SetWeapon(nextKind)
                g:Start()
            end,"100%","restart-suggested")
            goalPanel=T.ActionCard(goalContent,action,{id="retry-goal",borderColor=C.gold,
                height=T.ButtonHeight()+142,padding=12,gap=6})
        else
            goalPanel=T.Panel(goalContent,{id="retry-goal",borderColor=C.gold})
        end
        table.insert(body,1,goalPanel)
    end
    if (#g.recipeUnlocks>0 or g.state=="win") and (g.save.journal.feedbackPrompted or 0)<2 then
        if hud.feedbackSubmittedThisResult then
            body[#body+1]=T.Panel({T.Label("感谢反馈！欢迎在 TapTap 评价区分享你的构筑体验。",12,C.jade,nil,"quick-feedback-done")},
                {id="quick-feedback-panel",width="100%",padding=10,borderColor=C.jade})
        else
            local options={
                {"smooth","手感顺滑","feedback-smooth"},
                {"ui_crowded","界面略挤","feedback-ui"},
                {"too_hard","节奏偏难","feedback-hard"},
            }
            local buttons={}
            for _,opt in ipairs(options) do
                local topic,label,id=opt[1],opt[2],opt[3]
                buttons[#buttons+1]=T.Button(label,function()
                    if g:SubmitQuickFeedback(topic) then
                        hud.feedbackSubmittedThisResult=true
                        hud.lastState=""
                    end
                end,"31%",id)
            end
            body[#body+1]=T.Panel({
                T.Label("觉得这一局怎么样？（轻量反馈，欢迎去 TapTap 留评）",12,C.paper),
                T.Row(buttons,{width="100%",justifyContent="space-between",gap=6}),
            },{id="quick-feedback-panel",width="100%",padding=10,gap=8,borderColor=C.line})
        end
    end
    return body,
        {T.Button("返回契约选择",function() g.state="title" end,210,"back-title"),
        T.Button("再来一局  [R]",function()
            Analytics.Track(g,"run_restart",{prev_result=g.state,prev_wave=g.wave,used_recommend=false})
            g:Start()
        end,260,"restart","primary")}
end

return Screens

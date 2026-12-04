---@class SurvivorRulesAPI
---@field Init fun(g: table)
---@field Start fun(g: table)
---@field BeginWave fun(g: table): boolean
---@field Buy fun(g: table, index: number): boolean, string, number?
---@field FreeReroll fun(g: table): boolean, string
---@field Reroll fun(g: table): boolean
---@field RerollCost fun(g: table): number
---@field Lock fun(g: table, index: number)
---@field Sell fun(g: table, index: number): boolean
---@field Stats fun(g: table, w: table, defs: table, loadout?: table[]): table
---@field Count fun(g: table, kind: number, loadout?: table[]): number
---@field PlanWeapon fun(g: table, kind: number, tier: number): table
---@field Interest fun(materials: number): number
---@field InterestQuote fun(materials: number, cost: number): number, number?
---@field StartingHealth fun(g: table): number
---@field Pickup fun(g: table, item: table)
---@field Frame fun(g: table, dt: number)
---@field EndWave fun(g: table)
---@field AddWeapon fun(g: table, kind: number, tier: number): boolean, string
---@field Items table[]
---@field Durations number[]
---@field ClaimForge fun(g: table, kind?: number): boolean, string
---@field GenerateOffer fun(g: table, index: number): table
---@field RequiredMaxHp fun(item: table): number
---@field Spawn fun(g: table, dt: number)
---@field Arenas table[]
---@field Contracts table[]
---@field Themes table[]
---@field ContinueEndless fun(g: table): boolean
-- Short-run survivor rules. Combat stays in Dungeon; this module owns the
-- wave/shop economy and the six independent weapon slots.
local Survival={}
local RewardAds=require "RewardAds"
---@type AnalyticsAPI
local Analytics=require "Analytics"
---@type AchievementsAPI
local Achievements=require "Achievements"
---@type {Roles: table[], Apply: fun(g: table), Merge: fun(g: table, index: number): boolean}
local Builds=require "Builds"
---@type RunDirectorAPI
local Director=require "RunDirector"
---@type CombatTrialsAPI
local Trials=require "CombatTrials"
---@type RunContentAPI
local Content=require "RunContent"
---@type SeasonPassAPI
local SeasonPass=require "SeasonPass"
---@type SoulBlessingsAPI
local Soul=require "SoulBlessings"
Survival.Durations=Content.Durations
Survival.Contracts=Content.Contracts
Survival.Arenas=Content.Arenas
Survival.Themes=Content.Themes
local BASE_HARVEST=8
local MIN_MAX_HP=20
-- Rotate through an encounter deck rather than rolling the same fodder type
-- several times in a row. Later waves mix enemies with different jobs:
-- bodies block space, bats flank, hunters commit to lanes, mages deny ground.
local SPAWN_DECKS=Content.RoutineDecks
Survival.Items={
    {name="玻璃之心",desc="伤害 +25% / 生命上限 -15",cost=24,mods={damage=0.25,hp=-15}},
    {name="狂战护符",desc="攻速 +25% / 护甲 -2",cost=22,mods={haste=0.25,def=-2}},
    {name="厚重板甲",desc="护甲 +4 / 移速 -18",cost=20,mods={def=4,speed=-18}},
    {name="拾荒口袋",desc="每波收获 +8 / 拾取范围 +25",cost=18,mods={harvest=8,pickup=25}},
    {name="血色契约",desc="吸血 +6% / 生命上限 -10",cost=23,mods={leech=0.06,hp=-10}},
    {name="跑鞋",desc="移速 +25 / 伤害 -5%",cost=16,mods={speed=25,damage=-0.05}},
    {name="火种",desc="命中灼烧 +5/秒",cost=24,mods={burn=5}},
    {name="爆破药剂",desc="击杀爆炸 +1 / 护甲 -1",cost=30,mods={explode=1,def=-1}},
    {name="再生种子",desc="每秒回复 +0.8 / 攻速 -8%",cost=20,mods={regen=0.8,haste=-0.08}},
    {name="猎人镜片",desc="暴击 +12% / 生命上限 -6",cost=18,mods={crit=0.12,hp=-6}},
    {name="急救包",desc="立即回复40%生命 / 额外药水 +1",cost=14,mods={heal=0.4,potion=1}},
    {name="磨刀石",desc="所有武器基础攻击 +4",cost=20,mods={atk=4}},
    {name="暗影披风",desc="翻滚冷却 -20% / 生命上限 -8",cost=20,mods={dashHaste=0.20,hp=-8}},
    {name="复仇徽章",desc="精准闪避反击倍率 +0.5 / 护甲 -1",cost=22,mods={counterBonus=0.5,def=-1}},
    {name="余烬吊坠",desc="每波收获 +6 / 伤害 +10% / 移速 -10",cost=24,mods={harvest=6,damage=0.10,speed=-10}},
    {name="战意号角",desc="引燃狂热持续 +0.8秒 / 护甲 -1",cost=22,mods={overdriveBonus=0.8,def=-1}},
    {name="破甲尖刺",desc="暴击 +10% / 基础攻击 +3 / 生命上限 -10",cost=25,mods={crit=0.10,atk=3,hp=-10}},
    {name="坚韧护心镜",desc="生命上限 +25 / 护甲 +2 / 攻速 -6%",cost=22,mods={hp=25,def=2,haste=-0.06}},
}

---@param g table
function Survival.Init(g)
    g.starter=1
    g.arena=1
    g.theme=1 g.themeFormationCount=0 g.themeFormationEnemies=0
    g.contract=1 g.contractHunterReplacements=0 g.contractEliteSpawns=0
    g.role=1 g.autoFuse=true
    g.waveMax=8
    g.endlessMode=false
    g.settledKillsAt8=0
    g.waveTime=0
    g.waveDuration=0
    g.waveActive=false
    g.overdriveTime=0 g.frenzyCharge=0
    g.spawnTimer=0
    g.spawnIndex=0 g.spawnAngle=0
    g.loadout={}
    g.shop={}
    g.items={}
    g.rolls=0
    g.shopRevision=0
    RewardAds.Init(g)
    g.earnedGold=0
    g.waveKills=0
    g.waveIncome=0
    g.lastWave={kills=0,materials=0,interest=0,harvest=0}
    g.returnState="shop"
    g.bossKilled=false
    g.defeatSource=false
    g.player.damage=1
    g.player.harvest=0
    g.player.pickup=95
    g.player.regen=0
    g.player.atk=16
    g.player.maxHp=100 g.player.hp=100
    g.player.speed=235
    g.player.crit=0.05
    g.player.potions=2
    g.player.dashHaste=0
    g.player.counterBonus=0
    g.player.overdriveBonus=0
    Soul.Init(g)
    Analytics.Init(g)
end

---@param g table
function Survival.Start(g)
    local saved,starter,muted,role=g.save,g.starter,g.soundMuted,g.role
    local saveDirty=g.saveDirty
    local swordRoute=g.swordRecipeRoute
    local bowRoute=g.bowRecipeRoute
    local staffRoute=g.staffRecipeRoute
    local arena=g.arena
    local contract=g.contract
    local theme=g.theme
    local dailyMode,dailyConfig=g.dailyMode,g.dailyConfig
    local seasonMode,seasonConfig=g.seasonMode,g.seasonConfig
    local runId,analyticsLog=g.analyticsRunId,g.analyticsLog
    g:Init(saved)
    g.analyticsRunId=runId g.analyticsLog=analyticsLog
    Analytics.ResetRun(g)
    g.saveDirty=saveDirty
    g.starter=starter
    g.role=role Builds.Apply(g)
    g.soundMuted=muted
    if swordRoute=="breaker" then g.swordRecipeRoute=swordRoute end
    if bowRoute=="sniper" then g.bowRecipeRoute=bowRoute end
    if staffRoute=="zone" then g.staffRecipeRoute=staffRoute end
    if Survival.Arenas[arena] then g.arena=arena end
    if Survival.Contracts[contract] then g.contract=contract end
    if Content.Themes[theme] and (theme==1 or Content.Themes[theme].arena==g.arena) then g.theme=theme end
    if dailyMode and dailyConfig then
        g.dailyMode=true g.dailyConfig=dailyConfig
        g.seasonMode=false g.seasonConfig=nil
        math.randomseed(dailyConfig.seed)
    else
        g.dailyMode=false g.dailyConfig=nil
        g.seasonMode=seasonMode==true
        g.seasonConfig=g.seasonMode and (seasonConfig or SeasonPass.Current()) or nil
    end
    local bonusGold=Soul.ApplySanctuary(g)
    local rule=Content.Contracts[g.contract]
    if rule.initialPotions then g.player.potions=rule.initialPotions end
    g.weapon=starter
    g.loadout={{kind=starter,tier=1,cd=0,angle=-math.pi/2}}
    local startGold=(SeasonPass.ActiveKey(g)=="golden_pact" and 10 or 0)+bonusGold
    g.gold=startGold g.earnedGold=startGold g.player.hp=g.player.maxHp
    if SeasonPass.ActiveKey(g)=="ember_storm" then g.player.burn=(g.player.burn or 0)+4 end
    -- Copy geometry per run: tests and future encounters cannot mutate the preset.
    for _,b in ipairs(Survival.Arenas[g.arena].pillars) do
        g.pillars[#g.pillars+1]={x=b.x,y=b.y,w=b.w,h=b.h}
    end
    Analytics.Track(g,"run_start",{mode=g.dailyMode and "daily" or g.seasonMode and "season" or g.contract>1 and "contract" or g.theme>1 and "theme" or "standard",
        weapon=g.starter,role=g.role,arena=g.arena})
    g:BeginWave()
end

---@param g table
function Survival.StartingHealth(g)
    return math.min(g.player.maxHp,g.player.hp+g.player.maxHp*0.12)
end

---@param g table
function Survival.BeginWave(g)
    if RewardAds.Locked(g) then return false end
    if g.settled or g.waveActive then return false end
    if g.wave>0 and g.state~="shop" then return false end
    g.wave=g.wave+1
    g.floor=math.min(5,math.ceil(g.wave/2)) -- retained only as an enemy scaling tier
    g.waveDuration=Survival.Durations[g.wave] or 45
    g.waveTime=g.waveDuration
    g.waveActive=true
    g.state="playing"
    g.enemies={} g.shots={} g.hazards={} g.drops={} g.effects={} g.floats={}
    g.melee={} g.particles={} g.emberZones={} g.clones={} g.lightnings={} g.orbitHitCd={}
    g.barrels={} g.spikes={} g.springs={} g.springBuffTime=0
    local arenaDef=Survival.Arenas[g.arena] or Survival.Arenas[1]
    if g.wave>=2 and arenaDef.barrels then
        for _,b in ipairs(arenaDef.barrels) do
            g.barrels[#g.barrels+1]={x=b.x,y=b.y,r=b.r or 14,exploded=false,respawn=0}
        end
    end
    if g.wave>=3 and arenaDef.spikes then
        for _,s in ipairs(arenaDef.spikes) do
            g.spikes[#g.spikes+1]={x=s.x,y=s.y,r=s.r or 22,timer=s.phase or 0,state="down",enemyHitCd={}}
        end
    end
    if g.wave>=3 and arenaDef.springs then
        for _,sp in ipairs(arenaDef.springs) do
            g.springs[#g.springs+1]={x=sp.x,y=sp.y,r=sp.r or 24,cooldown=0}
        end
    end
    g.combo=0 g.comboTime=0 g.comboMilestone=0 g.comboBladeMilestone=0 g.streakSpeedTime=0 g.shake=0 g.trauma=0 g.hitPulse=0
    g.counterTime=0 g.counterRecovery=0 g.counterFlash=0
    g.player.dashTime=0 g.player.dashingThisFrame=false g.player.dashRewarded=false
    for _,w in ipairs(g.loadout) do w.swing=false end
    g.spawnTimer=0.4
    local waveDeck=SPAWN_DECKS[((g.wave-1)%#SPAWN_DECKS)+1]
    g.spawnIndex=math.random(#waveDeck)-1
    g.spawnAngle=math.random()*math.pi*2
    g.waveKills=0 g.waveIncome=0
    if SeasonPass.ActiveKey(g)=="ember_storm" then g:AddGold(4) end
    g.player.x=480 g.player.y=380 g.player.invuln=1
    g.player.hp=Survival.StartingHealth(g)
    for i,w in ipairs(g.loadout) do w.cd=(i-1)*0.08 end
    local core=g.recipeUnlocks[1]
    if core and core.wave==g.wave-1 and g:RecipeStatus(core.kind).tier>0 then
        g:Effect(g.player.x,g.player.y,150,"evolve")
        g:Float(g.player.x,g.player.y-28,core.name.." · 成型",{255,211,114})
        g.sfx[#g.sfx+1]={kind="evolve",x=g.player.x,haptic="medium"}
    end
    if g.endlessMode or g.wave>8 then
        g:Banner("暗影深渊 · 第 "..g.wave.." 波 · 无尽生存 "..g.waveDuration.." 秒")
    else
        g:Banner(Survival.Arenas[g.arena].name.." · 第 "..g.wave.." / 8 波 · 生存 "..g.waveDuration.." 秒")
    end
    Director.BeginWave(g)
    Trials.BeginWave(g)
    Trials.BeginRisk(g)
    ---@type {wave: number, kind: string, x: number, y: number, banner: string}?
    local encounter=Content.Contracts[g.contract].encounter
    if g.wave==4 then
        g:SpawnEnemy("zombie",480,155,true).born=-0.25
        g:Banner("精英来袭 · 留意远程敌人")
    elseif g.wave==8 then
        local boss=g:SpawnEnemy("boss",480,155,false) boss.born=-0.25
        g:Banner(boss.bossProfile and "回廊守卫 · 冲锋后可反击；生存60秒或击败首领"
            or "最终波 · 生存60秒或击败首领")
    elseif g.wave>8 then
        if g.wave%4==0 then
            local boss=g:SpawnEnemy("boss",480,155,true) boss.born=-0.25
            g:Banner("深渊首领降临 · 击败获取大量补给")
        elseif g.wave%2==1 then
            local elite=g:SpawnEnemy(g.wave%4==1 and "hunter" or "zombie",480,155,true) elite.born=-0.25
        end
    elseif encounter and g.wave==encounter.wave then
        local elite=g:SpawnEnemy(encounter.kind,encounter.x,encounter.y,true)
        elite.born=-0.25 elite.contractElite=true
        g.contractEliteSpawns=g.contractEliteSpawns+1
        g:Banner(encounter.banner)
    end
    return true
end

---@param g table
function Survival.Count(g,kind,loadout)
    local count=0
    for _,w in ipairs(loadout or g.loadout) do if w.kind==kind then count=count+2^(w.tier-1) end end
    return math.min(6,count)
end

---@param g table
function Survival.Stats(g,w,definitions,loadout)
    local base=definitions[w.kind]
    local melee=Survival.Count(g,1,loadout)
    local burst=g.overdriveTime>0
    -- A fused bow puts some growth into cadence. Pure damage upgrades waste
    -- most of their benefit against small enemies and lose parallel targeting.
    -- 1.43 / 0.65 = 2.2: the total theoretical fusion gain stays consistent.
    local cadence=w.kind==2 and 0.65^(w.tier-1) or 1
    local stats={range=base.range,targetRange=base.range,
        damage=g.player.atk*base.damage*2.2^(w.tier-1)*cadence*math.max(0.2,g.player.damage)*(burst and 1.2 or 1)*Builds.Roles[g.role].damage[w.kind],
        cooldown=base.cooldown*cadence/(math.max(0.25,g.player.haste+(w.kind==1 and melee>=2 and (melee>=6 and 0.5 or melee>=4 and 0.35 or 0.2) or 0))*(burst and 1.45 or 1)),
        pierce=w.kind==2 and (2+(Survival.Count(g,2,loadout)>=3 and 1 or 0)) or 1}
    if w.kind==1 and g.weaponEvolutions[1] and g.swordRecipeRoute=="breaker" then
        stats.damage=stats.damage*1.9
        stats.cooldown=stats.cooldown*1.35
        stats.heavy=true
    elseif w.kind==2 and g.weaponEvolutions[2] and g.bowRecipeRoute=="sniper" then
        stats.damage=stats.damage*1.55
        stats.pierce=stats.pierce+1
        stats.sniper=true
    end
    Soul.ModifyWeaponStats(g,w,stats)
    if (g.springBuffTime or 0)>0 then
        stats.cooldown=stats.cooldown/1.18
    end
    return stats
end

---@param g table
function Survival.Pickup(g,item,remote)
    if item.collected then return end
    item.collected=true
    if item.kind=="heal" then
        g.player.hp=math.min(g.player.maxHp,g.player.hp+14)
        g:Float(item.x,item.y,"+14",{119,225,145})
    else
        if item.treasure then
            g.forgeVouchers=g.forgeVouchers+1
            g:Banner("夺宝奖励 · 波间免费自选一把武器")
        end
        g:AddGold(item.value)
        g.waveIncome=g.waveIncome+item.value
        Soul.OnPickup(g,item,remote)
        if item.treasure then Trials.CompletedBounty(g,item) end
    end
    if not remote and g.sfx and #g.sfx<24 then g.sfx[#g.sfx+1]={kind="pickup",x=item.x} end
end

---@param g table
function Survival.ClaimForge(g,kind)
    if RewardAds.Locked(g) then return false,"广告请求中，请稍候" end
    if g.state~="shop" or g.forgeVouchers<=0 then return false,"没有可领取的夺宝武器" end
    kind=kind or g.starter
    if type(kind)~="number" or kind<1 or kind>3 or kind%1~=0 then return false,"请选择剑、弓或法杖" end
    local ok,reason=Survival.AddWeapon(g,kind,1)
    if not ok then return false,reason end
    g.forgeVouchers=g.forgeVouchers-1 g.forgeClaimed=g.forgeClaimed+1
    g.shopRevision=g.shopRevision+1
    return true,"夺宝武器已领取：可扩充，也可与同阶武器合成"
end

---@param g table
---@return table
function Survival.GenerateOffer(g,index)
    -- One visible recipe supply slot provides a route through bad luck. It is
    -- still bought with normal materials and never overwrites a locked offer.
    if index==1 then
        local status=g:RecipeStatus(g.starter)
        if not status.unlocked and #g.recipeUnlocks<g.recipeLimit then
            if not status.weaponReady then
                return {type="weapon",kind=g.starter,tier=1,cost=13+g.wave*3,
                    locked=false,sold=false,recipeHint=true}
            elseif not status.itemReady then
                for _,item in ipairs(Survival.Items) do
                    if item.name==status.item then
                        return {type="item",item=item,cost=item.cost+g.wave*2,
                            locked=false,sold=false,recipeHint=true}
                    end
                end
            end
        end
    end
    local tier=(g.wave>=5 and math.random()<0.18) and 2 or 1
    if index==1 or (index==4 and math.random()<0.6) then
        local kind=math.random(3)
        if index==1 and #g.loadout==1 then kind=g.loadout[1].kind%3+1 end
        return {type="weapon",kind=kind,tier=tier,cost=13+g.wave*3+(tier-1)*18,locked=false,sold=false}
    end
    local item=Survival.Items[math.random(#Survival.Items)]
    return {type="item",item=item,cost=item.cost+g.wave*2,locked=false,sold=false}
end

---@param g table
function Survival.OpenShop(g)
    g.state="shop"
    g.rolls=0
    if (g.perkPoints or 0)>0 and (not g.perkChoices or #g.perkChoices==0) then
        Soul.RollChoices(g)
    end
    for i=1,4 do
        if not g.shop[i] or not g.shop[i].locked or g.shop[i].sold then
            local offer=Survival.GenerateOffer(g,i)
            if g.wave==1 and i==1 and offer.recipeHint and offer.type=="weapon" then
                -- The first wave pays at least eight materials even with zero kills.
                -- Rerolls use GenerateOffer directly and charge the usual price.
                offer.cost=BASE_HARVEST
                offer.starterDiscount=true
            elseif g.wave==1 and g.starter==2 and i==2 then
                -- Bow starters can spend the same opening budget on melee cover.
                offer={type="weapon",kind=1,tier=1,cost=BASE_HARVEST,locked=false,sold=false,starterDiscount=true}
            end
            g.shop[i]=offer
        end
    end
    g.shopRevision=g.shopRevision+1
end

---@param materials number
---@param cap? number
function Survival.Interest(materials,cap)
    return math.min(cap or 8,math.floor(materials/10))
end

-- This compares reserve tiers only. EndWave still computes the actual payout
-- after collecting ordinary drops; future combat income is not forecast here.
function Survival.InterestQuote(materials,cost,cap)
    local current=Survival.Interest(materials,cap)
    if cost>materials then return current,nil end
    return current,Survival.Interest(materials-cost,cap)
end

---@param g table
function Survival.EndWave(g)
    if not g.waveActive or g.state~="playing" then return end
    Trials.SettleChallenge(g)
    g.waveActive=false
    g.overdriveTime=0 g.frenzyCharge=0
    g.counterTime=0 g.counterFlash=0
    -- A special treasure must be reached before the bell; ordinary materials
    -- still sweep automatically so routine collection does not become busywork.
    for _,item in ipairs(g.drops) do
        if item.kind=="material" and not item.treasure then Survival.Pickup(g,item,true) end
    end
    local interest=Survival.Interest(g.gold,SeasonPass.InterestCap(g))
    local harvest=BASE_HARVEST+g.player.harvest
    g:AddGold(interest+harvest)
    -- The one-wave reward is paid after ordinary interest and harvest. It
    -- cannot raise this wave's interest or pay again on a repeated end call.
    local riskReward=Trials.ResolveRisk(g)
    g.lastWave={kills=g.waveKills,materials=g.waveIncome,interest=interest,harvest=harvest,riskReward=riskReward}
    Analytics.Track(g,"wave_complete",{wave=g.wave,hp_pct=math.floor(g.player.hp/math.max(1,g.player.maxHp)*100),
        exited_early=(g.trial and g.trial.exit and g.trial.exit.used)==true,gold=g.gold})
    g.enemies={} g.shots={} g.hazards={} g.drops={} g.melee={} g.particles={} g.emberZones={}
    g.barrels={} g.spikes={} g.springs={} g.springBuffTime=0
    g.echoes={}
    for _,w in ipairs(g.loadout) do w.swing=false end
    if g.wave>=g.waveMax then g:Finish(true) return end
    Survival.OpenShop(g)
    g.returnState="shop"
end

---@param g table
---@return boolean
function Survival.ContinueEndless(g)
    if g.state~="win" or g.dailyMode or RewardAds.Locked(g) then return false end
    g.endlessMode=true
    g.settled=false
    g.waveActive=false
    g.bossKilled=false
    g.defeatSource=false
    g.waveMax=999
    g.settledKillsAt8=g.kills or 0
    g.seasonSettledAt8=SeasonPass.CalcRunPoints(g,true)
    Survival.OpenShop(g)
    g.returnState="shop"
    Analytics.Track(g,"run_restart",{prev_result="endless_enter",prev_wave=g.wave,used_recommend=false})
    return true
end

-- Spawn a readable group near the action, with a full 0.75 second warning.
-- Never fall back to a fixed point that could now be occupied by the player.
-- The fan leaves the opposite half of the arena open for a deliberate escape.
---@param g table
---@param angle number
local function spawnSpot(g,angle)
    for attempt=1,48 do
        local radius=155+math.random()*100
        local offset=attempt==1 and 0 or math.ceil((attempt-1)/2)*0.31*(attempt%2==0 and 1 or -1)
        local x=g.player.x+math.cos(angle+offset)*radius
        local y=g.player.y+math.sin(angle+offset)*radius
        if not g:HitsWall(x,y,24) then
            local clear=true
            for _,e in ipairs(g.enemies) do
                if not e.dead and (e.x-x)^2+(e.y-y)^2<(e.r+22)^2 then clear=false break end
            end
            if clear then return x,y end
        end
    end
    return nil,nil
end

---@param g table
function Survival.Spawn(g,dt)
    g.spawnTimer=g.spawnTimer-dt
    if g.spawnTimer>0 then return end
    local rush=g.waveTime<10
    g.spawnTimer=math.max(0.38,0.82-g.wave*0.038)*(rush and 0.8 or 1)
    local living=0
    local counts={hunter=0,mage=0}
    for _,e in ipairs(g.enemies) do
        if not e.dead then
            living=living+1
            if counts[e.kind] then counts[e.kind]=counts[e.kind]+1 end
        end
    end
    if living>=Content.Budget.enemies then return end
    local count=math.min(5,2+math.floor(g.wave/3)+(rush and 1 or 0))
    local deck=SPAWN_DECKS[((g.wave-1)%#SPAWN_DECKS)+1]
    local specialCap=Content.SpecialCap(g.wave)
    for i=1,math.min(count,Content.Budget.enemies-living) do
        g.spawnIndex=g.spawnIndex+1
        local kind=deck[(g.spawnIndex-1)%#deck+1]
        if counts[kind] and counts[kind]>=specialCap then kind="skeleton" end
        local x,y=spawnSpot(g,g.spawnAngle+(i-(count+1)/2)*0.42)
        if x and y then
            local e=g:SpawnEnemy(kind,x,y,false)
            e.born=-0.25
            if counts[kind] then counts[kind]=counts[kind]+1 end
        end
    end
    g.spawnAngle=g.spawnAngle+2.3999632297
end

---@param g table
function Survival.Frame(g,dt)
    local p=g.player
    p.hp=math.min(p.maxHp,p.hp+p.regen*dt)
    g.waveTime=math.max(0,g.waveTime-dt)
    Survival.Spawn(g,dt)
    Director.Frame(g,dt)
    if g.state~="playing" then return end
    for i=#g.drops,1,-1 do
        local item=g.drops[i]
        local dx,dy=p.x-item.x,p.y-item.y
        local d=math.sqrt(dx*dx+dy*dy)
        if d<p.pickup+Soul.ExtraPickupRange(g)+(g.overdriveTime>0 and 380 or 0) and d>1 then
            local step=math.min(d,520*dt)
            item.x=item.x+dx/d*step item.y=item.y+dy/d*step
        end
        if d<22 then Survival.Pickup(g,item) table.remove(g.drops,i) end
    end
    Trials.Frame(g,dt)
    if g.waveTime<=0 or (g.wave==8 and g.bossKilled) then Survival.EndWave(g) end
end

---@param g table
function Survival.PlanWeapon(g,kind,tier)
    local matchingIndex
    for i,w in ipairs(g.loadout) do
        if w.kind==kind and w.tier==tier and tier<4 then matchingIndex=i break end
    end
    local mergeIndex=g.autoFuse and matchingIndex or nil
    local allowed=mergeIndex~=nil or #g.loadout<6
    local projected={}
    for i,w in ipairs(g.loadout) do
        local copy={}
        for key,value in pairs(w) do copy[key]=value end
        if i==mergeIndex then copy.tier=copy.tier+1 end
        projected[i]=copy
    end
    local result=mergeIndex and projected[mergeIndex] or {kind=kind,tier=tier,cd=0,angle=-math.pi/2}
    if allowed and not mergeIndex then projected[#projected+1]=result end
    return {allowed=allowed,matchingIndex=matchingIndex,mergeIndex=mergeIndex,
        weapon=result,loadout=projected,slotsAfter=#projected}
end

function Survival.AddWeapon(g,kind,tier)
    local plan=Survival.PlanWeapon(g,kind,tier)
    if not plan.allowed then return false,"武器槽已满" end
    if plan.mergeIndex then
        g.loadout[plan.mergeIndex].tier=plan.weapon.tier
        return true,"合成"
    end
    g.loadout[#g.loadout+1]=plan.weapon
    return true,"购入"
end

---@param item table
function Survival.RequiredMaxHp(item)
    local modifier=item.mods and item.mods.hp or 0
    return modifier<0 and MIN_MAX_HP-modifier or 0
end

---@param g table
function Survival.Buy(g,index)
    if RewardAds.Locked(g) then return false,"广告请求中，请稍候" end
    if g.state~="shop" then return false,"商店未开放" end
    local offer=g.shop[index]
    if not offer or offer.sold then return false,"已售出" end
    if offer.type=="item" and g.player.maxHp<Survival.RequiredMaxHp(offer.item) then
        return false,"生命上限不足"
    end
    if g.gold<offer.cost then return false,"材料不足" end
    local fusedTier
    if offer.type=="weapon" then
        local ok,reason=Survival.AddWeapon(g,offer.kind,offer.tier)
        if not ok then return false,reason end
        if reason=="合成" then fusedTier=offer.tier+1 end
    else
        local p=g.player
        for stat,value in pairs(offer.item.mods) do
            if stat=="hp" then p.maxHp=math.max(MIN_MAX_HP,p.maxHp+value) p.hp=math.min(p.hp,p.maxHp)
            elseif stat=="heal" then p.hp=math.min(p.maxHp,p.hp+p.maxHp*value)
            elseif stat=="potion" then p.potions=p.potions+value
            else p[stat]=p[stat]+value end
        end
        p.speed=math.max(100,p.speed) p.haste=math.max(0.25,p.haste)
        p.crit=math.min(0.85,p.crit)
        p.dashHaste=math.min(0.55,p.dashHaste or 0)
        g.items[#g.items+1]=offer.item.name
    end
    g.gold=g.gold-offer.cost offer.sold=true offer.locked=false
    g.shopRevision=g.shopRevision+1
    if fusedTier then Achievements.Unlock(g,"first_fuse") end
    if g.sfx and #g.sfx<24 then
        g.sfx[#g.sfx+1]={kind=fusedTier and "fuse" or "buy",x=g.player.x,haptic=fusedTier and "light" or nil}
    end
    Analytics.Track(g,"shop_first_buy",{wave=g.wave,item_type=offer.type,fused=fusedTier~=nil},"shop_first_buy")
    return true,"购买成功",fusedTier
end

---@param g table
function Survival.RerollCost(g) return 2+g.wave+g.rolls*2 end
---@param g table
---@return table[]
local function refreshedOffers(g)
    local offers={}
    for i,offer in ipairs(g.shop) do
        if offer.locked then offers[i]=offer
        else
            local generated=Survival.GenerateOffer(g,i)
            assert(type(generated)=="table" and (generated.type=="weapon" or generated.type=="item"),"invalid shop offer")
            offers[i]=generated
        end
    end
    return offers
end
function Survival.Reroll(g)
    if g.state~="shop" or RewardAds.Locked(g) then return false end
    local cost=Survival.RerollCost(g)
    if not RewardAds.CanRefresh(g) or g.gold<cost then return false end
    local ok,offers=pcall(refreshedOffers,g)
    if not ok or type(offers)~="table" then return false end
    g.shop=offers g.gold=g.gold-cost g.rolls=g.rolls+1
    g.shopRevision=g.shopRevision+1
    return true
end
function Survival.FreeReroll(g)
    local state=g.rewardAd
    if g.state~="shop" or g.settled or RewardAds.Locked(g) or not state or state.credits<=0 then
        return false,"没有可用的免费刷新"
    end
    if not RewardAds.CanRefresh(g) then return false,"先解锁至少一件商品" end
    local ok,offers=pcall(refreshedOffers,g)
    if not ok or type(offers)~="table" then return false,"刷新暂不可用，机会已保留" end
    -- Generate everything before changing the shop or spending the credit.
    g.shop=offers state.credits=state.credits-1
    state.message="已使用免费刷新"
    g.shopRevision=g.shopRevision+1
    Analytics.Track(g,"ad_action",{placement="shop_reroll",stage="use",msg="ok"})
    return true,"已使用免费刷新"
end
---@param g table
function Survival.Lock(g,index)
    if RewardAds.Locked(g) then return end
    local offer=g.shop[index]
    if g.state~="shop" or not offer or offer.sold then return end
    offer.locked=not offer.locked g.shopRevision=g.shopRevision+1
end
---@param g table
function Survival.Sell(g,index)
    if RewardAds.Locked(g) then return false end
    if g.state~="shop" or #g.loadout<=1 or not g.loadout[index] then return false end
    local w=table.remove(g.loadout,index)
    g.gold=g.gold+math.floor((13+g.wave*3+(w.tier-1)*18)*0.5)
    g.shopRevision=g.shopRevision+1
    return true
end

return Survival

-- Soul Awakening (intra-wave leveling + 9 keystone 3-pick blessings)
-- and Sanctuary Meta-Progression (spending accumulated save.gold).
-- Pure Lua simulation: never calls math.random() so deterministic seeds hold.
---@class SoulBlessingsAPI
---@field Catalog table[]
---@field ById table<string, table>
---@field SanctuaryDefs table[]
---@field Init fun(g: table)
---@field XpNeed fun(level: number): number
---@field GainXp fun(g: table, rawXp: number, x?: number, y?: number): number
---@field RollChoices fun(g: table): table[]
---@field ChoosePerk fun(g: table, index: number): boolean, string
---@field Rank fun(g: table, id: string): number
---@field SanctuaryLevel fun(save: table, key: string): number
---@field SanctuaryCost fun(key: string, level: number): number
---@field SanctuaryTotalSpent fun(save: table): number
---@field UpgradeSanctuary fun(g: table, key: string): boolean, string
---@field ResetSanctuary fun(g: table): boolean, string
---@field ApplySanctuary fun(g: table): number
---@field ModifyWeaponStats fun(g: table, w: table, stats: table)
---@field MoveSpeedMult fun(g: table): number
---@field ExtraPickupRange fun(g: table): number
---@field ExtraLeech fun(g: table): number
---@field ExtraBurn fun(g: table): number
---@field DamageMultiplier fun(g: table, e: table): number
---@field OnHit fun(g: table, e: table, crit: boolean)
---@field AfterDamage fun(g: table, e: table)
---@field OnKill fun(g: table, e: table)
---@field OnDash fun(g: table, x: number, y: number)
---@field OnPickup fun(g: table, item: table)
---@field OnShoot fun(g: table, kind: string, angle: number, damage: number, pierce?: number)
---@field BladePositions fun(g: table): table[]
---@field Frame fun(g: table, dt: number)
local Soul={}

local RewardAds=require "RewardAds"
---@type AnalyticsAPI
local Analytics=require "Analytics"

Soul.Catalog={
    {
        id="chain_lightning",
        name="雷霆链击",
        tag="连锁雷击",
        color={122,208,255,255},
        desc=function(lv)
            local pct=45+lv*40
            return string.format("暴击或每4次命中劈出闪电链，弹射3名敌人造成 %d%% 攻击雷伤",pct)
        end,
    },
    {
        id="orbit_blades",
        name="护体星刃",
        tag="环绕飞刃",
        color={118,236,196,255},
        desc=function(lv)
            return string.format("周身环绕 %d 柄旋转魂刃，自动切割贴身敌人并斩碎触碰的敌方飞弹",1+lv)
        end,
    },
    {
        id="shadow_clone",
        name="残影诱饵",
        tag="翻滚分身",
        color={186,154,242,255},
        desc=function(lv)
            local pct=120+lv*70
            return string.format("翻滚后留下3秒暗影分身，牵引减速周围敌群，消散爆破 %d%% 伤害",pct)
        end,
    },
    {
        id="reaper_scythe",
        name="死神处决",
        tag="残血斩杀",
        color={244,102,108,255},
        desc=function(lv)
            local pct=12+lv*6
            return string.format("直接斩杀生命低于 %d%% 的非首领敌人并回3血；对残血首领附带处决伤",pct)
        end,
    },
    {
        id="combo_surge",
        name="疾风连戮",
        tag="连杀加速",
        color={245,204,110,255},
        desc=function(lv)
            local cap=12+lv*12
            return string.format("连杀延长至2.6秒，最高 +%d%% 攻速与移速；每15连杀释放穿透剑气",cap)
        end,
    },
    {
        id="frost_nova",
        name="极寒磁暴",
        tag="冰环控场",
        color={132,216,246,255},
        desc=function(lv)
            local need=math.max(5,9-lv)
            return string.format("拾取范围 +45%%；每拾取 %d 枚掉落爆发极寒冰环，冰缓敌群2秒",need)
        end,
    },
    {
        id="ember_eruption",
        name="余烬爆燃",
        tag="灼烧殉爆",
        color={248,142,74,255},
        desc=function(lv)
            return string.format("附加 +%d 灼烧，对燃烧敌人增伤 +%d%%，击杀燃烧目标引爆火环",1+lv*2,10+lv*15)
        end,
    },
    {
        id="blood_fury",
        name="血怒战狂",
        tag="绝境嗜血",
        color={228,95,92,255},
        desc=function(lv)
            return string.format("吸血 +%d%%；根据已损生命最高额外提升 +%d%% 武器伤害",1+lv*2,15+lv*20)
        end,
    },
    {
        id="volley_mastery",
        name="神兵百裂",
        tag="散射扩刃",
        color={223,190,126,255},
        desc=function(lv)
            local step=lv>=3 and 2 or 3
            return string.format("远程每 %d 次射击额外齐射2枚散射弹；近战剑风范围与伤害 +%d%%",step,8+lv*10)
        end,
    },
}

Soul.ById={}
for _,def in ipairs(Soul.Catalog) do Soul.ById[def.id]=def end

Soul.SanctuaryDefs={
    {key="hp",name="血脉圣印",baseCost=30,stepCost=25,max=5,summary=function(lv) return "生命 +"..(lv*12) end,detail="每级初始生命上限 +12"},
    {key="atk",name="锋芒圣印",baseCost=35,stepCost=30,max=5,summary=function(lv) return "攻击 +"..(lv*2) end,detail="每级武器基础攻击 +2"},
    {key="speed",name="疾影圣印",baseCost=25,stepCost=25,max=5,summary=function(lv) return "移速 +"..(lv*8) end,detail="每级移速 +8、翻滚冷却 -4%"},
    {key="greed",name="秘宝圣印",baseCost=30,stepCost=25,max=5,summary=function(lv) return "开局 +"..(lv*4).."材" end,detail="每级开局材料 +4、拾取 +15"},
}
local SANCTUARY_MAP={}
for _,d in ipairs(Soul.SanctuaryDefs) do SANCTUARY_MAP[d.key]=d end

local function ready(e) return not e.dead and (e.born or 0.5)>=0.5 end

---@param g table
---@param id string
function Soul.Rank(g,id)
    return (g.perks and g.perks[id]) or 0
end

---@param level number
function Soul.XpNeed(level)
    local lv=math.max(1,math.floor(level or 1))
    return math.floor(18+(lv-1)*14+math.max(0,lv-2)*5)
end

---@param g table
function Soul.Init(g)
    g.level=1
    g.xp=0
    g.xpNeed=Soul.XpNeed(1)
    g.perkPoints=0
    g.perks={}
    g.perkOrder={}
    g.perkChoices={}
    g.perkRollCount=0
    g.lightningCounter=0
    g.pickupNovaCount=0
    g.volleyCounter=0
    g.comboBladeMilestone=0
    g.comboMilestone=0
    g.clones={}
    g.lightnings={}
    g.orbitHitCd={}
    g.perkStats={lightnings=0,orbitHits=0,cloneBlasts=0,executes=0,frostNovas=0,volleys=0,emberBlasts=0}
end

---@param g table
function Soul.RollChoices(g)
    local pool={}
    for _,def in ipairs(Soul.Catalog) do
        if Soul.Rank(g,def.id)<3 then pool[#pool+1]=def.id end
    end
    g.perkChoices={}
    if #pool==0 then return g.perkChoices end
    g.perkRollCount=(g.perkRollCount or 0)+1
    local seed=(g.level or 1)*131+(g.wave or 1)*37+(g.kills or 0)*17+(g.starter or 1)*11+g.perkRollCount*53
    local count=math.min(3,#pool)
    for pick=1,count do
        local idx=((seed+pick*29)%#pool)+1
        g.perkChoices[#g.perkChoices+1]=table.remove(pool,idx)
        seed=math.floor(seed*7+19)%100003
    end
    return g.perkChoices
end

---@param g table
---@param rawXp number
function Soul.GainXp(g,rawXp,silent)
    if type(rawXp)~="number" or rawXp<=0 then return 0 end
    local mult=(g.wave or 0)>=5 and g.waveActive and (g.waveTime or 99)<=10 and (g.waveTime or 0)>0 and 1.5 or 1
    local gained=math.max(1,math.ceil(rawXp*mult))
    g.xp=(g.xp or 0)+gained
    local leveled=0
    while g.xp>=g.xpNeed and (g.level or 1)<30 do
        g.xp=g.xp-g.xpNeed
        g.level=(g.level or 1)+1
        g.xpNeed=Soul.XpNeed(g.level)
        g.perkPoints=(g.perkPoints or 0)+1
        leveled=leveled+1
        if not g.perkChoices or #g.perkChoices==0 then Soul.RollChoices(g) end
        if not silent and g.state=="playing" and g.waveActive and g.player then
            local p=g.player
            g:Float(p.x,p.y-48,"LV."..g.level.." 灵魂觉醒！",{255,222,118})
            g:Effect(p.x,p.y,132,"evolve")
            if g.sfx and #g.sfx<24 then g.sfx[#g.sfx+1]={kind="levelup",x=p.x,haptic="light"} end
            for _,e in ipairs(g.enemies or {}) do
                if ready(e) and (e.x-p.x)^2+(e.y-p.y)^2<=(132+e.r)^2
                    and g:WallFraction(p.x,p.y,e.x,e.y,2)>=1 then
                    g:DamageEnemy(e,p.atk*1.5,false,{x=p.x,y=p.y,knockback=48})
                end
            end
        end
    end
    return leveled
end

---@param g table
---@param index number
function Soul.ChoosePerk(g,index)
    if RewardAds.Locked(g) then return false,"广告请求中，请稍候" end
    if g.state~="shop" or g.settled then return false,"请在波间补给选择赐福" end
    if (g.perkPoints or 0)<=0 then return false,"暂无可用赐福印记" end
    if not g.perkChoices or #g.perkChoices==0 then Soul.RollChoices(g) end
    local id=g.perkChoices[index]
    local def=id and Soul.ById[id]
    if not def then return false,"无效的赐福选项" end
    local nextRank=math.min(3,Soul.Rank(g,id)+1)
    g.perks[id]=nextRank
    if nextRank==1 then g.perkOrder[#g.perkOrder+1]=id end
    if g.player then
        g.player.hp=math.min(g.player.maxHp,g.player.hp+math.max(8,math.ceil(g.player.maxHp*0.12)))
    end
    g.perkPoints=g.perkPoints-1
    if g.perkPoints>0 then Soul.RollChoices(g) else g.perkChoices={} end
    g.shopRevision=(g.shopRevision or 0)+1
    g.recipeRevision=(g.recipeRevision or 0)+1
    if g.sfx and #g.sfx<24 then g.sfx[#g.sfx+1]={kind="evolve",x=g.player.x,haptic="light"} end
    Analytics.Track(g,"perk_chosen",{perk=id,rank=nextRank,wave=g.wave,level=g.level})
    return true,"已觉醒："..def.name.." Lv."..nextRank
end

---@param save table
---@param key string
function Soul.SanctuaryLevel(save,key)
    if type(save)~="table" or not SANCTUARY_MAP[key] then return 0 end
    local upgrades=save.journal and save.journal.upgrades
    if type(upgrades)=="table" then
        return math.max(0,math.min(5,math.floor(upgrades[key] or 0)))
    end
    return 0
end

---@param key string
---@param level number
function Soul.SanctuaryCost(key,level)
    local def=SANCTUARY_MAP[key]
    if not def then return 999999 end
    return def.baseCost+math.max(0,level)*def.stepCost
end

---@param save table
function Soul.SanctuaryTotalSpent(save)
    local total=0
    for _,def in ipairs(Soul.SanctuaryDefs) do
        local lv=Soul.SanctuaryLevel(save,def.key)
        for step=0,lv-1 do total=total+Soul.SanctuaryCost(def.key,step) end
    end
    return total
end

---@param g table
---@param key string
function Soul.UpgradeSanctuary(g,key)
    if g.state~="title" then return false,"请在开局页强化圣坛" end
    local def=SANCTUARY_MAP[key]
    if not def then return false,"未知圣印" end
    local lv=Soul.SanctuaryLevel(g.save,key)
    if lv>=def.max then return false,def.name.."已达满阶" end
    local cost=Soul.SanctuaryCost(key,lv)
    if (g.save.gold or 0)<cost then return false,"余烬魂石不足（需 "..cost.."）" end
    g.save.gold=g.save.gold-cost
    g.save.journal.upgrades=g.save.journal.upgrades or {hp=0,atk=0,speed=0,greed=0}
    g.save.journal.upgrades[key]=lv+1
    g.saveDirty=true
    g.journalRevision=(g.journalRevision or 0)+1
    if g.sfx and #g.sfx<24 then g.sfx[#g.sfx+1]={kind="fuse",x=g.player and g.player.x or 480} end
    return true,def.name.."升至 Lv."..(lv+1)
end

---@param g table
function Soul.ResetSanctuary(g)
    if g.state~="title" then return false,"请在开局页重置圣坛" end
    local refund=Soul.SanctuaryTotalSpent(g.save)
    if refund<=0 then return false,"当前尚未投入余烬魂石" end
    g.save.gold=(g.save.gold or 0)+refund
    if g.save.journal and g.save.journal.upgrades then
        g.save.journal.upgrades.hp=0
        g.save.journal.upgrades.atk=0
        g.save.journal.upgrades.speed=0
        g.save.journal.upgrades.greed=0
    end
    g.saveDirty=true
    g.journalRevision=(g.journalRevision or 0)+1
    return true,"已重置圣印并全额返还 "..refund.." 余烬"
end

---@param g table
function Soul.ApplySanctuary(g)
    if g.dailyMode or not g.save then return 0 end
    local hpLv=Soul.SanctuaryLevel(g.save,"hp")
    local atkLv=Soul.SanctuaryLevel(g.save,"atk")
    local spdLv=Soul.SanctuaryLevel(g.save,"speed")
    local grdLv=Soul.SanctuaryLevel(g.save,"greed")
    local p=g.player
    if hpLv>0 then p.maxHp=p.maxHp+hpLv*12 p.hp=p.maxHp end
    if atkLv>0 then p.atk=p.atk+atkLv*2 end
    if spdLv>0 then
        p.speed=p.speed+spdLv*8
        p.dashHaste=math.min(0.55,(p.dashHaste or 0)+spdLv*0.04)
    end
    if grdLv>0 then p.pickup=p.pickup+grdLv*15 end
    return grdLv*4
end

---@param g table
---@param w table
---@param stats table
function Soul.ModifyWeaponStats(g,w,stats)
    local blood=Soul.Rank(g,"blood_fury")
    if blood>0 and g.player and g.player.maxHp>0 then
        local missing=math.max(0,math.min(1,1-g.player.hp/g.player.maxHp))
        stats.damage=stats.damage*(1+missing*(0.15+blood*0.20))
    end
    local surge=Soul.Rank(g,"combo_surge")
    if surge>0 and (g.combo or 0)>0 then
        local stack=math.min(1,(g.combo or 0)/20)
        stats.cooldown=stats.cooldown/(1+stack*(0.12+surge*0.12))
    end
    local volley=Soul.Rank(g,"volley_mastery")
    if volley>0 and w.kind==1 then
        local boost=0.08+volley*0.10
        stats.range=math.floor(stats.range*(1+boost))
        stats.targetRange=stats.range
        stats.damage=stats.damage*(1+boost)
    end
end

---@param g table
function Soul.MoveSpeedMult(g)
    local mult=1
    local surge=Soul.Rank(g,"combo_surge")
    if surge>0 and (g.combo or 0)>0 then
        mult=mult+math.min(1,(g.combo or 0)/20)*(0.10+surge*0.08)
    end
    if (g.streakSpeedTime or 0)>0 then mult=mult+0.14 end
    return mult
end

function Soul.ExtraPickupRange(g)
    return Soul.Rank(g,"frost_nova")>0 and 44 or 0
end

function Soul.ExtraLeech(g)
    local blood=Soul.Rank(g,"blood_fury")
    return blood>0 and (0.01+blood*0.02) or 0
end

function Soul.ExtraBurn(g)
    local ember=Soul.Rank(g,"ember_eruption")
    return ember>0 and (1+ember*2) or 0
end

function Soul.DamageMultiplier(g,e)
    local mult=1
    local ember=Soul.Rank(g,"ember_eruption")
    if ember>0 and e and (e.burnTime or 0)>0 then
        mult=mult*(1+0.10+ember*0.15)
    end
    if e and e.kind=="boss" and (e.bossRecovery or 0)>0 then
        mult=mult*1.35
    end
    return mult
end

---@param g table
---@param e table
---@param crit boolean
function Soul.OnHit(g,e,crit)
    local lv=Soul.Rank(g,"chain_lightning")
    if lv<=0 or g.state~="playing" or not ready(e) then return end
    g.lightningCounter=(g.lightningCounter or 0)+1
    if not crit and g.lightningCounter<4 then return end
    g.lightningCounter=0
    local visited={[e]=true}
    local fromX,fromY=e.x,e.y
    local dmg=g.player.atk*(0.45+lv*0.40)
    local jumps=0
    for _=1,3 do
        local best,bestD=nil,195^2
        for _,other in ipairs(g.enemies) do
            if ready(other) and not visited[other] then
                local d=(other.x-fromX)^2+(other.y-fromY)^2
                if d<=bestD and g:WallFraction(fromX,fromY,other.x,other.y,2)>=1 then
                    best=other bestD=d
                end
            end
        end
        if not best then break end
        visited[best]=true
        jumps=jumps+1
        g.lightnings[#g.lightnings+1]={x1=fromX,y1=fromY-12,x2=best.x,y2=best.y-12,life=0.20,maxLife=0.20}
        fromX,fromY=best.x,best.y
        g:DamageEnemy(best,dmg,false,{x=e.x,y=e.y,knockback=18})
    end
    if jumps>0 then
        g.perkStats.lightnings=g.perkStats.lightnings+jumps
        if g.sfx and #g.sfx<24 then g.sfx[#g.sfx+1]={kind="lightning",x=e.x} end
    end
end

---@param g table
---@param e table
function Soul.AfterDamage(g,e)
    local lv=Soul.Rank(g,"reaper_scythe")
    if lv<=0 or e.dead or e.hp<=0 or (e.maxHp or 0)<=0 then return end
    if e.kind=="boss" then
        if e.hp/e.maxHp<=0.35 and not e._reaperChipCd then
            e._reaperChipCd=0.45
            local chip=math.max(2,math.floor(g.player.atk*0.18*lv))
            e.hp=e.hp-chip
            g:Float(e.x,e.y-e.r-20,"处决 -"..chip,{255,108,116})
            if e.hp<=0 then g:Kill(e) end
        end
        return
    end
    local threshold=0.12+lv*0.06
    if e.hp/e.maxHp<=threshold then
        e.hp=0
        g.perkStats.executes=g.perkStats.executes+1
        g.player.hp=math.min(g.player.maxHp,g.player.hp+3)
        g:Float(e.x,e.y-e.r-18,"斩杀！",{255,96,108})
        g:Effect(e.x,e.y,30,"cleave")
        if g.sfx and #g.sfx<24 then g.sfx[#g.sfx+1]={kind="execute",x=e.x,haptic="light"} end
        g:Kill(e)
    end
end

---@param g table
---@param e table
function Soul.OnKill(g,e)
    local surge=Soul.Rank(g,"combo_surge")
    if surge>0 then
        g.comboTime=math.max(g.comboTime or 0,2.6)
        local step=math.floor((g.combo or 0)/15)
        if step>(g.comboBladeMilestone or 0) and g.state=="playing" then
            g.comboBladeMilestone=step
            local target=g:Nearest(460)
            local aim=target and math.atan(target.y-g.player.y,target.x-g.player.x) or g.player.aim
            g:Shoot("blade",aim,g.player.atk*(1.4+surge*0.4))
        end
    elseif (g.combo or 0)==0 then
        g.comboBladeMilestone=0
    end
    local ember=Soul.Rank(g,"ember_eruption")
    if ember>0 and (e.burnTime or 0)>0 and g.state=="playing" then
        g.perkStats.emberBlasts=g.perkStats.emberBlasts+1
        g:Effect(e.x,e.y,78,"fire")
        local dmg=g.player.atk*(0.6+ember*0.3)
        for _,other in ipairs(g.enemies) do
            if other~=e and ready(other) and (other.x-e.x)^2+(other.y-e.y)^2<=(78+other.r)^2
                and g:WallFraction(e.x,e.y,other.x,other.y,2)>=1 then
                g:DamageEnemy(other,dmg,false,{x=e.x,y=e.y,knockback=32})
            end
        end
    end
end

---@param g table
---@param x number
---@param y number
function Soul.OnDash(g,x,y)
    local lv=Soul.Rank(g,"shadow_clone")
    if lv<=0 or g.state~="playing" then return end
    g.clones=g.clones or {}
    g.clones[#g.clones+1]={x=x,y=y,life=3.0,maxLife=3.0,r=105,lv=lv}
    while #g.clones>2 do table.remove(g.clones,1) end
end

---@param g table
---@param item table
function Soul.OnPickup(g,item,remote)
    if item and item.xp and item.xp>0 then
        Soul.GainXp(g,item.xp,remote)
    end
    if remote then return end
    local lv=Soul.Rank(g,"frost_nova")
    if lv<=0 or g.state~="playing" or not g.waveActive then return end
    g.pickupNovaCount=(g.pickupNovaCount or 0)+1
    local need=math.max(5,9-lv)
    if g.pickupNovaCount<need then return end
    g.pickupNovaCount=0
    g.perkStats.frostNovas=g.perkStats.frostNovas+1
    local p=g.player
    g:Effect(p.x,p.y,145,"ricochet")
    local dmg=p.atk*(0.85+lv*0.35)
    for _,e in ipairs(g.enemies) do
        if ready(e) and (e.x-p.x)^2+(e.y-p.y)^2<=(145+e.r)^2
            and g:WallFraction(p.x,p.y,e.x,e.y,2)>=1 then
            e.chillTime=math.max(e.chillTime or 0,2.0)
            g:DamageEnemy(e,dmg,false,{x=p.x,y=p.y,knockback=26})
        end
    end
end

---@param g table
---@param kind string
---@param angle number
---@param damage number
---@param pierce? number
function Soul.OnShoot(g,kind,angle,damage,pierce)
    if kind~="arrow" and kind~="fireball" then return end
    local lv=Soul.Rank(g,"volley_mastery")
    if lv<=0 or g.state~="playing" then return end
    g.volleyCounter=(g.volleyCounter or 0)+1
    local step=lv>=3 and 2 or 3
    if g.volleyCounter<step then return end
    g.volleyCounter=0
    g.perkStats.volleys=g.perkStats.volleys+1
    local sideDmg=damage*(0.45+lv*0.10)
    for _,delta in ipairs({-0.21,0.21}) do
        g:ShootRaw(kind,angle+delta,sideDmg,pierce)
    end
end

---@param g table
function Soul.BladePositions(g)
    local lv=Soul.Rank(g,"orbit_blades")
    if lv<=0 or not g.player then return {} end
    local count=1+lv
    local out={}
    local base=(g.time or 0)*3.4
    for i=1,count do
        local a=base+(i-1)*(math.pi*2/count)
        out[i]={x=g.player.x+math.cos(a)*58,y=g.player.y-8+math.sin(a)*46,angle=a+math.pi/2}
    end
    return out
end

---@param g table
---@param dt number
function Soul.Frame(g,dt)
    for i=#(g.lightnings or {}),1,-1 do
        local bolt=g.lightnings[i]
        bolt.life=bolt.life-dt
        if bolt.life<=0 then table.remove(g.lightnings,i) end
    end
    if g.state~="playing" then return end
    g.streakSpeedTime=math.max(0,(g.streakSpeedTime or 0)-dt)
    if (g.combo or 0)==0 then g.comboBladeMilestone=0 g.comboMilestone=0 end
    for enemy,cd in pairs(g.orbitHitCd or {}) do
        if enemy.dead or cd<=dt then g.orbitHitCd[enemy]=nil else g.orbitHitCd[enemy]=cd-dt end
    end
    for _,e in ipairs(g.enemies or {}) do
        if e._reaperChipCd then
            e._reaperChipCd=e._reaperChipCd-dt
            if e._reaperChipCd<=0 then e._reaperChipCd=nil end
        end
        if e.chillTime and e.chillTime>0 then
            e.chillTime=math.max(0,e.chillTime-dt)
        end
    end
    local orbitLv=Soul.Rank(g,"orbit_blades")
    if orbitLv>0 then
        local blades=Soul.BladePositions(g)
        local dmg=g.player.atk*(0.65+orbitLv*0.25)
        for _,b in ipairs(blades) do
            for _,e in ipairs(g.enemies) do
                if ready(e) and not g.orbitHitCd[e] and (e.x-b.x)^2+(e.y-b.y)^2<=(e.r+14)^2 then
                    g.orbitHitCd[e]=0.42
                    g.perkStats.orbitHits=g.perkStats.orbitHits+1
                    g:DamageEnemy(e,dmg,false,{x=g.player.x,y=g.player.y,knockback=24})
                end
            end
            for i=#g.shots,1,-1 do
                local s=g.shots[i]
                if s.enemy and (s.x-b.x)^2+(s.y-b.y)^2<=18^2 then
                    s.life=0
                    g:Effect(s.x,s.y,16,"ricochet")
                end
            end
        end
    end
    for i=#(g.clones or {}),1,-1 do
        local c=g.clones[i]
        c.life=c.life-dt
        for _,e in ipairs(g.enemies) do
            if ready(e) and not e.laneLocked then
                local dx,dy=c.x-e.x,c.y-e.y
                local d2=dx*dx+dy*dy
                if d2>16 and d2<=c.r*c.r then
                    local d=math.sqrt(d2)
                    g:Move(e,dx/d*42*dt,dy/d*42*dt)
                end
            end
        end
        if c.life<=0 then
            g.perkStats.cloneBlasts=g.perkStats.cloneBlasts+1
            g:Effect(c.x,c.y,110,"cleave")
            local blastDmg=g.player.atk*(1.2+c.lv*0.7)
            for _,e in ipairs(g.enemies) do
                if ready(e) and (e.x-c.x)^2+(e.y-c.y)^2<=(110+e.r)^2
                    and g:WallFraction(c.x,c.y,e.x,e.y,2)>=1 then
                    g:DamageEnemy(e,blastDmg,false,{x=c.x,y=c.y,knockback=52})
                end
            end
            table.remove(g.clones,i)
        end
    end
end

return Soul

-- Optional map objectives. Combat and wave-end economy remain in Survival.
---@class CombatTrialsAPI
---@field Init fun(g: table)
---@field BeginWave fun(g: table)
---@field CompletedBounty fun(g: table, item: table): boolean
---@field CanExit fun(g: table): boolean
---@field RequestExit fun(g: table): boolean
---@field CanChallenge fun(g: table): boolean
---@field RequestChallenge fun(g: table): boolean
---@field ChallengeReward fun(g: table): number
---@field ChallengeProfile fun(g: table): table
---@field SettleChallenge fun(g: table): number
---@field Frame fun(g: table, dt: number)
---@field Status fun(g: table, compact?: boolean): string
---@field CanPlanRisk fun(g: table): boolean
---@field ToggleRisk fun(g: table): boolean
---@field BeginRisk fun(g: table)
---@field BlocksPotion fun(g: table): boolean
---@field ResolveRisk fun(g: table): number
---@field RiskReceipt fun(g: table): string?
local Trials={}
local RewardAds=require "RewardAds"
---@type RunContentAPI
local Content=require "RunContent"
---@type AchievementsAPI
local Achievements=require "Achievements"
---@type SoulBlessingsAPI
local Soul=require "SoulBlessings"
function Trials.Init(g)
    g.trial={} g.trialWins=0 g.trialTimeSaved=0 g.trialExits=0 g.lastTrial=nil
    g.challengeAttempts=0 g.challengeWins=0 g.challengeGold=0
    g.riskPlanned=false g.riskUsed=false g.riskActiveWave=false g.riskGold=0 g.riskOutcome=false
end
function Trials.CanPlanRisk(g)
    local rule=Content.NextWaveRisk
    return g.state=="shop" and not g.settled and not g.waveActive and not g.riskUsed
        and g.wave+1>=rule.fromWave and g.wave+1<=rule.toWave and g.player.potions>0
end
function Trials.ToggleRisk(g)
    if RewardAds.Locked(g) then return false end
    if g.state~="shop" or g.settled or g.waveActive or g.riskUsed then return false end
    if not g.riskPlanned and not Trials.CanPlanRisk(g) then return false end
    g.riskPlanned=not g.riskPlanned
    g.shopRevision=g.shopRevision+1
    return true
end
function Trials.BeginRisk(g)
    if g.riskActiveWave==g.wave then return end
    g.riskActiveWave=false
    local rule=Content.NextWaveRisk
    if g.riskPlanned and not g.riskUsed and g.state=="playing" and g.waveActive
        and g.wave>=rule.fromWave and g.wave<=rule.toWave and g.player.potions>0 then
        g.riskUsed=true g.riskActiveWave=g.wave
        g:Banner("本波禁用药水 · 撑完整波 +"..rule.reward.."材料，提前撤离不领奖")
    end
    g.riskPlanned=false
end
function Trials.BlocksPotion(g)
    return g.riskActiveWave==g.wave and g.state=="playing" and g.waveActive and not g.settled
end
function Trials.ResolveRisk(g)
    local active=g.riskActiveWave==g.wave
    g.riskPlanned=false g.riskActiveWave=false
    if not active then return 0 end
    local exited=g.trial and g.trial.exit and g.trial.exit.used
    local survived=g.state=="playing" and not g.waveActive and g.waveTime<=0 and not exited and not g.settled
    local reward=survived and Content.NextWaveRisk.reward or 0
    g.riskOutcome={wave=g.wave,state=survived and "won" or exited and "left" or "ended",reward=reward}
    if reward>0 then g:AddGold(reward) g.riskGold=g.riskGold+reward end
    return reward
end
function Trials.RiskReceipt(g)
    local outcome=g.riskOutcome
    if not outcome then return nil end
    local prefix="第"..outcome.wave.."波禁药"
    if outcome.reward>0 then return prefix.."完成 · 额外 +"..outcome.reward.." 材料已结算" end
    return prefix..(outcome.state=="left" and "已撤离 · 未领奖" or "未完成 · 未领奖")
end
function Trials.BeginWave(g)
    g.trial={kind=g.wave%2==0 and "rift" or "bounty",
        state=g.wave>=8 and "inactive" or "waiting",r=62,progress=0,required=2.6,remaining=12}
end
local function complete(g,x,y)
    local t=g.trial
    t.state="won" t.exit={x=x,y=y,r=30,departing=false,used=false,progress=0}
    g.trialWins=g.trialWins+1
    g.lastTrial={wave=g.wave,kind=t.kind,time=g.runTime}
    g:Banner("目标完成 · 捷径开启；也可留下继续收集")
end
local function insideGate(g,gate)
    return (g.player.x-gate.x)^2+(g.player.y-gate.y)^2<=gate.r^2
end
function Trials.CanExit(g)
    local gate=g.trial and g.trial.exit
    return g.state=="playing" and g.waveActive and g.waveTime>0 and gate~=nil
        and not gate.used and not gate.departing and insideGate(g,gate)
end
function Trials.RequestExit(g)
    if not Trials.CanExit(g) then return false end
    g.trial.exit.departing=true
    return true
end
function Trials.ChallengeReward(g)
    return 8+g.wave*2
end
function Trials.ChallengeProfile(g)
    local definition=Content.GuardDecks[Content.GuardSchedule[g.wave-2] or "rush"]
    local counts={hunter=0,mage=0}
    for _,enemy in ipairs(g.enemies) do
        if not enemy.dead and counts[enemy.kind] then counts[enemy.kind]=counts[enemy.kind]+1 end
    end
    local cap=Content.SpecialCap(g.wave)
    local kinds,substituted={},false
    for i,kind in ipairs(definition.kinds) do
        if counts[kind] then
            if counts[kind]>=cap then kind="skeleton" substituted=true
            else counts[kind]=counts[kind]+1 end
        end
        kinds[i]=kind
    end
    return {id=substituted and "encirclement" or definition.id,
        name=substituted and "围堵" or definition.name,
        hint=substituted and "先清近身围堵" or definition.hint,kinds=kinds}
end
function Trials.CanChallenge(g)
    return Trials.CanExit(g) and g.wave>=3 and g.wave<=7 and g.waveTime>=10
        and #g.recipeUnlocks>0 and not g.trial.challenge
end
local function challengeSpots(g)
    local spots={}
    for _,radius in ipairs({190,250}) do
        for i=0,15 do
            local angle=i*math.pi/8
            local x,y=g.player.x+math.cos(angle)*radius,g.player.y+math.sin(angle)*radius
            local clear=not g:HitsWall(x,y,24)
            for _,e in ipairs(g.enemies) do
                if not e.dead and (e.x-x)^2+(e.y-y)^2<(e.r+24)^2 then clear=false break end
            end
            for _,spot in ipairs(spots) do
                if (spot.x-x)^2+(spot.y-y)^2<80^2 then clear=false break end
            end
            if clear then
                spots[#spots+1]={x=x,y=y}
                if #spots==3 then return spots end
            end
        end
    end
    return nil
end
function Trials.RequestChallenge(g)
    if not Trials.CanChallenge(g) then return false end
    local living=0
    for _,e in ipairs(g.enemies) do
        if not e.dead then
            living=living+1
        end
    end
    local spots=living<=Content.Budget.enemies-3 and challengeSpots(g)
    if not spots then
        g:Banner("护卫暂时无法入场，稍后可重试或撤离")
        return false
    end
    local profile=Trials.ChallengeProfile(g)
    local challenge={enemies={},state="active",reward=Trials.ChallengeReward(g),remaining=3,
        profileId=profile.id,name=profile.name}
    for i,spot in ipairs(spots) do
        local enemy=g:SpawnEnemy(profile.kinds[i],spot.x,spot.y,false)
        enemy.born=-0.25
        enemy.challengeGuard=true
        challenge.enemies[#challenge.enemies+1]=enemy
    end
    g.trial.challenge=challenge
    g.challengeAttempts=g.challengeAttempts+1
    g:Banner(challenge.name.."护卫入场 · 清除3名，额外 +"..challenge.reward.." 材料")
    return true
end
function Trials.CompletedBounty(g,item)
    local t=g.trial
    if g.state~="playing" or not g.waveActive or g.waveTime<=0 or g.wave>=8
        or not t or t.kind~="bounty" or t.state=="won"
        or not item.treasure or not item.collected then return false end
    complete(g,item.x,item.y)
    return true
end
local function activate(g,t)
    local candidates={}
    for y=170,450,70 do for x=130,830,70 do
        if not g:HitsWall(x,y,t.r) and (x-g.player.x)^2+(y-g.player.y)^2>=140^2 then
            candidates[#candidates+1]={x=x,y=y}
        end
    end end
    if #candidates==0 then t.state="expired" return end
    local spot=candidates[math.random(#candidates)]
    t.x=spot.x t.y=spot.y t.state="active"
    local living=0 for _,e in ipairs(g.enemies) do if not e.dead then living=living+1 end end
    local a=math.atan(t.y-g.player.y,t.x-g.player.x)
    for i=1,math.min(3,Content.Budget.enemies-living) do
        local angle=a+(i-2)*0.4
        local x,y=t.x+math.cos(angle)*100,t.y+math.sin(angle)*100
        local clear=not g:HitsWall(x,y,24) and (x-g.player.x)^2+(y-g.player.y)^2>=140^2
        for _,e in ipairs(g.enemies) do
            if not e.dead and (x-e.x)^2+(y-e.y)^2<(e.r+24)^2 then clear=false break end
        end
        if clear then g:SpawnEnemy(i==2 and "bat" or "skeleton",x,y,false).born=-0.25 end
    end
    g:Banner("裂隙开启 · 12秒内守圈2.6秒，赢取锻造券")
end
function Trials.SettleChallenge(g)
    local trial=g.trial
    local challenge=trial and trial.challenge
    if g.state~="playing" or not g.waveActive or g.settled
        or not challenge or challenge.state~="active" or (trial.exit and trial.exit.used) then return 0 end
    local remaining=0
    for _,enemy in ipairs(challenge.enemies) do
        if not enemy.dead then remaining=remaining+1 end
    end
    challenge.remaining=remaining
    if remaining>0 then return 0 end
    -- Commit the completed state before callbacks: recursive deaths and the
    -- wave-end closure can observe this group again without paying twice.
    challenge.state="won"
    g.challengeWins=g.challengeWins+1
    g.challengeGold=g.challengeGold+challenge.reward
    g:AddGold(challenge.reward)
    g.waveIncome=g.waveIncome+challenge.reward
    Soul.GainXp(g,20)
    g:RecordJournal("feat")
    g:Banner("护卫清除 · 额外 +"..challenge.reward.." 材料，仍可撤离")
    return challenge.reward
end
function Trials.Frame(g,dt)
    if g.state~="playing" or not g.waveActive or g.waveTime<=0 then return end
    local t=g.trial
    if not t or t.state=="inactive" then return end
    if t.kind=="rift" and t.state=="waiting" and g.waveDuration-g.waveTime>=4 then activate(g,t) end
    if t.state=="active" then
        local active=math.min(dt,t.remaining)
        local inside=(g.player.x-t.x)^2+(g.player.y-t.y)^2<=t.r^2
        t.progress=math.max(0,math.min(t.required,t.progress+(inside and active or -active*0.55)))
        t.remaining=math.max(0,t.remaining-dt)
        if t.progress>=t.required-0.000001 then
            g.forgeVouchers=g.forgeVouchers+1
            local reward=8+g.wave*2
            g:AddGold(reward) g.waveIncome=g.waveIncome+reward
            g.player.hp=math.min(g.player.maxHp,g.player.hp+12) g.frenzyCharge=8
            Soul.GainXp(g,18)
            complete(g,t.x,t.y)
            g:Effect(t.x,t.y,160,"counter")
            for _,e in ipairs(g.enemies) do
                if not e.dead and e.born>=0.5 and (e.x-t.x)^2+(e.y-t.y)^2<=(160+e.r)^2
                    and g:WallFraction(t.x,t.y,e.x,e.y,2)>=1 then
                    g:DamageEnemy(e,g.player.atk*2.4,false,{x=t.x,y=t.y,knockback=36})
                end
            end
        elseif t.remaining<=0 then t.state="expired" g:Banner("裂隙消散 · 继续生存仍可过关") end
    end
    local gate=t.exit
    Trials.SettleChallenge(g)
    if gate and gate.departing and not gate.used then
        if insideGate(g,gate) then
            gate.progress=gate.progress+dt
            if gate.progress>=0.6 then
                gate.used=true g.trialTimeSaved=g.trialTimeSaved+g.waveTime g.waveTime=0
                g.trialExits=g.trialExits+1
                g:RecordJournal("feat")
                if g.trialExits>=3 then Achievements.Unlock(g,"three_exits") end
            end
        else gate.departing=false gate.progress=0 end
    end
end
function Trials.Status(g,compact)
    local t=g.trial
    if not t or t.state=="inactive" then return "决战 · 击败首领或坚持到时限" end
    if t.exit then
        if t.exit.departing then return "正在撤离 · 留在圈内" end
        local instruction=Trials.CanExit(g) and "可撤离，也可继续战斗"
            or (compact and "进入撤离圈提前结束" or "进入撤离圈，可提前结束本波")
        local hint="也可留下继续收集"
        local challenge=t.challenge
        if challenge and challenge.state=="active" then
            hint=instruction
            local name=challenge.name or "护卫"
            instruction=compact and (name.." "..challenge.remaining.."/3 · +"..challenge.reward.."材料")
                or (name.."护卫 "..challenge.remaining.." / 3 · 清除 +"..challenge.reward.." 材料")
        elseif Trials.CanChallenge(g) then
            local profile=Trials.ChallengeProfile(g)
            instruction=compact and (profile.name.."3名 · +"..Trials.ChallengeReward(g).."材料")
                or ("可撤离，或迎战"..profile.name.."护卫")
            hint=compact and profile.hint
                or ("清除3名 +"..Trials.ChallengeReward(g).."材料 · "..profile.hint)
        end
        for _,drop in ipairs(g.drops) do
            if drop.treasure and not drop.collected then return instruction.."\n撤离前记得拾取宝箱" end
        end
        return instruction.."\n"..hint
    end
    if t.state=="active" then
        local p=g.player
        if (p.x-t.x)^2+(p.y-t.y)^2>t.r^2 then
            local blocked=g:WallFraction(p.x,p.y,t.x,t.y,p.r)<1
            local approach=blocked and (compact and "绕柱接近" or "需绕柱接近裂隙") or "前往裂隙"
            return string.format("%s · 剩余%d秒\n%s",approach,math.ceil(t.remaining),
                compact and "入圈守住2.6秒" or "进入绿圈，累计守住2.6秒")
        end
        return string.format("守圈 %.1f / 2.6秒\n裂隙剩余 %d秒",t.progress,math.ceil(t.remaining))
    end
    if t.state=="expired" then return "裂隙已消散 · 坚持生存" end
    if compact then return t.kind=="rift" and "本波目标：守住绿色裂隙" or "追宝并拾取宝箱" end
    return t.kind=="rift" and "本波目标：守住绿色裂隙" or "本波目标：追宝并拾取宝箱"
end
return Trials

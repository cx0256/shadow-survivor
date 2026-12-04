-- Short combat beats and visible build changes. No engine dependencies.
local Director={}
---@type RunContentAPI
local Content=require "RunContent"
---@type SeasonPassAPI
local SeasonPass=require "SeasonPass"
Director.Waves=Content.WaveNames

---@param g table
function Director.Init(g)
    g.overdriveTime=0 g.frenzyCharge=0 g.hitCount=0
    g.overdrivePulse=false
    g.bountySpawned=false g.bountyKills=0
    g.formationBeat=0 g.burstCount=0
    g.burstRecovery=0 g.forgeVouchers=0 g.forgeClaimed=0 g.burstImmediateKills=0
end

---@param g table
function Director.Kill(g,e)
    local cap=SeasonPass.FrenzyMax(g)
    if g.overdriveTime<=0 then
        local before=g.frenzyCharge
        g.frenzyCharge=math.min(cap,g.frenzyCharge+(e.bounty and 4 or e.elite and 3 or 1))
        if before<cap and g.frenzyCharge>=cap then
            g:Banner(g.burstRecovery>0 and "引燃能量已满 · 等待恢复" or "狂热就绪 · 按 E 引燃，留给密集敌群")
        end
    end
    if SeasonPass.ActiveKey(g)=="blood_hunt" and (e.elite or e.kind=="boss") and g.player then
        g.player.hp=math.min(g.player.maxHp,g.player.hp+8)
    end
    if e.bounty then g.bountyKills=g.bountyKills+1 g:Banner("夺宝成功 · 拾取金色宝箱") end
end

---@param g table
function Director.Ignite(g)
    if g.state~="playing" or g.frenzyCharge<SeasonPass.FrenzyMax(g) or g.burstRecovery>0 then return false end
    g.frenzyCharge=0 g.overdriveTime=2+(g.player and g.player.overdriveBonus or 0)
    g.overdrivePulse=true g.burstRecovery=9 g.burstCount=g.burstCount+1
    if g.player then g.player.dashCd=0 end
    g:Banner("狂热引燃 · 刷新翻滚 + 全屏磁吸 + 超载齐射")
    g:Effect(g.player.x,g.player.y,165,"burst")
    g.shake=math.max(g.shake,2.4)
    if g.sfx and #g.sfx<24 then g.sfx[#g.sfx+1]={kind="ignite",x=g.player.x,haptic="medium"} end
    local before=g.kills
    Director.Blast(g,g.player.x,g.player.y,155,g.player.atk*2.5,false)
    g.burstImmediateKills=g.burstImmediateKills+g.kills-before
    return true
end

---@param g table
function Director.Blast(g,x,y,r,damage,exclude)
    g:Effect(x,y,r,"fire")
    for _,e in ipairs(g.enemies) do
        if e~=exclude and not e.dead and e.born>=0.5 and (e.x-x)^2+(e.y-y)^2<=(r+e.r)^2
            and g:WallFraction(x,y,e.x,e.y,2)>=1 then
            g:DamageEnemy(e,damage,false,{x=x,y=y,knockback=36})
        end
    end
end

local function living(g)
    local n=0 for _,e in ipairs(g.enemies) do if not e.dead then n=n+1 end end
    return n
end

---@param g table
function Director.Formation(g)
    local n=math.min(7+math.floor(g.wave/2),Content.Budget.enemies-living(g))
    local angle=math.random()*math.pi*2
    local profile,themed=Content.Formation(g)
    local deck=profile.decks and profile.decks[math.min(g.wave,#profile.decks)]
        or g.wave==profile.openingWave and profile.openingDeck or profile.deck
    local reinforced=false
    local themedCount=0
    ---@type {kind: string, fromWave: number, toWave: number, banner: string}?
    local replacementRule=Content.Contracts[g.contract].replacement
    if profile.direction=="horizontal" then angle=g.player.x<=480 and 0 or math.pi end
    for i=1,n do
        -- Approach as an arc with an escape side, rather than a full surround.
        local a=angle+(i-(n+1)/2)*profile.arc
        local kind=deck[(i-1)%#deck+1]
        if profile.frontArc and kind==profile.frontKind then
            a=angle+math.max(-profile.frontArc,math.min(profile.frontArc,a-angle))
        end
        local radius=profile.radii and (profile.radii[kind] or profile.radii.other)
            or profile.baseRadius+(i%2)*profile.alternateRadius
        local x,y=g.player.x+math.cos(a)*radius,g.player.y+math.sin(a)*radius
        local clear=not g:HitsWall(x,y,24)
        for _,e in ipairs(g.enemies) do
            if not e.dead and (e.x-x)^2+(e.y-y)^2<(e.r+23)^2 then clear=false break end
        end
        if clear then
            local replacement=false
            if replacementRule and g.wave>=replacementRule.fromWave and g.wave<=replacementRule.toWave and not reinforced
                and (kind=="skeleton" or kind=="bat") then
                local hunters=0
                for _,e in ipairs(g.enemies) do if not e.dead and e.kind=="hunter" then hunters=hunters+1 end end
                if hunters<Content.SpecialCap(g.wave) then
                    kind=replacementRule.kind replacement=true reinforced=true
                end
            end
            local specials=0
            if kind=="hunter" or kind=="mage" then
                for _,e in ipairs(g.enemies) do if not e.dead and e.kind==kind then specials=specials+1 end end
                if specials>=Content.SpecialCap(g.wave) then kind="skeleton" end
            end
            local enemy=g:SpawnEnemy(kind,x,y,false)
            enemy.born=-0.25
            if themed then enemy.themeFormation=true themedCount=themedCount+1 end
            if replacement then
                enemy.contractHunter=true
                g.contractHunterReplacements=g.contractHunterReplacements+1
            end
        end
    end
    if themedCount>0 then
        g.themeFormationCount=g.themeFormationCount+1
        g.themeFormationEnemies=g.themeFormationEnemies+themedCount
    end
    g:Banner(reinforced and replacementRule.banner
        or profile.banner
        or (Director.Waves[g.wave] or ("深渊第 "..g.wave.." 波"))..(g.wave>=2 and " · 猎手蓄力时转向或翻滚" or " · 敌群压境"))
end

---@param g table
function Director.BeginWave(g)
    g.bountySpawned=false g.formationBeat=0 g.overdriveTime=0 g.overdrivePulse=false g.frenzyCharge=0 g.burstRecovery=0
    -- The first encounter enters weapon reach quickly instead of leaving an
    -- empty arena while distant random enemies slowly walk in.
    if g.wave==1 then
        for i=1,5 do
            local a=math.pi+(i-1)*math.pi/4
            local x,y=g.player.x+math.cos(a)*155,g.player.y+math.sin(a)*155
            if not g:HitsWall(x,y,20) then g:SpawnEnemy("skeleton",x,y,false).born=-0.25 end
        end
    end
end

---@param g table
function Director.Frame(g,dt)
    g.overdriveTime=math.max(0,g.overdriveTime-dt)
    if g.overdriveTime>0 and g.overdriveTime<=1.0 and g.overdrivePulse and g.state=="playing" then
        g.overdrivePulse=false
        local target=g:Nearest(480)
        if target then
            local aim=math.atan(target.y-g.player.y,target.x-g.player.x)
            g:Shoot("blade",aim,g.player.atk*2.0)
            g:Effect(g.player.x,g.player.y,115,"whirl")
        end
    end
    local recovery=g.burstRecovery
    g.burstRecovery=math.max(0,g.burstRecovery-dt)
    if recovery>0 and g.burstRecovery<=0 and g.frenzyCharge>=SeasonPass.FrenzyMax(g) then
        g:Banner("狂热就绪 · 按 E 引燃，留给密集敌群")
    end
    local elapsed=g.waveDuration-g.waveTime
    if g.wave%2==1 and not g.bountySpawned and elapsed>=6 and living(g)<Content.Budget.enemies then
        g.bountySpawned=true
        local x,y=g:FreeSpot()
        local e=g:SpawnEnemy("bat",x,y,false)
        e.bounty=true e.escapeTime=11 e.speed=105 e.hp=24+g.wave*5 e.maxHp=e.hp e.xp=20 e.born=-0.25
        g:Banner("携宝怪出现 · 拾取宝箱可免费自选武器，波末消失")
    end
    local beat=elapsed>=14 and 2 or elapsed>=4 and 1 or 0
    if beat>g.formationBeat then g.formationBeat=beat Director.Formation(g) end
    for _,e in ipairs(g.enemies) do
        if e.bounty and not e.dead then
            e.escapeTime=e.escapeTime-dt
            if e.escapeTime<=0 then e.dead=true g:Banner("携宝怪逃走了 · 下一波还有机会") end
        end
    end
end

return Director

-- Short combat beats and visible build changes. No engine dependencies.
local Director={}
Director.Waves={
    "骷髅潮", "蝠群突袭", "法师交叉火力", "重装围猎",
    "追击与封锁", "暗影军团", "最后的围城", "首领决战",
}

---@param g table
function Director.Init(g)
    g.forms={signature=0,orbit=0,blast=0}
    g.pendingEvolutions=0 g.evolutionChoices={}
    g.overdriveTime=0 g.frenzyCharge=0 g.hitCount=0
    g.echoes={} g.orbitTime=0 g.bountySpawned=false g.bountyKills=0
    g.formationBeat=0 g.evolutionCount=0 g.burstCount=0
    g.burstRecovery=0 g.forgeVouchers=0 g.forgeClaimed=0 g.burstImmediateKills=0
end

---@param g table
function Director.Choices(g)
    local names={"剑气纵横","万箭齐发","余烬连爆"}
    local descriptions={
        "每次挥剑射出穿透剑气，自动追击更远目标",
        "每次射击同时发出3支穿透箭，形成扇形火力",
        "火球落点追加2次延迟爆炸，覆盖后续敌群",
    }
    return {
        {id="signature",name=names[g.starter],desc=descriptions[g.starter].."（只强化初始武器种类）"},
        {id="orbit",name="回旋环刃",desc="获得2把环绕刀刃，接触敌人造成伤害"},
        {id="blast",name="爆裂连锁",desc="每3次武器命中触发一次范围爆炸"},
    }
end

---@param g table
function Director.Present(g)
    if g.pendingEvolutions<=0 or g.settled or (g.state~="playing" and g.state~="shop") then return end
    g.evolutionChoices=Director.Choices(g)
    g.state="evolution"
end

---@param g table
function Director.Choose(g,index)
    if g.state~="evolution" or not g.evolutionChoices[index] then return false end
    local choice=g.evolutionChoices[index]
    g.forms[choice.id]=g.forms[choice.id]+1
    g.pendingEvolutions=g.pendingEvolutions-1 g.evolutionCount=g.evolutionCount+1
    g.evolutionChoices={}
    g.state=g.waveActive and "playing" or "shop"
    g:Banner(choice.name.." · 攻击形态已改变")
    g:Effect(g.player.x,g.player.y,130,"evolve")
    Director.Present(g)
    if g.state=="shop" and g.pendingLevels>0 then g.state="playing" g:PresentTalent() end
    return true
end

---@param g table
function Director.Kill(g,e)
    if g.overdriveTime<=0 then
        local before=g.frenzyCharge
        g.frenzyCharge=math.min(8,g.frenzyCharge+(e.bounty and 4 or e.elite and 3 or 1))
        if before<8 and g.frenzyCharge>=8 then
            g:Banner(g.burstRecovery>0 and "引燃能量已满 · 等待恢复" or "狂热就绪 · 按 E 引燃，留给密集敌群")
        end
    end
    if e.bounty then g.bountyKills=g.bountyKills+1 g:Banner("夺宝成功 · 拾取金色宝箱") end
end

---@param g table
function Director.Ignite(g)
    if g.state~="playing" or g.frenzyCharge<8 or g.burstRecovery>0 then return false end
    g.frenzyCharge=0 g.overdriveTime=2 g.burstRecovery=9 g.burstCount=g.burstCount+1
    g:Banner("狂热引燃 · 清场冲击与2秒强化")
    g:Effect(g.player.x,g.player.y,155,"burst")
    g.shake=math.max(g.shake,2)
    local before=g.kills
    Director.Blast(g,g.player.x,g.player.y,150,g.player.atk*2.4,false)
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

---@param g table
function Director.Hit(g,e)
    if g.forms.blast<=0 then return end
    g.hitCount=g.hitCount+1
    if g.hitCount%3==0 then
        Director.Blast(g,e.x,e.y,86+g.forms.blast*8,g.player.atk*(0.8+g.forms.blast*0.3),e)
    end
end

---@param g table
function Director.AfterAttack(g,w,angle,stats)
    local rank=g.forms.signature
    if rank<=0 or w.kind~=g.starter then return end
    if w.kind==1 then
        for i=1,rank>=2 and 2 or 1 do
            local offset=rank>=2 and (i==1 and -0.12 or 0.12) or 0
            g:Shoot("blade",angle+offset,stats.damage*(0.7+rank*0.12))
        end
    elseif w.kind==2 then
        for i=1,math.min(3,rank) do
            g:Shoot("arrow",angle-i*0.15,stats.damage,stats.pierce)
            g:Shoot("arrow",angle+i*0.15,stats.damage,stats.pierce)
        end
    end
end

---@param g table
function Director.FireImpact(g,x,y,damage)
    if g.starter~=3 then return end
    for i=1,g.forms.signature>0 and 1+g.forms.signature or 0 do
        if #g.echoes<32 then g.echoes[#g.echoes+1]={x=x,y=y,delay=i*0.16,damage=damage*0.65,r=78} end
    end
end

---@param g table
function Director.Orbits(g)
    local rank=g.forms.orbit
    local result={}
    if rank<=0 then return result end
    for i=1,math.min(4,rank+1) do
        local angle=g.orbitTime*4.8+(i-1)/(rank+1)*math.pi*2
        result[#result+1]={x=g.player.x+math.cos(angle)*(74+rank*7),
            y=g.player.y+math.sin(angle)*(74+rank*7),angle=angle}
    end
    return result
end

local function living(g)
    local n=0 for _,e in ipairs(g.enemies) do if not e.dead then n=n+1 end end
    return n
end

---@param g table
function Director.Formation(g)
    local n=math.min(7+math.floor(g.wave/2),64-living(g))
    local side=math.random(4)
    for i=1,n do
        local x,y
        if side<=2 then x=side==1 and 76 or 884 y=145+i*31
        else x=115+i*65 y=side==3 and 128 or 500 end
        if not g:HitsWall(x,y,22) and (x-g.player.x)^2+(y-g.player.y)^2>130^2 then
            local kind=g.wave>=2 and (i==1 or (n>=9 and i==n)) and "hunter"
                or g.wave==2 and "bat" or g.wave==3 and (i%3==0 and "mage" or "skeleton") or "skeleton"
            g:SpawnEnemy(kind,x,y,false).born=-0.25
        end
    end
    g:Banner(Director.Waves[g.wave]..(g.wave>=2 and " · 猎手蓄力时转向或翻滚" or " · 敌群压境"))
end

---@param g table
function Director.BeginWave(g)
    g.bountySpawned=false g.formationBeat=0 g.overdriveTime=0 g.frenzyCharge=0 g.burstRecovery=0 g.echoes={}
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
    g.overdriveTime=math.max(0,g.overdriveTime-dt) g.orbitTime=g.orbitTime+dt
    local recovery=g.burstRecovery
    g.burstRecovery=math.max(0,g.burstRecovery-dt)
    if recovery>0 and g.burstRecovery<=0 and g.frenzyCharge>=8 then
        g:Banner("狂热就绪 · 按 E 引燃，留给密集敌群")
    end
    local elapsed=g.waveDuration-g.waveTime
    if not g.bountySpawned and elapsed>=6 then
        g.bountySpawned=true
        local x,y=g:FreeSpot()
        local e=g:SpawnEnemy("bat",x,y,false)
        e.bounty=true e.escapeTime=11 e.speed=105 e.hp=24+g.wave*5 e.maxHp=e.hp e.xp=20 e.born=-0.25
        g:Banner("携宝怪出现 · 拾取宝箱可免费自选武器，波末消失")
    end
    local beat=elapsed>=14 and 2 or elapsed>=4 and 1 or 0
    if beat>g.formationBeat then g.formationBeat=beat Director.Formation(g) end
    for i=#g.echoes,1,-1 do
        local echo=g.echoes[i] echo.delay=echo.delay-dt
        if echo.delay<=0 then
            table.remove(g.echoes,i)
            Director.Blast(g,echo.x,echo.y,echo.r,echo.damage,false)
        end
    end
    local orbits=Director.Orbits(g)
    for _,e in ipairs(g.enemies) do
        e.orbitHitCd=math.max(0,e.orbitHitCd-dt)
        if e.bounty and not e.dead then
            e.escapeTime=e.escapeTime-dt
            if e.escapeTime<=0 then e.dead=true g:Banner("携宝怪逃走了 · 下一波还有机会") end
        end
        if not e.dead and e.born>=0.5 and e.orbitHitCd<=0 then
            for _,blade in ipairs(orbits) do
                if (blade.x-e.x)^2+(blade.y-e.y)^2<=(e.r+12)^2
                    and g:WallFraction(g.player.x,g.player.y,e.x,e.y,2)>=1 then
                    e.orbitHitCd=0.32
                    g:DamageEnemy(e,g.player.atk*(0.65+g.forms.orbit*0.2),true,
                        {x=g.player.x,y=g.player.y,knockback=20})
                    break
                end
            end
        end
    end
end

return Director

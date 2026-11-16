-- Engine-independent objective regressions using real combat/economy objects.
-- No injected wins, native UI, live save, or assertions about player enjoyment.
---@type DungeonModuleAPI
local Dungeon=require "Dungeon"
---@type SurvivorRulesAPI
local Survival=require "Survival"
---@type CombatTrialsAPI
local Trials=require "CombatTrials"
local passed=0
local function check(value,message) assert(value,message) passed=passed+1 end
local function close(a,b) return math.abs(a-b)<0.00001 end
local function game(wave)
    local g=Dungeon.New({}) g:Start()
    g.wave=wave or 2 g.waveDuration=Survival.Durations[g.wave] g.waveTime=g.waveDuration
    g.enemies={} g.drops={} g.spawnTimer=999
    Trials.Init(g) Trials.BeginWave(g)
    return g
end
local function advance(g,seconds)
    while seconds>0.000001 do
        local dt=math.min(0.034,seconds)
        Trials.Frame(g,dt) seconds=seconds-dt
    end
end
local function activate(g)
    g.waveTime=g.waveDuration-4
    Trials.Frame(g,0)
    assert(g.trial.state=="active","rift fixture activates on the real schedule")
    g.enemies={} -- isolate objective rewards from optional completion blast kills
end
local function capture(g)
    activate(g)
    g.player.x=g.trial.x g.player.y=g.trial.y
    advance(g,2.61)
    assert(g.trial.state=="won","capture fixture wins after holding the real objective")
end

local g=game(2)
check(g.trial.kind=="rift" and g.trial.state=="waiting" and not g.trial.exit,
    "even waves announce a pending rift without an early exit")
g.waveTime=g.waveDuration-3.99 Trials.Frame(g,0)
check(g.trial.state=="waiting","rift cannot activate before the four-second beat")
activate(g)
check(g.trial.progress==0 and close(g.trial.remaining,12),"activation starts a fresh twelve-second capture window")
do
    local route=Dungeon.New({}) route:SetArena(2) route:Start()
    route.wave=2 route.waveDuration=25 route.waveTime=21
    route.player.x=240 route.player.y=224
    local found=false
    for seed=1,200 do
        math.randomseed(seed) Trials.BeginWave(route) Trials.Frame(route,0)
        if route.trial.state=="active" and route.trial.x>=760 and route.trial.y==240 then found=true break end
    end
    check(found and route:WallFraction(route.player.x,route.player.y,route.trial.x,route.trial.y,route.player.r)<1,
        "the approach fixture uses a real selected rift behind gallery pillars")
    local window,progress,gold=route.trial.remaining,route.trial.progress,route.gold
    math.randomseed(20261111) local expected=math.random()
    math.randomseed(20261111)
    for _=1,10 do
        check(Trials.Status(route,true):find("绕柱接近",1,true)
            and Trials.Status(route):find("需绕柱",1,true),"blocked direct approaches announce the need to go around pillars")
    end
    check(math.random()==expected and route.trial.remaining==window and route.trial.progress==progress and route.gold==gold,
        "approach feedback never changes randomness, capture time, progress or rewards")
    route.player.x=route.trial.x route.player.y=450
    check(route:WallFraction(route.player.x,route.player.y,route.trial.x,route.trial.y,route.player.r)==1
        and Trials.Status(route,true):find("前往裂隙",1,true),"a clear approach removes the stale detour warning")
    route.player.y=route.trial.y
    check(Trials.Status(route,true):find("守圈 0.0",1,true)
        and not Trials.Status(route,true):find("绕柱",1,true),"entering the actual circle restores capture progress feedback")
    advance(route,0.5)
    check(Trials.Status(route):find("守圈 0.5",1,true),"inside feedback follows actual accumulated capture progress")
    print("[RiftApproachChecks] real blocked/clear approaches, inside progress and side-effect-free feedback passed")
end
g.player.x=g.trial.x g.player.y=g.trial.y
advance(g,1)
check(close(g.trial.progress,1),"standing inside the objective accumulates capture time")
g.player.x=g.trial.x+80
advance(g,1)
check(close(g.trial.progress,0.45),"leaving decays capture progress without abruptly resetting it")
advance(g,1)
check(g.trial.progress==0,"capture decay cannot create negative progress")
g.player.x=g.trial.x g.player.y=g.trial.y
g.player.hp=50 g.burstRecovery=4 g.frenzyCharge=2
local gold,income=g.gold,g.waveIncome
advance(g,2.61)
check(g.trial.state=="won" and g.trialWins==1 and g.forgeVouchers==1,
    "successful capture awards one forge voucher and one objective completion")
check(g.gold==gold+12 and g.waveIncome==income+12,"rift materials enter both the wallet and wave income")
check(g.player.hp==62 and g.frenzyCharge==8 and g.burstRecovery==4,
    "rift heals twelve and fills energy without bypassing burst recovery")
check(g.lastTrial and g.lastTrial.wave==2 and g.lastTrial.kind=="rift",
    "completion records the actual wave and objective kind")
local exit=g.trial.exit
check(exit and not exit.departing and not exit.used and g.waveTime>0 and Trials.CanExit(g),
    "winning opens an optional exit without ending combat under the player")
check(Trials.Status(g):find("继续战斗",1,true)~=nil,"exit instructions present the choice to stay")
gold=g.gold income=g.waveIncome
advance(g,1)
check(g.gold==gold and g.waveIncome==income and g.forgeVouchers==1 and g.trialWins==1 and g.player.hp==62,
    "remaining at a completed rift cannot repeat any reward")
check(not exit.departing and g.waveTime>0,"lingering in the exit does not end the wave")
g.player.x=exit.x+31 g.player.y=exit.y
check(not Trials.CanExit(g) and not Trials.RequestExit(g),"requests from outside the ring are ignored")
g.player.x=exit.x
advance(g,0.7)
check(g.waveTime>0 and not exit.departing,"re-entering and staying without a request keeps combat active")
check(Trials.RequestExit(g) and not Trials.RequestExit(g),"one explicit request starts the countdown")
advance(g,0.3)
g.player.x=exit.x+31 Trials.Frame(g,0.034)
check(not exit.departing and exit.progress==0,"leaving the ring cancels the pending exit")
g.player.x=exit.x
check(Trials.RequestExit(g),"an interrupted exit can be requested again")
local remaining=g.waveTime
advance(g,0.3)
check(g.waveTime>0,"requesting departure does not immediately end combat")
advance(g,0.61)
check(g.waveTime==0 and close(g.trialTimeSaved,remaining),"explicit departure ends the timer and records saved combat time")
Trials.Frame(g,0.034)
check(close(g.trialTimeSaved,remaining),"repeated exit contact cannot double count time saved")

g=game(2) activate(g)
local trial=g.trial
g.player.x=trial.x g.player.y=trial.y advance(g,0.5)
local progress,time=trial.progress,trial.remaining
for _,state in ipairs({"paused","shop","talent","dead","win"}) do
    g.state=state advance(g,1)
    check(trial.progress==progress and trial.remaining==time and g.trialWins==0,
        "objective simulation is frozen outside combat: "..state)
end
g.state="playing" g.waveActive=false advance(g,1)
check(trial.progress==progress and trial.remaining==time,"inactive waves cannot progress an objective")
g.waveActive=true g.waveTime=0 advance(g,1)
check(trial.progress==progress and trial.remaining==time,"an expired wave cannot pay a last-frame objective reward")

g=game(2) activate(g)
g.player.x=g.trial.x+100 g.player.y=g.trial.y
advance(g,12.1)
check(g.trial.state=="expired" and not g.trial.exit and g.trialWins==0,
    "missing the capture window closes the optional objective without opening an exit")
check(g.forgeVouchers==0 and g.gold==0 and g.waveIncome==0,"timeout grants no objective rewards")
g.player.x=g.trial.x advance(g,3)
check(g.trial.state=="expired" and g.trialWins==0,"late arrival cannot revive an expired objective")

g=game(6) g.player.hp=g.player.maxHp-3 capture(g)
check(g.player.hp==g.player.maxHp and g.gold==20,"later-wave rewards use their current wave and healing clamps at max HP")
g.wave=7 g.waveTime=50 g.waveDuration=50 Trials.BeginWave(g)
check(g.trial.kind=="bounty" and not g.trial.exit and g.trialWins==1,
    "next wave resets transient objective and exit state while preserving run totals")
Trials.Init(g)
check(g.trialWins==0 and g.trialTimeSaved==0 and not g.lastTrial,"new runs reset objective records and saved time")

-- The actual map has two pillars. Sample seeded center, wall, and pillar-edge
-- positions so a location fallback cannot silently put the full capture ring
-- through geometry or reinforcements directly on the player.
local positions={{480,380},{80,130},{880,500},{160,312},{690,312},{480,115}}
for seed=1,8 do
    for _,position in ipairs(positions) do
        math.randomseed(20261026+seed)
        g=game(2) g.player.x=position[1] g.player.y=position[2]
        g.waveTime=g.waveDuration-4 Trials.Frame(g,0)
        trial=g.trial
        check(trial.state=="active" and not g:HitsWall(trial.x,trial.y,trial.r),
            "capture ring fits the accessible arena across seeded positions")
        check((trial.x-g.player.x)^2+(trial.y-g.player.y)^2>=140^2,
            "rift placement requires a deliberate route from the current player")
        local safe=true
        for _,enemy in ipairs(g.enemies) do
            if enemy.born~=-0.25 or g:HitsWall(enemy.x,enemy.y,enemy.r)
                or (enemy.x-g.player.x)^2+(enemy.y-g.player.y)^2<140^2 then safe=false end
        end
        check(safe and #g.enemies<=3,"rift reinforcement positions are prewarned, sparse, and outside immediate contact")
    end
end
g=game(4)
for i=1,64 do g:SpawnEnemy("skeleton",300+(i%8)*35,180+math.floor(i/8)*30,false) end
g.waveTime=g.waveDuration-4 Trials.Frame(g,0)
check(#g.enemies==64,"objective reinforcements respect the existing enemy budget")

-- A bounty is completed by collecting its real treasure, never by its death
-- or by remote credit. The normal pickup function owns the monetary reward.
g=game(1)
local bounty=g:SpawnEnemy("bat",g.player.x,g.player.y,false) bounty.bounty=true
g:Kill(bounty)
local treasure
for _,drop in ipairs(g.drops) do if drop.treasure then treasure=drop break end end
assert(treasure,"real bounty death creates a treasure")
check(not Trials.CompletedBounty(g,treasure) and g.trialWins==0 and not g.trial.exit,
    "uncollected treasure cannot open the bounty exit")
Survival.Pickup(g,treasure)
check(g.trial.state=="won" and g.trialWins==1 and g.forgeVouchers==1 and g.gold==10,
    "real bounty pickup grants its existing reward once and opens the objective exit")
check(g.trial.exit and not g.trial.exit.departing and g.waveTime>0,
    "collecting a treasure cannot immediately extract the player")
gold=g.gold
check(not Trials.CompletedBounty(g,treasure) and g.trialWins==1 and g.gold==gold and g.forgeVouchers==1,
    "repeated bounty notification cannot duplicate reward or completion")
local untouched={kind="material",treasure=true,collected=false,value=10,xp=20,x=400,y=200}
g.drops={untouched}
local guidance=Trials.Status(g)
check(guidance:find("宝箱",1,true)~=nil and guidance:find("可撤离",1,true)~=nil,
    "a remaining treasure warns the player while preserving exit instructions")
Trials.Frame(g,0.034)
check(not untouched.collected,"exit guidance never remotely collects special treasure")

for _,wave in ipairs({2,4,6,8}) do
    g=game(wave)
    local item={kind="material",treasure=true,collected=true,x=g.player.x,y=g.player.y}
    check(not Trials.CompletedBounty(g,item) and g.trialWins==0 and not g.trial.exit,
        "bounty completion cannot bypass a different objective or final boss: wave "..wave)
end
g=game(3)
local item={kind="material",treasure=true,collected=true,x=g.player.x,y=g.player.y}
g.state="paused"
check(not Trials.CompletedBounty(g,item),"paused state cannot complete a bounty")
g.state="playing" g.waveActive=false
check(not Trials.CompletedBounty(g,item),"inactive combat cannot complete a bounty")
g.waveActive=true item.treasure=false
check(not Trials.CompletedBounty(g,item),"ordinary material pickup cannot complete a bounty")
item.treasure=true
check(Trials.CompletedBounty(g,item) and g.forgeVouchers==0 and g.gold==0,
    "bounty objective callback itself does not grant a second material or voucher reward")

g=game(8) g.waveTime=1 Trials.Frame(g,0.034)
check(g.trial.state=="inactive" and not g.trial.exit and g.waveTime==1,
    "final boss wave has no objective exit or timer bypass")

-- Flood the same collision geometry used by actors. Check all sampled free
-- cells, including the largest enemy, rather than only the player's spawn.
local function connected(run,radius)
    local free,total={},0
    local function key(x,y) return x*1000+y end
    for x=60,900,12 do for y=120,504,12 do
        if not run:HitsWall(x,y,radius) then free[key(x,y)]=true total=total+1 end
    end end
    local queue={{x=132,y=228,d=0}}
    local seen={[key(132,228)]=true}
    local head,target=1,0
    while head<=#queue do
        local point=queue[head] head=head+1
        if point.x==828 and point.y==228 then target=point.d end
        for _,step in ipairs({{12,0},{-12,0},{0,12},{0,-12}}) do
            local x,y=point.x+step[1],point.y+step[2]
            local k=key(x,y)
            if free[k] and not seen[k] then
                seen[k]=true queue[#queue+1]={x=x,y=y,d=point.d+12}
            end
        end
    end
    check(#queue==total and target>0,"every sampled free cell is reachable for actor radius "..radius)
    return target,total
end
---@type number[]
local routes={}
---@type RunDirectorAPI
local Director=require "RunDirector"
for arena=1,2 do
    local run=Dungeon.New({})
    check(run:SetArena(arena),"arena selection is available before starting")
    run:Start()
    check(run.arena==arena and #run.pillars==(arena==1 and 2 or 4) and not run:HitsWall(480,380,15),
        "each arena loads its safe spawn and its own pillar geometry")
    check(not run:SetArena(3-arena),"combat cannot replace its collision layout")
    local path,cells=connected(run,15)
    connected(run,27)
    routes[arena]=path
    print("[ArenaGeometry] "..cjson.encode({arena=arena,playerPath=path,freePlayerCells=cells,pillars=#run.pillars}))
    for wave=1,8 do
        run.wave=wave-1 run.waveActive=false run.state=wave==1 and "title" or "shop"
        check(run:BeginWave(),"all eight waves begin in each arena")
        for _,enemy in ipairs(run.enemies) do
            check(not run:HitsWall(enemy.x,enemy.y,enemy.r),"opening, elite and boss spawns stay outside pillars")
        end
        if wave==2 or wave==4 or wave==6 then
            run.waveTime=run.waveDuration-4
            Trials.Frame(run,0)
            check(run.trial.state=="active" and not run:HitsWall(run.trial.x,run.trial.y,run.trial.r),
                "rift circles find usable space in both layouts")
        end
        run.enemies={}
        run.player.x=480 run.player.y=312
        Director.Formation(run)
        check(#run.enemies>0 and #run.enemies<=11,"each arena can place a bounded pressure formation")
        for _,enemy in ipairs(run.enemies) do
            check(enemy.born==-0.25 and not run:HitsWall(enemy.x,enemy.y,24),
                "formation enemies keep full warning and safe collision clearance")
            if arena==2 and wave>=2 then
                check(enemy.x>run.player.x,"the gallery formation leaves its opposite pressure side open")
            end
        end
    end
    run:Start()
    for _,point in ipairs({{80,128},{880,128},{80,496},{880,496},{480,312}}) do
        run.player.x=point[1] run.player.y=point[2]
        for _=1,25 do
            local x,y=run:FreeSpot()
            check(not run:HitsWall(x,y,30) and (x-point[1])^2+(y-point[2])^2>215^2,
                "treasure spawn search keeps distance and wall clearance")
        end
    end
    run:Start()
    run.wave=5 run.waveTime=30 run.recipeUnlocks={{kind=1}}
    Survival.Pickup(run,{kind="material",value=10,x=480,y=380,treasure=true})
    check(run:RequestChallenge() and #run.trial.challenge.enemies==3,
        "optional guards remain available in both arenas")
    for _,enemy in ipairs(run.trial.challenge.enemies) do
        check(not run:HitsWall(enemy.x,enemy.y,24),"gallery guards spawn clear of pillars")
    end
    run:Start()
    run.pillars[1].x=1 run:Start()
    check(run.pillars[1].x==Survival.Arenas[arena].pillars[1].x,
        "restarts copy the preset and retain the selected arena")
end
check(routes[2]>routes[1],"the gallery changes the shortest route around the upper pillars")
local gallery=Dungeon.New({}) gallery:SetArena(2) gallery:Start()
local actor={x=240,y=224,r=15}
gallery:Move(actor,180,0)
check(actor.x<288 and gallery:WallFraction(240,224,420,224,2)<1,
    "a pillar blocks both direct movement and projectiles")
gallery:Move(actor,0,312-actor.y) gallery:Move(actor,420-actor.x,0)
check(close(actor.x,420) and close(actor.y,312),"real actor movement crosses through the middle passage")
gallery.enemies={} gallery.player.x=420 gallery.player.y=224
local charger=gallery:SpawnEnemy("hunter",240,224,false) charger.bossCd=0
gallery:UpdateEnemy(charger,0.01)
check(charger.windup>0 and charger.chargeDistance<40,"the charge warning is clipped to the gallery pillar")
while charger.windup>0 or charger.charge>0 do gallery:UpdateEnemy(charger,0.034) end
check(charger.x<=272.001 and not gallery:HitsWall(charger.x,charger.y,charger.r),
    "a hunter ends at its warned wall contact without crossing the pillar")
check(not gallery:SetArena(0) and not gallery:SetArena("2"),"invalid arena selection leaves the run intact")
local bossChecks=0
local function bossCheck(ok,message) check(ok,message) bossChecks=bossChecks+1 end
for _,fps in ipairs({15,20,30,60}) do
    for _,case in ipairs({{arena=1},{arena=2},{arena=2,blocked=true}}) do
        local arena=case.arena
        local run=Dungeon.New({}) run:SetArena(arena) run:Start()
        run.wave=7 run.waveActive=false run.state="shop" run:BeginWave()
        local boss=run.enemies[1]
        bossCheck(boss.kind=="boss" and boss.born==-0.25 and run.waveDuration==60,
            "both final waves retain the real spawn warning and sixty-second survival route")
        bossCheck((boss.bossProfile~=nil)==(arena==2) and boss.maxHp==780*(1+7*0.27)
            and boss.atk==23*(1+7*0.13),"only the gallery changes boss rhythm, without inflated health or damage")
        run.enemies={boss} run.loadout={} run.spawnTimer=999 run.bountySpawned=true run.formationBeat=2
        run.player.invuln=100 boss.born=0.5 boss.bossCd=0
        if case.blocked then boss.x=240 boss.y=224 run.player.x=420 run.player.y=224 end
        run:UpdateEnemy(boss,0.01)
        local ox,oy,dx,dy,reach=boss.x,boss.y,boss.chargeX,boss.chargeY,boss.chargeDistance
        local dt=1/fps
        bossCheck(close(boss.windup,0.85),"the gallery keeps the original visible charge warning")
        if case.blocked then bossCheck(reach<22,"gallery boss warnings stop at the first pillar") end
        local frames=0
        while boss.windup>0 or boss.charge>0 do
            boss.kickX=700 boss.kickY=-600
            run:UpdateEnemy(boss,dt) frames=frames+1
            bossCheck(frames<fps*3,"the warned charge always reaches its endpoint")
        end
        bossCheck(close(boss.x,ox+dx*reach) and close(boss.y,oy+dy*reach)
            and not run:HitsWall(boss.x,boss.y,boss.r),"both bosses stop exactly on their warned collision-safe endpoint")
        if arena==2 then
            bossCheck(close(boss.bossRecovery,0.75),"the complete counterattack window starts after the charge")
            local x,y=boss.x,boss.y
            local crowd=run:SpawnEnemy("skeleton",x+1,y,false) crowd.speed=0 crowd.attackCd=999
            run.player.x=x run.player.y=y run.player.invuln=0
            local hp=run.player.hp
            local before=boss.hp
            run:DamageEnemy(boss,10,false)
            bossCheck(boss.hp<before,"normal player damage still applies during the recovery window")
            local elapsed=0
            -- Avoid the expiration frame: partial simulation substeps after it
            -- may legitimately resume normal pursuit in the same outer update.
            while elapsed+dt<0.75-0.034 do
                boss.kickX=700 boss.kickY=-600 crowd.x=x+1 crowd.y=y
                run:Update(dt,0,0) elapsed=elapsed+dt
                bossCheck(close(boss.x,x) and close(boss.y,y) and boss.laneLocked,
                    "crowds and knockback cannot move the advertised counterattack window")
            end
            bossCheck(run.player.hp==hp,"the recovering boss does not inflict hidden contact damage")
            run.enemies={boss} run.player.x=480 run.player.y=480
            while boss.bossRecovery>0 do run:Update(dt,0,0) end
            bossCheck(boss.bossRecovery==0,"recovery expires without a negative timer")
            run:Update(dt,0,0)
            bossCheck(not boss.laneLocked and (not close(boss.x,x) or not close(boss.y,y)),
                "the boss resumes pursuit after the complete window")
            run:Start()
            bossCheck(#run.enemies>0 and run.enemies[1].bossRecovery==0,"retry cannot retain the previous boss window")
        else
            bossCheck(boss.bossRecovery==0,"the open dungeon retains its original boss rhythm")
        end
        run.enemies={} run.wave=8 run.waveTime=0.01 run.waveActive=true run.state="playing"
        run:Update(0.02,0,0)
        bossCheck(run.state=="win","both variants still allow winning by surviving the final timer")
    end
end
for _,build in ipairs({{1,"cleave"},{1,"breaker"},{2,"base"},{3,"base"}}) do
    local run=Dungeon.New({}) run:SetArena(2) run:SetWeapon(build[1]) run:Start()
    run.state="shop" run.waveActive=false run.loadout[1].tier=2 run.forgeVouchers=1
    run.items={run:RecipeStatus(build[1],build[2]).item}
    bossCheck(run:EvolveWeapon(build[1],build[2]),"opening fixture earns its core through the real recipe action")
    run.wave=7 run:BeginWave()
    local boss=run.enemies[1] boss.born=0.5 boss.bossCd=0
    run.enemies={boss} run.spawnTimer=999 run.bountySpawned=true run.formationBeat=2
    run.player.invuln=100 run.player.crit=0
    run:UpdateEnemy(boss,0.01)
    while boss.windup>0 or boss.charge>0 do run:UpdateEnemy(boss,0.01) end
    run.player.x=boss.x-80 run.player.y=boss.y
    local hp,elapsed,firstHit=boss.hp,0,-1
    while elapsed<0.70 do
        run:Update(0.01,0,0) elapsed=elapsed+0.01
        if firstHit<0 and boss.hp<hp then firstHit=elapsed end
    end
    bossCheck(firstHit>0 and firstHit<0.75 and boss.hp<hp,
        "each ready core can land an actual automatic attack inside the recovery window")
    bossCheck(boss.bossRecovery>0,"the measured attack lands before normal boss pursuit resumes")
    print("[BossOpening] "..cjson.encode({kind=build[1],route=build[2],distance=80,
        firstHit=firstHit,damage=hp-boss.hp,elapsed=elapsed}))
end
print("[BossVariantRules] "..bossChecks.." real final waves, telegraphs, recovery, collisions and survival checks passed")
print("[ArenaRules] connected layouts, safe waves/objectives/guards, real detour and clipped charge passed")
print("[CombatTrialChecks] "..passed.." passed")
return passed

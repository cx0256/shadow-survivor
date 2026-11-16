-- Focused mechanism checks. Fixtures are isolated from the production save;
-- this entry does not make a claim about human enjoyment or run difficulty.
require "main"
---@type DungeonModuleAPI
local Dungeon=require "Dungeon"
---@type {Roles: table[], Apply: fun(g: table), Merge: fun(g: table, index: number): boolean}
local Builds=require "Builds"
---@type SurvivorRulesAPI
local Survival=require "Survival"
---@type RunDirectorAPI
local Director=require "RunDirector"
---@type CombatFeelAPI
local Feel=require "CombatFeel"
---@type CombatTrialsAPI
local Trials=require "CombatTrials"

DungeonApp.onReady=function()
    DungeonApp.testing=true
    math.randomseed(20261023)
    local checks=0
    local function check(ok,message) assert(ok,message) checks=checks+1 end
    local function close(a,b) return math.abs(a-b)<0.0001 end
    local function weapon(kind,tier) return {kind=kind,tier=tier,cd=0,angle=0} end
    local function game(starter,role)
        local g=Dungeon.New({})
        g:SetWeapon(starter or 1) g.role=role or 1 g:Start()
        g.enemies={}
        return g
    end
    local function enterShop(g)
        g.waveTime=0.001 g:Update(0.02,0,0)
        local menuSteps=0
        assert(g.state=="shop","test fixture reaches real wave-end shop")
    end
    local function totalDps(g)
        local dps=0
        for _,w in ipairs(g.loadout) do
            local stats=g:WeaponStats(w)
            dps=dps+stats.damage/stats.cooldown
        end
        return dps
    end
    local function killOrdinary(g,count)
        for i=1,count do
            local enemy=g:SpawnEnemy("skeleton",450+i,240,false)
            g:Kill(enemy)
        end
    end

    -- 36 combinations, including the tier-III -> IV edge. DPS is calculated
    -- from public weapon statistics over all slots, not a duplicated formula.
    for role=1,4 do
        for kind=1,3 do
            for tier=1,3 do
                local g=game(kind,role)
                enterShop(g)
                g.autoFuse=false
                g.loadout={weapon(kind,tier),weapon(kind,tier)}
                local dps=totalDps(g)
                local resonance=g:WeaponCount(kind)
                local stats=g:WeaponStats(g.loadout[1])
                local staffBurn=math.floor(g:WeaponCount(3)/2)*4
                local label="role "..role..", weapon "..kind..", tier "..tier
                check(Builds.Merge(g,1) and #g.loadout==1 and g.loadout[1].tier==tier+1,
                    "matching fusion consumes two copies: "..label)
                check(totalDps(g)+0.0001>=dps,"fusion preserves total theoretical DPS: "..label)
                check(g:WeaponCount(kind)>=resonance,"fusion preserves resonance: "..label)
                local merged=g:WeaponStats(g.loadout[1])
                check(merged.cooldown<=stats.cooldown+0.0001 and merged.pierce>=stats.pierce
                    and math.floor(g:WeaponCount(3)/2)*4>=staffBurn,
                    "fusion keeps attack-speed, piercing and burning set benefits: "..label)
            end
        end
    end

    local plans=0
    for kind=1,3 do for tier=1,4 do
        for _,auto in ipairs({false,true}) do for _,slots in ipairs({1,6}) do
            local run=game(kind) enterShop(run)
            run.loadout={weapon(kind,tier)}
            for _=2,slots do run.loadout[#run.loadout+1]=weapon(kind%3+1,4) end
            run.autoFuse=auto run.gold=500
            run.shop={{type="weapon",kind=kind,tier=tier,cost=46,sold=false}}
            local first=run.loadout[1]
            local plan=Survival.PlanWeapon(run,kind,tier)
            local predicted=Survival.Stats(run,plan.weapon,Dungeon.Weapons,plan.loadout)
            check(run.loadout[1]==first and first.tier==tier and run.gold==500
                and plan.loadout[1]~=first,"purchase planning leaves real equipment and wallet untouched")
            local ok=run:BuyShop(1)
            check(ok==plan.allowed,"purchase permission matches its slot/mode plan")
            if ok then
                check(#run.loadout==plan.slotsAfter and run.gold==454 and run.shop[1].sold,
                    "planned slot count and actual checkout agree")
                for i,w in ipairs(plan.loadout) do
                    check(run.loadout[i].kind==w.kind and run.loadout[i].tier==w.tier,
                        "the planned equipment matches every real resulting slot")
                end
                local actual=run:WeaponStats(run.loadout[plan.mergeIndex or #run.loadout])
                check(close(actual.damage,predicted.damage) and close(actual.cooldown,predicted.cooldown)
                    and actual.pierce==predicted.pierce and actual.range==predicted.range,
                    "purchase stats include the actual post-purchase resonance")
            else
                check(#run.loadout==6 and run.loadout[1]==first and first.tier==tier
                    and run.gold==500 and not run.shop[1].sold,"a blocked plan cannot charge or mutate the inventory")
            end
            plans=plans+1
        end end
    end end
    print("[ShopPlanChecks] "..plans.." equipment/mode/capacity cases match actual checkout and resulting stats")
    do
        for _,case in ipairs({{0,0},{9,0},{10,1},{19,1},{20,2},{79,7},{80,8},{81,8},{100,8}}) do
            local run=game() run.gold=case[1] run.drops={}
            check(Survival.Interest(run.gold)==case[2],"reserve tiers use each ten-material boundary and the eight-point cap")
            Survival.EndWave(run)
            check(run.lastWave.interest==case[2] and run.gold==case[1]+case[2]+8,
                "the displayed tier agrees with a real wave-end payout before harvest")
        end
        local current,after=Survival.InterestQuote(20,8)
        check(current==2 and after==1,"a purchase that crosses a reserve boundary exposes the changed tier")
        current,after=Survival.InterestQuote(100,20)
        check(current==8 and after==8,"spending only the surplus above eighty keeps the reserve tier")
        current,after=Survival.InterestQuote(9,10)
        check(current==0 and after==nil,"an unaffordable action does not invent a negative reserve forecast")
        local run=game() enterShop(run) run.gold=20
        local _,quoted=Survival.InterestQuote(run.gold,run.shop[1].cost)
        check(run:BuyShop(1) and run.gold==12 and Survival.Interest(run.gold)==quoted,
            "checkout spends only its price; the reserve-tier change is not an extra fee")
        check(run:BeginWave(),"the reserve fixture begins the actual next wave")
        run.drops={}
        Survival.EndWave(run)
        check(run.lastWave.interest==quoted,"without new income the next real settlement matches the reserve quote")
        run=game() enterShop(run) run.gold=20
        local cost=run:RerollCost()
        _,quoted=Survival.InterestQuote(run.gold,cost)
        check(run:RerollShop() and run.gold==20-cost and Survival.Interest(run.gold)==quoted,
            "refresh deducts its real price and reaches the quoted reserve tier")
        local bank=run.gold
        for _,offer in ipairs(run.shop) do offer.locked=true end
        check(not run:RerollShop() and run.gold==bank,"a fully locked shop cannot charge a forecasted refresh")
        run=game() enterShop(run) run.gold=9 run.autoFuse=false
        check(Survival.AddWeapon(run,1,1) and run:SellWeapon(1) and run.gold==17
            and Survival.Interest(run.gold)==1,"a real sale restores the corresponding reserve tier")
        run=game() enterShop(run) run.gold=20 run.forgeVouchers=1
        check(run:ClaimForge(1) and run.gold==20 and Survival.Interest(run.gold)==2,
            "a voucher claim leaves the material reserve tier unchanged")
        run=game() run.gold=9
        run.drops={{kind="material",value=1,x=480,y=312,collected=false}}
        Survival.EndWave(run)
        check(run.lastWave.materials==1 and run.lastWave.interest==1,
            "ordinary materials are collected before calculating actual interest")
        run=game() run.gold=9 run.player.harvest=10
        Survival.EndWave(run)
        check(run.lastWave.interest==0 and run.lastWave.harvest==18 and run.gold==27
            and Survival.Interest(run.gold)==2,"harvest changes the next reserve tier without compounding the current payout")
        print("[ReserveInterestChecks] tier boundaries, real spending, sale, voucher, sweep and harvest ordering passed")
    end

    do
        local function volley(kinds,spots,left)
            local run=game(kinds[1])
            run.loadout={} run.shots={}
            for _,kind in ipairs(kinds) do run.loadout[#run.loadout+1]=weapon(kind,2) end
            run.player.x=left and 140 or 480 run.player.y=312 run.player.invuln=0
            run.bountySpawned=true run.formationBeat=2 run.trial.state="inactive"
            for _,spot in ipairs(spots) do
                local enemy=run:SpawnEnemy("skeleton",spot[1],spot[2],false)
                enemy.born=spot[3] or 0.5 enemy.dead=spot[4] or false
            end
            run:Update(0.001,0,0)
            return run
        end
        local function angle(shot) return math.atan(shot.vy,shot.vx) end
        local function gap(a,b) return math.abs(math.atan(math.sin(a-b),math.cos(a-b))) end
        local run=volley({2,2},{{650,250},{650,380}})
        check(#run.shots==2 and gap(angle(run.shots[1]),angle(run.shots[2]))>0.2,
            "simultaneous same-kind weapons aim at different visible in-range enemies")
        run.shots={}
        for _,w in ipairs(run.loadout) do w.cd=0 end
        run:Update(0.001,0,0)
        check(#run.shots==2 and gap(angle(run.shots[1]),angle(run.shots[2]))>0.2,
            "target claims reset on the next update instead of keeping stale reservations")
        run=volley({1,1},{{565,280},{565,345}})
        check(#run.melee==2 and gap(run.melee[1].angle,run.melee[2].angle)>0.2,
            "two ready swords can aim their actual sweeps at distinct nearby targets")
        run=volley({2,2,2},{{650,250}})
        check(#run.shots==3 and gap(angle(run.shots[1]),angle(run.shots[2]))<0.00001
            and gap(angle(run.shots[1]),angle(run.shots[3]))<0.00001,
            "one available enemy still receives every ready weapon rather than losing firepower")
        run=volley({2,2,2},{{650,250},{650,380}})
        check(#run.shots==3 and gap(angle(run.shots[1]),angle(run.shots[2]))>0.2
            and gap(angle(run.shots[1]),angle(run.shots[3]))<0.00001,
            "extra weapons fall back to the nearest target after all alternatives are claimed")
        run=volley({2,3},{{650,250},{650,380}})
        check(#run.shots==2 and gap(angle(run.shots[1]),angle(run.shots[2]))<0.00001,
            "different weapon kinds retain their existing independent nearest-target behavior")
        run=volley({2,2,2},{{140,180},{140,440},{300,312},{100,200,0.1},{100,400,0.5,true},{850,450}},true)
        check(#run.shots==3 and gap(angle(run.shots[1]),angle(run.shots[2]))>0.2,
            "visible alternatives are selected around the actual pillar geometry")
        for _,shot in ipairs(run.shots) do
            check(math.abs(shot.vx)<0.001,"dead, spawning, blocked and out-of-range enemies cannot divert fire")
        end
        run=volley({2,2},{{650,250},{650,380}})
        run.shots={} run.loadout[1].cd=0 run.loadout[2].cd=0.1
        for _,enemy in ipairs(run.enemies) do enemy.speed=0 end
        run:Update(0.001,0,0)
        check(#run.shots==1 and run.loadout[2].cd>0,"a cooling slot neither fires nor reserves a target")
        run:Update(0.1,0,0)
        check(#run.shots==2 and gap(angle(run.shots[1]),angle(run.shots[2]))<0.00001,
            "a later ready slot independently selects the current nearest enemy")
        run=volley({2,3,2},{{650,250},{650,380}})
        check(#run.shots==3 and gap(angle(run.shots[1]),angle(run.shots[2]))<0.00001
            and gap(angle(run.shots[1]),angle(run.shots[3]))>0.2,
            "interleaved foreign weapons do not erase a same-kind claim or inherit it")
        run.shots={} run.enemies[1].dead=true
        for _,w in ipairs(run.loadout) do w.cd=0 end
        run:Update(0.001,0,0)
        check(#run.shots==3 and gap(angle(run.shots[1]),angle(run.shots[2]))<0.00001
            and gap(angle(run.shots[1]),angle(run.shots[3]))<0.00001,
            "a dead target leaves no reservation and all weapon kinds focus the survivor")
        run=volley({2,2},{})
        check(#run.shots==0 and run.loadout[1].cd==0 and run.loadout[2].cd==0,
            "an empty battlefield does not burn cooldowns or invent target reservations")
        run:SpawnEnemy("skeleton",650,250,false)
        run.state="paused" local clock=run.runTime
        run:Update(0.2,0,0)
        check(#run.shots==0 and run.runTime==clock,"paused targeting cannot fire or advance the run")
        run.state="playing" run:Update(0.001,0,0)
        check(#run.shots==2,"resuming with a new target releases both ready attacks normally")
        for _,fps in ipairs({15,30,60}) do
            run=volley({2,2},{{650,250}})
            run.shots={} run.runTime=0
            run.loadout[1].cd=0 run.loadout[2].cd=0.1
            run.enemies[1].speed=0 run.enemies[1].hp=1000000000
            local attacks=0 local attack=run.Attack
            run.Attack=function(self,aim,slot) attacks=attacks+1 attack(self,aim,slot) end
            for _=1,fps*2 do run:Update(1/fps,0,0) end
            check(attacks==8,"target allocation preserves staggered automatic attack cadence at "..fps.." FPS")
            print("[ParallelCadence] fps="..fps.." attacks="..attacks)
        end
        print("[ParallelBoundaryChecks] staggered slots, mixed ordering, removed targets, empty/pause/resume and frame rates passed")
        local random,calls=math.random,0
        math.random=function(...) calls=calls+1 return random(...) end
        local claimed={}
        for _=1,10 do local target=run:Nearest(460,claimed) if target then claimed[target]=true end end
        math.random=random
        check(calls==0,"target distribution never consumes combat randomness")
        print("[ParallelTargetChecks] visible same-kind alternatives, reset, focus fallback, mixed weapons and occlusion passed")
    end

    ---@type table
    local g=game()
    killOrdinary(g,8)
    check(g.frenzyCharge==8 and g.burstCount==0 and g.overdriveTime==0,
        "eight kills ready frenzy without automatically triggering it")
    ---@type string[]
    local blockedStates={"paused","shop","evolution","dead"}
    for _,state in ipairs(blockedStates) do
        g.state=state g:Cast("burst")
        check(g.frenzyCharge==8 and g.burstCount==0 and g.overdriveTime==0,
            "burst is blocked outside playing: "..state)
    end
    g.state="playing" g:Cast("burst")
    check(g.frenzyCharge==0 and g.burstCount==1 and close(g.overdriveTime,2) and g.burstRecovery>0,
        "ready playing burst consumes charge and starts exactly two seconds of power")
    local recovery=g.burstRecovery g:Cast("burst")
    check(g.burstCount==1 and g.burstRecovery==recovery,"repeated cast cannot duplicate a burst")
    local unready=game() killOrdinary(unready,7) unready:Cast("burst")
    check(unready.frenzyCharge==7 and unready.burstCount==0,"seven kills cannot trigger burst")
    for _=1,61 do Director.Frame(g,0.034) end
    killOrdinary(g,8) g:Cast("burst")
    check(g.frenzyCharge==8 and g.burstRecovery>0 and g.burstCount==1 and g.overdriveTime==0,
        "a refilled charge cannot bypass the recovery timer")
    for _=1,210 do Director.Frame(g,0.034) end
    g:Cast("burst")
    check(g.burstRecovery>0 and g.burstCount==2 and g.frenzyCharge==0,
        "refilled burst succeeds after the real recovery timer expires")

    -- Spawn the actual timed bounty, kill it, then collect its real drop.
    g=game(2)
    g.waveTime=g.waveDuration-6 Director.Frame(g,0)
    local bounty
    for _,e in ipairs(g.enemies) do if e.bounty then bounty=e break end end
    assert(bounty,"timed bounty fixture was spawned")
    g:Kill(bounty)
    check(g.bountyKills==1 and g.forgeVouchers==0,"bounty death alone does not award a forge voucher")
    local treasure
    for _,drop in ipairs(g.drops) do if drop.treasure then treasure=drop break end end
    assert(treasure,"bounty produces a treasure drop")
    Survival.Pickup(g,treasure)
    check(g.forgeVouchers==1 and treasure.collected,"actual bounty pickup grants one voucher")
    local bank=g.gold
    Survival.Pickup(g,treasure)
    check(g.forgeVouchers==1 and g.gold==bank,
        "repeated pickup cannot duplicate voucher, materials or XP")
    check(not g:ClaimForge() and g.forgeVouchers==1,"claim is blocked during combat without consuming voucher")
    enterShop(g)
    local claimed=g.forgeClaimed bank=g.gold
    check(g:ClaimForge() and g.forgeVouchers==0 and g.forgeClaimed==claimed+1
        and g.gold==bank and g.loadout[1].tier==2,"shop claim grants and fuses the starter without charging gold")
    check(not g:ClaimForge() and g.forgeClaimed==claimed+1,"empty voucher balance cannot repeat shop claim")
    -- A second bona fide treasure pickup supplies the full-inventory fixture.
    g:BeginWave() enterShop(g) g:BeginWave() g.enemies={}
    g.waveTime=g.waveDuration-6 Director.Frame(g,0)
    bounty=nil
    for _,e in ipairs(g.enemies) do if e.bounty then bounty=e break end end
    assert(bounty,"second timed bounty fixture was spawned")
    g:Kill(bounty)
    for _,drop in ipairs(g.drops) do if drop.treasure then Survival.Pickup(g,drop) end end
    enterShop(g)
    g.autoFuse=false
    g.loadout={weapon(1,4),weapon(2,4),weapon(3,4),weapon(1,4),weapon(2,4),weapon(3,4)}
    bank=g.gold claimed=g.forgeClaimed
    check(not g:ClaimForge() and g.forgeVouchers==1 and g.forgeClaimed==claimed
        and #g.loadout==6 and g.gold==bank,"full slots preserve the unclaimed voucher and economy")
    check(g:SellWeapon(6) and g:ClaimForge() and g.forgeVouchers==0 and #g.loadout==6
        and g.loadout[6].kind==g.starter,"retained voucher is claimable after freeing a real slot")

    local function actualTreasure(run)
        run.waveTime=run.waveDuration-6 Director.Frame(run,0)
        local target
        for _,e in ipairs(run.enemies) do if e.bounty then target=e break end end
        assert(target,"forge selection fixture spawns a real bounty")
        run:Kill(target)
        for _,drop in ipairs(run.drops) do if drop.treasure then return drop end end
        error("forge selection fixture has a real treasure drop")
    end
    local chosen=game(1)
    Survival.Pickup(chosen,actualTreasure(chosen))
    enterShop(chosen)
    for _,invalid in ipairs({0,4,1.5,"bow"}) do
        local vouchers,gold,slots,claims=chosen.forgeVouchers,chosen.gold,#chosen.loadout,chosen.forgeClaimed
        check(not chosen:ClaimForge(invalid) and chosen.forgeVouchers==vouchers
            and chosen.gold==gold and #chosen.loadout==slots and chosen.forgeClaimed==claims,
            "invalid forge choice cannot consume voucher or inventory: "..tostring(invalid))
    end
    local choiceGold=chosen.gold
    check(chosen:ClaimForge(2) and chosen.forgeVouchers==0 and chosen.forgeClaimed==1
        and #chosen.loadout==2 and chosen.loadout[2].kind==2 and chosen.gold==choiceGold,
        "sword starter can explicitly choose a free bow from a treasure voucher")

    local unswept=game()
    local abandoned=actualTreasure(unswept)
    local ordinary={kind="material",x=100,y=140,value=5,xp=2,collected=false,treasure=false}
    unswept.drops[#unswept.drops+1]=ordinary
    Survival.EndWave(unswept)
    check(not abandoned.collected and unswept.forgeVouchers==0,
        "wave bell cannot automatically collect an abandoned treasure or grant its voucher")
    check(ordinary.collected and unswept.lastWave.materials==5 and unswept.player.xp==nil,
        "wave bell continues collecting ordinary material rewards without upgrade rewards")

    -- Material collection never opens an attribute reward screen.
    for starter=1,3 do
        g=game(starter) g.player.x=400 g.player.y=250
        Survival.Pickup(g,{kind="material",value=1,xp=100000,collected=false})
        check(g.state=="playing" and g.pendingLevels==nil,"XP never interrupts combat with a contract screen")
        enterShop(g)
        check(g.state=="shop" and g.pendingLevels==nil,"wave completion returns directly to shop without attribute choices")
        for kind=1,3 do
            g.shots={} g.melee={} g.enemies={}
            local w=weapon(kind,1)
            g:Attack(0,w)
            check(#g.shots==(kind==1 and 0 or 1),"ordinary attacks have no removed contract extra projectiles")
            check(close(g:WeaponStats(w).targetRange,Dungeon.Weapons[kind].range),
                "weapon targeting uses its actual range")
        end
    end

    local function hunterFixture(turn)
        local run=game()
        local p=run.player
        p.x=400 p.y=250 p.vx=100 p.vy=0 p.invuln=0
        local hunter=run:SpawnEnemy("hunter",250,250,false)
        hunter.bossCd=0
        run:UpdateEnemy(hunter,0.02)
        check(hunter.windup>0 and close(hunter.chargeX,1) and close(hunter.chargeY,0),
            "hunter shows a locked direction before the charge")
        local dx,dy=hunter.chargeX,hunter.chargeY
        local hx,hy=hunter.x,hunter.y
        if turn then run:Move(p,0,110) end
        run:UpdateEnemy(hunter,0.02)
        check(close(hunter.chargeX,dx) and close(hunter.chargeY,dy)
            and close(hunter.x,hx) and close(hunter.y,hy),
            "warning remains stationary and does not retarget a moved player")
        for _=1,60 do run:UpdateEnemy(hunter,0.02) end
        check(close(hunter.chargeX,dx) and close(hunter.chargeY,dy),
            "hunter preserves the visible direction throughout its charge")
        return run
    end
    local turned=hunterFixture(true)
    local straight=hunterFixture(false)
    check(turned.player.hp==turned.player.maxHp,"turning away from the locked lane avoids hunter damage")
    check(straight.player.hp<straight.player.maxHp,"staying in the locked lane takes real hunter contact damage")

    -- Additional regressions 196-200: routine-drop pressure must not bypass
    -- physical collection of a treasure or healing pickup.
    local capped=game()
    capped.player.hp=capped.player.maxHp-30
    local protectedTreasure=actualTreasure(capped)
    local protectedHeal={kind="heal",x=100,y=150,value=0,xp=0,collected=false}
    capped.drops[#capped.drops+1]=protectedHeal
    local hpBefore=capped.player.hp
    killOrdinary(capped,105)
    check(not protectedTreasure.collected and capped.forgeVouchers==0,
        "drop pressure cannot remotely collect the oldest treasure or award its voucher")
    check(not protectedHeal.collected and capped.player.hp==hpBefore,
        "drop pressure cannot remotely drink a healing pickup")
    check(capped.earnedGold>0 and capped.player.xp==nil,
        "ordinary material overflow credits money without restoring removed XP")
    check(#capped.drops<=100,"routine material overflow keeps the drop budget bounded")
    local protectedOnly=game()
    local extraTreasure=actualTreasure(protectedOnly)
    protectedOnly.drops={extraTreasure}
    for i=1,101 do
        protectedOnly.drops[#protectedOnly.drops+1]={kind="heal",x=100+i,y=150,value=0,xp=0,collected=false}
    end
    killOrdinary(protectedOnly,1)
    local onlyProtected=true
    for _,drop in ipairs(protectedOnly.drops) do
        if drop.collected or (drop.kind=="material" and not drop.treasure) then onlyProtected=false end
    end
    check(#protectedOnly.drops>=102 and onlyProtected and protectedOnly.forgeVouchers==0,
        "protected-only overflow preserves special rewards instead of silently collecting them")

    -- Additional regressions 201-205: the telegraphed diagonal hits a real side
    -- pillar. Damage kicks and a nearby enemy cannot bend that locked route.
    local lane=game()
    lane.loadout={} lane.spawnTimer=999 lane.bountySpawned=true lane.formationBeat=2
    lane.player.x=400 lane.player.y=390 lane.player.vx=0 lane.player.vy=0 lane.player.invuln=0
    local charger=lane:SpawnEnemy("hunter",100,210,false)
    charger.bossCd=0
    lane:UpdateEnemy(charger,0.02)
    local originX,originY=charger.x,charger.y
    local directionX,directionY=charger.chargeX,charger.chargeY
    local reach=235.2
    local wall=lane:WallFraction(originX,originY,
        originX+directionX*reach,originY+directionY*reach,charger.r)
    assert(charger.windup>0 and wall>0 and wall<1,"hunter regression lane intersects the real pillar")
    local expectedX,expectedY=originX+directionX*reach*wall,originY+directionY*reach*wall
    charger.kickX=700 charger.kickY=-600
    lane:UpdateEnemy(charger,0.02)
    check(close(charger.x,originX) and close(charger.y,originY)
        and charger.kickX==0 and charger.kickY==0,
        "hunter warning ignores incoming kicks and keeps its telegraphed origin")
    local crowd=lane:SpawnEnemy("skeleton",charger.x+1,charger.y,false)
    crowd.speed=0 crowd.attackCd=999
    lane:Update(0.02,0,0)
    check(close(charger.x,originX) and close(charger.y,originY),
        "real post-AI crowd separation cannot push the warning off its fixed lane")
    local sawCharge,stopped,onLane=false,false,true
    for _=1,100 do
        local locked=charger.windup>0 or charger.charge>0
        charger.kickX=700 charger.kickY=-600
        crowd.x=charger.x+1 crowd.y=charger.y
        lane:Update(0.02,0,0)
        local cross=(charger.x-originX)*directionY-(charger.y-originY)*directionX
        if locked and math.abs(cross)>0.0001 then onLane=false end
        if charger.charge>0 then sawCharge=true end
        if sawCharge and charger.windup<=0 and charger.charge<=0 then stopped=true break end
    end
    check(sawCharge and onLane,"hunter charge stays on the telegraphed line under kicks and crowd overlap")
    check(stopped and close(charger.x,expectedX) and close(charger.y,expectedY),
        "hunter charge stops at the exact previewed pillar endpoint instead of sliding around it")
    check(not lane:HitsWall(charger.x,charger.y,charger.r) and lane.player.hp==lane.player.maxHp,
        "stopped hunter neither penetrates the pillar nor damages the player sheltered behind it")

    -- Report the important tradeoff that panel DPS alone cannot answer. These
    -- are fixed-target measurements: real attack / sword sweep / projectile
    -- collisions, no crits, no enemy movement or newly spawned reinforcements.
    -- Neither build is asserted to clear faster; the measured difference is
    -- evidence to inspect when deciding how fusion should feel.
    for kind=1,3 do
        for _,scenario in ipairs({"crowd","thick"}) do
            for _,fused in ipairs({false,true}) do
                local run=game(kind)
                run.player.x=400 run.player.y=300 run.player.crit=0
                run.loadout=fused and {weapon(kind,2)} or {weapon(kind,1),weapon(kind,1)}
                local targetCount=0
                if scenario=="crowd" then
                    for _,x in ipairs({465,490,510}) do
                        for _,y in ipairs({258,286,314,342}) do
                            run:SpawnEnemy("bat",x,y,false) targetCount=targetCount+1
                        end
                    end
                else run:SpawnEnemy("boss",475,300,false) targetCount=1 end
                local frames,elapsed=0,0
                local dt=0.034
                while run.kills<targetCount and frames<1000 do
                    run.time=run.time+dt
                    for _,w in ipairs(run.loadout) do
                        w.cd=math.max(0,w.cd-dt)
                        if w.cd<=0 then
                            local target=run:Nearest(run:WeaponStats(w).targetRange)
                            if target then run:Attack(math.atan(target.y-run.player.y,target.x-run.player.x),w) end
                        end
                    end
                    Feel.UpdateSwords(run,dt) run:UpdateShots(dt)
                    frames=frames+1 elapsed=elapsed+dt
                end
                print("[EngagementFusion] "..cjson.encode({kind=kind,scenario=scenario,
                    loadout=fused and "II" or "I+I",clearTime=run.kills==targetCount and elapsed or -1,
                    kills=run.kills,targetCount=targetCount,frames=frames,theoreticalDps=totalDps(run)}))
            end
        end
    end

    local function advance(candidate,seconds)
        while seconds>0.000001 do
            local dt=math.min(0.034,seconds)
            Trials.Frame(candidate,dt)
            seconds=seconds-dt
        end
    end
    local function challengeGame(wave)
        local candidate=game(1)
        candidate.wave=wave or 3
        candidate.waveDuration=Survival.Durations[candidate.wave]
        candidate.waveTime=candidate.waveDuration
        candidate.spawnTimer=999
        Trials.BeginWave(candidate)
        candidate.weaponEvolutions[1]=true
        candidate.recipeUnlocks={{kind=1}}
        if candidate.wave%2==0 then
            candidate.waveTime=candidate.waveDuration-4
            Trials.Frame(candidate,0)
            candidate.enemies={}
            candidate.player.x=candidate.trial.x candidate.player.y=candidate.trial.y
            advance(candidate,2.61)
        else
            assert(Trials.CompletedBounty(candidate,{treasure=true,collected=true,
                x=candidate.player.x,y=candidate.player.y}))
        end
        return candidate
    end
    g=challengeGame(3)
    check(Trials.CanChallenge(g),"an evolved build can choose guards at its completed objective")
    local initialGold,initialIncome=g.gold,g.waveIncome
    local remainingTime=g.waveTime
    check(g:RequestChallenge() and not g:RequestChallenge(),"one deliberate challenge request creates one group")
    local challenge=g.trial.challenge
    check(#challenge.enemies==3 and g.challengeAttempts==1 and g.waveTime==remainingTime,
        "the three-guard encounter uses the existing wave clock")
    for i,enemy in ipairs(challenge.enemies) do
        check(enemy.challengeGuard and enemy.born==-0.25 and not g:HitsWall(enemy.x,enemy.y,enemy.r)
            and (enemy.x-g.player.x)^2+(enemy.y-g.player.y)^2>=155^2,
            "marked guards enter at a safe distance with the normal warning")
        for j=1,i-1 do
            local other=challenge.enemies[j]
            check((enemy.x-other.x)^2+(enemy.y-other.y)^2>=(enemy.r+other.r)^2,
                "guard spawn circles do not overlap")
        end
        local health=enemy.hp
        g:DamageEnemy(enemy,health+100,false)
        check(enemy.hp==health,"guard warnings retain spawn invulnerability")
        enemy.born=0.5
    end
    g:DamageEnemy(challenge.enemies[1],10000,false)
    Trials.Frame(g,0)
    check(challenge.remaining==2 and g.gold==initialGold,"partial completion pays no bonus")
    for i=2,3 do g:DamageEnemy(challenge.enemies[i],10000,false) end
    Trials.Frame(g,0)
    check(challenge.state=="won" and g.challengeWins==1 and g.challengeGold==14
        and g.gold==initialGold+14 and g.waveIncome==initialIncome+14,
        "clearing actual guard enemies adds one bonus to wallet and wave income")
    Trials.Frame(g,0)
    check(g.gold==initialGold+14 and g.challengeWins==1 and Trials.CanExit(g),
        "the bonus cannot repeat and the existing exit remains usable")
    check(g.save.journal.feats.guard and g.saveDirty and #g.journalNewGoals==1,
        "clearing the real guard group records its mastery marker immediately, once")
    g=challengeGame(5)
    check(g:RequestChallenge() and g:RequestExit(),"a player can leave while guards are alive")
    advance(g,0.61)
    check(g.waveTime==0 and g.challengeWins==0 and g.challengeGold==0,
        "leaving early preserves prior rewards and leaves the guard bonus unearned")
    for _,enemy in ipairs(g.trial.challenge.enemies) do enemy.dead=true end
    Trials.Frame(g,0)
    check(g.challengeGold==0,"an ended wave cannot pay a late guard reward")
    g=challengeGame(3)
    g.waveTime=9.99
    check(not g:RequestChallenge(),"late arrivals cannot start a ten-second encounter")
    g.waveTime=30
    for _,state in ipairs({"shop","paused","dead","win"}) do
        g.state=state
        check(not g:RequestChallenge(),"guard requests require active combat: "..state)
    end
    g.state="playing" g.recipeUnlocks={}
    check(not g:RequestChallenge(),"guard choices wait for the run's core to form")
    for _,wave in ipairs({1,2,8}) do
        g=challengeGame(wave==8 and 7 or wave)
        g.wave=wave
        check(not g:RequestChallenge(),"opening and final waves keep their existing encounter scope")
    end
    g=challengeGame(3)
    for _=1,62 do g:SpawnEnemy("skeleton",80,130,false) end
    check(not g:RequestChallenge() and #g.enemies==62 and not g.trial.challenge
        and g.challengeAttempts==0,"a full arena rejects the entire group without a partial spawn")
    g=challengeGame(3)
    local hitsWall=g.HitsWall
    g.HitsWall=function() return true end
    check(not g:RequestChallenge() and #g.enemies==0 and not g.trial.challenge,
        "an obstructed arena rejects the group without consuming the opportunity")
    g.HitsWall=hitsWall
    check(g:RequestChallenge(),"a rejected spawn can be retried after space becomes available")
    g=challengeGame(3)
    for _=1,3 do g:SpawnEnemy("hunter",80,130,false) end
    for _=1,58 do g:SpawnEnemy("skeleton",80,130,false) end
    check(g:RequestChallenge() and #g.enemies==64,"an accepted group fits the exact remaining enemy budget")
    local hunters=0
    for _,enemy in ipairs(g.enemies) do if enemy.kind=="hunter" then hunters=hunters+1 end end
    check(hunters==3,"the guard group respects the existing hunter budget")
    local previousGold=g.gold
    for _,enemy in ipairs(g.trial.challenge.enemies) do enemy.dead=true end
    g.state="paused" Trials.Frame(g,0.034)
    check(g.gold==previousGold and g.challengeWins==0,"pausing freezes guard reward settlement")
    g.state="playing" Trials.Frame(g,0)
    check(g.gold==previousGold+14 and g.challengeWins==1,"resuming settles a completed group once")
    g.wave=4 Trials.BeginWave(g)
    check(not g.trial.challenge and g.challengeWins==1,"the next wave resets the group and preserves run totals")
    for _,position in ipairs({{480,380},{80,130},{880,500},{160,312},{690,312},{480,115}}) do
        g=challengeGame(3)
        g.player.x=position[1] g.player.y=position[2]
        g.trial.exit.x=g.player.x g.trial.exit.y=g.player.y
        check(g:RequestChallenge(),"guard groups can enter near arena and pillar edges")
        for _,enemy in ipairs(g.trial.challenge.enemies) do
            check(not g:HitsWall(enemy.x,enemy.y,enemy.r),"edge guard spawns stay outside walls")
        end
    end
    g:Start()
    check(g.challengeAttempts==0 and g.challengeWins==0 and g.challengeGold==0,
        "a new run clears guard attempts and bonus totals")
    local Content=require "RunContent"
    for _,case in ipairs({{3,"rush","zombie,hunter,bat"},{4,"ranged","mage,skeleton,bat"},
        {5,"armored","zombie,zombie,skeleton"},{6,"ranged","mage,skeleton,bat"},{7,"rush","zombie,hunter,bat"}}) do
        g=challengeGame(case[1])
        local wallet,income,clock,vouchers,hp=g.gold,g.waveIncome,g.waveTime,g.forgeVouchers,g.player.hp
        local seed=20261111+case[1]
        math.randomseed(seed) local expected=math.random()
        math.randomseed(seed)
        local preview
        for _=1,20 do preview=Trials.ChallengeProfile(g) Trials.Status(g,true) end
        check(math.random()==expected and #g.enemies==0 and g.gold==wallet and g.waveTime==clock,
            "repeated encounter previews do not consume randomness, spawn enemies or change the run")
        check(preview.id==case[2] and Trials.Status(g,true):find(preview.name,1,true)
            and Trials.Status(g):find(preview.name,1,true),"the actual guard type is disclosed before accepting")
        check(type(preview.hint)=="string" and #preview.hint>0
            and Trials.Status(g,true):find(preview.hint,1,true) and Trials.Status(g):find(preview.hint,1,true),
            "the displayed advice belongs to the group that will actually spawn")
        check(g:RequestChallenge(),"each scheduled guard profile can be accepted at its real completed objective")
        local encounter=g.trial.challenge
        local kinds={}
        for _,enemy in ipairs(encounter.enemies) do
            kinds[#kinds+1]=enemy.kind
            check(enemy.born==-0.25 and not g:HitsWall(enemy.x,enemy.y,enemy.r),
                "every new guard composition retains its warning and collision-safe spawn")
        end
        check(table.concat(kinds,",")==case[3] and encounter.profileId==preview.id and encounter.name==preview.name,
            "accepting spawns the promised enemy composition and stores its identity")
        check(g.waveTime==clock and g.gold==wallet and g.player.hp==hp and g.forgeVouchers==vouchers,
            "accepting an encounter adds neither time, free rewards, healing nor vouchers")
        for _,enemy in ipairs(encounter.enemies) do enemy.born=0.5 g:DamageEnemy(enemy,enemy.hp+100,false) end
        Trials.Frame(g,0) Trials.Frame(g,0)
        check(encounter.state=="won" and g.challengeWins==1 and g.challengeGold==8+case[1]*2
            and g.gold==wallet+encounter.reward and g.waveIncome==income+encounter.reward,
            "every real guard group grants the existing material reward exactly once")
        check(g:RequestExit(),"the existing exit remains selectable after each encounter variant")
        print("[GuardProfile] wave="..case[1].." profile="..encounter.profileId.." kinds="..table.concat(kinds,",")
            .." reward="..encounter.reward)
    end
    for _,case in ipairs({{3,"hunter"},{4,"mage"}}) do
        g=challengeGame(case[1])
        local cap=Content.SpecialCap(g.wave)
        for _=1,cap do g:SpawnEnemy(case[2],80,130,false) end
        local preview=Trials.ChallengeProfile(g)
        check(preview.id=="encirclement" and preview.name=="围堵"
            and Trials.Status(g,true):find("围堵",1,true),"a capped special guard is truthfully previewed as its fallback group")
        check(preview.hint~=(case[2]=="hunter" and Content.GuardDecks.rush.hint or Content.GuardDecks.ranged.hint)
            and Trials.Status(g,true):find(preview.hint,1,true),"fallback advice does not warn about an absent special enemy")
        check(g:RequestChallenge() and g.trial.challenge.name==preview.name,
            "the advertised fallback group can be accepted")
        local specials=0
        for _,enemy in ipairs(g.enemies) do if not enemy.dead and enemy.kind==case[2] then specials=specials+1 end end
        check(specials==cap and #g.trial.challenge.enemies==3,"fallback guards respect each special-type limit")
    end
    check(Content.GuardDecks.rush.kinds[2]=="hunter" and Content.GuardDecks.ranged.kinds[1]=="mage",
        "special substitutions do not mutate the shared encounter catalog")
    print("[GuardProfileChecks] five scheduled groups, truthful previews, special caps, real rewards and exits passed")
    print("[GuardChallengeChecks] "..checks.." total objective and guard checks passed")

    do
        local function riskShop(wave)
            local g=game()
            g.wave=wave or 2 g.waveTime=0.001
            g:Update(0.02,0,0)
            check(g.state=="shop","risk fixture reaches a real wave-end shop")
            return g
        end
        for wave=1,7 do
            local g=riskShop(wave)
            check(Trials.CanPlanRisk(g)==(wave>=2 and wave<=6),"risk is offered only before waves 3–7")
        end
        for _,state in ipairs({"title","playing","paused","win","dead"}) do
            local g=riskShop() g.state=state
            local revision=g.shopRevision
            check(not g:ToggleWaveRisk() and g.shopRevision==revision,"risk selection rejects other states without changes")
        end
        local g=riskShop()
        local wallet,potions,hp,offer=g.gold,g.player.potions,g.player.hp,g.shop[1]
        math.randomseed(20261111) local expected=math.random()
        math.randomseed(20261111)
        check(g:ToggleWaveRisk() and g.riskPlanned and not g.riskUsed,"selection reserves the next wave without consuming the run allowance")
        check(g.gold==wallet and g.player.potions==potions and g.player.hp==hp and g.shop[1]==offer,
            "planning changes no materials, health, potions or shop offers")
        check(g:ToggleWaveRisk() and not g.riskPlanned,"the choice can be cancelled before combat")
        check(math.random()==expected,"risk planning and cancellation consume no random values")
        g.player.potions=0
        check(not g:ToggleWaveRisk(),"an empty potion inventory cannot accept a cost-free risk")
        g.player.potions=1 g:ToggleWaveRisk() g.player.potions=0
        check(g:ToggleWaveRisk() and not g.riskPlanned,"a pending choice can still be cancelled if eligibility changes")
        g.player.potions=1 g:ToggleWaveRisk() g.player.potions=0
        check(g:BeginWave() and not g.riskUsed and not g:RiskBlocksPotion(),"lost eligibility at the start cancels rather than consuming the allowance")

        g=riskShop() g:ToggleWaveRisk()
        check(g:BeginWave() and g.riskUsed and g.riskActiveWave==3,"only the real next-wave transition commits the risk")
        local active=g.riskActiveWave
        check(not g:BeginWave() and g.riskActiveWave==active,"a duplicate next-wave action cannot recommit or skip the risk")
        Trials.BeginRisk(g)
        check(g.riskActiveWave==3,"repeated risk initialization keeps the active restriction")
        g.player.hp=10 potions=g.player.potions
        g:Cast("potion")
        check(g.player.hp==10 and g.player.potions==potions,"the real potion action cannot heal or consume a bottle during the risk")
        g:Cast("dash")
        check(g.player.dashCd>0,"other survival actions remain available")
        g.gold=19 g.drops={{kind="material",value=4,x=500,y=400,collected=false}}
        g.enemies={} g.spawnTimer=999 g.bountySpawned=true g.formationBeat=2
        g.waveTime=0.001 g:Update(0.02,0,0)
        check(g.state=="shop" and g.gold==53 and g.riskGold==20,
            "full survival pays sweep 4, interest 2, harvest 8, then risk 20")
        check(g.lastWave.interest==2 and g.lastWave.riskReward==20 and g.riskOutcome.state=="won",
            "risk reward does not inflate the same wave's interest and has an explicit receipt")
        check((Trials.RiskReceipt(g) or ""):find("额外 +20 材料已结算",1,true),"the successful receipt describes materials already paid")
        wallet=g.gold Survival.EndWave(g) Trials.ResolveRisk(g)
        check(g.gold==wallet and g.riskGold==20,"repeated wave settlement cannot duplicate the risk reward")
        check(not g:ToggleWaveRisk(),"one completed risk consumes the run's only allowance")
        g:BeginWave() g.player.hp=10 g:Cast("potion")
        check(g.player.hp>10 and g.player.potions==potions-1 and not g:RiskBlocksPotion(),
            "the next wave restores potion use without deleting the saved bottles")

        g=riskShop() g:ToggleWaveRisk() g:BeginWave()
        g.trial.state="won" g.trial.exit={x=g.player.x,y=g.player.y,r=30,departing=false,used=false,progress=0}
        check(g:RequestExit(),"the risk keeps early evacuation available")
        g.enemies={} g.spawnTimer=999 g.bountySpawned=true g.formationBeat=2
        for _=1,20 do g:Update(0.034,0,0) end
        check(g.state=="shop" and g.riskUsed and g.riskGold==0 and g.lastWave.riskReward==0
            and g.riskOutcome.state=="left","actual evacuation consumes the choice but awards no risk materials")
        check((Trials.RiskReceipt(g) or ""):find("已撤离 · 未领奖",1,true),"evacuation has a distinct no-reward receipt")
        check(not g:RiskBlocksPotion() and g.player.potions==2,"leaving removes the restriction and preserves inventory")

        g=riskShop() g:ToggleWaveRisk() g:BeginWave()
        wallet=g.gold g.player.invuln=0 g:Hurt(10000,"mage_hazard")
        check(g.state=="dead" and g.riskGold==0 and g.gold==wallet and not g.riskActiveWave,
            "death ends the risk without rewards or a lingering restriction")
        check((Trials.RiskReceipt(g) or ""):find("未完成 · 未领奖",1,true),"death reports the uncompleted risk without claiming an award")
        g:Start()
        check(not g.riskUsed and not g.riskPlanned and not g.riskActiveWave and g.riskGold==0,
            "a real new run resets the optional risk")
        check(not Trials.RiskReceipt(g),"a new run cannot display the previous risk receipt")
        g=riskShop() g:ToggleWaveRisk() g:Finish(false)
        check(not g.riskPlanned and not g.riskActiveWave and g.riskGold==0,"ending a shop run clears an uncommitted choice")
        check(not Trials.RiskReceipt(g),"a cancelled uncommitted choice creates no failure receipt")
        g=riskShop() g:ToggleWaveRisk() g:BeginWave()
        wallet=g.gold g:Finish(false)
        check(g.riskUsed and not g.riskActiveWave and g.gold==wallet and g.riskGold==0
            and (Trials.RiskReceipt(g) or ""):find("未完成 · 未领奖",1,true),
            "voluntarily ending an active risk cannot claim a survival reward")
        local previewChecks=checks
        for role=1,4 do
            for _,ratio in ipairs({0.01,0.2,0.95,1}) do
                local sample=game(1,role)
                sample.wave=2 sample.waveTime=0.001 sample:Update(0.02,0,0)
                sample.player.hp=sample.player.maxHp*ratio
                local before=sample.player.hp
                local forecast=Survival.StartingHealth(sample)
                check(sample.player.hp==before,"reading the opening health preview never applies the heal")
                sample:BeginWave()
                check(math.abs(sample.player.hp-forecast)<0.000001,
                    "the preview equals the actual opening health for each role and health boundary")
            end
        end
        g=riskShop() g.player.hp=10 g.gold=100
        local offerItems={}
        for _,item in ipairs(Survival.Items) do offerItems[item.name]=item end
        local forecast=Survival.StartingHealth(g)
        local bottles=g.player.potions
        ---@type table[]
        g.shop={{type="item",item=offerItems["急救包"],cost=14,sold=false}}
        check(g:BuyShop(1) and g.player.potions==bottles+1 and Survival.StartingHealth(g)>forecast,
            "a real healing and potion purchase changes the decision's supplies")
        ---@type table[]
        g.shop={{type="item",item=offerItems["玻璃之心"],cost=24,sold=false}}
        check(g:BuyShop(1),"the real max-health tradeoff remains affordable")
        forecast=Survival.StartingHealth(g)
        g:BeginWave()
        check(math.abs(g.player.hp-forecast)<0.000001,"a max-health purchase is included in the actual opening heal")
        g=riskShop() g.player.hp=10
        math.randomseed(20261112) local nextRandom=math.random()
        math.randomseed(20261112)
        for _=1,20 do Survival.StartingHealth(g) end
        check(g.player.hp==10 and math.random()==nextRandom,"repeated previews neither heal nor advance encounter randomness")
        print("[RiskSupplyChecks] "..(checks-previewChecks).." opening-health, real purchase and read-only preview checks passed")
        -- Real guard kills at the wave boundary must settle before interest,
        -- with independent survival-risk rewards and no late terminal payout.
        local guardChecks=checks
        local function guardWave(risk)
            local run=riskShop()
            run.loadout[1].tier=2 run.items={run:RecipeStatus(1).item} run.forgeVouchers=1
            check(run:EvolveWeapon(1),"guard boundary fixture earns a real weapon core")
            if risk then check(run:ToggleWaveRisk(),"guard fixture accepts the optional risk") end
            check(run:BeginWave(),"guard fixture starts the actual next wave")
            run.enemies={} run.spawnTimer=999 run.bountySpawned=true run.formationBeat=2
            Survival.Pickup(run,{kind="material",value=10,x=run.player.x,y=run.player.y,treasure=true})
            check(run:RequestChallenge(),"guard fixture accepts the actual completed-objective challenge")
            local spots={{540,312},{540,370},{480,440}}
            for i,enemy in ipairs(run.trial.challenge.enemies) do
                enemy.x=spots[i][1] enemy.y=spots[i][2] enemy.born=0.5 enemy.hp=1
            end
            return run
        end
        for _,risk in ipairs({false,true}) do
            for _,remaining in ipairs({0.001,0.1}) do
                local run=guardWave(risk)
                run.waveTime=remaining
                local before=run.gold
                run:Cast("whirl")
                check(run.trial.challenge.state=="won" and run.challengeWins==1
                    and run.challengeGold==14 and run.gold==before+14,
                    "the actual final guard kill pays immediately even just before the bell")
                local paid=run.gold
                check(Trials.SettleChallenge(run)==0 and run.gold==paid,
                    "repeated guard closure never duplicates the award")
                run:Update(0.02,0,0)
                if run.state=="playing" then run.waveTime=0.001 run:Update(0.02,0,0) end
                check(run.state=="shop" and run.lastWave.interest==3 and run.gold==(risk and 66 or 46)
                    and run.riskGold==(risk and 20 or 0),
                    "guard income enters interest before the independent survival-risk award")
                paid=run.gold
                Survival.EndWave(run) Trials.Frame(run,0) Trials.SettleChallenge(run)
                check(run.gold==paid and run.challengeWins==1,"repeated wave-end calls cannot repay guards")
            end
        end
        local run=guardWave(true)
        run:Cast("whirl")
        local paid=run.gold
        run.player.invuln=0 run:Hurt(10000,"mage_hazard")
        check(run.state=="dead" and run.challengeGold==14 and run.gold==paid and run.riskGold==0,
            "death preserves a guard reward already earned without granting survival-risk income")
        Trials.SettleChallenge(run)
        check(run.gold==paid,"terminal settlement cannot pay the completed guard group again")
        for _,ending in ipairs({"dead","exit"}) do
            run=guardWave(true)
            if ending=="dead" then
                run.player.invuln=0 run:Hurt(10000,"mage_hazard")
            else
                check(run:RequestExit(),"an incomplete guard group does not prevent evacuation")
                advance(run,0.61) Survival.EndWave(run)
            end
            paid=run.gold
            for _,enemy in ipairs(run.trial.challenge.enemies) do run:Kill(enemy) end
            Trials.SettleChallenge(run)
            check(run.gold==paid and run.challengeGold==0 and run.riskGold==0,
                "late kills after death or actual evacuation cannot earn guard or risk materials")
        end
        run=guardWave(true)
        run.waveTime=0.001 run:Update(0.02,0,0)
        check(run.state=="shop" and run.challengeGold==0 and run.riskGold==20,
            "full survival still earns the risk award when the optional guards remain alive")
        print("[GuardDeadlineChecks] "..(checks-guardChecks).." real-kill, interest, risk, death, exit and duplicate checks passed")
        print("[WaveRiskChecks] eligibility, cancellation, real potion gate, survival payout, evacuation, death and reset passed")
        if DungeonApp.ui and DungeonApp.game then
            -- Native widget callbacks only. No layout measurements, rendering
            -- comparisons, screenshots or device-size assertions belong here.
            local live,hud=DungeonApp.game,DungeonApp.ui
            live:Start() live.wave=2 live.waveTime=0.001 live:Update(0.02,0,0)
            hud:Update()
            local choice=hud.root:FindById("wave-risk")
            check(choice and not choice.props.disabled,"the eligible shop builds the real risk action")
            local Theme=require "DungeonTheme"
            live.player.hp=1 live.player.potions=0 live.gold=100 live.shopRevision=live.shopRevision+1
            hud:Update()
            local supplies=hud.root:FindById("wave-risk-supplies")
            check(supplies and supplies.props.text:find("药水 0 瓶",1,true)
                and supplies.props.fontColor[1]==Theme.C.red[1] and hud.root:FindById("wave-risk").props.disabled,
                "the low-health empty-inventory shop explains the risk before allowing selection")
            local aid
            for _,item in ipairs(Survival.Items) do if item.name=="急救包" then aid=item break end end
            ---@type table[]
            live.shop={{type="item",item=aid,cost=14,sold=false}}
            live.shopRevision=live.shopRevision+1 hud:Update()
            hud.root:FindById("buy-1").props.onClick() hud:Update()
            local expectedHp=math.ceil(Survival.StartingHealth(live))
            supplies=hud.root:FindById("wave-risk-supplies")
            check(supplies.props.text:find("开战生命 "..expectedHp,1,true)
                and supplies.props.text:find("药水 1 瓶",1,true) and not hud.root:FindById("wave-risk").props.disabled,
                "the actual purchase refreshes the opening health, bottle count and risk availability")
            choice=hud.root:FindById("wave-risk")
            choice.props.onClick() hud:Update()
            check(live.riskPlanned and hud.root:FindById("wave-risk").props.text=="取消下波禁药",
                "the real shop action updates its pending state")
            hud.root:FindById("wave-risk").props.onClick() hud:Update()
            check(not live.riskPlanned,"the actual cancel action clears the choice")
            hud.root:FindById("wave-risk").props.onClick() hud:Update()
            hud.root:FindById("next-wave").props.onClick() hud:Update()
            check(live:RiskBlocksPotion() and hud.skillButtons.potion.props.disabled
                and hud.skillButtons.potion.props.text=="本波禁药","the normal next-wave action updates the existing potion control")
            live.player.hp=10 local bottles=live.player.potions live:Cast("potion")
            check(live.player.hp==10 and live.player.potions==bottles,"keyboard and button actions share the same potion gate")
            live.enemies={} live.spawnTimer=999 live.bountySpawned=true live.formationBeat=2
            live.waveTime=0.001 live:Update(0.02,0,0) hud:Update()
            check(live.riskGold==20 and not live:RiskBlocksPotion() and not hud.root:FindById("wave-risk"),
                "the completed shop shows no second risk action")
            check(hud.root:FindById("wave-risk-result").props.text:find("已结算",1,true),
                "the actual wave-end shop shows the paid reward receipt")
            local paidGold=live.gold
            live:Finish(false) hud:Update()
            check(hud.root:FindById("wave-risk-result").props.text:find("额外 +20",1,true) and live.gold==paidGold,
                "later settlement retains the completed risk and never pays it again")
            live:Start() hud:Update()
            check(not live.riskUsed and not hud.root:FindById("wave-risk"),"ordinary restart returns to the first shop's original scope")
            check(not hud.root:FindById("wave-risk-result"),"restart removes the previous result receipt")
            live.wave=2 live.waveTime=0.001 live:Update(0.02,0,0) hud:Update()
            hud.root:FindById("wave-risk").props.onClick() hud:Update()
            hud.root:FindById("next-wave").props.onClick() hud:Update()
            live.player.invuln=0 live:Hurt(10000,"mage_hazard") hud:Update()
            check(live.state=="dead" and live.riskGold==0
                and hud.root:FindById("wave-risk-result").props.text:find("未完成 · 未领奖",1,true),
                "a real lethal hit produces the actual uncompleted-risk result without rewards")
            live:Start() hud:Update()
            print("[WaveRiskBindings] real plan/cancel/next-wave/potion/result/restart callbacks passed; no layout checks")
        end
    end
    print("[EngagementRules] "..checks.." mechanism checks passed")
end

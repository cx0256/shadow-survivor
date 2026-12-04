-- 2.0 Gameplay Refactor acceptance suite:
-- Soul Leveling, 9 Keystone Blessings, Sanctuary Meta-Upgrades, Dual-Core Evolution,
-- Elite Affixes (swift/molten/warded), Two-Phase Boss, Overdrive 2.0, Kill Streaks, and UI/NVG render.
require "main"
local UI=require "urhox-libs/UI"
local Dungeon=require "Dungeon"
local Survival=require "Survival"
local Feel=require "CombatFeel"
local Soul=require "SoulBlessings"
local CloudSync=require "CloudSync"
local DailyTrial=require "DailyTrial"

DungeonApp.onReady=function()
    DungeonApp.testing=true
    local checks=0
    local function check(ok,msg) assert(ok,msg) checks=checks+1 end

    -- 1. Wave 1 Skeleton 1-hit breakpoint & Soul Level-Up shockwave
    do
        local g=Dungeon.New({})
        g:SetWeapon(1)
        g:Start()
        g.enemies={} g.spawnTimer=999 g.bountySpawned=true g.formationBeat=2
        g.player.crit=0 g.player.x=480 g.player.y=320
        local skel=g:SpawnEnemy("skeleton",540,320,false)
        check(skel.maxHp==19,"Wave 1 skeleton HP tuned below 20 sword damage")
        g:Attack(0,g.loadout[1])
        for _=1,28 do Feel.UpdateSwords(g,0.01) end
        check(skel.dead,"Wave 1 starter sword one-shots ordinary skeleton")

        -- Soul Level-Up mid-wave shockwave + perkPoint
        local bystander=g:SpawnEnemy("zombie",530,320,false)
        local hpBefore=bystander.hp
        local lvled=Soul.GainXp(g,20)
        check(lvled==1 and g.level==2 and g.perkPoints==1,"Soul level-up advances level and banks 1 perkPoint")
        check(bystander.hp<hpBefore,"Soul level-up shockwave damages nearby enemies")
    end

    -- 2. 3-Pick Keystone Blessing draft + All 9 Keystone Blessings combat verification
    do
        local g=Dungeon.New({})
        g:Start()
        g.enemies={} g.spawnTimer=999
        Soul.GainXp(g,60)
        check(g.perkPoints>=2 and #g.perkChoices==3,"leveling populates 3 distinct blessing choices")
        check(g.perkChoices[1]~=g.perkChoices[2] and g.perkChoices[2]~=g.perkChoices[3],"blessing choices have no duplicates")
        Survival.EndWave(g)
        check(g.state=="shop","wave end enters shop with pending perkPoints")
        local pickedId=g.perkChoices[1]
        local okPick=g:ChoosePerk(1)
        check(okPick and Soul.Rank(g,pickedId)==1,"ChoosePerk unlocks rank 1 of selected blessing")

        -- Verify chain_lightning
        local run=Dungeon.New({}) run:Start() run.enemies={} run.spawnTimer=999
        run.perks.chain_lightning=2
        local e1=run:SpawnEnemy("zombie",480,260,false)
        local e2=run:SpawnEnemy("zombie",540,260,false)
        local e3=run:SpawnEnemy("zombie",600,260,false)
        run.player.crit=1
        run:DamageEnemy(e1,10,true)
        check(e2.hp<e2.maxHp and e3.hp<e3.maxHp and #run.lightnings>=2 and run.perkStats.lightnings>=2,"chain_lightning arcs across nearby targets")

        -- Verify orbit_blades (enemy damage + enemy shot slicing)
        run=Dungeon.New({}) run:Start() run.enemies={} run.spawnTimer=999
        run.perks.orbit_blades=2
        local blades=Soul.BladePositions(run)
        check(#blades==3,"orbit_blades Lv.2 spawns 3 orbiting blades")
        local touchEnemy=run:SpawnEnemy("zombie",blades[1].x,blades[1].y,false)
        run.shots={{x=blades[2].x,y=blades[2].y,vx=0,vy=0,r=6,life=2,damage=10,enemy=true,kind="hex",remaining=1,hits={}}}
        Soul.Frame(run,0.016)
        check(touchEnemy.hp<touchEnemy.maxHp and run.perkStats.orbitHits>=1,"orbit_blades cuts enemy in blade path")
        check(run.shots[1].life<=0,"orbit_blades slices enemy projectile")

        -- Verify shadow_clone
        run=Dungeon.New({}) run:Start() run.enemies={} run.spawnTimer=999
        run.perks.shadow_clone=2
        local nearClone=run:SpawnEnemy("zombie",run.player.x+40,run.player.y,false)
        run:Cast("dash")
        check(#run.clones==1,"shadow_clone spawns decoy on dash")
        Soul.Frame(run,3.1)
        check(#run.clones==0 and nearClone.hp<nearClone.maxHp and run.perkStats.cloneBlasts==1,"shadow_clone explodes on expiry")

        -- Verify reaper_scythe
        run=Dungeon.New({}) run:Start() run.enemies={} run.spawnTimer=999
        run.perks.reaper_scythe=2 -- 24% execute threshold
        run.player.hp=50 run.player.crit=0
        local lowEnemy=run:SpawnEnemy("zombie",520,320,false)
        lowEnemy.hp=20 lowEnemy.maxHp=100
        run:DamageEnemy(lowEnemy,8,true)
        check(lowEnemy.dead and run.perkStats.executes==1 and run.player.hp==53,"reaper_scythe executes enemy below threshold and heals +3")

        -- Verify combo_surge
        run=Dungeon.New({}) run:Start() run.enemies={} run.spawnTimer=999
        run.perks.combo_surge=2
        local baseCd=run:WeaponStats(run.loadout[1]).cooldown
        local target=run:SpawnEnemy("zombie",620,320,false) target.hp=9999 target.maxHp=9999
        for i=1,15 do
            local fodder=run:SpawnEnemy("bat",500+(i%5)*10,300,false)
            run:Kill(fodder)
        end
        check(run.combo>=15 and run:WeaponStats(run.loadout[1]).cooldown<baseCd,"combo_surge accelerates weapon cooldown")
        check(#run.shots>=1 and run.shots[#run.shots].kind=="blade","combo_surge fires piercing blade at 15 combo")

        -- Verify frost_nova
        run=Dungeon.New({}) run:Start() run.enemies={} run.spawnTimer=999
        run.perks.frost_nova=2 -- triggers every 7 pickups
        local chillTarget=run:SpawnEnemy("zombie",run.player.x+60,run.player.y,false)
        for i=1,7 do
            Survival.Pickup(run,{kind="material",value=1,xp=1,x=run.player.x,y=run.player.y,collected=false})
        end
        check(run.perkStats.frostNovas==1 and (chillTarget.chillTime or 0)>0 and chillTarget.hp<chillTarget.maxHp,"frost_nova chills and damages nearby enemies")

        -- Verify ember_eruption & blood_fury & volley_mastery
        run=Dungeon.New({}) run:SetWeapon(2) run:Start() run.enemies={} run.spawnTimer=999
        run.perks.ember_eruption=2 run.perks.blood_fury=2 run.perks.volley_mastery=3
        run.player.hp=30
        check(run:WeaponStats(run.loadout[1]).damage>Dungeon.New({}):WeaponStats({kind=2,tier=1}).damage,"blood_fury boosts damage when injured")
        run:Shoot("arrow",0,20,2)
        run:Shoot("arrow",0,20,2)
        check(#run.shots==4 and run.perkStats.volleys==1,"volley_mastery Lv.3 fires 2 extra side arrows every 2nd shot")
    end

    -- 3. Sanctuary Meta-Upgrades, Reset Refund, Daily Fairness & CloudSync
    do
        local g=Dungeon.New({runs=2,gold=300})
        check(g:Unlocks().sanctuary,"Sanctuary unlocks after completing 1+ run")
        local okHp=g:UpgradeSanctuary("hp")
        local okAtk=g:UpgradeSanctuary("atk")
        local okSpd=g:UpgradeSanctuary("speed")
        local okGrd=g:UpgradeSanctuary("greed")
        check(okHp and okAtk and okSpd and okGrd,"all 4 Sanctuary seals upgrade cleanly on title screen")
        check(g.save.journal.upgrades.hp==1 and g.save.journal.upgrades.atk==1
            and g.save.journal.upgrades.speed==1 and g.save.journal.upgrades.greed==1,"Sanctuary levels persist in journal.upgrades")
        g:Start()
        check(g.player.maxHp==112 and g.player.atk==18 and g.gold==4,"Sanctuary bonuses apply in standard runs")
        g:Finish(false)
        g.state="title"
        DailyTrial.Prepare(g,"20261204")
        g:Start()
        check(g.player.maxHp==100 and g.player.atk==16 and g.gold==0,"Daily Trial suspends Sanctuary bonuses for fair competition")
        g:Finish(false)
        g.dailyMode=false g.state="title"
        local goldBefore=g.save.gold
        local spent=Soul.SanctuaryTotalSpent(g.save)
        check(spent==120 and g:ResetSanctuary() and g.save.gold==goldBefore+120 and g.save.journal.upgrades.hp==0,"ResetSanctuary refunds 100% spent embers")

        local merged=CloudSync.MergeProgress({journal={upgrades={hp=3,speed=2,greed=1}}},{journal={upgrades={hp=1,atk=2,speed=1,greed=4}}})
        check(merged.journal.upgrades.hp==3 and merged.journal.upgrades.atk==2
            and merged.journal.upgrades.speed==2 and merged.journal.upgrades.greed==4,"CloudSync monotonically merges Sanctuary levels")
    end

    -- 4. Dual-Core Evolution at Wave 7+ & Endless + Elite Affixes + Two-Phase Boss
    do
        local g=Dungeon.New({})
        g:SetWeapon(1) g:Start()
        g.state="shop" g.waveActive=false g.wave=7
        g.loadout={{kind=1,tier=2,cd=0,angle=0},{kind=2,tier=2,cd=0,angle=0}}
        g.items={"狂战护符","猎人镜片"}
        g.forgeVouchers=2
        check(g:EvolveWeapon(1,"cleave") and g:EvolveWeapon(2,"base"),"Wave 7+ unlocks Dual-Core evolution for two weapon classes")
        check(#g.recipeUnlocks==2 and g.weaponEvolutions[1] and g.weaponEvolutions[2],"both evolved cores are active simultaneously")
        g:Finish(true)
        check(g.save.journal.cores.sword_cleave.clears==1 and g.save.journal.cores.bow_base.clears==1,"Dual-Core victory records clears for both cores")

        -- Elite affixes & warded shield break
        local er=Dungeon.New({}) er:Start() er.wave=5 er.enemies={} er.drops={}
        local warded=nil
        for _=1,6 do
            local cand=er:SpawnEnemy("zombie",480,260,true)
            if cand.affix=="warded" then warded=cand break end
        end
        check(warded~=nil and (warded.shield or 0)>0,"warded elite spawns with shield")
        er.player.crit=0
        er:DamageEnemy(warded,warded.shield+10,false)
        check(warded.shield==0 and warded.hp==warded.maxHp-10 and warded.stagger>=0.25,"breaking warded shield overflows damage and staggers elite")
        er:Kill(warded)
        local hasHeal=false
        for _,d in ipairs(er.drops) do if d.kind=="heal" then hasHeal=true break end end
        check(hasHeal,"slain elite guarantees a healing orb drop")

        -- Two-phase Boss awakening & radial hex volley + Overdrive 2.0
        local br=Dungeon.New({}) br:SetArena(2) br:Start() br.wave=8 br.enemies={} br.shots={} br.drops={}
        local boss=br:SpawnEnemy("boss",480,220,false)
        br.player.crit=0
        br:DamageEnemy(boss,math.ceil(boss.maxHp*0.50),false)
        check(boss.bossEnraged and #br.drops>=2,"Boss crossing 55% HP triggers Phase 2 enrage and drops supplies")
        boss.bossCd=3.0 boss.bossNovaCd=0.05
        br:UpdateEnemy(boss,0.1)
        check(#br.shots==8,"Enraged Boss fires 8-way radial hex volley between charges")

        -- Overdrive 2.0 resets dashCd
        br.player.dashCd=1.0 br.frenzyCharge=8 br.burstRecovery=0
        br:Cast("burst")
        check(br.overdriveTime>0 and br.player.dashCd==0,"Overdrive 2.0 immediately refreshes dash cooldown")
    end

    -- 5. Full UI & NanoVG Render Smoke across Sanctuary, Perk Draft, Active Combat & Result
    do
        local g=DungeonApp.game
        local hud=DungeonApp.ui
        g.save.runs=3 g.save.gold=200 g.state="title" g.journalRevision=g.journalRevision+1
        hud:Update() UI.Layout()
        check(hud.root:FindById("sanctuary-panel")~=nil and hud.root:FindById("sanctuary-hp")~=nil,"Title screen renders Sanctuary panel and buttons")

        g:Start()
        g.perks={orbit_blades=2,shadow_clone=1,chain_lightning=1}
        g.perkOrder={"orbit_blades","shadow_clone","chain_lightning"}
        g:Cast("dash")
        g.lightnings={{x1=480,y1=320,x2=540,y2=280,life=0.18,maxLife=0.20}}
        local elite=g:SpawnEnemy("zombie",540,260,true) elite.affix="warded" elite.affixName="铁壁" elite.shield=20 elite.maxShield=20
        local boss=g:SpawnEnemy("boss",480,200,false) boss.bossEnraged=true
        hud:Update() UI.Layout()
        HandleDungeonRender()

        Soul.GainXp(g,30)
        Survival.EndWave(g)
        hud:Update() UI.Layout()
        check(hud.root:FindById("perk-panel")~=nil and hud.root:FindById("perk-pick-1")~=nil,"Shop screen renders 3-pick Soul Blessing cards")

        g:Finish(true)
        hud:Update() UI.Layout()
        HandleDungeonRender()
        check(true,"Result screen renders awakened Soul Blessings cleanly")
    end

    print("[Refactor2Rules] "..checks.." checks passed")
end

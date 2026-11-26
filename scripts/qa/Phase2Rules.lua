-- Comprehensive Phase 2 (V1.2) checks: cloud sync merge, daily trial, TapTap
-- achievements, lethal revive ad flow, bow/staff 2nd branches, and 6 new relics.
require "main"
local UI=require "urhox-libs/UI"
---@type DungeonModuleAPI
local Dungeon=require "Dungeon"
---@type SurvivorRulesAPI
local Survival=require "Survival"
---@type ProgressSave
local ProgressSave=require "ProgressSave"
---@type CloudSyncAPI
local CloudSync=require "CloudSync"
---@type DailyTrialAPI
local DailyTrial=require "DailyTrial"
---@type AchievementsAPI
local Achievements=require "Achievements"
---@type RewardAdsAPI
local Ads=require "RewardAds"
---@type RunDirectorAPI
local Director=require "RunDirector"

DungeonApp.onReady=function()
    DungeonApp.testing=true
    local checks=0
    local function check(ok,msg) assert(ok,msg) checks=checks+1 end

    -- 1. CloudSync merge & leaderboard integration
    local localSave=Dungeon.New({runs=3,clears=1,bestWave=8,kills=120}).save
    localSave.journal.cores.sword_cleave={formed=true,clears=1}
    localSave.journal.achievements.first_clear=true
    localSave.journal.dailyBest["20261125"]=850
    local cloudSave=Dungeon.New({runs=5,clears=0,bestWave=6,kills=250}).save
    cloudSave.journal.cores.bow_sniper={formed=true,clears=2}
    cloudSave.journal.achievements.first_evolve=true
    cloudSave.journal.dailyBest["20261125"]=1200
    cloudSave.journal.dailyBest["20261126"]=900
    local merged=CloudSync.MergeProgress(localSave,cloudSave)
    check(merged.runs==5 and merged.clears==1 and merged.bestWave==8 and merged.kills==250,
        "CloudSync.MergeProgress takes monotonic max totals")
    check(merged.journal.cores.sword_cleave.formed and merged.journal.cores.bow_sniper.clears==2,
        "CloudSync.MergeProgress unions discovered cores and maxes clears")
    check(merged.journal.achievements.first_clear and merged.journal.achievements.first_evolve,
        "CloudSync.MergeProgress unions achievements")
    check(merged.journal.dailyBest["20261125"]==1200 and merged.journal.dailyBest["20261126"]==900,
        "CloudSync.MergeProgress keeps highest daily score per date")

    local mockCloud={
        userId=42,
        Set=function(_,k,v,ev) if ev and ev.ok then ev.ok() end end,
        SetInt=function(_,k,v,ev) if ev and ev.ok then ev.ok() end end,
        Get=function(_,k,ev) if ev and ev.ok then ev.ok({[k]=cloudSave}) end end,
        GetRankList=function(_,k,s,n,ev)
            if ev and ev.ok then ev.ok({{userId=42,iscore={[k]=1550}},{userId=99,iscore={[k]=1320}}}) end
        end,
    }
    CloudSync.SetHost(mockCloud,function(req)
        req.onSuccess({{userId=42,nickname="暗影测试员"},{userId=99,nickname="游侠小鹿"}})
    end)
    local rankRows
    CloudSync.FetchDailyRank("20261126",20,function(rows) rankRows=rows end)
    check(rankRows and #rankRows==2 and rankRows[1].nickname=="暗影测试员" and rankRows[1].isMe
        and rankRows[2].nickname=="游侠小鹿","CloudSync resolves leaderboard entries and nicknames")
    CloudSync.SetHost(nil,nil)

    -- 2. DailyTrial deterministic config, scoring & UI screen
    local c1=DailyTrial.Config("20261126")
    local c2=DailyTrial.Config("20261126")
    local c3=DailyTrial.Config("20261127")
    check(c1.seed==c2.seed and c1.arena==c2.arena and c1.starter==c2.starter and c1.seed~=c3.seed,
        "DailyTrial config is deterministic per date")
    local dailyRun=Dungeon.New({})
    DailyTrial.Prepare(dailyRun,"20261126")
    dailyRun:Start()
    check(dailyRun.dailyMode and dailyRun.arena==c1.arena and dailyRun.starter==c1.starter,
        "DailyTrial.Prepare configures and starts fixed-seed run")
    dailyRun.wave=8 dailyRun.trialTimeSaved=50 dailyRun.challengeWins=1 dailyRun.riskGold=20
    dailyRun.perfectDodges=2 dailyRun.kills=100 dailyRun.damageTaken=40
    dailyRun:Finish(true)
    check(dailyRun.dailyScore==1530 and dailyRun.dailyNewBest
        and dailyRun.save.journal.dailyBest["20261126"]==1530,
        "DailyTrial.Settle computes score and saves personal daily best")

    local live,hud=DungeonApp.game,DungeonApp.ui
    live.state="title" live.journalRevision=live.journalRevision+1 hud:Update() UI.Layout()
    local openDaily=hud.root:FindById("open-daily")
    check(openDaily~=nil,"title exposes daily trial button when unlocked")
    openDaily.props.onClick(openDaily) hud:Update() UI.Layout()
    check(live.state=="daily" and hud.root:FindById("daily-start")~=nil,
        "daily screen renders summary and start action")
    local dailyStart=hud.root:FindById("daily-start")
    dailyStart.props.onClick(dailyStart) hud:Update()
    check(live.state=="playing" and live.dailyMode,"daily start begins a daily run")
    live.dailyMode=false live.dailyConfig=nil

    -- 3. TapTap Achievements lifecycle & deduplication (zero platinum unlock calls)
    local achCalls={init=0,unreg=0,unlocked={}}
    local mockSdk={
        SetAchievementToastEnabled=function() end,
        RegisterAchievementListener=function() achCalls.init=achCalls.init+1 return true end,
        UnregisterAchievementListener=function() achCalls.unreg=achCalls.unreg+1 end,
        UnlockAchievement=function(_,id) achCalls.unlocked[#achCalls.unlocked+1]=id end,
        ShowAchievements=function() return true end,
    }
    Achievements.SetHost(mockSdk)
    Achievements.Init() Achievements.Init()
    check(achCalls.init==1,"Achievements.Init registers a single listener once")
    local achRun=Dungeon.New({}) achRun:Start()
    check(Achievements.Unlock(achRun,"first_fuse") and not Achievements.Unlock(achRun,"first_fuse"),
        "Achievements.Unlock deduplicates within local journal")
    check(not Achievements.Unlock(achRun,"platinum_fake"),"unknown or platinum IDs cannot be unlocked by Lua")
    achRun.perfectDodges=5 achRun.riskGold=20 achRun.challengeWins=1
    achRun.save.journal.contracts={scarce=1,hunters=1,elite=1}
    achRun:Finish(true)
    check(achRun.save.journal.achievements.first_clear and achRun.save.journal.achievements.five_perfect_dodges
        and achRun.save.journal.achievements.clear_wave_risk and achRun.save.journal.achievements.clear_guard_win
        and achRun.save.journal.achievements.clear_all_contracts,
        "finish evaluation unlocks all eligible achievements")
    Achievements.Shutdown()
    check(achCalls.unreg==1,"Achievements.Shutdown unregisters once")
    Achievements.SetHost(nil)

    -- 4. Lethal revive ad flow (waves 4-8 with host)
    local reviveCb
    local revRun=Dungeon.New({}) revRun:Start()
    Ads.SetHost(revRun,{ShowRewardVideoAd=function(_,cb) reviveCb=cb return true end},true)
    -- Waves 1-3 finish directly without revive prompt
    local earlyRun=Dungeon.New({}) earlyRun:Start()
    Ads.SetHost(earlyRun,{ShowRewardVideoAd=function() return true end},true)
    earlyRun.wave=3 earlyRun.player.invuln=0 earlyRun:Hurt(9999,"skeleton_contact")
    check(earlyRun.state=="dead" and earlyRun.settled,"waves 1-3 finish directly without revive offer")

    -- Wave 4+ without host finishes directly
    local noHostRun=Dungeon.New({}) noHostRun:Start()
    Ads.SetHost(noHostRun,nil,false)
    noHostRun.wave=4 noHostRun.player.invuln=0 noHostRun:Hurt(9999,"skeleton_contact")
    check(noHostRun.state=="dead" and noHostRun.settled,"wave 4+ without ad host finishes directly")

    -- Wave 4+ with host enters revive modal, grants 60% HP & knockback on success
    revRun.wave=5 revRun.player.invuln=0
    local nearby=revRun:SpawnEnemy("skeleton",revRun.player.x+40,revRun.player.y,false) nearby.born=0.5
    revRun:SpawnEnemy("mage",revRun.player.x+60,revRun.player.y,false)
    revRun.shots={{x=revRun.player.x+50,y=revRun.player.y,vx=0,vy=0,enemy=true,r=6,life=1,hits={}}}
    revRun.hazards={{x=revRun.player.x+50,y=revRun.player.y,r=30,time=0.5,damage=10}}
    revRun:Hurt(9999,"hunter_charge")
    check(revRun.state=="revive" and not revRun.settled and revRun.pendingDefeatSource=="hunter_charge",
        "lethal hit in wave 4-8 with ad host enters revive modal")
    check(revRun:RequestReviveAd() and Ads.Locked(revRun),"requesting revive locks UI")
    reviveCb({success=true,msg="embed success"})
    check(revRun.state=="playing" and not Ads.Locked(revRun) and revRun.rewardAd.reviveUsed
        and revRun.player.hp==math.ceil(revRun.player.maxHp*0.6) and #revRun.shots==0 and #revRun.hazards==0,
        "revive success restores 60% HP, clears nearby threats and resumes wave")
    -- Second lethal hit in same run cannot revive twice
    revRun.player.invuln=0 revRun:Hurt(9999,"boss_charge")
    check(revRun.state=="dead" and revRun.settled and revRun.defeatSource=="boss_charge",
        "second lethal hit in same run finishes without second revive")

    -- Decline & countdown expiry
    local decRun=Dungeon.New({}) decRun:Start()
    Ads.SetHost(decRun,{ShowRewardVideoAd=function(_,cb) reviveCb=cb return true end},true)
    decRun.wave=4 decRun.player.invuln=0 decRun:Hurt(9999,"bat_contact")
    check(decRun.state=="revive" and decRun:DeclineRevive() and decRun.state=="dead"
        and decRun.defeatSource=="bat_contact","declining revive preserves original fatal source")

    local expRun=Dungeon.New({}) expRun:Start()
    Ads.SetHost(expRun,{ShowRewardVideoAd=function(_,cb) reviveCb=cb return true end},true)
    expRun.wave=6 expRun.player.invuln=0 expRun:Hurt(9999,"mage_hazard")
    expRun:Update(8.1,0,0)
    check(expRun.state=="dead" and expRun.defeatSource=="mage_hazard","countdown timeout settles defeat cleanly")

    -- Failed/closed revive ad stays on revive screen with cooldown
    local failRun=Dungeon.New({}) failRun:Start()
    Ads.SetHost(failRun,{ShowRewardVideoAd=function(_,cb) cb({success=false,msg="embed manual close"}) return true end},true)
    failRun.wave=4 failRun.player.invuln=0 failRun:Hurt(9999,"skeleton_contact")
    check(failRun:RequestReviveAd() and failRun.state=="revive" and not Ads.Locked(failRun)
        and failRun.rewardAd.reviveCooldown>0 and failRun:DeclineRevive() and failRun.state=="dead",
        "early close keeps revive screen available for retry or decline")

    -- 5. Bow 2nd branch ("狙猎贯穿") & Staff 2nd branch ("余烬阵地") + 6 new relics
    local sniper=Dungeon.New({}) sniper:SetWeapon(2) sniper:Start()
    sniper.state="shop" sniper.waveActive=false sniper.loadout[1].tier=2 sniper.forgeVouchers=1
    local baseBowDmg=sniper:WeaponStats(sniper.loadout[1]).damage
    local baseBowPierce=sniper:WeaponStats(sniper.loadout[1]).pierce
    check(sniper:SelectWeaponRoute(2,"sniper") and sniper:RecipeStatus(2).item=="玻璃之心",
        "bow sniper route selects Glass Heart recipe")
    sniper.items={"玻璃之心"}
    check(sniper:EvolveWeapon(2,"sniper") and sniper.bowRecipeRoute=="sniper",
        "bow sniper evolves cleanly")
    local sniperStats=sniper:WeaponStats(sniper.loadout[1])
    check(math.abs(sniperStats.damage/baseBowDmg-1.55)<0.001 and sniperStats.pierce==baseBowPierce+1,
        "bow sniper grants +55% damage and +1 pierce")
    sniper.state="playing" sniper.enemies={} sniper.shots={} sniper.player.x=300 sniper.player.y=312 sniper.player.crit=0
    local far1=sniper:SpawnEnemy("zombie",520,312,false) far1.hp=500 far1.maxHp=500
    local far2=sniper:SpawnEnemy("zombie",580,312,false) far2.hp=500 far2.maxHp=500
    sniper:Shoot("arrow",0,100,2)
    for _=1,35 do sniper:UpdateShots(0.034) end
    check(far1.hp==355 and far2.hp==420 and sniper.recipeStats.sniperHits==1 and sniper.recipeStats.bounces==0,
        "sniper arrow deals +45% bonus at >=180px, attenuates 20% on pierce, and disables ricochet")

    local zoneRun=Dungeon.New({}) zoneRun:SetWeapon(3) zoneRun:Start()
    zoneRun.state="shop" zoneRun.waveActive=false zoneRun.loadout[1].tier=2 zoneRun.forgeVouchers=1
    check(zoneRun:SelectWeaponRoute(3,"zone") and zoneRun:RecipeStatus(3).item=="爆破药剂",
        "staff zone route selects Blast Potion recipe")
    zoneRun.items={"爆破药剂"}
    check(zoneRun:EvolveWeapon(3,"zone") and zoneRun.staffRecipeRoute=="zone",
        "staff zone evolves cleanly")
    zoneRun.state="playing" zoneRun.enemies={} zoneRun.shots={} zoneRun.emberZones={}
    zoneRun.player.x=300 zoneRun.player.y=312 zoneRun.player.crit=0
    local zEnemy=zoneRun:SpawnEnemy("zombie",450,312,false) zEnemy.hp=500 zEnemy.maxHp=500
    zoneRun:Shoot("fireball",0,40)
    for _=1,25 do zoneRun:UpdateShots(0.034) end
    check(#zoneRun.emberZones==1,"fireball impact creates an ember zone")
    for _=1,4 do
        local ex=zoneRun:SpawnEnemy("zombie",480,312,false) ex.hp=500
        zoneRun:Shoot("fireball",0,40)
        for _=1,25 do zoneRun:UpdateShots(0.034) end
    end
    check(#zoneRun.emberZones<=3,"ember zones cap at 3 concurrent pools")
    zoneRun.enemies={zEnemy} zEnemy.x=zoneRun.emberZones[1].x zEnemy.y=zoneRun.emberZones[1].y zEnemy.burnTime=0
    local beforeZoneHp=zEnemy.hp
    for _=1,25 do zoneRun:Step(0.034,0,0) end
    check(zEnemy.hp<beforeZoneHp and zEnemy.burnTime>0 and zoneRun.recipeStats.zoneTicks>0,
        "ember zone ticks AoE damage and refreshes burn")
    local spreadVictim=zoneRun:SpawnEnemy("skeleton",zEnemy.x+20,zEnemy.y,false) spreadVictim.burnTime=0
    zoneRun:Kill(zEnemy)
    check(spreadVictim.burnTime==0,"staff zone route disables death fire-spread")

    -- Check ProgressSave.Goals compatibility (9 core goals preserved, BranchGoals holds bow_sniper & staff_zone)
    local goals=zoneRun:MasteryGoals()
    local branchGoals=zoneRun:BranchGoals()
    check(#goals==9 and goals[1].id=="sword_cleave" and goals[9].id=="twoRoles"
        and #branchGoals==2 and branchGoals[1].id=="bow_sniper" and branchGoals[2].id=="staff_zone" and branchGoals[2].done,
        "MasteryGoals preserves 9 core goals and BranchGoals tracks bow_sniper & staff_zone")

    -- Check all 6 new relics (indices 13..18)
    local relicRun=Dungeon.New({}) relicRun:Start()
    relicRun.state="shop" relicRun.waveActive=false relicRun.gold=1000
    check(#Survival.Items==18,"Survival.Items has 18 total items")
    for idx=13,18 do
        relicRun.shop={{type="item",item=Survival.Items[idx],cost=10,sold=false}}
        check(relicRun:BuyShop(1),"can purchase new relic "..idx..": "..Survival.Items[idx].name)
    end
    check(math.abs(relicRun.player.dashHaste-0.20)<0.001 and math.abs(relicRun.player.counterBonus-0.5)<0.001
        and math.abs(relicRun.player.overdriveBonus-0.8)<0.001,
        "new relic stats (dashHaste, counterBonus, overdriveBonus) apply cleanly")
    relicRun.state="playing"
    relicRun:Cast("dash")
    check(math.abs(relicRun.player.dashCd-1.2*0.8)<0.001,"dashHaste reduces dash cooldown")
    relicRun.frenzyCharge=8 relicRun.burstRecovery=0
    Director.Ignite(relicRun)
    check(math.abs(relicRun.overdriveTime-2.8)<0.001,"overdriveBonus extends ignite duration")

    print("[Phase2Rules] "..checks.." cloud sync, daily trial, achievements, revive ad, 6 cores and 18 relics checks passed")
end

-- Focused checks for V1.1 onboarding unlocks, 10-point funnel telemetry,
-- quick feedback persistence, and overdrive auto-blade pulse.
require "main"
local UI=require "urhox-libs/UI"
---@type DungeonModuleAPI
local Dungeon=require "Dungeon"
---@type ProgressSave
local ProgressSave=require "ProgressSave"
---@type AnalyticsAPI
local Analytics=require "Analytics"
---@type RewardAdsAPI
local Ads=require "RewardAds"
---@type RunDirectorAPI
local Director=require "RunDirector"

DungeonApp.onReady=function()
    local checks=0
    local function check(ok,message) assert(ok,message) checks=checks+1 end

    -- 1. Progressive unlock thresholds
    local u0=ProgressSave.Unlocks({runs=0,clears=0,bestWave=0})
    check(not u0.roles and not u0.journal and not u0.arenasAndThemes and not u0.contracts,
        "brand-new save hides secondary configuration panels")
    local u1=ProgressSave.Unlocks({runs=1,clears=0,bestWave=2})
    check(u1.roles and not u1.journal and not u1.arenasAndThemes and not u1.contracts,
        "one completed run unlocks contractors only")
    local u4=ProgressSave.Unlocks({runs=2,clears=0,bestWave=4})
    check(u4.roles and u4.journal and not u4.arenasAndThemes and not u4.contracts,
        "reaching wave 4 unlocks journal")
    local u3=ProgressSave.Unlocks({runs=3,clears=0,bestWave=2})
    check(u3.arenasAndThemes and not u3.contracts,"three runs unlock arena and theme switching")
    local uWin=ProgressSave.Unlocks({runs=1,clears=1,bestWave=8})
    check(uWin.roles and uWin.journal and uWin.arenasAndThemes and uWin.contracts,
        "first clear unlocks all features")
    local uTest=ProgressSave.Unlocks({runs=0,clears=0,bestWave=0},true)
    check(uTest.roles and uTest.journal and uTest.arenasAndThemes and uTest.contracts,
        "testing flag unlocks all title controls for full regression")

    -- 2. Brand-new player minimalist title screen check (with DungeonApp.testing=false)
    local prevTesting=DungeonApp.testing
    DungeonApp.testing=false
    local g,hud=DungeonApp.game,DungeonApp.ui
    local oldSave=g.save
    g.save=Dungeon.New({}).save
    g.state="title" g.journalRevision=g.journalRevision+1
    hud:Update() UI.Layout()
    check(hud.root:FindById("start")~=nil and hud.root:FindById("starter-1")~=nil
        and hud.root:FindById("starter-2")~=nil and hud.root:FindById("starter-3")~=nil,
        "brand-new title retains start button and three starter weapons")
    check(hud.root:FindById("role-1")==nil and hud.root:FindById("arena-toggle")==nil
        and hud.root:FindById("contract-select-1")==nil and hud.root:FindById("theme-toggle")==nil
        and hud.root:FindById("open-journal")==nil,
        "brand-new title removes secondary options for 3-second start")
    g.save=oldSave
    DungeonApp.testing=true

    -- 3. 10-point Analytics coverage, sanitization, and deduplication
    local events={}
    local byName={}
    Analytics.SetAdapter(function(name,props)
        events[#events+1]={name=name,props=props}
        byName[name]=(byName[name] or 0)+1
    end)
    local run=Dungeon.New({})
    Analytics.Init(run)
    Analytics.Track(run,"game_ready",{runs_total=0,touch=true,portrait=true,nested={a=1},badNum=0/0,inf=math.huge})
    local readyProps=events[#events].props
    check(readyProps.runs_total==0 and readyProps.nested==nil and readyProps.badNum==nil and readyProps.inf==nil,
        "analytics sanitizes nested tables, NaN and inf")
    run:Start()
    Analytics.Track(run,"first_move",{sec=0.4},"first_move")
    Analytics.Track(run,"first_move",{sec=1.2},"first_move")
    check(byName.run_start==1 and byName.first_move==1,"first_move deduplicates within a run")

    -- Enter shop & test ad + first buy + core evolve
    run.wave=2 run.waveTime=0.001 run:Update(0.02,0,0)
    check(byName.wave_complete==1,"wave_complete tracked at wave end")
    run.gold=200 run.forgeVouchers=2
    run.shop[1]={type="weapon",kind=1,tier=1,cost=10,sold=false,locked=false}
    run.shop[2]={type="weapon",kind=2,tier=1,cost=10,sold=false,locked=false}
    check(run:BuyShop(1) and run:BuyShop(2) and byName.shop_first_buy==1,
        "shop_first_buy tracks once per run")
    run.loadout[1].tier=2
    run.items={run:RecipeStatus(1).item}
    check(run:EvolveWeapon(1) and byName.core_evolved==1,"core_evolved tracks on evolution")

    local adCallback
    Ads.SetHost(run,{ShowRewardVideoAd=function(_,cb) adCallback=cb return true end},true)
    check(run:RequestRewardAd(),"ad request accepted")
    adCallback({success=true,msg="embed success"})
    check(run:FreeRerollShop(),"free reroll consumed")
    check(byName.ad_action==3,"ad_action tracks request, reward, and use stages")

    run:Finish(true)
    run:Finish(true)
    check(byName.run_end==1,"run_end deduplicates on repeated Finish calls")

    -- Quick feedback persistence + cap at 2
    check(not run:SubmitQuickFeedback("invalid_topic"),"invalid quick feedback topic is rejected")
    check(run:SubmitQuickFeedback("smooth") and run.save.journal.feedbackPrompted==1
        and run.save.journal.lastFeedback=="smooth","quick feedback updates journal count and topic")
    check(run:SubmitQuickFeedback("ui_crowded") and run:SubmitQuickFeedback("too_hard")
        and run.save.journal.feedbackPrompted==2,"feedbackPrompted caps at 2")
    local normalized=ProgressSave.NormalizeJournal(run.save.journal)
    check(normalized.feedbackPrompted==2 and normalized.lastFeedback=="too_hard",
        "feedback fields survive NormalizeJournal round-trip")
    check(byName.quick_feedback==3,"quick_feedback events fire")

    Analytics.Track(run,"run_restart",{prev_result="win",prev_wave=8,used_recommend=true})
    for _,required in ipairs({"game_ready","run_start","first_move","wave_complete","shop_first_buy",
        "core_evolved","run_end","run_restart","ad_action","quick_feedback"}) do
        check((byName[required] or 0)>=1,"all 10 funnel events observed: "..required)
    end
    Analytics.SetAdapter(nil)

    -- 4. Overdrive auto-blade pulse fires once per ignite when enemy is in range
    local pulseRun=Dungeon.New({}) pulseRun:Start()
    pulseRun.enemies={} pulseRun.shots={} pulseRun.spawnTimer=999
    local targetEnemy=pulseRun:SpawnEnemy("zombie",pulseRun.player.x+200,pulseRun.player.y,false)
    targetEnemy.born=0.5 targetEnemy.hp=500 targetEnemy.maxHp=500
    pulseRun.frenzyCharge=8 pulseRun.burstRecovery=0
    check(Director.Ignite(pulseRun) and pulseRun.overdrivePulse,"ignite arms overdrive pulse")
    Director.Frame(pulseRun,0.5)
    check(#pulseRun.shots==0 and pulseRun.overdrivePulse,"pulse waits until mid-overdrive")
    Director.Frame(pulseRun,0.6)
    check(#pulseRun.shots==1 and pulseRun.shots[1].kind=="blade" and not pulseRun.overdrivePulse,
        "overdrive fires one auto blade wave in the second half of burst")
    Director.Frame(pulseRun,0.2)
    check(#pulseRun.shots==1,"overdrive blade pulse does not fire twice")

    DungeonApp.testing=prevTesting
    print("[AnalyticsRules] "..checks.." progressive unlock, telemetry, feedback and overdrive checks passed")
end

-- Headless Phase 4 (V1.4) regression suite:
-- 1) Run-1 Daily Trial unlock & post-defeat Daily shortcut
-- 2) 28-day SeasonPass rotation, 4 seasonal affixes, prestige titles & CloudSync
-- 3) Post-Wave-8 Endless Abyss (Wave 9..12+), incremental settlement & bestEndlessWave
-- 4) Wave-1 visual touch joystick guide render safety
require "main"
local UI=require "urhox-libs/UI"
local Dungeon=require "Dungeon"
local ProgressSave=require "ProgressSave"
local SeasonPass=require "SeasonPass"
local CloudSync=require "CloudSync"
local Survival=require "Survival"
local Director=require "RunDirector"

local checks=0
local function check(ok,msg)
    assert(ok,msg)
    checks=checks+1
end

DungeonApp.onReady=function()
    DungeonApp.testing=true
    local g=DungeonApp.game
    local hud=DungeonApp.ui

    -- 1. Unlock thresholds: Run 0 hides Daily & Season; Run 1 unlocks Daily immediately
    local u0=ProgressSave.Unlocks({runs=0,clears=0,bestWave=0},false)
    check(not u0.daily and not u0.season and not u0.roles,"brand-new player hides daily and season")
    local u1=ProgressSave.Unlocks({runs=1,clears=0,bestWave=2},false)
    check(u1.daily and u1.roles and not u1.journal,"first completed run unlocks Daily Trial immediately")
    local u2=ProgressSave.Unlocks({runs=2,clears=0,bestWave=3},false)
    check(u2.season,"second run unlocks Season Pass toggle")

    -- Verify Title UI for Run-1 player shows open-daily without needing Wave 4 journal
    DungeonApp.testing=false
    local savedBackup=g.save
    g.save=Dungeon.New({runs=1,clears=0,bestWave=2}).save
    g.state="title" hud.lastChoice="" hud:Update() UI.Layout()
    check(hud.root:FindById("open-daily")~=nil and hud.root:FindById("open-journal")==nil,
        "Run-1 title exposes Daily Trial while keeping full journal progressive")

    -- Verify Wave 1 visual touch guide renders cleanly before first move
    g:Start()
    HandleDungeonRender()
    check(g.state=="playing" and g.wave==1,"Wave 1 touch guide render does not alter state")

    -- Verify Wave 2+ defeat exposes result-open-daily button
    g.wave=2 g:Finish(false)
    hud.lastChoice="" hud:Update() UI.Layout()
    local dailyShortcut=hud.root:FindById("result-open-daily")
    check(dailyShortcut~=nil,"Wave 2+ defeat shows one-tap Daily Trial shortcut")
    dailyShortcut.props.onClick(dailyShortcut)
    hud:Update() UI.Layout()
    check(g.state=="daily","tapping result-open-daily navigates to Daily Trial screen")
    g.save=savedBackup
    DungeonApp.testing=true

    -- 2. Deterministic 28-day Season rotation & Prestige Ranks
    local s1=SeasonPass.Current(1793548800+100)
    local s2=SeasonPass.Current(1793548800+28*86400+100)
    local s3=SeasonPass.Current(1793548800+56*86400+100)
    local s4=SeasonPass.Current(1793548800+84*86400+100)
    local s5=SeasonPass.Current(1793548800+112*86400+100)
    check(s1.id=="S1" and s1.key=="blood_hunt","epoch starts at S1 blood_hunt")
    check(s2.id=="S2" and s2.key=="ember_storm","28 days later rotates to S2 ember_storm")
    check(s3.id=="S3" and s3.key=="swift_counter","56 days later rotates to S3 swift_counter")
    check(s4.id=="S4" and s4.key=="golden_pact","84 days later rotates to S4 golden_pact")
    check(s5.id=="S5" and s5.key=="blood_hunt","112 days wraps to S5 blood_hunt")
    check(SeasonPass.RankInfo(0).title=="见习猎影"
        and SeasonPass.RankInfo(350).title=="破阵契约者"
        and SeasonPass.RankInfo(950).title=="暗影执政官"
        and SeasonPass.RankInfo(2200).title=="深渊主宰",
        "season prestige ranks match documented thresholds")

    -- Test all 4 seasonal affixes in isolated runs (while baseline stays untouched)
    local baseRun=Dungeon.New({}) baseRun:Start()
    check(baseRun.gold==0 and baseRun.player.burn==0 and SeasonPass.FrenzyMax(baseRun)==8,
        "standard run without seasonMode keeps exact baseline stats")

    -- S1 blood_hunt: frenzy cap 6 + elite heal +8
    local r1=Dungeon.New({}) r1.seasonMode=true r1.seasonConfig=s1 r1:Start()
    check(SeasonPass.FrenzyMax(r1)==6,"blood_hunt lowers frenzy threshold to 6")
    r1.frenzyCharge=6 r1.burstRecovery=0
    check(Director.Ignite(r1),"blood_hunt ignites at 6 charge")
    r1.overdriveTime=0 r1.player.hp=50
    local elite=r1:SpawnEnemy("zombie",200,200,true)
    r1:Kill(elite)
    check(r1.player.hp==58,"blood_hunt heals +8 HP on elite kill")

    -- S2 ember_storm: +4 burn & +4 gold per wave
    local r2=Dungeon.New({}) r2.seasonMode=true r2.seasonConfig=s2 r2:Start()
    check(r2.player.burn==4 and r2.gold==4,"ember_storm grants +4 burn and +4 wave-start gold")

    -- S3 swift_counter: -15% dashCd & 2.8s counter window
    local r3=Dungeon.New({}) r3.seasonMode=true r3.seasonConfig=s3 r3:Start()
    r3:Cast("dash")
    check(math.abs(r3.player.dashCd-1.2*0.85)<0.001,"swift_counter reduces dash cooldown by 15%")
    r3:Hurt(12,"bat_contact")
    check(math.abs(r3.counterTime-2.8)<0.001,"swift_counter extends counter window to 2.8s")

    -- S4 golden_pact: +10 start gold & +12 interest cap
    local r4=Dungeon.New({}) r4.seasonMode=true r4.seasonConfig=s4 r4:Start()
    check(r4.gold==10 and SeasonPass.InterestCap(r4)==12,"golden_pact starts with 10 gold and 12 interest cap")
    r4.gold=125
    Survival.EndWave(r4)
    check(r4.lastWave.interest==12,"golden_pact pays up to 12 interest at wave end")

    -- 3. Endless Abyss Mode (Wave 8 win -> Shop -> Wave 9..12 -> Settlement & CloudSync)
    local cloudInts={}
    CloudSync.SetHost({
        Set=function(_,_,_,cb) if cb and cb.ok then cb.ok() end end,
        Get=function(_,_,cb) if cb and cb.ok then cb.ok({}) end end,
        SetInt=function(_,k,v,cb) cloudInts[k]=v if cb and cb.ok then cb.ok() end end,
        GetRankList=function(_,_,_,_,cb) if cb and cb.ok then cb.ok({}) end end,
    },function() return "测试契约者" end)

    g.state="title" g.dailyMode=false g.seasonMode=true g.seasonConfig=s1
    g:SetWeapon(1) g:Start()
    g.wave=4 g.state="shop" g.waveActive=false
    g.loadout[1].tier=2 g.forgeVouchers=1 g.items={g:RecipeStatus(1).item}
    check(g:EvolveWeapon(1),"evolve sword core before Wave 8 win")
    g.wave=8 g.state="playing" g.waveActive=true g.kills=120
    g:Finish(true)
    local runsAtWin=g.save.runs
    local clearsAtWin=g.save.clears
    local killsAtWin=g.save.kills

    hud.lastChoice="" hud:Update() UI.Layout()
    local enterBtn=hud.root:FindById("enter-endless")
    check(enterBtn~=nil,"Wave 8 victory renders enter-endless button")
    enterBtn.props.onClick(enterBtn)
    hud:Update() UI.Layout()
    check(g.endlessMode and g.state=="shop" and not g.settled and g.weaponEvolutions[1],
        "ContinueEndless opens Wave 8->9 shop and preserves evolved core")

    -- Advance through Endless Waves 9, 10, 11, 12
    for expectedWave=9,12 do
        check(g:BeginWave() and g.wave==expectedWave and g.waveDuration==45,
            "Endless wave "..expectedWave.." starts cleanly with 45s duration")
        Director.Formation(g)
        Survival.Spawn(g,1.0)
        if expectedWave==12 then
            local hasBoss=false
            for _,e in ipairs(g.enemies) do if e.kind=="boss" and e.elite then hasBoss=true break end end
            check(hasBoss,"Wave 12 spawns an elite Abyss Boss")
        end
        if expectedWave<12 then
            Survival.EndWave(g)
            check(g.state=="shop","Endless wave "..expectedWave.." transitions to shop")
        end
    end

    -- Settle defeat on Wave 12
    g.kills=155 -- +35 incremental kills in Endless
    g:Finish(false)
    check(g.save.runs==runsAtWin and g.save.clears==clearsAtWin,
        "Endless defeat does not double-count runs or clears")
    check(g.save.kills==killsAtWin+35,"Endless settlement adds only incremental kills")
    check(g.save.bestWave==8 and g.save.journal.bestEndlessWave==12,
        "bestWave stays bounded at 8 while bestEndlessWave records Wave 12")
    check(cloudInts.endless_best==12 and (cloudInts.season_S1 or 0)>0,
        "CloudSync receives endless_best and season_S1 leaderboard scores")

    hud.lastChoice="" hud:Update() UI.Layout()
    local shareTitle=hud.root:FindById("share-card-title")
    check(shareTitle and shareTitle.props.text:find("暗影深渊",1,true)~=nil,
        "Endless result share-card displays 暗影深渊")

    -- Normalization & CloudSync merge round-trip
    local norm=ProgressSave.NormalizeJournal({bestEndlessWave=16,seasonPoints={S1=640,bad=-5}})
    check(norm.bestEndlessWave==16 and norm.seasonPoints.S1==640 and norm.seasonPoints.bad==nil,
        "NormalizeJournal preserves valid endless wave and season points")
    local merged=CloudSync.MergeProgress({journal={bestEndlessWave=12,seasonPoints={S1=300}}},
        {journal={bestEndlessWave=19,seasonPoints={S1=820,S2=150}}})
    check(merged.journal.bestEndlessWave==19 and merged.journal.seasonPoints.S1==820
        and merged.journal.seasonPoints.S2==150,"CloudSync.MergeProgress takes monotonic max for endless and season")

    CloudSync.SetHost(nil,nil)
    g.seasonMode=false g.endlessMode=false g.state="title" hud:Update()
    print("[Phase4Rules] "..checks.." D1 hooks, 4 season affixes, Endless Abyss, and CloudSync checks passed")
end

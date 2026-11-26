-- Headless Phase 3 regression suite: second curated theme (frost_hunt),
-- theme formation rules, journal migration compatibility, and share-card UI.
require "main"
local UI=require "urhox-libs/UI"
local ProgressSave=require "ProgressSave"
local Content=require "RunContent"
local Director=require "RunDirector"
local DailyTrial=require "DailyTrial"

local checks=0
local function check(ok,msg)
    assert(ok,msg)
    checks=checks+1
end

DungeonApp.onReady=function()
    DungeonApp.testing=true
    local g=DungeonApp.game
    local hud=DungeonApp.ui
    g.state="title"

    -- 1. frost_hunt theme setup & preset integrity
    check(#Content.Themes==3 and Content.Themes[3].id=="frost_hunt",
        "RunContent defines frost_hunt as the third theme")
    check(g:SetTheme(3) and g.arena==1 and g.starter==2 and g.role==3 and g.contract==1,
        "SetTheme(3) applies frost_hunt preset (open arena, bow, ranger, standard contract)")

    g:Start()
    check(g.theme==3 and g.themeFormationCount==0 and #g.pillars==2,
        "frost_hunt starts on the open arena with reset formation counters")

    -- Waves 1-8 formation checks under SpecialCap & budget
    for wave=1,8 do
        g.wave=wave-1 g.waveActive=false g.state="shop"
        check(g:BeginWave(),"frost_hunt advances waves cleanly")
        local profile,themed=Content.Formation(g)
        if wave>=3 and wave<=7 then
            check(themed and profile.id=="hunt","waves 3..7 activate hunt formation")
        else
            check(not themed and profile.id=="normal","other waves retain normal open-arena formation")
        end
        g.enemies={} g.player.x=480 g.player.y=312
        Director.Formation(g)
        local hunters,mages=0,0
        for _,enemy in ipairs(g.enemies) do
            check(not g:HitsWall(enemy.x,enemy.y,24),"hunt enemies stay clear of arena walls and pillars")
            if enemy.kind=="hunter" then hunters=hunters+1 end
            if enemy.kind=="mage" then mages=mages+1 end
        end
        check(hunters<=Content.SpecialCap(wave) and mages<=Content.SpecialCap(wave),
            "hunt formation respects wave SpecialCap for hunters and mages")
    end
    check(g.themeFormationCount==5,"waves 3..7 trigger hunt formation 5 times")

    -- Budget clamp at 64 enemies
    g.wave=4 g.enemies={}
    for _=1,64 do g:SpawnEnemy("skeleton",80,130,false) end
    local beforeCount=g.themeFormationCount
    Director.Formation(g)
    check(#g.enemies==64 and g.themeFormationCount==beforeCount,"full arena defers hunt formation")

    -- Theme clear record & legacy journal migration
    g.wave=8 g:Finish(true)
    check(g.save.journal.themes.frost_hunt==1,"frost_hunt victory records journal clear")
    local legacy=ProgressSave.NormalizeJournal({themes={ember_gallery=2}})
    check(legacy.themes.ember_gallery==2 and legacy.themes.frost_hunt==0,
        "older journals retain ember_gallery and initialize frost_hunt to 0")

    -- 2. Result theme-result copy & share-card visibility rules
    hud:Update() UI.Layout()
    local themePanel=hud.root:FindById("theme-result")
    check(themePanel~=nil,"theme-result panel renders for frost_hunt")
    local themeLabels=themePanel:GetChildren()
    check(themeLabels[2] and themeLabels[2].props.text:find("猎影编队入场",1,true)~=nil,
        "frost_hunt result copy names 猎影编队")

    local shareCard=hud.root:FindById("share-card")
    check(shareCard~=nil,"victory result renders share-card")
    local cardTitle=hud.root:FindById("share-card-title")
    local cardBuild=hud.root:FindById("share-card-build")
    local cardStats=hud.root:FindById("share-card-stats")
    local cardHint=hud.root:FindById("share-card-hint")
    check(cardTitle and cardTitle.props.text:find("猎影围城",1,true)~=nil,"share-card title names current theme")
    check(cardBuild and cardBuild.props.text:find("游侠",1,true)~=nil,"share-card build names current role")
    check(cardStats and cardStats.props.text:find("第 8 / 8 波",1,true)~=nil,"share-card stats include wave")
    check(cardHint and cardHint.props.fontSize>=11,"share-card hint meets minimum legible font floor")

    -- ember_gallery keeps its original copy
    g.state="title" g:SetTheme(2) g:Start() g:Finish(false)
    hud:Update() UI.Layout()
    local emberPanel=hud.root:FindById("theme-result")
    check(emberPanel and emberPanel:GetChildren()[2].props.text:find("余烬编队入场",1,true)~=nil,
        "ember_gallery retains its original 余烬编队 wording")

    -- Wave 1 defeat without core should omit share-card so retry tip stays compact
    g.state="title" g:SetTheme(1) g:Start() g.save.bestWave=0 g.kills=2 g.runTime=8
    g:Finish(false)
    hud:Update() UI.Layout()
    check(hud.root:FindById("share-card")==nil,"wave-1 early defeat without core hides share-card")

    -- Evolved defeat keeps share-card
    g.state="title" g:SetWeapon(1) g:Start() g.wave=4 g.state="shop" g.waveActive=false
    g.loadout[1].tier=2 g.forgeVouchers=1 g.items={g:RecipeStatus(1).item}
    check(g:EvolveWeapon(1),"fixture evolves weapon before defeat")
    g:Finish(false)
    hud:Update() UI.Layout()
    check(hud.root:FindById("share-card")~=nil,"defeat after core evolution shows share-card")

    -- Daily trial result shows score on share-card
    g.state="title"
    DailyTrial.Prepare(g,"20261126")
    g:Start() g.wave=6 g.kills=150 g.perfectDodges=3 g:Finish(false)
    hud:Update() UI.Layout()
    check(hud.root:FindById("share-card")~=nil and hud.root:FindById("share-card-stats").props.text:find("试炼积分",1,true)~=nil,
        "daily trial result includes score on share-card")

    print("[Phase3Rules] "..checks.." theme, migration, and share-card checks passed")
end

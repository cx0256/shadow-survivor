-- Combine real input callbacks, combat regressions, new rules, and Yoga layout
-- in one native headless invocation. No desktop input or preview window.
require "qa/Interface"
---@type fun()
local interface=DungeonApp.onReady
require "qa/Sword"
---@type fun()
local sword=DungeonApp.onReady
require "qa/EngagementRules"
---@type fun()
local rules=DungeonApp.onReady
require "qa/RecipeEvolutions"
---@type fun()
local recipes=DungeonApp.onReady
require "qa/InterfaceStyle"
---@type fun()
local layout=DungeonApp.onReady
local ProgressSave=require "ProgressSave"
---@type DungeonModuleAPI
local Dungeon=require "Dungeon"
local Survival=require "Survival"
local Trials=require "CombatTrials"

local function checkContent()
    ---@type RunContentAPI
    local Content=require "RunContent"
    ---@type RunDirectorAPI
    local Director=require "RunDirector"
    local checks=0
    local function check(ok,message) assert(ok,message) checks=checks+1 end
    check(Survival.Arenas==Content.Arenas and Survival.Contracts==Content.Contracts
        and Survival.Durations==Content.Durations and Dungeon.Themes==Content.Themes,
        "runtime and UI use the same content definitions")
    check(#Content.RoutineDecks==8 and #Content.Durations==8 and Content.Budget.enemies==64,
        "the shared catalog retains the original eight-wave budget")
    for wave=1,8 do check(Content.SpecialCap(wave)==math.min(4,2+math.floor(wave/3)),
        "shared special-enemy budgets retain their wave thresholds") end
    local g=Dungeon.New({}) g.role=4 g:SetWeapon(1) g:SetContract(3)
    check(g:SetTheme(2) and g.arena==2 and g.role==1 and g.starter==3 and g.contract==1,
        "theme preparation explicitly applies its documented balanced/staff/gallery preset")
    g.role=3 g:SetWeapon(2) g:SetContract(2) g:Start()
    check(g.theme==2 and g.role==3 and g.starter==2 and g.contract==2 and g.player.potions==1
        and #g.recipeUnlocks==0,"a theme permits later build/rule choices without granting a core")
    check(not g:SetTheme(1) and not g:SetTheme(0) and not g:SetTheme("2"),
        "live runs and invalid selections cannot change their theme")
    g:Start()
    check(g.theme==2 and g.starter==2 and g.contract==2 and g.themeFormationCount==0,
        "retry retains actual choices and clears themed encounter counters")
    for wave=1,8 do
        g.wave=wave-1 g.waveActive=false g.state="shop"
        check(g:BeginWave(),"the themed run uses the original wave transition")
        local profile=Content.Formation(g)
        check(profile.id==(wave==1 and "normal" or wave>=3 and wave<=7 and "ember" or "gallery"),
            "the themed formation replaces only waves three through seven")
        g.enemies={} g.player.x=480 g.player.y=312
        local before=g.themeFormationCount
        Director.Formation(g)
        local marked,zombies,mages,hunters=0,0,0,0
        for _,enemy in ipairs(g.enemies) do
            check(enemy.born==-0.25 and not g:HitsWall(enemy.x,enemy.y,24),
                "the themed formation preserves full warnings and safe wall clearance")
            if enemy.themeFormation then marked=marked+1 end
            if enemy.kind=="mage" then
                mages=mages+1
                if profile.id=="ember" then
                    check((enemy.x-480)^2+(enemy.y-312)^2>250^2,"themed mages enter behind the front line")
                end
            end
            if enemy.kind=="zombie" then zombies=zombies+1 end
            if enemy.kind=="hunter" then hunters=hunters+1 end
        end
        check(mages<=Content.SpecialCap(wave) and hunters<=Content.SpecialCap(wave)
            and #g.enemies<=11,"the new deck stays inside shared body and special budgets")
        if profile.id=="ember" then
            check(marked==#g.enemies and marked>0 and zombies>0 and mages>0
                and g.themeFormationCount==before+1,"the new content creates an actual front line and rear mage group")
        else check(marked==0 and g.themeFormationCount==before,"other waves keep their existing formation") end
    end
    g:Start() g.wave=3 g.enemies={} g.player.x=480 g.player.y=312
    for _=1,Content.SpecialCap(g.wave) do g:SpawnEnemy("mage",80,130,false) g:SpawnEnemy("hunter",120,130,false) end
    Director.Formation(g)
    local mages,hunters=0,0
    for _,enemy in ipairs(g.enemies) do
        if enemy.kind=="mage" then mages=mages+1 end
        if enemy.kind=="hunter" then hunters=hunters+1 end
    end
    check(mages==Content.SpecialCap(g.wave) and hunters==Content.SpecialCap(g.wave),
        "pre-existing specials cannot be bypassed by the themed deck")
    g.enemies={} for _=1,64 do g:SpawnEnemy("skeleton",80,130,false) end
    local before=g.themeFormationCount
    Director.Formation(g)
    check(#g.enemies==64 and g.themeFormationCount==before,"a full arena defers the whole themed group")
    g.bountySpawned=false g.formationBeat=2 g.waveTime=g.waveDuration-6
    Director.Frame(g,0)
    check(#g.enemies==64 and not g.bountySpawned,"treasure entry also waits for room in the shared enemy budget")
    table.remove(g.enemies)
    Director.Frame(g,0)
    check(#g.enemies==64 and g.bountySpawned and g.enemies[64].bounty,
        "a deferred treasure enemy enters once a budget slot becomes available")
    g.state="title" g:SetTheme(2) g:Start() g:Finish(true)
    check(g.save.journal.themes.ember_gallery==1 and g.saveDirty,"theme wins record their own stable content ID")
    g:Finish(true) g:RecordJournal("finish")
    check(g.save.journal.themes.ember_gallery==1,"repeated settlement cannot duplicate a theme clear")
    g:Start() g:Finish(false)
    check(g.save.journal.themes.ember_gallery==1,"a failed theme retry retains its earlier clear")
    g.state="title" g:SetTheme(2) g:SetArena(1)
    check(g.theme==1 and g.arena==1,"changing away from a theme's arena visibly returns to free setup")
    g:SetTheme(2) g:SetTheme(1)
    check(g.theme==1 and g.arena==2 and g.starter==3,"leaving a theme retains the visible manual setup")
    local empty=ProgressSave.NormalizeJournal({version=1,contracts={scarce=2}})
    check(empty.themes.ember_gallery==0 and empty.contracts.scarce==2,
        "existing mastery/challenge journals gain empty theme records without losing data")
    check(ProgressSave.NormalizeJournal({themes={ember_gallery="2"}}).themes.ember_gallery==0,
        "malformed theme records are not interpreted as earned clears")
    print("[ContentRules] "..checks.." shared definitions, theme composition, actual formations and records passed")
end

local function checkContracts()
    local checks=0
    local function check(ok,message) assert(ok,message) checks=checks+1 end
    ---@type RunDirectorAPI
    local Director=require "RunDirector"
    local function game(contract,arena)
        local g=Dungeon.New({}) g:SetArena(arena or 1)
        check(g:SetContract(contract),"every contract is available without progression gates")
        g:Start()
        return g
    end
    local function wave(g,n)
        g.wave=n-1 g.waveActive=false g.state="shop"
        check(g:BeginWave(),"contract wave uses the normal begin-wave action")
    end
    local base=game(1)
    local damage=base:WeaponStats(base.loadout[1]).damage
    for arena=1,2 do for contract=1,4 do
        local g=game(contract,arena)
        check(g.player.potions==(contract==2 and 1 or 2) and g.player.maxHp==base.player.maxHp
            and g:WeaponStats(g.loadout[1]).damage==damage,"one selected rule changes no unrelated starting stats")
        check(not g:SetContract(1) and not g:SetContract(0) and not g:SetContract("2"),
            "contract selection cannot replace an active run or accept invalid IDs")
        Survival.EndWave(g)
        check(g.gold==8 and g.shop[1].starterDiscount and g.shop[1].cost==8 and g:BuyShop(1),
            "all contracts keep the guaranteed opening purchase affordable")
        check(g:BeginWave() and g.contract==contract,"normal shopping advances with the selected contract")
        wave(g,4)
        check(#g.enemies==1 and g.enemies[1].elite and not g.enemies[1].contractElite,
            "the existing wave-four elite remains common to all rules")
        wave(g,6)
        check(#g.enemies==(contract==4 and 1 or 0),"only the elite contract adds the wave-six encounter")
        if contract==4 then
            ---@type table
            local elite=g.enemies[1]
            check(elite.elite and elite.contractElite and elite.born==-0.25
                and not g:HitsWall(elite.x,elite.y,elite.r),"the extra elite has a safe spawn and full warning")
            check(g.contractEliteSpawns==1 and not g:BeginWave() and #g.enemies==1,
                "an active wave cannot duplicate the extra encounter")
        end
        g:Start()
        check(g.contract==contract and g.wave==1 and g.contractEliteSpawns==0
            and g.contractHunterReplacements==0,"retry keeps the rule and resets its per-run encounter counts")
        g.state="title" check(g:SetContract(1),"standard mode can be selected again") g:Start()
        check(g.player.potions==2 and g.contract==1,"standard mode restores its original starting supplies")
    end end
    local scarce=game(2)
    scarce.player.hp=20 scarce:Cast("potion")
    local hp=scarce.player.hp scarce:Cast("potion")
    check(scarce.player.potions==0 and scarce.player.hp==hp,"the scarce contract supplies exactly one usable initial potion")
    scarce.state="shop" scarce.waveActive=false scarce.gold=100
    scarce.shop={{type="item",item=Survival.Items[11],cost=16,sold=false}}
    check(scarce:BuyShop(1) and scarce.player.potions==1,"normal purchased medical supplies remain available")
    for arena=1,2 do
        local g=game(3,arena)
        wave(g,3) g.player.x=480 g.player.y=312
        Director.Formation(g)
        local marked,hunters=0,0
        for _,enemy in ipairs(g.enemies) do
            if enemy.contractHunter then marked=marked+1 end
            if enemy.kind=="hunter" then hunters=hunters+1 end
            check(enemy.born==-0.25 and not g:HitsWall(enemy.x,enemy.y,24),
                "replacement hunters keep the original warning and collision clearance")
        end
        check(marked==1 and g.contractHunterReplacements==1 and hunters<=3 and #g.enemies<=8,
            "a formation replaces one ordinary member without adding bodies or bypassing hunter budget")
        wave(g,3) g.player.x=480 g.player.y=312
        for _=1,3 do g:SpawnEnemy("hunter",80,130,false) end
        Director.Formation(g)
        hunters=0 for _,enemy in ipairs(g.enemies) do if enemy.kind=="hunter" then hunters=hunters+1 end end
        check(hunters==3 and g.contractHunterReplacements==1,"a saturated hunter budget defers replacement")
        wave(g,3)
        for _=1,64 do g:SpawnEnemy("skeleton",80,130,false) end
        Director.Formation(g)
        check(#g.enemies==64 and g.contractHunterReplacements==1,"a full arena cannot gain extra challenge bodies")
        for _,n in ipairs({1,8}) do
            wave(g,n) g.enemies={} g.player.x=480 g.player.y=312
            Director.Formation(g)
            check(g.contractHunterReplacements==1,"opening and final waves do not receive replacement hunters")
        end
    end
    local saved={journal=ProgressSave.NormalizeJournal({})}
    for contract=2,4 do
        local g=Dungeon.New(saved) g:SetContract(contract) g:Start() g:Finish(true)
        local id=Survival.Contracts[contract].id
        check(g.save.journal.contracts[id]==1 and g.saveDirty,"challenge wins record the selected rule once")
        g:Finish(true) g:RecordJournal("finish")
        check(g.save.journal.contracts[id]==1,"repeated settlement cannot duplicate a challenge clear")
        g:Start() g:Finish(false)
        check(g.save.journal.contracts[id]==1,"losing a retry preserves the previous challenge clear")
        saved=g.save
    end
    check(saved.journal.contracts.scarce==1 and saved.journal.contracts.hunters==1 and saved.journal.contracts.elite==1,
        "independent contracts retain independent records across runs")
    print("[ContractRules] "..checks.." independent rules, safe encounters, economy, retries and clear records passed")
end

local function checkJournal()
    local checks=0
    local function check(ok,message) assert(ok,message) checks=checks+1 end
    local bounded=Dungeon.New({gold=0/0,runs=math.huge,clears=1e99,kills=-math.huge,
        bestWave=1e99,bestFloor=math.huge,hp="3",atk=-1})
    print("[ProgressNumbers] "..cjson.encode(bounded.save))
    local roundTrip=cjson.decode(cjson.encode(bounded.save))
    check(roundTrip.gold==0 and roundTrip.runs==100000000 and roundTrip.clears==100000000
        and roundTrip.kills==0 and roundTrip.bestWave==8 and roundTrip.bestFloor==5
        and roundTrip.hp==0 and roundTrip.atk==0,
        "legacy totals reject NaN and bound extreme values before native integer conversion")
    local legacy=Dungeon.New({runs=7,clears=3,bestWave=8})
    check(legacy.save.runs==7 and legacy.save.clears==3 and not legacy.save.journal.cores.sword_cleave.formed,
        "old totals survive migration without inventing historical core records")
    local malformed=ProgressSave.NormalizeJournal({cores={sword_cleave={formed="yes",clears=-3},
        bow_base={clears=math.huge},staff_base=false},roles="bad",arenas={gallery=0/0},feats={guard=1},
        contracts={scarce=-2,hunters="3",elite=math.huge}})
    print("[JournalNormalization] "..cjson.encode(malformed))
    local encoded= cjson.decode(cjson.encode(malformed))
    check(encoded.arenas.gallery==0 and encoded.cores.bow_base.clears==1000000,
        "serialized counters also reject NaN and cannot expose a native integer sentinel")
    check(encoded.contracts.scarce==0 and encoded.contracts.hunters==0 and encoded.contracts.elite==1000000,
        "challenge clear counters follow the same bounded migration rules")
    check(not malformed.cores.sword_cleave.formed and malformed.cores.bow_base.clears==1000000
        and malformed.roles.balanced==0 and malformed.arenas.gallery==0 and not malformed.feats.guard,
        "malformed nested data is bounded and cannot turn truthy strings into achievements")
    for _,value in ipairs({false,3,"bad"}) do
        check(ProgressSave.NormalizeJournal(value).version==1,"nonobject journals load as empty records")
    end
    local old={journal=ProgressSave.NormalizeJournal({})}
    local copy=Dungeon.New(old) copy.save.journal.cores.sword_cleave.formed=true
    check(not old.journal.cores.sword_cleave.formed,"normalization deep-copies nested progress")
    local function prepared(kind,route,saved,role,arena)
        local run=Dungeon.New(saved or {}) run:SetWeapon(kind) run.role=role or 1 run:SetArena(arena or 1) run:Start()
        run.state="shop" run.waveActive=false run.loadout[1].tier=2 run.forgeVouchers=1
        local recipe=run:RecipeStatus(kind,route)
        run.items={recipe.item}
        check(run:EvolveWeapon(kind,route),"fixture activates through the real recipe action")
        return run
    end
    for _,build in ipairs({{1,"cleave","sword_cleave"},{1,"breaker","sword_breaker"},{2,"base","bow_base"},{3,"base","staff_base"}}) do
        local run=prepared(build[1],build[2])
        ---@type JournalCoreRecord
        local record=run.save.journal.cores[build[3]]
        check(record.formed and record.clears==0 and #run.journalNewGoals==1 and run.saveDirty,
            "each actual evolution immediately records only its own discovery")
        local gold,damage=run.gold,run:WeaponStats(run.loadout[1]).damage
        check(not run:RecordJournal("core") and run.gold==gold and run:WeaponStats(run.loadout[1]).damage==damage,
            "repeated record updates add no currencies or combat stats")
        run:Finish(false)
        check(record.clears==0 and run.save.journal.roles.balanced==0,"a failed run grants no clear credit")
        run:Start()
        check(run.save.journal.cores[build[3]].formed and run.saveDirty and #run.journalNewGoals==0
            and not run.weaponEvolutions[build[1]],"retry preserves pending discovery and resets earned power/notices")
    end
    local run=prepared(1,"cleave")
    run:Finish(true)
    check(run.save.journal.cores.sword_cleave.clears==1 and run.save.journal.roles.balanced==1,
        "a win credits the actually equipped core and role")
    run:Finish(true) run:RecordJournal("finish")
    check(run.save.journal.cores.sword_cleave.clears==1,"repeated settlement cannot duplicate journal wins")
    run=prepared(2,"base",run.save,2,2) run:Finish(true)
    local goals=run:MasteryGoals()
    check(goals[5].done and goals[8].done and goals[9].done,
        "two distinct cores, gallery win and two distinct roles complete their exact goals")
    local rich=run.save
    run=prepared(1,"breaker") run.loadout={{kind=2,tier=1,cd=0,angle=0}} run:Finish(true)
    check(run.save.journal.cores.sword_breaker.clears==0 and run.save.journal.cores.sword_breaker.formed
        and run.save.journal.roles.balanced==1,"selling every core weapon prevents false core-carry win credit")
    run=Dungeon.New({}) run:Start()
    for wave=1,3 do
        run.wave=wave*2-1 run.waveTime=30 run.waveDuration=40 run.waveActive=true run.state="playing"
        Trials.BeginWave(run)
        Survival.Pickup(run,{kind="material",value=10,treasure=true,x=run.player.x,y=run.player.y})
        check(run:RequestExit(),"the mastery fixture requests the actual objective exit")
        for _=1,18 do Trials.Frame(run,0.034) end
        check(run.trialExits==wave and run.save.journal.feats.threeExits==(wave==3),
            "only the third completed exit in one run grants the shortcut goal")
        Trials.Frame(run,0.034)
        check(run.trialExits==wave,"one exit cannot be counted again")
    end
    run:Start()
    check(run.trialExits==0 and run.save.journal.feats.threeExits,"per-run exit count resets while its record persists")
    print("[JournalRules] "..checks.." migration, discovery, distinct wins, no power rewards and exit checks passed")
    return rich
end

local function checkProgressSave(rich)
    local path="qa-shadow-progress-"..os.time()..".json"
    local function writeFixture(destination,value)
        local file=File(destination,FILE_WRITE)
        assert(file and file:IsOpen(),"native save fixture opens")
        assert(file:WriteString(value),"native save fixture writes")
        file:Close()
    end
    local function readFixture(destination)
        local file=File(destination,FILE_READ)
        assert(file and file:IsOpen(),"native save fixture reopens")
        local value=file:ReadString() file:Close()
        return value
    end
    writeFixture(path,cjson.encode({runs=7,bestWave=3}))
    local saved,generation=ProgressSave.Load(path)
    assert(saved.runs==7 and generation==0,"native legacy progress loads")
    assert(Dungeon.New(saved).save.journal.contracts.scarce==0,"legacy saves have no invented challenge clears")
    rich.journal.contracts={scarce=1,hunters=2,elite=3} -- isolated serialization fixture
    rich.journal.themes.ember_gallery=2
    generation=assert(ProgressSave.Write(path,{runs=8,bestWave=3,journal=rich.journal},generation))
    local newer=ProgressSave.NormalizeJournal(rich.journal) newer.cores.bow_base.clears=2 newer.contracts.elite=4
    newer.themes.ember_gallery=3
    generation=assert(ProgressSave.Write(path,{runs=9,bestWave=4,journal=newer},generation))
    saved=ProgressSave.Load(path)
    assert(saved.runs==9 and saved.bestWave==4,"native reader selects the newest verified save")
    local restored=Dungeon.New(saved)
    assert(restored.save.journal.cores.bow_base.clears==2 and restored:MasteryGoals()[5].done,
        "a fresh game restores nested journal counts and completed milestones from the newest slot")
    assert(restored.save.journal.contracts.elite==4,"newest challenge counters survive native save/load")
    assert(restored.save.journal.themes.ember_gallery==3,"newest theme clears survive native save/load")
    writeFixture(path.."."..(generation%2),"{\"generation\":2,")
    saved,generation=ProgressSave.Load(path)
    assert(saved.runs==8 and generation==1,"native reader recovers from an interrupted write")
    restored=Dungeon.New(saved)
    assert(restored.save.journal.cores.bow_base.clears==1 and restored.save.journal.cores.sword_cleave.clears==1,
        "corrupt-slot recovery also restores the earlier intact mastery journal")
    assert(restored.save.journal.contracts.elite==3 and restored.save.journal.contracts.hunters==2,
        "corrupt-slot recovery restores the earlier challenge records too")
    assert(restored.save.journal.themes.ember_gallery==2,"theme records recover with the earlier valid slot")
    -- This is syntactically valid JSON but cannot advance exactly as a JSON
    -- double. Loading it must not send the writer back into its healthy slot.
    writeFixture(path..".0",'{"generation":9007199254740992,"progress":{"runs":99}}')
    saved,generation=ProgressSave.Load(path)
    print("[ProgressGeneration] "..cjson.encode({loadedRuns=saved.runs,generation=generation,nextGeneration=generation+1}))
    assert(saved.runs==8 and generation==1,"unsafe JSON generation cannot replace the intact earlier save")
    local checks=1
    local function check(ok,message) assert(ok,message) checks=checks+1 end
    for _,raw in ipairs({'1e100','-2','0','2.5','3','"4"','true','null','1e999','NaN'}) do
        writeFixture(path..".0",'{"generation":'..raw..',"progress":{"runs":99}}')
        saved,generation=ProgressSave.Load(path)
        check(saved.runs==8 and generation==1,"malformed, unsafe and wrong-parity generations fall back to the healthy slot")
    end
    local before0,before1=readFixture(path..".0"),readFixture(path..".1")
    for _,fixture in ipairs({{}, {value="2"},{value=false},{value=-1},{value=1.5},
        {value=0/0},{value=math.huge},{value=9007199254740992}}) do
        local written,reason=ProgressSave.Write(path,{runs=10},fixture.value)
        check(written==nil and reason=="invalid_generation","invalid write generations fail before opening a slot")
        check(readFixture(path..".0")==before0 and readFixture(path..".1")==before1,
            "rejected writes cannot truncate either existing native slot")
    end
    generation=assert(ProgressSave.Write(path,{runs=9,journal=rich.journal},1))
    saved=ProgressSave.Load(path)
    check(generation==2 and saved.runs==9 and readFixture(path..".1")==before1,
        "a valid write recovers from malformed newest metadata without touching the backup")
    -- Last exact JSON integer is readable, and exhaustion refuses to destroy it.
    local limit=9007199254740991
    generation=assert(ProgressSave.Write(path,{runs=10},limit-1))
    saved,generation=ProgressSave.Load(path)
    check(generation==limit and saved.runs==10,"the last exact JSON generation round-trips natively")
    before0,before1=readFixture(path..".0"),readFixture(path..".1")
    local written,reason=ProgressSave.Write(path,{runs=11},generation)
    check(written==nil and reason=="generation_exhausted"
        and readFixture(path..".0")==before0 and readFixture(path..".1")==before1,
        "generation exhaustion retains both files instead of rounding into an unsafe write")
    print("[ProgressGenerationChecks] "..checks.." native fallback, guarded writes and exact JSON boundary checks passed")
    for _,suffix in ipairs({"",".0",".1"}) do fileSystem:Delete(path..suffix) end
    print("[ProgressSaveChecks] native legacy, alternating slots and corrupt slot recovery passed")
    print("[JournalSave] native nested round trip and corrupt-slot recovery passed")
end

DungeonApp.onReady=function()
    interface() sword() rules() recipes() layout()
    require "qa/Counterplay"
    require "qa/CameraRules"
    require "qa/ObjectiveRules"
    checkContracts()
    checkContent()
    checkProgressSave(checkJournal())
    print("[IterationChecks] input, combat, engagement rules and native layouts completed")
end

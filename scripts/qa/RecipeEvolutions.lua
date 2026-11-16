require "main"
---@type DungeonModuleAPI
local Dungeon=require "Dungeon"
---@type SurvivorRulesAPI
local Survival=require "Survival"
---@type WeaponEvolutionsAPI
local Recipes=require "WeaponEvolutions"
DungeonApp.onReady=function()
    DungeonApp.testing=true
    local checks=0
    local function check(ok,msg) assert(ok,msg) checks=checks+1 end
    local function game(kind)
        local g=Dungeon.New({}) g:SetWeapon(kind or 1) g:Start()
        g.enemies={} g.spawnTimer=999 g.player.x=400 g.player.y=300 g.player.crit=0
        return g
    end
    local function prepared(kind)
        local g=game(kind) g.state="shop" g.waveActive=false
        g.loadout={{kind=kind,tier=2,cd=0,angle=0}}
        g.items={Recipes.Definitions[kind].item} g.forgeVouchers=1
        return g
    end
    for kind=1,3 do
        local g=prepared(kind)
        local hp,haste,gold=g.player.maxHp,g.player.haste,g.gold
        check(g:RecipeStatus(kind).canEvolve,"complete recipe offers evolution")
        check(g:EvolveWeapon(kind) and g.forgeVouchers==0 and g.weaponEvolutions[kind],"one voucher unlocks matching kind")
        check(#g.loadout==1 and g.loadout[1].tier==2 and #g.items==1,"evolution preserves weapon and relic")
        check(g.player.maxHp==hp and g.player.haste==haste and g.gold==gold,"evolution does not reapply relic mods or charge materials")
        check(not g:EvolveWeapon(kind) and #g.recipeUnlocks==1,"duplicate evolution cannot spend or duplicate reward")
        g.loadout={{kind=kind%3+1,tier=1,cd=0,angle=0}}
        check(g:RecipeStatus(kind).unlocked and g:RecipeStatus(kind).tier==0,"selling evolved kind keeps the run unlock")
        check(Survival.AddWeapon(g,kind,1) and g.weaponEvolutions[kind],"new same-kind weapons inherit the run unlock")
        g:Start()
        check(not g.weaponEvolutions[kind] and #g.recipeUnlocks==0 and g.recipeStats.cleaves==0,"restart clears recipe progression")
        g=prepared(kind) g.loadout[1].tier=1
        check(not g:EvolveWeapon(kind) and g.forgeVouchers==1,"tier I alone cannot activate a recipe")
        g=prepared(kind) g.items={}
        check(not g:EvolveWeapon(kind) and g.forgeVouchers==1,"missing relic preserves voucher")
        g=prepared(kind) g.forgeVouchers=0
        check(not g:EvolveWeapon(kind) and not g.weaponEvolutions[kind],"missing voucher prevents evolution")
        g=prepared(kind) g.state="playing"
        check(not g:EvolveWeapon(kind) and g.forgeVouchers==1,"combat cannot evolve")
    end
    for kind=1,3 do
        local g=prepared(kind)
        g.wave=7
        check(g:EvolveWeapon(kind) and #g.effects==0 and #g.sfx==0,
            "shop unlock waits for combat before issuing its audiovisual cue")
        check(g:BeginWave() and #g.effects==1 and g.effects[1].kind=="evolve"
            and g.effects[1].x==g.player.x and g.effects[1].y==g.player.y
            and g.floats[1].text:find(Recipes.Definitions[kind].name,1,true)
            and #g.sfx==1 and g.sfx[1].kind=="evolve",
            "each core gets one cue at the actual combat spawn")
        check(g.banner:find("最终波",1,true),"the evolution cue preserves the boss warning")
    end
    local cue=prepared(1)
    check(cue:EvolveWeapon(1) and cue:BeginWave(),"an earlier shop unlock starts the next wave")
    Survival.EndWave(cue) cue.sfx={}
    check(cue:BeginWave() and #cue.effects==0 and #cue.floats==0 and #cue.sfx==0,
        "an existing core does not replay its first-wave cue")
    cue=prepared(1)
    check(cue:EvolveWeapon(1),"fixture unlocks the sword core")
    cue.loadout={{kind=2,tier=1,cd=0,angle=0}}
    check(cue:BeginWave() and #cue.effects==0 and #cue.sfx==0,"an unequipped core does not announce activation")
    local g=prepared(1)
    for _,kind in ipairs({0,4,-1,1.5,"bow",false}) do
        check(not g:EvolveWeapon(kind) and g.forgeVouchers==1,"invalid recipe kind is safe")
    end
    check(not g:EvolveWeapon(nil),"missing recipe kind is safe")
    g=prepared(1) g:EvolveWeapon(1)
    g.loadout[#g.loadout+1]={kind=2,tier=2,cd=0,angle=0}
    g.items[#g.items+1]=Recipes.Definitions[2].item g.forgeVouchers=1
    check(not g:RecipeStatus(2).canEvolve and not g:EvolveWeapon(2),"a run chooses one distinct recipe core")
    check(g.forgeVouchers==1 and #g.recipeUnlocks==1,"another complete recipe cannot consume a voucher after commitment")
    check(Survival.AddWeapon(g,3,1) and #g.loadout==3,"core choice leaves ordinary weapon mixing available")
    g.starter=2
    check(not Survival.GenerateOffer(g,1).recipeHint,"another chosen core stops unusable starter recipe supply")

    -- Finishing the first wave with no drops still affords a real fusion.
    for kind=1,3 do
        local firstShop=game(kind)
        Survival.EndWave(firstShop)
        check(firstShop.gold==8 and firstShop.shop[1].cost==8,"first wave base payout covers starter offer")
        check(firstShop.shop[1].starterDiscount and firstShop.shop[1].kind==kind,"starter offer matches equipped weapon")
        check(firstShop:BuyShop(1) and firstShop.gold==0 and firstShop:RecipeStatus(kind).tier==2,
            "starter purchase reaches tier II without a kill or voucher")
    end
    local hybrid=game(2)
    Survival.EndWave(hybrid)
    check(hybrid.shop[2].kind==1 and hybrid.shop[2].cost==8,"bow can buy a melee sidearm with the opening budget")
    check(hybrid:BuyShop(2) and hybrid.gold==0 and not hybrid:BuyShop(1),
        "the baseline budget buys melee cover or bow fusion")
    check(hybrid:BeginWave() and #hybrid.loadout==2 and hybrid.loadout[1].kind==2
        and hybrid.loadout[1].tier==1 and hybrid.loadout[2].kind==1,
        "the sword and base bow both carry into wave two")
    Survival.EndWave(hybrid)
    check(hybrid.shop[1].kind==2 and hybrid.shop[1].cost==19,
        "the hybrid route can still pursue its bow upgrade later at normal price")
    local refreshedBow=game(2)
    Survival.EndWave(refreshedBow)
    check(refreshedBow:RerollShop() and not refreshedBow.shop[2].starterDiscount,
        "refreshing does not regenerate the discounted melee sidearm")
    local firstReroll=game(1)
    Survival.EndWave(firstReroll)
    check(firstReroll:RerollShop() and firstReroll.shop[1].cost==16 and not firstReroll.shop[1].starterDiscount,
        "refreshing an unlocked starter offer does not repeat the discount")

    -- Regular recipe supply uses normal prices and respects existing locks.
    for kind=1,3 do
        g=game(kind) g.state="shop" g.waveActive=false g.gold=1000
        local offer=Survival.GenerateOffer(g,1)
        check(offer.type=="weapon" and offer.kind==kind and offer.recipeHint,"supply offers missing starter copy")
        g.shop={offer}
        local before=g.gold
        check(g:BuyShop(1) and g.loadout[1].tier==2 and g.gold==before-offer.cost,"supply copy must be bought and really fuses")
        offer=Survival.GenerateOffer(g,1) g.shop={offer}
        check(offer.type=="item" and offer.item.name==Recipes.Definitions[kind].item and offer.recipeHint,"supply follows into missing catalyst")
        check(g:BuyShop(1) and g:RecipeStatus(kind).itemReady,"real item purchase satisfies recipe")
        local locked={type="weapon",kind=kind,tier=1,cost=15,locked=true,sold=false}
        g.shop={locked,{type="item",item=Survival.Items[1],cost=12,locked=false,sold=false}}
        check(g:RerollShop() and g.shop[1]==locked,"recipe supply does not overwrite locked offers")
    end

    -- Same real attacks, no crit, no injected damage into the compared targets.
    for _,enabled in ipairs({false,true}) do
        g=prepared(1) if enabled then check(g:EvolveWeapon(1),"sword recipe fixture activates") end
        g.state="playing"
        local rear=g:SpawnEnemy("zombie",280,300,false) rear.hp=1000 rear.maxHp=1000
        local distant=g:SpawnEnemy("zombie",650,300,false)
        local remote=distant.hp
        for _=1,2 do g:Attack(0,g.loadout[1]) end
        check(rear.hp==1000,"two sword attacks do not release a rear cleave")
        g:Attack(0,g.loadout[1])
        check((enabled and rear.hp<1000) or (not enabled and rear.hp==1000),"third attack cleaves behind only with recipe")
        check(distant.hp==remote,"cleave cannot hit distant enemies")
        print("[RecipeScenario] "..cjson.encode({kind=1,enabled=enabled,rearDamage=1000-rear.hp,procs=g.recipeStats.cleaves}))
        if enabled then
            for _=1,20 do g:Attack(0,g.loadout[1]) end
            check(g.recipeStats.cleaves==1 and g.weaponEvolutionProgress[1]==3,"multiple slots cannot bypass cleave cooldown")
            g.runTime=0.45 g:Attack(0,g.loadout[1])
            check(g.recipeStats.cleaves==2,"stored cleave releases on next eligible sword attack")
        end
    end
    g=prepared(1) g:EvolveWeapon(1) g.state="playing" g.player.x=160 g.player.y=312
    local sheltered=g:SpawnEnemy("zombie",290,312,false) local shelterHp=sheltered.hp
    for _=1,3 do g:Attack(0,g.loadout[1]) end
    check(sheltered.hp==shelterHp,"cleave respects the side pillar")

    for _,enabled in ipairs({false,true}) do
        g=prepared(2) if enabled then check(g:EvolveWeapon(2),"bow recipe fixture activates") end
        g.state="playing"
        local targets={}
        for _,point in ipairs({{480,300},{500,355},{440,410}}) do
            local enemy=g:SpawnEnemy("zombie",point[1],point[2],false)
            enemy.hp=200 enemy.maxHp=200 targets[#targets+1]=enemy
        end
        g:Shoot("arrow",0,100,1)
        for _=1,70 do g:UpdateShots(0.034) end
        local damaged=0
        for _,enemy in ipairs(targets) do if enemy.hp<200 then damaged=damaged+1 end end
        check(damaged==(enabled and 3 or 1),"real swept arrow reaches distinct targets only through bounded ricochets")
        check(#g.shots==0 and g.recipeStats.bounces==(enabled and 2 or 0),"ricochets terminate at two extra hits")
        if enabled then check(targets[1].hp==100 and targets[2].hp==125 and targets[3].hp==144,"ricochet damage attenuates and never hits same target twice") end
        print("[RecipeScenario] "..cjson.encode({kind=2,enabled=enabled,targetsHit=damaged,bounces=g.recipeStats.bounces}))
    end
    g=prepared(2) g:EvolveWeapon(2) g.state="playing"
    local guidedTargets={}
    for _,point in ipairs({{480,300},{500,355},{440,410},{360,380}}) do
        local enemy=g:SpawnEnemy("zombie",point[1],point[2],false)
        enemy.hp=200 guidedTargets[#guidedTargets+1]=enemy
    end
    g:Shoot("arrow",0,100,2) local guided=g.shots[1]
    for _=1,90 do g:UpdateShots(0.034) end
    check(guidedTargets[1].hp==100 and guidedTargets[2].hp==100,"guided penetration preserves full damage in the original hit budget")
    check(guidedTargets[3].hp==125 and guidedTargets[4].hp==144,"two extra bounces extend the original penetration budget")
    check(guided.bounces==2 and g.recipeStats.bounces==3 and #g.shots==0,"one guided penetration plus two extra bounces remains finite")
    print("[RecipeScenario] "..cjson.encode({kind=2,enabled=true,normalPierce=2,targetsHit=4,redirects=g.recipeStats.bounces,extraBounces=guided.bounces}))
    g=prepared(2) g:EvolveWeapon(2) g.state="playing" g.player.x=160 g.player.y=312
    local previous=g:SpawnEnemy("skeleton",150,312,false)
    local blocked=g:SpawnEnemy("zombie",290,312,false)
    local warning=g:SpawnEnemy("bat",170,320,false) warning.born=-0.25
    g:Shoot("arrow",0,30,1)
    local shot=g.shots[1] shot.hits[previous]=true
    check(not Recipes.Bounce(g,shot,previous,160,312),"ricochet ignores warning enemies and targets behind walls")
    blocked.x=600 blocked.y=312
    check(not Recipes.Bounce(g,shot,previous,160,312),"ricochet cannot search beyond its range")

    for _,enabled in ipairs({false,true}) do
        g=prepared(3) if enabled then check(g:EvolveWeapon(3),"staff recipe fixture activates") end
        g.state="playing"
        local source=g:SpawnEnemy("zombie",420,300,false)
        source.hp=1 source.burnTime=0.01 source.burnDamage=100
        local targets={}
        for i=1,7 do
            local enemy=g:SpawnEnemy("zombie",430+i*7,300,false)
            enemy.hp=1000 targets[i]=enemy
        end
        targets[1].burnDamage=200 targets[1].burnTime=10
        local warning=g:SpawnEnemy("bat",425,290,false) warning.born=-0.25
        g:UpdateEnemy(source,0.034)
        check(source.dead,"final active burning frame can kill the source")
        local newlyBurning=0
        for i=2,7 do if targets[i].burnTime>0 then newlyBurning=newlyBurning+1 end end
        check(newlyBurning==(enabled and 4 or 0),"burning death spreads only to five nearest eligible enemies")
        check(targets[1].burnDamage==200 and targets[1].burnTime==10,"spread does not weaken a stronger existing flame")
        check(targets[2].hp==1000 and warning.burnTime==0,"spread is DOT setup, not instant or invisible-enemy damage")
        if enabled then check(targets[2].burnDamage==75 and targets[2].burnTime==3,"spread inherits attenuated burn for three seconds") end
        print("[RecipeScenario] "..cjson.encode({kind=3,enabled=enabled,newlyBurning=newlyBurning,spreads=g.recipeStats.spreads}))
    end
    g=prepared(3) g:EvolveWeapon(3) g.state="playing"
    local source=g:SpawnEnemy("skeleton",160,312,false)
    source.burnTime=3 source.burnDamage=20
    local shielded=g:SpawnEnemy("skeleton",265,312,false)
    g:Kill(source)
    check(shielded.burnTime==0,"spreading fire cannot cross a pillar")
    g=prepared(3) g:EvolveWeapon(3) g.state="playing"
    g.loadout={{kind=1,tier=1,cd=0,angle=0}}
    source=g:SpawnEnemy("skeleton",420,300,false) source.burnTime=3 source.burnDamage=20
    local target=g:SpawnEnemy("skeleton",450,300,false)
    g:Kill(source)
    check(target.burnTime==0,"selling all staves suspends the fire recipe until a staff is equipped again")
    local original=DungeonApp.game
    for kind=1,3 do
        g=prepared(kind) g:EvolveWeapon(kind) g.state="playing"
        g:Effect(400,300,160,"cleave") g:Effect(430,300,19,"ricochet") g:Effect(460,300,110,"spread")
        g:Shoot("arrow",0,30,1) g.shots[1].bounces=1
        DungeonApp.game=g HandleDungeonRender()
        check(true,"native draw path accepts evolved weapon effects")
    end
    g=game(1) g.state="title" g:SetArena(2) g:Start()
    g.wave=7 g.waveActive=false g.state="shop" g:BeginWave()
    local guardian=g.enemies[1] guardian.born=0.5 guardian.bossCd=0
    g:UpdateEnemy(guardian,0.01)
    DungeonApp.game=g HandleDungeonRender()
    while guardian.windup>0 or guardian.charge>0 do g:UpdateEnemy(guardian,0.01) end
    check(guardian.bossRecovery>0,"native recovery drawing uses the real post-charge phase")
    HandleDungeonRender()
    print("[BossVariantDraw] actual charge warning and recovery label callbacks passed; pixels require separate inspection")
    DungeonApp.game=original
    local heavy=prepared(1)
    local normalStats=heavy:WeaponStats(heavy.loadout[1])
    local offer=Survival.GenerateOffer(heavy,1)
    offer.locked=true
    heavy.shop={offer}
    local beforeRevision=heavy.shopRevision
    check(heavy:SelectSwordRoute("breaker") and heavy.shop[1]==offer and offer.locked and heavy.shopRevision>beforeRevision,
        "selecting the sword route updates the plan without replacing existing goods")
    check(heavy:RecipeStatus(1).name=="破阵重斩" and not heavy:RecipeStatus(1).itemReady,
        "the heavy route requires its own relic")
    check(heavy:WeaponStats(heavy.loadout[1]).damage==normalStats.damage,
        "choosing a route alone grants no combat stats")
    local heavyOffer=Survival.GenerateOffer(heavy,1)
    check(heavyOffer.item.name=="磨刀石" and heavyOffer.cost==20+heavy.wave*2,
        "future normal-price supply follows the selected heavy route")
    heavy.items={"磨刀石"}
    check(heavy:EvolveWeapon(1,"breaker") and heavy.forgeVouchers==0,
        "the complete heavy recipe spends one real voucher")
    local heavyStats=heavy:WeaponStats(heavy.loadout[1])
    check(math.abs(heavyStats.damage/normalStats.damage-1.9)<0.00001
        and math.abs(heavyStats.cooldown/normalStats.cooldown-1.35)<0.00001,
        "heavy swords exchange a longer cooldown for stronger hits")
    heavy.forgeVouchers=1
    check(not heavy:SelectSwordRoute("cleave") and not heavy:EvolveWeapon(1,"cleave")
        and heavy.forgeVouchers==1 and #heavy.recipeUnlocks==1,
        "the two sword routes share the existing one-core limit")
    check(not heavy:RecipeStatus(1,"cleave").unlocked and heavy:RecipeStatus(1).unlocked,
        "only the actually selected sword route is shown as active")
    ---@type table[]
    local mixedWeapons={{kind=2,tier=1,cd=0,angle=0}}
    heavy.loadout=mixedWeapons
    check(heavy:RecipeStatus(1).tier==0 and heavy:RecipeStatus(1).unlocked,
        "selling the swords retains the selected run core")
    check(Survival.AddWeapon(heavy,1,1) and heavy:WeaponStats(heavy.loadout[2]).heavy,
        "a new sword inherits the selected heavy core")
    check(not heavy:WeaponStats(heavy.loadout[1]).heavy,"a mixed bow keeps its own attack stats")
    heavy:Start()
    check(heavy.swordRecipeRoute=="breaker" and #heavy.recipeUnlocks==0 and not heavy.weaponEvolutions[1]
        and not heavy:WeaponStats(heavy.loadout[1]).heavy and heavy.recipeStats.heavySwings==0,
        "retry keeps the desired route while resetting all earned core power")
    heavy.state="shop" heavy.waveActive=false
    for _,route in ipairs({"unknown",0,false}) do
        check(not heavy:SelectSwordRoute(route) and not heavy:EvolveWeapon(1,route),
            "invalid sword routes cannot change progress or spend a voucher")
    end
    check(not heavy:EvolveWeapon(2,"breaker"),"the heavy branch cannot be assigned to bows")
    heavy.state="playing"
    check(not heavy:SelectSwordRoute("cleave"),"route selection waits for a shop")

    heavy=prepared(1) heavy.items={"磨刀石"}
    check(heavy:EvolveWeapon(1,"breaker"),"the strike fixture activates through the public recipe action")
    heavy.state="playing"
    local front=heavy:SpawnEnemy("zombie",490,300,false) front.hp=1000 front.maxHp=1000
    local side=heavy:SpawnEnemy("zombie",400,390,false) side.hp=1000 side.maxHp=1000
    local behind=heavy:SpawnEnemy("zombie",310,300,false) behind.hp=1000 behind.maxHp=1000
    local diagonal=heavy:SpawnEnemy("zombie",400+90/math.sqrt(2),300+90/math.sqrt(2),false)
    diagonal.hp=1000 diagonal.maxHp=1000
    local otherDiagonal=heavy:SpawnEnemy("zombie",400+90/math.sqrt(2),300-90/math.sqrt(2),false)
    otherDiagonal.hp=1000 otherDiagonal.maxHp=1000
    local hidden=heavy:SpawnEnemy("zombie",480,300,false) hidden.born=-0.25
    local hiddenHp=hidden.hp
    heavy:Attack(0,heavy.loadout[1])
    local swing=heavy.loadout[1].swing
    check(swing.heavy and swing.halfArc>0.45 and swing.halfArc<1.30 and swing.windup>0.14,
        "the heavy attack uses a narrow arc and a visible charge")
    local Feel=require "CombatFeel"
    Feel.UpdateSwords(heavy,0.1)
    check(front.hp==1000,"the charge phase deals no early damage")
    DungeonApp.game=heavy HandleDungeonRender()
    for _=1,6 do Feel.UpdateSwords(heavy,0.034) end
    check(front.hp<1000 and side.hp==1000 and behind.hp==1000 and hidden.hp==hiddenHp,
        "the swept heavy strike hits the front and respects its arc and warning immunity")
    check(diagonal.hp<1000 and otherDiagonal.hp<1000,
        "the heavy blade catches enemy circles on both front diagonals without reaching the side or rear")
    local afterFirst=front.hp
    for _=1,5 do Feel.UpdateSwords(heavy,0.034) end
    check(front.hp==afterFirst and heavy.recipeStats.heavySwings==1 and heavy.recipeStats.cleaves==0,
        "a heavy swing hits each target once and never releases the other route's cleave")
    heavy:Attack(0,heavy.loadout[1]) Feel.UpdateSwords(heavy,0.2)
    DungeonApp.game=heavy HandleDungeonRender()
    DungeonApp.game=original
    heavy=prepared(1) heavy.items={"磨刀石"} heavy:EvolveWeapon(1,"breaker")
    heavy.state="playing" heavy.player.x=160 heavy.player.y=312
    local protected=heavy:SpawnEnemy("zombie",260,312,false)
    local protectedHp=protected.hp
    heavy:Attack(0,heavy.loadout[1])
    for _=1,12 do Feel.UpdateSwords(heavy,0.034) end
    check(protected.hp==protectedHp,"the heavy blade stops at a real pillar")

    ---@type table<string, table<string, number>>
    local results={cleave={},breaker_before={},breaker={}}
    for _,route in ipairs({"cleave","breaker_before","breaker"}) do
        for _,scenario in ipairs({"boss","surround"}) do
            local selected=route=="breaker_before" and "breaker" or route
            local run=prepared(1) run.items={} run.gold=1000
            run.shop={{type="item",item=Survival.Items[2],cost=22+run.wave*2,sold=false},
                {type="item",item=Survival.Items[12],cost=20+run.wave*2,sold=false}}
            check(run:BuyShop(1) and run:BuyShop(2) and run:SelectSwordRoute(selected) and run:EvolveWeapon(1),
                "each benchmark buys the same relics and spends the same voucher")
            run.state="playing"
            local count=scenario=="boss" and 1 or 8
            for i=1,count do
                local angle=count==1 and 0 or (i-1)*math.pi/4
                local enemy=run:SpawnEnemy(scenario=="boss" and "boss" or "zombie",
                    run.player.x+math.cos(angle)*100,run.player.y+math.sin(angle)*100,false)
                enemy.hp=scenario=="boss" and 1800 or 220 enemy.maxHp=enemy.hp
            end
            local elapsed=0
            while run.kills<count and elapsed<40 do
                local dt=0.01
                run.time=run.time+dt run.runTime=run.runTime+dt
                local weapon=run.loadout[1]
                weapon.cd=math.max(0,weapon.cd-dt)
                if weapon.cd<=0 then
                    local target=run:Nearest(run:WeaponStats(weapon).targetRange)
                    if target then
                        run:Attack(math.atan(target.y-run.player.y,target.x-run.player.x),weapon)
                        -- Reproduce only the previous arc in an isolated fixture;
                        -- damage, cadence, charge, targets and hit code are identical.
                        if route=="breaker_before" then weapon.swing.halfArc=0.45 end
                    end
                end
                Feel.UpdateSwords(run,dt)
                elapsed=elapsed+dt
            end
            check(run.kills==count,"both sword routes finish the fixed-target benchmark")
            results[route][scenario]=elapsed
            print("[SwordBranchBenchmark] "..cjson.encode({route=route,scenario=scenario,seconds=elapsed,
                kills=run.kills,spent=1000-run.gold,heavySwings=run.recipeStats.heavySwings,cleaves=run.recipeStats.cleaves}))
        end
    end
    check(results.breaker.boss<results.cleave.boss,"the heavy route is faster against the same thick target")
    check(results.breaker.surround>results.cleave.surround,"the heavy route pays for its single-target gain with slower surrounding clear")
    check(results.breaker.surround<results.breaker_before.surround,
        "the wider front arc improves surrounding clear under the same fixed equipment")
    check(math.abs(results.breaker.boss-results.breaker_before.boss)<0.1,
        "the coverage adjustment retains the existing single-target cadence rather than adding raw damage")
    print("[SwordBranchChecks] exclusive recipes, real sweeps and equal-budget tradeoffs passed")
    print("[RecipeTests] "..checks.." recipe progression and real combat checks passed")
end

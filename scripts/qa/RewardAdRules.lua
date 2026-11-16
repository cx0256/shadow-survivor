-- Controlled SDK callbacks exercise reward logic; never display a real ad.
require "main"
---@type DungeonModuleAPI
local Dungeon=require "Dungeon"
---@type RewardAdsAPI
local Ads=require "RewardAds"
---@type SurvivorRulesAPI
local Survival=require "Survival"
local Builds=require "Builds"
DungeonApp.onReady=function()
    DungeonApp.testing=true
    math.randomseed(20261116)
    local checks=0
    local function check(ok,message) assert(ok,message) checks=checks+1 end
    local function shop(g,wave)
        g.wave=wave or 2 g.waveTime=0.001 g:Update(0.02,0,0)
        assert(g.state=="shop","fixture reaches an actual wave-end shop")
    end
    local function pending(wave)
        local g=Dungeon.New({}) g:Start() shop(g,wave)
        local calls={count=0,callback=false}
        local host={ShowRewardVideoAd=function(_,callback)
            calls.count=calls.count+1 calls.callback=callback return true
        end}
        Ads.SetHost(g,host,true)
        return g,calls
    end
    local function complete(calls,result)
        assert(type(calls.callback)=="function") calls.callback(result)
    end
    local function granted()
        local g,calls=pending()
        assert(g:RequestRewardAd()) complete(calls,{success=true})
        return g
    end
    check(type(Ads.Enabled)=="boolean","production availability is an explicit configuration flag")
    local g=Dungeon.New({}) g:Start() shop(g)
    local calls=0
    local host={ShowRewardVideoAd=function() calls=calls+1 return true end}
    Ads.SetHost(g,host)
    check(g.rewardAdsEnabled==Ads.Enabled and calls==0,"binding the host inherits activation without requesting an ad")
    Ads.SetHost(g,host,false)
    check(not Ads.View(g).visible and not g:RequestRewardAd() and calls==0,
        "the unactivated production gate prevents entry display and real SDK requests")
    Ads.SetHost(g,{},true)
    check(not g:RequestRewardAd(),"an unsupported SDK host cannot receive requests")
    for wave=1,7 do
        g=pending(wave)
        check(Ads.CanRequest(g)==(wave>=2),"reward eligibility matches shops 2–7")
    end
    g=pending() g.wave=8
    check(not Ads.View(g).visible and not g:RequestRewardAd(),"the final settlement cannot introduce another ad")

    local request
    g,request=pending()
    g.gold=200 g.forgeVouchers=2
    g.loadout[1].tier=2 g.items={g:RecipeStatus(1).item}
    g.loadout[2]={kind=1,tier=2,cd=0,angle=0}
    check(g:RecipeStatus(1).canEvolve,"the locked evolution action is otherwise ready")
    ---@type table
    local original=g.shop[1]
    check(g:RequestRewardAd() and g:ShopLocked() and g.rewardAd.credits==0,
        "acceptance locks the shop without awarding a credit")
    check(not g:RequestRewardAd() and request.count==1,"repeated clicks make one SDK request")
    check(not g:BuyShop(1) and not g:RerollShop() and not g:FreeRerollShop(),"all purchases and rerolls reject the request lock")
    g:LockOffer(1)
    check(g.shop[1]==original and not original.locked,"locking cannot change stock while the ad is pending")
    check(not g:SellWeapon(1) and not Builds.Merge(g,1) and #g.loadout==2,"selling and merging share the same lock")
    check(not g:ClaimForge(1) and not g:EvolveWeapon(1) and not g:SelectSwordRoute("breaker"),
        "forging, evolution and route changes share the same lock")
    check(not g:ToggleWaveRisk() and not g:BeginWave() and g.state=="shop", "risk planning and next wave cannot bypass the lock")
    complete(request,{success=true})
    check(not g:ShopLocked() and g.rewardAd.credits==1 and g.rewardAd.claimed and g.shop[1]==original
        and g.gold==200 and g.rolls==0,"only success banks one credit and leaves the existing stock and materials intact")
    complete(request,{success=true}) complete(request,{success=false})
    check(g.rewardAd.credits==1 and not g:RequestRewardAd(),"duplicate and contradictory callbacks cannot repay or reopen the run quota")

    for _,accepted in ipairs({false,true}) do
        g=pending()
        Ads.SetHost(g,{ShowRewardVideoAd=function(_,callback)
            callback({success=true}) callback({success=true}) return accepted
        end},true)
        g:RequestRewardAd()
        check(g.rewardAd.credits==1 and g.rewardAd.claimed and not g:ShopLocked(),
            "synchronous success followed by either return value is settled exactly once")
    end
    for _,mode in ipairs({"close","false","sync-false","throw","malformed","truthy"}) do
        g=pending()
        Ads.SetHost(g,{ShowRewardVideoAd=function(_,callback)
            if mode=="close" then callback({success=false,msg="embed manual close"}) return true end
            if mode=="sync-false" then callback({success=false}) return false end
            if mode=="throw" then error("controlled SDK exception") end
            if mode=="malformed" then callback(false) return true end
            if mode=="truthy" then callback({success="true"}) return true end
            return false
        end},true)
        g:RequestRewardAd()
        check(not g:ShopLocked() and not g.rewardAd.pending and not g.rewardAd.claimed and g.rewardAd.credits==0,
            "failed, incomplete and malformed results do not award or trap the shop: "..mode)
        check(not Ads.CanRequest(g),"SDK failures enforce a retry delay")
        g:Update(2.9,0,0) check(not Ads.CanRequest(g),"retry remains blocked before three seconds")
        g:Update(0.11,0,0) check(Ads.CanRequest(g),"the run quota remains available after failure cooldown")
        if mode=="close" then check(g.rewardAd.message:find("完整观看",1,true),"early close explains the viewing requirement") end
    end

    g,request=pending()
    g:RequestRewardAd() g:Update(29.9,0,0)
    check(g:ShopLocked(),"the gameplay lock stays in place before the watchdog deadline")
    g:Update(0.11,0,0)
    check(not g:ShopLocked() and g.rewardAd.pending and not g:RequestRewardAd() and g.rewardAd.credits==0,
        "timeout restores shopping while preserving the unresolved request and preventing another ad")
    g.gold=200
    check(g:BuyShop(2) and g:BeginWave(),"timeout permits ordinary shopping and next-wave progression")
    complete(request,{success=true})
    check(g.state=="playing" and g.rewardAd.credits==1 and g.rewardAd.claimed,
        "a late success in the same active run banks the credit without interrupting battle")
    complete(request,{success=true})
    g.enemies={} g.spawnTimer=999 g.bountySpawned=true g.formationBeat=2
    g.waveTime=0.001 g:Update(0.02,0,0)
    check(g.state=="shop" and g:FreeRerollShop() and g.rewardAd.credits==0,
        "a delayed credit is usable at the next shop exactly once")

    for _,ending in ipairs({"finish","restart","title"}) do
        g,request=pending() g:RequestRewardAd()
        if ending=="finish" then g:Finish(false)
        elseif ending=="restart" then g:Start()
        else g.state="title" end
        complete(request,{success=true})
        check(g.rewardAd.credits==0 and not g.rewardAd.claimed,"ended or replaced runs reject old callbacks: "..ending)
    end
    g,request=pending() g:RequestRewardAd()
    local oldCallback=request.callback
    g:Start() shop(g) g:RequestRewardAd()
    local current=g.rewardAd.pending
    oldCallback({success=true})
    check(g.rewardAd.pending==current and g:ShopLocked() and g.rewardAd.credits==0,
        "an old run cannot unlock, erase or reward a newer request")
    complete(request,{success=true})
    check(g.rewardAd.credits==1 and not g:ShopLocked(),"the current run still receives its own result")

    g=granted() g.gold=0 g.rolls=2
    g:LockOffer(2)
    local kept=g.shop[2]
    g.shop[3].sold=true
    local sold=g.shop[3]
    local cost=g:RerollCost()
    check(g:FreeRerollShop() and g.rewardAd.credits==0 and g.gold==0 and g.rolls==2 and g:RerollCost()==cost,
        "free refresh neither charges materials nor raises the normal reroll price")
    check(g.shop[2]==kept and g.shop[3]~=sold and not g.shop[3].sold,
        "refresh preserves locked objects and regenerates sold unlocked slots")
    check(g.shop[1].recipeHint and not g.shop[1].starterDiscount,"free refresh keeps targeted recipe supply without restoring opening discounts")
    check(not g:FreeRerollShop(),"one reward cannot supply two free refreshes")
    g=granted()
    for i,offer in ipairs(g.shop) do if not offer.locked then g:LockOffer(i) end end
    check(not g:FreeRerollShop() and g.rewardAd.credits==1 and Ads.View(g).disabled,
        "all-locked stock preserves the earned credit and disables use")
    g:LockOffer(1)
    check(g:FreeRerollShop(),"unlocking one slot allows the saved credit to be used")
    g=pending()
    for _,offer in ipairs(g.shop) do offer.locked=true end
    check(not g:RequestRewardAd() and not g.rewardAd.claimed,"all-locked stock cannot start a reward request")

    g=granted() g.gold=100
    local stock=g.shop
    original=stock[1]
    local generate=Survival.GenerateOffer
    local generated=0
    Survival.GenerateOffer=function(run,index)
        generated=generated+1
        if generated==2 then error("controlled offer generation failure") end
        return generate(run,index)
    end
    local ok=g:FreeRerollShop()
    check(not ok and g.shop==stock and g.shop[1]==original and g.rewardAd.credits==1 and g.gold==100,
        "partial generation failure preserves the complete old shop and unspent credit")
    generated=0 ok=g:RerollShop()
    check(not ok and g.shop==stock and g.gold==100 and g.rolls==0,
        "the shared paid refresh also commits stock and cost atomically")
    Survival.GenerateOffer=generate
    check(g:FreeRerollShop() and g.rewardAd.credits==0,"a recovered generator can consume the preserved credit")

    local free,paid=granted(),pending()
    free.rolls=2 paid.rolls=2 free.gold=0 paid.gold=100
    math.randomseed(601116) free:FreeRerollShop()
    local nextFree=math.random()
    math.randomseed(601116) local price=paid:RerollCost() paid:RerollShop()
    local nextPaid=math.random()
    for i=1,4 do
        ---@type table, table
        local a,b=free.shop[i],paid.shop[i]
        check(a.type==b.type and a.kind==b.kind and a.tier==b.tier and a.cost==b.cost
            and (a.item and a.item.name)==(b.item and b.item.name),"paid and free rerolls share offer generation")
    end
    check(nextFree==nextPaid and paid.gold==100-price and paid.rolls==3 and free.rolls==2,
        "both refresh paths consume the same RNG stream with independent pricing")
    g=granted() g:Start()
    check(g.rewardAd.credits==0 and not g.rewardAd.claimed and not g.rewardAd.pending,
        "real restart clears all per-run rewards")
    print("[RewardAdLogic] "..checks.." controlled callback and shop checks passed; no real ad requested")

    if DungeonApp.ui and DungeonApp.game then
        local bindingStart=checks
        local live,hud=DungeonApp.game,DungeonApp.ui
        ---@type table|nil, boolean
        local originalHost,originalEnabled=live.rewardAdHost,live.rewardAdsEnabled
        live:Start() shop(live) hud:Update()
        local available=originalEnabled==true and originalHost~=nil and type(originalHost.ShowRewardVideoAd)=="function"
        check((hud.root:FindById("reward-ad")~=nil)==available,
            "the production shop exposes the optional entry only with activation and a supported SDK interface")
        Ads.SetHost(live,originalHost,false) hud:Update()
        check(not hud.root:FindById("reward-ad"),"a disabled host flag hides the ad entry")
        local result={callback=false}
        Ads.SetHost(live,{ShowRewardVideoAd=function(_,callback) result.callback=callback return true end},true)
        hud:Update()
        local button=hud.root:FindById("reward-ad")
        check(button and not button.props.disabled,"a verified test host builds the actual optional ad button")
        local oldGold,oldStock=live.gold,live.shop[1]
        button.props.onClick() hud:Update()
        check(live:ShopLocked() and hud.root:FindById("buy-1").props.disabled
            and hud.root:FindById("reroll").props.disabled and hud.root:FindById("next-wave").props.disabled,
            "the actual pending UI disables purchase, reroll and next-wave controls")
        for _,key in ipairs({KEY_R,KEY_RETURN}) do
            local event={GetBool=function() return false end,Key={GetInt=function() return key end}}
            -- Controlled event double implements only the fields this handler reads.
            ---@cast event KeyDownEventData
            HandleDungeonKeyDown("KeyDown",event)
        end
        check(live.state=="shop" and live.gold==oldGold and live.shop[1]==oldStock,
            "actual keyboard handlers cannot bypass the same pending lock")
        result.callback({success=true}) hud:Update()
        button=hud.root:FindById("reward-ad")
        check(button.props.text=="使用免费刷新 ×1" and not button.props.disabled
            and not hud.root:FindById("next-wave").props.disabled,
            "success switches the actual button to credit use and restores normal shop controls")
        button.props.onClick() hud:Update()
        check(live.rewardAd.credits==0 and hud.root:FindById("reward-ad").props.disabled
            and hud.root:FindById("reward-ad").props.text=="本局已领取",
            "the real use action consumes one credit and displays the used allowance")
        Ads.SetHost(live,originalHost,originalEnabled) live:Start() hud:Update()
        print("[RewardAdBindings] "..(checks-bindingStart).." native widget and keyboard checks passed; no layout or playback checks")
    end
    print("[RewardAds] "..checks.." total checks passed")
end

-- Native Yoga layout evidence, collected without a desktop window. These are
-- layout/style traces, not screenshots of the GPU renderer.
require "main"
local UI=require "urhox-libs/UI"
local T=require "DungeonTheme"
local Survival=require "Survival"
local checks=0
local function check(ok,message) assert(ok,message) checks=checks+1 end
local function touchTarget(r,id)
    local dpr=math.max(1,graphics:GetDPR())
    if math.min(graphics:GetWidth(),graphics:GetHeight())/dpr>=600 then return end
    -- UI.Init has to run before GetWidth is meaningful. Compute here, rather
    -- than at module load where an infinite scale could falsely pass a test.
    local cssScale=graphics:GetWidth()/dpr/UI.GetWidth()
    check(cssScale>0 and cssScale<10,"initialized UI has a finite scale")
    print("[TouchTarget] "..cjson.encode({id=id,w=r.w*cssScale,h=r.h*cssScale}))
    check(r.w*cssScale>=43 and r.h*cssScale>=43,"mobile action has a 44px touch target (one framebuffer pixel rounding): "..id)
end

---@param widget Widget
local function collect(widget,out,clip,hasFont)
    if not widget:IsVisible() then return end
    local p=widget.props
    local r=widget:GetAbsoluteLayoutForHitTest()
    if hasFont and type(p.text)=="string" and p.text~="" then
        check(r.w>1 and r.h>1,"visible text must have nonzero layout: "..p.text)
    end
    local item={x=r.x,y=r.y,w=r.w,h=r.h,id=p.id or "",text=p.text or "",
        bg=p.backgroundColor,border=p.borderColor,borderWidth=p.borderWidth,
        color=p.fontColor or p.textColor,fontSize=p.fontSize or 14,align=p.textAlign or "left",
        disabled=p.disabled or false,button=type(p.onClick)=="function",radius=p.borderRadius,
        opacity=p.opacity or 1,clip=clip}
    out[#out+1]=item
    if p.id=="menu-scroll" then clip={x=r.x,y=r.y,w=r.w,h=r.h} end
    for _,child in ipairs(widget:GetChildren()) do collect(child,out,clip,hasFont) end
end

DungeonApp.onReady=function()
    DungeonApp.testing=true
    local g=DungeonApp.game local hud=DungeonApp.ui
    g.state="title" g.journalRevision=g.journalRevision+1 hud:Update()
    local function sendTouch(event,id,x,y)
        local data=VariantMap() data["TouchID"]=id data["X"]=x data["Y"]=y
        SendEvent(event,data)
    end
    local function pressKey(code)
        local data=VariantMap()
        data["Key"]=code
        SendEvent("KeyDown",data)
    end
    local function tap(id)
        local target=hud.root:FindById(id)
        check(target~=nil,"touch target exists: "..id)
        local r=target:GetAbsoluteLayoutForHitTest()
        local x=math.floor((r.x+r.w/2)*graphics:GetWidth()/UI.GetWidth())
        local y=math.floor((r.y+r.h/2)*graphics:GetHeight()/UI.GetHeight())
        sendTouch("TouchBegin",1,x,y)
        sendTouch("TouchEnd",1,x,y)
    end
    local function snapshot(name,primary)
        hud:Update() UI.Layout()
        local labels,nowrap,minCss=0,0,math.huge
        local hasFont=cache:GetResource("Font","Fonts/MiSans-Regular.ttf")~=nil
        ---@param widget Widget
        local function readable(widget)
            local p=widget.props
            if widget._className=="Label" and type(p.text)=="string" and p.text~="" then
                local css=p.fontSize*T.CssScale()
                labels=labels+1 minCss=math.min(minCss,css)
                check(not T.TouchLayout() or css>=10.99,"menu body text has an eleven-CSS-pixel floor: "..p.text)
                if hasFont and p.whiteSpace=="nowrap" and p.flexShrink==0 then
                    local measured=UI.MeasureTextWidth(p.text,UI.Theme.FontSize(p.fontSize),
                        UI.Theme.FontFace(p.fontFamily,p.fontWeight),p.letterSpacing)
                    local r=widget:GetAbsoluteLayoutForHitTest()
                    check(measured>0 and r.w>=measured-UI.GetWidth()/graphics:GetWidth()-0.01,
                        "unshrunk menu text reserves its measured glyph width: "..p.text)
                    nowrap=nowrap+1
                end
            end
            for _,child in ipairs(widget:GetChildren()) do readable(child) end
        end
        if hud.frame then readable(hud.frame) end
        local progress=hud.root:FindById("recipe-progress")
        if progress then
            local card=progress:GetAbsoluteLayoutForHitTest()
            local pixel=UI.GetWidth()/graphics:GetWidth()
            for _,child in ipairs(progress:GetChildren()) do
                local r=child:GetAbsoluteLayoutForHitTest()
                check(r.y>=card.y-pixel and r.y+r.h<=card.y+card.h+pixel,
                    "the live recipe hint and sword route choices stay inside their panel")
            end
        end
        print("[MenuTypography] "..cjson.encode({name=name,labels=labels,nowrap=nowrap,
            minimumConfiguredCss=minCss,touch=T.TouchLayout()}))
        if primary then
            local b=hud.root:FindById(primary)
            check(b~=nil,"primary action exists: "..name)
            local r=b:GetAbsoluteLayoutForHitTest()
            check(r.w>20 and r.h>=35 and r.x>=-1 and r.x+r.w<=UI.GetWidth()+1,
                "primary action fits width: "..name)
            check(r.y>=-1 and r.y+r.h<=UI.GetHeight()+1,"primary action stays visible: "..name)
            touchTarget(r,primary)
        end
        local rows={} collect(hud.root,rows,false,hasFont)
        for offset=1,#rows,8 do
            local batch={}
            for i=offset,math.min(#rows,offset+7) do batch[#batch+1]=rows[i] end
            print("[UILayoutBatch] "..cjson.encode({name=name,w=UI.GetWidth(),h=UI.GetHeight(),offset=offset,widgets=batch}))
        end
    end
    local function alignedActions(cardPrefix,actionPrefix,count,inset)
        local cards,actions={},{}
        for i=1,count do
            local card=hud.root:FindById(cardPrefix..i)
            local action=hud.root:FindById(actionPrefix..i)
            check(card~=nil and action~=nil,"choice card and action exist")
            local c=card:GetAbsoluteLayoutForHitTest()
            local a=action:GetAbsoluteLayoutForHitTest()
            -- Yoga rounds each edge to framebuffer pixels. At narrow sizes a
            -- single pixel can exceed one UI unit; allow exactly that rounding.
            local pixel=UI.GetWidth()/graphics:GetWidth()
            check(math.abs(a.h-T.ButtonHeight())<=pixel+0.01,"choice actions retain a consistent touch height")
            check(a.x>=c.x and a.x+a.w<=c.x+c.w+1,"choice action fits its card width")
            check(math.abs(c.y+c.h-a.y-a.h-inset)<=2*pixel+0.01,"choice action anchors to card bottom")
            for _,child in ipairs(card:GetChildren()) do
                if child.props.position~="absolute" then
                    local r=child:GetAbsoluteLayoutForHitTest()
                    check(r.y+r.h<=a.y-3,"choice content does not overlap its action")
                end
            end
            cards[i]=c actions[i]=a
            for j=1,i-1 do
                if math.abs(cards[j].y-c.y)<2 then
                    check(math.abs(actions[j].y-a.y)<2,"actions in the same row align")
                    check(math.abs(cards[j].h-c.h)<2,"cards in the same row have equal height")
                end
            end
        end
        if UI.GetWidth()>=760 then
            check(math.abs(cards[1].y-cards[2].y)<2 and cards[2].x>cards[1].x,
                "wide choices share a horizontal row")
        elseif UI.GetWidth()<620 then
            check(cards[2].y>=cards[1].y+cards[1].h,"compact choices stack without overlap")
        end
    end
    snapshot("title","start")
    local intro=hud.root:FindById("title-intro")
    local introRect=intro:GetAbsoluteLayoutForHitTest()
    for _,child in ipairs(intro:GetChildren()) do
        local r=child:GetAbsoluteLayoutForHitTest()
        check(r.y>=introRect.y-1 and r.y+r.h<=introRect.y+introRect.h+1,"title introduction content stays inside its panel")
    end
    alignedActions("starter-card-","starter-",3,10)
    if T.TouchLayout() then
        local original=g.starter
        g:SetWeapon(1) hud:Update()
        local choice=hud.root:FindById("starter-2")
        choice.props.onClick(choice)
        hud:Update() UI.Layout()
        local start=hud.root:FindById("start")
        check(g.starter==2 and start.props.text:find("游侠长弓",1,true)~=nil,
            "phone start action names the currently selected weapon without scrolling")
        local bounds=start:GetAbsoluteLayoutForHitTest()
        check(bounds.y+bounds.h<=UI.GetHeight()+1,"updated start action remains in the first screen")
        g:SetWeapon(original) hud:Update()
    end
    g.save.bestWave=0 g.save.clears=0
    UI.Layout()
    tap("start")
    check(g.state=="playing" and g.wave==1,"touching Start enters the first wave")
    g.player.invuln=0 g:Hurt(10000,"bat_contact")
    snapshot("first-wave-defeat","restart")
    local retryTip=hud.root:FindById("first-wave-retry-tip")
    check(retryTip~=nil,"first-wave defeat shows a concrete retry tip")
    local tipBounds=retryTip:GetAbsoluteLayoutForHitTest()
    local resultViewport=hud.root:FindById("menu-scroll"):GetAbsoluteLayoutForHitTest()
    check(tipBounds.y>=resultViewport.y-1 and tipBounds.y+tipBounds.h<=resultViewport.y+resultViewport.h+1,
        "retry tip stays visible without scrolling")
    check(hud.root:FindById("defeat-source").props.text:find("蝙蝠",1,true)
        and hud.root:FindById("defeat-tip")~=nil,"the first real defeat retains its movement tutorial and fatal source")
    local function checkResultStats()
        local rectangles={}
        local lineHeight=hud.root:FindById("result-stat-value-2"):GetAbsoluteLayoutForHitTest().h
        for i=1,4 do
            local card=hud.root:FindById("result-stat-"..i)
            local value=hud.root:FindById("result-stat-value-"..i)
            local c,v=card:GetAbsoluteLayoutForHitTest(),value:GetAbsoluteLayoutForHitTest()
            check(value.props.whiteSpace=="nowrap" and v.h<=lineHeight+2,
                "result numbers remain a single readable line")
            check(v.x>=c.x and v.x+v.w<=c.x+c.w+1 and v.y+v.h<=c.y+c.h+1,
                "result values stay inside their own cards")
            rectangles[i]=c
        end
        if UI.GetWidth()<620 then
            check(math.abs(rectangles[1].y-rectangles[2].y)<2
                and rectangles[3].y>=rectangles[1].y+rectangles[1].h,
                "compact results use two columns rather than squeezing four statistics")
        else
            check(math.abs(rectangles[1].y-rectangles[4].y)<2,"wide results retain one statistics row")
        end
    end
    checkResultStats()
    tap("restart")
    hud:Update()
    check(g.state=="playing" and g.wave==1 and g.save.bestWave==1
        and hud.objective.props.text:find("武器会自动攻击",1,true)~=nil,
        "first-wave retry repeats the control hint after recording the defeat")
    check(g.saveDirty,"the normal restart button preserves the previous run's pending save")
    g.save.bestWave=2
    hud:Update()
    check(hud.objective.props.text:find("武器会自动攻击",1,true)==nil,
        "experienced players see the wave objective immediately")
    g.save.bestWave=1
    g.waveTime=0.001
    g:Update(0.02,0,0)
    snapshot("first-shop","next-wave")
    local upgrade=hud.root:FindById("buy-1")
    local target=upgrade:GetAbsoluteLayoutForHitTest()
    local viewport=hud.root:FindById("menu-scroll"):GetAbsoluteLayoutForHitTest()
    check(target.y>=viewport.y-1 and target.y+target.h<=viewport.y+viewport.h+1,
        "starter upgrade is visible without scrolling")
    local progress=hud.root:FindById("recipe-progress")
    check(progress and progress:GetChildren()[1].props.text:find("II 阶",1,true),"first shop shows the missing starter weapon tier")
    local warning=hud.root:FindById("shop-reroll-row"):GetChildren()[1]
    check(warning.props.text:find("刷新会替换首波补给",1,true)~=nil,
        "refresh shows the consequence while the starter offer is unlocked")
    local warningBounds=warning:GetAbsoluteLayoutForHitTest()
    local rerollBounds=hud.root:FindById("reroll"):GetAbsoluteLayoutForHitTest()
    check(warningBounds.y<=rerollBounds.y+1,"scrolling to refresh reveals its warning first")
    local wallet=g.gold
    tap("buy-1")
    check(g.gold==wallet-8 and g:RecipeStatus(g.starter).tier==2,
        "first shop action buys the matching tier II upgrade")
    check(hud.message=="合成成功："..T.WeaponName(g.starter,2),
        "the shop confirms the resulting tier instead of the purchased tier")
    snapshot("first-shop-after-fusion","next-wave")
    progress=hud.root:FindById("recipe-progress")
    check(progress and not progress:GetChildren()[1].props.text:find("II 阶",1,true),
        "the recipe hint drops the weapon requirement as soon as the upgrade is bought")
    local remainingWarning=hud.root:FindById("shop-reroll-row"):GetChildren()[1].props.text
    check((remainingWarning:find("刷新会替换首波补给",1,true)~=nil)==(g.starter==2),
        "the replacement warning stays only if the discounted bow sidearm remains")
    hud.root:FindById("menu-scroll"):SetScroll(0,60)
    tap("next-wave")
    hud:Update()
    check(g.state=="playing" and g.wave==2 and g.waveActive,
        "the normal next-wave button resumes combat after the starter purchase")
    check(g:RecipeStatus(g.starter).tier==2 and hud.message=="",
        "the upgrade persists into wave two and the shop feedback clears")
    g.state="title" g:SetWeapon(2)
    hud:Update() UI.Layout()
    tap("start")
    g.waveTime=0.001 g:Update(0.02,0,0)
    hud:Update() UI.Layout()
    local sidearm=hud.root:FindById("buy-2"):GetAbsoluteLayoutForHitTest()
    local firstShopScroll=hud.root:FindById("menu-scroll")
    local firstShopViewport=firstShopScroll:GetAbsoluteLayoutForHitTest()
    firstShopScroll:UpdateContentSize()
    firstShopScroll:SetScroll(0,math.max(0,sidearm.y-firstShopViewport.y-firstShopViewport.h/2))
    tap("buy-2")
    check(#g.loadout==2 and g.loadout[1].kind==2 and g.loadout[2].kind==1 and g.gold==0,
        "touching the scrolled sidearm card buys the bow and sword route")
    hud:Update() UI.Layout()
    tap("next-wave")
    check(g.state=="playing" and g.wave==2 and #g.loadout==2,"touching Next Wave carries both weapons into combat")
    print("[P01TouchChecks] start, restart, both first purchases, and next wave via native touch passed")
    g:Start()
    ---@type table[]
    g.loadout={{kind=1,tier=4,cd=0,angle=0},{kind=2,tier=2,cd=0,angle=0},{kind=3,tier=3,cd=0,angle=0},
        {kind=1,tier=2,cd=0,angle=0},{kind=2,tier=1,cd=0,angle=0},{kind=3,tier=1,cd=0,angle=0}}
    g.player.hp=21 g.player.level=12 g.gold=12345 g.kills=1481 g.overdriveTime=3.5
    g.combo=24
    snapshot("combat")
    hud:Update()
    check(not UI.IsLayoutDirty(),"an unchanged combat frame does not invalidate native layout")
    local modalKey=hud.lastChoice
    g.gold=g.gold+1
    hud:Update()
    check(hud.lastChoice==modalKey and hud.record.props.text:find(tostring(g.gold),1,true)~=nil,
        "collecting materials updates the counter without rebuilding the hidden modal")
    UI.Layout()
    local screenW,screenH=graphics:GetWidth(),graphics:GetHeight()
    local moveX,moveY=math.floor(screenW*0.18),math.floor(screenH*0.64)
    check(hud:CanStartMovement(moveX,moveY),"test finger starts in the movement zone")
    check(hud:CanStartMovement(moveX,math.floor(screenH*0.38)),"upper left-half combat area also permits floating joystick")
    local dash=hud.root:FindById("skill-dash"):GetAbsoluteLayoutForHitTest()
    local dashX=math.floor((dash.x+dash.w/2)*screenW/UI.GetWidth())
    local dashY=math.floor((dash.y+dash.h/2)*screenH/UI.GetHeight())
    sendTouch("TouchBegin",1,moveX,moveY)
    sendTouch("TouchBegin",2,dashX,dashY)
    sendTouch("TouchEnd",2,dashX,dashY)
    sendTouch("TouchEnd",1,moveX,moveY)
    check(g.player.dashCd>0,"a second finger can trigger the real dash button with a movement contact held")
    local a=hud.leftHUD:GetAbsoluteLayoutForHitTest()
    local b=(hud.portrait and hud.metricsHUD or hud.rightHUD):GetAbsoluteLayoutForHitTest()
    check(a.x+a.w<=b.x+1,"combat HUD clusters never overlap")
    for i=1,6 do check(hud.root:FindById("weapon-slot-"..i)~=nil,"all six weapon slots exist") end
    local expectedControls=hud.compact
        and {"skill-dash","skill-burst","skill-potion","pause","audio"}
        or {"skill-dash","skill-whirl","skill-blade","skill-burst","skill-potion","pause","audio"}
    if hud.compact then
        check(hud.root:FindById("skill-whirl")==nil and hud.root:FindById("skill-blade")==nil,
            "mobile compact HUD removes whirl and blade clutter")
    end
    for _,id in ipairs(expectedControls) do
        local action=hud.root:FindById(id)
        local r=action:GetAbsoluteLayoutForHitTest()
        check(r.w>=35 and r.x>=0 and r.x+r.w<=UI.GetWidth()+1,"combat control stays within viewport: "..id)
        check(r.y>=0 and r.y+r.h<=UI.GetHeight()+1,"combat control stays within viewport height: "..id)
        touchTarget(r,id)
        for _,otherId in ipairs(expectedControls) do
            if id<otherId then
                local other=hud.root:FindById(otherId):GetAbsoluteLayoutForHitTest()
                check(r.x+r.w<=other.x+1 or other.x+other.w<=r.x+1 or r.y+r.h<=other.y+1 or other.y+other.h<=r.y+1,
                    "combat actions do not overlap: "..id.." / "..otherId)
            end
        end
    end
    g.overdriveTime=0 g.frenzyCharge=8 g.burstRecovery=0
    snapshot("burst-ready","skill-burst")
    check(not hud.root:FindById("skill-burst").props.disabled,"ready state visibly enables burst")
    g.wave=3 g.state="shop" g.waveActive=false g.overdriveTime=0
    ---@type table[]
    g.shop={{type="weapon",kind=1,tier=2,cost=25,sold=false,locked=true},
        {type="weapon",kind=2,tier=1,cost=19,sold=true,locked=false},
        {type="item",item={name="玻璃之心",desc="伤害 +25% / 生命上限 -15",mods={damage=0.25,hp=-15}},cost=29,sold=false,locked=false},
        {type="item",item={name="远古风暴之心",desc="用生命换取高额攻速：这是较长说明的换行检查"},cost=12399,sold=false,locked=false}}
    g.shopRevision=g.shopRevision+1
    snapshot("shop","next-wave")
    local scroll=hud.root:FindById("menu-scroll")
    local _,initialOffset=scroll:GetScroll()
    check(initialOffset==0,"a new wave shop opens at the top")
    scroll:UpdateContentSize()
    scroll:SetScroll(0,90)
    local _,beforeLock=scroll:GetScroll()
    check(beforeLock>0,"test shop content extends past the first screen")
    local lock=hud.root:FindById("lock-3")
    lock.props.onClick(lock)
    hud:Update() UI.Layout()
    local _,afterLock=hud.root:FindById("menu-scroll"):GetScroll()
    check(math.abs(afterLock-beforeLock)<1,"locking a product keeps the same shop scroll position")
    local buyItem=hud.root:FindById("buy-3")
    buyItem.props.onClick(buyItem)
    hud:Update() UI.Layout()
    local _,afterPurchase=hud.root:FindById("menu-scroll"):GetScroll()
    check(g.shop[3].sold and math.abs(afterPurchase-beforeLock)<1,
        "buying a product and showing purchase feedback keeps the shop position")
    local rulesToggle=hud.root:FindById("shop-rules-toggle")
    check(rulesToggle~=nil and not hud.shopRulesExpanded,"shop collapses dense rules by default")
    rulesToggle.props.onClick(rulesToggle) hud:Update() UI.Layout()
    check(hud.shopRulesExpanded,"tapping shop rules toggle expands resonance and interest details")
    hud.root:FindById("shop-rules-toggle").props.onClick() hud:Update() UI.Layout()
    check(not hud.shopRulesExpanded,"tapping shop rules toggle again collapses details")
    hud.root:FindById("menu-scroll"):ScrollToTop()
    alignedActions("recipe-card-","recipe-evolve-",3,10)
    alignedActions("shop-card-","buy-",4,12)
    check(hud.root:FindById("buy-2").props.disabled,"sold card is visibly disabled")
    check(hud.root:FindById("lock-2").props.disabled,"sold card cannot be locked")
    g.forgeVouchers=2
    snapshot("treasure-shop","next-wave")
    for kind=1,3 do check(hud.root:FindById("forge-claim-"..kind)~=nil,"treasure weapon choice exists") end
    g.items={"狂战护符","猎人镜片","火种"} g.shopRevision=g.shopRevision+1
    snapshot("recipes-ready","next-wave")
    for kind=1,3 do check(not hud.root:FindById("recipe-evolve-"..kind).props.disabled,"eligible recipe action is enabled") end
    local evolve=hud.root:FindById("recipe-evolve-2") evolve.props.onClick(evolve)
    snapshot("recipe-active","next-wave")
    check(g.weaponEvolutions[2] and hud.root:FindById("recipe-evolve-2").props.disabled,"recipe activation refreshes visible state")
    check(hud.root:FindById("recipe-evolve-1").props.disabled and hud.root:FindById("recipe-evolve-3").props.disabled,
        "other recipe choices visibly lock after the run core is selected")
    check(hud.root:FindById("talent-1")==nil,"removed attribute reward action never appears")
    check(hud.root:FindById("evolution-1")==nil,"removed contract action never appears")
    scroll=hud.root:FindById("menu-scroll")
    scroll:UpdateContentSize()
    scroll:SetScroll(0,90)
    local reroll=hud.root:FindById("reroll")
    reroll.props.onClick(reroll)
    hud:Update() UI.Layout()
    local _,afterReroll=hud.root:FindById("menu-scroll"):GetScroll()
    check(g.rolls==1 and math.abs(afterReroll-90)<1,"refreshing products keeps the shop position")
    g.state="paused" snapshot("pause","resume")
    g.items={"火种","火种","玻璃之心","磨刀石","血色契约"}
    g.state="win" snapshot("victory","restart")
    g:Finish(false) snapshot("defeat","restart")
    local goal=hud.root:FindById("retry-goal")
    local function goalText(id)
        local label=goal:FindById(id)
        check(label~=nil,"the result goal exposes its named content")
        return label.props.text
    end
    check(goal and goal:GetChildren()[1].props.text:find("新纪录",1,true)~=nil
        and goalText("retry-goal-target"):find("第 4 波",1,true)~=nil,
        "a new best wave shows the next wave as a replay goal")
    local goalBounds=goal:GetAbsoluteLayoutForHitTest()
    local goalViewport=hud.root:FindById("menu-scroll"):GetAbsoluteLayoutForHitTest()
    check(goalBounds.y>=goalViewport.y-1 and goalBounds.y+goalBounds.h<=goalViewport.y+goalViewport.h+1,
        "the replay goal is visible without scrolling")
    g:Start() g.wave=8 g.save.bestWave=8
    g:Finish(false) snapshot("final-wave-defeat","restart")
    goal=hud.root:FindById("retry-goal")
    check(goal and goal:GetChildren()[1].props.text:find("最高纪录",1,true)~=nil
        and goalText("retry-goal-target"):find("激活",1,true)~=nil,
        "a tied final wave without a core shows a recipe target without a false record")
    check(hud.root:FindById("restart-suggested")==nil,
        "a failed recipe run keeps the selected starter for its retry")
    for kind=1,3 do
        g.state="title" g.role=kind+1 g.swordRecipeRoute="cleave" g:SetWeapon(kind) g:Start()
        local completedKind=kind==3 and 1 or kind
        if kind==3 then
            g.swordRecipeRoute="breaker"
            g.recipeUnlocks={{kind=completedKind,route="breaker"}}
        end
        g.wave=8 g:Finish(true)
        snapshot("victory-next-build-"..kind,"restart")
        local nextKind=kind==1 and 1 or completedKind%3+1
        local nextRecipe=g:RecipeStatus(nextKind,kind==1 and "breaker" or nil)
        goal=hud.root:FindById("retry-goal")
        check(goalText("retry-goal-target"):find(nextRecipe.name,1,true)~=nil,
            "victory names a specific next recipe for each starter")
        local suggested=hud.root:FindById("restart-suggested")
        local actionBounds=suggested:GetAbsoluteLayoutForHitTest()
        local viewport=hud.root:FindById("menu-scroll"):GetAbsoluteLayoutForHitTest()
        check(actionBounds.y>=viewport.y-1 and actionBounds.y+actionBounds.h<=viewport.y+viewport.h+1,
            "the suggested build action is visible without scrolling")
        for _,child in ipairs(goal:GetChildren()) do
            if child.props.position~="absolute" then
                local bounds=child:GetAbsoluteLayoutForHitTest()
                check(bounds.y+bounds.h<=actionBounds.y-3,
                    "recipe guidance stays above the suggested restart action")
            end
        end
        touchTarget(actionBounds,"restart-suggested")
        local runs,clears=g.save.runs,g.save.clears
        tap("restart-suggested")
        hud:Update() UI.Layout()
        check(g.state=="playing" and g.wave==1 and g.starter==nextKind
            and #g.loadout==1 and g.loadout[1].kind==nextKind and g.loadout[1].tier==1,
            "native touch starts the suggested weapon as a fresh run")
        if kind==1 then
            check(g.swordRecipeRoute=="breaker","the victory suggestion carries the heavy goal into a fresh sword run")
        end
        check(g.save.runs==runs and g.save.clears==clears and g.role==1 and g.saveDirty
            and #g.recipeUnlocks==0,"suggested restart uses the balanced role, preserves records and resets the core")
        suggested.props.onClick(suggested)
        check(g.wave==1 and g.starter==nextKind and g.save.runs==runs,
            "a repeated old victory action leaves the new run intact")
    end
    g.wave=8 g:Finish(true)
    snapshot("victory-same-build","restart")
    g.role=3
    local currentStarter=g.starter
    tap("restart")
    check(g.state=="playing" and g.starter==currentStarter and g.role==3,
        "the normal restart button retries the same build")
    g.wave=8 g:Finish(true)
    snapshot("victory-keyboard-retry","restart")
    pressKey(KEY_R)
    check(g.state=="playing" and g.starter==currentStarter and g.role==3,
        "the keyboard retry also keeps the current starter")
    for kind=1,3 do
        g.state="title" g:SetWeapon(kind) g:Start()
        g.wave=3 g:Finish(false)
        snapshot("defeat-recipe-goal-"..kind,"restart")
        goal=hud.root:FindById("retry-goal")
        local recipe=g:RecipeStatus(kind)
        check(goalText("retry-goal-target"):find(recipe.name,1,true)
            and goalText("retry-goal-detail"):find(recipe.item,1,true),
            "a failed run names its starter recipe and required relic")
    end
    print("[P03ReplayChecks] specific goals and three suggested restarts passed")
    for kind,combatLabel in ipairs({"回斩","追魂","蔓延"}) do
        g.state="title" g.swordRecipeRoute="cleave" g:SetWeapon(kind) g:Start()
        g.wave=2 g.waveActive=false g.state="shop"
        g.loadout[1].tier=2
        g.forgeVouchers=2 g.gold=8
        local recipe=g:RecipeStatus(kind)
        g.shop[1]={type="item",item={name=recipe.item,desc="",mods={}},cost=8,sold=false,locked=false}
        hud:Update() UI.Layout()
        local hint=hud.root:FindById("recipe-progress")
        check(hint and hint:GetChildren()[1].props.text:find(recipe.item,1,true) and not hud.root:FindById("recipe-quick-evolve"),
            "each starter shows its remaining relic before the shortcut appears")
        hud:BuyShop(1)
        hud:Update() UI.Layout()
        local action=hud.root:FindById("recipe-quick-evolve")
        check(action~=nil,"buying the last ingredient exposes the shortcut for each starter")
        local bounds=action:GetAbsoluteLayoutForHitTest()
        local shopViewport=hud.root:FindById("menu-scroll"):GetAbsoluteLayoutForHitTest()
        check(bounds.y>=shopViewport.y-1 and bounds.y+bounds.h<=shopViewport.y+shopViewport.h+1,
            "the shortcut is visible at the top of the shop")
        touchTarget(bounds,"recipe-quick-evolve")
        tap("recipe-quick-evolve")
        hud:Update() UI.Layout()
        local active=hud.root:FindById("recipe-active")
        check(g.weaponEvolutions[kind] and g.forgeVouchers==1 and #g.recipeUnlocks==1
            and active and active:GetChildren()[1].props.text:find(recipe.name,1,true)
            and not hud.root:FindById("recipe-quick-evolve"),
            "touching the shortcut spends one voucher and displays the active core instead")
        tap("next-wave")
        hud:Update()
        check(g.state=="playing" and g.wave==3 and hud.weaponLabel.props.text:find(combatLabel,1,true),
            "the combat HUD carries the active core into the next wave")
    end
    print("[P02RecipeDiscovery] three recipe shortcuts activated by touch")
    g:Start()
    local exitButton=hud.root:FindById("trial-exit")
    hud:Update() UI.Layout()
    check(not exitButton:IsVisible(),"there is no exit control before completing an objective")
    Survival.Pickup(g,{kind="material",value=10,x=g.player.x,y=g.player.y,treasure=true})
    check(g.trial.exit~=nil,
        "collecting the objective creates an exit at the player")
    hud:Update() UI.Layout()
    local exitBounds=exitButton:GetAbsoluteLayoutForHitTest()
    local bottom=hud.bottom:GetAbsoluteLayoutForHitTest()
    local docked=hud.contextActions~=nil
    local function contextFits(r)
        if docked then
            if not hud.compact then
                for _,button in pairs(hud.skillButtons) do
                    local skill=button:GetAbsoluteLayoutForHitTest()
                    if r.x<skill.x+skill.w-1 and r.x+r.w>skill.x+1
                        and r.y<skill.y+skill.h-1 and r.y+r.h>skill.y+1 then return false end
                end
                return r.y>=bottom.y-1 and r.y+r.h<=bottom.y+bottom.h+1
            end
            if hud.landscapeRow then
                for _,button in pairs(hud.skillButtons) do
                    local skill=button:GetAbsoluteLayoutForHitTest()
                    if r.x<skill.x+skill.w-1 and r.x+r.w>skill.x+1 then return false end
                end
                return r.y>=bottom.y-1 and r.y+r.h<=bottom.y+bottom.h+1
            end
            local skills=hud.root:FindById("combat-skills"):GetAbsoluteLayoutForHitTest()
            return r.y>=skills.y+skills.h-1 and r.y+r.h<=bottom.y+bottom.h+1
        end
        return r.y>=0 and r.y+r.h<=bottom.y
    end
    check(exitButton:IsVisible() and exitBounds.x>=0 and exitBounds.x+exitBounds.w<=UI.GetWidth()+1
        and contextFits(exitBounds),"the contextual exit control fits without overlapping skills")
    if docked then
        check(not hud.combatInventory:IsVisible(),"the available exit replaces the slot display in its existing row")
        local oldX=g.player.x g.player.x=oldX+80 hud:Update() UI.Layout()
        check(hud.combatInventory:IsVisible() and not exitButton:IsVisible(),
            "leaving the gate restores the slots without leaving a stale exit action")
        local restored=hud.bottom:GetAbsoluteLayoutForHitTest()
        check(math.abs(restored.y-bottom.y)<1 and math.abs(restored.h-bottom.h)<1,
            "context controls reuse a stable bottom row")
        g.player.x=oldX hud:Update() UI.Layout()
    end
    touchTarget(exitBounds,"trial-exit")
    for _=1,20 do g:Update(0.034,0,0) end
    check(g.state=="playing","standing in the ring without touching the button keeps combat active")
    tap("trial-exit")
    hud:Update()
    check(g.trial.exit.departing and not exitButton:IsVisible(),"touching Exit starts the countdown once")
    for _=1,20 do g:Update(0.034,0,0) end
    check(g.state=="shop" and g.trial.exit.used and g.trialTimeSaved>0,"holding position completes the real exit path")
    print("[ExplicitExitChecks] touch requires deliberate exit")
    g:Start()
    g.wave=3 g.waveTime=30 g.enemies={}
    g.weaponEvolutions[1]=true g.recipeUnlocks={{kind=1}}
    Survival.Pickup(g,{kind="material",value=10,x=g.player.x,y=g.player.y,treasure=true})
    hud:Update() UI.Layout()
    local challengeButton=hud.root:FindById("trial-challenge")
    local challengeBounds=challengeButton:GetAbsoluteLayoutForHitTest()
    bottom=hud.bottom:GetAbsoluteLayoutForHitTest()
    check(challengeButton:IsVisible() and challengeBounds.x>=0
        and challengeBounds.x+challengeBounds.w<=UI.GetWidth()+1
        and contextFits(challengeBounds),"the optional guard action fits without overlapping skills")
    check(challengeBounds.x>=exitButton:GetAbsoluteLayoutForHitTest().x
        +exitButton:GetAbsoluteLayoutForHitTest().w-1 or not docked,
        "docked guard and exit actions have separate touch rectangles")
    touchTarget(challengeBounds,"trial-challenge")
    tap("trial-challenge")
    hud:Update() UI.Layout()
    check(g.challengeAttempts==1 and g.trial.challenge and #g.trial.challenge.enemies==3
        and not challengeButton:IsVisible() and exitButton:IsVisible(),
        "touch starts a single guard encounter and keeps the exit available")
    g:Start() g.wave=3 g.waveTime=30 g.enemies={}
    g.weaponEvolutions[1]=true g.recipeUnlocks={{kind=1}}
    Survival.Pickup(g,{kind="material",value=10,x=g.player.x,y=g.player.y,treasure=true})
    pressKey(KEY_C)
    check(g.challengeAttempts==1 and #g.trial.challenge.enemies==3,
        "the keyboard guard request uses the same eligibility checks")
    g.state="paused" pressKey(KEY_C)
    check(g.challengeAttempts==1,"paused keyboard input cannot repeat the encounter")
    print("[GuardChallengeUI] touch, keyboard and contextual controls passed")
    local function revealAndTap(id)
        hud:Update() UI.Layout()
        local scroll=hud.root:FindById("menu-scroll")
        scroll:UpdateContentSize()
        local viewport=scroll:GetAbsoluteLayoutForHitTest()
        local target=hud.root:FindById(id)
        local bounds=target:GetAbsoluteLayoutForHitTest()
        local _,offset=scroll:GetScroll()
        local delta=math.max(0,bounds.y+bounds.h-viewport.y-viewport.h+4)
        if bounds.y<viewport.y then delta=bounds.y-viewport.y-4 end
        scroll:SetScroll(0,math.max(0,offset+delta))
        UI.Layout()
        bounds=target:GetAbsoluteLayoutForHitTest()
        print("[ScrollTarget] "..cjson.encode({id=id,bounds=bounds,viewport=viewport,offset=offset,delta=delta,
            height=target.props.height,minHeight=target.props.minHeight,cssScale=T.CssScale(),uiWidth=UI.GetWidth()}))
        check(bounds.y>=viewport.y-1 and bounds.y+bounds.h<=viewport.y+viewport.h+1,
            "the menu action is scrolled into its real touch viewport")
        touchTarget(bounds,id)
        tap(id)
        hud:Update() UI.Layout()
    end
    g.state="title" g:SetWeapon(1) g:Start()
    hud:Update() UI.Layout()
    local pausedTime,pausedHp=g.runTime,g.player.hp
    tap("pause") hud:Update() UI.Layout()
    local muted=g.soundMuted
    revealAndTap("pause-audio")
    check(g.state=="paused" and g.soundMuted~=muted and g.runTime==pausedTime and g.player.hp==pausedHp,
        "the pause audio action changes sound while retaining the paused run")
    tap("resume") hud:Update() UI.Layout()
    check(g.state=="playing" and not hud.root:FindById("pause-controls"),
        "the pause resume action removes its instructions and returns to the same run")
    g.autoFuse=true
    Survival.EndWave(g) hud:Update() UI.Layout()
    local offer=g.shop[1]
    local walletBefore=g.gold
    revealAndTap("fusion-mode")
    check(not g.autoFuse and g.shop[1]==offer and g.gold==walletBefore,
        "changing the buying mode retains the actual offer and wallet")
    revealAndTap("buy-1")
    check(#g.loadout==2 and g.loadout[1].tier==1 and g.loadout[2].tier==1
        and g.gold==walletBefore-offer.cost,"expansion mode buys a second real weapon instead of fusing")
    revealAndTap("fusion-mode")
    check(g.autoFuse,"the same buying control switches back to fusion")
    g:Start() Survival.EndWave(g) hud:Update() UI.Layout()
    revealAndTap("buy-1")
    check(#g.loadout==1 and g.loadout[1].tier==2,"fusion mode still buys the actual tier II starter upgrade")
    print("[PauseBuyingUI] pause audio/resume and both real buying modes passed")
    g:Start() Survival.EndWave(g)
    g.loadout={}
    for i=1,6 do g.loadout[i]={kind=(i-1)%3+1,tier=1,cd=0,angle=0} end
    g.autoFuse=false g.gold=100
    hud:Update() UI.Layout()
    local fullBuy=hud.root:FindById("buy-1")
    local fullWallet=g.gold
    check(fullBuy.props.disabled and fullBuy.props.text=="武器槽已满",
        "full expansion mode explains and disables the impossible purchase")
    tap("buy-1")
    check(g.gold==fullWallet and #g.loadout==6 and not g.shop[1].sold,
        "touching a disabled full-slot purchase cannot spend materials")
    revealAndTap("fusion-mode")
    check(not hud.root:FindById("buy-1").props.disabled,
        "switching to fusion immediately re-enables the matching full-slot purchase")
    revealAndTap("buy-1")
    check(#g.loadout==6 and g.loadout[1].tier==2 and g.gold==fullWallet-8,
        "the enabled purchase performs its predicted fusion at full capacity")
    for _,w in ipairs(g.loadout) do w.tier=4 end
    g.forgeVouchers=1 g.shopRevision=g.shopRevision+1
    hud:Update() UI.Layout()
    for kind=1,3 do
        check(hud.root:FindById("forge-claim-"..kind).props.disabled,
            "forge choices also respect full slots and the tier IV ceiling")
    end
    revealAndTap("sell-1")
    check(#g.loadout==5 and not hud.root:FindById("forge-claim-1").props.disabled,
        "freeing a slot immediately makes the real forge choice available")
    local forgedWallet=g.gold
    revealAndTap("forge-claim-1")
    check(g.forgeVouchers==0 and #g.loadout==6 and g.gold==forgedWallet,
        "the re-enabled forge choice uses one voucher without spending materials")
    for kind=1,2 do
        g:Start() Survival.EndWave(g)
        g.wave=5
        ---@type table[]
        g.loadout={}
        g.loadout[1]={kind=kind,tier=2,cd=0,angle=0}
        g.gold=100 g.autoFuse=true
        g.shop={{type="weapon",kind=kind,tier=2,cost=46,sold=false}}
        g.shopRevision=g.shopRevision+1
        hud:Update() UI.Layout()
        local shown=hud.root:FindById("shop-stats-1").props.text
        revealAndTap("buy-1")
        local actual=g:WeaponStats(g.loadout[1])
        check(shown:find(string.format("间隔 %.2fs",actual.cooldown),1,true),
            "the displayed fused cadence agrees with the actual bought weapon after resonance changes")
        if kind==2 then
            check(actual.pierce==3 and shown:find("穿透 3 名",1,true),
                "the bow purchase visibly previews its real resonance piercing benefit")
        end
    end
    print("[ShopCapacityUI] disabled purchase, mode switch, full-slot fusion, sale and forge claim passed")
    g.state="title" g:SetWeapon(1) g.swordRecipeRoute="cleave" g:Start()
    Survival.EndWave(g)
    hud:Update() UI.Layout()
    local stock=g.shop[1]
    revealAndTap("sword-route-breaker")
    check(g.swordRecipeRoute=="breaker" and g.shop[1]==stock and #g.recipeUnlocks==0,
        "touch selects the heavy goal without changing the first purchase or granting a core")
    revealAndTap("buy-1")
    check(g.loadout[1].tier==2,"the heavy path uses the existing first-wave fusion")
    tap("next-wave")
    Survival.EndWave(g)
    g.gold=100 g.forgeVouchers=1
    hud:Update() UI.Layout()
    check(g.shop[1].type=="item" and g.shop[1].item.name=="磨刀石",
        "the next normal shop follows the selected sword route")
    revealAndTap("buy-1")
    local evolveHeavy=hud.root:FindById("recipe-quick-evolve")
    check(evolveHeavy~=nil,"the purchased heavy relic exposes the existing quick evolution action")
    revealAndTap("recipe-quick-evolve")
    check(g.forgeVouchers==0 and #g.recipeUnlocks==1 and g.recipeUnlocks[1].name=="破阵重斩"
        and not hud.root:FindById("sword-route-cleave"),
        "heavy evolution spends one voucher and commits the route")
    alignedActions("recipe-card-","recipe-evolve-",3,10)
    tap("next-wave")
    hud:Update()
    check(g.state=="playing" and g.wave==3 and hud.weaponLabel.props.text:find("重斩",1,true)
        and g.floats[1].text:find("破阵重斩",1,true),
        "the heavy route carries its actual name and combat cue into the next wave")
    g:Finish(false)
    snapshot("heavy-route-defeat","restart")
    goal=hud.root:FindById("retry-goal")
    check(goalText("retry-goal-detail"):find("重斩",1,true),
        "the retry guidance describes the equipped heavy route")
    tap("restart")
    check(g.wave==1 and g.swordRecipeRoute=="breaker" and not g.weaponEvolutions[1],
        "the normal retry keeps the chosen route and resets the earned evolution")
    g.state="title" g:SetWeapon(3) g:Start() g.wave=8 g:Finish(true)
    snapshot("staff-victory-back-to-cleave","restart")
    goal=hud.root:FindById("retry-goal")
    check(goalText("retry-goal-target"):find("血月回斩",1,true),
        "the next-build cycle returns from the staff to the base sword route")
    revealAndTap("restart-suggested")
    check(g.starter==1 and g.swordRecipeRoute=="cleave" and not g.weaponEvolutions[1],
        "the cycle selects its displayed route without granting its evolution")
    print("[SwordBranchUI] route choice, real purchases, evolution, combat and retry passed")
    g.state="title" g:SetArena(1)
    snapshot("arena-choice-open","start")
    revealAndTap("arena-toggle")
    check(g.arena==2 and hud.root:FindById("arena-toggle").props.text:find("断柱回廊",1,true),
        "native touch selects and names the alternate arena")
    tap("start") hud:Update()
    check(g.wave==1 and #g.pillars==4 and hud.stage.props.text:find("回廊",1,true),
        "the selected arena loads its real collision geometry and combat label")
    HandleDungeonRender()
    Survival.EndWave(g)
    hud:Update() UI.Layout()
    check(g.shop[1].starterDiscount and g.shop[1].cost==8,"the new arena keeps the normal opening economy")
    tap("buy-1") tap("next-wave") hud:Update()
    check(g.wave==2 and g.arena==2 and g.loadout[1].tier==2 and #g.pillars==4,
        "native shopping reaches wave two in the selected arena")
    g:Finish(false) snapshot("gallery-retry","restart")
    tap("restart") hud:Update()
    check(g.arena==2 and g.wave==1 and #g.pillars==4,"normal retry retains the selected arena")
    g.wave=8 g:Finish(true) snapshot("gallery-next-build","restart")
    revealAndTap("restart-suggested")
    check(g.arena==2 and g.wave==1 and #g.pillars==4 and #g.recipeUnlocks==0,
        "the suggested build retains the arena and resets earned power")
    g:Finish(false) snapshot("gallery-return-title","restart")
    tap("back-title") hud:Update() UI.Layout()
    revealAndTap("arena-toggle")
    check(g.arena==3 and hud.root:FindById("arena-toggle").props.text:find("熔火祭坛",1,true),
        "arena toggle reaches Molten Altar")
    revealAndTap("arena-toggle")
    check(g.arena==4 and hud.root:FindById("arena-toggle").props.text:find("冰封猎场",1,true),
        "arena toggle reaches Frost Hunting Ground")
    revealAndTap("arena-toggle")
    tap("start") hud:Update()
    check(g.arena==1 and #g.pillars==2,"the original arena remains selectable through native touch")
    print("[ArenaUI] select, start, first purchase, next wave, both retries and switch back passed")
    local ProgressSave=require "ProgressSave"
    g.save.journal=ProgressSave.NormalizeJournal({}) g.journalRevision=g.journalRevision+1
    g.journalNewGoals={}
    g.state="title" g:SetWeapon(1) g.swordRecipeRoute="cleave"
    snapshot("journal-entry","start")
    local book=hud.root:FindById("open-journal")
    local bookBounds=book:GetAbsoluteLayoutForHitTest()
    check(bookBounds.y>=0 and bookBounds.y+bookBounds.h<=UI.GetHeight()+1,
        "the journal entry stays visible beside the main start action")
    touchTarget(bookBounds,"open-journal")
    local runs,role,starter=g.save.runs,g.role,g.starter
    tap("open-journal") snapshot("journal-empty","journal-back")
    check(g.state=="journal" and hud.root:FindById("journal-summary"):GetChildren()[1].props.text:find("0 / 9",1,true),
        "the journal names the nine goals without inventing legacy completion")
    for _,id in ipairs({"sword_cleave","sword_breaker","bow_base","staff_base"}) do
        check(hud.root:FindById("journal-core-"..id) and hud.root:FindById("mastery-"..id),
            "each distinct core has a recipe entry and a mastery marker")
    end
    revealAndTap("mastery-twoRoles") -- scroll without a click callback; prove the last goal is reachable
    local summary=hud.root:FindById("journal-summary")
    check(summary~=nil,"journal content survives scrolling to its final goal")
    pressKey(KEY_RETURN) hud:Update() UI.Layout()
    check(g.state=="title" and g.save.runs==runs and g.role==role and g.starter==starter,
        "leaving the journal preserves choices and does not start or settle a run")
    tap("open-journal") hud:Update() UI.Layout()
    tap("journal-back") hud:Update() UI.Layout()
    check(g.state=="title","native touch returns from the journal")
    tap("start") Survival.EndWave(g) hud:Update() UI.Layout()
    tap("buy-1")
    g.gold=100 g.forgeVouchers=1
    check(g:RerollShop(),"journal discovery fixture pays for an ordinary shop refresh")
    hud:Update() UI.Layout()
    revealAndTap("buy-1") revealAndTap("recipe-quick-evolve")
    check(g.save.journal.cores.sword_cleave.formed and #g.journalNewGoals==1 and g.saveDirty,
        "real touch purchases and evolution immediately add the discovery record")
    g:Finish(false) snapshot("journal-new-record-result","restart")
    check(hud.root:FindById("journal-result")~=nil,"settlement shows its new record without replacing the replay goal")
    tap("back-title") hud:Update() UI.Layout()
    tap("open-journal") snapshot("journal-discovered","journal-back")
    check(hud.root:FindById("journal-summary"):GetChildren()[1].props.text:find("1 / 9",1,true)
        and hud.root:FindById("journal-next-goal").props.text:find("破阵重斩",1,true),
        "reopening the journal reflects discovery and a single next unfinished goal")
    pressKey(KEY_ESCAPE) hud:Update() UI.Layout()
    -- Intercept the production save adapter; this exercises focus/failure/retry
    -- without ever writing or clearing the player's real save.
    local write=ProgressSave.Write
    local attempts=0
    ---@type JournalProgress?
    local savedJournal
    local ok,message=pcall(function()
        DungeonApp.testing=false
        ProgressSave.Write=function(_path,progress,generation)
            attempts=attempts+1 savedJournal=ProgressSave.NormalizeJournal(progress.journal)
            if attempts==1 then return nil,"qa_write_failure" end
            return generation+1
        end
        local focus=VariantMap() focus["Focus"]=Variant(false)
        SendEvent("InputFocus",focus)
        check(g.saveDirty and attempts==1,"failed focus save leaves discovered progress pending")
        g:Start()
        check(g.saveDirty and g.save.journal.cores.sword_cleave.formed and not g.weaponEvolutions[1],
            "retry retains pending journal data and resets earned power")
        SendEvent("InputFocus",focus)
        check(attempts==2 and not g.saveDirty and savedJournal.cores.sword_cleave.formed,
            "a later focus event saves the same discovery after retry")
    end)
    ProgressSave.Write=write DungeonApp.testing=true
    check(ok,tostring(message))
    print("[JournalUI] native entry, scrolling, purchases, records, keyboard return and pending-save retry passed")
    for contract=2,4 do
        g.state="title" g:SetContract(1)
        snapshot("contract-choice-"..contract,"start")
        revealAndTap("contract-select-"..contract)
        local rule=Survival.Contracts[contract]
        check(g.contract==contract and hud.root:FindById("contract-rule").props.text==rule.desc
            and hud.root:FindById("start").props.text:find(rule.short,1,true),
            "touch selection exposes the rule and names the selected challenge on Start")
        local previous=g.save.journal.contracts[rule.id]
        tap("start") hud:Update()
        check(g.state=="playing" and g.contract==contract and g.player.potions==(contract==2 and 1 or 2)
            and hud.stage.props.text:find(rule.short,1,true),"starting applies the selected independent challenge")
        Survival.EndWave(g) hud:Update() UI.Layout()
        tap("buy-1") tap("next-wave") hud:Update()
        check(g.wave==2 and g.contract==contract,"normal first shopping retains the selected challenge")
        g:Finish(false) snapshot("contract-defeat-"..contract,"restart")
        check(hud.root:FindById("contract-result") and g.save.journal.contracts[rule.id]==previous,
            "a failed challenge shows its result and leaves existing clear credit intact")
        tap("restart") hud:Update()
        check(g.contract==contract and g.wave==1,"normal retry retains the challenge rule")
        g.wave=8 g:Finish(true) snapshot("contract-victory-"..contract,"restart")
        check(g.save.journal.contracts[rule.id]==previous+1,"challenge victory records one clear")
        revealAndTap("restart-suggested")
        check(g.contract==contract and g.wave==1 and #g.recipeUnlocks==0,
            "suggested build retry retains the rule without granting earned powers")
    end
    g.state="title" g:SetContract(1) hud:Update() UI.Layout()
    tap("open-journal") snapshot("contract-ledger","journal-back")
    for _,id in ipairs({"scarce","hunters","elite"}) do
        check(hud.root:FindById("journal-contract-"..id)~=nil,"each independent challenge has a visible ledger entry")
    end
    local runsBefore=g.save.runs
    revealAndTap("prepare-contract-4")
    check(g.state=="title" and g.contract==4 and g.save.runs==runsBefore,
        "preparing a challenge from its ledger returns to setup without starting or settling a run")
    revealAndTap("contract-select-1")
    tap("start") hud:Update()
    check(g.contract==1 and g.player.potions==2,"native touch returns to the original standard rules")
    print("[ContractUI] rule selection, descriptions, shopping, results, both retries, ledger and standard mode passed")
    g.state="title" g:SetTheme(1) g:SetArena(1) g:SetWeapon(1) g.role=4
    snapshot("theme-free-setup","start")
    revealAndTap("theme-toggle")
    check(g.theme==2 and g.arena==2 and g.role==1 and g.starter==3 and g.contract==1
        and hud.root:FindById("theme-rule").props.text:find("后排法师",1,true),
        "native selection applies and describes the documented theme preset")
    snapshot("theme-selected","start")
    tap("start") hud:Update()
    check(g.theme==2 and #g.pillars==4 and g.loadout[1].kind==3
        and hud.stage.props.text:find("余烬",1,true),"theme start loads its actual arena, weapon and HUD identity")
    Survival.EndWave(g) hud:Update() UI.Layout()
    tap("buy-1") tap("next-wave") hud:Update()
    check(g.wave==2 and g.loadout[1].tier==2 and g.theme==2,"the theme retains its normal first purchase and next wave")
    Survival.EndWave(g) hud:Update() UI.Layout() tap("next-wave")
    g.waveTime=g.waveDuration-4
    ---@type RunDirectorAPI
    local Director=require "RunDirector"
    Director.Frame(g,0)
    check(g.themeFormationCount>0 and g.themeFormationEnemies>0,"the themed wave triggers its real scheduled formation")
    HandleDungeonRender()
    local clears=g.save.journal.themes.ember_gallery
    g:Finish(false) snapshot("theme-defeat","restart")
    check(hud.root:FindById("theme-result") and g.save.journal.themes.ember_gallery==clears,
        "theme defeat shows the result without granting a clear")
    tap("restart") hud:Update()
    check(g.theme==2 and g.wave==1 and g.arena==2 and g.themeFormationCount==0,
        "normal theme retry retains setup and clears the encounter counters")
    g.wave=8 g:Finish(true) snapshot("theme-victory","restart")
    check(g.save.journal.themes.ember_gallery==clears+1,"a theme victory adds exactly one clear")
    revealAndTap("restart-suggested")
    check(g.theme==2 and g.arena==2 and g.wave==1 and #g.recipeUnlocks==0,
        "suggested builds retain the theme while resetting earned power")
    g:Finish(false) snapshot("theme-return-title","restart")
    tap("back-title") hud:Update() UI.Layout()
    revealAndTap("arena-toggle")
    check(g.arena==3 and g.theme==1,"choosing another arena removes the incompatible theme visibly")
    revealAndTap("arena-toggle")
    revealAndTap("arena-toggle")
    check(g.arena==1 and g.theme==1,"arena cycle wraps back to Open Dungeon in free setup")
    tap("open-journal") snapshot("theme-ledger","journal-back")
    check(hud.root:FindById("journal-theme-ember_gallery")~=nil,"the theme has a discoverable replay and record card")
    local before=g.save.runs
    revealAndTap("prepare-theme-2")
    check(g.state=="title" and g.theme==2 and g.arena==2 and g.starter==3 and g.role==1 and g.save.runs==before,
        "journal preparation applies the explicit preset without starting or settling a run")
    revealAndTap("theme-toggle")
    check(g.theme==3 and g.arena==1 and g.starter==2 and g.role==3,
        "theme toggle advances cleanly to the second curated theme preset")
    revealAndTap("theme-toggle")
    check(g.theme==1 and g.arena==1 and g.starter==2,"returning to free setup retains the visible manual choices")
    print("[ThemeUI] preset, scheduled formation, shopping, both retries, arena switch, ledger and free setup passed")
    for _,source in ipairs({"hunter_charge","boss_charge","mage_projectile","mage_hazard"}) do
        g:Start() g.wave=5 g.save.bestWave=8 g.player.invuln=0
        g.kills=1234 g.earnedGold=12345 g.runTime=123.4
        g:Hurt(10000,source)
        snapshot("defeat-feedback-"..source,"restart")
        checkResultStats()
        local reason=hud.root:FindById("defeat-source")
        local advice=hud.root:FindById("defeat-tip")
        local card=hud.root:FindById("retry-goal")
        check(reason and advice and card and g.defeatSource==source,
            "real fatal damage displays its named reason and one action hint")
        local r,a,c=reason:GetAbsoluteLayoutForHitTest(),advice:GetAbsoluteLayoutForHitTest(),card:GetAbsoluteLayoutForHitTest()
        check(r.y>=c.y and r.y+r.h<=a.y+1 and a.y+a.h<=c.y+c.h+1,
            "fatal source and advice remain ordered inside the result goal")
        local viewport=hud.root:FindById("menu-scroll"):GetAbsoluteLayoutForHitTest()
        check(c.y>=viewport.y-1 and c.y+c.h<=viewport.y+viewport.h+1,
            "failure reason, advice and the next goal fit the initial result viewport")
        tap("restart") hud:Update() UI.Layout()
        check(g.state=="playing" and not g.defeatSource and not hud.root:FindById("defeat-source"),
            "a real retry clears the previous explanation")
    end
    g.player.invuln=0 g:Hurt(10,"mage_projectile") g:Finish(false) snapshot("defeat-feedback-abandon","restart")
    check(hud.root:FindById("defeat-source").props.text=="主动结束本局"
        and not hud.root:FindById("defeat-tip"),"voluntary settlement does not blame a previous hit")
    tap("restart") g:Finish(true) snapshot("defeat-feedback-victory","restart")
    check(not hud.root:FindById("defeat-source") and not hud.root:FindById("defeat-tip"),
        "victory keeps the existing single next-build goal without death advice")
    print("[DefeatFeedbackUI] first death, four causes, visible hints, real retries, abandonment and victory passed")
    g.state="title" g:SetArena(2) g:Start()
    g.wave=7 g.waveActive=false g.state="shop" g:BeginWave()
    local guardian=g.enemies[1] guardian.born=0.5 guardian.bossCd=0 g.player.invuln=100
    g:UpdateEnemy(guardian,0.01) hud:Update() UI.Layout()
    local phaseColor=hud.objective.props.fontColor
    check(hud.objective.props.text:find("首领蓄力",1,true) and phaseColor[1]==T.C.gold[1]
        and phaseColor[2]==T.C.gold[2] and phaseColor[3]==T.C.gold[3],
        "the existing HUD makes the actual boss windup readable without world-space text")
    while guardian.windup>0 do g:UpdateEnemy(guardian,0.01) end
    hud:Update()
    check(hud.objective.props.text:find("首领冲锋",1,true),"the HUD follows the real dash rather than leaving stale windup advice")
    while guardian.charge>0 do g:UpdateEnemy(guardian,0.01) end
    snapshot("boss-hud-recovery","pause")
    check(hud.objective.props.text:find("反击窗口",1,true) and guardian.bossRecovery>0,
        "the actual post-charge window has a readable HUD counterpart")
    local hint=hud.objective:GetAbsoluteLayoutForHitTest()
    local waveHud=hud.root:FindById("wave-hud"):GetAbsoluteLayoutForHitTest()
    check(hint.x>=waveHud.x and hint.y+hint.h<=waveHud.y+waveHud.h+1,
        "the boss phase hint stays inside the existing HUD at every size")
    g:UpdateEnemy(guardian,0.8) hud:Update()
    check(not hud.objective.props.text:find("反击窗口",1,true),"the attack window hint clears when the real timer expires")
    print("[BossPhaseHUD] actual windup, dash, recovery, bounds and expiry passed")
    local View=require "DungeonView"
    local Camera=require "ArenaCamera"
    UI.Layout()
    local bounds=hud:CombatViewport()
    local hp,clock=g.player.hp,g.runTime
    for _,x in ipairs({63,480,897}) do
        g.player.x=x
        local camera=View.Layout(g,bounds)
        if graphics:GetWidth()<graphics:GetHeight() then
            check(camera.zoomed and camera.scale>graphics:GetWidth()/math.max(1,graphics:GetDPR())/960,
                "the real portrait HUD leaves room for an enlarged arena")
            local sx,sy=Camera.Screen(camera,g.player.x,g.player.y)
            local radius=g.player.r*camera.scale
            check(sx-radius>=bounds.x-1 and sx+radius<=bounds.x+bounds.w+1
                and sy-radius>=bounds.y-1 and sy+radius<=bounds.y+bounds.h+1,
                "the real camera keeps the player clear of HUD and skills at either wall")
        elseif hud.compact then
            check(camera.zoomed and camera.landscape,"short landscape follows inside the actual HUD bounds")
        else check(not camera.zoomed and camera.fitted,"desktop fits the complete arena clear of the actual HUD") end
        HandleDungeonRender()
    end
    check(g.player.hp==hp and g.runTime==clock,"projection and actual drawing do not advance combat")
    if not hud.portrait then
        for _,x in ipairs({63,480,897}) do
            for _,y in ipairs({111,312,513}) do
                g.player.x=x g.player.y=y
                local camera=View.Layout(g,bounds)
                local sx,sy=Camera.Screen(camera,x,y)
                check(sx-24*camera.scale>=camera.x-1 and sx+24*camera.scale<=camera.x+camera.vw+1
                    and sy-42*camera.scale>=camera.y-1 and sy+6*camera.scale<=camera.y+camera.vh+1,
                    "the actual landscape HUD leaves the complete hero visible at walls and corners")
            end
        end
        print(hud.compact and "[LandscapeEdges] nine positions inside actual HUD-safe bounds passed"
            or "[DesktopEdges] nine positions inside actual HUD-safe bounds passed")
    end
    g.touchActive=true g.stickScreenX=graphics:GetWidth()/math.max(1,graphics:GetDPR())*0.18
    g.stickScreenY=graphics:GetHeight()/math.max(1,graphics:GetDPR())*0.64 g.stickMX=1 g.stickMY=0
    HandleDungeonRender() g.touchActive=false
    print("[CameraNative] actual HUD bounds, edge positions, landscape and screen-space joystick draw passed")
    g.state="title" hud:Update()
    print("[UIStyleTests] "..checks.." native layout and state checks passed")
end

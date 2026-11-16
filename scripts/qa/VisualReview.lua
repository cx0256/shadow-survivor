-- Controlled stills, not a playtest. Change only this fixture selector between
-- screenshot invocations; retain the selector and source hash with each image.
local REVIEW_CASE="defeat"
require "main"
local UI=require "urhox-libs/UI"
local T=require "DungeonTheme"
---@type SurvivorRulesAPI
local Survival=require "Survival"
local View=require "DungeonView"
local Camera=require "ArenaCamera"
local Trials=require "CombatTrials"

DungeonApp.onReady=function()
    DungeonApp.testing=true -- No player progress writes from any fixture.
    local g=DungeonApp.game
    g:Init({runs=4,bestWave=5})
    math.randomseed(20261110)
    if REVIEW_CASE=="title" then
        -- Retain the real title state and the real UI bindings.
    elseif REVIEW_CASE=="camera-motion" or REVIEW_CASE=="guard-choice" or REVIEW_CASE=="guard-active" then
        g:SetArena(2) g:Start() g.wave=2 g.waveActive=false g.state="shop" g:BeginWave()
        g.waveTime=30 g.runTime=10
        g.enemies={} g.drops={}
        -- Controlled, already-formed build for the two contextual actions.
        g.loadout[1].tier=2 g.weaponEvolutions[1]=true g.recipeUnlocks={{kind=1}}
        g.player.x=480 g.player.y=312
        if REVIEW_CASE~="camera-motion" then
            Survival.Pickup(g,{kind="material",value=10,x=g.player.x,y=g.player.y,treasure=true})
            assert(Trials.CanExit(g) and Trials.CanChallenge(g),"the guard still opens both real context actions")
            if REVIEW_CASE=="guard-active" then assert(g:RequestChallenge(),"the still accepts the real guard group") end
        end
    elseif REVIEW_CASE=="journal" then
        DungeonApp.ui:Update()
        DungeonApp.ui.root:FindById("open-journal").props.onClick()
        assert(g.state=="journal","the still opens the actual journal action")
    elseif REVIEW_CASE=="pause" or REVIEW_CASE=="pause-bottom" then
        g:Start() DungeonApp.ui:Update()
        DungeonApp.ui.root:FindById("pause").props.onClick()
        assert(g.state=="paused","the still opens the actual pause action")
    elseif REVIEW_CASE=="victory" then
        g:Start() g.wave=8 g:Finish(true)
        assert(g.state=="win","the controlled victory uses the real settlement builder")
    elseif REVIEW_CASE=="defeat" or REVIEW_CASE=="first-defeat" then
        if REVIEW_CASE=="first-defeat" then g:Init({}) end
        g:Start()
        if REVIEW_CASE=="defeat" then g.wave=5 end
        g.player.invuln=0
        g:Hurt(10000,REVIEW_CASE=="defeat" and "mage_hazard" or "bat_contact")
        assert(g.state=="dead" and g.defeatSource,"the still uses real lethal damage and settlement")
    elseif REVIEW_CASE=="shop" or REVIEW_CASE=="first-shop" or REVIEW_CASE=="full-shop" then
        g:Start() g.wave=REVIEW_CASE=="shop" and 3 or 1 g.gold=100
        Survival.EndWave(g)
        if REVIEW_CASE=="full-shop" then
            g.loadout={}
            for i=1,6 do g.loadout[i]={kind=(i-1)%3+1,tier=4,cd=0,angle=0} end
            g.forgeVouchers=1 g.autoFuse=true g.shopRevision=g.shopRevision+1
        end
        assert(g.state=="shop" and #g.shop>0,"the still uses the real wave-end shop")
    elseif REVIEW_CASE=="boss-warning" or REVIEW_CASE=="boss-recovery" then
        g:SetArena(2) g:Start()
        g.wave=7 g.waveActive=false g.state="shop" g:BeginWave()
        local boss=g.enemies[1] boss.born=0.5 boss.bossCd=0
        g.player.invuln=100
        g:UpdateEnemy(boss,0.01)
        assert(boss.windup>0 and boss.bossProfile,"the still uses a real gallery boss warning")
        if REVIEW_CASE=="boss-recovery" then
            while boss.windup>0 or boss.charge>0 do g:UpdateEnemy(boss,0.01) end
            assert(boss.bossRecovery>0,"the still uses real post-charge recovery")
            g:Move(g.player,105,64)
            g:DamageEnemy(boss,80,false)
        end
    elseif REVIEW_CASE=="camera-left" or REVIEW_CASE=="camera-right"
        or REVIEW_CASE=="camera-touch" or REVIEW_CASE=="camera-touch-right" then
        g:SetArena(2) g:Start() g.wave=2 g.waveActive=false g.state="shop" g:BeginWave()
        local right=REVIEW_CASE=="camera-right" or REVIEW_CASE=="camera-touch-right"
        g.player.x=right and 765 or 195
        local hunter=g:SpawnEnemy("hunter",right and 360 or 600,312,false) hunter.bossCd=0
        g:UpdateEnemy(hunter,0.01)
        assert(hunter.windup>0,"the off-screen cue is backed by a real charge windup")
        local bounty=g:SpawnEnemy("bat",right and 130 or 830,380,false) bounty.bounty=true
        g:Kill(bounty)
        if REVIEW_CASE:find("camera-touch",1,true) then
            g.touchActive=true g.stickScreenX=70 g.stickScreenY=390 g.stickMX=1 g.stickMY=0
            DungeonApp.onFrame=function()
                g.touchActive=true g.stickScreenX=70 g.stickScreenY=390 g.stickMX=1 g.stickMY=0
            end
        end
    elseif REVIEW_CASE=="camera-top" then
        g:SetArena(2) g:Start() g.player.x=100 g.player.y=111
        local bounty=g:SpawnEnemy("bat",830,108,false) bounty.bounty=true g:Kill(bounty)
    elseif REVIEW_CASE=="camera-objective" or REVIEW_CASE=="camera-exit" then
        g:SetArena(2) g:Start() g.waveTime=0.01 g:Update(0.02,0,0) g:BeginWave()
        g.player.x=195 g.waveTime=g.waveDuration-4
        for seed=1,100 do
            math.randomseed(seed) g.enemies={} Trials.BeginWave(g) Trials.Frame(g,0)
            if g.trial.state=="active" and g.trial.x>600 then g.qaVisualSeed=seed break end
        end
        assert(g.qaVisualSeed,"fixture finds a real rift beyond the portrait viewport")
        if REVIEW_CASE=="camera-exit" then
            g.player.x=g.trial.x g.player.y=g.trial.y
            for _=1,270 do Trials.Frame(g,0.01) end
            assert(g.trial.exit,"the exit cue follows a real completed rift")
            g.player.x=195 g.player.y=380
        end
    else error("unknown visual fixture: "..REVIEW_CASE) end
    g.time=12
    -- Freeze only this QA instance after constructing the actual state. Main's
    -- lifecycle, input callbacks, HUD updates and NanoVG drawing still run.
    g.Update=function() end
    g.soundMuted=true
    DungeonApp.ui:Update() UI.Layout()
    if REVIEW_CASE=="full-shop" then
        local frames=0
        DungeonApp.onFrame=function()
            frames=frames+1
            if frames==20 then
                DungeonApp.ui.root:FindById("sell-1").props.onClick()
                assert(#g.loadout==5,"the rendered capacity still uses the real sell action")
            elseif frames==140 then
                local hud=DungeonApp.ui
                hud:Update() UI.Layout()
                local scroll=hud.root:FindById("menu-scroll")
                scroll:UpdateContentSize()
                local viewport=scroll:GetAbsoluteLayoutForHitTest()
                local claim=hud.root:FindById("forge-claim-1")
                local r=claim:GetAbsoluteLayoutForHitTest()
                assert(not claim.props.disabled and r.h>0 and r.h<=viewport.h,
                    "the re-enabled forge action has a finite visible height after rendering")
                local _,offset=scroll:GetScroll()
                local delta=math.max(0,r.y+r.h-viewport.y-viewport.h+4)
                if r.y<viewport.y then delta=r.y-viewport.y-4 end
                scroll:SetScroll(0,math.max(0,offset+delta)) UI.Layout()
                r=claim:GetAbsoluteLayoutForHitTest()
                assert(r.y>=viewport.y-1 and r.y+r.h<=viewport.y+viewport.h+1,
                    "the post-sale forge action scrolls fully into the real viewport")
                print("[FullShopScroll] "..cjson.encode({frame=frames,button=r,viewport=viewport,
                    slots=#g.loadout,vouchers=g.forgeVouchers,cssScale=T.CssScale()}))
            end
        end
    end
    if REVIEW_CASE=="camera-motion" then
        local frame,stage=0,"baseline"
        local minY,maxY,minScale,maxScale=math.huge,-math.huge,math.huge,-math.huge
        local guardian
        DungeonApp.onFrame=function()
            frame=frame+1
            if frame==20 then
                stage="counter" g.counterTime=2 g.frenzyCharge=8
            elseif frame==40 then
                stage="bounty"
                local bounty=g:SpawnEnemy("bat",830,380,false)
                bounty.bounty=true bounty.born=0.5 bounty.escapeTime=12
            elseif frame==60 then
                stage="gate"
                g.enemies={}
                Survival.Pickup(g,{kind="material",value=10,x=g.player.x,y=g.player.y,treasure=true})
                assert(Trials.CanExit(g) and Trials.CanChallenge(g),"the sequence opens both real contextual actions")
            elseif frame==80 then
                stage="guards"
                assert(g:RequestChallenge(),"the real guard request changes the objective and contextual controls")
            elseif frame==100 then
                stage="boss-warning"
                g.wave=7 g.state="shop" g.waveActive=false g:BeginWave()
                guardian=g.enemies[1] guardian.born=0.5 guardian.bossCd=0
                g:UpdateEnemy(guardian,0.01)
                assert(guardian.windup>0,"the real boss enters its warning phase")
            elseif frame==120 then
                stage="boss-recovery"
                while guardian.windup>0 or guardian.charge>0 do g:UpdateEnemy(guardian,0.01) end
                assert(guardian.bossRecovery>0,"the real boss enters its recovery phase")
            elseif frame==140 then
                stage="baseline-return"
                g:Start() g.wave=3 g.waveTime=30 g.runTime=10 g.enemies={} g.drops={}
            end
            g.player.x=480 g.player.y=312 g.soundMuted=true g.banner=""
            DungeonApp.ui:Update() UI.Layout()
            local bounds=DungeonApp.ui:CombatViewport()
            local layout=View.Layout(g,bounds)
            local sx,sy=Camera.Screen(layout,480,312)
            if frame>=12 then
                for _,y in ipairs({111,513}) do
                    local edge=Camera.Layout(graphics:GetWidth(),graphics:GetHeight(),graphics:GetDPR(),480,bounds,y)
                    local _,heroY=Camera.Screen(edge,480,y)
                    if layout.zoomed then
                        assert(heroY-42*edge.scale>=edge.y-1
                            and heroY+6*edge.scale<=edge.y+edge.vh+1,
                            "the complete hero stays clear of stable HUD regions at either wall")
                    end
                end
            end
            if frame%20==18 then
                if not layout.zoomed and DungeonApp.ui.compact then
                    local factor=graphics:GetWidth()/math.max(1,graphics:GetDPR())/UI.GetWidth()
                    local left,right=sx-24*layout.scale,sx+24*layout.scale
                    local top,bottom=sy-42*layout.scale,sy+6*layout.scale
                    for _,panel in ipairs({DungeonApp.ui.leftHUD,DungeonApp.ui.rightHUD,DungeonApp.ui.bottom}) do
                        local r=panel:GetAbsoluteLayoutForHitTest()
                        assert(right<=r.x*factor or left>=(r.x+r.w)*factor
                            or bottom<=r.y*factor or top>=(r.y+r.h)*factor,
                            "the stationary landscape hero remains visible outside HUD and controls: "..stage)
                    end
                end
                for _,label in ipairs({DungeonApp.ui.record,DungeonApp.ui.comboLabel,DungeonApp.ui.objective}) do
                    local p=label.props
                    assert(p.whiteSpace=="normal","the HUD message keeps its deliberate multiline flow")
                    local r=label:GetAbsoluteLayoutForHitTest()
                    local fit=UI.MeasureTextFit(p.text,{fontSize=UI.Theme.FontSize(p.fontSize),
                        fontFace=UI.Theme.FontFace(p.fontFamily,p.fontWeight),width=r.w,
                        multiline=true,lineHeight=p.lineHeight,minFontSize=UI.Theme.FontSize(p.fontSize)})
                    assert(r.h>=fit.height-UI.GetWidth()/graphics:GetWidth(),
                        string.format("stable HUD message [%s] needs %.2f, allocated %.2f, width %.2f: %s",
                            stage,fit.height,r.h,r.w,p.text))
                end
            end
            if frame>=12 then
                minY=math.min(minY,sy) maxY=math.max(maxY,sy)
                minScale=math.min(minScale,layout.scale) maxScale=math.max(maxScale,layout.scale)
                print("[CameraMotion] "..cjson.encode({frame=frame,stage=stage,x=sx,y=sy,scale=layout.scale,
                    bounds=bounds,top=DungeonApp.ui.top:GetAbsoluteLayoutForHitTest(),
                    bottom=DungeonApp.ui.bottom:GetAbsoluteLayoutForHitTest(),
                    exit=DungeonApp.ui.exitButton:IsVisible(),guards=DungeonApp.ui.challengeButton:IsVisible(),
                    objective=DungeonApp.ui.objective.props.text,energy=DungeonApp.ui.comboLabel.props.text}))
            end
            if frame==150 then
                print("[CameraMotionSummary] "..cjson.encode({frames=frame,minY=minY,maxY=maxY,
                    displacement=maxY-minY,minScale=minScale,maxScale=maxScale}))
                assert(maxY-minY<=1 and maxScale-minScale<=0.001,
                    "HUD text and context changes must not move or zoom a stationary portrait scene")
            end
        end
    end
    if REVIEW_CASE=="first-shop" or REVIEW_CASE=="victory" or REVIEW_CASE=="pause-bottom" then
        local frames=0
        DungeonApp.onFrame=function()
            frames=frames+1
            if REVIEW_CASE=="pause-bottom" and frames==20 then
                UI.Layout()
                local scroll=DungeonApp.ui.root:FindById("menu-scroll")
                scroll:UpdateContentSize()
                local _,height=scroll:GetContentSize()
                scroll:SetScroll(0,height)
                UI.Layout()
            end
            if frames~=140 then return end
            UI.Layout()
            local hud=DungeonApp.ui
            local id=REVIEW_CASE=="first-shop" and "buy-1"
                or REVIEW_CASE=="pause-bottom" and "pause-audio" or "restart-suggested"
            local action=hud.root:FindById(id)
            assert(action,"the primary menu action exists after rendering")
            local bounds=action:GetAbsoluteLayoutForHitTest()
            local viewport=hud.root:FindById("menu-scroll"):GetAbsoluteLayoutForHitTest()
            local pixel=UI.GetWidth()/graphics:GetWidth()
            assert(bounds.x>=viewport.x-pixel and bounds.x+bounds.w<=viewport.x+viewport.w+pixel
                and bounds.y>=viewport.y-pixel and bounds.y+bounds.h<=viewport.y+viewport.h+pixel,
                "the rendered primary menu action stays fully visible without scrolling: "..id)
            local scale=graphics:GetWidth()/math.max(1,graphics:GetDPR())/UI.GetWidth()
            assert(not hud.compact or bounds.h*scale>=43,
                "the visible menu action retains its touch height")
            print("[MenuVisibleAction] "..cjson.encode({id=id,frame=frames,
                action=bounds,viewport=viewport,cssHeight=bounds.h*scale}))
        end
    end
    if REVIEW_CASE=="shop" then
        -- Wrapped Label height settles during rendering, not the initial Yoga
        -- pass. Inspect the live panel after that, before the screenshot.
        local frames=0
        DungeonApp.onFrame=function()
            frames=frames+1
            if frames~=140 then return end
            UI.Layout()
            local panel=DungeonApp.ui.root:FindById("recipe-progress")
            assert(panel,"the shop still includes its recipe hint")
            local card=panel:GetAbsoluteLayoutForHitTest()
            local pixel=UI.GetWidth()/graphics:GetWidth()
            for _,child in ipairs(panel:GetChildren()) do
                local p=child.props
                local r=child:GetAbsoluteLayoutForHitTest()
                assert(r.y>=card.y-pixel and r.y+r.h<=card.y+card.h+pixel,
                    "rendered recipe content stays inside the panel")
                if child._className=="Label" then
                    local fit=UI.MeasureTextFit(p.text,{fontSize=UI.Theme.FontSize(p.fontSize),
                        fontFace=UI.Theme.FontFace(p.fontFamily,p.fontWeight),width=r.w,
                        multiline=true,lineHeight=p.lineHeight,minFontSize=UI.Theme.FontSize(p.fontSize)})
                    assert(r.h>=fit.height-pixel,"rendered recipe hint reserves its wrapped glyph height")
                    print("[RecipeTextPixels] "..cjson.encode({allocated=r.h,measured=fit.height,
                        card=card,label=r,frame=frames,case=REVIEW_CASE}))
                end
            end
        end
    end
    local camera=View.Layout(g,DungeonApp.ui:CombatViewport())
    print("[VisualReview] "..cjson.encode({case=REVIEW_CASE,state=g.state,wave=g.wave,
        arena=g.arena,testing=DungeonApp.testing,simulationFrozen=true,
        defeatSource=g.defeatSource,w=UI.GetWidth(),h=UI.GetHeight(),camera=camera,markers=Camera.Markers(g,camera),seed=g.qaVisualSeed}))
end

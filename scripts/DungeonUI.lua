-- Native Maker UI: shared theme, fixed menu actions, bounded combat HUD.
local UI=require "urhox-libs/UI"
local T=require "DungeonTheme"
local Screens=require "DungeonScreens"
local Trials=require "CombatTrials"
---@type SurvivorRulesAPI
local Survival=require "Survival"
---@type SeasonPassAPI
local SeasonPass=require "SeasonPass"
local HUD={}
HUD.__index=HUD
local C=T.C

function HUD.New(game)
    local self=setmetatable({},HUD)
    self:Init(game)
    return self
end

function HUD:Init(game)
    self.game=game self.lastState="" self.lastChoice="" self.message=""
    self.modalPage="" self.menuScroll=nil
    self.shopRulesExpanded=false self.feedbackSubmittedThisResult=false
    self.compact=T.TouchLayout() or UI.GetWidth()<600 or graphics:GetWidth()<graphics:GetHeight()
    self.cssScale=T.CssScale()
    local small=self.compact
    local portrait=graphics:GetWidth()<graphics:GetHeight()
    self.portrait=portrait
    self.landscapeRow=small and not portrait
        and graphics:GetWidth()/math.max(1,graphics:GetDPR())>=560
    self.hp=UI.ProgressBar{width="100%",height=7,value=1,borderRadius=0,fillColor=C.red,backgroundColor={48,25,26,255}}
    self.health=T.Label("",small and T.TouchUnits(12) or 14,C.paper)
    self.stage=T.Label("",small and T.TouchUnits(12) or 15,C.paper)
    self.record=T.Label("",small and T.TouchUnits(10) or 12,C.muted)
    self.comboLabel=T.Label("",small and T.TouchUnits(10) or 12,C.gold)
    self.objective=T.Label("",small and T.TouchUnits(10) or 12,C.jade)
    self.objective:SetStyle({id="trial-hud",width="100%"})
    if portrait then
        -- Stable line budgets keep changing messages from moving/zooming the
        -- arena. Two lines retain counter, bounty and objective information.
        self.stage:SetStyle({height=T.TouchUnits(22),flexShrink=0,verticalAlign="top"})
        for _,label in ipairs({self.record,self.comboLabel,self.objective}) do
            label:SetStyle({height=T.TouchUnits(42),flexShrink=0,verticalAlign="top",
                minFontSize=T.TouchUnits(10)})
        end
    end
    self.exitButton=T.Button(small and "撤离本波" or "X  撤离本波",function() game:RequestExit() end,
        "100%","trial-exit","primary")
    self.challengeButton=T.Button("迎战护卫",function() game:RequestChallenge() end,
        "100%","trial-challenge")
    self.weaponLabel=T.Label("",T.TouchUnits(10),C.muted)
    self.weaponLabel:SetStyle({maxWidth=small and "100%" or 240})
    self.hint=T.Label("",11,C.muted)
    self.skillButtons={} self.slots={}
    local controls={}
    local skillEntries=small
        and {{"dash","翻滚"},{"burst","引燃"},{"potion","药水"}}
        or {{"dash","空格 翻滚"},{"whirl","J 旋风"},{"blade","K 剑气"},{"burst","E 引燃"},{"potion","F 药水"}}
    for _,entry in ipairs(skillEntries) do
        local skill=entry[1]
        local b=T.Button(entry[2],function() game:Cast(skill) end,small and 62 or 82,"skill-"..skill)
        if small then b:SetStyle({width=0,flexBasis=0,flexGrow=1,minWidth=0,paddingHorizontal=T.TouchUnits(2)}) end
        self.skillButtons[skill]=b controls[#controls+1]=b
    end
    local pause=T.Button("暂停",function() if game.state=="playing" then game.state="paused" end end,small and T.TouchUnits(48) or 55,"pause")
    self.muteButton=T.Button("静音",function() game.soundMuted=not game.soundMuted end,small and T.TouchUnits(56) or 55,"audio")
    if not small then controls[#controls+1]=pause controls[#controls+1]=self.muteButton end
    local slots={}
    for i=1,6 do
        local name=T.Label("—",small and T.TouchUnits(10) or 11,C.muted,"center")
        local box=UI.Panel{id="weapon-slot-"..i,width=small and T.TouchUnits(25) or 43,height=T.TouchUnits(24),padding=3,
            alignItems="center",justifyContent="center",backgroundColor=C.ink,borderColor=C.line,borderWidth=1,children={name}}
        self.slots[i]={name=name,box=box} slots[#slots+1]=box
    end
    local healthContent={self.health,self.hp}
    if small then healthContent[#healthContent+1]=self.weaponLabel end
    if small and not portrait then healthContent[#healthContent+1]=self.comboLabel end
    self.leftHUD=T.Panel(healthContent,{id="health-hud",width=small and "40%" or 215,padding=8,gap=3,borderColor={93,59,48,255}})
    ---@type Widget[]
    local status={self.stage,self.record,self.objective}
    if not small or portrait then table.insert(status,3,self.comboLabel) end
    ---@type Widget[]
    local topChildren={}
    if portrait then
        -- Use the full width in two rows rather than reserving a tall half-screen
        -- column. Health/clock occupy the first row; energy/objective the second.
        self.leftHUD:SetStyle({width="40%",height=T.TouchUnits(66),padding=4})
        self.health:SetStyle({whiteSpace="nowrap",width="100%",minFontSize=T.TouchUnits(10)})
        self.metricsHUD=UI.Panel{id="wave-stats",width="58%",gap=3,
            children={self.stage,self.record}}
        self.comboLabel:SetStyle({width="48%"})
        self.objective:SetStyle({width="50%"})
        self.rightHUD=T.Panel({T.Row({self.leftHUD,self.metricsHUD},
                {width="100%",alignItems="flex-start",justifyContent="space-between"}),
            UI.Panel{width="100%",flexDirection="row",gap=8,alignItems="flex-start",justifyContent="space-between",
                children={self.comboLabel,self.objective}}},
            {id="wave-hud",width="100%",padding=8,gap=3,borderColor={97,83,57,255}})
        topChildren={self.rightHUD}
    else
        self.rightHUD=T.Panel(status,{id="wave-hud",width=small and "58%" or 360,padding=8,gap=3,borderColor={97,83,57,255}})
        if small then
            self.leftHUD:SetStyle({height=T.TouchUnits(108),flexShrink=0})
            self.rightHUD:SetStyle({height=T.TouchUnits(108),flexShrink=0})
            for _,label in ipairs({self.health,self.weaponLabel,self.stage,self.record}) do
                label:SetStyle({height=T.TouchUnits(22),flexShrink=0,verticalAlign="top"})
            end
            for _,label in ipairs({self.comboLabel,self.objective}) do
                label:SetStyle({height=T.TouchUnits(42),flexShrink=0,verticalAlign="top"})
            end
        else
            -- Two deliberate lines fit counter/bounty and objective messages.
            -- Context actions live below the room, so neither changes its fit.
            for _,entry in ipairs({{self.stage,1},{self.record,1},{self.comboLabel,2},{self.objective,2}}) do
                local label,lines=entry[1],entry[2]
                local p=label.props
                local fontSize=UI.Theme.FontSize(p.fontSize)
                local sample=lines==2 and "国Ag\n国Ag" or "国Ag"
                local fit=UI.MeasureTextFit(sample,{fontSize=fontSize,minFontSize=fontSize,
                    fontFace=UI.Theme.FontFace(p.fontFamily,p.fontWeight),width=344,
                    multiline=true,lineHeight=p.lineHeight})
                -- Native fallback font bounds can exceed fontSize*lineHeight.
                local height=math.ceil(math.max(fit.height,fontSize*p.lineHeight*lines)+2)
                label:SetStyle({height=height,flexShrink=0,verticalAlign="top"})
            end
        end
        topChildren={self.leftHUD,self.rightHUD}
    end
    self.top=UI.Panel{position="absolute",top=8,left=8,right=8,flexDirection="row",justifyContent="space-between",alignItems="flex-start",gap=6,
        pointerEvents="box-none",children=topChildren}
    local bottomContent={}
    if small then
        self.combatInventory=T.Row(slots,{gap=self.landscapeRow and 0 or T.TouchUnits(3)})
        for _,button in ipairs({self.exitButton,self.challengeButton}) do
            button:SetStyle({width=0,flexBasis=0,flexGrow=1,minWidth=0,paddingHorizontal=T.TouchUnits(2)})
        end
        self.contextActions=T.Row({self.exitButton,self.challengeButton},
            {width="100%",gap=T.TouchUnits(4)})
        local slotArea=UI.Panel{height=T.ButtonHeight(),flexGrow=1,flexBasis=0,minWidth=0,
            justifyContent="center",children={self.combatInventory,self.contextActions}}
        if self.landscapeRow then
            slotArea:SetStyle({width=T.TouchUnits(150),flexGrow=0,flexBasis="auto",flexShrink=0})
            for _,button in ipairs({pause,self.muteButton}) do
                button:SetStyle({width=T.TouchUnits(44),paddingHorizontal=T.TouchUnits(2),flexShrink=0})
            end
            controls[#controls+1]=slotArea controls[#controls+1]=pause controls[#controls+1]=self.muteButton
            bottomContent={T.Row(controls,{id="combat-skills",width="100%",gap=T.TouchUnits(4)})}
        else
            bottomContent={T.Row(controls,{id="combat-skills",width="100%",gap=T.TouchUnits(4)}),
                T.Row({slotArea,T.Row({pause,self.muteButton},{gap=T.TouchUnits(4),flexShrink=0})},
                    {width="100%",justifyContent="space-between",flexWrap="no-wrap",gap=T.TouchUnits(4)})}
        end
    else
        self.combatInventory=T.Row({T.Row(slots,{gap=3}),self.weaponLabel},{gap=8})
        for _,button in ipairs({self.exitButton,self.challengeButton}) do button:SetStyle({width=200}) end
        self.contextActions=T.Row({self.exitButton,self.challengeButton},{gap=8,justifyContent="center"})
        local slotArea=UI.Panel{width="100%",height=T.ButtonHeight(),flexShrink=0,
            alignItems="center",justifyContent="center",children={self.combatInventory,self.contextActions}}
        bottomContent={slotArea,
            T.Row(controls,{gap=4,justifyContent="center"})}
    end
    self.bottom=UI.Panel{position="absolute",bottom=8,left=8,right=8,alignItems="center",gap=4,pointerEvents="box-none",children=bottomContent}
    self.modal=UI.Panel{position="absolute",left=0,top=0,right=0,bottom=0,padding=8,backgroundColor={6,10,14,240},
        justifyContent="center",alignItems="center",pointerEvents="auto"}
    self.root=UI.Panel{width="100%",height="100%",pointerEvents="box-none",children={
        UI.SafeAreaView{width="100%",height="100%",nativeMenuInset=true,pointerEvents="box-none",children={self.top,self.bottom,self.modal}}}}
    UI.SetRoot(self.root,true)
    self:Update()
end

function HUD:BuildModal()
    local g=self.game
    local page=g.state=="shop" and ("shop:"..g.wave) or g.state
    local scrollY=0
    if self.modalPage==page and self.menuScroll then
        local _,previousY=self.menuScroll:GetScroll()
        scrollY=previousY
    end
    self.modalPage=page
    self.modal:ClearChildren()
    if g.state=="playing" then
        self.frame=nil self.menuScroll=nil
        self.modal:Hide()
        return
    end
    self.modal:Show()
    local isTitleBackdrop=(g.state=="title" or g.state=="daily" or g.state=="journal")
    self.modal:SetStyle({backgroundColor=isTitleBackdrop and {6,8,16,112} or {6,10,16,226}})
    local body,footer={},{}
    local title,subtitle,kicker="","",""
    if g.state=="title" then
        body,footer=Screens.Title(self)
        title="余烬契约" kicker="◆  THE LAST CONTRACT" subtitle="选择你的生存方式"
    elseif g.state=="journal" then
        body,footer=Screens.Journal(self)
        title="打法记录" kicker="FIELD NOTES" subtitle="记录打法，寻找下一局目标"
    elseif g.state=="daily" then
        body,footer=Screens.Daily(self)
        title="每日试炼" kicker="DAILY TRIAL" subtitle="全服同种子竞争今日高分"
    elseif g.state=="revive" then
        body,footer=Screens.Revive(self)
        title="契约危局" kicker="SECOND CHANCE" subtitle="观看激励视频可原地恢复 60% 生命继续"
    elseif g.state=="shop" then
        body,footer=Screens.Shop(self)
        local r=g.lastWave
        title="余烬补给" kicker="SUPPLY / 第 "..g.wave.." 波完成"
        subtitle="击杀 "..r.kills.." · 材料 +"..r.materials.." · 利息 +"..r.interest.." · 收获 +"..r.harvest
        if T.TouchLayout() and graphics:GetWidth()<graphics:GetHeight() then
            subtitle="击杀 "..r.kills.." · 材料 +"..r.materials.."\n利息 +"..r.interest.." · 收获 +"..r.harvest
        end
    elseif g.state=="paused" then
        body,footer=Screens.Pause(self)
        title="暂歇于阴影" kicker="PAUSED" subtitle="准备好了，就回到战场"
    else
        body,footer=Screens.Result(self)
        title=g.state=="win" and "契约完成" or "契约中断"
        kicker=g.state=="win" and "SURVIVED / 生存成功" or "FALLEN / 本局结束"
        subtitle=g.state=="win" and "你走出了阴影。下一局，换一种生存方式。" or "准备好就再挑战一次。"
    end
    local header=T.Header(kicker,title,subtitle)
    local shortLandscape=T.TouchLayout() and graphics:GetWidth()>graphics:GetHeight()
        and graphics:GetHeight()/math.max(1,graphics:GetDPR())<400
    if shortLandscape then
        -- A short phone needs its vertical space for the shop and its actions.
        -- Keep the actual title and description side by side; the decorative
        -- seal and English kicker can yield space without shrinking controls.
        local name=T.Label(title,20,C.paper)
        local description=T.Label(subtitle,12,C.muted)
        name:SetStyle({width="34%"})
        description:SetStyle({width="64%"})
        header=UI.Panel{width="100%",flexDirection="row",alignItems="center",
            justifyContent="space-between",gap=6,children={name,description}}
    end
    ---@type Widget[]
    local children={header,T.Rule(C.gold)}
    local scroll=UI.ScrollView{id="menu-scroll",width="100%",flexGrow=1,flexBasis=0,minHeight=0,
        scrollY=true,scrollX=false,showScrollbar=true,backgroundColor=isTitleBackdrop and {11,13,22,162} or C.ink,
        children={UI.Panel{width="100%",padding=shortLandscape and 8 or 12,gap=12,children=body}}}
    self.menuScroll=scroll
    children[#children+1]=scroll
    if g.state=="shop" and self.message~="" then children[#children+1]=T.Label(self.message,12,C.gold) end
    children[#children+1]=T.Rule()
    for _,action in ipairs(footer) do
        if type(action.props.onClick)=="function" then
            action:SetStyle({maxWidth="100%"})
            if UI.GetWidth()<600 then action:SetStyle({width="100%"}) end
        end
    end
    local actions=T.Row(footer,{id="menu-actions",width="100%",justifyContent="space-between",flexWrap="wrap",gap=8})
    if UI.GetWidth()<600 then
        actions:SetStyle({flexDirection="column",alignItems="stretch",flexWrap="no-wrap"})
        for _,action in ipairs(footer) do
            if type(action.props.text)=="string" and type(action.props.onClick)~="function" then
                action:SetStyle({whiteSpace="normal",width="100%"})
            end
        end
    end
    children[#children+1]=actions
    local menuHeight=UI.GetHeight()>UI.GetWidth() and (UI.GetHeight()-32) or math.min(760,UI.GetHeight()-32)
    self.frame=T.Panel(children,{id="menu-frame",width=math.min(1120,UI.GetWidth()-32),height=menuHeight,
        maxWidth="100%",maxHeight="100%",padding=shortLandscape and 8 or UI.GetWidth()<600 and 12 or 20,
        gap=shortLandscape and 6 or 10,borderColor=C.gold,backgroundColor=isTitleBackdrop and {18,22,36,192} or C.panel})
    if (g.state=="shop" or g.state=="revive") and g:ShopLocked() then
        local function disableActions(widget)
            if type(widget.props.onClick)=="function" then widget:SetDisabled(true) end
            for _,child in ipairs(widget:GetChildren()) do disableActions(child) end
        end
        disableActions(self.frame)
    end
    T.ApplyMenuTypography(self.frame)
    self.modal:AddChild(self.frame)
    if scrollY>0 then
        UI.Layout()
        scroll:UpdateContentSize()
        local _,contentHeight=scroll:GetContentSize()
        local maxScroll=math.max(0,contentHeight-scroll:GetLayout().h)
        scroll:SetScroll(0,math.min(scrollY,maxScroll))
    end
end

function HUD:Notify(message)
    self.message=message or "" self.lastState=""
end

function HUD:BuyShop(index)
    local ok,message,fusedTier=self.game:BuyShop(index)
    if ok then
        local offer=self.game.shop[index]
        if fusedTier then
            message="合成成功："..T.WeaponName(offer.kind,fusedTier)
        else
            local title=offer.type=="weapon" and T.WeaponName(offer.kind,offer.tier) or offer.item.name
            message="已购入："..title
        end
    end
    self:Notify(message)
end

-- Input positions are framebuffer pixels; hit-test rectangles use UI units.
-- Allow dragging anywhere on the left half outside top/bottom HUD controls.
function HUD:CanStartMovement(x,y)
    local ux=x/graphics:GetWidth()*UI.GetWidth()
    local uy=y/graphics:GetHeight()*UI.GetHeight()
    if self.game.state~="playing" or ux<0 or ux>UI.GetWidth()*0.48
        or uy<0 or uy>UI.GetHeight() then return false end
    for _,widget in ipairs({self.top,self.bottom}) do
        local r=widget:GetAbsoluteLayoutForHitTest()
        if ux>=r.x and ux<=r.x+r.w and uy>=r.y and uy<=r.y+r.h then return false end
    end
    return true
end

function HUD:CombatViewport()
    local top=self.top:GetAbsoluteLayoutForHitTest()
    local bottom=self.bottom:GetAbsoluteLayoutForHitTest()
    local factor=graphics:GetWidth()/math.max(1,graphics:GetDPR())/UI.GetWidth()
    local y=(top.y+top.h)*factor+8
    return {x=8,y=y,w=graphics:GetWidth()/math.max(1,graphics:GetDPR())-16,
        h=math.max(1,bottom.y*factor-8-y),followVertical=self.compact and not self.portrait,
        fitArena=not self.compact and not self.portrait}
end

function HUD:Update()
    local g,p=self.game,self.game.player
    local compact=T.TouchLayout() or UI.GetWidth()<600 or graphics:GetWidth()<graphics:GetHeight()
    if compact~=self.compact or math.abs(T.CssScale()-self.cssScale)>0.001
        or self.portrait~=(graphics:GetWidth()<graphics:GetHeight()) then self:Init(g) return end
    local key=g.state
    if g.state=="playing" then
        self.feedbackSubmittedThisResult=false
    else
        key=table.concat({g.state,g.gold,g.shopRevision,g.starter,g.role,g.arena,g.contract,g.theme,g.forgeVouchers,g.recipeRevision or 0,g.journalRevision,
            self.shopRulesExpanded and 1 or 0,self.feedbackSubmittedThisResult and 1 or 0,
            g.state=="revive" and math.ceil(g.reviveCountdown or 0) or 0,g.dailyBoardRevision or 0,
            g.seasonMode and 1 or 0,g.endlessMode and 1 or 0,
            g.perkPoints or 0,g.level or 1,g.save.gold or 0,g.save.hp or 0,g.save.atk or 0,
            UI.GetWidth(),UI.GetHeight(),g.soundMuted and 1 or 0},":")
    end
    if self.lastChoice~=key or self.lastState~=g.state then
        if self.lastState~=g.state and g.state~="shop" then self.message="" end
        self.lastChoice=key self.lastState=g.state self:BuildModal()
    end
    self.top:SetVisible(g.state=="playing" or g.state=="paused") self.bottom:SetVisible(g.state=="playing")
    local healthRatio=p.hp/p.maxHp
    if self.hp:GetValue()~=healthRatio then self.hp:SetValue(healthRatio) end
    self.health:SetText("生命  "..math.ceil(p.hp).." / "..p.maxHp)
    self.health:SetFontColor(p.hp/p.maxHp<0.3 and C.red or C.paper)
    if g.endlessMode or g.wave>8 then
        self.stage:SetText("深渊  第 "..g.wave.." 波    "..math.ceil(g.waveTime).."s")
    else
        self.stage:SetText(g.arena==2 and ("回廊  "..g.wave.." / 8    "..math.ceil(g.waveTime).."s")
            or ("第 "..g.wave.." / 8 波    "..math.ceil(g.waveTime).."s"))
        if g.contract>1 then
            self.stage:SetText(Survival.Contracts[g.contract].short.."  "..g.wave.." / 8    "..math.ceil(g.waveTime).."s")
        elseif g.theme>1 then
            self.stage:SetText(Survival.Themes[g.theme].short.."  "..g.wave.." / 8    "..math.ceil(g.waveTime).."s")
        end
    end
    self.stage:SetFontColor(g.waveTime<10 and C.red or C.paper)
    local perkTag=(g.perkPoints or 0)>0 and (" · 赐福×"..g.perkPoints) or ""
    self.record:SetText("LV."..(g.level or 1)..perkTag.."   材料 "..g.gold.."   击杀 "..g.kills..(g.combo>=5 and ("   "..g.combo.."连") or ""))
    local frenzyMax=SeasonPass.FrenzyMax(g)
    local burstReady=g.frenzyCharge>=frenzyMax and g.burstRecovery<=0 and g.overdriveTime<=0
    local energy=g.overdriveTime>0 and string.format("◆ 狂热 %.1fs",g.overdriveTime)
        or burstReady and "◆ E 引燃就绪" or ("引燃 "..g.frenzyCharge.." / "..frenzyMax)
    if self.portrait then
        energy=g.overdriveTime>0 and string.format("狂热 %.1fs",g.overdriveTime)
            or burstReady and "引燃就绪" or ("引燃 "..g.frenzyCharge.."/"..frenzyMax)
    end
    for _,e in ipairs(g.enemies) do if e.bounty and not e.dead then
        energy=energy..(self.portrait and " · 追宝" or "  ·  夺宝 ")..math.ceil(e.escapeTime).."s" break
    end end
    if (g.counterTime or 0)>0 then
        energy=energy..string.format(self.portrait and "\n反击 ×1.8 · %.1fs" or "\n反击就绪 ×1.8 · %.1fs",g.counterTime)
    end
    self.comboLabel:SetText(energy) self.comboLabel:SetFontColor((burstReady or g.overdriveTime>0) and C.gold or C.muted)
    local objective=Trials.Status(g,self.portrait)
    local objectiveColor=C.jade
    if g.wave==8 then
        for _,enemy in ipairs(g.enemies) do
            if enemy.kind=="boss" and not enemy.dead and enemy.born>=0.5 then
                if enemy.windup>0 then
                    objective="首领蓄力 · 横向离开红线" objectiveColor=C.gold
                elseif enemy.charge>0 then
                    objective="首领冲锋 · 避开直线路径" objectiveColor=C.red
                elseif enemy.bossRecovery>0 then
                    objective="反击窗口 · 破甲增伤×1.35" objectiveColor=C.jade
                elseif enemy.bossEnraged then
                    objective="首领二阶段 · 留意暗影星环" objectiveColor=C.gold
                end
                break
            end
        end
    end
    if g.state=="playing" and g.wave==1 and g.save.bestWave<2 and g.runTime<4 then
        objective=T.TouchLayout() and "左下拖动躲避\n武器会自动攻击" or "WASD / 方向键移动\n武器会自动攻击"
    end
    self.objective:SetText(objective)
    self.objective:SetFontColor(objectiveColor)
    self.exitButton:SetVisible(Trials.CanExit(g))
    self.challengeButton:SetText(self.compact and "迎战护卫"
        or ((compact and "迎战护卫 +" or "C 迎战护卫 +")..Trials.ChallengeReward(g)))
    self.challengeButton:SetVisible(Trials.CanChallenge(g))
    if self.contextActions then
        local active=self.exitButton:IsVisible() or self.challengeButton:IsVisible()
        self.contextActions:SetVisible(active)
        self.combatInventory:SetVisible(not active)
    end
    self.muteButton:SetText(g.soundMuted and (compact and "开声" or "开声音") or "静音")
    local recipes={}
    local slashProgress=g.weaponEvolutionProgress and g.weaponEvolutionProgress[1] or 0
    local swordLabel=g.swordRecipeRoute=="breaker" and "重斩" or "回斩"..math.floor(slashProgress).."/3"
    local bowLabel=g.bowRecipeRoute=="sniper" and "狙猎" or "追魂"
    local staffLabel=g.staffRecipeRoute=="zone" and "阵地" or "蔓延"
    for kind,name in ipairs({swordLabel,bowLabel,staffLabel}) do
        if g.weaponEvolutions[kind] and g:RecipeStatus(kind).tier>0 then recipes[#recipes+1]=name end
    end
    self.weaponLabel:SetText(#recipes>0 and table.concat(recipes," / ") or (#g.loadout.." / 6"))
    self.weaponLabel:SetFontColor(#recipes>0 and C.jade or C.muted)
    for i,slot in ipairs(self.slots) do
        local w=g.loadout[i]
        slot.name:SetText(w and (({"剑","弓","杖"})[w.kind].." "..T.Tiers[w.tier]) or "—")
        slot.name:SetFontColor(w and T.Weapon[w.kind] or C.line)
        local border=w and T.Rarity[w.tier] or C.line
        if slot.box.props.borderColor~=border then slot.box:SetBorderColor(border) end
    end
    self.skillButtons.dash:SetText(p.dashCd>0 and string.format("翻滚 %.1f",p.dashCd) or (compact and "翻滚" or "空格 翻滚"))
    if self.skillButtons.whirl then
        self.skillButtons.whirl:SetText(p.whirlCd>0 and string.format("旋风 %.1f",p.whirlCd) or (compact and "旋风" or "J 旋风"))
        self.skillButtons.whirl:SetDisabled(p.whirlCd>0)
    end
    if self.skillButtons.blade then
        self.skillButtons.blade:SetText(p.bladeCd>0 and string.format("剑气 %.1f",p.bladeCd) or (compact and "剑气" or "K 剑气"))
        self.skillButtons.blade:SetDisabled(p.bladeCd>0)
    end
    self.skillButtons.burst:SetText(g.overdriveTime>0 and string.format("狂热 %.1f",g.overdriveTime)
        or g.burstRecovery>0 and string.format("引燃 %.1f",g.burstRecovery)
        or burstReady and (compact and "引燃！" or "E 引燃！") or ("引燃 "..g.frenzyCharge.."/"..frenzyMax))
    local burstBorder=burstReady and C.gold or C.line
    if self.skillButtons.burst.props.borderColor~=burstBorder then self.skillButtons.burst:SetBorderColor(burstBorder) end
    local noPotion=g:RiskBlocksPotion()
    self.skillButtons.potion:SetText(noPotion and "本波禁药" or ((compact and "药水 " or "F 药水 ×")..p.potions))
    self.skillButtons.dash:SetDisabled(p.dashCd>0)
    self.skillButtons.potion:SetDisabled(noPotion or p.potions<=0 or p.hp>=p.maxHp)
    self.skillButtons.burst:SetDisabled(not burstReady)
end

return HUD

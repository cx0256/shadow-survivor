-- Dark dungeon port. Lifecycle and UI initialization based on scaffold-2d.lua.
local UI=require "urhox-libs/UI"
---@type DungeonModuleAPI
local Dungeon=require "Dungeon"
---@class DungeonViewAPI
---@field ToArena fun(x: number, y: number,layout?: table): number, number
---@field Draw fun(vg: NVGContextWrapper, g: table,bounds?: table)
---@type DungeonViewAPI
local View=require "DungeonView"
---@class DungeonUIAPI
---@field New fun(game: table): table
---@type DungeonUIAPI
local HUD=require "DungeonUI"
local SFX=require "CombatAudio"
local ProgressSave=require "ProgressSave"
local RewardAds=require "RewardAds"
---@type AnalyticsAPI
local Analytics=require "Analytics"
---@type CloudSyncAPI
local CloudSync=require "CloudSync"
---@type AchievementsAPI
local Achievements=require "Achievements"
local audioRunTime=0
local SAVE_PATH="shadow-dungeon-v2.json"
local saveGeneration,saveRetry=0,0

-- App is also the controlled-entry seam for local runtime acceptance tests.
DungeonApp={game=Dungeon.New({}),testing=false,ui={},onReady=function() end,onFrame=function(_dt) end}
---@type NVGContextWrapper|nil
local vg=nil
---@type table
local hud={}
local stick={id=-1,mx=0,my=0,px=0,py=0}

local function ReleaseMovement()
    stick.id=-1 stick.mx=0 stick.my=0
end

local function SaveProgress(dt)
    local game=DungeonApp.game
    if not game.saveDirty or DungeonApp.testing then return end
    local retrying=saveRetry>0
    if dt then
        saveRetry=math.max(0,saveRetry-dt)
        if saveRetry>0 then return end
    end
    local generation,reason=ProgressSave.Write(SAVE_PATH,game.save,saveGeneration)
    if generation then
        saveGeneration,saveRetry=generation,0
        game.saveDirty=false
        CloudSync.SaveProgress(game.save)
        if retrying then print("[DungeonSave] recovered") end
    else
        saveRetry=1
        if not retrying then print("[DungeonSave] retry_pending "..reason) end
    end
end

function Start()
    ReleaseMovement()
    graphics.windowTitle="暗影幸存者 · TapTap 制造"
    input.mouseVisible=true
    input.mouseMode=MM_FREE
    local saved,generation=ProgressSave.Load(SAVE_PATH)
    saveGeneration,saveRetry=generation,0
    DungeonApp.game=Dungeon.New(saved)
    Analytics.Init(DungeonApp.game)
    Achievements.Init()
    RewardAds.SetHost(DungeonApp.game,sdk)
    if not DungeonApp.testing then
        CloudSync.LoadProgress(function(cloudSave)
            if cloudSave and DungeonApp.game then
                DungeonApp.game.save=CloudSync.MergeProgress(DungeonApp.game.save,cloudSave)
                DungeonApp.game.journalRevision=(DungeonApp.game.journalRevision or 0)+1
                DungeonApp.game.saveDirty=true
            end
        end)
    end
    SFX.Init()
    -- PixelForge Dark Obsidian UI theme + FusionPixel crisp bitmap-aligned fonts.
    local pixelButtonShadow={
        {x=3,y=3,blur=0,color={6,8,18,210}},
        {x=-1,y=-1,blur=0,color={255,255,255,40}},
    }
    local pixelTheme=UI.Theme.ExtendTheme(UI.Theme.defaultTheme,{
        fonts={
            {family="sans",weights={
                normal="Fonts/FusionPixel-12px-Prop-zh_hans.ttf",
                bold="Fonts/FusionPixel-12px-Prop-zh_hans-Bold.ttf",
            }},
            {family="mono",weights={
                normal="Fonts/FusionPixel-12px-Mono-zh_hans.ttf",
            }},
        },
        colors={
            primary={236,192,98,255},
            primaryHover={250,212,130,255},
            primaryPressed={186,142,58,255},
            secondary={62,214,178,255},
            background={11,13,22,255},
            surface={20,24,38,255},
            surfaceHover={30,36,56,255},
            text={242,239,230,255},
            textSecondary={158,168,188,255},
            border={62,72,104,255},
            borderFocus={236,192,98,255},
            disabled={22,26,42,255},
            disabledText={96,104,128,255},
            success={80,208,136,255},
            warning={255,214,76,255},
            error={235,77,85,255},
            overlay={6,8,16,215},
        },
        componentDefaults={borderRadius=0},
        components={
            Button={borderWidth=2,boxShadow=pixelButtonShadow},
        },
    })
    UI.Init({theme=pixelTheme,scale=UI.Scale.DEFAULT})
    vg=nvgCreate(1)
    if nvgCreateFont(vg,"dungeon","Fonts/FusionPixel-12px-Prop-zh_hans.ttf")==-1 then
        nvgCreateFont(vg,"dungeon","Fonts/MiSans-Regular.ttf")
    end
    hud=HUD.New(DungeonApp.game)
    DungeonApp.ui=hud
    SubscribeToEvent(vg,"NanoVGRender","HandleDungeonRender")
    SubscribeToEvent("Update","HandleDungeonUpdate")
    SubscribeToEvent("KeyDown","HandleDungeonKeyDown")
    SubscribeToEvent("InputFocus","HandleDungeonFocus")
    SubscribeToEvent("TouchBegin","HandleDungeonTouchBegin")
    SubscribeToEvent("TouchEnd","HandleDungeonTouchEnd")
    Analytics.Track(DungeonApp.game,"game_ready",{
        runs_total=DungeonApp.game.save.runs,
        touch=math.min(graphics:GetWidth(),graphics:GetHeight())/math.max(1,graphics:GetDPR())<600,
        portrait=graphics:GetWidth()<graphics:GetHeight(),
    })
    print("[Dungeon] Ready: sword / bow / staff; local single player")
    DungeonApp.onReady()
end

function Stop()
    RewardAds.EndRun(DungeonApp.game)
    SaveProgress()
    Achievements.Shutdown()
    UI.Shutdown()
    SFX.Stop()
    if vg then nvgDelete(vg) vg=nil end
end

---@param eventType string
---@param eventData InputFocusEventData
function HandleDungeonFocus(eventType,eventData)
    if eventData["Focus"]:GetBool() then return end
    ReleaseMovement()
    if not DungeonApp.testing and DungeonApp.game.state=="playing" then DungeonApp.game.state="paused" end
    SaveProgress()
end

---@param eventType string
---@param eventData TouchBeginEventData
function HandleDungeonTouchBegin(eventType,eventData)
    if stick.id~=-1 then return end
    local x,y=eventData["X"]:GetInt(),eventData["Y"]:GetInt()
    if not hud:CanStartMovement(x,y) then return end
    stick.id=eventData["TouchID"]:GetInt()
    stick.px,stick.py=x,y
end

---@param eventType string
---@param eventData TouchEndEventData
function HandleDungeonTouchEnd(eventType,eventData)
    if eventData["TouchID"]:GetInt()==stick.id then ReleaseMovement() end
end

local function TouchMovement()
    local g=DungeonApp.game
    local found=false
    if g.state=="playing" and stick.id~=-1 then
        for i=0,input.numTouches-1 do
            local t=input:GetTouch(i)
            if stick.id==t.touchID then
                local dpr=math.max(1,graphics:GetDPR())
                local dx,dy=(t.position.x-stick.px)/dpr,(t.position.y-stick.py)/dpr
                local length=math.sqrt(dx*dx+dy*dy)
                stick.mx=dx/math.max(45,length) stick.my=dy/math.max(45,length)
                found=true
                break
            end
        end
    end
    if not found then ReleaseMovement() end
    local dpr=math.max(1,graphics:GetDPR())
    g.touchActive=found g.stickScreenX=stick.px/dpr g.stickScreenY=stick.py/dpr
    g.stickMX=stick.mx g.stickMY=stick.my
end

---@param eventType string
---@param eventData UpdateEventData
function HandleDungeonUpdate(eventType,eventData)
    local dt=eventData["TimeStep"]:GetFloat()
    local game=DungeonApp.game
    TouchMovement()
    local mx,my=stick.mx,stick.my
    if game.state=="playing" then
        if input:GetKeyDown(KEY_A) or input:GetKeyDown(KEY_LEFT) then mx=mx-1 end
        if input:GetKeyDown(KEY_D) or input:GetKeyDown(KEY_RIGHT) then mx=mx+1 end
        if input:GetKeyDown(KEY_W) or input:GetKeyDown(KEY_UP) then my=my-1 end
        if input:GetKeyDown(KEY_S) or input:GetKeyDown(KEY_DOWN) then my=my+1 end
        if math.abs(mx)+math.abs(my)>0.1 then
            Analytics.Track(game,"first_move",{sec=math.floor(game.runTime*10)/10},"first_move")
        end
    end
    game:Update(dt,mx,my)
    if game.runTime<audioRunTime then SFX.Reset() end
    audioRunTime=game.runTime
    SFX.Update(game)
    hud:Update()
    SaveProgress(dt)
    DungeonApp.onFrame(dt)
end

---@param eventType string
---@param eventData KeyDownEventData
function HandleDungeonKeyDown(eventType,eventData)
    if eventData:GetBool("Repeat") then return end
    local key=eventData["Key"]:GetInt()
    local game=DungeonApp.game
    if key==KEY_M then game.soundMuted=not game.soundMuted return end
    if game.state=="shop" and game:ShopLocked() then return end
    if game.state=="title" then
        if key==KEY_Q then game.role=game.role%4+1 end
        if key==KEY_1 then game:SetWeapon(1) elseif key==KEY_2 then game:SetWeapon(2) elseif key==KEY_3 then game:SetWeapon(3) end
        if key==KEY_RETURN or key==KEY_SPACE then game:Start() end
        if key==KEY_ESCAPE then game.state="title" end
    elseif game.state=="journal" or game.state=="daily" then
        if key==KEY_ESCAPE or key==KEY_RETURN then game.dailyMode=false game.state="title" end
    elseif game.state=="dead" or game.state=="win" then
        if key==KEY_R or key==KEY_RETURN then
            Analytics.Track(game,"run_restart",{prev_result=game.state,prev_wave=game.wave,used_recommend=false})
            game:Start()
        end
    elseif game.state=="shop" then
        if key==KEY_RETURN then game:BeginWave()
        elseif key==KEY_R then
            if not game:RerollShop() then hud:Notify("材料不足，或所有商品已锁定") end
        else
            local perkIdx=key==KEY_Z and 1 or key==KEY_X and 2 or key==KEY_C and 3 or 0
            if perkIdx>0 and (game.perkPoints or 0)>0 then
                local _,msg=game:ChoosePerk(perkIdx)
                hud:Notify(msg)
            else
                local index=key==KEY_1 and 1 or key==KEY_2 and 2 or key==KEY_3 and 3 or key==KEY_4 and 4 or 0
                if index>0 then hud:BuyShop(index) end
            end
        end
    elseif game.state=="paused" then
        if key==KEY_ESCAPE or key==KEY_P then game.state="playing" end
    elseif game.state=="playing" then
        if key==KEY_SPACE then game:Cast("dash") elseif key==KEY_J then game:Cast("whirl")
        elseif key==KEY_K then game:Cast("blade") elseif key==KEY_F then game:Cast("potion")
        elseif key==KEY_E then game:Cast("burst")
        elseif key==KEY_X then game:RequestExit()
        elseif key==KEY_C then game:RequestChallenge()
        elseif key==KEY_ESCAPE or key==KEY_P then game.state="paused" end
    end
end

function HandleDungeonRender()
    if vg then View.Draw(vg,DungeonApp.game,hud:CombatViewport()) end
end

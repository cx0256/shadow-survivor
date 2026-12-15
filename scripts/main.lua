-- Shadow Sweeper (Minato / RogueSweeper Complete Remake on TapTap Maker UrhoX Lua 5.4).
local UI = require "urhox-libs/UI"
local Session = require "SweeperSession"
local View = require "SweeperView"
local HUD = require "SweeperUI"
local SFX = require "SweeperAudio"
local ProgressSave = require "ProgressSave"
local CloudSync = require "CloudSync"

local SAVE_PATH = "shadow-sweeper-v4.json"
local saveGeneration, saveRetry = 0, 0

-- Controlled-entry seam for automated headless QA acceptance tests.
DungeonApp = {
    game = nil,
    session = nil,
    testing = false,
    ui = {},
    onReady = function() end,
    onFrame = function(_dt) end,
}

local vg = nil
local hud = nil

-- Unified mouse & touch gesture state (tap vs drag-pan threshold = 14px)
local pointer = {
    down = false,
    button = 0,
    startX = 0,
    startY = 0,
    lastX = 0,
    lastY = 0,
    dragged = false,
    touchId = -1,
    lastTouchTime = -10,
}
local DRAG_THRESHOLD = 14

local function SaveProfile(dt)
    local s = DungeonApp.session
    if not s or not s.saveDirty or DungeonApp.testing then return end
    if dt then
        saveRetry = math.max(0, saveRetry - dt)
        if saveRetry > 0 then return end
    end
    local gen, reason = ProgressSave.Write(SAVE_PATH, s.profile, saveGeneration)
    if gen then
        saveGeneration, saveRetry = gen, 0
        s.saveDirty = false
        pcall(CloudSync.SaveProgress, s.profile)
    else
        saveRetry = 1.0
        if reason then print("[SweeperSave] retry_pending " .. tostring(reason)) end
    end
end

local function logicalPos(rawX, rawY)
    local dpr = math.max(1, graphics:GetDPR())
    return rawX / dpr, rawY / dpr
end

local function handlePrimaryTap(sx, sy, isRightClick)
    local s = DungeonApp.session
    if not s or not hud or hud:IsPointerOverUI(sx, sy) then return end

    if s.state == "map" then
        local roomId = View.PickMapRoom(s, sx, sy)
        if roomId then
            local ok, err = s:EnterRoom(roomId)
            if not ok and err then s:Toast(err, { 235, 77, 85, 255 }) end
        end
    elseif s.state == "board" then
        local cellIdx = View.PickBoardCell(s, sx, sy)
        if cellIdx then
            if isRightClick or s.flagMode then
                s:BoardFlag(cellIdx)
            else
                s:BoardReveal(cellIdx)
            end
        end
    end
end

function Start()
    graphics.windowTitle = "暗影扫雷者 · Shadow Sweeper"
    input.mouseVisible = true
    input.mouseMode = MM_FREE

    local saved, gen = ProgressSave.Load(SAVE_PATH)
    saveGeneration, saveRetry = gen or 0, 0

    local s = Session.New(saved)
    DungeonApp.session = s
    DungeonApp.game = s -- alias for test harnesses

    SFX.Init()

    local pixelButtonShadow = {
        { x = 3, y = 3, blur = 0, color = { 6, 8, 18, 210 } },
        { x = -1, y = -1, blur = 0, color = { 255, 255, 255, 40 } },
    }
    local pixelTheme = UI.Theme.ExtendTheme(UI.Theme.defaultTheme, {
        fonts = {
            { family = "sans", weights = {
                normal = "Fonts/FusionPixel-12px-Prop-zh_hans.ttf",
                bold = "Fonts/FusionPixel-12px-Prop-zh_hans-Bold.ttf",
            } },
            { family = "mono", weights = {
                normal = "Fonts/FusionPixel-12px-Mono-zh_hans.ttf",
            } },
        },
        colors = {
            primary = { 236, 192, 98, 255 },
            primaryHover = { 250, 212, 130, 255 },
            primaryPressed = { 186, 142, 58, 255 },
            secondary = { 62, 214, 178, 255 },
            background = { 11, 13, 22, 255 },
            surface = { 20, 24, 38, 255 },
            surfaceHover = { 30, 36, 56, 255 },
            text = { 242, 239, 230, 255 },
            textSecondary = { 158, 168, 188, 255 },
            border = { 62, 72, 104, 255 },
            borderFocus = { 236, 192, 98, 255 },
            disabled = { 22, 26, 42, 255 },
            disabledText = { 96, 104, 128, 255 },
            success = { 80, 208, 136, 255 },
            warning = { 255, 214, 76, 255 },
            error = { 235, 77, 85, 255 },
            overlay = { 6, 8, 16, 215 },
        },
        componentDefaults = { borderRadius = 0 },
        components = {
            Button = { borderWidth = 2, boxShadow = pixelButtonShadow },
        },
    })

    UI.Init({ theme = pixelTheme, scale = UI.Scale.DEFAULT })
    vg = nvgCreate(1)
    if nvgCreateFont(vg, "dungeon", "Fonts/FusionPixel-12px-Prop-zh_hans.ttf") == -1 then
        nvgCreateFont(vg, "dungeon", "Fonts/MiSans-Regular.ttf")
    end

    hud = HUD.New(s)
    DungeonApp.ui = hud

    SubscribeToEvent(vg, "NanoVGRender", "HandleSweeperRender")
    SubscribeToEvent("Update", "HandleSweeperUpdate")
    SubscribeToEvent("KeyDown", "HandleSweeperKeyDown")
    SubscribeToEvent("MouseButtonDown", "HandleSweeperMouseDown")
    SubscribeToEvent("MouseButtonUp", "HandleSweeperMouseUp")
    SubscribeToEvent("MouseMove", "HandleSweeperMouseMove")
    SubscribeToEvent("MouseWheel", "HandleSweeperMouseWheel")
    SubscribeToEvent("InputFocus", "HandleSweeperFocus")

    print("[ShadowSweeper] Ready: 6 classes, 7 artifacts, 39 relics, 35 consumables, zero-guess solver")
    DungeonApp.onReady()
end

function Stop()
    if DungeonApp.session then
        DungeonApp.session:SaveMidRun()
        SaveProfile()
    end
    UI.Shutdown()
    SFX.Stop()
    if vg then nvgDelete(vg) vg = nil end
end

function HandleSweeperFocus(_eventType, eventData)
    if eventData["Focus"]:GetBool() then return end
    pointer.down = false
    pointer.touchId = -1
    if DungeonApp.session and not DungeonApp.testing then
        DungeonApp.session:SaveMidRun()
        SaveProfile()
    end
end

function HandleSweeperMouseDown(_eventType, eventData)
    local s = DungeonApp.session
    if s and (s.time - pointer.lastTouchTime) < 0.45 then return end
    local btn = eventData["Button"]:GetInt()
    local pos = input.mousePosition
    local sx, sy = logicalPos(pos.x, pos.y)
    View.SetPointer(sx, sy)
    if hud and hud:IsPointerOverUI(sx, sy) then return end
    pointer.down = true
    pointer.button = btn
    pointer.startX, pointer.startY = sx, sy
    pointer.lastX, pointer.lastY = sx, sy
    pointer.dragged = false
end

function HandleSweeperMouseMove(_eventType, eventData)
    local s = DungeonApp.session
    if s and (s.time - pointer.lastTouchTime) < 0.45 then return end
    local sx, sy = logicalPos(eventData["X"]:GetInt(), eventData["Y"]:GetInt())
    View.SetPointer(sx, sy)
    if pointer.down then
        local dx, dy = sx - pointer.lastX, sy - pointer.lastY
        pointer.lastX, pointer.lastY = sx, sy
        if not pointer.dragged then
            local dist = math.sqrt((sx - pointer.startX) ^ 2 + (sy - pointer.startY) ^ 2)
            if dist >= DRAG_THRESHOLD then pointer.dragged = true end
        end
        if pointer.dragged or pointer.button == MOUSEB_MIDDLE then
            View.PanBy(dx, dy)
        end
    end
end

function HandleSweeperMouseUp(_eventType, eventData)
    local s = DungeonApp.session
    if s and (s.time - pointer.lastTouchTime) < 0.45 then return end
    local btn = eventData["Button"]:GetInt()
    local pos = input.mousePosition
    local sx, sy = logicalPos(pos.x, pos.y)
    local wasDown = pointer.down
    local wasDragged = pointer.dragged
    pointer.down = false
    pointer.dragged = false
    if not wasDown or wasDragged then return end
    if btn == MOUSEB_LEFT then
        handlePrimaryTap(sx, sy, false)
    elseif btn == MOUSEB_RIGHT then
        handlePrimaryTap(sx, sy, true)
    end
end

function HandleSweeperMouseWheel(_eventType, eventData)
    local wheel = eventData["Wheel"]:GetInt()
    if wheel ~= 0 then
        local s = DungeonApp.session
        if s and (s.state == "board" or s.state == "map") then
            View.ZoomBy(wheel > 0 and 0.16 or -0.16)
        end
    end
end

function HandleSweeperTouchBegin(_eventType, eventData)
    if DungeonApp.session then pointer.lastTouchTime = DungeonApp.session.time end
    if pointer.touchId ~= -1 then return end
    local sx, sy = logicalPos(eventData["X"]:GetInt(), eventData["Y"]:GetInt())
    View.SetPointer(sx, sy)
    if hud and hud:IsPointerOverUI(sx, sy) then return end
    pointer.touchId = eventData["TouchID"]:GetInt()
    pointer.startX, pointer.startY = sx, sy
    pointer.lastX, pointer.lastY = sx, sy
    pointer.dragged = false
end

function HandleSweeperTouchMove(_eventType, eventData)
    if DungeonApp.session then pointer.lastTouchTime = DungeonApp.session.time end
    if eventData["TouchID"]:GetInt() ~= pointer.touchId then return end
    local sx, sy = logicalPos(eventData["X"]:GetInt(), eventData["Y"]:GetInt())
    View.SetPointer(sx, sy)
    local dx, dy = sx - pointer.lastX, sy - pointer.lastY
    pointer.lastX, pointer.lastY = sx, sy
    if not pointer.dragged then
        local dist = math.sqrt((sx - pointer.startX) ^ 2 + (sy - pointer.startY) ^ 2)
        if dist >= DRAG_THRESHOLD then pointer.dragged = true end
    end
    if pointer.dragged then
        View.PanBy(dx, dy)
    end
end

function HandleSweeperTouchEnd(_eventType, eventData)
    if DungeonApp.session then pointer.lastTouchTime = DungeonApp.session.time end
    if eventData["TouchID"]:GetInt() ~= pointer.touchId then return end
    local sx, sy = logicalPos(eventData["X"]:GetInt(), eventData["Y"]:GetInt())
    local wasDragged = pointer.dragged
    pointer.touchId = -1
    pointer.dragged = false
    if not wasDragged then
        handlePrimaryTap(sx, sy, false)
    end
end

function HandleSweeperKeyDown(_eventType, eventData)
    if eventData:GetBool("Repeat") then return end
    local key = eventData["Key"]:GetInt()
    local s = DungeonApp.session
    if not s then return end

    if key == KEY_M then
        s.soundMuted = not s.soundMuted
        s:BumpUI()
        return
    end
    if key == KEY_F and s.state == "board" then
        s.flagMode = not s.flagMode
        s:PushSfx("ui_click")
        s:BumpUI()
        return
    end
    if (key == KEY_SPACE or key == KEY_E) and (s.state == "board" or s.state == "shop") then
        local ok, err = s:ActivateArtifact()
        if not ok and err then s:Toast(err) end
        return
    end
    if key == KEY_EQUALS or key == KEY_KP_PLUS then
        View.ZoomBy(0.2)
        return
    elseif key == KEY_MINUS or key == KEY_KP_MINUS then
        View.ZoomBy(-0.2)
        return
    elseif key == KEY_0 then
        View.ResetCamera()
        return
    end
    if key == KEY_ESCAPE then
        if hud and hud.relicDrawerOpen then
            hud.relicDrawerOpen = false
            s:BumpUI()
        elseif s.state == "paused" then
            s.state = s.prevState or "map"
            s:BumpUI()
        elseif s.state == "map" or s.state == "board" then
            s.prevState = s.state
            s.state = "paused"
            s:BumpUI()
        elseif s.state == "shop" or s.state == "bloodshop" or s.state == "altar" or s.state == "bonfire"
            or s.state == "blacksmith" or s.state == "vault" or s.state == "chest" or s.state == "angel" then
            s.state = "map"
            s:BumpUI()
        elseif s.state == "collection" or s.state == "achievements" or s.state == "tutorial" then
            s.state = s.prevState or "title"
            s:BumpUI()
        end
    end
end

function HandleSweeperUpdate(_eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()
    local s = DungeonApp.session
    if not s then return end

    -- Smooth keyboard WASD/Arrow panning when on board or map
    if s.state == "board" or s.state == "map" then
        local panSpd = 320 * dt
        if input:GetKeyDown(KEY_A) or input:GetKeyDown(KEY_LEFT) then View.PanBy(panSpd, 0) end
        if input:GetKeyDown(KEY_D) or input:GetKeyDown(KEY_RIGHT) then View.PanBy(-panSpd, 0) end
        if input:GetKeyDown(KEY_W) or input:GetKeyDown(KEY_UP) then View.PanBy(0, panSpd) end
        if input:GetKeyDown(KEY_S) or input:GetKeyDown(KEY_DOWN) then View.PanBy(0, -panSpd) end
    end

    s:Update(dt)
    View.UpdateCamera(dt, s)
    SFX.Update(s)
    if hud then hud:Update() end
    SaveProfile(dt)
    DungeonApp.onFrame(dt)
end

function HandleSweeperRender()
    if vg and DungeonApp.session then
        View.Draw(vg, DungeonApp.session)
    end
end

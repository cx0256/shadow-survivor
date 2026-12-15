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

-- Unified mouse & mobile touch gesture state:
-- 14px tap-vs-drag threshold, 0.30s long-press-to-flag, slide-out cancel, flick inertia & 2-finger pinch.
local pointer = {
    down = false,
    button = 0,
    startX = 0,
    startY = 0,
    lastX = 0,
    lastY = 0,
    velX = 0,
    velY = 0,
    dragged = false,
    holdTime = 0,
    longPressFired = false,
    pressedCell = nil,
    pressedRoom = nil,
    pinching = false,
    pinchDist = 0,
    pinchMidX = 0,
    pinchMidY = 0,
}
local DRAG_THRESHOLD = 14
local LONG_PRESS_SEC = 0.30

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
            local cell = s.board and s.board.cells[cellIdx]
            -- Mobile ergonomic smart-chord: tapping an already-revealed number ALWAYS chords, even in Flag mode!
            if cell and cell.state == "revealed" and cell.kind == "number" and cell.number > 0 then
                s:BoardChord(cellIdx)
            elseif isRightClick or s.flagMode then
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

local function clearPointer()
    pointer.down = false
    pointer.dragged = false
    pointer.holdTime = 0
    pointer.longPressFired = false
    pointer.pressedCell = nil
    pointer.pressedRoom = nil
    pointer.velX = 0
    pointer.velY = 0
    View.SetPressState(nil, nil, 0)
end

function HandleSweeperFocus(_eventType, eventData)
    if eventData["Focus"]:GetBool() then return end
    clearPointer()
    pointer.pinching = false
    if DungeonApp.session and not DungeonApp.testing then
        DungeonApp.session:SaveMidRun()
        SaveProfile()
    end
end

-- Unified Press / Move / Release / Hold / Pinch handlers (also callable from headless mobile QA)
function DungeonApp.Press(sx, sy, btn)
    local s = DungeonApp.session
    if not s or pointer.pinching then return false end
    View.SetPointer(sx, sy)
    if hud and hud:IsPointerOverUI(sx, sy) then return false end
    View.SetVelocity(0, 0)
    pointer.down = true
    pointer.button = btn or MOUSEB_LEFT
    pointer.startX, pointer.startY = sx, sy
    pointer.lastX, pointer.lastY = sx, sy
    pointer.velX, pointer.velY = 0, 0
    pointer.dragged = false
    pointer.holdTime = 0
    pointer.longPressFired = false
    local pCell = (s.state == "board") and View.PickBoardCell(s, sx, sy) or nil
    if pCell and s.board and s.board.cells[pCell] and s.board.cells[pCell].kind == "void" then
        pCell = nil
    end
    pointer.pressedCell = pCell
    pointer.pressedRoom = (s.state == "map") and View.PickMapRoom(s, sx, sy) or nil
    View.SetPressState(pointer.pressedCell, pointer.pressedRoom, 0)
    return true
end

function DungeonApp.Move(sx, sy, dt)
    local s = DungeonApp.session
    View.SetPointer(sx, sy)
    if not pointer.down or pointer.pinching then return end
    local dx, dy = sx - pointer.lastX, sy - pointer.lastY
    pointer.lastX, pointer.lastY = sx, sy
    local stepDt = math.max(0.008, dt or 0.016)
    pointer.velX = pointer.velX * 0.45 + (dx / stepDt) * 0.55
    pointer.velY = pointer.velY * 0.45 + (dy / stepDt) * 0.55

    if not pointer.dragged then
        local dist = math.sqrt((sx - pointer.startX) ^ 2 + (sy - pointer.startY) ^ 2)
        if dist >= DRAG_THRESHOLD then
            pointer.dragged = true
            pointer.pressedCell = nil
            pointer.pressedRoom = nil
            View.SetPressState(nil, nil, 0)
        elseif s then
            -- Slide-out preview cancel: if finger drifts off pressed tile/room, cancel highlight cleanly
            if s.state == "board" and pointer.pressedCell then
                if View.PickBoardCell(s, sx, sy) ~= pointer.pressedCell then
                    pointer.pressedCell = nil
                    View.SetPressState(nil, nil, 0)
                end
            elseif s.state == "map" and pointer.pressedRoom then
                if View.PickMapRoom(s, sx, sy) ~= pointer.pressedRoom then
                    pointer.pressedRoom = nil
                    View.SetPressState(nil, nil, 0)
                end
            end
        end
    end
    if pointer.dragged or pointer.button == MOUSEB_MIDDLE then
        View.PanBy(dx, dy)
    end
end

function DungeonApp.Release(sx, sy, btn)
    local s = DungeonApp.session
    local wasDown = pointer.down
    local wasDragged = pointer.dragged
    local wasLong = pointer.longPressFired
    local pCell = pointer.pressedCell
    local pRoom = pointer.pressedRoom
    local vx, vy = pointer.velX, pointer.velY
    clearPointer()

    if not wasDown or pointer.pinching then return false end
    if wasDragged then
        View.SetVelocity(vx, vy)
        return false
    end
    if wasLong or not s then return false end
    if hud and hud:IsPointerOverUI(sx, sy) then return false end

    -- Anti-mistap verification: release must land on the same tile/room that was pressed!
    if s.state == "board" then
        local upCell = View.PickBoardCell(s, sx, sy)
        if not upCell or (pCell and upCell ~= pCell) then return false end
    elseif s.state == "map" then
        local upRoom = View.PickMapRoom(s, sx, sy)
        if not upRoom or (pRoom and upRoom ~= pRoom) then return false end
    end

    btn = btn or MOUSEB_LEFT
    if btn == MOUSEB_LEFT then
        handlePrimaryTap(sx, sy, false)
        return true
    elseif btn == MOUSEB_RIGHT then
        handlePrimaryTap(sx, sy, true)
        return true
    end
    return false
end

function DungeonApp.TickHold(dt)
    local s = DungeonApp.session
    if not s or not pointer.down or pointer.dragged or pointer.longPressFired or pointer.pinching then return false end
    if pointer.button ~= MOUSEB_LEFT or s.state ~= "board" or not pointer.pressedCell then return false end
    local b = s.board
    local cell = b and b.cells[pointer.pressedCell]
    if not cell or cell.kind == "void" or (cell.state ~= "hidden" and cell.state ~= "flagged") then return false end

    pointer.holdTime = pointer.holdTime + dt
    View.SetPressState(pointer.pressedCell, nil, pointer.holdTime / LONG_PRESS_SEC)

    if pointer.holdTime >= LONG_PRESS_SEC then
        pointer.longPressFired = true
        local idx = pointer.pressedCell
        View.SetPressState(nil, nil, 0)
        -- Long press performs the inverse action: Flag in Reveal mode, Reveal in Flag mode!
        if s.flagMode then
            s:BoardReveal(idx)
        else
            s:BoardFlag(idx)
            s:PushSfx("flag", "medium")
        end
        return true
    end
    return false
end

function DungeonApp.Pinch(distRatio, midDx, midDy)
    if distRatio and distRatio > 0 then
        local zoomDelta = (distRatio - 1.0) * 1.15
        if math.abs(zoomDelta) > 0.002 then
            View.ZoomBy(zoomDelta)
        end
    end
    if midDx and midDy then
        View.PanBy(midDx, midDy)
    end
end

local function pollTwoFingerPinch(s)
    if not s or (s.state ~= "board" and s.state ~= "map") then
        pointer.pinching = false
        return
    end
    local count = input.numTouches or 0
    if count >= 2 then
        local t0 = input:GetTouch(0)
        local t1 = input:GetTouch(1)
        if t0 and t1 then
            local x0, y0 = logicalPos(t0.position.x, t0.position.y)
            local x1, y1 = logicalPos(t1.position.x, t1.position.y)
            local dist = math.max(10, math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2))
            local mx, my = (x0 + x1) * 0.5, (y0 + y1) * 0.5
            if not pointer.pinching then
                clearPointer()
                pointer.pinching = true
                pointer.pinchDist = dist
                pointer.pinchMidX, pointer.pinchMidY = mx, my
            else
                DungeonApp.Pinch(dist / math.max(10, pointer.pinchDist), mx - pointer.pinchMidX, my - pointer.pinchMidY)
                pointer.pinchDist = dist
                pointer.pinchMidX, pointer.pinchMidY = mx, my
            end
        end
    elseif pointer.pinching and count == 0 then
        pointer.pinching = false
    end
end

local function eventPos(eventData)
    -- On TapTap mobile InputAdaptor, prefer live touch position / event X,Y over potentially stale mousePosition
    if eventData then
        local vx, vy = eventData["X"], eventData["Y"]
        if vx and vy then
            local x, y = vx:GetInt(), vy:GetInt()
            if x ~= 0 or y ~= 0 then return logicalPos(x, y) end
        end
    end
    if (input.numTouches or 0) > 0 then
        local t0 = input:GetTouch(0)
        if t0 and t0.position then
            return logicalPos(t0.position.x, t0.position.y)
        end
    end
    local pos = input.mousePosition
    return logicalPos(pos.x, pos.y)
end

function HandleSweeperMouseDown(_eventType, eventData)
    local btn = eventData["Button"]:GetInt()
    local sx, sy = eventPos(eventData)
    DungeonApp.Press(sx, sy, btn)
end

function HandleSweeperMouseMove(_eventType, eventData)
    local sx, sy = eventPos(eventData)
    DungeonApp.Move(sx, sy, 0.016)
end

function HandleSweeperMouseUp(_eventType, eventData)
    local btn = eventData["Button"]:GetInt()
    local sx, sy = eventPos(eventData)
    DungeonApp.Release(sx, sy, btn)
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

    -- Two-finger mobile pinch-to-zoom & 0.30s long-press-to-flag
    pollTwoFingerPinch(s)
    DungeonApp.TickHold(dt)

    -- Smooth keyboard WASD/Arrow panning when on board or map
    if s.state == "board" or s.state == "map" then
        local panSpd = 320 * dt
        if input:GetKeyDown(KEY_A) or input:GetKeyDown(KEY_LEFT) then View.PanBy(panSpd, 0) end
        if input:GetKeyDown(KEY_D) or input:GetKeyDown(KEY_RIGHT) then View.PanBy(-panSpd, 0) end
        if input:GetKeyDown(KEY_W) or input:GetKeyDown(KEY_UP) then View.PanBy(0, panSpd) end
        if input:GetKeyDown(KEY_S) or input:GetKeyDown(KEY_DOWN) then View.PanBy(0, -panSpd) end
    end

    s:Update(dt)
    if hud then
        hud:Update()
        View.SetSafeBounds(hud:GetPlayBounds())
    end
    View.UpdateCamera(dt, s)
    SFX.Update(s)
    SaveProfile(dt)
    DungeonApp.onFrame(dt)
end

function HandleSweeperRender()
    if vg and DungeonApp.session then
        View.Draw(vg, DungeonApp.session)
    end
end

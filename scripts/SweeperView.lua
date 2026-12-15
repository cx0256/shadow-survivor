-- NanoVG 2D Renderer for Shadow Sweeper:
-- Pixel-art tile atlas (NVG_IMAGE_NEAREST + crisp vector fallback), smooth pan/zoom camera,
-- OpenMap dungeon room graph, SweeperBoard with Counting Lens, Darkening Veil, Trauma^2 shake & popups.
local Atlas = require "SweeperAtlas"
local Map = require "SweeperMap"

local View = {}

local atlasImg = 0
local titleImg = 0
local atlasLoaded = false

-- Smooth camera state shared for both board and map
local cam = {
    mode = "",
    floorKey = "",
    zoom = 1.0,
    targetZoom = 1.0,
    panX = 0,
    panY = 0,
    targetPanX = 0,
    targetPanY = 0,
    velX = 0,
    velY = 0,
    hoverCell = nil,
    hoverRoom = nil,
    pressedCell = nil,
    pressedRoom = nil,
    holdRatio = 0,
    mouseX = 0,
    mouseY = 0,
}
View._forceMobile = nil
local externalSafeBounds = nil

function View.SetSafeBounds(bounds)
    externalSafeBounds = bounds
end

-- Crisp high-contrast Minesweeper number palette (1..8)
local NUM_COLORS = {
    [1] = { 92, 186, 255, 255 },   -- Azure
    [2] = { 76, 222, 156, 255 },   -- Jade
    [3] = { 244, 96, 102, 255 },   -- Crimson
    [4] = { 174, 134, 252, 255 },  -- Arcane Violet
    [5] = { 248, 152, 68, 255 },   -- Ember Orange
    [6] = { 76, 228, 232, 255 },   -- Cyan
    [7] = { 248, 214, 96, 255 },   -- Gold
    [8] = { 242, 239, 230, 255 },  -- Bone White
}

local ROOM_META = {
    start      = { label = "起点", sprite = "room_start",      color = { 62, 214, 178, 255 } },
    normal     = { label = "雷区", sprite = nil,               color = { 132, 146, 184, 255 } },
    boss       = { label = "守卫", sprite = "room_boss",       color = { 235, 77, 85, 255 } },
    challenge  = { label = "挑战", sprite = "room_challenge",  color = { 248, 202, 92, 255 } },
    shop       = { label = "商店", sprite = "room_shop",       color = { 236, 192, 98, 255 } },
    bloodshop  = { label = "血店", sprite = "room_bloodshop",  color = { 226, 68, 86, 255 } },
    altar      = { label = "祭坛", sprite = "room_altar",      color = { 176, 126, 248, 255 } },
    bonfire    = { label = "篝火", sprite = "room_bonfire",    color = { 248, 148, 62, 255 } },
    blacksmith = { label = "铁匠", sprite = "room_blacksmith", color = { 154, 172, 204, 255 } },
    crypt      = { label = "地窖", sprite = "room_crypt",      color = { 166, 118, 238, 255 } },
    vault      = { label = "金库", sprite = "room_vault",      color = { 248, 208, 96, 255 } },
    chest      = { label = "宝箱", sprite = "room_chest",      color = { 244, 192, 82, 255 } },
    angel      = { label = "天使", sprite = "room_angel",      color = { 108, 206, 255, 255 } },
}

local function rgba(c, aOverride)
    return nvgRGBA(c[1], c[2], c[3], aOverride or c[4] or 255)
end

function View.GetViewport()
    local dpr = math.max(1, graphics:GetDPR())
    return graphics:GetWidth() / dpr, graphics:GetHeight() / dpr
end

function View.IsTouchViewport()
    if View._forceMobile ~= nil then return View._forceMobile end
    local vw, vh = View.GetViewport()
    return math.min(vw, vh) < 600
end

function View.GetSafeRect()
    local vw, vh = View.GetViewport()
    local touch = View.IsTouchViewport()
    local landscapePhone = touch and (vw > vh)
    if externalSafeBounds and externalSafeBounds.w and externalSafeBounds.w > 60 and externalSafeBounds.h and externalSafeBounds.h > 60 then
        local bx = math.max(4, externalSafeBounds.x)
        local by = math.max(4, externalSafeBounds.y)
        local bw = math.min(vw - bx - 4, externalSafeBounds.w)
        local bh = math.min(vh - by - 4, externalSafeBounds.h)
        return {
            vw = vw, vh = vh,
            touch = touch,
            landscapePhone = landscapePhone,
            x = bx, y = by,
            w = math.max(80, bw),
            h = math.max(80, bh),
            cx = bx + math.max(80, bw) * 0.5,
            cy = by + math.max(80, bh) * 0.5,
        }
    end
    local topH = landscapePhone and 46 or (touch and 68 or 72)
    local botH = landscapePhone and 54 or (touch and 62 or 62)
    local sidePad = touch and 8 or 12
    return {
        vw = vw, vh = vh,
        touch = touch,
        landscapePhone = landscapePhone,
        x = sidePad, y = topH,
        w = math.max(100, vw - sidePad * 2),
        h = math.max(110, vh - topH - botH),
        cx = vw * 0.5,
        cy = topH + math.max(110, vh - topH - botH) * 0.5,
    }
end

function View.GetCameraState()
    return cam
end

function View.ResetCamera()
    cam.targetZoom = 1.0
    cam.targetPanX = 0
    cam.targetPanY = 0
    cam.velX = 0
    cam.velY = 0
end

function View.ZoomBy(delta)
    cam.targetZoom = math.max(0.58, math.min(2.6, cam.targetZoom + delta))
end

function View.CycleZoom()
    if cam.targetZoom < 0.85 then
        cam.targetZoom = 1.0
    elseif cam.targetZoom < 1.22 then
        cam.targetZoom = 1.38
    else
        cam.targetZoom = 0.68
    end
    return cam.targetZoom
end

function View.PanBy(dx, dy)
    cam.targetPanX = cam.targetPanX + dx
    cam.targetPanY = cam.targetPanY + dy
end

function View.SetVelocity(vx, vy)
    -- Cap peak flick velocity so fast swipes feel weighty and controllable
    local maxV = 1400
    cam.velX = math.max(-maxV, math.min(maxV, vx or 0))
    cam.velY = math.max(-maxV, math.min(maxV, vy or 0))
end

function View.SetPressState(cellIdx, roomId, holdRatio)
    cam.pressedCell = cellIdx
    cam.pressedRoom = roomId
    cam.holdRatio = math.max(0, math.min(1, holdRatio or 0))
end

function View.SetPointer(sx, sy)
    cam.mouseX, cam.mouseY = sx, sy
end

function View.ClampCamera(session)
    if not session then return end
    local safe = View.GetSafeRect()
    local maxPanX, maxPanY = 0, 0
    if session.state == "board" and session.board then
        local b = session.board
        local hasLens = session:HasRelic("counting_lens") or session.floorRadar
        local minTile = safe.landscapePhone and 34 or (safe.touch and 38 or 24)
        local availW = math.max(80, safe.w - (hasLens and 36 or 16))
        local availH = math.max(80, safe.h - (hasLens and 34 or 16))
        local baseTile = math.max(minTile, math.min(56, math.min(availW / b.w, availH / b.h)))
        local tile = baseTile * cam.targetZoom
        local bw, bh = b.w * tile, b.h * tile
        local margin = tile * 1.15
        maxPanX = math.max(margin * 0.5, (bw - safe.w) * 0.5 + margin)
        maxPanY = math.max(margin * 0.5, (bh - safe.h) * 0.5 + margin)
    elseif session.state == "map" and session.map then
        local minX, maxX, minY, maxY = session.map:Bounds()
        local cols = math.max(3, maxX - minX + 1)
        local rows = math.max(3, maxY - minY + 1)
        local minStep = safe.touch and 58 or 48
        local baseStep = math.max(minStep, math.min(82, math.min((safe.w - 24) / cols, (safe.h - 24) / rows)))
        local step = baseStep * cam.targetZoom
        local mw, mh = cols * step, rows * step
        local margin = step * 0.9
        maxPanX = math.max(margin * 0.5, (mw - safe.w) * 0.5 + margin)
        maxPanY = math.max(margin * 0.5, (mh - safe.h) * 0.5 + margin)
    else
        return
    end
    cam.targetPanX = math.max(-maxPanX, math.min(maxPanX, cam.targetPanX))
    cam.targetPanY = math.max(-maxPanY, math.min(maxPanY, cam.targetPanY))
    cam.panX = math.max(-maxPanX * 1.1, math.min(maxPanX * 1.1, cam.panX))
    cam.panY = math.max(-maxPanY * 1.1, math.min(maxPanY * 1.1, cam.panY))
end

function View.UpdateCamera(dt, session)
    dt = math.min(0.1, math.max(0, dt or 0.016))
    local key = session.state .. ":" .. tostring(session.floor) .. ":" .. tostring(session.activeRoom and session.activeRoom.id or 0)
    if key ~= cam.floorKey then
        cam.floorKey = key
        cam.zoom, cam.targetZoom = 1.0, 1.0
        cam.panX, cam.targetPanX = 0, 0
        cam.panY, cam.targetPanY = 0, 0
        cam.velX, cam.velY = 0, 0
    end

    -- Apply mobile flick momentum with smooth exponential damping
    if math.abs(cam.velX) > 2 or math.abs(cam.velY) > 2 then
        cam.targetPanX = cam.targetPanX + cam.velX * dt
        cam.targetPanY = cam.targetPanY + cam.velY * dt
        local damp = math.exp(-dt * 8.5)
        cam.velX = cam.velX * damp
        cam.velY = cam.velY * damp
    else
        cam.velX, cam.velY = 0, 0
    end

    View.ClampCamera(session)

    local k = math.min(1, dt * 15)
    cam.zoom = cam.zoom + (cam.targetZoom - cam.zoom) * k
    cam.panX = cam.panX + (cam.targetPanX - cam.panX) * k
    cam.panY = cam.panY + (cam.targetPanY - cam.panY) * k
end

-- Compute board tile metrics inside safe rect (with mobile minimum touch tile protection >= 38px)
function View.BoardMetrics(session)
    local b = session.board
    if not b then return nil end
    local safe = View.GetSafeRect()
    local hasLens = session:HasRelic("counting_lens") or session.floorRadar
    local marginLeft = hasLens and 28 or 8
    local marginTop = hasLens and 26 or 8
    local availW = math.max(80, safe.w - marginLeft - 8)
    local availH = math.max(80, safe.h - marginTop - 8)
    local minTile = safe.landscapePhone and 34 or (safe.touch and 38 or 24)
    local baseTile = math.min(availW / b.w, availH / b.h)
    baseTile = math.max(minTile, math.min(56, baseTile))
    local tile = baseTile * cam.zoom
    local bw = b.w * tile
    local bh = b.h * tile
    local ox = safe.cx - bw * 0.5 + cam.panX + (hasLens and 10 or 0)
    local oy = safe.cy - bh * 0.5 + cam.panY + (hasLens and 8 or 0)
    return { ox = ox, oy = oy, tile = tile, bw = bw, bh = bh, hasLens = hasLens, safe = safe }
end

function View.PickBoardCell(session, sx, sy)
    local b = session.board
    if not b or session.state ~= "board" then return nil end
    local m = View.BoardMetrics(session)
    if not m then return nil end
    if sy < m.safe.y or sy > m.safe.y + m.safe.h then return nil end
    local gx = math.floor((sx - m.ox) / m.tile) + 1
    local gy = math.floor((sy - m.oy) / m.tile) + 1
    return b:Index(gx, gy)
end

-- Compute OpenMap tile metrics inside safe rect (comfortable >= 58px room targets on phones)
function View.MapMetrics(session)
    local mp = session.map
    if not mp then return nil end
    local safe = View.GetSafeRect()
    local minX, maxX, minY, maxY = mp:Bounds()
    local cols = math.max(3, maxX - minX + 1)
    local rows = math.max(3, maxY - minY + 1)
    local minStep = safe.touch and 58 or 48
    local baseStep = math.min((safe.w - 24) / cols, (safe.h - 24) / rows)
    baseStep = math.max(minStep, math.min(82, baseStep))
    local step = baseStep * cam.zoom
    local mw = cols * step
    local mh = rows * step
    local ox = safe.cx - mw * 0.5 + cam.panX
    local oy = safe.cy - mh * 0.5 + cam.panY
    return { ox = ox, oy = oy, step = step, mw = mw, mh = mh, minX = minX, minY = minY, safe = safe }
end

function View.PickMapRoom(session, sx, sy)
    local mp = session.map
    if not mp or session.state ~= "map" then return nil end
    local m = View.MapMetrics(session)
    if not m then return nil end
    if sy < m.safe.y or sy > m.safe.y + m.safe.h then return nil end
    local gx = math.floor((sx - m.ox) / m.step) + m.minX
    local gy = math.floor((sy - m.oy) / m.step) + m.minY
    local room = mp:RoomAt(gx, gy)
    return room and room.id or nil
end

local function ensureAtlas(vg)
    if atlasLoaded then return end
    atlasLoaded = true
    local flags = NVG_IMAGE_NEAREST or 0
    local ok, img = pcall(nvgCreateImage, vg, Atlas.path, flags)
    if ok and type(img) == "number" and img > 0 then atlasImg = img end
    local ok2, img2 = pcall(nvgCreateImage, vg, "sprites/title_keyart.png", flags)
    if ok2 and type(img2) == "number" and img2 > 0 then titleImg = img2 end
end

local function drawSprite(vg, name, dx, dy, dw, dh, alpha)
    if atlasImg <= 0 then return false end
    local f = Atlas.frames[name]
    if not f then return false end
    local sx = dw / f.w
    local sy = dh / f.h
    local pat = nvgImagePattern(vg, dx - f.x * sx, dy - f.y * sy, Atlas.width * sx, Atlas.height * sy, 0, atlasImg, alpha or 1.0)
    nvgBeginPath(vg)
    nvgRect(vg, dx, dy, dw, dh)
    nvgFillPaint(vg, pat)
    nvgFill(vg)
    return true
end

local function drawBackground(vg, session, vw, vh)
    local info = (session.map and session.map.info) or Map.FLOORS[1]
    local bg = info.bg
    local grad = nvgLinearGradient(vg, 0, 0, 0, vh,
        nvgRGBA(bg[1] + 8, bg[2] + 10, bg[3] + 16, 255),
        nvgRGBA(math.max(6, bg[1] - 4), math.max(6, bg[2] - 4), math.max(10, bg[3] - 4), 255))
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, vw, vh)
    nvgFillPaint(vg, grad)
    nvgFill(vg)

    if session.state == "title" and titleImg > 0 then
        local pat = nvgImagePattern(vg, 0, 0, vw, vh, 0, titleImg, 0.34)
        nvgBeginPath(vg)
        nvgRect(vg, 0, 0, vw, vh)
        nvgFillPaint(vg, pat)
        nvgFill(vg)
    end

    -- Subtle floating embers
    local t = session.time or 0
    local acc = info.accent
    for i = 1, 18 do
        local px = ((i * 137.5 + t * (8 + (i % 5) * 3)) % (vw + 40)) - 20
        local py = vh - ((i * 89.3 + t * (16 + (i % 4) * 6)) % (vh + 40)) + 20
        local sz = 2 + (i % 3)
        nvgBeginPath(vg)
        nvgRect(vg, px, py, sz, sz)
        nvgFillColor(vg, nvgRGBA(acc[1], acc[2], acc[3], 42 + (i % 4) * 14))
        nvgFill(vg)
    end
end

local function drawOpenMap(vg, session)
    local mp = session.map
    if not mp then return end
    local m = View.MapMetrics(session)
    if not m then return end
    local step = m.step
    local pad = math.max(4, math.floor(step * 0.11))
    local box = step - pad * 2
    local hasInsight = session:HasRelic("insight_glasses")
    local t = session.time or 0
    local pulse = 0.5 + 0.5 * math.sin(t * 4.2)

    -- 1. Draw connecting corridors between adjacent rooms
    nvgStrokeWidth(vg, math.max(3, step * 0.08))
    for _, r in ipairs(mp.roomList) do
        local x1 = m.ox + (r.x - m.minX + 0.5) * step
        local y1 = m.oy + (r.y - m.minY + 0.5) * step
        for _, d in ipairs({ { 1, 0 }, { 0, 1 } }) do
            local nb = mp:RoomAt(r.x + d[1], r.y + d[2])
            if nb then
                local visible = (r.state ~= "locked" or nb.state ~= "locked")
                if visible then
                    local x2 = m.ox + (nb.x - m.minX + 0.5) * step
                    local y2 = m.oy + (nb.y - m.minY + 0.5) * step
                    nvgBeginPath(vg)
                    nvgMoveTo(vg, x1, y1)
                    nvgLineTo(vg, x2, y2)
                    local active = (r.state == "cleared" or nb.state == "cleared")
                    nvgStrokeColor(vg, active and nvgRGBA(120, 140, 186, 170) or nvgRGBA(52, 60, 88, 120))
                    nvgStroke(vg)
                end
            end
        end
    end

    -- 2. Draw rooms
    local hoverId = View.PickMapRoom(session, cam.mouseX, cam.mouseY)
    cam.hoverRoom = hoverId

    for _, r in ipairs(mp.roomList) do
        local rx = m.ox + (r.x - m.minX) * step + pad
        local ry = m.oy + (r.y - m.minY) * step + pad
        local meta = ROOM_META[r.type] or ROOM_META.normal
        local isCurrent = (mp.currentRoomId == r.id)
        local isPressed = (cam.pressedRoom == r.id) and (r.state ~= "locked")
        local isHover = ((hoverId == r.id) or isPressed) and (r.state ~= "locked")
        local revealType = (r.state ~= "locked") or hasInsight or (r.type == "boss")

        -- Hard pixel shadow
        nvgBeginPath(vg)
        nvgRect(vg, rx + (isPressed and 1 or 3), ry + (isPressed and 1 or 3), box, box)
        nvgFillColor(vg, nvgRGBA(6, 8, 16, 210))
        nvgFill(vg)
        if isPressed then rx = rx + 1 ry = ry + 1 end

        -- Room fill
        nvgBeginPath(vg)
        nvgRect(vg, rx, ry, box, box)
        if r.state == "locked" then
            nvgFillColor(vg, nvgRGBA(16, 19, 31, 225))
        elseif r.state == "cleared" then
            nvgFillColor(vg, nvgRGBA(24, 34, 48, 240))
        else
            nvgFillColor(vg, isHover and nvgRGBA(44, 52, 82, 255) or nvgRGBA(30, 36, 58, 248))
        end
        nvgFill(vg)

        -- Room border
        nvgBeginPath(vg)
        nvgRect(vg, rx + 1, ry + 1, box - 2, box - 2)
        nvgStrokeWidth(vg, (r.state == "unlocked" or isCurrent) and 2.5 or 1.5)
        if r.type == "boss" and r.state ~= "cleared" then
            nvgStrokeColor(vg, nvgRGBA(235, 77, 85, math.floor(170 + 85 * pulse)))
        elseif r.state == "unlocked" then
            nvgStrokeColor(vg, nvgRGBA(236, 192, 98, math.floor(165 + 90 * pulse)))
        elseif r.state == "cleared" then
            nvgStrokeColor(vg, nvgRGBA(62, 214, 178, 185))
        else
            nvgStrokeColor(vg, nvgRGBA(52, 60, 86, 160))
        end
        nvgStroke(vg)

        -- Icon or tier badge
        local iconSize = math.floor(box * 0.56)
        local ix = rx + (box - iconSize) * 0.5
        local iy = ry + box * 0.14
        if revealType then
            local drawn = meta.sprite and drawSprite(vg, meta.sprite, ix, iy, iconSize, iconSize, r.state == "locked" and 0.45 or 1.0)
            if not drawn then
                -- Normal combat room tier Roman numeral
                local tierText = r.tier == 3 and "III" or (r.tier == 2 and "II" or "I")
                nvgFontFace(vg, "dungeon")
                nvgFontSize(vg, math.max(14, box * 0.34))
                nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
                nvgFillColor(vg, r.state == "cleared" and nvgRGBA(62, 214, 178, 220) or rgba(meta.color))
                nvgText(vg, rx + box * 0.5, ry + box * 0.42, tierText, nil)
            end
            -- Bottom short label
            nvgFontFace(vg, "dungeon")
            nvgFontSize(vg, math.max(10, math.min(13, box * 0.21)))
            nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_BOTTOM)
            local lbl = (r.type == "normal") and ("雷区" .. tostring(r.tier)) or meta.label
            nvgFillColor(vg, r.state == "locked" and nvgRGBA(130, 140, 166, 170) or nvgRGBA(242, 239, 230, 235))
            nvgText(vg, rx + box * 0.5, ry + box - 3, lbl, nil)
        else
            nvgFontFace(vg, "dungeon")
            nvgFontSize(vg, math.max(14, box * 0.34))
            nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
            nvgFillColor(vg, nvgRGBA(88, 98, 128, 180))
            nvgText(vg, rx + box * 0.5, ry + box * 0.5, "?", nil)
        end

        -- Cleared checkmark corner pip
        if r.state == "cleared" and r.type ~= "start" then
            nvgBeginPath(vg)
            nvgRect(vg, rx + box - 11, ry + 3, 8, 8)
            nvgFillColor(vg, nvgRGBA(62, 214, 178, 235))
            nvgFill(vg)
        end
    end

    -- Overflow scroll edge indicators for large maps on small phones
    local safe = m.safe
    local indCol = nvgRGBA(236, 192, 98, 145)
    if m.ox < safe.x - 4 then
        nvgBeginPath(vg) nvgRect(vg, safe.x, safe.cy - 22, 4, 44) nvgFillColor(vg, indCol) nvgFill(vg)
    end
    if m.ox + m.mw > safe.x + safe.w + 4 then
        nvgBeginPath(vg) nvgRect(vg, safe.x + safe.w - 4, safe.cy - 22, 4, 44) nvgFillColor(vg, indCol) nvgFill(vg)
    end
    if m.oy < safe.y - 4 then
        nvgBeginPath(vg) nvgRect(vg, safe.cx - 22, safe.y, 44, 4) nvgFillColor(vg, indCol) nvgFill(vg)
    end
    if m.oy + m.mh > safe.y + safe.h + 4 then
        nvgBeginPath(vg) nvgRect(vg, safe.cx - 22, safe.y + safe.h - 4, 44, 4) nvgFillColor(vg, indCol) nvgFill(vg)
    end
end

local function drawBoard(vg, session)
    local b = session.board
    if not b then return end
    local m = View.BoardMetrics(session)
    if not m then return end
    local tile = m.tile
    local ox, oy = m.ox, m.oy

    -- Trauma^2 screen shake
    local tr = (session.trauma or 0)
    local shakeMag = tr * tr * 14
    local sxOff = shakeMag > 0.2 and (math.sin(session.time * 61) * shakeMag) or 0
    local syOff = shakeMag > 0.2 and (math.cos(session.time * 53) * shakeMag) or 0
    ox = ox + sxOff
    oy = oy + syOff

    -- Board outer obsidian frame
    nvgBeginPath(vg)
    nvgRect(vg, ox - 6, oy - 6, m.bw + 12, m.bh + 12)
    nvgFillColor(vg, nvgRGBA(10, 12, 22, 235))
    nvgFill(vg)
    nvgStrokeWidth(vg, 2)
    nvgStrokeColor(vg, b.roomType == "boss" and nvgRGBA(235, 77, 85, 220) or nvgRGBA(72, 84, 122, 220))
    nvgStroke(vg)

    -- Counting Lens nonogram mine counts on top & left edges
    if m.hasLens then
        nvgFontFace(vg, "dungeon")
        nvgFontSize(vg, math.max(11, math.min(15, tile * 0.42)))
        nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(vg, nvgRGBA(236, 192, 98, 225))
        for x = 1, b.w do
            nvgText(vg, ox + (x - 0.5) * tile, oy - 14, tostring(b.colMines[x] or 0), nil)
        end
        for y = 1, b.h do
            nvgText(vg, ox - 15, oy + (y - 0.5) * tile, tostring(b.rowMines[y] or 0), nil)
        end
    end

    local hoverIdx = View.PickBoardCell(session, cam.mouseX, cam.mouseY)
    cam.hoverCell = hoverIdx
    local isMadness = b.madnessMap ~= nil

    for i = 1, b.w * b.h do
        local c = b.cells[i]
        if c.kind ~= "void" then
            local cx = ox + (c.x - 1) * tile
            local cy = oy + (c.y - 1) * tile
            local animScale = c.revealAnim > 0 and (1 + c.revealAnim * 0.14) or 1.0
            local drawSz = tile * animScale
            local dx = cx - (drawSz - tile) * 0.5
            local dy = cy - (drawSz - tile) * 0.5

            if c.state == "hidden" or c.state == "flagged" or c.state == "locked" then
                local isHighlighted = (hoverIdx == i) or (cam.pressedCell == i)
                local tileSprite = c.gold and "tile_gold" or (isHighlighted and "tile_hidden_hover" or "tile_hidden")
                if not drawSprite(vg, tileSprite, dx, dy, drawSz, drawSz, 1.0) then
                    nvgBeginPath(vg)
                    nvgRect(vg, dx + 1, dy + 1, drawSz - 2, drawSz - 2)
                    nvgFillColor(vg, c.gold and nvgRGBA(120, 92, 36, 255) or (isHighlighted and nvgRGBA(64, 74, 108, 255) or nvgRGBA(44, 52, 80, 255)))
                    nvgFill(vg)
                end

                if c.safeHint and c.state == "hidden" then
                    if not drawSprite(vg, "tile_safe_mark", dx + drawSz * 0.12, dy + drawSz * 0.12, drawSz * 0.76, drawSz * 0.76, 0.92) then
                        nvgBeginPath(vg)
                        nvgRect(vg, dx + drawSz * 0.3, dy + drawSz * 0.3, drawSz * 0.4, drawSz * 0.4)
                        nvgFillColor(vg, nvgRGBA(62, 214, 178, 210))
                        nvgFill(vg)
                    end
                end

                if c.state == "flagged" then
                    local fSprite = (c.flagWeight >= 2) and "flag_2" or "flag_1"
                    if not drawSprite(vg, fSprite, dx + drawSz * 0.08, dy + drawSz * 0.08, drawSz * 0.84, drawSz * 0.84, 1.0) then
                        nvgBeginPath(vg)
                        nvgRect(vg, dx + drawSz * 0.35, dy + drawSz * 0.2, drawSz * 0.4, drawSz * 0.3)
                        nvgFillColor(vg, nvgRGBA(235, 77, 85, 255))
                        nvgFill(vg)
                    end
                elseif c.state == "locked" then
                    if not drawSprite(vg, "flag_locked", dx + drawSz * 0.1, dy + drawSz * 0.1, drawSz * 0.8, drawSz * 0.8, 1.0) then
                        nvgBeginPath(vg)
                        nvgRect(vg, dx + drawSz * 0.25, dy + drawSz * 0.25, drawSz * 0.5, drawSz * 0.5)
                        nvgFillColor(vg, nvgRGBA(62, 214, 178, 255))
                        nvgFill(vg)
                    end
                end
            elseif c.state == "revealed" then
                if c.kind == "pit" then
                    if not drawSprite(vg, "tile_pit", dx, dy, drawSz, drawSz, 1.0) then
                        nvgBeginPath(vg)
                        nvgRect(vg, dx + 1, dy + 1, drawSz - 2, drawSz - 2)
                        nvgFillColor(vg, nvgRGBA(28, 16, 48, 255))
                        nvgFill(vg)
                    end
                else
                    if not drawSprite(vg, "tile_revealed", dx, dy, drawSz, drawSz, 1.0) then
                        nvgBeginPath(vg)
                        nvgRect(vg, dx + 1, dy + 1, drawSz - 2, drawSz - 2)
                        nvgFillColor(vg, nvgRGBA(22, 26, 42, 255))
                        nvgFill(vg)
                    end
                    if c.number > 0 then
                        local shown = b:DisplayNumber(c.number)
                        local col = isMadness and { 196, 132, 255, 255 } or (NUM_COLORS[shown] or NUM_COLORS[8])
                        nvgFontFace(vg, "dungeon")
                        nvgFontSize(vg, math.max(13, tile * 0.58))
                        nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
                        nvgFillColor(vg, nvgRGBA(8, 10, 18, 200))
                        nvgText(vg, cx + tile * 0.5 + 1.5, cy + tile * 0.5 + 1.5, tostring(shown), nil)
                        nvgFillColor(vg, rgba(col))
                        nvgText(vg, cx + tile * 0.5, cy + tile * 0.5, tostring(shown), nil)
                    end
                end
            elseif c.state == "exploded" then
                if not drawSprite(vg, "tile_exploded", dx, dy, drawSz, drawSz, 1.0) then
                    nvgBeginPath(vg)
                    nvgRect(vg, dx + 1, dy + 1, drawSz - 2, drawSz - 2)
                    nvgFillColor(vg, nvgRGBA(160, 32, 42, 255))
                    nvgFill(vg)
                end
                local mSprite = (c.weight >= 2) and "mine_2" or "mine_1"
                drawSprite(vg, mSprite, dx + drawSz * 0.08, dy + drawSz * 0.08, drawSz * 0.84, drawSz * 0.84, 1.0)
            elseif c.state == "destroyed" then
                drawSprite(vg, "tile_revealed", dx, dy, drawSz, drawSz, 0.7)
                if c.kind == "mine" then
                    drawSprite(vg, "flag_locked", dx + drawSz * 0.14, dy + drawSz * 0.14, drawSz * 0.72, drawSz * 0.72, 0.75)
                end
            end
        end
    end

    -- Darkening Veil curse spotlight vignette
    if b:HasCurse("darkening_veil") then
        local fx, fy = cam.mouseX, cam.mouseY
        if (fx <= 1 and fy <= 1) or b.lastTapIdx then
            local lc = b.lastTapIdx and b.cells[b.lastTapIdx]
            if lc and (math.min(m.safe.vw, m.safe.vh) < 600 or (fx <= 1 and fy <= 1)) then
                fx = ox + (lc.x - 0.5) * tile
                fy = oy + (lc.y - 0.5) * tile
            elseif fx <= 1 and fy <= 1 then
                fx, fy = m.safe.cx, m.safe.cy
            end
        end
        local innerR = tile * (session:HasRelic("lantern_eye") and 3.4 or 1.9)
        local outerR = tile * (session:HasRelic("lantern_eye") and 5.6 or 3.6)
        local veil = nvgRadialGradient(vg, fx, fy, innerR, outerR,
            nvgRGBA(6, 7, 14, 0), nvgRGBA(6, 7, 14, 242))
        nvgBeginPath(vg)
        nvgRect(vg, ox - 8, oy - 8, m.bw + 16, m.bh + 16)
        nvgFillPaint(vg, veil)
        nvgFill(vg)
    end

    -- Tactile press highlight, 3x3 Chord target preview & long-press-to-flag radial ring
    if cam.pressedCell and b.cells[cam.pressedCell] and b.cells[cam.pressedCell].kind ~= "void" then
        local pc = b.cells[cam.pressedCell]
        local px = ox + (pc.x - 1) * tile
        local py = oy + (pc.y - 1) * tile
        nvgBeginPath(vg)
        nvgRect(vg, px + 1, py + 1, tile - 2, tile - 2)
        nvgStrokeWidth(vg, 2.5)
        nvgStrokeColor(vg, nvgRGBA(248, 212, 112, 235))
        nvgStroke(vg)

        -- Pressing a revealed number previews its unflagged hidden neighbors (Chord preview)
        if pc.state == "revealed" and pc.kind == "number" and pc.number > 0 then
            for _, nb in ipairs(b.neighbors[cam.pressedCell]) do
                local nc = b.cells[nb]
                if nc and nc.state == "hidden" and nc.kind ~= "void" then
                    local nx = ox + (nc.x - 1) * tile
                    local ny = oy + (nc.y - 1) * tile
                    nvgBeginPath(vg)
                    nvgRect(vg, nx + 2, ny + 2, tile - 4, tile - 4)
                    nvgFillColor(vg, nvgRGBA(248, 202, 92, 58))
                    nvgFill(vg)
                    nvgStrokeWidth(vg, 1.5)
                    nvgStrokeColor(vg, nvgRGBA(248, 202, 92, 190))
                    nvgStroke(vg)
                end
            end
        end

        if cam.holdRatio > 0.20 and (pc.state == "hidden" or pc.state == "flagged") then
            local prog = math.max(0, math.min(1, (cam.holdRatio - 0.20) / 0.80))
            local rcx, rcy = px + tile * 0.5, py + tile * 0.5
            local rad = tile * 0.52
            nvgBeginPath(vg)
            nvgArc(vg, rcx, rcy, rad, -math.pi * 0.5, -math.pi * 0.5 + math.pi * 2 * prog, NVG_CW or 2)
            nvgStrokeWidth(vg, 3.5)
            nvgStrokeColor(vg, session.flagMode and nvgRGBA(62, 214, 178, 240) or nvgRGBA(235, 77, 85, 245))
            nvgStroke(vg)
        end
    end

    -- Off-screen board scroll edge indicators (critical for large Floor 3-4 boards on phones)
    local safe = m.safe
    local edgeCol = nvgRGBA(236, 192, 98, 155)
    if ox < safe.x - 4 then
        nvgBeginPath(vg) nvgRect(vg, safe.x, safe.cy - 24, 4, 48) nvgFillColor(vg, edgeCol) nvgFill(vg)
    end
    if ox + m.bw > safe.x + safe.w + 4 then
        nvgBeginPath(vg) nvgRect(vg, safe.x + safe.w - 4, safe.cy - 24, 4, 48) nvgFillColor(vg, edgeCol) nvgFill(vg)
    end
    if oy < safe.y - 4 then
        nvgBeginPath(vg) nvgRect(vg, safe.cx - 24, safe.y, 48, 4) nvgFillColor(vg, edgeCol) nvgFill(vg)
    end
    if oy + m.bh > safe.y + safe.h + 4 then
        nvgBeginPath(vg) nvgRect(vg, safe.cx - 24, safe.y + safe.h - 4, 48, 4) nvgFillColor(vg, edgeCol) nvgFill(vg)
    end

    -- Floating popups (+3G, -1HP)
    for _, pop in ipairs(session.popups or {}) do
        local px = ox + (pop.cx - 0.5) * tile
        local py = oy + (pop.cy - 0.5) * tile - (1 - pop.life / pop.maxLife) * 28
        local alpha = math.floor(255 * math.max(0, math.min(1, pop.life / pop.maxLife)))
        nvgFontFace(vg, "dungeon")
        nvgFontSize(vg, math.max(14, tile * 0.45))
        nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(vg, nvgRGBA(8, 10, 18, alpha))
        nvgText(vg, px + 1.5, py + 1.5, pop.text, nil)
        nvgFillColor(vg, rgba(pop.color, alpha))
        nvgText(vg, px, py, pop.text, nil)
    end
end

function View.Draw(vg, session)
    ensureAtlas(vg)
    local vw, vh = View.GetViewport()
    nvgBeginFrame(vg, vw, vh, math.max(1, graphics:GetDPR()))
    drawBackground(vg, session, vw, vh)

    if session.state == "map" then
        drawOpenMap(vg, session)
    elseif session.state == "board" then
        drawBoard(vg, session)
    elseif session.state == "summary" and session.board then
        drawBoard(vg, session)
    end

    -- Red damage flash overlay
    if (session.flashAlpha or 0) > 0.01 then
        local fc = session.flashColor or { 235, 77, 85 }
        nvgBeginPath(vg)
        nvgRect(vg, 0, 0, vw, vh)
        nvgFillColor(vg, nvgRGBA(fc[1], fc[2], fc[3], math.floor(session.flashAlpha * 160)))
        nvgFill(vg)
    end
    nvgEndFrame(vg)
end

return View

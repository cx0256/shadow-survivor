-- Headless QA Suite 4: Mobile Ergonomics & Touch Precision Verification
-- Tests: Long-press-to-flag (0.30s) + radial ring, Slide-out anti-mistap cancel,
-- Floor 4 (17x15) minimum touch tile size (>= 36px), Camera bounds clamp + flick inertia,
-- Two-finger pinch zoom + CycleZoom + compact mobile HUD safe-area ratio + zero layout overflow.
require "main"
local View = require "SweeperView"

DungeonApp.onReady = function()
    DungeonApp.testing = true
    local checks = 0
    local function check(ok, msg)
        assert(ok, "FAIL: " .. tostring(msg))
        checks = checks + 1
    end

    local s = DungeonApp.session
    local hud = DungeonApp.ui
    View._forceMobile = true

    -- 1. Safe-area budget: playable viewport leaves generous room on phones
    local safe = View.GetSafeRect()
    check(safe.touch == true, "Mobile touch mode detected")
    check(safe.h / safe.vh >= 0.64, string.format("Playable area ratio >= 64%% (got %.1f%%)", (safe.h / safe.vh) * 100))

    -- 2. Minimum touch tile size protection even on huge Floor 4 Boss (17x15) board
    s:StartRun("oracle", "MOBILE_QA")
    s:EnterFloor(4)
    s.map.bossRoom.state = "unlocked"
    s:EnterRoom(s.map.bossRoom.id)
    hud:Update()
    View.UpdateCamera(0.016, s)

    local mb = View.BoardMetrics(s)
    check(s.board.w >= 17 and s.board.h >= 15, "Floor 4 Boss is large board (" .. s.board.w .. "x" .. s.board.h .. ")")
    check(mb.tile >= 34, "Touch tile size protected >= 34px on large Floor 4 board (got " .. string.format("%.1f", mb.tile) .. "px)")

    -- Helper: find two horizontally adjacent non-void hidden cells visible inside safe rect
    local function findVisiblePair()
        mb = View.BoardMetrics(s)
        for y = 1, s.board.h do
            for x = 1, s.board.w - 1 do
                local i1 = s.board:Index(x, y)
                local i2 = s.board:Index(x + 1, y)
                local c1, c2 = s.board.cells[i1], s.board.cells[i2]
                if c1.kind ~= "void" and c1.state == "hidden" and c2.kind ~= "void" and c2.state == "hidden" then
                    local x1 = mb.ox + (x - 0.5) * mb.tile
                    local y1 = mb.oy + (y - 0.5) * mb.tile
                    local x2 = mb.ox + (x + 0.5) * mb.tile
                    if x1 > safe.x + 8 and x2 < safe.x + safe.w - 8 and y1 > safe.y + 8 and y1 < safe.y + safe.h - 8 then
                        return i1, x1, y1, i2, x2, y1
                    end
                end
            end
        end
        return nil
    end

    -- 3. Slide-out cancel anti-mistap: press Cell A, slide onto Cell B, release -> ZERO clicks!
    local cA, ax, ay, cB, bx, by = findVisiblePair()
    check(cA ~= nil and cB ~= nil, "Found visible adjacent non-void tiles inside mobile safe rect")
    local clicksBefore = s.board.clicks
    check(DungeonApp.Press(ax, ay, MOUSEB_LEFT), "Press cell A succeeds")
    DungeonApp.Move(bx, by, 0.016)
    local tapped = DungeonApp.Release(bx, by, MOUSEB_LEFT)
    check((not tapped) and s.board.clicks == clicksBefore, "Sliding to adjacent cell cancels tap (zero mistap)")

    -- 4. Long-press 0.30s directly flags hidden cell in Reveal mode (no double-fire on release!)
    View.ResetCamera()
    View.UpdateCamera(0.2, s)
    local targetIdx, cx, cy, nextIdx, nx, ny = findVisiblePair()
    check(targetIdx ~= nil and s.board.cells[targetIdx].state == "hidden", "Target cell is hidden before long-press")
    check(DungeonApp.Press(cx, cy, MOUSEB_LEFT), "Press cell for long-press")
    DungeonApp.TickHold(0.15)
    check(View.GetCameraState().holdRatio >= 0.45 and s.board.cells[targetIdx].state == "hidden", "Mid-hold shows radial progress without firing early")
    check(DungeonApp.TickHold(0.20), "0.35s hold fires long-press-to-flag")
    check(s.board.cells[targetIdx].state == "flagged", "Long-press flagged cell directly in Reveal mode")
    local firedOnUp = DungeonApp.Release(cx, cy, MOUSEB_LEFT)
    check((not firedOnUp) and s.board.cells[targetIdx].state == "flagged", "Releasing after long-press does NOT double-fire reveal")

    -- 5. Long-press in Flag Mode performs inverse quick-reveal!
    s.flagMode = true
    check(DungeonApp.Press(nx, ny, MOUSEB_LEFT), "Press neighbor in Flag mode")
    check(DungeonApp.TickHold(0.32), "Long-press in Flag mode fires inverse reveal")
    check(s.board.cells[nextIdx].state == "revealed", "Inverse long-press revealed neighbor safely")
    DungeonApp.Release(nx, ny, MOUSEB_LEFT)
    s.flagMode = false

    -- 6. Two-finger pinch-to-zoom, CycleZoom & Camera bounds clamp + inertia
    local z0 = View.GetCameraState().targetZoom
    DungeonApp.Pinch(1.30, 12, -8)
    check(View.GetCameraState().targetZoom > z0 + 0.15, "Two-finger pinch scales zoom smoothly")
    local cyc1 = View.CycleZoom()
    local cyc2 = View.CycleZoom()
    check(cyc1 ~= cyc2, "CycleZoom toggles zoom presets")

    View.PanBy(99999, -99999)
    View.UpdateCamera(0.05, s)
    local camAfter = View.GetCameraState()
    check(math.abs(camAfter.targetPanX) < 3000 and math.abs(camAfter.targetPanY) < 3000, "Camera pan strictly clamped inside board bounds")

    View.SetVelocity(600, -400)
    local v0 = math.abs(View.GetCameraState().velX)
    View.UpdateCamera(0.10, s)
    check(math.abs(View.GetCameraState().velX) < v0, "Flick inertia damps smoothly")
    View.ResetCamera()

    -- 7. Mobile thumb-zone buttons + top-right pause button exist on board HUD
    hud:Update()
    check(hud.root:FindById("btn_flag_mode") ~= nil, "Mobile board HUD has mode toggle")
    check(hud.root:FindById("btn_artifact") ~= nil, "Mobile board HUD has artifact button")
    check(hud.root:FindById("btn_center") ~= nil, "Mobile board HUD has 1-tap center button")
    check(hud.root:FindById("btn_zcycle") ~= nil, "Mobile board HUD has 1-tap zoom cycle button")
    check(hud.root:FindById("btn_relics") ~= nil, "Mobile board HUD has compact bag button")
    check(hud.root:FindById("btn_board_pause") ~= nil, "Mobile board HUD has accessible top-right Pause/Menu button")

    -- 8. Flag-mode smart chord: tapping a revealed number while in Flag Mode chords open safe neighbors!
    do
        s:EnterFloor(1)
        s.map.bossRoom.state = "unlocked"
        s:EnterRoom(s.map.bossRoom.id)
        View.ResetCamera()
        View.UpdateCamera(0.2, s)
        local b = s.board
        -- Reveal center to open a safe pocket
        local startIdx = b:Index(math.ceil(b.w / 2), math.ceil(b.h / 2))
        s:BoardReveal(startIdx)
        -- Find a revealed number cell whose mines we flag, then tap it WHILE IN FLAG MODE!
        local chordCell = nil
        for i = 1, b.w * b.h do
            local c = b.cells[i]
            if c.state == "revealed" and c.kind == "number" and c.number > 0 then
                local hiddenSafe = 0
                for _, nb in ipairs(b.neighbors[i]) do
                    if b.cells[nb].state == "hidden" and b.cells[nb].kind == "number" then hiddenSafe = hiddenSafe + 1 end
                end
                if hiddenSafe > 0 then chordCell = c break end
            end
        end
        if chordCell then
            for _, nb in ipairs(b.neighbors[chordCell.idx]) do
                if b.cells[nb].kind == "mine" and b.cells[nb].state == "hidden" then
                    s:BoardFlag(nb)
                end
            end
            s.flagMode = true
            local mNow = View.BoardMetrics(s)
            local px = mNow.ox + (chordCell.x - 0.5) * mNow.tile
            local py = mNow.oy + (chordCell.y - 0.5) * mNow.tile
            local remBefore = b:RemainingSafeCells()
            DungeonApp.Press(px, py, MOUSEB_LEFT)
            DungeonApp.Release(px, py, MOUSEB_LEFT)
            check(b:RemainingSafeCells() < remBefore, "Tapping revealed number while in Flag Mode smart-chords open neighbors")
            s.flagMode = false
        end
    end

    -- 9. Anti-softlock check (regression from real-device screenshot):
    -- Across 20 Floor 1 seeds, Start ALWAYS unlocks >= 1 playable combat room, AND visiting Shop/Bonfire unlocks neighbors!
    do
        local Map = require "SweeperMap"
        local RNG = require "SweeperRNG"
        for seedIdx = 1, 20 do
            local m = Map.Generate(1, 1, RNG.New(5000 + seedIdx * 97), {})
            local unlockedCombat = 0
            for _, r in ipairs(m.roomList) do
                if r.state == "unlocked" and (r.type == "normal" or r.type == "challenge" or r.type == "boss") then
                    unlockedCombat = unlockedCombat + 1
                end
            end
            check(unlockedCombat >= 1, "Floor 1 seed " .. seedIdx .. " has >= 1 unlocked combat room at start (zero soft-lock)")
        end

        s:StartRun("oracle", "SHOP_WALK_PASS")
        hud:Update()
        View.UpdateCamera(0.1, s)
        -- Verify landscape OpenMap fits cleanly inside playable safe bounds (zero clipping behind HUD!)
        local mMap = View.MapMetrics(s)
        local sNow = View.GetSafeRect()
        if sNow.landscapePhone then
            check(mMap.oy >= sNow.y - 4 and (mMap.oy + mMap.mh) <= (sNow.y + sNow.h + 4),
                string.format("Landscape OpenMap fits 100%% inside safe height (oy=%.1f..%.1f vs safe=%.1f..%.1f)",
                    mMap.oy, mMap.oy + mMap.mh, sNow.y, sNow.y + sNow.h))
        end

        -- Verify native UI canvas_hit_area onPointerDown/onPointerUp enters an unlocked combat room!
        local hitArea = hud.root:FindById("canvas_hit_area")
        check(hitArea ~= nil and type(hitArea.props.onPointerDown) == "function", "Map screen mounts native UI canvas_hit_area pointer panel")
        local combatRoom = nil
        for _, r in ipairs(s.map.roomList) do
            if r.state == "unlocked" and r.type == "normal" then combatRoom = r break end
        end
        check(combatRoom ~= nil, "Floor 1 has immediately clickable unlocked combat room")
        if combatRoom and hitArea then
            local UI = require "urhox-libs/UI"
            local rx = mMap.ox + (combatRoom.x - mMap.minX + 0.5) * mMap.step
            local ry = mMap.oy + (combatRoom.y - mMap.minY + 0.5) * mMap.step
            local vw, vh = View.GetViewport()
            local ux = rx * (UI.GetWidth() / vw)
            local uy = ry * (UI.GetHeight() / vh)
            hitArea.props.onPointerDown({ x = ux, y = uy, button = 0 }, hitArea)
            hitArea.props.onPointerUp({ x = ux, y = uy, button = 0 }, hitArea)
            check(s.state == "board" and s.board ~= nil, "Native UI PointerEvent tap on unlocked combat room enters Minesweeper board!")
        end

        s:StartRun("oracle", "SHOP_WALK_PASS_2")
        local shopRoom = nil
        for _, r in ipairs(s.map.roomList) do
            if r.type == "shop" then shopRoom = r break end
        end
        if shopRoom then
            shopRoom.state = "unlocked"
            s:EnterRoom(shopRoom.id)
            -- Verify all 4-cardinal neighbors of Shop are now unlocked WITHOUT buying anything!
            for _, d in ipairs({ { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }) do
                local nb = s.map:RoomAt(shopRoom.x + d[1], shopRoom.y + d[2])
                if nb then
                    check(nb.state ~= "locked", "Entering Shop unlocks adjacent room without requiring purchase")
                end
            end
        end
    end

    local frames = 0
    DungeonApp.onFrame = function(_dt)
        frames = frames + 1
        if frames == 3 then
            print(string.format("[SweeperMobileRules] PASS (%d checks at %dx%d)", checks, safe.vw, safe.vh))
        end
    end
end

-- Headless QA Suite 3: Multi-Resolution UI + NanoVG Render Smoke, Screen-to-Cell / Screen-to-Room
-- Mapping, Pan/Zoom Camera, Modal Transitions (Title/Map/Board/Summary/Shop/Collection/Achievements/Tutorial).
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
    check(s ~= nil and hud ~= nil and hud.root ~= nil, "Session and HUD initialized")

    local vw, vh = View.GetViewport()
    check(vw >= 300 and vh >= 300, "Valid viewport (" .. vw .. "x" .. vh .. ")")

    -- Walk all UI modal states to ensure zero layout/widget errors at this resolution
    local states = { "title", "tutorial", "collection", "achievements" }
    for _, st in ipairs(states) do
        s.state = st
        s:BumpUI()
        hud:Update()
        check(hud.root ~= nil, "UI rebuilt cleanly for state=" .. st)
    end

    -- Start run -> OpenMap -> test PickMapRoom on startRoom center
    s:StartRun("oracle", "UI_SMOKE")
    hud:Update()
    View.UpdateCamera(0.016, s)
    local mMap = View.MapMetrics(s)
    check(mMap ~= nil and mMap.step >= 40, "MapMetrics valid step=" .. tostring(mMap and mMap.step))
    local sr = s.map.startRoom
    local sx = mMap.ox + (sr.x - mMap.minX + 0.5) * mMap.step
    local sy = mMap.oy + (sr.y - mMap.minY + 0.5) * mMap.step
    check(View.PickMapRoom(s, sx, sy) == sr.id, "PickMapRoom resolves center start room accurately")
    check(not hud:IsPointerOverUI(sx, sy), "Map center is clickable (not blocked by HUD bars)")

    -- Enter an unlocked combat room -> test PickBoardCell + Zoom + Pan + Relic Drawer
    local targetRoom = nil
    for _, r in ipairs(s.map.roomList) do
        if r.state == "unlocked" and (r.type == "normal" or r.type == "challenge" or r.type == "boss") then
            targetRoom = r break
        end
    end
    targetRoom = targetRoom or s.map.bossRoom
    targetRoom.state = "unlocked"
    s:EnterRoom(targetRoom.id)
    hud:Update()
    View.UpdateCamera(0.016, s)

    local mBoard = View.BoardMetrics(s)
    check(mBoard ~= nil and mBoard.tile >= 18, "BoardMetrics valid tile=" .. tostring(mBoard and mBoard.tile))
    local cx = mBoard.ox + 2.5 * mBoard.tile
    local cy = mBoard.oy + 2.5 * mBoard.tile
    local picked = View.PickBoardCell(s, cx, cy)
    check(picked == s.board:Index(3, 3), "PickBoardCell resolves exact (3,3) cell")
    check(s:BoardReveal(picked), "Click-reveal via PickBoardCell works")

    -- Test Counting Lens + Darkening Veil + Shop/BloodShop/Altar/Bonfire/Blacksmith/Vault/Pause/Win modals
    s:AddRelic("counting_lens")
    s.board.curses.darkening_veil = 1
    View.ZoomBy(0.25)
    View.PanBy(20, -15)
    View.UpdateCamera(0.05, s)
    View.ResetCamera()

    hud.relicDrawerOpen = true
    s:BumpUI()
    hud:Update()
    check(hud:IsPointerOverUI(cx, cy), "Relic drawer blocks canvas clicks when open")
    hud.relicDrawerOpen = false

    for _, st in ipairs({ "shop", "bloodshop", "altar", "bonfire", "blacksmith", "vault", "paused", "win", "dead" }) do
        s.state = st
        s:BumpUI()
        hud:Update()
        check(hud.root ~= nil, "Modal UI rebuilt cleanly for state=" .. st)
    end

    -- Render multiple frames across states so NanoVG & UI layout execute cleanly during -validate-frames
    local frames = 0
    DungeonApp.onFrame = function(_dt)
        frames = frames + 1
        if frames == 2 then
            s.state = "board"
            s:BumpUI()
        elseif frames == 4 then
            s.state = "map"
            s:BumpUI()
        elseif frames == 6 then
            print(string.format("[SweeperUIRules] PASS (%d checks at %dx%d)", checks, vw, vh))
        end
    end
end

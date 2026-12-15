-- Responsive PixelForge UI for Shadow Sweeper (390x844 Portrait, 568x320 Landscape, 1920x1080 Desktop).
-- Covers Title + 6 Classes, Top Resource HUD, Mobile Bottom Controls, all 11 Special Rooms,
-- Stage 4-Bonus Summary, Relic/Artifact 3-Pick, Collection + Trophy (-3..+3) Tuner, 29 Achievements & Tutorial.
local UI = require "urhox-libs/UI"
local T = require "DungeonTheme"
local Items = require "SweeperItems"
local Map = require "SweeperMap"
local View = require "SweeperView"

local HUD = {}
HUD.__index = HUD

local function heartsSummaryText(s)
    local parts = {}
    if s.maxHearts > 0 or s.hearts > 0 then
        parts[#parts + 1] = "红" .. s.hearts .. "/" .. s.maxHearts
    end
    if s.blueHearts > 0 then parts[#parts + 1] = "蓝" .. s.blueHearts end
    if s.goldHearts > 0 then parts[#parts + 1] = "金" .. s.goldHearts end
    if s.blackHearts > 0 then parts[#parts + 1] = "暗" .. s.blackHearts end
    if s.maxShields > 0 or s.shields > 0 or s.brokenShields > 0 then
        parts[#parts + 1] = "盾" .. s.shields .. "/" .. (s.shields + s.brokenShields)
    end
    return table.concat(parts, " · ")
end

local function challengeName(id)
    for _, ch in ipairs(Map.CHALLENGE_TYPES) do
        if ch.id == id then return ch.name .. "：" .. ch.desc end
    end
    return "挑战房间"
end

function HUD.New(session)
    local self = setmetatable({
        session = session,
        root = nil,
        topBar = nil,
        bottomBar = nil,
        lastKey = "",
        lastRev = -1,
        lastW = 0,
        lastH = 0,
        relicDrawerOpen = false,
        modalBounds = nil,
        liveLabels = {},
    }, HUD)
    self:Rebuild()
    return self
end

function HUD:Notify(msg)
    if msg then self.session:Toast(msg) end
end

local function uiViewport()
    local w, h = UI.GetWidth(), UI.GetHeight()
    if w and w > 0 and h and h > 0 then return w, h end
    return View.GetViewport()
end

-- Measure the real laid-out playable canvas between topBar and bottomBar in logical CSS pixels.
function HUD:GetPlayBounds()
    local s = self.session
    if s.state ~= "map" and s.state ~= "board" then return nil end
    if not self.topBar or not self.bottomBar then return nil end
    local uw, uh = UI.GetWidth(), UI.GetHeight()
    if not uw or uw <= 0 or not uh or uh <= 0 then return nil end
    local vw, vh = View.GetViewport()
    local fx = vw / uw
    local fy = vh / uh
    local okT, tr = pcall(function() return self.topBar:GetAbsoluteLayoutForHitTest() end)
    local okB, br = pcall(function() return self.bottomBar:GetAbsoluteLayoutForHitTest() end)
    if not okT or not okB or not tr or not br or br.y <= 0 then return nil end
    local topY = (tr.y + tr.h) * fy + 4
    local botY = br.y * fy - 4
    local leftX = math.max(6, tr.x * fx)
    local rightX = math.min(vw - 6, (tr.x + tr.w) * fx)
    local w = math.max(100, rightX - leftX)
    local h = math.max(80, botY - topY)
    return { x = leftX, y = topY, w = w, h = h }
end

-- Check whether screen coordinate (sx, sy in logical viewport px) hits HUD chrome or an open modal
function HUD:IsPointerOverUI(sx, sy)
    local s = self.session
    if self.relicDrawerOpen then return true end
    if s.state ~= "map" and s.state ~= "board" then return true end
    local uw, uh = UI.GetWidth(), UI.GetHeight()
    local vw, vh = View.GetViewport()
    if uw and uw > 0 and uh and uh > 0 and vw > 0 and vh > 0 then
        local ux = sx / vw * uw
        local uy = sy / vh * uh
        for _, bar in ipairs({ self.topBar, self.bottomBar }) do
            if bar then
                local ok, r = pcall(function() return bar:GetAbsoluteLayoutForHitTest() end)
                if ok and r and r.w > 0 and r.h > 0 then
                    if ux >= r.x and ux <= r.x + r.w and uy >= r.y and uy <= r.y + r.h then
                        return true
                    end
                end
            end
        end
    end
    local safe = View.GetSafeRect()
    if sy < safe.y or sy > safe.y + safe.h then return true end
    return false
end

function HUD:ModalShell(title, subtitle, bodyChildren, footerChildren, maxW)
    local vw, vh = uiViewport()
    local compact = T.TouchLayout() or math.min(vw, vh) < 600
    local shortLandscape = compact and (vw > vh)
    local cardW = math.min(maxW or 680, math.max(280, vw - (compact and 16 or 48)))
    local cardMaxH = math.max(210, vh - (shortLandscape and 16 or (compact and 24 or 48)))

    local header
    if shortLandscape then
        header = T.Row({
            T.Label(title, 16, T.C.gold),
            subtitle and T.Label(subtitle, 11, T.C.muted, "right") or nil,
        }, { width = "100%", justifyContent = "space-between", alignItems = "center", gap = 8, flexShrink = 0 })
    else
        header = T.Row({
            UI.Panel{
                flexGrow = 1, flexBasis = 0, gap = 2,
                children = {
                    T.Label(title, compact and 18 or 22, T.C.gold),
                    subtitle and T.Label(subtitle, 12, T.C.muted) or nil,
                },
            },
        }, { width = "100%", flexShrink = 0 })
    end

    local scrollBody = UI.ScrollView{
        width = "100%",
        flexGrow = 1,
        flexBasis = 0,
        flexShrink = 1,
        minHeight = 0,
        scrollY = true,
        scrollX = false,
        showScrollbar = true,
        children = {
            UI.Panel{ width = "100%", gap = shortLandscape and 6 or 9, paddingRight = 6, children = bodyChildren },
        },
    }

    local cardChildren = { header, T.Rule(), scrollBody }
    if footerChildren and #footerChildren > 0 then
        if shortLandscape then
            for _, btn in ipairs(footerChildren) do
                btn:SetStyle({ flexGrow = 1, flexBasis = 0, minWidth = 0, width = 0, paddingHorizontal = 4 })
            end
        end
        cardChildren[#cardChildren + 1] = T.Rule()
        cardChildren[#cardChildren + 1] = T.Row(footerChildren, {
            width = "100%", gap = shortLandscape and 6 or 8,
            justifyContent = shortLandscape and "center" or "flex-end",
            flexWrap = shortLandscape and "nowrap" or "wrap",
            flexShrink = 0,
        })
    end

    local card = T.Panel(cardChildren, {
        width = cardW,
        height = math.min(cardMaxH, vh - 14),
        maxHeight = cardMaxH,
        padding = shortLandscape and 8 or (compact and 12 or 16),
        gap = shortLandscape and 5 or 8,
        backgroundColor = { 16, 20, 34, 246 },
        borderColor = T.C.gold,
        borderWidth = 2,
    })

    return UI.Panel{
        width = "100%", height = "100%",
        backgroundColor = { 6, 8, 16, 185 },
        alignItems = "center", justifyContent = "center",
        padding = shortLandscape and 6 or 10,
        pointerEvents = "auto",
        children = { card },
    }
end

-- ===== 1. TITLE SCREEN =====
function HUD:BuildTitle()
    local s = self.session
    local body = {}

    if s:HasSavedRun() then
        local snap = s.profile.savedRun
        body[#body + 1] = T.Panel({
            T.Label("检测到未完成的深渊冒险（第 " .. tostring(snap.floor or 1) .. " 层 · 金币 " .. tostring(snap.gold or 0) .. "）", 13, T.C.jade),
            T.Button("继续上次冒险", function()
                s:PushSfx("ui_click")
                s:ResumeSavedRun()
            end, "100%", "btn_resume", "primary"),
        }, { backgroundColor = { 20, 34, 42, 240 }, borderColor = T.C.jade })
    end

    -- Class selector cards (all 6 Minato classes)
    body[#body + 1] = T.Label("选择探索职业 (已解锁 " .. (function()
        local n = 0
        for _, c in ipairs(Items.Classes) do if s:IsClassUnlocked(c.id) then n = n + 1 end end
        return n .. "/6"
    end)() .. " · 奖杯 " .. tostring(s.profile.trophies or 0) .. ")", 13, T.C.gold)

    for _, cls in ipairs(Items.Classes) do
        local unlocked = s:IsClassUnlocked(cls.id)
        local selected = (s.selectedClass == cls.id)
        local art = Items.Artifacts[cls.artifact]
        local statLine = string.format("红%d 蓝%d 暗%d 盾%d | 神器：%s",
            cls.hearts, cls.blue, cls.black, cls.shields, art and art.name or "-")
        body[#body + 1] = T.Panel({
            T.Row({
                UI.Panel{
                    flexGrow = 1, flexBasis = 0, gap = 3,
                    children = {
                        T.Label(cls.name .. " · " .. cls.title .. (selected and "  [已选]" or ""), 15,
                            selected and T.C.gold or (unlocked and T.C.paper or T.C.muted)),
                        T.Label(unlocked and statLine or ("未解锁 · " .. cls.unlockText), 12,
                            unlocked and T.C.jade or T.C.red),
                        unlocked and T.Label(cls.desc, 12, T.C.muted) or nil,
                    },
                },
                T.Button(selected and "已选定" or (unlocked and "选择" or "锁定"), function()
                    if unlocked then
                        s.selectedClass = cls.id
                        s:PushSfx("ui_click")
                        s:BumpUI()
                    else
                        s:Toast("解锁条件：" .. cls.unlockText, T.C.red)
                    end
                end, 86, "btn_cls_" .. cls.id, selected and "primary" or "default"),
            }, { width = "100%", gap = 8 }),
        }, {
            padding = 10,
            backgroundColor = selected and { 32, 38, 62, 245 } or { 20, 24, 38, 225 },
            borderColor = selected and T.C.gold or T.C.line,
        })
    end

    local footer = {
        T.Button("新手教程", function()
            s.tutorialStep = 1
            s.state = "tutorial"
            s:PushSfx("ui_click")
            s:BumpUI()
        end, 108, "btn_tutorial"),
        T.Button("图鉴/奖杯", function()
            s.prevState = "title"
            s.state = "collection"
            s:PushSfx("ui_click")
            s:BumpUI()
        end, 114, "btn_collection"),
        T.Button("成就(" .. (function()
            local n = 0
            for _ in pairs(s.profile.achievements or {}) do n = n + 1 end
            return n .. "/" .. #Items.Achievements
        end)() .. ")", function()
            s.prevState = "title"
            s.state = "achievements"
            s:PushSfx("ui_click")
            s:BumpUI()
        end, 116, "btn_achievements"),
        T.Button("每日种子", function()
            local daySeed = "DAILY-" .. os.date("%Y%m%d")
            s:PushSfx("ui_click")
            s:StartRun(s.selectedClass, daySeed)
            s:Toast("每日挑战已开启 · 种子 " .. daySeed, T.C.jade)
        end, 108, "btn_daily"),
        T.Button("踏入暗影地牢", function()
            s:PushSfx("ui_click")
            s:StartRun(s.selectedClass, s.customSeed)
        end, 148, "btn_start", "primary"),
    }

    return self:ModalShell("暗影扫雷者 · SHADOW SWEEPER", "零猜解 Roguelike 扫雷地牢 · 4 层深渊 + 无尽模式", body, footer, 660)
end

-- ===== 2. ACTIVE HUD (MAP & BOARD OVERLAY) =====
function HUD:BuildPlayHUD()
    local s = self.session
    local vw, vh = uiViewport()
    local compact = T.TouchLayout() or math.min(vw, vh) < 600
    local landscapePhone = compact and (vw > vh)
    local portraitPhone = compact and (vh >= vw)
    self.liveLabels = {}

    local floorTitle = s.map and (compact and ("F" .. s.floor .. "·" .. s.map.info.name) or ("第" .. s.floor .. "层·" .. s.map.info.name)) or "暗影地牢"
    local heartStr = heartsSummaryText(s)

    -- Keep top-left badges cleanly away from TapTap's native top-right capsule (SafeAreaView handles nativeMenuInset too!)
    local topRow1Items = {
        T.Badge(floorTitle, s.map and s.map.info.accent or T.C.gold),
        T.Badge(heartStr, T.C.red),
        T.Badge("金" .. s.gold, T.C.gold),
    }
    if (s.keys or 0) > 0 or not compact then
        topRow1Items[#topRow1Items + 1] = T.Badge("钥" .. s.keys, T.C.blue)
    end

    local topRows = {}
    if s.state == "board" and s.board then
        local b = s.board
        local blinded = b:HasCurse("blinding_seal") and (not s:HasRelic("lantern_eye"))
        local mineTxt = blinded and "雷 ??" or ("雷 " .. b:RemainingMinesEstimate())
        local clkTxt = blinded and "击 ??" or ("击 " .. b.clicks)
        local timeTxt = blinded and "时 ??" or string.format("时 %ds", math.floor(b.timer))

        local mineLbl = T.Label(mineTxt, landscapePhone and 11 or 12, T.C.paper, "center", "lbl_mines")
        local clkLbl = T.Label(clkTxt, landscapePhone and 11 or 12, T.C.muted, "center", "lbl_clicks")
        local timeLbl = T.Label(timeTxt, landscapePhone and 11 or 12, T.C.muted, "center", "lbl_timer")
        self.liveLabels = { mines = mineLbl, clicks = clkLbl, timer = timeLbl }

        local statBadges = {
            UI.Panel{ paddingHorizontal = 6, paddingVertical = 2, borderWidth = 1, borderColor = T.C.red, backgroundColor = T.C.ink, children = { mineLbl } },
            UI.Panel{ paddingHorizontal = 6, paddingVertical = 2, borderWidth = 1, borderColor = T.C.line, backgroundColor = T.C.ink, children = { clkLbl } },
            UI.Panel{ paddingHorizontal = 6, paddingVertical = 2, borderWidth = 1, borderColor = T.C.line, backgroundColor = T.C.ink, children = { timeLbl } },
        }
        if b.roomType == "challenge" and b.challengeType then
            statBadges[#statBadges + 1] = T.Badge(challengeName(b.challengeType), T.C.gold)
        elseif b.curseCount > 0 then
            statBadges[#statBadges + 1] = T.Badge("诅咒×" .. b.curseCount, { 182, 134, 248, 255 })
        end

        if landscapePhone then
            -- Single razor-clean top bar on landscape phones (maximizes vertical board height!)
            for _, item in ipairs(statBadges) do topRow1Items[#topRow1Items + 1] = item end
            topRows[1] = T.Row(topRow1Items, { width = "100%", gap = 5, flexWrap = "wrap" })
        else
            topRows[1] = T.Row(topRow1Items, { width = "100%", gap = 5, flexWrap = "wrap" })
            topRows[2] = T.Row(statBadges, { width = "100%", gap = 5, flexWrap = "wrap" })
        end
    else
        local curseCnt = s:TotalActiveCurses()
        if curseCnt > 0 then
            topRow1Items[#topRow1Items + 1] = T.Badge("诅咒×" .. curseCnt, { 182, 134, 248, 255 })
        end
        topRows[1] = T.Row(topRow1Items, { width = "100%", gap = 5, flexWrap = "wrap" })
        if not landscapePhone then
            local hint = (s.map and s.map.bossDefeated) and "守卫已破！点击下方进入下一层" or "点击发光【雷区】房间开始扫雷"
            topRows[2] = T.Row({
                T.Label(hint, 11, (s.map and s.map.bossDefeated) and T.C.jade or T.C.muted),
            }, { width = "100%" })
        end
    end

    local topBar = UI.Panel{
        width = "100%",
        paddingHorizontal = compact and 8 or 10,
        paddingVertical = landscapePhone and 4 or 6,
        gap = 4,
        backgroundColor = { 11, 14, 24, 232 },
        borderBottomWidth = 2, borderColor = T.C.line,
        pointerEvents = "auto",
        children = topRows,
    }
    self.topBar = topBar

    -- Toast strip (non-blocking)
    local toastNodes = {}
    for _, tItem in ipairs(s.toasts or {}) do
        toastNodes[#toastNodes + 1] = UI.Panel{
            paddingHorizontal = 10, paddingVertical = 4,
            backgroundColor = { 16, 20, 36, 228 },
            borderWidth = 1, borderColor = tItem.color or T.C.gold,
            pointerEvents = "none",
            children = { T.Label(tItem.text, 12, tItem.color or T.C.gold, "center") },
        }
    end
    -- Interactive canvas hit area strictly between topBar and bottomBar:
    -- Uses urhox-libs/UI's native unified Mouse+Touch PointerEvent coordinates (100% identical to UI.Button on Android/iOS!)
    local function uiToCanvas(ex, ey)
        local uw, uh = UI.GetWidth(), UI.GetHeight()
        local vw, vh = View.GetViewport()
        if uw and uw > 0 and uh and uh > 0 then
            return ex * (vw / uw), ey * (vh / uh)
        end
        return ex, ey
    end
    local function mapBtn(b)
        if b == 2 then return MOUSEB_RIGHT
        elseif b == 1 then return MOUSEB_MIDDLE
        end
        return MOUSEB_LEFT
    end

    local centerSpacer = UI.Panel{
        id = "canvas_hit_area",
        width = "100%",
        flexGrow = 1, flexBasis = 0,
        alignItems = "center", justifyContent = "flex-start",
        paddingTop = 6, gap = 4,
        pointerEvents = self.relicDrawerOpen and "none" or "auto",
        onPointerDown = function(event, _widget)
            if not DungeonApp or not DungeonApp.Press then return end
            local sx, sy = uiToCanvas(event.x or 0, event.y or 0)
            DungeonApp.Press(sx, sy, mapBtn(event.button))
        end,
        onPointerMove = function(event, _widget)
            if not DungeonApp or not DungeonApp.Move then return end
            local sx, sy = uiToCanvas(event.x or 0, event.y or 0)
            DungeonApp.Move(sx, sy, 0.016)
        end,
        onPointerUp = function(event, _widget)
            if not DungeonApp or not DungeonApp.Release then return end
            local sx, sy = uiToCanvas(event.x or 0, event.y or 0)
            DungeonApp.Release(sx, sy, mapBtn(event.button))
        end,
        onPointerCancel = function(_event, _widget)
            if DungeonApp and DungeonApp.CancelPointer then DungeonApp.CancelPointer() end
        end,
        onPinchMove = function(event, _widget)
            if DungeonApp and DungeonApp.Pinch then
                DungeonApp.Pinch(event.scale or 1, event.deltaX or 0, event.deltaY or 0)
            end
        end,
        children = toastNodes,
    }

    -- Clean, proportional Bottom Action Bar (NEVER stretches a single button to 700px wide!)
    local art = Items.Artifacts[s.artifact]
    local maxC = s:ArtifactMaxCharge()
    local artReady = (s.artifactCharge >= maxC)
    local artText = (art and art.name or "神器") .. " " .. s.artifactCharge .. "/" .. maxC

    local pauseBtn = T.Button("菜单", function()
        s.prevState = s.state
        s.state = "paused"
        s:PushSfx("ui_click")
        s:BumpUI()
    end, portraitPhone and 54 or 76, "btn_board_pause")

    local bottomButtons = {}
    if s.state == "board" then
        local modeBtn = T.Button(s.flagMode and "🚩 插旗" or "⛏ 翻开", function()
            s.flagMode = not s.flagMode
            s:PushSfx("ui_click")
            s:BumpUI()
        end, portraitPhone and 78 or 124, "btn_flag_mode", s.flagMode and "primary" or "default")
        if portraitPhone then modeBtn:SetStyle({ flexGrow = 1, flexBasis = 0 }) end
        bottomButtons[#bottomButtons + 1] = modeBtn

        local artBtn = T.Button(artText, function()
            local ok, err = s:ActivateArtifact()
            if not ok and err then s:Toast(err, T.C.muted) end
        end, portraitPhone and 92 or 144, "btn_artifact", artReady and "primary" or "default")
        if portraitPhone then artBtn:SetStyle({ flexGrow = 1.2, flexBasis = 0 }) end
        bottomButtons[#bottomButtons + 1] = artBtn

        bottomButtons[#bottomButtons + 1] = T.Button("居中", function()
            View.ResetCamera()
            s:PushSfx("ui_click")
        end, portraitPhone and 50 or 72, "btn_center")

        bottomButtons[#bottomButtons + 1] = T.Button("缩放", function()
            local z = View.CycleZoom()
            s:PushSfx("ui_click")
            s:Toast(string.format("视角缩放：%.0f%%", z * 100), T.C.blue)
        end, portraitPhone and 50 or 72, "btn_zcycle")

        bottomButtons[#bottomButtons + 1] = T.Button(portraitPhone and ("包" .. #s.relics) or ("遗物(" .. #s.relics .. ")"), function()
            self.relicDrawerOpen = not self.relicDrawerOpen
            s:PushSfx("ui_click")
            s:BumpUI()
        end, portraitPhone and 50 or 106, "btn_relics")

        bottomButtons[#bottomButtons + 1] = pauseBtn
    else
        if s.map and s.map.bossDefeated then
            bottomButtons[#bottomButtons + 1] = T.Button("前往第" .. (s.floor + 1) .. "层 ▶", function()
                s:PushSfx("boss_win", "medium")
                s:DescendNextFloor()
            end, portraitPhone and 112 or 158, "btn_next_floor", "primary")
        end
        bottomButtons[#bottomButtons + 1] = T.Button("遗物(" .. #s.relics .. ")", function()
            self.relicDrawerOpen = not self.relicDrawerOpen
            s:PushSfx("ui_click")
            s:BumpUI()
        end, portraitPhone and 96 or 126, "btn_relics")
        bottomButtons[#bottomButtons + 1] = T.Button("居中", function()
            View.ResetCamera()
            s:PushSfx("ui_click")
        end, portraitPhone and 62 or 84, "btn_center")
        bottomButtons[#bottomButtons + 1] = pauseBtn
    end

    local bottomBar = UI.Panel{
        width = "100%",
        paddingHorizontal = compact and 6 or 10,
        paddingVertical = landscapePhone and 4 or 6,
        backgroundColor = { 11, 14, 24, 236 },
        borderTopWidth = 2, borderColor = T.C.line,
        pointerEvents = "auto",
        children = {
            T.Row(bottomButtons, {
                width = "100%",
                gap = compact and 6 or 8,
                justifyContent = "center",
                flexWrap = "nowrap",
            }),
        },
    }
    self.bottomBar = bottomBar

    local rootChildren = { topBar, centerSpacer, bottomBar }

    -- Optional Relics & Blessings inspection drawer
    if self.relicDrawerOpen then
        local drawerBody = {}
        drawerBody[#drawerBody + 1] = T.Label("当前神器：" .. (art and (art.name .. " — " .. art.desc) or "无"), 13, T.C.gold)
        if next(s.blessings) then
            drawerBody[#drawerBody + 1] = T.Label("活跃祝福：", 13, T.C.jade)
            for bid, bData in pairs(s.blessings) do
                local bi = Items.Blessings[bid]
                if bi then
                    local extra = bData.roomsLeft and ("（剩余 " .. bData.roomsLeft .. " 房）") or ""
                    drawerBody[#drawerBody + 1] = T.Label("• " .. bi.name .. extra .. "：" .. bi.desc, 12, bi.color or T.C.paper)
                end
            end
        end
        if next(s.curses) then
            drawerBody[#drawerBody + 1] = T.Label("活跃诅咒：", 13, { 182, 134, 248, 255 })
            for cid, stacks in pairs(s.curses) do
                local ci = Items.Curses[cid]
                if ci and stacks > 0 then
                    drawerBody[#drawerBody + 1] = T.Label("• " .. ci.name .. " ×" .. stacks .. "：" .. ci.desc, 12, { 214, 178, 255, 255 })
                end
            end
        end
        drawerBody[#drawerBody + 1] = T.Label("已持有遗物 (" .. #s.relics .. ")：", 13, T.C.gold)
        if #s.relics == 0 then
            drawerBody[#drawerBody + 1] = T.Label("暂无遗物，探索宝箱、商店与挑战房获取。", 12, T.C.muted)
        else
            for _, rid in ipairs(s.relics) do
                local rel = Items.RelicById[rid]
                if rel then
                    local rInfo = Items.RARITY[rel.rarity] or Items.RARITY.common
                    drawerBody[#drawerBody + 1] = T.Label("[" .. rInfo.name .. "] " .. rel.name .. " — " .. rel.desc, 12, rInfo.color)
                end
            end
        end
        local overlay = self:ModalShell("背包 · 遗物 / 祝福 / 诅咒", "当前幸运 " .. tostring(s.luck) .. " | 已清房间 " .. tostring(s.stagesDone), drawerBody, {
            T.Button("关闭", function() self.relicDrawerOpen = false s:BumpUI() end, 110, "btn_close_drawer", "primary"),
        }, 560)
        overlay:SetStyle({ position = "absolute", left = 0, top = 0, right = 0, bottom = 0, pointerEvents = "auto" })
        rootChildren[#rootChildren + 1] = overlay
    end

    return UI.Panel{
        width = "100%", height = "100%",
        pointerEvents = "box-none",
        children = rootChildren,
    }
end

-- ===== 3. STAGE SUMMARY (4 BONUSES) =====
function HUD:BuildSummary()
    local s = self.session
    local sum = s.lastSummary or {}
    local bon = sum.bonuses or {}
    local body = {
        T.Label(string.format("耗时 %.1f 秒  |  点击 %d 次 (3BV = %d)", sum.timer or 0, sum.clicks or 0, sum.bbv or 1), 13, T.C.muted),
        T.Row({ T.Badge("效率 +" .. (bon.efficiency or 0) .. "G", (bon.efficiency or 0) > 0 and T.C.jade or T.C.muted),
                T.Badge("速度 +" .. (bon.speed or 0) .. "G", (bon.speed or 0) > 0 and T.C.jade or T.C.muted),
                T.Badge("无伤 +" .. (bon.no_damage or 0) .. "G", (bon.no_damage or 0) > 0 and T.C.gold or T.C.muted),
                T.Badge("无旗 +" .. (bon.no_flags or 0) .. "G", (bon.no_flags or 0) > 0 and T.C.gold or T.C.muted) },
            { width = "100%", gap = 6, flexWrap = "wrap" }),
    }
    if sum.roomType == "challenge" then
        body[#body + 1] = T.Label(bon.challengePassed
            and ("挑战成功！托管金币 +" .. tostring(bon.escrowed or 0) .. "G 已全额入账，并解锁遗物三选一！")
            or "挑战失败：托管金币已没收。", 13, bon.challengePassed and T.C.gold or T.C.red)
    end
    if sum.bonusRelic then
        body[#body + 1] = T.Label("额外战利品遗物：" .. sum.bonusRelic.name .. " — " .. sum.bonusRelic.desc, 13, T.C.jade)
    end
    if sum.angelSpawned then
        body[#body + 1] = T.Label("无伤无咒破关！守卫室旁显现【天使恩典】房间！", 13, T.C.blue)
    end
    body[#body + 1] = T.Label("本房结算奖励共 +" .. tostring(bon.total or 0) .. " 金币（当前总金币：" .. tostring(s.gold) .. "）", 15, T.C.gold)

    return self:ModalShell(sum.isBoss and "守卫击破！" or "房间清空！", "4 项评价奖励结算", body, {
        T.Button(sum.isFinalBoss and "领取深渊桂冠" or "继续冒险", function()
            s:PushSfx("ui_click")
            s:ContinueFromSummary()
        end, 160, "btn_summary_next", "primary"),
    }, 560)
end

-- ===== 4. SHOP & BLOODSHOP =====
function HUD:BuildShop()
    local s = self.session
    local inv = s.shopInventory or { relics = {}, consumables = {} }
    local body = {}

    if inv.artifact then
        local sl = inv.artifact
        local price = s:DiscountedPrice(sl.basePrice)
        body[#body + 1] = T.Panel({
            T.Row({
                UI.Panel{ flexGrow = 1, flexBasis = 0, children = {
                    T.Label("[神器] " .. sl.item.name, 14, T.C.gold),
                    T.Label(sl.item.desc, 12, T.C.muted),
                } },
                T.Button(sl.sold and "已售" or (price .. "G 购买"), function()
                    local ok, err = s:BuyShopSlot("artifact", 1)
                    if not ok and err then s:Toast(err, T.C.red) end
                end, 102, "btn_buy_art", sl.sold and "default" or "primary"),
            }, { width = "100%", gap = 8 }),
        }, { padding = 10, borderColor = T.C.gold })
    else
        body[#body + 1] = T.Label("神器货架未解锁（购买「神器货架券」可开启）。", 12, T.C.muted)
    end

    body[#body + 1] = T.Label("遗物货架：", 13, T.C.gold)
    for i, sl in ipairs(inv.relics or {}) do
        local price = s:DiscountedPrice(sl.basePrice)
        local rInfo = Items.RARITY[sl.item.rarity] or Items.RARITY.common
        local title = sl.mystery and "??? 神秘半价遗物" or ("[" .. rInfo.name .. "] " .. sl.item.name)
        local desc = sl.mystery and "买下后揭晓神秘遗物效果（享 5 折特惠！）" or sl.item.desc
        body[#body + 1] = T.Panel({
            T.Row({
                UI.Panel{ flexGrow = 1, flexBasis = 0, children = {
                    T.Label(title, 14, sl.mystery and T.C.gold or rInfo.color),
                    T.Label(desc, 12, T.C.muted),
                } },
                T.Button(sl.sold and "已售" or (price .. "G"), function()
                    local ok, err = s:BuyShopSlot("relics", i)
                    if not ok and err then s:Toast(err, T.C.red) end
                end, 88, "btn_buy_rel_" .. i, sl.sold and "default" or "primary"),
            }, { width = "100%", gap = 8 }),
        }, { padding = 9 })
    end

    body[#body + 1] = T.Label("消耗品货架：", 13, T.C.jade)
    for i, sl in ipairs(inv.consumables or {}) do
        local price = s:DiscountedPrice(sl.basePrice)
        body[#body + 1] = T.Panel({
            T.Row({
                UI.Panel{ flexGrow = 1, flexBasis = 0, children = {
                    T.Label(sl.item.name, 14, T.C.paper),
                    T.Label(sl.item.desc, 12, T.C.muted),
                } },
                T.Button(sl.sold and "已售" or (price .. "G"), function()
                    local ok, err = s:BuyShopSlot("consumables", i)
                    if not ok and err then s:Toast(err, T.C.red) end
                end, 88, "btn_buy_cons_" .. i),
            }, { width = "100%", gap = 8 }),
        }, { padding = 8 })
    end

    if #s.relics > 0 then
        body[#body + 1] = T.Label("出售已有遗物（返还 50% 金币）：", 12, T.C.muted)
        local sellBtns = {}
        for _, rid in ipairs(s.relics) do
            local rel = Items.RelicById[rid]
            if rel then
                sellBtns[#sellBtns + 1] = T.Button("卖 " .. rel.name, function() s:SellRelic(rid) end, 118)
            end
        end
        body[#body + 1] = T.Row(sellBtns, { width = "100%", gap = 6, flexWrap = "wrap" })
    end

    local rCost = s:ShopRerollCost()
    local rerollLbl = rCost == nil and "刷新已满" or (rCost == 0 and "免费刷新" or ("刷新 (" .. rCost .. "G)"))
    local footer = {
        T.Button(rerollLbl, function()
            local ok, err = s:RerollShop()
            if not ok and err then s:Toast(err, T.C.red) end
        end, 130, "btn_reroll"),
    }
    if s.artifact == "devils_dice" and s.artifactCharge >= s:ArtifactMaxCharge() then
        footer[#footer + 1] = T.Button("骰子免费刷", function() s:ActivateArtifact() end, 122, "btn_dice_shop", "primary")
    end
    footer[#footer + 1] = T.Button("返回地图", function()
        s.state = "map" s:PushSfx("ui_click") s:BumpUI()
    end, 112, "btn_shop_back", "primary")

    return self:ModalShell("暗影商店", "金币：" .. s.gold .. "G | 折扣：" .. s.hooks:ApplyFilter("ShopDiscountPct", 0, {}) .. "%", body, footer, 640)
end

function HUD:BuildBloodShop()
    local s = self.session
    local inv = s.bloodShopInventory or {}
    local body = {
        T.Label("以鲜血换取力量（消耗红心，不可致命献祭）。当前红心：" .. s.hearts .. "/" .. s.maxHearts, 13, T.C.red),
    }
    for i, sl in ipairs(inv) do
        body[#body + 1] = T.Panel({
            T.Row({
                UI.Panel{ flexGrow = 1, flexBasis = 0, children = {
                    T.Label((sl.kind == "artifact" and "[神器] " or "[遗物] ") .. sl.item.name, 14, T.C.paper),
                    T.Label(sl.item.desc, 12, T.C.muted),
                } },
                T.Button(sl.sold and "已签" or ("-" .. sl.heartCost .. "红心"), function()
                    local ok, err = s:BuyBloodShopSlot(i)
                    if not ok and err then s:Toast(err, T.C.red) end
                end, 102, "btn_blood_" .. i, sl.sold and "default" or "primary"),
            }, { width = "100%", gap = 8 }),
        }, { padding = 10, borderColor = T.C.red })
    end
    return self:ModalShell("血之契约店", "鲜血是最诚实的筹码", body, {
        T.Button("返回地图", function() s.state = "map" s:BumpUI() end, 120, "btn_back", "primary"),
    }, 580)
end

-- ===== 5. ALTAR / BONFIRE / BLACKSMITH / VAULT / CHEST / ANGEL =====
function HUD:BuildAltar()
    local s = self.session
    local r = s.activeRoom or { altarUses = 0 }
    local uses = r.altarUses or 0
    local nextCost = uses + 1
    local desc = uses < 2 and ("献祭 " .. nextCost .. " 颗心，开启高稀有度【遗物三选一】。")
        or (uses == 2 and "最终三阶献祭（3 颗心）：减少本层守卫诅咒并净化 1 项诅咒！" or "祭坛力量已耗尽。")
    local body = {
        T.Label("当前总心数：" .. s:HeartsSum() .. "（" .. heartsSummaryText(s) .. "）", 13, T.C.paper),
        T.Label("献祭进度：" .. uses .. " / 3 阶", 14, { 182, 134, 248, 255 }),
        T.Label(desc, 13, T.C.muted),
    }
    local footer = {}
    if uses < 3 then
        footer[#footer + 1] = T.Button("血祭 (-" .. nextCost .. " 心)", function()
            local ok, err = s:AltarSacrifice()
            if not ok and err then s:Toast(err, T.C.red) end
        end, 146, "btn_altar_use", "primary")
    end
    footer[#footer + 1] = T.Button("返回地图", function() s.state = "map" s:BumpUI() end, 112, "btn_back")
    return self:ModalShell("暗影祭坛", "越深的痛楚，越强的恩赐", body, footer, 540)
end

function HUD:BuildBonfire()
    local s = self.session
    local r = s.activeRoom or {}
    local used = r.bonfireUsed == true
    local body = {
        T.Label(used and "余烬尚温，本层篝火已使用完毕。" or "在微弱的火光旁休整，任选 1 项免费祝福：", 13, T.C.paper),
    }
    if not used then
        body[#body + 1] = T.Button("休整回复（回满红心；若满则上限 +1）", function() s:BonfireAction("heal") end, "100%", "btn_bf_heal", "primary")
        body[#body + 1] = T.Button("冥想充能（神器充能 +1）", function() s:BonfireAction("charge") end, "100%", "btn_bf_charge")
        if #s.relics > 0 then
            body[#body + 1] = T.Label("或投入火中熔毁 1 件遗物（配合「碎器重锤」获巨额属性）：", 12, T.C.muted)
            local btns = {}
            for _, rid in ipairs(s.relics) do
                local rel = Items.RelicById[rid]
                if rel then btns[#btns + 1] = T.Button("熔毁 " .. rel.name, function() s:BonfireAction("break", rid) end, 132) end
            end
            body[#body + 1] = T.Row(btns, { width = "100%", gap = 6, flexWrap = "wrap" })
        end
    end
    return self:ModalShell("地牢篝火", "黑暗中的片刻喘息", body, {
        T.Button("返回地图", function() s.state = "map" s:BumpUI() end, 120, "btn_back", "primary"),
    }, 560)
end

function HUD:BuildBlacksmith()
    local s = self.session
    local r = s.activeRoom or {}
    local used = r.blacksmithUsed == true
    local cost = s:BlacksmithRepairCost()
    local body = {
        T.Label("当前金币：" .. s.gold .. "G | 破损护盾：" .. s.brokenShields, 13, T.C.paper),
    }
    if not used then
        if s.brokenShields > 0 then
            body[#body + 1] = T.Button("锻造修复 1 层破损护盾 (" .. cost .. "G)", function()
                local ok, err = s:BlacksmithAction("repair")
                if not ok and err then s:Toast(err, T.C.red) end
            end, "100%", "btn_bs_repair", "primary")
        else
            body[#body + 1] = T.Label("暂无破损护盾需要修复。", 12, T.C.muted)
        end
        if #s.relics > 0 then
            body[#body + 1] = T.Label("或重锤砸碎 1 件遗物（+12G，持碎器重锤触发共振）：", 12, T.C.muted)
            local btns = {}
            for _, rid in ipairs(s.relics) do
                local rel = Items.RelicById[rid]
                if rel then btns[#btns + 1] = T.Button("砸碎 " .. rel.name, function() s:BlacksmithAction("break", rid) end, 132) end
            end
            body[#body + 1] = T.Row(btns, { width = "100%", gap = 6, flexWrap = "wrap" })
        end
    else
        body[#body + 1] = T.Label("铁匠炉火已息。", 13, T.C.muted)
    end
    return self:ModalShell("深渊铁匠铺", "锻铁与碎器之所", body, {
        T.Button("返回地图", function() s.state = "map" s:BumpUI() end, 120, "btn_back", "primary"),
    }, 560)
end

function HUD:BuildVault()
    local s = self.session
    local r = s.activeRoom or {}
    local need = s.hooks:ApplyFilter("VaultKeyCost", 2, {})
    local body = {
        T.Label("沉重的黄金大门紧锁着深渊珍宝。", 13, T.C.paper),
        T.Label("开启需求：" .. need .. " 把钥匙（当前持有：" .. s.keys .. "）", 14, s.keys >= need and T.C.gold or T.C.red),
        T.Label("奖励：+20 金币 + 史诗/传说遗物三选一！", 13, T.C.jade),
    }
    local footer = {}
    if not r.vaultOpened then
        footer[#footer + 1] = T.Button("开启金库 (-" .. need .. " 钥)", function()
            local ok, err = s:OpenVault()
            if not ok and err then s:Toast(err, T.C.red) end
        end, 150, "btn_vault_open", "primary")
    end
    footer[#footer + 1] = T.Button("返回地图", function() s.state = "map" s:BumpUI() end, 112, "btn_back")
    return self:ModalShell("深渊金库", "高阶藏宝密室", body, footer, 520)
end

function HUD:BuildChest()
    local s = self.session
    local res = s.chestResult or {}
    local body = {}
    if res.mimic then
        body[#body + 1] = T.Label("警告：这是一只拟态怪宝箱！你承受了 1 点伤害后撬开了它。", 13, T.C.red)
    end
    if res.item then
        body[#body + 1] = T.Label("获得战利品：" .. res.item.name, 16, T.C.gold)
        body[#body + 1] = T.Label(res.item.desc, 13, T.C.paper)
    end
    return self:ModalShell("地牢宝箱", "战利品已收入囊中", body, {
        T.Button("返回地图", function() s.state = "map" s:BumpUI() end, 120, "btn_back", "primary"),
    }, 500)
end

function HUD:BuildAngel()
    local s = self.session
    local r = s.activeRoom or {}
    local body = {
        T.Label("洁白羽翼拂去深渊尘埃——嘉奖你在本层无伤无咒击败守卫！", 14, T.C.blue),
        T.Label(r.angelClaimed and "你已接受天使恩典。" or "免费自选 1 件史诗或传说级遗物！", 13, T.C.paper),
    }
    local footer = {}
    if not r.angelClaimed then
        footer[#footer + 1] = T.Button("接受天使恩典", function() s:ClaimAngelGrace() end, 150, "btn_angel_claim", "primary")
    end
    footer[#footer + 1] = T.Button("返回地图", function() s.state = "map" s:BumpUI() end, 112, "btn_back")
    return self:ModalShell("天使恩典", "隐藏圣域", body, footer, 520)
end

-- ===== 6. RELIC / ARTIFACT 3-PICK =====
function HUD:BuildPick()
    local s = self.session
    local isArt = (s.state == "artifact_pick")
    local choices = s.pickChoices or {}
    local body = {}
    for i, item in ipairs(choices) do
        local rInfo = (not isArt) and (Items.RARITY[item.rarity] or Items.RARITY.common) or nil
        body[#body + 1] = T.Panel({
            T.Row({
                UI.Panel{ flexGrow = 1, flexBasis = 0, children = {
                    T.Label((rInfo and ("[" .. rInfo.name .. "] ") or "[神器] ") .. item.name, 15, rInfo and rInfo.color or T.C.gold),
                    T.Label(item.desc, 12, T.C.paper),
                } },
                T.Button("选择", function()
                    if isArt then s:ChooseArtifactPick(i) else s:ChooseRelicPick(i) end
                end, 86, "btn_pick_" .. i, "primary"),
            }, { width = "100%", gap = 8 }),
        }, { padding = 10, borderColor = rInfo and rInfo.color or T.C.gold })
    end
    local footer = {}
    if not isArt then
        footer[#footer + 1] = T.Button("跳过 (+6G)", function() s:SkipRelicPick() end, 124, "btn_pick_skip")
    end
    return self:ModalShell(isArt and "选择新神器" or "选择一件遗物", "三选一构筑强化", body, footer, 580)
end

-- ===== 7. COLLECTION + TROPHY (-3..+3) WEIGHT TUNER =====
function HUD:BuildCollection()
    local s = self.session
    local avail = math.max(0, (s.profile.trophies or 0) - s:SpentTrophies())
    local body = {
        T.Label("可用奖杯：" .. avail .. " / " .. tostring(s.profile.trophies or 0) .. "  |  通过 -3..+3 微调每件遗物的出现权重！", 13, T.C.gold),
    }
    for _, rel in ipairs(Items.Relics) do
        local rInfo = Items.RARITY[rel.rarity] or Items.RARITY.common
        local w = (s.profile.trophyWeights and s.profile.trophyWeights[rel.id]) or 0
        local disc = s.profile.discovered and s.profile.discovered[rel.id]
        body[#body + 1] = T.Panel({
            T.Row({
                UI.Panel{ flexGrow = 1, flexBasis = 0, children = {
                    T.Label((disc and "★ " or "○ ") .. "[" .. rInfo.name .. "] " .. rel.name .. "  (权重 " .. (w > 0 and ("+" .. w) or tostring(w)) .. ")", 13, rInfo.color),
                    T.Label(rel.desc, 11, T.C.muted),
                } },
                T.Button("-", function()
                    local ok, msg = s:AdjustTrophyWeight(rel.id, -1)
                    if not ok then s:Toast(msg, T.C.red) end
                end, 40),
                T.Button("+", function()
                    local ok, msg = s:AdjustTrophyWeight(rel.id, 1)
                    if not ok then s:Toast(msg, T.C.red) end
                end, 40),
            }, { width = "100%", gap = 6 }),
        }, { padding = 8 })
    end
    return self:ModalShell("遗物图鉴与奖杯调优", "共 " .. #Items.Relics .. " 件遗物 · 35 消耗品 · 7 神器 · 7 祝福", body, {
        T.Button("返回", function() s.state = s.prevState or "title" s:BumpUI() end, 120, "btn_back", "primary"),
    }, 640)
end

-- ===== 8. 29 ACHIEVEMENTS =====
function HUD:BuildAchievements()
    local s = self.session
    local unlocked = 0
    for _, a in ipairs(Items.Achievements) do
        if s.profile.achievements[a.id] then unlocked = unlocked + 1 end
    end
    local body = {
        T.Label(string.format("已达成：%d / %d 项成就  |  最高分：%d  |  累计通关：%d 次",
            unlocked, #Items.Achievements, s.profile.stats.bestScore or 0, s.profile.stats.runSuccess or 0), 13, T.C.gold),
    }
    for _, ach in ipairs(Items.Achievements) do
        local done = s.profile.achievements[ach.id] == true
        body[#body + 1] = T.Panel({
            T.Label((done and "✓ " or "□ ") .. ach.name, 13, done and T.C.jade or T.C.paper),
            T.Label(ach.desc, 11, T.C.muted),
        }, { padding = 8, borderColor = done and T.C.jade or T.C.line })
    end
    return self:ModalShell("暗影成就榜", "探索里程碑与职业解锁条件", body, {
        T.Button("返回", function() s.state = s.prevState or "title" s:BumpUI() end, 120, "btn_back", "primary"),
    }, 600)
end

-- ===== 9. INTERACTIVE TUTORIAL =====
function HUD:BuildTutorial()
    local s = self.session
    local pages = {
        { t = "1/4 · 零猜解扫雷与手机手势", b = "每个房间都是经逻辑求解器校验的【零猜解】扫雷棋盘，首次点击必定安全！\n\n• 轻点翻开 / 和弦：点已翻开且周围旗数=数字的格子一键和弦掀开！\n• 长按 0.3 秒直接插旗：无需切换模式，按住出现光环即刻震动插旗（滑出格子可防误触取消）！\n• 单指拖拽平移大棋盘，双指捏合或点击底部【缩放/居中】自由调整视角。" },
        { t = "2/4 · 4 项评价与挑战托管", b = "每清空一个房间按 4 项评价发放额外金币：\n• 效率 (1~3G)：控制总点击数接近 3BV。\n• 速度 (1~3G)：限时内快速破阵。\n• 无伤 (3G)：全程不损血。\n• 无旗 (3G)：全程不插旗。\n\n挑战房中的金币格会先托管，达成对应条件后连同遗物三选一一并兑现！" },
        { t = "3/4 · 多心伤害链与特殊房间", b = "踩雷会按固定顺序抵伤：\n护盾 → 暗影心(碎裂中咒) → 黄金心(碎裂扣金) → 蓝魂心 → 红心。\n\n探索地牢地图的商店、血之契约店、暗影祭坛、篝火、铁匠铺、地窖、金库与宝箱，构筑强力遗物与神器连招！" },
        { t = "4/4 · 4 层深渊与奖杯调优", b = "击败第 4 层【深渊核心】守卫即可凯旋并赢得奖杯！通关后还可继续挑战【无尽模式 Floor 5+】。\n\n使用奖杯可在图鉴中对任意遗物微调 -3..+3 出现权重，定制你的专属卡池！" },
    }
    local idx = math.max(1, math.min(#pages, s.tutorialStep or 1))
    local p = pages[idx]
    local footer = {}
    if idx > 1 then
        footer[#footer + 1] = T.Button("上一页", function() s.tutorialStep = idx - 1 s:BumpUI() end, 100)
    end
    if idx < #pages then
        footer[#footer + 1] = T.Button("下一页", function() s.tutorialStep = idx + 1 s:BumpUI() end, 100, "btn_tut_next", "primary")
    else
        footer[#footer + 1] = T.Button("开始冒险！", function() s:StartRun(s.selectedClass) end, 130, "btn_tut_go", "primary")
    end
    footer[#footer + 1] = T.Button("返回标题", function() s.state = "title" s:BumpUI() end, 100)
    return self:ModalShell("新手指南 · " .. p.t, "20 秒上手《暗影扫雷者》", {
        T.Label(p.b, 14, T.C.paper),
    }, footer, 560)
end

-- ===== 10. PAUSE / WIN / DEAD =====
function HUD:BuildPause()
    local s = self.session
    return self:ModalShell("冒险暂停", "当前进度已自动保存，可随时继续", {
        T.Button("继续冒险", function() s.state = s.prevState or "map" s:BumpUI() end, "100%", "btn_unpause", "primary"),
        T.Button(s.soundMuted and "开启音效 (M)" or "静音音效 (M)", function() s.soundMuted = not s.soundMuted s:BumpUI() end, "100%"),
        T.Button("查看图鉴", function() s.state = "collection" s:BumpUI() end, "100%"),
        T.Button("保存并返回标题", function() s:SaveMidRun() s.state = "title" s:BumpUI() end, "100%"),
    }, {}, 440)
end

function HUD:BuildEndScreen(victory)
    local s = self.session
    local score = s:ComputeScore()
    local body = {
        T.Label(victory and "深渊核心在你的智慧下彻底崩解！获得 +1 深渊奖杯！" or "你在暗影地牢中力竭倒下，但经验与成就已永久铭刻。", 14, victory and T.C.gold or T.C.red),
        T.Row({
            T.Badge("抵达层数：" .. s.floor, T.C.blue),
            T.Badge("清空房间：" .. s.stagesDone, T.C.jade),
            T.Badge("剩余金币：" .. s.gold, T.C.gold),
            T.Badge("总分：" .. score, T.C.paper),
        }, { width = "100%", gap = 6, flexWrap = "wrap" }),
    }
    local footer = {}
    if victory then
        footer[#footer + 1] = T.Button("挑战无尽模式 (第 5 层+)", function()
            s:DescendNextFloor()
        end, 196, "btn_endless", "primary")
    end
    footer[#footer + 1] = T.Button("再来一局", function() s:StartRun(s.selectedClass) end, 120, "btn_retry", victory and "default" or "primary")
    footer[#footer + 1] = T.Button("返回标题", function() s.state = "title" s:BumpUI() end, 110, "btn_title")
    return self:ModalShell(victory and "深渊凯旋 · VICTORY" or "冒险终结 · DEFEAT", "最终战报", body, footer, 560)
end

function HUD:Rebuild()
    local s = self.session
    local st = s.state
    self.topBar = nil
    self.bottomBar = nil
    local widget
    if st == "title" then widget = self:BuildTitle()
    elseif st == "map" or st == "board" then widget = self:BuildPlayHUD()
    elseif st == "summary" then widget = self:BuildSummary()
    elseif st == "shop" then widget = self:BuildShop()
    elseif st == "bloodshop" then widget = self:BuildBloodShop()
    elseif st == "altar" then widget = self:BuildAltar()
    elseif st == "bonfire" then widget = self:BuildBonfire()
    elseif st == "blacksmith" then widget = self:BuildBlacksmith()
    elseif st == "vault" then widget = self:BuildVault()
    elseif st == "chest" then widget = self:BuildChest()
    elseif st == "angel" then widget = self:BuildAngel()
    elseif st == "relic_pick" or st == "artifact_pick" then widget = self:BuildPick()
    elseif st == "collection" then widget = self:BuildCollection()
    elseif st == "achievements" then widget = self:BuildAchievements()
    elseif st == "tutorial" then widget = self:BuildTutorial()
    elseif st == "paused" then widget = self:BuildPause()
    elseif st == "win" then widget = self:BuildEndScreen(true)
    elseif st == "dead" then widget = self:BuildEndScreen(false)
    else widget = self:BuildTitle()
    end

    T.ApplyMenuTypography(widget)
    local isOverlayPlay = (st == "map" or st == "board") and (not self.relicDrawerOpen)
    local root = UI.Panel{
        width = "100%", height = "100%",
        pointerEvents = isOverlayPlay and "box-none" or "auto",
        children = {
            UI.SafeAreaView{
                width = "100%", height = "100%",
                nativeMenuInset = true,
                pointerEvents = isOverlayPlay and "box-none" or "auto",
                children = { widget },
            },
        },
    }
    self.root = root
    UI.SetRoot(root, true)
    if type(UI.Layout) == "function" then pcall(UI.Layout) end
    View.SetSafeBounds(self:GetPlayBounds())
    self.lastKey = st .. ":" .. tostring(self.relicDrawerOpen)
    self.lastRev = s.uiRevision or 0
    local vw, vh = View.GetViewport()
    self.lastW, self.lastH = vw, vh
end

function HUD:Update()
    local s = self.session
    local vw, vh = View.GetViewport()
    local key = s.state .. ":" .. tostring(self.relicDrawerOpen)
    if key ~= self.lastKey or (s.uiRevision or 0) ~= self.lastRev or vw ~= self.lastW or vh ~= self.lastH then
        self:Rebuild()
        return
    end
    -- Fast in-place label refresh during active board play (no widget rebuild needed!)
    if s.state == "board" and s.board and self.liveLabels.mines then
        local b = s.board
        local blinded = b:HasCurse("blinding_seal") and (not s:HasRelic("lantern_eye"))
        self.liveLabels.mines:SetStyle({ text = blinded and "雷 ??" or ("雷 " .. b:RemainingMinesEstimate()) })
        self.liveLabels.clicks:SetStyle({ text = blinded and "击 ??" or ("击 " .. b.clicks) })
        self.liveLabels.timer:SetStyle({ text = blinded and "时 ??" or string.format("时 %ds", math.floor(b.timer)) })
    end
end

return HUD

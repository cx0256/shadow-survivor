-- Complete Run & Profile State Machine for Shadow Sweeper (Minato / RogueSweeper Architecture).
-- Handles multi-heart damage chain, all 11 room types, 7 artifacts, 35 consumables, 39 relics,
-- 6 curses, 7 blessings, 29 achievements, Trophy (-3..+3) weight tuning, and mid-run save/resume.
local RNG = require "SweeperRNG"
local Items = require "SweeperItems"
local Map = require "SweeperMap"
local Board = require "SweeperBoard"

local Session = {}
Session.__index = Session

local REROLL_COSTS = { 10, 15, 20, 25, 30 }

local function defaultProfile(raw)
    raw = type(raw) == "table" and raw or {}
    local stats = type(raw.stats) == "table" and raw.stats or {}
    local p = {
        version = 4,
        runs = tonumber(raw.runs) or 0,
        trophies = tonumber(raw.trophies) or 0,
        trophyWeights = type(raw.trophyWeights) == "table" and raw.trophyWeights or {},
        achievements = type(raw.achievements) == "table" and raw.achievements or {},
        discovered = type(raw.discovered) == "table" and raw.discovered or {},
        savedRun = type(raw.savedRun) == "table" and raw.savedRun or nil,
        stats = {
            runSuccess = tonumber(stats.runSuccess) or 0,
            totalStagesDone = tonumber(stats.totalStagesDone) or 0,
            maxFloorReached = tonumber(stats.maxFloorReached) or 1,
            maxShopRerolls = tonumber(stats.maxShopRerolls) or 0,
            maxShieldsGained = tonumber(stats.maxShieldsGained) or 0,
            maxBlueHeartsHeld = tonumber(stats.maxBlueHeartsHeld) or 0,
            totalBlackHeartsBroken = tonumber(stats.totalBlackHeartsBroken) or 0,
            maxGoldHeld = tonumber(stats.maxGoldHeld) or 0,
            maxRelicsHeld = tonumber(stats.maxRelicsHeld) or 0,
            noDamageStages = tonumber(stats.noDamageStages) or 0,
            noFlagStages = tonumber(stats.noFlagStages) or 0,
            quadBonuses = tonumber(stats.quadBonuses) or 0,
            challengesWon = tonumber(stats.challengesWon) or 0,
            artifactsUsed = tonumber(stats.artifactsUsed) or 0,
            altarFullPurges = tonumber(stats.altarFullPurges) or 0,
            cryptsCleared = tonumber(stats.cryptsCleared) or 0,
            vaultsOpened = tonumber(stats.vaultsOpened) or 0,
            mimicsSurvived = tonumber(stats.mimicsSurvived) or 0,
            angelsVisited = tonumber(stats.angelsVisited) or 0,
            ferrymanSaves = tonumber(stats.ferrymanSaves) or 0,
            eggsHatched = tonumber(stats.eggsHatched) or 0,
            cursedStagesWon = tonumber(stats.cursedStagesWon) or 0,
            bestScore = tonumber(stats.bestScore) or 0,
        },
    }
    return p
end

function Session.New(savedProfile)
    local profile = defaultProfile(savedProfile)
    local s = setmetatable({
        profile = profile,
        save = profile, -- alias for compatibility with ProgressSave / CloudSync
        saveDirty = false,
        state = "title", -- title|map|board|summary|shop|bloodshop|altar|bonfire|blacksmith|vault|chest|angel|relic_pick|artifact_pick|collection|achievements|tutorial|paused|win|dead
        prevState = "map",
        selectedClass = "oracle",
        customSeed = "",
        seed = 0,
        rng = RNG.New(os.time()),
        time = 0,
        runTime = 0,
        soundMuted = false,
        flagMode = false, -- mobile/desktop quick toggle: false = Reveal/Chord, true = Flag
        trauma = 0,
        flashAlpha = 0,
        flashColor = { 235, 77, 85 },
        sfx = {},
        toasts = {},
        popups = {}, -- { x, y, text, color, life, maxLife }
        -- Run state
        classId = "oracle",
        trait = nil,
        floor = 1,
        effectiveFloor = 1,
        endless = false,
        hearts = 3,
        maxHearts = 3,
        blueHearts = 0,
        goldHearts = 0,
        blackHearts = 0,
        shields = 0,
        maxShields = 0,
        brokenShields = 0,
        gold = 0,
        keys = 0,
        luck = 0,
        artifact = "crystal_ball",
        artifactCharge = 2,
        relics = {},
        blessings = {}, -- { [id] = { count = N, progress = M } }
        curses = {},    -- { [id] = stacks }
        floorCurseReduction = 0,
        floorRadar = false,
        floorDamageTaken = 0,
        floorCursesGained = 0,
        visitedBloodShop = false,
        pendingDefuses = 0,
        pendingForesight = 0,
        -- Shop state
        shopArtifactUnlocked = false,
        shopRelicSlots = 2,
        shopConsumableSlots = 3,
        discountStacks = 0,
        freeRerolls = 0,
        shopPurchases = 0,
        shopRerollsRun = 0,
        shopRerollsFloor = 0,
        shopInventory = nil,
        bloodShopInventory = nil,
        -- Run stats
        stagesDone = 0,
        totalBonusCount = 0,
        shieldsGainedRun = 0,
        minesClearedCounter = 0,
        stageKevlarUsed = false,
        stageFlagsUsed = 0,
        -- Active entities
        map = nil,
        activeRoom = nil,
        board = nil,
        lastSummary = nil,
        pickChoices = nil,
        pickContext = nil,
        chestResult = nil,
        tutorialStep = 1,
        unlockAll = false,
        uiRevision = 1,
    }, Session)

    s.hooks = Items.CreateHooks(s)
    return s
end

function Session:BumpUI()
    self.uiRevision = (self.uiRevision or 0) + 1
end

function Session:PushSfx(kind, haptic)
    self.sfx[#self.sfx + 1] = { kind = kind, haptic = haptic }
end

function Session:Toast(msg, color)
    self.toasts[#self.toasts + 1] = { text = tostring(msg), color = color or { 236, 192, 98, 255 }, life = 2.6 }
    if #self.toasts > 4 then table.remove(self.toasts, 1) end
    self:BumpUI()
end

function Session:AddPopup(cellX, cellY, text, color)
    self.popups[#self.popups + 1] = {
        cx = cellX, cy = cellY, text = tostring(text),
        color = color or { 248, 202, 92, 255 }, life = 1.0, maxLife = 1.0,
    }
end

function Session:MarkDiscovered(id)
    if id and not self.profile.discovered[id] then
        self.profile.discovered[id] = true
        self.saveDirty = true
    end
end

function Session:IsClassUnlocked(classId)
    if self.unlockAll then return true end
    local cls = Items.ClassById[classId]
    if not cls then return false end
    return cls.isUnlocked(self.profile.stats)
end

function Session:HasRelic(id)
    for _, r in ipairs(self.relics) do
        if r == id then return true end
    end
    return false
end

function Session:HasBlessing(id)
    return self.blessings[id] ~= nil
end

function Session:HeartsSum()
    return self.hearts + self.blueHearts + self.goldHearts + self.blackHearts
end

function Session:ArtifactMaxCharge()
    local art = Items.Artifacts[self.artifact]
    local base = art and art.maxCharge or 2
    return self.hooks:ApplyFilter("ArtifactMaxCharge", base, {})
end

function Session:TotalActiveCurses()
    local c = 0
    for _, stacks in pairs(self.curses) do
        if stacks and stacks > 0 then c = c + stacks end
    end
    return c
end

function Session:CheckAchievements()
    local stats = self.profile.stats
    local newly = 0
    for _, ach in ipairs(Items.Achievements) do
        if not self.profile.achievements[ach.id] and ach.check(stats) then
            self.profile.achievements[ach.id] = true
            self.saveDirty = true
            newly = newly + 1
            self:Toast("解锁成就 · " .. ach.name, { 248, 202, 92, 255 })
        end
    end
    return newly
end

function Session:SyncPeakStats()
    local st = self.profile.stats
    if self.gold > st.maxGoldHeld then st.maxGoldHeld = self.gold end
    if #self.relics > st.maxRelicsHeld then st.maxRelicsHeld = #self.relics end
    if self.blueHearts > st.maxBlueHeartsHeld then st.maxBlueHeartsHeld = self.blueHearts end
    if self.shieldsGainedRun > st.maxShieldsGained then st.maxShieldsGained = self.shieldsGainedRun end
    if self.shopRerollsRun > st.maxShopRerolls then st.maxShopRerolls = self.shopRerollsRun end
    if self.floor > st.maxFloorReached then st.maxFloorReached = self.floor end
    self:CheckAchievements()
end

-- Adjust Trophy preference weight (-3..+3) for a relic in Collection
function Session:AdjustTrophyWeight(relicId, delta)
    if not Items.RelicById[relicId] then return false, "未知遗物" end
    local tw = self.profile.trophyWeights
    local cur = tw[relicId] or 0
    local nextVal = math.max(-3, math.min(3, cur + delta))
    if nextVal == cur then return false, "已达调优极限 (-3..+3)" end

    -- Count currently spent trophies
    local spent = 0
    for _, v in pairs(tw) do spent = spent + math.abs(v) end
    local newSpent = spent - math.abs(cur) + math.abs(nextVal)
    if newSpent > self.profile.trophies then
        return false, "奖杯不足（通关获得更多奖杯）"
    end
    tw[relicId] = nextVal == 0 and nil or nextVal
    self.saveDirty = true
    self:BumpUI()
    return true, "权重已更新"
end

function Session:SpentTrophies()
    local spent = 0
    for _, v in pairs(self.profile.trophyWeights or {}) do
        spent = spent + math.abs(v)
    end
    return spent
end

-- Grant a Relic and execute its on-acquire hooks
function Session:AddRelic(relicId)
    local rel = Items.RelicById[relicId]
    if not rel then return false end
    if self:HasRelic(relicId) then
        self.gold = self.gold + 10
        self:Toast("已有「" .. rel.name .. "」，转化为 +10 金币")
        return true
    end
    self.relics[#self.relics + 1] = relicId
    self:MarkDiscovered(relicId)
    -- On-acquire triggers
    if relicId == "gold_tooth" then
        self.goldHearts = self.goldHearts + 1
    elseif relicId == "iron_bulwark" then
        self.maxShields = self.maxShields + 1
        self.shields = self.shields + 1
        self.shieldsGainedRun = self.shieldsGainedRun + 1
    elseif relicId == "phoenix_ash" then
        self:AddBlessing("ferrymans_coin")
    elseif relicId == "vault_pass" then
        self.keys = self.keys + 1
    elseif relicId == "foresight_amulet" then
        self.pendingForesight = self.pendingForesight + 2
    end
    self:PushSfx("pickup", "light")
    self:SyncPeakStats()
    self:BumpUI()
    return true
end

function Session:RemoveRelic(relicId)
    for i, id in ipairs(self.relics) do
        if id == relicId then
            table.remove(self.relics, i)
            self:BumpUI()
            return true
        end
    end
    return false
end

function Session:AddBlessing(id)
    if not Items.Blessings[id] then return false end
    if id == "egg" then
        self.blessings[id] = { roomsLeft = 3 }
    elseif id == "debt" then
        self.blessings[id] = { roomsLeft = 4 }
    elseif id == "soul_bloom" then
        self.blessings[id] = { progress = 0 }
    else
        self.blessings[id] = { active = true }
    end
    if id == "ggez" and self.board then
        self.board:ClearMadness()
    end
    self:MarkDiscovered("blessing_" .. id)
    self:BumpUI()
    return true
end

function Session:AddCurse(curseId)
    if not curseId then
        -- Pick a curse not yet at max stack
        local pool = {}
        for _, cid in ipairs(Items.CurseList) do
            if (self.curses[cid] or 0) == 0 then pool[#pool + 1] = cid end
        end
        if #pool == 0 then pool = Items.CurseList end
        curseId = self.rng:Pick(pool)
    end
    self.curses[curseId] = (self.curses[curseId] or 0) + 1
    self.floorCursesGained = self.floorCursesGained + 1
    self:PushSfx("curse", "medium")
    local info = Items.Curses[curseId]
    self:Toast("受到诅咒 · " .. (info and info.name or curseId), { 182, 134, 248, 255 })
    self:BumpUI()
    return curseId
end

function Session:CleanseRandomCurse()
    local active = {}
    for cid, stacks in pairs(self.curses) do
        if stacks and stacks > 0 then active[#active + 1] = cid end
    end
    if #active == 0 then return nil end
    local cid = self.rng:Pick(active)
    self.curses[cid] = self.curses[cid] - 1
    if self.curses[cid] <= 0 then self.curses[cid] = nil end
    if self.board and cid == "madness_sigil" then self.board:ClearMadness() end
    self:BumpUI()
    return cid
end

-- Exact Minato Multi-Heart Damage Chain:
-- Shields -> BlackHearts -> GoldenHearts -> BlueHearts -> RedHearts -> Ferryman's Coin -> Death
function Session:TakeDamage(amount, source)
    amount = math.max(0, math.floor(amount or 0))
    if amount <= 0 then return false end
    local actuallyLostHeart = false

    for _ = 1, amount do
        if self.shields > 0 then
            self.shields = self.shields - 1
            self.brokenShields = self.brokenShields + 1
            self:PushSfx("shield_break", "medium")
            self.trauma = math.min(1, self.trauma + 0.35)
        elseif self.blackHearts > 0 then
            self.blackHearts = self.blackHearts - 1
            actuallyLostHeart = true
            self.profile.stats.totalBlackHeartsBroken = (self.profile.stats.totalBlackHeartsBroken or 0) + 1
            self.saveDirty = true
            self:PushSfx("heart_lost", "heavy")
            local wardResist = self:HasRelic("curse_ward") and self.rng:Bool(0.50)
            if not wardResist then
                self:AddCurse()
            else
                self:Toast("镇咒圣钉抵消了暗影心诅咒！", { 62, 214, 178, 255 })
            end
        elseif self.goldHearts > 0 then
            self.goldHearts = self.goldHearts - 1
            actuallyLostHeart = true
            local cost = self.hooks:ApplyFilter("GoldHeartCost", 15, {})
            local paid = math.min(self.gold, cost)
            self.gold = self.gold - paid
            self:PushSfx("heart_lost", "medium")
            self:Toast("黄金心碎裂，扣除 " .. paid .. " 金币", { 248, 202, 92, 255 })
        elseif self.blueHearts > 0 then
            self.blueHearts = self.blueHearts - 1
            actuallyLostHeart = true
            self:PushSfx("heart_lost", "medium")
        elseif self.hearts > 0 then
            self.hearts = self.hearts - 1
            actuallyLostHeart = true
            self:PushSfx("heart_lost", "heavy")
        end
    end

    if actuallyLostHeart then
        self.floorDamageTaken = self.floorDamageTaken + amount
        if self.board then self.board.heartsLost = self.board.heartsLost + amount end
        self.trauma = math.min(1, self.trauma + 0.65)
        self.flashAlpha = 0.55
        self.flashColor = { 235, 77, 85 }
    end

    -- Check Death / Ferryman's Coin rescue
    if self:HeartsSum() <= 0 then
        if self:HasBlessing("ferrymans_coin") then
            self.blessings.ferrymans_coin = nil
            if self.maxHearts > 0 then
                self.hearts = 1
            else
                self.blueHearts = 1
            end
            self.profile.stats.ferrymanSaves = (self.profile.stats.ferrymanSaves or 0) + 1
            self.saveDirty = true
            self:PushSfx("heal", "heavy")
            self:Toast("摆渡人之币发动！死里逃生恢复 1 颗心", { 248, 202, 92, 255 })
            self:CheckAchievements()
            self:BumpUI()
            return false
        else
            self:EndRun(false)
            return true
        end
    end

    self:SyncPeakStats()
    self:BumpUI()
    return false
end

-- Execute a Consumable item immediately
function Session:ApplyConsumable(consId)
    local cons = Items.ConsumableById[consId]
    if not cons then return false, "未知消耗品" end
    self:MarkDiscovered("cons_" .. cons.id)
    local kind = cons.kind
    local val = cons.val or 1

    if kind == "heal_red" then
        if self.hearts < self.maxHearts then
            self.hearts = math.min(self.maxHearts, self.hearts + val)
            self:PushSfx("heal", "light")
        else
            self.gold = self.gold + 6
            self:PushSfx("gold", "light")
        end
    elseif kind == "max_red_full" then
        self.maxHearts = self.maxHearts + val
        self.hearts = self.maxHearts
        self:PushSfx("heal", "medium")
    elseif kind == "gain_blue" then
        self.blueHearts = self.blueHearts + val
        self:PushSfx("heal", "light")
    elseif kind == "gain_gold_heart" then
        self.goldHearts = self.goldHearts + val
        self:PushSfx("gold", "light")
    elseif kind == "gain_black" then
        self.blackHearts = self.blackHearts + val
        self.gold = self.gold + 8
        self:PushSfx("curse", "light")
    elseif kind == "gain_shield" then
        self.maxShields = self.maxShields + val
        self.shields = self.shields + val
        self.shieldsGainedRun = self.shieldsGainedRun + val
        self:PushSfx("pickup", "light")
    elseif kind == "repair_shields" then
        if self.brokenShields > 0 then
            self.shields = self.shields + self.brokenShields
            self.brokenShields = 0
        else
            self.blueHearts = self.blueHearts + 1
        end
        self:PushSfx("heal", "light")
    elseif kind == "gain_gold" then
        self.gold = self.gold + val
        self:PushSfx("gold", "light")
    elseif kind == "loan" then
        self.gold = self.gold + val
        self:AddBlessing("debt")
        self:PushSfx("gold", "medium")
    elseif kind == "free_reroll" then
        self.freeRerolls = self.freeRerolls + val
        self:PushSfx("pickup", "light")
    elseif kind == "discount_voucher" then
        self.discountStacks = math.min(5, self.discountStacks + val)
        self:PushSfx("pickup", "light")
    elseif kind == "artifact_voucher" then
        self.shopArtifactUnlocked = true
        self:GenerateShopInventory()
        self:PushSfx("pickup", "medium")
    elseif kind == "relic_voucher" then
        self.shopRelicSlots = math.min(3, self.shopRelicSlots + val)
        self:GenerateShopInventory()
        self:PushSfx("pickup", "light")
    elseif kind == "supply_voucher" then
        self.shopConsumableSlots = math.min(5, self.shopConsumableSlots + val)
        self:GenerateShopInventory()
        self:PushSfx("pickup", "light")
    elseif kind == "charge_artifact" then
        self.artifactCharge = self:ArtifactMaxCharge()
        self:PushSfx("artifact", "light")
    elseif kind == "gain_key" then
        self.keys = self.keys + val
        self:PushSfx("pickup", "light")
    elseif kind == "gain_key_luck" then
        self.keys = self.keys + val
        self.luck = self.luck + 1
        self:PushSfx("pickup", "medium")
    elseif kind == "foresight_boost" then
        if self.board and not self.board.finished then
            self.board:MarkForesightHints(val)
        else
            self.pendingForesight = self.pendingForesight + val
        end
        self:PushSfx("artifact", "light")
    elseif kind == "defuse_mines" then
        if self.board and not self.board.finished then
            self:DefuseRandomMines(val)
        else
            self.pendingDefuses = self.pendingDefuses + val
        end
        self:PushSfx("artifact", "light")
    elseif kind == "clear_mix" then
        if self.board and not self.board.finished then
            self:DefuseRandomMines(val)
            self:RevealRandomSafeCells(val)
        else
            self.pendingDefuses = self.pendingDefuses + val
            self.pendingForesight = self.pendingForesight + val
        end
        self:PushSfx("artifact", "medium")
    elseif kind == "floor_radar" then
        self.floorRadar = true
        self:PushSfx("artifact", "light")
    elseif kind == "cleanse_curse" then
        self:CleanseRandomCurse()
        self.floorCurseReduction = self.floorCurseReduction + 1
        self:PushSfx("heal", "medium")
    elseif kind == "cleanse_all" then
        self.curses = {}
        if self.board then self.board:ClearMadness() end
        if self.hearts < self.maxHearts then self.hearts = math.min(self.maxHearts, self.hearts + 1) end
        self:PushSfx("heal", "heavy")
    elseif kind == "gain_luck" then
        self.luck = self.luck + val
        self:PushSfx("pickup", "light")
    elseif kind == "grant_blessing" then
        self:AddBlessing(cons.blessing)
        self:PushSfx("pickup", "medium")
    elseif kind == "open_relic_pick" then
        self:OpenRelicPick(3, { heartPool = false, returnState = self.state })
        self:PushSfx("pickup", "medium")
    elseif kind == "open_artifact_pick" then
        self:OpenArtifactPick(self.state)
        self:PushSfx("artifact", "medium")
    end

    self:Toast("已使用 · " .. cons.name)
    self:SyncPeakStats()
    self:BumpUI()
    return true, cons.name
end

function Session:DefuseRandomMines(count)
    local b = self.board
    if not b then return 0 end
    local pool = {}
    for i = 1, b.w * b.h do
        local c = b.cells[i]
        if c.kind == "mine" and (c.state == "hidden" or c.state == "flagged") then
            pool[#pool + 1] = i
        end
    end
    self.rng:Shuffle(pool)
    local done = 0
    for i = 1, math.min(count, #pool) do
        if b:DefuseMine(pool[i]) then done = done + 1 end
    end
    return done
end

function Session:RevealRandomSafeCells(count)
    local b = self.board
    if not b then return 0 end
    local goldPool, safePool = {}, {}
    for i = 1, b.w * b.h do
        local c = b.cells[i]
        if c.kind == "number" and c.state == "hidden" then
            if c.gold then goldPool[#goldPool + 1] = i else safePool[#safePool + 1] = i end
        end
    end
    self.rng:Shuffle(goldPool)
    self.rng:Shuffle(safePool)
    local picks = {}
    for _, idx in ipairs(goldPool) do picks[#picks + 1] = idx end
    for _, idx in ipairs(safePool) do picks[#picks + 1] = idx end
    local done = 0
    for i = 1, math.min(count, #picks) do
        if b.cells[picks[i]].state == "hidden" then
            if not b.firstClickDone then b:EnsureFirstClickSafe(picks[i]) end
            b:RevealInternal(picks[i], false)
            done = done + 1
        end
    end
    b:CheckWin()
    return done
end

-- Activate equipped Artifact
function Session:ActivateArtifact()
    local art = Items.Artifacts[self.artifact]
    if not art then return false, "未装备神器" end
    local maxC = self:ArtifactMaxCharge()
    if self.artifactCharge < maxC then
        return false, "充能不足 (" .. self.artifactCharge .. "/" .. maxC .. ")"
    end

    if self.state == "shop" and self.artifact == "devils_dice" then
        self.artifactCharge = 0
        self:GenerateShopInventory()
        self.profile.stats.artifactsUsed = (self.profile.stats.artifactsUsed or 0) + 1
        self.saveDirty = true
        self:PushSfx("reroll", "medium")
        self:Toast("恶魔骰子免费刷新了商店！", { 248, 202, 92, 255 })
        self:ApplyMirrorShard()
        self:SyncPeakStats()
        self:BumpUI()
        return true
    end

    if self.state ~= "board" or not self.board or self.board.finished then
        return false, "需在扫雷棋盘中发动神器"
    end

    local b = self.board
    self.artifactCharge = 0
    self.profile.stats.artifactsUsed = (self.profile.stats.artifactsUsed or 0) + 1
    self.saveDirty = true
    self:PushSfx("artifact", "medium")

    if self.artifact == "crystal_ball" then
        local n = self:RevealRandomSafeCells(3)
        self:Toast("水晶球揭示了 " .. n .. " 个安全格", { 84, 182, 242, 255 })
    elseif self.artifact == "devils_dice" then
        local d = self:DefuseRandomMines(2)
        self.gold = self.gold + 5
        self:Toast("恶魔骰子排雷 " .. d .. " 枚并获 +5 金币", { 248, 202, 92, 255 })
    elseif self.artifact == "metal_detector" then
        local d = self:DefuseRandomMines(2)
        self:Toast("金属探测器锁定排雷 " .. d .. " 枚", { 62, 214, 178, 255 })
    elseif self.artifact == "scythe" then
        local anchor = b.lastTapIdx or b:Index(math.ceil(b.w / 2), math.ceil(b.h / 2))
        local c = b.cells[anchor]
        if c then
            if not b.firstClickDone then b:EnsureFirstClickSafe(anchor) end
            b:DestroyCell(anchor)
            for _, nb in ipairs(b.neighbors[anchor]) do
                b:DestroyCell(nb)
            end
        end
        self:Toast("死神镰刀收割了 3×3 区域！", { 182, 134, 248, 255 })
    elseif self.artifact == "drill" then
        local anchor = b.lastTapIdx or b:Index(math.ceil(b.w / 2), math.ceil(b.h / 2))
        local rowY = b.cells[anchor] and b.cells[anchor].y or math.ceil(b.h / 2)
        if not b.firstClickDone then b:EnsureFirstClickSafe(anchor) end
        for x = 1, b.w do
            local idx = b:Index(x, rowY)
            if idx then b:DestroyCell(idx) end
        end
        self:Toast("裂地钻头贯穿第 " .. rowY .. " 行！", { 244, 142, 54, 255 })
    elseif self.artifact == "magic_staff" then
        local roll = self.rng:Int(1, 4)
        if roll == 1 then
            local n = self:RevealRandomSafeCells(4)
            self:Toast("秘法权杖：翻开 " .. n .. " 安全格！", { 182, 134, 248, 255 })
        elseif roll == 2 then
            local d = self:DefuseRandomMines(3)
            self:Toast("秘法权杖：排雷 " .. d .. " 枚！", { 182, 134, 248, 255 })
        elseif roll == 3 then
            local cid = self:CleanseRandomCurse()
            if cid then
                self:Toast("秘法权杖：净化了诅咒！", { 62, 214, 178, 255 })
            else
                self.blueHearts = self.blueHearts + 1
                self:Toast("秘法权杖：赋予 +1 蓝魂心！", { 84, 182, 242, 255 })
            end
        else
            self.blueHearts = self.blueHearts + 1
            self:Toast("秘法权杖：赋予 +1 蓝魂心！", { 84, 182, 242, 255 })
        end
    elseif self.artifact == "hourglass" then
        b.timer = math.max(0, b.timer - 15)
        b.clicks = math.max(0, b.clicks - 5)
        b:MarkForesightHints(2)
        self:Toast("时之沙漏回溯时间 -15s、点击 -5！", { 248, 202, 92, 255 })
    end

    self:ApplyMirrorShard()
    self:ProcessBoardEvents()
    self:SyncPeakStats()
    self:BumpUI()
    return true
end

function Session:ApplyMirrorShard()
    if self:HasRelic("mirror_shard") and self.rng:Bool(0.50) then
        self.artifactCharge = math.min(self:ArtifactMaxCharge(), self.artifactCharge + 1)
        if self.board then self.board:MarkForesightHints(1) end
        self:Toast("镜像碎片返还 1 充能！", { 248, 202, 92, 255 })
    end
end

-- Start a fresh run with chosen class & optional seed
function Session:StartRun(classId, customSeed)
    classId = classId or self.selectedClass or "oracle"
    if not self:IsClassUnlocked(classId) then classId = "oracle" end
    local cls = Items.ClassById[classId] or Items.Classes[1]

    self.selectedClass = cls.id
    self.classId = cls.id
    self.trait = cls.trait
    self.customSeed = tostring(customSeed or "")
    if #self.customSeed > 0 then
        self.seed = RNG.HashString(self.customSeed)
    else
        self.seed = RNG.Scramble(os.time() * 131 + (self.profile.runs + 1) * 7919)
    end
    self.rng = RNG.New(self.seed)

    self.profile.runs = (self.profile.runs or 0) + 1
    self.saveDirty = true

    self.floor = 1
    self.effectiveFloor = 1
    self.endless = false
    self.runTime = 0
    self.hearts = cls.hearts
    self.maxHearts = cls.maxHearts
    self.blueHearts = cls.blue
    self.goldHearts = cls.gold
    self.blackHearts = cls.black
    self.shields = cls.shields
    self.maxShields = cls.maxShields
    self.brokenShields = 0
    self.shieldsGainedRun = cls.shields
    self.gold = 12
    self.keys = 0
    self.luck = 0
    self.artifact = cls.artifact
    self:MarkDiscovered("art_" .. self.artifact)
    self.relics = {}
    for _, rid in ipairs(cls.relics) do
        self.relics[#self.relics + 1] = rid
        self:MarkDiscovered(rid)
    end
    self.artifactCharge = self:ArtifactMaxCharge()
    self.blessings = {}
    self.curses = {}
    self.floorCurseReduction = 0
    self.floorRadar = false
    self.floorDamageTaken = 0
    self.floorCursesGained = 0
    self.visitedBloodShop = false
    self.pendingDefuses = 0
    self.pendingForesight = 0

    self.shopArtifactUnlocked = false
    self.shopRelicSlots = 2
    self.shopConsumableSlots = 3
    self.discountStacks = 0
    self.freeRerolls = 0
    self.shopPurchases = 0
    self.shopRerollsRun = 0
    self.shopRerollsFloor = 0

    self.stagesDone = 0
    self.totalBonusCount = 0
    self.minesClearedCounter = 0
    self.flagMode = false
    self.board = nil
    self.activeRoom = nil
    self.lastSummary = nil
    self.toasts = {}
    self.popups = {}

    self:EnterFloor(1)
    self:SaveMidRun()
    self:SyncPeakStats()
    self:BumpUI()
end

function Session:EnterFloor(floorIdx)
    self.floor = floorIdx
    self.effectiveFloor = floorIdx
    self.floorCurseReduction = 0
    self.floorRadar = false
    self.floorDamageTaken = 0
    self.floorCursesGained = 0
    self.visitedBloodShop = false
    self.shopRerollsFloor = 0

    -- Floor-entry relic passives
    if floorIdx > 1 then
        if self:HasRelic("iron_bulwark") and self.brokenShields > 0 then
            self.brokenShields = self.brokenShields - 1
            self.shields = self.shields + 1
        end
        if self:HasRelic("sacred_aegis") then
            self.blueHearts = self.blueHearts + 1
            self.maxShields = self.maxShields + 1
            self.shields = self.shields + 1
            self.shieldsGainedRun = self.shieldsGainedRun + 1
        end
        if self:HasRelic("phoenix_ash") and self.hearts < self.maxHearts then
            self.hearts = math.min(self.maxHearts, self.hearts + 1)
        end
        if self:HasRelic("thrift_pouch") then
            self.gold = self.gold + 10
        end
    end
    if self:HasRelic("golden_compass") then
        self.gold = self.gold + 5
    end

    local mapRng = RNG.New(RNG.StageSeed(self.seed, floorIdx, 0, 77))
    self.map = Map.Generate(floorIdx, self.effectiveFloor, mapRng, {
        hasBrokenShields = self.brokenShields > 0,
        noMimic = self:HasRelic("relic_magnet"),
        compassExtra = self:HasRelic("golden_compass"),
    })
    self:GenerateShopInventory()
    self:GenerateBloodShopInventory()
    self.state = "map"
    self:Toast("踏入第 " .. floorIdx .. " 层 · " .. self.map.info.name, self.map.info.accent)
    self:SaveMidRun()
    self:SyncPeakStats()
    self:BumpUI()
end

-- Enter a room on the OpenMap
function Session:EnterRoom(roomId)
    if not self.map then return false, "无地牢地图" end
    local room = self.map:RoomById(roomId)
    if not room then return false, "房间不存在" end
    if room.state == "locked" then return false, "请先探索相邻房间解锁" end
    self.activeRoom = room
    self.map.currentRoomId = room.id
    room.visited = true
    self:PushSfx("ui_click")

    if room.type == "start" then
        self.map:UnlockNeighbors(room)
        self:Toast("起点营地 · 点击发光【雷区】房间开始扫雷")
        return true
    elseif room.type == "shop" then
        self.map:UnlockNeighbors(room)
        if not self.shopInventory then self:GenerateShopInventory() end
        self.state = "shop"
        self:BumpUI()
        return true
    elseif room.type == "bloodshop" then
        self.map:UnlockNeighbors(room)
        self.visitedBloodShop = true
        if not self.bloodShopInventory then self:GenerateBloodShopInventory() end
        self.state = "bloodshop"
        self:BumpUI()
        return true
    elseif room.type == "altar" then
        self.map:UnlockNeighbors(room)
        self.state = "altar"
        self:BumpUI()
        return true
    elseif room.type == "bonfire" then
        self.map:UnlockNeighbors(room)
        self.state = "bonfire"
        self:BumpUI()
        return true
    elseif room.type == "blacksmith" then
        self.map:UnlockNeighbors(room)
        self.state = "blacksmith"
        self:BumpUI()
        return true
    elseif room.type == "vault" then
        self.map:UnlockNeighbors(room)
        self.state = "vault"
        self:BumpUI()
        return true
    elseif room.type == "chest" then
        self.map:UnlockNeighbors(room)
        self:OpenChestRoom(room)
        return true
    elseif room.type == "angel" then
        self.map:UnlockNeighbors(room)
        self.state = "angel"
        self:BumpUI()
        return true
    elseif room.type == "crypt" then
        if room.state == "cleared" then
            self:Toast("地窖已清空")
            return true
        end
        if not room.cryptPaid then
            local fee = 10 * (self.effectiveFloor + 1)
            if self.gold < fee then
                self:Toast("地窖入场需 " .. fee .. " 金币", { 235, 77, 85, 255 })
                return false, "金币不足"
            end
            self.gold = self.gold - fee
            room.cryptPaid = true
            self:PushSfx("gold", "light")
        end
        self:StartBoardForRoom(room)
        return true
    else
        -- normal / challenge / boss
        if room.state == "cleared" then
            self:Toast("该房间已清理")
            return true
        end
        self:StartBoardForRoom(room)
        return true
    end
end

function Session:StartBoardForRoom(room)
    self.stageKevlarUsed = false
    self.stageFlagsUsed = 0

    -- Compose active curses for this room
    local roomCurses = {}
    for cid, stacks in pairs(self.curses) do
        if stacks and stacks > 0 then roomCurses[cid] = stacks end
    end
    -- Boss (Guardian) carries EffectiveFloor - FloorCurseReduction (- curse_ward) temporary curses (min 1)
    if room.type == "boss" then
        local bossCurseCount = math.max(1, self.effectiveFloor - self.floorCurseReduction - (self:HasRelic("curse_ward") and 1 or 0))
        local cRng = RNG.New(RNG.StageSeed(self.seed, self.floor, room.id, 99))
        local pool = {}
        for _, cid in ipairs(Items.CurseList) do pool[#pool + 1] = cid end
        cRng:Shuffle(pool)
        for i = 1, math.min(bossCurseCount, #pool) do
            roomCurses[pool[i]] = (roomCurses[pool[i]] or 0) + 1
        end
    end
    -- ggez blessing suppresses madness_sigil!
    if self:HasBlessing("ggez") then
        roomCurses.madness_sigil = nil
    end

    local foresight = (self.trait == "foresight" and 3 or 0)
        + (self:HasRelic("foresight_amulet") and 2 or 0)
        + self.pendingForesight
    self.pendingForesight = 0

    local stageSeed = RNG.StageSeed(self.seed, self.floor, room.id, self.stagesDone + 1)
    self.board = Board.New({
        seed = stageSeed,
        tier = room.tier or 1,
        floor = self.floor,
        effectiveFloor = self.effectiveFloor,
        roomType = room.type,
        challengeType = room.challengeType,
        curses = roomCurses,
        hooks = self.hooks,
        isCrypt = (room.type == "crypt"),
        heavyMines = (self.effectiveFloor >= 3 and room.tier >= 2),
        foresightCount = foresight,
        hawkEye = self:HasRelic("hawk_eye"),
        zeroGuess = true,
    })

    -- Pending consumable defuses
    if self.pendingDefuses > 0 then
        self:DefuseRandomMines(self.pendingDefuses)
        self.pendingDefuses = 0
    end
    -- safe_start blessing auto-reveals 2 safe cells
    if self:HasBlessing("safe_start") then
        self:RevealRandomSafeCells(2)
    end

    self.state = "board"
    self:BumpUI()
end

-- Board input forwarding
function Session:BoardReveal(idx)
    if self.state ~= "board" or not self.board then return false end
    local ok = self.board:Reveal(idx)
    self:ProcessBoardEvents()
    return ok
end

function Session:BoardFlag(idx)
    if self.state ~= "board" or not self.board then return false end
    self.stageFlagsUsed = self.stageFlagsUsed + 1
    local ok = self.board:Flag(idx)
    -- Flag Master relic: first 3 flags per room don't break No-Flags bonus!
    if ok and self:HasRelic("flag_master") and self.stageFlagsUsed <= 3 then
        self.board.usedFlags = false
    end
    self:ProcessBoardEvents()
    return ok
end

function Session:BoardChord(idx)
    if self.state ~= "board" or not self.board then return false end
    local ok = self.board:Chord(idx)
    self:ProcessBoardEvents()
    return ok
end

-- Process queued events emitted by SweeperBoard
function Session:ProcessBoardEvents()
    local b = self.board
    if not b then return end
    local events = b:DrainEvents()
    for _, ev in ipairs(events) do
        local k, d = ev.kind, ev.data or {}
        if k == "reveal" then
            self:PushSfx("reveal", "light")
        elseif k == "chord" then
            self:PushSfx("chord", "light")
            if (d.count or 0) >= 4 and self:HasRelic("quick_chord") then
                self.gold = self.gold + 1
                self:AddPopup(d.x, d.y, "+1G", { 248, 202, 92, 255 })
            end
        elseif k == "flag" then
            self:PushSfx("flag", "light")
        elseif k == "unflag" then
            self:PushSfx("unflag")
        elseif k == "gold_cell" then
            if not d.escrowed then
                self.gold = self.gold + (d.amount or 1)
            end
            self:PushSfx("gold", "light")
            self:AddPopup(d.x, d.y, "+" .. (d.amount or 1) .. "G", { 248, 202, 92, 255 })
        elseif k == "mine_defused" then
            self.minesClearedCounter = self.minesClearedCounter + 1
            if self:HasRelic("midas_ring") and self.minesClearedCounter % 5 == 0 then
                self.gold = self.gold + 6
                self:AddPopup(d.x, d.y, "+6G", { 248, 202, 92, 255 })
            end
        elseif k == "mine_exploded" then
            self:PushSfx("mine", "heavy")
            self.minesClearedCounter = self.minesClearedCounter + 1
            if self:HasRelic("midas_ring") and self.minesClearedCounter % 5 == 0 then
                self.gold = self.gold + 6
            end
            self:AddPopup(d.x, d.y, "-" .. (d.damage or 1) .. "HP", { 235, 77, 85, 255 })
            local died = self:TakeDamage(d.damage or 1, "mine")
            if died then return end
        elseif k == "crypt_pit" then
            if self:HasRelic("stone_skin") then
                local cell = b.cells[d.idx]
                if cell then cell.kind = "void" cell.state = "destroyed" end
                b.finished = false
                b.escapedCrypt = false
                self:Toast("磐石之肤粉碎了地窖陷阱！", { 62, 214, 178, 255 })
            else
                self:PushSfx("curse", "medium")
                self:Toast("踏入地窖陷阱，安全撤回地图（未损血，无奖励）", { 182, 134, 248, 255 })
                self.board = nil
                self.state = "map"
                self:BumpUI()
                return
            end
        elseif k == "stage_win" then
            self:OnStageWon(d.bonuses)
            return
        end
    end
end

function Session:OnStageWon(bonuses)
    local room = self.activeRoom
    local b = self.board
    if not room or not b then return end

    self.stagesDone = self.stagesDone + 1
    self.profile.stats.totalStagesDone = (self.profile.stats.totalStagesDone or 0) + 1
    self.saveDirty = true

    -- Apply 4 bonuses + gold
    local earned = bonuses.total or 0
    self.gold = self.gold + earned

    -- Count individual bonus badges for scoring & achievements
    local count4 = 0
    if bonuses.efficiency > 0 then count4 = count4 + 1 end
    if bonuses.speed > 0 then count4 = count4 + 1 end
    if bonuses.no_damage > 0 then
        count4 = count4 + 1
        self.profile.stats.noDamageStages = (self.profile.stats.noDamageStages or 0) + 1
    end
    if bonuses.no_flags > 0 then
        count4 = count4 + 1
        self.profile.stats.noFlagStages = (self.profile.stats.noFlagStages or 0) + 1
    end
    self.totalBonusCount = self.totalBonusCount + count4
    if count4 == 4 then
        self.profile.stats.quadBonuses = (self.profile.stats.quadBonuses or 0) + 1
    end
    if room.type == "challenge" and bonuses.challengePassed then
        self.profile.stats.challengesWon = (self.profile.stats.challengesWon or 0) + 1
    end
    if b.curseCount >= 2 then
        self.profile.stats.cursedStagesWon = (self.profile.stats.cursedStagesWon or 0) + 1
    end

    -- Post-stage Relic & Blessing triggers
    local chargeGain = 1 + (self:HasRelic("battery_pack") and 1 or 0)
    self.artifactCharge = math.min(self:ArtifactMaxCharge(), self.artifactCharge + chargeGain)

    if self:HasRelic("greedy_crown") then
        local interest = math.min(18, math.floor(self.gold * 0.15))
        if interest > 0 then self.gold = self.gold + interest end
    end
    if self:HasRelic("chaos_orb") then
        local bonusC = self:TotalActiveCurses() * 5
        if bonusC > 0 then self.gold = self.gold + bonusC end
    end
    if self:HasRelic("soul_lantern") and self.stagesDone % 3 == 0 then
        self.blueHearts = self.blueHearts + 1
    end
    if self:HasRelic("blood_chalice") and bonuses.no_damage > 0 and (room.type == "boss" or room.type == "challenge") then
        self.maxHearts = self.maxHearts + 1
        self.hearts = math.min(self.maxHearts, self.hearts + 1)
    end

    -- Blessings progression
    if self.blessings.soul_bloom then
        self.blessings.soul_bloom.progress = (self.blessings.soul_bloom.progress or 0) + 1
        if self.blessings.soul_bloom.progress >= 2 then
            self.blessings.soul_bloom.progress = 0
            self.blueHearts = self.blueHearts + 1
            self:Toast("灵魂绽放赋予 +1 蓝魂心！", { 84, 182, 242, 255 })
        end
    end
    if self.blessings.debt then
        local pay = math.min(self.gold, 4)
        self.gold = self.gold - pay
        self.blessings.debt.roomsLeft = (self.blessings.debt.roomsLeft or 1) - 1
        if self.blessings.debt.roomsLeft <= 0 then
            self.blessings.debt = nil
            self:Toast("深渊借贷已还清！", { 62, 214, 178, 255 })
        end
    end
    local eggHatched = false
    if self.blessings.egg then
        self.blessings.egg.roomsLeft = (self.blessings.egg.roomsLeft or 1) - 1
        if self.blessings.egg.roomsLeft <= 0 then
            self.blessings.egg = nil
            eggHatched = true
            self.profile.stats.eggsHatched = (self.profile.stats.eggsHatched or 0) + 1
        end
    end

    self.map:MarkCleared(room)

    -- Special room win rewards
    local bonusRelic = nil
    if room.type == "crypt" then
        self.profile.stats.cryptsCleared = (self.profile.stats.cryptsCleared or 0) + 1
        local picks = Items.RollRelics(self, 1, { minRank = 2 })
        if picks[1] then
            bonusRelic = picks[1]
            self:AddRelic(bonusRelic.id)
        end
    end
    if eggHatched then
        local picks = Items.RollRelics(self, 1, { minRank = 2 })
        if picks[1] then
            bonusRelic = picks[1]
            self:AddRelic(bonusRelic.id)
            self:Toast("回响之卵孵化：" .. picks[1].name .. "！", { 62, 214, 178, 255 })
        end
    end

    -- AngelGrace unlock check upon Guardian defeat on Floor 2+
    local angelSpawned = false
    if room.type == "boss" then
        self:PushSfx("boss_win", "heavy")
        if self.floor >= 2 and self.floorDamageTaken == 0 and self.floorCursesGained == 0 then
            if self.map:TrySpawnAngelGrace() then
                angelSpawned = true
                self:Toast("无瑕破阵！天使恩典降临于守卫室旁！", { 84, 182, 242, 255 })
            end
        end
    else
        self:PushSfx("stage_win", "medium")
    end

    self.lastSummary = {
        roomType = room.type,
        tier = room.tier,
        clicks = b.clicks,
        timer = b.timer,
        bbv = b.bbv,
        goldCells = b.goldCollected,
        bonuses = bonuses,
        bonusRelic = bonusRelic,
        angelSpawned = angelSpawned,
        isBoss = (room.type == "boss"),
        isFinalBoss = (room.type == "boss" and self.floor == 4 and not self.endless),
    }

    self.state = "summary"
    self:SaveMidRun()
    self:SyncPeakStats()
    self:BumpUI()
end

-- Leave stage summary screen (if Boss defeated on Floor 4 -> Win! Otherwise -> Map or Relic Pick)
function Session:ContinueFromSummary()
    local sum = self.lastSummary
    self.board = nil
    if sum and sum.isFinalBoss then
        self:EndRun(true)
        return
    end
    if sum and sum.isBoss then
        -- Boss reward: 3-pick Relic before descending!
        self:OpenRelicPick(3, { heartPool = true, returnState = "map" })
        return
    end
    if sum and sum.roomType == "challenge" and sum.bonuses and sum.bonuses.challengePassed then
        self:OpenRelicPick(3, { heartPool = false, returnState = "map" })
        return
    end
    self.state = "map"
    self:SaveMidRun()
    self:BumpUI()
end

-- Descend to next floor after beating Boss (or enter Endless Mode from Win screen)
function Session:DescendNextFloor()
    if self.state == "win" then
        self.endless = true
        self:EnterFloor(self.floor + 1)
        return true
    end
    if self.map and self.map.bossDefeated then
        self:EnterFloor(self.floor + 1)
        return true
    end
    return false
end

-- ===== SPECIAL ROOMS =====

function Session:DiscountedPrice(basePrice)
    local pct = self.hooks:ApplyFilter("ShopDiscountPct", 0, {})
    return math.max(1, math.floor(basePrice * (100 - pct) / 100 + 0.5))
end

function Session:GenerateShopInventory()
    local inv = { artifact = nil, relics = {}, consumables = {} }
    if self.shopArtifactUnlocked then
        local pool = {}
        for _, aid in ipairs(Items.ArtifactList) do
            if aid ~= self.artifact then pool[#pool + 1] = Items.Artifacts[aid] end
        end
        local art = self.rng:Pick(pool)
        if art then
            inv.artifact = { kind = "artifact", id = art.id, item = art, basePrice = art.price, sold = false }
        end
    end

    local rels = Items.RollRelics(self, self.shopRelicSlots, { heartPool = false })
    for _, rel in ipairs(rels) do
        local rInfo = Items.RARITY[rel.rarity] or Items.RARITY.common
        local mystery = self.rng:Bool(0.15)
        inv.relics[#inv.relics + 1] = {
            kind = "relic", id = rel.id, item = rel,
            basePrice = mystery and math.floor(rInfo.price * 0.5) or rInfo.price,
            mystery = mystery, sold = false,
        }
    end

    local consList = Items.RollConsumables(self, self.shopConsumableSlots)
    for _, cons in ipairs(consList) do
        inv.consumables[#inv.consumables + 1] = {
            kind = "consumable", id = cons.id, item = cons,
            basePrice = cons.price, sold = false,
        }
    end
    self.shopInventory = inv
end

function Session:ShopRerollCost()
    if self.freeRerolls > 0 then return 0 end
    if self.shopRerollsFloor >= #REROLL_COSTS then return nil end
    return REROLL_COSTS[self.shopRerollsFloor + 1]
end

function Session:RerollShop()
    local cost = self:ShopRerollCost()
    if cost == nil then return false, "本层刷新次数已用尽 (上限 5 次)" end
    if self.gold < cost then return false, "金币不足 (需 " .. cost .. "G)" end
    if self.freeRerolls > 0 then
        self.freeRerolls = self.freeRerolls - 1
    else
        self.gold = self.gold - cost
        self.shopRerollsFloor = self.shopRerollsFloor + 1
    end
    self.shopRerollsRun = self.shopRerollsRun + 1
    self:GenerateShopInventory()
    self:PushSfx("reroll", "light")
    self:SyncPeakStats()
    self:BumpUI()
    return true
end

function Session:BuyShopSlot(category, idx)
    local inv = self.shopInventory
    if not inv then return false, "商店未开启" end
    local slot = (category == "artifact") and inv.artifact or (inv[category] and inv[category][idx])
    if not slot or slot.sold then return false, "已售罄" end
    local price = self:DiscountedPrice(slot.basePrice)
    if self.gold < price then return false, "金币不足 (需 " .. price .. "G)" end

    self.gold = self.gold - price
    self.shopPurchases = self.shopPurchases + 1
    if self:HasRelic("loyalty_card") and self.shopPurchases % 4 == 0 then
        self.gold = self.gold + 3
        self:Toast("常客贵宾卡返还 +3 金币！", { 248, 202, 92, 255 })
    end
    slot.sold = true

    if slot.kind == "artifact" then
        self.artifact = slot.id
        self:MarkDiscovered("art_" .. slot.id)
        self.artifactCharge = self:ArtifactMaxCharge()
        self:PushSfx("artifact", "medium")
        self:Toast("装备新神器 · " .. slot.item.name)
    elseif slot.kind == "relic" then
        self:AddRelic(slot.id)
        self:Toast("购入遗物 · " .. slot.item.name)
    elseif slot.kind == "consumable" then
        self:ApplyConsumable(slot.id)
    end

    -- Gambler 'wholesale' trait: immediately restock bought slot!
    if self.trait == "wholesale" then
        if slot.kind == "relic" then
            local nxt = Items.RollRelics(self, 1, {})
            if nxt[1] then
                local rInfo = Items.RARITY[nxt[1].rarity] or Items.RARITY.common
                inv.relics[idx] = { kind = "relic", id = nxt[1].id, item = nxt[1], basePrice = rInfo.price, sold = false }
            end
        elseif slot.kind == "consumable" then
            local nxt = Items.RollConsumables(self, 1)
            if nxt[1] then
                inv.consumables[idx] = { kind = "consumable", id = nxt[1].id, item = nxt[1], basePrice = nxt[1].price, sold = false }
            end
        end
    end

    if self.activeRoom and self.activeRoom.type == "shop" then
        self.map:MarkCleared(self.activeRoom)
    end
    self:SaveMidRun()
    self:SyncPeakStats()
    self:BumpUI()
    return true
end

function Session:SellRelic(relicId)
    local rel = Items.RelicById[relicId]
    if not rel or not self:HasRelic(relicId) then return false, "未持有该遗物" end
    local rInfo = Items.RARITY[rel.rarity] or Items.RARITY.common
    local rate = self:HasRelic("merchant_seal") and 0.65 or 0.50
    local value = math.max(3, math.floor(rInfo.price * rate))
    self:RemoveRelic(relicId)
    self.gold = self.gold + value
    self:PushSfx("gold", "light")
    self:Toast("出售「" .. rel.name .. "」获 +" .. value .. " 金币")
    self:SyncPeakStats()
    self:BumpUI()
    return true
end

-- BloodShop: spend Red Hearts (1 for Relic/Consumable, 2 for Artifact)
function Session:GenerateBloodShopInventory()
    local inv = {}
    local rels = Items.RollRelics(self, 2, { heartPool = true })
    for _, rel in ipairs(rels) do
        inv[#inv + 1] = { kind = "relic", id = rel.id, item = rel, heartCost = 1, sold = false }
    end
    local pool = {}
    for _, aid in ipairs(Items.ArtifactList) do
        if aid ~= self.artifact then pool[#pool + 1] = Items.Artifacts[aid] end
    end
    local art = self.rng:Pick(pool)
    if art then
        inv[#inv + 1] = { kind = "artifact", id = art.id, item = art, heartCost = 2, sold = false }
    end
    self.bloodShopInventory = inv
end

function Session:BuyBloodShopSlot(idx)
    local inv = self.bloodShopInventory
    local slot = inv and inv[idx]
    if not slot or slot.sold then return false, "已成交" end
    if self.hearts < slot.heartCost or self:HeartsSum() <= slot.heartCost then
        return false, "红心不足（不能致命献祭）"
    end
    self.hearts = self.hearts - slot.heartCost
    slot.sold = true
    if self:HasRelic("vampire_fang") then
        self.gold = self.gold + 10
        self:Toast("血族獠牙返还 +10 金币！", { 248, 202, 92, 255 })
    end
    if slot.kind == "artifact" then
        self.artifact = slot.id
        self.artifactCharge = self:ArtifactMaxCharge()
        self:PushSfx("artifact", "medium")
    else
        self:AddRelic(slot.id)
    end
    if self.activeRoom and self.activeRoom.type == "bloodshop" then
        self.map:MarkCleared(self.activeRoom)
    end
    self:SaveMidRun()
    self:BumpUI()
    return true
end

-- Altar: up to 3 sacrifices (1/2/3 hearts, requires HeartsSum > cost)
function Session:AltarSacrifice()
    local room = self.activeRoom
    if not room or room.type ~= "altar" then return false, "不在祭坛" end
    if room.altarUses >= 3 then return false, "祭坛已沉寂" end
    local cost = room.altarUses + 1
    if self:HeartsSum() <= cost then
        return false, "生命不足（需高于 " .. cost .. " 颗心）"
    end
    -- Pay from hearts (Red -> Blue -> Gold -> Black, bypassing shields)
    local rem = cost
    while rem > 0 do
        if self.hearts > 0 then self.hearts = self.hearts - 1
        elseif self.blueHearts > 0 then self.blueHearts = self.blueHearts - 1
        elseif self.goldHearts > 0 then self.goldHearts = self.goldHearts - 1
        elseif self.blackHearts > 0 then self.blackHearts = self.blackHearts - 1
        end
        rem = rem - 1
    end
    if self:HasRelic("vampire_fang") then self.gold = self.gold + 10 end
    room.altarUses = room.altarUses + 1
    self:PushSfx("curse", "medium")
    self.map:MarkCleared(room)

    if room.altarUses <= 2 then
        self:OpenRelicPick(3, { heartPool = true, returnState = "altar" })
    else
        self.floorCurseReduction = self.floorCurseReduction + 1
        self:CleanseRandomCurse()
        self.profile.stats.altarFullPurges = (self.profile.stats.altarFullPurges or 0) + 1
        self.saveDirty = true
        self:Toast("三阶血祭完成！本层守卫诅咒减少并净化 1 诅咒", { 62, 214, 178, 255 })
        self:CheckAchievements()
    end
    self:SaveMidRun()
    self:BumpUI()
    return true
end

-- Bonfire: free 3-pick (heal / charge / break relic)
function Session:BonfireAction(choice, relicId)
    local room = self.activeRoom
    if not room or room.type ~= "bonfire" or room.bonfireUsed then return false, "篝火已熄灭" end
    if choice == "heal" then
        if self.maxHearts > 0 and self.hearts < self.maxHearts then
            self.hearts = self.maxHearts
            self:Toast("篝火温暖治愈了全部红心！", { 244, 142, 54, 255 })
        else
            self.maxHearts = self.maxHearts + 1
            self.hearts = self.hearts + 1
            self:Toast("满血沐浴篝火：红心上限 +1！", { 244, 142, 54, 255 })
        end
        self:PushSfx("bonfire", "medium")
    elseif choice == "charge" then
        self.artifactCharge = math.min(self:ArtifactMaxCharge(), self.artifactCharge + 1)
        self:PushSfx("artifact", "light")
        self:Toast("神器充能 +1！", { 84, 182, 242, 255 })
    elseif choice == "break" then
        if not relicId or not self:HasRelic(relicId) then return false, "请选择要摧毁的遗物" end
        self:BreakRelic(relicId)
    else
        return false, "无效选择"
    end
    room.bonfireUsed = true
    self.map:MarkCleared(room)
    self:SaveMidRun()
    self:BumpUI()
    return true
end

-- Blacksmith: repair 1 broken shield for 5*(effFloor+2) gold OR break 1 relic
function Session:BlacksmithRepairCost()
    return 5 * (self.effectiveFloor + 2)
end

function Session:BlacksmithAction(choice, relicId)
    local room = self.activeRoom
    if not room or room.type ~= "blacksmith" or room.blacksmithUsed then return false, "铁匠已收工" end
    if choice == "repair" then
        if self.brokenShields <= 0 then return false, "当前没有破损护盾" end
        local cost = self:BlacksmithRepairCost()
        if self.gold < cost then return false, "金币不足 (需 " .. cost .. "G)" end
        self.gold = self.gold - cost
        self.brokenShields = self.brokenShields - 1
        self.shields = self.shields + 1
        self:PushSfx("pickup", "medium")
        self:Toast("修复了 1 层护盾！", { 84, 182, 242, 255 })
    elseif choice == "break" then
        if not relicId or not self:HasRelic(relicId) then return false, "请选择要熔毁的遗物" end
        self:BreakRelic(relicId)
    else
        return false, "无效操作"
    end
    room.blacksmithUsed = true
    self.map:MarkCleared(room)
    self:SaveMidRun()
    self:BumpUI()
    return true
end

function Session:BreakRelic(relicId)
    local rel = Items.RelicById[relicId]
    self:RemoveRelic(relicId)
    if self:HasRelic("wreckers_hammer") then
        self.maxHearts = self.maxHearts + 1
        self.hearts = self.hearts + 1
        self.blueHearts = self.blueHearts + 1
        self.gold = self.gold + 15
        self:Toast("碎器重锤共振！+1红心上限 +1蓝心 +15G", { 248, 202, 92, 255 })
    else
        self.gold = self.gold + 12
        self:Toast("熔毁「" .. (rel and rel.name or relicId) .. "」获 +12 金币")
    end
    self:PushSfx("mine", "light")
end

-- Vault: spend 2 keys (1 with vault_pass) -> 3 high-tier items
function Session:OpenVault()
    local room = self.activeRoom
    if not room or room.type ~= "vault" or room.vaultOpened then return false, "金库已开启" end
    local need = self.hooks:ApplyFilter("VaultKeyCost", 2, {})
    if self.keys < need then return false, "需要 " .. need .. " 把钥匙（当前 " .. self.keys .. "）" end
    self.keys = self.keys - need
    room.vaultOpened = true
    self.map:MarkCleared(room)
    self.profile.stats.vaultsOpened = (self.profile.stats.vaultsOpened or 0) + 1
    self.saveDirty = true
    self.gold = self.gold + 20
    self:PushSfx("boss_win", "heavy")
    self:OpenRelicPick(3, { minRank = 3, heartPool = true, returnState = "map" })
    self:Toast("开启深渊金库！+20 金币并自选史诗+遗物", { 248, 202, 92, 255 })
    self:SyncPeakStats()
    return true
end

-- Chest Room (10% Mimic deals 1 dmg before loot; Keys raise min rarity; relic_magnet forces Relic)
function Session:OpenChestRoom(room)
    if room.chestOpened then
        self:Toast("宝箱已开启")
        self.state = "map"
        return
    end
    room.chestOpened = true
    self.map:MarkCleared(room)
    local mimicHit = false
    if room.isMimic and not self:HasRelic("relic_magnet") then
        mimicHit = true
        self:Toast("警报！宝箱是拟态怪，咬伤了你！", { 235, 77, 85, 255 })
        local died = self:TakeDamage(1, "mimic")
        if died then return end
        self.profile.stats.mimicsSurvived = (self.profile.stats.mimicsSurvived or 0) + 1
        self.saveDirty = true
    end

    local minRank = self.keys >= 2 and 3 or (self.keys >= 1 and 2 or 1)
    local giveRelic = self:HasRelic("relic_magnet") or self.rng:Bool(0.55)
    if giveRelic then
        local picks = Items.RollRelics(self, 1, { minRank = minRank })
        local rel = picks[1]
        if rel then
            self:AddRelic(rel.id)
            self.chestResult = { kind = "relic", item = rel, mimic = mimicHit }
        end
    else
        local picks = Items.RollConsumables(self, 1, { minRank = minRank })
        local cons = picks[1]
        if cons then
            self:ApplyConsumable(cons.id)
            self.chestResult = { kind = "consumable", item = cons, mimic = mimicHit }
        end
    end
    self.state = "chest"
    self:SaveMidRun()
    self:SyncPeakStats()
    self:BumpUI()
end

-- AngelGrace: free Epic+ Relic
function Session:ClaimAngelGrace()
    local room = self.activeRoom
    if not room or room.type ~= "angel" or room.angelClaimed then return false, "恩典已领取" end
    room.angelClaimed = true
    self.map:MarkCleared(room)
    self.profile.stats.angelsVisited = (self.profile.stats.angelsVisited or 0) + 1
    self.saveDirty = true
    self:PushSfx("heal", "heavy")
    self:OpenRelicPick(3, { minRank = 3, heartPool = true, returnState = "map" })
    self:SyncPeakStats()
    return true
end

-- 3-Pick Relic & Artifact Modal Helpers
function Session:OpenRelicPick(count, opts)
    opts = opts or {}
    self.pickChoices = Items.RollRelics(self, count or 3, opts)
    self.pickContext = { kind = "relic", returnState = opts.returnState or "map" }
    self.state = "relic_pick"
    self:BumpUI()
end

function Session:ChooseRelicPick(idx)
    if self.state ~= "relic_pick" or not self.pickChoices then return false end
    local item = self.pickChoices[idx]
    if not item then return false end
    self:AddRelic(item.id)
    local ret = (self.pickContext and self.pickContext.returnState) or "map"
    self.pickChoices = nil
    self.pickContext = nil
    self.state = ret
    self:SaveMidRun()
    self:BumpUI()
    return true
end

function Session:SkipRelicPick()
    local ret = (self.pickContext and self.pickContext.returnState) or "map"
    self.gold = self.gold + 6
    self.pickChoices = nil
    self.pickContext = nil
    self.state = ret
    self:Toast("跳过遗物选择，获得 +6 金币")
    self:BumpUI()
end

function Session:OpenArtifactPick(returnState)
    local pool = {}
    for _, aid in ipairs(Items.ArtifactList) do
        if aid ~= self.artifact then pool[#pool + 1] = Items.Artifacts[aid] end
    end
    self.rng:Shuffle(pool)
    self.pickChoices = { pool[1], pool[2], pool[3] }
    self.pickContext = { kind = "artifact", returnState = returnState or "map" }
    self.state = "artifact_pick"
    self:BumpUI()
end

function Session:ChooseArtifactPick(idx)
    if self.state ~= "artifact_pick" or not self.pickChoices then return false end
    local art = self.pickChoices[idx]
    if not art then return false end
    self.artifact = art.id
    self:MarkDiscovered("art_" .. art.id)
    self.artifactCharge = self:ArtifactMaxCharge()
    local ret = (self.pickContext and self.pickContext.returnState) or "map"
    self.pickChoices = nil
    self.pickContext = nil
    self.state = ret
    self:PushSfx("artifact", "medium")
    self:Toast("装备神器 · " .. art.name)
    self:SaveMidRun()
    self:BumpUI()
    return true
end

-- Exact Minato Score Formula
function Session:ComputeScore()
    local base = 10 * (15 * self.floor + 2 * self.stagesDone + self.totalBonusCount - 15) + math.floor(self.gold / 10)
    return math.max(0, base)
end

function Session:EndRun(victory)
    self.profile.savedRun = nil
    local score = self:ComputeScore()
    local st = self.profile.stats
    if score > (st.bestScore or 0) then st.bestScore = score end
    if victory then
        st.runSuccess = (st.runSuccess or 0) + 1
        self.profile.trophies = (self.profile.trophies or 0) + 1
        self.state = "win"
        self:PushSfx("boss_win", "heavy")
    else
        self.state = "dead"
        self:PushSfx("lose", "heavy")
    end
    self.saveDirty = true
    self:CheckAchievements()
    self:BumpUI()
end

-- Mid-run JSON snapshot & resume (persisted inside profile.savedRun)
function Session:SaveMidRun()
    if self.state == "title" or self.state == "win" or self.state == "dead" then return end
    local roomsSnap = {}
    if self.map then
        for _, r in ipairs(self.map.roomList) do
            roomsSnap[#roomsSnap + 1] = {
                id = r.id, x = r.x, y = r.y, tierTag = r.tierTag, tier = r.tier, type = r.type,
                state = r.state, challengeType = r.challengeType, isMimic = r.isMimic,
                visited = r.visited, altarUses = r.altarUses, bonfireUsed = r.bonfireUsed,
                blacksmithUsed = r.blacksmithUsed, vaultOpened = r.vaultOpened,
                chestOpened = r.chestOpened, angelClaimed = r.angelClaimed, cryptPaid = r.cryptPaid,
            }
        end
    end
    self.profile.savedRun = {
        classId = self.classId, trait = self.trait, seed = self.seed,
        floor = self.floor, effectiveFloor = self.effectiveFloor, endless = self.endless,
        hearts = self.hearts, maxHearts = self.maxHearts, blueHearts = self.blueHearts,
        goldHearts = self.goldHearts, blackHearts = self.blackHearts,
        shields = self.shields, maxShields = self.maxShields, brokenShields = self.brokenShields,
        gold = self.gold, keys = self.keys, luck = self.luck,
        artifact = self.artifact, artifactCharge = self.artifactCharge,
        relics = self.relics, blessings = self.blessings, curses = self.curses,
        floorCurseReduction = self.floorCurseReduction, floorRadar = self.floorRadar,
        floorDamageTaken = self.floorDamageTaken, floorCursesGained = self.floorCursesGained,
        visitedBloodShop = self.visitedBloodShop,
        shopArtifactUnlocked = self.shopArtifactUnlocked, shopRelicSlots = self.shopRelicSlots,
        shopConsumableSlots = self.shopConsumableSlots, discountStacks = self.discountStacks,
        freeRerolls = self.freeRerolls, shopPurchases = self.shopPurchases,
        shopRerollsRun = self.shopRerollsRun, shopRerollsFloor = self.shopRerollsFloor,
        stagesDone = self.stagesDone, totalBonusCount = self.totalBonusCount,
        shieldsGainedRun = self.shieldsGainedRun, runTime = self.runTime,
        mapGridSize = self.map and self.map.gridSize or 9,
        mapCenter = self.map and self.map.center or 5,
        mapBossDefeated = self.map and self.map.bossDefeated or false,
        mapRooms = roomsSnap,
    }
    self.saveDirty = true
end

function Session:HasSavedRun()
    return type(self.profile.savedRun) == "table" and type(self.profile.savedRun.mapRooms) == "table" and #self.profile.savedRun.mapRooms > 0
end

function Session:ResumeSavedRun()
    local snap = self.profile.savedRun
    if not self:HasSavedRun() then return false end
    self.classId = snap.classId or "oracle"
    self.selectedClass = self.classId
    self.trait = snap.trait
    self.seed = snap.seed or 12345
    self.rng = RNG.New(self.seed + (snap.stagesDone or 0) * 97)
    self.floor = snap.floor or 1
    self.effectiveFloor = snap.effectiveFloor or self.floor
    self.endless = snap.endless == true
    self.hearts = snap.hearts or 3
    self.maxHearts = snap.maxHearts or 3
    self.blueHearts = snap.blueHearts or 0
    self.goldHearts = snap.goldHearts or 0
    self.blackHearts = snap.blackHearts or 0
    self.shields = snap.shields or 0
    self.maxShields = snap.maxShields or 0
    self.brokenShields = snap.brokenShields or 0
    self.gold = snap.gold or 0
    self.keys = snap.keys or 0
    self.luck = snap.luck or 0
    self.artifact = snap.artifact or "crystal_ball"
    self.artifactCharge = snap.artifactCharge or 0
    self.relics = type(snap.relics) == "table" and snap.relics or {}
    self.blessings = type(snap.blessings) == "table" and snap.blessings or {}
    self.curses = type(snap.curses) == "table" and snap.curses or {}
    self.floorCurseReduction = snap.floorCurseReduction or 0
    self.floorRadar = snap.floorRadar == true
    self.floorDamageTaken = snap.floorDamageTaken or 0
    self.floorCursesGained = snap.floorCursesGained or 0
    self.visitedBloodShop = snap.visitedBloodShop == true
    self.shopArtifactUnlocked = snap.shopArtifactUnlocked == true
    self.shopRelicSlots = snap.shopRelicSlots or 2
    self.shopConsumableSlots = snap.shopConsumableSlots or 3
    self.discountStacks = snap.discountStacks or 0
    self.freeRerolls = snap.freeRerolls or 0
    self.shopPurchases = snap.shopPurchases or 0
    self.shopRerollsRun = snap.shopRerollsRun or 0
    self.shopRerollsFloor = snap.shopRerollsFloor or 0
    self.stagesDone = snap.stagesDone or 0
    self.totalBonusCount = snap.totalBonusCount or 0
    self.shieldsGainedRun = snap.shieldsGainedRun or 0
    self.runTime = snap.runTime or 0

    -- Rebuild OpenMap from snapshot
    local rooms, roomList, startRoom, bossRoom = {}, {}, nil, nil
    for _, r in ipairs(snap.mapRooms) do
        r.key = r.x .. "," .. r.y
        rooms[r.key] = r
        roomList[r.id] = r
        if r.type == "start" then startRoom = r end
        if r.type == "boss" then bossRoom = r end
    end
    self.map = setmetatable({
        floor = self.floor, effectiveFloor = self.effectiveFloor,
        info = Map.FloorInfo(self.floor),
        gridSize = snap.mapGridSize or 9, center = snap.mapCenter or 5,
        rooms = rooms, roomList = roomList,
        startRoom = startRoom or roomList[1], bossRoom = bossRoom or roomList[#roomList],
        currentRoomId = (startRoom and startRoom.id) or 1,
        bossDefeated = snap.mapBossDefeated == true,
    }, Map)
    self:GenerateShopInventory()
    self:GenerateBloodShopInventory()
    self.board = nil
    self.state = "map"
    self:Toast("已恢复第 " .. self.floor .. " 层冒险进度！", { 62, 214, 178, 255 })
    self:BumpUI()
    return true
end

-- Main per-frame update
function Session:Update(dt)
    dt = math.min(0.1, math.max(0, dt or 0))
    self.time = self.time + dt
    if self.state ~= "title" and self.state ~= "paused" and self.state ~= "win" and self.state ~= "dead" then
        self.runTime = self.runTime + dt
    end

    if self.trauma > 0 then
        self.trauma = math.max(0, self.trauma - dt * 1.9)
    end
    if self.flashAlpha > 0 then
        self.flashAlpha = math.max(0, self.flashAlpha - dt * 1.8)
    end

    -- Decay toasts
    if #self.toasts > 0 then
        local changed = false
        for i = #self.toasts, 1, -1 do
            self.toasts[i].life = self.toasts[i].life - dt
            if self.toasts[i].life <= 0 then
                table.remove(self.toasts, i)
                changed = true
            end
        end
        if changed then self:BumpUI() end
    end

    -- Decay floating popups
    for i = #self.popups, 1, -1 do
        self.popups[i].life = self.popups[i].life - dt
        if self.popups[i].life <= 0 then
            table.remove(self.popups, i)
        end
    end

    if self.state == "board" and self.board then
        self.board:Update(dt)
        self:ProcessBoardEvents()
    end
end

return Session

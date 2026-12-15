-- Core Minesweeper Board: Minato ComputeParams(k), Warped/Decaying/Madness curses,
-- FirstClickSafe + Zero-Guess Elimination, Lazy GoldCells, Pits, Delayed Chain Explosions & 4 Bonuses.
local Solver = require "SweeperSolver"
local RNG = require "SweeperRNG"

local Board = {}
Board.__index = Board

-- Minato's exact difficulty formula ComputeParams(k)
function Board.ComputeParams(k, minesMod)
    k = math.max(1, math.floor(k or 1))
    local w = math.min(2 * math.floor(k / 2) + 9, 30)
    local h = math.min(2 * math.floor((k - 1) / 2) + 7, 24)
    local density = math.floor(23 * math.log(k) / math.log(36) + 7 + 0.5)
    local mines = math.max(1, math.floor(w * h * density / 100 + 0.5) + (minesMod or 0))
    return { k = k, w = w, h = h, density = density, mines = mines }
end

local WARP_SHAPES = { "diamond", "ring", "cross", "hourglass", "frame" }

local function applyWarpedShape(w, h, shape, cells)
    local cx, cy = (w + 1) * 0.5, (h + 1) * 0.5
    local rx, ry = w * 0.5, h * 0.5
    local carved = 0
    for y = 1, h do
        for x = 1, w do
            local idx = (y - 1) * w + x
            local nx = math.abs(x - cx) / math.max(1, rx)
            local ny = math.abs(y - cy) / math.max(1, ry)
            local void = false
            if shape == "diamond" then
                void = (nx + ny) > 1.38
            elseif shape == "ring" then
                void = (nx < 0.28 and ny < 0.30)
            elseif shape == "cross" then
                void = (nx > 0.62 and ny > 0.60)
            elseif shape == "hourglass" then
                void = (nx > 0.62 and ny < 0.38)
            elseif shape == "frame" then
                void = (nx < 0.25 and ny < 0.25) or (nx > 0.86 and ny > 0.86)
            end
            if void then
                cells[idx].kind = "void"
                cells[idx].state = "void"
                carved = carved + 1
            end
        end
    end
    return carved
end

local function countActiveCells(cells)
    local n = 0
    for i = 1, #cells do
        if cells[i].kind ~= "void" and cells[i].kind ~= "pit" then n = n + 1 end
    end
    return n
end

-- Verify active cells form one connected component (8-connected)
local function isActiveConnected(board)
    local cells = board.cells
    local neigh = board.neighbors
    local first = nil
    local total = 0
    for i = 1, #cells do
        if cells[i].kind ~= "void" then
            total = total + 1
            if not first then first = i end
        end
    end
    if not first then return false end
    local seen = { [first] = true }
    local q = { first }
    local head = 1
    while head <= #q do
        local cur = q[head]
        head = head + 1
        for _, nb in ipairs(neigh[cur]) do
            if not seen[nb] and cells[nb].kind ~= "void" then
                seen[nb] = true
                q[#q + 1] = nb
            end
        end
    end
    return #q == total
end

-- Create a new board for a stage/room.
-- opts: { seed, tier, floor, effectiveFloor, roomType, challengeType, curses, hooks, minesMod, isCrypt, heavyMines, foresightCount, hawkEye, zeroGuess }
function Board.New(opts)
    opts = opts or {}
    local tier = opts.tier or 1
    local effectiveFloor = opts.effectiveFloor or opts.floor or 1
    local k = tier + 2 * (effectiveFloor - 1)
    local hooks = opts.hooks
    local minesMod = opts.minesMod or 0
    if hooks and hooks.ApplyFilter then
        minesMod = hooks:ApplyFilter("MinesOnBoard", minesMod, { floor = effectiveFloor, tier = tier, roomType = opts.roomType })
    end
    local params = Board.ComputeParams(k, minesMod)
    local rng = RNG.New(opts.seed or 12345)

    local b = setmetatable({
        w = params.w,
        h = params.h,
        k = k,
        density = params.density,
        targetMines = params.mines,
        tier = tier,
        floor = opts.floor or 1,
        effectiveFloor = effectiveFloor,
        roomType = opts.roomType or "normal",
        challengeType = opts.challengeType,
        curses = opts.curses or {},
        curseCount = 0,
        hooks = hooks,
        rng = rng,
        hawkEye = opts.hawkEye == true,
        foresightCount = opts.foresightCount or 0,
        zeroGuess = opts.zeroGuess ~= false,
        isCrypt = opts.isCrypt == true,
        heavyMines = opts.heavyMines == true,
        cells = {},
        neighbors = Solver.BuildNeighbors(params.w, params.h),
        firstClickDone = false,
        goldPlaced = false,
        started = false,
        finished = false,
        won = false,
        escapedCrypt = false,
        clicks = 0,
        timer = 0,
        usedFlags = false,
        heartsLost = 0,
        bbv = 1,
        mineWeightTotal = 0,
        flagsWeightTotal = 0,
        explodedMines = 0,
        destroyedCells = 0,
        goldCollected = 0,
        challengeGold = 0,
        pendingExplosions = {},
        recentPops = {},
        lastTapIdx = nil,
        madnessMap = nil,
        warpedShape = nil,
        rowMines = {},
        colMines = {},
        bonuses = nil,
        events = {}, -- queued callbacks for session/UI/audio
    }, Board)

    -- Count curses
    for _, count in pairs(b.curses) do
        if type(count) == "number" and count > 0 then
            b.curseCount = b.curseCount + count
        elseif count == true then
            b.curseCount = b.curseCount + 1
        end
    end

    -- Initialize cells
    local total = b.w * b.h
    for y = 1, b.h do
        for x = 1, b.w do
            local idx = (y - 1) * b.w + x
            b.cells[idx] = {
                idx = idx,
                x = x,
                y = y,
                kind = "number", -- "number" | "mine" | "void" | "pit"
                weight = 0,
                number = 0,
                state = "hidden", -- "hidden" | "revealed" | "flagged" | "locked" | "exploded" | "destroyed"
                flagWeight = 0,
                gold = false,
                safeHint = false,
                revealAnim = 0,
            }
        end
    end

    -- Apply Warped Ground curse (扭曲地形)
    if b:HasCurse("warped_ground") then
        local shape = rng:Pick(WARP_SHAPES)
        b.warpedShape = shape
        applyWarpedShape(b.w, b.h, shape, b.cells)
        -- Guarantee enough space
        if countActiveCells(b.cells) < b.targetMines + 10 or not isActiveConnected(b) then
            for i = 1, total do b.cells[i].kind = "number" end
            b.warpedShape = nil
        end
    end

    -- Apply Decaying Ground curse (崩解地面): 10% or 18% missing cells while staying connected
    local decayStacks = b:CurseStacks("decaying_ground")
    if decayStacks > 0 then
        local pct = decayStacks >= 2 and 0.18 or 0.10
        local activeNow = countActiveCells(b.cells)
        local targetRemove = math.min(math.floor(activeNow * pct), math.max(0, activeNow - b.targetMines - 10))
        local candidates = {}
        for i = 1, total do
            if b.cells[i].kind == "number" then candidates[#candidates + 1] = i end
        end
        rng:Shuffle(candidates)
        local removed = 0
        for _, idx in ipairs(candidates) do
            if removed >= targetRemove then break end
            b.cells[idx].kind = "void"
            b.cells[idx].state = "void"
            if isActiveConnected(b) then
                removed = removed + 1
            else
                b.cells[idx].kind = "number"
                b.cells[idx].state = "hidden"
            end
        end
    end

    -- Apply Madness Sigil curse (疯狂符文): shuffle displayed numbers 1..8
    if b:HasCurse("madness_sigil") then
        local perm = { 1, 2, 3, 4, 5, 6, 7, 8 }
        rng:Shuffle(perm)
        -- Guarantee at least one visible scramble on low numbers 1..3
        if perm[1] == 1 and perm[2] == 2 and perm[3] == 3 then
            perm[1], perm[2] = perm[2], perm[1]
        end
        b.madnessMap = perm
    end

    -- Place Pits in Crypt rooms (2..4 hidden pits)
    if b.isCrypt then
        local pitCount = math.min(4, math.max(2, b.effectiveFloor + 1))
        local pool = {}
        for i = 1, total do
            if b.cells[i].kind == "number" then pool[#pool + 1] = i end
        end
        rng:Shuffle(pool)
        local placed = 0
        for _, idx in ipairs(pool) do
            if placed >= pitCount then break end
            if countActiveCells(b.cells) > b.targetMines + 10 then
                b.cells[idx].kind = "pit"
                placed = placed + 1
            end
        end
    end

    -- Place mines randomly
    b:PlaceInitialMines()
    b:RecomputeNumbers()
    b.bbv = Solver.Compute3BV(b)

    -- Apply Oracle Foresight safe-cell hints (mark N guaranteed safe cells at start)
    if b.foresightCount > 0 then
        b:MarkForesightHints(b.foresightCount)
    end

    return b
end

function Board:CurseStacks(id)
    local v = self.curses and self.curses[id]
    if type(v) == "number" then return v end
    return v == true and 1 or 0
end

function Board:HasCurse(id)
    return self:CurseStacks(id) > 0
end

function Board:ClearMadness()
    self.madnessMap = nil
end

function Board:DisplayNumber(num)
    if num <= 0 then return 0 end
    if self.madnessMap and self.madnessMap[num] then
        return self.madnessMap[num]
    end
    return num
end

function Board:Index(x, y)
    if x < 1 or x > self.w or y < 1 or y > self.h then return nil end
    return (y - 1) * self.w + x
end

function Board:CellAt(x, y)
    local idx = self:Index(x, y)
    return idx and self.cells[idx] or nil
end

function Board:PushEvent(kind, data)
    self.events[#self.events + 1] = { kind = kind, data = data }
end

function Board:DrainEvents()
    local ev = self.events
    self.events = {}
    return ev
end

function Board:PlaceInitialMines()
    local pool = {}
    for i = 1, self.w * self.h do
        if self.cells[i].kind == "number" then
            pool[#pool + 1] = i
        end
    end
    self.rng:Shuffle(pool)
    local maxAllowed = math.max(1, #pool - 6)
    local count = math.min(self.targetMines, maxAllowed)
    local heavyChance = self.heavyMines and 0.16 or 0
    for i = 1, count do
        local c = self.cells[pool[i]]
        c.kind = "mine"
        c.weight = (heavyChance > 0 and self.rng:Bool(heavyChance)) and 2 or 1
    end
end

function Board:RecomputeNumbers()
    local cells = self.cells
    local neigh = self.neighbors
    local totalW = 0
    for y = 1, self.h do self.rowMines[y] = 0 end
    for x = 1, self.w do self.colMines[x] = 0 end

    for i = 1, self.w * self.h do
        local c = cells[i]
        if c.kind == "mine" then
            local w = c.weight or 1
            totalW = totalW + w
            self.rowMines[c.y] = self.rowMines[c.y] + w
            self.colMines[c.x] = self.colMines[c.x] + w
            c.number = -1
        elseif c.kind == "number" then
            local sum = 0
            for _, nb in ipairs(neigh[i]) do
                if cells[nb].kind == "mine" then
                    sum = sum + (cells[nb].weight or 1)
                end
            end
            c.number = sum
        else
            c.number = 0
        end
    end
    self.mineWeightTotal = totalW
end

function Board:MarkForesightHints(count)
    local pool = {}
    for i = 1, self.w * self.h do
        local c = self.cells[i]
        if c.kind == "number" and c.state == "hidden" and not c.safeHint then
            pool[#pool + 1] = i
        end
    end
    self.rng:Shuffle(pool)
    -- Prefer zero-opening cells first so foresight feels rewarding
    table.sort(pool, function(a, b)
        return self.cells[a].number < self.cells[b].number
    end)
    for i = 1, math.min(count, #pool) do
        self.cells[pool[i]].safeHint = true
    end
end

-- First-click safety + zero-guess refinement anchored at the player's actual first click!
function Board:EnsureFirstClickSafe(startIdx)
    if self.firstClickDone then return end
    self.firstClickDone = true
    self.started = true

    local safeZone = { [startIdx] = true }
    -- Always try to open a 3x3 clear zone (gives classic Minesweeper zero opening;
    -- hawkEye enforces full 3x3 safety even on high density boards)
    for _, nb in ipairs(self.neighbors[startIdx]) do
        safeZone[nb] = true
    end

    local toMove = {}
    local freeSlots = {}
    for i = 1, self.w * self.h do
        local c = self.cells[i]
        if safeZone[i] then
            if c.kind == "mine" then
                toMove[#toMove + 1] = i
            elseif c.kind == "pit" then
                -- Never lose to a pit on first click
                c.kind = "number"
            end
        else
            if c.kind == "number" then
                freeSlots[#freeSlots + 1] = i
            end
        end
    end

    -- If not enough free slots for full 3x3, fall back to only protecting startIdx itself
    if #toMove > #freeSlots then
        toMove = {}
        if self.cells[startIdx].kind == "mine" then
            toMove[1] = startIdx
        end
        freeSlots = {}
        for i = 1, self.w * self.h do
            if i ~= startIdx and self.cells[i].kind == "number" then
                freeSlots[#freeSlots + 1] = i
            end
        end
    end

    self.rng:Shuffle(freeSlots)
    for k = 1, math.min(#toMove, #freeSlots) do
        local src = self.cells[toMove[k]]
        local dst = self.cells[freeSlots[k]]
        dst.kind = "mine"
        dst.weight = src.weight or 1
        src.kind = "number"
        src.weight = 0
    end

    self:RecomputeNumbers()

    -- Run zero-guess elimination anchored at startIdx (up to 4 layout retries for near-100% zero-guess!)
    if self.zeroGuess then
        local radius = self.hawkEye and 1 or 0
        local solved = Solver.EliminateGuesses(self, self.rng, startIdx, radius, 22)
        local retries = 0
        while (not solved) and retries < 4 do
            retries = retries + 1
            -- Redistribute mines outside safeZone and re-optimize
            local candidates = {}
            local mineWeights = {}
            for i = 1, self.w * self.h do
                local c = self.cells[i]
                if c.kind == "mine" then
                    mineWeights[#mineWeights + 1] = c.weight or 1
                    c.kind = "number"
                    c.weight = 0
                end
                if c.kind == "number" and not safeZone[i] then
                    candidates[#candidates + 1] = i
                end
            end
            self.rng:Shuffle(candidates)
            for k = 1, math.min(#mineWeights, #candidates) do
                local dst = self.cells[candidates[k]]
                dst.kind = "mine"
                dst.weight = mineWeights[k]
            end
            self:RecomputeNumbers()
            solved = Solver.EliminateGuesses(self, self.rng, startIdx, radius, 22)
        end
    end
    self.bbv = Solver.Compute3BV(self)

    -- Refresh foresight hints in case any hinted cell received a relocated mine
    local lostHints = 0
    for i = 1, self.w * self.h do
        local c = self.cells[i]
        if c.safeHint and c.kind ~= "number" then
            c.safeHint = false
            lostHints = lostHints + 1
        end
    end
    if lostHints > 0 then
        self:MarkForesightHints(lostHints)
    end
end

-- Place GoldCells lazily after first reveal among Hidden && Number >= 1
function Board:PlaceGoldCells()
    if self.goldPlaced then return end
    self.goldPlaced = true
    local baseCount = (self.roomType == "challenge" or self.roomType == "boss" or self.roomType == "crypt") and 3 or 1
    if self.hooks and self.hooks.ApplyFilter then
        baseCount = self.hooks:ApplyFilter("GoldCells", baseCount, { board = self })
    end
    local pool = {}
    for i = 1, self.w * self.h do
        local c = self.cells[i]
        if c.kind == "number" and c.number >= 1 and c.state == "hidden" then
            pool[#pool + 1] = i
        end
    end
    self.rng:Shuffle(pool)
    for i = 1, math.min(math.max(0, baseCount), #pool) do
        self.cells[pool[i]].gold = true
    end
end

function Board:ClickCost(kind)
    local base = 1
    if self.hooks and self.hooks.ApplyFilter then
        base = self.hooks:ApplyFilter(kind, base, { board = self })
    end
    return math.max(0, math.floor(base))
end

function Board:CollectGoldCell(cell, viaChord)
    if not cell.gold then return 0 end
    cell.gold = false
    local value = 1
    if self.hooks and self.hooks.ApplyFilter then
        value = self.hooks:ApplyFilter("GoldCellValue", value, { board = self, cell = cell, viaChord = viaChord })
    end
    value = math.max(1, math.floor(value))
    if self.roomType == "challenge" then
        self.challengeGold = self.challengeGold + value
    else
        self.goldCollected = self.goldCollected + value
    end
    self:PushEvent("gold_cell", { idx = cell.idx, x = cell.x, y = cell.y, amount = value, escrowed = (self.roomType == "challenge") })
    return value
end

-- Schedule a mine explosion (with Chebyshev delay for chain explosions under Spreading Doom)
function Board:TriggerMine(idx, rangeOverride, delay)
    local c = self.cells[idx]
    if not c or c.kind ~= "mine" then return end
    if c.state == "exploded" or c.state == "destroyed" or c.state == "locked" then return end

    local range = rangeOverride
    if range == nil then
        range = 1 + self:CurseStacks("spreading_doom")
        if self.hooks and self.hooks.ApplyFilter then
            range = self.hooks:ApplyFilter("MinesRange", range, { board = self, cell = c })
        end
    end

    if (delay or 0) > 0 then
        for _, p in ipairs(self.pendingExplosions) do
            if p.idx == idx then return end
        end
        self.pendingExplosions[#self.pendingExplosions + 1] = { idx = idx, range = range, timer = delay }
        return
    end

    c.state = "exploded"
    c.revealAnim = 1.0
    self.explodedMines = self.explodedMines + 1
    local baseDmg = c.weight or 1
    local finalDmg = baseDmg
    if self.hooks and self.hooks.ApplyFilter then
        finalDmg = self.hooks:ApplyFilter("MineDamage", finalDmg, { board = self, cell = c })
    end
    finalDmg = math.max(0, math.floor(finalDmg))
    self:PushEvent("mine_exploded", { idx = idx, x = c.x, y = c.y, damage = finalDmg, weight = c.weight or 1, range = range })

    -- Spreading chain explosion to nearby mines within Chebyshev distance <= range
    if range >= 2 then
        for y = math.max(1, c.y - range), math.min(self.h, c.y + range) do
            for x = math.max(1, c.x - range), math.min(self.w, c.x + range) do
                local nIdx = (y - 1) * self.w + x
                if nIdx ~= idx then
                    local nc = self.cells[nIdx]
                    if nc and nc.kind == "mine" and nc.state ~= "exploded" and nc.state ~= "destroyed" and nc.state ~= "locked" then
                        local dist = math.max(math.abs(x - c.x), math.abs(y - c.y))
                        self:TriggerMine(nIdx, math.max(1, range - 1), dist * 0.2)
                    end
                end
            end
        end
    end
end

-- Safely defuse / lock a mine (used by Metal Detector, Scythe, Safe-Defuse items)
function Board:DefuseMine(idx, countAsFlag)
    local c = self.cells[idx]
    if not c or c.kind ~= "mine" then return false end
    if c.state == "locked" or c.state == "exploded" or c.state == "destroyed" then return false end
    if c.state == "flagged" then
        self.flagsWeightTotal = math.max(0, self.flagsWeightTotal - c.flagWeight)
        c.flagWeight = 0
    end
    c.state = "locked"
    c.flagWeight = c.weight or 1
    self.flagsWeightTotal = self.flagsWeightTotal + c.flagWeight
    c.revealAnim = 1.0
    self:PushEvent("mine_defused", { idx = idx, x = c.x, y = c.y })
    return true
end

-- Destroy a cell safely (used by Scythe / Drill / Bomb consumables)
function Board:DestroyCell(idx)
    local c = self.cells[idx]
    if not c or c.kind == "void" then return false end
    if c.state == "destroyed" or c.state == "exploded" then return false end
    if c.state == "flagged" or c.state == "locked" then
        self.flagsWeightTotal = math.max(0, self.flagsWeightTotal - c.flagWeight)
        c.flagWeight = 0
    end
    if c.kind == "mine" then
        c.state = "destroyed"
        self.destroyedCells = self.destroyedCells + 1
        self.explodedMines = self.explodedMines + 1
        self:PushEvent("mine_defused", { idx = idx, x = c.x, y = c.y })
    elseif c.kind == "number" then
        c.state = "revealed"
        c.revealAnim = 1.0
        self:CollectGoldCell(c, false)
    elseif c.kind == "pit" then
        c.kind = "void"
        c.state = "destroyed"
    end
    self:CheckWin()
    return true
end

-- Internal flood reveal of a safe number cell (does not charge click cost)
function Board:RevealInternal(startIdx, viaChord)
    local c = self.cells[startIdx]
    if not c or c.state ~= "hidden" then return 0 end
    if c.kind == "pit" then
        c.state = "revealed"
        self.finished = true
        self.escapedCrypt = true
        self:PushEvent("crypt_pit", { idx = startIdx, x = c.x, y = c.y })
        return 1
    end
    if c.kind == "mine" then
        self:TriggerMine(startIdx)
        return 1
    end
    if c.kind ~= "number" then return 0 end

    local count = 0
    local q = { startIdx }
    c.state = "revealed"
    c.revealAnim = 1.0
    count = count + 1
    self:CollectGoldCell(c, viaChord)

    local head = 1
    while head <= #q do
        local cur = q[head]
        head = head + 1
        if self.cells[cur].number == 0 then
            for _, nb in ipairs(self.neighbors[cur]) do
                local nc = self.cells[nb]
                if nc.state == "hidden" and nc.kind == "number" then
                    nc.state = "revealed"
                    nc.revealAnim = 1.0
                    count = count + 1
                    self:CollectGoldCell(nc, viaChord)
                    if nc.number == 0 then
                        q[#q + 1] = nb
                    end
                end
            end
        end
    end

    if not self.goldPlaced then
        self:PlaceGoldCells()
    end
    return count
end

-- Player action: Reveal (or auto-Chord if clicking an already revealed number!)
function Board:Reveal(idx)
    if self.finished then return false end
    local c = self.cells[idx]
    if not c or c.kind == "void" then return false end
    self.lastTapIdx = idx

    if c.state == "revealed" and c.kind == "number" and c.number > 0 then
        return self:Chord(idx)
    end
    if c.state ~= "hidden" then return false end

    if not self.firstClickDone then
        self:EnsureFirstClickSafe(idx)
    end

    self.clicks = self.clicks + self:ClickCost("NormalClick")
    local count = self:RevealInternal(idx, false)
    if count > 0 and c.kind == "number" then
        self:PushEvent("reveal", { idx = idx, x = c.x, y = c.y, count = count })
    end
    self:CheckWin()
    return true
end

-- Player action: Flag / cycle flag weight
function Board:Flag(idx)
    if self.finished then return false end
    local c = self.cells[idx]
    if not c or c.kind == "void" then return false end
    if c.state ~= "hidden" and c.state ~= "flagged" then return false end
    self.lastTapIdx = idx
    self.started = true
    self.usedFlags = true
    self.clicks = self.clicks + self:ClickCost("FlagClick")

    local maxW = self.heavyMines and 2 or 1
    if c.state == "hidden" then
        c.state = "flagged"
        c.flagWeight = 1
        self.flagsWeightTotal = self.flagsWeightTotal + 1
        self:PushEvent("flag", { idx = idx, x = c.x, y = c.y, weight = 1 })
    elseif c.flagWeight < maxW then
        c.flagWeight = c.flagWeight + 1
        self.flagsWeightTotal = self.flagsWeightTotal + 1
        self:PushEvent("flag", { idx = idx, x = c.x, y = c.y, weight = c.flagWeight })
    else
        self.flagsWeightTotal = math.max(0, self.flagsWeightTotal - c.flagWeight)
        c.flagWeight = 0
        c.state = "hidden"
        self:PushEvent("unflag", { idx = idx, x = c.x, y = c.y })
    end
    return true
end

-- Player action: Chord on a revealed number when adjacent flags + exploded mines == number
function Board:Chord(idx)
    if self.finished then return false end
    local c = self.cells[idx]
    if not c or c.state ~= "revealed" or c.kind ~= "number" or c.number <= 0 then return false end

    local markedWeight = 0
    local hiddenNeighbors = {}
    for _, nb in ipairs(self.neighbors[idx]) do
        local nc = self.cells[nb]
        if nc.state == "flagged" or nc.state == "locked" then
            markedWeight = markedWeight + (nc.flagWeight > 0 and nc.flagWeight or 1)
        elseif nc.state == "exploded" or (nc.state == "destroyed" and nc.kind == "mine") then
            markedWeight = markedWeight + (nc.weight or 1)
        elseif nc.state == "hidden" and nc.kind ~= "void" then
            hiddenNeighbors[#hiddenNeighbors + 1] = nb
        end
    end

    if markedWeight ~= c.number or #hiddenNeighbors == 0 then
        return false
    end

    self.clicks = self.clicks + self:ClickCost("ChordClick")
    local revealed = 0
    for _, nb in ipairs(hiddenNeighbors) do
        local nc = self.cells[nb]
        if nc.state == "hidden" then
            local r = self:RevealInternal(nb, true)
            revealed = revealed + r
            if nc.kind == "mine" or self.escapedCrypt then
                break -- Stop chord on explosion or pit
            end
        end
    end
    if revealed > 0 then
        self:PushEvent("chord", { idx = idx, x = c.x, y = c.y, count = revealed })
    end
    self:CheckWin()
    return true
end

function Board:RemainingMinesEstimate()
    local resolved = self.flagsWeightTotal + self.explodedMines
    return self.mineWeightTotal - resolved
end

function Board:RemainingSafeCells()
    local rem = 0
    for i = 1, self.w * self.h do
        local c = self.cells[i]
        if c.kind == "number" and c.state ~= "revealed" and c.state ~= "destroyed" then
            rem = rem + 1
        end
    end
    return rem
end

function Board:ComputeBonuses()
    local minClicks = self.bbv + 1
    local maxClicks = math.max(minClicks + 1, math.floor((self.curseCount * 0.1 + 2.5) * minClicks))
    local effGold = 0
    if self.clicks < maxClicks then
        local ratio = math.max(0, math.min(1, (maxClicks - self.clicks) / math.max(1, maxClicks - minClicks)))
        effGold = math.max(1, math.min(3, math.ceil(ratio * 3)))
    end

    local minTime = math.max(1, math.floor(self.bbv * self.density / 14)) + 2
    local maxTime = math.max(minTime + 2, math.floor(minTime * 1.6))
    local speedGold = 0
    if self.timer < maxTime then
        local ratio = math.max(0, math.min(1, (maxTime - self.timer) / math.max(1, maxTime - minTime)))
        speedGold = math.max(1, math.min(3, math.ceil(ratio * 3)))
    end

    local noDamageGold = (self.heartsLost == 0) and 3 or 0
    local noFlagsGold = (not self.usedFlags) and 3 or 0

    local bonusExtra = 0
    if self.hooks and self.hooks.ApplyFilter then
        bonusExtra = self.hooks:ApplyFilter("StageBonusEarnings", 0, { board = self })
    end
    if effGold > 0 then effGold = effGold + bonusExtra end
    if speedGold > 0 then speedGold = speedGold + bonusExtra end
    if noDamageGold > 0 then noDamageGold = noDamageGold + bonusExtra end
    if noFlagsGold > 0 then noFlagsGold = noFlagsGold + bonusExtra end

    local challengePassed = true
    if self.roomType == "challenge" and self.challengeType then
        if self.challengeType == "efficiency" then challengePassed = effGold > 0
        elseif self.challengeType == "speed" then challengePassed = speedGold > 0
        elseif self.challengeType == "no_damage" then challengePassed = noDamageGold > 0
        elseif self.challengeType == "no_flags" then challengePassed = noFlagsGold > 0
        end
    end

    local escrowed = challengePassed and self.challengeGold or 0
    local totalBonus = effGold + speedGold + noDamageGold + noFlagsGold + escrowed

    return {
        efficiency = effGold,
        speed = speedGold,
        no_damage = noDamageGold,
        no_flags = noFlagsGold,
        escrowed = escrowed,
        challengePassed = challengePassed,
        challengeType = self.challengeType,
        total = totalBonus,
        minClicks = minClicks,
        maxClicks = maxClicks,
        minTime = minTime,
        maxTime = maxTime,
    }
end

function Board:CheckWin()
    if self.finished then return self.won end
    if #self.pendingExplosions > 0 then return false end
    if self:RemainingSafeCells() == 0 then
        self.finished = true
        self.won = true
        self.bonuses = self:ComputeBonuses()
        self:PushEvent("stage_win", { bonuses = self.bonuses })
        return true
    end
    return false
end

function Board:Update(dt)
    if self.started and not self.finished then
        self.timer = self.timer + dt
    end

    -- Decay reveal/explosion tile animations
    for i = 1, self.w * self.h do
        local c = self.cells[i]
        if c.revealAnim > 0 then
            c.revealAnim = math.max(0, c.revealAnim - dt * 5.0)
        end
    end

    -- Process delayed chain explosions
    if #self.pendingExplosions > 0 then
        local remain = {}
        local fired = {}
        for _, p in ipairs(self.pendingExplosions) do
            p.timer = p.timer - dt
            if p.timer <= 0 then
                fired[#fired + 1] = p
            else
                remain[#remain + 1] = p
            end
        end
        self.pendingExplosions = remain
        for _, p in ipairs(fired) do
            self:TriggerMine(p.idx, p.range, 0)
        end
        if #self.pendingExplosions == 0 then
            self:CheckWin()
        end
    end
end

return Board

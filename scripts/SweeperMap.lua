-- OpenMap Floor Dungeon Generator (9x9 expanding to 11x11):
-- Outward Tier 1/2/3 growth, Guardian Boss, Challenge, Shop, BloodShop, Altar,
-- Bonfire, Blacksmith, Crypt, Vault, Chest (10% Mimic), AngelGrace & 4-way room unlocking.
local Map = {}
Map.__index = Map

Map.FLOORS = {
    { index = 1, name = "暗影洞窟", sub = "THE CAVE", accent = { 96, 178, 232, 255 }, bg = { 11, 14, 24, 255 } },
    { index = 2, name = "虚空裂隙", sub = "THE RIFT", accent = { 176, 126, 248, 255 }, bg = { 15, 11, 26, 255 } },
    { index = 3, name = "熔岩地幔", sub = "THE MANTLE", accent = { 244, 128, 68, 255 }, bg = { 24, 12, 14, 255 } },
    { index = 4, name = "深渊核心", sub = "THE CORE", accent = { 235, 77, 85, 255 }, bg = { 18, 9, 18, 255 } },
}

Map.CHALLENGE_TYPES = {
    { id = "efficiency", name = "极简之试", desc = "达成效率奖励（精简点击）" },
    { id = "speed", name = "疾风之试", desc = "达成速度奖励（限时通关）" },
    { id = "no_damage", name = "无伤之试", desc = "本房全程不损失任何生命" },
    { id = "no_flags", name = "盲扫之试", desc = "本房全程不使用插旗" },
}

local DIRS = { { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }

function Map.FloorInfo(floorIdx)
    if floorIdx <= 4 then return Map.FLOORS[floorIdx] end
    return {
        index = floorIdx,
        name = "无尽深渊 · 第 " .. floorIdx .. " 层",
        sub = "ENDLESS DEPTH " .. floorIdx,
        accent = { 248, 202, 92, 255 },
        bg = { 16, 10, 22, 255 },
    }
end

local function keyOf(x, y) return x .. "," .. y end

local function getNeighbors(rooms, x, y)
    local out = {}
    for _, d in ipairs(DIRS) do
        local r = rooms[keyOf(x + d[1], y + d[2])]
        if r then out[#out + 1] = r end
    end
    return out
end

local function isAdjacentToTier(rooms, x, y, tierSet)
    for _, d in ipairs(DIRS) do
        local r = rooms[keyOf(x + d[1], y + d[2])]
        if r and tierSet[r.tierTag] then return true end
    end
    return false
end

function Map.Generate(floorIdx, effectiveFloor, rng, opts)
    opts = opts or {}
    local gridW = floorIdx >= 5 and 11 or 9
    local gridH = floorIdx >= 5 and 5 or 4
    local centerX = math.ceil(gridW / 2)
    local centerY = math.ceil(gridH / 2)
    local targetRooms = math.min(20, effectiveFloor + 6 + rng:Int(1, 3))

    local rooms = {}
    local roomList = {}
    local function addRoom(x, y, tierTag, rType, tierNum)
        local k = keyOf(x, y)
        local r = {
            id = #roomList + 1,
            key = k,
            x = x,
            y = y,
            tierTag = tierTag, -- "S", "1", "2", "3", "SP"
            tier = tierNum or 1,
            type = rType or "normal", -- start|normal|boss|challenge|shop|bloodshop|altar|bonfire|blacksmith|crypt|vault|chest|angel
            state = "locked", -- "locked" | "unlocked" | "cleared"
            challengeType = nil,
            isMimic = false,
            mimicTriggered = false,
            visited = false,
            altarUses = 0,
            bonfireUsed = false,
            blacksmithUsed = false,
            vaultOpened = false,
            chestOpened = false,
            angelClaimed = false,
            cryptPaid = false,
            curses = {},
        }
        rooms[k] = r
        roomList[#roomList + 1] = r
        return r
    end

    -- Start room at center of landscape-friendly dungeon grid (max 4 rows tall on Floors 1..4!)
    local startRoom = addRoom(centerX, centerY, "S", "start", 1)
    startRoom.state = "cleared"
    startRoom.visited = true

    -- Helper to list empty grid slots adjacent to allowed tierTags and optionally excluded from forbidden tierTags
    local function findCandidates(allowedAdj, forbidAdj)
        local list = {}
        for y = 1, gridH do
            for x = 1, gridW do
                if not rooms[keyOf(x, y)] then
                    if isAdjacentToTier(rooms, x, y, allowedAdj) then
                        if (not forbidAdj) or (not isAdjacentToTier(rooms, x, y, forbidAdj)) then
                            list[#list + 1] = { x = x, y = y }
                        end
                    end
                end
            end
        end
        return list
    end

    local t1Count = math.max(3, math.floor(targetRooms * 0.35))
    local t2Count = math.max(3, math.floor(targetRooms * 0.38))
    local t3Count = math.max(2, targetRooms - 1 - t1Count - t2Count)

    -- Grow Tier 1 adjacent to S or 1
    for _ = 1, t1Count do
        local cands = findCandidates({ S = true, ["1"] = true })
        if #cands == 0 then break end
        local pos = rng:Pick(cands)
        addRoom(pos.x, pos.y, "1", "normal", 1)
    end

    -- Grow Tier 2 adjacent to 1 or 2 (prefer not touching S)
    for _ = 1, t2Count do
        local cands = findCandidates({ ["1"] = true, ["2"] = true }, { S = true })
        if #cands == 0 then cands = findCandidates({ ["1"] = true, ["2"] = true }) end
        if #cands == 0 then break end
        local pos = rng:Pick(cands)
        addRoom(pos.x, pos.y, "2", "normal", 2)
    end

    -- Grow Tier 3 adjacent to 2 or 3, NOT touching S or 1
    local tier3Rooms = {}
    for _ = 1, t3Count do
        local cands = findCandidates({ ["2"] = true, ["3"] = true }, { S = true, ["1"] = true })
        if #cands == 0 then cands = findCandidates({ ["2"] = true, ["3"] = true }) end
        if #cands == 0 then break end
        local pos = rng:Pick(cands)
        local r = addRoom(pos.x, pos.y, "3", "normal", 3)
        tier3Rooms[#tier3Rooms + 1] = r
    end

    -- Fallback: ensure at least one Tier 3 room exists for Guardian Boss
    if #tier3Rooms == 0 then
        local farthest = roomList[#roomList]
        farthest.tierTag = "3"
        farthest.tier = 3
        tier3Rooms[1] = farthest
    end

    -- Assign Guardian (Boss) to the farthest Tier 3 room from Start
    table.sort(tier3Rooms, function(a, b)
        local da = math.abs(a.x - centerX) + math.abs(a.y - centerY)
        local db = math.abs(b.x - centerX) + math.abs(b.y - centerY)
        return da > db
    end)
    local bossRoom = tier3Rooms[1]
    bossRoom.type = "boss"
    bossRoom.tier = 3

    -- Protect at least 2 directly adjacent Start neighbors as playable Tier-1 combat rooms
    -- so Floor 1 NEVER soft-locks with only Shop/Chest/Bonfire around Start!
    local startAdj = getNeighbors(rooms, centerX, centerY)
    rng:Shuffle(startAdj)
    local protectedCombat = {}
    local protectCount = math.min(2, math.max(1, #startAdj - 1))
    for i = 1, protectCount do
        local r = startAdj[i]
        if r and r.type == "normal" then
            protectedCombat[r.id] = true
        end
    end

    -- Gather assignable normal rooms (exclude Start, Boss, and protected Tier-1 combat rooms)
    local normalPool = {}
    for _, r in ipairs(roomList) do
        if r.type == "normal" and not protectedCombat[r.id] then
            normalPool[#normalPool + 1] = r
        end
    end
    rng:Shuffle(normalPool)

    local function assignNext(rType, preferTier)
        if #normalPool == 0 then return nil end
        local pickIdx = 1
        if preferTier then
            for i, r in ipairs(normalPool) do
                if r.tier == preferTier then pickIdx = i break end
            end
        end
        local r = table.remove(normalPool, pickIdx)
        r.type = rType
        return r
    end

    -- Mandatory Shop (prefer Tier 1 so player accesses it early!)
    assignNext("shop", 1)

    -- 1 Challenge room (2 on Floor 3+)
    local chCount = effectiveFloor >= 3 and 2 or 1
    for _ = 1, chCount do
        local ch = assignNext("challenge", 2)
        if ch then
            ch.challengeType = rng:Pick(Map.CHALLENGE_TYPES).id
        end
    end

    -- Special rooms with Minato-faithful spawn odds
    if rng:Bool(0.65) then assignNext("altar", 2) end
    if rng:Bool(0.55) then assignNext("bonfire", 1) end
    if opts.hasBrokenShields or rng:Bool(0.50) then assignNext("blacksmith", 2) end
    if rng:Bool(0.60) then assignNext("crypt", 2) end
    if rng:Bool(0.55) then assignNext("bloodshop", 2) end
    if effectiveFloor >= 2 and rng:Bool(0.70) then assignNext("vault", 3) end
    if rng:Bool(0.75) then
        local chest = assignNext("chest", 1)
        if chest then
            chest.isMimic = (not opts.noMimic) and rng:Bool(0.10)
        end
    end

    local m = setmetatable({
        floor = floorIdx,
        effectiveFloor = effectiveFloor,
        info = Map.FloorInfo(floorIdx),
        gridSize = gridW,
        gridW = gridW,
        gridH = gridH,
        center = centerX,
        rooms = rooms,
        roomList = roomList,
        startRoom = startRoom,
        bossRoom = bossRoom,
        currentRoomId = startRoom.id,
        bossDefeated = false,
        angelRoom = nil,
    }, Map)

    -- Unlock start room's 4-cardinal neighbors
    m:UnlockNeighbors(startRoom)
    if opts.compassExtra then
        -- Golden Compass: unlock 1 additional adjacent room around any unlocked room
        for _, r in ipairs(roomList) do
            if r.state == "unlocked" then
                m:UnlockNeighbors(r)
                break
            end
        end
    end

    return m
end

function Map:RoomById(id)
    return self.roomList[id]
end

function Map:RoomAt(x, y)
    return self.rooms[keyOf(x, y)]
end

function Map:UnlockNeighbors(room)
    if not room then return end
    for _, nb in ipairs(getNeighbors(self.rooms, room.x, room.y)) do
        if nb.state == "locked" then
            nb.state = "unlocked"
        end
    end
end

function Map:MarkCleared(room)
    if not room then return end
    room.state = "cleared"
    room.visited = true
    self:UnlockNeighbors(room)
    if room.type == "boss" then
        self.bossDefeated = true
    end
end

-- Spawn AngelGrace adjacent to Boss room if player qualified (Floor 2+, 0 dmg, 0 curses gained)
function Map:TrySpawnAngelGrace()
    if self.angelRoom then return self.angelRoom end
    local bx, by = self.bossRoom.x, self.bossRoom.y
    local gw = self.gridW or self.gridSize or 9
    local gh = self.gridH or self.gridSize or 5
    for _, d in ipairs(DIRS) do
        local nx, ny = bx + d[1], by + d[2]
        if nx >= 1 and nx <= gw and ny >= 1 and ny <= gh and not self.rooms[keyOf(nx, ny)] then
            local r = {
                id = #self.roomList + 1,
                key = keyOf(nx, ny),
                x = nx,
                y = ny,
                tierTag = "SP",
                tier = 3,
                type = "angel",
                state = "unlocked",
                visited = false,
                angelClaimed = false,
                curses = {},
            }
            self.rooms[r.key] = r
            self.roomList[#self.roomList + 1] = r
            self.angelRoom = r
            return r
        end
    end
    return nil
end

function Map:Bounds()
    local minX, maxX, minY, maxY = self.gridSize, 1, self.gridSize, 1
    for _, r in ipairs(self.roomList) do
        if r.x < minX then minX = r.x end
        if r.x > maxX then maxX = r.x end
        if r.y < minY then minY = r.y end
        if r.y > maxY then maxY = r.y end
    end
    return minX, maxX, minY, maxY
end

return Map

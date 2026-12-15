-- Deterministic PRNG (Murmur3-32 scramble + Mulberry32) for reproducible runs & zero-guess boards.
local RNG = {}
RNG.__index = RNG

local MASK32 = 0xFFFFFFFF

function RNG.Scramble(x)
    x = math.floor(tonumber(x) or 0) & MASK32
    x = (x ~ (x >> 16)) & MASK32
    x = (x * 0x7FEB352D) & MASK32
    x = (x ~ (x >> 15)) & MASK32
    x = (x * 0x846CA68B) & MASK32
    x = (x ~ (x >> 16)) & MASK32
    return x
end

function RNG.HashString(str)
    str = tostring(str or "SHADOW")
    local h = 2166136261
    for i = 1, #str do
        h = (h ~ str:byte(i)) & MASK32
        h = (h * 16777619) & MASK32
    end
    return RNG.Scramble(h)
end

function RNG.StageSeed(runSeed, floorIdx, stageIdx, salt)
    local a = RNG.Scramble((runSeed or 1) + (floorIdx or 1) * 7919)
    local b = RNG.Scramble(a ~ ((stageIdx or 1) * 104729 + (salt or 0) * 3571))
    return b
end

function RNG.New(seed)
    local s
    if type(seed) == "string" then
        s = RNG.HashString(seed)
    else
        s = RNG.Scramble(seed or os.time())
    end
    if s == 0 then s = 0x9E3779B9 end
    return setmetatable({ state = s }, RNG)
end

-- Returns float in [0, 1)
function RNG:Next()
    self.state = (self.state + 0x6D2B79F5) & MASK32
    local t = self.state
    t = ((t ~ (t >> 15)) * (t | 1)) & MASK32
    t = (t ~ (t + (((t ~ (t >> 7)) * (t | 61)) & MASK32))) & MASK32
    local r = (t ~ (t >> 14)) & MASK32
    return r / 4294967296.0
end

function RNG:Int(minVal, maxVal)
    if not maxVal then
        maxVal = minVal
        minVal = 1
    end
    if maxVal <= minVal then return minVal end
    return minVal + math.floor(self:Next() * (maxVal - minVal + 1))
end

function RNG:Float(minVal, maxVal)
    return minVal + self:Next() * (maxVal - minVal)
end

function RNG:Bool(prob)
    return self:Next() < (prob or 0.5)
end

function RNG:Pick(list)
    if not list or #list == 0 then return nil end
    return list[self:Int(1, #list)]
end

function RNG:Shuffle(list)
    for i = #list, 2, -1 do
        local j = self:Int(1, i)
        list[i], list[j] = list[j], list[i]
    end
    return list
end

function RNG:WeightedPick(items, weightFn)
    if not items or #items == 0 then return nil end
    local total = 0
    local weights = {}
    for i = 1, #items do
        local w = math.max(0, weightFn and weightFn(items[i], i) or (items[i].weight or 1))
        weights[i] = w
        total = total + w
    end
    if total <= 0 then return self:Pick(items) end
    local roll = self:Next() * total
    local acc = 0
    for i = 1, #items do
        acc = acc + weights[i]
        if roll < acc then return items[i], i end
    end
    return items[#items], #items
end

return RNG

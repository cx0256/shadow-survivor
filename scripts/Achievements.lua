-- TapTap native achievement integration. Strictly client-side sdk APIs,
-- single persistent listener, and local deduplication before上报.
---@class AchievementsAPI
---@field List string[]
---@field SetHost fun(host?: table)
---@field Init fun()
---@field Shutdown fun()
---@field Unlock fun(g: table, id: string): boolean
---@field EvaluateFinish fun(g: table, cleared: boolean)
---@field CanShowNative fun(): boolean
---@field ShowNative fun(): boolean
local Achievements={}

Achievements.List={
    "first_fuse",
    "first_evolve",
    "first_clear",
    "three_exits",
    "clear_sword_cleave",
    "clear_sword_breaker",
    "clear_bow_base",
    "clear_staff_base",
    "five_perfect_dodges",
    "clear_wave_risk",
    "clear_guard_win",
    "clear_all_contracts",
}

local VALID={}
for _,id in ipairs(Achievements.List) do VALID[id]=true end

local injectedHost=nil
local registered=false

local function hostSdk()
    return injectedHost or _G.sdk
end

local listener={
    onSuccess=function(result)
        if type(result)=="table" then
            print("[Achievement] unlocked="..tostring(result.achievementId or "").." type="..tostring(result.achievementType or "normal"))
        end
    end,
    onFailure=function(code,err)
        local msg=type(err)=="table" and tostring(err.message or "") or ""
        print("[Achievement] failure code="..tostring(code).." msg="..msg)
    end,
}

---@param host? table
function Achievements.SetHost(host)
    if registered then Achievements.Shutdown() end
    injectedHost=host
end

function Achievements.Init()
    if registered then return end
    local h=hostSdk()
    if not h or type(h.RegisterAchievementListener)~="function" then return end
    if type(h.SetAchievementToastEnabled)=="function" then
        pcall(h.SetAchievementToastEnabled,h,true)
    end
    local ok=pcall(h.RegisterAchievementListener,h,listener)
    if ok then registered=true end
end

function Achievements.Shutdown()
    if not registered then return end
    local h=hostSdk()
    if h and type(h.UnregisterAchievementListener)=="function" then
        pcall(h.UnregisterAchievementListener,h)
    end
    registered=false
end

---@param g table
---@param id string
---@return boolean
function Achievements.Unlock(g,id)
    if not VALID[id] or type(g)~="table" or type(g.save)~="table" then return false end
    local journal=g.save.journal
    if type(journal)~="table" then return false end
    journal.achievements=journal.achievements or {}
    if journal.achievements[id] then return false end
    journal.achievements[id]=true
    g.saveDirty=true
    local h=hostSdk()
    if h and type(h.UnlockAchievement)=="function" then
        pcall(h.UnlockAchievement,h,id)
    end
    return true
end

---@param g table
---@param cleared boolean
function Achievements.EvaluateFinish(g,cleared)
    if (g.perfectDodges or 0)>=5 then
        Achievements.Unlock(g,"five_perfect_dodges")
    end
    if not cleared then return end
    Achievements.Unlock(g,"first_clear")
    local core=g.recipeUnlocks and g.recipeUnlocks[1]
    if core and g.weaponEvolutions and g.weaponEvolutions[core.kind] then
        local status=g:RecipeStatus(core.kind,core.route)
        if status.unlocked and status.tier>0 then
            local coreMap={
                ["1_cleave"]="clear_sword_cleave",
                ["1_breaker"]="clear_sword_breaker",
                ["2_base"]="clear_bow_base",
                ["3_base"]="clear_staff_base",
            }
            local achId=coreMap[core.kind.."_"..tostring(status.route or "base")]
            if achId then Achievements.Unlock(g,achId) end
        end
    end
    if (g.riskGold or 0)>0 then Achievements.Unlock(g,"clear_wave_risk") end
    if (g.challengeWins or 0)>0 then Achievements.Unlock(g,"clear_guard_win") end
    local c=g.save.journal.contracts
    if c and (c.scarce or 0)>0 and (c.hunters or 0)>0 and (c.elite or 0)>0 then
        Achievements.Unlock(g,"clear_all_contracts")
    end
end

---@return boolean
function Achievements.CanShowNative()
    local h=hostSdk()
    return h~=nil and type(h.ShowAchievements)=="function"
end

---@return boolean
function Achievements.ShowNative()
    local h=hostSdk()
    if not Achievements.CanShowNative() or not h then return false end
    return pcall(h.ShowAchievements,h)
end

return Achievements

-- 28-day rotating seasonal affixes, prestige tier badges, and season leaderboard.
-- Purely opt-in via g.seasonMode so standard/contract/daily rules stay deterministic.
---@class SeasonPassAPI
---@field Affixes table[]
---@field Ranks table[]
---@field Current fun(timestamp?: number): table
---@field Toggle fun(g: table): boolean
---@field FrenzyMax fun(g: table): number
---@field InterestCap fun(g: table): number
---@field RankInfo fun(points: number): table
---@field CalcRunPoints fun(g: table, cleared: boolean): number
---@field Settle fun(g: table, cleared: boolean): number?
local SeasonPass={}
---@type CloudSyncAPI
local CloudSync=require "CloudSync"

-- Anchor: 2026-11-02 00:00:00 UTC+8 (1793548800 UTC)
local EPOCH_UTC8=1793548800
local SEASON_SECONDS=28*86400

SeasonPass.Affixes={
    {
        key="blood_hunt",
        name="血月狂猎",
        short="狂猎",
        desc="引燃能量上限由 8 降至 6；击败精英或首领回复 8 点生命。",
    },
    {
        key="ember_storm",
        name="余烬风暴",
        short="余烬",
        desc="所有攻击附带 +4/秒灼烧；每波开战额外获得 +4 材料。",
    },
    {
        key="swift_counter",
        name="疾影反击",
        short="疾影",
        desc="翻滚冷却缩短 15%；完美闪避反击窗口延长至 2.8 秒。",
    },
    {
        key="golden_pact",
        name="黄金契约",
        short="黄金",
        desc="开局自带 10 材料；波末储备利息上限由 +8 提升至 +12。",
    },
}

SeasonPass.Ranks={
    {min=0,    title="见习猎影"},
    {min=300,  title="破阵契约者"},
    {min=900,  title="暗影执政官"},
    {min=2000, title="深渊主宰"},
}

---@param timestamp? number
---@return table
function SeasonPass.Current(timestamp)
    local now=(timestamp or os.time())
    local elapsed=math.max(0,now-EPOCH_UTC8)
    local index=math.floor(elapsed/SEASON_SECONDS)+1
    local affix=SeasonPass.Affixes[((index-1)%#SeasonPass.Affixes)+1]
    local daysLeft=math.max(1,math.ceil(((index*SEASON_SECONDS)-elapsed)/86400))
    return {
        number=index,
        id="S"..tostring(index),
        key=affix.key,
        name="S"..tostring(index).." · "..affix.name,
        short=affix.short,
        desc=affix.desc,
        daysLeft=daysLeft,
    }
end

---@param g table
---@return boolean
function SeasonPass.Toggle(g)
    if g.state~="title" then return false end
    g.seasonMode=not g.seasonMode
    if g.seasonMode then
        g.dailyMode=false
        g.seasonConfig=SeasonPass.Current()
    else
        g.seasonConfig=nil
    end
    return true
end

---@param g table
---@return string?
function SeasonPass.ActiveKey(g)
    if not g or not g.seasonMode then return nil end
    local cfg=g.seasonConfig or SeasonPass.Current()
    return cfg and cfg.key or nil
end

---@param g table
---@return number
function SeasonPass.FrenzyMax(g)
    return SeasonPass.ActiveKey(g)=="blood_hunt" and 6 or 8
end

---@param g table
---@return number
function SeasonPass.InterestCap(g)
    return SeasonPass.ActiveKey(g)=="golden_pact" and 12 or 8
end

---@param points number
---@return table
function SeasonPass.RankInfo(points)
    local pts=math.max(0,math.floor(tonumber(points) or 0))
    local current=SeasonPass.Ranks[1]
    local nextRank=nil
    for i,r in ipairs(SeasonPass.Ranks) do
        if pts>=r.min then
            current=r
            nextRank=SeasonPass.Ranks[i+1]
        end
    end
    return {
        points=pts,
        title=current.title,
        nextTitle=nextRank and nextRank.title or nil,
        nextMin=nextRank and nextRank.min or nil,
    }
end

---@param g table
---@param cleared boolean
---@return number
function SeasonPass.CalcRunPoints(g,cleared)
    local wave=g.wave or 0
    local endlessBonus=math.max(0,wave-8)*90
    local clearBonus=cleared and 200 or 0
    local killBonus=math.min(120,g.kills or 0)
    return math.max(0,wave*40+clearBonus+endlessBonus+killBonus)
end

---@param g table
---@param cleared boolean
---@return number?
function SeasonPass.Settle(g,cleared)
    if not g.seasonMode and not g.endlessMode then return nil end
    local cfg=g.seasonConfig or SeasonPass.Current()
    local journal=g.save and g.save.journal
    if not journal then return nil end
    journal.seasonPoints=journal.seasonPoints or {}
    local gained=SeasonPass.CalcRunPoints(g,cleared)
    if g.endlessMode and g.seasonSettledAt8 then
        gained=math.max(0,gained-g.seasonSettledAt8)
    end
    local total=math.min(10000000,(journal.seasonPoints[cfg.id] or 0)+gained)
    journal.seasonPoints[cfg.id]=total
    g.lastSeasonGain=gained
    g.saveDirty=true
    g.journalRevision=(g.journalRevision or 0)+1
    CloudSync.SubmitSeasonPoints(cfg.id,total)
    return total
end

return SeasonPass

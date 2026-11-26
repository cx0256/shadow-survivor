-- Daily fixed-seed challenge mode and UTC+8 leaderboard integration.
---@class DailyTrialAPI
---@field DateKey fun(timestamp?: number): string
---@field Config fun(dateKey?: string): table
---@field Prepare fun(g: table, dateKey?: string): table
---@field Score fun(g: table): number
---@field Settle fun(g: table): number?
---@field RefreshLeaderboard fun(g: table)
local DailyTrial={}
local Content=require "RunContent"
---@type CloudSyncAPI
local CloudSync=require "CloudSync"

---@param timestamp? number
---@return string
function DailyTrial.DateKey(timestamp)
    local t=os.date("!*t",(timestamp or os.time())+8*3600)
    return string.format("%04d%02d%02d",t.year,t.month,t.day)
end

---@param dateKey? string
---@return table
function DailyTrial.Config(dateKey)
    local key=type(dateKey)=="string" and #dateKey==8 and dateKey:match("^%d+$") and dateKey or DailyTrial.DateKey()
    local numeric=tonumber(key) or 20261126
    local seed=numeric*13+7
    local arena=(seed%#Content.Arenas)+1
    local contract=(math.floor(seed/3)%#Content.Contracts)+1
    local starter=(math.floor(seed/7)%3)+1
    return {
        dateKey=key,
        seed=seed,
        arena=arena,
        contract=contract,
        starter=starter,
        title="今日暗影试炼 · "..key:sub(1,4).."-"..key:sub(5,6).."-"..key:sub(7,8),
    }
end

---@param g table
---@param dateKey? string
---@return table
function DailyTrial.Prepare(g,dateKey)
    local cfg=DailyTrial.Config(dateKey)
    g.dailyMode=true
    g.dailyConfig=cfg
    g.dailyScore=0
    g.dailyNewBest=false
    g.arena=cfg.arena
    g.contract=cfg.contract
    g.starter=cfg.starter
    g.weapon=cfg.starter
    g.role=1
    g.theme=1
    return cfg
end

---@param g table
---@return number
function DailyTrial.Score(g)
    local base=(g.state=="win") and 1000 or ((g.wave or 0)*100)
    local bonus=math.floor((g.trialTimeSaved or 0)*3)
        +(g.challengeWins or 0)*120
        +((g.riskGold or 0)>0 and 150 or 0)
        +(g.perfectDodges or 0)*25
        +math.min(300,g.kills or 0)
    local penalty=math.min(400,math.floor(g.damageTaken or 0))
    return math.max(0,base+bonus-penalty)
end

---@param g table
---@return number?
function DailyTrial.Settle(g)
    if not g.dailyMode or not g.dailyConfig then return nil end
    local key=g.dailyConfig.dateKey
    local score=DailyTrial.Score(g)
    g.dailyScore=score
    local dailyBest=g.save.journal.dailyBest
    local prev=dailyBest[key] or 0
    if score>prev then
        dailyBest[key]=score
        g.dailyNewBest=true
        g.saveDirty=true
        g.journalRevision=(g.journalRevision or 0)+1
        CloudSync.SubmitDailyScore(key,score)
    else
        g.dailyNewBest=false
    end
    return score
end

---@param g table
function DailyTrial.RefreshLeaderboard(g)
    local cfg=DailyTrial.Config()
    g.dailyBoardLoading=true
    g.dailyBoardStatus=CloudSync.Available() and "正在拉取今日榜单…" or "离线或未登录状态：本地记录今日最高分"
    g.dailyBoard=g.dailyBoard or {}
    g.dailyBoardRevision=(g.dailyBoardRevision or 0)+1
    if not CloudSync.Available() then
        g.dailyBoardLoading=false
        return
    end
    CloudSync.FetchDailyRank(cfg.dateKey,20,function(list)
        g.dailyBoardLoading=false
        g.dailyBoard=list or {}
        g.dailyBoardStatus=#g.dailyBoard>0 and ("今日上榜 "..#g.dailyBoard.." 位契约者") or "今日榜单暂无记录，快来争抢榜首"
        g.dailyBoardRevision=(g.dailyBoardRevision or 0)+1
    end)
end

return DailyTrial

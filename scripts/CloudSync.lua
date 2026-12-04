-- Cross-device cloud progress sync and daily leaderboard client wrapper.
-- Uses UrhoX clientCloud and GetUserNickname; degrades cleanly offline or in tests.
---@class CloudSyncAPI
---@field SetHost fun(cloudHost: table?, nicknameFn?: function)
---@field Available fun(): boolean
---@field MergeProgress fun(localSave: table, cloudSave: table): table
---@field LoadProgress fun(callback: fun(progress: table?))
---@field SaveProgress fun(save: table, callback?: fun(ok: boolean))
---@field SubmitDailyScore fun(dateKey: string, score: number, callback?: fun(ok: boolean))
---@field FetchDailyRank fun(dateKey: string, topN: number, callback: fun(list: table[]))
---@field SubmitEndlessWave fun(wave: number, callback?: fun(ok: boolean))
---@field SubmitSeasonPoints fun(seasonId: string, points: number, callback?: fun(ok: boolean))
local CloudSync={}
local ProgressSave=require "ProgressSave"

local injectedCloud=nil
local injectedNickname=nil
local PROGRESS_KEY="shadow_progress_v1"

local function cloudHost()
    return injectedCloud or _G.clientCloud
end

local function nicknameHost()
    return injectedNickname or _G.GetUserNickname
end

local function safeNum(v,max)
    if type(v)~="number" or v~=v or tostring(v):lower():find("nan",1,true) then return 0 end
    if v<=0 then return 0 end
    if max and v>=max then return max end
    if v>=100000000 then return 100000000 end
    return math.floor(v)
end

---@param cloudHost table?
---@param nicknameFn? function
function CloudSync.SetHost(cloudHost,nicknameFn)
    injectedCloud=cloudHost
    injectedNickname=nicknameFn
end

---@return boolean
function CloudSync.Available()
    local c=cloudHost()
    return c~=nil and type(c.Set)=="function" and type(c.SetInt)=="function"
        and type(c.Get)=="function" and type(c.GetRankList)=="function"
end

---@param localSave table
---@param cloudSave table
---@return table
function CloudSync.MergeProgress(localSave,cloudSave)
    local a=type(localSave)=="table" and localSave or {}
    local b=type(cloudSave)=="table" and cloudSave or {}
    local ja=ProgressSave.NormalizeJournal(a.journal)
    local jb=ProgressSave.NormalizeJournal(b.journal)
    local merged={
        gold=math.max(safeNum(a.gold),safeNum(b.gold)),
        runs=math.max(safeNum(a.runs),safeNum(b.runs)),
        clears=math.max(safeNum(a.clears),safeNum(b.clears)),
        kills=math.max(safeNum(a.kills),safeNum(b.kills)),
        bestFloor=math.max(safeNum(a.bestFloor,5),safeNum(b.bestFloor,5)),
        hp=math.max(safeNum(a.hp,5),safeNum(b.hp,5)),
        atk=math.max(safeNum(a.atk,5),safeNum(b.atk,5)),
        bestWave=math.max(safeNum(a.bestWave,8),safeNum(b.bestWave,8)),
        journal=ProgressSave.NormalizeJournal({}),
    }
    local jm=merged.journal
    for _,id in ipairs(ProgressSave.CoreKeys) do
        jm.cores[id]={
            formed=(ja.cores[id] and ja.cores[id].formed) or (jb.cores[id] and jb.cores[id].formed) or false,
            clears=math.max(ja.cores[id] and ja.cores[id].clears or 0, jb.cores[id] and jb.cores[id].clears or 0),
        }
    end
    for _,id in ipairs(ProgressSave.RoleKeys) do
        jm.roles[id]=math.max(ja.roles[id] or 0, jb.roles[id] or 0)
    end
    for _,id in ipairs(ProgressSave.ContractKeys) do
        jm.contracts[id]=math.max(ja.contracts[id] or 0, jb.contracts[id] or 0)
    end
    for id,v in pairs(ja.themes) do jm.themes[id]=math.max(v or 0, jb.themes[id] or 0) end
    for id,v in pairs(jb.themes) do jm.themes[id]=math.max(jm.themes[id] or 0, v or 0) end
    jm.arenas.dungeon=math.max(ja.arenas.dungeon or 0, jb.arenas.dungeon or 0)
    jm.arenas.gallery=math.max(ja.arenas.gallery or 0, jb.arenas.gallery or 0)
    jm.feats.threeExits=(ja.feats.threeExits==true) or (jb.feats.threeExits==true)
    jm.feats.guard=(ja.feats.guard==true) or (jb.feats.guard==true)
    jm.feedbackPrompted=math.min(2,math.max(ja.feedbackPrompted or 0, jb.feedbackPrompted or 0))
    jm.lastFeedback=(ja.lastFeedback~="" and ja.lastFeedback) or jb.lastFeedback or ""
    for id,ok in pairs(ja.achievements) do if ok then jm.achievements[id]=true end end
    for id,ok in pairs(jb.achievements) do if ok then jm.achievements[id]=true end end
    for d,s in pairs(ja.dailyBest) do jm.dailyBest[d]=math.max(jm.dailyBest[d] or 0, s or 0) end
    for d,s in pairs(jb.dailyBest) do jm.dailyBest[d]=math.max(jm.dailyBest[d] or 0, s or 0) end
    jm.bestEndlessWave=math.max(ja.bestEndlessWave or 0, jb.bestEndlessWave or 0)
    for k,pts in pairs(ja.seasonPoints or {}) do jm.seasonPoints[k]=math.max(jm.seasonPoints[k] or 0, pts or 0) end
    for k,pts in pairs(jb.seasonPoints or {}) do jm.seasonPoints[k]=math.max(jm.seasonPoints[k] or 0, pts or 0) end
    jm.upgrades.hp=math.max((ja.upgrades and ja.upgrades.hp) or 0,(jb.upgrades and jb.upgrades.hp) or 0)
    jm.upgrades.atk=math.max((ja.upgrades and ja.upgrades.atk) or 0,(jb.upgrades and jb.upgrades.atk) or 0)
    jm.upgrades.speed=math.max((ja.upgrades and ja.upgrades.speed) or 0,(jb.upgrades and jb.upgrades.speed) or 0)
    jm.upgrades.greed=math.max((ja.upgrades and ja.upgrades.greed) or 0,(jb.upgrades and jb.upgrades.greed) or 0)
    return merged
end

---@param callback fun(progress: table?)
function CloudSync.LoadProgress(callback)
    if type(callback)~="function" then return end
    local c=cloudHost()
    if not CloudSync.Available() or not c then callback(nil) return end
    local ok=pcall(c.Get,c,PROGRESS_KEY,{
        ok=function(values)
            local saved=type(values)=="table" and values[PROGRESS_KEY] or nil
            callback(type(saved)=="table" and saved or nil)
        end,
        error=function() callback(nil) end,
        timeout=function() callback(nil) end,
    })
    if not ok then callback(nil) end
end

---@param save table
---@param callback? fun(ok: boolean)
function CloudSync.SaveProgress(save,callback)
    local c=cloudHost()
    if not CloudSync.Available() or not c or type(save)~="table" then
        if callback then callback(false) end
        return
    end
    local ok=pcall(c.Set,c,PROGRESS_KEY,save,{
        ok=function() if callback then callback(true) end end,
        error=function() if callback then callback(false) end end,
        timeout=function() if callback then callback(false) end end,
    })
    if not ok and callback then callback(false) end
end

---@param dateKey string
---@param score number
---@param callback? fun(ok: boolean)
function CloudSync.SubmitDailyScore(dateKey,score,callback)
    local c=cloudHost()
    if not CloudSync.Available() or not c or type(dateKey)~="string" or dateKey=="" then
        if callback then callback(false) end
        return
    end
    local key="daily_"..dateKey
    local ok=pcall(c.SetInt,c,key,math.max(0,math.floor(score or 0)),{
        ok=function() if callback then callback(true) end end,
        error=function() if callback then callback(false) end end,
        timeout=function() if callback then callback(false) end end,
    })
    if not ok and callback then callback(false) end
end

---@param wave number
---@param callback? fun(ok: boolean)
function CloudSync.SubmitEndlessWave(wave,callback)
    local c=cloudHost()
    if not CloudSync.Available() or not c then
        if callback then callback(false) end
        return
    end
    local ok=pcall(c.SetInt,c,"endless_best",math.max(0,math.floor(wave or 0)),{
        ok=function() if callback then callback(true) end end,
        error=function() if callback then callback(false) end end,
        timeout=function() if callback then callback(false) end end,
    })
    if not ok and callback then callback(false) end
end

---@param seasonId string
---@param points number
---@param callback? fun(ok: boolean)
function CloudSync.SubmitSeasonPoints(seasonId,points,callback)
    local c=cloudHost()
    if not CloudSync.Available() or not c or type(seasonId)~="string" or seasonId=="" then
        if callback then callback(false) end
        return
    end
    local ok=pcall(c.SetInt,c,"season_"..seasonId,math.max(0,math.floor(points or 0)),{
        ok=function() if callback then callback(true) end end,
        error=function() if callback then callback(false) end end,
        timeout=function() if callback then callback(false) end end,
    })
    if not ok and callback then callback(false) end
end

---@param dateKey string
---@param topN number
---@param callback fun(list: table[])
function CloudSync.FetchDailyRank(dateKey,topN,callback)
    if type(callback)~="function" then return end
    local c=cloudHost()
    if not CloudSync.Available() or not c or type(dateKey)~="string" or dateKey=="" then
        callback({})
        return
    end
    local key="daily_"..dateKey
    local ok=pcall(c.GetRankList,c,key,0,topN or 20,{
        ok=function(rankList)
            if type(rankList)~="table" or #rankList==0 then callback({}) return end
            local entries,userIds={},{}
            local myId=c.userId or (_G.GetUserId and _G.GetUserId())
            for i,item in ipairs(rankList) do
                local uid=item.userId or item.player
                local sc=item.iscore and item.iscore[key] or 0
                entries[#entries+1]={
                    rank=i,
                    userId=uid,
                    nickname="契约者 #"..tostring(uid or i),
                    score=sc,
                    isMe=myId~=nil and uid==myId,
                }
                if uid~=nil then userIds[#userIds+1]=uid end
            end
            local nickFn=nicknameHost()
            if #userIds==0 or type(nickFn)~="function" then
                callback(entries)
                return
            end
            local nOk=pcall(nickFn,{
                userIds=userIds,
                onSuccess=function(nicknames)
                    local map={}
                    if type(nicknames)=="table" then
                        for _,info in ipairs(nicknames) do
                            if info.userId~=nil and type(info.nickname)=="string" and info.nickname~="" then
                                map[info.userId]=info.nickname
                            end
                        end
                    end
                    for _,row in ipairs(entries) do
                        if row.userId~=nil and map[row.userId] then row.nickname=map[row.userId] end
                    end
                    callback(entries)
                end,
                onError=function() callback(entries) end,
            })
            if not nOk then callback(entries) end
        end,
        error=function() callback({}) end,
        timeout=function() callback({}) end,
    })
    if not ok then callback({}) end
end

return CloudSync

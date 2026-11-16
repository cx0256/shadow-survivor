local ProgressSave={}
---@type RunContentAPI
local Content=require "RunContent"
---@class JournalCoreRecord
---@field formed boolean
---@field clears number
---@class JournalProgress
---@field version number
---@field cores table<string, JournalCoreRecord>
---@field roles table<string, number>
---@field arenas table<string, number>
---@field feats table<string, boolean>
---@field contracts table<string, number>
---@field themes table<string, number>

-- Stable save keys, independent of translated recipe/role names.
ProgressSave.CoreKeys={"sword_cleave","sword_breaker","bow_base","staff_base"}
ProgressSave.RoleKeys={"balanced","guard","ranger","scavenger"}
---@type string[]
ProgressSave.ContractKeys={}
for i=2,#Content.Contracts do ProgressSave.ContractKeys[#ProgressSave.ContractKeys+1]=Content.Contracts[i].id end
local function object(value) return type(value)=="table" and value or {} end
local function count(value)
    if type(value)~="number" or value~=value then return 0 end
    -- Some native math builds do not preserve NaN comparison semantics.
    -- Reject its text representation before floor can produce an integer sentinel.
    if tostring(value):lower():find("nan",1,true) then return 0 end
    if value<=0 then return 0 end
    if value>=1000000 then return 1000000 end
    return math.floor(value)
end

---@param value any
---@return JournalProgress
function ProgressSave.NormalizeJournal(value)
    value=object(value)
    local cores,roles,arenas,feats=object(value.cores),object(value.roles),object(value.arenas),object(value.feats)
    ---@type JournalProgress
    local journal={version=1,cores={},roles={},arenas={},feats={},contracts={},themes={}}
    for _,id in ipairs(ProgressSave.CoreKeys) do
        local entry=object(cores[id])
        local clears=count(entry.clears)
        journal.cores[id]={formed=entry.formed==true or clears>0,clears=clears}
    end
    for _,id in ipairs(ProgressSave.RoleKeys) do journal.roles[id]=count(roles[id]) end
    local contracts=object(value.contracts)
    for _,id in ipairs(ProgressSave.ContractKeys) do journal.contracts[id]=count(contracts[id]) end
    local themes=object(value.themes)
    for i=2,#Content.Themes do
        local id=Content.Themes[i].id
        journal.themes[id]=count(themes[id])
    end
    journal.arenas.dungeon=count(arenas.dungeon) journal.arenas.gallery=count(arenas.gallery)
    journal.feats.threeExits=feats.threeExits==true
    journal.feats.guard=feats.guard==true
    return journal
end

function ProgressSave.Goals(journal)
    local clears,roles=0,0
    for _,id in ipairs(ProgressSave.CoreKeys) do if journal.cores[id].clears>0 then clears=clears+1 end end
    for _,id in ipairs(ProgressSave.RoleKeys) do if journal.roles[id]>0 then roles=roles+1 end end
    local goals={}
    local function add(id,name,desc,value,target)
        goals[#goals+1]={id=id,name=name,desc=desc,value=math.min(value,target),target=target,done=value>=target}
    end
    for i,name in ipairs({"血月回斩","破阵重斩","追魂弹射","余烬蔓延"}) do
        local id=ProgressSave.CoreKeys[i]
        add(id,"成型 · "..name,"在商店激活此核心",journal.cores[id].formed and 1 or 0,1)
    end
    add("twoCores","两种打法","分别携带两种已激活核心的武器通关",clears,2)
    add("threeExits","捷径熟手","一局中主动撤离至少 3 波",journal.feats.threeExits and 1 or 0,1)
    add("guard","迎战告捷","在本波结束前击败整组护卫",journal.feats.guard and 1 or 0,1)
    add("gallery","回廊生还","在断柱回廊通关",journal.arenas.gallery>0 and 1 or 0,1)
    add("twoRoles","不同契约","分别使用两位契约者通关",roles,2)
    return goals
end

local function activeCore(g)
    local core=g.recipeUnlocks[1]
    if not core or not g.weaponEvolutions[core.kind] then return nil end
    local status=g:RecipeStatus(core.kind,core.route)
    if not status.unlocked or status.tier<=0 then return nil end
    if core.kind==1 then return status.route=="breaker" and "sword_breaker" or "sword_cleave" end
    return core.kind==2 and "bow_base" or core.kind==3 and "staff_base" or nil
end

-- Record observed actions immediately, so a later retry does not discard them.
-- Wins are counted once and require the core's weapon to be equipped at finish.
function ProgressSave.RecordJournal(g,event)
    if event~="core" and event~="feat" and event~="finish" then return false end
    if event=="finish" and (not g.settled or g.journalSettled) then return false end
    local journal=g.save.journal
    local before=ProgressSave.Goals(journal)
    local changed=false
    local id=activeCore(g)
    if event=="core" and id and not journal.cores[id].formed then
        journal.cores[id].formed=true changed=true
    end
    if (g.trialExits or 0)>=3 and not journal.feats.threeExits then
        journal.feats.threeExits=true changed=true
    end
    if g.challengeWins>0 and not journal.feats.guard then journal.feats.guard=true changed=true end
    if event=="finish" then
        g.journalSettled=true
        if g.state=="win" then
            local role=ProgressSave.RoleKeys[g.role]
            if role then journal.roles[role]=count(journal.roles[role]+1) end
            local arena=g.arena==2 and "gallery" or "dungeon"
            journal.arenas[arena]=count(journal.arenas[arena]+1)
            local contract=ProgressSave.ContractKeys[g.contract-1]
            if contract then journal.contracts[contract]=count(journal.contracts[contract]+1) end
            local theme=Content.Themes[g.theme]
            if theme and theme.arena==g.arena then journal.themes[theme.id]=count(journal.themes[theme.id]+1) end
            if id then
                journal.cores[id].formed=true
                journal.cores[id].clears=count(journal.cores[id].clears+1)
            end
            changed=true
        end
    end
    if changed then
        local after=ProgressSave.Goals(journal)
        for i,goal in ipairs(after) do
            if goal.done and not before[i].done then g.journalNewGoals[#g.journalNewGoals+1]=goal.name end
        end
        g.saveDirty=true g.journalRevision=g.journalRevision+1
    end
    return changed
end

local function read(path)
    if not fileSystem:FileExists(path) then return nil end
    local file=File(path,FILE_READ)
    if not file or not file:IsOpen() then return nil end
    local text=file:ReadString()
    file:Close()
    return text
end

local function decode(text)
    if not text then return nil end
    local ok,value=pcall(cjson.decode,text)
    if ok and type(value)=="table" then return value end
end

-- JSON crosses runtimes as doubles even where Lua also has integer values.
-- Beyond this range, generation+1 may equal generation and overwrite the
-- newest slot instead of alternating. Reject NaN before native comparisons.
local MAX_GENERATION=9007199254740991
local function validGeneration(value)
    return type(value)=="number" and not tostring(value):lower():find("nan",1,true)
        and value>=0 and value<=MAX_GENERATION and value%1==0
end

function ProgressSave.Load(path)
    local newest,generation=nil,0
    for slot=0,1 do
        local value=decode(read(path.."."..slot))
        if value and validGeneration(value.generation) and value.generation>generation
            and value.generation%2==slot
            and type(value.progress)=="table" and type(value.progress.runs)=="number" then
            newest,generation=value.progress,value.generation
        end
    end
    return newest or decode(read(path)) or {},generation
end

function ProgressSave.Write(path,progress,generation)
    if not validGeneration(generation) then return nil,"invalid_generation" end
    if generation>=MAX_GENERATION then return nil,"generation_exhausted" end
    local nextGeneration=generation+1
    -- Write the other slot, leaving the newest known-good save untouched.
    local destination=path.."."..(nextGeneration%2)
    local text=cjson.encode({generation=nextGeneration,progress=progress})
    local file=File(destination,FILE_WRITE)
    if not file or not file:IsOpen() then return nil,"open_failed" end
    local written=file:WriteString(text)
    file:Close()
    if not written then return nil,"write_failed" end
    if read(destination)~=text then return nil,"verify_failed" end
    return nextGeneration
end

return ProgressSave

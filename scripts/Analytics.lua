-- Host-safe funnel telemetry wrapper. Uses TapDB sdk:LogEvent on embedded
-- mobile hosts and allows adapter injection for tests or WeChat port.
---@class AnalyticsAPI
---@field VERSION string
---@field SetAdapter fun(fn?: fun(name: string, props: table))
---@field Init fun(g: table)
---@field ResetRun fun(g: table)
---@field Track fun(g: table, name: string, props?: table, onceKey?: string): boolean, string?
local Analytics={VERSION="V-1.1.0"}
local customAdapter=nil

local function isFiniteNumber(v)
    if type(v)~="number" or v~=v then return false end
    if v==math.huge or v==-math.huge then return false end
    local text=tostring(v):lower()
    return not text:find("nan",1,true) and not text:find("inf",1,true)
end

local function sanitize(props)
    local clean={}
    if type(props)~="table" then return clean end
    for k,v in pairs(props) do
        if type(k)=="string" and k~="" then
            local tv=type(v)
            if tv=="string" or tv=="boolean" then
                clean[k]=v
            elseif isFiniteNumber(v) then
                clean[k]=v
            end
        end
    end
    return clean
end

---@param fn? fun(name: string, props: table)
function Analytics.SetAdapter(fn)
    customAdapter=type(fn)=="function" and fn or nil
end

---@param g table
function Analytics.Init(g)
    if type(g)~="table" then return end
    g.analyticsRunId=g.analyticsRunId or 0
    g._analyticsOnce=g._analyticsOnce or {}
    g.analyticsLog=g.analyticsLog or {}
end

---@param g table
function Analytics.ResetRun(g)
    if type(g)~="table" then return end
    g.analyticsRunId=(g.analyticsRunId or 0)+1
    g._analyticsOnce={}
    g.analyticsLog=g.analyticsLog or {}
end

---@param g table
---@param name string
---@param props? table
---@param onceKey? string
---@return boolean, string?
function Analytics.Track(g,name,props,onceKey)
    if type(name)~="string" or name=="" then return false,"invalid_name" end
    if g and onceKey then
        g._analyticsOnce=g._analyticsOnce or {}
        if g._analyticsOnce[onceKey] then return false,"duplicate" end
        g._analyticsOnce[onceKey]=true
    end
    local clean=sanitize(props)
    if clean.ver==nil then clean.ver=Analytics.VERSION end
    if clean.run_id==nil then clean.run_id=g and g.analyticsRunId or 0 end
    if g then
        g.analyticsLog=g.analyticsLog or {}
        g.analyticsLog[#g.analyticsLog+1]={name=name,props=clean}
        while #g.analyticsLog>40 do table.remove(g.analyticsLog,1) end
    end
    if customAdapter then
        pcall(customAdapter,name,clean)
    else
        local hostSdk=_G.sdk
        if hostSdk and type(hostSdk.LogEvent)=="function" then
            pcall(hostSdk.LogEvent,hostSdk,name,clean,function() end)
        end
    end
    return true
end

return Analytics

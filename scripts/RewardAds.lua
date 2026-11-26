-- UrhoX provides the native SDK. This module owns voluntary rewards only.
---@class RewardAdsAPI
---@field Enabled boolean
---@field Init fun(g: table)
---@field EndRun fun(g: table)
---@field SetHost fun(g: table, host: table?, enabled?: boolean)
---@field Locked fun(g: table): boolean
---@field CanRefresh fun(g: table): boolean
---@field CanRequest fun(g: table): boolean, string
---@field Request fun(g: table): boolean, string
---@field Update fun(g: table, dt: number)
---@field View fun(g: table): table
---@field CanOfferRevive fun(g: table): boolean
---@field RequestRevive fun(g: table): boolean, string
---@field ReviveView fun(g: table): table
local Ads={Enabled=true}
---@type AnalyticsAPI
local Analytics=require "Analytics"
-- Enabled after Maker activation and this project's local @runtime.ad were
-- verified on 2026-11-16. The host still controls actual ad availability.
local TIMEOUT=30
local RETRY=3
local function changed(g)
    g.shopRevision=(g.shopRevision or 0)+1
end
local function active(g)
    return not g.settled and (g.state=="shop" or g.state=="playing" or g.state=="paused")
end
local function inShop(g)
    return active(g) and g.state=="shop" and g.wave>=2 and g.wave<=7
end
function Ads.Init(g)
    -- Object identity isolates late callbacks even when Start reuses g.
    g.rewardAd={claimed=false,credits=0,pending=false,locked=false,cooldown=0,message="",
        reviveUsed=false,revivePending=false,reviveLocked=false,reviveCooldown=0,reviveMessage=""}
end
function Ads.EndRun(g)
    local state=g.rewardAd
    if not state then return end
    state.ended=true state.credits=0 state.pending=false state.locked=false
    state.revivePending=false state.reviveLocked=false
    changed(g)
end
function Ads.SetHost(g,host,enabled)
    g.rewardAdHost=host
    g.rewardAdsEnabled=enabled==nil and Ads.Enabled or enabled==true
    changed(g)
end
function Ads.Locked(g)
    local state=g.rewardAd
    return state~=nil and (state.locked==true or state.reviveLocked==true)
end
function Ads.CanRefresh(g)
    for _,offer in ipairs(g.shop or {}) do if not offer.locked then return true end end
    return false
end
local function hasHost(g)
    local host=g.rewardAdHost
    return g.rewardAdsEnabled==true and host~=nil and type(host.ShowRewardVideoAd)=="function"
end
function Ads.CanRequest(g)
    local state=g.rewardAd
    if not state or not inShop(g) then return false,"请在第2–7波后的商店领取" end
    if not hasHost(g) then return false,"广告暂不可用" end
    if state.pending then return false,"正在等待广告结果" end
    if state.claimed then return false,"本局已领取" end
    if state.cooldown>0 then return false,"请稍后重试" end
    if not Ads.CanRefresh(g) then return false,"先解锁至少一件商品" end
    return true,""
end
function Ads.Request(g)
    local ok,reason=Ads.CanRequest(g)
    if not ok then return false,reason end
    local state=g.rewardAd
    local request={done=false,age=0,timedOut=false}
    state.pending=request state.locked=true state.message="广告请求中…"
    Analytics.Track(g,"ad_action",{placement="shop_reroll",stage="request",msg="start"})
    changed(g)
    local function finish(result)
        if request.done then return end
        request.done=true
        if g.rewardAd~=state or state.ended or not active(g) then return end
        state.pending=false state.locked=false
        if type(result)=="table" and result.success==true and not state.claimed then
            -- Commit once before any presentation callback. Never reroll here.
            state.claimed=true state.credits=1
            state.message=request.timedOut and "免费刷新已到账，下次商店可用" or "已获得1次免费刷新"
            Analytics.Track(g,"ad_action",{placement="shop_reroll",stage="reward",msg=tostring(result.msg or "success")})
            if g.state~="shop" then g:Banner(state.message) end
        else
            state.cooldown=RETRY
            local isClose=type(result)=="table" and result.msg=="embed manual close"
            state.message=isClose and "完整观看后可领取免费刷新" or "广告暂不可用，请稍后重试"
            Analytics.Track(g,"ad_action",{placement="shop_reroll",stage=isClose and "close" or "fail",
                msg=type(result)=="table" and tostring(result.msg or "fail") or "malformed"})
        end
        changed(g)
    end
    -- false can follow a synchronous callback; request.done prevents double
    -- handling. A true return merely accepts the request, never the reward.
    local called,accepted=pcall(function()
        return g.rewardAdHost:ShowRewardVideoAd(finish)
    end)
    if (not called or accepted~=true) and not request.done then
        finish({success=false})
    end
    return true,state.message
end
function Ads.Update(g,dt)
    local state=g.rewardAd
    if not state or state.ended or dt<=0 then return end
    local previous=math.ceil(state.cooldown)
    state.cooldown=math.max(0,state.cooldown-dt)
    if math.ceil(state.cooldown)~=previous then changed(g) end
    local prevRevive=math.ceil(state.reviveCooldown or 0)
    state.reviveCooldown=math.max(0,(state.reviveCooldown or 0)-dt)
    if math.ceil(state.reviveCooldown)~=prevRevive then changed(g) end
    local request=state.pending
    if request then
        request.age=request.age+dt
        if not request.timedOut and request.age>=TIMEOUT then
            request.timedOut=true state.locked=false
            state.message="广告结果尚未返回，可继续购物"
            Analytics.Track(g,"ad_action",{placement="shop_reroll",stage="timeout",msg="30s"})
            changed(g)
        end
    end
    local rReq=state.revivePending
    if rReq then
        rReq.age=rReq.age+dt
        if not rReq.timedOut and rReq.age>=TIMEOUT then
            rReq.timedOut=true state.reviveLocked=false
            state.reviveMessage="广告结果尚未返回，可直接结算"
            Analytics.Track(g,"ad_action",{placement="revive",stage="timeout",msg="30s"})
            changed(g)
        end
    end
end

function Ads.CanOfferRevive(g)
    local state=g.rewardAd
    return g.wave>=4 and g.wave<=8 and not g.settled and state~=nil and not state.reviveUsed and hasHost(g)
end

function Ads.RequestRevive(g)
    local state=g.rewardAd
    if g.state~="revive" or not Ads.CanOfferRevive(g) then return false,"当前不可复活" end
    if state.revivePending then return false,"正在等待广告结果" end
    if (state.reviveCooldown or 0)>0 then return false,"请稍后重试" end
    local request={done=false,age=0,timedOut=false}
    state.revivePending=request state.reviveLocked=true state.reviveMessage="广告请求中…"
    Analytics.Track(g,"ad_action",{placement="revive",stage="request",msg="start"})
    changed(g)
    local function finish(result)
        if request.done then return end
        request.done=true
        if g.rewardAd~=state or state.ended or g.settled or g.state~="revive" then return end
        state.revivePending=false state.reviveLocked=false
        if type(result)=="table" and result.success==true and not state.reviveUsed then
            state.reviveUsed=true
            state.reviveMessage="复活成功"
            Analytics.Track(g,"ad_action",{placement="revive",stage="reward",msg=tostring(result.msg or "success")})
            if type(g.ApplyRevive)=="function" then g:ApplyRevive() end
        else
            state.reviveCooldown=RETRY
            local isClose=type(result)=="table" and result.msg=="embed manual close"
            state.reviveMessage=isClose and "完整观看后方可复活" or "广告暂不可用，请重试或直接结算"
            Analytics.Track(g,"ad_action",{placement="revive",stage=isClose and "close" or "fail",
                msg=type(result)=="table" and tostring(result.msg or "fail") or "malformed"})
        end
        changed(g)
    end
    local called,accepted=pcall(function()
        return g.rewardAdHost:ShowRewardVideoAd(finish)
    end)
    if (not called or accepted~=true) and not request.done then
        finish({success=false})
    end
    return true,state.reviveMessage
end

function Ads.ReviveView(g)
    local state=g.rewardAd
    local view={visible=false,disabled=true,text="看视频复活 · 恢复60%生命",hint="每局限 1 次自愿复活"}
    if not state or g.state~="revive" or not Ads.CanOfferRevive(g) then return view end
    view.visible=true
    if state.revivePending then
        view.text=state.reviveLocked and "广告请求中…" or "广告结果待确认"
    elseif (state.reviveCooldown or 0)>0 then
        view.text="稍后重试（"..math.ceil(state.reviveCooldown).."秒）"
    else
        view.disabled=false
    end
    if state.reviveMessage~="" then view.hint=state.reviveMessage end
    return view
end
function Ads.View(g)
    local state=g.rewardAd
    local view={visible=false,disabled=true,text="看视频领免费刷新",hint="每局限领一次，锁定商品保留"}
    if not state or not inShop(g) or not (hasHost(g) or state.credits>0) then return view end
    view.visible=true
    if state.pending then
        view.text=state.locked and "广告请求中…" or "广告结果待确认"
    elseif state.credits>0 then
        view.text="使用免费刷新 ×1" view.disabled=not Ads.CanRefresh(g)
    elseif state.claimed then
        view.text="本局已领取"
    else
        view.disabled=not Ads.CanRequest(g)
        if state.cooldown>0 then view.text="稍后重试（"..math.ceil(state.cooldown).."秒）" end
    end
    if not Ads.CanRefresh(g) and not state.pending and not state.claimed then
        view.hint="先解锁至少一件商品"
    elseif state.credits>0 and not Ads.CanRefresh(g) then
        view.hint="先解锁至少一件商品，已领取的机会保留"
    elseif state.message~="" then view.hint=state.message end
    return view
end
return Ads

-- Reusable SFX pool + ambient BGM + safe mobile haptics.
local Audio={}
---@type Scene|nil
local audioScene=nil
---@type SoundSource[]
local sources={}
---@type SoundSource|nil
local bgmSource=nil
---@type table<string, Sound>
local sounds={}
local last={}
local lastHaptic=-10
local cursor=0
local pickupChain=0
local lastPickupAt=-10

local UI_KINDS={buy=true,fuse=true,evolve=true,levelup=true,win=true,lose=true}
local GAPS={swing=0.075,hit=0.045,crit=0.045,pickup=0.04,dodge=0.08,counter=0.10,
    ignite=0.12,buy=0.06,fuse=0.08,evolve=0.12,levelup=0.10,lightning=0.07,execute=0.08,barrel=0.10,spring=0.14,
    boss_warn=0.25,hurt=0.08,win=0.25,lose=0.25}
local GAINS={swing=0.22,hit=0.28,crit=0.38,pickup=0.24,dodge=0.26,counter=0.36,
    ignite=0.40,buy=0.30,fuse=0.36,evolve=0.40,levelup=0.38,lightning=0.32,execute=0.36,barrel=0.42,spring=0.38,
    boss_warn=0.36,hurt=0.36,win=0.38,lose=0.35}

local function loadSound(name)
    local sound=cache:GetResource("Sound","audio/combat/"..name..".wav")
    return sound
end

function Audio.Init()
    audioScene=Scene()
    for i=1,8 do
        local source=audioScene:CreateChild("combat-sfx-"..i):CreateComponent("SoundSource")
        ---@cast source SoundSource
        source:SetSoundType(SOUND_EFFECT)
        sources[i]=source
    end
    bgmSource=audioScene:CreateChild("combat-bgm"):CreateComponent("SoundSource")
    ---@cast bgmSource SoundSource
    bgmSource:SetSoundType(SOUND_MUSIC)
    sounds={}
    for _,name in ipairs({"swing","hit","crit","pickup","dodge","counter","ignite",
        "buy","fuse","evolve","levelup","lightning","execute","barrel","spring","boss_warn","hurt","win","lose","bgm_loop"}) do
        sounds[name]=loadSound(name)
        last[name]=-10
    end
    if sounds.bgm_loop and type(sounds.bgm_loop.SetLooped)=="function" then
        sounds.bgm_loop:SetLooped(true)
    end
end

function Audio.Haptic(kind,now)
    if not kind or (DungeonApp and DungeonApp.testing) then return end
    if now-lastHaptic<0.08 then return end
    local hostSdk=_G.sdk
    if hostSdk and type(hostSdk.VibrateShort)=="function" then
        lastHaptic=now
        pcall(hostSdk.VibrateShort,hostSdk,kind)
    end
end

function Audio.Update(g)
    local now=g.time or 0
    if g.soundMuted then
        for _,source in ipairs(sources) do source:Stop() end
        if bgmSource and bgmSource:IsPlaying() then bgmSource:Stop() end
        g.sfx={}
        return
    end
    if bgmSource and sounds.bgm_loop then
        if g.state=="playing" then
            if not bgmSource:IsPlaying() then bgmSource:Play(sounds.bgm_loop,0,0.13) end
        elseif bgmSource:IsPlaying() then
            bgmSource:Stop()
        end
    end
    for _,event in ipairs(g.sfx) do
        local kind=event.kind
        if g.state=="playing" or UI_KINDS[kind] then
            local gap=GAPS[kind] or 0.06
            local sound=sounds[kind]
            if sound and now-(last[kind] or -10)>=gap then
                last[kind]=now
                cursor=cursor%#sources+1
                local src=sources[cursor]
                local gain=GAINS[kind] or 0.25
                local pan=math.max(-0.65,math.min(0.65,((event.x or g.player.x)-g.player.x)/400))
                src:Play(sound,0,gain,pan)
                if kind=="pickup" then
                    pickupChain=now-lastPickupAt<=1.0 and math.min(6,pickupChain+1) or 0
                    lastPickupAt=now
                    if type(src.SetFrequency)=="function" then
                        pcall(src.SetFrequency,src,22050*(1+pickupChain*0.045))
                    end
                elseif type(src.SetFrequency)=="function" then
                    pcall(src.SetFrequency,src,22050)
                end
            end
            if event.haptic then Audio.Haptic(event.haptic,now) end
        end
    end
    g.sfx={}
end

function Audio.Reset()
    for name in pairs(last) do last[name]=-10 end
    pickupChain=0
    lastPickupAt=-10
    lastHaptic=-10
end

function Audio.Stop()
    for _,source in ipairs(sources) do source:Stop() end
    if bgmSource then bgmSource:Stop() bgmSource=nil end
    sources={} sounds={}
    if audioScene then audioScene:RemoveAllChildren() audioScene=nil end
end

return Audio

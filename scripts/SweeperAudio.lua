-- Multi-channel chiptune SFX pool + dark-dungeon BGM loop + safe mobile haptics for Shadow Sweeper.
local Audio = {}

local audioScene = nil
local sources = {}
local bgmSource = nil
local sounds = {}
local lastPlayed = {}
local cursor = 0
local lastHaptic = -10
local revealCombo = 0
local lastRevealAt = -10

local SOUND_NAMES = {
    "reveal", "chord", "flag", "unflag", "mine", "shield_break", "heart_lost",
    "heal", "gold", "pickup", "artifact", "reroll", "curse", "bonfire",
    "stage_win", "boss_win", "lose", "ui_click", "bgm_sweeper",
}

local GAPS = {
    reveal = 0.04, chord = 0.06, flag = 0.04, unflag = 0.04, mine = 0.07,
    shield_break = 0.07, heart_lost = 0.08, heal = 0.08, gold = 0.04,
    pickup = 0.06, artifact = 0.10, reroll = 0.08, curse = 0.10,
    bonfire = 0.12, stage_win = 0.20, boss_win = 0.25, lose = 0.25, ui_click = 0.03,
}

local GAINS = {
    reveal = 0.24, chord = 0.30, flag = 0.24, unflag = 0.20, mine = 0.42,
    shield_break = 0.36, heart_lost = 0.36, heal = 0.32, gold = 0.28,
    pickup = 0.30, artifact = 0.34, reroll = 0.26, curse = 0.34,
    bonfire = 0.30, stage_win = 0.36, boss_win = 0.40, lose = 0.36, ui_click = 0.18,
}

function Audio.Init()
    audioScene = Scene()
    sources = {}
    for i = 1, 8 do
        local src = audioScene:CreateChild("sweeper-sfx-" .. i):CreateComponent("SoundSource")
        src:SetSoundType(SOUND_EFFECT)
        sources[i] = src
    end
    bgmSource = audioScene:CreateChild("sweeper-bgm"):CreateComponent("SoundSource")
    bgmSource:SetSoundType(SOUND_MUSIC)
    sounds = {}
    for _, name in ipairs(SOUND_NAMES) do
        sounds[name] = cache:GetResource("Sound", "audio/sweeper/" .. name .. ".wav")
        lastPlayed[name] = -10
    end
    if sounds.bgm_sweeper and type(sounds.bgm_sweeper.SetLooped) == "function" then
        sounds.bgm_sweeper:SetLooped(true)
    end
end

function Audio.Haptic(kind, now)
    if not kind or (DungeonApp and DungeonApp.testing) then return end
    if now - lastHaptic < 0.07 then return end
    local hostSdk = _G.sdk
    if hostSdk and type(hostSdk.VibrateShort) == "function" then
        lastHaptic = now
        pcall(hostSdk.VibrateShort, hostSdk, kind)
    end
end

function Audio.Update(session)
    local now = session.time or 0
    if session.soundMuted then
        for _, src in ipairs(sources) do src:Stop() end
        if bgmSource and bgmSource:IsPlaying() then bgmSource:Stop() end
        session.sfx = {}
        return
    end

    if bgmSource and sounds.bgm_sweeper then
        local activeBgm = (session.state == "board" or session.state == "map" or session.state == "shop" or session.state == "bloodshop")
        if activeBgm then
            if not bgmSource:IsPlaying() then bgmSource:Play(sounds.bgm_sweeper, 0, 0.12) end
        elseif bgmSource:IsPlaying() then
            bgmSource:Stop()
        end
    end

    for _, ev in ipairs(session.sfx or {}) do
        local kind = ev.kind
        local sound = sounds[kind]
        local gap = GAPS[kind] or 0.05
        if sound and #sources > 0 and now - (lastPlayed[kind] or -10) >= gap then
            lastPlayed[kind] = now
            cursor = cursor % #sources + 1
            local src = sources[cursor]
            src:Play(sound, 0, GAINS[kind] or 0.25, 0)
            if kind == "reveal" or kind == "gold" then
                revealCombo = (now - lastRevealAt <= 0.9) and math.min(6, revealCombo + 1) or 0
                lastRevealAt = now
                if type(src.SetFrequency) == "function" then
                    pcall(src.SetFrequency, src, 22050 * (1 + revealCombo * 0.04))
                end
            elseif type(src.SetFrequency) == "function" then
                pcall(src.SetFrequency, src, 22050)
            end
        end
        if ev.haptic then Audio.Haptic(ev.haptic, now) end
    end
    session.sfx = {}
end

function Audio.Stop()
    for _, src in ipairs(sources) do src:Stop() end
    if bgmSource then bgmSource:Stop() bgmSource = nil end
    sources = {}
    sounds = {}
    if audioScene then audioScene:RemoveAllChildren() audioScene = nil end
end

return Audio

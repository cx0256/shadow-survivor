-- Studio Pipeline 3.0 Full Acceptance Suite:
-- 4 LDtk Biome Arenas + Flood-Fill Reachability (player r=15 & boss r=27),
-- ExplosiveBarrel (sword / shot / dash / 3-barrel Molten Altar chain / 14s respawn),
-- SpikeTrap (down -> warn -> up, enemy impale, defeat feedback, perfect-dodge counter),
-- ShadowSpring (20% heal + Soul XP + 4s 18% haste/speed buff + 18s cooldown),
-- Trauma^2 & Squash-and-Stretch spring decay, PixelForge UI DNA,
-- 44-Frame AtlasManifest + 4 Biome Tile PNGs + Title Key Art NVG Render Smoke.
require "main"
local UI=require "urhox-libs/UI"
local Dungeon=require "Dungeon"
local Survival=require "Survival"
local Feel=require "CombatFeel"
local Theme=require "DungeonTheme"
local Sprites=require "Sprites"
local LevelData=require "LevelData"
local Atlas=require "AtlasManifest"

local function checkConnected(run,radius)
    local free,total={},0
    local function key(x,y) return x*1000+y end
    for x=60,900,12 do
        for y=120,504,12 do
            if not run:HitsWall(x,y,radius) then free[key(x,y)]=true total=total+1 end
        end
    end
    local queue={{x=480,y=384}}
    if not free[key(480,384)] then return false end
    local seen={[key(480,384)]=true}
    local head=1
    while head<=#queue do
        local pt=queue[head] head=head+1
        for _,step in ipairs({{12,0},{-12,0},{0,12},{0,-12}}) do
            local nx,ny=pt.x+step[1],pt.y+step[2]
            local k=key(nx,ny)
            if free[k] and not seen[k] then
                seen[k]=true
                queue[#queue+1]={x=nx,y=ny}
            end
        end
    end
    return #queue==total and total>200
end

DungeonApp.onReady=function()
    DungeonApp.testing=true
    local checks=0
    local function check(ok,msg) assert(ok,msg) checks=checks+1 end

    -- 1. 4 LDtk Biome Arenas, Reachability & Wave Gating
    do
        check(type(LevelData)=="table" and #LevelData.Arenas==4 and #Survival.Arenas==4,
            "LDtk LevelData compiles all 4 biome arenas")
        local expectedBiomes={"obsidian","gallery","molten","frost"}
        for idx=1,4 do
            local a=Survival.Arenas[idx]
            check(a.biome==expectedBiomes[idx] and #a.barrels>=2 and #a.spikes==2 and #a.springs>=1 and #a.torches>=5,
                "Arena "..idx.." ("..a.name..") hydrated with biome, barrels, spikes, springs and torches")
            local g=Dungeon.New({})
            check(g:SetArena(idx),"SetArena selects arena "..idx)
            g:Start()
            check(checkConnected(g,15),"Arena "..idx.." 100% connected for player r=15")
            check(checkConnected(g,27),"Arena "..idx.." 100% connected for boss r=27 (zero soft-locks)")
        end

        local g=Dungeon.New({}) g:SetArena(4) g:Start()
        check(g.wave==1 and #g.barrels==0 and #g.spikes==0 and #g.springs==0,"Wave 1 keeps arena free of props for onboarding")
        Survival.EndWave(g)
        check(g:BeginWave() and g.wave==2 and #g.barrels==2 and #g.spikes==0 and #g.springs==0,"Wave 2 introduces ExplosiveBarrels")
        Survival.EndWave(g)
        check(g:BeginWave() and g.wave==3 and #g.barrels==2 and #g.spikes==2 and #g.springs==2,
            "Wave 3 Frost Hunting Ground spawns 2 SpikeTraps and 2 ShadowSprings")
    end

    -- 2. ExplosiveBarrel: Sword Sweep, Projectile, Dash, Molten Altar 3-Barrel Chain & 14s Respawn
    do
        local g=Dungeon.New({}) g:SetArena(3) g:SetWeapon(1) g:Start()
        g.wave=1 g.waveActive=false g.state="shop" g:BeginWave()
        check(#g.barrels==3,"Molten Altar spawns 3-barrel cluster")
        g.enemies={} g.spawnTimer=999 g.sfx={}
        local victim=g:SpawnEnemy("zombie",g.barrels[2].x+24,g.barrels[2].y,false)
        victim.hp=500 victim.maxHp=500
        g.player.x=g.barrels[1].x-60 g.player.y=g.barrels[1].y g.player.crit=0
        g:Attack(0,g.loadout[1])
        for _=1,24 do Feel.UpdateSwords(g,0.01) end
        check(g.barrels[1].exploded and g.barrels[2].exploded and g.barrels[3].exploded and g.barrelsDetonated==3,
            "Molten Altar 3-barrel cluster chain-detonates across all 3 barrels")
        check(victim.hp<500 and victim.burnTime>=2.9,"barrel blast damages and ignites nearby enemy")
        check(g.trauma>0 and g.shake>0,"barrel blast injects camera trauma")
        local hasBarrelSfx=false
        for _,s in ipairs(g.sfx) do if s.kind=="barrel" then hasBarrelSfx=true break end end
        check(hasBarrelSfx,"barrel blast queues synthesized barrel SFX")

        -- Respawn blocked while player stands on top, succeeds once clear
        local b=g.barrels[1]
        g.player.x=b.x g.player.y=b.y
        g:UpdateProps(14.5)
        check(b.exploded,"barrel waits to respawn while player stands on top of it")
        g.player.x=140 g.player.y=460
        g:UpdateProps(0.1)
        check(not b.exploded,"barrel respawns cleanly once 14s elapsed and player is clear")

        -- Projectile & Dash triggers
        b.exploded=false b.x=520 b.y=320
        g.barrels[2].exploded=true g.barrels[3].exploded=true
        g.player.x=440 g.player.y=320
        g:Shoot("arrow",0,20,2)
        g:UpdateShots(0.25)
        check(b.exploded,"arrow hit detonates barrel")

        b.exploded=false b.x=495 b.y=320
        g.player.x=480 g.player.y=320 g.player.dashCd=0
        local hpBefore=g.player.hp
        g:Cast("dash")
        g:Step(0.03,1,0)
        check(b.exploded and g.player.hp==hpBefore,"dashing into barrel detonates it without self-damage")
    end

    -- 3. ShadowSpring: 20% MaxHP Heal + Soul XP + 4s 18% Speed/Haste Buff + 18s Recharge
    do
        local g=Dungeon.New({}) g:SetArena(1) g:Start()
        g.wave=2 g.waveActive=false g.state="shop" g:BeginWave() -- Wave 3
        g.enemies={} g.spawnTimer=999 g.sfx={}
        check(#g.springs==1,"Open Dungeon spawns west alcove ShadowSpring on Wave 3+")
        local sp=g.springs[1]
        local baseCd=g:WeaponStats(g.loadout[1]).cooldown
        local xpBefore=g.xp or 0
        g.player.hp=50
        g.player.x=sp.x g.player.y=sp.y
        g:UpdateProps(0.02)
        check(g.springsUsed==1 and g.player.hp==70 and sp.cooldown>17.5,
            "ShadowSpring restores 20% maxHp and enters 18s cooldown")
        check(g.springBuffTime>3.9 and g:WeaponStats(g.loadout[1]).cooldown<baseCd,
            "ShadowSpring grants 4s 18% attack haste buff")
        check((g.xp or 0)>xpBefore or (g.level or 1)>1,"ShadowSpring grants Soul XP")
        local hasSpringSfx=false
        for _,s in ipairs(g.sfx) do if s.kind=="spring" then hasSpringSfx=true break end end
        check(hasSpringSfx,"ShadowSpring queues crystalline spring.wav SFX")
        g.player.x=480 g.player.y=380
        g:UpdateProps(18.1)
        check(sp.cooldown==0 and g.springBuffTime==0,"ShadowSpring recharges after 18s and buff expires cleanly")
    end

    -- 4. SpikeTrap: 3-State Cycle, Enemy Impale, Defeat Feedback & Perfect-Dodge Counter
    do
        local g=Dungeon.New({}) g:Start()
        g.wave=2 g.waveActive=false g.state="shop" g:BeginWave()
        g.enemies={} g.spawnTimer=999
        local s=g.spikes[1]
        s.x=480 s.y=260 s.timer=0 s.state="down"
        g.spikes={s}
        g.player.x=200 g.player.y=200

        g:UpdateProps(2.5)
        check(s.state=="down","spike stays retracted before 3.0s")
        g:UpdateProps(0.6)
        check(s.state=="warn","spike enters amber warning phase at 3.0..3.85s")

        local lured=g:SpawnEnemy("zombie",480,260,false)
        lured.hp=300 lured.maxHp=300
        g:UpdateProps(0.85)
        check(s.state=="up" and lured.hp<300 and lured.stagger>0,"extended spike impales and staggers enemy on grate")
        local hpAfterFirst=lured.hp
        g:UpdateProps(0.1)
        check(lured.hp==hpAfterFirst,"spike per-enemy cooldown prevents every-frame multi-hit")

        g.player.x=480 g.player.y=260 g.player.invuln=0 g.player.dashCd=0 g.counterRecovery=0
        local pHp=g.player.hp
        g:Cast("dash")
        g.player.dashingThisFrame=true
        g:UpdateProps(0.02)
        check(g.player.hp==pHp and g.perfectDodges==1 and g.counterTime>0,"rolling across active spike triggers Perfect Dodge counter")

        local fatalRun=Dungeon.New({}) fatalRun:Start()
        fatalRun.wave=2 fatalRun.waveActive=false fatalRun.state="shop" fatalRun:BeginWave()
        fatalRun.enemies={} fatalRun.spawnTimer=999
        fatalRun.spikes={{x=480,y=380,r=22,timer=3.9,state="down",enemyHitCd={}}}
        fatalRun.player.x=480 fatalRun.player.y=380 fatalRun.player.invuln=0 fatalRun.player.hp=2 fatalRun.player.def=0
        fatalRun:UpdateProps(0.05)
        local headline,tip=fatalRun:DefeatFeedback()
        check(fatalRun.state=="dead" and headline and headline:find("暗影地刺",1,true)~=nil and tip~=nil,
            "lethal spike hit reports specific spike_trap defeat guidance")
    end

    -- 5. Game-Feel Juice, PixelForge UI, 44-Frame PNG Atlas & All-Biome Render Smoke
    do
        local g=DungeonApp.game
        local hud=DungeonApp.ui

        -- Verify AtlasManifest completeness
        local frameCount=0
        for _ in pairs(Atlas.frames or {}) do frameCount=frameCount+1 end
        check(frameCount==44 and Atlas.tiles.molten~=nil and Atlas.tiles.frost~=nil and Atlas.titleKeyArt=="sprites/title_keyart.png",
            "AtlasManifest indexes all 44 base+hit frames, 4 biome tiles, and title_keyart.png")

        local sampleBtn=Theme.Button("测试",function() end)
        local samplePanel=Theme.Panel({})
        check(sampleBtn.props.borderRadius==0 and samplePanel.props.borderRadius==0
            and sampleBtn.props.borderWidth==2 and samplePanel.props.borderWidth==2
            and samplePanel.props.boxShadow[1].blur==0,
            "PixelForge theme enforces 0px borderRadius, 2px beveled strokes, and 0-blur pixel shadows")

        for _,key in ipairs({"HERO","HERO_B","HERO_C","HERO_D","BARREL","SPIKE_DOWN","SPIKE_WARN","SPIKE_UP","SPRING_READY","SPRING_EMPTY"}) do
            check(Sprites[key]~=nil and Atlas.frames[key]~=nil and Atlas.frames[key.."__HIT"]~=nil,
                "Sprite and PNG atlas entry verified for "..key)
        end

        -- Title Key Art render smoke
        g.state="title"
        hud:Update() UI.Layout()
        check(hud.root:FindById("title-keyart-window")~=nil,"Title screen includes Key Art showcase viewport")
        HandleDungeonRender()

        -- Render all 4 biomes with active barrels, spikes, springs & 4-frame hero stride
        for arenaIdx=1,4 do
            g.state="title"
            g:SetArena(arenaIdx)
            g:Start()
            g.wave=2 g.waveActive=false g.state="shop" g:BeginWave()
            g.spikes[1].state="warn" g.spikes[2].state="up"
            if g.springs[2] then g.springs[2].cooldown=9.0 end
            g.player.moving=true g.player.squash=0.18 g.player.walk=arenaIdx*1.3
            local z=g:SpawnEnemy("zombie",480,312,true) z.squash=0.22 z.hit=0.1
            hud:Update() UI.Layout()
            HandleDungeonRender()
        end
        check(true,"Title Key Art + all 4 biome tile arenas + 44-frame PNG atlas render cleanly")
    end

    print("[Pipeline3Rules] "..checks.." full studio pipeline checks passed")
end

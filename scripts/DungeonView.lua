-- Game rendering only. Menus and HUD live in DungeonUI (urhox-libs/UI).
---@class DungeonSprite
---@field rows string[]
---@field palette table<string, number[]>
---@type table<string, DungeonSprite>
local Sprites=require "Sprites"
---@type ArenaCameraAPI
local Camera=require "ArenaCamera"
---@type SoulBlessingsAPI
local Soul=require "SoulBlessings"
---@type SurvivorRulesAPI
local Survival=require "Survival"
local Atlas=require "AtlasManifest"
local View={}
local texturesChecked=false
View.atlasImage=nil
View.titleKeyArtImage=nil
View.tileImages={}

function View.EnsureTextures(vg)
    if texturesChecked or not nvgCreateImage then return end
    texturesChecked=true
    local nearest=NVG_IMAGE_NEAREST or 32
    local repeatNearest=(NVG_IMAGE_REPEATX or 2)+(NVG_IMAGE_REPEATY or 4)+nearest
    View.atlasImage=nvgCreateImage(vg,Atlas.image,nearest)
    View.titleKeyArtImage=nvgCreateImage(vg,Atlas.titleKeyArt,0)
    for biome,path in pairs(Atlas.tiles or {}) do
        View.tileImages[biome]=nvgCreateImage(vg,path,repeatNearest)
    end
end
local function color(c,alpha) return nvgRGBA(c[1],c[2],c[3],alpha or c[4] or 255) end
local function rect(vg,x,y,w,h,c)
    nvgBeginPath(vg) nvgRect(vg,x,y,w,h) nvgFillColor(vg,color(c)) nvgFill(vg)
end
local function circle(vg,x,y,r,c)
    nvgBeginPath(vg) nvgCircle(vg,x,y,r) nvgFillColor(vg,color(c)) nvgFill(vg)
end
local function ring(vg,x,y,r,c,width)
    nvgBeginPath(vg) nvgCircle(vg,x,y,r) nvgStrokeColor(vg,color(c)) nvgStrokeWidth(vg,width or 2) nvgStroke(vg)
end
local function line(vg,x1,y1,x2,y2,c,width)
    nvgBeginPath(vg) nvgMoveTo(vg,x1,y1) nvgLineTo(vg,x2,y2)
    nvgStrokeColor(vg,color(c)) nvgStrokeWidth(vg,width or 2) nvgStroke(vg)
end
local function text(vg,x,y,value,size,c)
    nvgFontFace(vg,"dungeon") nvgFontSize(vg,size)
    nvgTextAlign(vg,NVG_ALIGN_CENTER+NVG_ALIGN_MIDDLE)
    nvgFillColor(vg,color(c)) nvgText(vg,x,y,tostring(value))
end

-- Compile adjacent pixels into runs once. The richer enemy grids need fewer
-- NanoVG fills than one rectangle per pixel, even in a crowded later wave.
local spriteRuns={}
for name,s in pairs(Sprites) do
    local runs={}
    for row,pattern in ipairs(s.rows) do
        local col=1
        while col<=#pattern do
            local key=pattern:sub(col,col)
            local last=col
            while last<#pattern and pattern:sub(last+1,last+1)==key do last=last+1 end
            if s.palette[key] then runs[#runs+1]={x=col-1,y=row,w=last-col+1,c=s.palette[key]} end
            col=last+1
        end
    end
    spriteRuns[name]=runs
end

local function sprite(vg,name,x,y,size,white,flip)
    local scale=size or 2.5
    local frameKey=white and (name.."__HIT") or name
    local f=Atlas.frames and (Atlas.frames[frameKey] or Atlas.frames[name])
    if View.atlasImage and View.atlasImage>0 and f and nvgImagePattern then
        local dw,dh=f.w*scale,f.h*scale
        local dx,dy=-dw*0.5,(1-f.h)*scale
        local ox,oy=dx-f.x*scale,dy-f.y*scale
        local ex,ey=Atlas.width*scale,Atlas.height*scale
        nvgSave(vg) nvgTranslate(vg,x,y)
        if flip then nvgScale(vg,-1,1) end
        nvgBeginPath(vg)
        nvgRect(vg,dx,dy,dw,dh)
        nvgFillPaint(vg,nvgImagePattern(vg,ox,oy,ex,ey,0,View.atlasImage,1.0))
        nvgFill(vg)
        nvgRestore(vg)
        return
    end
    local s=Sprites[name]
    if not s then return end
    local w,h=#s.rows[1],#s.rows
    nvgSave(vg) nvgTranslate(vg,x,y)
    if flip then nvgScale(vg,-1,1) end
    for _,run in ipairs(spriteRuns[name]) do
        rect(vg,(run.x-w/2)*scale,(run.y-h)*scale,run.w*scale,scale,white and {255,240,210} or run.c)
    end
    nvgRestore(vg)
end

-- Floor objectives share their exact radius with simulation. Keep them below
-- actors and hostile warnings so a reward never hides the next attack.
local function drawTrial(vg,g)
    for _,s in ipairs(g.spikes or {}) do
        local spName=s.state=="up" and "SPIKE_UP" or s.state=="warn" and "SPIKE_WARN" or "SPIKE_DOWN"
        sprite(vg,spName,s.x,s.y+10,2.45,false,false)
        if s.state=="warn" then
            local pulse=0.5+0.5*math.sin(g.time*22)
            ring(vg,s.x,s.y,s.r,{246,164,68,math.floor(135+85*pulse)},2)
        elseif s.state=="up" then
            ring(vg,s.x,s.y,s.r,{235,77,85,195},2)
        end
    end
    for _,sp in ipairs(g.springs or {}) do
        local ready=(sp.cooldown or 0)<=0
        if ready then
            local pulse=0.5+0.5*math.sin(g.time*5+sp.x*0.02)
            circle(vg,sp.x,sp.y,sp.r+4,{62,214,178,math.floor(20+18*pulse)})
            ring(vg,sp.x,sp.y,sp.r,{96,242,214,math.floor(155+65*pulse)},2)
        else
            local ratio=1-math.min(1,(sp.cooldown or 0)/18.0)
            ring(vg,sp.x,sp.y,sp.r,{54,72,92,110},1.5)
            if ratio>0.05 then
                ring(vg,sp.x,sp.y,sp.r*ratio,{62,214,178,95},1.5)
            end
        end
        sprite(vg,ready and "SPRING_READY" or "SPRING_EMPTY",sp.x,sp.y+12,2.35,false,false)
    end
    for _,z in ipairs(g.emberZones or {}) do
        local fade=math.max(0.25,math.min(1,z.life/3.5))
        circle(vg,z.x,z.y,z.r,{238,118,52,math.floor(42*fade)})
        ring(vg,z.x,z.y,z.r,{247,154,74,math.floor(170*fade)},2)
    end
    local trial=g.trial
    if not trial then return end
    if trial.kind=="rift" and trial.state=="active" then
        local x,y,r=trial.x,trial.y,trial.r
        local progress=math.max(0,math.min(1,trial.progress/trial.required))
        local inside=(g.player.x-x)^2+(g.player.y-y)^2<=r*r
        circle(vg,x,y,r,{111,200,167,inside and 28 or 13})
        ring(vg,x,y,r,{111,200,167,160},2)
        ring(vg,x,y,r-7,{74,125,108,90},1)
        if progress>0 then
            nvgBeginPath(vg)
            for i=0,32 do
                local a=-math.pi/2+math.pi*2*progress*i/32
                local px,py=x+math.cos(a)*(r-4),y+math.sin(a)*(r-4)
                if i==0 then nvgMoveTo(vg,px,py) else nvgLineTo(vg,px,py) end
            end
            nvgStrokeColor(vg,nvgRGBA(152,239,198,230)) nvgStrokeWidth(vg,4) nvgStroke(vg)
        end
        for i=0,3 do
            local a=i*math.pi/2+math.pi/4
            line(vg,x+math.cos(a)*10,y+math.sin(a)*10,x+math.cos(a)*19,y+math.sin(a)*19,{132,218,180,180},2)
        end
        text(vg,x,y-8,"封印裂隙",15,{174,238,209})
        text(vg,x,y+12,string.format("%.1f / %.1fs",trial.progress,trial.required),13,{225,238,219})
        text(vg,x,math.max(112,y-r-14),"进入圈内 · 剩余 "..math.ceil(trial.remaining).."s",13,{150,214,185})
    elseif trial.exit and not trial.exit.used then
        local gate=trial.exit
        local treasure=false
        for _,drop in ipairs(g.drops) do
            if drop.treasure and not drop.collected then treasure=true break end
        end
        local c=treasure and {230,173,86} or {142,225,197}
        circle(vg,gate.x,gate.y,gate.r,{c[1],c[2],c[3],22})
        ring(vg,gate.x,gate.y,gate.r,{c[1],c[2],c[3],180},2)
        ring(vg,gate.x,gate.y,gate.r-8+math.sin(g.time*3)*2,{c[1],c[2],c[3],90},1)
        line(vg,gate.x-8,gate.y+4,gate.x,gate.y-5,c,2)
        line(vg,gate.x,gate.y-5,gate.x+8,gate.y+4,c,2)
        local label=gate.departing and "正在撤离 · 留在圈内" or "撤离圈 · 可提前结束本波"
        text(vg,math.max(165,math.min(795,gate.x)),math.max(112,gate.y-gate.r-14),label,13,c)
        if treasure then text(vg,gate.x,math.min(514,gate.y+gate.r+14),"宝箱尚未拾取",12,{235,181,100}) end
    end
end

function View.Layout(g,bounds)
    local playerX=g and (g.state=="playing" or g.state=="paused") and g.player.x or nil
    return Camera.Layout(graphics:GetWidth(),graphics:GetHeight(),graphics:GetDPR(),playerX,bounds,
        playerX and g.player.y or nil)
end

function View.ToArena(x,y,layout)
    return Camera.World(layout or View.Layout(),x,y)
end

local function torch(vg,x,y,t)
    local flame=11+math.sin(t*11+x)*2
    nvgBeginPath(vg) nvgCircle(vg,x,y,92)
    nvgFillPaint(vg,nvgRadialGradient(vg,x,y,2,92,nvgRGBA(241,134,58,45),nvgRGBA(241,134,58,0))) nvgFill(vg)
    rect(vg,x-7,y,14,17,{47,35,27})
    rect(vg,x-5,y-2,10,flame,{205,92,42})
    rect(vg,x-3,y-6,6,flame,{255,168,68})
    rect(vg,x-1,y-3,3,6,{255,225,134})
end

local biomeStyles={
    obsidian={bg={11,13,22},wall={17,20,32},trim={118,88,56},pillar={46,52,74},pillarHi={78,88,118},rune={62,214,178}},
    gallery={bg={13,11,24},wall={22,18,36},trim={164,126,72},pillar={56,46,82},pillarHi={92,78,128},rune={236,192,98}},
    molten={bg={18,10,12},wall={28,16,18},trim={214,96,52},pillar={58,34,34},pillarHi={104,58,52},rune={252,132,62}},
    frost={bg={10,16,26},wall={16,26,42},trim={96,178,224},pillar={42,64,92},pillarHi={82,118,162},rune={124,228,255}},
}

function View.Room(vg,g)
    local arenaDef=Survival.Arenas[g.arena] or Survival.Arenas[1]
    local biomeKey=(arenaDef and arenaDef.biome) or (g.arena==2 and "gallery" or "obsidian")
    local style=biomeStyles[biomeKey] or biomeStyles.obsidian
    rect(vg,0,0,960,624,style.bg)
    local tileImg=View.tileImages and View.tileImages[biomeKey]
    if tileImg and tileImg>0 and nvgImagePattern then
        nvgBeginPath(vg)
        nvgRect(vg,48,96,864,432)
        nvgFillPaint(vg,nvgImagePattern(vg,48,96,96,96,0,tileImg,1.0))
        nvgFill(vg)
    else
        for row=2,10 do
            for col=1,18 do
                local x,y=col*48,row*48
                local seed=(row*97+col*37)%13
                local checker=(row+col)%2==0 and 2 or 0
                local v=seed%4+checker
                rect(vg,x,y,47,47,{style.wall[1]+6+v,style.wall[2]+6+v,style.wall[3]+7+v})
                rect(vg,x,y,47,2,{style.pillarHi[1]-28+v,style.pillarHi[2]-28+v,style.pillarHi[3]-32+v})
                rect(vg,x+46,y,2,48,style.bg)
                rect(vg,x,y+45,48,3,style.bg)
            end
        end
    end
    ring(vg,480,312,56,{style.pillarHi[1],style.pillarHi[2],style.pillarHi[3],95},2)
    ring(vg,480,312,38,{style.rune[1],style.rune[2],style.rune[3],52},1.5)
    for _,wall in ipairs({{0,80,960,16},{0,528,960,18},{0,96,48,432},{912,96,48,432}}) do
        rect(vg,wall[1],wall[2],wall[3],wall[4],style.wall)
    end
    line(vg,48,96,912,96,style.trim,2)
    line(vg,48,528,912,528,style.trim,2)
    line(vg,48,96,48,528,style.trim,2)
    line(vg,912,96,912,528,style.trim,2)
    for _,b in ipairs(g.pillars) do
        rect(vg,b.x-4,b.y+7,b.w+12,b.h+8,{6,7,12,155})
        rect(vg,b.x,b.y,b.w,b.h,style.pillar)
        rect(vg,b.x+2,b.y+2,b.w-4,5,style.pillarHi)
        rect(vg,b.x+b.w-6,b.y+7,6,b.h-7,style.wall)
        rect(vg,b.x+3,b.y+b.h-7,b.w-9,7,style.wall)
        rect(vg,b.x+10,b.y+15,b.w-20,2,{style.rune[1],style.rune[2],style.rune[3],125})
        rect(vg,b.x+b.w*0.5-2,b.y+20,4,math.max(6,b.h-32),{style.rune[1],style.rune[2],style.rune[3],65})
    end
    local torches=arenaDef and arenaDef.torches or {{x=144,y=97},{x=480,y=97},{x=816,y=97},{x=144,y=515},{x=816,y=515}}
    for _,t in ipairs(torches) do torch(vg,t.x,t.y,g.time) end
    ring(vg,480,148,26,{style.pillarHi[1],style.pillarHi[2],style.pillarHi[3],165},2)
    if g.state=="playing" and g.waveTime<10 then
        ring(vg,480,148,20+math.sin(g.time*6)*3,{235,77,85,140},2)
        if (g.wave or 1)>=5 then
            rect(vg,48,96,864,4,{235,77,85,105})
            rect(vg,48,524,864,4,{235,77,85,105})
        end
    end
    if (g.state=="playing" or g.state=="paused") and (g.xpNeed or 0)>0 then
        local ratio=math.max(0,math.min(1,(g.xp or 0)/math.max(1,g.xpNeed)))
        rect(vg,48,91,864,4,{18,21,32,225})
        if ratio>0 then rect(vg,48,91,864*ratio,4,{236,192,98,235}) end
    end
end

local enemyLooks={
    skeleton={a="SKEL",b="SKEL_B",size=2.2,cadence=9,bob=0.7},
    bat={a="BAT",b="BAT_B",size=2.3,cadence=19,bob=3.0},
    zombie={a="ZOMBIE",b="ZOMBIE_B",size=2.4,cadence=5,bob=1.5},
    mage={a="MAGE",b="MAGE_B",size=2.2,cadence=4,bob=2.5},
    hunter={a="HUNTER",b="HUNTER_B",size=2.35,cadence=12,bob=1.0},
    boss={a="BRUTE",b="BRUTE_B",size=3.0,cadence=4,bob=1.4},
}

local function drawEnemy(vg,e,g)
    local look=enemyLooks[e.kind] or enemyLooks.skeleton
    local phase=e.born*look.cadence+e.x*0.013
    local name=math.sin(phase)>0 and look.a or look.b
    local size=look.size
    local headY=e.y+5-size*#Sprites[name].rows
    nvgBeginPath(vg) nvgEllipse(vg,e.x,e.y+4,e.r+3,e.kind=="bat" and 3 or 5)
    nvgFillColor(vg,nvgRGBA(0,0,0,e.kind=="bat" and 85 or 125)) nvgFill(vg)
    if e.born<0.5 then
        -- This marks the actual ground footprint, rather than a large halo
        -- around the character's head. It never changes collision geometry.
        local radius=e.r+2
        ring(vg,e.x,e.y,radius,{223,138,99,170},1.5)
        ring(vg,e.x,e.y,radius*math.max(0.05,math.min(1,1-e.born/0.5)),{244,192,133,110},1)
        circle(vg,e.x,e.y,radius,{180,67,49,22})
        for i=0,3 do
            local a=i*math.pi/2
            line(vg,e.x+math.cos(a)*(radius+2),e.y+math.sin(a)*(radius+2),
                e.x+math.cos(a)*(radius+5),e.y+math.sin(a)*(radius+5),{211,129,92,140},1.5)
        end
        return
    end
    local bob=math.sin(phase)*look.bob
    local lift=e.kind=="bat" and 7 or e.kind=="mage" and 4 or 0
    local flip=e.x>g.player.x
    if e.kind=="hunter" and (e.windup>0 or e.charge>0) then flip=e.chargeX<0 end
    if e.kind=="hunter" and e.charge>0 then
        line(vg,e.x-e.chargeX*29,e.y-19-e.chargeY*29,e.x,e.y-19,{209,87,53,65},8)
        line(vg,e.x-e.chargeX*20,e.y-19-e.chargeY*20,e.x,e.y-19,{255,172,94,125},2)
    elseif e.kind=="mage" then
        -- A floating hem and breathing lantern identify the ranged caster.
        circle(vg,e.x+(flip and -22 or 22),e.y-28-lift+bob,5+math.sin(g.time*5),{125,236,210,30})
    elseif e.kind=="boss" then
        circle(vg,e.x,e.y-35+bob,10+math.sin(g.time*6)*1.5,{244,124,43,30})
    end
    nvgSave(vg) nvgTranslate(vg,e.x,e.y+5+bob-lift)
    local sq=e.squash or 0
    if sq>0.001 then nvgScale(vg,1+sq,math.max(0.68,1-sq*0.72)) end
    if e.kind=="hunter" then
        if e.windup>0 then nvgScale(vg,1.08,0.9)
        elseif e.charge>0 then nvgRotate(vg,flip and -0.14 or 0.14) end
    end
    sprite(vg,name,0,0,size,e.hit>0,flip)
    nvgRestore(vg)
    if e.elite then
        local affixColor=e.affix=="swift" and {118,228,248} or e.affix=="molten" and {252,132,68}
            or e.affix=="warded" and {138,196,255} or {238,189,80}
        if e.affix=="molten" then
            ring(vg,e.x,e.y,e.r+5+math.sin(g.time*9)*1.5,{252,126,62,115},1.8)
        elseif e.affix=="swift" then
            ring(vg,e.x,e.y,e.r+4,{118,228,248,110},1.5)
        elseif e.affix=="warded" and (e.shield or 0)>0 then
            ring(vg,e.x,e.y-6,e.r+6,{138,205,255,175},2.2)
        end
        line(vg,e.x-8,headY-12-lift,e.x,headY-17-lift,affixColor,2)
        line(vg,e.x,headY-17-lift,e.x+8,headY-12-lift,affixColor,2)
        if e.affixName then
            text(vg,e.x,headY-24-lift,e.affixName,11,affixColor)
        end
    end
    if (e.chillTime or 0)>0 then
        ring(vg,e.x,e.y,e.r+3,{132,216,246,165},2)
    end
    if e.kind=="boss" and e.bossEnraged then
        ring(vg,e.x,e.y,e.r+7+math.sin(g.time*10)*2,{232,88,198,155},2.2)
    end
    if e.bounty then
        ring(vg,e.x,e.y,e.r+3,{255,210,90,180},2)
        text(vg,e.x,headY-29-lift,"携宝 "..math.ceil(e.escapeTime).."s",13,{255,218,110})
    end
    if e.challengeGuard then
        ring(vg,e.x,e.y,e.r+4,{218,181,112,180},2)
        text(vg,e.x,headY-29-lift,"护卫",12,{255,218,110})
    end
    if e.burnTime>0 then circle(vg,e.x+7,e.y-16,4,{247,118,42,180}) end
    if e.bossRecovery>0 then
        ring(vg,e.x,e.y,e.r+5,{150,226,198,190},2)
        text(vg,e.x,headY-27-lift,"反击窗口",13,{174,240,211})
    end
    if e.hp<e.maxHp or (e.shield or 0)>0 then
        local w=e.kind=="boss" and 76 or 36
        rect(vg,e.x-w/2,headY-9-lift,w,4,{31,14,14})
        rect(vg,e.x-w/2,headY-9-lift,w*math.max(0,e.hp/e.maxHp),3,
            e.bossEnraged and {224,84,186} or e.elite and {218,171,71} or {174,65,56})
        if (e.shield or 0)>0 and (e.maxShield or 0)>0 then
            rect(vg,e.x-w/2,headY-14-lift,w*math.max(0,e.shield/e.maxShield),2.5,{132,214,255})
        end
    end
    if e.windup>0 then
        local reach=e.kind=="hunter" and 235.2 or 231
        local fraction=g:WallFraction(e.x,e.y,e.x+e.chargeX*reach,e.y+e.chargeY*reach,e.r)
        local ex,ey=e.x+e.chargeX*reach*fraction,e.y+e.chargeY*reach*fraction
        line(vg,e.x,e.y,ex,ey,{230,80,60,80},e.r*1.6)
        line(vg,e.x,e.y,ex,ey,{255,152,93,200},2)
        ring(vg,e.x,e.y,e.r+3+math.sin(g.time*24),{249,114,71},2)
    end
end

local heroFrames={"HERO","HERO_B","HERO_C","HERO_D"}

local function drawBarrel(vg,b,g)
    nvgBeginPath(vg) nvgEllipse(vg,b.x,b.y+4,b.r+3,5)
    nvgFillColor(vg,nvgRGBA(0,0,0,135)) nvgFill(vg)
    ring(vg,b.x,b.y,b.r+3,{242,132,68,95},1.5)
    sprite(vg,"BARREL",b.x,b.y+5,2.4,false,false)
    local spark=2.5+math.sin(g.time*16+b.x)*1.2
    circle(vg,b.x,b.y-29,spark+2,{242,132,68,95})
    circle(vg,b.x,b.y-29,spark,{255,224,118,235})
end

local function drawPlayer(vg,g)
    local p=g.player
    if (g.counterTime or 0)>0 then
        ring(vg,p.x,p.y,25+math.sin(g.time*12),{142,225,197,200},2)
        line(vg,p.x-6,p.y-58,p.x,p.y-64,{174,245,216},2)
        line(vg,p.x,p.y-64,p.x+6,p.y-58,{174,245,216},2)
    end
    if (g.counterFlash or 0)>0 then
        local fade=math.min(1,g.counterFlash/0.35)
        ring(vg,p.x,p.y,25+(1-fade)*30,{174,245,216,math.floor(190*fade)},3)
    end
    if g.overdriveTime>0 then
        circle(vg,p.x,p.y-12,31,{247,171,61,35})
        ring(vg,p.x,p.y-12,31+math.sin(g.time*20)*3,{255,202,100,190},2)
    end
    nvgBeginPath(vg) nvgEllipse(vg,p.x,p.y+5,22,7) nvgFillColor(vg,nvgRGBA(0,0,0,155)) nvgFill(vg)
    if p.dashTime>0 then
        for i=1,3 do circle(vg,p.x-p.dashX*i*17,p.y-p.dashY*i*17-16,12,{95,173,209,35}) end
    end
    local heroSprite=p.moving and heroFrames[math.floor(p.walk*1.35)%4+1] or "HERO"
    nvgSave(vg)
    nvgTranslate(vg,p.x,p.y+6)
    if p.invuln>0 and math.sin(g.time*27)>0 then nvgGlobalAlpha(vg,0.5) end
    local sq=p.squash or 0
    if sq>0.001 then nvgScale(vg,1+sq,math.max(0.70,1-sq*0.72)) end
    sprite(vg,heroSprite,0,0,2.75,p.hit>0,math.cos(p.aim)<0)
    nvgRestore(vg)
    for i,w in ipairs(g.loadout) do
        local orbit=(i-1)/math.max(1,#g.loadout)*math.pi*2+g.time*0.35
        local swinging=w.kind==1 and w.swing
        nvgSave(vg)
        if swinging then nvgTranslate(vg,p.x,p.y-10)
        else nvgTranslate(vg,p.x+math.cos(orbit)*24,p.y-14+math.sin(orbit)*18) end
        nvgRotate(vg,w.angle)
        if w.kind==1 then
            local reach=45
            if swinging then
                local s=w.swing
                reach=s.range*g:WallFraction(p.x,p.y,p.x+math.cos(w.angle)*s.range,p.y+math.sin(w.angle)*s.range,2)
            end
            rect(vg,9,-2,11,4,{116,84,47}) rect(vg,19,-3,math.max(0,reach-19),6,{164,181,190})
            rect(vg,19,-3,math.max(0,reach-19),2,{244,246,222}) rect(vg,16,-7,4,14,{196,152,76})
            if swinging then circle(vg,reach,0,3,{255,237,177,220}) end
        elseif w.kind==2 then
            line(vg,12,-18,25,0,{169,126,70},4) line(vg,25,0,12,18,{169,126,70},4)
            line(vg,12,-18,12,18,{218,222,194},1)
        else
            rect(vg,8,-2,31,4,{116,74,45}) circle(vg,38,0,7,{218,108,52}) circle(vg,38,0,3,{255,211,111})
        end
        if w.tier>1 then circle(vg,18,-8,2+w.tier,{223,190,126,160}) end
        nvgRestore(vg)
    end
    for _,b in ipairs(Soul.BladePositions(g)) do
        nvgSave(vg)
        nvgTranslate(vg,b.x,b.y)
        nvgRotate(vg,b.angle)
        circle(vg,0,0,10,{118,236,196,42})
        rect(vg,-11,-2.5,22,5,{138,245,212,230})
        rect(vg,-8,-1,16,2,{238,255,246,245})
        nvgRestore(vg)
    end
end

local function drawSwordSweep(vg,g,s)
    if s.age<s.windup then
        if s.heavy then
            local reach=s.range*g:WallFraction(s.x,s.y,s.x+math.cos(s.angle)*s.range,s.y+math.sin(s.angle)*s.range,2)
            line(vg,s.x,s.y-10,s.x+math.cos(s.angle)*reach,s.y-10+math.sin(s.angle)*reach,{122,203,245,130},2)
            ring(vg,s.x,s.y,12+10*s.age/s.windup,{122,203,245,150},2)
        end
        return
    end
    local fade=1-math.max(0,(s.age-s.windup-s.sweepTime)/(s.duration-s.windup-s.sweepTime))
    local from=math.max(0,s.progress-0.42)
    local points={}
    for i=0,14 do
        local a=s.angle+s.direction*(-s.halfArc+2*s.halfArc*(from+(s.progress-from)*i/14))
        local dx,dy=math.cos(a),math.sin(a)
        local r=s.range*g:WallFraction(s.x,s.y,s.x+dx*s.range,s.y+dy*s.range,2)
        points[#points+1]={x=s.x+dx*r,y=s.y-10+dy*r,ix=s.x+dx*r*0.56,iy=s.y-10+dy*r*0.56}
    end
    nvgBeginPath(vg) nvgMoveTo(vg,points[1].x,points[1].y)
    for i=2,#points do nvgLineTo(vg,points[i].x,points[i].y) end
    for i=#points,1,-1 do nvgLineTo(vg,points[i].ix,points[i].iy) end
    nvgClosePath(vg)
    nvgFillColor(vg,s.heavy and nvgRGBA(122,203,245,math.floor(90*fade)) or nvgRGBA(235,198,119,math.floor(65*fade)))
    nvgFill(vg)
    nvgBeginPath(vg) nvgMoveTo(vg,points[1].x,points[1].y)
    for i=2,#points do nvgLineTo(vg,points[i].x,points[i].y) end
    nvgStrokeWidth(vg,s.heavy and 6 or 4)
    nvgStrokeColor(vg,s.heavy and nvgRGBA(187,230,255,math.floor(230*fade)) or nvgRGBA(255,235,177,math.floor(230*fade)))
    nvgStroke(vg)
end

function View.Draw(vg,g,bounds)
    View.EnsureTextures(vg)
    local layout=View.Layout(g,bounds)
    nvgBeginFrame(vg,layout.w,layout.h,layout.dpr)
    rect(vg,0,0,layout.w,layout.h,{9,11,18})
    if (g.state=="title" or g.state=="daily" or g.state=="journal")
        and View.titleKeyArtImage and View.titleKeyArtImage>0 and nvgImagePattern then
        local scale=math.max(layout.w/960,layout.h/540)*1.04
        local kw,kh=960*scale,540*scale
        local kx=(layout.w-kw)*0.5+math.sin(g.time*0.45)*6
        local ky=(layout.h-kh)*0.5+math.cos(g.time*0.35)*4
        nvgBeginPath(vg)
        nvgRect(vg,0,0,layout.w,layout.h)
        nvgFillPaint(vg,nvgImagePattern(vg,kx,ky,kw,kh,0,View.titleKeyArtImage,0.92))
        nvgFill(vg)
        nvgEndFrame(vg)
        return
    end
    nvgSave(vg)
    local bounded=layout.zoomed or layout.fitted
    if bounded then nvgScissor(vg,layout.x,layout.y,layout.vw,layout.vh) end
    nvgTranslate(vg,layout.ox,layout.oy) nvgScale(vg,layout.scale,layout.scale)
    nvgSave(vg)
    -- Smooth non-resonant Trauma^2 impact motion; HUD and buttons remain stable.
    nvgTranslate(vg,math.sin(g.time*51.7)*g.shake,math.cos(g.time*68.3)*g.shake*0.72)
    View.Room(vg,g)
    if bounded then nvgIntersectScissor(vg,24,64,912,480)
    else nvgIntersectScissor(vg,48,96,864,432) end
    drawTrial(vg,g)
    for _,h in ipairs(g.hazards) do
        circle(vg,h.x,h.y-10,h.r,{215,68,58,45})
        ring(vg,h.x,h.y-10,h.r,{249,106,76,220},2)
        ring(vg,h.x,h.y-10,h.r*math.max(0,h.time/0.9),{255,182,114,200},2)
    end
    for _,d in ipairs(g.drops) do
        local pulse=math.sin(g.time*4+d.x)*2
        local c=d.kind=="heal" and {115,215,129} or {111,210,179}
        nvgSave(vg) nvgTranslate(vg,d.x,d.y-4+pulse)
        if d.treasure then
            rect(vg,-10,-8,20,16,{201,145,52}) rect(vg,-10,-8,20,4,{255,222,112})
            rect(vg,-2,-6,4,13,{255,232,158})
        elseif d.kind=="heal" then
            rect(vg,-3,-8,6,16,c) rect(vg,-8,-3,16,6,c)
        else
            nvgRotate(vg,math.pi/4)
            rect(vg,-4,-4,8,8,c) rect(vg,-1,-1,3,3,{222,246,217})
        end
        nvgRestore(vg)
    end
    for _,c in ipairs(g.clones or {}) do
        local fade=math.max(0.2,math.min(1,c.life/math.max(0.1,c.maxLife or 3)))
        circle(vg,c.x,c.y-6,c.r,{168,128,236,math.floor(20*fade)})
        ring(vg,c.x,c.y-6,24+math.sin(g.time*9)*3,{196,158,252,math.floor(175*fade)},2)
        nvgSave(vg)
        nvgGlobalAlpha(vg,0.55*fade)
        sprite(vg,"HERO",c.x,c.y+6,2.8,false,false)
        nvgRestore(vg)
    end
    for _,s in ipairs(g.melee) do drawSwordSweep(vg,g,s) end
    local entities={}
    for _,e in ipairs(g.enemies) do if not e.dead then entities[#entities+1]={y=e.y,enemy=e} end end
    for _,b in ipairs(g.barrels or {}) do if not b.exploded then entities[#entities+1]={y=b.y,barrel=b} end end
    entities[#entities+1]={y=g.player.y,hero=true}
    table.sort(entities,function(a,b) return a.y<b.y end)
    for _,entry in ipairs(entities) do
        if entry.hero then drawPlayer(vg,g)
        elseif entry.barrel then drawBarrel(vg,entry.barrel,g)
        else drawEnemy(vg,entry.enemy,g) end
    end
    for _,s in ipairs(g.shots) do
        local angle=math.atan(s.vy,s.vx)
        nvgSave(vg) nvgTranslate(vg,s.x,s.y-10) nvgRotate(vg,angle)
        if s.kind=="arrow" then
            if s.recipeGuided or (s.bounces or 0)>0 then
                circle(vg,-3,0,11,{111,224,190,35})
                line(vg,-27,0,10,0,{121,245,206},3)
            else line(vg,-20,0,10,0,{180,218,172},2) end
            line(vg,10,0,3,-5,{237,243,201},2) line(vg,10,0,3,5,{237,243,201},2)
            line(vg,-16,0,-22,-4,{108,185,141},2)
        elseif s.kind=="fireball" then
            circle(vg,-4,0,17,{247,114,49,35}) circle(vg,0,0,9,{241,114,49}) circle(vg,2,0,4,{255,221,128})
        elseif s.kind=="blade" then
            rect(vg,-28,-12,56,24,{116,207,230,50}) rect(vg,-26,-3,52,6,{174,241,244})
        else circle(vg,0,0,9,{134,102,211,110}) circle(vg,0,0,5,{196,164,246}) end
        nvgRestore(vg)
    end
    for _,e in ipairs(g.effects) do
        local k=e.life/e.maxLife
        local c=e.kind=="heal" and {116,224,156} or e.kind=="fire" and {247,141,67}
            or e.kind=="cleave" and {245,130,123}
            or e.kind=="ricochet" and {121,245,206}
            or e.kind=="spread" and {247,141,67}
            or (e.kind=="burst" or e.kind=="evolve") and {255,211,114} or {179,215,223}
        if e.kind=="slash" then
            nvgSave(vg) nvgTranslate(vg,e.x,e.y-12) nvgRotate(vg,e.angle)
            nvgBeginPath(vg) nvgMoveTo(vg,12,-28) nvgBezierTo(vg,145,-115,145,115,12,28)
            nvgStrokeColor(vg,color(c,math.floor(k*190))) nvgStrokeWidth(vg,9*k) nvgStroke(vg) nvgRestore(vg)
        else
            ring(vg,e.x,e.y-10,e.r*(1-k*0.35),{c[1],c[2],c[3],math.floor(k*210)},5*k+1)
        end
    end
    for _,bolt in ipairs(g.lightnings or {}) do
        local alpha=math.floor(245*math.max(0,math.min(1,bolt.life/math.max(0.05,bolt.maxLife or 0.2))))
        local mx,my=(bolt.x1+bolt.x2)*0.5+math.sin(g.time*60+bolt.x1)*9,(bolt.y1+bolt.y2)*0.5-7
        line(vg,bolt.x1,bolt.y1,mx,my,{122,212,255,alpha},4)
        line(vg,mx,my,bolt.x2,bolt.y2,{122,212,255,alpha},4)
        line(vg,bolt.x1,bolt.y1,mx,my,{238,250,255,alpha},1.6)
        line(vg,mx,my,bolt.x2,bolt.y2,{238,250,255,alpha},1.6)
    end
    for _,p in ipairs(g.particles) do
        local k=p.life/p.maxLife
        line(vg,p.x,p.y,p.x-p.vx*0.025,p.y-p.vy*0.025,
            {p.color[1],p.color[2],p.color[3],math.floor(255*k)},p.size*k+0.5)
    end
    for _,f in ipairs(g.floats) do
        local crit=f.text:sub(1,1)=="!"
        local size=(crit and 22 or 16)*(1+math.max(0,f.life-0.68)*1.3)
        text(vg,f.x+1,f.y+2,f.text,size,{15,12,10,180})
        text(vg,f.x,f.y,f.text,size,{f.color[1],f.color[2],f.color[3],math.floor(math.min(1,f.life*2)*255)})
    end
    nvgRestore(vg)
    if not bounded and g.bannerTime>0 and g.state=="playing" then
        rect(vg,290,110,380,32,{14,11,10,195}) text(vg,480,126,g.banner,17,{230,202,144})
    end
    nvgRestore(vg)
    for _,marker in ipairs(Camera.Markers(g,layout)) do
        local c=marker.kind=="danger" and {249,120,100} or marker.kind=="reward" and {241,204,123} or {145,225,193}
        circle(vg,marker.x,marker.y,10,{8,10,12,220})
        nvgSave(vg) nvgTranslate(vg,marker.x,marker.y) nvgRotate(vg,marker.angle)
        nvgBeginPath(vg) nvgMoveTo(vg,7,0) nvgLineTo(vg,-4,-5) nvgLineTo(vg,-4,5) nvgClosePath(vg)
        nvgFillColor(vg,color(c)) nvgFill(vg) nvgRestore(vg)
        local x=marker.x+(marker.side=="left" and 30 or marker.side=="right" and -30 or 0)
        local y=marker.y+(marker.side=="top" and 21 or marker.side=="bottom" and -21 or 0)
        rect(vg,x-18,y-9,36,18,{8,10,12,220}) text(vg,x,y,marker.label,11,c)
    end
    if bounded and g.bannerTime>0 and g.state=="playing" then
        rect(vg,layout.x+4,layout.noticeY+(layout.landscape and 2 or 4),layout.vw-8,
            layout.landscape and 18 or 38,{14,11,10,210})
        nvgFontFace(vg,"dungeon") nvgFontSize(vg,12) nvgTextAlign(vg,NVG_ALIGN_CENTER+NVG_ALIGN_TOP)
        nvgFillColor(vg,nvgRGBA(230,202,144,255))
        nvgTextBox(vg,layout.x+8,layout.noticeY+(layout.landscape and 3 or 8),layout.vw-16,g.banner)
    end
    if bounded and not g.touchActive and g.state=="playing" and g.wave==1 and g.runTime<8
        and not (g._analyticsOnce and g._analyticsOnce.first_move) then
        local gx=layout.x+math.min(110,layout.vw*0.24)
        local gy=layout.y+layout.vh*0.66
        local ox=math.cos(g.time*3.2)*14
        local oy=math.sin(g.time*3.2)*9
        circle(vg,gx,gy,36,{165,194,215,18})
        ring(vg,gx,gy,36+math.sin(g.time*4)*2,{223,190,126,110},1.8)
        circle(vg,gx+ox,gy+oy,13,{223,190,126,155})
        text(vg,gx,gy+50,"按住左半屏拖动",11,{230,202,144,210})
    end
    if g.touchActive and g.state=="playing" then
        local x,y=g.stickScreenX,g.stickScreenY
        circle(vg,x,y,45,{165,194,215,22}) ring(vg,x,y,45,{165,194,215,80},2)
        circle(vg,x+g.stickMX*30,y+g.stickMY*30,17,{179,215,228,135})
    end
    nvgEndFrame(vg)
end

return View

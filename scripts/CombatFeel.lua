-- Shared sword motion and feedback. No engine dependencies; all values use
-- arena coordinates. Rendering consumes these exact swept blade angles.
local Feel={}
Feel.HalfArc=1.30
Feel.HeavyHalfArc=0.65

function Feel.Init(g)
    g.melee={} g.particles={} g.sfx={} g.soundMuted=false
    g.shake=0 g.trauma=0 g.hitPulse=0 g.combo=0 g.comboTime=0 g.maxCombo=0
end

function Feel.AddTrauma(g,amount)
    g.trauma=math.max(0,math.min(1.0,(g.trauma or 0)+(amount or 0)))
    g.shake=math.max(g.shake or 0,g.trauma*g.trauma*7.5)
end

function Feel.Ready(e) return not e.dead and e.born>=0.5 end

function Feel.Burst(g,x,y,count,c,speed)
    -- Cosmetic randomness deliberately never consumes gameplay RNG.
    for i=1,count do
        local a=i*2.399963+g.time*3
        local v=speed*(0.55+(i%5)*0.11)
        local life=0.18+(i%4)*0.055
        g.particles[#g.particles+1]={x=x,y=y,vx=math.cos(a)*v,vy=math.sin(a)*v,
            life=life,maxLife=life,color=c,size=2+i%3}
    end
    while #g.particles>240 do table.remove(g.particles,1) end
end

function Feel.Hit(g,e,crit,source)
    local p=g.player
    local sx,sy=p.x,p.y
    local force=38
    if source then sx=source.x sy=source.y force=source.knockback or force end
    local dx,dy=e.x-sx,e.y-sy
    local len=math.max(1,math.sqrt(dx*dx+dy*dy))
    local resistance=e.kind=="boss" and 0.12 or e.elite and 0.4 or e.kind=="zombie" and 0.45 or 1
    e.kickX=e.kickX+dx/len*force*resistance*9
    e.kickY=e.kickY+dy/len*force*resistance*9
    e.stagger=math.max(e.stagger,e.kind=="boss" and 0 or 0.065)
    e.squash=crit and 0.28 or 0.18
    g.hitPulse=math.max(g.hitPulse,crit and 1 or 0.45)
    if #g.sfx<24 then g.sfx[#g.sfx+1]={kind=crit and "crit" or "hit",x=e.x,haptic=crit and "light" or nil} end
    Feel.AddTrauma(g,crit and 0.36 or 0.12)
    if crit then g.shake=math.max(g.shake,1.6) end
    Feel.Burst(g,e.x,e.y-10,crit and 11 or 6,crit and {255,212,96} or {236,238,224},crit and 205 or 145)
end

function Feel.Death(g,e)
    g.combo=g.comboTime>0 and g.combo+1 or 1
    g.maxCombo=math.max(g.maxCombo or 0,g.combo)
    g.comboTime=1.85
    if g.state=="playing" and (g.combo==10 or g.combo==25 or g.combo==50) then
        g.streakSpeedTime=2.2
        if (g.overdriveTime or 0)<=0 then
            g.frenzyCharge=math.min(10,(g.frenzyCharge or 0)+2)
        end
        local title=g.combo>=50 and "50 连斩 · 暗影无双！" or g.combo>=25 and "25 连斩 · 嗜血狂暴！" or "10 连斩 · 疾步追猎！"
        g:Float(g.player.x,g.player.y-54,title,{255,214,102})
    end
    Feel.Burst(g,e.x,e.y-12,e.kind=="boss" and 28 or e.elite and 16 or 9,
        e.kind=="bat" and {151,129,183} or e.elite and {245,198,96} or {183,153,107},e.kind=="boss" and 270 or 165)
    if e.elite or e.kind=="boss" then
        Feel.AddTrauma(g,e.kind=="boss" and 0.85 or 0.48)
        g.shake=3
    end
end

function Feel.Sword(g,w,angle,stats)
    -- Alternate direction; scale timing down with haste so a slot never has
    -- overlapping swings. Windup -> sweep -> recovery remains visible.
    w.swingIndex=(w.swingIndex or 0)+1
    local direction=w.swingIndex%2==1 and 1 or -1
    local heavy=stats.heavy==true
    local duration=math.min(heavy and 0.36 or 0.24,stats.cooldown*0.8)
    local halfArc=heavy and Feel.HeavyHalfArc or Feel.HalfArc
    local swing={age=0,duration=duration,windup=duration*(heavy and 0.42 or 0.13),sweepTime=duration*(heavy and 0.33 or 0.62),
        angle=angle,halfArc=halfArc,direction=direction,progress=0,heavy=heavy,
        bladeAngle=angle-direction*halfArc,range=stats.range,damage=stats.damage,
        hits={},x=g.player.x,y=g.player.y,slot=w}
    w.swing=swing
    g.melee[#g.melee+1]=swing
    if g.player then g.player.squash=heavy and 0.22 or 0.12 end
    if #g.sfx<24 then g.sfx[#g.sfx+1]={kind="swing",x=g.player.x} end
end

function Feel.UpdateSwords(g,dt)
    for i=#g.melee,1,-1 do
        local s=g.melee[i]
        s.x=g.player.x s.y=g.player.y
        local previous=s.progress
        s.age=s.age+dt
        s.progress=math.max(0,math.min(1,(s.age-s.windup)/s.sweepTime))
        s.bladeAngle=s.angle+s.direction*(-s.halfArc+2*s.halfArc*s.progress)
        s.slot.angle=s.bladeAngle
        if s.age>=s.windup and s.progress>previous then
            local a=s.direction*(-s.halfArc+2*s.halfArc*previous)
            local b=s.direction*(-s.halfArc+2*s.halfArc*s.progress)
            local lo,hi=math.min(a,b),math.max(a,b)
            for _,e in ipairs(g.enemies) do
                if Feel.Ready(e) and not s.hits[e] then
                    local dx,dy=e.x-s.x,e.y-s.y
                    local d=math.sqrt(dx*dx+dy*dy)
                    local offset=math.atan(math.sin(math.atan(dy,dx)-s.angle),math.cos(math.atan(dy,dx)-s.angle))
                    -- Enemy circles may intersect the edge of the sector even
                    -- when their centres are just outside it.
                    local pad=math.asin(math.min(1,e.r/math.max(e.r,d)))
                    if d<=s.range+e.r and offset+pad>=lo and offset-pad<=hi
                        and g:WallFraction(s.x,s.y,e.x,e.y,2)>=1 then
                        s.hits[e]=true
                        g:DamageEnemy(e,s.damage,true,{x=s.x,y=s.y,knockback=s.heavy and 65 or 49})
                    end
                end
            end
            for _,b in ipairs(g.barrels or {}) do
                if not b.exploded then
                    local dx,dy=b.x-s.x,b.y-s.y
                    local d=math.sqrt(dx*dx+dy*dy)
                    local offset=math.atan(math.sin(math.atan(dy,dx)-s.angle),math.cos(math.atan(dy,dx)-s.angle))
                    local pad=math.asin(math.min(1,b.r/math.max(b.r,d)))
                    if d<=s.range+b.r and offset+pad>=lo and offset-pad<=hi then
                        g:DetonateBarrel(b)
                    end
                end
            end
        end
        if s.age>=s.duration then
            if s.slot.swing==s then s.slot.swing=false end
            table.remove(g.melee,i)
        end
    end
end

function Feel.Update(g,dt)
    g.trauma=math.max(0,(g.trauma or 0)-dt*1.65)
    local traumaShake=g.trauma*g.trauma*7.5
    g.shake=math.max(traumaShake,math.max(0,g.shake-dt*18))
    if g.player and (g.player.squash or 0)>0 then
        g.player.squash=math.max(0,g.player.squash-dt*6.8)
    end
    for _,e in ipairs(g.enemies or {}) do
        if (e.squash or 0)>0 then e.squash=math.max(0,e.squash-dt*7.2) end
    end
    g.hitPulse=math.max(0,g.hitPulse-dt*7)
    g.comboTime=math.max(0,g.comboTime-dt)
    if g.comboTime<=0 then g.combo=0 end
    for i=#g.particles,1,-1 do
        local p=g.particles[i]
        p.life=p.life-dt
        p.x=p.x+p.vx*dt p.y=p.y+p.vy*dt
        p.vx=p.vx*math.exp(-7*dt) p.vy=p.vy*math.exp(-7*dt)
        if p.life<=0 then table.remove(g.particles,i) end
    end
end

return Feel

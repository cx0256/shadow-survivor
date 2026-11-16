-- Rendering math only. World geometry, combat, RNG and save data stay owned by
-- Dungeon. Positions here are CSS pixels after DPR, or the 960x624 world.
---@class ArenaCameraAPI
---@field Layout fun(width: number,height: number,dpr: number,playerX?: number,bounds?: table,playerY?: number): table
---@field Screen fun(layout: table,x: number,y: number): number,number
---@field World fun(layout: table,x: number,y: number): number,number
---@field Markers fun(g: table,layout: table): table[]
local Camera={}
local function clamp(value,lo,hi) return math.max(lo,math.min(hi,value)) end

function Camera.Layout(width,height,dpr,playerX,bounds,playerY)
    dpr=math.max(1,dpr)
    local w,h=math.max(1,width/dpr),math.max(1,height/dpr)
    local scale=math.min(w/960,h/624)
    local l={w=w,h=h,dpr=dpr,scale=scale,ox=(w-960*scale)/2,oy=(h-624*scale)/2,
        zoomed=false,x=0,y=0,vw=w,vh=h}
    if not playerX then return l end
    if w>=h then
        if bounds and bounds.fitArena then
            local vx=clamp(bounds.x,0,w-1)
            local noticeY=clamp(bounds.y,0,h-1)
            local vy=math.min(h-1,noticeY+22)
            local vw=math.max(1,math.min(bounds.w,w-vx))
            local vh=math.max(1,math.min(bounds.h-22,h-vy))
            -- Desktop keeps the entire playable room. Fit the visual margins
            -- around actors between the real HUD and controls, without follow.
            l.scale=math.min(scale,vw/912,vh/480)
            l.ox=vx+vw/2-480*l.scale l.oy=vy+vh/2-304*l.scale
            l.fitted=true l.landscape=true l.x=vx l.y=vy l.vw=vw l.vh=vh
            l.noticeY=noticeY l.noticeHeight=22
            return l
        end
        if not bounds or not bounds.followVertical then return l end
        local vx=clamp(bounds.x,0,w-1)
        local noticeY=clamp(bounds.y,0,h-1)
        local noticeHeight=22
        local vy=math.min(h-1,noticeY+noticeHeight)
        local vw=math.max(1,math.min(bounds.w,w-vx))
        local vh=math.max(1,math.min(bounds.h-noticeHeight,h-vy))
        -- Retain actor size on short phones. Crop/follow vertically instead of
        -- shrinking the whole room between a tall HUD and the touch controls.
        local half=vh/scale/2
        local center=half>=240 and 304 or clamp(playerY or 304,64+half,544-half)
        l.oy=vy+vh/2-center*scale
        l.zoomed=true l.landscape=true l.x=vx l.y=vy l.vw=vw l.vh=vh
        l.noticeY=noticeY l.noticeHeight=noticeHeight
        return l
    end
    bounds=bounds or {x=8,y=math.max(96,h*0.2),w=w-16,h=h-math.max(96,h*0.2)-112}
    local vx=clamp(bounds.x,0,w-1)
    local vy=clamp(bounds.y,0,h-1)
    local vw=math.max(1,math.min(bounds.w,w-vx))
    local vh=math.max(1,math.min(bounds.h,h-vy))
    local noticeY=vy
    -- Keep a stable notice strip, including after its text fades. The visual
    -- bounds include the hero's head/hands, beyond its ground collision circle.
    vy=vy+44 vh=math.max(1,vh-44)
    local zoom=math.min(vw/480,vh/480)
    -- Dense context controls on short phones may require a smaller scale.
    -- Still fit the full sprite into the safe area instead of falling back to
    -- a full-screen projection underneath those controls.
    local half=vw/zoom/2
    local center=half>=456 and 480 or clamp(playerX,24+half,936-half)
    l.scale=zoom l.ox=vx+vw/2-center*zoom l.oy=vy+vh/2-304*zoom
    l.zoomed=true l.x=vx l.y=vy l.vw=vw l.vh=vh l.noticeY=noticeY
    return l
end

function Camera.Screen(l,x,y) return l.ox+x*l.scale,l.oy+y*l.scale end
function Camera.World(l,x,y) return (x/l.dpr-l.ox)/l.scale,(y/l.dpr-l.oy)/l.scale end

function Camera.Markers(g,l)
    if not l.zoomed then return {} end
    local targets={}
    local function add(x,y,label,kind)
        local sx,sy=Camera.Screen(l,x,y)
        if sx>=l.x and sx<=l.x+l.vw and sy>=l.y and sy<=l.y+l.vh then return end
        targets[#targets+1]={x=sx,y=sy,label=label,kind=kind}
    end
    -- Never discard an active charge warning in favour of a reward marker.
    for _,e in ipairs(g.enemies) do
        if not e.dead and e.born>=0.5 then
            if (e.kind=="hunter" or e.kind=="boss") and (e.windup>0 or e.charge>0) then
                add(e.x,e.y,"冲锋","danger")
            elseif e.challengeGuard then add(e.x,e.y,"护卫","objective")
            elseif e.kind=="boss" then add(e.x,e.y,"首领","danger")
            elseif e.bounty then add(e.x,e.y,"追宝","reward") end
        end
    end
    local trial=g.trial
    if trial then
        if trial.kind=="rift" and trial.state=="active" then add(trial.x,trial.y,"裂隙","objective") end
        if trial.exit and not trial.exit.used then add(trial.exit.x,trial.exit.y,"撤离","objective") end
    end
    for _,drop in ipairs(g.drops) do
        if drop.treasure and not drop.collected then add(drop.x,drop.y,"宝箱","reward") break end
    end
    local px,py=Camera.Screen(l,g.player.x,g.player.y)
    -- At a wall the player's centre can be nearer the edge than the marker
    -- inset. Start the clipping ray inside that inset to keep t nonnegative.
    px=clamp(px,l.x+12,l.x+l.vw-12) py=clamp(py,l.y+12,l.y+l.vh-12)
    local markers={}
    for _,target in ipairs(targets) do
        local dx,dy=target.x-px,target.y-py
        local left,right,top,bottom=l.x+12,l.x+l.vw-12,l.y+12,l.y+l.vh-12
        local tx=dx>0 and (right-px)/dx or dx<0 and (left-px)/dx or math.huge
        local ty=dy>0 and (bottom-py)/dy or dy<0 and (top-py)/dy or math.huge
        local outsideX=target.x<l.x or target.x>l.x+l.vw
        local outsideY=target.y<l.y or target.y>l.y+l.vh
        if outsideX and not outsideY then ty=math.huge
        elseif outsideY and not outsideX then tx=math.huge end
        local t=math.max(0,math.min(tx,ty))
        local side=tx<=ty and (dx>0 and "right" or "left") or (dy>0 and "bottom" or "top")
        markers[#markers+1]={x=clamp(px+dx*t,left,right),y=clamp(py+dy*t,top,bottom),
            targetX=target.x,targetY=target.y,label=target.label,kind=target.kind,side=side}
    end
    -- Separate labels along each edge. Arrow headings still point at the real
    -- target, so spacing does not invent a new movement or charge direction.
    for _,side in ipairs({"left","right","top","bottom"}) do
        local edge={}
        local vertical=side=="left" or side=="right"
        local axis=vertical and "y" or "x"
        for _,marker in ipairs(markers) do if marker.side==side then edge[#edge+1]=marker end end
        table.sort(edge,function(a,b) return a[axis]<b[axis] end)
        local lo=vertical and l.y+12 or l.x+12
        local hi=vertical and l.y+l.vh-12 or l.x+l.vw-12
        local gap=math.min(24,(hi-lo)/math.max(1,#edge-1))
        local previous=lo-gap
        for i,marker in ipairs(edge) do
            marker[axis]=clamp(marker[axis],previous+gap,hi-(#edge-i)*gap)
            previous=marker[axis]
        end
    end
    for _,marker in ipairs(markers) do marker.angle=math.atan(marker.targetY-marker.y,marker.targetX-marker.x) end
    return markers
end

return Camera

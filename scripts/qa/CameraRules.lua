-- Pure projection checks; these cannot establish rendering or touch delivery.
---@type ArenaCameraAPI
local Camera=require "ArenaCamera"
local checks=0
local function check(ok,message) assert(ok,message) checks=checks+1 end
local function close(a,b) return math.abs(a-b)<0.000001 end
for _,dpr in ipairs({1,2,3}) do
    local bounds={x=8,y=130,w=304,h=320}
    for _,x in ipairs({63,150,263,264,265,400,480,600,695,696,697,800,897}) do
        local l=Camera.Layout(320*dpr,568*dpr,dpr,x,bounds)
        check(l.zoomed and l.scale>320/960*1.7,"portrait actors gain visible size without enlarging world geometry")
        for _,y in ipairs({111,155,312,480,513}) do
            local sx,sy=Camera.Screen(l,x,y)
            local wx,wy=Camera.World(l,sx*dpr,sy*dpr)
            check(close(wx,x) and close(wy,y),"camera input inversion round-trips at each density and boundary")
            local radius=15*l.scale
            check(sx-radius>=bounds.x-0.001 and sx+radius<=bounds.x+bounds.w+0.001
                and sy-radius>=bounds.y-0.001 and sy+radius<=bounds.y+bounds.h+0.001,
                "the complete player circle remains inside the HUD-safe viewport")
            check(sx-24*l.scale>=l.x-0.001 and sx+24*l.scale<=l.x+l.vw+0.001
                and sy-42*l.scale>=l.y-0.001 and sy+6*l.scale<=l.y+l.vh+0.001,
                "the complete hero sprite, including its head and hands, survives edge clipping")
        end
        local next=Camera.Layout(320*dpr,568*dpr,dpr,x+1,bounds)
        check(math.abs(next.ox-l.ox)<=l.scale+0.001,"horizontal follow has no jumps at clamp boundaries")
    end
    for _,size in ipairs({{844,390},{1920,1080}}) do
        local l=Camera.Layout(size[1]*dpr,size[2]*dpr,dpr,80,bounds)
        local scale=math.min(size[1]/960,size[2]/624)
        check(not l.zoomed and close(l.scale,scale) and close(l.ox,(size[1]-960*scale)/2)
            and close(l.oy,(size[2]-624*scale)/2),"landscape retains the original full-arena projection")
    end
end
local l=Camera.Layout(320,568,1,100,{x=8,y=130,w=304,h=320})
local g={player={x=100,y=312},enemies={},drops={},trial={kind="rift",state="active",x=850,y=250,
    exit={x=850,y=250,used=false}}}
for i=1,4 do g.enemies[i]={kind="hunter",x=850,y=250,born=0.5,windup=0.65,charge=0,dead=false} end
g.enemies[5]={kind="boss",x=850,y=250,born=0.5,windup=0,charge=0,dead=false}
g.enemies[6]={kind="bat",x=850,y=250,born=0.5,windup=0,charge=0,dead=false,bounty=true}
g.drops={{x=850,y=250,treasure=true,collected=false}}
local markers=Camera.Markers(g,l)
check(#markers==9,"all simultaneous charge warnings and reward/objective cues survive a crowded edge")
local ys={}
for _,m in ipairs(markers) do
    check(m.side=="right" and m.x>=l.x+10 and m.x<=l.x+l.vw-10
        and m.y>=l.y+10 and m.y<=l.y+l.vh-10,"edge markers stay inside the visible safe area")
    check(math.cos(m.angle)*(m.targetX-m.x)+math.sin(m.angle)*(m.targetY-m.y)>0,
        "a spaced arrow continues to point toward its actual world target")
    ys[#ys+1]=m.y
end
table.sort(ys)
for i=2,#ys do check(ys[i]-ys[i-1]>=23.99,"crowded edge labels have distinct rows") end
g.enemies={} g.drops={} g.trial.exit.used=true g.trial.state="won"
check(#Camera.Markers(g,l)==0,"completed and collected objectives cannot leave stale direction cues")
g.enemies={{kind="hunter",x=200,y=312,born=0.5,windup=0.65,charge=0,dead=false}}
check(#Camera.Markers(g,l)==0,"an on-screen attacker does not duplicate its warning at the edge")
g.enemies[1].x=850 g.enemies[1].born=0.1
check(#Camera.Markers(g,l)==0,"an enemy in its harmless spawn phase is not labelled as an active charge")
g.enemies[1].born=0.5 g.enemies[1].dead=true
check(#Camera.Markers(g,l)==0,"dead enemies never leave charge markers")
math.randomseed(20261110) local expected=math.random()
math.randomseed(20261110) Camera.Layout(320,568,1,100) Camera.Markers(g,l)
check(math.random()==expected,"camera and indicators never consume combat randomness")
local tight=Camera.Layout(320,480,1,100,{x=8,y=105,w=304,h=265})
check(tight.y>=tight.noticeY+44,"portrait notices have a separate strip above the visible actor region")
local crowded=Camera.Layout(320,480,1,100,{x=8,y=220,w=304,h=150})
local cx,cy=Camera.Screen(crowded,100,111)
check(crowded.zoomed and cx-24*crowded.scale>=crowded.x and cy-42*crowded.scale>=crowded.y,
    "dense context controls on short phones keep the hero visible instead of drawing it under the HUD")
local topEdge={player={x=100,y=111},enemies={},trial={},drops={{x=850,y=108,treasure=true,collected=false}}}
check(Camera.Markers(topEdge,tight)[1].side=="right",
    "a player close to the top wall still gets the correct horizontal target edge")
g.enemies={{kind="zombie",x=850,y=312,born=0.5,windup=0,charge=0,dead=false,challengeGuard=true}}
check(Camera.Markers(g,l)[1].label=="护卫","an optional guard remains discoverable outside the portrait viewport")
g.enemies[1].dead=true
check(#Camera.Markers(g,l)==0,"a defeated guard removes its direction cue immediately")
for _,dpr in ipairs({1,2,3}) do
    local safe={x=8,y=124,w=552,h=140,followVertical=true}
    for _,x in ipairs({63,480,897}) do
        for _,y in ipairs({111,200,312,420,513}) do
            local camera=Camera.Layout(568*dpr,320*dpr,dpr,x,safe,y)
            local sx,sy=Camera.Screen(camera,x,y)
            check(camera.landscape and close(camera.scale,320/624),
                "short landscape retains actor size rather than shrinking the whole room")
            check(sx-24*camera.scale>=camera.x and sx+24*camera.scale<=camera.x+camera.vw
                and sy-42*camera.scale>=camera.y and sy+6*camera.scale<=camera.y+camera.vh,
                "the complete landscape hero stays outside HUD and controls at each wall and corner")
            local wx,wy=Camera.World(camera,sx*dpr,sy*dpr)
            check(close(wx,x) and close(wy,y),"vertical follow input inversion round-trips at every density")
            local next=Camera.Layout(568*dpr,320*dpr,dpr,x,safe,y+1)
            check(math.abs(next.oy-camera.oy)<=camera.scale+0.001,"vertical clamp transitions are continuous")
        end
    end
    local followed=Camera.Layout(568*dpr,320*dpr,dpr,480,safe,111)
    local target={player={x=480,y=111},enemies={},drops={{x=480,y=513,treasure=true,collected=false}},trial={}}
    local cues=Camera.Markers(target,followed)
    check(#cues==1 and cues[1].side=="bottom","cropped landscape treasure keeps a direction cue")
end
for _,dpr in ipairs({1,2,3}) do
    for _,size in ipairs({{960,624},{1280,720},{1632,918}}) do
        local safe={x=8,y=130,w=size[1]-16,h=size[2]-220,fitArena=true}
        local camera=Camera.Layout(size[1]*dpr,size[2]*dpr,dpr,63,safe,111)
        check(camera.fitted and not camera.zoomed,"desktop fits the complete room without follow or zoom cropping")
        for _,x in ipairs({63,480,897}) do for _,y in ipairs({111,312,513}) do
            local sx,sy=Camera.Screen(camera,x,y)
            check(sx-24*camera.scale>=camera.x and sx+24*camera.scale<=camera.x+camera.vw
                and sy-42*camera.scale>=camera.y and sy+6*camera.scale<=camera.y+camera.vh,
                "desktop hero head and hands remain inside the HUD-safe view at every corner")
            local wx,wy=Camera.World(camera,sx*dpr,sy*dpr)
            check(close(wx,x) and close(wy,y),"fitted desktop input conversion round-trips")
            local next=Camera.Layout(size[1]*dpr,size[2]*dpr,dpr,x,safe,y)
            check(close(next.ox,camera.ox) and close(next.oy,camera.oy),"desktop projection does not follow movement")
        end end
        for _,point in ipairs({{24,64},{936,544}}) do
            local sx,sy=Camera.Screen(camera,point[1],point[2])
            check(sx>=camera.x-0.001 and sx<=camera.x+camera.vw+0.001
                and sy>=camera.y-0.001 and sy<=camera.y+camera.vh+0.001,
                "desktop includes the full visual arena instead of cropping its walls")
        end
    end
end
print("[CameraRules] "..checks.." projections, density, safe bounds, edge cues and unchanged RNG checks passed")
return checks

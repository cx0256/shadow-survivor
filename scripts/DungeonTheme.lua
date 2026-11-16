-- Obsidian / engraved copper / vermilion. Shared by every game surface.
local UI=require "urhox-libs/UI"
local T={}
T.C={ink={10,15,19,255},panel={18,25,30,255},raised={25,34,39,255},
    line={66,71,68,255},gold={218,181,112,255},paper={236,230,210,255},
    muted={156,165,160,255},red={209,87,71,255},jade={111,200,167,255},blue={111,184,212,255}}
T.Tiers={"I","II","III","IV"}
T.Rarity={{153,164,160,255},{111,200,167,255},{181,150,219,255},{240,191,97,255}}
T.Weapon={T.C.gold,T.C.jade,T.C.red}

-- Keep Maker's default density scaling, but size touch targets in CSS pixels.
-- A 42-unit button otherwise becomes only 28-31px tall on a phone.
function T.TouchLayout()
    return math.min(graphics:GetWidth(),graphics:GetHeight())/math.max(1,graphics:GetDPR())<600
end

function T.CssScale()
    if UI.GetWidth()<=0 then return 1 end
    return graphics:GetWidth()/math.max(1,graphics:GetDPR())/UI.GetWidth()
end

function T.TouchUnits(value)
    return T.TouchLayout() and value/T.CssScale() or value
end

function T.ButtonHeight()
    return math.max(42,T.TouchUnits(44))
end

function T.Label(value,size,c,align,id)
    local _,newlines=tostring(value):gsub("\n","")
    return UI.Label{id=id,text=tostring(value),fontSize=size or 14,fontColor=c or T.C.paper,
        textAlign=align or "left",whiteSpace="normal",wordBreak="break-word",lineHeight=1.3,
        minHeight=newlines>0 and ((size or 14)*1.3*(newlines+1)+2) or nil,
        flexShrink=1,pointerEvents="none"}
end

function T.Button(value,action,width,id,variant)
    local primary=variant=="primary"
    return UI.Button{id=id,text=value,onClick=action,width=width or "100%",minHeight=T.ButtonHeight(),height=T.ButtonHeight(),
        flexShrink=1,fontSize=T.TouchUnits(13),borderRadius=2,borderWidth=1,
        backgroundColor=primary and T.C.gold or T.C.raised,
        hoverBackgroundColor=primary and {239,205,144,255} or {43,53,56,255},
        pressedBackgroundColor=primary and {172,132,69,255} or T.C.ink,
        textColor=primary and T.C.ink or T.C.paper,
        borderColor=primary and T.C.gold or T.C.line,
        disabledBackgroundColor=T.C.ink,disabledTextColor=T.C.muted,
        disabledBorderColor=T.C.line}
end

function T.Panel(children,props)
    props=props or {}
    props.children=children props.padding=props.padding or 14 props.gap=props.gap or 9
    props.backgroundColor=props.backgroundColor or T.C.panel
    props.borderColor=props.borderColor or T.C.line props.borderWidth=props.borderWidth or 1
    props.borderRadius=2
    return UI.Panel(props)
end

-- Keep actions on the same baseline even when neighboring descriptions wrap.
-- Reserve the footer in normal flow; its absolute position is relative to the
-- stretched card, rather than relying on a spacer with an auto-sized parent.
function T.ActionCard(children,action,props)
    props=props or {}
    local inset=props.padding or 12
    local actionHeight=T.ButtonHeight()
    -- Existing card budgets are UI units. Grow the content budget alongside
    -- menu typography, without scaling the already compensated touch footer.
    if T.TouchLayout() then
        for _,key in ipairs({"height","minHeight"}) do
            if type(props[key])=="number" then
                props[key]=actionHeight+T.TouchUnits(math.max(0,props[key]-actionHeight))
            end
        end
    end
    props.paddingBottom=inset+actionHeight+(props.gap or 8)
    children[#children+1]=UI.Panel{position="absolute",left=inset,right=inset,bottom=inset,
        height=actionHeight,flexShrink=0,children={action}}
    return T.Panel(children,props)
end

---@param widget Widget
function T.ApplyMenuTypography(widget)
    if not T.TouchLayout() then return end
    local p=widget.props
    local minimum=T.TouchUnits(11)
    if widget._className=="Label" and type(p.text)=="string" then
        local size=math.max(p.fontSize or 14,minimum)
        if size~=(p.fontSize or 14) then
            local _,lines=p.text:gsub("\n","")
            local previousHeight=type(p.minHeight)=="number" and p.minHeight or 0
            -- Refresh text too: this Label version recalculates intrinsic
            -- nowrap width on a text update, even when the string is unchanged.
            widget:SetStyle({fontSize=size,text=p.text,
                minFontSize=minimum,
                minHeight=lines>0 and math.max(previousHeight,size*1.3*(lines+1)+2) or p.minHeight})
        else widget:SetStyle({minFontSize=minimum}) end
    elseif widget._className=="Button" then
        widget:SetStyle({minFontSize=minimum})
    end
    for _,child in ipairs(widget:GetChildren()) do T.ApplyMenuTypography(child) end
end

function T.Row(children,props)
    props=props or {}
    props.children=children props.flexDirection="row" props.gap=props.gap or 8
    props.alignItems=props.alignItems or "center"
    -- Auto-width row text must measure intrinsically. Wrapped text without a
    -- definite width can otherwise collapse to zero in Yoga's measure pass.
    for _,child in ipairs(children) do
        if type(child.props.text)=="string" then child:SetStyle({whiteSpace="nowrap"}) end
    end
    return UI.Panel(props)
end

function T.Rule(c)
    return UI.Panel{width="100%",height=1,flexShrink=0,backgroundColor=c or T.C.line}
end

function T.Header(kicker,title,subtitle)
    return T.Row({UI.Panel{width=48,height=58,flexShrink=0,padding=4,borderColor=T.C.red,borderWidth=1,
        backgroundColor={56,27,26,255},alignItems="center",justifyContent="center",children={
            UI.Label{text="影",fontSize=27,fontColor=T.C.red,textAlign="center",whiteSpace="nowrap"}}},
        UI.Panel{flexGrow=1,flexBasis=0,gap=5,children={T.Label(kicker,10,T.C.gold),
            T.Label(title,26,T.C.paper),T.Label(subtitle,12,T.C.muted)}}},{gap=14})
end

function T.Badge(value,c)
    local name=T.Label(value,11,c or T.C.gold,"center")
    name:SetStyle({whiteSpace="nowrap",flexShrink=0})
    return UI.Panel{paddingHorizontal=8,paddingVertical=4,borderWidth=1,borderRadius=1,
        flexShrink=0,borderColor=c or T.C.line,backgroundColor=T.C.ink,children={name}}
end

function T.WeaponName(kind,tier)
    local names={"铁剑","长弓","法杖"}
    return names[kind].."  "..T.Tiers[tier]
end

return T

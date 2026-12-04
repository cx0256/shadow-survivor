-- Engine-independent simulation. Coordinates use the original 960 x 624 arena.
-- Collision plan (all distances below are design-space pixels):
--   [48px wall]  (hero r=15) ---- arrow segment ---- (enemy r=12..27)
--   [pillar AABB] blocks every actor and projectile; segment hits are sorted
--   by travel distance, so a wall always wins over a target behind it.
-- Tangency is permitted for actors; projectiles include their radius in sweeps.
---@class DungeonModuleAPI
---@field New fun(saved: table): table
---@field Weapons table[]
---@field Arenas table[]
---@field Contracts table[]
---@field Themes table[]
---@type SurvivorRulesAPI
local Survival=require "Survival"
---@class CombatFeelAPI
---@field HalfArc number
---@field HeavyHalfArc number
---@field Init fun(g: table)
---@field AddTrauma fun(g: table, amount: number)
---@field Burst fun(g: table, x: number, y: number, count: number, c: number[], speed: number)
---@field Ready fun(e: table): boolean
---@field Death fun(g: table, e: table)
---@field Hit fun(g: table, e: table, crit: boolean, source?: table)
---@field Sword fun(g: table, w: table, angle: number, stats: table)
---@field UpdateSwords fun(g: table, dt: number)
---@field Update fun(g: table, dt: number)
---@type CombatFeelAPI
local Feel=require "CombatFeel"
---@class RunDirectorAPI
---@field Init fun(g: table)
---@field Kill fun(g: table, e: table)
---@field BeginWave fun(g: table)
---@field Formation fun(g: table)
---@field Frame fun(g: table, dt: number)
---@field Ignite fun(g: table): boolean
---@type RunDirectorAPI
local Director=require "RunDirector"
local Trials=require "CombatTrials"
---@class WeaponEvolutionsAPI
---@field Init fun(g: table)
---@field Status fun(g: table, kind: number, route?: string): table
---@field Evolve fun(g: table, kind: number, route?: string): boolean, string
---@field SelectSwordRoute fun(g: table, route: string): boolean, string
---@field AfterAttack fun(g: table, w: table, stats: table)
---@field Bounce fun(g: table, shot: table, hitEnemy: table, x: number, y: number): boolean
---@field OnKill fun(g: table, e: table)
---@field Definitions table[]
---@type WeaponEvolutionsAPI
local WeaponEvolutions=require "WeaponEvolutions"
local ProgressSave=require "ProgressSave"
local RewardAds=require "RewardAds"
---@type AnalyticsAPI
local Analytics=require "Analytics"
---@type DailyTrialAPI
local DailyTrial=require "DailyTrial"
---@type AchievementsAPI
local Achievements=require "Achievements"
---@type SeasonPassAPI
local SeasonPass=require "SeasonPass"
---@type CloudSyncAPI
local CloudSync=require "CloudSync"
---@type SoulBlessingsAPI
local Soul=require "SoulBlessings"
local Dungeon = {}
Dungeon.__index = Dungeon

Dungeon.W = 960
Dungeon.H = 624
Dungeon.Arenas=Survival.Arenas
Dungeon.Contracts=Survival.Contracts
Dungeon.Themes=Survival.Themes
Dungeon.Weapons = {
    {id="sword", name="铁剑", detail="交替横斩 · 扇形击退", range=112, cooldown=0.54, damage=1.25, color={223,190,126}},
    {id="bow", name="游侠长弓", detail="高速箭矢 · 穿透两名敌人", range=460, cooldown=0.88, damage=0.95, color={111,213,173}},
    {id="staff", name="余烬法杖", detail="火球命中 · 范围爆炸", range=365, cooldown=1.20, damage=1.40, color={238,133,85}},
}
local ENEMIES = {
    skeleton={hp=19,atk=10,speed=110,r=14,xp=5,sprite="SKEL"},
    bat={hp=12,atk=8,speed=172,r=12,xp=4,sprite="BAT"},
    zombie={hp=62,atk=16,speed=80,r=18,xp=8,sprite="ZOMBIE"},
    mage={hp=32,atk=12,speed=84,r=14,xp=7,sprite="MAGE"},
    hunter={hp=58,atk=16,speed=114,r=16,xp=9,sprite="HUNTER"},
    boss={hp=780,atk=23,speed=84,r=27,xp=90,sprite="BRUTE"},
}
local WAVE_HP_SCALE={1.00,1.19,1.41,1.66,1.95,2.28,2.58,1+7*0.27}
local function waveHpScale(wave)
    local w=math.max(1,math.floor(wave or 1))
    if w<=8 then return WAVE_HP_SCALE[w] end
    return (1+7*0.27)*(1.16^(w-8))
end
local DEFEAT_FEEDBACK={
    hunter_charge={"猎手冲锋","看到直线预警后横向离开，别沿着冲锋方向后退。"},
    boss_charge={"首领冲锋","横向离开红色预警线，别沿着冲锋方向后退。"},
    mage_projectile={"法师飞弹","持续横向移动，利用柱体挡住飞弹。"},
    mage_hazard={"法师地面法阵","脚下出现预警圈时先离开，再寻找输出位置。"},
    skeleton_contact={"骷髅近身","保持移动，在追兵合围前从空隙穿出去。"},
    bat_contact={"蝙蝠近身","留出退路，快速敌人贴近时用翻滚脱身。"},
    zombie_contact={"僵尸近身","绕开厚血前排，别在狭窄处与它硬挤。"},
    mage_contact={"法师近身","接近法师时留好退路，别同时站进预警圈。"},
    hunter_contact={"猎手近身","与猎手留出距离，给下一次直线预警留躲避空间。"},
    boss_contact={"首领近身","避免贴身停留，先留出移动和翻滚的空间。"},
    spike_trap={"暗影地刺","留意地面石格橙光预警，地刺升起时绕开或用翻滚穿过；也可引诱怪物踩刺。"},
    unknown={"受到伤害","留出退路，利用翻滚躲过实际攻击后再反击。"},
}
local function clamp(v,a,b) return math.max(a,math.min(b,v)) end
local function distance(a,b) return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2) end
local function chargeLocked(e)
    return (e.kind=="hunter" or e.kind=="boss") and (e.windup>0 or e.charge>0 or e.bossRecovery>0)
end
local function number(v,default,max)
    if type(v)~="number" or v~=v or tostring(v):lower():find("nan",1,true) then return default end
    -- Bound before integer conversion; native NaN comparisons/floor can differ
    -- from desktop Lua and must not turn invalid legacy totals into achievements.
    local limit=max or 100000000
    if v<=0 then return 0 end
    if v>=limit then return limit end
    return math.floor(v)
end

---@return table
function Dungeon.New(saved)
    local self=setmetatable({},Dungeon)
    self:Init(saved or {})
    return self
end

function Dungeon:Init(saved)
    self.save={gold=number(saved.gold,0),runs=number(saved.runs,0),clears=number(saved.clears,0),
        kills=number(saved.kills,0),bestFloor=number(saved.bestFloor,0,5),
        hp=number(saved.hp,0,5),atk=number(saved.atk,0,5),bestWave=number(saved.bestWave,0,8)}
    self.save.journal=ProgressSave.NormalizeJournal(saved.journal)
    self.journalNewGoals={} self.journalRevision=0 self.journalSettled=false
    self.state="title" --[[@as string]]
    self.weapon=1
    self.floor=1
    self.wave=0
    self.enemies={}
    self.shots={}
    self.hazards={}
    self.drops={}
    self.effects={}
    self.floats={}
    self.pillars={}
    self.barrels={}
    self.spikes={}
    self.springs={}
    self.barrelsDetonated=0
    self.springsUsed=0
    self.springBuffTime=0
    self.equipment={}
    self.pendingLoot={}
    self.portal=false
    self.banner="暗影地牢"
    self.bannerTime=0
    self.time=0
    self.runTime=0
    self.gold=0
    self.kills=0
    self.damageTaken=0
    self.pendingDefeatSource=false
    self.reviveCountdown=0
    self.settled=false
    self.newBestWave=false
    self.saveDirty=false
    self.player={x=480,y=486,r=15,hp=150,maxHp=150,atk=20,speed=245,haste=1,leech=0,burn=0,explode=0,def=2,crit=0.08,
        aim=-math.pi/2,attackCd=0,invuln=0,dashTime=0,dashCd=0,dashX=0,dashY=-1,
        whirlCd=0,bladeCd=0,potions=3,hit=0,moving=false,walk=0,vx=0,vy=0}
    self.waveActive=false self.loadout={} self.returnState="shop"
    Survival.Init(self)
    Feel.Init(self)
    Director.Init(self)
    Trials.Init(self)
    self.counterTime=0 self.counterRecovery=0 self.counterFlash=0 self.perfectDodges=0
    WeaponEvolutions.Init(self)
end

function Dungeon:Start() Survival.Start(self) end
function Dungeon:SetWeapon(index)
    if self.state=="title" and Dungeon.Weapons[index] then self.starter=index self.weapon=index end
end
function Dungeon:SetArena(index)
    if self.state~="title" or type(index)~="number" or not Dungeon.Arenas[index] then return false end
    self.arena=index
    if self.theme>1 and Dungeon.Themes[self.theme].arena~=index then self.theme=1 end
    return true
end
function Dungeon:SetContract(index)
    if self.state~="title" or type(index)~="number" or not Dungeon.Contracts[index] then return false end
    self.contract=index
    return true
end
function Dungeon:SetTheme(index)
    if self.state~="title" or type(index)~="number" or not Dungeon.Themes[index] then return false end
    self.theme=index
    local theme=Dungeon.Themes[index]
    if theme.arena then
        self.arena=theme.arena self.starter=theme.starter self.weapon=theme.starter
        self.role=theme.role self.contract=theme.contract
    end
    return true
end
function Dungeon:BeginWave() return Survival.BeginWave(self) end
function Dungeon:BuyShop(index) return Survival.Buy(self,index) end
function Dungeon:RerollShop() return Survival.Reroll(self) end
function Dungeon:FreeRerollShop() return Survival.FreeReroll(self) end
function Dungeon:RequestRewardAd() return RewardAds.Request(self) end
function Dungeon:RequestReviveAd() return RewardAds.RequestRevive(self) end
function Dungeon:ShopLocked() return RewardAds.Locked(self) end
function Dungeon:RerollCost() return Survival.RerollCost(self) end
function Dungeon:LockOffer(index) Survival.Lock(self,index) end
function Dungeon:SellWeapon(index) return Survival.Sell(self,index) end
function Dungeon:WeaponStats(w) return Survival.Stats(self,w,Dungeon.Weapons) end
function Dungeon:WeaponCount(kind) return Survival.Count(self,kind) end
function Dungeon:ClaimForge(kind) return Survival.ClaimForge(self,kind) end
function Dungeon:RequestExit() return Trials.RequestExit(self) end
function Dungeon:RequestChallenge() return Trials.RequestChallenge(self) end
function Dungeon:ToggleWaveRisk() return Trials.ToggleRisk(self) end
function Dungeon:RiskBlocksPotion() return Trials.BlocksPotion(self) end
function Dungeon:RecipeStatus(kind,route) return WeaponEvolutions.Status(self,kind,route) end
function Dungeon:EvolveWeapon(kind,route) return WeaponEvolutions.Evolve(self,kind,route) end
function Dungeon:SelectSwordRoute(route) return WeaponEvolutions.SelectSwordRoute(self,route) end
function Dungeon:SelectWeaponRoute(kind,route) return WeaponEvolutions.SelectRoute(self,kind,route) end
function Dungeon:RecordJournal(event) return ProgressSave.RecordJournal(self,event) end
function Dungeon:MasteryGoals() return ProgressSave.Goals(self.save.journal) end
function Dungeon:BranchGoals() return ProgressSave.BranchGoals(self.save.journal) end
function Dungeon:Unlocks(unlockAll) return ProgressSave.Unlocks(self.save,unlockAll) end
function Dungeon:ToggleSeason() return SeasonPass.Toggle(self) end
function Dungeon:ContinueEndless() return Survival.ContinueEndless(self) end
function Dungeon:ChoosePerk(index) return Soul.ChoosePerk(self,index) end
function Dungeon:UpgradeSanctuary(key) return Soul.UpgradeSanctuary(self,key) end
function Dungeon:ResetSanctuary() return Soul.ResetSanctuary(self) end

function Dungeon:SubmitQuickFeedback(topic)
    if topic~="smooth" and topic~="ui_crowded" and topic~="too_hard" then return false end
    self.save.journal.feedbackPrompted=math.min(2,(self.save.journal.feedbackPrompted or 0)+1)
    self.save.journal.lastFeedback=topic
    self.saveDirty=true
    self.journalRevision=self.journalRevision+1
    Analytics.Track(self,"quick_feedback",{topic=topic,wave=self.wave,runs_total=self.save.runs})
    return true
end

function Dungeon:DismissFeedbackPrompt()
    self.save.journal.feedbackPrompted=math.min(2,(self.save.journal.feedbackPrompted or 0)+1)
    self.saveDirty=true
    self.journalRevision=self.journalRevision+1
end

function Dungeon:Banner(text)
    self.banner=text
    self.bannerTime=2.3
end



function Dungeon:HitsWall(x,y,r)
    if x-r<48 or x+r>912 or y-r<96 or y+r>528 then return true end
    for _,b in ipairs(self.pillars) do
        local dx=x-clamp(x,b.x,b.x+b.w)
        local dy=y-clamp(y,b.y,b.y+b.h)
        if dx*dx+dy*dy<r*r then return true end
    end
    return false
end

function Dungeon:Move(e,dx,dy)
    local steps=math.max(1,math.ceil(math.max(math.abs(dx),math.abs(dy))/6))
    for _=1,steps do
        if not self:HitsWall(e.x+dx/steps,e.y,e.r) then e.x=e.x+dx/steps end
        if not self:HitsWall(e.x,e.y+dy/steps,e.r) then e.y=e.y+dy/steps end
    end
end

function Dungeon:SpawnEnemy(kind,x,y,elite)
    local data=ENEMIES[kind]
    local scale=waveHpScale(self.wave)
    local atkScale=self.wave<=8 and (1+math.max(0,self.wave-1)*0.13) or ((1+7*0.13)*(1.08^(self.wave-8)))
    local e={x=x,y=y,r=data.r,kind=kind,sprite=data.sprite,hp=data.hp*scale*(elite and 1.85 or 1),
        atk=data.atk*atkScale,speed=data.speed,xp=data.xp*(elite and 3 or 1),
        elite=elite or false,dead=false,hit=0,burnTime=0,burnDamage=0,chillTime=0,attackCd=0.45,
        shootCd=0.9+(#self.enemies%4)*0.18,born=0.5,windup=0,bossCd=2.6,charge=0,chargeX=0,chargeY=0,chargeDistance=0,laneLocked=false,
        kickX=0,kickY=0,stagger=0,bossRecovery=0,bossEnraged=false,bossNovaCd=3.8,
        bounty=false,escapeTime=0}
    e.maxHp=e.hp
    if elite and kind~="boss" and (self.wave or 0)>=4 then
        local affixIndex=((self.wave or 4)+#self.enemies)%3+1
        local affix=({"swift","molten","warded"})[affixIndex]
        e.affix=affix
        if affix=="swift" then
            e.affixName="疾掠"
            e.speed=math.floor(e.speed*1.22)
        elseif affix=="molten" then
            e.affixName="熔火"
        else
            e.affixName="铁壁"
            e.shield=math.ceil(e.maxHp*0.22)
            e.maxShield=e.shield
        end
    end
    if kind=="hunter" then e.bossCd=0.45 end
    if kind=="boss" then e.bossProfile=Survival.Arenas[self.arena].boss end
    self.enemies[#self.enemies+1]=e
    return e
end

function Dungeon:FreeSpot()
    for _=1,100 do
        local x,y=math.random(90,870),math.random(148,528)
        if not self:HitsWall(x,y,30) and distance({x=x,y=y},self.player)>215 then return x,y end
    end
    return 480,160
end



function Dungeon:Float(x,y,text,color)
    self.floats[#self.floats+1]={x=x,y=y,text=tostring(text),color=color or {237,215,171},life=0.85}
end

function Dungeon:Effect(x,y,r,kind)
    self.effects[#self.effects+1]={x=x,y=y,r=r,kind=kind,life=0.32,maxLife=0.32,angle=self.player.aim}
end

function Dungeon:AddGold(amount)
    self.gold=self.gold+amount
    self.earnedGold=self.earnedGold+amount
end

function Dungeon:TrimDrops()
    -- Only routine materials may be credited remotely. Special treasure and
    -- healing stay on the field, including when they are the oldest drops.
    while #self.drops>100 do
        local ordinary=0
        for i,item in ipairs(self.drops) do
            if item.kind=="material" and not item.treasure then ordinary=i break end
        end
        if ordinary==0 then break end -- preserve protected drops over a hard cap
        Survival.Pickup(self,table.remove(self.drops,ordinary),true)
    end
end

function Dungeon:Kill(e)
    if e.dead then return end
    e.dead=true self.kills=self.kills+1 self.waveKills=self.waveKills+1
    Feel.Death(self,e)
    Director.Kill(self,e)
    WeaponEvolutions.OnKill(self,e)
    Soul.OnKill(self,e)
    if e.affix=="molten" and self.state=="playing" then
        self.hazards[#self.hazards+1]={x=e.x,y=e.y,r=40,time=0.95,damage=e.atk*1.1}
    end
    local value=e.bounty and 10 or e.kind=="boss" and 35 or e.elite and 12 or 1
    self.drops[#self.drops+1]={x=e.x,y=e.y,kind="material",value=value,xp=e.xp,collected=false,treasure=e.bounty}
    if e.elite and e.kind~="boss" then
        self.drops[#self.drops+1]={x=clamp(e.x+12,68,892),y=clamp(e.y,118,508),kind="heal",value=0,xp=0,collected=false}
    elseif math.random()<0.045 then
        self.drops[#self.drops+1]={x=e.x+10,y=e.y,kind="heal",value=0,xp=0,collected=false}
    end
    self:TrimDrops()
    self:Effect(e.x,e.y,e.r+8,"death")
    if e.kind=="boss" then self.bossKilled=true end
    if self.player.explode>0 then
        self:Effect(e.x,e.y,65,"fire")
        for _,other in ipairs(self.enemies) do
            if not other.dead and distance(e,other)<=65+other.r
                and self:WallFraction(e.x,e.y,other.x,other.y,2)>=1 then
                self:DamageEnemy(other,18*self.player.explode,false)
            end
        end
    end
    if e.challengeGuard then Trials.SettleChallenge(self) end
end

function Dungeon:DamageEnemy(e,raw,applyEffects,source)
    if not Feel.Ready(e) then return end
    local crit=applyEffects and math.random()<self.player.crit
    local mult=Soul.DamageMultiplier(self,e)
    local damage=math.max(1,math.floor(raw*mult*(crit and 1.7 or 1)))
    if (e.shield or 0)>0 then
        if damage<e.shield then
            e.shield=e.shield-damage
            damage=0
        else
            local rem=damage-e.shield
            e.shield=0
            damage=rem
            e.stagger=math.max(e.stagger or 0,0.28)
            self:Float(e.x,e.y-e.r-22,"破盾！",{132,226,255})
            self:Effect(e.x,e.y,36,"ricochet")
        end
    end
    e.hp=e.hp-damage
    e.hit=0.13
    Feel.Hit(self,e,crit,source)
    local vulnerableHit=e.kind=="boss" and (e.bossRecovery or 0)>0
    self:Float(e.x,e.y-e.r-10,(crit and "!" or vulnerableHit and "★" or "")..math.max(1,damage),
        crit and {255,213,95} or vulnerableHit and {146,242,208} or {230,220,200})
    if applyEffects then
        local p=self.player
        local leech=p.leech+Soul.ExtraLeech(self)
        if leech>0 and damage>0 then
            p.hp=math.min(p.maxHp,p.hp+math.min(damage,math.max(0,e.hp+damage))*leech)
        end
        local burn=p.burn+Soul.ExtraBurn(self)+math.floor(self:WeaponCount(3)/2)*4
        if burn>0 then e.burnTime=3 e.burnDamage=burn end
        if not e.dead and e.hp>0 then
            Soul.OnHit(self,e,crit)
            Soul.AfterDamage(self,e)
        end
    end
    if e.kind=="boss" and not e.dead and not e.bossEnraged and e.hp>0 and e.hp<=e.maxHp*0.55 then
        e.bossEnraged=true
        e.bossNovaCd=1.5
        self:Effect(e.x,e.y,148,"burst")
        self:Banner("首领狂暴 · 二阶段暗影星环，拾取补给反击！")
        if self.sfx and #self.sfx<24 then self.sfx[#self.sfx+1]={kind="boss_warn",x=e.x,haptic="medium"} end
        self.drops[#self.drops+1]={x=clamp(e.x-32,70,890),y=clamp(e.y+18,120,505),kind="heal",value=0,xp=0,collected=false}
        self.drops[#self.drops+1]={x=clamp(e.x+32,70,890),y=clamp(e.y+18,120,505),kind="material",value=12,xp=24,collected=false,treasure=false}
        self:TrimDrops()
    end
    if e.hp<=0 and not e.dead then self:Kill(e) end
end

function Dungeon:Hurt(damage,source)
    local p=self.player
    if self.state~="playing" then return end
    -- A real attack must intersect the roll. Walking through ordinary damage
    -- immunity or rolling through empty space never earns a counterattack.
    if p.dashTime>0 or p.dashingThisFrame then
        if not p.dashRewarded and self.counterRecovery<=0 and damage>0 then
            p.dashRewarded=true
            self.counterTime=SeasonPass.ActiveKey(self)=="swift_counter" and 2.8 or 2
            self.counterRecovery=3 self.counterFlash=0.35
            self.perfectDodges=self.perfectDodges+1
            p.squash=0.24
            Feel.AddTrauma(self,0.55)
            self:Float(p.x,p.y-52,"完美闪避 · 反击！",{121,245,206})
            self:Effect(p.x,p.y,58,"counter")
            if self.sfx and #self.sfx<24 then self.sfx[#self.sfx+1]={kind="counter",x=p.x,haptic="light"} end
        end
        return
    end
    if p.invuln>0 then return end
    local amount=math.max(1,math.floor(damage-p.def))
    p.hp=math.max(0,p.hp-amount)
    self.damageTaken=(self.damageTaken or 0)+amount
    p.invuln=0.55 p.hit=0.24 p.squash=0.22
    Feel.AddTrauma(self,0.42)
    self:Float(p.x,p.y-40,"-"..amount,{244,105,91})
    if self.sfx and #self.sfx<24 then self.sfx[#self.sfx+1]={kind="hurt",x=p.x,haptic="heavy"} end
    if p.hp<=0 then
        local fatal=DEFEAT_FEEDBACK[source] and source or "unknown"
        if self.wave>=4 and RewardAds.CanOfferRevive(self) then
            self.pendingDefeatSource=fatal
            self.reviveCountdown=8.0
            self.state="revive"
            return
        end
        self.defeatSource=fatal
        self:Finish(false)
    end
end

function Dungeon:DeclineRevive()
    if self.state~="revive" or RewardAds.Locked(self) then return false end
    self.defeatSource=self.pendingDefeatSource or "unknown"
    self.pendingDefeatSource=false
    self.reviveCountdown=0
    self:Finish(false)
    return true
end

function Dungeon:ApplyRevive()
    if self.state~="revive" or self.settled then return false end
    local p=self.player
    p.hp=math.max(1,math.ceil(p.maxHp*0.6))
    p.invuln=2.0
    p.hit=0
    self.pendingDefeatSource=false
    self.reviveCountdown=0
    self.state="playing"
    for _,e in ipairs(self.enemies) do
        if not e.dead and e.born>=0.5 then
            local dx,dy=e.x-p.x,e.y-p.y
            local d=math.sqrt(dx*dx+dy*dy)
            if d<180 then
                local nx,ny=d>0.001 and dx/d or 1, d>0.001 and dy/d or 0
                e.kickX=(e.kickX or 0)+nx*420
                e.kickY=(e.kickY or 0)+ny*420
                e.stagger=math.max(e.stagger or 0,0.5)
            end
        end
    end
    for i=#self.shots,1,-1 do
        local s=self.shots[i]
        if s.enemy and (s.x-p.x)^2+(s.y-p.y)^2<=180^2 then table.remove(self.shots,i) end
    end
    for i=#self.hazards,1,-1 do
        local h=self.hazards[i]
        if (h.x-p.x)^2+(h.y-p.y)^2<=180^2 then table.remove(self.hazards,i) end
    end
    self:Effect(p.x,p.y,180,"burst")
    self:Banner("复活成功 · 恢复 60% 生命")
    return true
end

function Dungeon:DefeatFeedback()
    if self.state~="dead" then return nil end
    if self.defeatSource=="abandon" then return "主动结束本局",nil end
    local feedback=DEFEAT_FEEDBACK[self.defeatSource] or DEFEAT_FEEDBACK.unknown
    local tip=feedback[2]
    if self.defeatSource=="boss_charge" and self.arena==2 then
        tip="横向离开红线，冲锋停下后抓住反击窗口。"
    end
    return "最后一击 · "..feedback[1],tip
end

function Dungeon:Finish(cleared)
    if self.settled then return end
    if cleared then self.defeatSource=false
    elseif self.player.hp>0 then self.defeatSource="abandon" end
    self.settled=true
    self.waveActive=false
    RewardAds.EndRun(self)
    self.state=cleared and "win" or "dead"
    Trials.ResolveRisk(self)
    if self.endlessMode then
        local extraKills=math.max(0,self.kills-(self.settledKillsAt8 or 0))
        self.save.kills=self.save.kills+extraKills
        self.save.journal.bestEndlessWave=math.max(self.save.journal.bestEndlessWave or 0,self.wave)
        CloudSync.SubmitEndlessWave(self.save.journal.bestEndlessWave)
    else
        self.save.runs=self.save.runs+1
        self.save.clears=self.save.clears+(cleared and 1 or 0)
        self.save.kills=self.save.kills+self.kills
        self.save.gold=self.save.gold+self.gold
        self.save.bestFloor=math.max(self.save.bestFloor,math.min(5,self.floor))
        self.newBestWave=math.min(8,self.wave)>self.save.bestWave
        self.save.bestWave=math.min(8,math.max(self.save.bestWave,self.wave))
        self:RecordJournal("finish")
        DailyTrial.Settle(self)
        Achievements.EvaluateFinish(self,cleared)
    end
    SeasonPass.Settle(self,cleared)
    self.saveDirty=true
    if self.sfx and #self.sfx<24 then
        self.sfx[#self.sfx+1]={kind=cleared and "win" or "lose",x=self.player.x,haptic=cleared and "medium" or "heavy"}
    end
    local core=self.recipeUnlocks[1]
    local coreId=core and (core.kind.."_"..tostring(core.route or "base")) or "none"
    local dedupeKey=self.endlessMode and "run_end_endless" or "run_end"
    Analytics.Track(self,"run_end",{result=cleared and "win" or (self.endlessMode and "endless_end" or "dead"),wave=self.wave,
        defeat_src=tostring(self.defeatSource or ""),core_id=coreId,sec=math.floor(self.runTime)},dedupeKey)
end



---@param range number
---@param claimed? table
---@return {x: number, y: number}|false
function Dungeon:Nearest(range,claimed)
    ---@type {x: number, y: number}|false
    local target=false
    local best=range
    for _,e in ipairs(self.enemies) do
        local d=distance(self.player,e)-e.r
        if Feel.Ready(e) and (not claimed or not claimed[e]) and d<=best
            and self:WallFraction(self.player.x,self.player.y,e.x,e.y,2)>=1 then
            target=e best=d
        end
    end
    return target
end

-- Fraction of the swept segment before the first blocked sample (step <= 4px).
function Dungeon:WallFraction(x1,y1,x2,y2,r)
    local steps=math.max(1,math.ceil(math.sqrt((x2-x1)^2+(y2-y1)^2)/4))
    for i=1,steps do
        local t=i/steps
        if self:HitsWall(x1+(x2-x1)*t,y1+(y2-y1)*t,r) then return (i-1)/steps end
    end
    return 1
end

local function segmentHit(x1,y1,x2,y2,e,r)
    local dx,dy=x2-x1,y2-y1
    local a=dx*dx+dy*dy
    local ox,oy=x1-e.x,y1-e.y
    local c=ox*ox+oy*oy-(e.r+r)^2
    if c<=0 then return 0 end
    if a<0.0001 then return false end
    local b=2*(ox*dx+oy*dy)
    local disc=b*b-4*a*c
    if disc<0 then return false end
    local t=(-b-math.sqrt(disc))/(2*a)
    return t>=0 and t<=1 and t or false
end

function Dungeon:ShootRaw(kind,angle,damage,pierce)
    local p=self.player
    local sniper=kind=="arrow" and self.weaponEvolutions[2] and self.bowRecipeRoute=="sniper"
    local speed=(kind=="arrow" and 690 or kind=="fireball" and 370 or 530)*(sniper and 1.25 or 1)
    self.shots[#self.shots+1]={x=p.x,y=p.y,originX=p.x,originY=p.y,vx=math.cos(angle)*speed,vy=math.sin(angle)*speed,
        kind=kind,originKind=kind=="arrow" and 2 or kind=="fireball" and 3 or 1,bounces=0,sniper=sniper,sniperHits=0,
        damage=damage,r=kind=="fireball" and 9 or 4,life=1.3,hits={},remaining=kind=="arrow" and (pierce or 2) or kind=="blade" and 6 or 1,enemy=false}
end

function Dungeon:Shoot(kind,angle,damage,pierce)
    self:ShootRaw(kind,angle,damage,pierce)
    Soul.OnShoot(self,kind,angle,damage,pierce)
end

function Dungeon:Attack(angle,slot)
    local p=self.player
    local w=slot or self.loadout[1]
    if not w then return end
    local stats=self:WeaponStats(w)
    if self.counterTime>0 then
        local mult=1.8+(p.counterBonus or 0)
        stats.damage=stats.damage*mult
        self.counterTime=0
        self:Effect(p.x,p.y,72,"counter")
        self:Float(p.x,p.y-42,string.format("反击 ×%.1f",mult),{121,245,206})
    end
    p.aim=angle w.angle=angle
    if w.kind==1 then
        Feel.Sword(self,w,angle,stats)
    else self:Shoot(w.kind==2 and "arrow" or "fireball",angle,stats.damage,stats.pierce) end
    WeaponEvolutions.AfterAttack(self,w,stats)
    w.cd=stats.cooldown
    p.attackCd=stats.cooldown
end

function Dungeon:Cast(skill)
    if self.state~="playing" then return end
    local p=self.player
    if skill=="burst" then
        Director.Ignite(self)
    elseif skill=="potion" then
        if Trials.BlocksPotion(self) or p.potions<=0 or p.hp>=p.maxHp then return end
        p.potions=p.potions-1 p.hp=math.min(p.maxHp,p.hp+p.maxHp*0.45)
        self:Effect(p.x,p.y,50,"heal")
    elseif skill=="dash" and p.dashCd<=0 then
        local seasonMult=SeasonPass.ActiveKey(self)=="swift_counter" and 0.85 or 1
        Soul.OnDash(self,p.x,p.y)
        p.dashTime=0.17 p.dashCd=1.2*math.max(0.45,1-(p.dashHaste or 0))*seasonMult p.invuln=0.3
        p.dashRewarded=false p.squash=0.22
        if self.sfx and #self.sfx<24 then self.sfx[#self.sfx+1]={kind="dodge",x=p.x} end
    elseif skill=="whirl" and p.whirlCd<=0 then
        p.whirlCd=5 p.invuln=math.max(p.invuln,0.6) p.squash=0.20
        self:Effect(p.x,p.y,145,"whirl")
        for _,e in ipairs(self.enemies) do
            if not e.dead and distance(p,e)<145+e.r and self:WallFraction(p.x,p.y,e.x,e.y,2)>=1 then
                self:DamageEnemy(e,p.atk*2.4,true)
            end
        end
        for _,b in ipairs(self.barrels or {}) do
            if not b.exploded and distance(p,b)<145+b.r then
                self:DetonateBarrel(b)
            end
        end
    elseif skill=="blade" and p.bladeCd<=0 then
        p.bladeCd=6 self:Shoot("blade",p.aim,p.atk*2.2)
    end
end

function Dungeon:UpdateShots(dt)
    for i=#self.shots,1,-1 do
        local shot=self.shots[i]
        local x,y=shot.x,shot.y
        local nx,ny=x+shot.vx*dt,y+shot.vy*dt
        local wall=self:WallFraction(x,y,nx,ny,shot.r)
        local hits={}
        if shot.enemy then
            local t=segmentHit(x,y,nx,ny,self.player,shot.r)
            if t and t<=wall then self:Hurt(shot.damage,"mage_projectile") shot.life=0 end
        else
            for _,b in ipairs(self.barrels or {}) do
                if not b.exploded and shot.remaining>0 then
                    local bt=segmentHit(x,y,nx,ny,b,shot.r)
                    if bt and bt<=wall then
                        self:DetonateBarrel(b)
                        shot.remaining=shot.kind=="fireball" and 0 or (shot.remaining-1)
                    end
                end
            end
            for _,e in ipairs(self.enemies) do
                if Feel.Ready(e) and not shot.hits[e] then
                    local t=segmentHit(x,y,nx,ny,e,shot.r)
                    if t and t<=wall then hits[#hits+1]={t=t,enemy=e} end
                end
            end
            table.sort(hits,function(a,b) return a.t<b.t end)
            for _,hit in ipairs(hits) do
                if shot.remaining<=0 then break end
                if not hit.enemy.dead then
                    shot.hits[hit.enemy]=true
                    local hitDamage=shot.damage
                    if shot.sniper then
                        local hitsSoFar=shot.sniperHits or 0
                        if hitsSoFar==0 then
                            local ox,oy=shot.originX or x,shot.originY or y
                            if (hit.enemy.x-ox)^2+(hit.enemy.y-oy)^2>=180^2 then
                                hitDamage=hitDamage*1.45
                                self.recipeStats.sniperHits=(self.recipeStats.sniperHits or 0)+1
                            end
                        else
                            hitDamage=hitDamage*(0.8^hitsSoFar)
                        end
                        shot.sniperHits=hitsSoFar+1
                    end
                    self:DamageEnemy(hit.enemy,hitDamage,true,{x=x,y=y,knockback=shot.kind=="fireball" and 46 or 24})
                    shot.remaining=shot.remaining-1
                    if shot.kind=="fireball" then
                        local bx,by=x+(nx-x)*hit.t,y+(ny-y)*hit.t
                        self:Effect(bx,by,72,"fire")
                        WeaponEvolutions.OnFireballImpact(self,bx,by,hitDamage)
                        for _,e in ipairs(self.enemies) do
                            if e~=hit.enemy and not e.dead and distance({x=bx,y=by},e)<72+e.r and self:WallFraction(bx,by,e.x,e.y,2)>=1 then
                                self:DamageEnemy(e,hitDamage*0.65,true)
                            end
                        end
                    end
                    if shot.kind=="arrow" then
                        local bx,by=x+(nx-x)*hit.t,y+(ny-y)*hit.t
                        if WeaponEvolutions.Bounce(self,shot,hit.enemy,bx,by) then
                            -- A ricochet starts at the exact contact point. The
                            -- old segment's remaining hits and wall no longer
                            -- describe its direction; sweep the new ray next frame.
                            nx,ny=shot.x,shot.y wall=1
                            break
                        end
                    end
                end
            end
        end
        shot.x=nx shot.y=ny shot.life=shot.life-dt
        if wall<1 or shot.life<=0 or shot.remaining<=0 then table.remove(self.shots,i) end
    end
end

function Dungeon:UpdateEnemy(e,dt)
    if e.dead then return end
    -- Keep the lock for the entire update, including the frame that a charge
    -- ends, so the later crowd separation cannot move its final contact point.
    e.laneLocked=chargeLocked(e)
    e.hit=math.max(0,e.hit-dt) e.born=e.born+dt
    if e.burnTime>0 then
        local active=math.min(dt,e.burnTime)
        e.hp=e.hp-e.burnDamage*active
        -- A kill on the last valid burning frame still carries the flame.
        if e.hp<=0 then self:Kill(e) return end
        e.burnTime=math.max(0,e.burnTime-dt)
    end
    if e.born<0.5 then return end
    if e.laneLocked then e.kickX=0 e.kickY=0
    else
        self:Move(e,e.kickX*dt,e.kickY*dt)
        e.kickX=e.kickX*math.exp(-12*dt) e.kickY=e.kickY*math.exp(-12*dt)
    end
    e.stagger=math.max(0,e.stagger-dt)
    if e.stagger>0 and not (e.kind=="hunter" and (e.windup>0 or e.charge>0)) then return end
    local p=self.player
    local d=distance(e,p)
    local a=math.atan(p.y-e.y,p.x-e.x)
    if e.bounty then a=a+math.pi+math.sin(e.born*5)*0.3 end
    local speed=e.speed*((e.chillTime or 0)>0 and 0.60 or 1)
    if not e.bounty and e.kind=="bat" then
        -- A light weaving flanker; the silhouette and wingbeat identify it.
        a=a+math.sin(e.born*5.2)*0.42
    elseif e.kind=="skeleton" and d>90 then
        -- Short lead cuts across a circular escape without homing a dash.
        a=math.atan(p.y+p.vy*0.18-e.y,p.x+p.vx*0.18-e.x)
    end
    if e.kind=="hunter" then
        e.bossCd=e.bossCd-dt
        if e.windup>0 then
            e.windup=e.windup-dt
            if e.windup<=0 then e.charge=0.42 end
            return
        elseif e.charge>0 then
            local travelTime=math.min(dt,e.charge)
            local travel=math.min(560*travelTime,e.chargeDistance)
            e.x=e.x+e.chargeX*travel e.y=e.y+e.chargeY*travel
            e.chargeDistance=math.max(0,e.chargeDistance-travel)
            e.charge=math.max(0,e.charge-dt)
            if e.chargeDistance<=0.0001 then e.charge=0 end
            if distance(e,p)<e.r+p.r+4 then self:Hurt(e.atk,"hunter_charge") end
            return
        elseif e.bossCd<=0 and d<460 then
            local tx=clamp(p.x+p.vx*0.62,65,895)
            local ty=clamp(p.y+p.vy*0.62,113,511)
            local aim=math.atan(ty-e.y,tx-e.x)
            e.chargeX=math.cos(aim) e.chargeY=math.sin(aim)
            -- Use exactly the straight segment shown by the warning. Axis-wise
            -- actor sliding would bend the dash around a pillar after impact.
            local reach=560*0.42
            e.chargeDistance=reach*self:WallFraction(e.x,e.y,
                e.x+e.chargeX*reach,e.y+e.chargeY*reach,e.r)
            e.laneLocked=true e.kickX=0 e.kickY=0
            e.windup=0.65 e.bossCd=3.6
            return
        end
    end
    if e.kind=="boss" then
        e.bossCd=e.bossCd-dt
        if e.bossRecovery>0 then
            -- Hold the warned endpoint through the complete recovery frame.
            -- Attacks and burning still hurt; this phase never deals contact damage.
            e.bossRecovery=math.max(0,e.bossRecovery-dt)
            return
        elseif e.windup>0 then
            e.windup=e.windup-dt
            if e.windup<=0 then e.charge=0.55 end
            return
        elseif e.charge>0 then
            local travel=math.min(420*math.min(dt,e.charge),e.chargeDistance)
            e.x=e.x+e.chargeX*travel e.y=e.y+e.chargeY*travel
            e.chargeDistance=math.max(0,e.chargeDistance-travel)
            e.charge=math.max(0,e.charge-dt)
            if e.chargeDistance<=0.0001 then e.charge=0 end
            if distance(e,p)<e.r+p.r+7 then self:Hurt(e.atk*1.4,"boss_charge") end
            if e.charge<=0 and e.bossProfile then e.bossRecovery=e.bossProfile.recovery end
            return
        elseif e.bossCd<=0 then
            e.bossCd=e.hp<e.maxHp/2 and 2.3 or 3.5
            e.windup=0.85 e.chargeX=math.cos(a) e.chargeY=math.sin(a)
            if self.sfx and #self.sfx<24 then self.sfx[#self.sfx+1]={kind="boss_warn",x=e.x} end
            local reach=420*0.55
            e.chargeDistance=reach*self:WallFraction(e.x,e.y,
                e.x+e.chargeX*reach,e.y+e.chargeY*reach,e.r)
            e.laneLocked=true e.kickX=0 e.kickY=0
            return
        elseif e.bossEnraged then
            e.bossNovaCd=(e.bossNovaCd or 4.2)-dt
            if e.bossNovaCd<=0 then
                e.bossNovaCd=4.5
                local baseAim=a+0.2
                for ringIdx=0,7 do
                    local shotAim=baseAim+ringIdx*(math.pi/4)
                    self.shots[#self.shots+1]={x=e.x,y=e.y,vx=math.cos(shotAim)*175,vy=math.sin(shotAim)*175,r=6,
                        life=2.8,damage=math.max(6,math.floor(e.atk*0.85)),enemy=true,kind="hex",remaining=1,hits={}}
                end
                self:Effect(e.x,e.y,78,"cleave")
            end
        end
    end
    if e.kind=="mage" then
        e.shootCd=e.shootCd-dt
        if e.shootCd<=0 and self:WallFraction(e.x,e.y,p.x,p.y,3)>=1 then
            e.shootCd=1.7
            self.hazards[#self.hazards+1]={x=p.x,y=p.y,r=38,time=0.9,damage=e.atk*1.5}
            local fan=self.wave>=5 and 1 or 0
            for i=-fan,fan do
                local aim=a+i*0.24
                self.shots[#self.shots+1]={x=e.x,y=e.y,vx=math.cos(aim)*215,vy=math.sin(aim)*215,r=6,
                    life=3,damage=e.atk,enemy=true,kind="hex",remaining=1,hits={}}
            end
        end
        if d<165 then a=a+math.pi
        elseif d<285 then a=a+math.pi/2 speed=speed*0.6 end
    end
    if e.bounty or d>e.r+p.r+3 then
        for _,offset in ipairs({0,0.6,-0.6,1.2,-1.2,1.8,-1.8}) do
            local dx,dy=math.cos(a+offset),math.sin(a+offset)
            if not self:HitsWall(e.x+dx*22,e.y+dy*22,e.r) then self:Move(e,dx*speed*dt,dy*speed*dt) break end
        end
    else
        e.attackCd=e.attackCd-dt
        if e.attackCd<=0 then e.attackCd=0.8 self:Hurt(e.atk,e.kind.."_contact") end
    end
end

function Dungeon:Update(dt,mx,my)
    -- Consume all elapsed time in safe collision steps, including at 15/20 FPS.
    -- Stop immediately at a menu or terminal state; shopping never catches up.
    if dt<=0 then return end
    RewardAds.Update(self,dt)
    if self.state=="revive" then
        self.time=self.time+dt
        if not RewardAds.Locked(self) then
            self.reviveCountdown=math.max(0,(self.reviveCountdown or 0)-dt)
            if self.reviveCountdown<=0 then self:DeclineRevive() end
        end
        return
    end
    if self.state~="playing" then self.time=self.time+dt return end
    local steps=math.max(1,math.ceil(dt/0.034))
    local step=dt/steps
    for _=1,steps do
        self:Step(step,mx,my)
        if self.state~="playing" then break end
    end
end

function Dungeon:Step(dt,mx,my)
    self.time=self.time+dt
    if self.state~="playing" then return end
    self.runTime=self.runTime+dt
    self.counterTime=math.max(0,self.counterTime-dt)
    self.counterRecovery=math.max(0,self.counterRecovery-dt)
    self.counterFlash=math.max(0,self.counterFlash-dt)
    self.bannerTime=math.max(0,self.bannerTime-dt)
    local p=self.player
    local previousX,previousY=p.x,p.y
    for _,key in ipairs({"attackCd","invuln","dashCd","whirlCd","bladeCd","hit"}) do p[key]=math.max(0,p[key]-dt) end
    local length=math.sqrt(mx*mx+my*my)
    p.moving=length>0.1
    if p.moving then
        mx=mx/math.max(1,length) my=my/math.max(1,length)
        local moveLength=math.max(0.001,math.sqrt(mx*mx+my*my))
        p.dashX=mx/moveLength p.dashY=my/moveLength
        p.aim=math.atan(my,mx) p.walk=p.walk+dt*10
    end
    p.dashingThisFrame=p.dashTime>0
    if p.dashingThisFrame then
        p.dashTime=math.max(0,p.dashTime-dt)
        self:Move(p,p.dashX*720*dt,p.dashY*720*dt)
    else
        local spd=p.speed*Soul.MoveSpeedMult(self)*((self.springBuffTime or 0)>0 and 1.18 or 1)
        self:Move(p,mx*spd*dt,my*spd*dt)
    end
    p.vx=(p.x-previousX)/math.max(0.001,dt) p.vy=(p.y-previousY)/math.max(0.001,dt)
    local claimedTargets
    for _,w in ipairs(self.loadout) do
        w.cd=math.max(0,w.cd-dt)
        if w.cd<=0 then
            local claimed=claimedTargets and claimedTargets[w.kind]
            local range=self:WeaponStats(w).targetRange
            -- Spread simultaneous same-kind fire when another visible target
            -- is available; otherwise keep focusing the remaining enemy.
            local target=self:Nearest(range,claimed)
            if not target and claimed then target=self:Nearest(range) end
            if target then
                if #self.loadout>1 then
                    if not claimedTargets then claimedTargets={} end
                    if not claimed then claimed={} claimedTargets[w.kind]=claimed end
                    claimed[target]=true
                end
                self:Attack(math.atan(target.y-p.y,target.x-p.x),w)
            end
        end
    end
    Feel.UpdateSwords(self,dt)
    for _,e in ipairs(self.enemies) do self:UpdateEnemy(e,dt) if self.state~="playing" then return end end
    -- Resolve circle overlap after AI. A dense crowd keeps physical spacing,
    -- instead of collapsing into one point that a single slash deletes.
    for i=1,#self.enemies do
        local a=self.enemies[i]
        if not a.dead then
            for j=i+1,#self.enemies do
                local b=self.enemies[j]
                if not b.dead then
                    local dx,dy=b.x-a.x,b.y-a.y
                    local d=math.sqrt(dx*dx+dy*dy)
                    local gap=a.r+b.r+2
                    if d<gap then
                        local nx,ny=1,0
                        if d>0.001 then nx=dx/d ny=dy/d end
                        local push=math.min((gap-d)*0.5,110*dt)
                        if not a.laneLocked then self:Move(a,-nx*push,-ny*push) end
                        if not b.laneLocked then self:Move(b,nx*push,ny*push) end
                    end
                end
            end
        end
    end
    for i=#self.hazards,1,-1 do
        local hazard=self.hazards[i] hazard.time=hazard.time-dt
        if hazard.time<=0 then
            if (p.x-hazard.x)^2+(p.y-hazard.y)^2<(hazard.r+p.r)^2 then self:Hurt(hazard.damage,"mage_hazard") end
            self:Effect(hazard.x,hazard.y,hazard.r,"fire")
            table.remove(self.hazards,i)
        end
    end
    self:UpdateShots(dt)
    if self.state~="playing" then return end
    self:UpdateProps(dt)
    if self.state~="playing" then return end
    WeaponEvolutions.UpdateZones(self,dt)
    Soul.Frame(self,dt)
    if self.state~="playing" then return end
    -- Defer structural removal until all recursive damage callbacks finish.
    for i=#self.enemies,1,-1 do if self.enemies[i].dead then table.remove(self.enemies,i) end end
    for i=#self.effects,1,-1 do
        local e=self.effects[i] e.life=e.life-dt
        if e.life<=0 then table.remove(self.effects,i) end
    end
    for i=#self.floats,1,-1 do
        local f=self.floats[i] f.life=f.life-dt f.y=f.y-30*dt
        if f.life<=0 then table.remove(self.floats,i) end
    end
    Feel.Update(self,dt)
    Survival.Frame(self,dt)
end

function Dungeon:DetonateBarrel(b)
    if not b or b.exploded then return false end
    b.exploded=true
    b.respawn=14.0
    self.barrelsDetonated=(self.barrelsDetonated or 0)+1
    local radius=118
    local raw=(self.player and self.player.atk or 16)*3.0+(self.wave or 1)*8
    Feel.AddTrauma(self,0.68)
    Feel.Burst(self,b.x,b.y-8,22,{255,162,72},235)
    self:Effect(b.x,b.y,radius,"fire")
    self:Float(b.x,b.y-24,"火药桶引爆！",{255,196,92})
    if self.sfx and #self.sfx<24 then
        self.sfx[#self.sfx+1]={kind="barrel",x=b.x,haptic="medium"}
    end
    for _,e in ipairs(self.enemies) do
        if Feel.Ready(e) and distance(b,e)<=radius+e.r
            and self:WallFraction(b.x,b.y,e.x,e.y,2)>=1 then
            e.burnTime=math.max(e.burnTime or 0,3.0)
            e.burnDamage=math.max(e.burnDamage or 0,6)
            self:DamageEnemy(e,raw,false,{x=b.x,y=b.y,knockback=78})
        end
    end
    for _,other in ipairs(self.barrels or {}) do
        if other~=b and not other.exploded and distance(b,other)<=radius+other.r then
            self:DetonateBarrel(other)
        end
    end
    return true
end

function Dungeon:UpdateProps(dt)
    local p=self.player
    self.springBuffTime=math.max(0,(self.springBuffTime or 0)-dt)
    for _,b in ipairs(self.barrels or {}) do
        if b.exploded then
            b.respawn=math.max(0,(b.respawn or 0)-dt)
            if b.respawn<=0 and (p.x-b.x)^2+(p.y-b.y)^2>64^2 then
                b.exploded=false
                self:Effect(b.x,b.y,28,"evolve")
            end
        elseif p.dashingThisFrame and distance(p,b)<=p.r+b.r+4 then
            self:DetonateBarrel(b)
        end
    end
    for _,sp in ipairs(self.springs or {}) do
        if (sp.cooldown or 0)>0 then
            sp.cooldown=math.max(0,sp.cooldown-dt)
        elseif distance(sp,p)<=sp.r+p.r*0.6 then
            sp.cooldown=18.0
            self.springsUsed=(self.springsUsed or 0)+1
            local healAmount=math.max(10,math.ceil(p.maxHp*0.20))
            p.hp=math.min(p.maxHp,p.hp+healAmount)
            p.squash=0.18
            self.springBuffTime=4.0
            Soul.GainXp(self,16)
            Feel.Burst(self,sp.x,sp.y-6,16,{96,242,214},175)
            self:Effect(sp.x,sp.y,56,"heal")
            self:Float(p.x,p.y-34,"治愈涌泉 +"..healAmount.." · 疾影4s",{118,248,216})
            if self.sfx and #self.sfx<24 then
                self.sfx[#self.sfx+1]={kind="spring",x=sp.x,haptic="light"}
            end
        end
    end
    for _,s in ipairs(self.spikes or {}) do
        s.timer=((s.timer or 0)+dt)%4.7
        local prevState=s.state
        if s.timer<3.0 then
            s.state="down"
        elseif s.timer<3.85 then
            s.state="warn"
        else
            s.state="up"
        end
        if prevState~="up" and s.state=="up" then
            s.enemyHitCd={}
        end
        if s.state=="up" then
            local cds=s.enemyHitCd or {}
            s.enemyHitCd=cds
            for enemy,cd in pairs(cds) do
                if cd<=dt or enemy.dead then cds[enemy]=nil else cds[enemy]=cd-dt end
            end
            local trapDmg=20+(self.wave or 1)*6
            for _,e in ipairs(self.enemies) do
                if Feel.Ready(e) and not cds[e] and distance(s,e)<=s.r+e.r*0.45 then
                    cds[e]=0.55
                    if e.kind~="boss" then e.stagger=math.max(e.stagger or 0,0.16) end
                    self:DamageEnemy(e,trapDmg,false,{x=s.x,y=s.y,knockback=28})
                end
            end
            if distance(s,p)<=s.r then
                self:Hurt(8+(self.wave or 1),"spike_trap")
                if self.state~="playing" then return end
            end
        end
    end
end

return Dungeon

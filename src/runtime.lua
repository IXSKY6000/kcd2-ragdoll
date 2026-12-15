-- Single timer, per-session state. Keep no entity references across loads.
local mod = {}
FedhoriaKCD = mod
local enabled, scale = true, 1
local live, active, stats
local generation, nextScan, lastTime = 0,0,nil
local warned = {}
local function log(message)
    System.LogAlways("[FedhoriaKCD] "..message)
end
local function warn(context,message)
    if warned[context] then return end
    warned[context]=true
    log(context.." : "..tostring(message))
end
local function reset()
    live,active={},{}
    stats={scans=0,nearby=0,started=0,impulses=0,air=0,joints=0}
    nextScan,lastTime=0,nil
    warned={}
end
reset()

function mod.status()
    log(string.format("actif=%s force=%.2f scans=%d proches=%d chutes=%d os=%d impulsions=%d libres=%d",
        tostring(enabled),scale,stats.scans,stats.nearby,stats.started,
        stats.joints,stats.impulses,stats.air))
end
function mod.toggle()
    enabled=not enabled
    reset()
    mod.status()
end
function mod.power()
    if scale==1 then scale=1.25 elseif scale>1 then scale=0.65 else scale=1 end
    mod.status()
end

local function nowSeconds()
    return System.GetCurrTime()
end

-- Preserve the game's OnHit and any earlier wrapper. Only keep a short-lived
-- point for an NPC already observed alive. The event is optional in retail.
local wrappedClient
local function listenHits()
    local client = SinglePlayer and SinglePlayer.Client
    if not client or type(client.OnHit)~="function" or client==wrappedClient then return end
    local previous=client.OnHit
    wrappedClient=client
    client.OnHit=function(self,hit,...)
        local entry=hit and live[hit.target]
        if entry then
            entry.hit,entry.hitTime=vector(hit.pos),nowSeconds()
        end
        return previous(self,hit,...)
    end
end

local function excluded(e)
    if e==player or e==g_localActor or not e.actor or not e.id then return true end
    if e.class~="NPC" and e.class~="NPC_Female" then return true end
    if e.Properties and (e.Properties.bIsDummy==true or e.Properties.ControlProfile==1) then return true end
    return (e.IsHidden and e:IsHidden()) or (e.human and e.human.IsMounted and e.human:IsMounted())
        or (e.actor.IsUnconscious and e.actor:IsUnconscious())
end

local function observe(e,now,fresh)
    if excluded(e) then return end
    local dead=e.actor:IsDead()
    local old=live[e]
    if dead==false or dead==0 then
        local record=old or {}
        record.velocity=vector(optional(e,"GetVelocity")) or zero
        record.time=now
        fresh[e]=record
        stats.nearby=stats.nearby+1
        return
    end
    if dead~=true and dead~=1 then return end
    if not old or now-old.time>0.35 or active[e] then return end
    if type(e.AddImpulse)~="function" then warn("AddImpulse","indisponible") return end
    local hit=old.hitTime and now-old.hitTime<0.35 and old.hit or nil
    local front=vector(optional(e,"GetDirectionVector")) or vec(0,1,0)
    local velocity=vector(optional(e,"GetVelocity")) or zero
    if length(flat(velocity))<0.01 then velocity=old.velocity end
    local s=Fedh.new(now,velocity,front,hit)
    s.id,s.time=e.id,now
    s.residual={}
    local profile=optional(e.actor,"GetPhysicalizationProfile")
    if profile=="alive" and e.actor.RagDollize then
        optional(e.actor,"RagDollize")
    end
    s.joints,stats.joints=rig(e)
    active[e]=s
    stats.started=stats.started+1
    log(string.format("Chute #%d, %d os reconnus, %s, profil=%s, impact=%s",
        stats.started,stats.joints,s.running and "course" or "ressorts",
        tostring(profile),tostring(hit~=nil)))
end

local function scan(hero,now)
    local fresh={}
    stats.nearby=0
    local function collect(list)
        for _,e in pairs(list or {}) do
            local ok,err=pcall(observe,e,now,fresh)
            if not ok then warn("observation",err) end
        end
    end
    local pos=hero:GetWorldPos()
    if System.GetEntitiesInSphereByClass then
        collect(System.GetEntitiesInSphereByClass(pos,30,"NPC"))
        collect(System.GetEntitiesInSphereByClass(pos,30,"NPC_Female"))
    else
        collect(System.GetEntitiesInSphere(pos,30))
    end
    live=fresh
    stats.scans=stats.scans+1
    if stats.scans==1 then log("Surveillance active (30 m)") end
end

local function advance(e,s,now)
    if System.GetEntity(s.id)~=e or excluded(e) then return false end
    local dead=e.actor:IsDead()
    if dead~=true and dead~=1 then return false end
    local dt=now-s.time
    if dt<=0 then return true end
    if dt>0.35 then return false end
    s.time=now
    -- Some articulated bodies discard impulses below 4% of their mass.
    -- Integrate the missing impulse per endpoint, never across a pause.
    local mass=optional(e,"GetMass")
    local minimum=type(mass)=="number" and clamp(mass,0,110)*0.041 or 0
    local residual={}
    local function apply(key,point,impulse,channel)
        local pending=s.residual[channel]
        if pending and dot(pending,impulse)>0 then impulse=add(impulse,pending) end
        local n=length(impulse)
        if n*scale<minimum then
            residual[channel]=impulse
        elseif n>0.015 and n<100 and vector(point) then
            local joint=s.joints[key]
            e:AddImpulse(joint and joint.id or -1,point,mul(impulse,1/n),math.min(n,14)*scale)
            stats.impulses=stats.impulses+1
        end
    end
    local wasAir=s.air
    local keep=simulate(e,s,now,math.min(dt,0.08),apply)
    s.residual=residual
    if s.air and not wasAir then stats.air=stats.air+1 end
    return keep
end

local function tick()
    local hero=player or g_localActor
    if not enabled or not hero then
        live,active={},{}
        return 400
    end
    local now=nowSeconds()
    if lastTime and (now<lastTime or now-lastTime>0.5) then reset() end
    lastTime=now
    if now+0.002>=nextScan then
        scan(hero,now)
        nextScan=now+0.1
    end
    for e,s in pairs(active) do
        local ok,keep=pcall(advance,e,s,now)
        if not ok then warn("simulation",keep) end
        if not ok or not keep then active[e]=nil end
    end
    if next(active) then return 33 end
    return 100
end

function mod.start()
    generation=generation+1
    local session=generation
    reset()
    listenHits()
    local function loop()
        if session~=generation or FedhoriaKCD~=mod then return end
        local ok,delay=pcall(tick)
        if not ok then
            warn("boucle",delay)
            live,active={},{}
            delay=1000
        end
        Script.SetTimer(delay,loop)
    end
    Script.SetTimer(50,loop)
end

log("Version 0.1.0 chargee")
if System.AddCCommand then
    for key,help in pairs({status="Etat du controleur",toggle="Activer ou suspendre",power="Changer la force"}) do
        pcall(System.AddCCommand,"fed_"..key,"FedhoriaKCD."..key.."()",help)
    end
end
if UIAction and UIAction.RegisterEventSystemListener then
    local ok,err=pcall(UIAction.RegisterEventSystemListener,mod,"System","OnGameplayStarted","start")
    if not ok then warn("OnGameplayStarted",err) end
end
-- Also cover hot loading or a missing UI event. A later start invalidates this timer.
mod.start()

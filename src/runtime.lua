-- One polling loop per session. Pending impact callbacks validate their live record.
local mod = {version=VERSION, word=CODENAME, diagnostic=DIAGNOSTIC}
FedhoriaKCD = mod
local live, active, stats
local generation, nextScan, lastTime = 0,0,nil
local warned = {}
local bannerAt, lastNotice
local label="Fedhoria "..CODENAME.." "..VERSION..(DIAGNOSTIC and " TEST" or " Standard")
local function notice(message)
    message=label.." | "..message
    if Game and Game.SendInfoText then
        local ok=pcall(Game.SendInfoText,message,false,nil,3)
        if ok then return end
    end
    if Game and Game.ShowNotification then pcall(Game.ShowNotification,message) end
end
local function log(message)
    System.LogAlways("[FedhoriaKCD] "..label.." | "..message)
end
local function warn(context,message)
    if warned[context] then return end
    warned[context]=true
    log(context.." : "..tostring(message))
end
local lastArms
function mod.os()
    log(lastArms or "Aucune chute observee")
end
local function describeArm(s,side)
    local p=s.previous or {}
    for _,key in ipairs({side.."hand",side.."elbow"}) do
        local j=s.joints[key]
        if p[key] and j then
            return j.name.." ("..(j.id or "position")..")"
        end
    end
    return "absent"
end
local function reset()
    live,active={},{}
    stats={scans=0,nearby=0,started=0,impulses=0,rolls=0,joints=0}
    nextScan,lastTime=0,nil
    lastNotice=nil
    warned={}
end
reset()

function mod.status()
    notice(string.format("PNJ %d | Chutes %d",stats.nearby,stats.started))
    log(string.format("actif=%s force=%.2f scans=%d proches=%d chutes=%d os=%d impulsions=%d roulis=%d",
        tostring(cfg.actif==1),cfg.force,stats.scans,stats.nearby,stats.started,
        stats.joints,stats.impulses,stats.rolls))
end
function mod.toggle()
    cfg.actif=1-cfg.actif
    reset()
    mod.status()
end
function mod.power()
    if cfg.force==1 then cfg.force=1.25 elseif cfg.force>1 then cfg.force=0.65 else cfg.force=1 end
    mod.status()
end

function mod.params()
    log("fed_set <nom> <valeur> | fed_export | fed_reset")
    for _,p in ipairs(parameters) do
        log(string.format("%s=%g [%g..%g] %s",p[1],cfg[p[1]],p[3],p[4],p[5]))
    end
end

function mod.export()
    local line={"FED_CONFIG"}
    for _,p in ipairs(parameters) do
        line[#line+1]=p[1].."="..tostring(cfg[p[1]])
    end
    log(table.concat(line," "))
end

function mod.set(name,value,extra)
    local n=tonumber((tostring(value):gsub(",",".")))
    for _,p in ipairs(parameters) do
        if p[1]==name then
            if extra or not n or n~=n or n<p[3] or n>p[4] or (p[6] and n~=math.floor(n)) then
                log(string.format("Valeur refusee | %s %g..%g%s",name,p[3],p[4],p[6] and " entier" or ""))
                return
            end
            if name=="actif" and cfg.actif~=n then reset() end
            cfg[name]=n
            log(name.."="..tostring(n))
            return
        end
    end
    log("Utilise fed_params puis fed_set sol 1.5")
end

function mod.reset()
    if cfg.actif==0 then reset() end
    defaults()
    mod.export()
end

local function nowSeconds()
    return System.GetCurrTime and System.GetCurrTime() or _time
end

-- Key records by entity ID. Some engine queries return different Lua tables
-- for the same NPC. Never arm on a corpse first seen after loading a save.
local function observe(e,now,fresh)
    if excluded(e) or active[e.id] then return end
    local id=e.id
    local state,hp,source=life(e)
    local old=live[id]
    if state=="live" or (state=="out" and hp and hp>0) then
        local record=old or {id=id}
        if fresh then
            fresh[id]=record
        end
        record.time,record.hp,record.source=now,hp,source
        return
    end
    if not old or now-old.time>0.35 then return end
    local crossed=hp and hp<=0 and old.hp and old.hp>0 and source==old.source
    if state~="dead" and not crossed then return end
    live[id]=nil
    local front=vector(optional(e,"GetDirectionVector")) or vec(0,1,0)
    local s=Fedh.new(now,front)
    s.id,s.time,s.crossed,s.source=id,now,crossed,source
    s.residual={}
    active[id]=s
    stats.started=stats.started+1
    s.number=stats.started
    s.joints,stats.joints,s.boneSample=rig(e)
    local before=profileOf(e.actor)
    local method=transition(e,s,1)
    s.nextStage=2
    local reason=crossed and "0 PV" or "IsDead"
    if not lastNotice or now-lastNotice>0.6 then
        s.showProfile=true
        notice(reason.." | "..method)
        lastNotice=now
    end
    log(string.format("Chute #%d, signal=%s, PV=%s -> %s (%s), profil=%s, transition=%s",
        stats.started,reason,tostring(old.hp),tostring(hp),tostring(source),
        tostring(before),method))
    log(string.format("Squelette %d os, pieds=%s, mains=%s",stats.joints,
        tostring(s.joints.Lankle~=nil and s.joints.Rankle~=nil),
        tostring(s.joints.Lhand~=nil and s.joints.Rhand~=nil)))
end

-- Check once on the next timer after OnHit, before the next 100 ms scan.
-- Retain neither the engine's hit object nor an entity across save loads.
local function scheduleImpact(hit)
    if not hit then return end
    local id=hit.target and hit.target.id or hit.targetId
    if not id then return end
    local entry=live[id]
    if not entry or entry.queued then return end
    local token=generation
    Script.SetTimer(1,function()
        entry.queued=nil
        if cfg.actif==0 or token~=generation then return end
        local targetNow=System.GetEntity(entry.id)
        if targetNow and live[entry.id]==entry and not active[entry.id] then
            local ok,err=pcall(observe,targetNow,nowSeconds(),nil)
            if not ok then warn("impact",err) end
        end
    end)
    entry.queued=true
end

-- Preserve the game's OnHit and any earlier wrapper even on a timer error.
local wrappedClient
local function listenHits()
    local client = SinglePlayer and SinglePlayer.Client
    if not client or type(client.OnHit)~="function" or client==wrappedClient then return end
    local previous=client.OnHit
    wrappedClient=client
    client.OnHit=function(self,hit,...)
        local ok,err=pcall(scheduleImpact,hit)
        if not ok then warn("OnHit",err) end
        return previous(self,hit,...)
    end
end

local function scan(hero,now)
    local fresh={}
    local function collect(list)
        for _,e in pairs(list or {}) do
            local ok,err=pcall(observe,e,now,fresh)
            if not ok then warn("observation",err) end
        end
    end
    local pos=hero:GetWorldPos()
    -- Human actors can be registered under a more specific class name.
    local ok,list=false,nil
    if System.GetEntitiesInSphere then
        ok,list=pcall(System.GetEntitiesInSphere,pos,30)
    end
    if ok and type(list)=="table" then collect(list) end
    if not next(fresh) and System.GetEntitiesInSphereByClass then
        collect(System.GetEntitiesInSphereByClass(pos,30,"NPC"))
        collect(System.GetEntitiesInSphereByClass(pos,30,"NPC_Female"))
    end
    live=fresh
    stats.nearby=0
    for _ in pairs(live) do stats.nearby=stats.nearby+1 end
    stats.scans=stats.scans+1
    if stats.scans==1 then log("Surveillance active (30 m)") end
end

-- Between spatial queries only revisit known living actors. A late IsDead
-- flag must neither delay the switch nor cancel an ongoing zero-HP fall.
local function poll(now)
    for id in pairs(live) do
        local e=System.GetEntity(id)
        if e and e.id==id then
            local ok,err=pcall(observe,e,now,nil)
            if not ok then warn("PV",err) end
        else
            live[id]=nil
        end
    end
end

local function advance(id,s,now)
    local dt=now-s.time
    if dt<0.030 then return true end
    if dt>0.35 then return false end
    local e=System.GetEntity(id)
    if excluded(e) or e.id~=id then return false end
    local state,hp,source=life(e)
    if state~="dead" and not (s.crossed and source==s.source and hp and hp<=0) then return false end
    s.time=now
    local age=now-s.start
    -- Give the actor transition a frame. If it is rejected or overwritten,
    -- try the alternative binding, then physicalize the character slot once.
    if s.nextStage and age>=(s.nextStage==2 and 0.045 or 0.115) then
        local profile=profileOf(e.actor)
        if profile~="ragdoll" and not s.slotUsed and (profile or (s.crossed and e.RagDollize)) then
            local method=transition(e,s,s.nextStage)
            log("Relais "..s.nextStage.." : "..method..", profil="..tostring(profileOf(e.actor)))
        end
        if s.nextStage==2 then s.nextStage=3 else s.nextStage=nil end
    end
    if not s.measured and age>=0.19 then
        s.measured=true
        local v=vector(optional(e,"GetVelocity"))
        local reading=v and string.format("%.1f m/s",v.z) or "inconnue"
        local profile=profileOf(e.actor) or "inconnu"
        log("profil="..profile..", vitesse verticale mesuree="..reading)
        if s.showProfile or not lastNotice or now-lastNotice>=0.15 then
            notice("profil "..profile.." | vz "..reading.." | "..(s.mode or "attente"))
            lastNotice=now
        end
    end
    if not s.joints then return age<0.3 end
    if not e.AddImpulse then warn("impulsions","AddImpulse indisponible") end
    -- Some articulated bodies discard impulses below 4% of their mass.
    -- Integrate the missing impulse per endpoint, never across a pause.
    local mass=optional(e,"GetMass")
    s.mass=type(mass)=="number" and mass>0 and clamp(mass,35,110) or 80
    local minimum=type(mass)=="number" and clamp(mass,0,110)*0.041 or 0
    local residual={}
    local function apply(key,point,impulse,channel)
        if not e.AddImpulse then return end
        local pending=s.residual[channel]
        if pending and dot(pending,impulse)>0 then
            -- Only carry the part still aligned with the current pull.
            local direction=unit(impulse)
            impulse=add(impulse,mul(direction,dot(pending,direction)))
        end
        local n=length(impulse)
        -- One-off arm taps cannot be accumulated on the next frame.
        if n*cfg.force<minimum and channel:sub(1,4)=="roll" then
            residual[channel]=impulse
        elseif n>0.015 and n<100 and vector(point) then
            local joint=s.joints[key]
            if request(e,"AddImpulse",joint and joint.id or -1,point,mul(impulse,1/n),math.min(n,14)*cfg.force) then
                stats.impulses=stats.impulses+1
            else
                warn("impulsions","AddImpulse refuse")
            end
        end
    end
    local function push(v,w)
        local binding="impulsions seules"
        if request(e,"SetVelocityEx",v,w) then binding="SetVelocityEx"
        elseif request(e,"SetVelocity",v) then binding="SetVelocity" end
        s.turns=s.turns+1
        log(string.format("Roulis #%d | poussee %d | %s | vz %.2f",s.number,s.turns,binding,v.z))
    end
    local previousMode=s.mode
    local ok,keep=pcall(simulate,e,s,now,math.min(dt,0.08),apply,push)
    if not ok then
        -- Missing pose/collision bindings must not cancel the slot fallback
        -- or the independent measurements.
        warn("controle des os",keep)
        s.joints=nil
        return age<0.3
    end
    local arms="G="..describeArm(s,"L").." D="..describeArm(s,"R")
    if s.reportedArms~=arms or (s.mode=="sol" and not s.groundNotice) then
        s.reportedArms=arms
        local count=0
        for _ in pairs(s.joints) do count=count+1 end
        stats.joints=count
        lastArms="Bras #"..s.number.." | "..arms.." | "..(s.boneSample or "")
        log(lastArms)
    end
    if not keep then
        local roll=s.rollMax and string.format("%.0f deg",(s.rollMax-s.rollMin)*180/math.pi) or "inconnue"
        log(string.format("Bilan #%d | poussees=%d | amplitude=%s | reveils=%d",
            s.number,s.turns,roll,s.wakes or 0))
        if s.showProfile and s.groundNotice then notice("Repos | amplitude "..roll) end
        if not s.landed and age>=12 then notice("Sol non detecte") end
    end
    if s.probeError then warn("sol",s.probeError) end
    if s.mode~=previousMode or not keep then
        local mode=keep and s.mode or "repos"
        log(string.format("Chute #%d | %s | %.2f s",s.number,mode,age))
        if mode=="sol" and not s.groundNotice then
            s.groundNotice=true
            stats.rolls=stats.rolls+1
            local action=cfg.roulis>0 and "roulis" or "bras"
            notice(string.format("Sol | %s %.1f s",action,s.duration))
            lastNotice=now
        end
    end
    s.residual=residual
    return keep
end

local function tick()
    local hero=player or g_localActor
    if cfg.actif==0 or not hero then
        live,active={},{}
        return 400
    end
    local now=nowSeconds()
    if lastTime and (now<lastTime or now-lastTime>0.5) then reset() end
    lastTime=now
    if not bannerAt then bannerAt=now+0.75 end
    if bannerAt and now>=bannerAt then
        bannerAt=math.huge
        notice("actif | PNJ "..stats.nearby)
        if System.GetCVar then
            for _,name in ipairs({"wh_HitReaction_Enabled","wh_cs_HitReactions","g_hitDeathReactions_enable","g_hitDeathReactions_disableRagdoll"}) do
                local ok,v=pcall(System.GetCVar,name)
                log(name.."="..(ok and tostring(v) or "inconnu"))
            end
        end
    end
    if now+0.002>=nextScan then
        scan(hero,now)
        nextScan=now+0.1
    else
        poll(now)
    end
    for id,s in pairs(active) do
        local ok,keep=pcall(advance,id,s,now)
        if not ok then warn("simulation",keep) end
        if not ok or not keep then active[id]=nil end
    end
    if next(live) then return 16 end
    if next(active) then return 33 end
    return 100
end

function mod.start()
    generation=generation+1
    local session=generation
    bannerAt=nil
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

log("Version chargee")
if System.AddCCommand then
    pcall(System.AddCCommand,"fed_set","FedhoriaKCD.set(%%)","fed_set sol 1.5")
    for key,help in pairs({os="Diagnostic des bras du dernier PNJ",params="Afficher tous les reglages",export="Exporter dans kcd.log",
        reset="Restaurer les reglages par defaut",status="Etat du controleur",toggle="Activer ou suspendre",power="Changer la force"}) do
        pcall(System.AddCCommand,"fed_"..key,"FedhoriaKCD."..key.."()",help)
    end
end
if UIAction and UIAction.RegisterEventSystemListener then
    local ok,err=pcall(UIAction.RegisterEventSystemListener,mod,"System","OnGameplayStarted","start")
    if not ok then warn("OnGameplayStarted",err) end
end
-- Also cover hot loading or a missing UI event. A later start invalidates this timer.
mod.start()
mod.loaded=true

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
local function clearGrips()
    for _,s in pairs(active or {}) do releaseGrips(s) end
end
local function reset()
    clearGrips()
    live,active={},{}
    stats={scans=0,nearby=0,started=0,impulses=0,air=0,joints=0}
    nextScan,lastTime=0,nil
    lastNotice=nil
    warned={}
end
reset()

function mod.status()
    notice(string.format("PNJ %d | Chutes %d",stats.nearby,stats.started))
    log(string.format("actif=%s force=%.2f scans=%d proches=%d chutes=%d os=%d impulsions=%d libres=%d",
        tostring(cfg.actif==1),cfg.force,stats.scans,stats.nearby,stats.started,
        stats.joints,stats.impulses,stats.air))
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
            if name=="mains" or name=="guide" then clearGrips() end
            cfg[name]=n
            log(name.."="..tostring(n))
            return
        end
    end
    log("Utilise fed_params puis fed_set prise 1.3")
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
            record.velocity=vector(optional(e,"GetVelocity")) or zero
            fresh[id]=record
        end
        record.time,record.hp,record.source=now,hp,source
        return
    end
    if not old or now-old.time>0.35 then return end
    local crossed=hp and hp<=0 and old.hp and old.hp>0 and source==old.source
    if state~="dead" and not crossed then return end
    live[id]=nil
    local recent=old.hitTime and now-old.hitTime<0.55
    local hit=recent and old.hit or nil
    local front=vector(optional(e,"GetDirectionVector")) or vec(0,1,0)
    local velocity=vector(optional(e,"GetVelocity")) or zero
    if length(flat(velocity))<0.01 then velocity=old.velocity or zero end
    local s=Fedh.new(now,velocity,front,hit)
    s.id,s.time,s.crossed,s.source=id,now,crossed,source
    s.residual={}
    active[id]=s
    stats.started=stats.started+1
    s.hitPart=recent and old.hitPart or nil
    s.number=stats.started
    s.joints,stats.joints,s.boneSample=rig(e)
    -- Store the hit in the still-animated pose before a profile switch can
    -- move the skeleton. Never let a failed optional sample block the switch.
    if hit or s.hitPart then
        local ok,p=pcall(readPose,e,s)
        if ok and p then pcall(locateHit,s,p) end
    end
    local before=profileOf(e.actor)
    local method=transition(e,s,1)
    s.nextStage=2
    local reason=crossed and "0 PV" or "IsDead"
    if not lastNotice or now-lastNotice>0.6 then
        s.showProfile=true
        notice(reason.." | "..method)
        lastNotice=now
    end
    log(string.format("Chute #%d, signal=%s, PV=%s -> %s (%s), profil=%s, transition=%s, impact=%s",
        stats.started,reason,tostring(old.hp),tostring(hp),tostring(source),
        tostring(before),method,tostring(hit~=nil)))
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
    local pos=vector(hit.pos) or vector(hit.hitPos)
    local part=hit.ipart or hit.partId
    if type(part)~="number" or part<0 then part=nil end
    local now=nowSeconds()
    local s=active[id]
    if s and now-s.start<=0.25 and (pos or part) and not (s.anchor and s.anchor.measured) then
        s.hit,s.hitPart,s.anchor,s.side=pos,part,nil,nil
        return
    end
    local entry=live[id]
    if not entry then return end
    entry.hit,entry.hitPart,entry.hitTime=pos,part,now
    if entry.queued then return end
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
    local age=now-s.originTime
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
        if pending and dot(pending,impulse)>0 then impulse=add(impulse,pending) end
        local n=length(impulse)
        if n*cfg.force<minimum then
            residual[channel]=impulse
        elseif n>0.015 and n<100 and vector(point) then
            local joint=s.joints[key]
            e:AddImpulse(joint and joint.id or -1,point,mul(impulse,1/n),math.min(n,14)*cfg.force)
            stats.impulses=stats.impulses+1
        end
    end
    s.gripTick={}
    local wasAir,previousMode=s.air,s.mode
    local function guide(side,wrist,aim,gain,elbowOnly)
        return guideArm(e,s,side,wrist,aim,gain,elbowOnly)
    end
    local ok,keep=pcall(simulate,e,s,now,math.min(dt,0.08),apply,guide)
    for _,side in ipairs(sides) do
        if not ok or not keep or not s.gripTick[side] then releaseGrip(s,side,e) end
    end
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
    if s.mode=="sol" and not s.gripReport and s.landed and now-s.landed>=0.25 then
        s.gripReport=true
        local n=(s.gripTick.L and 1 or 0)+(s.gripTick.R and 1 or 0)
        local result=n>0 and ("guidage demande "..n) or (s.guideRefused and "guidage refuse" or "sans guide")
        if cfg.mains>0 and s.reachSide and n==0 then result=result.." | impulsions" end
        log("Mains #"..s.number.." | "..result)
        notice("Mains | "..result)
    end
    if s.restartSpin then
        if request(e,"SetVelocityEx",s.motion,mul(s.restartSpin,cfg.force)) then
            log("Relance du roulis #"..s.number)
        end
        s.restartSpin=nil
    end
    if s.anchor and s.reportedAnchor~=s.anchor then
        s.reportedAnchor=s.anchor
        local target=s.anchor.approx and "os touche" or s.anchor.measured and "impact" or "ventre par defaut"
        log(string.format("Chute #%d | main=%s | %s | %s-%s",s.number,
            s.reachSide or "indisponible",target,s.anchor.a,s.anchor.b))
    end
    if s.step and s.reportedStep~=s.step then
        s.reportedStep=s.step
        log(string.format("Chute #%d | pas vise %d %s | %.2f s",s.number,s.steps,s.step.side,age))
    end
    if not keep then
        local roll=s.rollMax and string.format("%.0f deg",(s.rollMax-s.rollMin)*180/math.pi) or "inconnu"
        local hand=s.nearest and string.format("%.0f cm",s.nearest*100) or "inconnue"
        if s.handSamples then
            local pct=math.floor(100*(s.nearSamples or 0)/s.handSamples+0.5)
            local result=string.format("Main au sol | cible a 12 cm ou moins | %d%%",pct)
            log(result)
            if s.showProfile then notice(result) end
        end
        log(string.format("Bilan #%d | pas vises=%d | amplitude=%s | distance main min=%s",
            s.number,s.steps,roll,hand))
        log(string.format("Sol #%d | reveils demandes=%d | meilleure distance au sol=%s | profil=%s",
            s.number,s.wakes or 0,s.groundNearest and string.format("%.0f cm",s.groundNearest*100)
            or "inconnue",profileOf(e.actor) or "inconnu"))
    end
    if s.probeError then warn("sol",s.probeError) end
    if s.mode~=previousMode or not keep then
        local mode=keep and s.mode or "repos"
        log(string.format("Chute #%d | %s | %.2f s",s.number,mode,age))
        if mode=="sol" and not s.groundNotice then
            s.groundNotice=true
            local hand=cfg.mains==0 and "off" or s.reachSide and (cfg.ventre==1 and "ventre" or s.anchor.approx and "os" or s.anchor.measured and "impact" or "ventre") or "indisponible"
            local key=s.reachSide and s.reachSide.."hand"
            if cfg.mains>0 and key and not s.previous[key] then hand="relais avant-bras"
            elseif cfg.mains>0 and key and s.joints[key] and s.joints[key].proxy then hand="repere doigt" end
            notice("Sol | pas vises "..s.steps.." | main "..hand)
            lastNotice=now
        end
    end
    s.residual=residual
    if s.air and not wasAir then stats.air=stats.air+1 end
    return keep
end

local function tick()
    local hero=player or g_localActor
    if cfg.actif==0 or not hero then
        clearGrips()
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
        if not ok or not keep then releaseGrips(s) active[id]=nil end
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
            clearGrips()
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
    pcall(System.AddCCommand,"fed_set","FedhoriaKCD.set(%%)","fed_set prise 1.3")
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

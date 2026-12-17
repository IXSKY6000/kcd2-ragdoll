-- One polling loop per session. Pending impact callbacks validate their live record.
local mod = {version=VERSION, word=CODENAME, diagnostic=DIAGNOSTIC}
FedhoriaKCD = mod
local live, active, stats, pickup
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
local ctx
local updateKit=installKit(mod,log,notice)
local function reportMotion(message,show)
    log(message)
    if show then
        notice(message)
        ctx.lastMotion=message
    end
end
function mod.os()
    notice(ctx.detail)
    log(string.format("Objet | %s | formes=%d | tests=%d | contacts=%d | poussees=%d | %s",
        ctx.detail,ctx.ready,ctx.probes,ctx.count,ctx.pushes,ctx.lastPush or "aucune poussee"))
    if ctx.lastMotion then log(ctx.lastMotion) end
    if ctx.lastShot then log(ctx.lastShot) end
end

function mod.tir()
    local message=ctx.lastShot or "Aucun tir detecte"
    local hero=player or g_localActor
    local hand=hero and heldRanged(hero)
    log(string.format("Projectiles x%g | levee_projectile=%g | actif=%d contact=%d | en main=%s | %s",
        cfg.projectile,cfg.levee_projectile,cfg.actif,cfg.contact,hand or "inconnu",message))
    notice(message)
end

local function onContact(context,c,magnitude,parts,t,isPlayer)
    local who=isPlayer and "joueur" or "PNJ"
    local sensor=c.fist or string.format("boule %d/%d",c.index+1,parts)
    local info=string.format("Poussee %s | %s | x%g | demande %.2f Ns",who,sensor,meleeForce(c.fist),magnitude)
    if c.motion then info=info.." | "..c.motion end
    if c.grounded then info=info.." | au sol" elseif c.lift then info=info..liftLabel(c.lift,c.blend) end
    local v,pos=c.velocity,c.point
    context.lastPush=string.format("%s | %s | partie %d | point=(%.3f,%.3f,%.3f) | v=(%.2f,%.2f,%.2f)",
        info,c.source,c.part,pos.x,pos.y,pos.z,v.x,v.y,v.z)
    log(context.lastPush)
    if t>=context.nextNotice then
        notice(info)
        context.nextNotice=t+0.45
    end
end

local function reset()
    releaseAll(ctx)
    live,active={},{}
    stats={scans=0,nearby=0,started=0}
    ctx=newContacts(reportMotion)
    nextScan,lastTime=0,nil
    lastNotice=nil
    warned={}
end
reset()

function mod.status()
    notice(string.format("%s | arme x%g +%g | poing x%g +%g | tir x%g +%g | delai %d ms",
        cfg.tout==1 and "TOUT" or "CORPS",cfg.force,cfg.levee,cfg.force_poing,cfg.levee_poing,
        cfg.projectile,cfg.levee_projectile,cfg.delai))
    log(string.format("actif=%s force=%.2f scans=%d proches=%d chutes=%d contacts=%d tests=%d formes=%d poussees=%d tout=%d projectile=%g levee=%g force_poing=%g levee_poing=%g levee_projectile=%g delai=%d | %s",
        tostring(cfg.actif==1),cfg.force,stats.scans,stats.nearby,stats.started,
        ctx.count,ctx.probes,ctx.ready,ctx.pushes,cfg.tout,cfg.projectile,cfg.levee,
        cfg.force_poing,cfg.levee_poing,cfg.levee_projectile,cfg.delai,ctx.detail))
end
function mod.toggle()
    cfg.actif=1-cfg.actif
    reset()
    mod.status()
end
function mod.power()
    mod.set("force",cfg.force==1 and 1.25 or (cfg.force>1 and 0.65 or 1))
    mod.status()
end

function mod.params()
    log("fed_kit | fed_tir | fed_retire avant de recharger")
    log("fed_set <nom> <valeur> | fed_tout | fed_export | fed_reset")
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

-- Invalidate only the old gain's samples. Keep separate punches, shots
-- and weapon strikes in progress, and never re-arm a latched contact.
local function clearMelee(fists)
    local function matches(c)
        return c and not c.shot and (not not c.fist)==fists
    end
    for id,f in pairs(ctx.flights) do if matches(f) then ctx.flights[id]=nil end end
    for id,h in pairs(ctx.hits) do if matches(h.pass) then ctx.hits[id]=nil end end
    for _,s in pairs(active) do if matches(s.pass) then s.pass=nil end end
    for _,carrier in pairs(ctx.holders) do
        for _,state in ipairs(carrier) do
            local p=state.proxy
            if matches(p) then p.recent,p.trail=nil,nil end
        end
    end
end

local gains={force="Armes",force_poing="Poings",projectile="Projectiles"}
local lifts={levee="armes",levee_poing="poings",levee_projectile="projectiles"}

function mod.set(name,value,extra)
    local n=tonumber((tostring(value):gsub(",",".")))
    for _,p in ipairs(parameters) do
        if p[1]==name then
            if extra or not n or n~=n or n<p[3] or n>p[4] or (p[6] and n~=math.floor(n)) then
                log(string.format("Valeur refusee | %s %g..%g%s",name,p[3],p[4],p[6] and " entier" or ""))
                return
            end
            if name=="actif" and cfg.actif~=n then reset() end
            if (name=="force" or name=="force_poing") and cfg[name]~=n then
                clearMelee(name=="force_poing")
            elseif name=="projectile" and cfg.projectile~=n then
                ctx.shots,ctx.releases,ctx.ammo,ctx.lastRelease={},{},nil,nil
                for id,f in pairs(ctx.flights) do if f.shot then ctx.flights[id]=nil end end
            end
            if name~="visible" and not gains[name] and not lifts[name]
                and name~="tout" and name~="mort" and name~="delai" and cfg[name]~=n then releaseAll(ctx) end
            cfg[name]=n
            if gains[name] then notice(gains[name].." x"..n) end
            if lifts[name] then notice("Levee "..lifts[name].." "..n.." m/s") end
            if name=="delai" then notice("Delai "..n.." ms") end
            log(name.."="..tostring(n))
            return
        end
    end
    log("Utilise fed_params puis fed_set contact 1")
end

-- Both modes use passive sensors. Only the list of recipients changes.
function mod.tout()
    local enable=cfg.tout==0
    if enable then
        mod.set("actif",1)
        mod.set("contact",1)
    end
    mod.set("tout",enable and 1 or 0)
    local message=enable and "TOUT | corps et objets mobiles" or "CORPS | filtre retabli"
    log(message)
    notice(message)
end

function mod.reset()
    if cfg.actif==0 then reset() end
    releaseAll(ctx)
    defaults()
    mod.export()
end

local function nowSeconds()
    return System.GetCurrTime and System.GetCurrTime() or _time
end

local function beginPickup(body,user)
    local hero=player or g_localActor
    if FedhoriaKCD~=mod or cfg.actif==0 or not hero or not user or user.id~=hero.id
        or not body or not body.actor or not body.id or body.id==hero.id or carrying(hero) then return end
    if pickup then
        if pickup.id==body.id and not pickup.drop then return pickup end
        finishPickup(pickup,log)
    end
    pickup=pickupState(body,hero,nowSeconds())
    ctx.pickup=true
    active[body.id],live[body.id]=nil,nil
    releaseAll(ctx)
    log("Prise | contacts suspendus")
    preparePickup(pickup,body,hero,log)
    return pickup
end

local function cancelPickup(s)
    if s~=pickup then return end
    finishPickup(s,log)
    pickup=nil
    ctx.pickup=false
end

-- Key records by entity ID. Some engine queries return different Lua tables
-- for the same NPC. Never arm on a corpse first seen after loading a save.
local function observe(e,now,fresh,stage)
    if excluded(e) or active[e.id] or (pickup and pickup.id==e.id) then return end
    local id=e.id
    local state,hp,source=life(e)
    local old=live[id]
    if state=="live" or (state=="out" and hp and hp>0) then
        directFalls[id]=nil
        local record=old or {id=id}
        if fresh then
            fresh[id]=record
        end
        record.time,record.hp,record.source=now,hp,source
        return
    end
    if not old or now<old.time or now-old.time>0.35 then return end
    local crossed=hp and hp<=0 and old.hp and old.hp>0 and source==old.source
    if state~="dead" and not crossed then return end
    live[id]=nil
    local s={start=now,time=now,crossed=crossed,source=source,session=ctx.flights}
    active[id]=s
    ctx.falls[id],ctx.near[id]=now,true
    ctx.delays[id]=cfg.delai
    for _,fire in ipairs(ctx.releases) do
        if not fire.id then
            fire.heads=fire.heads or {}
            fire.heads[id]=nonzero(optional(e.actor,"GetHeadPos"))
        end
    end
    stats.started=stats.started+1
    local before=profileOf(e.actor)
    local method,forced
    method,s.verify,forced=transition(e,before)
    if forced then rememberFall(e) end
    if cfg.contact==1 and projectsMelee() and not ctx.cooldown[id] and bodyKind(e) then
        s.pass=deathPass(ctx,e,now)
    end
    local reason=crossed and "0 PV" or "IsDead"
    if not lastNotice or now-lastNotice>0.6 then
        s.showProfile=true
        notice(reason.." | "..method)
        lastNotice=now
    end
    log(string.format("Chute #%d, detection=%s, signal=%s, PV=%s -> %s (%s), profil=%s, transition=%s",
        stats.started,stage or "surveillance",reason,tostring(old.hp),tostring(hp),tostring(source),
        tostring(before),method))
end

-- The engine can publish HP before OnHit, in the original handler, or after
-- it returns. Keep only the live record across calls, never the hit or entity.
local function beforeHit(hit,deadId)
    local hero=player or g_localActor
    if not hit or not hero or cfg.actif==0 or FedhoriaKCD~=mod then return end
    local id=deadId or (type(hit.target)=="table" and hit.target.id) or hit.targetId
    if not id or (pickup and pickup.id==id) then return end
    if cfg.contact==1 and (projectsMelee() or cfg.projectile>0) then
        local shooter=validHandle(hit.shooterId) or (type(hit.shooter)=="table" and hit.shooter.id)
        local pos=nonzero(hit.pos) or nonzero(hit.position) or nonzero(hit.hitPos)
        local ok,shot=pcall(recordShot,ctx,hero,hit,shooter,id,pos,nowSeconds(),deadId and "OnDamage" or "OnHit")
        if not ok then warn("tir",shot) end
        if not shot and projectsMelee() and shooter and ctx.holders[shooter] and pos then
            local h={at=nowSeconds(),owner=shooter,point=pos,part=hit.ipart}
            ctx.hits[id]=h
            local body=System.GetEntity(id)
            if body and body.id==id then h.pass=deathPass(ctx,body,h.at) end
        end
    end
    if deadId or active[id] then return end
    if cfg.mort==2 then
        local e=System.GetEntity(id)
        if not e or e.id~=id or excluded(e) then return end
        if not live[id] and not ctx.shots[id] then
            -- Confirmed player projectiles may identify a distant NPC
            -- outside the normal polling sphere.
            local a,b=vector(optional(hero,"GetWorldPos")),vector(optional(e,"GetWorldPos"))
            if not a or not b or length(sub(a,b))>30 then return end
        end
        observe(e,nowSeconds(),live,"OnHit entree")
    end
    return live[id]
end

local function checkImpact(entry,stage)
    if FedhoriaKCD~=mod or cfg.actif==0 or live[entry.id]~=entry then return end
    local e=System.GetEntity(entry.id)
    if e and e.id==entry.id then observe(e,nowSeconds(),nil,stage) end
end

local function finishImpact(entry)
    if cfg.mort==2 then checkImpact(entry,"OnHit sortie") end
    if live[entry.id]~=entry or entry.queued then return end
    Script.SetTimer(1,function()
        entry.queued=nil
        local ok,err=pcall(checkImpact,entry,"apres OnHit")
        if not ok then warn("impact",err) end
    end)
    entry.queued=true
end

-- Pass through every return value from earlier wrappers, including nils.
local function afterHit(entry,...)
    local ok,err=pcall(finishImpact,entry)
    if not ok then warn("OnHit sortie",err) end
    return ...
end

-- Some builds dispatch through a live instance distinct from SinglePlayer.
-- Handle inherited callbacks once and preserve all results from the game.
local wrappedRules=setmetatable({},{__mode="k"})
local function listenRules(rules)
    if not rules then return end
    local client=rules.Client
    if client and type(client.OnHit)=="function" and not wrappedRules[client.OnHit] then
        local previous=client.OnHit
        client.OnHit=function(self,hit,...)
            local ok,entry=pcall(beforeHit,hit)
            if not ok then warn("OnHit entree",entry)
            elseif entry then return afterHit(entry,previous(self,hit,...)) end
            return previous(self,hit,...)
        end
        wrappedRules[client.OnHit]=true
    end
    if type(rules.OnShoot)=="function" and not wrappedRules[rules.OnShoot] then
        local previous=rules.OnShoot
        local function release(shooter)
            local hero=player or g_localActor
            local id=type(shooter)=="table" and shooter.id or shooter
            if hero and id==hero.id and FedhoriaKCD==mod then
                fired(ctx,hero,heldRanged(hero),nowSeconds(),true)
            end
        end
        local function afterShoot(shooter,...)
            if select(1,...)~=false then
                local ok,err=pcall(release,shooter)
                if not ok then warn("OnShoot",err) end
            end
            return ...
        end
        rules.OnShoot=function(self,shooter,...)
            return afterShoot(shooter,previous(self,shooter,...))
        end
        wrappedRules[rules.OnShoot]=true
    end
end

local function listenHits()
    listenRules(SinglePlayer)
    if g_gameRules~=SinglePlayer then listenRules(g_gameRules) end
end

-- DeadBody.Server.OnDamage can receive an impact without a Client.OnHit.
-- Keep the game's own damage callback and coalesce the two notifications.
local wrappedBodies
local function listenBodies()
    local server=DeadBody and DeadBody.Server
    if not server or server==wrappedBodies or type(server.OnDamage)~="function" then return end
    local previous=server.OnDamage
    wrappedBodies=server
    server.OnDamage=function(body,hit,...)
        local ok,err=pcall(beforeHit,hit,body.id)
        if not ok then warn("OnDamage",err) end
        return previous(body,hit,...)
    end
end

local function scan(hero,now)
    listenHits()
    listenBodies()
    listenPickup(beginPickup,cancelPickup,warn)
    local fresh={}
    ctx.near={}
    local function collect(list)
        for _,e in pairs(list or {}) do
            local ok,err=pcall(observe,e,now,fresh)
            if not ok then warn("observation",err) end
            -- Narrow the fallback list once per scan, not per moving item.
            if ok and e and e.id and (e.actor or e.class=="DeadBody" or e.type=="DeadBody") then
                if not fresh[e.id] or (projectsMelee() and bodyKind(e)) then ctx.near[e.id]=true end
            end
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
    -- Only follow the few IDs identified by a pending shot outside 30 m.
    local function watch(id)
        if fresh[id] then return end
        local e=System.GetEntity(id)
        if e and e.id==id then observe(e,now,fresh,"tir") end
    end
    for id in pairs(ctx.shots) do watch(id) end
    for _,fire in ipairs(ctx.releases) do
        for id in pairs(fire.targets) do watch(id) end
    end
    -- Death can remove an NPC from the spatial query on this exact frame.
    -- Read its last live ID once before dropping it from the tracking list.
    if cfg.mort==2 then
        for id,entry in pairs(live) do
            if not fresh[id] then
                local ok,err=pcall(checkImpact,entry,"sortie de zone")
                if not ok then warn("sortie de zone",err) end
            end
        end
    end
    live=fresh
    for id in pairs(ctx.rigs) do
        if not ctx.near[id] then ctx.rigs[id]=nil end
    end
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
    if dt<=0 or (not s.verify and dt<0.030) then return true end
    if dt>0.35 then return false end
    local e=System.GetEntity(id)
    if excluded(e) or e.id~=id then return false end
    local state,hp,source=life(e)
    if state~="dead" and not (s.crossed and source==s.source and hp and hp<=0) then return false end
    s.time=now
    local age=now-s.start
    -- One early check only, even when the profile is unknown or guarded.
    if s.verify then
        s.verify=nil
        if age<=0.080 then
            local result=verifyTransition(e)
            if result and profileOf(e.actor)=="ragdoll" then rememberFall(e) end
            if result then log("Verification apres chute | "..result) end
        end
    end
    -- Prefer a precise contact, but keep the last moving sphere when the
    -- engine drops the collider between the hit and the new physics profile.
    if cfg.contact==1 and projectsMelee() and not ctx.cooldown[id] and age<=.25
        and not carrying(player or g_localActor) and bodyKind(e) then
        s.pass=s.pass or deathPass(ctx,e,now)
        if age>=math.min(.15,(ctx.delays[id] or cfg.delai)/1000) and s.pass
            and meleeForce(s.pass.fist)>2 and s.session==ctx.flights then
            queueProjection(ctx,e,s.pass,now)
            ctx.count=ctx.count+1
            s.pass=nil
        end
    end
    if not s.measured and age>=0.19 then
        s.measured=true
        local v=vector(optional(e,"GetVelocity"))
        local reading=v and string.format("%.1f m/s",v.z) or "inconnue"
        local profile=profileOf(e.actor) or "inconnu"
        log("profil="..profile..", vitesse verticale mesuree="..reading)
        if s.showProfile or not lastNotice or now-lastNotice>=0.15 then
            notice("profil "..profile.." | vz "..reading)
            lastNotice=now
        end
    end
    return age<0.25
end

local function tick()
    local hero=player or g_localActor
    local now=nowSeconds()
    if hero then updateKit(hero,now) end
    if hero and pickup then pickup=updatePickup(pickup,hero,now,log) end
    if cfg.actif==0 or not hero then
        releaseAll(ctx)
        live,active,ctx={},{},newContacts(reportMotion)
        return 400
    end
    if lastTime and (now<lastTime or now-lastTime>0.5) then reset() end
    lastTime=now
    if not bannerAt then bannerAt=now+0.75 end
    if bannerAt and now>=bannerAt then
        bannerAt=math.huge
        notice("actif | PNJ "..stats.nearby.." | tir x"..cfg.projectile)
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
    if not pickup and carrying(hero) and cfg.mort==2 then
        local body=linkedCorpse(ctx,hero)
        if body then
            pickup=pickupState(body,hero,now)
            active[body.id],live[body.id]=nil,nil
        end
    end
    ctx.pickup=pickup~=nil
    for id,s in pairs(active) do
        local ok,keep=pcall(advance,id,s,now)
        if not ok then warn("simulation",keep) end
        if not ok or not keep then active[id]=nil end
    end
    local previous=ctx.ready
    local tracking=contacts(ctx,hero,live,now,onContact,warn)
    if previous==0 and ctx.ready>0 then
        notice("Capteurs prets")
        log("Capteurs prets | "..ctx.detail)
    end
    if (pickup and not pickup.checked and not pickup.repeatGrab) or tracking or next(live) or next(active) or next(ctx.flights) then return 16 end
    return 100
end

function mod.start()
    updateKit(nil)
    generation=generation+1
    local session=generation
    bannerAt=nil
    cfg.tout=0 -- Never carry the broad diagnostic over a game load.
    pickup=nil
    directFalls={}
    reset()
    listenHits()
    listenBodies()
    listenPickup(beginPickup,cancelPickup,warn)
    local function loop()
        if session~=generation then return end
        if FedhoriaKCD~=mod then releaseAll(ctx) return end
        local ok,delay=pcall(tick)
        if not ok then
            warn("boucle",delay)
            releaseAll(ctx)
            live,active,ctx={},{},newContacts(reportMotion)
            delay=1000
        end
        Script.SetTimer(delay,loop)
    end
    Script.SetTimer(50,loop)
end

log("Version chargee")
if System.AddCCommand then
    pcall(System.AddCCommand,"fed_set","FedhoriaKCD.set(%%)","fed_set contact 1")
    for key,help in pairs({kit="Ajouter le kit de tir pour ce test",retire="Retirer le kit de cette partie",
        tir="Dernier tir et puissance des projectiles",tout="Basculer entre les corps et tous les solides",os="Objet suivi et contacts",params="Afficher tous les reglages",export="Exporter dans kcd.log",
        reset="Restaurer les reglages par defaut",status="Etat du controleur",toggle="Activer ou suspendre",power="Changer le multiplicateur de poussee"}) do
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

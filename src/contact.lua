local function newContacts()
    return {bodies={},holders={},count=0,probes=0,ready=0,enabled=0,detail="en attente",nextNotice=0}
end

local function releaseCarrier(carrier)
    for _,state in ipairs(carrier) do removeProxy(state) end
end

local function releaseAll(ctx)
    if not ctx then return end
    for _,carrier in pairs(ctx.holders) do releaseCarrier(carrier) end
    ctx.holders={}
    ctx.ready,ctx.enabled=0,0
end

-- Classify the actual collider, independently of the 30 m death-polling
-- list. Saved, sleeping, knocked-out and newly fallen bodies all matter.
local function bodyKind(e)
    if not e or not e.id or e.player or (player and player.id==e.id)
        or (g_localActor and g_localActor.id==e.id) then return end
    if yes(optional(e,"IsHidden")) or yes(optional(e.human,"IsMounted")) or attached(e) or carrying(e) then return end
    if e.class=="DeadBody" or e.type=="DeadBody" then return "DeadBody" end
    if not e.actor or (e.Properties and (yes(e.Properties.bIsDummy) or e.Properties.ControlProfile==1)) then return end
    if yes(optional(e.actor,"IsDead")) then return "mort" end
    if yes(optional(e.actor,"IsUnconscious")) then return "KO" end
    local profile=profileOf(e.actor)
    if profile=="ragdoll" or profile=="sleep" then return profile end
    local hp=health(e)
    if hp and hp<=0 then return "0 PV" end
end

-- Query dynamic geometry including sleeping rigid bodies. A nearby floor
-- must not veto an identified body. The all-solids diagnostic uses the query
-- for reporting only, never as a condition for enabling physics.
local dynamic=(ent_sleeping_rigid or 2)+(ent_rigid or 4)+(ent_living or 8)+(ent_independent or 16)
local function eligibleOverlap(ctx,e,owner,p,held)
    local all=cfg.tout==1
    local result=optional(e,"CheckCollisions",all and (ent_all or 287) or dynamic,solid)
    if type(result)~="table" or (type(result.contacts)~="table" and type(result.entities)~="table") then
        ctx.warn("sonde","CheckCollisions sans resultat")
        if all then return true,"TOUT sans sonde",false end
        p.clear=false
        return false,"test indisponible"
    end
    ctx.probes=ctx.probes+1
    local hits=type(result.contacts)=="table" and result.contacts or nil
    local entities=type(result.entities)=="table" and (not hits or not next(hits))
    if entities then hits=result.entities end
    if all then
        local hit=next(hits)~=nil
        return true,hit and "TOUT intersection" or "TOUT libre",hit
    end
    local kind,seen=nil,{}
    for _,hit in pairs(hits) do
        local other=type(hit)=="table" and (entities and hit or hit.collider)
        local id=type(other)=="table" and other.id
        if not id then return false,"filtre inconnu" end
        if id~=owner and id~=held and not seen[id] then
            local body=System.GetEntity(id)
            local reason=body and body.id==id and bodyKind(body)
            if not reason then return false,"filtre "..tostring(body and body.class or "absent") end
            seen[id]=true
            kind=kind or reason
        end
    end
    if not kind then
        p.clear=true
        return false,"pret"
    end
    -- Do not switch on a newly spawned or teleported shape inside a body.
    -- An already tracking shape can contact a body as soon as it falls.
    if not p.clear then return false,"ecarter" end
    return true,"contact "..kind,true
end

local function track(ctx,state,seg,owner,now,onContact,isPlayer,mode)
    local p=state.proxy
    if p and (not seg or p.identity~=seg.identity) then
        removeProxy(state)
        p=nil
    end
    if not seg then return mode end
    if state.retryProxy and now<state.retryProxy then return state.failure end
    if not p then
        createProxy(state,seg,now)
        return "creation"
    end
    local e=owned(p)
    if not e then error("forme perdue",0) end
    local dt=now-p.time
    p.time=now
    if not verifyShape(p,e,now) then return "verification" end
    if p.visible~=cfg.visible then
        for i=0,p.parts-1 do must(e,"DrawSlot",i,cfg.visible) end
        p.visible=cfg.visible
    end
    if seg.passive then collisionGate(p,e,false) end
    local enable,label,hit=false,"recalage",false
    if follow(p,e,seg,dt) then
        if seg.passive then
            p.clear=false
            label="suivi temporaire"
        else
            enable,label,hit=eligibleOverlap(ctx,e,owner,p,state.worldId)
        end
    end
    collisionGate(p,e,enable)
    ctx.ready=ctx.ready+1
    if enable then ctx.enabled=ctx.enabled+1 end
    if isPlayer then
        p.previous,p.sample=p.sample,not seg.passive and seg or nil
        p.newContact=hit and not p.intersecting
    end
    if hit and not p.intersecting then
        ctx.count=ctx.count+1
        onContact(ctx,p.parts,now,isPlayer,label.." | "..mode)
    end
    p.intersecting=hit
    local shape=p.shape==1 and " spheres" or " cubes"
    return label.." "..p.parts..shape.." | "..mode
end

local function holder(ctx,e,hero,now,onContact)
    if not e or not e.id or not e.human then return end
    local isPlayer=e.id==hero.id
    local root=vector(optional(e,"GetWorldPos"))
    if not root then return end
    if yes(optional(e.human,"IsMounted")) or carrying(e) then return end
    if not isPlayer and (excluded(e) or life(e)~="live") then return end
    if yes(optional(e.actor,"IsDead")) or yes(optional(e.actor,"IsUnconscious")) then return end
    local carrier=ctx.holders[e.id]
    local drawn=yes(optional(e.human,"IsWeaponDrawn"))
    -- Short render-state transitions can hide the draw flag during an
    -- animation. Never create a shape from the grace period alone.
    if not drawn and (not carrier or now-carrier.lastDraw>grace) then
        if isPlayer then ctx.detail="objet range ou etat indisponible" end
        return
    end
    carrier=carrier or {{},{}}
    if drawn then carrier.lastDraw=now end
    ctx.holders[e.id]=carrier
    carrier.seen=now
    local modes={}
    local main=handItem(e,0)
    local off=handItem(e,1)
    if main==off then off=nil end -- One object can occupy both hands.
    local hands={main,off}
    for i,slot in ipairs(slots) do
        local state=carrier[i]
        local seg,mode=heldSegment(e,root,hands[i],state,now,i)
        if not drawn and seg then
            if state.proxy and state.proxy.identity==seg.identity then
                seg.passive=true
            else
                seg,mode=nil,"objet range"
            end
        end
        local ok,detail=pcall(track,ctx,state,seg,e.id,now,onContact,isPlayer,mode)
        if not ok then
            local fallback=not state.shape and (detail=="volume physique absent" or detail=="geometrie absente"
                or detail=="primitive introuvable ou invalide" or detail=="dimensions absentes"
                or detail=="LoadObject indisponible ou refuse")
            removeProxy(state)
            if fallback then state.shape=2 end
            state.retryProxy,state.failure=now+(fallback and 0.05 or 3),tostring(detail)
            ctx.warn("forme physique",detail)
        end
        modes[i]=slot.."="..tostring(detail)
    end
    if isPlayer then ctx.detail=table.concat(modes," | ") end
end

local function contacts(ctx,hero,live,now,onContact,warn)
    local carry=carrying(hero)
    if cfg.contact==0 or carry then
        releaseAll(ctx)
        ctx.detail=carry and "portage | contacts suspendus" or "contacts desactives"
        return false
    end
    ctx.warn,ctx.ready,ctx.enabled,ctx.detail=warn,0,0,"suivi inactif"
    local function process(e)
        local ok,err=pcall(holder,ctx,e,hero,now,onContact)
        if not ok then
            if e and e.id and ctx.holders[e.id] then
                releaseCarrier(ctx.holders[e.id])
                ctx.holders[e.id]=nil
            end
            warn("contact",err)
            if e==hero then ctx.detail="erreur contact, voir kcd.log" end
        end
    end
    process(hero)
    if cfg.pnj==1 then
        for id in pairs(live) do
            if id~=hero.id then process(System.GetEntity(id)) end
        end
    end
    for id,carrier in pairs(ctx.holders) do
        if carrier.seen~=now then
            releaseCarrier(carrier)
            ctx.holders[id]=nil
        end
    end
    return next(ctx.holders)~=nil
end

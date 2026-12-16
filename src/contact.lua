local function newContacts()
    return {bodies={},holders={},count=0,probes=0,ready=0,detail="en attente",nextNotice=0}
end

local function releaseCarrier(carrier)
    for _,state in ipairs(carrier) do removeProxy(state) end
end

local function releaseAll(ctx)
    if not ctx then return end
    for _,carrier in pairs(ctx.holders) do releaseCarrier(carrier) end
    ctx.holders={}
    ctx.ready=0
end

local function corpse(e)
    if excluded(e) or not yes(optional(e.actor,"IsDead")) then return false end
    if yes(optional(e.actor,"IsUnconscious")) then return false end
    local hp=health(e)
    if hp and hp>0 then return false end
    return profileOf(e.actor)=="ragdoll"
end

-- CheckCollisions intersects the proxy's *actual* geometry. The explicit
-- query mask also works when passive. A scenery or unrelated overlap vetoes
-- the contact. No writes to the corpse, even to wake it up.
local function eligibleOverlap(ctx,e,owner,p,now)
    if not next(ctx.bodies) then
        p.clearAt=nil
        return false,"suivi"
    end
    local result=optional(e,"CheckCollisions",ent_all or 287,geom_colltype0+geom_colltype_player)
    if type(result)~="table" or type(result.contacts)~="table" then
        p.clearAt=nil
        ctx.warn("contact passif","CheckCollisions sans resultat")
        return false,"test indisponible"
    end
    ctx.probes=ctx.probes+1
    local target
    for _,hit in pairs(result.contacts) do
        local collider=type(hit)=="table" and hit.collider
        local id=type(collider)=="table" and collider.id
        if not id or (id~=owner and (not ctx.bodies[id] or (target and target~=id))) then
            p.clearAt=nil
            return false,"filtre"
        end
        if id~=owner then target=id end
    end
    if not target then
        p.clearAt=now
        return false,"pret"
    end
    local body=System.GetEntity(target)
    if not body or body.id~=target or not corpse(body) then
        p.clearAt=nil
        return false,"filtre"
    end
    if not p.clearAt or p.clearAt<ctx.bodies[target] then return false,"ecarter" end
    return true,"contact"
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
    if seg.passive or not next(ctx.bodies) then collisionGate(p,e,false) end
    local enable,label=false,"recalage"
    if follow(p,e,seg,dt) then
        if seg.passive then
            p.clearAt=nil
            label="suivi temporaire"
        else
            enable,label=eligibleOverlap(ctx,e,owner,p,now)
        end
    end
    local was=p.enabled
    collisionGate(p,e,enable)
    ctx.ready=ctx.ready+1
    if enable and not was then
        ctx.count=ctx.count+1
        onContact(ctx,p.parts,now,isPlayer,mode)
    end
    local shape=p.shape==1 and " spheres" or " cubes"
    return label.." "..p.parts..shape.." | "..mode
end

local function holder(ctx,e,hero,now,onContact)
    if not e or not e.id or not e.human then return end
    local isPlayer=e.id==hero.id
    local root=vector(optional(e,"GetWorldPos"))
    if not root then return end
    if yes(optional(e.human,"IsMounted")) then return end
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
    if cfg.contact==0 then
        releaseAll(ctx)
        ctx.detail="contacts desactives"
        return false
    end
    ctx.warn,ctx.ready,ctx.detail=warn,0,"suivi inactif"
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

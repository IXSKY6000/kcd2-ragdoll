local function newContacts(report)
    return {holders={},cooldown={},flights={},falls={},delays={},releases={},near={},rigs={},hits={},shots={},report=report,
        count=0,probes=0,ready=0,pushes=0,detail="en attente",nextNotice=0}
end

local function releaseCarrier(carrier)
    for _,state in ipairs(carrier) do removeProxy(state) end
end

local function releaseAll(ctx)
    if not ctx then return end
    for _,carrier in pairs(ctx.holders) do releaseCarrier(carrier) end
    ctx.holders={}
    ctx.flights,ctx.hits,ctx.shots={},{},{}
    ctx.releases,ctx.ammo,ctx.nextAmmo,ctx.lastRelease={},nil,nil,nil
    ctx.falls,ctx.delays={},{}
    ctx.ready,ctx.cooldown=0,{}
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
    if not verifyShape(p,e,now) then return "verification" end
    if p.visible~=cfg.visible then
        for i=0,p.parts-1 do must(e,"DrawSlot",i,cfg.visible) end
        p.visible=cfg.visible
    end
    local centers=follow(p,e,seg)
    local label="suivi temporaire"
    if seg.passive then
        p.centers,p.latched,p.recent,p.trail=nil,{},nil,nil
    else
        label=sense(ctx,p,e,owner,state.worldId,centers,now,onContact,isPlayer)
        p.centers=centers
    end
    p.time=now
    ctx.ready=ctx.ready+1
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
    -- Most idle NPCs do not need any hand or bone queries.
    if not isPlayer and not drawn and not carrier and not yes(optional(e.soul,"IsInCombatMode")) then return end
    local main,off=handItem(e,0),handItem(e,1)
    local fists,guard
    if not main and not off then fists,guard=fistPose(e,root,drawn,carrier,now) end
    -- Short render-state transitions can hide the draw flag during an
    -- animation. Never create a shape from the grace period alone.
    if not fists and not drawn and (not carrier or not carrier.lastDraw or now-carrier.lastDraw>grace) then
        if isPlayer then ctx.detail="objet range ou etat indisponible" end
        return
    end
    carrier=carrier or {{},{}}
    if fists then
        carrier.lastDraw=nil
        if guard then carrier.guard=now end
    else
        carrier.guard=nil
        if drawn then carrier.lastDraw=now end
    end
    ctx.holders[e.id]=carrier
    carrier.seen=now
    local modes={}
    if main==off then off=nil end -- One object can occupy both hands.
    local hands={main,off}
    for i,slot in ipairs(slots) do
        local state=carrier[i]
        local seg,mode=heldSegment(e,root,hands[i],state,now,i)
        if fists then
            seg,mode=fistSegment(fists[i],i)
        elseif not drawn and seg then
            if state.proxy and state.proxy.identity==seg.identity then
                seg.passive=true
            else
                seg,mode=nil,"objet range"
            end
        end
        local ok,detail=pcall(track,ctx,state,seg,e,now,onContact,isPlayer,mode)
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
    if cfg.contact==0 or carry or ctx.pickup then
        releaseAll(ctx)
        ctx.detail=(carry or ctx.pickup) and "portage | contacts suspendus" or "contacts desactives"
        return false
    end
    ctx.warn,ctx.ready,ctx.detail=warn,0,"suivi inactif"
    for id,hit in pairs(ctx.hits) do
        if now-hit.at>.18 then ctx.hits[id]=nil end
    end
    for id,untilTime in pairs(ctx.cooldown) do
        if untilTime<=now then ctx.cooldown[id]=nil end
    end
    local ok,err=pcall(processShots,ctx,hero,now)
    if not ok then warn("projectiles",err) end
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
    -- A zero-delay launch is eligible in the same tick as its contact.
    followLaunches(ctx,now)
    return next(ctx.holders)~=nil or next(ctx.shots)~=nil or #ctx.releases>0
end

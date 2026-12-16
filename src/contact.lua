-- A virtual segment is query-only. It has no entity, physics class, damage
-- callback or response on the carrier. Only the nearest world hit is eligible.
local function newContacts()
    return {bodies={},holders={},cooldown={},count=0,probes=0,detail="en attente",nextNotice=0}
end

local function ray(ctx,e,seg,a,b)
    local d=sub(b,a)
    local n=length(d)
    if n<0.001 then return nil end
    ctx.probes=ctx.probes+1
    local ok,hits
    if seg.skip and seg.skip~=e.id then
        ok,hits=pcall(Physics.RayWorldIntersection,a,d,1,ent_all or 287,e.id,seg.skip)
    else
        ok,hits=pcall(Physics.RayWorldIntersection,a,d,1,ent_all or 287,e.id)
    end
    if not ok or type(hits)~="table" then error("sonde physique indisponible") end
    local h=hits[1]
    if not h then return nil end
    local id=(type(h.entity)=="table" and h.entity.id) or h.entityId
    local pt=vector(h.pos)
    if not pt and type(h.dist)=="number" and h.dist>=0 and h.dist<=n then
        pt=mix(a,b,h.dist/n)
    end
    -- Anonymous scenery is still an obstruction.
    if not pt or length(sub(pt,a))>n+0.02 then return {} end
    return {id=id,pt=pt,normal=vector(h.normal),part=h.partid or h.partId}
end

local function corpse(e)
    if excluded(e) or not yes(optional(e.actor,"IsDead")) then return false end
    if yes(optional(e.actor,"IsUnconscious")) then return false end
    local hp=health(e)
    if hp and hp>0 then return false end
    local profile=profileOf(e.actor)
    return not profile or profile=="ragdoll"
end

local function respond(ctx,hit,delta,dt,now,onContact)
    local id=hit.id
    if not id or not ctx.bodies[id] or now<(ctx.cooldown[id] or 0) then return end
    local body=System.GetEntity(id)
    if not body or body.id~=id or not corpse(body) or not body.AddImpulse then return end
    local speed=mul(delta,1/dt)
    if length(speed)<0.20 then return end
    local normal=hit.normal and unit(hit.normal)
    local direction=normal and length(normal)>0.9 and mul(normal,-1) or unit(speed)
    -- Separate on retreat. Use only relative closing velocity, bounded for
    -- isolated frames. The passive ragdoll keeps all its other velocities.
    if dot(speed,direction)<0.15 then return end
    local relative=sub(speed,vector(optional(body,"GetVelocity")) or zero)
    local closing=dot(relative,direction)
    if closing<0.18 then return end
    local mass=optional(body,"GetMass")
    mass=type(mass)=="number" and clamp(mass,35,110) or 80
    local magnitude=clamp(2.4*closing*cfg.force,mass*0.043,9)
    local part=type(hit.part)=="number" and hit.part>=0 and hit.part or -1
    -- A point just inside the surface lets CryPhysics resolve missing part IDs.
    local point=add(hit.pt,mul(direction,0.008))
    ctx.cooldown[id]=now+0.14
    request(body,"AwakePhysics",1)
    if request(body,"AddImpulse",part,point,direction,magnitude) then
        ctx.count=ctx.count+1
        onContact(ctx,magnitude,now)
    else
        error("AddImpulse refuse")
    end
end

local function sweep(ctx,e,prev,seg,now,onContact)
    local dt=now-prev.time
    if dt<0.005 or dt>0.105 or seg.source~=prev.source or seg.skip~=prev.skip then return end
    local da,db=sub(seg.a,prev.a),sub(seg.b,prev.b)
    local distance=math.max(length(da),length(db))
    if distance<dt*0.20 or distance>math.min(1.05,dt*24) then return end
    -- Sweep samples between frames. Verify line of sight from the current
    -- attachment so crossing the far side of a wall cannot push a body.
    local samples=clamp(math.ceil(length(sub(seg.b,seg.a))/0.14),3,12)
    for i=samples,1,-1 do
        local u=i/samples
        local h=ray(ctx,e,seg,mix(prev.a,prev.b,u),mix(seg.a,seg.b,u))
        if h and h.id and ctx.bodies[h.id] then
            local block=ray(ctx,e,seg,seg.a,h.pt)
            if not block or block.id==h.id then
                respond(ctx,h,mix(da,db,u),dt,now,onContact)
                return
            end
        end
    end
    -- Catch contacts between samples, including slow continuous pushes.
    local h=ray(ctx,e,seg,seg.a,seg.b)
    if h and h.id and ctx.bodies[h.id] then
        local u=clamp(length(sub(h.pt,seg.a))/length(sub(seg.b,seg.a)),0,1)
        respond(ctx,h,mix(da,db,u),dt,now,onContact)
    end
end

-- Discard distant sweeps before issuing engine queries. The margin covers
-- the spread of a lying body around its reported center.
local function nearBody(ctx,seg,prev)
    local axis=sub(seg.b,seg.a)
    local margin=1.65+math.max(length(sub(seg.a,prev.a)),length(sub(seg.b,prev.b)))
    for _,pos in pairs(ctx.bodies) do
        local u=clamp(dot(sub(pos,seg.a),axis)/dot(axis,axis),0,1)
        if length(sub(pos,mix(seg.a,seg.b,u)))<=margin then return true end
    end
    return false
end

local function holder(ctx,e,hero,now,onContact)
    if not e or not e.id or not e.human then return end
    local isPlayer=e.id==hero.id
    local root=vector(optional(e,"GetWorldPos"))
    if not root then return end
    local close=false
    for _,pos in pairs(ctx.bodies) do
        if length(sub(root,pos))<4.8 then close=true break end
    end
    if not close then return end
    if yes(optional(e,"IsHidden")) or yes(optional(e.human,"IsMounted")) then return end
    if not isPlayer and (excluded(e) or life(e)~="live") then return end
    if yes(optional(e.actor,"IsDead")) or yes(optional(e.actor,"IsUnconscious")) then return end
    if not yes(optional(e.human,"IsWeaponDrawn")) then
        if isPlayer then ctx.detail="objet range ou etat indisponible" end
        return
    end
    local carrier=ctx.holders[e.id] or {{},{}}
    ctx.holders[e.id]=carrier
    carrier.seen=now
    local modes={}
    for i,slot in ipairs(slots) do
        local state=carrier[i]
        local seg,mode=heldSegment(e,root,slot,state,now)
        modes[i]=slot.short.."="..mode
        local prev=state.prev
        state.prev=seg
        if prev and seg and nearBody(ctx,seg,prev) then
            sweep(ctx,e,prev,seg,now,function(context,n,t)
                onContact(context,n,t,isPlayer,mode)
            end)
        end
    end
    if isPlayer then ctx.detail=table.concat(modes," | ") end
end

local function contacts(ctx,hero,live,now,onContact,warn)
    if cfg.contact==0 or not next(ctx.bodies) then
        ctx.holders={}
        ctx.detail=cfg.contact==0 and "contacts desactives" or "aucun corps"
        return false
    end
    if not (Physics and Physics.RayWorldIntersection) then
        ctx.holders={}
        ctx.detail="sonde physique indisponible"
        return false
    end
    ctx.detail="hors de portee"
    local function process(e)
        local ok,err=pcall(holder,ctx,e,hero,now,onContact)
        if not ok then
            if e and e.id then ctx.holders[e.id]=nil end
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
        if carrier.seen~=now then ctx.holders[id]=nil end
    end
    return next(ctx.holders)~=nil
end

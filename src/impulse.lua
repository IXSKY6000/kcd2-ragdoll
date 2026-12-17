local dynamic=(ent_sleeping_rigid or 2)+(ent_rigid or 4)+(ent_living or 8)+(ent_independent or 16)

local function targetKind(body)
    local kind=bodyKind(body)
    if kind then return kind end
    -- fed_tout also tests movable props, never a living actor or a carrier.
    if cfg.tout==0 or not body or body.actor or body.human or body.player or attached(body)
        or body.class=="DeadBody" or body.type=="DeadBody" or yes(optional(body,"IsHidden"))
        or (player and body.id==player.id) or (g_localActor and body.id==g_localActor.id) then return end
    local mass=optional(body,"GetMass")
    if type(mass)=="number" and mass>0 then return "objet",mass end
end

local function partNumber(n)
    if type(n)=="number" and n>=0 and n<2147483647 and n==math.floor(n) then return n end
end

-- CryEngine returns a part ID for each side of the geometry intersection.
-- Validate the sensor ID against the world point: IDs need not be dense
-- slot numbers. If necessary use the closest sphere that contains the point.
local function localize(p,centers,hit)
    local index=partNumber(hit.partid0)
    local point=vector(hit.center) or vector(hit.pos)
    if not point then
        if hit.center~=nil or hit.pos~=nil then return end
        if index and centers[index] then return index,centers[index] end
        return
    end
    local tolerance=p.radius*(p.shape==1 and 1 or 1.733)+0.012
    if index and centers[index] and length(sub(centers[index],point))<=tolerance then
        return index,point
    end
    local best
    for i=0,p.parts-1 do
        local distance=length(sub(centers[i],point))
        if distance<=tolerance then best,tolerance=i,distance end
    end
    return best,point
end

-- An exact overlap may be skipped between two samples. Trace that sphere's
-- centre only over its actual displacement. A miss never authorizes a push.
local function swept(ctx,owner,item,a,delta)
    ctx.probes=ctx.probes+1
    local data={}
    local ok,hits=pcall(Physics.RayWorldIntersection,a,delta,1,ent_all or 287,owner,item,data)
    if not ok then return end
    local h=type(hits)=="table" and hits[1] or data[1]
    if type(h)~="table" then return end
    local id=(type(h.entity)=="table" and h.entity.id) or h.entityId
    if not id then return end
    local point=vector(h.pos)
    if not point and type(h.dist)=="number" and h.dist>=0 and h.dist<=length(delta) then
        point=add(a,mul(unit(delta),h.dist))
    end
    if not point then return end
    local u=dot(sub(point,a),delta)/dot(delta,delta)
    if u<0 or u>1.001 or length(sub(point,add(a,mul(delta,u))))>0.005 then return end
    return id,point,partNumber(h.partid or h.partId)
end

-- Share the same caps, cooldown, launch and feedback for all sources.
local function applyPush(ctx,body,c,kind,mass,parts,now,onContact,isPlayer)
    local id=body.id
    ctx.hits[id]=nil
    local fall=recentFall(ctx,id,now)
    c.grounded=kind~="objet" and not fall
    local power=meleeForce(c.fist)
    c.lift=fall and meleeLift(c.fist) or 0
    if kind~="objet" and power==10 then
        queueProjection(ctx,body,c,now)
        return "vecteur 3D en attente"
    end
    -- Cap the equivalent mass for very light props in fed_tout.
    local scale=math.min(2.5,mass or 2.5)
    local magnitude=math.min(35,scale*c.speed*power)
    local strong=kind~="objet" and power>2
    if strong then magnitude=math.min(magnitude,12) end
    ctx.cooldown[id]=now+((strong or fall) and .40 or .12)
    local direction=unit(c.velocity)
    c.blend=liftBlend(direction,c.lift)
    local lift=c.blend>0
    if body.AddImpulse or strong or lift then request(body,"AwakePhysics",1) end
    local launched,pending
    if fall and (strong or lift) and now<fall+(ctx.delays[id] or cfg.delai)/1000 then
        -- Keep the local contact at the actual impact. Only defer translation.
        queueProjection(ctx,body,c,now)
        pending=true
    elseif strong or lift then
        launched=launch(ctx,body,c,now)
    end
    if (lift and direction.z<0) or (c.grounded and direction.z>0) then
        -- A rising blade may nudge the struck limb, never launch the body.
        local z=c.grounded and math.min(direction.z,1.5/magnitude) or direction.z*(1-c.blend)
        direction=vec(direction.x,direction.y,z)
        magnitude=magnitude*length(direction)
        direction=unit(direction)
    end
    local localPush=magnitude>1e-5 and request(body,"AddImpulse",c.part,c.point,direction,magnitude)
    if pending and strong then return "projection en attente" end
    if localPush or launched then
        ctx.pushes=ctx.pushes+1
        onContact(ctx,c,localPush and magnitude or 0,parts,now,isPlayer)
        return "poussee"
    end
    ctx.warn("impulsion","AddImpulse indisponible ou refuse")
    return "impulsion refusee"
end

local function sense(ctx,p,e,holder,item,centers,now,onContact,isPlayer)
    local owner=holder.id
    local power=meleeForce(p.fist)
    local dt=now-p.time
    local prev=p.centers
    local valid=prev and dt>=0.004 and dt<=0.10
    if valid then
        local distance=math.max(length(sub(centers[0],prev[0])),
            length(sub(centers[p.parts-1],prev[p.parts-1])))
        valid=distance<=math.min(1.05,dt*32)
    end
    local moving,last
    if valid and power>0 then
        moving,last=trackSwing(p,prev,centers,dt,now)
    else
        p.recent,p.trail=nil,nil
    end
    local touched,choices,latched={},{},{}
    local function consider(id,index,point,part,source,measured)
        if not id or id==owner or id==item or id==p.id then return end
        if not touched[id] then
            local body=System.GetEntity(id)
            if not body or body.id~=id or not targetKind(body) then return end
            touched[id]=true
            if not p.touched or not p.touched[id] then ctx.count=ctx.count+1 end
        end
        if not valid or p.latched[id] or ctx.cooldown[id] or power==0 then
            latched[id]=true
            return
        end
        if not index or not point or dot(point,point)==0 then return end
        local velocity=measured or (moving and swingVelocity(p,index,now))
        -- A sub-threshold bounce may be the first reported surface
        -- contact. Require a real reversal, never a stationary overlap.
        if not velocity and source=="surface" and last and now-last.at<=.04 then
            local incoming=swingVelocity(p,index,last.at)
            if incoming and dot(sub(centers[index],prev[index]),incoming)<-1e-6 then velocity=incoming end
        end
        if not velocity then return end
        local speed=length(velocity)
        if speed<0.2 then return end
        local old=choices[id]
        local hit=ctx.hits[id]
        local distance=hit and hit.owner==owner and length(sub(point,hit.point))
        if old then
            if old.source=="surface" and source=="trajet" then return end
            if distance and math.abs(distance-old.distance)>.01 then
                if distance>old.distance then return end
            elseif old.speed>=speed then return end
        end
        choices[id]={index=index,point=point,part=partNumber(part) or -1,velocity=velocity,
            speed=speed,source=source,distance=distance}
    end

    ctx.probes=ctx.probes+1
    local result=optional(e,"CheckCollisions",dynamic,solid)
    local hits=type(result)=="table" and result.contacts
    local precise=type(hits)=="table"
    if precise then
        if not next(hits) and type(result.entities)=="table" and next(result.entities) then precise=false end
        for _,h in pairs(hits) do
            if type(h)=="table" and type(h.collider)=="table" and h.collider.id then
                local index,point=localize(p,centers,h)
                if not index then precise=false end
                consider(h.collider.id,index,point,partNumber(h.partid1),"surface")
            else
                precise=false
            end
        end
    end
    local canTrace=Physics and Physics.RayWorldIntersection
    if valid and canTrace and power>0 then
        for i=0,p.parts-1 do
            local delta=sub(centers[i],prev[i])
            local travel=length(delta)
            if travel>=dt*0.2 and (not precise or travel>1.5*p.radius or power>2) then
                local id,point,part=swept(ctx,owner,item,prev[i],delta)
                if id then consider(id,i,point,part,"trajet") end
            end
        end
    end
    if valid and power>2 then
        extraContacts(ctx,p,owner,centers,prev,now,choices,consider,moving,last)
    end
    -- One entry per body. A single contact patch may span several slots
    -- and generate many records, even on a stationary object.
    local label=not precise and "sonde incomplete" or (next(touched) and "contact" or "pret")
    if not valid and prev then label="recalage" end
    for id,c in pairs(choices) do
        local body=System.GetEntity(id)
        local kind,mass=targetKind(body)
        local hit=ctx.hits[id]
        local pass=hit and hit.pass
        if ctx.falls[id] and pass and pass.proxy==p.id and pass.index==c.index and pass.speed>c.speed then
            c.velocity,c.speed=pass.velocity,pass.speed
        end
        if p.fist then
            c.fist=p.fist
            c.source=p.fist.." "..c.source
        end
        if kind and body.id==id and not latched[id] then
            latched[id]=true
            label=applyPush(ctx,body,c,kind,mass,p.parts,now,onContact,isPlayer)
        end
    end
    p.latched,p.touched=latched,touched
    return label
end

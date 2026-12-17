-- Retain copies of the game vectors, never the transient hit or entity.
local shotTypes={arrow="fleche",bolt="carreau",bullet="balle",projectile="projectile",
    crossbow="carreau",bow="fleche",ball="balle",ranged="projectile"}

local function nonzero(v)
    local p=vector(v)
    if p and length(p)>1e-5 then return p end
end

local function cameraVector(fn)
    if not fn then return end
    local ok,v=pcall(fn)
    if ok then return vector(v) end
end

local function playerPoint(hero)
    local head=vector(optional(hero.actor,"GetHeadPos"))
    if head then return head end
    local root=vector(optional(hero,"GetWorldPos"))
    local camera=cameraVector(System.GetViewCameraPos)
    if camera and root and length(sub(camera,root))<2.5 then return camera end
    return root
end

local function bodyPoint(body)
    return nonzero(optional(body,"GetCenterOfMassPos")) or vector(optional(body,"GetWorldPos"))
end

local function shotNote(ctx,text,show)
    ctx.lastShot=text
    ctx.report(text,show)
end

-- Called once on a release, not every frame. KCD II can return a count
-- and fill the last argument, or return the hits themselves.
local function sightLine(hero,fire)
    if not fire.origin or not fire.axis or not Physics or not Physics.RayWorldIntersection then return end
    local data={}
    local ok,result=pcall(Physics.RayWorldIntersection,fire.origin,mul(fire.axis,100),
        1,ent_all or 287,hero.id,nil,data)
    if not ok then return end
    local h=type(result)=="table" and result[1] or data[1]
    if type(h)~="table" then return end
    local id=(type(h.entity)=="table" and h.entity.id) or h.entityId
    local body=id and System.GetEntity(id)
    local point=nonzero(h.pos)
    if not point and type(h.dist)=="number" and h.dist>0 and h.dist<=100 then
        point=add(fire.origin,mul(fire.axis,h.dist))
    end
    if body and id~=hero.id and (body.actor or body.class=="DeadBody" or body.type=="DeadBody") then
        fire.id,fire.point=id,point
        fire.wasLive=life(body)=="live" and not bodyKind(body)
    else
        -- A scenery hit limits matching of a nearby newly fallen actor.
        fire.limit=point and length(sub(point,fire.origin)) or 0
    end
end

local function fired(ctx,hero,kind,now,confirmed)
    if cfg.projectile==0 or cfg.contact==0 or cfg.actif==0 or ctx.pickup or carrying(hero) then return end
    if not confirmed and ctx.lastRelease and now-ctx.lastRelease<.25 then return end
    local dir=nonzero(cameraVector(System.GetViewCameraDir)) or nonzero(optional(hero,"GetDirectionVector",1))
    local fire={at=now,kind=kind or "projectile",origin=playerPoint(hero),
        axis=dir and unit(dir),confirmed=confirmed}
    sightLine(hero,fire)
    ctx.fire,ctx.lastRelease=fire,now
    shotNote(ctx,"Depart | "..fire.kind.." | "..(confirmed and "OnShoot" or "munition -1"),false)
end

-- An ammo decrease alone may be a reload. Without OnShoot or OnHit it
-- can only corroborate a new fall in the recorded line of sight.
local function sampleAmmo(ctx,hero,now)
    if cfg.projectile==0 or not hero.inventory or not hero.inventory.GetCountOfClass then return end
    if ctx.nextAmmo and now<ctx.nextAmmo then return end
    ctx.nextAmmo=now+.10
    local kind=heldRanged(hero)
    local amount=kind and ammoCount(hero.inventory,kind)
    if amount and ctx.ammoKind==kind and ctx.ammo and ctx.ammo-amount==1 then
        fired(ctx,hero,kind,now,false)
    end
    ctx.ammoKind,ctx.ammo=kind,amount
end

local function onLine(fire,id,point)
    if fire.id then return fire.id==id end
    if not point or not fire.origin or not fire.axis then return false end
    local delta=sub(point,fire.origin)
    local d=dot(delta,fire.axis)
    return d>0 and d<=(fire.limit or 100) and length(sub(delta,mul(fire.axis,d)))<=1.2
end

-- With no ray result the entity origin can be at the feet, outside the
-- sight line for a head shot. Keep the same wall and distance checks.
local function alignedPoint(fire,id)
    local body=System.GetEntity(id)
    if not body or body.id~=id then return end
    local center=bodyPoint(body)
    if onLine(fire,id,center) then return center end
    local head=fire.heads and fire.heads[id] or nonzero(optional(body.actor,"GetHeadPos"))
    if head and center and length(sub(head,center))<=2.6 and onLine(fire,id,head) then return head end
end

local function armShot(ctx,id,now,kind,dir,point,origin,source)
    if not dir then
        dir=origin and point and nonzero(sub(point,origin))
        source=source.." 2 points"
    else
        source=source.." direction jeu"
    end
    if not dir then
        shotNote(ctx,"Tir | direction indisponible | "..kind,true)
        return
    end
    ctx.hits[id]=nil
    ctx.shots[id]={at=now,direction=unit(dir),shot=kind,source=source}
    shotNote(ctx,"Tir detecte | "..kind.." | "..source,false)
end

local function recordShot(ctx,hero,hit,shooter,id,pos,now,source)
    if id==hero.id or ctx.pickup then return end
    local name=type(hit.type)=="string" and hit.type:lower()
    if name=="melee" or (shooter and shooter~=hero.id) then
        -- A later, unrelated hit must not turn a nonlethal shot into a launch.
        if ctx.fire and onLine(ctx.fire,id,nonzero(pos) or bodyPoint(System.GetEntity(id))) then
            ctx.fire=nil
        end
        ctx.shots[id]=nil
        return
    end
    local kind=shotTypes[name]
    if not kind and (validHandle(hit.projectileId) or
        (type(hit.projectile)=="table" and validHandle(hit.projectile.id))) then kind="projectile" end
    local fire=ctx.fire
    local point=nonzero(pos) or nonzero(hit.position) or nonzero(hit.hitPos)
    local matched=fire and now>=fire.at and now-fire.at<=1.5 and
        onLine(fire,id,point or bodyPoint(System.GetEntity(id)))
    if not shooter and not matched then return end
    if matched then kind=kind or fire.kind end
    local origin=matched and fire.origin or playerPoint(hero)
    if not kind then
        -- Generic player hit, with a known ranged item in either hand.
        if not point or not origin or length(sub(point,origin))<=2.5 then return end
        kind=heldRanged(hero)
    end
    if not kind then return end
    if cfg.projectile==0 then return true end
    local dir=nonzero(hit.dir) or nonzero(hit.direction) or nonzero(hit.velocity)
    if not dir and not point then
        point=bodyPoint(System.GetEntity(id))
        source=source.." corps estime"
    end
    -- A confirmed callback can arrive while a sight-line estimate is
    -- waiting for the ragdoll. Refine that one launch without re-arming.
    if ctx.cooldown[id] then
        local flight=ctx.flights[id]
        if flight and flight.shot and flight.due and flight.estimated and dir then
            flight.v=withLift(mul(unit(dir),1.2*flight.force),flight.lift)
            flight.shot,flight.source,flight.estimated=kind,source.." direction jeu",false
        end
        return true
    end
    -- A duplicate notification must not replace a real incoming direction
    -- with a less precise two-point estimate.
    local previous=ctx.shots[id]
    if not previous or (dir and not previous.native) then
        armShot(ctx,id,now,kind,dir,point,origin,source)
        if ctx.shots[id] then ctx.shots[id].native=dir~=nil end
    end
    ctx.fire,ctx.lastRelease=nil,now
    return true
end

local function inferShot(ctx,now)
    local fire=ctx.fire
    if not fire then return end
    local age=now-fire.at
    if age<0 or age>1.5 then
        ctx.fire=nil
        shotNote(ctx,"Depart | aucun impact confirme",false)
        return
    end
    -- Give the actual impact priority over the sight-line estimate.
    if age<.10 then return end
    local id,point=fire.id,fire.point
    if not id then
        for candidate,at in pairs(ctx.falls) do
            local match=at>=fire.at-.15 and alignedPoint(fire,candidate)
            if match then
                if id then ctx.fire=nil return end -- ambiguous
                id,point=candidate,match
            end
        end
    end
    if not id or ctx.cooldown[id] or ctx.shots[id] then return end
    local body=System.GetEntity(id)
    if not bodyKind(body) then return end
    local fresh=ctx.falls[id] and ctx.falls[id]>=fire.at-.15
    if not (fresh or fire.wasLive or (fire.confirmed and fire.id)) then return end
    ctx.fire=nil
    armShot(ctx,id,now,fire.kind,nil,point or bodyPoint(body),fire.origin,
        fire.confirmed and "OnShoot estime" or "munition estimee")
    if ctx.shots[id] then ctx.shots[id].estimated=true end
end

local function processShots(ctx,hero,now)
    if cfg.projectile==0 then return end
    sampleAmmo(ctx,hero,now)
    inferShot(ctx,now)
    for id,c in pairs(ctx.shots) do
        if ctx.cooldown[id] or now<c.at or now-c.at>.45 then
            if now-c.at>.45 then shotNote(ctx,"Tir | aucune ragdoll | "..c.shot,false) end
            ctx.shots[id]=nil
        else
            local body=System.GetEntity(id)
            if body and body.id==id and bodyKind(body) then
                ctx.shots[id]=nil
                ctx.count=ctx.count+1
                queueProjection(ctx,body,c,now)
            end
        end
    end
end

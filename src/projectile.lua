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

local sightRange=200
local flightTime=5

-- Called once on a release, not every frame. KCD II can return a count
-- and fill the last argument, or return the hits themselves.
local function sightLine(hero,fire)
    if not fire.origin or not fire.axis or not Physics or not Physics.RayWorldIntersection then return end
    local data={}
    local ok,result=pcall(Physics.RayWorldIntersection,fire.origin,mul(fire.axis,sightRange),
        1,ent_all or 287,hero.id,nil,data)
    if not ok then return end
    local h=type(result)=="table" and result[1] or data[1]
    if type(h)~="table" then return end
    local id=(type(h.entity)=="table" and h.entity.id) or h.entityId
    local body=id and System.GetEntity(id)
    local point=nonzero(h.pos)
    if not point and type(h.dist)=="number" and h.dist>0 and h.dist<=sightRange then
        point=add(fire.origin,mul(fire.axis,h.dist))
    end
    if body and id~=hero.id and (body.actor or body.class=="DeadBody" or body.type=="DeadBody") then
        fire.id,fire.point=id,point
        if life(body)=="live" and not bodyKind(body) then
            fire.targets[id]=point or bodyPoint(body) or true
        end
    else
        -- A scenery hit limits matching of a nearby newly fallen actor.
        fire.limit=point and length(sub(point,fire.origin)) or 0
    end
end

local function onLine(fire,id,point)
    if fire.id then return fire.id==id end
    if not point or not fire.origin or not fire.axis then return false end
    local delta=sub(point,fire.origin)
    local d=dot(delta,fire.axis)
    if d<=0 or d>(fire.limit or sightRange) then return false end
    local offset=sub(delta,mul(fire.axis,d))
    -- Allow for arrow drop below the aim line, not extra lateral spread.
    if fire.kind~="balle" and d>30 and offset.z<0 then
        offset.z=math.min(0,offset.z+math.min(4,(d-30)*.035))
    end
    return length(offset)<=1.2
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

-- One bounded query per release if the ray missed a living collider.
-- Keep only aligned live IDs and copied positions for the ordinary poll.
local function watchDistant(hero,fire)
    local reach=fire.limit or sightRange
    if fire.id or not fire.axis or not fire.origin or reach<=30 then return end
    local middle=add(fire.origin,mul(fire.axis,reach*.5))
    local count=0
    local function collect(fn,class)
        if not fn then return false end
        local ok,list
        if class then ok,list=pcall(fn,middle,reach*.5+2,class)
        else ok,list=pcall(fn,middle,reach*.5+2) end
        if not ok or type(list)~="table" then return false end
        for _,e in pairs(list) do
            if count>=8 then break end
            if e.id~=hero.id and not excluded(e) and not fire.targets[e.id] then
                local point=alignedPoint(fire,e.id)
                if point and length(sub(point,fire.origin))>30 and life(e)=="live" and not bodyKind(e) then
                    fire.targets[e.id]=point
                    count=count+1
                end
            end
        end
        return true
    end
    if collect(System.GetEntitiesInSphereByClass,"NPC") then
        collect(System.GetEntitiesInSphereByClass,"NPC_Female")
    end
    -- A valid class query can still miss a specialised human subclass.
    if count==0 then collect(System.GetEntitiesInSphere) end
end

local function fired(ctx,hero,kind,now,confirmed)
    if cfg.projectile==0 or cfg.contact==0 or cfg.actif==0 or ctx.pickup or carrying(hero) then return end
    if not confirmed and ctx.lastRelease and now-ctx.lastRelease<.25 then return end
    local dir=nonzero(cameraVector(System.GetViewCameraDir)) or nonzero(optional(hero,"GetDirectionVector",1))
    local fire={at=now,kind=kind or "projectile",origin=playerPoint(hero),
        axis=dir and unit(dir),confirmed=confirmed,targets={}}
    sightLine(hero,fire)
    watchDistant(hero,fire)
    local releases=ctx.releases
    if #releases>=3 then table.remove(releases,1) end
    releases[#releases+1]=fire
    ctx.lastRelease=now
    fire.note="Depart | "..fire.kind.." | "..(confirmed and "OnShoot" or "munition -1")
    shotNote(ctx,fire.note,false)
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

-- Keep separate release origins for arrows still in flight. An exact
-- ray target takes precedence over a less specific sight-line match.
local function matchingRelease(ctx,id,point,now)
    local best,rank
    for i,fire in ipairs(ctx.releases) do
        if now>=fire.at and now-fire.at<=flightTime then
            local score=fire.id==id and 3 or fire.targets[id] and 2 or onLine(fire,id,point) and 1
            if score and (not rank or score>rank) then best,rank=i,score end
        end
    end
    if best then return table.remove(ctx.releases,best) end
end

-- A second release aimed at the same live NPC cannot claim that death
-- once the first hit has been resolved. A later real OnHit still works.
local function retireTarget(ctx,id)
    for i=#ctx.releases,1,-1 do
        local fire=ctx.releases[i]
        if fire.id==id then table.remove(ctx.releases,i)
        else fire.targets[id]=nil end
    end
end

local function projectileVelocity(hit)
    local projectile=type(hit.projectile)=="table" and hit.projectile
    local id=validHandle(hit.projectileId) or (projectile and validHandle(projectile.id))
    local v=projectile and nonzero(optional(projectile,"GetVelocity"))
    if not v and id then
        local ok,e=pcall(System.GetEntity,id)
        if ok and e and e.id==id and not e.actor then v=nonzero(optional(e,"GetVelocity")) end
    end
    if v and length(v)>=1 then return v end
end

local function armShot(ctx,id,now,kind,dir,point,origin,source,wasLive)
    local native=dir~=nil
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
    ctx.shots[id]={at=now,direction=unit(dir),shot=kind,source=source,wasLive=not not wasLive,native=native,origin=origin}
    shotNote(ctx,"Tir detecte | "..kind.." | "..source,false)
end

local function recordShot(ctx,hero,hit,shooter,id,pos,now,source)
    if id==hero.id or ctx.pickup then return end
    local name=type(hit.type)=="string" and hit.type:lower()
    local body=System.GetEntity(id)
    local point=nonzero(pos) or nonzero(hit.position) or nonzero(hit.hitPos)
    local fire=matchingRelease(ctx,id,point or bodyPoint(body),now)
    if name=="melee" or (shooter and shooter~=hero.id) then
        ctx.shots[id]=nil
        retireTarget(ctx,id)
        return
    end
    local pending=ctx.flights[id]
    if not pending or not pending.shot or not pending.due then pending=nil end
    if not shooter and not fire and not pending then return end
    local kind=shotTypes[name]
    if not kind and (validHandle(hit.projectileId) or
        (type(hit.projectile)=="table" and validHandle(hit.projectile.id))) then kind="projectile" end
    local origin=(pending and pending.releaseOrigin) or (fire and fire.origin) or playerPoint(hero)
    if fire then kind=kind or fire.kind end
    if not kind then
        local target=point or bodyPoint(body)
        if not target or not origin or length(sub(target,origin))<=2.5 then return end
        kind=heldRanged(hero)
    end
    if not kind then return end
    if cfg.projectile==0 then return true end

    local impact=point or (fire and fire.point)
    local line=origin and impact and nonzero(sub(impact,origin))
    -- Some callbacks describe a deflection. Reject a direction pointing
    -- back to the shooter or almost perpendicular to a distant impact.
    local function plausible(raw)
        local v=nonzero(raw)
        if v and (not line or length(line)<5 or dot(unit(v),unit(line))>.35) then return v end
    end
    local dir=plausible(hit.dir) or plausible(hit.direction) or plausible(hit.velocity)
    if not dir then
        dir=plausible(projectileVelocity(hit))
        if dir then source=source.." vitesse projectile" end
    end
    if not dir and not point then
        point=impact or bodyPoint(body)
        source=source.." corps estime"
    end
    if ctx.cooldown[id] then
        if pending and pending.estimated and (dir or line) then
            aimShot(pending,unit(dir or line))
            pending.shot,pending.estimated=kind,false
            pending.source=source..(dir and " direction jeu" or " 2 points")
        end
        return true
    end
    local previous=ctx.shots[id]
    if not previous or (dir and not previous.native) then
        local wasLive=(previous and previous.wasLive) or (fire and fire.targets[id])
            or (body and life(body)=="live" and not bodyKind(body))
        armShot(ctx,id,now,kind,dir,point,origin,source,wasLive)
    end
    ctx.lastRelease=now
    return true
end

local function inferShot(ctx,fire,now)
    local age=now-fire.at
    if age<0 or age>flightTime then
        if ctx.lastShot==fire.note and fire==ctx.releases[#ctx.releases] then
            shotNote(ctx,"Depart | aucun impact confirme",false)
        end
        return true
    end
    if age<math.min(.10,cfg.delai/1000) then return end
    local id,point
    local function consider(candidate,pos)
        if ctx.cooldown[candidate] or ctx.shots[candidate] then return end
        local body=System.GetEntity(candidate)
        if not body or body.id~=candidate or not bodyKind(body) then return end
        local state=life(body)
        if state~="dead" and state~="zero" then return end
        if id and id~=candidate then return true end
        id,point=candidate,pos
    end
    -- A ray by itself cannot hit a corpse. Require a live-to-dead change
    -- or the game's actual damage event before applying any force.
    for candidate,pos in pairs(fire.targets) do
        if consider(candidate,pos~=true and pos or bodyPoint(System.GetEntity(candidate))) then return true end
    end
    if not fire.id then
        for candidate,at in pairs(ctx.falls) do
            if at>=fire.at-(fire.confirmed and 0 or .15) and not fire.targets[candidate] then
                local match=alignedPoint(fire,candidate)
                if match and consider(candidate,match) then return true end
            end
        end
    end
    if not id then return end
    armShot(ctx,id,now,fire.kind,nil,point,fire.origin,
        fire.confirmed and "OnShoot estime" or "munition estimee",true)
    if ctx.shots[id] then ctx.shots[id].estimated=true end
    return true
end

local function processShots(ctx,hero,now)
    if cfg.projectile==0 then return end
    sampleAmmo(ctx,hero,now)
    for i=#ctx.releases,1,-1 do
        if inferShot(ctx,ctx.releases[i],now) then table.remove(ctx.releases,i) end
    end
    for id,c in pairs(ctx.shots) do
        if ctx.cooldown[id] or now<c.at or now-c.at>.45 then
            if now-c.at>.45 then shotNote(ctx,"Tir | aucune ragdoll | "..c.shot,false) end
            ctx.shots[id]=nil
        else
            local body=System.GetEntity(id)
            if body and body.id==id and bodyKind(body) then
                ctx.shots[id]=nil
                ctx.count=ctx.count+1
                retireTarget(ctx,id)
                local state=life(body)
                c.fatal=c.wasLive and (state=="dead" or state=="zero")
                queueProjection(ctx,body,c,now)
            end
        end
    end
end

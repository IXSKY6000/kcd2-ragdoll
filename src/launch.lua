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

-- Scale all three components by the same positive factor. At x10
-- retain the old launch speed (~6 m/s) along the measured sphere path.
local function launchVelocity(c)
    local gain=(cfg.force-2)/8
    if cfg.force<10 then gain=gain*clamp(c.speed/1.2,.15,1) end
    return mul(unit(c.velocity),6*gain)
end

local function centerImpulse(body,v)
    local mass=optional(body,"GetMass")
    if type(mass)~="number" or not (mass>=25 and mass<=150) then mass=80 end
    -- A zero point asks CryEngine for an impulse without a lever arm.
    return request(body,"AddImpulse",-1,zero,unit(v),mass*length(v))
end

local function propel(body,v,stage)
    if stage==1 and request(body,"SetVelocity",v) then return "SetVelocity" end
    if stage<=2 and request(body,"SetVelocityEx",v,zero) then return "SetVelocityEx" end
    if stage==2 and request(body,"SetVelocity",v) then return "SetVelocity" end
    if centerImpulse(body,v) then return "impulsion centrale" end
end

local function launch(ctx,body,c,now)
    local v=launchVelocity(c)
    local pos=vector(optional(body,"GetCenterOfMassPos"))
    local field=pos and "GetCenterOfMassPos" or "GetWorldPos"
    pos=pos or vector(optional(body,field))
    local method=propel(body,v,1)
    if not method then return end
    c.motion=string.format("%s %.1f m/s",method,length(v))
    ctx.flights[body.id]={at=now,v=v,origin=pos,field=field,class=body.class,
        force=cfg.force,stage=method=="impulsion centrale" and 3 or 1}
    return true
end

-- Freeze the contact vector before the 0.3 delay. The holder may
-- reverse direction, stop or disappear before the ragdoll is ready.
local function project(body,v)
    if request(body,"SetVelocity",v) then return "SetVelocity" end
    if request(body,"AddImpulse",-1,zero,unit(v),240) then return "AddImpulse" end
    return "indisponible"
end

local function queueProjection(ctx,body,c,now)
    local start=ctx.falls[body.id] or now
    -- A shot uses a unit direction, never the incoming speed or range.
    local power=c.shot and cfg.projectile or cfg.force
    local velocity=c.shot and mul(c.direction,1.2*power) or launchVelocity(c)
    ctx.flights[body.id]={at=now,due=start+.15,v=velocity,
        class=body.class,force=power,index=c.index,shot=c.shot,estimated=c.estimated,source=c.source,stage=3}
    ctx.cooldown[body.id]=now+.55
end

-- Some bindings return nil even if physics was not ready. Check actual
-- movement over several ticks before a bounded fallback, never stack launches.
local function followLaunch(ctx,id,s,now)
    local age=now-s.at
    local power=s.shot and cfg.projectile or cfg.force
    if age<0 or age>1.8 or power~=s.force then return false end
    if not s.due and s.stage==3 and age<1.25 then return true end
    local body=System.GetEntity(id)
    if not body or body.id~=id or body.class~=s.class or not bodyKind(body) then return false end
    if s.due then
        if age>.35 then return false end
        if now<s.due then return true end
        s.due=nil
        s.at=now
        s.origin=vector(optional(body,"GetCenterOfMassPos"))
        s.field=s.origin and "GetCenterOfMassPos" or "GetWorldPos"
        s.origin=s.origin or vector(optional(body,s.field))
        request(body,"AwakePhysics",1)
        local method
        if s.shot then
            method=propel(body,s.v,1) or "indisponible"
            -- Only retry if the launch failed to move the body along the
            -- requested axis. Falling under gravity alone is not success.
            if method=="SetVelocity" or method=="SetVelocityEx" then s.stage=1 end
            ctx.lastPush=string.format("Tir x%g | %s | %s | %s | %.1f m/s",
                s.force,s.shot,s.source,method,length(s.v))
            ctx.lastShot=ctx.lastPush
        else
            method=project(body,s.v)
            ctx.lastPush=string.format("Vecteur 3D | boule %d | %s | %s | (%.2f,%.2f,%.2f)",
                s.index+1,s.source,method,s.v.x,s.v.y,s.v.z)
        end
        ctx.report(ctx.lastPush,true)
        if method=="indisponible" then return false end
        ctx.pushes=ctx.pushes+1
        return true
    end
    local pos=s.origin and vector(optional(body,s.field))
    local delta=pos and sub(pos,s.origin)
    local dist=delta and length(delta)
    if age>=1.25 then
        if dist and dist<30 then
            local horizontal=math.sqrt(delta.x*delta.x+delta.y*delta.y)
            ctx.report(string.format("%sDeplacement horizontal %.2f m | dz %.2f m | x%g",s.shot and "Tir | " or "",horizontal,delta.z,s.force),true)
        else
            ctx.report("Deplacement non mesurable",false)
        end
        return false
    end
    local current=vector(optional(body,"GetVelocity"))
    local goal=length(s.v)
    -- The game may reset a velocity in the first few frames of a fall.
    local travel,speed=dist,current and length(current)
    if s.shot then
        local axis=unit(s.v)
        travel=delta and dot(delta,axis)
        speed=current and dot(current,axis)
    end
    if (travel and travel>math.min(.10,goal*.05)) or (age>=.10 and speed and speed>goal*.25) then
        s.stage=3
        return true
    end
    if age>.30 or (not current and not dist) then s.stage=3 return true end
    if (s.stage==1 and age>=.15) or (s.stage==2 and age>=.23) then
        s.stage=s.stage+1
        request(body,"AwakePhysics",1)
        local method=propel(body,s.v,s.stage)
        if method=="impulsion centrale" or not method then s.stage=3 end
        ctx.report("Relais projection | "..(method or "indisponible"),false)
    end
    return true
end

local function followLaunches(ctx,now)
    for id,s in pairs(ctx.flights) do
        local ok,keep=pcall(followLaunch,ctx,id,s,now)
        if not ok then ctx.warn("suivi projection",keep) end
        if not ok or not keep then ctx.flights[id]=nil end
    end
    for id,t in pairs(ctx.falls) do
        if now-t>.35 then ctx.falls[id]=nil end
    end
end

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

-- At high gain the local reaction is paired with the whole-body motion
-- used by the original TEST. Never apply this to props in fed_tout.
local function flat(v)
    return vec(v.x,v.y,0)
end

local function launchVelocity(owner,c,fresh)
    local horizontal=flat(c.velocity)
    if length(horizontal)<c.speed*.15 then
        -- A nearly vertical stroke needs a horizontal direction to travel.
        local from=vector(optional(owner,"GetWorldPos"))
        horizontal=from and flat(sub(c.point,from)) or zero
        if length(horizontal)<.05 then
            horizontal=flat(vector(optional(owner,"GetDirectionVector")) or zero)
        end
    end
    if length(horizontal)<.001 then return end
    local strength=(cfg.force-2)/8*clamp(c.speed/1.2,.15,1)
    local speed,lift=6.1,2.65
    if fresh then speed,lift=5.55,2.1 end
    local v=mul(unit(horizontal),speed*strength)
    v.z=lift*strength
    return v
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

local function launch(ctx,body,owner,c,now)
    local fresh=ctx.falls[body.id] and now-ctx.falls[body.id]<.35
    local v=launchVelocity(owner,c,fresh)
    if not v then return end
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

-- Unchanged motion from 0.3.0 TEST (2fe50f1). The contacting sphere
-- supplies the lateral unit vector in place of the character's right axis.
local function testMotion(e,s)
    local v=add(mul(s.right,2.4),vec(0,0,5.5))
    if request(e,"SetVelocity",v) then return "SetVelocity" end
    if request(e,"AddImpulse",-1,zero,unit(v),240) then return "AddImpulse" end
    return "indisponible"
end

local function queueTest(ctx,body,c,now)
    local horizontal=flat(c.velocity)
    if length(horizontal)<.01 then
        local front=vector(optional(body,"GetDirectionVector")) or vec(0,1,0)
        horizontal=vec(front.y,-front.x,0)
    end
    local start=ctx.falls[body.id] or now
    ctx.flights[body.id]={at=now,due=start+.15,right=unit(horizontal,vec(1,0,0)),
        class=body.class,force=10,index=c.index,source=c.source,stage=3}
    ctx.cooldown[body.id]=now+.55
end

-- Some bindings return nil even if physics was not ready. Check actual
-- movement over several ticks before a bounded fallback, never stack launches.
local function followLaunch(ctx,id,s,now)
    local age=now-s.at
    if age<0 or age>1.8 or cfg.force~=s.force then return false end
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
        local method=testMotion(body,s)
        ctx.lastPush=string.format("TEST 0.3 | boule %d | %s | %s",s.index+1,s.source,method)
        ctx.report(ctx.lastPush,true)
        if method=="indisponible" then return false end
        ctx.pushes=ctx.pushes+1
        return true
    end
    local pos=s.origin and vector(optional(body,s.field))
    local dist=pos and length(flat(sub(pos,s.origin)))
    if age>=1.25 then
        if dist and dist<30 then
            ctx.report(string.format("Deplacement horizontal %.2f m | x%g",dist,s.force),true)
        else
            ctx.report("Deplacement non mesurable",false)
        end
        return false
    end
    local current=vector(optional(body,"GetVelocity"))
    local goal=length(flat(s.v))
    -- The game may reset a velocity in the first few frames of a fall.
    if (dist and dist>math.min(.10,goal*.05)) or (age>=.10 and current and length(flat(current))>goal*.25) then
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

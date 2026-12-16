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
    local v=mul(unit(c.velocity),6*gain)
    -- World Z only, after normalizing and scaling the measured motion.
    -- Freeze the extra speed with the contact, including delayed launches.
    v.z=v.z+cfg.levee
    return v
end

local function centerImpulse(body,v)
    local mass=optional(body,"GetMass")
    if type(mass)~="number" or not (mass>=25 and mass<=150) then mass=80 end
    -- A zero point asks CryEngine for an impulse without a lever arm.
    return request(body,"AddImpulse",-1,zero,unit(v),mass*length(v))
end

-- Local-only melee (up to x2) has no launch vector to adjust. Keep
-- existing drift and apply the vertical change before the local impulse.
local function liftBody(body)
    local current=vector(optional(body,"GetVelocity"))
    local up=vec(0,0,cfg.levee)
    if current then
        local v=add(current,up)
        if request(body,"SetVelocity",v) or request(body,"SetVelocityEx",v,zero) then return true end
    end
    return centerImpulse(body,up)
end

local function propel(body,v,stage)
    if stage==1 and request(body,"SetVelocity",v) then return "SetVelocity" end
    if stage<=2 and request(body,"SetVelocityEx",v,zero) then return "SetVelocityEx" end
    if stage==2 and request(body,"SetVelocity",v) then return "SetVelocity" end
    if centerImpulse(body,v) then return "impulsion centrale" end
end

local function launch(ctx,body,c,now)
    local v=launchVelocity(c)
    if cfg.levee>0 and length(v)<=1e-5 then return end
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

-- Use joint IDs reported by the skeleton, never the hit part. Keep a
-- sample of the upper and lower body so motion of the chest alone cannot
-- be mistaken for a successful whole-body translation.
local function shotRig(body)
    if not body.GetBoneNameFromTable or not body.GetBonePos then return end
    local rig={weight=0,legs=0}
    local seen={}
    for i=0,255 do
        local name=optional(body,"GetBoneNameFromTable",i)
        if type(name)~="string" or name=="" then break end
        local key=name:lower():gsub("^.*[:|/]",""):gsub("[^a-z0-9]",""):gsub("^bip%d*","")
        key=key:gsub("^left","l"):gsub("^right","r")
        local region,weight,lower
        if key=="hips" or key=="pelvis" then region,weight="hips",22
        elseif key=="chest" or key=="spine2" then region,weight="chest",30
        elseif key:match("^[lr]thigh$") or key:match("^[lr]upleg$") then region,weight,lower=key,12,true
        elseif key:match("^[lr]calf$") or key:match("^[lr]leg$") then region,weight,lower=key,6,true
        elseif key:match("^[lr]upperarm$") or key:match("^[lr]arm$") then region,weight=key,6 end
        if region and not seen[region] then
            local pos=vector(optional(body,"GetBonePos",name))
            if pos and length(pos)>1e-5 then
                seen[region]=true
                rig[#rig+1]={id=i,name=name,pos=pos,weight=weight,lower=lower}
                if lower then rig.legs=rig.legs+1 end
                rig.weight=rig.weight+weight
            end
        end
    end
    if seen.hips and seen.chest and rig.legs>=2 then return rig end
end

-- If only some joints responded, spend just the stalled joints' share.
-- No point argument means no additional lever arm on the selected part.
local function spreadShot(body,s,stalled)
    local mass=optional(body,"GetMass")
    if type(mass)~="number" or not (mass>=25 and mass<=150) then mass=80 end
    local budget=mass*length(s.v)/s.rig.weight
    local count=0
    for _,joint in ipairs(s.rig) do
        if not stalled or joint.stalled then
            if request(body,"AddImpulse",joint.id,zero,unit(s.v),math.min(35,budget*joint.weight)) then
                count=count+1
            end
        end
    end
    if count>0 then return "repartition "..count.." zones" end
end

local function partialShot(body,s,axis)
    local upper,lower=0,0
    local threshold=math.min(.045,length(s.v)*.02)
    for _,joint in ipairs(s.rig) do
        local point=vector(optional(body,"GetBonePos",joint.name))
        local progress=point and dot(sub(point,joint.pos),axis)
        joint.stalled=progress and progress<threshold
        if progress and joint.lower then lower=math.max(lower,progress)
        elseif progress then upper=math.max(upper,progress) end
    end
    return (upper>=threshold and lower<threshold) or (lower>=threshold and upper<threshold)
end

local function pushShot(body,s,stage)
    -- Set a single translation for the entire articulated entity, with
    -- no spin around the impact point. Keep melee's launch path separate.
    if stage==1 and request(body,"SetVelocityEx",s.v,zero) then return "SetVelocityEx" end
    if stage<=2 and request(body,"SetVelocity",s.v) then return "SetVelocity" end
    if s.rig then return spreadShot(body,s,false) end
    if centerImpulse(body,s.v) then return "impulsion centrale" end
end

-- Freeze the contact vector before the 0.3 delay. The holder may
-- reverse direction, stop or disappear before the ragdoll is ready.
local function project(body,v,lift)
    if request(body,"SetVelocity",v) then return "SetVelocity" end
    -- At x10 the original 6 m/s maps to 240 Ns. Scale the resultant
    -- impulse so adding lift never reduces its horizontal component.
    local magnitude=lift>0 and 40*length(v) or 240
    if request(body,"AddImpulse",-1,zero,unit(v),magnitude) then return "AddImpulse" end
    return "indisponible"
end

local function queueProjection(ctx,body,c,now)
    local start=ctx.falls[body.id] or now
    -- A shot uses a unit direction, never the incoming speed or range.
    local power=c.shot and cfg.projectile or cfg.force
    local velocity=c.shot and mul(c.direction,1.2*power) or launchVelocity(c)
    ctx.flights[body.id]={at=now,due=start+.15,v=velocity,
        class=body.class,force=power,lift=c.shot and 0 or cfg.levee,index=c.index,shot=c.shot,estimated=c.estimated,source=c.source,stage=3}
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
            s.rig=shotRig(body)
            method=pushShot(body,s,1) or "indisponible"
            -- Only retry if the launch failed to move the body along the
            -- requested axis. Falling under gravity alone is not success.
            if method=="SetVelocityEx" then s.stage=1
            elseif method=="SetVelocity" then s.stage=2 end
            ctx.lastPush=string.format("Tir x%g | %s | %s | corps entier | %s | %.1f m/s",
                s.force,s.shot,s.source,method,length(s.v))
            ctx.lastShot=ctx.lastPush
        else
            method=project(body,s.v,s.lift)
            ctx.lastPush=string.format("Vecteur 3D | boule %d | %s | %s | (%.2f,%.2f,%.2f)",
                s.index+1,s.source,method,s.v.x,s.v.y,s.v.z)
            if s.lift>0 then ctx.lastPush=ctx.lastPush.." | levee +"..s.lift.." m/s" end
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
        if s.rig and not s.rigChecked then
            if age<.10 then return true end
            s.rigChecked=true
            if partialShot(body,s,axis) then
                local method=spreadShot(body,s,true)
                if method then
                    s.stage=3
                    ctx.lastShot=ctx.lastPush.." | "..method
                    ctx.report("Tir | "..method,false)
                    return true
                end
            end
        end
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
        local method
        if s.shot then method=pushShot(body,s,s.stage)
        else method=propel(body,s.v,s.stage) end
        if method~="SetVelocity" and method~="SetVelocityEx" then s.stage=3 end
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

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

-- Only a newly observed death can receive lift. A saved corpse and an
-- already sleeping body still respond to actual physical contacts.
local function recentFall(ctx,id,now)
    local at=ctx.falls[id]
    if at and now>=at and now-at<=.25 then return at end
end

local function groundLimit(v,grounded)
    if grounded then v.z=math.min(0,v.z) end
    return v
end

-- Blend the assisted Z speed back to the original one from about
-- 12 to 53 degrees below horizontal. Use the incoming unit vector so
-- the angle is independent of weapon speed and the force multiplier.
local function liftBlend(direction,level)
    if level==0 or direction.z<=-.8+1e-6 then return 0 end
    if direction.z>=-.2-1e-6 then return 1 end
    local t=(direction.z+.8)/.6
    return t*t*(3-2*t)
end

local function withLift(v,level,blend)
    if blend>0 and v.z<level then v.z=v.z+(level-v.z)*blend end
    return v
end

local function liftLabel(level,blend)
    if level==0 then return "" end
    if blend>=1 then return " | levee "..level.." m/s" end
    return string.format(" | levee %.0f%%",blend*100)
end

local function launchVelocity(c,blend,grounded,power,lift)
    local gain=(power-2)/8
    if power<10 then gain=gain*clamp(c.speed/1.2,.15,1) end
    return groundLimit(withLift(mul(unit(c.velocity),6*gain),lift,blend),grounded)
end

local function aimShot(s,direction)
    s.blend=liftBlend(direction,s.lift)
    s.v=groundLimit(withLift(mul(direction,1.2*s.force),s.lift,s.blend),s.grounded)
end

local function centerImpulse(body,v)
    local mass=optional(body,"GetMass")
    if type(mass)~="number" or not (mass>=25 and mass<=150) then mass=80 end
    -- A zero point asks CryEngine for an impulse without a lever arm.
    return request(body,"AddImpulse",-1,zero,unit(v),mass*length(v))
end

-- Capture before calling the physics binding. World positions may stay
-- fixed on an articulated character even while its pelvis is moving.
local function beginMotion(body,s,now)
    s.at=now
    s.origin=vector(optional(body,"GetCenterOfMassPos"))
    s.field=s.origin and "GetCenterOfMassPos" or "GetWorldPos"
    s.origin=s.origin or vector(optional(body,s.field))
    if s.shot or s.field=="GetWorldPos" then
        for _,name in ipairs({"Hips","Bip01 Pelvis","Pelvis"}) do
            local p=vector(optional(body,"GetBonePos",name))
            if p and length(p)>1e-5 then
                s.hip,s.hipOrigin=name,p
                break
            end
        end
    end
    local xy=vec(s.v.x,s.v.y,0)
    s.speed=length(xy)
    s.axis=unit(xy)
    s.forward=s.speed<.01
    s.vertical=s.grounded or math.abs(s.v.z)<.01
    s.peak,s.advance=0,0
end

local function propel(body,v)
    if request(body,"SetVelocity",v) then return "SetVelocity" end
    if request(body,"SetVelocityEx",v,zero) then return "SetVelocityEx" end
    if centerImpulse(body,v) then return "impulsion centrale" end
end

local function launch(ctx,body,c,now)
    local power=meleeForce(c.fist)
    local low=power<=2
    local v=low and vec(0,0,c.lift*c.blend) or launchVelocity(c,c.blend,c.grounded,power,c.lift)
    if length(v)<1e-5 then return end
    -- Local-only gains keep lateral drift. If the blended speed is
    -- still downward, there is no upward component to retry.
    local target=low and vector(optional(body,"GetVelocity"))
    if target then
        withLift(target,c.lift,c.blend)
        v.z=clamp(target.z,0,v.z)
    end
    local s={v=v,class=body.class,force=power,fist=c.fist,grounded=c.grounded}
    beginMotion(body,s,now)
    local method
    if low then
        if target and request(body,"SetVelocity",target) then method="SetVelocity"
        elseif target and request(body,"SetVelocityEx",target,zero) then method="SetVelocityEx"
        elseif v.z>1e-5 and centerImpulse(body,v) then method="impulsion centrale" end
    else
        method=propel(body,v)
    end
    if not method then return end
    c.motion=string.format("%s %.1f m/s",method,length(v))
    s.stage=method=="impulsion centrale" and 3 or 1
    ctx.flights[body.id]=s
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
local function spreadShot(body,s,stalled,v)
    local mass=optional(body,"GetMass")
    if type(mass)~="number" or not (mass>=25 and mass<=150) then mass=80 end
    local budget=mass*length(v)/s.rig.weight
    local count=0
    for _,joint in ipairs(s.rig) do
        if not stalled or joint.stalled then
            if request(body,"AddImpulse",joint.id,zero,unit(v),math.min(35,budget*joint.weight)) then
                count=count+1
            end
        end
    end
    if count>0 then return "repartition "..count.." zones" end
end

local function partialShot(body,s,axis)
    local upper,lower=0,0
    local threshold=math.min(.045,dot(s.v,axis)*.02)
    for _,joint in ipairs(s.rig) do
        local point=vector(optional(body,"GetBonePos",joint.name))
        local progress=point and dot(sub(point,joint.pos),axis)
        joint.stalled=progress and progress<threshold
        if progress and joint.lower then lower=math.max(lower,progress)
        elseif progress then upper=math.max(upper,progress) end
    end
    return (upper>=threshold and lower<threshold) or (lower>=threshold and upper<threshold)
end

local function pushShot(body,s)
    local v=s.v
    -- Set a single translation for the entire articulated entity, with
    -- no spin around the impact point. Keep melee's launch path separate.
    if request(body,"SetVelocityEx",v,zero) then return "SetVelocityEx" end
    if request(body,"SetVelocity",v) then return "SetVelocity" end
    if s.rig then
        local method=spreadShot(body,s,false,v)
        if method then return method end
    end
    if centerImpulse(body,v) then return "impulsion centrale" end
end

-- Keep the original x10 fallback from version 0.3. The holder may
-- reverse direction, stop or disappear before the ragdoll is ready.
local function project(body,v)
    if request(body,"SetVelocity",v) then return "SetVelocity" end
    -- At x10 the original 6 m/s maps to 240 Ns. Scale the resultant
    -- impulse so adding lift never reduces its horizontal component.
    local magnitude=40*length(v)
    if request(body,"AddImpulse",-1,zero,unit(v),magnitude) then return "AddImpulse" end
    return "indisponible"
end

local function queueProjection(ctx,body,c,now)
    local id=body.id
    local start=recentFall(ctx,id,now)
    local fatal=start or c.fatal
    local delay=start and ctx.delays[id] or cfg.delai
    local due=(start or now)+delay/1000
    local power=c.shot and cfg.projectile or meleeForce(c.fist)
    local lift=c.shot and cfg.levee_projectile or meleeLift(c.fist)
    local s={at=now,due=due,class=body.class,force=power,lift=fatal and lift or 0,
        delay=delay,grounded=not fatal,releaseOrigin=c.origin,index=c.index,fist=c.fist,shot=c.shot,
        estimated=c.estimated or (c.shot and not c.native),source=c.source,stage=3}
    if c.shot then
        aimShot(s,c.direction)
    elseif power<=2 then
        s.localLift=c
    else
        s.blend=liftBlend(unit(c.velocity),s.lift)
        s.v=launchVelocity(c,s.blend,s.grounded,power,s.lift)
    end
    ctx.flights[id]=s
    ctx.cooldown[id]=math.max(now+.55,due+.35)
end

-- A fall, spin or sideways slide cannot validate a forward push. Track
-- each requested component separately, including when lift is disabled.
local function measureMotion(body,s,age)
    local pos=s.origin and vector(optional(body,s.field))
    local delta=pos and sub(pos,s.origin)
    local current=vector(optional(body,"GetVelocity"))
    local function sample(d)
        if not d or length(d)>30 then return end
        s.measurable=true
        s.peak=math.max(s.peak,d.z)
        s.advance=math.max(s.advance,dot(d,s.axis))
        if s.advance>math.min(.10,s.speed*.05) then s.forward=true end
        local z=math.abs(s.v.z)
        if d.z*s.v.z>z*math.min(.06,z*z*.025) then s.vertical=true end
    end
    sample(delta)
    if s.hip then
        local hip=vector(optional(body,"GetBonePos",s.hip))
        if hip and length(hip)>1e-5 then
            sample(sub(hip,s.hipOrigin))
            s.measuredHip=true
        end
    end
    -- Wait past the first frames: a binding can echo the requested speed
    -- before a profile switch clears it.
    if age>=.10 and current then
        -- A shot can echo the requested velocity on a motionless ragdoll.
        -- Require actual progress when both COM and pelvis are readable.
        if not (s.shot and s.measuredHip and delta and s.field=="GetCenterOfMassPos")
            and dot(current,s.axis)>s.speed*.25 then s.forward=true end
        if current.z*s.v.z>s.v.z*s.v.z*.25 then s.vertical=true end
    end
    return delta,current
end

local function retryMotion(body,s,current)
    -- Replace only the component that failed. In particular, never
    -- restart the upward arc if only the horizontal push was lost.
    local missing=vec(s.forward and 0 or s.v.x,s.forward and 0 or s.v.y,s.vertical and 0 or s.v.z)
    request(body,"AwakePhysics",1)
    if s.stage==1 and current then
        s.stage=2
        local v=vec(s.forward and current.x or s.v.x,s.forward and current.y or s.v.y,
                    s.vertical and current.z or s.v.z)
        if s.shot then
            if request(body,"SetVelocity",v) then return "SetVelocity" end
        elseif request(body,"SetVelocityEx",v,zero) then return "SetVelocityEx"
        elseif request(body,"SetVelocity",v) then return "SetVelocity" end
    end
    s.stage=3
    if s.shot and s.rig and not s.spread then
        local method=spreadShot(body,s,false,missing)
        if method then return method end
    end
    if centerImpulse(body,missing) then return "impulsion centrale" end
end

local function followLaunch(ctx,id,s,now)
    local age=now-s.at
    local power=s.shot and cfg.projectile or meleeForce(s.fist)
    if age<0 or age>1.8 or power~=s.force then return false end
    if not s.due and age>.65 and age<1.25 then return true end
    local body=System.GetEntity(id)
    -- Keep only the pending request across a missing entity frame. Recheck
    -- identity, class and eligibility before ever touching the body.
    if not body and s.shot and s.due and now<=s.due+.10 then return true end
    if not body or body.id~=id or body.class~=s.class or not bodyKind(body) then return false end
    if s.due then
        if now>s.due+.35 then return false end
        if now<s.due then return true end
        if age<.30 and profileOf(body.actor)=="alive" then return true end
        s.due=nil
        if s.localLift then
            local ok=launch(ctx,body,s.localLift,now)
            if ok then ctx.report("Levee | delai "..s.delay.." ms",false) end
            return ok
        end
        if length(s.v)<1e-5 then return false end
        request(body,"AwakePhysics",1)
        beginMotion(body,s,now)
        local method
        if s.shot then
            s.rig=shotRig(body)
            method=pushShot(body,s)
            ctx.lastPush=string.format("Tir x%g | %s | %s | corps entier | %s",
                s.force,s.shot,s.source,method or "indisponible")
        else
            if s.force==10 then method=project(body,s.v)
            else method=propel(body,s.v) end
            local sensor=s.fist or ("boule "..(s.index+1))
            ctx.lastPush=string.format("Vecteur 3D | %s | %s | %s | x%g",
                sensor,s.source,method or "indisponible",s.force)
        end
        if method=="SetVelocity" or method=="SetVelocityEx" then s.stage=1 end
        ctx.lastPush=ctx.lastPush..string.format(" | demande (%.2f,%.2f,%.2f) m/s",s.v.x,s.v.y,s.v.z)
        ctx.lastPush=ctx.lastPush..liftLabel(s.lift,s.blend)
            ..(s.grounded and " | au sol" or " | delai "..s.delay.." ms")
        if s.shot then
            s.summary=ctx.lastPush
            ctx.lastShot=s.summary
        end
        ctx.report(ctx.lastPush,true)
        if not method or method=="indisponible" then return false end
        ctx.pushes=ctx.pushes+1
        return true
    end
    local delta,current=measureMotion(body,s,age)
    if age>=1.25 then
        local info="Deplacement non mesurable"
        if delta and length(delta)<30 then
            local horizontal=math.sqrt(delta.x*delta.x+delta.y*delta.y)
            info=string.format("Deplacement horizontal %.2f m | dz %.2f m",horizontal,delta.z)
        end
        if s.measurable then
            if s.speed>=.01 then info=info..string.format(" | avance %.2f m",s.advance) end
            info=info..string.format(" | pic +%.2f m",s.peak)
            if s.shot and s.speed>=.1 and s.advance<.03 then
                info=info.." | avance faible (<3 cm)"
            end
        end
        info=(s.shot and "Tir | " or "")..info.." | x"..s.force
        if s.shot and ctx.lastShot==s.summary then ctx.lastShot=s.summary.." | "..info end
        ctx.report(info,true)
        return false
    end
    if s.stage==3 or age<.10 then return true end
    if age>.32 then s.stage=3 return true end
    if s.rig and not s.rigChecked then
        s.rigChecked=true
        if partialShot(body,s,s.speed>=.1 and s.axis or unit(s.v)) then
            -- If the body is already rising, correct only the horizontal
            -- lag of the stalled joints.
            local correction=s.v
            if s.vertical and s.speed>=.1 then correction=vec(s.v.x,s.v.y,0) end
            local method=spreadShot(body,s,true,correction)
            if method then
                s.spread=true
                local summary=s.summary.." | "..method
                if ctx.lastShot==s.summary then ctx.lastShot=summary end
                s.summary=summary
                ctx.report("Tir | "..method,false)
            end
        end
    end
    if s.forward and s.vertical then s.stage=3 return true end
    if not current and not delta and not s.measurable then return true end
    if (s.stage==1 and age>=.15) or (s.stage==2 and age>=s.retryAt) then
        s.retryAt=age+.10
        local method=retryMotion(body,s,current)
        local axes=(s.forward and "" or "XY")..(s.vertical and "" or "Z")
        ctx.report("Relais projection "..axes.." | "..(method or "indisponible"),false)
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
        if now-t>.35 then ctx.falls[id],ctx.delays[id]=nil,nil end
    end
end

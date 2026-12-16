-- Only the independent GeomEntity receives physics writes. No attachment
-- to the actor: CryPhysics can merge a child into its parent's rigid body.
local serial=0
local function cross(a,b)
    return vec(a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x)
end
local function limit(v,max)
    local n=length(v)
    return n>max and mul(v,max/n) or v
end

local function owned(p)
    local e=System.GetEntity(p.id)
    if e and e.id==p.id and e.class=="GeomEntity" and optional(e,"GetName")==p.name then return e end
end

local function removeProxy(state)
    local p=state.proxy
    if not p then return end
    state.proxy=nil
    local e=owned(p)
    if not e then return end -- ID recycled after a load
    request(e,"DestroyPhysics")
    pcall(System.RemoveEntity,p.id)
end

local function must(e,method,...)
    if not request(e,method,...) then error(method.." indisponible ou refuse",0) end
end

-- Keep the shape out of ray tests and out of the other body's own queries.
-- The rigid body may initiate a collision only during a checked overlap.
local function collisionGate(p,e,enabled)
    if p.enabled==enabled then return end
    must(e,"SetPhysicParams",PHYSICPARAM_PART_FLAGS,{
        flags_mask=65535,flags=0,flags_collider_mask=65535,
        flags_collider=enabled and (geom_colltype0+geom_colltype_player) or 0
    })
    p.enabled=enabled
end

local primitives={"objects/default/primitive_sphere.cgf","objects/default/primitive_box.cgf"}
local function loadPart(e,i,path)
    must(e,"LoadObject",i,path)
    if not yes(optional(e,"IsSlotGeometry",i)) then error("geometrie absente",0) end
end

local function createProxy(state,seg,now)
    if not (System.SpawnEntity and System.RemoveEntity and PE_RIGID
        and PHYSICPARAM_PART_FLAGS and PHYSICPARAM_COLLISION_CLASS and PHYSICPARAM_SIMULATION
        and geom_colltype0 and geom_colltype_player and collision_class_living and gcc_player_all
        and ENTITY_FLAG_NO_SAVE and ENTITY_FLAG_CLIENT_ONLY) then
        error("API physique incomplete",0)
    end
    local axis=sub(seg.b,seg.a)
    local span=length(axis)
    local center=mix(seg.a,seg.b,0.5)
    serial=serial+1
    local name=string.format("Fedhoria_%s_%d_%d",CODENAME,math.floor(now*1000),serial)
    local e=System.SpawnEntity({
        class="GeomEntity",name=name,position=center,orientation=unit(axis),
        flags=ENTITY_FLAG_NO_SAVE+ENTITY_FLAG_CLIENT_ONLY,
        properties={bSaved_by_game=false,Physics={bPhysicalize=false}}
    })
    if not e or not e.id or e.class~="GeomEntity" then error("creation GeomEntity impossible",0) end
    local p={id=e.id,name=name,identity=seg.identity,created=now,time=now,visible=cfg.visible,shape=state.shape or 1}
    state.proxy=p
    if optional(e,"GetName")~=name then
        pcall(System.RemoveEntity,e.id)
        error("nom GeomEntity invalide",0)
    end
    if not (e.SetVelocityEx and e.GetDirectionVector and e.GetVolume) then
        error("API de contact absente",0)
    end
    must(e,"SetFlags",ENTITY_FLAG_NO_SAVE,0)
    must(e,"SetDirectionVector",unit(axis))
    -- Measure the stock primitive before scaling. Load all slots in a single
    -- body so adjacent spheres cannot collide with one another.
    local path=primitives[p.shape]
    loadPart(e,0,path)
    local lo,hi=e:GetLocalBBox()
    lo,hi=vector(lo),vector(hi)
    if not lo or not hi then error("dimensions absentes",0) end
    local size=sub(hi,lo)
    local diameter=math.max(size.x,size.y,size.z)
    if diameter<0.01 or math.min(size.x,size.y,size.z)<diameter*0.85 then
        error("primitive introuvable ou invalide",0)
    end
    local radius=math.min(seg.radius,span*0.25)
    local scale=2*radius/diameter
    local offset=mul(mix(lo,hi,0.5),scale)
    local steps=math.ceil((span-2*radius)/(1.65*radius))
    p.parts=steps+1
    for i=0,steps do
        if i>0 then loadPart(e,i,path) end
        must(e,"SetSlotScale",i,scale)
        must(e,"SetSlotPos",i,sub(vec(0,(i/steps-0.5)*(span-2*radius),0),offset))
        must(e,"DrawSlot",i,cfg.visible)
    end
    must(e,"Physicalize",-1,PE_RIGID,{mass=3/p.parts,density=-1,
        flags=(pef_ignore_areas or 0)+(pef_never_affect_triggers or 0)})
    collisionGate(p,e,false)
    local ignore=collision_class_living+gcc_player_all+(gcc_player_type or 0)
        +(gcc_ai or 0)+(gcc_animal or 0)+(gcc_horse or 0)+(gcc_item or 0)
        +(collision_class_terrain or 0)+(gcc_rigid or 0)
    must(e,"SetPhysicParams",PHYSICPARAM_COLLISION_CLASS,
        {collisionClass=gcc_rigid or 0,collisionClassIgnore=ignore})
    must(e,"SetPhysicParams",PHYSICPARAM_SIMULATION,{
        gravity=zero,freefall_gravity=zero,mass=3,damping=1.5,freefall_damping=1.5,
        max_time_step=0.01,sleep_speed=0.01
    })
    return e
end

local function verifyShape(p,e,now)
    if p.ready then return true end
    local a,b=optional(e,"GetVolume",0),optional(e,"GetVolume",p.parts-1)
    if type(a)=="number" and a>0 and type(b)=="number" and b>0 then
        for i=1,p.parts-2 do
            local v=optional(e,"GetVolume",i)
            if type(v)~="number" or v<=0 then error("volume physique absent",0) end
        end
        p.ready=true
        return true
    end
    if now-p.created>=0.2 then error("volume physique absent",0) end
    return false
end

-- Normal motion stays velocity driven. If a rapid animation outruns the
-- proxy, disarm it before realigning the existing temporary GeomEntity.
local function follow(p,e,seg,dt)
    local pos=vector(optional(e,"GetWorldPos"))
    local axis=vector(optional(e,"GetDirectionVector",1))
    if not pos or not axis or length(axis)<0.1 then error("pose physique absente",0) end
    local delta=sub(mix(seg.a,seg.b,0.5),pos)
    local current,target=unit(axis),unit(sub(seg.b,seg.a))
    local angle=math.acos(clamp(dot(current,target),-1,1))
    local catchup=length(delta)>0.30 or angle>1.05 or dt>0.12
    if catchup then
        collisionGate(p,e,false)
        p.clearAt=nil
        must(e,"SetVelocityEx",zero,zero)
        must(e,"SetDirectionVector",target)
        if request(e,"SetPos",mix(seg.a,seg.b,0.5)) then return false end
        -- Without SetPos the center still follows at bounded speed.
        angle=0
    end
    local gain=math.min(1/math.max(dt,0.01),40*cfg.force)
    local velocity=limit(mul(delta,gain),3.2)
    local spin=mul(unit(cross(current,target)),math.min(9,angle*gain))
    if length(velocity)+length(spin)>0.01 then request(e,"AwakePhysics",1) end
    must(e,"SetVelocityEx",velocity,spin)
    return not catchup
end

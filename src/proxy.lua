-- One query-only GeomEntity per held object or fist. Its geometry stays out of
-- both directions of native collisions, including in diagnostic mode.
local serial=0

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

-- CheckCollisions supplies its own explicit type mask for the OTHER body.
local solid=0x0FFF-(geom_colltype_explosion or 4)
local function makePassive(e)
    must(e,"SetPhysicParams",PHYSICPARAM_PART_FLAGS,{
        flags_mask=0xFFFF,flags=0,flags_collider_mask=0xFFFF,flags_collider=0
    })
    -- geom_no_coll_response, separate to preserve bit precision in Lua.
    must(e,"SetPhysicParams",PHYSICPARAM_PART_FLAGS,{flags_mask=0x1000000,flags=0x1000000})
    must(e,"SetPhysicParams",PHYSICPARAM_COLLISION_CLASS,{
        collisionClassUNSET=-1,collisionClass=0,collisionClassIgnore=-1
    })
end

local primitives={"objects/default/primitive_sphere.cgf","objects/default/primitive_box.cgf"}
local function loadPart(e,i,path)
    must(e,"LoadObject",i,path)
    if not yes(optional(e,"IsSlotGeometry",i)) then error("geometrie absente",0) end
end

local function direction(seg)
    if seg.fist then return vec(0,1,0) end
    return unit(sub(seg.b,seg.a))
end

local function createProxy(state,seg,now)
    if not (System.SpawnEntity and System.RemoveEntity and PE_RIGID
        and PHYSICPARAM_PART_FLAGS and PHYSICPARAM_COLLISION_CLASS and PHYSICPARAM_SIMULATION
        and ENTITY_FLAG_NO_SAVE and ENTITY_FLAG_CLIENT_ONLY) then
        error("API physique incomplete",0)
    end
    local axis=direction(seg)
    local span=length(sub(seg.b,seg.a))
    local center=mix(seg.a,seg.b,0.5)
    serial=serial+1
    local name=string.format("Fedhoria_%s_%d_%d",CODENAME,math.floor(now*1000),serial)
    local e=System.SpawnEntity({
        class="GeomEntity",name=name,position=center,orientation=axis,
        flags=ENTITY_FLAG_NO_SAVE+ENTITY_FLAG_CLIENT_ONLY,
        properties={bSaved_by_game=false,Physics={bPhysicalize=false}}
    })
    if not e or not e.id or e.class~="GeomEntity" then error("creation GeomEntity impossible",0) end
    local p={id=e.id,name=name,identity=seg.identity,fist=seg.fist,created=now,time=now,visible=cfg.visible,shape=state.shape or 1}
    state.proxy=p
    if optional(e,"GetName")~=name then
        pcall(System.RemoveEntity,e.id)
        error("nom GeomEntity invalide",0)
    end
    if not (e.SetPos and e.GetDirectionVector and e.GetVolume) then
        error("API de contact absente",0)
    end
    must(e,"SetFlags",ENTITY_FLAG_NO_SAVE,0)
    must(e,"SetDirectionVector",axis)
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
    local radius=seg.fist and seg.radius or math.min(seg.radius,span*0.25)
    local scale=2*radius/diameter
    local offset=mul(mix(lo,hi,0.5),scale)
    local steps=seg.fist and 0 or math.ceil((span-2*radius)/(1.65*radius))
    p.parts,p.radius,p.offsets=steps+1,radius,{}
    p.latched={}
    for i=0,steps do
        if i>0 then loadPart(e,i,path) end
        must(e,"SetSlotScale",i,scale)
        p.offsets[i]=steps==0 and 0 or (i/steps-0.5)*(span-2*radius)
        must(e,"SetSlotPos",i,sub(vec(0,p.offsets[i],0),offset))
        must(e,"DrawSlot",i,cfg.visible)
    end
    must(e,"Physicalize",-1,PE_RIGID,{mass=3/p.parts,density=-1,
        flags=(pef_ignore_areas or 0)+(pef_never_affect_triggers or 0)})
    makePassive(e)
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

-- All slot pivots were offset at creation so their *centres* are exactly
-- on local Y. Read the actual world transform used by the query. This
-- includes angular motion even if the midpoint is completely stationary.
local function follow(p,e,seg)
    must(e,"SetDirectionVector",direction(seg))
    must(e,"SetPos",mix(seg.a,seg.b,0.5))
    local pos=vector(optional(e,"GetWorldPos"))
    local axis=vector(optional(e,"GetDirectionVector",1))
    if not pos or not axis or length(axis)<0.1 then error("pose physique absente",0) end
    axis=unit(axis)
    local centers={}
    for i=0,p.parts-1 do centers[i]=add(pos,mul(axis,p.offsets[i])) end
    return centers
end

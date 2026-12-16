-- World-space measurements. Copy engine vectors, which can be reused by Lua bindings.
local function vec(x,y,z) return {x=x, y=y, z=z} end
local zero=vec(0,0,0)
local function add(a,b) return vec(a.x+b.x,a.y+b.y,a.z+b.z) end
local function sub(a,b) return vec(a.x-b.x,a.y-b.y,a.z-b.z) end
local function mul(a,n) return vec(a.x*n,a.y*n,a.z*n) end
local function dot(a,b) return a.x*b.x+a.y*b.y+a.z*b.z end
local function length(a) return math.sqrt(dot(a,a)) end
local function unit(a, fallback)
    local n = length(a)
    if n > 1e-5 then return mul(a,1/n) end
    return fallback or zero
end
local function mix(a,b,t) return add(a,mul(sub(b,a),t)) end
local function clamp(n,a,b) return math.max(a,math.min(b,n)) end

local function vector(v)
    if type(v)=="table" and type(v.x)=="number" and type(v.y)=="number"
        and type(v.z)=="number" and dot(v,v)<1e12 then
        return vec(v.x,v.y,v.z)
    end
end

local function optional(obj, method, ...)
    if obj and obj[method] then
        local ok, value = pcall(obj[method],obj,...)
        if ok then return value end
    end
end

-- Slot/joint names from KCD II's attachment_slot table. Inventory WUIDs
-- are not entity IDs. Never pass them to System.GetEntity.
local slots={
    {hand=0,name="RightWeapon",joint="RightWeaponSlot",short="R"},
    {hand=1,name="LeftWeapon",joint="LeftWeaponSlot",short="L"}
}

local function jointName(e,slot)
    local name=optional(e,"GetAttachmentBone",0,slot.name)
    if type(name)=="string" and name~="" then return name end
    local fallback,gaps,enumerated=nil,0,false
    if not e.GetBoneNameFromTable then return slot.joint end
    for i=0,1023 do
        local joint=optional(e,"GetBoneNameFromTable",i)
        if type(joint)~="string" or joint=="" then
            gaps=gaps+1
            if gaps>=2 then break end
        else
            gaps,enumerated=0,true
            local key=joint:lower():gsub("[^a-z0-9]","")
            if key:find(slot.joint:lower(),1,true) then return joint end
            if key:match(slot.short:lower().."hand$") then fallback=joint end
        end
    end
    if not enumerated then return slot.joint end
    return fallback
end

-- Some render objects are exposed as entities with model-space bounds.
-- Only use one directly associated with the selected hand or attached near
-- the measured joint. No physicalization or changes to the attachment.
local function heldEntity(e,item,base)
    if type(item)=="table" and item.GetWorldPos and item.GetLocalBBox then return item end
    local count=optional(e,"GetChildCount")
    if type(count)~="number" or not base then return end
    for i=0,math.min(count,12)-1 do
        local child=optional(e,"GetChild",i)
        if type(child)=="table" and child.class=="PlayerWeapon" then
            local hidden=optional(child,"IsHidden")
            local origin=vector(optional(child,"GetWorldPos"))
            if hidden~=true and hidden~=1 and origin and length(sub(origin,base))<0.20 then return child end
        end
    end
end

local function modelSegment(child,base)
    if not child or not child.GetLocalBBox then return end
    local origin=vector(optional(child,"GetWorldPos"))
    if not origin or (base and length(sub(origin,base))>0.35) then return end
    local ok,lo,hi=pcall(child.GetLocalBBox,child)
    if not ok or not vector(lo) or not vector(hi) then return end
    local axis,span,extent,other=0,0,0,0
    for i,key in ipairs({"x","y","z"}) do
        local size=hi[key]-lo[key]
        if size>span then
            other,span,axis=span,size,i-1
            extent=math.abs(lo[key])>math.abs(hi[key]) and lo[key] or hi[key]
        else
            other=math.max(other,size)
        end
    end
    if span<0.20 or span>2.6 or span<1.6*other or math.abs(extent)>2.1 then return end
    local dir=vector(optional(child,"GetDirectionVector",axis))
    if not dir or length(dir)<0.1 then return end
    return origin,add(origin,mul(unit(dir),extent))
end

-- The model template runs along local Z. GetBoneDir alone returns local Y.
-- GetBoneLocal projects a world direction into the joint frame. Transposing
-- the three basis projections reconstructs any local axis in world space.
local basis={vec(1,0,0),vec(0,1,0),vec(0,0,1)}
local axes={"x","y","z"}
local function jointAxis(e,joint)
    if e.GetBoneLocal and cfg.axe~=2 then
        local x=vector(optional(e,"GetBoneLocal",joint,basis[1]))
        local y=vector(optional(e,"GetBoneLocal",joint,basis[2]))
        local z=vector(optional(e,"GetBoneLocal",joint,basis[3]))
        if x and y and z then
            local k=axes[cfg.axe]
            local dir=vec(x[k],y[k],z[k])
            if math.abs(length(dir)-1)<0.05 then return dir,k end
        end
    end
    return vector(optional(e,"GetBoneDir",joint)),"y"
end

local function heldSegment(e,root,slot,state,now)
    local item=optional(e.human,"GetItemInHand",slot.hand)
    local model=optional(e,"GetAttachmentCGF",0,slot.name)
    local equipped=item and item~=0 and item~="" and item~="0" and item~="00000000-0000-0000-0000-000000000000"
    if not equipped and not (type(model)=="string" and model~="") then
        -- A positive draw state alone can stand in for the main hand only
        -- on builds which expose no per-hand item accessor.
        if slot.hand~=0 or e.human.GetItemInHand then return nil,"main vide" end
    end
    local identity=item
    if type(item)=="table" then identity=item.id or item.guid or item.class or slot.name end
    local token=tostring(identity).."|"..tostring(model)
    if state.token~=token or (not state.joint and now>=(state.retry or 0)) then
        state.joint=jointName(e,slot)
        state.token,state.retry=token,now+1
        state.prev=nil
    end
    local joint=state.joint
    local base=joint and vector(optional(e,"GetBonePos",joint))
    if joint and not base then state.joint,state.retry=nil,now+0.5 end
    local child=heldEntity(e,item,base)
    local a,b=modelSegment(child,base)
    local source="modele"
    if not a then
        if not base then return nil,"position indisponible" end
        local dir,axis=jointAxis(e,joint)
        if not dir or length(dir)<0.1 then return nil,"direction indisponible" end
        a=base
        b=add(a,mul(unit(dir),cfg.longueur*(cfg.inverse==1 and -1 or 1)))
        source="estimation "..joint.." "..axis
    end
    if length(sub(a,root))>3 or length(sub(a,b))<0.12 then return nil,"pose invalide" end
    return {a=a,b=b,time=now,source=source,skip=child and child.id},source
end

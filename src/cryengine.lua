-- World-space measurements. Copy engine vectors, which can be reused by Lua bindings.
local function vec(x,y,z) return {x=x, y=y, z=z} end
local zero=vec(0,0,0)
local function yes(x) return x==true or x==1 end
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

-- FRAISE found that the two WeaponSlot joints coincide with the holsters.
-- A held model is a separate PickableItem. The WUID is not its entity ID.
local slots={"R","L"}
local wrists={"RightHand","LeftHand"}
local grace=0.20

local function validHandle(id)
    local kind=type(id)
    if kind~="userdata" and kind~="number" and kind~="string" then return nil end
    if kind=="number" and id<=0 then return nil end
    -- In KCD II 1.5.6 an empty hand returns a truthy userdata with 16 zeroes.
    local key=tostring(id):lower():gsub("^userdata:%s*",""):gsub("^0x",""):gsub("[%s{}%-]","")
    if key=="" or key:match("^0+$") or key=="(nil)" or key=="nil" or key=="null" then return nil end
    return id
end

local function handItem(e,hand)
    return validHandle(optional(e.human,"GetItemInHand",hand))
end

local function matches(obj,owner,id)
    if type(obj)~="table" or obj.class~="PickableItem" then return false end
    local item=obj.item or obj
    if optional(item,"GetId")~=id then return false end
    local holder=optional(item,"GetEntityHoldingInHand")
    if holder~=owner and (type(holder)~="table" or holder.id~=owner.id) then return false end
    return true
end

local function findHeld(owner,root,id,state,now)
    if state.itemId~=id then
        state.itemId,state.worldId,state.nextLookup,state.pose=id,nil,nil,nil
    end
    -- Cache only the scene ID. Recheck ownership and visibility every tick.
    if state.worldId then
        local obj=System.GetEntity(state.worldId)
        if matches(obj,owner,id) then return obj end
        if obj then state.pose=nil end -- Explicit mismatch overrides any grace period.
        state.worldId=nil
    end
    if state.nextLookup and now<state.nextLookup then return end
    state.nextLookup=now+0.1
    if not System.GetEntitiesInSphere then return end
    local ok,nearby=pcall(System.GetEntitiesInSphere,root,2.5)
    if not ok or type(nearby)~="table" then return end
    for _,obj in pairs(nearby) do
        if matches(obj,owner,id) then
            state.worldId,state.nextLookup=obj.id,nil
            return obj
        end
    end
end

-- Bounds are local to the model. Start at its origin and keep the longer
-- side of the main axis, so the part behind the grip is not added twice.
local function dimensions(obj)
    if obj.GetLocalBBox then
        local ok,lo,hi=pcall(obj.GetLocalBBox,obj)
        if ok and vector(lo) and vector(hi) then
            local axis,span,extent,other=0,0,0,0
            for i,key in ipairs({"x","y","z"}) do
                local size=hi[key]-lo[key]
                if size<0 then return end
                if size>span then
                    other,span,axis=span,size,i-1
                    extent=math.abs(lo[key])>math.abs(hi[key]) and lo[key] or hi[key]
                else
                    other=math.max(other,size)
                end
            end
            if span<0.20 or span>2.6 or span<1.6*other or math.abs(extent)>2.1 then return end
            return axis,extent,clamp(other/2,0.025,0.045),"modele"
        end
    end
    -- Manual calibration still requires a positively matched world object.
    return cfg.axe-1,cfg.longueur*(cfg.inverse==1 and -1 or 1),0.045,"estimation"
end

-- A render swap may briefly mask a previously identified model. Follow the
-- measured wrist displacement for display only. Never infer a new item from it.
local function temporaryPose(e,root,state,now,side,reason)
    local prev=state.pose
    if not prev or not state.proxy or now-prev.time>grace then return nil,reason end
    local hand=vector(optional(e,"GetBonePos",wrists[side]))
    if not hand or length(sub(hand,root))>2.5 then return nil,reason end
    local shift=sub(hand,prev.hand)
    return {a=add(prev.a,shift),b=add(prev.b,shift),identity=prev.identity,
        radius=prev.radius,passive=true},"main"
end

local function heldSegment(e,root,id,state,now,side)
    if not id then
        state.itemId,state.worldId,state.nextLookup,state.pose=nil,nil,nil,nil
        return nil,"main vide"
    end
    local obj=findHeld(e,root,id,state,now)
    if not obj then return temporaryPose(e,root,state,now,side,"objet non localise") end
    local hidden=optional(obj,"IsHidden")
    if hidden==true or hidden==1 then return temporaryPose(e,root,state,now,side,"objet masque") end
    local a=vector(optional(obj,"GetWorldPos"))
    if not a or length(sub(a,root))>2.5 then return temporaryPose(e,root,state,now,side,"pose invalide") end
    local axis,extent,radius,mode=dimensions(obj)
    if not axis or math.abs(extent)<0.12 then return nil,"modele incompatible" end
    local dir=vector(optional(obj,"GetDirectionVector",axis))
    if not dir or length(dir)<0.1 then return temporaryPose(e,root,state,now,side,"direction indisponible") end
    local b=add(a,mul(unit(dir),extent))
    local identity=tostring(id).."|"..tostring(obj.id).."|"..mode
    local hand=vector(optional(e,"GetBonePos",wrists[side]))
    local seg={a=a,b=b,radius=radius,identity=identity,time=now,hand=hand}
    state.pose=hand and length(sub(hand,a))<0.30 and seg or nil
    return seg,"PickableItem "..mode
end

-- FRAISE shows zero item handles and IsWeaponDrawn=false even in a raised
-- guard. Read the actual hands, never the sheath slots or IK targets.
local knuckles={"RightHandMiddle1","LeftHandMiddle1"}
local function fistPose(e,root,drawn,carrier,now)
    if not e.GetBonePos or not e.human.GetItemInHand then return end
    local points={}
    for i,name in ipairs(wrists) do
        local hand=vector(optional(e,"GetBonePos",name))
        if hand and length(sub(hand,root))<2.5 and length(sub(hand,root))>.05 then
            points[i]=hand
        end
    end
    local r,l=points[1],points[2]
    if not r and not l then return end
    if r and l and length(sub(r,l))<.03 then return end
    local guard=drawn or yes(optional(e.soul,"IsInCombatMode"))
    if not guard then
        local hip=vector(optional(e,"GetBonePos","Hips"))
        if hip and length(sub(hip,root))<1.8 then
            local a,b=r and r.z-hip.z or 0,l and l.z-hip.z or 0
            guard=math.max(a,b)>.30 and math.min(a,b)>.12
        end
    end
    -- Keep tracking an already raised fist through a brief downward swing.
    if not guard and not (carrier and carrier.guard and now-carrier.guard<.25) then return end
    for i,hand in pairs(points) do
        local tip=vector(optional(e,"GetBonePos",knuckles[i]))
        if tip and length(sub(tip,hand))<.16 then points[i]=tip end
    end
    return points,guard
end

local function fistSegment(point,side)
    local label=side==1 and "poing droit" or "poing gauche"
    if not point then return nil,"main indisponible" end
    return {a=point,b=point,identity=label,radius=.065,fist=label},label
end

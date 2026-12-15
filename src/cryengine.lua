-- CryEngine bridge. Resolve each character's own skeleton instead of
-- assuming that the ids or axes match a ValveBiped model.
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

local names = {}
local function aliases(key, words)
    for word in string.gmatch(words,"%S+") do names[word]=key end
end
aliases("pelvis","pelvis hips hip")
aliases("head","head head1")
aliases("neck","neck neck1")
local limbNames = {
    hip="thigh upleg upperleg hip", knee="calf leg lowerleg shin knee",
    ankle="foot ankle", toe="toe0 toe toes toebase",
    shoulder="upperarm arm shoulder", elbow="forearm lowerarm elbow", hand="hand wrist palm carpus"
}
for key, words in pairs(limbNames) do
    for word in string.gmatch(words,"%S+") do
        for _,side in ipairs(sides) do
            local short = string.lower(side)
            local long = side == "L" and "left" or "right"
            aliases(side..key,short..word.." "..word..short.." "..long..word.." "..word..long)
        end
    end
end
local chestPriority={spine=1,spine1=2,spine3=3,chest=4,spine2=5}
-- Retain the game's exact name and index. Prefixes and separators can vary
-- between exported skeletons. Numbered fingers are only wrist landmarks.
local function classify(name)
    local clean=name:lower():gsub("^.*[:|/]",""):gsub("[^a-z0-9]","")
    clean=clean:gsub("^mixamorig",""):gsub("^def",""):gsub("^bip%d*",""):gsub("0+(%d)","%1")
    local function match(word)
        if chestPriority[word] then return "chest",chestPriority[word] end
        local key=names[word]
        if key then return key,10 end
    end
    local key,rank=match(clean)
    if key then return key,rank end
    local stripped=clean:gsub("^skeleton",""):gsub("^joint",""):gsub("^jnt",""):gsub("^bone","")
    stripped=stripped:gsub("^bip%d*",""):gsub("phys$",""):gsub("jnt$",""):gsub("bone$","")
    stripped=stripped:gsub("%d+$",""):gsub("^(%a+)%d+([lr])$","%1%2")
    key,rank=match(stripped)
    if key then return key,rank-0.5 end
    local side=clean:match("^([lr])finger[123]0$") or clean:match("^([lr])middle0?1$")
    if side then return side:upper().."hand",1,true end
end

local function rig(entity)
    local joints,count,gaps,scanned={},0,0,0
    local sample={}
    if entity.GetBoneNameFromTable then
        for id=0,1023 do
            local name=optional(entity,"GetBoneNameFromTable",id)
            if type(name)~="string" or name=="" then
                gaps=gaps+1
                if gaps>=2 then break end
            else
                scanned,gaps=scanned+1,0
                local key,rank,proxy=classify(name)
                if key and (not joints[key] or rank>joints[key].rank) then
                    if not joints[key] then count=count+1 end
                    joints[key]={name=name,id=id,rank=rank,proxy=proxy}
                end
                local lower=name:lower()
                if #sample<12 and (scanned<=3 or lower:find("hand") or lower:find("arm")
                    or lower:find("wrist") or lower:find("elbow")) then
                    sample[#sample+1]=id.."="..name
                end
                if count==18 and joints.chest.rank==5 and not (joints.Lhand.proxy or joints.Rhand.proxy) then break end
            end
        end
    end
    return joints,count,scanned.." noms | "..table.concat(sample,", ")
end

-- Some bindings can query a bone by name even if enumeration is missing.
-- No numeric part ID is invented. AddImpulse can locate a part by position.
local armNames={shoulder="UpperArm",elbow="Forearm",hand="Hand"}
local function directArms(e,s,root)
    if not e.GetBonePos then return end
    for _,side in ipairs(sides) do
        for _,part in ipairs({"hand","elbow","shoulder"}) do
            local key=side..part
            local j=s.joints[key]
            if not j or j.proxy or (s.unread and s.unread[key]) then
                local word=armNames[part]
                for _,name in ipairs({"Bip01 "..side.." "..word,"Bip01_"..side.."_"..word,
                    side.."_"..word,word.."_"..side}) do
                    local point=vector(optional(e,"GetBonePos",name))
                    if point and length(sub(point,root))<3.5 and length(sub(point,root))>0.001 then
                        if not j or j.name~=name then s.joints[key]={name=name} end
                        break
                    end
                end
            end
        end
    end
end

local function recoverArms(e,s,root,age,contact)
    local landing=contact and not s.checkedLanding
    if not landing and age<(s.retryAt or 0) then return end
    if landing then s.checkedLanding=true end
    s.retryAt=age+0.25
    if s.retries and s.retries>=4 and not landing then return end
    s.retries=(s.retries or 0)+1
    local found,_,sample=rig(e)
    s.boneSample=sample
    for key,j in pairs(found) do
        if not s.joints[key] or not s.joints[key].id or s.joints[key].proxy
            or (s.unread and s.unread[key]) then s.joints[key]=j end
    end
    if not s.directTried or landing or s.retries==4 then
        directArms(e,s,root)
        s.directTried=true
    end
end

local function readPose(e,s)
    local p,spin = {},{}
    local root = vector(e:GetWorldPos())
    if not root then return end
    s.unread={}
    for key,j in pairs(s.joints) do
        local point = vector(optional(e,"GetBonePos",j.name))
        if point and length(sub(point,root)) < 3.5 then
            p[key] = point
            local w = vector(optional(e,"GetBoneAngularVelocity",0,j.name))
            if w and dot(w,w)>1e-8 then spin[key]=w end
        else
            s.unread[key]=true
        end
    end
    local center = vector(optional(e,"GetCenterOfMassPos"))
    if center and length(sub(center,root))>3 then center=nil end
    local head = p.head or vector(optional(e.actor,"GetHeadPos"))
    if head and length(sub(head,root))>3 then head=nil end
    if not p.pelvis and p.Lhip and p.Rhip then p.pelvis=mix(p.Lhip,p.Rhip,0.5) end
    -- A synthetic standing pose is unsuitable as an attachment after a fall.
    -- Recover the trunk from the shoulders and head before using root offsets.
    local shoulders=p.Lshoulder and p.Rshoulder and mix(p.Lshoulder,p.Rshoulder,0.5)
    local upper=shoulders or p.neck or p.chest
    local lower=p.pelvis or center
    local axis
    if upper and lower then axis=unit(sub(upper,lower))
    elseif upper and head then axis=unit(sub(head,upper))
    elseif lower and head then axis=unit(sub(head,lower)) end
    s.synthetic=not (lower or upper)
    s.trunkKnown=axis and length(axis)>0.9 or false
    if not s.trunkKnown then axis=up end
    p.pelvis=lower or (upper and sub(upper,mul(axis,p.chest and 0.37 or 0.51)))
        or add(root,mul(up,0.92))
    p.head=head or add(p.pelvis,mul(axis,0.65))
    p.chest=p.chest or mix(p.pelvis,p.head,0.55)
    return p,spin,center
end

local function probe(e,point,depth)
    if not (Physics and Physics.RayWorldIntersection) then return nil end
    local ok,hits = pcall(Physics.RayWorldIntersection,point,vec(0,0,-depth),1,ent_all,e.id)
    if not ok then return nil,hits end
    if type(hits)~="table" then return nil end
    return hits[1] or false
end

local function contact(e,s,p,v)
    local hit,err = probe(e,p.chest,1.85)
    if err then s.probeError=err end
    if hit==nil then return v.z > -2,false,nil end
    local function floor(h)
        return h and (not h.normal or h.normal.z>=0.5)
    end
    -- Feet, knees and hands alone do not mark the end of a fall.
    local height=floor(hit) and hit.dist or nil
    local touching=(height and height<0.20) or floor(probe(e,p.pelvis,0.18))
        or floor(probe(e,p.head,0.14))
    return floor(hit) or touching,touching,height
end

local function boneVelocity(e,s,key,fallback)
    local j = s.joints[key]
    local v = j and vector(optional(e,"GetBoneVelocity",0,j.name))
    if v and dot(v,v)>1e-8 then return v end
    return fallback
end

local function simulate(e,s,now,dt,output)
    local p,spin,center = readPose(e,s)
    if not p then return false end
    local missing=not (p.Lhand and p.Rhand and p.Lelbow and p.Relbow)
    local velocity = vector(optional(e,"GetVelocity")) or zero
    if s.previous and dot(velocity,velocity)<1e-8 then
        velocity=mul(sub(p.pelvis,s.previous.pelvis),1/dt)
    end
    velocity=boneVelocity(e,s,"pelvis",velocity)
    s.motion=velocity
    local ground,impact,height = contact(e,s,p,velocity)
    if missing then
        local root=vector(optional(e,"GetWorldPos"))
        local age=now-s.start
        local landed=impact or (height and height<0.30) or s.landed
        if root and (age>=(s.retryAt or 0) or (landed and not s.checkedLanding)) then
            local attempts=s.retries
            recoverArms(e,s,root,age,landed)
            if attempts~=s.retries then
                p,spin,center=readPose(e,s)
                if not p then return false end
                ground,impact,height=contact(e,s,p,velocity)
            end
        end
    end
    if s.synthetic then height=nil end
    local water
    if (s.air or not ground) and CryAction and CryAction.GetWaterInfo then
        local ok,level=pcall(CryAction.GetWaterInfo,p.pelvis)
        if ok then water=level end
    end
    -- Sample each ankle separately and also the proposed landing spot.
    -- A missed ray must never turn into an invisible supporting plane.
    local function floorAt(point)
        local origin=add(point,mul(up,0.28))
        local hit=probe(e,origin,0.88)
        if hit and (not hit.normal or hit.normal.z>=0.58) then
            if type(hit.dist)=="number" then return origin.z-hit.dist end
            if vector(hit.pos) then return hit.pos.z end
        end
    end
    local frame = {
        now=now, dt=dt, pos=p, spin=spin, velocity=velocity,
        center=center, floorAt=floorAt,
        wake=function()
            if e.AwakePhysics and pcall(e.AwakePhysics,e,1) then s.wakes=(s.wakes or 0)+1 end
            if cfg.guide==1 and s.joints.pelvis then
                optional(e,"AwakeCharacterPhysics",0,s.joints.pelvis.name,1)
            end
        end,
        ground=ground, height=height, contact=impact, wet=type(water)=="number" and water>p.pelvis.z
    }
    return Fedh.step(s,frame,output)
end

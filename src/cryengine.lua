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
    hip="thigh upleg upperleg", knee="calf leg lowerleg shin",
    ankle="foot ankle", toe="toe0 toe toes toebase",
    shoulder="upperarm arm", elbow="forearm lowerarm elbow", hand="hand wrist"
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
local function rig(entity)
    local joints, count, rank = {},0,0
    for id=0,255 do
        local name = optional(entity,"GetBoneNameFromTable",id)
        if type(name)~="string" or name=="" then break end
        local clean = string.lower(name):gsub("[^a-z0-9]",""):gsub("^bip%d*","")
        clean = clean:gsub("^mixamorig",""):gsub("^def",""):gsub("0+(%d)","%1")
        local key = names[clean]
        if (chestPriority[clean] or 0)>rank then
            key,rank = "chest",chestPriority[clean]
        end
        if key and (not joints[key] or key=="chest") then
            if not joints[key] then count=count+1 end
            joints[key]={name=name,id=id}
        end
        if count == 18 and rank == 5 then break end
    end
    return joints,count
end

local function readPose(e,s)
    local p,spin = {},{}
    local root = vector(e:GetWorldPos())
    if not root then return end
    for key,j in pairs(s.joints) do
        local point = vector(optional(e,"GetBonePos",j.name))
        if point and length(sub(point,root)) < 3.5 then
            p[key] = point
            local w = vector(optional(e,"GetBoneAngularVelocity",0,j.name))
            if w and dot(w,w)>1e-8 then spin[key]=w end
        end
    end
    local center = vector(optional(e,"GetCenterOfMassPos"))
    if center and length(sub(center,root))>3 then center=nil end
    local head = p.head or vector(optional(e.actor,"GetHeadPos"))
    if head and length(sub(head,root))>3 then head=nil end
    if not p.pelvis and p.Lhip and p.Rhip then p.pelvis=mix(p.Lhip,p.Rhip,0.5) end
    p.pelvis = p.pelvis or center or add(root,mul(up,0.92))
    p.head = head or add(p.pelvis,mul(up,0.65))
    p.chest = p.chest or mix(p.pelvis,p.head,0.55)
    return p,spin
end

local function probe(e,point,depth)
    if not (Physics and Physics.RayWorldIntersection) then return nil end
    local hits = Physics.RayWorldIntersection(point,vec(0,0,-depth),1,ent_all,e.id)
    if type(hits)~="table" then return nil end
    return hits[1] or false
end

local function contact(e,s,p,v)
    local hit = probe(e,p.chest,60*SU)
    local grounded = hit~=false
    if hit==nil then grounded=v.z > -2 end
    local threshold = s.air and 0.6 or 0.5
    local function floor(h)
        return h and (not h.normal or h.normal.z>=threshold)
    end
    -- Feet and calves touching the floor are normal while stumbling.
    local touching = (floor(hit) and (hit.dist or 10)<0.20)
        or floor(probe(e,p.pelvis,0.18)) or floor(probe(e,p.head,0.14))
    if s.air then
        for _,key in ipairs({"Lankle","Rankle","Lhand","Rhand"}) do
            if not touching and p[key] then touching=floor(probe(e,p[key],0.10)) end
        end
    end
    local first = touching and not s.touching
    s.touching = touching
    return grounded,first
end

local function boneVelocity(e,s,key,fallback)
    local j = s.joints[key]
    local v = j and vector(optional(e,"GetBoneVelocity",0,j.name))
    if v and dot(v,v)>1e-8 then return v end
    return fallback
end

local function simulate(e,s,now,dt,output)
    local p,spin = readPose(e,s)
    if not p then return false end
    local velocity = vector(optional(e,"GetVelocity")) or zero
    if s.previous and dot(velocity,velocity)<1e-8 then
        velocity=mul(sub(p.pelvis,s.previous.pelvis),1/dt)
    end
    velocity=boneVelocity(e,s,"pelvis",velocity)
    local ground,impact = contact(e,s,p,velocity)
    local water
    if (s.air or not ground) and CryAction and CryAction.GetWaterInfo then
        water=CryAction.GetWaterInfo(p.pelvis)
    end
    local frame = {
        now=now, dt=dt, pos=p, spin=spin, velocity=velocity,
        chestVz=boneVelocity(e,s,"chest",velocity).z,
        ground=ground, contact=impact, wet=type(water)=="number" and water>p.pelvis.z
    }
    return Fedh.step(s,frame,output)
end

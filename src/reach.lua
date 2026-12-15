-- Encode a hit once in the moving frame of its nearest body segment.
-- A world-space offset would stay upright while the character rolled over.
local segments={{"pelvis","chest"},{"chest","head"}}
for _,side in ipairs(sides) do
    for _,pairNames in ipairs({{"shoulder","elbow"},{"elbow","hand"},{"hip","knee"},{"knee","ankle"}}) do
        segments[#segments+1]={side..pairNames[1],side..pairNames[2]}
    end
end

local function segmentFrame(s,p,a,b)
    local axis,right,front=bodyFrame(s,p)
    local along=unit(sub(p[b],p[a]),axis)
    local lateral=perpendicular(right,along)
    if length(lateral)<0.20 then lateral=perpendicular(front,along) end
    local x=unit(lateral,right)
    return x,cross(along,x),along
end

local function locateHit(s,p)
    local best,anchor=0.43,nil
    local part=s.hitPart
    if part and s.joints then
        for key,j in pairs(s.joints) do
            if j.id==part and p[key] then part=key break end
        end
    end
    local point=s.hit
    local approx=false
    if (not point or length(sub(point,p.pelvis))>1.65) and p[part] then
        point,approx=p[part],true
    end
    if point then
        for _,seg in ipairs(segments) do
            local a,b=seg[1],seg[2]
            if p[a] and p[b] then
                local link=sub(p[b],p[a])
                local u=clamp(dot(sub(point,p[a]),link)/math.max(0.001,dot(link,link)),0,1)
                local d=sub(point,mix(p[a],p[b],u))
                local dist=length(d)
                if (a==part or b==part) and dist<0.30 then dist=dist-0.09 end
                if dist<best then
                    local x,y,z=segmentFrame(s,p,a,b)
                    best=dist
                    anchor={a=a,b=b,u=u,x=dot(d,x),y=dot(d,y),z=dot(d,z),measured=true,approx=approx}
                end
            end
        end
    end
    s.anchor=anchor or {a="pelvis",b="chest",u=0.6,x=0,y=0.14,z=0}
    s.reachSide,s.previousCords,s.handDistance,s.nearest=nil,{},nil,nil
end

local function belly(p,s)
    local _,_,front=bodyFrame(s,p)
    return add(mix(p.pelvis,p.chest,0.6),mul(front,0.13))
end

local function hitTarget(s,p)
    local a=s.anchor
    if cfg.ventre==1 or not a.measured or not (p[a.a] and p[a.b]) then return belly(p,s) end
    local x,y,z=segmentFrame(s,p,a.a,a.b)
    return add(mix(p[a.a],p[a.b],a.u),add(mul(x,a.x),add(mul(y,a.y),mul(z,a.z))))
end

local function chooseHand(s,p,target)
    local best=math.huge
    s.reachSide=nil
    for _,side in ipairs(sides) do
        local hand,shoulder,elbow=p[side.."hand"],p[side.."shoulder"],p[side.."elbow"]
        if hand then
            local cost=length(sub(hand,target))
            if shoulder and elbow then
                local reach=length(sub(shoulder,elbow))+length(sub(elbow,hand))
                cost=cost+3*math.max(0,length(sub(shoulder,target))-reach)
            end
            if s.anchor.a==side.."shoulder" or s.anchor.a==side.."elbow" then cost=cost+3 end
            if cost<best then s.reachSide,best=side,cost end
        elseif elbow and best>=10 then
            local cost=10+length(sub(elbow,target))
            if cost<best then s.reachSide,best=side,cost end
        end
    end
end

-- Keep both the location and the reaction on the struck segment. Never
-- fasten an arm to itself or stretch it towards an unreachable body part.
local function attachment(s,p,side,target)
    local a=s.anchor
    local own=a.a==side.."shoulder" or a.a==side.."elbow"
    local shoulder,elbow,hand=p[side.."shoulder"],p[side.."elbow"],p[side.."hand"]
    local span=0.76
    if shoulder and elbow and hand then
        span=clamp(length(sub(elbow,shoulder))+length(sub(hand,elbow))+0.09,0.47,0.84)
    end
    if cfg.ventre==1 or not a.measured or own or not (p[a.a] and p[a.b])
        or length(sub(target,shoulder or p.chest))>span then
        return "chest",belly(p,s)
    end
    if a.a=="pelvis" then return a.u<0.35 and "pelvis" or "chest",target end
    if a.a=="chest" and a.u>0.63 then return "head",target end
    return a.a,target
end

local function pullArm(s,f,out,gain,side,target,primary)
    local p=f.pos
    local shoulder,elbow,hand=side.."shoulder",side.."elbow",side.."hand"
    if not (p[hand] or p[elbow]) then return end
    local axis,right,front=bodyFrame(s,p)
    local sign=side=="L" and -1 or 1
    local anchor,aim=attachment(s,p,side,target)
    if not primary then aim=add(aim,mul(right,sign*0.075)) end
    if not p[hand] then
        -- A missing wrist leaves only the proximal end of the forearm.
        -- Its longer slack keeps the elbow beside the ribs.
        cord(s,f,out,side,elbow,p[elbow],anchor,aim,0.205,gain)
        return
    end
    local proxy=s.joints and s.joints[hand] and s.joints[hand].proxy
    local distance=length(sub(aim,p[hand]))
    if primary and not proxy then
        s.handDistance=distance
        s.nearest=math.min(s.nearest or math.huge,distance)
        if s.mode=="sol" then
            s.groundNearest=math.min(s.groundNearest or math.huge,distance)
            s.handSamples=(s.handSamples or 0)+1
            if distance<=0.12 then s.nearSamples=(s.nearSamples or 0)+1 end
        end
    end

    local part,point=hand,p[hand]
    if p[elbow] then
        part,point=elbow,mix(p[elbow],p[hand],proxy and 0.79 or 0.94)
    end
    cord(s,f,out,side,part,point,anchor,aim,0.043,gain)

    -- Give the arm a preferred bend when extended. Let contact, gravity
    -- and the cord take over at close range. No upward wrist waypoint.
    if p[shoulder] and p[elbow] then
        local pole=add(mul(right,sign*0.58),sub(mul(front,0.33),axis))
        local mid,tip=solveLimb(p[shoulder],p[elbow],p[hand],aim,pole)
        if mid then
            local bend=gain*cfg.prise*smooth((distance-0.055)/0.28)
            drive(s,f,out,shoulder,elbow,sub(mid,p[shoulder]),0.19,3.8,bend)
            drive(s,f,out,elbow,hand,sub(tip,mid),0.085,2.4,bend)
        end
    end
end

local function reach(s,f,out,gain)
    if cfg.mains==0 or gain<=0 or not s.reachSide or s.trunkKnown==false then return end
    local target=hitTarget(s,f.pos)
    local side=s.reachSide
    pullArm(s,f,out,gain,side,target,true)
    if cfg.mains==2 and s.mode=="sol" then
        local other=side=="L" and "R" or "L"
        if cfg.ventre==1 or (s.anchor.a~=other.."shoulder" and s.anchor.a~=other.."elbow") then
            local delay=smooth((f.now-s.landed-0.14)/0.24)
            if delay>0 then pullArm(s,f,out,gain*0.84*delay,other,target,false) end
        end
    end
end

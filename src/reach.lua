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
    s.reachSide,s.lastError,s.handDistance,s.nearest=nil,nil,nil,nil
end

local function hitTarget(s,p)
    local a=s.anchor
    if not (p[a.a] and p[a.b]) then return end
    local x,y,z=segmentFrame(s,p,a.a,a.b)
    return add(mix(p[a.a],p[a.b],a.u),add(mul(x,a.x),add(mul(y,a.y),mul(z,a.z))))
end

local function chooseHand(s,p,target)
    local best=math.huge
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
        end
    end
end

local function reach(s,f,out,gain)
    local p=f.pos
    local target=hitTarget(s,p)
    if not target then return end
    if not s.reachSide then chooseHand(s,p,target) end
    local side=s.reachSide
    if not side then return end
    local shoulder,elbow,hand=side.."shoulder",side.."elbow",side.."hand"
    if not p[hand] then return end
    local axis,right,front=bodyFrame(s,p)
    s.handDistance=length(sub(target,p[hand]))
    s.nearest=math.min(s.nearest or math.huge,s.handDistance)
    local aim=target
    if p[shoulder] and p[elbow] then
        local pole=add(mul(right,side=="L" and -0.75 or 0.75),sub(mul(front,0.44),axis))
        local mid,tip=solveLimb(p[shoulder],p[elbow],p[hand],target,pole)
        if mid then
            aim=tip
            drive(s,f,out,shoulder,elbow,sub(mid,p[shoulder]),0.34,5.4,gain)
            drive(s,f,out,elbow,hand,sub(tip,mid),0.17,4.2,gain)
        end
    end
    local error=sub(aim,p[hand])
    local rate=s.lastError and cap(mul(sub(error,s.lastError),1/f.dt),3.5) or zero
    s.lastError=error
    local correction=add(mul(error,860),mul(rate,61))
    local j=mul(cap(mul(correction,f.dt),7.2),gain)
    local a=s.anchor
    local reaction=a.u>0.55 and a.b or a.a
    if reaction==hand then reaction="chest" end
    pair(out,hand,p[hand],reaction,p[reaction],j,"reach"..side)
end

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
    s.reachSide,s.lastError,s.handDistance,s.nearest=nil,{},nil,nil
end

local function belly(p,s)
    local _,_,front=bodyFrame(s,p)
    return add(mix(p.pelvis,p.chest,0.6),mul(front,0.15))
end

local function hitTarget(s,p)
    local a=s.anchor
    if cfg.ventre==1 or not a.measured or not (p[a.a] and p[a.b]) then return belly(p,s) end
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

local function pullArm(s,f,out,gain,side,target,primary)
    local p=f.pos
    local shoulder,elbow,hand=side.."shoulder",side.."elbow",side.."hand"
    if not p[hand] then return end
    local axis,right,front=bodyFrame(s,p)
    local sign=side=="L" and -1 or 1
    local grounded=s.mode=="sol"
    if not primary then target=add(target,mul(right,sign*0.095)) end
    local distance=length(sub(target,p[hand]))
    if primary then
        s.handDistance=distance
        s.nearest=math.min(s.nearest or math.huge,distance)
        if grounded then
            s.groundNearest=math.min(s.groundNearest or math.huge,distance)
            s.handSamples=(s.handSamples or 0)+1
            if distance<=0.12 then s.nearSamples=(s.nearSamples or 0)+1 end
        end
    end
    -- Clear the ground before closing across the chest. Let the lift go
    -- as the wrist approaches the moving target, then hold until release.
    local aim=target
    if grounded then
        local lift=0.19*smooth((distance-0.15)/0.42)
        aim=add(aim,mul(up,lift))
    end
    local strength=gain*cfg.prise
    if p[shoulder] and p[elbow] then
        local pole=add(mul(right,sign*0.58),sub(mul(front,0.33),axis))
        local mid,tip=solveLimb(p[shoulder],p[elbow],p[hand],aim,pole)
        if mid then
            aim=tip
            drive(s,f,out,shoulder,elbow,sub(mid,p[shoulder]),0.41,6.6,strength)
            drive(s,f,out,elbow,hand,sub(tip,mid),0.21,5.3,strength)
            if grounded and distance>0.16 then
                -- Act on the upper arm as well as the wrist. Some rigs have
                -- no independent rigid part for the hand.
                local fold=mul(cap(mul(sub(mid,p[elbow]),510*f.dt),5.2),strength)
                pair(out,shoulder,mix(p[shoulder],p[elbow],0.82),"chest",p.chest,fold,"fold"..side)
            end
        end
    end
    local guided=grounded and f.guide and f.guide(side,p[hand],aim,gain)
    local error=sub(aim,p[hand])
    local last=s.lastError[side]
    local rate=last and cap(mul(sub(error,last),1/f.dt),4) or zero
    s.lastError[side]=error
    local correction=add(mul(error,grounded and 1180 or 860),mul(rate,grounded and 83 or 61))
    local j=mul(cap(mul(correction,f.dt),grounded and 10 or 7.2),strength)
    if guided then j=mul(j,0.42) end
    local part,point=hand,p[hand]
    if grounded and p[elbow] then
        part,point=elbow,mix(p[elbow],p[hand],0.88)
    end
    pair(out,part,point,"chest",p.chest,j,"reach"..side)
end

local function reach(s,f,out,gain)
    if cfg.mains==0 then return end
    local p=f.pos
    local target=hitTarget(s,p)
    if not s.reachSide or not p[s.reachSide.."hand"] then chooseHand(s,p,target) end
    local side=s.reachSide
    if not side then return end
    pullArm(s,f,out,gain,side,target,true)
    if cfg.mains==2 and s.mode=="sol" then
        local other=side=="L" and "R" or "L"
        -- Do not try to put a hand on its own arm.
        if cfg.ventre==1 or (s.anchor.a~=other.."shoulder" and s.anchor.a~=other.."elbow") then
            pullArm(s,f,out,gain*0.88,other,target,false)
        end
    end
end

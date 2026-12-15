-- Use the engine centre when available. Otherwise approximate the mass
-- distribution of the head, trunk and paired legs from the measured pose.
local function massCenter(f)
    local p=f.pos
    if f.center and length(sub(f.center,p.pelvis))<0.55 then return f.center end
    local c=add(mul(p.pelvis,0.34),add(mul(p.chest,0.27),mul(p.head,0.09)))
    for _,side in ipairs(sides) do
        c=add(c,mul(p[side.."knee"] or p.pelvis,0.11))
        c=add(c,mul(p[side.."ankle"] or p.pelvis,0.04))
    end
    return c
end

local function footFloor(f,point)
    if f.floorAt then return f.floorAt(point) end
    if f.ground and f.height then return f.pos.chest.z-f.height end
end

-- Predict the ground projection needed to arrest a moving centre of mass
-- (linear inverted pendulum). Select a reachable foothold on the swing side.
local function planStep(s,f,feet,center,right,forward)
    local left,r=feet.L,feet.R
    if not (left.planted or r.planted) then return end
    local base=mix(left.pos,r.pos,0.5)
    local h=clamp(center.z-base.z+0.09,0.32,1.25)
    local predicted=add(center,cap(mul(flat(f.velocity),math.sqrt(h/9.81)),0.43))
    local delta=flat(sub(predicted,base))
    local sign=dot(delta,right)<0 and -1 or 1
    if not left.planted then sign=-1
    elseif not r.planted then sign=1
    elseif s.lastFoot then sign=s.lastFoot=="L" and 1 or -1
    elseif math.abs(dot(delta,right))<0.035 then sign=s.side end
    local side=sign<0 and "L" or "R"
    local foot=feet[side]
    local stride=dot(delta,forward)
    if math.abs(stride)<0.12 then stride=0.16 end
    local lateral=clamp(sign*dot(delta,right)+0.14,0.115,0.32)
    local candidate=add(base,add(mul(forward,stride),mul(right,sign*lateral)))
    local target=add(foot.pos,cap(flat(sub(candidate,foot.pos)),0.40))
    local floorZ=footFloor(f,target)
    if not floorZ or math.abs(floorZ+0.09-foot.pos.z)>0.32 then return end
    target.z=floorZ+0.085
    s.steps=s.steps+1
    s.step={side=side,start=f.now,from=foot.pos,target=target,
        duration=clamp(0.35-0.055*length(flat(f.velocity)),0.23,0.35)}
    s.plants[side]=nil
end

local function steerLeg(s,f,out,foot,target,swing,gain,forward,right)
    local p=f.pos
    local side=foot.side
    local hip,knee,ankle=side.."hip",side.."knee",side.."ankle"
    if not (p[hip] and p[knee]) then return end
    local pole=add(forward,mul(right,side=="L" and -0.13 or 0.13))
    local middle,tip=solveLimb(p[hip],p[knee],p[ankle],target,pole)
    if not middle then return end
    drive(s,f,out,hip,knee,sub(middle,p[hip]),0.82,7,gain)
    drive(s,f,out,knee,ankle,sub(tip,middle),0.38,5,gain)
    drive(s,f,out,ankle,side.."toe",forward,0.08,1.6,gain)
    local error=sub(tip,p[ankle])
    local j=cap(mul(error,1050*f.dt*gain),6)
    if not swing and foot.planted then
        -- Push through the grounded leg only. The equal reaction is applied
        -- on the thigh, along the leg. Remove it as soon as the foot lifts.
        local leg=unit(sub(p[ankle],p[hip]))
        local load=clamp(0.34-0.11*f.velocity.z,0.22,0.75)
        if leg.z< -0.60 and p[hip].z-p[ankle].z>0.36 then
            j=add(j,mul(leg,math.min(8.5,s.mass*9.81*load*f.dt)*gain))
        end
    end
    pair(out,ankle,p[ankle],hip,p[hip],cap(j,13),side.."plant")
end

local function stagger(s,f,out,age)
    local p=f.pos
    local axis,across=bodyFrame(s,p)
    local right=unit(flat(across),s.right)
    local forward=cross(up,right)
    local fade=smooth((age-0.035)/0.19)*(1-smooth((age/s.duration-0.69)/0.31))
    local feet={}
    for _,side in ipairs(sides) do
        local pos=p[side.."ankle"]
        if pos then
            local level=footFloor(f,pos)
            local gap=level and pos.z-level
            local planted=gap and gap>=-0.04 and gap<=0.145
            feet[side]={pos=pos,side=side,planted=planted,level=level}
            if not planted then s.plants[side]=nil end
        end
    end
    local center=massCenter(f)
    if feet.L and feet.R and p.Lhip and p.Rhip and p.Lknee and p.Rknee then
        if s.step then
            local t=(f.now-s.step.start)/s.step.duration
            if (t>=0.85 and feet[s.step.side].planted) or t>1.27 then
                s.lastFoot=s.step.side
                s.step=nil
                s.nextStep=f.now+0.055
            end
        end
        if not s.step and f.now>=(s.nextStep or 0) and age<s.duration-0.25 then
            planStep(s,f,feet,center,right,forward)
        end
        for _,side in ipairs(sides) do
            local foot=feet[side]
            local swing=s.step and side==s.step.side
            if swing then
                local u=clamp((f.now-s.step.start+f.dt)/s.step.duration,0,1)
                local aim=mix(s.step.from,s.step.target,smooth(u))
                aim.z=aim.z+0.115*math.sin(math.pi*u)
                steerLeg(s,f,out,foot,aim,true,fade,forward,right)
            elseif foot.planted then
                local at=s.plants[side] or foot.pos
                if length(flat(sub(at,foot.pos)))>0.21 then at=foot.pos end
                s.plants[side]=vec(at.x,at.y,foot.level+0.085)
                steerLeg(s,f,out,foot,s.plants[side],false,fade,forward,right)
            end
        end
    end
    -- A lean and an outstretched free arm replace whole-body velocity changes.
    local support=s.step and (s.step.side=="L" and 1 or -1) or s.side
    local lean=add(mul(right,0.14*support),mul(forward,0.20+0.28*(1-fade)))
    drive(s,f,out,"pelvis","chest",add(up,lean),1.35,7,fade)
    drive(s,f,out,"chest","head",add(up,lean),2.1,8,fade)
    for i,side in ipairs(sides) do
        if side~=s.reachSide then
            local arm=add(mul(right,i==1 and -0.72 or 0.72),sub(mul(forward,0.48),mul(axis,0.31)))
            drive(s,f,out,side.."shoulder",side.."elbow",arm,0.16,2.8,fade)
            drive(s,f,out,side.."elbow",side.."hand",add(arm,mul(forward,0.45)),0.085,1.9,fade)
        end
    end
end

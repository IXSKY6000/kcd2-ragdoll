local function freeFall(s,f,out)
    local axis,right,front=bodyFrame(s,f.pos)
    s.rate=clamp(-f.velocity.z/(600*SU),0.5,1.5)
    s.phase=s.phase+2*math.pi*f.dt*s.rate
    for i,side in ipairs(sides) do
        local sign=i==1 and -1 or 1
        local cycle=sign*math.sin(s.phase)
        local thigh=sub(mul(front,0.42*cycle+0.21),axis)
        local calf=sub(thigh,mul(front,0.46+0.36*sign*math.cos(s.phase)))
        drive(s,f,out,side.."hip",side.."knee",thigh,1.14,6)
        drive(s,f,out,side.."knee",side.."ankle",calf,0.46,4)
        if side~=s.reachSide then
            local arm=add(mul(right,sign*0.85),add(mul(axis,0.48+0.52*cycle),mul(front,0.32)))
            drive(s,f,out,side.."shoulder",side.."elbow",arm,0.28,3.5)
        end
    end
end

-- Alternate around level shoulders as soon as the spine is low. Interpolate targets,
-- not the skeleton. At each reversal the measured angle closes the loop.
local turns={{0.08,0},{0.54,1.10},{1.31,-0.98},{2.04,0.74},{2.67,-0.37},{3.14,0}}
local function rollGoal(t)
    for i=2,#turns do
        local a,b=turns[i-1],turns[i]
        if t<=b[1] then
            local u=clamp((t-a[1])/(b[1]-a[1]),0,1)
            local speed=6*u*(1-u)*(b[2]-a[2])/(b[1]-a[1])
            return a[2]+(b[2]-a[2])*smooth(u),speed,i,u
        end
    end
    return 0,0,#turns,1
end

local function settle(s,f,out,t,gain)
    local p=f.pos
    local axis,right,front,tracked=bodyFrame(s,p)
    if math.abs(axis.z)>0.76 and tracked then return end
    s.rollStart=s.rollStart or t
    t=t-s.rollStart
    local rate=f.spin.chest and dot(f.spin.chest,axis)
    local change=0
    if tracked then
        -- Use a level reference on the nearer face of the body. A landing
        -- on one shoulder must leave room to turn in both directions.
        s.face=s.face or (front.z<0 and -1 or 1)
        local level=mul(unit(cross(up,axis),right),s.face)
        local angle=math.acos(clamp(dot(level,right),-1,1))
        if dot(cross(level,right),axis)<0 then angle=-angle end
        change=angle-(s.rollAngle or angle)
        if math.abs(change)>0.65 then change=0 end
        s.rollAngle=angle
    else
        s.rollAngle=(s.rollAngle or 0)+clamp((rate or 0)*f.dt,-0.6,0.6)
    end
    if tracked then
        s.rollMin=math.min(s.rollMin or s.rollAngle,s.rollAngle)
        s.rollMax=math.max(s.rollMax or s.rollAngle,s.rollAngle)
    end
    if t<0.08 then return end
    gain=gain*smooth((t-0.08)/0.18)
    local goal,speed,phase,u=rollGoal(t)
    local spin=rate or change/f.dt
    local error=goal*s.side-s.rollAngle
    local wanted=clamp(speed*s.side+6.8*error,-4.5,4.5)
    -- Bounded torque on both ribcage and hips. Stop driving into a fast
    -- downhill roll. Limit the open-loop request if no orientation is known.
    local torque=clamp(31*(wanted-spin),-142,142)*gain*clamp(s.mass/80,0.72,1.2)
    if not tracked and not rate then torque=11*speed*s.side*gain end
    local function twist(part,radius,share)
        local offset=mul(right,radius)
        local j=mul(front,clamp(torque*f.dt*share/(2*radius),-13,13))
        pair(out,part,add(p[part],offset),part,sub(p[part],offset),j,"roll"..part)
    end
    twist("chest",0.155,0.60)
    twist("pelvis",0.125,0.40)
    -- A stalled prone body can sleep between contacts. Request a bounded
    -- angular restart once per turn, never interrupting a moving body.
    if phase~=s.rollPhase then
        s.rollPhase,s.turnStart=phase,s.rollAngle
    end
    if phase<=5 and u>=0.33 and u<=0.75 and s.boosted~=phase
        and math.abs(s.rollAngle-s.turnStart)<0.12 and math.abs(spin)<0.55
        and math.abs(axis.z)<0.56 and length(f.velocity)<1.1 and math.abs(error)>0.25 then
        s.boosted=phase
        s.restartSpin=mul(axis,clamp(wanted,-3.1,3.1)*gain)
    end
    -- Draw up the advancing knee and let the opposite leg trail the turn.
    local side=goal*s.side>0 and "R" or "L"
    local knee,ankle=side.."knee",side.."ankle"
    if p[knee] and p[ankle] then
        local effort=math.abs(goal)*gain
        local curl=add(mul(axis,0.75),mul(front,0.55))
        pair(out,knee,p[knee],"pelvis",p.pelvis,mul(curl,math.min(6,185*f.dt)*effort),"curl"..side)
        local bent=sub(mul(axis,-0.42),front)
        drive(s,f,out,knee,ankle,bent,0.34,4.2,effort)
    end
end

local function immersion(s,f,out,gain)
    if f.now-s.water<0.5 then return end
    local p=f.pos
    for _,side in ipairs(sides) do
        local hand=side.."hand"
        if p[hand] then
            local j=cap(mul(sub(p.head,p[hand]),380*f.dt),3.2)
            pair(out,hand,p[hand],"head",p.head,mul(j,gain),hand.."water")
        end
    end
end

function Fedh.step(s,f,out)
    local t,p=f.now,f.pos
    local age=t-s.start
    if age<0 or age>=12 then return false end
    s.previousCords,s.cords=s.cords or {},{}
    if not s.anchor then locateHit(s,p) end
    if not s.reachSide or not p[s.reachSide.."hand"] then
        chooseHand(s,p,hitTarget(s,p))
    end
    if not s.side then
        local target=hitTarget(s,p)
        local lateral=target and dot(sub(target,p.chest),s.right) or 0
        if math.abs(lateral)<0.02 then lateral=dot(s.travel,s.right) end
        s.side=lateral<0 and -1 or 1
    end
    local collapsed=p.head.z-p.pelvis.z<0.25
    local falling=not f.ground and not f.contact
    if f.wet and not s.landed then s.water=s.water or t end
    if not s.landed and not s.water then
        local low=f.height and f.height<0.29 and math.abs(f.velocity.z)<1.2
        local settled=(not f.height or (collapsed and f.height<0.48)) and math.abs(f.velocity.z)<0.85
            and (collapsed or age>=s.duration+0.60)
        if f.contact or low or (f.ground and settled) then s.landed=t end
    end
    local elapsed=t-(s.landed or s.water or t)
    if elapsed>=cfg.sol then return false end
    local progress=elapsed/cfg.sol
    local gain=1-smooth((progress-0.72)/0.28)
    if s.water then
        s.mode="eau"
        immersion(s,f,out,gain)
    elseif s.landed then
        if falling or (f.height and f.height>0.52 and not f.contact) then
            s.mode="chute"
        else
            s.mode="sol"
            -- Wake BEFORE applying impulses, including when no roll is requested.
            if cfg.reveil==1 and f.wake and t>=(s.nextWake or 0) then
                f.wake()
                s.nextWake=t+0.095
            end
            if cfg.roulis>0 then settle(s,f,out,progress*3.2,gain*cfg.roulis) end
            reach(s,f,out,smooth((elapsed-0.08)/0.18)*(1-smooth((progress-0.76)/0.24)))
        end
    else
        -- Wait for the physics profile to settle, then gently draw in one arm.
        if not falling and age<2.2 then
            reach(s,f,out,0.55*smooth((age-0.12)/0.28))
        end
        if falling then
            s.mode,s.air="air",true
            freeFall(s,f,out)
        elseif s.air or s.mode=="chute" or age>=s.duration or collapsed
            or (f.height and f.height<0.78) or f.velocity.z< -2.6 then
            s.mode="chute"
        else
            s.mode="titube"
            stagger(s,f,out,age)
        end
    end
    s.previous=p
    return true
end

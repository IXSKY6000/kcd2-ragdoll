-- Only the measured tilt needs a reference. Pick the closest flat position
-- (face up or down) once, so crossing a shoulder cannot reverse the motor.
local function tilt(s,axis,right,front)
    s.face=s.face or (front.z<0 and -1 or 1)
    local level=mul(unit(cross(up,axis)),s.face)
    local angle=math.acos(clamp(dot(level,right),-1,1))
    if dot(cross(level,right),axis)<0 then angle=-angle end
    s.rollMin=math.min(s.rollMin or angle,angle)
    s.rollMax=math.max(s.rollMax or angle,angle)
    return angle
end

-- Flex each free arm a little at the change of direction. Apply the reaction
-- at the shoulder. Both points belong to the moving body.
local function arms(s,p,axis,right,out,sign)
    for i,side in ipairs(sides) do
        local elbow,hand,shoulder=side.."elbow",side.."hand",side.."shoulder"
        local key=p[elbow] and elbow or hand
        if not p[shoulder] then shoulder="chest" end
        if p[key] then
            local tip=p[elbow] and p[hand] and mix(p[elbow],p[hand],0.65) or p[key]
            local sideSign=i==1 and -1 or 1
            local pull=add(mul(right,-0.65*sideSign),add(mul(axis,0.7),mul(up,sideSign==sign and 0.6 or 0.2)))
            local magnitude=math.max(3.6,s.mass*0.043)*cfg.bras
            pair(out,key,tip,shoulder,p[shoulder],mul(unit(pull),magnitude),"arm"..side)
        end
    end
end

local function roll(s,f,out,t)
    local p=f.pos
    local axis,right,front,tracked=bodyFrame(s,p)
    local angle=tracked and tilt(s,axis,right,front) or 0
    local change=angle-(s.rollAngle or angle)
    s.rollAngle=angle
    local rate=f.spin.chest and dot(f.spin.chest,axis) or (math.abs(change)<0.65 and change/f.dt or 0)
    local lateral=unit(cross(axis,up))
    if not s.first then
        -- Start by leaving the lower shoulder if the body is already on its side.
        if math.abs(angle)>0.28 then s.first=angle>0 and -1 or 1
        else s.first=dot(lateral,s.right)>0 and -1 or 1 end
    end
    local phase=math.floor(t*s.cycles*2)
    local sign=phase%2==0 and s.first or -s.first
    local fade=1-smooth((t-0.76)/0.24)
    if phase~=s.phase and length(f.velocity)<2.1 and math.abs(rate)<6 then
        s.phase=phase
        -- A single velocity change per half-turn. Never accumulate missed
        -- launches or override a body that is already moving fast.
        if cfg.roulis>0 then
            local gain=math.min(1.3,cfg.roulis*cfg.force)*fade
            local v=add(mul(lateral,0.56*sign),mul(up,phase%2==0 and 0.10 or -0.08))
            local w=mul(unit(flat(axis)),3.6*sign)
            f.push(mul(v,gain),mul(w,gain))
        end
        if cfg.bras>0 then arms(s,p,axis,right,out,sign) end
    end
    if cfg.roulis==0 then return end
    -- Pure torque, so the extra drive cannot prop the torso up. Use feedback
    -- to avoid spinning past the desired tilt or fighting a downhill roll.
    local goal=sign*0.86*fade
    local wanted=clamp(7*(goal-angle),-4.6,4.6)
    local torque=clamp(32*(wanted-rate),-145,145)
    if not tracked then torque=sign*50 end
    torque=torque*fade*cfg.roulis*clamp(s.mass/80,0.72,1.2)
    local function twist(part,radius,share)
        local offset=mul(right,radius)
        local j=mul(front,clamp(torque*f.dt*share/(2*radius),-13,13))
        pair(out,part,add(p[part],offset),part,sub(p[part],offset),j,"roll"..part)
    end
    twist("chest",0.155,0.60)
    twist("pelvis",0.125,0.40)
end

function Fedh.step(s,f,out)
    local now=f.now
    local age=now-s.start
    if age<0 or age>=12 or f.wet then return false end
    if s.landed and now-s.landed>=s.duration then return false end
    local axis=unit(sub(f.pos.head,f.pos.pelvis),up)
    local low=f.contact or (f.height and f.height<0.30)
    -- If no ray API is present, require a horizontal, settled body.
    if f.ground==nil then low=age>=0.35 and math.abs(f.velocity.z)<0.45 end
    s.mode="chute"
    if not low or math.abs(axis.z)>0.66 or math.abs(f.velocity.z)>1.4 or age<0.13 then
        return true
    end
    if not s.landed then
        if length(f.velocity)>=2.1 then return true end
        s.landed,s.duration=now,cfg.sol
        s.cycles=math.max(1,math.floor(s.duration/1.1+0.5))
    end
    s.mode="sol"
    if cfg.roulis==0 and cfg.bras==0 then return false end
    if cfg.reveil==1 and now>=(s.nextWake or 0) then
        f.wake()
        s.nextWake=now+0.095
    end
    roll(s,f,out,(now-s.landed)/s.duration)
    return true
end

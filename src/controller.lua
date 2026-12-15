-- Unofficial adaptation of Older Fedhoria (2021). World coordinates in metres,
-- seconds and radians. Each pose is a table of joint positions in world space.
local Fedh = {}
local function vec(x,y,z) return {x=x, y=y, z=z} end
local zero, up = vec(0,0,0), vec(0,0,1)
local function add(a,b) return vec(a.x+b.x,a.y+b.y,a.z+b.z) end
local function sub(a,b) return vec(a.x-b.x,a.y-b.y,a.z-b.z) end
local function mul(a,n) return vec(a.x*n,a.y*n,a.z*n) end
local function dot(a,b) return a.x*b.x+a.y*b.y+a.z*b.z end
local function cross(a,b)
    return vec(a.y*b.z-a.z*b.y, a.z*b.x-a.x*b.z, a.x*b.y-a.y*b.x)
end
local function length(a) return math.sqrt(dot(a,a)) end
local function flat(a) return vec(a.x,a.y,0) end
local function unit(a, fallback)
    local n = length(a)
    if n > 1e-5 then return mul(a,1/n) end
    return fallback or zero
end
local function cap(v, n)
    if dot(v,v) > n*n then return mul(unit(v),n) end
    return v
end
local function mix(a,b,t) return add(a,mul(sub(b,a),t)) end
local function clamp(n,a,b) return math.max(a,math.min(b,n)) end

local SU = 0.0254 -- one Source unit in metres
local MAX_DW = 400 * math.pi / 180
local sides = {"L", "R"}

-- AlignAngles in the plane normal to a segment. Project away axial twist
-- because the joint endpoints don't determine that degree of freedom.
function Fedh.correction(axis, goal, spin, weight, fade)
    local err = cross(axis,unit(goal))
    local angle = math.asin(clamp(length(err),0,1))
    local wanted = mul(unit(err),angle * 15 * weight)
    local transverse = sub(spin,mul(axis,dot(axis,spin)))
    return mul(cap(sub(wanted,transverse),MAX_DW),fade)
end

local function spring(out, p, a, b, delta, k, dt, limit)
    local force = cap(mul(delta,k*dt),limit)
    out(a,p[a],force,a..'pull')
    out(b,p[b],mul(force,-1),a..'return')
end

-- Elastic links start at their measured length. Equal and opposite impulses
-- avoid propelling the whole body. Store lengths, never engine constraints.
local function elastic(s,p,out,a,b,dt,foot)
    if not (p[a] and p[b]) then return end
    local pointA,pointB = p[a],p[b]
    if foot then
        if not p[foot] then return end
        -- Positions of two successive joints are a rigid distance apart.
        -- The centres of the two links change separation when the knee bends.
        pointA,pointB=mix(p[a],p[b],0.5),mix(p[b],p[foot],0.5)
    end
    local d = sub(pointB,pointA)
    local rest = s.rest[a] or length(d)
    s.rest[a] = rest
    local impulse = cap(mul(unit(d),(length(d)-rest)*10000*dt),4)
    out(a,pointA,impulse,a.."link")
    out(b,pointB,mul(impulse,-1),a.."back")
end

-- Use a couple on a physical segment for I * delta(omega). The game owns
-- mass and inertia. Values here approximate transverse inertia, not overrides.
local function drive(s,f,out,a,b,goal,inertia,limit)
    local p, prev = f.pos, s.previous
    if not (p[a] and p[b]) then return end
    local d = sub(p[b],p[a])
    local size = length(d)
    if size < 0.055 or size > 1.15 then return end
    local axis = unit(d)
    local spin = f.spin[a]
    if not spin and prev and prev[a] and prev[b] then
        spin = mul(cross(unit(sub(prev[b],prev[a])),axis),1/f.dt)
    end
    local dw = Fedh.correction(axis,goal,spin or zero,s.weight,s.fade)
    local impulse = cap(mul(cross(dw,axis),inertia/(0.70*size)),limit)
    out(a,mix(p[a],p[b],0.85),impulse,a.."tip")
    out(a,mix(p[a],p[b],0.15),mul(impulse,-1),a.."base")
end

-- Approximate the missing police.mdl reference clips relative to the moving
-- pelvis and chest. The limbs follow the body when it rolls over.
local function pose(s,f,out)
    local p, phase = f.pos, s.phase
    local right = s.right
    if p.Rhip and p.Lhip then right = unit(sub(p.Rhip,p.Lhip),right) end
    local torso = unit(sub(p.head,p.pelvis),up)
    local forward = unit(cross(torso,right),s.forward)
    local air = s.air
    local bend = air and 0.24*math.sin(phase) or 0.17 + 0.31*s.buckle
    local goal = add(air and torso or up,mul(forward,bend))
    if not air then
        goal=add(goal,mul(s.right,s.side*(0.14*math.cos(phase)+0.24*s.buckle)))
        drive(s,f,out,"pelvis","chest",goal,2.1,8)
    end
    drive(s,f,out,"chest","head",goal,3.12,12)
    if air and p.neck then
        drive(s,f,out,"neck","head",add(torso,mul(forward,0.28)),0.21,2.4)
    end
    for i,side in ipairs(sides) do
        local sign = i == 1 and -1 or 1
        local cycle = sign * math.sin(phase)
        local hip,knee,ankle = side.."hip",side.."knee",side.."ankle"
        if air or s.mode=="titube" then
            local base = air and torso or up
            local swing = (air and 0.42 or 0.36) * cycle + 0.20 + 0.38*s.buckle
            local thigh = sub(mul(forward,swing),base)
            local calf = sub(thigh,mul(forward,0.46 + 0.36*sign*math.cos(phase) + 0.84*s.buckle))
            drive(s,f,out,hip,knee,thigh,1.74,7)
            drive(s,f,out,knee,ankle,calf,0.63,4)
            drive(s,f,out,ankle,side.."toe",add(forward,mul(base,0.15*cycle)),0.13,1.8)
        end
        if air then
            local spread = mul(right,sign*0.85)
            local arm = add(spread,add(mul(torso,0.48+0.52*cycle),mul(forward,0.32)))
            local elbow = add(mul(torso,0.65),mul(forward,0.75+0.3*cycle))
            drive(s,f,out,side.."shoulder",side.."elbow",arm,0.28,3.5)
            drive(s,f,out,side.."elbow",side.."hand",elbow,0.10,1.8)
        end
    end
end

local function bindHands(s,f,out)
    local p = f.pos
    if s.water then
        if f.now-s.water < 0.5 then return end
        s.anchor, s.offset = "head", zero
    elseif s.hit and not s.anchor and not s.air then
        local best = 0.45
        for key,pos in pairs(p) do
            local dist = length(sub(pos,s.hit))
            if dist < best then
                best, s.anchor, s.offset = dist, key, sub(s.hit,pos)
            end
        end
        s.hit = nil
    end
    if not (s.anchor and p[s.anchor]) then return end
    local target = add(p[s.anchor],s.offset)
    -- Replace the weld after 0.5 s with a bounded, stiffer spring.
    local k = s.water and 500 or (f.now-s.start >= 0.5 and 720 or 300)
    for _,side in ipairs(sides) do
        local hand = side.."hand"
        if p[hand] and hand ~= s.anchor then
            local d = sub(target,p[hand])
            local prev = s.previous
            if prev and prev[hand] and prev[s.anchor] then
                local old = sub(add(prev[s.anchor],s.offset),prev[hand])
                d = add(d,mul(sub(d,old),0.035/f.dt))
            end
            spring(out,p,hand,s.anchor,d,k,f.dt,2.8)
        end
    end
end

function Fedh.new(now,velocity,facing,hit)
    local front = unit(flat(facing),vec(0,1,0))
    local speed = length(flat(velocity))
    return {start=now, originTime=now, running=speed>=30*SU,
        duration=1.28+0.27*clamp(speed/2,0,1), speed=clamp(speed,0.65,1.12),
        travel=unit(flat(velocity),front), forward=front, right=cross(front,up),
        rest={}, hit=hit, weight=1, fade=1, phase=0, buckle=0}
end

-- Two uneven transfers of weight. Support follows vertical speed and fades
-- out as the knees fold. Never try to stand a fallen body back up.
local function stagger(s,f,out,age)
    local p=f.pos
    local progress=age/s.duration
    s.buckle=clamp((progress-0.74)/0.26,0,1)
    s.phase=math.pi*(2.65*progress+0.12)*s.side
    local sway=s.side*math.cos(s.phase)
    local target=add(mul(s.travel,s.speed*(1-0.28*progress)),mul(s.right,0.36*sway))
    local steering=cap(mul(sub(target,flat(f.velocity)),5),3.0)
    local vz=0.55*f.chestVz+0.45*f.velocity.z
    local lift=clamp(9.2-6*vz,0,12.5)
    local force=mul(add(steering,mul(up,lift)),(s.mass or 80)*f.dt*(1-s.buckle))
    -- Split long frames into bounded impulses at the same two points.
    local count=math.max(1,math.ceil(length(force)/28))
    for i=1,count do
        local impulse=mul(force,0.5/count)
        out("chest",p.chest,impulse,"balanceChest"..i,true)
        out("pelvis",p.pelvis,impulse,"balanceHips"..i,true)
    end
    if not s.running and s.buckle==0 then
        elastic(s,p,out,"pelvis","chest",f.dt)
        for _,side in ipairs(sides) do elastic(s,p,out,side.."hip",side.."knee",f.dt,side.."ankle") end
    end
    bindHands(s,f,out)
    pose(s,f,out)
end

local function pulse(t,center,width)
    local x=clamp(1-math.abs(t-center)/width,0,1)
    return x*x*(3-2*x)
end

-- A small turn about the spine, then a smaller recoil. Equal and opposite
-- impulses about the chest add torque without pushing the body along the floor.
local function settle(s,f,out,t)
    if t<0.12 then return end
    local p=f.pos
    local axis=unit(sub(p.head,p.pelvis),unit(sub(p.chest,p.pelvis),s.forward))
    local across=p.Rshoulder and p.Lshoulder and sub(p.Rshoulder,p.Lshoulder)
    if not across and p.Rhip and p.Lhip then across=sub(p.Rhip,p.Lhip) end
    local normal=unit(cross(axis,across or s.right),unit(cross(axis,up),s.forward))
    local right=unit(cross(normal,axis),s.right)
    local spin=f.spin.chest and dot(f.spin.chest,axis)
    if not spin and s.lastRight then spin=dot(cross(s.lastRight,right),axis)/f.dt end
    s.lastRight=right
    -- The first lobe turns the body, the second brakes it. Cut the drive
    -- early if contact with a slope is already turning it in that direction.
    local turn=pulse(t,0.27,0.15)-pulse(t,0.56,0.15)
        -0.36*pulse(t,1.09,0.17)+0.36*pulse(t,1.43,0.17)
    local torque=turn*s.side*10-clamp((spin or 0)*3,-5,5)*s.fade
    local j=mul(normal,clamp(torque*f.dt/0.28,-4.5,4.5))
    out("chest",add(p.chest,mul(right,0.14)),j,"rollRight")
    out("chest",sub(p.chest,mul(right,0.14)),mul(j,-1),"rollLeft")

    local effort=pulse(t,0.43,0.27)+0.82*pulse(t,1.23,0.32)+0.80*pulse(t,2.26,0.52)
    if effort<=0 then return end
    local side=(s.side>0) == (t<0.9 or t>1.8) and "R" or "L"
    local hand,knee=side.."hand",side.."knee"
    if p[hand] then
        local target=mix(p.pelvis,p.chest,0.65)
        spring(out,p,hand,"chest",cap(sub(target,p[hand]),0.45),190*effort*s.fade,f.dt,2.4)
    end
    if p[knee] then
        local curl=add(mul(axis,0.32),mul(normal,0.14))
        spring(out,p,knee,"pelvis",curl,240*effort*s.fade,f.dt,2.6)
    end
end

-- The first body contact starts a single clock. Bounces never restart it.
function Fedh.step(s,f,out)
    local t,p=f.now,f.pos
    local age=t-s.start
    if age<0 or age>=12 then return false end
    if not s.side then
        local lateral=s.hit and dot(sub(s.hit,p.chest),s.right) or 0
        if math.abs(lateral)<0.02 then lateral=dot(s.travel,s.right) end
        s.side=lateral<0 and -1 or 1
    end
    local low=f.height and f.height<0.30 and f.velocity.z > -1.5
    local collapsed=p.head.z-p.pelvis.z<0.25
    local falling=not f.ground and not f.contact
    if f.wet and not s.landed then s.water=s.water or t end
    if not s.landed and not s.water then
        -- Missing ray results degrade to posture and vertical speed.
        local settled=(not f.height or (collapsed and f.height<0.5)) and math.abs(f.velocity.z)<0.85
            and (collapsed or age>=s.duration+0.60)
        if f.contact or low or (f.ground and settled) then s.landed=t end
    end
    if s.landed or s.water then
        local elapsed=t-(s.landed or s.water)
        if elapsed>=3 then return false end
        s.fade=1-elapsed/3
        if s.water then
            s.mode="eau"
            bindHands(s,f,out)
        elseif falling or (f.height and f.height>0.52 and not f.contact) then
            s.mode="chute"
        else
            s.mode="sol"
            settle(s,f,out,elapsed)
        end
    elseif falling then
        s.mode,s.air="air",true
        s.rate=clamp(-f.velocity.z/(600*SU),0.5,1.5)
        s.phase=s.phase+2*math.pi*f.dt*s.rate
        pose(s,f,out)
    elseif s.air or s.mode=="chute" or age>=s.duration or collapsed
        or (f.height and f.height<0.78) or f.velocity.z < -2.6 then
        s.mode="chute"
    else
        s.mode="titube"
        stagger(s,f,out,age)
    end
    s.previous=p
    return true
end

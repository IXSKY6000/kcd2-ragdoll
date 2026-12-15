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

function Fedh.support(vz, distance, age)
    return -vz * 24.297474 * 0.99 * (1-clamp(distance/(80*SU),0,1))
        * clamp(1-age,0,1)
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
    local hipsUp = unit(cross(right,s.forward),up)
    local air = s.air
    local bend = air and 0.24*math.sin(phase) or 0.34 + 0.08*math.cos(phase)
    local goal = add(air and torso or hipsUp,mul(forward,bend))
    drive(s,f,out,"chest","head",goal,3.12,12)
    if air and p.neck then
        drive(s,f,out,"neck","head",add(torso,mul(forward,0.28)),0.21,2.4)
    end
    for i,side in ipairs(sides) do
        local sign = i == 1 and -1 or 1
        local cycle = sign * math.sin(phase)
        local hip,knee,ankle = side.."hip",side.."knee",side.."ankle"
        if air or s.running then
            local base = air and torso or hipsUp
            local swing = (air and 0.42 or 0.73) * cycle + 0.21
            local thigh = sub(mul(forward,swing),base)
            local calf = sub(thigh,mul(forward,0.55 + 0.45*sign*math.cos(phase)))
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
    return {start=now, originTime=now, running=length(flat(velocity)) >= 30*SU,
        phase=0.9*2*math.pi, forward=front, right=cross(front,up),
        rest={}, hit=hit, weight=1, fade=1}
end

-- One controller per newly dead NPC. Dropping its table frees all links.
function Fedh.step(s,f,out)
    local t, p = f.now, f.pos
    local age = t-s.start
    if age < 0 or t-s.originTime > 12 then return false end
    if f.contact then s.lastContact=t end
    local since = s.lastContact and t-s.lastContact or 2
    s.weight = since < 0.2 and 0 or math.min(since,1)
    if not s.air and not f.ground and since >= 1 then
        s.air, s.start, s.phase, s.anchor, s.hit = true,t,0,nil,nil
        age = 0
    end
    if s.air and f.wet and not s.dying then s.water,s.dying=t,t end
    if age > 1 and dot(f.velocity,f.velocity) < 150*SU*SU and not s.dying then
        if not s.air then return false end
        s.dying=t
    end
    if s.dying then
        s.fade = clamp(1-(t-s.dying)/5,0,1)
        if s.fade <= 0 then return false end
    end
    s.origin = s.origin or p.chest
    local offset = flat(sub(p.chest,s.origin))
    if s.air then
        s.rate = clamp(-f.velocity.z/(600*SU),0.5,1.5)
    else
        s.rate = clamp(dot(offset,s.forward)/(20*SU),-2,2)
    end
    s.phase = s.phase + 2*math.pi*f.dt*s.rate
    if not s.air and not s.running and age < 2 then
        elastic(s,p,out,"pelvis","chest",f.dt)
        for _,side in ipairs(sides) do elastic(s,p,out,side.."hip",side.."knee",f.dt,side.."ankle") end
    end
    bindHands(s,f,out)
    if s.weight > 0 and not (s.water and t-s.water >= 0.5) then
        if not s.air and since >= 1 then
            local lift = Fedh.support(f.chestVz,length(offset),age)
            out("chest",p.chest,mul(up,clamp(lift,-14,14)),"support")
        end
        pose(s,f,out)
    end
    s.previous=p
    return true
end

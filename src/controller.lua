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
    local angle = math.acos(clamp(dot(axis,unit(goal)),-1,1))
    local wanted = mul(unit(err),angle * 15 * weight)
    local transverse = sub(spin,mul(axis,dot(axis,spin)))
    return mul(cap(sub(wanted,transverse),MAX_DW),fade)
end

-- Use a couple on a physical segment for I * delta(omega). The game owns
-- mass and inertia. Values here approximate transverse inertia, not overrides.
local function drive(s,f,out,a,b,goal,inertia,limit,gain)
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
    local dw = Fedh.correction(axis,goal,spin or zero,1,1)
    local impulse = mul(cap(mul(cross(dw,axis),inertia/(0.70*size)),limit),gain or 1)
    out(a,mix(p[a],p[b],0.85),impulse,a.."tip")
    out(a,mix(p[a],p[b],0.15),mul(impulse,-1),a.."base")
end

local function perpendicular(v,axis)
    return sub(v,mul(axis,dot(v,axis)))
end

-- Construct a right-handed frame from the actual pose, including when prone.
local function bodyFrame(s,p)
    local axis=unit(sub(p.head,p.pelvis),up)
    local across
    if p.Rshoulder and p.Lshoulder then across=sub(p.Rshoulder,p.Lshoulder) end
    if (not across or length(across)<0.08) and p.Rhip and p.Lhip then
        across=sub(p.Rhip,p.Lhip)
    end
    local lateral=perpendicular(across or s.right,axis)
    local right=unit(lateral,unit(cross(s.forward,axis),unit(cross(up,axis),s.right)))
    return axis,right,cross(axis,right),across~=nil and length(lateral)>0.06
end

-- Solve the triangle with measured link lengths. Project the requested
-- end position into the reachable shell, then choose the bend with a pole.
local function solveLimb(root,joint,tip,target,pole)
    local a,b=length(sub(joint,root)),length(sub(tip,joint))
    if a<0.08 or b<0.08 or a>0.75 or b>0.75 then return end
    local d=sub(target,root)
    local axis=unit(d,unit(sub(tip,root),up))
    local span=clamp(length(d),math.abs(a-b)+0.01,a+b-0.003)
    local along=(a*a-b*b+span*span)/(2*span)
    local bend=unit(perpendicular(pole,axis),unit(perpendicular(sub(joint,root),axis)))
    local apex=add(mul(axis,along),mul(bend,math.sqrt(math.max(0,a*a-along*along))))
    return add(root,apex),add(root,mul(axis,span))
end

-- Internal forces always have a reaction on the other segment. No net
-- translation is requested. Only the environment can supply external support.
local function pair(out,a,pa,b,pb,impulse,channel)
    out(a,pa,impulse,channel.."+")
    out(b,pb,mul(impulse,-1),channel.."-")
end

local function smooth(u)
    u=clamp(u,0,1)
    return u*u*(3-2*u)
end

function Fedh.new(now,velocity,facing,hit)
    local front=unit(flat(facing),vec(0,1,0))
    local speed=length(flat(velocity))
    return {start=now,originTime=now,running=speed>=30*SU,
        duration=cfg.appuis*(1.18+0.29*clamp(speed/2,0,1)),forward=front,right=cross(front,up),
        travel=speed>0.12 and unit(flat(velocity)) or front,
        hit=hit,phase=0,steps=0,plants={},mass=80}
end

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
local function mix(a,b,t) return add(a,mul(sub(b,a),t)) end
local function clamp(n,a,b) return math.max(a,math.min(b,n)) end

local sides = {"L", "R"}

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

function Fedh.new(now,facing)
    local front=unit(flat(facing),vec(0,1,0))
    return {start=now,forward=front,right=cross(front,up),mass=80,turns=0}
end

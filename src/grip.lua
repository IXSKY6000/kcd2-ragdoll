-- A massless, elastic cord. Both ends are recomputed from the current
-- skeleton. No constraint, entity or world-space attachment lives in the game.
local function cord(s,f,out,side,arm,point,anchor,target,slack,gain)
    if cfg.guide==0 or arm==anchor then return end
    local delta=sub(target,point)
    local d=length(delta)
    if d>1.65 then return end
    local last=s.previousCords[side]
    local rate=0
    if last and last.arm==arm and last.anchor==anchor then
        -- Differentiate separation, so translating and rolling together
        -- adds no damping force. Ignore gaps and changes of target.
        local dt=f.now-last.time
        if dt>0 and dt<=0.10 then rate=clamp((d-last.length)/dt,-3,3) end
    end
    s.cords[side]={length=d,time=f.now,arm=arm,anchor=anchor}
    if d<=slack then return end
    local tension=clamp(920*(d-slack)+58*rate,0,180)
    local impulse=math.min(tension*f.dt*gain*cfg.prise,6.2)
    if impulse<=0 then return end
    -- Equal, opposite and collinear. No external force or net torque.
    pair(out,arm,point,anchor,target,mul(delta,impulse/d),"cord"..side)
end

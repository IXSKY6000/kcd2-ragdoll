-- Use an explicitly numbered, breakable point constraint on the forearm.
-- Never use a default part (root), an unbounded pull, or a permanent pivot.
local function releaseGrip(s,side,e)
    local id=s.grips and s.grips[side]
    if not id then return end
    if not e then
        local ok,entity=pcall(System.GetEntity,s.id)
        if ok then e=entity end
    end
    if e and e.id==s.id then
        request(e,"SetPhysicParams",PHYSICPARAM_REMOVE_CONSTRAINT,{id=id})
    end
    s.grips[side]=nil
    s.gripKeys[side]=nil
end

local function releaseGrips(s,e)
    if s.grips then
        for _,side in ipairs(sides) do releaseGrip(s,side,e) end
    end
end

local function guideArm(e,s,side,wrist,aim,gain,elbowOnly)
    if cfg.guide==0 or gain<0.08 or not (e.SetPhysicParams and PHYSICPARAM_CONSTRAINT
        and PHYSICPARAM_REMOVE_CONSTRAINT) or length(s.motion)>2.0 then return false end
    local joint=s.joints[side.."elbow"]
    if not elbowOnly and (not joint or not joint.id or s.unread[side.."elbow"]) then
        joint=s.joints[side.."hand"]
    end
    if not joint or not joint.id or joint.proxy or joint.id<=0 or not vector(aim) or not vector(wrist) then return false end
    s.grips=s.grips or {}
    s.gripKeys=s.gripKeys or {}
    local key=joint.id..(elbowOnly and "elbow" or "wrist")
    if s.grips[side] and s.gripKeys[side]~=key then releaseGrip(s,side,e) end
    local id=s.grips[side]
    local power=clamp(cfg.prise*cfg.force*gain,0.1,1.6)
    if not id then
        -- Start at the current wrist. A distant initial pivot would attach
        -- the wrong point on the moving bone. Each NPC owns its own IDs.
        id=side=="L" and 46101 or 46102
        local params={id=id,entity_part_id_1=joint.id,pivot=wrist,
            max_pull_force=240*power,hardness_lin=14,damping=1}
        local ok,result=pcall(e.SetPhysicParams,e,PHYSICPARAM_CONSTRAINT,params)
        if not ok or result==false or result==0 then
            s.guideRefused=true
            return false
        end
        s.grips[side]=id
        s.gripKeys[side]=key
    end
    -- Only move the world endpoint. Limit the instantaneous error so a
    -- rolling torso cannot yank the entire body across the ground.
    local nextPoint=add(wrist,cap(sub(aim,wrist),0.145))
    local ok=request(e,"SetPhysicParams",PHYSICPARAM_CONSTRAINT,
        {id=id,action=1,pivot1=nextPoint,max_pull_force=240*power})
    if not ok then
        releaseGrip(s,side,e)
        s.guideRefused=true
        return false
    end
    s.gripTick[side]=true
    return true
end

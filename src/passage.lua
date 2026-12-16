-- Only visual reaction parameters. Never set NearColDist (logical contact),
-- solver LOD, time scale, damage or any character's animation speed.
local visualSettings={
    {"wh_cs_WeaponProcSolverNearColDistVisualFilter",3},
    {"wh_cs_WeaponSolverNearColDistVisualFilter",3},
    {"wh_cs_WeaponSolverForceRecoilIntensityPos",0},
    {"wh_cs_WeaponSolverForceRecoilIntensityRot",0}
}

local function readSetting(key)
    local ok,value=pcall(System.GetCVar,key)
    local n=ok and tonumber(value)
    if n and n==n and math.abs(n)<math.huge then return n end
end

-- The two solvers can expose the same variable through different names.
-- Save only actual changes and undo in reverse order. A successful Lua
-- call is not proof of a change on a retail build.
local function setVisuals(p)
    local report={}
    local accepted=0
    for _,pair in ipairs(visualSettings) do
        local key,wanted=pair[1],pair[2]
        local before=readSetting(key)
        local state="absent"
        if before then
            if before==wanted or (wanted>0 and before>wanted) then
                state="deja regle"
                accepted=accepted+1
            elseif System.SetCVar then
                pcall(System.SetCVar,key,wanted)
                local actual=readSetting(key)
                if actual~=before then
                    p.saved[#p.saved+1]={key=key,original=before,applied=actual or wanted}
                end
                state=tostring(before).."->"..tostring(actual)
                if actual==wanted then accepted=accepted+1 end
            else
                state="lecture seule"
            end
        end
        report[#report+1]=key.."="..state
    end
    p.report=table.concat(report," | ")
    return accepted
end

-- Segment vs. bounds in world coordinates. Used only to anticipate the
-- visual reaction to an already fallen body, never to initiate a contact.
local function intersectsBox(a,b,lo,hi,r)
    local enter,leave=0,1
    for _,k in ipairs({"x","y","z"}) do
        local delta=b[k]-a[k]
        local low,high=lo[k]-r-a[k],hi[k]+r-a[k]
        if math.abs(delta)<1e-6 then
            if low>0 or high<0 then return false end
        else
            local u,v=low/delta,high/delta
            enter=math.max(enter,math.min(u,v))
            leave=math.min(leave,math.max(u,v))
            if enter>leave then return false end
        end
    end
    return true
end

local function motion(shape)
    local seg,prev=shape.sample,shape.previous
    if not seg or not prev then return end
    local dt=seg.time-prev.time
    if dt<=0 or dt>0.08 then return end
    local da,db=sub(seg.a,prev.a),sub(seg.b,prev.b)
    local move=math.max(length(da),length(db))
    if move<0.8*dt or move>0.65 then return end
    return dt,da,db,move
end

local function approaching(bodies,shape)
    if not next(bodies) then return end
    local dt,da,db,move=motion(shape)
    if not dt then return end
    local seg,prev=shape.sample,shape.previous
    -- At most 40 ms ahead and 20 cm beyond the observed pose.
    local gain=math.min(0.04/dt,0.2/move)
    local a,b=add(seg.a,mul(da,gain)),add(seg.b,mul(db,gain))
    for id in pairs(bodies) do
        local body=System.GetEntity(id)
        if body and body.id==id and body.GetWorldBBox and bodyKind(body) then
            local ok,lo,hi=pcall(body.GetWorldBBox,body)
            if ok and vector(lo) and vector(hi) and length(sub(hi,lo))<3.6
                and hi.x>lo.x and hi.y>lo.y and hi.z>lo.z
                and not intersectsBox(prev.a,prev.b,lo,hi,seg.radius)
                and intersectsBox(a,b,lo,hi,seg.radius) then
                return id
            end
        end
    end
end

-- Check for a wall, prop, living actor or an unidentified part before
-- opening a global visual filter. This does not control fed_tout physics.
local function surrounding(shape,owner,item)
    local e=owned(shape)
    local result=optional(e,"CheckCollisions",ent_all or 287,solid)
    if type(result)~="table" then return nil,true end
    local list=type(result.contacts)=="table" and result.contacts or nil
    local entities=type(result.entities)=="table" and (not list or not next(list))
    if entities then list=result.entities end
    if not list then return nil,true end
    local target
    for _,hit in pairs(list) do
        local collider=type(hit)=="table" and (entities and hit or hit.collider)
        local id=type(collider)=="table" and collider.id
        if not id then return nil,true end
        if id~=owner and id~=item then
            local body=System.GetEntity(id)
            if not body or body.id~=id or not bodyKind(body) then return nil,true end
            target=id
        end
    end
    return target,false
end

local function newPassage(log,notice,warn)
    local p={saved={},count=0,last="en attente",report="",cooldown=0}

    function p.restore()
        p.untilTime,p.shape,p.target=nil,nil,nil
        for i=#p.saved,1,-1 do
            local s=p.saved[i]
            local current=readSetting(s.key)
            -- Respect a newer change from the player or another mod.
            if current==s.applied or current==nil then
                pcall(System.SetCVar,s.key,s.original)
                current=readSetting(s.key)
                if current~=s.original then
                    s.tries=(s.tries or 0)+1
                    if s.tries>=3 then
                        warn("restauration "..s.key,"valeur initiale "..tostring(s.original))
                        notice("Verifier "..s.key.." = "..tostring(s.original))
                    end
                end
            end
            if current==s.original or (current and current~=s.applied) or (s.tries or 0)>=3 then
                table.remove(p.saved,i)
            end
        end
    end

    function p.reset()
        p.restore()
        p.cooldown=0
    end

    local function start(now,shape,id,reason)
        if p.untilTime or #p.saved>0 or now<p.cooldown then return end
        local accepted=setVisuals(p)
        p.count=p.count+1
        p.last=string.format("%s | %d/%d reglages confirmes",reason,accepted,#visualSettings)
        log("Passage "..p.last.." | "..p.report)
        if accepted==0 then
            p.restore()
            p.cooldown=now+3
            notice("Passage indisponible | fed_passage")
            return
        end
        p.shape,p.target,p.untilTime=shape,id,now+0.18
        p.cooldown=now+0.28
        notice("Passage "..p.last)
    end

    local function carrier(ctx,hero)
        if cfg.actif==0 or cfg.passage==0 or cfg.contact==0 or not hero or carrying(hero)
            or not yes(optional(hero.human,"IsWeaponDrawn")) or yes(optional(hero.human,"IsMounted"))
            or yes(optional(hero.actor,"IsDead")) or yes(optional(hero.actor,"IsUnconscious")) then return end
        return ctx.holders[hero.id]
    end

    -- The player hit signal can precede the health change. The caller also
    -- checks on the first positive-to-zero sample, never predicting damage.
    function p.fatal(ctx,hero,body,now,requireContact)
        if p.untilTime or now<p.cooldown then return end
        local hands=carrier(ctx,hero)
        if not hands or not body or not bodyKind(body) then return end
        local pos=vector(optional(body,"GetWorldPos"))
        local root=vector(optional(hero,"GetWorldPos"))
        if not pos or not root or length(sub(pos,root))>3.5 then return end
        for i,state in ipairs(hands) do
            local shape=state.proxy
            if shape and shape.sample and now-shape.time>=0 and now-shape.time<=0.08
                and handItem(hero,i-1)==state.itemId then
                local actual,blocked=surrounding(shape,hero.id,state.worldId)
                if not blocked and (not requireContact or (actual==body.id and motion(shape))) then
                    start(now,shape,body.id,requireContact and "fatal au contact" or "fatal")
                    return
                end
            end
        end
    end

    function p.update(ctx,hero,now)
        if not p.untilTime and #p.saved>0 then p.restore() end
        local hands=carrier(ctx,hero)
        if not hands then p.restore() return end
        if p.untilTime then
            local body=System.GetEntity(p.target)
            if now<p.untilTime and body and body.id==p.target and bodyKind(body) then
                for _,state in ipairs(hands) do
                    if state.proxy==p.shape and p.shape.sample then
                        local _,blocked=surrounding(p.shape,hero.id,state.worldId)
                        if not blocked then return end
                    end
                end
            end
            p.restore()
        end
        if now<p.cooldown then return end
        for _,state in ipairs(hands) do
            local shape=state.proxy
            if shape and shape.sample then
                local predicted=approaching(ctx.bodies,shape)
                if predicted or shape.newContact then
                    local actual,blocked=surrounding(shape,hero.id,state.worldId)
                    if not blocked and (actual or predicted) then
                        start(now,shape,actual or predicted,actual and "corps" or "approche")
                        return
                    end
                end
            end
        end
    end
    return p
end

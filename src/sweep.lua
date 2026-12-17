-- Additional contact evidence for high gains. Some sleeping characters
-- have a readable skeleton but do not appear in physics queries.
local function joints(body)
    local names={}
    if not body.GetBoneNameFromTable or not body.GetBonePos then return names end
    for i=0,255 do
        local name=optional(body,"GetBoneNameFromTable",i)
        if type(name)~="string" or name=="" then break end
        local key=name:lower():gsub("^.*[:|/]",""):gsub("[^a-z0-9]",""):gsub("^bip%d*","")
        local radius
        if key=="hips" or key=="pelvis" or key=="chest" or key:match("^spine%d*$") then
            radius=.145
        elseif key=="head" or key=="neck" then
            if key=="head" then names.head=true end
            radius=.10
        elseif key:match("arm$") or key:match("hand$") or key:match("thigh$") or key:match("calf$")
            or key:match("leg$") or key:match("foot$") or key:match("shoulder$") then
            radius=.085
        end
        if radius then names[#names+1]={name,radius} end
        if #names>=24 then break end
    end
    return names
end

-- Nearest point on the path of a particular sphere during one tick.
local function closest(a,b,point)
    local x,y,z=b.x-a.x,b.y-a.y,b.z-a.z
    local dx,dy,dz=point.x-a.x,point.y-a.y,point.z-a.z
    local u=clamp((x*dx+y*dy+z*dz)/math.max(1e-10,x*x+y*y+z*z),0,1)
    dx,dy,dz=dx-u*x,dy-u*y,dz-u*z
    return dx*dx+dy*dy+dz*dz,u
end

local function nearJoint(ctx,p,body,prev,centers,visit)
    local root=vector(optional(body,"GetWorldPos"))
    if not root or length(sub(root,centers[0]))>3.5 then return end
    local names=ctx.rigs[body.id]
    if not names then names=joints(body) ctx.rigs[body.id]=names end
    local function check(point,radius)
        if not point or length(sub(point,root))>2.6 or dot(point,point)==0 then return end
        local limit=(p.radius+radius)^2
        for i=0,p.parts-1 do
            local d,u=closest(prev[i],centers[i],point)
            if d<=limit then visit(body.id,i,mix(prev[i],centers[i],u),nil,"squelette") end
        end
    end
    for _,joint in ipairs(names) do
        check(vector(optional(body,"GetBonePos",joint[1])),joint[2])
    end
    if #names==0 then
        check(vector(optional(body,"GetCenterOfMassPos")),.13)
    end
    if not names.head then check(vector(optional(body.actor,"GetHeadPos")),.10) end
end

-- Keep a short history of measured passes. A cut can stop or reverse
-- before OnHit, especially when the head collider has already vanished.
local function rememberPass(p,prev,centers,dt,now)
    local trail=p.trail or {}
    while #trail>0 and (now-trail[1].at>.18 or #trail>=12) do table.remove(trail,1) end
    p.recent={a=prev,b=centers,dt=dt,at=now}
    trail[#trail+1]=p.recent
    p.trail=trail
end

local function matchPass(p,point,now)
    local best
    for _,r in ipairs(p.trail or {}) do
        if now>=r.at and now-r.at<=.18 then
            for i=0,p.parts-1 do
                local a,b=r.a[i],r.b[i]
                local d,u=closest(a,b,point)
                if d<=(p.radius+.19)^2 then
                    local v=mul(sub(b,a),1/r.dt)
                    local speed=length(v)
                    if speed>=.2 and (not best or speed>best.speed) then
                        best={index=i,velocity=v,speed=speed,source="passage",point=mix(a,b,u),fist=p.fist}
                    end
                end
            end
        end
    end
    return best
end

local function extraContacts(ctx,p,owner,centers,prev,dt,now,choices,visit)
    local moving=false
    for i=0,p.parts-1 do
        if length(sub(centers[i],prev[i]))>=dt*.2 then moving=true break end
    end
    -- A hit can arrive just after the game has stopped the swing. Match
    -- its reported position and owner to this sensor's current or last pass.
    local last=p.recent
    if last and now-last.at>.12 then last=nil end
    if moving then rememberPass(p,prev,centers,dt,now) end
    for id,h in pairs(ctx.hits) do
        if h.owner==owner and not choices[id] then
            local pass=matchPass(p,h.point,now)
            if pass then visit(id,pass.index,pass.point,h.part,"OnHit",pass.velocity) end
        end
    end
    if moving or next(ctx.falls) then
        for id in pairs(ctx.near) do
            if id~=owner and not choices[id] and not ctx.cooldown[id] and (moving or ctx.falls[id]) then
                local body=System.GetEntity(id)
                if body and body.id==id and bodyKind(body) then
                    if moving then nearJoint(ctx,p,body,prev,centers,visit) end
                    if last and ctx.falls[id] and not choices[id] then
                        nearJoint(ctx,p,body,last.a,last.b,function(_,i,point,part,source)
                            visit(id,i,point,part,source,mul(sub(last.b[i],last.a[i]),1/last.dt))
                        end)
                    end
                end
            end
        end
    end
end

-- At death the living collider can disappear before the ragdoll exists.
-- Cache a sphere pass through the NPC's position across that gap. Do not
-- rely on a second engine contact or on the held model staying visible.
local function deathPass(ctx,body,now)
    if ctx.shots[body.id] or ctx.fire then return end
    local hit=ctx.hits[body.id]
    if hit and now-hit.at>.18 then return end
    if hit and hit.pass then return hit.pass end
    local root=vector(optional(body,"GetWorldPos"))
    local head=vector(optional(body.actor,"GetHeadPos"))
    if not root then return end
    if not hit and cfg.force<10 and (not head or length(head)<1e-5 or length(sub(head,root))>2.6) then return end
    local best
    for owner,carrier in pairs(ctx.holders) do
        if owner~=body.id and (not hit or hit.owner==owner) then
            for _,state in ipairs(carrier) do
                local p=state.proxy
                local r=p and p.recent
                if p and (hit or cfg.force<10) then
                    local pass=matchPass(p,hit and hit.point or head,now)
                    if pass and pass.speed>=.6 and (not best or pass.speed>best.speed) then best=pass end
                elseif r and now>=r.at and now-r.at<=.18 then
                    for i=0,p.parts-1 do
                        local a,b=r.a[i],r.b[i]
                        local point=vec(root.x,root.y,clamp(b.z,root.z-.15,root.z+1.85))
                        local d=closest(a,b,point)
                        local v=mul(sub(b,a),1/r.dt)
                        local speed=length(v)
                        if d<=(p.radius+.32)^2 and speed>=.6
                            and (not best or speed>best.speed) then
                            best={index=i,velocity=v,speed=speed,source="passage"}
                        end
                    end
                end
            end
        end
    end
    return best
end

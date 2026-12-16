-- Only a game-reported impact can arm a shot. The orientation of a held
-- model at impact time tells us nothing about a projectile already in flight.
local shotTypes={arrow="fleche",bolt="carreau",bullet="balle",projectile="projectile"}

local function shotType(hero,hit,pos)
    local kind=type(hit.type)=="string" and hit.type:lower()
    if shotTypes[kind] then return shotTypes[kind] end
    if kind=="melee" then return end
    if validHandle(hit.projectileId) or (type(hit.projectile)=="table" and validHandle(hit.projectile.id)) then
        return "projectile"
    end
    -- Some builds send a generic hit. Accept it only beyond melee reach
    -- while one of the three known ranged item classes is in hand.
    if kind and kind~="normal" then return end
    local root=vector(optional(hero,"GetWorldPos"))
    if not root or length(sub(pos,root))<=2.5 or not ItemManager or not ItemManager.GetItem then return end
    for hand=0,1 do
        local id=handItem(hero,hand)
        if id then
            local ok,item=pcall(ItemManager.GetItem,id)
            if ok and item then
                for _,spec in ipairs(kitItems) do
                    if spec.amount==1 and item.class==spec.class then return spec.name end
                end
            end
        end
    end
end

local function recordShot(ctx,hero,hit,shooter,id,pos,now,source)
    ctx.shots[id]=nil
    if shooter~=hero.id or id==hero.id or not pos or dot(pos,pos)==0 or ctx.pickup then return end
    local kind=shotType(hero,hit,pos)
    if not kind then return end
    ctx.hits[id]=nil
    local dir=vector(hit.dir)
    ctx.lastShot="Dernier tir | "..kind.." | "..source
    if not dir or length(dir)<=1e-5 then
        ctx.lastShot=ctx.lastShot.." | direction absente"
        return true
    end
    -- OnHit.dir is a direction, not a velocity. Use the existing full
    -- response threshold as reference speed, independent of vector length.
    ctx.shots[id]={at=now,point=pos,part=partNumber(hit.ipart) or -1,
        velocity=mul(unit(dir),1.2),speed=1.2,shot="tir "..kind,source=source}
    return true
end

local function processShots(ctx,now,onContact)
    for id,c in pairs(ctx.shots) do
        if ctx.cooldown[id] or cfg.force==0 or now<c.at or now-c.at>.2 then
            ctx.shots[id]=nil
        else
            local body=System.GetEntity(id)
            local kind=body and body.id==id and bodyKind(body)
            if kind then
                ctx.shots[id]=nil
                ctx.count=ctx.count+1
                applyPush(ctx,body,c,kind,nil,0,now,onContact,true)
            end
        end
    end
end

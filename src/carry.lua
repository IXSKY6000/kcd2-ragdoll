-- BasicAIActions.GetActions registers BasicAIActions.OnGrabCorpse as the
-- grab_body callback. Capture its exact target before RequestGrabCorpse.
local wrappedActions
local function listenPickup(begin,warn)
    local actions=BasicAIActions
    if not actions or actions==wrappedActions or type(actions.OnGrabCorpse)~="function" then return end
    local previous=actions.OnGrabCorpse
    wrappedActions=actions
    actions.OnGrabCorpse=function(body,user,...)
        local ok,err=pcall(begin,body,user)
        if not ok then warn("debut portage",err) end
        return previous(body,user,...)
    end
end

local function linkedTo(body,hero)
    local parent=optional(body,"GetParent")
    local link=optional(body.actor,"GetLinkedEntity")
    return (type(parent)=="table" and parent.id==hero.id)
        or (type(link)=="table" and link.id==hero.id)
end

-- Some loaders capture the action before the mod starts. A confirmed link
-- is usable in that case. Never infer the carried body from proximity alone.
local function linkedCorpse(ctx,hero)
    for id in pairs(ctx.near) do
        local e=System.GetEntity(id)
        if e and e.id==id and id~=hero.id and e.actor and yes(optional(e.actor,"IsDead"))
            and linkedTo(e,hero) then return e end
    end
end

local function pickupState(body,hero,now)
    return {id=body.id,class=body.class,owner=hero.id,start=now}
end

local function finishPickup(s,log)
    if not s.changed then return end
    local body=System.GetEntity(s.id)
    if not body or body.id~=s.id or body.class~=s.class or not body.actor then return end
    request(body,"ForceCharacterUpdate",0,false)
    if yes(optional(body.actor,"IsDead")) and not yes(optional(body.actor,"IsUnconscious"))
        and not attached(body) and profileOf(body.actor)=="unragdoll" then
        request(body.actor,"SetPhysicalizationProfile","ragdoll")
    end
    log("Depose | profil="..tostring(profileOf(body.actor)))
end

local function updatePickup(s,hero,now,log)
    if now<s.start or hero.id~=s.owner then return end
    local body=System.GetEntity(s.id)
    if not body or body.id~=s.id or body.class~=s.class or not body.actor then return end
    local held=carrying(hero)
    if not held and not s.held then
        -- An interrupted or refused request never changes the physics profile.
        if now-s.start<=3 and cfg.actif==1 then return s end
        return
    end
    local dead=yes(optional(body.actor,"IsDead")) and not yes(optional(body.actor,"IsUnconscious"))
    if held then
        s.held=s.held or now
        s.drop=nil
        -- Give the stock carry action first chance to leave ragdoll. Only
        -- release a persistent ragdoll after the player actually picked it up.
        if not s.checked and now-s.held>=.10 then
            if now-s.held<1 and yes(optional(body,"IsHidden")) then return s end
            s.checked=true
            if cfg.actif==1 and cfg.mort==2 and dead and not excluded(body)
                and profileOf(body.actor)=="ragdoll" then
                s.changed=request(body.actor,"SetPhysicalizationProfile","unragdoll")
                if s.changed then request(body,"ForceCharacterUpdate",0,true) end
                log("Portage | profil="..tostring(profileOf(body.actor)))
            end
        end
        return s
    end
    -- Wait for the release animation and native rephysicalization. Restore
    -- only the profile we suspended, and only if the game hasn't done so.
    s.drop=s.drop or now
    if now-s.drop<.35 or linkedTo(body,hero) then return s end
    finishPickup(s,log)
end

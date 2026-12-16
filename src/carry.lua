-- Only remember actors switched by this mod during the current game.
-- Do not retain entity tables or carry this ownership across save loads.
local directFalls={}
local function rememberFall(body)
    directFalls[body.id]={class=body.class}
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
    local fall=directFalls[body.id]
    if fall and fall.class~=body.class then fall=nil end
    return {id=body.id,class=body.class,owner=hero.id,start=now,fall=fall,repeatGrab=fall and fall.done}
end

local function isCorpse(body)
    return yes(optional(body.actor,"IsDead")) and not yes(optional(body.actor,"IsUnconscious"))
end

local function finishPickup(s,log)
    if not s.changed then return end
    local body=System.GetEntity(s.id)
    if not body or body.id~=s.id or body.class~=s.class or not body.actor then return end
    if s.refresh then request(body,"ForceCharacterUpdate",0,false) end
    if isCorpse(body) and not attached(body) and profileOf(body.actor)=="unragdoll" then
        request(body.actor,"SetPhysicalizationProfile","ragdoll")
    end
    s.changed=nil
    log((s.held and "Depose" or "Prise annulee").." | profil="..tostring(profileOf(body.actor)))
end

local function releasePose(s,body,log,stage)
    if cfg.actif==0 or cfg.mort~=2 or s.repeatGrab or not isCorpse(body)
        or excluded(body) or profileOf(body.actor)~="ragdoll" then return end
    if request(body.actor,"SetPhysicalizationProfile","unragdoll") then
        s.changed=true
        s.refresh=request(body,"ForceCharacterUpdate",0,true) or s.refresh
    end
    log(stage.." | profil="..tostring(profileOf(body.actor)))
end

-- RequestGrabCorpse may sample the pose synchronously. Release only a
-- manually forced ragdoll before that call. Check eligibility on both sides
-- so a change of profile cannot prevent the original action from running.
local function preparePickup(s,body,hero,log)
    if not s.fall or s.repeatGrab or attached(body) or carrying(body) then return end
    local allowed=optional(hero.actor,"CanGrabCorpse",body.id)
    if allowed==false or allowed==0 then return end
    releasePose(s,body,log,"Premiere prise")
    if s.changed and yes(allowed) then
        local stillAllowed=optional(hero.actor,"CanGrabCorpse",body.id)
        if stillAllowed==false or stillAllowed==0 then finishPickup(s,log) end
    end
end

local function updatePickup(s,hero,now,log)
    if now<s.start or hero.id~=s.owner then return end
    local body=System.GetEntity(s.id)
    if not body or body.id~=s.id or body.class~=s.class or not body.actor then return end
    local held=carrying(hero) or linkedTo(body,hero)
    if not held and not s.held then
        if now-s.start<=3 and cfg.actif==1 and cfg.mort==2 then return s end
        finishPickup(s,log)
        return
    end
    if held then
        if not s.held then
            s.held=now
            if s.fall and isCorpse(body) then s.fall.done=true end
        end
        s.drop=nil
        -- A late animation can re-enter ragdoll, or the pre-grab request
        -- can have been ignored. Only retry once during confirmed carry.
        local age=now-s.held
        if not s.checked and not s.repeatGrab and age>=.10 then
            if age<1 and yes(optional(body,"IsHidden")) then return s end
            if s.changed and profileOf(body.actor)~="ragdoll" then
                -- The carry animation may have started since the first refresh.
                if not s.refreshed then
                    s.refresh=request(body,"ForceCharacterUpdate",0,true) or s.refresh
                    s.refreshed=true
                end
                if age<.65 then return s end
            else
                releasePose(s,body,log,"Portage")
            end
            s.checked=true
        end
        return s
    end
    -- Give the native drop time to restore its own physics.
    s.drop=s.drop or now
    if now-s.drop<.35 then return s end
    finishPickup(s,log)
end

local wrappedActions
local function listenPickup(begin,cancel,warn)
    local actions=BasicAIActions
    if not actions or actions==wrappedActions or type(actions.OnGrabCorpse)~="function" then return end
    local previous=actions.OnGrabCorpse
    wrappedActions=actions
    local function afterGrab(s,...)
        if s and select(1,...)==false then cancel(s) end
        return ...
    end
    actions.OnGrabCorpse=function(body,user,...)
        local ok,state=pcall(begin,body,user)
        if not ok then warn("debut portage",state) end
        return afterGrab(ok and state,previous(body,user,...))
    end
end

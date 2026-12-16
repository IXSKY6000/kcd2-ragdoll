-- The soul holds the RPG health value. Some versions also expose an actor
-- health value, which must not be mixed with a previous soul reading.
local function health(e)
    local hp=optional(e.soul,"GetState","health")
    if type(hp)=="number" and hp==hp then return hp,"soul" end
    hp=optional(e.actor,"GetHealth")
    if type(hp)=="number" and hp==hp then return hp,"actor" end
end

local function excluded(e)
    if not e or not e.id or not e.actor or e.player or e==player or e==g_localActor then return true end
    if (player and e.id==player.id) or (g_localActor and e.id==g_localActor.id) then return true end
    if e.class~="NPC" and e.class~="NPC_Female" and not (e.human and e.soul) then return true end
    if e.Properties and (yes(e.Properties.bIsDummy) or e.Properties.ControlProfile==1) then return true end
    return yes(optional(e,"IsHidden")) or yes(optional(e.human,"IsMounted"))
end

local function life(e)
    local hp,source=health(e)
    local dead=optional(e.actor,"IsDead")
    -- An unconscious actor is not a corpse. The independent, measured
    -- positive-to-zero crossing remains usable if IsDead lags behind.
    local knockedOut=yes(optional(e.actor,"IsUnconscious"))
    if yes(dead) and not knockedOut then return "dead",hp,source end
    if hp and hp<=0 then return "zero",hp,source end
    if knockedOut then return "out",hp,source end
    if hp or dead==false or dead==0 then return "live",hp,source end
    return "unknown",hp,source
end

local function profileOf(actor)
    local value=optional(actor,"GetPhysicalizationProfile")
    if type(value)=="string" then return string.lower(value) end
    return nil
end

local function request(obj,key,...)
    if not obj or type(obj[key])~="function" then return false end
    local ok,result=pcall(obj[key],obj,...)
    return ok and result~=false
end

-- GetLinkedEntity and GetParent normally return an entity table or nil.
-- Do not interfere with an actor attached to a carrier.
local function attached(e)
    local parent=optional(e,"GetParent")
    local link=optional(e.actor,"GetLinkedEntity")
    return type(parent)=="table" or type(link)=="table"
end

local function carrying(e)
    return e and yes(optional(e.actor,"IsCarryingCorpse"))
end

local function protectedActor(e)
    return attached(e) or carrying(e) or carrying(player or g_localActor)
        or yes(optional(e.actor,"IsUnconscious"))
end

local function resultOfRequest(actor)
    -- A successful Lua call can still mean the engine ignored the request.
    if profileOf(actor)=="ragdoll" then return "ragdoll confirme" end
    return "ragdoll demande"
end

-- Only touch the actor's own physics. Rebuilding the character slot or
-- changing movement control can interfere with the later pickup animation.
-- The third return value records a manual ragdoll for its first pickup.
local function transition(e,profile)
    if cfg.mort==0 or protectedActor(e) or profile=="sleep" or profile=="spectator" then
        return "natif"
    end
    if profile=="ragdoll" then return "ragdoll natif" end
    local reaction=e.hitDeathReactions
    local ended=type(reaction)=="table" and request(reaction.binds or reaction,"EndCurrentReaction")
    if cfg.mort==1 and ended then return "fin reaction" end
    if reaction then
        profile=profileOf(e.actor)
        if profile=="ragdoll" then return "ragdoll confirme",true,ended end
        if protectedActor(e) or profile=="sleep" or profile=="spectator" then return "natif" end
    end

    -- EndCurrentReaction can succeed while a short hit animation is still
    -- running. Stop all layers on this NPC and switch within the same call.
    local stopped=request(e,"StopAnimation",0,-1)
    if cfg.mort==2 and not protectedActor(e) then
        profile=profileOf(e.actor)
        if profile=="ragdoll" then return "ragdoll confirme",true,stopped or ended end
        if profile=="sleep" or profile=="spectator" then return "natif" end
        if request(e.actor,"SetPhysicalizationProfile","ragdoll") then
            return resultOfRequest(e.actor),true,true
        end
        if request(e.actor,"RagDollize") then return resultOfRequest(e.actor),false,true end
    end
    if stopped then return "animation interrompue" end
    if ended then return "fin reaction" end
    return "natif"
end

-- Only a positively identified return to the animated profile warrants a
-- second attempt. An unreadable profile is not evidence that the first failed.
local function verifyTransition(e)
    if cfg.mort~=2 or protectedActor(e) or profileOf(e.actor)~="alive" then return end
    if request(e.actor,"RagDollize") then
        return resultOfRequest(e.actor)
    end
    return "secours indisponible"
end

-- The soul holds the RPG health value. Some versions also expose an actor
-- health value, which must not be mixed with a previous soul reading.
local function health(e)
    local hp=optional(e.soul,"GetState","health")
    if type(hp)=="number" and hp==hp then return hp,"soul" end
    hp=optional(e.actor,"GetHealth")
    if type(hp)=="number" and hp==hp then return hp,"actor" end
end

local function yes(x) return x==true or x==1 end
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

-- The game owns the skeleton, movement control and physical profile throughout
-- death, pickup and release. Interrupt a fresh death reaction only once.
local function transition(e)
    if cfg.mort==0 or attached(e) or carrying(e) or carrying(player or g_localActor)
        or yes(optional(e.actor,"IsUnconscious")) then
        return "natif"
    end
    local profile=profileOf(e.actor)
    if profile=="ragdoll" or profile=="sleep" then return "natif" end
    local reaction=e.hitDeathReactions
    if type(reaction)=="table" and request(reaction.binds or reaction,"EndCurrentReaction") then
        return "fin reaction"
    end
    if request(e,"StopAnimation",0,-1) then return "animation interrompue" end
    return "natif"
end

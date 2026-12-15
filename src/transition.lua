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

-- Stop the queued upper layers as well as the base animation. Preserve a
-- working actor profile. Slot physicalization is the last fallback, once.
local function transition(e,s,stage)
    local profile=profileOf(e.actor)
    if stage==1 and (s.crossed or profile~="ragdoll") then
        request(e.actor,"SetMovementControlledByAnimation",false)
        request(e,"StopAnimation",0,-1)
    end
    if profile=="ragdoll" then return "natif" end
    if stage>1 and (stage==2 or e.RagDollize) then request(e,"StopAnimation",0,-1) end
    local function useSlot()
        if s.slotUsed or not e.RagDollize then return "aucun" end
        s.slotUsed=true
        if request(e,"RagDollize",0) then return "slot 0" end
        return "refus slot 0"
    end
    if stage==3 then return useSlot() end
    if stage==1 and request(e.actor,"SetPhysicalizationProfile","ragdoll") then
        return "SetPhysicalizationProfile"
    end
    if request(e.actor,"RagDollize") then return "RagDollize" end
    if stage==2 and request(e.actor,"SetPhysicalizationProfile","ragdoll") then
        return "SetPhysicalizationProfile"
    end
    return useSlot()
end

-- One unmistakable upward and sideways movement, only in the TEST package.
-- Give the articulated body a velocity rather than pushing a single limb.
local function testMotion(e,s)
    local v=add(mul(s.right,2.4),vec(0,0,5.5))
    if request(e,"SetVelocity",v) then return "SetVelocity" end
    if request(e,"AddImpulse",-1,zero,unit(v),240) then return "AddImpulse" end
    return "indisponible"
end

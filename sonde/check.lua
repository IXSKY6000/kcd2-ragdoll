-- Lua 5.1, standalone and alongside PRUNE. Load the exact packaged script.
local function create()
    local t={logs={},hud={},queue={},commands={},events={}}
    setmetatable(t,{__index=_G})
    t.player={id=1,human={}}
    t.System={
        LogAlways=function(line) t.logs[#t.logs+1]=line end,
        GetCVar=function(name) return 0 end,
        AddCCommand=function(key,s) assert(not t.commands[key]) t.commands[key]=s end
    }
    t.Game={SendInfoText=function(line) t.hud[#t.hud+1]=line end}
    t.Script={SetTimer=function(ms,f) assert(ms==500) t.queue[#t.queue+1]=f end}
    t.UIAction={RegisterEventSystemListener=function(obj,channel,event,method)
        assert(channel=="System" and event=="OnGameplayStarted")
        t.events[event]=obj[method]
    end}
    t.Script.ReloadScript=function(name)
        assert(name=="Scripts/Mods/fedhoria_sonde.lua")
        setfenv(assert(loadfile(arg[1])),t)()
    end
    setfenv(assert(loadfile(arg[2])),t)()
    setfenv(assert(loadfile(arg[1])),t)()
    function t:start() setfenv(assert(loadstring(self.commands.fed_sonde)),self)() end
    function t:finish(expected)
        local n=0
        while #self.queue>0 do
            n=n+1
            assert(n<=21)
            table.remove(self.queue,1)()
        end
        assert(n==(expected or 20))
        return table.concat(self.logs,"\n")
    end
    return t,t.player
end
local function vec(x,y,z) return {x=x,y=y,z=z} end
local function rig()
    local t,h=create()
    local names={"Bip01 Pelvis","Bip01 R Hand","Bip01 L Hand","RightWeaponSlot","LeftWeaponSlot"}
    function h:GetBoneNameFromTable(i) return names[i+1] end
    function h:GetWorldPos() return vec(50,60,10) end
    function h:GetBonePos(name)
        if name==names[2] then return vec(50.4,60,11) end
        return vec(50,60,11)
    end
    function h:GetAttachmentCGF(_,name) return name..".cgf" end
    function h.human:IsWeaponDrawn() return true end
    function h.human:GetItemInHand(i) if i==0 then return "held" end return "0000-0000" end
    local e={class="PlayerWeapon",id=2,item={}}
    function e:GetWorldPos() return vec(50.4,60,11) end
    function e:GetVolume(i) return i==0 and 0.0004 or 0 end
    function e:GetLocalBBox() return vec(-.2,-.1,-.1),vec(.2,.1,.9) end
    function e:GetSlotCount() return 1 end
    function e:IsSlotGeometry() return true end
    local reused=vec(50.4,60,11)
    function e:GetSlotWorldPos() return reused end
    function e:GetSlotHelperPos(slot,key,localCoords)
        assert(slot==0 and not localCoords)
        reused.z=key=="slt_0" and 11 or 11.6
        return reused
    end
    function h:GetChildCount() return 1 end
    function h:GetChild(i) if i==0 then return e end end
    t.System.GetEntitiesInSphere=function() return {h,e} end
    return t,h,e
end
do
    local t,h,e=rig()
    t:start()
    local out=t:finish()
    assert(out:find("p_draw_helpers=0 wh_cs_DebugPhys=0",1,true))
    assert(out:find("LeftWeapon os=LeftWeaponSlot",1,true))
    assert(out:find("lien=?",1,true))
    assert(t.hud[2]:find("objet non localise",1,true))
    print("ok 1 - attached model and nearby volume alone do not count as a held object")
end
do
    local t,h,e=rig()
    function e.item:GetId() return "held" end
    function e.item:GetEntityHoldingInHand() return h end
    t:start()
    function h.human:IsWeaponDrawn() return false end
    local out=t:finish()
    assert(out:find("lien=D porteur=joueur",1,true) and out:find("21 | sortie=false",1,true))
    assert(out:find("slt_0=0.400,0.000,0.000 sharpening_center=0.400,0.000,0.600",1,true))
    assert(t.hud[2]:find("volume candidat",1,true))
    print("ok 2 - matching item, helper vectors, volume and draw state recorded")
end
do
    local t,h,e=rig()
    function e.item:GetId() return "held" end
    function e.item:GetEntityHoldingInHand() return {id=30} end
    t:start()
    t:finish()
    assert(t.hud[2]:find("objet non localise",1,true))
    print("ok 3 - conflicting owner excluded")
end
do
    local t,h,e=rig()
    function e:GetVolume(i) error("not available") end
    function h:GetChildCount() return 0 end
    t.System.GetEntitiesInSphere=nil
    local calls=0
    t.ItemManager={GetItem=function(id) calls=calls+1 assert(id=="held") return e end}
    t:start()
    t:finish()
    assert(calls==21 and t.hud[2]:find("position seule",1,true))
    print("ok 4 - direct item resolution, zero id filtered, missing volume")
end
do
    local t,h,e=rig()
    function e.item:GetEntityHoldingInHand() return h end
    function e:IsHidden() return true end
    t:start()
    t:finish()
    assert(t.hud[2]:find("objet non localise",1,true))
    print("ok 5 - hidden object excluded")
end
do
    local t=create()
    t:start()
    t:start()
    t:finish(21)
    assert(#t.hud==3 and t.hud[3]:find("objet non localise",1,true))
    t:start()
    t.events.OnGameplayStarted()
    t:finish(1)
    assert(#t.hud==4)
    t.player=nil
    t:start()
    assert(#t.queue==0)
    print("ok 6 - no optional APIs, restart, load and main menu")
end
do
    local t,h,e=rig()
    function e.item:GetEntityHoldingInHand() return h end
    function e:GetWorldPos() return vec(0,0,0) end
    t:start()
    t:finish()
    assert(t.hud[2]:find("objet non localise",1,true))
    print("ok 7 - distant or reset origin excluded")
end

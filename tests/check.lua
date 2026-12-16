-- Minimal retail API doubles. These tests run without the game.
local file=assert(io.open(arg[1],"rb"))
local source=file:read("*a")
file:close()
local diagnostic=arg[3]=="True"
local total=0
local function check(label,test)
    test()
    total=total+1
    print("ok "..total.." - "..label)
end
local function near(a,b,tol)
    assert(math.abs(a-b)<(tol or 1e-6),a.." ~= "..b)
end
local function v(x,y,z) return {x=x,y=y,z=z} end
local function mag(p) return math.sqrt(p.x*p.x+p.y*p.y+p.z*p.z) end
local z,front=v(0,0,0),v(0,1,0)
local function skeleton()
    local p={pelvis=v(0,0,0.93),chest=v(0,0,1.30),neck=v(0,0,1.50),head=v(0,0,1.65)}
    for _,side in ipairs({"L","R"}) do
        local sign=side=="L" and -1 or 1
        for key,data in pairs({hip={0.10,0,0.92},knee={0.11,0,0.51},ankle={0.12,0,0.1},
            toe={0.12,0.15,0.05},shoulder={0.2,0,1.46},elbow={0.3,0,1.2},hand={0.35,0,0.98}}) do
            p[side..key]=v(data[1]*sign,data[2],data[3])
        end
    end
    return p
end
local function world()
    local w={time=0, queue={}, entities={}, commands={}, messages={}, ground=true, called=0}
    w.player={id=1,GetWorldPos=function() return z end}
    w.ent_all=287
    w.hud={}
    w.Game={SendInfoText=function(msg) table.insert(w.hud,msg) end}
    w.SinglePlayer={Client={OnHit=function(self,hit)
        w.called=w.called+1
        return "chain",hit.target
    end}}
    w.System={
        GetCurrTime=function() return w.time end,
        GetEntity=function(id) return w.entities[id] end,
        GetEntitiesInSphereByClass=function(pos,r,class)
            assert(pos==z and r==30)
            local found={}
            for id,e in pairs(w.entities) do
                if e.class==class then found[id]=e end
            end
            return found
        end,
        LogAlways=function(line) table.insert(w.messages,line) end,
        AddCCommand=function(key,command) w.commands[key]=command end
    }
    w.Physics={RayWorldIntersection=function(pos,dir,max,mask,skip)
        assert(mask==287 and max==1 and skip and dir.z<0)
        if w.ground and pos.z<=-dir.z then return {{dist=pos.z, normal=v(0,0,1)}} end
        return {}
    end}
    w.Script={SetTimer=function(ms,fn)
        table.insert(w.queue,{due=w.time+ms*0.001,fn=fn})
    end}
    w.UIAction={RegisterEventSystemListener=function(t,channel,event,method)
        assert(channel=="System" and event=="OnGameplayStarted")
        w.restart=t[method]
    end}
    function w:wait(dt)
        local stop=self.time+dt
        while #self.queue>0 do
            table.sort(self.queue,function(a,b) return a.due<b.due end)
            if self.queue[1].due>stop then break end
            local item=table.remove(self.queue,1)
            self.time=item.due
            item.fn()
        end
        self.time=stop
    end
    function w:cmd(key)
        local call=assert(loadstring(assert(self.commands["fed_"..key])))
        setfenv(call,self)()
        return self.messages[#self.messages]
    end
    function w:npc(id,class)
        local e={id=id,class=class or "NPC",p=skeleton(),pushes={},dead=false,velocity=z}
        self.entities[id]=e
        e.actor={IsDead=function() return e.dead end, IsUnconscious=function() return e.out end,
            GetHeadPos=function() return e.p.head end}
        e.human={IsMounted=function() return e.horse end}
        function e:GetWorldPos() return z end
        function e:GetVelocity() return self.velocity end
        e.launches={}
        function e:SetVelocity(velocity)
            assert(self.dead or self.hp==0)
            table.insert(self.launches,velocity)
        end
        function e:GetDirectionVector() return front end
        local joints={"Pelvis","Spine2","Neck","Head"}
        for _,side in ipairs({"L","R"}) do
            for _,name in ipairs({"Thigh","Calf","Foot","Toe0","UpperArm","Forearm","Hand"}) do
                table.insert(joints,side.." "..name)
            end
        end
        local keys={"pelvis","chest","neck","head","Lhip","Lknee","Lankle","Ltoe","Lshoulder",
            "Lelbow","Lhand","Rhip","Rknee","Rankle","Rtoe","Rshoulder","Relbow","Rhand"}
        function e:GetBoneNameFromTable(index)
            if joints[index+1] then return "Bip01 "..joints[index+1] end
        end
        function e:GetBonePos(name)
            for i,k in ipairs(keys) do
                if self:GetBoneNameFromTable(i-1)==name then return self.p[k] end
            end
        end
        function e:GetBoneVelocity(slot,name) return self.velocity end
        function e:GetBoneAngularVelocity(slot,name) return z end
        function e:AddImpulse(part,pos,dir,n)
            assert((self.dead or self.hp==0) and not self.horse and (not self.out or self.hp==0))
            near(mag(dir),1)
            assert(n>0 and n<=17.5 and mag(pos)<4)
            self.pushes[#self.pushes+1]={key=keys[part+1] or "auto",n=n,dir=dir,time=w.time,pos=pos}
        end
        return e
    end
    setmetatable(w,{__index=_G})
    setfenv(assert(loadstring(source)),w)()
    return w
end

local function lie(e)
    for _,pt in pairs(e.p) do pt.y,pt.z=1-pt.z,0.16+pt.y end
end
check("player, old corpses, unconscious, mounted and non-human excluded",function()
    local game=world()
    local old,animal,ko,rider,dummy=game:npc(2),game:npc(3,"Dog"),game:npc(4),game:npc(5),game:npc(6)
    old.dead=true
    dummy.Properties={bIsDummy=true}
    game:wait(0.08)
    ko.out,rider.horse=true,true
    ko.dead,rider.dead,dummy.dead,animal.dead=true,true,true,true
    game:wait(0.6)
    assert(game:cmd("status"):match("chutes=0 "))
end)
check("reloading a save cancels previous timers and live samples",function()
    local game=world()
    local e=game:npc(2)
    game:wait(0.08)
    e.dead=true
    game.restart()
    game.restart()
    game:wait(0.7)
    assert(#game.queue==1 and #e.pushes==0)
    e.dead=false
    game:wait(0.25)
    game:cmd("toggle")
    e.dead=true
    game:wait(0.2)
    game:cmd("toggle")
    game:wait(0.5)
    assert(#e.pushes==0)
end)
local function instrument(e,profile)
    e.stops,e.requests,e.direct=0,0,0
    e.profile=profile
    function e:StopAnimation(slot,layer)
        assert(slot==0 and layer==-1 and (self.dead or self.hp==0))
        self.stops=self.stops+1
    end
    function e.actor:GetPhysicalizationProfile() return e.profile end
    function e.actor:SetPhysicalizationProfile(name)
        assert(name=="ragdoll" and (e.dead or e.hp==0))
        e.requests=e.requests+1
        e.profile=name
    end
    function e.actor:RagDollize()
        e.direct=e.direct+1
        e.profile="ragdoll"
    end
end
check("lethal hit stops playback on the next timer before the proximity scan",function()
    local game=world()
    local e=game:npc(2)
    instrument(e,"alive")
    game:wait(0.06)
    local result,target=game.SinglePlayer.Client:OnHit({target=e,pos=e.p.chest})
    assert(result=="chain" and target==e)
    game.SinglePlayer.Client:OnHit({target=e,pos=e.p.chest})
    assert(e.requests==0 and e.stops==0)
    e.dead=true
    game:wait(0.005)
    assert(e.stops==1 and e.requests==0 and e.profile=="alive")
    game:wait(0.5)
    assert(e.stops==1 and e.requests==0 and e.direct==0 and #e.pushes==0)
end)
check("no interruption of a native ragdoll or old corpse",function()
    local game=world()
    local e,old=game:npc(2),game:npc(3)
    instrument(e,"RagDoll")
    instrument(old,"alive")
    old.dead=true
    game:wait(0.08)
    e.dead=true
    game:wait(0.3)
    assert(#e.pushes==0 and e.stops+e.direct+e.requests==0)
    assert(old.stops+old.direct+old.requests==0)
end)
check("no forced transition after a nonlethal hit, knockout or reload",function()
    local game=world()
    local e=game:npc(2)
    instrument(e,"alive")
    game:wait(0.08)
    game.SinglePlayer.Client:OnHit({target=e,pos=e.p.chest})
    game:wait(0.01)
    assert(e.requests+e.direct==0)
    game.SinglePlayer.Client:OnHit({target=e,pos=e.p.chest})
    e.out=true
    game:wait(0.01)
    assert(e.requests+e.direct==0)
    e.out=false
    game.SinglePlayer.Client:OnHit({target=e,pos=e.p.chest})
    game.restart()
    e.dead=true
    game:wait(0.5)
    assert(e.stops+e.requests+e.direct==0)
end)
check("no physical retries if the game retains an alive profile",function()
    local game=world()
    local e=game:npc(2,"NPC_Female")
    instrument(e,"alive")
    function e.actor:SetPhysicalizationProfile() e.requests=e.requests+1 end
    function e.actor:RagDollize() e.direct=e.direct+1 end
    game:wait(0.08)
    e.dead=true
    game:wait(0.9)
    assert(e.requests==0 and e.direct==0 and e.stops==1)
end)
check("missing profile never causes forced ragdoll",function()
    local game=world()
    local e=game:npc(2)
    instrument(e,nil)
    e.actor.SetPhysicalizationProfile=nil
    e.actor.GetPhysicalizationProfile=nil
    game:wait(0.08)
    e.dead=true
    game:wait(0.6)
    assert(e.direct==0 and e.stops==1)
end)

local function setHealth(e,hp)
    e.hp=hp
    e.soul={GetState=function(self,name)
        assert(name=="health")
        return e.hp
    end}
end
check("positive to zero HP skips a delayed death flag within one 16 ms interval",function()
    local game=world()
    local e=game:npc(2)
    setHealth(e,18)
    instrument(e,"alive")
    game:wait(0.081)
    e.hp=0
    game:wait(0.016)
    assert(not e.dead and e.stops==1 and e.requests==0 and e.profile=="alive")
    e.profile="ragdoll" -- the engine owns this change
    game:wait(0.6)
    assert(#e.pushes==0 and #e.launches==0)
    assert(table.concat(game.hud," "):match("0 PV"))
    assert(table.concat(game.hud," "):match("profil ragdoll"))
    assert(table.concat(game.messages," "):match("vitesse verticale mesuree"))
    for _,m in ipairs(game.hud) do assert(m:find("ABRICOT 0.14.0",1,true)) end
    e.dead=true
    game:wait(1.7)
    assert(e.requests==0 and game:cmd("status"):match("chutes=1 "))
end)
check("unconscious actors retain native animation even on a zero crossing",function()
    local game=world()
    local a,b=game:npc(2),game:npc(3)
    for _,e in ipairs({a,b}) do
        setHealth(e,24)
        instrument(e,"alive")
    end
    game:wait(0.09)
    a.out,b.out=true,true
    a.hp,b.hp=0,10
    game:wait(0.6)
    assert(a.stops==0 and a.profile=="alive")
    assert(b.stops==0 and #b.launches==0 and #b.pushes==0)
end)
check("zero at first sight, lost source and positive health never fake a crossing",function()
    local game=world()
    local old,missing,live=game:npc(2),game:npc(3),game:npc(4)
    for _,e in ipairs({old,missing,live}) do
        setHealth(e,18)
        instrument(e,"alive")
    end
    old.hp=0
    game:wait(0.08)
    missing.soul=nil
    function missing.actor:GetHealth() return 0 end
    live.hp=0.01
    game:wait(0.7)
    for _,e in ipairs({old,missing,live}) do
        assert(e.stops==0 and #e.pushes==0 and #e.launches==0)
    end
end)
check("actor fallback and fresh wrappers still detect the same human by ID",function()
    local game=world()
    local e=game:npc(2,"Civilian")
    e.soul={}
    e.hp=1
    e.actor.IsDead=nil
    function e.actor:GetHealth() return self==e.actor and e.hp or nil end
    instrument(e,"alive")
    local function view() return setmetatable({},{__index=e,__newindex=e}) end
    game.System.GetEntitiesInSphere=function() return {view(),game.player} end
    game.System.GetEntity=function() return view() end
    game:wait(0.07)
    e.hp=0
    game:wait(0.5)
    assert(e.stops==1 and e.requests==0 and #e.pushes==0)
    assert(game:cmd("status"):match("chutes=1 "))
end)
check("character slot and both physics methods stay untouched",function()
    local game=world()
    local e=game:npc(2)
    setHealth(e,100)
    instrument(e,"alive")
    function e.actor:SetPhysicalizationProfile() e.requests=e.requests+1 end
    function e.actor:RagDollize() e.direct=e.direct+1 end
    local slots=0
    function e:RagDollize(slot)
        assert(slot==0)
        slots=slots+1
        self.profile="ragdoll"
    end
    game:wait(0.08)
    e.hp=0
    game:wait(0.6)
    assert(slots==0 and e.requests==0 and e.direct==0 and e.stops==1)
end)
check("recovery before the first tick cancels the queued motion",function()
    local game=world()
    local e=game:npc(2)
    setHealth(e,1)
    instrument(e,"alive")
    game:wait(0.08)
    e.hp=0
    game:wait(0.025)
    assert(e.stops==1)
    e.hp=20
    game:wait(0.5)
    assert(#e.launches==0 and #e.pushes==0 and e.stops==1)
end)
check("Systems entry loads at most one controller, release word in every edition",function()
    local game=world()
    local loadBoot=assert(loadfile(arg[2]))
    local reloads=0
    game.Script.ReloadScript=function(path)
        assert(path=="Scripts/Mods/fedhoria_kcd.lua")
        reloads=reloads+1
        setfenv(assert(loadstring(source)),game)()
    end
    game.FedhoriaKCD=nil
    game.queue={}
    setfenv(loadBoot,game)()
    setfenv(loadBoot,game)()
    setfenv(assert(loadstring(source)),game)()
    assert(reloads==1 and #game.queue==1)
    assert(game.FedhoriaKCD.diagnostic==diagnostic)
    game.System.GetCVar=function(name) return 0 end
    game:wait(1.7)
    assert(#game.queue==1 and #game.hud==1)
    assert(game.FedhoriaKCD.word=="ABRICOT")
    local label="Fedhoria ABRICOT 0.14.0 "..(diagnostic and "TEST" or "Standard")
    assert(game.hud[1]:find(label,1,true))
    game:cmd("status")
    assert(game.hud[2]:find(label,1,true))
    assert(table.concat(game.messages," "):match("wh_HitReaction_Enabled=0"))
end)
check("native transition completes without any artificial motion",function()
    local game=world()
    local e=game:npc(2)
    setHealth(e,60)
    instrument(e,"alive")
    local movement,slot=nil,nil
    function e.actor:SetMovementControlledByAnimation(enabled) movement=enabled end
    function e.actor:SetPhysicalizationProfile() end
    function e.actor:RagDollize() end
    function e:RagDollize(i) slot=i end
    game.Physics.RayWorldIntersection=function() error("raycast unavailable") end
    game:wait(0.08)
    assert(movement==nil)
    e.hp=0
    game:wait(0.6)
    assert(movement==nil and slot==nil and e.stops==1)
    assert(#e.launches==0 and #e.pushes==0)
    assert(not table.concat(game.messages," "):match("raycast unavailable"))
    lie(e)
    game:wait(5)
    assert(#e.launches==0 and #e.pushes==0)
end)
check("console list, safe edits, export, legacy shortcuts and reset",function()
    local game=world()
    local function set(name,value)
        local text=game.commands.fed_set:gsub("%%%%",function() return string.format("%q,%q",name,value) end)
        setfenv(assert(loadstring(text)),game)()
    end
    game:cmd("params")
    assert(table.concat(game.messages," "):match("fed_set.*contact=1.*longueur=0.85"))
    local original=game:cmd("export")
    assert(original:match("FED_CONFIG actif=1 contact=1 pnj=1 force=1 longueur=0.85 visible=1 axe=3 inverse=0 mort=1 tout=0 passage=1"))
    set("pnj","0.5")
    set("longueur","9")
    set("unknown","0")
    assert(game:cmd("export")==original)
    set("pnj","0")
    set("longueur","1,3")
    set("inverse","1")
    game:cmd("power")
    assert(game:cmd("export"):match("pnj=0 force=1.25 longueur=1.3 visible=1 axe=3 inverse=1"))
    game:cmd("reset")
    assert(game:cmd("export")==original)
end)
local function equip(e,side)
    side=side or 0
    e.human=e.human or {}
    e.drawn=true
    e.item="item-a"
    e.base=v(-.08,0,.2)
    e.axis=front
    function e.human:IsWeaponDrawn() return e.drawn end
    function e.human:GetItemInHand(hand)
        if hand==side then return e.item end
    end
    -- The holsters remain present and are unrelated to the animated item.
    function e:GetAttachmentBone(slot,name) return name.."Slot" end
    function e:GetAttachmentCGF() return "belt.cgf" end
    function e:GetBonePos() return v(-.25,.25,.95) end
    function e:GetBoneDir() return v(0,0,-1) end
    local obj={class="PickableItem",id=8,item={}}
    function obj.item:GetId() return e.item end
    function obj.item:GetEntityHoldingInHand() return {id=e.id} end
    function obj:GetWorldPos() return e.base end
    function obj:GetLocalBBox() return v(-.045,-.045,-.12),v(.045,.045,.85) end
    function obj:GetDirectionVector(i) if i==2 then return e.axis end end
    function obj:GetVolume() return 0 end
    function obj:IsHidden() return self.hidden or false end
    return obj
end

local installPhysics=assert(loadfile(arg[4]))()
local function scene(owner,side)
    local game=world()
    local body=game:npc(2)
    body.dead=true
    lie(body)
    instrument(body,"ragdoll")
    body.wakes=0
    function body:AwakePhysics() self.wakes=self.wakes+1 end
    local carrier=owner=="npc" and game:npc(3) or game.player
    local obj=equip(carrier,side)
    game.entities[obj.id]=obj
    game.lookups=0
    function game.System.GetEntitiesInSphere(root,radius)
        if radius==2.5 then game.lookups=game.lookups+1 end
        return game.entities
    end
    installPhysics(game)
    function game:overlapBody() self.hits={{collider=body}} end
    return game,carrier,body,obj
end

check("no impulses, ray simulation, attachment changes or damage writes",function()
    for _,api in ipairs({"AddImpulse","RayWorldIntersection","PhysicalizeAttachment","CreateHit",
        "ServerHit","SetAttachment","SetWorldPos","AttachChild","SetHealth",
        "SetPhysicalizationProfile","SetMovementControlledByAnimation","RagDollize"}) do
        assert(not source:find(api,1,true),api)
    end
end)

check("one independent rigid body follows a moving, rotating held entity",function()
    local g,e,b=scene()
    g:wait(.11)
    local p=assert(g.proxy)
    assert(p.gate==0 and p.nosave and p.gravity and p.solid and p.filter==3073 and p.queryMask==30)
    near(p.mass,3)
    near(p.pos.x,-.08)
    near(p.pos.y,.425)
    near(p.slots[0].pos.y,-.38)
    near(p.slots[#p.slots].pos.y,.38)
    for i=0,#p.slots do
        local slot=p.slots[i]
        near(slot.scale,.09)
        near(slot.pos.z,-.045)
        assert(slot.visible==1)
    end
    assert(g:cmd("os"):find("pret 12",1,true))
    e.base.x=.02
    e.axis=v(0,.98,.2)
    g:wait(.05)
    assert(p.velocity.x>0 and mag(p.velocity)<=3.21 and p.spin.x>0 and mag(p.spin)<=9.01)
    assert(g.spawns==1 and p.gate==0 and p.awake)
    assert(b.wakes==0 and #b.pushes==0 and #b.launches==0)
end)

check("only a verified overlap opens the proxy mask, with no ragdoll writes",function()
    local g,e,b=scene()
    g:wait(.12)
    g:overlapBody()
    g:wait(.35)
    assert(g.proxy.gate==4091 and g.proxy.changes==2)
    assert(g:cmd("status"):match("contacts=1 "))
    assert(table.concat(g.hud," "):match("Intersection joueur"))
    g.hits={}
    g:wait(.04)
    assert(g.proxy.gate==0 and g.proxy.changes==3)
    assert(#b.pushes==0 and #b.launches==0 and b.wakes==0 and b.stops==0)
end)

check("other living entities, unknown identities and carried bodies veto physical contact",function()
    for i=1,7 do
        local g,e,b=scene()
        g:wait(.09)
        g:overlapBody()
        if i==1 then g.hits[2]={collider=g:npc(4)}
        elseif i==2 then g.hits[2]={}
        elseif i==3 then b.dead,b.profile=false,"alive"
        elseif i==4 then function b:GetParent() return e end
        elseif i==5 then function b.actor:GetLinkedEntity() return e end
        elseif i==6 then function b:IsHidden() return true end
        else g.entities[b.id]=nil end
        g:wait(.04)
        assert(g.proxy.gate==0 and g:cmd("status"):match("contacts=0 "))
    end
end)

check("no leftover physics on holster, toggle, disabled contact, game load or owner death",function()
    for i=1,8 do
        local g,e,b=scene()
        g:wait(.09)
        local p=g.proxy
        if i==1 then e.drawn=false
        elseif i==2 then g:cmd("toggle")
        elseif i==3 then g.FedhoriaKCD.set("contact","0")
        elseif i==4 then g.restart()
        elseif i==5 then e.actor={IsDead=function() return true end}
        elseif i==6 then e.item=nil
        elseif i==7 then g.player=nil
        else g.FedhoriaKCD=nil end
        g:wait(.28)
        assert(g.removed==1 and p.destroyed and not g.entities[p.id])
    end
end)

check("a replacement entity with a recycled ID is never destroyed",function()
    local g,e=scene()
    g:wait(.11)
    local p=g.proxy
    local replacement=g:npc(p.id)
    e.drawn=false
    g:wait(.2)
    assert(g.removed==0 and g.entities[p.id]==replacement)
end)

check("equipment switch replaces the shape, visibility toggles in place",function()
    local g,e=scene()
    g:wait(.12)
    local p=g.proxy
    e.item="different"
    g:wait(.08)
    assert(p.destroyed and g.spawns==2 and g.removed==1)
    local same=g.proxy
    for _,visible in ipairs({0,1}) do
        g.FedhoriaKCD.set("visible",tostring(visible))
        g:wait(.04)
        assert(g.spawns==2 and g.removed==1 and g.proxy==same)
        for _,slot in pairs(same.slots) do assert(slot.visible==visible) end
    end
end)

check("NPC second hand and option to limit to the player",function()
    local g,e,b=scene("npc",1)
    g:wait(.11)
    g:overlapBody()
    g:wait(.15)
    assert(g.proxy.gate==4091 and table.concat(g.messages," "):match("PNJ.*PickableItem modele"))
    g.FedhoriaKCD.set("pnj","0")
    g:wait(.25)
    assert(g.spawns==1 and g.removed==1 and #b.pushes==0)
end)

check("missing geometry or filter failure cleans up and backs off",function()
    for _,failure in ipairs({"badVolume","badFilter"}) do
        local g,e,b=scene()
        g[failure]=true
        g:wait(.65)
        assert(g.spawns==(failure=="badVolume" and 2 or 1) and g.proxy.destroyed and g.removed==g.spawns,failure)
        assert(g:cmd("status"):match("formes=0 ") and #b.pushes==0)
    end
end)

check("no physics API leaves the native fall active without scripted motion",function()
    local g,e,b=scene()
    g.System.SpawnEntity=nil
    local other=g:npc(5)
    instrument(other,"alive")
    setHealth(other,10)
    g:wait(.12)
    other.hp=0
    g:wait(.6)
    assert(other.stops==1 and other.requests==0 and #other.pushes==0)
    assert(g:cmd("os"):match("API physique incomplete"))
    assert(#b.pushes==0 and g.spawns==0)
end)

check("model length takes priority over estimates",function()
    local g,e,_,obj=scene()
    function obj:GetLocalBBox() return v(-.05,-.05,-.1),v(.05,.05,.80) end
    g.FedhoriaKCD.set("longueur",".25")
    g:wait(.1)
    near(g.proxy.pos.y,.40)
    assert(g:cmd("os"):match("modele"))
end)

check("a clear tracking shape can contact an immediate fall without a second approach",function()
    local g,e,b=scene()
    b.dead=false
    b.profile="alive"
    g:wait(.1)
    local p=assert(g.proxy)
    g:overlapBody()
    b.dead=true
    g:wait(.19)
    assert(g.spawns==1 and b.requests==0 and p.gate==4091)
    g:wait(.35)
    assert(g.proxy==p and g.spawns==1 and b.requests==0 and #b.pushes==0)
    assert(p.gate==4091 and g:cmd("os"):find("contact mort"))
    g.hits={}
    g:wait(.04)
    g:overlapBody()
    g:wait(.04)
    assert(p.gate==4091)
end)

check("an initial overlap cannot kick a body on equip, reload or reconfiguration",function()
    local g=scene()
    g:overlapBody()
    g:wait(.25)
    assert(g.proxy.gate==0 and g:cmd("os"):find("ecarter",1,true))
    g.hits={}
    g:wait(.04)
    g:overlapBody()
    g:wait(.04)
    assert(g.proxy.gate==4091)
end)

check("another stock primitive is tried when the sphere is missing",function()
    local g=scene()
    g.noSphere=true
    g:wait(.25)
    assert(g.spawns==2 and g.removed==1 and g.proxy.slots[0].path:match("primitive_box"))
    assert(g:cmd("os"):find("cubes"))
end)

-- Simulate the non-nil userdata returned by KCD II even for an empty hand.
local function handle(hex)
    local proxy=newproxy(true)
    getmetatable(proxy).__tostring=function() return "userdata: "..hex end
    return proxy
end

check("empty hand userdata and two holster models yield just one held shape",function()
    local g,e,_,obj=scene()
    local empty=handle("0000000000000000")
    e.item=handle("0200000000000001")
    function e.human:GetItemInHand(hand) return hand==0 and e.item or empty end
    function obj:GetLocalBBox() return v(-.0085,-.03,-.11),v(.0085,.03,.686) end
    function e:GetBonePos() error("should never inspect a holster") end
    g:wait(.4)
    assert(g.spawns==1 and g.lookups==1)
    near(g.proxy.pos.y,.343)
    near(g.proxy.slots[0].scale,.06)
    assert(g:cmd("os"):find("PickableItem modele | L=main vide",1,true))
    e.item=empty
    g:wait(.04)
    assert(g.removed==1 and g.lookups==1)
    assert(g:cmd("os"):find("R=main vide | L=main vide",1,true))
end)

check("no holster fallback when an object is missing, hidden or not held",function()
    for i=1,7 do
        local g,e,_,obj=scene()
        if i==1 then g.entities[obj.id]=nil
        elseif i==2 then obj.hidden=true
        elseif i==3 then function obj.item:GetId() return "other" end
        elseif i==4 then function obj.item:GetEntityHoldingInHand() return {id=17} end
        elseif i==5 then obj.item.GetEntityHoldingInHand=nil
        elseif i==6 then obj.class="PlayerWeapon"
        else e.human.GetItemInHand=nil end
        g:wait(.33)
        assert(g.spawns==0 and g.lookups<=4,i)
    end
end)

check("cached item loses its holder and a new scene ID takes over",function()
    local g,e,_,obj=scene()
    g:wait(.12)
    local old=g.proxy
    function obj.item:GetEntityHoldingInHand() return nil end
    g:wait(.04)
    assert(g.removed==1 and old.destroyed and g:cmd("os"):match("objet non localise"))
    local nextObj=equip(e,0)
    nextObj.id=9
    g.entities[9]=nextObj
    g:wait(.2)
    assert(g.spawns==2 and g.proxy~=old)
    g.entities[9]={id=9,class="Light"}
    g:wait(.04)
    assert(g.removed==2)
end)

check("one item shared by both hands is followed just once",function()
    local g,e=scene()
    function e.human:GetItemInHand(hand) return e.item end
    g:wait(.2)
    assert(g.spawns==1 and g.lookups==1)
end)

check("manual dimensions apply only to confirmed entities without bounds",function()
    local g,e,_,obj=scene()
    obj.GetLocalBBox=nil
    function obj:GetDirectionVector(i) if i==0 then return v(1,0,0) end end
    g.FedhoriaKCD.set("axe","1")
    g.FedhoriaKCD.set("inverse","1")
    g.FedhoriaKCD.set("longueur","0.5")
    g:wait(.12)
    near(g.proxy.pos.x,e.base.x-.25)
    assert(g:cmd("os"):match("PickableItem estimation"))
end)

check("continuous shapes in an empty scene and in live combat, including NPCs",function()
    for _,owner in ipairs({"player","npc"}) do
        local g,e,b=scene(owner)
        g.entities[b.id]=nil
        g:wait(.45)
        local p=assert(g.proxy)
        assert(g.spawns==1 and p.gate==0 and p.slots[0].visible==1)
        if owner=="player" then assert(g:cmd("os"):find("R=pret",1,true)) end
        local live=g:npc(9)
        setHealth(live,12)
        g.hits={{collider=live}}
        for i=1,20 do
            e.base.x=e.base.x+.001
            g:wait(.03)
            assert(p.velocity.x>0 and p.gate==0 and g.proxy==p and not p.destroyed)
        end
        assert(g.removed==0 and g:cmd("status"):match("contacts=0 tests=%d+ formes=1 actives=0"))
        assert(#live.pushes==0 and #live.launches==0)
    end
end)

check("losing the final ragdoll only disables the response",function()
    local g,e,b=scene()
    g:wait(.12)
    local p=assert(g.proxy)
    g:overlapBody()
    g:wait(.05)
    assert(p.gate==4091)
    g.entities[b.id]=nil
    g:wait(.18)
    assert(p.gate==0 and g.spawns==1 and g.removed==0 and g:cmd("os"):find("filtre absent"))
    g.entities[b.id]=b
    g:wait(.2)
    assert(p.gate==4091 and g:cmd("os"):find("contact mort"))
    g.hits={}
    g:wait(.04)
    g:overlapBody()
    g:wait(.04)
    assert(p.gate==4091 and g.spawns==1)
end)

check("reversing direction during contact repositions the same passive shape",function()
    local g,e,b=scene()
    g:wait(.12)
    local p=g.proxy
    g:overlapBody()
    g:wait(.04)
    assert(p.gate==4091)
    e.axis=v(0,-1,0)
    g:wait(.04)
    near(p.pos.y,-.425)
    near(p.axis.y,-1)
    assert(p.realignments==1 and p.gate==0 and g.spawns==1 and g.removed==0)
    e.base.x=e.base.x+.65
    g:wait(.06)
    near(p.pos.x,e.base.x)
    assert(p.realignments==2 and p.gate==0 and g.spawns==1)
    assert(#b.launches==0 and #b.pushes==0 and b.wakes==0)
end)

check("living, attached or unknown colliders close an open gate",function()
    for _,cause in ipairs({"living","unknown","conscious","ambiguous"}) do
        local g,e,b=scene()
        g:wait(.12)
        local p=g.proxy
        g:overlapBody()
        g:wait(.04)
        assert(p.gate==4091)
        if cause=="living" then g.hits[2]={collider=g:npc(9)}
        elseif cause=="unknown" then function b:GetParent() return e end
        elseif cause=="conscious" then b.dead,b.profile=false,"alive"
        else g.hits[2]={} end
        g:wait(.04)
        assert(p.gate==0 and not p.destroyed and g.spawns==1,cause)
    end
end)

check("failed collision queries leave the shape visible and passive",function()
    local g,e,b=scene()
    g:wait(.12)
    local p=g.proxy
    g:overlapBody()
    g:wait(.04)
    assert(p.gate==4091)
    g.badQuery=true
    g:wait(.23)
    assert(p.gate==0 and not p.destroyed and g:cmd("os"):find("test indisponible"))
    g.badQuery=false
    g:wait(.08)
    assert(p.gate==0)
    g.hits={}
    g:wait(.04)
    g:overlapBody()
    g:wait(.04)
    assert(p.gate==4091 and g.spawns==1)
end)

check("short model or draw interruptions bridge passively and expire",function()
    for _,why in ipairs({"hidden","draw","missing"}) do
        local g,e,b,obj=scene()
        function e:GetBonePos(name) if name=="RightHand" then return e.base end end
        local function mask(toggle)
            if why=="draw" then e.drawn=not toggle
            elseif why=="missing" then
                if toggle then g.entities[obj.id]=nil else g.entities[obj.id]=obj end
            else obj.hidden=toggle end
        end
        g:wait(.12)
        local p=g.proxy
        g:overlapBody()
        g:wait(.04)
        assert(p.gate==4091)
        mask(true)
        e.base.x=e.base.x+.05
        g:wait(.08)
        assert(p.gate==0 and p.velocity.x>0 and g:cmd("os"):find("suivi temporaire"),why)
        mask(false)
        g.hits={}
        g:wait(.15)
        assert(not p.destroyed and g.spawns==1 and g:cmd("os"):find("pret"),why)
        mask(true)
        g:wait(.28)
        assert(p.destroyed and g.removed==1,why)
    end
end)

check("a confirmed empty hand removes the shape immediately even during a model swap",function()
    local g,e,_,obj=scene()
    function e:GetBonePos(name) if name=="RightHand" then return e.base end end
    g:wait(.12)
    obj.hidden=true
    g:wait(.04)
    assert(g.removed==0)
    e.item=nil
    e.drawn=false
    g:wait(.03)
    assert(g.removed==1)
end)

check("native reaction binding, single animation fallback and no profile changes",function()
    for _,outcome in ipairs({"success","refused","absent"}) do
        local g=world()
        local b=g:npc(2)
        instrument(b,"alive")
        local calls=0
        if outcome~="absent" then
            b.hitDeathReactions={binds={EndCurrentReaction=function()
                calls=calls+1
                return outcome=="success"
            end}}
        end
        g:wait(.08)
        b.dead=true
        g:wait(.9)
        assert(calls==(outcome=="absent" and 0 or 1))
        assert(b.stops==(outcome=="success" and 0 or 1))
        assert(b.requests+b.direct==0 and b.profile=="alive")
    end
end)

check("mort 0, parent and carry states leave animation playback to the game",function()
    for _,cause in ipairs({"mort","parent","linked","player","npc"}) do
        local g=world()
        local b=g:npc(2)
        instrument(b,"alive")
        g:wait(.09)
        if cause=="mort" then g.FedhoriaKCD.set("mort","0")
        elseif cause=="parent" then function b:GetParent() return g.player end
        elseif cause=="linked" then function b.actor:GetLinkedEntity() return g.player end
        elseif cause=="player" then g.player.actor={IsCarryingCorpse=function() return true end}
        else function b.actor:IsCarryingCorpse() return true end end
        b.dead=true
        g:wait(.1)
        b.GetParent,b.actor.GetLinkedEntity,b.actor.IsCarryingCorpse,g.player.actor=nil,nil,nil,nil
        g:wait(.45)
        assert(b.stops+b.requests+b.direct==0,cause)
    end
end)

check("carrying drops all shapes immediately and putting down never replays death",function()
    for _,all in ipairs({false,true}) do
        local g,e,b=scene()
        if all then g:cmd("tout") end
        g:wait(.12)
        g:overlapBody()
        g:wait(.04)
        local old=g.proxy
        assert(old.gate==4091)
        local carry=true
        e.actor={IsCarryingCorpse=function() return carry end}
        g:wait(.04)
        assert(old.destroyed and g:cmd("os"):find("portage") and g.removed==1)
        g:wait(.4)
        assert(g.spawns==1)
        carry=false
        g.hits={}
        g:wait(.23)
        assert(g.spawns==2 and g.proxy~=old)
        assert(b.stops+b.requests+b.direct+b.wakes==0)
    end
end)

check("new and saved ragdolls, KO, missing profiles, DeadBody and multiple bodies work",function()
    for _,kind in ipairs({"dead","sleep","no profile","KO","ragdoll","zero","DeadBody","multiple","animal"}) do
        local g,e,b,obj=scene()
        b.dead,b.profile=false,"alive"
        if kind=="dead" then b.dead=true setHealth(b,80)
        elseif kind=="sleep" then b.profile="Sleep"
        elseif kind=="no profile" then b.dead=true b.actor.GetPhysicalizationProfile=nil
        elseif kind=="KO" then b.out=true setHealth(b,12)
        elseif kind=="ragdoll" then b.profile="RagDoll"
        elseif kind=="zero" then setHealth(b,0)
        elseif kind=="DeadBody" then b.actor,b.class=nil,"DeadBody"
        elseif kind=="animal" then b.class,b.dead="Dog",true
        else b.dead=true end
        g:wait(.12)
        g:overlapBody()
        g.hits[2]={collider=obj}
        g.hits[3]={collider=e}
        if kind=="multiple" then
            local ko=g:npc(5)
            ko.out=true
            g.hits[4]={collider=ko}
        end
        g:wait(.05)
        assert(g.proxy.gate==4091 and g.proxy.surface==4091 and g.proxy.awake,kind)
        assert(g:cmd("status"):find("actives=1 tout=0",1,true))
        assert(b.stops+b.requests+b.direct+b.wakes==0 and #b.pushes==0)
    end
end)

check("entities-only collision reports can identify a body absent from the area scan",function()
    local g,e,b,obj=scene()
    function g.System.GetEntitiesInSphere() return {obj} end
    function g.System.GetEntitiesInSphereByClass() return {} end
    g:wait(.12)
    g.overlap=function() return {entities={b}} end
    g:wait(.06)
    assert(g.proxy.gate==4091 and g:cmd("os"):find("contact mort"))
end)

check("fed_tout enables both directions with no body and even without CheckCollisions",function()
    for _,cause in ipairs({"missing","error","empty","terrain","living","crate"}) do
        local g,e,b=scene()
        g.entities[b.id]=nil
        g:wait(.12)
        local old=g.proxy
        assert(g:cmd("tout"):match("TOUT"))
        assert(old.destroyed)
        g:wait(.032)
        local p=g.proxy
        if cause=="missing" then p.CheckCollisions=nil
        elseif cause=="error" then g.badQuery=true
        elseif cause=="terrain" then g.hits={{}}
        elseif cause=="living" then g.hits={{collider=g:npc(6)}}
        elseif cause=="crate" then g.hits={{collider={id=7,class="BasicEntity"}}} end
        g:wait(.08)
        assert(p.filter==0 and p.gate==4091 and p.surface==4091 and p.queryMask==287,cause)
        assert(g:cmd("status"):find("actives=1 tout=1",1,true))
        if cause=="empty" then assert(g:cmd("os"):find("TOUT libre"))
        elseif cause=="missing" or cause=="error" then assert(g:cmd("os"):find("TOUT sans sonde"))
        else assert(g:cmd("os"):find("TOUT intersection")) end
        assert(g:cmd("tout"):find("CORPS") and p.destroyed)
        g:wait(.12)
        assert(g.proxy.filter==3073 and g.proxy.gate==0 and g:cmd("export"):find("tout=0"))
    end
end)

check("diagnostic mode clears on gameplay load and reset, also works from contact 0",function()
    for _,action in ipairs({"load","reset"}) do
        local g=scene()
        g.FedhoriaKCD.set("contact","0")
        g:cmd("tout")
        g:wait(.12)
        local p=g.proxy
        assert(p.gate==4091 and g:cmd("export"):find("tout=1"))
        if action=="load" then g.restart() else g:cmd("reset") end
        g:wait(.15)
        assert(p.destroyed and g.proxy.gate==0 and g:cmd("export"):find("tout=0"))
    end
end)

local filters={
    "wh_cs_WeaponProcSolverNearColDistVisualFilter",
    "wh_cs_WeaponSolverNearColDistVisualFilter",
    "wh_cs_WeaponSolverForceRecoilIntensityPos",
    "wh_cs_WeaponSolverForceRecoilIntensityRot"
}
local function visualGame(owner)
    local g,e,b,obj=scene(owner)
    local values,initial,writes={},{},{}
    for i,name in ipairs(filters) do
        initial[name]=i<=2 and i*.125 or -1
        values[name]=initial[name]
    end
    function g.System.GetCVar(key)
        local n=values[key]
        if n~=nil then return tostring(n) end
    end
    function g.System.SetCVar(key,n)
        assert(initial[key]~=nil,"non-visual write")
        writes[#writes+1]={key=key,n=n}
        values[key]=n
    end
    function g:expectVisual(on)
        for i,k in ipairs(filters) do
            local wanted=on and (i<=2 and 3 or 0) or initial[k]
            assert(values[k]==wanted,k.."="..tostring(values[k]))
        end
    end
    g.values,g.writes=values,writes
    return g,e,b,obj
end

check("fatal signal before callback or on delayed zero, without edits to damage or pose",function()
    for _,when in ipairs({"before","after","late"}) do
        local g,e,b=visualGame()
        b.dead,b.profile=false,"alive"
        setHealth(b,30)
        g:wait(.12)
        local hit={target=b,shooterId=e.id,damage=20}
        if when=="before" then b.dead=true end
        local result,victim=g.SinglePlayer.Client:OnHit(hit)
        assert(result=="chain" and victim==b and g.called==1 and hit.damage==20)
        if when~="before" then
            g:expectVisual(false)
            if when=="late" then g:wait(.04) end
            b.hp=0
            g:wait(.019)
        end
        g:expectVisual(true)
        assert(g:cmd("passage"):find("fatal | 4/4",1,true))
        g:wait(.24)
        g:expectVisual(false)
        assert(#g.writes==8 and b.requests+b.direct==0 and #b.pushes==0)
    end
end)

check("post-callback fatal event is handled synchronously and preserves all returns",function()
    local g,e,b=visualGame()
    b.dead,b.profile=false,"alive"
    setHealth(b,30)
    g.SinglePlayer.Client={OnHit=function(self,hit,x) b.hp=0 return nil,x,nil,hit.target end}
    g.restart()
    g:wait(.12)
    local a,n,c,d=g.SinglePlayer.Client:OnHit({target=b,shooter=e},42)
    assert(a==nil and n==42 and c==nil and d==b)
    g:expectVisual(true)
    assert(g:cmd("passage"):find("fatal",1,true))
end)

check("no global changes from normal hits, other attackers, old events or distant deaths",function()
    for _,why in ipairs({"survives","unrelated","expired","distant","no source","sheathed","wall"}) do
        local g,e,b=visualGame()
        b.dead,b.profile=false,"alive"
        setHealth(b,20)
        g:wait(.12)
        local hit={targetId=b.id,shooterId=e.id}
        if why=="unrelated" then hit.shooterId=20
        elseif why=="no source" then hit.shooterId=nil
        elseif why=="distant" then function b:GetWorldPos() return v(0,20,0) end
        elseif why=="sheathed" then e.drawn=false
        elseif why=="wall" then g.hits={{}} end
        g.SinglePlayer.Client:OnHit(hit)
        if why=="expired" then g:wait(.2) end
        if why~="survives" then b.hp=0 end
        g:wait(.26)
        assert(#g.writes==0,why)
    end
end)

check("anticipate an approaching held model only for a fallen body, without opening physics",function()
    for _,why in ipairs({"corpse","alive","stationary","distant","wall","NPC","disabled","unreadable"}) do
        local g,e,b=visualGame(why=="NPC" and "npc" or "player")
        if why=="alive" then b.dead,b.profile=false,"alive" end
        if why=="disabled" then g.FedhoriaKCD.set("passage","0") end
        if why=="wall" then g.hits={{}} end
        if why=="unreadable" then g.badQuery=true end
        function b:GetWorldBBox()
            local x=why=="distant" and 3 or .07
            return v(x,.4,.03),v(x+.3,.95,.32)
        end
        g:wait(.12)
        assert(#g.writes==0)
        if why~="stationary" then e.base=v(-.02,0,.2) end
        g:wait(.018)
        g:expectVisual(why=="corpse")
        assert(g.proxy.gate==0 and #b.pushes==0)
        if why=="corpse" then
            assert(g:cmd("passage"):find("approche",1,true))
            g:wait(.22)
            g:expectVisual(false)
        else assert(#g.writes==0,why) end
    end
end)

check("body-only entry is bounded even when contact persists, also in fed_tout",function()
    for _,all in ipairs({false,true}) do
        local g,e,b=visualGame()
        if all then g:cmd("tout") end
        g:wait(.12)
        g:overlapBody()
        g:wait(.025)
        g:expectVisual(true)
        assert(g.proxy.gate~=0 and g:cmd("passage"):find("corps | 4/4",1,true))
        g:wait(.55)
        g:expectVisual(false)
        assert(#g.writes==8 and g.proxy.gate~=0)
    end
end)

check("cancel early on walls, living actors, carry, item swap, disabled contacts and loads",function()
    for _,why in ipairs({"wall","live","carry","holster","swap","hide","toggle","reset","contact","load","passage","missing","revive","error","unload"}) do
        local g,e,b,obj=visualGame()
        g:wait(.12)
        g:overlapBody()
        g:wait(.025)
        g:expectVisual(true)
        local form=g.proxy
        if why=="wall" then g.hits[2]={}
        elseif why=="live" then g.hits[2]={collider=g:npc(11)}
        elseif why=="carry" then e.actor={IsCarryingCorpse=function() return true end}
        elseif why=="holster" then e.drawn=false
        elseif why=="swap" then e.item="new"
        elseif why=="hide" then obj.hidden=true
        elseif why=="toggle" or why=="reset" then g:cmd(why)
        elseif why=="load" then g.restart()
        elseif why=="missing" then g.player=nil
        elseif why=="revive" then b.dead,b.profile=false,"alive"
        elseif why=="error" then g.System.GetCurrTime=function() error("unavailable") end
        elseif why=="unload" then g.FedhoriaKCD=nil
        else g.FedhoriaKCD.set(why,"0") end
        g:wait(.03)
        g:expectVisual(false)
        if why=="passage" then assert(g.proxy==form and form.gate~=0 and not form.destroyed) end
    end
end)

check("readback detects refused and unavailable settings, no gameplay command fallback",function()
    for _,why in ipairs({"refused","absent","throws","partial","no setter"}) do
        local g=visualGame()
        local set=g.System.SetCVar
        if why=="absent" then g.System.GetCVar=nil
        elseif why=="no setter" then g.System.SetCVar=nil
        else
            function g.System.SetCVar(k,n)
                if why=="throws" then error("read-only") end
                if why=="partial" and k==filters[1] then set(k,n) end
            end
        end
        g:wait(.12)
        g:overlapBody()
        g:wait(.03)
        local msg=g:cmd("passage")
        assert(msg:find(why=="partial" and "1/4" or "0/4",1,true),why)
        assert(g.proxy.gate~=0 and not g.proxy.destroyed)
        g:wait(.25)
        g:expectVisual(false)
    end
end)

check("restore retries transient failures and respects external changes and aliases",function()
    local g=visualGame()
    local get,set=g.System.GetCVar,g.System.SetCVar
    local refused=false
    function g.System.GetCVar(k)
        if k==filters[2] then k=filters[1] end
        return get(k)
    end
    function g.System.SetCVar(k,n)
        if k==filters[1] and n~=3 and not refused then refused=true return end
        set(k,n)
    end
    g:wait(.12)
    g:overlapBody()
    g:wait(.03)
    assert(#g.writes==3)
    g.values[filters[4]]=0.75
    g:wait(.26)
    assert(refused and #g.writes==5)
    assert(g.values[filters[1]]==.125 and g.values[filters[4]]==.75)
end)

check("HP-only fallback needs the same collider and a recent moving player shape",function()
    for _,why in ipairs({"verified","static","no collision","different","other attacker"}) do
        local g,e,b=visualGame()
        b.dead,b.profile=false,"alive"
        setHealth(b,30)
        g:wait(.12)
        if why~="static" then e.base=v(-.02,0,.2) end
        g:wait(.016)
        if why=="different" then
            local another=g:npc(13)
            another.dead=true
            g.hits={{collider=another}}
        elseif why~="no collision" then g:overlapBody() end
        if why=="other attacker" then g.SinglePlayer.Client:OnHit({target=b,shooterId=19}) end
        b.hp=0
        g:wait(.016)
        local fatal=g:cmd("passage"):find("fatal au contact",1,true)
        assert((fatal~=nil)==(why=="verified"),why)
        g:wait(.4)
        g:expectVisual(false)
    end
end)

print(total.." tests passed")

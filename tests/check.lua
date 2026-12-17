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
            assert(self.dead or self.hp==0 or self.out)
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
            assert((self.dead or self.hp==0 or self.out or self.profile=="Sleep" or self.profile=="RagDoll"
                or self.class=="DeadBody") and not self.horse)
            near(mag(dir),1)
            assert(n>0 and n<=35 and mag(pos)>0)
            self.pushes[#self.pushes+1]={part=part,key=keys[part+1] or "auto",n=n,dir=dir,time=w.time,pos=pos}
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
    assert(e.stops==1 and e.requests==1 and e.profile=="ragdoll")
    game:wait(0.5)
    assert(e.stops==1 and e.requests==1 and e.direct==0 and #e.pushes==0)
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
check("only one actor fallback if the game retains an alive profile",function()
    local game=world()
    local e=game:npc(2,"NPC_Female")
    instrument(e,"alive")
    function e.actor:SetPhysicalizationProfile() e.requests=e.requests+1 end
    function e.actor:RagDollize() e.direct=e.direct+1 end
    game:wait(0.08)
    e.dead=true
    game:wait(0.9)
    assert(e.requests==1 and e.direct==1 and e.stops==1)
end)
check("missing profile API uses only the native actor fallback",function()
    local game=world()
    local e=game:npc(2)
    instrument(e,nil)
    e.actor.SetPhysicalizationProfile=nil
    e.actor.GetPhysicalizationProfile=nil
    game:wait(0.08)
    e.dead=true
    game:wait(0.6)
    assert(e.direct==1 and e.stops==1 and e.profile=="ragdoll")
end)

local function setHealth(e,hp)
    e.hp=hp
    e.soul={GetState=function(self,name)
        assert(name=="health")
        return e.hp
    end}
end
check("HP zero on OnHit entry switches before the original handler, once",function()
    local g=world()
    local e=g:npc(2)
    setHealth(e,15)
    instrument(e,"alive")
    local calls=0
    g.SinglePlayer.Client={OnHit=function(self,hit)
        calls=calls+1
        assert(e.profile=="ragdoll" and hit.targetId==e.id)
    end}
    g.restart()
    g:wait(.08)
    e.hp=0
    g.SinglePlayer.Client:OnHit({targetId=e.id})
    g.SinglePlayer.Client:OnHit({targetId=e.id})
    assert(calls==2 and e.stops==1 and e.requests==1)
    assert(table.concat(g.messages," "):match("detection=OnHit entree"))
    assert(table.concat(g.hud," "):match("0 PV | ragdoll confirme"))
    g:wait(.5)
    assert(e.direct==0 and e.requests==1)
end)
check("first hit before the scan switches on exit and preserves arguments and nil results",function()
    local g=world()
    local e=g:npc(2)
    setHealth(e,12)
    instrument(e,"alive")
    g.SinglePlayer.Client={OnHit=function(self,hit,n)
        assert(self==g.SinglePlayer.Client and n==5 and hit.target==e and e.requests==0)
        e.hp=0
        return nil,"original",nil,hit.target
    end}
    g.restart()
    local a,b,c,d=g.SinglePlayer.Client:OnHit({target=e},5)
    assert(a==nil and b=="original" and c==nil and d==e)
    assert(e.stops==1 and e.requests==1 and e.profile=="ragdoll" and g.time==0)
    assert(table.concat(g.messages," "):match("detection=OnHit sortie"))
end)
check("first hit on an old body or distant NPC never arms it",function()
    local g=world()
    local old,far=g:npc(2),g:npc(3)
    function far:GetWorldPos() return v(31,0,0) end
    g.SinglePlayer.Client={OnHit=function(self,hit) hit.target.hp=0 end}
    g.restart()
    for _,e in ipairs({old,far}) do
        setHealth(e,e==old and 0 or 10)
        instrument(e,"alive")
        g.SinglePlayer.Client:OnHit({target=e})
        g:wait(.01)
        assert(e.stops+e.requests+e.direct==0)
    end
end)
check("ending a reaction alone only suffices when it produced a ragdoll",function()
    for _,native in ipairs({true,false}) do
        local g=world()
        local e=g:npc(2)
        setHealth(e,8)
        instrument(e,"alive")
        local calls=0
        e.hitDeathReactions={binds={EndCurrentReaction=function()
            calls=calls+1
            if native then e.profile="RagDoll" end
            return true
        end}}
        g:wait(.08)
        e.hp=0
        g.SinglePlayer.Client:OnHit({target=e})
        assert(calls==1 and e.stops==(native and 0 or 1) and e.requests==e.stops)
        assert(e.profile:lower()=="ragdoll")
        g:wait(.4)
        assert(e.direct==0)
    end
end)
check("only a still-dead animated actor gets a single early fallback",function()
    for _,why in ipairs({"overwritten","attached","carried","recovered","sleep","KO","disabled","unknown","reload","late"}) do
        local g=world()
        local e=g:npc(2)
        instrument(e,"alive")
        setHealth(e,20)
        g:wait(.08)
        e.hp=0
        g.SinglePlayer.Client:OnHit({target=e})
        assert(e.requests==1 and e.direct==0)
        e.profile="alive"
        if why=="attached" then function e:GetParent() return g.player end
        elseif why=="carried" then g.player.actor={IsCarryingCorpse=function() return true end}
        elseif why=="recovered" then e.hp=10
        elseif why=="sleep" then e.profile="sleep"
        elseif why=="KO" then e.out=true
        elseif why=="disabled" then g.FedhoriaKCD.set("mort","0")
        elseif why=="unknown" then e.actor.GetPhysicalizationProfile=nil
        elseif why=="reload" then g.restart()
        elseif why=="late" then for _,timer in ipairs(g.queue) do timer.due=timer.due+.1 end end
        g:wait(.03)
        assert(e.direct==(why=="overwritten" and 1 or 0),why)
        e.profile,e.GetParent,e.out,g.player.actor="alive",nil,false,nil
        g:wait(.6)
        assert(e.stops==1 and e.requests==1 and e.direct==(why=="overwritten" and 1 or 0),why)
    end
end)
check("no profile readback is reported as a request, never a confirmation",function()
    local g=world()
    local e=g:npc(2)
    instrument(e,"alive")
    e.actor.GetPhysicalizationProfile=nil
    g:wait(.08)
    e.dead=true
    g.SinglePlayer.Client:OnHit({target=e})
    g:wait(.4)
    assert(e.requests==1 and e.direct==0)
    local hud=table.concat(g.hud," ")
    assert(hud:match("IsDead | ragdoll demande") and not hud:match("confirme"))
end)
check("a rejected profile falls back immediately without touching the entity slot",function()
    local g=world()
    local e=g:npc(2)
    instrument(e,"alive")
    function e.actor:SetPhysicalizationProfile() e.requests=e.requests+1 return false end
    g:wait(.08)
    e.dead=true
    g.SinglePlayer.Client:OnHit({target=e})
    assert(e.requests==1 and e.direct==1 and e.profile=="ragdoll")
    g:wait(.5)
    assert(e.direct==1 and e.stops==1)
end)
check("death on the frame an NPC disappears from a proximity scan is still detected",function()
    local g=world()
    local e=g:npc(2)
    setHealth(e,12)
    instrument(e,"alive")
    g:wait(.15)
    g.System.GetEntitiesInSphereByClass=function() return {} end
    e.hp=0
    g:wait(.016)
    assert(e.requests==1 and e.stops==1 and e.profile=="ragdoll")
    assert(table.concat(g.messages," "):match("detection=sortie de zone"))
end)
check("positive to zero HP skips a delayed death flag within one 16 ms interval",function()
    local game=world()
    local e=game:npc(2)
    setHealth(e,18)
    instrument(e,"alive")
    game:wait(0.081)
    e.hp=0
    game:wait(0.016)
    assert(not e.dead and e.stops==1 and e.requests==1 and e.profile=="ragdoll")
    game:wait(0.6)
    assert(#e.pushes==0 and #e.launches==0)
    assert(table.concat(game.hud," "):match("0 PV"))
    assert(table.concat(game.hud," "):match("profil ragdoll"))
    assert(table.concat(game.messages," "):match("vitesse verticale mesuree"))
    for _,m in ipairs(game.hud) do assert(m:find("CLEMENTINE 0.28.0",1,true)) end
    e.dead=true
    game:wait(1.7)
    assert(e.requests==1 and game:cmd("status"):match("chutes=1 "))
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
    assert(e.stops==1 and e.requests==1 and #e.pushes==0)
    assert(game:cmd("status"):match("chutes=1 "))
end)
check("character slot stays untouched even when both actor methods fail",function()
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
    assert(slots==0 and e.requests==1 and e.direct==1 and e.stops==1)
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
    assert(game.FedhoriaKCD.word=="CLEMENTINE")
    local label="Fedhoria CLEMENTINE 0.28.0 "..(diagnostic and "TEST" or "Standard")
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
    assert(original:match("FED_CONFIG actif=1 contact=1 pnj=1 force=5 force_poing=5 longueur=0.85 visible=1 axe=3 inverse=0 mort=2 tout=0"))
    set("pnj","0.5")
    set("longueur","9")
    set("unknown","0")
    assert(game:cmd("export")==original)
    set("pnj","0")
    set("longueur","1,3")
    set("inverse","1")
    set("force","1")
    game:cmd("power")
    assert(game:cmd("export"):match("pnj=0 force=1.25 force_poing=5 longueur=1.3 visible=1 axe=3 inverse=1"))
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
local function scene(owner,side,maximum)
    local game=world()
    game.FedhoriaKCD.set("force",maximum and 10 or 1)
    game.FedhoriaKCD.set("levee",0) -- baseline vector tests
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
    game.Physics.RayWorldIntersection=function() return {} end
    function game:overlapBody(slot,part,point)
        self.hits={{collider=body,partid0=slot or 5,partid1=part or 3,center=point}}
    end
    return game,carrier,body,obj
end

-- Lift is now conditional on a live-to-dead transition. Keep the
-- single-frame trajectory tests independent of the configured delay.
local function fatalContact(g,b,delay)
    g.FedhoriaKCD.set("delai",delay or 0)
    b.dead,b.profile=false,"alive"
    g:wait(.12)
    b.dead=true
end

check("no teleports, solver overrides, attachment changes or damage writes",function()
    for _,api in ipairs({"SetCVar","WeaponSolver","PhysicalizeAttachment","CreateHit",
        "ServerHit","SetAttachment","SetWorldPos","AttachChild","SetHealth",
        'request(e,"SetPhysicalizationProfile"', "SetMovementControlledByAnimation", 'request(e,"RagDollize"', 'e:RagDollize'}) do
        assert(not source:find(api,1,true),api)
    end
end)

check("non-colliding sensors follow a moving, rotating held entity",function()
    local g,e,b=scene()
    g:wait(.11)
    local p=assert(g.proxy)
    assert(p.gate==0 and p.nosave and p.gravity and p.passive and p.filter==-1 and p.queryMask==30)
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
    near(p.pos.x,.02)
    near(p.axis.z,.2/math.sqrt(.98^2+.2^2))
    assert(g.spawns==1 and p.gate==0 and p.passive)
    assert(b.wakes==0 and #b.pushes==0 and #b.launches==0)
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
    e.base.x=e.base.x+.032
    g:wait(.15)
    assert(g.proxy.gate==0 and table.concat(g.messages," "):match("Poussee PNJ"))
    g.FedhoriaKCD.set("pnj","0")
    g:wait(.25)
    assert(g.spawns==1 and g.removed==1 and #b.pushes==1)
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

check("no sensor API leaves the direct fall active without scripted motion",function()
    local g,e,b=scene()
    g.System.SpawnEntity=nil
    local other=g:npc(5)
    instrument(other,"alive")
    setHealth(other,10)
    g:wait(.12)
    other.hp=0
    g:wait(.6)
    assert(other.stops==1 and other.requests==1 and #other.pushes==0)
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
            assert(math.abs(p.pos.x-e.base.x)<1e-6 and p.gate==0 and g.proxy==p and not p.destroyed)
        end
        assert(g.removed==0 and g:cmd("status"):match("contacts=0 tests=%d+ formes=1 poussees=0"))
        assert(#live.pushes==0 and #live.launches==0)
    end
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
        assert(p.gate==0)
        mask(true)
        e.base.x=e.base.x+.05
        g:wait(.08)
        assert(p.gate==0 and math.abs(p.pos.x-e.base.x)<1e-6 and g:cmd("os"):find("suivi temporaire"),why)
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

check("mort 1 keeps the COCO reaction binding, animation fallback and profile",function()
    for _,outcome in ipairs({"success","refused","absent"}) do
        local g=world()
        local b=g:npc(2)
        instrument(b,"alive")
        g.FedhoriaKCD.set("mort","1")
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
        assert(old.gate==0)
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
            g.hits[4]={collider=ko,partid0=1,partid1=9}
        end
        e.base.x=e.base.x+.032
        g:wait(.05)
        assert(g.proxy.gate==0 and g.proxy.surface==0 and g.proxy.passive,kind)
        assert(b.stops+b.requests+b.direct==0 and b.wakes==1 and #b.pushes==1,kind)
        if kind=="multiple" then assert(#g.entities[5].pushes==1) end
    end
end)

check("diagnostic mode clears on gameplay load and reset, also works from contact 0",function()
    for _,action in ipairs({"load","reset"}) do
        local g=scene()
        g.FedhoriaKCD.set("contact","0")
        g:cmd("tout")
        g:wait(.12)
        local p=g.proxy
        assert(p.gate==0 and g:cmd("export"):find("tout=1"))
        if action=="load" then g.restart() else g:cmd("reset") end
        g:wait(.15)
        assert(p.destroyed and g.proxy.gate==0 and g:cmd("export"):find("tout=0"))
    end
end)

check("one local impulse at the reported surface with direction and strength from translation",function()
    local g,e,b=scene()
    fatalContact(g,b)
    local point=v(-.043,.39,.214)
    g:overlapBody(5,27,point)
    e.base=v(-.048,0,.224)
    g:wait(.02)
    local push=assert(b.pushes[1])
    assert(push.part==27 and b.wakes==1 and g.proxy.gate==0)
    near(push.dir.x,.8)
    near(push.dir.z,.6)
    near(push.n,6.25)
    near(push.pos.x,point.x)
    near(push.pos.y,point.y)
    near(push.pos.z,point.z)
    assert(g:cmd("os"):find("boule 6/12"))
    assert(g:cmd("status"):find("poussees=1"))
    assert(table.concat(g.hud," "):find("Poussee joueur"))
end)

check("rotation about a stationary midpoint sends opposite local vectors at either end",function()
    local g,e,b=scene()
    local other=g:npc(4)
    other.dead=true
    g:wait(.12)
    local angle=.11
    e.axis=v(math.sin(angle),math.cos(angle),0)
    e.base=v(-.08-.425*e.axis.x,.425-.425*e.axis.y,.2)
    g.hits={{collider=b,partid0=0,partid1=9},{collider=other,partid0=11,partid1=15}}
    g:wait(.02)
    local a,c=assert(b.pushes[1]),assert(other.pushes[1])
    near(g.proxy.pos.x,-.08)
    near(g.proxy.pos.y,.425)
    near(a.pos.x,-.08-.38*e.axis.x)
    near(c.pos.x,-.08+.38*e.axis.x)
    near(a.n,2.5*.76*math.sin(angle/2)/.016)
    near(a.n,c.n)
    near(a.dir.x,-c.dir.x)
    near(a.dir.y,-c.dir.y)
    assert(a.dir.x<-.99 and c.dir.x>.99 and a.part==9 and c.part==15)
end)

check("rotation about the grip scales by distance and chooses one fastest sphere per body",function()
    local g,e,b=scene()
    local other=g:npc(4)
    other.dead=true
    g:wait(.12)
    e.axis=v(.1,math.sqrt(.99),0)
    g.hits={{collider=b,partid0=0,partid1=7},{collider=b,partid0=11,partid1=5},
        {collider=b,partid0=1,partid1=6},{collider=other,partid0=0,partid1=0}}
    g:wait(.02)
    assert(#b.pushes==1 and b.pushes[1].part==5 and other.pushes[1].part==0)
    near(b.pushes[1].n/other.pushes[1].n,.805/.045)
    assert(g:cmd("status"):find("poussees=2"))
end)

check("gain is live, accepts comma decimals, zero and bounded large values",function()
    for _,gain in ipairs({"0","0,5","1","2","9","11","-1","no"}) do
        local g,e,b=scene()
        g:wait(.12)
        local old=g.proxy
        local command=g.commands.fed_set:gsub("%%%%",'"force","'..gain..'"')
        setfenv(assert(loadstring(command)),g)()
        e.base.x=e.base.x+.032
        g:overlapBody()
        g:wait(.03)
        assert(g.proxy==old and old.gate==0 and g.spawns==1)
        if gain=="0" then assert(#b.pushes==0 and b.wakes==0)
        else
            local factor=({["0,5"]=.5,["2"]=2,["9"]=9})[gain] or 1
            near(b.pushes[1].n,math.min(factor>2 and 12 or 35,5*factor))
            assert(#b.launches==(factor>2 and 1 or 0))
            near(b.pushes[1].dir.x,1)
        end
    end
end)

check("holding contact never stacks impulses and a separated return re-arms",function()
    local g,e,b=scene()
    g:wait(.12)
    g:overlapBody()
    for i=1,26 do
        e.base.x=e.base.x+.016
        if i==12 then g.FedhoriaKCD.set("force",2) end
        g:wait(.016)
    end
    assert(#b.pushes==1)
    g.hits={}
    g:wait(.04)
    g:overlapBody()
    e.base.x=e.base.x-.016
    g:wait(.016)
    assert(#b.pushes==2 and b.pushes[2].dir.x<0)
    near(b.pushes[2].n,5)
end)

check("contact centre recovers unknown or different slot IDs, no guessing remote points",function()
    for _,slot in ipairs({1,520,"missing"}) do
        local g,e,b=scene()
        g:wait(.12)
        g:overlapBody(slot,68,v(-.04,.805,.2))
        e.base.x=e.base.x+.032
        g:wait(.02)
        assert(g:cmd("os"):find("boule 12/12") and b.pushes[1].part==68)
        near(b.pushes[1].pos.y,.805)
    end
    for _,point in ipairs({v(0,0,0),v(100,50,12),v(0/0,3,4)}) do
        local g,e,b=scene()
        g:wait(.12)
        g.hits={{collider=b,center=point}}
        e.base.x=e.base.x+.032
        g:wait(.03)
        assert(#b.pushes==0 and b.wakes==0)
    end
end)

check("no impulse from a static sensor, initial overlap, teleport, equip swap or model return",function()
    for _,why in ipairs({"still","initial","teleport","swap","hidden","reset","reversal"}) do
        local g,e,b,obj=scene()
        if why=="initial" then g:overlapBody() end
        g:wait(.12)
        g:overlapBody()
        if why=="initial" then e.base.x=e.base.x+.032
        elseif why=="teleport" then e.base.x=.85
        elseif why=="swap" then e.item="new" e.base.x=.08
        elseif why=="reset" then g.restart()
        elseif why=="reversal" then e.axis=v(0,-1,0)
        elseif why=="hidden" then
            function e:GetBonePos() return e.base end
            obj.hidden=true
            g:wait(.08)
            obj.hidden=false
            e.base.x=.02
        end
        g:wait(.26)
        assert(#b.pushes==0 and g.proxy.gate==0 and b.wakes==0,why)
    end
end)

check("only changed state and local overlap allow pushing a newly fallen body",function()
    local g,e,b=scene()
    b.dead,b.profile=false,"alive"
    g:wait(.12)
    g:overlapBody()
    e.base.x=e.base.x+.032
    g:wait(.02)
    assert(#b.pushes==0)
    b.dead=true
    e.base.x=e.base.x+.032
    g:wait(.02)
    assert(#b.pushes==1 and b.wakes==1 and #b.launches==0)
end)

check("fed_tout extends pushes to movable props only and never enables native collisions",function()
    for _,all in ipairs({true,false}) do
        local g,e,b,obj=scene()
        g:wait(.12)
        local p=g.proxy
        if all then g:cmd("tout") end
        local crate={id=5,class="BasicEntity",GetMass=function() return 2 end}
        local calls=0
        function crate:AddImpulse(part,point,dir,n)
            assert(part==11 and dir.x>0)
            calls=calls+1
        end
        g.entities[5]=crate
        local living=g:npc(6)
        g.hits={{collider=crate,partid0=3,partid1=11},{collider=living,partid0=4},
            {collider=g.player,partid0=3},{collider=obj,partid0=2},{}}
        e.base.x=e.base.x+.032
        g:wait(.04)
        assert(calls==(all and 1 or 0) and #living.pushes==0)
        assert(p==g.proxy and p.passive and p.gate==0 and p.surface==0 and p.filter==-1)
        if all then assert(g:cmd("tout"):find("CORPS")) end
    end
end)

check("no push on a hidden, attached, carried, mounted, missing or living target",function()
    for _,why in ipairs({"hidden","parent","linked","mount","missing","live","carry"}) do
        local g,e,b=scene()
        g:wait(.12)
        g:cmd("tout")
        if why=="hidden" then function b:IsHidden() return true end
        elseif why=="parent" then function b:GetParent() return e end
        elseif why=="linked" then function b.actor:GetLinkedEntity() return e end
        elseif why=="mount" then b.horse=true
        elseif why=="missing" then g.entities[b.id]=nil
        elseif why=="live" then b.dead,b.profile=false,"alive"
        else e.actor={IsCarryingCorpse=function() return true end} end
        g:overlapBody()
        e.base.x=e.base.x+.032
        g:wait(.03)
        assert(#b.pushes==0 and b.wakes==0,why)
    end
end)

check("fast swept contact uses its own trajectory and world point even if overlap query fails",function()
    for _,bad in ipairs({false,true}) do
        local g,e,b,obj=scene()
        g.badQuery=bad
        g:wait(.12)
        local calls=0
        function g.Physics.RayWorldIntersection(a,d,n,mask,owner,skip)
            assert(n==1 and mask==287 and owner==e.id and skip==obj.id)
            calls=calls+1
            if a.y>.8 then return {{entity=b,dist=d.x*.5,partid=12}} end
            return {}
        end
        e.base.x=e.base.x+.10
        g:wait(.02)
        assert(calls==12 and #b.pushes==1 and b.pushes[1].part==12)
        near(b.pushes[1].pos.x,-.03)
        near(b.pushes[1].pos.y,.805)
        near(b.pushes[1].n,2.5*.10/.016)
        assert(g:cmd("os"):find("trajet"))
    end
end)

check("no guessed position, no remote swept hit and no fallback velocity on failed impulse",function()
    for _,why in ipairs({"no point","ray miss","no API","refused"}) do
        local g,e,b=scene()
        g:wait(.12)
        if why=="no point" then g.hits={{collider=b}}
        elseif why=="ray miss" then
            g.badQuery=true
            function g.Physics.RayWorldIntersection() return {{entity=b,pos=v(0,15,0)}} end
        elseif why=="no API" then g:overlapBody() b.AddImpulse=nil
        else g:overlapBody() function b:AddImpulse() return false end end
        e.base.x=e.base.x+.10
        g:wait(.04)
        assert(#b.pushes==0 and #b.launches==0 and g.proxy.gate==0)
        assert(g:cmd("status"):find("poussees=0"))
    end
end)

check("an entities-only overlap report must be localized by an actual sphere trace",function()
    local g,e,b=scene()
    g:wait(.12)
    g.overlap=function() return {entities={b},contacts={}} end
    function g.Physics.RayWorldIntersection(a,d)
        if a.y<.05 then return {{entity=b,dist=d.x/2}} end
        return {}
    end
    e.base.x=e.base.x+.032
    g:wait(.02)
    assert(#b.pushes==1 and b.pushes[1].part==-1)
    near(b.pushes[1].pos.y,.045)
    near(b.pushes[1].pos.x,-.064)
end)

check("equivalent world motion gives the same impulse at different frame intervals",function()
    for _,dt in ipairs({.016,.031,.05}) do
        local g,e,b=scene()
        g:wait(.114)
        e.base.x=e.base.x+dt*2
        g:overlapBody(7,8)
        g.queue[1].due=.114+dt
        g:wait(dt+.001)
        near(b.pushes[1].n,5)
    end
end)

local function high()
    local g,e,b=scene()
    g.FedhoriaKCD.set("force",9)
    g:wait(.12)
    return g,e,b
end

check("x9 combines a surface impulse with measured whole-body motion once",function()
    local g,e,b=high()
    local pos=v(10,10,.4)
    function b:GetCenterOfMassPos() return pos end
    function b:SetVelocity(velocity)
        self.velocity=velocity
        self.launches[#self.launches+1]=velocity
    end
    e.base.x=e.base.x+.032
    g:overlapBody(5,27,v(-.043,.39,.214))
    g:wait(.02)
    assert(#b.launches==1 and #b.pushes==1 and b.wakes==1)
    near(b.velocity.x,6*7/8)
    near(b.velocity.z,0)
    near(b.pushes[1].pos.y,.39)
    assert(b.pushes[1].part==27)
    assert(g:cmd("os"):find("SetVelocity"))
    g:wait(.20)
    pos.x=15.03
    g:wait(1.25)
    assert(#b.launches==1 and b.wakes==1 and #b.pushes==1)
    assert(table.concat(g.hud," "):find("Deplacement horizontal 5.03 m",1,true))
end)

check("silent velocity rejection escalates once per stage then stops",function()
    local g,e,b=high()
    local alt,center=0,0
    function b:SetVelocityEx(velocity,spin)
        assert(mag(spin)==0 and velocity.x>5)
        alt=alt+1
    end
    function b:GetMass() return 75 end
    local old=b.AddImpulse
    function b:AddImpulse(part,point,dir,n)
        if part~=-1 then return old(self,part,point,dir,n) end
        assert(mag(point)==0)
        near(n,75*mag(self.launches[1]))
        center=center+1
    end
    e.base.x=e.base.x+.032
    g:overlapBody()
    g:wait(.12)
    assert(#b.launches==1 and alt+center==0)
    g:wait(.08)
    assert(alt==1 and center==0)
    g:wait(2)
    assert(alt==1 and center==1 and #b.pushes==1 and #b.launches==1)
    assert(g:cmd("os"):find("Deplacement horizontal 0.00 m",1,true))
end)

check("missing primary method can use SetVelocityEx or the mass-based impulse immediately",function()
    for _,alt in ipairs({true,false}) do
        local g,e,b=high()
        b.SetVelocity=nil
        local calls=0
        if alt then
            b.AddImpulse=nil
            function b:SetVelocityEx(velocity,spin)
                calls=calls+1
                self.velocity=velocity
                assert(mag(spin)==0 and velocity.x>5)
            end
        else
            function b:AddImpulse(part,point,dir,n)
                if part==-1 and mag(point)==0 and n>400 then calls=calls+1 end
            end
        end
        e.base.x=e.base.x+.032
        g:overlapBody()
        g:wait(.03)
        assert(calls==1)
        g:wait(.5)
        assert(calls==1 and g:cmd("status"):find("poussees=1"))
    end
end)

check("a pending retry cannot affect a carried, released, healed or stale body",function()
    for _,cause in ipairs({"carry","linked","reload","zero","disabled","live","missing","delayed","motion"}) do
        local g,e,b=high()
        e.base.x=e.base.x+.032
        g:overlapBody()
        g:wait(.02)
        assert(#b.launches==1)
        g.hits={}
        if cause=="carry" then e.actor={IsCarryingCorpse=function() return true end}
        elseif cause=="linked" then function b:GetParent() return e end
        elseif cause=="reload" then g.restart()
        elseif cause=="zero" then g.FedhoriaKCD.set("force",0)
        elseif cause=="disabled" then g.FedhoriaKCD.set("contact",0)
        elseif cause=="live" then b.profile,b.dead="alive",false
        elseif cause=="missing" then g.entities[2]=nil
        elseif cause=="delayed" then g.queue[1].due=g.time+.36
        else function b:GetWorldPos() return v(.7,0,0) end end
        g:wait(.07)
        e.actor,b.GetParent=nil,nil
        g:wait(.6)
        assert(#b.launches==1 and b.wakes==1 and #b.pushes==1,cause)
    end
end)

check("tracked fatal hit still launches after the sphere stops, before the next proximity scan",function()
    local g,e,b=high()
    b.dead,b.profile=false,"alive"
    setHealth(b,20)
    g:wait(.11)
    e.base.x=e.base.x+.06
    g:wait(.016)
    b.hp=0
    g.SinglePlayer.Client:OnHit({target=b,shooterId=e.id,pos=v(-.05,.39,.2),ipart=8})
    assert(b.profile=="ragdoll" and b.stops==1)
    g:wait(.12)
    assert(#b.launches==0 and #b.pushes==1 and b.pushes[1].part==8)
    g:wait(.07)
    assert(#b.launches==1 and #b.pushes==1)
    near(b.launches[1].x,6*7/8)
    near(b.launches[1].z,0)
    assert(g:cmd("os"):find("OnHit"))
end)

check("a hit fallback needs a held sensor, a matching shooter, a nearby point and an eligible target",function()
    for _,cause in ipairs({"wrong","far","live","missing","holstered","still","correct"}) do
        local g,e,b=high()
        if cause=="live" then b.profile,b.dead="alive",false end
        if cause=="holstered" then e.drawn=false end
        local hit={target=b,shooterId=cause=="wrong" and 14 or e.id,
            pos=v(-.08,cause=="far" and 15 or .39,.2),dir=v(0,0,-1)}
        if cause=="missing" then hit.pos=nil end
        b.GetBoneNameFromTable=nil
        if cause~="still" then e.base.y=e.base.y+.04 end
        g.SinglePlayer.Client:OnHit(hit)
        g:wait(.045)
        assert(#b.launches==(cause=="correct" and 1 or 0),cause)
        if cause=="correct" then near(b.launches[1].y,5.25) near(b.launches[1].z,0) end
    end
end)

check("empty physics queries cannot displace an old corpse via approximate joint radii",function()
    for _,cause in ipairs({"joint","far","jump","still","carry","disabled","KO"}) do
        local g,e,b=high()
        g.badQuery=true
        g.Physics=nil
        if cause=="carry" then function b:GetParent() return e end end
        if cause=="disabled" then g.FedhoriaKCD.set("force",0) end
        if cause=="KO" then b.dead,b.out,b.profile=false,true,"sleep" end
        if cause=="far" then
            for _,p in pairs(b.p) do p.x=p.x+2 end
        end
        if cause~="still" then e.base.x=e.base.x+(cause=="jump" and .96 or .035) end
        g:wait(.02)
        local expected=cause=="KO"
        assert(#b.launches==(expected and 1 or 0),cause)
        if expected then assert(g:cmd("os"):find("squelette")) end
    end
end)

check("x9 never projects living actors, the player or props in diagnostic mode",function()
    local g,e,b=high()
    b.dead,b.profile=false,"alive"
    g:cmd("tout")
    local count=0
    local obj={id=11,class="BasicEntity",GetMass=function() return 5 end,
        SetVelocity=function() count=count+1 end,AddImpulse=function() count=count+10 end}
    g.entities[obj.id]=obj
    function e:SetVelocity() count=count+100 end
    g.hits={{collider=obj,partid0=3},{collider=b,partid0=4},{collider=e,partid0=2}}
    e.base.x=e.base.x+.032
    g:wait(.4)
    assert(count==10 and #b.launches==0 and #b.pushes==0)
end)

check("3D projection at x10 waits for 150 ms then uses the moving sphere direction once",function()
    for _,side in ipairs({1,-1}) do
        local g,e,b=scene(nil,nil,true)
        g:wait(.12)
        e.base.x=e.base.x+side*.04
        g:overlapBody()
        g:wait(.15)
        assert(#b.launches==0 and #b.pushes==0)
        g:wait(.04)
        assert(#b.launches==1 and #b.pushes==0 and b.wakes==1)
        near(b.launches[1].x,side*6)
        near(b.launches[1].y,0)
        near(b.launches[1].z,0)
        assert(table.concat(g.hud," "):find("Vecteur 3D | boule 6 | surface | SetVelocity",1,true))
        b.velocity=b.launches[1]
        g:wait(.9)
        assert(#b.launches==1 and #b.pushes==0 and g:cmd("status"):find("poussees=1"))
    end
end)
check("3D projection uses the cached pass at death even if the collider and sensor disappear",function()
    for _,why in ipairs({"near","far","still","off","carry","live"}) do
        local g,e,b=scene(nil,nil,true)
        b.dead,b.profile=false,"alive"
        setHealth(b,12)
        if why=="far" then function b:GetWorldPos() return v(5,0,0) end end
        g:wait(.12)
        if why~="still" then e.base.x=e.base.x-.06 end
        g:wait(.017)
        if why~="live" then b.hp=0 end
        g.SinglePlayer.Client:OnHit({target=b})
        e.item=nil
        g:wait(.04)
        if why=="off" then g.FedhoriaKCD.set("force",0) end
        if why=="carry" then e.actor={IsCarryingCorpse=function() return true end} end
        g:wait(.10)
        assert(#b.launches==0)
        g:wait(.12)
        assert(#b.launches==(why=="near" and 1 or 0),why)
        if why=="near" then
            near(b.launches[1].x,-6)
            near(b.launches[1].z,0)
            assert(b.stops==1 and table.concat(g.messages," "):find("passage | SetVelocity"))
        end
    end
end)
check("0.3 fallback keeps the original central 240 impulse and cancels stale targets",function()
    for _,why in ipairs({"fallback","reload","linked","revived","mute"}) do
        local g,e,b=scene(nil,nil,true)
        local count=0
        b.SetVelocity=nil
        function b:AddImpulse(part,pos,dir,n)
            assert(part==-1 and mag(pos)==0 and n==240)
            near(dir.x,1) near(dir.y,0) near(dir.z,0)
            count=count+1
        end
        g:wait(.12)
        e.base.x=e.base.x+.05
        g:overlapBody()
        g:wait(.025)
        g.hits={}
        if why=="linked" then function b:GetParent() return e end end
        if why=="reload" then g.restart() end
        if why=="revived" then b.profile,b.dead="alive",false end
        if why=="mute" then g.FedhoriaKCD.set("force",0) end
        g:wait(.6)
        assert(count==(why=="fallback" and 1 or 0),why)
    end
end)
check("pure vertical, diagonal and downward contacts keep their exact XYZ direction at x9 and x10",function()
    for _,gain in ipairs({9,10}) do
        for _,delta in ipairs({v(0,0,.04),v(0,0,-.04),v(-.02,.04,-.03),v(.03,-.02,.04)}) do
            local g,e,b=scene(nil,nil,true)
            g.FedhoriaKCD.set("force",gain)
            fatalContact(g,b)
            local a=e.base
            e.base=v(a.x+delta.x,a.y+delta.y,a.z+delta.z)
            g:overlapBody()
            g:wait(.02)
            e.base=a -- reverse during the delay
            g:wait(.17)
            local u=assert(b.launches[1])
            local speed=gain==10 and 6 or 5.25
            for _,axis in ipairs({"x","y","z"}) do
                near(u[axis],speed*delta[axis]/mag(delta))
                if gain==9 then near(b.pushes[1].dir[axis],delta[axis]/mag(delta)) end
            end
        end
    end
end)
check("two spheres rotating around a fixed midpoint project opposite 3D vectors",function()
    local g,e,b=scene(nil,nil,true)
    local other=g:npc(4)
    other.dead=true
    other.dead=false
    fatalContact(g,b)
    other.dead=true
    e.axis=v(.08,math.sqrt(1-.08^2-.12^2),-.12)
    e.base=v(-.08-.425*e.axis.x,.425-.425*e.axis.y,.2-.425*e.axis.z)
    g.hits={{collider=b,partid0=0},{collider=other,partid0=11}}
    g:wait(.2)
    local a,d=assert(b.launches[1]),assert(other.launches[1])
    local delta=v(e.axis.x,e.axis.y-1,e.axis.z)
    for _,axis in ipairs({"x","y","z"}) do
        near(a[axis],-d[axis])
        near(d[axis],6*delta[axis]/mag(delta))
    end
end)
check("the delayed impulse fallback follows the sphere even when hit.dir disagrees",function()
    local g,e,b=scene(nil,nil,true)
    g:wait(.12)
    b.SetVelocity=nil
    local dir
    function b:AddImpulse(part,point,v,n) dir=v end
    g.SinglePlayer.Client:OnHit({target=b,shooterId=e.id,pos=v(-.08,.39,.2),dir=v(0,0,1)})
    e.base=v(-.08,.03,.16)
    g:wait(.21)
    assert(dir)
    near(dir.x,0)
    near(dir.y,.6)
    near(dir.z,-.8)
end)
local function bareHands()
    local g,e,b,obj=scene()
    g:cmd("reset")
    local empty=handle("0000000000000000")
    e.item,e.drawn=empty,false
    function e.human:GetItemInHand(i) return i==0 and e.item or empty end
    -- First guard pose logged by FRAISE, relative to Hips.
    local pose={Hips=v(0,0,.92),RightHand=v(.294,-.241,1.408),LeftHand=v(.595,.006,1.466),
        RightHandMiddle1=v(.336,-.24,1.428),LeftHandMiddle1=v(.641,.01,1.466)}
    function e:GetBonePos(name) return pose[name] end
    return g,e,b,pose,obj
end

check("empty KCD handles and raised hands create one passive sphere on each set of knuckles at x5",function()
    local g,e,b,p=bareHands()
    g:wait(.12)
    assert(g.spawns==2 and g.lookups==0 and g:cmd("status"):find("force=5.00"))
    local r,l=g.entities[51],g.entities[52]
    for _,obj in ipairs({r,l}) do
        assert(obj and obj.slots[0] and not obj.slots[1] and obj.passive and obj.gate==0)
        near(obj.slots[0].scale,.13)
        near(obj.slots[0].pos.y,0)
    end
    near(r.pos.x,p.RightHandMiddle1.x)
    near(l.pos.z,p.LeftHandMiddle1.z)
    assert(g:cmd("os"):find("poing droit.*poing gauche"))
    g.FedhoriaKCD.set("visible",0)
    g:wait(.04)
    assert(r.slots[0].visible==0 and l.slots[0].visible==0 and g.spawns==2)
    assert(#b.launches+#b.pushes==0)
end)

check("each fist uses its own XYZ travel, closest real point and no held item ID",function()
    for _,side in ipairs({"Right","Left"}) do
        local g,e,b,p=bareHands()
        g.FedhoriaKCD.set("levee_poing",0)
        local key=side.."HandMiddle1"
        local sign=side=="Right" and 1 or -1
        g:wait(.12)
        local old=p[key]
        local point=v(old.x+.024*sign,old.y,old.z-.032)
        p[key]=point
        g:overlapBody(0,14,point)
        g:wait(.02)
        assert(#b.launches==1 and #b.pushes==1 and b.pushes[1].part==14)
        near(b.pushes[1].dir.x,.6*sign)
        near(b.pushes[1].dir.z,-.8)
        near(b.pushes[1].pos.x,point.x)
        near(b.launches[1].x,2.25*.6*sign)
        near(b.launches[1].z,-2.25*.8)
        assert(g:cmd("os"):find(sign==1 and "poing droit surface" or "poing gauche surface"))
    end
end)

check("idle hands, combat fallback, downstroke, equipped object and carry have separate lifecycles",function()
    local g,e,b,p=bareHands()
    p.RightHandMiddle1,p.LeftHandMiddle1=nil,nil
    p.RightHand,p.LeftHand=v(.2,0,.944),v(-.2,.3,.946)
    g:wait(.16)
    assert(g.spawns==0)
    local combat=true
    e.soul={IsInCombatMode=function() return combat end}
    g:wait(.16)
    assert(g.spawns==2)
    near(g.entities[51].pos.x,.2)
    combat=false
    g:wait(.07)
    assert(g.removed==0)
    g:wait(.26)
    assert(g.removed==2)
    e.drawn=true
    g:wait(.15)
    assert(g.spawns==4)
    e.item="different"
    g:wait(.04)
    assert(g.removed==4 and g.spawns==5 and g.proxy.slots[1])
    e.item=nil
    g:wait(.04)
    assert(g.spawns==7 and g.removed==5)
    e.actor={IsCarryingCorpse=function() return true end}
    g:wait(.04)
    assert(g.removed==7 and g:cmd("os"):find("portage"))
end)

local function grabScene()
    local g,e,b=scene(nil,nil,true)
    local state={held=false,calls=0,profiles={},updates={}}
    e.actor={IsCarryingCorpse=function() return state.held end}
    function b.actor:SetPhysicalizationProfile(name)
        state.profiles[#state.profiles+1]=name
        b.profile=name
    end
    function b:ForceCharacterUpdate(slot,flag)
        assert(slot==0)
        state.updates[#state.updates+1]=flag
    end
    g.BasicAIActions={OnGrabCorpse=function(target,user,slot)
        assert(target==b and user==e and slot==3)
        state.calls=state.calls+1
        if state.hook then return state.hook(target,user,slot) end
        return nil,"original",slot
    end}
    g:wait(.12)
    return g,e,b,state
end
check("player pickup cancels a queued projection before the carry flag and hands off a persistent ragdoll once",function()
    local g,e,b,s=grabScene()
    g:overlapBody()
    e.base.x=e.base.x+.045
    g:wait(.02)
    local a,original,slot=g.BasicAIActions.OnGrabCorpse(b,e,3)
    assert(a==nil and original=="original" and slot==3 and s.calls==1)
    assert(g.removed==1)
    g:wait(.3)
    assert(#b.launches==0 and #s.profiles==0)
    s.held=true
    g:wait(.9)
    assert(#s.profiles==1 and s.profiles[1]=="unragdoll" and s.updates[1]==true)
    assert(g.spawns==1 and b.stops==0)
    s.held=false
    g.hits={}
    g:wait(.18)
    assert(#s.profiles==1)
    g:wait(.55)
    assert(#s.profiles==2 and s.profiles[2]=="ragdoll" and s.updates[2]==false)
    assert(g.spawns==2 and #b.launches==0 and #b.pushes==0 and b.stops==0)
end)
check("refused, KO, native, reloaded and disabled pickups never force a new physics profile",function()
    for _,case in ipairs({"refused","KO","native","reload","disabled","mode1","live"}) do
        local g,e,b,s=grabScene()
        g.BasicAIActions.OnGrabCorpse(b,e,3)
        if case=="KO" then b.out=true
        elseif case=="native" then b.profile="unragdoll"
        elseif case=="reload" then g.restart()
        elseif case=="disabled" then g:cmd("toggle")
        elseif case=="mode1" then g.FedhoriaKCD.set("mort",1)
        elseif case=="live" then b.dead=false end
        s.held=case~="refused"
        g:wait(3.4)
        s.held=false
        g:wait(.7)
        assert(#s.profiles==0 and b.stops==0 and s.calls==1,case)
    end
end)
check("a confirmed linked body can be handed off without a callback and respects the native drop",function()
    local g,e,b,s=grabScene()
    local other=g:npc(5)
    instrument(other,"ragdoll")
    other.dead=true
    function b:GetParent() return s.held and e or nil end
    s.held=true
    g:wait(.55)
    assert(#s.profiles==1 and b.profile=="unragdoll" and other.requests==0)
    s.held,b.profile=false,"ragdoll"
    g:wait(.65)
    assert(#s.profiles==1 and other.requests==0 and s.updates[2]==false)
end)

-- Sparse inventory, one WUID per instance or merged stack, as returned by
-- Inventory.GetInventoryTable and ItemManager.GetItem on KCD II.
local bow,arrows="0fffb172-2183-4545-bbdb-01e04a3ff32f","ad6f0f01-aec4-44d1-982c-1210eb01b74a"
local cannon,balls="ea78735d-b371-46d4-a039-bef0ebbb088e","f10ded12-a41c-40bf-a8ae-883d4e845059"
local crossbow,bolts="7673efc2-0566-4dde-9e18-f96c7790ce2e","8460003f-637f-4713-92c9-4954037c4b9c"
local kitCounts={[bow]=1,[arrows]=20,[cannon]=1,[balls]=10,[crossbow]=1,[bolts]=20}
local function inventory()
    local g=world()
    local inv={serial=0,rows={},created=0,removed=0}
    g.player.inventory=inv
    g.ItemManager={GetItem=function(id) return inv.rows[id] end}
    function inv:GetInventoryTable()
        local result={}
        for id,row in pairs(self.rows) do result[row.index*3]=id end
        return result
    end
    function inv:GetCountOfClass(class)
        local n=0
        for _,row in pairs(self.rows) do if class==row.class then n=n+row.amount end end
        return n
    end
    function inv:add(class,n)
        self.serial=self.serial+1
        local id=handle(string.format("02%014x",self.serial))
        self.rows[id]={class=class,amount=n,index=self.serial,id=id}
        return id
    end
    function inv:CreateItem(class,health,n)
        assert(n==kitCounts[class] and health>0 and health<=1)
        if self.fail==class then return false end
        self.created=self.created+n
        if self.merge and n>1 then
            for _,row in pairs(self.rows) do
                if row.class==class then row.amount=row.amount+n return true end
            end
        end
        self:add(class,n)
        return true
    end
    function inv:DeleteItem(id,n)
        local item=assert(self.rows[id])
        assert(n>0 and n<=item.amount)
        if item.class==self.blocked then return end
        item.amount=item.amount-n
        self.removed=self.removed+n
        if item.amount==0 then self.rows[id]=nil end
    end
    return g,inv
end

check("kit is opt-in, exact and repeat-safe, even with identical personal equipment",function()
    local g,i=inventory()
    local old={}
    for class,n in pairs(kitCounts) do old[i:add(class,n)]=n end
    old[i:add("other",43)]=43
    g:wait(.6)
    assert(i.created==0 and g:cmd("retire"):find("Aucun kit"))
    assert(g:cmd("kit"):find("Kit ajoute") and g:cmd("kit"):find("deja"))
    for class,n in pairs(kitCounts) do assert(i:GetCountOfClass(class)==2*n) end
    assert(i.created==53)
    g:cmd("reset")
    g:cmd("toggle")
    assert(g:cmd("retire"):find("53 unites") and g:cmd("retire"):find("Aucun kit"))
    for id,n in pairs(old) do assert(i.rows[id].amount==n) end
    assert(i.removed==53)
end)
check("merged ammo retains the original floor and a later refill after observed spending",function()
    local g,i=inventory()
    i.merge=true
    local a,b,c=i:add(arrows,7),i:add(balls,21),i:add(bolts,11)
    g:cmd("kit")
    i.rows[a].amount,i.rows[b].amount,i.rows[c].amount=18,21,30
    g:wait(.35)
    i.rows[a].amount,i.rows[b].amount=22,26
    g:cmd("retire")
    assert(i.rows[a].amount==11 and i.rows[b].amount==26 and i.rows[c].amount==11)
    assert(i.removed==33)
end)
check("missing, transferred and replaced WUIDs are never deleted by class",function()
    local g,i=inventory()
    g:cmd("kit")
    for id,item in pairs(i.rows) do
        if item.class==arrows or item.class==bow then i.rows[id]=nil end
        if item.class==crossbow then item.class="other" end
    end
    local a,b=i:add(arrows,20),i:add(bow,1)
    g:cmd("retire")
    assert(i.rows[a].amount==20 and i.rows[b].amount==1 and i:GetCountOfClass("other")==1)
end)
check("incomplete creation rolls back only new quantities and removal can retry an equipped item",function()
    local g,i=inventory()
    i.merge,i.fail=true,balls
    local a=i:add(arrows,30)
    assert(g:cmd("kit"):find("incomplet") and i.created==22 and i.removed==22 and i.rows[a].amount==30)
    i.fail,i.blocked=nil,cannon
    g:cmd("kit")
    assert(g:cmd("retire"):find("partiel") and i:GetCountOfClass(cannon)==1)
    i.blocked=nil
    assert(g:cmd("retire"):find("1 unites") and i.rows[a].amount==30)
end)
check("unverified inventories, missing APIs and unrelated saves fail closed",function()
    local g,i=inventory()
    i:add(bow,1)
    local list=i.GetInventoryTable
    i.GetInventoryTable=function() return {} end
    assert(g:cmd("kit"):find("annule") and i.created==0)
    i.GetInventoryTable=list
    local del=i.DeleteItem
    i.DeleteItem=nil
    assert(g:cmd("kit"):find("indisponible") and i.created==0)
    i.DeleteItem=del
    g:cmd("kit")
    i.GetInventoryTable=function() return {} end
    assert(g:cmd("retire"):find("annule") and i.removed==0)
    i.GetInventoryTable=list
    g.restart()
    assert(g:cmd("retire"):find("Aucun kit") and i.removed==0)
end)

local shotSpeed=4.8 -- default x4, before assisted lift
local function projectile(g,b,kind)
    return {target=b,shooterId=g.player.id,pos=v(3,14,1),dir=v(0,4,-3),ipart=8,type=kind}
end
check("player arrows, bolts and balls have equal speed regardless of incoming velocity, after zero HP",function()
    for _,kind in ipairs({"arrow","bolt","bullet"}) do
        local g=world()
        local b=g:npc(2)
        setHealth(b,30)
        instrument(b,"alive")
        g:wait(.12)
        local h=projectile(g,b,kind)
        local scale=({arrow=1,bolt=.1,bullet=100})[kind]
        h.dir=v(0,4*scale,-3*scale)
        local result,target=g.SinglePlayer.Client:OnHit(h)
        assert(result=="chain" and target==b and g.called==1)
        h.dir.y,h.pos.y=0,0
        g:wait(.04)
        assert(#b.pushes==0 and #b.launches==0)
        b.hp=0
        g:wait(.05)
        assert(b.profile=="ragdoll" and #b.launches==0)
        g:wait(.17)
        assert(#b.launches==1 and #b.pushes==0)
        near(b.launches[1].y,shotSpeed*.8)
        near(b.launches[1].z,-shotSpeed*.6)
        assert(g:cmd("os"):find("Tir x4") and g:cmd("os"):find("direction jeu"))
    end
end)
check("a projectile ID works at x10 and duplicate callbacks cannot add a second push",function()
    local g=world()
    local b=g:npc(2)
    b.dead=true
    g.FedhoriaKCD.set("projectile",10)
    local h=projectile(g,b,"normal")
    h.projectileId=handle("0100000000000333")
    g.SinglePlayer.Client:OnHit(h)
    g:wait(.08)
    g.SinglePlayer.Client:OnHit(h)
    g:wait(.27)
    assert(#b.launches==1 and #b.pushes==0 and g:cmd("os"):find("Tir x10 | projectile"))
    near(b.launches[1].y,9.6)
end)
check("generic distant impacts require a known held item and stay directional at low force",function()
    for _,class in ipairs({bow,cannon,crossbow,"5c23394a-3300-4570-a8b7-ef1c11519047","other"}) do
        local g,i=inventory()
        g.FedhoriaKCD.set("levee",0)
        local id=i:add(class,1)
        g.player.human={GetItemInHand=function(self,slot) if slot==1 then return id end end}
        g.FedhoriaKCD.set("projectile",1)
        local b=g:npc(2)
        b.out=true
        local h=projectile(g,b,"normal")
        h.projectileId=handle("0000000000000000")
        g.SinglePlayer.Client:OnHit(h)
        g:wait(.25)
        assert(#b.pushes==0 and #b.launches==(class=="other" and 0 or 1))
        if b.launches[1] then near(b.launches[1].z,-1.2*.6) end
    end
end)
check("invalid, expired, disabled and carried shots cannot propel a body",function()
    for _,why in ipairs({"live","missing","zero","melee","other","disabled","off","carried","reloaded"}) do
        local g=world()
        local b=g:npc(2)
        b.dead=why~="live"
        local h=projectile(g,b,"arrow")
        if why=="missing" then h.pos,h.dir=nil,nil
        elseif why=="zero" then h.dir,h.pos=z,z
        elseif why=="melee" then h.type="melee"
        elseif why=="other" then h.shooterId=4
        elseif why=="disabled" then g.FedhoriaKCD.set("contact",0)
        elseif why=="off" then g.FedhoriaKCD.set("projectile",0)
        elseif why=="carried" then function b:GetParent() return g.player end end
        g.SinglePlayer.Client:OnHit(h)
        if why=="reloaded" then g.restart() end
        g:wait(.55)
        b.dead=true
        g:wait(.25)
        assert(#b.launches==0 and #b.pushes==0,why)
    end
end)

check("late DeadBody damage events preserve the original callback and deduplicate Client.OnHit",function()
    local g=world()
    local b=g:npc(2,"DeadBody")
    b.dead=true
    function b:GetVelocity() return self.launches[1] or z end
    local damageCalls=0
    g.DeadBody={Server={OnDamage=function(self,h,k)
        assert(self==b and k==3)
        damageCalls=damageCalls+1
        return nil,"original"
    end}}
    g:wait(.12)
    local h=projectile(g,b,"bolt")
    h.target=nil
    local a,r=g.DeadBody.Server.OnDamage(b,h,3)
    assert(a==nil and r=="original" and damageCalls==1)
    g:wait(.28)
    assert(#b.launches==1 and g:cmd("os"):find("OnDamage"))
    h.target=b
    g.SinglePlayer.Client:OnHit(h)
    g:wait(.08)
    assert(#b.launches==1 and g.called==1)
end)

check("two-point fallback is normalized from the captured player position and supports zero, missing and invalid directions",function()
    for _,range in ipairs({1,3,7}) do
        local g=world()
        g.FedhoriaKCD.set("levee",0)
        local b=g:npc(2)
        b.dead=true
        local origin=v(12,5,3)
        function g.player:GetWorldPos() return origin end
        function g.System.GetEntitiesInSphere() return g.entities end
        g.System.GetEntitiesInSphereByClass=nil
        local h=projectile(g,b,"bolt")
        h.dir=({[3]=z,[7]=v(0/0,0,1)})[range]
        h.pos=v(12-3*range,5+4*range,3)
        g.SinglePlayer.Client:OnHit(h)
        origin.x,h.pos.y=200,500
        g:wait(.28)
        assert(#b.launches==1 and g:cmd("os"):find("2 points"))
        near(b.launches[1].x,-shotSpeed*.6)
        near(b.launches[1].y,shotSpeed*.8)
        near(b.launches[1].z,0)
    end
end)
check("direction without point, target centre fallback, and a distinct live game rules table all work",function()
    for _,direction in ipairs({true,false}) do
        local g=world()
        g.FedhoriaKCD.set("levee",0)
        local b=g:npc(2)
        function b:GetCenterOfMassPos() return v(0,0,8) end
        g.g_gameRules={Client={OnHit=function(self,h) return nil,"native",h.target end}}
        fatalContact(g,b)
        local h=projectile(g,b,"arrow")
        h.pos=nil
        if not direction then h.dir=nil end
        local a,r,t=g.g_gameRules.Client:OnHit(h)
        assert(a==nil and r=="native" and t==b)
        g:wait(.08)
        assert(#b.launches==1)
        near(b.launches[1].z,direction and -shotSpeed*.6 or shotSpeed)
    end
end)
check("console power changes and cancellation stay independent across melee and shots",function()
    local g=world()
    g.FedhoriaKCD.set("levee",0)
    local b=g:npc(2)
    b.dead=true
    assert(g:cmd("export"):match("projectile=4$"))
    for _,amount in ipairs({-1,21,"nan"}) do g.FedhoriaKCD.set("projectile",amount) end
    assert(g:cmd("status"):find("projectile=4 "))
    g.FedhoriaKCD.set("projectile","2,5")
    assert(g:cmd("export"):find("force=5") and g:cmd("export"):find("projectile=2.5"))
    g.SinglePlayer.Client:OnHit(projectile(g,b,"arrow"))
    g:wait(.09)
    g.FedhoriaKCD.set("force",0)
    g:wait(.19)
    near(mag(b.launches[1]),3)
    g:cmd("reset")
    local other=g:npc(3)
    other.dead=true
    g.SinglePlayer.Client:OnHit(projectile(g,other,"arrow"))
    g:wait(.05)
    g.FedhoriaKCD.set("projectile",0)
    g:wait(.35)
    assert(#other.launches==0 and g:cmd("status"):find("force=5.00"))
    local w,e,body=scene(nil,nil,true)
    w:wait(.12)
    w:overlapBody()
    e.base.y=e.base.y+.055
    w:wait(.03)
    w.FedhoriaKCD.set("projectile",0)
    w:wait(.21)
    near(mag(body.launches[1]),6)
end)
local function rangedScene()
    local g,i=inventory()
    local weapon=i:add(crossbow,1)
    local stack=i:add(bolts,20)
    g.player.human={GetItemInHand=function(self,slot) if slot==1 then return weapon end end}
    local b=g:npc(2)
    function b:GetWorldPos() return v(0,10,0) end
    function g.System.GetViewCameraDir() return front end
    function g.Physics.RayWorldIntersection(from,delta,max,mask,skip,skip2,data)
        assert(skip==1 and max==1 and mask==287)
        data[1]={entity=b,pos=v(0,10,0)}
        return 1
    end
    return g,b,i.rows[stack]
end
check("OnShoot retains native results and ray output, requires a real release, and consumes at most one body",function()
    for _,reason in ipairs({"ok","rejected","other","wall","old","unrelated"}) do
        local g,b=rangedScene()
        b.dead=reason=="old"
        local other=g:npc(3)
        local calls=0
        function g.SinglePlayer:OnShoot(shooter,extra)
            assert(extra==42)
            calls=calls+1
            return reason~="rejected",nil,"native"
        end
        if reason=="wall" then g.Physics.RayWorldIntersection=function() return {{dist=1}} end end
        g:wait(.12)
        local ok,empty,last=g.SinglePlayer:OnShoot(reason=="other" and other or g.player,42)
        assert(ok==(reason~="rejected") and empty==nil and last=="native" and calls==1)
        other.dead=true
        function b:GetVelocity() return self.launches[1] or z end
        if reason~="unrelated" then b.dead=true end
        g:wait(.38)
        assert(#b.launches==(reason=="ok" and 1 or 0) and #other.launches==0,reason)
        if reason=="ok" then
            near(b.launches[1].y,shotSpeed)
            assert(g:cmd("os"):find("OnShoot estime"))
        end
    end
end)
check("a native impact beats the sight-line estimate even when shooter is missing and the position changed",function()
    local g,b=rangedScene()
    g.SinglePlayer.OnShoot=function() return true end
    g:wait(.12)
    g.SinglePlayer:OnShoot(g.player)
    local h=projectile(g,b,"normal")
    h.shooterId=nil
    b.dead=true
    g.SinglePlayer.Client:OnHit(h)
    g:wait(.28)
    assert(#b.launches==1 and g:cmd("os"):find("direction jeu"))
    near(b.launches[1].z,-shotSpeed*.6)
end)
check("ammo consumption without callbacks needs one aligned fresh fall, never a reload, old body, wall or transfer",function()
    for _,why in ipairs({"ok","noRay","old","reload","wall","noAmmo","offAxis","transfer"}) do
        local g,b,stack=rangedScene()
        b.dead=why=="old"
        if why=="wall" then g.Physics.RayWorldIntersection=function() return {{dist=1}} end end
        if why=="noRay" or why=="offAxis" then g.Physics.RayWorldIntersection=nil end
        if why=="offAxis" then function b:GetWorldPos() return v(9,10,0) end end
        g:wait(.12)
        stack.amount=why=="noAmmo" and 20 or (why=="transfer" and 15 or 19)
        g:wait(.09)
        b.dead=why~="reload"
        g:wait(.29)
        local expected=why=="ok" or why=="noRay"
        assert(#b.launches==(expected and 1 or 0),why.." "..table.concat(g.messages," "))
        if expected then
            near(b.launches[1].y,shotSpeed)
            assert(g:cmd("os"):find("munition estimee"))
        end
    end
end)
check("when physics ignores the first launch, the retry preserves the direction and fixed magnitude",function()
    local g=world()
    g.FedhoriaKCD.set("levee",0)
    local b=g:npc(2)
    fatalContact(g,b,150)
    local first
    function b:SetVelocityEx(vel,angular)
        assert(not first and mag(angular)==0)
        first=vel
    end
    function b:SetVelocity(vel)
        self.launches[#self.launches+1]=vel
        self.velocity=vel
    end
    g.SinglePlayer.Client:OnHit(projectile(g,b,"bullet"))
    g:wait(.65)
    local retry=b.launches[1]
    assert(#b.launches==1 and first)
    near(mag(first),shotSpeed)
    near(mag(retry),shotSpeed)
    near(retry.y,shotSpeed*.8)
    near(retry.z,-shotSpeed*.6)
end)
check("a delayed direction replaces a pending sight-line estimate without stacking launches",function()
    local g,b=rangedScene()
    g.SinglePlayer.OnShoot=function() return true end
    g:wait(.12)
    assert(g:cmd("tir"):find("Aucun tir detecte"))
    g.SinglePlayer:OnShoot(g.player)
    b.dead=true
    function b:GetVelocity() return self.launches[1] or z end
    g:wait(.16)
    assert(g:cmd("tir"):find("OnShoot estime") and #b.launches==0)
    g.SinglePlayer.Client:OnHit(projectile(g,b,"bolt"))
    g:wait(.18)
    assert(#b.launches==1 and g:cmd("tir"):find("direction jeu"))
    near(b.launches[1].z,-shotSpeed*.6)
end)
check("a different shooter or a melee hit cancels a stale fallback for the same target",function()
    for _,other in ipairs({true,false}) do
        local g,b=rangedScene()
        g.SinglePlayer.OnShoot=function() return true end
        g:wait(.12)
        g.SinglePlayer:OnShoot(g.player)
        local h=projectile(g,b,other and "arrow" or "melee")
        if other then h.shooterId=8 end
        b.dead=true
        g.SinglePlayer.Client:OnHit(h)
        g:wait(.55)
        assert(#b.launches==0)
    end
end)

local function firstGrabScene()
    local g,e,b,s=grabScene()
    b.dead,b.profile=false,"alive"
    setHealth(b,20)
    g:wait(.16)
    b.hp,b.dead=0,true
    g.SinglePlayer.Client:OnHit({target=b})
    g:wait(.50)
    assert(#s.profiles==1 and b.profile=="ragdoll" and b.stops==1)
    return g,e,b,s
end

check("the first native grab sees the released pose, the second is left entirely to the game",function()
    local g,e,b,s=firstGrabScene()
    s.hook=function(target,user,n)
        s.sample=target.profile
        s.held=true
        return nil,"native",n
    end
    local a,r,n=g.BasicAIActions.OnGrabCorpse(b,e,3)
    assert(a==nil and r=="native" and n==3 and s.sample=="unragdoll")
    g:wait(.35)
    assert(#s.profiles==2 and s.updates[1] and s.updates[2])
    s.held=false
    g:wait(.6)
    assert(b.profile=="ragdoll" and #s.profiles==3 and s.updates[3]==false)
    g.BasicAIActions.OnGrabCorpse(b,e,3)
    g:wait(.4)
    s.held=false
    g:wait(.6)
    assert(s.sample=="ragdoll" and #s.profiles==3 and #s.updates==3 and s.calls==2)
    assert(#b.launches+#b.pushes==0)
end)

check("first-grab rejection and a silent cancellation restore the corpse and preserve a retry",function()
    for _,mode in ipairs({"false","timeout","toggle","guard"}) do
        local g,e,b,s=firstGrabScene()
        if mode=="guard" then
            function e.actor:CanGrabCorpse(id) return id==b.id and b.profile=="ragdoll" end
        end
        s.hook=function(target)
            s.sample=target.profile
            if mode=="false" then return false,"denied" end
        end
        local ok,reason=g.BasicAIActions.OnGrabCorpse(b,e,3)
        if mode=="false" then assert(ok==false and reason=="denied" and b.profile=="ragdoll") end
        if mode=="guard" then assert(s.sample=="ragdoll") end
        if mode=="toggle" then g:cmd("toggle") end
        g:wait(3.4)
        assert(b.profile=="ragdoll" and #s.profiles==3 and s.updates[#s.updates]==false,mode)
        if mode=="toggle" then g:cmd("toggle") end
        e.actor.CanGrabCorpse=nil
        s.hook=nil
        g.BasicAIActions.OnGrabCorpse(b,e,3)
        assert(b.profile=="unragdoll" and s.calls==2)
    end
end)

check("the first pickup retries a silent profile rejection only once and respects native drop physics",function()
    local g,e,b,s=firstGrabScene()
    local original=b.actor.SetPhysicalizationProfile
    local attempts=0
    function b.actor:SetPhysicalizationProfile(name)
        attempts=attempts+1
        if attempts>1 then original(self,name) end
    end
    g.BasicAIActions.OnGrabCorpse(b,e,3)
    assert(attempts==1 and b.profile=="ragdoll")
    s.held=true
    g:wait(1.2)
    assert(attempts==2 and b.profile=="unragdoll")
    s.held,b.profile=false,"ragdoll"
    g:wait(.8)
    assert(attempts==2 and s.updates[#s.updates]==false)
end)

check("pre-grab changes require this session's direct fall, a free dead actor and an eligible grab",function()
    for _,mode in ipairs({"reload","KO","attached","alive","denied","disabled","mode1"}) do
        local g,e,b,s=firstGrabScene()
        if mode=="reload" then g.restart()
        elseif mode=="KO" then b.out=true
        elseif mode=="attached" then function b:GetParent() return {id=300} end
        elseif mode=="alive" then b.dead=false
        elseif mode=="denied" then function e.actor:CanGrabCorpse() return false end
        elseif mode=="disabled" then g:cmd("toggle")
        elseif mode=="mode1" then g.FedhoriaKCD.set("mort",1) end
        g.BasicAIActions.OnGrabCorpse(b,e,3)
        assert(#s.profiles==1 and #s.updates==0 and s.calls==1,mode)
    end
end)

check("whole-body shots prefer translation with zero spin and never pile impulses on a moving rig",function()
    local g=world()
    local b=g:npc(2)
    b.dead=true
    local launches=0
    function b:SetVelocityEx(vel,angular)
        assert(mag(angular)==0)
        near(vel.y,shotSpeed)
        self.velocity=vel
        launches=launches+1
        for _,point in pairs(self.p) do point.y=point.y+.25 end
    end
    local hits=0
    function b:AddImpulse() hits=hits+1 end
    local h=projectile(g,b,"arrow")
    h.dir=front
    g.SinglePlayer.Client:OnHit(h)
    g:wait(.75)
    assert(launches==1 and #b.launches==0 and hits==0 and g:cmd("tir"):find("corps entier"))
end)
check("chest-only movement sends one bounded correction to the stationary pelvis and legs",function()
    local g=world()
    g.FedhoriaKCD.set("levee",0)
    local b=g:npc(2)
    b.dead=true
    function b:SetVelocityEx(vel)
        self.velocity=vel
        for _,bone in ipairs({"chest","Lshoulder","Rshoulder"}) do self.p[bone].y=self.p[bone].y+.3 end
    end
    local parts={}
    function b:AddImpulse(part,point,dir,n)
        parts[part]=(parts[part] or 0)+1
        assert(mag(point)==0 and dir.y==1 and n>0 and n<=35)
    end
    local h=projectile(g,b,"bolt")
    h.dir,h.ipart=front,1
    g.SinglePlayer.Client:OnHit(h)
    g:wait(.75)
    assert(not parts[1] and not parts[8] and not parts[15])
    for _,i in ipairs({0,4,5,11,12}) do assert(parts[i]==1,i) end
    assert(#b.launches==0 and g:cmd("tir"):find("repartition 5 zones"))
end)
check("a missing global binding spreads a single bounded shot budget across the rig",function()
    local g=world()
    g.FedhoriaKCD.set("levee",0)
    local b=g:npc(2)
    b.dead=true
    b.SetVelocity=nil
    local total,parts=0,{}
    function b:AddImpulse(part,point,dir,n)
        total=total+n
        parts[part]=(parts[part] or 0)+1
        assert(part>=0 and mag(point)==0 and n>0 and n<=35)
    end
    g.SinglePlayer.Client:OnHit(projectile(g,b,"bullet"))
    g:wait(.75)
    assert(total>0 and total<=80*shotSpeed)
    for _,i in ipairs({0,1,4,5,8,11,12,15}) do assert(parts[i]==1,i) end
end)
check("an interrupted native reaction also releases the first pose while an already-native ragdoll is untouched",function()
    for _,native in ipairs({true,false}) do
        local g,e,b,s=grabScene()
        b.dead,b.profile=false,"alive"
        setHealth(b,20)
        g:wait(.15)
        b.hitDeathReactions={EndCurrentReaction=function() b.profile="ragdoll" end}
        b.hp,b.dead=0,true
        if native then b.profile="ragdoll" end
        g:wait(.38)
        g.BasicAIActions.OnGrabCorpse(b,e,3)
        assert(b.profile==(native and "ragdoll" or "unragdoll"))
    end
end)

check("lift defaults to 3, accepts fractions, rejects invalid levels and resets",function()
    local g=world()
    local original=g:cmd("export")
    assert(original:match("levee=3 levee_poing=3 levee_projectile=0 projectile=4$"))
    g:cmd("params")
    assert(table.concat(g.messages," "):find("levee=3 [0..3]",1,true))
    g.FedhoriaKCD.set("levee","1,25")
    assert(g:cmd("status"):find("levee=1.25"))
    for _,bad in ipairs({-1,"nan",math.huge,3.01}) do g.FedhoriaKCD.set("levee",bad) end
    assert(g:cmd("export"):find("levee=1.25"))
    g:cmd("reset")
    assert(g:cmd("export")==original)
end)

check("shallow cuts retain full lift and preserve horizontal impulse at all gains",function()
    for _,gain in ipairs({.5,2,5,9,10}) do
        for _,sign in ipairs({1,-1}) do
            local g,e,b=scene()
            g.FedhoriaKCD.set("force",gain)
            g.FedhoriaKCD.set("levee",1.25)
            b.velocity=v(.4,-.2,-.3)
            fatalContact(g,b,gain==10 and 150 or 0)
            local p=g.proxy
            e.base.x,e.base.z=e.base.x+.04*math.sqrt(.99)*sign,e.base.z-.004
            g:overlapBody()
            g:wait(.02)
            g.FedhoriaKCD.set("levee",0)
            if gain==10 then g:wait(.17) end
            assert(g.proxy==p and #b.launches==1)
            local vel=b.launches[1]
            if gain<=2 then
                near(vel.x,.4) near(vel.y,-.2) near(vel.z,1.25)
            else
                local speed=6*(gain-2)/8
                near(vel.x,speed*math.sqrt(.99)*sign) near(vel.y,0) near(vel.z,1.25)
            end
            if gain<10 then
                assert(#b.pushes==1)
                near(b.pushes[1].dir.x,sign) near(b.pushes[1].dir.z,0)
            end
            assert(g:cmd("os"):find("levee 1.25 m/s",1,true))
        end
    end
end)

check("both fists lift once per contact and changing lift cannot re-arm an overlap",function()
    for _,side in ipairs({"Right","Left"}) do
        local g,e,b,pose=bareHands()
        local key=side.."HandMiddle1"
        function b:GetVelocity() return self.launches[1] or z end
        fatalContact(g,b)
        g.FedhoriaKCD.set("levee_poing",1)
        pose[key].x=pose[key].x+.04
        g:overlapBody(0,14,pose[key])
        g:wait(.04)
        local u=assert(b.launches[1])
        near(u.x,2.25) near(u.z,1)
        g.FedhoriaKCD.set("levee_poing",3)
        g:wait(.64)
        pose[key].x=pose[key].x+.04
        g:wait(.03)
        assert(g.spawns==2 and #b.launches==1 and #b.pushes==1)
    end
end)

check("x10 impulse fallback keeps the original horizontal component when lifted",function()
    local g,e,b=scene(nil,nil,true)
    b.SetVelocity=nil
    local actual
    function b:AddImpulse(part,point,dir,n)
        actual=v(dir.x*n,dir.y*n,dir.z*n)
    end
    g.FedhoriaKCD.set("levee",1.5)
    fatalContact(g,b)
    e.base.y=e.base.y+.04
    g:overlapBody()
    g:wait(.23)
    near(actual.x,0) near(actual.y,240) near(actual.z,60)
end)

check("lift applies to shots and excludes movable objects, live actors and disabled contacts",function()
    local g=world()
    local b=g:npc(2)
    fatalContact(g,b)
    g.FedhoriaKCD.set("levee_projectile",3)
    g.SinglePlayer.Client:OnHit(projectile(g,b,"arrow"))
    g:wait(.08)
    near(b.launches[1].y,shotSpeed*.8)
    near(b.launches[1].z,-shotSpeed*.6+(3+shotSpeed*.6)*7/27)
    for _,why in ipairs({"force","contact","live","crate"}) do
        local w,e,body=scene()
        w.FedhoriaKCD.set("levee",2)
        if why=="live" then body.dead,body.profile=false,"alive"
        elseif why=="crate" then
            body.class,body.actor,body.human="BasicEntity",nil,nil
            function body:GetMass() return 2 end
            function body:AddImpulse(part,point,dir,n) table.insert(self.pushes,dir) end
            w:cmd("tout")
        else w.FedhoriaKCD.set(why,0) end
        w:wait(.12)
        e.base.x=e.base.x+.04
        w:overlapBody()
        w:wait(.3)
        assert(#body.launches==0 and #body.pushes==(why=="crate" and 1 or 0),why)
        if why=="crate" then near(body.pushes[1].z,0) end
    end
end)
check("a fatal head cut uses the incoming pass after a reversal, delayed HP change and loss of the blade",function()
    for _,lift in ipairs({0,3}) do
        local g,e,b=scene()
        g:cmd("reset")
        g.FedhoriaKCD.set("levee",lift)
        b.dead,b.profile=false,"alive"
        setHealth(b,20)
        e.base=v(-.15,0,1.66)
        b.p.head=v(-.06,.39,1.66)
        g:wait(.12)
        e.base.x=.02
        g:wait(.016)
        e.base.x=-.01
        g:wait(.016)
        local hit={target=b,type="melee",shooterId=e.id,hitPos=b.p.head,ipart=3}
        g.SinglePlayer.Client:OnHit(hit)
        hit.hitPos.x=10
        e.item=nil
        g:wait(.065)
        assert(#b.launches==0)
        b.hp=0
        g:wait(.144)
        assert(b.profile=="ragdoll" and #b.launches==0)
        g:wait(.07)
        assert(#b.launches==1,table.concat(g.messages," "))
        near(b.launches[1].x,2.25)
        near(b.launches[1].z,lift)
        b.velocity=b.launches[1]
        g:wait(.5)
        assert(#b.launches==1 and g:cmd("status"):find("poussees=1"))
    end
end)

check("fast head sweep consumes the output-buffer form of RayWorldIntersection",function()
    local g,e,b,obj=scene()
    g:cmd("reset")
    e.base.z=1.6
    g:wait(.12)
    function g.Physics.RayWorldIntersection(a,d,n,mask,owner,skip,out)
        if a.y>.8 and owner==e.id and skip==obj.id then
            out[1]={entityId=b.id,dist=.05,partid=3}
            return 1
        end
        return 0
    end
    e.base.x=e.base.x+.15
    g:wait(.02)
    assert(#b.launches==1 and b.pushes[1].part==3 and g:cmd("os"):find("trajet"))
    near(b.launches[1].x,2.25)
    near(b.launches[1].z,0)
end)

check("a head joint missing from the bone list can use the actor's actual head position",function()
    local g,e,b=scene()
    g:cmd("reset")
    local original=b.GetBoneNameFromTable
    function b:GetBoneNameFromTable(i)
        if i==3 then return "unknown" end
        return original(self,i)
    end
    b.p.head=v(0,.39,1.65)
    e.base.z=1.65
    fatalContact(g,b)
    e.base.x=.08
    g:wait(.02)
    assert(#b.launches==1 and g:cmd("os"):find("squelette"))
end)

check("default thrust and horizontal cut lift, steep and vertical downward strikes keep their direction",function()
    for _,move in ipairs({v(0,.04,0),v(-.04,0,0),v(.024,0,-.032),v(0,0,-.04)}) do
        local g,e,b=scene()
        g:cmd("reset")
        fatalContact(g,b)
        g:overlapBody(5,3)
        e.base=v(e.base.x+move.x,e.base.y+move.y,e.base.z+move.z)
        g:wait(.02)
        local u=assert(b.launches[1])
        near(u.x,2.25*move.x/.04)
        near(u.y,2.25*move.y/.04)
        near(u.z,move.z<0 and 2.25*move.z/.04 or 3)
        b.velocity=u
        g:wait(.5)
        assert(#b.launches==1)
        near(b.pushes[1].dir.z,move.z/.04)
    end
end)

check("falling or sliding sideways cannot mask a rejected melee push, including x10 without lift",function()
    for _,gain in ipairs({5,10}) do
        for _,lift in ipairs({0,3}) do
            local g,e,b=scene()
            g.FedhoriaKCD.set("force",gain)
            g.FedhoriaKCD.set("levee",lift)
            local p=v(0,0,1)
            function b:GetCenterOfMassPos() return p end
            function b:SetVelocityEx(vel,spin)
                self.launches[#self.launches+1]=vel
                self.velocity=vel
            end
            fatalContact(g,b,gain==10 and 150 or 0)
            g:overlapBody()
            e.base.x=e.base.x+.04
            g:wait(gain==10 and .2 or .04)
            assert(#b.launches==1)
            p.z,p.y=.4,.45
            b.velocity=v(0,3,-4)
            g:wait(.6)
            assert(#b.launches==2 and #b.pushes==(gain==10 and 0 or 1))
            near(b.velocity.x,gain==10 and 6 or 2.25)
            near(b.velocity.z,lift==0 and -4 or lift)
        end
    end
end)

check("a head shot or cut retries only the missing component and measures the peak before landing",function()
    for _,shot in ipairs({false,true}) do
        for _,miss in ipairs({"XY","Z"}) do
            local g,e,b=scene()
            g:cmd("reset")
            local p=v(0,0,1)
            function b:GetCenterOfMassPos() return p end
            local function first(self,vel)
                if miss=="XY" then self.velocity=v(0,0,1.4) p.z=1.18
                else self.velocity=v(.3,1.2,-2) p.y=.17 end
            end
            local function retry(self,vel)
                self.launches[#self.launches+1]=vel
                self.velocity=vel
                p.y,p.z=.44,1.37
            end
            b.SetVelocity=shot and retry or first
            b.SetVelocityEx=shot and first or retry
            fatalContact(g,b)
            if shot then
                g.FedhoriaKCD.set("levee_projectile",3)
                local h=projectile(g,b,"arrow")
                h.dir,h.pos,h.ipart=front,b.p.head,3
                g.SinglePlayer.Client:OnHit(h)
            else
                g:overlapBody(5,3)
                e.base.y=e.base.y+.04
            end
            g:wait(.55)
            assert(#b.launches==1,table.concat(g.messages," "))
            if miss=="XY" then
                near(b.velocity.y,shot and shotSpeed or 2.25)
                near(b.velocity.z,1.4)
            else
                near(b.velocity.x,.3) near(b.velocity.y,1.2) near(b.velocity.z,3)
            end
            p.z=.2
            g:wait(1)
            assert(#b.launches==1 and table.concat(g.messages," "):find("Relais projection "..miss))
            assert(g:cmd("os"):find("avance 0.44 m | pic +0.37 m",1,true))
        end
    end
end)

check("delayed bow impulse waits for physics and retains the headshot direction",function()
    local g=world()
    local b=g:npc(2)
    b.dead=true
    instrument(b,"alive")
    local h=projectile(g,b,"arrow")
    h.pos,h.ipart=b.p.head,3
    g.SinglePlayer.Client:OnHit(h)
    g:wait(.25)
    assert(#b.launches==0)
    b.profile="ragdoll"
    g:wait(.05)
    assert(#b.launches==1)
    near(b.launches[1].y,shotSpeed*.8)
    near(b.launches[1].z,-shotSpeed*.6)
end)

check("a cached fatal push is cancelled if the target is picked up before 150 ms",function()
    local g,e,b=scene()
    g:cmd("reset")
    b.dead,b.profile=false,"alive"
    setHealth(b,20)
    g:wait(.12)
    e.base.x=e.base.x+.06
    g:wait(.016)
    b.hp=0
    g.SinglePlayer.Client:OnHit({target=b,shooterId=e.id,pos=v(-.05,.39,.2),ipart=3})
    g:wait(.06)
    function b:GetParent() return e end
    g:wait(.5)
    assert(#b.launches==0)
end)

check("head-height bow sight line survives the fall when the feet are off axis, without crossing walls",function()
    for _,mode in ipairs({"head","wall","off","ambiguous"}) do
        local g,b=rangedScene()
        g.player.actor={GetHeadPos=function() return v(0,0,1.7) end}
        b.p.head=v(mode=="off" and 1.6 or 0,10,1.7)
        g.SinglePlayer.OnShoot=function() return true end
        g.Physics.RayWorldIntersection=nil
        if mode=="wall" then g.Physics.RayWorldIntersection=function() return {{dist=7}} end end
        local other
        if mode=="ambiguous" then
            other=g:npc(3)
            function other:GetWorldPos() return v(0,14,0) end
            other.p.head=v(0,14,1.7)
        end
        g:wait(.12)
        g.SinglePlayer:OnShoot(g.player)
        b.dead=true
        if other then other.dead=true end
        g:wait(.05)
        b.p.head.z=.2
        g:wait(.22)
        assert(#b.launches==(mode=="head" and 1 or 0),mode.." "..table.concat(g.messages," "))
        if mode=="head" then near(b.launches[1].y,shotSpeed) near(b.launches[1].z,0) end
        if other then assert(#other.launches==0) end
    end
end)

check("bow with only SetVelocity retries a silent rejection despite gravity with lift disabled",function()
    local g=world()
    local b=g:npc(2)
    b.dead=true
    g.FedhoriaKCD.set("levee",0)
    local p=v(0,10,1.2)
    function b:GetCenterOfMassPos() return p end
    function b:SetVelocity(vel)
        self.launches[#self.launches+1]=vel
        if #self.launches==1 then
            p.z=.8
            self.velocity=v(0,0,-3)
        else
            self.velocity=vel
            p.y=10.4
        end
    end
    local h=projectile(g,b,"arrow")
    h.ipart,h.pos=3,b.p.head
    g.SinglePlayer.Client:OnHit(h)
    g:wait(1.7)
    assert(#b.launches==2)
    near(b.velocity.y,shotSpeed*.8)
    near(b.velocity.z,-3)
    assert(g:cmd("tir"):find("Tir x4") and g:cmd("tir"):find("Deplacement horizontal 0.40 m",1,true))
end)

-- Isolate a measured contact from the optional skeleton fallback.
local function swingScene(force)
    local g,e,b,obj=scene()
    g.FedhoriaKCD.set("force",force)
    b.GetBoneNameFromTable,b.actor.GetHeadPos=nil,nil
    e.base.z=1.5
    return g,e,b,obj
end

check("one or two frames of recoil cannot reverse a surface hit at any melee gain",function()
    for _,gain in ipairs({1,5,10}) do
        for _,bounce in ipairs({.001,.012,.024}) do
            local g,e,b=swingScene(gain)
            g:wait(.12)
            for i=1,3 do
                e.base.x=e.base.x-.06
                g:wait(.016)
            end
            if bounce==.024 then
                e.base.x=e.base.x+.012
                g:wait(.016)
            end
            e.base.x=e.base.x+bounce
            g:overlapBody(11,14)
            g:wait(gain==10 and .19 or .02)
            if gain<10 then
                local push=assert(b.pushes[1])
                assert(push.part==14 and push.dir.x<-.99)
                near(push.pos.x,e.base.x)
            end
            if gain>2 then near(b.launches[1].x,gain==10 and -6 or -2.25) end
        end
    end
end)

check("a last sideways jitter is averaged and a deliberate reverse swing wins",function()
    for _,mode in ipairs({"jitter","reverse","pause","swap","teleport"}) do
        local g,e,b=swingScene(5)
        g:wait(.12)
        for i=1,4 do e.base.x=e.base.x-.05 g:wait(.016) end
        if mode=="reverse" then
            for i=1,2 do e.base.x=e.base.x+.035 g:wait(.016) end
        elseif mode=="pause" then g:wait(.08)
        elseif mode=="swap" then e.item="another" g:wait(.05)
        elseif mode=="teleport" then e.base.x=.7 g:wait(.016) end
        if mode=="jitter" then e.base.y=e.base.y+.012 else e.base.x=e.base.x+.014 end
        g:overlapBody(11,8)
        g:wait(.02)
        local d=assert(b.pushes[1],mode).dir
        if mode=="jitter" then assert(d.x<-.99 and d.y>0 and d.y<.12)
        else near(d.x,1) end
    end
end)

check("a rotating two metre polearm retains the striking end's direction through rebound",function()
    local g,e,b,obj=swingScene(5)
    function obj:GetLocalBBox() return v(-.045,-.045,-.12),v(.045,.045,2) end
    local function rotate(angle)
        e.axis=v(math.sin(angle),math.cos(angle),0)
        e.base=v(-e.axis.x,1-e.axis.y,1.5)
    end
    rotate(0)
    local other=g:npc(4)
    other.dead=true
    other.GetBoneNameFromTable,other.actor.GetHeadPos=nil,nil
    g:wait(.12)
    for i=1,3 do rotate(-i*.06) g:wait(.016) end
    local tip=#g.proxy.slots
    assert(tip>=25)
    rotate(-.17)
    g.hits={{collider=b,partid0=tip,partid1=5},{collider=other,partid0=0,partid1=6}}
    g:wait(.02)
    local a,d=b.launches[1],other.launches[1]
    assert(a.x< -2.2 and d.x>2.2)
    near(a.x,-d.x)
    near(a.y,-d.y)
    assert(b.pushes[1].part==5 and other.pushes[1].part==6)
end)

check("the reported hit point wins over a faster opposite end on the same target",function()
    local g,e,b=swingScene(5)
    g:wait(.12)
    e.axis=v(.15,math.sqrt(1-.15^2),0)
    e.base.x=e.base.x-.09
    local tip=v(e.base.x+.805*e.axis.x,.805*e.axis.y,1.5)
    g.SinglePlayer.Client:OnHit({target=b,shooterId=e.id,type="melee",pos=tip})
    g.hits={{collider=b,partid0=0,partid1=20},{collider=b,partid0=11,partid1=7}}
    g:wait(.02)
    assert(#b.pushes==1 and b.pushes[1].part==7 and b.pushes[1].dir.x>.9)
    near(b.pushes[1].pos.x,tip.x)
end)

check("simultaneously moving hands cannot lend their trajectory to the fist making contact",function()
    for _,side in ipairs({"Right","Left"}) do
        local g,e,b,pose=bareHands()
        local punch=pose[side.."HandMiddle1"]
        local guard=pose[(side=="Right" and "Left" or "Right").."HandMiddle1"]
        g:wait(.12)
        for i=1,3 do
            punch.y=punch.y+.025
            guard.y=guard.y-.04
            g:wait(.016)
        end
        punch.y=punch.y-.009
        guard.y=guard.y-.02
        g:overlapBody(0,14,punch)
        g:wait(.02)
        assert(#b.pushes==1 and #b.launches==1)
        near(b.pushes[1].pos.y,punch.y)
        near(b.launches[1].y,2.25)
        near(b.launches[1].z,0)
    end
end)

check("lift blends smoothly by angle and preserves the horizontal impulse through delayed launches",function()
    for _,gain in ipairs({1,5,10}) do
        for _,slope in ipairs({.2,.5,.8,1}) do
            local g,e,b=swingScene(gain)
            g.FedhoriaKCD.set("levee",3)
            fatalContact(g,b,gain==10 and 150 or 0)
            local x=math.sqrt(1-slope*slope)
            e.base.x,e.base.z=e.base.x+.04*x,e.base.z-.04*slope
            g:overlapBody(11,14)
            g:wait(.02)
            g.FedhoriaKCD.set("levee",0)
            if gain==10 then g:wait(.17) end
            local fraction=slope==.2 and 1 or slope==.5 and .5 or 0
            if gain<10 then
                local hit=assert(b.pushes[1])
                local strength=gain==1 and 6.25 or 12
                near(hit.n*hit.dir.x,strength*x)
                near(hit.n*hit.dir.z,-strength*slope*(1-fraction))
            end
            if gain==1 and fraction==0 then
                assert(#b.launches==0)
            else
                local launch=assert(b.launches[1])
                local speed=gain==1 and 0 or gain==5 and 2.25 or 6
                near(launch.x,speed*x)
                near(launch.z,3*fraction-speed*slope*(1-fraction))
                if fraction==.5 then assert(g:cmd("os"):find("levee 50%",1,true)) end
            end
        end
    end
end)

check("the blended direction drives lift even when the last frame moves upward",function()
    local g,e,b=swingScene(5)
    g.FedhoriaKCD.set("levee",3)
    fatalContact(g,b)
    for i=1,3 do e.base.z=e.base.z-.06 g:wait(.016) end
    e.base.z=e.base.z+.01
    g:overlapBody(11,14)
    g:wait(.02)
    near(b.launches[1].z,-2.25)
    near(b.pushes[1].dir.z,-1)
    assert(g:cmd("os"):find("levee 0%",1,true))
end)

check("downward shots respect the same blend for native and two-point directions",function()
    for _,mode in ipairs({"arrow","bolt","bullet","estimate"}) do
        local g=world()
        local b=g:npc(2)
        fatalContact(g,b)
        g.FedhoriaKCD.set("levee_projectile",3)
        local h=projectile(g,b,mode=="estimate" and "arrow" or mode)
        h.dir,h.pos=v(0,0,-10),v(0,0,-5)
        if mode=="estimate" then h.dir,h.pos=nil,v(0,0,-5) end
        g.SinglePlayer.Client:OnHit(h)
        g:wait(.08)
        near(b.launches[1].z,-shotSpeed)
        assert(g:cmd("tir"):find("levee 0%",1,true))
    end
end)

check("saved bodies require physical contact and rising hits never launch them upward",function()
    for _,force in ipairs({1,5,10}) do
        for _,saved in ipairs({true,false}) do
            local g,e,b=scene()
            g:cmd("reset")
            g.FedhoriaKCD.set("force",force)
            if saved then b.actor,b.class=nil,"DeadBody" end
            g:wait(.12)
            e.base.x=e.base.x+.045
            g:wait(.032)
            assert(#b.launches==0 and #b.pushes==0)
            g:overlapBody(5,3)
            e.base.x,e.base.z=e.base.x+.03,e.base.z+.03
            g:wait(.21)
            if force<10 then
                local hit=assert(b.pushes[1])
                assert(hit.n*hit.dir.z<=1.50001 and hit.dir.x>0)
            end
            if force>2 then
                local u=assert(b.launches[1])
                assert(u.x>0 and u.z==0)
            else assert(#b.launches==0) end
            assert(g:cmd("os"):find("au sol"))
        end
    end
end)

check("only the lethal blow gets lift, even on a second real contact with the same body",function()
    local g,e,b=scene()
    g:cmd("reset")
    function b:GetVelocity() return self.launches[#self.launches] or z end
    fatalContact(g,b,150)
    g:overlapBody()
    e.base.x=e.base.x+.04
    g:wait(.22)
    near(b.launches[1].z,3)
    g.hits={}
    g:wait(.6)
    e.base.x=e.base.x-.04
    g:wait(.03)
    assert(#b.launches==1)
    g:overlapBody()
    e.base.x=e.base.x-.04
    g:wait(.03)
    assert(#b.launches==2)
    near(b.launches[2].x,-2.25)
    near(b.launches[2].z,0)
end)

check("delai uses integer milliseconds, validates limits, exports and resets",function()
    local g=world()
    assert(g:cmd("export"):find("delai=150 "))
    g:cmd("params")
    assert(table.concat(g.messages," "):find("delai=150 [0..500]",1,true))
    g.FedhoriaKCD.set("delai",35)
    for _,bad in ipairs({-1,501,2.5,"non"}) do g.FedhoriaKCD.set("delai",bad) end
    assert(g:cmd("status"):find("delai=35 "))
    assert(g:cmd("reset"):find("delai=150 "))
end)

check("first lethal translation respects delay down to zero and captures it at death",function()
    for _,delay in ipairs({0,35,150,500}) do
        for _,mode in ipairs({1,5,10,"bow"}) do
            local g,e,b=scene()
            g:cmd("reset")
            if mode~="bow" then g.FedhoriaKCD.set("force",mode) end
            local first
            function b:SetVelocity(u)
                first=first or g.time
                self.velocity=u
                self.launches[#self.launches+1]=u
            end
            fatalContact(g,b,delay)
            local start=g.time
            if mode=="bow" then
                local h=projectile(g,b,"arrow")
                h.dir=front
                g.SinglePlayer.Client:OnHit(h)
            else
                g:overlapBody()
                e.base.x=e.base.x+.04
            end
            g:wait(.02)
            g.FedhoriaKCD.set("delai",100)
            g:wait(.75)
            local due=start+delay/1000
            assert(first and first>=due and first<=due+.033,tostring(mode).." "..delay.." "..tostring(first))
            assert(#b.launches==1)
            near(b.velocity.z,mode=="bow" and 0 or 3)
        end
    end
end)

check("a long-delay launch cannot fire during pickup or after disabling contacts",function()
    for _,cancel in ipairs({"carry","off","linked","live"}) do
        local g,e,b=scene()
        g:cmd("reset")
        fatalContact(g,b,500)
        g:overlapBody()
        e.base.x=e.base.x+.04
        g:wait(.35)
        if cancel=="carry" then e.actor={IsCarryingCorpse=function() return true end}
        elseif cancel=="off" then g.FedhoriaKCD.set("contact",0)
        elseif cancel=="linked" then function b:GetParent() return e end
        else b.dead,b.profile=false,"alive" end
        g:wait(.4)
        assert(#b.launches==0,cancel)
    end
end)

local function distantBow(distance)
    local g,inv=inventory()
    local weapon=inv:add(bow,1)
    local ammo=inv:add(arrows,20)
    g.player.human={GetItemInHand=function(self,slot) if slot==0 then return weapon end end}
    local origin=v(0,0,1.7)
    g.player.actor={GetHeadPos=function() return origin end}
    local b=g:npc(2)
    local point=v(0,distance,1.7)
    function b:GetWorldPos() return point end
    function b:GetVelocity() return self.launches[#self.launches] or z end
    function g.System.GetViewCameraDir() return front end
    function g.System.GetEntitiesInSphereByClass(center,radius,class)
        if radius==30 or class~="NPC" then return {} end
        return {b}
    end
    function g.Physics.RayWorldIntersection(from,delta,n,mask,owner,skip,data)
        assert(delta.y>=distance)
        data[1]={entity=b,pos=point}
        return 1
    end
    g.SinglePlayer.OnShoot=function() return true end
    g:wait(.12)
    return g,b,origin,point,inv.rows[ammo]
end

check("distant bow shots track live targets outside 30 m through long flights and player movement",function()
    for _,mode in ipairs({"ray","noRay","ammo","drop","expired","wall","other","miss","old"}) do
        local g,b,origin,point,stack=distantBow(145)
        if mode=="noRay" or mode=="drop" then g.Physics.RayWorldIntersection=nil end
        if mode=="wall" then g.Physics.RayWorldIntersection=function() return {{dist=48}} end end
        if mode=="old" then b.dead=true end
        if mode=="drop" then point.z=-1.8 end
        if mode=="miss" then point.x=8 g.Physics.RayWorldIntersection=nil end
        if mode=="ammo" then stack.amount=19 else g.SinglePlayer:OnShoot(g.player) end
        g:wait(.2)
        origin.x=30
        g:wait(mode=="expired" and 5.2 or 3.2)
        assert(#b.launches==0,mode)
        if mode=="other" then
            g.SinglePlayer.Client:OnHit({target=b,shooterId=9,type="arrow",pos=point})
        end
        b.dead=true
        g:wait(.55)
        local expected=mode=="ray" or mode=="noRay" or mode=="ammo" or mode=="drop"
        assert(#b.launches==(expected and 1 or 0),mode.." "..table.concat(g.messages," "))
        if expected then
            near(b.launches[1].x,0)
            assert(b.launches[1].y>4.79 and b.launches[1].z<=0)
        end
    end
end)

check("long-range OnHit uses projectile velocity or release-to-impact if the callback vector fails",function()
    for _,mode in ipairs({"entity","table","reverse","side","zero","native"}) do
        local g,b,origin,point=distantBow(130)
        g.SinglePlayer:OnShoot(g.player)
        g:wait(2.4)
        origin.x=40
        local h={target=b,type="arrow",pos=point}
        local arrow={id=31,GetVelocity=function() return v(10,40,0) end}
        if mode=="entity" then h.projectileId=31 g.entities[31]=arrow
        elseif mode=="table" then h.projectile=arrow
        elseif mode=="reverse" then h.dir=v(0,-1,0)
        elseif mode=="side" then h.dir=v(1,0,0)
        elseif mode=="zero" then h.dir=z
        else h.dir=v(-10,40,0) end
        g.SinglePlayer.Client:OnHit(h)
        b.dead=true
        g:wait(.4)
        assert(#b.launches==1,mode.." "..table.concat(g.messages," "))
        local x=mode=="native" and -1 or (mode=="table" or mode=="entity") and 1 or 0
        near(b.launches[1].x,x*shotSpeed/math.sqrt(17))
        assert(b.launches[1].y>4.6 and b.launches[1].z==0)
        if x==0 then assert(g:cmd("tir"):find("2 points")) end
    end
end)

check("two arrows keep separate origins and cannot push the same new corpse twice",function()
    local g,b,origin,point=distantBow(140)
    g.SinglePlayer:OnShoot(g.player)
    g:wait(.7)
    origin.x=20
    g.SinglePlayer:OnShoot(g.player)
    g:wait(1.3)
    g.SinglePlayer.Client:OnHit({target=b,pos=point,type="arrow",shooterId=1})
    b.dead=true
    g:wait(1.3)
    assert(#b.launches==1,table.concat(g.messages," "))
    near(b.launches[1].x,0)
end)

check("a bow hit on a saved body moves it without assistance, aiming alone does nothing",function()
    local g,b,origin,point=distantBow(60)
    b.dead=true
    g.SinglePlayer:OnShoot(g.player)
    g:wait(1.6)
    assert(#b.launches==0)
    g.SinglePlayer.Client:OnHit({target=b,shooterId=1,type="arrow",dir=v(0,4,1),pos=point})
    g:wait(.4)
    assert(#b.launches==1 and b.launches[1].y>2)
    near(b.launches[1].z,0)
end)

check("the six tuning controls export, validate and reset independently",function()
    local g=world()
    local initial=g:cmd("export")
    for _,pair in ipairs({{"force",6},{"force_poing",7},{"projectile",8},
        {"levee",1},{"levee_poing",2},{"levee_projectile","0,5"}}) do
        g.FedhoriaKCD.set(pair[1],pair[2])
    end
    local config=g:cmd("export")
    assert(config:find("force=6 force_poing=7 ") and config:find("levee=1 levee_poing=2 levee_projectile=0.5 projectile=8"))
    for _,key in ipairs({"force_poing","levee_poing","levee_projectile"}) do
        g.FedhoriaKCD.set(key,-1)
        g.FedhoriaKCD.set(key,key=="force_poing" and 11 or 3.1)
    end
    assert(g:cmd("export")==config)
    assert(g:cmd("reset")==initial)
end)

check("punches use their own gain, delay and lift even when the weapon gain changes mid-flight",function()
    for _,gain in ipairs({0,1,6,10}) do
        local g,e,b,pose=bareHands()
        g.FedhoriaKCD.set("force",0)
        g.FedhoriaKCD.set("levee",0)
        g.FedhoriaKCD.set("force_poing",gain)
        g.FedhoriaKCD.set("levee_poing",1.5)
        fatalContact(g,b,150)
        local hand=pose.RightHandMiddle1
        hand.x=hand.x+.04
        g:overlapBody(0,14,hand)
        g:wait(.04)
        g.FedhoriaKCD.set("force",10)
        g:wait(.16)
        assert(#b.launches==(gain==0 and 0 or 1),gain)
        assert(#b.pushes==((gain==1 or gain==6) and 1 or 0),gain)
        if gain>0 then
            near(b.launches[1].x,math.max(0,(gain-2)*.75))
            near(b.launches[1].z,1.5)
        end
    end
end)

check("turning off bare hands preserves a queued sword stroke and the sword lift",function()
    local g,e,b=scene(nil,nil,true)
    g.FedhoriaKCD.set("levee",.75)
    fatalContact(g,b,150)
    g:overlapBody()
    e.base.x=e.base.x+.04
    g:wait(.04)
    g.FedhoriaKCD.set("force_poing",0)
    g.FedhoriaKCD.set("levee_poing",0)
    g:wait(.16)
    assert(#b.launches==1)
    near(b.launches[1].x,6)
    near(b.launches[1].z,.75)
end)

check("each projectile family accepts independent lift and ignores weapon and fist settings",function()
    for _,kind in ipairs({"arrow","bolt","bullet"}) do
        for _,level in ipairs({0,.5,3}) do
            local g=world()
            local b=g:npc(2)
            g.FedhoriaKCD.set("force",0)
            g.FedhoriaKCD.set("force_poing",0)
            g.FedhoriaKCD.set("projectile",2)
            if level>0 then g.FedhoriaKCD.set("levee_projectile",level) end
            fatalContact(g,b,150)
            local h=projectile(g,b,kind)
            h.dir=front
            g.SinglePlayer.Client:OnHit(h)
            g:wait(.06)
            g.FedhoriaKCD.set("levee_projectile",1)
            g.FedhoriaKCD.set("force_poing",6)
            g:wait(.15)
            assert(#b.launches==1)
            near(b.launches[1].y,2.4)
            near(b.launches[1].z,level)
        end
    end
end)

check("generic hits missing position use a distant body only with a known ranged weapon and player",function()
    for _,weapon in ipairs({bow,crossbow,cannon,"other"}) do
        for _,mode in ipairs({"far","near","melee","other","unknown"}) do
            local g,i=inventory()
            local item=i:add(weapon,1)
            g.player.human={GetItemInHand=function() return item end}
            local b=g:npc(2)
            function b:GetWorldPos() return v(0,mode=="near" and 1 or 50,0) end
            local h=projectile(g,b,mode=="melee" and "melee" or "normal")
            h.pos,h.dir=nil,front
            if mode=="other" then h.shooterId=4 elseif mode=="unknown" then h.shooterId=nil end
            g.SinglePlayer.Client:OnHit(h)
            b.dead=true
            g:wait(.25)
            assert(#b.launches==((mode=="far" and weapon~="other") and 1 or 0),mode)
        end
    end
end)

check("a bad first direction or stale projectile handle does not invalidate other trajectory data",function()
    for _,field in ipairs({"direction","velocity","gone"}) do
        local g,b,origin,point=distantBow(95)
        g.SinglePlayer:OnShoot(g.player)
        local h={target=b,pos=point,type="arrow",dir=v(0,-1,0),projectileId=31}
        if field~="gone" then h[field]=v(3,4,0) end
        local lookup=g.System.GetEntity
        function g.System.GetEntity(id)
            if id==31 then error("expired projectile") end
            return lookup(id)
        end
        g.SinglePlayer.Client:OnHit(h)
        b.dead=true
        g:wait(.24)
        assert(#b.launches==1)
        near(b.launches[1].x,field=="gone" and 0 or shotSpeed*.6)
    end
end)

check("brief target loss during ragdoll activation keeps one shot but excludes live or attached bodies",function()
    for _,why in ipairs({"brief","long","alive","attached","class"}) do
        local g=world()
        local b=g:npc(2)
        b.dead=true
        g.SinglePlayer.Client:OnHit(projectile(g,b,"arrow"))
        g:wait(.06)
        g.entities[b.id]=nil
        g:wait(why=="long" and .45 or .12)
        if why=="alive" then b.dead=false
        elseif why=="attached" then function b:GetParent() return g.player end
        elseif why=="class" then b.class="NPC_Female" end
        g.entities[b.id]=b
        g:wait(.12)
        assert(#b.launches==(why=="brief" and 1 or 0),why)
    end
end)

check("a velocity echo without measured progress retries XY and reports a weak shot",function()
    for _,moving in ipairs({true,false}) do
        local g=world()
        local b=g:npc(2)
        b.dead=true
        function b:GetCenterOfMassPos() return v(0,12,1) end
        function b:SetVelocityEx(vel)
            self.velocity=vel
            if moving then for _,pt in pairs(self.p) do pt.y=pt.y+.35 end end
        end
        function b:SetVelocity(vel) self.launches[#self.launches+1]=vel end
        function b:AddImpulse() end
        local h=projectile(g,b,"arrow")
        h.dir=front
        g.SinglePlayer.Client:OnHit(h)
        g:wait(1.7)
        assert(#b.launches==(moving and 0 or 1))
        local report=g:cmd("tir")
        assert(report:find(moving and "avance 0.35 m" or "avance faible",1,true),report)
    end
end)

check("the unfiltered search finds distant human subclasses when both NPC queries are empty",function()
    local g,b=distantBow(120)
    b.class,b.soul="CustomHuman",{}
    g.Physics.RayWorldIntersection=nil
    function g.System.GetEntitiesInSphereByClass() return {} end
    function g.System.GetEntitiesInSphere(p,r) return r>30 and {b} or {} end
    g.SinglePlayer:OnShoot(g.player)
    g:wait(1.2)
    b.dead=true
    g:wait(.3)
    assert(#b.launches==1)
    near(b.launches[1].y,shotSpeed)
end)

print(total.." tests passed")
